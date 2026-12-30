import Foundation

/// All the reasons why a book was not saved, so that a person can fix them in one go.
public struct InvoiceBookValidationError: LocalizedError, Equatable, Sendable {
    public var issues: [String]

    public init(issues: [String]) {
        self.issues = issues
    }

    public var errorDescription: String? {
        "Invoice validation failed: " + issues.joined(separator: "; ")
    }
}

/// The gate in front of the store. The command line tool gives the same sentences, and people see
/// them in both, so the wording is a contract.
public extension InvoiceBook {
    func validateForSave() throws {
        let issues = validationIssues()
        guard issues.isEmpty else {
            throw InvoiceBookValidationError(issues: issues)
        }
    }

    func validationIssues() -> [String] {
        var issues = businessProfileIssues()
        var numberKeysSeen: Set<String> = []
        for invoice in invoices {
            if let issue = numberIssue(of: invoice, numberKeysSeen: &numberKeysSeen) {
                issues.append(issue)
            }
            issues += headerIssues(of: invoice)
            for item in invoice.lineItems {
                issues += lineItemIssues(of: item, in: invoice)
            }
            if let issue = amountsIssue(of: invoice) {
                issues.append(issue)
            }
        }
        return issues
    }

    private func businessProfileIssues() -> [String] {
        var issues: [String] = []
        if !CurrencyCode.isValid(businessProfile.currencyCode) {
            issues.append("Business profile currency must be a three-letter uppercase code")
        }
        if !businessProfile.paymentTermsAreValid {
            issues.append("Payment terms must be between 0 and 120 days")
        }
        return issues
    }

    private func numberIssue(
        of invoice: Invoice,
        numberKeysSeen: inout Set<String>
    ) -> String? {
        if invoice.numberIsMissing {
            return "Invoice number is required"
        }
        let isNew = numberKeysSeen.insert(Invoice.numberKey(invoice.number)).inserted
        return isNew ? nil : "Invoice number must be unique: \(displayName(of: invoice))"
    }

    private func headerIssues(of invoice: Invoice) -> [String] {
        let name = displayName(of: invoice)
        var issues: [String] = []
        if invoice.dueDateIsBeforeIssueDate {
            issues.append("Due date cannot be before issue date for invoice \(name)")
        }
        if !invoice.autoGenerationIntervalIsValid {
            issues.append(
                "Automatic generation interval must be between 1 and 3650 days for invoice \(name)"
            )
        }
        if !CurrencyCode.isValid(invoice.currencyCode) {
            issues.append(
                "Invoice currency must be a three-letter uppercase code for invoice \(name)"
            )
        }
        for payment in invoice.payments where !payment.amountIsValid {
            issues.append("Payment amount must be greater than zero for invoice \(name)")
        }
        return issues
    }

    private func lineItemIssues(of item: InvoiceLineItem, in invoice: Invoice) -> [String] {
        let label = item.titleIsMissing ? "line item" : item.title
        var issues: [String] = []
        if item.titleIsMissing {
            issues.append("Line item title is required for invoice \(displayName(of: invoice))")
        }
        if !item.quantityIsValid {
            issues.append(
                "Line item quantity must be greater than zero and no more than 1,000,000"
                    + " for \(label)"
            )
        }
        if !item.unitPriceIsValid {
            issues.append(
                "Line item unit price must be between 0.00 and 1,000,000,000.00 for \(label)"
            )
        }
        if !item.taxRateIsValid {
            issues.append("Line item tax rate must be between 0 and 100 for \(label)")
        }
        return issues
    }

    private func amountsIssue(of invoice: Invoice) -> String? {
        let name = displayName(of: invoice)
        switch invoice.amountsIssue {
        case .totalsTooLarge:
            return "Invoice totals are too large to calculate for invoice \(name)"
        case .paymentsAboveTotal:
            return "Payments cannot exceed invoice total for invoice \(name)"
        case nil:
            return nil
        }
    }

    /// An invoice without a number still needs a name in a sentence.
    private func displayName(of invoice: Invoice) -> String {
        guard !invoice.numberIsMissing else { return invoice.id.uuidString }
        return invoice.number.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
