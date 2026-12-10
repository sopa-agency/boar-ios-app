import BoarModels
import SwiftUI

/// A knowledge pack's text in the app's language (android I18n.kt assetLabel / assetDescription): the manual
/// `packs.<id>.label` / `packs.<id>.description` entries of Localizable.xcstrings, else the catalog's own English.
extension CatalogAsset {
    private func packString(_ part: String) -> String? {
        let key = "packs.\(id).\(part)"
        let text = Bundle.main.localizedString(forKey: key, value: nil, table: nil)
        return text == key ? nil : text
    }

    /// "Arts, literature & music (Portuguese)" in English, "Artes, literatura e música (inglês)" in Portuguese; else the short name.
    var packLabel: String { packString("label") ?? shortName }

    /// The pack's description in the app's language; else the catalog's, with the old "aoair" name replaced.
    var packDescription: String {
        packString("description") ?? description.replacing("not vetted by aoair", with: "not vetted by BOAR")
    }

    /// The pack's language as its chip shows it ("EN" / "PT"); nil for a model.
    var languageChip: String? { language?.uppercased() }
}

enum PackText {
    /// The app is in Portuguese (the pack texts, the licence disclaimers and the topic chips follow it).
    static var appIsPortuguese: Bool { PackTopic.packLanguage(Bundle.main.preferredLocalizations.first) == "pt" }
}

/// A pack's description on its card (android PackDescriptionText): over 120 characters it shows cut at a word with "… more",
/// a tap shows it whole with "less" to fold it back. A shorter one shows whole, with no link.
struct PackDescriptionText: View {
    let asset: CatalogAsset
    @State private var open = false

    var body: some View {
        let full = asset.packDescription
        if let cut = PackDescription.cut(full) {
            let more = String(localized: "more"), less = String(localized: "less")
            Button { open.toggle() } label: {
                (Text(verbatim: open ? full + " " : cut + "… ") + Text(verbatim: open ? less : more).bold().foregroundStyle(.boar(.link)))
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityHint(open ? less : more)
        } else {
            Text(verbatim: full)
        }
    }
}
