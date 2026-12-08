import Testing

/// adam, Nov 28: "after hitting send the auto scroll to end on chat page do not work very well, maybe due the instant cards".
/// The chat followed only when the message count or the text length changed. What grows after the text (a plugin's card, the
/// receipt row, the Keep going step, a picture) or a change of the screen's height (the keyboard) left the end below the screen.
/// Now it follows whenever there is room below the end while following; a drag that ends short of the bottom stops following,
/// reaching the bottom resumes it, and a new message always does (android ChatFollowEndTest, 89ef788f and b94921ac, Dec 3: room
/// that appears during a scroll is caught when the scroll ends). Android's mechanism is a LazyListState flow; SwiftUI's is
/// `onScrollGeometryChange` and `onScrollPhaseChange`, read from the source.
@Suite struct ChatFollowEndTests {
    private let chat = (try? AppSource.text("App/Features/Chat/ChatConversation.swift")) ?? ""

    @Test func theChatFollowsAnyGrowthBelowTheEndNotOnlyTheText() throws {
        // Room below the end, read from the scroll geometry: content growing, or the screen's height changing.
        let geometry = try AppSource.slice(chat, after: ".onScrollGeometryChange(for: Bool.self)", before: ".onScrollPhaseChange")
        #expect(geometry.contains("geometry.visibleRect.maxY < geometry.contentSize.height"))
        #expect(geometry.contains("roomBelow = behind"))
        #expect(geometry.contains("catchUp()"))
        let catchUp = try AppSource.slice(chat, after: "private func catchUp() {", before: "\n    }")
        #expect(catchUp.contains("following && roomBelow && !userScrolling && !chat.messages.isEmpty"))
        #expect(catchUp.contains("position.scrollTo(edge: .bottom)"))
    }

    @Test func roomThatAppearsDuringAScrollIsCaughtWhenTheScrollEnds() throws {
        let phase = try AppSource.slice(chat, after: ".onScrollPhaseChange { old, new in", before: ".onChange(of: chat.messages.count)")
        #expect(phase.contains("userScrolling = new == .interacting || new == .decelerating"))
        #expect(phase.contains("catchUp()"))
    }

    @Test func aDragThatEndsShortOfTheBottomStopsFollowingAndANewMessageResumesIt() throws {
        let phase = try AppSource.slice(chat, after: ".onScrollPhaseChange { old, new in", before: ".onChange(of: chat.messages.count)")
        #expect(phase.contains("old == .interacting || old == .decelerating"))
        #expect(phase.contains("following = !roomBelow"))
        let count = try AppSource.slice(chat, after: ".onChange(of: chat.messages.count) {", before: "}\n")
        #expect(count.contains("following = true"))
    }
}
