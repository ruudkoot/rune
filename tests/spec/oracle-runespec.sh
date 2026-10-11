#!/bin/sh
# runespec, the reference interpreter of the specification, as the oracle of
# tests/run-spec.sh (tests/spec/README.md states the contract;
# docs/plans/specification.md D10, M4):
#   sh tests/spec/oracle-runespec.sh PROG.sml [ARGS...]
#
# Runs `runespec SPECS --image IMG PROG.sml --oracle ARGS` over the three files
# of spec/sml97 (core.rs, modules.rs, programs.rs) and the Rune layer
# spec/rune/rune.rs over them, so that the oracle reads the program as Rune
# does (reading 8.batch, 126.rebind, E.classes: docs/spec.md, Layers;
# $RUNESPEC_SPECS overrides the list), from the image of the Basis Library
# (tests/out/spec/basis.img, written by `make spec-basis`: lib/basis run through
# the rules once; $RUNESPEC_IMAGE names another; without an image the library
# is run from lib/basis for every program, minutes each), with bin/runespec, the
# interpreter compiled by the self-hosted compiler and run on runevm, unless
# $RUNESPEC names another build (`RUNESPEC=bin/runespec-mlton` is about ten
# times faster, and what `make check-spec` passes, since one Core program
# takes seven minutes on runevm), under the machine rules of the worktree: a 3 GB address-space limit,
# nice 19 and a 5-minute timeout. runespec itself prints the program's
# output, the warnings of Section 4.11 as `FILE:LINE:COL: warning: MESSAGE`,
# a rejection as a first `FILE:LINE:COL: error: MESSAGE` line with status 2,
# and an uncaught exception as `runespec: uncaught exception NAME [PAYLOAD]`
# with status 1. The wall time and maximum resident set of the run
# (`/usr/bin/time -f '%e %M %U'`, seconds, kilobytes and user CPU seconds) go to
# $SPEC_OUT/times/NAME.time (default tests/out/spec/times), for the
# feasibility tables of the roadmap.
set -u
root=$(cd "$(dirname "$0")/../.." && pwd)
bin=${RUNESPEC:-$root/bin/runespec}
specs=${RUNESPEC_SPECS:-"$root/spec/sml97/core.rs $root/spec/sml97/modules.rs $root/spec/sml97/programs.rs $root/spec/rune/rune.rs"}
out=${SPEC_OUT:-$root/tests/out/spec}
image=${RUNESPEC_IMAGE:-$root/tests/out/spec/basis.img}
if [ -f "$image" ]; then basis="--image $image"; else basis="--basis $root/lib/basis"; fi
if [ $# -lt 1 ]; then
  echo "usage: $0 PROG.sml [ARGS...]" >&2
  exit 2
fi
prog=$1
shift
name=$(basename "${prog%.sml}")
mkdir -p "$out/times"
ulimit -v 3000000 2> /dev/null
# shellcheck disable=SC2086
/usr/bin/time -f '%e %M %U' -o "$out/times/$name.time" nice -n 19 timeout 300 "$bin" $specs $basis "$prog" --oracle "$@"
code=$?
# timeout's 124 and a kill are the oracle's failure, not the program's
if [ "$code" = 124 ] || [ "$code" -ge 128 ]; then
  echo "$prog:1:1: error: oracle failure: runespec exited with status $code (timeout 300 s or a signal)" >&2
  exit 2
fi
exit "$code"
