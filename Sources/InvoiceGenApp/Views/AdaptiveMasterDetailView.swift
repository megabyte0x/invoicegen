import SwiftUI

/// How a list and the editor of its selected entity share the window.
enum MasterDetailPresentation: Equatable {
    case list
    case detail
    case split
}

enum InvoiceEditorPresentation: Equatable, Hashable {
    case edit
    case preview
    case sideBySide
}

/// From which width on things stand next to each other. Below, one of them has the window alone,
/// because two that are both too narrow are worse than one.
enum WorkspaceLayoutPolicy {
    static let masterDetailSplitWidthMin: CGFloat = 1_400
    static let editorSideBySideWidthMin: CGFloat = 1_120
    static let fieldRowHorizontalWidthMin: CGFloat = 700

    static func masterDetail(width: CGFloat, hasDetail: Bool) -> MasterDetailPresentation {
        if width >= masterDetailSplitWidthMin { return .split }
        return hasDetail ? .detail : .list
    }

    static func invoiceEditor(
        width: CGFloat,
        requested: InvoiceEditorPresentation
    ) -> InvoiceEditorPresentation {
        if width >= editorSideBySideWidthMin { return .sideBySide }
        return requested == .preview ? .preview : .edit
    }
}

/// A list and its detail, side by side in a wide window and one at a time in a narrow one.
struct AdaptiveMasterDetailView<ListContent: View, DetailContent: View>: View {
    var hasDetail: Bool
    var back: () -> Void

    private let list: ListContent
    private let detail: DetailContent

    init(
        hasDetail: Bool,
        back: @escaping () -> Void,
        @ViewBuilder list: () -> ListContent,
        @ViewBuilder detail: () -> DetailContent
    ) {
        self.hasDetail = hasDetail
        self.back = back
        self.list = list()
        self.detail = detail()
    }

    var body: some View {
        GeometryReader { proxy in
            let safeWidth = max(0, proxy.size.width)
            let presentation = WorkspaceLayoutPolicy.masterDetail(
                width: safeWidth,
                hasDetail: hasDetail
            )

            content(for: presentation, width: safeWidth)
        }
    }

    @ViewBuilder
    private func content(
        for presentation: MasterDetailPresentation,
        width: CGFloat
    ) -> some View {
        switch presentation {
        case .split:
            HSplitView {
                list.frame(
                    minWidth: 240,
                    idealWidth: min(320, width * 0.28),
                    maxWidth: min(360, width * 0.34)
                )
                detail.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .list:
            list.frame(maxWidth: .infinity, maxHeight: .infinity)
        case .detail:
            VStack(spacing: 0) {
                compactBackBar
                Divider()
                detail.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var compactBackBar: some View {
        HStack {
            Button(action: back) {
                Label("Back", systemImage: "chevron.left")
            }
            .buttonStyle(.borderless)

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

/// Fields in one row where they fit, and below each other where they do not.
struct AdaptiveFieldRow<Content: View>: View {
    var availableWidth: CGFloat
    var spacing: CGFloat

    private let content: Content

    init(
        availableWidth: CGFloat,
        spacing: CGFloat = 16,
        @ViewBuilder content: () -> Content
    ) {
        self.availableWidth = availableWidth
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        Group {
            if availableWidth < WorkspaceLayoutPolicy.fieldRowHorizontalWidthMin {
                VStack(alignment: .leading, spacing: spacing) {
                    content
                }
            } else {
                HStack(alignment: .top, spacing: spacing) {
                    content
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
