import AppKit
import InvoiceCore
import SwiftUI

struct InvoiceSummaryCard: View {
    var invoice: Invoice
    var hasInvalidAmounts: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Summary")
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)

            if hasInvalidAmounts {
                Label(
                    "Fix invalid line-item values to calculate totals.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.runeyDestructive)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            } else {
                VStack(spacing: 10) {
                    row(title: "Subtotal", minorUnits: invoice.subtotalMinorUnits)
                    row(title: "Estimated Tax", minorUnits: invoice.taxMinorUnits)
                    row(title: "Amount Paid", minorUnits: invoice.paidMinorUnits)

                    Divider()
                        .background(Color.runeyBorder)
                        .padding(.vertical, 4)

                    balanceDueRow
                }
            }
        }
        .runeyCard()
    }

    private var balanceDueRow: some View {
        HStack {
            Text("Balance Due")
                .font(.body.weight(.bold))
                .foregroundStyle(Color.runeyPrimary)
            Spacer()
            Text(text(minorUnits: invoice.balanceDueMinorUnits))
                .font(.title3.weight(.bold))
                .foregroundStyle(
                    invoice.balanceDueMinorUnits > 0 ? Color.runeyPrimary : Color.runeySuccess
                )
        }
    }

    private func row(title: String, minorUnits: Int64) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Color.runeyMuted)
            Spacer()
            Text(text(minorUnits: minorUnits))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.runeyPrimary)
        }
    }

    private func text(minorUnits: Int64) -> String {
        Money.format(minorUnits: minorUnits, currencyCode: invoice.currencyCode)
    }
}

/// What a person does with a finished invoice. All of it needs amounts that can be calculated.
struct InvoiceActionsRow: View {
    @EnvironmentObject private var model: AppModel
    @Binding var invoice: Invoice
    var hasInvalidAmounts: Bool
    var requestMarkUnpaid: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button {
                invoice.status = .sent
            } label: {
                label("Mark as Sent", systemImage: "paperplane.fill")
            }
            .buttonStyle(RuneyButtonStyle())
            .disabled(hasInvalidAmounts)
            .opacity(hasInvalidAmounts ? 0.5 : 1)

            if invoice.status == .paid {
                markUnpaidButton
            } else {
                markPaidButton
            }

            Button(action: copyText) {
                label("Copy Raw Text", systemImage: "doc.on.doc.fill")
            }
            .buttonStyle(RuneyButtonStyle())
            .disabled(hasInvalidAmounts)
        }
    }

    private var markUnpaidButton: some View {
        Button(action: requestMarkUnpaid) {
            label("Mark as Unpaid", systemImage: "arrow.uturn.backward.circle.fill")
        }
        .buttonStyle(RuneyButtonStyle())
        .disabled(hasInvalidAmounts)
        .opacity(hasInvalidAmounts ? 0.5 : 1)
    }

    private var markPaidButton: some View {
        let isDisabled = hasInvalidAmounts || invoice.balanceDueMinorUnits == 0

        return Button(action: markPaid) {
            label("Mark as Paid", systemImage: "checkmark.circle.fill")
        }
        .buttonStyle(RuneyButtonStyle(variant: .success))
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.5 : 1)
    }

    private func label(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .frame(maxWidth: .infinity)
    }

    /// Records one payment for all that is still open. A second click can arrive before the button
    /// is gone, and a payment of nothing would keep the invoice from being saved.
    private func markPaid() {
        guard invoice.balanceDueMinorUnits > 0 else { return }
        var invoicePaid = invoice
        invoicePaid.payments.append(Payment(amountMinorUnits: invoice.balanceDueMinorUnits))
        invoicePaid.refreshStatus()
        invoice = invoicePaid
    }

    private func copyText() {
        let text = InvoiceTextRenderer.render(invoice: invoice, book: model.book)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
