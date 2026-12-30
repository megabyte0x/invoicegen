import InvoiceCore
import SwiftUI

/// Which of the saved ways to pay stand on the invoice.
struct InvoicePaymentAcceptanceCard: View {
    @EnvironmentObject private var model: AppModel
    @Binding var invoice: Invoice
    var isManagingDisabled: Bool
    var manage: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Payment Acceptance")
                    .font(.headline)
                    .foregroundStyle(Color.runeyPrimary)
                Spacer()
                if !model.book.paymentAcceptanceDetails.isEmpty {
                    Button("Manage Payment Details", action: manage)
                        .buttonStyle(RuneyButtonStyle())
                        .disabled(isManagingDisabled)
                }
            }

            if model.book.paymentAcceptanceDetails.isEmpty {
                emptyState
            } else {
                VStack(spacing: 10) {
                    ForEach(model.book.paymentAcceptanceDetails) { detail in
                        toggle(detail)
                    }
                }
            }
        }
        .runeyCard()
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text("No payment acceptance details available.")
                .font(.subheadline)
                .foregroundStyle(Color.runeyMuted)
            Button("Add Payment Details", action: manage)
                .buttonStyle(RuneyButtonStyle())
                .disabled(isManagingDisabled)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 12)
    }

    private func toggle(_ detail: PaymentAcceptanceDetail) -> some View {
        Toggle(isOn: isSelectedBinding(for: detail.id)) {
            PaymentAcceptanceSelectionLabel(detail: detail)
        }
        .toggleStyle(.checkbox)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            .thinMaterial,
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .runeyBorder(cornerRadius: 8, opacity: 0.7)
    }

    private func isSelectedBinding(for detailID: UUID) -> Binding<Bool> {
        Binding(
            get: { invoice.acceptedPaymentDetailIDs.contains(detailID) },
            set: { isSelected in
                // Remove first, so that a detail is never on the invoice twice.
                invoice.acceptedPaymentDetailIDs.removeAll { $0 == detailID }
                if isSelected {
                    invoice.acceptedPaymentDetailIDs.append(detailID)
                }
            }
        )
    }
}

private struct PaymentAcceptanceSelectionLabel: View {
    var detail: PaymentAcceptanceDetail

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: detail.kind.systemImage)
                .font(.body)
                .foregroundStyle(Color.runeyMuted)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(detail.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.runeyPrimary)
                Text(detail.kind.label)
                    .font(.caption)
                    .foregroundStyle(Color.runeyMuted)
                if !detail.details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(detail.details)
                        .font(.caption)
                        .foregroundStyle(Color.runeyMuted)
                        .lineLimit(2)
                }
            }

            Spacer()
        }
    }
}

extension PaymentAcceptanceKind {
    var systemImage: String {
        switch self {
        case .bankDetails: return "building.columns"
        case .cryptocurrency: return "bitcoinsign.circle"
        }
    }
}

extension PaymentAcceptanceDetail {
    /// What to call a detail that has no label yet.
    var displayName: String {
        label.isEmpty ? kind.label : label
    }
}
