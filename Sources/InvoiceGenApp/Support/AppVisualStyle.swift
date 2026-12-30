import SwiftUI

/// The system colors follow light and dark mode and the accent color of the Mac. The others are
/// for status, which must look the same everywhere.
extension Color {
    static let runeyPrimary = Color(nsColor: .labelColor)
    static let runeySecondary = Color(nsColor: .controlBackgroundColor)
    static let runeyPreviewBackground = Color(nsColor: .underPageBackgroundColor)
    static let runeyBorder = Color(nsColor: .separatorColor)
    static let runeyMuted = Color(nsColor: .secondaryLabelColor)
    static let runeyAccent = Color(nsColor: .controlAccentColor)

    static let runeySuccess = Color(red: 0.49, green: 0.78, blue: 0.28)
    static let runeyDestructive = Color(red: 0.70, green: 0.14, blue: 0.09)
    static let runeyWarning = Color(red: 1.0, green: 0.64, blue: 0.39)
    static let runeyOrange = Color(red: 1.0, green: 0.52, blue: 0.34)
    static let runeyInfo = Color(red: 0.2, green: 0.65, blue: 0.85)
}

struct RuneyCardModifier: ViewModifier {
    var padding: CGFloat = 16
    var isHovered: Bool = false

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.runeySecondary.opacity(isHovered ? 1 : 0.84))
            }
            .runeyBorder(cornerRadius: 8, opacity: 0.55)
    }
}

struct RuneyFieldInputModifier: ViewModifier {
    var width: CGFloat?

    @ViewBuilder
    func body(content: Content) -> some View {
        let styled = content
            .textFieldStyle(.roundedBorder)
            .controlSize(.regular)

        if let width {
            styled.frame(width: width)
        } else {
            styled
        }
    }
}

extension View {
    func runeyCard(padding: CGFloat = 16, isHovered: Bool = false) -> some View {
        modifier(RuneyCardModifier(padding: padding, isHovered: isHovered))
    }

    func runeyFieldInput(width: CGFloat? = nil) -> some View {
        modifier(RuneyFieldInputModifier(width: width))
    }

    /// The hairline around cards, rows and boxes.
    func runeyBorder(cornerRadius: CGFloat, opacity: Double) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.runeyBorder.opacity(opacity), lineWidth: 1)
        }
    }
}

struct RuneyFormLabel: View {
    var title: String

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.runeyMuted)
    }
}

struct TahoeHeaderBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.runeySecondary.opacity(0.88))
            .runeyBorder(cornerRadius: 8, opacity: 0.55)
    }
}

struct LocalBadge: View {
    var body: some View {
        Label("Local database only", systemImage: "lock.fill")
            .font(.caption2.weight(.medium))
            .foregroundStyle(Color.runeyMuted)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.runeySecondary, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(Color.runeyBorder.opacity(0.55), lineWidth: 1)
            }
    }
}
