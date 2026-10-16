import SwiftUI

/// The two BOAR themes (android `ThemeTokens`): Campfire and Moonlight, Moonlight by default. Their colors live in the
/// asset catalog (`Moonlight/Accent`, `Campfire/Background`, …): the dark appearance carries the Android tokens, the
/// light appearance a derived palette with the same hues at readable contrast.
struct BoarTheme: Identifiable, Hashable, Sendable {
    static let defaultId = "moonlight"
    static let all = [BoarTheme(id: "campfire"), BoarTheme(id: "moonlight")]

    let id: String

    init(id: String?) {
        self.id = id == "campfire" ? "campfire" : Self.defaultId
    }

    var name: String { id == "campfire" ? String(localized: "Campfire") : String(localized: "Moonlight") }
    var icon: String { id == "campfire" ? "🔥" : "🌙" }
    private var folder: String { id == "campfire" ? "Campfire" : "Moonlight" }

    private func color(_ token: String) -> Color { Color("\(folder)/\(token)") }

    /// emerald500: buttons, the send arrow, the assistant's name.
    var accent: Color { color("Accent") }
    /// cyan500: sources and citations.
    var accentSecondary: Color { color("AccentSecondary") }
    /// bgTerminal: behind the chat.
    var background: Color { color("Background") }
    /// bgSurface: the assistant's bubble.
    var surface: Color { color("Surface") }
    /// bgCard: cards (suggestions, packages).
    var card: Color { color("Card") }
    /// bgCardHover: the user's bubble.
    var userBubble: Color { color("UserBubble") }
    var border: Color { color("Border") }
    var textPrimary: Color { color("TextPrimary") }
    var textSecondary: Color { color("TextSecondary") }
    var danger: Color { color("Danger") }
    var warning: Color { color("Warning") }
    /// The ambient light: Moonlight's moon, Campfire's embers.
    var glow: Color { color("Glow") }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = BoarTheme(id: nil)
}

extension EnvironmentValues {
    var boarTheme: BoarTheme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Brand type (android `BrandType`): Baloo 2 for titles, Lexend for everything read, the system monospace for code
/// and numbers. Every face scales with Dynamic Type through `relativeTo:`.
enum BrandFont {
    /// The empty state's "BOAR".
    static let headline = Font.custom("Baloo2-ExtraBold", size: 34, relativeTo: .largeTitle)
    static let titleLarge = Font.custom("Baloo2-ExtraBold", size: 24, relativeTo: .title)
    static let title = Font.custom("Baloo2-Bold", size: 20, relativeTo: .title3)
    static let titleSmall = Font.custom("Baloo2-Bold", size: 17, relativeTo: .headline)
    static let bodyLarge = Font.custom("Lexend-Regular", size: 17, relativeTo: .body)
    static let body = Font.custom("Lexend-Regular", size: 16, relativeTo: .body)
    static let bodyMedium = Font.custom("Lexend-Medium", size: 16, relativeTo: .body)
    static let bodyBold = Font.custom("Lexend-Bold", size: 16, relativeTo: .body)
    static let subtext = Font.custom("Lexend-Regular", size: 14, relativeTo: .subheadline)
    static let caption = Font.custom("Lexend-Regular", size: 13, relativeTo: .caption)
    static let captionMedium = Font.custom("Lexend-Medium", size: 13, relativeTo: .caption)
    static let captionSemibold = Font.custom("Lexend-SemiBold", size: 13, relativeTo: .caption)
    static let mono = Font.system(.caption, design: .monospaced)
    static let monoSmall = Font.system(.caption2, design: .monospaced)
    static let code = Font.system(.callout, design: .monospaced)
}

/// The theme's ambient light behind the chat (components/Ambient.tsx): Moonlight's faint moon at the top right,
/// Campfire's ember glow rising from the bottom.
struct AmbientBackground: View {
    @Environment(\.boarTheme) private var theme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            theme.background
            if theme.id == "moonlight" {
                GeometryReader { geo in
                    Circle()
                        .fill(theme.glow.opacity(scheme == .dark ? 0.13 : 0.18))
                        .frame(width: 110, height: 110)
                        .position(x: geo.size.width + 15, y: 175)
                }
            } else {
                EllipticalGradient(
                    stops: [.init(color: theme.glow.opacity(0.25), location: 0), .init(color: theme.glow.opacity(0.06), location: 0.45), .init(color: .clear, location: 0.7)],
                    center: .bottom, startRadiusFraction: 0, endRadiusFraction: 0.9
                )
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
