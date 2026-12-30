//! The `InvoiceGen` command line tool: invoices on this computer, in one JSON file that the Mac app
//! shares.
//!
//! Read it in the order in which a command runs. `command_line` turns arguments into a checked
//! command, `commands` carries it out, `store` reads and writes the file, `book` is what the file
//! holds and the rules for it, and `render` turns one invoice into text or a PDF.
//!
//! `docs/TIGER_STYLE.md` says how this code is written. The rule that matters most: data from
//! outside gives an error that a person can read, and a broken invariant of ours stops the program
//! before it writes.

#![forbid(unsafe_code)]

mod book;
mod calendar;
mod command_line;
mod commands;
mod config;
mod error;
mod identifier;
mod json;
mod limits;
mod money;
mod output;
mod render;
mod store;

pub use commands::run_cli;
pub use error::{CliError, ErrorCode};
pub use money::{format_money, parse_minor_units};
pub use store::default_store_path_for_environment;
