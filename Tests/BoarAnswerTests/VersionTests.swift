import Foundation
import Testing

/// The iOS app carries Android's release number (2.2.0, versionCode 10 on Android; the ".boar cutover" is an app id on Android
/// and nothing to port). The marketing version is the same in the project, the three Info.plists and AGENTS.md.
struct VersionTests {
    @Test func everyTargetSaysTwoTwoZero() throws {
        let project = try AppSource.text("project.yml")
        #expect(!project.contains("CFBundleShortVersionString: \"0.1.0\""))
        #expect(project.components(separatedBy: "CFBundleShortVersionString: \"2.2.0\"").count == 3)
        for plist in ["App/Info.plist", "App/Config/Info-Simple.plist", "App/Mac/Info.plist"] {
            let s = try AppSource.text(plist)
            #expect(s.contains("<key>CFBundleShortVersionString</key>\n\t<string>2.2.0</string>"), "\(plist)")
        }
        #expect(try AppSource.text("AGENTS.md").contains("2.2.0"))
    }
}
