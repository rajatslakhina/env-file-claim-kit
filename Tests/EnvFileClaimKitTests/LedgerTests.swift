import Testing
@testable import EnvFileClaimKit

struct LedgerTests {
    @Test func conversation() async {
        let ledger = EnvFileLedger()
        let first = await ledger.review("`docker run --env-file` strips the quotes.",
                                        context: "Does docker run --env-file keep quotes?")
        #expect(first.verdict == .wrong)
        // A later turn without its own marker keeps only a repeat of the flagged mistake.
        let second = await ledger.review("Again: `docker run --env-file` strips the quotes. Compose keeps them.",
                                         context: "Thanks, and the other one?")
        #expect(second.flagged.count == 1)
        #expect(second.repeatedCount == 1)
        let stats = await ledger.statistics
        #expect(stats.reviews == 2 && stats.flagged == 2 && stats.repeated == 1)
        await ledger.forget()
        let fresh = await ledger.review("The quotes stay.", context: "And Xcode?")
        #expect(fresh.findings.isEmpty)
    }

    @Test func report() {
        let report = EnvFileReport(findings: [])
        #expect(report.verdict == .noClaims)
        #expect(report.summary.hasPrefix("noClaims"))
        let caution = checker.check("Use this:\n\n```env\nNAME=\"Ada\"\n```", context: "docker run --env-file x.env")
        #expect(caution.verdict == .caution)
        #expect(caution.corrections.count == 1)
        #expect(checker.claims(in: "Compose strips the quotes in `.env`.").count == 1)
        let claim = EnvFileClaim(kind: .statement(.quotesRemoved, syntax: .compose, says: false), sentence: "s")
        #expect(checker.judge(claim)?.severity == .wrong)
        let raw = EnvFileClaim(kind: .statement(.backslashEscapesDollar, syntax: .compose, says: true), sentence: "s")
        #expect(checker.judge(raw) == nil)
        #expect(EnvFileFinding.Severity.holds < .wrong)
        #expect(caution.summary == "caution: 1 claim(s), 0 wrong, 1 caution")
    }

    /// A file shown in an earlier turn still counts; a value stated as "not set" is remembered as a mistake.
    @Test func earlierFile() async {
        let ledger = EnvFileLedger()
        let file = "With `docker run --env-file app.env`:\n\n```env\nTOKEN=\n```\n\n`TOKEN` is not set."
        let first = await ledger.review(file, context: "docker run --env-file app.env?")
        #expect(first.verdict == .wrong)
        let second = await ledger.review("`TOKEN` is not set, as I said.", context: "Really?")
        #expect(second.repeatedCount == 1)
    }
}
