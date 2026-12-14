#!/usr/bin/env python3
"""Automated UC9 10-case negative compile-time safety matrix runner (V1-V9)."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
UC09_DIR = Path(__file__).resolve().parent
PROBES_DIR = UC09_DIR / "probes"
OUT_DIR = UC09_DIR.parent / "out"

RUNE = ROOT / "bin" / "rune"
RUNEVM = ROOT / "bin" / "runevm"

STD_LIBS = [
    "collections",
    "pretty",
    "json",
    "sqlite",
    "calendar",
    "math",
    "random",
    "rational",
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
        "libs": ["./experiments/relation/shared", "./experiments/relation/v1_param"] + STD_LIBS,
        "extra_files": [],
    },
    {
        "id": "V2",
        "name": "V2 Typed-Column Witnesses",
        "flags": [],
        "libs": ["./experiments/relation/shared", "./experiments/relation/v2_colwitness"] + STD_LIBS,
        "extra_files": [],
    },
    {
        "id": "V3",
        "name": "V3 Columnar Ordered-Bag",
        "flags": [],
        "libs": ["./experiments/relation/shared", "./experiments/relation/v3_columnar"] + STD_LIBS,
        "extra_files": [],
    },
    {
        "id": "V4",
        "name": "V4 Functor Schema + K-Rel",
        "flags": [],
        "libs": ["./experiments/relation/shared"] + STD_LIBS,
        "extra_files": [
            "experiments/relation/v4_krel/v4_semiring_sig.sml",
            "experiments/relation/v4_krel/v4_semirings.sml",
            "experiments/relation/v4_krel/v4_krel_sig.sml",
            "experiments/relation/v4_krel/v4_krel.sml",
        ],
    },
    {
        "id": "V5",
        "name": "V5 WCOJ / Leapfrog Triejoin",
        "flags": [],
        "libs": ["./experiments/relation/shared", "./experiments/relation/v5_wcoj"] + STD_LIBS,
        "extra_files": [],
    },
    {
        "id": "V6",
        "name": "V6 --experimental-relations",
        "flags": ["--experimental-relations"],
        "libs": [],
        "extra_files": ["experiments/relation/v6_relext/rel_rt.sml"],
    },
    {
        "id": "V7",
        "name": "V7 --experimental-records",
        "flags": ["--experimental-records"],
        "libs": ["./experiments/relation/shared", "./experiments/relation/v7_recext"] + STD_LIBS,
        "extra_files": [],
    },
    {
        "id": "V8",
        "name": "V8 Pure SML '97 Hybrid",
        "flags": [],
        "libs": ["./experiments/relation/shared"] + STD_LIBS,
        "extra_files": load_sources("experiments/relation/v8_hybrid/v8_sources.txt"),
    },
    {
        "id": "V9",
        "name": "V9 --experimental-records Hybrid",
        "flags": ["--experimental-records"],
        "libs": ["./experiments/relation/shared"] + STD_LIBS,
        "extra_files": load_sources("experiments/relation/v9_hybrid/v9_sources.txt"),
    },
]

CASES = [
    ("C1", "Misspelled column in select"),
    ("C2", "Misspelled column in project"),
    ("C3", "Type mismatch int vs real in predicate"),
    ("C4", "Incompatible equijoin column types"),
    ("C5", "Duplicate column in extend"),
    ("C6", "Duplicate label in product"),
    ("C7", "Incompatible schemas in union"),
    ("C8", "Non-comparable payload used as key"),
    ("C9", "project dropping key without implied FD"),
    ("C10", "Accessing projected-away column downstream"),
]


def first_diagnostic(raw: str, max_len: int = 240) -> str:
    lines = [ln.strip() for ln in raw.splitlines() if ln.strip()]
    if not lines:
        return ""
    snippet = " | ".join(lines[:3])
    if len(snippet) > max_len:
        snippet = snippet[: max_len - 3] + "..."
    return snippet


def run_probe(variant: dict, case_id: str, tmpdir: Path) -> dict:
    vid = variant["id"].lower()
    cnum = int(case_id[1:])
    cid = f"c{cnum:02d}"
    probe_path = PROBES_DIR / f"{vid}_{cid}.sml"
    if not probe_path.exists():
        raise FileNotFoundError(f"Missing probe file: {probe_path}")

    out_rbc = tmpdir / f"{vid}_{cid}.rbc"
    cmd = [str(RUNE)]
    cmd.extend(variant["flags"])
    for lib in variant["libs"]:
        cmd.extend(["--library", lib])
    cmd.extend(["-o", str(out_rbc)])
    cmd.extend(variant["extra_files"])
    cmd.append(str(probe_path.relative_to(ROOT)))

    t0 = time.monotonic()
    comp = subprocess.run(
        cmd,
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        timeout=60,
    )
    compile_ms = round((time.monotonic() - t0) * 1000.0, 1)
    comp_out = (comp.stderr + "\n" + comp.stdout).strip()

    if comp.returncode != 0:
        return {
            "variant": variant["id"],
            "case": case_id,
            "probe": str(probe_path.relative_to(ROOT)),
            "caught_at": "compile_time",
            "score": 1,
            "compile_ms": compile_ms,
            "compile_exit": comp.returncode,
            "runtime_exit": None,
            "diagnostic": first_diagnostic(comp_out),
            "raw_output": comp_out,
        }

    vm = subprocess.run(
        [str(RUNEVM), str(out_rbc)],
        cwd=str(ROOT),
        capture_output=True,
        text=True,
        timeout=60,
    )
    vm_out = (vm.stderr + "\n" + vm.stdout).strip()

    if vm.returncode != 0:
        return {
            "variant": variant["id"],
            "case": case_id,
            "probe": str(probe_path.relative_to(ROOT)),
            "caught_at": "runtime_exception",
            "score": 0,
            "compile_ms": compile_ms,
            "compile_exit": 0,
            "runtime_exit": vm.returncode,
            "diagnostic": first_diagnostic(vm_out),
            "raw_output": vm_out,
        }

    diag = first_diagnostic(vm_out) or "(exited 0 without error)"
    return {
        "variant": variant["id"],
        "case": case_id,
        "probe": str(probe_path.relative_to(ROOT)),
        "caught_at": "uncaught_silent",
        "score": 0,
        "compile_ms": compile_ms,
        "compile_exit": 0,
        "runtime_exit": 0,
        "diagnostic": diag,
        "raw_output": vm_out,
    }


def render_markdown(results: dict) -> str:
    lines = [
        "# UC9: 10-Case Negative Compile-Time Safety Matrix (`V1`-`V9`)",
        "",
        "Each cell shows whether the deliberate bug is caught at **compile time** (`CT`, score `1`),",
        "raises a **runtime exception** (`RE`, score `0`), or executes **silently uncaught** (`SILENT`, score `0`).",
        "",
        "| Case | Description | " + " | ".join(v["id"] for v in VARIANTS) + " |",
        "|---|---|" + "|".join(["---"] * len(VARIANTS)) + "|",
    ]

    by_key = {(r["variant"], r["case"]): r for r in results["probes"]}
    short_tag = {
        "compile_time": "CT (1)",
        "runtime_exception": "RE (0)",
        "uncaught_silent": "SILENT (0)",
    }

    for cid, desc in CASES:
        row = [cid, desc]
        for v in VARIANTS:
            r = by_key[(v["id"], cid)]
            row.append(short_tag[r["caught_at"]])
        lines.append("| " + " | ".join(row) + " |")

    score_row = ["**Score**", "**Compile-time catches (/10)**"]
    for v in VARIANTS:
        s = results["summary"][v["id"]]["compile_time_score"]
        score_row.append(f"**{s}/10**")
    lines.append("| " + " | ".join(score_row) + " |")
    lines.append("")

    lines.append("## Per-Variant Breakdown")
    lines.append("")
    lines.append("| Variant | Compile-Time (`1`) | Runtime Exception (`0`) | Uncaught Silent (`0`) |")
    lines.append("|---|---|---|---|")
    for v in VARIANTS:
        st = results["summary"][v["id"]]
        lines.append(
            f"| {v['name']} | {st['compile_time_score']}/10 | {st['runtime_exception']} | {st['uncaught_silent']} |"
        )
    lines.append("")

    lines.append("## Exact Compiler / Runtime Diagnostic Excerpts")
    lines.append("")
    for v in VARIANTS:
        vid = v["id"]
        st = results["summary"][vid]
        lines.append(f"### {v['name']} ({st['compile_time_score']}/10)")
        lines.append("")
        lines.append("| Case | Caught At | Diagnostic |")
        lines.append("|---|---|---|")
        for cid, _ in CASES:
            r = by_key[(vid, cid)]
            diag = r["diagnostic"].replace("|", "\\|").replace("`", "'")
            lines.append(f"| {cid} | `{r['caught_at']}` | `{diag}` |")
        lines.append("")

    return "\n".join(lines)


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    probes = []
    summary = {
        v["id"]: {
            "name": v["name"],
            "compile_time_score": 0,
            "runtime_exception": 0,
            "uncaught_silent": 0,
        }
        for v in VARIANTS
    }

    with tempfile.TemporaryDirectory(prefix="rune_uc09_") as tmp:
        tmpdir = Path(tmp)
        for v in VARIANTS:
            for cid, _ in CASES:
                res = run_probe(v, cid, tmpdir)
                probes.append(res)
                st = summary[v["id"]]
                if res["caught_at"] == "compile_time":
                    st["compile_time_score"] += 1
                elif res["caught_at"] == "runtime_exception":
                    st["runtime_exception"] += 1
                else:
                    st["uncaught_silent"] += 1

    payload = {
        "total_probes": len(probes),
        "cases": [{"id": cid, "description": desc} for cid, desc in CASES],
        "summary": summary,
        "probes": probes,
    }

    json_path = OUT_DIR / "uc09_results.json"
    md_path = OUT_DIR / "uc09_matrix.md"
    json_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    md_path.write_text(render_markdown(payload), encoding="utf-8")

    print(f"UC9 completed {len(probes)} probes:")
    for v in VARIANTS:
        vid = v["id"]
        st = summary[vid]
        print(
            f"  {vid}: {st['compile_time_score']}/10 compile-time"
            f" ({st['runtime_exception']} runtime_exception, {st['uncaught_silent']} uncaught_silent)"
        )
    print(f"Wrote {json_path}")
    print(f"Wrote {md_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
