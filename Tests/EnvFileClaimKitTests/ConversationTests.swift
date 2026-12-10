import Testing
@testable import EnvFileClaimKit

/// The umbrella demo's scenario 124, which found two bugs in 1.0.0: a stated value followed by a comma was dropped
/// as partial, and "quotes and comment included" read as "the comment is removed".
struct ConversationTests {
    static let question = "I start the API with `docker run --env-file app.env api`. Here's app.env:\n"
        + "```env\nDB_USER=api\nDB_PASS=\"s3cret\" # rotated monthly\n```"

    @Test func rewriteHolds() {
        let answer = "`docker run --env-file` keeps everything after the `=`, so `DB_PASS` is "
            + "`\"s3cret\" # rotated monthly`, quotes and comment included."
        let report = checker.check(answer, context: Self.question)
        #expect(report.verdict == .verified, "\(report.findings.map(\.claim.kind))")
        #expect(report.findings.contains { if case .value = $0.claim.kind { true } else { false } })
    }

    @Test func linesWithCommas() {
        let compose = "Compose `env_file: app.env` has `PRICE=a\\$b`."
        #expect(checker.check("`PRICE=a\\$b` gives `a$b`, because the backslash escapes it.", context: compose)
            .verdict == .wrong)
        #expect(checker.check("Unquoted, `PRICE=a\\$b` gives `a\\`, because Compose substitutes `$b`.",
                              context: compose).verdict == .verified)
    }
}
