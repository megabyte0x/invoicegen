import Foundation
import InvoiceCore

enum InvoiceAutoGenerationIntervalInput {
    /// `nil` while the text is not a number of days. A number above the limit becomes the limit.
    static func intervalDays(from text: String) -> Int64? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let days = Int64(trimmed), days > 0 else { return nil }
        return InvoiceAutoGenerationSettings.normalizedIntervalDays(days)
    }

    static func text(for intervalDays: Int64) -> String {
        String(InvoiceAutoGenerationSettings.normalizedIntervalDays(intervalDays))
    }
}

extension InvoiceAutoGenerationSettings {
    /// Switching generation on starts the wait now. Without that, a date from the past would make
    /// a copy at once for every period since.
    mutating func setEnabled(_ enabled: Bool, now: Date) {
        intervalDays = Self.normalizedIntervalDays(intervalDays)
        if enabled {
            let waitsAlready = isEnabled && nextGenerationDate > now
            if !waitsAlready {
                nextGenerationDate = Self.nextGenerationDate(intervalDays: intervalDays, from: now)
            }
        }
        isEnabled = enabled
    }

    mutating func setIntervalDays(_ days: Int64, now: Date) {
        precondition(Limits.autoGenerationIntervalDays.contains(days))
        intervalDays = days
        if isEnabled {
            nextGenerationDate = Self.nextGenerationDate(intervalDays: days, from: now)
        }
    }
}
