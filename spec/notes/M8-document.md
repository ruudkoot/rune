# M8: the document backend

The record of M8 of `docs/plans/specification.md` (D9): the LaTeX backend
that typesets the specification as a document in the shape of *The
Definition of Standard ML (Revised)* over the book's own `mac.tex`, read
by path (`spec/doc/README.md`).  The backend is `src/spec/texnames.sml`
(the name map `spec/doc/names.txt` read at run time, the option brackets,
the typesetters of the phrase, object, figure and basis contexts, the
book-live filter) and `src/spec/latex.sml` (the document); the options are
`runespec SPECS --latex --out DIR [--book-sources DIR] [--book-prose]
[--errata] [--names FILE]` (`docs/spec.md`, *The document*); the targets
`make spec` (writes `spec/generated/doc/spec.tex`, committed), `make
spec-pdf` (and the PDF, `scripts/spec-pdf.sh`, not committed) and `make
check-spec` (regenerates and compares the `.tex`, then
`scripts/spec-doc-check.sh` where `latexmk`, `pdftotext` and the sources
are present; `docs/building.md`).

## The check: 181 of 189 rules match the book (95%)

`scripts/spec-doc-check.sh spec/generated/doc/spec.tex` builds the PDF,
extracts its text and the book's (`root.pdf`) with `pdftotext -layout`,
isolates every rule by its number and compares, whitespace ignored.  The
rule text is typeset token by token from the spec's lines through the
name map: the premises one array row per text line with `\qquad` between
the premises of a line, the book's array shapes where they differ from
the spec's lines (`structure.txt` section 6: rules 19, 54, 102, 103, 144,
146, 188, 189; the broken conclusions of 27-30, 81-83, 86, 182, tables in
`latex.sml`), the judgement glue of the book (`\ts`, `\ra`, `\tsstat`,
`\tsdyn`, `\not\ra`), the phrases as an `\mbox` of keywords, typewriter
symbols and italic metavariables (what the book's per-production macros
expand to), the options as `\langle`..`\rangle`.  The score and the
mismatches, each with its reason:

| rule | reason |
|---|---|
| 18, 72, 117, 170 | the book's defect: its `\datatyperepldec` prints `-=-` for `=` (`\EQ`, `mac.tex:898`); the spec writes `=` (a book defect the spec corrects; `render/REPORT.md` section 5) |
| 182 | the book's typo: `IB` for `B` in the option and the conclusion (Rossberg's list, Section 7.3); the spec writes `B`; `--errata` marks the two sites |
| 28 | the book's conclusion opens a parenthesis it never closes (`statcor.tex:1006`); the spec's is balanced (a book defect the spec corrects) |
| 81 | the spec writes the two outputs as a tuple, `(Clos VE <+ VE'>, {..} <+ TE'>)`, the book without the parentheses (`statmod.tex:1027`); the text is otherwise the same (the spec's choice, kept: rule 28 writes the tuple) |
| 65 | a normaliser artefact on the book's side: the section before rule 65 is untitled (`\rulesec{}{..}`, `statmod.tex:733`), so its boxed judgement is an indented line that the book's extraction reads as a premise of rule 65; on our page the same box reaches the number's column and the number is read as set below the display |

The threshold is 95% (`int(100 * 181 / 189) = 95`).  Two changes to
the normaliser of `scripts/spec-doc-check.sh` were needed to compare like
with like, both symmetric (they apply to the book's text and ours):

* **Superscripts are counted, not placed.** pdftotext sets the primes of
  a display line apart on a line of their own, above or below it, at
  columns that drift by one or two, on the book's pages as on ours (rules
  28, 88, 102, 146 of the book; 81, 88, 89 of ours), so a prime cannot be
  put back where it belongs; the script dropped those lines, and whether
  a rule's primes survived depended on which side's page layout kept them
  inline (rules 88, 89, 102, 103, 146 differed for that reason alone).
  The text of a rule is now compared with its primes removed, and the
  number of primes in the rule's block (its lines and the fragment lines
  among and around them) is compared beside it (`~N`): a prime dropped or
  added is still seen, only not where.
* **A heading or a `Comment:` right under a number** tells that the
  number was set below the display (rule 14 of the book, whose `\comment`
  follows `\end{equation}` on the same source line, so that the comment's
  first line was read as the rule's conclusion), and a blank line inside a
  display's rows (rule 86 of the book, where pdftotext separates the rows
  around a fragment line) no longer ends the premises.

Before the backend's own fixes the score was 173: `...` between two
symbols in a phrase was the typewriter wildcard instead of `\cdots` (rule
78); the `\item[label]`s of the restriction lists stuck into the margin
and shifted the page's left edge for pdftotext, so that a heading was no
longer at column 1 (rule 49); the metavariable `_` of rule 32 and `b` of
rule 101 needed the symbol kinds of the map and a space after `\ra`.

What the eye sees and the check does not (`structure.txt` section 6, c-h):
the premise gap is `\qquad` everywhere where the book uses `\quad` in most
of 5.7; rule 54's `\ ,\ ` and `\;\cup\;` are plain; the options are
`\langle+X\rangle` without the book's thin space; the injection is
`\ \In\ ` everywhere (the book mixes `{\rm\ in\ }`); the book's `\vskip`s
between rules are not emitted.

## The document against the book

`spec/generated/doc/spec.pdf`: 65 pages, built in 7 s by `latexmk` (one
run of `pdflatex` for the rules, two for the table of contents) on this
machine, against the book's 132 pages: the book's prose (the chapters'
text, the object sections, the 49 comment blocks, Appendices F and G,
about 12,000 words) is not generated, and the figures are set where they
are written, not floated.  The structure is the book's chapter by chapter
(`structure.txt` sections 1 and 7):

* the title page and notice are ours (the attribution to the book and its
  authors, the licence of the sources, the mark on Rune's commentary);
* Chapters 2 and 3: the reserved words, Figure 1 (the identifier classes
  from the `syntax` lines, `long` marked), the special constants, the
  initial fixity, the phrase classes with the judgement titles as their
  descriptions (Figures 2 and 5), the grammar figures in the book's
  `\halign` shape (Figures 3, 4, 6, 7, 8) with the option brackets and
  the production names in the right column, the restrictions of 2.9 and
  3.5 and Figure 8's restriction;
* Chapters 4-7: the object figures (9-14) from the `objects` lines -- a
  tuple `E = SE, TE, VE` as the product of its components' classes, a
  `-fin->` as the book's arrow, a `::=` object as its alternatives one
  per row with their names (the book writes `Type` as the union of four
  classes; the spec's alternatives are shown instead); the defines as
  displayed definitions (head, result sort, the `where`/`and` clauses;
  the bodies of 4.2-4.9 are prose in part, set as text where the map has
  no symbol); the rule sections with the book's `\label`s; the two
  conventions of 6.7 as declared;
* Chapter 8: the grammar of programs, the basis as a pair, the rules;
* Appendix A: Figures 15-19 from `derived`, the multi-line forms (the
  `fvalbind` block) as tabulars of their lines; Appendix B: the bare
  grammar with the derived forms as further alternatives and the book's
  `appexp`/`infexp` (own.tex's `\appexpc`, `\infexpc`), the precedence
  notes as text (no `parsing` section is loaded yet; one is set verbatim
  when present); Appendices C and D: T0 with its arities and equality
  attributes, Figures 24-26 (`|rll|`), VE0 with the NONFIX/INFIX columns
  and the precedence rows (Figure 25), the dynamic VE0, BasVal, BasExc,
  s0 and the APPLY cases as displays, the entries beyond the book's B0
  (the Basis Library's part the prelude assumes) in tables of their own;
  Appendix E: the overloading classes, the defaults, Figure 27, the APPLY
  cases of the overloaded identifiers.

The readings: one named after a rule is hung off the rule's number
(`\semrulenoted`: name and title in the margin, 85pt wide) and printed in
full after the rule (`\readingpara`); one named after a section is in
that section (2.2: `int.width`, `E.scon`; 4.4-4.9; 4.11; 5.6; Chapter 8;
Appendix E).  A rule's `comment` follows the rule as `\runenote`.  The
notes are flush left and 0.85 of the text width, so that their lines
never reach the column of an equation number (the normaliser reads the
page by columns).  Under the check's `\SpecDocCheck` the margin notes are
dropped (as `own.tex` arranged); the paragraphs stay.

## `--book-prose` and the licence

With `--book-prose` the backend pulls the 30 comment blocks of the rule
sections (the lines of `structure.txt` section 3: 13 of 4.10, 7 of 5.7, 8
of 6.7, 1 of 7.3, 1 of Chapter 8) from the sources by file and line,
through the live filter of `book-live.pl` reimplemented in SML
(`TexNames.bookLive`: the dead branches of `\replacement`,
`\adhocreplacementl`, `\adhocreplacementtexl`, `\insertion`,
`\adhocinsertion`, `\deletion`, `\adhocdeletion`, `\note`, `\ignore` and
the `%` comments blanked, line numbers kept), and sets each after its
section under `\ifbookprose ... \fi` (a conditional, since the comments
use `\verb`); the book's `\ref`s resolve to the labels the backend gives
the rules.  The switch needs `--book-sources DIR` or
`RUNESPEC_BOOK_SOURCES`; it refuses an `--out` under `spec/generated`;
the generated file says in its header that it holds the book's text;
`make spec` and `make check-spec` run without it, and the committed
`spec.tex` is compared with a fresh one, so a committed copy with the
prose would fail the check.  The PDF with the prose is 71 pages (36 s: the pulled paragraphs double the TeX work).

`--errata` marks Rossberg's four sites (`Defects in the Revised
Definition of Standard ML`, 2013): rule 182's `IB` -> `B` (both
occurrences), rules 184-186's conclusions `B'<'>` -> `B'<+ B''>`, Figure
27's result type of `<`, `>`, `<=`, `>=` (`numtxt` -> `bool`), and a note
under rules 87 and 89 (the side conditions on free type variables do not
have the intended effect; no text changes).  `\erratum{old}{new}` prints
the new text; `\erratafalse` the book's.  Without the switch the spec's
text is printed, which already corrects 182 and 184-186 and Figure 27.

## The layers

`--latex` with the layers loaded (the three the task names), the PDFs:

| files | pages | what the document gains |
|---|---|---|
| sml97 | 65 | -- |
| sml97 + `spec/rune/rune.rs` | 66 | Appendix F, *Deviations*: the composer's table (`--layers`) and the Rune layer's three readings in full |
| sml97 + `spec/ext/lazy.rs` | 74 | Chapter 9, *Extensions*: the reserved words, the two productions, the objects (the suspension type, `Thunk`, the state's codomain), the define, rules L1-L5 numbered by their labels under their judgements, the eight derived forms, the basis entries, the six readings, the composer's table |
| sml97 + `spec/ext/orpat.rs` | 69 | Chapter 9: the two productions, the two judgements with rules O1-O7, the two readings |

A layer that adds rules, productions or objects is a chapter; one that
only replaces readings is the Deviations appendix.  The name map gained
the layers' symbols (`lazy`, `$`, `susp`, `Thunk`, `th`, `orpat`) with
`own.tex` macros; `check-names.sh` on the layer files still reports the
prose words of `lazy.rs`'s extended convention line, which the backend
sets as text.

## Open

* Rule 65's section is untitled in the book and stays so here; the check
  will not match it until the normaliser learns the boxed judgement of an
  untitled section (or the section gets a title, which the book has not).
* The define bodies are set clause by clause as the spec writes them; the
  longest clauses (4.3's `E(strid1.....stridk.vid)`, 4.9's `respects`)
  break at relations in a ragged paragraph and read less well than the
  book's prose; the book's own text of 4.2-4.9 is prose the backend does
  not reproduce.
* The object figures show a `::=` object as its alternatives; the book's
  `Type = TyVar u RowType u FunType u ConsType` would need the classes of
  the alternatives, which the spec does not state.
* The Appendix B figures carry the derived forms as further alternatives
  with their side notes; the book's Figures 20-23 reorder and reword some
  (`infexp` in `exp`, `fvalbind` in Figure 21), which the backend follows
  only for `exp`, `appexp`, `infexp` and `fvalbind`.
* `make check-spec` builds the whole document (7 s) and compares; the
  check runs under the script's own `ulimit -v 2000000; nice; timeout 300`.
