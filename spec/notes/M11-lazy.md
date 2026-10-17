# M11: lazy evaluation end to end

Milestone M11 of `docs/plans/specification.md` (decision D13): the lazy
layer `spec/ext/lazy.rs`, written at M2-M6 as text, run end to end by the
reference interpreter: its surface syntax (SML/NJ's `lazy` keyword:
`datatype lazy`, `fun lazy`, `val lazy`, `val rec lazy`) parsed by the
reference parser of M6 from the layer's own derived lines, its five rules
run by the engine with the thunk in the state and packets through the
pattern judgements, and its ten programs (`tests/spec/ext/lazy`, with
SML/NJ 110.99.9's outputs as `.expected`) passing through the oracle. This
note records what the engine and the parser needed beyond the text, how
each of the five items `spec/ext/README.md` listed was met, the programs'
results, and where SML/NJ and the rules part. The language is in
`docs/spec.md` (`derived`, `convention`, `basis`); everything below was
produced on 2026-10-17 by `bin/runespec-mlton`.

## The parser: the derived forms as productions

The layer's derived section was restructured so that the loader reads each
form (before M11 the ten programs stopped at `datatype lazy`, which no
production read: `spec/notes/M6-parser.md`):

| form | how the parser takes it |
|---|---|
| `val lazy pat = exp <and valbind>` | the one-line form, a production of `valbind`; rewritten to `pat = $ (case exp of $ vid => vid)` |
| `datbind ::= lazy tyvarseq tycon = conbind <and datbind>` | a one-line form of the class `datbind` (the layer's line used to be a `dec` form with the members `datbind1 and lazy ... and datbind2` written out, which the loader read as one production requiring both neighbours); the member becomes `tyvarseq tycon! = conbind!` and the declaration gains `withtype tyvarseq tycon = tyvarseq tycon! susp`, expanded as Appendix A expands a withtype (`specparse.sml`, `lazyDatatype`) |
| `fun lazy` | the multi-line `fvalbind` form, from which `specgrammar.sml` reads the member production `fvalbind ::= lazy fclauses <and fvalbind>` beside Figure 21's, as it reads Figure 21's from Figure 17's; a lazy member `f` becomes the wrapper `f x1 ... xn <: ty> = $ (f! x1 ... xn)` and the clauses of `f!` with each body `e` as `case e of $ v => v` (the forced clauses carry no `: ty`: it is the suspension's) |
| `val rec lazy` | marked `context`, the loader extension of M11: a derived form the parser rewrites over productions the grammar has (`valbind ::= rec valbind` and the lazy `valbind`), adding none; `specparse.sml`'s `valDec` takes the lazy members out of the chain and builds the paper's Figure 5, `local val c1 = ref ($ (raise Bind)) ... in val v1 = $ (case c1 of ref ($ v) => v) ...; <val rec valbind>; val _ = (c1 := $ (case e1 of $ v => v); ...) end` |
| the four constructor forms | marked `context`; applied where a constructor of a lazy datatype is used: `(fn x => $ (C! x))` or `($ C!)` in an expression, `$ (C! p)` or `($ C!)` in a pattern, also for an infixed constructor |

**The table of lazy constructors** (`specparse.sml`, `lazyEnv`) is filled
at the rewrite, with a scope stack, and not by the elaboration of the
datatype: the parser converts each top-level declaration's tree to the
rules' phrase terms in textual order and the engine elaborates it
afterwards, so the uses inside a functor body, a `let` or a `local` are
converted before the datatype that declares them could be elaborated
(`lazy.functor_stream` declares and uses `Cons` inside one functor). The
scopes are those of Sections 2.6 and 3.3: a `let`, a `local` and a
`struct` end one; a structure binding carries its body's constructors
under its name, so `S.Th` is rewritten through the path; `open` brings a
structure's in; a functor's are those its body declares, carried by its
applications (`structure I = Stream (...)`); a strict `datatype` or
`exception` of the same name shadows. This is the precedent of
`sigTable`, the parser's table of signatures for Figure 19's sharing, and
of SML/NJ, which marks the constructors lazy in its static environment and
expands after fixity resolution. The twins are named `tycon!`, `vid!`,
`f!`, which no program can write (SML/NJ prints `t!`); the cells and the
variables of the rewritings are `%cell1`, `%force2`, `%arg3`
(`fromast.sml`'s `freshName`). `$` and `lazy` are reserved by the layer's
`syntax` line alone: without the layer both are identifiers and every
lazy program is a syntax error at its first `lazy`.

What the loader gained: the `context` word after a derived form's class
(`rsparse.sml`, `parseDerived`; `rules.sml`), reported by the census as
`rewritten in context` and typeset like the others (`latex.sml`), and the
`; also over ...` clause of the packet convention (below). The census of
the layer over the sml97 files: 270 productions over 56 nonterminals, 36
derived forms read, 5 rewritten in context, 0 not read, 0 loader warnings;
`adds 36, replaces 0` (33 lines of the layer and the convention over each
of the three pattern judgements).

## The engine: the five items of spec/ext/README.md

1. **Packets through the pattern judgements.** The layer's line
   `convention packets p : Pack except rule 104 ; also over the pattern
   judgements atpat, patrow and pat, ...` is read by the loader: the phrase
   classes after the `;` name judgements of the current semantics, which are
   marked `packets` and whose result gains `p` (`VE/FAIL` becomes
   `VE/p/FAIL`; `rsparse.sml`, `parseConvention`). The engine's expansion of
   the convention then applies as it does to the expression judgements: a
   member whose output pattern rejects a packet returns the packet, so a
   packet from the body of a suspension that rule L5 evaluates is the result
   of the match, and through rules 139-149, 109-113 and 124-125 of the
   application or binding that forced it. Nothing of `core.rs` is edited;
   `--check-spec` prints the three judgements `[state] [packets]`.
2. **The class discipline of `s(a)`.** `Thunk` is a sort of the unifier
   (`specunify.sml`, `checkerOf`): the pair of an `atexp` phrase and an
   `Env`, which no value is; and `Val` rejects it. So rule L4's `s(a) = v`,
   `v` of sort Val, fails on a cell holding a thunk and L5's `s(a) = (atexp,
   E')` fails on a value, by the sorted-metavariable mechanism alone: no
   side condition was added to either rule. The lookup `s(a)` is the
   existing `lookup` of a State by an address.
3. **The update and Lazy.raise.** L5's third premise is written with the
   state `s' + {a |-> v}` as its input, which the loader already took as a
   modification of the state metavariable; the cell is updated before the
   match. When the body raises, its premise delivers a packet, the sort of
   `v` rejects it, the convention concludes L5 with the packet and the state
   `s'` the body left, in which the cell still holds the thunk
   (`lazy.raise_again`: attempts 1 and 2 raise, 3 memoises).
4. **4.7's nonexpansive.** `Builtins.nonexpansive` gains the clause `$ atexp`
   is non-expansive iff `atexp` is (reading 4.7.suspension): `val s = $ nil`
   elaborates at `int list susp` and `string list susp` in one program, and
   `val r = $ (ref nil)` is rejected at top level as a declaration with a
   type variable that cannot be generalised (rule 87's `tyvars B'' = {}`).
5. **The basis entries.** `tyname susp : 1` (no equality) and the two `TE0`
   lines build as the book's do; `define susp : TyName builtin` resolves in
   a rule's `tau susp` to the type name of the entry (`Builtins.resolve`
   falls through to the basis's type names by name). `Nil = Nil` on a lazy
   datatype is rejected: `type 'a stream!#N susp does not admit equality`.
   One more thing was needed here: the harness runs every program over the
   image of the library (`tests/out/spec/basis.img`), written over the sml97
   files and the Rune layer, whose bases replace the ones built from the
   spec's entries, and a type name made before the image is read would share
   its number with one of the library's. `Basis.supplement` (called from
   `specmain.sml` after `Image.read`) adds the entries the image's bases lack,
   making the type name afresh after the image has restored the counter,
   joining `T` of the static basis and the TE of both; nothing else of the
   image is touched.
6. **`tail rule L4, L5`.** Both fit the shape as written (`--check-spec`: 35
   rules declared, 35 of the shape, `L4 L5` among them); no change.

Also needed, found by running: the forcing pattern `$ atpat` binds what its
pattern binds (`Builtins.patVars`, for reading 126.rebind's variables, and
the parser's own `patVars` for the restrictions of 2.9) and is as
exhaustive as its pattern (`specexhaust.sml`: every suspension forces to a
value of the pattern's type, as a `ref` pattern is); `pretty.sml` prints
the two kernel forms.

## The programs

    sh tests/spec/ext/run-ext.sh tests/spec/ext/lazy spec/ext/lazy.rs

| program | result |
|---|---|
| `lazy.force_twice` | pass |
| `lazy.fun_mutual` | pass |
| `lazy.functor_stream` | pass |
| `lazy.need_vs_name` | pass |
| `lazy.pattern_clause` | pass |
| `lazy.raise_again` | pass |
| `lazy.stream_ones` | pass |
| `lazy.susp_in_ref` | pass |
| `lazy.take_stream` | pass |
| `lazy.val_pattern` | pass |

`run-ext: lazy: passed 10, failed 0`, each `.expected` byte for byte, exit
0, no warning and nothing on standard error; the same over the prelude
alone (a run without `--image`, from `spec/sml97/prelude.sml`) and over
the image.

**Where SML/NJ and the rules part** (reading Lazy.order; the README of the
programs): the paper's three-clause `cutoff 0 xs = [] | cutoff n Nil = [] |
cutoff n (Cons (x, xs)) = ...` run over `map trace (countdown 4)` prints
`computing 4`, `computing 3`, `computing 2` and `got 3` under the rules
(rules 109-111 try the clauses in order; the first matches `cutoff 0 xs`
without reaching the forcing pattern), where SML/NJ 110.99.9 prints
`computing 1` as well, its match compiler examining the stream before the
integer. The ten programs test their count before their stream so that
both agree, and none of the `.expected` depends on the order; the
divergence stands as the reading says, and no rule was weakened.

Probes beyond the ten (not committed): a lazy datatype in a structure used
through its path and after `open`; one in a `let` and in a `local`; an
infixed lazy constructor (`infix 5 :::`); `val rec lazy` with a strict
member between two lazy ones; `fun lazy` with a result type; all run as
SML/NJ's reading of the paper says.

## The document and the provers

`bin/runespec-mlton spec/sml97/core.rs spec/sml97/modules.rs
spec/sml97/programs.rs spec/ext/lazy.rs --latex` typesets the layer as a
section of its own (M8's backend: its grammar, objects, rules L1-L5 with
their comments, the eight derived forms in one figure with `datbind` as a
group, the type environment entries, the six readings). `make spec` leaves
`spec/generated` and `src/spec/prims_apply.sml` as they were. The HOL4
export of the layer under its labels is M9's backend, which had not landed
on `runespec` when this merged: M3's `--hol` takes numbers only (`--hol
L1,L2`: `cannot read the rule set`) and, with the layer loaded, stops on the
layer's objects (`a term of unknown class needs a HOL type`), so the export
is open for M9.

## check-spec

    make check-spec RUNESPEC=bin/runespec-mlton JOBS=4

with the lazy layer's `run-ext` as a step beside the or-pattern layer's,
and the ten lazy programs listed in `tests/spec/parse-differences.txt`
(the spec parser accepts them, Rune's rejects them at `datatype lazy`: an
extension, as the or-pattern programs are). On 2026-10-17, after the
merge of `runespec` (M8's texnames fix), 135 s wall: the six loader
censuses with 0 loader warnings (the sml97 files on the self-hosted
`bin/runespec`, the Rune layer and the four extensions on the MLton
build), `src/spec/prims_apply.sml`, `spec/generated/hol` and
`spec/generated/doc/spec.tex` as the tool gives them, the document check,
the image, the harness (`run-spec: passed 296, failed 0, expected failures
1, skipped 41, holes 0`), the differential (`parse-compare: identical 334,
explained 16, unexplained 0, stale 0`: the 6 of M6 and the 10 lazy
programs), `run-ext: orpat: passed 2, failed 0` and `run-ext: lazy: passed
10, failed 0`; exit 0.

The three host builds of `runespec` beside MLton's, built once each after
the merge (`make bin/runespec-smlnj-legacy`, 27 s with SML/NJ's usual
polyEqual warnings; `make bin/runespec-polyml`, 9 s; `make
bin/runespec-mlkit`, 210 s), each run `lazy.force_twice` over the image to
its `.expected` and give the layer's census as the MLton build does (270
productions, 36 derived forms read, 5 rewritten in context, 0 loader
warnings).

**The merge of M10** (`runespec` acb0e17c, Rune's deviations as a layer,
the static pre-pass and the chain readings) conflicted in two places,
both kept with both sides' intent: the Makefile's check-spec gains the
lazy run-ext step and M10's defects-corpus step, and `specparse.sml`'s
`exception exbind` case runs M10's `checkExbindTyvars` beside the layer's
shadowing. M10's exhibits list (`tests/spec/appendix-b-exhibits.txt`, the
Appendix B cases each program exhibits) gains the ten lazy programs, which
now parse, and `docs/generated/spec/appendix-b.md` with it (343 programs;
`lazy.val_pattern` among A16's). check-spec after the merge, 250 s wall,
exit 0: `run-spec: passed 297, failed 0, expected failures 0, skipped 41,
holes 0`; `parse-compare: identical 334, explained 16, unexplained 0,
stale 0` (the exhibits list as the parsers exhibit); `run-ext: orpat:
passed 2, failed 0`; `run-ext: lazy: passed 10, failed 0`; `defects: 39
programs, 39 as expected, 0 not`.

## What is open

The HOL4 export of the layer under its labels (M9); `datatype lazy` in a
signature and `abstype lazy`, which the layer does not give (the parser
rejects the latter); a datatype replication of a lazy datatype, which
copies the strict twin since the lazy name is a type abbreviation after
the rewriting; the explicit type variables of a `val rec lazy`, which the
rewriting scopes at the binding of the suspensions and at the strict
members, not at the assignment (the form as written).
