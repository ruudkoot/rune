#!/bin/sh
# build.sh -- build tools/spec-cal/runespec-cal, the H1 calibration engine,
# with MLton (MLTON=... names another mlton; the default is the one on PATH).
# Run from anywhere: it changes to its own directory, where runespec-cal.mlb
# names the compiler's sources as ../../src/...; the binary lands beside it.
set -e
cd "$(dirname "$0")"
MLTON=${MLTON:-mlton}
exec nice -n 19 timeout 900 "$MLTON" -output runespec-cal runespec-cal.mlb
