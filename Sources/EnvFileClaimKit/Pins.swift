import Foundation

/// Which parser a piece of text names: `docker run`, Compose, or `format: raw`.
enum Pins {
    static let dockerRun = ["docker run", "docker create", "docker cli", "docker container run",
                            "docker container create", "plain docker", "the docker cli"]
    /// "The CLI" names `docker run` only in a turn that runs `docker run`.
    static let cli = ["the cli", "cli's", "cli parser", "the cli parser", "cli rules"]
    static let compose = ["compose", "docker compose", "docker-compose", "env_file", "env_file:", "compose's",
                          "compose.yaml", "docker-compose.yml"]
    static let raw = ["format: raw", "format raw", "raw format", "format:raw"]
    /// Phrases that put a parser aside: "unlike Compose, ...".
    static let contrasts = ["unlike", "as opposed to", "in contrast to", "compared to", "compared with", "than",
                            "instead of", "rather than", "not like", "versus", "vs"]

    static func readers(in text: String, cliIsRun: Bool = true) -> Set<EnvFileSyntax> {
        let plain = Sentences.plain(stripContrasts(text))
        var found: Set<EnvFileSyntax> = []
        if Words.containsAny(plain, raw) { found.insert(.composeRaw) }
        if Words.containsAny(plain, dockerRun) || cliIsRun && Words.containsAny(plain, cli) { found.insert(.dockerRun) }
        if Words.containsAny(plain, compose), !Words.containsAny(plain, SceneReader.notCompose),
           !found.contains(.composeRaw) {
            found.insert(.compose)
        }
        return found
    }

    /// Both parsers named, contrasts and all.
    static func namesBoth(_ text: String, cliIsRun: Bool = true) -> Bool {
        let plain = Sentences.plain(text)
        return (Words.containsAny(plain, dockerRun) || cliIsRun && Words.containsAny(plain, cli))
            && Words.containsAny(plain, compose)
    }

    /// The text without "unlike X" up to the next comma.
    static func stripContrasts(_ text: String) -> String {
        var out = Sentences.plain(text)
        for contrast in contrasts {
            while let start = Words.position(out, contrast) {
                let rest = out[start...]
                let end = rest.firstIndex(of: ",") ?? out.endIndex
                out.replaceSubrange(start..<end, with: "")
            }
        }
        return out
    }
}
