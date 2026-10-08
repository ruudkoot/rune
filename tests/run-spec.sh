#!/bin/sh
# The specification oracle harness (docs/testing.md, "The specification
# oracle"; docs/plans/specification.md, D10):
#   tests/run-spec.sh [--oracle CMD] [--rune BIN] [--vm BIN] [--skip FILE]
#                     [--out DIR] [--only FILE] [--expect FILE] [-j N] [FILTER]
#
# Runs every program of tests/lang and tests/errors that tests/spec-skip.txt
# (or --skip FILE) leaves in through the oracle, `CMD PROG.sml [ARGS...]`
# (default: the stub tests/spec/oracle-rune.sh, which is Rune; CMD is split
# on blanks), and compares what came back with the program's siblings as
# tests/run-tests.sh does, except that diagnostics are compared through
# tests/spec/normalise.sh, which maps a line to KIND@LINE:COL by
# tests/spec/kinds.txt. tests/spec/README.md states the contract.
# `--only FILE` restricts the run to the programs whose names (one per line,
# `#` comments allowed) FILE lists, since a FILTER is a substring and the
# rows of tests/lang overlap as substrings (`ty.` is in `err.wheretype_arity`).
# `--expect FILE` names the programs that must FAIL (one per line, the name
# first, then the reason: tests/spec/core-expected-failures.txt): a listed
# program that fails is reported `XFAIL NAME: why` and is not a failure of
# the run; a listed program that passes is reported `FAIL NAME: passed, but
# listed in FILE` and is one, so that the list cannot rot.
#
# tests/lang/<id>_<name>.sml: the oracle gets the words of .args and the
#   .stdin file (else /dev/null); it passes when its standard output equals
#   .expected byte for byte, its exit status equals .exitcode (default 0),
#   the kinds and positions of its warning lines equal those of .cwarn (none
#   when there is no .cwarn), and, when .stderr-head exists, the first line
#   of its standard error that is not a warning equals it. The .stderr and
#   .restore programs are on the skip list.
# tests/errors/<id>_<name>.sml: the oracle must exit 2, and the kind of the
#   first line of its standard error must be the kind of the .expected text;
#   positions are not compared, since the text has none.
#
# A diagnostic of kind `other` is a hole in the table and is reported as
# HOLE; the holes on the tests' side (.cwarn, .expected) are counted over
# every program, skipped or not, since the table is to cover them all.
# Results are `PASS NAME` or `FAIL NAME: why` per program, in file order, then
# `run-spec: passed N, failed M, skipped K, holes H` (with `expected failures
# X` after `failed` under --expect); the exit status is 0 only with no
# failure and no hole. Tests run N at a time (default: all
# available CPUs), each in a worker `run-spec.sh ... --one SRC` that writes
# its outcome to $out/<name>.result.
set -u
# The same time zone on every machine (tests/run-tests.sh).
TZ='NST3:30NDT,M3.2.0,M11.1.0'
export TZ

oracle="sh tests/spec/oracle-rune.sh"
rune=bin/rune-stack
vm=bin/runevm-stack
skip=tests/spec-skip.txt
outdir=tests/out/spec
jobs=""
one=""
only=""
expect=""
filter=""
while [ $# -gt 0 ]; do
  case "$1" in
    --oracle) oracle=$2; shift 2 ;;
    --rune) rune=$2; shift 2 ;;
    --vm) vm=$2; shift 2 ;;
    --skip) skip=$2; shift 2 ;;
    --out) outdir=$2; shift 2 ;;
    -j) jobs=$2; shift 2 ;;
    --one) one=$2; shift 2 ;;
    --only) only=$2; shift 2 ;;
    --expect) expect=$2; shift 2 ;;
    -*) echo "usage: $0 [--oracle CMD] [--rune BIN] [--vm BIN] [--skip FILE] [--out DIR] [--only FILE] [--expect FILE] [-j N] [FILTER]" >&2; exit 2 ;;
    *) filter=$1; shift ;;
  esac
done

cd "$(dirname "$0")/.." || exit 1
out=$outdir
mkdir -p "$out"
norm="sh tests/spec/normalise.sh"
# The stub oracle reads these; another oracle may ignore them.
RUNE=$rune
RUNEVM=$vm
SPEC_OUT=$out
export RUNE RUNEVM SPEC_OUT

# A warning line of the oracle, and an error line.
warnre='^[^:]*:[0-9][0-9]*:[0-9][0-9]*: warning: '
errre='^[^:]*:[0-9][0-9]*:[0-9][0-9]*: error: '
# The program's first line of standard error, as .stderr-head holds it, less
# the name of whichever runtime printed it (`runevm: uncaught exception
# Match` and `uncaught exception Match` are the same line).
headsed='s/^[A-Za-z0-9_.-]*: //'

# run_lang NAME / run_error NAME: run one program through the oracle and
# print its outcome, PASS or "FAIL NAME: why", on the first line, and a
# "HOLE NAME: ..." line for each diagnostic of the oracle's that the table
# has no kind for.
run_lang() {
  name=$1
  base=tests/lang/$name
  args=""
  [ -f "$base.args" ] && args=$(cat "$base.args")
  stdin=/dev/null
  [ -f "$base.stdin" ] && stdin=$base.stdin
  expected_code=0
  [ -f "$base.exitcode" ] && expected_code=$(cat "$base.exitcode")
  # shellcheck disable=SC2086
  $oracle "$base.sml" $args < "$stdin" > "$out/$name.stdout" 2> "$out/$name.stderr"
  code=$?
  grep "$warnre" "$out/$name.stderr" > "$out/$name.warn"
  grep -v "$warnre" "$out/$name.stderr" > "$out/$name.rterr"
  if [ "$code" = 2 ] && head -1 "$out/$name.rterr" | grep -q "$errre"; then
    echo "FAIL $name: rejected: $(head -1 "$out/$name.rterr")"
    return
  fi
  $norm "$out/$name.warn" | sort > "$out/$name.warn.norm"
  if [ -f "$base.cwarn" ]; then $norm "$base.cwarn" | sort > "$out/$name.cwarn.norm"
  else : > "$out/$name.cwarn.norm"
  fi
  if ! cmp -s "$out/$name.warn.norm" "$out/$name.cwarn.norm"; then
    echo "FAIL $name: warnings differ: got $(tr '\n' ' ' < "$out/$name.warn.norm")(diff $base.cwarn $out/$name.warn)"
  elif [ "$code" != "$expected_code" ]; then
    echo "FAIL $name: exit code $code, expected $expected_code: $(head -1 "$out/$name.rterr")"
  elif [ ! -f "$base.expected" ]; then
    echo "FAIL $name: missing $base.expected"
  elif ! cmp -s "$out/$name.stdout" "$base.expected"; then
    echo "FAIL $name: stdout differs (diff $base.expected $out/$name.stdout)"
  elif [ -f "$base.stderr-head" ] &&
       [ "$(head -1 "$out/$name.rterr" | sed "$headsed")" != "$(head -1 "$base.stderr-head" | sed "$headsed")" ]; then
    echo "FAIL $name: runtime error differs: got '$(head -1 "$out/$name.rterr")', expected '$(head -1 "$base.stderr-head")'"
  else
    echo PASS
  fi
  if grep -q '^other@' "$out/$name.warn.norm"; then
    while read -r line; do
      case "$(printf '%s\n' "$line" | $norm)" in
        other@*) echo "HOLE $name: no kind for the oracle's warning: $line" ;;
      esac
    done < "$out/$name.warn"
  fi
}

run_error() {
  name=$1
  base=tests/errors/$name
  $oracle "$base.sml" < /dev/null > "$out/$name.stdout" 2> "$out/$name.stderr"
  code=$?
  first=$(head -1 "$out/$name.stderr")
  got=$(printf '%s\n' "$first" | $norm --kind)
  want=""
  [ -f "$base.expected" ] && want=$($norm --kind "$base.expected" | head -1)
  if [ "$code" != 2 ]; then
    echo "FAIL $name: exit code $code, expected 2 (a rejection): $first"
  elif [ ! -f "$base.expected" ]; then
    echo "FAIL $name: missing $base.expected"
  elif [ "$got" != "$want" ]; then
    echo "FAIL $name: error kind $got ($first), expected $want ($(head -1 "$base.expected"))"
  else
    echo PASS
  fi
  # An empty line is the oracle's silence, not a gap in the table.
  if [ "$got" = other ] && [ -n "$first" ]; then echo "HOLE $name: no kind for the oracle's error: $first"; fi
}

if [ -n "$one" ]; then
  name=$(basename "$one" .sml)
  case "$one" in
    tests/lang/*) run_lang "$name" ;;
    *) run_error "$name" ;;
  esac > "$out/$name.result"
  exit 0
fi

[ -n "$jobs" ] || jobs=$(sh scripts/ncpus.sh)
# The skip list: a program's name first on its line, then its category and
# reason; a line beginning with # is a comment (tests/spec-skip.txt).
skipped=""
nskip=0
if [ -n "$skip" ] && [ -f "$skip" ]; then
  skipped=$(sed -e 's/#.*//' -e 's/[[:space:]].*//' "$skip" | grep -v '^$' | tr '\n' ' ')
fi
is_skipped() { case " $skipped " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

# The programs of --only FILE, as " name1 name2 ... ".
onlynames=""
if [ -n "$only" ]; then
  [ -f "$only" ] || { echo "run-spec: no such file: $only" >&2; exit 2; }
  onlynames=" $(sed -e 's/#.*//' -e 's/[[:space:]].*//' "$only" | grep -v '^$' | tr '\n' ' ') "
fi
is_only() { [ -z "$only" ] || case "$onlynames" in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

# The programs of --expect FILE, which must fail.
expectnames=""
if [ -n "$expect" ]; then
  [ -f "$expect" ] || { echo "run-spec: no such file: $expect" >&2; exit 2; }
  expectnames=" $(sed -e 's/#.*//' -e 's/[[:space:]].*//' "$expect" | grep -v '^$' | tr '\n' ' ') "
fi
is_expected() { [ -n "$expect" ] && case "$expectnames" in *" $1 "*) return 0 ;; *) return 1 ;; esac; }

tests=""
all=""
for src in tests/lang/*.sml tests/errors/*.sml; do
  [ -f "$src" ] || continue
  name=$(basename "$src" .sml)
  case "$name" in *"$filter"*) ;; *) continue ;; esac
  is_only "$name" || continue
  all="$all $src"
  if is_skipped "$name"; then nskip=$((nskip + 1)); continue; fi
  tests="$tests $src"
done

# The tests' side of the table: every .cwarn line and every .expected text
# of the programs selected, skipped or not, must have a kind.
holes=0
for src in $all; do
  name=$(basename "$src" .sml)
  base=${src%.sml}
  if [ -f "$base.cwarn" ]; then
    while read -r line; do
      case "$(printf '%s\n' "$line" | $norm)" in
        other@*) echo "HOLE $name: no kind for the .cwarn line: $line"; holes=$((holes + 1)) ;;
      esac
    done < "$base.cwarn"
  fi
  case "$src" in
    tests/errors/*)
      if [ -f "$base.expected" ] && [ "$($norm --kind "$base.expected" | head -1)" = other ]; then
        echo "HOLE $name: no kind for the .expected text: $(head -1 "$base.expected")"
        holes=$((holes + 1))
      fi ;;
  esac
done

rm -f "${out:?}"/*.result
if [ -n "$tests" ]; then
  # shellcheck disable=SC2086
  printf '%s\n' $tests |
    xargs -n 1 -P "$jobs" sh tests/run-spec.sh --oracle "$oracle" --rune "$rune" --vm "$vm" --out "$out" --one
fi

pass=0
fail=0
xfail=0
failed=""
for src in $tests; do
  name=$(basename "$src" .sml)
  result=$(head -1 "$out/$name.result" 2> /dev/null)
  case "$result" in
    PASS)
      if is_expected "$name"; then
        echo "FAIL $name: passed, but listed in $expect"
        fail=$((fail + 1))
        failed="$failed $name"
      else
        echo "PASS $name"; pass=$((pass + 1))
      fi ;;
    *)
      [ -n "$result" ] || result="FAIL $name: no result"
      if is_expected "$name"; then
        echo "X$result"
        xfail=$((xfail + 1))
      else
        echo "$result"
        fail=$((fail + 1))
        failed="$failed $name"
      fi
      ;;
  esac
  if [ -f "$out/$name.result" ]; then
    n=$(sed -n '2,$p' "$out/$name.result" | grep -c '^HOLE ')
    [ "$n" -gt 0 ] && sed -n '2,$p' "$out/$name.result" | grep '^HOLE '
    holes=$((holes + n))
  fi
done

if [ -n "$expect" ]; then
  echo "run-spec: passed $pass, failed $fail, expected failures $xfail, skipped $nskip, holes $holes"
else
  echo "run-spec: passed $pass, failed $fail, skipped $nskip, holes $holes"
fi
[ -n "$failed" ] && echo "failed:$failed"
[ "$fail" = 0 ] && [ "$holes" = 0 ]
