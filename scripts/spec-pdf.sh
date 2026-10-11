#!/bin/sh
# scripts/spec-pdf.sh -- build the PDF of a document the runespec document
# backend produced (make spec-pdf; docs/plans/specification.md M8, D9).
#
#   scripts/spec-pdf.sh [--book-sources DIR] [--out DIR] FILE.tex ...
#
# For each FILE.tex: latexmk -pdf with spec/doc and the book's sources on
# TEXINPUTS and \BookSources defined on the command line, so that mac.tex,
# the book's macro file, is read by path from the sources (CC BY-NC-SA 3.0;
# spec/doc/README.md: never copied into the tree).  The auxiliary files go
# under --out (default tests/out/spec/pdf), the PDF is copied next to
# FILE.tex (spec/generated/doc/spec.pdf for make spec-pdf; git-ignored).
# Prints the page count (pdfinfo, where installed) and the build time.
# Skips with a message (exit 0) when latexmk or pdflatex is not installed
# or the sources are not at the given path, as make check-spec requires of
# an optional tool.  The sources: --book-sources DIR, else
# $RUNESPEC_BOOK_SOURCES, else $HOME/The-Definition-of-Standard-ML-Revised.
# Runs under `ulimit -v 2000000; nice -n 19 timeout 600'.
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
book=${RUNESPEC_BOOK_SOURCES:-$HOME/The-Definition-of-Standard-ML-Revised}
out=$root/tests/out/spec/pdf
files=""
while [ $# -gt 0 ]; do
  case "$1" in
    --book-sources) book=$2; shift 2 ;;
    --out) out=$2; shift 2 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) files="$files $1"; shift ;;
  esac
done
[ -n "$files" ] || { echo "usage: $0 [--book-sources DIR] [--out DIR] FILE.tex ..." >&2; exit 2; }
for tool in latexmk pdflatex; do
  command -v "$tool" >/dev/null 2>&1 || { echo "spec-pdf: skipped ($tool is not installed)"; exit 0; }
done
if [ ! -r "$book/mac.tex" ]; then
  echo "spec-pdf: skipped (the book's sources are not at $book: mac.tex is needed; set --book-sources or RUNESPEC_BOOK_SOURCES)"
  exit 0
fi
mkdir -p "$out" || exit 2
out=$(cd "$out" && pwd)
book=$(cd "$book" && pwd)
run() { ( ulimit -v 2000000; nice -n 19 timeout 600 "$@" ); }
status=0
for f in $files; do
  case "$f" in /*) abs=$f ;; *) abs=$(pwd)/$f ;; esac
  [ -r "$abs" ] || { echo "spec-pdf: $f not found"; status=1; continue; }
  name=$(basename "$abs" .tex)
  dir=$(dirname "$abs")
  log=$out/$name.build.log
  start=$(date +%s)
  if ! ( cd "$out" && TEXINPUTS="$root/spec/doc:$book:" \
         run latexmk -pdf -interaction=nonstopmode -halt-on-error -output-directory="$out" \
           -pdflatex="pdflatex -jobname=%R %O \"\\def\\BookSources{$book}\\input{%S}\"" \
           "$abs" ) > "$log" 2>&1; then
    echo "spec-pdf: $name: build failed (see $log)"; status=1; continue
  fi
  end=$(date +%s)
  cp "$out/$name.pdf" "$dir/$name.pdf" || { status=1; continue; }
  pages=""
  if command -v pdfinfo >/dev/null 2>&1; then pages=$(pdfinfo "$dir/$name.pdf" 2>/dev/null | awk '/^Pages:/ { print $2 }'); fi
  echo "spec-pdf: wrote $dir/$name.pdf${pages:+ ($pages pages)} in $((end - start)) s"
done
exit $status
