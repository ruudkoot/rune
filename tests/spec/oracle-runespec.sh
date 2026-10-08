#!/bin/sh
# runespec's prototype engine as an oracle of tests/run-spec.sh (tests/spec/README.md
# states the contract; docs/plans/specification.md M3):
#   sh tests/spec/oracle-runespec.sh PROG.sml [ARGS...]
#
# Runs `tools/spec-proto/runespec-proto SPECS PROG.sml --oracle ARGS` over the
# three files of spec/sml97 (core.rs, modules.rs, programs.rs; $RUNESPEC_SPECS
# overrides them, $RUNESPEC the binary), under the machine rules of the
# worktree: a 3 GB address-space limit, nice 19 and a 5-minute timeout. The
# engine itself prints the program's output, the warnings of Section 4.11 as
# `FILE:LINE:COL: warning: MESSAGE`, a rejection as a first
# `FILE:LINE:COL: error: MESSAGE` line with status 2, and an uncaught
# exception as `runespec: uncaught exception NAME [PAYLOAD]` with status 1.
# The wall time and maximum resident set of the run (`/usr/bin/time -f '%e %M'`,
# seconds and kilobytes) go to $SPEC_OUT/times/NAME.time (default
# tests/out/spec-proto/times), for M3's feasibility table.
set -u
root=$(cd "$(dirname "$0")/../.." && pwd)
bin=${RUNESPEC:-$root/tools/spec-proto/runespec-proto}
specs=${RUNESPEC_SPECS:-"$root/spec/sml97/core.rs $root/spec/sml97/modules.rs $root/spec/sml97/programs.rs"}
out=${SPEC_OUT:-$root/tests/out/spec-proto}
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
/usr/bin/time -f '%e %M' -o "$out/times/$name.time" nice -n 19 timeout 300 "$bin" $specs "$prog" --oracle "$@"
code=$?
# timeout's 124 and a kill are the oracle's failure, not the program's
if [ "$code" = 124 ] || [ "$code" -ge 128 ]; then
  echo "$prog:1:1: error: oracle failure: runespec-proto exited with status $code (timeout 300 s or a signal)" >&2
  exit 2
fi
exit "$code"
