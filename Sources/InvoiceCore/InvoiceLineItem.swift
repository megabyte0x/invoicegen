import Foundation

public struct InvoiceLineItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var details: String
    public var taxCode: String
    public var quantity: Double
    public var unitPriceMinorUnits: Int64
    public var taxRatePercent: Double

    public init(
        id: UUID = UUID(),
        title: String,
        details: String = "",
        taxCode: String = "",
        quantity: Double = 1,
        unitPriceMinorUnits: Int64,
        taxRatePercent: Double = 0
    ) {
        self.id = id
        self.title = title
        self.details = details
        self.taxCode = taxCode
        self.quantity = quantity
        self.unitPriceMinorUnits = unitPriceMinorUnits
        self.taxRatePercent = taxRatePercent
    }

    /// Written by hand because stores from before tax codes existed have no `taxCode`.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        details = try container.decode(String.self, forKey: .details)
        taxCode = try container.decodeIfPresent(String.self, forKey: .taxCode) ?? ""
        quantity = try container.decode(Double.self, forKey: .quantity)
        unitPriceMinorUnits = try container.decode(Int64.self, forKey: .unitPriceMinorUnits)
        taxRatePercent = try container.decode(Double.self, forKey: .taxRatePercent)
    }
}

/// Amounts. The `calculated` ones are `nil` when the stored values are too large to multiply. Ask
/// those, or `amountsAreValid`, before showing an amount: the others give zero in that case.
public extension InvoiceLineItem {
    var calculatedSubtotalMinorUnits: Int64? {
        MinorUnitArithmetic.roundedProduct(unitPriceMinorUnits, by: quantity)
    }

    var calculatedTaxMinorUnits: Int64? {
        guard let subtotal = calculatedSubtotalMinorUnits else { return nil }
        return MinorUnitArithmetic.roundedProduct(subtotal, by: taxRatePercent / 100)
    }

    var calculatedTotalMinorUnits: Int64? {
        guard let subtotal = calculatedSubtotalMinorUnits else { return nil }
        guard let tax = calculatedTaxMinorUnits else { return nil }
        return MinorUnitArithmetic.adding(subtotal, tax)
    }

    var subtotalMinorUnits: Int64 { calculatedSubtotalMinorUnits ?? 0 }
    var taxMinorUnits: Int64 { calculatedTaxMinorUnits ?? 0 }
    var totalMinorUnits: Int64 { calculatedTotalMinorUnits ?? 0 }
}

/// Rules. The store and the editors ask these and each use their own words for the answer.
public extension InvoiceLineItem {
    var titleIsMissing: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var quantityIsValid: Bool {
        // Not-a-number fails the first comparison and infinity the second.
        guard quantity > 0 else { return false }
        return quantity <= Limits.quantityMax
    }

    var unitPriceIsValid: Bool {
        Limits.moneyMinorUnits.contains(unitPriceMinorUnits)
    }

    var taxRateIsValid: Bool {
        Limits.taxRatePercent.contains(taxRatePercent)
    }

    var amountsAreValid: Bool {
        guard quantityIsValid else { return false }
        guard unitPriceIsValid else { return false }
        guard taxRateIsValid else { return false }
        precondition(
            calculatedTotalMinorUnits != nil,
            "the limits keep the total of a valid line inside Int64"
        )
        return true
    }
}
