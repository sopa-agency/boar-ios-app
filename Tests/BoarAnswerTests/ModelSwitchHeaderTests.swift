import Testing

/// adam on the F3 (Dec 8): LFM3 1.7B BR picked in the header's sheet (checked there, and loaded: it answered), but the header
/// still said QWEN3-1.7B. Android's sheet switch never refreshed the chat's model label; now it does once the new model is in
/// use (android ModelSwitchHeaderTest, 807098bc). iOS had it since the sheet: `ModelsController.use` calls `onModelChanged` after
/// the switch and `AppModel` wires that to the chat's `refreshModel`, for the sheet and the Models screen alike.
@Suite struct ModelSwitchHeaderTests {
    @Test func useCallsBackOnceTheNewModelIsActive() throws {
        let controller = try AppSource.text("App/Features/Models/ModelsController.swift")
        let use = try AppSource.slice(controller, after: "func use(_ a: CatalogAsset) {", before: "\n    /// Apple's on-device model")
        let set = try #require(use.range(of: "services.settings.setActiveModelId(\"llm\", a.id)"))
        let done = try #require(use.range(of: "onModelChanged?()"))
        #expect(set.lowerBound < done.lowerBound, "setActiveModelId before onModelChanged")
    }

    @Test func theHeadersSheetUsesTheSameControllerAndTheChatRefreshesItsModelLabelAfterASwitch() throws {
        let sheet = try AppSource.text("App/Features/Chat/ConnectionSheet.swift")
        #expect(sheet.contains("models?.use(asset)"))
        let wiring = try AppSource.slice(try AppSource.text("App/Sources/Model/AppModel.swift"), after: "models.onModelChanged = {", before: "}\n")
        #expect(wiring.contains("chat?.refreshModel()"))
        #expect(try AppSource.text("App/Features/Chat/ChatView.swift").contains("ConnectionSheet(online: model.connectivity.online, busy: chat.isAnswering, models: model.models,"))
    }
}
