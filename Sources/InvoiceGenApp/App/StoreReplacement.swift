import Foundation

enum StoreReplacementRequest: Equatable {
    case reloadFromDisk
    case sampleData
    case backup(URL)

    var actionTitle: String {
        switch self {
        case .reloadFromDisk: return "Reload From Disk"
        case .sampleData: return "Seed Sample Data"
        case .backup: return "Restore Backup"
        }
    }
}

struct PendingStoreReplacement: Equatable {
    let sceneID: UUID
    let request: StoreReplacementRequest
}

struct StoreReplacementFeedback: Equatable, Identifiable {
    let id = UUID()
    let sceneID: UUID
    let message: String
    let isError: Bool
}
