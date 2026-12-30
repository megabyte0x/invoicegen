use super::Context;
use crate::book::InvoiceBook;
use crate::error::{CliError, ErrorCode};
use crate::json;
use crate::output::OutputFormat;
use crate::store::files;
use std::path::Path;

/// One value needs no table, so only JSON differs from the rest.
pub fn path(context: &Context) -> String {
    let path = context.store.path.display().to_string();
    match context.format {
        OutputFormat::Json => json::stringify_pretty(&json::object([("path", json::string(path))])),
        OutputFormat::Text | OutputFormat::Csv | OutputFormat::Tsv => format!("{path}\n"),
    }
}

pub fn export(context: &Context) -> Result<String, CliError> {
    let destination = Path::new(context.arguments.positional("path"));
    context.store.export_to(destination)?;
    Ok(format!("Exported store to {}\n", destination.display()))
}

pub fn restore(context: &Context) -> Result<String, CliError> {
    context.require_force()?;
    let source = Path::new(context.arguments.positional("path"));
    context.store.restore_from(source)?;
    Ok(format!("Restored store from {}\n", source.display()))
}

pub fn seed_sample(context: &Context) -> Result<String, CliError> {
    let path = &context.store.path;
    if files::exists(path)? && !context.arguments.flag("force") {
        return Err(CliError::new(
            ErrorCode::DestructiveActionRequiresForce,
            format!("store already exists: {}", path.display()),
        )
        .with_hint("pass --force to replace it"));
    }
    context.store.save(&InvoiceBook::sample(&context.now))?;
    Ok(format!("Seeded sample data at {}\n", path.display()))
}
