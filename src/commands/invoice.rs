use super::{contains_ignoring_case, invoice_edit, invoice_item, parse_reference, Context};
use crate::book::{Invoice, InvoiceBook, InvoiceStatus};
use crate::calendar::normalize_date_input;
use crate::error::CliError;
use crate::json::{self, JsonValue};
use crate::money::format_money;
use crate::output::{Listing, OutputFormat};
use crate::render::{invoice_pdf_file_name, render_invoice_pdf, render_invoice_text};
use std::path::{Path, PathBuf};

pub fn run(context: &Context, command: &str) -> Result<String, CliError> {
    match command {
        "generate-due" => generate_due(context),
        "list" => list(context),
        "render" => render(context),
        "add" => invoice_edit::add(context),
        "update" => invoice_edit::update(context),
        "delete" => invoice_edit::delete(context),
        "mark-sent" => invoice_edit::mark_sent(context),
        "mark-paid" => invoice_edit::mark_paid(context),
        "mark-unpaid" => invoice_edit::mark_unpaid(context),
        "set-status" => invoice_edit::set_status(context),
        "accept-payment" => invoice_edit::accept_payment(context),
        "detach-payment" => invoice_edit::detach_payment(context),
        "add-item" => invoice_item::add(context),
        "update-item" => invoice_item::update(context),
        "delete-item" => invoice_item::delete(context),
        _ => unreachable!("the table has no invoice command {command}"),
    }
}

/// Finds an invoice by its identifier or by its number.
pub fn index(book: &InvoiceBook, id_or_number: &str) -> Result<usize, CliError> {
    let is_wanted =
        |invoice: &Invoice| invoice.id == id_or_number || invoice.number == id_or_number;
    let index = book.invoices.iter().position(is_wanted);
    index.ok_or_else(|| CliError::not_found("invoice", id_or_number))
}

fn generate_due(context: &Context) -> Result<String, CliError> {
    let now = match context.arguments.option("now") {
        Some(date) => normalize_date_input(date)?,
        None => context.now.clone(),
    };
    let mut book = context.store.load()?;
    let generated = book.generate_automatic_invoices(&now)?.to_vec();
    if !generated.is_empty() {
        book.refresh_invoice_statuses(&now);
        context.store.save(&book)?;
    }

    if context.format == OutputFormat::Text {
        let mut output = format!("Generated {} invoices\n", generated.len());
        for Invoice { id, number, issue_date, due_date, .. } in &generated {
            output.push_str(&format!("{id} {number} issue={issue_date} due={due_date}\n"));
        }
        return Ok(output);
    }
    let row = |invoice: &Invoice| {
        let Invoice { id, number, issue_date, due_date, status, .. } = invoice.clone();
        [id, number, issue_date, due_date, status.as_str().to_string()]
    };
    let json = json::array(&generated, |invoice| {
        json::object([
            ("dueDate", json::string(&invoice.due_date)),
            ("id", json::string(&invoice.id)),
            ("issueDate", json::string(&invoice.issue_date)),
            ("number", json::string(&invoice.number)),
            ("status", json::string(invoice.status.as_str())),
        ])
    });
    let names = ["id", "number", "issueDate", "dueDate", "status"];
    let rows = generated.iter().map(row).collect();
    Ok(Listing { names, titles: names, rows, json }.render(context.format))
}

fn list(context: &Context) -> Result<String, CliError> {
    let book = context.store.load()?;
    let mut invoices: Vec<&Invoice> = book.invoices.iter().collect();
    if let Some(name) = context.arguments.option("status") {
        let status = parse_status(name);
        invoices.retain(|invoice| invoice.status == status);
    }
    if let Some(client_id) = context.arguments.option("client") {
        let client_id = parse_reference(client_id);
        invoices.retain(|invoice| invoice.client_id == client_id);
    }
    if let Some(query) = context.arguments.option("query") {
        let query = query.to_lowercase();
        invoices.retain(|invoice| {
            let client = book.client_for(invoice).map_or("", |client| client.name.as_str());
            [&invoice.id, &invoice.number, client, invoice.status.as_str()]
                .iter()
                .any(|value| contains_ignoring_case(value, &query))
        });
    }
    match context.arguments.option("sort") {
        Some("id") => invoices.sort_by(|left, right| left.id.cmp(&right.id)),
        Some("number") => invoices.sort_by(|left, right| left.number.cmp(&right.number)),
        Some("due-date" | "due") => {
            invoices.sort_by(|left, right| left.due_date.cmp(&right.due_date));
        }
        Some("balance") => invoices.sort_by_key(|invoice| balance_minor_units(invoice)),
        Some("status") => invoices.sort_by_key(|invoice| invoice.status.as_str()),
        _ => invoices.sort_by(|left, right| left.issue_date.cmp(&right.issue_date)),
    }
    // The newest invoice is the one that people look for, so it comes first.
    if !context.arguments.flag("reverse") {
        invoices.reverse();
    }
    Ok(listing(&invoices, &book).render(context.format))
}

fn listing(invoices: &[&Invoice], book: &InvoiceBook) -> Listing<6> {
    let client = |invoice: &Invoice| {
        let client = book.client_for(invoice);
        client.map_or("Unassigned client", |client| client.name.as_str()).to_string()
    };
    let balance =
        |invoice: &Invoice| format_money(balance_minor_units(invoice), &invoice.currency_code);
    let row = |invoice: &&Invoice| {
        [
            invoice.id.clone(),
            invoice.number.clone(),
            client(invoice),
            invoice.status.label().to_string(),
            balance(invoice),
            invoice.due_date.clone(),
        ]
    };
    let json = json::array(invoices, |invoice| {
        let mut entry = json::object([
            ("balance", json::string(balance(invoice))),
            ("balanceMinorUnits", json::integer(balance_minor_units(invoice))),
            ("client", json::string(client(invoice))),
            ("currencyCode", json::string(&invoice.currency_code)),
            ("dueDate", json::string(&invoice.due_date)),
            ("id", json::string(&invoice.id)),
            ("issueDate", json::string(&invoice.issue_date)),
            ("number", json::string(&invoice.number)),
            ("status", json::string(invoice.status.as_str())),
        ]);
        if let (JsonValue::Object(entries), Some(client_id)) = (&mut entry, &invoice.client_id) {
            entries.insert("clientId".to_string(), json::string(client_id));
        }
        entry
    });
    Listing {
        names: ["id", "number", "client", "status", "balance", "due"],
        titles: ["ID", "Number", "Client", "Status", "Balance", "Due"],
        rows: invoices.iter().map(row).collect(),
        json,
    }
}

/// A balance that cannot be calculated is listed as zero, as it always has been. Rendering or
/// saving such an invoice gives an error that names it.
fn balance_minor_units(invoice: &Invoice) -> i64 {
    invoice.balance_due_minor_units().unwrap_or(0)
}

fn render(context: &Context) -> Result<String, CliError> {
    let book = context.store.load()?;
    let invoice = &book.invoices[index(&book, context.arguments.positional("id-or-number"))?];
    let Some(output) = context.arguments.option("output") else {
        return Ok(render_invoice_text(invoice, &book)? + "\n");
    };
    let path = output_path(Path::new(output), invoice);
    let document = render_invoice_pdf(invoice, &book)?;
    assert!(document.starts_with(b"%PDF-"));
    std::fs::write(&path, document).map_err(|error| CliError::io("write", &path, &error))?;
    Ok(format!("Wrote {}\n", path.display()))
}

fn output_path(output: &Path, invoice: &Invoice) -> PathBuf {
    if output.is_dir() {
        output.join(invoice_pdf_file_name(invoice))
    } else {
        output.to_path_buf()
    }
}

pub fn parse_status(name: &str) -> InvoiceStatus {
    InvoiceStatus::parse(name).expect("the parser accepts only known statuses")
}
