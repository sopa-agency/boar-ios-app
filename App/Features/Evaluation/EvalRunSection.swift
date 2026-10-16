import SwiftUI

/// Run or stop the evaluation, with where the results were saved.
struct EvalRunSection: View {
    let controller: EvaluationController
    let chatBusy: Bool

    private var canRun: Bool { !controller.running && !chatBusy && !controller.chosen.isEmpty && controller.configs != nil }

    var body: some View {
        Section {
            if controller.running {
                Button(controller.stopping ? "Stopping…" : "Stop", systemImage: "stop.fill", role: .destructive, action: controller.stop)
                    .disabled(controller.stopping)
            } else {
                Button("Run Evaluation", systemImage: "play.fill", action: controller.run)
                    .disabled(!canRun)
            }
            if let id = controller.requestId, controller.running {
                Label("Started from a connected computer (request \(id)).", systemImage: "desktopcomputer")
                    .font(.subheadline)
            }
            if let error = controller.error {
                Label("Evaluation failed: \(error)", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            }
            if let path = controller.savedPath {
                Text(controller.stopped ? "Stopped early; partial results saved to \(path)." : "Saved to \(path).")
                    .font(.subheadline)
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
