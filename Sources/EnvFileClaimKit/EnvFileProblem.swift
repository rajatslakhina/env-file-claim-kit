/// What is wrong with a line of an env file the answer shows, for the parser that will read it.
public enum EnvFileProblem: String, Sendable, Hashable, CaseIterable {
    /// The parser stops on the file: `export` or a space in a key for `docker run`, a quote that never closes for
    /// Compose.
    case fileRejected
    /// `docker run --env-file` (and `format: raw`) keeps quotes as part of the value.
    case quotesKept
    /// `docker run --env-file` keeps ` # note` as part of the value.
    case commentKept
    /// `docker run --env-file` passes `${NAME}` through as text.
    case referenceKept
    /// Compose: `\$` does not escape the dollar; the name after it is substituted.
    case backslashDollar
    /// Compose: `${NAME}` names a key set further down the file, which is not visible yet.
    case laterReference
}

public struct EnvFileProblemFinding: Sendable, Hashable {
    public let problem: EnvFileProblem
    public let syntax: EnvFileSyntax
    /// The key, or the parser's message.
    public let detail: String
    /// The 1-based line of the file.
    public let line: Int

    public var isCaution: Bool {
        problem != .fileRejected
    }
}

enum ProblemReader {
    /// The problems `syntax` has with a file.
    static func problems(_ text: String, syntax: EnvFileSyntax) -> [EnvFileProblemFinding] {
        let parse = EnvFileParser.parse(text, syntax: syntax)
        if let error = parse.error {
            return [EnvFileProblemFinding(problem: .fileRejected, syntax: syntax, detail: error, line: 0)]
        }
        switch syntax {
        case .dockerRun, .composeRaw:
            return parse.entries.compactMap { entry in
                dockerRun(entry.value).map { EnvFileProblemFinding(problem: $0, syntax: syntax, detail: entry.key,
                                                                   line: entry.line) }
            }
        case .compose:
            let lines = EnvFileParser.lines(of: text)
            var found: [EnvFileProblemFinding] = []
            for entry in parse.entries
                where lines[entry.line - 1].contains("\\$") && !isQuoted(lines[entry.line - 1]) {
                found.append(EnvFileProblemFinding(problem: .backslashDollar, syntax: syntax, detail: entry.key,
                                                   line: entry.line))
            }
            var seen: Set<String> = []
            for name in parse.unset where seen.insert(name).inserted {
                guard let defined = parse.entries.first(where: { $0.key == name })?.line,
                      let user = parse.entries.first(where: { $0.line < defined && lines[$0.line - 1].contains(name) })
                else { continue }
                found.append(EnvFileProblemFinding(problem: .laterReference, syntax: syntax, detail: name,
                                                   line: user.line))
            }
            return found
        }
    }

    /// What `docker run --env-file` keeps that the writer most likely meant it to remove.
    static func dockerRun(_ value: String?) -> EnvFileProblem? {
        guard let value else { return nil }
        if value.count > 1, let first = value.first, "\"'".contains(first), value.last == first { return .quotesKept }
        if value.contains(" #") { return .commentKept }
        return value.contains("${") ? .referenceKept : nil
    }

    /// Inside double quotes `\$` is an escape; inside single quotes nothing is substituted.
    static func isQuoted(_ line: String) -> Bool {
        guard let equals = line.firstIndex(of: "=") else { return false }
        guard let first = line[line.index(after: equals)...].trimmed.first else { return false }
        return "\"'".contains(first)
    }
}
