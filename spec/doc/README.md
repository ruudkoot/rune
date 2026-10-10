# spec/doc: the document backend's data

The document backend of runespec (M8 of `docs/plans/specification.md`,
decision D9) typesets the formal content of the specification --
grammar figures, object figures, the rules with their numbering, the
tables of Appendices A-E -- in the shape of *The Definition of Standard
ML (Revised)*, over the book's own macro file, with Rune's commentary
beside the rules.  This directory holds the data that backend is written
against; nothing here touches the engine or the spec files.

## The files

| file | what |
|---|---|
| `names.txt` | the name map: every symbol of `spec/sml97/{core,modules,programs}.rs` and the LaTeX the book sets it with, one tab-separated line each (`KIND NAME LATEX WHERE NOTE`); `WHERE` is the line of `mac.tex` that defines the macro, `own` (defined in `own.tex`), `latex` (plain LaTeX) or `text` (words) |
| `check-names.sh` | extracts the symbol set of the spec files as the loader tokenises them and reports what `names.txt` lacks; exit 1 if anything is missing |
| `structure.txt` | the document's structure as the book has it: the chapter and section order, the 27 figures, the 73 rule sections with their rules' numbers and the comments' source lines, the appendix tables, the 1990/1997 switch sites, the layout differences between the spec's text and the book, and the map from spec sections to document parts |
| `preamble.tex` | what the backend emits before `\begin{document}`: the book's four-line preamble, `mac.tex` by path, then `own.tex` |
| `own.tex` | the macros `mac.tex` lacks, in its style: `\semrule`, `\semrulenoted`, the grammar and object figure environments, the 1997 phrase-class aliases, the prose switch, `\erratum`; since M8 also Rune's notes (`\runenote`, `\readingpara`, `\erratumnote`), the non-floating `specfigure`, the classes `\appexpc`/`\infexpc` of Appendix B and the symbols of the layers (`\LAZY`, `\SUSP`, `\Thunk`, `\thunk`, `\orpat`) |
| `book-live.pl` | the filter that selects the book's 1997 branch of a source file while keeping its line numbers; it produced the line numbers of `structure.txt`; `src/spec/texnames.sml` (`bookLive`) reimplements it for `--book-prose` |

The backend itself is `src/spec/texnames.sml` (the name map read at run
time, the option brackets, the typesetters of the phrase, object, figure
and basis contexts, the book-live filter) and `src/spec/latex.sml` (the
document: `runespec SPECS --latex --out DIR`; `docs/spec.md`, *The
document*).  The check of a generated document is
`scripts/spec-doc-check.sh` (below); `spec/notes/M8-document.md` records
what matches the book and what does not.

## The book's sources stay where they are

The Definition's LaTeX sources are CC BY-NC-SA 3.0 (their `README.md`)
and Rune has no licence file of its own, so (roadmap *Constraints*):

* the sources are referenced by path and never copied into the tree:
  not the prose, and not `mac.tex` either.  The backend reads `mac.tex`
  by the path it is given (`--book-sources DIR`, or the environment
  variable `RUNESPEC_BOOK_SOURCES`) and writes
  `\def\BookSources{DIR}` in front of the preamble; `preamble.tex` then
  does `\input{\BookSources/mac}`.  `mac.tex` needs no edit: its own
  counters select the 1997 text (`mac.tex:928-982`), so the generator
  never emits `\replacement`, `\insertion` or `\deletion`;
* the generated document carries the attribution (the formal content is
  the book's, by Milner, Tofte, Harper and MacQueen, MIT Press 1997) and
  the licence notice, and Rune's commentary is marked as Rune's;
* the book's prose -- the 57 comment paragraphs, the rule sections'
  intros, the object sections, 4.11, Appendices F and G: about 12,000
  words the generator cannot produce -- is reproduced only behind a
  switch the owner turns on, `--book-prose`.  Off, the backend prints
  its own commentary (the spec's `comment` fields and the readings) and
  nothing of the book's text.  On, it pulls each paragraph from the
  sources by file and line (`structure.txt` section 3 lists the lines;
  `book-live.pl` shows how the 1997 branch is chosen) at generation time
  and sets it under `\ifbookprose ... \fi` (`own.tex`), so the owner can still
  hide it in TeX with `\bookprosefalse`.  The pulled text is never
  written to the repository: a document built with the switch on is a
  derived work under the book's licence and is the owner's to publish.

## The check: `scripts/spec-doc-check.sh`

    scripts/spec-doc-check.sh [--book-sources DIR] [--threshold N] [--out DIR] FILE.tex ...

For each `FILE.tex` the backend produced it

1. builds the PDF with `latexmk -pdf` (`TEXINPUTS` holds `spec/doc` and
   the book's sources; `\BookSources` and `\SpecDocCheck` are defined on
   the command line, the latter so that `own.tex` drops the readings'
   margin notes and the extracted text is the rules' alone);
2. extracts the text with `pdftotext -layout`, and once the book's from
   `root.pdf` (cached as `book.txt` under `--out`);
3. normalises both with an awk script that isolates every rule by its
   number `(n)`: the number sits alone on a line at the fraction bar,
   the indented lines just above it are the premises and the line just
   below is the conclusion (two lines when the first ends with the
   arrow), down to a blank line, a heading or the previous rule; when
   the display is too wide for its number LaTeX sets the number below
   the conclusion, which the script detects by a display line reaching
   the number's columns (rules 15, 19, 64, 117, 128, 178, 189 of the
   book); lines of superscript fragments that pdftotext sets apart are
   counted rather than placed (below); the result is one line per rule,
   `n<TAB>premises | conclusion ~primes` (`FILE.rules`, `book.rules`
   under `--out`);
4. compares rule by rule with whitespace ignored (`diff -w`), prints
   `spec-doc: FILE: N of M rules match (P%)` and each mismatch with both
   texts, and exits 0 when P is at least the threshold (default 95,
   M8's Done-when) and 1 otherwise.

Superscripts (M8): pdftotext sets the primes of a display line apart on
a line of their own, above or below it, at columns that drift by one or
two, on the book's pages as on ours (rules 28, 88 and 102 of the book,
others of a generated page), so a prime cannot be put back where it
belongs.  The text of a rule is therefore compared with its primes
removed, and the number of primes in the rule's block (its lines and the
fragment lines among and around them) is compared beside it: a prime
dropped or added is still seen, only not where.  A heading or a
`Comment:` right under a number tells that the number was set below the
display (rule 14 of the book, whose comment follows the equation on the
same source line).

It skips with a message and exit 0 when `latexmk`, `pdflatex` or
`pdftotext` is not installed or the sources are not at the given path
(`mac.tex` and `root.pdf` are needed), as `make check-spec` requires of
an optional tool.  The builds run under `ulimit -v 2000000; nice -n 19
timeout 300`.  Output goes to `tests/out/spec/doc` (git-ignored) unless
`--out` says otherwise.

Tested on the roadmap's experiment pages copied there (rules 1-5 with
the book's prose; rules 15 and 54 with notes in three styles) and on a
page of rules 1-9, 15 and 54 in generator shape: every rule matches.
The normaliser was checked against the whole book: `book.rules` has
189 lines, the 14 rules without premises are the book's 14 (1, 23, 32,
33, 38, 59, 76, 90, 108, 122, 132, 140, 159, 174), no conclusion is
empty.

## How the name map is checked

    spec/doc/check-names.sh [-v] [NAMES.txt] [FILE.rs ...]

Strips comments and strings from the spec files, scans the sections the
document is generated from (syntax, grammar, objects, metavars, the
headers of define, judgement, rule, convention, derived, fixity, basis,
execution; not the prose of reading and restriction, nor the `where`
bodies of define, which the backend does not typeset), tokenises as the
loader does (`src/spec/rsparse.sml`, `lexLine`), looks every token up as
the loader's base name (unions split, `^(k)`, primes and digits
stripped, then a trailing index letter i/k/m/n, then a `_subscript`),
and lists what `names.txt` lacks.  Numbers and the keywords of the spec
language itself are not symbols of the document.  It reports 428
symbols and 0 missing on the three spec files.

## What the backend decided (M8)

* The grammar figures of Appendix B need the classes `appexp` and
  `infexp` (the precedence of application and infixing), which the spec
  does not have: `own.tex` defines `\appexpc` and `\infexpc` (`mac.tex`'s
  `\appexp` and `\infexp` are the phrases, not the classes) and the
  backend adds the two productions itself; the descriptions of Figures 2
  and 5 are the judgement titles in lower case.
* The empty map `{}` is `\emptymap`; it is `\emptyset` at the end of a
  side condition (`U inter tyvars VE' = {}`), where the book writes the
  empty set.
* The book's array shapes for the premises of rules 19, 54, 102, 103,
  144, 146, 188 and 189 and the broken conclusions of 27-30, 81-83, 86 and
  182 are tables in `latex.sml` (`premiseRows`, `premiseColumns`,
  `conclusionRows`), keyed by rule number.
* `...` in a phrase is the record wildcard before `}` or alone, the
  ellipsis of a sequence (`\cdots`) elsewhere; `...` inside braces of an
  object is `\ldots`, as the book writes `{t1, ..., tn}`.
* Rossberg's errata are applied with `--errata` at the four sites of the
  roadmap (rule 182's `IB`, rules 184-186's conclusions, Figure 27's
  comparisons, a note under rules 87 and 89); the list is the backend's.
* The figure numbers of the spec's comments (`Figure 23`, `24`, `25`
  for the initial bases) are off by one against the book's 24, 25, 26.
* The name map gained a block for the layers of `spec/ext` (`lazy`, `$`,
  `susp`, `Thunk`, `th`, `orpat`) and for `appexp`/`infexp`;
  `check-names.sh` still reports 0 missing on the three sml97 files.
