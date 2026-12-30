import SwiftUI

/// A laid out invoice: every page, every block on it, and every line of text in a block.
///
/// The preview, the exported file and the attachment all draw this one value, so what a person
/// sees is what their client gets.
struct InvoiceDocument: Equatable {
    static let pageSize = CGSize(width: 612, height: 792)
    static let pageInsets = EdgeInsets(top: 36, leading: 36, bottom: 36, trailing: 36)

    var pages: [InvoiceDocumentPage]
}

struct InvoiceDocumentPage: Identifiable, Equatable {
    var id: Int
    var blocks: [InvoiceDocumentBlock]
}

/// A part of a page with a height that is known before it is drawn. Content that does not fit on
/// one page becomes several blocks, called fragments, of the same kind.
enum InvoiceDocumentBlock: Equatable {
    case identity(InvoiceIdentityFragment)
    case billing(InvoiceBillingFragment)
    case lineItemHeader(showsTaxCodeColumn: Bool)
    case lineItem(InvoiceLineItemFragment)
    case titledText(InvoiceTitledTextFragment)
    case payment(InvoicePaymentFragment)
    case totals(InvoiceTotalsSnapshot)
    case pageNumber(current: Int, total: Int)

    var measuredHeight: CGFloat {
        switch self {
        case .identity(let fragment):
            fragment.contentHeight + fragment.endingHeight
        case .billing(let fragment):
            fragment.contentHeight + fragment.endingHeight
        case .lineItemHeader:
            InvoiceDocumentMetrics.lineItemHeaderHeight
        case .lineItem(let fragment):
            fragment.contentHeight
                + InvoiceDocumentMetrics.lineItemVerticalPadding
                + InvoiceDocumentMetrics.dividerHeight
        case .titledText(let fragment):
            (fragment.showsTitle ? InvoiceDocumentMetrics.sectionTitleHeight : 0)
                + fragment.lines.measuredHeight
                + fragment.endingHeight
        case .payment(let fragment):
            (fragment.showsSectionTitle ? InvoiceDocumentMetrics.sectionTitleHeight : 0)
                + fragment.lines.measuredHeight
                + fragment.endingHeight
        case .totals(let totals):
            totals.amountPaid == nil
                ? InvoiceDocumentMetrics.totalsHeight
                : InvoiceDocumentMetrics.totalsWithPaidHeight
        case .pageNumber:
            InvoiceDocumentMetrics.pageNumberHeight
        }
    }
}

struct InvoiceIdentityFragment: Equatable {
    var businessLines: [InvoiceDocumentTextLine]
    var invoiceLines: [InvoiceDocumentTextLine]
    var isLast: Bool

    var contentHeight: CGFloat {
        max(businessLines.measuredHeight, invoiceLines.measuredHeight)
    }

    var endingHeight: CGFloat {
        isLast
            ? InvoiceDocumentMetrics.identityEndingHeight
            : InvoiceDocumentMetrics.fragmentSpacing
    }
}

struct InvoiceBillingFragment: Equatable {
    var clientLines: [InvoiceDocumentTextLine]
    var dateLines: [InvoiceDocumentTextLine]
    var isLast: Bool

    var contentHeight: CGFloat {
        max(clientLines.measuredHeight, dateLines.measuredHeight)
    }

    var endingHeight: CGFloat {
        isLast
            ? InvoiceDocumentMetrics.billingEndingHeight
            : InvoiceDocumentMetrics.fragmentSpacing
    }
}

/// The amounts stand on the last fragment of an item only, where a reader looks for them.
struct InvoiceLineItemFragment: Equatable {
    var itemID: UUID
    var descriptionLines: [InvoiceDocumentTextLine]
    var taxCodeLines: [InvoiceDocumentTextLine]
    var showsTaxCodeColumn: Bool
    var quantity: String
    var unitPrice: String
    var tax: String
    var total: String
    var showsAmounts: Bool

    var contentHeight: CGFloat {
        max(
            max(descriptionLines.measuredHeight, taxCodeLines.measuredHeight),
            showsAmounts ? InvoiceDocumentMetrics.amountLineHeight : 0
        )
    }
}

struct InvoiceTitledTextFragment: Equatable {
    var title: String
    var lines: [InvoiceDocumentTextLine]
    var showsTitle: Bool
    var isLast: Bool

    var endingHeight: CGFloat {
        isLast
            ? InvoiceDocumentMetrics.sectionEndingHeight
            : InvoiceDocumentMetrics.fragmentSpacing
    }
}

struct InvoicePaymentFragment: Equatable {
    var detailID: UUID
    var lines: [InvoiceDocumentTextLine]
    var showsSectionTitle: Bool
    var isLast: Bool

    var endingHeight: CGFloat {
        isLast
            ? InvoiceDocumentMetrics.paymentEndingHeight
            : InvoiceDocumentMetrics.fragmentSpacing
    }
}

struct InvoiceTotalsSnapshot: Equatable {
    var subtotal: String
    var tax: String
    var amountPaid: String?
    var balanceDue: String
}

struct InvoiceDocumentTextLine: Equatable {
    var text: String
    var style: InvoiceDocumentTextStyle
    var spacingBefore: CGFloat = 0

    var measuredHeight: CGFloat {
        spacingBefore + style.lineHeight
    }
}

extension Array where Element == InvoiceDocumentTextLine {
    var measuredHeight: CGFloat {
        reduce(0) { $0 + $1.measuredHeight }
    }
}
