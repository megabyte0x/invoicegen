import Foundation

/// Where the store is. The command line tool looks in the same places.
extension LocalInvoiceStore {
    public static func defaultStoreURL(environment: [String: String]) -> URL {
        if let path = storePathOverride(environment: environment) {
            return fileURL(path: path)
        }

        #if os(macOS)
        if let home = value("HOME", in: environment) {
            return fileURL(path: home)
                .appendingPathComponent("Documents", isDirectory: true)
                .appendingPathComponent("InvoiceGen", isDirectory: true)
                .appendingPathComponent("store.json")
        }
        if let documents = userDirectory(.documentDirectory) {
            return documents
                .appendingPathComponent("InvoiceGen", isDirectory: true)
                .appendingPathComponent("store.json")
        }
        #endif

        return dataHomeStoreURL(environment: environment)
    }

    /// The place before the store moved to Documents, or `nil` where there never was one. Someone
    /// who names a path gets that path, so nothing is moved into it.
    static func legacyStoreURL(environment: [String: String]) -> URL? {
        guard storePathOverride(environment: environment) == nil else { return nil }

        #if os(macOS)
        if let home = value("HOME", in: environment) {
            return fileURL(path: home)
                .appendingPathComponent("Library/Application Support/InvoiceGen", isDirectory: true)
                .appendingPathComponent("store.json")
        }
        if let applicationSupport = userDirectory(.applicationSupportDirectory) {
            return applicationSupport
                .appendingPathComponent("InvoiceGen", isDirectory: true)
                .appendingPathComponent("store.json")
        }
        #endif

        return nil
    }

    private static func dataHomeStoreURL(environment: [String: String]) -> URL {
        let directoryName = "invoicegen-app"
        if let dataHome = value("XDG_DATA_HOME", in: environment) {
            return fileURL(path: dataHome)
                .appendingPathComponent(directoryName, isDirectory: true)
                .appendingPathComponent("store.json")
        }
        return URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent(".local/share/\(directoryName)", isDirectory: true)
            .appendingPathComponent("store.json")
    }

    private static func storePathOverride(environment: [String: String]) -> String? {
        value("INVOICEGEN_APP_STORE", in: environment)
    }

    /// An empty variable counts as one that is not set, as it does in a shell.
    private static func value(_ name: String, in environment: [String: String]) -> String? {
        guard let value = environment[name] else { return nil }
        return value.isEmpty ? nil : value
    }

    private static func fileURL(path: String) -> URL {
        URL(fileURLWithPath: NSString(string: path).expandingTildeInPath)
    }

    private static func userDirectory(_ directory: FileManager.SearchPathDirectory) -> URL? {
        FileManager.default.urls(for: directory, in: .userDomainMask).first
    }
}
