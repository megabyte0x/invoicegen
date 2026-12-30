import SwiftUI

struct RuneyButtonStyle: ButtonStyle {
    enum Variant {
        case secondary
        case prominent
        case success
        case destructive
        case destructiveIcon
    }

    var variant: Variant = .secondary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(labelFont)
            .foregroundStyle(foregroundStyle)
            .padding(.horizontal, isIcon ? 6 : 12)
            .padding(.vertical, isIcon ? 5 : 7)
            .frame(minHeight: 30)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(backgroundStyle)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: variant == .prominent ? 0 : 1)
            }
            .opacity(configuration.isPressed ? 0.72 : 1.0)
    }

    private var isIcon: Bool {
        variant == .destructiveIcon
    }

    private var labelFont: Font {
        isIcon ? .body : .body.weight(.medium)
    }

    private var foregroundStyle: Color {
        switch variant {
        case .prominent, .success, .destructive: return .white
        case .destructiveIcon: return .runeyDestructive
        case .secondary: return .runeyPrimary
        }
    }

    private var backgroundStyle: Color {
        switch variant {
        case .prominent, .success: return .runeyAccent
        case .destructive: return .runeyDestructive
        case .destructiveIcon: return .runeyDestructive.opacity(0.10)
        case .secondary: return .runeySecondary
        }
    }

    private var borderColor: Color {
        switch variant {
        case .prominent: return .runeyAccent.opacity(0.75)
        case .success: return .runeySuccess.opacity(0.75)
        case .destructive: return .runeyDestructive.opacity(0.75)
        case .destructiveIcon: return .runeyDestructive.opacity(0.18)
        case .secondary: return .runeyBorder.opacity(0.75)
        }
    }
}

/// A button with an icon that can fill the width of its card.
struct RuneyLabelButton: View {
    var title: String
    var systemImage: String
    var variant: RuneyButtonStyle.Variant
    var fullWidth: Bool
    var action: () -> Void

    init(
        _ title: String,
        systemImage: String,
        variant: RuneyButtonStyle.Variant = .secondary,
        fullWidth: Bool,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.variant = variant
        self.fullWidth = fullWidth
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(maxWidth: fullWidth ? .infinity : nil, alignment: .leading)
        }
        .buttonStyle(RuneyButtonStyle(variant: variant))
    }
}
