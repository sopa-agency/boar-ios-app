import SwiftUI

/// The library index that runs once every file is on the iPhone.
struct IndexRow: View {
    let flow: SetupFlow

    var body: some View {
        VStack(alignment: .leading) {
            LabeledContent {
                switch flow.indexPhase {
                case .waiting: Text("Waiting")
                case .building: ProgressView()
                case .ready: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .error: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
                }
            } label: {
                Text("Organizing the knowledge packs")
                Text("Library")
            }
            if flow.indexPhase == .building && flow.indexTotal > 0 {
                ProgressView(value: Double(flow.indexDone), total: Double(max(flow.indexTotal, 1))) {
                    Text("\(flow.indexDone) of \(flow.indexTotal) articles").monospacedDigit()
                } currentValueLabel: {
                    Text(flow.indexTitle).lineLimit(1)
                }
            } else if flow.indexPhase == .waiting {
                Text("Starts when every file is on the iPhone").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
