#!/bin/sh
# Reproducible benchmark runner for Roadmap Experiments E5, E6, and E7
# (docs/plans/language/prolog.md, Milestone M27).
#
# Usage:
#   sh tests/pl/experiments/run_e5_e7.sh [all|e5|e6|e7]
#
# All Rune VM invocations are strictly memory-capped at 512 MiB
# (--heap-limit 536870912) and bounded by timeout.

set -eu

MODE="${1:-all}"
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../../.." && pwd)
EXP="$ROOT/tests/pl/experiments"
OUT=$(mktemp -d "${TMPDIR:-/tmp}/rprolog_e5_e7_XXXXXX")
trap 'rm -rf "$OUT"' EXIT

HEAP_CAP=536870912
RUNEVM="$ROOT/bin/runevm"
RUNEVM_STACK="$ROOT/bin/runevm-stack"
RPROLOG_RBC="$ROOT/bin/rprolog.rbc"
RUNEOPT_RBC="$ROOT/bin/runeopt.rbc"
SHARE_DIR="$ROOT/share/rprolog"
SUPPORT_DIR="$ROOT/bin/rprolog.support.layer"
SNAPSHOT_DIR="$ROOT/bin/rprolog.layer"

rprolog_snap() {
  timeout 90 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" \
    --share "$SHARE_DIR" --support "$SUPPORT_DIR" --snapshot "$SNAPSHOT_DIR" "$@"
}

rprolog_nosnap() {
  timeout 90 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" \
    --share "$SHARE_DIR" --support "$SUPPORT_DIR" "$@"
}

runeopt_compile() {
  timeout 90 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RUNEOPT_RBC" --runtime "$ROOT/build" "$@"
}

# Measure median wall time in ms (integer) across 3 runs.
# Usage: median_ms_cmd <out_file> <cmd...>
median_ms() {
  _out="$1"
  shift
  _times=""
  for _i in 1 2 3; do
    _t0=$(date +%s%N)
    "$@" > "$_out" 2>&1
    _t1=$(date +%s%N)
    _ms=$(( (_t1 - _t0) / 1000000 ))
    _times="${_times}${_ms}\n"
  done
  printf "$_times" | sort -n | sed -n '2p'
}

# Run a single timed command and return ms.
once_ms() {
  _out="$1"
  shift
  _t0=$(date +%s%N)
  "$@" > "$_out" 2>&1
  _t1=$(date +%s%N)
  echo $(( (_t1 - _t0) / 1000000 ))
}

# Extract count stats from runevm --count stderr/stdout
extract_count() {
  grep 'runevm: count:' "$1" | tail -n 1 | sed 's/.*runevm: count: //'
}

# ============================================================================
# E5: SML Support-Layer Solvers (Link.unitCode) vs Pure-Prolog Backtracking
# ============================================================================
run_e5() {
  echo "========================================================================"
  echo "EXPERIMENT E5: Support-Layer Solvers (Link.unitCode) vs Pure Prolog"
  echo "========================================================================"
  echo "Host: $(uname -srm), VM heap cap: ${HEAP_CAP} bytes, Tier 2 (--jit=opt), median of 3 runs"
  echo ""

  # Compile all E5 binaries once (-O2, --no-store, using snapshot & granular --ext flags)
  rprolog_snap --modules=quintus --ext=clpfd --no-store -O2 "$EXP/e5_queens_clpfd.pl"   -g "run_e5_queens_clpfd"   -o "$OUT/e5_queens_clpfd.rbc"
  rprolog_snap --no-store -O2                               "$EXP/e5_queens_pure.pl"    -g "run_e5_queens_gt"      -o "$OUT/e5_queens_gt.rbc"
  rprolog_snap --no-store -O2                               "$EXP/e5_queens_pure.pl"    -g "run_e5_queens_bt"      -o "$OUT/e5_queens_bt.rbc"
  rprolog_snap --modules=quintus --ext=clpb  --no-store -O2 "$EXP/e5_coloring_clpb.pl"  -g "run_e5_coloring_clpb"  -o "$OUT/e5_coloring_clpb.rbc"
  rprolog_snap --no-store -O2                               "$EXP/e5_coloring_pure.pl"  -g "run_e5_coloring_pure"  -o "$OUT/e5_coloring_pure.rbc"
  rprolog_snap --modules=quintus --ext=clpfd --no-store -O2 "$EXP/e5_sendmore_clpfd.pl" -g "run_e5_sendmore_clpfd" -o "$OUT/e5_sendmore_clpfd.rbc"
  rprolog_snap --no-store -O2                               "$EXP/e5_sendmore_pure.pl"  -g "run_e5_sendmore_pure"  -o "$OUT/e5_sendmore_pure.rbc"
  rprolog_snap --modules=quintus --ext=clpq  --no-store -O2 "$EXP/e5_lp_clpq.pl"        -g "run_e5_lp_clpq"        -o "$OUT/e5_lp_clpq.rbc"
  rprolog_snap --no-store -O2                               "$EXP/e5_lp_pure.pl"        -g "run_e5_lp_pure"        -o "$OUT/e5_lp_pure.rbc"

  for tag in e5_queens_clpfd e5_queens_gt e5_queens_bt \
             e5_coloring_clpb e5_coloring_pure \
             e5_sendmore_clpfd e5_sendmore_pure \
             e5_lp_clpq e5_lp_pure; do
    ms=$(median_ms "$OUT/$tag.out" timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/$tag.rbc")
    timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt --count "$OUT/$tag.rbc" > "$OUT/$tag.cnt" 2>&1
    ans=$(grep -E '^[a-z0-9_]+=' "$OUT/$tag.out" | head -n 1)
    cnt=$(extract_count "$OUT/$tag.cnt")
    echo "E5 | $tag | wall=${ms}ms | $cnt | $ans"
  done
  echo ""
}

# ============================================================================
# E6: Ceiling Comparison vs Native Prologs (swipl 9.0.4, gprolog 1.4.5)
# ============================================================================
run_e6() {
  echo "========================================================================"
  echo "EXPERIMENT E6: Ceiling Comparison vs swipl 9.0.4 and gprolog 1.4.5"
  echo "========================================================================"
  echo "swipl: $(swipl --version 2>&1)"
  echo "gprolog: $(gprolog --version 2>&1 | head -n 1)"
  echo "VM heap cap: ${HEAP_CAP} bytes, median of 3 runs (ms)"
  echo ""

  # Measure empty-program baseline startup overhead
  printf "ok.\n" > "$OUT/empty.pl"
  rprolog_snap --no-store -O2 "$OUT/empty.pl" -g "ok" -o "$OUT/empty.reg.rbc"
  rprolog_snap --standalone --no-store --target=stack -O2 "$OUT/empty.pl" -g "ok" -o "$OUT/empty.sa.rbc"
  runeopt_compile "$OUT/empty.sa.rbc" -o "$OUT/empty.native"
  base_reg=$(median_ms "$OUT/b1" timeout 30 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/empty.reg.rbc")
  base_nat=$(median_ms "$OUT/b2" timeout 30 "$OUT/empty.native")
  base_swi=$(median_ms "$OUT/b3" timeout 30 swipl -q -g "halt")
  base_gpr=$(median_ms "$OUT/b4" timeout 30 gprolog --query-goal "halt")
  echo "Baseline startup | runevm_linked=${base_reg}ms | runeopt_standalone=${base_nat}ms | swipl=${base_swi}ms | gprolog=${base_gpr}ms"
  echo ""

  echo "--- E6A: Classic Warren/Aquarius ISO Core Kernels ---"

  # 1. Pure standalone-eligible ISO kernels: nrev, deriv, zebra
  for spec in "nrev:$EXP/e6_nrev.pl:run_e6_nrev(R)" \
              "deriv:$EXP/e6_deriv.pl:run_e6_deriv(R)" \
              "zebra:$EXP/e6_zebra.pl:run_e6_zebra(R)"; do
    name=$(echo "$spec" | cut -d: -f1)
    file=$(echo "$spec" | cut -d: -f2)
    goal=$(echo "$spec" | cut -d: -f3)

    rprolog_snap --no-store -O2 "$file" -g "$goal" -o "$OUT/e6_${name}.reg.rbc"
    rprolog_snap --no-store --target=stack -O2 "$file" -g "$goal" -o "$OUT/e6_${name}.stk.rbc"
    rprolog_snap --standalone --no-store --target=stack -O2 "$file" -g "$goal" -o "$OUT/e6_${name}.sa.stk.rbc"
    rprolog_snap --standalone --no-store -O2 "$file" -g "$goal" -o "$OUT/e6_${name}.sa.reg.rbc"
    runeopt_compile "$OUT/e6_${name}.sa.stk.rbc" -o "$OUT/e6_${name}.native"

    t_interp=$(median_ms "$OUT/e6_${name}.interp" rprolog_snap --no-store "$file" -g "$goal")
    t_tier2=$(median_ms "$OUT/e6_${name}.t2" timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/e6_${name}.reg.rbc")
    t_sa_t2=$(median_ms "$OUT/e6_${name}.sat2" timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/e6_${name}.sa.reg.rbc")
    t_stack=$(median_ms "$OUT/e6_${name}.stk" timeout 60 "$RUNEVM_STACK" --heap-limit "$HEAP_CAP" "$OUT/e6_${name}.stk.rbc")
    t_native=$(median_ms "$OUT/e6_${name}.nat" timeout 60 "$OUT/e6_${name}.native")
    t_swi_wall=$(median_ms "$OUT/e6_${name}.swi" timeout 60 swipl -q -s "$file" -g "${goal}, write(R), nl, halt")
    t_gpr_wall=$(median_ms "$OUT/e6_${name}.gpr" timeout 60 gprolog --consult-file "$file" --query-goal "${goal}, write(R), nl, halt")

    swi_cpu=$(timeout 60 swipl -q -s "$file" -g "statistics(cputime, T0), ${goal}, statistics(cputime, T1), D is (T1 - T0) * 1000, format('~2f', [D]), halt" < /dev/null)
    gpr_cpu=$(timeout 60 gprolog --consult-file "$file" --query-goal "statistics(cpu_time, [T0, _]), ${goal}, statistics(cpu_time, [T1, _]), D is T1 - T0, write('CPU='), write(D), nl, halt" < /dev/null 2>&1 | grep '^CPU=' | tail -n 1 | sed 's/^CPU=//')

    ans_t2=$(head -n 1 "$OUT/e6_${name}.t2")
    ans_nat=$(head -n 1 "$OUT/e6_${name}.nat")
    echo "E6-ISO | $name | WamInterp=${t_interp}ms | Tier2=${t_tier2}ms (standalone=${t_sa_t2}ms) | Stack=${t_stack}ms | runeopt=${t_native}ms | swipl=${t_swi_wall}ms (cpu=${swi_cpu}ms) | gprolog=${t_gpr_wall}ms (cpu=${gpr_cpu}ms) | ans=$ans_t2 | nat=$ans_nat"
  done

  # 2. ISO Core kernels with arithmetic/findall: queens, tak
  for spec in "queens:$EXP/e6_queens.pl:run_e6_queens" \
              "tak:$EXP/e6_tak.pl:run_e6_tak"; do
    name=$(echo "$spec" | cut -d: -f1)
    file=$(echo "$spec" | cut -d: -f2)
    goal=$(echo "$spec" | cut -d: -f3)

    rprolog_snap --no-store -O2 "$file" -g "$goal" -o "$OUT/e6_${name}.reg.rbc"
    rprolog_snap --no-store --target=stack -O2 "$file" -g "$goal" -o "$OUT/e6_${name}.stk.rbc"

    t_interp=$(median_ms "$OUT/e6_${name}.interp" rprolog_snap --no-store "$file" -g "$goal")
    t_tier2=$(median_ms "$OUT/e6_${name}.t2" timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/e6_${name}.reg.rbc")
    t_stack=$(median_ms "$OUT/e6_${name}.stk" timeout 60 "$RUNEVM_STACK" --heap-limit "$HEAP_CAP" "$OUT/e6_${name}.stk.rbc")
    t_swi_wall=$(median_ms "$OUT/e6_${name}.swi" timeout 60 swipl -q -s "$file" -g "${goal}, halt")
    t_gpr_wall=$(median_ms "$OUT/e6_${name}.gpr" timeout 60 gprolog --consult-file "$file" --query-goal "${goal}, halt")

    swi_cpu=$(timeout 60 swipl -q -s "$file" -g "statistics(cputime, T0), ${goal}, statistics(cputime, T1), D is (T1 - T0) * 1000, format('~2f', [D]), halt" < /dev/null | tail -n 1)
    gpr_cpu=$(timeout 60 gprolog --consult-file "$file" --query-goal "statistics(cpu_time, [T0, _]), ${goal}, statistics(cpu_time, [T1, _]), D is T1 - T0, write('CPU='), write(D), nl, halt" < /dev/null 2>&1 | grep '^CPU=' | tail -n 1 | sed 's/^CPU=//')

    ans_t2=$(grep -E '^[a-z0-9_]+=' "$OUT/e6_${name}.t2" | tail -n 1)
    ans_swi=$(grep -E '^[a-z0-9_]+=' "$OUT/e6_${name}.swi" | tail -n 1)
    echo "E6-ISO | $name | WamInterp=${t_interp}ms | Tier2=${t_tier2}ms | Stack=${t_stack}ms | runeopt=N/A(linked) | swipl=${t_swi_wall}ms (cpu=${swi_cpu}ms) | gprolog=${t_gpr_wall}ms (cpu=${gpr_cpu}ms) | ans=$ans_t2 | swi=$ans_swi"
  done

  echo ""
  echo "--- E6B: Extension Kernels (CLP(FD/B/Q), CHR, SLG Tabling + WFS) ---"
  for spec in "clpfd_queens:$EXP/e5_queens_clpfd.pl:run_e5_queens_clpfd" \
              "clpfd_sendmore:$EXP/e5_sendmore_clpfd.pl:run_e5_sendmore_clpfd" \
              "clpb_coloring:$EXP/e5_coloring_clpb.pl:run_e5_coloring_clpb" \
              "clpq_lp:$EXP/e5_lp_clpq.pl:run_e5_lp_clpq" \
              "chr_primes_leq:$EXP/e6_ext_chr.pl:run_e6_chr" \
              "tabling_wfs:$EXP/e6_ext_tabling.pl:run_e6_tabling"; do
    name=$(echo "$spec" | cut -d: -f1)
    file=$(echo "$spec" | cut -d: -f2)
    goal=$(echo "$spec" | cut -d: -f3)

    rprolog_snap --extensions=swi --no-store -O2 "$file" -g "$goal" -o "$OUT/e6_${name}.reg.rbc"
    rprolog_snap --extensions=swi --no-store --target=stack -O2 "$file" -g "$goal" -o "$OUT/e6_${name}.stk.rbc"

    t_interp=$(median_ms "$OUT/e6_${name}.interp" rprolog_snap --extensions=swi --no-store "$file" -g "$goal")
    t_tier2=$(median_ms "$OUT/e6_${name}.t2" timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/e6_${name}.reg.rbc")
    t_stack=$(median_ms "$OUT/e6_${name}.stk" timeout 60 "$RUNEVM_STACK" --heap-limit "$HEAP_CAP" "$OUT/e6_${name}.stk.rbc")
    t_swi_wall=$(median_ms "$OUT/e6_${name}.swi" timeout 60 swipl -q -s "$file" -g "${goal}, halt")
    swi_cpu=$(timeout 60 swipl -q -s "$file" -g "statistics(cputime, T0), ${goal}, statistics(cputime, T1), D is (T1 - T0) * 1000, format('~2f', [D]), halt" < /dev/null | tail -n 1)

    ans_t2=$(grep -E '^[a-z0-9_]+=' "$OUT/e6_${name}.t2" | tail -n 1)
    ans_swi=$(grep -E '^[a-z0-9_]+=' "$OUT/e6_${name}.swi" | tail -n 1)
    echo "E6-EXT | $name | WamInterp=${t_interp}ms | Tier2=${t_tier2}ms | Stack=${t_stack}ms | swipl=${t_swi_wall}ms (cpu=${swi_cpu}ms) | ans=$ans_t2 | swi=$ans_swi"
  done

  # GNU Prolog native FD comparison on 8-Queens and SEND+MORE=MONEY
  for spec in "gprolog_fd_queens:$EXP/e6_gprolog_fd_queens.pl:run_gprolog_queens_fd" \
              "gprolog_fd_sendmore:$EXP/e6_gprolog_fd_sendmore.pl:run_gprolog_sendmore_fd"; do
    name=$(echo "$spec" | cut -d: -f1)
    file=$(echo "$spec" | cut -d: -f2)
    goal=$(echo "$spec" | cut -d: -f3)
    t_gpr_wall=$(median_ms "$OUT/e6_${name}.gpr" timeout 60 gprolog --consult-file "$file" --query-goal "${goal}, halt")
    gpr_cpu=$(timeout 60 gprolog --consult-file "$file" --query-goal "statistics(cpu_time, [T0, _]), ${goal}, statistics(cpu_time, [T1, _]), D is T1 - T0, write('CPU='), write(D), nl, halt" < /dev/null 2>&1 | grep '^CPU=' | tail -n 1 | sed 's/^CPU=//')
    ans_gpr=$(grep -E '^[a-z0-9_]+=' "$OUT/e6_${name}.gpr" | head -n 1)
    echo "E6-GPR-FD | $name | gprolog=${t_gpr_wall}ms (cpu=${gpr_cpu}ms) | ans=$ans_gpr"
  done
  echo ""
}

# ============================================================================
# E7: Separate Compilation & Snapshot Speed (ISO 13211-2 + Quintus/SWI)
# ============================================================================
run_e7() {
  echo "========================================================================"
  echo "EXPERIMENT E7: Separate Compilation & Snapshot Speed"
  echo "========================================================================"
  sup_bytes=$(du -sb "$SUPPORT_DIR" | awk '{print $1}')
  sup_reg_bytes=$(du -sb "$SUPPORT_DIR/registers" | awk '{print $1}')
  sup_stk_bytes=$(du -sb "$SUPPORT_DIR/stack" | awk '{print $1}')
  snap_bytes=$(du -sb "$SNAPSHOT_DIR" | awk '{print $1}')
  rbc_bytes=$(wc -c < "$RPROLOG_RBC" | tr -d ' ')
  echo "Disk sizes | rprolog.rbc=${rbc_bytes} B | rprolog.support.layer=${sup_bytes} B (registers=${sup_reg_bytes} B, stack=${sup_stk_bytes} B) | rprolog.layer=${snap_bytes} B"
  echo ""

  # --- E7A: Multi-module ISO/IEC 13211-2:2000 project (5 user modules + 2 ISO stdlib units) ---
  echo "--- E7A: Multi-module ISO 13211-2:2000 (5 modules: m_math, m_list, m_tree, m_stats, m_main) ---"
  ISO_WORK="$OUT/e7_iso"
  cp -r "$EXP/e7_iso" "$ISO_WORK"

  # 1. --whole
  t_whole=$(median_ms "$OUT/e7a_whole.log" env RPROLOG_INSTRUCTIONS=1 timeout 90 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --whole --show-units -O2 "$ISO_WORK/main.pl" -g "m_main:run" -o "$OUT/e7a_whole.rbc")
  i_whole=$(grep 'rprolog: .* instructions' "$OUT/e7a_whole.log" | tail -n 1)
  u_whole=$(grep -c ': compiled' "$OUT/e7a_whole.log" || true)
  c_whole=$(grep -c ': cached' "$OUT/e7a_whole.log" || true)
  echo "E7A | --whole             | wall=${t_whole}ms | compiled=${u_whole} cached=${c_whole} | $i_whole"

  # 2. Cold store (fresh --store, NO snapshot)
  rm -rf "$OUT/st_iso_cold"
  t_cold=$(once_ms "$OUT/e7a_cold.log" env RPROLOG_INSTRUCTIONS=1 timeout 90 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --store "$OUT/st_iso_cold" --show-units -O2 "$ISO_WORK/main.pl" -g "m_main:run" -o "$OUT/e7a_cold.rbc")
  i_cold=$(grep 'rprolog: .* instructions' "$OUT/e7a_cold.log" | tail -n 1)
  u_cold=$(grep -c ': compiled' "$OUT/e7a_cold.log" || true)
  c_cold=$(grep -c ': cached' "$OUT/e7a_cold.log" || true)
  echo "E7A | cold (no snapshot)  | wall=${t_cold}ms | compiled=${u_cold} cached=${c_cold} | $i_cold"

  # 3. Snapshot + cold overlay (fresh --store, WITH bin/rprolog.layer)
  rm -rf "$OUT/st_iso_snap"
  t_snap=$(once_ms "$OUT/e7a_snap.log" env RPROLOG_INSTRUCTIONS=1 timeout 90 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/st_iso_snap" --show-units -O2 "$ISO_WORK/main.pl" -g "m_main:run" -o "$OUT/e7a_snap.rbc")
  i_snap=$(grep 'rprolog: .* instructions' "$OUT/e7a_snap.log" | tail -n 1)
  u_snap=$(grep -c ': compiled' "$OUT/e7a_snap.log" || true)
  c_snap=$(grep -c ': cached' "$OUT/e7a_snap.log" || true)
  echo "E7A | snapshot+cold-store | wall=${t_snap}ms | compiled=${u_snap} cached=${c_snap} | $i_snap"

  # 4. Warm compile (snapshot + warm --store, nothing edited)
  t_warm=$(median_ms "$OUT/e7a_warm.log" env RPROLOG_INSTRUCTIONS=1 timeout 90 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/st_iso_snap" --show-units -O2 "$ISO_WORK/main.pl" -g "m_main:run" -o "$OUT/e7a_warm.rbc")
  i_warm=$(grep 'rprolog: .* instructions' "$OUT/e7a_warm.log" | tail -n 1)
  u_warm=$(grep -c ': compiled' "$OUT/e7a_warm.log" || true)
  c_warm=$(grep -c ': cached' "$OUT/e7a_warm.log" || true)
  echo "E7A | warm (all cached)   | wall=${t_warm}ms | compiled=${u_warm} cached=${c_warm} | $i_warm"

  # Verify byte-identity across --whole, cold, snapshot, warm
  if cmp -s "$OUT/e7a_whole.rbc" "$OUT/e7a_snap.rbc" && cmp -s "$OUT/e7a_whole.rbc" "$OUT/e7a_warm.rbc"; then
    echo "E7A | byte-identity       | PASS (--whole == snapshot == warm, $(wc -c < "$OUT/e7a_whole.rbc" | tr -d ' ') bytes)"
  else
    echo "E7A | byte-identity       | FAIL"
    exit 1
  fi
  timeout 30 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/e7a_snap.rbc" | head -n 1 | sed 's/^/E7A | output (before)     | /'

  # 5. Incremental edit (touch leaf module m_stats.pl body only)
  sed -i 's/sum_squares(10, Sq)/sum_squares(11, Sq)/' "$ISO_WORK/m_stats.pl"
  t_inc=$(once_ms "$OUT/e7a_inc.log" env RPROLOG_INSTRUCTIONS=1 timeout 90 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --snapshot "$SNAPSHOT_DIR" --store "$OUT/st_iso_snap" --show-units -O2 "$ISO_WORK/main.pl" -g "m_main:run" -o "$OUT/e7a_inc.rbc")
  i_inc=$(grep 'rprolog: .* instructions' "$OUT/e7a_inc.log" | tail -n 1)
  u_inc=$(grep -c ': compiled' "$OUT/e7a_inc.log" || true)
  c_inc=$(grep -c ': cached' "$OUT/e7a_inc.log" || true)
  echo "E7A | incr edit (m_stats) | wall=${t_inc}ms | compiled=${u_inc} cached=${c_inc} | $i_inc"
  grep 'rprolog: unit\|rprolog: link' "$OUT/e7a_inc.log" | sed 's/^/  /'
  timeout 30 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/e7a_inc.rbc" | head -n 1 | sed 's/^/E7A | output (after)      | /'
  # Verify edited incremental matches --whole byte-for-byte
  rprolog_nosnap --whole -O2 "$ISO_WORK/main.pl" -g "m_main:run" -o "$OUT/e7a_inc_whole.rbc"
  if cmp -s "$OUT/e7a_inc.rbc" "$OUT/e7a_inc_whole.rbc"; then
    echo "E7A | incr byte-identity  | PASS (incr == --whole)"
  else
    echo "E7A | incr byte-identity  | FAIL"
    exit 1
  fi
  echo ""

  # --- E7B: Multi-module Quintus/SWI project (lists, clpfd, tabling + 4 user modules) ---
  echo "--- E7B: Multi-module Quintus/SWI (--extensions=swi; lists, clpfd, tabling + 4 modules) ---"
  SWI_WORK="$OUT/e7_swi"
  cp -r "$EXP/e7_swi" "$SWI_WORK"

  # 1. --whole
  t_whole=$(once_ms "$OUT/e7b_whole.log" env RPROLOG_INSTRUCTIONS=1 timeout 180 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --extensions=swi --whole --show-units -O2 "$SWI_WORK/app.pl" -g "run_app" -o "$OUT/e7b_whole.rbc")
  i_whole=$(grep 'rprolog: .* instructions' "$OUT/e7b_whole.log" | tail -n 1)
  u_whole=$(grep -c ': compiled' "$OUT/e7b_whole.log" || true)
  c_whole=$(grep -c ': cached' "$OUT/e7b_whole.log" || true)
  echo "E7B | --whole             | wall=${t_whole}ms | compiled=${u_whole} cached=${c_whole} | $i_whole"

  # 2. Cold store (fresh --store, NO snapshot)
  rm -rf "$OUT/st_swi_cold"
  t_cold=$(once_ms "$OUT/e7b_cold.log" env RPROLOG_INSTRUCTIONS=1 timeout 180 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --extensions=swi --store "$OUT/st_swi_cold" --show-units -O2 "$SWI_WORK/app.pl" -g "run_app" -o "$OUT/e7b_cold.rbc")
  i_cold=$(grep 'rprolog: .* instructions' "$OUT/e7b_cold.log" | tail -n 1)
  u_cold=$(grep -c ': compiled' "$OUT/e7b_cold.log" || true)
  c_cold=$(grep -c ': cached' "$OUT/e7b_cold.log" || true)
  echo "E7B | cold (no snapshot)  | wall=${t_cold}ms | compiled=${u_cold} cached=${c_cold} | $i_cold"

  # 3. Snapshot + cold overlay
  rm -rf "$OUT/st_swi_snap"
  t_snap=$(once_ms "$OUT/e7b_snap.log" env RPROLOG_INSTRUCTIONS=1 timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --snapshot "$SNAPSHOT_DIR" --extensions=swi --store "$OUT/st_swi_snap" --show-units -O2 "$SWI_WORK/app.pl" -g "run_app" -o "$OUT/e7b_snap.rbc")
  i_snap=$(grep 'rprolog: .* instructions' "$OUT/e7b_snap.log" | tail -n 1)
  u_snap=$(grep -c ': compiled' "$OUT/e7b_snap.log" || true)
  c_snap=$(grep -c ': cached' "$OUT/e7b_snap.log" || true)
  echo "E7B | snapshot+cold-store | wall=${t_snap}ms | compiled=${u_snap} cached=${c_snap} | $i_snap"

  # 4. Warm compile (snapshot + warm --store)
  t_warm=$(median_ms "$OUT/e7b_warm.log" env RPROLOG_INSTRUCTIONS=1 timeout 90 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --snapshot "$SNAPSHOT_DIR" --extensions=swi --store "$OUT/st_swi_snap" --show-units -O2 "$SWI_WORK/app.pl" -g "run_app" -o "$OUT/e7b_warm.rbc")
  i_warm=$(grep 'rprolog: .* instructions' "$OUT/e7b_warm.log" | tail -n 1)
  u_warm=$(grep -c ': compiled' "$OUT/e7b_warm.log" || true)
  c_warm=$(grep -c ': cached' "$OUT/e7b_warm.log" || true)
  echo "E7B | warm (all cached)   | wall=${t_warm}ms | compiled=${u_warm} cached=${c_warm} | $i_warm"

  # Verify byte-identity across --whole, snapshot, warm
  if cmp -s "$OUT/e7b_whole.rbc" "$OUT/e7b_snap.rbc" && cmp -s "$OUT/e7b_whole.rbc" "$OUT/e7b_warm.rbc"; then
    echo "E7B | byte-identity       | PASS (--whole == snapshot == warm, $(wc -c < "$OUT/e7b_whole.rbc" | tr -d ' ') bytes)"
  else
    echo "E7B | byte-identity       | FAIL"
    exit 1
  fi
  timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/e7b_snap.rbc" | head -n 1 | sed 's/^/E7B | output (before)     | /'

  # 5. Incremental edit (touch leaf module format_mod.pl)
  sed -i 's/v1/v2/' "$SWI_WORK/format_mod.pl"
  t_inc=$(once_ms "$OUT/e7b_inc.log" env RPROLOG_INSTRUCTIONS=1 timeout 120 "$RUNEVM" --heap-limit "$HEAP_CAP" "$RPROLOG_RBC" --share "$SHARE_DIR" --support "$SUPPORT_DIR" --snapshot "$SNAPSHOT_DIR" --extensions=swi --store "$OUT/st_swi_snap" --show-units -O2 "$SWI_WORK/app.pl" -g "run_app" -o "$OUT/e7b_inc.rbc")
  i_inc=$(grep 'rprolog: .* instructions' "$OUT/e7b_inc.log" | tail -n 1)
  u_inc=$(grep -c ': compiled' "$OUT/e7b_inc.log" || true)
  c_inc=$(grep -c ': cached' "$OUT/e7b_inc.log" || true)
  echo "E7B | incr edit (format)  | wall=${t_inc}ms | compiled=${u_inc} cached=${c_inc} | $i_inc"
  grep 'rprolog: unit\|rprolog: link' "$OUT/e7b_inc.log" | sed 's/^/  /'
  timeout 60 "$RUNEVM" --heap-limit "$HEAP_CAP" --jit=opt "$OUT/e7b_inc.rbc" | head -n 1 | sed 's/^/E7B | output (after)      | /'
  rprolog_nosnap --extensions=swi --whole -O2 "$SWI_WORK/app.pl" -g "run_app" -o "$OUT/e7b_inc_whole.rbc"
  if cmp -s "$OUT/e7b_inc.rbc" "$OUT/e7b_inc_whole.rbc"; then
    echo "E7B | incr byte-identity  | PASS (incr == --whole)"
  else
    echo "E7B | incr byte-identity  | FAIL"
    exit 1
  fi
  echo ""
}

case "$MODE" in
  e5)  run_e5 ;;
  e6)  run_e6 ;;
  e7)  run_e7 ;;
  all) run_e5; run_e6; run_e7 ;;
  *)   echo "usage: $0 [all|e5|e6|e7]" >&2; exit 2 ;;
esac
