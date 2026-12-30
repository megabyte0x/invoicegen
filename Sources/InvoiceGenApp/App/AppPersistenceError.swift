import Foundation

enum AppPersistenceError: LocalizedError {
    case storeWasNotLoaded
    case committedEntityMissing

    var errorDescription: String? {
        switch self {
        case .storeWasNotLoaded:
            return "Local Invoice did not save because the local store could not be loaded. "
                + "Fix or reload the store file before saving, or use Seed Sample Data to "
                + "intentionally replace it."
        case .committedEntityMissing:
            return "The saved item could not be reloaded."
        }
    }
}
