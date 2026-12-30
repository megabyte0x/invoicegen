import InvoiceCore
import SwiftUI

struct ClientsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isPresentingDetail = false

    var body: some View {
        AdaptiveMasterDetailView(
            hasDetail: isPresentingDetail,
            back: { isPresentingDetail = false }
        ) {
            clientList
        } detail: {
            clientDetail
        }
        .navigationTitle("Clients")
        .modifier(DetailPresentationModifier(
            isPresentingDetail: $isPresentingDetail,
            selectedID: model.selectedClientID,
            draftID: model.clientDraft?.value.id,
            activateSelection: activateSelectedClientIfNeeded
        ))
    }

    private var clientList: some View {
        List(selection: clientSelection) {
            ForEach(filteredClients) { client in
                EntityListRow(
                    title: client.name,
                    subtitle: client.email.isEmpty ? client.company : client.email
                )
                .tag(client.id)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            NewEntityButton(title: "New Client") {
                isPresentingDetail = true
                model.requestNavigation(to: .newClient)
            }
        }
    }

    @ViewBuilder
    private var clientDetail: some View {
        if model.clientDraft != nil {
            ClientEditorView()
        } else {
            VStack(spacing: 16) {
                ClientEmptyStateView()

                if let invoiceNumber = model.contextualReturnInvoiceNumber {
                    ReturnToInvoiceButton(invoiceNumber: invoiceNumber) {
                        model.returnToContextualInvoice()
                    }
                }
            }
        }
    }

    private var filteredClients: [Client] {
        let query = model.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return model.book.clients
            .filter { client in
                guard !query.isEmpty else { return true }
                return client.name.localizedCaseInsensitiveContains(query)
                    || client.company.localizedCaseInsensitiveContains(query)
                    || client.email.localizedCaseInsensitiveContains(query)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var clientSelection: Binding<UUID?> {
        Binding(
            get: { isPresentingDetail ? model.selectedClientID : nil },
            set: { id in
                guard let id else { return }
                isPresentingDetail = true
                guard model.clientDraft?.value.id != id else { return }
                model.requestNavigation(to: .client(id))
            }
        )
    }

    /// Opens the selected client, or the first one, unless that would replace unsaved changes.
    private func activateSelectedClientIfNeeded() {
        if model.clientDraft != nil {
            model.activeDraftRoute = .client
        }
        guard let id = model.selectedClientID ?? filteredClients.first?.id else { return }
        guard model.clientDraft?.value.id != id else { return }
        guard model.clientDraft?.isDirty != true else { return }
        model.beginEditingClient(id: id)
    }
}

struct ClientEmptyStateView: View {
    var body: some View {
        EmptyStateView(
            title: "Select a client",
            subtitle: "Clients anchor projects and invoices.",
            systemImage: "person.2.fill"
        )
    }
}
