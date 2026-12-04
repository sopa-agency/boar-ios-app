import Testing

@testable import BoarAnswer

/// A bench request's "searchArm" (D or S1-1000) overrides the sources the app would read; the rows say which ran
/// (android SearchArmRequestTest).
struct SearchArmRequestTests {
    @Test func aRequestNamesDOrS1AnythingElseFailsAndNoneLeavesTheRunAsBefore() throws {
        #expect(try DeviceEval.parseRequest(#"{"requestId":"a1","models":["ling"],"searchArm":"S1-1000"}"#).searchArm == "S1-1000")
        #expect(try DeviceEval.parseRequest(#"{"requestId":"a2","models":["ling"],"searchArm":"D"}"#).searchArm == "D")
        #expect(try DeviceEval.parseRequest(#"{"requestId":"a3","models":["ling"]}"#).searchArm == nil)
        do {
            _ = try DeviceEval.parseRequest(#"{"requestId":"a4","searchArm":"S2"}"#)
            Issue.record("S2 is not an arm")
        } catch {
            #expect("\(error)".contains("\"searchArm\" must be one of D, S1-1000") || (error as? EvalRequestError)?.message.contains("\"searchArm\" must be one of D, S1-1000") == true)
        }
    }

    @Test func theRunnerPassesItOnAndEveryAnswersRowSaysWhichSourcesItRead() throws {
        let controller = try AppSource.text("App/Features/Evaluation/EvaluationController.swift")
        #expect(controller.contains("searchArm: request.searchArm)"))
        let runner = try AppSource.text("App/Features/Evaluation/EvalRunner.swift")
        // The app's choice unless the request overrides it: the switch on a 12 GB phone, Deep Research there.
        #expect(runner.contains("searchArm ?? SearchArm.forChat(readMoreSources: services.settings.readMoreSources, totalRamBytes: services.totalRamBytes, contextTokens: params.nCtx)"))
        #expect(runner.contains("searchArm ?? SearchArm.forDeepResearch(totalRamBytes: services.totalRamBytes, contextTokens: params.nCtx)"))
        for row in ["private func deepRow(", "private func answerRow("] {
            let body = try #require(runner.components(separatedBy: row).dropFirst().first).components(separatedBy: "\n    private func ").first ?? ""
            #expect(body.contains(#"("searchArm", .string(arm))"#), "\(row)")
        }
    }
}
