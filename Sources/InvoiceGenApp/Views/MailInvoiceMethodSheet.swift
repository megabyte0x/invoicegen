import SwiftUI

struct MailInvoiceMethodSheet: View {
    var useMailApp: () -> Void
    var useBrowser: () -> Void
    var cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading

            VStack(spacing: 10) {
                Button(action: useMailApp) {
                    MailInvoiceMethodRow(
                        icon: "envelope.fill",
                        title: "Mail App",
                        subtitle: "Opens Apple Mail with the PDF attached."
                    )
                }
                .buttonStyle(.plain)

                Button(action: useBrowser) {
                    MailInvoiceMethodRow(
                        icon: "safari.fill",
                        title: "Browser or Default Email",
                        subtitle: "Opens a mailto draft and reveals the PDF."
                    )
                }
                .buttonStyle(.plain)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: cancel)
            }
        }
        .padding(22)
        .frame(width: 430)
    }

    private var heading: some View {
        HStack(spacing: 12) {
            Image(systemName: "envelope")
                .font(.title2)
                .foregroundStyle(Color.runeyAccent)
                .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 4) {
                Text("Mail Invoice")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(Color.runeyPrimary)
                Text("Choose where to compose this invoice email.")
                    .font(.subheadline)
                    .foregroundStyle(Color.runeyMuted)
            }
        }
    }
}

private struct MailInvoiceMethodRow: View {
    var icon: String
    var title: String
    var subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.runeyAccent)
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.runeyPrimary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Color.runeyMuted)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.runeyMuted)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.runeySecondary)
        )
        .runeyBorder(cornerRadius: 8, opacity: 0.8)
        .contentShape(Rectangle())
    }
}
