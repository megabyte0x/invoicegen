import InvoiceCore
@testable import InvoiceGenApp
import XCTest

/// Pins every sentence the editors show, the field it belongs to, and the order. The first issue
/// decides which field gets the focus, so the order is behaviour too.
final class EditorIssueTests: XCTestCase {
    func testValidDraftsHaveNoIssues() {
        let book = AppFixtures.book()
        for invoice in book.invoices {
            XCTAssertEqual(EditorValidator.invoiceIssues(for: invoice, in: book), [])
        }
        XCTAssertEqual(EditorValidator.clientIssues(for: book.clients[0]), [])
        XCTAssertEqual(EditorValidator.projectIssues(for: book.projects[0]), [])
        XCTAssertEqual(EditorValidator.settingsIssues(for: settings(of: book)), [])
    }

    func testInvoiceIssuesInOrder() {
        let itemBad = InvoiceLineItem(
            title: " ",
            quantity: 1_000_001,
            unitPriceMinorUnits: 100_000_000_001,
            taxRatePercent: -1
        )
        var invoice = Invoice(
            number: " ",
            issueDate: AppFixtures.timestamp,
            dueDate: AppFixtures.timestamp.addingTimeInterval(-1),
            currencyCode: "eur",
            lineItems: [itemBad],
            payments: [Payment(amountMinorUnits: -1)]
        )
        invoice.autoGeneration.isEnabled = true
        invoice.autoGeneration.intervalDays = 0

        XCTAssertEqual(EditorValidator.invoiceIssues(for: invoice, in: InvoiceBook()), [
            issue(.invoiceNumber, "Invoice number is required."),
            issue(.invoiceDueDate, "Due date cannot be before the issue date."),
            issue(.invoiceCurrency, "Invoice currency must be a three-letter uppercase code."),
            issue(
                .automaticGenerationInterval,
                "Automatic generation interval must be between 1 and 3650 days."
            ),
            issue(.lineItemTitle(itemBad.id), "Line item title is required."),
            issue(
                .lineItemQuantity(itemBad.id),
                "Line item quantity must be greater than zero and no more than 1,000,000."
            ),
            issue(
                .lineItemUnitPrice(itemBad.id),
                "Line item unit price must be between 0.00 and 1,000,000,000.00."
            ),
            issue(.lineItemTaxRate(itemBad.id), "Line item tax rate must be between 0 and 100."),
            issue(.invoiceNumber, "Payment amount must be greater than zero.")
        ])
    }

    func testInvoiceNumberMustBeUniqueIgnoringCaseAndSpace() {
        let book = AppFixtures.book()
        var invoice = book.invoices[0]
        invoice.number = " inv-2026-0002 "

        XCTAssertEqual(EditorValidator.invoiceIssues(for: invoice, in: book), [
            issue(.invoiceNumber, "Invoice number must be unique.")
        ])
    }

    func testTotalsAndPaymentsIssues() {
        var invoice = AppFixtures.invoiceSent()
        invoice.payments = [Payment(amountMinorUnits: invoice.totalMinorUnits + 1)]
        XCTAssertEqual(EditorValidator.invoiceIssues(for: invoice, in: InvoiceBook()), [
            issue(.invoiceNumber, "Recorded payments cannot exceed the invoice total.")
        ])

        invoice.payments = [Payment(amountMinorUnits: .max), Payment(amountMinorUnits: .max)]
        XCTAssertEqual(EditorValidator.invoiceIssues(for: invoice, in: InvoiceBook()), [
            issue(
                .invoiceNumber,
                "Invoice totals are too large to calculate. Reduce one or more line-item amounts."
            )
        ])
    }

    func testClientProjectAndSettingsIssues() {
        XCTAssertEqual(EditorValidator.clientIssues(for: Client(name: "\n")), [
            issue(.clientName, "Client name is required.")
        ])
        let project = Project(name: "", hourlyRateMinorUnits: -1)
        XCTAssertEqual(EditorValidator.projectIssues(for: project), [
            issue(.projectName, "Project name is required."),
            issue(
                .projectHourlyRate,
                "Project hourly rate must be between 0.00 and 1,000,000,000.00."
            )
        ])
        let detail = PaymentAcceptanceDetail(kind: .bankDetails, label: " ")
        let settings = WorkspaceSettingsDraft(
            businessProfile: BusinessProfile(currencyCode: "", paymentTermsDays: -1),
            paymentAcceptanceDetails: [detail]
        )
        XCTAssertEqual(EditorValidator.settingsIssues(for: settings), [
            issue(.businessCurrency, "Business currency must be a three-letter uppercase code."),
            issue(.paymentTermsDays, "Payment terms must be between 0 and 120 days."),
            issue(.paymentDetailLabel(detail.id), "Payment detail label is required.")
        ])
    }

    private func issue(_ field: EditorField, _ message: String) -> EditorIssue {
        EditorIssue(field: field, message: message)
    }

    private func settings(of book: InvoiceBook) -> WorkspaceSettingsDraft {
        WorkspaceSettingsDraft(
            businessProfile: book.businessProfile,
            paymentAcceptanceDetails: book.paymentAcceptanceDetails
        )
    }
}
