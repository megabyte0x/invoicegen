import InvoiceCore
import SwiftUI

/// The fields of one line item, in one row where there is room.
struct LineItemEditor: View {
    @Binding var item: InvoiceLineItem
    var isTotalPaused: Bool
    var availableWidth: CGFloat
    var numericInputResetGeneration: Int64
    var focusedField: FocusState<EditorField?>.Binding
    var issueMessage: (EditorField) -> String?
    var touched: (EditorField) -> Void
    var numericValidityChanged: (EditorField, Bool) -> Void

    /// The smallest quantity that can be typed, since the field takes eight decimal places.
    private static let quantityMin = 0.00000001

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AdaptiveFieldRow(availableWidth: availableWidth, spacing: 12) {
                titleField
                taxCodeField
                quantityField
                unitPriceField
                taxRateField
                totalField
            }

            detailsField
        }
        .padding(.vertical, 5)
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Title")
            TextField("", text: $item.title)
                .accessibilityLabel("Line item title")
                .runeyFieldInput()
                .focused(focusedField, equals: .lineItemTitle(item.id))
            if let issue = issueMessage(.lineItemTitle(item.id)) {
                InlineIssueText(message: issue)
            }
        }
    }

    private var taxCodeField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Code")
            TextField("e.g. HSN/SAC", text: $item.taxCode)
                .accessibilityLabel("Line item tax code")
                .runeyFieldInput()
        }
    }

    private var quantityField: some View {
        amountField(
            .lineItemQuantity(item.id),
            label: "Qty",
            accessibilityLabel: "Line item quantity",
            value: $item.quantity,
            format: .decimal,
            validRange: Self.quantityMin...Limits.quantityMax,
            width: 60
        )
    }

    private var unitPriceField: some View {
        amountField(
            .lineItemUnitPrice(item.id),
            label: "Unit Price",
            accessibilityLabel: "Line item unit price",
            value: $item.unitPriceMinorUnits,
            format: .money,
            validRange: Limits.moneyMinorUnits,
            width: 84
        )
    }

    private var taxRateField: some View {
        amountField(
            .lineItemTaxRate(item.id),
            label: "Tax %",
            accessibilityLabel: "Line item tax rate percent",
            value: $item.taxRatePercent,
            format: .decimal,
            validRange: Limits.taxRatePercent,
            width: 56
        )
    }

    private func amountField<Value: Comparable & ExpressibleByIntegerLiteral>(
        _ field: EditorField,
        label: String,
        accessibilityLabel: String,
        value: Binding<Value>,
        format: NumericFieldFormat<Value>,
        validRange: ClosedRange<Value>,
        width: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: label)
            RuneyNumericTextField(
                value: value,
                format: format,
                validRange: validRange,
                outOfRangeMessage: field.inputInvalidMessage ?? "",
                accessibilityLabel: accessibilityLabel,
                width: width,
                resetID: NumericEditorResetID(
                    entityID: item.id,
                    generation: numericInputResetGeneration
                ),
                onValidityChanged: { numericValidityChanged(field, $0) },
                onCommitDraft: { touched(field) }
            )
            .focused(focusedField, equals: field)
            if let issue = issueMessage(field) {
                InlineIssueText(message: issue)
            }
        }
    }

    private var totalField: some View {
        VStack(alignment: .trailing, spacing: 6) {
            RuneyFormLabel(title: "Total")
            if isTotalPaused {
                Text("—")
                    .foregroundStyle(Color.runeyMuted)
                    .frame(height: 28, alignment: .trailing)
            } else {
                Text(Money.formatAmount(minorUnits: item.totalMinorUnits))
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                    .foregroundStyle(Color.runeyPrimary)
                    .frame(height: 28, alignment: .trailing)
            }
        }
    }

    private var detailsField: some View {
        VStack(alignment: .leading, spacing: 6) {
            RuneyFormLabel(title: "Item Details")
            RuneyMultilineEditor(
                text: $item.details,
                minHeight: 52,
                accessibilityLabel: "Line item details"
            )
        }
    }
}
