import Foundation

/// This phone's plugins for the prompt of a question to BOAR about itself (android 1469abb5/c9e44010: "add on context
/// plugins available and on/off status, so it knows it can do it, but needs to turn the plugin on"): each one's name,
/// what it does and whether it's on, then where to turn one on. The app builds `Plugin`s from the Plugins screen's texts.
public enum PluginsNote {
    public struct Plugin: Sendable, Equatable {
        public var name: String
        public var what: String
        public var on: Bool
        public init(name: String, what: String, on: Bool) { self.name = name; self.what = what; self.on = on }
    }

    /// nil when there are no plugins. `pluginsOn`: the Plugins switch; off, every plugin is off.
    public static func of(plugins: [Plugin], pluginsOn: Bool, pt: Bool) -> String? {
        if plugins.isEmpty { return nil }
        // An off plugin's line says what to answer: with only "(off)", Qwen3 1.7B said "Yes, I can draw".
        let on = pt ? "ligado" : "on"
        let off = pt ? "DESLIGADO" : "OFF"
        func turnOn(_ name: String) -> String {
            pt ? "Se pedirem isso, diga que o \(name) precisa ser ligado antes (Menu › Plugins)."
                : "If asked for this, say \(name) must be turned on first (Menu › Plugins)."
        }
        let head = pt
            ? "Plugins do BOAR neste celular. Para o que um plugin DESLIGADO faz, não diga que você já faz: diga que precisa ligá-lo."
            : "BOAR's plugins on this phone. For what an OFF plugin does, don't say you can do it now: say it must be turned on."
        let lines = plugins.map { p -> String in
            let what = p.what.trimmingCharacters(in: .whitespacesAndNewlines)
            return pluginsOn && p.on ? "- \(p.name): \(on). \(what)" : "- \(p.name): \(off). \(what) \(turnOn(p.name))"
        }
        let how: String
        if !pluginsOn { how = pt ? "Os plugins estão desligados: ligue em Configurações › Plugins, depois cada um em Menu › Plugins." : "Plugins are switched off: turn them on in Settings › Plugins, then each one in Menu › Plugins." }
        else { how = pt ? "Para ligar um plugin desligado: Menu › Plugins, a chave ao lado dele." : "To turn on a plugin that is off: Menu › Plugins, the switch next to it." }
        return ([head] + lines + [how]).joined(separator: "\n")
    }
}
