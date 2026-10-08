#!/bin/sh
# Verify that every build of runespec (MLton, SML/NJ in 64 and 32 bits,
# Poly/ML, MLKit and, when built, the one compiled by Rune and run on runevm)
# writes the same output for the same input: a derivation, a census or a
# program's run must not depend on who built the interpreter
# (docs/plans/specification.md, Constraints: deterministic, byte-identical
# across the hosts). scripts/check-cross.sh runs this.
#   scripts/check-spec-cross.sh
# What is compared: --check-spec on the sml97 files and on each extension
# over them; --oracle on the 24 calibration programs of M1 (20 of
# tests/lang, 4 of tests/errors: spec/specimens/calibration.md); --derive
# static on three of them. Every build's standard output, standard error
# and exit status must equal the MLton build's.
set -u
cd "$(dirname "$0")/.."
out=tests/out/spec-cross
mkdir -p "$out"
builds="mlton smlnj-legacy smlnj32 smlnj-dev polyml mlkit"
[ -x bin/runespec-boot ] && builds="$builds boot"
status=0
specs="spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs"
# the machine rules of the worktree: a 3 GB address space, nice 19
ulimit -v 3000000 2> /dev/null

# run NAME STATUS ARG...: every build on these arguments; what they print,
# what they complain about and how they exit must be the same, and the MLton
# build must exit with STATUS (0 for a run, 2 for a rejected program), so
# that the builds do not agree on a failure of the input.
run() {
  name=$1
  want=$2
  shift 2
  for c in $builds; do
    nice -n 19 "bin/runespec-$c" "$@" > "$out/$name.$c.out" 2> "$out/$name.$c.err"
    echo "exit status $?" >> "$out/$name.$c.err"
  done
  grep -q "^exit status $want\$" "$out/$name.mlton.err" ||
    { echo "FAIL spec-cross $name: runespec-mlton did not exit with $want: $(head -1 "$out/$name.mlton.err")"; status=1; }
  for c in $builds; do
    cmp -s "$out/$name.mlton.out" "$out/$name.$c.out" && cmp -s "$out/$name.mlton.err" "$out/$name.$c.err" ||
      { echo "FAIL spec-cross $name: the mlton and $c builds differ (diff $out/$name.mlton.err $out/$name.$c.err)"; status=1; }
  done
}

# the census of the specification, and of each extension over it
# shellcheck disable=SC2086
run check-sml97 0 $specs --check-spec
for e in spec/ext/*.rs; do
  # shellcheck disable=SC2086
  run "check-$(basename "$e" .rs)" 0 $specs "$e" --check-spec
done

# the calibration programs of M1 (tools/spec-cal's run-all.sh, now spec/specimens/calibration.md)
lang="dec.val_simple dec.valrec_fn dec.fun_curried dec.datatype.poly_tree dec.exception_decl exp.case_match exp.handle_rules exp.let_scoping pat.ref_deref ty.infer.letpoly_id ty.infer.valuerestriction_mono ty.tyvar.explicit_scoped ty.overload.default_int ty.record.flex_program ty.exhaustive_warnings mod.functor.generative_exn mod.functor_basic mod.wheretype_basic mod.ascription.opaque_basic dec.toplevelexp_it"
errors="err.toplevel_tyvar err.toplevel_tyvar_fn err.tyvar_rescoped err.functor_generative_types"
for p in $lang; do
  want=0
  # reading 4.11.records rejects this one (tests/spec/core-expected-failures.txt)
  [ "$p" = ty.record.flex_program ] && want=2
  # shellcheck disable=SC2086
  run "$p" $want $specs "tests/lang/$p.sml" --oracle
done
for p in $errors; do
  # shellcheck disable=SC2086
  run "$p" 2 $specs "tests/errors/$p.sml" --oracle
done

# three derivations: one node per rule application, the same tree from every build
for p in dec.valrec_fn exp.case_match ty.infer.letpoly_id; do
  # shellcheck disable=SC2086
  run "derive-$p" 0 $specs "tests/lang/$p.sml" --derive static
done

[ $status = 0 ] && echo "check-spec-cross: the builds of runespec agree ($builds)"
exit $status
