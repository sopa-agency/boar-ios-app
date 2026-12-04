import BoarAnswer
import SwiftUI

/// Shares a finished run's judge-ready traces, one file per model and pass. The rows as JSONL or CSV are saved on the
/// device with Save as instead (adam, 27 Nov), from the run page.
struct EvalShareMenu: View {
    let controller: EvaluationController
    let configs: [EvalSummary.Config]

    var body: some View {
        Menu("Share Results", systemImage: "square.and.arrow.up") {
            Section("Traces for the Judge") {
                ForEach(configs) { config in
                    ForEach(controller.traceFiles(configId: config.configId)) { trace in
                        ShareLink(item: trace.file, preview: SharePreview(Text(verbatim: trace.file.filename))) {
                            let name = controller.name(configId: config.configId, label: config.label).full
                            Label(trace.pass.map { "\(name) · \($0)" } ?? name, systemImage: "doc.badge.gearshape")
                        }
                    }
                }
            }
        }
    }
}
