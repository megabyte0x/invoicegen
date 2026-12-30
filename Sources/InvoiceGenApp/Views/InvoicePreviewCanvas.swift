import SwiftUI

enum PreviewScaleMode: String, CaseIterable, Identifiable {
    case fitWidth
    case actualSize

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fitWidth: return "Fit Width"
        case .actualSize: return "Actual Size"
        }
    }
}

enum PreviewScalePolicy {
    static let pageWidth = InvoiceDocument.pageSize.width
    /// Left and right margin together.
    static let horizontalMargin: CGFloat = 48
    /// Top and bottom margin together.
    static let verticalMargin: CGFloat = 32
    static let pageSpacing: CGFloat = 20

    static func scale(mode: PreviewScaleMode, availableWidth: CGFloat) -> CGFloat {
        switch mode {
        case .fitWidth: return fitScale(availableWidth: availableWidth)
        case .actualSize: return 1
        }
    }

    /// Never larger than the real size, which would only make the text blurry.
    static func fitScale(availableWidth: CGFloat) -> CGFloat {
        let usableWidth = max(0, availableWidth - horizontalMargin)
        return min(1, usableWidth / pageWidth)
    }

    /// The size of all pages below each other, before scaling.
    static func contentSize(pagesCount: Int) -> CGSize {
        precondition(pagesCount > 0, "a document has at least one page")
        let pages = CGFloat(pagesCount)
        return CGSize(
            width: pageWidth,
            height: pages * InvoiceDocument.pageSize.height + (pages - 1) * pageSpacing
        )
    }
}

struct InvoicePreviewCanvas: View {
    var document: InvoiceDocument
    @Binding var scaleMode: PreviewScaleMode

    var body: some View {
        GeometryReader { geometry in
            let viewportWidth = max(0, geometry.size.width)
            let viewportHeight = max(0, geometry.size.height)
            let scale = PreviewScalePolicy.scale(mode: scaleMode, availableWidth: viewportWidth)
            let size = PreviewScalePolicy.contentSize(pagesCount: document.pages.count)
            let scaledSize = CGSize(width: size.width * scale, height: size.height * scale)

            ScrollView([.horizontal, .vertical]) {
                pageStack
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                    .scaleEffect(scale, anchor: .topLeading)
                    // Scaling changes the picture and not the layout, so tell the scroll view.
                    .frame(
                        width: scaledSize.width,
                        height: scaledSize.height,
                        alignment: .topLeading
                    )
                    .padding(.horizontal, PreviewScalePolicy.horizontalMargin / 2)
                    .padding(.vertical, PreviewScalePolicy.verticalMargin / 2)
                    .frame(
                        minWidth: max(
                            viewportWidth,
                            scaledSize.width + PreviewScalePolicy.horizontalMargin
                        ),
                        minHeight: max(
                            viewportHeight,
                            scaledSize.height + PreviewScalePolicy.verticalMargin
                        ),
                        alignment: .topLeading
                    )
            }
            .scrollIndicators(.visible)
            .defaultScrollAnchor(.topLeading)
        }
    }

    private var pageStack: some View {
        VStack(spacing: PreviewScalePolicy.pageSpacing) {
            ForEach(document.pages) { page in
                InvoiceDocumentPageView(page: page)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .runeyBorder(cornerRadius: 8, opacity: 0.75)
                    .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
            }
        }
    }
}
