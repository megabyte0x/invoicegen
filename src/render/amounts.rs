//! The numbers of one invoice, which its text and its PDF share.

use crate::book::Invoice;
use crate::error::{CliError, ErrorCode};
use crate::money::checked_sum;

/// Every amount on the invoice, calculated before the first line is written. An invoice with one
/// amount missing or wrong must never leave the program.
pub struct Amounts {
    pub line_totals: Vec<i64>,
    pub subtotal: i64,
    pub tax: i64,
    pub paid: i64,
    pub balance: i64,
}

impl Amounts {
    pub fn of(invoice: &Invoice) -> Result<Self, CliError> {
        let number = invoice.display_number();
        let mut line_totals: Vec<i64> = Vec::with_capacity(invoice.line_items.len());
        for (index, item) in invoice.line_items.iter().enumerate() {
            let Some(total) = item.total_minor_units() else {
                let title = item.title.trim();
                let label = if title.is_empty() {
                    format!("line item {}", index + 1)
                } else {
                    format!("line item {title:?}")
                };
                return Err(CliError::new(
                    ErrorCode::CommandFailed,
                    format!(
                        "Cannot render invoice {number}: {label} is outside the supported amount \
                         range. Reduce its quantity, unit price, or tax rate."
                    ),
                ));
            };
            line_totals.push(total);
        }

        let sums = (
            invoice.subtotal_minor_units(),
            invoice.tax_minor_units(),
            invoice.paid_minor_units(),
            invoice.balance_due_minor_units(),
        );
        let (Some(subtotal), Some(tax), Some(paid), Some(balance)) = sums else {
            return Err(CliError::new(
                ErrorCode::CommandFailed,
                format!(
                    "Cannot render invoice {number}: its aggregate subtotal, tax, payments, or \
                     balance is outside the supported amount range. Reduce the invoice amounts."
                ),
            ));
        };
        assert!(balance >= 0);
        // The store has not been validated, so the lines alone may add up to more than fits.
        let lines_total = checked_sum(line_totals.iter().copied().map(Some));
        let is_same_total = lines_total.is_none() || lines_total == invoice.total_minor_units();
        assert!(is_same_total, "the lines add up to the total");
        Ok(Self { line_totals, subtotal, tax, paid, balance })
    }
}

/// Writes a quantity or a tax rate: whole numbers without decimals, others with two.
pub fn format_quantity(value: f64) -> String {
    // Adding zero turns a negative zero into a plain one.
    let value = value + 0.0;
    if value.fract() == 0.0 {
        format!("{value:.0}")
    } else {
        format!("{value:.2}")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn quantities_read_naturally() {
        for (value, text) in
            [(1.0, "1"), (1.5, "1.50"), (0.125, "0.12"), (-0.0, "0"), (1_000_000.0, "1000000")]
        {
            assert_eq!(format_quantity(value), text);
        }
    }
}
