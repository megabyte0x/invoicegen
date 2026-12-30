import SwiftUI

/// A field for a whole number. The draft belongs to the editor, because a half-typed number counts
/// as an unsaved change there.
struct RuneyIntegerTextField: View {
    @Binding var value: Int64
    @Binding var draft: String?
    var validRange: ClosedRange<Int64>
    var width: CGFloat?
    var resetGeneration: Int64
    var accessibilityLabel: String
    var onValidityChange: (Bool) -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("", text: textBinding)
            .accessibilityLabel(accessibilityLabel)
            .runeyFieldInput(width: width)
            .focused($isFocused)
            .onSubmit {
                clearDraftIfValid()
            }
            .onChange(of: isFocused) { _, newValue in
                if !newValue {
                    clearDraftIfValid()
                }
            }
            .onChange(of: resetGeneration) { _, _ in
                draft = nil
            }
    }

    private var textBinding: Binding<String> {
        Binding(
            get: { IntegerTextFieldFormatter.text(draft: draft, value: value) },
            set: { newText in
                draft = newText
                guard let newValue = validValue(from: newText) else {
                    onValidityChange(false)
                    return
                }
                value = newValue
                onValidityChange(true)
            }
        )
    }

    private func clearDraftIfValid() {
        guard let draft else { return }
        if validValue(from: draft) != nil {
            self.draft = nil
        }
    }

    private func validValue(from text: String) -> Int64? {
        guard let value = IntegerTextFieldFormatter.value(from: text) else { return nil }
        return validRange.contains(value) ? value : nil
    }
}
