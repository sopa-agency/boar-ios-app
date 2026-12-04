import Foundation

/// The document's font (android engine `labs/PressFont.kt`; adam, 27 Nov: "can we add 3 fonts to be selected by user?"): the
/// device's own faces, so nothing is downloaded and the PDF stays offline. Serif is how Press always printed. Android uses
/// Noto Serif, Roboto and its monospace; here they are Georgia, the system's sans (San Francisco) and Menlo.
public enum PressFont: String, Sendable, CaseIterable {
    case serif, sans, mono

    /// The key it is saved under.
    public var key: String { rawValue }

    /// A saved key back to its font; Serif for none or one this build doesn't know.
    public static func of(_ key: String?) -> PressFont { allCases.first { $0.rawValue == key } ?? .serif }
}
