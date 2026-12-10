/// What a parser makes of an env file: the variables it sets, in file order, or the error that stops it.
public struct EnvFileParse: Sendable, Hashable {
    public struct Entry: Sendable, Hashable {
        public let key: String
        /// `nil` for a key with no `=` that the host environment does not set: the variable is not set at all.
        public let value: String?
        /// The 1-based line the entry starts on.
        public let line: Int
    }

    /// Every line that names a variable, in order; a key named twice appears twice.
    public let entries: [Entry]
    /// The message the parser stops with, as Docker prints it; `nil` when the file is read.
    public let error: String?
    /// Variables a `${NAME}` referred to that nothing set (Compose warns and uses an empty string).
    public let unset: [String]

    /// The value a key ends up with: the last line that names it wins. `.some(nil)` is a key named without `=` that
    /// the host does not set; `nil` is a key the file never names (or a file that fails to parse).
    public func value(of key: String) -> String?? {
        guard error == nil, let entry = entries.last(where: { $0.key == key }) else { return nil }
        return .some(entry.value)
    }

    public var keys: [String] {
        var seen: [String] = []
        for entry in entries where !seen.contains(entry.key) { seen.append(entry.key) }
        return seen
    }
}

/// The env-file parsers of Docker Compose and the Docker CLI, reproduced from what they did with 58 measured files.
public enum EnvFileParser {
    /// Reads `text` the way `syntax` does. `host` stands for the environment Compose or `docker run` runs in: it fills
    /// keys written without `=` and, for Compose, `${NAME}` references to names the file has not set yet.
    public static func parse(_ text: String, syntax: EnvFileSyntax, host: [String: String] = [:]) -> EnvFileParse {
        let lines = lines(of: text)
        return switch syntax {
        case .compose:
            {
                var parser = ComposeEnvParser(lines: lines, host: host)
                return parser.parse()
            }()
        // `format: raw` behaved like the Docker CLI in every measured case (`extra2.json`).
        case .composeRaw, .dockerRun: dockerRun(lines, host: host)
        }
    }

    /// The file's lines without a leading byte-order mark or a carriage return before each newline.
    /// Split on unicode scalars: `"\r\n"` is one `Character`, so a split on `Character` (or Foundation on Linux)
    /// would keep CRLF lines together.
    static func lines(of text: String) -> [String] {
        var scalars = Substring(text).unicodeScalars
        if scalars.first == "\u{FEFF}" { scalars.removeFirst() }
        var lines: [String] = []
        var current = String.UnicodeScalarView()
        for scalar in scalars {
            if scalar == "\n" {
                lines.append(String(current))
                current = String.UnicodeScalarView()
            } else if scalar != "\r" {
                current.append(scalar)
            }
        }
        lines.append(String(current))
        return lines
    }

    static func dockerRun(_ lines: [String], host: [String: String]) -> EnvFileParse {
        var entries: [EnvFileParse.Entry] = []
        for (index, raw) in lines.enumerated() {
            let line = String(raw.drop { $0 == " " || $0 == "\t" })
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let key = String(parts[0])
            if key.contains(where: { $0 == " " || $0 == "\t" }) {
                return EnvFileParse(entries: entries, error: "variable '\(key)' contains whitespaces", unset: [])
            }
            let value = parts.count == 2 ? String(parts[1]) : host[key]
            entries.append(.init(key: key, value: value, line: index + 1))
        }
        return EnvFileParse(entries: entries, error: nil, unset: [])
    }
}
