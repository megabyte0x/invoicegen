/// The one rule for a currency code, used when a book is saved and in every editor.
public enum CurrencyCode {
    public static let scalarsCount = 3

    /// Three capital letters from A to Z. This does not look the code up in a list, so a new or a
    /// private currency works too.
    public static func isValid(_ value: String) -> Bool {
        let scalars = value.unicodeScalars
        guard scalars.count == scalarsCount else { return false }
        return scalars.allSatisfy { ("A"..."Z").contains($0) }
    }
}
