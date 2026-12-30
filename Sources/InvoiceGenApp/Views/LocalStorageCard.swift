import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Where the store is, and everything that copies or replaces it as a whole.
struct LocalStorageCard: View {
    @EnvironmentObject private var model: AppModel
    let sceneID: UUID

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Local Data Storage")
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)

            VStack(alignment: .leading, spacing: 6) {
                RuneyFormLabel(title: "Active Store Path")

                Text(model.store.url.path)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Color.runeyPrimary)
                    .textSelection(.enabled)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        .thinMaterial,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .runeyBorder(cornerRadius: 6, opacity: 0.75)
            }

            VStack(alignment: .leading, spacing: 10) {
                buttonRow { fullWidth in maintenanceButtons(fullWidth: fullWidth) }
                buttonRow { fullWidth in locationButtons(fullWidth: fullWidth) }
            }
            .padding(.top, 4)
        }
        .runeyCard()
    }

    /// Buttons next to each other where they fit, and below each other where they do not.
    private func buttonRow<Buttons: View>(
        @ViewBuilder buttons: (Bool) -> Buttons
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                buttons(false)
            }

            VStack(alignment: .leading, spacing: 10) {
                buttons(true)
            }
        }
    }

    @ViewBuilder
    private func maintenanceButtons(fullWidth: Bool) -> some View {
        RuneyLabelButton(
            "Reload From Disk",
            systemImage: "arrow.clockwise",
            fullWidth: fullWidth
        ) {
            model.requestStoreReplacement(.reloadFromDisk, from: sceneID)
        }
        .help("Reload the local store from disk after confirmation.")

        RuneyLabelButton(
            "Export Backup",
            systemImage: "square.and.arrow.up",
            fullWidth: fullWidth,
            action: exportBackup
        )

        RuneyLabelButton(
            "Restore Backup",
            systemImage: "arrow.down.doc",
            fullWidth: fullWidth,
            action: chooseBackupToRestore
        )

        RuneyLabelButton(
            "Seed Sample Data",
            systemImage: "doc.text.fill.badge.plus",
            variant: .prominent,
            fullWidth: fullWidth
        ) {
            model.requestStoreReplacement(.sampleData, from: sceneID)
        }
    }

    @ViewBuilder
    private func locationButtons(fullWidth: Bool) -> some View {
        RuneyLabelButton("Open Store Folder", systemImage: "folder", fullWidth: fullWidth) {
            NSWorkspace.shared.activateFileViewerSelecting([model.store.url])
        }

        RuneyLabelButton("Copy Store Path", systemImage: "doc.on.doc", fullWidth: fullWidth) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(model.store.url.path, forType: .string)
            model.errorMessage = "Copied local store path."
        }
    }

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "Local-Invoice-store-backup.json"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            model.exportStore(to: url)
        }
    }

    private func chooseBackupToRestore() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            model.requestStoreReplacement(.backup(url), from: sceneID)
        }
    }
}
