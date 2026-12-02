import SwiftUI

/// Sessions sidebar → chat (or another screen). On iPhone it opens on the chat; the sidebar is one back-swipe away.
struct MainSplitView: View {
    @Environment(AppModel.self) private var model
    let chat: ChatController
    @State private var compactColumn: NavigationSplitViewColumn = .detail
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    #if os(iOS)
    /// Read here, outside the split: inside it the sidebar column can report compact on a full-screen iPad (review of #79).
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var body: some View {
        @Bindable var model = model
        NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: $compactColumn) {
            SessionsSidebar(chat: chat, themed: listThemed)
                #if os(macOS)
                .navigationSplitViewColumnWidth(min: 220, ideal: 240, max: 320)
                #else
                .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 360)
                #endif
        } detail: {
            NavigationStack {
                switch model.selection {
                case .screen(let screen):
                    DestinationScreen(screen: screen)
                case .newChat, .session, .none:
                    ChatView(chat: chat)
                }
            }
        }
        .onChange(of: model.selection) { _, item in model.select(item) }
        .sheet(item: Binding(get: { model.pluginSheet.map(PluginSheetItem.init) }, set: { model.pluginSheet = $0?.id })) { item in
            if !Edition.isSimple, let lab = Labs.shared.byId(item.id) {
                NavigationStack {
                    LabPage(lab: lab)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { model.pluginSheet = nil } } }
                }
            }
        }
        .debugSidebar($compactColumn)
    }

    /// The chat list is a screen of its own (iPhone, or an iPad app in a narrow window): it takes the theme's colors.
    private var listThemed: Bool {
        #if os(iOS)
        sizeClass == .compact
        #else
        false
        #endif
    }
}

/// A plugin's page shown over the chat.
private struct PluginSheetItem: Identifiable {
    let id: String
}
