//! The contract with people's scripts and with the Mac app: commands, output, and the store file.
//!
//! Every test runs the real program. The comparison with the version before the port ran the same
//! way, on tens of thousands of random commands.

mod support;

use std::fs;
use std::path::{Path, PathBuf};
use support::{
    assert_failure, assert_success, id_from_created_line, program, read_text, run_error, run_ok,
    run_without_store, temp_store, write_text, Entities,
};

const STORE_AUTOMATIC: &str = include_str!("fixtures/automatic-invoice-due.json");
const STORE_VERSION_1: &str = include_str!("fixtures/schema-version-1.json");

#[test]
fn help_explains_every_command_with_examples() {
    let help = assert_success(run_without_store("--help"));
    assert!(help.contains("Examples:"), "{help}");
    assert!(help.contains("  invoicegen-rs --store /tmp/invoicegen-store.json invoice list"));
    assert_eq!(assert_success(run_without_store("")), help, "no command gives help");
    assert_eq!(assert_success(run_without_store("help")), help);

    let help = assert_success(run_without_store("invoice --help"));
    assert!(help.contains("Usage: invoicegen-rs invoice [OPTIONS] [COMMAND]\n"), "{help}");
    assert!(help.contains("Examples:\n  invoicegen-rs invoice list [--status STATUS]\n"));
    assert_eq!(assert_success(run_without_store("help invoice")), help);

    let help = assert_success(run_without_store("client --help"));
    assert!(help.contains("  invoicegen-rs client list --query acme --format csv\n"), "{help}");

    let help = assert_success(run_without_store("invoice set-status --help"));
    assert!(help.contains("Usage: invoicegen-rs invoice set-status [OPTIONS] <id-or-number>"));
    assert!(!help.lines().any(|line| line.ends_with(' ')), "{help}");
}

#[test]
fn lists_come_as_text_json_csv_and_tsv() {
    let store = temp_store("format-filter");
    run_ok(&store, "seed-sample --force");

    let overdue = run_ok(&store, "invoice list --status overdue --format json");
    assert!(overdue.starts_with("[\n  {\n    \"balance\": \"USD 2200.00\",\n"), "{overdue}");
    assert!(overdue.contains(r#""status": "overdue""#), "{overdue}");
    assert!(!overdue.contains(r#""status": "sent""#), "{overdue}");

    let clients = run_ok(&store, "client list --query avery --format csv");
    assert!(clients.starts_with("id,name,email,company\n"), "{clients}");
    assert!(clients.ends_with(",Avery Patel,avery@patel.example,Patel Works\n"), "{clients}");
    assert_eq!(clients.lines().count(), 2, "{clients}");

    let projects = run_ok(&store, "project list --format tsv");
    assert!(projects.starts_with("id\tname\tclient\trate\n"), "{projects}");
    assert!(projects.ends_with("\tBrand refresh\tNorthstar Studio\tUSD 125.00\n"), "{projects}");

    let invoices = run_ok(&store, "invoice list --sort number --reverse");
    assert!(invoices.starts_with("ID\tNumber\tClient\tStatus\tBalance\tDue\n"), "{invoices}");
    let second = invoices.lines().nth(1).expect("the sample has invoices");
    assert!(second.contains("-0001\tNorthstar Studio\tSent\tUSD 4300.00\t"), "{second}");

    let summary = run_ok(&store, "summary --format json");
    let expected = "{\n  \"outstanding\": \"USD 6500.00\",\n  \"overdueInvoices\": 1,\n  \
                    \"paidToDate\": \"USD 0.00\",\n  \"store\": ";
    assert!(summary.starts_with(expected), "{summary}");
    assert!(summary.ends_with(",\n  \"totalClients\": 2\n}\n"), "{summary}");
}

#[test]
fn the_config_sets_the_store_and_the_output_format() {
    let store = temp_store("configured-store");
    let directory = store.parent().expect("a store is in a directory");
    let config = directory.join("invoicegen-config.json");
    let run = |arguments: &[&str]| {
        let mut command = program(directory);
        let output = command.arg("--config").arg(&config).args(arguments).output();
        assert_success(output.expect("the program starts"))
    };
    let store_text = store.to_str().expect("the temporary directory is Unicode");

    run(&["config", "set", "--store", store_text, "--default-output", "json"]);
    run(&["seed-sample", "--force"]);
    assert!(store.exists(), "the configured store was not written");

    let clients = run(&["client", "list"]);
    assert!(clients.starts_with('['), "{clients}");
    assert!(clients.contains(r#""name": "Avery Patel""#), "{clients}");
    let clients = run(&["client", "list", "--format", "csv"]);
    assert!(clients.starts_with("id,"), "the command line wins over the config: {clients}");

    let shown = run(&["config", "show", "--format", "json"]);
    assert!(shown.contains(r#""defaultOutput": "json""#), "{shown}");
    assert!(shown.contains(store_text), "{shown}");
    assert_eq!(run(&["config", "path"]), format!("{}\n", config.display()));
}

#[test]
fn deleting_needs_force_and_errors_say_what_to_do() {
    let store = temp_store("force-errors");
    let output = run_ok(&store, "client add --name 'Delete Me'");
    let client_id = id_from_created_line(&output, "client");

    let error = run_error(&store, &format!("client delete {client_id}"));
    assert!(error.starts_with("error: destructive_action_requires_force\n"), "{error}");
    assert!(error.contains("hint: pass --force"), "{error}");
    run_ok(&store, &format!("client delete {client_id} --force"));
    let error = run_error(&store, &format!("client delete {client_id} --force"));
    assert!(error.starts_with("error: not_found\nmessage: client not found: "), "{error}");

    let error = run_error(&store, "client add --name");
    assert!(error.starts_with("error: missing_value\n"), "{error}");
    assert!(error.contains("--name requires a value"), "{error}");

    let error = assert_failure(run_without_store("bogus"));
    assert!(error.starts_with("error: unknown_command\n"), "{error}");
    assert!(error.contains("hint: run invoicegen-rs --help"), "{error}");
    let error = assert_failure(run_without_store("invoice"));
    assert_eq!(error, "error: missing_argument\nmessage: missing invoice command\n\n");
}

#[test]
fn invalid_invoices_are_refused_and_the_store_stays() {
    let store = temp_store("validation");
    run_ok(&store, "seed-sample --force");
    let before = read_text(&store);

    let error = run_error(
        &store,
        "invoice add --number INV-BAD-DATE --issue-date 2026-02-01 --due-date 2026-01-01",
    );
    assert!(error.starts_with("error: validation_failed\n"), "{error}");
    assert!(error.contains("Due date cannot be before issue date"), "{error}");

    let year = &before[before.find("INV-").expect("the sample has numbers")..][..13];
    let error = run_error(
        &store,
        &format!("invoice add-item {year} --title '' --quantity 0 --unit-price 1.00 --tax-rate 10"),
    );
    assert!(error.contains("Line item title is required"), "{error}");
    assert!(error.contains("; Line item quantity must be greater than zero"), "{error}");

    for line in [
        "invoice add --number INV-X --issue-date 2026-02-31",
        "invoice add --number INV-X --due-date 2026-02-01T10:00:00.5Z",
        "invoice add --number INV-X --currency usd",
        "invoice add --number INV-X --client nobody-by-this-id",
        "invoice add --number INV-X --auto-generate --disable-auto-generate",
        "project add --rate 1.234",
        "profile set --terms-days soon",
    ] {
        run_error(&store, line);
    }
    assert_eq!(read_text(&store), before);
}

#[test]
fn a_store_can_be_exported_and_restored() {
    let store = temp_store("export-restore");
    run_ok(&store, "profile set --name 'Original Co'");
    let export = store.with_file_name("store-backup.json");
    let export_text = export.display();

    let output = run_ok(&store, &format!("store export {export_text}"));
    assert_eq!(output, format!("Exported store to {export_text}\n"));
    assert_eq!(read_text(&export), read_text(&store));

    run_ok(&store, "profile set --name 'Changed Co'");
    let error = run_error(&store, &format!("store restore {export_text}"));
    assert!(error.starts_with("error: destructive_action_requires_force\n"), "{error}");
    run_ok(&store, &format!("store restore {export_text} --force"));
    let profile = run_ok(&store, "profile show");
    assert!(profile.starts_with("Name: Original Co\n"), "{profile}");
}

#[test]
fn money_reads_and_writes_as_in_the_mac_app() {
    let parse = |text: &str| invoicegen_rs::parse_minor_units(text).ok();
    assert_eq!(parse("1,234.50"), Some(123_450));
    assert_eq!(parse("-12.3"), Some(-1_230));
    assert_eq!(parse("-92233720368547758.08"), Some(i64::MIN));
    assert_eq!(parse("92233720368547758.08"), None);
    assert_eq!(parse("12.345"), None);
    assert_eq!(parse(""), None);
    assert_eq!(invoicegen_rs::format_money(123_450, "USD"), "USD 1234.50");
    assert_eq!(invoicegen_rs::format_money(-1_230, "EUR"), "EUR -12.30");
    assert_eq!(invoicegen_rs::format_money(i64::MIN, "USD"), "USD -92233720368547758.08");
}

#[test]
fn the_default_store_follows_each_platform() {
    let path = invoicegen_rs::default_store_path_for_environment;
    let roaming = r"C:\Users\Ada\AppData\Roaming";
    assert_eq!(
        path("windows", &[("APPDATA", roaming), ("HOME", r"C:\Users\Ada")]),
        PathBuf::from(roaming).join("InvoiceGen").join("store.json")
    );
    assert_eq!(
        path("linux", &[("XDG_DATA_HOME", "/home/ada/.local/state"), ("HOME", "/home/ada")]),
        Path::new("/home/ada/.local/state/invoicegen-app/store.json")
    );
    assert_eq!(
        path("linux", &[("XDG_DATA_HOME", ""), ("HOME", "/home/ada")]),
        Path::new("/home/ada/.local/share/invoicegen-app/store.json")
    );
    assert_eq!(
        path("macos", &[("HOME", "/Users/ada")]),
        Path::new("/Users/ada/Documents/InvoiceGen/store.json")
    );
    assert_eq!(
        path("linux", &[("INVOICEGEN_APP_STORE", "~/custom/invoices.json"), ("HOME", "/home/ada")]),
        Path::new("/home/ada/custom/invoices.json")
    );
}

#[test]
#[cfg(target_os = "macos")]
fn a_store_from_before_documents_is_copied_and_kept() {
    let home = temp_store("macos-legacy-home").parent().expect("it has one").to_path_buf();
    let legacy_store = home.join("Library/Application Support/InvoiceGen/store.json");
    let documents_store = home.join("Documents/InvoiceGen/store.json");
    run_ok(&legacy_store, "seed-sample --force");

    let output = program(&home).arg("summary").output().expect("the program starts");
    let summary = assert_success(output);
    assert!(summary.contains("Total Clients: 2"), "{summary}");
    assert!(summary.contains(&format!("Store: {}", documents_store.display())), "{summary}");
    assert!(documents_store.exists());
    assert!(legacy_store.exists());
}

fn store_with_invoice(label: &str) -> (PathBuf, Entities) {
    let store = temp_store(label);
    run_ok(
        &store,
        "profile set --name 'Test Studio' --email billing@test.example \
         --address '1 Local Road\nTest City' --tax-id TAX-123 --currency USD --terms-days 7",
    );
    let entities = Entities::create(&store);
    let invoice_id = &entities.invoice_id;
    run_ok(
        &store,
        &format!(
            "invoice add-item {invoice_id} --title 'Design implementation' \
             --details 'Landing page and invoice workflow' --tax-code SAC-998313 --quantity 2 \
             --unit-price 100.00 --tax-rate 10"
        ),
    );
    let payment_detail_id = &entities.payment_detail_id;
    run_ok(&store, &format!("invoice accept-payment {invoice_id} {payment_detail_id}"));
    (store, entities)
}

/// The whole text, so that no line can move, appear or disappear unnoticed.
#[test]
fn an_invoice_renders_as_text() {
    let (store, Entities { invoice_id, .. }) = store_with_invoice("render-text");
    let double_rule = "=".repeat(72);
    let rule = "-".repeat(72);
    let expected = format!(
        "INVOICE INV-TEST-0001\n{double_rule}\n\nFrom: Test Studio\n\
         Email: billing@test.example\n1 Local Road\nTest City\nTax ID: TAX-123\n\n\
         Bill To: Ada Lovelace\nAnalytical Engines LLC\nada@example.com\n42 Byron Street\n\
         Project: Launch\n\nIssue Date: Jan 1, 2026\nDue Date:   Jan 8, 2026\n\nItems\n{rule}\n\
         Professional services\n  Qty 1 x USD 0.00  Tax 0%  USD 0.00\n\
         Design implementation\n  Landing page and invoice workflow\n  Code: SAC-998313\n  \
         Qty 2 x USD 100.00  Tax 10%  USD 220.00\n{rule}\n\
         Subtotal: USD 200.00\nTax:      USD 20.00\nPaid:     USD 0.00\n\
         Balance:  USD 220.00\n\nTerms\nNet 7.\n\nPayment Acceptance\n\
         Bank Details: Primary bank account\n  Account: 123456789\n  Routing: 987654321\n\n"
    );
    assert_eq!(run_ok(&store, &format!("invoice render {invoice_id}")), expected);

    run_ok(&store, "invoice mark-paid INV-TEST-0001");
    let paid = expected
        .replace("Paid:     USD 0.00", "Paid:     USD 220.00")
        .replace("Balance:  USD 220.00", "Balance:  USD 0.00");
    assert_eq!(run_ok(&store, "invoice render INV-TEST-0001"), paid);
}

#[test]
fn an_invoice_renders_as_a_pdf() {
    let (store, Entities { invoice_id, .. }) = store_with_invoice("render-pdf");
    let directory = store.with_file_name("exports");
    fs::create_dir(&directory).expect("the temporary directory is writable");
    let pdf = directory.join("INV-TEST-0001.pdf");

    let line = format!("invoice render {invoice_id} --output {}", directory.display());
    assert_eq!(run_ok(&store, &line), format!("Wrote {}\n", pdf.display()));
    let document = read_text(&pdf);
    assert!(document.starts_with("%PDF-1.4\n1 0 obj\n"), "{document}");
    assert!(document.ends_with("\n%%EOF\n"), "{document}");
    for text in
        ["(INVOICE INV-TEST-0001) Tj", "/BaseFont /Helvetica >>", "/BaseFont /Helvetica-Bold"]
    {
        assert!(document.contains(text), "{document}");
    }
    let text = run_ok(&store, &format!("invoice render {invoice_id}"));
    let lines_count = text.trim_end_matches('\n').lines().count();
    assert!(document.matches(" Tj\n").count() >= lines_count, "every line is in the PDF");
}

/// The Mac app reads this file. The keys and the forms of the values are its contract.
#[test]
fn the_store_file_has_the_form_that_the_mac_app_reads() {
    let (store, entities) = store_with_invoice("store-form");
    let text = read_text(&store);
    let client_id = &entities.client_id;
    for expected in [
        "{\n  \"businessProfile\": {\n    \"address\": \"1 Local Road\\nTest City\",\n",
        "\"taxCode\": \"SAC-998313\"",
        "\"unitPriceMinorUnits\": 10000",
        "\"quantity\": 2,",
        "\"taxRatePercent\": 10,",
        "\"issueDate\": \"2026-01-01T00:00:00Z\"",
        "\"kind\": \"bankDetails\"",
        "\"nextGenerationDate\": \"1970-01-01T00:00:00Z\"",
        "\"payments\": [],",
        "  \"schemaVersion\": 2\n}\n",
        &format!("\"clientId\": \"{client_id}\""),
        &format!("\"acceptedPaymentDetailIDs\": [\n        \"{}\"", entities.payment_detail_id),
    ] {
        assert!(text.contains(expected), "missing {expected:?} in:\n{text}");
    }
}

#[test]
fn an_invoice_with_impossible_amounts_is_never_rendered() {
    let store = temp_store("render-overflow");
    run_ok(&store, "invoice add --number INV-VALID --no-default-item");
    run_ok(&store, "invoice add-item INV-VALID --title Valid --quantity 1 --unit-price 10.00");
    run_ok(&store, "invoice add --number INV-OVERFLOW --no-default-item");
    run_ok(&store, "invoice add-item INV-OVERFLOW --title Edited --quantity 7 --unit-price 10.00");

    // No command writes this quantity, but someone may edit the file.
    let edited = read_text(&store).replace("\"quantity\": 7,", "\"quantity\": 1e308,");
    write_text(&store, &edited);

    let text = run_ok(&store, "invoice render INV-VALID");
    assert!(text.starts_with("INVOICE INV-VALID\n"), "{text}");
    let summary = run_ok(&store, "summary");
    assert!(summary.starts_with("Outstanding: Amount unavailable\n"), "{summary}");

    let pdf = store.with_file_name("INV-OVERFLOW.pdf");
    for line in [
        "invoice render INV-OVERFLOW".to_string(),
        format!("invoice render INV-OVERFLOW --output {}", pdf.display()),
    ] {
        let error = run_error(&store, &line);
        assert!(error.contains("Cannot render invoice INV-OVERFLOW"), "{error}");
        assert!(error.contains("outside the supported amount range"), "{error}");
    }
    assert!(!pdf.exists());
}

#[test]
fn an_invoice_can_repeat_and_stop_repeating() {
    let store = temp_store("auto-config");
    run_ok(
        &store,
        "invoice add --number INV-2099-0001 --issue-date 2099-01-01 --due-date 2099-01-15 \
         --auto-generate --auto-interval-days 7 --next-generation-date 2099-01-08",
    );
    let text = read_text(&store);
    let expected = "\"autoGeneration\": {\n        \"intervalDays\": 7,\n        \
                    \"isEnabled\": true,\n        \
                    \"nextGenerationDate\": \"2099-01-08T00:00:00Z\"\n";
    assert!(text.contains(expected), "{text}");

    run_ok(&store, "invoice update INV-2099-0001 --disable-auto-generate");
    assert!(read_text(&store).contains("\"isEnabled\": false"));
}

#[test]
fn due_copies_are_made_from_a_store_of_the_mac_app() {
    let store = temp_store("auto-generate-due");
    write_text(&store, STORE_AUTOMATIC);

    let output = run_ok(&store, "invoice generate-due --now 2026-01-23");
    let lines: Vec<&str> = output.lines().collect();
    assert_eq!(lines[0], "Generated 3 invoices");
    for (line, expected) in lines[1..].iter().zip([
        " INV-2026-0002 issue=2026-01-08T00:00:00Z due=2026-01-09T00:00:00Z",
        " INV-2026-0003 issue=2026-01-15T00:00:00Z due=2026-01-16T00:00:00Z",
        " INV-2026-0004 issue=2026-01-22T00:00:00Z due=2026-01-23T00:00:00Z",
    ]) {
        assert!(line.ends_with(expected), "{output}");
    }
    assert_eq!(lines.len(), 4);

    let text = read_text(&store);
    assert!(text.contains("\"nextGenerationDate\": \"2026-01-29T00:00:00Z\""), "{text}");
    assert_eq!(text.matches("\"isEnabled\": false").count(), 3);
    assert_eq!(text.matches("\"payments\": []").count(), 3);

    let rendered = run_ok(&store, "invoice render INV-2026-0002");
    for expected in [
        "INVOICE INV-2026-0002\n",
        "Issue Date: Jan 8, 2026\nDue Date:   Jan 9, 2026\n",
        "Bill To: Retainer Client\n",
        "Project: Monthly support\n",
        "Payment Acceptance\nBank Details: Primary bank\n",
    ] {
        assert!(rendered.contains(expected), "{rendered}");
    }
    let output = run_ok(&store, "invoice generate-due --now 2026-01-23");
    assert_eq!(output, "Generated 0 invoices\n", "each copy is made once");
}

#[test]
fn sample_data_shows_up_in_the_summary_and_is_backed_up() {
    let store = temp_store("seed-backup");
    run_ok(&store, "seed-sample --force");
    assert!(read_text(&store).contains("Local Invoice Creative"));

    let summary = run_ok(&store, "summary");
    let expected = format!(
        "Outstanding: USD 6500.00\nPaid to Date: USD 0.00\nTotal Clients: 2\n\
         Overdue Invoices: 1\nStore: {}\n",
        store.display()
    );
    assert_eq!(summary, expected);
    let error = run_error(&store, "seed-sample");
    assert!(error.contains("store already exists"), "{error}");

    run_ok(&store, "profile set --name 'Updated Business'");
    assert!(read_text(&store.with_extension("json.bak")).contains("Local Invoice Creative"));
    assert!(read_text(&store).contains("Updated Business"));
}

#[test]
fn a_store_of_the_first_version_still_opens() {
    let store = temp_store("legacy");
    write_text(&store, STORE_VERSION_1);

    let list = run_ok(&store, "invoice list");
    assert!(list.contains("INV-LEGACY"), "{list}");
    let line = "invoice render 00000000-0000-0000-0000-000000000201";
    let rendered = run_ok(&store, line);
    assert!(rendered.contains("INVOICE INV-LEGACY\n"), "{rendered}");
    assert!(rendered.contains("Bill To: Unassigned client\n"), "{rendered}");
    assert!(rendered.contains("Terms\nPayment due on receipt.\n"), "{rendered}");
}
