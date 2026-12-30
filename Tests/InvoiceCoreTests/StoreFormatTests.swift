import XCTest
@testable import InvoiceCore

/// Pins the bytes of the store file. The command line tool reads and writes the same file, and
/// people's invoices from every earlier version are in this format, so a change here is a change
/// to other people's data.
final class StoreFormatTests: XCTestCase {
    func testStoreFileHasExactlyTheseBytes() throws {
        let store = LocalInvoiceStore(url: CoreFixtures.temporaryStoreURL())
        defer { removeDirectory(of: store) }

        try store.save(CoreFixtures.book())

        let written = try String(contentsOf: store.url, encoding: .utf8)
        XCTAssertEqual(written, Self.storeText)
    }

    func testStoreTextDecodesToTheBookItWasWrittenFrom() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decoded = try decoder.decode(InvoiceBook.self, from: Data(Self.storeText.utf8))

        XCTAssertEqual(decoded, CoreFixtures.book())
    }

    private func removeDirectory(of store: LocalInvoiceStore) {
        try? FileManager.default.removeItem(at: store.url.deletingLastPathComponent())
    }

    private static let storeText = #"""
        {
          "businessProfile" : {
            "address" : "1 Main St\nTown",
            "currencyCode" : "EUR",
            "email" : "hello@atlas.example",
            "name" : "Studio \"Atlas\"",
            "paymentTermsDays" : 30,
            "taxIdentifier" : "TAX\/1"
          },
          "clients" : [
            {
              "address" : "88 Lake Road\nAustin, TX",
              "company" : "Patel Works",
              "createdAt" : "2026-01-01T00:00:00Z",
              "email" : "avery@patel.example",
              "id" : "00000000-0000-0000-0000-000000000001",
              "name" : "Avery Patel",
              "notes" : "Größe ✓",
              "updatedAt" : "2026-01-01T00:00:00Z"
            }
          ],
          "invoices" : [
            {
              "acceptedPaymentDetailIDs" : [
                "00000000-0000-0000-0000-000000000003",
                "00000000-0000-0000-0000-000000000004"
              ],
              "autoGeneration" : {
                "intervalDays" : 7,
                "isEnabled" : true,
                "nextGenerationDate" : "2026-01-08T00:00:00Z"
              },
              "clientId" : "00000000-0000-0000-0000-000000000001",
              "createdAt" : "2026-01-01T00:00:00Z",
              "currencyCode" : "EUR",
              "dueDate" : "2026-01-15T00:00:00Z",
              "id" : "00000000-0000-0000-0000-000000000005",
              "issueDate" : "2026-01-01T00:00:00Z",
              "lineItems" : [
                {
                  "details" : "Two rounds",
                  "id" : "00000000-0000-0000-0000-000000000006",
                  "quantity" : 2.5,
                  "taxCode" : " SAC-1 ",
                  "taxRatePercent" : 19,
                  "title" : "Design",
                  "unitPriceMinorUnits" : 10000
                },
                {
                  "details" : "",
                  "id" : "00000000-0000-0000-0000-000000000007",
                  "quantity" : 3,
                  "taxCode" : "",
                  "taxRatePercent" : 7.25,
                  "title" : "Hosting",
                  "unitPriceMinorUnits" : 1999
                }
              ],
              "notes" : "Thank you.",
              "number" : "INV-2026-0001",
              "payments" : [
                {
                  "amountMinorUnits" : 1000,
                  "id" : "00000000-0000-0000-0000-000000000008",
                  "notes" : "First half",
                  "paidAt" : "2026-01-01T00:00:00Z",
                  "reference" : "WIRE-1"
                }
              ],
              "projectId" : "00000000-0000-0000-0000-000000000002",
              "status" : "sent",
              "terms" : "Net 14.",
              "updatedAt" : "2026-01-01T00:00:00Z"
            }
          ],
          "paymentAcceptanceDetails" : [
            {
              "createdAt" : "2026-01-01T00:00:00Z",
              "details" : "Bank: Example\n\n  Account: 123  ",
              "id" : "00000000-0000-0000-0000-000000000003",
              "kind" : "bankDetails",
              "label" : "Main account",
              "updatedAt" : "2026-01-01T00:00:00Z"
            },
            {
              "createdAt" : "2026-01-01T00:00:00Z",
              "details" : "",
              "id" : "00000000-0000-0000-0000-000000000004",
              "kind" : "cryptocurrency",
              "label" : "Wallet",
              "updatedAt" : "2026-01-01T00:00:00Z"
            }
          ],
          "projects" : [
            {
              "clientId" : "00000000-0000-0000-0000-000000000001",
              "createdAt" : "2026-01-01T00:00:00Z",
              "currencyCode" : "EUR",
              "hourlyRateMinorUnits" : 12500,
              "id" : "00000000-0000-0000-0000-000000000002",
              "name" : "Launch",
              "summary" : "Site and app",
              "updatedAt" : "2026-01-01T00:00:00Z"
            }
          ],
          "schemaVersion" : 2
        }
        """#
}
