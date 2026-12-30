import Foundation
@testable import InvoiceCore
@testable import InvoiceGenApp

/// A book with fixed identifiers and dates that never fall due while people read this, so that
/// two renders of the same screen, on any two days, are the same picture.
enum AppFixtures {
    static let clientID = identifier(1)
    static let projectID = identifier(2)
    static let invoiceSentID = identifier(3)
    static let invoiceLongID = identifier(4)
    static let bankDetailID = identifier(5)
    static let cryptocurrencyDetailID = identifier(6)
    static let timestamp = Date(timeIntervalSince1970: 1_767_225_600)
    static let dateFarFuture = Date(timeIntervalSince1970: 4_070_908_800)

    static func identifier(_ index: UInt8) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, index))
    }

    static func book() -> InvoiceBook {
        InvoiceBook(
            businessProfile: BusinessProfile(
                name: "Studio Atlas",
                email: "hello@atlas.example",
                address: "1 Main Street\nSpringfield",
                taxIdentifier: "TAX-1",
                currencyCode: "USD",
                paymentTermsDays: 30
            ),
            clients: [client(), clientWithoutEmail()],
            projects: [project()],
            paymentAcceptanceDetails: paymentAcceptanceDetails(),
            invoices: [invoiceSent(), invoiceLong(), invoicePaid()]
        )
    }

    /// Every section filled in, on one page.
    static func invoiceSent() -> Invoice {
        Invoice(
            id: invoiceSentID,
            number: "INV-2026-0001",
            clientId: clientID,
            projectId: projectID,
            issueDate: timestamp,
            dueDate: dateFarFuture,
            status: .sent,
            lineItems: [
                InvoiceLineItem(
                    id: identifier(10),
                    title: "Discovery workshop",
                    details: "Stakeholder interviews and synthesis",
                    taxCode: "SAC-998313",
                    quantity: 2.5,
                    unitPriceMinorUnits: 150_000,
                    taxRatePercent: 19
                ),
                InvoiceLineItem(
                    id: identifier(11),
                    title: "Design direction",
                    quantity: 1,
                    unitPriceMinorUnits: 280_000
                )
            ],
            payments: [Payment(id: identifier(12), amountMinorUnits: 50_000, paidAt: timestamp)],
            notes: "Thank you for the continued partnership.",
            terms: "Net 30.",
            acceptedPaymentDetailIDs: [bankDetailID, cryptocurrencyDetailID],
            autoGeneration: InvoiceAutoGenerationSettings(
                isEnabled: true,
                intervalDays: 30,
                nextGenerationDate: dateFarFuture
            ),
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    /// Long enough that every kind of block has to be split between pages.
    static func invoiceLong() -> Invoice {
        let sentence = "The quick brown fox jumps over the lazy dog while the invoice grows. "
        return Invoice(
            id: invoiceLongID,
            number: "INV-2026-0002",
            clientId: clientID,
            issueDate: timestamp.addingTimeInterval(-86_400),
            dueDate: dateFarFuture,
            status: .sent,
            currencyCode: "EUR",
            lineItems: (0..<12).map { index in
                InvoiceLineItem(
                    id: identifier(20 + UInt8(index)),
                    title: "Work package \(index + 1)",
                    details: String(repeating: sentence, count: index * 5),
                    taxCode: index.isMultiple(of: 3) ? "HSN-\(index)" : "",
                    quantity: Double(index) + 0.5,
                    unitPriceMinorUnits: 12_345,
                    taxRatePercent: 7.25
                )
            },
            notes: String(repeating: sentence, count: 90),
            terms: (0..<70).map { "Clause \($0)" }.joined(separator: "\n"),
            acceptedPaymentDetailIDs: [bankDetailID],
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    static func temporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("InvoiceGenAppTests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("store.json")
    }

    private static func invoicePaid() -> Invoice {
        Invoice(
            id: identifier(7),
            number: "INV-2026-0003",
            clientId: identifier(8),
            issueDate: timestamp.addingTimeInterval(-2 * 86_400),
            dueDate: dateFarFuture,
            status: .paid,
            lineItems: [
                InvoiceLineItem(
                    id: identifier(40),
                    title: "Retainer",
                    unitPriceMinorUnits: 220_000
                )
            ],
            payments: [Payment(id: identifier(41), amountMinorUnits: 220_000, paidAt: timestamp)],
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    private static func client() -> Client {
        Client(
            id: clientID,
            name: "Northstar Studio",
            company: "Northstar Studio LLC",
            email: "accounts@northstar.example",
            address: "12 Market Street\nSan Francisco, CA",
            notes: "Prefers monthly billing.",
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    private static func clientWithoutEmail() -> Client {
        Client(
            id: identifier(8),
            name: "Avery Patel",
            company: "Patel Works",
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    private static func project() -> Project {
        Project(
            id: projectID,
            clientId: clientID,
            name: "Brand refresh",
            summary: "Identity system and launch assets.",
            hourlyRateMinorUnits: 12_500,
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    private static func paymentAcceptanceDetails() -> [PaymentAcceptanceDetail] {
        [
            PaymentAcceptanceDetail(
                id: bankDetailID,
                kind: .bankDetails,
                label: "Primary business account",
                details: "Bank: Example Federal Bank\nAccount: 123456789",
                createdAt: timestamp,
                updatedAt: timestamp
            ),
            PaymentAcceptanceDetail(
                id: cryptocurrencyDetailID,
                kind: .cryptocurrency,
                label: "USDC wallet",
                details: "USDC on Base: 0x1234abcd",
                createdAt: timestamp,
                updatedAt: timestamp
            )
        ]
    }
}
