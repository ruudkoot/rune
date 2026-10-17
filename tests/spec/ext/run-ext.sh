#!/bin/sh
# run-ext.sh -- the programs of an extension layer through the oracle
# (docs/plans/specification.md M6 and M11; spec/ext/README.md):
#
#   sh tests/spec/ext/run-ext.sh DIR LAYER.rs ... [-j N] [--out DIR]
#
# Every DIR/NAME.sml is run through tests/spec/oracle-runespec.sh with the
# sml97 files, the Rune layer and the LAYER files loaded (RUNESPEC_SPECS), and
# judged as tests/run-spec.sh judges a program of tests/lang: standard output
# equals NAME.expected byte for byte, the exit status equals NAME.exitcode
# (0 when absent), the kinds and positions of the warning lines equal those
# of NAME.cwarn through tests/spec/normalise.sh (none without one), and the
# first non-warning line of standard error equals NAME.stderr-head when that
# exists.  The words of NAME.args are the program's arguments (NAME.cargs,
# the compiler flags of the branch the programs come from, are not read).
# One line per program, PASS NAME or FAIL NAME: why, then
#   run-ext: passed N, failed M
# and exit 0 only when nothing failed.  RUNESPEC names the build (default
# bin/runespec-mlton, the one make check-spec uses); the outputs go under
# --out (default tests/out/spec/ext/LAYER).
#
#   sh tests/spec/ext/run-ext.sh tests/spec/ext/orpat spec/ext/orpat.rs
#   sh tests/spec/ext/run-ext.sh tests/spec/ext/lazy spec/ext/lazy.rs
set -u
TZ='NST3:30NDT,M3.2.0,M11.1.0'
export TZ
cd "$(dirname "$0")/../../.." || exit 1
dir=""
layers=""
jobs=""
outdir=""
while [ $# -gt 0 ]; do
  case "$1" in
    -j) jobs=$2; shift 2 ;;
    --out) outdir=$2; shift 2 ;;
    *.rs) layers="$layers $1"; shift ;;
    -*) echo "usage: $0 DIR LAYER.rs ... [-j N] [--out DIR]" >&2; exit 2 ;;
    *) dir=$1; shift ;;
  esac
done
[ -n "$dir" ] && [ -d "$dir" ] || { echo "usage: $0 DIR LAYER.rs ... [-j N] [--out DIR]" >&2; exit 2; }
[ -n "$layers" ] || { echo "run-ext: no layer file (spec/ext/LAYER.rs)" >&2; exit 2; }
root=$(pwd)
layer=$(basename "$dir")
[ -n "$outdir" ] || outdir=tests/out/spec/ext/$layer
mkdir -p "$outdir"
out=$outdir
RUNESPEC=${RUNESPEC:-bin/runespec-mlton}
RUNESPEC_SPECS="$root/spec/sml97/core.rs $root/spec/sml97/modules.rs $root/spec/sml97/programs.rs $root/spec/rune/rune.rs"
for l in $layers; do RUNESPEC_SPECS="$RUNESPEC_SPECS $root/$l"; done
SPEC_OUT=$out
export RUNESPEC RUNESPEC_SPECS SPEC_OUT
norm="sh tests/spec/normalise.sh"
warnre='^[^:]*:[0-9][0-9]*:[0-9][0-9]*: warning: '
errre='^[^:]*:[0-9][0-9]*:[0-9][0-9]*: error: '
headsed='s/^[A-Za-z0-9_.-]*: //'

run_one() {
  src=$1
  name=$(basename "$src" .sml)
  base=${src%.sml}
  args=""
  [ -f "$base.args" ] && args=$(cat "$base.args")
  stdin=/dev/null
  [ -f "$base.stdin" ] && stdin=$base.stdin
  expected_code=0
  [ -f "$base.exitcode" ] && expected_code=$(cat "$base.exitcode")
  # shellcheck disable=SC2086
  sh tests/spec/oracle-runespec.sh "$src" $args < "$stdin" > "$out/$name.stdout" 2> "$out/$name.stderr"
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
    echo "PASS $name"
  fi
}

pass=0
fail=0
for src in "$dir"/*.sml; do
  [ -f "$src" ] || continue
  result=$(run_one "$src")
  echo "$result"
  case "$result" in PASS*) pass=$((pass + 1)) ;; *) fail=$((fail + 1)) ;; esac
done
echo "run-ext: $layer: passed $pass, failed $fail"
[ "$fail" = 0 ]
