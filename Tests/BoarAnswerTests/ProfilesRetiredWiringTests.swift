import Foundation
import Testing

/// Android ProfilesRetiredTest's source checks: no profile gates a value, and the app retires the profiles before anything
/// reads a setting (the debug log, the CPU build: android 44bb63d0).
@Suite struct ProfilesRetiredWiringTests {
    @Test func noValueIsGatedByAProfile() throws {
        #expect(!(try AppSource.text("Sources/BoarCore/AppSettings.swift")).contains("proActive"))
    }

    @Test func theAppRunsItBeforeAnythingReadsASetting() throws {
        let services = try AppSource.text("App/Sources/Services/BoarServices.swift")
        let initBody = try AppSource.slice(services, after: "init(filesDir: URL", before: "baseCatalog = ")
        let made = try #require(initBody.range(of: "let settings = AppSettings("))
        let retire = try #require(initBody.range(of: "settings.retireProfiles()"))
        let log = try #require(initBody.range(of: "DebugLog.start(settings:"))
        #expect(made.upperBound <= retire.lowerBound && retire.upperBound <= log.lowerBound)
    }
}
