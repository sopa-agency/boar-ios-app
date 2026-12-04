import Foundation
import Testing

@testable import BoarAnswer

/// adam, 27 Nov: "a image resize small medium big when select image can enhance page content. its one size only"
/// (android `PressPictureSizeTest`).
struct PressPictureSizeTests {
    private let pic = PressDoc.Picture("p1", .drawing, "/x.png", width: 512, height: 512)
    private func lib(_ b: PressDoc.Block) -> PressDoc.Library { PressDoc.Library("p", [PressDoc.Project("p", "P", 1, [b])]) }

    @Test func threeSizesLargeAsBeforeByDefaultKeptInTheProject() throws {
        #expect(PressDoc.PicSize.allCases == [.small, .medium, .large])
        #expect(pic.size == .large)
        let small = lib(.picture(pic)).resize("p1", .small)
        let back = try PressDoc.parse(PressDoc.toJson(small)).current.blocks.first?.picture
        #expect(back?.size == .small)
        // A project saved before sizes reads as Large.
        #expect(PressDoc.PicSize.of(nil) == .large)
        #expect(PressDoc.PicSize.of("medium") == .medium)
        // The button's next tap: small, medium, large, then small again.
        #expect(PressDoc.PicSize.small.next == .medium && PressDoc.PicSize.medium.next == .large && PressDoc.PicSize.large.next == .small)
    }

    @Test func centeredAShareOfTheWidthBesideTheTextANarrowerSideLargeAsToday() {
        #expect(PressDoc.PicSize.large.center == 1 && PressDoc.PicSize.large.side == PressLayout.side)
        #expect(PressDoc.PicSize.small.center < PressDoc.PicSize.medium.center && PressDoc.PicSize.medium.center < 1)
        #expect(PressDoc.PicSize.small.side < PressDoc.PicSize.medium.side && PressDoc.PicSize.medium.side < PressLayout.side)
        #expect(PressLayout.sideWidth(500, .small) == 500 * PressDoc.PicSize.small.side)
        #expect(PressLayout.besideWidth(500, .medium) == 500 - PressLayout.sideWidth(500, .medium) - PressLayout.gutter)
        // Without a size, as before.
        #expect(PressLayout.sideWidth(500) == 500 * PressLayout.side)
    }

    /// The PDF, the paper on screen and the picture's tools use it: the text beside a smaller picture is wider, a centered
    /// one is narrower and shorter, and the size is in the file.
    @Test func thePDFAndThePaperUseTheSize() async  throws {
        await FontWarmup.ready()
        // The paper's flow beside a picture splits the text at the size's width: a wider column holds more before the cut.
        let text = (1...60).map { "word\($0)" }.joined(separator: " ")
        let pieces = [PressPDF.Piece(text, .body, 0)]
        let small = PressPDF.splitBeside(pieces, room: 100, size: .small).beside.first?.text.count ?? 0
        let large = PressPDF.splitBeside(pieces, room: 100, size: .large).beside.first?.text.count ?? 0
        #expect(small > large && large > 0, "\(small) vs \(large)")
        // A centered picture is as wide as its share of the column, in its own shape.
        let (w, h) = PictureFit.within(512, 512, PressPaper.inner * PressDoc.PicSize.medium.center, PressPaper.pictureMaxH * PressDoc.PicSize.medium.center)
        #expect(w == PressPaper.inner * 0.65 || h == PressPaper.pictureMaxH * 0.65)
        // The self-test's "sizes" project compiles, and its sizes are in the saved project.
        let f = try PressPDFTests.files()
        defer { try? FileManager.default.removeItem(at: f.dir) }
        let project = try #require(PressPDFTests.projects(f).first { $0.0 == "sizes" }?.1)
        let data = PressPDF.compile(PressPage(project: project, date: "d", version: "v"), fileOf: { URL(fileURLWithPath: $0.file) })
        #expect(!data.isEmpty)
        let back = try PressDoc.parse(PressDoc.toJson(PressDoc.Library(project.id, [project])))
        #expect(back.current.blocks.compactMap(\.picture).map(\.size) == [.small, .medium, .large, .small, .medium])
    }
}
