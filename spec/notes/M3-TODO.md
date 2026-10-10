# M3 items found while loading the whole book (spec/sml97/core.rs, modules.rs, programs.rs)

The prototype engine (copied from the H1 calibration prototype; the one
change of M2 is three builtins, item 14) runs the 20 + 4 calibration
programs with the whole book loaded: 21 of 24 pass, the same 21 as on
`N-H1-proto.rs` and on core.rs + modules-slice.rs (the three failures are
the Modules programs whose forms `fromast.sml` does not translate, item
22).  The items below are what the engine does not yet do with the text it
now loads; each names the rule and the premise form.

**Status after M3's first pass (the oracle; M3-STATUS.md has the numbers):**
items 1-4 done (open with the iterated side condition and the sequence of
rules 22/121, Abs, both replications run from the book's text); 5 is as
before (the skeleton agreement, with the names now starting at the maximal
equality attribute so that rule 19's body sees them); 6, 8, 9, 10, 11 open;
7 done for the Core (the ten restrictions and the two warnings are checked:
fromast.sml, exhaust.sml, defaultVars); 12 is the batch loop of main.sml
with the first failing topdec ending the program (rules 187-189 still not
run from their text); 24-25 open.

**Status after the Modules pass (M3-STATUS.md, "The Modules pass"):** items
13-19 and 22-23 done, as noted under each; 20 and 21 open (main.sml's loop
stands in for rules 87-89 and 184-189); 7 now covers Section 3.5 as well.

**Status after M4's second part (the layer composer, docs/spec.md "Layers"):**
items 4, 6, 8, 12, 20 and 21 are done as noted under each: rules 87-89 and
184-189 run from their text (the driver solves `s, B |- program => B', s'`
and supplies the readings at the engine's hooks; the negated premise of rule
187 is an engine schema; `(+)` and `of` have the Chapter 8 cases), the
initial basis is built from the `basis` sections (basis.sml keeps the APPLY
implementations), reading E.scon types a constant by the class of its kind
over the `basis overloading` entries, and the exception convention keeps the
node of the premise that raised (GATE-REPORT (e), D7).  The Rune layer
(spec/rune/rune.rs) replaces 8.interactive by 8.batch and the sml97 reading
of 126.rebind by Rune's; spec/ext/orpat.rs is the or-pattern layer.  Open:
9 (the `where` bodies), 10, 11, 24 (a type name an extension adds: a
`basis static` `tyname` line is the one form now, which a layer may write),
25, and the readings of M10 listed in rune.rs as comments.

**Status after M4's third part (the engine's constant and the define
bodies, spec/notes/M4-engine.md):** item 9 is done as far as the text is
structural: `src/spec/defines.sml` runs 50 of the 93 clauses of the sml97
files (the modifications of 4.3, 5.1, 7.2 and Chapter 8 with the "and so
for" cases written out, the lookups, the projections `C of B` and
`B_STAT`/`B_DYN of B`, `Rec`, `Inter`, the cut-down, `tynames` on the
Modules objects, `arity` and the application of a type function) and
`--check-spec` lists the 43 kept as text; the engine's table is 31 (15 the
text's, 9 notation and bases, 7 schemas and readings), from 34.  The gate's
three remedies for the constant are in (rules indexed by the phrase
constructor, slots and compiled calls, maps as balanced trees): the loops
are 1.8 to 2.9 times faster but a million iterations is still 3 to 4
minutes, so the two 10^6 loops stay on tests/spec-skip.txt.  Items 10, 11,
24, 25 unchanged.

## Rules the loader parses and the engine cannot run

1. **Rules 22 and 121, `open`.**  Premise form: the iterated side condition
   `C(longstrid1) = E1 ... C(longstridn) = En` (loaded as `@iterate` of two
   lookups) and the conclusion `E1 + ... + En` (an `@ellipsis` in a sum).
   The engine needs an iteration schema over the sequence metavariables of
   the phrase, as `PFam` iterates rule 46 over `ty1 ... tyk`; `fromast.sml`
   still raises `Unsupported` for `open`.
2. **Rules 19 and 118, `abstype`.**  Premise forms: `C (+) (VE, TE) |- dec
   => E` (fine) and the conclusion `Abs(TE, E)`: the builtin `Abs` (4.9) is
   not in `builtins.sml`; `fromast.sml` raises `Unsupported` for abstype.
3. **Rules 18 and 117, datatype replication.**  Premise forms `C(longtycon)
   = (theta, VE)` and `E(longtycon) = VE` are lookups the engine has
   (`function(rev)`); untested because `fromast.sml` raises `Unsupported`
   for `datatype t = datatype ...` (one AST case to add).
4. **Rules 31 and 131, exception replication.**  `C(longvid) = (tau, #e)`
   and `E(longvid) = (en, #e)` are lookups with a pattern on the right;
   untested because `fromast.sml` raises `Unsupported` for `exception E =
   F`.
5. **Rule 28's `t`** is free at `C, alpha^(k) t |- conbind => VE` (the
   mode warnings); fixed by rule 17's skeleton agreement, `arity t = k`
   delayed (since M2's loader matches the premise table by specificity,
   the delayed check is reported as such: four mode warnings for rule 28
   and four for rule 81, its Modules twin, plus `t` as an undetermined
   output of both).  Known from PROTO section 6.2; a declared policy is
   still the `recursive TE by tynames` line.

## Sections the loader parses and the engine does not consume

6. **`basis`** (93 entries, all parsed to terms): the engine builds its
   initial bases from `basis.sml` (hard-coded, with 22 APPLY primitives
   beyond the book's `=`).  M3 builds B0 and the state from the parsed
   entries; the overloading classes and defaults of Appendix E too.
   *M4, second part, done:* `Basis.build` makes B0 of both semantics, the
   state and the overloading classes from the entries (129 with the Basis
   Library's part the prelude assumes: option, order, General's exceptions,
   written as basis lines in core.rs since the sml97 files must run the
   prelude alone); an entry it cannot build is a loader warning; basis.sml
   keeps the APPLY implementations and `_prim`.
7. **`restriction`** (10, 2 of them warnings): none is checked.  Each is
   an M3 check beside the rules; 4.11.match and 4.11.valbind need a
   reporting channel; 4.11.flexible: the prototype closes an open row at
   the end of the topdec silently (`defaultVars`) where the reading makes
   it an error.
8. **`reading E.scon`**: special constants are typed by their kind only
   (`type(scon)` gives int, word, real, string, char); the overloading of
   constants within the basic classes (Appendix E.1) is not applied.
   *M4, second part, done:* `type(scon)` is the class of the constant's kind
   as the `basis overloading` section declares it: its one type while the
   class has one member (so nothing changes for the sml97 files), an
   overloaded variable defaulted by E.default once a layer extends the class
   (M7's Basis); the range check stays the front end's at 63 bits until then.
9. **`define ... where` bodies**: the functional sublanguage is not
   interpreted.  The spec marks 13 defines builtin; the engine has 28
   builtins (plus 3 Modules operations and 22 APPLY primitives) because
   Clos, Rec, +, (+), maximises, nonexpansive, the lookups and the
   injections are implemented in SML.  M3's gate: a `where` interpreter,
   or an honest count of what stays builtin.  *M4, third part, done:*
   defines.sml interprets the structural clauses (docs/spec.md, `define`,
   "What the interpreter runs"); what stays builtin is named there and
   counted by `--check-spec`.
10. **`derived`** (20 forms) and **`fixity`**: `fromast.sml` implements
    Figures 15-17 in SML and Rune's parser resolves fixity; the lines are
    data for the parser backend (D5).
11. **`convention`**: the state and exception conventions are engine
    schemas; the `convention effect` of spec/ext/effects.rs is accepted
    as a declaration and not expanded (M4: a general convention
    mechanism).
12. **Rules 87-89 and 184-189** (Programs) stay engine code in `main.sml`:
    the top-level loop elaborates and evaluates each topdec, extends the
    bases with `(+)` and `+` and stops at the first failure (reading
    8.batch).  The loaded rules 87-89 (`B'' = (tynames E, E) in Basis <+
    B'>`, `tyvars B'' = {}`), 184-186 (`B' = E in Basis`) and 187-189
    (`|-STAT`, `|-DYN`, the negated premise of 187) are not run: `plus`
    has no Basis + Basis case and the engine has no negative premises.
    *M4, second part, done:* the driver converts every topdec, builds the
    phrase `topdec ; topdec ; ...` of Chapter 8 and solves `s, (B_STAT,
    B_DYN) |- program => B', s'` for its first derivation; a |-STAT or
    |-DYN premise of rules 187-189 takes its first derivation (so the
    static search is not re-entered when a later topdec fails), a negated
    premise holds when its judgement has none, rules 87-89 and 184-186 run
    on the way (`tyvars B'' = {}` is rule 87's own check now), `(+)` and
    `of` have the Chapter 8 cases, and the driver's hooks at the crossing
    settle a topdec (E.default, 4.11.records, the delayed conditions, the
    4.11 warnings) and implement 8.batch or 8.interactive.  The derivation
    of rules 187-189 is a spine in `--derive`.

## Modules (spec/sml97/modules.rs, the book's Chapters 3, 5 and 7)

13. **The slice is gone.**  `modules.rs` has rules 50-89 and 150-186 as
    the book writes them (the former `modules-slice.rs` carried 25 of
    them).  Every Modules rule the calibration programs reach runs from
    the book's text; the items below are the rules whose text the engine
    cannot run, each with the premise form.
14. **Rule 182's `Inter B |- sigexp => I`** runs: `Inter` (7.2) was added
    to `builtins.sml` (an `IntBasis(G, Int(SI, TI, VI))` term), with
    `admits` and `not` for rule 69's `forall (t, VE) in Ran TE, t does
    not admit equality`; 8 lines, the one engine change of M2.  *Modules
    pass:* the cut-down `E |> I` is 7.2's (`cutdown`), so a component the
    signature hides is gone after `open` (rules 152-154); `IB(sigid)`,
    `IB(longtycon)` and `IB + I` run.
15. **Rule 54 and signature matching.** *Modules pass:* `modules.sml` is
    the defines of 5.2-5.6: the realisation is read off E at the paths of
    the bound names and checked to be one (arity, equality), `phi(E0)` is
    the builtin, enrichment is the five clauses of 5.5 (type functions up
    to the bound variables, schemes by instantiation against rigid
    variables, constructor environments, statuses), and rule 54 renames
    the result's T' apart in the function premise; the side condition
    `(tynames E union T of B) inter T' = {}` stays a `check, after` (it
    holds by the renaming).  Not done: instantiation as a search for phi
    (the reading determines it) and `Supp`/`Yield` as objects.
16. **Rules 63, 64 and 78.** *Modules pass, done:* `B(sigid)` is a `lookup`
    case that returns the signature with its bound names renamed apart
    (reading 54.names; the `check, after` then holds); `phi(E)` is the
    builtin `realise` (the one the spec marks); `@wellformed` is the
    builtin `wellformed` with Rune's wording; `@implies`, `@admits`,
    `@some` are condition forms of the engine; `@in` is a generator by
    reading 78.choice; the ellipses of the set and the map are expanded
    over the vector `t^(k)`, which the indexed lookup family
    `E(longtyconi) = (ti, VEi), i = 1..n` binds.  Signature identifiers,
    `where type` and `sharing type` run.
17. **Rule 70's `t admits equality`.** *Modules pass, done:* rule 80's
    fresh `t` has an undetermined equality attribute until the condition
    of rule 69 or 70 settles it (reading 80.equality: the attribute is the
    specification's, not searched for); `eqtype` is `spec/eqtype typdesc`.
18. **Rule 71's recursive TE.** *Modules pass, done:* `Builtins.skeleton`
    has the datdesc case (as rule 17's datbind); datatype specifications
    run, with `TE maximises equality` after.
19. **Rules 163, 170 and 175.** *Modules pass, done:* `IB(sigid)`,
    `IB(longtycon)` (through SI of I) and `IB + I` are cases of `lookup`
    and `plus`; `B + B'` (5.1) is too, and main.sml extends the bases with
    G by rules 88 and 185 (`G in Basis`) instead of classifying the map.
20. **Rules 184-186 as printed** give `B''` alone for `strdec topdec`
    (the book's typographical error, noted in the rules' comments and by
    Rossberg's defect list; the intent `B' <+ B''>` is what main.sml
    does); the Rune layer of M4 may replace the three rules.  *M4, second
    part:* a program's topdecs each stand alone (`topdec ;`), so the
    optional form is never run and the error has no effect; a layer can
    replace the three rules with `rule 184 replaces "..."` when it matters.
21. **Rules 187-189** are not run (item 12); reading 8.batch is the
    loop's behaviour.  A negated judgement premise (`=/=>`, `#neg call`)
    needs an engine schema: run the judgement, succeed when it fails.
    *M4, second part, done:* the schema is in `runShared` (engine.sml): the
    members whose premise is negated share the call with the others, the
    call takes its first derivation, and the negated members advance with a
    `[=/=>]` node when there is none; programs.rs keeps the book's reading
    as 8.interactive and spec/rune/rune.rs replaces it by 8.batch.
22. **`fromast.sml` gaps.** *Modules pass, done:* every Modules form of
    Rune's AST is converted (signature declarations, signature identifiers,
    `where type`, `:>`, `let`, `local` with structures, every
    specification, functor bindings with a spec parameter through `open`),
    with the derived forms of Figures 18 and 19; the sharing of structures
    is expanded with the signature identifiers resolved by a table of the
    declarations converted so far (README.md).  What stays unsupported is
    not Standard ML (a signature or functor declaration inside a
    structure).
23. **Rule 176's wildcard.** *Modules pass, done:* `FromAst.reduce` puts
    `ty/_` in the slot and drops `of ty`, `where type` and `sharing type`
    (7.1).

## Extensions (spec/ext)

24. `define susp : TyName builtin` (lazy.rs) declares a constant without
    the arity and equality attributes a `basis` `tyname` line carries; the
    composer of M4 needs one form for a type name an extension adds.
    *M4, second part:* a layer's `basis static` `tyname NAME : k [equality]`
    line is that form (the basis is built from the sections, and a layer
    adds entries); lazy.rs still writes the `define`, and M11 moves it.
25. The applicative rule 54a's `E > E''` is read as the generator form
    `sigma > tau` by the mode analysis (`@>`); enrichment and instantiation
    share the book's symbol and need the class of the left operand to tell
    them apart.
