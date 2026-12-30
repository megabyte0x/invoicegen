import InvoiceCore
import SwiftUI

/// Whether, and how often, the invoice makes a copy of itself.
struct AutomaticGenerationCard: View {
    @EnvironmentObject private var model: AppModel
    @Binding var invoice: Invoice
    /// The text in the interval field while it is typed. The editor owns it, because leaving the
    /// field and saving both end it.
    @Binding var intervalDraft: String?
    var issue: String?
    var focusedField: FocusState<EditorField?>.Binding
    var onSubmitInterval: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Automatic Generation")
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)

            Toggle("Generate invoice copies", isOn: isEnabledBinding)
                .toggleStyle(.switch)

            if invoice.autoGeneration.isEnabled {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                    GridRow {
                        intervalField
                        nextDate
                    }
                }
            }
        }
        .runeyCard()
    }

    private var intervalField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Interval")
            HStack(spacing: 8) {
                TextField("", text: intervalTextBinding)
                    .accessibilityLabel("Automatic generation interval in days")
                    .font(.system(.body, design: .monospaced))
                    .multilineTextAlignment(.trailing)
                    .runeyFieldInput(width: 72)
                    .focused(focusedField, equals: .automaticGenerationInterval)
                    .onSubmit(onSubmitInterval)

                Text("days")
                    .foregroundStyle(Color.runeyPrimary)
            }
            .frame(height: 30)

            if let issue {
                InlineIssueText(message: issue)
            }
        }
    }

    private var nextDate: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Next Date")
            Text(DateFormatting.dateTime.string(from: invoice.autoGeneration.nextGenerationDate))
                .foregroundStyle(Color.runeyPrimary)
                .frame(height: 30, alignment: .center)
        }
    }

    private var isEnabledBinding: Binding<Bool> {
        Binding(
            get: { invoice.autoGeneration.isEnabled },
            set: { isEnabled in
                invoice.autoGeneration.setEnabled(isEnabled, now: Date())
                if !isEnabled {
                    intervalDraft = nil
                    model.clearTransientEditorInputIssue(for: .automaticGenerationInterval)
                }
            }
        )
    }

    private var intervalTextBinding: Binding<String> {
        Binding(
            get: {
                intervalDraft ?? InvoiceAutoGenerationIntervalInput.text(
                    for: invoice.autoGeneration.intervalDays
                )
            },
            set: { text in
                intervalDraft = text
                let intervalDays = InvoiceAutoGenerationIntervalInput.intervalDays(from: text)
                model.updateTransientEditorInputValidity(
                    field: .automaticGenerationInterval,
                    isValid: intervalDays != nil
                )
                if let intervalDays {
                    invoice.autoGeneration.setIntervalDays(intervalDays, now: Date())
                }
            }
        )
    }
}
