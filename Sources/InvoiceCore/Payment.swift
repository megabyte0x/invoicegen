import Foundation

/// Money that came in for one invoice.
public struct Payment: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var amountMinorUnits: Int64
    public var paidAt: Date
    public var reference: String
    public var notes: String

    public init(
        id: UUID = UUID(),
        amountMinorUnits: Int64,
        paidAt: Date = Date(),
        reference: String = "",
        notes: String = ""
    ) {
        self.id = id
        self.amountMinorUnits = amountMinorUnits
        self.paidAt = paidAt
        self.reference = reference
        self.notes = notes
    }
}
