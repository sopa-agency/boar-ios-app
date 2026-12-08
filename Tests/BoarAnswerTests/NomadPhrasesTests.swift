import Testing

@testable import BoarAnswer

/// BOAR-84 (iPhone test, 26 Nov): "pra qual lado fica o norte?" went to the model, not Nomad's compass (android NomadPhrasesTest,
/// 6ee5a129 and 65412034).
@Suite struct NomadPhrasesTests {
    @Test func spokenPortugueseReachesTheCompass() {
        for q in ["pra qual lado fica o norte?", "Pra que lado fica o sul?", "para qual lado fica o leste", "qual lado fica o oeste?",
                  "de que lado fica o norte?", "pra onde fica o norte?", "pra onde estou virado?", "pra que lado estou olhando",
                  "para qual lado estou apontando?", "qual é o lado do norte?", "pra onde estou virada?"] {
            #expect(PluginAnswers.isDirectionQuestion(q), "\(q)")
        }
    }

    @Test func theCardinalComesFromTheHeadingQuestionNotAnEarlierWord() {
        let q = "Estou indo para o norte, pra qual lado fica o sul?"
        #expect(PluginAnswers.isDirectionQuestion(q))
        #expect(PluginAnswers.directionAnswer("pra qual lado fica o sul?", heading: 30, tiltDeg: 0) == PluginAnswers.directionAnswer(q, heading: 30, tiltDeg: 0))
    }

    @Test func placesAndGeographyStillGoToTheModel() {
        for q in ["pra qual lado fica o norte do Brasil?", "de que lado fica o Norte Shopping?", "qual lado fica o sul de Minas?"] {
            #expect(!PluginAnswers.isDirectionQuestion(q), "\(q)")
        }
    }
}
