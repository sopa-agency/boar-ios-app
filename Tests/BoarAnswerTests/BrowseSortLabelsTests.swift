import Testing

/// Android BrowseSortLabelsTest (075ed14a; adam, 27 Nov): Discover GGUF models' sort says "Downloads", not "Most
/// downloaded": short words, one line. iOS shows them in a menu picker; the words are Android's.
@Suite struct BrowseSortLabelsTests {
    @Test func theSortLabelsAreOneShortWordOrTwoInEnglishAndPortuguese() throws {
        let browse = try AppSource.slice(try AppSource.text("App/Features/Models/BrowseScreen.swift"),
                                         after: "Picker(\"Sort\"", before: "}")
        let keys = ["Trending", "Downloads", "Likes", "Newest"]
        for k in keys { #expect(browse.contains("Text(\"\(k)\")"), "\(k)") }
        #expect(!browse.contains("Most "))
        #expect(try AppSource.portuguese("Downloads") == "Downloads")
        #expect(try AppSource.portuguese("Likes") == "Curtidas")
        #expect(try AppSource.portuguese("Newest") == "Recentes")
        for k in keys {
            #expect(k.count <= 9)
            #expect(try (AppSource.portuguese(k) ?? "").count <= 9, "pt \(k)")
        }
    }
}
