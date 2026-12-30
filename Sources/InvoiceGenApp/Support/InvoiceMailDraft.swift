import Foundation
import InvoiceCore

/// The message that goes with an invoice, before a mail app opens it.
struct InvoiceMailDraft: Equatable {
    var recipients: [String]
    var subject: String
    var body: String

    /// A client without an address is no error. The mail opens and the person fills it in.
    var isMissingRecipient: Bool {
        recipients.isEmpty
    }

    init(invoice: Invoice, book: InvoiceBook) {
        let client = book.client(for: invoice)
        let businessName = Self.trimmed(book.businessProfile.name, fallback: "Local Invoice")
        let clientName = Self.trimmed(client?.name ?? "", fallback: "there")
        let clientEmail = Self.trimmed(client?.email ?? "", fallback: "")
        let balanceDue = Money.format(
            minorUnits: invoice.balanceDueMinorUnits,
            currencyCode: invoice.currencyCode
        )

        self.recipients = clientEmail.isEmpty ? [] : [clientEmail]
        self.subject = "Invoice \(invoice.number) from \(businessName)"
        self.body = """
        Hi \(clientName),

        Please find invoice \(invoice.number) attached.

        Balance due: \(balanceDue)
        Due date: \(DateFormatting.short.string(from: invoice.dueDate))

        Thanks,
        \(businessName)
        """
        precondition(!businessName.isEmpty)
        precondition(!clientName.isEmpty)
    }

    private static func trimmed(_ text: String, fallback: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}
