/// Judges claims: statements against what each parser did, values against the parser's reading of the file, and
/// file problems by what the parser does with them.
struct EnvFileEvaluator {
    func judge(_ claim: EnvFileClaim) -> EnvFileFinding? {
        switch claim.kind {
        case let .statement(fact, syntax, says):
            guard let truth = fact.truth(for: syntax) else { return nil }
            return EnvFileFinding(claim: claim, severity: truth == says ? .holds : .wrong,
                                  correction: truth == says ? nil : Wording.fact(fact, syntax: syntax, truth: truth))
        case let .value(key, stated, affirmed, syntax, actual):
            guard let matches = Self.matches(stated: stated, actual: actual, key: key) else { return nil }
            let holds = matches == affirmed
            return EnvFileFinding(claim: claim, severity: holds ? .holds : .wrong,
                                  correction: holds ? nil : Wording.value(key, syntax: syntax, actual: actual))
        case let .problem(finding):
            return EnvFileFinding(claim: claim, severity: finding.isCaution ? .caution : .wrong,
                                  correction: Wording.problem(finding))
        }
    }

    /// Whether the stated value is the one the parser gives; `nil` when the two differ only in ways a chat answer
    /// cannot show (surrounding spaces, an escape written out).
    static func matches(stated: String?, actual: EnvFileParse, key: String) -> Bool? {
        guard actual.error == nil else { return false }
        guard let value = actual.value(of: key) else { return nil }
        guard let stated, let value else { return stated == nil && value == nil }
        if stated == value { return true }
        if stated.trimmed == value.trimmed { return nil }
        if value.contains("\n") || value.contains("\t") {
            let written = value.replacingOccurrences(of: "\n", with: "\\n").replacingOccurrences(of: "\t", with: "\\t")
            return written == stated ? nil : false
        }
        return false
    }
}

/// Reads an answer's claims about Docker env-file syntax and judges each against what Docker Compose and the Docker
/// CLI do.
public struct EnvFileClaimChecker: Sendable {
    public let reader: EnvFileClaimReader

    public init() {
        reader = EnvFileClaimReader()
    }

    /// What the answer and its context (the question, earlier turns) show.
    public func scene(for text: String, context: String = "") -> EnvFileScene {
        SceneReader.read(answer: text, context: context, earlier: nil)
    }

    public func claims(in text: String, context: String = "") -> [EnvFileClaim] {
        reader.claims(in: text, scene: scene(for: text, context: context))
    }

    public func judge(_ claim: EnvFileClaim) -> EnvFileFinding? {
        EnvFileEvaluator().judge(claim)
    }

    public func check(_ text: String, context: String = "") -> EnvFileReport {
        check(text, context: context, earlier: nil).report
    }

    /// What `syntax` makes of an env file, and the problems it has with it.
    public func read(_ file: String, syntax: EnvFileSyntax,
                     host: [String: String] = [:]) -> (parse: EnvFileParse, problems: [EnvFileProblemFinding]) {
        (EnvFileParser.parse(file, syntax: syntax, host: host), ProblemReader.problems(file, syntax: syntax))
    }

    func check(_ text: String, context: String,
               earlier: EnvFileScene?) -> (report: EnvFileReport, scene: EnvFileScene) {
        let scene = SceneReader.read(answer: text, context: context, earlier: earlier)
        let findings = reader.claims(in: text, scene: scene).compactMap(EnvFileEvaluator().judge)
        return (EnvFileReport(findings: findings), scene)
    }
}

/// Checks the answers of one conversation in turn: an env file shown in an earlier answer still counts for a later
/// one, and a mistake stated again after it was flagged is marked as repeated.
public actor EnvFileLedger {
    public struct Statistics: Sendable, Hashable {
        public var reviews = 0
        public var claims = 0
        public var flagged = 0
        public var repeated = 0
    }

    public nonisolated let checker: EnvFileClaimChecker
    public private(set) var statistics = Statistics()
    private var scene: EnvFileScene?
    private var flaggedBefore: Set<String> = []

    public init(checker: EnvFileClaimChecker = EnvFileClaimChecker()) {
        self.checker = checker
    }

    public func review(_ text: String, context: String = "") -> EnvFileReport {
        let (report, scene) = checker.check(text, context: context, earlier: scene)
        self.scene = scene
        // A turn that is not about Docker env files itself keeps only a mistake flagged earlier, stated again.
        let kept = scene.ownMarker ? report.findings : report.findings.filter {
            $0.severity >= .caution && flaggedBefore.contains($0.claim.repeatKey)
        }
        let findings = kept.map { finding in
            var marked = finding
            if finding.severity >= .caution, flaggedBefore.contains(finding.claim.repeatKey) {
                marked.isRepeated = true
            }
            return marked
        }
        let marked = EnvFileReport(findings: findings)
        flaggedBefore.formUnion(marked.flagged.map(\.claim.repeatKey))
        statistics.reviews += 1
        statistics.claims += marked.findings.count
        statistics.flagged += marked.flagged.count
        statistics.repeated += marked.repeatedCount
        return marked
    }

    /// Starts a new conversation.
    public func forget() {
        scene = nil
        flaggedBefore = []
    }
}
