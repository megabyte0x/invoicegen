import AppKit
import InvoiceCore
import SwiftUI
import UniformTypeIdentifiers

/// The invoice as its client will see it, with the ways to get it to them.
struct InvoicePreviewView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var invoice: Invoice
    var book: InvoiceBook
    /// While a line item is invalid there is nothing to draw or send. Its amounts would be shown
    /// as zero.
    var isPaused = false
    @State private var isConfirmingMarkSent = false
    @State private var isChoosingMailMethod = false
    @State private var mailNotice: String?
    @State private var scaleMode: PreviewScaleMode = .fitWidth

    /// Long enough for the sheet to be gone. Opening another app under a sheet leaves it stuck.
    private static let sheetDismissalDelay: Duration = .milliseconds(150)

    private var document: InvoiceDocument {
        InvoiceDocumentPaginator.paginate(invoice: invoice, book: book)
    }

    var body: some View {
        VStack(spacing: 0) {
            InvoicePreviewHeader(
                mailNotice: mailNotice,
                isPaused: isPaused,
                scaleMode: $scaleMode,
                mail: { isChoosingMailMethod = true },
                export: exportInvoicePDF
            )

            Divider()

            if isPaused {
                InvoicePreviewPausedView()
            } else {
                InvoicePreviewCanvas(document: document, scaleMode: $scaleMode)
            }
        }
        .background(Color.runeyPreviewBackground)
        .sheet(isPresented: $isChoosingMailMethod) {
            MailInvoiceMethodSheet {
                dismissMailMethodSheet(then: mailInvoiceWithMailApp)
            } useBrowser: {
                dismissMailMethodSheet(then: mailInvoiceWithBrowser)
            } cancel: {
                isChoosingMailMethod = false
            }
        }
        .alert("Mark invoice as sent?", isPresented: $isConfirmingMarkSent) {
            Button("Mark as Sent") {
                invoice.status = .sent
            }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text(
                "The email compose window has been opened. "
                    + "Mark this invoice as sent only if you intend to send it."
            )
        }
    }

    private func exportInvoicePDF() {
        // The invoice as it is now. The person may go on editing while the panel is open.
        let exportDocument = document
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = InvoiceExportNaming.pdfFileName(for: invoice)
        panel.directoryURL = FileManager.default.urls(
            for: .downloadsDirectory,
            in: .userDomainMask
        ).first

        let handleResponse: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let destinationURL = panel.url else { return }
            do {
                try InvoiceDocumentRenderer.writePDF(
                    document: exportDocument,
                    to: destinationURL
                )
            } catch {
                model.errorMessage = "Could not export invoice: \(error.localizedDescription)"
            }
        }

        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            panel.begin(completionHandler: handleResponse)
        }
    }

    private func dismissMailMethodSheet(then action: @escaping @MainActor @Sendable () -> Void) {
        isChoosingMailMethod = false
        Task {
            // Nobody cancels this task, so sleeping does not fail.
            try? await Task.sleep(for: Self.sheetDismissalDelay)
            action()
        }
    }

    private func mailInvoiceWithMailApp() {
        let draft = InvoiceMailDraft(invoice: invoice, book: book)
        do {
            let attachment = try InvoiceMailAttachment(document: document, invoice: invoice)
            try removing(attachment) {
                try InvoiceMailAppleScript.compose(draft: draft, attachmentURL: attachment.url)
            }
            attachment.removeLater(delaySeconds: InvoiceMailAttachment.cleanupDelaySecondsMail)
        } catch {
            model.errorMessage = "Could not prepare invoice email: \(error.localizedDescription)"
            return
        }

        mailNotice = draft.isMissingRecipient
            ? "No client email. Mail opened without a recipient."
            : nil
        isConfirmingMarkSent = true
    }

    private func mailInvoiceWithBrowser() {
        let draft = InvoiceMailDraft(invoice: invoice, book: book)
        do {
            let attachment = try InvoiceMailAttachment(document: document, invoice: invoice)
            try removing(attachment) {
                try openBrowserMail(draft: draft, attachmentURL: attachment.url)
            }
            attachment.removeLater(delaySeconds: InvoiceMailAttachment.cleanupDelaySecondsBrowser)
        } catch {
            model.errorMessage = "Could not prepare browser email: \(error.localizedDescription)"
            return
        }

        mailNotice = draft.isMissingRecipient
            ? "Browser email opened without a recipient. Attach the revealed PDF manually."
            : "Browser email opened. Attach the revealed PDF manually."
        isConfirmingMarkSent = true
    }

    /// Shows the file in Finder first, so that the message ends up in front of it.
    private func openBrowserMail(draft: InvoiceMailDraft, attachmentURL: URL) throws {
        guard let mailtoURL = InvoiceMailtoURL.url(for: draft) else {
            throw InvoiceMailError.browserNotOpened
        }
        guard NSWorkspace.shared.selectFile(
            attachmentURL.path,
            inFileViewerRootedAtPath: attachmentURL.deletingLastPathComponent().path
        ) else {
            throw InvoiceMailError.attachmentNotRevealed
        }
        guard NSWorkspace.shared.open(mailtoURL) else {
            throw InvoiceMailError.browserNotOpened
        }
    }

    /// Nobody needs the attachment of a message that did not open.
    private func removing(
        _ attachment: InvoiceMailAttachment,
        onFailureOf action: () throws -> Void
    ) throws {
        do {
            try action()
        } catch {
            attachment.remove()
            throw error
        }
    }
}

/// Buttons in one row where there is room, and stacked where there is not.
private struct InvoicePreviewHeader: View {
    var mailNotice: String?
    var isPaused: Bool
    @Binding var scaleMode: PreviewScaleMode
    var mail: () -> Void
    var export: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                mailNoticeLabel

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    mailButton
                    exportButton
                    scalePicker
                        .frame(width: 210)
                }
                .fixedSize()
            }

            VStack(alignment: .leading, spacing: 10) {
                mailNoticeLabel

                HStack(alignment: .top, spacing: 8) {
                    mailButton
                        .frame(maxWidth: .infinity)

                    exportButton
                        .frame(maxWidth: .infinity)
                }

                scalePicker
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var mailNoticeLabel: some View {
        if let mailNotice {
            Label(mailNotice, systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(Color.runeyMuted)
                .lineLimit(2)
        }
    }

    private var mailButton: some View {
        Button(action: mail) {
            Label("Mail Invoice", systemImage: "envelope")
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .disabled(isPaused)
        .help(isPaused ? "Fix invalid line-item values before mailing this invoice." : "")
    }

    private var exportButton: some View {
        Button(action: export) {
            Label("Export PDF...", systemImage: "square.and.arrow.down")
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .disabled(isPaused)
        .help(isPaused ? "Fix invalid line-item values before exporting this invoice." : "")
    }

    private var scalePicker: some View {
        Picker("Preview scale", selection: $scaleMode) {
            ForEach(PreviewScaleMode.allCases) { mode in
                Text(mode.label).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}

private struct InvoicePreviewPausedView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(Color.runeyDestructive)
            Text("Fix invalid line-item values to update this preview.")
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.runeyPreviewBackground)
    }
}
