import CryptoKit
import Foundation
import Testing
@testable import BoarModels

/// Pack updates (port of PackUpdateTest.kt; adam, Dec 7, "a+b"): (a) a new edition is a new file name,
/// `<id>-2026.12.sqlite`; the old edition keeps working until the new one is in, then goes. (b) a file whose catalog hash changed
/// under the same name is outdated, not resumed into: the update downloads beside it and replaces it only once verified.
@Suite(.serialized) struct PackUpdateTests {
    static let old = seededBytes(400_000, seed: 1)
    static let new = seededBytes(400_000, seed: 2)
    static let sqlite = "corpus/wiki-arts-en-topic-r2.sqlite"
    static let edition = "corpus/wiki-arts-en-topic-r2-2026.12.sqlite"

    static func sha(_ b: [UInt8]) -> String { SHA256.hash(data: b).map { String(format: "%02x", $0) }.joined() }

    struct Env {
        let server = TestHTTPServer(served: PackUpdateTests.old)
        let dir: URL

        init() throws {
            dir = FileManager.default.temporaryDirectory.appendingPathComponent("boar-packs-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            server.start()
        }

        func finish() { server.stop(); try? FileManager.default.removeItem(at: dir) }

        func pack(_ filename: String, _ bytes: [UInt8]) -> CatalogAsset {
            CatalogAsset(
                id: "wiki-arts-en-topic-r2", kind: .corpus, label: "Arts", filename: filename, sizeBytes: Int64(bytes.count),
                sha256: PackUpdateTests.sha(bytes), sourceUrl: "http://127.0.0.1:\(server.port)/p.sqlite", license: "CC", description: "",
                required: false, format: "sqlite-pack", language: "en")
        }

        func store(_ a: CatalogAsset) -> AssetStore {
            AssetStore(filesDir: dir, catalog: Catalog(storageBudgetBytes: 50_000_000_000, ramBudgetBytes: 12 << 30, models: [a], tiers: []))
        }

        func file(_ name: String) -> URL { dir.appendingPathComponent(name) }
        func bytes(_ name: String) throws -> [UInt8] { Array(try Data(contentsOf: file(name))) }
    }

    @Test func aPackWhoseCatalogHashChangedUnderTheSameNameIsOutdatedAndStillUsable() async throws {
        let env = try Env(); defer { env.finish() }
        let v1 = env.pack(Self.sqlite, Self.old)
        try await env.store(v1).download(v1)
        let v2 = env.pack(Self.sqlite, Self.new)
        let st = env.store(v2).status(v2)
        #expect(st.present)
        #expect(st.outdated)
    }

    @Test func theUpdateDownloadsBesideTheOldFileAndReplacesItOnlyOnceVerified() async throws {
        let env = try Env(); defer { env.finish() }
        let v1 = env.pack(Self.sqlite, Self.old)
        try await env.store(v1).download(v1)
        let v2 = env.pack(Self.sqlite, Self.new)
        let s = env.store(v2)
        env.server.served = Self.new
        env.server.refuse("/p.sqlite", 429)
        await #expect(throws: (any Error).self) { try await s.download(v2) }
        #expect(try env.bytes(Self.sqlite) == Self.old)
        env.server.allow("/p.sqlite")
        try await s.download(v2)
        #expect(try env.bytes(Self.sqlite) == Self.new)
        #expect(!s.status(v2).outdated)
        #expect(s.status(v2).checksumOk == true)
        #expect(try FileManager.default.contentsOfDirectory(atPath: env.file("corpus").path).allSatisfy { !$0.hasSuffix(".update") })
    }

    @Test func anOlderEditionIsUsedAndShownAsOutdatedUntilTheNewEditionIsInThenItGoes() async throws {
        let env = try Env(); defer { env.finish() }
        let v1 = env.pack(Self.sqlite, Self.old)
        try await env.store(v1).download(v1)
        let v2 = env.pack(Self.edition, Self.new)
        let s = env.store(v2)
        let st = s.status(v2)
        #expect(st.present)
        #expect(st.outdated)
        #expect(s.usableFile(v2)?.standardizedFileURL == env.file(Self.sqlite).standardizedFileURL)
        env.server.served = Self.new
        try await s.download(v2)
        #expect(s.usableFile(v2)?.standardizedFileURL == env.file(Self.edition).standardizedFileURL)
        #expect(!FileManager.default.fileExists(atPath: env.file(Self.sqlite).path))
        #expect(!s.status(v2).outdated)
        #expect(try !String(contentsOf: env.file("integrity.json"), encoding: .utf8).contains("\"\(Self.sqlite)\""))
    }

    @Test func aNewEditionStoppedHalfWayLeavesTheOlderOneInUseAndCancellingKeepsIt() async throws {
        let env = try Env(); defer { env.finish() }
        let v1 = env.pack(Self.sqlite, Self.old)
        try await env.store(v1).download(v1)
        let v2 = env.pack(Self.edition, Self.new)
        let s = env.store(v2)
        try Data(Self.new.prefix(1000)).write(to: env.file(Self.edition))
        #expect(s.usableFile(v2)?.standardizedFileURL == env.file(Self.sqlite).standardizedFileURL)
        let st = s.status(v2)
        #expect(st.present && st.outdated)
        #expect(st.partialBytes == 1000)
        s.discardPartial(v2)
        #expect(!FileManager.default.fileExists(atPath: env.file(Self.edition).path))
        #expect(try env.bytes(Self.sqlite) == Self.old)
    }

    @Test func cancellingASameNameUpdateKeepsTheOldFile() async throws {
        let env = try Env(); defer { env.finish() }
        let v1 = env.pack(Self.sqlite, Self.old)
        try await env.store(v1).download(v1)
        let v2 = env.pack(Self.sqlite, Self.new)
        let s = env.store(v2)
        try Data(Self.new.prefix(1000)).write(to: env.file(Self.sqlite + ".update"))
        s.discardPartial(v2)
        #expect(!FileManager.default.fileExists(atPath: env.file(Self.sqlite + ".update").path))
        #expect(try env.bytes(Self.sqlite) == Self.old)
        #expect(s.status(v2).outdated)
    }

    @Test func aSameNameUpdateOfAnotherSizeKeepsTheOldFileInUseAndCancellingKeepsIt() async throws {
        let env = try Env(); defer { env.finish() }
        let small = Array(Self.old.prefix(100_000))
        let v1 = env.pack(Self.sqlite, small)
        env.server.served = small
        try await env.store(v1).download(v1)
        let v2 = env.pack(Self.sqlite, Self.new)
        let s = env.store(v2)
        #expect(s.usableFile(v2) == s.fileURL(of: v2))
        #expect(s.status(v2).outdated)
        try Data(Self.new.prefix(1000)).write(to: env.file(Self.sqlite + ".update"))
        s.discardPartial(v2)
        #expect(try env.bytes(Self.sqlite) == small)
    }

    @Test func aFileChangedSinceItWasVerifiedIsntTrustedAsAnOlderEdition() async throws {
        let env = try Env(); defer { env.finish() }
        let v1 = env.pack(Self.sqlite, Self.old)
        try await env.store(v1).download(v1)
        let f = env.file(Self.sqlite)
        let m = try #require(try FileManager.default.attributesOfItem(atPath: f.path)[.modificationDate] as? Date)
        try FileManager.default.setAttributes([.modificationDate: m.addingTimeInterval(-60)], ofItemAtPath: f.path)
        let v2 = env.pack(Self.edition, Self.new)
        #expect(!env.store(v2).status(v2).present)
        let same = env.pack(Self.sqlite, Self.new)
        #expect(!env.store(same).status(same).outdated)
    }

    @Test func theNewestEditionComesFirstANameWithoutOneIsTheOldest() throws {
        let env = try Env(); defer { env.finish() }
        let d = env.file("corpus")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        for n in ["wiki-arts-en-topic-r2.sqlite", "wiki-arts-en-topic-r2-2026.11.sqlite", "wiki-arts-en-topic-r2-2027.01.sqlite"] {
            try Data("x".utf8).write(to: d.appendingPathComponent(n))
        }
        let a = env.pack("corpus/wiki-arts-en-topic-r2-2027.02.sqlite", Self.new)
        #expect(PackEdition.others(a, file: env.file(a.filename)).map(\.lastPathComponent)
            == ["wiki-arts-en-topic-r2-2027.01.sqlite", "wiki-arts-en-topic-r2-2026.11.sqlite", "wiki-arts-en-topic-r2.sqlite"])
    }

    @Test func anEditionBelongsToItsOwnPackOnly() {
        #expect(PackEdition.sameEdition("wiki-arts-en-topic-r2", "wiki-arts-en-topic-r2.sqlite"))
        #expect(PackEdition.sameEdition("wiki-arts-en-topic-r2", "wiki-arts-en-topic-r2-2026.12.sqlite"))
        #expect(!PackEdition.sameEdition("wiki-arts-en-topic-r2", "wiki-arts-pt-topic-r2.sqlite"))
        #expect(!PackEdition.sameEdition("wiki-core-pt-6000c-r2", "wiki-core-pt-6000c-r2-extra.sqlite"))
        #expect(PackEdition.editionOf("wiki-arts-en-topic-r2.sqlite") == nil)
        #expect(PackEdition.editionOf("wiki-arts-en-topic-r2-2026.12.sqlite") == "2026.12")
    }

    @Test func everyCatalogPackCarriesItsEditionInTheFileAndUploadNames() throws {
        let catalog = try Catalog.bundled()
        for p in catalog.corpusCatalog where p.format == "sqlite-pack" {
            let name = String(p.filename.split(separator: "/").last ?? "")
            #expect(PackEdition.sameEdition(p.id, name) && PackEdition.editionOf(name) != nil, "\(p.filename)")
            #expect(p.sourceUrl.hasSuffix("/\(name)"), "\(p.sourceUrl)")
            if let f = p.fallbackUrl { #expect(f.hasSuffix("/\(name)"), "\(f)") }
        }
    }
}
