import XCTest
@testable import InvoiceCore

/// Pins the sentences a person reads when a book cannot be saved, and their order.
final class InvoiceBookValidationTests: XCTestCase {
    func testValidBookHasNoIssues() {
        XCTAssertEqual(CoreFixtures.book().validationIssues(), [])
        XCTAssertNoThrow(try CoreFixtures.book().validateForSave())
    }

    func testEveryIssueHasItsSentenceAndPlace() {
        let identifier = invalidInvoice().id.uuidString
        let book = InvoiceBook(
            businessProfile: BusinessProfile(currencyCode: "usd", paymentTermsDays: 121),
            invoices: [invalidInvoice(), duplicateInvoice(), duplicateInvoice()]
        )

        XCTAssertEqual(book.validationIssues(), [
            "Business profile currency must be a three-letter uppercase code",
            "Payment terms must be between 0 and 120 days",
            "Invoice number is required",
            "Due date cannot be before issue date for invoice \(identifier)",
            "Invoice currency must be a three-letter uppercase code for invoice \(identifier)",
            "Payment amount must be greater than zero for invoice \(identifier)",
            "Line item title is required for invoice \(identifier)",
            "Line item quantity must be greater than zero and no more than 1,000,000 for line item",
            "Line item unit price must be between 0.00 and 1,000,000,000.00 for line item",
            "Line item tax rate must be between 0 and 100 for line item",
            "Line item quantity must be greater than zero and no more than 1,000,000 for Huge",
            "Invoice number must be unique: INV-1"
        ])
    }

    func testIntervalOutOfRangeIsAnIssueOnlyWhenGenerationIsOn() {
        var invoice = CoreFixtures.invoice()
        invoice.autoGeneration.intervalDays = 3_651
        XCTAssertEqual(InvoiceBook(invoices: [invoice]).validationIssues(), [
            "Automatic generation interval must be between 1 and 3650 days for invoice "
                + "INV-2026-0001"
        ])

        invoice.autoGeneration.isEnabled = false
        XCTAssertEqual(InvoiceBook(invoices: [invoice]).validationIssues(), [])
    }

    func testPaymentsAboveTheTotalAreAnIssue() {
        var invoice = CoreFixtures.invoice()
        invoice.payments[0].amountMinorUnits = invoice.totalMinorUnits
        XCTAssertEqual(InvoiceBook(invoices: [invoice]).validationIssues(), [])

        invoice.payments[0].amountMinorUnits += 1
        XCTAssertEqual(InvoiceBook(invoices: [invoice]).validationIssues(), [
            "Payments cannot exceed invoice total for invoice INV-2026-0001"
        ])
    }

    func testTotalsThatCannotBeCalculatedAreAnIssue() {
        var invoice = CoreFixtures.invoice()
        invoice.payments = [
            Payment(amountMinorUnits: .max),
            Payment(amountMinorUnits: .max)
        ]
        XCTAssertEqual(InvoiceBook(invoices: [invoice]).validationIssues(), [
            "Invoice totals are too large to calculate for invoice INV-2026-0001"
        ])
    }

    func testErrorJoinsTheIssues() {
        let error = InvoiceBookValidationError(issues: ["One", "Two"])
        XCTAssertEqual(error.localizedDescription, "Invoice validation failed: One; Two")
    }

    private func invalidInvoice() -> Invoice {
        Invoice(
            id: CoreFixtures.identifier(9),
            number: "  ",
            issueDate: CoreFixtures.timestamp,
            dueDate: CoreFixtures.timestamp.addingTimeInterval(-1),
            currencyCode: "EURO",
            lineItems: [
                InvoiceLineItem(
                    title: " ",
                    quantity: 0,
                    unitPriceMinorUnits: -1,
                    taxRatePercent: 100.5
                ),
                InvoiceLineItem(title: "Huge", quantity: 1_000_001, unitPriceMinorUnits: 0)
            ],
            payments: [Payment(amountMinorUnits: 0)]
        )
    }

    private func duplicateInvoice() -> Invoice {
        Invoice(
            number: " INV-1 ",
            issueDate: CoreFixtures.timestamp,
            dueDate: CoreFixtures.timestamp
        )
    }
}
