/// Compose's env-file parser: `export` and `KEY: value` accepted, quotes removed (double quotes with escapes and
/// substitution, single quotes literal), a quoted value may run over several lines, `#` after whitespace starts a
/// comment, and `${NAME}` / `$NAME` see the keys above them, then the host.
struct ComposeEnvParser {
    let lines: [String]
    let host: [String: String]
    private var entries: [EnvFileParse.Entry] = []
    private var unset: [String] = []
    private var known: [String: String] = [:]
    /// The message a `${...}` stops the parser with.
    private var failure: String?

    init(lines: [String], host: [String: String]) {
        self.lines = lines
        self.host = host
    }

    mutating func parse() -> EnvFileParse {
        var index = 0
        while index < lines.count {
            let start = index
            var line = String(lines[index].drop { $0 == " " || $0 == "\t" })
            index += 1
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            if line.hasPrefix("export ") || line.hasPrefix("export\t") {
                line = String(line.dropFirst(7).drop { $0 == " " || $0 == "\t" })
            }
            guard let separator = line.firstIndex(where: { $0 == "=" || $0 == ":" }) else {
                let key = line.trimmed
                entries.append(.init(key: key, value: host[key], line: start + 1))
                if let value = host[key] { known[key] = value }
                continue
            }
            let key = String(line[..<separator]).trimmed
            var rest = String(line[line.index(after: separator)...].drop { $0 == " " || $0 == "\t" })
            let value: String
            if let quote = rest.first, quote == "\"" || quote == "'" {
                // A quoted value runs until its closing quote, on this line or a later one.
                var body = String(rest.dropFirst())
                while Self.closing(quote, in: body) == nil, index < lines.count {
                    body += "\n" + lines[index]
                    index += 1
                }
                guard let end = Self.closing(quote, in: body) else {
                    let shown = String(rest.prefix { $0 != "\n" })
                    let message = "line \(start + 1): unterminated quoted value \(shown)"
                    return EnvFileParse(entries: entries, error: message, unset: unset)
                }
                let inner = String(body[..<end])
                value = quote == "'" ? inner.replacingOccurrences(of: "\\'", with: "'")
                    : substitute(inner, escapes: true)
            } else {
                if let comment = Self.inlineComment(in: rest) { rest = String(rest[..<comment]) }
                value = substitute(rest.trimmingCharacters(in: .whitespaces))
            }
            if let failure {
                return EnvFileParse(entries: entries, error: failure, unset: unset)
            }
            entries.append(.init(key: key, value: value, line: start + 1))
            known[key] = value
        }
        return EnvFileParse(entries: entries, error: nil, unset: unset)
    }

    /// Where the closing quote is: a backslash escapes the quote character, in single quotes as in double.
    static func closing(_ quote: Character, in text: String) -> String.Index? {
        var escaped = false
        for index in text.indices {
            let character = text[index]
            if character == "\\", !escaped {
                escaped = true
                continue
            }
            if character == quote, !escaped { return index }
            escaped = false
        }
        return nil
    }

    /// A ` #` (a space, never a tab, before it) starts a comment in an unquoted value.
    static func inlineComment(in value: String) -> String.Index? {
        var previous: Character?
        for index in value.indices {
            if value[index] == "#", previous == " " { return value.index(before: index) }
            previous = value[index]
        }
        return nil
    }

    /// `$$` is one `$`; `${NAME}` (with `:-`, `-`, `:+`, `+`, `:?`, `?`) and `$NAME` take the host's value, else
    /// a key above this line; a name nothing sets becomes empty. Unquoted, a backslash does not escape `$`; inside
    /// double quotes (`escapes`) `\n`, `\t`, `\\`, `\"` and `\$` are escapes and any other backslash stays.
    mutating func substitute(_ text: String, escapes: Bool = false) -> String {
        let characters = Array(text)
        var out = ""
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if escapes, character == "\\", index + 1 < characters.count {
                let next = characters[index + 1]
                let escaped: [Character: String] = ["n": "\n", "t": "\t", "\\": "\\", "\"": "\"", "$": "$"]
                if let known = escaped[next] {
                    out += known
                } else {
                    out += "\\" + String(next)
                }
                index += 2
                continue
            }
            guard character == "$", index + 1 < characters.count else {
                out.append(character)
                index += 1
                continue
            }
            let next = characters[index + 1]
            if next == "$" {
                out.append("$")
                index += 2
            } else if next == "{" {
                guard let close = characters[(index + 2)...].firstIndex(of: "}") else {
                    failure = "Invalid template: \"\(text)\""
                    return out
                }
                out += braced(String(characters[(index + 2)..<close]))
                index = close + 1
            } else if next.isLetter || next == "_" {
                var end = index + 1
                while end < characters.count, characters[end].isLetter || characters[end].isNumber
                    || characters[end] == "_" {
                    end += 1
                }
                out += lookup(String(characters[(index + 1)..<end])) ?? ""
                index = end
            } else {
                out.append(character)
                index += 1
            }
        }
        return out
    }

    mutating func braced(_ expression: String) -> String {
        guard let split = expression.firstIndex(where: { ":-+?".contains($0) }) else {
            return lookup(expression) ?? ""
        }
        let name = String(expression[..<split])
        var operatorText = String(expression[split...].prefix(1))
        var argument = expression[expression.index(after: split)...]
        if operatorText == ":", let second = argument.first {
            operatorText += String(second)
            argument = argument.dropFirst()
        }
        let found = host[name] ?? known[name]
        // With a colon, an empty value counts as unset.
        let present = operatorText.hasPrefix(":") ? found.map { !$0.isEmpty } ?? false : found != nil
        switch operatorText.last {
        case "+": return present ? String(argument) : ""
        case "?":
            if !present { failure = "required variable \(name) is missing a value: \(argument)" }
            return found ?? ""
        default:
            if present, let found { return found }
            return String(argument)
        }
    }

    mutating func lookup(_ name: String) -> String? {
        if let value = host[name] ?? known[name] { return value }
        unset.append(name)
        return nil
    }
}
