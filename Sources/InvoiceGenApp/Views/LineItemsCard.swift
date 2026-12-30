import InvoiceCore
import SwiftUI

struct LineItemsCard: View {
    @EnvironmentObject private var model: AppModel
    @Binding var invoice: Invoice
    var availableWidth: CGFloat
    var numericInputResetGeneration: Int64
    var focusedField: FocusState<EditorField?>.Binding
    var issueMessage: (EditorField) -> String?
    var touched: (EditorField) -> Void
    var requestDeletion: (UUID) -> Void
    var added: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Line Items")
                    .font(.headline)
                    .foregroundStyle(Color.runeyPrimary)
                Spacer()
                Button(action: addLineItem) {
                    Label("Add Item", systemImage: "plus")
                }
                .buttonStyle(RuneyButtonStyle())
            }

            ForEach($invoice.lineItems) { $item in
                row(item: $item)
                    .id(item.id)
            }

            if invoice.lineItems.isEmpty {
                Text("No line items added yet.")
                    .font(.subheadline)
                    .foregroundStyle(Color.runeyMuted)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            }
        }
        .runeyCard()
    }

    private func row(item: Binding<InvoiceLineItem>) -> some View {
        let id = item.wrappedValue.id
        let title = item.wrappedValue.title

        return VStack(spacing: 8) {
            LineItemEditor(
                item: item,
                isTotalPaused: isTotalPaused(item.wrappedValue),
                availableWidth: availableWidth,
                numericInputResetGeneration: numericInputResetGeneration,
                focusedField: focusedField,
                issueMessage: issueMessage,
                touched: touched,
                numericValidityChanged: { field, isValid in
                    model.updateTransientEditorInputValidity(field: field, isValid: isValid)
                }
            )

            HStack {
                Spacer()
                Button(role: .destructive) {
                    requestDeletion(id)
                } label: {
                    Label("Delete Item", systemImage: "trash")
                }
                .buttonStyle(RuneyButtonStyle(variant: .destructive))
                .accessibilityLabel("Delete line item \(title.isEmpty ? "Untitled" : title)")
            }

            Divider()
                .background(Color.runeyBorder)
        }
    }

    /// A total next to a field that says something else would be the wrong amount.
    private func isTotalPaused(_ item: InvoiceLineItem) -> Bool {
        guard item.amountsAreValid else { return true }
        return EditorField.lineItemAmounts(item.id).contains {
            model.transientEditorInputIssue(for: $0) != nil
        }
    }

    private func addLineItem() {
        let item = InvoiceLineItem(title: "New Item", quantity: 1, unitPriceMinorUnits: 0)
        invoice.lineItems.append(item)
        added(item.id)
    }
}
