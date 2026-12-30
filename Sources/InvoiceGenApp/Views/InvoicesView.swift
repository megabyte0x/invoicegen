import InvoiceCore
import SwiftUI

struct InvoicesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var invoiceIDPendingDeletion: UUID?
    @State private var isPresentingDetail = false
    @State private var requestedPresentation: InvoiceEditorPresentation = .edit

    var body: some View {
        AdaptiveMasterDetailView(
            hasDetail: isPresentingDetail,
            back: { isPresentingDetail = false }
        ) {
            invoiceList
        } detail: {
            if model.invoiceDraft != nil {
                InvoiceEditorView(requestedPresentation: $requestedPresentation)
            } else {
                InvoiceEmptyStateView()
            }
        }
        .navigationTitle("Invoices")
        .modifier(DetailPresentationModifier(
            isPresentingDetail: $isPresentingDetail,
            selectedID: model.selectedInvoiceID,
            draftID: model.invoiceDraft?.value.id,
            activateSelection: activateSelectedInvoiceIfNeeded
        ))
        .onChange(of: model.invoiceDraft?.value.id) { _, id in
            if id != nil {
                requestedPresentation = .edit
            }
        }
        .alert("Delete invoice?", isPresented: $invoiceIDPendingDeletion.isPresent()) {
            Button("Delete Invoice", role: .destructive) {
                if let id = invoiceIDPendingDeletion {
                    model.selectedInvoiceID = id
                    model.deleteSelectedInvoice()
                }
                invoiceIDPendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {
                invoiceIDPendingDeletion = nil
            }
        } message: {
            Text("This permanently removes the selected invoice from the local store.")
        }
    }

    private var invoiceList: some View {
        List(selection: invoiceSelection) {
            ForEach(filteredInvoices) { invoice in
                InvoiceSummaryRow(invoice: invoice, client: model.book.client(for: invoice))
                    .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 10))
                    .tag(invoice.id)
                    .contextMenu {
                        Button("Delete", role: .destructive) {
                            invoiceIDPendingDeletion = invoice.id
                        }
                    }
            }
        }
        .listStyle(.sidebar)
        .overlay {
            if !searchQuery.isEmpty, filteredInvoices.isEmpty {
                noMatchView
            }
        }
        .safeAreaInset(edge: .bottom) {
            NewEntityButton(title: "New Invoice") {
                isPresentingDetail = true
                model.requestNavigation(to: .newInvoice)
            }
        }
    }

    private var noMatchView: some View {
        ContentUnavailableView {
            Label("No matching invoices", systemImage: "magnifyingglass")
        } description: {
            Text("No invoice number, client, or status matches “\(searchQuery)”.")
        } actions: {
            Button("Clear Search") { model.searchText = "" }
        }
    }

    private var searchQuery: String {
        model.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredInvoices: [Invoice] {
        model.book.invoices
            .filter { invoice in
                guard !searchQuery.isEmpty else { return true }
                let clientName = model.book.client(for: invoice)?.name ?? ""
                return invoice.number.localizedCaseInsensitiveContains(searchQuery)
                    || clientName.localizedCaseInsensitiveContains(searchQuery)
                    || invoice.status.rawValue.localizedCaseInsensitiveContains(searchQuery)
            }
            .sorted { $0.issueDate > $1.issueDate }
    }

    private var invoiceSelection: Binding<UUID?> {
        Binding(
            get: { isPresentingDetail ? model.selectedInvoiceID : nil },
            set: { id in
                guard let id else { return }
                isPresentingDetail = true
                guard model.invoiceDraft?.value.id != id else { return }
                model.requestNavigation(to: .invoice(id))
            }
        )
    }

    /// Opens the selected invoice, or the first one, unless that would replace unsaved changes.
    private func activateSelectedInvoiceIfNeeded() {
        if model.invoiceDraft != nil {
            model.activeDraftRoute = .invoice
        }
        guard let id = model.selectedInvoiceID ?? filteredInvoices.first?.id else { return }
        guard model.invoiceDraft?.value.id != id else { return }
        guard model.invoiceDraft?.isDirty != true else { return }
        model.beginEditingInvoice(id: id)
    }
}

struct InvoiceEmptyStateView: View {
    var body: some View {
        EmptyStateView(
            title: "Select an invoice",
            subtitle: "Choose an invoice from the list or create a new one.",
            systemImage: "doc.text.magnifyingglass"
        )
    }
}
