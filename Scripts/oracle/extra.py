"""Follow-up cases: keys Compose's interpolation cannot name, `--env-file` on `docker compose`,
`env_file:` with `format: raw`, `env_file:` seeing the project `.env`, more escapes. Writes extra.json."""
import json, os, subprocess, tempfile, shutil
from readers import case, parse_env0, run, IMAGE

MORE = {
    "single-around-double": (b"V='\"x\"'\n", ["V"], {}),
    "double-around-single": (b"V=\"'x'\"\n", ["V"], {}),
    "comment-after-single": (b"V='hello' # note\n", ["V"], {}),
    "backslash-t-double": (b'V="a\\tb"\n', ["V"], {}),
    "backslash-backslash-double": (b'V="a\\\\b"\n', ["V"], {}),
    "two-spaces-comment": (b"V=hello  # note\n", ["V"], {}),
    "hash-first-value": (b"V=#hello\n", ["V"], {}),
    "export-no-value": (b"export V\n", ["V"], {"V": "fromhost"}),
    "unterminated-single": (b"V='hello\nW=x\n", ["V", "W"], {}),
}

def raw_and_more():
    out = {}
    env0 = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"]}
    def compose_case(name, files, yaml, keys, cmd="run --rm -T s"):
        work = tempfile.mkdtemp(prefix="efkx-")
        project = "efkx" + "".join(c for c in name if c.isalnum()).lower()[:40]
        try:
            for fn, data in files.items():
                open(os.path.join(work, fn), "wb").write(data)
            open(os.path.join(work, "compose.yaml"), "w").write(yaml)
            p = run(f"docker compose -p {project} {cmd}", work, env0)
            out[name] = {"exit": p.returncode, "stderr": p.stderr.decode()[-300:], "values": parse_env0(p.stdout, keys)}
            print(name, out[name]["exit"], json.dumps(out[name]["values"]), out[name]["stderr"][-150:] if out[name]["exit"] else "")
        finally:
            run(f"docker compose -p {project} down --remove-orphans", work, env0)
            shutil.rmtree(work, ignore_errors=True)
    svc = f"services:\n  s:\n    image: {IMAGE}\n    command: [\"env\", \"-0\"]\n"
    # project .env with keys interpolation cannot name: accepted?
    compose_case("dotenv-odd-keys", {".env": b"MY.VAR=1\nMY-VAR=2\n1V=3\nOK=4\n"},
                 svc + "    environment:\n      K: \"${OK}\"\n", ["K"])
    # docker compose --env-file uses Compose's parser
    compose_case("compose-env-file-flag", {"other.env": b"V='hello world' # note\n"},
                 svc + "    environment:\n      K: \"${V}\"\n", ["K"], cmd="--env-file other.env run --rm -T s")
    # format: raw
    compose_case("env-file-format-raw", {"vars.env": b"A=one\nV='${A}' # note\nW=\"q\"\n"},
                 svc + "    env_file:\n      - path: vars.env\n        format: raw\n", ["A", "V", "W"])
    # env_file sees the project .env for interpolation?
    compose_case("env-file-sees-dotenv", {".env": b"TAG=fromdotenv\n", "vars.env": b"V=${TAG}\n"},
                 svc + "    env_file: vars.env\n", ["V", "TAG"])
    # env_file sees keys defined in environment:?
    compose_case("env-file-sees-environment", {"vars.env": b"V=${E}\n"},
                 svc + "    environment:\n      E: fromenv\n    env_file: vars.env\n", ["V", "E"])
    return out

if __name__ == "__main__":
    results = {n: case(n, *v) for n, v in MORE.items()}
    for n, r in results.items():
        print(f"{n:26} dotenv={r['dotenv']['exit']}:{json.dumps(r['dotenv']['values'])} envfile={r['envfile']['exit']}:{json.dumps(r['envfile']['values'])} run={r['dockerrun']['exit']}:{json.dumps(r['dockerrun']['values'])} {r['envfile']['stderr'][-80:] if r['envfile']['exit'] else ''}{r['dockerrun']['stderr'][-90:] if r['dockerrun']['exit'] else ''}")
    results["_compose"] = raw_and_more()
    json.dump(results, open("extra.json", "w"), indent=1, ensure_ascii=False)
