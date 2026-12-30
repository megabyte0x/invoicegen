import Foundation

public enum MoneyError: Error, LocalizedError {
    case invalidAmount(String)

    public var errorDescription: String? {
        switch self {
        case .invalidAmount(let value):
            return "Invalid amount: \(value)"
        }
    }
}

/// Money as text, and text as money. An amount is a count of minor units, such as cents, so that
/// nothing is ever lost to a fraction that a floating-point number cannot hold.
public enum Money {
    public static let minorUnitsPerMajorUnit: UInt64 = 100

    /// Reads the format that `format` writes, without the currency: "1,234.50" is 123450. Commas
    /// may separate thousands. The command line tool reads amounts in the same way, on every Mac.
    public static func parseMinorUnits(_ text: String) throws -> Int64 {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
        let isNegative = trimmed.hasPrefix("-")
        let parts = trimmed.dropFirst(isNegative ? 1 : 0)
            .split(separator: ".", omittingEmptySubsequences: false)

        guard parts.count <= 2 else { throw MoneyError.invalidAmount(text) }
        guard let wholeDigits = parts.first, !wholeDigits.isEmpty else {
            throw MoneyError.invalidAmount(text)
        }
        guard let minorUnits = MinorUnitDigits.minorUnits(
            isNegative: isNegative,
            wholeDigits: String(wholeDigits),
            fractionDigits: parts.count == 2 ? String(parts[1]) : ""
        ) else {
            throw MoneyError.invalidAmount(text)
        }
        return minorUnits
    }

    public static func format(minorUnits: Int64, currencyCode: String) -> String {
        "\(currencyCode) \(formatAmount(minorUnits: minorUnits))"
    }

    /// The amount alone, for places where the currency stands next to it once.
    public static func formatAmount(
        minorUnits: Int64,
        decimalSeparator: String = "."
    ) -> String {
        let sign = minorUnits < 0 ? "-" : ""
        // The magnitude of the smallest Int64 does not fit into an Int64.
        let magnitude = minorUnits.magnitude
        let whole = magnitude / minorUnitsPerMajorUnit
        let fraction = magnitude % minorUnitsPerMajorUnit
        precondition(fraction < 100, "two digits are enough")
        let fractionText = fraction < 10 ? "0\(fraction)" : "\(fraction)"
        return "\(sign)\(whole)\(decimalSeparator)\(fractionText)"
    }
}

/// Digits to minor units, with every step checked. The parser for typed text in the app shares it.
public enum MinorUnitDigits {
    public static let fractionDigitsMax = 2

    /// `nil` for anything but digits, for more than two decimal places and for an amount that does
    /// not fit. The text comes from a person, so none of these is a programming error.
    public static func minorUnits(
        isNegative: Bool,
        wholeDigits: String,
        fractionDigits: String
    ) -> Int64? {
        guard fractionDigits.count <= fractionDigitsMax else { return nil }
        let zerosCount = fractionDigitsMax - fractionDigits.count
        let digits = wholeDigits + fractionDigits + String(repeating: "0", count: zerosCount)
        guard digits.allSatisfy(isDigit) else { return nil }

        // Reading the digits together with their sign covers the smallest Int64, which has no
        // positive counterpart.
        return Int64(isNegative ? "-" + digits : digits)
    }

    /// Only 0 to 9. Other scripts have digits as well, and `Int64` does not read them.
    public static func isDigit(_ character: Character) -> Bool {
        ("0"..."9").contains(character) && character.isASCII
    }
}
