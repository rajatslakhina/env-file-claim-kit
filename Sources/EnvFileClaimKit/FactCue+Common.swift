extension FactCue {
    /// The broad facts: narrower cues silence them when both match.
    static let broad: [FactCue] = [
        FactCue(fact: .quotesRemoved, subjects: Cue.quotes, does: Cue.strip,
                keeps: Cue.keep + ["literal quote", "literal quotes"],
                settledDoes: ["without the quotes", "without quotes", "minus the quotes", "without its quotes",
                              "quotes are stripped", "quotes are removed", "quotes are dropped",
                              "unquotes", "unquoted value", "without surrounding quotes"],
                settledKeeps: ["with the quotes", "including the quotes", "quotes included", "quotes and all",
                               "literal quote characters", "quote characters included", "with quotes"],
                // What sits inside the quotes, or a value still being read to its closing quote, is another fact.
                elsewhere: ["in single quotes", "in double quotes", "inside single quotes", "inside double quotes",
                            "inside quotes", "within quotes", "in quotes", "inside the quotes", "within the quotes",
                            "within single quotes", "within double quotes", "between quotes", "between the quotes",
                            "closing quote", "keeps reading", "until it finds", "opening quote", "unterminated",
                            "unclosed", "never closes"]),
        FactCue(fact: .substitution, subjects: Cue.substitutionSubjects, alsoNeeds: [Cue.valueContext],
                does: Cue.substitute,
                keeps: Cue.keep + ["passed literally", "no substitution", "no interpolation", "no expansion"],
                settledKeeps: ["no substitution", "no interpolation", "no variable expansion", "no expansion",
                               "doesn't expand", "does not expand", "won't expand", "doesn't interpolate",
                               "does not interpolate", "doesn't substitute", "does not substitute"],
                elsewhere: Cue.elsewhere)
    ]

    static let all = table + broad

    /// Words for "further down the file" and "above it", for `${NAME}` order.
    static let later = ["later", "further down", "below", "defined after", "comes after", "after the line",
                        "lower in the file", "later in the file", "later line", "later lines", "after it",
                        "afterwards", "subsequent", "subsequently"]
    static let earlier = ["earlier", "above", "before it", "before the line", "previous", "preceding", "already",
                          "higher up", "defined first", "beforehand", "before that line", "before they"]
    static let visible = ["visible", "available", "resolved", "resolve", "resolves", "expanded", "substituted",
                          "see", "sees", "seen", "picked up", "works", "work", "reference", "refer", "use"]
    static let order = ["only", "must", "need", "needs", "has to", "have to", "order matters", "order is important",
                        "in order", "top to bottom", "top-to-bottom", "sequential", "sequentially"]

    /// A key written without `=`.
    static let bareKey = ["without =", "without an =", "without a value", "no value", "no =", "just the name",
                          "only the name", "just the key", "only the key", "bare key", "bare name", "key alone",
                          "name alone", "without the equals", "no equals", "without an equals", "variable name alone",
                          "name only", "without any value", "nothing but the name", "without `=`", "no `=`",
                          "just the variable name", "only the variable name", "with no value", "with no =",
                          "with no `=`", "without the =", "without the `=`", "bare line", "a bare",
                          "bare entry", "bare variable", "name on its own", "key on its own"]
    static let fromHost = ["host", "shell", "from the environment", "inherit", "inherits", "inherited",
                           "passed through", "taken from", "takes", "copied from", "picked up from", "pulls",
                           "reads from", "forwarded", "forwards", "the environment", "your environment",
                           "the caller", "the calling environment", "current environment", "machine"]
    static let empty = ["empty", "empty string", "blank", "set to nothing", "an empty"]

    static let same = ["identical", "the same way", "same rules", "same syntax", "same format", "same parser",
                       "compatible", "interchangeable", "work the same", "works the same", "behave the same",
                       "behaves the same", "read the same", "reads the same", "parse it the same", "same behavior",
                       "same behaviour", "the same as compose", "the same as docker run", "same as compose"]
    static let different = ["different", "differ", "differs", "differently", "own parser", "separate parser",
                            "simpler parser", "another parser", "different parser", "different rules",
                            "inconsistent", "incompatible", "diverge", "diverges", "not interchangeable"]
}
