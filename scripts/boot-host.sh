#!/bin/sh
# Choose the compiler that builds stage 0 (build/bootstrap/rune.rbc).
#   scripts/boot-host.sh --select
# Prints one name on stdout: rune, polyml or mlton, or the name in BOOTHOST.
# The order is the Rune release scripts/fetch-hosts.sh installs
# (RUNE_BOOT_VERSION, its pin, v0.3), then Poly/ML, then MLton. The release
# compiles the current sources against the Basis it ships, as Poly/ML and
# MLton do against theirs. It is the one of the pin, in its versioned
# directory (<prefix>/rune-0.3), fetched where it is missing, but never by a
# make -n, -q or -t; the link <prefix>/rune is not read, so that trees of
# other pins are not disturbed.
# BOOTHOST names one compiler and skips the rest (mlton, polyml,
# smlnj-legacy, smlnj32, smlnj-dev, mlkit or rune).
#
# BOOTHOST=previous is the build before: bin/rune.rbc is stage 0 when the
# instruction set is the one it was built with (ISA_STAMP, from the
# Makefile, against build/bootstrap/previous.isa, written with it). That
# skips the release's two compiles, but the next bin/rune.rbc is the
# previous compiler's output: a fault of one build is carried into the
# next, and where the compiler's output changed make bootstrap fails until
# a make without it. Without such a build the order above is taken.
set -eu
cd "$(dirname "$0")/.."

prefix=${RUNE_HOSTS:-$HOME/.local/rune-hosts}
# the pin, RUNE_BOOT_VERSION=${RUNE_BOOT_VERSION:-X.Y}
eval "$(grep -E '^RUNE_BOOT_VERSION=' scripts/fetch-hosts.sh)"
ver=$RUNE_BOOT_VERSION
polyc=${POLYC:-$prefix/polyml/bin/polyc}
mltonc=${MLTON:-$prefix/mlton/bin/mlton}
rune=$prefix/rune-$ver/bin/rune
vm=$prefix/rune-$ver/bin/runevm

if [ "${1:-}" != --select ]; then
  echo "usage: scripts/boot-host.sh --select" >&2
  exit 2
fi

mkdir -p build/bootstrap

fetch_rune() {
  if RUNE_BOOT_VERSION=$ver sh scripts/fetch-hosts.sh rune > build/bootstrap/fetch-rune.log 2>&1; then
    echo "boot-host: installed Rune $ver" >&2
    return 0
  fi
  echo "boot-host: the Rune $ver release is not available" >&2
  tail -n 20 build/bootstrap/fetch-rune.log >&2 || true
  return 1
}

# BOOTHOST_NOFETCH, set by the Makefile for a make -n, -q or -t: such a make
# still remakes the makefiles it includes, and so bin/rune-build and this
# selection, with -n, -q and -t taken out of MAKEFLAGS, but it is to change
# nothing: no fetch into RUNE_HOSTS then, and no other compiler in the
# release's place.
nofetch=${BOOTHOST_NOFETCH:-}

# release: the pinned release, fetched unless it is installed, or unless
# a make that changes nothing asks
release() {
  if [ ! -x "$rune" ] && [ -n "$nofetch" ]; then
    echo "boot-host: the Rune $ver release is not installed, and a make -n, -q or -t does not fetch it: run make hosts" >&2
    return 1
  fi
  [ -x "$rune" ] || fetch_rune || true
  [ -x "$rune" ]
}

if [ "${BOOTHOST:-}" = previous ]; then
  if [ -f bin/rune.rbc ] && [ -f build/bootstrap/previous.isa ] && [ -n "${ISA_STAMP:-}" ] &&
     [ "$(cat build/bootstrap/previous.isa)" = "$ISA_STAMP" ]; then
    printf '%s\n' previous
    exit 0
  fi
  echo "boot-host: no previous build of this instruction set, so stage 0 is built afresh" >&2
  BOOTHOST=
fi

if [ -n "${BOOTHOST:-}" ]; then
  if [ "$BOOTHOST" = rune ]; then
    release || exit 1
  fi
  printf '%s\n' "$BOOTHOST"
  exit 0
fi

release || { [ -z "$nofetch" ] || exit 1; }
if [ -x "$rune" ] && [ -x "$vm" ]; then
  printf '%s\n' rune
  exit 0
fi
if [ -x "$polyc" ]; then
  printf '%s\n' polyml
  exit 0
fi
if [ -x "$mltonc" ]; then
  printf '%s\n' mlton
  exit 0
fi
echo "boot-host: no bootstrap compiler left. Install the Rune release with make hosts, or Poly/ML or MLton (make hosts HOSTS=polyml), or set BOOTHOST." >&2
exit 1
