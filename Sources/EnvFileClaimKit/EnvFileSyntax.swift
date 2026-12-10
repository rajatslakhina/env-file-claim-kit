/// Which parser reads an env file. Docker Compose reads the project `.env`, a service's `env_file:` and a file passed
/// with `docker compose --env-file` with one parser; `docker run --env-file` (and `docker create`) uses the Docker
/// CLI's own, much simpler one. Measured on Docker Compose 2.32.4 and Docker Engine 27.4.0.
public enum EnvFileSyntax: String, Sendable, Hashable, CaseIterable {
    /// Compose's parser: quotes removed, inline comments after a space, `export` accepted, `${VAR}` substituted,
    /// quoted values may span lines, spaces around the value trimmed.
    case compose
    /// `env_file:` with `format: raw`: read exactly as `docker run --env-file` reads a file, in every measured case.
    case composeRaw
    /// The Docker CLI's parser for `docker run --env-file`: the value is everything after the first `=`, kept as
    /// written; a key with whitespace in it is an error.
    case dockerRun

    /// How the kit names the parser in a correction.
    var label: String {
        switch self {
        case .compose: "Compose (`.env`, `env_file:`, `docker compose --env-file`)"
        case .composeRaw: "`env_file:` with `format: raw`"
        case .dockerRun: "`docker run --env-file`"
        }
    }
}
