import Testing
@testable import EnvFileClaimKit

/// Values an answer gives for keys of a file the conversation shows, read by the parser the turn names.
struct ValueTests {
    static let file = "```env\nDB_PASS=\"s3cret\" # prod\nGREETING='hi ${USER}'\nTOKEN\nEMPTY=\n```"
    static let compose = "My Compose service has `env_file: app.env`:\n\n" + file + "\n\nWhat does the container get?"
    static let run = "I run `docker run --env-file app.env img` with this file:\n\n" + file + "\n\nWhat does it get?"

    static func values(_ answer: String, _ question: String) -> [EnvFileFinding] {
        checker.check(answer, context: question).findings.filter {
            if case .value = $0.claim.kind { return true }
            return false
        }
    }

    @Test(arguments: [
        ("`DB_PASS` is `s3cret`.", compose, true),
        ("`DB_PASS` is `\"s3cret\"`.", compose, false),
        ("`DB_PASS` becomes `\"s3cret\" # prod`.", run, true),
        ("`DB_PASS` is `s3cret`.", run, false),
        ("`GREETING` is `hi ${USER}`.", compose, true),
        ("`$GREETING` will be `hi`.", compose, false),
        ("`TOKEN` is empty.", compose, false),
        ("`EMPTY` is an empty string.", run, true),
        ("`EMPTY` is not `x`.", compose, true),
        ("`${EMPTY}` isn't empty.", compose, false),
        ("Compose sets `TOKEN` to an empty string.", compose, false),
        ("The container gets `DB_PASS=s3cret`.", compose, true)
    ])
    func value(answer: String, question: String, holds: Bool) throws {
        let finding = try #require(Self.values(answer, question).first, "\(answer)")
        #expect((finding.severity == .holds) == holds, "\(answer)")
        #expect((finding.correction == nil) == holds)
    }

    /// A key the file never names, a value that differs only in surrounding spaces, an escape written out: silent.
    @Test func silent() {
        #expect(Self.values("`OTHER` is `x`.", Self.compose).isEmpty)
        // The shell may set a bare key: "not set" is not settled by the file, "empty" is wrong either way.
        #expect(Self.values("`TOKEN` is not set.", Self.compose).isEmpty)
        let spaced = "With `docker run --env-file`:\n\n```env\nV=hello   \n```\n\n`V` is `hello`."
        #expect(Self.values(spaced, "").isEmpty)
        let escaped = "In Compose's `.env`:\n\n```env\nV=\"a\\nb\"\n```\n\n`V` is `a\\nb`."
        #expect(Self.values(escaped, "").isEmpty)
        let newline = "In Compose's `.env`:\n\n```env\nV=\"a\\nb\"\n```\n\n`V` is `ab`."
        #expect(Self.values(newline, "").first?.severity == .wrong)
        #expect(Self.values("`DB_PASS` is the password.", Self.compose).isEmpty)
    }

    /// A file the parser refuses: any value given for it is wrong, and the correction says why.
    @Test func refusedFile() throws {
        let answer = "With `docker run --env-file`:\n\n```env\nexport V=1\n```\n\n`V` is `1`."
        let findings = checker.check(answer, context: "").findings
        let value = try #require(findings.first { if case .value = $0.claim.kind { true } else { false } })
        #expect(value.severity == .wrong)
        #expect(value.correction?.contains("contains whitespaces") == true)
    }

    @Test func corrections() {
        let parse = EnvFileParser.parse("A=\nB=x\nC\nD=\"1\n2\"", syntax: .compose)
        #expect(Wording.value("A", syntax: .compose, actual: parse).contains("empty string"))
        #expect(Wording.value("B", syntax: .compose, actual: parse).contains("`x`"))
        #expect(Wording.value("C", syntax: .compose, actual: parse).contains("not set"))
        #expect(Wording.value("D", syntax: .compose, actual: parse).contains("1\\n2"))
        #expect(EnvFileEvaluator.matches(stated: nil, actual: parse, key: "B") == false)
        #expect(EnvFileEvaluator.matches(stated: "x", actual: parse, key: "Z") == nil)
    }
}
