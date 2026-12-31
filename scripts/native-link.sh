#!/bin/sh
# native-link.sh CC ARCHIVE LIBS...: what a native executable is linked with
# beside the runtime's archive (rune --native -o PROG; docs/native.md,
# Native executables), written once at build time as build/native-link.txt,
# so that the compiler links one with lib/link from the archive and this
# table alone: it runs no C compiler, assembler or linker, and reads no
# start file, shared object or linker script.
#
# The runtime's ARCHIVE (build/librunevm.a, which has its own entry point,
# runtime/native/start.c) is linked here with an empty program, the shared
# libraries among LIBS (GMP's, -lm and libffi's, as the VM is linked: a
# -lNAME, a file or a -LDIR), the C library and the dynamic loader, which has
# a symbol or two of its own (AArch64's __stack_chk_guard, of code that gcc
# compiles with -fstack-protector-strong, as Ubuntu's does unasked), and
# nothing else of the C compiler's: no start files, no libc_nonshared.a, no
# libgcc. What that link
# bound is the table, a line each (ELF_LINK's table, lib/link):
#   interp PATH                    the dynamic loader of the machine's Linux
#                                  with glibc (its psABI's path)
#   needed SONAME                  a library the executable needs, in order
#   func NAME [SONAME VERSION]     a function the runtime imports, and data
#   data NAME [SONAME VERSION]     likewise, with the version of it that was
#                                  bound where its library has versions
#   digest DIGEST                  the archive's, for the build-id of what is
#                                  linked with it
# A symbol that no shared library defines stops the build here, not a
# user's link.
#
# native-link.sh --static CC LIBS...: the libraries among LIBS that are
# archives, or of which there is an archive alone, a line each: the runtime's
# archive takes their members in (Makefile).
#
# CC is a command with its options, as in the Makefile: a cross compiler is
# clang with its target and where its files are.
# shellcheck disable=SC2086
set -eu
LC_ALL=C; export LC_ALL

static=0
if [ "$1" = --static ]; then static=1; shift; fi
cc=$1; shift
if [ "$static" = 0 ]; then archive=$1; shift; fi

dirs=
for l in "$@"; do case "$l" in -L*) dirs="$dirs $l" ;; esac; done

# archive_of -lNAME: its archive, where there is no shared library
archive_of() {
  n=${1#-l}
  for d in $dirs; do
    [ ! -e "${d#-L}/lib$n.so" ] || return 0
    [ ! -e "${d#-L}/lib$n.a" ] || { echo "${d#-L}/lib$n.a"; return 0; }
  done
  # (what the compiler does not find it gives back as it was asked for)
  case "$($cc "-print-file-name=lib$n.so")" in */*) return 0 ;; esac
  f=$($cc "-print-file-name=lib$n.a")
  case "$f" in
    */*) echo "$f" ;;
    *) echo "native-link.sh: no library $1" >&2; exit 1 ;;
  esac
}

shared=
for l in "$@"; do
  case "$l" in
    -L*|-pthread) ;;   # (threads are in glibc's libc)
    -l*)
      a=$(archive_of "$l")
      if [ -z "$a" ]; then shared="$shared $l"; elif [ "$static" = 1 ]; then echo "$a"; fi ;;
    -*) echo "native-link.sh: an option the link has no place for: $l" >&2; exit 1 ;;
    *.a) if [ "$static" = 1 ]; then echo "$l"; fi ;;
    *) shared="$shared $l" ;;
  esac
done
if [ "$static" = 1 ]; then exit 0; fi

libc=$($cc -print-file-name=libc.so.6)
case "$libc" in */*) ;; *) echo "native-link.sh: no libc.so.6: native executables are for glibc" >&2; exit 1 ;; esac
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
echo 'const char rune_program[16] = { 0 };' > "$t/program.c"
$cc -c -o "$t/program.o" "$t/program.c"
machine=$(readelf -W -h "$t/program.o" | sed -n 's/^ *Machine: *//p')
case "$machine" in
  *X86-64) interp=/lib64/ld-linux-x86-64.so.2 ;;
  AArch64) interp=/lib/ld-linux-aarch64.so.1 ;;
  *) echo "native-link.sh: native executables are not made for $machine" >&2; exit 1 ;;
esac
loader=$($cc "-print-file-name=${interp##*/}")
case "$loader" in */*) ;; *) loader=; [ ! -e "$interp" ] || loader=$interp ;; esac
# as lib/link does it: nothing of a shared library's copied into the
# executable, no word of its code left to the loader. (What the libraries
# lack of each other is no concern of this link's.) The C library comes
# first: the loader binds every import as the program starts, and looks for
# each in the libraries in their order: behind the three others, the C
# library's, four in five of them, cost a program that prints a line one
# instruction in forty.
# shellcheck disable=SC2086
$cc -nostdlib -Wl,-e,_start -Wl,--as-needed -Wl,--allow-shlib-undefined -Wl,-z,nocopyreloc -Wl,-z,text \
  -o "$t/probe" "$t/program.o" "$archive" $dirs "$libc" $shared $loader || {
    echo "native-link.sh: the runtime does not link by itself (a library that is an archive has to be" \
         "position-independent: GMP is with --with-pic)" >&2
    exit 1; }
readelf -W -d "$t/probe" > "$t/dynamic"
readelf -W -V "$t/probe" > "$t/versions"
readelf -W --dyn-syms "$t/probe" > "$t/symbols"

echo "# what lib/link links a native executable with (scripts/native-link.sh; docs/native.md)"
echo "interp $interp"
sed -n 's/.*(NEEDED).*\[\(.*\)\].*/needed \1/p' "$t/dynamic"
# .gnu.version_r: "Version: 1  File: libc.so.6  Cnt: 9", and of each version
# "Name: GLIBC_2.4  Flags: none  Version: 5", whose number a symbol gives
# after its name: "abort@GLIBC_2.2.5 (2)"
awk '
  FILENAME == ARGV[1] {
    for (i = 1; i < NF; i++) {
      if ($i == "File:") file = $(i + 1)
      if ($i == "Name:") name = $(i + 1)
      if ($i == "Version:" && name != "") { of[$(i + 1)] = file " " name; name = "" }
    }
    next
  }
  $7 == "UND" && $8 != "" {
    kind = $4 == "OBJECT" ? "data" : "func"
    at = index($8, "@")
    sym = at ? substr($8, 1, at - 1) : $8
    v = ""
    if (at) {
      n = $9; gsub(/[()]/, "", n)
      if (!(n in of)) { print "native-link.sh: no version " n " of " sym > "/dev/stderr"; exit 1 }
      v = " " of[n]
    }
    print kind " " sym v
  }' "$t/versions" "$t/symbols" | sort -k2 > "$t/imports"
twice=$(awk '{ print $2 }' "$t/imports" | uniq -d)
[ -z "$twice" ] || { echo "native-link.sh: more than one version of" $twice >&2; exit 1; }
[ -s "$t/imports" ] || { echo "native-link.sh: the runtime imports nothing: readelf's output not understood" >&2; exit 1; }
cat "$t/imports"
echo "digest $(cksum < "$archive" | tr ' ' '-')"
