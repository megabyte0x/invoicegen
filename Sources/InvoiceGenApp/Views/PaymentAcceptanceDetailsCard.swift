import InvoiceCore
import SwiftUI

/// The ways to be paid that invoices can select from.
struct PaymentAcceptanceDetailsCard: View {
    @EnvironmentObject private var model: AppModel
    @Binding var details: [PaymentAcceptanceDetail]
    var availableWidth: CGFloat
    var focusedField: FocusState<EditorField?>.Binding
    var issueMessage: (EditorField) -> String?
    var requestDeletion: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    heading

                    Spacer()

                    addButtons(fullWidth: false)
                }

                VStack(alignment: .leading, spacing: 10) {
                    heading

                    addButtons(fullWidth: true)
                }
            }

            if details.isEmpty {
                Text("No payment details saved.")
                    .font(.subheadline)
                    .foregroundStyle(Color.runeyMuted)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            } else {
                VStack(spacing: 12) {
                    ForEach($details) { $detail in
                        PaymentAcceptanceDetailEditor(
                            detail: $detail,
                            issue: issueMessage(.paymentDetailLabel(detail.id)),
                            // Every editor is a box inside of this card, with 12 points of padding
                            // on both sides.
                            availableWidth: max(0, availableWidth - 24),
                            focusedField: focusedField,
                            onDelete: { requestDeletion(detail.id) }
                        )
                    }
                }
            }
        }
        .runeyCard()
    }

    private var heading: some View {
        Text("Payment Acceptance Details")
            .font(.headline)
            .foregroundStyle(Color.runeyPrimary)
    }

    @ViewBuilder
    private func addButtons(fullWidth: Bool) -> some View {
        RuneyLabelButton("Add Bank Details", kind: .bankDetails, fullWidth: fullWidth) {
            model.addPaymentAcceptanceDetail(kind: .bankDetails)
        }
        RuneyLabelButton("Add Cryptocurrency", kind: .cryptocurrency, fullWidth: fullWidth) {
            model.addPaymentAcceptanceDetail(kind: .cryptocurrency)
        }
    }
}

private extension RuneyLabelButton {
    init(
        _ title: String,
        kind: PaymentAcceptanceKind,
        fullWidth: Bool,
        action: @escaping () -> Void
    ) {
        self.init(title, systemImage: kind.systemImage, fullWidth: fullWidth, action: action)
    }
}

struct PaymentAcceptanceDetailEditor: View {
    @Binding var detail: PaymentAcceptanceDetail
    var issue: String?
    var availableWidth: CGFloat
    var focusedField: FocusState<EditorField?>.Binding
    var onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            VStack(alignment: .leading, spacing: 14) {
                AdaptiveFieldRow(availableWidth: availableWidth) {
                    typeField
                    labelField
                }

                detailsField
            }
        }
        .padding(12)
        .background(
            .thinMaterial,
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .runeyBorder(cornerRadius: 8, opacity: 0.7)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: detail.kind.systemImage)
                .font(.body)
                .foregroundStyle(Color.runeyMuted)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(detail.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.runeyPrimary)
                Text(detail.kind.label)
                    .font(.caption)
                    .foregroundStyle(Color.runeyMuted)
            }

            Spacer()

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(RuneyButtonStyle(variant: .destructiveIcon))
            .accessibilityLabel("Delete payment details \(detail.displayName)")
        }
    }

    private var typeField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Type")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.runeyMuted)
            Picker("", selection: $detail.kind) {
                ForEach(PaymentAcceptanceKind.allCases) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .accessibilityLabel("Payment detail type")
            .frame(height: 30)
        }
    }

    private var labelField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Label")
            TextField("", text: $detail.label)
                .accessibilityLabel("Payment detail label")
                .runeyFieldInput()
                .focused(focusedField, equals: .paymentDetailLabel(detail.id))
            if let issue {
                InlineIssueText(message: issue)
            }
        }
    }

    private var detailsField: some View {
        VStack(alignment: .leading, spacing: 8) {
            RuneyFormLabel(title: "Detail Lines")
            RuneyMultilineEditor(
                text: $detail.details,
                minHeight: 72,
                accessibilityLabel: "Payment detail lines"
            )
        }
    }
}
