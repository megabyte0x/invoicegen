import AppKit
import SwiftUI

/// Asks about unsaved changes before a window closes. SwiftUI has no hook for that, so this puts
/// itself in front of the delegate that SwiftUI gave the window and passes on everything else.
struct WindowCloseGuard: NSViewRepresentable {
    @ObservedObject var model: AppModel

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeNSView(context: Context) -> GuardView {
        let view = GuardView()
        view.coordinator = context.coordinator
        return view
    }

    func updateNSView(_ view: GuardView, context: Context) {
        context.coordinator.model = model
        context.coordinator.install(on: view.window)
    }

    static func dismantleNSView(_ view: GuardView, coordinator: Coordinator) {
        view.coordinator = nil
        coordinator.uninstall()
    }

    final class Coordinator: NSObject, NSWindowDelegate {
        weak var model: AppModel?
        private weak var window: NSWindow?
        private var previousDelegate: NSWindowDelegate?

        init(model: AppModel) {
            self.model = model
        }

        @MainActor
        func install(on window: NSWindow?) {
            guard let window else {
                uninstall()
                return
            }
            if self.window !== window {
                uninstall()
                self.window = window
            }
            // SwiftUI may put its own delegate back at any time.
            if window.delegate !== self {
                previousDelegate = window.delegate
                window.delegate = self
            }
            precondition(previousDelegate !== self, "passing on to itself would never end")
        }

        @MainActor
        func uninstall() {
            if let window, window.delegate === self {
                window.delegate = previousDelegate
            }
            window = nil
            previousDelegate = nil
        }

        func windowShouldClose(_ sender: NSWindow) -> Bool {
            guard let model, model.hasDirtyDraft else {
                return previousDelegate?.windowShouldClose?(sender) ?? true
            }

            model.requestNavigation(to: .closeWindow)
            return false
        }

        override func responds(to selector: Selector!) -> Bool {
            super.responds(to: selector) || previousDelegate?.responds(to: selector) == true
        }

        override func forwardingTarget(for selector: Selector!) -> Any? {
            if previousDelegate?.responds(to: selector) == true {
                return previousDelegate
            }
            return super.forwardingTarget(for: selector)
        }
    }

    final class GuardView: NSView {
        weak var coordinator: Coordinator?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            coordinator?.install(on: window)
        }
    }
}
