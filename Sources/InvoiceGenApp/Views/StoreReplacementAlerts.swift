import SwiftUI

/// Asks before the whole store is replaced, and says what else would be lost.
struct StoreReplacementConfirmationAlert: ViewModifier {
    @ObservedObject var model: AppModel
    let sceneID: UUID

    func body(content: Content) -> some View {
        content.alert("Replace local data?", isPresented: isPresented) {
            Button(pending?.request.actionTitle ?? "Replace Local Data", role: .destructive) {
                model.confirmStoreReplacement(from: sceneID)
            }
            Button("Cancel", role: .cancel) {
                model.cancelStoreReplacement(from: sceneID)
            }
        } message: {
            Text(warning)
        }
    }

    /// Only the window that asked for the replacement shows the question.
    private var pending: PendingStoreReplacement? {
        guard let pending = model.pendingStoreReplacement else { return nil }
        return pending.sceneID == sceneID ? pending : nil
    }

    private var isPresented: Binding<Bool> {
        Binding(
            get: { pending != nil },
            set: { isPresented in
                if !isPresented {
                    model.cancelStoreReplacement(from: sceneID)
                }
            }
        )
    }

    private var warning: String {
        guard pending != nil else { return "" }
        let base = "This replaces the complete local invoice store."
        let dirtyNames = model.dirtyDraftKinds.map(\.displayName)
        guard !dirtyNames.isEmpty else { return base }
        let names = ListFormatter.localizedString(byJoining: dirtyNames)
        return base + " Unsaved \(names) changes will be discarded."
    }
}

/// Says how the replacement went, in the window that asked for it.
struct StoreReplacementFeedbackAlert: ViewModifier {
    @ObservedObject var model: AppModel
    let sceneID: UUID

    func body(content: Content) -> some View {
        content.alert("Local Data Storage", isPresented: isPresented) {
            Button("OK", role: .cancel) {
                model.dismissStoreReplacementFeedback(from: sceneID)
            }
        } message: {
            Text(feedback?.message ?? "")
        }
    }

    private var feedback: StoreReplacementFeedback? {
        guard let feedback = model.storeReplacementFeedback else { return nil }
        return feedback.sceneID == sceneID ? feedback : nil
    }

    private var isPresented: Binding<Bool> {
        Binding(
            get: { feedback != nil },
            set: { isPresented in
                if !isPresented {
                    model.dismissStoreReplacementFeedback(from: sceneID)
                }
            }
        )
    }
}
