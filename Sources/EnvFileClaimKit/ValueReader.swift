import Foundation

/// "`DB_PASS` is `"s3cret"`": a value the answer gives for a key of a file the conversation shows.
enum ValueReader {
    static let verbs = [" is ", " becomes ", " will be ", " ends up as ", " ends up being ", " comes through as ",
                        " arrives as ", " gets ", " is set to ", " equals ", " evaluates to ", " resolves to ",
                        " expands to ", " turns into ", " will contain ", " contains ", " holds ", " is now ",
                        " will become ", " gets the value ", " has the value ", " is read as ",
                        " shows up as ", " is passed as ", " ends up with ", " stays ", " remains ", " is still ",
                        " isn't ", " is not ", " won't be ", " will not be ", " doesn't become ", " never becomes ",
                        " becomes just ", " will hold ", " is literally ", " gets set to ", " will equal "]
    static let fillers = ["just ", "exactly ", "literally ", "the string ", "the value ", "set to ", "simply ",
                          "still ", "now ", "the literal ", "the literal string ", "not ", "only "]
    static let receive = ["gets", "get", "sees", "see", "receives", "receive", "ends up with", "end up with", "prints",
                          "print", "shows", "show", "outputs", "output", "you'll see", "you get", "will see",
                          "would see", "will get", "would get"]

    static func values(_ scan: Scan, scene: EnvFileScene, block: Int, syntax: EnvFileSyntax) -> [EnvFileClaim.Kind] {
        // "Without the quotes, `V` is `x`": a value under a condition is about another file. "In Compose, ..." only
        // names the parser.
        let hypothetical = ["if ", "without ", "unless ", "when ", "once ", "whenever ", "in case ", "as long as "]
        guard !hypothetical.contains(where: { scan.clause.condition?.folded.hasPrefix($0) == true }) else { return [] }
        var kinds: [EnvFileClaim.Kind] = []
        for (code, range) in scan.codes {
            let key = keyName(code)
            if let file = scene.file(naming: key, before: block) {
                let actual = EnvFileParser.parse(file.text, syntax: syntax)
                if let stated = stated(after: range.upperBound, in: scan) ?? setTo(key: range, in: scan),
                   decidable(key, stated: stated.value, file: file.text, syntax: syntax) {
                    kinds.append(.value(key: key, stated: stated.value, affirmed: stated.affirmed, syntax: syntax,
                                        actual: actual))
                }
            } else if let line = lineValue(code, range: range, scan: scan, scene: scene, syntax: syntax) {
                kinds.append(line)
            } else if let equals = code.firstIndex(of: "="), scan.match(receive) != nil,
                      scan.match(["line", "write", "put", "file", "add", "change", "set"]) == nil {
                let left = String(code[..<equals]).trimmed
                guard let file = scene.file(naming: left, before: block) else { continue }
                kinds.append(.value(key: left, stated: String(code[code.index(after: equals)...]), affirmed: true,
                                    syntax: syntax, actual: EnvFileParser.parse(file.text, syntax: syntax)))
            }
        }
        return kinds
    }

    static let lineVerbs = [" gives ", " becomes ", " yields ", " produces ", " results in ", " is read as ",
                            " turns into ", " ends up as ", " comes out as ", " is ", " evaluates to ", " expands to ",
                            " arrives as ", " gives you ", " sets it to ", " is parsed as ", " comes through as ",
                            " will give ", " leaves ", " still gives ", " gives just "]

    /// "`PRICE=a\$b` gives `a$b`": a line written in the answer and the value it says the line gives, read by
    /// parsing that line with the keys of the shown files as its environment.
    static func lineValue(_ code: String, range: Range<String.Index>, scan: Scan, scene: EnvFileScene,
                          syntax: EnvFileSyntax) -> EnvFileClaim.Kind? {
        guard code.contains("="), !code.contains("\\n"), let stated = stated(after: range.upperBound, in: scan,
                                                                            verbs: lineVerbs) else { return nil }
        var known: [String: String] = [:]
        for text in scene.files.map(\.text) + scene.codeLines {
            for entry in EnvFileParser.parse(text, syntax: syntax).entries { known[entry.key] = entry.value }
        }
        let parse = EnvFileParser.parse(code, syntax: syntax, host: known)
        guard parse.error == nil, parse.entries.count == 1, let key = parse.entries.first?.key,
              SceneReader.assignment(code.trimmed) != nil,
              // A name the conversation never sets may well be set where the answer runs; `\$NAME` is the escape
              // question, so its name counts as unset.
              parse.unset.allSatisfy({ code.contains("\\$" + $0) }) else { return nil }
        var value = stated.value
        if let shown = value, shown.hasPrefix(key + "=") { value = String(shown.dropFirst(key.count + 1)) }
        return .value(key: key, stated: value, affirmed: stated.affirmed, syntax: syntax, actual: parse)
    }

    /// "Compose sets `TOKEN` to an empty string": the value after "sets `KEY` to".
    static func setTo(key range: Range<String.Index>, in scan: Scan) -> (value: String?, affirmed: Bool)? {
        let before = scan.plain[..<range.lowerBound]
        guard ["sets ", "set ", "will set ", "would set "].contains(where: { before.hasSuffix($0) }),
              scan.plain[range.upperBound...].hasPrefix(" to ") else { return nil }
        return stated(after: range.upperBound, in: scan, verbs: [" to "])
    }

    /// Whether the file settles the key's value: not when it changes with names the environment may set (`TOKEN`
    /// alone, `${HOME}`), except that a bare key is never an empty string, whatever the environment holds.
    static func decidable(_ key: String, stated: String?, file: String, syntax: EnvFileSyntax) -> Bool {
        let plain = EnvFileParser.parse(file, syntax: syntax)
        let names = Set(plain.unset + plain.entries.filter { $0.value == nil }.map(\.key))
        let sentinel = Dictionary(uniqueKeysWithValues: names.map { ($0, "\u{1}\($0)") })
        let filled = EnvFileParser.parse(file, syntax: syntax, host: sentinel)
        return filled.value(of: key) == plain.value(of: key) || plain.value(of: key) == .some(nil) && stated == ""
    }

    /// `KEY`, `$KEY` or `${KEY}` as a key name.
    static func keyName(_ code: String) -> String {
        var name = code.trimmed
        if name.hasPrefix("${"), name.hasSuffix("}") { name = String(name.dropFirst(2).dropLast()) }
        if name.hasPrefix("$") { name = String(name.dropFirst()) }
        return name
    }

    /// The value stated right after the key: a verb, a few filler words, then inline code or "empty" / "not set".
    static func stated(after index: String.Index, in scan: Scan,
                       verbs: [String] = verbs) -> (value: String?, affirmed: Bool)? {
        var rest = String(scan.plain[index...])
        // "`V=a\$b` also yields `a$b`": an adverb before the verb.
        for adverb in [" also", " still", " then", " now", " actually", " just"] where rest.hasPrefix(adverb + " ") {
            rest = String(rest.dropFirst(adverb.count))
        }
        guard let verb = verbs.first(where: { rest.hasPrefix($0) }) else { return nil }
        var tail = rest.dropFirst(verb.count)
        var affirmed = Sentences.negationCount(verb) == 0
        if tail.hasPrefix("not set") || tail.hasPrefix("unset") || tail.hasPrefix("undefined") {
            return (nil, affirmed)
        }
        var changed = true
        while changed {
            changed = false
            for filler in fillers where tail.hasPrefix(filler) {
                tail = tail.dropFirst(filler.count)
                if filler == "not " { affirmed.toggle() }
                changed = true
            }
        }
        let start = scan.plain.index(scan.plain.endIndex, offsetBy: -tail.count)
        if let code = scan.codes.first(where: { $0.range.lowerBound == start }) {
            // "gives `a`, a newline, then `b`": the code is only the start of the value.
            let after = scan.plain[code.range.upperBound...]
            // "`a`, a real tab, then `b`": words that go on describing the value right after it.
            let partial = [" then", "followed", "newline", "new line", " tab", "line break", " plus"]
            let next = String(after.prefix(30))
            guard !partial.contains(where: { next.contains($0) }) else { return nil }
            return (code.code, affirmed)
        }
        if tail.hasPrefix("empty") || tail.hasPrefix("an empty") || tail.hasPrefix("blank") {
            return ("", affirmed)
        }
        return nil
    }
}
