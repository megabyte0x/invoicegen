import Foundation

/// Two columns of text that may have to be split between pages. Content with one column leaves
/// the right one empty.
struct InvoiceDocumentColumns {
    var left: [InvoiceDocumentTextLine]
    var right: [InvoiceDocumentTextLine] = []

    var isEmpty: Bool { left.isEmpty && right.isEmpty }
    var linesCount: Int { left.count + right.count }
}

/// Places blocks from top to bottom and starts a page when the next one does not fit.
struct InvoiceDocumentFlow {
    /// One piece of split content, ready to become a block.
    struct Fragment {
        var columns: InvoiceDocumentColumns
        var isFirst: Bool
        var isLast: Bool
    }

    private struct Page {
        var blocks: [InvoiceDocumentBlock] = []
        var usedHeight: CGFloat = 0
        var hasLineItemHeader = false
    }

    private var pagesFinished: [Page] = []
    private var page = Page()

    /// The finished document. Page numbers come last, when the number of pages is known, and have
    /// had their room reserved on every page.
    func document() -> InvoiceDocument {
        let pages = pagesFinished + [page]
        return InvoiceDocument(
            pages: pages.enumerated().map { index, page in
                InvoiceDocumentPage(
                    id: index + 1,
                    blocks: page.blocks + [.pageNumber(current: index + 1, total: pages.count)]
                )
            }
        )
    }

    /// For content that is never split.
    mutating func appendWhole(_ block: InvoiceDocumentBlock) {
        if block.measuredHeight > availableHeight {
            startNewPage()
        }
        place(block)
    }

    mutating func appendSplitting(
        _ columns: InvoiceDocumentColumns,
        makeBlock: (Fragment) -> InvoiceDocumentBlock
    ) {
        split(columns, itemTableShowsTaxCode: nil, makeBlock: makeBlock)
    }

    /// For rows of the table of line items, which needs its header on every page.
    mutating func appendSplittingItem(
        _ columns: InvoiceDocumentColumns,
        showsTaxCodeColumn: Bool,
        makeBlock: (Fragment) -> InvoiceDocumentBlock
    ) {
        split(columns, itemTableShowsTaxCode: showsTaxCodeColumn, makeBlock: makeBlock)
    }

    /// Keeps content together where one page can hold it, and splits it only where none can.
    private mutating func split(
        _ columns: InvoiceDocumentColumns,
        itemTableShowsTaxCode: Bool?,
        makeBlock: (Fragment) -> InvoiceDocumentBlock
    ) {
        precondition(!columns.isEmpty, "a block has at least one line")
        var remaining = columns
        var isFirst = true

        // Each round places at least one line or starts a page, and never starts two in a row.
        let roundsMax = 2 * columns.linesCount + 2
        for _ in 0..<roundsMax {
            let blockLast = makeBlock(
                Fragment(columns: remaining, isFirst: isFirst, isLast: true)
            )
            let needsHeader = itemTableShowsTaxCode != nil && !page.hasLineItemHeader
            let height = blockLast.measuredHeight
                + (needsHeader ? InvoiceDocumentMetrics.lineItemHeaderHeight : 0)
            if height > availableHeight, height <= InvoiceDocumentMetrics.flowHeight {
                startNewPage()
                continue
            }
            if let itemTableShowsTaxCode {
                ensureLineItemHeader(showsTaxCodeColumn: itemTableShowsTaxCode)
            }
            if blockLast.measuredHeight <= availableHeight {
                place(blockLast)
                return
            }

            let blockEmpty = makeBlock(Fragment(
                columns: InvoiceDocumentColumns(left: []),
                isFirst: isFirst,
                isLast: false
            ))
            let counts = remaining.splitCounts(
                height: availableHeight - blockEmpty.measuredHeight
            )
            guard counts.left + counts.right > 0 else {
                startNewPage()
                continue
            }
            let columnsPlaced = remaining.removeFirst(counts)
            place(makeBlock(
                Fragment(columns: columnsPlaced, isFirst: isFirst, isLast: false)
            ))
            isFirst = false
        }
        preconditionFailure("splitting always ends, because one line always fits on an empty page")
    }

    private var availableHeight: CGFloat {
        let height = InvoiceDocumentMetrics.flowHeight - page.usedHeight
        precondition(height >= 0, "nothing is placed below the page")
        return height
    }

    private mutating func place(_ block: InvoiceDocumentBlock) {
        precondition(block.measuredHeight <= availableHeight)
        page.blocks.append(block)
        page.usedHeight += block.measuredHeight
    }

    /// Does nothing on a page that is still empty, so there are no blank pages.
    private mutating func startNewPage() {
        guard !page.blocks.isEmpty else { return }
        pagesFinished.append(page)
        page = Page()
    }

    /// A header is never left alone at the foot of a page: it needs room for one line of an item.
    private mutating func ensureLineItemHeader(showsTaxCodeColumn: Bool) {
        guard !page.hasLineItemHeader else { return }

        let itemHeightMin = InvoiceDocumentMetrics.lineItemVerticalPadding
            + InvoiceDocumentMetrics.dividerHeight
            + InvoiceDocumentTextStyle.itemTitle.lineHeight
        if InvoiceDocumentMetrics.lineItemHeaderHeight + itemHeightMin > availableHeight {
            startNewPage()
        }
        place(.lineItemHeader(showsTaxCodeColumn: showsTaxCodeColumn))
        page.hasLineItemHeader = true
    }
}

private extension InvoiceDocumentColumns {
    struct Counts {
        var left: Int
        var right: Int
    }

    /// How many lines of each column fit into a height, but never all of them: the last fragment
    /// closes the block and needs a line of its own.
    func splitCounts(height: CGFloat) -> Counts {
        var counts = Counts(
            left: Self.countFitting(left, height: height),
            right: Self.countFitting(right, height: height)
        )
        guard counts.left == left.count else { return counts }
        guard counts.right == right.count else { return counts }

        let leftIsTaller = left.measuredHeight >= right.measuredHeight
        if counts.left > 0, counts.right == 0 || leftIsTaller {
            counts.left -= 1
        } else if counts.right > 0 {
            counts.right -= 1
        }
        precondition(counts.left + counts.right < linesCount)
        return counts
    }

    mutating func removeFirst(_ counts: Counts) -> InvoiceDocumentColumns {
        precondition(counts.left <= left.count)
        precondition(counts.right <= right.count)
        let removed = InvoiceDocumentColumns(
            left: Array(left.prefix(counts.left)),
            right: Array(right.prefix(counts.right))
        )
        left.removeFirst(counts.left)
        right.removeFirst(counts.right)
        precondition(!isEmpty, "something is left for the last fragment")
        return removed
    }

    private static func countFitting(
        _ lines: [InvoiceDocumentTextLine],
        height: CGFloat
    ) -> Int {
        var used: CGFloat = 0
        for (index, line) in lines.enumerated() {
            used += line.measuredHeight
            if used > height {
                return index
            }
        }
        return lines.count
    }
}
