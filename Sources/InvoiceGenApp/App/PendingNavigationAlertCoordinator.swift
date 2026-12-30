/// Tells a pressed button in the alert about unsaved changes from an alert that just went away.
///
/// SwiftUI reports both in the same way, by setting `isPresented` to false, and does so before or
/// after the action of the button runs. So a dismissal is only noted here, and what it means is
/// decided one update later, when both have happened.
struct PendingNavigationAlertCoordinator: Equatable {
    enum DismissalEffect: Equatable {
        case preservePendingNavigation
        case cancelPendingNavigation
    }

    private(set) var isPresented = false
    private(set) var dismissalGeneration = 0
    private var actionDismissalInFlight = false
    private var dismissalAwaitingResolution = false

    mutating func synchronize(hasPendingNavigation: Bool) {
        guard !actionDismissalInFlight else { return }
        guard !dismissalAwaitingResolution else { return }
        isPresented = hasPendingNavigation
    }

    mutating func beginActionDrivenDismissal() {
        actionDismissalInFlight = true
    }

    mutating func presentationChanged(to isPresented: Bool) {
        self.isPresented = isPresented
        guard !isPresented else { return }
        guard !dismissalAwaitingResolution else { return }
        dismissalAwaitingResolution = true
        dismissalGeneration &+= 1
    }

    /// After a button, a navigation that is still pending is a new question about another draft,
    /// so the alert comes back. Without a button, the person backed out.
    mutating func resolveDismissal(hasPendingNavigation: Bool) -> DismissalEffect {
        guard dismissalAwaitingResolution else { return .preservePendingNavigation }
        dismissalAwaitingResolution = false

        if actionDismissalInFlight {
            actionDismissalInFlight = false
            isPresented = hasPendingNavigation
            return .preservePendingNavigation
        }

        isPresented = false
        return hasPendingNavigation ? .cancelPendingNavigation : .preservePendingNavigation
    }
}
