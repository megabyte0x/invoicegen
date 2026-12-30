//! Turns arguments into one command with values that fit the table.
//!
//! Reading goes from left to right, and the first thing that does not fit is the error. A command
//! gets its arguments only when all of them are known, wanted, complete and there once, so the
//! code that carries it out never has to check for that.

use super::help::render_help;
use super::{CommandSpec, OptionSpec, PositionalSpec, PROGRAM, ROOT};
use crate::error::{CliError, ErrorCode};
use crate::limits::COMMAND_DEPTH_MAX;
use std::collections::BTreeMap;

const HINT_HELP: &str = "run invoicegen-rs --help";
const HINT_USAGE: &str = "run invoicegen-rs --help to inspect valid usage";

type Options = BTreeMap<&'static str, Vec<String>>;

/// What the person asked for: words to read, or a command to carry out.
pub enum Invocation {
    Print(String),
    Run(Arguments),
}

pub struct Arguments {
    /// The names of the group and the command, such as `invoice` and `list`.
    pub path: Vec<&'static str>,
    pub store_path: Option<String>,
    pub config_path: Option<String>,
    /// The `--format` closest to the command, if there is one.
    pub format: Option<String>,
    command: &'static CommandSpec,
    options: Options,
    positionals: Vec<String>,
}

impl Arguments {
    /// The value of an option, or `None` if it was not given.
    pub fn option(&self, name: &str) -> Option<&str> {
        self.option_all(name).first().map(String::as_str)
    }

    /// Every value of an option that can be given several times.
    pub fn option_all(&self, name: &str) -> &[String] {
        let option = self.command.option(name).expect("the table has the option");
        assert!(option.value.is_some(), "--{name} is a flag");
        self.options.get(name).map_or(&[], Vec::as_slice)
    }

    pub fn flag(&self, name: &str) -> bool {
        let option = self.command.option(name).expect("the table has the flag");
        assert!(option.value.is_none(), "--{name} takes a value");
        self.options.contains_key(name)
    }

    pub fn positional(&self, name: &str) -> &str {
        let index = self
            .command
            .positionals
            .iter()
            .position(|positional| positional.value.name == name)
            .expect("the table has the argument");
        assert_eq!(self.positionals.len(), self.command.positionals.len());
        &self.positionals[index]
    }
}

pub fn parse(arguments: &[String]) -> Result<Invocation, CliError> {
    let mut parser = Parser { arguments, index: 0, levels: vec![Level::new(&ROOT)] };
    // Each turn reads at least one argument.
    for _ in 0..arguments.len() {
        let Some(argument) = parser.next() else {
            break;
        };
        if let Some(text) = parser.read(argument)? {
            return Ok(Invocation::Print(text));
        }
    }
    assert_eq!(parser.index, arguments.len());
    parser.finish()
}

struct Parser<'a> {
    arguments: &'a [String],
    index: usize,
    /// The program, the group and the command, as far as they have been read.
    levels: Vec<Level>,
}

/// A command and what was given for it. An option belongs to the command that it follows.
struct Level {
    command: &'static CommandSpec,
    options: Options,
    positionals: Vec<String>,
    /// Two dashes alone say that no more options follow.
    options_ended: bool,
}

impl Level {
    fn new(command: &'static CommandSpec) -> Self {
        Self { command, options: Options::new(), positionals: Vec::new(), options_ended: false }
    }
}

impl<'a> Parser<'a> {
    fn next(&mut self) -> Option<&'a str> {
        let argument = self.arguments.get(self.index)?;
        self.index += 1;
        Some(argument)
    }

    fn level(&mut self) -> &mut Level {
        self.levels.last_mut().expect("the program itself is the first level")
    }

    /// Reads one argument and what belongs to it. Gives text if the person asked for some.
    fn read(&mut self, argument: &'a str) -> Result<Option<String>, CliError> {
        let is_dashed = argument.len() > 1 && argument.starts_with('-');
        if self.level().options_ended || !is_dashed {
            return self.read_word(argument);
        }
        if argument == "--" {
            self.level().options_ended = true;
            return Ok(None);
        }
        match argument.strip_prefix("--") {
            Some(option) => self.read_option(option),
            None => self.read_short(argument),
        }
    }

    fn read_option(&mut self, argument: &'a str) -> Result<Option<String>, CliError> {
        let (name, value) = match argument.split_once('=') {
            Some((name, value)) => (name, Some(value)),
            None => (argument, None),
        };
        let is_root = self.levels.len() == 1;
        let command = self.level().command;
        let Some(option) = command.option(name) else {
            let is_help = name == "help";
            if is_help || (is_root && name == "version") {
                if let Some(value) = value {
                    return Err(unexpected_value(name, value));
                }
                return Ok(Some(if is_help { self.help() } else { version() }));
            }
            return Err(unexpected_argument(&format!("--{name}")));
        };

        let values = match option.value {
            Some(_) => vec![self.read_value(option, value)?],
            None => match value {
                Some(value) => return Err(unexpected_value(name, value)),
                None => Vec::new(),
            },
        };
        let options = &mut self.level().options;
        if options.contains_key(option.name) && !option.is_repeatable {
            return Err(invalid_arguments(format!(
                "the argument '{}' cannot be used multiple times",
                option.usage()
            )));
        }
        options.entry(option.name).or_default().extend(values);
        Ok(None)
    }

    fn read_value(
        &mut self,
        option: &'static OptionSpec,
        attached: Option<&'a str>,
    ) -> Result<String, CliError> {
        let spec = option.value.as_ref().expect("only options with a value get here");
        let missing = || {
            CliError::new(ErrorCode::MissingValue, format!("--{} requires a value", option.name))
        };
        let value = if let Some(value) = attached {
            value
        } else {
            let next = self.next().ok_or_else(|| missing().with_hint(HINT_USAGE))?;
            // More likely the next option than a value: the person forgot the value.
            if next.len() > 1 && next.starts_with('-') {
                let hint = "write --option=-value for a value that starts with a dash";
                let is_option = next.starts_with("--");
                return Err(missing().with_hint(if is_option { HINT_USAGE } else { hint }));
            }
            next
        };
        if spec.accepts(value) {
            return Ok(value.to_string());
        }
        if value.is_empty() {
            return Err(missing().with_hint(HINT_USAGE));
        }
        Err(invalid_choice(value, &option.usage(), spec.choices))
    }

    /// Reads `-h` and `-V`, the only short options.
    fn read_short(&mut self, argument: &str) -> Result<Option<String>, CliError> {
        let is_root = self.levels.len() == 1;
        let letter = argument.chars().nth(1).expect("a dash alone is a word");
        match letter {
            'h' => Ok(Some(self.help())),
            'V' if is_root => Ok(Some(version())),
            _ => Err(unexpected_argument(&format!("-{letter}"))),
        }
    }

    /// Reads the name of a command, or an argument without a name.
    fn read_word(&mut self, word: &str) -> Result<Option<String>, CliError> {
        let level = self.level();
        let command = level.command;
        if command.is_group() && !level.options_ended {
            if word == "help" {
                return self.read_help_path().map(Some);
            }
            let subcommand = command.subcommand(word).ok_or_else(|| unknown_command(word))?;
            assert!(self.levels.len() as u32 <= COMMAND_DEPTH_MAX);
            self.levels.push(Level::new(subcommand));
            return Ok(None);
        }
        let Some(PositionalSpec { value, .. }) = command.positionals.get(level.positionals.len())
        else {
            return Err(unexpected_argument(word));
        };
        if !value.accepts(word) {
            return Err(invalid_choice(word, &format!("<{}>", value.name), value.choices));
        }
        level.positionals.push(word.to_string());
        Ok(None)
    }

    /// Reads the rest of `help invoice list`.
    fn read_help_path(&mut self) -> Result<String, CliError> {
        for _ in self.index..self.arguments.len() {
            let Some(word) = self.next() else {
                break;
            };
            if matches!(word, "help" | "--help" | "-h") {
                break;
            }
            let command = self.level().command;
            let subcommand = command.subcommand(word).ok_or_else(|| unknown_command(word))?;
            self.levels.push(Level::new(subcommand));
        }
        Ok(self.help())
    }

    fn help(&self) -> String {
        let path: Vec<&CommandSpec> = self.levels.iter().map(|level| level.command).collect();
        render_help(&path)
    }

    /// Nothing is left to read. Is the command complete?
    fn finish(mut self) -> Result<Invocation, CliError> {
        let format = self.take_format();
        let Level { command, options, positionals, .. } =
            self.levels.pop().expect("the program itself is the first level");
        let missing: Vec<String> = command.positionals[positionals.len()..]
            .iter()
            .map(|positional| format!("<{}>", positional.value.name))
            .collect();
        if !missing.is_empty() {
            return Err(invalid_arguments(format!(
                "the following required arguments were not provided: {}",
                missing.join(" ")
            )));
        }
        let Some(root) = self.levels.first_mut() else {
            // Only options, or nothing at all.
            return Ok(Invocation::Print(render_help(&[&ROOT])));
        };

        let mut take = |name: &str| root.options.remove(name).and_then(|mut values| values.pop());
        let store_path = take("store");
        let config_path = take("config");
        let groups = self.levels.iter().skip(1).map(|level| level.command.name);
        let path: Vec<&'static str> = groups.chain([command.name]).collect();
        assert!(path.len() as u32 <= COMMAND_DEPTH_MAX);
        Ok(Invocation::Run(Arguments {
            path,
            store_path,
            config_path,
            format,
            command,
            options,
            positionals,
        }))
    }

    /// The last level that has a format decides, because it was written closest to the command.
    fn take_format(&mut self) -> Option<String> {
        let mut formats =
            self.levels.iter_mut().rev().filter_map(|level| level.options.remove("format"));
        formats.next()?.pop()
    }
}

fn version() -> String {
    format!("{PROGRAM} {}\n", env!("CARGO_PKG_VERSION"))
}

fn invalid_arguments(message: String) -> CliError {
    CliError::new(ErrorCode::InvalidArguments, message).with_hint(HINT_HELP)
}

fn unexpected_argument(argument: &str) -> CliError {
    invalid_arguments(format!("unexpected argument '{argument}' found"))
}

fn unexpected_value(name: &str, value: &str) -> CliError {
    invalid_arguments(format!(
        "unexpected value '{value}' for '--{name}' found; no more were expected"
    ))
}

fn invalid_choice(value: &str, usage: &str, choices: &[&str]) -> CliError {
    assert!(!choices.is_empty(), "any value goes when there are no choices");
    let choices = choices.join(", ");
    invalid_arguments(format!("invalid value '{value}' for '{usage}' [possible values: {choices}]"))
}

fn unknown_command(name: &str) -> CliError {
    CliError::new(ErrorCode::UnknownCommand, format!("unrecognized subcommand '{name}'"))
        .with_hint(HINT_HELP)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn run(line: &str) -> Arguments {
        match parse(&words(line)) {
            Ok(Invocation::Run(arguments)) => arguments,
            Ok(Invocation::Print(text)) => panic!("{line:?} printed {text}"),
            Err(error) => panic!("{line:?} failed: {error}"),
        }
    }

    fn words(line: &str) -> Vec<String> {
        line.split_whitespace().map(str::to_string).collect()
    }

    fn failure(line: &str) -> String {
        match parse(&words(line)) {
            Ok(_) => panic!("accepted {line:?}"),
            Err(error) => error.to_string(),
        }
    }

    #[test]
    fn options_belong_to_the_command_that_they_follow() {
        let arguments =
            run("--format csv --store a config --format tsv set --store b --output json");
        assert_eq!(arguments.path, ["config", "set"]);
        assert_eq!(arguments.store_path.as_deref(), Some("a"));
        assert_eq!(arguments.option("store"), Some("b"));
        assert_eq!(arguments.option("output"), Some("json"));
        assert_eq!(arguments.format.as_deref(), Some("tsv"));
        assert_eq!(arguments.config_path, None);
    }

    #[test]
    fn values_can_be_attached() {
        let arguments = run("invoice add-item INV-1 --title=a=b --unit-price=-5 --details=");
        assert_eq!(arguments.option("title"), Some("a=b"));
        assert_eq!(arguments.option("unit-price"), Some("-5"));
        assert_eq!(arguments.option("details"), Some(""));
        assert_eq!(arguments.option("quantity"), None);
        assert_eq!(arguments.positional("id-or-number"), "INV-1");
        let arguments = run("client delete --force -- --odd");
        assert_eq!(arguments.positional("id"), "--odd");
        assert!(arguments.flag("force"));
    }

    #[test]
    fn repeatable_options_keep_their_order() {
        let arguments = run("payment-detail add --detail one --label x --detail two");
        assert_eq!(arguments.option_all("detail"), ["one", "two"]);
    }

    #[test]
    fn each_mistake_has_its_own_error() {
        for (line, code, message) in [
            ("bogus", "unknown_command", "unrecognized subcommand 'bogus'"),
            ("client bogus", "unknown_command", "unrecognized subcommand 'bogus'"),
            ("help client bogus", "unknown_command", "unrecognized subcommand 'bogus'"),
            ("client list bogus", "invalid_arguments", "unexpected argument 'bogus' found"),
            ("client list --bogus", "invalid_arguments", "unexpected argument '--bogus' found"),
            ("client list -xy", "invalid_arguments", "unexpected argument '-x' found"),
            ("client list --version", "invalid_arguments", "unexpected argument '--version'"),
            ("client --store a list", "invalid_arguments", "unexpected argument '--store' found"),
            ("client add --name", "missing_value", "--name requires a value"),
            ("client add --name --email x", "missing_value", "--name requires a value"),
            ("client add --name -5", "missing_value", "--name requires a value"),
            ("invoice list --status=", "missing_value", "--status requires a value"),
            ("invoice list --status x", "invalid_arguments", "'x' for '--status <STATUS>' [poss"),
            ("invoice set-status A x", "invalid_arguments", "invalid value 'x' for '<status>'"),
            ("invoice set-status A", "invalid_arguments", "not provided: <status>"),
            ("invoice update-item", "invalid_arguments", "provided: <id-or-number> <item-id>"),
            ("seed-sample --force=1", "invalid_arguments", "unexpected value '1' for '--force'"),
            ("summary --format csv --format csv", "invalid_arguments", "used multiple times"),
            ("seed-sample --force --force", "invalid_arguments", "used multiple times"),
        ] {
            let error = failure(line);
            assert!(error.starts_with(&format!("error: {code}\n")), "{line:?}: {error}");
            assert!(error.contains(message), "{line:?}: {error}");
        }
    }

    #[test]
    fn asking_for_help_wins_over_what_follows() {
        for line in [
            "",
            "--help",
            "-h x",
            "help",
            "client -h",
            "client list --help x",
            "help help",
            "client help list",
            "help client list",
            "--version",
            "-V",
            "--store x",
        ] {
            let result = parse(&words(line));
            assert!(matches!(result, Ok(Invocation::Print(text)) if !text.is_empty()), "{line:?}");
        }
    }
}
