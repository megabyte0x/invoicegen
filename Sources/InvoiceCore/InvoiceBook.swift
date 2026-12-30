import Foundation

/// Everything in one store file.
public struct InvoiceBook: Codable, Equatable, Sendable {
    public var schemaVersion: Int64
    public var businessProfile: BusinessProfile
    public var clients: [Client]
    public var projects: [Project]
    public var paymentAcceptanceDetails: [PaymentAcceptanceDetail]
    public var invoices: [Invoice]

    public static let schemaVersionCurrent: Int64 = 2

    public static var empty: InvoiceBook { InvoiceBook() }

    public init(
        schemaVersion: Int64 = Self.schemaVersionCurrent,
        businessProfile: BusinessProfile = BusinessProfile(),
        clients: [Client] = [],
        projects: [Project] = [],
        paymentAcceptanceDetails: [PaymentAcceptanceDetail] = [],
        invoices: [Invoice] = []
    ) {
        self.schemaVersion = schemaVersion
        self.businessProfile = businessProfile
        self.clients = clients
        self.projects = projects
        self.paymentAcceptanceDetails = paymentAcceptanceDetails
        self.invoices = invoices
    }

    /// Written by hand because old stores lack some of these.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int64.self, forKey: .schemaVersion)
            ?? Self.schemaVersionCurrent
        businessProfile = try container.decodeIfPresent(
            BusinessProfile.self,
            forKey: .businessProfile
        ) ?? BusinessProfile()
        clients = try container.decodeIfPresent([Client].self, forKey: .clients) ?? []
        projects = try container.decodeIfPresent([Project].self, forKey: .projects) ?? []
        paymentAcceptanceDetails = try container.decodeIfPresent(
            [PaymentAcceptanceDetail].self,
            forKey: .paymentAcceptanceDetails
        ) ?? []
        invoices = try container.decodeIfPresent([Invoice].self, forKey: .invoices) ?? []
    }
}

public extension InvoiceBook {
    mutating func refreshInvoiceStatuses(now: Date = Date()) {
        for index in invoices.indices {
            invoices[index].refreshStatus(now: now)
        }
    }

    func client(for invoice: Invoice) -> Client? {
        guard let clientId = invoice.clientId else { return nil }
        return clients.first { $0.id == clientId }
    }

    func project(for invoice: Invoice) -> Project? {
        guard let projectId = invoice.projectId else { return nil }
        return projects.first { $0.id == projectId }
    }

    /// In the order in which the invoice selects them. A store can hold two details with one
    /// identifier, for example after someone edited it by hand. The first one counts, as it does
    /// for clients, projects and the command line tool.
    func paymentAcceptanceDetails(for invoice: Invoice) -> [PaymentAcceptanceDetail] {
        let details = invoice.acceptedPaymentDetailIDs.compactMap { identifier in
            paymentAcceptanceDetails.first { $0.id == identifier }
        }
        precondition(details.count <= invoice.acceptedPaymentDetailIDs.count)
        return details
    }
}
