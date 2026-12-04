import BoarAnswer
import SwiftUI

/// The Evaluation's entry (android `EvalHome.kt`, 2.2.0, BOAR-97): a big New evaluation card, then every run kept on the
/// device, newest first, from this page and from a connected computer (adam, Nov 14), each with its score and trend
/// (adam, Nov 28). A tap opens a run's result; Delete is there. Device Setup is folded under the runs (BOAR-81), the
/// builders' rows' only way in; the home page never shows during a run.
struct EvalHome: View {
    let controller: EvaluationController
    let bridge: SettingsBridge
    @Binding var confirmDelete: String?
    /// Device Setup, folded under the saved runs (android 521ffa87).
    @State private var setupOpen = DebugLaunch.isScreen("evaluation-setup")

    var body: some View {
        Section {
            Button {
                controller.newEvaluation()
            } label: {
                HStack(spacing: 14) {
                    Image(icon: Symbols.benchmark)
                        .font(.title)
                        .foregroundStyle(.boar(.accent))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("New Evaluation")
                            .font(.boar("ui.title").weight(.bold))
                            .foregroundStyle(.boar(.heading))
                        Text("Test models on this \(Platform.deviceNoun)")
                            .font(.boar("ui.body"))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.forward")
                        .foregroundStyle(.boar(.accent))
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 8)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(!controller.loaded)
            .accessibilityIdentifier("eval.new")
        }

        Section {
            if controller.saved.isEmpty {
                Text("No runs saved yet. Every run stays on this \(Platform.deviceNoun) until you delete it.")
                    .font(.boar("ui.subtext"))
                    .foregroundStyle(.secondary)
            }
            ForEach(controller.saved) { run in
                Button {
                    controller.open(run.runId)
                } label: {
                    EvalSavedRow(run: run, current: false, score: controller.savedScores[run.runId], topics: controller.topicsById)
                }
                .buttonStyle(.plain)
                .disabled(controller.running)
                .swipeActions {
                    if run.runId != controller.runner.activeRunId {
                        Button("Delete", role: .destructive) { confirmDelete = run.runId }
                    }
                }
                .contextMenu {
                    if run.runId != controller.runner.activeRunId {
                        Button("Delete", icon: Symbols.delete, role: .destructive) { confirmDelete = run.runId }
                    }
                }
            }
        } header: {
            BoarHeader {
                Text("Saved Runs (\(controller.saved.count))")
            }
        }

        Section {
            SectionToggle(title: "Device Setup", open: $setupOpen)
        } footer: {
            if setupOpen {
                BoarFooter {
                    Text("How BOAR runs on this \(Platform.deviceNoun). The engine settings apply to the chat from its next answer.")
                }
            }
        }
        if setupOpen { DeviceSetupSections(services: controller.services, bridge: bridge) }
    }
}

/// A saved run in the list (android SavedRunRow): its date, its score passed over checked with the trend against the run
/// before it (a run that checked nothing, or didn't finish, shows its state), the depth and topics, answers, build and
/// models.
struct EvalSavedRow: View {
    let run: RunMeta
    let current: Bool
    var score: Scorecard.RunScore?
    var topics: [String: BenchTopic] = [:]

    private var stateColor: BoarStyle {
        switch run.state {
        case RunMeta.stateDone: .boar(.success)
        case RunMeta.stateFailed, RunMeta.stateInterrupted: .boar(.danger)
        default: .boar(.warning)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(EvalSavedRow.date(run.createdAt), format: .dateTime.day().month().year().hour().minute())
                    .font(.boar("ui.subtext").weight(.bold))
                    .foregroundStyle(current ? .boar(.accent) : .boar(.heading))
                Spacer()
                if let s = score, s.checked > 0, run.state == RunMeta.stateDone {
                    Text(verbatim: String(localized: "\(s.passed)/\(s.checked) passed") + (s.trend.map { " " + $0.arrow } ?? ""))
                        .boarText("mono.xs")
                        .fontWeight(.bold)
                        .monospacedDigit()
                        .foregroundStyle(s.trend?.color ?? .boar(.success))
                } else {
                    Text(EvalSavedRow.stateLabel(run.state))
                        .textCase(.uppercase)
                        .boarText("mono.xs")
                        .fontWeight(.semibold)
                        .foregroundStyle(stateColor)
                }
            }
            Text(verbatim: EvalSavedRow.line(run, topics: topics))
                .boarText("mono.xs")
                .foregroundStyle(.secondary)
            if !run.models.isEmpty {
                Text(verbatim: run.models.joined(separator: ", "))
                    .boarText("mono.xs")
                    .foregroundStyle(.boar(.muted))
                    .lineLimit(1)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    static func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }

    /// "Quick · Plugins · 14 answers · BOAR 2.1.0 · from a computer": the wizard's depth names for the level a run is
    /// recorded with, and its topics' titles.
    static func line(_ run: RunMeta, topics: [String: BenchTopic] = [:]) -> String {
        let preset = BenchLevel.of(run.level).map { level in
            let name = BenchDepth.allCases.first { $0.level == level }.map { String(localized: $0.title) } ?? level.id
            return [name, BenchPresets.topicTitles(run.topics, topics: topics, pt: EvalText.pt)].compactMap { $0 }.joined(separator: " · ")
        } ?? String(localized: "by hand")
        return [preset, String(localized: "\(run.rows) answers"), run.appVersion.map { "BOAR \($0)" },
                run.source == "request" ? String(localized: "from a computer") : nil].compactMap { $0 }.joined(separator: " · ")
    }

    static func stateLabel(_ state: String) -> LocalizedStringKey {
        switch state {
        case RunMeta.stateRunning: "running"
        case RunMeta.stateDone: "done"
        case RunMeta.stateStopped: "stopped"
        case RunMeta.stateFailed: "failed"
        default: "interrupted"
        }
    }
}

/// The Evaluation's words that depend on the app's language.
enum EvalText {
    /// The app shows Portuguese: topic titles in Portuguese (android `titleFor(pt)`).
    static var pt: Bool { Bundle.main.preferredLocalizations.first?.hasPrefix("pt") == true }

    /// A topic line's title; a topic the app no longer has (an old run's) reads "Older questions".
    static func topicTitle(_ line: Scorecard.TopicLine?) -> String {
        line?.title(pt: pt) ?? String(localized: "Older questions")
    }

    /// Android's duration: seconds, then rounded minutes, then hours and minutes.
    static func duration(_ seconds: Double) -> String {
        let s = Int64(seconds)
        if s < 60 { return "\(s) s" }
        if s < 3600 { return "\((s + 30) / 60) min" }
        return "\(s / 3600) h \((s % 3600 + 30) / 60) min"
    }
}

extension BenchDepth {
    var title: LocalizedStringResource {
        switch self {
        case .quick: "Quick"
        case .medium: "Medium"
        case .complete: "Complete"
        }
    }

    var note: LocalizedStringResource {
        switch self {
        case .quick: "Short answers."
        case .medium: "Short and detailed answers."
        case .complete: "Short and detailed answers, plus Deep Research where a topic has it."
        }
    }
}

extension Scorecard.Trend {
    var arrow: String {
        switch self {
        case .up: "↑"
        case .down: "↓"
        case .same: "="
        }
    }
}
