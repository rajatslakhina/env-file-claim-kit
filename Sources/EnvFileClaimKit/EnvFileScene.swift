import Foundation

/// An env file the conversation shows: its text, and where it sits.
public struct ShownEnvFile: Sendable, Hashable {
    public let text: String
    /// The file is in the answer (not the question or an earlier turn).
    public let inAnswer: Bool
    /// The index of its block among the answer's blocks; `-1` for the question's files.
    let block: Int
}

/// What the conversation shows that an env-file claim is read against: whether the turn is about Docker env files
/// at all, which parser it speaks of, and the env files it shows.
public struct EnvFileScene: Sendable, Hashable {
    /// The conversation is about Docker env files.
    public internal(set) var aboutEnvFiles = false
    /// This turn (its answer or question) is about Docker env files itself, not only an earlier turn.
    public internal(set) var ownMarker = false
    /// The parsers the turn names; one of them reads a claim that names none.
    public internal(set) var readers: Set<EnvFileSyntax> = []
    /// The turn also speaks of another tool that reads `.env` files (Node `dotenv`, direnv, systemd...): only a
    /// clause that names Docker's parser is read.
    public internal(set) var foreign = false
    /// The env files shown, the question's first.
    public internal(set) var files: [ShownEnvFile] = []
    /// `KEY=value` lines written as inline code anywhere in the turn: a line the answer reads may refer to them.
    var codeLines: [String] = []
    /// The question's prose, folded: a sentence of the answer may lean on it.
    var question = ""
    /// Problems in the answer's own env files, for the one parser the turn names.
    var answerProblems: [EnvFileProblemFinding] = []

    public init() {}

    /// The file a sentence in answer block `block` most likely means, among those that name `key`: the last one
    /// shown in the answer above it, else the question's last.
    func file(naming key: String, before block: Int) -> ShownEnvFile? {
        let answer = files.filter { $0.inAnswer && $0.block < block }.reversed()
        let question = files.filter { !$0.inAnswer }.reversed()
        return (Array(answer) + Array(question)).first { file in
            EnvFileParser.parse(file.text, syntax: .dockerRun).keys.contains(key)
                || EnvFileParser.parse(file.text, syntax: .compose).keys.contains(key)
        }
    }
}

enum SceneReader {
    static let envWords = [".env", "env_file", "env_file:", "--env-file", "env file", "env-file", "envfile",
                           "env files", "vars.env", "dotenv file"]
    static let dockerWords = ["docker", "compose", "container", "containers"]
    static let notCompose = ["jetpack compose", "compose multiplatform", "composable", "@composable", "compose ui",
                             "kotlin compose", "compose a message", "compose an email", "no compose",
                             "without compose", "not using compose", "no docker", "without docker", "not docker",
                             "not using docker"]
    static let foreignWords = ["dotenv", "python-dotenv", "load_dotenv", "dotenv-expand", "godotenv", "vite",
                               "import.meta.env", "next.js", "nextjs", "next.config", "create react app",
                               "react_app_", "direnv", ".envrc", "systemd", "environmentfile", "kubectl",
                               "configmap", "kubernetes", "xcconfig", "xcode", "laravel", "django", "fastlane",
                               "heroku", "github_env", "github actions", "set -a", "source .env", "process.env",
                               "os.environ", "os.getenv", "rails", "symfony", "dotenv gem", "phpdotenv", "flask",
                               "spring boot", "vercel", "netlify", "env.local", ".env.local", "pydantic"]
    static let plainInfos: Set<String> = ["", "env", "dotenv", ".env", "ini", "properties", "conf", "text",
                                          "plaintext", "txt", "plain", "config", "cfg"]
    static let warnings = ["don't", "do not", "wrong", "broken", "instead of", "avoid", "won't work", "will not work",
                           "fails", "bad", "incorrect", "before:", "not like this", "breaks", "problem", "error",
                           "the issue", "your file", "you have", "currently", "here's what", "what you have",
                           "never", "trap", "gotcha", "mistake", "caution", "careful", "beware", "would be read",
                           "this is read", "is read as", "gives you", "for example", "e.g.", "such as",
                           "suppose", "say you", "if your", "if you write", "if you have", "with a file", "given",
                           "originally"]

    static func read(answer: String, context: String, earlier: EnvFileScene?) -> EnvFileScene {
        var scene = EnvFileScene()
        let answerBlocks = AnswerBlocks.split(answer)
        let contextBlocks = AnswerBlocks.split(context)
        let contextFiles = contextBlocks.filter(isEnvFile).map {
            ShownEnvFile(text: $0.text, inAnswer: false, block: -1)
        }
        let answerFiles = answerBlocks.enumerated().filter { isEnvFile($0.element) }
            .map { ShownEnvFile(text: $0.element.text, inAnswer: true, block: $0.offset) }
        let folded = Sentences.plain(answer + "\n" + context)
        let docker = Words.containsAny(folded, dockerWords)
            && !(Words.containsAny(folded, notCompose) && !Words.containsAny(folded, ["docker"]))
        let env = Words.containsAny(folded, envWords) || hasEnvFileName(folded)
            || !(contextFiles + answerFiles).isEmpty
        scene.ownMarker = docker && env
        scene.aboutEnvFiles = earlier?.aboutEnvFiles == true || scene.ownMarker
        scene.foreign = Words.containsAny(folded, foreignWords)
        scene.readers = Pins.readers(in: answer + "\n" + context, cliIsRun: false)
        if scene.readers.isEmpty, scene.ownMarker, Words.containsAny(folded, [".env", "env_file"]) {
            scene.readers = [.compose]
        }
        if !scene.ownMarker, let earlier { scene.readers = earlier.readers }
        scene.codeLines = (answerBlocks + contextBlocks).filter { $0.kind == .prose }
            .flatMap { Sentences.codeSpans($0.text) }.filter { assignment($0.trimmed) != nil }
        scene.question = contextBlocks.filter { $0.kind == .prose }.map(\.text).joined(separator: " ")
        let shown = contextFiles + answerFiles
        scene.files = shown.isEmpty ? earlier?.files.map { ShownEnvFile(text: $0.text, inAnswer: false, block: -1) }
            ?? [] : shown
        if !scene.foreign {
            let quoted = Set(contextFiles.map(\.text))
            for file in answerFiles where !quoted.contains(file.text) && !warned(answerBlocks, before: file.block)
                && !isOutput(answerBlocks, before: file.block) {
                // The prose just above the file may name its parser ("For `docker run --env-file`, write:").
                let lead = lead(answerBlocks, before: file.block).map { Pins.readers(in: $0) } ?? []
                let readers = lead.count == 1 ? lead : scene.readers
                guard readers.count == 1, let syntax = readers.first else { continue }
                scene.answerProblems += ProblemReader.problems(file.text, syntax: syntax)
            }
        }
        return scene
    }

    /// A word that names a file ending in `.env` (`prod.env`, `app.env`).
    static func hasEnvFileName(_ text: String) -> Bool {
        text.split { $0.isWhitespace || "`'\"(),:;".contains($0) }.contains { word in
            word.count > 4 && word.hasSuffix(".env")
        }
    }

    /// The last two lines of prose just above a block.
    static func lead(_ blocks: [AnswerBlock], before index: Int) -> String? {
        guard index > 0, blocks[index - 1].kind == .prose else { return nil }
        return blocks[index - 1].lines.filter { !$0.trimmed.isEmpty }.suffix(2).joined(separator: " ")
    }

    static let outputs = ["prints", "print", "you'll see", "you will see", "you get", "output", "outputs", "shows",
                          "show", "env shows", "the container sees", "the container gets", "result", "results",
                          "returns", "comes out", "inside the container", "ends up with", "displays"]

    /// The prose just above a block presents it as a command's output (`env` inside the container), not a file.
    static func isOutput(_ blocks: [AnswerBlock], before index: Int) -> Bool {
        lead(blocks, before: index).map { Words.containsAny(Sentences.plain($0), outputs) } ?? false
    }

    /// The prose just above a block presents it as what not to do, or as the file under discussion.
    static func warned(_ blocks: [AnswerBlock], before index: Int) -> Bool {
        lead(blocks, before: index).map { Words.containsAny(Sentences.plain($0), warnings) } ?? false
    }

    /// A fenced block whose lines are env-file lines: `KEY=value`, `export KEY=value`, comments, and the rest of a
    /// quoted value that runs over lines.
    static func isEnvFile(_ block: AnswerBlock) -> Bool {
        guard case let .code(info) = block.kind else { return false }
        let language = info.split(separator: " ").first.map(String.init) ?? ""
        guard plainInfos.contains(language) else { return false }
        var assignments = 0
        var open: Character?
        for line in block.lines {
            let trimmed = line.trimmed
            if let quote = open {
                if trimmed.contains(quote) { open = nil }
                continue
            }
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            guard let value = assignment(trimmed) else {
                if isBareKey(trimmed) { continue }
                return false
            }
            assignments += 1
            if let first = value.first, "\"'".contains(first), value.dropFirst().filter({ $0 == first }).isEmpty {
                open = first
            }
        }
        return assignments > 0
    }

    /// The value part of `KEY=value` or `export KEY=value`; `nil` for any other line.
    static func assignment(_ line: String) -> Substring? {
        var body = Substring(line)
        if body.hasPrefix("export ") { body = body.dropFirst(7).drop { $0 == " " } }
        guard let equals = body.firstIndex(of: "=") else { return nil }
        let key = body[..<equals].trimmingCharacters(in: .whitespaces)
        guard let first = key.first, first.isLetter || first == "_",
              key.allSatisfy({ $0.isLetter || $0.isNumber || "_.-".contains($0) }) else { return nil }
        return body[body.index(after: equals)...].drop { $0 == " " }
    }

    static func isBareKey(_ line: String) -> Bool {
        guard let first = line.first, first.isUppercase || first == "_" else { return false }
        return line.allSatisfy { $0.isUppercase || $0.isNumber || $0 == "_" }
    }
}
