/// Arithmetic on money, which is a count of minor units such as cents.
///
/// A result that does not fit is `nil`. It never wraps around or stops the app, because the
/// operands can come straight out of a file that nobody has checked yet.
public enum MinorUnitArithmetic {
    /// Rounds half away from zero, as people do with cents.
    public static func roundedProduct(_ minorUnits: Int64, by multiplier: Double) -> Int64? {
        let product = (Double(minorUnits) * multiplier).rounded(.toNearestOrAwayFromZero)
        // Returns nil for a value outside of Int64, for infinity and for not-a-number.
        return Int64(exactly: product)
    }

    public static func sum<Values: Sequence>(
        _ values: Values
    ) -> Int64? where Values.Element == Int64 {
        var total: Int64 = 0
        for value in values {
            guard let next = adding(total, value) else { return nil }
            total = next
        }
        return total
    }

    /// One amount that could not be calculated makes the sum unknown. Leaving it out would give a
    /// total that looks right and is too small.
    public static func sum<Values: Sequence>(
        _ values: Values
    ) -> Int64? where Values.Element == Int64? {
        var total: Int64 = 0
        for value in values {
            guard let value else { return nil }
            guard let next = adding(total, value) else { return nil }
            total = next
        }
        return total
    }

    public static func adding(_ augend: Int64, _ addend: Int64) -> Int64? {
        let result = augend.addingReportingOverflow(addend)
        return result.overflow ? nil : result.partialValue
    }

    public static func subtracting(_ subtrahend: Int64, from minuend: Int64) -> Int64? {
        let result = minuend.subtractingReportingOverflow(subtrahend)
        return result.overflow ? nil : result.partialValue
    }
}
