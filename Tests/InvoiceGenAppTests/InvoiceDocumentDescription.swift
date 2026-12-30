import InvoiceCore
@testable import InvoiceGenApp

extension InvoiceDocument {
    /// Every block with its height and text, one per line. Two layouts are the same exactly when
    /// their descriptions are, and a difference can be read.
    var description: String {
        pages.map { page in
            let blocks = page.blocks.map { "  \($0.measuredHeight) \($0.summary)" }
            return (["page \(page.id)"] + blocks).joined(separator: "\n")
        }
        .joined(separator: "\n") + "\n"
    }
}

private extension InvoiceDocumentBlock {
    var summary: String {
        switch self {
        case .identity(let fragment):
            let columns = [fragment.businessLines, fragment.invoiceLines]
            return "identity last=\(fragment.isLast)" + Self.text(columns)
        case .billing(let fragment):
            let columns = [fragment.clientLines, fragment.dateLines]
            return "billing last=\(fragment.isLast)" + Self.text(columns)
        case .lineItemHeader(let showsTaxCodeColumn):
            return "lineItemHeader code=\(showsTaxCodeColumn)"
        case .lineItem(let fragment):
            let amounts = [fragment.quantity, fragment.unitPrice, fragment.tax, fragment.total]
            return "lineItem \(fragment.itemID) code=\(fragment.showsTaxCodeColumn)"
                + " amounts=\(fragment.showsAmounts) \(amounts)"
                + Self.text([fragment.descriptionLines, fragment.taxCodeLines])
        case .titledText(let fragment):
            return "titledText \(fragment.title) title=\(fragment.showsTitle)"
                + " last=\(fragment.isLast)" + Self.text([fragment.lines])
        case .payment(let fragment):
            return "payment \(fragment.detailID) title=\(fragment.showsSectionTitle)"
                + " last=\(fragment.isLast)" + Self.text([fragment.lines])
        case .totals(let totals):
            return "totals \(totals.subtotal) | \(totals.tax) | \(totals.amountPaid ?? "-")"
                + " | \(totals.balanceDue)"
        case .pageNumber(let current, let total):
            return "pageNumber \(current)/\(total)"
        }
    }

    static func text(_ columns: [[InvoiceDocumentTextLine]]) -> String {
        columns.enumerated().map { index, lines in
            lines.map { line in
                "\n    \(index) \(line.style) +\(line.spacingBefore) \(line.text.debugDescription)"
            }
            .joined()
        }
        .joined()
    }
}
