import InvoiceCore
import SwiftUI

/// Number, status, client, project, dates and currency.
struct InvoiceDetailsCard: View {
    @EnvironmentObject private var model: AppModel
    @Binding var invoice: Invoice
    var availableWidth: CGFloat
    /// Going to another editor while a field holds half a number would leave it behind.
    var hasInvalidInput: Bool
    var focusedField: FocusState<EditorField?>.Binding
    var issueMessage: (EditorField) -> String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Invoice Details")
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)

            VStack(alignment: .leading, spacing: 14) {
                AdaptiveFieldRow(availableWidth: availableWidth) {
                    numberField
                    statusField
                }

                AdaptiveFieldRow(availableWidth: availableWidth) {
                    clientField
                    projectField
                }

                AdaptiveFieldRow(availableWidth: availableWidth) {
                    issueDateField
                    dueDateField
                }

                AdaptiveFieldRow(availableWidth: availableWidth) {
                    currencyField
                    Color.clear.frame(height: 1)
                }
            }
        }
        .runeyCard()
    }

    private var numberField: some View {
        EditorTextField(
            "Invoice Number",
            text: $invoice.number,
            field: .invoiceNumber,
            focusedField: focusedField,
            issue: issueMessage(.invoiceNumber)
        )
    }

    private var statusField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Status")
            Picker("", selection: $invoice.status) {
                ForEach(InvoiceStatus.allCases) { status in
                    Text(status.label).tag(status)
                }
            }
            .accessibilityLabel("Status")
            .frame(height: 30)
        }
    }

    private var clientField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Client")
            Picker("", selection: $invoice.clientId) {
                Text("Unassigned").tag(UUID?.none)
                ForEach(model.book.clients) { client in
                    Text(client.name).tag(Optional(client.id))
                }
            }
            .accessibilityLabel("Client")
            .frame(height: 30)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    editSelectedClientButton
                    manageClientsButton
                }

                VStack(alignment: .leading, spacing: 8) {
                    editSelectedClientButton
                    manageClientsButton
                }
            }
        }
    }

    private var editSelectedClientButton: some View {
        Button("Edit Selected Client") {
            guard let id = invoice.clientId else { return }
            model.requestNavigation(to: .client(id), preserveCurrentDraft: true)
            model.beginEditingClient(id: id)
        }
        .buttonStyle(RuneyButtonStyle())
        .disabled(invoice.clientId == nil || hasInvalidInput)
    }

    private var manageClientsButton: some View {
        Button("Manage Clients") {
            model.requestNavigation(to: .section(.clients), preserveCurrentDraft: true)
        }
        .buttonStyle(RuneyButtonStyle())
        .disabled(hasInvalidInput)
    }

    private var projectField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Project")
            Picker("", selection: $invoice.projectId) {
                Text("None").tag(UUID?.none)
                ForEach(model.book.projects) { project in
                    Text(project.name).tag(Optional(project.id))
                }
            }
            .accessibilityLabel("Project")
            .frame(height: 30)
        }
    }

    private var issueDateField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Issue Date")
            DatePicker("", selection: $invoice.issueDate, displayedComponents: .date)
                .accessibilityLabel("Issue Date")
                .labelsHidden()
                .frame(height: 30)
        }
    }

    private var dueDateField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Due Date")
            DatePicker("", selection: $invoice.dueDate, displayedComponents: .date)
                .accessibilityLabel("Due Date")
                .labelsHidden()
                .frame(height: 30)
            if let issue = issueMessage(.invoiceDueDate) {
                InlineIssueText(message: issue)
            }
        }
    }

    private var currencyField: some View {
        EditorTextField(
            "Currency Code",
            text: $invoice.currencyCode,
            field: .invoiceCurrency,
            focusedField: focusedField,
            issue: issueMessage(.invoiceCurrency)
        )
    }
}
