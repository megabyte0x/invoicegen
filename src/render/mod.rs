//! Turns one invoice into something to send: text, or a PDF of that text.

mod pdf;
mod text;

pub use text::render_invoice_text;

use crate::book::{Invoice, InvoiceBook};
use crate::error::CliError;

pub fn render_invoice_pdf(invoice: &Invoice, book: &InvoiceBook) -> Result<Vec<u8>, CliError> {
    let text = render_invoice_text(invoice, book)?;
    Ok(pdf::render_text_pdf(&text))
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
