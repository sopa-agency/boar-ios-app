import SwiftUI

/// The Settings-style icon of a suggested question: one SF Symbol and one system color per topic.
struct SuggestionTopicStyle {
    let symbol: String
    let color: Color

    init(topic: String) {
        switch topic {
        case "Health": (symbol, color) = ("stethoscope", .red)
        case "First aid": (symbol, color) = ("bandage.fill", .orange)
        case "Science": (symbol, color) = ("atom", .purple)
        case "Quick math": (symbol, color) = ("plus.forwardslash.minus", .indigo)
        case "Climate": (symbol, color) = ("leaf.fill", .green)
        case "Weather": (symbol, color) = ("cloud.rain.fill", .blue)
        case "Earth science": (symbol, color) = ("mountain.2.fill", .brown)
        default: (symbol, color) = ("text.magnifyingglass", .gray)
        }
    }
}
