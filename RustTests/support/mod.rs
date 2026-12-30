//! What the tests share: a store of their own, and the real program run on it.

// Each test file is a program of its own and uses only part of this.
#![allow(dead_code)]

use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Output};
use std::sync::atomic::{AtomicU32, Ordering};

static STORES_COUNT: AtomicU32 = AtomicU32::new(0);

/// A path for a store that does not exist yet, in a new directory.
pub fn temp_store(label: &str) -> PathBuf {
    let index = STORES_COUNT.fetch_add(1, Ordering::Relaxed);
    let name = format!("invoicegen-rs-{label}-{}-{index}", std::process::id());
    let directory = std::env::temp_dir().join(name);
    if directory.exists() {
        fs::remove_dir_all(&directory).expect("an earlier run left it, and it is ours");
    }
    fs::create_dir_all(&directory).expect("the temporary directory is writable");
    directory.join("store.json")
}

/// Starts the program without the settings of whoever runs the tests.
pub fn program(directory: &Path) -> Command {
    let mut command = Command::new(env!("CARGO_BIN_EXE_invoicegen-rs"));
    command
        .env("HOME", directory)
        .env("INVOICEGEN_CONFIG", directory.join("config-that-is-not-there.json"))
        .env_remove("INVOICEGEN_APP_STORE")
        .env_remove("XDG_DATA_HOME");
    command
}

/// Runs a command line on a store. Words in single quotes stay together.
pub fn run(store: &Path, line: &str) -> Output {
    let directory = store.parent().expect("a store is in a directory");
    let mut command = program(directory);
    command.arg("--store").arg(store).args(words(line));
    command.output().expect("the program starts")
}

pub fn run_without_store(line: &str) -> Output {
    program(&std::env::temp_dir()).args(words(line)).output().expect("the program starts")
}

#[track_caller]
pub fn run_ok(store: &Path, line: &str) -> String {
    assert_success(run(store, line))
}

#[track_caller]
pub fn run_error(store: &Path, line: &str) -> String {
    assert_failure(run(store, line))
}

/// Splits as a shell would, with single quotes as the only quotes.
fn words(line: &str) -> Vec<String> {
    let mut words: Vec<String> = Vec::new();
    for (index, part) in line.split('\'').enumerate() {
        let is_quoted = index % 2 == 1;
        if is_quoted {
            words.push(part.to_string());
        } else {
            words.extend(part.split_whitespace().map(str::to_string));
        }
    }
    words
}

#[track_caller]
pub fn assert_success(output: Output) -> String {
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert!(output.status.success(), "expected success, got:\n{stderr}");
    assert!(stderr.is_empty(), "success is silent, got:\n{stderr}");
    String::from_utf8(output.stdout).expect("the output is UTF-8")
}

/// An error is a sentence on standard error and nothing on standard output, where a script would
/// take it for a result. A crash gives another exit code.
#[track_caller]
pub fn assert_failure(output: Output) -> String {
    let stdout = String::from_utf8_lossy(&output.stdout);
    let stderr = String::from_utf8(output.stderr).expect("the errors are UTF-8");
    assert_eq!(output.status.code(), Some(1), "expected an error, got:\n{stdout}\n{stderr}");
    assert!(stdout.is_empty(), "an error prints no result, got:\n{stdout}");
    assert!(stderr.starts_with("error: "), "{stderr}");
    assert!(stderr.contains("\nmessage: "), "{stderr}");
    stderr
}

#[track_caller]
pub fn id_from_created_line(output: &str, entity: &str) -> String {
    let id = output.strip_prefix(&format!("Created {entity} ")).expect(output);
    id.trim().to_string()
}

#[track_caller]
pub fn read_text(path: &Path) -> String {
    fs::read_to_string(path).expect("the file is there and is UTF-8")
}

#[track_caller]
pub fn write_text(path: &Path, text: &str) {
    fs::write(path, text).expect("the temporary directory is writable");
}

/// Adds one of everything, and gives the identifiers.
pub struct Entities {
    pub client_id: String,
    pub project_id: String,
    pub payment_detail_id: String,
    pub invoice_id: String,
}

impl Entities {
    pub fn create(store: &Path) -> Self {
        let add = |entity: &str, line: &str| id_from_created_line(&run_ok(store, line), entity);
        let client_id = add(
            "client",
            "client add --name 'Ada Lovelace' --company 'Analytical Engines LLC' \
             --email ada@example.com --address '42 Byron Street' \
             --notes 'Prefers itemized invoices'",
        );
        let project_id = add(
            "project",
            &format!(
                "project add --name Launch --client {client_id} --summary 'Go-to-market launch' \
                 --rate 125.00"
            ),
        );
        let payment_detail_id = add(
            "payment detail",
            "payment-detail add --kind bank-details --label 'Primary bank account' \
             --detail 'Account: 123456789' --detail 'Routing: 987654321'",
        );
        let invoice_id = add(
            "invoice",
            &format!(
                "invoice add --number INV-TEST-0001 --client {client_id} --project {project_id} \
                 --issue-date 2026-01-01 --due-date 2026-01-08 --currency USD --terms 'Net 7.'"
            ),
        );
        Self { client_id, project_id, payment_detail_id, invoice_id }
    }
}
