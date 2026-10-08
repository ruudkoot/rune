#!/bin/sh
# The stub oracle of tests/run-spec.sh: Rune itself (tests/spec/README.md
# states the contract this meets; docs/plans/specification.md M3 replaces it).
#   sh tests/spec/oracle-rune.sh PROG.sml [ARGS...]
#
# Compiles PROG.sml with $RUNE (default bin/rune-stack) and, if it compiles,
# runs it with $RUNEVM --checked (default bin/runevm-stack), the options of
# PROG.vmargs when that file exists, and ARGS, as tests/run-tests.sh does.
# The bytecode goes to $SPEC_OUT (default tests/out/spec).
#
# A rejected program: exit 2, and the compiler's standard error, whose first
# line is `FILE:LINE:COL: error: MESSAGE`. An accepted one: the compiler's
# warnings (`FILE:LINE:COL: warning: MESSAGE`) on standard error, then the
# program's own run, whose standard output, standard error and exit status
# are this script's; an uncaught exception is the VM's line `runevm:
# uncaught exception NAME` and status 1.
set -u
rune=${RUNE:-bin/rune-stack}
vm=${RUNEVM:-bin/runevm-stack}
out=${SPEC_OUT:-tests/out/spec}
if [ $# -lt 1 ]; then
  echo "usage: $0 PROG.sml [ARGS...]" >&2
  exit 2
fi
prog=$1
shift
base=${prog%.sml}
name=$(basename "$base")
mkdir -p "$out"
rbc=$out/$name.rbc
if ! "$rune" "$prog" -o "$rbc" 2> "$out/$name.cerr"; then
  cat "$out/$name.cerr" >&2
  exit 2
fi
cat "$out/$name.cerr" >&2
vmargs=""
[ -f "$base.vmargs" ] && vmargs=$(cat "$base.vmargs")
# shellcheck disable=SC2086
exec "$vm" --checked $vmargs "$rbc" "$@"
