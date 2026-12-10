"""Second follow-up (advisor review): substitution and escape shapes the first runs did not cover, and
`env_file:` with `format: raw` beyond quotes, comments and `${}`. Writes extra2.json."""
import json, os, subprocess, tempfile, shutil, sys
sys.dont_write_bytecode = True
from readers import case, parse_env0, run, IMAGE

MORE = {
    "dash-default-unset": (b"V=${U-x}\n", ["V"], {}),
    "dash-default-empty": (b"U=\nV=${U-x}\nW=${U:-y}\n", ["V", "W"], {}),
    "plus-alternative": (b"U=1\nV=${U:+x}\nW=${N:+x}\n", ["V", "W"], {}),
    "question-required": (b"V=${N:?missing}\n", ["V"], {}),
    "unknown-escape-double": (b'V="a\\qb"\n', ["V"], {}),
    "dollar-digit": (b"V=cost $5\n", ["V"], {}),
    "unclosed-brace": (b"V=x${A\n", ["V"], {}),
    "backslash-quote-single": (b"V='it\\'s'\n", ["V"], {}),
    "lone-dollar": (b"V=a$\n", ["V"], {}),
    "dollar-in-double-dollar": (b'V="a$$b"\n', ["V"], {}),
    "host-and-earlier": (b"A=file\nV=${A}\n", ["V"], {"A": "host"}),
    "backslash-dollar-double": (b'V="a\\$b"\n', ["V"], {}),
}

RAW = {
    "raw-trailing-space": b"V=hello   \n",
    "raw-leading-space": b"V= hello\n",
    "raw-indented": b"   V=hello\n",
    "raw-dollar-dollar": b"V=a$$b\n",
    "raw-escape": b'V="a\\nb"\n',
    "raw-export": b"export V=1\n",
    "raw-colon": b"V: hello\n",
    "raw-space-before-equals": b"V =hello\n",
    "raw-bare-key": b"V\n",
    "raw-multiline": b'V="l1\nl2"\nW=x\n',
    "raw-unterminated": b'V="open\nW=x\n',
    "raw-crlf": b"V=hello\r\nW=x\r\n",
    "raw-duplicate": b"V=first\nV=second\n",
}

def raw_case(name, content):
    env = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"], "V": "fromhost"}
    work = tempfile.mkdtemp(prefix="efkr-")
    project = "efkr" + "".join(c for c in name if c.isalnum()).lower()[:40]
    try:
        open(os.path.join(work, "vars.env"), "wb").write(content)
        open(os.path.join(work, "compose.yaml"), "w").write(
            f"services:\n  s:\n    image: {IMAGE}\n    env_file:\n      - path: vars.env\n        format: raw\n"
            "    command: [\"env\", \"-0\"]\n")
        p = run(f"docker compose -p {project} run --rm -T s", work, env)
        keys = ["V", "W", "export V", "V ", "V: hello"]
        return {"bytes": content.decode("latin-1"), "exit": p.returncode, "stderr": p.stderr.decode()[-300:],
                "values": parse_env0(p.stdout, keys), "host": {"V": "fromhost"}}
    finally:
        run(f"docker compose -p {project} down --remove-orphans", work, env)
        shutil.rmtree(work, ignore_errors=True)

if __name__ == "__main__":
    results = {}
    for n, (content, keys, host) in MORE.items():
        r = case(n, content, keys, host)
        r["host"], r["keys"] = host, keys
        results[n] = r
        print(f"{n:24} dotenv={r['dotenv']['exit']}:{json.dumps(r['dotenv']['values'])} envfile={r['envfile']['exit']}:{json.dumps(r['envfile']['values'])} run={r['dockerrun']['exit']}:{json.dumps(r['dockerrun']['values'])} {r['envfile']['stderr'][-90:] if r['envfile']['exit'] else ''}")
    raw = {}
    for n, content in RAW.items():
        raw[n] = raw_case(n, content)
        print(f"{n:26} exit={raw[n]['exit']} {json.dumps(raw[n]['values'])} {raw[n]['stderr'][-100:] if raw[n]['exit'] else ''}")
    results["_raw"] = raw
    json.dump(results, open("extra2.json", "w"), indent=1, ensure_ascii=False)
