import BoarAnswer
import BoarModels
import SwiftUI

/// The drawer (Drawer.tsx) as a sidebar: a new chat, recent sessions (open, rename, delete), the other screens, and
/// the live RAM/disk footer.
struct SessionsSidebar: View {
    @Environment(AppModel.self) private var model
    let chat: ChatController
    @State private var renaming: ChatSession?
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
                        .font(BrandFont.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(model.sessions) { session in
                    SessionRow(session: session)
                        .tag(SidebarItem.session(session.id))
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                Task { await model.deleteSession(session.id) }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .disabled(chat.isAnswering && chat.sessionId == session.id)
                            Button {
                                newTitle = session.title
                                renaming = session
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            .tint(.indigo)
                        }
                        .contextMenu {
                            Button {
                                newTitle = session.title
                                renaming = session
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                Task { await model.deleteSession(session.id) }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .disabled(chat.isAnswering && chat.sessionId == session.id)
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
                Button {
                    model.newChat()
                } label: {
                    Label("New Chat", systemImage: "square.and.pencil")
                }
                .disabled(chat.isAnswering)
            }
        }
        .safeAreaInset(edge: .bottom) {
            SidebarFooter(lastTokPerSec: chat.isAnswering ? nil : chat.lastTokPerSec)
        }
        .refreshable { model.reloadSessions() }
        .alert("Rename Chat", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $newTitle)
            Button("Cancel", role: .cancel) { renaming = nil }
            Button("Rename") {
                if let s = renaming { Task { await model.renameSession(s.id, to: newTitle) } }
                renaming = nil
            }
        }
    }
}

private struct SessionRow: View {
    let session: ChatSession

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(session.title)
                .font(BrandFont.bodyMedium)
                .lineLimit(1)
            Text(Date(timeIntervalSince1970: Double(session.updatedAt) / 1000), format: .relative(presentation: .named))
                .font(BrandFont.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// ONLINE / OFFLINE (ChatHeader.tsx StatusPill). BOAR doesn't need the connection: the popover says so.
struct OfflineBadge: View {
    let online: Bool
    @State private var explaining = false

    var body: some View {
        Button {
            explaining = true
        } label: {
            Label(online ? "Online" : "Offline", systemImage: online ? "wifi" : "airplane")
                .labelStyle(.titleAndIcon)
                .font(BrandFont.captionSemibold)
                .textCase(.uppercase)
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
        .tint(online ? .orange : .green)
        .accessibilityHint("Explains what BOAR does with the connection")
        .popover(isPresented: $explaining) {
            VStack(alignment: .leading, spacing: 8) {
                Text(online ? "You're online" : "You're offline").font(BrandFont.titleSmall)
                Text(online
                     ? "BOAR doesn't need the internet: answers, search and your library all work on this iPhone. Only downloading models or packs uses the connection."
                     : "No internet connection. Everything works: answers, search and your library are all on this iPhone.")
                    .font(BrandFont.subtext)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding()
            .frame(idealWidth: 300)
            .presentationCompactAdaptation(.popover)
        }
    }
}

/// DrawerFooterStats.tsx: the app's RAM and BOAR's disk use against its budgets, and the last answer's speed.
private struct SidebarFooter: View {
    @Environment(AppModel.self) private var model
    let lastTokPerSec: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let services = model.services {
                UsageBar(label: "RAM", symbol: "memorychip", used: model.stats.ramBytes, total: services.catalog.ramBudgetBytes, color: .green)
                UsageBar(label: "Disk", symbol: "internaldrive", used: model.stats.diskBytes, total: services.catalog.storageBudgetBytes, color: .cyan)
            }
            if let lastTokPerSec {
                Label("\(Receipt.rate(lastTokPerSec)) tok/s last answer", systemImage: "bolt.fill")
                    .font(BrandFont.monoSmall)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
        .task {
            guard let services = model.services else { return }
            while !Task.isCancelled {
                await model.stats.refresh(services: services)
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
}

private struct UsageBar: View {
    let label: LocalizedStringKey
    let symbol: String
    let used: Int64
    let total: Int64
    let color: Color

    private var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    var body: some View {
        HStack(spacing: 8) {
            Label(label, systemImage: symbol)
                .labelStyle(.iconOnly)
                .frame(width: 18)
            Gauge(value: min(fraction, 1)) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
                .tint(fraction > 1 ? .red : color)
            Text(LiveStats.usage(used, total))
                .font(BrandFont.monoSmall)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(LiveStats.usage(used, total)))
    }
}
