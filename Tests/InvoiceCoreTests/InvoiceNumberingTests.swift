import XCTest
@testable import InvoiceCore

/// People can type any invoice number. The next one that InvoiceGen proposes must be free, must
/// not stop the app, and must be one that the store accepts.
final class InvoiceNumberingTests: XCTestCase {
    /// The middle of the year, which is 2026 in every time zone.
    private let date = CoreFixtures.timestamp.addingTimeInterval(180 * 86_400)

    func testFollowsTheHighestNumberOfTheYear() {
        XCTAssertEqual(nextNumber(after: []), "INV-2026-0001")
        XCTAssertEqual(nextNumber(after: ["INV-2026-0001", "INV-2026-0007"]), "INV-2026-0008")
        XCTAssertEqual(nextNumber(after: ["INV-2025-0099"]), "INV-2026-0001")
        XCTAssertEqual(nextNumber(after: ["INV-2026-9999"]), "INV-2026-10000")
        XCTAssertEqual(nextNumber(after: ["INV-2026-A7", "7", ""]), "INV-2026-0001")
    }

    /// Adding one to the largest integer stopped the app, on every launch if an invoice repeats.
    func testLargestIntegerIsFollowedByAFreeNumber() {
        let largest = "INV-2026-\(Int64.max)"
        XCTAssertEqual(nextNumber(after: [largest]), "INV-2026-0001")
        XCTAssertEqual(
            nextNumber(after: [largest, "INV-2026-0001", "INV-2026-2"]),
            "INV-2026-0003"
        )
    }

    /// The sequence was printed as a 32-bit integer, so a number with a date in it came out
    /// as another, unrelated number.
    func testSequenceMayBeLongerThanThirtyTwoBits() {
        XCTAssertEqual(nextNumber(after: ["INV-2026-20261231001"]), "INV-2026-20261231002")
    }

    /// The store compares numbers without case and surrounding space. A proposal that did not
    /// was refused as a duplicate, and an invoice that repeats was then never written.
    func testComparesNumbersTheWayTheStoreDoes() throws {
        let book = self.book(numbers: [" inv-2026-0004 "])
        let number = book.nextInvoiceNumber(date: date)
        XCTAssertEqual(number, "INV-2026-0005")

        XCTAssertNoThrow(try self.book(numbers: [" inv-2026-0004 ", number]).validateForSave())
    }

    func testNegativeSequenceIsNotASequence() {
        XCTAssertEqual(nextNumber(after: ["INV-2026--5"]), "INV-2026-0001")
    }

    private func nextNumber(after numbers: [String]) -> String {
        book(numbers: numbers).nextInvoiceNumber(date: date)
    }

    private func book(numbers: [String]) -> InvoiceBook {
        InvoiceBook(invoices: numbers.map { number in
            Invoice(
                number: number,
                issueDate: CoreFixtures.timestamp,
                dueDate: CoreFixtures.timestamp
            )
        })
    }
}
