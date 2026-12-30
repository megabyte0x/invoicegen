import Foundation

/// Invoice numbers have the form INV-2026-0001: a fixed prefix, the year, and a sequence.
public extension InvoiceBook {
    private static let sequenceDigitsMin = 4

    /// Proposes the number after the highest one of the year. People may type any number they
    /// like, so the numbers in the book are data from outside: some do not follow the form, and
    /// one can end in the largest integer there is.
    func nextInvoiceNumber(date: Date = Date()) -> String {
        let year = Calendar(identifier: .gregorian).component(.year, from: date)
        let prefix = "INV-\(year)-"
        let sequences = invoiceSequences(prefix: prefix)
        let sequence = Self.sequenceNext(after: sequences)

        let number = prefix + Self.sequenceText(sequence)
        let numberKey = Invoice.numberKey(number)
        precondition(
            invoices.allSatisfy { Invoice.numberKey($0.number) != numberKey },
            "a proposed number is always free"
        )
        return number
    }

    /// Compares keys and not text, because " inv-2026-0007" takes the same number as
    /// "INV-2026-0007" when the book is saved.
    private func invoiceSequences(prefix: String) -> Set<Int64> {
        let prefixKey = Invoice.numberKey(prefix)
        precondition(!prefixKey.isEmpty)
        let sequences = invoices.compactMap { invoice -> Int64? in
            let numberKey = Invoice.numberKey(invoice.number)
            guard numberKey.hasPrefix(prefixKey) else { return nil }
            guard let sequence = Int64(numberKey.dropFirst(prefixKey.count)) else { return nil }
            return sequence >= 0 ? sequence : nil
        }
        return Set(sequences)
    }

    private static func sequenceNext(after sequences: Set<Int64>) -> Int64 {
        let last = sequences.max() ?? 0
        if last < Int64.max {
            return last + 1
        }
        // There is nothing after the largest integer, so take the first gap. Among one more
        // candidate than there are sequences, one is free.
        let candidates = 1...Int64(sequences.count + 1)
        guard let free = candidates.first(where: { !sequences.contains($0) }) else {
            preconditionFailure("a set cannot contain more numbers than it has members")
        }
        return free
    }

    private static func sequenceText(_ sequence: Int64) -> String {
        precondition(sequence > 0)
        let digits = String(sequence)
        let zeros = String(repeating: "0", count: max(0, sequenceDigitsMin - digits.count))
        return zeros + digits
    }
}
