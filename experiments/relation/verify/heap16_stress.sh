#!/usr/bin/env bash
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
cd "$REPO_ROOT"

OUT_DIR="$SCRIPT_DIR/out"
TMP_DIR="/tmp/rune_verify_heap16_$$"
mkdir -p "$OUT_DIR" "$TMP_DIR"
trap 'rm -rf "$TMP_DIR" /tmp/rune_verify_scale100k.sqlite' EXIT

HEAP_LIMIT=16777216
LIBS_BASE="--library collections --library pretty --library json --library sqlite --library calendar --library math --library rational --library realinf --library logic --library random --library unicode --library test/unit --library test/property"
LIBS_SCALE="--library collections --library pretty --library json --library sqlite --library calendar --library math --library rational --library realinf --library logic --library random --library unicode"

SHARED_SRCS="$(cat experiments/relation/shared/shared_sources.txt)"
V1_SRCS="$(cat experiments/relation/v1_param/v1_sources.txt)"
V2_SRCS="$(cat experiments/relation/v2_colwitness/v2_sources.txt)"
V3_SRCS="$(cat experiments/relation/v3_columnar/v3_sources.txt)"
V4_SRCS="$(cat experiments/relation/v4_krel/v4_sources.txt)"
V5_SRCS="$(cat experiments/relation/v5_wcoj/v5_sources.txt)"
V7_SRCS="$(cat experiments/relation/v7_recext/v7_sources.txt)"
V8_SRCS="$(cat experiments/relation/v8_hybrid/v8_sources.txt)"
V9_SRCS="$(cat experiments/relation/v9_hybrid/v9_sources.txt)"

echo "Compiling 16 MiB bounded-heap verification binaries (-O2)..."
QC_LAWS_RBC="${PREBUILT_DIR:-$TMP_DIR}/qc_laws.rbc"
QC_LAWS_V6_RBC="${PREBUILT_DIR:-$TMP_DIR}/qc_laws_v6.rbc"
QC_LAWS_V7_RBC="${PREBUILT_DIR:-$TMP_DIR}/qc_laws_v7.rbc"
QC_LAWS_V9_RBC="${PREBUILT_DIR:-$TMP_DIR}/qc_laws_v9.rbc"

if [ ! -f "$QC_LAWS_RBC" ]; then
  ./bin/rune -O2 $LIBS_BASE $SHARED_SRCS $V1_SRCS $V2_SRCS $V3_SRCS $V4_SRCS $V5_SRCS $V8_SRCS \
    experiments/relation/verify/qc_laws.sml -o "$QC_LAWS_RBC" || exit 1
fi
if [ ! -f "$QC_LAWS_V6_RBC" ]; then
  ./bin/rune -O2 --experimental-relations $LIBS_BASE $SHARED_SRCS experiments/relation/v6_relext/rel_rt.sml \
    experiments/relation/verify/qc_laws_v6.sml -o "$QC_LAWS_V6_RBC" || exit 1
fi
if [ ! -f "$QC_LAWS_V7_RBC" ]; then
  ./bin/rune -O2 --experimental-records $LIBS_BASE $SHARED_SRCS $V7_SRCS \
    experiments/relation/verify/qc_laws_v7.sml -o "$QC_LAWS_V7_RBC" || exit 1
fi
if [ ! -f "$QC_LAWS_V9_RBC" ]; then
  ./bin/rune -O2 --experimental-records $LIBS_BASE $SHARED_SRCS $V7_SRCS $V9_SRCS \
    experiments/relation/verify/qc_laws_v9.sml -o "$QC_LAWS_V9_RBC" || exit 1
fi

./bin/rune -O2 $LIBS_BASE $SHARED_SRCS $V1_SRCS experiments/relation/v1_param/v1_tests.sml -o "$TMP_DIR/v1_tests.rbc" || exit 1
./bin/rune -O2 $LIBS_BASE $SHARED_SRCS $V2_SRCS experiments/relation/v2_colwitness/v2_tests.sml -o "$TMP_DIR/v2_tests.rbc" || exit 1
./bin/rune -O2 $LIBS_BASE $SHARED_SRCS $V3_SRCS experiments/relation/v3_columnar/v3_tests.sml -o "$TMP_DIR/v3_tests.rbc" || exit 1
./bin/rune -O2 $LIBS_BASE $SHARED_SRCS $V4_SRCS experiments/relation/v4_krel/v4_tests.sml -o "$TMP_DIR/v4_tests.rbc" || exit 1
./bin/rune -O2 $LIBS_BASE $SHARED_SRCS $V5_SRCS experiments/relation/v5_wcoj/v5_tests.sml -o "$TMP_DIR/v5_tests.rbc" || exit 1
./bin/rune -O2 --experimental-relations $LIBS_BASE $SHARED_SRCS experiments/relation/v6_relext/rel_rt.sml \
  experiments/relation/v6_relext/v6_parity.sml experiments/relation/v6_relext/v6_tests.sml -o "$TMP_DIR/v6_tests.rbc" || exit 1
./bin/rune -O2 --experimental-records $LIBS_BASE $SHARED_SRCS $V7_SRCS \
  experiments/relation/v7_recext/v7_tests.sml -o "$TMP_DIR/v7_tests.rbc" || exit 1
./bin/rune -O2 $LIBS_BASE $SHARED_SRCS $V8_SRCS experiments/relation/v8_hybrid/v8_tests.sml -o "$TMP_DIR/v8_tests.rbc" || exit 1
./bin/rune -O2 --experimental-records $LIBS_BASE $SHARED_SRCS $V9_SRCS experiments/relation/v9_hybrid/v9_tests.sml -o "$TMP_DIR/v9_tests.rbc" || exit 1

./bin/rune -O2 $LIBS_SCALE $SHARED_SRCS $V1_SRCS $V2_SRCS $V3_SRCS $V4_SRCS $V5_SRCS $V8_SRCS \
  experiments/relation/verify/heap16_scale.sml -o "$TMP_DIR/heap16_scale.rbc" || exit 1
./bin/rune -O2 --experimental-relations $LIBS_SCALE $SHARED_SRCS experiments/relation/v6_relext/rel_rt.sml \
  experiments/relation/verify/heap16_scale_v6.sml -o "$TMP_DIR/heap16_scale_v6.rbc" || exit 1
./bin/rune -O2 --experimental-records $LIBS_SCALE $SHARED_SRCS $V7_SRCS \
  experiments/relation/verify/heap16_scale_v7.sml -o "$TMP_DIR/heap16_scale_v7.rbc" || exit 1
./bin/rune -O2 --experimental-records $LIBS_SCALE $SHARED_SRCS $V9_SRCS \
  experiments/relation/verify/heap16_scale_v9.sml -o "$TMP_DIR/heap16_scale_v9.rbc" || exit 1

RESULTS_TSV="$TMP_DIR/results.tsv"
: > "$RESULTS_TSV"
HARD_FAILURES=0

run_one() {
  local label="$1"
  local category="$2"
  local required="$3"
  local rbc="$4"
  shift 4
  local log_out="$TMP_DIR/${label}.out"
  local log_err="$TMP_DIR/${label}.err"
  local t0 t1 elapsed rc
  t0=$(python3 -c 'import time; print(time.monotonic())')
  ./bin/runevm --heap-limit "$HEAP_LIMIT" --stats "$rbc" "$@" >"$log_out" 2>"$log_err"
  rc=$?
  t1=$(python3 -c 'import time; print(time.monotonic())')
  elapsed=$(python3 -c "print(f'{($t1 - $t0):.3f}')")
  printf "%s\t%s\t%s\t%d\t%s\t%s\t%s\n" "$label" "$category" "$required" "$rc" "$elapsed" "$log_out" "$log_err" >> "$RESULTS_TSV"
  if [ "$rc" -ne 0 ] && [ "$required" = "1" ]; then
    HARD_FAILURES=$((HARD_FAILURES + 1))
  fi
  echo "  [$label] rc=$rc elapsed=${elapsed}s"
}

echo "Running under bin/runevm --heap-limit $HEAP_LIMIT --stats..."
run_one "qc_laws" "QuickCheck" 1 "$QC_LAWS_RBC"
run_one "qc_laws_v6" "QuickCheck" 1 "$QC_LAWS_V6_RBC"
run_one "qc_laws_v7" "QuickCheck" 1 "$QC_LAWS_V7_RBC"
run_one "qc_laws_v9" "QuickCheck" 1 "$QC_LAWS_V9_RBC"

run_one "v1_tests" "Unit+QC" 1 "$TMP_DIR/v1_tests.rbc"
run_one "v2_tests" "Unit+QC" 1 "$TMP_DIR/v2_tests.rbc"
run_one "v3_tests" "Unit+QC" 1 "$TMP_DIR/v3_tests.rbc"
run_one "v4_tests" "Unit+QC" 1 "$TMP_DIR/v4_tests.rbc"
run_one "v5_tests" "Unit+QC" 1 "$TMP_DIR/v5_tests.rbc"
run_one "v6_tests" "Unit+QC" 1 "$TMP_DIR/v6_tests.rbc"
run_one "v7_tests" "Unit+QC" 1 "$TMP_DIR/v7_tests.rbc"
run_one "v8_tests" "Unit+QC" 1 "$TMP_DIR/v8_tests.rbc"
run_one "v9_tests" "Unit+QC" 1 "$TMP_DIR/v9_tests.rbc"

run_one "scale100k_init_db" "100k-DB-Init" 1 "$TMP_DIR/heap16_scale.rbc" "INIT"
run_one "scale100k_sqlite_v1" "100k-SQLite" 0 "$TMP_DIR/heap16_scale.rbc" "SQLITE_V1"
run_one "scale100k_sqlite_v2" "100k-SQLite" 0 "$TMP_DIR/heap16_scale.rbc" "SQLITE_V2"
run_one "scale100k_sqlite_v3" "100k-SQLite" 1 "$TMP_DIR/heap16_scale.rbc" "SQLITE_V3"
run_one "scale100k_sqlite_v4" "100k-SQLite" 0 "$TMP_DIR/heap16_scale.rbc" "SQLITE_V4"
run_one "scale100k_sqlite_v5" "100k-SQLite" 0 "$TMP_DIR/heap16_scale.rbc" "SQLITE_V5"
run_one "scale100k_sqlite_v6" "100k-SQLite" 0 "$TMP_DIR/heap16_scale_v6.rbc"
run_one "scale100k_sqlite_v7" "100k-SQLite" 0 "$TMP_DIR/heap16_scale_v7.rbc"
run_one "scale100k_sqlite_v8" "100k-SQLite" 1 "$TMP_DIR/heap16_scale.rbc" "SQLITE_V8"
run_one "scale100k_sqlite_v9" "100k-SQLite" 1 "$TMP_DIR/heap16_scale_v9.rbc"
run_one "scale100k_inmem_v2" "100k-InMem" 1 "$TMP_DIR/heap16_scale.rbc" "INMEM_V2"
run_one "scale100k_inmem_v3" "100k-InMem" 1 "$TMP_DIR/heap16_scale.rbc" "INMEM_V3"
run_one "scale100k_inmem_v8" "100k-InMem" 1 "$TMP_DIR/heap16_scale.rbc" "INMEM_V8"
run_one "rt20k_sqlite_v1" "20k-SQLite-RT" 1 "$TMP_DIR/heap16_scale.rbc" "RT20K_V1"
run_one "rt20k_sqlite_v2" "20k-SQLite-RT" 1 "$TMP_DIR/heap16_scale.rbc" "RT20K_V2"
run_one "rt20k_sqlite_v3" "20k-SQLite-RT" 1 "$TMP_DIR/heap16_scale.rbc" "RT20K_V3"

python3 - "$RESULTS_TSV" "$OUT_DIR/heap16_report.md" "$HEAP_LIMIT" <<'PY'
import re, sys
from pathlib import Path

tsv_path, md_path, heap_limit = sys.argv[1], sys.argv[2], int(sys.argv[3])
rows = []
for line in Path(tsv_path).read_text(encoding="utf-8").splitlines():
    label, cat, req, rc, elapsed, out_p, err_p = line.split("\t")
    rc = int(rc)
    out_txt = Path(out_p).read_text(encoding="utf-8", errors="replace").strip()
    err_txt = Path(err_p).read_text(encoding="utf-8", errors="replace").strip()
    # Summarize output & --stats lines
    stats_lines = [l.strip() for l in err_txt.splitlines() if l.strip()]
    stats_summary = "; ".join(stats_lines[-3:]) if stats_lines else "no stats"
    out_lines = [l.strip() for l in out_txt.splitlines() if l.strip()]
    out_summary = out_lines[-1] if out_lines else "(empty)"
    rows.append((label, cat, req == "1", rc, elapsed, out_summary, stats_summary, err_txt))

md = [
    "# 16 MiB Bounded-Heap Stress Report (`M10`)",
    "",
    f"- **VM Flag:** `bin/runevm --heap-limit {heap_limit} --stats` (`{heap_limit // (1024*1024)} MiB` max semispace)",
    "- **Workloads:** Unified QuickCheck suites (`qc_laws`, `qc_laws_v6`, `qc_laws_v7`, `qc_laws_v9`), variant unit/property suites (`v1_tests`–`v9_tests`), and 100,000-row SQLite round-trip + scan + filter + equijoin + groupBy scale stress (`scale100k_v1`–`v9`).",
    "",
    "| Run | Category | Required | Exit | Wall (s) | Result Summary | VM Heap Stats (`--stats`) |",
    "|---|---|---:|---:|---:|---|---|",
]
for label, cat, req, rc, elapsed, out_sum, stats_sum, _ in rows:
    status = "PASS" if rc == 0 else f"FAIL (rc={rc})"
    req_s = "yes" if req else "probe"
    md.append(f"| `{label}` | {cat} | {req_s} | {status} | {elapsed} | `{out_sum}` | `{stats_sum}` |")

Path(md_path).write_text("\n".join(md) + "\n", encoding="utf-8")
print(f"Wrote {md_path}")
PY

if [ "$HARD_FAILURES" -ne 0 ]; then
  echo "heap16_stress.sh: $HARD_FAILURES required run(s) failed under 16 MiB heap limit" >&2
  exit 1
fi
echo "heap16_stress.sh: all required runs passed under 16 MiB heap limit"
