import BoarAnswer
import SwiftUI

/// The answer's receipt (main's ReceiptToggle): "9.1 s · 10.4 tok/s", tapped open for the measured details.
struct ReceiptButton: View {
    let receipt: Receipt
    @State private var open = false

    var body: some View {
        Button {
            open = true
        } label: {
            Text("\(Receipt.seconds(receipt.totalMs)) · \(Receipt.rate(receipt.tokPerSec)) tok/s")
                .font(BrandFont.monoSmall)
                .monospacedDigit()
                .lineLimit(1)
        }
        .accessibilityLabel(Text("Answered in \(Receipt.seconds(receipt.totalMs)) at \(Receipt.rate(receipt.tokPerSec)) tokens per second"))
        .accessibilityHint("Shows performance details")
        .popover(isPresented: $open) {
            ReceiptDetails(receipt: receipt)
                .presentationCompactAdaptation(.popover)
        }
    }
}

/// main's receiptDetails: what the answer took, step by step.
private struct ReceiptDetails: View {
    let receipt: Receipt

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
            Text("Performance details").font(BrandFont.titleSmall).gridCellColumns(2)
            if let model = receipt.model { row("Model", model) }
            if let load = receipt.loadMs { row("Model load", Receipt.seconds(load)) }
            if let search = receipt.retrievalMs { row("Search", Receipt.seconds(search)) }
            if let prefill = receipt.prefillMs { row("Reading sources", Receipt.seconds(prefill)) }
            if let context = receipt.contextTokens { row("Context", tokenCount(context)) }
            row("Start", Receipt.seconds(receipt.ttftMs))
            row("Speed", String(localized: "\(Receipt.rate(receipt.tokPerSec)) tok/s (~\(Receipt.words(receipt.tokPerSec)) words/s)"))
            row("Generated", tokenCount(receipt.tokens))
            row("Total", Receipt.seconds(receipt.totalMs))
        }
        .padding()
        .frame(minWidth: 280)
    }

    private func tokenCount(_ tokens: Int) -> String {
        String(localized: "\(tokens) tokens (~\(Receipt.words(Double(tokens))) words)")
    }

    private func row(_ label: LocalizedStringKey, _ value: String) -> some View {
        GridRow {
            Text(label).font(BrandFont.caption).foregroundStyle(.secondary)
            Text(value).font(BrandFont.mono).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// The exact passage a numbered source gave the model.
struct SourceSheet: View {
    let source: ChatSource
    @Environment(\.dismiss) private var dismiss
    @Environment(\.boarTheme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Text(verbatim: "\(source.number)")
                            .font(BrandFont.mono.weight(.bold))
                            .foregroundStyle(theme.accentSecondary)
                            .frame(minWidth: 28, minHeight: 28)
                            .background(theme.accentSecondary.opacity(0.15), in: .circle)
                            .accessibilityHidden(true)
                        Text(source.title)
                            .font(BrandFont.title)
                            .accessibilityAddTraits(.isHeader)
                    }
                    HStack(spacing: 12) {
                        Label("Local index", systemImage: "internaldrive")
                        if let sim = source.similarity {
                            Label {
                                Text("\(sim, format: .percent.precision(.fractionLength(0))) match")
                            } icon: {
                                Image(systemName: "scope")
                            }
                        }
                    }
                    .font(BrandFont.caption)
                    .foregroundStyle(.secondary)
                    if let doc = source.docId, doc != source.title {
                        Text(doc).font(BrandFont.monoSmall).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    Divider()
                    Text("The passage BOAR read")
                        .font(BrandFont.captionSemibold)
                        .foregroundStyle(theme.accent)
                    Text(source.body)
                        .font(BrandFont.body)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if let url = source.url {
                        Link(destination: url) {
                            Label("Open the full article (needs internet)", systemImage: "safari")
                        }
                        .font(BrandFont.captionMedium)
                        .padding(.top, 4)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Source \(source.number)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: "\(source.title)\n\n\(source.body)")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

/// The style sheet (android ToneSheet): every answer style with what it does, the current one marked, and Deep
/// Research below (it runs in any style).
struct ToneSheet: View {
    let chat: ChatController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(chat.tones, id: \.id) { tone in
                        Button {
                            chat.setTone(tone.id)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Text(tone.icon).font(.title2).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tone.label).font(BrandFont.bodyMedium).foregroundStyle(.primary)
                                    Text(Self.description(tone)).font(BrandFont.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if tone.id == chat.personalityId {
                                    Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold)
                                }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(tone.id == chat.personalityId ? .isSelected : [])
                    }
                } header: {
                    Text("How BOAR answers")
                }
                Section {
                    Toggle(isOn: Binding(get: { chat.deepResearch }, set: { chat.setDeepResearch($0) })) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Deep Research").font(BrandFont.bodyMedium)
                                Text("Breaks your question into sub-questions, researches each one, then writes one answer. Several model calls in a row: noticeably slower. Works with any style above.")
                                    .font(BrandFont.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "flask")
                        }
                    }
                }
            }
            .navigationTitle("Answer Style")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// The native app's wording where it differs from the shared catalog.
    private static func description(_ tone: Personality) -> String {
        tone.id == "succinct" ? String(localized: "Fastest — 2–3 brief paragraphs or bullets, no preamble.") : tone.description
    }
}
