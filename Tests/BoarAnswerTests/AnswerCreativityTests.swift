import BoarCore
import Foundation
import Testing

@testable import BoarAnswer
@testable import BoarCore

/// adam, Dec 8: "temperature as a creative on chat settings", a few levels, the default low so the model invents less; the user
/// can turn it up for more creative answers. Precise 0.2, Balanced 0.3 (the default, measured Dec 2: no looping answers, fewer
/// unsupported numbers than 0.7), Creative 0.7 (BOAR's answers before). Port of AnswerCreativityTest.kt and
/// AnswerTemperatureTest.kt (b8b0a340, 2b825214). The level in use is process-wide, so the tests that change it use their own
/// `AnswerTemperature.Store` and the app's one stays at the default for the golden suites running beside them.
@Suite struct AnswerCreativityTests {
    @Test func answersSampleAt0_3ByDefault() {
        #expect(Sampling.answerTemperature == 0.3)
        #expect(Sampling().temperature == Sampling.answerTemperature)
        #expect(AnswerTemperature.current == 0.3)
    }

    @Test func threeLevelsBalanced0_3ByDefault() {
        #expect(AnswerTemperature.Level.allCases.map(\.id) == ["precise", "balanced", "creative"])
        #expect(AnswerTemperature.Level.allCases.map(\.temperature) == [0.2, 0.3, 0.7])
        #expect(AnswerTemperature.default == .balanced)
        #expect(AnswerTemperature.Level.of("creative") == .creative)
        #expect(AnswerTemperature.Level.of("bogus") == AnswerTemperature.default)
        #expect(AnswerTemperature.Level.of(nil) == AnswerTemperature.default)
    }

    @Test func theLevelInUseSetsTheAnswersTemperature() {
        let store = AnswerTemperature.Store()
        #expect(store.current == 0.3)
        store.use("creative")
        #expect(store.current == 0.7)
        store.use("precise")
        #expect(store.current == 0.2)
        store.use(nil)
        #expect(store.current == 0.3)
    }

    @Test func theSettingIsStoredBalancedIsStoredAsNothingAndResetClearsIt() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("boar-creativity-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let f = dir.appendingPathComponent("settings.json")
        let s = AppSettings(store: JSONFileKeyValueStore(url: f))
        #expect(s.answerCreativity == nil)
        s.answerCreativity = "creative"
        #expect(AppSettings(store: JSONFileKeyValueStore(url: f)).answerCreativity == "creative")
        s.answerCreativity = "balanced"
        #expect(AppSettings(store: JSONFileKeyValueStore(url: f)).answerCreativity == nil)
        #expect(AppSettings.preferenceKeys.contains("answerCreativity"))
        s.answerCreativity = "precise"
        s.resetPreferences()
        #expect(AppSettings(store: JSONFileKeyValueStore(url: f)).answerCreativity == nil)
    }

    @Test func theAnswerPathsReadTheLevelInUseNoneAFixedTemperature() throws {
        for name in ["AnswerPipeline.swift", "StagedAnswer.swift", "PlanExecutor.swift"] {
            let s = try AppSource.text("Sources/BoarAnswer/\(name)")
            #expect(s.contains("AnswerTemperature.current"), Comment(rawValue: name))
            #expect(!s.contains("temperature: 0.7"), Comment(rawValue: name))
        }
    }

    @Test func theChatAppliesTheLevelBeforeEachAnswerTheEvaluationRunsAtTheDefault() throws {
        #expect(try AppSource.text("App/Sources/Model/ChatController.swift").contains("AnswerTemperature.use(settings.answerCreativity)"))
        #expect(try AppSource.text("App/Features/Evaluation/EvalRunner.swift").contains("AnswerTemperature.use(nil)"))
        let chats = try AppSource.text("App/Features/Settings/SettingsMemorySection.swift")
        #expect(chats.contains(#"SettingsLabel("Creativity""#))
        #expect(chats.contains("$0.answerCreativity = $1.id"))
        for k in ["Creativity", "Precise", "Balanced", "Creative", "Higher gives more varied answers, and more made-up details."] {
            #expect(try AppSource.portuguese(k) != nil, Comment(rawValue: k))
        }
        #expect(try AppSource.portuguese("Creativity") == "Criatividade")
    }
}
