import Foundation

struct FileIdentity: Equatable {
    var fileNumber: UInt64
    var sizeBytes: Int64
    var modificationSeconds: Int64
    var modificationNanoseconds: Int64
}

/// The few file operations where the difference between "not there" and "cannot tell", or between
/// "replaced" and "half replaced", decides whether someone keeps their invoices.
struct StoreFiles {
    var fileManager: FileManager

    /// `FileManager.fileExists` answers false for a file that it is not allowed to look at and for
    /// a link to a disk that is not connected. The store would then look empty and the next save
    /// would replace it. Here only a file that is certainly not there gives false.
    func itemExists(at url: URL) throws -> Bool {
        var information = stat()
        let code = try withPath(of: url) { path in
            lstat(path, &information) == 0 ? 0 : errno
        }
        switch code {
        case 0: return true
        case ENOENT, ENOTDIR: return false
        default: throw Self.error(code: code, at: url)
        }
    }

    /// Follows links, because the size of a link says nothing about the file.
    func sizeBytes(at url: URL) throws -> Int64 {
        var information = stat()
        let code = try withPath(of: url) { path in
            stat(path, &information) == 0 ? 0 : errno
        }
        guard code == 0 else { throw Self.error(code: code, at: url) }
        return Int64(information.st_size)
    }

    /// What tells one state of a file from the next, or `nil` when there is no file. Both programs
    /// replace the store as a whole, which gives it a new number in the file system each time.
    func identity(at url: URL) throws -> FileIdentity? {
        var information = stat()
        let code = try withPath(of: url) { path in
            stat(path, &information) == 0 ? 0 : errno
        }
        switch code {
        case 0:
            return FileIdentity(
                fileNumber: UInt64(information.st_ino),
                sizeBytes: Int64(information.st_size),
                modificationSeconds: Int64(information.st_mtimespec.tv_sec),
                modificationNanoseconds: Int64(information.st_mtimespec.tv_nsec)
            )
        case ENOENT, ENOTDIR:
            return nil
        default:
            throw Self.error(code: code, at: url)
        }
    }

    /// Puts a copy of one file in the place of another in a single step.
    ///
    /// Deleting the old file and then copying leaves nothing when the copy fails, and on a disk
    /// that ignores case, "Store.json" and "store.json" are one file, so that the delete takes the
    /// source away too. The copy is made next to the target first and renamed over it once it is
    /// complete.
    func replaceItem(at targetURL: URL, withCopyOf sourceURL: URL) throws {
        let copyURL = targetURL.deletingLastPathComponent()
            .appendingPathComponent(".invoicegen-\(UUID().uuidString).tmp")
        precondition(copyURL != targetURL)
        do {
            // Copy the file and not a link to it. A backup that links to the store is no backup.
            try fileManager.copyItem(at: sourceURL.resolvingSymlinksInPath(), to: copyURL)
            try renameItem(at: copyURL, to: targetURL)
        } catch {
            // The first error is the one to report. If the copy cannot be removed either, a hidden
            // file stays behind that nothing reads.
            try? fileManager.removeItem(at: copyURL)
            throw error
        }
    }

    private func renameItem(at sourceURL: URL, to targetURL: URL) throws {
        let code = try withPath(of: sourceURL) { source in
            try withPath(of: targetURL) { target in
                rename(source, target) == 0 ? 0 : errno
            }
        }
        guard code == 0 else { throw Self.error(code: code, at: targetURL) }
    }

    /// The body returns the error code itself, because anything that runs after it may change
    /// `errno`.
    private func withPath(
        of url: URL,
        _ body: (UnsafePointer<CChar>) throws -> Int32
    ) throws -> Int32 {
        precondition(url.isFileURL)
        return try url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return EINVAL }
            return try body(path)
        }
    }

    /// Foundation has sentences with the file name in them for the two common cases.
    private static func error(code: Int32, at url: URL) -> Error {
        precondition(code != 0)
        switch code {
        case ENOENT: return CocoaError.error(.fileReadNoSuchFile, url: url)
        case EACCES, EPERM: return CocoaError.error(.fileReadNoPermission, url: url)
        default: return POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }
}
