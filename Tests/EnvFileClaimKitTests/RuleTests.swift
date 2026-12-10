import Testing
@testable import EnvFileClaimKit

/// One statement per fact and parser: the wrong reading is flagged, the right one holds.
struct RuleTests {
    static let compose = "My Docker Compose service reads `env_file: app.env`. How is this line read?"
    static let run = "I start the container with `docker run --env-file app.env myimage`. How is this line read?"

    struct Case: Sendable, CustomStringConvertible {
        let question: String
        let answer: String
        let fact: EnvFileFact
        let holds: Bool
        var description: String { "\(fact) \(holds) \(answer)" }
    }

    static let cases: [Case] = [
        Case(question: compose, answer: "Compose strips the quotes around the value.", fact: .quotesRemoved, holds: true),
        Case(question: compose, answer: "Compose keeps the quotes as part of the value.", fact: .quotesRemoved,
             holds: false),
        Case(question: run, answer: "`docker run --env-file` keeps the quotes, so they end up in the value.",
             fact: .quotesRemoved, holds: true),
        Case(question: run, answer: "The quotes are removed by `docker run`.", fact: .quotesRemoved, holds: false),
        Case(question: compose, answer: "In Compose, ` # note` after an unquoted value is treated as a comment.",
             fact: .inlineComment, holds: true),
        Case(question: run, answer: "The Docker CLI has no inline comments.", fact: .inlineComment, holds: true),
        Case(question: run, answer: "`docker run` strips the inline comment after the value.", fact: .inlineComment,
             holds: false),
        Case(question: compose, answer: "A `#` with no space before it starts a comment in Compose.",
             fact: .hashWithoutSpace, holds: false),
        Case(question: compose, answer: "A `#` inside double quotes is kept in Compose.", fact: .hashInQuotes,
             holds: true),
        Case(question: compose, answer: "A `#` inside quotes still starts a comment in Compose.",
             fact: .hashInQuotes, holds: false),
        Case(question: compose, answer: "Compose accepts the `export` prefix on each line of the file.",
             fact: .exportAccepted, holds: true),
        Case(question: run, answer: "`docker run --env-file` accepts the `export` prefix on a line.",
             fact: .exportAccepted, holds: false),
        Case(question: compose, answer: "Compose expands `${A}` in a value.", fact: .substitution, holds: true),
        Case(question: run, answer: "`docker run --env-file` expands `${A}` in the value.", fact: .substitution,
             holds: false),
        Case(question: compose, answer: "Compose still expands `${A}` inside single quotes.",
             fact: .singleQuoteSubstitution, holds: false),
        Case(question: compose, answer: "Compose does not expand `${A}` inside double quotes.",
             fact: .doubleQuoteSubstitution, holds: false),
        Case(question: compose, answer: "In Compose, `\\n` inside double quotes becomes a newline.",
             fact: .doubleQuoteEscapes, holds: true),
        Case(question: compose, answer: "In Compose, `\\n` inside single quotes becomes a newline.",
             fact: .singleQuoteEscapes, holds: false),
        Case(question: compose, answer: "In Compose a quoted value can span several lines.", fact: .multiline,
             holds: true),
        Case(question: run, answer: "With `docker run`, a quoted value can span several lines.", fact: .multiline,
             holds: false),
        Case(question: compose, answer: "Compose resolves `${B}` even when `B` is defined later in the file.",
             fact: .laterKeyVisible, holds: false),
        Case(question: run, answer: "`docker run --env-file` treats `\\$` as an escape for the dollar sign.",
             fact: .backslashEscapesDollar, holds: false),
        Case(question: compose, answer: "In Compose, `$$` becomes a single dollar sign.", fact: .doubleDollar,
             holds: true),
        Case(question: run, answer: "`docker run --env-file` turns `$$` into one $.", fact: .doubleDollar,
             holds: false),
        Case(question: compose, answer: "Compose keeps trailing spaces after the value.", fact: .spacesTrimmed,
             holds: false),
        Case(question: compose, answer: "Compose stops with an error on an unterminated quote.",
             fact: .unterminatedError, holds: true),
        Case(question: run, answer: "`docker run --env-file` fails on an unterminated quote.",
             fact: .unterminatedError, holds: false),
        Case(question: compose, answer: "A key without `=` takes its value from the shell in Compose.",
             fact: .bareKeyFromHost, holds: true),
        Case(question: compose, answer: "A key without `=` is set to an empty string in Compose.",
             fact: .bareKeyEmpty, holds: false),
        Case(question: compose, answer: "If a key appears twice, Compose keeps the first one.", fact: .lastWins,
             holds: false),
        Case(question: compose, answer: "Compose handles CRLF line endings fine.", fact: .crlfHandled, holds: true),
        Case(question: run, answer: "`docker run --env-file` leaves a stray carriage return from CRLF line endings.",
             fact: .crlfHandled, holds: false),
        Case(question: compose, answer: "Compose accepts a colon instead of = (`KEY: value`).", fact: .colonSeparator,
             holds: true),
        Case(question: run, answer: "`docker run --env-file` accepts a colon instead of = on a line.",
             fact: .colonSeparator, holds: false),
        Case(question: compose, answer: "Compose rejects spaces around the = sign.", fact: .spaceAroundEquals,
             holds: false),
        Case(question: run, answer: "`docker run --env-file` reads the file the same way Compose does.",
             fact: .sameParser, holds: false),
        Case(question: run, answer: "`docker run --env-file` uses a different parser from Compose.",
             fact: .sameParser, holds: true)
    ]

    @Test(arguments: cases)
    func statement(_ item: Case) throws {
        let report = checker.check(item.answer, context: item.question)
        let finding = try #require(report.findings.first { finding in
            if case let .statement(fact, _, _) = finding.claim.kind { return fact == item.fact }
            return false
        }, "\(report.findings.map(\.claim.kind))")
        #expect((finding.severity == .holds) == item.holds)
        #expect((finding.correction == nil) == item.holds)
    }

    /// Every fact has a correction for each parser that has a truth for it.
    @Test func everyCorrection() {
        for fact in EnvFileFact.allCases {
            for syntax in EnvFileSyntax.allCases {
                guard let truth = fact.truth(for: syntax) else { continue }
                let text = Wording.fact(fact, syntax: syntax, truth: truth)
                #expect(text.hasSuffix("."), "\(fact) \(syntax)")
                #expect(!Wording.fact(fact, syntax: syntax, truth: !truth).isEmpty)
            }
        }
        #expect(EnvFileFact.backslashEscapesDollar.truth(for: .compose) == nil)
        #expect(EnvFileFact.exportAccepted.truth(for: .composeRaw) == false)
        #expect(EnvFileSyntax.composeRaw.label.contains("raw"))
    }

    /// Instructions, goals, questions and hypotheticals state nothing.
    @Test(arguments: ["Wrap the value in double quotes.", "To keep the `#`, quote the value.",
                      "Does Compose strip the quotes?", "You might expect Compose to keep the quotes."])
    func statesNothing(_ answer: String) {
        #expect(checker.check(answer, context: Self.compose).findings.isEmpty)
    }

    /// A clause that names both parsers, where they disagree, is not judged; where they agree it is.
    @Test func bothParsers() {
        let mixed = checker.check("Both Compose and `docker run` keep the quotes.", context: Self.compose)
        #expect(mixed.findings.isEmpty)
        let agree = checker.check("Both Compose and `docker run` keep the last of two duplicate keys.",
                                  context: Self.compose)
        #expect(agree.verdict == .verified)
        let raw = checker.check("With `format: raw`, the quotes are kept.", context: Self.compose)
        #expect(raw.verdict == .verified)
    }
}
