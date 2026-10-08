#!/bin/bash
# run-all.sh -- run the calibration programs through runespec-proto, compare
# with .expected, log numbers.  Usage: ./run-all.sh [TAG] [SPEC.rs ...]
# Default spec files: spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs.
# Outputs go under tests/out/spec-proto/TAG/ (ignored by git).
cd "$(dirname "$0")" || exit 1
ROOT=../..
T=$ROOT/tests
TAG=${1:-full}; shift
if [ $# -gt 0 ]; then SPECS="$*"; else SPECS="$ROOT/spec/sml97/core.rs $ROOT/spec/sml97/modules.rs $ROOT/spec/sml97/programs.rs"; fi
O=$T/out/spec-proto/$TAG
mkdir -p "$O"
ulimit -v 3000000 2>/dev/null
LANG_PROGS="dec.val_simple dec.valrec_fn dec.fun_curried dec.datatype.poly_tree dec.exception_decl exp.case_match exp.handle_rules exp.let_scoping pat.ref_deref ty.infer.letpoly_id ty.infer.valuerestriction_mono ty.tyvar.explicit_scoped ty.overload.default_int ty.record.flex_program ty.exhaustive_warnings mod.functor.generative_exn mod.functor_basic mod.wheretype_basic mod.ascription.opaque_basic dec.toplevelexp_it"
ERR_PROGS="err.toplevel_tyvar err.toplevel_tyvar_fn err.tyvar_rescoped err.functor_generative_types"
pass=0; total=0
printf "%-36s %-6s %s\n" program result detail
for p in $LANG_PROGS; do
  f=$T/lang/$p.sml
  start=$(date +%s.%N)
  nice -n 19 timeout 300 ./runespec-proto $SPECS $f --count > $O/$p.out 2> $O/$p.err; rc=$?
  end=$(date +%s.%N)
  ms=$(echo "($end - $start) * 1000" | bc | cut -d. -f1)
  lines=$(grep -vc '^\s*(\*\|^\s*$' $f)
  cnt=$(grep '^count:' $O/$p.err | sed 's/^count: //')
  if [ $rc -eq 0 ] && diff -q $O/$p.out $T/lang/$p.expected > /dev/null; then res=PASS; pass=$((pass+1)); else res=FAIL; fi
  total=$((total+1))
  detail=$(grep -v '^mode:\|^count:\|^spec-warning:\|warning:' $O/$p.err | head -1)
  printf "%-36s %-6s wall=%sms lines=%s %s %s\n" $p $res $ms $lines "$cnt" "$detail"
done
for p in $ERR_PROGS; do
  f=$T/errors/$p.sml
  start=$(date +%s.%N)
  nice -n 19 timeout 300 ./runespec-proto $SPECS $f --count --static-only > $O/$p.out 2> $O/$p.err; rc=$?
  end=$(date +%s.%N)
  ms=$(echo "($end - $start) * 1000" | bc | cut -d. -f1)
  cnt=$(grep '^count:' $O/$p.err | sed 's/^count: //')
  detail=$(grep -v '^mode:\|^count:\|^spec-warning:' $O/$p.err | head -1)
  if [ $rc -ne 0 ] && grep -q "error:" $O/$p.err; then res=PASS; pass=$((pass+1)); else res=FAIL; fi
  total=$((total+1))
  printf "%-36s %-6s wall=%sms %s %s\n" $p $res $ms "$cnt" "$detail"
done
echo "pass: $pass / $total (specs: $SPECS)"
