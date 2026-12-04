import BoarAnswer
import BoarCore
import SwiftUI
import UniformTypeIdentifiers

/// A run going, then its result (android `EvalRun.kt`, 2.2.0, BOAR-97): while it runs, a ring with "answer N of M", the
/// model and question now running, a tick per answer so far and each topic's score so far, and Stop; leaving says to
/// stop first. Done (or a saved run opened from the entry): the scorecard, each model's score, the answers folded,
/// Export, and Run again for a wizard's run.
///
/// iOS: the device's vitals and the run's log stay under the running card (Android shows them in BenchActivity), and the
/// judge's traces are shared from the toolbar.
struct EvalRunScreen: View {
    let controller: EvaluationController
    @Binding var confirmDelete: String?
    @Binding var toast: String?
    @State private var expanded: String?
    @State private var answersOpen = false
    /// The file Save as writes; the screen's fileExporter shows while it is set.
    @Binding var document: EvalExportDocument?

    var body: some View {
        // While running, the scorecard so far (adam, Nov 28: "the details when running"); done, the one with the trend.
        let live = Scorecard.of(controller.rows, topics: controller.topicsById)
        let card = controller.scorecard.flatMap { controller.running ? nil : $0 } ?? live

        if let run = controller.opened {
            Section {
                Text(verbatim: run.runId)
                    .boarText("mono.xs")
                    .foregroundStyle(.secondary)
                Button("Close", icon: Symbols.close, action: controller.closeOpened)
                Button("Delete", icon: Symbols.delete, role: .destructive) { confirmDelete = run.runId }
            } header: {
                BoarHeader {
                    Text("Saved Run · \(EvalSavedRow.date(run.createdAt), format: .dateTime.day().month().year().hour().minute())")
                }
            }
        }

        if controller.running {
            Section {
                EvalRunningCard(controller: controller, live: live)
            }
            EvalVitalsSection()
            EvalLogSection(controller: controller)
        }

        Section {
            if controller.running {
                Button(controller.stopping ? "Stopping…" : "Stop", icon: Symbols.stop, action: controller.stop)
                    .disabled(controller.stopping)
            } else {
                if controller.canRunAgain && controller.opened == nil {
                    Button("Run Again", systemImage: "arrow.clockwise", action: controller.runAgain)
                }
                if controller.runId != nil {
                    // ⬇ JSONL and ⬇ CSV: the system's Save as, so the file stays on the device (adam, 4cb86f21).
                    Button("Export JSONL", systemImage: "square.and.arrow.down") { export(jsonl: true) }
                    Button("Export CSV", systemImage: "tablecells") { export(jsonl: false) }
                }
            }
            if let id = controller.requestId, controller.running {
                Label("Started from a connected computer (request \(id)).", systemImage: "desktopcomputer")
            }
        } footer: {
            if controller.running {
                BoarFooter {
                    Text(verbatim: EvalWizardScreen.awakeNote + " " + String(localized: "The chat's model is unloaded first so the two don't share memory."))
                }
            }
        }

        // A Custom setup the chat doesn't have yet (wizard step 5, BOAR-82): one tap makes it the chat's.
        if !controller.running, let setup = controller.setupOffer {
            Section {
                Button("Use This Setup in Chat", systemImage: "checkmark.circle") {
                    // Said first: the change can unlock an avatar, whose banner then comes after it (t9 0405).
                    toast = String(localized: "The chat now uses this setup.")
                    controller.useSetupInChat()
                }
            } footer: {
                BoarFooter {
                    let preset = TweakPreset.of(setup).map { " (" + EngineTweaksScreen.presetName($0) + ")" } ?? ""
                    Text("This run used its own engine setup\(preset). The chat still uses its own.")
                }
            }
        }

        if !controller.running, let card = controller.scorecard, !card.topics.isEmpty {
            EvalScorecardSection(card: card)
        }
        if controller.running || !controller.rows.isEmpty {
            EvalScoreSection(controller: controller)
        }

        if controller.error != nil || controller.savedPath != nil {
            Section {
                if let error = controller.error {
                    Label {
                        Text("The benchmark failed: \(error)")
                    } icon: {
                        Image(icon: Symbols.error).foregroundStyle(.boar(.danger))
                    }
                }
                if let path = controller.savedPath {
                    Label {
                        Text(controller.stopped ? "Stopped early. Partial results saved to \(path)." : "Saved to \(path).")
                            .font(.boar("ui.subtext"))
                            .foregroundStyle(.secondary)
                    } icon: {
                        Image(icon: controller.stopped ? Symbols.caution : Symbols.active)
                            .foregroundStyle(.boar(controller.stopped ? .warning : .success))
                    }
                }
            }
        }

        if !controller.rows.isEmpty {
            Section {
                SectionToggle(title: "Answers (\(controller.rows.count))", open: $answersOpen)
            }
        }
        // One group per model and style, its header saying them once (adam's answer cards, 30 Nov); inside, by topic in
        // the scorecard's order (adam, Nov 28: "grouped by theme"), each card with its topic. Keyed by place: a run
        // answers the same question once per pass (Succinct, Detailed, Deep Research).
        if answersOpen {
            let topicLines = Dictionary(card.topics.map { ($0.topic, $0) }, uniquingKeysWith: { first, _ in first })
            ForEach(Array(AnswerCards.groups(card).enumerated()), id: \.offset) { _, g in
                let first = g.places.first.flatMap { $0 < controller.rows.count ? controller.rows[$0] : nil }
                Section {
                    ForEach(g.places, id: \.self) { i in
                        if i < controller.rows.count {
                            let r = controller.rows[i]
                            let key = "\(i)/\(r["configId"]?.stringValue ?? "")/\(r["queryId"]?.stringValue ?? "")"
                            EvalAnswerRow(card: card, topics: topicLines, index: i, row: r, open: expanded == key) {
                                withAnimation { expanded = expanded == key ? nil : key }
                            }
                        }
                    }
                } header: {
                    EvalGroupHeader(group: g, model: first?["configLabel"]?.stringValue ?? g.modelId ?? "—")
                }
            }
        }
    }

    private func export(jsonl: Bool) { document = controller.exportDocument(jsonl: jsonl) }
}

/// The run going (android RunningCard): a ring with "answer N of M", the model and question now, a tick per answer
/// (passed, failed, to read), and each topic's score so far (adam, Nov 28: "the details when running").
struct EvalRunningCard: View {
    let controller: EvaluationController
    let live: Scorecard.Card

    /// Real green and red, as the score ring: the theme's accent is gold in some themes.
    static let tickPass = Color(red: 0x22 / 255, green: 0xC5 / 255, blue: 0x5E / 255)
    static let tickFail = Color(red: 0xEF / 255, green: 0x44 / 255, blue: 0x44 / 255)

    var body: some View {
        let done = controller.rows.count
        let total = max(controller.expectedAnswers, 1)
        let label = String(localized: "Answer \(min(done + 1, total)) of \(controller.expectedAnswers)")
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(.quaternary, lineWidth: 10)
                Circle()
                    .trim(from: 0, to: CGFloat(done) / CGFloat(total))
                    .stroke(.boar(.accent), style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(verbatim: "\(done)")
                        .font(.system(size: 30, weight: .bold))
                        .monospacedDigit()
                    Text("of \(controller.expectedAnswers)")
                        .boarText("mono.xs")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 132, height: 132)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: label))
            Text(verbatim: label)
                .font(.boar("ui.body").weight(.semibold))
                .accessibilityHidden(true)
            if let p = controller.progress {
                // The topic the run picked for it: a question can be in several (t9 0405, item 1).
                let topic = BenchPresets.topicFor(p.query.id, plan: controller.plan, topics: controller.topics)
                Text(verbatim: [controller.name(p.config).plain, topic.map { $0.title(pt: EvalText.pt) }].compactMap { $0 }.joined(separator: " · "))
                    .font(.boar("ui.subtext").weight(.semibold))
                    .foregroundStyle(.boar(.accent))
                Text(verbatim: p.query.query)
                    .font(.boar("ui.subtext"))
                    .lineLimit(2)
            }
            if !controller.rows.isEmpty {
                FlowChips(spacing: 4) {
                    ForEach(Array(controller.rows.enumerated()), id: \.offset) { i, r in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(tick(r, i < live.rows.count ? live.rows[i].verdict : nil))
                            .frame(width: 9, height: 9)
                    }
                }
                .accessibilityHidden(true)
            }
            if !live.topics.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(live.topics, id: \.topic) { line in
                        HStack {
                            Text(verbatim: EvalText.topicTitle(line))
                                .font(.boar("ui.subtext"))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(verbatim: String(localized: "\(line.passed)/\(line.checked) passed")
                                + (line.toRead > 0 ? " · " + String(localized: "\(line.toRead) to read") : ""))
                                .boarText("mono.xs")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text("A square per answer: green passed, red failed, grey to read.")
                        .boarText("mono.xs")
                        .foregroundStyle(.boar(.muted))
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func tick(_ row: JSONValue, _ verdict: Scorecard.Verdict?) -> Color {
        if row["outcome"]?.stringValue == "failure" { return Self.tickFail }
        switch verdict {
        case .pass: return Self.tickPass
        case .fail: return Self.tickFail
        case .known: return .orange
        default: return .gray
        }
    }
}

/// A model and style, once over its answers, with their counts: "Qwen3 1.7B · Detailed   1 passed · 1 failed · 1 known".
struct EvalGroupHeader: View {
    let group: AnswerCards.Group
    let model: String

    var body: some View {
        BoarHeader {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(model) · \(Self.passName(group.pass))")
                    .fontWeight(.bold)
                Text("\(group.passed) passed · \(group.failed) failed · \(group.known) known")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    static func passName(_ pass: String) -> String {
        switch pass {
        case "succinct": String(localized: "Succinct")
        case "detailed": String(localized: "Detailed")
        case "deep": String(localized: "Deep Research")
        default: pass
        }
    }
}

/// One answer (adam's approved mock-up, 30 Nov): its topic small, the question as the title, the answer (4 lines folded),
/// its sources as chips, then one footer line: the verdict, first word · whole answer · speed. Open: the failed checks in
/// red, then the builder's details.
struct EvalAnswerRow: View {
    let card: Scorecard.Card
    let topics: [String: Scorecard.TopicLine]
    let index: Int
    let row: JSONValue
    let open: Bool
    let toggle: () -> Void

    var body: some View {
        let outcome = row["outcome"]?.stringValue
        let verdict = index < card.rows.count && card.rows[index].queryId == row["queryId"]?.stringValue ? card.rows[index] : nil
        Button(action: toggle) {
            VStack(alignment: .leading, spacing: 8) {
                if let v = verdict {
                    Text(verbatim: EvalText.topicTitle(topics[v.topic]).uppercased())
                        .boarText("mono.xs")
                        .foregroundStyle(.boar(.muted))
                }
                if let q = row["query"]?.stringValue {
                    Text(verbatim: q)
                        .font(.boar("ui.body").weight(.bold))
                        .foregroundStyle(.boar(.heading))
                        .lineLimit(3)
                }
                let error = outcome == "failure" ? row["errorMessage"]?.stringValue : nil
                Text(verbatim: error ?? row["answer"]?.stringValue ?? "")
                    .font(.boar("ui.body"))
                    .foregroundStyle(error != nil ? .boar(.danger) : .boar(.primary))
                    .lineLimit(open ? nil : 4)
                let chips = row["retrievalUsed"]?.boolValue == true
                    ? AnswerCards.chips((row["retrievedTitles"]?.arrayValue ?? []).compactMap(\.stringValue)) : []
                if !chips.isEmpty {
                    FlowChips(spacing: 5) {
                        ForEach(chips, id: \.self) { s in
                            Text(verbatim: s)
                                .boarText("mono.xs")
                                .foregroundStyle(.boar(.muted))
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .overlay(Capsule().strokeBorder(.quaternary))
                        }
                    }
                }
                // The footer: the verdict, then the timings. Wraps at large text rather than cutting the badge.
                FlowChips(spacing: 8) {
                    if let v = verdict { EvalVerdictBadge(verdict: v.verdict) }
                    Text("\(FeatureFormat.milliseconds(row["ttftMs"]?.doubleValue)) to first word · \(FeatureFormat.milliseconds(row["totalLatencyMs"]?.doubleValue)) · \(Self.rate(row["tokPerSec"]?.doubleValue)) tok/s")
                        .font(.boar("ui.subtext"))
                        .foregroundStyle(.secondary)
                }
                if open {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array((verdict?.checks ?? []).filter { $0.ok == false }.enumerated()), id: \.offset) { _, ch in
                            Text(verbatim: "✗ \(ch.rule): \(ch.detail)")
                                .foregroundStyle(.boar(.danger))
                        }
                        if let toRead = verdict?.toRead, !toRead.isEmpty {
                            Text(verbatim: toRead)
                                .foregroundStyle(.secondary)
                        }
                        Text(verbatim: String(localized: "\(row["queryId"]?.stringValue ?? "—") · task \(row["taskType"]?.stringValue ?? "—") · model \(row["modelResidency"]?.stringValue ?? "—") · load \(FeatureFormat.milliseconds(row["modelLoadMs"]?.doubleValue))")
                            + (outcome != nil && outcome != "success" ? " · \(outcome ?? "")" : ""))
                            .foregroundStyle(.secondary)
                    }
                    .boarText("mono.xs")
                }
            }
            .padding(.vertical, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(open ? .isSelected : [])
    }

    static func rate(_ r: Double?) -> String { r.map { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? "—" }
}

/// "✓ Passed", "✗ Failed", "! Known issue": real green and red, as the ticks.
struct EvalVerdictBadge: View {
    let verdict: Scorecard.Verdict

    var body: some View {
        let color: Color = switch verdict {
        case .pass: EvalRunningCard.tickPass
        case .fail: EvalRunningCard.tickFail
        case .known: .orange
        default: .secondary
        }
        Text(Self.label(verdict))
            .font(.boar("ui.subtext").weight(.bold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: .capsule)
    }

    static func label(_ v: Scorecard.Verdict) -> LocalizedStringKey {
        switch v {
        case .pass: "✓ Passed"
        case .fail: "✗ Failed"
        case .known: "! Known issue"
        case .toRead: "To read"
        case .skipped: "Skipped"
        }
    }
}

/// A run's rows for Save as: JSONL (any data, as Android's octet-stream) or CSV.
struct EvalExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.data, .commaSeparatedText]
    let data: Data
    let jsonl: Bool

    var contentType: UTType { jsonl ? .data : .commaSeparatedText }

    init(data: Data, jsonl: Bool) {
        self.data = data
        self.jsonl = jsonl
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
        jsonl = configuration.contentType != .commaSeparatedText
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
