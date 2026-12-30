import AppKit
import InvoiceCore
@testable import InvoiceGenApp
import PDFKit
import SwiftUI
import XCTest

/// Draws the main screens and two invoices with fixed data and writes them to a directory, so that
/// a person can look at them and two versions of the app can be compared pixel by pixel.
///
/// The directory is INVOICEGEN_RENDER_DIRECTORY. Without it the files go to a temporary directory
/// and the test still checks that every screen draws something.
@MainActor
final class RenderProofTests: XCTestCase {
    private static let storeURL = URL(fileURLWithPath: "/tmp/invoicegen-render/store.json")

    override func setUp() async throws {
        _ = NSApplication.shared
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func testInvoicePagesAndText() throws {
        let book = AppFixtures.book()
        for invoice in [AppFixtures.invoiceSent(), AppFixtures.invoiceLong()] {
            let document = InvoiceDocumentPaginator.paginate(invoice: invoice, book: book)
            let data = try InvoiceDocumentRenderer.pdfData(document: document)
            let text = InvoiceTextRenderer.render(invoice: invoice, book: book)
            let pdf = try XCTUnwrap(PDFDocument(data: data))

            XCTAssertEqual(pdf.pageCount, document.pages.count)
            try data.write(to: file("\(invoice.number).pdf"))
            try Data(text.utf8).write(to: file("\(invoice.number).txt"))
            try Data(document.description.utf8).write(to: file("\(invoice.number)-layout.txt"))
        }
    }

    func testScreensWithoutADraft() throws {
        for section in [AppSection.dashboard, .invoices, .clients, .projects, .settings] {
            let model = try makeModel()
            model.selectedSection = section
            try writeScreen("\(section.rawValue)-narrow", model: model, width: 1_000)
            try writeScreen("\(section.rawValue)-wide", model: model, width: 1_900)
        }
    }

    func testDashboardOfAnEmptyStore() throws {
        let model = AppModel(store: LocalInvoiceStore(url: AppFixtures.temporaryStoreURL()))
        try writeScreen("dashboard-empty", model: model, width: 1_000)
    }

    func testInvoiceEditorWithIssues() throws {
        let model = try makeModel()
        model.beginEditingInvoice(id: AppFixtures.invoiceSentID)
        model.invoiceDraft?.value.number = ""
        model.invoiceDraft?.value.currencyCode = "usd"
        model.invoiceDraft?.value.lineItems[0].title = ""
        model.invoiceDraft?.value.lineItems[0].quantity = 0
        model.invoiceDraft?.value.lineItems[1].taxRatePercent = 101
        let draft = try XCTUnwrap(model.invoiceDraft?.value)
        model.editorIssues = EditorValidator.invoiceIssues(for: draft, in: model.book)
        try writeScreen("invoices-issues", model: model, width: 1_900)
    }

    func testContextualEditorsReachedFromAnInvoice() throws {
        let model = try makeModel()
        model.beginEditingInvoice(id: AppFixtures.invoiceSentID)
        model.requestNavigation(to: .client(AppFixtures.clientID), preserveCurrentDraft: true)
        model.beginEditingClient(id: AppFixtures.clientID)
        model.clientDraft?.value.name = ""
        model.editorIssues = EditorValidator.clientIssues(for: Client(name: ""))
        try writeScreen("clients-contextual", model: model, width: 1_000)

        model.cancelClientDraft()
        model.requestNavigation(to: .section(.settings), preserveCurrentDraft: true)
        model.beginEditingSettings()
        model.settingsDraft?.value.businessProfile.currencyCode = "?"
        model.settingsDraft?.value.paymentAcceptanceDetails[0].label = ""
        let settings = try XCTUnwrap(model.settingsDraft?.value)
        model.editorIssues = EditorValidator.settingsIssues(for: settings)
        try writeScreen("settings-contextual", model: model, width: 1_000)
    }

    private func makeModel() throws -> AppModel {
        let store = LocalInvoiceStore(url: Self.storeURL)
        try store.save(AppFixtures.book())
        let model = AppModel(store: store)
        XCTAssertNil(model.errorMessage)
        return model
    }

    /// The window is tall so that a whole editor shows without scrolling, borderless so that the
    /// system does not fit it to the size of a display, and never ordered in.
    private func writeScreen(_ name: String, model: AppModel, width: CGFloat) throws {
        let frame = NSRect(x: 0, y: 0, width: width, height: 2_400)
        let window = NSWindow(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: ContentView().environmentObject(model))
        view.frame = frame
        window.contentView = view
        for _ in 0..<4 {
            view.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.25))
        }

        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        window.contentView = nil
        window.close()

        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(data.count, 10_000, "\(name) looks blank")
        try data.write(to: file("\(name).png"))
    }

    private var directory: URL {
        let environment = ProcessInfo.processInfo.environment
        if let path = environment["INVOICEGEN_RENDER_DIRECTORY"], !path.isEmpty {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return FileManager.default.temporaryDirectory
            .appendingPathComponent("InvoiceGenRenders", isDirectory: true)
    }

    private func file(_ name: String) -> URL {
        directory.appendingPathComponent(name)
    }
}
