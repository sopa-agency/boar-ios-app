import BoarCore
import Foundation
import Testing

/// Parity with Android's theme (Fixtures/golden/theme/theme-tokens.json, exported from ThemeTokens.kt and
/// ExtraThemes.kt by scripts/export-theme-tokens.py).
struct ThemeTokensTests {
    nonisolated(unsafe) static let fixture: [String: Any] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Fixtures/golden/theme/theme-tokens.json")
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return obj
    }()

    static var themes: [[String: Any]] { fixture["themes"] as? [[String: Any]] ?? [] }

    /// Boar Avatars' themes as Compose computes them on the JVM (scripts/export-vault-themes.sh).
    nonisolated(unsafe) static let vaultThemes: [[String: Any]] = {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Fixtures/golden/theme/vault-themes.json")
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return obj
    }()

    @Test func everyPaletteMatchesKotlin() throws {
        #expect(Self.themes.count == 3)
        #expect(Self.vaultThemes.map { $0["id"] as? String } == ThemeTokens.extras.map(\.id))
        for theme in Self.themes + Self.vaultThemes {
            let id = try #require(theme["id"] as? String)
            let palette = try #require(ThemeTokens.all.first { $0.id == id }, "missing palette \(id)")
            #expect(palette.name == theme["name"] as? String)
            #expect(palette.icon == theme["icon"] as? String)
            #expect(palette.light == theme["light"] as? Bool)
            let colors = try #require(theme["colors"] as? [String: String])
            let tokens = palette.tokens
            #expect(tokens.count == 59, "\(id) has \(tokens.count) tokens")
            #expect(Set(tokens.map(\.name)) == Set(colors.keys), "\(id) token names differ")
            for (name, color) in tokens {
                #expect(color.description == colors[name], "\(id).\(name): \(color) vs \(colors[name] ?? "nil")")
            }
        }
    }

    @Test func defaultAndLookup() {
        #expect(ThemeTokens.defaultId == Self.fixture["defaultId"] as? String)
        #expect(ThemeTokens.byId(nil).id == "moonlight")
        #expect(ThemeTokens.byId("campfire").id == "campfire")
        #expect(ThemeTokens.byId("paper").light)
        #expect(ThemeTokens.byId("no-such-theme").id == "moonlight")
        #expect(ThemeTokens.base.map(\.id) == ["campfire", "moonlight"])
    }

    @Test func themeChoice() {
        // Unset and "system" follow the device; Android's ids round-trip.
        #expect(ThemeChoice(storedId: nil) == .system)
        #expect(ThemeChoice(storedId: "system") == .system)
        #expect(ThemeChoice.system.storedId == "system")
        for id in ["campfire", "moonlight", "paper"] {
            #expect(ThemeChoice(storedId: id) == .theme(id))
            #expect(ThemeChoice(storedId: id).storedId == id)
        }
        // Older iOS builds stored the appearance.
        #expect(ThemeChoice(storedId: "light") == .theme("paper"))
        #expect(ThemeChoice(storedId: "dark") == .theme("moonlight"))
        // A Vault theme keeps its id; one this app has no palette for falls back to Moonlight, like Android's lookup.
        #expect(ThemeChoice(storedId: "tactical_red") == .theme("tactical_red"))
        #expect(ThemeChoice(storedId: "neon_pink") == .theme("moonlight"))
        // "system" is unknown to Android, which falls back to its default.
        #expect(ThemeTokens.byId(ThemeChoice.system.storedId).id == ThemeTokens.defaultId)

        #expect(ThemeChoice.system.palette(dark: true).id == "moonlight")
        #expect(ThemeChoice.system.palette(dark: false).id == "paper")
        #expect(ThemeChoice.theme("campfire").palette(dark: false).id == "campfire")

        // Every theme is listed whatever the current one (Android 2.2.0), System first.
        let every = [ThemeChoice.system] + ThemeTokens.all.map { ThemeChoice.theme($0.id) }
        #expect(ThemeChoice.choices(current: .system) == every)
        #expect(ThemeChoice.choices(current: .theme("campfire")) == every)
        #expect(ThemeChoice.choices(current: .theme("paper")) == every)
    }

    /// Android's ThemesOpenTest (e0c6cc6f, 53615742; adam, Dec 3 and 8): every theme is listed and applies, and Paper, the one
    /// light theme, is third, right after Campfire and Moonlight.
    @Test func everyThemeIsOpenAndPaperComesRightAfterTheTwoBuiltInOnes() {
        #expect(ThemeTokens.all.map(\.id) == ["campfire", "moonlight", "paper", "tactical_red", "hacker_green", "stealth_mono",
                                              "nomad_moss", "quantum_cyan", "solarpunk_gold"])
        #expect(ThemeTokens.extras.first?.id == "paper")
        #expect(ThemeTokens.all.filter(\.light).map(\.id) == ["paper"])
        // A stored Boar Avatars theme applies as it is, with no Boarverse in the way.
        #expect(ThemeChoice(storedId: "tactical_red").palette(dark: true).id == "tactical_red")
    }

    @Test func spacingAndRadii() throws {
        let spacing = try #require(Self.fixture["spacing"] as? [String: Int])
        let ours: [String: Double] = ["xxs": Spacing.xxs, "xs": Spacing.xs, "sm": Spacing.sm, "md": Spacing.md,
                                      "base": Spacing.base, "lg": Spacing.lg, "xl": Spacing.xl, "xxl": Spacing.xxl,
                                      "xxxl": Spacing.xxxl]
        #expect(spacing.mapValues(Double.init) == ours)
        let radii = try #require(Self.fixture["radii"] as? [String: Int])
        let ourRadii: [String: Double] = ["xs": Radii.xs, "sm": Radii.sm, "md": Radii.md, "lg": Radii.lg,
                                          "xl": Radii.xl, "xxl": Radii.xxl, "full": Radii.full]
        #expect(radii.mapValues(Double.init) == ourRadii)
    }

    @Test func typeScalesMatchKotlin() throws {
        let type = try #require(Self.fixture["type"] as? [String: [String: [String: Any]]])
        #expect(Set(type.keys) == ["standard"])   // one base set since 910c59a4
        for scale in ["standard"] {
            let expected = try #require(type[scale])
            let ours = TypeTokens.specs(scale)
            #expect(Set(ours.keys) == Set(expected.keys), "\(scale) style names differ")
            for (name, e) in expected {
                let spec = try #require(ours[name])
                #expect(spec.family == e["family"] as? String, "\(scale) \(name) family")
                #expect(spec.size == (e["size"] as? NSNumber)?.floatValue, "\(scale) \(name) size")
                #expect(spec.lineHeight == (e["lineHeight"] as? NSNumber)?.floatValue, "\(scale) \(name) line")
                #expect(spec.weight == e["weight"] as? Int, "\(scale) \(name) weight")
                #expect(spec.letterSpacing == (e["letterSpacing"] as? NSNumber)?.floatValue, "\(scale) \(name) tracking")
            }
        }
    }

    @Test func brandFaces() {
        #expect(BrandType.familyFor("code", weight: 400) == (.monospace, false))
        #expect(BrandType.familyFor("display", weight: 700) == (.baloo700, false))
        #expect(BrandType.familyFor("display", weight: 900) == (.baloo800, false))
        #expect(BrandType.familyFor("sans-serif", weight: 800) == (.baloo800, false))
        #expect(BrandType.familyFor("monospace", weight: 400) == (.lexend400, true))
        #expect(BrandType.familyFor("monospace", weight: 600) == (.lexend600, true))
        #expect(BrandType.familyFor("sans-serif", weight: 500) == (.lexend500, false))
        #expect(BrandType.familyFor(nil, weight: 700) == (.lexend700, false))
    }

    /// Worked by hand from Theme.kt's brandStyle (TypeScale size; line height from the Standard ratio, Math.round).
    @Test func resolvedStyles() throws {
        let body = try #require(BrandType.style("ui.body", scale: "standard"))
        #expect(body.size == 16 && body.lineHeight == 24 && body.face == .lexend400 && !body.tabular)
        let monoMd = try #require(BrandType.style("mono.md", scale: "compact"))
        #expect(monoMd.size == 14 && monoMd.lineHeight == 19 && monoMd.face == .lexend600 && monoMd.tabular)
        let headline = try #require(BrandType.style("ui.headline", scale: "large"))
        #expect(headline.size == 29 && headline.lineHeight == 36 && headline.face == .baloo800 && headline.letterSpacing == -0.3)
        let title = try #require(BrandType.style("ui.title", scale: nil))
        #expect(title.size == 16 && title.lineHeight == 22 && title.face == .baloo700)
        let micro = try #require(BrandType.style("ui.micro", scale: "large"))
        #expect(micro.size == 14 && micro.lineHeight == 18)   // 11 × 1.2 = 13.2 → 14 (up at Large); 13 × 14 / 10 = 18.2
        #expect(BrandType.style("ui.nope", scale: nil) == nil)
    }
}
