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

    /// Encodes a book and proves that the bytes can be read again, before anything replaces the
    /// store on disk.
    ///
    /// The proof compares bytes and not books, because a date loses its fraction of a second on
    /// the way to disk. That loss is intended, and it happens only once: the bytes of what was
    /// read back have to be the same bytes.
    static func encodeVerified(_ book: InvoiceBook) throws -> Data {
        let data = try encode(book)
        let bookRead: InvoiceBook
        do {
            bookRead = try decode(data)
        } catch {
            throw LocalInvoiceStoreError.encodingNotReadable
        }
        guard bookRead.invoices.count == book.invoices.count else {
            throw LocalInvoiceStoreError.encodingNotReadable
        }
        guard try encode(bookRead) == data else {
            throw LocalInvoiceStoreError.encodingNotReadable
        }
        return data
    }
}
