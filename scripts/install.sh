#!/bin/sh
# Install (or remove) Rune: the rune wrapper, runevm (the VM of the register
# bytecode, with its JIT) and runevm-stack, the compiler it runs, the
# basis library, the man pages and the shell completions; rune-repl, the
# REPL, when it is built (bin/rune-repl.img), which `rune -i` starts, with
# its debug adapter (rune-dap, `rune-repl --dap`) and its Jupyter kernel
# (rune-kernel) where they are built; and runedoc, the
# documentation generator, and runeopt, the native code generator, when they
# are built (bin/runedoc.rbc, and for runeopt, bin/runeopt.rbc or
# bin/runeopt-NAME with --host), runeopt with the runtime it links a program
# with (lib/rune/runtime); and beside that, where it is built (make
# native-runtime: Linux on x86-64; make native-runtime-windows), what rune
# links a native executable with.
#
# Usage: scripts/install.sh [--prefix DIR] [--destdir DIR] [--host NAME] [--uninstall]
#
#   --prefix DIR   install under DIR (default: /usr/local as root, ~/.local otherwise)
#   --destdir DIR  prepend DIR to every destination, for staged installs
#   --host NAME    install the host build bin/rune-NAME (mlton, smlnj-legacy,
#                  smlnj-dev, polyml or mlkit) instead of the bytecode
#                  compiler; rune then points at it
#   --uninstall    remove what an install with the same options put there
#
# This script never builds anything; `make install` builds first when it is not
# run as root. RUNE_HEAP sets the semispace the installed wrapper asks for.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
prefix=${PREFIX:-}
destdir=${DESTDIR:-}
host=${HOST:-}
# the SML/NJ that runs an installed heap image (that of `make hosts
# HOSTS=smlnj-legacy` or `HOSTS=smlnj-dev`)
smlnj_legacy=${SMLNJ:-${RUNE_HOSTS:-$HOME/.local/rune-hosts}/smlnj-legacy/bin/sml}
smlnj_dev=${SMLNJ_DEV:-${RUNE_HOSTS:-$HOME/.local/rune-hosts}/smlnj-dev/bin/sml}
# sml_for_host HOST: the sml of a heap-image build, or failure for the others.
sml_for_host() {
  case "$1" in
    smlnj-legacy) printf '%s\n' "$smlnj_legacy" ;;
    smlnj-dev) printf '%s\n' "$smlnj_dev" ;;
    *) return 1 ;;
  esac
}
heap=${RUNE_HEAP:-67108864}
# what every rune wrapper does first: `rune -i ARGS` is the REPL beside it
rune_i='[ "$1" = -i ] && shift && exec "$d/rune-repl" "$@"\n'
uninstall=0

usage="usage: install.sh [--prefix DIR] [--destdir DIR] [--host NAME] [--uninstall]"

while [ $# -gt 0 ]; do
  case "$1" in
    --prefix) prefix=$2; shift ;;
    --destdir) destdir=$2; shift ;;
    --host) host=$2; shift ;;
    --uninstall) uninstall=1 ;;
    -h|--help) echo "$usage"; exit 0 ;;
    *) echo "install.sh: unknown argument: $1" >&2; echo "$usage" >&2; exit 2 ;;
  esac
  shift
done

case "$host" in
  ""|mlton|smlnj-legacy|smlnj-dev|polyml|mlkit) ;;
  *) echo "install.sh: unknown host: $host (mlton, smlnj-legacy, smlnj-dev, polyml or mlkit)" >&2; exit 2 ;;
esac

if [ -z "$prefix" ]; then
  if [ "$(id -u)" -eq 0 ]; then prefix=/usr/local; else prefix=$HOME/.local; fi
fi

bindir=$destdir$prefix/bin
libdir=$destdir$prefix/lib/rune
rhclibdir=$destdir$prefix/lib/rhc
rprologlibdir=$destdir$prefix/lib/rprolog
rschemelibdir=$destdir$prefix/lib/rscheme
rlisplibdir=$destdir$prefix/lib/rlisp
mandir=$destdir$prefix/share/man/man1
bashdir=$destdir$prefix/share/bash-completion/completions
zshdir=$destdir$prefix/share/zsh/site-functions

# ------------------------------------------------------------------ uninstall
if [ "$uninstall" = 1 ]; then
  rm -f "$bindir/rune" "$bindir/runevm-stack" "$bindir/runevm" \
        "$bindir/rune-mlton" "$bindir/rune-smlnj-legacy" "$bindir/rune-smlnj-dev" \
        "$bindir/rune-polyml" "$bindir/rune-mlkit" \
        "$bindir/runedoc" \
        "$bindir/runeopt" "$bindir/runeopt-mlton" "$bindir/runeopt-smlnj-legacy" \
        "$bindir/runeopt-smlnj-dev" "$bindir/runeopt-polyml" "$bindir/runeopt-mlkit" \
        "$bindir/runeffi" "$bindir/runeffi-mlton" "$bindir/runeffi-polyml" \
        "$bindir/rhc" "$bindir/rprolog" "$bindir/rscheme" "$bindir/rlisp" \
        "$bindir/rune-repl" "$bindir/rune-dap" "$bindir/rune-kernel"
  [ -d "$libdir" ] && chmod -R u+w "$libdir"   # the frozen Basis is read-only
  rm -rf "$libdir"
  [ -d "$rhclibdir" ] && chmod -R u+w "$rhclibdir"
  rm -rf "$rhclibdir"
  [ -d "$rprologlibdir" ] && chmod -R u+w "$rprologlibdir"
  rm -rf "$rprologlibdir"
  [ -d "$rschemelibdir" ] && chmod -R u+w "$rschemelibdir"
  rm -rf "$rschemelibdir"
  [ -d "$rlisplibdir" ] && chmod -R u+w "$rlisplibdir"
  rm -rf "$rlisplibdir"
  rm -f "$mandir/rune.1" "$mandir/runevm-stack.1" "$mandir/runevm.1" "$mandir/runedoc.1" "$mandir/runeopt.1"
  rm -f "$bashdir/rune" "$bashdir/runedoc" "$bashdir/runeopt"
  rm -f "$zshdir/_rune" "$zshdir/_runevm" "$zshdir/_runedoc" "$zshdir/_runeopt"
  echo "uninstalled rune from $prefix"
  exit 0
fi

# ------------------------------------------------------------------- checks
missing=""
need() { [ -e "$1" ] || missing="$missing $1"; }

need "$root/bin/runevm-stack"
need "$root/bin/runevm"
need "$root/build/gmp/native-build.json"
# the Basis Library, which every compile reads: with none, the rune installed
# compiles nothing
need "$root/lib/basis/library.build"
[ -n "$(find "$root/lib/basis" -name '*.sml' 2> /dev/null | head -1)" ] || missing="$missing $root/lib/basis/*.sml"
if [ -z "$host" ]; then
  need "$root/bin/rune.rbc"
elif sml_for_host "$host" > /dev/null; then
  # ml-build suffixes the heap with the architecture, so match whatever is there.
  found=0
  for h in "$root"/bin/rune-"$host".heap.*; do
    if [ -e "$h" ]; then found=1; fi
  done
  if [ "$found" = 0 ]; then missing="$missing $root/bin/rune-$host.heap.<arch>"; fi
else
  need "$root/bin/rune-$host.bin"
fi

if [ -n "$missing" ]; then
  echo "install.sh: nothing to install, missing:$missing" >&2
  echo "install.sh: build it first with 'make${host:+ $host}' as a normal user" >&2
  exit 1
fi

# ------------------------------------------------------------------- install
copy() { # args SRC DST MODE
  cp "$1" "$2"
  chmod "$3" "$2"
}

# The manual pages are committed with no version, which is git's
# (scripts/gen-version.sh); each is given the one bin/ was built as.
version=$(sed -n 's/^#define RUNE_VERSION "\(.*\)"$/\1/p' "$root/runtime/version.h" 2> /dev/null || true)
version=$(printf '%s' "${version:-unknown}" | sed 's/[&|\\]/\\&/g')
manpage() { # args PROG
  sed "1s|\"$1\"|\"$1 $version\"|" "$root/share/man/$1.1" > "$mandir/$1.1"
  chmod 644 "$mandir/$1.1"
}

mkdir -p "$bindir" "$libdir/basis" "$mandir" "$bashdir" "$zshdir"

if [ -e "$root/bin/rune-build.rbc" ]; then
  RUNE_BUILD_ROOT="$root" "$root/bin/runevm" "$root/bin/rune-build.rbc" package-runtime --out "$libdir/rebuild"
else
  "$root/bin/rune-build" package-runtime --out "$libdir/rebuild"
fi

copy "$root/bin/runevm-stack" "$bindir/runevm-stack" 755
copy "$root/bin/runevm" "$bindir/runevm" 755

# What `rune --native -o PROG` links an executable with (docs/native.md,
# Native executables), where it is built: the register VM as an archive and
# the table of its imports, all that a link reads. The wrapper names the
# directory, for there is no build directory beside the installed library.
native=""
if [ -e "$root/build/librunevm.a" ] && [ -e "$root/build/native-link.txt" ]; then
  mkdir -p "$libdir/runtime"
  copy "$root/build/librunevm.a" "$libdir/runtime/librunevm.a" 644
  copy "$root/build/native-link.txt" "$libdir/runtime/native-link.txt" 644
  native='--runtime "$d/../lib/rune/runtime" '
fi
# and for Windows (rune --native=x86_64-windows), in a directory of its name
if [ -e "$root/build/x86_64-windows/librunevm.a" ] && [ -e "$root/build/x86_64-windows/native-link.txt" ]; then
  mkdir -p "$libdir/runtime/x86_64-windows"
  copy "$root/build/x86_64-windows/librunevm.a" "$libdir/runtime/x86_64-windows/librunevm.a" 644
  copy "$root/build/x86_64-windows/native-link.txt" "$libdir/runtime/x86_64-windows/native-link.txt" 644
  native='--runtime "$d/../lib/rune/runtime" '
fi

# The wrapper finds the library beside itself, so the tree can be moved.
if [ -z "$host" ]; then
  copy "$root/bin/rune.rbc" "$libdir/rune.rbc" 644
  printf '#!/bin/sh\nd=$(dirname "$0")\n'"$rune_i"'exec "$d/runevm" --heap-size %s "$d/../lib/rune/rune.rbc" --lib "$d/../lib/rune" %s"$@"\n' \
    "$heap" "$native" > "$bindir/rune"
  chmod 755 "$bindir/rune"
  installed=rune
else
  case "$host" in
    smlnj-legacy|smlnj-dev)
      for h in "$root"/bin/rune-"$host".heap.*; do
        copy "$h" "$libdir/${h##*/}" 644
      done
      printf '#!/bin/sh\nd=$(dirname "$0")\n'"$rune_i"'exec "%s" @SMLload="$d/../lib/rune/rune-%s.heap" --lib "$d/../lib/rune" %s"$@"\n' \
        "$(sml_for_host "$host")" "$host" "$native" > "$bindir/rune-$host"
      ;;
    *)
      copy "$root/bin/rune-$host.bin" "$libdir/rune-$host.bin" 755
      # Poly/ML's heap starts at 1 GB, as bin/rune-polyml's does (Makefile, POLYML_HEAP)
      rts=""; [ "$host" = polyml ] && rts="-H 1024 "
      printf '#!/bin/sh\nd=$(dirname "$0")\n'"$rune_i"'exec "$d/../lib/rune/rune-%s.bin" %s--lib "$d/../lib/rune" %s"$@"\n' \
        "$host" "$rts" "$native" > "$bindir/rune-$host"
      ;;
  esac
  chmod 755 "$bindir/rune-$host"
  ln -sfn "rune-$host" "$bindir/rune"
  installed="rune-$host"
fi

# the frozen Basis Library, when it is made (make basis-cache): the cache of
# its units, which every compile in units reads (docs/units.md, The cache)
if [ -f "$root/lib/cache/made" ]; then
  [ -d "$libdir/cache" ] && chmod -R u+w "$libdir/cache"
  rm -rf "$libdir/cache"
  cp -R "$root/lib/cache" "$libdir/cache"
  chmod -R a-w "$libdir/cache"
fi

# the REPL, when it is built (make repl): its image, restored by runevm;
# `rune -i` starts it, and `rune-repl --dap` its debug adapter. The adapter
# (make dap) and the Jupyter kernel (make kernel), where they are built,
# start the REPL's engine from the same image (docs/dap.md, docs/kernel.md).
repl=""
if [ -e "$root/bin/rune-repl.img" ]; then
  copy "$root/bin/rune-repl.img" "$libdir/rune-repl.img" 644
  printf '#!/bin/sh\nd=$(dirname "$0")\nif [ "$1" = --dap ]; then shift; exec "$d/rune-dap" "$@"; fi\nexec "$d/runevm" --heap-size %s --restore "$d/../lib/rune/rune-repl.img" -- "$@"\n' \
    "$heap" > "$bindir/rune-repl"
  chmod 755 "$bindir/rune-repl"
  repl=rune-repl
  if [ -e "$root/bin/rune-dap.rbc" ]; then
    copy "$root/bin/rune-dap.rbc" "$libdir/rune-dap.rbc" 644
    printf '#!/bin/sh\nd=$(dirname "$0")\nexec "$d/runevm" "$d/../lib/rune/rune-dap.rbc" --vm "$d/runevm" --image "$d/../lib/rune/rune-repl.img" "$@"\n' \
      > "$bindir/rune-dap"
    chmod 755 "$bindir/rune-dap"
    repl="$repl, rune-dap"
  fi
  if [ -e "$root/bin/rune-kernel.rbc" ]; then
    copy "$root/bin/rune-kernel.rbc" "$libdir/rune-kernel.rbc" 644
    printf '#!/bin/sh\nd=$(dirname "$0")\nexec "$d/runevm" "$d/../lib/rune/rune-kernel.rbc" --vm "$d/runevm" --image "$d/../lib/rune/rune-repl.img" --program "$d/../lib/rune/rune-kernel.rbc" "$@"\n' \
      > "$bindir/rune-kernel"
    chmod 755 "$bindir/rune-kernel"
    repl="$repl, rune-kernel"
  fi
fi

# Runeffi, when built. It reads headers and writes ordinary SML sources;
# no acquisition paths are baked into the installed generator.
if [ -e "$root/bin/runeffi.rbc" ]; then
  copy "$root/bin/runeffi.rbc" "$libdir/runeffi.rbc" 644
  printf '#!/bin/sh\nd=$(dirname "$0")\nexec "$d/runevm" "$d/../lib/rune/runeffi.rbc" "$@"\n' > "$bindir/runeffi"
  chmod 755 "$bindir/runeffi"
fi
for ffi_host in mlton polyml; do
  if [ -e "$root/bin/runeffi-$ffi_host.bin" ]; then
    copy "$root/bin/runeffi-$ffi_host.bin" "$libdir/runeffi-$ffi_host.bin" 755
    printf '#!/bin/sh\nd=$(dirname "$0")\nexec "$d/../lib/rune/runeffi-%s.bin" "$@"\n' "$ffi_host" > "$bindir/runeffi-$ffi_host"
    chmod 755 "$bindir/runeffi-$ffi_host"
  fi
done

# rhc, the Haskell 98 compiler, when it is built (make rhc), with its
# Haskell 98 library and precompiled snapshot.
rhc=""
if [ -e "$root/bin/rhc.rbc" ] && [ -e "$root/share/rhc/haskell98/Prelude.hs" ]; then
  [ -d "$rhclibdir" ] && chmod -R u+w "$rhclibdir"
  rm -rf "$rhclibdir"
  mkdir -p "$rhclibdir"
  copy "$root/bin/rhc.rbc" "$rhclibdir/rhc.rbc" 644
  (cd "$root/share/rhc" && find . ! -path . \( -name '.*' -o -name MLB -o -name __pycache__ -o -name node_modules \) -prune -o -type f ! -name '.*' ! -name '*.rbc' ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
    mkdir -p "$(dirname "$rhclibdir/$f")"
    copy "$root/share/rhc/$f" "$rhclibdir/$f" 644
  done
  if [ -d "$root/bin/rhc.layer" ]; then
    for cfg in "$root/bin/rhc.layer"/*; do
      [ -d "$cfg" ] && [ ! -L "$cfg" ] || continue
      name=${cfg##*/}
      case "$name" in memo|steps|.*) continue ;; esac
      (cd "$cfg" && find . -type f ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
        mkdir -p "$(dirname "$rhclibdir/rhc.layer/$name/$f")"
        copy "$cfg/$f" "$rhclibdir/rhc.layer/$name/$f" 444
      done
    done
  fi
  printf '%s\n' '#!/bin/sh' 'd=$(dirname "$0")' \
    'if [ -d "$d/../lib/rhc/rhc.layer" ]; then' \
    "  exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rhc/rhc.rbc\" --share \"\$d/../lib/rhc\" --snapshot \"\$d/../lib/rhc/rhc.layer\" \"\$@\"" \
    'fi' \
    "exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rhc/rhc.rbc\" --share \"\$d/../lib/rhc\" \"\$@\"" \
    > "$bindir/rhc"
  chmod 755 "$bindir/rhc"
  rhc=rhc
fi

# rprolog, the ISO Prolog + SWI-Prolog extensions compiler, when it is built
# (make rprolog), with its Prolog library, frozen SML support layer, and
# precompiled snapshot.
rprolog=""
if [ -e "$root/bin/rprolog.rbc" ] && [ -e "$root/share/rprolog/iso/boot.pl" ]; then
  [ -d "$rprologlibdir" ] && chmod -R u+w "$rprologlibdir"
  rm -rf "$rprologlibdir"
  mkdir -p "$rprologlibdir"
  copy "$root/bin/rprolog.rbc" "$rprologlibdir/rprolog.rbc" 644
  (cd "$root/share/rprolog" && find . ! -path . \( -name '.*' -o -name MLB -o -name __pycache__ -o -name node_modules \) -prune -o -type f ! -name '.*' ! -name '*.rbc' ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
    mkdir -p "$(dirname "$rprologlibdir/$f")"
    copy "$root/share/rprolog/$f" "$rprologlibdir/$f" 644
  done
  if [ -d "$root/bin/rprolog.support.layer" ]; then
    mkdir -p "$rprologlibdir/rprolog.support.layer"
    for sub in registers stack; do
      if [ -d "$root/bin/rprolog.support.layer/$sub" ]; then
        cp -R "$root/bin/rprolog.support.layer/$sub" "$rprologlibdir/rprolog.support.layer/$sub"
      fi
    done
    find "$rprologlibdir/rprolog.support.layer" -type f \( -name '.*' -o -name '*.tmp-*' \) -exec rm -f {} +
    find "$rprologlibdir/rprolog.support.layer" -type f -exec chmod 444 {} +
  fi
  if [ -d "$root/bin/rprolog.layer" ]; then
    for cfg in "$root/bin/rprolog.layer"/*; do
      [ -d "$cfg" ] && [ ! -L "$cfg" ] || continue
      name=${cfg##*/}
      case "$name" in memo|steps|.*) continue ;; esac
      (cd "$cfg" && find . -type f ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
        mkdir -p "$(dirname "$rprologlibdir/rprolog.layer/$name/$f")"
        copy "$cfg/$f" "$rprologlibdir/rprolog.layer/$name/$f" 444
      done
    done
  fi
  printf '%s\n' '#!/bin/sh' 'd=$(dirname "$0")' \
    'if [ -d "$d/../lib/rprolog/rprolog.layer" ] && [ -d "$d/../lib/rprolog/rprolog.support.layer" ]; then' \
    "  exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rprolog/rprolog.rbc\" --share \"\$d/../lib/rprolog\" --support \"\$d/../lib/rprolog/rprolog.support.layer\" --snapshot \"\$d/../lib/rprolog/rprolog.layer\" \"\$@\"" \
    'fi' \
    'if [ -d "$d/../lib/rprolog/rprolog.support.layer" ]; then' \
    "  exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rprolog/rprolog.rbc\" --share \"\$d/../lib/rprolog\" --support \"\$d/../lib/rprolog/rprolog.support.layer\" \"\$@\"" \
    'fi' \
    "exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rprolog/rprolog.rbc\" --share \"\$d/../lib/rprolog\" \"\$@\"" \
    > "$bindir/rprolog"
  chmod 755 "$bindir/rprolog"
  rprolog=rprolog
fi

# rscheme, the multi-standard Scheme compiler and interpreter, when it is built
# (make rscheme), with its Scheme standard library, frozen SML support and
# eval layers, and precompiled snapshot.
rscheme=""
if [ -e "$root/bin/rscheme.rbc" ] && [ -e "$root/share/rscheme/r7rs/scheme/base.sld" ]; then
  [ -d "$rschemelibdir" ] && chmod -R u+w "$rschemelibdir"
  rm -rf "$rschemelibdir"
  mkdir -p "$rschemelibdir"
  copy "$root/bin/rscheme.rbc" "$rschemelibdir/rscheme.rbc" 644
  (cd "$root/share/rscheme" && find . ! -path . \( -name '.*' -o -name MLB -o -name __pycache__ -o -name node_modules \) -prune -o -type f ! -name '.*' ! -name '*.rbc' ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
    mkdir -p "$(dirname "$rschemelibdir/$f")"
    copy "$root/share/rscheme/$f" "$rschemelibdir/$f" 644
  done
  if [ -d "$root/bin/rscheme.support.layer" ]; then
    mkdir -p "$rschemelibdir/rscheme.support.layer"
    for sub in registers stack; do
      if [ -d "$root/bin/rscheme.support.layer/$sub" ]; then
        cp -R "$root/bin/rscheme.support.layer/$sub" "$rschemelibdir/rscheme.support.layer/$sub"
      fi
    done
    find "$rschemelibdir/rscheme.support.layer" -type f \( -name '.*' -o -name '*.tmp-*' \) -exec rm -f {} +
    for u in "$rschemelibdir/rscheme.support.layer"/*/units; do
      [ -f "$u" ] || continue
      sed 's|.*/||' "$u" > "$u.tmp" && mv "$u.tmp" "$u"
    done
    find "$rschemelibdir/rscheme.support.layer" -type f -exec chmod 444 {} +
  fi
  if [ -d "$root/bin/rscheme.eval.layer" ]; then
    mkdir -p "$rschemelibdir/rscheme.eval.layer"
    for sub in registers stack; do
      if [ -d "$root/bin/rscheme.eval.layer/$sub" ]; then
        cp -R "$root/bin/rscheme.eval.layer/$sub" "$rschemelibdir/rscheme.eval.layer/$sub"
      fi
    done
    find "$rschemelibdir/rscheme.eval.layer" -type f \( -name '.*' -o -name '*.tmp-*' \) -exec rm -f {} +
    find "$rschemelibdir/rscheme.eval.layer" -type f -exec chmod 444 {} +
  fi
  if [ -d "$root/bin/rscheme.layer" ]; then
    for cfg in "$root/bin/rscheme.layer"/*; do
      [ -d "$cfg" ] && [ ! -L "$cfg" ] || continue
      name=${cfg##*/}
      case "$name" in memo|steps|.*) continue ;; esac
      (cd "$cfg" && find . -type f ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
        mkdir -p "$(dirname "$rschemelibdir/rscheme.layer/$name/$f")"
        copy "$cfg/$f" "$rschemelibdir/rscheme.layer/$name/$f" 444
      done
    done
  fi
  printf '%s\n' '#!/bin/sh' 'd=$(dirname "$0")' \
    'run_rscheme() {' \
    "  exec \"\$d/runevm\" --heap-size $heap \"\$d/../lib/rscheme/rscheme.rbc\" --share \"\$d/../lib/rscheme\" \"\$@\"" \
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
  rscheme=rscheme
fi

# rlisp, the Common Lisp compiler and interpreter, when it is built (make rlisp),
# with its Common Lisp library, frozen SML support, eval, stdlib, and snapshot layers.
rlisp=""
if [ -e "$root/bin/rlisp.rbc" ] && [ -e "$root/share/rlisp/ansi/boot.lisp" ]; then
  [ -d "$rlisplibdir" ] && chmod -R u+w "$rlisplibdir"
  rm -rf "$rlisplibdir"
  mkdir -p "$rlisplibdir"
  copy "$root/bin/rlisp.rbc" "$rlisplibdir/rlisp.rbc" 644
  (cd "$root/share/rlisp" && find . ! -path . \( -name '.*' -o -name MLB -o -name __pycache__ -o -name node_modules \) -prune -o -type f ! -name '.*' ! -name '*.rbc' ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
    mkdir -p "$(dirname "$rlisplibdir/$f")"
    copy "$root/share/rlisp/$f" "$rlisplibdir/$f" 644
  done
  if [ -d "$root/bin/rlisp.support.layer" ]; then
    mkdir -p "$rlisplibdir/rlisp.support.layer"
    for sub in registers stack; do
      if [ -d "$root/bin/rlisp.support.layer/$sub" ]; then
        cp -R "$root/bin/rlisp.support.layer/$sub" "$rlisplibdir/rlisp.support.layer/$sub"
      fi
    done
    find "$rlisplibdir/rlisp.support.layer" -type f \( -name '.*' -o -name '*.tmp-*' \) -exec rm -f {} +
    for u in "$rlisplibdir/rlisp.support.layer"/*/units; do
      [ -f "$u" ] || continue
      sed 's|.*/||' "$u" > "$u.tmp" && mv "$u.tmp" "$u"
    done
    find "$rlisplibdir/rlisp.support.layer" -type f -exec chmod 444 {} +
  fi
  if [ -d "$root/bin/rlisp.eval.layer" ]; then
    mkdir -p "$rlisplibdir/rlisp.eval.layer"
    for sub in registers stack; do
      if [ -d "$root/bin/rlisp.eval.layer/$sub" ]; then
        cp -R "$root/bin/rlisp.eval.layer/$sub" "$rlisplibdir/rlisp.eval.layer/$sub"
      fi
    done
    find "$rlisplibdir/rlisp.eval.layer" -type f \( -name '.*' -o -name '*.tmp-*' \) -exec rm -f {} +
    for u in "$rlisplibdir/rlisp.eval.layer"/*/units; do
      [ -f "$u" ] || continue
      sed 's|.*/||' "$u" > "$u.tmp" && mv "$u.tmp" "$u"
    done
    find "$rlisplibdir/rlisp.eval.layer" -type f -exec chmod 444 {} +
  fi
  if [ -d "$root/bin/rlisp.stdlib.layer" ]; then
    mkdir -p "$rlisplibdir/rlisp.stdlib.layer"
    (cd "$root/bin/rlisp.stdlib.layer" && find . ! -path . -name '.*' -prune -o -type f ! -name '.*' ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
      mkdir -p "$(dirname "$rlisplibdir/rlisp.stdlib.layer/$f")"
      copy "$root/bin/rlisp.stdlib.layer/$f" "$rlisplibdir/rlisp.stdlib.layer/$f" 444
    done
    for u in "$rlisplibdir/rlisp.stdlib.layer"/*/units; do
      [ -f "$u" ] || continue
      chmod u+w "$u"
      sed 's|.*/||' "$u" > "$u.tmp" && mv "$u.tmp" "$u"
      chmod 444 "$u"
    done
  fi
  if [ -d "$root/bin/rlisp.layer" ]; then
    for cfg in "$root/bin/rlisp.layer"/*; do
      [ -d "$cfg" ] && [ ! -L "$cfg" ] || continue
      name=${cfg##*/}
      case "$name" in memo|steps|.*) continue ;; esac
      (cd "$cfg" && find . -type f ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
        mkdir -p "$(dirname "$rlisplibdir/rlisp.layer/$name/$f")"
        copy "$cfg/$f" "$rlisplibdir/rlisp.layer/$name/$f" 444
      done
    done
  fi
  printf '%s\n' '#!/bin/sh' 'd=$(dirname "$0")' \
    'l="$d/../lib/rlisp"' \
    '[ -d "$l/rlisp.layer" ] && set -- --snapshot "$l/rlisp.layer" "$@"' \
    '[ -d "$l/rlisp.stdlib.layer" ] && set -- --stdlib "$l/rlisp.stdlib.layer" "$@"' \
    '[ -d "$l/rlisp.eval.layer" ] && set -- --eval-support "$l/rlisp.eval.layer" "$@"' \
    '[ -d "$l/rlisp.support.layer" ] && set -- --support "$l/rlisp.support.layer" "$@"' \
    "exec \"\$d/runevm\" --heap-size $heap \"\$l/rlisp.rbc\" --share \"\$l\" \"\$@\"" \
    > "$bindir/rlisp"
  chmod 755 "$bindir/rlisp"
  rlisp=rlisp
fi

# runedoc, when it is built (Rune-only).
doc=""
if [ -e "$root/bin/runedoc.rbc" ]; then
  copy "$root/bin/runedoc.rbc" "$libdir/runedoc.rbc" 644
  printf '#!/bin/sh\nd=$(dirname "$0")\nexec "$d/runevm" --heap-size %s "$d/../lib/rune/runedoc.rbc" --lib "$d/../lib/rune" "$@"\n' \
    "$heap" > "$bindir/runedoc"
  chmod 755 "$bindir/runedoc"
  doc=runedoc
fi

# runeopt, when it is built and so is its runtime: the same kind of build as
# rune, told where the runtime is installed.
opt=""
if [ -e "$root/build/librune.a" ] && [ -e "$root/build/rune-offsets.s" ]; then
  if [ -z "$host" ]; then
    if [ -e "$root/bin/runeopt.rbc" ]; then
      copy "$root/bin/runeopt.rbc" "$libdir/runeopt.rbc" 644
      printf '#!/bin/sh\nd=$(dirname "$0")\nexec "$d/runevm" --heap-size %s "$d/../lib/rune/runeopt.rbc" --runtime "$d/../lib/rune/runtime" "$@"\n' \
        "$heap" > "$bindir/runeopt"
      chmod 755 "$bindir/runeopt"
      opt=runeopt
    fi
  elif sml_for_host "$host" > /dev/null; then
    found=0
    for h in "$root"/bin/runeopt-"$host".heap.*; do
      if [ -e "$h" ]; then copy "$h" "$libdir/${h##*/}" 644; found=1; fi
    done
    if [ "$found" = 1 ]; then
      printf '#!/bin/sh\nd=$(dirname "$0")\nexec "%s" @SMLload="$d/../lib/rune/runeopt-%s.heap" --runtime "$d/../lib/rune/runtime" "$@"\n' \
        "$(sml_for_host "$host")" "$host" > "$bindir/runeopt-$host"
      opt=runeopt-$host
    fi
  elif [ -e "$root/bin/runeopt-$host.bin" ]; then
    copy "$root/bin/runeopt-$host.bin" "$libdir/runeopt-$host.bin" 755
    printf '#!/bin/sh\nd=$(dirname "$0")\nexec "$d/../lib/rune/runeopt-%s.bin" --runtime "$d/../lib/rune/runtime" "$@"\n' \
      "$host" > "$bindir/runeopt-$host"
    opt=runeopt-$host
  fi
  if [ -n "$host" ] && [ -n "$opt" ]; then
    chmod 755 "$bindir/$opt"
    ln -sfn "$opt" "$bindir/runeopt"
  fi
  if [ -n "$opt" ]; then
    mkdir -p "$libdir/runtime"
    copy "$root/build/librune.a" "$libdir/runtime/librune.a" 644
    copy "$root/build/rune-offsets.s" "$libdir/runtime/rune-offsets.s" 644
    if [ -f "$libdir/rebuild/native-foreign-libs" ]; then
      copy "$libdir/rebuild/libffi/lib/libffi.a" "$libdir/runtime/libffi.a" 644
      copy "$libdir/rebuild/native-foreign-libs" "$libdir/runtime/foreign-libs" 644
    elif [ -e "$root/build/foreign-libs" ]; then
      copy "$root/build/foreign-libs" "$libdir/runtime/foreign-libs" 644
    fi
  fi
fi

# every library: lib/basis and each directory of lib with a library.build, such
# as lib/test/property (docs/plans/quickcheck.md, D1), under the same name: its
# build files and its sources, which may be in a subdirectory
# (lib/test/property/basis/sized/int8.sml), and its README. Its index is
# derived from them where it is compiled (docs/build.md), so no list says which
for build in $(cd "$root/lib" && find . ! -path . \( -name '.*' -o -name MLB -o -name __pycache__ -o -name node_modules \) -prune -o -name library.build -print | sort); do
  l=$(dirname "$build" | sed 's|^\./||')
  (cd "$root/lib/$l" && find . ! -path . \( -name '.*' -o -name MLB -o -name __pycache__ -o -name node_modules \) -prune -o -type f \( -name '*.sml' -o -name '*.build' \) ! -name '.*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
    mkdir -p "$(dirname "$libdir/$l/$f")"
    copy "$root/lib/$l/$f" "$libdir/$l/$f" 644
  done
  # what runedoc reads besides the sources: the overview
  for f in README.md; do
    if [ -e "$root/lib/$l/$f" ]; then copy "$root/lib/$l/$f" "$libdir/$l/$f" 644; fi
  done
done
# and never success with no Basis Library: the rune installed would compile
# nothing (the build-system roadmap's H2)
if [ ! -e "$libdir/basis/library.build" ] || [ -z "$(find "$libdir/basis" -name '*.sml' | head -1)" ]; then
  echo "install.sh: no Basis Library was installed in $libdir/basis" >&2
  exit 1
fi

# The generated FFI sets also carry current/API pointers, .build files, C
# shims and declaration provenance, which are no library's sources.
for generated in ffi/sdl ffi/win32/generated; do
  if [ -d "$root/lib/$generated" ]; then
    rm -rf "$libdir/$generated"
    (cd "$root/lib/$generated" && find . ! -path . \( -name '.*' -o -name MLB -o -name __pycache__ -o -name node_modules \) -prune -o -type f ! -name '.*' ! -name '*.rbc' ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
      mkdir -p "$(dirname "$libdir/$generated/$f")"
      copy "$root/lib/$generated/$f" "$libdir/$generated/$f" 644
    done
  fi
done

# Original headers, target profiles, sidecars and implementation-selection build
# entrypoints accompany runeffi. Generated/native resources remain application
# dependencies and are never opened by installing the library sources.
if [ -e "$root/bin/runeffi.rbc" ]; then
  rm -rf "$libdir/ffi-assets"
  (cd "$root/ffi" && find . ! -path . \( -name '.*' -o -name MLB -o -name __pycache__ -o -name node_modules \) -prune -o -type f ! -name '.*' ! -name '*.rbc' ! -name '*.tmp-*' -print | sed 's|^\./||' | sort) | while IFS= read -r f; do
    mkdir -p "$(dirname "$libdir/ffi-assets/$f")"
    copy "$root/ffi/$f" "$libdir/ffi-assets/$f" 644
  done
fi

manpage rune
copy "$root/share/man/runevm-stack.1" "$mandir/runevm-stack.1" 644
manpage runevm
copy "$root/share/completions/rune.bash" "$bashdir/rune" 644
copy "$root/share/completions/_rune" "$zshdir/_rune" 644
copy "$root/share/completions/_runevm" "$zshdir/_runevm" 644
if [ -n "$doc" ]; then
  manpage runedoc
  copy "$root/share/completions/runedoc.bash" "$bashdir/runedoc" 644
  copy "$root/share/completions/_runedoc" "$zshdir/_runedoc" 644
fi
if [ -n "$opt" ]; then
  manpage runeopt
  copy "$root/share/completions/runeopt.bash" "$bashdir/runeopt" 644
  copy "$root/share/completions/_runeopt" "$zshdir/_runeopt" 644
fi

echo "installed $installed${doc:+, runedoc}${opt:+, runeopt}${rhc:+, rhc}${rprolog:+, rprolog}${rscheme:+, rscheme}${rlisp:+, rlisp}${repl:+, $repl}, runevm and runevm-stack in $prefix/bin, the basis library in $prefix/lib/rune"
if sml=$(sml_for_host "$host"); then
  echo "note: rune-$host runs with $sml"
fi

case ":${PATH:-}:" in
  *":$prefix/bin:"*) ;;
  *) [ -n "$destdir" ] || echo "note: $prefix/bin is not on your PATH" ;;
esac
