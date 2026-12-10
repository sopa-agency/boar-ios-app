import Testing

/// adam, Dec 3 (F3, 8 GB): LFM2.5 8B took 2 min 20 s for two sentences: "hide those models high memory so user even dont try".
/// The Models list folds an answer model over half the RAM at the end, closed, as "Too big for this iPhone (N)"; one on the phone,
/// active, downloading or pinned stays, and setup leaves them out unless already on the phone (android 64cc0fdc, 5d64c4d1; the rule
/// itself is `SetupModel.tooBigForPhone`, tested in SetupModelTests). Read from the source.
@Suite struct ModelsTooBigFoldTests {
    private let screen = (try? AppSource.text("App/Features/Models/ModelsScreen.swift")) ?? ""

    @Test func theListFoldsWhatIsTooBigExceptWhatIsOnThePhoneActiveDownloadingOrPinned() throws {
        let folds = try AppSource.slice(screen, after: "private func folds(_ a: CatalogAsset) -> Bool {", before: "\n    }")
        #expect(folds.contains("SetupModel.tooBigForPhone(a, totalRamBytes: controller.totalRamBytes)"))
        #expect(folds.contains("a.id != controller.activeLlm"))
        #expect(folds.contains("!controller.isPresent(a)"))
        #expect(folds.contains("controller.rows[a.id]?.downloading != true"))
        #expect(folds.contains("!pinned.contains(a.id)"))
        #expect(!screen.contains("fit($0) == .red"))
    }

    @Test func aDownloadThatStartsIsPinnedSoAFailedOneKeepsItsErrorAndRetryInView() {
        #expect(screen.contains(".onChange(of: downloading, initial: true) { pinned.formUnion(downloading) }"))
    }

    @Test func theFoldIsAClosedGroupAtTheEndWithAnOwnRiskNote() throws {
        #expect(screen.contains("@State private var showBigger = false"))
        let group = try AppSource.slice(screen, after: "private func tooBigSection(", before: "\n    #if os(macOS)")
        #expect(group.contains("DisclosureGroup(isExpanded: $showBigger)"))
        #expect(group.contains(#"Text("Too big for this \(Platform.deviceNoun) (\(folded.count))")"#))
        #expect(group.contains("At your own risk: each needs more than half of this"))
        #expect(!screen.contains("fit($0)") || !screen.contains("private func fit("), "the RAM verdict no longer decides the fold")
    }

    @Test func setupOffersOnlyWhatFitsUnlessAlreadyOnThePhone() throws {
        let flow = try AppSource.text("App/Sources/Model/SetupFlow.swift")
        #expect(flow.contains("BoarModels.SetupModel.forSetup(services.catalog.setupModels.filter { !added.contains($0.id) }, totalRamBytes: totalRamBytes, present: onPhone)"))
    }

    @Test func thePortugueseStringsAreThere() throws {
        #expect(try AppSource.portuguese("Too big for this %@ (%lld)") == "Grandes demais para este %@ (%lld)")
        #expect(try AppSource.portuguese("At your own risk: each needs more than half of this %@'s memory, so answers are very slow and %@ may close BOAR.") != nil)
    }
}
