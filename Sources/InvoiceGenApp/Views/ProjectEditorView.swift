import InvoiceCore
import SwiftUI

struct ProjectEditorView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isConfirmingDelete = false
    @State private var touchedFields: Set<EditorField> = []
    @State private var numericInputResetGeneration: Int64 = 0
    @State private var commandTargetID = UUID()
    @FocusState private var focusedField: EditorField?

    var body: some View {
        Group {
            if let session = model.projectDraft {
                editor(session: session)
            } else {
                ProjectEmptyStateView()
            }
        }
        .focusedSceneValue(
            \.draftCommandTarget,
            DraftCommandTarget(
                id: commandTargetID,
                kind: .project,
                save: saveProject,
                cancel: cancelProject
            )
        )
        .onChange(of: focusedField) { oldValue, _ in
            if let oldValue {
                touchedFields.insert(oldValue)
            }
        }
        .onChange(of: model.focusedEditorField) { _, field in
            guard let field, field.draftKind == .project else { return }
            focusedField = field
        }
        .alert("Delete project?", isPresented: $isConfirmingDelete) {
            Button("Delete Project", role: .destructive) {
                model.deleteSelectedProject()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This permanently removes the project from the local store and unassigns it from "
                    + "related invoices."
            )
        }
    }

    private func editor(session: DraftSession<Project>) -> some View {
        let project = model.draftBinding(\.projectDraft, fallback: session.value)

        return GeometryReader { geometry in
            let width = geometry.size.width

            ScrollView {
                VStack(spacing: 24) {
                    EditorActionBar(
                        title: "Project editor actions",
                        isDirty: session.isDirty || !hourlyRateInputIsValid,
                        save: saveProject,
                        cancel: cancelProject
                    )
                    detailsCard(
                        project: project,
                        availableWidth: WorkspaceContentMetrics.fieldRowWidth(for: width)
                    )

                    if session.origin == .persisted {
                        DeleteEntityCard(title: "Delete Project") {
                            isConfirmingDelete = true
                        }
                    }
                }
                .padding(WorkspaceContentMetrics.padding(for: width))
                .responsiveEditorFrame(availableWidth: width)
            }
        }
        .navigationTitle(project.wrappedValue.name)
    }

    private func detailsCard(
        project: Binding<Project>,
        availableWidth: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Project Details")
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)

            VStack(alignment: .leading, spacing: 14) {
                AdaptiveFieldRow(availableWidth: availableWidth) {
                    EditorTextField(
                        "Project Name",
                        text: project.name,
                        field: .projectName,
                        focusedField: $focusedField,
                        issue: issueMessage(for: .projectName, project: project.wrappedValue)
                    )
                    clientField(project: project)
                }

                AdaptiveFieldRow(availableWidth: availableWidth) {
                    hourlyRateField(project: project)
                    EditorMultilineField("Project Summary", text: project.summary)
                }
            }
        }
        .runeyCard()
    }

    private func clientField(project: Binding<Project>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Client Assignment")
            Picker("", selection: project.clientId) {
                Text("No Client").tag(UUID?.none)
                ForEach(model.book.clients) { client in
                    Text(client.name).tag(Optional(client.id))
                }
            }
            .accessibilityLabel("Client assignment")
            .frame(height: 30)
        }
    }

    private func hourlyRateField(project: Binding<Project>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Hourly Billing Rate")
            RuneyNumericTextField(
                value: project.hourlyRateMinorUnits,
                format: .money,
                validRange: Limits.moneyMinorUnits,
                outOfRangeMessage: "Hourly rate must be between 0.00 and 1,000,000,000.00.",
                accessibilityLabel: "Hourly billing rate",
                resetID: NumericEditorResetID(
                    entityID: project.wrappedValue.id,
                    generation: numericInputResetGeneration
                ),
                onValidityChanged: { isValid in
                    model.updateTransientEditorInputValidity(
                        field: .projectHourlyRate,
                        isValid: isValid
                    )
                },
                onCommitDraft: { touchedFields.insert(.projectHourlyRate) }
            )
            .focused($focusedField, equals: .projectHourlyRate)

            if let issue = issueMessage(for: .projectHourlyRate, project: project.wrappedValue) {
                InlineIssueText(message: issue)
            }
        }
    }

    private var hourlyRateInputIsValid: Bool {
        model.transientEditorInputIssue(for: .projectHourlyRate) == nil
    }

    private func issueMessage(for field: EditorField, project: Project) -> String? {
        let wasSubmitted = model.editorIssues.contains { $0.field == field }
        guard touchedFields.contains(field) || wasSubmitted else { return nil }

        let issues = EditorValidator.projectIssues(for: project)
        if let issue = issues.first(where: { $0.field == field }) {
            return issue.message
        }
        // The field says by itself that its text is not a number, once the person leaves it.
        return wasSubmitted ? model.transientEditorInputIssue(for: field)?.message : nil
    }

    private func saveProject() {
        switch model.submitDraft(.project) {
        case .saved:
            touchedFields.removeAll()
            numericInputResetGeneration += 1
        case .rejected(let issues):
            touchedFields.formUnion(issues.map(\.field))
            focusedField = issues.first?.field
        case .notSaved:
            break
        }
    }

    /// Goes back to the stored project and stays in its editor.
    private func cancelProject() {
        let session = model.projectDraft
        model.cancelProjectDraft()
        model.clearEditorIssues()
        touchedFields.removeAll()
        numericInputResetGeneration += 1

        if let session, session.origin == .persisted {
            model.beginEditingProject(id: session.baseline.id)
        }
    }
}
