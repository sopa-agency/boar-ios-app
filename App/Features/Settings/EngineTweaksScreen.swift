import BoarCore
import SwiftUI

/// Engine tweaks (android SettingsScreen.kt TweaksSection): every engine knob, Auto by default. A change unloads the
/// model, which reloads with it on the next answer. Reached from Evaluation › Device Setup › Engine.
///
/// iOS: the CPU build picker, the core set and "keep threads on those cores" are left out. One llama.cpp build ships
/// with the app, and Darwin has no thread affinity, so those settings would have no effect here.
struct EngineTweaksScreen: View {
    let services: BoarServices
    let bridge: SettingsBridge

    var body: some View {
        BoarForm {
            EngineTweakRows(services: services, bridge: bridge)
            // Not an engine knob: Reset All to Auto leaves it (android DebugLogRows, under the tweaks).
            DebugLogSection(bridge: bridge)
        }
        .navigationTitle("Engine Tweaks")
        .inlineNavigationTitle()
    }

    static func presetName(_ p: TweakPreset) -> String {
        switch p {
        case .run: String(localized: "Fastest")
        case .path: String(localized: "Balanced (Auto)")
        case .forage: String(localized: "Battery Saver")
        case .cool: String(localized: "Cool Down")
        }
    }

    static func presetNote(_ p: TweakPreset) -> String {
        switch p {
        case .run: String(localized: "The fastest answers, with more heat and battery use.")
        case .path: String(localized: "What we measured best on real phones. Balanced.")
        case .forage: String(localized: "Cooler and easier on the battery. Slower answers.")
        case .cool: String(localized: "For a hot \(Platform.deviceNoun). The slowest answers.")
        }
    }
}

/// The engine's rows (android `EngineRows`, DeviceSetup.kt): the preset, then threads, memory, loading and answers. The
/// chat's setup on Engine Tweaks; a `draft` in the evaluation wizard's Custom step (BOAR-82), for one run only.
struct EngineTweakRows: View {
    let services: BoarServices
    let bridge: SettingsBridge
    /// The wizard's Custom setup: the rows edit it, and `onDraft` gets each change.
    var draft: EngineTweaks? = nil
    var onDraft: ((EngineTweaks) -> Void)? = nil

    private var tweaks: EngineTweaks { draft ?? bridge.read { $0.engineTweaks } }

    private func save(_ next: EngineTweaks) {
        // A draft never writes the chat's settings or reloads its model (adam, Nov 28: "it started without asking me").
        if let onDraft { onDraft(next); return }
        services.settings.engineTweaks = next
        // Boar Avatars: a tweak set to anything but Auto (android SettingsScreen TweaksSection).
        if !next.isAuto { services.vault.record { $0.tweaksChanged = true } }
        bridge.touch()
        services.reloadForTweaks()
    }

    private func binding<T>(_ keyPath: WritableKeyPath<EngineTweaks, T>) -> Binding<T> {
        Binding(get: { tweaks[keyPath: keyPath] }, set: { v in var t = tweaks; t[keyPath: keyPath] = v; save(t) })
    }

    private func updated<T>(_ tw: EngineTweaks, _ keyPath: WritableKeyPath<EngineTweaks, T>, _ v: T) -> EngineTweaks {
        var t = tw; t[keyPath: keyPath] = v; return t
    }

    /// A choice row's first option names its Auto value: "Mapped (Auto)".
    private func valueAuto(_ value: String) -> String { String(localized: "\(value) (Auto)") }

    /// Fastest, picked for the first time: its heat and battery warning first (android `runPresetWarned`).
    @State private var warningRun = false

    private func choose(_ p: TweakPreset, _ tw: EngineTweaks) {
        if p == .run && !services.settings.runPresetWarned { warningRun = true } else { save(p.applyTo(tw)) }
    }

    /// The warning, with a line for a phone under 8 GB, where large models may run out of memory.
    private var runWarning: String {
        let base = String(localized: "Fastest answers. The \(Platform.deviceNoun) gets warmer and uses more battery, and answers have no time limit (use Stop). Best while charging.")
        guard services.totalRamBytes < 8 * 1_000_000_000 else { return base }
        return base + "\n\n" + String(localized: "This \(Platform.deviceNoun) has less than 8 GB of RAM: large models may run out of memory.")
    }

    private static func presetName(_ p: TweakPreset) -> String { EngineTweaksScreen.presetName(p) }
    private static func presetNote(_ p: TweakPreset) -> String { EngineTweaksScreen.presetNote(p) }

    var body: some View {
        let tw = tweaks
        let auto = EngineTweaks().resolve(services.topology, totalRamBytes: services.totalRamBytes).params
        let resolved = tw.resolve(services.topology, totalRamBytes: services.totalRamBytes)
        let n = services.topology.cores.count
        let preset = TweakPreset.of(tw)
        let coreSteps = (1...max(n, 1)).map { ($0, "\($0)") }
        let autoSeconds = Int(EngineTweaks.autoStageTimeoutMs(nPredict: services.settings.maxTokens) / 1000)
        let autoMinutes = Int((Double(autoSeconds) / 60).rounded())
        Section {
            DrillDownPicker(
                title: "Preset",
                selection: Binding(get: { preset }, set: { p in if let p { choose(p, tw) } }),
                options: TweakPreset.menu.map { p in
                    DrillDownOption(value: Optional(p), title: Text(verbatim: Self.presetName(p)), symbol: p.symbol)
                } + (preset == nil ? [DrillDownOption(value: nil, title: Text("Custom"), symbol: "slider.horizontal.3")] : [])
            ) {
                Text("Preset")
            } current: {
                Text(preset.map(Self.presetName) ?? String(localized: "Custom"))
            }
            // On the row, not a Section: in a Form a Section's modifiers can be copied to each row.
            .alert(Self.presetName(.run), isPresented: $warningRun) {
                Button("Run") {
                    services.settings.runPresetWarned = true
                    save(TweakPreset.run.applyTo(tweaks))
                }
                Button("Keep Balanced", role: .cancel) {}
            } message: {
                Text(runWarning)
            }
        } footer: {
            BoarFooter {
                Text(preset.map(Self.presetNote) ?? String(localized: "Custom: your own settings below. Pick a preset to start over from it."))
            }
        }

        // Speed, Memory and Answers: numbers say "Auto · 4" beside an Auto switch (off, a slider over the values the row
        // always allowed, from the Auto value); choices are pickers whose first option names its Auto value (android
        // `AutoSliderRow` / `ValueRow`, DeviceSetup.kt `EngineRows`).
        Section {
            AutoSliderRow(
                label: String(localized: "Threads"), steps: coreSteps, auto: auto.threads, autoText: "\(auto.threads)",
                value: tw.threads, onChange: { save(updated(tw, \.threads, $0)) })
            AutoSliderRow(
                label: String(localized: "Prompt Threads"), steps: coreSteps, auto: auto.threadsBatch, autoText: "\(auto.threadsBatch)",
                value: tw.threadsBatch, onChange: { save(updated(tw, \.threadsBatch, $0)) })
        } header: {
            BoarHeader {
                Text("Speed")
            }
        } footer: {
            BoarFooter {
                Text("More threads than performance cores is usually slower. On iPhone, answers run on the CPU.")
            }
        }

        Section {
            AutoSliderRow(
                label: String(localized: "Context Size"), steps: [2048, 3072, 4096, 8192, 16384].map { ($0, "\($0)") },
                auto: auto.nCtx, autoText: "\(auto.nCtx)", value: tw.contextTokens, onChange: { save(updated(tw, \.contextTokens, $0)) })
            AutoSliderRow(
                label: String(localized: "Prompt Batch"), steps: [128, 256, 512, 1024, 2048].map { ($0, "\($0)") },
                auto: auto.nBatch, autoText: "\(auto.nBatch)", value: tw.batch, onChange: { save(updated(tw, \.batch, $0)) })
            AutoSliderRow(
                label: String(localized: "Micro-Batch"), steps: [64, 128, 256, 512].map { ($0, "\($0)") },
                auto: auto.nUbatch, autoText: "\(auto.nUbatch)", value: tw.microBatch, onChange: { save(updated(tw, \.microBatch, $0)) })
            Picker("KV Cache", selection: binding(\.kvCache)) {
                Text(verbatim: valueAuto(auto.typeK.rawValue)).tag(KvType?.none)
                ForEach(KvType.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag(Optional($0)) }
            }
            Picker("Flash Attention", selection: binding(\.flashAttention)) {
                Text("Auto").tag(FlashAttn.auto)
                Text("On").tag(FlashAttn.on)
                Text("Off").tag(FlashAttn.off)
            }
            Picker("Weights", selection: binding(\.loadMode)) {
                Text(verbatim: valueAuto(String(localized: "Mapped"))).tag(LoadMode?.none)
                Text("Mapped + Locked").tag(Optional(LoadMode.mmapMlock))
                Text("In Memory").tag(Optional(LoadMode.readAll))
            }
            Picker("Repacking", selection: binding(\.weightRepack)) {
                Text(verbatim: valueAuto(String(localized: "On"))).tag(Bool?.none)
                Text("On").tag(Optional(true))
                Text("Off").tag(Optional(false))
            }
        } header: {
            BoarHeader {
                Text("Memory")
            }
        } footer: {
            BoarFooter {
                VStack(alignment: .leading) {
                    Text("Q8_0 and Q4_0 use less memory for the KV cache; on some phones Q8_0 with flash attention generates slower.")
                    Text("Auto maps the model from storage. Repacking reads prompts about 2× faster. After a load that ran out of memory, the next one keeps the weights mapped.")
                }
            }
        }

        Section {
            Picker("Thinking", selection: binding(\.thinking)) {
                Text(verbatim: valueAuto(String(localized: "Off"))).tag(Bool?.none)
                Text("On").tag(Optional(true))
                Text("Off").tag(Optional(false))
            }
            Picker("Stream Experts", selection: binding(\.lazyExperts)) {
                Text(verbatim: valueAuto(String(localized: "Off"))).tag(LazyMode?.none)
                Text("Auto").tag(Optional(LazyMode.auto))
                Text("On").tag(Optional(LazyMode.on))
            }
            AutoSliderRow(
                label: String(localized: "Time Limit"),
                steps: [2, 5, 10, 20].map { ($0 * 60, String(localized: "\($0) min")) } + [(0, String(localized: "No Limit"))],
                auto: autoSeconds, autoText: String(localized: "\(autoMinutes) min"), value: tw.stageTimeoutSeconds,
                onChange: { save(updated(tw, \.stageTimeoutSeconds, $0)) })
        } header: {
            BoarHeader {
                Text("Answers")
            }
        } footer: {
            BoarFooter {
                Text("Thinking lets a reasoning model think before it answers; Auto keeps it off so the answer isn't cut short. The Auto time limit grows with the answer length; an answer that hits it keeps what it wrote.")
            }
        }

        Section {
            // Off while everything is Auto: there is nothing to reset.
            Button("Reset All to Auto") { save(EngineTweaks()) }
                .buttonStyle(.bordered)
                .disabled(tw.isAuto)
        } footer: {
            BoarFooter {
                VStack(alignment: .leading) {
                    if !resolved.notes.isEmpty {
                        Text("Adjusted for this \(Platform.deviceNoun): \(resolved.notes.joined(separator: "; ")).")
                    }
                    if draft != nil {
                        Text("Used for this evaluation only. The chat keeps its own setup.")
                    } else {
                        Text("Auto is what we measured best on real phones; anything you set wins. Changes apply from the next answer.")
                    }
                }
            }
        }
    }
}

/// A number with Auto (android `AutoSliderRow`; adam's mock-up, 30 Nov): the row says "Auto · 4" or the value, with an
/// Auto switch on the right. Auto off shows a slider over `steps` (value, label), starting at the step nearest `auto`
/// and snapping to them. `onChange` gets nil for Auto.
private struct AutoSliderRow: View {
    let label: String
    let steps: [(value: Int, label: String)]
    let auto: Int
    let autoText: String
    let value: Int?
    let onChange: (Int?) -> Void

    /// Moves locally; the value is saved when the finger lifts, so the model doesn't reload on every step.
    @State private var at = 0.0
    /// A finger on the track. A step from VoiceOver or the keyboard has no drag, so it's saved as it lands.
    @State private var dragging = false

    private var values: [Int] { steps.map(\.value) }
    private var index: Int { min(max(Int(at.rounded()), 0), steps.count - 1) }

    private var shown: String {
        guard let value else { return String(localized: "Auto · \(autoText)") }
        return steps.first { $0.value == value }?.label ?? "\(value)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading) {
                    Text(verbatim: label)
                    Text(verbatim: shown).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Text("Auto").font(.subheadline).foregroundStyle(.secondary)
                Toggle(isOn: Binding(get: { value == nil }, set: { onChange(TweakSlider.switched(on: $0, steps: values, auto: auto)) })) {
                    Text(verbatim: label)
                }
                .labelsHidden()
                .accessibilityLabel(label + ": " + String(localized: "Auto"))
            }
            if value != nil, steps.count > 1 {
                Slider(value: $at, in: 0...Double(steps.count - 1), step: 1) { editing in
                    dragging = editing
                    if !editing { onChange(values[index]) }
                }
                .onChange(of: at) { _, _ in
                    if !dragging, values[index] != value { onChange(values[index]) }
                }
                .accessibilityLabel(label)
                // Only the two ends under the track: every step's label would squeeze at Large text.
                HStack {
                    Text(verbatim: steps[0].label)
                    Spacer()
                    Text(verbatim: steps[index].label).fontWeight(.semibold).foregroundStyle(.tint)
                    Spacer()
                    Text(verbatim: steps[steps.count - 1].label)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .onChange(of: value, initial: true) { _, new in
            if let new { at = Double(TweakSlider.nearest(values, new)) }
        }
    }
}
