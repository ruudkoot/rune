#!/bin/sh
# make-kit.sh: the air-gap kit as one tarball (docs/testing.md, *The air-gap kit*); `make airgap-kit` runs it.
#
#   sh tools/airgap/make-kit.sh --out DIR --version V --vm RUNEVM --vm-stack RUNEVM-STACK --compiler RUNE.RBC
#       --lib LIBDIR --rbc BIG.RBC --stack-rbc BIG-STACK.RBC [--native BIG-NATIVE] [--glibc-max 2.34]
#
# It lays out what `make dist` puts in the Linux archive for x86-64 (runtime/x86_64/runevm, lib/rune/rune.rbc, the
# Basis Library's sources; docs/building.md, *Distribution*), with what the cases need beside it: the stack VM, the
# case program compiled for each bytecode and translated by runeopt (built by the Makefile and given here), its
# source, run.sh, check-line.sh and README.md from this directory, and the manifest KIT. It writes
# DIR/rune-big-V.tar.gz. It refuses a binary that asks for a GLIBC_ symbol version above --glibc-max (2.34, RHEL 9's
# glibc, where the kit runs) and names the symbols: runtime/sys/glibc_floor.h keeps the VMs there.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
out='' version='' vm='' vmstack='' compiler='' lib='' rbc='' srbc='' native='' glibc_max=2.34
while [ $# -gt 0 ]; do
  case $1 in
    --out) out=$2 ;;
    --version) version=$2 ;;
    --vm) vm=$2 ;;
    --vm-stack) vmstack=$2 ;;
    --compiler) compiler=$2 ;;
    --lib) lib=$2 ;;
    --rbc) rbc=$2 ;;
    --stack-rbc) srbc=$2 ;;
    --native) native=$2 ;;
    --glibc-max) glibc_max=$2 ;;
    *) echo "make-kit: unknown option $1 (see the head of tools/airgap/make-kit.sh)" >&2; exit 2 ;;
  esac
  shift 2
done
for v in out version vm vmstack compiler lib rbc srbc; do
  eval "x=\$$v"
  [ -n "$x" ] || { echo "make-kit: --$(printf '%s' "$v" | sed 's/vmstack/vm-stack/; s/srbc/stack-rbc/') is needed" >&2; exit 2; }
done
for f in "$vm" "$vmstack" "$compiler" "$rbc" "$srbc" ${native:+"$native"}; do
  [ -f "$f" ] || { echo "make-kit: $f is missing" >&2; exit 1; }
done
[ -d "$lib/basis" ] || { echo "make-kit: $lib/basis is missing" >&2; exit 1; }
command -v objdump >/dev/null 2>&1 || { echo "make-kit: objdump is needed to check the binaries' glibc" >&2; exit 1; }

name=rune-big-$version
mkdir -p "$out"
stage=$(mktemp -d "${TMPDIR:-/tmp}/make-kit.XXXXXX")
trap 'rm -rf "${stage:?}"' EXIT
K=$stage/$name
mkdir -p "$K/rune/runtime/x86_64" "$K/rune/lib/rune" "$K/progs" "$K/src"
cp "$vm" "$K/rune/runtime/x86_64/runevm"
cp "$vmstack" "$K/rune/runtime/x86_64/runevm-stack"
cp "$compiler" "$K/rune/lib/rune/rune.rbc"
cp -R "$lib/basis" "$K/rune/lib/basis"
cp "$rbc" "$K/progs/big.rbc"
cp "$srbc" "$K/progs/big-stack.rbc"
[ -z "$native" ] || cp "$native" "$K/progs/big-native"
cp "$here/big.sml" "$K/src/big.sml"
cp "$here/run.sh" "$here/check-line.sh" "$here/README.md" "$K/"
chmod 755 "$K/run.sh" "$K/check-line.sh" "$K/rune/runtime/x86_64/runevm" "$K/rune/runtime/x86_64/runevm-stack"
[ -z "$native" ] || chmod 755 "$K/progs/big-native"

# every binary against the glibc of the machine it goes to: a symbol version above the bound is refused
bins="rune/runtime/x86_64/runevm rune/runtime/x86_64/runevm-stack${native:+ progs/big-native}"
over=$(for b in $bins; do
  objdump -T "$K/$b" | awk -v b="$b" '{ for (i = 1; i <= NF; i++) if ($i ~ /GLIBC_[0-9.]+/) { v = $i; gsub(/[()]/, "", v); sub(/GLIBC_/, "", v); print v, b, $NF } }'
done | while read -r v b sym; do
  [ "$(printf '%s\n%s\n' "$v" "$glibc_max" | sort -V | tail -n 1)" = "$glibc_max" ] || echo "  $b: $sym@GLIBC_$v"
done)
if [ -n "$over" ]; then
  echo "make-kit: these symbols need a glibc newer than $glibc_max (runtime/sys/glibc_floor.h; --glibc-max V):" >&2
  echo "$over" >&2
  exit 1
fi
needs=$(for b in $bins; do objdump -T "$K/$b" | grep -o 'GLIBC_[0-9.]*'; done | sed 's/GLIBC_//' | sort -uV | tail -n 1)

# the manifest: what the kit is, and the digest of every file (run.sh checks them)
{
  echo "commit $version"
  echo "made $(date -u +%Y-%m-%dT%H:%M:%SZ) on $(uname -m)"
  echo "version $("$K/rune/runtime/x86_64/runevm" --version | head -n 1)"
  echo "glibc-max $glibc_max"
  echo "glibc-needs $needs"
  for b in $bins; do
    echo "needs $b: $(objdump -p "$K/$b" | awk '$1 == "NEEDED" {print $2}' | tr '\n' ' ')"
  done
  ( cd "$K" && find . -type f ! -name KIT | LC_ALL=C sort | xargs sha256sum | sed 's/^/sha256 /' )
} > "$K/KIT"

tar -C "$stage" -czf "$out/$name.tar.gz" "$name"
echo "$out/$name.tar.gz"
