//! The gate in front of the store. The Mac app gives the same sentences, and scripts read them, so
//! the wording is a contract.

use super::{Invoice, InvoiceBook, InvoiceLineItem, Project};
use crate::calendar::date_before;
use crate::error::{CliError, ErrorCode};
use crate::limits::{AUTO_GENERATION_INTERVAL_DAYS, MONEY_MINOR_UNITS, PAYMENT_TERMS_DAYS};
use std::collections::BTreeSet;

impl InvoiceBook {
    /// Gives every reason at once, so that a person can fix them in one go.
    pub fn validate_for_save(&self) -> Result<(), CliError> {
        let issues = self.validation_issues();
        if issues.is_empty() {
            return Ok(());
        }
        Err(CliError::new(ErrorCode::ValidationFailed, issues.join("; "))
            .with_hint("Fix invalid invoice data before saving."))
    }

    fn validation_issues(&self) -> Vec<String> {
        let mut issues = self.business_profile_issues();
        for project in &self.projects {
            self.project_issues(project, &mut issues);
        }
        let mut number_keys: BTreeSet<String> = BTreeSet::new();
        for invoice in &self.invoices {
            number_issues(invoice, &mut number_keys, &mut issues);
            header_issues(invoice, &mut issues);
            self.reference_issues(invoice, &mut issues);
            amount_issues(invoice, &mut issues);
            for item in &invoice.line_items {
                line_item_issues(item, invoice, &mut issues);
            }
        }
        issues
    }

    fn business_profile_issues(&self) -> Vec<String> {
        let mut issues = Vec::new();
        if !is_currency_code(&self.business_profile.currency_code) {
            issues.push(
                "Business profile currency must be a three-letter uppercase code".to_string(),
            );
        }
        if !PAYMENT_TERMS_DAYS.contains(&self.business_profile.payment_terms_days) {
            issues.push("Payment terms must be between 0 and 120 days".to_string());
        }
        issues
    }

    fn project_issues(&self, project: &Project, issues: &mut Vec<String>) {
        let name = &project.name;
        if let Some(client_id) = &project.client_id {
            if self.client(client_id).is_none() {
                issues.push(format!("Project references a missing client: {name}"));
            }
        }
        if !is_currency_code(&project.currency_code) {
            issues.push(format!(
                "Project currency must be a three-letter uppercase code for project {name}"
            ));
        }
        if !MONEY_MINOR_UNITS.contains(&project.hourly_rate_minor_units) {
            issues.push(format!(
                "Project hourly rate must be between 0.00 and 1,000,000,000.00 for project {name}"
            ));
        }
    }

    fn reference_issues(&self, invoice: &Invoice, issues: &mut Vec<String>) {
        let number = invoice.display_number();
        if let Some(client_id) = &invoice.client_id {
            if self.client(client_id).is_none() {
                issues.push(format!("Invoice references a missing client: {number}"));
            }
        }
        if let Some(project_id) = &invoice.project_id {
            if self.project(project_id).is_none() {
                issues.push(format!("Invoice references a missing project: {number}"));
            }
        }
        for payment_detail_id in &invoice.accepted_payment_detail_ids {
            if self.payment_acceptance_detail(payment_detail_id).is_none() {
                issues.push(format!("Invoice references missing payment details: {number}"));
            }
        }
    }
}

fn number_issues(invoice: &Invoice, number_keys: &mut BTreeSet<String>, issues: &mut Vec<String>) {
    let number_key = Invoice::number_key(&invoice.number);
    if number_key.is_empty() {
        issues.push("Invoice number is required".to_string());
    } else if !number_keys.insert(number_key) {
        issues.push(format!("Invoice number must be unique: {}", invoice.display_number()));
    }
}

fn header_issues(invoice: &Invoice, issues: &mut Vec<String>) {
    let number = invoice.display_number();
    if date_before(&invoice.due_date, &invoice.issue_date) {
        issues.push(format!("Due date cannot be before issue date for invoice {number}"));
    }
    let auto_generation = &invoice.auto_generation;
    if auto_generation.is_enabled
        && !AUTO_GENERATION_INTERVAL_DAYS.contains(&auto_generation.interval_days)
    {
        issues.push(format!(
            "Automatic generation interval must be between 1 and 3650 days for invoice {number}"
        ));
    }
    if !is_currency_code(&invoice.currency_code) {
        issues.push(format!(
            "Invoice currency must be a three-letter uppercase code for invoice {number}"
        ));
    }
}

fn amount_issues(invoice: &Invoice, issues: &mut Vec<String>) {
    let number = invoice.display_number();
    // A total means nothing while one of its lines is wrong, and the line has its own sentence.
    if invoice.line_items.iter().all(InvoiceLineItem::amounts_are_valid) {
        match (invoice.total_minor_units(), invoice.paid_minor_units()) {
            (Some(total), Some(paid)) => {
                if paid > total {
                    issues
                        .push(format!("Payments cannot exceed invoice total for invoice {number}"));
                }
            }
            _ => issues
                .push(format!("Invoice totals are too large to calculate for invoice {number}")),
        }
    }
    for payment in &invoice.payments {
        if payment.amount_minor_units <= 0 {
            issues.push(format!("Payment amount must be greater than zero for invoice {number}"));
        }
    }
}

fn line_item_issues(item: &InvoiceLineItem, invoice: &Invoice, issues: &mut Vec<String>) {
    let title_is_missing = item.title.trim().is_empty();
    let label = if title_is_missing { "line item" } else { item.title.as_str() };
    if title_is_missing {
        issues
            .push(format!("Line item title is required for invoice {}", invoice.display_number()));
    }
    if !item.quantity_is_valid() {
        issues.push(format!(
            "Line item quantity must be greater than zero and no more than 1,000,000 for {label}"
        ));
    }
    if !item.unit_price_is_valid() {
        issues.push(format!(
            "Line item unit price must be between 0.00 and 1,000,000,000.00 for {label}"
        ));
    }
    if !item.tax_rate_is_valid() {
        issues.push(format!("Line item tax rate must be between 0 and 100 for {label}"));
    }
}

fn is_currency_code(value: &str) -> bool {
    value.len() == 3 && value.bytes().all(|byte| byte.is_ascii_uppercase())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::book::Payment;
    use crate::limits::{MONEY_MINOR_UNITS_MAX, QUANTITY_MAX, TAX_RATE_PERCENT_MAX};

    fn book(items: &[(f64, i64, f64)], paid: i64) -> InvoiceBook {
        let date = "2026-08-03".to_string();
        let mut invoice = Invoice::new("INV-1".to_string(), date.clone(), &date);
        for (quantity, unit_price_minor_units, tax_rate_percent) in items {
            let mut item = InvoiceLineItem::new("Work".to_string(), *unit_price_minor_units);
            item.quantity = *quantity;
            item.tax_rate_percent = *tax_rate_percent;
            invoice.line_items.push(item);
        }
        invoice.payments.push(Payment::new(paid, &date));
        InvoiceBook { invoices: vec![invoice], ..InvoiceBook::default() }
    }

    #[test]
    fn amounts_at_the_limits_are_accepted_and_just_beyond_are_not() {
        let largest = (QUANTITY_MAX, MONEY_MINOR_UNITS_MAX, TAX_RATE_PERCENT_MAX);
        assert!(book(&[largest], 1).validate_for_save().is_ok());
        assert!(book(&[(0.001, 1_000, 0.0)], 1).validate_for_save().is_ok());

        for item in [
            (0.0, 100, 0.0),
            (-1.0, 100, 0.0),
            (QUANTITY_MAX + 1.0, 100, 0.0),
            (f64::NAN, 100, 0.0),
            (f64::INFINITY, 100, 0.0),
            (1.0, -1, 0.0),
            (1.0, MONEY_MINOR_UNITS_MAX + 1, 0.0),
            (1.0, i64::MAX, 0.0),
            (1.0, 100, -0.1),
            (1.0, 100, 100.1),
            (1.0, 100, f64::NAN),
            (f64::MAX, i64::MAX, 100.0),
        ] {
            let issues = book(&[item], 1).validation_issues();
            assert!(!issues.is_empty(), "accepted {item:?}");
            let blames_payments = issues.iter().any(|issue| issue.contains("Payments cannot"));
            assert!(!blames_payments, "the line is wrong, not the payments: {issues:?}");
        }
    }

    #[test]
    fn totals_that_do_not_fit_are_refused() {
        let largest = (QUANTITY_MAX, MONEY_MINOR_UNITS_MAX, TAX_RATE_PERCENT_MAX);
        let issues = book(&[largest; 50], 1).validation_issues();
        assert_eq!(issues, ["Invoice totals are too large to calculate for invoice INV-1"]);
    }

    #[test]
    fn payments_are_positive_and_within_the_total() {
        let item = (1.0, 100, 0.0);
        assert!(book(&[item], 100).validation_issues().is_empty());
        assert_eq!(
            book(&[item], 101).validation_issues(),
            ["Payments cannot exceed invoice total for invoice INV-1"],
        );
        assert_eq!(
            book(&[item], 0).validation_issues(),
            ["Payment amount must be greater than zero for invoice INV-1"],
        );
    }
}
