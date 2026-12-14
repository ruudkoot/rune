#!/bin/sh
# Reproducible runner for Milestone M3 hand-written Mid experiments E1-E4.
# Compiles each .mid experiment with Rune (--lint=2 at -O2 and -O0), verifies
# checksum equivalence across optimization levels, VMs, and variants within each
# experiment, enforces --heap-limit 536870912, measures runevm (Tiers 0/1/2),
# runevm-stack, runeopt (if available), and compares against chezscheme,
# plt-r6rs, and guile --r6rs on ref_scheme.scm.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../../.." && pwd)
EXP="$ROOT/tests/scm/experiments"
OUT="${TMPDIR:-/tmp}/rscheme_exp_$$"
mkdir -p "$OUT"
trap 'rm -rf "$OUT"' EXIT

RUNE="$ROOT/bin/rune"
RUNEVM="$ROOT/bin/runevm"
RUNEVM_STACK="$ROOT/bin/runevm-stack"
RUNEOPT="$ROOT/bin/runeopt"
HEAP_LIMIT=536870912

EXPERIMENTS="
e1_cps e1_direct_unchecked e1_direct_okerr e1_direct_flag
e2_flat_lazy e2_flat_eager e2_nested
e3_multival_sentinel e3_two_arg_k e3_cwv_fusion
e4_specialized e4_uniform_vec
"

median3_wall_ms() {
  python3 -c '
import subprocess, sys, time
cmd = sys.argv[1]
ts = []
for _ in range(3):
    t0 = time.perf_counter()
    subprocess.check_call(cmd, shell=True, stdout=subprocess.DEVNULL)
    ts.append((time.perf_counter() - t0) * 1000.0)
print(f"{sorted(ts)[1]:.2f}")
' "$1"
}

echo "=== 1. Compiling and verifying E1-E4 (-O2, -O0, stack; --lint=2; --heap-limit $HEAP_LIMIT) ==="
for name in $EXPERIMENTS; do
  mid="$EXP/$name.mid"
  "$RUNE" --read-mid "$mid" --lint=2 -O2 -o "$OUT/$name.o2.rbc"
  "$RUNE" --read-mid "$mid" --lint=2 -O0 -o "$OUT/$name.o0.rbc"
  "$RUNE" --read-mid "$mid" --lint=2 -O2 --target=stack -o "$OUT/$name.stack.rbc"

  "$RUNEVM" --heap-limit "$HEAP_LIMIT" --jit=opt "$OUT/$name.o2.rbc" > "$OUT/$name.o2.out"
  "$RUNEVM" --heap-limit "$HEAP_LIMIT" --jit=opt "$OUT/$name.o0.rbc" > "$OUT/$name.o0.out"
  "$RUNEVM_STACK" --heap-limit "$HEAP_LIMIT" "$OUT/$name.stack.rbc" > "$OUT/$name.stack.out"

  grep -E '^checksum=' "$OUT/$name.o2.out" > "$OUT/$name.o2.chk"
  grep -E '^checksum=' "$OUT/$name.o0.out" > "$OUT/$name.o0.chk"
  grep -E '^checksum=' "$OUT/$name.stack.out" > "$OUT/$name.stack.chk"

  diff -u "$OUT/$name.o2.chk" "$OUT/$name.o0.chk"
  diff -u "$OUT/$name.o2.chk" "$OUT/$name.stack.chk"
  echo "OK: $name ($(cat "$OUT/$name.o2.chk"); -O2 == -O0 == stack, lint=2 passed)"
done

# Cross-variant checksum parity
for grp in "e1_cps e1_direct_unchecked e1_direct_okerr e1_direct_flag" \
           "e2_flat_lazy e2_flat_eager e2_nested" \
           "e3_multival_sentinel e3_two_arg_k e3_cwv_fusion" \
           "e4_specialized e4_uniform_vec"; do
  set -- $grp
  ref="$1"
  shift
  for other in "$@"; do
    diff -u "$OUT/$ref.o2.chk" "$OUT/$other.o2.chk"
  done
  echo "PARITY OK: $grp ($(cat "$OUT/$ref.o2.chk"))"
done

echo ""
echo "=== 2. Detailed Measurements (-O2, --heap-limit $HEAP_LIMIT, median of 3 runs) ==="
for name in $EXPERIMENTS; do
  echo ""
  echo "----------------------------------------------------------------"
  echo "EXPERIMENT: $name"
  echo "----------------------------------------------------------------"
  echo "[runevm --jit=opt (Tier 2)]"
  "$RUNEVM" --heap-limit "$HEAP_LIMIT" --jit=opt --count "$OUT/$name.o2.rbc"
  t2_wall=$(median3_wall_ms "\"$RUNEVM\" --heap-limit $HEAP_LIMIT --jit=opt \"$OUT/$name.o2.rbc\"")
  echo "tier2_wall_ms=$t2_wall"

  echo "[runevm --jit=baseline (Tier 1)]"
  t1_wall=$(median3_wall_ms "\"$RUNEVM\" --heap-limit $HEAP_LIMIT --jit=baseline \"$OUT/$name.o2.rbc\"")
  echo "tier1_wall_ms=$t1_wall"

  echo "[runevm --jit=off (Tier 0)]"
  t0_wall=$(median3_wall_ms "\"$RUNEVM\" --heap-limit $HEAP_LIMIT --jit=off \"$OUT/$name.o2.rbc\"")
  echo "tier0_wall_ms=$t0_wall"

  echo "[runevm-stack]"
  "$RUNEVM_STACK" --heap-limit "$HEAP_LIMIT" --count "$OUT/$name.stack.rbc" | grep -E '^(checksum=|.*_ns=|.*_ins=|runevm)'
  st_wall=$(median3_wall_ms "\"$RUNEVM_STACK\" --heap-limit $HEAP_LIMIT \"$OUT/$name.stack.rbc\"")
  echo "stack_wall_ms=$st_wall"

  if [ -x "$RUNEOPT" ]; then
    if "$RUNEOPT" "$OUT/$name.stack.rbc" -o "$OUT/$name.native" 2>/dev/null; then
      echo "[runeopt (native x86-64 AOT)]"
      "$RUNEOPT" --version 2>/dev/null || true
      "$OUT/$name.native" | grep -E '^(checksum=|.*_ns=|.*_ins=)'
      nat_wall=$(median3_wall_ms "\"$OUT/$name.native\"")
      echo "native_wall_ms=$nat_wall"
    fi
  fi
done

echo ""
echo "=== 3. External Scheme Reference Oracles (ref_scheme.scm: E1 workload) ==="
if command -v chezscheme >/dev/null 2>&1; then
  c_out=$(chezscheme --program "$EXP/ref_scheme.scm" </dev/null)
  c_ms=$(median3_wall_ms "chezscheme --program \"$EXP/ref_scheme.scm\" </dev/null")
  echo "chezscheme (9.5.8): $c_out | median_wall_ms=$c_ms (incl. startup)"
fi
if command -v plt-r6rs >/dev/null 2>&1; then
  p_out=$(plt-r6rs "$EXP/ref_scheme.scm" </dev/null)
  p_ms=$(median3_wall_ms "plt-r6rs \"$EXP/ref_scheme.scm\" </dev/null")
  echo "plt-r6rs (Racket 8.10): $p_out | median_wall_ms=$p_ms (incl. startup)"
fi
if command -v guile >/dev/null 2>&1; then
  g_out=$(guile --no-auto-compile -q --r6rs "$EXP/ref_scheme.scm" </dev/null 2>/dev/null)
  g_ms=$(median3_wall_ms "guile --no-auto-compile -q --r6rs \"$EXP/ref_scheme.scm\" </dev/null 2>/dev/null")
  echo "guile (3.0.9 --r6rs): $g_out | median_wall_ms=$g_ms (incl. startup)"
fi
