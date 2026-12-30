import Foundation

/// The invoices on disk, in one JSON file that the command line tool shares.
///
/// Every write follows one rule: at each moment there is a good store or a good backup on disk,
/// also when the power fails or the disk is full halfway.
public final class LocalInvoiceStore {
    public let url: URL
    private let files: StoreFiles
    private let legacyURL: URL?
    /// The state of the file that this object read or wrote last.
    private var identityKnown: FileIdentity?

    public init(
        url: URL? = nil,
        fileManager: FileManager = .default,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.files = StoreFiles(fileManager: fileManager)
        if let url {
            self.url = url
            self.legacyURL = nil
        } else {
            self.url = Self.defaultStoreURL(environment: environment)
            self.legacyURL = Self.legacyStoreURL(environment: environment)
        }
        precondition(self.url.isFileURL, "a store is a file on this Mac")
    }

    /// Reads the store. A store that does not exist yet is an empty book. A store that is there
    /// and cannot be read is an error and never an empty book, because the next save would then
    /// replace someone's invoices with nothing.
    public func load() throws -> InvoiceBook {
        try migrateLegacyStoreIfNeeded()
        guard try files.itemExists(at: url) else { return .empty }
        // Look at the file before reading it. If another program replaces it in between, it looks
        // changed next time, and the other way round the change would go unnoticed.
        let identity = try files.identity(at: url)
        let book = try readBook(from: url)
        identityKnown = identity
        return book
    }

    /// Reads the store if another program has written it since this object last read or wrote it,
    /// and gives `nil` if not. The command line tool can add an invoice while the app is open, and
    /// a save from the older book would throw that invoice away.
    ///
    /// A store that is gone gives `nil` too: the book in memory is then the only one left.
    public func loadIfChanged() throws -> InvoiceBook? {
        guard let identity = try files.identity(at: url) else { return nil }
        guard identity != identityKnown else { return nil }
        return try load()
    }

    public func save(_ book: InvoiceBook) throws {
        try book.validateForSave()
        let data = try StoreCoding.encodeVerified(book)
        try requireSizeWithinLimit(Int64(data.count), of: url)

        // Nothing on disk has been touched up to here.
        try createDirectory(of: url)
        if try files.itemExists(at: url) {
            try backUpStore()
        }
        try data.write(to: url, options: [.atomic])

        // The store is saved at this point, so a failure to look at it is not a failure to save.
        // The file then counts as changed and is read again, which is always safe.
        identityKnown = try? files.identity(at: url)
    }

    /// Writes a copy of the store. The store is read first, so that a damaged one is not handed
    /// out as a backup.
    public func exportStore(to destinationURL: URL) throws {
        precondition(destinationURL.isFileURL)
        _ = try load()
        if url.standardizedFileURL == destinationURL.standardizedFileURL {
            return
        }

        try createDirectory(of: destinationURL)
        if try files.itemExists(at: url) {
            try files.replaceItem(at: destinationURL, withCopyOf: url)
        } else {
            let data = try StoreCoding.encodeVerified(.empty)
            try data.write(to: destinationURL, options: [.atomic])
        }
    }

    @discardableResult
    public func restoreStore(from sourceURL: URL) throws -> InvoiceBook {
        precondition(sourceURL.isFileURL)
        // The whole backup is in memory before the save begins. It may be the very file that the
        // save replaces with a new backup.
        let restored = try readBook(from: sourceURL)
        try save(restored)
        return restored
    }
}

private extension LocalInvoiceStore {
    /// Versions before the store moved to Documents kept it in Application Support. The old file
    /// stays where it is.
    func migrateLegacyStoreIfNeeded() throws {
        guard let legacyURL else { return }
        guard try !files.itemExists(at: url) else { return }
        guard try files.itemExists(at: legacyURL) else { return }
        try save(readBook(from: legacyURL))
    }

    func readBook(from sourceURL: URL) throws -> InvoiceBook {
        // Look at the size first, so that a wrong file is refused without reading it into memory.
        try requireSizeWithinLimit(files.sizeBytes(at: sourceURL), of: sourceURL)
        let data = try Data(contentsOf: sourceURL)

        var book = try StoreCoding.decode(data)
        book.schemaVersion = InvoiceBook.schemaVersionCurrent
        book.refreshInvoiceStatuses()
        return book
    }

    func requireSizeWithinLimit(_ sizeBytes: Int64, of fileURL: URL) throws {
        guard sizeBytes <= Limits.storeSizeBytesMax else {
            throw LocalInvoiceStoreError.storeTooLarge(path: fileURL.path, sizeBytes: sizeBytes)
        }
    }

    /// Keeps the store that is about to be replaced.
    ///
    /// Only a store that can be read becomes the backup. When someone replaces a damaged store
    /// with sample data or a restored file, the backup may hold the last good copy of their
    /// invoices, so the damaged one is set aside under another name.
    func backUpStore() throws {
        let pathExtension = storeIsReadable() ? "bak" : "unreadable"
        try files.replaceItem(at: url.appendingPathExtension(pathExtension), withCopyOf: url)
    }

    func storeIsReadable() -> Bool {
        do {
            _ = try readBook(from: url)
            return true
        } catch {
            // The reason does not matter here. The person saw it when the store was loaded.
            return false
        }
    }

    func createDirectory(of fileURL: URL) throws {
        try files.fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
    }
}
