# M6: the reference parser generated from the specification

Milestone M6 of `docs/plans/specification.md` (decision D5): the oracle's
parser is no longer Rune's but one generated at load time from the loaded
spec, so that nothing of Rune's disambiguation reaches the rules. This
note records the design, the numbers of M1's experiment (`tools/spec-parse`,
deleted at M6; its `REPORT.md` of 2026-10-08 is quoted below) beside the
parser's, the parse report on the eighteen known ambiguities, and the
differential against Rune's parser with every difference named. The
language is in `docs/spec.md` (`parsing`), the harness in
`docs/testing.md`; everything below was produced on 2026-10-11 by
`bin/runespec-mlton`, every number by the command beside it.

## The design

**One parser, three sources.** `src/spec/specgrammar.sml` builds the
grammar when the spec has loaded: the productions of the `grammar`
sections with the book's options expanded (one Earley production per
choice) and the iterated phrases `X1 ... Xn` as helper nonterminals
(their lower bound the note's `n >= K`); the derived forms of the
`derived` sections as productions of their class (33 in the sml97 files;
the `fvalbind` of Figure 17 is Appendix B's Figure 21 with its note, the
three clause heads, as productions); and the `parsing` sections compiled
to what the Earley parser of `src/spec/earley.sml` (M1's, made
grammar-neutral) takes: productions pruned while the chart is built, an
attribute per derivation and predicates over it. `src/spec/specparse.sml`
parses a program, extracts its one tree, and builds the phrase terms of
the rules from it: a parse of a derived production is rewritten to the
equivalent form with the term builders of `fromast.sml` (`caseOf`,
`fnMatch`, `tupleExp`, ...), the infixed applications are resolved after
parsing over the flat operator sequences by Section 2.6 (precedence
climbing with the scoped fixity environment; equal precedence with mixed
association is an error), the restrictions of 2.9 and 3.5 and the
implicit scoping of 4.6 run over the parse with `fromast.sml`'s wording.

**The `parsing` section**, the smallest set of declarations that gives
every program one tree, fifteen lines in `spec/sml97/core.rs` and
`modules.rs`, each with a comment citing `app2.tex`'s note:

| line | an example | what it is |
|---|---|---|
| `precedence CLASS form > form ...` with `(L)`/`(R)` and `>>` | `precedence exp   exp atexp (L) > exp vid exp (L) >> exp : ty (L) > exp andalso exp (L) > ... > fn match` | app2.tex:44-69, "alternative forms for each phrase class are in order of decreasing precedence", L/R (app2.tex:70); `>>` is the boundary of Appendix B's subclasses AppExp/InfExp and Exp (app2.tex:17-24: `2 + while ... do ...` is disallowed); also `pat` (Figure 22) and `ty` (Figure 23, app2.tex:265-275) |
| `longest CLASS` | `longest match` | app2.tex:80-83, "each iterated construct extends as far right as possible" |
| `sequence CLASS (L\|R), ...` | `sequence dec (R)`; `sequence strdec (R), spec (L), topdec (R)` | the canonical tree of an associative sequence (rules 24, 60, 123, 162): a list, nested as Rune's parser nests it, left for `spec` so that a sharing specification's spec is everything before it |
| `level PRODUCTION excludes PRODUCTION, ...` | `level strdec/dec  excludes dec/dec <;> dec, dec/, dec/local dec in dec end` | HaMLet's and Rune's reading: a core declaration at structure level is one strdec of its own, a strdec at top level one topdec (`level topdec/strdec <topdec> excludes strdec/strdec <;> strdec`), which also keeps restriction 3.4.topdec |
| `sharing PRODUCTION` | `sharing spec/spec sharing type longtycon = ... = longtyconn` | Rossberg's rule for Figure 7 (sml-defects, section 3), and the same for Figure 19's sharing of structures |
| `prefer PRODUCTION over PRODUCTION` | `prefer ty/( ty )  over tyseq/( ty , ... , tyn )` | where two productions accept one text with one meaning the first is kept: the Xseq convention's n = 1, `include sigid`, the single type abbreviation and the single `where type` of Figure 19, the two functor forms over a spec without a result signature |

How the eight filters of M1 map: F-fixity is not a filter but the
grammar's terminal classes (an identifier is infixed in `exp1 vid exp2`
and `pat1 vid pat2` only when it has infix status at that token, nonfix
where the book writes `<op>` unless `op` precedes it, of any status in a
constructor binding as HaMLet reads it; `=` is a `vid` in expressions
only); F-prec is the fixity pass after parsing, not a filter, since the
infixed application is one form of the `precedence` line whose chain
is canonical (left-nested) in the tree; F-longest is `precedence` with
`longest`; F-seq is `sequence`; F-topsemi is subsumed by `level` (with
each strdec its own topdec no topdec holds a `;`, which is restriction
3.4.topdec); F-sharing is `sharing`; F-derived is `prefer`; F-level is
`level`. The attribute of a derivation is six bits of level, OPEN (the
right spine ends in a form that extends as far right as possible), ENDS
(it ends in a construct of a `longest` class), PREFIX (the form is a
prefix one: `raise`, `if`, `fn`, which a binary form of the last
stratum may take as its right operand whatever its level) and
EMPTYSIDE (a `;`-sequence whose member on the fixed side is empty, which
is then not the rest of a juxtaposed sequence).

**Three readings of the differential's making.** `andalso` and
`orelse` are declared `(L)`: Figure 20 marks neither, HaMLet reads them
to the right (M1's experiment followed HaMLet), Rune's parser to the
left; the derived forms make the two readings equal in meaning and the
left one keeps the phrase terms identical. The lists of `dec` and
`strdec` nest to the right (`fromast.sml` builds them so) and `spec` to
the left (the sharing rule needs it). A chain `strdec <topdec>` is one
topdec of the book; the driver runs every declaration of the chain as a
topdec `topdec ;` of its own, as it did with Rune's AST, since the
settling of a top-level declaration (readings E.default, 4.11.records)
and 8.batch's stop are per declaration; the book's one topdec for a
line without `;` is the interactive reading's.

**The lexer** is Rune's (`src/frontend/lexer.sml`), kept for the token
level, with the reserved words taken from the spec's `syntax` sections:
a word a layer reserves (`lazy`, `$`) is a terminal although Rune's lexer
gives it as an identifier, and an identifier token whose text the grammar
names (`*` in a tuple type, which the book does not reserve) matches that
terminal. The reasons: Section 2.2's special constants, escapes and
comments are 300 lines Rune's lexer already has, the lexical kinds of
`tests/spec/kinds.txt` (`unterminated comment`, `invalid escape ...`) are
its wording, and the `syntax` sections give the identifier classes and
reserved words but not the lexical grammar of constants (`scon ::=
integer | ...` is a comment-level line). The identifier classes of 2.4
are decided by the position in the production, as the section says.

**Positions** are the start of the phrase's first token, placed as
`fromast.sml` places Rune's: an expression is wrapped once more when
`fromast.sml`'s `exp` wraps what `exp'` built already positioned (`case`,
`if`, `andalso`, `orelse`, `fn`, `#lab`, a sequence), an application is
positioned at its function, a parenthesised phrase is its phrase (Rune's
AST has no parentheses; `atexpOf`/`atpatOf` put the atomic form back
where the grammar needs one), a match at its first rule's pattern, a
`where type` clause at its `type`, a sharing specification at
`sharing`, an ascription of Figure 18 or 19 at its binding. The
restriction `4.6` scoping walks the parse tree for the type variables
occurring unguarded, with `fromast.sml`'s guard set.

**Size.** `wc -l`: `earley.sml` 286, `specgrammar.sml` 684,
`specparse.sml` 1138 (2,108 in all; M1's experiment was 1,040 with its
grammar as data); the loader's `parsing` section and the `ops` field of
a production, the driver's `--parser`, `--parse-report` and
`--parse-compare`, the exhaustiveness checker's or-pattern row, and the
spec's two `parsing` sections (15 lines with their comments) are 271
lines of change. The census: 259 productions over 56 nonterminals from
the sml97 files (262 with the or-pattern layer, 268 with the lazy one),
33 derived forms read, 0 loader warnings.

## The parse report

    bin/runespec-mlton spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs spec/rune/rune.rs PROG.sml --parse-report

prints the number of trees under the grammar (with 2.6's fixity classes,
nothing else) and after each kind of declaration in turn, which kinds
applied (the count changed), the number after every filter, and the
known ambiguities the tree exhibits with the declaration that resolves
each. On `tests/lang/dec.val_simple.sml` (72 tokens):

    grammar: inf
    + precedence: inf
    + longest: inf
    + sequence: 2187  (applied)
    + level: 1  (applied)
    + sharing: 1
    + prefer: 1
    trees after every filter: 1
    A1 the empty declaration and dec1 <;> dec2 give infinitely many trees (also strdec, spec, topdec) -> sequence
    A7 strdec1 strdec2 as one topdec or two -> level

which is M1's row for the program (`inf inf inf inf 2187 2187 2187 2187
1`: 3^7 for its seven adjacent top-level declarations). Over the suite
(the reports of all 338 programs, one process of every stage each, 82 s
wall): 331 programs give one tree after every declaration, the five
syntax-error tests have no parse and the two lexical ones never reach
the parser; `sequence` applied to all 331 (every count is `inf` before
it), `level` to 259 (the programs with adjacent top-level declarations:
3^k trees after `sequence`, 1 after `level`), `sharing` to 3, `prefer`
to 16; `precedence` and `longest` change no cumulative count, since
`inf` hides what they remove (M1's leave-one-out columns put them at 149
and 33 programs). The counts after `sequence` are M1's: 68 programs with
1 tree, 39 with 3, 26 each with 9, 27 and 243, 23 with 81, 18 with 729,
13 with 6561, 13 beyond 10^9, 10 each with 2187 and 19683, 7 each with
59049 and 531441, and the long tail up to 3^17 for `basis.posix_files`.

**The eighteen cases** (the inventory of `research/A2-definition.md`
section 4.3, M1's table), each with the declaration that resolves it and
the number of the parsed programs whose tree exhibits it:

| # | ambiguity | resolved by | programs |
|---|---|---|---|
| 1 | the empty `dec` and `dec1 <;> dec2` give infinitely many trees (also `strdec`, `spec`, `topdec`) | `sequence` | 331 of 331 (every parsed program is `inf` under the grammar and after `precedence` and `longest`) |
| 2 | `dec1 dec2 dec3` associates two ways | `sequence` | 12 |
| 3 | the same for `strdec` and `spec` sequences | `sequence` | 26 |
| 4 | `dec1 dec2` at structure level: one `dec` or two `strdec`s | `level` | 20 |
| 5 | `local dec in dec end` as `dec` or as `strdec` | `level` (`strdec`, as HaMLet and Rune) | 2 |
| 6 | the scope of a sharing specification | `sharing` | 3 (`mod.sharing.structure_basic`, `mod.sharing_types`, `err.sharing_rigid`) |
| 7 | `strdec1 strdec2` as one topdec or two (rule 87 once or twice) | `level` | 259 (3^k trees after `sequence`, up to 3^17 and `many`) |
| 8 | `dec1; dec2;` at program level reduces to `dec` first (Figure 8's restriction) | `level` (restriction 3.4.topdec follows) | 0 |
| 9 | `fun f x = case e1 of z => e2 \| f y = e3` needs unbounded lookahead | none: one tree for a general parser | 0 |
| 10 | `where type ... and type ...` is LALR(2) | none: one tree | 1 |
| 11 | `a andalso if b then c else d orelse e` has no parse under the precedence note read strictly | `precedence` (a prefix form as the right operand) | 1 |
| 12 | no `infpat`/`apppat`: `x : t ++ y`, layered beside infix | `precedence` (Figure 22's order) | 0 (the suite writes the typed infix pattern in parentheses) |
| 13 | `fvalbind`'s infix clauses are only in a note | the grammar (Figure 21's note as productions) | 2 |
| 14 | `fvalbind` requires the same `<: ty>` in every clause | the grammar (per clause) | 0 |
| 15 | derived forms mix atomic and non-atomic classes | not a parsing matter | 65 |
| 16 | layered pattern beside the pattern row with `as` | none: the two never accept the same text | 4 |
| 17 | `op` is vague for `conbind`/`exbind` | the grammar (`<op>` optional, any fixity) | 0 |
| 18 | `exp ;` is `val it = exp` at top level only | the grammar (Figure 18's program row) | 2 |

The counts are M1's for every row but the two the experiment approximated
(row 6, where the experiment's detector saw the type sharing only; row 12,
where it counted a tree the parenthesised form does not give).

## The differential

    sh tests/spec/parse-compare.sh -j 4        # every program; runespec --parse-compare per program

parses each of the 271 + 67 programs of `tests/lang` and `tests/errors`,
the two of `tests/spec/ext/orpat` (with `spec/ext/orpat.rs`) and the ten
of `tests/spec/ext/lazy` (with `spec/ext/lazy.rs`) both ways and compares
the phrase terms after rewriting, positions ignored and then with them:

| verdict | programs |
|---|---|
| identical, positions included | 326 |
| both reject (the same program rejected by both front ends: the ten lazy programs at `datatype lazy`, the five syntax-error tests, the two lexical ones, `err.dup_tyvarseq`, which Rune's parser rejects at once and the spec's front end as a topdec) | 18 |
| differ (a reading) | 3 |
| one side rejects (an extension) | 3 |
| in all | 350: 344 agree, 6 explained, 0 unexplained |

The differences, each listed in `tests/spec/parse-differences.txt`
(which the check-spec step holds the run to):

* `dec.local_scoping`, `ty.infer.valuerestriction_mono` (READING): a
  top-level `local` without a structure inside is `strdec/local` for the
  parser (the `level` reading of HaMLet and Rune's parser) and `dec/local`
  under `strdec/dec` for `fromast.sml`, which keeps the dec form unless a
  structure is inside; rules 21 and 58 give the same environment.
* `dec.valrec_andrec` (READING): `val x = 10 and rec f = ... and g = ...`
  is one valbind with `rec` where the text has it (`valbind ::= pat = exp
  <and valbind> | rec valbind`); Rune's parser hoists the recursive part
  into `local val rec ... in val ... end`.
* `err.overload_noprim` (EXTENSION): `_overload` is Rune's form, which
  the grammar does not have; the parser reads it as a declaration it
  rejects (`not supported by the oracle: _overload in a program`), where
  Rune's parser accepts it and the driver rejects it afterwards, with the
  words the kinds table maps to `extension` either way.
* `pat.or_alternatives`, `pat.or_warnings` (EXTENSION): the or-pattern
  layer's production `( pat | orpat )`, which Rune's parser on this branch
  rejects.

What the differential found and the parser now does as Rune does, each
a convention rather than a reading: the positions above; the order in
which fresh names are drawn (`sel1` for `#lab`, `arg1` for the arguments
of a function of several clauses: the head of a match or binding chain
before its tail, as `fromast.sml` converts the AST); the parenthesised
infix clause head `(a ++ b)` whose tuple pattern is at the parenthesis
where `a ++ b`'s is at `a`; a `local` without a structure inside kept as
`dec/local` under `strdec/dec` by `fromast.sml` (listed, since the
parser's `level` reading is HaMLet's and the book's rule 58 gives the
same environment).

## The or-pattern layer and the lazy layer

    sh tests/spec/ext/run-ext.sh tests/spec/ext/orpat spec/ext/orpat.rs

runs `pat.or_alternatives` and `pat.or_warnings` through the oracle with
the layer loaded and judges them as `tests/lang` programs: both pass
(`.expected` byte for byte, the two warnings of `pat.or_warnings.cwarn`
at `6:5` and `8:15`), the exhaustiveness checker taking an or-pattern as
a row of alternatives (`specexhaust.sml`, `expand`: a rule is redundant
when none of its alternatives is useful, and the alternatives count
towards exhaustiveness). Without the layer both are rejected:
`pat.or_alternatives.sml:5:15: error: syntax error: unexpected '|'` and
`pat.or_warnings.sml:5:16: ...`, exit 2.

    sh tests/spec/ext/run-ext.sh tests/spec/ext/lazy spec/ext/lazy.rs

The lazy layer's ten programs all stop at the parser, each at its first
`datatype lazy` (`lazy.force_twice.sml:5:10: error: syntax error:
unexpected 'lazy'`, and so for the nine others): the layer's `syntax`
reserves `lazy` and `$`, its two kernel productions `$ atexp` and
`$ atpat` and the single-line `val lazy` form are productions of the
generated grammar (268 productions, `--check-spec` on the layer), but
`datatype lazy` and `fun lazy` are the layer's multi-line and
context-sensitive derived forms (`datatype datbind1 and lazy ...` with
its new constructor names, the clauses of `fun lazy`), which no
production reads, and the four constructor forms restate productions of
the grammar (the census says so: "5 not read"). M11, which gives the
engine the kernel, is where those forms get their rewriting; the
parser's part for the kernel is in place. (Since M11 they parse: the
layer's derived lines are productions or `context` forms, and the ten
programs are listed in `tests/spec/parse-differences.txt` as an extension
Rune's parser rejects; `spec/notes/M11-lazy.md`.)

## check-spec

    make check-spec RUNESPEC=bin/runespec-mlton JOBS=4

after the merge of M7 (the Basis Library as an image, every program of
the suite through the harness), about 30 minutes wall: the six censuses
with no loader warning (the first on the self-hosted `bin/runespec`),
`spec/generated/hol` and `src/spec/prims_apply.sml` as the tool gives
them, the image, then the harness over every program of `tests/lang` and
`tests/errors` with the reference parser as the front end: 297 passed, 0
failed, 1 expected failure (`ty.record.flex_program`, reading
4.11.records), 40 skipped, 0 holes; the differential: 344 identical, 6
explained, 0 unexplained, 0 stale; the or-pattern layer's two programs
passed. Before the merge, on the Core list of M4's check-spec with the
prelude, the same parser gave 158 of 167 with the 7 expected failures,
as Rune's parser did. The library's own files (`lib/basis`, with Rune's
`_overload`) stay Rune's parser's, as M7 wrote them; the program's parse
starts from the fixity environment the library left (the image's,
converted).

## M1's numbers beside the parser's

| | M1's experiment (`tools/spec-parse`, 2026-10-08) | the parser (M6, 2026-10-11) |
|---|---|---|
| grammar | 231 productions over 64 nonterminals, transcribed by hand from Appendix B | 259 productions over 56 nonterminals, built from the spec's `grammar` and `derived` sections (plus Figure 21's clauses and `_prim`) |
| programs parsed of 338 | 329 (2 lexer rejects, 2 `_prim`/`_overload`, 5 syntax-error tests) | 331 (2 lexer rejects, 5 syntax-error tests; `_prim` and `_overload` are productions) |
| trees under the raw grammar | infinitely many for all 329 | the same (the empty declaration cycles until `sequence`) |
| after the book's own rules and Rossberg's | 258 of 329 with 3^k trees, up to 3^17 | the same: `sequence` leaves 3^k, `level` one |
| one tree after every filter | 329 of 329, 0 ambiguous | 331 of 331, 0 ambiguous |
| filter data | about 90 lines of SML over the unchanged grammar (`Grammar.filters`) | 15 declarations in the spec (`parsing`), 6 kinds |
| parser | 269 lines (chart, counting, derivations, diff), 483 grammar, 288 driver: 1,040 | 286 + 684 + 1138: 2,108, producing the rules' phrase terms |
| whole suite, one all-filters parse | 1.33 s wall, 346 MB (one process) | 338 programs parsed both ways in 338 processes: 177 s wall on a quiet machine, 259 s on a loaded one, of which the spec's load and the grammar's build are 0.1 to 0.5 s per process; the parse itself is within the noise for all but the largest programs |
| the largest program (`err.pat_astra-analysis-limit`, 6,601 tokens) | 0.68 s, 172 MB | 3.3 s and 1.0 GB for one parse (12 s before the level prunes moved into the chart), 5.0 s and 1.3 GB for the report of every stage; the `::` chain of 130 elements 1.3 s and 376 MB for every stage |
