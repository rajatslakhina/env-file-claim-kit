# Env-file line syntax: measured facts

Measured on 2026-12-10 with Docker Compose 2.32.4 and Docker Engine 27.4.0 (colima, macOS), image `alpine:3.20`.
Every case wrote the same bytes to a file, ran a real container and read its environment with `env -0`. The
host environment was cleared except where a case set a variable. Raw results: `readers.json`, `extra.json`.

## Two parsers, three ways in

**Compose's parser** reads all three of these. The project `.env` and `env_file:` agreed on every case; `docker compose --env-file` was run on one file (`extra.json`, `compose-env-file-flag`) and matched them:

- the project `.env` file (read for `${VAR}` substitution in the compose file),
- a file named under a service's `env_file:` (its values go into the container),
- a file passed with `docker compose --env-file other.env` (replaces the project `.env`).

**The Docker CLI's parser** reads `docker run --env-file vars.env` (also `docker create --env-file`). It is a
different, much simpler parser.

`env_file:` with `format: raw` (long syntax: `- path: vars.env` / `format: raw`) skips Compose's processing:
quotes, `${A}` and `# note` are all kept literally, like the Docker CLI.

## How each parser reads a line

| Line in the file | Compose (`.env`, `env_file:`, `--env-file`) | `docker run --env-file` |
| --- | --- | --- |
| `V=hello` | `hello` | `hello` |
| `V="hello world"` | `hello world` (quotes removed) | `"hello world"` (quotes kept as part of the value) |
| `V='hello world'` | `hello world` (quotes removed) | `'hello world'` (quotes kept) |
| `V=hello world` (unquoted, space inside) | `hello world` | `hello world` |
| `V=hello # note` (space before `#`) | `hello` (inline comment removed) | `hello # note` (no inline comments) |
| `V=hello  # note` (two spaces) | `hello` | `hello  # note` |
| `V=hello#note` (no space before `#`) | `hello#note` | `hello#note` |
| `V=hello<TAB># note` (tab before `#`) | `hello<TAB># note` (a tab does not start a comment) | same |
| `V=#hello` (`#` first in the value) | `#hello` (not a comment) | `#hello` |
| `V="hello # note"` / `V='hello # note'` | `hello # note` (a `#` inside quotes is kept) | quotes and all kept |
| `V="hello" # note` / `V='hello' # note` | `hello` | `"hello" # note` |
| `V="a\nb"` | `a`, newline, `b` (escape processed) | `"a\nb"` literally |
| `V="a\tb"`, `V="a\\b"`, `V="say \"hi\""` | tab / one backslash / `say "hi"` | all literal, quotes kept |
| `V='a\nb'` | `a\nb` literally (single quotes: no escapes) | `'a\nb'` |
| `V=a\nb` (unquoted) | `a\nb` literally | `a\nb` |
| `V='"x"'` / `V="'x'"` | `"x"` / `'x'` (the outer quotes go) | both quote pairs kept |
| `V="hello"world` | `hello` (text after the closing quote dropped) | `"hello"world` |
| `export V=hello` | `V=hello` (`export ` prefix accepted) | **error**: `variable 'export V' contains whitespaces` (exit 125) |
| `export V` (host has `V`) | takes the host's `V` | **error** |
| `V: hello` (YAML-style colon) | `V=hello` | **error**: `variable 'V: hello' contains whitespaces` |
| `V =hello` (space before `=`) | `V=hello` | **error**: `variable 'V ' contains whitespaces` |
| `V= hello` (space after `=`) | `hello` (leading space trimmed) | ` hello` (leading space kept) |
| `V=hello   ` (trailing spaces) | `hello` (trimmed) | `hello   ` (kept) |
| `   V=hello` (indented line) | `V=hello` | `V=hello` |
| `V=` | empty string, `V` is set | empty string, `V` is set |
| `V=""` | empty string | `""` (two quote characters) |
| `V` (no `=`), host has `V=fromhost` | `fromhost` | `fromhost` |
| `V` (no `=`), host has no `V` | `V` is not set at all (not even empty) | not set |
| `V=a=b` | `a=b` (split at the first `=`) | `a=b` |
| `# V=commented` | ignored | ignored |
| blank lines | ignored | ignored |
| `V=first` then `V=second` | `second` (last one wins) | `second` |
| CRLF line endings (`V=hello\r\n`) | `hello` (no stray `\r`) | `hello` (no stray `\r`) |
| UTF-8 BOM before the first key | ignored, first key is `V` | ignored |
| file without a final newline | last line read normally | read normally |
| `MY.VAR=1`, `MY-VAR=1`, `1V=1` | accepted, passed as-is | accepted |
| lowercase key `v=hello` | `v` (keys are case-sensitive) | `v` |

### Quotes that never close

| Line | Compose | `docker run --env-file` |
| --- | --- | --- |
| `V="hello` then `W=x` | **error**: `line 3: unterminated quoted value "hello` (exit 15) | `"hello` literally, `W=x` read |
| `V='hello` then `W=x` | **error**: `unterminated quoted value 'hello` | `'hello` literally |

### Values spanning lines

| Line | Compose | `docker run --env-file` |
| --- | --- | --- |
| `V="line1` newline `line2"` | `line1`, newline, `line2` (one value across two lines) | `"line1` (one line only; `line2"` is not a variable) |
| `V='line1` newline `line2'` | `line1`, newline, `line2` | `'line1` |

## Variables inside the file

| Line(s) | Compose | `docker run --env-file` |
| --- | --- | --- |
| `A=one` then `V=${A}-two` | `one-two` (earlier keys in the same file are visible) | `${A}-two` literally |
| `A=one` then `V=$A` | `one` (unbraced form works too) | `$A` |
| `A=one` then `V='${A}'` | `${A}` literally (single quotes: no substitution) | `'${A}'` |
| `A=one` then `V="${A}"` | `one` (double quotes substitute) | `"${A}"` |
| `V=${HOSTVAR}` (host has it) | the host's value | `${HOSTVAR}` |
| `V=${NOPE:-fallback}` | `fallback` (the `:-` default works) | literal |
| `V=${B}` then `B=later` | empty, with a warning `The "B" variable is not set` (a later key is not visible to an earlier line) | literal |
| `V=a$$b` | `a$b` (`$$` is a literal `$`) | `a$$b` |
| `V=a\$b` | `a\` (the backslash does NOT escape `$`; `$b` is substituted, empty, with a warning) | `a\$b` |
| `env_file:` line `V=${TAG}`, `TAG` only in the project `.env` | `fromdotenv` (the project `.env` is visible to an env_file's substitution) | n/a |
| `env_file:` line `V=${E}`, `E` only under the service's `environment:` | empty (`environment:` values are not visible) | n/a |

## Out of scope for this kit

What `.env` is for, whether `.env` values reach the container, which of shell / `.env` / `environment:` /
`env_file:` wins (ComposeClaimKit), and `.env` reaching a build (ComposeBuildClaimKit). Other tools that read
files called `.env` (Node `dotenv`, `python-dotenv`, Vite, Next.js, direnv, `source .env` in a shell, systemd
`EnvironmentFile=`, Kubernetes, Xcode `.xcconfig`) have their own rules and are not judged.

## Follow-up measurements (`extra2.json`, after the blind sets were written)

These ran after the review that followed blind set 3. Blind writers did not see this section.

| Line(s) | Compose | `docker run --env-file` |
| --- | --- | --- |
| `V=${U-x}`, `U` unset | `x` | literal |
| `U=` then `V=${U-x}` / `W=${U:-y}` | empty / `y` (without the colon an empty value counts as set) | literal |
| `U=1` then `V=${U:+x}`, `W=${N:+x}` | `x` / empty | literal |
| `V=${N:?missing}` | **error**: `required variable N is missing a value: missing` | literal |
| `V="a\qb"` (unknown escape) | `a\qb` (the backslash stays) | `"a\qb"` |
| `V=cost $5`, `V=a$` | `cost $5`, `a$` (no name after `$`, kept) | same |
| `V=x${A` (no closing brace) | **error**: `Invalid template: "x${A"` | literal |
| `V='it\'s'` | `it's` (`\'` is the one escape inside single quotes) | `'it\'s'` |
| `V="a$$b"` | `a$b` | `"a$$b"` |
| `V="a\$b"` | `a$b` (inside double quotes `\$` IS an escape; unquoted it is not) | `"a\$b"` |
| `A=file` then `V=${A}`, host has `A=host` | `host` (the environment wins over a key above the line) | literal |

`env_file:` with `format: raw` read all 13 raw cases exactly as `docker run --env-file` did: trailing and leading
spaces kept, `$$` and `"a\nb"` kept as written, `export V=1`, `V: hello` and `V =hello` refused ("contains
whitespaces", exit 15), a bare key from the host, a quote over two lines kept as `"l1` with the next line read on
its own, an unclosed quote kept, CRLF stripped, the last duplicate winning.
