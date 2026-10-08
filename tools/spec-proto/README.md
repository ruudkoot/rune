# runespec-proto: the H1 engine as an oracle for the Core (M3)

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
and the builtin and APPLY counts), `--latex N`.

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
  (a form `fromast.sml` does not translate, Modules mostly), `runespec:
  internal error: ...` (status 3), and the wrapper's `oracle failure`
  on a timeout.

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
| `signature matching: ...` | the prototype's `modules.sml` (the second pass replaces it) | signature-mismatch |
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
  over Rune's AST, with Rune's wording.
