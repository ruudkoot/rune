#!/bin/sh
# parse-compare.sh -- the differential of the reference parser against Rune's
# (docs/plans/specification.md M6; docs/testing.md, "The specification
# oracle"): every program of tests/lang and tests/errors, and the programs of
# each extension layer under tests/spec/ext/LAYER with spec/ext/LAYER.rs
# loaded, is parsed both ways by
#
#   runespec SPECS PROG.sml --parse-compare
#
# which prints one line, `PROG: identical`, `PROG: both reject: ...`,
# `PROG: positions: ...` (the phrase terms agree once positions are ignored),
# `PROG: differ: ...` or `PROG: rune rejects, spec parses: ...` (and the
# converse).  A program that is not identical (or rejected by both) must be
# listed in tests/spec/parse-differences.txt with its cause, as
# tests/spec/core-expected-failures.txt lists the harness's; a listed program
# that has become identical is reported too, so that the list cannot rot.
#
#   sh tests/spec/parse-compare.sh [-j N] [--out DIR] [--exhibits FILE] [FILTER]
#
# RUNESPEC names the build (default bin/runespec-mlton); the lines go to
# $out/parse-compare.txt (default tests/out/spec/parse-compare).  The second
# line runespec prints per program, `PROG: exhibits A1 A3 ...` (the cases of
# Appendix B its tree exhibits, spec/notes/M6-parser.md), is collected into
# $out/exhibits.txt as `NAME CASE ...` lines; with --exhibits FILE (and no
# FILTER) the file must equal it, since docs/generated/spec/appendix-b.md is
# generated from it (`make spec`): copy $out/exhibits.txt over the file when
# the parsers' trees changed.  Exit 0 only when every difference is
# explained, no explanation is stale and the exhibits file is current.
set -u
cd "$(dirname "$0")/../.." || exit 1
bin=${RUNESPEC:-bin/runespec-mlton}
# the spec files of a program ride in its entry as PROG|FILE,FILE,...
sml97="spec/sml97/core.rs,spec/sml97/modules.rs,spec/sml97/programs.rs,spec/rune/rune.rs"
list=tests/spec/parse-differences.txt
out=tests/out/spec/parse-compare
jobs=""
filter=""
one=""
exhibits=""
while [ $# -gt 0 ]; do
  case "$1" in
    -j) jobs=$2; shift 2 ;;
    --out) out=$2; shift 2 ;;
    --one) one=$2; shift 2 ;;
    --exhibits) exhibits=$2; shift 2 ;;
    -*) echo "usage: $0 [-j N] [--out DIR] [--exhibits FILE] [FILTER]" >&2; exit 2 ;;
    *) filter=$1; shift ;;
  esac
done

# a worker: --one 'PROG|SPECS' writes the verdict to $out/NAME.cmp under the machine rules of the tree (a 3 GB address
# space, nice 19, a 5-minute timeout)
if [ -n "$one" ]; then
  prog=${one%%|*}
  specs=$(printf '%s' "${one#*|}" | tr ',' ' ')
  name=$(basename "${prog%.sml}")
  ulimit -v 3000000 2> /dev/null
  # shellcheck disable=SC2086
  nice -n 19 timeout 300 "$bin" $specs "$prog" --parse-compare > "$out/$name.cmp" 2>&1
  [ -s "$out/$name.cmp" ] || echo "$prog: oracle failure: no output" > "$out/$name.cmp"
  exit 0
fi

[ -n "$jobs" ] || jobs=$(sh scripts/ncpus.sh)
mkdir -p "$out"
rm -f "$out"/*.cmp

progs=""
for src in tests/lang/*.sml tests/errors/*.sml; do
  [ -f "$src" ] || continue
  case "$(basename "$src" .sml)" in *"$filter"*) progs="$progs $src|$sml97" ;; esac
done
for d in tests/spec/ext/*/; do
  layer=$(basename "$d")
  [ -f "spec/ext/$layer.rs" ] || continue
  for src in "$d"*.sml; do
    [ -f "$src" ] || continue
    case "$(basename "$src" .sml)" in *"$filter"*) progs="$progs $src|$sml97,spec/ext/$layer.rs" ;; esac
  done
done

if [ -z "$progs" ]; then echo "parse-compare: no programs"; exit 2; fi
# shellcheck disable=SC2086
printf '%s\n' $progs | xargs -P "$jobs" -I '{}' sh tests/spec/parse-compare.sh --out "$out" --one '{}'

cat "$out"/*.cmp > "$out/parse-compare.txt"

# the exhibited cases of Appendix B, one line per program: NAME CASE ...
{
  echo "# The cases of Appendix B (spec/notes/M6-parser.md; src/spec/specparse.sml, cases) that the reference parser's"
  echo "# tree of each program of tests/lang, tests/errors and tests/spec/ext exhibits: NAME CASE ..., written by"
  echo "# tests/spec/parse-compare.sh (runespec --parse-compare prints them); docs/generated/spec/appendix-b.md is"
  echo "# generated from this file by \`make spec\`, and \`make check-spec\` refuses a stale one."
  grep -h ': exhibits' "$out"/*.cmp | sed 's/^.*\/\([^/]*\)\.sml: exhibits */\1 /' | sort
} > "$out/exhibits.txt"
exhibits_ok=1
if [ -n "$exhibits" ] && [ -z "$filter" ]; then
  if cmp -s "$out/exhibits.txt" "$exhibits"; then
    echo "parse-compare: $exhibits is what the parsers exhibit"
  else
    echo "parse-compare: $exhibits is not what the parsers exhibit: cp $out/exhibits.txt $exhibits and run make spec"
    exhibits_ok=0
  fi
fi

# the verdicts against the list
explained=0
unexplained=0
identical=0
stale=0
failed=""
listed=$(sed -e 's/#.*//' -e 's/[[:space:]].*//' "$list" | grep -v '^$' | tr '\n' ' ')
is_listed() { case " $listed " in *" $1 "*) return 0 ;; *) return 1 ;; esac; }
for src in $progs; do
  src=${src%%|*}
  name=$(basename "$src" .sml)
  line=$(head -1 "$out/$name.cmp")
  case "$line" in
    *": identical"|*": both reject:"*)
      if is_listed "$name"; then echo "STALE $name: $line (listed in $list)"; stale=$((stale + 1))
      else identical=$((identical + 1)); fi ;;
    *)
      if is_listed "$name"; then echo "EXPLAINED $line"; explained=$((explained + 1))
      else echo "UNEXPLAINED $line"; unexplained=$((unexplained + 1)); failed="$failed $name"; fi ;;
  esac
done
echo "parse-compare: identical $identical, explained $explained, unexplained $unexplained, stale $stale"
[ -n "$failed" ] && echo "unexplained:$failed"
[ "$unexplained" = 0 ] && [ "$stale" = 0 ] && [ "$exhibits_ok" = 1 ]
