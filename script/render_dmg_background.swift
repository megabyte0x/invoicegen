// Draws the picture behind the icons in the window of the disk image: a hint to drag the app, an
// arrow, and a tile behind the Applications folder. package_release.sh runs this file as a script:
//
//     swift render_dmg_background.swift <output path> <app name> <width> <height>
//
// The positions fit the ones that package_release.sh gives Finder for the two icons.

import AppKit

main()

func main() {
    let arguments = CommandLine.arguments
    guard arguments.count == 5 else {
        stop("usage: render_dmg_background.swift <output path> <app name> <width> <height>")
    }
    guard let width = Double(arguments[3]), let height = Double(arguments[4]) else {
        stop("the width and the height must be numbers")
    }
    guard width > 0, height > 0 else {
        stop("the width and the height must be more than zero")
    }

    let size = NSSize(width: width, height: height)
    let image = NSImage(size: size)
    image.lockFocus()
    drawPaper(size: size)
    drawHint(appName: arguments[2], size: size)
    drawTile()
    drawArrow()
    image.unlockFocus()

    guard
        let tiffData = image.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiffData),
        let pngData = bitmap.representation(using: .png, properties: [:])
    else {
        stop("could not render the background of the disk image")
    }
    do {
        try pngData.write(to: URL(fileURLWithPath: arguments[1]))
    } catch {
        stop("could not write \(arguments[1]): \(error.localizedDescription)")
    }
}

func drawPaper(size: NSSize) {
    NSColor(calibratedWhite: 0.985, alpha: 1).setFill()
    NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()

    NSColor(calibratedWhite: 0.90, alpha: 0.7).setFill()
    for x in stride(from: 10.0, through: Double(size.width) - 10.0, by: 16.0) {
        for y in stride(from: 10.0, through: Double(size.height) - 10.0, by: 16.0) {
            NSBezierPath(ovalIn: NSRect(x: x, y: y, width: 1.2, height: 1.2)).fill()
        }
    }
}

func drawHint(appName: String, size: NSSize) {
    drawCentered(
        "Drag and drop \(appName) into Applications",
        y: size.height - 78,
        width: size.width,
        font: NSFont.systemFont(ofSize: 18, weight: .semibold),
        color: NSColor(calibratedWhite: 0.38, alpha: 1)
    )
    drawCentered(
        "Then open it from Applications.",
        y: size.height - 103,
        width: size.width,
        font: NSFont.systemFont(ofSize: 12.5, weight: .regular),
        color: NSColor(calibratedWhite: 0.62, alpha: 1)
    )
}

func drawCentered(_ text: String, y: CGFloat, width: CGFloat, font: NSFont, color: NSColor) {
    let attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
    ]
    let attributed = NSAttributedString(string: text, attributes: attributes)
    let textSize = attributed.size()
    let rect = NSRect(
        x: (width - textSize.width) / 2,
        y: y,
        width: textSize.width,
        height: textSize.height
    )
    attributed.draw(in: rect)
}

func drawTile() {
    let rect = NSRect(x: 438, y: 78, width: 250, height: 166)
    let path = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
    NSColor(calibratedWhite: 0.92, alpha: 0.84).setFill()
    path.fill()
    NSColor(calibratedWhite: 0.82, alpha: 1).setStroke()
    path.lineWidth = 1
    path.stroke()
}

func drawArrow() {
    let shaft = NSBezierPath()
    shaft.move(to: NSPoint(x: 330, y: 205))
    shaft.line(to: NSPoint(x: 410, y: 205))
    NSColor.white.withAlphaComponent(0.88).setStroke()
    shaft.lineWidth = 17
    shaft.lineCapStyle = .round
    shaft.stroke()

    let head = NSBezierPath()
    head.move(to: NSPoint(x: 405, y: 238))
    head.line(to: NSPoint(x: 454, y: 205))
    head.line(to: NSPoint(x: 405, y: 172))
    head.close()
    NSColor.white.withAlphaComponent(0.88).setFill()
    head.fill()
}

func stop(_ message: String) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}
