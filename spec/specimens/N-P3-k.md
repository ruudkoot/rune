# N-P3-k: specimen N in the K Framework (text only)

Companion to `N-P3-k.k`. K was not installed; nothing here was kompiled.
Sources read for the encoding: the K user manual (runtimeverification/k,
docs/user_manual.md, 2026), the pl-tutorial (runtimeverification/pl-tutorial:
1_k/5_types lessons 5, 8, 9, 9.5 = LAMBDA type checkers and the
let-polymorphic inferencer; 2_languages/1_simple/1_untyped = SIMPLE with
`<store>` and an `<xstack>` for exceptions), and `unification.k` from the K
distribution.

## 0. The shape of the encoding

The Definition is a big-step natural semantics: a rule relates a phrase
to its result under a context/environment, with premises that are other
such judgements and side conditions. K is small-step rewriting over a
configuration: a `<k>` cell holds a computation (a `~>`-list of tasks), other
cells hold the rest; strictness attributes generate *heating* rules that
pull a sub-phrase to the front of `<k>` and *cooling* rules that put its
result back. There is no judgement, no derivation, no "premise": every
premise of the book becomes either

  * a sub-phrase evaluated earlier by heating/cooling (if it is a judgement
    on a sub-phrase in the same context), or
  * a *frame* left on `<k>` after the sub-phrase, carrying what the
    conclusion still needs (if the context changes between premises, or
    the result must be post-processed), or
  * a `requires` side condition / a function call (if it is not a judgement).

`N-P3-k.k` is two K definitions sharing a syntax module: `SML-N-STATIC`
(an inferencer; `krun` prints the type and the final `<C>`) and
`SML-N-DYNAMIC` (an interpreter; `krun` prints the value, `<mem>`, `<ens>`).
A pipeline "elaborate, then evaluate" is two `krun`s; K has one
configuration per definition.

## 1. The syntax module (a)

* The grammar of N is `syntax` productions. Each `<...>` option of the book
  is one more production: `ValBind ::= Pat = Exp and ValBind | Pat = Exp`
  with the short form a `[macro]` to the long form with an empty tail
  `.ValBind` (likewise `.DatBind`, `.FunBind`, `.Dec`). This keeps one rule
  per book rule instead of two; the price is three empty-tail
  nonterminals and four macros.
* Evaluation order is `[strict]`/`[seqstrict]` on the production when both
  semantics agree (application, raise, records, `let`'s declaration, `dec1;dec2`,
  `struct`, `:`, functor application). Where they differ the strictness is a
  `context` in the semantic module: `handle`'s match and `fn`'s match are
  heated statically but not dynamically; `val`'s valbind is heated dynamically
  but statically only after `U` is added to `C` (rule 15); `pat = exp` heats
  pat-then-exp statically (rule 25) and exp only dynamically (rule 124).
  13 strictness attributes, 11 contexts.
* `_` is K's anonymous variable, so the wildcard pattern is `wildPat`; symbolic
  identifiers (`+`, `::`) need a regex token sort; both are marked `//?`.
* Result sorts must be injected into phrase sorts for cooling to re-form the
  phrase (`syntax Exp ::= Type`, `syntax Dec ::= Env`, ...). This is the K
  idiom (`syntax Exp ::= Val` in SIMPLE); with two semantics over one syntax
  it means `Exp ::= Type` in one module and `Exp ::= Val` in the other.

## 2. The static semantics as a K inferencer (b)

Configuration: `<k>`, `<C>` holding `ctx(T, U, E)`, `<F>` (the functor
environment; `B = (T of C, F, G, E of C)`, G unused in N), and two engine
cells: `<mgu>` (the solved substitution, uv index |-> Type) and `<nextUv>`
(the supply of unification variables).

* **Unification.** The tutorial's inferencers (lessons 5/8/9) write
  `rule T1:Type T2:Type => T1 = (T2 -> ?T:Type) ~> ?T` and `rule T = T => .K`,
  i.e. they leave equations to the symbolic backend's unifier and use `?T`
  existentials for fresh types. Every one of those files now carries the
  note "not up to date with the latest version of K, as it uses both
  unification and symbolic reasoning; intended for documentation and academic
  purposes only", and `unification.k` only declares hooks
  (`#unifiable`, `#renameMetaKVariables`, all `[impure]`). So the specimen
  writes unification out: `Type "=T=" Type` is a computation in `<k>`, 10
  rules + 2 helpers (21 lines, tagged `[eng]`), binding `uv(N)` in `<mgu>`
  with an occurs check, decomposing `->`, `con`, `rec`. Types in `<k>` are
  not kept solved; `applyMgu` is called where the book needs the solved
  form (rules 4, 14, 15, 26).
* **Rule 2 (instantiation `sigma > tau`)** is one rule: `instF(sigma, N)`
  substitutes the bound variables by `uv(N) ... uv(N+k-1)` and `<nextUv>`
  advances by `nbound(sigma)`. `!N:Int` cannot be used here because `instF`
  must be a function (a rule cannot bind k fresh names at once); the
  explicit counter is H1's "17.fresh: names are a counter" made literal.
* **Rule 15 (closure).** `val tvs valbind` is not strict: the rule adds
  `tyvars(tvs)` to `U of C`, heats the valbind, and leaves `valClose(tvs,
  valbind, C)` on `<k>`; the second rule applies `<mgu>` to VE, calls
  `clos(C, valbind, VE)` (the book's Clos with the value restriction, 3
  function lines), checks `U inter tyvars VE' = {}`, restores `C`. This is
  the tutorial's `let` rule shape (lesson 9: `(forall freeVariables(T)
  -Set freeVariables(TEnv)) T`), with the book's `U` and value restriction.
* **Rule 17 (fresh type names).** The book's rule is circular: `TE` is both
  in the context of the premise and its result. K needs a pre-pass:
  `bindTyNames(datbind)` walks the datbind, picks `tn(!N:Int)` per tycon
  (this `!N` *is* the side condition `t notin T of C`; K guarantees global
  freshness, so `T of C` is only kept for the subset checks of rules 4, 14,
  26) and puts the skeleton TE in `<C>`; then the datbind elaborates (rule
  28 reads `t` back from `C(tycon)`), then `maximiseEq` (builtin) is applied.
  5 lines for the rule, 2 helpers.
* **Rule 54 (functor application).** `B(funid) >= (E'', (T')E'), E > E''`
  is the builtin `funMatch(T, E_F, E)` returning the realisation; the side
  condition `(tynames E u T of B) inter T' = {}` is the renaming computation
  `freshen(T', E')` which replaces each `t` in `T'` by `tn(!N:Int)`. 4
  lines.
* **Patterns** cannot be heated: a bare `x` at the head of `<k>` is
  indistinguishable from the expression `x`. Rules 32-43 are therefore
  explicit computations `elabPat(pat)`/`elabAtPat(atpat)` returning
  `patres(VE, tau)`; sub-patterns are sequenced with `~>` and frames
  (`conPat`, `typedPat`, `layered`). Rule 41 costs 3 lines, 43 costs 6.

## 3. The dynamic semantics (c)

Configuration: `<k>`, `<env>` (the `E` of the judgement), `<mem>` and
`<ens>` (the two components of the state `s`), `<B>` (the dynamic basis).

* **The state convention costs nothing per rule.** `s, s', s''` are the
  cells; K threads them. Rules 99, 100, 130, 148 mention `<mem>`/`<ens>`;
  the other 43 do not, exactly as in the book (where they are hidden by the
  convention). Configuration abstraction is the convention.
* **The exception convention is one rule**:
  `rule <k> [EV] ~> (KI:KItem => .K) ...</k> requires notBool isHandleFrame(KI)`.
  A packet at the head of `<k>` discards everything up to the nearest
  `handleFrame(match, E)`; rule 104's exemption is the `isHandleFrame` test.
  SIMPLE uses an `<xstack>` cell and pushes the whole control context; N's
  `<k>`-unwinding is simpler because N has no `return`/loops. The book
  writes the convention as a schema over all rules; K writes it once, but
  only because the semantics is already small-step over a continuation.
* **Rules 102/103 (closures)**: `clos(match, E', VE)` applied to `v` sets
  `<env>` to `E' + Rec VE` (`recVE`, 4 function lines, is the book's 6.6),
  runs `matchv(match, v)`, and leaves `appFrame(E)`; `v' ~> appFrame(E)`
  restores `<env>`; `FAIL ~> appFrame(E)` is rule 103's `[Match]`.
* **The pattern `/FAIL`** is one rule `FAIL ~> (_:PatFrame => .K)`, the
  analogue of the packet rule; rule 110 vanishes (a lone mrule's FAIL is
  already the result).
* **Rule 126 (`Rec`)**: `rec ve(VE) => ve(recVE(VE))` after a context heats
  the valbind.

## 4. Derived forms (d)

`[macro]` productions + rules: `case`, `if`, sequence, tuples (a function on
the RHS of a macro, `//?`), infix operators (Section 2.6, `//?` symbolic
ids), `fun` for one clause and one argument (the n-ary Figure 17 form needs
fresh identifiers `x1..xn`; `!X:Id` exists in rules, not in macros, so the
general form would have to be a run-time rule, not a macro). 19 lines.

## 5. What K gives and what it costs (e)

Gives:
* `krun program.sml` on either definition: an inferencer and an interpreter,
  from the same syntax, for free once it kompiles.
* `krun --search` enumerates non-deterministic outcomes. N has none: the
  only choices in the book (fresh `t`, `a`, `en`) are made deterministic by
  `!N`; `--search` would show the heating of `seqstrict` as one path.
* `kprove` proves reachability claims (`<k> P => V </k>`) by symbolic
  execution; a claim is about the trace, not a derivation.
* No LaTeX. K 3.x had `kompile --pdf`/`--backend latex`; the current manual
  mentions neither, and SIMPLE's source still carries `// TODO(KORE): support
  latex annotations #1799`. The typeset form of a K rule is the K source.

Costs, against the 88 rules (classification in the table below):
* 21 rules survive as one K rule whose text is the book's (axioms, lookups,
  side conditions), class S0.
* 34 rules are one computation rule whose judgement premises became
  K-generated heating/cooling (or one forwarding rule), class S1: the rule
  text shows only the conclusion and the non-judgement premises.
* 31 rules need explicit frames and 2-6 K rules each, class S2: the book's
  single rule is split across a rule that starts the sub-evaluation, one or
  more frame rules that resume it, and a restore. These are the rules where
  the context changes between premises (4, 14, 15, 17, 24, 26, 28, 86, 93,
  102, 112, 123, 154) or a result is post-processed or an alternative
  outcome (FAIL/packet) is dispatched (25, 29, 30, 41, 42, 43, 54, 103-106,
  109, 111, 113, 124, 125, 130, 149).
* 2 rules (7, 96) are sort injections: no text at all.
* Engine text the book does not have: 55 `[eng]` lines (frames, restores,
  helper syntax), 21 lines of unification, 11 contexts, 13 strictness
  attributes, 2 counter cells, 26 lines of uncertain syntax. Rule lines:
  170; whole file: 716.
* No derivation trees. `krun` yields a final configuration; `--search`/
  `--depth` yield traces of configurations. The book's derivation is not
  recoverable from a trace without re-parsing the `~>` stack.

## 6. Per-rule table

Lines count only `rule`/`context` lines inside the rule's block (frames'
`syntax` declarations and `[eng]` lines excluded). Class: S0 = book's text
in one rule; S1 = one rule + generated heating/cooling (or a forwarding
rule); S2 = several rules with explicit frames; I = sort injection.

| rule | lines | class | what changed |
|---|---|---|---|
| 1 | 1 | S0 | |
| 2 | 2 | S0 | `sigma > tau` = `instF` + `<nextUv>` |
| 3 | 2 | S1 | two productions (`{}` / `{exprow}`) |
| 4 | 2 | S2 | `oplusE` on entry, `tynamesIn` + `restoreC` frames |
| 5 | 1 | S1 | |
| 6 | 2 | S1 | two productions |
| 7 | 0 | I | `syntax Exp ::= AtExp` |
| 8 | 1 | S1 | both premises are `seqstrict`; `=T=` + fresh uv |
| 10 | 1 | S1 | 2 contexts |
| 11 | 1 | S1 | fresh uv for the arbitrary tau |
| 12 | 1 | S1 | 1 context |
| 13 | 1 | S1 | 2 contexts; `=T=` |
| 14 | 4 | S2 | `elabPat` then `mruleBody`, `arrowFrom`, `restoreC` |
| 15 | 4 | S2 | `plusU` on entry; `valClose` frame; `clos` function |
| 17 | 5 | S2 | `bindTyNames` pre-pass with `tn(!N)`; `datatypeDone` |
| 20 | 1 | S1 | 1 context |
| 23 | 1 | S0 | `.Dec` |
| 24 | 2 | S2 | `strict(1)`; `plusEnvL`, `restoreC` |
| 25 | 6 | S2 | pat, then exp, then `=T=`, then `and` tail |
| 26 | 6 | S2 | guessed mono VE + `recUnify`; check after |
| 28 | 5 | S2 | `t` read from the skeleton; `dbRest`, `dbJoin` |
| 29 | 6 | S2 | four productions (two options) |
| 30 | 6 | S2 | four productions |
| 32 | 1 | S0 | fresh uv |
| 33 | 1 | S0 | |
| 34 | 2 | S0 | |
| 35 | 3 | S0 | `isCon` check on the instance |
| 37 | 1 | S1 | |
| 40 | 1 | S1 | |
| 41 | 3 | S2 | `conPat` frame |
| 42 | 3 | S2 | `typedPat` frames |
| 43 | 6 | S2 | two productions (`<: ty>`), `layered` frame |
| 44 | 1 | S0 | |
| 46 | 1 | S1 | contexts over the tyseq (`//?`) |
| 47 | 1 | S1 | 2 contexts |
| 50 | 1 | S1 | |
| 52 | 1 | S1 | `sigMatch` builtin |
| 54 | 4 | S2 | `funMatch` builtin; `freshen` with `tn(!N)` |
| 86 | 6 | S2 | context for sigexp; `funClose`, `funRest`, `plusF` |
| 90 | 1 | S0 | |
| 91 | 1 | S0 | |
| 93 | 1 | S2 | `restoreEnv` frame (counted in the rule line) |
| 94 | 1 | S1 | |
| 96 | 0 | I | |
| 97 | 1 | S1 | `vid <> ref` vanishes: `refV` is not a `VId` |
| 98 | 1 | S1 | |
| 99 | 1 | S1 | `addr(!N)`; `<mem>` |
| 100 | 1 | S1 | `<mem>` |
| 101 | 1 | S1 | `apply` function |
| 102 | 2 | S2 | `appFrame` |
| 103 | 1 | S2 | `FAIL ~> appFrame` |
| 104 | 1 | S2 | `V ~> handleFrame => V` (installation rule is `[eng]`) |
| 105 | 2 | S2 | `[EV] ~> handleFrame`, `rethrow` |
| 106 | 1 | S2 | `FAIL ~> rethrow` |
| 107 | 1 | S1 | `strict` |
| 108 | 1 | S0 | |
| 109 | 2 | S2 | `orElse` frame |
| 110 | 1 | S1 | forwarding |
| 111 | 1 | S2 | `FAIL ~> orElse` |
| 112 | 2 | S2 | `mrBody`, `restoreEnv` |
| 113 | 1 | S2 | `FAIL ~> mrBody` |
| 114 | 1 | S1 | 1 context |
| 116 | 1 | S1 | functions 128/129 |
| 119 | 1 | S1 | 1 context |
| 122 | 1 | S0 | |
| 123 | 2 | S2 | `strict(1)`; `plusEnvL`, `restoreEnv` |
| 124 | 4 | S2 | context; `andBind`, `plusVEL` |
| 125 | 1 | S2 | `FAIL ~> andBind` |
| 126 | 1 | S1 | 1 context; `recVE` |
| 128 | 2 | S1 | functions |
| 129 | 2 | S0 | functions, four productions on two lines |
| 130 | 4 | S2 | four productions; `en(!N)`, `<ens>`; `plusVEL` |
| 132-137 | 1,1,1,2,2,2 | S0 | `matchAtPat` |
| 139 | 1 | S1 | |
| 143 | 1 | S1 | |
| 144 | 2 | S1 | |
| 145 | 2 | S0 | `isConvOf` builtin |
| 146 | 2 | S1 | |
| 147 | 2 | S0 | |
| 148 | 2 | S1 | `<mem>... A |-> V ...</mem>` |
| 149 | 2 | S2 | `layer` frame |
| 150 | 1 | S1 | |
| 154 | 4 | S2 | `applyFunctor`, `restoreB` |

Totals: static Core 85 lines / 35 rules; dynamic Core 68 / 47; Modules 17
/ 6; all 170 / 88. Derived forms 19. Dropped: none of the 88; rules
92/95/57 added as glue (records, strdec) because the calibration programs
need them; rules 38/39/141/142 (patrows) not written, as in N-H1.rs.
