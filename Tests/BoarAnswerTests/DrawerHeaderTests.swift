import Testing

/// Android DrawerHeaderTest (1851b3b7; adam, Dec 3): the menu's top row is "BOAR - Settings | New chat", icons only; the
/// tagline under BOAR and the "+ New chat" row above the chat list are gone. iOS keeps its one compact navigation bar
/// (Settings and New Chat are its two icon buttons), so the list starts right under it. Read from the source.
@Suite struct DrawerHeaderTests {
    private let sidebar = (try? AppSource.text("App/Features/Sidebar/SessionsSidebar.swift")) ?? ""

    @Test func boarAloneNoTagline() {
        #expect(sidebar.contains("navigationTitle(Text(verbatim: \"BOAR\"))"))
        #expect(!sidebar.contains("drawer.subtitle") && !sidebar.contains("Adaptive Local Intelligence"))
    }

    @Test func settingsAndNewChatAreIconButtonsInTheBar() throws {
        let bar = try AppSource.slice(sidebar, after: ".toolbar {", before: ".refreshable")
        let settings = try #require(bar.range(of: "action: openSettings"))
        let newChat = try #require(bar.range(of: "action: model.newChat"))
        #expect(settings.lowerBound < newChat.lowerBound)
        #expect(bar.contains("icon: AppScreen.settings.symbol") && bar.contains("icon: Symbols.newChat"))
    }

    @Test func noNewChatRowInTheList() throws {
        let list = try AppSource.slice(sidebar, after: "List(selection: $model.selection) {", before: ".listStyle(.sidebar)")
        #expect(!list.contains("New Chat") && !list.contains("model.newChat"))
    }
}
