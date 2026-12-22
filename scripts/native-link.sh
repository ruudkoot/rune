#!/bin/sh
# native-link.sh CC LIBS...: what a native executable is linked with
# (rune --native -o PROG; docs/native.md, Native executables), written once
# at build time as build/native-link.txt, so that the compiler links one
# with lib/link and runs no C compiler, assembler or linker.
#
# What the C compiler CC would link a program of the runtime with: its
# start files, the program's object (@PROGRAM@), the runtime's archive
# (@RUNTIME@/, the directory the description is in), the libraries LIBS
# (GMP's, -lm and libffi's, as the VM is linked: a -lNAME, a file or a
# -LDIR), the C library and libgcc, in that order, with the directories a
# -lNAME is found in, LIBS' and CC's, each once, and the dynamic loader of
# x86-64 Linux with glibc (the psABI's path).
#   interp PATH   the dynamic loader
#   dir DIR       a directory a -lNAME is looked for in, in order
#   input X       a path, a -lNAME, @PROGRAM@ or @RUNTIME@/NAME, in order
set -eu
cc=$1; shift
# a file as an input, by its whole path
file() {
  [ -e "$1" ] || { echo "native-link.sh: no file $1" >&2; exit 1; }
  d=$(cd "$(dirname "$1")" && pwd -P)
  echo "input $d/$(basename "$1")"
}
echo "# what lib/link links a native executable with (scripts/native-link.sh; docs/native.md)"
echo "interp /lib64/ld-linux-x86-64.so.2"
seen=' '
for d in $(for l in "$@"; do case "$l" in -L*) echo "${l#-L}" ;; esac; done) \
         $("$cc" -print-search-dirs | sed -n 's/^libraries: =//p' | tr ':' ' '); do
  [ -d "$d" ] || continue
  d=$(cd "$d" && pwd -P)
  case "$seen" in *" $d "*) ;; *) seen="$seen$d "; echo "dir $d" ;; esac
done
file "$("$cc" -print-file-name=Scrt1.o)"
file "$("$cc" -print-file-name=crti.o)"
echo "input @PROGRAM@"
echo "input @RUNTIME@/librunevm.a"
for l in "$@"; do
  case "$l" in
    -L*|-pthread) ;;   # (threads are in glibc's libc)
    -l*) echo "input $l" ;;
    -*) echo "native-link.sh: lib/link has no option $l" >&2; exit 1 ;;
    *) file "$l" ;;
  esac
done
echo "input -lc"
file "$("$cc" -print-libgcc-file-name)"
file "$("$cc" -print-file-name=crtn.o)"
