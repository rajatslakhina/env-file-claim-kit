/// One thing an answer says, or shows in an env file, about how Docker reads env files.
public struct EnvFileClaim: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// A general statement: the parser does the thing (`says`) or does not.
        case statement(EnvFileFact, syntax: EnvFileSyntax, says: Bool)
        /// What a key of a file the conversation shows ends up as. `stated` is the value the answer gives (`nil` for
        /// "not set"); `affirmed` is false for "is not `x`".
        case value(key: String, stated: String?, affirmed: Bool, syntax: EnvFileSyntax, actual: EnvFileParse)
        /// A problem in the answer's own env file.
        case problem(EnvFileProblemFinding)
    }

    public let kind: Kind
    /// The sentence the claim was read from, or the file line it rests on.
    public let sentence: String

    public init(kind: Kind, sentence: String) {
        self.kind = kind
        self.sentence = sentence
    }

    /// What makes a later claim the same mistake.
    var repeatKey: String {
        switch kind {
        case let .statement(fact, syntax, says): "fact:\(fact.rawValue):\(syntax.rawValue):\(says)"
        case let .value(key, stated, affirmed, syntax, _): "value:\(key):\(stated ?? "-"):\(affirmed):\(syntax)"
        case let .problem(finding): "problem:\(finding.problem.rawValue):\(finding.detail)"
        }
    }
}

/// What one claim came to.
public struct EnvFileFinding: Sendable, Hashable {
    public enum Severity: Int, Sendable, Hashable, Comparable {
        case holds
        /// A file that is read, but not as it looks; worth a second look.
        case caution
        case wrong

        public static func < (lhs: Severity, rhs: Severity) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public let claim: EnvFileClaim
    public let severity: Severity
    /// What is so instead, for a flagged claim.
    public let correction: String?
    /// The same mistake was flagged earlier in the conversation.
    public internal(set) var isRepeated = false

    public init(claim: EnvFileClaim, severity: Severity, correction: String?) {
        self.claim = claim
        self.severity = severity
        self.correction = correction
    }
}

/// Everything one answer's env-file claims came to.
public struct EnvFileReport: Sendable, Hashable {
    public enum Verdict: String, Sendable, Hashable, CaseIterable {
        /// Nothing said about env-file syntax that could be checked.
        case noClaims
        /// Every claim holds.
        case verified
        /// Nothing wrong, but something needs a second look.
        case caution
        /// At least one claim or file line is wrong.
        case wrong
    }

    public let findings: [EnvFileFinding]
    public let verdict: Verdict

    public init(findings: [EnvFileFinding]) {
        self.findings = findings
        verdict = switch findings.map(\.severity).max() {
        case nil: .noClaims
        case .holds?: .verified
        case .caution?: .caution
        case .wrong?: .wrong
        }
    }

    /// The findings that need a correction or a second look.
    public var flagged: [EnvFileFinding] {
        findings.filter { $0.severity >= .caution }
    }

    /// Flagged findings that were already flagged earlier in the conversation.
    public var repeatedCount: Int {
        flagged.filter(\.isRepeated).count
    }

    /// One sentence per flagged finding, each said once.
    public var corrections: [String] {
        var seen: Set<String> = []
        return flagged.compactMap(\.correction).filter { seen.insert($0).inserted }
    }

    public var summary: String {
        let wrong = findings.filter { $0.severity == .wrong }.count
        let caution = findings.filter { $0.severity == .caution }.count
        return "\(verdict.rawValue): \(findings.count) claim(s), \(wrong) wrong, \(caution) caution"
    }
}
