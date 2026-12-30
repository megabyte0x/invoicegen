import InvoiceCore
import SwiftUI

enum SettingsPresentation {
    /// A section of the main window.
    case workspace
    /// The settings window of the app.
    case dedicated
}

/// The business, the ways to be paid, and the store. Both windows show the same draft.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    let sceneID: UUID
    let presentation: SettingsPresentation
    @State private var paymentDetailIDPendingDeletion: UUID?
    @State private var paymentTermsDraft: String?
    @State private var inputResetGeneration: Int64 = 0
    @State private var touchedFields: Set<EditorField> = []
    @State private var commandTargetID = UUID()
    @FocusState private var focusedField: EditorField?

    var body: some View {
        content
            .focusedSceneValue(
                \.draftCommandTarget,
                DraftCommandTarget(
                    id: commandTargetID,
                    kind: .settings,
                    save: saveSettings,
                    cancel: cancelSettings
                )
            )
            .onAppear(perform: activateSettingsDraft)
            .onDisappear {
                model.cancelStoreReplacement(from: sceneID)
            }
            .onChange(of: model.storeReplacementGeneration) { _, _ in
                activateSettingsDraftAfterBookReplacement()
            }
            .onChange(of: focusedField) { oldValue, _ in
                if let oldValue {
                    touchedFields.insert(oldValue)
                }
            }
            .onChange(of: model.focusedEditorField) { _, field in
                guard let field, field.draftKind == .settings else { return }
                focusedField = field
            }
            .modifier(StoreReplacementConfirmationAlert(model: model, sceneID: sceneID))
            .alert(
                "Delete payment details?",
                isPresented: $paymentDetailIDPendingDeletion.isPresent()
            ) {
                Button("Delete Payment Details", role: .destructive) {
                    if let id = paymentDetailIDPendingDeletion {
                        model.deletePaymentAcceptanceDetail(id: id)
                    }
                    paymentDetailIDPendingDeletion = nil
                }
                Button("Cancel", role: .cancel) {
                    paymentDetailIDPendingDeletion = nil
                }
            } message: {
                Text(
                    "This removes the payment details from Settings and detaches them from every "
                        + "invoice that used them."
                )
            }
    }

    @ViewBuilder
    private var content: some View {
        if let session = model.settingsDraft {
            editor(session: session)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func editor(session: DraftSession<WorkspaceSettingsDraft>) -> some View {
        let settings = model.draftBinding(\.settingsDraft, fallback: session.value)

        return GeometryReader { geometry in
            let width = geometry.size.width
            let fieldRowWidth = WorkspaceContentMetrics.fieldRowWidth(for: width)

            ScrollView {
                VStack(spacing: 24) {
                    header(isDirty: session.isDirty || paymentTermsDraft != nil)
                    BusinessProfileCard(
                        profile: settings.businessProfile,
                        paymentTermsDraft: $paymentTermsDraft,
                        availableWidth: fieldRowWidth,
                        inputResetGeneration: inputResetGeneration,
                        focusedField: $focusedField,
                        issueMessage: issueMessage
                    )
                    PaymentAcceptanceDetailsCard(
                        details: settings.paymentAcceptanceDetails,
                        availableWidth: fieldRowWidth,
                        focusedField: $focusedField,
                        issueMessage: issueMessage,
                        requestDeletion: { paymentDetailIDPendingDeletion = $0 }
                    )
                    LocalStorageCard(sceneID: sceneID)
                }
                .padding(WorkspaceContentMetrics.padding(for: width))
                .responsiveEditorFrame(availableWidth: width)
            }
        }
    }

    private func header(isDirty: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let invoiceNumber = returnInvoiceNumber {
                ReturnToInvoiceButton(
                    invoiceNumber: invoiceNumber,
                    isDisabled: isDirty,
                    disabledHelp:
                        "Save or Cancel business and payment changes before returning.",
                    action: returnToInvoice
                )
            }

            EditorActionBar(
                title: "Business and payment editor actions",
                isDirty: isDirty,
                save: saveSettings,
                cancel: cancelSettings
            )
        }
    }

    /// The settings window stands next to the invoice, so it has nowhere to return to.
    private var returnInvoiceNumber: String? {
        presentation == .workspace ? model.contextualReturnInvoiceNumber : nil
    }

    private func issueMessage(for field: EditorField) -> String? {
        let wasSubmitted = model.editorIssues.contains { $0.field == field }
        guard touchedFields.contains(field) || wasSubmitted else { return nil }
        guard let settings = model.settingsDraft?.value else { return nil }
        return EditorValidator.settingsIssues(for: settings).first { $0.field == field }?.message
    }
}

// MARK: - Actions

private extension SettingsView {
    func activateSettingsDraft() {
        if model.settingsDraft == nil {
            model.beginEditingSettings()
        }
    }

    func activateSettingsDraftAfterBookReplacement() {
        paymentDetailIDPendingDeletion = nil
        resetPaymentTermsInput()
        touchedFields.removeAll()
        focusedField = nil
        activateSettingsDraft()
    }

    func saveSettings() {
        switch model.submitDraft(.settings) {
        case .saved:
            resetPaymentTermsInput()
        case .rejected(let issues):
            touchedFields.formUnion(issues.map(\.field))
            focusedField = issues.first?.field
        case .notSaved:
            break
        }
    }

    func cancelSettings() {
        let cameFromInvoice = returnInvoiceNumber != nil
        model.cancelSettingsDraft()
        model.clearEditorIssues()
        resetPaymentTermsInput()
        touchedFields.removeAll()

        if cameFromInvoice {
            returnToInvoice()
        } else {
            model.beginEditingSettings()
        }
    }

    func returnToInvoice() {
        guard model.settingsDraft?.isDirty != true else { return }
        model.cancelSettingsDraft()
        resetPaymentTermsInput()
        model.returnToContextualInvoice()
    }

    func resetPaymentTermsInput() {
        inputResetGeneration += 1
        paymentTermsDraft = nil
        model.clearTransientEditorInputIssue(for: .paymentTermsDays)
    }
}
