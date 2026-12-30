import Foundation
import InvoiceCore

/// Deleting an entity also takes it out of everything that refers to it, in the book and in the
/// open drafts. A draft that still named a deleted client would bring the reference back.
extension AppModel {
    func deleteSelectedInvoice() {
        guard let id = selectedInvoiceID else { return }
        let isSaved = saveDeletion { book in
            book.invoices.removeAll { $0.id == id }
        }
        guard isSaved else { return }

        if invoiceDraft?.value.id == id {
            discardDraft(.invoice)
        }
        selectedInvoiceID = book.invoices.first?.id
        precondition(selectedInvoiceID != id)
    }

    func deleteSelectedClient() {
        guard let id = selectedClientID else { return }
        let isSaved = saveDeletion { book in
            book.clients.removeAll { $0.id == id }
            for index in book.invoices.indices {
                book.invoices[index].unassignClient(id)
            }
            for index in book.projects.indices {
                book.projects[index].unassignClient(id)
            }
        }
        guard isSaved else { return }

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
        let isSaved = saveDeletion { book in
            book.projects.removeAll { $0.id == id }
            for index in book.invoices.indices {
                book.invoices[index].unassignProject(id)
            }
        }
        guard isSaved else { return }

        if projectDraft?.value.id == id {
            discardDraft(.project)
        }
        invoiceDraft?.updateBaselineAndValue { $0.unassignProject(id) }
        selectedProjectID = book.projects.first?.id
        precondition(selectedProjectID != id)
    }

    func deletePaymentAcceptanceDetail(id: UUID) {
        let isSaved = saveDeletion { book in
            book.paymentAcceptanceDetails.removeAll { $0.id == id }
            for index in book.invoices.indices {
                book.invoices[index].acceptedPaymentDetailIDs.removeAll { $0 == id }
            }
        }
        guard isSaved else { return }

        invoiceDraft?.updateBaselineAndValue { invoice in
            invoice.acceptedPaymentDetailIDs.removeAll { $0 == id }
        }
        settingsDraft?.updateBaselineAndValue { settings in
            settings.paymentAcceptanceDetails.removeAll { $0.id == id }
        }
    }

    private func saveDeletion(_ delete: (inout InvoiceBook) -> Void) -> Bool {
        do {
            try saveChange(delete)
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
