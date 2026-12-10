import Testing
@testable import EnvFileClaimKit

/// True sentences about the mechanisms next to env files (the shell, YAML, `ENV`, `docker compose config`,
/// PowerShell), in a `docker run --env-file` turn, fresh and as a later turn: none is read as a claim about the file.
struct AdjacentTests {
    static let question = "I start it with `docker run --env-file app.env api`. Do quotes matter?"
    static let sentences = [
        "With `-e NAME=\"Ada\"`, the shell removes the quotes before Docker sees them.",
        "Under `environment:` in compose.yaml, YAML strips the quotes from a quoted scalar.",
        "A Dockerfile `ENV NAME=\"Ada\"` line drops the quotes.",
        "`docker compose config` prints the value without quotes.",
        "In bash, ` #` after a word starts a comment.",
        "PowerShell keeps the trailing space when you set `$env:NAME`.",
        "The shell expands `$HOME` in `docker run -e HOME_DIR=$HOME`."
    ]

    @Test func fresh() {
        for sentence in Self.sentences {
            #expect(checker.check(sentence, context: Self.question).flagged.isEmpty, "\(sentence)")
        }
    }

    @Test func laterTurn() async {
        for sentence in Self.sentences {
            let ledger = EnvFileLedger()
            _ = await ledger.review("`docker run --env-file` keeps the quotes.", context: Self.question)
            #expect(await ledger.review(sentence, context: "And elsewhere?").flagged.isEmpty, "\(sentence)")
        }
    }

    /// "The CLI" names `docker run` only in a turn that runs it; `env` output shown after "prints" is not a file.
    @Test func scene() {
        let compose = "My Compose service uses `env_file: app.env`."
        #expect(checker.check("Pass it on the CLI: the quotes are stripped.", context: compose).verdict == .verified)
        let output = "Inside the container `env` prints:\n\n```\nNAME=\"Ada\"\n```"
        #expect(checker.check(output, context: Self.question).flagged.isEmpty)
    }

    /// A value the environment decides, or one under a condition, is not judged against the file.
    @Test func undecidedValues() {
        let file = "```env\nTOKEN\nBIN=${HOME}/bin\nV=\"a\"\n```"
        let question = "Compose `env_file: app.env` with:\n\n" + file
        #expect(checker.check("`TOKEN` is `abc`.", context: question).findings.isEmpty)
        #expect(checker.check("`BIN` is `/root/bin`.", context: question).findings.isEmpty)
        #expect(checker.check("`TOKEN` is empty.", context: question).verdict == .wrong)
        #expect(checker.check("Without the quotes, `V` is `x`.", context: question).findings.isEmpty)
    }
}
