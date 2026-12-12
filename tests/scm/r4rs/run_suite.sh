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
  share/rscheme/r4rs/init.scm
)

TMPDIR_SUITE="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_SUITE"' EXIT

echo "=== R4RS Core & Data Tests (ScmInterp, runevm, runevm-stack) ==="
out_interp="$(timeout 60 "$RSCHEME" --language=r4rs "${COMMON_FILES[@]}" tests/scm/r4rs/core_and_data.scm)"
echo "$out_interp"
echo "$out_interp" | grep -q "^PASS r4rs/core_and_data"

rbc_reg="$TMPDIR_SUITE/core_reg.rbc"
rbc_stk="$TMPDIR_SUITE/core_stk.rbc"
timeout 120 "$RSCHEME" --language=r4rs "${COMMON_FILES[@]}" tests/scm/r4rs/core_and_data.scm -o "$rbc_reg"
timeout 120 "$RSCHEME" --language=r4rs --target=stack "${COMMON_FILES[@]}" tests/scm/r4rs/core_and_data.scm -o "$rbc_stk"

out_reg="$(timeout 60 "$RUNEVM" $HEAP_LIMIT "$rbc_reg")"
out_stk="$(timeout 60 "$RUNEVM_STK" $HEAP_LIMIT "$rbc_stk")"
if [ "$out_reg" != "$out_interp" ] || [ "$out_stk" != "$out_interp" ]; then
  echo "FAIL r4rs/core_and_data: VM output mismatch" >&2
  exit 1
fi

echo "=== R4RS Default Macro Rejection Tests (no --ext=r4rs-macros) ==="
reject_r4rs() {
  local label="$1"
  local expr="$2"
  if timeout 30 "$RSCHEME" --language=r4rs -e "$expr" >/dev/null 2>&1; then
    echo "FAIL r4rs reject ($label): unexpectedly accepted: $expr" >&2
    exit 1
  fi
  echo "PASS r4rs reject: $label"
}

reject_r4rs "define-syntax" "(define-syntax m (syntax-rules () ((m x) x)))"
reject_r4rs "let-syntax" "(let-syntax ((m (syntax-rules () ((m x) x)))) (m 1))"
reject_r4rs "letrec-syntax" "(letrec-syntax ((m (syntax-rules () ((m x) x)))) (m 1))"
reject_r4rs "macros_ext.scm without --ext" "(begin $(cat tests/scm/r4rs/macros_ext.scm))"
reject_r4rs "block comment" "#| comment |# 1"
reject_r4rs "datum comment" "#;(+ 1 2) 3"
reject_r4rs "brackets" "[+ 1 2]"
reject_r4rs "pipe symbol" "'|a b|"
reject_r4rs "long bool #true" "#true"
reject_r4rs "unquoted vector" "#(1 2 3)"

echo "=== R4RS Appendix Macros Tests (--ext=r4rs-macros: ScmInterp, runevm, runevm-stack) ==="
out_mac_interp="$(timeout 60 "$RSCHEME" --language=r4rs --ext=r4rs-macros "${COMMON_FILES[@]}" share/rscheme/r4rs/macros.scm tests/scm/r4rs/macros_ext.scm)"
echo "$out_mac_interp"
echo "$out_mac_interp" | grep -q "^PASS r4rs/macros_ext"

mac_reg="$TMPDIR_SUITE/mac_reg.rbc"
mac_stk="$TMPDIR_SUITE/mac_stk.rbc"
timeout 120 "$RSCHEME" --language=r4rs --ext=r4rs-macros "${COMMON_FILES[@]}" share/rscheme/r4rs/macros.scm tests/scm/r4rs/macros_ext.scm -o "$mac_reg"
timeout 120 "$RSCHEME" --language=r4rs --ext=r4rs-macros --target=stack "${COMMON_FILES[@]}" share/rscheme/r4rs/macros.scm tests/scm/r4rs/macros_ext.scm -o "$mac_stk"

out_mac_reg="$(timeout 60 "$RUNEVM" $HEAP_LIMIT "$mac_reg")"
out_mac_stk="$(timeout 60 "$RUNEVM_STK" $HEAP_LIMIT "$mac_stk")"
if [ "$out_mac_reg" != "$out_mac_interp" ] || [ "$out_mac_stk" != "$out_mac_interp" ]; then
  echo "FAIL r4rs/macros_ext: VM output mismatch" >&2
  exit 1
fi

echo "ALL R4RS SUITE CHECKS PASSED"
