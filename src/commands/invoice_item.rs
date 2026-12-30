//! Commands that change the line items of an invoice.

use super::invoice::index;
use super::Context;
use crate::book::{Invoice, InvoiceLineItem};
use crate::error::CliError;
use crate::money::parse_minor_units;

pub fn add(context: &Context) -> Result<String, CliError> {
    change_invoice(context, |invoice| {
        let mut item = InvoiceLineItem::new("New Item".to_string(), 0);
        set_fields(context, &mut item)?;
        let message = format!("Created line item {}\n", item.id);
        invoice.line_items.push(item);
        Ok(message)
    })
}

pub fn update(context: &Context) -> Result<String, CliError> {
    let item_id = context.arguments.positional("item-id");
    change_invoice(context, |invoice| {
        let index = item_index(invoice, item_id)?;
        set_fields(context, &mut invoice.line_items[index])?;
        Ok(format!("Updated line item {item_id}\n"))
    })
}

pub fn delete(context: &Context) -> Result<String, CliError> {
    context.require_force()?;
    let item_id = context.arguments.positional("item-id");
    change_invoice(context, |invoice| {
        item_index(invoice, item_id)?;
        invoice.line_items.retain(|item| item.id != item_id);
        Ok(format!("Deleted line item {item_id}\n"))
    })
}

fn change_invoice(
    context: &Context,
    change: impl FnOnce(&mut Invoice) -> Result<String, CliError>,
) -> Result<String, CliError> {
    context.change_book(|book| {
        let index = index(book, context.arguments.positional("id-or-number"))?;
        change(&mut book.invoices[index])
    })
}

fn set_fields(context: &Context, item: &mut InvoiceLineItem) -> Result<(), CliError> {
    context.set_text("title", &mut item.title);
    context.set_text("details", &mut item.details);
    context.set_text("tax-code", &mut item.tax_code);
    if let Some(quantity) = context.arguments.option("quantity") {
        item.quantity = parse_number(quantity, "quantity")?;
    }
    if let Some(unit_price) = context.arguments.option("unit-price") {
        item.unit_price_minor_units = parse_minor_units(unit_price)?;
    }
    if let Some(tax_rate) = context.arguments.option("tax-rate") {
        item.tax_rate_percent = parse_number(tax_rate, "tax-rate")?;
    }
    Ok(())
}

/// Whether the number makes sense is for the validation to say, which also knows the limits.
fn parse_number(value: &str, option: &str) -> Result<f64, CliError> {
    let invalid = |_| CliError::invalid_value(format!("invalid number for --{option}: {value}"));
    value.parse().map_err(invalid)
}

fn item_index(invoice: &Invoice, item_id: &str) -> Result<usize, CliError> {
    let index = invoice.line_items.iter().position(|item| item.id == item_id);
    index.ok_or_else(|| CliError::not_found("line item", item_id))
}
