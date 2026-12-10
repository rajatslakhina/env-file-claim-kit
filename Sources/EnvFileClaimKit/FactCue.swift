/// The words that put a clause on one fact, and the words that say the parser does it or not.
struct FactCue: Sendable {
    let fact: EnvFileFact
    /// One of these must occur (inline code counts) for the clause to be about the fact.
    let subjects: [String]
    /// Each group needs one of its phrases as well.
    var alsoNeeds: [[String]] = []
    /// Phrases saying the parser does it; a negation just before one turns it.
    let does: [String]
    /// Phrases saying it does not, or keeps the text as written.
    let keeps: [String]
    /// Phrases that settle the claim as "does it" whatever else the clause says.
    var settledDoes: [String] = []
    /// Phrases that settle it as "does not".
    var settledKeeps: [String] = []
    /// A clause with any of these is about something else (a shell, a script, the compose file).
    var elsewhere: [String] = []
    /// Facts this cue silences when both match: the narrower fact speaks.
    var silences: [EnvFileFact] = []
}

enum Cue {
    static let quotes = ["quote", "quotes", "quoted", "quotation mark", "quotation marks", "quote marks", "quoting",
                         "double quotes", "single quotes", "double-quoted", "single-quoted", "double quote",
                         "single quote", "double-quote", "single-quote", "quote characters", "quote character"]
    static let single = ["single quote", "single quotes", "single-quoted", "single-quote", "single quoted",
                         "single-quoting"]
    static let double = ["double quote", "double quotes", "double-quoted", "double-quote", "double quoted",
                         "double-quoting"]
    static let keep = ["kept", "keep", "keeps", "keeping", "preserve", "preserves", "preserved", "part of the value",
                       "included in", "is included", "are included", "literal", "literally", "as-is", "as is",
                       "verbatim", "end up in",
                       "ends up in", "stay", "stays", "remain", "remains", "left in", "left alone", "passed through",
                       "pass through", "passes through", "untouched", "unchanged", "as written", "taken literally",
                       "treated literally", "character for character", "become part", "becomes part", "show up",
                       "shows up", "end up", "ends up", "retained", "retains", "survive", "survives", "intact"]
    static let strip = ["strip", "strips", "stripped", "stripping", "remove", "removes", "removed", "removing", "drop",
                        "drops", "dropped", "unwrap", "unwraps", "unwrapped", "discard", "discards", "discarded",
                        "trim", "trims", "trimmed", "peel", "peels", "peeled", "taken off", "removal"]
    static let accept = ["accept", "accepts", "accepted", "support", "supports", "supported", "allow", "allows",
                         "allowed", "work", "works", "fine", "handles", "handle", "handled", "understands",
                         "understand", "tolerate", "tolerates", "tolerated", "valid", "parsed", "parses", "okay",
                         "recognized", "recognised", "recognizes", "recognises"]
    static let reject = ["error", "errors", "fail", "fails", "failed", "reject", "rejects", "rejected", "refuse",
                         "refuses", "refused", "invalid", "break", "breaks", "broken", "choke", "chokes", "complain",
                         "complains", "contains whitespaces", "unsupported", "stops", "abort", "aborts"]
    static let substitutionSubjects = ["${", "variable substitution", "variable expansion", "interpolation",
                                       "substitution", "expansion", "references", "reference", "referencing",
                                       "refer to", "other variables", "another variable", "other keys",
                                       "another key", "variables inside", "nested variable", "nested variables",
                                       "interpolate", "interpolated", "expand", "expands", "expanded",
                                       "substitute", "substitutes", "substituted"]
    static let substitute = ["expand", "expands", "expanded", "expanding", "substitute", "substitutes",
                             "substituted", "substituting", "interpolate", "interpolates", "interpolated",
                             "interpolating", "resolve", "resolves", "resolved", "replaced", "replace", "replaces",
                             "filled in", "evaluated", "evaluates", "supports", "supported", "works", "work",
                             "can reference", "can refer", "can use", "applies", "applied", "performs",
                             "does substitution", "does interpolation", "gets substituted", "gets expanded"]
    static let elsewhere = ["shell", "bash", "zsh", "terminal", "command line", "compose file", "compose.yaml",
                            "compose.yml", "docker-compose.yml", "docker-compose.yaml", "yaml file", "dockerfile",
                            "script", "scripts", "entrypoint", "process.env", "os.environ", "image:", "compose parses",
                            "parses the file", "build arg", "build args", "args:", "build-arg", "--build-arg"]
    /// Other things that read a value: a clause about one of them says nothing about env files.
    static let otherReaders = ["shell", "bash", "zsh", "powershell", "pwsh", "cmd.exe", "dockerfile", "yaml strips",
                               "yaml scalar", "in yaml", "yaml parser", "yaml string", "the yaml", "yaml removes",
                               "yaml keeps", "compose.yaml", "compose.yml", "docker-compose.yml", "compose file",
                               "docker compose config", "command line", "terminal", "env instruction", "-e flag",
                               "--env flag", "python", "node", "javascript"]
    /// Code that is another reader's input: `-e NAME=...`, `--env NAME=...`, a Dockerfile `ENV`.
    static let otherReaderCode = ["-e ", "--env ", "ENV ", "docker run -e"]

    /// A `${NAME}` claim must be about a value in an env file, not the compose file's own substitution.
    static let valueContext = ["value", "values", "in the file", "the file", "env file", "env files", ".env",
                               "env_file", "--env-file", "line", "lines", "key", "keys", "another variable",
                               "other variables", "earlier", "above", "file", "quotes", "quoted"]
}
