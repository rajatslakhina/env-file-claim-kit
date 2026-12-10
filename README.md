# EnvFileClaimKit

Ask a chat model how Docker reads an env file and you often get one confident answer for two different parsers.
Docker Compose reads the project `.env`, a service's `env_file:` and `docker compose --env-file` with one parser: it
removes quotes, drops ` # comments`, accepts `export`, and substitutes `${NAME}`. `docker run --env-file` uses the
Docker CLI's much simpler parser: the value is everything after the first `=`, quotes and comments included, and an
`export` line stops the container from starting. A model that says "the quotes are stripped" without saying which
parser is wrong half the time, and the person reading it finds out when the database rejects `"s3cret"`.

EnvFileClaimKit reads what an answer says about env-file **line syntax** and checks each claim against what Docker
actually did with the same bytes. It is part of the [ProviderGatewayKit](https://github.com/rajatslakhina/foundation-model-provider-gateway)
ecosystem of Swift packages for checking LLM answers.

![Architecture](Screenshots/architecture.svg)

## What it checks

| Kind | Example | How it is judged |
| --- | --- | --- |
| Statement | "`docker run --env-file` strips the quotes" | a table of 23 facts, each with its truth per parser |
| Value of a shown file | "`DB_PASS` is `s3cret`" for a file pasted in the question | the file parsed by the parser the turn names |
| Value of a written line | "`PRICE=a\$b` gives `a$b`" | that line parsed, with the conversation's keys as its environment |
| The answer's own file | a `docker run` file with `NAME="Ada"` | the problems that parser has with it |

Every rule comes from a measurement, not from how dotenv "usually" works. `Scripts/oracle/` holds the scripts and
their raw output: 58 files run through all three entry points (project `.env`, `env_file:`, `docker run --env-file`)
with a real container reading its environment with `env -0`, 12 more substitution and escape shapes, and 13
`format: raw` files, on Docker Compose 2.32.4 and Engine 27.4.0. `ParityTests` checks the Swift parsers against every
one of them. `Scripts/oracle/FACTS.md` is the fact sheet.

Some of what the measurements showed:

- The project `.env` and `env_file:` agreed on every case, and `docker compose --env-file` matched them on the one file it was run on; `env_file:` with `format: raw` read every case exactly like
  `docker run --env-file`.
- A `#` starts a comment only after a space. A tab before it does not count, and `V=#hello` is `#hello`.
- Single quotes stop substitution and escapes, except `\'`. Double quotes process `\n`, `\t`, `\\`, `\"` and `\$`.
- Unquoted, `\$` is not an escape: `V=a\$b` gives `a\` and substitutes `$b`. `$$` is one `$`.
- `${NAME}` sees keys above the line, and the shell's value wins over a key above the line. A key further down is
  empty, with a warning.
- A key written alone (`TOKEN`) takes the shell's value or stays unset. It is never an empty string.
- Compose refuses a quote that never closes (`unterminated quoted value`); `docker run` keeps it as text.
- CRLF line endings and a UTF-8 BOM are handled by both parsers.

## Install

```swift
.package(url: "https://github.com/rajatslakhina/env-file-claim-kit.git", from: "1.0.0")
```

## Usage

```swift
import EnvFileClaimKit

let checker = EnvFileClaimChecker()
let report = checker.check(answer, context: question)
for finding in report.flagged {
    print(finding.severity, finding.correction ?? "")
}

// What a parser makes of a file, and the problems it has with it.
let (parse, problems) = checker.read("export DB_HOST=db\n", syntax: .dockerRun)
print(parse.error ?? "")   // variable 'export DB_HOST' contains whitespaces

// A conversation: a file shown earlier still counts, a repeated mistake is marked.
let ledger = EnvFileLedger()
let first = await ledger.review(answer, context: question)
```

`EnvFileReport.verdict` is `noClaims`, `verified`, `caution` or `wrong`. Each flagged finding carries one correction
sentence, for example "`docker run --env-file` keeps quotes as part of the value (`V="a b"` gives `"a b"`)."

## When it stays silent

Silence is the default. A claim is judged only when the kit can tell which parser it is about and what the parser
does.

- **The gate.** A turn needs a Docker marker (`docker`, `compose`, `container`) and an env-file marker (`.env`,
  `env_file`, `--env-file`, a file named `*.env`, a fenced env file). A bare `.env` never opens it.
- **Other tools.** Node `dotenv`, `python-dotenv`, Vite, Next.js, direnv, `source .env`, systemd `EnvironmentFile=`,
  `kubectl --from-env-file`, Xcode `.xcconfig` and more close the turn, except for clauses that name Docker's parser.
- **Other readers of a value.** A clause about the shell, YAML, a Dockerfile `ENV`, `-e NAME=...` or
  `docker compose config` says nothing about env files.
- **Which parser.** A clause that names none takes the sentence's, then the paragraph's, then the turn's. Where two
  parsers are in play and disagree, it is not judged. "The CLI" means `docker run` only in a turn that runs it.
- **Values.** Not judged when the environment decides them (`TOKEN` alone, `${HOME}`), under a condition ("without the
  quotes, `V` is..."), or when the stated value is only the start of it ("`a`, a newline, then `b`").
- **Neighbours' facts.** What `.env` is for, whether it reaches the container, and which source wins belong to
  ComposeClaimKit. `.env` reaching a build and build args without a value belong to ComposeBuildClaimKit.
- Instructions, goals ("To keep the `#`, quote it"), questions, hypotheticals and quoted prose state nothing.

## How it was measured

Five answer sets were written by agents that saw only the fact sheet, never the code. Each had correct answers,
answers with exactly one false statement, and neighbour answers about other tools.

| Set | When measured | Correct answers flagged | Wrong answers caught | Neighbours read |
| --- | --- | --- | --- | --- |
| 1 | first build, before any tuning | 3 of 30 | 5 of 10 | 0 of 20 |
| 2 | first build, before any tuning | 4 of 30 | 7 of 10 | 0 of 20 |
| 3 | held back, measured once | 6 of 40 | 6 of 10 | 0 of 10 |
| 4 | held back, measured once | 1 of 30 | 6 of 10 | 0 of 10 |
| 5 | held back, measured once on the final tree | **1 of 30** | **8 of 10** | **0 of 10** |

Set 5 is the blind rate, for the tree it was measured on (1.0.0 before its last fix). The fix for its one flag and both 1.0.1 fixes came after set 5 was seen (the partial-value guard was retuned on its c25), so 1.0.1 has no blind number of its own. Its prompt named no topics, half of its correct answers carry true statements from outside
the fact sheet, and 15 of its items state values for a pasted file. Every flag was fixed by family afterwards. The
sets are now test suites: all five flag 0 correct answers and catch 8, 9, 6, 7 and 8 of 10. Every neighbour answer
stays silent, both as a first turn and as a later turn after a Docker env-file turn.

**Cross-kit.** The 16 sibling Docker and Compose kits, at their released versions, flag none of this kit's correct or
wrong answers, so a mistake here gets one note, not two. One sibling reads a neighbour: ComposeMergeClaimKit flags set
1's n17, an answer about `environment:` and `env_file:` precedence (open for that kit). This kit reads 4 of 1243 answers in
the siblings' blind sets and flags none.

## Demo

`swift run EnvFileClaimDemo` checks three answers to one question about a file used by both Compose and `docker run`,
prints how each parser reads the file, and runs a two-turn ledger. This is its real output:

![Demo output](Screenshots/demo-output.svg)

`swift run EnvFileClaimDemo --set answers.json` prints the verdict and findings for every item of an answer set.

## Quality gates

![Quality gates](Screenshots/quality-gates.svg)

- `swift build --build-tests`: 0 warnings, 0 errors (Swift 6.4.2, Swift 6 language mode).
- `swift test --enable-code-coverage --no-parallel`: 36 tests in 11 suites, 0 failures.
- `llvm-cov report`: 100.00% of lines (1546) and functions (371) on all 22 library files; regions 98.71%.
- `swiftlint lint --strict`: 0 violations (SwiftLint 0.63.2).
- Linux (`swift:6.0` container): 0 diagnostics, 36 tests pass, demo output byte-identical to macOS.

## Versions

- **1.0.1**: wiring the kit into the umbrella demo (scenario 124) found two bugs. A stated value followed by a comma
  ("`DB_PASS` is `x`, quotes and comment included") was dropped as the start of a longer value. "Quotes and comment
  included" read as "the comment is removed". Both are fixed, and that conversation is now a test (`ConversationTests`).
  Set 4 now catches 7 of 10.
- **1.0.0**: first release.

## Limits

- Line syntax only. The kit does not model where Compose looks for `.env`, `env_file:` paths or `required: false`, or
  whether `env_file:` sees keys under `environment:`. The oracle found that it does not, but no rule uses it yet.
- `spaceAroundEquals` is not judged for `docker run`. A space before `=` is refused, but one after it is kept, and
  "spaces around `=`" names both.
- "A backslash escapes `$`" is not judged for Compose in general, because the answer depends on the quoting.
  Written lines (`V=a\$b` gives ...) are judged exactly.
- Statements are read from phrase lists. A wrong claim phrased in a way the lists do not cover is missed (set 5
  missed 2 of 10). A correct one may still be flagged (set 5 flagged 1 of 30 before its fix).
- Measured on Docker Compose 2.32.4 and Docker Engine 27.4.0. Another version may parse differently.

## Layout

```
Sources/EnvFileClaimKit/   parsers, fact table and cues, readers, checker, ledger, wording
Sources/EnvFileClaimDemo/  the demo and the --set runner
Tests/EnvFileClaimKitTests parity with Docker, rules, values, problems, scene, ledger, neighbours, blind sets
Scripts/oracle/            the measurements (readers.py, extra.py, extra2.py), their JSON, FACTS.md
Scripts/screenshots.py     the SVGs above, from the captured demo output
```

MIT licensed.
