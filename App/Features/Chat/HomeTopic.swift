import SwiftUI

/// A topic row on the home screen: an outline symbol, a short name, and the validated questions it groups.
struct HomeTopic: Identifiable {
    let name: LocalizedStringKey
    let symbol: String
    let color: Color
    let questions: [String]
    let id: String

    /// The validated suggestion keys grouped into topics, in a fixed order; a topic with no question for the installed
    /// model and library is left out.
    static func topics(for keys: [String]) -> [HomeTopic] {
        let questions = keys.compactMap { key in SuggestionText.questions[key].map { (key, $0.question) } }
        func pick(_ wanted: [String]) -> [String] { questions.filter { wanted.contains($0.0) }.map(\.1) }
        let all = [
            HomeTopic(name: "Health and the body", symbol: "heart", color: .red, questions: pick(["q2"]), id: "health"),
            HomeTopic(name: "Nature and climate", symbol: "leaf", color: .green, questions: pick(["q7", "q8"]), id: "nature"),
            HomeTopic(name: "Science and numbers", symbol: "atom", color: .indigo, questions: pick(["q1", "q9", "q3"]), id: "science"),
            HomeTopic(name: "First aid", symbol: "cross.case", color: .orange, questions: pick(["q4"]), id: "firstaid"),
        ]
        return all.filter { !$0.questions.isEmpty }
    }
}
