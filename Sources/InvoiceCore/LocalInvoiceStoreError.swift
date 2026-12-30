import Foundation

public enum LocalInvoiceStoreError: LocalizedError, Equatable {
    case storeTooLarge(path: String, sizeBytes: Int64)
    case schemaVersionTooNew(Int64)
    case encodingNotReadable

    public var errorDescription: String? {
        switch self {
        case .storeTooLarge(let path, let sizeBytes):
            return "The file \(path) has \(sizeBytes) bytes. An invoice store has at most "
                + "\(Limits.storeSizeBytesMax) bytes, so this is probably another file."
        case .schemaVersionTooNew(let version):
            return "This store has format \(version), which is newer than format "
                + "\(InvoiceBook.schemaVersionCurrent). Update InvoiceGen to open it. "
                + "Nothing was changed."
        case .encodingNotReadable:
            return "InvoiceGen did not save, because it could not read back what it was about to "
                + "write. The store on disk is unchanged."
        }
    }
}
