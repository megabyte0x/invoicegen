import Foundation

public enum InvoiceExportNaming {
    private static let stemFallback = "invoice"

    public static func pdfFileName(for invoice: Invoice) -> String {
        "\(pdfFileStem(for: invoice)).pdf"
    }

    /// The invoice number with every run of other characters turned into one dash. A number may
    /// hold a slash or a leading dot, which would make a directory or a hidden file.
    public static func pdfFileStem(for invoice: Invoice) -> String {
        let number = invoice.number.trimmingCharacters(in: .whitespacesAndNewlines)
        var stem = ""
        var previousIsSeparator = false
        for scalar in number.unicodeScalars {
            if isAllowed(scalar) {
                stem.unicodeScalars.append(scalar)
                previousIsSeparator = false
            } else if !previousIsSeparator {
                stem.append("-")
                previousIsSeparator = true
            }
        }

        let trimmed = stem.trimmingCharacters(in: CharacterSet(charactersIn: "-._"))
        precondition(!trimmed.contains("/"))
        precondition(!trimmed.hasPrefix("."))
        return trimmed.isEmpty ? stemFallback : trimmed
    }

    private static func isAllowed(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "0"..."9", "A"..."Z", "a"..."z", "-", "_", ".": return true
        default: return false
        }
    }
}
