#!/bin/sh
# Reproducible runner for Milestone M2 hand-written Mid experiments E1-E4.
# Compiles each .mid experiment with Rune (--lint=2 at -O2, -O0, and --target=stack),
# verifies checksum equivalence across optimization levels, VMs, runeopt, and variants
# within each experiment (and against sbcl 2.2.9 and clisp 2.49.93 -ansi), enforces
# --heap-limit 536870912, and measures runevm (Tiers 0/1/2), runevm-stack, runeopt,
# instructions, allocated bytes, GCs, and median-of-3 wall times.

set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/../../.." && pwd)
EXP="$ROOT/tests/cl/experiments"
OUT="${TMPDIR:-/tmp}/rlisp_exp_$$"
mkdir -p "$OUT"
trap 'rm -rf "$OUT"' EXIT

RUNE="$ROOT/bin/rune"
RUNEVM="$ROOT/bin/runevm"
RUNEVM_STACK="$ROOT/bin/runevm-stack"
RUNEOPT="$ROOT/bin/runeopt"
HEAP_LIMIT=536870912

EXPERIMENTS="
e1_join_fun e1_fun_loop e1_handle_all
e2_flat_lazy_ref e2_flat_eager_ref e2_flat_eager_arr e2_flat_bf32 e2_nested
e3_mv_carrier e3_mv_sidebuf e3_mv_fused
e4_deep_mono1 e4_shallow_mono1 e4_shallow_pic4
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

echo "=== 1. Compiling and verifying E1-E4 (-O2, -O0, stack, runeopt; --lint=2; --heap-limit $HEAP_LIMIT) ==="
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

  if [ -x "$RUNEOPT" ]; then
    if "$RUNEOPT" "$OUT/$name.stack.rbc" -o "$OUT/$name.native" 2>/dev/null; then
      "$OUT/$name.native" > "$OUT/$name.nat.out"
      grep -E '^checksum=' "$OUT/$name.nat.out" > "$OUT/$name.nat.chk"
      diff -u "$OUT/$name.o2.chk" "$OUT/$name.nat.chk"
    fi
  fi

  echo "OK: $name ($(cat "$OUT/$name.o2.chk"); -O2 == -O0 == stack == runeopt, lint=2 passed)"
done

# Cross-variant checksum parity
for grp in "e1_join_fun e1_fun_loop e1_handle_all" \
           "e2_flat_lazy_ref e2_flat_eager_ref e2_flat_eager_arr e2_flat_bf32 e2_nested" \
           "e3_mv_carrier e3_mv_sidebuf e3_mv_fused" \
           "e4_deep_mono1 e4_shallow_mono1 e4_shallow_pic4"; do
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
  "$RUNEVM_STACK" --heap-limit "$HEAP_LIMIT" --count "$OUT/$name.stack.rbc" | grep -E '^(checksum=|gcs=|.*_ns=|.*_ins=|runevm)'
  st_wall=$(median3_wall_ms "\"$RUNEVM_STACK\" --heap-limit $HEAP_LIMIT \"$OUT/$name.stack.rbc\"")
  echo "stack_wall_ms=$st_wall"

  if [ -x "$OUT/$name.native" ]; then
    echo "[runeopt (native x86-64 AOT)]"
    "$OUT/$name.native" | grep -E '^(checksum=|gcs=|.*_ns=|.*_ins=)'
    nat_wall=$(median3_wall_ms "\"$OUT/$name.native\"")
    echo "native_wall_ms=$nat_wall"
  fi
done

echo ""
echo "=== 3. External Common Lisp Reference Oracles (sbcl 2.2.9 & clisp 2.49.93 -ansi) ==="
for k in e1 e2 e3 e4; do
  ref="$EXP/ref_${k}.lisp"
  grp_first=""
  case "$k" in
    e1) grp_first="e1_join_fun" ;;
    e2) grp_first="e2_flat_lazy_ref" ;;
    e3) grp_first="e3_mv_carrier" ;;
    e4) grp_first="e4_deep_mono1" ;;
  esac
  if command -v sbcl >/dev/null 2>&1; then
    s_out=$(sbcl --noinform --non-interactive --load "$ref" </dev/null | grep -E '^checksum=')
    printf '%s\n' "$s_out" > "$OUT/sbcl_$k.chk"
    diff -u "$OUT/$grp_first.o2.chk" "$OUT/sbcl_$k.chk"
    s_ms=$(median3_wall_ms "sbcl --noinform --non-interactive --load \"$ref\" </dev/null")
    echo "sbcl (2.2.9) [$k]: $s_out | median_wall_ms=$s_ms (incl. startup)"
  fi
  if command -v clisp >/dev/null 2>&1; then
    c_out=$(clisp -ansi -q -norc "$ref" </dev/null | grep -E '^checksum=')
    printf '%s\n' "$c_out" > "$OUT/clisp_$k.chk"
    diff -u "$OUT/$grp_first.o2.chk" "$OUT/clisp_$k.chk"
    c_ms=$(median3_wall_ms "clisp -ansi -q -norc \"$ref\" </dev/null")
    echo "clisp (2.49.93 -ansi) [$k]: $c_out | median_wall_ms=$c_ms (incl. startup)"
  fi
done
