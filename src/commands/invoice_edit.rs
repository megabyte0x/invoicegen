//! Commands that change an invoice, apart from its line items.

use super::invoice::{index, parse_status};
use super::{client, parse_reference, payment_detail, project, Context};
use crate::book::{
    Invoice, InvoiceAutoGenerationSettings, InvoiceBook, InvoiceLineItem, InvoiceStatus, Payment,
};
use crate::calendar::{add_days_iso, normalize_date_input};
use crate::error::{CliError, ErrorCode};
use crate::money::parse_minor_units;

pub fn add(context: &Context) -> Result<String, CliError> {
    context.change_book(|book| {
        let invoice = new_invoice(context, book)?;
        let message = format!("Created invoice {}\n", invoice.id);
        book.invoices.insert(0, invoice);
        Ok(message)
    })
}

/// Starts from what the business profile says, and then applies what the person typed.
fn new_invoice(context: &Context, book: &InvoiceBook) -> Result<Invoice, CliError> {
    let arguments = &context.arguments;
    let profile = &book.business_profile;
    let issue_date = match arguments.option("issue-date") {
        Some(date) => normalize_date_input(date)?,
        None => context.now.clone(),
    };
    let due_date = add_days_iso(&issue_date, profile.payment_terms_days_clamped());
    let number = match arguments.option("number") {
        Some(number) => number.to_string(),
        None => book.next_invoice_number(&issue_date),
    };

    let mut invoice = Invoice::new(number, due_date, &context.now);
    invoice.currency_code.clone_from(&profile.currency_code);
    invoice.terms = format!("Net {}.", profile.payment_terms_days);
    if arguments.option("client").is_none() {
        invoice.client_id = book.clients.first().map(|client| client.id.clone());
    }
    set_fields(context, book, &mut invoice)?;
    invoice.issue_date = issue_date;
    if !arguments.flag("no-default-item") {
        invoice.line_items.push(InvoiceLineItem::new("Professional services".to_string(), 0));
    }
    Ok(invoice)
}

pub fn update(context: &Context) -> Result<String, CliError> {
    let id = context.arguments.positional("id-or-number");
    context.change_book(|book| {
        let index = index(book, id)?;
        let mut invoice = book.invoices[index].clone();
        set_fields(context, book, &mut invoice)?;
        invoice.updated_at.clone_from(&context.now);
        book.invoices[index] = invoice;
        Ok(format!("Updated invoice {id}\n"))
    })
}

pub fn delete(context: &Context) -> Result<String, CliError> {
    context.require_force()?;
    context.change_book(|book| {
        let index = index(book, context.arguments.positional("id-or-number"))?;
        let invoice = book.invoices.remove(index);
        Ok(format!("Deleted invoice {}\n", invoice.id))
    })
}

pub fn mark_sent(context: &Context) -> Result<String, CliError> {
    change_invoice(context, "Marked invoice sent {id}", |invoice| {
        invoice.status = InvoiceStatus::Sent;
        Ok(())
    })
}

pub fn set_status(context: &Context) -> Result<String, CliError> {
    change_invoice(context, "Updated invoice {id}", |invoice| {
        invoice.status = parse_status(context.arguments.positional("status"));
        Ok(())
    })
}

pub fn mark_paid(context: &Context) -> Result<String, CliError> {
    change_invoice(context, "Marked invoice {id} paid", |invoice| {
        let amount_minor_units = match context.arguments.option("amount") {
            Some(amount) => parse_minor_units(amount)?,
            // An amount of zero, also for a balance that cannot be calculated, does not pass
            // validation, so nothing is saved.
            None => invoice.balance_due_minor_units().unwrap_or(0),
        };
        let mut payment = Payment::new(amount_minor_units, &context.now);
        context.set_text("reference", &mut payment.reference);
        context.set_text("notes", &mut payment.notes);
        invoice.payments.push(payment);
        Ok(())
    })
}

pub fn mark_unpaid(context: &Context) -> Result<String, CliError> {
    change_invoice(context, "Marked invoice {id} unpaid", |invoice| {
        invoice.mark_unpaid(&context.now);
        Ok(())
    })
}

pub fn accept_payment(context: &Context) -> Result<String, CliError> {
    let id = context.arguments.positional("id-or-number");
    let payment_detail_id = context.arguments.positional("payment-detail-id");
    context.change_book(|book| {
        payment_detail::index(book, payment_detail_id)?;
        let index = index(book, id)?;
        let accepted_ids = &mut book.invoices[index].accepted_payment_detail_ids;
        if !accepted_ids.iter().any(|accepted_id| accepted_id == payment_detail_id) {
            accepted_ids.push(payment_detail_id.to_string());
        }
        Ok(format!("Attached payment detail {payment_detail_id} to invoice {id}\n"))
    })
}

pub fn detach_payment(context: &Context) -> Result<String, CliError> {
    let id = context.arguments.positional("id-or-number");
    let payment_detail_id = context.arguments.positional("payment-detail-id");
    context.change_book(|book| {
        let index = index(book, id)?;
        let accepted_ids = &mut book.invoices[index].accepted_payment_detail_ids;
        accepted_ids.retain(|accepted_id| accepted_id != payment_detail_id);
        Ok(format!("Detached payment detail {payment_detail_id} from invoice {id}\n"))
    })
}

/// Changes one invoice. In the message, `{id}` stands for what the person typed to name it.
fn change_invoice(
    context: &Context,
    message: &str,
    change: impl FnOnce(&mut Invoice) -> Result<(), CliError>,
) -> Result<String, CliError> {
    assert!(message.contains("{id}"));
    let id = context.arguments.positional("id-or-number");
    context.change_book(|book| {
        let index = index(book, id)?;
        change(&mut book.invoices[index])?;
        Ok(message.replace("{id}", id) + "\n")
    })
}

fn set_fields(
    context: &Context,
    book: &InvoiceBook,
    invoice: &mut Invoice,
) -> Result<(), CliError> {
    let arguments = &context.arguments;
    context.set_text("number", &mut invoice.number);
    context.set_text("currency", &mut invoice.currency_code);
    context.set_text("notes", &mut invoice.notes);
    context.set_text("terms", &mut invoice.terms);
    if let Some(client_id) = arguments.option("client") {
        invoice.client_id = parse_reference(client_id);
        if let Some(client_id) = &invoice.client_id {
            client::index(book, client_id)?;
        }
    }
    if let Some(project_id) = arguments.option("project") {
        invoice.project_id = parse_reference(project_id);
        if let Some(project_id) = &invoice.project_id {
            project::index(book, project_id)?;
        }
    }
    if let Some(date) = arguments.option("issue-date") {
        invoice.issue_date = normalize_date_input(date)?;
    }
    if let Some(date) = arguments.option("due-date") {
        invoice.due_date = normalize_date_input(date)?;
    }
    if let Some(status) = arguments.option("status") {
        invoice.status = parse_status(status);
    }
    set_auto_generation(context, &mut invoice.auto_generation)
}

fn set_auto_generation(
    context: &Context,
    settings: &mut InvoiceAutoGenerationSettings,
) -> Result<(), CliError> {
    let arguments = &context.arguments;
    let enable = arguments.flag("auto-generate");
    let disable = arguments.flag("disable-auto-generate");
    if enable && disable {
        return Err(CliError::new(
            ErrorCode::InvalidArguments,
            "--auto-generate and --disable-auto-generate cannot be used together",
        )
        .with_hint("choose one automatic generation mode"));
    }

    let was_enabled = settings.is_enabled;
    settings.is_enabled = (was_enabled || enable) && !disable;
    let interval_changed = arguments.option("auto-interval-days").is_some();
    if let Some(days) = arguments.option("auto-interval-days") {
        let interval_days = days.parse().map_err(|_| {
            CliError::invalid_value(format!("invalid integer for --auto-interval-days: {days}"))
        })?;
        settings.interval_days =
            InvoiceAutoGenerationSettings::interval_days_clamped(interval_days);
    }
    if let Some(date) = arguments.option("next-generation-date") {
        settings.next_generation_date = normalize_date_input(date)?;
        return Ok(());
    }
    if !settings.is_enabled {
        return Ok(());
    }

    // Nobody chose the next date, so count one interval from today when the old date no longer
    // makes sense: the invoice did not repeat before, the date has passed, or the interval is new.
    let is_stale = !was_enabled || settings.next_generation_date <= context.now;
    if interval_changed || (enable && is_stale) {
        settings.next_generation_date = settings.date_after(&context.now);
    }
    Ok(())
}
