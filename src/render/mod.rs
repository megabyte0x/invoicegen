//! Turns one invoice into something to send: text, or a PDF.
//!
//! A PDF goes through these files in order. `content` decides what the invoice says, `fonts` picks
//! fonts that have all its letters, `layout` gives every line its place on a page, and `pdf` draws
//! the pages.

mod amounts;
mod block;
mod content;
mod font_files;
mod fonts;
mod layout;
mod letters;
mod pdf;
mod text;

pub use text::render_invoice_text;

use crate::book::{Invoice, InvoiceBook};
use crate::error::{CliError, ErrorCode};
use amounts::Amounts;
use block::{Content, Overflow};
use fonts::{Characters, Fonts, Weight};
use std::collections::BTreeSet;

/// How many of the letters that cannot be drawn an error names.
const CHARACTERS_NAMED_MAX: usize = 10;

pub fn render_invoice_pdf(invoice: &Invoice, book: &InvoiceBook) -> Result<Vec<u8>, CliError> {
    let amounts = Amounts::of(invoice)?;
    let mut content = content::invoice_content(invoice, book, &amounts);
    clean(&mut content);

    let number = invoice.display_number();
    let fonts = Fonts::choose(&characters(&content))
        .map_err(|missing| missing_characters_error(number, &missing))?;
    let pages = layout::lay_out(&content, &fonts);
    let title = format!("Invoice {number}");
    let properties = pdf::Properties { title: &title, author: &book.business_profile.name };
    pdf::write_pdf(&pages, &fonts, &properties).map_err(|error| {
        let message = format!("Cannot draw invoice {number} as a PDF: {error}");
        CliError::new(ErrorCode::CommandFailed, message)
    })
}

fn clean(content: &mut Content) {
    let header = std::iter::once(&mut content.table_header);
    let blocks = content.sections.iter_mut().flat_map(|section| &mut section.blocks);
    for column in header.chain(blocks).flat_map(|block| &mut block.columns) {
        // An amount stays on one line, so a break in a currency code becomes a space.
        let separator = if column.overflow == Overflow::Wrap { "\n" } else { " " };
        for text in &mut column.texts {
            let lines: Vec<String> = text.content.lines().map(letters::clean).collect();
            text.content = lines.join(separator);
        }
    }
}

fn characters(content: &Content) -> Characters {
    let mut characters = Characters::default();
    for text in content.texts() {
        for line in text.content.split('\n') {
            characters.add(line, text.style.weight);
        }
    }
    characters.add("Page 0123456789 of", Weight::Regular);
    characters
}

/// A box in place of a letter would reach the client unseen. So no file is written, and the person
/// is told which letters it is about.
fn missing_characters_error(number: &str, missing: &BTreeSet<char>) -> CliError {
    assert!(!missing.is_empty());
    let named: Vec<String> = missing
        .iter()
        .take(CHARACTERS_NAMED_MAX)
        .map(|character| format!("{character} (U+{:04X})", u32::from(*character)))
        .collect();
    let others_count = missing.len() - named.len();
    let others = if others_count > 0 { format!(" and {others_count} more") } else { String::new() };
    CliError::new(
        ErrorCode::CommandFailed,
        format!(
            "Cannot draw invoice {number} as a PDF: no font on this computer can draw {}{others}",
            named.join(", "),
        ),
    )
    .with_hint("install a font that has them, such as Noto Sans, or take them out of the invoice")
}

/// Gives a name that every file system accepts, whatever is in the invoice number.
pub fn invoice_pdf_file_name(invoice: &Invoice) -> String {
    let mut stem = String::new();
    let mut previous_was_separator = false;
    for character in invoice.number.trim().chars() {
        let is_allowed = character.is_ascii_alphanumeric() || matches!(character, '-' | '_' | '.');
        if is_allowed {
            stem.push(character);
        } else if !previous_was_separator {
            stem.push('-');
        }
        previous_was_separator = !is_allowed;
    }

    let stem = stem.trim_matches(['-', '.', '_']);
    assert!(!stem.contains(['/', '\\']), "a number never leads to another directory");
    if stem.is_empty() {
        "invoice.pdf".to_string()
    } else {
        format!("{stem}.pdf")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn file_names_are_safe() {
        for (number, name) in [
            ("INV-2026-0001", "INV-2026-0001.pdf"),
            (" INV 7/2026 ", "INV-7-2026.pdf"),
            ("../../etc/passwd", "etc-passwd.pdf"),
            ("a  /  b", "a-b.pdf"),
            ("\u{8acb}\u{6c42}", "invoice.pdf"),
            ("", "invoice.pdf"),
            ("...", "invoice.pdf"),
        ] {
            let date = "2026-01-01".to_string();
            let invoice = Invoice::new(number.to_string(), date.clone(), &date);
            assert_eq!(invoice_pdf_file_name(&invoice), name, "{number:?}");
        }
    }
}
