import Foundation
import Testing
@testable import BoarModels

/// The app names catalog assets in plain words in App/Features/Shared/ModelCopy.swift. An asset missing there falls back
/// to its raw catalog label (sentence case, "+1,000 topics") next to the plain names, so every pack and suggested model
/// the app lists must have a row in that table.
@Suite struct PlainCopyTests {
    let catalog = try! Catalog.bundled()

    private var copySource: String {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return (try? String(contentsOf: root.appending(path: "App/Features/Shared/ModelCopy.swift"), encoding: .utf8)) ?? ""
    }

    @Test func everyListedPackAndModelHasAPlainName() {
        let source = copySource
        #expect(!source.isEmpty, "ModelCopy.swift not found")
        let listed = catalog.models.filter { ($0.kind == .corpus || $0.kind == .llm || $0.kind == .embedding) && !$0.hidden }
        for asset in listed {
            #expect(source.contains("case \"\(asset.id)\":"), "\(asset.id) has no plain name in ModelCopy.swift")
        }
    }
}
