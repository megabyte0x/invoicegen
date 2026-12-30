import Foundation

/// A small book for people who want to look around before they enter their own data.
public extension InvoiceBook {
    static func sample(now: Date = Date()) -> InvoiceBook {
        let clients = sampleClients()
        let project = sampleProject(clientId: clients[0].id)
        let paymentDetails = samplePaymentDetails()

        var book = InvoiceBook(
            businessProfile: BusinessProfile(
                name: "Local Invoice Creative",
                email: "hello@localinvoice.local",
                address: "Local-only business profile",
                taxIdentifier: "TAX-LOCAL",
                currencyCode: "USD",
                paymentTermsDays: 14
            ),
            clients: clients,
            projects: [project],
            paymentAcceptanceDetails: paymentDetails
        )
        // Each number follows the invoices that are already there.
        book.invoices.append(sampleInvoiceSent(book: book, now: now))
        book.invoices.append(sampleInvoiceOverdue(book: book, now: now))
        book.refreshInvoiceStatuses(now: now)
        precondition(book.invoices.count == 2)
        precondition(book.validationIssues().isEmpty, "the sample can be saved")
        return book
    }

    private static func sampleClients() -> [Client] {
        [
            Client(
                name: "Northstar Studio",
                company: "Northstar Studio LLC",
                email: "accounts@northstar.example",
                address: "12 Market Street\nSan Francisco, CA",
                notes: "Prefers monthly billing with itemized project notes."
            ),
            Client(
                name: "Avery Patel",
                company: "Patel Works",
                email: "avery@patel.example",
                address: "88 Lake Road\nAustin, TX",
                notes: "Pays by bank transfer."
            )
        ]
    }

    private static func sampleProject(clientId: UUID) -> Project {
        Project(
            clientId: clientId,
            name: "Brand refresh",
            summary: "Identity system, landing page direction, and launch assets.",
            hourlyRateMinorUnits: 12_500,
            currencyCode: "USD"
        )
    }

    private static func samplePaymentDetails() -> [PaymentAcceptanceDetail] {
        [
            PaymentAcceptanceDetail(
                kind: .bankDetails,
                label: "Primary business account",
                details: "Bank: Example Federal Bank\nAccount: 123456789\nRouting: 987654321"
            ),
            PaymentAcceptanceDetail(
                kind: .cryptocurrency,
                label: "USDC wallet",
                details: "USDC on Base: 0x1234abcd5678ef901234abcd5678ef901234abcd"
            )
        ]
    }

    private static func sampleInvoiceSent(book: InvoiceBook, now: Date) -> Invoice {
        Invoice(
            number: book.nextInvoiceNumber(date: now),
            clientId: book.clients[0].id,
            projectId: book.projects[0].id,
            issueDate: now,
            dueDate: sampleDate(days: 14, from: now),
            status: .sent,
            currencyCode: "USD",
            lineItems: [
                InvoiceLineItem(
                    title: "Discovery workshop",
                    details: "Stakeholder interviews and synthesis",
                    quantity: 1,
                    unitPriceMinorUnits: 150_000
                ),
                InvoiceLineItem(
                    title: "Design direction",
                    details: "Visual territory and component starter kit",
                    quantity: 1,
                    unitPriceMinorUnits: 280_000
                )
            ],
            notes: "Thank you for the continued partnership.",
            terms: "Net 14.",
            acceptedPaymentDetailIDs: book.paymentAcceptanceDetails.map(\.id)
        )
    }

    private static func sampleInvoiceOverdue(book: InvoiceBook, now: Date) -> Invoice {
        Invoice(
            number: book.nextInvoiceNumber(date: now),
            clientId: book.clients[1].id,
            issueDate: sampleDate(days: -18, from: now),
            dueDate: sampleDate(days: -4, from: now),
            status: .sent,
            currencyCode: "USD",
            lineItems: [
                InvoiceLineItem(
                    title: "Retainer",
                    details: "June advisory retainer",
                    quantity: 1,
                    unitPriceMinorUnits: 220_000
                )
            ],
            terms: "Net 14.",
            acceptedPaymentDetailIDs: [book.paymentAcceptanceDetails[0].id]
        )
    }

    private static func sampleDate(days: Int, from now: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: now) ?? now
    }
}
