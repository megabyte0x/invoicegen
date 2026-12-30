/// The raw values are in people's store files, so they never change.
public enum InvoiceStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case draft
    case sent
    case paid
    case overdue
    case void

    public var id: String { rawValue }

    public var label: String {
        rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }
}
