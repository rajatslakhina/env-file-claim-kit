/// One thing an env-file parser does or does not do, measured for each parser. A claim says the parser does it
/// (`true`) or does not; it holds when that matches what the parser did.
public enum EnvFileFact: String, Sendable, Hashable, CaseIterable {
    /// Quotes around a value are removed (`V="a b"` gives `a b`).
    case quotesRemoved
    /// ` # note` after an unquoted value is a comment and is dropped.
    case inlineComment
    /// A `#` with no space before it (`V=a#b`) starts a comment.
    case hashWithoutSpace
    /// A `#` inside quotes starts a comment.
    case hashInQuotes
    /// An `export ` prefix is accepted.
    case exportAccepted
    /// `${NAME}` or `$NAME` in a value is replaced by the variable's value.
    case substitution
    /// `${NAME}` inside single quotes is replaced.
    case singleQuoteSubstitution
    /// `${NAME}` inside double quotes is replaced.
    case doubleQuoteSubstitution
    /// `\n` inside double quotes becomes a newline.
    case doubleQuoteEscapes
    /// `\n` inside single quotes becomes a newline.
    case singleQuoteEscapes
    /// A quoted value may run over several lines.
    case multiline
    /// A key set further down the file is visible to `${NAME}` on an earlier line.
    case laterKeyVisible
    /// `\$` gives a literal `$`: for Compose only inside double quotes (unquoted, the backslash stays and `$b` is
    /// substituted), so a statement about it in general is not judged for Compose.
    case backslashEscapesDollar
    /// `$$` gives a literal `$`.
    case doubleDollar
    /// Spaces around the value (`V= hello  `) are trimmed.
    case spacesTrimmed
    /// A quote that never closes stops the parser with an error.
    case unterminatedError
    /// A key written without `=` takes the value from the environment Docker runs in.
    case bareKeyFromHost
    /// A key written without `=` is set to an empty string.
    case bareKeyEmpty
    /// The last of two lines naming the same key wins.
    case lastWins
    /// Windows line endings (CRLF) are read without a stray carriage return.
    case crlfHandled
    /// `KEY: value` (a colon instead of `=`) is accepted.
    case colonSeparator
    /// Spaces around `=` (`KEY = value`) are accepted.
    case spaceAroundEquals
    /// `docker run --env-file` and Compose read a file the same way.
    case sameParser

    /// What the parser does; `nil` where it was not measured or depends on more than the line.
    public func truth(for syntax: EnvFileSyntax) -> Bool? {
        // `format: raw` read every measured line exactly as `docker run --env-file` did.
        let syntax = syntax == .composeRaw ? .dockerRun : syntax
        if self == .backslashEscapesDollar, syntax == .compose { return nil }
        return switch (self, syntax) {
        case (.hashWithoutSpace, _), (.hashInQuotes, _), (.singleQuoteSubstitution, _), (.singleQuoteEscapes, _),
             (.laterKeyVisible, _), (.backslashEscapesDollar, _), (.bareKeyEmpty, _), (.sameParser, _):
            false
        case (.bareKeyFromHost, .compose), (.bareKeyFromHost, .dockerRun), (.lastWins, .compose),
             (.lastWins, .dockerRun), (.crlfHandled, .compose), (.crlfHandled, .dockerRun):
            true
        case (_, .compose):
            true
        case (.spaceAroundEquals, .dockerRun):
            nil
        default:
            false
        }
    }
}
