import Foundation
import InvoiceCore

/// Turns the rules of InvoiceCore into sentences next to fields. The rules are not repeated here:
/// a draft that passes in the editor and fails in the store would leave the person with an alert
/// and no field to fix.
enum EditorValidator {
    static func invoiceIssues(for invoice: Invoice, in book: InvoiceBook) -> [EditorIssue] {
        var issues = headerIssues(for: invoice, in: book)
        for item in invoice.lineItems {
            issues += lineItemIssues(for: item)
        }
        // Payments and totals have no field of their own, so these go to the top of the editor.
        for payment in invoice.payments where !payment.amountIsValid {
            issues.append(EditorIssue(
                field: .invoiceNumber,
                message: "Payment amount must be greater than zero."
            ))
        }
        if let message = amountsMessage(for: invoice.amountsIssue) {
            issues.append(EditorIssue(field: .invoiceNumber, message: message))
        }
        precondition(issues.allSatisfy { $0.field.draftKind == .invoice })
        return issues
    }

    static func clientIssues(for client: Client) -> [EditorIssue] {
        guard isBlank(client.name) else { return [] }
        return [EditorIssue(field: .clientName, message: "Client name is required.")]
    }

    static func projectIssues(for project: Project) -> [EditorIssue] {
        var issues: [EditorIssue] = []
        if isBlank(project.name) {
            issues.append(EditorIssue(field: .projectName, message: "Project name is required."))
        }
        if !project.hourlyRateIsValid {
            issues.append(EditorIssue(
                field: .projectHourlyRate,
                message: "Project hourly rate must be between 0.00 and 1,000,000,000.00."
            ))
        }
        return issues
    }

    static func settingsIssues(for settings: WorkspaceSettingsDraft) -> [EditorIssue] {
        var issues: [EditorIssue] = []
        if !CurrencyCode.isValid(settings.businessProfile.currencyCode) {
            issues.append(EditorIssue(
                field: .businessCurrency,
                message: "Business currency must be a three-letter uppercase code."
            ))
        }
        if !settings.businessProfile.paymentTermsAreValid {
            issues.append(EditorIssue(
                field: .paymentTermsDays,
                message: "Payment terms must be between 0 and 120 days."
            ))
        }
        for detail in settings.paymentAcceptanceDetails where isBlank(detail.label) {
            issues.append(EditorIssue(
                field: .paymentDetailLabel(detail.id),
                message: "Payment detail label is required."
            ))
        }
        return issues
    }

    private static func headerIssues(
        for invoice: Invoice,
        in book: InvoiceBook
    ) -> [EditorIssue] {
        var issues: [EditorIssue] = []
        if let message = numberMessage(for: invoice, in: book) {
            issues.append(EditorIssue(field: .invoiceNumber, message: message))
        }
        if invoice.dueDateIsBeforeIssueDate {
            issues.append(EditorIssue(
                field: .invoiceDueDate,
                message: "Due date cannot be before the issue date."
            ))
        }
        if !CurrencyCode.isValid(invoice.currencyCode) {
            issues.append(EditorIssue(
                field: .invoiceCurrency,
                message: "Invoice currency must be a three-letter uppercase code."
            ))
        }
        if !invoice.autoGenerationIntervalIsValid {
            issues.append(EditorIssue(
                field: .automaticGenerationInterval,
                message: "Automatic generation interval must be between 1 and 3650 days."
            ))
        }
        return issues
    }

    private static func numberMessage(for invoice: Invoice, in book: InvoiceBook) -> String? {
        if invoice.numberIsMissing {
            return "Invoice number is required."
        }
        let numberKey = Invoice.numberKey(invoice.number)
        let isTaken = book.invoices.contains { other in
            other.id != invoice.id && Invoice.numberKey(other.number) == numberKey
        }
        return isTaken ? "Invoice number must be unique." : nil
    }

    private static func lineItemIssues(for item: InvoiceLineItem) -> [EditorIssue] {
        var issues: [EditorIssue] = []
        if item.titleIsMissing {
            issues.append(EditorIssue(
                field: .lineItemTitle(item.id),
                message: "Line item title is required."
            ))
        }
        if !item.quantityIsValid {
            issues.append(EditorIssue(
                field: .lineItemQuantity(item.id),
                message: "Line item quantity must be greater than zero and no more than 1,000,000."
            ))
        }
        if !item.unitPriceIsValid {
            issues.append(EditorIssue(
                field: .lineItemUnitPrice(item.id),
                message: "Line item unit price must be between 0.00 and 1,000,000,000.00."
            ))
        }
        if !item.taxRateIsValid {
            issues.append(EditorIssue(
                field: .lineItemTaxRate(item.id),
                message: "Line item tax rate must be between 0 and 100."
            ))
        }
        return issues
    }

    private static func amountsMessage(for issue: InvoiceAmountsIssue?) -> String? {
        switch issue {
        case .totalsTooLarge:
            return "Invoice totals are too large to calculate. "
                + "Reduce one or more line-item amounts."
        case .paymentsAboveTotal:
            return "Recorded payments cannot exceed the invoice total."
        case nil:
            return nil
        }
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
