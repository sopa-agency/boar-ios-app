import BoarCore
import BoarLlama
import BoarModels
import BoarRAG
import CoreTransferable
import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Sizes, speeds and times as the catalog cards print them (ModelsScreen.kt formatMB / formatSpeed / formatEta).
enum FeatureFormat {
    static func megabytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 MB" }
        if bytes >= 1024 * 1024 * 1024 { return String(format: "%.1f GB", locale: .init(identifier: "en_US_POSIX"), Double(bytes) / 1_073_741_824) }
        return String(format: "%.0f MB", locale: .init(identifier: "en_US_POSIX"), Double(bytes) / 1_048_576)
    }

    static func speed(_ bytesPerSecond: Double?) -> String? {
        guard let b = bytesPerSecond, b > 0 else { return nil }
        if b >= 1024 * 1024 { return String(format: "%.1f MB/s", locale: .init(identifier: "en_US_POSIX"), b / 1_048_576) }
        return String(format: "%.0f KB/s", locale: .init(identifier: "en_US_POSIX"), b / 1024)
    }

    static func eta(_ seconds: Double?) -> String? {
        guard let s = seconds, s > 0, s.isFinite else { return nil }
        return Duration.seconds(s.rounded(.up)).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }

    static func gigabytes(_ bytes: Int64) -> String {
        String(format: "%.1f GB", locale: .init(identifier: "en_US_POSIX"), Double(bytes) / 1_073_741_824)
    }

    /// "850 ms" under a second, "2.4 s" above (EvaluationScreen.kt formatMs).
    static func milliseconds(_ ms: Double?) -> String {
        guard let ms else { return "—" }
        if ms < 1000 { return String(format: "%.0f ms", locale: .init(identifier: "en_US_POSIX"), ms) }
        return String(format: "%.1f s", locale: .init(identifier: "en_US_POSIX"), ms / 1000)
    }
}

/// Indexes the built-in corpus and the downloaded JSON corpus packs into the knowledge base with the embedding model
/// (setup's index step, and ModelsViewModel.index after a pack download). Already indexed documents are skipped.
enum KnowledgeIndexer {
    struct MissingEmbedder: LocalizedError {
        var errorDescription: String? { String(localized: "The search model is missing. Run setup again from Settings → Recovery.") }
    }

    static func seedAll(services: BoarServices, shouldStop: @escaping @Sendable () -> Bool = { false },
                        onProgress: @escaping @Sendable (SeedCorpus.Progress) -> Void = { _ in }) async throws {
        guard let emb = services.installed(.embedding).first else { throw MissingEmbedder() }
        let embedder = try await LlamaSession.load(path: services.fileOf(emb).path(percentEncoded: false), params: EngineParams.embedder)
        do {
            var collections: [SeedCorpus.Collection] = []
            if let url = AppPaths.bundled("corpus", ext: "json"), let text = try? String(contentsOf: url, encoding: .utf8) {
                collections.append(SeedCorpus.Collection(id: SeedCorpus.builtin, docs: try SeedCorpus.docs(collectionId: SeedCorpus.builtin, json: text)))
            }
            for p in services.catalog.corpusCatalog where p.format != "sqlite-pack" && services.isPresent(p) {
                do {
                    let text = try String(contentsOf: services.fileOf(p), encoding: .utf8)
                    collections.append(SeedCorpus.Collection(id: p.id, docs: try SeedCorpus.docs(collectionId: p.id, json: text)))
                } catch {
                    collections.append(SeedCorpus.Collection(id: p.id, docs: [], error: error.localizedDescription))
                }
            }
            _ = try await SeedCorpus(kb: services.knowledgeBase, embed: { try await embedder.embed($0) })
                .seed(collections, onProgress: onProgress, shouldStop: shouldStop)
            await embedder.close()
        } catch {
            await embedder.close()
            throw error
        }
        services.packs.reload()
    }
}

/// A file made when the share sheet asks for it (a collection's JSON, an evaluation's JSONL or CSV): nothing is
/// written until the user picks a destination.
struct ExportedFile: Transferable {
    let filename: String
    let contents: @Sendable () async throws -> Data

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .data) { file in
            let dir = FileManager.default.temporaryDirectory.appending(path: "exports/\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appending(path: file.filename)
            try await file.contents().write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
        .suggestedFileName { $0.filename }
    }
}

/// A form row with a value on the right, selectable for copying (telemetry, About).
struct ValueRow: View {
    let label: LocalizedStringKey
    let value: String

    var body: some View {
        LabeledContent(label) {
            Text(verbatim: value)
                .font(BrandFont.mono)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}
