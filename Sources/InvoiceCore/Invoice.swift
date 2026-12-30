import Foundation

public struct Invoice: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var number: String
    public var clientId: UUID?
    public var projectId: UUID?
    public var issueDate: Date
    public var dueDate: Date
    public var status: InvoiceStatus
    public var currencyCode: String
    public var lineItems: [InvoiceLineItem]
    public var payments: [Payment]
    public var notes: String
    public var terms: String
    public var acceptedPaymentDetailIDs: [UUID]
    public var autoGeneration: InvoiceAutoGenerationSettings
    public var createdAt: Date
    public var updatedAt: Date

    public static let termsDefault = "Payment due on receipt."

    public init(
        id: UUID = UUID(),
        number: String,
        clientId: UUID? = nil,
        projectId: UUID? = nil,
        issueDate: Date = Date(),
        dueDate: Date,
        status: InvoiceStatus = .draft,
        currencyCode: String = "USD",
        lineItems: [InvoiceLineItem] = [],
        payments: [Payment] = [],
        notes: String = "",
        terms: String = Self.termsDefault,
        acceptedPaymentDetailIDs: [UUID] = [],
        autoGeneration: InvoiceAutoGenerationSettings = .disabled,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.number = number
        self.clientId = clientId
        self.projectId = projectId
        self.issueDate = issueDate
        self.dueDate = dueDate
        self.status = status
        self.currencyCode = currencyCode
        self.lineItems = lineItems
        self.payments = payments
        self.notes = notes
        self.terms = terms
        self.acceptedPaymentDetailIDs = acceptedPaymentDetailIDs
        self.autoGeneration = autoGeneration
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Written by hand because old stores lack some of these. A key that is there and holds the
    /// wrong kind of value is still an error: a default in its place would hide the damage.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        number = try container.decode(String.self, forKey: .number)
        clientId = try container.decodeIfPresent(UUID.self, forKey: .clientId)
        projectId = try container.decodeIfPresent(UUID.self, forKey: .projectId)
        issueDate = try container.decode(Date.self, forKey: .issueDate)
        dueDate = try container.decode(Date.self, forKey: .dueDate)
        status = try container.decodeIfPresent(InvoiceStatus.self, forKey: .status) ?? .draft
        currencyCode = try container.decodeIfPresent(String.self, forKey: .currencyCode) ?? "USD"
        lineItems = try container.decodeIfPresent([InvoiceLineItem].self, forKey: .lineItems) ?? []
        payments = try container.decodeIfPresent([Payment].self, forKey: .payments) ?? []
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        terms = try container.decodeIfPresent(String.self, forKey: .terms) ?? Self.termsDefault
        acceptedPaymentDetailIDs = try container.decodeIfPresent(
            [UUID].self,
            forKey: .acceptedPaymentDetailIDs
        ) ?? []
        autoGeneration = try container.decodeIfPresent(
            InvoiceAutoGenerationSettings.self,
            forKey: .autoGeneration
        ) ?? .disabled
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? issueDate
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
    }
}

/// Amounts. The `calculated` ones are `nil` when a stored value is too large to add up. Ask those,
/// or `amountsIssue`, before showing an amount: the others give zero in that case.
public extension Invoice {
    var calculatedSubtotalMinorUnits: Int64? {
        MinorUnitArithmetic.sum(lineItems.map(\.calculatedSubtotalMinorUnits))
    }

    var calculatedTaxMinorUnits: Int64? {
        MinorUnitArithmetic.sum(lineItems.map(\.calculatedTaxMinorUnits))
    }

    var calculatedTotalMinorUnits: Int64? {
        guard let subtotal = calculatedSubtotalMinorUnits else { return nil }
        guard let tax = calculatedTaxMinorUnits else { return nil }
        return MinorUnitArithmetic.adding(subtotal, tax)
    }

    var calculatedPaidMinorUnits: Int64? {
        MinorUnitArithmetic.sum(payments.map(\.amountMinorUnits))
    }

    /// Never negative. An invoice that was paid twice owes nothing, it does not owe the client.
    var calculatedBalanceDueMinorUnits: Int64? {
        guard let total = calculatedTotalMinorUnits else { return nil }
        guard let paid = calculatedPaidMinorUnits else { return nil }
        guard let balance = MinorUnitArithmetic.subtracting(paid, from: total) else { return nil }
        return max(0, balance)
    }

    var subtotalMinorUnits: Int64 { calculatedSubtotalMinorUnits ?? 0 }
    var taxMinorUnits: Int64 { calculatedTaxMinorUnits ?? 0 }
    var totalMinorUnits: Int64 { calculatedTotalMinorUnits ?? 0 }
    var paidMinorUnits: Int64 { calculatedPaidMinorUnits ?? 0 }
    var balanceDueMinorUnits: Int64 { calculatedBalanceDueMinorUnits ?? 0 }
}

/// Status. A person sets draft, sent and void. Paid and overdue follow from the payments and the
/// clock.
public extension Invoice {
    mutating func refreshStatus(now: Date = Date()) {
        guard status != .void else { return }

        updatedAt = now
        // Amounts that cannot be calculated say nothing about whether the invoice is paid.
        guard let total = calculatedTotalMinorUnits else { return }
        guard let paid = calculatedPaidMinorUnits else { return }

        if total > 0, paid >= total {
            status = .paid
        } else if status != .draft {
            status = statusUnpaid(now: now)
        }
        precondition(status != .void, "refreshing never voids an invoice")
    }

    mutating func markUnpaid(now: Date = Date()) {
        guard status != .void else { return }

        payments.removeAll()
        status = statusUnpaid(now: now)
        updatedAt = now
        precondition(paidMinorUnits == 0)
        precondition(status != .paid)
    }

    private func statusUnpaid(now: Date) -> InvoiceStatus {
        dueDate < now ? .overdue : .sent
    }
}
