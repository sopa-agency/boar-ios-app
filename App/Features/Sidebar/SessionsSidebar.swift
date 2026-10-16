import BoarAnswer
import SwiftUI

/// The drawer (Drawer.tsx) as a sidebar: a new chat, recent sessions (open, rename, delete), the other screens, and
/// the live RAM/disk footer.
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
                Label("New Chat", systemImage: "square.and.pencil")
                    .tag(SidebarItem.newChat)
            }

            Section("Recent Sessions") {
                if model.sessions.isEmpty {
                    Text("Your chats appear here.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.sessions) { session in
                    SessionRow(session: session)
                        .tag(SidebarItem.session(session.id))
                        .swipeActions(edge: .trailing) {
                            Button("Delete", systemImage: "trash", role: .destructive) { deleting = session }
                                .disabled(isAnswering(in: session))
                            Button("Rename", systemImage: "pencil") { startRename(session) }
                        }
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") { startRename(session) }
                            Button("Delete", systemImage: "trash", role: .destructive) { deleting = session }
                                .disabled(isAnswering(in: session))
                        }
                }
            }

            Section("Library") {
                ForEach(AppScreen.allCases) { screen in
                    Label(screen.title, systemImage: screen.symbol)
                        .tag(SidebarItem.screen(screen))
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle(Text(verbatim: "BOAR"))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                OfflineBadge(online: model.connectivity.online)
            }
            ToolbarItem(placement: .primaryAction) {
                Button("New Chat", systemImage: "square.and.pencil", action: model.newChat)
                    .disabled(chat.isAnswering)
            }
        }
        .safeAreaBar(edge: .bottom) {
            SidebarFooter(lastTokPerSec: chat.isAnswering ? nil : chat.lastTokPerSec)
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
