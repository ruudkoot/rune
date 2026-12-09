#!/bin/sh
# Reproducible runner for Milestone M5 hand-written Mid experiments E1-E4
# Compiles each .mid experiment with Rune (--lint=2 at -O2 and -O0), verifies
# checksum equivalence across optimization levels and VMs, measures runevm
# (Tier 0/1/2), runevm-stack, runeopt (if available), and compares against
# swipl and gprolog on reference ISO Prolog kernels.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../../.." && pwd)
EXP="$ROOT/tests/pl/experiments"
OUT="${TMPDIR:-/tmp}/rprolog_exp_$$"
mkdir -p "$OUT"
trap 'rm -rf "$OUT"' EXIT

RUNE="$ROOT/bin/rune"
RUNEVM="$ROOT/bin/runevm"
RUNEVM_STACK="$ROOT/bin/runevm-stack"
RUNEOPT="$ROOT/bin/runeopt"

EXPERIMENTS="e1_nrev_2cont e1_nrev_direct e1_queens_2cont e2_term_flat e3_trail e4_deref_switch"

echo "=== Compiling and checking E1-E4 (-O2 and -O0, --lint=2) ==="
for name in $EXPERIMENTS; do
  mid="$EXP/$name.mid"
  "$RUNE" --read-mid "$mid" --lint=2 -O2 -o "$OUT/$name.o2.rbc"
  "$RUNE" --read-mid "$mid" --lint=2 -O0 -o "$OUT/$name.o0.rbc"
  "$RUNE" --read-mid "$mid" --lint=2 -O2 --target=stack -o "$OUT/$name.stack.rbc"

  "$RUNEVM" --jit=opt "$OUT/$name.o2.rbc" > "$OUT/$name.o2.out"
  "$RUNEVM" --jit=opt "$OUT/$name.o0.rbc" > "$OUT/$name.o0.out"
  "$RUNEVM_STACK" "$OUT/$name.stack.rbc" > "$OUT/$name.stack.out"

  # Verify identical semantic checksums/solutions across -O2, -O0, and stack VM
  grep -E '^(checksum|solutions|trail_pushes|trail_peak|trail_end)=' "$OUT/$name.o2.out" > "$OUT/$name.o2.chk"
  grep -E '^(checksum|solutions|trail_pushes|trail_peak|trail_end)=' "$OUT/$name.o0.out" > "$OUT/$name.o0.chk"
  grep -E '^(checksum|solutions|trail_pushes|trail_peak|trail_end)=' "$OUT/$name.stack.out" > "$OUT/$name.stack.chk"

  diff -u "$OUT/$name.o2.chk" "$OUT/$name.o0.chk"
  diff -u "$OUT/$name.o2.chk" "$OUT/$name.stack.chk"
  echo "OK: $name (-O2 == -O0 == stack VM, lint=2 passed)"
done

echo ""
echo "=== Detailed Measurements (-O2) ==="
for name in $EXPERIMENTS; do
  echo ""
  echo "----------------------------------------------------------------"
  echo "EXPERIMENT: $name"
  echo "----------------------------------------------------------------"
  echo "[runevm --jit=opt (Tier 2)]"
  "$RUNEVM" --jit=opt --count "$OUT/$name.o2.rbc"
  echo "[runevm --jit=baseline (Tier 1)]"
  "$RUNEVM" --jit=baseline "$OUT/$name.o2.rbc" | grep -E '^(===|ns=)'
  echo "[runevm --jit=off (Tier 0 interp)]"
  "$RUNEVM" --jit=off "$OUT/$name.o2.rbc" | grep -E '^(===|ns=)'
  echo "[runevm-stack]"
  "$RUNEVM_STACK" --count "$OUT/$name.stack.rbc" | grep -E '^(===|ns=|runevm)'
  if [ -x "$RUNEOPT" ]; then
    if "$RUNEOPT" "$OUT/$name.stack.rbc" -o "$OUT/$name.native" 2>/dev/null; then
      echo "[runeopt (native x86-64 AOT)]"
      "$OUT/$name.native" | grep -E '^(===|checksum=|solutions=|ns=)'
    fi
  fi
done

echo ""
echo "=== External Prolog Reference Oracles (ref_prolog.pl) ==="
if command -v swipl >/dev/null 2>&1; then
  echo "--- SWI-Prolog ($(swipl --version 2>&1)) ---"
  for goal in run_nrev run_queens run_deriv; do
    t0=$(date +%s%N)
    out=$(swipl -q -s "$EXP/ref_prolog.pl" -g "$goal, halt" < /dev/null)
    t1=$(date +%s%N)
    ms=$(( (t1 - t0) / 1000000 ))
    echo "swipl $goal: $out (wall=${ms}ms, incl. startup)"
  done
  # Pure in-process CPU time without startup
  swipl -q -s "$EXP/ref_prolog.pl" -g "
    statistics(cputime, T0), run_nrev, statistics(cputime, T1), D1 is (T1 - T0) * 1000, format('swipl_cpu nrev=~2f ms~n', [D1]),
    statistics(cputime, T2), run_queens, statistics(cputime, T3), D2 is (T3 - T2) * 1000, format('swipl_cpu queens=~2f ms~n', [D2]),
    statistics(cputime, T4), run_deriv, statistics(cputime, T5), D3 is (T5 - T4) * 1000, format('swipl_cpu deriv=~2f ms~n', [D3]),
    halt" < /dev/null
fi

if command -v gprolog >/dev/null 2>&1; then
  echo "--- GNU Prolog ($(gprolog --version 2>&1 | head -n 1)) ---"
  for goal in run_nrev run_queens run_deriv; do
    gprolog --consult-file "$EXP/ref_prolog.pl" --query-goal \
      "statistics(cpu_time, [T0, _]), $goal, statistics(cpu_time, [T1, _]), D is T1 - T0, write('gprolog_cpu $goal='), write(D), write(' ms'), nl, halt" \
      < /dev/null 2>&1 | grep -E '(_checksum=|_solutions=|gprolog_cpu )'
  done
fi
