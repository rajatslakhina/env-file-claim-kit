import Testing
@testable import EnvFileClaimKit

/// Sentence handling: lead-ins, list items, quoted prose, clauses of code only, and `${NAME}` order.
struct TextTests {
    static let compose = "My Docker Compose `.env` file has these lines."

    static func verdict(_ answer: String) -> EnvFileReport.Verdict {
        checker.check(answer, context: compose).verdict
    }

    @Test func sentences() {
        #expect(Self.verdict("Note that Compose keeps the quotes.") == .wrong)
        #expect(Self.verdict("1. Compose keeps the quotes.") == .wrong)
        #expect(Self.verdict("Some say \"Compose keeps the quotes\" in tutorials.") == .noClaims)
        #expect(Self.verdict("Some say \u{201C}Compose keeps the quotes\u{201D} in tutorials.") == .noClaims)
        #expect(Self.verdict("`V=\"a\"`: Compose keeps the quotes.") == .wrong)
        #expect(Self.verdict("Compose keeps the quotes: `V=\"a\"`") == .wrong)
        #expect(Self.verdict("Compose\u{2019}s parser keeps the quotes.") == .wrong)
        #expect(Self.verdict("In Compose, `'${A}'` stays literal.") == .verified)
        #expect(Self.verdict("`PW=abc#def` keeps everything in Compose.") == .verified)
        #expect(Self.verdict("In Compose, `V=a\\$b` also yields `a$b`.") == .wrong)
    }

    @Test func order() {
        #expect(Self.verdict("Compose gives `${B}` an empty value when `B` is defined later in the file.") == .verified)
        #expect(Self.verdict("Compose reads `${B}` from a later line.") == .noClaims)
        #expect(Self.verdict("In Compose, `${A}` must name a key defined earlier.") == .verified)
        #expect(Self.verdict("In Compose, a `${A}` reference to an earlier key is visible to a later line.") == .verified)
        #expect(Self.verdict("In Compose, a `${B}` reference to a later key is visible to an earlier line.") == .wrong)
    }

    @Test func parserEdges() {
        #expect(EnvFileParser.parse("V=cost $5 and $\n", syntax: .compose).value(of: "V") == .some("cost $5 and $"))
        #expect(EnvFileParser.parse("V=x${A\n", syntax: .compose).error == "Invalid template: \"x${A\"")
        #expect(EnvFileParser.parse("V=${N:?gone}\n", syntax: .compose).error == "required variable N is missing a value: gone")
        #expect(EnvFileParser.parse("U=1\nV=${U:+x}${N:+y}${U?z}\n", syntax: .compose).value(of: "V") == .some("x1"))
        #expect(EnvFileParser.parse("V='it\\'s'\nW=\"a\\$b\"\n", syntax: .compose).value(of: "W") == .some("a$b"))
        #expect(EnvFileParser.parse("A=file\nV=${A}\n", syntax: .compose, host: ["A": "host"]).value(of: "V")
            == .some("host"))
        #expect(EnvFileParser.parse("V=\"a\\qb\"\n", syntax: .compose).value(of: "V") == .some("a\\qb"))
        #expect(EnvFileParser.parse("A1_x=ok\n_U=u\nV=$A1_x-$_U\n", syntax: .compose).value(of: "V") == .some("ok-u"))
        #expect(checker.read("B=${B}\n", syntax: .compose).problems.isEmpty)
        #expect(EnvFileParser.parse("V=${U-x}${U:-y}\nU=\nW=${U-x}${U:-y}\n", syntax: .compose).value(of: "W")
            == .some("y"))
    }

    /// A later turn without its own marker keeps only a repeat of a flagged mistake.
    @Test func laterTurn() async {
        let ledger = EnvFileLedger()
        _ = await ledger.review("`docker run --env-file` strips the quotes.", context: "docker run --env-file?")
        let later = await ledger.review("The quotes are stripped. Inline comments are stripped too.",
                                        context: "And then?")
        #expect(later.flagged.count == 1)
        #expect(later.repeatedCount == 1)
    }
}
