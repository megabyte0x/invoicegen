import Foundation

/// The one way a book becomes the bytes of a store file, and the one way back.
///
/// The command line tool reads and writes the same format. Dates are ISO 8601 with whole seconds,
/// keys are sorted, and the layout is fixed, so that a store can be compared and kept in version
/// control.
enum StoreCoding {
    static func encode(_ book: InvoiceBook) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(book)
        precondition(!data.isEmpty)
        return data
    }

    /// Reads a store of any earlier version. A store of a later version is refused: this version
    /// would drop the fields it does not know, and the next save would make that permanent.
    static func decode(_ data: Data) throws -> InvoiceBook {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let book = try decoder.decode(InvoiceBook.self, from: data)
        guard book.schemaVersion <= InvoiceBook.schemaVersionCurrent else {
            throw LocalInvoiceStoreError.schemaVersionTooNew(book.schemaVersion)
        }
        return book
    }

    /// Encodes a book and proves that the bytes hold it, before anything replaces the store on
    /// disk.
    ///
    /// The proof cannot be that the two books are equal, because a date loses its fraction of a
    /// second on the way to disk. That is intended, and it is all that may be lost: the book that
    /// was read back gives the same bytes again, and no date has moved by a second or more.
    static func encodeVerified(_ book: InvoiceBook) throws -> Data {
        let data = try encode(book)
        let bookRead: InvoiceBook
        do {
            bookRead = try decode(data)
        } catch {
            throw LocalInvoiceStoreError.encodingNotReadable
        }
        guard try encode(bookRead) == data else {
            throw LocalInvoiceStoreError.encodingNotReadable
        }
        guard try datesAreKept(in: bookRead, from: book) else {
            throw LocalInvoiceStoreError.encodingNotReadable
        }
        return data
    }

    /// Equal bytes are not enough for a date. Text without an era turns a year before our time into
    /// one after it, and that reads and writes the same from then on.
    private static func datesAreKept(
        in bookRead: InvoiceBook,
        from book: InvoiceBook
    ) throws -> Bool {
        let dates = try Self.dates(in: book)
        let datesRead = try Self.dates(in: bookRead)
        guard dates.count == datesRead.count else { return false }
        return zip(dates, datesRead).allSatisfy { date, dateRead in
            abs(date.timeIntervalSince(dateRead)) < 1
        }
    }

    /// Lets the encoder find the dates, so that a date in a new field is never forgotten here.
    private static func dates(in book: InvoiceBook) throws -> [Date] {
        let collector = DateCollector()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            collector.dates.append(date)
            var container = encoder.singleValueContainer()
            try container.encode(0)
        }
        _ = try encoder.encode(book)
        return collector.dates
    }

    /// Unchecked, because the encoder calls its strategy on the thread that encodes, before
    /// `encode` returns.
    private final class DateCollector: @unchecked Sendable {
        var dates: [Date] = []
    }
}
