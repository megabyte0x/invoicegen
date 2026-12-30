import Foundation

public enum QuantityFormatting {
    /// Writes a quantity or a tax rate: whole numbers without decimals, others with two.
    ///
    /// The value can come from a store that has not been validated, so it may be larger than any
    /// integer. `Int64(exactly:)` says so, where `Int64(_:)` stops the app.
    public static func text(for value: Double) -> String {
        if let whole = Int64(exactly: value) {
            return String(whole)
        }
        let isWhole = value.isFinite && value.rounded() == value
        return String(format: isWhole ? "%.0f" : "%.2f", value)
    }
}
