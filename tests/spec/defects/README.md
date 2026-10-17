# The defects corpus

Judge 5 of *Testing runespec* (`docs/plans/specification.md`): one program
per item of Rossberg's *Defects in the Revised Definition of Standard ML*
(2013, `research/sml-defects.txt`; the same list is Appendix A of HaMLet's
manual, `doc/Manual.tex`, which also says how HaMLet resolved each) that a
program can exhibit, with the book's literal verdict, the verdict under
Rossberg's proposed fix, and what Rune, HaMLet 2.0.1 and runespec do. M5
asked for Rossberg's module items run against HaMLet and M10 for the
corpus with HaMLet's verdict per row; this directory is both, started at
M3's scale (the oracle runs every program here in well under a second).

    sh tests/spec/defects/run.sh [--runespec BIN] [--sml97 "FILES"]
       [--rune-layer "FILES"] [--rune BIN] [--vm BIN] [--hamlet CMD]
       [--out DIR] [--only SUBSTRING]

runs every `*.sml` of this directory through Rune (`bin/rune-stack` and
`bin/runevm-stack --checked`), HaMLet (`tests/spec/oracle-hamlet.sh`, batch
mode) and runespec twice, over `spec/sml97/{core,modules,programs}.rs`
alone (the sml97 layer: the book, or HaMLet's reading where the book is
silent) and with `spec/rune/rune.rs` over them (the Rune layer), one
program at a time under a 2 GB address-space limit, nice 19 and a 120 s
timeout, and prints one line per program

    name | book | fix | Rune | HaMLet | runespec sml97 | runespec +rune

The same table with the item of each program is `results.md`, written on
every run with the date and the commit; the oracles' output is kept under
`tests/out/spec/defects/` (`NAME.rune.*`, `NAME.hamlet.*`, `NAME.sml97.*`,
`NAME.layer.*`; HaMLet's unrewritten output under `raw/`). The script
exits 0 when the runespec +rune verdict of every program is the one
`expected.txt` records; `make check-spec` will run it (M10). A run takes
60 to 85 s on this machine (HaMLet about one second per program, half of
the total; runespec about 0.3 s per layer; Rune 0.2 s).

A verdict is one of `accept` (elaborated, ran, printed nothing),
`prints:TEXT` (the first line of standard output), `reject(KIND)` (exit 2,
or a failed compilation, with a first `error:` line whose kind is
`tests/spec/normalise.sh`'s through `tests/spec/kinds.txt`) or
`raise(NAME)` (an uncaught exception), with the suffixes `+prints:TEXT`
when a rejection or exception came after output and `+warn(KIND,...)` for
the kinds of the warnings. Two columns are not from a run: `book` is the
Definition's literal verdict as the program's header reads it, and `fix`
the verdict under Rossberg's proposed fix; where the book admits two
parses or derivations the header writes `ambiguous(V1/V2)`, where it has
no meaning `ill-defined`, where the dynamic semantics may go either way
`nondeterministic(V1/V2)`. The header of every program is

    (* Item: SECTION [CLASS]. "Rossberg's wording".
       Book: VERDICT -- why.
       Fix:  VERDICT -- why, and what HaMLet does.
       Tests: what the program exercises. *)

and `run.sh` reads the two verdict tokens from it.

`expected.txt` (`NAME<TAB>VERDICT<TAB>RULE`) records what the runespec
+rune run should give, by three rules its header states: **A**, the book
decides and Rossberg's item is a complaint, not a change any oracle made
(the book's verdict); **B**, the book is defective and the sml97 layer
follows HaMLet, which implements the fix (the fix's verdict); **C**, the
Rune layer takes Rune's reading (`docs/language.md`, Deviations;
`spec/rune/rune.rs`, the reading named in the line's comment). Since M10
every line holds and `make check-spec` runs `run.sh` (`-j N`: the
programs N at a time, the table in file order), so a `MISMATCH` fails the
check; the six mismatches M3 recorded are settled below, each by a
reading of a layer or a fix of the engine.

## The programs

Rossberg's list has 52 items: 3 major, 28 minor, 16 pedantic and 5 typos.
36 of them can be exhibited by a program and have one here, 39 programs
in all (two items get two programs: the arity side conditions of rules 64
and 78, and the two halves of the `where type ... and type` item): 4
major, 28 minor, 4 pedantic, 3 typos. The columns are those of
`results.md` of 2026-10-17 (commit 88f41df7; HaMLet 2.0.1, the MLton
build).

| Program | Item | Book | Fix | Rune | HaMLet | runespec sml97 | runespec +rune |
|---|---|---|---|---|---|---|---|
| major_fun_case_lookahead | Appendix B (major) | prints:2 | reject(syntax) | reject(syntax) | reject(syntax) | prints:2 | prints:2 |
| major_overloading_division | Appendix E (major) | ambiguous(prints:ok/reject(type-mismatch)) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| major_wheretype_and | Appendix A, Figure 19 (major) | prints:ok | reject(syntax) | prints:ok | prints:ok | prints:ok | prints:ok |
| major_wheretype_and_sigbind | Appendix A, Figure 19 (major) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_abstype_eq_backdoor | Section 4.9 (minor) | prints:true | reject(equality-type) | prints:true | prints:true | prints:true | prints:true |
| minor_abstype_principal | Section 4.9 (minor) | prints:true | reject(equality-type) | reject(equality-type) | reject(type-mismatch) | reject(equality-type) | reject(equality-type) |
| minor_cr_formatting | Section 2.5 (minor) | reject(lexical) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_datbind_free_tyvar | Section 2.9 (minor) | prints:unsound | reject(unbound-tyvar) | reject(unbound-tyvar) | reject(unbound-tyvar) | reject(unbound-tyvar) | reject(unbound-tyvar) |
| minor_flexrecord_context | Section 4.11, item 1 (minor) | prints:1 | reject(flex-record) | prints:1 | reject(flex-record) | reject(flex-record) | prints:1 |
| minor_functor_principal | Section 5.7 (minor) | prints:3 | reject(type-mismatch) | reject(toplevel-free-tyvar) | reject(type-mismatch) | reject(type-mismatch) | reject(toplevel-free-tyvar) |
| minor_fvalbind_annotations | Appendix A, Figure 17 (minor) | reject(syntax) | prints:5 | prints:5 | prints:5 | prints:5 | prints:5 |
| minor_fvalbind_infix_clause | Appendix B, Figure 21 (minor) | prints:6 | prints:6 | prints:6 | prints:6 | prints:6 | prints:6 |
| minor_g8_undetermined_later | Appendix G.8 (minor) | prints:true | prints:true | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) |
| minor_infix_after_failure | Section 8 (minor) | ambiguous(reject(overload)+prints:12/reject(overload)) | reject(overload)+prints:12 | reject(overload) | reject(type-mismatch) | reject(overload)+prints:12 | reject(overload) |
| minor_initial_state_exnames | Appendix D (minor) | nondeterministic(prints:ok/prints:E-caught-Match) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_local_overload_context | Section 3.4, Figure 6 (minor) | ambiguous(prints:ok/reject(type-mismatch)) | reject(type-mismatch) | prints:ok | reject(type-mismatch) | reject(type-mismatch) | prints:ok |
| minor_nonexpansive_refutable | Section 4.8 (minor) | prints:ok | reject(type-mismatch) | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_op_conbind | Section 2.6 (minor) | ambiguous(reject(syntax)/prints:3) | prints:3 | prints:3 | prints:3 | prints:3 | prints:3 |
| minor_overload_context_bound | Appendix E (minor) | ambiguous(prints:ok/reject(type-mismatch)) | reject(type-mismatch) | reject(type-mismatch) | reject(type-mismatch) | reject(type-mismatch) | reject(type-mismatch) |
| minor_pattern_typed_infix | Appendix B, Figure 22 (minor) | prints:3 | reject(unbound-identifier) | reject(unbound-identifier) | reject(unbound-identifier) | reject(unbound-identifier) | reject(unbound-identifier) |
| minor_precedence_if_orelse | Appendix B (minor) | reject(syntax) | prints:true | prints:true | prints:true | prints:true | prints:true |
| minor_program_semicolon | Section 8 (minor) | ambiguous(reject(overload)+prints:one/reject(overload)) | reject(overload)+prints:one | reject(overload) | reject(type-mismatch) | reject(overload)+prints:one | reject(overload) |
| minor_realisation_arity_sharing | Section 5.7, rules 64 and 78 (minor) | ill-defined | reject(type-arity) | reject(type-arity) | reject(type-arity) | reject(type-arity) | reject(type-arity) |
| minor_realisation_arity_wheretype | Section 5.7, rules 64 and 78 (minor) | ill-defined | reject(type-arity) | reject(type-arity) | reject(type-arity) | reject(type-arity) | reject(type-arity) |
| minor_sharing_scope | Section 3.4, Figure 7 (minor) | ambiguous(prints:ok/reject(unbound-identifier)) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_sig_typedef_and_scope | Appendix A, Figure 19 (minor) | reject(signature-mismatch) | prints:ok | reject(signature-mismatch) | reject(signature-mismatch) | reject(signature-mismatch) | reject(signature-mismatch) |
| minor_strdec_overload_context | Section 3.4, Figure 6 (minor) | ambiguous(prints:ok/reject(type-mismatch)) | reject(type-mismatch) | prints:ok | reject(type-mismatch) | reject(type-mismatch) | prints:ok |
| minor_topdec_sequence_tyvars | Section 3.4, Figure 8 (minor) | ambiguous(prints:ok/reject(toplevel-free-tyvar)) | reject(toplevel-free-tyvar) | reject(unbound-tyvar) | prints:ok | prints:ok | reject(unbound-tyvar) |
| minor_undetermined_toplevel | Section 5.7, rules 87 and 89 (minor) | prints:ok | prints:ok | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) |
| minor_valrec_constructor | Section 4.10, rule 26 (minor) | raise(Bind) | prints:ok | prints:ok | raise(Bind) | raise(Bind) | prints:ok |
| minor_warnings_exception_alias | Section 4.11, item 2, reason 2 (minor) | prints:1+warn(redundant-match) | prints:1 | prints:1+warn(redundant-match) | prints:1 | prints:1 | prints:1+warn(redundant-match) |
| minor_warnings_inconsistent_sig | Section 4.11, item 2, reason 1 (minor) | prints:ok | prints:ok | prints:ok+warn(nonexhaustive-match,redundant-match) | prints:ok | prints:ok | prints:ok |
| pedantic_replication_nondatatype | Section 4.10, rule 18 (pedantic) | prints:1 | reject(datatype-expected) | prints:1 | prints:1 | prints:1 | prints:1 |
| pedantic_rule187_extension | Section 8, rule 187 (pedantic) | prints:no | prints:no | prints:yes | prints:yes | reject(overload)+prints:no | prints:yes |
| pedantic_sig_replication_nondatatype | Section 5.7, rule 72 (pedantic) | prints:ok | reject(datatype-expected) | prints:ok | prints:ok | prints:ok | prints:ok |
| pedantic_valbind_status | Section 2.9 (pedantic) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| typo_compare_result | Appendix E, Figure 27 (typo) | reject(type-mismatch) | prints:lt | prints:lt | prints:lt | prints:lt | prints:lt |
| typo_functor_closure | Section 7.3, rule 182 (typo) | ill-defined | prints:2 | prints:2 | prints:2 | prints:2 | prints:2 |
| typo_topdec_result | Section 7.3, rules 184 to 186 (typo) | ill-defined | prints:2 | prints:2 | prints:2 | prints:2 | prints:2 |

26 rows agree across the four oracle columns; the 13 that do not are
classified below. Three of the `fix` verdicts no oracle implements, so
the column records the proposal alone: `reject(datatype-expected)` for a
replication of a type that is not a datatype (rules 18 and 72, a kind
`tests/spec/kinds.txt` has no entry for), `reject(equality-type)` for the
abstype equality backdoor (Section 4.9, no fix proposed; the column holds
the obvious one), and `reject(syntax)` for a deleted `where type ... and
type` (Appendix A, Figure 19).

## The items skipped

Sixteen items are editorial or classificatory, and no program's verdict
turns on them:

* **Section 2.8, Figure 4, the two `dec` ambiguities** (pedantic): empty
  declarations and the associativity of sequencing give one AST and one
  verdict; the consequence Rossberg points at ("see also section 3") is
  the overloading context, which `minor_strdec_overload_context` and
  `minor_local_overload_context` exhibit.
* **Section 3.4, Figure 6, the `strdec` ambiguities** and **Figure 7, the
  empty and sequenced `spec`s** (pedantic): as above; the sharing scope
  that does turn on it is `minor_sharing_scope`.
* **Section 4.9, Abs needs a context argument** (pedantic): a notational
  point about "new" names; fresh names are new relative to everything.
* **Section 4.10, rule 28's unmatched parenthesis** (typo): the rule reads
  one way.
* **Section 5.7, the realisation notation of rules 64 and 78** (pedantic):
  `{t |-> theta}` for an infinite map; the arity items beside it are run.
* **Section 6.4, APPLY has no access to the state** (pedantic): a matter
  for libraries; nothing in the Core shows it (runespec threads the state
  through APPLY where a primitive needs it, D8).
* **Section 7.2, the triple of the cutdown operator** (typo): a component
  misnamed, read one way.
* **Appendix A, the paragraph on mixed `fvalbind`s** (pedantic): the
  phrases the reformulation rules out are not in the grammar under either
  wording; every oracle rejects `val x = 1 and f y = y`, reading `f y` as
  a constructor-application pattern (runespec and HaMLet: `f` unbound;
  Rune: `y` unbound), never as a function clause.
* **Appendix A, Figure 15, atomic against non-atomic phrases** (pedantic):
  parentheses in the expansions, no program distinguishes the readings.
* **Appendix A, Figure 19, structure sharing is not a derived form**
  (pedantic): a classification; `mod.sharing.structure` of `tests/lang`
  runs the form.
* **Appendix B, its first sentence** (pedantic).
* **Appendix D, consistency of a library's basis** (pedantic).
* **Appendix E, generic overloading classes** and **the equality
  consistency of an extension** (minor): design requests to the
  Definition; Rune's `_overload` is an extension outside the book
  (`tests/spec-skip.txt`, RUNE), and HaMLet's classes are the book's.

HaMLet's manual carries one item more than the 2013 list, the type-name
generativity artefact of `let val r = ref NONE datatype t = C in r := SOME
C end`, which Rossberg withdrew in 2004 (the list's history); it is not
in the corpus.

## Readings the corpus found

In the vocabulary of `tests/spec/hamlet-differential.md`: READING (the
book is open or defective and the oracles chose differently),
BOOK-DECIDED (an oracle is wrong by the book), KIND-GRANULARITY (the same
rejection under a coarser kind), ORACLE-GAP (what runespec's Rune layer
cannot do yet), and one class of this corpus, LAYER (the sml97 layer's
reading 8.interactive runs the top-level declarations after a failing
one, so its verdict carries `+prints:TEXT` where the three batch oracles
stop: `minor_datbind_free_tyvar`, `minor_overload_context_bound`,
`minor_realisation_arity_sharing`, `minor_realisation_arity_wheretype`,
`minor_sig_typedef_and_scope`, `minor_undetermined_toplevel`; the Rune
layer's 8.batch removes the suffix, as designed). The readings R1 to R3
are the differential's; R4 to R8 are new.

**R1. `val rec` over a constructor** (rule 26 against 126;
`minor_valrec_constructor`). HaMLet and the sml97 layer raise `Bind` as
rule 126 reads; Rune and the Rune layer rebind (`126.rebind`, already in
`rune.rs`). Nothing to add.

**R2. The context of a flexible record** (4.11 item 1;
`minor_flexrecord_context`). Rune prints `1`; HaMLet and the sml97 layer
reject. Settled at M10 by reading `4.11.program` of the Rune layer (a row
is closed by the end of the program; a generalised record is resolved by
its uses, which share one label set), replacing `4.11.records`: the Rune
layer prints `1`.

**R3. The type variables of a datbind** (Section 2.9;
`minor_datbind_free_tyvar`). All four reject the top-level case with the
missing restriction; the book as printed accepts it and is unsound. The
corpus adds the exception case under R7.

**R4. Undetermined types in a functor body** (rules 87 to 89 and Section
5.7's principality item; `minor_functor_principal`). Rune and runespec
(`87.free`) reject the functor declaration itself: `id`'s type `'a -> 'a`
holds an undetermined type that leaves a top-level declaration. HaMLet,
which disallows undetermined types at top level since 1.1.1, lets the
functor through and fails only at `B.id true` (`type mismatch on
application`, the item's "failure unifying int and bool"). The book's
formal rules accept the program (rule 2 instantiates at `t`). Three
readings, all rejecting but at different points and kinds. `87.free`'s
text in `modules.rs` says since M10 that rule 89's `tyvars B'' = {}`
reaches into a functor's result, the rule's text. Which rejection an
oracle gives turns out to depend on Figure 8's chain: the five
declarations of the program have no semicolons between them, so under the
book's reading (`8.chain`, the sml97 layer since the rule 187 fix below)
they are one topdec, whose rule 89 checks the functor's type variables
only after `A.id 3` and `B.id true` have determined them, and the layer
now fails at `B.id true` as HaMLet does; Rune reads every declaration as a
topdec of its own (reading `8.declarations` of the Rune layer) and rejects
the functor where it stands.

**R5. The context of overloading resolution** (Appendix E;
`minor_strdec_overload_context`, `minor_local_overload_context`). HaMLet
takes Rossberg's lower bound, the innermost value declaration (its
`ElabCore.sml`: "we choose the innermost value binding"), and rejects
`fun double x = x + x val y = double 2.0` inside a structure or a `local`;
Rune resolves at the end of the top-level declaration and accepts. Both
are within the book (Appendix E's bound is an upper bound; the two parses
of the item give both verdicts). Settled at M10: the sml97 layer's
`E.default` takes HaMLet's bound (`engine declaration`: the overloaded
identifiers and constants of a value declaration are defaulted when it has
elaborated) and rejects the two programs as HaMLet does, and the Rune
layer's reading **`E.topdec`** replaces it ("overloading is resolved at the
end of the top-level declaration", the Deviations row "Overloading").
`minor_overload_context_bound` is not a test of the bound after all:
`val r = let val n = 1 in n + 1.0 end` fails under every bound because an
integer constant is never `real`; every oracle rejects it as a type
mismatch (runespec since M10 with Rune's wording, "no common type for
overloaded operators (int vs real)").

**R6. What a batch program prints before it is rejected** (Chapter 8,
reading `8.batch`; `minor_program_semicolon`). Rune and HaMLet's batch
mode elaborate the whole program before running any of it, so `val ()
= print "one\n"; val bad = true + 1;` prints nothing; the Rune layer's
`8.batch` as M3 implemented it ran each top-level declaration as it was
elaborated and printed `one` before stopping. The harness contract
(`tests/spec/README.md`) compares no output on a rejection, so
`tests/run-spec.sh` cannot see this; the corpus can. Settled at M10:
`8.batch`'s text says Rune's is elaborate-then-run, and the engine's
`stop` form elaborates every topdec first (rules 87-89, each settling as
before) and hands the Programs rules the derivations it already has
(`specmain.sml`, the memo), so nothing runs before the last declaration
has elaborated and a rejected program prints nothing.

**R7. A `strdec` sequence at top level and an exception's type variable**
(Section 3.4, Figure 8; `minor_topdec_sequence_tyvars`). `exception E of
'a exception E of int` without a semicolon: HaMLet accepts (prints `ok`),
reducing the pair to one `strdec` and checking rule 87's `tyvars E = {}`
on the sum, in which the second `E` hides the first; the sml97 layer as
M3 ran it read the pair as two program-level topdecs and rejected the
first (`toplevel-free-tyvar`); Rune rejects it as a restriction, before
any rule, because the type variables of an exception declaration must be
scoped (`docs/language.md`, `ty.tyvar.explicit`'s note), the same
restriction the differential's R3 records for datbinds. Settled at M10
twice over: the engine's rule 187 fix (below) makes the pair the book's
one topdec `strdec1 topdec2`, whose outer rule 87 checks `tyvars B'' = {}`
on the sum `E1 + B'`, so the sml97 layer now accepts it as HaMLet does
(reading `8.chain`); and the Rune layer reads the pair as two topdecs
(reading `8.declarations`) and its added reading **`2.9.exn-tyvars`**
rejects the first `E` where it stands (`unbound-tyvar`), Rune's verdict.

**R8. Redundancy of an aliased exception constructor** (4.11 item 2,
reason 2; `minor_warnings_exception_alias`). The book asks irredundancy of
every match, and `exception F = E` gives `F` the exception name of `E`
(rule 21), so `case e of E => 1 | F => 2 | _ => 0` has a redundant rule;
Rune reports it (`redundant match rule` at the `F`). HaMLet deliberately
compares exception constructors by their `longvid` alone (Rossberg's fix:
"the Definition should point out that it only requires considering
syntactic equivalence"), and the sml97 layer's restriction `4.11.match`
did the same without saying so. Settled at M10: `core.rs` names the sml97
layer's choice (reading **`4.11.exn-syntactic`**, Rossberg's fix, HaMLet)
and the Rune layer replaces it with **`4.11.exn-names`** (an exception
constructor pattern is known by its exception name, so an alias by rule
21 is redundant after the original; the engine follows the aliases a
program declares); the Deviations table of `docs/language.md` has the row
"Exception aliases".

**BOOK-DECIDED, runespec, restriction 2.9.bindings**
(`pedantic_valbind_status`). `datatype t = C val C = C and C = C` is
legal: a constructor in a pattern binds nothing, so the valbind binds no
identifier twice. Rune and HaMLet (whose `SyntacticRestrictionsCore` is a
pass with identifier status, as its manual says this item requires)
accept; runespec rejected it with `duplicate variable 'C' in val
declaration`, checking the restriction on the identifiers of the patterns
without their status: an oracle bug of the sml97 layer, in both runs.
Fixed at M10 in the engine, not in a layer: the check moved from the
parsers to the derivation at the end of the top-level declaration
(`specexhaust.sml`, `duplicateBinding`), where the VE of each pattern of
rule 25's chain, empty for a constructor pattern by rule 35, is compared
with the rest's.

**BOOK-DECIDED, runespec, rule 187** (`pedantic_rule187_extension`, and
the probe `val s = "no"; val w = true + 1 val s = "yes"; val () = print
s;`, which the sml97 layer answers `yes`). Rule 187 says a top-level
declaration that fails to elaborate has no effect, and the topdec here
is `val w = ... val s = "yes"` as a whole (as `strdec1 topdec2` or as one
`strdec`, either way one topdec of the program). The sml97 layer's
interactive reading skipped the failing `val w` and let `val s = "yes"`
take effect, so it printed `yes` where the book prints `no`; the Rune
layer stops at the failure, so the bug was masked there. Fixed at M10 in
the engine: the reference parser flattened Figure 8's chain `strdec
<topdec>` into one program-level topdec per declaration; it now flags the
members of a chain (`specparse.sml`, `topdecsOf`) and the driver nests
them back as the book's one topdec (`specmain.sml`, `chains`), every
member still settling on its own; the sml97 layer prints `no`.

**`E.negation`** (`pedantic_rule187_extension`). Rune and HaMLet type `~`
at `word` and print `yes`; the sml97 layer rejects `~ 0w1` (`overloaded
operator not defined at type word`, Figure 27 as printed) and, since the
rule 187 fix, prints `no`, the book's verdict; the Rune layer's `basis
overloading` entry of `~` at `num` (reading `E.negation`, M7) prints
`yes`. The text of `E.negation` in `core.rs` no longer claims HaMLet
rejects `~` at `word` (it accepts it, `StaticLibrary.sml:125`, the
differential's `ty.overload.default_wordneg` row, and this program).

**READING, the warnings of an inconsistent signature** (4.11 item 2,
reason 1; `minor_warnings_inconsistent_sig`). All four accept; Rune warns
twice on `fun f X.A = 1 | f X.C = 2` (the match is not exhaustive, `B`
missing, and the rule `X.C` is redundant), checking the match against
the constructors of `t`, while HaMLet and runespec warn nothing. The book
cannot say which is right (G.9); nothing for a layer, the row records
what "meaningless" looks like.

**READING, G.8** (`minor_undetermined_toplevel`,
`minor_g8_undetermined_later`). The book's formal rules accept both
programs and all four oracles reject them: Rune's `ty.infer.valuerestriction`,
HaMLet's option (2) since 1.1.1, runespec's `87.free`. The one place the
corpus found every oracle on the side of a comment against the rules; no
disagreement among the oracles.

**KIND-GRANULARITY, HaMLet** (`minor_abstype_principal`,
`minor_infix_after_failure`, `minor_program_semicolon`,
`minor_functor_principal`): `type mismatch on application` where the
other three say `equality-type` or `overload`, as the differential's 14
rows; and in `minor_functor_principal` the kind difference is R4's.

**The sml97 layer keeps infix status across a failed program** (Section
8's infix item, `minor_infix_after_failure`): the sml97 run prints `12`
after the rejection, so an `infix` directive of a program whose
elaboration fails stays in force, HaMLet's resolution; the batch oracles
cannot show it. Not a disagreement, a fact the corpus records.

**The Rune note on `a andalso if b then c else d orelse e`** is stale:
`~/notes/grok/ambiguities.md` §4 says Rune's parser rejects the phrase;
`minor_precedence_if_orelse` shows Rune accepts it and prints `true`, as
HaMLet and runespec do.

## What M10 put in the Rune layer, in one list

`4.11.program` (R2), `E.topdec` with `E.default` narrowed to HaMLet's
bound (R5), `8.batch` refined to elaborate-then-run (R6),
`2.9.exn-tyvars` and `8.declarations` against the chain of Figure 8,
which the sml97 layer's `8.chain` nests as one topdec (R4, R7),
`4.11.exn-syntactic` in the sml97 layer and `4.11.exn-names` in the Rune
layer (R8), the note on `87.free` and functors (R4); and two engine fixes
outside any layer, the status-aware `2.9.bindings` check and the failure
of a whole topdec under rule 187. Every line of `expected.txt` holds and
`run.sh` exits 0 (`spec/notes/M10-deviations.md`; the readings are rows
of `docs/generated/spec/deviations.md`).
