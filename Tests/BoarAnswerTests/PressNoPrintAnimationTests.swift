import Foundation
import Testing

/// Android's PressNoPrintAnimationTest reads the screen's source; iOS has no animation to remove, so the same facts are
/// checked on its files: Save goes straight to the share sheet and each export writes its own folder.
struct PressNoPrintAnimationTests {
    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private static func read(_ path: String) throws -> String {
        try String(contentsOf: root.appending(path: path), encoding: .utf8)
    }

    @Test func thereIsNoPrintingAnimationOrItsString() throws {
        let screen = try Self.read("App/Features/Labs/Plugins/PressScreen.swift")
        #expect(!screen.contains("PrintingAnimation") && !screen.contains("PRINT_MS"))
        let catalog = try Self.read("App/Resources/Localizable.xcstrings")
        #expect(!catalog.contains("\"Printing…\""))
    }

    @Test func eachExportWritesItsOwnFolderSoTwoCantOverwriteEachOther() throws {
        let file = try Self.read("App/Features/Shared/ExportedFile.swift")
        #expect(file.contains("exports/\\(UUID().uuidString)"))
        #expect(!file.contains("draft.pdf"))
    }
}
