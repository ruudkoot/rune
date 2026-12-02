#!/bin/sh
# What a compiler makes of the tree's programs, for a change that must not
# move it (docs/plans/performance/big-adts.md, Testing: the byte-identical
# gates). Run it with the compiler of the parent commit and with the
# changed one, in this tree, and compare the two files with cmp: the
# bytecode, the exit status and the diagnostics of every compile, and the
# unit files of every compile in units, the same.
#
#   scripts/gate.sh COMPILER.rbc OUT [PART...]
#
# COMPILER.rbc runs on bin/runevm with --lib lib, RUNE_CACHE empty and no
# RUNE_LINT; copy the two compilers to directories of the same name's
# length first, since a count of a path's characters reaches what is
# hashed. The parts, all by default:
#   whole    tests/lang, tests/errors (with their .cargs), the Basis
#            Library suite's programs as tests/runner/basis.sml composes
#            them, and tests/functors, units, flexrec, overloading,
#            compiler, thunks and perf, each compiled whole
#   ir       tests/ir as make test-ir compiles it: the stack target,
#            --lint=3, its first line's dump flags; stdout too
#   units    the programs of tests/lang that declare a datatype, and
#            tests/units and tests/functors, in units (--units --no-cache
#            --emit-units), every unit file's md5
#   boot     the bootstrap's files (rune.plan), whole at lint 0 and 2, and
#            in units
# OUT gets, for each compile, `=== LABEL`, its standard error, `exit N`
# and the md5 of each file it made, with the provenance a unit's code
# carries (lib/compiler/backend/link.sml, a hash of the compiler's
# identity, Config.identity, and of the source) left out, since two
# compilers' identities differ.
set -u
if [ $# -lt 2 ]; then echo "usage: scripts/gate.sh COMPILER.rbc OUT [whole|ir|units|boot]..." >&2; exit 2; fi
rbc=$1 out=$2; shift 2
[ $# -eq 0 ] && set -- whole ir units boot
case $rbc in /*) ;; *) rbc=$(pwd)/$rbc ;; esac
tmp=$(mktemp -d "${TMPDIR:-/tmp}/gate.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
: > "$out.tmp"

# the md5 of a file, its units' provenance taken out
norm() { LC_ALL=C sed 's/\x01RuneSource:[0-9a-f]*:/\x01RuneSource::/g' "$1" | md5sum | cut -d' ' -f1; }
# compile LABEL TIMEOUT ARGS...: one compile, recorded
compile() {
  label=$1 limit=$2; shift 2
  rm -rf "$tmp/o.rbc" "$tmp/u"; mkdir -p "$tmp/u"
  env -u RUNE_LINT RUNE_CACHE= timeout "$limit" bin/runevm --heap-limit 6000000000 "$rbc" --lib lib "$@" \
    > "$tmp/out" 2> "$tmp/err" < /dev/null
  st=$?
  {
    echo "=== $label"
    cat "$tmp/err"
    echo "exit $st"
    [ -s "$tmp/o.rbc" ] && echo "md5 $(norm "$tmp/o.rbc")"
    (cd "$tmp/u" && find . -type f ! -name units | LC_ALL=C sort | while read -r f; do echo "$(norm "$f")  $f"; done)
    [ -f "$tmp/u/units" ] && echo "units: $(sed "s|^$tmp/u/||" "$tmp/u/units" | tr '\n' ' ')"
  } >> "$out.tmp"
}
# the words of a program's .cargs, if it has one
cargs() { c=${1%.sml}.cargs; [ -f "$c" ] && cat "$c"; }

for part in "$@"; do
  case $part in
    whole)
      for p in tests/lang/*.sml tests/errors/*.sml; do
        compile "$p" 300 $(cargs "$p") -o "$tmp/o.rbc" "$p"
      done
      for p in tests/basis/*.sml; do
        case $(basename "$p") in harness.sml|finish.sml) continue ;; esac
        uses=$(sed -n 's/^(\* uses: \(.*\) \*)$/\1/p' "$p" | tr ' ' '\n' | sed '/^$/d; s|^|tests/basis/|' | tr '\n' ' ')
        compile "$p" 300 -o "$tmp/o.rbc" tests/basis/harness.sml $uses "$p" tests/basis/finish.sml
      done
      for d in functors units flexrec overloading compiler thunks perf; do
        for p in tests/$d/*.sml; do
          [ -f "$p" ] && compile "$p" 300 $(cargs "$p") -o "$tmp/o.rbc" "$p"
        done
      done ;;
    ir)
      for p in tests/ir/*.mid tests/ir/*.sml; do
        dump=$(head -1 "$p" | sed -n 's/^(\* dump: \(.*\) \*)$/\1/p')
        case $p in *.mid) input="--read-mid $p" ;; *) input="--no-prelude $p" ;; esac
        compile "$p" 300 --target=stack --lint=3 $dump -o "$tmp/o.rbc" $input
        { echo "--- stdout"; cat "$tmp/out"; } >> "$out.tmp"
      done ;;
    units)
      for p in $(grep -l datatype tests/lang/*.sml) tests/units/*.sml tests/functors/*.sml; do
        compile "units $p" 300 $(cargs "$p") --units --no-cache --emit-units "$tmp/u" -o "$tmp/o.rbc" "$p"
      done ;;
    boot)
      src=$(sh scripts/plan-files.sh rune.plan) || exit 1
      compile "boot lint 0" 1800 --target=registers --lint=0 -o "$tmp/o.rbc" $src
      compile "boot lint 2" 1800 --target=registers --lint=2 -o "$tmp/o.rbc" $src
      compile "boot units" 1800 --target=registers --units --no-cache --emit-units "$tmp/u" -o "$tmp/o.rbc" $src ;;
    *) echo "gate.sh: no part $part" >&2; exit 2 ;;
  esac
done
mv "$out.tmp" "$out"
echo "gate.sh: $(grep -c '^=== ' "$out") compiles, $(grep -c '^exit 0$' "$out") exit 0, into $out"
