#!/bin/sh
# The self-parse of runespec M12 (docs/spec.md, "The language specified in
# itself"): every spec file in the tree is read by the parser generated from
# the self-specification spec/runespec/runespec.rs and the result compared
# with the hand-written loader's; the files must agree. make check-spec runs
# this.
#   scripts/check-spec-self.sh [RUNESPEC]      (default bin/runespec-mlton)
# The files are grouped as the loader loads them: spec/sml97/*.rs together,
# a layer (`spec NAME extends SML97`) over the three sml97 files, any other
# base file alone; a file whose header extends a layer this script does not
# know is an error, so that a new file is not left unchecked. Every file
# `find spec -name '*.rs'` finds must have been checked, except the specimens
# of M1 under spec/specimens (N-H1.rs is the H1 specimen of the calibration,
# kept as written; today's loader drops its rules), which are skipped and
# said so.
set -u
cd "$(dirname "$0")/.."
runespec=${1:-${RUNESPEC:-bin/runespec-mlton}}
self=spec/runespec/runespec.rs
sml97="spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs"
status=0
checked=""
ulimit -v 3000000 2> /dev/null

run() {
  # run FILES...: the self-parse of the files together; a difference or a parse failure fails the check
  if "$runespec" "$self" --self-parse "$@"; then :; else echo "check-spec-self: the self-parse differs on $*"; status=1; fi
  checked="$checked $*"
}

run $sml97
run "$self"
for f in $(find spec -name '*.rs' | sort); do
  case " $sml97 $self " in *" $f "*) continue ;; esac
  case "$f" in spec/specimens/*) echo "check-spec-self: $f skipped: a specimen of M1, not a specification the loader reads"; checked="$checked $f"; continue ;; esac
  header=$(sed -n 's/^spec \([^ ]*\)\( extends \([^ ]*\)\)\{0,1\}.*/\1 \3/p' "$f" | head -1)
  base=${header#* }
  case "$base" in
    SML97) run $sml97 "$f" ;;
    "") run "$f" ;;
    *) echo "check-spec-self: $f extends $base, which this script does not know how to load"; status=1 ;;
  esac
done
for f in $(find spec -name '*.rs' | sort); do
  case " $checked " in *" $f "*) ;; *) echo "check-spec-self: $f was not checked"; status=1 ;; esac
done
[ $status -eq 0 ] && echo "check-spec-self: every spec file agrees with the loader"
exit $status
