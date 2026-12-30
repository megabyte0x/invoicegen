import InvoiceCore
@testable import InvoiceGenApp
import XCTest

/// Text widths depend on the fonts of the Mac that runs the test, so these tests pin what must
/// hold with any font: nothing is lost, nothing is drawn below the page, and headings repeat.
@MainActor
final class InvoiceDocumentPaginatorTests: XCTestCase {
    func testEveryPageFitsAndEndsWithItsNumber() {
        let document = paginate(AppFixtures.invoiceLong())

        XCTAssertGreaterThan(document.pages.count, 3)
        for (index, page) in document.pages.enumerated() {
            let numbers = page.blocks.filter { block in
                if case .pageNumber = block { return true }
                return false
            }
            XCTAssertEqual(page.id, index + 1)
            XCTAssertEqual(numbers.count, 1)
            XCTAssertEqual(
                page.blocks.last,
                .pageNumber(current: index + 1, total: document.pages.count)
            )
            let height = page.blocks.reduce(0) { $0 + $1.measuredHeight }
            XCTAssertLessThanOrEqual(height, InvoiceDocumentMetrics.bodyHeight)
        }
    }

    func testLongTextIsSplitWithoutLoss() {
        let invoice = AppFixtures.invoiceLong()
        let document = paginate(invoice)
        let blocks = document.pages.flatMap(\.blocks)

        XCTAssertEqual(titledText("Notes", in: blocks), withoutSpace(invoice.notes))
        XCTAssertEqual(titledText("Terms & Conditions", in: blocks), withoutSpace(invoice.terms))
        for item in invoice.lineItems {
            let fragments = lineItemFragments(of: item, in: blocks)
            let text = fragments.flatMap(\.descriptionLines).map(\.text).joined()
            XCTAssertEqual(withoutSpace(text), withoutSpace(item.title + item.details))
            XCTAssertEqual(fragments.filter(\.showsAmounts).count, 1)
            XCTAssertEqual(fragments.last?.showsAmounts, true)
        }
    }

    func testSectionTitleIsShownOnceAndHeaderOnEveryPageWithItems() {
        let document = paginate(AppFixtures.invoiceLong())

        let titles = document.pages.flatMap(\.blocks).filter { block in
            if case .titledText(let fragment) = block {
                return fragment.title == "Notes" && fragment.showsTitle
            }
            return false
        }
        XCTAssertEqual(titles.count, 1)
        for page in document.pages {
            let headers = page.blocks.filter { $0 == .lineItemHeader(showsTaxCodeColumn: true) }
            let hasItems = page.blocks.contains { block in
                if case .lineItem = block { return true }
                return false
            }
            XCTAssertEqual(headers.count, hasItems ? 1 : 0)
        }
    }

    func testBlocksAreInReadingOrder() {
        let document = paginate(AppFixtures.invoiceSent())

        let names = document.pages.flatMap(\.blocks).map { block in
            String(String(describing: block).prefix { $0 != "(" })
        }
        XCTAssertEqual(names.filter { $0 != "pageNumber" }, [
            "identity", "billing", "lineItemHeader", "lineItem", "lineItem", "titledText",
            "titledText", "payment", "payment", "totals"
        ])
        XCTAssertEqual(names.filter { $0 == "pageNumber" }.count, document.pages.count)
        XCTAssertEqual(names.last, "pageNumber")
    }

    func testInvoiceWithoutItemsStillShowsHeaderAndTotals() {
        let invoice = Invoice(number: "", dueDate: AppFixtures.timestamp, terms: "")
        let document = paginate(invoice)
        let blocks = document.pages.flatMap(\.blocks)

        XCTAssertEqual(document.pages.count, 1)
        XCTAssertTrue(blocks.contains(.lineItemHeader(showsTaxCodeColumn: false)))
        XCTAssertTrue(blocks.contains(.totals(InvoiceTotalsSnapshot(
            subtotal: "USD 0.00",
            tax: "USD 0.00",
            amountPaid: nil,
            balanceDue: "USD 0.00"
        ))))
    }

    /// The heights of the parts add up to the heights that the design was made with.
    func testMetricsAddUp() {
        XCTAssertEqual(InvoiceDocumentMetrics.identityRightWidth, 190)
        XCTAssertEqual(InvoiceDocumentMetrics.billingRightWidth, 200)
        XCTAssertEqual(InvoiceDocumentMetrics.identityEndingHeight, 61)
        XCTAssertEqual(InvoiceDocumentMetrics.sectionTitleHeight, 18)
        XCTAssertEqual(InvoiceDocumentMetrics.totalsHeight, 109)
        XCTAssertEqual(InvoiceDocumentMetrics.totalsWithPaidHeight, 134)
        let width = InvoiceDocumentMetrics.itemDescriptionWidth(showsTaxCodeColumn: true)
        XCTAssertEqual(width, 178)
        for style in InvoiceDocumentTextStyle.allCases {
            XCTAssertLessThan(style.lineHeight, InvoiceDocumentMetrics.flowHeight)
        }
    }

    func testTextWithoutASpaceIsStillSplitWithoutLoss() {
        var invoice = AppFixtures.invoiceSent()
        invoice.notes = String(repeating: "x", count: 20_000)
        invoice.terms = "\n\n\n"
        let document = paginate(invoice)

        XCTAssertGreaterThan(document.pages.count, 2)
        XCTAssertEqual(titledText("Notes", in: document.pages.flatMap(\.blocks)), invoice.notes)
    }

    private func paginate(_ invoice: Invoice) -> InvoiceDocument {
        InvoiceDocumentPaginator.paginate(invoice: invoice, book: AppFixtures.book())
    }

    private func titledText(_ title: String, in blocks: [InvoiceDocumentBlock]) -> String {
        let lines = blocks.flatMap { block -> [InvoiceDocumentTextLine] in
            guard case .titledText(let fragment) = block, fragment.title == title else { return [] }
            return fragment.lines
        }
        return withoutSpace(lines.map(\.text).joined())
    }

    private func lineItemFragments(
        of item: InvoiceLineItem,
        in blocks: [InvoiceDocumentBlock]
    ) -> [InvoiceLineItemFragment] {
        blocks.compactMap { block in
            guard case .lineItem(let fragment) = block, fragment.itemID == item.id else {
                return nil
            }
            return fragment
        }
    }

    /// A wrapped line ends in a space that the next line does not start with, so compare the
    /// characters that are drawn.
    private func withoutSpace(_ text: String) -> String {
        text.filter { !$0.isWhitespace }
    }
}
