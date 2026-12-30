import Foundation

/// What is wrong with the amounts of an invoice as a whole.
public enum InvoiceAmountsIssue: Equatable, Sendable {
    case totalsTooLarge
    case paymentsAboveTotal
}

/// What makes an invoice valid. The store asks these before it writes and the editor asks them
/// while a person types. Each has its own words for the answer, so the words are not here.
public extension Invoice {
    /// Two numbers with the same key are the same number to a person.
    static func numberKey(_ number: String) -> String {
        number.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var numberIsMissing: Bool {
        Self.numberKey(number).isEmpty
    }

    var dueDateIsBeforeIssueDate: Bool {
        dueDate < issueDate
    }

    /// The interval only matters while automatic generation is on.
    var autoGenerationIntervalIsValid: Bool {
        guard autoGeneration.isEnabled else { return true }
        return Limits.autoGenerationIntervalDays.contains(autoGeneration.intervalDays)
    }

    /// Lines with their own issues come first: a total made of them would only repeat the problem,
    /// so there is no answer until every line is valid.
    var amountsIssue: InvoiceAmountsIssue? {
        guard lineItems.allSatisfy(\.amountsAreValid) else { return nil }
        guard let total = calculatedTotalMinorUnits else { return .totalsTooLarge }
        guard let paid = calculatedPaidMinorUnits else { return .totalsTooLarge }
        precondition(total >= 0, "valid lines are never negative")
        return paid > total ? .paymentsAboveTotal : nil
    }
}

public extension Payment {
    var amountIsValid: Bool { amountMinorUnits > 0 }
}

public extension Project {
    var hourlyRateIsValid: Bool { Limits.moneyMinorUnits.contains(hourlyRateMinorUnits) }
}

public extension BusinessProfile {
    var paymentTermsAreValid: Bool { Limits.paymentTermsDays.contains(paymentTermsDays) }
}
