import BoarCore
import BoarModels
import BoarRAG
import SwiftUI

/// About BOAR as a page of sections and rows (android AboutScreen.kt, 555e62ac): the mark, the tagline and the version
/// block at the top (press and hold copies it for a bug report), then what BOAR is, privacy, measuring, the addresses, the
/// plugins on, the knowledge packs, the core team and the credits. Addresses copy on tap or press and hold; nothing opens
/// from here.
struct AboutScreen: View {
    /// Optional: the Mac's About window has no model, so no device rows there.
    @Environment(AppModel.self) private var model: AppModel?
    @State private var copied = false
    /// This phone, folded (android `phoneOpen`): its rows read memory and storage only while open.
    @State private var deviceOpen = false
    @State private var copies = 0
    /// What the installed packs say about themselves, for the credit lines a source asks for (android PackCredits).
    @State private var packLicences: [PackLicence] = []

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—" }
    private var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—" }

    var body: some View {
        let plugins = Labs.shared.active.map(\.title)
        GroupedList {
            top(plugins: plugins)

            Section {
                AboutInfoRow("Offline AI research on your \(Platform.deviceNoun). Answers with sources, no signal needed.")
            } header: {
                AboutHeader(title: "What BOAR is", symbol: "info.circle")
            } footer: {
                BoarFooter {
                    Text("Answers are AI-generated from the sources BOAR finds on this \(Platform.deviceNoun). They are not reviewed by clinicians or experts.")
                }
            }

            Section {
                AboutInfoRow("The model lives on your \(Platform.deviceNoun)", "No server receives your questions, so no one holds a switch.")
                AboutInfoRow("One download at setup", "Then airplane mode is fine: BOAR answers from the library on your \(Platform.deviceNoun) and shows the articles it used.")
                if Edition.isSimple {
                    AboutInfoRow("The connection", "Only for the one download at setup.")
                } else {
                    AboutInfoRow("The connection", "Only for downloading models or packs, searching Hugging Face and sharing evaluation results, if you turn that on.")
                }
            } header: {
                AboutHeader(title: "Your privacy", symbol: "lock")
            }

            // BOAR Simple leaves out what points at screens it doesn't have.
            if !Edition.isSimple {
                Section {
                    AboutInfoRow("Every answer records how it ran", "The model, time to the first word, tokens per second, memory and sources.")
                    AboutInfoRow("Measure your own \(Platform.deviceNoun)", "Models, Models Evaluation.")
                    AboutInfoRow("Checked before it loads", "BOAR checks each model against your \(Platform.deviceNoun)'s memory. Downloads stay within a 50 GB storage budget; in Pro you can change it in the plugin settings.")
                } header: {
                    AboutHeader(title: "Measure it yourself", symbol: "speedometer")
                }
            }

            // This phone (adam, Nov 28: "i miss the this phone", 8b1fbe30): its hardware, what BOAR uses now, the
            // benchmarks run (Advanced's iPhone & Storage rows). Folded: it reads memory and storage only while open.
            if !Edition.isSimple, let services = model?.services {
                Section {
                    Button {
                        withAnimation { deviceOpen.toggle() }
                    } label: {
                        HStack {
                            AboutHeader(title: "This \(Platform.deviceNoun)", symbol: "cpu")
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.down")
                                .rotationEffect(.degrees(deviceOpen ? 180 : 0))
                                .foregroundStyle(.boar(.muted))
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(deviceOpen ? Text("Expanded") : Text("Collapsed"))
                    .accessibilityIdentifier("about.thisDevice")
                }
                if deviceOpen {
                    DeviceInfoSections(services: services)
                }
            }

            Section {
                AddressRow("boarapp.com", label: String(localized: "Official website"))
                AddressRow("github.com/rferrari/boar-app", label: String(localized: "Source code"), note: "Open source, MIT.")
                AddressRow("x.com/boar_app", label: "X")
                AddressRow("farcaster.xyz/boarapp", label: "Farcaster")
            } header: {
                AboutHeader(title: "Links", symbol: "link")
            } footer: {
                BoarFooter {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Don't trust, verify.")
                            .font(.boar("ui.titleSm").weight(.bold))
                            .foregroundStyle(.boar(.link))
                        Text("News comes only from these addresses. Check the address before you download anything that says it is BOAR.")
                    }
                }
            }

            // BOAR Simple leaves out what points at screens it doesn't have.
            if !Edition.isSimple {
                Section {
                    if plugins.isEmpty {
                        AboutInfoRow("None on")
                    } else {
                        AboutInfoRow(verbatim: String(localized: "\(plugins.count) on"), plugins.joined(separator: ", "))
                    }
                } header: {
                    AboutHeader(title: "Plugins on", symbol: "puzzlepiece.extension")
                }
            }

            // BOAR Simple leaves out what points at screens it doesn't have.
            if !Edition.isSimple {
                Section {
                    AddressRow("huggingface.co/datasets/r4topunk/boar-packs", label: String(localized: "Packs from R4to's R&D Labs"))
                    // Each installed pack's licence, sources and notice (licence audit, Dec 5).
                    if let services = model?.services {
                        NavigationLink {
                            LicencesScreen(services: services, focus: nil)
                        } label: {
                            AboutInfoRow("Licence and sources", "Each installed pack: its licence, sources and notice.")
                        }
                    }
                } header: {
                    AboutHeader(title: "Knowledge packs", symbol: "books.vertical")
                }
            }

            Section {
                ForEach(Self.team, id: \.handle) { member in
                    TeamRow(name: member.name, handle: member.handle)
                }
            } header: {
                AboutHeader(title: "Core team, on X", symbol: "person.2")
            }

            Section {
                ForEach(AboutCredits.all, id: \.self) { credit in
                    LabeledContent {
                        Text(verbatim: credit.license)
                            .font(.boar("ui.subtext"))
                            .foregroundStyle(.boar(.secondary))
                    } label: {
                        Text(verbatim: credit.name)
                            .font(.boar("ui.subtext"))
                            .foregroundStyle(.boar(.primary))
                    }
                    .accessibilityElement(children: .combine)
                }
                builtWithLlama
                packCredits
            } header: {
                AboutHeader(title: "Credits", symbol: "heart")
            } footer: {
                BoarFooter {
                    Text("Standing on open work, each under its own license.")
                }
            }

            // Last, as the footer: how the addresses copy (android, Nov 10).
            Section {
            } footer: {
                BoarFooter {
                    Text("Tap or hold an address to copy it. Nothing opens from this page.")
                        .foregroundStyle(.boar(.dim))
                }
            }
        }
        .navigationTitle(AppScreen.about.title)
        .inlineNavigationTitle()
        .task {
            guard let services = model?.services else { return }
            packLicences = (try? await services.background { s in s.packs.open(catalog: s.catalog).map { PackLicences.of($0) } }) ?? []
        }
    }

    /// "Built with Llama" (Llama 3.2 Community License 1.b.i) while the catalog offers a Llama model to download: offering it is
    /// making it available, installed or not (licence audit, Dec 5).
    @ViewBuilder private var builtWithLlama: some View {
        if let catalog = model?.services?.catalog ?? (try? Catalog.bundled()), catalog.models.contains(where: { !$0.hidden && $0.license.hasPrefix("Llama") }) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Built with Llama")
                    .font(.boar("ui.body").weight(.semibold))
                    .foregroundStyle(.boar(.primary))
                Text("Llama 3.2 is licensed under the Llama 3.2 Community License, Copyright © Meta Platforms, Inc. All Rights Reserved.")
                    .font(.boar("ui.subtext"))
                    .foregroundStyle(.boar(.muted))
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// For the text in the packs (licence audit, Dec 5; adam approved): what was changed, the CC BY-SA 4.0 legal code to copy,
    /// and the credit lines a source asks for, only while an installed pack holds its text (CDC's non-endorsement, NLM's
    /// "Courtesy of MedlinePlus"), read from the packs' own meta; lines a pack asks for as they are.
    @ViewBuilder private var packCredits: some View {
        let credits = PackLicences.credits(packLicences)
        Text("Texts from Wikipedia and the other sources in the packs: converted to plain text and shortened; passages selected and compressed for answers. Authors: each article's history page, at the address under every source.")
            .font(.boar("ui.subtext"))
            .foregroundStyle(.boar(.secondary))
        AddressRow(PackLicences.ccBySa4.replacing("https://", with: ""), label: String(localized: "Licence text, CC BY-SA 4.0"), copy: PackLicences.ccBySa4)
        if credits.contains(.cdc) { AboutInfoRow("Source: CDC. BOAR's use of this material does not imply endorsement by CDC, HHS or the U.S. Government. It is available free of charge at cdc.gov.") }
        if credits.contains(.nlm) { AboutInfoRow("Courtesy of MedlinePlus from the National Library of Medicine.") }
        ForEach(packLicences.flatMap(\.creditLines).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }, id: \.self) { AboutInfoRow(verbatim: $0, nil) }
    }

    /// The mark, the tagline, then the version block: version, build and engine. Press and hold copies it with the device and
    /// the plugins on, for a bug report. Only the clipboard.
    private func top(plugins: [String]) -> some View {
        Section {
            VStack(spacing: 12) {
                Image(decorative: "Brand/mascot")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 72)
                Text("Your questions.\nYour phone. Your AI.")
                    .font(.boar("ui.title").weight(.bold))
                    .foregroundStyle(.boar(.heading))
                    .multilineTextAlignment(.center)
                versionBlock(plugins: plugins)
            }
            .frame(maxWidth: .infinity)
        }
        .listRowBackground(Color.clear)
    }

    private func versionBlock(plugins: [String]) -> some View {
        let kind = Self.debugBuild ? String(localized: "Development build") : String(localized: "Release build")
        let line = "\(kind) · \(Self.engine)"
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "v\(version) (\(build))")
                    .boarText("mono.sm")
                    .foregroundStyle(.boar(.primary))
                Text(verbatim: line)
                    .font(.boar("ui.subtext"))
                    .foregroundStyle(.boar(.secondary))
                Text("Press and hold to copy for a bug report.")
                    .font(.boar("ui.subtext"))
                    .foregroundStyle(.boar(.dim))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if copied {
                Label("Copied", systemImage: "checkmark")
                    .labelStyle(.titleAndIcon)
                    .boarText("mono.xs")
                    .foregroundStyle(.boar(.success))
            } else {
                Image(systemName: "doc.on.doc")
                    .foregroundStyle(.boar(.dim))
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .padding(.vertical, 6)
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
        .contentShape(.rect)
        .onLongPressGesture { copyReport(line: line, plugins: plugins) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text("Press and hold to copy for a bug report.")) { copyReport(line: line, plugins: plugins) }
    }

    private func copyReport(line: String, plugins: [String]) {
        let device = [DeviceName.current ?? DeviceName.identifier, ProcessInfo.processInfo.operatingSystemVersionString]
            .joined(separator: " · ")
        Platform.copy(AboutReport.text(version: "v\(version) (\(build)) · \(line)", device: device, plugins: plugins))
        withAnimation { copied = true }
        copies += 1
        let mine = copies
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if mine == copies { withAnimation { copied = false } }
        }
    }

    private static var debugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    /// llama.cpp runs on the CPU on iPhone and on the GPU (Metal) on the Mac.
    private static var engine: String {
        #if os(macOS)
        "llama.cpp b11010 · Metal"
        #else
        "llama.cpp b11010 · CPU"
        #endif
    }

    /// BOAR's core team on X, alphabetical by name (android AboutScreen's TEAM).
    private static let team = [
        Member(name: "Bielcx", handle: "bielthegoat"), Member(name: "Jasper", handle: "btcjasper"),
        Member(name: "r4to", handle: "r4topunk"), Member(name: "Sopa", handle: "sopaagency"),
        Member(name: "vaipraonde", handle: "arferrari"), Member(name: "vlad", handle: "sk8ordao"),
    ]

    private struct Member {
        let name: String
        let handle: String
    }
}
