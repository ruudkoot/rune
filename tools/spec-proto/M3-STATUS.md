# M3, first engine pass: the oracle over the Core

The H1 prototype engine is an oracle of `tests/run-spec.sh`
(`tests/spec/oracle-runespec.sh`, the contract of `tests/spec/README.md`;
`README.md` here says what it prints and the vocabulary of its
rejections). This file is the gate's record: what passes, what fails and
why, what it costs, and what the second pass must do. Date: 2026-10-08,
worktree `runespec` at 1a876d6b plus this pass (uncommitted).

    sh tools/spec-proto/build.sh
    sh tests/run-spec.sh --oracle "sh tests/spec/oracle-runespec.sh" --out tests/out/spec-proto/harness -j 4 --only tests/out/spec-proto/core-152.txt
    sh tests/run-spec.sh --oracle "sh tests/spec/oracle-runespec.sh" --out tests/out/spec-proto/harness -j 4 --only tests/out/spec-proto/err-67.txt
    sh tests/run-spec.sh --oracle "sh tests/spec/oracle-runespec.sh" --out tests/out/spec-proto/harness -j 4 --only tests/out/spec-proto/mod-15.txt

The logs are `tests/out/spec-proto/{core,err,mod}.log`, the oracle's output
per program under `tests/out/spec-proto/harness/`, the times under
`tests/out/spec-proto/harness/times/` (the wrapper writes
`$SPEC_OUT/times`, which the harness sets to its `--out`). `--only` is new
in `tests/run-spec.sh` (a substring filter cannot select a row: `ty.` is in
`err.wheretype_arity`); the three lists are the rows by name.

## The counts

Harness summaries (passed / failed / skipped / holes):

- the Core rows (dec, exp, ty, pat, lex: 152 programs): **140 / 12 / 0 / 0**
- the mod row (15): 2 / 13 / 0 / 0
- tests/errors (67): **50 / 13 / 4 / 0** (the 4 skipped are the RUNE entries of tests/spec-skip.txt)

Per row: dec 75/78, exp 36/38, ty 11/17, pat 11/11, lex 7/8; mod 2/15;
err 50/63. The Core rows pass at 92.1 per cent (the target was 90) and
every error program maps to a kind (0 holes). The mod row was not worked
on (the brief: keep the 4 calibration Modules programs running; they do:
`run-all.sh` gives 20/24, the loss against M2's 21 being
`ty.record.flex_program` under the strict reading below).

HaMLet, for the record (`tests/out/spec-hamlet.log`, M1): 218 of 292 over
all rows; on the 12 Core programs below HaMLet fails 7 the same way (the
two Bind programs, the three loops by memory, `default_wordneg`,
`flex_program`).

## The 12 Core failures, by cause

A reading where Rune and the book differ (4):

- `dec.fun.clauses_astra-function-clause-constructor-shadow`,
  `exp.fn_astra-constructor-scope`: `fun A ... ` and `fn A => A` where
  `A` is a constructor in scope. Statically the book agrees with Rune
  (rule 26's `C + VE` gives `A` status v for rule 34), but dynamically
  rule 126 evaluates the valbind in `E`, where `A` is still a constructor,
  so the pattern `A` is rule 136's constant pattern, the closure does not
  match it and rule 125 raises Bind. The oracle prints `runespec: uncaught
  exception Bind`; HaMLet does the same. Rune's reading (a `val rec` that
  rebinds a constructor binds a variable) belongs to the Rune layer.
- `ty.overload.default_wordneg`: `~` at type word. Figure 27 types `~` as
  `realint -> realint`; Rune (and the Basis Library's `Word.~`) extends
  the class to word. The oracle rejects with `overloaded operator not
  defined at type word`; HaMLet differs too.
- `ty.record.flex_program`: `fun getX r = #x r` used at two record types.
  Reading 4.11.records closes a row at the end of the top-level
  declaration and rejects one still open (restriction 4.11.flexible), as
  HaMLet does; Rune resolves a generalised flexible record by its later
  uses. The oracle's reading is the book's ("the program context must
  determine uniquely the domain"); `err.flex_unresolved` passes by the
  same rule.

A Basis gap (5):

- `lex.int64_literals` (Int64, Word64), `ty.overload.literal_real32`
  (Real32), `ty.overload.literal_wide` (WideChar, WideString),
  `ty.eqtype_basic` (array), `ty.overload.literal_intinf` (a literal
  beyond 63 bits at IntInf.int: Rune's overloading class Int holds
  IntInf.int; the book's holds int). None is Core; the prelude covers
  General, Bool, Int, List, Real, Word, Char, String, Option, ListPair.

Feasibility, the engine's cost on loops (3):

- `dec.fun.clauses_astra-tail-loop` (a million calls),
  `dec.fun.clauses_astra-tail-tuple` (a hundred thousand),
  `exp.while_loop` (a million iterations): each exceeds the 3 GB
  address-space limit (`Out of memory` after 61-76 s). The big-step
  rules nest a judgement per call, so a loop of n iterations is a
  derivation n deep: the engine's continuation stack and trail grow with
  it (the trail is truncated only when a dynamic judgement completes,
  solveFirst). HaMLet, also big-step, fails the same three by memory.
  See the feasibility condition below.

No oracle bug is left among the 12; the other 140 pass with stdout,
exit code and the 4.11 warnings (10 `.cwarn` programs in these rows)
identical to Rune's.

## The 67 error programs

50 PASS: the same kind as Rune. 4 skipped (`budget`, `extension`: Rune's).
13 FAIL, all Modules, the second pass's:

- 10 `unsupported` (a form `fromast.sml` does not translate): signature
  declarations and identifiers (`err.include_second_unbound`,
  `err.sharing_rigid`, `err.spec_duplicate`, `err.spec_rebind_nil`,
  `err.spec_tyvar_unbound`, `err.wheretype_arity`,
  `err.wheretype_rigid`), opaque ascription (`err.eqtype_opaque`,
  `err.opaque_abstract`), datatype and exception specifications
  (`err.sig_datatype_cons`, `err.sig_exception_by_val`).
- 2 accepted that Rune rejects: `err.eqtype_spec` (an `eqtype` spec:
  `fromast.sml` still maps `eqtype` to `type`, M3-TODO item 17) and
  `err.sig_val_general` (the value's scheme in the structure is less
  general than the signature's: the prototype's `sigMatch` instantiates
  both and unifies, M3-TODO item 15).

The kinds the Core rejections map to come from the vocabulary of
`README.md`; `tests/spec/kinds.txt` has a runespec block (7 lines) for
the wordings that are not Rune's. Positions are the deepest phrase the
rules reached (the last primitive failure); the error programs do not
compare them.

## Timing (the feasibility condition of M3)

Per program, wall seconds and maximum resident set from
`/usr/bin/time -f '%e %M'`, the 152 Core programs under `-j 4`, nice 19,
`ulimit -v 3000000`, on this machine (16 cores, 32 GB):

| | wall | RSS |
|---|---|---|
| median | 0.21 s | 48 MB |
| maximum | 76.5 s (`dec.fun.clauses_astra-tail-tuple`) | 3.0 GB (the limit; the three loops) |
| five slowest | tail-tuple 76.5 s, `exp.while_loop` 68.7 s, tail-loop 61.4 s, `dec.fun.clauses_multi` 4.8 s (`fib 20`, 22k calls, 3.7 s dynamic), `dec.fun.clauses_astra-fun-parameter-limit` 2.1 s | |
| total, 152 programs | 248 s of machine time; 41.4 s without the three loops | |
| errors and mod, 78 programs | 17.6 s, max 0.28 s | |

Against the condition (more than a minute or more than two gigabytes for
one program, or the Core programs together beyond about three minutes):
three programs exceed both bounds, and they alone push the total past
three minutes; the other 149 take 41 s together, 0.21 s median, of which
about 0.18 s is loading the three spec files (50-60 ms) and the prelude
(105 ms static, 25 ms dynamic). The three are loops of 10^5 to 10^6
iterations; the engine evaluates about 6000 function calls per second
(`fib 20`: 21891 calls in 3.7 s; 4.4 million rule attempts, 200 per call)
and a loop's depth is its iteration count. So the condition halts on the
loops as written: a big-step derivation of a million steps is not a
feasible object for this engine (nor for HaMLet). What would change it
is not the search but the shape: tail calls as a rule schema that reuses
the frame (a reading of rule 112 under the state convention, M4's
effects headroom is the place), or an engine that keeps only the
derivation's frontier. Everything else is within the bounds by a wide
margin.

Two engine fixes this pass were needed to get here, both invisible in
the rule text: a Dom membership (`vid notin Dom(E)`, rules 34, 45, 135)
is a lookup rather than the construction of the domain set (it cost 20
per cent of the dynamic phase, since E holds the prelude), and the sorts
of a metavariable name are memoised (another 20 per cent). The dynamic
phase is also deterministic by construction (first derivation, choice
points dropped, closures compared by their match), which is what made
the prelude elaborable at all: rule 136 compares the matched value with
`E(longvid)` even when `longvid` is a variable.

## The builtins, APPLY and the prelude

- `--check-spec` prints `engine: 32 builtins, 91 APPLY cases (78
  primitives)`. The builtins are the 31 of M2 plus `Abs` (4.9). The APPLY
  cases are the book's `=`, the 12 overloaded operators of Figure 27, and
  78 primitives by the names and types of `spec/prims.txt`: 42 of its 43
  `core` ones (all but `vector_from_list`, which no Core program reaches)
  and 36 of the Real and Word structures (`real_add` ... `word_xorb`).
  The loader refuses to start when a primitive the prelude names has no
  case.
- The prelude (`prelude.sml`): 260 lines, 209 declarations (73 at top
  level, 136 in 10 structures), naming 78 primitives. It is parsed with
  Rune's parser, converted, elaborated and evaluated through the rules at
  every start: 105 ms static, 25 ms dynamic, after 50-60 ms of loading the
  spec files; about 180 ms in all, 85 per cent of a typical program's
  wall time. It does not dominate the harness (152 programs, 41 s without
  the loops, of which 27 s is this fixed cost), so the cache of the
  initial basis (M7's item) is not built now. What it would need: the
  static basis is first-order (type schemes, type names with their
  attributes, the state's exception names) and serialises directly; the
  dynamic basis holds closures whose environments contain the closures
  (`Rec`), so the cache must write the DAG with back references or
  re-evaluate the prelude's dynamic part (25 ms) at load and cache only
  the static part (105 ms); the type-name and exception-name counters
  and the `exnames`/`tynames` tables must be restored with it.

## What changed in a rule's text

Nothing in any `rule`. `spec/sml97/core.rs` gained one line and a
comment in `restriction`: `4.4.closed` (a type function of a typbind or
datbind is closed, or its variables are scoped by an enclosing value
declaration), with the note that the 1997 revision deleted this sentence
from Section 4.4 (`statcor.tex`, a `\deletion`) and that Rune and HaMLet
both keep it; `err.tyvar_unbound_type` depends on it.

## What the second pass must do, in order

1. Modules (M3-TODO 13-23): `fromast.sml` for signature declarations and
   identifiers, `where type`, `:>`, `let` structure expressions, `local`
   at structure level, datatype/exception/structure/include/sharing
   specifications, functors with a spec parameter (needs `open`, which
   now runs); then the static semantics of 5.1-5.6 as the book writes it
   (realisations with `Supp`/`Yield`, instantiation as a search for phi,
   enrichment, matching by `Sigma >= E' < E`, `phi(E)` as the one builtin,
   rule 63/64/78's conditions), replacing `modules.sml`; `eqtype` (rule
   80, reading 80.equality); the cut-down `E |> I` (7.2). This decides 13
   mod and 13 err programs.
2. The dynamic loops: a tail-call schema or a frontier-only engine for the
   three loop programs (the feasibility finding above); and the trail
   truncation inside a judgement that has not completed.
3. The readings for the Rune layer (M4): `val rec` rebinding a
   constructor (rule 126 in `E + VE`); `~` on word (Figure 27); flexible
   records resolved by later uses (4.11.records); 4.4.closed as declared;
   the overloading classes of Rune (Int with Int64 and IntInf, Real with
   Real32, String and Char with the wide ones) over `basis overloading`.
4. The Basis beyond the Core prelude (M7): Int64, Word64, IntInf, Real32,
   WideChar, WideString, Array, and `Real.fmt`.
5. M3-TODO 6, 8, 9: the initial basis from the parsed `basis` section
   instead of `basis.sml`'s copy; the overloading of special constants
   (reading E.scon beyond `int`); a `where` interpreter or the honest
   count (32 builtins stay).
6. Rules 187-189 run from their text (a negated judgement premise), with
   `plus` on Basis + Basis; the derivation export of M3's brief (20 rules
   to HOL4, derivation trees on ten programs) is untouched by this pass.
7. The approximation this pass introduced: a datatype's fresh type name
   starts with the equality attribute, so an abstype body may use `=` at a
   type whose constructors do not admit it (rule 19 before `maximises`);
   evaluating `TE maximises equality` right after the datbind premise
   removes it.
