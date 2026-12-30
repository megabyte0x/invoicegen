import SwiftUI

/// Widths of an editor for the width of its window.
enum WorkspaceContentMetrics {
    static let editorWidthMax: CGFloat = 1_180
    /// Left and right padding of a card together. See `RuneyCardModifier`.
    private static let cardPaddingBoth: CGFloat = 32

    static func padding(for availableWidth: CGFloat) -> CGFloat {
        switch max(0, availableWidth) {
        case ..<520: return 12
        case ..<800: return 18
        default: return 24
        }
    }

    static func contentWidth(for availableWidth: CGFloat) -> CGFloat {
        let paddingBoth = padding(for: availableWidth) * 2
        return min(max(0, availableWidth - paddingBoth), editorWidthMax)
    }

    /// The width inside a card, which decides whether fields stand side by side.
    static func fieldRowWidth(for availableWidth: CGFloat) -> CGFloat {
        let paddingBoth = padding(for: availableWidth) * 2
        return max(0, contentWidth(for: availableWidth) - paddingBoth - cardPaddingBoth)
    }
}

extension View {
    func responsiveEditorFrame(availableWidth: CGFloat) -> some View {
        frame(
            width: WorkspaceContentMetrics.contentWidth(for: availableWidth),
            alignment: .topLeading
        )
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
