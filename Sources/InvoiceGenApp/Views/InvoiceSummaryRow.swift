import InvoiceCore
import SwiftUI

struct InvoiceSummaryRow: View {
    var invoice: Invoice
    var client: Client?

    var body: some View {
        let content = InvoiceSummaryRowContent(
            invoice: invoice,
            clientName: client?.name ?? "Unassigned client"
        )

        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(content.invoiceNumber)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.runeyPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .layoutPriority(1)

                Spacer(minLength: 8)

                Text(content.amountText)
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                    .foregroundStyle(Color.runeyPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            HStack(alignment: .center, spacing: 6) {
                Text(content.clientName)
                    .font(.caption)
                    .foregroundStyle(Color.runeyMuted)
                    .lineLimit(1)
                    .layoutPriority(1)

                StatusBadge(status: invoice.status)
                    .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 8)

                Text(content.dueDateText)
                    .font(.caption2)
                    .foregroundStyle(Color.runeyMuted)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .frame(maxWidth: .infinity, minHeight: content.heightMin, alignment: .center)
        .contentShape(Rectangle())
    }
}

struct InvoiceSummaryRowContent {
    let invoiceNumber: String
    let statusLabel: String
    let amountText: String
    let clientName: String
    let dueDateText: String
    let heightMin: CGFloat = 58

    init(invoice: Invoice, clientName: String) {
        self.invoiceNumber = invoice.number
        self.statusLabel = invoice.status.label
        self.amountText = invoice.calculatedBalanceDueMinorUnits.map {
            Money.formatAmount(minorUnits: $0)
        } ?? "Amount unavailable"
        self.clientName = clientName
        self.dueDateText = DateFormatting.short.string(from: invoice.dueDate)
    }
}

struct StatusBadge: View {
    var status: InvoiceStatus

    var body: some View {
        Text(status.label)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.12), in: Capsule())
            .foregroundStyle(color)
    }

    private var color: Color {
        switch status {
        case .draft: return Color.runeyMuted
        case .sent: return Color.runeyInfo
        case .paid: return Color.runeySuccess
        case .overdue: return Color.runeyDestructive
        case .void: return Color.runeyOrange
        }
    }
}
