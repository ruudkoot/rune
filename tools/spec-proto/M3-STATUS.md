# M3: the oracle over the Core, and the gate's loops

Three passes: the first (below) made the engine an oracle over the Core and
found the three loop programs infeasible; the second (*M3, second engine
pass: the loops and the feasibility condition*) answered that finding with
the tail-call schema of D7 and wrote the verdict against the feasibility
condition; the third (*The Modules pass*, at the end of this file) ran the
static and dynamic semantics of Modules as the book writes them, which
decided the mod row and the module error programs.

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

# M3, second engine pass: the loops and the feasibility condition

Date: 2026-10-08, worktree `runespec` at 4f648c43 plus this pass
(uncommitted). The item: the three Core programs the first pass could not
run (`dec.fun.clauses_astra-tail-loop`, a million calls;
`dec.fun.clauses_astra-tail-tuple`, a hundred thousand; `exp.while_loop`, a
million iterations), which decide the roadmap's gate. Everything below was
measured on this machine under the worktree's rules (`ulimit -v 3000000`,
nice 19, `/usr/bin/time -f '%e %M'`; the harness with `-j 4`).

    sh tools/spec-proto/build.sh
    sh tests/run-spec.sh --oracle "sh tests/spec/oracle-runespec.sh" --out tests/out/spec-proto/harness2 -j 4 --only tests/out/spec-proto/core-152.txt   # tests/out/spec-proto/core2.log
    ... --only tests/out/spec-proto/err-67.txt   # err2.log;  --only mod-15.txt   # mod2.log

## Where the memory went

The three programs, run as the first pass ran them (the engine of 4f648c43,
the oracle wrapper): `tail-tuple` 239 s and 3.0 GB, `Out of memory` (the
first pass saw 76 s: the time of a run that dies in the collector varies
with what the machine is doing; the memory does not). To see the shape,
the same loops scaled to 10^3 and 10^4 iterations (the programs under
`tests/out/spec-proto/`'s scratch copies; `@MLton gc-summary --` for the
collector's figures, `--count` for the engine's):

| iterations | wall | max heap | max stack | GC | rule attempts | unifications |
|---|---|---|---|---|---|---|
| tail-loop 10^3 | 1.06 s | 485 MB | 7.4 MB | 33 % | 458 per iteration | 1043 per iteration |
| tail-loop 10^4 | 8.5 s | 2.48 GB | 58 MB | 22 % | 458 per iteration | 940 per iteration |
| tail-tuple 10^4 | 10.0 s | 2.61 GB | 59 MB | 28 % | 441 | 953 |
| while_loop 10^4 | 12.5 s | 3.04 GB (the limit) | 60 MB | 29 % | 566 | 1259 |

So about 200-250 KB of heap and 6 KB of stack are retained per iteration,
and the time per iteration (0.85 ms at 10^3) grows with the heap (1.0-1.25
ms at 10^4: the collector copies the whole live set at every major
collection). An iteration of the loop is some 35-45 nested dynamic
judgements (`loop (n-1)` is rule 102, whose match is rule 109, whose body
is rule 112, whose `if` is another application of rules 102/109/112 with
rule 111 for the second match rule, and so on down to the next call), none
of which completes before the loop ends, because the big-step derivation of
a loop is as deep as the loop. What each nesting kept:

- the SML stack: `solveFirst` is called from `runShared` for every
  judgement premise and returns only when the premise has a derivation, so
  the frames of `solve`/`runGroup`/`runShared`/`solveFirst`/`deliver` of
  every open judgement are live: ~150 bytes a judgement, the 6 KB per
  iteration above (3 per cent of the total);
- the trail: `solveFirst` truncates the trail only when its judgement
  completes, so every binding made on the way down stayed (the conclusion
  unification of every rule tried, the acceptance of every result into its
  members): the 10^4 loop reached a trail of some 400,000 entries, each a
  cons cell, a pair and the saved variable record, ~70 bytes;
- the members of every open rule group (the seven application rules 97-103
  all unify with `exp atexp` and all stay members until the operator's
  value is known; each member a record with its metavariable environment,
  its remaining premises, its `kids` list, which `advance` extended with a
  derivation node per completed premise even when no derivation was kept),
  and the continuation closures of `runShared` holding them;
- the instantiated inputs of every open premise: rule 112's `E + VE` and
  rule 102's `E' + Rec VE` each copy the prefix of the environment's
  value map (`mapPlus` over an association list of 200 entries, the
  prelude's) up to the insertion point, ~100 cons cells, which the member
  then references.

The state map is not where the memory went: `exp.while_loop`'s state has
three addresses (the prelude allocates none), so `s + {a |-> v}` copies
at most three cells per assignment and the old state is garbage as soon as
the assignment's rule concludes. The association list stays; a program
with thousands of live addresses (an array of references) would want the
balanced map of `src/util/ordmap.sml`, and nothing in the Core rows does.

## The tail-call schema

What the dynamic phase allows (`engine.sml`, the comment at `cont`): it is
deterministic (a judgement's first derivation is its only one, and its
inputs are ground), so once a rule's earlier premises are done nothing in
the search will be undone, and the last premise can be run in place of the
rule. The schema, in three parts:

1. **Declared and inferred.** `spec/sml97/core.rs`, section `execution`,
   gained one line per rule: `tail rule N` for the 21 Core rules whose
   last premise is a judgement whose outputs are the conclusion's outputs,
   written without an operation, and whose state passes through (the
   convention's threading, or the same metavariable on both sides): 93, 94,
   96, 102, 104, 105, 109, 110, 111, 112, 113, 118, 120, 124, 139, 141,
   142, 143, 144, 146, 148 (23 instances after option expansion). The
   loader infers the same shape from the rule text (`RsParse.tailShape`)
   and `--check-spec` prints both sets against each other: the shape fits
   33 dynamic rules, the 21 declared and 12 of the Modules dynamic rules
   (150, 154-156, 158, 162, 164, 173, 183-186), which are left for the
   Modules pass to declare; a rule declared but not of the shape would be
   a WARNING and is not run as a tail call. The text declares, the
   inference checks, as the roadmap prefers.
2. **The call.** When every member of a rule group that shares the next
   judgement call is at its last premise or sibling to one that is
   (`isTailMember`: a declared rule, one premise left, nothing delayed),
   the engine does not wrap a continuation: the group becomes a frame of
   the continuation only if some result of the called judgement would
   not pass through it unchanged (`frameDead`: for each sort the
   judgement's output can have, by the `metavars` classes, the first
   member in rule order that handles it, by its pattern or by the packet
   convention, must be a tail member; rule 103 needs the match's `FAIL`,
   111 the mrule's, 105 and 106 the exempt rule 104's packet), and at
   every tail call the frames above that are dead for the called
   judgement are dropped (`stripDead`: a call to `exp` cannot return
   `FAIL`, so the frames waiting for a `FAIL` are gone). The trail is
   truncated to the entry of the enclosing judgement (`Engine.dynBase`),
   the member's record is released, and the call itself is raised to the
   driver loop of the innermost `solveFirst` (`Engine.TailCall`), as is a
   result delivered to a frame (`Engine.Deliver`), so that the SML stack
   unwinds: it then holds only the premises not in tail position, which
   is the program's syntactic nesting. The continuation is data (`K` of
   a function for the static phase, `KTail` of a frame), so the static
   phase is untouched: it still builds its derivations and backtracks.
3. **The derivation.** No node is built for a rule run as a tail call.
   With `--derive dyn` the schema is off below `--derive-cap` (default
   1000): a small program's tree is complete and identical to the first
   pass's (178 nodes on a three-call loop, both binaries), and a deep one
   prints the tree to the cap and then `(dynamic derivation capped at
   depth N: ...)`, which is D7's trees on demand and capped.

Two smaller engine changes came with it, both invisible in the rule text:
`solve` unifies a rule's conclusion phrase before its inputs (the phrase is
what tells the rules apart, so a rule that does not apply costs one failed
constructor comparison and no binding), and the metavariable, operator and
lookup checks no longer allocate (`varForMeta`, `isOpName`, `mapFind`'s
string path, `sortOk`'s phrase-class test), after a profile of the loop
(`mlton -profile time`) showed a flat picture: `deref` 9 %, the collector
10 %, string allocation and comparison 16 %, `sortOk` 8 %, `inst` 4 %,
lookups 7 %.

## The three loops, before and after

Before: the first pass's table (61-77 s, 3.0 GB, `Out of memory`, the
program never finishing). After, the engine of this pass:

| program | iterations | wall | RSS | tail calls | frames kept / dropped | trail max |
|---|---|---|---|---|---|---|
| `dec.fun.clauses_astra-tail-loop` | 10^6 | 308.7 s | 50 MB | 37.0 M | 9.0 M / 9.0 M (3.0 M at a call) | 7,781 |
| `dec.fun.clauses_astra-tail-tuple` | 10^5 | 37.9 s | 50 MB | 3.1 M | 0.7 M / 0.7 M (0.2 M at a call) | 7,781 |
| `exp.while_loop` | 10^6 | 368.8 s | 50 MB | 43.0 M | 11.0 M / 11.0 M (6.0 M at a call) | 7,781 |

(Standalone runs of the oracle binary with `--count` under a 900 s limit,
the three at once; the wall times are the dynamic phase to within 0.3 s.
"Frames dropped" counts the frames released when their result arrived or,
in parentheses, at a later call to `exp` that could not return what they
waited for; the two figures are equal because no frame survives an
iteration. The rule attempts: 458 million, 44 million and 566 million.)

The space is bounded: the scaled loops have a maximum heap of 31 MB and a
stack of 1.1 MB at 10^3 and at 10^4 iterations alike (the RSS of 50-65 MB
is the loaded spec, the prelude and the collector's headroom), the trail
never exceeds the static phase's 7,781 entries, the collector takes 10 per
cent, and each iteration drops the ~9 frames it pushes (3-6 at the next
call to `exp`, the rest when their result arrives). The time per iteration
is 0.30-0.38 ms, 2.5-3 times less than before, which is still some 35-45
judgements and 450 rule attempts an iteration at about 8 microseconds a
judgement: a million iterations is five to six minutes. All three print
the right answer.

## The Core harness, before and after

| | first pass | this pass |
|---|---|---|
| Core rows, 152 programs | 140 / 12 / 0 / 0 | **141 / 11 / 0 / 0** |
| errors, 67 | 50 / 13 / 4 / 0 | 50 / 13 / 4 / 0 (17.1 s with the mod row, max 0.25 s) |
| mod, 15 | 2 / 13 / 0 / 0 | 2 / 13 / 0 / 0 |
| total machine time, 152 | 248 s | 744 s with the three loops run to the end (31.3 + 35.2 + 308.7 + 368.8); the harness's own figure is 694 s, its wrapper cutting the two 10^6 loops at 300 s |
| median, maximum | 0.21 s, 76.5 s | 0.18 s, 368.8 s |
| the 149 without the three loops: total, median, maximum | 41.4 s, 0.21 s, 4.84 s | 31.3 s, 0.18 s, 3.48 s |
| maximum RSS | 3.0 GB (the limit) | 151 MB |

The pass count rose by one (`tail-tuple`); the other 140 pass as before,
with the same output, warnings and exit codes; the 11 failures are the
first pass's by cause less the tuple loop: the two 10^6 loops are the
oracle wrapper's 300 s timeout (`oracle failure`), and the rest are the
readings and the Basis gaps below. `dec.fun.clauses_multi` (`fib 20`) went
from 4.84 s to 3.5 s; the 149 together from 41.4 s to 31.3 s, the median
from 0.21 s to 0.18 s (the phrase-first unification and the allocation-free
checks reach every program).

## The feasibility condition at M3

The condition (`docs/plans/specification.md`, M3): H1 is infeasible if a
Core program of `tests/lang` needs more than a minute or more than two
gigabytes, or the Core programs together do not fit `make check`'s budget
of about three minutes.

**Memory: met.** No Core program needs more than 151 MB (the three loops 50 MB); the three loops
run in bounded space, and the mechanism D7 anticipated (the dynamic
derivation not kept, the engine in bounded space where the rules allow it)
is the declared tail-call schema above, 21 lines of `execution` and no
change to a rule.

**Time: not met by two programs.** `tail-tuple` (10^5 iterations) takes
37.9 s; `tail-loop` and `while_loop` (10^6 iterations) take
308.7 s and 368.8 s, over the minute, and they alone put the
152 programs' machine time at 744 s (12.4 minutes) against the three-minute budget;
the other 150 take 66.5 s together (31.3 s without the tuple loop), median
0.18 s, maximum 35.2 s (3.5 s without it), which is well inside it. So the verdict is: **feasible in space, and in
time for every Core program but the two million-iteration loops, which
are a factor of five to six off the minute.** The shape is no longer the
cause (an iteration keeps nothing); what remains is the constant: the
engine interprets each rule at each step by instantiating its patterns
and unifying, ~8 microseconds a judgement over a flat profile, and the two
loops run 35-45 million judgements. What would close the gap is not in
the rule text either: rules indexed by the phrase constructor of their
conclusion (the seven application rules and the six other `exp` rules are
all tried on every `exp`), metavariable slots resolved at load time
instead of named environments and sort strings at every binding, and the
environment as a balanced map (`E + VE` copies 100 cells of the prelude's
value environment at every rule 112). Those are engine work of the kind
M4 does when it writes the tool proper, and the gate's numbers should be
taken again there; until then, the owner's decision whether two loop
programs at a few minutes each are within "about three minutes for
everything" (they can be skipped in `make check`'s list as HaMLet's are)
is what the gate turns on.

## The readings written (the Rune layer carries Rune's)

`spec/sml97/core.rs`, section `reading`, four entries, each naming the
book's choice and Rune's and the program that shows it; the programs stay
failing with the reason "reading, Rune layer":

- `126.rebind` "a val rec whose pattern is a constructor does not rebind
  it" (rule 126 as written; `dec.fun.clauses_astra-function-clause-constructor-shadow`,
  `exp.fn_astra-constructor-scope`);
- `E.negation` "~ is overloaded on realint" (Figure 27;
  `ty.overload.default_wordneg`);
- `4.11.records` gained the other reading, Rune's resolution by later
  uses (`ty.record.flex_program`);
- `4.4.closed` "the type function of a typbind or datbind is closed" (the
  1990 sentence the 1997 revision deleted; Rune, HaMLet and this oracle
  keep it; `err.tyvar_unbound_type`).

The five Basis gaps (`lex.int64_literals`, `ty.overload.literal_real32`,
`ty.overload.literal_wide`, `ty.eqtype_basic`,
`ty.overload.literal_intinf`) stay for M7. Rules 187-189 are not run from
their text: the negated premise of 187, `plus` on `Basis (+) (B_STAT, B_DYN)`
and the `|-STAT`/`|-DYN` keys are a day's work, not two hours, and
reading 8.batch makes rules 187 and 188 the Rune layer's to replace
anyway; `main.sml`'s loop stays, listed.

## What is left for the Modules pass

In the order of the first pass's list: item 1 (Modules, M3-TODO 13-23,
which decides the 13 mod and 13 err failures), unchanged; the 12 Modules
dynamic rules of the tail shape to declare once they run from the text;
item 5 (the initial basis from the parsed `basis` section, reading E.scon,
the `where` interpreter or the honest count); item 6 (rules 187-189 and
the derivation export of M3's brief); item 7 (the equality attribute of a
datatype's fresh name); and, from this pass, the engine's constant if the
owner wants the two loops under the minute before M4: rule indexing by
phrase constructor, resolved metavariable slots, the environment as a
balanced map.

# The Modules pass (M3, third engine pass)

Date: 2026-10-08, worktree `runespec` at a23fc76e plus this pass
(uncommitted). The item: the static and dynamic semantics of Modules
(Chapters 5 and 7) run as the book writes them, so that the mod row and the
module error programs give the tests' verdicts, without a Core regression.
The commands are the second pass's with `--out tests/out/spec-proto/harness3`
and the logs `mod3.log`, `err3.log`, `core3.log`; the calibration is
`tools/spec-proto/run-all.sh modules`.

## The counts, before and after

| | second pass | this pass |
|---|---|---|
| mod, 15 programs | 2 / 13 / 0 / 0 | **15 / 0 / 0 / 0** |
| errors, 67 | 50 / 13 / 4 / 0 | **63 / 0 / 4 / 0** |
| Core rows, 152 | 141 / 11 / 0 / 0 | **142 / 10 / 0 / 0** |
| calibration, 24 | 20 | **23** |

The Core's ten failures are the second pass's by cause (the two readings
of the Rune layer, the five Basis gaps, `ty.record.flex_program`, the
`while_loop` timeout at 300 s); `dec.fun.clauses_astra-tail-loop` ran in
279.6 s this time, under the wrapper's limit, which is the run-to-run
variation the second pass measured (308.7 s standalone), not a change. The
149 programs without the two million-iteration loops take 62.3 s together
(30 s without the tuple loop, as before), median 0.18 s, maximum RSS 142 MB.
The mod row takes 2.6 s (maximum 0.21 s, `mod.spec_kinds`); the 63 error
programs 15.8 s (maximum 1.53 s, `err.literal_range`). Holes: 0 on every
row; `tests/spec/kinds.txt` is unchanged, since every wording this pass
added reuses Rune's words (the table in `README.md`). The calibration's one
failure is `ty.record.flex_program`, the Rune-layer reading, as before.

## What was done, in the order of the brief

1. **`fromast.sml`** (597 lines, from 475): every Modules form of Rune's
   AST is converted to the phrase terms of `modules.rs`: signature
   declarations and identifiers, `where type` with its `and type` chain
   (Figure 19: nested `where type`), the specifications `val`, `type`,
   `eqtype`, `datatype` with its descriptions, datatype replication,
   `exception`, `structure`, `include` (one and several identifiers),
   `sharing type` and `sharing` of structures (Figure 19's equations over
   every type constructor specified in both structures, the signature
   identifiers resolved through a table of the declarations converted so
   far), functor bindings with the `funid (spec)` form of Figure 18 (`let
   open strid in ... end` with a new `strid`), functor application with
   `funid (strdec)` and the result ascriptions (Rune's parser already
   folds them), `:` and `:>`, `let` structure expressions, `local` and
   `open` in strdec, top-level signature declarations. A sequence of
   specifications is left-nested so that a sharing specification applies
   to everything before it. The restrictions of 3.5 (bindings,
   descriptions, tyvarseq, tyvars, reserved) are checked here with Rune's
   wording. `reduce` gives the reduced syntax of 7.1 (`: ty` becomes the
   wildcard of rule 176, `of ty`, `where type` and `sharing` are dropped).
2. **The static semantics of Chapter 5** (`modules.sml` rewritten, 157
   lines from 85; `builtins.sml` 543 lines from 449; `engine.sml` 823 from
   691; `unify.sml` 266 from 251; `main.sml` 361 from 354):
   `phi(A)` is the builtin `realise` (a type name replaced by its type
   function, a type constructor application by the application of the
   function; the bound names of the prefixes inside are fresh by
   construction, so none needs changing); `Sigma >= E' < E` reads the
   realisation off E at the paths of the bound names of Sigma (reading
   5.6.match), checks it to be a realisation (arity, equality preserved,
   5.2), takes E' = phi(E0) and checks E > E' by the five clauses of 5.5
   (type functions equal up to the bound variables, with a type name as
   the function Lambda alpha^(k). alpha^(k) t; schemes by instantiation
   against the signature's variables made rigid; constructor environments
   equal or empty; statuses equal or v); rule 54 matches the parameter
   the same way and renames the result's bound names apart (reading
   54.names), after which its side condition holds; rule 63's lookup
   returns the signature with its bound names renamed apart, which is how
   `T inter (T of B) = {}` is met (the execution comment says so). Rule 64
   runs its six conditions: the lookup, `t notin T of B`, the realisation
   (checked to be one: the arity wording of `err.wheretype_arity`),
   equality (`X admits equality, if Y does`, the antecedent read without
   settling), `phi(E) well-formed` (the builtin `wellformed`, 4.9 over
   the environment, with Rune's "can only be identified with another type
   name"), and the conclusion `phi(E)`. Rule 78 runs its indexed lookup
   `E(longtyconi) = (ti, VEi), i = 1..n` once per element of the
   sequence (the vectors `t^(k)` and `VE^(k)` collect the results), the
   ellipses `{t1, ..., tn}` and `{t1 |-> t, ..., tn |-> t}` are expanded
   over the vector, the generator `t in {t1, ..., tn}` is reading
   78.choice (the first ti that admits equality, else t1; one step), and
   `{t1, ..., tn} inter T of B = {}` names the rigid one. Rule 77's
   `Dom(E1) inter Dom(E2) = {}` is over the tagged union of the three
   domains, with "duplicate specification of value 'x'". Rules 69 and 70:
   rule 80's fresh name has an undetermined equality attribute that the
   condition settles (reading 80.equality), so `eqtype` runs from the
   text and `err.eqtype_spec` is rejected by the realisation's equality
   check. Rule 71 runs with the datdesc skeleton (as rule 17), `TE
   maximises equality` after. Rules 87-89 stay main.sml's loop, which now
   has the signature case (`B (+) G`, `tyvars B'' = {}` as it is).
3. **The dynamic semantics of Chapter 7**: `Inter B`, `IB(sigid)`,
   `IB(longtycon)` through the structure interfaces, `IB + I`, `B + B'`
   (5.1, for the top-level `G in Basis`), the cut-down `E |> I` of 7.2
   proper (rules 152-154; a component the signature hides is gone after
   `open`, checked by hand), the functor closures of rule 182 with the
   argument cut down to the parameter interface in rule 154, every rule
   150-186 from its text; the 12 Modules tail rules (150, 154, 155, 156,
   158, 162, 164, 173, 183, 184, 185, 186) declared in the execution
   section of `modules.rs`, and `--check-spec` reports "33 rules declared,
   35 instances ... the shape fits 33 dynamic rules" with nothing declared
   but not of the shape and nothing of the shape undeclared.
4. **The error programs**: all 13 give their kinds (`err3.log`); the two
   accepted wrongly (`err.eqtype_spec`, `err.sig_val_general`) are
   rejected by the realisation's equality check and by enrichment's
   `sigma1 > sigma2` (instantiation against rigid variables).
5. The runs above.

## The builtins

`--check-spec` prints `engine: 34 builtins, 91 APPLY cases (78
primitives)`: the second pass's 32 plus `realise` (phi(A), the one the
spec marks) and `wellformed` (rule 64's condition over an environment).
The Modules operations in the table are six: `cutdown`, `Inter`,
`realise`, `wellformed`, `admits`, `not` (the last two from M2; `admits`
and `not` are now mostly condition forms of the engine), against the
budget of 10. Signature matching, functor instantiation, the generator of
rule 78 and the indexed lookup are engine condition forms over the rule
text (`@>=<`, `@funsiginst`, `@in`, the lookup with a vector key), not
table entries.

## One engine change beyond Modules

The unifier checks the equality obligations of one unification once its
structure has unified (`Unify.eqPending`, 17 lines): a variable that must
admit equality, bound to a term, obliges the term, and the obligations are
discharged at the end of the outermost `unify`. A unification fails under
this rule exactly when it failed before; what changes is which failure is
reported when both hold. `err.functor_generative_types` needed it: two
applications of `F (X : sig type t end) = struct datatype d = D of X.t end`
give distinct names `d`, and by the book neither admits equality (rule 17's
`maximises` over the parameter's abstract `t`, preserved through rule 54),
so `A.D 1 = B.D 1` fails both ways; the test expects the mismatch, as Rune
and HaMLet report it (HaMLet's wording does not distinguish the two).

## What changed in a rule's text

Nothing in any `rule`. `spec/sml97/modules.rs` gained, in `execution`, the
line `tail rule 150, 154, 155, 156, 158, 162, 164, 173, 183, 184, 185,
186` and comments on four premise entries (rule 80's attribute, rule 63's
renaming at the lookup, rule 78's generator and indexed lookup, the
matching premises).

## What is left

- Rules 87-89 and 184-189 stay main.sml's loop (M3-TODO 12, 20, 21): rule
  88's `B (+) G` and rule 185's `G in Basis` are what the loop does for a
  signature declaration.
- Signature instantiation is determined by the structure (reading
  5.6.match), not searched for; `Supp` and `Yield` are not objects of the
  engine. The derived form of `sharing` between structures is expanded
  syntactically with the converter's table of signature declarations
  (complete for Standard ML, where signature identifiers are bound only
  at top level).
- The generator of rule 78 yields one candidate (reading 78.choice); a
  generator with backtracking over its candidates is not an engine
  mechanism yet.
- Positions in a message name a type name as `t#NNN` when its stamp is
  above 100 (`Term.toStr`); the error programs do not compare them.
- The rest of the second pass's list: item 5 of the first pass (the
  initial basis from the parsed `basis` section, reading E.scon, the
  `where` interpreter or the honest count), item 7 (a datatype's fresh
  name starts at the maximal equality attribute), the engine's constant
  on the two loops, and the Rune layer's readings.
