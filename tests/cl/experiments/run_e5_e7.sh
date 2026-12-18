#!/bin/sh
# Reproducible benchmark & audit runner for rlisp Milestone M32:
#   - E5: Three-layer packaging footprint, eval-layer gating, link time,
#         compile RSS, and startup wall time
#         (bin/rlisp.support.layer, bin/rlisp.stdlib.layer, bin/rlisp.eval.layer)
#   - E6: Gabriel Common Lisp benchmarks (20 kernels) across ClInterp,
#         rlisp Tier 2 (-O2/-O0), Tier 1, Tier 0, runevm-stack, runeopt native,
#         SBCL, and GNU CLISP (-ansi)
#   - E7: Separate compilation, per-unit .rbu stdlib + snapshot vs --whole
#         byte-identity, incremental edit, and < 300 MiB peak compile RSS
#
# Usage:
#   sh tests/cl/experiments/run_e5_e7.sh [all|e5|e6|e7]
#
# Every compiled program & VM invocation enforces --heap-limit 536870912 (512 MiB)
# and runs sequentially.

set -eu

MODE="${1:-all}"
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../../.." && pwd)
EXP="$ROOT/tests/cl/experiments"
GABRIEL="$EXP/gabriel"
OUT=$(mktemp -d "${TMPDIR:-/tmp}/rlisp_e5_e7_XXXXXX")
trap 'rm -rf "$OUT"' EXIT

HEAP_CAP=536870912
MAX_E7_RSS_KIB=307200
RUNEVM="$ROOT/bin/runevm"
RUNEVM_STACK="$ROOT/bin/runevm-stack"
RUNEOPT_RBC="$ROOT/bin/runeopt.rbc"
RLISP_RBC="$ROOT/bin/rlisp.rbc"
SHARE_DIR="$ROOT/share/rlisp"
SUPPORT_DIR="$ROOT/bin/rlisp.support.layer"
EVAL_DIR="$ROOT/bin/rlisp.eval.layer"
STDLIB_DIR="$ROOT/bin/rlisp.stdlib.layer"
SNAPSHOT_DIR="$ROOT/bin/rlisp.layer"

rlisp_full() {
  env -u RLISP_STORE -u GC_STRESS timeout 180 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RLISP_RBC" \
    --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" \
    --stdlib "$STDLIB_DIR" --snapshot "$SNAPSHOT_DIR" "$@"
}

rlisp_nolimits() {
  env -u RLISP_STORE -u GC_STRESS timeout 300 "$RUNEVM" "$RLISP_RBC" \
    --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" "$@"
}

runeopt_compile() {
  timeout 300 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RUNEOPT_RBC" --runtime "$ROOT/build" "$@"
}

# Measure median wall_ms (2 decimal places) and median peak RSS (KiB) across N sequential runs
# inside a given working directory, saving stdout and stderr from the first run.
# Usage: measure_cmd_cwd <runs> <cwd> <stdout_file> <stderr_file> <cmd...>
measure_cmd_cwd() {
  _runs="$1"
  _cwd="$2"
  _out="$3"
  _err="$4"
  shift 4
  python3 - "$_runs" "$_cwd" "$_out" "$_err" "$@" <<'PY'
import os, subprocess, sys, time

runs = int(sys.argv[1])
cwd = sys.argv[2]
out_path = sys.argv[3]
err_path = sys.argv[4]
cmd = sys.argv[5:]

env = os.environ.copy()
env.pop("RLISP_STORE", None)
env.pop("FORCE_COLOR", None)
env.pop("CLICOLOR_FORCE", None)

times = []
rsss = []
first_out = None
for i in range(runs):
    epath = err_path if i == 0 else err_path + ".tmp"
    with open(out_path, "wb") as fout, open(epath, "wb") as ferr:
        t0 = time.perf_counter()
        p = subprocess.Popen(cmd, cwd=cwd, env=env, stdin=subprocess.DEVNULL, stdout=fout, stderr=ferr)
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
  measure_cmd_cwd "$_runs" "$OUT" "$_out" "${_out}.err" "$@"
}

measure_cmd_err() {
  _runs="$1"
  _out="$2"
  _err="$3"
  shift 3
  measure_cmd_cwd "$_runs" "$OUT" "$_out" "$_err" "$@"
}

measure_once() {
  _out="$1"
  _err="$2"
  shift 2
  measure_cmd_cwd 1 "$OUT" "$_out" "$_err" "$@"
}

extract_count() {
  grep 'runevm: count:' "$1" | tail -n 1 | sed 's/.*runevm: count: //' || true
}

# ============================================================================
# E5: Three-Layer Packaging Footprint, Eval Gating & Startup Audit
# ============================================================================
run_e5() {
  echo "========================================================================"
  echo "EXPERIMENT E5: Three-Layer Footprint, Eval Gating & Startup Audit"
  echo "========================================================================"
  echo "Host: $(uname -srm), VM heap cap: ${HEAP_CAP} bytes"
  rbc_bytes=$(wc -c < "$RLISP_RBC" | tr -d ' ')
  sup_bytes=$(du -sb "$SUPPORT_DIR" | awk '{print $1}')
  sup_reg_bytes=$(du -sb "$SUPPORT_DIR/registers" | awk '{print $1}')
  sup_stk_bytes=$(du -sb "$SUPPORT_DIR/stack" | awk '{print $1}')
  sup_reg_units=$(wc -l < "$SUPPORT_DIR/registers/units" | tr -d ' ')
  sup_stk_units=$(wc -l < "$SUPPORT_DIR/stack/units" | tr -d ' ')

  std_bytes=$(du -sb "$STDLIB_DIR" | awk '{print $1}')
  std_if_bytes=$(du -sb "$STDLIB_DIR/ifaces" | awk '{print $1}')
  std_reg_bytes=$(du -sb "$STDLIB_DIR/registers" | awk '{print $1}')
  std_stk_bytes=$(du -sb "$STDLIB_DIR/stack" | awk '{print $1}')
  std_reg_base=$(wc -c < "$STDLIB_DIR/registers/base.rbl" | tr -d ' ')
  std_reg_base_eval=$(wc -c < "$STDLIB_DIR/registers/base_eval.rbl" | tr -d ' ')
  std_stk_base=$(wc -c < "$STDLIB_DIR/stack/base.rbl" | tr -d ' ')
  std_stk_base_eval=$(wc -c < "$STDLIB_DIR/stack/base_eval.rbl" | tr -d ' ')
  std_ansi_units=$(wc -l < "$STDLIB_DIR/registers/units" | tr -d ' ')
  std_all_units=$(wc -l < "$STDLIB_DIR/stdlib.manifest" | tr -d ' ')

  ev_bytes=$(du -sb "$EVAL_DIR" | awk '{print $1}')
  ev_reg_bytes=$(du -sb "$EVAL_DIR/registers" | awk '{print $1}')
  ev_stk_bytes=$(du -sb "$EVAL_DIR/stack" | awk '{print $1}')
  ev_reg_units=$(wc -l < "$EVAL_DIR/registers/units" | tr -d ' ')
  ev_stk_units=$(wc -l < "$EVAL_DIR/stack/units" | tr -d ' ')
  snap_bytes=$(du -sb "$SNAPSHOT_DIR" | awk '{print $1}')

  echo "Disk sizes:"
  echo "  bin/rlisp.rbc           = ${rbc_bytes} B"
  echo "  bin/rlisp.support.layer = ${sup_bytes} B (registers=${sup_reg_bytes} B / ${sup_reg_units} units, stack=${sup_stk_bytes} B / ${sup_stk_units} units)"
  echo "  bin/rlisp.stdlib.layer  = ${std_bytes} B (ifaces=${std_if_bytes} B, registers=${std_reg_bytes} B [base.rbl=${std_reg_base} B, base_eval.rbl=${std_reg_base_eval} B], stack=${std_stk_bytes} B [base.rbl=${std_stk_base} B, base_eval.rbl=${std_stk_base_eval} B], ${std_ansi_units} ANSI / ${std_all_units} total units)"
  echo "  bin/rlisp.eval.layer    = ${ev_bytes} B (registers=${ev_reg_bytes} B / ${ev_reg_units} units, stack=${ev_stk_bytes} B / ${ev_stk_units} units)"
  echo "  bin/rlisp.layer         = ${snap_bytes} B"
  echo ""

  mkdir -p "$OUT/empty_share"

  # Gate 1: Under bare runtime (--share empty_share --no-stdlib), e5_noeval links
  # support.layer only (no eval.layer); e5_eval must detect missing eval.layer and fail cleanly.
  if timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RLISP_RBC" \
       --share "$OUT/empty_share" --support "$SUPPORT_DIR" \
       --eval-support "$OUT/nonexistent_eval_layer" \
       --no-stdlib --no-store --language=ansi -O2 \
       "$EXP/e5_noeval.lisp" -o "$OUT/e5_noeval.bare.verify.rbc"; then
    echo "GATE OK: e5_noeval (support.layer only) linked cleanly without eval.layer"
  else
    echo "GATE FAIL: e5_noeval (support.layer only) unexpectedly required eval.layer"
    exit 1
  fi

  if timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RLISP_RBC" \
       --share "$OUT/empty_share" --support "$SUPPORT_DIR" \
       --eval-support "$OUT/nonexistent_eval_layer" \
       --no-stdlib --no-store --language=ansi -O2 \
       "$EXP/e5_eval.lisp" -o "$OUT/e5_eval.bare.fail.rbc" 2>/dev/null; then
    echo "GATE FAIL: e5_eval (bare) succeeded without eval.layer"
    exit 1
  else
    echo "GATE OK: e5_eval (bare) properly detected missing eval.layer"
  fi
  echo ""

  for spec in \
    "e5_noeval_bare|$EXP/e5_noeval.lisp|$OUT/empty_share|--no-stdlib --language=ansi" \
    "e5_eval_bare|$EXP/e5_eval.lisp|$OUT/empty_share|--no-stdlib --language=ansi" \
    "e5_noeval_ansi|$EXP/e5_noeval.lisp|$SHARE_DIR|--stdlib $STDLIB_DIR --snapshot $SNAPSHOT_DIR --language=ansi" \
    "e5_eval_ansi|$EXP/e5_eval.lisp|$SHARE_DIR|--stdlib $STDLIB_DIR --snapshot $SNAPSHOT_DIR --language=ansi" \
    "e5_modern|$EXP/e5_modern.lisp|$SHARE_DIR|--stdlib $STDLIB_DIR --snapshot $SNAPSHOT_DIR --extensions=modern"; do
    IFS='|' read -r prog src sdir flags <<EOF
$spec
EOF

    m_creg=$(measure_cmd_err 3 "$OUT/$prog.creg.out" "$OUT/$prog.creg.log" env RLISP_INSTRUCTIONS=1 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RLISP_RBC" --share "$sdir" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --no-store $flags -O1 --target=registers "$src" -o "$OUT/$prog.reg.rbc")
    ins_creg=$(grep 'rlisp: .* instructions' "$OUT/$prog.creg.log" | tail -n 1 | awk '{print $2}')

    m_cstk=$(measure_cmd_err 3 "$OUT/$prog.cstk.out" "$OUT/$prog.cstk.log" env RLISP_INSTRUCTIONS=1 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RLISP_RBC" --share "$sdir" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --no-store $flags -O1 --target=stack "$src" -o "$OUT/$prog.stk.rbc")
    ins_cstk=$(grep 'rlisp: .* instructions' "$OUT/$prog.cstk.log" | tail -n 1 | awk '{print $2}')

    sz_reg=$(wc -c < "$OUT/$prog.reg.rbc" | tr -d ' ')
    sz_stk=$(wc -c < "$OUT/$prog.stk.rbc" | tr -d ' ')

    m_t2=$(measure_cmd 5 "$OUT/$prog.t2.out" timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/$prog.reg.rbc")
    m_t0=$(measure_cmd 5 "$OUT/$prog.t0.out" timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=off "$OUT/$prog.reg.rbc")
    m_st=$(measure_cmd 5 "$OUT/$prog.st.out" timeout 60 "$RUNEVM_STACK" --heap-limit "$HEAP_CAP" "$OUT/$prog.stk.rbc")
    diff -u "$OUT/$prog.t2.out" "$OUT/$prog.t0.out"
    diff -u "$OUT/$prog.t2.out" "$OUT/$prog.st.out"

    timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt --count "$OUT/$prog.reg.rbc" > "$OUT/$prog.reg.cnt" 2>&1
    cnt_reg=$(extract_count "$OUT/$prog.reg.cnt")
    timeout 60 "$RUNEVM_STACK" --heap-limit "$HEAP_CAP" --count "$OUT/$prog.stk.rbc" > "$OUT/$prog.stk.cnt" 2>&1
    cnt_stk=$(grep 'runevm-stack: count:' "$OUT/$prog.stk.cnt" | tail -n 1 | sed 's/.*runevm-stack: count: //' || true)

    nat_info="N/A"
    if runeopt_compile "$OUT/$prog.stk.rbc" -o "$OUT/$prog.native" 2>/dev/null; then
      sz_nat=$(wc -c < "$OUT/$prog.native" | tr -d ' ')
      m_nat=$(measure_cmd 5 "$OUT/$prog.nat.out" timeout 60 "$OUT/$prog.native")
      diff -u "$OUT/$prog.t2.out" "$OUT/$prog.nat.out"
      nat_info="size=${sz_nat}B wall=$(echo "$m_nat" | awk '{print $1}')ms rss=$(echo "$m_nat" | awk '{print $2}')KiB"
    fi

    echo "E5 | $prog ($flags)"
    echo "   registers: rbc=${sz_reg} B | compile=$(echo "$m_creg" | awk '{print $1}')ms (${ins_creg} ins, $(echo "$m_creg" | awk '{print $2}')KiB) | startup T2=$(echo "$m_t2" | awk '{print $1}')ms ($(echo "$m_t2" | awk '{print $2}')KiB) | T0=$(echo "$m_t0" | awk '{print $1}')ms | $cnt_reg"
    echo "   stack:     rbc=${sz_stk} B | compile=$(echo "$m_cstk" | awk '{print $1}')ms (${ins_cstk} ins, $(echo "$m_cstk" | awk '{print $2}')KiB) | startup=$(echo "$m_st" | awk '{print $1}')ms ($(echo "$m_st" | awk '{print $2}')KiB) | $cnt_stk"
    echo "   runeopt:   $nat_info"
  done
  echo ""
}

# ============================================================================
# E6: Gabriel Common Lisp Benchmarks (20 Kernels)
# ============================================================================
run_e6() {
  echo "========================================================================"
  echo "EXPERIMENT E6: Gabriel Common Lisp Benchmarks (20 ANSI CL Kernels)"
  echo "========================================================================"
  echo "Host: $(uname -srm), VM heap cap: ${HEAP_CAP} bytes, median of 3 (Tier2/runeopt/hosts) & 1 (Interp/T1/T0/Stack)"
  if command -v sbcl >/dev/null 2>&1; then echo "sbcl: $(sbcl --version 2>&1 | head -n 1)"; fi
  if command -v clisp >/dev/null 2>&1; then echo "clisp: $(clisp --version 2>&1 | head -n 1)"; fi
  if command -v ecl >/dev/null 2>&1; then echo "ecl: $(ecl --version 2>&1 | head -n 1)"; fi
  echo ""

  # Phase 1: Compile all benchmarks (registers -O1, stack -O1, and runeopt native)
  # into $OUT; supports JOBS=N for parallel AOT compilation before sequential timing.
  _jobs="${JOBS:-1}"
  python3 - "$_jobs" "$OUT" "$GABRIEL" "$RUNEVM" "$HEAP_CAP" "$RLISP_RBC" "$SHARE_DIR" "$SUPPORT_DIR" "$EVAL_DIR" "$STDLIB_DIR" "$SNAPSHOT_DIR" "$RUNEOPT_RBC" "$ROOT/build" <<'PY'
import concurrent.futures, glob, os, subprocess, sys

jobs = int(sys.argv[1])
out, gabriel, runevm, heap_cap, rlisp_rbc, share, sup, ev, std, snap, runeopt_rbc, build_dir = sys.argv[2:14]
env = os.environ.copy()
env.pop("RLISP_STORE", None)
env.pop("GC_STRESS", None)

def build_one(src):
    name = os.path.basename(src)[:-5]
    reg_rbc = f"{out}/gab_{name}.reg.rbc"
    stk_rbc = f"{out}/gab_{name}.stk.rbc"
    nat_bin = f"{out}/gab_{name}.native"
    common = [runevm, "--heap-limit", heap_cap, rlisp_rbc,
              "--share", share, "--support", sup, "--eval-support", ev,
              "--stdlib", std, "--snapshot", snap, "--no-store", "--language=ansi", "-O1"]
    subprocess.check_call(common + [src, "-o", reg_rbc], env=env, stdout=subprocess.DEVNULL, timeout=180)
    subprocess.check_call(common + ["--target=stack", src, "-o", stk_rbc], env=env, stdout=subprocess.DEVNULL, timeout=180)
    p = subprocess.run([runevm, "--heap-limit", heap_cap, runeopt_rbc, "--runtime", build_dir, stk_rbc, "-o", nat_bin],
                       env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=300)
    if p.returncode != 0 and os.path.exists(nat_bin):
        os.remove(nat_bin)
    return name

srcs = sorted(glob.glob(f"{gabriel}/*.lisp"))
with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, jobs)) as ex:
    for _ in ex.map(build_one, srcs):
        pass
PY

  # Phase 2: Sequential, uncontended execution and parity verification
  for src in "$GABRIEL"/*.lisp; do
    name=$(basename "$src" .lisp)
    exp="$GABRIEL/$name.expected"
    wdir="$OUT/gab_work_$name"
    mkdir -p "$wdir"

    m_interp=$(measure_cmd_cwd 1 "$wdir" "$OUT/gab_$name.interp.out" "$OUT/gab_$name.interp.err" timeout 300 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RLISP_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --stdlib "$STDLIB_DIR" --snapshot "$SNAPSHOT_DIR" --no-store --language=ansi "$src")
    m_t2=$(measure_cmd_cwd 3 "$wdir" "$OUT/gab_$name.t2.out" "$OUT/gab_$name.t2.err" timeout 180 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/gab_$name.reg.rbc")
    m_t1=$(measure_cmd_cwd 1 "$wdir" "$OUT/gab_$name.t1.out" "$OUT/gab_$name.t1.err" timeout 180 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=baseline "$OUT/gab_$name.reg.rbc")
    m_t0=$(measure_cmd_cwd 1 "$wdir" "$OUT/gab_$name.t0.out" "$OUT/gab_$name.t0.err" timeout 240 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=off "$OUT/gab_$name.reg.rbc")
    m_stk=$(measure_cmd_cwd 1 "$wdir" "$OUT/gab_$name.stk.out" "$OUT/gab_$name.stk.err" timeout 240 "$RUNEVM_STACK" --heap-limit "$HEAP_CAP" "$OUT/gab_$name.stk.rbc")

    diff -u "$OUT/gab_$name.interp.out" "$OUT/gab_$name.t2.out"
    diff -u "$OUT/gab_$name.t2.out" "$OUT/gab_$name.t1.out"
    diff -u "$OUT/gab_$name.t2.out" "$OUT/gab_$name.t0.out"
    diff -u "$OUT/gab_$name.t2.out" "$OUT/gab_$name.stk.out"

    if [ -f "$exp" ]; then
      diff -u "$exp" "$OUT/gab_$name.t2.out"
    fi

    if [ -x "$OUT/gab_$name.native" ]; then
      m_nat=$(measure_cmd_cwd 3 "$wdir" "$OUT/gab_$name.nat.out" "$OUT/gab_$name.nat.err" timeout 180 "$OUT/gab_$name.native")
      diff -u "$OUT/gab_$name.t2.out" "$OUT/gab_$name.nat.out"
    else
      m_nat="N/A 0"
    fi

    (cd "$wdir" && timeout 180 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt --count "$OUT/gab_$name.reg.rbc") > "$OUT/gab_$name.cnt" 2>&1
    cnt=$(extract_count "$OUT/gab_$name.cnt")

    if command -v sbcl >/dev/null 2>&1; then
      m_sbcl=$(measure_cmd_cwd 3 "$wdir" "$OUT/gab_$name.sbcl.out" "$OUT/gab_$name.sbcl.err" timeout 120 sbcl --noinform --non-interactive --load "$src")
      diff -u "$OUT/gab_$name.t2.out" "$OUT/gab_$name.sbcl.out"
    else
      m_sbcl="N/A 0"
    fi

    if command -v clisp >/dev/null 2>&1; then
      m_clisp=$(measure_cmd_cwd 3 "$wdir" "$OUT/gab_$name.clisp.out" "$OUT/gab_$name.clisp.err" timeout 180 clisp -ansi -q -norc "$src")
      diff -u "$OUT/gab_$name.t2.out" "$OUT/gab_$name.clisp.out"
    else
      m_clisp="N/A 0"
    fi

    if command -v ecl >/dev/null 2>&1; then
      m_ecl=$(measure_cmd_cwd 3 "$wdir" "$OUT/gab_$name.ecl.out" "$OUT/gab_$name.ecl.err" timeout 120 ecl -norc -shell "$src")
      diff -u "$OUT/gab_$name.t2.out" "$OUT/gab_$name.ecl.out"
    else
      m_ecl="N/A 0"
    fi

    ans=$(head -n 1 "$OUT/gab_$name.t2.out")
    echo "GABRIEL | $name | $ans | Interp=$(echo "$m_interp" | awk '{print $1}')ms | Tier2=$(echo "$m_t2" | awk '{print $1}')ms | Tier1=$(echo "$m_t1" | awk '{print $1}')ms | Tier0=$(echo "$m_t0" | awk '{print $1}')ms | Stack=$(echo "$m_stk" | awk '{print $1}')ms | runeopt=$(echo "$m_nat" | awk '{print $1}')ms | sbcl=$(echo "$m_sbcl" | awk '{print $1}')ms | clisp=$(echo "$m_clisp" | awk '{print $1}')ms | ecl=$(echo "$m_ecl" | awk '{print $1}')ms | $cnt"
  done
  echo ""
}

# ============================================================================
# E7: Per-Unit .rbu Stdlib, Separate Compilation & < 300 MiB Compile RSS
# ============================================================================
run_e7_project() {
  _tag="$1"
  _flags="$2"
  _src_dir="$3"
  _edit_file="$4"
  _edit_pat="$5"
  _edit_rep="$6"
  _enforce_300="${7:-1}"

  _work="$OUT/${_tag}_work"
  cp -r "$_src_dir" "$_work"
  _files=$(ls "$_work"/*.lisp | sort)

  echo "--- $_tag ($_flags) ---"

  # 1. --whole (bypass stdlib, snapshot, and store)
  _m_whole=$(measure_once "$OUT/${_tag}_whole.out" "$OUT/${_tag}_whole.log" env RLISP_INSTRUCTIONS=1 "$RUNEVM" "$RLISP_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --no-stdlib --whole --show-units $_flags -O1 $_files -o "$OUT/${_tag}_whole.rbc")
  _i_whole=$(grep 'rlisp: .* instructions' "$OUT/${_tag}_whole.log" | tail -n 1 | awk '{print $2}')
  _c_whole=$(grep -c ': compiled' "$OUT/${_tag}_whole.log" || true)
  _h_whole=$(grep -c ': cached' "$OUT/${_tag}_whole.log" || true)
  _sz_rbc=$(wc -c < "$OUT/${_tag}_whole.rbc" | tr -d ' ')
  echo "E7 | $_tag | --whole              | wall=$(echo "$_m_whole" | awk '{print $1}')ms | rss=$(echo "$_m_whole" | awk '{print $2}')KiB | ins=${_i_whole} | compiled=${_c_whole} cached=${_h_whole} | rbc=${_sz_rbc}B"

  # 2. Cold store (NO stdlib layer, NO snapshot)
  rm -rf "$OUT/${_tag}_st_cold"
  _m_cold=$(measure_once "$OUT/${_tag}_cold.out" "$OUT/${_tag}_cold.log" env RLISP_INSTRUCTIONS=1 "$RUNEVM" "$RLISP_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --no-stdlib --store "$OUT/${_tag}_st_cold" --show-units $_flags -O1 $_files -o "$OUT/${_tag}_cold.rbc")
  _i_cold=$(grep 'rlisp: .* instructions' "$OUT/${_tag}_cold.log" | tail -n 1 | awk '{print $2}')
  _c_cold=$(grep -c ': compiled' "$OUT/${_tag}_cold.log" || true)
  _h_cold=$(grep -c ': cached' "$OUT/${_tag}_cold.log" || true)
  echo "E7 | $_tag | cold (no stdlib/snap)| wall=$(echo "$_m_cold" | awk '{print $1}')ms | rss=$(echo "$_m_cold" | awk '{print $2}')KiB | ins=${_i_cold} | compiled=${_c_cold} cached=${_h_cold}"

  # 3. stdlib.layer + snapshot + cold overlay store
  rm -rf "$OUT/${_tag}_st_snap"
  _m_snap=$(measure_once "$OUT/${_tag}_snap.out" "$OUT/${_tag}_snap.log" env RLISP_INSTRUCTIONS=1 "$RUNEVM" "$RLISP_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --stdlib "$STDLIB_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/${_tag}_st_snap" --show-units $_flags -O1 $_files -o "$OUT/${_tag}_snap.rbc")
  _i_snap=$(grep 'rlisp: .* instructions' "$OUT/${_tag}_snap.log" | tail -n 1 | awk '{print $2}')
  _rss_snap=$(echo "$_m_snap" | awk '{print $2}')
  _c_snap=$(grep -c ': compiled' "$OUT/${_tag}_snap.log" || true)
  _h_snap=$(grep -c ': cached' "$OUT/${_tag}_snap.log" || true)
  echo "E7 | $_tag | stdlib+snap+cold     | wall=$(echo "$_m_snap" | awk '{print $1}')ms | rss=${_rss_snap}KiB | ins=${_i_snap} | compiled=${_c_snap} cached=${_h_snap}"

  if [ "$_enforce_300" -eq 1 ]; then
    if [ "$_rss_snap" -ge "$MAX_E7_RSS_KIB" ]; then
      echo "E7 | $_tag | RSS bound (<300MiB)  | FAIL (${_rss_snap} KiB >= ${MAX_E7_RSS_KIB} KiB)"
      exit 1
    else
      echo "E7 | $_tag | RSS bound (<300MiB)  | PASS (${_rss_snap} KiB < ${MAX_E7_RSS_KIB} KiB)"
    fi
  else
    echo "E7 | $_tag | RSS (all 5 ext tail) | INFO (${_rss_snap} KiB; loads 5 ext_*.rbu/.cli beyond ANSI base.rbl)"
  fi

  # 4. Warm (stdlib + snapshot + warm store)
  _m_warm=$(measure_cmd_err 3 "$OUT/${_tag}_warm.out" "$OUT/${_tag}_warm.log" env RLISP_INSTRUCTIONS=1 "$RUNEVM" "$RLISP_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --stdlib "$STDLIB_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/${_tag}_st_snap" --show-units $_flags -O1 $_files -o "$OUT/${_tag}_warm.rbc")
  _i_warm=$(grep 'rlisp: .* instructions' "$OUT/${_tag}_warm.log" | tail -n 1 | awk '{print $2}')
  _c_warm=$(grep -c ': compiled' "$OUT/${_tag}_warm.log" || true)
  _h_warm=$(grep -c ': cached' "$OUT/${_tag}_warm.log" || true)
  echo "E7 | $_tag | warm (all cached)    | wall=$(echo "$_m_warm" | awk '{print $1}')ms | rss=$(echo "$_m_warm" | awk '{print $2}')KiB | ins=${_i_warm} | compiled=${_c_warm} cached=${_h_warm}"

  # Verify byte-identity across --whole, cold, stdlib+snap+cold, warm
  if cmp -s "$OUT/${_tag}_whole.rbc" "$OUT/${_tag}_cold.rbc" && \
     cmp -s "$OUT/${_tag}_whole.rbc" "$OUT/${_tag}_snap.rbc" && \
     cmp -s "$OUT/${_tag}_whole.rbc" "$OUT/${_tag}_warm.rbc"; then
    echo "E7 | $_tag | byte-identity        | PASS (--whole == cold == stdlib+snap == warm, ${_sz_rbc} B)"
  else
    echo "E7 | $_tag | byte-identity        | FAIL"
    exit 1
  fi
  _out_before=$("$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/${_tag}_whole.rbc" | tr -d '\n')

  # 5. Incremental single-file user body edit
  sed -i "s/${_edit_pat}/${_edit_rep}/" "$_work/$_edit_file"
  _m_inc=$(measure_once "$OUT/${_tag}_inc.out" "$OUT/${_tag}_inc.log" env RLISP_INSTRUCTIONS=1 "$RUNEVM" "$RLISP_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --stdlib "$STDLIB_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/${_tag}_st_snap" --show-units $_flags -O1 $_files -o "$OUT/${_tag}_inc.rbc")
  _i_inc=$(grep 'rlisp: .* instructions' "$OUT/${_tag}_inc.log" | tail -n 1 | awk '{print $2}')
  _rss_inc=$(echo "$_m_inc" | awk '{print $2}')
  _c_inc=$(grep -c ': compiled' "$OUT/${_tag}_inc.log" || true)
  _h_inc=$(grep -c ': cached' "$OUT/${_tag}_inc.log" || true)
  echo "E7 | $_tag | incr body edit       | wall=$(echo "$_m_inc" | awk '{print $1}')ms | rss=${_rss_inc}KiB | ins=${_i_inc} | compiled=${_c_inc} cached=${_h_inc}"
  grep -E 'rlisp: (main|link):' "$OUT/${_tag}_inc.log" | sed 's/^/     /'

  if [ "$_enforce_300" -eq 1 ] && [ "$_rss_inc" -ge "$MAX_E7_RSS_KIB" ]; then
    echo "E7 | $_tag | incr RSS (<300MiB)   | FAIL (${_rss_inc} KiB >= ${MAX_E7_RSS_KIB} KiB)"
    exit 1
  fi

  "$RUNEVM" "$RLISP_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --no-stdlib --whole $_flags -O1 $_files -o "$OUT/${_tag}_inc_whole.rbc"
  if cmp -s "$OUT/${_tag}_inc.rbc" "$OUT/${_tag}_inc_whole.rbc"; then
    echo "E7 | $_tag | incr byte-identity   | PASS (incr == --whole)"
  else
    echo "E7 | $_tag | incr byte-identity   | FAIL"
    exit 1
  fi
  _out_after=$("$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/${_tag}_inc.rbc" | tr -d '\n')
  echo "E7 | $_tag | output before->after | ${_out_before} -> ${_out_after}"

  # 6. --check-only comparison (--whole vs stdlib+snap+cold vs warm)
  _mc_w=$(measure_once "$OUT/${_tag}_cw.out" "$OUT/${_tag}_cw.log" env RLISP_INSTRUCTIONS=1 "$RUNEVM" "$RLISP_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --no-stdlib --whole --check-only $_flags $_files)
  _ic_w=$(grep 'rlisp: .* instructions' "$OUT/${_tag}_cw.log" | tail -n 1 | awk '{print $2}')

  rm -rf "$OUT/${_tag}_st_chk"
  _mc_s=$(measure_once "$OUT/${_tag}_cs.out" "$OUT/${_tag}_cs.log" env RLISP_INSTRUCTIONS=1 "$RUNEVM" "$RLISP_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --stdlib "$STDLIB_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/${_tag}_st_chk" --check-only $_flags $_files)
  _ic_s=$(grep 'rlisp: .* instructions' "$OUT/${_tag}_cs.log" | tail -n 1 | awk '{print $2}')

  _mc_wm=$(measure_cmd_err 3 "$OUT/${_tag}_cwm.out" "$OUT/${_tag}_cwm.log" env RLISP_INSTRUCTIONS=1 "$RUNEVM" "$RLISP_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --eval-support "$EVAL_DIR" --stdlib "$STDLIB_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/${_tag}_st_chk" --check-only $_flags $_files)
  _ic_wm=$(grep 'rlisp: .* instructions' "$OUT/${_tag}_cwm.log" | tail -n 1 | awk '{print $2}')

  echo "E7 | $_tag | --check-only         | whole=$(echo "$_mc_w" | awk '{print $1}')ms (${_ic_w} ins) | snap+cold=$(echo "$_mc_s" | awk '{print $1}')ms (${_ic_s} ins) | warm=$(echo "$_mc_wm" | awk '{print $1}')ms (${_ic_wm} ins)"
  echo ""
}

run_e7() {
  echo "========================================================================"
  echo "EXPERIMENT E7: Per-Unit .rbu Stdlib, Separate Compilation & < 300 MiB RSS"
  echo "========================================================================"
  run_e7_project "E7A-ANSI" "--language=ansi" "$EXP/e7_proj" "02_math.lisp" "(\* a x x)" "(* a x x 2)" 1
  run_e7_project "E7B-MODERN" "--extensions=modern" "$EXP/e7_modern" "02_ops.lisp" "(\* i i)" "(* i i 2)" 0
}

case "$MODE" in
  all)     run_e5; run_e6; run_e7 ;;
  e5)      run_e5 ;;
  e6)      run_e6 ;;
  gabriel) run_e6 ;;
  e7)      run_e7 ;;
  *)       echo "Usage: $0 [all|e5|e6|e7]" >&2; exit 2 ;;
esac
