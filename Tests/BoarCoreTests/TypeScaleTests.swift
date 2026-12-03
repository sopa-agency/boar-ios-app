import BoarCore
import Testing

/// Android TypeScaleTest (910c59a4; adam, 1 Dec): the type scale keeps its hierarchy at every text size. At Large the
/// small styles had collapsed to 19 beside a 20 body, at Compact all to 11.
@Suite struct TypeScaleTests {
    private let table: [String: [Int]] = [
        "ui.title": [14, 16, 20], "ui.body": [14, 16, 20], "ui.subtext": [12, 14, 17],
        "ui.caption": [11, 12, 15], "ui.micro": [11, 11, 14],
    ]
    private let scales = ["compact", "standard", "large"]

    @Test func eachStyleHasT9sSizeAtCompactStandardAndLarge() {
        for (style, sizes) in table {
            for (i, scale) in scales.enumerated() {
                #expect(TypeScale.size(style, scale: scale) == sizes[i], "\(style) at \(scale)")
            }
        }
    }

    @Test func microCaptionSubtextAndBodyStayInOrderAtEverySizeNothingUnder11() {
        for scale in scales {
            let s = ["ui.micro", "ui.caption", "ui.subtext", "ui.body"].map { TypeScale.size($0, scale: scale) }
            #expect(s[0] <= s[1] && s[1] < s[2] && s[2] < s[3], "\(scale) \(s)")
            for style in TypeScale.styles { #expect(TypeScale.size(style, scale: scale) >= 11, "\(style) at \(scale)") }
        }
    }

    @Test func monoAndTheBigTitlesFollowTheSameRule() {
        #expect(TypeScale.size("mono.xs", scale: "standard") == 12)
        #expect(TypeScale.size("mono.xs", scale: "large") == 15)
        #expect(TypeScale.size("ui.titleLg", scale: "large") == 24)
        #expect(TypeScale.size("ui.titleLg", scale: "compact") == 18)
    }

    /// Every token has a TypeScale size, so no style falls back to the body's 16 by accident.
    @Test func everyTokenHasASize() {
        #expect(Set(TypeTokens.standard.keys) == TypeScale.styles)
    }
}
