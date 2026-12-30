//! Invoice numbers have the form INV-2026-0001: a fixed prefix, the year, and a sequence.

use super::{Invoice, InvoiceBook};
use crate::calendar::year_from_date;
use std::collections::BTreeSet;

const YEAR_UNKNOWN: i64 = 1970;

impl InvoiceBook {
    /// Proposes the number after the highest one of the year. People may type any number they
    /// like, so the numbers in the book are data from outside: some do not follow the form, and
    /// one can end in the largest integer there is.
    pub fn next_invoice_number(&self, date: &str) -> String {
        let year = year_from_date(date).unwrap_or(YEAR_UNKNOWN);
        let prefix = format!("INV-{year}-");
        let sequence = sequence_next(&self.invoice_sequences(&prefix));
        let number = format!("{prefix}{sequence:04}");

        let number_key = Invoice::number_key(&number);
        let is_taken =
            self.invoices.iter().any(|invoice| Invoice::number_key(&invoice.number) == number_key);
        assert!(!is_taken, "a proposed number is always free");
        number
    }

    /// Compares keys and not text, because " inv-2026-0007" takes the same number as
    /// "INV-2026-0007" when the book is saved.
    fn invoice_sequences(&self, prefix: &str) -> BTreeSet<i64> {
        let prefix_key = Invoice::number_key(prefix);
        assert!(!prefix_key.is_empty());
        let mut sequences = BTreeSet::new();
        for invoice in &self.invoices {
            let number_key = Invoice::number_key(&invoice.number);
            let Some(suffix) = number_key.strip_prefix(&prefix_key) else {
                continue;
            };
            if let Ok(sequence) = suffix.parse::<i64>() {
                if sequence >= 0 {
                    sequences.insert(sequence);
                }
            }
        }
        sequences
    }
}

fn sequence_next(sequences: &BTreeSet<i64>) -> i64 {
    let last = sequences.last().copied().unwrap_or(0);
    if let Some(next) = last.checked_add(1) {
        return next;
    }
    // There is nothing after the largest integer, so take the first gap. Among one more candidate
    // than there are sequences, one is free.
    let candidates_count = sequences.len() as i64 + 1;
    (1..=candidates_count)
        .find(|candidate| !sequences.contains(candidate))
        .expect("a set cannot contain more numbers than it has members")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn next_after(numbers: &[&str]) -> String {
        let mut book = InvoiceBook::default();
        for number in numbers {
            let date = "2026-01-01".to_string();
            book.invoices.push(Invoice::new((*number).to_string(), date.clone(), &date));
        }
        book.next_invoice_number("2026-05-01T00:00:00Z")
    }

    #[test]
    fn proposed_numbers_follow_the_highest_of_the_year() {
        assert_eq!(next_after(&[]), "INV-2026-0001");
        assert_eq!(next_after(&["INV-2026-0009", "INV-2026-0002"]), "INV-2026-0010");
        assert_eq!(next_after(&["INV-2025-0009", "INV-2026-x", "A-7"]), "INV-2026-0001");
        assert_eq!(next_after(&["INV-2026-12345"]), "INV-2026-12346");
        assert_eq!(next_after(&[" inv-2026-0007 "]), "INV-2026-0008");
        assert_eq!(next_after(&["INV-2026--5"]), "INV-2026-0001");
    }

    #[test]
    fn the_largest_number_does_not_overflow() {
        let last = format!("INV-2026-{}", i64::MAX);
        assert_eq!(next_after(&[&last]), "INV-2026-0001");
        assert_eq!(next_after(&[&last, "INV-2026-1"]), "INV-2026-0002");
        let beyond = format!("INV-2026-{}0", i64::MAX);
        assert_eq!(next_after(&[&beyond]), "INV-2026-0001");
    }
}
