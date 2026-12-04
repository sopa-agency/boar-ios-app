import BoarAnswer
import BoarCore
import SwiftUI

/// A new evaluation as a wizard (android `EvalWizard.kt`, 2.2.0, BOAR-97; vaipraonde, 27 Nov: "first which models,
/// looking like the setup's model picker, then how to evaluate, then go"): Models → How → Device setup → Ready, with a
/// stepper and option cards. The state is the engine's `EvalWizard`; Back steps back, and from Models leaves the wizard.
/// Continue (or Start) and Back stay at the bottom (EvalWizardFooter).
struct EvalWizardScreen: View {
    @Environment(AppModel.self) private var model
    let controller: EvaluationController
    let wizard: EvalWizard
    let bridge: SettingsBridge
    let chatBusy: Bool

    var body: some View {
        let n = wizard.step.rawValue
        let total = EvalWizard.Step.allCases.count
        Section {
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: Double(n + 1), total: Double(total))
                    .accessibilityHidden(true)
                Text("Step \(n + 1) of \(total) · \(Self.stepName(wizard.step))")
                    .boarText("mono.xs")
                    .foregroundStyle(.secondary)
                Text(Self.title(wizard.step))
                    .font(.boar("ui.headline").weight(.bold))
                    .foregroundStyle(.boar(.heading))
                    .accessibilityAddTraits(.isHeader)
                Text(Self.sub(wizard.step))
                    .font(.boar("ui.body"))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }

        switch wizard.step {
        case .models: modelsStep
        case .how: howStep
        case .setup: setupStep
        case .ready: readyStep
        }
    }

    // MARK: steps

    /// Step 1: one card per downloaded model, several can be ticked; setup's size, "recommended" and "too heavy".
    @ViewBuilder private var modelsStep: some View {
        Section {
            if controller.wizardModels.isEmpty {
                Text("No language models installed.")
                    .foregroundStyle(.secondary)
            }
            ForEach(controller.wizardModels) { m in
                EvalOptionCard(title: Text(verbatim: m.label), on: wizard.models.contains(m.id), checkbox: true,
                               trailing: m.sizeBytes > 0 ? Text(m.sizeBytes, format: .byteCount(style: .file)) : nil,
                               badge: m.recommended ? Text("Recommended") : nil) {
                    controller.wizard { $0.toggleModel(m.id) }
                } detail: {
                    if m.heavy {
                        Text("May be slow on this \(Platform.deviceNoun): it needs most of its memory.")
                            .foregroundStyle(.boar(.warning))
                    }
                }
            }
        }
        #if !os(macOS)
        if let models = model.models {
            Section {
                NavigationLink {
                    BrowseScreen(controller: models)
                } label: {
                    Label("Find More Models", systemImage: "plus")
                }
            }
        }
        #endif
    }

    /// Step 2: the depth as three cards with each one's expected time, then the topics as chips ("All" by default).
    @ViewBuilder private var howStep: some View {
        Section {
            ForEach(BenchDepth.allCases, id: \.self) { d in
                let planned = controller.depthPlans[d]
                // Untimed Deep Research says so next to the time, so Complete doesn't read as Medium (t9 0405, item 2).
                let time = planned.map { p in
                    "~" + EvalText.duration(p.estimate.seconds) + (p.estimate.untimed > 0 ? " " + String(localized: "+ Deep Research (not timed yet)") : "")
                }
                EvalOptionCard(title: Text(d.title), on: wizard.depth == d, checkbox: false, trailing: time.map { Text(verbatim: $0) }, badge: nil) {
                    controller.wizard { $0.setDepth(d) }
                } detail: {
                    Text(d.note)
                    if let p = planned {
                        Text(verbatim: String(localized: "\(p.answers) answers")
                            + (p.estimate.untimed > 0 ? ", " + String(localized: "plus \(p.estimate.untimed) Deep Research answers nobody has timed yet") : ""))
                            .monospacedDigit()
                    }
                }
            }
        }
        Section {
            FlowChips(spacing: 6) {
                EvalChip(title: Text("All"), on: wizard.topics.isEmpty) { controller.wizard { $0.allTopics() } }
                ForEach(controller.topics, id: \.id) { t in
                    EvalChip(title: Text(verbatim: t.title(pt: EvalText.pt)), on: wizard.topics.contains(t.id)) {
                        controller.wizard { $0.toggleTopic(t.id) }
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            BoarHeader {
                Text("Topic")
            }
        }
    }

    /// Step 3 (BOAR-82): Auto, the chat's own setup, or Custom, a setup for this run only; the chat stays as it is.
    @ViewBuilder private var setupStep: some View {
        Section {
            EvalOptionCard(title: Text("Auto"), on: !wizard.customSetup, checkbox: false, trailing: nil, badge: Text("Recommended")) {
                controller.wizard { $0.auto() }
            } detail: {
                Text("BOAR picks the settings for this \(Platform.deviceNoun).")
            }
            EvalOptionCard(title: Text("Custom"), on: wizard.customSetup, checkbox: false, trailing: nil, badge: nil) {
                controller.wizardCustom()
            } detail: {
                Text("A setup for this evaluation only. The chat keeps its own.")
            }
        }
        // Custom: the engine rows, editing this run's draft (adam, Nov 28: "it started without asking me the options").
        if wizard.customSetup, let d = wizard.draft {
            EngineTweakRows(services: controller.services, bridge: bridge, draft: d) { next in controller.wizard { $0.editDraft { _ in next } } }
        }
    }

    /// Step 4: what runs (models × questions = answers), how long, keep the screen on; Start.
    @ViewBuilder private var readyStep: some View {
        Section {
            if let plan = controller.plan {
                Text("Models: \(plan.models.map(\.label).joined(separator: ", "))")
                // Topics in the app's language, as the How step shows them (CodeRabbit).
                let topics = wizard.topics.isEmpty
                    ? String(localized: "All")
                    : controller.topics.filter { wizard.topics.contains($0.id) }.map { $0.title(pt: EvalText.pt) }.joined(separator: ", ")
                Text(verbatim: "\(String(localized: wizard.depth.title)) · \(topics)")
                Group {
                    if plan.models.count == 1 {
                        Text("1 model × \(plan.queries.count) questions = \(plan.answers) answers")
                    } else {
                        Text("\(plan.models.count) models × \(plan.queries.count) questions = \(plan.answers) answers")
                    }
                }
                .font(.boar("ui.title").weight(.bold))
                .monospacedDigit()
                if let e = controller.estimate {
                    Text(verbatim: Self.expected(e, answers: plan.answers, depth: wizard.depth))
                        .foregroundStyle(.boar(.accent))
                }
                // Custom names its preset when it is one ("Battery Saver"), so Ready says what will run.
                let preset = wizard.setup.flatMap(TweakPreset.of).map { " · " + EngineTweaksScreen.presetName($0) } ?? ""
                Text(verbatim: (wizard.customSetup
                    ? String(localized: "\(Platform.deviceNoun) setup: Custom, for this evaluation only")
                    : String(localized: "\(Platform.deviceNoun) setup: Auto")) + preset)
                    .foregroundStyle(.secondary)
            } else if let error = controller.error {
                Text(verbatim: error)
                    .foregroundStyle(.boar(.danger))
            } else {
                ProgressView()
            }
        } footer: {
            BoarFooter {
                if chatBusy {
                    Text("Wait for the current chat reply to finish before running an evaluation.")
                        .foregroundStyle(.boar(.warning))
                } else {
                    Text(verbatim: EvalWizardScreen.awakeNote + " " + String(localized: "The chat's model is unloaded first so the two don't share memory."))
                }
            }
        }
    }

    // MARK: words

    /// "Expected: about 2 min for 17 answers (from typical timings)".
    static func expected(_ e: BenchPresets.Estimate, answers: Int, depth: BenchDepth) -> String {
        var line = String(localized: "Expected: about \(EvalText.duration(e.seconds)) for \(answers) answers")
        if e.untimed > 0 { line += ", " + String(localized: "plus \(e.untimed) Deep Research answers nobody has timed yet") }
        let source = e.fromPrevious ? String(localized: "from the last \(String(localized: depth.title)) run on this device") : String(localized: "from typical timings")
        return line + " (" + source + ")"
    }

    /// What keeps running during the evaluation: the iPhone's screen, the Mac itself.
    static var awakeNote: String {
        #if os(macOS)
        String(localized: "Your Mac stays awake while it runs.")
        #else
        String(localized: "The screen stays on while it runs.")
        #endif
    }

    static func stepName(_ s: EvalWizard.Step) -> String {
        switch s {
        case .models: String(localized: "Models")
        case .how: String(localized: "How")
        case .setup: String(localized: "\(Platform.deviceNoun) Setup")
        case .ready: String(localized: "Ready")
        }
    }

    static func title(_ s: EvalWizard.Step) -> String {
        switch s {
        case .models: String(localized: "Which models?")
        case .how: String(localized: "How to evaluate")
        case .setup: String(localized: "\(Platform.deviceNoun) Setup")
        case .ready: String(localized: "Ready")
        }
    }

    static func sub(_ s: EvalWizard.Step) -> String {
        switch s {
        case .models: String(localized: "Tick one or more. Each one answers every question.")
        case .how: String(localized: "How deep, and on which topics.")
        case .setup: String(localized: "How the engine runs on this \(Platform.deviceNoun) during the evaluation.")
        case .ready: String(localized: "Check what will run, then start.")
        }
    }
}

/// Continue (Start on Ready) and Back, kept at the bottom of the wizard (android StepScreen's footer).
struct EvalWizardFooter: View {
    let controller: EvaluationController
    let wizard: EvalWizard
    let chatBusy: Bool

    var body: some View {
        VStack(spacing: 8) {
            if wizard.step == .ready {
                Button {
                    controller.run()
                } label: {
                    Text("Start")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(chatBusy || controller.plan == nil)
                .accessibilityIdentifier("eval.start")
            } else {
                Button {
                    controller.wizard { $0.next() }
                } label: {
                    Label("Continue", systemImage: "arrow.forward")
                        .labelStyle(.titleAndIcon)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!wizard.canNext)
                .accessibilityIdentifier("eval.continue")
            }
            Button("Back") { controller.wizard { $0.back() } }
                .buttonStyle(.borderless)
        }
        .padding()
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

/// One choice in the wizard (setup's option card): its title, a size or time on the right, a badge, a line or two under.
struct EvalOptionCard<Detail: View>: View {
    let title: Text
    let on: Bool
    let checkbox: Bool
    let trailing: Text?
    let badge: Text?
    let action: () -> Void
    @ViewBuilder let detail: () -> Detail

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: checkbox ? (on ? "checkmark.square.fill" : "square") : (on ? "largecircle.fill.circle" : "circle"))
                    .font(.title3)
                    .foregroundStyle(on ? .boar(.accent) : .boar(.muted))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        title
                            .font(.boar("ui.body").weight(.semibold))
                            .foregroundStyle(.boar(.heading))
                        if let badge {
                            badge
                                .boarText("mono.xs")
                                .fontWeight(.semibold)
                                .foregroundStyle(.boar(.accent))
                        }
                        Spacer(minLength: 8)
                        if let trailing {
                            trailing
                                .boarText("mono.xs")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        detail()
                    }
                    .font(.boar("ui.subtext"))
                    .foregroundStyle(.secondary)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// A topic chip: filled when ticked.
struct EvalChip: View {
    let title: Text
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            title
                .font(.boar("ui.subtext"))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(on ? Color.white : Color.primary)
                .background(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.tertiary), in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
