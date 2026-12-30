import Foundation

/// Text in a number field that is not a number yet, such as "12.". The draft keeps its last valid
/// value, and the field is listed here so that nothing is saved while the two differ.
extension AppModel {
    func updateTransientEditorInputValidity(field: EditorField, isValid: Bool) {
        guard let message = field.inputInvalidMessage else {
            preconditionFailure("only a field that turns text into a value can be invalid")
        }
        transientEditorInputIssues[field] = isValid ? nil : message
    }

    func transientEditorInputIssue(for field: EditorField) -> EditorIssue? {
        guard let message = transientEditorInputIssues[field] else { return nil }
        return EditorIssue(field: field, message: message)
    }

    /// In reading order, because the first one gets the focus.
    func transientInputIssues(for kind: DraftKind) -> [EditorIssue] {
        let fields: [EditorField]
        switch kind {
        case .invoice:
            let items = invoiceDraft?.value.lineItems ?? []
            fields = items.flatMap { EditorField.lineItemAmounts($0.id) }
                + [.automaticGenerationInterval]
        case .client:
            fields = []
        case .project:
            fields = [.projectHourlyRate]
        case .settings:
            fields = [.paymentTermsDays]
        }
        precondition(fields.allSatisfy { $0.draftKind == kind })
        return fields.compactMap { transientEditorInputIssue(for: $0) }
    }

    func clearTransientEditorInputIssue(for field: EditorField) {
        transientEditorInputIssues.removeValue(forKey: field)
    }

    func clearTransientEditorInputIssues(for kind: DraftKind) {
        transientEditorInputIssues = transientEditorInputIssues.filter {
            $0.key.draftKind != kind
        }
    }
}
