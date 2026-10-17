# runespec's engine as M3 left it: the H1 engine as an oracle for the Core

(The paths below are those of M3: `tools/spec-proto/runespec-proto` is now `bin/runespec`, `tools/spec-proto/X.sml` is `src/spec/X.sml` with `unify`, `exhaust` and `main` renamed `specunify`, `specexhaust` and `specmain`, the prelude is `spec/sml97/prelude.sml`, the HOL export `spec/generated/hol`; `spec/notes/README.md`.)

The prototype engine of `docs/plans/specification.md` (D3, D6, D7) runs
the book's rules of `spec/sml97/*.rs` by search with unification. Since
M3's first pass it is also an oracle under the contract of
`tests/spec/README.md`: it reads a program with Rune's parser, converts
Rune's AST to the spec's phrase terms (`fromast.sml`, with the derived
forms of Appendix A), elaborates and evaluates every top-level
declaration through the rules (`main.sml`, rules 187-189 under reading
8.batch: the first failing topdec ends the program), and reports as the
harness expects.

    tools/spec-proto/build.sh                       # MLton, 64-bit int and word (the VM's are 63 bits)
    tools/spec-proto/runespec-proto SPECS... PROG.sml --oracle [ARGS...]
    sh tests/spec/oracle-runespec.sh PROG.sml [ARGS...]    # the wrapper the harness calls; times under tests/out/spec-proto/times
    sh tests/run-spec.sh --oracle "sh tests/spec/oracle-runespec.sh" -j 4 --only LIST   # LIST: program names, one per line
    sh tools/spec-proto/run-all.sh TAG              # the 20 + 4 calibration programs, as before M3

Other options: `--count` (the counters and timings on stderr; before
`--oracle`, since what follows `--oracle` is the program's arguments; since
the second pass also the longest trail, the tail calls, the frames kept and
dropped), `--derive static|dyn|both`, `--derive-cap N` (with `--derive dyn`:
the depth below which the dynamic derivation is built in full; below it the
rules run as tail calls and their nodes are not kept, and the printed tree
says so; default 1000), `--trace`, `--static-only`, `--no-prelude`,
`--allow-prim` (a program may use `_prim "NAME" : ty`, as the prelude
does), `--check-spec` (the census, now with each rule's conclusion phrase
and the builtin and APPLY counts; the tail rules declared against the
rules of the shape), `--latex N`, `--hol RULES --out DIR` (the HOL4 export
of the chosen rules, below).

## What the oracle prints

- The program's output on standard output (the `print` primitive).
- Section 4.11's warnings (`exhaust.sml`, restrictions 4.11.match and
  4.11.valbind) as `FILE:LINE:COL: warning: MESSAGE`, with the messages
  `match is not exhaustive (missing case: W)`, `redundant match rule`,
  `binding is not exhaustive (missing case: W)`, at the positions Rune
  reports them: a `fn` or `case` at its expression, a redundant rule at
  its pattern, a binding at its pattern, the clauses of a `fun` at the
  function (the derived form of Figure 17 is checked as one match).
- A rejected program: status 2 and a first line `FILE:LINE:COL: error:
  MESSAGE`. The position is that of the phrase at which the last
  primitive failure of the search happened (a lookup that was undefined,
  a unification that failed, a check that was false), which is the
  deepest phrase the rules reached; the message is the vocabulary below.
  Rune's parser's and lexer's rejections are passed through with Rune's
  wording.
- An uncaught exception: status 1 and `runespec: uncaught exception NAME
  [PAYLOAD]`, the payload printed as `runtime/runtime.c` prints it (an
  int, a string in quotes, `0wx...`, a real, a char, or `<value>`).
- The oracle's own failures: `error: not supported by the oracle: ...`
  (a form `fromast.sml` does not translate: since the Modules pass only
  the forms that are not Standard ML, a signature or functor declaration
  inside a structure, and Rune's extensions), `runespec: internal error:
  ...` (status 3), and the wrapper's `oracle failure` on a timeout.

## The vocabulary of rejections

Small and fixed; `tests/spec/kinds.txt` maps each line to a kind (the
runespec block at its end, after Rune's and HaMLet's). Where the words
are Rune's, the line of Rune's part of the table applies.

| wording | when | kind |
|---|---|---|
| `unbound identifier X` | `C(longvid)`, `E(longvid)` undefined (rules 2, 35, 41, 91, ...) | unbound-identifier |
| `unbound type constructor X` | `C(longtycon)` undefined (rules 18, 46) | unbound-identifier |
| `unbound structure X` | `C(longstrid)` undefined (rule 22, long identifiers) | unbound-identifier |
| `type mismatch: T1 vs T2 (rule N: PREMISE)` | a judgement premise's output pattern or a side condition `L = R` failed to unify | type-mismatch |
| `type T does not admit equality` | an equality type variable bound to `T` (4.4) | equality-type |
| `explicit type variable 'a is rigid: ...` | `'a` (Section 4.6) unified with another type, or used at an overloaded operator | rigid-tyvar |
| `explicit type variable 'a cannot be generalised` | rule 15's `U inter tyvars VE' = {}` | tyvar-ungeneralisable |
| `explicit type variable 'a is already in scope` | restriction 2.9.scoping | tyvar-scope |
| `the declaration contains a type variable that cannot be generalised (rule 87: tyvars B'' = {})` | the top-level check | toplevel-free-tyvar |
| `local datatype t escapes its scope (rule N: ...)` | `tynames tau subset T of C` of rules 4, 14, 26 | type-escape |
| `duplicate variable 'x' in pattern` | rules 39 and 45 (`Dom VE inter Dom VE' = {}`, `vid notin Dom VE`) | duplicate-variable |
| `duplicate variable 'x' in val declaration` | restriction 2.9.bindings | duplicate-variable |
| `duplicate type constructor 't'`, `duplicate constructor 'C'`, `duplicate exception constructor 'E'`, `duplicate function name 'f'` | restriction 2.9.bindings | duplicate-binding |
| `duplicate record label l` | restriction 2.9.rows | duplicate-label |
| `duplicate type variable 'a` | restriction 2.9.tyvarseq | duplicate-tyvar |
| `'nil' cannot be rebound` | restriction 2.9.reserved (true, false, nil, ::, ref; it in datbind and exbind) | rebind |
| `val rec right-hand side must be a function expression` | restriction 2.9.rec | valrec |
| `unbound type variable 'a` | restriction 4.4.closed (Rune's and HaMLet's reading, not the 1997 book's) | unbound-tyvar |
| `constructor C expects an argument (rule 35: ...)` | rule 35's `sigma > tau^(k) t` fails for a constructor with an argument | constructor-arity |
| `constructor C takes no argument (rule 41: ...)` | rule 41's `sigma > tau' -> tau` fails for a constant constructor | constructor-arity |
| `overloaded operator not defined at type T` | an overloading class (Appendix E) has no member `T` | overload |
| `integer constant N is out of range for the type int`, `word constant ... word` | reading E.scon, the VM's 63 bits | literal-range |
| `unresolved flexible record: ...` | restriction 4.11.flexible, reading 4.11.records (an open row at the end of the topdec) | flex-record |
| `type constructor applied to the wrong number of type arguments (rule 46: arity t = k)` | the delayed arity check | type-arity |
| `circular type T` | the occurs check | type-mismatch |
| `signature matching: value x is not defined in the structure`, `... type t ...`, `... structure S ...` | 5.5, Dom E1 includes Dom E2 (rules 52-54 through `Sigma >= E' < E`, reading 5.6.match) | signature-mismatch |
| `signature matching: value x has type T in the structure but T' in the signature` | 5.5, sigma1 > sigma2 | signature-mismatch |
| `signature matching: x is a constructor in the signature but not in the structure`, `... an exception ...` | 5.5, is1 = is2 or is2 = v | signature-mismatch |
| `signature matching: datatype t has different constructors`, `type t is a datatype in the signature but not in the structure` | 5.5, VE1 = VE2 or VE2 = {} | signature-mismatch |
| `signature matching: type t is T in the structure but T' in the signature` | 5.5, theta1 = theta2 | signature-mismatch |
| `signature matching: type t must admit equality but T does not` | 5.2, phi(t) admits equality if t does | signature-mismatch |
| `signature matching: type t has K parameter(s) in the signature but N in the structure` | 5.2, phi(t) has the arity of t | type-arity |
| `unbound signature S`, `unbound functor F` | `B(sigid)`, `IB(sigid)`, `B(funid)` undefined (rules 63, 163, 54, 154) | unbound-identifier |
| `type t is not a flexible type of the signature` | rule 64's `E(longtycon) = (t, VE)` with a type function at `longtycon` or `t notin T of B`; rule 78's `E(longtyconi) = (ti, VEi)` or `{t1, ..., tn} inter T of B = {}` | rigid-tycon |
| `type t has K parameter(s) but its definition has N` | `phi = {t |-> Lambda alpha^(k). tau}` of rule 64 and `phi = {t1 |-> t, ...}` of rule 78 are realisations (5.2) | type-arity |
| `datatype t can only be identified with another type name` | rule 64's `phi(E) well-formed` | rigid-tycon |
| `type t is an equality type but T does not admit equality` | rule 64's `Lambda alpha^(k). tau admits equality, if t does` | signature-mismatch (Rune's table) |
| `duplicate specification of value 'x'`, `... type 't'`, `... structure 'S'`, `... exception 'E'` | rule 77's `Dom(E1) inter Dom(E2) = {}`; restriction 3.5.descriptions | duplicate-binding |
| `duplicate structure 'S' in the binding`, `... signature ...`, `... functor ...` | restriction 3.5.bindings | duplicate-binding |
| `'nil' cannot be rebound`, `unbound type variable 'a`, `duplicate type variable 'a` | restrictions 3.5.reserved, 3.5.tyvars, 3.5.tyvarseq | rebind, unbound-tyvar, duplicate-tyvar |
| `not supported by the oracle: ...` | `fromast.sml` | unsupported |

## The engine's additions in M3 (beyond the rule text)

- Positions: every phrase term is wrapped `Con ("@pos", [Int offset,
  phrase])`; `Term.deref` looks through it, so the rules never see it;
  `Unify.bindVar` binds the raw term, so a metavariable bound to a phrase
  keeps its position; `Engine.solve` records the position of the goal
  (or of the nearest enclosing phrase with one) in every member, and
  `Engine.lastFailure` is the last primitive failure with its rule,
  premise text, reason and phrase (`Errors.wording` turns it into the
  line above).
- Equality types: a unification variable carries `eq`; binding it forces
  the term to admit equality (`Unify.forceEq`: `''a`, equality type
  names, `ref`, records; not `->`), an overloaded class loses `real`;
  `instantiate` makes `''a` an equality variable and `generalise` names
  one `''aN`. Rule 69/70's `admits equality` is unchanged.
- The dynamic semantics is deterministic (sorted metavariables): a
  dynamic judgement takes its first derivation and drops the choice
  points inside it (`Engine.solveFirst`, `Unify.truncate`), builds no
  derivation kids unless `--derive dyn`, and never resolves or prints a
  value (closures are DAGs); in the dynamic phase two closures compare by
  their match (`Term.isClosure`), since rule 136 compares a matched
  value with `E(longvid)` even when `longvid` is a variable.
- The tail-call schema (D7; the second pass, `M3-STATUS.md`): the
  `execution` section declares `tail rule N` for the dynamic rules whose
  last premise is a judgement whose result and state are the conclusion's
  (21 Core rules: 93, 94, 96, 102, 104, 105, 109-113, 118, 120, 124, 139,
  141-144, 146, 148); `--check-spec` infers the shape from the rule text
  and reports the two sets against each other. The engine calls such a
  premise in tail position: no continuation is wrapped, the rule's record
  is dropped, the trail above the enclosing judgement's entry is dropped
  (`Unify.truncate` to `Engine.dynBase`; the dynamic phase never
  backtracks into a completed judgement, so those entries only restore
  garbage), and the call is raised to the driver loop of the innermost
  `solveFirst` (`Engine.TailCall`), so the SML stack holds only the
  premises not in tail position. Where a sibling rule needs the result
  (103 for 102's `FAIL`, 111 for 109's, 105/106 for 104's packet), the
  group of members becomes a frame of the continuation (`Engine.KTail`,
  data, not a closure); at the next tail call every frame that would pass
  the called judgement's every result through unchanged is dropped
  (`frameDead`, by the sorts of the output metavariables and the packet
  convention), so a loop keeps no frame per iteration. A result delivered
  to a frame is raised to the driver too (`Engine.Deliver`). The
  derivation node of a rule run as a tail call is not built; with
  `--derive dyn` the schema is off below `--derive-cap`.
- Rules 22 and 121: a sequence `longstrid1 ... longstridn` of the
  production stands for one argument `Con ("seq", xs)` of the phrase,
  which binds `longstrid1`, `longstridn` and the vector `longstrid^(k)`
  (`Engine.unifyPhrase`); the iterated side condition runs its first
  member once per element and binds the vector `E^(k)` of the outputs
  (`Engine.evalCond`, `@iterate`); the conclusion's `E1 + ... + En` is
  the fold over that vector (`Engine.inst`).
- `Abs(TE, E)` (4.9) is a builtin: the constructors of `TE`'s type
  structures are hidden and its type names replaced, in `TE` and `E`,
  by new names that do not admit equality.
- `C (+) (VE, TE)` (rule 19) is the pair injected as an environment.
- The primitives: `_prim "NAME" : ty` is the identifier `_prim:NAME` of
  the initial basis with the scheme `forall 'a. 'a`, fixed by the type
  constraint; its value is the basic value `NAME`, whose APPLY case is in
  `basis.sml` (the names and types of `spec/prims.txt`).
- The prelude (`prelude.sml`): the top-level environment and the
  structures General, Bool, Int, List, Real, Word, Char, String, Option
  and ListPair as far as the Core programs reach, elaborated and
  evaluated through the rules at every start (its cost is in
  `M3-STATUS.md`).
- Section 2.9's restrictions and 4.4.closed are checked by `fromast.sml`
  over Rune's AST, with Rune's wording; so are Section 3.5's (the Modules
  pass).

## The Modules pass (M3, third engine pass; `M3-STATUS.md` has the numbers)

- `fromast.sml` converts every Modules form of Rune's AST to the phrase
  terms of `modules.rs`, with the derived forms of Figures 18 and 19:
  `funid (spec) = strexp` becomes `funid (strid : sig spec end) = let open
  strid in strexp end` with a new `strid`; `where type ... and type ...`
  becomes nested `where type`; `include sigid1 ... sigidn` and `type t =
  ty` in a specification are Rune's parser's; `spec sharing longstrid1 =
  ... = longstridk` becomes the `sharing type` equations of every type
  constructor specified in both structures, found through the signature
  identifiers (a table of the signature declarations converted so far)
  and `include`. A sequence of specifications is left-nested so that a
  sharing specification applies to everything before it. `reduce` gives
  the reduced syntax of 7.1 (no `: ty`, `of ty`, `where type`, `sharing`).
- Signature matching is the defines of 5.2-5.6 (`modules.sml`): for
  `Sigma >= E' < E` the realisation is read off E at the paths of the
  bound names (reading 5.6.match), checked to be a realisation (arity,
  equality), applied as `phi(E0)`, and `E > E'` is checked by the five
  clauses of 5.5 (type functions equal up to the bound variables, schemes
  by instantiation with the signature's variables rigid, constructor
  environments equal or empty, statuses equal or v); rule 54 matches the
  parameter the same way and renames the result's bound names apart
  (reading 54.names). Rule 63's lookup `B(sigid)` returns the signature
  with its bound names renamed apart, which is how its side condition is
  met.
- The engine runs rule 78's indexed lookup `E(longtyconi) = (ti, VEi), i
  = 1..n` once per element of the phrase's sequence, expands the
  ellipses `{t1, ..., tn}` and `{t1 |-> t, ..., tn |-> t}` over the
  vector, and takes the generator `t in {t1, ..., tn}` by reading
  78.choice (the first that admits equality, else the first). Rule 80's
  fresh name has an undetermined equality attribute until rule 69 or 70
  settles it (reading 80.equality); `X admits equality, if Y does` reads
  its antecedent without settling. `phi(A)` and `phi(E) well-formed` are
  builtins (`realise`, `wellformed`; 34 builtins in all).
- Dynamically: `Inter B`, `IB(sigid)`, `IB(longtycon)` through the
  structure interfaces, `IB + I`, `B + B'` (5.1) and the cut-down `E |> I`
  of 7.2 (rules 152-154: a hidden component is gone after `open`), the
  functor closures of rule 182, and the 12 Modules tail rules (150, 154,
  155, 156, 158, 162, 164, 173, 183-186) declared in `modules.rs`'s
  execution section.
- `Dom(E)` of an environment (rule 77) is the tagged union of its three
  domains, so that a value and a type of the same name do not clash.
- The unifier checks the equality obligations of one unification once
  its structure has unified (`Unify.eqPending`): a term that both fails
  to unify and admits no equality is reported as the mismatch, as Rune
  does (`err.functor_generative_types`: two applications of a functor give
  distinct `d`, which admit no equality either since their constructor
  carries the parameter's abstract `t`). A failure is a failure either way.

## The derivation format (`--derive static|dyn|both`)

`deriv.sml` prints one node per line, the kids indented by two spaces
under their parent, one tree per top-level declaration (the static tree
first, then the dynamic one with `--derive both`):

    [rule N<.i>] INPUTS |- PHRASE => OUTPUTS

`N` is the book's rule number and `.i` the option instance after
expansion (`13.1` is rule 13 with `| match` present, `25.1` rule 25 with
`and valbind`); `INPUTS` are the judgement's inputs before the turnstile,
abbreviated (`C/E{10,12,150}` is a context whose environment has 10
structures, 12 types and 150 values; `C{U=...}` shows a non-empty U;
`E{...}` an environment; `s{a,e}` a state with `a` addresses and `e`
exception names; a function closure prints as `(fn-closure, E, VE)` and a
map of more than six entries as `{n entries}`); `PHRASE` is the phrase
pretty-printed from the spec's term (`pretty.sml`, the derived forms
already applied, so `n * fact (n - 1)` reads `* {1 = n, 2 = fact (- {1 =
n, 2 = 1})}`); `OUTPUTS` are the outputs, the static ones resolved. Inputs
and phrases are cut at 40 and 60 characters, outputs at 80. A dynamic
tree deeper than `--derive-cap N` (default 1000) ends with the line
`(dynamic derivation capped at depth N: the judgements called in tail
position below it are not shown; --derive-cap N)` and the rules below
the cap run as tail calls without nodes (D7). The ten dumps of M3 are
under `tests/out/spec-proto/derivations/` with their `--count` line in
`NAME.err` and `/usr/bin/time -f '%e %M'` in `NAME.time`:

    for p in dec.valrec_fn ...; do
      /usr/bin/time -f '%e %M' -o derivations/$p.time tools/spec-proto/runespec-proto \
        spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs tests/lang/$p.sml \
        --derive both --count > derivations/$p.txt 2> derivations/$p.err; done

What a replay (judge 4 of *Testing runespec*, M9) needs that the line does
not carry: the inputs and outputs in full rather than abbreviated and cut
(the abbreviation is `Term.short`, the cut `Deriv.cut`; a `--derive-full`
would print `Term.toString` of each), the phrase as the spec's term rather
than pretty-printed (so that a checker can match it against the rule's
conclusion without parsing), the instantiated side conditions of the node
(the engine evaluates them and keeps only the kids), and the dynamic
state before and after a node (the convention threads it; `D` records
only `ins`, `phrase`, `outs`). The node record `Engine.deriv` has `rule`,
`inst`, `key`, `ins`, `phrase`, `outs` and `kids`, so the first three are
a printer's change; the side conditions and the state are an engine
change (keep them in `D`).

## The HOL4 export (`--hol RULES --out DIR`, M3)

(Superseded in M9: `prover.sml` exports the whole specification for HOL4, Rocq, Lean 4 and Isabelle,
`--hol | --rocq | --lean | --isabelle [--rules RULES] --out DIR`; spec/notes/M9-provers.md.  What follows is M3's
state.)

`hol.sml` was the first prover backend of D8: it writes three HOL4 theory
scripts for the loaded spec and the chosen rules,

    tools/spec-proto/runespec-proto spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs \
        --hol 1-15,17,20,26,28,29 --out tools/spec-proto/hol
    cd tools/spec-proto/hol && Holmake -j 1        # 17 s; the generated files and the Holmakefile are committed

- `SpecPreludeScript.sml` (48 lines): the prelude, written by the
  backend: sets as lists (`insertSet`, `unionSet`, `interSet`, `diffSet`,
  `subsetSet`, `setOfList`), finite maps as association lists
  (`lookupMap`, `Dom`, `Ran`, `plusMap` with the book's `f + g`), atoms
  as numbers (`Type atom = num`).
- `SpecObjScript.sml` (472 lines): generated from the loaded data. The
  identifier classes of the `syntax` section as type abbreviations
  (strings; a long identifier is `string list # string`; a special
  constant its kind and text). The object classes of the `objects`
  section the chosen rules reach, each from its line: `X ::= alts` is a
  datatype with a constructor `X_head` per alternative (the head is the
  engine's: `Type_tyvar`, `Type_rec`, `Type_arrow`, `Type_con`,
  `TypeScheme_forall`, `TypeFcn_Lambda`, `IdStatus_c`), `X = A, B, C` a
  datatype with one constructor `X` (`Env`, `Context`), `X t with a : nat,
  b : bool` an atom with attributes (`TyName atom num bool`, with `stamp`,
  `arity`, `equality`), `A -fin-> B`, `Fin A`, `A^k` and `A * B` type
  abbreviations, inlined inside a `Datatype` block and declared by name
  after it; the blocks are ordered by dependency, a cycle in one block.
  The phrase classes the rules reach, as one `Datatype` block with a
  constructor per production named `Class_symbols` (the production's
  symbols spelt out: `Exp_exp_handle_match`, `Atexp_lb_exprow_rb`,
  `Dec_val_tyvarseq_valbind`; an option is an `option`, `X1 ... Xn` a
  list, an Xseq a list). Then the operations of 4.2-4.9 the rules use,
  one HOL definition per define, named by the engine's operation head and
  the class it acts on (`T_of_Context`, `plus_Context_ValEnv`,
  `oplus_Context_TyEnv`, `tynames_Type`, `tyvars_ValEnv`,
  `lookup_LongVId_Context`, `generalises`, `Clos_C_valbind`,
  `maximises_TyEnv`): these are the backend's own text, the define
  bodies transcribed by hand (the `where` sublanguage is not interpreted,
  M3-TODO item 9), with `nonexpansive` and the variables a pattern binds
  as inductive relations (the book's grammar `nexp`). The builtins the
  prelude leaves uninterpreted are `new_constant`s listed in a comment:
  `type_of_scon`, `exn`, `tyname_ref`.
- `SpecRulesScript.sml` (241 lines): one `Inductive elab:` whose
  constructors are the rule instances after option expansion (27 for the
  20 rules), each with the book's text of the rule as its comment: a
  judgement premise is `elab_cls inputs phrase outputs`, a side condition
  a HOL term (`C(longvid) = (sigma, is)` is `lookup_LongVId_Context C_
  longvid = SOME (sigma, is)`, `sigma > tau` is `generalises sigma tau`,
  `forall (t, VE') in Ran TE, t notin T of C` is an `EVERY` over `Ran TE`
  with the type name bound through `TypeFcn_of_TyName`, `vid notin Dom C`
  a lookup giving `NONE`), the outputs coerced where the book abuses a
  subclass (`tau` for a scheme, `t` for a type function, `alpha^(k)` for a
  type vector, `vid` for a `longvid`). A judgement a premise mentions
  without a chosen rule is a parameter (`elab_ty`, `elab_pat`,
  `elab_exbind`). Modes, readings and the premise kinds are not exported;
  `C`, `T`, `F` are written `C_`, `T_`, `F_` because HOL has constants of
  those names. A dynamic rule is refused: the state and exception
  conventions are exported as M9 decides.
