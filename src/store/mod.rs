//! The invoices on disk, in one JSON file that the Mac app shares.
//!
//! Every write follows one rule: at each moment there is a good store or a good backup on disk,
//! also when the power fails or the disk is full halfway.

pub mod files;
pub mod location;

pub use location::default_store_path_for_environment;

use crate::book::InvoiceBook;
use crate::calendar::now_iso;
use crate::error::{CliError, ErrorCode};
use crate::json;
use crate::limits::STORE_SIZE_BYTES_MAX;
use location::{default_store_path, legacy_store_path, Environment};
use std::env::consts::OS;
use std::path::{Path, PathBuf};

pub struct InvoiceStore {
    pub path: PathBuf,
    legacy_path: Option<PathBuf>,
}

impl InvoiceStore {
    pub fn at(path: PathBuf) -> Self {
        Self { path, legacy_path: None }
    }

    pub fn in_default_place(environment: &Environment) -> Self {
        Self {
            path: default_store_path(OS, environment),
            legacy_path: legacy_store_path(OS, environment),
        }
    }

    /// Reads the store. A store that does not exist yet is an empty book. A store that is there and
    /// cannot be read is an error and never an empty book, because the next save would then replace
    /// someone's invoices with nothing.
    pub fn load(&self) -> Result<InvoiceBook, CliError> {
        self.migrate_legacy_store_if_needed()?;
        if files::exists(&self.path)? {
            read_book(&self.path)
        } else {
            Ok(InvoiceBook::default())
        }
    }

    pub fn save(&self, book: &InvoiceBook) -> Result<(), CliError> {
        book.validate_for_save()?;
        let text = encode_verified(book);
        if text.len() as u64 > STORE_SIZE_BYTES_MAX {
            return Err(CliError::new(
                ErrorCode::CommandFailed,
                format!("the store would grow beyond {STORE_SIZE_BYTES_MAX} bytes"),
            ));
        }

        // Nothing on disk has been touched up to here.
        files::create_directory_of(&self.path)?;
        if files::exists(&self.path)? {
            self.back_up()?;
        }
        files::replace(&self.path, text.as_bytes())
    }

    /// Writes a copy of the store. The store is read first, so that a damaged one is not handed out
    /// as a backup.
    pub fn export_to(&self, destination: &Path) -> Result<(), CliError> {
        self.load()?;
        if self.path == destination {
            return Ok(());
        }
        files::create_directory_of(destination)?;
        if files::exists(&self.path)? {
            files::replace_with_copy(destination, &self.path)
        } else {
            files::replace(destination, encode_verified(&InvoiceBook::default()).as_bytes())
        }
    }

    pub fn restore_from(&self, source: &Path) -> Result<(), CliError> {
        // The whole backup is in memory before the save begins. It may be the very file that the
        // save replaces with a new backup.
        let book = read_book(source)?;
        self.save(&book)
    }

    /// The old file stays where it is.
    fn migrate_legacy_store_if_needed(&self) -> Result<(), CliError> {
        let Some(legacy_path) = &self.legacy_path else {
            return Ok(());
        };
        if files::exists(&self.path)? || !files::exists(legacy_path)? {
            return Ok(());
        }
        self.save(&read_book(legacy_path)?)
    }

    /// Keeps the store that is about to be replaced.
    ///
    /// Only a store that can be read becomes the backup. When someone replaces a damaged store with
    /// sample data or a restored file, the backup may hold the last good copy of their invoices, so
    /// the damaged one is set aside under another name.
    fn back_up(&self) -> Result<(), CliError> {
        let suffix = if read_book(&self.path).is_ok() { "bak" } else { "unreadable" };
        files::replace_with_copy(&files::with_suffix(&self.path, suffix), &self.path)
    }
}

fn read_book(path: &Path) -> Result<InvoiceBook, CliError> {
    let text = files::read_text(path, STORE_SIZE_BYTES_MAX, ErrorCode::InvalidStore)?;
    let mut book =
        json::parse(&text).and_then(|value| InvoiceBook::decode(&value)).map_err(|reason| {
            CliError::new(
                ErrorCode::InvalidStore,
                format!("cannot read the store at {}: {reason}", path.display()),
            )
            .with_hint("nothing was changed; the last good copy may be next to it, ending in .bak")
        })?;
    book.refresh_invoice_statuses(&now_iso());
    Ok(book)
}

/// Encodes a book and proves that the text holds it, before anything replaces the store on disk.
///
/// The book has passed validation, so a difference is a mistake in this program. Stopping leaves
/// the old store as it was. Writing on would lose whatever the difference is.
fn encode_verified(book: &InvoiceBook) -> String {
    let text = json::stringify_pretty(&book.encode());
    let value = json::parse(&text).expect("what we write, we can read");
    let book_read = InvoiceBook::decode(&value).expect("what we write, we can read");
    assert!(book_read == *book, "the store text must hold the whole book");
    text
}
