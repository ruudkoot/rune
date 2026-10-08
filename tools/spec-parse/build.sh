#!/bin/sh
# build.sh -- build tools/spec-parse/spec-parse, the Earley parser experiment
# of decision D5, with MLton (MLTON=... names another mlton; the default is
# the one on PATH).  Run from anywhere: it changes to its own directory, where
# spec-parse.mlb names the compiler's lexer as ../../src/...; the binary lands
# beside it.
set -e
cd "$(dirname "$0")"
MLTON=${MLTON:-mlton}
exec nice -n 19 timeout 900 "$MLTON" -output spec-parse spec-parse.mlb
