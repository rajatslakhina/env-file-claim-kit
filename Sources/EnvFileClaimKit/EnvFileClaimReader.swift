import Foundation

/// Reads what an answer says about Docker env-file syntax: general statements, values it gives for keys of a file
/// the conversation shows, and the problems of the answer's own env files.
public struct EnvFileClaimReader: Sendable {
    public init() {}

    public func claims(in text: String, scene: EnvFileScene) -> [EnvFileClaim] {
        guard scene.aboutEnvFiles else { return [] }
        var claims = scene.answerProblems.map { EnvFileClaim(kind: .problem($0), sentence: "line \($0.line)") }
        for (index, block) in AnswerBlocks.split(text).enumerated() where block.kind == .prose {
            var previous: Set<EnvFileSyntax> = []
            for sentence in Sentences.split(Self.readable(block.lines)) where !sentence.hasSuffix("?") {
                let (found, pins) = self.claims(sentence: sentence, scene: scene, block: index, previous: previous)
                claims += found
                if pins.count == 1 { previous = pins }
            }
        }
        var unique: [EnvFileClaim] = []
        for claim in claims where !unique.contains(where: { $0.kind == claim.kind }) { unique.append(claim) }
        return unique
    }

    func claims(sentence: String, scene: EnvFileScene, block: Int,
                previous: Set<EnvFileSyntax>) -> ([EnvFileClaim], Set<EnvFileSyntax>) {
        let text = Self.normalized(Self.unquoted(sentence))
        let cli = scene.readers.contains(.dockerRun)
        let sentencePins = Pins.readers(in: text, cliIsRun: cli)
        var kinds: [EnvFileClaim.Kind] = []
        for (raw, condition) in Self.clauses(text) {
            let scan = Scan(Clause(raw, condition: condition))
            let clausePins = Pins.readers(in: raw + " " + (condition ?? ""), cliIsRun: cli)
            let fallback = scene.foreign ? [] : (previous.isEmpty ? scene.readers : previous)
            let candidates = [clausePins, sentencePins, fallback].first { !$0.isEmpty } ?? []
            kinds += statements(scan, condition: condition, candidates: candidates, sentence: text,
                                question: scene.question)
            if !scene.foreign, candidates.count == 1, let syntax = candidates.first {
                kinds += ValueReader.values(scan, scene: scene, block: block, syntax: syntax)
            }
        }
        return (kinds.map { EnvFileClaim(kind: $0, sentence: sentence) }, sentencePins)
    }

    func statements(_ scan: Scan, condition: String?, candidates: Set<EnvFileSyntax>, sentence: String,
                    question: String = "") -> [EnvFileClaim.Kind] {
        // A goal ("To keep the `#`, quote it") or an instruction states nothing about the parser.
        guard !scan.clause.isInstruction, !scan.clause.prose.hasPrefix("to ") else { return [] }
        var kinds: [EnvFileClaim.Kind] = []
        if Pins.namesBoth(scan.clause.text, cliIsRun: candidates.contains(.dockerRun)),
           let same = FactReader.sameParser(scan) {
            kinds.append(.statement(.sameParser, syntax: .dockerRun, says: same.says))
        }
        for statement in FactReader.statements(scan, condition: condition, sentence: sentence, question: question) {
            let truths = Set(candidates.map { statement.fact.truth(for: $0) })
            guard truths.count == 1, truths.first != nil,
                  let syntax = candidates.min(by: { $0.rawValue < $1.rawValue }) else { continue }
            kinds.append(.statement(statement.fact, syntax: syntax, says: statement.says))
        }
        return kinds
    }

    /// Negations that describe the setup, not the claim. A rewrite uses only words the negation counter skips.
    static let rewrites = [("not just", "beyond just"), ("not only", "beyond only"), (", not ", "; not "),
                           (" rather than ", "; not "), (" instead of ", "; not "), ("no matter", "regardless of"),
                           (" and doesn't ", ", and doesn't "), (" and does not ", ", and does not "),
                           (" and don't ", ", and they don't "), (" and isn't ", ", and isn't "),
                           (" and aren't ", ", and aren't "), (" and never ", ", and it never "),
                           (" while ", ", while "), (", ,", ",")]

    static func normalized(_ text: String) -> String {
        Sentences.pieces(text).map { piece in
            guard !piece.isCode else { return "`" + piece.text + "`" }
            return rewrites.reduce(piece.text) {
                $0.replacingOccurrences(of: $1.0, with: $1.1, options: .caseInsensitive)
            }
        }.joined()
    }

    /// The sentence's clauses, each with the leading condition it carries, and a clause that is only code joined to
    /// the next.
    static func clauses(_ text: String) -> [(String, String?)] {
        var joined: [String] = []
        var pending: String?
        for clause in Sentences.clauses(text) {
            let lead = pending.map { $0 + ": " } ?? ""
            pending = nil
            if Sentences.prose(clause).allSatisfy({ $0 == "\u{2022}" || $0 == "*" || $0.isWhitespace }) {
                pending = lead + clause
            } else {
                joined.append(lead + clause)
            }
        }
        return (joined + (pending.map { [$0] } ?? [])).map(splitCondition)
    }

    static let conditionStarts = ["if ", "when ", "unless ", "once ", "as long as ", "in case ", "whenever ",
                                  "with ", "for ", "in ", "inside ", "within ", "on ", "without "]

    /// "If you quote it, Compose strips the quotes": the condition, and the clause after its comma.
    static func splitCondition(_ clause: String) -> (String, String?) {
        let folded = clause.folded
        guard conditionStarts.contains(where: { folded.hasPrefix($0) }) else { return (clause, nil) }
        var inCode = false
        for index in clause.indices where clause[index] == "`" || clause[index] == "," {
            if clause[index] == "`" {
                inCode.toggle()
                continue
            }
            guard !inCode else { continue }
            let rest = clause[clause.index(after: index)...].trimmed
            return rest.isEmpty ? (clause, nil) : (rest, String(clause[..<index]))
        }
        return (clause, nil)
    }
}
