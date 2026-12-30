import AppKit
import SwiftUI

/// Says when a field has to forget what was typed: when it shows another entity, or when its
/// editor was saved or cancelled.
struct NumericEditorResetID: Hashable {
    var entityID: UUID
    var generation: Int64
}

/// How a kind of number becomes text and back.
struct NumericFieldFormat<Value: Equatable> {
    let text: (Value, Locale) -> String
    let parse: (String, Locale) -> NumericDraftState<Value>
}

extension NumericFieldFormat where Value == Int64 {
    static var money: NumericFieldFormat {
        NumericFieldFormat(
            text: { MoneyTextFieldFormatter.string(from: $0, locale: $1) },
            parse: { LocaleNumericParser.moneyMinorUnits(from: $0, locale: $1) }
        )
    }
}

extension NumericFieldFormat where Value == Double {
    static var decimal: NumericFieldFormat {
        NumericFieldFormat(
            text: { DecimalTextFieldFormatter.string(from: $0, locale: $1) },
            parse: { LocaleNumericParser.decimal(from: $0, locale: $1) }
        )
    }
}

/// A field for an amount or a quantity.
///
/// The model only ever gets valid values. Until the text is one, the text stays here and the
/// editor is told that this field is not valid, so that it does not save the last valid value as
/// if it were the new one.
struct RuneyNumericTextField<Value: Comparable & ExpressibleByIntegerLiteral>: View {
    @Binding var value: Value
    var format: NumericFieldFormat<Value>
    var validRange: ClosedRange<Value>
    var outOfRangeMessage: String
    var accessibilityLabel: String
    var width: CGFloat?
    var resetID: NumericEditorResetID
    var locale: Locale = .autoupdatingCurrent
    var onValidityChanged: (Bool) -> Void
    var onCommitDraft: () -> Void
    @State private var draft: String?
    @State private var isEditing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            RuneyNumericDraftTextField(
                text: textBinding,
                isEditing: $isEditing,
                modelValueIsZero: value == 0,
                accessibilityLabel: accessibilityLabel,
                onCommit: onCommitDraft
            )
            .frame(width: width, height: 30)

            if !isEditing, case let .invalid(message) = state(of: draft) {
                InlineIssueText(message: message)
            }
        }
        .onChange(of: resetID) { _, _ in
            draft = nil
            reportValidity(of: nil)
        }
        .onAppear {
            reportValidity(of: draft)
        }
    }

    private var textBinding: Binding<String> {
        Binding(
            get: { draft ?? format.text(value, locale) },
            set: { newText in
                draft = newText
                if case let .valid(newValue) = state(of: newText) {
                    value = newValue
                }
                reportValidity(of: newText)
            }
        )
    }

    /// Without a draft the field shows the model value, which can be out of range as well when it
    /// comes from a store that was edited by hand.
    private func state(of draft: String?) -> NumericDraftState<Value> {
        let state = draft.map { format.parse($0, locale) } ?? .valid(value)
        if case let .valid(value) = state, !validRange.contains(value) {
            return .invalid(outOfRangeMessage)
        }
        return state
    }

    private func reportValidity(of draft: String?) {
        if case .valid = state(of: draft) {
            onValidityChanged(true)
        } else {
            onValidityChanged(false)
        }
    }
}

/// The AppKit text field below `RuneyNumericTextField`. SwiftUI's own field does not say when
/// editing ends without a change, and cannot select its text when a person clicks on a zero.
private struct RuneyNumericDraftTextField: NSViewRepresentable {
    @Binding var text: String
    @Binding var isEditing: Bool
    var modelValueIsZero: Bool
    var accessibilityLabel: String
    var onCommit: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let textField = NSTextField()
        textField.bezelStyle = .roundedBezel
        textField.delegate = context.coordinator
        textField.stringValue = text
        textField.setAccessibilityLabel(accessibilityLabel)
        return textField
    }

    func updateNSView(_ textField: NSTextField, context: Context) {
        context.coordinator.parent = self
        textField.setAccessibilityLabel(accessibilityLabel)
        if !context.coordinator.isEditing, textField.stringValue != text {
            textField.stringValue = text
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: RuneyNumericDraftTextField
        var isEditing = false

        init(parent: RuneyNumericDraftTextField) {
            self.parent = parent
        }

        func controlTextDidBeginEditing(_ notification: Notification) {
            isEditing = true
            parent.isEditing = true
            if parent.modelValueIsZero,
               let textField = notification.object as? NSTextField {
                textField.currentEditor()?.selectAll(nil)
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let textField = notification.object as? NSTextField else { return }
            parent.text = textField.stringValue
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            isEditing = false
            parent.isEditing = false
            parent.onCommit()
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            // The first responder is the shared field editor, not this NSTextField. Advance from
            // the control explicitly so Tab cannot select the same numeric field again.
            if commandSelector == #selector(NSResponder.insertTab(_:)) {
                control.window?.selectKeyView(following: control)
                return true
            }
            if commandSelector == #selector(NSResponder.insertBacktab(_:)) {
                control.window?.selectKeyView(preceding: control)
                return true
            }
            return false
        }
    }
}
