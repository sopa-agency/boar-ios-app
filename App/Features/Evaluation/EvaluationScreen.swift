import BoarAnswer
import BoarCore
import SwiftUI

/// Runs the fixed evaluation set against the chosen models (android EvaluationScreen.kt / EvaluationScreen.tsx).
/// Results save as they come and leave the phone only through the share sheet.
struct EvaluationScreen: View {
    let controller: EvaluationController
    let chatBusy: Bool
    @Environment(\.boarTheme) private var theme
    @State private var expanded: String?

    private var canRun: Bool { !controller.running && !chatBusy && !controller.chosen.isEmpty && controller.configs != nil }

    var body: some View {
        List {
            configsSection
            runSection
            if let p = controller.progress {
                Section("Progress") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Config \(p.configIndex + 1) of \(p.configCount) · Query \(p.queryIndex + 1) of \(p.queryCount)")
                            .font(BrandFont.captionSemibold)
                            .foregroundStyle(theme.accentSecondary)
                        Text(verbatim: "\(p.config.label) — \(p.query.query)")
                            .font(BrandFont.caption)
                            .lineLimit(2)
                        ProgressView(value: Double(p.configIndex * p.queryCount + p.queryIndex), total: Double(max(p.configCount * p.queryCount, 1)))
                            .tint(theme.accent)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if !controller.rows.isEmpty {
                Section("Results") {
                    ForEach(Array(controller.rows.enumerated()), id: \.offset) { _, row in
                        ResultRow(row: row, expanded: $expanded)
                    }
                }
            }
        }
        .navigationTitle(AppScreen.evaluation.title)
        .toolbar {
            if controller.runId != nil && !controller.running {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        if let jsonl = controller.exportFile(jsonl: true) {
                            ShareLink(item: jsonl, preview: SharePreview(Text(verbatim: jsonl.filename))) {
                                Label("Share as JSONL", systemImage: "doc.text")
                            }
                        }
                        if let csv = controller.exportFile(jsonl: false) {
                            ShareLink(item: csv, preview: SharePreview(Text(verbatim: csv.filename))) {
                                Label("Share as CSV", systemImage: "tablecells")
                            }
                        }
                    } label: {
                        Label("Share Results", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
        .onAppear {
            controller.load()
            controller.startPolling()
        }
        .onDisappear {
            #if !DEBUG
            controller.stopPolling()
            #endif
        }
    }

    @ViewBuilder private var configsSection: some View {
        Section {
            if let configs = controller.configs {
                if configs.isEmpty {
                    ContentUnavailableView("No Language Models", systemImage: "cpu", description: Text("Download an answer model in Models first."))
                }
                ForEach(configs, id: \.id) { cfg in
                    Button {
                        controller.toggle(cfg.id)
                    } label: {
                        HStack {
                            Image(systemName: controller.selected.contains(cfg.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(controller.selected.contains(cfg.id) ? theme.accent : .secondary)
                                .accessibilityHidden(true)
                            Text(verbatim: cfg.label)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                    }
                    .disabled(controller.running)
                    .accessibilityAddTraits(controller.selected.contains(cfg.id) ? .isSelected : [])
                }
            } else {
                ProgressView()
            }
        } header: {
            Text("Configurations")
        } footer: {
            Text("Adaptive routing isn't in the native build yet, so only fixed models are listed. Set v\(controller.setVersion) · \(controller.queries.count) queries · BOAR \(controller.appVersion)")
        }
    }

    private var runSection: some View {
        Section {
            if controller.running {
                Button(controller.stopping ? "Stopping…" : "Stop", systemImage: "stop.fill", role: .destructive) { controller.stop() }
                    .disabled(controller.stopping)
            } else {
                Button("Run Evaluation", systemImage: "play.fill") { controller.run() }
                    .disabled(!canRun)
            }
            if let id = controller.requestId, controller.running {
                Label("Started from a connected computer (request \(id)).", systemImage: "desktopcomputer")
                    .font(BrandFont.caption)
            }
            if let error = controller.error {
                Label("Evaluation failed: \(error)", systemImage: "exclamationmark.triangle.fill")
                    .font(BrandFont.caption)
                    .foregroundStyle(theme.danger)
            }
            if let path = controller.savedPath {
                Text(controller.stopped ? "Stopped early; partial results saved to \(path)." : "Saved to \(path).")
                    .font(BrandFont.caption)
                    .foregroundStyle(.secondary)
            }
        } footer: {
            let n = controller.queries.count
            let c = controller.chosen.count
            Text(chatBusy
                 ? "Wait for the current chat reply to finish before running an evaluation."
                 : "\(n) queries × \(c) configurations = \(n * c) answers. The screen stays on while it runs; the chat's model is unloaded first so the two don't share memory.")
        }
    }
}

private struct ResultRow: View {
    let row: JSONValue
    @Binding var expanded: String?
    @Environment(\.boarTheme) private var theme

    private var key: String { "\(row["configId"]?.stringValue ?? "")/\(row["queryId"]?.stringValue ?? "")" }

    var body: some View {
        let open = expanded == key
        let outcome = row["outcome"]?.stringValue ?? "—"
        let color: Color = switch outcome {
        case "failure": theme.danger
        case "cancelled": theme.warning
        default: theme.accent
        }
        let titles = row["retrievedTitles"]?.arrayValue?.compactMap(\.stringValue) ?? []
        Button {
            withAnimation(.snappy) { expanded = open ? nil : key }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(verbatim: "\(row["queryId"]?.stringValue ?? "") · \(row["configLabel"]?.stringValue ?? "")")
                        .font(BrandFont.captionSemibold)
                        .lineLimit(1)
                    Spacer()
                    Text(verbatim: outcome.uppercased())
                        .font(BrandFont.monoSmall.weight(.bold))
                        .foregroundStyle(color)
                }
                Text(verbatim: [row["modelId"]?.stringValue ?? "—", row["taskType"]?.stringValue ?? "—", row["modelResidency"]?.stringValue ?? "—",
                                row["retrievalUsed"]?.boolValue == true ? titles.prefix(2).joined(separator: ", ") : String(localized: "no retrieval")]
                    .joined(separator: " · "))
                    .font(BrandFont.monoSmall)
                    .foregroundStyle(.secondary)
                Text(verbatim: (row["tokPerSec"]?.doubleValue.map { String(format: "%.1f t/s", $0) } ?? "—")
                     + " · load \(FeatureFormat.milliseconds(row["modelLoadMs"]?.doubleValue)) · TTFT \(FeatureFormat.milliseconds(row["ttftMs"]?.doubleValue))"
                     + " · total \(FeatureFormat.milliseconds(row["totalLatencyMs"]?.doubleValue))")
                    .font(BrandFont.monoSmall)
                    .foregroundStyle(.secondary)
                let body = outcome == "failure" ? (row["errorMessage"]?.stringValue ?? "") : (row["answer"]?.stringValue ?? "")
                Text(verbatim: body)
                    .font(BrandFont.caption)
                    .foregroundStyle(.primary)
                    .lineLimit(open ? nil : 3)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint(open ? "Collapses the answer" : "Shows the whole answer")
    }
}
