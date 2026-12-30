//! An invoice as plain text. The Mac app copies the same text, so both read the same.

use crate::book::{Client, Invoice, InvoiceBook, InvoiceLineItem, PaymentAcceptanceDetail};
use crate::calendar::format_date_medium;
use crate::error::{CliError, ErrorCode};
use crate::money::{checked_sum, format_money};

const RULE_COLUMNS: usize = 72;

/// Every amount on the invoice, calculated before the first line is written. An invoice with one
/// amount missing or wrong must never leave the program.
struct Amounts {
    line_totals: Vec<i64>,
    subtotal: i64,
    tax: i64,
    paid: i64,
    balance: i64,
}

pub fn render_invoice_text(invoice: &Invoice, book: &InvoiceBook) -> Result<String, CliError> {
    let amounts = calculate_amounts(invoice)?;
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

fn calculate_amounts(invoice: &Invoice) -> Result<Amounts, CliError> {
    let number = invoice.display_number();
    let mut line_totals: Vec<i64> = Vec::with_capacity(invoice.line_items.len());
    for (index, item) in invoice.line_items.iter().enumerate() {
        let Some(total) = item.total_minor_units() else {
            let title = item.title.trim();
            let label = if title.is_empty() {
                format!("line item {}", index + 1)
            } else {
                format!("line item {title:?}")
            };
            return Err(CliError::new(
                ErrorCode::CommandFailed,
                format!(
                    "Cannot render invoice {number}: {label} is outside the supported amount \
                     range. Reduce its quantity, unit price, or tax rate."
                ),
            ));
        };
        line_totals.push(total);
    }

    let sums = (
        invoice.subtotal_minor_units(),
        invoice.tax_minor_units(),
        invoice.paid_minor_units(),
        invoice.balance_due_minor_units(),
    );
    let (Some(subtotal), Some(tax), Some(paid), Some(balance)) = sums else {
        return Err(CliError::new(
            ErrorCode::CommandFailed,
            format!(
                "Cannot render invoice {number}: its aggregate subtotal, tax, payments, or \
                 balance is outside the supported amount range. Reduce the invoice amounts."
            ),
        ));
    };
    assert!(balance >= 0);
    // The store has not been validated, so the lines alone may add up to more than fits.
    let lines_total = checked_sum(line_totals.iter().copied().map(Some));
    let is_same_total = lines_total.is_none() || lines_total == invoice.total_minor_units();
    assert!(is_same_total, "the lines add up to the total");
    Ok(Amounts { line_totals, subtotal, tax, paid, balance })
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

/// Writes a quantity or a tax rate: whole numbers without decimals, others with two.
fn format_quantity(value: f64) -> String {
    // Adding zero turns a negative zero into a plain one.
    let value = value + 0.0;
    if value.fract() == 0.0 {
        format!("{value:.0}")
    } else {
        format!("{value:.2}")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn quantities_read_naturally() {
        for (value, text) in
            [(1.0, "1"), (1.5, "1.50"), (0.125, "0.12"), (-0.0, "0"), (1_000_000.0, "1000000")]
        {
            assert_eq!(format_quantity(value), text);
        }
    }
}
