import Foundation
import Testing

@testable import BoarAnswer

/// android `PressSpacingTest` (t9 0735, adam 27 Nov): a Press PDF page read thin, about 29 lines. Paragraph breaks no longer
/// cost a whole empty line (a small gap instead), list items with blank lines between them close up, the body is 12 pt at
/// 1.15 spacing; the paper on screen follows the same measures.
struct PressSpacingTests {
    @Test func paragraphsSplitOnBlankLinesWithNoEmptyLineLeftInAny() {
        #expect(PressSpacing.paragraphs("One.\n\nTwo, line a\nline b.\n\n\n  \nThree.\n") == ["One.", "Two, line a\nline b.", "Three."])
        #expect(PressSpacing.paragraphs("  Alone.  ") == ["Alone."])
        #expect(PressSpacing.paragraphs("\n\n  \n") == [])
        for p in PressSpacing.paragraphs("a\n\nb\n\n\nc") { #expect(!p.contains("\n\n") && !PressDoc.isBlank(p), "\(p)") }
    }

    @Test func aListWithBlankLinesBetweenItsItemsStaysOneBlockNoGapBetweenItems() {
        let text = "Pack these:\n\n- Water\n\n- Map\n\n• Torch\n\n1. Boil\n\n2) Cool\n\nThen go."
        #expect(PressSpacing.paragraphs(text) == ["Pack these:", "- Water\n- Map\n• Torch\n1. Boil\n2) Cool", "Then go."])
    }

    /// The PDF's measures: 12 pt body, 1.15 spacing, a 6 pt gap between paragraphs, margins and page kept.
    @Test func thePDFsMeasures12PtBody115Spacing6PtGapMarginsAndPageKept() {
        #expect(PressPaper.body == 12 && PressPaper.pdfSpacing == 1.15 && PressPaper.paraGap == 6 && PressPaper.line == 1.333)
        #expect(PressPaper.w == 595 && PressPaper.h == 842 && PressPaper.m == 40)
        // The rest scaled with the body (about three quarters).
        #expect(PressPaper.title == 23 && PressPaper.date == 9 && PressPaper.heading == 15.5 && PressPaper.question == 11.5)
        #expect(PressPaper.refs == 9 && PressPaper.note == 11.5 && PressPaper.caption == 10 && PressPaper.receiptTitle == 9.5)
        #expect(PressPaper.footer == 7.5 && PressPaper.gap == 10 && PressPaper.card == 10 && PressPaper.cardTitle == 10.5)
    }

    /// The PDF lays text out paragraph by paragraph (a gap, not an empty line) and so does the paper's beside flow.
    @Test func thePDFAndThePaperBothLayTextOutParagraphByParagraph() async  throws {
        await FontWarmup.ready()
        let text = "One short line.\n\nTwo short line."
        let project = PressDoc.Project("p", "T", 0, [.paragraph(id: "t1", text: text)])
        let page = PressPage(project: project, date: "d", version: "v")
        // Two paragraphs with the gap between them are shorter than the same two with a whole empty line between them.
        func height(_ s: String) -> Double {
            PressPDF.Laid(s, PressPDF.serif(PressPaper.body), spacing: PressPaper.pdfSpacing).height(width: PressPaper.inner)
        }
        #expect(2 * height("One short line.") + PressPaper.paraGap < height("One short line.\n\nTwo short line."))
        // The paper's pieces for a beside flow carry the gap.
        let pieces = PressPDF.pieces(.paragraph(id: "t1", text: text), page)
        #expect(pieces.map(\.text) == ["One short line.", "Two short line."])
        #expect(pieces.map(\.gap) == [0, PressPaper.paraGap])
        let a = PressDoc.Answer("a", "Chat", "Q?", "First.\n\nSecond.")
        let answer = PressPDF.pieces(.answer(a), page)
        #expect(answer.filter { $0.style == .body }.map(\.gap) == [3, PressPaper.paraGap])
    }
}
