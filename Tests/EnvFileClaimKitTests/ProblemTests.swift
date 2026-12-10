import Testing
@testable import EnvFileClaimKit

/// Lines of the answer's own env file that the parser the turn names reads differently, or refuses.
struct ProblemTests {
    static func problems(_ file: String, _ syntax: EnvFileSyntax) -> [EnvFileProblem] {
        checker.read(file, syntax: syntax).problems.map(\.problem)
    }

    @Test func dockerRun() {
        #expect(Self.problems("export V=1\n", .dockerRun) == [.fileRejected])
        #expect(Self.problems("V=\"a b\"\nW=x # note\nX=${HOME}/bin\nY=plain\nZ\n", .dockerRun)
            == [.quotesKept, .commentKept, .referenceKept])
    }

    @Test func compose() {
        #expect(Self.problems("V=\"open\n", .compose) == [.fileRejected])
        #expect(Self.problems("P=a\\$b\nQ='a\\$b'\nR=${S}\nS=1\n", .compose) == [.backslashDollar, .laterReference])
        #expect(Self.problems("V=\"a b\"\n", .composeRaw) == [.quotesKept])
        #expect(Self.problems("P=\"a\\$b\"\n", .compose).isEmpty)
    }

    @Test func wording() {
        for problem in EnvFileProblem.allCases {
            let finding = EnvFileProblemFinding(problem: problem, syntax: .dockerRun, detail: "V", line: 2)
            #expect(!Wording.problem(finding).isEmpty)
            #expect(finding.isCaution == (problem != .fileRejected))
        }
    }

    /// An answer's own file is checked for the one parser the turn names; a file it quotes from the question, a
    /// file it presents as the wrong way, or a turn naming both parsers, is not.
    @Test func answerFiles() {
        let question = "I use `docker run --env-file app.env img`. What's wrong?"
        let own = "Write it like this:\n\n```env\nNAME=\"Ada\"\n```\n"
        #expect(checker.check(own, context: question).flagged.map(\.claim.kind).count == 1)
        let quoted = "```env\nNAME=\"Ada\"\n```"
        #expect(checker.check("Your file:\n\n" + quoted, context: question + "\n\n" + quoted).flagged.isEmpty)
        #expect(checker.check("Don't write it like this:\n\n" + quoted, context: question).flagged.isEmpty)
        let both = "Compose and `docker run` differ here:\n\n" + quoted
        #expect(checker.check(both, context: question).flagged.isEmpty)
        #expect(checker.check(quoted, context: question).flagged.count == 1)
    }
}
