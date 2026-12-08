import BoarCore
import Foundation
import Testing

@testable import BoarAnswer

/// Live tok/s has its own switch, off by default (android LiveSpeedSettingTest, rc3 0978191f).
struct LiveSpeedSettingTests {
    @Test func offByDefaultAKeptOnHoldsAndResetBringsItBack() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("boar-speed-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let f = dir.appendingPathComponent("settings.json")
        let s = AppSettings(store: JSONFileKeyValueStore(url: f))
        #expect(!s.showLiveSpeed)
        s.showLiveSpeed = true
        #expect(AppSettings(store: JSONFileKeyValueStore(url: f)).showLiveSpeed)
        #expect(AppSettings.preferenceKeys.contains("showLiveSpeed"))
        s.resetPreferences()
        #expect(!AppSettings(store: JSONFileKeyValueStore(url: f)).showLiveSpeed)
    }

    /// adam, Dec 3: haptics and the live speed move from Display & theme to Chats, same keys (android dcc6aca5).
    @Test func theSwitchLivesInChatsAndThePillShowsOnlyWhileGenerating() throws {
        let display = try AppSource.text("App/Features/Settings/SettingsDisplaySection.swift")
        let chats = try AppSource.text("App/Features/Settings/SettingsMemorySection.swift")
        let speed = #"Toggle(isOn: bridge.binding({ $0.showLiveSpeed }, { $0.showLiveSpeed = $1 }))"#
        let haptics = #"Toggle(isOn: bridge.binding({ $0.hapticsEnabled }, { $0.hapticsEnabled = $1 }))"#
        for row in [speed, haptics] {
            #expect(chats.contains(row), Comment(rawValue: row))
            #expect(!display.contains(row), Comment(rawValue: row))
            #expect(chats.components(separatedBy: row).count == 2, Comment(rawValue: row))
        }
        #expect(!display.contains("showLiveSpeed") && !display.contains("hapticsEnabled"))
        #expect(try AppSource.portuguese("Show speed while answering") != nil)
        let view = try AppSource.text("App/Features/Chat/ChatView.swift")
        #expect(view.contains("chat.liveSpeed && chat.activity == .generating"))
        let ctl = try AppSource.text("App/Sources/Model/ChatController.swift")
        #expect(ctl.contains("liveSpeed = !Edition.isSimple && services.settings.showLiveSpeed"))
        for lang in ["en", "pt"] {
            let guide = try AppSource.text("App/Resources/Data/boar-guide-\(lang).md")
            let look = try AppSource.slice(guide, after: lang == "en" ? "## Look and text size" : "## Aparência e tamanho do texto", before: "\n## ")
            #expect(!look.contains("Show speed") && !look.contains("Mostrar a velocidade") && !look.contains("Haptics") && !look.contains("Feedback tátil"), Comment(rawValue: lang))
        }
    }
}
