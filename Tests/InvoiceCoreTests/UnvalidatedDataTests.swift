import XCTest
@testable import InvoiceCore

/// A store is only validated when it is saved. Everything that reads a book has to live with
/// values that nobody would type, and none of them may stop the app.
final class UnvalidatedDataTests: XCTestCase {
    func testHugeQuantityRenders() {
        var invoice = CoreFixtures.invoice()
        invoice.lineItems[0].quantity = 1e300
        invoice.lineItems[1].taxRatePercent = -1e19

        let text = InvoiceTextRenderer.render(invoice: invoice, book: InvoiceBook())

        XCTAssertTrue(text.contains("Qty 1000000"), text)
        XCTAssertNil(invoice.calculatedTotalMinorUnits)
        XCTAssertNil(invoice.calculatedBalanceDueMinorUnits)
    }

    func testQuantityText() {
        XCTAssertEqual(QuantityFormatting.text(for: 3), "3")
        XCTAssertEqual(QuantityFormatting.text(for: 2.5), "2.50")
        XCTAssertEqual(QuantityFormatting.text(for: 7.256), "7.26")
        XCTAssertEqual(QuantityFormatting.text(for: -0.0), "0")
        XCTAssertEqual(QuantityFormatting.text(for: pow(2, 63)), "9223372036854775808")
        XCTAssertEqual(QuantityFormatting.text(for: .infinity), "inf")
        XCTAssertEqual(QuantityFormatting.text(for: .nan), "nan")
    }

    /// Two details with one identifier stopped the app as soon as an invoice was shown.
    func testDuplicatePaymentDetailsResolveToTheFirst() {
        var book = CoreFixtures.book()
        var duplicate = book.paymentAcceptanceDetails[0]
        duplicate.label = "Duplicate"
        book.paymentAcceptanceDetails.append(duplicate)

        let details = book.paymentAcceptanceDetails(for: book.invoices[0])

        XCTAssertEqual(details.map(\.label), ["Main account", "Wallet"])
    }

    func testRoundedProductIsNilOutsideOfInt64() {
        XCTAssertEqual(MinorUnitArithmetic.roundedProduct(3, by: 0.5), 2)
        XCTAssertEqual(MinorUnitArithmetic.roundedProduct(-3, by: 0.5), -2)
        XCTAssertEqual(MinorUnitArithmetic.roundedProduct(.min, by: 1), .min)
        XCTAssertNil(MinorUnitArithmetic.roundedProduct(.max, by: 1))
        XCTAssertNil(MinorUnitArithmetic.roundedProduct(1, by: .nan))
        XCTAssertNil(MinorUnitArithmetic.roundedProduct(1, by: .infinity))
    }

    func testSumIsUnknownWhenOnePartIs() {
        let amounts: [Int64?] = [1, nil, 2]
        XCTAssertNil(MinorUnitArithmetic.sum(amounts))
        XCTAssertEqual(MinorUnitArithmetic.sum([1, 2] as [Int64?]), 3)
        XCTAssertNil(MinorUnitArithmetic.sum([.max, 1] as [Int64]))
        XCTAssertEqual(MinorUnitArithmetic.sum([] as [Int64]), 0)
    }

    func testAutomaticInvoicesStopAtTheLimitAndGoOnInTheNextRun() {
        var invoice = CoreFixtures.invoice()
        invoice.autoGeneration.intervalDays = 1
        invoice.autoGeneration.nextGenerationDate = CoreFixtures.timestamp
        var book = InvoiceBook(invoices: [invoice])
        let now = CoreFixtures.timestamp.addingTimeInterval(29.5 * 86_400)

        XCTAssertEqual(book.generateAutomaticInvoices(now: now).count, 24)
        XCTAssertEqual(book.generateAutomaticInvoices(now: now).count, 6)
        XCTAssertEqual(book.generateAutomaticInvoices(now: now).count, 0)
        XCTAssertEqual(book.invoices.count, 31)
        XCTAssertEqual(Set(book.invoices.map(\.number)).count, 31)
        XCTAssertNoThrow(try book.validateForSave())
    }

    func testAbsurdIntervalsAreMovedIntoRange() throws {
        XCTAssertEqual(try settings(#"{"intervalDays": 9223372036854775807}"#).intervalDays, 3_650)
        XCTAssertEqual(try settings(#"{"intervalDays": -1}"#).intervalDays, 1)
        XCTAssertEqual(
            try settings(#"{"intervalSeconds": 9223372036854775807}"#).intervalDays,
            3_650
        )
        XCTAssertEqual(try settings(#"{"intervalSeconds": 1}"#).intervalDays, 1)
        XCTAssertEqual(try settings(#"{"intervalSeconds": 86401}"#).intervalDays, 2)
        XCTAssertEqual(try settings("{}").intervalDays, 30)
        XCTAssertThrowsError(try settings(#"{"intervalDays": "7"}"#))
    }

    func testMoneyDigits() {
        XCTAssertEqual(try Money.parseMinorUnits("5."), 500)
        XCTAssertEqual(try Money.parseMinorUnits(" -0.05 "), -5)
        for text in ["", "-", ".5", "+5", "1.2.3", "1.234", "٣", "1 000", "99999999999999999999"] {
            XCTAssertThrowsError(try Money.parseMinorUnits(text), text)
        }
        XCTAssertEqual(Money.formatAmount(minorUnits: -5, decimalSeparator: ","), "-0,05")
    }

    func testFileNameNeverLeavesItsDirectory() {
        XCTAssertEqual(fileName(number: "../../etc/passwd"), "etc-passwd.pdf")
        XCTAssertEqual(fileName(number: ".hidden"), "hidden.pdf")
        XCTAssertEqual(fileName(number: " / "), "invoice.pdf")
        XCTAssertEqual(fileName(number: "Größe 7"), "Gr-e-7.pdf")
    }

    private func fileName(number: String) -> String {
        InvoiceExportNaming.pdfFileName(for: Invoice(number: number, dueDate: Date()))
    }

    private func settings(_ json: String) throws -> InvoiceAutoGenerationSettings {
        try JSONDecoder().decode(InvoiceAutoGenerationSettings.self, from: Data(json.utf8))
    }
}
