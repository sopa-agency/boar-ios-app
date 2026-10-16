import BoarRAG
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Knowledge (android DocumentsScreen.kt + the knowledge packs, KnowledgeScreen.tsx's order): your own documents first,
/// imported from Files or from photos of pages, then the downloadable topic packs.
struct DocumentsScreen: View {
    let documents: DocumentsController
    let models: ModelsController
    @Environment(\.boarTheme) private var theme

    @State private var name = ""
    @State private var nameMissing = false
    @State private var pickingFiles = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var removing: KnowledgeBase.Collection?
    @FocusState private var nameFocused: Bool

    private static let importTypes: [UTType] = [.plainText, .text, .commaSeparatedText, .json, .pdf] + [UTType(filenameExtension: "md")].compactMap { $0 }

    var body: some View {
        List {
            importSection
            collectionsSection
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
        .navigationTitle(AppScreen.documents.title)
        .task { await documents.refresh() }
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: Self.importTypes, allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): startImport { documents.importFiles(urls, name: $0) }
            case .failure(let e): documents.error = e.localizedDescription
            }
        }
        .onChange(of: photoItems) { _, items in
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
        .alert("Name required", isPresented: $nameMissing) {
            Button("OK") { nameFocused = true }
        } message: {
            Text("Give this collection a name before importing.")
        }
        .confirmationDialog("Remove this collection?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { c in
            Button("Remove", role: .destructive) { documents.remove(c.id) }
        } message: { c in
            Text("This deletes \"\(c.name)\" (\(c.chunkCount) chunks) from your local knowledge base. This can't be undone: export it first to keep a copy.")
        }
        .onChange(of: documents.imported) { _, imported in
            if let imported { AccessibilityNotification.Announcement(String(localized: "Imported \(imported)")).post() }
        }
        .modelsToast(models)
    }

    private var importSection: some View {
        Section {
            TextField("Collection name (e.g. Project Specs)", text: $name)
                .focused($nameFocused)
                .submitLabel(.done)
                .disabled(documents.busy)
            Button("Import Files", systemImage: "doc.badge.plus") {
                if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { nameMissing = true } else { pickingFiles = true }
            }
            .disabled(documents.busy)
            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button("Import Photos of Pages", systemImage: "doc.viewfinder") { nameMissing = true }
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
                Label {
                    Text("Import failed: \(error)")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                }
                .font(BrandFont.caption)
                .foregroundStyle(theme.danger)
            }
        } header: {
            Text("Your Documents")
        } footer: {
            Text("Import .txt, .md, .csv, .json or .pdf files, or photos of pages. They're read and indexed on this iPhone only, never uploaded. Text in photos and scanned PDFs is recognized on the device.")
        }
    }

    @ViewBuilder private var collectionsSection: some View {
        Section {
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
        } header: {
            Text("Collections")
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

private struct CollectionRow: View {
    let collection: KnowledgeBase.Collection
    let documents: DocumentsController

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { collection.active }, set: { documents.setActive(collection.id, $0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: collection.name)
                        .font(BrandFont.titleSmall)
                    Text("\(collection.docCount) docs · \(collection.chunkCount) chunks")
                        .font(BrandFont.monoSmall)
                        .foregroundStyle(.secondary)
                    if let file = collection.sourceFilename {
                        Text(verbatim: file)
                            .font(BrandFont.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
            }
            .accessibilityHint("When off, answers don't search this collection")
            ShareLink(item: documents.exportFile(collection), preview: SharePreview(collection.name)) {
                Label("Export", systemImage: "square.and.arrow.up")
                    .font(BrandFont.captionSemibold)
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }
}

private struct ImportProgress: View {
    let stage: DocumentsController.Stage
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch stage {
            case .reading:
                ProgressView("Reading files…")
            case .recognizing(let done, let total):
                ProgressView(value: Double(done), total: Double(max(total, 1))) { Text("Recognizing text on the pages…") }
            case .chunking:
                ProgressView("Splitting into chunks…")
            case .embedding(let done, let total):
                ProgressView(value: Double(done), total: Double(max(total, 1))) { Text("Indexing \(done) of \(total)…") }
            }
            Button("Cancel Import", role: .cancel, action: onCancel)
                .buttonStyle(.borderless)
                .font(BrandFont.captionSemibold)
        }
        .font(BrandFont.caption)
    }
}
