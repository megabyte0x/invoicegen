/// Who sends the invoices, and what a new invoice starts with.
public struct BusinessProfile: Codable, Equatable, Sendable {
    public var name: String
    public var email: String
    public var address: String
    public var taxIdentifier: String
    public var currencyCode: String
    public var paymentTermsDays: Int64

    public init(
        name: String = "My Business",
        email: String = "",
        address: String = "",
        taxIdentifier: String = "",
        currencyCode: String = "USD",
        paymentTermsDays: Int64 = 14
    ) {
        self.name = name
        self.email = email
        self.address = address
        self.taxIdentifier = taxIdentifier
        self.currencyCode = currencyCode
        self.paymentTermsDays = paymentTermsDays
    }
}
