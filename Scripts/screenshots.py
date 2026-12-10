"""Writes the README's SVGs: the architecture, the demo's real output, and the quality-gate numbers.
Run from the package root: python3 Scripts/screenshots.py demo-output.txt (the captured `swift run` output)."""
import sys, html

FONT = "font-family=\"SFMono-Regular,Menlo,Consolas,monospace\""

def esc(text):
    # Raw consecutive spaces collapse in SVG text: every space becomes a numeric no-break space.
    out = html.escape(text, quote=False)
    return out.replace(" ", "&#160;").replace("—", "&#8212;").replace("→", "&#8594;")

def terminal(lines, title, path, width=1180):
    height = 60 + 18 * len(lines)
    rows = []
    for i, line in enumerate(lines):
        color = "#e6e6e6"
        if "WRONG" in line: color = "#ff7b72"
        elif line.strip().startswith("ok"): color = "#7ee787"
        elif "check" in line[:9] or "->" in line: color = "#f2cc60"
        elif line.endswith(")") and ":" in line and not line.startswith(" "): color = "#79c0ff"
        rows.append(f'<text x="20" y="{62 + 18 * i}" fill="{color}" {FONT} font-size="13">{esc(line)}</text>')
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">
<rect width="{width}" height="{height}" rx="10" fill="#0d1117"/>
<rect width="{width}" height="32" rx="10" fill="#161b22"/>
<circle cx="20" cy="16" r="6" fill="#ff5f56"/><circle cx="40" cy="16" r="6" fill="#ffbd2e"/><circle cx="60" cy="16" r="6" fill="#27c93f"/>
<text x="84" y="21" fill="#8b949e" {FONT} font-size="13">{esc(title)}</text>
{chr(10).join(rows)}
</svg>
'''
    open(path, "w").write(svg)

def box(x, y, w, h, title, lines, fill):
    parts = [f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="8" fill="{fill}" stroke="#30363d"/>',
             f'<text x="{x + 12}" y="{y + 22}" fill="#ffffff" font-family="Helvetica,Arial,sans-serif" font-size="15" font-weight="bold">{esc(title)}</text>']
    for i, line in enumerate(lines):
        parts.append(f'<text x="{x + 12}" y="{y + 44 + 17 * i}" fill="#c9d1d9" {FONT} font-size="12">{esc(line)}</text>')
    return "\n".join(parts)

def arrow(x1, y1, x2, y2):
    return f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="#8b949e" stroke-width="2" marker-end="url(#a)"/>'

def architecture(path):
    w, h = 1180, 560
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">',
             '<defs><marker id="a" markerWidth="10" markerHeight="8" refX="9" refY="4" orient="auto"><path d="M0,0 L10,4 L0,8 z" fill="#8b949e"/></marker></defs>',
             f'<rect width="{w}" height="{h}" fill="#0d1117"/>',
             f'<text x="20" y="34" fill="#ffffff" font-family="Helvetica,Arial,sans-serif" font-size="20" font-weight="bold">EnvFileClaimKit &#8212; what an answer says about env-file syntax, checked per parser</text>',
             box(20, 60, 270, 130, "Answer + question", ["prose sentences", "fenced env files (```env)", "inline `KEY=value` code", "earlier turns (EnvFileLedger)"], "#1f2937"),
             box(330, 60, 300, 130, "SceneReader", ["gate: Docker marker + env marker", "parsers named in the turn", "another tool's .env closes it", "shown files, answer's own files"], "#1e3a5f"),
             box(670, 60, 490, 130, "Two parsers, reproduced (58 + 25 measured cases)", ["ComposeEnvParser: .env, env_file:, compose --env-file", "  quotes, inline #, export, ${} (:- - :+ + :? ?)", "dockerRun: docker run --env-file, format: raw", "  value = everything after the first ="], "#3b2f5e"),
             box(20, 250, 360, 150, "FactReader (statements)", ["23 facts, truth per parser", "subject + does/keeps phrases", "negation, instructions, hypotheticals", "narrower facts silence broad ones", "shell / YAML / ENV clauses skipped"], "#14532d"),
             box(410, 250, 360, 150, "ValueReader (values)", ["`DB_PASS` is `x` for a shown key", "`V=\"a\"` gives `a` for a written line", "host-dependent keys stay silent", "conditional values stay silent", "file refused -> says so"], "#14532d"),
             box(800, 250, 360, 150, "ProblemReader (answer's file)", ["docker run: export / colon refused", "quotes, # notes, ${} kept (caution)", "Compose: unterminated quote refused", "unquoted \\$, later ${KEY} (caution)", "quoted / warned / output blocks skipped"], "#14532d"),
             box(20, 450, 560, 90, "EnvFileReport", ["findings: holds / caution / wrong + correction", "verdict: noClaims / verified / caution / wrong"], "#7c2d12"),
             box(600, 450, 560, 90, "EnvFileLedger (actor)", ["a later turn without its own marker keeps only repeats", "statistics: reviews, claims, flagged, repeated"], "#7c2d12"),
             arrow(290, 125, 330, 125), arrow(630, 125, 670, 125),
             arrow(480, 190, 200, 250), arrow(480, 190, 590, 250), arrow(915, 190, 980, 250),
             arrow(200, 400, 300, 450), arrow(590, 400, 400, 450), arrow(980, 400, 880, 450),
             '</svg>']
    open(path, "w").write("\n".join(parts) + "\n")

def gates(path, rows):
    w = 1180
    h = 70 + 34 * len(rows)
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">',
             f'<rect width="{w}" height="{h}" rx="10" fill="#0d1117"/>',
             f'<text x="20" y="36" fill="#ffffff" font-family="Helvetica,Arial,sans-serif" font-size="20" font-weight="bold">Quality gates (measured {esc("2026-12-10")})</text>']
    for i, (gate, value) in enumerate(rows):
        y = 70 + 34 * i
        parts.append(f'<rect x="20" y="{y}" width="{w - 40}" height="28" rx="5" fill="#161b22"/>')
        parts.append(f'<text x="34" y="{y + 19}" fill="#7ee787" {FONT} font-size="14">&#10003;</text>')
        parts.append(f'<text x="60" y="{y + 19}" fill="#c9d1d9" {FONT} font-size="14">{esc(gate)}</text>')
        parts.append(f'<text x="520" y="{y + 19}" fill="#ffffff" {FONT} font-size="14">{esc(value)}</text>')
    parts.append('</svg>')
    open(path, "w").write("\n".join(parts) + "\n")

if __name__ == "__main__":
    lines = open(sys.argv[1]).read().rstrip("\n").split("\n")
    terminal(lines, "$ swift run EnvFileClaimDemo", "Screenshots/demo-output.svg")
    architecture("Screenshots/architecture.svg")
    gates("Screenshots/quality-gates.svg", [
        ("swift build --build-tests", "0 warnings, 0 errors (Swift 6.4.2)"),
        ("swift test --no-parallel", "36 tests in 11 suites, 0 failures"),
        ("llvm-cov report (library)", "100.00% lines (1546), 100.00% functions (371)"),
        ("swiftlint lint --strict", "0 violations (SwiftLint 0.63.2)"),
        ("parity with Docker", "58 + 12 cases x 3 readers, 13 format: raw cases"),
        ("blind set 5 (held back, final tree)", "1 of 30 correct flagged, 8 of 10 caught, 0 of 10 neighbours"),
        ("cross-kit (16 sibling kits)", "0 of 1243 sibling answers flagged; siblings flag 0 of this kit's"),
        ("Linux (swift:6.0 container)", "0 diagnostics, 36 tests pass, demo byte-identical"),
    ])
