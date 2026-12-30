import Foundation
import InvoiceCore

enum DraftOrigin: Equatable {
    case new
    case persisted
}

/// One entity while it is edited, next to what it was when editing began.
struct DraftSession<Value: Equatable>: Equatable {
    private(set) var origin: DraftOrigin
    private(set) var baseline: Value
    var value: Value

    init(origin: DraftOrigin, baseline: Value, value: Value) {
        self.origin = origin
        self.baseline = baseline
        self.value = value
    }

    /// A new entity is dirty from the start: it is not in the store yet, so leaving loses it.
    var isDirty: Bool {
        switch origin {
        case .new: return true
        case .persisted: return value != baseline
        }
    }

    mutating func markCommitted(_ committed: Value) {
        origin = .persisted
        baseline = committed
        value = committed
        precondition(!isDirty)
    }

    /// For a change that has happened in the store. It is not an edit, so it must not make a clean
    /// draft dirty, and cancelling must not bring the old state back.
    mutating func updateBaselineAndValue(_ update: (inout Value) -> Void) {
        update(&baseline)
        update(&value)
    }
}

struct WorkspaceSettingsDraft: Equatable {
    var businessProfile: BusinessProfile
    var paymentAcceptanceDetails: [PaymentAcceptanceDetail]
}

extension WorkspaceSettingsDraft {
    init(book: InvoiceBook) {
        self.init(
            businessProfile: book.businessProfile,
            paymentAcceptanceDetails: book.paymentAcceptanceDetails
        )
    }
}

/// In the order in which a person is asked about unsaved changes.
enum DraftKind: String, CaseIterable, Equatable {
    case invoice
    case client
    case project
    case settings

    var displayName: String {
        switch self {
        case .invoice: return "invoice"
        case .client: return "client"
        case .project: return "project"
        case .settings: return "business and payment"
        }
    }
}

enum NavigationIntent: Equatable {
    case section(AppSection)
    case invoice(UUID)
    case client(UUID)
    case project(UUID)
    case newInvoice
    case newClient
    case newProject
    case closeWindow
}
