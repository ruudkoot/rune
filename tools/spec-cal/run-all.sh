#!/bin/bash
# run-all.sh -- run the calibration programs through runespec-cal, compare
# each with its .expected, and print one line of numbers per program.
#
# Paths are taken from the tree root ($(dirname "$0")/../..). The outputs go
# under tests/out/spec-cal/ (PROG.out, PROG.err and run-all.log; tests/out is
# ignored by git). RUNESPEC_CAL=... runs another binary through the same
# harness, e.g. RUNESPEC_CAL="bin/runevm tools/spec-cal/runespec-cal.rbc".
R=$(cd "$(dirname "$0")/../.." && pwd)
C=$R/tools/spec-cal
T=$R/tests
O=$T/out/spec-cal
mkdir -p "$O"
ulimit -v 4000000
cd "$R"
BIN=${RUNESPEC_CAL:-tools/spec-cal/runespec-cal}
SPEC=tools/spec-cal/N-H1-proto.rs
LANG_PROGS="dec.val_simple dec.valrec_fn dec.fun_curried dec.datatype.poly_tree dec.exception_decl exp.case_match exp.handle_rules exp.let_scoping pat.ref_deref ty.infer.letpoly_id ty.infer.valuerestriction_mono ty.tyvar.explicit_scoped ty.overload.default_int ty.record.flex_program ty.exhaustive_warnings mod.functor.generative_exn mod.functor_basic mod.wheretype_basic mod.ascription.opaque_basic dec.toplevelexp_it"
ERR_PROGS="err.toplevel_tyvar err.toplevel_tyvar_fn err.tyvar_rescoped err.functor_generative_types"
{
printf "%-36s %-6s %s\n" program result detail
for p in $LANG_PROGS; do
  f=$T/lang/$p.sml
  start=$(date +%s.%N)
  nice -n 19 timeout 900 $BIN $SPEC $f --count > $O/$p.out 2> $O/$p.err; rc=$?
  end=$(date +%s.%N)
  ms=$(echo "($end - $start) * 1000" | bc | cut -d. -f1)
  lines=$(grep -vc '^\s*(\*\|^\s*$' $f)
  cnt=$(grep '^count:' $O/$p.err | sed 's/^count: //')
  if [ $rc -eq 0 ] && diff -q $O/$p.out $T/lang/$p.expected > /dev/null; then res=PASS; else res=FAIL; fi
  detail=$(grep -v '^mode:\|^count:' $O/$p.err | head -1)
  printf "%-36s %-6s wall=%sms lines=%s %s %s\n" $p $res $ms $lines "$cnt" "$detail"
done
for p in $ERR_PROGS; do
  f=$T/errors/$p.sml
  start=$(date +%s.%N)
  nice -n 19 timeout 900 $BIN $SPEC $f --count --static-only > $O/$p.out 2> $O/$p.err; rc=$?
  end=$(date +%s.%N)
  ms=$(echo "($end - $start) * 1000" | bc | cut -d. -f1)
  cnt=$(grep '^count:' $O/$p.err | sed 's/^count: //')
  detail=$(grep -v '^mode:\|^count:' $O/$p.err | head -1)
  if [ $rc -ne 0 ] && grep -q "^error:" $O/$p.err; then res=PASS; else res=FAIL; fi
  printf "%-36s %-6s wall=%sms %s %s\n" $p $res $ms "$cnt" "$detail"
done
} | tee "$O/run-all.log"
