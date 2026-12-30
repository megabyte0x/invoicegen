import Foundation
import InvoiceCore

/// Deleting an entity also takes it out of everything that refers to it, in the book and in the
/// open drafts. A draft that still named a deleted client would bring the reference back.
extension AppModel {
    func deleteSelectedInvoice() {
        guard let id = selectedInvoiceID else { return }
        var candidate = book
        candidate.invoices.removeAll { $0.id == id }
        guard persistDeletion(candidate) else { return }

        if invoiceDraft?.value.id == id {
            discardDraft(.invoice)
        }
        selectedInvoiceID = book.invoices.first?.id
        precondition(selectedInvoiceID != id)
    }

    func deleteSelectedClient() {
        guard let id = selectedClientID else { return }
        var candidate = book
        candidate.clients.removeAll { $0.id == id }
        for index in candidate.invoices.indices {
            candidate.invoices[index].unassignClient(id)
        }
        for index in candidate.projects.indices {
            candidate.projects[index].unassignClient(id)
        }
        guard persistDeletion(candidate) else { return }

        if clientDraft?.value.id == id {
            discardDraft(.client)
        }
        invoiceDraft?.updateBaselineAndValue { $0.unassignClient(id) }
        projectDraft?.updateBaselineAndValue { $0.unassignClient(id) }
        selectedClientID = book.clients.first?.id
        precondition(selectedClientID != id)
    }

    func deleteSelectedProject() {
        guard let id = selectedProjectID else { return }
        var candidate = book
        candidate.projects.removeAll { $0.id == id }
        for index in candidate.invoices.indices {
            candidate.invoices[index].unassignProject(id)
        }
        guard persistDeletion(candidate) else { return }

        if projectDraft?.value.id == id {
            discardDraft(.project)
        }
        invoiceDraft?.updateBaselineAndValue { $0.unassignProject(id) }
        selectedProjectID = book.projects.first?.id
        precondition(selectedProjectID != id)
    }

    func deletePaymentAcceptanceDetail(id: UUID) {
        var candidate = book
        candidate.paymentAcceptanceDetails.removeAll { $0.id == id }
        for index in candidate.invoices.indices {
            candidate.invoices[index].acceptedPaymentDetailIDs.removeAll { $0 == id }
        }
        guard persistDeletion(candidate) else { return }

        invoiceDraft?.updateBaselineAndValue { invoice in
            invoice.acceptedPaymentDetailIDs.removeAll { $0 == id }
        }
        settingsDraft?.updateBaselineAndValue { settings in
            settings.paymentAcceptanceDetails.removeAll { $0.id == id }
        }
    }

    private func persistDeletion(_ candidate: InvoiceBook) -> Bool {
        do {
            try applyPersistedCandidate(candidate)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}

private extension Invoice {
    mutating func unassignClient(_ id: UUID) {
        if clientId == id { clientId = nil }
    }

    mutating func unassignProject(_ id: UUID) {
        if projectId == id { projectId = nil }
    }
}

private extension Project {
    mutating func unassignClient(_ id: UUID) {
        if clientId == id { clientId = nil }
    }
}
