import Foundation

/// A field that can be wrong. An issue names its field, so that the editor can put the sentence
/// next to it and move the focus there.
enum EditorField: Hashable {
    case invoiceNumber
    case invoiceDueDate
    case invoiceCurrency
    case automaticGenerationInterval
    case lineItemTitle(UUID)
    case lineItemQuantity(UUID)
    case lineItemUnitPrice(UUID)
    case lineItemTaxRate(UUID)
    case clientName
    case projectName
    case projectHourlyRate
    case businessCurrency
    case paymentTermsDays
    case paymentDetailLabel(UUID)

    static func lineItemAmounts(_ id: UUID) -> [EditorField] {
        [.lineItemQuantity(id), .lineItemUnitPrice(id), .lineItemTaxRate(id)]
    }

    var draftKind: DraftKind {
        switch self {
        case .invoiceNumber, .invoiceDueDate, .invoiceCurrency, .automaticGenerationInterval,
             .lineItemTitle, .lineItemQuantity, .lineItemUnitPrice, .lineItemTaxRate:
            return .invoice
        case .clientName:
            return .client
        case .projectName, .projectHourlyRate:
            return .project
        case .businessCurrency, .paymentTermsDays, .paymentDetailLabel:
            return .settings
        }
    }

    /// The line item that the field belongs to, so that the editor can scroll to it.
    var lineItemID: UUID? {
        switch self {
        case .lineItemTitle(let id), .lineItemQuantity(let id), .lineItemUnitPrice(let id),
             .lineItemTaxRate(let id):
            return id
        default:
            return nil
        }
    }

    var isLineItemAmount: Bool {
        switch self {
        case .lineItemQuantity, .lineItemUnitPrice, .lineItemTaxRate: return true
        default: return false
        }
    }

    /// What to say when the text in the field is not a value that the field can hold. Fields that
    /// take any text have nothing to say.
    var inputInvalidMessage: String? {
        switch self {
        case .lineItemQuantity:
            return "Quantity must be greater than zero and no more than 1,000,000."
        case .lineItemUnitPrice:
            return "Unit price must be between 0.00 and 1,000,000,000.00."
        case .lineItemTaxRate:
            return "Tax rate must be between 0 and 100."
        case .automaticGenerationInterval:
            return "Automatic generation interval must be between 1 and 3650 days."
        case .projectHourlyRate:
            return "Enter a valid hourly billing rate."
        case .paymentTermsDays:
            return "Payment terms must be a whole number between 0 and 120 days."
        case .invoiceNumber, .invoiceDueDate, .invoiceCurrency, .lineItemTitle, .clientName,
             .projectName, .businessCurrency, .paymentDetailLabel:
            return nil
        }
    }
}

struct EditorIssue: Identifiable, Equatable {
    var id: EditorField { field }
    var field: EditorField
    var message: String
}

struct EditorCommitError: LocalizedError, Equatable {
    let issues: [EditorIssue]

    init(issues: [EditorIssue]) {
        precondition(!issues.isEmpty, "a commit only fails for a reason")
        self.issues = issues
    }

    var errorDescription: String? {
        issues.map(\.message).joined(separator: "\n")
    }
}
