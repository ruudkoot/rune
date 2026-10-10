#!/bin/sh
# scripts/spec-doc-check.sh -- check a LaTeX document the runespec document
# backend produced against the book (M8's Done-when: at least 95% of rules
# 1-189 match the book's normalised text).
#
#   scripts/spec-doc-check.sh [--book-sources DIR] [--threshold N] [--out DIR] FILE.tex ...
#
# For each FILE.tex: builds it with latexmk -pdf (TEXINPUTS: spec/doc and
# the book's sources, so \input{preamble}, \input{own} and \input{mac}
# resolve; \SpecDocCheck is defined so that own.tex drops the readings'
# notes), extracts the text with pdftotext -layout, and compares, rule by
# rule, the text of every rule the page sets with the text of the same
# rule number in the book's root.pdf.  The normaliser (awk, below) takes
# pdftotext -layout output and isolates each rule by its number `(n)',
# which sits alone on a line at the fraction bar: the indented lines just
# above it are the premises, the line just below (two when the first ends
# with the arrow) the conclusion; whitespace is ignored (diff -w).
#
# Prints `spec-doc: N of M rules match' and the mismatches; exits 0 when
# the ratio is at least the threshold (default 95), 1 otherwise.  Skips
# with a message (exit 0) when latexmk, pdftotext or the sources are
# absent.  The sources: --book-sources DIR, else $RUNESPEC_BOOK_SOURCES,
# else $HOME/The-Definition-of-Standard-ML-Revised.  Output under --out
# (default tests/out/spec/doc).  Runs under `ulimit -v 2000000; nice -n
# 19 timeout 300'.
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
book=${RUNESPEC_BOOK_SOURCES:-$HOME/The-Definition-of-Standard-ML-Revised}
threshold=95
out=$root/tests/out/spec/doc
files=""
while [ $# -gt 0 ]; do
  case "$1" in
    --book-sources) book=$2; shift 2 ;;
    --threshold) threshold=$2; shift 2 ;;
    --out) out=$2; shift 2 ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    *) files="$files $1"; shift ;;
  esac
done
[ -n "$files" ] || { echo "usage: $0 [--book-sources DIR] [--threshold N] [--out DIR] FILE.tex ..." >&2; exit 2; }
for tool in latexmk pdflatex pdftotext awk; do
  command -v "$tool" >/dev/null 2>&1 || { echo "spec-doc: skipped ($tool is not installed)"; exit 0; }
done
if [ ! -r "$book/mac.tex" ] || [ ! -r "$book/root.pdf" ]; then
  echo "spec-doc: skipped (the book's sources are not at $book: mac.tex and root.pdf are needed; set --book-sources or RUNESPEC_BOOK_SOURCES)"
  exit 0
fi
mkdir -p "$out" || exit 2
out=$(cd "$out" && pwd)
book=$(cd "$book" && pwd)
run() { ( ulimit -v 2000000; nice -n 19 timeout 300 "$@" ); }

# The normaliser: pdftotext -layout output -> one line per rule:  n<TAB>premises | conclusion
# The number `(n)' of a rule sits at the fraction bar, alone on a line between
# the premises (the indented lines above, down to a blank line, a heading or
# the previous rule's conclusion) and the conclusion (the line below; two when
# the first ends with the arrow: the broken conclusions of rules 27-30, 81-83,
# 86, 182).  When the display is too wide for the number beside it, LaTeX
# sets the number on a line below the conclusion (rules 15, 19, 64, 117, 128,
# 178, 189 in the book): a display line reaching the number's columns tells
# that case, and the conclusion is then the line above the number; such a
# line may start at column 1.  Lines of superscript fragments that pdftotext
# sets apart (primes, `(1)') are passed over; the markers must increase (the
# book's are 1-189 in order; a page of the backend may set any of them).
# Whitespace is ignored in the comparison (diff -w).
normalise() {
  awk '
  function width(s) { sub(/[ \t]+$/, "", s); return length(s) }
  { line = $0; sub(/\f/, "", line); L[NR] = line
    frag = line; gsub(/\342\200\262|\([0-9k]\)|[ \t]/, "", frag)
    if (line ~ /^[ \t]*$/) cls[NR] = "blank"
    else if (line ~ /^[ \t]{8,}.*\([0-9]+\)[ \t]*$/ && line !~ /[A-Za-z]\([0-9]+\)[ \t]*$/) {
      t = line; sub(/^.*\(/, "", t); sub(/\).*$/, "", t); n = t + 0
      if (n > lastm) { lastm = n; cls[NR] = "marker"; num[NR] = n
        t = line; sub(/[ \t]*\([0-9]+\)[ \t]*$/, "", t); pre[NR] = t
        t = line; sub(/\([0-9]+\)[ \t]*$/, "", t); mcol[NR] = length(t) + 1 }
      else cls[NR] = (frag == "" ? "skip" : "indent") }
    else if (frag == "" && line ~ /\342\200\262|\(/) cls[NR] = "skip"
    else if (line ~ /^[^ \t]/) cls[NR] = (line ~ /^[A-Za-z][A-Za-z -]*[ \t]{3,}[^ \t]/ || line ~ /^Comments?:/) ? "head" : "col1"
    else cls[NR] = "indent" }
  function text(s) { gsub(/[ \t]+/, " ", s); sub(/^ /, "", s); sub(/ $/, "", s); return s }
  END {
    endc = 0
    for (i = 1; i <= NR; i++) {
      if (cls[i] != "marker") continue
      n = num[i]
      # the display lines just above: indented lines and wide column-1 lines, past the fragments
      k = i - 1
      while (k > endc && (cls[k] == "indent" || cls[k] == "skip" || (cls[k] == "col1" && width(L[k]) >= mcol[i] - 1))) k--
      first = k + 1
      wide = 0
      for (k = first; k < i; k++) if (cls[k] != "skip" && width(L[k]) >= mcol[i] - 1) wide = 1
      if (pre[i] != "") {                       # the number beside the conclusion itself
        concl = text(pre[i]); pl = i - 1; endc = i }
      else if (wide && first < i) {             # the number below the display
        pl = i - 1; while (pl >= first && cls[pl] == "skip") pl--
        concl = text(L[pl]); endc = i; pl--
        while (pl >= first && cls[pl] == "skip") pl--
        if (pl >= first && L[pl] ~ /\342\207\222 *$/) { concl = text(L[pl]) " " concl; pl-- } }
      else {                                    # the number at the bar
        pl = i - 1; concl = ""; j = i + 1
        while (cls[j] == "blank" || cls[j] == "skip") j++
        if (cls[j] == "indent") { concl = text(L[j]); endc = j
          if (concl ~ /\342\207\222 *$/ && cls[j + 1] == "indent") { concl = concl " " text(L[j + 1]); endc = j + 1 } }
        else endc = i }
      prem = ""
      for (k = first; k <= pl; k++) if (cls[k] != "skip") prem = prem (prem == "" ? "" : " ") text(L[k])
      printf "%d\t%s | %s\n", n, prem, concl
    }
  }'
}

if [ ! -s "$out/book.txt" ] || [ "$book/root.pdf" -nt "$out/book.txt" ]; then
  run pdftotext -layout "$book/root.pdf" "$out/book.txt" || { echo "spec-doc: pdftotext failed on $book/root.pdf"; exit 1; }
fi
normalise < "$out/book.txt" > "$out/book.rules"

status=0
for f in $files; do
  case "$f" in /*) abs=$f ;; *) abs=$(pwd)/$f ;; esac
  [ -r "$abs" ] || { echo "spec-doc: $f not found"; status=1; continue; }
  name=$(basename "$abs" .tex)
  log=$out/$name.build.log
  if ! ( cd "$out" && TEXINPUTS="$root/spec/doc:$book:" \
         run latexmk -pdf -interaction=nonstopmode -halt-on-error -output-directory="$out" \
           -pdflatex="pdflatex -jobname=%R %O \"\\def\\BookSources{$book}\\def\\SpecDocCheck{}\\input{%S}\"" \
           "$abs" ) > "$log" 2>&1; then
    echo "spec-doc: $name: build failed (see $log)"; status=1; continue
  fi
  run pdftotext -layout "$out/$name.pdf" "$out/$name.txt" || { echo "spec-doc: $name: pdftotext failed"; status=1; continue; }
  normalise < "$out/$name.txt" > "$out/$name.rules"
  # compare rule by rule: whitespace ignored, as diff -w
  awk -F'\t' -v name="$name" -v threshold="$threshold" '
    function squash(s) { gsub(/[ \t]+/, "", s); return s }
    NR == FNR { book[$1] = $2; next }
    { m++; mine = $2
      if (!($1 in book)) { miss++; printf "rule %s: not in the book'"'"'s text\n  mine: %s\n", $1, mine; next }
      if (squash(mine) == squash(book[$1])) n++
      else { printf "rule %s: differs\n  mine: %s\n  book: %s\n", $1, mine, book[$1] } }
    END {
      if (m == 0) { printf "spec-doc: %s: no rules on the page (nothing to compare)\n", name; exit 0 }
      pct = int(100 * n / m)
      printf "spec-doc: %s: %d of %d rules match (%d%%, threshold %d%%)\n", name, n, m, pct, threshold
      exit (pct >= threshold ? 0 : 1) }' "$out/book.rules" "$out/$name.rules" || status=1
done
exit $status
