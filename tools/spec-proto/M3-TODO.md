# M3 items found while loading the whole Core (spec/sml97/core.rs)

The prototype engine (copied from the H1 calibration prototype, unchanged)
runs the 20 + 4 calibration programs with the whole Core loaded: 21 of 24
pass, the same 21 as on `N-H1-proto.rs` (the three failures are the Modules
programs that need rules 53, 64, 66 and 88, outside the slice).  The items
below are what the engine does not yet do with the text it now loads; each
names the rule and the premise form.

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
5. **Rule 28's `t`** is free at `C, alpha^(k) t |- conbind => VE` (the two
   mode warnings); fixed by rule 17's skeleton agreement, `arity t = k`
   delayed.  Known from PROTO section 6.2; a declared policy is still the
   `recursive TE by tynames` line.

## Sections the loader parses and the engine does not consume

6. **`basis`** (93 entries, all parsed to terms): the engine builds its
   initial bases from `basis.sml` (hard-coded, with 22 APPLY primitives
   beyond the book's `=`).  M3 builds B0 and the state from the parsed
   entries; the overloading classes and defaults of Appendix E too.
7. **`restriction`** (10, 2 of them warnings): none is checked.  Each is
   an M3 check beside the rules; 4.11.match and 4.11.valbind need a
   reporting channel; 4.11.flexible: the prototype closes an open row at
   the end of the topdec silently (`defaultVars`) where the reading makes
   it an error.
8. **`reading E.scon`**: special constants are typed by their kind only
   (`type(scon)` gives int, word, real, string, char); the overloading of
   constants within the basic classes (Appendix E.1) is not applied.
9. **`define ... where` bodies**: the functional sublanguage is not
   interpreted.  The spec marks 13 defines builtin; the engine has 28
   builtins (plus 3 Modules operations and 22 APPLY primitives) because
   Clos, Rec, +, (+), maximises, nonexpansive, the lookups and the
   injections are implemented in SML.  M3's gate: a `where` interpreter,
   or an honest count of what stays builtin.
10. **`derived`** (20 forms) and **`fixity`**: `fromast.sml` implements
    Figures 15-17 in SML and Rune's parser resolves fixity; the lines are
    data for the parser backend (D5).
11. **`convention`**: the state and exception conventions are engine
    schemas; the `convention effect` of spec/ext/effects.rs is accepted
    as a declaration and not expanded (M4: a general convention
    mechanism).
12. **Rules 87-89 and 184-189** (Programs) stay engine code in `main.sml`.

## Modules

13. `spec/sml97/modules-slice.rs` is the prototype's slice of Chapters 5
    and 7 with two simplifications (rule 54's renaming by `funSigInst`,
    rule 182 without `Inter B |- sigexp => I`).  M3/M4 write `modules.rs`
    with rules 50-89 and 150-186 as the book writes them; the three
    failing programs need rules 53, 64, 66 and 88, `where type`, `:>`,
    `eqtype` and `datatype t = datatype` through a functor.

## Extensions (spec/ext)

14. `define susp : TyName builtin` (lazy.rs) declares a constant without
    the arity and equality attributes a `basis` `tyname` line carries; the
    composer of M4 needs one form for a type name an extension adds.
15. The applicative rule 54a's `E > E''` is read as the generator form
    `sigma > tau` by the mode analysis (`@>`); enrichment and instantiation
    share the book's symbol and need the class of the left operand to tell
    them apart.
