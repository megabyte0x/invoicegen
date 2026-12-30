import Foundation
import InvoiceCore

/// Turns an invoice into pages. This file decides what an invoice says and in which order. Where
/// the pages break is up to `InvoiceDocumentFlow`.
@MainActor
enum InvoiceDocumentPaginator {
    static func paginate(invoice: Invoice, book: InvoiceBook) -> InvoiceDocument {
        var flow = InvoiceDocumentFlow()
        appendIdentity(invoice: invoice, business: book.businessProfile, to: &flow)
        appendBilling(invoice: invoice, client: book.client(for: invoice), to: &flow)
        appendLineItems(invoice: invoice, to: &flow)
        appendTitledText(title: "Notes", text: invoice.notes, to: &flow)
        appendTitledText(title: "Terms & Conditions", text: invoice.terms, to: &flow)
        appendPayments(book.paymentAcceptanceDetails(for: invoice), to: &flow)
        flow.appendWhole(.totals(totals(of: invoice)))

        let document = flow.document()
        precondition(!document.pages.isEmpty)
        return document
    }

    private static func appendIdentity(
        invoice: Invoice,
        business: BusinessProfile,
        to flow: inout InvoiceDocumentFlow
    ) {
        let leftWidth = InvoiceDocumentMetrics.identityLeftWidth
        let rightWidth = InvoiceDocumentMetrics.identityRightWidth
        let taxText = business.taxIdentifier.isEmpty ? "" : "Tax ID: \(business.taxIdentifier)"
        let columns = InvoiceDocumentColumns(
            left: joined([
                wrapped(business.name, style: .businessName, width: leftWidth),
                wrapped(business.email, style: .caption, width: leftWidth),
                wrapped(business.address, style: .caption, width: leftWidth),
                wrapped(taxText, style: .caption, width: leftWidth)
            ], spacing: 4),
            right: joined([
                wrapped("INVOICE", style: .invoiceTitle, width: rightWidth),
                wrapped(invoice.number, style: .invoiceNumber, width: rightWidth)
            ], spacing: 2)
        )
        flow.appendSplitting(columns) { fragment in
            .identity(InvoiceIdentityFragment(
                businessLines: fragment.columns.left,
                invoiceLines: fragment.columns.right,
                isLast: fragment.isLast
            ))
        }
    }

    private static func appendBilling(
        invoice: Invoice,
        client: Client?,
        to flow: inout InvoiceDocumentFlow
    ) {
        let leftWidth = InvoiceDocumentMetrics.billingLeftWidth
        let rightWidth = InvoiceDocumentMetrics.billingRightWidth
        let issueDate = DateFormatting.short.string(from: invoice.issueDate)
        let dueDate = DateFormatting.short.string(from: invoice.dueDate)
        let columns = InvoiceDocumentColumns(
            left: joined([
                wrapped("BILL TO", style: .label, width: leftWidth),
                wrapped(client?.name ?? "Unassigned Client", style: .bodyStrong, width: leftWidth),
                wrapped(client?.company ?? "", style: .body, width: leftWidth),
                wrapped(client?.address ?? "", style: .body, width: leftWidth),
                wrapped(client?.email ?? "", style: .body, width: leftWidth)
            ], spacing: 4),
            right: joined([
                wrapped("Issue Date: \(issueDate)", style: .body, width: rightWidth),
                wrapped("Due Date: \(dueDate)", style: .bodyStrong, width: rightWidth)
            ], spacing: 6)
        )
        flow.appendSplitting(columns) { fragment in
            .billing(InvoiceBillingFragment(
                clientLines: fragment.columns.left,
                dateLines: fragment.columns.right,
                isLast: fragment.isLast
            ))
        }
    }

    private static func appendLineItems(invoice: Invoice, to flow: inout InvoiceDocumentFlow) {
        guard !invoice.lineItems.isEmpty else {
            flow.appendWhole(.lineItemHeader(showsTaxCodeColumn: false))
            return
        }

        // The column takes room from the descriptions, so it is only there when a line uses it.
        let showsTaxCodeColumn = invoice.lineItems.contains { !taxCode(of: $0).isEmpty }
        for item in invoice.lineItems {
            let columns = lineItemColumns(item, showsTaxCodeColumn: showsTaxCodeColumn)
            let template = lineItemTemplate(item, showsTaxCodeColumn: showsTaxCodeColumn)
            flow.appendSplittingItem(
                columns,
                showsTaxCodeColumn: showsTaxCodeColumn
            ) { fragment in
                var row = template
                row.descriptionLines = fragment.columns.left
                row.taxCodeLines = fragment.columns.right
                row.showsAmounts = fragment.isLast
                return .lineItem(row)
            }
        }
    }

    private static func lineItemColumns(
        _ item: InvoiceLineItem,
        showsTaxCodeColumn: Bool
    ) -> InvoiceDocumentColumns {
        let width = InvoiceDocumentMetrics.itemDescriptionWidth(
            showsTaxCodeColumn: showsTaxCodeColumn
        )
        let descriptionLines = joined([
            wrapped(item.title, style: .itemTitle, width: width),
            wrapped(item.details, style: .itemDetail, width: width)
        ], spacing: 2)
        return InvoiceDocumentColumns(
            left: descriptionLines.isEmpty
                ? [InvoiceDocumentTextLine(text: "", style: .itemTitle)]
                : descriptionLines,
            right: wrapped(
                taxCode(of: item),
                style: .itemCode,
                width: InvoiceDocumentMetrics.taxCodeWidth
            )
        )
    }

    /// The row of an item without its lines, which differ from fragment to fragment.
    private static func lineItemTemplate(
        _ item: InvoiceLineItem,
        showsTaxCodeColumn: Bool
    ) -> InvoiceLineItemFragment {
        InvoiceLineItemFragment(
            itemID: item.id,
            descriptionLines: [],
            taxCodeLines: [],
            showsTaxCodeColumn: showsTaxCodeColumn,
            quantity: QuantityFormatting.text(for: item.quantity),
            unitPrice: Money.formatAmount(minorUnits: item.unitPriceMinorUnits),
            tax: "\(QuantityFormatting.text(for: item.taxRatePercent))%",
            total: Money.formatAmount(minorUnits: item.totalMinorUnits),
            showsAmounts: false
        )
    }

    private static func appendTitledText(
        title: String,
        text: String,
        to flow: inout InvoiceDocumentFlow
    ) {
        guard !text.isEmpty else { return }

        let lines = wrapped(text, style: .caption, width: InvoiceDocumentMetrics.bodyWidth)
        flow.appendSplitting(InvoiceDocumentColumns(left: lines)) { fragment in
            .titledText(InvoiceTitledTextFragment(
                title: title,
                lines: fragment.columns.left,
                showsTitle: fragment.isFirst,
                isLast: fragment.isLast
            ))
        }
    }

    private static func appendPayments(
        _ details: [PaymentAcceptanceDetail],
        to flow: inout InvoiceDocumentFlow
    ) {
        let width = InvoiceDocumentMetrics.bodyWidth
        for (index, detail) in details.enumerated() {
            let title = "\(detail.kind.label): \(detail.label)"
            let lines = joined([
                wrapped(title, style: .captionStrong, width: width),
                wrapped(detail.details, style: .caption, width: width)
            ], spacing: 2)
            flow.appendSplitting(InvoiceDocumentColumns(left: lines)) { fragment in
                .payment(InvoicePaymentFragment(
                    detailID: detail.id,
                    lines: fragment.columns.left,
                    showsSectionTitle: index == 0 && fragment.isFirst,
                    isLast: fragment.isLast
                ))
            }
        }
    }

    private static func totals(of invoice: Invoice) -> InvoiceTotalsSnapshot {
        func text(_ minorUnits: Int64) -> String {
            Money.format(minorUnits: minorUnits, currencyCode: invoice.currencyCode)
        }

        return InvoiceTotalsSnapshot(
            subtotal: text(invoice.subtotalMinorUnits),
            tax: text(invoice.taxMinorUnits),
            amountPaid: invoice.paidMinorUnits > 0 ? text(invoice.paidMinorUnits) : nil,
            balanceDue: text(invoice.balanceDueMinorUnits)
        )
    }

    private static func taxCode(of item: InvoiceLineItem) -> String {
        item.taxCode.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func wrapped(
        _ text: String,
        style: InvoiceDocumentTextStyle,
        width: CGFloat
    ) -> [InvoiceDocumentTextLine] {
        InvoiceTextWrapper.lines(for: text, font: style.nsFont, width: width).map { line in
            InvoiceDocumentTextLine(text: line, style: style)
        }
    }

    /// Puts groups of lines below each other, with space before every group but the first.
    private static func joined(
        _ groups: [[InvoiceDocumentTextLine]],
        spacing: CGFloat
    ) -> [InvoiceDocumentTextLine] {
        var lines: [InvoiceDocumentTextLine] = []
        for var group in groups where !group.isEmpty {
            if !lines.isEmpty {
                group[0].spacingBefore += spacing
            }
            lines += group
        }
        precondition(lines.first?.spacingBefore ?? 0 == 0)
        return lines
    }
}
