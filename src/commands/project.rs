use super::{client, contains_ignoring_case, parse_reference, Context};
use crate::book::{InvoiceBook, Project};
use crate::error::CliError;
use crate::json::{self, JsonValue};
use crate::money::{format_money, parse_minor_units};
use crate::output::Listing;

pub fn run(context: &Context, command: &str) -> Result<String, CliError> {
    match command {
        "list" => list(context),
        "add" => add(context),
        "update" => update(context),
        "delete" => delete(context),
        _ => unreachable!("the table has no project command {command}"),
    }
}

fn list(context: &Context) -> Result<String, CliError> {
    let book = context.store.load()?;
    let mut projects: Vec<&Project> = book.projects.iter().collect();
    if let Some(query) = context.arguments.option("query") {
        let query = query.to_lowercase();
        projects.retain(|project| {
            let client = client_of(project, &book).unwrap_or("");
            [&project.id, &project.name, &project.summary, client]
                .iter()
                .any(|value| contains_ignoring_case(value, &query))
        });
    }
    if let Some(client_id) = context.arguments.option("client") {
        let client_id = parse_reference(client_id);
        projects.retain(|project| project.client_id == client_id);
    }
    match context.arguments.option("sort") {
        Some("id") => projects.sort_by(|left, right| left.id.cmp(&right.id)),
        Some("rate") => projects.sort_by_key(|project| project.hourly_rate_minor_units),
        _ => projects.sort_by_key(|project| project.name.to_lowercase()),
    }
    if context.arguments.flag("reverse") {
        projects.reverse();
    }
    Ok(listing(&projects, &book).render(context.format))
}

fn listing(projects: &[&Project], book: &InvoiceBook) -> Listing<4> {
    let client = |project: &Project| client_of(project, book).unwrap_or("No client").to_string();
    let rate =
        |project: &Project| format_money(project.hourly_rate_minor_units, &project.currency_code);
    let row = |project: &&Project| {
        [project.id.clone(), project.name.clone(), client(project), rate(project)]
    };
    let json = json::array(projects, |project| {
        let mut entry = json::object([
            ("client", json::string(client(project))),
            ("currencyCode", json::string(&project.currency_code)),
            ("hourlyRateMinorUnits", json::integer(project.hourly_rate_minor_units)),
            ("id", json::string(&project.id)),
            ("name", json::string(&project.name)),
            ("rate", json::string(rate(project))),
            ("summary", json::string(&project.summary)),
        ]);
        if let (JsonValue::Object(entries), Some(client_id)) = (&mut entry, &project.client_id) {
            entries.insert("clientId".to_string(), json::string(client_id));
        }
        entry
    });
    Listing {
        names: ["id", "name", "client", "rate"],
        titles: ["ID", "Name", "Client", "Rate"],
        rows: projects.iter().map(row).collect(),
        json,
    }
}

fn client_of<'a>(project: &Project, book: &'a InvoiceBook) -> Option<&'a str> {
    let client = book.client(project.client_id.as_deref()?)?;
    Some(&client.name)
}

fn add(context: &Context) -> Result<String, CliError> {
    context.change_book(|book| {
        let currency_code = book.business_profile.currency_code.clone();
        let mut project = Project::new("New Project".to_string(), currency_code, &context.now);
        set_fields(context, book, &mut project)?;
        let message = format!("Created project {}\n", project.id);
        book.projects.insert(0, project);
        Ok(message)
    })
}

fn update(context: &Context) -> Result<String, CliError> {
    let id = context.arguments.positional("id");
    context.change_book(|book| {
        let index = index(book, id)?;
        let mut project = book.projects[index].clone();
        set_fields(context, book, &mut project)?;
        project.updated_at.clone_from(&context.now);
        book.projects[index] = project;
        Ok(format!("Updated project {id}\n"))
    })
}

/// Invoices for the project stay, without a project.
fn delete(context: &Context) -> Result<String, CliError> {
    context.require_force()?;
    let id = context.arguments.positional("id");
    context.change_book(|book| {
        index(book, id)?;
        book.projects.retain(|project| project.id != id);
        for invoice in &mut book.invoices {
            invoice.project_id.take_if(|project_id| project_id == id);
        }
        Ok(format!("Deleted project {id}\n"))
    })
}

fn set_fields(
    context: &Context,
    book: &InvoiceBook,
    project: &mut Project,
) -> Result<(), CliError> {
    context.set_text("name", &mut project.name);
    context.set_text("summary", &mut project.summary);
    context.set_text("currency", &mut project.currency_code);
    if let Some(rate) = context.arguments.option("rate") {
        project.hourly_rate_minor_units = parse_minor_units(rate)?;
    }
    if let Some(client_id) = context.arguments.option("client") {
        project.client_id = parse_reference(client_id);
        if let Some(client_id) = &project.client_id {
            client::index(book, client_id)?;
        }
    }
    Ok(())
}

pub fn index(book: &InvoiceBook, id: &str) -> Result<usize, CliError> {
    let index = book.projects.iter().position(|project| project.id == id);
    index.ok_or_else(|| CliError::not_found("project", id))
}
