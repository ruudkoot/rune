#!/bin/sh
# The defects corpus (docs/plans/specification.md, Testing runespec, judge 5;
# tests/spec/defects/README.md): one program per item of Rossberg's "Defects in
# the Revised Definition of Standard ML" (2013) that a program can exhibit,
# run through Rune, HaMLet and runespec, the latter with the sml97 layer
# alone and with the Rune layer over it.
#
#   sh tests/spec/defects/run.sh [--runespec BIN] [--sml97 "FILES"]
#      [--rune-layer "FILES"] [--rune BIN] [--vm BIN] [--hamlet CMD]
#      [--out DIR] [--only SUBSTRING] [-j N]
#
# or the same through the environment: RUNESPEC (default bin/runespec-mlton),
# RUNESPEC_SML97 (spec/sml97/core.rs modules.rs programs.rs), RUNESPEC_RUNE
# (spec/rune/rune.rs, loaded after the sml97 files), RUNE (bin/rune-stack),
# RUNEVM (bin/runevm-stack), HAMLET_ORACLE (sh tests/spec/oracle-hamlet.sh,
# which runs HaMLet in batch mode) and SPEC_OUT (tests/out/spec/defects,
# where every oracle's stdout, stderr and exit status are kept as
# NAME.ORACLE.stdout, .stderr and .exit).
#
# One line per program on standard output,
#
#   name | book | fix | Rune | HaMLet | runespec sml97 | runespec +rune
#
# where book and fix are the verdicts the program's header records (the
# book's literal reading and the reading under Rossberg's proposed fix) and
# the other four are what the oracles did, each verdict one of
#
#   accept           elaborated, ran, printed nothing
#   prints:TEXT      the first line of standard output
#   reject(KIND)     exit 2 (or a failed compilation) with a first error line,
#                    its kind through tests/spec/normalise.sh and kinds.txt
#   raise(NAME)      an uncaught exception NAME
#
# with the suffixes +prints:TEXT (a rejection or exception after output:
# the sml97 layer reads a program as interactive, so a failing topdec does
# not stop the ones after it) and +warn(KIND,...) (the kinds of the
# warnings, sorted, each once). The same table, with the item of each
# program and the date and the commit of the tree, is written to
# tests/spec/defects/results.md. The exit status is 0 when the verdict of
# the runespec +rune run of every program equals the one recorded in
# tests/spec/defects/expected.txt (NAME<TAB>VERDICT); each difference is a
# MISMATCH line. POSIX sh, awk, sed, grep; every run under a 2 GB
# address-space limit, nice 19 and a 120 s timeout; the programs are run
# N at a time with -j N (default 1: one at a time), the table is printed
# in file order afterwards, so the output is the same at any N. `make
# check-spec` runs it at its JOBS (about 25 s at four jobs with HaMLet,
# 80 s at one).
set -u
root=$(cd "$(dirname "$0")/../../.." && pwd)
dir=$root/tests/spec/defects
runespec=${RUNESPEC:-$root/bin/runespec-mlton}
sml97=${RUNESPEC_SML97:-"$root/spec/sml97/core.rs $root/spec/sml97/modules.rs $root/spec/sml97/programs.rs"}
rune_layer=${RUNESPEC_RUNE:-"$root/spec/rune/rune.rs"}
rune=${RUNE:-$root/bin/rune-stack}
vm=${RUNEVM:-$root/bin/runevm-stack}
hamlet=${HAMLET_ORACLE:-"sh $root/tests/spec/oracle-hamlet.sh"}
out=${SPEC_OUT:-$root/tests/out/spec/defects}
only=
jobs=1
while [ $# -gt 0 ]; do
  case $1 in
    --runespec) runespec=$2; shift 2 ;;
    --sml97) sml97=$2; shift 2 ;;
    --rune-layer) rune_layer=$2; shift 2 ;;
    --rune) rune=$2; shift 2 ;;
    --vm) vm=$2; shift 2 ;;
    --hamlet) hamlet=$2; shift 2 ;;
    --out) out=$2; shift 2 ;;
    --write) write=1; shift ;;
    --only) only=$2; shift 2 ;;
    -j) jobs=$2; shift 2 ;;
    *) echo "usage: $0 [--runespec BIN] [--sml97 FILES] [--rune-layer FILES] [--rune BIN] [--vm BIN] [--hamlet CMD] [--out DIR] [--only SUBSTRING] [-j N]" >&2; exit 2 ;;
  esac
done
case $jobs in ''|*[!0-9]*|0) jobs=1 ;; esac
normalise="sh $root/tests/spec/normalise.sh"
mkdir -p "$out/raw"
# shellcheck disable=SC3045
ulimit -v 2000000 2> /dev/null
limit="nice -n 19 timeout 120"
# HaMLet is optional: without its binary the column reads n/a
hamlet_bin=${HAMLET:-$HOME/.local/rune-hosts/hamlet-2.0.1/bin/hamlet}
have_hamlet=1
[ -x "$hamlet_bin" ] || have_hamlet=0

# run_runespec NAME PROG TAG FILES: runespec over FILES, as the oracle
run_runespec() {
  # shellcheck disable=SC2086
  $limit "$runespec" $4 "$2" --oracle > "$out/$1.$3.stdout" 2> "$out/$1.$3.stderr" < /dev/null
  echo $? > "$out/$1.$3.exit"
}

# run_rune NAME PROG: compile with Rune, run on the VM; a failed compilation
# is a rejection (exit 2, the compiler's standard error)
run_rune() {
  if $limit "$rune" "$2" -o "$out/$1.rbc" 2> "$out/$1.rune.cerr" > /dev/null; then
    $limit "$vm" --checked "$out/$1.rbc" > "$out/$1.rune.stdout" 2> "$out/$1.rune.vmerr" < /dev/null
    echo $? > "$out/$1.rune.exit"
    cat "$out/$1.rune.cerr" "$out/$1.rune.vmerr" > "$out/$1.rune.stderr"
  else
    cp "$out/$1.rune.cerr" "$out/$1.rune.stderr"
    : > "$out/$1.rune.stdout"
    echo 2 > "$out/$1.rune.exit"
  fi
}

# run_hamlet NAME PROG: the HaMLet oracle wrapper (batch mode); HaMLet's own
# output, which the wrapper rewrites, is kept under $out/raw
run_hamlet() {
  # shellcheck disable=SC2086
  SPEC_OUT=$out/raw $limit $hamlet "$2" > "$out/$1.hamlet.stdout" 2> "$out/$1.hamlet.stderr" < /dev/null
  echo $? > "$out/$1.hamlet.exit"
}

# verdict NAME TAG: the verdict of the run kept under $out/NAME.TAG.*
verdict() {
  so=$out/$1.$2.stdout
  se=$out/$1.$2.stderr
  ex=$(cat "$out/$1.$2.exit")
  v=
  first=$(grep -v ': warning: ' "$se" | head -1)
  case $first in
    *': error: '*)
      kind=$(printf '%s\n' "$first" | $normalise --kind)
      v="reject($kind)" ;;
    *'uncaught exception '*)
      name=${first##*uncaught exception }
      name=${name%% *}
      v="raise($name)" ;;
    '')
      [ "$ex" = 0 ] || v="exit($ex)" ;;
    *)
      v="exit($ex)" ;;
  esac
  line=$(head -1 "$so")
  if [ -z "$v" ]; then
    if [ -n "$line" ]; then v="prints:$line"; else v=accept; fi
  elif [ -n "$line" ]; then
    v="$v+prints:$line"
  fi
  warns=$(grep ': warning: ' "$se" | $normalise --kind | sort -u | awk 'BEGIN { s = "" } { s = s (s == "" ? "" : ",") $0 } END { print s }')
  [ -z "$warns" ] || v="$v+warn($warns)"
  printf '%s\n' "$v"
}

# header NAME FIELD: the verdict token of the program's header line
# `   FIELD: TOKEN -- explanation` (Book or Fix)
header() {
  sed -n "s/^   $2: *\(.*\) --.*/\1/p" "$dir/$1.sml" | head -1
}

start=$(date +%s)
# The table goes to the output directory; `--write` puts it in the tree
# (tests/spec/defects/results.md, committed; `make spec` writes it), so a
# check run leaves the tree clean.
results=$out/results.md
[ "${write:-0}" = 1 ] && results=$dir/results.md
{
  echo "# The defects corpus: results"
  echo
  echo "Written by \`sh tests/spec/defects/run.sh\` on $(date +%Y-%m-%d) at commit $(cd "$root" && git log -1 --format=%h 2> /dev/null || echo unknown);"
  echo "runespec \`${runespec#"$root"/}\` over \`$(for f in $sml97; do printf '%s ' "${f#"$root"/}"; done)\` (sml97) and the same with \`$(for f in $rune_layer; do printf '%s ' "${f#"$root"/}"; done)\` (+rune);"
  echo "Rune \`${rune#"$root"/}\` and \`${vm#"$root"/}\`; HaMLet \`$hamlet_bin\` through \`${hamlet#sh "$root"/}\`."
  echo "The verdicts are as \`run.sh\` defines them; README.md reads the table."
  echo
  echo "| Program | Item | Book | Fix | Rune | HaMLet | runespec sml97 | runespec +rune |"
  echo "|---|---|---|---|---|---|---|---|"
} > "$results"
# the four runs of one program, as a job
run_all() {
  run_rune "$1" "$2"
  if [ $have_hamlet = 1 ]; then run_hamlet "$1" "$2"; fi
  run_runespec "$1" "$2" sml97 "$sml97"
  run_runespec "$1" "$2" layer "$sml97 $rune_layer"
}
# the runs, $jobs at a time (a batch of $jobs, then wait: the oracles' files are per program, so the order is free)
running=0
for prog in "$dir"/*.sml; do
  name=$(basename "${prog%.sml}")
  case $name in *"$only"*) ;; *) continue ;; esac
  if [ "$jobs" -gt 1 ]; then
    run_all "$name" "$prog" &
    running=$((running + 1))
    if [ $running -ge "$jobs" ]; then wait; running=0; fi
  else
    run_all "$name" "$prog"
  fi
done
wait
# the verdicts, in file order
n=0
agree=0
differ=0
for prog in "$dir"/*.sml; do
  name=$(basename "${prog%.sml}")
  case $name in *"$only"*) ;; *) continue ;; esac
  n=$((n + 1))
  book=$(header "$name" Book)
  fix=$(header "$name" Fix)
  item=$(sed -n 's/^(\* Item: \(.*\) \[\([a-z]*\)\].*/\1 (\2)/p' "$prog" | head -1)
  v_rune=$(verdict "$name" rune)
  if [ $have_hamlet = 1 ]; then v_hamlet=$(verdict "$name" hamlet); else v_hamlet=n/a; fi
  v_sml97=$(verdict "$name" sml97)
  v_layer=$(verdict "$name" layer)
  printf '%s | %s | %s | %s | %s | %s | %s\n' "$name" "$book" "$fix" "$v_rune" "$v_hamlet" "$v_sml97" "$v_layer"
  printf '| %s | %s | %s | %s | %s | %s | %s | %s |\n' "$name" "$item" "$book" "$fix" "$v_rune" "$v_hamlet" "$v_sml97" "$v_layer" >> "$results"
  expected=$(awk -F'\t' -v n="$name" '$1 == n { print $2; exit }' "$dir/expected.txt")
  if [ "$v_layer" = "$expected" ]; then
    agree=$((agree + 1))
  else
    differ=$((differ + 1))
    echo "MISMATCH $name: runespec +rune gave $v_layer, expected ${expected:-nothing recorded}"
  fi
done
end=$(date +%s)
echo >> "$results"
echo "defects: $n programs, $agree as expected, $differ not, $((end - start)) s" | tee -a "$results"
[ $differ = 0 ]
