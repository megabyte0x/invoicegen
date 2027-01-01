//! Tidy: the rules in `docs/TIGER_STYLE.md` that a machine can check, checked on every test run.
//!
//! Goal: a rule nobody has to remember in review. Methodology: walk every source file in the
//! repository, look at it line by line, and collect every violation before failing, so that one
//! run shows all the work that is left.
//!
//! The scanner reads indentation, not syntax. Every file here is formatted, so a function that
//! starts at some indentation ends at the next line that closes a brace at that indentation. That
//! is a few lines of code for five languages, where real parsing would be a dependency each.

use std::fs;
use std::path::{Path, PathBuf};

const LINE_COLUMNS_MAX: u32 = 100;
const FUNCTION_LINES_MAX: u32 = 70;
const FILES_COUNT_MAX: u32 = 1_000;
const FILE_LINES_MAX: u32 = 5_000;

const _: () = assert!(FUNCTION_LINES_MAX < FILE_LINES_MAX);

/// Directories and files that hold source. Generated output and prose are not listed.
const SOURCE_ROOTS: [&str; 9] = [
    "src",
    "RustTests",
    "Sources",
    "Tests",
    "script",
    "npm",
    "site/src",
    "vite.config.ts",
    "Package.swift",
];

const DIRECTORIES_SKIPPED: [&str; 3] = ["node_modules", "target", "dist"];

/// Words that mark unfinished work or a hidden crash. Spelled in two halves, because this file is
/// checked too.
const WORDS_BANNED: [(&str, &str, &str); 9] = [
    ("TO", "DO", "finish it, or write down why it is not needed"),
    ("FIX", "ME", "fix it before it lands"),
    ("XX", "X", "say what is wrong in a sentence"),
    ("dbg", "!(", "remove the debug output"),
    ("try", "! ", "handle the error"),
    (" as", "! ", "handle the failed cast"),
    ("@ts-", "ignore", "fix the type"),
    ("fatal", "Error(", "use precondition with a reason, or return an error"),
    (".unwrap", "()", "return the error, or use expect with the reason it cannot fail"),
];

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Language {
    Rust,
    Shell,
    Swift,
    TypeScript,
}

impl Language {
    fn from_path(path: &Path) -> Option<Self> {
        match path.extension()?.to_str()? {
            "rs" => Some(Self::Rust),
            "sh" => Some(Self::Shell),
            "swift" => Some(Self::Swift),
            "js" | "mjs" | "ts" | "tsx" => Some(Self::TypeScript),
            _ => None,
        }
    }

    /// The name of the function this line declares, if the line declares one.
    fn function_name(self, line: &str) -> Option<&str> {
        let declaration = line.trim_start();
        match self {
            Self::Rust => name_after_keyword(declaration, "fn "),
            Self::Shell => declaration.strip_suffix("() {"),
            Self::Swift => name_after_keyword(declaration, "func ")
                .or_else(|| name_after_keyword(declaration, "var ").filter(|_| line.ends_with('{')))
                .or_else(|| declaration.contains("init(").then_some("init"))
                .filter(|_| !declaration.starts_with("//")),
            Self::TypeScript => name_after_keyword(declaration, "function ").or_else(|| {
                name_after_keyword(declaration, "const ").filter(|_| line.ends_with("=> {"))
            }),
        }
    }
}

struct Function<'a> {
    name: &'a str,
    line_first: u32,
    lines: &'a [&'a str],
}

#[test]
fn sources_follow_the_style() {
    let repository = Path::new(env!("CARGO_MANIFEST_DIR"));
    let paths = source_paths(repository);
    assert!(paths.len() > 50, "the walk missed files: {}", paths.len());

    let mut violations: Vec<String> = Vec::new();
    for path in &paths {
        let text = fs::read_to_string(path).expect("source files are UTF-8");
        let label = path.strip_prefix(repository).expect("walked from here");
        let language = Language::from_path(path).expect("the walk keeps known languages");
        let lines: Vec<&str> = text.lines().collect();
        assert!(lines.len() <= FILE_LINES_MAX as usize, "{label:?} is too long");

        let mut report = |line_number: u32, message: String| {
            violations.push(format!("{}:{line_number}: {message}", label.display()));
        };
        check_lines(&lines, &mut report);
        check_functions(&functions(&lines, language), language, &mut report);
        if !text.ends_with('\n') || text.ends_with("\n\n") {
            report(lines.len() as u32, "end the file with one newline".to_string());
        }
    }
    assert!(
        violations.is_empty(),
        "{} style violations, see docs/TIGER_STYLE.md:\n{}",
        violations.len(),
        violations.join("\n")
    );
}

/// Every package here handles people's invoices, so none gets in unseen.
#[test]
fn command_line_tool_depends_on_pdfc_only() {
    let lock = include_str!("../Cargo.lock");
    let names: Vec<&str> = lock.lines().filter_map(|line| line.strip_prefix("name = ")).collect();
    let others: Vec<&&str> = names
        .iter()
        .filter(|name| **name != "\"invoicegen-rs\"" && !name.starts_with("\"pdfc"))
        .collect();
    assert!(names.len() > 1, "the lock file lists pdfc");
    assert!(others.is_empty(), "packages that are not from pdfc: {others:?}");

    let manifest = include_str!("../Cargo.toml");
    let pinned_count = manifest.lines().filter(|line| line.starts_with("pdfc")).count();
    assert_eq!(pinned_count, manifest.matches("\"=0.2.0\"").count(), "name an exact version");
}

#[test]
fn website_dependencies_are_pinned() {
    let manifest = include_str!("../package.json");
    assert!(!manifest.contains("\"latest\""), "name an exact version");
    assert!(!manifest.contains("\"^"), "name an exact version, not a range");
    assert!(!manifest.contains("\"~"), "name an exact version, not a range");
}

/// Shows that the scanner sees what it claims to see: valid code passes, and each kind of
/// violation is reported on the right line.
#[test]
fn scanner_reports_each_kind_of_violation() {
    let long = "x".repeat(LINE_COLUMNS_MAX as usize + 1);
    let source = format!("fn short() {{\n    short();\n}}\n{long}\ntab\there\ntrailing \n");
    let lines: Vec<&str> = source.lines().collect();
    let mut reports: Vec<(u32, String)> = Vec::new();
    let mut report = |line_number: u32, message: String| reports.push((line_number, message));
    check_lines(&lines, &mut report);
    check_functions(&functions(&lines, Language::Rust), Language::Rust, &mut report);

    let numbers: Vec<u32> = reports.iter().map(|(line_number, _)| *line_number).collect();
    assert_eq!(numbers, [4, 5, 6, 2]);
    assert!(reports[3].1.contains("recursion"));

    let body = "    work();\n".repeat(FUNCTION_LINES_MAX as usize);
    let source = format!("fn long() {{\n{body}}}\n");
    let lines: Vec<&str> = source.lines().collect();
    let found = functions(&lines, Language::Rust);
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].lines.len() as u32, FUNCTION_LINES_MAX + 2);
}

fn check_lines(lines: &[&str], report: &mut impl FnMut(u32, String)) {
    assert!(lines.len() <= FILE_LINES_MAX as usize);
    for (index, line) in lines.iter().enumerate() {
        let line_number = index as u32 + 1;
        let columns = line.chars().count() as u32;
        // A link cannot be wrapped, so a line that holds one may run over.
        if columns > LINE_COLUMNS_MAX && !line.contains("https://") {
            report(line_number, format!("{columns} columns, at most {LINE_COLUMNS_MAX}"));
        }
        if line.contains('\t') {
            report(line_number, "tab, use spaces".to_string());
        }
        if line.ends_with(' ') {
            report(line_number, "trailing space".to_string());
        }
        for (first, second, advice) in WORDS_BANNED {
            let word = format!("{first}{second}");
            if line.contains(&word) {
                report(line_number, format!("`{}`: {advice}", word.trim()));
            }
        }
    }
}

fn check_functions(
    functions: &[Function],
    language: Language,
    report: &mut impl FnMut(u32, String),
) {
    for function in functions {
        assert!(!function.lines.is_empty());
        let count = function.lines.len() as u32;
        if count > FUNCTION_LINES_MAX {
            let name = function.name;
            report(
                function.line_first,
                format!("`{name}` has {count} lines, at most {FUNCTION_LINES_MAX}"),
            );
        }
        if language == Language::Shell || function.name == "init" {
            continue;
        }
        for (offset, line) in function.lines.iter().enumerate().skip(1) {
            if calls_itself(line, function.name) {
                let line_number = function.line_first + offset as u32;
                report(line_number, format!("recursion in `{}`", function.name));
            }
        }
    }
}

/// Finds a bare or `self` call. A call on another value, such as `other.name()`, is another
/// function that shares the name.
fn calls_itself(line: &str, name: &str) -> bool {
    assert!(!name.is_empty());
    let code = line.split("//").next().unwrap_or(line);
    let call = format!("{name}(");
    code.match_indices(&call).any(|(index, _)| {
        let before = &code[..index];
        let is_own_method =
            ["self.", "Self.", "Self::", "this."].iter().any(|receiver| before.ends_with(receiver));
        let is_bare = !before.ends_with(|character: char| {
            character.is_alphanumeric() || matches!(character, '_' | '.' | ':' | '"' | '\'' | '-')
        });
        let is_declaration = before.ends_with("func ") || before.ends_with("fn ");
        (is_own_method || is_bare) && !is_declaration
    })
}

fn functions<'a>(lines: &'a [&'a str], language: Language) -> Vec<Function<'a>> {
    let mut found = Vec::new();
    for (index, line) in lines.iter().enumerate() {
        let Some(name) = language.function_name(line) else {
            continue;
        };
        let count = function_lines_count(&lines[index..]);
        assert!(count >= 1);
        found.push(Function {
            name,
            line_first: index as u32 + 1,
            lines: &lines[index..index + count],
        });
    }
    found
}

/// Counts the lines from a declaration to the line that closes it.
fn function_lines_count(lines: &[&str]) -> usize {
    assert!(!lines.is_empty());
    let indentation = indentation_columns(lines[0]);
    if lines[0].ends_with(['}', ';', ',']) {
        return 1;
    }
    for (index, line) in lines.iter().enumerate().skip(1) {
        let is_outside = !line.trim().is_empty() && indentation_columns(line) < indentation;
        if is_outside {
            // A declaration without a body, such as a protocol requirement.
            return index;
        }
        let closes = line.trim_start().starts_with('}') && !line.ends_with('{');
        if closes && indentation_columns(line) == indentation {
            return index + 1;
        }
    }
    lines.len()
}

fn indentation_columns(line: &str) -> usize {
    line.len() - line.trim_start().len()
}

/// Reads the identifier that follows `keyword`, when only modifiers stand in front of it.
fn name_after_keyword<'a>(declaration: &'a str, keyword: &str) -> Option<&'a str> {
    assert!(keyword.ends_with(' '));
    let index = declaration.find(keyword)?;
    let modifiers = &declaration[..index];
    let is_modifiers = modifiers
        .chars()
        .all(|character| character.is_ascii_lowercase() || " ()@:MA".contains(character));
    if !is_modifiers {
        return None;
    }
    let rest = &declaration[index + keyword.len()..];
    let end = rest
        .find(|character: char| !character.is_alphanumeric() && character != '_')
        .unwrap_or(rest.len());
    (end > 0).then(|| &rest[..end])
}

/// Lists every source file under the roots, sorted. The walk keeps its own list of directories
/// still to visit in place of recursion, and stops at a fixed number of files.
fn source_paths(repository: &Path) -> Vec<PathBuf> {
    let mut pending: Vec<PathBuf> = Vec::new();
    for root in SOURCE_ROOTS {
        let path = repository.join(root);
        assert!(path.exists(), "missing source root: {root}");
        pending.push(path);
    }
    let mut found: Vec<PathBuf> = Vec::new();
    while let Some(path) = pending.pop() {
        assert!(found.len() + pending.len() <= FILES_COUNT_MAX as usize);
        if !path.is_dir() {
            if Language::from_path(&path).is_some() {
                found.push(path);
            }
            continue;
        }
        let name = path.file_name().and_then(|name| name.to_str()).unwrap_or("");
        if DIRECTORIES_SKIPPED.contains(&name) {
            continue;
        }
        for entry in fs::read_dir(&path).expect("directories here are readable") {
            pending.push(entry.expect("entries here are readable").path());
        }
    }
    found.sort();
    found
}
