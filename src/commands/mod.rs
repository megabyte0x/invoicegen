//! Carries out the command that the command line names.

mod client;
mod config;
mod invoice;
mod invoice_edit;
mod invoice_item;
mod payment_detail;
mod profile;
mod project;
mod store;
mod summary;

use crate::book::InvoiceBook;
use crate::calendar::now_iso;
use crate::command_line::{self, Arguments, CommandSpec, Invocation, ROOT};
use crate::config::{default_config_path, CliConfig};
use crate::error::{CliError, ErrorCode};
use crate::output::OutputFormat;
use crate::store::location::Environment;
use crate::store::InvoiceStore;
use std::env::{self, consts::OS};
use std::path::PathBuf;

/// What every command gets.
struct Context {
    arguments: Arguments,
    config: CliConfig,
    config_path: PathBuf,
    format: OutputFormat,
    store: InvoiceStore,
    /// One moment for the whole command, so that everything it writes has the same time.
    now: String,
}

/// Runs the tool with the arguments after its own name, and gives what it prints.
pub fn run_cli(arguments: impl IntoIterator<Item = String>) -> Result<String, CliError> {
    let arguments: Vec<String> = arguments.into_iter().collect();
    match command_line::parse(&arguments)? {
        Invocation::Print(text) => Ok(text),
        Invocation::Run(arguments) => run(arguments),
    }
}

fn run(arguments: Arguments) -> Result<String, CliError> {
    if arguments.path == ["completion"] {
        // This one runs while a shell starts, so it must work without a config or a store.
        return Ok(command_line::completion_script(arguments.positional("shell")));
    }
    let context = context(arguments)?;
    match context.arguments.path.as_slice() {
        ["config", "path"] => Ok(config::path(&context)),
        ["config", "show"] => Ok(config::show(&context)),
        ["config", "set"] => config::set(&context),
        // `store` alone has always been short for `store path`.
        ["store", "path"] | ["store"] => Ok(store::path(&context)),
        ["store", "export"] => store::export(&context),
        ["store", "restore"] => store::restore(&context),
        ["seed-sample"] => store::seed_sample(&context),
        ["summary"] => summary::show(&context),
        ["profile", "show"] => profile::show(&context),
        ["profile", "set"] => profile::set(&context),
        ["client", command] => client::run(&context, command),
        ["project", command] => project::run(&context, command),
        ["payment-detail", command] => payment_detail::run(&context, command),
        ["invoice", command] => invoice::run(&context, command),
        [group] => Err(missing_command(group)),
        path => unreachable!("the table has no command {path:?}"),
    }
}

fn context(arguments: Arguments) -> Result<Context, CliError> {
    // Names and values that are not Unicode are left out. No variable that matters here has one,
    // and `env::vars` would stop the program over it.
    let variables: Vec<(String, String)> = env::vars_os()
        .filter_map(|(name, value)| Some((name.into_string().ok()?, value.into_string().ok()?)))
        .collect();
    let variables: Vec<(&str, &str)> =
        variables.iter().map(|(name, value)| (name.as_str(), value.as_str())).collect();
    let environment = Environment::new(&variables);

    let config_path = match &arguments.config_path {
        Some(path) => PathBuf::from(path),
        None => default_config_path(OS, &environment),
    };
    let config = CliConfig::load(&config_path)?;
    let store_path = arguments.store_path.as_ref().map(PathBuf::from);
    let store = match store_path.or_else(|| config.store_path.clone()) {
        Some(path) => InvoiceStore::at(path),
        None => InvoiceStore::in_default_place(&environment),
    };
    let format = match &arguments.format {
        Some(name) => OutputFormat::parse(name).expect("the parser accepts only known formats"),
        None => config.output_format.unwrap_or(OutputFormat::Text),
    };
    Ok(Context { arguments, config, config_path, format, store, now: now_iso() })
}

impl Context {
    /// Loads the store, lets `change` work on it, and saves it. If either fails, the store on disk
    /// stays as it was.
    fn change_book(
        &self,
        change: impl FnOnce(&mut InvoiceBook) -> Result<String, CliError>,
    ) -> Result<String, CliError> {
        let mut book = self.store.load()?;
        let message = change(&mut book)?;
        book.refresh_invoice_statuses(&self.now);
        self.store.save(&book)?;
        Ok(message)
    }

    /// Deleting and replacing need a second word, because there is no undo.
    fn require_force(&self) -> Result<(), CliError> {
        if self.arguments.flag("force") {
            return Ok(());
        }
        Err(CliError::new(
            ErrorCode::DestructiveActionRequiresForce,
            "refusing to run a destructive action without confirmation",
        )
        .with_hint("pass --force to confirm"))
    }

    /// Overwrites a text if the option for it was given.
    fn set_text(&self, option: &str, target: &mut String) {
        if let Some(value) = self.arguments.option(option) {
            *target = value.to_string();
        }
    }
}

fn missing_command(group: &str) -> CliError {
    assert!(ROOT.subcommand(group).is_some_and(CommandSpec::is_group));
    CliError::new(ErrorCode::MissingArgument, format!("missing {group} command"))
}

/// Several words mean "nobody", so that a reference can be taken away.
fn parse_reference(value: &str) -> Option<String> {
    let is_nobody = matches!(value, "" | "none" | "null" | "unassigned");
    (!is_nobody).then(|| value.to_string())
}

fn contains_ignoring_case(value: &str, query_lowercase: &str) -> bool {
    value.to_lowercase().contains(query_lowercase)
}
