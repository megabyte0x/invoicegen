import XCTest
@testable import InvoiceCore

/// Pins the whole text of an invoice. People paste it into mail, and the command line tool prints
/// the same text.
final class InvoiceTextRendererTests: XCTestCase {
    func testRendersEverySectionInOrder() {
        let book = CoreFixtures.book()
        let invoice = book.invoices[0]
        let issueDate = DateFormatting.short.string(from: invoice.issueDate)
        let dueDate = DateFormatting.short.string(from: invoice.dueDate)
        let ruleHeavy = String(repeating: "=", count: 72)
        let ruleLight = String(repeating: "-", count: 72)

        let rendered = InvoiceTextRenderer.render(invoice: invoice, book: book)

        XCTAssertEqual(rendered, """
            INVOICE INV-2026-0001
            \(ruleHeavy)

            From: Studio "Atlas"
            Email: hello@atlas.example
            1 Main St
            Town
            Tax ID: TAX/1

            Bill To: Avery Patel
            Patel Works
            avery@patel.example
            88 Lake Road
            Austin, TX
            Project: Launch

            Issue Date: \(issueDate)
            Due Date:   \(dueDate)

            Items
            \(ruleLight)
            Design
              Two rounds
              Code: SAC-1
              Qty 2.50 x EUR 100.00  Tax 19%  EUR 297.50
            Hosting
              Qty 3 x EUR 19.99  Tax 7.25%  EUR 64.32
            \(ruleLight)
            Subtotal: EUR 309.97
            Tax:      EUR 51.85
            Paid:     EUR 10.00
            Balance:  EUR 351.82

            Notes
            Thank you.

            Terms
            Net 14.

            Payment Acceptance
            Bank Details: Main account
              Bank: Example
              Account: 123
            Cryptocurrency: Wallet

            """)
    }

    func testRendersAnEmptyInvoiceWithoutOptionalSections() {
        let invoice = Invoice(
            number: "INV-EMPTY",
            issueDate: CoreFixtures.timestamp,
            dueDate: CoreFixtures.timestamp,
            terms: ""
        )
        let date = DateFormatting.short.string(from: CoreFixtures.timestamp)

        let rendered = InvoiceTextRenderer.render(invoice: invoice, book: InvoiceBook())

        XCTAssertEqual(rendered, """
            INVOICE INV-EMPTY
            \(String(repeating: "=", count: 72))

            From: My Business

            Bill To: Unassigned client

            Issue Date: \(date)
            Due Date:   \(date)

            Items
            \(String(repeating: "-", count: 72))
            \(String(repeating: "-", count: 72))
            Subtotal: USD 0.00
            Tax:      USD 0.00
            Paid:     USD 0.00
            Balance:  USD 0.00

            """)
    }
}
