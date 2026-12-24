#!/bin/sh
# native-link-windows.sh CC ARCHIVE LIBS...: what a native executable for
# Windows is linked with (rune --native=x86_64-windows -o PROG;
# docs/native.md, Native executables), made once, when the runtime is
# built, so that the compiler links one with lib/link from two files alone:
# it runs no C compiler, assembler or linker, and reads no start file or
# import library.
#
# ARCHIVE (build/x86_64-windows/librunevm.a) holds the runtime's objects,
# compiled by CC, mingw-w64's compiler. It is linked here with an empty
# program, LIBS (GMP's and libffi's, Windows' import libraries) and what CC adds by itself, and
# what that link took of theirs but the imports goes into it, without debug
# information: the start file, the members of the C runtime's libraries and
# of libgcc. What it imports is the table, on the standard output, a line
# each (PE_LINK's table, lib/link):
#   entry NAME                 where the executable begins
#   import NAME DLL [EXPORT]   a function the runtime has of a DLL, and data
#   data NAME DLL [EXPORT]     likewise, with the DLL's own name for it where
#                              that is another
#   digest DIGEST              the archive's
# A symbol that no library has stops the build here, not a user's link.
set -eu
LC_ALL=C; export LC_ALL

cc=$1; archive=$2; shift 2
tool() { echo "${cc%gcc}$1"; }
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
echo 'const char rune_program[72] = { 0 };' > "$t/program.c"
"$cc" -c -o "$t/program.o" "$t/program.c"
# (--trace twice: each file, and each member as "(ARCHIVE)MEMBER")
"$cc" -o "$t/probe.exe" "$t/program.o" "$archive" "$@" -Wl,--trace -Wl,--trace > "$t/trace" || {
  cat "$t/trace" >&2
  echo "native-link-windows.sh: the runtime does not link by itself" >&2
  exit 1; }

# the start files, then the members, each under a name of its own; one with
# pieces of the import tables (.idata) is an import's
mkdir "$t/m"
n=100
while read -r f; do
  case "$f" in
    "($archive)"*|"$archive"|"$t"/*|*.a|*.dll) continue ;;
    "("*")"*)
      a=${f#(}; member=${a##*)}; a=${a%)*}
      o="$t/m/$n-$member"
      "$(tool ar)" p "$a" "$member" > "$o"
      if "$(tool objdump)" -h "$o" | grep -q '\.idata\$'; then rm "$o"; fi ;;
    *.o)
      cp "$f" "$t/m/$n-$(basename "$f")" ;;
    *) echo "native-link-windows.sh: not understood in the linker's trace: $f" >&2; exit 1 ;;
  esac
  n=$((n + 1))
done < "$t/trace"
"$(tool strip)" --strip-debug "$t"/m/*
# (rcs D: no times, so that the same runtime is the same archive)
"$(tool ar)" rcsD "$archive" "$t"/m/*

# The symbols of the probe's import slots, by address, and the tables, which
# say of each slot the DLL and its name there: the K-th function of a DLL has
# the K-th slot from the DLL's first.
"$(tool nm)" "$t/probe.exe" > "$t/symbols"
"$(tool objdump)" -p "$t/probe.exe" > "$t/tables"
echo "# what lib/link links a native executable for Windows with (scripts/native-link-windows.sh; docs/native.md)"
echo "entry mainCRTStartup"
awk '
  # the number of a hexadecimal word, its last eight digits
  function hex(s,   i, n) {
    n = 0; s = tolower(substr(s, length(s) - 7))
    for (i = 1; i <= length(s); i++) n = n * 16 + index("0123456789abcdef", substr(s, i, 1)) - 1
    return n
  }
  FILENAME == ARGV[1] {
    if ($1 == "ImageBase") base = hex($2)
    else if (tables && NF == 6 && length($1) == 8 && $6 ~ /^[0-9a-f]+$/) slot = hex($6)
    else if ($1 == "The" && $2 == "Import" && $3 == "Tables") tables = 1
    else if ($1 == "DLL" && $2 == "Name:") { dll = $3; rows = 1 }
    else if (rows && $1 == "vma:") next
    else if (rows && NF >= 3) { of[slot] = dll " " $3; slot += 8 }
    else if (NF == 0) rows = 0
    else if ($1 == "The" && $2 != "Import") tables = 0
    next
  }
  $2 == "T" { code[$3] = 1 }
  $3 ~ /^__imp_/ {
    at = hex($1) - base; if (at < 0) at += 4294967296
    if (at in of) names[substr($3, 7)] = of[at]
  }
  $3 == "__RUNTIME_PSEUDO_RELOC_LIST__" { from = $1 }
  $3 == "__RUNTIME_PSEUDO_RELOC_LIST_END__" { to = $1 }
  END {
    if (from != to) { print "native-link-windows.sh: the runtime reaches the data of a DLL directly (a pseudo-relocation)" > "/dev/stderr"; exit 1 }
    for (name in names) {
      split(names[name], d, " ")
      print (name in code ? "import " : "data ") name " " d[1] (d[2] == name ? "" : " " d[2])
    }
  }' "$t/tables" "$t/symbols" | sort -k2 > "$t/imports"
[ -s "$t/imports" ] || { echo "native-link-windows.sh: the runtime imports nothing: objdump's output not understood" >&2; exit 1; }
cat "$t/imports"
echo "digest $(cksum < "$archive" | tr ' ' '-')"
