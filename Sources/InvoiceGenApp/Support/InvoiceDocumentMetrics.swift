import Foundation

/// Sizes on the page, in points. The paginator adds them up before anything is drawn and the page
/// view draws with them, so each size has one name and is written once. A height that is made of
/// others is computed from them.
enum InvoiceDocumentMetrics {
    static let bodyWidth: CGFloat = 540
    static let bodyHeight: CGFloat = 720
    static let pageNumberHeight: CGFloat = 22
    static let flowHeight = bodyHeight - pageNumberHeight

    static let columnSpacing: CGFloat = 20
    static let identityLeftWidth: CGFloat = 330
    static let identityRightWidth: CGFloat = bodyWidth - columnSpacing - identityLeftWidth
    static let billingLeftWidth: CGFloat = 320
    static let billingRightWidth: CGFloat = bodyWidth - columnSpacing - billingLeftWidth

    static let tableHorizontalPadding: CGFloat = 8
    static let tableColumnSpacing: CGFloat = 6
    static let taxCodeWidth: CGFloat = 60
    static let quantityWidth: CGFloat = 42
    static let unitPriceWidth: CGFloat = 82
    static let taxWidth: CGFloat = 42
    static let totalWidth: CGFloat = 90

    static let dividerHeight: CGFloat = 1
    static let fragmentSpacing: CGFloat = 8

    static let identityDividerSpacingBefore: CGFloat = 36
    static let identityDividerSpacingAfter: CGFloat = 24
    static let identityEndingHeight =
        identityDividerSpacingBefore + dividerHeight + identityDividerSpacingAfter
    static let billingEndingHeight: CGFloat = 36

    static let lineItemHeaderHeight: CGFloat = 35
    static let lineItemVerticalPadding: CGFloat = 20
    static let amountLineHeight: CGFloat = 17

    static let sectionTitleTextHeight: CGFloat = 14
    static let sectionTitleSpacing: CGFloat = 4
    static let sectionTitleHeight = sectionTitleTextHeight + sectionTitleSpacing
    static let sectionEndingHeight: CGFloat = 12
    static let paymentEndingHeight: CGFloat = 10

    static let totalsTopPadding: CGFloat = 18
    static let totalsRowHeight: CGFloat = 17
    static let totalsRowSpacing: CGFloat = 8
    static let totalsDividerWidth: CGFloat = 220
    static let totalsDividerSpacingBefore: CGFloat = 12
    static let totalsDividerSpacingAfter: CGFloat = 16
    static let balanceDueHeight: CGFloat = 20
    static let totalsHeight =
        totalsTopPadding
            + totalsRowHeight + totalsRowSpacing + totalsRowHeight
            + totalsDividerSpacingBefore + dividerHeight + totalsDividerSpacingAfter
            + balanceDueHeight
    static let totalsWithPaidHeight = totalsHeight + totalsRowSpacing + totalsRowHeight

    /// What is left of the table for the description, once the other columns have their widths.
    static func itemDescriptionWidth(showsTaxCodeColumn: Bool) -> CGFloat {
        let columnsCount: CGFloat = showsTaxCodeColumn ? 6 : 5
        let amountsWidth = quantityWidth + unitPriceWidth + taxWidth + totalWidth
        let width = bodyWidth
            - (tableHorizontalPadding * 2)
            - (tableColumnSpacing * (columnsCount - 1))
            - (showsTaxCodeColumn ? taxCodeWidth : 0)
            - amountsWidth
        precondition(width > 0, "the columns leave room for a description")
        return width
    }
}
