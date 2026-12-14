#!/usr/bin/env python3
"""M11/M12 Benchmark Orchestrator, --count Profiler & Ergonomics Audit (V1-V9)."""

import argparse
import csv
import math
import os
import re
import statistics
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Dict, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parents[3]
BENCH_DIR = Path(__file__).resolve().parent
RESULTS_DIR = BENCH_DIR / "results"

LIBS = [
    "--library", "collections",
    "--library", "pretty",
    "--library", "json",
    "--library", "sqlite",
    "--library", "calendar",
    "--library", "math",
    "--library", "rational",
    "--library", "realinf",
    "--library", "logic",
    "--library", "random",
    "--library", "unicode",
]

VARIANTS = ["V1", "V2", "V3", "V4", "V5", "V6", "V7", "V8", "V9"]

VARIANT_FLAGS = {
    "V1": [],
    "V2": [],
    "V3": [],
    "V4": [],
    "V5": [],
    "V6": ["--experimental-relations"],
    "V7": ["--experimental-records"],
    "V8": [],
    "V9": ["--experimental-records"],
}

B12_VARIANTS = ["V1", "V2", "V6", "V7", "V8", "V9"]


def read_sources(path: Path) -> List[str]:
    return [
        line.strip()
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.strip() and not line.strip().startswith("#")
    ]


def variant_sources(variant: str) -> List[str]:
    shared = read_sources(REPO_ROOT / "experiments/relation/shared/shared_sources.txt")
    if variant == "V1":
        v = read_sources(REPO_ROOT / "experiments/relation/v1_param/v1_sources.txt")
    elif variant == "V2":
        v = read_sources(REPO_ROOT / "experiments/relation/v2_colwitness/v2_sources.txt")
    elif variant == "V3":
        v = read_sources(REPO_ROOT / "experiments/relation/v3_columnar/v3_sources.txt")
    elif variant == "V4":
        v = read_sources(REPO_ROOT / "experiments/relation/v4_krel/v4_sources.txt")
    elif variant == "V5":
        v = read_sources(REPO_ROOT / "experiments/relation/v5_wcoj/v5_sources.txt")
    elif variant == "V6":
        v = ["experiments/relation/v6_relext/rel_rt.sml"]
    elif variant == "V7":
        v = read_sources(REPO_ROOT / "experiments/relation/v7_recext/v7_sources.txt")
    elif variant == "V8":
        v = read_sources(REPO_ROOT / "experiments/relation/v8_hybrid/v8_sources.txt")
    elif variant == "V9":
        v = read_sources(REPO_ROOT / "experiments/relation/v9_hybrid/v9_sources.txt")
    else:
        raise ValueError(f"Unknown variant: {variant}")
    drv = f"experiments/relation/bench/bench_{variant.lower()}.sml"
    return shared + v + [
        "experiments/relation/bench/bench_harness.sml",
        "experiments/relation/bench/bench_data.sml",
        drv,
    ]


def compile_variant(variant: str, opt_level: str, out_rbc: Path) -> float:
    cmd = [
        str(REPO_ROOT / "bin/rune"),
        opt_level,
        *VARIANT_FLAGS[variant],
        *LIBS,
        *variant_sources(variant),
        "-o",
        str(out_rbc),
    ]
    t0 = time.monotonic()
    res = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, check=False)
    dt_ms = (time.monotonic() - t0) * 1000.0
    if res.returncode != 0:
        raise RuntimeError(
            f"Compile failed for {variant} {opt_level}:\n{res.stdout}\n{res.stderr}"
        )
    return dt_ms


def compile_uc(variant: str, opt_level: str, out_rbc: Path) -> float:
    shared = read_sources(REPO_ROOT / "experiments/relation/shared/shared_sources.txt")
    common = read_sources(REPO_ROOT / "experiments/relation/usecases/common/common_sources.txt")
    vlow = variant.lower()
    if variant == "V1":
        v = read_sources(REPO_ROOT / "experiments/relation/v1_param/v1_sources.txt")
    elif variant == "V2":
        v = read_sources(REPO_ROOT / "experiments/relation/v2_colwitness/v2_sources.txt")
    elif variant == "V6":
        v = ["experiments/relation/v6_relext/rel_rt.sml", "experiments/relation/v6_relext/v6_parity.sml"]
    elif variant == "V7":
        v = read_sources(REPO_ROOT / "experiments/relation/v7_recext/v7_sources.txt")
    elif variant == "V8":
        v = read_sources(REPO_ROOT / "experiments/relation/v8_hybrid/v8_sources.txt")
    elif variant == "V9":
        v = read_sources(REPO_ROOT / "experiments/relation/v9_hybrid/v9_sources.txt")
    else:
        raise ValueError(f"Unsupported UC compile variant: {variant}")
    uc_file = f"experiments/relation/usecases/{vlow}/uc_{vlow}.sml"
    extra_libs = [
        "--library", "plot", "--library", "svg", "--library", "png",
        "--library", "font", "--library", "draw", "--library", "color",
    ]
    cmd = [
        str(REPO_ROOT / "bin/rune"),
        opt_level,
        *VARIANT_FLAGS[variant],
        *LIBS,
        *extra_libs,
        *shared,
        *common,
        *v,
        uc_file,
        "-o",
        str(out_rbc),
    ]
    t0 = time.monotonic()
    res = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, check=False)
    dt_ms = (time.monotonic() - t0) * 1000.0
    if res.returncode != 0:
        raise RuntimeError(f"UC compile failed for {variant}: {res.stderr}")
    return dt_ms


def iqr(vals: List[float]) -> float:
    if len(vals) < 2:
        return 0.0
    sv = sorted(vals)
    n = len(sv)
    mid = n // 2
    lo = sv[:mid]
    hi = sv[mid + (n % 2):]
    return statistics.median(hi) - statistics.median(lo)


def parse_timed_output(stdout: str) -> Tuple[Optional[float], List[float], Optional[int]]:
    warmup_ms = None
    timed: List[float] = []
    chk: Optional[int] = None
    for line in stdout.splitlines():
        line = line.strip()
        m_w = re.match(r"^WARMUP\s+([0-9.]+)\s+chk=(-?\d+)$", line)
        if m_w:
            warmup_ms = float(m_w.group(1))
            chk = int(m_w.group(2))
            continue
        m_t = re.match(r"^TIMED\s+\d+\s+([0-9.]+)\s+chk=(-?\d+)$", line)
        if m_t:
            timed.append(float(m_t.group(1)))
            chk = int(m_t.group(2))
    return warmup_ms, timed, chk


def parse_split_output(stdout: str) -> Tuple[List[float], List[float], List[float], Optional[int]]:
    builds, lookups, totals = [], [], []
    chk = None
    for line in stdout.splitlines():
        line = line.strip()
        m = re.match(
            r"^TIMED\s+\d+\s+build=([0-9.]+)\s+lookup=([0-9.]+)\s+total=([0-9.]+)\s+chk=(-?\d+)$",
            line,
        )
        if m:
            builds.append(float(m.group(1)))
            lookups.append(float(m.group(2)))
            totals.append(float(m.group(3)))
            chk = int(m.group(4))
    return builds, lookups, totals, chk


def run_timed(
    rbc: Path,
    bench: str,
    scale: int,
    policy: str = "default",
    warmup: int = 1,
    iters: int = 5,
    k: int = 10000,
    timeout_s: int = 45,
) -> Dict[str, object]:
    cmd = [
        str(REPO_ROOT / "bin/runevm"),
        str(rbc),
        "--bench", bench,
        "--scale", str(scale),
        "--policy", policy,
        "--warmup", str(warmup),
        "--iters", str(iters),
        "--k", str(k),
    ]
    try:
        res = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, timeout=timeout_s)
    except subprocess.TimeoutExpired as exc:
        partial_out = exc.stdout.decode("utf-8", errors="replace") if isinstance(exc.stdout, bytes) else (exc.stdout or "")
        wu, timed, chk = parse_timed_output(partial_out)
        note = f"timeout>{timeout_s}s"
        if wu is not None:
            note += f"; warmup={wu:.2f}ms"
        if timed:
            note += f"; partial_runs={len(timed)}"
        return {
            "status": "TIMEOUT",
            "median_ms": None,
            "iqr_ms": None,
            "min_ms": None,
            "max_ms": None,
            "runs": len(timed),
            "warmup_ms": wu,
            "checksum": chk,
            "notes": note,
        }
    if res.returncode != 0:
        err = (res.stderr or res.stdout).strip().splitlines()
        msg = err[-1][:140] if err else f"rc={res.returncode}"
        return {
            "status": "ERROR",
            "median_ms": None,
            "iqr_ms": None,
            "min_ms": None,
            "max_ms": None,
            "runs": 0,
            "warmup_ms": None,
            "checksum": None,
            "notes": msg,
        }
    wu, timed, chk = parse_timed_output(res.stdout)
    if len(timed) < iters:
        return {
            "status": "ERROR",
            "median_ms": None,
            "iqr_ms": None,
            "min_ms": None,
            "max_ms": None,
            "runs": len(timed),
            "warmup_ms": wu,
            "checksum": chk,
            "notes": f"incomplete output ({len(timed)}/{iters})",
        }
    return {
        "status": "OK",
        "median_ms": statistics.median(timed),
        "iqr_ms": iqr(timed),
        "min_ms": min(timed),
        "max_ms": max(timed),
        "runs": len(timed),
        "warmup_ms": wu,
        "checksum": chk,
        "notes": "",
    }


def run_split_timed(
    rbc: Path,
    bench: str,
    scale: int,
    policy: str,
    k: int,
    warmup: int = 1,
    iters: int = 5,
    timeout_s: int = 45,
) -> Dict[str, object]:
    cmd = [
        str(REPO_ROOT / "bin/runevm"),
        str(rbc),
        "--bench", bench,
        "--scale", str(scale),
        "--policy", policy,
        "--warmup", str(warmup),
        "--iters", str(iters),
        "--k", str(k),
    ]
    try:
        res = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, timeout=timeout_s)
    except subprocess.TimeoutExpired:
        return {"status": "TIMEOUT", "notes": f"timeout>{timeout_s}s"}
    if res.returncode != 0:
        return {"status": "ERROR", "notes": (res.stderr or "").strip().splitlines()[-1][:140]}
    builds, lookups, totals, chk = parse_split_output(res.stdout)
    if len(totals) < iters:
        return {"status": "ERROR", "notes": f"incomplete ({len(totals)}/{iters})"}
    return {
        "status": "OK",
        "build_median_ms": statistics.median(builds),
        "build_iqr_ms": iqr(builds),
        "lookup_median_ms": statistics.median(lookups),
        "lookup_iqr_ms": iqr(lookups),
        "total_median_ms": statistics.median(totals),
        "total_iqr_ms": iqr(totals),
        "chk": chk,
        "notes": "",
    }


def parse_count_stats(stderr: str) -> Dict[str, int]:
    out = {
        "instrs": 0, "bytes": 0, "objs": 0,
        "collections": 0, "max_live": 0, "gc_us": 0,
    }
    m_c = re.search(r"count:\s+(\d+)\s+instructions,\s+(\d+)\s+bytes,\s+(\d+)\s+objects", stderr)
    if m_c:
        out["instrs"] = int(m_c.group(1))
        out["bytes"] = int(m_c.group(2))
        out["objs"] = int(m_c.group(3))
    m_s = re.search(
        r"runevm:\s+(\d+)\s+collections,\s+\d+\s+bytes allocated.*?max live\s+(\d+),\s+gc\s+(\d+)\s+us",
        stderr,
    )
    if m_s:
        out["collections"] = int(m_s.group(1))
        out["max_live"] = int(m_s.group(2))
        out["gc_us"] = int(m_s.group(3))
    return out


def run_count(
    rbc: Path,
    bench: str,
    scale: int,
    policy: str = "default",
    k: int = 10000,
    timeout_s: int = 35,
) -> Dict[str, object]:
    base_cmd = [
        str(REPO_ROOT / "bin/runevm"),
        "--count",
        "--stats",
        str(rbc),
        "--bench", bench,
        "--scale", str(scale),
        "--policy", policy,
        "--k", str(k),
    ]
    try:
        r_setup = subprocess.run(
            base_cmd + ["--setup-only"],
            cwd=REPO_ROOT, capture_output=True, text=True, timeout=timeout_s,
        )
        if r_setup.returncode != 0:
            return {"status": "ERROR", "notes": "setup failed"}
        r_full = subprocess.run(
            base_cmd + ["--warmup", "0", "--iters", "1"],
            cwd=REPO_ROOT, capture_output=True, text=True, timeout=timeout_s,
        )
        if r_full.returncode != 0:
            err = (r_full.stderr or "").strip().splitlines()
            return {"status": "ERROR", "notes": err[-1][:140] if err else "count failed"}
    except subprocess.TimeoutExpired:
        return {"status": "TIMEOUT", "notes": f"count timeout>{timeout_s}s"}
    st_s = parse_count_stats(r_setup.stderr)
    st_f = parse_count_stats(r_full.stderr)
    return {
        "status": "OK",
        "total_instrs": st_f["instrs"],
        "setup_instrs": st_s["instrs"],
        "net_instrs": max(0, st_f["instrs"] - st_s["instrs"]),
        "total_bytes": st_f["bytes"],
        "setup_bytes": st_s["bytes"],
        "net_bytes": max(0, st_f["bytes"] - st_s["bytes"]),
        "total_objs": st_f["objs"],
        "setup_objs": st_s["objs"],
        "net_objs": max(0, st_f["objs"] - st_s["objs"]),
        "collections": st_f["collections"],
        "max_live_bytes": st_f["max_live"],
        "gc_us": st_f["gc_us"],
        "notes": "",
    }


# ---- SML Lexer & Ergonomics Analyzer ----

def analyze_sml_file(path: Path) -> Dict[str, int]:
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()
    total_lines = len(lines)
    n = len(text)
    i = 0
    line_idx = 0
    comment_depth = 0
    code_lines = set()
    tokens = 0
    non_ws_chars = 0

    sym_chars = set("!%&$#+-/:<=>?@\\~`^|*")

    while i < n:
        ch = text[i]
        if ch == "\n":
            line_idx += 1
            i += 1
            continue
        if comment_depth > 0:
            if ch == "(" and i + 1 < n and text[i + 1] == "*":
                comment_depth += 1
                i += 2
            elif ch == "*" and i + 1 < n and text[i + 1] == ")":
                comment_depth -= 1
                i += 2
            else:
                i += 1
            continue
        if ch == "(" and i + 1 < n and text[i + 1] == "*":
            comment_depth += 1
            i += 2
            continue
        if ch.isspace():
            i += 1
            continue
        # Real code character!
        code_lines.add(line_idx)
        # String literal
        if ch == '"':
            start_i = i
            i += 1
            while i < n:
                c2 = text[i]
                if c2 == "\n":
                    line_idx += 1
                if c2 == "\\":
                    i += 2
                    continue
                if c2 == '"':
                    i += 1
                    break
                i += 1
            tokens += 1
            non_ws_chars += sum(1 for c in text[start_i:i] if not c.isspace())
            continue
        # Char literal #"x"
        if ch == "#" and i + 1 < n and text[i + 1] == '"':
            start_i = i
            i += 2
            while i < n:
                c2 = text[i]
                if c2 == "\\":
                    i += 2
                    continue
                if c2 == '"':
                    i += 1
                    break
                i += 1
            tokens += 1
            non_ws_chars += sum(1 for c in text[start_i:i] if not c.isspace())
            continue
        # Alphanumeric identifier / keyword / number
        if ch.isalnum() or ch in ("_", "'"):
            start_i = i
            while i < n and (text[i].isalnum() or text[i] in ("_", "'")):
                i += 1
            tokens += 1
            non_ws_chars += (i - start_i)
            continue
        # Symbolic identifier
        if ch in sym_chars:
            start_i = i
            while i < n and text[i] in sym_chars:
                i += 1
            tokens += 1
            non_ws_chars += (i - start_i)
            continue
        # Punctuation
        tokens += 1
        non_ws_chars += 1
        i += 1

    return {
        "total_lines": total_lines,
        "code_loc": len(code_lines),
        "tokens": tokens,
        "non_ws_chars": non_ws_chars,
    }


def count_boilerplate_hits(path: Path) -> int:
    text = path.read_text(encoding="utf-8", errors="replace")
    patterns = [
        r"\bOrdHash\.",
        r"\bCol\.",
        r"\bsimpleSpec\b",
        r"\bmakeSpec\b",
        r"\bV1Rel\.spec\b",
        r"\bSchemaKey\.make\b",
        r"\bSCHEMA\b",
        r"\bSchemaTableFn\b",
        r"\browCodec\b",
        r"\bV5\.codec\b",
        r"\bRelRt\.specOf\b",
        r"\bV7Rel\.key\b",
        r"\bV9Rel\.key\b",
        r"\b_ordHash\b",
        r"\border type\b",
    ]
    return sum(len(re.findall(p, text)) for p in patterns)


def count_compiler_delta() -> Tuple[Tuple[int, int], Tuple[int, int]]:
    """Measure compiler touchpoints & LOC attributable to V6 vs V7."""
    search_dirs = ["lib/compiler", "src", "tools/codecs", "tests/runner/cacheflags.sml"]
    v6_pat = re.compile(r"(TRelation|ERel[A-Z]|DOrderType|experimentalRelations|RelRt|rel_rt|fdset)")
    v7_pat = re.compile(r"(KPolyRec|RowExt|RowRestrict|RowMerge|row_op|ordHash|EOrdHash|ERec[A-Z]|experimentalRecords)")

    v6_files = set()
    v7_files = set()
    v6_lines = 0
    v7_lines = 0

    fdset_path = REPO_ROOT / "lib/compiler/elab/fdset.sml"
    if fdset_path.exists():
        v6_files.add("lib/compiler/elab/fdset.sml")
        v6_lines += analyze_sml_file(fdset_path)["code_loc"]

    for d in search_dirs:
        p = REPO_ROOT / d
        files = [p] if p.is_file() else sorted(p.rglob("*.sml"))
        for f in files:
            rel = str(f.relative_to(REPO_ROOT))
            if rel == "lib/compiler/elab/fdset.sml":
                continue
            lines = f.read_text(encoding="utf-8", errors="replace").splitlines()
            for line in lines:
                s = line.strip()
                if not s or s.startswith("(*"):
                    continue
                if v6_pat.search(s):
                    v6_files.add(rel)
                    v6_lines += 1
                if v7_pat.search(s):
                    v7_files.add(rel)
                    v7_lines += 1

    return (len(v6_files), v6_lines), (len(v7_files), v7_lines)


def collect_ergonomics() -> List[Dict[str, object]]:
    engine_files_map = {
        "V1": [
            "experiments/relation/v1_param/v1_index.sml",
            "experiments/relation/v1_param/v1_rel_sig.sml",
            "experiments/relation/v1_param/v1_rel.sml",
            "experiments/relation/v1_param/v1_window.sml",
        ],
        "V2": [
            "experiments/relation/v2_colwitness/v2_col.sml",
            "experiments/relation/v2_colwitness/v2_expr.sml",
            "experiments/relation/v2_colwitness/v2_rel_sig.sml",
            "experiments/relation/v2_colwitness/v2_rel.sml",
        ],
        "V3": [
            "experiments/relation/v3_columnar/v3_col.sml",
            "experiments/relation/v3_columnar/v3_expr.sml",
            "experiments/relation/v3_columnar/v3_plan.sml",
            "experiments/relation/v3_columnar/v3_opt.sml",
            "experiments/relation/v3_columnar/v3_exec.sml",
            "experiments/relation/v3_columnar/v3_df_sig.sml",
            "experiments/relation/v3_columnar/v3_df.sml",
        ],
        "V4": [
            "experiments/relation/v4_krel/v4_semiring_sig.sml",
            "experiments/relation/v4_krel/v4_semirings.sml",
            "experiments/relation/v4_krel/v4_krel_sig.sml",
            "experiments/relation/v4_krel/v4_krel.sml",
        ],
        "V5": [
            "experiments/relation/v5_wcoj/v5_trie.sml",
            "experiments/relation/v5_wcoj/v5_lftj.sml",
            "experiments/relation/v5_wcoj/v5_datalog.sml",
            "experiments/relation/v5_wcoj/v5_rel_sig.sml",
            "experiments/relation/v5_wcoj/v5_rel.sml",
        ],
        "V6": [
            "experiments/relation/v6_relext/rel_rt.sml",
            "experiments/relation/v6_relext/v6_parity.sml",
        ],
        "V7": [
            "experiments/relation/v7_recext/v7_rel_sig.sml",
            "experiments/relation/v7_recext/v7_rel.sml",
        ],
        "V8": read_sources(REPO_ROOT / "experiments/relation/v8_hybrid/v8_sources.txt"),
        "V9": read_sources(REPO_ROOT / "experiments/relation/v9_hybrid/v9_sources.txt"),
    }

    (v6_cf, v6_cloc), (v7_cf, v7_cloc) = count_compiler_delta()
    rows = []
    for v in VARIANTS:
        vl = v.lower()
        uc_rel = f"experiments/relation/usecases/{vl}/uc_{vl}.sml"
        uc_path = REPO_ROOT / uc_rel
        uc_m = analyze_sml_file(uc_path)
        bp = count_boilerplate_hits(uc_path)

        eng_loc = 0
        eng_tok = 0
        for ef in engine_files_map[v]:
            em = analyze_sml_file(REPO_ROOT / ef)
            eng_loc += em["code_loc"]
            eng_tok += em["tokens"]

        cf = v6_cf if v == "V6" else (v7_cf if v in ("V7", "V9") else 0)
        cloc = v6_cloc if v == "V6" else (v7_cloc if v in ("V7", "V9") else 0)
        notes = "skips UC8 (closed universe)" if v == "V3" else "full UC1-UC8+UC10+UC12"
        rows.append({
            "variant": v,
            "uc_file": uc_rel,
            "uc_total_lines": uc_m["total_lines"],
            "uc_code_loc": uc_m["code_loc"],
            "uc_tokens": uc_m["tokens"],
            "uc_non_ws_chars": uc_m["non_ws_chars"],
            "boilerplate_hits": bp,
            "engine_files": len(engine_files_map[v]),
            "engine_code_loc": eng_loc,
            "engine_tokens": eng_tok,
            "compiler_files_touched": cf,
            "compiler_loc_delta": cloc,
            "notes": notes,
        })
    return rows


def load_csv_rows(path: Path) -> List[Dict[str, object]]:
    if not path.exists():
        return []
    with open(path, "r", newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def load_existing_b12_compile(path: Path) -> Dict[str, Tuple[float, float, float]]:
    out: Dict[str, Tuple[float, float, float]] = {}
    if not path.exists():
        return out
    in_b12 = False
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("## 5."):
            in_b12 = True
            continue
        if in_b12 and line.startswith("## "):
            break
        if in_b12 and line.startswith("| `V"):
            parts = [p.strip() for p in line.strip("|").split("|")]
            if len(parts) >= 4:
                v = parts[0].strip("`")
                try:
                    out[v] = (float(parts[1]), float(parts[2]), float(parts[3]))
                except ValueError:
                    pass
    return out


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--quick", action="store_true", help="Run reduced quick smoke subset")
    parser.add_argument("--skip-counts", action="store_true", help="Skip --count runs")
    parser.add_argument(
        "--merge-variants",
        nargs="+",
        choices=VARIANTS,
        default=None,
        help="Run only specified variants and merge with existing CSVs",
    )
    args = parser.parse_args()

    RESULTS_DIR.mkdir(parents=True, exist_ok=True)
    iters = 2 if args.quick else 5
    warmup = 1

    active_variants = list(args.merge_variants) if args.merge_variants else list(VARIANTS)
    active_set = set(active_variants)
    b12_active = [v for v in B12_VARIANTS if v in active_set]

    existing_b12_compile = load_existing_b12_compile(RESULTS_DIR / "bench_summary.md") if args.merge_variants else {}

    with tempfile.TemporaryDirectory(prefix="rune_m11_bench_") as tmp:
        tmpdir = Path(tmp)
        rbcs_o2: Dict[str, Path] = {}
        rbcs_o0: Dict[str, Path] = {}
        compile_bench_o2: Dict[str, float] = {}
        compile_bench_o0: Dict[str, float] = {}
        compile_uc_o2: Dict[str, float] = {}

        print(f"=== Compiling benchmark drivers (-O2) for {active_variants} ===", flush=True)
        for v in active_variants:
            out = tmpdir / f"bench_{v.lower()}_o2.rbc"
            dt = compile_variant(v, "-O2", out)
            rbcs_o2[v] = out
            compile_bench_o2[v] = dt
            print(f"  {v} (-O2): {dt:.1f} ms", flush=True)

        print(f"=== Measuring B12 compile times (-O0 and UC -O2) for {b12_active} ===", flush=True)
        for v in b12_active:
            out0 = tmpdir / f"bench_{v.lower()}_o0.rbc"
            dt0 = compile_variant(v, "-O0", out0)
            rbcs_o0[v] = out0
            compile_bench_o0[v] = dt0

            # Median of 3 clean compiles for UC modules
            uc_dts = []
            for rep in range(3):
                uc_out = tmpdir / f"uc_{v.lower()}_{rep}.rbc"
                uc_dts.append(compile_uc(v, "-O2", uc_out))
            compile_uc_o2[v] = statistics.median(uc_dts)
            print(
                f"  {v}: bench -O0={dt0:.1f}ms, bench -O2={compile_bench_o2[v]:.1f}ms, UC -O2 median={compile_uc_o2[v]:.1f}ms",
                flush=True,
            )

        # ---- Ergonomics ----
        print("=== Computing ergonomics & LOC/token metrics (V1-V9) ===", flush=True)
        erg_rows = collect_ergonomics()
        with open(RESULTS_DIR / "ergonomics_loc.csv", "w", newline="", encoding="utf-8") as f:
            writer = csv.DictWriter(f, fieldnames=list(erg_rows[0].keys()))
            writer.writeheader()
            writer.writerows(erg_rows)

        # ---- Benchmark matrix ----
        if args.quick:
            specs = [
                ("B1_list", [1000, 10000], "default"),
                ("B1_csv", [1000], "default"),
                ("B2", [10000], "default"),
                ("B3", [10000], "default"),
                ("B4", [100000], "default"),
                ("B5_2way", [10000], "default"),
                ("B5_q5", [5], "default"),
                ("B6_low", [10000], "default"),
                ("B7", [5000], "default"),
                ("B8", [10000], "default"),
                ("B9", [10000], "default"),
                ("B10", [10000], "default"),
                ("B11", [10000], "default"),
            ]
        else:
            specs = [
                ("B1_list", [1000, 10000, 100000, 500000], "default"),
                ("B1_csv", [1000, 10000, 100000, 500000], "default"),
                ("B2", [10000, 100000, 500000], "default"),
                ("B3", [100000], "default"),
                ("B4", [100000], "default"),
                ("B5_2way", [100000], "default"),
                ("B5_q5", [20], "default"),
                ("B6_low", [100000], "default"),
                ("B6_high", [100000], "default"),
                ("B7", [5000, 20000, 50000], "default"),
                ("B8", [100000], "default"),
                ("B9", [100000], "default"),
                ("B10", [50000], "default"),
                ("B11", [50000], "default"),
            ]

        timing_rows: List[Dict[str, object]] = []
        count_rows: List[Dict[str, object]] = []
        if args.merge_variants:
            timing_rows = [
                r for r in load_csv_rows(RESULTS_DIR / "b1_b12_timings.csv")
                if r.get("variant") not in active_set
            ]
            count_rows = [
                r for r in load_csv_rows(RESULTS_DIR / "b1_b12_counts.csv")
                if r.get("variant") not in active_set
            ]

        prior_timeout: set = set()

        print("=== Running sequential timed -O2 + --count benchmarks ===", flush=True)
        for bench, scales, default_pol in specs:
            for sc in scales:
                for v in active_variants:
                    pol = "avl" if (bench == "B4" and v in ("V1", "V7", "V9")) else default_pol
                    k_arg = 10000
                    timeout_t = 20 if (bench, v) in prior_timeout else (55 if sc >= 500000 else 35)
                    print(f"  [TIME] {bench} N={sc} {v} ({pol})...", end="", flush=True)
                    tr = run_timed(rbcs_o2[v], bench, sc, pol, warmup, iters, k_arg, timeout_t)
                    if tr["status"] == "TIMEOUT":
                        prior_timeout.add((bench, v))
                    print(
                        f" {tr['status']} med={tr['median_ms']:.2f}ms" if tr["median_ms"] is not None
                        else f" {tr['status']} ({tr['notes']})",
                        flush=True,
                    )
                    timing_rows.append({
                        "bench": bench,
                        "scale": sc,
                        "variant": v,
                        "policy": pol,
                        "status": tr["status"],
                        "median_ms": f"{tr['median_ms']:.4f}" if tr["median_ms"] is not None else "",
                        "iqr_ms": f"{tr['iqr_ms']:.4f}" if tr["iqr_ms"] is not None else "",
                        "min_ms": f"{tr['min_ms']:.4f}" if tr["min_ms"] is not None else "",
                        "max_ms": f"{tr['max_ms']:.4f}" if tr["max_ms"] is not None else "",
                        "runs": tr["runs"],
                        "warmup_ms": f"{tr['warmup_ms']:.4f}" if tr["warmup_ms"] is not None else "",
                        "checksum": tr["checksum"] if tr["checksum"] is not None else "",
                        "speedup_vs_v1": "",
                        "notes": tr["notes"],
                    })

                    if not args.skip_counts:
                        if tr["status"] != "OK":
                            count_rows.append({
                                "bench": bench, "scale": sc, "variant": v, "policy": pol,
                                "status": tr["status"],
                                "total_instrs": "", "setup_instrs": "", "net_instrs": "",
                                "total_bytes": "", "setup_bytes": "", "net_bytes": "",
                                "total_objs": "", "setup_objs": "", "net_objs": "",
                                "collections": "", "max_live_bytes": "", "gc_us": "",
                                "notes": f"skipped count after timed {tr['status']}: {tr['notes']}",
                            })
                        else:
                            cr = run_count(rbcs_o2[v], bench, sc, pol, k_arg, 30)
                            count_rows.append({
                                "bench": bench, "scale": sc, "variant": v, "policy": pol,
                                "status": cr["status"],
                                "total_instrs": cr.get("total_instrs", ""),
                                "setup_instrs": cr.get("setup_instrs", ""),
                                "net_instrs": cr.get("net_instrs", ""),
                                "total_bytes": cr.get("total_bytes", ""),
                                "setup_bytes": cr.get("setup_bytes", ""),
                                "net_bytes": cr.get("net_bytes", ""),
                                "total_objs": cr.get("total_objs", ""),
                                "setup_objs": cr.get("setup_objs", ""),
                                "net_objs": cr.get("net_objs", ""),
                                "collections": cr.get("collections", ""),
                                "max_live_bytes": cr.get("max_live_bytes", ""),
                                "gc_us": cr.get("gc_us", ""),
                                "notes": cr.get("notes", ""),
                            })

        # ---- B12 (-O0 vs -O2) ----
        b12_scale = 1000
        for v in b12_active:
            t0 = run_timed(rbcs_o0[v], "B12", b12_scale, "default", warmup, iters, 10000, 35)
            t2 = run_timed(rbcs_o2[v], "B12", b12_scale, "default", warmup, iters, 10000, 35)
            c0 = run_count(rbcs_o0[v], "B12", b12_scale, "default", 10000, 30) if not args.skip_counts else {"status": "SKIP"}
            c2 = run_count(rbcs_o2[v], "B12", b12_scale, "default", 10000, 30) if not args.skip_counts else {"status": "SKIP"}
            for opt_tag, tr, cr in [("B12_O0", t0, c0), ("B12_O2", t2, c2)]:
                timing_rows.append({
                    "bench": opt_tag, "scale": b12_scale, "variant": v, "policy": "default",
                    "status": tr["status"],
                    "median_ms": f"{tr['median_ms']:.4f}" if tr["median_ms"] is not None else "",
                    "iqr_ms": f"{tr['iqr_ms']:.4f}" if tr["iqr_ms"] is not None else "",
                    "min_ms": f"{tr['min_ms']:.4f}" if tr["min_ms"] is not None else "",
                    "max_ms": f"{tr['max_ms']:.4f}" if tr["max_ms"] is not None else "",
                    "runs": tr["runs"],
                    "warmup_ms": f"{tr['warmup_ms']:.4f}" if tr["warmup_ms"] is not None else "",
                    "checksum": tr["checksum"] if tr["checksum"] is not None else "",
                    "speedup_vs_v1": "",
                    "notes": tr["notes"],
                })
                if not args.skip_counts and cr.get("status") == "OK":
                    count_rows.append({
                        "bench": opt_tag, "scale": b12_scale, "variant": v, "policy": "default",
                        "status": "OK",
                        "total_instrs": cr["total_instrs"], "setup_instrs": cr["setup_instrs"],
                        "net_instrs": cr["net_instrs"],
                        "total_bytes": cr["total_bytes"], "setup_bytes": cr["setup_bytes"],
                        "net_bytes": cr["net_bytes"],
                        "total_objs": cr["total_objs"], "setup_objs": cr["setup_objs"],
                        "net_objs": cr["net_objs"],
                        "collections": cr["collections"], "max_live_bytes": cr["max_live_bytes"],
                        "gc_us": cr["gc_us"], "notes": "",
                    })

        # Sort timing_rows and count_rows canonically
        bench_order = {b: idx for idx, (b, _, _) in enumerate(specs)}
        bench_order["B12_O0"] = len(specs)
        bench_order["B12_O2"] = len(specs) + 1
        var_order = {v: idx for idx, v in enumerate(VARIANTS)}

        def row_sort_key(r: Dict[str, object]) -> Tuple[int, int, int]:
            return (
                bench_order.get(str(r["bench"]), 999),
                int(r["scale"]),
                var_order.get(str(r["variant"]), 999),
            )

        timing_rows.sort(key=row_sort_key)
        count_rows.sort(key=row_sort_key)

        # Build b12_summary across all B12_VARIANTS from timing_rows + count_rows + compile maps
        b12_summary = []
        for v in B12_VARIANTS:
            t0_row = next((r for r in timing_rows if r["bench"] == "B12_O0" and r["variant"] == v), None)
            t2_row = next((r for r in timing_rows if r["bench"] == "B12_O2" and r["variant"] == v), None)
            c0_row = next((r for r in count_rows if r["bench"] == "B12_O0" and r["variant"] == v), None)
            c2_row = next((r for r in count_rows if r["bench"] == "B12_O2" and r["variant"] == v), None)
            if not (t0_row and t2_row):
                continue
            r0_ms = float(t0_row["median_ms"]) if t0_row["median_ms"] else None
            r2_ms = float(t2_row["median_ms"]) if t2_row["median_ms"] else None
            c0_in = int(c0_row["net_instrs"]) if (c0_row and c0_row.get("net_instrs") not in (None, "")) else None
            c2_in = int(c2_row["net_instrs"]) if (c2_row and c2_row.get("net_instrs") not in (None, "")) else None
            c0_by = int(c0_row["net_bytes"]) if (c0_row and c0_row.get("net_bytes") not in (None, "")) else None
            c2_by = int(c2_row["net_bytes"]) if (c2_row and c2_row.get("net_bytes") not in (None, "")) else None
            if v in compile_bench_o0:
                co0, co2, cuc = compile_bench_o0[v], compile_bench_o2[v], compile_uc_o2[v]
            else:
                co0, co2, cuc = existing_b12_compile.get(v, (0.0, 0.0, 0.0))
            b12_summary.append({
                "variant": v,
                "compile_o0_ms": co0,
                "compile_o2_ms": co2,
                "compile_uc_o2_ms": cuc,
                "run_o0_ms": r0_ms,
                "run_o2_ms": r2_ms,
                "o0_o2_time_ratio": (r0_ms / r2_ms) if (r0_ms and r2_ms) else None,
                "o0_instrs": c0_in,
                "o2_instrs": c2_in,
                "o0_o2_instr_ratio": (c0_in / c2_in) if (c0_in and c2_in) else None,
                "o0_bytes": c0_by,
                "o2_bytes": c2_by,
            })

        # Compute speedup_vs_v1
        v1_medians: Dict[Tuple[str, int], float] = {}
        for r in timing_rows:
            if r["variant"] == "V1" and r["status"] == "OK" and r["median_ms"]:
                v1_medians[(str(r["bench"]), int(r["scale"]))] = float(r["median_ms"])
        for r in timing_rows:
            key = (str(r["bench"]), int(r["scale"]))
            if r["status"] == "OK" and r["median_ms"] and key in v1_medians:
                sp = v1_medians[key] / float(r["median_ms"])
                r["speedup_vs_v1"] = f"{sp:.3f}"

        # ---- B3 Index Ablation ----
        print("=== Running B3 Index Ablation (build + lookup crossover) ===", flush=True)
        ab_scale = 10000 if args.quick else 100000
        k_list = [1, 100, 10000] if args.quick else [1, 10, 100, 1000, 10000]
        ab_configs = [
            ("V1", "avl", "EagerAvl"),
            ("V1", "hash", "EagerHash"),
            ("V1", "lazy", "LazyMemo"),
            ("V2", "default", "LazyMemoCol"),
            ("V5", "default", "TrieRel"),
            ("V6", "default", "selectIndexed"),
            ("V7", "avl", "EagerAvl"),
            ("V7", "hash", "EagerHash"),
            ("V7", "lazy", "LazyMemo"),
            ("V8", "avl", "EagerAvl"),
            ("V8", "hash", "EagerHash"),
            ("V8", "lazy", "LazyMemo"),
            ("V9", "avl", "EagerAvl"),
            ("V9", "hash", "EagerHash"),
            ("V9", "lazy", "LazyMemo"),
        ]
        ab_rows: List[Dict[str, object]] = []
        if args.merge_variants:
            ab_rows = [
                r for r in load_csv_rows(RESULTS_DIR / "b3_index_ablation.csv")
                if r.get("variant") not in active_set
            ]
        ab_timed_out: set = set()
        for v, pol, label in ab_configs:
            if v not in active_set:
                continue
            for k_val in k_list:
                print(f"  [ABL] {v}/{label} N={ab_scale} K={k_val}...", end="", flush=True)
                ab_to = 20 if (v, label) in ab_timed_out else 35
                sr = run_split_timed(rbcs_o2[v], "B3_ablation", ab_scale, pol, k_val, warmup, iters, ab_to)
                if sr["status"] == "TIMEOUT":
                    ab_timed_out.add((v, label))
                cr = (
                    run_count(rbcs_o2[v], "B3_ablation", ab_scale, pol, k_val, 30)
                    if (not args.skip_counts and sr["status"] == "OK" and k_val in (1, 100, 10000))
                    else {}
                )
                if sr["status"] == "OK":
                    print(
                        f" build={sr['build_median_ms']:.2f}ms lookup={sr['lookup_median_ms']:.2f}ms total={sr['total_median_ms']:.2f}ms",
                        flush=True,
                    )
                else:
                    print(f" {sr['status']} ({sr['notes']})", flush=True)
                ab_rows.append({
                    "variant": v,
                    "policy": label,
                    "scale": ab_scale,
                    "k_probes": k_val,
                    "status": sr["status"],
                    "build_median_ms": f"{sr['build_median_ms']:.4f}" if sr.get("build_median_ms") is not None else "",
                    "build_iqr_ms": f"{sr['build_iqr_ms']:.4f}" if sr.get("build_iqr_ms") is not None else "",
                    "lookup_median_ms": f"{sr['lookup_median_ms']:.4f}" if sr.get("lookup_median_ms") is not None else "",
                    "lookup_iqr_ms": f"{sr['lookup_iqr_ms']:.4f}" if sr.get("lookup_iqr_ms") is not None else "",
                    "total_median_ms": f"{sr['total_median_ms']:.4f}" if sr.get("total_median_ms") is not None else "",
                    "total_iqr_ms": f"{sr['total_iqr_ms']:.4f}" if sr.get("total_iqr_ms") is not None else "",
                    "net_instrs": cr.get("net_instrs", ""),
                    "net_bytes": cr.get("net_bytes", ""),
                    "collections": cr.get("collections", ""),
                    "notes": sr.get("notes", ""),
                })

        ab_cfg_order = {(v, lbl): idx for idx, (v, _, lbl) in enumerate(ab_configs)}
        ab_rows.sort(key=lambda r: (ab_cfg_order.get((str(r["variant"]), str(r["policy"])), 999), int(r["k_probes"])))

        # Write CSVs
        t_fields = [
            "bench", "scale", "variant", "policy", "status",
            "median_ms", "iqr_ms", "min_ms", "max_ms", "runs",
            "warmup_ms", "checksum", "speedup_vs_v1", "notes",
        ]
        with open(RESULTS_DIR / "b1_b12_timings.csv", "w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=t_fields)
            w.writeheader()
            w.writerows(timing_rows)

        c_fields = [
            "bench", "scale", "variant", "policy", "status",
            "total_instrs", "setup_instrs", "net_instrs",
            "total_bytes", "setup_bytes", "net_bytes",
            "total_objs", "setup_objs", "net_objs",
            "collections", "max_live_bytes", "gc_us", "notes",
        ]
        with open(RESULTS_DIR / "b1_b12_counts.csv", "w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=c_fields)
            w.writeheader()
            w.writerows(count_rows)

        ab_fields = [
            "variant", "policy", "scale", "k_probes", "status",
            "build_median_ms", "build_iqr_ms", "lookup_median_ms", "lookup_iqr_ms",
            "total_median_ms", "total_iqr_ms", "net_instrs", "net_bytes", "collections", "notes",
        ]
        with open(RESULTS_DIR / "b3_index_ablation.csv", "w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=ab_fields)
            w.writeheader()
            w.writerows(ab_rows)

        write_summary_md(timing_rows, count_rows, ab_rows, erg_rows, b12_summary, iters)
        print(f"=== Wrote results under {RESULTS_DIR} ===", flush=True)


def write_summary_md(
    timing_rows: List[Dict[str, object]],
    count_rows: List[Dict[str, object]],
    ab_rows: List[Dict[str, object]],
    erg_rows: List[Dict[str, object]],
    b12_summary: List[Dict[str, object]],
    iters: int,
) -> None:
    lines: List[str] = [
        "# M11 / M12 Empirical Benchmark & Ergonomics Summary (`V1`–`V9`)",
        "",
        f"- **Compiler / VM:** `bin/rune -O2` + `bin/runevm` (tier-2 JIT), sequential runs, median & IQR of `{iters}` timed runs after 1 warmup, plus `bin/runevm --count --stats`.",
        "",
        "## 1. Geometric Mean Speedup Relative to `V1` (Across All Completed Benchmarks)",
        "",
        "| Variant | Completed / Total | Geomean Speedup vs `V1` (wall-clock) | Geomean Instr Ratio (`V1` / `Vx`) | Geomean Alloc Byte Ratio (`V1` / `Vx`) |",
        "|---|---:|---:|---:|---:|",
    ]

    # Geomean vs V1 over shared completed (bench, scale)
    v1_t = {(str(r["bench"]), int(r["scale"])): float(r["median_ms"]) for r in timing_rows if r["variant"] == "V1" and r["status"] == "OK" and r["median_ms"]}
    v1_i = {(str(r["bench"]), int(r["scale"])): float(r["net_instrs"]) for r in count_rows if r["variant"] == "V1" and r["status"] == "OK" and r["net_instrs"] and float(r["net_instrs"]) > 0}
    v1_b = {(str(r["bench"]), int(r["scale"])): float(r["net_bytes"]) for r in count_rows if r["variant"] == "V1" and r["status"] == "OK" and r["net_bytes"] and float(r["net_bytes"]) > 0}

    total_bench_points = len(set((str(r["bench"]), int(r["scale"])) for r in timing_rows if not str(r["bench"]).startswith("B12")))
    for v in VARIANTS:
        ok_rows = [r for r in timing_rows if r["variant"] == v and r["status"] == "OK" and not str(r["bench"]).startswith("B12")]
        ratios_t = []
        for r in ok_rows:
            k = (str(r["bench"]), int(r["scale"]))
            if k in v1_t and float(r["median_ms"]) > 0:
                ratios_t.append(v1_t[k] / float(r["median_ms"]))
        ratios_i = []
        ratios_b = []
        for r in count_rows:
            if r["variant"] == v and r["status"] == "OK" and not str(r["bench"]).startswith("B12"):
                k = (str(r["bench"]), int(r["scale"]))
                if k in v1_i and r["net_instrs"] and float(r["net_instrs"]) > 0:
                    ratios_i.append(v1_i[k] / float(r["net_instrs"]))
                if k in v1_b and r["net_bytes"] and float(r["net_bytes"]) > 0:
                    ratios_b.append(v1_b[k] / float(r["net_bytes"]))

        def gm(xs: List[float]) -> str:
            if not xs:
                return "-"
            return f"{math.exp(sum(math.log(x) for x in xs) / len(xs)):.2f}x"

        lines.append(f"| `{v}` | {len(ok_rows)} / {total_bench_points} | {gm(ratios_t)} | {gm(ratios_i)} | {gm(ratios_b)} |")

    v_hdr = " | ".join(f"{v} (ms)" if v == "V1" else v for v in VARIANTS)
    v_sep = "---:|" * len(VARIANTS)
    lines.extend([
        "",
        "## 2. Wall-Clock Median (ms) & Speedup Matrix (`B1`–`B11`)",
        "",
        f"| Benchmark | Scale | {v_hdr} |",
        f"|---|---:|{v_sep}",
    ])

    by_bs: Dict[Tuple[str, int], Dict[str, Dict[str, object]]] = {}
    order_bs: List[Tuple[str, int]] = []
    for r in timing_rows:
        if str(r["bench"]).startswith("B12"):
            continue
        k = (str(r["bench"]), int(r["scale"]))
        if k not in by_bs:
            by_bs[k] = {}
            order_bs.append(k)
        by_bs[k][str(r["variant"])] = r

    for b, sc in order_bs:
        cells = []
        for v in VARIANTS:
            r = by_bs[(b, sc)].get(v)
            if not r:
                cells.append("-")
            elif r["status"] != "OK":
                cells.append(f"{r['status']}")
            else:
                ms = float(r["median_ms"])
                sp = r["speedup_vs_v1"]
                if v == "V1":
                    cells.append(f"{ms:.2f}")
                elif sp:
                    cells.append(f"{ms:.2f} ({sp}x)")
                else:
                    cells.append(f"{ms:.2f}")
        lines.append(f"| `{b}` | {sc} | " + " | ".join(cells) + " |")

    c_hdr = " | ".join(VARIANTS)
    lines.extend([
        "",
        "## 3. Deterministic VM Counts (`bin/runevm --count`, Net Instructions / Net MB Allocated)",
        "",
        f"| Benchmark | Scale | {c_hdr} |",
        f"|---|---:|{v_sep}",
    ])

    c_by_bs: Dict[Tuple[str, int], Dict[str, Dict[str, object]]] = {}
    for r in count_rows:
        if str(r["bench"]).startswith("B12"):
            continue
        k = (str(r["bench"]), int(r["scale"]))
        c_by_bs.setdefault(k, {})[str(r["variant"])] = r

    for b, sc in order_bs:
        cells = []
        for v in VARIANTS:
            r = c_by_bs.get((b, sc), {}).get(v)
            if not r:
                cells.append("-")
            elif r["status"] != "OK" or r["net_instrs"] == "":
                cells.append(str(r["status"]))
            else:
                mi = int(r["net_instrs"]) / 1e6
                mb = int(r["net_bytes"]) / (1024.0 * 1024.0)
                cells.append(f"{mi:.1f}M / {mb:.1f}MB")
        lines.append(f"| `{b}` | {sc} | " + " | ".join(cells) + " |")

    lines.extend([
        "",
        "## 4. `B3` Index Policy Ablation (Build + Lookup Crossover at `N = 100k`)",
        "",
        "| Variant / Policy | K Probes | Status | Build (ms) | Lookup (ms) | Total (ms) | Net Instrs | Net Alloc (MB) |",
        "|---|---:|---|---:|---:|---:|---:|---:|",
    ])
    for r in ab_rows:
        ni = f"{int(r['net_instrs'])/1e6:.2f}M" if r["net_instrs"] != "" else "-"
        nb = f"{int(r['net_bytes'])/(1024*1024):.2f}" if r["net_bytes"] != "" else "-"
        lines.append(
            f"| `{r['variant']} / {r['policy']}` | {r['k_probes']} | {r['status']} | "
            f"{r['build_median_ms'] or '-'} | {r['lookup_median_ms'] or '-'} | {r['total_median_ms'] or '-'} | {ni} | {nb} |"
        )

    lines.extend([
        "",
        "## 5. `B12` Compiler Extension Overhead & `-O0` vs `-O2` Evidence-Inlining Ratio",
        "",
        "| Variant | Compile Bench `-O0` (ms) | Compile Bench `-O2` (ms) | Compile UC `-O2` (ms) | Run `-O0` (ms) | Run `-O2` (ms) | `-O0`/`-O2` Time | `-O0`/`-O2` Instrs |",
        "|---|---:|---:|---:|---:|---:|---:|---:|",
    ])
    for b12 in b12_summary:
        r0 = f"{b12['run_o0_ms']:.2f}" if b12["run_o0_ms"] is not None else "-"
        r2 = f"{b12['run_o2_ms']:.2f}" if b12["run_o2_ms"] is not None else "-"
        tr = f"{b12['o0_o2_time_ratio']:.2f}x" if b12["o0_o2_time_ratio"] is not None else "-"
        ir = f"{b12['o0_o2_instr_ratio']:.2f}x" if b12["o0_o2_instr_ratio"] is not None else "-"
        lines.append(
            f"| `{b12['variant']}` | {b12['compile_o0_ms']:.1f} | {b12['compile_o2_ms']:.1f} | "
            f"{b12['compile_uc_o2_ms']:.1f} | {r0} | {r2} | {tr} | {ir} |"
        )

    lines.extend([
        "",
        "## 6. Automated Ergonomics, Token & Compiler Maintenance Audit",
        "",
        "| Variant | UC Code LOC | UC SML Tokens | UC Non-WS Chars | Boilerplate Hits | Engine Files | Engine Code LOC | Compiler Files | Compiler LOC Delta |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|",
    ])
    for r in erg_rows:
        lines.append(
            f"| `{r['variant']}` | {r['uc_code_loc']} | {r['uc_tokens']} | {r['uc_non_ws_chars']} | "
            f"{r['boilerplate_hits']} | {r['engine_files']} | {r['engine_code_loc']} | "
            f"{r['compiler_files_touched']} | {r['compiler_loc_delta']} |"
        )

    (RESULTS_DIR / "bench_summary.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
