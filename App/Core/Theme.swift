import SwiftUI

/// The web app's design tokens (`assets/_theme-variables.scss` in the
/// whatsanalyze repo), with the same names, so a change there has an obvious
/// counterpart here. Sections alternate dark → light → white, and the teal
/// accent is the only brand colour in the chrome.
enum Theme {
    // Surfaces
    static let surfaceDark = Color(hex: "#0d1418")
    static let surfaceDarkRaised = Color(red: 245 / 255, green: 245 / 255, blue: 247 / 255).opacity(0.05)
    static let surfaceLight = Color(hex: "#f5f5f7")
    static let surfaceWhite = Color.white

    // Ink
    static let ink = Color(hex: "#1d1d1f")
    static let inkMuted = ink.opacity(0.68)
    static let inkFaint = ink.opacity(0.45)
    static let inkInvert = Color(hex: "#f5f5f7")
    static let inkInvertMuted = inkInvert.opacity(0.68)
    static let inkInvertFaint = inkInvert.opacity(0.45)

    // Hairlines
    static let border = ink.opacity(0.12)
    static let borderInvert = inkInvert.opacity(0.12)

    // Accent
    static let accent = Color(hex: "#21a68d")
    static let accentLight = Color(hex: "#60d8bd")
    static let accentDark = Color(hex: "#227373")
    static let accentSoft = accent.opacity(0.12)

    // Radii
    static let radiusSmall: CGFloat = 10
    static let radiusMedium: CGFloat = 12
    static let radiusLarge: CGFloat = 16
    static let radiusXL: CGFloat = 20
}

/// The site's primary button: a teal pill with the accent glow
/// (`--wa-shadow-accent`).
struct AccentPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.vertical, 16)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
            .background(Theme.accent, in: .capsule)
            .shadow(color: Theme.accent.opacity(0.35), radius: 15, y: 10)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

/// The secondary button on dark sections: an outlined pill.
struct OutlinePillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.inkInvert)
            .padding(.vertical, 15)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
            .overlay(Capsule().strokeBorder(Theme.borderInvert, lineWidth: 1))
            .background(Theme.surfaceDarkRaised, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
