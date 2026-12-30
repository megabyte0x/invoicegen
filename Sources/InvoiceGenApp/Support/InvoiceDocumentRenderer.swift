import AppKit
import PDFKit
import SwiftUI

enum InvoiceDocumentRenderError: LocalizedError {
    case pageEncodingFailed(index: Int)
    case documentEncodingFailed

    var errorDescription: String? {
        switch self {
        case .pageEncodingFailed(let index): "Could not render invoice page \(index + 1)."
        case .documentEncodingFailed: "Could not encode the invoice PDF."
        }
    }
}

/// Draws a document to PDF, one page at a time, through the print system. That keeps text as
/// text, so a client can search and copy it.
@MainActor
enum InvoiceDocumentRenderer {
    static func pdfData(document: InvoiceDocument) throws -> Data {
        precondition(!document.pages.isEmpty)
        let pdf = PDFDocument()
        for (index, page) in document.pages.enumerated() {
            guard let pageRendered = pdfPage(for: page) else {
                throw InvoiceDocumentRenderError.pageEncodingFailed(index: index)
            }
            pdf.insert(pageRendered, at: index)
        }

        // PDFKit reports a page that it could not insert in no other way.
        guard pdf.pageCount == document.pages.count else {
            throw InvoiceDocumentRenderError.documentEncodingFailed
        }
        guard let data = pdf.dataRepresentation() else {
            throw InvoiceDocumentRenderError.documentEncodingFailed
        }
        return data
    }

    static func writePDF(document: InvoiceDocument, to url: URL) throws {
        precondition(url.isFileURL)
        try pdfData(document: document).write(to: url, options: .atomic)
    }

    private static func pdfPage(for page: InvoiceDocumentPage) -> PDFPage? {
        let view = NSHostingView(rootView: InvoiceDocumentPageView(page: page))
        view.frame = NSRect(origin: .zero, size: InvoiceDocument.pageSize)

        let data = NSMutableData()
        let operation = NSPrintOperation.pdfOperation(
            with: view,
            inside: view.bounds,
            to: data,
            printInfo: printInfo()
        )
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        guard operation.run() else { return nil }
        return PDFDocument(data: data as Data)?.page(at: 0)
    }

    /// The margins are part of the page view, so the print system adds none.
    private static func printInfo() -> NSPrintInfo {
        let printInfo = NSPrintInfo()
        printInfo.paperSize = InvoiceDocument.pageSize
        printInfo.orientation = .portrait
        printInfo.leftMargin = 0
        printInfo.rightMargin = 0
        printInfo.topMargin = 0
        printInfo.bottomMargin = 0
        return printInfo
    }
}
