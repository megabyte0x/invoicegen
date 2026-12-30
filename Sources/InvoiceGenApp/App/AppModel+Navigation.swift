import AppKit
import Foundation

/// Leaving an editor with unsaved changes asks first. The intent waits until the person has saved
/// or discarded every dirty draft, or decides to stay.
extension AppModel {
    /// With `preserveCurrentDraft` nothing is lost and nothing is asked: the invoice stays open
    /// while the person looks something up elsewhere, and a button leads back to it.
    func requestNavigation(to intent: NavigationIntent, preserveCurrentDraft: Bool = false) {
        if preserveCurrentDraft {
            if invoiceDraft != nil {
                contextualReturnSection = .invoices
            }
            cancelPendingNavigation()
            continueNavigation(to: intent)
            return
        }

        guard let dirtyDraftKind = activeDirtyDraftKind else {
            continueNavigation(to: intent)
            return
        }

        pendingNavigation = intent
        dirtyDraftRequiringDecision = dirtyDraftKind
    }

    func discardDirtyDraftsAndContinue() {
        guard let intent = pendingNavigation else { return }
        guard let discardedKind = dirtyDraftRequiringDecision else { return }

        cancelDraft(discardedKind)
        clearTransientEditorInputIssues(for: discardedKind)
        dirtyDraftRequiringDecision = activeDirtyDraftKind
        guard dirtyDraftRequiringDecision == nil else {
            // Another draft has changes as well, and it gets its own question.
            precondition(dirtyDraftRequiringDecision != discardedKind)
            return
        }

        pendingNavigation = nil
        contextualReturnSection = nil
        continueNavigation(to: intent)
    }

    func cancelPendingNavigation() {
        pendingNavigation = nil
        dirtyDraftRequiringDecision = nil
    }

    private var activeDirtyDraftKind: DraftKind? {
        if let activeDraftKind, isDraftDirty(activeDraftKind) {
            return activeDraftKind
        }
        return dirtyDraftKinds.first
    }

    /// The draft that the person is most likely looking at, so that the question is about that
    /// one: the one that was opened last, else the one of this section, else any.
    private var activeDraftKind: DraftKind? {
        if let activeDraftRoute, draftExists(for: activeDraftRoute) {
            return activeDraftRoute
        }
        if let kind = selectedSection.draftKind, draftExists(for: kind) {
            return kind
        }
        return [DraftKind.settings, .invoice, .client, .project].first { draftExists(for: $0) }
    }

    private func continueNavigation(to intent: NavigationIntent) {
        switch intent {
        case let .section(section):
            selectedSection = section
        case let .invoice(id):
            selectedSection = .invoices
            selectedInvoiceID = id
        case let .client(id):
            selectedSection = .clients
            selectedClientID = id
        case let .project(id):
            selectedSection = .projects
            selectedProjectID = id
        case .newInvoice:
            beginNewInvoice()
        case .newClient:
            beginNewClient()
        case .newProject:
            beginNewProject()
        case .closeWindow:
            NSApp.keyWindow?.performClose(nil)
        }
    }
}

private extension AppSection {
    var draftKind: DraftKind? {
        switch self {
        case .invoices: return .invoice
        case .clients: return .client
        case .projects: return .project
        case .dashboard, .settings: return nil
        }
    }
}

// MARK: - Back to the invoice

extension AppModel {
    /// What to call the invoice that the person came from, or `nil` when they came from nowhere.
    var contextualReturnInvoiceNumber: String? {
        guard contextualReturnSection == .invoices else { return nil }
        guard let number = invoiceDraft?.value.number else { return nil }
        return number.isEmpty ? "Invoice" : number
    }

    func returnToContextualInvoice() {
        contextualReturnSection = nil
        activeDraftRoute = .invoice
        selectedSection = .invoices
    }
}
