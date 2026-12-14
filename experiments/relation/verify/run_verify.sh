#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
cd "$REPO_ROOT"

mkdir -p "$SCRIPT_DIR/out"
TMP_DIR="/tmp/rune_verify_all_$$"
mkdir -p "$TMP_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

LIBS_PROP="--library collections --library pretty --library json --library sqlite --library calendar --library math --library rational --library realinf --library logic --library random --library unicode --library test/unit --library test/property"
LIBS_EXPORT="--library collections --library pretty --library json --library sqlite --library calendar --library math --library plot --library svg --library png --library font --library draw --library color --library rational --library realinf --library logic --library random --library unicode"

SHARED_SRCS="$(cat experiments/relation/shared/shared_sources.txt)"
COMMON_SRCS="$(cat experiments/relation/usecases/common/common_sources.txt)"
V1_SRCS="$(cat experiments/relation/v1_param/v1_sources.txt)"
V2_SRCS="$(cat experiments/relation/v2_colwitness/v2_sources.txt)"
V3_SRCS="$(cat experiments/relation/v3_columnar/v3_sources.txt)"
V4_SRCS="$(cat experiments/relation/v4_krel/v4_sources.txt)"
V5_SRCS="$(cat experiments/relation/v5_wcoj/v5_sources.txt)"
V7_SRCS="$(cat experiments/relation/v7_recext/v7_sources.txt)"
V8_SRCS="$(cat experiments/relation/v8_hybrid/v8_sources.txt)"
V9_SRCS="$(cat experiments/relation/v9_hybrid/v9_sources.txt)"

echo "=== [1/3] Unified QuickCheck Algebraic Law Suites ==="
./bin/rune -O2 $LIBS_PROP $SHARED_SRCS $V1_SRCS $V2_SRCS $V3_SRCS $V4_SRCS $V5_SRCS $V8_SRCS \
  experiments/relation/verify/qc_laws.sml -o "$TMP_DIR/qc_laws.rbc"
./bin/runevm "$TMP_DIR/qc_laws.rbc" | tee "$SCRIPT_DIR/out/qc_laws.log"

./bin/rune -O2 --experimental-relations $LIBS_PROP $SHARED_SRCS experiments/relation/v6_relext/rel_rt.sml \
  experiments/relation/verify/qc_laws_v6.sml -o "$TMP_DIR/qc_laws_v6.rbc"
./bin/runevm "$TMP_DIR/qc_laws_v6.rbc" | tee "$SCRIPT_DIR/out/qc_laws_v6.log"

./bin/rune -O2 --experimental-records $LIBS_PROP $SHARED_SRCS $V7_SRCS \
  experiments/relation/verify/qc_laws_v7.sml -o "$TMP_DIR/qc_laws_v7.rbc"
./bin/runevm "$TMP_DIR/qc_laws_v7.rbc" | tee "$SCRIPT_DIR/out/qc_laws_v7.log"

./bin/rune -O2 --experimental-records $LIBS_PROP $SHARED_SRCS $V7_SRCS $V9_SRCS \
  experiments/relation/verify/qc_laws_v9.sml -o "$TMP_DIR/qc_laws_v9.rbc"
./bin/runevm "$TMP_DIR/qc_laws_v9.rbc" | tee "$SCRIPT_DIR/out/qc_laws_v9.log"

echo ""
echo "=== [2/3] External Differential Oracle (SQLite / NumPy / SciPy) ==="
./bin/rune -O2 $LIBS_EXPORT $SHARED_SRCS $COMMON_SRCS \
  experiments/relation/verify/diff_export.sml -o "$TMP_DIR/diff_export.rbc"
./bin/runevm "$TMP_DIR/diff_export.rbc"
python3 experiments/relation/verify/diff_oracle.py

echo ""
echo "=== [3/3] 16 MiB Bounded-Heap Stress Suite ==="
PREBUILT_DIR="$TMP_DIR" bash experiments/relation/verify/heap16_stress.sh

echo ""
echo "=== Verification Summary (M12C) ==="
grep "^SUMMARY " "$SCRIPT_DIR/out/qc_laws.log" "$SCRIPT_DIR/out/qc_laws_v6.log" "$SCRIPT_DIR/out/qc_laws_v7.log" "$SCRIPT_DIR/out/qc_laws_v9.log"
cat "$SCRIPT_DIR/out/diff_oracle_report.md" | head -n 25
cat "$SCRIPT_DIR/out/heap16_report.md"
