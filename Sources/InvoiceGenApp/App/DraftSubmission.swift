import Foundation

/// How saving a draft from an editor ended.
enum DraftSubmission: Equatable {
    case saved
    /// The draft has issues. The model presents them, and the editor marks their fields.
    case rejected([EditorIssue])
    /// The store could not be written, which the model reports in an alert, or there was nothing
    /// to save.
    case notSaved
}

extension AppModel {
    /// Commits a draft and reports what went wrong, in the one way that every editor shares.
    func submitDraft(_ kind: DraftKind) -> DraftSubmission {
        guard draftExists(for: kind) else { return .notSaved }
        do {
            try commitDraft(kind)
            clearEditorIssues()
            return .saved
        } catch let error as EditorCommitError {
            presentEditorIssues(error.issues)
            return .rejected(error.issues)
        } catch {
            errorMessage = error.localizedDescription
            return .notSaved
        }
    }
}
