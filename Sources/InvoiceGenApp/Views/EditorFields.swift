import SwiftUI

/// The sentence below a field that says what is wrong with it.
struct InlineIssueText: View {
    var message: String

    var body: some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(Color.runeyDestructive)
    }
}

/// A label, a text field and, when there is one, the issue. Fields that can have an issue name it
/// with `field`, so that the editor can move the focus here.
struct EditorTextField: View {
    var label: String
    @Binding var text: String
    var field: EditorField?
    var focusedField: FocusState<EditorField?>.Binding
    var issue: String?

    init(
        _ label: String,
        text: Binding<String>,
        field: EditorField? = nil,
        focusedField: FocusState<EditorField?>.Binding,
        issue: String? = nil
    ) {
        self.label = label
        self._text = text
        self.field = field
        self.focusedField = focusedField
        self.issue = issue
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: label)
            if let field {
                input.focused(focusedField, equals: field)
            } else {
                input
            }
            if let issue {
                InlineIssueText(message: issue)
            }
        }
    }

    private var input: some View {
        TextField("", text: $text)
            .accessibilityLabel(label)
            .runeyFieldInput()
    }
}

struct EditorMultilineField: View {
    var label: String
    @Binding var text: String

    init(_ label: String, text: Binding<String>) {
        self.label = label
        self._text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: label)
            RuneyMultilineEditor(text: $text, accessibilityLabel: label)
        }
    }
}

/// The last card of an editor. It only asks: the editor shows an alert before it deletes.
struct DeleteEntityCard: View {
    var title: String
    var action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(role: .destructive, action: action) {
                Label(title, systemImage: "trash.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(RuneyButtonStyle(variant: .destructive))
        }
        .runeyCard()
    }
}

/// Leads back to the invoice that the person was editing before they looked something up here.
struct ReturnToInvoiceButton: View {
    var invoiceNumber: String
    var isDisabled = false
    var disabledHelp = ""
    var action: () -> Void

    var body: some View {
        Button("Return to \(invoiceNumber)", action: action)
            .buttonStyle(RuneyButtonStyle())
            .disabled(isDisabled)
            .help(isDisabled ? disabledHelp : "")
    }
}
