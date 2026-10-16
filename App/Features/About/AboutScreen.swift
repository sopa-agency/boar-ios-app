import BoarCore
import SwiftUI

/// About BOAR (android AboutScreen.kt / AboutScreen.tsx): what it is, the version and engine, and where the source is.
struct AboutScreen: View {
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—" }
    private var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—" }

    var body: some View {
        List {
            Section {
                VStack {
                    Image(decorative: "Brand/mascot")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 72, height: 72)
                    Text(verbatim: "BOAR")
                        .font(.largeTitle.bold())
                    Text("Adaptive local intelligence")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    #if DEBUG
                    Text("Version \(version) (\(build)) · Development build")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    #else
                    Text("Version \(version) (\(build)) · Release build")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    #endif
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
            .listRowBackground(Color.clear)

            AboutInfoSection(title: "Air-gapped, on-device AI", symbol: "airplane",
                        text: "BOAR is an offline-first research assistant exploring adaptive model routing, local retrieval and resource-aware inference. It runs language models on this iPhone with llama.cpp on the GPU (Metal), or Apple's on-device model where Apple Intelligence is available, and searches locally (SQLite FTS5 plus on-device embeddings), with no cloud.")
            AboutInfoSection(title: "Hardware and budget", symbol: "memorychip",
                        text: "Built for phone limits: resident memory stays under 12 GB with memory-mapped weights, and everything BOAR stores is checked against a 50 GB storage budget.")
            AboutInfoSection(title: "Benchmark it yourself", symbol: "gauge.with.dots.needle.67percent",
                        text: "BOAR measures every answer on your own iPhone: model load time, time to the first word, tokens per second, peak memory and the sources used. Run the built-in evaluation from Evaluation to compare installed models on the same questions, or drive it from a connected Mac.")

            Section {
                Text("Source code, quantized model manifests and offline indexing scripts:")
                    .font(.subheadline)
                Link(destination: Self.sourceURL) {
                    Label {
                        Text(verbatim: "github.com/rferrari/boar-app")
                    } icon: {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                    }
                }
            } header: {
                Text("Open Source")
            }

            Section {
                ValueRow(label: "Engine", value: "llama.cpp b11010 · Metal")
                ValueRow(label: "Retrieval", value: "SQLite \(sqliteVersion) · FTS5")
            } header: {
                Text("Engine")
            } footer: {
                Text("Answers are AI-generated from the sources BOAR finds on this iPhone. They are not reviewed by clinicians or experts.")
            }
        }
        .navigationTitle(AppScreen.about.title)
    }

    private var sqliteVersion: String { SqliteDatabase.version }

    // A constant, valid URL literal.
    private static let sourceURL = URL(string: "https://github.com/rferrari/boar-app") ?? URL.homeDirectory
}
