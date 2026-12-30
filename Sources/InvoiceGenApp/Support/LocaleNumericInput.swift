import Foundation
import InvoiceCore

/// What the text in a number field means while a person is still typing it.
enum NumericDraftState<Value: Equatable>: Equatable {
    case empty
    /// The start of a number, such as "-" or "12.". It is not wrong, so there is no message.
    case partial
    case valid(Value)
    case invalid(String)
}

/// Reads typed numbers with the decimal separator of the Mac's region.
///
/// Grouping separators are refused and not skipped. "12,34" is twelve and a bit in one region and
/// one thousand two hundred and thirty-four in a parser that drops commas, and an invoice that is
/// wrong by a factor of a hundred is worse than one that asks again.
enum LocaleNumericParser {
    static let decimalFractionDigitsMax = 8
    static let moneyPrecisionMessage = "Enter no more than two decimal places."
    static let decimalPrecisionMessage = "Enter no more than eight decimal places."

    private enum ParsedComponents {
        case empty
        case partial
        case number(isNegative: Bool, wholeDigits: String, fractionDigits: String)
        case invalid
    }

    static func moneyMinorUnits(
        from text: String,
        locale: Locale = .autoupdatingCurrent
    ) -> NumericDraftState<Int64> {
        switch parsedComponents(from: text, locale: locale) {
        case .empty:
            return .empty
        case .partial:
            return .partial
        case .invalid:
            return .invalid(invalidNumberMessage(locale: locale))
        case let .number(isNegative, wholeDigits, fractionDigits):
            guard fractionDigits.count <= MinorUnitDigits.fractionDigitsMax else {
                return .invalid(moneyPrecisionMessage)
            }
            guard let minorUnits = MinorUnitDigits.minorUnits(
                isNegative: isNegative,
                wholeDigits: wholeDigits,
                fractionDigits: fractionDigits
            ) else {
                return .invalid(invalidNumberMessage(locale: locale))
            }
            return .valid(minorUnits)
        }
    }

    static func decimal(
        from text: String,
        locale: Locale = .autoupdatingCurrent
    ) -> NumericDraftState<Double> {
        switch parsedComponents(from: text, locale: locale) {
        case .empty:
            return .empty
        case .partial:
            return .partial
        case .invalid:
            return .invalid(invalidNumberMessage(locale: locale))
        case let .number(isNegative, wholeDigits, fractionDigits):
            guard fractionDigits.count <= decimalFractionDigitsMax else {
                return .invalid(decimalPrecisionMessage)
            }
            let sign = isNegative ? "-" : ""
            let fraction = fractionDigits.isEmpty ? "" : "." + fractionDigits
            guard let value = Double(sign + wholeDigits + fraction), value.isFinite else {
                return .invalid(invalidNumberMessage(locale: locale))
            }
            return .valid(value)
        }
    }

    static func invalidNumberMessage(locale: Locale) -> String {
        "Enter a number using \(decimalSeparator(of: locale)) as the decimal separator "
            + "and no grouping separators."
    }

    private static func parsedComponents(
        from text: String,
        locale: Locale
    ) -> ParsedComponents {
        guard !text.isEmpty else { return .empty }
        let separator = decimalSeparator(of: locale)
        guard separator.count == 1 else { return .invalid }

        let isNegative = text.hasPrefix("-")
        let unsigned = isNegative ? String(text.dropFirst()) : text
        guard !unsigned.isEmpty else { return .partial }

        let parts = unsigned.components(separatedBy: separator)
        guard parts.count <= 2 else { return .invalid }
        guard parts.allSatisfy({ $0.allSatisfy(MinorUnitDigits.isDigit) }) else {
            return .invalid
        }
        if parts.count == 2, parts[1].isEmpty {
            return .partial
        }

        precondition(!parts[0].isEmpty || parts.count == 2, "text without a separator has digits")
        return .number(
            isNegative: isNegative,
            wholeDigits: parts[0].isEmpty ? "0" : parts[0],
            fractionDigits: parts.count == 2 ? parts[1] : ""
        )
    }

    private static func decimalSeparator(of locale: Locale) -> String {
        locale.decimalSeparator ?? "."
    }
}
