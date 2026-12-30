import XCTest
@testable import InvoiceCore

/// What happens to people's invoices when something is wrong with the files. Each test names a way
/// to lose data and shows that the data is still there afterwards.
final class StoreSafetyTests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/")
    private var storeURL: URL { directory.appendingPathComponent("store.json") }
    private var backupURL: URL { directory.appendingPathComponent("store.json.bak") }
    private var store: LocalInvoiceStore { LocalInvoiceStore(url: storeURL) }

    override func setUpWithError() throws {
        directory = CoreFixtures.temporaryStoreURL().deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    func testReplacingADamagedStoreKeepsTheGoodBackup() throws {
        try store.save(book(name: "Good"))
        try store.save(book(name: "Newer"))
        try Data("damaged".utf8).write(to: storeURL)

        try store.save(book(name: "Sample"))

        XCTAssertEqual(try name(at: storeURL), "Sample")
        XCTAssertEqual(try name(at: backupURL), "Good")
        let unreadableURL = directory.appendingPathComponent("store.json.unreadable")
        XCTAssertEqual(try String(contentsOf: unreadableURL, encoding: .utf8), "damaged")
    }

    func testRestoringTheBackupItselfWorks() throws {
        try store.save(book(name: "Good"))
        try store.save(book(name: "Mistake"))

        try store.restoreStore(from: backupURL)

        XCTAssertEqual(try name(at: storeURL), "Good")
        XCTAssertEqual(try name(at: backupURL), "Mistake")
    }

    func testFailedBackupLeavesStoreAndBackupAsTheyWere() throws {
        try store.save(book(name: "Good"))
        try store.save(book(name: "Newer"))
        try setPermissions(0o500, of: directory)
        defer { try? setPermissions(0o700, of: directory) }

        XCTAssertThrowsError(try store.save(book(name: "Lost")))

        XCTAssertEqual(try name(at: storeURL), "Newer")
        XCTAssertEqual(try name(at: backupURL), "Good")
    }

    /// On a disk that ignores case this is the store itself. The old file was deleted before the
    /// copy, so the export took the store with it.
    func testExportToTheSameNameInOtherLettersKeepsTheStore() throws {
        try store.save(book(name: "Good"))
        let exportURL = directory.appendingPathComponent("STORE.json")

        try store.exportStore(to: exportURL)

        XCTAssertEqual(try name(at: storeURL), "Good")
        XCTAssertEqual(try name(at: exportURL), "Good")
    }

    func testExportReplacesAnOlderExport() throws {
        let exportURL = directory.appendingPathComponent("export.json")
        try Data("older".utf8).write(to: exportURL)
        try store.save(book(name: "Good"))

        try store.exportStore(to: exportURL)

        XCTAssertEqual(try name(at: exportURL), "Good")
        XCTAssertEqual(try fileNames(), ["export.json", "store.json"])
    }

    func testDamagedStoreIsNotExportedOverAGoodExport() throws {
        let exportURL = directory.appendingPathComponent("export.json")
        try store.save(book(name: "Good"))
        try store.exportStore(to: exportURL)
        try Data("damaged".utf8).write(to: storeURL)

        XCTAssertThrowsError(try store.exportStore(to: exportURL))
        XCTAssertEqual(try name(at: exportURL), "Good")
    }

    /// A store that is a link to a disk that is not connected looked empty, and the first save
    /// put a new store in its place.
    func testLinkToAMissingFileIsNotAnEmptyStore() throws {
        try FileManager.default.createSymbolicLink(
            at: storeURL,
            withDestinationURL: directory.appendingPathComponent("not-connected.json")
        )
        XCTAssertThrowsError(try store.load())
    }

    func testBackupOfALinkedStoreIsACopyAndNotALink() throws {
        let targetURL = directory.appendingPathComponent("elsewhere.json")
        try LocalInvoiceStore(url: targetURL).save(book(name: "Good"))
        try FileManager.default.createSymbolicLink(at: storeURL, withDestinationURL: targetURL)

        try store.save(book(name: "Newer"))

        XCTAssertEqual(try name(at: storeURL), "Newer")
        XCTAssertEqual(try name(at: backupURL), "Good")
    }

    func testStoreFromANewerVersionIsRefusedAndUnchanged() throws {
        let text = #"{"schemaVersion": 3, "invoices": [], "somethingNew": true}"#
        try Data(text.utf8).write(to: storeURL)

        XCTAssertThrowsError(try store.load()) { error in
            XCTAssertEqual(error as? LocalInvoiceStoreError, .schemaVersionTooNew(3))
            XCTAssertTrue(error.localizedDescription.contains("Update InvoiceGen"))
        }
        XCTAssertEqual(try String(contentsOf: storeURL, encoding: .utf8), text)
    }

    func testFileAboveTheSizeLimitIsRefusedBeforeReading() throws {
        FileManager.default.createFile(atPath: storeURL.path, contents: nil)
        let handle = try FileHandle(forWritingTo: storeURL)
        try handle.truncate(atOffset: UInt64(Limits.storeSizeBytesMax) + 1)
        try handle.close()

        XCTAssertThrowsError(try store.load()) { error in
            XCTAssertEqual(
                error as? LocalInvoiceStoreError,
                .storeTooLarge(path: storeURL.path, sizeBytes: Limits.storeSizeBytesMax + 1)
            )
        }
    }

    /// ISO 8601 text has four digits for the year and no era. What a date outside of that becomes
    /// depends on the version of macOS, so this pins what matters: it is kept or it is refused, and
    /// it never becomes another date.
    func testUnusualDateIsKeptOrRefusedAndNeverChanged() throws {
        let dates = [
            Date.distantPast, Date.distantFuture,
            Date(timeIntervalSince1970: 400_000_000_000),
            Date(timeIntervalSince1970: -100_000_000_000)
        ]
        for date in dates {
            try store.save(book(name: "Good"))
            var invoice = CoreFixtures.invoice()
            invoice.issueDate = date
            invoice.dueDate = date
            do {
                try store.save(InvoiceBook(invoices: [invoice]))
            } catch {
                XCTAssertEqual(error as? LocalInvoiceStoreError, .encodingNotReadable, "\(date)")
                XCTAssertEqual(try name(at: storeURL), "Good")
                continue
            }
            let loaded = try XCTUnwrap(store.load().invoices.first)
            XCTAssertEqual(loaded.dueDate.timeIntervalSince(date), 0, accuracy: 1, "\(date)")
        }
    }

    /// Fractions of a second, a negative zero and every kind of character are not damage.
    func testOrdinaryOdditiesAreSaved() throws {
        var saved = CoreFixtures.book()
        saved.invoices[0].dueDate.addTimeInterval(0.987)
        saved.invoices[0].payments[0].paidAt = Date(timeIntervalSince1970: -0.5)
        saved.invoices[0].lineItems[0].taxRatePercent = -0.0
        saved.invoices[0].notes = "\u{0}\u{1F}\u{2028}/\\\"🧾\u{301}"

        try store.save(saved)
        let loaded = try store.load()

        XCTAssertEqual(loaded.invoices[0].notes, saved.invoices[0].notes)
        XCTAssertEqual(
            loaded.invoices[0].dueDate.timeIntervalSince(saved.invoices[0].dueDate),
            0,
            accuracy: 1
        )
    }

    private func book(name: String) -> InvoiceBook {
        InvoiceBook(businessProfile: BusinessProfile(name: name))
    }

    private func name(at url: URL) throws -> String {
        try StoreCoding.decode(Data(contentsOf: url)).businessProfile.name
    }

    private func fileNames() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    }

    private func setPermissions(_ permissions: Int, of url: URL) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: permissions],
            ofItemAtPath: url.path
        )
    }
}
