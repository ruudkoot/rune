# M12: the language specified in itself

The record of M12 of `docs/plans/specification.md` (D14): runespec's own
language written in runespec, `spec/runespec/runespec.rs`, and the check
that the parser M6's generator builds from its grammar reads every spec
file in the tree as the hand-written loader does. The language page is
`docs/spec.md`, *The language specified in itself*; the tool is
`src/spec/selfparse.sml` (`runespec SPEC.rs --self-parse FILE.rs ...
[--parse-report] [--count]`); the check is `scripts/check-spec-self.sh`,
a step of `make check-spec`. Every number below was produced on
2026-10-17 by `bin/runespec-mlton` in the worktree of this milestone,
each by the command beside it.

## The file

`spec/runespec/runespec.rs` is 829 lines, in the shape of `core.rs`: a
banner, `syntax`, `grammar`, `parsing`, then `semantics static` with the
objects, metavariables, defines, judgements and rules of the mode system,
then `semantics dynamic` with the objects, defines, judgements,
conventions and rules of the search, an `execution` section and the
readings. Each section's comment cites the lines of `rsparse.sml` (or
`engine.sml`) it transcribes.

The census, `bin/runespec spec/runespec/runespec.rs --check-spec`:

| part | count |
|---|---|
| lexical classes (`syntax`, `class` lines) | 15: `word`, `num`, `string`, `sym`, `kw`, `any`, `lt`, `gt`, `inj`, `bar`, `turn`, `indent`, `nl`, `gap`, `dashes`; `any` is the catch-all of the lines kept as text, and `lt`, `gt`, `bar`, `turn` and `inj` are decided by position or by the loader's lists (below) |
| reserved words and symbols | 66 words (the 17 section keywords, the words of the line forms, the relation words of a side condition), 20 symbols |
| grammar | 72 phrase classes, 255 productions (73 named): the file and its header 3, the sections 18, the lines of each section kind (syntax 6, grammar 37 with the symbols of a production, objects 6, metavars 6, define 4, semantics 2, judgement 4, convention 9 with the labels, rule 6 with the body and the note, derived 2, fixity 1, parsing 11 with the kinds, execution 17 with the kinds, reading 15 with the head lines, restriction 2, basis 11), the premises 14, a judgement with its inputs and outputs 5, the side conditions 19, phrases and terms 55 (the atoms inside and outside brackets), the lines of text 2 |
| the parser built from it | 278 Earley productions over 72 nonterminals (the options expanded), 22 parsing declarations |
| `parsing` | 22 lines: 19 `prefer`, 2 `level`, 1 `precedence` |
| objects | 13 classes (9 static: the specification, a judgement form, names and their sets, the kinds and the kind table, a table entry, the tail shape, an object; 4 dynamic: a rule, an environment, the state, a packet) |
| defines | 28, all builtin |
| judgements | 11: 6 static (`S |- body => K, F`, `S |- body => tl`, the premise lists, premises, judgement premises, side conditions), 5 dynamic (goals, the premises of a rule, a premise, a judgement premise, a side condition) |
| rules of the mode system (static) | 29: M1 (a rule), M2-M4 (the premise list), M5-M9 (judgement premises: plain, recursive, negated, family, the dataflow), M10 (the table's entry), M11-M28 (the side conditions by shape and entry: instantiation, membership, the equation's five cases, `notin`'s three, matching, functor instantiation, `forall`'s two, the iterated family, the rest's two), T1 (the tail shape) |
| rules of the search (dynamic) | 17: E1 (a goal), E2-E4 (the premise list), E5-E6 (a premise by its kind), E7-E10 (a judgement premise: plain, recursive, negated, family), E11-E17 (a side condition by its kind: the two generators, fresh, the two functions, check, delayed) |
| premises over the 46 instances | 110: 54 function, 33 check, 19 judgement, 3 generator, 1 family |
| execution | 11 mode lines, 5 premise entries (2 lookups, 3 generators), `tail rule E3, E4, E5, E6`, all four of the shape |
| conventions | 2 (`state`, `packets`) |
| readings | 6, each with an `engine` word: engine.order, engine.first, engine.share, engine.tail, engine.index, engine.pending |
| warnings | 0 loader, 0 mode, 0 undetermined outputs |

## The self-parse

`scripts/check-spec-self.sh` (3.9 s wall for the whole tree, `time sh
scripts/check-spec-self.sh`) groups the files as the loader loads them
and runs `bin/runespec-mlton spec/runespec/runespec.rs --self-parse
FILES`, which parses each file under the self-grammar, loads the files
with the loader, and compares the sections in order, each rule's label,
name, class hint, premise texts and conclusion text, each production's
class and symbols, each define head, each judgement form, each execution
line (table by table) and each parsing line. Every file agrees; with
`--count` the tokens and the parse time (the Earley chart, the count and
the tree) per file:

| files | tokens | trees | parse (ms) | verdict |
|---|---|---|---|---|
| `spec/sml97/core.rs` | 12,160 | 1 | 253-383 | agree |
| `spec/sml97/modules.rs` | 7,272 | 1 | 78-128 | agree |
| `spec/sml97/programs.rs` | 871 | 1 | 7-13 | agree |
| `spec/rune/rune.rs` (over the three) | 3,385 | 1 | 23 | agree |
| `spec/ext/orpat.rs` (over the three) | 670 | 1 | 8 | agree |
| `spec/ext/lazy.rs` (over the three) | 1,913 | 1 | 23 | agree |
| `spec/ext/effects.rs` (over the three) | 363 | 1 | 5 | agree |
| `spec/ext/applicative.rs` (over the three) | 413 | 1 | 4 | agree |
| `spec/runespec/runespec.rs` (alone) | 5,354 | 1 | 85 | agree |

(The files are those after the merge of M9, M10 and M11 into `runespec`;
before it `core.rs` had 11,456 tokens and parsed in 250-300 ms.) The
loader takes 50-75 ms on the three sml97 files and 12 ms on the
self-specification. `spec/specimens/N-H1.rs`, the H1 specimen of M1, is
found by `find spec -name '*.rs'` and skipped with a line saying so:
today's loader reads it with 70 warnings and drops its rule 4, so it is
not a specification the comparison can be made against.

**The parse report on itself**, `bin/runespec spec/runespec/runespec.rs
--self-parse spec/runespec/runespec.rs --parse-report`:

    spec/runespec/runespec.rs: 5354 tokens; 278 productions over 72 nonterminals (0 derived forms read); parsing declarations 22
      grammar: many
      + precedence: many
      + level: many
      + prefer: 1  (applied)
      trees after every filter: 1
      S1 a line that reads as a structured line and as a line of text -> prefer (the structured line)
      S2 the family marker (1 <= i <= k) as a premise of its own -> level (no premise is the marker) with prefer
      S6 `cond or cond` associates two ways -> precedence (to the right)
      S7 `define HEAD builtin`: builtin as a word of the head -> prefer (the builtin form)
    self-parse: spec/runespec/runespec.rs: agree

and **on `core.rs`**, `--self-parse spec/sml97/core.rs --parse-report`:

    spec/sml97/core.rs: 12160 tokens; 278 productions over 72 nonterminals (0 derived forms read); parsing declarations 22
      grammar: many
      + precedence: many
      + level: many
      + prefer: 1  (applied)
      trees after every filter: 1
      S1 a line that reads as a structured line and as a line of text -> prefer (the structured line)
      S2 the family marker (1 <= i <= k) as a premise of its own -> level (no premise is the marker) with prefer
      S3 a lone ... as a premise of its own -> level (no premise is the dots) with prefer
      S4 an equation whose right side holds an ellipsis, E1 ... En -> prefer (one condition)
      S5 `in Class` as an injection or as the condition `t in T` -> prefer (the injection)
      S6 `cond or cond` associates two ways -> precedence (to the right)
      S7 `define HEAD builtin`: builtin as a word of the head -> prefer (the builtin form)
    self-parse: spec/sml97/core.rs: agree

`many` is the counter's saturation at 10^9: under the grammar alone every
line of text that also reads as a structured line (a `class` line, an
`objects` declaration, a `define ... builtin`, a `parsing` declaration
and its continuation, a basis entry) doubles the count, which `prefer`
settles; `level` and `precedence` change no cumulative count because the
saturated count hides what they remove, as `precedence` and `longest`
hid theirs on the programs of M6. The eight known ambiguities (S1-S8;
S8 is `reading NAME replaces OLD`, which only `rune.rs` exhibits) are
each resolved by one declaration of the `parsing` section.

## How the self-specification is built

* **The token level is the loader's lexer with the loader's layout**
  (`selfparse.sml`, `lexFile`): `RsParse.lexLine` on every line after
  `stripComments`, a line in column 0 opening a section, and a rule's
  body as one line of tokens in which the gaps of two or more spaces
  between the tokens of the premise lines (and the line breaks) are the
  token `gap`, the line of dashes is `dashes`, and the conclusion lines
  and the comment lines are joined, as `parseRule` joins them. Five
  lexical classes are decided by position or by a fixed list, as the
  loader decides them: `lt` and `gt` (the option brackets, which no
  production can name since the loader reads `< ... >` in a production as
  an option, `rsparse.sml:299`), `bar` (the alternative separator), `turn`
  (`STAT` and `DYN`, `rsparse.sml:802`) and `inj` (the five injection
  classes, `rsparse.sml:345`). The terminal classes are matched by the
  class the `syntax` section declares (`Word`, `Num`, `String`, `Symbol`,
  `Keyword`, `Any`, `Less`, `Greater`, `Injection`, `Bar`, `Turn`,
  `Indent`, `Newline`, `Gap`, `Dashes`), as `specparse.sml` matches the
  book's eleven against Rune's tokens.
* **The generator is M6's** with three generalisations: a metavariable
  of any class a `syntax` section declares with `class` is a terminal
  class (`rsparse.sml`, `isLexClass`; `specgrammar.sml`, `isIdClassName`);
  a declared phrase class is never read as an indexed name (`anys` is not
  `any` + `s`, as `expn` is `exp` + `n`); and a grammar without the Core's
  classes starts from its first production and takes neither the
  function-clause productions nor `_prim`. The loader gained the texts of
  its execution entries and a `reset`, so that a second specification can
  be loaded in one run.
* **The comparison** is on what both sides produce. The loader's rule
  holds its premises with the `after` ones last (the mode analysis
  rebuilds the rule), so the parser's text order is put in that order by
  the loader's flags; the loader's rule has no class hint, so the parser's
  hint, where the header has one, is compared with the class of the
  judgement the loader found; the loader's conclusion is a parsed call, so
  its text is recomputed from the lines the rule keeps with every option
  present, and the parser's conclusion and premises have their option
  brackets removed by the same matching (a `<'>` primes the token before
  it). A judgement form is compared by its class, the metavariables of
  each input and output, its conventions and its title; a production by
  its loader name (`class/symbols`), the words classified with the
  loader's tables after the files are loaded.

## What the hand-written loader has that the text does not say

Listed so that a reader of `runespec.rs` knows where the loader is more
than its grammar and rules; each is in the loader and not in the text,
and the self-parse does not compare it.

1. **The term language.** A premise is a sequence of tokens with balanced
   brackets, split into the shapes the mode analysis tells apart; the
   loader's term parser (`rsparse.sml:402-633`) reads a term into
   constructors: lookups, applications, projections, injections, maps,
   sets, tuples, vectors, the `Lambda` and `forall` binders, the postfix
   forms of the headroom files, and the literal reading of an undeclared
   identifier with its warning. The injection `in Class` and the relation
   words are in the grammar; nothing else of the term level is.
2. **Option expansion.** The options of a rule's text are bracket groups
   (a group around whole premises is a premise group, `premises ::= lt
   premises gt`); the loader expands them into the instances of a rule
   (`rsparse.sml:879, :1083`), and the instance with every option present
   names the judgement of all instances (`:1091`). The rules of the mode
   system and of the search are over the premises of an instance.
3. **The judgement lookup** (`judge(S, judg)`, `rsparse.sml:796`): the
   candidates by semantics, class hint, counts of inputs and outputs, the
   unpacking of an n-tuple output as n outputs (`:817`), the shape check
   of the declared classes against the actual terms (`shapeOk`, `:744`),
   the explicit state (`:737`), and the bare-metavariable conclusion of
   rule 65.
4. **The syntax section's scan.** Every `name : Class` pair on any line
   of a `syntax` section declares, and a `reserved` list continues over
   the lines without a colon; the grammar names the first pair of a
   `class` line and reads the rest as text.
5. **The objects section's conditions.** The class must be capitalised
   and the second word not `with` or `=` (`rsparse.sml:223`); the grammar
   reads `Class metavariable text`.
6. **The define head's reading** (`rsparse.sml:238`): a head whose first
   word is a metavariable declares nothing, `define Name, Name : Class`
   declares constants, any other first word an operation; `Clos_` is one
   name for every `Clos_X`.
7. **The convention line's labels**: every `rule L` of a `packets` line
   before a semicolon is an exempt rule, wherever it stands, and after a
   semicolon the words that are phrase classes name the judgements the
   convention extends to (M11, `spec/ext/lazy.rs`), the rest prose; the
   grammar has `except rule labels` and then `; text`. The extension
   rewrites the judgement forms declared before it (`VE/FAIL` becomes
   `VE/p/FAIL`, marked `packets`), which the comparison applies to the
   parser's side in document order before it compares the forms.
8. **The basis values**: the type notation of Appendix C (`rsparse.sml:
   1251`, `parseTyScheme`) and the engine's construction of B0
   (`basis.sml`); the grammar has the line kinds with their values as
   text.
9. **The layers** (`rsparse.sml:1443-1489`): the base layer named by the
   header up to its first dot, `extends` checked against the files
   before, a reading's `replaces`, a rule's `replaces` (`:1046`), the
   log of what a layer added. The grammar has the header and the two
   `replaces` forms.
10. **The readings' head lines** (`engine`, `section`, `programs`,
    `book`, M10), the restrictions' names and the derived forms' texts
    (with the `context` mark of M11) are kept, and what they switch on is
    the driver's, the engine's and the reference parser's.
11. **The engine's data structures and the builtins** (the `define`
    lines of the dynamic part, all builtin): the environment of slots,
    the compiled calls, the trail and its marks, the frames and the dead-
    frame test of the tail-call schema, the rule index, the unifier with
    its row variables and equality obligations, the skeletons, the three
    counters, the pending list, the hooks of the Programs rules (settle,
    crossing, negated, packet) and the driver's handling of a program
    (`specmain.sml`).
12. **The warnings.** The mode analysis's warnings (`rsparse.sml:1380`)
    are the absence of a derivation in the rules of the mode system
    (M9's inputs not determined, M15/M18/M21/M25/M28's delayed
    conditions, M11's generator); the loader prints them and goes on,
    the text has no notion of a warning.

## check-spec and the host builds

`make check-spec RUNESPEC=bin/runespec-mlton JOBS=4` on the branch after
the merge of `runespec` (M9, M10, M11): about 8 minutes wall including
the rebuild of `bin/runespec` from the merged sources, exit 0: the eight
censuses (the sml97 files, the Rune layer and the four extensions over
them, each 0 loader warnings; the self-specification 0 loader, 0 mode, 0
undetermined), the self-parse of every spec file, `spec/generated/hol`,
`spec/generated/doc/spec.tex` and `docs/generated/spec` as the tool gives
them, the document check at 181 of 189 rules (95%), the image, the
harness (297 passed, 0 failed, 0 expected failures, 41 skipped, 0 holes),
the differential (334 identical, 16 explained, 0 unexplained), the
or-pattern and lazy layers' programs (2 and 10 passed) and the defects
corpus (39 as expected). Before the merge, on the branch's own base, the
same target took about 4 minutes and gave 296 passed with 1 expected
failure.

The host builds, each made once with `make bin/runespec-HOST` under the
same rules: `bin/runespec-smlnj-legacy` and `bin/runespec-mlkit` give the
self-specification's census as the MLton build does (0 warnings, 278
productions over 72 nonterminals) and agree on the self-parse of
`runespec.rs` and the three sml97 files together; `bin/runespec-polyml`
gives the same census and agrees on `runespec.rs` alone (202 ms) and
parses `core.rs` (1.2 s), but runs out of store on the three sml97 files
in one run under the worktree's 3 GB address-space limit (Poly/ML sizes
its heap from the address space it may reserve), which is the limit's,
not the parser's: the MLton build parses the three in 0.4 s and 300 MB.

## What changed in the tool

`src/spec/rsparse.sml`: `syntaxClasses` and `isLexClass` (the classes a
`syntax` section declares, used where a production's nonterminals and a
phrase's literals are decided), the texts of the `premise` entries and
the `equality` lines, `reset`. `src/spec/specgrammar.sml`: `isIdClassName`
over the lexical classes, the indexed-name guard for a declared class,
the start symbol and the Core-only productions. `src/spec/selfparse.sml`
(new, 600 lines): the token level, the matcher, the parse, the tree read
into the loader's structures, the comparison, the report.
`src/spec/specmain.sml`: `--self-parse`. The merge of `runespec` (M9, M10
and M11) after the milestone added the reading head lines, the `context`
mark of a derived form and the `; also over` form of the exception
convention to the grammar, and the convention's rewriting of the judgement
forms to the comparison. `scripts/check-spec-self.sh`
and the `check-spec` recipe: the self-specification's census among the
files held to 0 loader warnings, and the self-parse over the tree. The
census of the sml97 files is unchanged by the loader's changes (189
texts, 259 instances, 99 productions, 0 loader warnings, 8 mode, the
parser's 262 productions over 56 nonterminals), and `spec/generated` is
what the tool gives.
