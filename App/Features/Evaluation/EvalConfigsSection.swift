import BoarAnswer
import SwiftUI

/// The models to evaluate, each checked on or off.
struct EvalConfigsSection: View {
    let controller: EvaluationController

    var body: some View {
        Section {
            if let configs = controller.configs {
                if configs.isEmpty {
                    ContentUnavailableView("No Language Models", systemImage: "cpu", description: Text("Download an answer model in Models first."))
                }
                ForEach(configs, id: \.id) { cfg in
                    let on = controller.selected.contains(cfg.id)
                    Button {
                        controller.toggle(cfg.id)
                    } label: {
                        HStack {
                            Text(verbatim: cfg.label)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer()
                            if on {
                                Image(systemName: "checkmark")
                                    .bold()
                                    .accessibilityHidden(true)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .disabled(controller.running)
                    .accessibilityAddTraits(on ? .isSelected : [])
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
}
