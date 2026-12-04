import Foundation
import Testing

/// Android's PhoneSetupRowsTest: Phone setup › Custom in the row pattern (adam's approved mock-up, 30 Nov). Read from the
/// Swift source, as the other wiring tests do. iOS leaves out the CPU build, cores and strict-cores rows (one build, no
/// thread affinity), so the choices checked are the ones the screen has.
struct PhoneSetupRowsTests {
    private func rows() throws -> String {
        let s = try AppSource.text("App/Features/Settings/EngineTweaksScreen.swift")
        return try AppSource.slice(s, after: "struct EngineTweakRows: View {", before: "\n/// A number with Auto")
    }

    @Test func numbersGetAnAutoSwitchAndASliderChoicesAPickerNoChipsLeft() throws {
        let r = try rows()
        for k in ["Threads", "Prompt Threads", "Context Size", "Prompt Batch", "Micro-Batch", "Time Limit"] {
            #expect(r.contains("AutoSliderRow(\n                label: String(localized: \"\(k)\")"), "\(k)")
        }
        for k in ["KV Cache", "Flash Attention", "Weights", "Repacking", "Thinking", "Stream Experts"] {
            #expect(r.contains("Picker(\"\(k)\""), "\(k)")
        }
        #expect(r.contains("DrillDownPicker("))
        #expect(!r.contains("Show Every Setting"))
        #expect(!r.contains("autoLabel("))
    }

    @Test func thePresetIsAPickerOnTopBalancedFirstCustomWhenARowDiffers() throws {
        let r = try rows()
        #expect(r.contains("TweakPreset.menu.map"))
        #expect(r.contains("preset.map(Self.presetName) ?? String(localized: \"Custom\")"))
        let preset = try #require(r.range(of: "title: \"Preset\""))
        let threads = try #require(r.range(of: "String(localized: \"Threads\")"))
        #expect(preset.lowerBound < threads.lowerBound)
        // Fastest's heat card stays.
        #expect(r.contains("Fastest answers. The \\(Platform.deviceNoun) gets warmer"))
        #expect(r.contains(".alert(Self.presetName(.run), isPresented: $warningRun)"))
        let menu = try AppSource.text("Sources/BoarCore/TweakPresets.swift")
        #expect(menu.contains("public static let menu: [TweakPreset] = [.path, .run, .forage, .cool]"))
    }

    @Test func threeGroupsInOrderThenResetAllAsABorderedButton() throws {
        let r = try rows()
        let speed = try #require(r.range(of: "Text(\"Speed\")")).lowerBound
        let memory = try #require(r.range(of: "Text(\"Memory\")")).lowerBound
        let answers = try #require(r.range(of: "Text(\"Answers\")")).lowerBound
        #expect(speed < memory && memory < answers)
        // Each group's title closes its Section, after its rows.
        func at(_ k: String) throws -> String.Index { try #require(r.range(of: k)).lowerBound }
        let threads = try at("String(localized: \"Threads\")"), context = try at("String(localized: \"Context Size\")")
        let limit = try at("String(localized: \"Time Limit\")")
        #expect(threads < speed && speed < context && context < memory && memory < limit && limit < answers)
        #expect(r.contains("Button(\"Reset All to Auto\") { save(EngineTweaks()) }\n                .buttonStyle(.bordered)\n                .disabled(tw.isAuto)"))
    }

    @Test func itsWordsAreInEnglishAndPortuguese() throws {
        for (k, pt) in [("%@ (Auto)", "%@ (Auto)"), ("Auto · %@", "Auto · %@"), ("Custom", "Personalizado"),
                        ("Speed", "Velocidade"), ("Memory", "Memória"), ("Answers", "Respostas"), ("Preset", "Predefinição")] {
            #expect(try AppSource.portuguese(k) == pt, "\(k)")
        }
    }
}
