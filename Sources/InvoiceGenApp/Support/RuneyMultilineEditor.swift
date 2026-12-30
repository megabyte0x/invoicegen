import AppKit
import SwiftUI

/// A text box for several lines. Tab moves to the next field, as it does everywhere else in the
/// form. Option-Tab still types a tab.
struct RuneyMultilineEditor: View {
    @Binding var text: String
    var minHeight: CGFloat = 72
    var accessibilityLabel: String

    var body: some View {
        TextEditor(text: $text)
            .accessibilityLabel(accessibilityLabel)
            .font(.body)
            .scrollContentBackground(.hidden)
            .frame(minHeight: minHeight)
            .padding(4)
            .background(
                Color(nsColor: .textBackgroundColor),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .runeyBorder(cornerRadius: 6, opacity: 0.75)
            .onKeyPress(action: moveFocus(on:))
    }

    private func moveFocus(on press: KeyPress) -> KeyPress.Result {
        guard press.key == .tab else { return .ignored }
        guard !press.modifiers.contains(.option) else { return .ignored }

        if press.modifiers.contains(.shift) {
            NSApp.keyWindow?.selectPreviousKeyView(nil)
        } else {
            NSApp.keyWindow?.selectNextKeyView(nil)
        }
        return .handled
    }
}
