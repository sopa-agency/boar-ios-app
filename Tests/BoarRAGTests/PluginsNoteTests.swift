import Testing

@testable import BoarRAG

/// A question to BOAR about itself gets this phone's plugins in the prompt: what each does, whether it's on, and where to
/// turn one on (android PluginsNoteTest).
@Suite struct PluginsNoteTests {
    private let plugins = [
        PluginsNote.Plugin(name: "Designer", what: "Draws a picture from a description, offline.", on: false),
        PluginsNote.Plugin(name: "Press", what: "Turns answers into a PDF.", on: true),
    ]

    private func line(_ n: String, _ start: String) -> String { n.split(separator: "\n").first { $0.hasPrefix(start) }.map(String.init) ?? "" }

    @Test func eachPluginWithWhatItDoesAndWhetherItIsOnAndWhereToTurnOneOn() throws {
        let n = try #require(PluginsNote.of(plugins: plugins, pluginsOn: true, pt: false))
        #expect(n.contains("- Designer: OFF. Draws a picture from a description, offline."))
        #expect(n.contains("- Press: on. Turns answers into a PDF."))
        #expect(n.contains("Menu › Plugins"))
    }

    @Test func anOffPluginsLineSaysItMustBeTurnedOnFirstNotThatBoarCanDoItNow() throws {
        let n = try #require(PluginsNote.of(plugins: plugins, pluginsOn: true, pt: false))
        let designer = line(n, "- Designer")
        #expect(designer.contains("turned on first") && designer.contains("Menu › Plugins"))
        #expect(!line(n, "- Press").contains("turned on first"))
        #expect(n.contains("don't say you can do it now"))
        let pt = try #require(PluginsNote.of(plugins: plugins, pluginsOn: true, pt: true))
        #expect(line(pt, "- Designer").contains("precisa ser ligado antes"))
    }

    @Test func withPluginsSwitchedOffInSettingsEveryPluginIsOffAndTheNoteSaysWhereTheSwitchIs() throws {
        let n = try #require(PluginsNote.of(plugins: plugins, pluginsOn: false, pt: false))
        #expect(n.contains("- Press: OFF."))
        #expect(n.contains("Settings › Plugins"))
    }

    @Test func inPortugueseAndNothingWithoutPlugins() throws {
        let n = try #require(PluginsNote.of(plugins: plugins, pluginsOn: true, pt: true))
        #expect(n.contains("- Designer: DESLIGADO.") && n.contains("- Press: ligado.") && n.contains("Menu › Plugins"))
        #expect(PluginsNote.of(plugins: [], pluginsOn: true, pt: false) == nil)
    }

    @Test func thePluginsComeInTheOrderGiven() throws {
        let n = try #require(PluginsNote.of(plugins: plugins, pluginsOn: true, pt: false))
        let names = n.split(separator: "\n").filter { $0.hasPrefix("- ") }.map { $0.dropFirst(2).prefix { $0 != ":" } }
        #expect(names == ["Designer", "Press"])
    }
}
