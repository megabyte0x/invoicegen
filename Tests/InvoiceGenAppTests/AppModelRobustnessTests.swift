import InvoiceCore
@testable import InvoiceGenApp
import XCTest

/// The app with a store that is valid JSON and otherwise wrong, and with a disk that says no.
@MainActor
final class AppModelRobustnessTests: XCTestCase {
    /// The wait until a date after the year 2554 is more nanoseconds than fit into 64 bits. The
    /// app stopped while it launched, every time, until someone edited the store by hand.
    func testDateInTheFarFutureDoesNotStopTheLaunch() throws {
        let store = LocalInvoiceStore(url: AppFixtures.temporaryStoreURL())
        let dateFar = Date(timeIntervalSince1970: 253_370_764_800)
        var invoice = AppFixtures.invoiceSent()
        invoice.autoGeneration.nextGenerationDate = dateFar
        try store.save(InvoiceBook(invoices: [invoice]))

        let model = AppModel(store: store)

        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.automaticGenerationCheckScheduledFor, dateFar)
    }

    /// A due invoice that could not be saved was tried again at once, without end. The alert came
    /// back as soon as it was closed, and the app used a whole processor core.
    func testFailedAutomaticInvoiceIsNotRetriedAtOnce() async throws {
        let model = AppModel(store: try unwritableStore())
        let now = Date()
        var invoice = AppFixtures.invoiceSent()
        invoice.autoGeneration.nextGenerationDate = now.addingTimeInterval(-60)
        model.book.invoices = [invoice]

        model.runScheduledAutomaticGenerationCheck(now: now)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertEqual(model.book.invoices.count, 1)

        model.errorMessage = nil
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertNil(model.errorMessage)
        XCTAssertNotNil(model.automaticGenerationCheckScheduledFor)
    }

    func testAbsurdPaymentTermsDoNotStopANewInvoice() {
        let model = AppModel(store: LocalInvoiceStore(url: AppFixtures.temporaryStoreURL()))
        for days in [Int64.max, .min] {
            model.book.businessProfile.paymentTermsDays = days
            model.beginNewInvoice(now: AppFixtures.timestamp)
            let invoice = model.invoiceDraft?.value
            XCTAssertEqual(invoice?.dueDateIsBeforeIssueDate, false)
        }
        XCTAssertEqual(model.invoiceDraft?.value.terms, "Net 0.")
    }

    /// The focus goes to the first issue. Among fields with unreadable text it used to depend on
    /// the random identifiers of the line items.
    func testSubmissionIssuesFollowTheOrderOfTheForm() throws {
        let model = AppModel(store: LocalInvoiceStore(url: AppFixtures.temporaryStoreURL()))
        let invoice = AppFixtures.invoiceSent()
        model.book.invoices = [invoice]
        model.beginEditingInvoice(id: invoice.id)
        let fields: [EditorField] = [
            .lineItemQuantity(invoice.lineItems[0].id),
            .lineItemTaxRate(invoice.lineItems[0].id),
            .lineItemUnitPrice(invoice.lineItems[1].id),
            .automaticGenerationInterval
        ]
        for field in fields.reversed() {
            model.updateTransientEditorInputValidity(field: field, isValid: false)
        }

        XCTAssertEqual(model.submissionIssues(for: .invoice).map(\.field), fields)
        XCTAssertEqual(
            model.submitDraft(.invoice),
            .rejected(fields.map { EditorIssue(field: $0, message: $0.inputInvalidMessage ?? "") })
        )
        XCTAssertEqual(model.focusedEditorField, fields.first)

        for field in fields {
            model.updateTransientEditorInputValidity(field: field, isValid: true)
        }
        XCTAssertEqual(model.submitDraft(.invoice), .saved)
        XCTAssertFalse(model.hasDirtyDraft)
        XCTAssertEqual(model.editorIssues, [])
    }

    func testSubmitDraftReportsAStoreThatCannotBeWritten() throws {
        let model = AppModel(store: try unwritableStore())
        XCTAssertEqual(model.submitDraft(.client), .notSaved)
        XCTAssertNil(model.errorMessage)

        model.beginNewClient()
        XCTAssertEqual(model.submitDraft(.client), .notSaved)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertTrue(model.isDraftDirty(.client))
        XCTAssertEqual(model.book.clients, [])
    }

    func testDeletingAClientDoesNotMakeAnOpenInvoiceDirty() {
        let model = AppModel(store: LocalInvoiceStore(url: AppFixtures.temporaryStoreURL()))
        model.book = AppFixtures.book()
        model.beginEditingInvoice(id: AppFixtures.invoiceSentID)
        model.selectedClientID = AppFixtures.clientID

        model.deleteSelectedClient()

        XCTAssertNil(model.errorMessage)
        XCTAssertNil(model.invoiceDraft?.value.clientId)
        XCTAssertFalse(model.isDraftDirty(.invoice))
    }

    func testEveryNumberFieldHasAMessageAndAnEditor() {
        let id = AppFixtures.invoiceSentID
        let fields = EditorField.lineItemAmounts(id)
            + [.automaticGenerationInterval, .projectHourlyRate, .paymentTermsDays]
        for field in fields {
            XCTAssertNotNil(field.inputInvalidMessage)
        }
        XCTAssertTrue(EditorField.lineItemAmounts(id).allSatisfy(\.isLineItemAmount))
        XCTAssertEqual(EditorField.lineItemTitle(id).lineItemID, id)
        XCTAssertNil(EditorField.clientName.lineItemID)
    }

    /// The app saved the book that it had read at launch. An invoice that the command line tool
    /// had added since then was gone, without a word.
    func testInvoicesFromTheCommandLineToolSurviveASave() throws {
        let url = AppFixtures.temporaryStoreURL()
        try LocalInvoiceStore(url: url).save(InvoiceBook(invoices: [AppFixtures.invoiceSent()]))
        let model = AppModel(store: LocalInvoiceStore(url: url))
        model.beginNewClient()

        try addInvoice(number: "INV-FROM-CLI", to: url)
        try model.commitClientDraft()
        XCTAssertEqual(model.book.invoices.map(\.number), ["INV-2026-0001", "INV-FROM-CLI"])
        XCTAssertEqual(model.book.clients.count, 1)

        try addInvoice(number: "INV-FROM-CLI-2", to: url)
        model.selectedClientID = model.book.clients.first?.id
        model.deleteSelectedClient()
        XCTAssertEqual(model.book.invoices.count, 3)
        XCTAssertEqual(model.book.clients.count, 0)

        let onDisk = try LocalInvoiceStore(url: url).load()
        XCTAssertEqual(onDisk.invoices.map(\.number), model.book.invoices.map(\.number))
    }

    func testANumberThatTheCommandLineToolTookIsAnIssueNextToItsField() throws {
        let url = AppFixtures.temporaryStoreURL()
        try LocalInvoiceStore(url: url).save(InvoiceBook())
        let model = AppModel(store: LocalInvoiceStore(url: url))
        model.beginNewInvoice()
        let number = try XCTUnwrap(model.invoiceDraft?.value.number)

        try addInvoice(number: number, to: url)

        XCTAssertEqual(model.submitDraft(.invoice), .rejected([
            EditorIssue(field: .invoiceNumber, message: "Invoice number must be unique.")
        ]))
        XCTAssertEqual(try LocalInvoiceStore(url: url).load().invoices.count, 1)
    }

    func testPaymentDetailsAddedElsewhereSurviveSavingTheSettings() throws {
        let url = AppFixtures.temporaryStoreURL()
        try LocalInvoiceStore(url: url).save(AppFixtures.book())
        let model = AppModel(store: LocalInvoiceStore(url: url))
        model.beginEditingSettings()
        model.settingsDraft?.value.paymentAcceptanceDetails.removeFirst()
        model.addPaymentAcceptanceDetail(kind: .bankDetails)

        let store = LocalInvoiceStore(url: url)
        var book = try store.load()
        book.paymentAcceptanceDetails.append(
            PaymentAcceptanceDetail(kind: .bankDetails, label: "Elsewhere")
        )
        try store.save(book)
        XCTAssertEqual(model.submitDraft(.settings), .saved)

        let labels = ["USDC wallet", "Bank account", "Elsewhere"]
        XCTAssertEqual(model.book.paymentAcceptanceDetails.map(\.label), labels)
        XCTAssertEqual(model.settingsDraft?.value.paymentAcceptanceDetails.map(\.label), labels)
    }

    /// If someone deletes the store while the app is open, the app has the only copy.
    func testABookIsNotDroppedBecauseItsFileIsGone() throws {
        let url = AppFixtures.temporaryStoreURL()
        try LocalInvoiceStore(url: url).save(InvoiceBook(invoices: [AppFixtures.invoiceSent()]))
        let model = AppModel(store: LocalInvoiceStore(url: url))
        try FileManager.default.removeItem(at: url)

        model.beginNewClient()
        try model.commitClientDraft()

        let onDisk = try LocalInvoiceStore(url: url).load()
        XCTAssertEqual(onDisk.invoices.count, 1)
        XCTAssertEqual(onDisk.clients.count, 1)
    }

    func testAStoreThatWasDamagedMeanwhileIsNotOverwritten() throws {
        let url = AppFixtures.temporaryStoreURL()
        try LocalInvoiceStore(url: url).save(InvoiceBook(invoices: [AppFixtures.invoiceSent()]))
        let model = AppModel(store: LocalInvoiceStore(url: url))
        try Data("damaged".utf8).write(to: url)

        model.beginNewClient()
        XCTAssertEqual(model.submitDraft(.client), .notSaved)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "damaged")
    }

    /// What the command line tool does: read, add, write, with a store object of its own.
    private func addInvoice(number: String, to url: URL) throws {
        let store = LocalInvoiceStore(url: url)
        var book = try store.load()
        book.invoices.append(Invoice(
            number: number,
            issueDate: AppFixtures.timestamp,
            dueDate: AppFixtures.dateFarFuture
        ))
        try store.save(book)
    }

    /// A store inside of a file, where no directory can be made.
    private func unwritableStore() throws -> LocalInvoiceStore {
        let fileURL = AppFixtures.temporaryStoreURL()
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("a file".utf8).write(to: fileURL)
        return LocalInvoiceStore(url: fileURL.appendingPathComponent("store.json"))
    }
}
