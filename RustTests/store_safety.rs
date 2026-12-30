//! What must hold when things go wrong: nobody loses an invoice, and nothing changes in silence.
//!
//! Each test puts the store in a state that a person can end up in, runs one command, and looks at
//! every file afterwards.

mod support;

use std::fs;
use std::path::{Path, PathBuf};
use support::{
    assert_failure, assert_success, program, read_text, run, run_error, run_ok, temp_store,
    write_text,
};

fn with_suffix(store: &Path, suffix: &str) -> PathBuf {
    store.with_file_name(format!("store.json.{suffix}"))
}

fn sample(label: &str) -> (PathBuf, String) {
    let store = temp_store(label);
    run_ok(&store, "seed-sample --force");
    let text = read_text(&store);
    (store, text)
}

#[test]
fn a_damaged_store_is_an_error_and_is_left_alone() {
    let (store, text) = sample("damaged");
    let with = |from: &str, to: &str| {
        assert!(text.contains(from), "{from} is not in the sample");
        text.replacen(from, to, 1)
    };
    let damaged = [
        (String::new(), "unexpected end of JSON"),
        (text[..text.len() / 2].to_string(), ""),
        ("[]".to_string(), "store root must be a JSON object"),
        ("[".repeat(200_000), "nested more than 64 deep"),
        (
            with("\"unitPriceMinorUnits\": 150000", "\"unitPriceMinorUnits\": \"150000\""),
            "unitPriceMinorUnits in line item must be a whole number",
        ),
        (
            with("\"unitPriceMinorUnits\": 150000", "\"unitPriceMinorUnits\": 1500.5"),
            "unitPriceMinorUnits in line item must be a whole number",
        ),
        (with("\"status\": \"sent\"", "\"status\": \"lost\""), "unknown invoice status: lost"),
        (with("\"schemaVersion\": 2", "\"schemaVersion\": 3"), "update InvoiceGen to open it"),
        (with("\"clients\": [", "\"clients\": 5, \"other\": ["), "clients in store root must be"),
    ];
    for (contents, reason) in damaged {
        write_text(&store, &contents);
        for line in ["summary", "client add --name New", "invoice generate-due"] {
            let error = run_error(&store, line);
            assert!(error.starts_with("error: invalid_store\n"), "{error}");
            assert!(error.contains(reason), "expected {reason:?} in {error}");
            assert!(error.contains(&store.display().to_string()), "{error}");
        }
        assert_eq!(read_text(&store), contents, "nothing was written");
    }
}

/// The backup may hold the last good copy, so a damaged store must not take its place.
#[test]
fn replacing_a_damaged_store_keeps_the_last_good_backup() {
    let (store, _) = sample("damaged-replaced");
    run_ok(&store, "profile set --name Second");
    let backup = read_text(&with_suffix(&store, "bak"));
    write_text(&store, "{ damaged");

    run_ok(&store, "seed-sample --force");
    assert_eq!(read_text(&with_suffix(&store, "bak")), backup);
    assert_eq!(read_text(&with_suffix(&store, "unreadable")), "{ damaged");
}

#[test]
fn a_backup_can_be_restored_from_where_the_next_save_writes_it() {
    let (store, _) = sample("restore-backup");
    run_ok(&store, "profile set --name Second");
    let backup = with_suffix(&store, "bak");
    run_ok(&store, &format!("store restore {} --force", backup.display()));
    assert!(run_ok(&store, "profile show").starts_with("Name: Local Invoice Creative\n"));
    assert!(read_text(&backup).contains("\"name\": \"Second\""));
}

#[test]
fn a_file_that_is_no_store_is_never_restored() {
    let (store, text) = sample("restore-nonsense");
    let source = store.with_file_name("notes.txt");
    write_text(&source, "Milk, eggs");
    let line = format!("store restore {} --force", source.display());
    assert!(run_error(&store, &line).starts_with("error: invalid_store\n"));
    let line = format!("store restore {}-missing --force", source.display());
    assert!(run_error(&store, &line).starts_with("error: io_error\n"));
    assert_eq!(read_text(&store), text);
    assert!(!with_suffix(&store, "bak").exists());
}

#[test]
fn no_temporary_file_stays_behind() {
    let (store, _) = sample("temporary");
    run_ok(&store, "client add --name One");
    let line = format!("store export {}", store.with_file_name("copy.json").display());
    run_ok(&store, &line);
    let directory = store.parent().expect("a store is in a directory");
    let mut names: Vec<String> = fs::read_dir(directory)
        .expect("the directory is there")
        .map(|entry| entry.expect("it is readable").file_name().into_string().expect("ASCII"))
        .collect();
    names.sort();
    assert_eq!(names, ["copy.json", "store.json", "store.json.bak"]);
}

/// Dates that only versions before 0.3 accepted, and numbers as other programs write them.
#[test]
fn unusual_but_readable_stores_keep_working() {
    let (store, text) = sample("unusual");
    let date = &text[text.find("\"dueDate\": ").expect("it has dates")..][..33];
    let unusual = text
        .replacen(date, "\"dueDate\": \"2031-02-31T00:00:00Z\"", 1)
        .replacen("\"unitPriceMinorUnits\": 150000", "\"unitPriceMinorUnits\": 150000.0", 1)
        .replacen("Northstar Studio LLC", "North\\ud83c\\udf1f", 1);
    write_text(&store, &unusual);
    let summary = run_ok(&store, "summary");
    assert!(summary.starts_with("Outstanding: USD 6500.00\n"), "{summary}");
    run_ok(&store, "client add --name Another");
    let saved = read_text(&store);
    assert!(saved.contains("2031-02-31T00:00:00Z"));
    assert!(saved.contains("North\u{1f31f}"));
    assert!(saved.contains("\"unitPriceMinorUnits\": 150000,") || saved.contains("150000\n"));
}

#[test]
fn a_next_date_that_cannot_be_read_does_not_flood_the_store() {
    let (store, text) = sample("unreadable-date");
    let edited = text.replacen("\"isEnabled\": false", "\"isEnabled\": true", 1).replacen(
        "1970-01-01T00:00:00Z",
        "",
        1,
    );
    write_text(&store, &edited);
    let error = run_error(&store, "invoice generate-due");
    assert!(error.contains("next generation date of invoice INV-"), "{error}");
    assert_eq!(read_text(&store), edited);
}

#[test]
fn asking_for_no_client_gives_no_client() {
    let (store, _) = sample("no-client");
    run_ok(&store, "invoice add --number INV-A --client none");
    run_ok(&store, "invoice add --number INV-B");
    let list = run_ok(&store, "invoice list");
    assert!(list.contains("INV-A\tUnassigned client\t"), "{list}");
    assert!(!list.contains("INV-B\tUnassigned client\t"), "the first client is the default");
}

#[test]
#[cfg(unix)]
fn a_store_behind_a_link_is_replaced_where_it_is() {
    use std::os::unix::fs::{symlink, PermissionsExt};
    let (target, _) = sample("link-target");
    let private = fs::Permissions::from_mode(0o600);
    fs::set_permissions(&target, private).expect("the file is ours");
    let link = target.with_file_name("link.json");
    symlink(&target, &link).expect("the directory is writable");

    run_ok(&link, "profile set --name Linked");
    assert!(link.is_symlink(), "the link is still a link");
    assert!(read_text(&target).contains("\"name\": \"Linked\""));
    let mode = fs::metadata(&target).expect("it is there").permissions().mode();
    assert_eq!(mode & 0o777, 0o600, "a private store stays private");
    let backup = target.with_file_name("link.json.bak");
    assert!(!backup.is_symlink(), "a backup is a copy");
}

/// The disk is not connected. An empty book here would replace the store once it is back.
#[test]
#[cfg(unix)]
fn a_link_to_nowhere_is_an_error_and_not_an_empty_store() {
    let store = temp_store("dangling");
    std::os::unix::fs::symlink("/volume-that-is-not-connected/store.json", &store)
        .expect("the directory is writable");
    for line in ["summary", "client add --name New", "seed-sample --force"] {
        assert!(run_error(&store, line).starts_with("error: io_error\n"));
    }
    assert!(store.is_symlink());
}

#[test]
#[cfg(unix)]
fn output_that_nobody_reads_is_no_crash() {
    use std::process::Stdio;
    let (store, _) = sample("closed-pipe");
    let directory = store.parent().expect("a store is in a directory");
    let mut child = program(directory)
        .arg("--help")
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .expect("the program starts");
    drop(child.stdout.take());
    let output = child.wait_with_output().expect("the program ends");
    let stderr = String::from_utf8_lossy(&output.stderr);
    assert!(output.status.success(), "{stderr}");
    assert!(stderr.is_empty(), "{stderr}");
}

#[test]
#[cfg(target_os = "linux")]
fn output_that_cannot_be_written_is_an_error() {
    let (store, _) = sample("full-disk");
    let full = fs::File::create("/dev/full").expect("Linux has it");
    let directory = store.parent().expect("a store is in a directory");
    let output = program(directory).arg("--help").stdout(full).output();
    let error = assert_failure(output.expect("the program starts"));
    assert!(error.contains("failed to write the output"), "{error}");
}

#[test]
#[cfg(target_os = "linux")]
fn arguments_and_variables_that_are_not_unicode_are_no_crash() {
    use std::ffi::OsStr;
    use std::os::unix::ffi::OsStrExt;
    let (store, _) = sample("not-unicode");
    let directory = store.parent().expect("a store is in a directory");
    let strange = OsStr::from_bytes(b"caf\xe9");
    let output = program(directory).arg(strange).output().expect("the program starts");
    assert!(assert_failure(output).starts_with("error: invalid_arguments\n"));
    let output = program(directory).env("STRANGE", strange).args(["store", "path"]).output();
    assert_success(output.expect("the program starts"));
}

/// A config with a mistake in it must not send the invoices to another store.
#[test]
fn a_damaged_config_is_an_error() {
    let store = temp_store("damaged-config");
    let config = store.with_file_name("config.json");
    for contents in ["{", "[]", "{\"storePath\": 5}", "{\"defaultOutput\": \"xml\"}"] {
        write_text(&config, contents);
        let line = format!("--config {} summary", config.display());
        let error = run_error(&store, &line);
        assert!(error.starts_with("error: invalid_value\n"), "{error}");
        assert!(error.contains(&config.display().to_string()), "{error}");
    }
    write_text(&config, "{\"storePath\": null}");
    assert_success(run(&store, &format!("--config {} summary", config.display())));
}
