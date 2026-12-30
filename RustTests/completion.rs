//! The completion scripts, run in the shells that are installed here.
//!
//! A script that is only compared with a stored copy proves nothing about the shell. A shell that
//! is not installed is left out, and CI has all three.

mod support;

use std::path::PathBuf;
use std::process::Command;
use support::{assert_success, run_without_store, temp_store, write_text};

/// What the person has typed, and what the shell must offer. The last word is being completed.
const CASES: [(&str, &[&str]); 8] = [
    ("cl", &["client"]),
    ("client l", &["list"]),
    ("--store client invoice li", &["list"]),
    ("invoice list --status o", &["overdue"]),
    ("--format js", &["json"]),
    ("client list --re", &["--reverse"]),
    ("completion z", &["zsh"]),
    ("invoice set-status INV-1 d", &["draft"]),
];

fn script(shell: &str) -> PathBuf {
    let script = assert_success(run_without_store(&format!("completion {shell}")));
    let path = temp_store(&format!("completion-{shell}")).with_file_name(format!("script.{shell}"));
    write_text(&path, &script);
    path
}

/// Runs `code` in the shell with the script as its first argument, or gives `None` if the shell is
/// not installed.
fn shell(name: &str, options: &[&str], code: &str, arguments: &[&str]) -> Option<String> {
    let path = script(name);
    let mut command = Command::new(name);
    command.args(options).arg("-c").arg(code);
    if name != "fish" {
        command.arg(name);
    }
    let output = command.arg(path).args(arguments).output().ok()?;
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert!(stderr.is_empty(), "{name} {arguments:?}: {stderr}");
    Some(String::from_utf8(output.stdout).expect("the names are ASCII"))
}

#[test]
#[cfg(unix)]
fn bash_offers_what_the_table_has() {
    let code = "source \"$1\"; shift; COMP_WORDS=(invoicegen-rs \"$@\"); COMP_CWORD=$#; \
                _invoicegen_rs; printf '%s\\n' \"${COMPREPLY[@]}\"";
    for (typed, expected) in CASES {
        let words: Vec<&str> = typed.split(' ').collect();
        let Some(offered) = shell("bash", &["--norc"], code, &words) else {
            return;
        };
        assert_eq!(offered.lines().collect::<Vec<_>>(), expected, "{typed}");
    }
}

/// Completion in zsh only runs in a terminal, so its two ways of offering words are replaced by
/// ones that print what they get.
#[test]
#[cfg(unix)]
fn zsh_offers_what_the_table_has() {
    let code = "compdef() {}; _files() { print files }; _message() {}; \
                compadd() { shift; print -l -- \"$@\" }; \
                _describe() { print -l -- \"${(@)${(@P)2}%%:*}\" }; \
                source \"$1\"; shift; words=(invoicegen-rs \"$@\"); CURRENT=$#words; \
                PREFIX=\"${words[-1]}\"; _invoicegen-rs";
    for (typed, expected) in CASES {
        let words: Vec<&str> = typed.split(' ').collect();
        let Some(offered) = shell("zsh", &["-f"], code, &words) else {
            return;
        };
        for name in expected {
            assert!(offered.lines().any(|line| line == *name), "{typed}: {offered}");
        }
    }
}

#[test]
#[cfg(unix)]
fn fish_offers_what_the_table_has() {
    let code = "source $argv[1]; complete --do-complete \"invoicegen-rs $argv[2]\"";
    for (typed, expected) in CASES {
        let Some(offered) = shell("fish", &["--no-config"], code, &[typed]) else {
            return;
        };
        let names: Vec<&str> =
            offered.lines().map(|line| line.split('\t').next().unwrap_or(line)).collect();
        assert_eq!(names, expected, "{typed}");
    }
}
