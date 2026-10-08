#!/bin/sh
# HaMLet as an oracle of tests/run-spec.sh (tests/spec/README.md states the
# contract): the other executable reading of the Definition, used for the
# differential of docs/plans/specification.md (Testing runespec, judge 2).
#   sh tests/spec/oracle-hamlet.sh PROG.sml [ARGS...]
#
# Runs `hamlet -x PROG.sml` ($HAMLET, default the copy under
# ~/.local/rune-hosts). HaMLet prints its diagnostics as
# `FILE:L.C-L2.C2: MESSAGE` (warnings as `...: warning: MESSAGE`) and exits
# 1 both for a rejected program and for an uncaught exception; this script
# rewrites the positions to `FILE:L:C:`, marks a rejection with `error:`
# and status 2, and turns an uncaught exception into the runtime line the
# harness compares (`hamlet: uncaught exception NAME`) with status 1.
# HaMLet knows no command-line arguments: ARGS are dropped.
set -u
hamlet=${HAMLET:-$HOME/.local/rune-hosts/hamlet-2.0.1/bin/hamlet}
out=${SPEC_OUT:-tests/out/spec}
if [ $# -lt 1 ]; then
  echo "usage: $0 PROG.sml [ARGS...]" >&2
  exit 2
fi
prog=$1
name=$(basename "${prog%.sml}")
mkdir -p "$out"
"$hamlet" -x "$prog" > "$out/$name.hamlet.stdout" 2> "$out/$name.hamlet.stderr"
code=$?
# positions: FILE:L.C-L2.C2: -> FILE:L:C:, with the column made 1-based
# (HaMLet's LocLexer counts columns from 0; the contract and Rune from 1)
awk '{ if (match($0, /^[^:]*:[0-9]+\.[0-9]+-[0-9]+\.[0-9]+: /)) {
         head = substr($0, 1, RLENGTH); rest = substr($0, RLENGTH + 1)
         split(head, a, ":"); split(a[2], lc, ".")
         print a[1] ":" lc[1] ":" (lc[2] + 1) ": " rest
       } else print }' "$out/$name.hamlet.stderr" > "$out/$name.hamlet.err"
if grep -q 'uncaught exception' "$out/$name.hamlet.err"; then
  grep ': warning: ' "$out/$name.hamlet.err" >&2
  cat "$out/$name.hamlet.stdout"
  sed -n 's/^.*: uncaught exception /hamlet: uncaught exception /p' "$out/$name.hamlet.err" | head -1 >&2
  exit 1
fi
if [ "$code" != 0 ] && grep -qv ': warning: ' "$out/$name.hamlet.err"; then
  # a rejection: the first line that is not a warning, marked error:
  grep -v ': warning: ' "$out/$name.hamlet.err" | head -1 | sed -E 's/^([^:]*:[0-9]+:[0-9]+): /\1: error: /' >&2
  exit 2
fi
grep ': warning: ' "$out/$name.hamlet.err" >&2
cat "$out/$name.hamlet.stdout"
exit "$code"
