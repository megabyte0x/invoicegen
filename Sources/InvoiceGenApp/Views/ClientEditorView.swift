import InvoiceCore
import SwiftUI

struct ClientEditorView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isConfirmingDelete = false
    @State private var touchedFields: Set<EditorField> = []
    @State private var commandTargetID = UUID()
    @FocusState private var focusedField: EditorField?

    var body: some View {
        Group {
            if let session = model.clientDraft {
                editor(session: session)
            } else {
                ClientEmptyStateView()
            }
        }
        .focusedSceneValue(
            \.draftCommandTarget,
            DraftCommandTarget(
                id: commandTargetID,
                kind: .client,
                save: saveClient,
                cancel: cancelClient
            )
        )
        .onChange(of: focusedField) { oldValue, _ in
            if let oldValue {
                touchedFields.insert(oldValue)
            }
        }
        .onChange(of: model.focusedEditorField) { _, field in
            guard let field, field.draftKind == .client else { return }
            focusedField = field
        }
        .alert("Delete client?", isPresented: $isConfirmingDelete) {
            Button("Delete Client", role: .destructive) {
                model.deleteSelectedClient()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This permanently removes the client from the local store and unassigns it from "
                    + "related invoices and projects."
            )
        }
    }

    private func editor(session: DraftSession<Client>) -> some View {
        let client = model.draftBinding(\.clientDraft, fallback: session.value)

        return GeometryReader { geometry in
            let width = geometry.size.width

            ScrollView {
                VStack(spacing: 24) {
                    header(isDirty: session.isDirty)
                    informationCard(
                        client: client,
                        availableWidth: WorkspaceContentMetrics.fieldRowWidth(for: width)
                    )
                    notesCard(client: client)

                    if session.origin == .persisted {
                        DeleteEntityCard(title: "Delete Client") {
                            isConfirmingDelete = true
                        }
                    }
                }
                .padding(WorkspaceContentMetrics.padding(for: width))
                .responsiveEditorFrame(availableWidth: width)
            }
        }
        .navigationTitle(client.wrappedValue.name)
    }

    private func header(isDirty: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let invoiceNumber = model.contextualReturnInvoiceNumber {
                ReturnToInvoiceButton(
                    invoiceNumber: invoiceNumber,
                    isDisabled: isDirty,
                    disabledHelp: "Save or Cancel client changes before returning.",
                    action: returnToInvoice
                )
            }

            EditorActionBar(
                title: "Client editor actions",
                isDirty: isDirty,
                save: saveClient,
                cancel: cancelClient
            )
        }
    }

    private func informationCard(
        client: Binding<Client>,
        availableWidth: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Client Information")
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)

            VStack(alignment: .leading, spacing: 14) {
                AdaptiveFieldRow(availableWidth: availableWidth) {
                    EditorTextField(
                        "Client Name",
                        text: client.name,
                        field: .clientName,
                        focusedField: $focusedField,
                        issue: issueMessage(for: .clientName, client: client.wrappedValue)
                    )
                    EditorTextField(
                        "Company / Organization",
                        text: client.company,
                        focusedField: $focusedField
                    )
                }

                AdaptiveFieldRow(availableWidth: availableWidth) {
                    EditorTextField(
                        "Email Address",
                        text: client.email,
                        focusedField: $focusedField
                    )
                    EditorMultilineField("Billing Address", text: client.address)
                }
            }
        }
        .runeyCard()
    }

    private func notesCard(client: Binding<Client>) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Internal Notes")
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)

            RuneyMultilineEditor(
                text: client.notes,
                minHeight: 120,
                accessibilityLabel: "Internal notes"
            )
        }
        .runeyCard()
    }

    private func issueMessage(for field: EditorField, client: Client) -> String? {
        let wasSubmitted = model.editorIssues.contains { $0.field == field }
        guard touchedFields.contains(field) || wasSubmitted else { return nil }
        return EditorValidator.clientIssues(for: client).first { $0.field == field }?.message
    }

    private func saveClient() {
        switch model.submitDraft(.client) {
        case .saved, .notSaved:
            break
        case .rejected(let issues):
            touchedFields.formUnion(issues.map(\.field))
            focusedField = issues.first?.field
        }
    }

    /// Goes back to the stored client and stays in its editor, unless the person came from an
    /// invoice. Then it goes back there.
    private func cancelClient() {
        let session = model.clientDraft
        let cameFromInvoice = model.contextualReturnInvoiceNumber != nil
        model.cancelClientDraft()
        model.clearEditorIssues()
        touchedFields.removeAll()

        if cameFromInvoice {
            returnToInvoice()
        } else if let session, session.origin == .persisted {
            model.beginEditingClient(id: session.baseline.id)
        }
    }

    private func returnToInvoice() {
        guard model.clientDraft?.isDirty != true else { return }
        model.cancelClientDraft()
        model.returnToContextualInvoice()
    }
}
