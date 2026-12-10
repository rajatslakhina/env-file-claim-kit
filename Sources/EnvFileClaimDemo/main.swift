import EnvFileClaimKit
import Foundation

/// `EnvFileClaimDemo --set answers.json` prints each item's verdict and findings (for answer sets written blind);
/// with no arguments it runs the demo scenario.
let arguments = CommandLine.arguments
if arguments.count == 3, arguments[1] == "--set" {
    struct Item: Decodable {
        let id: String
        let kind: String
        let question: String
        let answer: String
    }
    let data = try Data(contentsOf: URL(fileURLWithPath: arguments[2]))
    let checker = EnvFileClaimChecker()
    for item in try JSONDecoder().decode([Item].self, from: data) {
        let report = checker.check(item.answer, context: item.question)
        print("\(item.id) \(item.kind) \(report.verdict.rawValue)")
        for finding in report.findings {
            print("    \(finding.severity) \(finding.claim.kind) <- \(finding.claim.sentence.prefix(150))")
        }
    }
    exit(0)
}

func describe(_ kind: EnvFileClaim.Kind) -> String {
    switch kind {
    case let .statement(fact, syntax, says):
        "\(fact.rawValue) for \(syntax.rawValue), stated \(says ? "true" : "false")"
    case let .value(key, stated, affirmed, syntax, _):
        "\(key) \(affirmed ? "is" : "is not") \(stated.map { "`\($0)`" } ?? "unset") for \(syntax.rawValue)"
    case let .problem(problem):
        "\(problem.problem.rawValue): line \(problem.line) `\(problem.detail)`"
    }
}

let checker = EnvFileClaimChecker()
print("EnvFileClaimKit demo: what an answer says about env-file syntax, checked against Compose and docker run")
print("")
for (title, text) in answers {
    let report = checker.check(text, context: question)
    print("\(title): \(report.summary)")
    for finding in report.findings {
        let mark = finding.severity == .holds ? "ok   " : finding.severity == .caution ? "check" : "WRONG"
        print("  \(mark) \(describe(finding.claim.kind))")
    }
    for correction in report.corrections {
        print("    -> \(correction)")
    }
    print("")
}

let file = "export DB_HOST=db\nDB_PASS=\"pa$$word\" # rotated monthly\nGREETING='hello ${USER}'\n"
for syntax in [EnvFileSyntax.compose, .dockerRun] {
    let parse = checker.read(file, syntax: syntax, host: ["USER": "rajat"]).parse
    let values = parse.error.map { "refused: \($0)" }
        ?? parse.entries.map { "\($0.key)=\($0.value ?? "<unset>")" }.joined(separator: " | ")
    print("\(syntax.rawValue) reads the question's file as: \(values)")
}
print("")

let ledger = EnvFileLedger()
_ = await ledger.review(answers[0].text, context: question)
let again = await ledger.review("Again: `docker run --env-file` strips the quotes, so one file works for both.",
                                context: "So I don't need two files?")
let stats = await ledger.statistics
print("Ledger, two turns: the second turn repeats a flagged claim (\(again.repeatedCount) repeated)")
print("  reviews \(stats.reviews), claims \(stats.claims), flagged \(stats.flagged), repeated \(stats.repeated)")
