import Testing
@testable import EnvFileClaimKit

/// The gate: a Docker marker and an env-file marker in the turn; another tool's `.env` closes it.
struct SceneTests {
    @Test func gate() {
        #expect(checker.scene(for: "Compose strips the quotes in `.env`.").aboutEnvFiles)
        #expect(!checker.scene(for: "The `.env` file keeps the quotes.").aboutEnvFiles)
        #expect(!checker.scene(for: "Docker keeps the quotes.").aboutEnvFiles)
        #expect(checker.scene(for: "Docker reads `prod.env` here.").aboutEnvFiles)
        let node = checker.scene(for: "In Docker, `require('dotenv')` keeps quotes in `.env`.")
        #expect(node.aboutEnvFiles && node.foreign)
        #expect(checker.scene(for: "Jetpack Compose reads `.env`?").aboutEnvFiles == false)
    }

    @Test func readers() {
        #expect(checker.scene(for: "Docker reads `.env` here.").readers == [.compose])
        #expect(checker.scene(for: "`docker run --env-file x.env` and Compose").readers == [.compose, .dockerRun])
        #expect(checker.scene(for: "`env_file:` with `format: raw` in Docker").readers == [.composeRaw])
    }

    /// Env files: fenced blocks of env lines, never shell, YAML or prose blocks.
    @Test func files() {
        let blocks = AnswerBlocks.split("""
        ```env
        A="multi
        line"
        # note
        export B=2
        C_2
        ```
        ```bash
        export TAG=1
        ```
        ```
        not an env line
        ```
        ```
        lower
        ```
        ```
        # only a comment
        ```
        ```
        1X=2
        ```
        """)
        #expect(blocks.map(SceneReader.isEnvFile) == [true, false, false, false, false, false])
        #expect(SceneReader.isEnvFile(AnswerBlock(kind: .prose, lines: ["A=1"])) == false)
    }

    /// Another tool's turn reads only clauses that name Docker's parser; values and file problems are off.
    @Test func foreignTurn() {
        let question = "My Node app uses `dotenv` and runs in Docker with `docker run --env-file .env app`."
        let report = checker.check("`docker run --env-file` keeps the quotes. The quotes are removed.",
                                   context: question)
        #expect(report.findings.count == 1)
        #expect(report.verdict == .verified)
    }

    /// A pin carries from one sentence to the next within a paragraph.
    @Test func carriedPin() {
        let report = checker.check("Here is how `docker run --env-file` behaves. It strips the quotes.",
                                   context: "Compose or docker run, which one?")
        #expect(report.verdict == .wrong)
    }
}
