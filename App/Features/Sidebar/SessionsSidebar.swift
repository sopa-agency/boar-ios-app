import BoarAnswer
import SwiftUI

/// The drawer (Drawer.tsx) as a sidebar: recent chats (open, rename, delete) and the library (Documents, Models). Settings
/// and New Chat share the one compact top bar.
struct SessionsSidebar: View {
    @Environment(AppModel.self) private var model
    let chat: ChatController
    @State private var renaming: ChatSession?
    @State private var deleting: ChatSession?
    @State private var newTitle = ""

    var body: some View {
        @Bindable var model = model
        List(selection: $model.selection) {
            Section {
                ForEach(AppScreen.sidebarCases) { screen in
                    Label(screen.title, systemImage: screen.symbol)
                        .tag(SidebarItem.screen(screen))
                }
            }

            Section {
                if model.sessions.isEmpty {
                    Text("Your chats appear here.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.sessions) { session in
                    SessionRow(session: session)
                        .tag(SidebarItem.session(session.id))
                        .swipeActions(edge: .trailing) {
                            Button("Delete", systemImage: Symbols.delete, role: .destructive) { deleting = session }
                                .disabled(isAnswering(in: session))
                            Button("Rename", systemImage: "pencil") { startRename(session) }
                        }
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") { startRename(session) }
                            Button("Delete", systemImage: Symbols.delete, role: .destructive) { deleting = session }
                                .disabled(isAnswering(in: session))
                        }
                }
            } header: {
                Text("Chats")
            } footer: {
                Label("Works without internet", systemImage: Symbols.offline)
            }
        }
        .listStyle(.sidebar)
        .navigationTitle(Text(verbatim: "BOAR"))
        // One compact bar: Settings on the left, New Chat on the right, the title between them. No large title row
        // and no bottom bar holding a lone button.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Settings", systemImage: AppScreen.settings.symbol, action: openSettings)
            }
            ToolbarItem(placement: .primaryAction) {
                Button("New Chat", systemImage: Symbols.newChat, action: model.newChat)
                    .disabled(chat.isAnswering)
            }
        }
        .refreshable { model.reloadSessions() }
        .alert("Rename Chat", item: $renaming) { session in
            TextField("Title", text: $newTitle)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { rename(session) }
        }
        .confirmationDialog("Delete this chat?", item: $deleting, titleVisibility: .visible) { session in
            Button("Delete", role: .destructive) { delete(session) }
        } message: { session in
            Text("\"\(session.title)\" and its messages are deleted from this iPhone.")
        }
    }

    private func openSettings() {
        model.selection = .screen(.settings)
    }

    private func isAnswering(in session: ChatSession) -> Bool {
        chat.isAnswering && chat.sessionId == session.id
    }

    private func startRename(_ session: ChatSession) {
        newTitle = session.title
        renaming = session
    }

    private func rename(_ session: ChatSession) {
        let title = newTitle
        Task { await model.renameSession(session.id, to: title) }
    }

    private func delete(_ session: ChatSession) {
        Task { await model.deleteSession(session.id) }
    }
}
