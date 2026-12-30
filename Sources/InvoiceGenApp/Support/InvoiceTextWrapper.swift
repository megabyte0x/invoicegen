import AppKit

/// Breaks text into the lines that fit a width, with the same rules AppKit uses to draw it.
@MainActor
enum InvoiceTextWrapper {
    static func lines(for text: String, font: NSFont, width: CGFloat) -> [String] {
        precondition(width > 0)
        guard !text.isEmpty else { return [] }

        let textStorage = NSTextStorage(string: text, attributes: [.font: font])
        let layoutManager = NSLayoutManager()
        let textContainer = NSTextContainer(
            containerSize: NSSize(width: width, height: .greatestFiniteMagnitude)
        )
        textContainer.lineFragmentPadding = 0
        textContainer.lineBreakMode = .byWordWrapping
        layoutManager.addTextContainer(textContainer)
        textStorage.addLayoutManager(layoutManager)
        layoutManager.ensureLayout(for: textContainer)

        var lines = fragmentTexts(layoutManager: layoutManager, textContainer: textContainer)
        // AppKit reports no fragment for the empty line after a final line break.
        if text.hasSuffix("\n") {
            lines.append("")
        }
        return lines.isEmpty ? [text] : lines
    }

    private static func fragmentTexts(
        layoutManager: NSLayoutManager,
        textContainer: NSTextContainer
    ) -> [String] {
        // NSString counts in the UTF-16 units of the ranges that the layout manager gives.
        let string = (layoutManager.textStorage?.string ?? "") as NSString
        let glyphRange = layoutManager.glyphRange(for: textContainer)
        var texts: [String] = []
        layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { _, _, _, lineRange, _ in
            let characterRange = layoutManager.characterRange(
                forGlyphRange: lineRange,
                actualGlyphRange: nil
            )
            let line = string.substring(with: characterRange)
            texts.append(line.trimmingCharacters(in: .newlines))
        }
        return texts
    }
}
