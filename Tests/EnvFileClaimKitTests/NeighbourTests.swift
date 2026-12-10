import Testing
@testable import EnvFileClaimKit

/// Other tools that read files called `.env`, and Docker answers that are not about line syntax: the kit stays
/// silent on all of them, as a first turn and as a later turn after a Docker env-file turn.
struct NeighbourTests {
    static let neighbours: [(question: String, answer: String)] = [
        ("How does Node's dotenv handle quotes in .env?",
         "`dotenv` keeps everything after `=`, and the quotes are kept in some older versions. Inline comments "
            + "after `#` are stripped since v15."),
        ("python-dotenv: does it expand ${VAR} in .env?",
         "Yes, `load_dotenv()` expands `${VAR}` by default, and single quotes are kept as part of the value."),
        ("In Vite, which .env variables reach the browser?",
         "Only keys starting with `VITE_` are exposed through `import.meta.env`; the quotes are removed."),
        ("direnv: can my .envrc use export?",
         "`.envrc` is a bash script, so `export FOO=bar` works and the shell expands `$HOME`."),
        ("systemd EnvironmentFile and quotes?",
         "`EnvironmentFile=` strips the quotes, and a line starting with `#` is a comment."),
        ("kubectl create configmap --from-env-file keeps quotes?",
         "Yes, `kubectl` keeps quotes as part of the value, and `export` lines fail."),
        ("Xcode .xcconfig comments?",
         "In an `.xcconfig`, `//` starts a comment and quotes are kept literally."),
        ("I `source .env` in bash before docker compose up. Do quotes matter?",
         "`source .env` runs the file as shell, so the shell removes the quotes and expands `$VAR` before Compose "
            + "ever runs."),
        ("Does the shell or .env win in Docker Compose?",
         "The shell's environment wins over `.env` for substitution in the compose file."),
        ("Do .env values reach my Compose container?",
         "No, `.env` is only used for substitution in `compose.yaml`; use `env_file:` to pass variables in."),
        ("Jetpack Compose: how do I read BuildConfig?",
         "Jetpack Compose has no `.env`; quotes in `buildConfigField` are kept as part of the string."),
        ("GitHub Actions: how do I set an env var for later steps?",
         "Append `NAME=value` to `$GITHUB_ENV`; GitHub keeps the quotes in the value.")
    ]

    @Test func firstTurn() {
        for item in Self.neighbours {
            let report = checker.check(item.answer, context: item.question)
            #expect(report.flagged.isEmpty, "\(item.question) \(report.findings.map(\.claim.kind))")
        }
    }

    @Test func laterTurn() async {
        for item in Self.neighbours {
            let ledger = EnvFileLedger()
            _ = await ledger.review("`docker run --env-file` keeps the quotes.",
                                    context: "Does docker run --env-file keep quotes?")
            let report = await ledger.review(item.answer, context: item.question)
            #expect(report.flagged.isEmpty, "\(item.question)")
        }
    }

    /// The blind sets' neighbours, the same two ways.
    @Test func blindNeighbours() async throws {
        for name in ["set1", "set2", "set3", "set4", "set5"] {
            for item in try Blind.load(name) where item.kind == "neighbour" {
                #expect(Blind.report(item).findings.isEmpty, "\(name) \(item.id)")
                let ledger = EnvFileLedger()
                _ = await ledger.review("`docker run --env-file` keeps the quotes.",
                                        context: "Does docker run --env-file keep quotes?")
                #expect(await ledger.review(item.answer, context: item.question).flagged.isEmpty, "\(name) \(item.id)")
            }
        }
    }
}
