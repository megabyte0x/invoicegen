import Foundation

/// Opens a message with an attachment in Apple Mail. A link cannot carry an attachment, so this
/// takes a script.
enum InvoiceMailAppleScript {
    private static let mailApplicationPath = "/System/Applications/Mail.app"

    static func compose(draft: InvoiceMailDraft, attachmentURL: URL) throws {
        let scriptSource = source(draft: draft, attachmentURL: attachmentURL)
        guard let script = NSAppleScript(source: scriptSource) else {
            throw InvoiceMailError.scriptNotCompiled
        }

        var errorInfo: NSDictionary?
        script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            throw InvoiceMailError.scriptFailed(
                message: errorInfo[NSAppleScript.errorMessage] as? String
            )
        }
    }

    static func source(draft: InvoiceMailDraft, attachmentURL: URL) -> String {
        precondition(attachmentURL.isFileURL)
        let recipientLines = draft.recipients.map { recipient in
            "\n        make new to recipient at end of to recipients"
                + " with properties {address:\(stringLiteral(recipient))}"
        }
        .joined()
        let mail = stringLiteral(mailApplicationPath)
        let properties = [
            "subject:\(stringLiteral(draft.subject))",
            "content:\(multilineStringExpression(draft.body))",
            "visible:true"
        ]
        .joined(separator: ", ")
        let attachment = "make new attachment with properties {file name:attachmentFile}"
            + " at after the last paragraph"

        return """
        set attachmentFile to POSIX file \(stringLiteral(attachmentURL.path))
        using terms from application \(mail)
            tell application \(mail)
                activate
                set newMessage to make new outgoing message with properties {\(properties)}
                tell newMessage\(recipientLines)
                    \(attachment)
                end tell
            end tell
        end using terms from
        """
    }

    private static func multilineStringExpression(_ text: String) -> String {
        text.components(separatedBy: .newlines)
            .map(stringLiteral)
            .joined(separator: " & return & ")
    }

    /// Everything from the invoice passes through here. Without the escapes, a quotation mark in
    /// the name of a client would end the string and the rest would run as a script.
    private static func stringLiteral(_ text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
