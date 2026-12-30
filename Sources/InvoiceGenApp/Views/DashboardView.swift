import InvoiceCore
import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var model: AppModel

    private static let recentInvoicesCountMax = 8

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                metrics
                recentInvoices
                    .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: 1120, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Dashboard")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(model.book.businessProfile.name)
                    .font(.title.weight(.bold))
                    .foregroundStyle(Color.runeyPrimary)
                Text("Local-first invoicing, clients, and payments recorded on this machine.")
                    .font(.subheadline)
                    .foregroundStyle(Color.runeyMuted)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 8) {
                LocalBadge()
                HStack(spacing: 8) {
                    HeaderStat(value: "\(model.book.invoices.count)", title: "Invoices")
                    HeaderStat(value: "\(model.book.clients.count)", title: "Clients")
                }
            }
        }
        .padding(20)
        .background(TahoeHeaderBackground())
    }

    private var metrics: some View {
        let columns = [GridItem(.adaptive(minimum: 180, maximum: 260), spacing: 14)]

        return LazyVGrid(columns: columns, spacing: 14) {
            MetricTile(
                title: "Outstanding",
                value: money(outstandingMinorUnits),
                systemImage: "clock.badge.exclamationmark",
                iconColor: Color.runeyWarning,
                destination: .invoices
            )
            MetricTile(
                title: "Paid to Date",
                value: money(paidMinorUnits),
                systemImage: "checkmark.circle.fill",
                iconColor: Color.runeySuccess,
                destination: .invoices
            )
            MetricTile(
                title: "Total Clients",
                value: "\(model.book.clients.count)",
                systemImage: "person.2.fill",
                iconColor: Color.runeyInfo,
                destination: .clients
            )
            MetricTile(
                title: "Overdue Invoices",
                value: "\(model.book.invoices.filter { $0.status == .overdue }.count)",
                systemImage: "exclamationmark.triangle.fill",
                iconColor: Color.runeyDestructive,
                destination: .invoices
            )
        }
    }

    private var recentInvoices: some View {
        let invoices = model.book.invoices
            .sorted { $0.issueDate > $1.issueDate }
            .prefix(Self.recentInvoicesCountMax)

        return VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Recent Invoices", actionTitle: "New Invoice") {
                model.requestNavigation(to: .newInvoice)
            }

            VStack(spacing: 0) {
                ForEach(invoices) { invoice in
                    recentInvoiceButton(invoice)

                    if invoice.id != invoices.last?.id {
                        Divider()
                            .background(Color.runeyBorder)
                    }
                }

                if invoices.isEmpty {
                    EmptyStateView(
                        title: "No invoices yet",
                        subtitle: "Create your first local invoice or seed sample data from "
                            + "Settings.",
                        systemImage: "doc.text"
                    )
                }
            }
            .background(.thinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .runeyBorder(cornerRadius: 8, opacity: 0.75)
        }
    }

    private func recentInvoiceButton(_ invoice: Invoice) -> some View {
        Button {
            model.selectedSection = .invoices
            model.selectedInvoiceID = invoice.id
        } label: {
            InvoiceSummaryRow(invoice: invoice, client: model.book.client(for: invoice))
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// One invoice that cannot be calculated makes the sum unknown, and the tile says so.
    private var outstandingMinorUnits: Int64? {
        MinorUnitArithmetic.sum(model.book.invoices.map(\.calculatedBalanceDueMinorUnits))
    }

    private var paidMinorUnits: Int64? {
        MinorUnitArithmetic.sum(model.book.invoices.map(\.calculatedPaidMinorUnits))
    }

    private func money(_ minorUnits: Int64?) -> String {
        guard let minorUnits else { return "Amount unavailable" }
        return Money.format(
            minorUnits: minorUnits,
            currencyCode: model.book.businessProfile.currencyCode
        )
    }
}

private struct HeaderStat: View {
    var value: String
    var title: String

    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(value)
                .font(.headline.weight(.semibold))
                .foregroundStyle(Color.runeyPrimary)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(Color.runeyMuted)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            .thinMaterial,
            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
        )
        .runeyBorder(cornerRadius: 7, opacity: 0.55)
    }
}

/// One number that leads to the section it is about.
private struct MetricTile: View {
    @EnvironmentObject private var model: AppModel
    var title: String
    var value: String
    var systemImage: String
    var iconColor: Color
    var destination: AppSection
    @State private var isHovered = false

    var body: some View {
        Button {
            model.requestNavigation(to: .section(destination))
        } label: {
            metricContent
                .runeyCard(padding: 16, isHovered: isHovered)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(value)")
        .accessibilityHint("Opens \(destination.title)")
        .onHover { isHovered = $0 }
    }

    private var metricContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.runeyMuted)
                Spacer()
                Image(systemName: systemImage)
                    .font(.body)
                    .foregroundStyle(iconColor)
                    .frame(width: 28, height: 28)
                    .background(
                        iconColor.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
            }

            Text(value)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.runeyPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

private struct SectionHeader: View {
    var title: String
    var actionTitle: String
    var action: () -> Void

    var body: some View {
        HStack {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(Color.runeyPrimary)
            Spacer()
            Button(action: action) {
                Label(actionTitle, systemImage: "plus")
            }
            .buttonStyle(RuneyButtonStyle())
        }
    }
}
