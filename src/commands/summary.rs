use super::Context;
use crate::book::{Invoice, InvoiceStatus};
use crate::error::CliError;
use crate::json;
use crate::money::{checked_sum, format_money};
use crate::output::Facts;

pub fn show(context: &Context) -> Result<String, CliError> {
    let book = context.store.load()?;
    let currency_code = &book.business_profile.currency_code;
    // A damaged store can hold amounts that do not fit. Say so, and still show the rest.
    let money = |amount: Option<i64>| match amount {
        Some(minor_units) => format_money(minor_units, currency_code),
        None => "Amount unavailable".to_string(),
    };
    let outstanding =
        money(checked_sum(book.invoices.iter().map(Invoice::balance_due_minor_units)));
    let paid = money(checked_sum(book.invoices.iter().map(Invoice::paid_minor_units)));
    let is_overdue = |invoice: &&Invoice| invoice.status == InvoiceStatus::Overdue;
    let overdue_count = book.invoices.iter().filter(is_overdue).count();
    let clients_count = book.clients.len();
    assert!(overdue_count <= book.invoices.len());

    let store_path = context.store.path.display().to_string();
    let text = format!(
        "Outstanding: {outstanding}\nPaid to Date: {paid}\nTotal Clients: {clients_count}\n\
         Overdue Invoices: {overdue_count}\nStore: {store_path}\n"
    );
    Ok(Facts {
        names: ["metric", "value"],
        values: [
            ("outstanding", json::string(outstanding)),
            ("paidToDate", json::string(paid)),
            ("totalClients", json::integer(clients_count as i64)),
            ("overdueInvoices", json::integer(overdue_count as i64)),
            ("store", json::string(store_path)),
        ],
        text: &text,
    }
    .render(context.format))
}
