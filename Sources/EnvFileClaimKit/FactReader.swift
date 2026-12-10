import Foundation

/// Reads which facts a clause states and whether it says the parser does each one.
enum FactReader {
    struct Statement: Hashable {
        let fact: EnvFileFact
        let says: Bool
    }

    static let pronouns = ["them", "they", "those", "these", "it", "inside them", "in them", "within them"]

    static func statements(_ scan: Scan, condition: String?, sentence: String = "",
                           question: String = "") -> [Statement] {
        let around = Sentences.plain(condition ?? "")
        let elsewhere = scan.match(Cue.otherReaders) != nil || Words.containsAny(around, Cue.otherReaders)
            || scan.codes.contains { code, _ in
                Cue.otherReaderCode.contains { code.hasPrefix($0) } && !code.contains(".env")
            }
        // A key without `=` takes its value from the shell: the one fact that names the shell itself.
        guard !elsewhere else { return bareKey(scan, around, question: question) }
        // A clause that points back ("Compose still substitutes `${A}` inside them") takes its quotes from the
        // sentence.
        let wider = Words.containsAny(scan.plain, pronouns) ? around + " " + Sentences.plain(sentence) : around
        var matched = FactCue.all.filter { cue in
            about(cue.subjects, scan, around)
                && cue.alsoNeeds.allSatisfy { about($0, scan, wider) || quoted($0, scan, condition) }
                && scan.match(cue.elsewhere) == nil
        }
        // A code span with a `#` inside quotes (`V="a # b"`) or right after a character (`V=a#b`) puts the clause on
        // that narrower fact.
        for (fact, shown) in [(EnvFileFact.hashInQuotes, hashQuotedInCode(scan)),
                              (.hashWithoutSpace, hashGluedInCode(scan))] where shown {
            if let cue = FactCue.all.first(where: { $0.fact == fact }), !matched.contains(where: { $0.fact == fact }) {
                matched.append(cue)
            }
        }
        let silenced = Set(matched.flatMap(\.silences))
        matched.removeAll { silenced.contains($0.fact) }
        var found = matched.compactMap { cue in
            says(cue, scan).map { Statement(fact: cue.fact, says: $0) }
        }
        found += order(scan, around + " " + Sentences.plain(sentence)) + bareKey(scan, around, question: question)
        return found
    }

    /// One of the phrases occurs in the clause (code counts) or in its leading condition. A phrase that starts with
    /// a symbol (`${`, `\n`, `#`) counts anywhere, inside a longer code span too.
    static func about(_ phrases: [String], _ scan: Scan, _ around: String) -> Bool {
        scan.match(phrases, code: true) != nil || Words.containsAny(around, phrases)
            || phrases.contains { phrase in
                phrase.first.map { !$0.isLetter && !$0.isNumber } == true
                    && (scan.plain.contains(phrase) || around.contains(phrase))
            }
    }

    static func hashGluedInCode(_ scan: Scan) -> Bool {
        scan.codes.contains { code, _ in
            guard let equals = code.firstIndex(of: "="), let hash = code[equals...].firstIndex(of: "#"),
                  hash > code.index(after: equals) else { return false }
            return !" \t\"'".contains(code[code.index(before: hash)])
        }
    }

    static func hashQuotedInCode(_ scan: Scan) -> Bool {
        scan.codes.contains { code, _ in
            for quote in ["\"", "'"] {
                let parts = code.components(separatedBy: quote)
                if parts.count >= 3, parts[1].contains("#") { return true }
            }
            return false
        }
    }

    /// The clause's code shows a value in the quotes the group names: `V='${A}'` is about single quotes.
    static func quoted(_ group: [String], _ scan: Scan, _ condition: String?) -> Bool {
        let mark: Character = group == Cue.single ? "'" : group == Cue.double ? "\"" : " "
        guard mark != " " else { return false }
        return (scan.codes.map(\.code) + Sentences.codeSpans(condition ?? "")).contains { code in
            code.contains("=\(mark)") || code.contains(": \(mark)") || (code.first == mark && code.last == mark)
        }
    }

    /// Where the clause names the subject: a polarity word inside it ("inline comments") is part of the name.
    static func subjectRanges(_ cue: FactCue, _ scan: Scan) -> [Range<String.Index>] {
        cue.subjects.flatMap { phrase in
            var ranges: [Range<String.Index>] = []
            var start = scan.plain.startIndex
            while start < scan.plain.endIndex,
                  let range = scan.plain.range(of: phrase, range: start..<scan.plain.endIndex) {
                ranges.append(range)
                start = scan.plain.index(after: range.lowerBound)
            }
            return ranges
        }
    }

    static func says(_ cue: FactCue, _ scan: Scan) -> Bool? {
        let settledDoes = scan.match(cue.settledDoes) != nil
        let settledKeeps = scan.match(cue.settledKeeps) != nil
        if settledDoes != settledKeeps { return settledDoes }
        if settledDoes { return nil }
        let names = subjectRanges(cue, scan)
        func found(_ phrases: [String]) -> (position: String.Index, phrase: String)? {
            phrases.compactMap { phrase -> (String.Index, String)? in
                guard let position = scan.position(of: phrase),
                      !names.contains(where: { $0.contains(position) && $0.lowerBound != position }) else {
                    return nil
                }
                return (position, phrase)
            }.min { $0.0 < $1.0 }
        }
        let does = found(cue.does)
        let keeps = found(cue.keeps)
        guard (does == nil) != (keeps == nil), let hit = does ?? keeps else { return nil }
        // A negation inside the subject's own words ("a `#` with no space before it") says nothing about the parser.
        let named = (cue.subjects + cue.alsoNeeds.flatMap(\.self)).filter { scan.position(of: $0) != nil }
        let ignoring = named.map(Sentences.negationCount).max() ?? 0
        guard !scan.hypothetical(before: hit.position),
              let turned = scan.turned(at: hit.position, words: hit.phrase, ignoring: ignoring) else { return nil }
        return (does != nil) != turned
    }

    /// `${NAME}` and file order: a key further down is never visible to an earlier line.
    static func order(_ scan: Scan, _ around: String) -> [Statement] {
        guard about(Cue.substitutionSubjects + ["$"], scan, around), scan.match(Cue.elsewhere) == nil else { return [] }
        if let later = scan.match(FactCue.later) {
            if scan.match(FactCue.empty + ["unset", "not set"]) != nil {
                return [Statement(fact: .laterKeyVisible, says: false)]
            }
            if let hit = scan.match(FactCue.visible), !scan.hypothetical(before: hit.position),
               let turned = scan.turned(at: hit.position, words: hit.phrase) {
                // "An earlier key is visible to a later line" names the key first: the later word is the line's.
                let earlierKey = scan.match(FactCue.earlier).map { $0.position < later.position } ?? false
                return [Statement(fact: .laterKeyVisible, says: earlierKey ? turned : !turned)]
            }
            return []
        }
        if scan.match(FactCue.earlier) != nil, scan.match(FactCue.order) != nil {
            return [Statement(fact: .laterKeyVisible, says: false)]
        }
        return []
    }

    /// A key written without `=`: it takes the value from the environment Docker runs in, never an empty string.
    static func bareKey(_ scan: Scan, _ around: String, question: String = "") -> [Statement] {
        // The question may name the bare key ("a bare line `TOKEN`") and the answer the key alone.
        guard about(FactCue.bareKey, scan, around) || namesBareKey(scan)
            && Words.containsAny(Sentences.plain(question), FactCue.bareKey) else { return [] }
        // A build arg without a value is ComposeBuildClaimKit's.
        guard scan.match(["arg", "args", "args:", "build arg", "build args", "argument", "arguments", "build-arg",
                          "--build-arg"], code: true) == nil else { return [] }
        var found: [Statement] = []
        if let hit = scan.match(FactCue.fromHost), !scan.hypothetical(before: hit.position),
           let turned = scan.turned(at: hit.position, words: hit.phrase) {
            found.append(Statement(fact: .bareKeyFromHost, says: !turned))
        }
        if let hit = scan.match(FactCue.empty), !scan.hypothetical(before: hit.position),
           let turned = scan.turned(at: hit.position, words: hit.phrase) {
            found.append(Statement(fact: .bareKeyEmpty, says: !turned))
        }
        return found
    }

    /// The clause names a key alone (`TOKEN`) and shows no `KEY=value` line.
    static func namesBareKey(_ scan: Scan) -> Bool {
        let codes = scan.codes.map(\.code)
        return !codes.contains { $0.contains("=") } && codes.contains { code in
            code.first.map { $0.isLetter || $0 == "_" } == true
                && code.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
        }
    }

    /// The clause compares `docker run --env-file` with Compose: the same parser, or a different one.
    static func sameParser(_ scan: Scan) -> Statement? {
        if let hit = scan.match(FactCue.different), let turned = scan.turned(at: hit.position, words: hit.phrase) {
            return Statement(fact: .sameParser, says: turned)
        }
        if let hit = scan.match(FactCue.same), !scan.hypothetical(before: hit.position),
           let turned = scan.turned(at: hit.position, words: hit.phrase) {
            return Statement(fact: .sameParser, says: !turned)
        }
        return nil
    }
}
