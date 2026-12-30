import Foundation

/// An invoice as plain text, for pasting into a message. The command line tool prints the same.
public enum InvoiceTextRenderer {
    private static let ruleColumns = 72

    public static func render(invoice: Invoice, book: InvoiceBook) -> String {
        let sections = [
            headingLines(invoice: invoice),
            businessLines(book.businessProfile),
            clientLines(
                client: book.client(for: invoice),
                project: book.project(for: invoice)
            ),
            dateLines(invoice: invoice),
            itemLines(invoice: invoice) + totalLines(invoice: invoice),
            titledLines(title: "Notes", text: invoice.notes),
            titledLines(title: "Terms", text: invoice.terms),
            paymentLines(details: book.paymentAcceptanceDetails(for: invoice))
        ]

        // Every section ends with an empty line, and one without content is left out whole.
        let lines = sections.filter { !$0.isEmpty }.flatMap { $0 + [""] }
        precondition(lines.last == "", "the text ends with a line break")
        return lines.joined(separator: "\n")
    }

    private static func headingLines(invoice: Invoice) -> [String] {
        ["INVOICE \(invoice.number)", rule("=")]
    }

    private static func businessLines(_ business: BusinessProfile) -> [String] {
        var lines = ["From: \(business.name)"]
        if !business.email.isEmpty { lines.append("Email: \(business.email)") }
        if !business.address.isEmpty { lines.append(business.address) }
        if !business.taxIdentifier.isEmpty { lines.append("Tax ID: \(business.taxIdentifier)") }
        return lines
    }

    private static func clientLines(client: Client?, project: Project?) -> [String] {
        var lines = ["Bill To: \(client?.name ?? "Unassigned client")"]
        if let client {
            lines += [client.company, client.email, client.address].filter { !$0.isEmpty }
        }
        if let project, !project.name.isEmpty { lines.append("Project: \(project.name)") }
        return lines
    }

    private static func dateLines(invoice: Invoice) -> [String] {
        [
            "Issue Date: \(DateFormatting.short.string(from: invoice.issueDate))",
            "Due Date:   \(DateFormatting.short.string(from: invoice.dueDate))"
        ]
    }

    private static func itemLines(invoice: Invoice) -> [String] {
        ["Items", rule("-")] + invoice.lineItems.flatMap { item -> [String] in
            var lines = [item.title]
            if !item.details.isEmpty {
                lines.append("  \(item.details)")
            }
            let taxCode = item.taxCode.trimmingCharacters(in: .whitespacesAndNewlines)
            if !taxCode.isEmpty {
                lines.append("  Code: \(taxCode)")
            }
            lines.append("  " + amountsText(of: item, currencyCode: invoice.currencyCode))
            return lines
        }
    }

    private static func amountsText(of item: InvoiceLineItem, currencyCode: String) -> String {
        let quantity = QuantityFormatting.text(for: item.quantity)
        let taxRate = QuantityFormatting.text(for: item.taxRatePercent)
        let price = Money.format(minorUnits: item.unitPriceMinorUnits, currencyCode: currencyCode)
        let total = Money.format(minorUnits: item.totalMinorUnits, currencyCode: currencyCode)
        return "Qty \(quantity) x \(price)  Tax \(taxRate)%  \(total)"
    }

    private static func totalLines(invoice: Invoice) -> [String] {
        let rows = [
            ("Subtotal: ", invoice.subtotalMinorUnits),
            ("Tax:      ", invoice.taxMinorUnits),
            ("Paid:     ", invoice.paidMinorUnits),
            ("Balance:  ", invoice.balanceDueMinorUnits)
        ]
        return [rule("-")] + rows.map { label, minorUnits in
            label + Money.format(minorUnits: minorUnits, currencyCode: invoice.currencyCode)
        }
    }

    private static func titledLines(title: String, text: String) -> [String] {
        precondition(!title.isEmpty)
        return text.isEmpty ? [] : [title, text]
    }

    private static func paymentLines(details: [PaymentAcceptanceDetail]) -> [String] {
        guard !details.isEmpty else { return [] }

        return ["Payment Acceptance"] + details.flatMap { detail -> [String] in
            let detailLines = detail.details
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return ["\(detail.kind.label): \(detail.label)"] + detailLines.map { "  \($0)" }
        }
    }

    private static func rule(_ character: Character) -> String {
        String(repeating: character, count: ruleColumns)
    }
}
