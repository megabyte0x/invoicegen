//! An invoice as plain text. The Mac app copies the same text, so both read the same.

use super::amounts::{format_quantity, Amounts};
use crate::book::{Client, Invoice, InvoiceBook, InvoiceLineItem, PaymentAcceptanceDetail};
use crate::calendar::format_date_medium;
use crate::error::CliError;
use crate::money::format_money;

const RULE_COLUMNS: usize = 72;

pub fn render_invoice_text(invoice: &Invoice, book: &InvoiceBook) -> Result<String, CliError> {
    let amounts = Amounts::of(invoice)?;
    let mut lines: Vec<String> = Vec::new();
    push_header(invoice, book, &mut lines);
    push_recipient(invoice, book, &mut lines);
    lines.push(format!("Issue Date: {}", format_date_medium(&invoice.issue_date)));
    lines.push(format!("Due Date:   {}", format_date_medium(&invoice.due_date)));
    lines.push(String::new());

    lines.push("Items".to_string());
    lines.push("-".repeat(RULE_COLUMNS));
    assert_eq!(amounts.line_totals.len(), invoice.line_items.len());
    for (item, total) in invoice.line_items.iter().zip(&amounts.line_totals) {
        push_item(item, *total, &invoice.currency_code, &mut lines);
    }
    lines.push("-".repeat(RULE_COLUMNS));
    push_totals(&amounts, &invoice.currency_code, &mut lines);

    push_section("Notes", &invoice.notes, &mut lines);
    push_section("Terms", &invoice.terms, &mut lines);
    push_payment_details(invoice, book, &mut lines);
    Ok(lines.join("\n"))
}

fn push_header(invoice: &Invoice, book: &InvoiceBook, lines: &mut Vec<String>) {
    let business = &book.business_profile;
    lines.push(format!("INVOICE {}", invoice.number));
    lines.push("=".repeat(RULE_COLUMNS));
    lines.push(String::new());
    lines.push(format!("From: {}", business.name));
    if !business.email.is_empty() {
        lines.push(format!("Email: {}", business.email));
    }
    if !business.address.is_empty() {
        lines.push(business.address.clone());
    }
    if !business.tax_identifier.is_empty() {
        lines.push(format!("Tax ID: {}", business.tax_identifier));
    }
    lines.push(String::new());
}

fn push_recipient(invoice: &Invoice, book: &InvoiceBook, lines: &mut Vec<String>) {
    if let Some(Client { name, company, email, address, .. }) = book.client_for(invoice) {
        lines.push(format!("Bill To: {name}"));
        for line in [company, email, address] {
            if !line.is_empty() {
                lines.push(line.clone());
            }
        }
    } else {
        lines.push("Bill To: Unassigned client".to_string());
    }
    if let Some(project) = book.project_for(invoice) {
        if !project.name.is_empty() {
            lines.push(format!("Project: {}", project.name));
        }
    }
    lines.push(String::new());
}

fn push_item(
    item: &InvoiceLineItem,
    total_minor_units: i64,
    currency_code: &str,
    lines: &mut Vec<String>,
) {
    lines.push(item.title.clone());
    if !item.details.is_empty() {
        lines.push(format!("  {}", item.details));
    }
    let tax_code = item.tax_code.trim();
    if !tax_code.is_empty() {
        lines.push(format!("  Code: {tax_code}"));
    }
    lines.push(format!(
        "  Qty {} x {}  Tax {}%  {}",
        format_quantity(item.quantity),
        format_money(item.unit_price_minor_units, currency_code),
        format_quantity(item.tax_rate_percent),
        format_money(total_minor_units, currency_code),
    ));
}

fn push_totals(amounts: &Amounts, currency_code: &str, lines: &mut Vec<String>) {
    for (label, amount) in [
        ("Subtotal: ", amounts.subtotal),
        ("Tax:      ", amounts.tax),
        ("Paid:     ", amounts.paid),
        ("Balance:  ", amounts.balance),
    ] {
        lines.push(format!("{label}{}", format_money(amount, currency_code)));
    }
    lines.push(String::new());
}

fn push_section(title: &str, body: &str, lines: &mut Vec<String>) {
    if !body.is_empty() {
        lines.extend([title.to_string(), body.to_string(), String::new()]);
    }
}

fn push_payment_details(invoice: &Invoice, book: &InvoiceBook, lines: &mut Vec<String>) {
    let details: Vec<&PaymentAcceptanceDetail> = invoice
        .accepted_payment_detail_ids
        .iter()
        .filter_map(|id| book.payment_acceptance_detail(id))
        .collect();
    if details.is_empty() {
        return;
    }
    lines.push("Payment Acceptance".to_string());
    for detail in details {
        lines.push(format!("{}: {}", detail.kind.label(), detail.label));
        let detail_lines = detail.details.lines().map(str::trim).filter(|line| !line.is_empty());
        lines.extend(detail_lines.map(|line| format!("  {line}")));
    }
    lines.push(String::new());
}
