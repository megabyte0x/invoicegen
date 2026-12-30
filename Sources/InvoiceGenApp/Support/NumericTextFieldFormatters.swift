import Foundation
import InvoiceCore

/// Model values as the text in a field. While a person types, their own text (the draft) stays in
/// the field: replacing "12." with "12.00" under the cursor would make typing impossible.
enum MoneyTextFieldFormatter {
    static func text(
        draft: String?,
        minorUnits: Int64,
        locale: Locale = Locale(identifier: "en_US_POSIX")
    ) -> String {
        draft ?? string(from: minorUnits, locale: locale)
    }

    static func string(
        from minorUnits: Int64,
        locale: Locale = Locale(identifier: "en_US_POSIX")
    ) -> String {
        Money.formatAmount(
            minorUnits: minorUnits,
            decimalSeparator: locale.decimalSeparator ?? "."
        )
    }

    static func minorUnits(
        from text: String,
        locale: Locale = Locale(identifier: "en_US_POSIX")
    ) -> Int64? {
        let state = LocaleNumericParser.moneyMinorUnits(from: text, locale: locale)
        guard case let .valid(minorUnits) = state else { return nil }
        return minorUnits
    }
}

enum DecimalTextFieldFormatter {
    static func text(
        draft: String?,
        value: Double,
        locale: Locale = Locale(identifier: "en_US_POSIX")
    ) -> String {
        draft ?? string(from: value, locale: locale)
    }

    /// The value can come from a store that nobody has validated. It may be larger than any
    /// integer, and `Int64(_:)` would stop the app then.
    static func string(
        from value: Double,
        locale: Locale = Locale(identifier: "en_US_POSIX")
    ) -> String {
        guard value.isFinite else { return "" }
        if let whole = Int64(exactly: value) {
            return String(whole)
        }

        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = LocaleNumericParser.decimalFractionDigitsMax
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    static func value(
        from text: String,
        locale: Locale = Locale(identifier: "en_US_POSIX")
    ) -> Double? {
        let state = LocaleNumericParser.decimal(from: text, locale: locale)
        guard case let .valid(value) = state else { return nil }
        return value
    }
}

enum IntegerTextFieldFormatter {
    static func text(draft: String?, value: Int64) -> String {
        draft ?? string(from: value)
    }

    static func string(from value: Int64) -> String {
        String(value)
    }

    /// `Int64` also reads a leading plus sign, which nobody types into a number of days on
    /// purpose, so only digits after an optional minus count.
    static func value(from text: String) -> Int64? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.hasPrefix("+") else { return nil }
        return Int64(trimmed)
    }
}
