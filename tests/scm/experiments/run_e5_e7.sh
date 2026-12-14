#!/bin/sh
# Reproducible benchmark runner for Milestone M29:
#   - E5: Real Scheme workloads (direct-style vs full-CPS, ScmInterp, runevm Tiers 0/1/2,
#         -O0 vs -O2, runevm-stack, runeopt native, and host baselines: chezscheme,
#         plt-r6rs, guile --r7rs, chibi-scheme)
#   - E6: Split support layers footprint, startup time, link time, and peak RSS
#         (bin/rscheme.support.layer vs + bin/rscheme.eval.layer)
#   - E7: Separate compilation cold vs warm ScmStore + bin/rscheme.layer snapshot vs --whole
#         on multi-library R7RS and R6RS projects (with byte-identity & incremental edit)
#   - r7rs_benchmarks: Clinger r7rs-benchmarks 20 kernels across all engines & hosts
#
# Usage:
#   sh tests/scm/experiments/run_e5_e7.sh [all|e5|e6|e7|r7rs]
#
# Every compiled program & VM benchmark enforces --heap-limit 536870912 (512 MiB)
# and runs sequentially.

set -eu

MODE="${1:-all}"
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../../.." && pwd)
EXP="$ROOT/tests/scm/experiments"
R7BENCH="$EXP/r7rs_benchmarks"
OUT=$(mktemp -d "${TMPDIR:-/tmp}/rscheme_e5_e7_XXXXXX")
trap 'rm -rf "$OUT"' EXIT

HEAP_CAP=536870912
RUNEVM="$ROOT/bin/runevm"
RUNEVM_STACK="$ROOT/bin/runevm-stack"
RUNEOPT_RBC="$ROOT/bin/runeopt.rbc"
RSCHEME_RBC="$ROOT/bin/rscheme.rbc"
SHARE_DIR="$ROOT/share/rscheme"
SUPPORT_DIR="$ROOT/bin/rscheme.support.layer"
EVAL_DIR="$ROOT/bin/rscheme.eval.layer"
SNAPSHOT_DIR="$ROOT/bin/rscheme.layer"

rscheme_snap() {
  timeout 180 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RSCHEME_RBC" \
    --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" \
    --snapshot "$SNAPSHOT_DIR" "$@"
}

rscheme_nosnap() {
  timeout 180 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RSCHEME_RBC" \
    --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" "$@"
}

runeopt_compile() {
  timeout 180 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RUNEOPT_RBC" --runtime "$ROOT/build" "$@"
}

# Measure median wall_ms (2 decimal places) and median peak RSS (KiB) across N sequential runs,
# saving stdout and stderr from the first run.
# Usage: measure_cmd_err <runs> <stdout_file> <stderr_file> <cmd...>
measure_cmd_err() {
  _runs="$1"
  _out="$2"
  _err="$3"
  shift 3
  python3 - "$_runs" "$_out" "$_err" "$@" <<'PY'
import os, subprocess, sys, time

runs = int(sys.argv[1])
out_path = sys.argv[2]
err_path = sys.argv[3]
cmd = sys.argv[4:]

times = []
rsss = []
first_out = None
for i in range(runs):
    epath = err_path if i == 0 else err_path + ".tmp"
    with open(out_path, "wb") as fout, open(epath, "wb") as ferr:
        t0 = time.perf_counter()
        p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=fout, stderr=ferr)
        _, status, ru = os.wait4(p.pid, 0)
        dt = (time.perf_counter() - t0) * 1000.0
    if not os.WIFEXITED(status) or os.WEXITSTATUS(status) != 0:
        code = os.WEXITSTATUS(status) if os.WIFEXITED(status) else -os.WTERMSIG(status)
        with open(epath, "rb") as ferr:
            sys.stderr.write(f"FAIL ({code}): {' '.join(cmd)}\n{ferr.read().decode(errors='replace')}\n")
        sys.exit(1)
    if i != 0 and os.path.exists(epath):
        os.remove(epath)
    times.append(dt)
    rsss.append(ru.ru_maxrss)
    with open(out_path, "rb") as f:
        cur = f.read()
    if first_out is None:
        first_out = cur
    elif cur != first_out:
        sys.stderr.write(f"Non-deterministic output across runs for {' '.join(cmd)}\n")
        sys.exit(1)

times.sort()
rsss.sort()
mid = runs // 2
print(f"{times[mid]:.2f} {rsss[mid]}")
PY
}

measure_cmd() {
  _runs="$1"
  _out="$2"
  shift 2
  measure_cmd_err "$_runs" "$_out" "${_out}.err" "$@"
}

# Measure a single run (e.g. cold store or incremental edit).
# Usage: measure_once <stdout_file> <stderr_file> <cmd...>
measure_once() {
  _out="$1"
  _err="$2"
  shift 2
  measure_cmd_err 1 "$_out" "$_err" "$@"
}

extract_count() {
  grep 'runevm: count:' "$1" | tail -n 1 | sed 's/.*runevm: count: //'
}

# Convert an R7RS benchmark .scm file into an R6RS .sps file for chezscheme / plt-r6rs.
make_r6rs_shim() {
  _src="$1"
  _dst="$2"
  python3 - "$_src" "$_dst" <<'PY'
import re, sys

src_path, dst_path = sys.argv[1], sys.argv[2]
text = open(src_path, "r", encoding="utf-8").read()

# Strip leading (import ...) form
text_no_imp = re.sub(r'\(import\s+(?:\([^)]*\)\s*)+\)', '', text, count=1)

header = """#!r6rs
(import (rnrs (6))
        (rnrs mutable-pairs (6))
        (rnrs mutable-strings (6))
        (rnrs r5rs (6)))

(define *r7-str-ports* (make-eq-hashtable))
(define (open-output-string)
  (call-with-values open-string-output-port
    (lambda (p extract)
      (hashtable-set! *r7-str-ports* p extract)
      p)))
(define (get-output-string p)
  ((hashtable-ref *r7-str-ports* p #f)))
(define (write-string s p) (put-string p s))
(define (open-input-string s) (open-string-input-port s))
"""
open(dst_path, "w", encoding="utf-8").write(header + text_no_imp)
PY
}

# ============================================================================
# E5: Real Scheme Workloads & Direct-Style vs Full-CPS + Host Baselines
# ============================================================================
run_e5() {
  echo "========================================================================"
  echo "EXPERIMENT E5: Real Scheme Workloads & Direct-Style vs Full-CPS"
  echo "========================================================================"
  echo "Host: $(uname -srm), VM heap cap: ${HEAP_CAP} bytes, median of 3 sequential runs"
  if command -v chezscheme >/dev/null 2>&1; then echo "chezscheme: $(chezscheme --version 2>&1 | head -n 1)"; fi
  if command -v plt-r6rs >/dev/null 2>&1; then echo "racket: $(racket --version 2>&1 | head -n 1)"; fi
  if command -v guile >/dev/null 2>&1; then echo "guile: $(guile --version 2>&1 | head -n 1)"; fi
  if command -v chibi-scheme >/dev/null 2>&1; then echo "chibi-scheme: $(chibi-scheme -V 2>&1 | head -n 1)"; fi
  echo ""

  E5_LIST="e5_numeric e5_numeric_cps e5_hof e5_alloc e5_callcc e5_io_str"

  for name in $E5_LIST; do
    src="$EXP/$name.scm"
    rscheme_snap --no-store --language=r7rs-small -O2 "$src" -o "$OUT/$name.o2.rbc"
    rscheme_snap --no-store --language=r7rs-small -O0 "$src" -o "$OUT/$name.o0.rbc"
    rscheme_snap --no-store --language=r7rs-small -O2 --target=stack "$src" -o "$OUT/$name.stk.rbc"

    has_native=0
    if runeopt_compile "$OUT/$name.stk.rbc" -o "$OUT/$name.native" 2>/dev/null; then
      has_native=1
    fi

    m_interp=$(measure_cmd 3 "$OUT/$name.interp.out" timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --snapshot "$SNAPSHOT_DIR" --no-store --language=r7rs-small "$src")
    m_t2=$(measure_cmd 3 "$OUT/$name.t2.out" timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/$name.o2.rbc")
    m_t2_o0=$(measure_cmd 3 "$OUT/$name.o0.out" timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/$name.o0.rbc")
    m_t1=$(measure_cmd 3 "$OUT/$name.t1.out" timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=baseline "$OUT/$name.o2.rbc")
    m_t0=$(measure_cmd 3 "$OUT/$name.t0.out" timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=off "$OUT/$name.o2.rbc")
    m_stk=$(measure_cmd 3 "$OUT/$name.stk.out" timeout 120 "$RUNEVM_STACK" --heap-limit "$HEAP_CAP" "$OUT/$name.stk.rbc")

    diff -u "$OUT/$name.interp.out" "$OUT/$name.t2.out"
    diff -u "$OUT/$name.t2.out" "$OUT/$name.o0.out"
    diff -u "$OUT/$name.t2.out" "$OUT/$name.t1.out"
    diff -u "$OUT/$name.t2.out" "$OUT/$name.t0.out"
    diff -u "$OUT/$name.t2.out" "$OUT/$name.stk.out"

    if [ "$has_native" -eq 1 ]; then
      m_nat=$(measure_cmd 3 "$OUT/$name.nat.out" timeout 120 "$OUT/$name.native")
      diff -u "$OUT/$name.t2.out" "$OUT/$name.nat.out"
    else
      m_nat="N/A 0"
    fi

    timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt --count "$OUT/$name.o2.rbc" > "$OUT/$name.o2.cnt" 2>&1
    timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt --count "$OUT/$name.o0.rbc" > "$OUT/$name.o0.cnt" 2>&1
    cnt_o2=$(extract_count "$OUT/$name.o2.cnt")
    cnt_o0=$(extract_count "$OUT/$name.o0.cnt")

    make_r6rs_shim "$src" "$OUT/$name.sps"
    if command -v chezscheme >/dev/null 2>&1; then
      m_chez=$(measure_cmd 3 "$OUT/$name.chez.out" timeout 120 chezscheme --program "$OUT/$name.sps")
      diff -u "$OUT/$name.t2.out" "$OUT/$name.chez.out"
    else
      m_chez="N/A 0"
    fi
    if command -v plt-r6rs >/dev/null 2>&1; then
      m_plt=$(measure_cmd 3 "$OUT/$name.plt.out" timeout 120 plt-r6rs "$OUT/$name.sps")
      diff -u "$OUT/$name.t2.out" "$OUT/$name.plt.out"
    else
      m_plt="N/A 0"
    fi
    if command -v guile >/dev/null 2>&1; then
      m_guile=$(measure_cmd 3 "$OUT/$name.guile.out" timeout 120 guile --no-auto-compile -q --r7rs "$src")
      diff -u "$OUT/$name.t2.out" "$OUT/$name.guile.out"
    else
      m_guile="N/A 0"
    fi
    if command -v chibi-scheme >/dev/null 2>&1; then
      m_chibi=$(measure_cmd 3 "$OUT/$name.chibi.out" timeout 120 chibi-scheme "$src")
      diff -u "$OUT/$name.t2.out" "$OUT/$name.chibi.out"
    else
      m_chibi="N/A 0"
    fi

    chk=$(head -n 1 "$OUT/$name.t2.out")
    echo "E5 | $name | $chk"
    echo "   ScmInterp:   wall=$(echo "$m_interp" | awk '{print $1}')ms rss=$(echo "$m_interp" | awk '{print $2}')KiB"
    echo "   Tier2 (-O2): wall=$(echo "$m_t2" | awk '{print $1}')ms rss=$(echo "$m_t2" | awk '{print $2}')KiB | $cnt_o2"
    echo "   Tier2 (-O0): wall=$(echo "$m_t2_o0" | awk '{print $1}')ms rss=$(echo "$m_t2_o0" | awk '{print $2}')KiB | $cnt_o0"
    echo "   Tier1 (-O2): wall=$(echo "$m_t1" | awk '{print $1}')ms | Tier0 (-O2): wall=$(echo "$m_t0" | awk '{print $1}')ms"
    echo "   Stack (-O2): wall=$(echo "$m_stk" | awk '{print $1}')ms rss=$(echo "$m_stk" | awk '{print $2}')KiB"
    echo "   runeopt:     wall=$(echo "$m_nat" | awk '{print $1}')ms rss=$(echo "$m_nat" | awk '{print $2}')KiB"
    echo "   Hosts:       chez=$(echo "$m_chez" | awk '{print $1}')ms ($(echo "$m_chez" | awk '{print $2}')KiB) | plt-r6rs=$(echo "$m_plt" | awk '{print $1}')ms ($(echo "$m_plt" | awk '{print $2}')KiB) | guile=$(echo "$m_guile" | awk '{print $1}')ms ($(echo "$m_guile" | awk '{print $2}')KiB) | chibi=$(echo "$m_chibi" | awk '{print $1}')ms ($(echo "$m_chibi" | awk '{print $2}')KiB)"
  done
  echo ""
}

# ============================================================================
# E6: Split Support Layers Footprint, Startup, Link Time & RSS
# ============================================================================
run_e6() {
  echo "========================================================================"
  echo "EXPERIMENT E6: Split Support Layers Footprint & Startup Audit"
  echo "========================================================================"
  rbc_bytes=$(wc -c < "$RSCHEME_RBC" | tr -d ' ')
  sup_bytes=$(du -sb "$SUPPORT_DIR" | awk '{print $1}')
  sup_reg_bytes=$(du -sb "$SUPPORT_DIR/registers" | awk '{print $1}')
  sup_stk_bytes=$(du -sb "$SUPPORT_DIR/stack" | awk '{print $1}')
  sup_reg_units=$(wc -l < "$SUPPORT_DIR/registers/units" | tr -d ' ')
  sup_stk_units=$(wc -l < "$SUPPORT_DIR/stack/units" | tr -d ' ')
  ev_bytes=$(du -sb "$EVAL_DIR" | awk '{print $1}')
  ev_reg_bytes=$(du -sb "$EVAL_DIR/registers" | awk '{print $1}')
  ev_stk_bytes=$(du -sb "$EVAL_DIR/stack" | awk '{print $1}')
  ev_reg_units=$(wc -l < "$EVAL_DIR/registers/units" | tr -d ' ')
  ev_stk_units=$(wc -l < "$EVAL_DIR/stack/units" | tr -d ' ')
  snap_bytes=$(du -sb "$SNAPSHOT_DIR" | awk '{print $1}')

  echo "Disk sizes:"
  echo "  bin/rscheme.rbc           = ${rbc_bytes} B"
  echo "  bin/rscheme.support.layer = ${sup_bytes} B (registers=${sup_reg_bytes} B / ${sup_reg_units} units, stack=${sup_stk_bytes} B / ${sup_stk_units} units)"
  echo "  bin/rscheme.eval.layer    = ${ev_bytes} B (registers=${ev_reg_bytes} B / ${ev_reg_units} units, stack=${ev_stk_bytes} B / ${ev_stk_units} units)"
  echo "  bin/rscheme.layer         = ${snap_bytes} B"
  echo ""

  for prog in e6_noeval_r7 e6_noeval_r5; do
    case "$prog" in
      *_r5) lang="--language=r5rs" ;;
      *)    lang="--language=r7rs-small" ;;
    esac
    if timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RSCHEME_RBC" \
         --share "$SHARE_DIR" --support "$SUPPORT_DIR" \
         --eval-support "$OUT/nonexistent_eval_layer" \
         --snapshot "$SNAPSHOT_DIR" --no-store "$lang" -O2 "$EXP/$prog.scm" -o "$OUT/$prog.verify.rbc"; then
      echo "GATE OK: $prog linked cleanly without eval.layer"
    else
      echo "GATE FAIL: $prog unexpectedly required eval.layer"
      exit 1
    fi
  done

  for prog in e6_eval_r7 e6_eval_r5; do
    case "$prog" in
      *_r5) lang="--language=r5rs" ;;
      *)    lang="--language=r7rs-small" ;;
    esac
    if timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RSCHEME_RBC" \
         --share "$SHARE_DIR" --support "$SUPPORT_DIR" \
         --eval-support "$OUT/nonexistent_eval_layer" \
         --snapshot "$SNAPSHOT_DIR" --no-store "$lang" -O2 "$EXP/$prog.scm" -o "$OUT/$prog.fail.rbc" 2>/dev/null; then
      echo "GATE FAIL: $prog succeeded without eval.layer"
      exit 1
    else
      echo "GATE OK: $prog properly detected missing eval.layer"
    fi
  done
  echo ""

  for prog in e6_noeval_r7 e6_eval_r7 e6_noeval_r5 e6_eval_r5; do
    case "$prog" in
      *_r5) lang="--language=r5rs" ;;
      *)    lang="--language=r7rs-small" ;;
    esac
    src="$EXP/$prog.scm"

    m_creg=$(measure_cmd_err 3 "$OUT/$prog.creg.out" "$OUT/$prog.creg.log" env RSCHEME_INSTRUCTIONS=1 timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --snapshot "$SNAPSHOT_DIR" --no-store "$lang" -O2 --target=registers "$src" -o "$OUT/$prog.reg.rbc")
    ins_creg=$(grep 'rscheme: .* instructions' "$OUT/$prog.creg.log" | tail -n 1 | awk '{print $2}')

    m_cstk=$(measure_cmd_err 3 "$OUT/$prog.cstk.out" "$OUT/$prog.cstk.log" env RSCHEME_INSTRUCTIONS=1 timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --snapshot "$SNAPSHOT_DIR" --no-store "$lang" -O2 --target=stack "$src" -o "$OUT/$prog.stk.rbc")
    ins_cstk=$(grep 'rscheme: .* instructions' "$OUT/$prog.cstk.log" | tail -n 1 | awk '{print $2}')

    sz_reg=$(wc -c < "$OUT/$prog.reg.rbc" | tr -d ' ')
    sz_stk=$(wc -c < "$OUT/$prog.stk.rbc" | tr -d ' ')

    m_t2=$(measure_cmd 5 "$OUT/$prog.t2.out" timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/$prog.reg.rbc")
    m_t0=$(measure_cmd 5 "$OUT/$prog.t0.out" timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=off "$OUT/$prog.reg.rbc")
    m_st=$(measure_cmd 5 "$OUT/$prog.st.out" timeout 60 "$RUNEVM_STACK" --heap-limit "$HEAP_CAP" "$OUT/$prog.stk.rbc")

    timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt --count "$OUT/$prog.reg.rbc" > "$OUT/$prog.reg.cnt" 2>&1
    cnt_reg=$(extract_count "$OUT/$prog.reg.cnt")
    timeout 60 "$RUNEVM_STACK" --heap-limit "$HEAP_CAP" --count "$OUT/$prog.stk.rbc" > "$OUT/$prog.stk.cnt" 2>&1
    cnt_stk=$(grep 'runevm-stack: count:' "$OUT/$prog.stk.cnt" | tail -n 1 | sed 's/.*runevm-stack: count: //' || true)

    nat_info="N/A"
    if runeopt_compile "$OUT/$prog.stk.rbc" -o "$OUT/$prog.native" 2>/dev/null; then
      sz_nat=$(wc -c < "$OUT/$prog.native" | tr -d ' ')
      m_nat=$(measure_cmd 5 "$OUT/$prog.nat.out" timeout 60 "$OUT/$prog.native")
      nat_info="size=${sz_nat}B wall=$(echo "$m_nat" | awk '{print $1}')ms rss=$(echo "$m_nat" | awk '{print $2}')KiB"
    fi

    echo "E6 | $prog ($lang)"
    echo "   registers: rbc=${sz_reg} B | compile=$(echo "$m_creg" | awk '{print $1}')ms (${ins_creg} ins, $(echo "$m_creg" | awk '{print $2}')KiB) | startup T2=$(echo "$m_t2" | awk '{print $1}')ms ($(echo "$m_t2" | awk '{print $2}')KiB) | T0=$(echo "$m_t0" | awk '{print $1}')ms | $cnt_reg"
    echo "   stack:     rbc=${sz_stk} B | compile=$(echo "$m_cstk" | awk '{print $1}')ms (${ins_cstk} ins, $(echo "$m_cstk" | awk '{print $2}')KiB) | startup=$(echo "$m_st" | awk '{print $1}')ms ($(echo "$m_st" | awk '{print $2}')KiB) | $cnt_stk"
    echo "   runeopt:   $nat_info"
  done
  echo ""
}

# ============================================================================
# E7: Separate Compilation, Macro Serialization & Snapshot Speed (R7RS & R6RS)
# ============================================================================
# Note: bin/rscheme compiler invokes runevm without --heap-limit on large multi-library
# R6RS builds (where monolithic ScmToMid+Regs peaks ~892 MB RSS on link misses), while
# every compiled .rbc execution enforces --heap-limit 536870912.
run_e7_project() {
  _tag="$1"
  _lang="$2"
  _extra="$3"
  _src_dir="$4"
  _edit_file="$5"
  _edit_pat="$6"
  _edit_rep="$7"

  _work="$OUT/${_tag}_work"
  cp -r "$_src_dir" "$_work"
  _main="$_work/main.scm"

  echo "--- $_tag ($_lang $_extra) ---"

  # 1. --whole (bypass store and snapshot)
  _m_whole=$(measure_cmd_err 3 "$OUT/${_tag}_whole.out" "$OUT/${_tag}_whole.log" env RSCHEME_INSTRUCTIONS=1 timeout 180 "$RUNEVM" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --whole --show-units $_lang $_extra -I "$_work" -O2 "$_main" -o "$OUT/${_tag}_whole.rbc")
  _i_whole=$(grep 'rscheme: .* instructions' "$OUT/${_tag}_whole.log" | tail -n 1 | awk '{print $2}')
  _c_whole=$(grep -c ': compiled' "$OUT/${_tag}_whole.log" || true)
  _h_whole=$(grep -c ': cached' "$OUT/${_tag}_whole.log" || true)
  _sz_rbc=$(wc -c < "$OUT/${_tag}_whole.rbc" | tr -d ' ')
  echo "E7 | $_tag | --whole              | wall=$(echo "$_m_whole" | awk '{print $1}')ms | rss=$(echo "$_m_whole" | awk '{print $2}')KiB | ins=${_i_whole} | compiled=${_c_whole} cached=${_h_whole} | rbc=${_sz_rbc}B"

  # 2. Cold store (NO snapshot)
  rm -rf "$OUT/${_tag}_st_cold"
  _m_cold=$(measure_once "$OUT/${_tag}_cold.out" "$OUT/${_tag}_cold.log" env RSCHEME_INSTRUCTIONS=1 timeout 180 "$RUNEVM" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --store "$OUT/${_tag}_st_cold" --show-units $_lang $_extra -I "$_work" -O2 "$_main" -o "$OUT/${_tag}_cold.rbc")
  _i_cold=$(grep 'rscheme: .* instructions' "$OUT/${_tag}_cold.log" | tail -n 1 | awk '{print $2}')
  _c_cold=$(grep -c ': compiled' "$OUT/${_tag}_cold.log" || true)
  _h_cold=$(grep -c ': cached' "$OUT/${_tag}_cold.log" || true)
  echo "E7 | $_tag | cold (no snapshot)   | wall=$(echo "$_m_cold" | awk '{print $1}')ms | rss=$(echo "$_m_cold" | awk '{print $2}')KiB | ins=${_i_cold} | compiled=${_c_cold} cached=${_h_cold}"

  # 3. Snapshot + cold overlay store
  rm -rf "$OUT/${_tag}_st_snap"
  _m_snap=$(measure_once "$OUT/${_tag}_snap.out" "$OUT/${_tag}_snap.log" env RSCHEME_INSTRUCTIONS=1 timeout 180 "$RUNEVM" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/${_tag}_st_snap" --show-units $_lang $_extra -I "$_work" -O2 "$_main" -o "$OUT/${_tag}_snap.rbc")
  _i_snap=$(grep 'rscheme: .* instructions' "$OUT/${_tag}_snap.log" | tail -n 1 | awk '{print $2}')
  _c_snap=$(grep -c ': compiled' "$OUT/${_tag}_snap.log" || true)
  _h_snap=$(grep -c ': cached' "$OUT/${_tag}_snap.log" || true)
  echo "E7 | $_tag | snapshot + cold      | wall=$(echo "$_m_snap" | awk '{print $1}')ms | rss=$(echo "$_m_snap" | awk '{print $2}')KiB | ins=${_i_snap} | compiled=${_c_snap} cached=${_h_snap}"

  # 4. Warm (snapshot + warm store, all cached + link memo)
  _m_warm=$(measure_cmd_err 3 "$OUT/${_tag}_warm.out" "$OUT/${_tag}_warm.log" env RSCHEME_INSTRUCTIONS=1 timeout 180 "$RUNEVM" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/${_tag}_st_snap" --show-units $_lang $_extra -I "$_work" -O2 "$_main" -o "$OUT/${_tag}_warm.rbc")
  _i_warm=$(grep 'rscheme: .* instructions' "$OUT/${_tag}_warm.log" | tail -n 1 | awk '{print $2}')
  _c_warm=$(grep -c ': compiled' "$OUT/${_tag}_warm.log" || true)
  _h_warm=$(grep -c ': cached' "$OUT/${_tag}_warm.log" || true)
  echo "E7 | $_tag | warm (all cached)    | wall=$(echo "$_m_warm" | awk '{print $1}')ms | rss=$(echo "$_m_warm" | awk '{print $2}')KiB | ins=${_i_warm} | compiled=${_c_warm} cached=${_h_warm}"

  # Verify byte-identity across --whole, cold, snapshot, warm
  if cmp -s "$OUT/${_tag}_whole.rbc" "$OUT/${_tag}_cold.rbc" && \
     cmp -s "$OUT/${_tag}_whole.rbc" "$OUT/${_tag}_snap.rbc" && \
     cmp -s "$OUT/${_tag}_whole.rbc" "$OUT/${_tag}_warm.rbc"; then
    echo "E7 | $_tag | byte-identity        | PASS (--whole == cold == snapshot == warm, ${_sz_rbc} B)"
  else
    echo "E7 | $_tag | byte-identity        | FAIL"
    exit 1
  fi
  _out_before=$("$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/${_tag}_whole.rbc")

  # 5. Incremental single-library body edit
  sed -i "s/${_edit_pat}/${_edit_rep}/" "$_work/$_edit_file"
  _m_inc=$(measure_once "$OUT/${_tag}_inc.out" "$OUT/${_tag}_inc.log" env RSCHEME_INSTRUCTIONS=1 timeout 180 "$RUNEVM" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/${_tag}_st_snap" --show-units $_lang $_extra -I "$_work" -O2 "$_main" -o "$OUT/${_tag}_inc.rbc")
  _i_inc=$(grep 'rscheme: .* instructions' "$OUT/${_tag}_inc.log" | tail -n 1 | awk '{print $2}')
  _c_inc=$(grep -c ': compiled' "$OUT/${_tag}_inc.log" || true)
  _h_inc=$(grep -c ': cached' "$OUT/${_tag}_inc.log" || true)
  echo "E7 | $_tag | incr body edit       | wall=$(echo "$_m_inc" | awk '{print $1}')ms | rss=$(echo "$_m_inc" | awk '{print $2}')KiB | ins=${_i_inc} | compiled=${_c_inc} cached=${_h_inc}"
  grep 'rscheme: unit\|rscheme: link' "$OUT/${_tag}_inc.log" | sed 's/^/     /'

  timeout 180 "$RUNEVM" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --whole $_lang $_extra -I "$_work" -O2 "$_main" -o "$OUT/${_tag}_inc_whole.rbc"
  if cmp -s "$OUT/${_tag}_inc.rbc" "$OUT/${_tag}_inc_whole.rbc"; then
    echo "E7 | $_tag | incr byte-identity   | PASS (incr == --whole)"
  else
    echo "E7 | $_tag | incr byte-identity   | FAIL"
    exit 1
  fi
  _out_after=$("$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/${_tag}_inc.rbc")
  echo "E7 | $_tag | output before->after | ${_out_before} -> ${_out_after}"

  # 6. --check-only comparison (--whole vs snapshot+cold vs warm)
  _mc_w=$(measure_cmd_err 3 "$OUT/${_tag}_cw.out" "$OUT/${_tag}_cw.log" env RSCHEME_INSTRUCTIONS=1 timeout 180 "$RUNEVM" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --whole --check-only $_lang $_extra -I "$_work" "$_main")
  _ic_w=$(grep 'rscheme: .* instructions' "$OUT/${_tag}_cw.log" | tail -n 1 | awk '{print $2}')

  rm -rf "$OUT/${_tag}_st_chk"
  _mc_s=$(measure_once "$OUT/${_tag}_cs.out" "$OUT/${_tag}_cs.log" env RSCHEME_INSTRUCTIONS=1 timeout 180 "$RUNEVM" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/${_tag}_st_chk" --check-only $_lang $_extra -I "$_work" "$_main")
  _ic_s=$(grep 'rscheme: .* instructions' "$OUT/${_tag}_cs.log" | tail -n 1 | awk '{print $2}')

  _mc_wm=$(measure_cmd_err 3 "$OUT/${_tag}_cwm.out" "$OUT/${_tag}_cwm.log" env RSCHEME_INSTRUCTIONS=1 timeout 180 "$RUNEVM" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/${_tag}_st_chk" --check-only $_lang $_extra -I "$_work" "$_main")
  _ic_wm=$(grep 'rscheme: .* instructions' "$OUT/${_tag}_cwm.log" | tail -n 1 | awk '{print $2}')

  echo "E7 | $_tag | --check-only         | whole=$(echo "$_mc_w" | awk '{print $1}')ms (${_ic_w} ins) | snap+cold=$(echo "$_mc_s" | awk '{print $1}')ms (${_ic_s} ins) | warm=$(echo "$_mc_wm" | awk '{print $1}')ms (${_ic_wm} ins)"
  echo ""
}

run_e7() {
  echo "========================================================================"
  echo "EXPERIMENT E7: Separate Compilation, Macro Serialization & Snapshot"
  echo "========================================================================"
  run_e7_project "E7A-R7RS" "--language=r7rs-small" "" "$EXP/e7_r7rs" "e7/stats.sld" "fib-iter 12" "fib-iter 13"
  run_e7_project "E7B-R6RS" "--language=r6rs" "--phasing=explicit" "$EXP/e7_r6rs" "e7/ops.sls" "(\* i i)" "(* i i 2)"
}

# ============================================================================
# Clinger r7rs-benchmarks (20 kernels)
# ============================================================================
run_r7rs() {
  echo "========================================================================"
  echo "CLINGER r7rs-benchmarks (20 R7RS-small kernels)"
  echo "========================================================================"
  echo "VM heap cap: ${HEAP_CAP} bytes, median of 3 sequential runs"
  echo ""

  for src in "$R7BENCH"/*.scm; do
    name=$(basename "$src" .scm)
    exp="$R7BENCH/$name.expected"

    rscheme_snap --no-store --language=r7rs-small -O2 "$src" -o "$OUT/r7_$name.reg.rbc"
    rscheme_snap --no-store --language=r7rs-small -O2 --target=stack "$src" -o "$OUT/r7_$name.stk.rbc"

    has_nat=0
    if runeopt_compile "$OUT/r7_$name.stk.rbc" -o "$OUT/r7_$name.native" 2>/dev/null; then
      has_nat=1
    fi

    m_interp=$(measure_cmd 3 "$OUT/r7_$name.interp.out" timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RSCHEME_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --snapshot "$SNAPSHOT_DIR" --no-store --language=r7rs-small "$src")
    m_t2=$(measure_cmd 3 "$OUT/r7_$name.t2.out" timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/r7_$name.reg.rbc")
    m_stk=$(measure_cmd 3 "$OUT/r7_$name.stk.out" timeout 120 "$RUNEVM_STACK" --heap-limit "$HEAP_CAP" "$OUT/r7_$name.stk.rbc")

    diff -u "$OUT/r7_$name.interp.out" "$OUT/r7_$name.t2.out"
    diff -u "$OUT/r7_$name.t2.out" "$OUT/r7_$name.stk.out"
    if [ -f "$exp" ]; then
      diff -u "$exp" "$OUT/r7_$name.t2.out"
    fi

    if [ "$has_nat" -eq 1 ]; then
      m_nat=$(measure_cmd 3 "$OUT/r7_$name.nat.out" timeout 120 "$OUT/r7_$name.native")
      diff -u "$OUT/r7_$name.t2.out" "$OUT/r7_$name.nat.out"
    else
      m_nat="N/A 0"
    fi

    timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt --count "$OUT/r7_$name.reg.rbc" > "$OUT/r7_$name.cnt" 2>&1
    cnt=$(extract_count "$OUT/r7_$name.cnt")

    make_r6rs_shim "$src" "$OUT/r7_$name.sps"
    if command -v chezscheme >/dev/null 2>&1; then
      m_chez=$(measure_cmd 3 "$OUT/r7_$name.chez.out" timeout 120 chezscheme --program "$OUT/r7_$name.sps")
      diff -u "$OUT/r7_$name.t2.out" "$OUT/r7_$name.chez.out"
    else
      m_chez="N/A 0"
    fi
    if command -v plt-r6rs >/dev/null 2>&1; then
      m_plt=$(measure_cmd 3 "$OUT/r7_$name.plt.out" timeout 120 plt-r6rs "$OUT/r7_$name.sps")
      diff -u "$OUT/r7_$name.t2.out" "$OUT/r7_$name.plt.out"
    else
      m_plt="N/A 0"
    fi
    if command -v guile >/dev/null 2>&1; then
      m_guile=$(measure_cmd 3 "$OUT/r7_$name.guile.out" timeout 120 guile --no-auto-compile -q --r7rs "$src")
      diff -u "$OUT/r7_$name.t2.out" "$OUT/r7_$name.guile.out"
    else
      m_guile="N/A 0"
    fi
    if command -v chibi-scheme >/dev/null 2>&1; then
      m_chibi=$(measure_cmd 3 "$OUT/r7_$name.chibi.out" timeout 120 chibi-scheme "$src")
      diff -u "$OUT/r7_$name.t2.out" "$OUT/r7_$name.chibi.out"
    else
      m_chibi="N/A 0"
    fi

    ans=$(head -n 1 "$OUT/r7_$name.t2.out")
    echo "R7RS | $name | $ans | Interp=$(echo "$m_interp" | awk '{print $1}')ms | Tier2=$(echo "$m_t2" | awk '{print $1}')ms | Stack=$(echo "$m_stk" | awk '{print $1}')ms | runeopt=$(echo "$m_nat" | awk '{print $1}')ms | chez=$(echo "$m_chez" | awk '{print $1}')ms | plt=$(echo "$m_plt" | awk '{print $1}')ms | guile=$(echo "$m_guile" | awk '{print $1}')ms | chibi=$(echo "$m_chibi" | awk '{print $1}')ms | $cnt"
  done
  echo ""
}

case "$MODE" in
  all)  run_e5; run_e6; run_e7; run_r7rs ;;
  e5)   run_e5 ;;
  e6)   run_e6 ;;
  e7)   run_e7 ;;
  r7rs) run_r7rs ;;
  *)    echo "Usage: $0 [all|e5|e6|e7|r7rs]" >&2; exit 2 ;;
esac
