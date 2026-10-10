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
`spec/rune/rune.rs`), whether or not the layer carries it yet (Rune's
verdict). Today 33 of the 39 lines hold and 6 are `MISMATCH` lines of the
run; each is an item of *Readings the corpus found* below.

## The programs

Rossberg's list has 52 items: 3 major, 28 minor, 16 pedantic and 5 typos.
36 of them can be exhibited by a program and have one here, 39 programs
in all (two items get two programs: the arity side conditions of rules 64
and 78, and the two halves of the `where type ... and type` item): 4
major, 28 minor, 4 pedantic, 3 typos. The columns are those of
`results.md` of 2026-10-10 (commit f03e6f55; HaMLet 2.0.1, the MLton
build).

| Program | Item | Book | Fix | Rune | HaMLet | runespec sml97 | runespec +rune |
|---|---|---|---|---|---|---|---|
| major_fun_case_lookahead | Appendix B (major) | prints:2 | reject(syntax) | reject(syntax) | reject(syntax) | reject(syntax) | reject(syntax) |
| major_overloading_division | Appendix E (major) | ambiguous(prints:ok/reject(type-mismatch)) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| major_wheretype_and | Appendix A, Figure 19 (major) | prints:ok | reject(syntax) | prints:ok | prints:ok | prints:ok | prints:ok |
| major_wheretype_and_sigbind | Appendix A, Figure 19 (major) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_abstype_eq_backdoor | Section 4.9 (minor) | prints:true | reject(equality-type) | prints:true | prints:true | prints:true | prints:true |
| minor_abstype_principal | Section 4.9 (minor) | prints:true | reject(equality-type) | reject(equality-type) | reject(type-mismatch) | reject(equality-type) | reject(equality-type) |
| minor_cr_formatting | Section 2.5 (minor) | reject(lexical) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_datbind_free_tyvar | Section 2.9 (minor) | prints:unsound | reject(unbound-tyvar) | reject(unbound-tyvar) | reject(unbound-tyvar) | reject(unbound-tyvar)+prints:unsound | reject(unbound-tyvar) |
| minor_flexrecord_context | Section 4.11, item 1 (minor) | prints:1 | reject(flex-record) | prints:1 | reject(flex-record) | reject(flex-record) | reject(flex-record) |
| minor_functor_principal | Section 5.7 (minor) | prints:3 | reject(type-mismatch) | reject(toplevel-free-tyvar) | reject(type-mismatch) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) |
| minor_fvalbind_annotations | Appendix A, Figure 17 (minor) | reject(syntax) | prints:5 | prints:5 | prints:5 | prints:5 | prints:5 |
| minor_fvalbind_infix_clause | Appendix B, Figure 21 (minor) | prints:6 | prints:6 | prints:6 | prints:6 | prints:6 | prints:6 |
| minor_g8_undetermined_later | Appendix G.8 (minor) | prints:true | prints:true | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) |
| minor_infix_after_failure | Section 8 (minor) | ambiguous(reject(overload)+prints:12/reject(overload)) | reject(overload)+prints:12 | reject(overload) | reject(type-mismatch) | reject(overload)+prints:12 | reject(overload) |
| minor_initial_state_exnames | Appendix D (minor) | nondeterministic(prints:ok/prints:E-caught-Match) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_local_overload_context | Section 3.4, Figure 6 (minor) | ambiguous(prints:ok/reject(type-mismatch)) | reject(type-mismatch) | prints:ok | reject(type-mismatch) | prints:ok | prints:ok |
| minor_nonexpansive_refutable | Section 4.8 (minor) | prints:ok | reject(type-mismatch) | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_op_conbind | Section 2.6 (minor) | ambiguous(reject(syntax)/prints:3) | prints:3 | prints:3 | prints:3 | prints:3 | prints:3 |
| minor_overload_context_bound | Appendix E (minor) | ambiguous(prints:ok/reject(type-mismatch)) | reject(type-mismatch) | reject(type-mismatch) | reject(type-mismatch) | reject(type-mismatch)+prints:ok | reject(type-mismatch) |
| minor_pattern_typed_infix | Appendix B, Figure 22 (minor) | prints:3 | reject(unbound-identifier) | reject(unbound-identifier) | reject(unbound-identifier) | reject(unbound-identifier) | reject(unbound-identifier) |
| minor_precedence_if_orelse | Appendix B (minor) | reject(syntax) | prints:true | prints:true | prints:true | prints:true | prints:true |
| minor_program_semicolon | Section 8 (minor) | ambiguous(reject(overload)+prints:one/reject(overload)) | reject(overload)+prints:one | reject(overload) | reject(type-mismatch) | reject(overload)+prints:one | reject(overload)+prints:one |
| minor_realisation_arity_sharing | Section 5.7, rules 64 and 78 (minor) | ill-defined | reject(type-arity) | reject(type-arity) | reject(type-arity) | reject(type-arity)+prints:ok | reject(type-arity) |
| minor_realisation_arity_wheretype | Section 5.7, rules 64 and 78 (minor) | ill-defined | reject(type-arity) | reject(type-arity) | reject(type-arity) | reject(type-arity)+prints:ok | reject(type-arity) |
| minor_sharing_scope | Section 3.4, Figure 7 (minor) | ambiguous(prints:ok/reject(unbound-identifier)) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_sig_typedef_and_scope | Appendix A, Figure 19 (minor) | reject(signature-mismatch) | prints:ok | reject(signature-mismatch) | reject(signature-mismatch) | reject(signature-mismatch)+prints:ok | reject(signature-mismatch) |
| minor_strdec_overload_context | Section 3.4, Figure 6 (minor) | ambiguous(prints:ok/reject(type-mismatch)) | reject(type-mismatch) | prints:ok | reject(type-mismatch) | prints:ok | prints:ok |
| minor_topdec_sequence_tyvars | Section 3.4, Figure 8 (minor) | ambiguous(prints:ok/reject(toplevel-free-tyvar)) | reject(toplevel-free-tyvar) | reject(unbound-tyvar) | prints:ok | reject(toplevel-free-tyvar)+prints:ok | reject(toplevel-free-tyvar) |
| minor_undetermined_toplevel | Section 5.7, rules 87 and 89 (minor) | prints:ok | prints:ok | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar)+prints:ok | reject(toplevel-free-tyvar) |
| minor_valrec_constructor | Section 4.10, rule 26 (minor) | raise(Bind) | prints:ok | prints:ok | raise(Bind) | raise(Bind)+prints:ok | prints:ok |
| minor_warnings_exception_alias | Section 4.11, item 2, reason 2 (minor) | prints:1+warn(redundant-match) | prints:1 | prints:1+warn(redundant-match) | prints:1 | prints:1 | prints:1 |
| minor_warnings_inconsistent_sig | Section 4.11, item 2, reason 1 (minor) | prints:ok | prints:ok | prints:ok+warn(nonexhaustive-match,redundant-match) | prints:ok | prints:ok | prints:ok |
| pedantic_replication_nondatatype | Section 4.10, rule 18 (pedantic) | prints:1 | reject(datatype-expected) | prints:1 | prints:1 | prints:1 | prints:1 |
| pedantic_rule187_extension | Section 8, rule 187 (pedantic) | prints:no | prints:no | prints:yes | prints:yes | reject(overload)+prints:yes | reject(overload) |
| pedantic_sig_replication_nondatatype | Section 5.7, rule 72 (pedantic) | prints:ok | reject(datatype-expected) | prints:ok | prints:ok | prints:ok | prints:ok |
| pedantic_valbind_status | Section 2.9 (pedantic) | prints:ok | prints:ok | prints:ok | prints:ok | reject(duplicate-variable)+prints:ok | reject(duplicate-variable) |
| typo_compare_result | Appendix E, Figure 27 (typo) | reject(type-mismatch) | prints:lt | prints:lt | prints:lt | prints:lt | prints:lt |
| typo_functor_closure | Section 7.3, rule 182 (typo) | ill-defined | prints:2 | prints:2 | prints:2 | prints:2 | prints:2 |
| typo_topdec_result | Section 7.3, rules 184 to 186 (typo) | ill-defined | prints:2 | prints:2 | prints:2 | prints:2 | prints:2 |

20 rows agree across the four oracle columns; the 19 that do not are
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
`minor_flexrecord_context`). Rune prints `1`; HaMLet, the sml97 layer and
the Rune layer reject. MISMATCH: M10 puts the differential's proposed
`4.11.program` into `rune.rs` (a row is closed by the end of the program;
a generalised record resolved by its uses), replacing `4.11.records`.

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
readings, all rejecting but at different points and kinds. The Rune layer
has Rune's already; `rune.rs` should say in `87.free`'s text that it
reaches into a functor's result signature, where HaMLet's check does not.

**R5. The context of overloading resolution** (Appendix E;
`minor_strdec_overload_context`, `minor_local_overload_context`). HaMLet
takes Rossberg's lower bound, the smallest enclosing core declaration, and
rejects `fun double x = x + x val y = double 2.0` inside a structure or a
`local`; Rune resolves at the end of the top-level declaration and
accepts; the sml97 layer's `E.default` does the same as Rune, not as
HaMLet, although the book is silent and the roadmap's rule is HaMLet's
reading there. Both are within the book (Appendix E's bound is an upper
bound; the two parses of the item give both verdicts). M10: the sml97
layer's `E.default` takes HaMLet's bound (the smallest enclosing core
declaration; `minor_overload_context_bound` shows all four already agree
on that for a constant inside `let`), and the Rune layer carries a new
reading, proposed name **`E.topdec`**: "an overloaded identifier or
constant is resolved, and defaulted, at the end of the enclosing
top-level declaration" (the Deviations row "Overloading").

**R6. What a batch program prints before it is rejected** (Chapter 8,
reading `8.batch`; `minor_program_semicolon`). Rune and HaMLet's batch
mode elaborate the whole program before running any of it, so `val ()
= print "one\n"; val bad = true + 1;` prints nothing; the Rune layer's
`8.batch` as implemented runs each top-level declaration as it is
elaborated and prints `one` before stopping. MISMATCH, by rule C. The
harness contract (`tests/spec/README.md`) compares no output on a
rejection, so `tests/run-spec.sh` cannot see this; the corpus can. M10:
`8.batch`'s text says which it is; Rune's is elaborate-then-run, and the
engine's `stop` form would need to defer evaluation of a program's
topdecs until its last one elaborates (or the Rune layer declares the
output before a rejection unspecified, and this verdict's `+prints` is
dropped by `run.sh` for the batch columns).

**R7. A `strdec` sequence at top level and an exception's type variable**
(Section 3.4, Figure 8; `minor_topdec_sequence_tyvars`). `exception E of
'a exception E of int` without a semicolon: HaMLet accepts (prints `ok`),
reducing the pair to one `strdec` and checking rule 87's `tyvars E = {}`
on the sum, in which the second `E` hides the first; the sml97 layer and
the Rune layer read it as `strdec1 topdec2` and reject the first
(`toplevel-free-tyvar`); Rune rejects it as a restriction, before any
rule, because the type variables of an exception declaration must be
bound (`docs/language.md`, `ty.tyvar.explicit`'s note: by the tyvarseq,
an enclosing value declaration, or implicitly in a specification), the
same restriction the differential's R3 records for datbinds. MISMATCH, by
rule C, on the kind alone (`unbound-tyvar` against
`toplevel-free-tyvar`). M10: the Rune layer extends `4.4.closed` (the
roadmap's `4.4.scoped`) to exbinds, proposed name **`2.9.exn-tyvars`**: "a
type variable of an exbind is bound by an enclosing value declaration
(4.6) or is an error", and `modules.rs`'s Figure 8 production says which
reduction it takes (today: `strdec1 topdec2`, HaMLet's being the other).

**R8. Redundancy of an aliased exception constructor** (4.11 item 2,
reason 2; `minor_warnings_exception_alias`). The book asks irredundancy of
every match, and `exception F = E` gives `F` the exception name of `E`
(rule 21), so `case e of E => 1 | F => 2 | _ => 0` has a redundant rule;
Rune reports it (`redundant match rule` at the `F`). HaMLet deliberately
compares exception constructors by their `longvid` alone (Rossberg's fix:
"the Definition should point out that it only requires considering
syntactic equivalence"), and the sml97 layer's restriction `4.11.match`
does the same without saying so. MISMATCH, by rule A, on the warning
alone. M10: `core.rs` names the sml97 layer's choice (reading
**`4.11.exn-syntactic`**, Rossberg's fix, HaMLet) and the Rune layer
replaces it with **`4.11.exn-names`**: "two exception constructor patterns
are the same when they denote the same exception name in C, so an alias
by rule 21 is redundant" (the `ty.exhaustive` row of `docs/language.md`
should say Rune does this; today it says only "redundant rules in any
match including handle").

**BOOK-DECIDED, runespec, restriction 2.9.bindings**
(`pedantic_valbind_status`). `datatype t = C val C = C and C = C` is
legal: a constructor in a pattern binds nothing, so the valbind binds no
identifier twice. Rune and HaMLet (whose `SyntacticRestrictionsCore` is a
pass with identifier status, as its manual says this item requires)
accept; runespec rejects it with `duplicate variable 'C' in val
declaration`, checking the restriction on the identifiers of the patterns
without their status. MISMATCH, by rule A: an oracle bug of the sml97
layer, in both runs. The fix is in the engine's check for
`2.9.bindings`, not in a layer: consult `C` for the status of each `vid`
as rule 35 does.

**BOOK-DECIDED, runespec, rule 187** (`pedantic_rule187_extension`, and
the probe `val s = "no"; val w = true + 1 val s = "yes"; val () = print
s;`, which the sml97 layer answers `yes`). Rule 187 says a top-level
declaration that fails to elaborate has no effect, and the topdec here
is `val w = ... val s = "yes"` as a whole (as `strdec1 topdec2` or as one
`strdec`, either way one topdec of the program). The sml97 layer's
interactive reading skips the failing `val w` and lets `val s = "yes"`
take effect, so it prints `yes` where the book prints `no`. The Rune
layer stops at the failure, so the bug is masked there. An engine bug in
the way rules 184 to 189 are run (the failure of a `strdec` inside a
topdec must fail the topdec), independent of the reading.

**ORACLE-GAP, `E.negation`** (`pedantic_rule187_extension`). Rune and
HaMLet type `~` at `word` and print `yes`; both runespec runs reject `~
0w1` (`overloaded operator not defined at type word`): the Rune layer does
not yet replace the `basis overloading` entry of `~`, as `rune.rs`'s tail
comment plans. MISMATCH, by rule C. M10 does what the comment says. The
text of `E.negation` in `core.rs` ("as HaMLet rejects it") is wrong:
HaMLet accepts `~` at `word` (`StaticLibrary.sml:125`, the differential's
`ty.overload.default_wordneg` row, and this program), and should be
corrected with the reading.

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

## What M10 puts in the Rune layer, in one list

`4.11.program` (R2), `E.topdec` with `E.default` narrowed to HaMLet's
bound (R5), the text of `8.batch` on output before a rejection (R6),
`2.9.exn-tyvars` and the Figure 8 reduction named (R7),
`4.11.exn-syntactic` in the sml97 layer and `4.11.exn-names` in the Rune
layer (R8), the `~` entry of `basis overloading` (`E.negation`), and the
note on `87.free` and functors (R4); and two engine fixes outside any
layer, the status-aware `2.9.bindings` check and the failure of a whole
topdec under rule 187. When those are in, every line of `expected.txt`
holds and `run.sh` exits 0.
