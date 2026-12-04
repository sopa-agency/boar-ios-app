import Foundation
import Testing

@testable import BoarAnswer

/// BOAR-79, from Biel's iOS port (android `PressPortBugsTest`): an empty block beside a photo, and the short list after
/// opening a project.
struct PressPortBugsTests {
    typealias Block = PressDoc.Block

    private static let photo = PressDoc.Picture("ph", .photo, "/p.jpg", place: .left)

    @Test func anEmptyParagraphListOrNoteAfterASidePhotoGoesBelowItWhereItCanBeTapped() {
        let empties: [Block] = [.paragraph(id: "e", text: " "), .bullets(id: "e", text: ""), .bullets(id: "e", text: "-\n*\n•"),
                                .note(id: "e", text: "")]
        for empty in empties {
            let plan = PressLayout.plan([.picture(Self.photo), empty])
            #expect(plan == [.beside(Self.photo, text: nil, left: true), .single(empty)])
        }
    }

    @Test func aParagraphWithTextStillFlowsBesideThePhoto() {
        let text = Block.paragraph(id: "t", text: "Beside the photo.")
        #expect(PressLayout.plan([.picture(Self.photo), text]) == [.beside(Self.photo, text: text, left: true)])
    }

    @Test func aProjectSeenWithNoNewAnswersMovesUpTheShortList() {
        var lib = PressDoc.emptyLibrary("a", "A", 10)
        lib = lib.newProject("b", "B", 20).newProject("c", "C", 30)
        #expect(lib.shortList().map(\.id) == ["c", "b", "a"])
        // Open A, the oldest, then leave it for C: A was seen last, so it comes right after the open one.
        lib = lib.switchTo("a").markSeen(40, projectId: "a").switchTo("c")
        #expect(lib.shortList().map(\.id) == ["c", "a", "b"])
        // Seen earlier than it already was: nothing goes back.
        #expect(lib.markSeen(35, projectId: "a").projects.first { $0.id == "a" }?.seenAt == 40)
    }
}
