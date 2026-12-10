#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT"

RSCHEME="./bin/rscheme"
RUNEVM="./bin/runevm"
RUNEVM_STACK="./bin/runevm-stack"

TMPD="$(mktemp -d)"
trap 'rm -rf "$TMPD"' EXIT

STORE_R7="$TMPD/store_r7"
STORE_R6="$TMPD/store_r6"

ALL_SRFIS=(1 2 6 8 9 11 13 14 16 26 27 28 39 48 69 95 111 151)

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); }
fail() { FAIL=$((FAIL + 1)); echo "FAIL: $*" >&2; }

echo "=== 1. Zero-leakage import checks (R7RS & R6RS without --ext) ==="
for n in "${ALL_SRFIS[@]}"; do
  if "$RSCHEME" --language=r7rs-small --no-store -e "(import (scheme base) (srfi $n)) #t" >/dev/null 2>&1; then
    fail "r7rs zero-leakage: (srfi $n) unexpectedly accepted without --ext"
  else
    pass
  fi
  if "$RSCHEME" --language=r6rs --no-store -e "(import (rnrs base (6)) (srfi $n)) #t" >/dev/null 2>&1; then
    fail "r6rs zero-leakage: (srfi $n) unexpectedly accepted without --ext"
  else
    pass
  fi
done

echo "=== 2. cond-expand zero-leakage & selective gating ==="
CE_EXPR='(import (scheme base) (scheme write)) (write (list'
for n in "${ALL_SRFIS[@]}"; do
  CE_EXPR="$CE_EXPR (cond-expand (srfi-$n #t) (else #f))"
done
CE_EXPR="$CE_EXPR )) (newline)"

OUT_NONE="$("$RSCHEME" --language=r7rs-small --no-store -e "$CE_EXPR")"
EXP_NONE="(#f #f #f #f #f #f #f #f #f #f #f #f #f #f #f #f #f #f)"
if [ "$OUT_NONE" = "$EXP_NONE" ]; then pass; else fail "cond-expand none: got $OUT_NONE, expected $EXP_NONE"; fi

OUT_ALL="$("$RSCHEME" --language=r7rs-small --ext=srfi --no-store -e "$CE_EXPR")"
EXP_ALL="(#t #t #t #t #t #t #t #t #t #t #t #t #t #t #t #t #t #t)"
if [ "$OUT_ALL" = "$EXP_ALL" ]; then pass; else fail "cond-expand srfi: got $OUT_ALL, expected $EXP_ALL"; fi

OUT_ONE="$("$RSCHEME" --language=r7rs-small --ext=srfi-1 --no-store -e "$CE_EXPR")"
EXP_ONE="(#t #f #f #f #f #f #f #f #f #f #f #f #f #f #f #f #f #f)"
if [ "$OUT_ONE" = "$EXP_ONE" ]; then pass; else fail "cond-expand srfi-1: got $OUT_ONE, expected $EXP_ONE"; fi

OUT_LAST="$("$RSCHEME" --language=r7rs-small --ext=srfi-151 --no-store -e "$CE_EXPR")"
EXP_LAST="(#f #f #f #f #f #f #f #f #f #f #f #f #f #f #f #f #f #t)"
if [ "$OUT_LAST" = "$EXP_LAST" ]; then pass; else fail "cond-expand srfi-151: got $OUT_LAST, expected $EXP_LAST"; fi

echo "=== 3. Individual --ext=srfi-N gating checks ==="
for n in "${ALL_SRFIS[@]}"; do
  EXT_FLAG="srfi-$n"
  if [ "$n" = "13" ]; then
    EXT_FLAG="srfi-13,srfi-14"
  fi
  if "$RSCHEME" --language=r7rs-small --ext="$EXT_FLAG" --store "$STORE_R7" -e "(import (only (scheme base) define) (srfi $n))" >/dev/null; then
    pass
  else
    fail "r7rs --ext=$EXT_FLAG failed to import (srfi $n)"
  fi
  if "$RSCHEME" --language=r6rs --ext="$EXT_FLAG" --store "$STORE_R6" -e "(import (only (rnrs base (6)) define) (srfi $n)) (define x 1)" >/dev/null; then
    pass
  else
    fail "r6rs --ext=$EXT_FLAG failed to import (srfi $n)"
  fi
done

echo "=== 4. Full R7RS suite across ScmInterp, runevm, runevm-stack ==="
if "$RSCHEME" --language=r7rs-small --ext=srfi --store "$STORE_R7" tests/scm/srfi/srfi_all_r7rs.scm; then pass; else fail "r7rs ScmInterp"; fi
"$RSCHEME" --language=r7rs-small --ext=srfi --store "$STORE_R7" -o "$TMPD/r7_reg.rbc" tests/scm/srfi/srfi_all_r7rs.scm
if "$RUNEVM" --jit=off "$TMPD/r7_reg.rbc"; then pass; else fail "r7rs runevm --jit=off"; fi
if "$RUNEVM" "$TMPD/r7_reg.rbc"; then pass; else fail "r7rs runevm default"; fi
if "$RUNEVM" --jit=all --jit-tier=2 "$TMPD/r7_reg.rbc"; then pass; else fail "r7rs runevm tier2-all"; fi
"$RSCHEME" --language=r7rs-small --ext=srfi --store "$STORE_R7" --target=stack -o "$TMPD/r7_stk.rbc" tests/scm/srfi/srfi_all_r7rs.scm
if "$RUNEVM_STACK" "$TMPD/r7_stk.rbc"; then pass; else fail "r7rs runevm-stack"; fi

echo "=== 5. Full R6RS suite across ScmInterp, runevm, runevm-stack ==="
if "$RSCHEME" --language=r6rs --ext=srfi --store "$STORE_R6" tests/scm/srfi/srfi_all_r6rs.scm; then pass; else fail "r6rs ScmInterp"; fi
"$RSCHEME" --language=r6rs --ext=srfi --store "$STORE_R6" -o "$TMPD/r6_reg.rbc" tests/scm/srfi/srfi_all_r6rs.scm
if "$RUNEVM" --jit=off "$TMPD/r6_reg.rbc"; then pass; else fail "r6rs runevm --jit=off"; fi
if "$RUNEVM" "$TMPD/r6_reg.rbc"; then pass; else fail "r6rs runevm default"; fi
"$RSCHEME" --language=r6rs --ext=srfi --store "$STORE_R6" --target=stack -o "$TMPD/r6_stk.rbc" tests/scm/srfi/srfi_all_r6rs.scm
if "$RUNEVM_STACK" "$TMPD/r6_stk.rbc"; then pass; else fail "r6rs runevm-stack"; fi

echo "=== 6. Differential tests against guile and chibi-scheme ==="
if command -v guile >/dev/null 2>&1; then
  guile --r7rs tests/scm/srfi/srfi_diff_guile.scm > "$TMPD/guile.out"
  "$RSCHEME" --language=r7rs-small --ext=srfi --store "$STORE_R7" tests/scm/srfi/srfi_diff_guile.scm > "$TMPD/rscheme_guile_interp.out"
  "$RSCHEME" --language=r7rs-small --ext=srfi --store "$STORE_R7" -o "$TMPD/dg.rbc" tests/scm/srfi/srfi_diff_guile.scm
  "$RUNEVM" "$TMPD/dg.rbc" > "$TMPD/rscheme_guile_vm.out"
  if diff -u "$TMPD/guile.out" "$TMPD/rscheme_guile_interp.out"; then pass; else fail "diff guile vs ScmInterp"; fi
  if diff -u "$TMPD/guile.out" "$TMPD/rscheme_guile_vm.out"; then pass; else fail "diff guile vs runevm"; fi
else
  echo "SKIP: guile not installed"
fi

if command -v chibi-scheme >/dev/null 2>&1; then
  chibi-scheme tests/scm/srfi/srfi_diff_chibi.scm > "$TMPD/chibi.out"
  "$RSCHEME" --language=r7rs-small --ext=srfi --store "$STORE_R7" tests/scm/srfi/srfi_diff_chibi.scm > "$TMPD/rscheme_chibi_interp.out"
  "$RSCHEME" --language=r7rs-small --ext=srfi --store "$STORE_R7" -o "$TMPD/dc.rbc" tests/scm/srfi/srfi_diff_chibi.scm
  "$RUNEVM" "$TMPD/dc.rbc" > "$TMPD/rscheme_chibi_vm.out"
  if diff -u "$TMPD/chibi.out" "$TMPD/rscheme_chibi_interp.out"; then pass; else fail "diff chibi vs ScmInterp"; fi
  if diff -u "$TMPD/chibi.out" "$TMPD/rscheme_chibi_vm.out"; then pass; else fail "diff chibi vs runevm"; fi
else
  echo "SKIP: chibi-scheme not installed"
fi

echo "=== SUMMARY: $PASS checks passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
