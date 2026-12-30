import InvoiceCore
import SwiftUI

struct NotesAndTermsCard: View {
    @Binding var invoice: Invoice

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Notes & Terms")
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)

            VStack(alignment: .leading, spacing: 6) {
                RuneyFormLabel(title: "Memo / Client Notes")
                RuneyMultilineEditor(
                    text: $invoice.notes,
                    minHeight: 78,
                    accessibilityLabel: "Memo and client notes"
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                RuneyFormLabel(title: "Terms & Conditions")
                RuneyMultilineEditor(
                    text: $invoice.terms,
                    minHeight: 58,
                    accessibilityLabel: "Terms and conditions"
                )
            }
        }
        .runeyCard()
    }
}
