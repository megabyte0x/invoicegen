use super::{contains_ignoring_case, Context};
use crate::book::{InvoiceBook, PaymentAcceptanceDetail, PaymentAcceptanceKind};
use crate::error::CliError;
use crate::json;
use crate::output::Listing;

pub fn run(context: &Context, command: &str) -> Result<String, CliError> {
    match command {
        "list" => list(context),
        "add" => add(context),
        "update" => update(context),
        "delete" => delete(context),
        _ => unreachable!("the table has no payment-detail command {command}"),
    }
}

fn list(context: &Context) -> Result<String, CliError> {
    let mut details = context.store.load()?.payment_acceptance_details;
    if let Some(query) = context.arguments.option("query") {
        let query = query.to_lowercase();
        details.retain(|detail| {
            [&detail.id, detail.kind.as_str(), &detail.label, &detail.details]
                .iter()
                .any(|value| contains_ignoring_case(value, &query))
        });
    }
    let row = |detail: &PaymentAcceptanceDetail| {
        [detail.id.clone(), detail.kind.label().to_string(), detail.label.clone()]
    };
    let json = json::array(&details, |detail| {
        json::object([
            ("details", json::string(&detail.details)),
            ("id", json::string(&detail.id)),
            ("kind", json::string(detail.kind.as_str())),
            ("label", json::string(&detail.label)),
        ])
    });
    let listing = Listing {
        names: ["id", "kind", "label"],
        titles: ["ID", "Kind", "Label"],
        rows: details.iter().map(row).collect(),
        json,
    };
    Ok(listing.render(context.format))
}

fn add(context: &Context) -> Result<String, CliError> {
    context.change_book(|book| {
        let kind = kind(context).unwrap_or(PaymentAcceptanceKind::BankDetails);
        let mut detail = PaymentAcceptanceDetail::new(kind, &context.now);
        set_fields(context, &mut detail);
        let message = format!("Created payment detail {}\n", detail.id);
        book.payment_acceptance_details.push(detail);
        Ok(message)
    })
}

fn update(context: &Context) -> Result<String, CliError> {
    let id = context.arguments.positional("id");
    context.change_book(|book| {
        let index = index(book, id)?;
        let detail = &mut book.payment_acceptance_details[index];
        if let Some(kind) = kind(context) {
            detail.kind = kind;
        }
        set_fields(context, detail);
        detail.updated_at.clone_from(&context.now);
        Ok(format!("Updated payment detail {id}\n"))
    })
}

fn delete(context: &Context) -> Result<String, CliError> {
    context.require_force()?;
    let id = context.arguments.positional("id");
    context.change_book(|book| {
        index(book, id)?;
        book.payment_acceptance_details.retain(|detail| detail.id != id);
        for invoice in &mut book.invoices {
            invoice.accepted_payment_detail_ids.retain(|detail_id| detail_id != id);
        }
        Ok(format!("Deleted payment detail {id}\n"))
    })
}

fn kind(context: &Context) -> Option<PaymentAcceptanceKind> {
    let name = context.arguments.option("kind")?;
    Some(PaymentAcceptanceKind::parse(name).expect("the parser accepts only known kinds"))
}

fn set_fields(context: &Context, detail: &mut PaymentAcceptanceDetail) {
    context.set_text("label", &mut detail.label);
    context.set_text("details", &mut detail.details);
    let lines = context.arguments.option_all("detail");
    if !lines.is_empty() {
        detail.details = lines.join("\n");
    }
}

pub fn index(book: &InvoiceBook, id: &str) -> Result<usize, CliError> {
    let index = book.payment_acceptance_details.iter().position(|detail| detail.id == id);
    index.ok_or_else(|| CliError::not_found("payment detail", id))
}
