import BoarCore
import SwiftUI

/// Advanced tweaks (android SettingsScreen.kt TweaksSection): every engine knob, Auto by default. A change unloads the
/// model, which reloads with it on the next answer.
///
/// iOS: the CPU build picker, the core set and "keep threads on those cores" are left out. One llama.cpp build ships
/// with the app, and Darwin has no thread affinity, so those settings would have no effect here.
struct EngineTweaksScreen: View {
    let services: BoarServices
    let bridge: SettingsBridge

    private var tweaks: EngineTweaks { bridge.read { $0.engineTweaks } }

    private func save(_ next: EngineTweaks) {
        services.settings.engineTweaks = next
        bridge.touch()
        let host = services.host
        Task { await host.unload() }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<EngineTweaks, T>) -> Binding<T> {
        Binding(get: { tweaks[keyPath: keyPath] }, set: { v in var t = tweaks; t[keyPath: keyPath] = v; save(t) })
    }

    private func autoLabel(_ value: some CustomStringConvertible) -> Text { Text("Auto (\(value.description))") }

    var body: some View {
        let tw = tweaks
        let auto = EngineTweaks().resolve(services.topology, totalRamBytes: services.totalRamBytes).params
        let resolved = tw.resolve(services.topology, totalRamBytes: services.totalRamBytes)
        let n = services.topology.cores.count
        let preset = TweakPreset.of(tw)
        Form {
            Section {
                Picker("Preset", selection: Binding(get: { preset }, set: { p in if let p { save(p.applyTo(tw)) } })) {
                    ForEach(TweakPreset.allCases, id: \.self) { p in
                        Text(verbatim: "\(p.emoji) \(Self.presetName(p))").tag(Optional(p))
                    }
                    if preset == nil { Text("Custom").tag(TweakPreset?.none) }
                }
            } footer: {
                Text(preset.map(Self.presetNote) ?? String(localized: "Custom: your own settings below. Pick a preset to start over from it."))
            }

            Section {
                Picker("Threads", selection: binding(\.threads)) {
                    autoLabel(auto.threads).tag(Int?.none)
                    ForEach(1...max(n, 1), id: \.self) { Text(verbatim: "\($0)").tag(Optional($0)) }
                }
                Picker("Threads for Reading the Prompt", selection: binding(\.threadsBatch)) {
                    autoLabel(auto.threadsBatch).tag(Int?.none)
                    ForEach(1...max(n, 1), id: \.self) { Text(verbatim: "\($0)").tag(Optional($0)) }
                }
            } header: {
                Text("CPU")
            } footer: {
                Text("More threads than performance cores pulls in the efficiency cores and is usually slower. Generation runs on the GPU (Metal) where it can.")
            }

            Section {
                Picker("Context Window (Tokens)", selection: binding(\.contextTokens)) {
                    autoLabel(auto.nCtx).tag(Int?.none)
                    ForEach([2048, 3072, 4096, 8192, 16384], id: \.self) { Text(verbatim: "\($0)").tag(Optional($0)) }
                }
                Picker("Prompt Batch", selection: binding(\.batch)) {
                    autoLabel(auto.nBatch).tag(Int?.none)
                    ForEach([128, 256, 512, 1024, 2048], id: \.self) { Text(verbatim: "\($0)").tag(Optional($0)) }
                }
                Picker("Micro-Batch", selection: binding(\.microBatch)) {
                    autoLabel(auto.nUbatch).tag(Int?.none)
                    ForEach([64, 128, 256, 512], id: \.self) { Text(verbatim: "\($0)").tag(Optional($0)) }
                }
                Picker("KV Cache", selection: binding(\.kvCache)) {
                    autoLabel(auto.typeK.rawValue).tag(KvType?.none)
                    ForEach(KvType.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag(Optional($0)) }
                }
                Picker("Flash Attention", selection: binding(\.flashAttention)) {
                    Text("Auto").tag(FlashAttn.auto)
                    Text("On").tag(FlashAttn.on)
                    Text("Off").tag(FlashAttn.off)
                }
            } header: {
                Text("Memory")
            } footer: {
                Text("Q8_0 and Q4_0 use less memory for the KV cache; on some phones Q8_0 with flash attention generates slower.")
            }

            Section {
                Picker("Model Weights", selection: binding(\.loadMode)) {
                    Text("Auto (Mapped from Storage)").tag(LoadMode?.none)
                    Text("Mapped and Locked in RAM").tag(Optional(LoadMode.mmapMlock))
                    Text("Read into Memory").tag(Optional(LoadMode.readAll))
                }
                Picker("Repacked Weights", selection: binding(\.weightRepack)) {
                    Text("Auto (On)").tag(Bool?.none)
                    Text("On").tag(Optional(true))
                    Text("Off").tag(Optional(false))
                }
                Picker("Stream MoE Experts", selection: binding(\.lazyExperts)) {
                    Text("Auto (Off)").tag(LazyMode?.none)
                    Text("Auto").tag(Optional(LazyMode.auto))
                    Text("On").tag(Optional(LazyMode.on))
                }
            } header: {
                Text("Loading")
            } footer: {
                Text("Repacked weights read prompts about 2× faster. After a load that ran out of memory, the next one keeps the weights mapped from storage.")
            }

            Section {
                Picker("Thinking Before Answering", selection: binding(\.thinking)) {
                    Text("Auto (Off)").tag(Bool?.none)
                    Text("On").tag(Optional(true))
                    Text("Off").tag(Optional(false))
                }
                Picker("Time Limit per Generation", selection: binding(\.stageTimeoutSeconds)) {
                    let autoMinutes = Int((Double(EngineTweaks.autoStageTimeoutMs(nPredict: services.settings.maxTokens)) / 60_000).rounded())
                    Text("Auto (\(autoMinutes) min)").tag(Int?.none)
                    ForEach([2, 5, 10, 20], id: \.self) { m in Text("\(m) min").tag(Optional(m * 60)) }
                    Text("No Limit").tag(Optional(0))
                }
            } header: {
                Text("Answers")
            } footer: {
                Text("Thinking lets a reasoning model think first; Auto keeps it off so the answer's token budget isn't spent on reasoning. The Auto time limit grows with the max output tokens; a generation that hits it keeps what it wrote.")
            }

            Section {
                if !resolved.notes.isEmpty {
                    Text("Adjusted for this iPhone: \(resolved.notes.joined(separator: "; "))")
                        .font(BrandFont.caption)
                }
                Button("Reset All to Auto", systemImage: "arrow.uturn.backward") { save(EngineTweaks()) }
                    .disabled(tw.isAuto)
            } footer: {
                Text("Auto is what we measured best on real phones; anything you set here wins. A value this iPhone can't run is adjusted, never fatal. Changes apply from the next answer (the model reloads).")
            }
        }
        .navigationTitle("Advanced Tweaks")
        .navigationBarTitleDisplayMode(.inline)
    }

    static func presetName(_ p: TweakPreset) -> String {
        switch p {
        case .run: String(localized: "Run Boar Run")
        case .path: String(localized: "Boar's Path")
        case .forage: String(localized: "Chill Forage")
        case .cool: String(localized: "Cool Down")
        }
    }

    static func presetNote(_ p: TweakPreset) -> String {
        switch p {
        case .run: String(localized: "Fastest answers: the fast cores only, prompts read in bigger batches, no time limit. More heat and battery.")
        case .path: String(localized: "Auto: what we measured best on real phones. Balanced.")
        case .forage: String(localized: "Cooler and longer battery: 2 threads, a smaller context, no reasoning, 5 minutes at most per step. Slower answers.")
        case .cool: String(localized: "For a hot phone: 1 thread, small prompt batches, a smaller context, no reasoning, 5 minutes at most per step. The slowest.")
        }
    }
}
