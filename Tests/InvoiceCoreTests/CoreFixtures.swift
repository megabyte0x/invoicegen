import Foundation
import XCTest
@testable import InvoiceCore

/// One book that uses every stored field, with fixed identifiers and dates, so that a test can
/// compare whole outputs in place of picking a few values out of them.
enum CoreFixtures {
    static let clientID = identifier(1)
    static let projectID = identifier(2)
    static let bankDetailID = identifier(3)
    static let cryptocurrencyDetailID = identifier(4)
    static let timestamp = Date(timeIntervalSince1970: 1_767_225_600)

    static func identifier(_ index: UInt8) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, index))
    }

    static func book() -> InvoiceBook {
        InvoiceBook(
            businessProfile: BusinessProfile(
                name: "Studio \"Atlas\"",
                email: "hello@atlas.example",
                address: "1 Main St\nTown",
                taxIdentifier: "TAX/1",
                currencyCode: "EUR",
                paymentTermsDays: 30
            ),
            clients: [client()],
            projects: [project()],
            paymentAcceptanceDetails: paymentAcceptanceDetails(),
            invoices: [invoice()]
        )
    }

    static func invoice() -> Invoice {
        Invoice(
            id: identifier(5),
            number: "INV-2026-0001",
            clientId: clientID,
            projectId: projectID,
            issueDate: timestamp,
            dueDate: timestamp.addingTimeInterval(14 * 86_400),
            status: .sent,
            currencyCode: "EUR",
            lineItems: lineItems(),
            payments: [
                Payment(
                    id: identifier(8),
                    amountMinorUnits: 1_000,
                    paidAt: timestamp,
                    reference: "WIRE-1",
                    notes: "First half"
                )
            ],
            notes: "Thank you.",
            terms: "Net 14.",
            acceptedPaymentDetailIDs: [bankDetailID, cryptocurrencyDetailID],
            autoGeneration: InvoiceAutoGenerationSettings(
                isEnabled: true,
                intervalDays: 7,
                nextGenerationDate: timestamp.addingTimeInterval(7 * 86_400)
            ),
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    static func temporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("InvoiceCoreTests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("store.json")
    }

    private static func client() -> Client {
        Client(
            id: clientID,
            name: "Avery Patel",
            company: "Patel Works",
            email: "avery@patel.example",
            address: "88 Lake Road\nAustin, TX",
            notes: "Größe ✓",
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    private static func project() -> Project {
        Project(
            id: projectID,
            clientId: clientID,
            name: "Launch",
            summary: "Site and app",
            hourlyRateMinorUnits: 12_500,
            currencyCode: "EUR",
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    private static func paymentAcceptanceDetails() -> [PaymentAcceptanceDetail] {
        [
            PaymentAcceptanceDetail(
                id: bankDetailID,
                kind: .bankDetails,
                label: "Main account",
                details: "Bank: Example\n\n  Account: 123  ",
                createdAt: timestamp,
                updatedAt: timestamp
            ),
            PaymentAcceptanceDetail(
                id: cryptocurrencyDetailID,
                kind: .cryptocurrency,
                label: "Wallet",
                details: "",
                createdAt: timestamp,
                updatedAt: timestamp
            )
        ]
    }

    private static func lineItems() -> [InvoiceLineItem] {
        [
            InvoiceLineItem(
                id: identifier(6),
                title: "Design",
                details: "Two rounds",
                taxCode: " SAC-1 ",
                quantity: 2.5,
                unitPriceMinorUnits: 10_000,
                taxRatePercent: 19
            ),
            InvoiceLineItem(
                id: identifier(7),
                title: "Hosting",
                quantity: 3,
                unitPriceMinorUnits: 1_999,
                taxRatePercent: 7.25
            )
        ]
    }
}
