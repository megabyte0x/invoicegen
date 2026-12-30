import SwiftUI

/// Draws one laid out page. Every block gets exactly the height that the paginator counted for it,
/// so the sizes in here come from `InvoiceDocumentMetrics` and nowhere else.
struct InvoiceDocumentPageView: View {
    var page: InvoiceDocumentPage

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(page.blocks.enumerated()), id: \.offset) { _, block in
                if block.isPageNumber {
                    Spacer(minLength: 0)
                }
                blockView(block)
                    .frame(
                        width: InvoiceDocumentMetrics.bodyWidth,
                        height: block.measuredHeight,
                        alignment: .topLeading
                    )
            }
        }
        .frame(
            width: InvoiceDocumentMetrics.bodyWidth,
            height: InvoiceDocumentMetrics.bodyHeight,
            alignment: .topLeading
        )
        .padding(InvoiceDocument.pageInsets)
        .frame(
            width: InvoiceDocument.pageSize.width,
            height: InvoiceDocument.pageSize.height,
            alignment: .topLeading
        )
        .background(Color.white)
    }

    @ViewBuilder
    private func blockView(_ block: InvoiceDocumentBlock) -> some View {
        switch block {
        case .identity(let fragment):
            InvoiceIdentityView(fragment: fragment)
        case .billing(let fragment):
            InvoiceBillingView(fragment: fragment)
        case .lineItemHeader(let showsTaxCodeColumn):
            InvoiceLineItemHeaderView(showsTaxCodeColumn: showsTaxCodeColumn)
        case .lineItem(let fragment):
            InvoiceLineItemView(fragment: fragment)
        case .titledText(let fragment):
            InvoiceSectionView(
                title: fragment.showsTitle ? fragment.title : nil,
                lines: fragment.lines,
                endingHeight: fragment.endingHeight
            )
        case .payment(let fragment):
            InvoiceSectionView(
                title: fragment.showsSectionTitle ? "Payment Acceptance" : nil,
                lines: fragment.lines,
                endingHeight: fragment.endingHeight
            )
        case .totals(let totals):
            InvoiceTotalsView(totals: totals)
        case .pageNumber(let current, let total):
            InvoicePageNumberView(current: current, total: total)
        }
    }
}

private struct InvoiceIdentityView: View {
    var fragment: InvoiceIdentityFragment

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InvoiceTwoColumnsView(
                leftLines: fragment.businessLines,
                leftWidth: InvoiceDocumentMetrics.identityLeftWidth,
                rightLines: fragment.invoiceLines,
                rightWidth: InvoiceDocumentMetrics.identityRightWidth,
                height: fragment.contentHeight
            )

            if fragment.isLast {
                Spacer()
                    .frame(height: InvoiceDocumentMetrics.identityDividerSpacingBefore)
                Divider()
                    .overlay(Color(white: 0.85))
                    .frame(height: InvoiceDocumentMetrics.dividerHeight)
                Spacer()
                    .frame(height: InvoiceDocumentMetrics.identityDividerSpacingAfter)
            } else {
                Spacer()
                    .frame(height: InvoiceDocumentMetrics.fragmentSpacing)
            }
        }
    }
}

private struct InvoiceBillingView: View {
    var fragment: InvoiceBillingFragment

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InvoiceTwoColumnsView(
                leftLines: fragment.clientLines,
                leftWidth: InvoiceDocumentMetrics.billingLeftWidth,
                rightLines: fragment.dateLines,
                rightWidth: InvoiceDocumentMetrics.billingRightWidth,
                height: fragment.contentHeight
            )

            Spacer()
                .frame(height: fragment.endingHeight)
        }
    }
}

private struct InvoiceTwoColumnsView: View {
    var leftLines: [InvoiceDocumentTextLine]
    var leftWidth: CGFloat
    var rightLines: [InvoiceDocumentTextLine]
    var rightWidth: CGFloat
    var height: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: InvoiceDocumentMetrics.columnSpacing) {
            InvoiceDocumentTextLines(lines: leftLines)
                .frame(width: leftWidth, alignment: .topLeading)

            InvoiceDocumentTextLines(lines: rightLines, isTrailing: true)
                .frame(width: rightWidth, alignment: .topTrailing)
        }
        .frame(height: height, alignment: .topLeading)
    }
}

private struct InvoiceLineItemHeaderView: View {
    var showsTaxCodeColumn: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: InvoiceDocumentMetrics.tableColumnSpacing) {
                Text("Description")
                    .frame(maxWidth: .infinity, alignment: .leading)
                if showsTaxCodeColumn {
                    Text("Code")
                        .frame(width: InvoiceDocumentMetrics.taxCodeWidth, alignment: .leading)
                }
                Text("Qty")
                    .frame(width: InvoiceDocumentMetrics.quantityWidth, alignment: .center)
                Text("Unit Price")
                    .frame(width: InvoiceDocumentMetrics.unitPriceWidth, alignment: .trailing)
                Text("Tax")
                    .frame(width: InvoiceDocumentMetrics.taxWidth, alignment: .trailing)
                Text("Total")
                    .frame(width: InvoiceDocumentMetrics.totalWidth, alignment: .trailing)
            }
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Color(white: 0.35))
            .padding(.horizontal, InvoiceDocumentMetrics.tableHorizontalPadding)
            .frame(
                height: InvoiceDocumentMetrics.lineItemHeaderHeight
                    - InvoiceDocumentMetrics.dividerHeight
            )
            .background(Color(white: 0.94))

            Divider()
                .overlay(Color(white: 0.85))
                .frame(height: InvoiceDocumentMetrics.dividerHeight)
        }
    }
}

private struct InvoiceLineItemView: View {
    var fragment: InvoiceLineItemFragment

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: InvoiceDocumentMetrics.tableColumnSpacing) {
                InvoiceDocumentTextLines(lines: fragment.descriptionLines)
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                if fragment.showsTaxCodeColumn {
                    InvoiceDocumentTextLines(lines: fragment.taxCodeLines)
                        .frame(width: InvoiceDocumentMetrics.taxCodeWidth, alignment: .topLeading)
                }

                if fragment.showsAmounts {
                    amounts
                } else {
                    amountsPlaceholder
                }
            }
            .padding(.horizontal, InvoiceDocumentMetrics.tableHorizontalPadding)
            .padding(.vertical, InvoiceDocumentMetrics.lineItemVerticalPadding / 2)
            .frame(
                height: fragment.contentHeight + InvoiceDocumentMetrics.lineItemVerticalPadding,
                alignment: .topLeading
            )

            Divider()
                .overlay(Color(white: 0.88))
                .frame(height: InvoiceDocumentMetrics.dividerHeight)
        }
    }

    @ViewBuilder
    private var amounts: some View {
        amountText(fragment.quantity)
            .frame(width: InvoiceDocumentMetrics.quantityWidth, alignment: .center)
        amountText(fragment.unitPrice)
            .frame(width: InvoiceDocumentMetrics.unitPriceWidth, alignment: .trailing)
        amountText(fragment.tax)
            .frame(width: InvoiceDocumentMetrics.taxWidth, alignment: .trailing)
        amountText(fragment.total, isStrong: true)
            .frame(width: InvoiceDocumentMetrics.totalWidth, alignment: .trailing)
    }

    /// Keeps the columns in place on fragments that show no amounts.
    @ViewBuilder
    private var amountsPlaceholder: some View {
        Color.clear
            .frame(width: InvoiceDocumentMetrics.quantityWidth)
        Color.clear
            .frame(width: InvoiceDocumentMetrics.unitPriceWidth)
        Color.clear
            .frame(width: InvoiceDocumentMetrics.taxWidth)
        Color.clear
            .frame(width: InvoiceDocumentMetrics.totalWidth)
    }

    private func amountText(_ value: String, isStrong: Bool = false) -> some View {
        Text(value)
            .font(.system(size: 13, weight: isStrong ? .semibold : .regular, design: .monospaced))
            .foregroundStyle(Color.black)
            .invoiceDocumentNumericCell(fullValue: value)
            .frame(height: InvoiceDocumentMetrics.amountLineHeight, alignment: .top)
    }
}

/// A title, which only the first fragment has, and lines of text.
private struct InvoiceSectionView: View {
    var title: String?
    var lines: [InvoiceDocumentTextLine]
    var endingHeight: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(title)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color(white: 0.45))
                    .frame(
                        height: InvoiceDocumentMetrics.sectionTitleTextHeight,
                        alignment: .topLeading
                    )
                Spacer()
                    .frame(height: InvoiceDocumentMetrics.sectionTitleSpacing)
            }

            InvoiceDocumentTextLines(lines: lines)

            Spacer()
                .frame(height: endingHeight)
        }
    }
}

private struct InvoiceTotalsView: View {
    var totals: InvoiceTotalsSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 0) {
                row(label: "Subtotal", value: totals.subtotal)
                Spacer().frame(height: InvoiceDocumentMetrics.totalsRowSpacing)
                row(label: "Tax", value: totals.tax)

                if let amountPaid = totals.amountPaid {
                    Spacer().frame(height: InvoiceDocumentMetrics.totalsRowSpacing)
                    row(label: "Amount Paid", value: amountPaid)
                }

                Spacer().frame(height: InvoiceDocumentMetrics.totalsDividerSpacingBefore)
                Divider()
                    .overlay(Color(white: 0.8))
                    .frame(
                        width: InvoiceDocumentMetrics.totalsDividerWidth,
                        height: InvoiceDocumentMetrics.dividerHeight
                    )
                Spacer().frame(height: InvoiceDocumentMetrics.totalsDividerSpacingAfter)

                balanceDue
            }
            .padding(.top, InvoiceDocumentMetrics.totalsTopPadding)
        }
    }

    private var balanceDue: some View {
        HStack(spacing: 24) {
            Text("Balance Due")
                .font(.system(size: 13, weight: .bold))
            Text(totals.balanceDue)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .invoiceDocumentNumericCell(fullValue: totals.balanceDue)
        }
        .foregroundStyle(Color.black)
        .frame(height: InvoiceDocumentMetrics.balanceDueHeight, alignment: .topTrailing)
    }

    private func row(label: String, value: String) -> some View {
        HStack(spacing: 24) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(Color(white: 0.4))
            Text(value)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(Color.black)
                .invoiceDocumentNumericCell(fullValue: value)
        }
        .frame(height: InvoiceDocumentMetrics.totalsRowHeight, alignment: .topTrailing)
    }
}

private struct InvoicePageNumberView: View {
    var current: Int
    var total: Int

    var body: some View {
        HStack {
            Spacer()
            Text("Page \(current) of \(total)")
                .font(.system(size: 10))
                .foregroundStyle(Color(white: 0.45))
        }
        .padding(.top, 8)
        .frame(height: InvoiceDocumentMetrics.pageNumberHeight, alignment: .topTrailing)
    }
}

private struct InvoiceDocumentTextLines: View {
    var lines: [InvoiceDocumentTextLine]
    var isTrailing = false

    var body: some View {
        VStack(alignment: isTrailing ? .trailing : .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                if line.spacingBefore > 0 {
                    Spacer()
                        .frame(height: line.spacingBefore)
                }

                Text(line.text)
                    .font(line.style.swiftUIFont)
                    .foregroundStyle(line.style.foregroundColor)
                    .frame(
                        maxWidth: .infinity,
                        minHeight: line.style.lineHeight,
                        maxHeight: line.style.lineHeight,
                        alignment: isTrailing ? .trailing : .leading
                    )
                    .clipped()
            }
        }
    }
}

/// An amount shrinks before it is cut off, and a screen reader gets all of it either way.
private struct InvoiceDocumentNumericCellModifier: ViewModifier {
    var fullValue: String

    func body(content: Content) -> some View {
        content
            .lineLimit(1)
            .allowsTightening(true)
            .minimumScaleFactor(0.5)
            .truncationMode(.tail)
            .accessibilityLabel(Text(verbatim: fullValue))
    }
}

private extension View {
    func invoiceDocumentNumericCell(fullValue: String) -> some View {
        modifier(InvoiceDocumentNumericCellModifier(fullValue: fullValue))
    }
}

private extension InvoiceDocumentBlock {
    var isPageNumber: Bool {
        if case .pageNumber = self {
            return true
        }
        return false
    }
}
