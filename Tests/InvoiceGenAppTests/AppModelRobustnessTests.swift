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
