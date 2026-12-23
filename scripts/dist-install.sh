#!/bin/sh
# Install a Rune distribution archive, or remove one this script installed.
# The archive holds every machine's register VM under runtime/<arch>/ and
# the libraries under lib/rune. This copies the VM for the machine it is
# running on and writes the same wrappers as scripts/install.sh.
#
#   install.sh [--prefix DIR] [--arch NAME] [--uninstall] [--dry-run]
#
# With no --prefix, root installs in /usr/local and anyone else in ~/.local.
# RUNE_DIST_EUID, when set, is the effective uid the prefix rule sees
# (bin/rune-scenarios dist).
set -eu

root=$(cd "$(dirname "$0")" && pwd)
prefix=
arch=
uninstall=0
dry=0
heap=67108864

usage="usage: install.sh [--prefix DIR] [--arch NAME] [--uninstall] [--dry-run]"
die() { echo "install.sh: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --prefix)
      [ $# -ge 2 ] || { echo "install.sh: missing value after $1" >&2; exit 2; }
      prefix=$2
      shift ;;
    --arch)
      [ $# -ge 2 ] || { echo "install.sh: missing value after $1" >&2; exit 2; }
      arch=$2
      shift ;;
    --uninstall) uninstall=1 ;;
    --dry-run) dry=1 ;;
    -h|--help) echo "$usage"; exit 0 ;;
    *) echo "install.sh: unknown argument: $1" >&2; echo "$usage" >&2; exit 2 ;;
  esac
  shift
done

if [ "$uninstall" = 1 ] && [ "$dry" = 1 ]; then
  echo "install.sh: --uninstall and --dry-run together are not supported" >&2
  exit 2
fi

if [ -z "$arch" ]; then
  machine=$(uname -m)
  bits=$(getconf LONG_BIT 2> /dev/null || echo 64)
  case "$machine" in
    x86_64|amd64)
      if [ "$bits" = 32 ]; then arch=i686; else arch=x86_64; fi ;;
    i386|i686) arch=i686 ;;
    aarch64|arm64) arch=aarch64 ;;
    ppc64) arch=ppc64 ;;
    *) die "$machine is not a supported machine. Rune installs x86_64, i686, aarch64 and ppc64." ;;
  esac
fi
case "$arch" in
  x86_64|i686|aarch64|ppc64) ;;
  *) die "$arch is not a supported machine. Rune installs x86_64, i686, aarch64 and ppc64." ;;
esac

if [ -n "${RUNE_DIST_EUID-}" ]; then euid=$RUNE_DIST_EUID; else euid=$(id -u); fi
if [ -z "$prefix" ]; then
  if [ "$euid" -eq 0 ]; then prefix=/usr/local; else
    [ -n "${HOME-}" ] || die "HOME is not set"
    prefix=$HOME/.local
  fi
fi

if [ "$dry" = 1 ]; then
  printf 'prefix=%s\narch=%s\n' "$prefix" "$arch"
  exit 0
fi

if [ "$uninstall" = 1 ]; then
  manifest=$prefix/lib/rune/DISTMANIFEST
  if [ ! -f "$manifest" ]; then
    echo "install.sh: nothing installed at $prefix"
    exit 0
  fi
  tmp=$(mktemp)
  cp "$manifest" "$tmp"
  while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    rm -f "$prefix/$rel"
  done < "$tmp"
  rm -f "$tmp"
  find "$prefix" -depth -type d | while IFS= read -r dir; do
    case "$dir" in
      "$prefix"|"$prefix"/*) rmdir "$dir" 2> /dev/null || true ;;
    esac
  done
  echo "uninstalled rune from $prefix"
  exit 0
fi

src=$root/runtime/$arch/runevm
[ -f "$src" ] || die "no runtime for $arch"
[ -d "$root/lib/rune" ] || die "the archive has no lib/rune"

bindir=$prefix/bin
libdir=$prefix/lib/rune
rhclibdir=$prefix/lib/rhc
rprologlibdir=$prefix/lib/rprolog
rschemelibdir=$prefix/lib/rscheme
rlisplibdir=$prefix/lib/rlisp
[ -d "$libdir" ] && chmod -R u+w "$libdir"
rm -rf "$libdir"
[ -d "$rhclibdir" ] && chmod -R u+w "$rhclibdir"
rm -rf "$rhclibdir"
[ -d "$rprologlibdir" ] && chmod -R u+w "$rprologlibdir"
rm -rf "$rprologlibdir"
[ -d "$rschemelibdir" ] && chmod -R u+w "$rschemelibdir"
rm -rf "$rschemelibdir"
[ -d "$rlisplibdir" ] && chmod -R u+w "$rlisplibdir"
rm -rf "$rlisplibdir"
mkdir -p "$bindir" "$libdir"
cp -R "$root/lib/rune/." "$libdir/"
if [ -d "$root/lib/rhc" ]; then
  mkdir -p "$rhclibdir"
  cp -R "$root/lib/rhc/." "$rhclibdir/"
fi
if [ -d "$root/lib/rprolog" ]; then
  mkdir -p "$rprologlibdir"
  cp -R "$root/lib/rprolog/." "$rprologlibdir/"
fi
if [ -d "$root/lib/rscheme" ]; then
  mkdir -p "$rschemelibdir"
  cp -R "$root/lib/rscheme/." "$rschemelibdir/"
fi
if [ -d "$root/lib/rlisp" ]; then
  mkdir -p "$rlisplibdir"
  cp -R "$root/lib/rlisp/." "$rlisplibdir/"
fi
cp "$src" "$bindir/runevm"
chmod 755 "$bindir/runevm"

# What `rune --native` links an executable with came with the libraries
# (lib/rune/runtime): the wrappers name it, for an installed library has no
# build directory beside it.
native=
[ -d "$libdir/runtime" ] && native='--runtime "$d/../lib/rune/runtime" '

# The same wrappers scripts/install.sh writes for the bytecode compiler.
printf '%s\n' '#!/bin/sh' \
  'd=$(dirname "$0")' \
  '[ "$1" = -i ] && shift && exec "$d/rune-repl" "$@"' \
  "exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rune/rune.rbc\" --lib \"\$d/../lib/rune\" $native\"\$@\"" \
  > "$bindir/rune"
printf '%s\n' '#!/bin/sh' \
  'd=$(dirname "$0")' \
  "exec \"\$d/runevm\" --heap-size $heap --restore \"\$d/../lib/rune/rune-repl.img\" -- \"\$@\"" \
  > "$bindir/rune-repl"
chmod 755 "$bindir/rune" "$bindir/rune-repl"
if [ -f "$libdir/runeffi.rbc" ]; then
  printf '%s\n' '#!/bin/sh' 'd=$(dirname "$0")' \
    'exec "$d/runevm" "$d/../lib/rune/runeffi.rbc" "$@"' > "$bindir/runeffi"
  chmod 755 "$bindir/runeffi"
fi
if [ -f "$rhclibdir/rhc.rbc" ]; then
  printf '%s\n' '#!/bin/sh' 'd=$(dirname "$0")' \
    'if [ -d "$d/../lib/rhc/rhc.layer" ]; then' \
    "  exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rhc/rhc.rbc\" --share \"\$d/../lib/rhc\" $native--snapshot \"\$d/../lib/rhc/rhc.layer\" \"\$@\"" \
    'fi' \
    "exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rhc/rhc.rbc\" --share \"\$d/../lib/rhc\" $native\"\$@\"" \
    > "$bindir/rhc"
  chmod 755 "$bindir/rhc"
fi
if [ -f "$rprologlibdir/rprolog.rbc" ]; then
  printf '%s\n' '#!/bin/sh' 'd=$(dirname "$0")' \
    'if [ -d "$d/../lib/rprolog/rprolog.layer" ] && [ -d "$d/../lib/rprolog/rprolog.support.layer" ]; then' \
    "  exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rprolog/rprolog.rbc\" --share \"\$d/../lib/rprolog\" $native--support \"\$d/../lib/rprolog/rprolog.support.layer\" --snapshot \"\$d/../lib/rprolog/rprolog.layer\" \"\$@\"" \
    'fi' \
    'if [ -d "$d/../lib/rprolog/rprolog.support.layer" ]; then' \
    "  exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rprolog/rprolog.rbc\" --share \"\$d/../lib/rprolog\" $native--support \"\$d/../lib/rprolog/rprolog.support.layer\" \"\$@\"" \
    'fi' \
    "exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rprolog/rprolog.rbc\" --share \"\$d/../lib/rprolog\" $native\"\$@\"" \
    > "$bindir/rprolog"
  chmod 755 "$bindir/rprolog"
fi
if [ -f "$rschemelibdir/rscheme.rbc" ]; then
  printf '%s\n' '#!/bin/sh' 'd=$(dirname "$0")' \
    'run_rscheme() {' \
    "  exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rscheme/rscheme.rbc\" --share \"\$d/../lib/rscheme\" $native\"\$@\"" \
    '}' \
    'if [ -d "$d/../lib/rscheme/rscheme.support.layer" ] && [ -d "$d/../lib/rscheme/rscheme.eval.layer" ] && [ -d "$d/../lib/rscheme/rscheme.layer" ]; then' \
    '  run_rscheme --support "$d/../lib/rscheme/rscheme.support.layer" --eval-support "$d/../lib/rscheme/rscheme.eval.layer" --snapshot "$d/../lib/rscheme/rscheme.layer" "$@"' \
    'elif [ -d "$d/../lib/rscheme/rscheme.support.layer" ] && [ -d "$d/../lib/rscheme/rscheme.eval.layer" ]; then' \
    '  run_rscheme --support "$d/../lib/rscheme/rscheme.support.layer" --eval-support "$d/../lib/rscheme/rscheme.eval.layer" "$@"' \
    'elif [ -d "$d/../lib/rscheme/rscheme.support.layer" ] && [ -d "$d/../lib/rscheme/rscheme.layer" ]; then' \
    '  run_rscheme --support "$d/../lib/rscheme/rscheme.support.layer" --snapshot "$d/../lib/rscheme/rscheme.layer" "$@"' \
    'elif [ -d "$d/../lib/rscheme/rscheme.support.layer" ]; then' \
    '  run_rscheme --support "$d/../lib/rscheme/rscheme.support.layer" "$@"' \
    'elif [ -d "$d/../lib/rscheme/rscheme.layer" ]; then' \
    '  run_rscheme --snapshot "$d/../lib/rscheme/rscheme.layer" "$@"' \
    'else' \
    '  run_rscheme "$@"' \
    'fi' \
    > "$bindir/rscheme"
  chmod 755 "$bindir/rscheme"
fi
if [ -f "$rlisplibdir/rlisp.rbc" ]; then
  printf '%s\n' '#!/bin/sh' 'd=$(dirname "$0")' \
    'l="$d/../lib/rlisp"' \
    '[ -d "$l/rlisp.layer" ] && set -- --snapshot "$l/rlisp.layer" "$@"' \
    '[ -d "$l/rlisp.stdlib.layer" ] && set -- --stdlib "$l/rlisp.stdlib.layer" "$@"' \
    '[ -d "$l/rlisp.eval.layer" ] && set -- --eval-support "$l/rlisp.eval.layer" "$@"' \
    '[ -d "$l/rlisp.support.layer" ] && set -- --support "$l/rlisp.support.layer" "$@"' \
    "exec \"\$d/runevm\" --heap-size $heap \"\$l/rlisp.rbc\" --share \"\$l\" $native\"\$@\"" \
    > "$bindir/rlisp"
  chmod 755 "$bindir/rlisp"
fi

tmp=$(mktemp)
set -- "$bindir" "$libdir"
[ -d "$rhclibdir" ] && set -- "$@" "$rhclibdir"
[ -d "$rprologlibdir" ] && set -- "$@" "$rprologlibdir"
[ -d "$rschemelibdir" ] && set -- "$@" "$rschemelibdir"
[ -d "$rlisplibdir" ] && set -- "$@" "$rlisplibdir"
find "$@" -type f ! -name DISTMANIFEST | while IFS= read -r file; do
  case "$file" in
    "$prefix"/*) printf '%s\n' "${file#"$prefix"/}" ;;
  esac
done | sort > "$tmp"
echo "lib/rune/DISTMANIFEST" >> "$tmp"
mv "$tmp" "$libdir/DISTMANIFEST"

echo "installed rune in $prefix"
case ":${PATH:-}:" in
  *":$prefix/bin:"*) ;;
  *) echo "note: $prefix/bin is not on your PATH" ;;
esac
