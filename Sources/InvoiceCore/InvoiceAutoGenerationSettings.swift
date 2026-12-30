import Foundation

/// When an invoice makes copies of itself, for work that is billed again and again.
public struct InvoiceAutoGenerationSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var intervalDays: Int64
    public var nextGenerationDate: Date

    public static let disabled = InvoiceAutoGenerationSettings()

    private static let intervalDaysDefault: Int64 = 30
    private static let secondsPerDay: Int64 = 86_400

    private enum CodingKeys: String, CodingKey {
        case isEnabled
        case intervalDays
        /// Read from old stores and never written.
        case intervalSeconds
        case nextGenerationDate
    }

    public init(
        isEnabled: Bool = false,
        intervalDays: Int64 = 30,
        nextGenerationDate: Date = Date(timeIntervalSince1970: 0)
    ) {
        self.isEnabled = isEnabled
        self.intervalDays = Self.normalizedIntervalDays(intervalDays)
        self.nextGenerationDate = nextGenerationDate
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            isEnabled: try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false,
            intervalDays: try Self.intervalDays(from: container),
            nextGenerationDate: try container.decodeIfPresent(
                Date.self,
                forKey: .nextGenerationDate
            ) ?? Date(timeIntervalSince1970: 0)
        )
        precondition(Limits.autoGenerationIntervalDays.contains(intervalDays))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encode(intervalDays, forKey: .intervalDays)
        try container.encode(nextGenerationDate, forKey: .nextGenerationDate)
    }

    /// Moves an interval into the supported range. The command line tool does the same.
    public static func normalizedIntervalDays(_ days: Int64) -> Int64 {
        let atLeastMin = max(Limits.autoGenerationIntervalDaysMin, days)
        return min(atLeastMin, Limits.autoGenerationIntervalDaysMax)
    }

    public static func nextGenerationDate(
        intervalDays: Int64,
        from date: Date = Date(),
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> Date {
        let days = normalizedIntervalDays(intervalDays)
        precondition(Limits.autoGenerationIntervalDays.contains(days))
        return calendar.date(byAdding: .day, value: Int(days), to: date)
            ?? date.addingTimeInterval(TimeInterval(days * secondsPerDay))
    }

    private static func intervalDays(
        from container: KeyedDecodingContainer<CodingKeys>
    ) throws -> Int64 {
        if let days = try container.decodeIfPresent(Int64.self, forKey: .intervalDays) {
            return days
        }
        if let seconds = try container.decodeIfPresent(Int64.self, forKey: .intervalSeconds) {
            return daysRoundedUp(legacySeconds: seconds)
        }
        return intervalDaysDefault
    }

    /// Rounds up, so that an old interval of a few seconds becomes a day and not nothing.
    private static func daysRoundedUp(legacySeconds seconds: Int64) -> Int64 {
        let secondsMax = Limits.autoGenerationIntervalDaysMax * secondsPerDay
        let secondsInRange = min(max(1, seconds), secondsMax)
        let days = (secondsInRange + secondsPerDay - 1) / secondsPerDay
        precondition(Limits.autoGenerationIntervalDays.contains(days))
        return days
    }
}
