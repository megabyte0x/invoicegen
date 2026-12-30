import Foundation
import InvoiceCore

/// The PDF that a mail app picks up. It lives in a directory of its own, so that the file can have
/// the plain name of the invoice, and goes away after a while.
struct InvoiceMailAttachment: Sendable {
    let url: URL

    /// Mail copies the file as soon as the message opens.
    static let cleanupDelaySecondsMail: TimeInterval = 600
    /// In a browser a person drags the file into the message, whenever they get to it.
    static let cleanupDelaySecondsBrowser: TimeInterval = 3_600

    @MainActor
    init(document: InvoiceDocument, invoice: Invoice) throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("InvoiceGen-Mail-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        url = directoryURL
            .appendingPathComponent(InvoiceExportNaming.pdfFileName(for: invoice))
        do {
            try InvoiceDocumentRenderer.writePDF(document: document, to: url)
        } catch {
            remove()
            throw error
        }
    }

    func removeLater(delaySeconds: TimeInterval) {
        precondition(delaySeconds > 0)
        DispatchQueue.main.asyncAfter(deadline: .now() + delaySeconds) {
            remove()
        }
    }

    /// A failure is not worth an alert: macOS empties the temporary directory by itself, so the
    /// file only stays a few days longer.
    func remove() {
        let directoryURL = url.deletingLastPathComponent()
        precondition(directoryURL.lastPathComponent.hasPrefix("InvoiceGen-Mail-"))
        try? FileManager.default.removeItem(at: directoryURL)
    }
}
