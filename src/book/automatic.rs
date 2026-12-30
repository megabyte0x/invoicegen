//! Copies of invoices that repeat, made when they fall due.

use super::{Invoice, InvoiceAutoGenerationSettings, InvoiceBook, InvoiceLineItem};
use crate::calendar::{add_seconds_iso, date_before, is_date, seconds_between_iso};
use crate::error::{CliError, ErrorCode};
use crate::identifier::new_id;
use crate::limits::AUTOMATIC_INVOICES_PER_RUN_MAX;

impl InvoiceBook {
    /// Adds a draft for every period that has passed, moves each source on to its next date, and
    /// gives the drafts.
    ///
    /// If a source is further behind than one run may write, its next date is still in the past
    /// afterwards, and the next run goes on from there.
    pub fn generate_automatic_invoices(&mut self, now: &str) -> Result<&[Invoice], CliError> {
        assert!(is_date(now), "the caller has checked the date");

        // Only the invoices from before the run are sources. A copy never makes copies.
        let sources_count = self.invoices.len();
        for index in 0..sources_count {
            if self.invoices[index].auto_generation.is_enabled {
                self.append_copies(index, now)?;
            }
        }

        let generated = &self.invoices[sources_count..];
        assert!(generated.len() <= sources_count * AUTOMATIC_INVOICES_PER_RUN_MAX as usize);
        assert!(generated.iter().all(|invoice| !invoice.auto_generation.is_enabled));
        Ok(generated)
    }

    fn append_copies(&mut self, index: usize, now: &str) -> Result<(), CliError> {
        let source = self.invoices[index].clone();
        let mut date_next = source.auto_generation.next_generation_date.clone();
        if !is_date(&date_next) {
            // Adding days to it would give the same text again, and with it one copy after another.
            return Err(CliError::new(
                ErrorCode::CommandFailed,
                format!(
                    "the next generation date of invoice {} is not a date: {date_next:?}",
                    source.display_number()
                ),
            )
            .with_hint("set it with invoice update --next-generation-date YYYY-MM-DD"));
        }
        if date_before(now, &date_next) {
            return Ok(());
        }

        for _ in 0..AUTOMATIC_INVOICES_PER_RUN_MAX {
            if date_before(now, &date_next) {
                break;
            }
            let number = self.next_invoice_number(&date_next);
            self.invoices.push(automatic_copy(&source, number, &date_next, now));
            date_next = source.auto_generation.date_after(&date_next);
        }
        self.invoices[index].auto_generation.next_generation_date = date_next;
        self.invoices[index].updated_at = now.to_string();
        Ok(())
    }
}

/// The copy is a draft with new identifiers, no payments, and as many days to pay as the source
/// had.
fn automatic_copy(source: &Invoice, number: String, issue_date: &str, now: &str) -> Invoice {
    let payment_period_seconds =
        seconds_between_iso(&source.issue_date, &source.due_date).unwrap_or(0).max(0);
    let line_items = source
        .line_items
        .iter()
        .map(|item| InvoiceLineItem { id: new_id(), ..item.clone() })
        .collect();

    let mut copy = Invoice::new(number, add_seconds_iso(issue_date, payment_period_seconds), now);
    copy.client_id.clone_from(&source.client_id);
    copy.project_id.clone_from(&source.project_id);
    copy.issue_date = issue_date.to_string();
    copy.currency_code.clone_from(&source.currency_code);
    copy.line_items = line_items;
    copy.notes.clone_from(&source.notes);
    copy.terms.clone_from(&source.terms);
    copy.accepted_payment_detail_ids.clone_from(&source.accepted_payment_detail_ids);

    assert_ne!(copy.id, source.id);
    assert_eq!(copy.auto_generation, InvoiceAutoGenerationSettings::disabled());
    assert!(copy.payments.is_empty());
    copy
}

#[cfg(test)]
mod tests {
    use super::*;

    const NOW: &str = "2026-03-01T00:00:00Z";

    fn book(date_next: &str, interval_days: i64) -> InvoiceBook {
        let due_date = "2026-01-15T00:00:00Z".to_string();
        let mut source = Invoice::new("INV-2026-0001".to_string(), due_date, NOW);
        source.issue_date = "2026-01-01T00:00:00Z".to_string();
        source.auto_generation = InvoiceAutoGenerationSettings {
            is_enabled: true,
            interval_days,
            next_generation_date: date_next.to_string(),
        };
        InvoiceBook { invoices: vec![source], ..InvoiceBook::default() }
    }

    fn dates_of(generated: Result<&[Invoice], CliError>) -> Vec<(String, String)> {
        let invoices = generated.expect("the date is valid").iter();
        invoices.map(|invoice| (invoice.issue_date.clone(), invoice.due_date.clone())).collect()
    }

    #[test]
    fn a_copy_is_made_for_every_period_that_has_passed() {
        let mut book = book("2026-02-01T00:00:00Z", 28);
        let dates = dates_of(book.generate_automatic_invoices(NOW));
        assert_eq!(
            dates,
            [
                ("2026-02-01T00:00:00Z".to_string(), "2026-02-15T00:00:00Z".to_string()),
                ("2026-03-01T00:00:00Z".to_string(), "2026-03-15T00:00:00Z".to_string()),
            ],
        );
        assert_eq!(book.invoices[2].number, "INV-2026-0003");
        assert!(dates_of(book.generate_automatic_invoices(NOW)).is_empty(), "nothing is left");
    }

    #[test]
    fn a_long_absence_is_caught_up_in_several_runs() {
        let mut book = book("2026-01-01T00:00:00Z", 1);
        let counts: Vec<usize> =
            (0..4).map(|_| dates_of(book.generate_automatic_invoices(NOW)).len()).collect();
        assert_eq!(counts, [24, 24, 12, 0]);
    }

    #[test]
    fn a_date_that_cannot_be_read_is_an_error_and_not_a_pile_of_invoices() {
        for date_next in ["", "soon", "2026-13-01"] {
            let mut book = book(date_next, 1);
            assert!(book.generate_automatic_invoices(NOW).is_err());
            assert_eq!(book.invoices.len(), 1);
        }
    }
}
