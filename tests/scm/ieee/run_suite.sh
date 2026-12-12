#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT"

RSCHEME="bin/rscheme"
RUNEVM="bin/runevm"
RUNEVM_STK="bin/runevm-stack"
HEAP_LIMIT="--heap-limit 536870912"

COMMON_FILES=(
  share/rscheme/common/list.scm
  share/rscheme/common/control.scm
  share/rscheme/common/char.scm
  share/rscheme/common/string.scm
  share/rscheme/common/vector.scm
  share/rscheme/common/math.scm
  share/rscheme/ieee/init.scm
)

TMPDIR_SUITE="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_SUITE"' EXIT

echo "=== IEEE 1178-1990 Positive Tests (ScmInterp, runevm, runevm-stack) ==="
for t in tests/scm/ieee/core_forms.scm tests/scm/ieee/data_types.scm tests/scm/ieee/numeric_tower.scm tests/scm/ieee/io_and_syntax.scm; do
  name="$(basename "$t" .scm)"
  mkdir -p "$TMPDIR_SUITE/${name}_interp" "$TMPDIR_SUITE/${name}_reg" "$TMPDIR_SUITE/${name}_stk"
  out_interp="$(cd "$TMPDIR_SUITE/${name}_interp" && timeout 60 "$ROOT/$RSCHEME" --language=ieee "$ROOT/$t")"
  echo "$out_interp"
  echo "$out_interp" | grep -q "^PASS ieee/${name}"

  rbc_reg="$TMPDIR_SUITE/${name}_reg.rbc"
  rbc_stk="$TMPDIR_SUITE/${name}_stk.rbc"
  timeout 120 "$RSCHEME" --language=ieee "$t" -o "$rbc_reg"
  timeout 120 "$RSCHEME" --language=ieee --target=stack "$t" -o "$rbc_stk"

  out_reg="$(cd "$TMPDIR_SUITE/${name}_reg" && timeout 60 "$ROOT/$RUNEVM" $HEAP_LIMIT "$rbc_reg")"
  out_stk="$(cd "$TMPDIR_SUITE/${name}_stk" && timeout 60 "$ROOT/$RUNEVM_STK" $HEAP_LIMIT "$rbc_stk")"
  if [ "$out_reg" != "$out_interp" ]; then
    echo "FAIL ieee/${name}: runevm output mismatch: $out_reg vs $out_interp" >&2
    exit 1
  fi
  if [ "$out_stk" != "$out_interp" ]; then
    echo "FAIL ieee/${name}: runevm-stack output mismatch: $out_stk vs $out_interp" >&2
    exit 1
  fi
done

echo "=== IEEE 1178-1990 Strict Rejection Tests ==="
reject_expr() {
  local label="$1"
  local expr="$2"
  if timeout 30 "$RSCHEME" --language=ieee -e "$expr" >/dev/null 2>&1; then
    echo "FAIL ieee reject ($label): unexpectedly accepted: $expr" >&2
    exit 1
  fi
  echo "PASS ieee reject: $label"
}

reject_expr "define-syntax" "(define-syntax m (syntax-rules () ((m x) x)))"
reject_expr "let-syntax" "(let-syntax ((m (syntax-rules () ((m x) x)))) (m 1))"
reject_expr "letrec-syntax" "(letrec-syntax ((m (syntax-rules () ((m x) x)))) (m 1))"
reject_expr "delay" "(delay 1)"
reject_expr "force" "(force (lambda () 1))"
reject_expr "load" '(load "foo.scm")'
reject_expr "char-ready?" "(char-ready?)"
reject_expr "transcript-on" '(transcript-on "t.log")'
reject_expr "transcript-off" "(transcript-off)"
reject_expr "with-input-from-file" '(with-input-from-file "f" (lambda () 1))'
reject_expr "with-output-to-file" '(with-output-to-file "f" (lambda () 1))'
reject_expr "block comment" "#| comment |# 1"
reject_expr "datum comment" "#;(+ 1 2) 3"
reject_expr "brackets" "[+ 1 2]"
reject_expr "pipe symbol" "'|a b|"
reject_expr "long bool #true" "#true"
reject_expr "long bool #false" "#false"
reject_expr "r7rs bytevector #u8" "#u8(1 2 3)"
reject_expr "r6rs bytevector #vu8" "#vu8(1 2 3)"
reject_expr "unquoted vector" "#(1 2 3)"

echo "ALL IEEE 1178-1990 SUITE CHECKS PASSED"
