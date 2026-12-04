import CoreText
import Foundation
import PDFKit
import Testing

@testable import BoarAnswer

/// adam, 27 Nov: "can we add 3 fonts to be selected by user?" and, after a sample PDF (a light rule and 7.5 pt grey text at
/// the foot of each page, "Page N" on the right), "its possible to add footer and page on pdf settings?" (android
/// `PressFontFooterTest`).
struct PressFontFooterTests {
    static let thirty: (PressPDFTests.Files, PressDoc.Project) = {
        let f = try! PressPDFTests.files()
        return (f, PressPDFTests.projects(f).first { $0.0 == "thirty" }!.1)
    }()

    private func compile(_ project: PressDoc.Project, _ options: PressReceipt.Options, fileOf: @escaping (PressDoc.Picture) -> URL? = { _ in nil }) throws -> PDFDocument {
        let page = PressPage(project: project, date: "d", version: "v", options: options)
        return try #require(PDFDocument(data: PressPDF.compile(page, fileOf: fileOf)))
    }

    /// The PostScript names of the fonts the first page's text is set in.
    private func fonts(_ doc: PDFDocument) throws -> Set<String> {
        let text = try #require(doc.page(at: 0)?.attributedString)
        var names = Set<String>()
        text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { v, _, _ in
            if let v { names.insert(CTFontCopyPostScriptName(v as! CTFont) as String) }
        }
        return names
    }

    @Test func threeFontsSerifByDefaultReadBackFromTheirKeys() {
        #expect(PressFont.allCases.map(\.key) == ["serif", "sans", "mono"])
        #expect(PressFont.of("sans") == .sans)
        #expect(PressFont.of(nil) == .serif)
        #expect(PressFont.of("comic") == .serif)
        let o = PressReceipt.Options()
        #expect(o.font == .serif && o.pageNumbers && !o.pageFooter)
    }

    /// The settings are kept with the other Press settings (App `PressPrefs`): the options carry all three, and a font
    /// round-trips through its key.
    @Test func theSettingsAreKeptWithTheOtherPressSettings() {
        let o = PressReceipt.Options(date: false, sources: false, models: true, speed: true, font: .mono, pageNumbers: false, pageFooter: true)
        #expect(o.font == .mono && !o.pageNumbers && o.pageFooter && o != PressReceipt.Options())
        for f in PressFont.allCases { #expect(PressFont.of(f.key) == f) }
    }

    @Test func thePDFUsesThePickedFontEverySerifThingInIt() async throws {
        await FontWarmup.ready()
        let (f, project) = Self.thirty
        let serif = try fonts(try compile(project, PressReceipt.Options(font: .serif), fileOf: { URL(fileURLWithPath: $0.file) }))
        let sans = try fonts(try compile(project, PressReceipt.Options(font: .sans), fileOf: { URL(fileURLWithPath: $0.file) }))
        let mono = try fonts(try compile(project, PressReceipt.Options(font: .mono), fileOf: { URL(fileURLWithPath: $0.file) }))
        _ = f
        #expect(serif.contains { $0.hasPrefix("Georgia") }, "\(serif)")
        #expect(mono.contains { $0.hasPrefix("Menlo") }, "\(mono)")
        #expect(!sans.contains { $0.hasPrefix("Georgia") || $0.hasPrefix("Menlo") }, "\(sans)")
        #expect(!serif.contains { $0.hasPrefix("Menlo") } && !mono.contains { $0.hasPrefix("Georgia") })
    }

    /// Each page's foot: a light rule, the project's name and "Page N", as the sample.
    @Test func eachPagesFootALightRuleTheProjectsNameAndPageNAsTheSample() async throws {
        await FontWarmup.ready()
        let (_, project) = Self.thirty
        let on = try compile(project, PressReceipt.Options(pageFooter: true))
        let off = try compile(project, PressReceipt.Options())
        let none = try compile(project, PressReceipt.Options(pageNumbers: false))
        #expect(on.pageCount >= 5 && on.pageCount == off.pageCount)
        for p in 0..<on.pageCount {
            let a = on.page(at: p)?.string ?? "", b = off.page(at: p)?.string ?? "", c = none.page(at: p)?.string ?? ""
            #expect(a.contains("Page \(p + 1)") && b.contains("Page \(p + 1)"), "page \(p + 1)")
            #expect(!c.contains("Page \(p + 1)"), "page \(p + 1) without numbers")
            // The project's name at the foot's left, only with the footer on (page 1 has it as its title too).
            let named = { (s: String) in s.components(separatedBy: project.name).count - 1 }
            #expect(named(a) == named(b) + 1, "page \(p + 1)")
        }
        // 7.5 pt, small and light as the sample.
        #expect(PressPaper.pageFoot == 7.5)
    }

    /// A long name doesn't run into "Page N": it is cut at 70 % of the column.
    @Test func aLongProjectNameIsCutAtTheFoot() async throws {
        await FontWarmup.ready()
        let long = String(repeating: "A very long project name ", count: 12)
        let project = PressDoc.Project("p", long, 0, [.paragraph(id: "t", text: "Text.")])
        let doc = try compile(project, PressReceipt.Options(pageFooter: true))
        let text = doc.page(at: 0)?.string ?? ""
        // The foot's line is the name cut short, then "Page 1": about 100 characters of 7.5 pt fit 70 % of the column.
        let foot = try #require(text.split(separator: "\n").last.map(String.init), "\(text)")
        #expect(foot.hasSuffix("Page 1") && foot.hasPrefix("A very long project name") && foot.count < 140, "\(foot)")
    }

    /// The settings sheet's strings, English source and Portuguese translated (Android's PT).
    @Test func theSettingsSheetHasTheFontAndTheTwoSwitchesEnglishAndPortuguese() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "App/Resources/Localizable.xcstrings")
        let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: [String: Any]])
        let pt: [String: String] = [
            "Font": "Fonte", "Serif": "Serifa", "Sans": "Sem serifa", "Mono": "Mono", "Page numbers": "Números de página",
            "Footer on every page": "Rodapé em todas as páginas", "Page {{n}}": "Página {{n}}",
            "A thin line and the project's name at the foot of each PDF page.": "Uma linha fina e o nome do projeto no pé de cada página do PDF.",
        ]
        for (key, value) in pt {
            let unit = ((strings[key]?["localizations"] as? [String: Any])?["pt"] as? [String: Any])?["stringUnit"] as? [String: String]
            #expect(unit?["value"] == value && unit?["state"] == "translated", "\(key)")
        }
    }
}
