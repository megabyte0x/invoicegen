import InvoiceCore
import SwiftUI

struct BusinessProfileCard: View {
    @EnvironmentObject private var model: AppModel
    @Binding var profile: BusinessProfile
    @Binding var paymentTermsDraft: String?
    var availableWidth: CGFloat
    var inputResetGeneration: Int64
    var focusedField: FocusState<EditorField?>.Binding
    var issueMessage: (EditorField) -> String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Business Profile")
                .font(.headline)
                .foregroundStyle(Color.runeyPrimary)

            VStack(alignment: .leading, spacing: 14) {
                AdaptiveFieldRow(availableWidth: availableWidth) {
                    EditorTextField(
                        "Business Name",
                        text: $profile.name,
                        focusedField: focusedField
                    )
                    EditorTextField(
                        "Billing Email Address",
                        text: $profile.email,
                        focusedField: focusedField
                    )
                }

                AdaptiveFieldRow(availableWidth: availableWidth) {
                    EditorTextField(
                        "Tax Identifier (e.g. VAT / EIN)",
                        text: $profile.taxIdentifier,
                        focusedField: focusedField
                    )
                    EditorTextField(
                        "Currency Code (e.g. USD / EUR)",
                        text: $profile.currencyCode,
                        field: .businessCurrency,
                        focusedField: focusedField,
                        issue: issueMessage(.businessCurrency)
                    )
                }

                AdaptiveFieldRow(availableWidth: availableWidth) {
                    EditorMultilineField("Business Address", text: $profile.address)
                    paymentTermsField
                }
            }
        }
        .runeyCard()
    }

    private var paymentTermsField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Payment Terms (Due Date Offset)")

            HStack(spacing: 8) {
                Text("Net")
                    .font(.body)
                    .foregroundStyle(Color.runeyPrimary)

                RuneyIntegerTextField(
                    value: $profile.paymentTermsDays,
                    draft: $paymentTermsDraft,
                    validRange: Limits.paymentTermsDays,
                    width: 56,
                    resetGeneration: inputResetGeneration,
                    accessibilityLabel: "Payment terms in days",
                    onValidityChange: { isValid in
                        model.updateTransientEditorInputValidity(
                            field: .paymentTermsDays,
                            isValid: isValid
                        )
                    }
                )
                .font(.system(.body, design: .monospaced))
                .multilineTextAlignment(.trailing)
                .focused(focusedField, equals: .paymentTermsDays)

                Text("Days")
                    .font(.body)
                    .foregroundStyle(Color.runeyPrimary)
            }
            .frame(height: 30)

            if let issue = paymentTermsIssue {
                InlineIssueText(message: issue)
            }
        }
    }

    /// Text that is not a number of days says so at once, because the value next to "Net" is then
    /// not the one that would be saved.
    private var paymentTermsIssue: String? {
        model.transientEditorInputIssue(for: .paymentTermsDays)?.message
            ?? issueMessage(.paymentTermsDays)
    }
}
