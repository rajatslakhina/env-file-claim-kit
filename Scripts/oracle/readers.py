"""Env-file line syntax through three readers, Compose 2.32.4 / Engine 27.4 (colima), alpine:3.20.

Readers:
  dotenv     the project `.env`, read for `${V}` interpolation (compose.yaml: environment: V: "${V-__UNSET__}")
  envfile    a service's `env_file:` (Compose's own parser, values land in the container)
  dockerrun  `docker run --env-file` (the Docker CLI's parser)

Every case writes the same bytes to the file each reader reads, runs a real container and reads its
environment with `env -0` (NUL-separated, so newlines and carriage returns survive). The host environment
is cleared (PATH and HOME only) unless a case adds variables. Run from this folder: python3 readers.py
"""
import json, os, subprocess, tempfile, shutil

IMAGE = "alpine:3.20"

# name: (file bytes, keys to report, extra host env)
CASES = {
    "plain": (b"V=hello\n", ["V"], {}),
    "double-quoted": (b'V="hello world"\n', ["V"], {}),
    "single-quoted": (b"V='hello world'\n", ["V"], {}),
    "unquoted-space": (b"V=hello world\n", ["V"], {}),
    "inline-comment-space": (b"V=hello # note\n", ["V"], {}),
    "inline-comment-nospace": (b"V=hello#note\n", ["V"], {}),
    "hash-in-double": (b'V="hello # note"\n', ["V"], {}),
    "hash-in-single": (b"V='hello # note'\n", ["V"], {}),
    "comment-after-double": (b'V="hello" # note\n', ["V"], {}),
    "backslash-n-double": (b'V="a\\nb"\n', ["V"], {}),
    "backslash-n-single": (b"V='a\\nb'\n", ["V"], {}),
    "backslash-n-unquoted": (b"V=a\\nb\n", ["V"], {}),
    "export-prefix": (b"export V=hello\n", ["V", "export V"], {}),
    "bare-key-host-unset": (b"V\n", ["V"], {}),
    "bare-key-host-set": (b"V\n", ["V"], {"V": "fromhost"}),
    "empty-value": (b"V=\n", ["V"], {}),
    "empty-double": (b'V=""\n', ["V"], {}),
    "ref-earlier-braced": (b"A=one\nV=${A}-two\n", ["V"], {}),
    "ref-earlier-unbraced": (b"A=one\nV=$A\n", ["V"], {}),
    "ref-in-single": (b"A=one\nV='${A}'\n", ["V"], {}),
    "ref-in-double": (b'A=one\nV="${A}"\n', ["V"], {}),
    "ref-host": (b"V=${HOSTVAR}\n", ["V"], {"HOSTVAR": "fromhost"}),
    "ref-unset-default": (b"V=${NOPE:-fallback}\n", ["V"], {}),
    "ref-later": (b"V=${B}\nB=later\n", ["V"], {}),
    "dollar-dollar": (b"V=a$$b\n", ["V"], {}),
    "backslash-dollar": (b"V=a\\$b\n", ["V"], {}),
    "duplicate-key": (b"V=first\nV=second\n", ["V"], {}),
    "crlf": (b"V=hello\r\nW=world\r\n", ["V", "W"], {}),
    "trailing-space": (b"V=hello   \n", ["V"], {}),
    "leading-space-key": (b"   V=hello\n", ["V"], {}),
    "space-before-equals": (b"V =hello\n", ["V", "V "], {}),
    "space-after-equals": (b"V= hello\n", ["V"], {}),
    "multiline-double": (b'V="line1\nline2"\nW=x\n', ["V", "W"], {}),
    "multiline-single": (b"V='line1\nline2'\nW=x\n", ["V", "W"], {}),
    "unterminated-double": (b'V="hello\nW=x\n', ["V", "W"], {}),
    "equals-in-value": (b"V=a=b\n", ["V"], {}),
    "comment-line": (b"# V=commented\nW=x\n", ["V", "W"], {}),
    "blank-lines": (b"\n\nV=hello\n\n", ["V"], {}),
    "dotted-key": (b"MY.VAR=1\n", ["MY.VAR"], {}),
    "dashed-key": (b"MY-VAR=1\n", ["MY-VAR"], {}),
    "yaml-colon": (b"V: hello\n", ["V"], {}),
    "bom": (b"\xef\xbb\xbfV=hello\n", ["V", "\ufeffV"], {}),
    "tab-before-comment": (b"V=hello\t# note\n", ["V"], {}),
    "quoted-then-text": (b'V="hello"world\n', ["V"], {}),
    "no-final-newline": (b"V=hello", ["V"], {}),
    "escaped-quote-double": (b'V="say \\"hi\\""\n', ["V"], {}),
    "single-inside-double": (b"V=\"it's\"\n", ["V"], {}),
    "lowercase-key": (b"v=hello\n", ["v"], {}),
    "key-starts-digit": (b"1V=hello\n", ["1V"], {}),
}


def run(cmd, cwd, env):
    return subprocess.run(cmd, shell=True, cwd=cwd, env=env, capture_output=True)


def parse_env0(raw, keys):
    found = {}
    for item in raw.split(b"\0"):
        if b"=" not in item:
            continue
        k, v = item.split(b"=", 1)
        found[k.decode("utf-8", "replace")] = v.decode("utf-8", "replace")
    return {k: found.get(k) for k in keys}


def dotenv_compose(keys):
    lines = ["services:", "  s:", f"    image: {IMAGE}", "    environment:"]
    for i, k in enumerate(keys):
        safe = k.strip().replace("\ufeff", "")
        if not safe or not all(c.isalnum() or c == "_" for c in safe) or safe[0].isdigit():
            continue
        lines.append(f"      K{i}: \"${{{safe}-__UNSET__}}\"")
    lines.append("    command: [\"env\", \"-0\"]")
    return "\n".join(lines) + "\n"


def case(name, content, keys, extra):
    work = tempfile.mkdtemp(prefix="efk-")
    env = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"], **extra}
    project = "efk" + "".join(c for c in name if c.isalnum())[:40].lower()
    out = {"bytes": content.decode("latin-1")}
    try:
        # dotenv: project .env, read through interpolation
        d = os.path.join(work, "dotenv")
        os.makedirs(d)
        open(os.path.join(d, ".env"), "wb").write(content)
        open(os.path.join(d, "compose.yaml"), "w").write(dotenv_compose(keys))
        p = run(f"docker compose -p {project}a run --rm -T s", d, env)
        vals = parse_env0(p.stdout, [f"K{i}" for i in range(len(keys))])
        out["dotenv"] = {"exit": p.returncode, "stderr": p.stderr.decode()[-300:],
                         "values": {k: vals.get(f"K{i}") for i, k in enumerate(keys)}}
        # envfile: service env_file
        e = os.path.join(work, "envfile")
        os.makedirs(e)
        open(os.path.join(e, "vars.env"), "wb").write(content)
        open(os.path.join(e, "compose.yaml"), "w").write(
            f"services:\n  s:\n    image: {IMAGE}\n    env_file: vars.env\n    command: [\"env\", \"-0\"]\n")
        p = run(f"docker compose -p {project}b run --rm -T s", e, env)
        out["envfile"] = {"exit": p.returncode, "stderr": p.stderr.decode()[-300:], "values": parse_env0(p.stdout, keys)}
        # dockerrun: docker run --env-file
        r = os.path.join(work, "dockerrun")
        os.makedirs(r)
        open(os.path.join(r, "vars.env"), "wb").write(content)
        p = run(f"docker run --rm --env-file vars.env {IMAGE} env -0", r, env)
        out["dockerrun"] = {"exit": p.returncode, "stderr": p.stderr.decode()[-300:], "values": parse_env0(p.stdout, keys)}
    finally:
        for suffix, folder in (("a", "dotenv"), ("b", "envfile")):
            path = os.path.join(work, folder)
            if os.path.isdir(path):
                run(f"docker compose -p {project}{suffix} down --remove-orphans", path, env)
        shutil.rmtree(work, ignore_errors=True)
    return out


if __name__ == "__main__":
    results = {}
    for name, (content, keys, extra) in CASES.items():
        results[name] = case(name, content, keys, extra)
        r = results[name]
        print(f"{name:24} dotenv={r['dotenv']['exit']}:{json.dumps(r['dotenv']['values'])}  "
              f"envfile={r['envfile']['exit']}:{json.dumps(r['envfile']['values'])}  "
              f"run={r['dockerrun']['exit']}:{json.dumps(r['dockerrun']['values'])}")
    json.dump(results, open("readers.json", "w"), indent=1, ensure_ascii=False)
