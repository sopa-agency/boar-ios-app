import BoarAnswer
import BoarCore
import SwiftUI

/// Runs the fixed evaluation set against the chosen models (android EvaluationScreen.kt / EvaluationScreen.tsx).
/// Results save as they come and leave the phone only through the share sheet.
struct EvaluationScreen: View {
    let controller: EvaluationController
    let chatBusy: Bool
    @State private var expanded: String?

    var body: some View {
        List {
            EvalConfigsSection(controller: controller)
            EvalRunSection(controller: controller, chatBusy: chatBusy)
            if let p = controller.progress {
                Section("Progress") {
                    ProgressView(value: Double(p.configIndex * p.queryCount + p.queryIndex), total: Double(max(p.configCount * p.queryCount, 1))) {
                        Text("Model \(p.configIndex + 1) of \(p.configCount) · Question \(p.queryIndex + 1) of \(p.queryCount)")
                            .monospacedDigit()
                    } currentValueLabel: {
                        Text(verbatim: p.config.label)
                            .lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if !controller.rows.isEmpty {
                Section("Results") {
                    ForEach(controller.rows.enumerated(), id: \.offset) { _, row in
                        EvalResultRow(row: row, expanded: $expanded)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Benchmark")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if controller.runId != nil && !controller.running {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Share Results", systemImage: "square.and.arrow.up") {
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
}
