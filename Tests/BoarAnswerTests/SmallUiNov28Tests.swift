import Testing

/// Android SmallUiNov28Test (8b1fbe30; adam, Nov 28): "the plugin drawer show cohazard as off, lets remove that, dont
/// need"; "i miss the this phone, we can add that on about & info as collapsed section". The Model Catalog half (Discover
/// and Models Evaluation after the models) has nothing to move on iOS: neither card is in its list.
@Suite struct SmallUiNov28Tests {
    @Test func thePluginSheetListsNoPluginsAsOff() throws {
        let sheet = try AppSource.text("App/Features/Labs/PluginsSheet.swift")
        #expect(!sheet.contains("offListed") && !sheet.contains("Text(\"OFF\")") && !sheet.contains("String(localized: \"Off\")"))
        // The icon's own rules still count them.
        #expect(try AppSource.text("App/Features/Labs/Labs.swift").contains("offListed: offListed.map(\\.id)"))
    }

    @Test func aboutHasThisPhoneFoldedWithThePhonesRows() throws {
        let about = try AppSource.text("App/Features/About/AboutScreen.swift")
        #expect(about.contains("@State private var deviceOpen = false"))
        #expect(about.contains("AboutHeader(title: \"This \\(Platform.deviceNoun)\""))
        let open = try AppSource.slice(about, after: "if deviceOpen {", before: "}")
        #expect(open.contains("DeviceInfoSections(services: services)"))
        // The same rows as Advanced's iPhone & Storage.
        #expect(try AppSource.text("App/Features/Settings/DeviceInfoScreen.swift").contains("DeviceInfoSections(services: services)"))
        #expect(try AppSource.portuguese("This %@") == "Este %@")
    }
}

/// Android PluginSheetNameTest (7aa91ac6; adam, 27 Nov): Press's row read "5 in <project>…" and its own name was
/// squeezed out. The count is at most half the name's room and cut with an ellipsis.
@Suite struct PluginSheetNameTests {
    @Test func theCountNeverSqueezesTheNameOut() throws {
        let sheet = try AppSource.text("App/Features/Labs/PluginsSheet.swift")
        let row = try AppSource.slice(sheet, after: "private struct SheetRow: View {", before: "\n}\n")
        #expect(row.contains("NameAndCount {"))
        let count = try AppSource.slice(row, after: "Text(verbatim: trailing)", before: "}")
        #expect(count.contains(".lineLimit(1)") && count.contains(".truncationMode(.tail)"))
        let layout = try AppSource.slice(sheet, after: "private struct NameAndCount: Layout {", before: "\n}\n")
        #expect(layout.contains("min(countIdeal, max(0, width - spacing) / 3)"))
    }
}
