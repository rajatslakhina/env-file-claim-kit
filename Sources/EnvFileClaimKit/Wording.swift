/// The sentences the kit writes for a flagged claim.
enum Wording {
    static func fact(_ fact: EnvFileFact, syntax: EnvFileSyntax, truth: Bool) -> String {
        if fact == .sameParser {
            return "`docker run --env-file` uses the Docker CLI's own parser, not Compose's: it keeps quotes, "
                + "`# notes` and `${NAME}` as written and refuses `export`, which Compose's `.env` and `env_file:` "
                + "accept."
        }
        return "\(syntax.label) \(truth ? fact.does : fact.doesNot)."
    }

    static func value(_ key: String, syntax: EnvFileSyntax, actual: EnvFileParse) -> String {
        if let error = actual.error {
            return "\(syntax.label) does not read this file at all: \(error)."
        }
        switch actual.value(of: key) {
        case .some(.some(let value)) where value.isEmpty:
            return "With \(syntax.label), `\(key)` is an empty string."
        case .some(.some(let value)):
            let shown = value.replacingOccurrences(of: "\n", with: "\\n").replacingOccurrences(of: "\t", with: "\\t")
            return "With \(syntax.label), `\(key)` is `\(shown)`."
        default:
            return "With \(syntax.label), `\(key)` is not set at all."
        }
    }

    static func problem(_ finding: EnvFileProblemFinding) -> String {
        let place = "Line \(finding.line) (`\(finding.detail)`)"
        return switch finding.problem {
        case .fileRejected: "\(finding.syntax.label) refuses this file: \(finding.detail)."
        case .quotesKept: "\(place): \(finding.syntax.label) keeps the quotes as part of the value; drop them."
        case .commentKept: "\(place): \(finding.syntax.label) has no inline comments, so ` # ...` stays in the "
            + "value; put the comment on its own line."
        case .referenceKept: "\(place): \(finding.syntax.label) does not substitute `${...}`; the value is the text "
            + "as written."
        case .backslashDollar: "\(place): unquoted, Compose does not treat `\\$` as an escape; the name after `$` is "
            + "substituted. Write `$$`, or put the value in double quotes (where `\\$` is an escape) or single quotes."
        case .laterReference: "`${\(finding.detail)}` refers to a key set further down the file; Compose sees "
            + "only keys above the line, so it is empty there."
        }
    }
}

extension EnvFileFact {
    /// What the parser does, for a parser that does it.
    var does: String {
        switch self {
        case .quotesRemoved: "removes the quotes around a value (`V=\"a b\"` gives `a b`)"
        case .inlineComment: "treats ` # note` after an unquoted value as a comment and drops it"
        case .exportAccepted: "accepts an `export ` prefix (`export V=1` sets `V`)"
        case .substitution: "replaces `${NAME}` and `$NAME` in a value (keys above the line, then the environment)"
        case .doubleQuoteSubstitution: "replaces `${NAME}` inside double quotes"
        case .doubleQuoteEscapes: "turns `\\n`, `\\t`, `\\\\` and `\\\"` inside double quotes into the characters"
        case .multiline: "lets a quoted value run over several lines"
        case .doubleDollar: "reads `$$` as one literal `$`"
        case .spacesTrimmed: "trims spaces around an unquoted value (`V= hello  ` gives `hello`)"
        case .unterminatedError: "stops with an error on a quote that never closes (\"unterminated quoted value\")"
        case .bareKeyFromHost: "gives a key written without `=` the value of the environment it runs in"
        case .lastWins: "keeps the last of two lines naming the same key"
        case .crlfHandled: "reads Windows (CRLF) line endings without leaving a `\\r` in the value"
        case .colonSeparator: "accepts `KEY: value` as well as `KEY=value`"
        default: "accepts spaces around `=` (`KEY = value` sets `KEY`)"
        }
    }

    /// What the parser does instead, for a parser that does not.
    var doesNot: String {
        switch self {
        case .quotesRemoved: "keeps quotes as part of the value (`V=\"a b\"` gives `\"a b\"`)"
        case .inlineComment: "has no inline comments: ` # note` stays part of the value"
        case .hashWithoutSpace: "starts a comment only at a `#` after a space; `V=a#b` gives `a#b`"
        case .hashInQuotes: "keeps a `#` inside quotes as part of the value"
        case .exportAccepted: "refuses `export V=1` (\"variable 'export V' contains whitespaces\")"
        case .substitution: "passes `${NAME}` and `$NAME` through as text"
        case .singleQuoteSubstitution: "keeps `${NAME}` inside single quotes as text"
        case .doubleQuoteSubstitution: "keeps `${NAME}` inside double quotes as text, quotes and all"
        case .doubleQuoteEscapes: "keeps `\\n` inside double quotes as a backslash and an `n`, quotes and all"
        case .singleQuoteEscapes: "keeps `\\n` inside single quotes as a backslash and an `n`"
        case .multiline: "reads one line per variable; a value cannot run over lines"
        case .laterKeyVisible: "sees only keys above the line: `${NAME}` for a key set further down is empty"
        case .backslashEscapesDollar: "does not treat `\\$` as an escape (`a\\$b` keeps the backslash and "
            + "substitutes `$b`); write `$$` for a literal `$`"
        case .doubleDollar: "keeps `$$` as two dollar signs"
        case .spacesTrimmed: "keeps spaces after `=` and at the end of the value"
        case .unterminatedError: "reads a quote that never closes as part of the value, without an error"
        case .bareKeyFromHost: "leaves a key written without `=` unset"
        case .bareKeyEmpty: "never sets a key written without `=` to an empty string: it takes the environment's "
            + "value, or stays unset"
        case .lastWins: "keeps the first of two lines naming the same key"
        case .crlfHandled: "keeps a `\\r` at the end of each value"
        case .colonSeparator: "refuses `KEY: value` (\"contains whitespaces\")"
        default: "refuses a space before `=` (\"variable 'V ' contains whitespaces\")"
        }
    }
}
