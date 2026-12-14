#!/usr/bin/env python3
"""Automated UC11 scripted rune-repl interactive session runner (V1-V9)."""

from __future__ import annotations

import json
import re
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
UC11_DIR = Path(__file__).resolve().parent
SESSIONS_DIR = UC11_DIR / "sessions"
OUT_DIR = UC11_DIR.parent / "out"

RUNE_REPL = ROOT / "bin" / "rune-repl"

COMMON_FILES = [
    "experiments/relation/usecases/common/uc_contract.sml",
    "experiments/relation/usecases/common/uc_data.sml",
]

REPL_LIBS = [
    "collections",
    "pretty",
    "json",
    "sqlite",
    "calendar",
    "math",
    "plot",
    "svg",
    "png",
    "font",
    "draw",
    "color",
    "rational",
    "realinf",
    "logic",
    "random",
    "unicode",
]

def load_sources(rel_path: str) -> list[str]:
    p = ROOT / rel_path
    return [ln.strip() for ln in p.read_text(encoding="utf-8").splitlines() if ln.strip()]


VARIANTS = [
    {
        "id": "V1",
        "name": "V1 Parametric Records",
        "flags": [],
        "libs": ["./experiments/relation/shared", "./experiments/relation/v1_param"] + REPL_LIBS,
        "files": COMMON_FILES,
        "setup_prefixes": ("val _ = V1Rel.installPrinters", "type ", "datatype ", "val _ = Compiler.addPrettyPrinter", "fun parseOptReal", "val rawSpec", "val cleanSpec", "val aggSpec"),
        "schema_ceremony": "High (explicit row types, specs, Col.* descriptors, parseRow)",
        "auto_table_display": "Requires 0-arg datatype wrapper for Compiler.addPrettyPrinter (opaque :> + parameterized 'a rel), or explicit V1Rel.format",
    },
    {
        "id": "V2",
        "name": "V2 Typed-Column Witnesses",
        "flags": [],
        "libs": ["./experiments/relation/shared", "./experiments/relation/v2_colwitness"] + REPL_LIBS,
        "files": COMMON_FILES,
        "setup_prefixes": ("val _ = Compiler.addPrettyPrinter",),
        "schema_ceremony": "Low (schema inferred from CSV; typed Col.* handles for queries)",
        "auto_table_display": "Full Unicode TableFmt auto-display after top-level Compiler.addPrettyPrinter on V2.t / V2.ordered",
    },
    {
        "id": "V3",
        "name": "V3 Columnar Ordered-Bag",
        "flags": [],
        "libs": ["./experiments/relation/shared", "./experiments/relation/v3_columnar"] + REPL_LIBS,
        "files": COMMON_FILES,
        "setup_prefixes": ("datatype df_view", "val _ = Compiler.addPrettyPrinter"),
        "schema_ceremony": "Lowest (zero upfront schema/type defs; string column expressions)",
        "auto_table_display": "Default ReplShow prints raw record {cols, nrows}; 1-line datatype wrapper + Compiler.addPrettyPrinter enables TableFmt auto-display",
    },
    {
        "id": "V4",
        "name": "V4 Functor Schema + K-Rel",
        "flags": [],
        "libs": ["./experiments/relation/shared"] + REPL_LIBS,
        "files": [
            "experiments/relation/v4_krel/v4_semiring_sig.sml",
            "experiments/relation/v4_krel/v4_semirings.sml",
            "experiments/relation/v4_krel/v4_krel_sig.sml",
            "experiments/relation/v4_krel/v4_krel.sml",
        ] + COMMON_FILES,
        "setup_prefixes": ("type ", "val rawOrd", "val regOrd", "structure ", "val _ = Compiler.addPrettyPrinter"),
        "schema_ceremony": "Highest (full SCHEMA module + functor application + OrdHash per output type)",
        "auto_table_display": "Full Unicode TableFmt auto-display on SchemaTableFn.t via top-level Compiler.addPrettyPrinter",
    },
    {
        "id": "V5",
        "name": "V5 WCOJ / Leapfrog Triejoin",
        "flags": [],
        "libs": ["./experiments/relation/shared", "./experiments/relation/v5_wcoj"] + REPL_LIBS,
        "files": COMMON_FILES,
        "setup_prefixes": ("val _ = Compiler.addPrettyPrinter",),
        "schema_ceremony": "Low (fromCsvString infers schema; V5.ReplRel wrapper for auto-display)",
        "auto_table_display": "Full Unicode TableFmt auto-display via top-level Compiler.addPrettyPrinter on V5.repl_rel / V5.repl_ordered",
    },
    {
        "id": "V6",
        "name": "V6 --experimental-relations",
        "flags": ["--experimental-relations"],
        "libs": ["./experiments/relation/shared"] + REPL_LIBS,
        "files": COMMON_FILES,
        "setup_prefixes": (),
        "schema_ceremony": "Low for literals/queries; CSV bridge needs explicit row conversion into relation",
        "auto_table_display": "Native ReplShow TRelation printing (record list + inferred fd (...) type), plus TableFmt.formatString",
    },
    {
        "id": "V7",
        "name": "V7 --experimental-records",
        "flags": ["--experimental-records"],
        "libs": [
            "./experiments/relation/shared",
            "./experiments/relation/v7_recext",
            "collections",
            "pretty",
            "json",
            "sqlite",
            "calendar",
            "math",
            "random",
            "rational",
            "unicode",
        ],
        "files": [],
        "setup_prefixes": ("type ", "datatype ", "val _ = Compiler.addPrettyPrinter", "fun parseOptReal", "val uc4DirtyCsv", "val rawSpec", "val aggSpec"),
        "schema_ceremony": "Medium (specs + parseRow, but _ordHash & #lab eliminate OrdHash boilerplate; note: loading lib/opentype under --experimental-records hits COpGetSet ICE at opentype.sml:4:11)",
        "auto_table_display": "Requires 0-arg datatype wrapper for Compiler.addPrettyPrinter (opaque :> + parameterized 'a V7Rel.rel)",
    },
    {
        "id": "V8",
        "name": "V8 Pure SML '97 Hybrid",
        "flags": [],
        "libs": ["./experiments/relation/shared"] + REPL_LIBS,
        "files": load_sources("experiments/relation/v8_hybrid/v8_sources.txt") + COMMON_FILES,
        "setup_prefixes": ("val _ = Compiler.addPrettyPrinter",),
        "schema_ceremony": "Low (typed Col.* witnesses + explicit schema list for fromCsvString; zero record boilerplate)",
        "auto_table_display": "Full Unicode TableFmt auto-display after top-level Compiler.addPrettyPrinter on V8.t / V8.ordered",
    },
    {
        "id": "V9",
        "name": "V9 --experimental-records Hybrid",
        "flags": ["--experimental-records"],
        "libs": [
            "./experiments/relation/shared",
            "collections",
            "pretty",
            "json",
            "sqlite",
            "calendar",
            "math",
            "random",
            "rational",
            "unicode",
        ],
        "files": load_sources("experiments/relation/v9_hybrid/v9_sources.txt"),
        "setup_prefixes": ("type ", "datatype ", "val _ = Compiler.addPrettyPrinter", "fun parseOptReal", "val uc4DirtyCsv", "val rawSpec", "val aggSpec"),
        "schema_ceremony": "Medium (specs + parseRow, but _ordHash & #lab eliminate OrdHash boilerplate; note: loading lib/opentype under --experimental-records hits COpGetSet ICE at opentype.sml:4:11)",
        "auto_table_display": "Requires 0-arg datatype wrapper for Compiler.addPrettyPrinter (opaque :> + parameterized 'a V9Rel.rel)",
    },
]


def strip_comments_and_blanks(text: str) -> list[str]:
    lines = []
    for ln in text.splitlines():
        s = ln.strip()
        if not s:
            continue
        if s.startswith("(*") and s.endswith("*)"):
            continue
        lines.append(ln.rstrip())
    return lines


def split_top_decls(text: str) -> list[str]:
    """Split SML REPL script into top-level ';'-terminated declarations."""
    decls: list[str] = []
    buf: list[str] = []
    in_str = False
    esc = False
    comment_depth = 0
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        nxt = text[i + 1] if i + 1 < n else ""
        if comment_depth > 0:
            buf.append(ch)
            if ch == "(" and nxt == "*":
                buf.append("*")
                comment_depth += 1
                i += 2
                continue
            if ch == "*" and nxt == ")":
                buf.append(")")
                comment_depth -= 1
                i += 2
                continue
            i += 1
            continue
        if in_str:
            buf.append(ch)
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == "\"":
                in_str = False
            i += 1
            continue
        if ch == "(" and nxt == "*":
            buf.append("(*")
            comment_depth += 1
            i += 2
            continue
        if ch == "\"":
            buf.append(ch)
            in_str = True
            i += 1
            continue
        buf.append(ch)
        if ch == ";":
            decl = "".join(buf).strip()
            if decl:
                decls.append(decl)
            buf = []
        i += 1
    rem = "".join(buf).strip()
    if rem:
        decls.append(rem)
    return decls


def count_metrics(text: str, setup_prefixes: tuple[str, ...]) -> dict:
    code_lines = strip_comments_and_blanks(text)
    code_text = "\n".join(code_lines)
    decls = split_top_decls(code_text)
    setup_chars = 0
    setup_lines = 0
    query_chars = 0
    query_lines = 0
    for d in decls:
        d_stripped = d.strip()
        # Strip leading comments in declaration if any
        d_clean = re.sub(r"^\(\*.*?\*\)\s*", "", d_stripped, flags=re.S)
        is_setup = any(d_clean.startswith(pref) for pref in setup_prefixes)
        n_chars = len(re.sub(r"\s+", " ", d_clean))
        n_lines = len([l for l in d_clean.splitlines() if l.strip()])
        if is_setup:
            setup_chars += n_chars
            setup_lines += n_lines
        else:
            query_chars += n_chars
            query_lines += n_lines
    return {
        "total_lines": len(code_lines),
        "total_decls": len(decls),
        "total_keystrokes": len(code_text),
        "compact_keystrokes": sum(len(re.sub(r"\s+", " ", l.strip())) for l in code_lines),
        "setup_lines": setup_lines,
        "setup_keystrokes": setup_chars,
        "query_lines": query_lines,
        "query_keystrokes": query_chars,
    }


def run_variant_repl(variant: dict) -> dict:
    vid = variant["id"].lower()
    session_path = SESSIONS_DIR / f"{vid}_session.sml"
    script_text = session_path.read_text(encoding="utf-8")
    metrics = count_metrics(script_text, variant["setup_prefixes"])

    cmd = [
        str(RUNE_REPL),
        "-q",
        "--basic",
        "--no-init",
        "--color=never",
    ]
    cmd.extend(variant["flags"])
    for lib in variant["libs"]:
        cmd.extend(["--library", lib])
    cmd.extend(variant["files"])

    t0 = time.monotonic()
    proc = subprocess.run(
        cmd,
        cwd=str(ROOT),
        input=script_text,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=120,
    )
    elapsed_ms = round((time.monotonic() - t0) * 1000.0, 1)

    raw_out = proc.stdout
    raw_err = proc.stderr
    combined = raw_out + ("\n[stderr]\n" + raw_err if raw_err.strip() else "")

    error_count = len(re.findall(r"(?m)(?:: error:|uncaught exception)", combined))
    has_error = proc.returncode != 0 or error_count > 0

    return {
        "variant": variant["id"],
        "name": variant["name"],
        "session_file": str(session_path.relative_to(ROOT)),
        "flags": variant["flags"],
        "exit_code": proc.returncode,
        "ok": not has_error,
        "error_count": error_count,
        "elapsed_ms": elapsed_ms,
        "metrics": metrics,
        "schema_ceremony": variant["schema_ceremony"],
        "auto_table_display": variant["auto_table_display"],
        "input_script": script_text,
        "raw_transcript": combined.strip(),
    }


def render_markdown(results: list[dict]) -> str:
    lines = [
        "# UC11: Scripted `rune-repl` Exploration Sessions & Interactive Transcripts (`V1`-`V9`)",
        "",
        "All 9 sessions were executed live via `bin/rune-repl -q --basic --no-init --color=never`",
        "over `UcData.uc4DirtyCsv` (`14` rows with `NA`/`NULL`/`NaN`/quoted newlines), exercising",
        "`Compiler.addPrettyPrinter` / `ReplShow` / `TableFmt` table display, `describe` summary statistics,",
        "and ad-hoc `select` -> `groupBy` -> `orderBy` exploration.",
        "",
        "## Interactive Ceremony & Keystroke Comparison",
        "",
        "| Variant | Status | Total Lines | Decls | Total Keystrokes | Setup Keystrokes | Query Keystrokes | Elapsed (ms) | Auto-Table / ReplShow Behavior |",
        "|---|---|---:|---:|---:|---:|---:|---:|---|",
    ]
    for r in results:
        m = r["metrics"]
        st = "PASS" if r["ok"] else "FAIL"
        lines.append(
            f"| {r['name']} | {st} | {m['total_lines']} | {m['total_decls']} | {m['compact_keystrokes']} | {m['setup_keystrokes']} | {m['query_keystrokes']} | {r['elapsed_ms']} | {r['auto_table_display']} |"
        )
    lines.append("")

    for r in results:
        m = r["metrics"]
        lines.append(f"## {r['name']}")
        lines.append("")
        lines.append(f"- **Flags:** `{ ' '.join(r['flags']) if r['flags'] else '(none)' }`")
        lines.append(f"- **Schema Ceremony:** {r['schema_ceremony']}")
        lines.append(f"- **REPL Display:** {r['auto_table_display']}")
        lines.append(
            f"- **Metrics:** `{m['total_lines']}` lines, `{m['total_decls']}` declarations, "
            f"`{m['compact_keystrokes']}` compact keystrokes (`{m['setup_keystrokes']}` setup + `{m['query_keystrokes']}` query)"
        )
        lines.append("")
        lines.append("### Scripted Input")
        lines.append("")
        lines.append("```sml")
        lines.append(r["input_script"].strip())
        lines.append("```")
        lines.append("")
        lines.append("### Raw `bin/rune-repl` Transcript")
        lines.append("")
        lines.append("```text")
        lines.append(r["raw_transcript"])
        lines.append("```")
        lines.append("")

    return "\n".join(lines)


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    results = []
    for v in VARIANTS:
        res = run_variant_repl(v)
        results.append(res)
        m = res["metrics"]
        print(
            f"{res['variant']}: ok={res['ok']} lines={m['total_lines']} "
            f"keystrokes={m['compact_keystrokes']} (setup={m['setup_keystrokes']}, query={m['query_keystrokes']}) "
            f"elapsed={res['elapsed_ms']}ms"
        )

    metrics_payload = {
        "variants": [
            {
                "variant": r["variant"],
                "name": r["name"],
                "session_file": r["session_file"],
                "flags": r["flags"],
                "ok": r["ok"],
                "error_count": r["error_count"],
                "exit_code": r["exit_code"],
                "elapsed_ms": r["elapsed_ms"],
                "metrics": r["metrics"],
                "schema_ceremony": r["schema_ceremony"],
                "auto_table_display": r["auto_table_display"],
            }
            for r in results
        ]
    }

    metrics_path = OUT_DIR / "uc11_metrics.json"
    transcripts_path = OUT_DIR / "uc11_transcripts.md"
    metrics_path.write_text(json.dumps(metrics_payload, indent=2) + "\n", encoding="utf-8")
    transcripts_path.write_text(render_markdown(results), encoding="utf-8")
    print(f"Wrote {metrics_path}")
    print(f"Wrote {transcripts_path}")
    return 0 if all(r["ok"] for r in results) else 1


if __name__ == "__main__":
    sys.exit(main())
