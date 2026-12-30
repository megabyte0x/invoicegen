use super::{contains_ignoring_case, Context};
use crate::book::{Client, InvoiceBook};
use crate::error::CliError;
use crate::json;
use crate::output::Listing;

pub fn run(context: &Context, command: &str) -> Result<String, CliError> {
    match command {
        "list" => list(context),
        "add" => add(context),
        "update" => update(context),
        "delete" => delete(context),
        _ => unreachable!("the table has no client command {command}"),
    }
}

fn list(context: &Context) -> Result<String, CliError> {
    let mut clients = context.store.load()?.clients;
    if let Some(query) = context.arguments.option("query") {
        let query = query.to_lowercase();
        clients.retain(|client| {
            [&client.id, &client.name, &client.email, &client.company]
                .iter()
                .any(|value| contains_ignoring_case(value, &query))
        });
    }
    match context.arguments.option("sort") {
        Some("id") => clients.sort_by(|left, right| left.id.cmp(&right.id)),
        Some("email") => clients.sort_by_key(|client| client.email.to_lowercase()),
        Some("company") => clients.sort_by_key(|client| client.company.to_lowercase()),
        _ => clients.sort_by_key(|client| client.name.to_lowercase()),
    }
    if context.arguments.flag("reverse") {
        clients.reverse();
    }
    Ok(listing(&clients).render(context.format))
}

fn listing(clients: &[Client]) -> Listing<4> {
    let row = |client: &Client| {
        let Client { id, name, email, company, .. } = client.clone();
        [id, name, email, company]
    };
    let json = json::array(clients, |client| {
        json::object([
            ("address", json::string(&client.address)),
            ("company", json::string(&client.company)),
            ("email", json::string(&client.email)),
            ("id", json::string(&client.id)),
            ("name", json::string(&client.name)),
            ("notes", json::string(&client.notes)),
        ])
    });
    Listing {
        names: ["id", "name", "email", "company"],
        titles: ["ID", "Name", "Email", "Company"],
        rows: clients.iter().map(row).collect(),
        json,
    }
}

fn add(context: &Context) -> Result<String, CliError> {
    context.change_book(|book| {
        let mut client = Client::new("New Client".to_string(), &context.now);
        set_fields(context, &mut client);
        let message = format!("Created client {}\n", client.id);
        book.clients.insert(0, client);
        Ok(message)
    })
}

fn update(context: &Context) -> Result<String, CliError> {
    let id = context.arguments.positional("id");
    context.change_book(|book| {
        let index = index(book, id)?;
        let client = &mut book.clients[index];
        set_fields(context, client);
        client.updated_at.clone_from(&context.now);
        Ok(format!("Updated client {id}\n"))
    })
}

/// Invoices and projects of the client stay, without a client.
fn delete(context: &Context) -> Result<String, CliError> {
    context.require_force()?;
    let id = context.arguments.positional("id");
    context.change_book(|book| {
        index(book, id)?;
        book.clients.retain(|client| client.id != id);
        for invoice in &mut book.invoices {
            invoice.client_id.take_if(|client_id| client_id == id);
        }
        for project in &mut book.projects {
            project.client_id.take_if(|client_id| client_id == id);
        }
        Ok(format!("Deleted client {id}\n"))
    })
}

fn set_fields(context: &Context, client: &mut Client) {
    context.set_text("name", &mut client.name);
    context.set_text("company", &mut client.company);
    context.set_text("email", &mut client.email);
    context.set_text("address", &mut client.address);
    context.set_text("notes", &mut client.notes);
}

pub fn index(book: &InvoiceBook, id: &str) -> Result<usize, CliError> {
    let index = book.clients.iter().position(|client| client.id == id);
    index.ok_or_else(|| CliError::not_found("client", id))
}
