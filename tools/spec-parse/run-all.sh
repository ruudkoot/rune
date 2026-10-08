#!/bin/sh
# run-all.sh -- run spec-parse over tests/lang/*.sml and tests/errors/*.sml
# and write tests/out/spec-parse/counts.txt.  Run from anywhere.
set -e
cd "$(dirname "$0")/../.."
mkdir -p tests/out/spec-parse
ulimit -v 4000000
nice -n 19 timeout 900 tools/spec-parse/spec-parse tests/lang/*.sml tests/errors/*.sml > tests/out/spec-parse/counts.txt
tail -1 tests/out/spec-parse/counts.txt
