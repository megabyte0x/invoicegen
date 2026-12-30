import AppKit
import SwiftUI

/// Every kind of text on an invoice.
///
/// AppKit measures where a line breaks and SwiftUI draws it. Both fonts of a style stand next to
/// each other here, because a difference between them cuts off the end of a line.
enum InvoiceDocumentTextStyle: Equatable, CaseIterable {
    case businessName
    case invoiceTitle
    case invoiceNumber
    case label
    case bodyStrong
    case body
    case captionStrong
    case caption
    case itemTitle
    case itemDetail
    case itemCode

    var nsFont: NSFont {
        switch self {
        case .businessName: .systemFont(ofSize: 20, weight: .bold)
        case .invoiceTitle: .systemFont(ofSize: 28, weight: .black)
        case .invoiceNumber: .monospacedSystemFont(ofSize: 13, weight: .regular)
        case .label: .systemFont(ofSize: 11, weight: .bold)
        case .bodyStrong: .systemFont(ofSize: 13, weight: .bold)
        case .body: .systemFont(ofSize: 13, weight: .regular)
        case .captionStrong: .systemFont(ofSize: 11, weight: .semibold)
        case .caption: .systemFont(ofSize: 11, weight: .regular)
        case .itemTitle: .systemFont(ofSize: 13, weight: .medium)
        case .itemDetail: .systemFont(ofSize: 11, weight: .regular)
        case .itemCode: .monospacedSystemFont(ofSize: 11, weight: .regular)
        }
    }

    var swiftUIFont: Font {
        switch self {
        case .businessName: .system(size: 20, weight: .bold)
        case .invoiceTitle: .system(size: 28, weight: .black)
        case .invoiceNumber: .system(size: 13, design: .monospaced)
        case .label: .system(size: 11, weight: .bold)
        case .bodyStrong: .system(size: 13, weight: .bold)
        case .body: .system(size: 13)
        case .captionStrong: .system(size: 11, weight: .semibold)
        case .caption: .system(size: 11)
        case .itemTitle: .system(size: 13, weight: .medium)
        case .itemDetail: .system(size: 11)
        case .itemCode: .system(size: 11, design: .monospaced)
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .businessName: 24
        case .invoiceTitle: 34
        case .invoiceNumber, .bodyStrong, .body, .itemTitle: 17
        case .label, .captionStrong, .caption, .itemDetail, .itemCode: 14
        }
    }

    var foregroundColor: Color {
        switch self {
        case .businessName, .invoiceTitle, .bodyStrong, .itemTitle, .captionStrong:
            Color.black
        case .label:
            Color(white: 0.45)
        case .invoiceNumber, .body, .caption, .itemDetail, .itemCode:
            Color(white: 0.35)
        }
    }
}
