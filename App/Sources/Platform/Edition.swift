import BoarCore
import Foundation

/// Which edition of the app this build is. BOAR Simple (the `BoarSimple` target, sideloaded from GitHub) compiles the
/// same sources as the full app with the `BOAR_SIMPLE` condition; the few places that compose screens ask here, so the
/// full app stays exactly as it is.
enum Edition {
    static var isSimple: Bool {
        #if BOAR_SIMPLE
        true
        #else
        false
        #endif
    }

    /// The screens a sidebar selection may open in the simple edition: Settings and its About. Models, Knowledge,
    /// Evaluation and Plugins are unreachable there, whatever asks for them (a button, a deep link, a debug argument).
    static func allows(_ screen: AppScreen) -> Bool {
        !isSimple || screen == .settings || screen == .about
    }

    /// Settings → Appearance in the simple edition: System, Light (Paper) and Dark (Moonlight).
    static let appearances: [ThemeChoice] = [.system, .theme(BoarPalette.paper.id), .theme(BoarPalette.moonlight.id)]

    /// The plugins that stay on in the simple edition, as instant-answer tools with no page of their own: Calculator,
    /// Distance, Facts and the carbon-monoxide alert.
    static let simplePlugins: Set<String> = ["calc", "distance", "facts", "cohazard"]
}
