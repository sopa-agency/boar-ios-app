import BoarRAG
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Knowledge (android DocumentsScreen.kt + the knowledge packs, KnowledgeScreen.tsx's order): your own collections first,
/// added from Files or from photos of pages with the toolbar's Add menu, then the library BOAR searches (Essentials, Extended,
/// Wikipedia).
struct DocumentsScreen: View {
    let documents: DocumentsController
    let models: ModelsController

    /// What was picked, waiting for its collection name.
    private enum Pending {
        case files([URL])
        case photos([Data])
    }

    @State private var pickingFiles = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var pending: Pending?
    @State private var naming = false
    @State private var name = ""
    @State private var removing: KnowledgeBase.Collection?

    private static let importTypes: [UTType] = [.plainText, .text, .commaSeparatedText, .json, .pdf] + [UTType(filenameExtension: "md")].compactMap { $0 }

    var body: some View {
        List {
            if let stage = documents.stage {
                Section {
                    ImportProgress(stage: stage, onCancel: documents.cancelImport)
                }
            }
            if let error = documents.error {
                Section {
                    Label("Import failed: \(error)", systemImage: Symbols.error)
                        .foregroundStyle(.red)
                }
            }

            Section {
                if documents.collections.isEmpty {
                    ContentUnavailableView {
                        Label("No Collections Yet", systemImage: Symbols.library)
                    } description: {
                        Text("Add files or photos of pages. BOAR reads them on this iPhone and never uploads them.")
                    } actions: {
                        addMenu
                            .buttonStyle(.bordered)
                    }
                }
                ForEach(documents.collections, id: \.id) { c in
                    CollectionRow(collection: c, documents: documents)
                        .swipeActions(edge: .trailing) {
                            Button("Delete", systemImage: Symbols.delete, role: .destructive) { removing = c }
                        }
                        .swipeActions(edge: .leading) {
                            ShareLink(item: documents.exportFile(c), preview: SharePreview(c.name)) {
                                Label("Export", systemImage: "square.and.arrow.up")
                            }
                            .tint(.accentColor)
                        }
                        .contextMenu {
                            ShareLink(item: documents.exportFile(c), preview: SharePreview(c.name)) {
                                Label("Export", systemImage: "square.and.arrow.up")
                            }
                            Button("Delete", systemImage: Symbols.delete, role: .destructive) { removing = c }
                        }
                }
            } header: {
                Text("Your Collections")
            } footer: {
                if !documents.collections.isEmpty {
                    Text("Turned-off collections are not used in answers.")
                }
            }

            if !models.knowledgePacks.isEmpty {
                Section {
                    ForEach(models.knowledgePacks) { pack in
                        PackRow(pack: pack, controller: models)
                    }
                } header: {
                    Text("Library")
                } footer: {
                    Text("What BOAR searches offline, besides your collections. Wikipedia text is CC BY-SA 4.0.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(AppScreen.documents.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                addMenu
            }
        }
        .task { await documents.refresh() }
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: Self.importTypes, allowsMultipleSelection: true, onCompletion: filesPicked)
        .onChange(of: photoItems) { _, items in photosPicked(items) }
        .alert("Name This Collection", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Import", action: startImport)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel, action: cancelNaming)
        } message: {
            Text("Answers can cite it by this name.")
        }
        .confirmationDialog("Delete this collection?", item: $removing, titleVisibility: .visible) { c in
            Button("Delete", role: .destructive) { documents.remove(c.id) }
        } message: { c in
            Text("This deletes \"\(c.name)\" from BOAR. This can't be undone: export it first to keep a copy.")
        }
        .onChange(of: documents.imported) { _, imported in
            if let imported { AccessibilityNotification.Announcement(String(localized: "Imported \(imported)")).post() }
        }
        .modelsToast(models)
    }

    private var addMenu: some View {
        Menu("Add Documents", systemImage: "plus") {
            Button("Import Files", systemImage: "doc.badge.plus", action: pickFiles)
            PhotosPicker(selection: $photoItems, maxSelectionCount: 50, matching: .images) {
                Label("Photos of Pages", systemImage: "doc.viewfinder")
            }
        }
        .disabled(documents.busy)
    }

    private func pickFiles() {
        pickingFiles = true
    }

    private func filesPicked(_ result: Result<[URL], any Error>) {
        switch result {
        case .success(let urls):
            guard let first = urls.first else { return }
            pending = .files(urls)
            askName(first.deletingPathExtension().lastPathComponent)
        case .failure(let e):
            documents.error = e.localizedDescription
        }
    }

    private func photosPicked(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        photoItems = []
        Task {
            var images: [Data] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self) { images.append(data) }
            }
            guard !images.isEmpty else { return }
            pending = .photos(images)
            askName(String(localized: "Scanned Pages"))
        }
    }

    private func askName(_ suggestion: String) {
        name = suggestion
        naming = true
    }

    private func startImport() {
        let collection = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collection.isEmpty, let picked = pending else { return }
        pending = nil
        switch picked {
        case .files(let urls): documents.importFiles(urls, name: collection)
        case .photos(let images): documents.importPhotos(images, name: collection)
        }
    }

    private func cancelNaming() {
        pending = nil
    }
}
