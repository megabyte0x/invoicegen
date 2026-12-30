import Foundation
import SwiftUI

/// What Save and Cancel in the menu bar act on: the editor in the window that has the focus.
struct DraftCommandTarget: Equatable {
    let id: UUID
    let kind: DraftKind
    let save: () -> Void
    let cancel: () -> Void

    /// Closures cannot be compared. An editor keeps its identifier for as long as it is open.
    static func == (left: DraftCommandTarget, right: DraftCommandTarget) -> Bool {
        left.id == right.id && left.kind == right.kind
    }
}

private struct DraftCommandTargetKey: FocusedValueKey {
    typealias Value = DraftCommandTarget
}

extension FocusedValues {
    var draftCommandTarget: DraftCommandTarget? {
        get { self[DraftCommandTargetKey.self] }
        set { self[DraftCommandTargetKey.self] = newValue }
    }
}

struct DraftCommands: Commands {
    @ObservedObject var model: AppModel
    @FocusedValue(\.draftCommandTarget) private var target

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Save") { target?.save() }
                .keyboardShortcut("s", modifiers: [.command])
                .disabled(target.map { model.isDraftDirty($0.kind) } != true)

            Button("Cancel Changes") {
                if let target {
                    model.requestDraftCancellation(target)
                }
            }
            .keyboardShortcut(.cancelAction)
            .disabled(target == nil)
        }
    }
}

/// Asks before the Cancel command drops changes, in the window whose editor it is about.
struct FocusedDraftCancellationAlert: ViewModifier {
    @ObservedObject var model: AppModel
    @FocusedValue(\.draftCommandTarget) private var focusedTarget

    func body(content: Content) -> some View {
        content.alert("Discard unsaved changes?", isPresented: isPresented) {
            Button("Discard Changes", role: .destructive) {
                guard let target = pendingTarget else { return }
                target.cancel()
                model.draftCommandTargetPendingCancellation = nil
            }
            Button("Keep Editing", role: .cancel) {}
        } message: {
            Text("Your changes have not been saved.")
        }
    }

    private var pendingTarget: DraftCommandTarget? {
        guard let focusedTarget else { return nil }
        guard model.draftCommandTargetPendingCancellation == focusedTarget else { return nil }
        return focusedTarget
    }

    private var isPresented: Binding<Bool> {
        Binding(
            get: { pendingTarget != nil },
            set: { isPresented in
                guard !isPresented, pendingTarget != nil else { return }
                model.draftCommandTargetPendingCancellation = nil
            }
        )
    }
}
