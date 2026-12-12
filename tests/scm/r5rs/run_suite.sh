#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
cd "$ROOT"

RSCHEME="bin/rscheme"
RUNEVM="bin/runevm"
RUNEVM_STK="bin/runevm-stack"
HEAP_LIMIT="--heap-limit 536870912"

# Runtime-ready R5RS environment files (common/io.scm and r5rs/io.scm require
# open-input-file/open-output-file/close-*-port/%transcript-* in ScmUnits/ScmExpand).
R5RS_ENV_FILES=(
  share/rscheme/common/list.scm
  share/rscheme/common/control.scm
  share/rscheme/common/char.scm
  share/rscheme/common/string.scm
  share/rscheme/common/vector.scm
  share/rscheme/common/math.scm
  share/rscheme/r5rs/control.scm
  share/rscheme/r5rs/macros.scm
  share/rscheme/r5rs/env.scm
  share/rscheme/r5rs/init.scm
)

TMPDIR_SUITE="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_SUITE"' EXIT

echo "=== R5RS Positive Tests (ScmInterp, runevm, runevm-stack) ==="
for t in tests/scm/r5rs/core_r5rs.scm tests/scm/r5rs/macros_r5rs.scm tests/scm/r5rs/control_eval_r5rs.scm; do
  name="$(basename "$t" .scm)"
  out_interp="$(timeout 60 "$RSCHEME" --language=r5rs "${R5RS_ENV_FILES[@]}" "$t")"
  echo "$out_interp"
  echo "$out_interp" | grep -q "^PASS r5rs/${name}"

  rbc_reg="$TMPDIR_SUITE/${name}_reg.rbc"
  rbc_stk="$TMPDIR_SUITE/${name}_stk.rbc"
  timeout 120 "$RSCHEME" --language=r5rs "${R5RS_ENV_FILES[@]}" "$t" -o "$rbc_reg"
  timeout 120 "$RSCHEME" --language=r5rs --target=stack "${R5RS_ENV_FILES[@]}" "$t" -o "$rbc_stk"

  out_reg="$(timeout 60 "$RUNEVM" $HEAP_LIMIT "$rbc_reg")"
  out_stk="$(timeout 60 "$RUNEVM_STK" $HEAP_LIMIT "$rbc_stk")"
  if [ "$out_reg" != "$out_interp" ]; then
    echo "FAIL r5rs/${name}: runevm output mismatch" >&2
    echo "interp: $out_interp" >&2
    echo "runevm: $out_reg" >&2
    exit 1
  fi
  if [ "$out_stk" != "$out_interp" ]; then
    echo "FAIL r5rs/${name}: runevm-stack output mismatch" >&2
    echo "interp: $out_interp" >&2
    echo "stack:  $out_stk" >&2
    exit 1
  fi
done

echo "=== R5RS Strict Rejection Tests (no R6RS/R7RS/SRFI leakage) ==="
reject_r5rs() {
  local label="$1"
  local expr="$2"
  if timeout 30 "$RSCHEME" --language=r5rs -e "$expr" >/dev/null 2>&1; then
    echo "FAIL r5rs reject ($label): unexpectedly accepted: $expr" >&2
    exit 1
  fi
  echo "PASS r5rs reject: $label"
}

# R6RS/R7RS lexical forms rejected in R5RS
reject_r5rs "block comment" "#| comment |# 1"
reject_r5rs "datum comment" "#;(+ 1 2) 3"
reject_r5rs "brackets" "[+ 1 2]"
reject_r5rs "pipe symbol" "'|a b|"
reject_r5rs "long bool #true" "#true"
reject_r5rs "long bool #false" "#false"
reject_r5rs "r7rs bytevector #u8" "#u8(1 2 3)"
reject_r5rs "r6rs bytevector #vu8" "#vu8(1 2 3)"
reject_r5rs "datum label #0=" "'#0=(1 . #0#)"
reject_r5rs "unquoted vector" "#(1 2 3)"

# R6RS/R7RS/SRFI special forms & macro extensions rejected in R5RS
reject_r5rs "custom ellipsis syntax-rules" "(define-syntax m (syntax-rules ::: () ((m x :::) (list x :::))))"
reject_r5rs "guard" "(guard (e (else 1)) 2)"
reject_r5rs "define-library" "(define-library (foo) (export))"
reject_r5rs "define-record-type" "(define-record-type foo (make-foo) foo?)"
reject_r5rs "when" "(when #t 1)"
reject_r5rs "unless" "(unless #f 1)"
reject_r5rs "case-lambda" "(case-lambda ((x) x))"
reject_r5rs "letrec*" "(letrec* ((x 1)) x)"
reject_r5rs "let-values" "(let-values (((a b) (values 1 2))) (+ a b))"
reject_r5rs "define-values" "(define-values (a b) (values 1 2))"
reject_r5rs "make-parameter" "(make-parameter 1)"
reject_r5rs "parameterize" "(parameterize () 1)"
reject_r5rs "with-exception-handler" "(with-exception-handler (lambda (e) e) (lambda () 1))"
reject_r5rs "raise" "(raise 1)"
reject_r5rs "raise-continuable" "(raise-continuable 1)"
reject_r5rs "syntax-case" "(syntax-case 1 () (_ 2))"
reject_r5rs "syntax-error" '(syntax-error "boom")'
reject_r5rs "cond-expand" "(cond-expand (r7rs 1) (else 2))"
reject_r5rs "import srfi-1" "(import (srfi 1))"
reject_r5rs "import scheme base" "(import (scheme base))"
reject_r5rs "import rnrs base" "(import (rnrs base))"

# R5RS eval environment validation
reject_r5rs "scheme-report-environment 4" "(scheme-report-environment 4)"
reject_r5rs "null-environment 4" "(null-environment 4)"
reject_r5rs "null-environment 5 lacks +" "(eval '(+ 1 2) (null-environment 5))"

echo "ALL R5RS SUITE CHECKS PASSED"
