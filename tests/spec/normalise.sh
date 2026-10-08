#!/bin/sh
# The normaliser of the specification oracle harness (tests/spec/README.md):
#   sh tests/spec/normalise.sh [--kinds FILE] [--kind] [FILE...]
#
# Reads diagnostic lines, one per line of the files (or of standard input),
# and prints one line for each: KIND@LINE:COL for a line of the form
# `FILE:LINE:COL: error: MESSAGE` or `FILE:LINE:COL: warning: MESSAGE`, and
# KIND alone for a text that has no such position (the text of a
# tests/errors/*.expected file), or always with --kind. KIND is the kind of
# the first line of tests/spec/kinds.txt whose substring occurs in MESSAGE
# (in the whole text when there is no position); a message that matches no
# line is `other`, which tests/run-spec.sh reports as a hole in the table.
# POSIX sh and awk, nothing else, so that it runs wherever the tests do.
set -u
kinds=$(dirname "$0")/kinds.txt
only=0
while [ $# -gt 0 ]; do
  case $1 in
    --kinds) kinds=$2; shift 2 ;;
    --kind) only=1; shift ;;
    --) shift; break ;;
    -*) echo "usage: $0 [--kinds FILE] [--kind] [FILE...]" >&2; exit 2 ;;
    *) break ;;
  esac
done
[ $# -gt 0 ] || set -- -
awk -v only="$only" '
  # The table first: KIND, a tab, the substring; # lines and blank lines are
  # comments. The order of the file is the precedence.
  NR == FNR {
    if ($0 ~ /^#/ || $0 ~ /^[ \t]*$/) next
    i = index($0, "\t")
    if (i == 0) next
    n++
    kind[n] = substr($0, 1, i - 1)
    text[n] = substr($0, i + 1)
    next
  }
  {
    msg = $0
    pos = ""
    if (match($0, /:[0-9]+:[0-9]+: (error|warning): /)) {
      head = substr($0, RSTART, RLENGTH)
      msg = substr($0, RSTART + RLENGTH)
      split(head, part, ":")
      pos = part[2] ":" part[3]
    }
    k = "other"
    for (i = 1; i <= n; i++)
      if (index(msg, text[i]) > 0) { k = kind[i]; break }
    if (only || pos == "") print k; else print k "@" pos
  }' "$kinds" "$@"
