import Foundation

/// Work for a client that invoices can be grouped by.
public struct Project: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var clientId: UUID?
    public var name: String
    public var summary: String
    public var hourlyRateMinorUnits: Int64
    public var currencyCode: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        clientId: UUID? = nil,
        name: String,
        summary: String = "",
        hourlyRateMinorUnits: Int64 = 0,
        currencyCode: String = "USD",
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.clientId = clientId
        self.name = name
        self.summary = summary
        self.hourlyRateMinorUnits = hourlyRateMinorUnits
        self.currencyCode = currencyCode
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
