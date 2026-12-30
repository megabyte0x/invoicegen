import Foundation

/// Why a mail could not be prepared. The sentence goes into an alert after "Could not prepare".
enum InvoiceMailError: LocalizedError, Equatable {
    case scriptNotCompiled
    case scriptFailed(message: String?)
    case browserNotOpened
    case attachmentNotRevealed

    var errorDescription: String? {
        switch self {
        case .scriptNotCompiled:
            return "Mail could not compile the invoice email script."
        case .scriptFailed(let message):
            return message ?? "Mail could not create the invoice email."
        case .browserNotOpened:
            return "Could not open the browser email composer."
        case .attachmentNotRevealed:
            return "Could not reveal the temporary invoice PDF."
        }
    }
}
