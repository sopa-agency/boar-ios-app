import BoarRAG
import SwiftUI

/// "Licence and sources" (android LicencesScreen; licence audit, Dec 5): each installed knowledge pack with its licence and
/// links to the licence texts, its sources, the day it was built and its own notice (meta.notice: where the text comes from,
/// its authors, what was changed), all read from the pack's meta. The law pack's disclaimer shows first, in the app's
/// language. `focus`: a pack id, from that pack's card in Knowledge: only that pack. Addresses copy, as on About; nothing opens.
struct LicencesScreen: View {
    let services: BoarServices
    let focus: String?
    @Environment(\.palette) private var palette
    @State private var packs: [PackLicence]?

    var body: some View {
        GroupedList {
            Section {
                Text("Each knowledge pack on this \(Platform.deviceNoun), with its licence, its sources and the notice it carries. Tap an address to copy it; nothing opens from this page.")
                    .font(.boar("ui.subtext"))
                    .foregroundStyle(.boar(.muted))
            }
            .listRowBackground(Color.clear)
            if let packs {
                if packs.isEmpty {
                    Section {
                        Text("No knowledge pack is installed.")
                            .foregroundStyle(.boar(.secondary))
                    }
                }
                ForEach(packs, id: \.id) { PackLicenceSections(licence: $0) }
            }
        }
        .navigationTitle(Text("Licence and sources"))
        .inlineNavigationTitle()
        // Opening the packs reads their files: off the main thread.
        .task(id: focus) {
            let focus = focus
            let pt = PackText.appIsPortuguese
            packs = (try? await services.background { s in
                s.packs.open(catalog: s.catalog).filter { focus == nil || $0.id == focus }.map { PackLicences.of($0, pt: pt) }
            }) ?? []
        }
    }
}

/// One pack: its law disclaimer, licence and its links, sources, built day, credit lines, then the notice as the pack wrote it.
private struct PackLicenceSections: View {
    let licence: PackLicence
    @Environment(\.palette) private var palette

    var body: some View {
        Section {
            if licence.legal {
                Text("Not legal advice. These texts may be out of date: always check the official source.")
                    .font(.boar("ui.body").weight(.semibold))
                    .foregroundStyle(Color(palette.textAccentAmber))
                    .padding(.vertical, 4)
                    .listRowBackground(Color(palette.amberBgSubtle))
            }
            if let disclaimer = licence.disclaimer {
                Text(verbatim: disclaimer)
                    .font(.boar("ui.subtext"))
                    .foregroundStyle(.boar(.secondary))
            }
            field("Licence") {
                Text(verbatim: licence.license ?? "—")
                    .font(.boar("ui.body"))
                    .foregroundStyle(.boar(.primary))
                ForEach(PackLicences.licenceLinks(licence.license), id: \.url) { link in
                    AddressRow(link.url.replacing("https://", with: ""), label: link.name, copy: link.url)
                }
            }
            if !licence.sources.isEmpty {
                field("Sources") {
                    ForEach(licence.sources, id: \.key) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: s.name + (s.documents.map { " · " + String(localized: "\($0.formatted()) documents") } ?? ""))
                                .font(.boar("ui.body"))
                                .foregroundStyle(.boar(.primary))
                            ForEach(s.licenses, id: \.self) { l in
                                Text(verbatim: l)
                                    .font(.boar("ui.subtext"))
                                    .foregroundStyle(.boar(.secondary))
                            }
                        }
                    }
                }
            }
            if let built = licence.builtAt {
                field("Built") {
                    Text(verbatim: built)
                        .boarText("mono.sm")
                        .foregroundStyle(.boar(.secondary))
                }
            }
            if !licence.creditLines.isEmpty {
                field("Credit") {
                    ForEach(licence.creditLines, id: \.self) { line in
                        Text(verbatim: line)
                            .font(.boar("ui.subtext"))
                            .foregroundStyle(.boar(.secondary))
                    }
                }
            }
            field("The pack's notice") {
                if let notice = licence.notice {
                    Text(verbatim: notice)
                        .font(.boar("ui.subtext"))
                        .foregroundStyle(.boar(.secondary))
                        .textSelection(.enabled)
                } else {
                    Text("This pack carries no notice of its own. Its texts keep the licence above. Authors: the contributors in each article's history, at the address under every source. Changes: converted to plain text and shortened; passages selected and compressed for answers.")
                        .font(.boar("ui.subtext"))
                        .foregroundStyle(.boar(.muted))
                }
            }
        } header: {
            Text(verbatim: licence.name)
                .font(.boar("ui.titleSm").weight(.semibold))
                .foregroundStyle(.boar(.link))
                .textCase(nil)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// A small accent label over its lines.
    private func field<Content: View>(_ label: LocalizedStringKey, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .boarText("mono.xs")
                .fontWeight(.bold)
                .foregroundStyle(Color(palette.textAccentEmerald))
            content()
        }
    }
}

/// The licences of the packs on this device, as a sheet over Knowledge: one pack (its card's link).
struct LicencesSheet: View {
    let services: BoarServices
    let focus: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LicencesScreen(services: services, focus: focus)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .macSheetSize()
    }
}
