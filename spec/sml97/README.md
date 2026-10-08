# spec/sml97: The Definition of Standard ML (Revised) in runespec

The files are the book's text in the H1 surface language of
`docs/plans/specification.md` (D4), with the seven changes of D4 applied.
Milestone M2 (extended): the Core, the Modules and the Programs chapters,
all 189 rules.

| file | lines | what |
|---|---|---|
| `core.rs` | 1304 | Chapters 2, 4 and 6 and the Core parts of Appendices A-E: the whole Core, rules 1-49 and 90-149 |
| `modules.rs` | 908 | Chapters 3, 5 and 7 and the Modules parts of Appendices A-C: rules 50-89 and 150-186, loaded after core.rs |
| `programs.rs` | 107 | Chapter 8: rules 187-189 and the batch reading, loaded after modules.rs |

The prototype's `modules-slice.rs` (25 rules with two simplifications) is
replaced by `modules.rs` and deleted.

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

## The sections of modules.rs

- `syntax` (3.1-3.3): the ten further reserved words (`:>` among them),
  `sigid` and `funid`; the scope limitation of fixity directives in a
  comment.
- `grammar` (3.4, Figures 6-8): the 39 productions over the 16 phrase
  classes with the book's options and the names of the right column; the
  sharing specification with its `longtycon1 = ... = longtyconn`.
- `objects` (Figures 11 and 14): Sig, FunSig, SigEnv, FunEnv, Basis and
  the realisations of 5.2; FunctorClosure, Int with StrInt, TyInt and
  ValInt, the dynamic G, F and B, IntBasis; the reduced syntax of 7.1 in a
  comment.
- `define` (5.1-5.6, 7.2): projection and modification of a basis, `C of
  B`, `B(longstrid)` and the other applications, `(+)`, `tynames` of the
  closed objects, `Supp` and `Yield`, the application of a realisation
  (the one `builtin`), instantiation `Sigma >= E` and `Phi >= (E, (T')
  E')`, enrichment `E1 > E2` with its five clauses, matching `Sigma >= E'
  < E`, well-formedness of an environment, `Inter` and the cut-down `E |>
  I` with the book's equations.
- `judgement` (5.7, 7.3): 17 static forms (the 16 section titles plus the
  second form of signature expressions, rule 65) and 16 dynamic forms;
  strexp, strdec, strbind and topdec `under state, packets`, the rest not.
- `rule` 50-89 and 150-186 as the book writes them, with the side
  conditions as written: `T inter (T of B) = {}`, `(T') E'` in 53, 54 and
  86, rule 64's six conditions, rule 78's indexed family and `t in {t1,
  ..., tn}`, `tyvars B'' = {}` in 87 and 89, `B'' = (tynames E, E) in
  Basis <+ B'>`.  Two typographical defects of the book are handled as
  follows: rule 182 is written with B where the book prints IB (the
  judgement is `B |- funbind => F` and the closure stores B; the text could
  not be typed otherwise), and rules 184-186 keep the book's conclusion
  `B' <'>` with the comment that the intent is `B' <+ B''>`.
- `derived` (Appendix A, Figures 18 and 19): the 12 Modules derived
  forms, the sharing note in a comment.
- `execution`: 33 mode lines, 43 premise entries (fresh t of rule 80, the
  recursive TE of rule 71, the function premises of matching and
  instantiation, the `after` checks of 53, 54, 63, 65, 86-89, the
  generator of 78, the lookups).
- `reading`: 54.names, 5.6.match, 78.choice, 80.fresh, 80.equality,
  87.free.
- `restriction` (3.5 and Figure 8): six named checks.

## The sections of programs.rs

- `grammar`: `program ::= topdec ; <program>`; the core language programs
  in a comment.
- `semantics programs`, `objects`, `metavars`, `define`: StaticBasis and
  DynamicBasis (the renamed Basis classes of Chapters 5 and 7), their
  pair, the projections `B_STAT of B`, `B_DYN of B` and the modification
  `B (+) (B_STAT, B_DYN)`.
- `judgement s, B |- program => B', s'` with the state explicit; `rule`
  187-189 with `|-STAT`, `|-DYN` and the negative premise `=/=>`.
- `derived`: `exp ; <program> ==> val it = exp ; <program>`.
- `reading 8.batch`: a batch program stops at the first failing topdec
  (Rune's and HaMLet's reading; the Rune layer of M4 carries it).

## Checking

    make runespec                      # or bin/runespec-mlton, from make runespec-host-builds
    bin/runespec spec/sml97/core.rs --check-spec
    bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs --check-spec
    bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/ext/applicative.rs --check-spec
    sh scripts/check-spec-cross.sh         # the 20 + 4 calibration programs on the three files, from every build; outputs under tests/out/spec-cross

`--check-spec` prints the files, every rule instance with its judgement and
premise kinds, the five ranges of rule numbers with what is missing or
duplicated, the judgements, the grammar, the defines (builtin and not), the
premise kinds assigned, the execution table, the conventions, readings,
restrictions, derived forms, the basis entries, and every warning: an
undeclared identifier read as a literal, a dropped rule, a mode violation,
an output no premise determines.

## Census of the three files (`--check-spec`, 2026-10-08)

- rules: 189 texts, 259 instances after option expansion; every number of
  1-189 once: static Core 1-49 (49 texts, 68 instances), static Modules
  50-89 (40, 60), dynamic Core 90-149 (60, 74), dynamic Modules 150-186
  (37, 51), Programs 187-189 (3, 6).  Per file: core.rs 109 texts, 142
  instances; modules.rs 77, 111; programs.rs 3, 6.
- judgements: 64 (core 16 + 14, modules 17 + 16, programs 1); grammar: 35
  phrase classes, 99 productions, 71 named (core 18/59/42, modules
  16/39/29, programs 1/1/0).
- defines: 51, of which 14 builtin: core 34 (13 builtin, budget 15),
  modules 15 (1 builtin, budget 10), programs 2 (0).
- premises over the 259 instances: 445: static Core 113, static Modules
  135, dynamic Core 112, dynamic Modules 70, Programs 15.  By kind: 296
  judgement, 4 recursive (17, 19, 26, 71), 2 negated (187), 1 family (46),
  4 generator (2, 35, 41, 78), 5 fresh (99, 130 twice, 80 twice), 32
  `after` (22 check, 10 function), 42 function(rev), 22 function, 33
  check, 6 check(delayed): the `arity t = k` of 28 and 81 (four) and the
  iterated families of 22 and 121.
- the static Modules premises: 75 judgement, 1 recursive (71), 10
  function(rev), 8 function, 9 function after, 13 check after, 14 check, 2
  delayed (81), 1 generator (78), 2 fresh t (80); the dynamic Modules
  premises: 59 judgement, 4 function(rev), 7 function; Programs: 11
  judgement, 2 negated, 2 function.
- execution: 64 mode lines, 89 premise entries, 3 recursive; conventions 2
  (rule 104 exempt); readings 18 (11 + 6 + 1, after M3 named 126.rebind,
  E.negation and 4.4.closed); restrictions 17 (11 + 6; 2 warnings);
  33 tail rules (21 + 12, M3); derived forms 33 (20 + 12 + 1); fixity 3;
  basis entries 93, all parsed.
- warnings: 0 loader; 8 mode (rule 28 and rule 81, four each: `t` free at
  the conbind/condesc premise and `arity t = k` delayed, PROTO 6.2); 8
  undetermined outputs (11, 32, 34, 38: fresh variables; 28 and 81 twice:
  the `t` that the recursion of 17 and 71 fixes).  core.rs alone reported
  2 mode warnings before: the premise table is now matched by specificity
  (below, item 20), so rule 28's `arity t = k` is reported as the delayed
  check it is instead of being caught by the entry `tyvarseq = alpha^(k)`.

## The builtin defines (14: 13 Core, 1 Modules)

Core: `type(scon)`, `val(scon)`, `Dom f, Ran f`, `tynames A, tyvars A`,
the projections `X of Y`, the attributes `arity t`, `t admits equality`,
`alpha admits equality`, the substitutions `tau{.../...}`, `scoped(val
tyvarseq valbind)` (4.6), `Abs(TE, E)` (4.9), `APPLY(b, v)` (6.4),
`Match, Bind` (6.5), `exn` (Appendix C), `reduced(phrase)` (6.1).
Modules: `phi(A)`, the application of a realisation to an object with the
change of bound names of 5.2 (the book's prose).  Everything else of 5.1-5.6
and 7.2 (projection, application and modification of a basis, `Supp`,
`Yield`, instantiation, enrichment, matching, well-formedness, `Inter`, the
cut-down) has the book's definition under `where`.  The 1990 notions the
roadmap names (type explication, the closure Abs of signatures, principal
and equality-principal signatures, consistency, admissibility) are deleted
text in the 1997 sources and are not in the files.

The prototype engine implements 31 builtins because it does not interpret
`where` (M3-TODO item 9): the 28 of the Core run plus `Inter` (so that rule
182 runs as the book writes it, with `Inter B |- sigexp => I`), `admits`
and `not` (so that rule 69's `forall (t, VE) in Ran TE, t does not admit
equality` is checked rather than failed); the three are 8 lines of
`builtins.sml`, the only engine change of M2.

## Surface-syntax changes beyond D4's seven

Each is a finding: what the book's text needed that the H1 draft did not
have.  The loader (`src/spec/rsparse.sml`) accepts them all.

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

The Modules and Programs chapters added these:

13. **The tokens `:>` and `=/=>`.**  `:>` is a reserved word of 3.1 and
    the opaque constraint of Figure 6; without it `>` closes an option
    (`<:> sigexp>` in Figure 18).  `=/=>` is the book's crossed arrow, the
    negative premise of rule 187.
14. **The injection `in Class` is a postfix of a sum**, not of a term:
    rule 3 writes `{} <+ rho> in Type` and rule 87 `(tynames E, E) in
    Basis <+ B'>`, so `X in Class + Y` is `(X in Class) + Y`.  The Basis
    injection fills the component of the metavariable's class (E, G or F;
    rules 87-89 and 184-186), and `in Int` fills SI, TI or VI (166-174).
15. **An indexed family on a side condition**: rule 78's `E(longtyconi) =
    (ti, VEi), i = 1..n` is one family over the vectors `longtycon^(k)`,
    `t^(k)`, `VE^(k)`, as `(1 <= i <= k)` is on a judgement premise (rule
    46); `some ti` in its equality condition is the vector; a sequence
    `X1 ... Xn` of the phrase determines the vector `X^(k)` and conversely.
16. **Conditions in the book's words**: `t admits equality`, `theta admits
    equality, if t does`, `t admits equality, if some ti does`, `t does
    not admit equality`, `phi(E) well-formed`, `t in {t1, ..., tn}` are
    side conditions (`@admits`, `@implies`, `@some`, `@not`,
    `@wellformed`, `@in`); `admits`, `does` and `well` end a term as `in`
    and `of` do.
17. **A realisation applied**, `phi(E)`: a metavariable of class
    Realisation applied to a term is an application (`@realise`), not a
    lookup, and has the class of its argument (rule 64's conclusion must
    match `B |- sigexp => E`, not `=> Sigma`).  A finite map may carry an
    ellipsis, `{t1 |-> t, ..., tn |-> t}`.
18. **The instance with every option present names the judgement of all
    instances of a rule.**  With the options absent, rules 29 and 82 both
    read `C, tau |- vid => {vid |-> (tau, #c)}` and `vid` is a conbind, a
    condesc, an exbind, an exdesc and (dynamically) a valdesc; the loader
    parses the fullest instance first and keeps its class for the rest
    (rules 29, 30, 82, 83, 129, 176, 179, 180), as `: class` does by hand.
19. **The reduced syntax in a dynamic rule**: rule 176 writes `|- vid <and
    valdesc>` for the production `vid : ty <and valdesc>`; in the dynamic
    semantics an absent `: ty` matches with a wildcard in its slot (7.1).
20. **The premise table is matched by specificity and by class**: the
    most specific pattern wins (`v = {} in Val` would otherwise take every
    `X = {}`, and `T inter (T of B) = {}` is a check, not a function), and
    a pattern metavariable matches a metavariable of its own class only
    (`t notin T of C` is rule 80's fresh name, `t notin T of B` rule 64's
    check).
21. **Chapter 8**: `semantics programs` as a third semantics; `|-STAT` and
    `|-DYN` select the static or dynamic judgement from a programs rule;
    `B_STAT`, `B_DYN` and the superscript `B_STAT^(1)` (a decoration, not
    a vector); StaticBasis and DynamicBasis are subclasses of Basis for
    the shape check; a judgement declared with its state explicit (`s, B
    |- program => B', s'`); a premise ending in `=/=>` is a judgement
    premise flagged negated, with no outputs.
22. **The census over the five ranges** of rule numbers, with the rules
    per semantics, replaces the Core-only count.
23. **The book's own text where it is not typeable**: rule 182's IB is
    written B (see above); where the text is typeable but wrong (184-186)
    it is kept and the comment says so.

## Readings

Core: 2.instantiate, 15.close, 17.fresh, 99.fresh/130.fresh, E.default,
E.scon, 4.11.records, 4.11.warnings.  Modules: 54.names (the generative
names of 53, 54, 63, 71, 80 and 86 are counters, renamed apart), 5.6.match
(the realisation of `Sigma >= E' < E` is read off the structure's type
names; HaMLet's Sig.match), 78.choice (the shared name), 80.fresh,
80.equality (the attribute of a specified type comes from the specification
keyword), 87.free (`tyvars B'' = {}` refuses the program, against the
latitude of Appendix G.8).  Programs: 8.batch.

What the engine makes of them: `premise ... fresh t` for rule 80;
`function` for matching and instantiation, whose implementation
(`modules.sml`) renames the T' of rule 54 inside the function premise, so
the side condition `(tynames E union T of B) inter T' = {}` is a `check,
after` on the names it chose rather than a separate `fresh T'` (a `fresh`
on a metavariable the function premise has already bound would fail in the
prototype; M3's engine decides where the renaming lives).

## The calibration (now scripts/check-spec-cross.sh; the engine was tools/spec-proto)

21 of 24 before (core.rs + modules-slice.rs) and 21 of 24 after (core.rs +
modules.rs + programs.rs): the 17 language programs and the 4 error
programs that passed still pass; the three failing Modules programs
(mod.functor_basic, mod.wheretype_basic, mod.ascription.opaque_basic) fail
as before at `fromast.sml`, which does not translate signature
declarations, `where type` and `:>`.  The functor programs now run through
rule 182 as the book writes it (the derivation shows rules 182, 162 and 174
where the slice had 182 alone) and rule 69's equality condition.  Rule 54's
instantiation and signature matching stay the prototype's approximation;
what the engine cannot run of the book's Modules text is M3-TODO items
14-23.
