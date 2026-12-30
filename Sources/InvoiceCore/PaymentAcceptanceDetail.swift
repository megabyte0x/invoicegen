import Foundation

/// The raw values are in people's store files, so they never change.
public enum PaymentAcceptanceKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case bankDetails
    case cryptocurrency

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .bankDetails:
            return "Bank Details"
        case .cryptocurrency:
            return "Cryptocurrency"
        }
    }
}

/// One way to be paid, written on the invoices that select it.
public struct PaymentAcceptanceDetail: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var kind: PaymentAcceptanceKind
    public var label: String
    public var details: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        kind: PaymentAcceptanceKind,
        label: String,
        details: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.label = label
        self.details = details
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
