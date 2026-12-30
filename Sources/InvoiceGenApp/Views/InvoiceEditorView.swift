import InvoiceCore
import SwiftUI

/// The editor of one invoice: its state, its alerts and how its parts are laid out. The parts are
/// cards with a file of their own.
struct InvoiceEditorView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var requestedPresentation: InvoiceEditorPresentation
    @State private var isConfirmingMarkUnpaid = false
    @State private var isConfirmingDelete = false
    @State private var lineItemIDPendingDeletion: UUID?
    @State private var intervalDraft: String?
    @State private var touchedFields: Set<EditorField> = []
    @State private var numericInputResetGeneration: Int64 = 0
    @State private var commandTargetID = UUID()
    @FocusState private var focusedField: EditorField?

    var body: some View {
        content
            .focusedSceneValue(
                \.draftCommandTarget,
                DraftCommandTarget(
                    id: commandTargetID,
                    kind: .invoice,
                    save: saveInvoice,
                    cancel: cancelInvoice
                )
            )
            .modifier(InvoiceEditorAlerts(
                isConfirmingMarkUnpaid: $isConfirmingMarkUnpaid,
                isConfirmingDelete: $isConfirmingDelete,
                lineItemIDPendingDeletion: $lineItemIDPendingDeletion,
                markUnpaid: { model.invoiceDraft?.value.markUnpaid() },
                deleteInvoice: { model.deleteSelectedInvoice() },
                deleteLineItem: deleteLineItem
            ))
            .onChange(of: model.invoiceDraft?.value.id) { _, _ in
                resetEditorState()
            }
            .onChange(of: focusedField) { oldValue, newValue in
                if let oldValue {
                    touchedFields.insert(oldValue)
                }
                if oldValue == .automaticGenerationInterval, newValue != oldValue {
                    dropIntervalDraftIfValid()
                }
            }
            .onChange(of: model.focusedEditorField) { _, field in
                guard let field, field.draftKind == .invoice else { return }
                focusedField = field
            }
    }

    @ViewBuilder
    private var content: some View {
        if let session = model.invoiceDraft {
            editor(session: session)
        } else {
            InvoiceEmptyStateView()
        }
    }

    private func editor(session: DraftSession<Invoice>) -> some View {
        let invoice = model.draftBinding(\.invoiceDraft, fallback: session.value)

        return GeometryReader { geometry in
            let presentation = WorkspaceLayoutPolicy.invoiceEditor(
                width: max(0, geometry.size.width),
                requested: requestedPresentation
            )

            VStack(spacing: 0) {
                if presentation != .sideBySide {
                    presentationPicker
                    Divider()
                }

                switch presentation {
                case .edit:
                    form(invoice: invoice, session: session)
                case .preview:
                    preview(invoice: invoice)
                case .sideBySide:
                    HSplitView {
                        form(invoice: invoice, session: session)
                        preview(invoice: invoice)
                    }
                }
            }
        }
        .navigationTitle(invoice.wrappedValue.number)
    }

    private var presentationPicker: some View {
        HStack {
            Spacer()

            Picker("Invoice mode", selection: $requestedPresentation) {
                Text("Edit").tag(InvoiceEditorPresentation.edit)
                Text("Preview").tag(InvoiceEditorPresentation.preview)
            }
            .pickerStyle(.segmented)
            .frame(width: 220)

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func preview(invoice: Binding<Invoice>) -> some View {
        InvoicePreviewView(
            invoice: invoice,
            book: model.book,
            isPaused: hasInvalidAmounts
        )
    }

    private func form(
        invoice: Binding<Invoice>,
        session: DraftSession<Invoice>
    ) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        EditorActionBar(
                            title: "Invoice editor actions",
                            isDirty: session.isDirty || hasInvalidInput,
                            save: saveInvoice,
                            cancel: cancelInvoice
                        )

                        cards(
                            invoice: invoice,
                            proxy: proxy,
                            availableWidth: WorkspaceContentMetrics.fieldRowWidth(for: width)
                        )

                        if session.origin == .persisted {
                            DeleteEntityCard(title: "Delete Invoice") {
                                isConfirmingDelete = true
                            }
                            .padding(.bottom, 24)
                        }
                    }
                    .padding(WorkspaceContentMetrics.padding(for: width))
                    .responsiveEditorFrame(availableWidth: width)
                }
                .onChange(of: model.focusedEditorField) { _, field in
                    guard let itemID = field?.lineItemID else { return }
                    withAnimation {
                        proxy.scrollTo(itemID, anchor: .center)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func cards(
        invoice: Binding<Invoice>,
        proxy: ScrollViewProxy,
        availableWidth: CGFloat
    ) -> some View {
        InvoiceDetailsCard(
            invoice: invoice,
            availableWidth: availableWidth,
            hasInvalidInput: hasInvalidInput,
            focusedField: $focusedField,
            issueMessage: issueMessage
        )
        AutomaticGenerationCard(
            invoice: invoice,
            intervalDraft: $intervalDraft,
            issue: issueMessage(for: .automaticGenerationInterval),
            focusedField: $focusedField,
            onSubmitInterval: {
                touchedFields.insert(.automaticGenerationInterval)
                dropIntervalDraftIfValid()
            }
        )
        LineItemsCard(
            invoice: invoice,
            availableWidth: availableWidth,
            numericInputResetGeneration: numericInputResetGeneration,
            focusedField: $focusedField,
            issueMessage: issueMessage,
            touched: { touchedFields.insert($0) },
            requestDeletion: { lineItemIDPendingDeletion = $0 },
            added: { focusLineItem($0, proxy: proxy) }
        )
        NotesAndTermsCard(invoice: invoice)
        InvoicePaymentAcceptanceCard(
            invoice: invoice,
            isManagingDisabled: hasInvalidInput,
            manage: managePaymentDetails
        )
        InvoiceSummaryCard(
            invoice: invoice.wrappedValue,
            hasInvalidAmounts: hasInvalidAmounts
        )
        InvoiceActionsRow(
            invoice: invoice,
            hasInvalidAmounts: hasInvalidAmounts,
            requestMarkUnpaid: { isConfirmingMarkUnpaid = true }
        )
    }
}

// MARK: - Issues

private extension InvoiceEditorView {
    /// A field shows its issue after a person has been in it, or after they tried to save. Before
    /// that, a new invoice would open full of complaints.
    func issueMessage(for field: EditorField) -> String? {
        let wasSubmitted = model.editorIssues.contains { $0.field == field }
        guard touchedFields.contains(field) || wasSubmitted else { return nil }
        guard let invoice = model.invoiceDraft?.value else { return nil }

        let transientMessage = model.transientEditorInputIssue(for: field)?.message
        if field == .automaticGenerationInterval, let transientMessage {
            return transientMessage
        }
        let issues = EditorValidator.invoiceIssues(for: invoice, in: model.book)
        if let issue = issues.first(where: { $0.field == field }) {
            return issue.message
        }
        // The amount fields say by themselves that their text is not a number, once the person
        // leaves them. Repeat it only after a try to save.
        return wasSubmitted ? transientMessage : nil
    }

    var hasInvalidInput: Bool {
        !model.transientInputIssues(for: .invoice).isEmpty
    }

    var hasInvalidAmounts: Bool {
        let issues = model.transientInputIssues(for: .invoice)
        if issues.contains(where: { $0.field.isLineItemAmount }) {
            return true
        }
        guard let invoice = model.invoiceDraft?.value else { return false }
        guard invoice.lineItems.allSatisfy(\.amountsAreValid) else { return true }
        return invoice.amountsIssue == .totalsTooLarge
    }

    func dropIntervalDraftIfValid() {
        if model.transientEditorInputIssue(for: .automaticGenerationInterval) == nil {
            intervalDraft = nil
        }
    }

    func resetEditorState() {
        intervalDraft = nil
        touchedFields.removeAll()
        numericInputResetGeneration += 1
        focusedField = nil
    }
}

// MARK: - Actions

private extension InvoiceEditorView {
    func saveInvoice() {
        switch model.submitDraft(.invoice) {
        case .saved:
            resetEditorState()
        case .rejected(let issues):
            touchedFields.formUnion(issues.map(\.field))
            focusedField = issues.first?.field
        case .notSaved:
            break
        }
    }

    /// Goes back to the stored invoice and stays in its editor. A new invoice has nothing to go
    /// back to, so its editor closes.
    func cancelInvoice() {
        let session = model.invoiceDraft
        model.cancelInvoiceDraft()
        model.clearEditorIssues()
        resetEditorState()

        if let session, session.origin == .persisted {
            model.beginEditingInvoice(id: session.baseline.id)
        }
    }

    func managePaymentDetails() {
        model.requestNavigation(to: .section(.settings), preserveCurrentDraft: true)
        if model.settingsDraft == nil {
            model.beginEditingSettings()
        }
        model.activeDraftRoute = .settings
    }

    /// Waits for the next turn of the run loop, because the row does not exist before that.
    func focusLineItem(_ id: UUID, proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            withAnimation {
                proxy.scrollTo(id, anchor: .center)
            }
            model.focusedEditorField = .lineItemTitle(id)
            focusedField = .lineItemTitle(id)
        }
    }

    func deleteLineItem(_ id: UUID) {
        model.invoiceDraft?.value.lineItems.removeAll { $0.id == id }
        // What was typed into its fields must not keep the invoice from being saved.
        touchedFields = touchedFields.filter { $0.lineItemID != id }
        for field in EditorField.lineItemAmounts(id) {
            model.clearTransientEditorInputIssue(for: field)
        }
    }
}

/// Everything in this editor that cannot be undone asks first.
private struct InvoiceEditorAlerts: ViewModifier {
    @Binding var isConfirmingMarkUnpaid: Bool
    @Binding var isConfirmingDelete: Bool
    @Binding var lineItemIDPendingDeletion: UUID?
    var markUnpaid: () -> Void
    var deleteInvoice: () -> Void
    var deleteLineItem: (UUID) -> Void

    func body(content: Content) -> some View {
        content
            .alert("Mark invoice as unpaid?", isPresented: $isConfirmingMarkUnpaid) {
                Button("Mark as Unpaid", role: .destructive, action: markUnpaid)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "This removes recorded payments for this invoice and recalculates its "
                        + "unpaid status."
                )
            }
            .alert("Delete invoice?", isPresented: $isConfirmingDelete) {
                Button("Delete Invoice", role: .destructive, action: deleteInvoice)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This permanently removes the selected invoice from the local store.")
            }
            .alert(
                "Delete line item?",
                isPresented: $lineItemIDPendingDeletion.isPresent()
            ) {
                Button("Delete Line Item", role: .destructive) {
                    if let id = lineItemIDPendingDeletion {
                        deleteLineItem(id)
                    }
                    lineItemIDPendingDeletion = nil
                }
                Button("Cancel", role: .cancel) {
                    lineItemIDPendingDeletion = nil
                }
            } message: {
                Text("This removes the selected line item from the invoice.")
            }
    }
}
