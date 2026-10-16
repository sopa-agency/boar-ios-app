import BoarModels
import SwiftUI

/// One file being downloaded during setup.
struct DownloadRow: View {
    let progress: AssetProgress

    private var category: String {
        switch progress.asset.kind {
        case .llm: String(localized: "Answer model")
        case .embedding: String(localized: "Search model")
        case .corpus: String(localized: "Knowledge")
        }
    }

    private var status: String {
        if progress.error != nil { return String(localized: "Failed") }
        if progress.done { return String(localized: "Ready") }
        if progress.verifying { return String(localized: "Checking") }
        if progress.bytesDone > 0 { return progress.fraction.formatted(.percent.precision(.fractionLength(0))) }
        return String(localized: "Waiting")
    }

    var body: some View {
        VStack(alignment: .leading) {
            LabeledContent {
                HStack {
                    if progress.done {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
                    } else if progress.error != nil {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red).accessibilityHidden(true)
                    }
                    Text(status).monospacedDigit()
                }
            } label: {
                Text(progress.asset.shortName).lineLimit(1)
                Text(category)
            }
            if progress.moving {
                ProgressView(value: progress.fraction)
            }
            if let error = progress.error {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
