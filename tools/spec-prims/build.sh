#!/bin/sh
# Build spec-prims with MLton, niced: tools/spec-prims/build.sh [OUT]
# writes the program to OUT (default bin/spec-prims under the tree's root,
# which is two directories above this script). The compiler is $MLTON when
# that is set, as the Makefile exports it, else mlton on the PATH.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
out=${1:-$root/bin/spec-prims}
mkdir -p "$(dirname "$out")"
nice -n 19 "${MLTON:-mlton}" -output "$out" "$here/specprims.mlb"
