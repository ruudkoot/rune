# spec/sml97: The Definition of Standard ML (Revised) in runespec

The files are the book's text in the H1 surface language of
`docs/plans/specification.md` (D4), with the seven changes of D4 applied.
Milestone M2 (extended): the Core.

| file | lines | what |
|---|---|---|
| `core.rs` | 1304 | Chapters 2, 4 and 6 and the Core parts of Appendices A-E: the whole Core, rules 1-49 and 90-149 |
| `modules-slice.rs` | 261 | the prototype's slice of Chapters 5 and 7 (rules 50, 52, 54, 56-62, 65, 68, 69, 76-80, 86, 150, 154, 156-161, 182), kept so the Modules calibration programs run; NOT the book's Modules chapters (M3/M4 write `modules.rs`) |

## The sections of core.rs

- `syntax` (2.1-2.5, Figure 1): the identifier classes with their object
  classes, the long identifiers, the reserved words, the kinds of special
  constant; the lexical rules in a comment.
- `grammar` (2.8, Figures 3 and 4): every production of the bare Core
  grammar with the book's option brackets and the names of the right
  column, including the infixed forms and the fixity directives that have
  no rules; `tyseq` and `tyvarseq` as the Xseq convention.
- `objects` (Figures 9, 10, 12, 13): the simple and compound semantic
  objects of both semantics, each line `Class metavariable = ...` with the
  book's explanation as a name.
- `metavars`: every metavariable and its class; authoritative where the
  book declares a name twice (E, VE, TE, SE in Figures 10 and 13).
- `define` (4.2-4.9, 6.1-6.7): every operation the chapters define, with
  the book's definition in the `where` sublanguage, or `builtin` where the
  book defines it in prose.
- `judgement` (4.10, 6.7): the 16 static and 14 dynamic judgement forms
  with the book's section titles; the dynamic ones `under state` and
  `packets` as the conventions apply.
- `rule` 1-49 and 90-149: the premises and conclusion as the book writes
  them, the book's number, a name from the grammar's label or the
  equation's comment, `: class` where the phrase does not determine the
  judgement (3, 45), and a short `comment` of our own (never the book's
  comment paragraphs: the sources are CC BY-NC-SA and stay outside the
  repository; the document backend attaches them at M8 behind a switch).
- `convention` (6.7): the state convention and the exception convention
  with rule 104's exemption.
- `derived` (Appendix A, Figures 15-17): the 20 Core derived forms with
  their equivalents.
- `fixity` (2.6, Appendix C): the initial infix status.
- `execution`: a mode line per judgement; the premise kinds the engine
  needs (generator, fresh, recursive, function/check with `after`,
  lookup), with the prototype's findings of PROTO-report 3-4 and 6.
- `reading`: 2.instantiate, 15.close, 17.fresh, 99.fresh/130.fresh,
  E.default, E.scon, 4.11.records, 4.11.warnings.
- `restriction` (2.9, 4.11): ten named checks, two of them warnings.
- `basis` (Appendices C, D, E): the type names with arity and equality,
  T0 and the empty components, TE0 and VE0 of both bases with the schemes
  and statuses and the fixity of Figure 24, BasVal and BasExc, the initial
  state, the APPLY cases, the overloading classes, defaults and Figure 27
  with the APPLY cases of its identifiers.

## Checking

    tools/spec-proto/build.sh
    tools/spec-proto/runespec-proto spec/sml97/core.rs --check-spec
    tools/spec-proto/runespec-proto spec/sml97/core.rs spec/sml97/modules-slice.rs --check-spec
    tools/spec-proto/run-all.sh            # the 20 + 4 calibration programs

`--check-spec` prints the files, every rule instance with its judgement and
premise kinds, the judgements, the grammar, the defines (builtin and not),
the premise kinds assigned, the execution table, the conventions, readings,
restrictions, derived forms, the basis entries, and every warning: an
undeclared identifier read as a literal, a dropped rule, a mode violation,
an output no premise determines.

## Census of core.rs (`--check-spec`)

- rules: 109 texts, 142 instances after option expansion (static 49,
  dynamic 60); every number of 1-49 and 90-149 once.
- judgements: 30 (16 static, 14 dynamic); grammar: 18 phrase classes, 59
  productions, 42 named.
- defines: 34, of which 13 builtin (below).
- premises over the 142 instances: 225: 149 judgement, 3 recursive (17,
  19, 26), 1 family (46), 3 generator (2, 35, 41), 3 fresh (99, 130 twice),
  10 `after` (15 twice, 4, 14, 17 twice, 19 twice, 26, 28), 2 iterated
  families (22, 121), 28 function(rev), 9 function, 17 check.
- execution: 30 mode lines, 45 premise entries, 2 recursive; conventions
  2 (rule 104 exempt); readings 8; restrictions 10 (2 warnings); derived
  forms 20; fixity 3; basis entries 93, all parsed to terms.
- warnings: 0 loader; 2 mode (rule 28's `t` free at the conbind premise,
  PROTO 6.2); 4 undetermined outputs (11, 32, 34, 38: fresh variables).

## The builtin defines (13; the Core's budget is 15)

`type(scon)`, `val(scon)`, `Dom f, Ran f`, `tynames A, tyvars A`, the
projections `X of Y`, the attributes `arity t`, `t admits equality`,
`alpha admits equality`, the substitutions `tau{.../...}`, `scoped(val
tyvarseq valbind)` (4.6), `Abs(TE, E)` (4.9), `APPLY(b, v)` (6.4),
`Match, Bind` (6.5), `exn` (Appendix C), `reduced(phrase)` (6.1).  Where
the book defines an operation formally (f + g, the lookups, the
injections, the modifications, equality types, type-function application,
instantiation, Clos, nonexpansive, respects/maximises equality, Rec,
VE + FAIL) the file gives the definition under `where`.  The prototype
engine implements 28 builtins because it does not interpret `where`
(M3-TODO item 9).

## Surface-syntax changes beyond D4's seven

Each is a finding: what the book's text needed that the H1 draft did not
have.  The loader (`tools/spec-proto/rsparse.sml`) accepts them all.

1. **Sequences `X1 ... Xn`.**  Rules 22 and 121 (`open longstrid1 ...
   longstridn => E1 + ... + En`) and the grammar's `(x1, ..., xn)`: an
   undeclared identifier ending in `n` whose prefix is a declared class is
   the n-th of a sequence (`longstridn`, `En`, `vidn`, `tyn`).
2. **An iterated side condition.**  A `...` standing alone between two
   side conditions (`C(longstrid1) = E1 ... C(longstridn) = En`) is one
   iterated family; `...` inside a sum is an ellipsis.  The draft's vector
   `ty1 ... tyk` now requires the same base name with one index letter, so
   that `E1 ... E(longstridn)` is not read as a vector.
3. **`metavars` is authoritative.**  Figures 10 and 13 declare E, VE, TE,
   SE twice; the objects sections declare both, `metavars` fixes the class
   the rules use, and `semantics static|dynamic` separates the rules.
4. **A `basis` section** with its own line grammar (`tyname t : k
   [equality]`, `X0 = term`, `ENV name |-> term [infix d]`, `APPLY(b, arg)
   = text`, `class`, `default`), and the type notation of Appendix C
   (`'a list`, `ty1 * ty2`, `forall 'a. ty`, `Lambda (). {}`, `(ty1, ty2)
   t`) parsed by a type parser separate from the rules' term parser, whose
   only constructed-type form is `tau^(k) t`.
5. **A `restriction NAME [warning] "text"` section** for 2.9 and 4.11.
6. **`=` and `::` as bare identifiers in terms** (`{= |-> (=, #v)}`).
7. **`APPLY( *, ...)`**: `(*` opens a comment; the one place the book's
   identifiers collide with the comment syntax.
8. **`d : Digit`** declared, so that `<d>` of the fixity directives is a
   metavariable and not an undeclared terminal.
9. **`reserved` lists continue over indented lines**; the reserved words
   are what tells a grammar terminal from an undeclared symbol (the loader
   warns on the latter), and the grammar's production names are kept.
10. **Several files**: every `.rs` argument is a spec, the sections
    accumulate, `spec X extends Y` is accepted; a rule that fails to parse
    is a warning and a dropped rule, not a failed load.
11. **Rule labels** `rule L1`, `rule 54a` for the extensions; a lower-case
    constant may be declared (`define susp : TyName builtin`) and applied
    postfix to a type (`tau susp`).
12. For the headroom files: `tau ! eps` as a second output; `-eps->` effect
    arrows; a constructor word applied (`applicative (T)(E, (T') E')`); a
    postfix substitution `E' {T' := T''}` and index `T' [funid, ...]`; an
    explicit input state that is an expression (`s' + {a |-> v}, E, v |-
    pat => ...`, rule L5); `convention effect ...` as a declaration.
