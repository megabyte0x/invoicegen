import XCTest
@testable import InvoiceCore

/// Swift cannot assert constants while it compiles, so the relations between them are here.
final class LimitsTests: XCTestCase {
    /// The command line tool has these numbers in `src/limits.rs`. Both programs open one store.
    func testLimitsAreTheOnesOfTheCommandLineTool() {
        XCTAssertEqual(Limits.storeSizeBytesMax, 268_435_456)
        XCTAssertEqual(Limits.quantityMax, 1_000_000)
        XCTAssertEqual(Limits.moneyMinorUnitsMax, 100_000_000_000)
        XCTAssertEqual(Limits.taxRatePercent, 0...100)
        XCTAssertEqual(Limits.paymentTermsDays, 0...120)
        XCTAssertEqual(Limits.autoGenerationIntervalDays, 1...3_650)
        XCTAssertEqual(Limits.automaticInvoicesPerRunMax, 24)
    }

    /// `InvoiceLineItem.amountsAreValid` relies on this and asserts it.
    func testLargestValidLineHasATotal() {
        let item = InvoiceLineItem(
            title: "Largest",
            quantity: Limits.quantityMax,
            unitPriceMinorUnits: Limits.moneyMinorUnitsMax,
            taxRatePercent: Limits.taxRatePercentMax
        )
        XCTAssertTrue(item.amountsAreValid)
        XCTAssertEqual(item.calculatedTotalMinorUnits, 200_000_000_000_000_000)
    }

    func testAmountsJustOutsideOfTheLimitsAreInvalid() {
        let valid = InvoiceLineItem(title: "Valid", quantity: 1, unitPriceMinorUnits: 0)
        XCTAssertTrue(valid.amountsAreValid)

        for quantity in [0, -1, Limits.quantityMax.nextUp, .infinity, .nan] {
            var item = valid
            item.quantity = quantity
            XCTAssertFalse(item.amountsAreValid, "quantity \(quantity)")
        }
        for unitPrice in [-1, Limits.moneyMinorUnitsMax + 1, .min, .max] {
            var item = valid
            item.unitPriceMinorUnits = unitPrice
            XCTAssertFalse(item.amountsAreValid, "unit price \(unitPrice)")
        }
        for taxRate in [-0.01, 100.01, .infinity, -.infinity, .nan] {
            var item = valid
            item.taxRatePercent = taxRate
            XCTAssertFalse(item.amountsAreValid, "tax rate \(taxRate)")
        }
    }

    func testCurrencyCodeIsThreeCapitalLetters() {
        for code in ["USD", "EUR", "JPY"] {
            XCTAssertTrue(CurrencyCode.isValid(code), code)
        }
        for code in ["", "US", "USDC", "usd", "U D", "ÜSD", "U\u{301}SD", "12A", "USD\n"] {
            XCTAssertFalse(CurrencyCode.isValid(code), code.debugDescription)
        }
    }
}
