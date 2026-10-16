import BoarRAG
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Knowledge (android DocumentsScreen.kt + the knowledge packs, KnowledgeScreen.tsx's order): your own documents first,
/// imported from Files or from photos of pages, then the downloadable topic packs.
struct DocumentsScreen: View {
    let documents: DocumentsController
    let models: ModelsController

    @State private var name = ""
    @State private var nameMissing = false
    @State private var pickingFiles = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var removing: KnowledgeBase.Collection?
    @FocusState private var nameFocused: Bool

    private static let importTypes: [UTType] = [.plainText, .text, .commaSeparatedText, .json, .pdf] + [UTType(filenameExtension: "md")].compactMap { $0 }

    private var nameEmpty: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        List {
            Section {
                TextField("Collection name (e.g. Project Specs)", text: $name)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .disabled(documents.busy)
                Button("Import Files", systemImage: "doc.badge.plus", action: importFiles)
                    .disabled(documents.busy)
                if nameEmpty {
                    Button("Import Photos of Pages", systemImage: "doc.viewfinder", action: requireName)
                        .disabled(documents.busy)
                } else {
                    PhotosPicker(selection: $photoItems, maxSelectionCount: 50, matching: .images) {
                        Label("Import Photos of Pages", systemImage: "doc.viewfinder")
                    }
                    .disabled(documents.busy)
                }
                if let stage = documents.stage {
                    ImportProgress(stage: stage, onCancel: documents.cancelImport)
                }
                if let error = documents.error {
                    Label("Import failed: \(error)", systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Your Documents")
            } footer: {
                Text("Import .txt, .md, .csv, .json or .pdf files, or photos of pages. They're read and indexed on this iPhone only, never uploaded. Text in photos and scanned PDFs is recognized on the device.")
            }

            Section("Collections") {
                if documents.collections.isEmpty {
                    ContentUnavailableView("No Collections Yet", systemImage: "books.vertical",
                                           description: Text("Name a collection, then import files or photos into it."))
                }
                ForEach(documents.collections, id: \.id) { c in
                    CollectionRow(collection: c, documents: documents)
                        .swipeActions(edge: .trailing) {
                            Button("Remove", systemImage: "trash", role: .destructive) { removing = c }
                        }
                        .contextMenu {
                            ShareLink(item: documents.exportFile(c), preview: SharePreview(c.name)) {
                                Label("Export", systemImage: "square.and.arrow.up")
                            }
                            Button("Remove", systemImage: "trash", role: .destructive) { removing = c }
                        }
                }
            }

            if !models.knowledgePacks.isEmpty {
                Section {
                    ForEach(models.knowledgePacks) { pack in
                        CatalogRow(asset: pack, controller: models)
                    }
                } header: {
                    Text("Topic Packs")
                } footer: {
                    Text("Collections on one subject, readable without internet. Each file is checked before use.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(AppScreen.documents.title)
        .task { await documents.refresh() }
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: Self.importTypes, allowsMultipleSelection: true, onCompletion: filesPicked)
        .onChange(of: photoItems) { _, items in photosPicked(items) }
        .alert("Name required", isPresented: $nameMissing) {
            Button("OK", action: focusName)
        } message: {
            Text("Give this collection a name before importing.")
        }
        .confirmationDialog("Remove this collection?", item: $removing, titleVisibility: .visible) { c in
            Button("Remove", role: .destructive) { documents.remove(c.id) }
        } message: { c in
            Text("This deletes \"\(c.name)\" (\(c.chunkCount) chunks) from your local knowledge base. This can't be undone: export it first to keep a copy.")
        }
        .onChange(of: documents.imported) { _, imported in
            if let imported { AccessibilityNotification.Announcement(String(localized: "Imported \(imported)")).post() }
        }
        .modelsToast(models)
    }

    private func importFiles() {
        if nameEmpty { nameMissing = true } else { pickingFiles = true }
    }

    private func requireName() {
        nameMissing = true
    }

    private func focusName() {
        nameFocused = true
    }

    private func filesPicked(_ result: Result<[URL], any Error>) {
        switch result {
        case .success(let urls): startImport { documents.importFiles(urls, name: $0) }
        case .failure(let e): documents.error = e.localizedDescription
        }
    }

    private func photosPicked(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        photoItems = []
        let collection = name.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            var images: [Data] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self) { images.append(data) }
            }
            startImport(named: collection) { documents.importPhotos(images, name: $0) }
        }
    }

    private func startImport(named: String? = nil, _ action: (String) -> Void) {
        let collection = (named ?? name).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collection.isEmpty else { nameMissing = true; return }
        nameFocused = false
        action(collection)
        name = ""
    }
}
