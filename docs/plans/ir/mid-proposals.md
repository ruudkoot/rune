# Roadmap: Mid for four front ends

**Mid now serves four front ends, and three of them have asked it for things.**
- **rhc refuses two forms of rank-N types** that its type checker accepts: a lazy slot whose type holds a forall, and a
  function whose result is a polymorphic value that is not a function.
- **rscheme and rprolog each sent a list:** immediates and unboxing, recursive join points and contification,
  multi-value returns, effect annotations, cheaper closures, binary units.
- **A dependently typed front end** (Lean 4 or Rocq) comes next, and Rune's own SML may gain rank-N types, laziness
  annotations and perhaps dependent types (`docs/plans/performance/ir-and-optimization.md:31-33`).
- **SML '97 comes first:** a change is taken if it helps Rune's SML, or at least does not hinder it.

**What it plans** (the figures are the experiments', marked there):
- **rhc's two limits lifted** (M1; D1, D2): Mid becomes impredicative by losing one test of MidLint's, and the second
  limit needs an encoding in Core to Mid, not a new form. 23 of GHC's 28 rank-N tests then run as programs with every
  value lowered, against 16 at the pin.
- **An erased type, and the value restriction checked** (M2; D9, D12): `any` for the dependently typed front end and for
  SML's functor casts, never a wildcard; MidLint checks the value restriction where the front ends hand Mid over.
- **Join points' parameters with representations** (M3; D13): the cheapest gain found. MLton's benchmarks run 0.76%
  fewer instructions by geometric mean (0.22% of the summed count) and the compiler's own output is 1.17% smaller, for
  no compile time.
- **Recursive join points and loopification** (M4, M5; D3, D4): `JoinRec` in Mid and below, and Simplify putting a loop
  called once where it is called. Counts rise, but under the JIT `mandelbrot` ran a third faster; the milestone lands
  only if quiet-machine times confirm it.
- **Results-in-globals' values moved out of globals** (M6; D6): into the VM's return area, with no Mid form. That makes
  sound the one optimisation the concurrent-runtime roadmap found unsound with two workers.
- **rscheme and rprolog take what Mid gives** (M7, M8; D10): rscheme's own `Flo` fast path takes 90.58% off `sumfp`;
  known support calls; named `let`s and Prolog's predicate blocks as join points where they pay; rprolog compiling
  outside its tree's root.
- **The rest routed** (D7, D8, D11) to ir-and-optimization, with figures: immediates, effects and CSE, loop liveness.

**It objects to the brief in nine places** (*What the brief gets wrong*):
- most of the lists are not changes to Mid;
- multi-value returns were built, measured and declined a month ago;
- rscheme's E5 measures continuation-passing, not contification;
- Lower already turns self tail calls into loops;
- limit 2 needs no change to Mid, and limit 1 is wider than stated;
- Mid's predicativity guards nothing but itself;
- several figures are wrong or stale;
- the brief leaves open what Mid owes a dependently typed front end;
- carrying one front end's representation into Mid would bind every pass to it.

**Writing it found 14 defects** (*Appendix: defects*). Among them:
- Simplify drops a `Let`'s scheme when it places a call;
- rprolog compiles nothing outside its tree's root;
- the inlining of functions called once misses the 944 that specialisation leaves.

It was written on 2026-12-16 against `5029347373`, the tip of the haskell2010 branch on 2026-12-15, on branch
`mid-proposals`. The owner took every decision as recommended on 2026-12-16.

## Status

Written 2026-12-16 against `5029347373`, the tip of the haskell2010 branch on 2026-12-15, which merges into master
before any milestone starts. The branch has since gained two commits (`236b3d5f5b`) that touch only its docs, tests and
rhc's `share/`; they move `docs/plans/language/haskell2010.md`'s lines past `:12304` down by one. Decided 2026-12-16:
the owner took every decision as recommended (*Decisions*). haskell2010 merged into master the same day (PR #104,
`e4fef62fcb`), and this branch was rebased on it; the citations hold there but for that shift in `haskell2010.md`.

| Milestone | Decision | State |
|---|---|---|
| M1. rhc's two rank-N limits | D1, D2, D10 | done: merged `7aee4b18ed`, 2026-12-16 |
| M2. `any`, and the value restriction checked | D9, D12 | done: merged `2937942960`, 2026-12-16 |
| M3. Representations for join points' parameters | D13 | done: merged `d79631e450`, 2026-12-16 |
| M4. `JoinRec` in Mid and below | D3 | done: merged with M5 as `060077813f`, 2026-12-16 |
| M5. Loopification | D4 | done: merged `060077813f`, 2026-12-16; rule A narrowed by D4's round of guards |
| M6. Results-in-globals' values in the return area | D6 | done: merged `1748711932`, 2026-12-16 |
| M7. rscheme takes what Mid gives | D10, D7, D6 | done: merged `35492c7c42`, 2026-12-16; the named `let` as a `JoinRec` not kept: no kernel gains |
| M8. rprolog takes what Mid gives | D10 | done: merged `961120b3b9`, 2026-12-16; the runtime's loops as `JoinRec`s not kept: no program gains |
| M9. The close | D11, D8 | done, 2026-12-16 (*At the close*) |

After the close, 2026-12-17: `scm/unit/eval_layer` fixed, and the settings of the optional optimisations with
`--loopify=off|auto|on` added (*After the close*).

**Conditions.** Two decisions hold on conditions that their milestones test. D4 lands if rule A alone keeps its tier-2
times on a quiet machine. D6 lands if the transport costs the bootstrap nothing at tier 2; concurrent-runtime's D42,
which shares its question, is not decided.

## Found while writing this roadmap

Each item's figures are its experiment's, marked there.

- **The cheapest gain was not in the brief** (E3). Lower gives a join point's parameters a type but no representation,
  so every jump moves its arguments. Giving them one takes 0.76% off MLton's benchmarks by geometric mean and 1.17% off
  the compiler's own output, for no compile time (D13).
- **Loopification wins by time, not by count** (E3). With rules A and B (*loop*), MLton's benchmarks run 1.17% more
  instructions by geometric mean, yet `mandelbrot` ran a third faster under tier 2. A gate of counts that only fall
  would have refused it (D5). The gain is probably the price of the JIT's known call [inferred].
- **Results-in-globals is unsound with workers, and a transport fixes it** (E4, with concurrent-runtime's W11 and D42).
  E4's prototype moves the values through the VM's return area with no Mid form (D6).
- **Mid's predicativity guards nothing** (E1). The impredicative change is 2 lines of code added and 9 removed; limit 2
  is a gap in Core to Mid, not in Mid.
- **rscheme's numeric costs are its own slow path** (E5): a `Flo` fast path in rscheme alone takes 90.58% off `sumfp`'s
  instructions.
- **Neither rscheme nor rprolog compiles a whole program** (E2, E3), so no pass over whole programs reaches them; what
  reaches them must come from their front ends (D10).
- **M10's 12 candidates for contification are now 95** (E2), 67 of them not loops; beyond loops called once, Fluet and
  Weeks's functions are 0.93% of the bootstrap's function entries.
- **CSE of pure steps costs more compile than it saves on the compiler** (E6): +2.6% to +4.0% of compile against -0.48%
  to -0.54% on the compiler's own run (masks 1 and 7; D8).
- **MidLint after the optional passes costs 46.1% of a compile at lint off** (E7): at lint level 2 it adds that much to
  the compile. `docs/plans/correctness/linting.md` records 39.3%, measured at an older commit.
- **Corrections to what was expected:**
  - LowShapes rejects a loop head in the middle of a function, which no pass made before (E3);
  - `peek` already allocates 1,128 bytes since performance.md's M8 (`docs/plans/performance.md:2311`, `:2381`), so it is
    no example of what loopification saves (E3);
  - the bootstrap's fixpoint is stage 3 = stage 4 of `@boot`, not stage 2 = stage 3, since `make` builds `bin/rune.rbc`
    with other options (E3);
  - the two places SML could use a forall in Mid, a functor's polymorphic slots and Lift's captured schemes, need only
    rank-N types, which Mid has (E1);
  - Simplify already knows a variable's tag after a test of it, so much of the brief's "CSE of tag tests" is built (E6).

## The request

The owner's brief, as written. It is `docs/plans/ir/mid-proposals.md` in the owner's working tree, not yet committed
(md5 `9050a1d28f3adfbd78af906fa028c677`, 2026-12-15), which this roadmap replaces on its branch. Its three wishlists
were gathered from the front ends' own roadmaps: rhc's from the M26 notes of `docs/plans/language/haskell2010.md`,
rscheme's from `docs/plans/performance/ir-and-optimization.md` (the owner moved it here), rprolog's from
`docs/plans/language/prolog.md`.

> - this is a draft roadmap to make some changes to Mid and associated optimizations ahead of the larger ir-and-optimization.md roadmap
>   - read critically and object where you disagree
> - below are are several suggestions to Mid that are suggested based on the implementation of the Haskell 2010, Prolog and Scheme front-end that compile to Mid. the implemention agents suggested these as being beneficial to each of the front-end
>   - Haskell 2010 wants more expressive Rank-N types in Mid
>   - Scheme and Prolog want contification (as they go via CPS) and unboxing of values
> - you should carefully evaluate if we should make these changes to Mid under the following context
>   - Rune is primarily an SML '97 compiler and the other front-ends are second class. we want to accept these Mid changes if they are beneficial to Rune SML '97 or at least do not hinder it
>   - consider if they make future compiler optimization easier/harder to implement
>   - consider if they have a beneficial/detrimental effect on Rune compile times
>   - consider if they are beneficial/detrimental to Rune's correctness (e.g. if they act as addication checks/lints during compilator or are likely to introduce bugs)
> - we also want to add a dependently types front-end (Lean 4/Rocq) next and may want to extend Rune SML '97 with some higher-ranked types and dependent types in the future
> - also consider what the IRs of other functional compilers (GHC, OCaml, MLTon, ..) do in their respective languages
> - then recommend which changes we should make and write an implementation roadmap based on my decisions. we should update both Rune SML '97, rhc, rprolog and rscheme to make use of the Mid changes
>
> ## Haskell RankNTypes (haskell2010.md)
> Each limit leaves a valid rank-N program that rhc type-checks and runs on Core's interpreter, but refuses to compile to bytecode at `-O0` and `-O1`. I re-ran both just now on the current tip. Both are caused by how Mid, Rune's typed intermediate language, handles polymorphism, which is why lifting either one means changing Mid.
>
> ### Background
> M26a taught Mid rank-N types in a restricted form called predicative. A `forall` may appear on either side of a function arrow and in a tuple component. It may never appear inside an argument of a type name such as `list`, `maybe` or `susp`. `susp` is the type of a lazy value, a suspension, and in Mid it is an ordinary type name.
>
> ### Limit 1: a lazy argument of rank 3
> ```haskell
> rank3 :: ((forall a. a -> a) -> Int) -> Int
> rank3 k = k id
>
> main = print (rank3 (\f -> f 4 + length (f "ab")))
> ```
> - **Why it fails:** Haskell arguments are lazy, so `k` reaches `rank3` as a suspension. Its Mid type would be `(((forall a. a -> a) -> int) susp)`: a `forall` inside `susp`, which predicative Mid forbids. Rank 2 is fine, because there the `forall` is the argument's own type rather than something inside a suspension. The problem starts at rank 3.
> - **What happens:**
>   - Core's interpreter prints `6`, `6`.
>   - At `-O0` and `-O1`, rhc stops with "rhc cannot compile this yet: a suspension of ((forall …) -> int), a function of a polymorphic argument (rank 3 or more), where Mid, predicative, suspends no type with a forall in it".
>   - At `-O2` it compiles and prints `6`, `6`, because the simplifier removes the suspension.
> - **The `-O2` caveat:** that holds for this program, not in general. A suspension the simplifier can't remove would still be refused.
>
> ### Limit 2: a function whose result is a polymorphic non-function value
> ```haskell
> nothing :: Int -> forall a. Maybe a
> nothing _ = Nothing
> ```
> - **Why it fails:** Mid binds type variables in only two places: at the head of a function, and in a `let`'s scheme. When a function's result is a polymorphic function, such as `Int -> forall b. b -> (Int, b)`, Core to Mid moves the type parameters onto the inner function, and that compiles. When the result is a polymorphic value that is not a function, such as `forall a. Maybe a`, there is no inner function to carry them, and Mid has nothing that expresses "after the argument, a value abstracted over a type".
> - **What happens:**
>   - The interpreter prints `Nothing`, `Nothing`.
>   - At `-O0` and `-O1`, rhc stops with "rhc cannot compile this yet: a function whose result is a polymorphic value that is no function".
>   - At `-O2` it compiles and runs, again only because the simplifier happens to inline it away.
>
> ### How much it matters
> - **GHC's tests:** none of the 28 rank-N tests we vendored from GHC hits either limit; all 28 compile at `-O0`.
> - **Real code:** both forms are rare. Rank 3 is uncommon in practice. Since GHC 9.0, a `forall` in a result position is also less common in real code.
> - **Clean refusals:** both are refused with a message, not a crash. Each is documented in `docs/rhc.md` and pinned by a test (`tests/hs/ext/errors/rankntypes.rank3.hs` for the first).
> - **Neither error names the file and line:** the message starts with ": error:". That is a small defect worth fixing either way.
>
> ### What lifting them would take
> The roadmap ruled out further Mid changes, so I recorded these as limits instead of fixing them. Mid is shared with the SML compiler, so any change to it falls under the standing gate: the bootstrap's two stages must give the same bytes.
> - **Limit 1, option (a):** exempt `susp` from the predicativity rule. A suspension only wraps a value and its types are erased at run time, so the rule is probably harmless there. But every Mid pass that inspects types (Workers, flattenJoin, lifting, Lower) would need checking. This keeps sharing intact.
> - **Limit 1, option (b):** give such an argument a different slot, for example a box type, so Mid never sees a `forall` inside `susp`. This would change only rhc's Core to Mid, not Rune's IR. Whether Mid accepts a box with a polymorphic field is untested.
> - **Limit 2:** needs Mid to gain a type abstraction over a non-function value, or a lowering trick such as instantiating the type variable at an arbitrary type and casting at each use. The first is a real change to Mid; the second is a hack.
>
> Neither has been sized. If you want them lifted, I'd have an agent spend an hour or two sizing (a) and (b) for limit 1 without landing any code. I lean towards (a) because it is uniform and keeps sharing, but I wouldn't choose until it's sized. Limit 2 I'd leave unless a real program needs it.
>
> ## Scheme (`rscheme`) Optimization Wishlist (from `E5`–`E7` & Clinger `r7rs-benchmarks`)
>
> Empirical measurements across `rscheme` experiments `E1`–`E7` and the 20-kernel Clinger `r7rs-benchmarks` suite (see [scheme.md](../language/scheme.md) and [`tests/scm/experiments/results_e5_e7.txt`](../../../tests/scm/experiments/results_e5_e7.txt); zero changes made to `Mid`, `Low`, `src/isa/`, or `runtime/` in the `rscheme` roadmap) isolate six high-leverage `Mid` / `Lower` / `Regs` / runtime upgrades that directly close the remaining gap to native Chez Scheme while benefiting SML97, `rhc`, and `rprolog`:
>
> 1. **Immediate sub-tagging and `Fix`/`Flo`/`Char` unboxing across `ScmVal` (`Rep`, `Lower`, `LowShapes`, `masm.c`):**
>    - *Observed bottleneck:* Every arithmetic and character step currently allocates heap-boxed `ScmVal` constructors (`Fix of int`, `Flo of real`, `Char of int`), and `ScmToMid` falls back to `ScmNum` support calls for flonum ops. In `r7rs-benchmarks`, integer `sum` allocates **14.15 MB** (`852k` objects, `163.01 ms`), whereas identical `sumfp` allocates **203.07 MB** (`10.26M` objects, `525.69 ms` — **14.4x** more bytes); `mbrot` allocates **432.25 MB** (`21.44M` objects, `541.10 ms`) and `wc` allocates **99.01 MB** (`4.16M` objects, `495.43 ms`) mostly on `Char`/`Fix`/`Flo` wrappers.
>    - *Target upgrade:* 63-bit tagged immediate representations (`Fix`, `Char`, `Bool`, `Nil`, `Void`, `Eof`) invisible to GC plus scalar-unboxed `real` (`Flo`) in loops and specialized inline flonum fast paths.
> 2. **Contification (`Fluet & Weeks 2001`) and recursive join points (`JoinRec`) in `Mid` + loop back-edge live ranges (`Regs`, `Stack`):**
>    - *Observed bottleneck:* In `E5`, forcing full CPS (`e5_numeric_cps`) vs. selective direct-style (`e5_numeric`) increases Tier-2 wall time **4.53x** (`134.32 ms → 608.58 ms`), instructions **5.31x** (`145.8M → 773.9M`), and heap bytes **6.48x** (`167.4 MB → 1,085.5 MB`). Moreover, forward-only `Mid.Join` forces named-`let` loops (`sum`, `mbrot`, `fft`, `earley`) into tail `App` function calls rather than tight register loops.
>    - *Target upgrade:* Contification of non-escaping CPS continuations into `Mid.Join` plus backward-edge `JoinRec` with loop-aware register allocation in `Regs`/`Stack`.
> 3. **Multi-value unboxed register returns, `MultiVal` elimination, and checked direct-style returns (`Mid`, `Lower`, `Link`):**
>    - *Observed bottleneck:* Unfused `values`/`call-with-values` allocates `MultiVal` vectors (`E3` showed **3.49x** wall and **-62.3%** byte savings when `ScmOpt` fuses them), and fallible direct-style `cont_free` procedures (`D19`) poll global `errFlag : bool ref` on every return to preserve `with-exception-handler` dynamic extent.
>    - *Target upgrade:* Unboxed multi-register returns `(v0, v1, ...)` and `(ok_tag, val)` across `Mid` and `Link` unit boundaries, eliminating `MultiVal` heap vectors and `errFlag` ref traffic.
> 4. **Scheme closure environment flattening and known-call `Proc0..4` unwrapping in `Mid` (`Simplify`, `Uncurry`, `Lower`):**
>    - *Observed bottleneck:* Closure-heavy higher-order kernels (`e5_hof`: `58.2M` ins / `90.7 MB`, `peval`: `47.0 MB`, `nboyer`: `3.62B` ins / `1.63 GB`) pass values through `Proc0..Proc4`/`ProcN`/`CaseLam` wrappers with repeated tag checks even when call targets or environment shapes are statically known across `map`/`fold`/CPS-continuation helpers.
>    - *Target upgrade:* Closure-environment flattening, known-call `Proc0..4` unwrapping, and worker/wrapper splitting across `Mid` (`Workers`/`Simplify`).
> 5. **Escape-analyzed scalar replacement, effect/alias annotations, and tail-position primitive fusion (`Mid`, `Lower`):**
>    - *Observed bottleneck:* `Pair` uses two mutable `ref` cells (`ref_new` x 2 per `cons`), and `ScmToMid` re-checks `tagPair`/`tagFix`/`tagVec` on every `car`/`cdr`/`+`/`vector-ref` (`nboyer` **1.63 GB / 59.8M objs**, `gcbench` **533.8 MB / 21.5M objs**, `puzzle` **315.0 MB**), while `if (< y x)` materializes `Bool` globals before branching.
>    - *Target upgrade:* Effect/alias tracking in `Mid` to hoist/CSE redundant tag & bounds checks, scalar-replace non-escaping pairs/boxes, and fuse tail-position predicate comparisons directly into conditional branches.
> 6. **Binary `Pickle` unit IR codecs and per-unit `.rbu` lowering (`UnitStore`, `MidCodec`):**
>    - *Observed bottleneck:* In `E7`, warm link-memo builds cut compile wall time **5.83x–10.09x** (`E7A-R7RS` `14.71 s → 2.52 s`, `E7B-R6RS` `40.41 s → 4.00 s`) and peak RSS **3.67x–4.36x**, but on any link miss (`snapshot+cold` or single-file `incr` edit), monolithic `ScmToMid` + `Regs.alloc` over the full transitive `(rnrs ...)` unit graph still consumes **16.01–31.31 s**, **10.0B+ instructions**, and **858.7–957.4 MiB RSS**.
>    - *Target upgrade:* Binary `Pickle` serialization for cached unit IRs plus per-unit `.rbu` lowering via `Link.unitCode` so incremental builds only re-lower the modified Scheme library unit.
>
> ## Prolog
> - Mid / IR / VM upgrades for docs/plans/performance/ir-and-optimization.md: Confirmed by E6 in priority order: (1) unboxed immediate constructors & direct K_REF variables with 16-bit contag stamp, (2) JoinRec recursive join points, (3) contification in Mid, (4) cross-unit multi-value returns, and (5) effect/aliasing annotations + CPS inliner tuning.

Read as requests, it asks for five things:

1. **A critical reading** of every proposed change, with objections where the evidence disagrees.
2. **A judgement of each change** on four tests: it helps Rune SML '97 or at least does not hinder it; it makes later
   optimisation easier or harder; its effect on compile time; its effect on correctness (a check gained during
   compilation, or a likely source of bugs). The changes are rhc's two rank-N limits, rscheme's six wishlist items and
   rprolog's five.
3. **The future in view:** a dependently typed front end (Lean 4 or Rocq) next, and perhaps higher-ranked and dependent
   types in Rune's SML later.
4. **What the others do:** the intermediate representations of GHC, OCaml, MLton and other functional compilers.
5. **A recommendation and a roadmap** built on the owner's decisions, in which Rune SML '97, rhc, rscheme and rprolog
   are all brought to use what Mid gains.

## What the brief gets wrong, leaves open, or makes dangerous

1. **Most of the wishlists are not changes to Mid.** Of rscheme's six items and rprolog's five, only recursive join
   points with contification, multi-value returns (objection 2) and the effect annotations would change Mid's form. The
   rest belong elsewhere:
   - immediates and unboxing (rscheme 1, rprolog 1) are Rep, Lower and the runtime, and the cost the brief measures is
     mostly rscheme's own: its `Flo` arithmetic always takes a slow path through the support library, and a fast path in
     rscheme alone removes 90.58% of `sumfp`'s instructions and 95.14% of its bytes (E5) [counted];
   - `MultiVal` and `errFlag` (rscheme 3) are rscheme's front end: `values` fusion takes only a literal zero-argument
     producer (`lib/language/scheme/lower/scm_opt.sml:500-532`, `:550-576`; E4) [read], and the poll after a call is an
     unknown call because the support library is imported as closures (`isFun = false`,
     `lib/language/scheme/lower/scm_to_mid.sml:458`); importing it as known functions takes 1.4-5.4% off six of the
     seven kernels and 0.01% off `sum` (E5) [counted];
   - closure flattening and `Proc0..4` (rscheme 4) are rscheme's own representation of procedures; Uncurry already
     flattens what Mid can see (`lib/compiler/core/workers.sml:471`) [read];
   - a binary unit IR and per-unit lowering (rscheme 6) are the drivers' work: rscheme and rprolog keep their units as
     text and do not use the machinery SML's units use (*Where we are*) [read].
2. **Multi-value returns were built, measured and declined a month ago.** haskell98's D9 built them as M30 (Mid's
   `Values` and `Lets`, Low's `ReturnN`, `RETN` and `RETV`, the JIT) and the owner chose "today's attacks on tuples" on
   2026-11-10 (`docs/plans/language/haskell98.md:5728-5734`). The decline was of whole programs: M30's own note puts the
   rest of its gain in units, where `results` does not run (`:5734`), and rscheme and rprolog compile only units, so for
   them it is unmeasured. rscheme's item 3 and rprolog's item 4 (`docs/plans/language/prolog.md:621`) ask again with no
   measurement of their own. E4 measured again what M30 did not: the register transport alone wins 0.6-1.7% on six of
   the eight MLton benchmarks where results-in-globals acts, is level on `simple` and `tsp`, and loses 0.34% on the
   compiler at tier 2 [counted].
3. **rscheme's E5 measures continuation-passing against direct style, not contification.** Its 4.53x, 5.31x and 6.48x
   (`tests/scm/experiments/results_e5_e7.txt:12,20`) compare a program forced into CPS with the direct-style twins
   rscheme already ships (its D19). Those continuations reach functions called from many sites; Fluet and Weeks's
   analysis would not recover them [inferred].
4. **"Forward-only `Mid.Join` forces named-`let` loops into tail `App` calls" is true of Mid, not of the code.** Lower
   already makes every self tail call a jump back to the function's head, at every level (*Where we are*). What a
   recursive join adds is narrower: a loop called once, inlined into its caller with no frame, and mutual recursion.
   Loops called once are 3.8% of the bootstrap's function entries and 5.9% of 20 MLton benchmarks' (all of `imp-for`'s
   and `fft`'s inner loops); of the bootstrap's 461, counted statically, half are not tail-called (E2) [counted]. Built
   (E3), it leaves the interpreter's counts no lower (MLton's set +1.17% by geometric mean with rules A and B, the
   compiler no faster) and makes `mandelbrot` a third faster under the JIT [counted; timed, load 12-17]: what it saves
   is the JIT's known call, not a loop [inferred]. It does nothing for rscheme's named `let` or rprolog's loops as
   Simplify would make it, since neither front end compiles a whole program (E3).
5. **Limit 2 needs no change to Mid, and limit 1 is wider than the brief says.** Mid already accepts a function whose
   result is a polymorphic value; what is missing is an encoding in rhc's Core to Mid (E1). Limit 1 is refused by rhc
   itself before MidLint sees anything (`lib/language/haskell/coretomid.sml:580-594`), and it is met by a rank-2 class
   method too, whose dictionary holds the method lazily, not only by rank 3. "At `-O2` it compiles" holds for the
   brief's two programs and some others, but not for `rank3b`, `rank3c`, `method2`, `nothing2` or `nothing3` (E1)
   [counted].
6. **Mid's predicativity guards nothing but itself.** The reason D37 recorded is the decidability of type inference
   (`docs/plans/language/haskell2010.md:9663-9672`, after Odersky and Läufer); Mid's types are given, not inferred, and
   checking System F is decidable with or without impredicativity [inferred]. No pass read for it relies on it, and an
   impredicative program passes them all (E1, *What the others do*) [read; counted].
7. **Some figures are wrong or stale:**
   - rscheme's E7 peak memory is 838.6-934.9 MiB, not 858.7-957.4 (`tests/scm/experiments/results_e5_e7.txt:116,119`
     give KiB, read as thousands) [counted];
   - `sumfp` and `mbrot` have moved since the brief's figures were taken: 161,471,768 and 207,823,424 bytes at the pin,
     not 203.07 and 432.25 MB, and 85,238,888 and 106,438,813 instructions, not the 100,840,037 and 267,223,884 of the
     file the brief cites (`tests/scm/experiments/results_e5_e7.txt:157,164`; E5) [counted];
   - rprolog's "pure-CPU gap" of about 10x, 15x and 45x (`docs/plans/language/prolog.md:754`) divides Rune's tier-2 wall
     time, which includes 389 ms of startup, by SWI-Prolog's CPU time: 924 ms against 92.79 ms, 611 against 40.45, 1,696
     against 37.45 (`tests/pl/experiments/results_e5_e7.txt:64,70-71,79`); no profile attributes the gap to anything in
     the list [read];
   - a Prolog variable is 64 bytes, not 32, so a direct `K_REF` variable saves 16 of 64 (E5), and a 16-bit stamp cannot
     hold `cp_gen`, which only grows (`lib/language/prolog/lower/wam_to_mid.sml:975-982`) [read];
   - rhc's rank-N status counts 28 of 31 of GHC's tests as compiling (`docs/plans/language/haskell2010.md:240`); that is
     the typecheck-only suite, and as programs, with every value lowered, 16 of the 28 compile and run (E1) [counted];
   - hoisting repeated tag checks (rscheme 5) is largely built: Simplify decides a second test of a variable inside a
     `Case` arm (`lib/compiler/core/simplify.sml:229-237,1460-1477`; E6) [read].
8. **It leaves open what Mid owes a dependently typed front end.** Every compiler of Lean, Rocq, Idris or Agda erases,
   to an `any` type with unchecked casts or to an untyped IR, and Lean found that treating its erased type as a wildcard
   of type compatibility broke checking (*What the others do*). D12 asks whether Mid should name that type now.
9. **It makes one thing dangerous:** carrying a front end's representation into Mid. A 16-bit stamp in a constructor's
   header, a fixnum range only Scheme has, a support ABI only rscheme uses: each would be a rule every pass must keep
   for one front end, and ir-and-optimization, which will reconsider Mid's representation as a whole, would inherit it
   [inferred].

## Where we are

Everything here is the haskell2010 branch at `5029347373`, which contains master's merge `240b581dd3` and is what master
will be when this roadmap's work begins; it was read in `.worktrees/mp-base`. Every statement is [read] unless it
carries another marker. *The experiments* measure what this section only reads.

### Mid's form and its types

Mid is A-normal form with join points (`lib/compiler/core/mid.sml:1-12`). An expression is a `Let` of one step, a group
of functions (`Fun`), a join point (`Join`) or a jump to one, a test (`If`, `Case`), a handler, a raise, or a `Return`
of one step (`mid.sml:66-80`). Every operand is an atom. Types are `Ty.ty`, whose forms are `Gen`, `Var`, `Con`,
`Tuple`, `Arrow`, `ExnCon`, `App` and `Forall of int list * ty` (`lib/compiler/core/ty.sml:57-65`), hash-consed with a
bit that says whether a forall occurs (`ty.sml:98,115`). `Ty.equal` is alpha-equivalence where both sides have foralls,
and only when the binder counts agree (`ty.sml:692-703`); `subst` renames on capture (`ty.sml:801-840`); `match` binds a
`Gen` to any type, a forall included (`ty.sml:732-771`).

**Rank-N, predicatively.** Since haskell2010's M26a (D37 (b) of `docs/plans/language/haskell2010.md:9663-9672`) a forall
may be the type of a binder, of a function's result, of either side of an arrow and of a tuple's component
(`lib/compiler/core/midlint.sml:19-25`). It may not be the type that a use, a type name or a type variable is given:
"Mid is predicative" (`midlint.sml:256-271`). That rule lives in one place, MidLint's `argTy`, and is pinned by two
tests, `tests/ir/mid-lint-predicative.mid` and `tests/ir/mid-lint-predicative-name.mid`, and by
`tests/compiler/lint-rules.sml:702-706`. MidText parses a forall anywhere (`lib/compiler/core/midtext.sml:549-561`);
Lower gives a forall the representation of its body (`lib/compiler/backend/lower.sml:264-265`); IrRules and LowShapes
check nothing about foralls. Exploration found no pass that relies on predicativity: the only alpha-sensitive keys are
Simplify's specialisation key, `Ty.id` (`lib/compiler/core/simplify.sml:314,1323-1328`), and Expand's copy key
(`lib/compiler/core/expand.sml:436-445`), and an alpha-variant there costs a duplicate copy, not a wrong program
[inferred]. E1 tests this.

**Where type variables are bound.** At the head of a function, and in a `Let`'s scheme (`mid.sml:67`; a function's
`tyvars`, `:83`). MidLint lets a scheme bind any step (`midlint.sml:558`): nothing in Mid checks the value restriction;
SML relies on its elaborator for it (`lib/compiler/core/tomid.sml:133-134`). There is no type abstraction over an
expression that is not a function.

**SML makes no forall.** ToMid, Translate, the match compiler and Lambda never build a `Forall`
(`ty.sml:18-27,493-510`). Two places where SML could use one are written around it: a functor compiled once casts the
slots of its argument to `unit` and back (`functor_cast`, `dynamic_cast`:
`lib/compiler/core/translate.sml:151-159,646-737,782-783`), the alternative "rank-2 fields in Mid" having been rejected
for now as functors-units D3 option C (`docs/plans/functors-units.md:2842-2866`); and Lift could pass a captured
variable that has a scheme as a parameter of forall type, but does not (`lib/compiler/core/lift.sml:16-18,226`). Both
need only what M26a already allows: a forall as a tuple's component, which a record's field is (`midlint.sml:225-229`),
and as a parameter's type (`midlint.sml:662-666`); neither needs a forall inside a type name's argument (E1).

### Joins and loops, end to end

**A join point is jumped to forward only.** `Join (j, params, body, scope)` binds `j` in `scope` alone; MidLint checks
`body` with the labels outside it (`midlint.sml:573-588`), and a function's body starts with none (`midlint.sml:669`).
Lower lowers the scope first and the join's body after it, so every jump to a join goes forward (`lower.sml:958-976`).

**A self tail call is already a loop.** Lower's `loops` finds a function that calls itself in tail position outside a
handler (`lower.sml:399-419`) and makes each such call `Goto head`, "the only edge of Low that goes backward"
(`lower.sml:20-26`). Regs and Stack assume that only the head's parameters live across that edge
(`lib/compiler/backend/regs.sml:4-17`, `lib/compiler/backend/stack.sml:11-13`). The checkers below them already accept
any back edge: LowLint (`lib/compiler/backend/lowlint.sml:159-179`), RegVerify
(`lib/compiler/backend/regverify.sml:332-347`), Regs' loop marking (`regs.sml:406-416`) and the JIT's loop weights
(`runtime/register/jit/compile.c:590-653`). Lift makes a local loop that does not escape a top-level function, so it
loops too (`lift.sml:1-24`), and the JIT turns a self `TAILCALLK` that remains into a jump
(`runtime/register/jit/emit.c:1500-1534`). 21.3% of the calls a run makes are self tail calls
(`docs/plans/middle-end.md:182-184`) [counted there].

**Contification today** is Simplify's inlining of a function called once, with a join for the rest of the caller
(`simplify.sml:1660-1665,1694-1776`). It has no dominator analysis and cannot share one continuation among several call
sites; it does not inline a function that calls itself. middle-end D1 planned contification by dominators as a pass of
its own (`docs/plans/middle-end.md:652-685`); its M10 counted the candidates and did not build it: after Lift, inlining
of functions called once and Lower's loops, 12 functions of the compiler are left (50 calls, all tail calls from one
function), and none in `tests/perf` (`docs/plans/middle-end.md:1249-1250,1283-1286`) [counted there]. The compiler has
grown since: by M10's own rule, on the bootstrap's bytecode at the pin, 95 functions and 303 calls are left, 67 and 225
of them not recursive; Simplify's inlining of functions called once also misses 944 functions that its own
specialisation leaves called once (E2) [counted]. `docs/plans/performance.md:2355-2363` adds that MLton's contification
"needs join points that jump to themselves".

**What a recursive join would touch** [read]: Mid's datatype; MidLint (`midlint.sml:573-588,669,694`); Lower's `joinOf`
and `jumpOf`; the liveness Regs and Stack assume, since a join's free variables would live across its back edge;
Simplify's census (`simplify.sml:50-101`), `simpJoin`, which places a join jumped to once at its jump and would be wrong
for a jump from inside it (`simplify.sml:1588-1593`), `knownBool`, `knownCon`, the return-join rewrite, `flattenJoin`
(`simplify.sml:1849-1942`) and `placeJump` (`simplify.sml:2031-2061`); and Results' path counts
(`lib/compiler/backend/results.sml:187-209`).

### What a call returns

A function returns one value: Mid's `Return of rhs` (`mid.sml:74`), Low's `Return of var` with one `result` rep
(`lib/compiler/backend/low.sml:81-110`); the calling convention passes arguments in registers 0 to n-1 and RET writes
RESULT (`docs/bytecode.md:565-584`); the JIT returns in `rax`. A function that returns a tuple may instead return it "in
globals": Results, an analysis run only on whole programs (`lib/compiler/driver/midpipeline.sml:77`), marks such
functions, and Lower stores fields 1 to n-1 in globals and returns field 0 (`lower.sml:998-1010`). On the compiler it
saves 4.4% of the bytes allocated and costs 0.76% more instructions (`docs/plans/language/haskell98.md:3948`) [counted
there]. Workers flattens parameters, never results. `docs/plans/performance.md:1951` lists "multi-value returns in Mid
and Low" as the complexity its item 10 would leave behind (the column is defined at `:1923-1924`), and its D8 A chose
the middle end's attacks on tuples instead (`performance.md:1813-1841`).

### How values are represented

A value is one 64-bit word whose low bit is 1 for an immediate: a 63-bit int or word, a char, a constructor's tag, unit,
or a real in a rotated encoding that covers 2^-511 to 2^513; a real outside it is a `K_REAL` box
(`runtime/value.h:34-49,158-178`). Low's representations are `RAny`, `RInt`, `RWord`, `RReal`, `RChar`, `RCon0`, `RPtr`,
`RCon`, `RUnit`, `RInt64` and `RWord64` (`low.sml:29`), chosen from Mid's types by `repOfTy` (`lower.sml:254-290`). A
constructor of one argument that is not a tuple is a box (CON, DECON); one of a tuple of two or more fields is one
object (`lib/compiler/backend/rep.sml:1-43`, `ty.sml:555-625`). There is no unboxed datatype of one constructor and no
constructor whose small argument sits in the tag word. The JIT's tier 2 keeps a function's reals in xmm registers
(`runtime/register/jit/compile.c:680-714`); unboxed arguments across known calls are "not built"
(`docs/plans/jit.md:2347-2357`).

### Effects

Primitives carry effects from a fixed set: `Raises`, `ReadsHeap`, `WritesHeap`, `Allocates`, `RoundingMode`, `System`,
`SavesImage`, `NewWorld` (`src/isa/isa.sml:92-108`); `Prims.removable` reads them
(`lib/compiler/backend/prims.sml:529,689`). Simplify drops an unused step only if it is removable, and a call (`App`)
never is (`simplify.sml:105-121`). There is no common-subexpression elimination, no loop-invariant code motion and no
alias analysis anywhere in the compiler; Simplify's `known` remembers what a variable was made of
(`simplify.sml:520-555`), and its tag facts remember, inside each arm of a `Case`, which tag a variable has or has not
(`simplify.sml:229-237`), so that a second test of the same variable there is decided (`simplify.sml:1460-1477`). A
repeated tag test, which the brief's wishlists would hoist, is therefore mostly gone already (E6).
`docs/plans/jit.md:2283-2284` defers global value numbering and code motion until "a count says they would pay".

### What the passes cost

In instructions at the pin, with lint off, the bootstrap compile is 2,739.9M: the front end 32.5%, Mid's passes 34.4%,
the back end 31.5%; register allocation 17.8%, Simplify 17.0% and Lower 10.9%, and every other pass on Mid under 3% (E7)
[counted]. In time, as shipped, the order differs: Simplify 16.9%, Lower 14.8%, register allocation 12.4% of 8.66 s
(`docs/performance.md:465-490`) [timed there]. At lint level 2 the compile more than doubles (+113.5%), and MidLint
after the six optional passes is 46.1% of the compile at lint off (E7) [counted]; the 39.3% that
`docs/plans/correctness/linting.md:5071-5075` records was measured at an earlier commit. Leaving out Simplify costs
63.4% more instructions and 162% more bytes; Workers 24.7% and 154.6%; Lift 13.6% and 61.7%
(`docs/plans/language/haskell98.md:3939-3951`) [counted there]. E7 measures the pin.

Rune's distance from MLton on its benchmarks is a geometric mean of 3.74 in cycles; the bootstrap 1.42 in cycles and
2.49 in instructions; `raytrace` 11.84, `barnes-hut` 3.23, `peek` 4.08, `imp-for` 2.98, `fft` 1.80, and `real_nbody`
0.97 in cycles but 3.21 times the instructions (`docs/performance.md:68-81,176-220`) [timed there].
`docs/plans/jit.md:368-379` names three causes: dispatch and memory traffic, the collector (27% of native time) and
boxing; returning records is named at `docs/plans/performance.md:1080-1115`, and performance.md's M8 has since cut
`fft`, `barnes-hut`, `raytrace`, `peek` and `imp-for` to or near MLton's bytes (`:2377-2388`).

### The four front ends' Mid

**Rune SML '97** makes Mid through Lambda and ToMid. It makes no forall (above), and its standing gate for a change to
Mid is that the bootstrap's two stages give the same bytes.

**rhc** makes Mid from Core (`lib/language/haskell/coretomid.sml`). Limit 1 is refused there, before MidLint sees
anything: `suspTy` looks for the text `"(forall ["` in the Mid type it is about to suspend and refuses it
(`coretomid.sml:580-594`). It is called for every lazy slot: parameters, constructor fields (`coretomid.sml:2127`),
`makeSusp` (`:607`) and `valueToSusp` (`:613`), so it refuses more than rank 3: a lazy slot of type
`Int -> forall a. a -> a` too. A letrec cell is `(S ref)` with `S` a suspension (`coretomid.sml:1450-1453`), so a forall
there would also meet MidLint's rule on `ref`. A newtype whose field is a polytype is already boxed, "since Mid is
predicative" (`forallNewtype`, `coretomid.sml:377-399`). Limit 2 is a gap in Core to Mid, not in Mid: `fundef` merges
`\x -> /\a -> body` and, after a value binder, has no inner function to carry the type binder
(`coretomid.sml:1236-1272`); the desugarer eta-expands only polytypes of function type
(`lib/language/haskell/desugar.sml:50-62`). MidLint already accepts a function whose result has the type
`(forall ['a] 'a maybe)` (`midlint.sml:665-666`), and a return of a variable bound by a `Let` at a scheme, at no types
(`midlint.sml:313,384,593`). Both refusals reach the user as "rhc cannot compile this yet: ..." through
`CoreToMid.Unsupported`, with no file or line (`src/rhc/main.sml:149-150,346-347`).

**rscheme** (`docs/rscheme.md`; roadmap `docs/plans/language/scheme.md`) gives every Scheme value one SML type,
`scm_val` (`lib/language/scheme/runtime/scm_val.sml:52-100`): `Fix of int`, `Flo of real` and `Char of int` are boxes;
`Pair of scm_val ref * scm_val ref * bool` makes a cons two `ref_new` and a `Con`
(`lib/language/scheme/lower/scm_to_mid.sml:745-754`). Every procedure is a closure in continuation-passing style,
`(k, args) -> unit`, as `Proc0` to `Proc4`, `ProcN` or `CaseLam` (`scm_val.sml:84-92`), and a call of an unknown
procedure allocates `Tuple [k, args]` (`scm_to_mid.sml:1181-1273`). ScmOpt finds lambdas that never capture their
continuation and are total (`lib/language/scheme/lower/scm_opt.sml:720-1012`) and gives each a direct twin (rscheme's
D19); after every call of a direct twin that is not a tail call, and after every slow primitive, the code polls an error
flag (`scm_to_mid.sml:794-842,1813`). The support library is imported as functions of unknown closures (`isFun = false`,
`scm_to_mid.sml:458`), where rprolog imports its own as known functions (`isFun = true`,
`lib/language/prolog/lower/wam_to_mid.sml:3226`). Arithmetic on `Flo` always takes the slow path: arguments packed in a
vector, a call of the support library, a poll (`scm_to_mid.sml:1160-1175,803-842`). A named `let` is a `LetrecStar` that
becomes a group of Mid functions and a tail call (`lib/language/scheme/expand/scm_expand.sml:3196-3201`,
`scm_to_mid.sml:1736-1808,2189`), which Lift and Lower already make a loop.

**rprolog** (`docs/rprolog.md`; roadmap `docs/plans/language/prolog.md`) represents a term as an SML datatype with
`Var of binding ref` and `Unbound of int * int * attr_entry` (`lib/language/prolog/wam/pl_term_sig.sml:17-41`). A
predicate is `p (args, sk, fk)` with `fk = unit -> unit` and `sk = fk -> unit`
(`lib/language/prolog/lower/wam_to_mid.sml:96-97,4246-4280`); a choice point makes an `fk` closure
(`wam_to_mid.sml:4663-4704`). `pl_deref` and `pl_trail_undo` are top-level functions that call themselves in tail
position (`wam_to_mid.sml:952-963,1052-1066`): loops already, but never inlined into their callers. Deterministic and
semideterministic predicates get direct twins (`wam_to_mid.sml:3127-3178,4803`). The choice-point generation that the
brief would keep in a 16-bit stamp is `cp_gen`, an int incremented without bound (`wam_to_mid.sml:975-982`).

Neither rscheme's roadmap nor rprolog's changed anything below Mid, by the owner's word
(`docs/plans/language/scheme.md:3,89,523`; `docs/plans/language/prolog.md:11,26,107-109`). Both keep compiled units as
text and lower the whole linked program again when the link's memo misses, as a program that is not whole (`Pass.whole`
false: `lib/language/scheme/lower/scm_to_mid.sml:2717`, `wam_to_mid.sml:5619`) (`src/rscheme/units.sml:3732-3839`,
`src/rprolog/units.sml:2991-3115`; `docs/units.md:1327-1466`), although the machinery that SML's units use to keep Mid
and code per unit is language-neutral: UnitStore, MidCodec, UnitMid, `Link.unitCode` and `.rbu` files
(`lib/compiler/driver/unitstore.sml:1-40`, `lib/compiler/core/midcodec.sml:1-11`,
`lib/compiler/driver/unitmid.sml:1-21`, `lib/compiler/backend/link.sml:1-48`, `lib/compiler/backend/unitfile.sml:1-20`).
Units give up inlining across units and Shake (`docs/units.md:24-62`), which ScmOpt's analysis of the whole program
needs.

## What the others do

A survey agent read the sources under `/home/ruud/reference` and `/home/ruud/spec-ref` (GHC at `902339d`, OCaml 5.5.1,
OxCaml's Flambda 2 and layouts, MLton, SML/NJ, MLKit, Chez Scheme 10.4.1, Lean 4, Rocq's extraction, Koka) and the
papers named below; for Idris 2, Agda, CertiCoq and MetaRocq it read their published sources and papers. Nothing was
run. Every entry is [read]. The report is `agents/planning-S.md` in the drafts, with source extracts under `survey/`;
paths below are under `/home/ruud/reference/` unless they start with `/`, but for OxCaml's (`oxcaml/...`), which are in
the drafts' `survey/oxcaml-src/oxcaml` at commit `5ebc700`.

| IR | Polymorphism; abstraction over values | Join points; contification | Immediates, unboxing, several results | Effects |
|---|---|---|---|---|
| GHC Core | Impredicative (Lint checks kinds only); Lambda over any expression, erased | `join`/`joinrec`, found automatically, recursive too; self tail calls loop | Unboxed tuples and sums, returned in registers; CPR worker/wrapper | Four-level primop lattice; facts in side tables |
| OCaml, OxCaml | Untyped Lambda with a kind or layout per binder; first-class forall only in boxed fields | Non-recursive static catch; local functions contified; Flambda 2: recursive continuations, loopify | Tagged ints, constant constructors immediate; continuation-parameter unboxing; OxCaml returns in several registers | Effects and coeffects; mutability on loads and allocations |
| MLton | XML rank-1 and predicative; `PolyVal` over any expression; monomorphised | Contification by dominators, mutual recursion; loops are CFG cycles | Packed constructors; several results, in stack slots | Four primitive kinds; mutability per field |
| SML/NJ | FLINT predicative F-omega (`tyc`/`lty`); `TFN` over any expression | First-class CPS continuations, known-ness found late; no contification | Constant constructors immediate; `RET` lists in registers | Five CPS primitive classes |
| MLKit | Typed; `LET` with type variables | Not read | Unboxed records as several arguments and results; double-ended bit-stealing | Regions and arrow effects in types |
| Chez Scheme | Untyped `ptr`; predicates recovered by cptypes | Labels and goto from one narrow pattern; no contification | Immediates; local flonum unboxing; several values in registers with a count | Primitive flags |
| Lean 4 | Erased (`lcAny`, the erased box); casts and checks abandoned | Non-recursive `jp`; non-recursive contification; self tail calls | Scalar fields, enums as small words; no several results | Pure and impure phases |
| Rocq, CertiCoq, Idris 2, Agda | Erased; `Obj.magic`, `unsafeCoerce` or untyped IRs | None (CertiCoq misses inlining for want of them) | Unwrapped singletons, enums | None, or a world token |
| Koka | System F with effect rows; Lambda anywhere | None; self tail calls | Value structs; typed box and unbox | Effect rows drive selective CPS |

### Polymorphism

**Predicativity is chosen for inference, not for the back end.** GHC Core is impredicative: Lint checks only the kind of
a type argument (`ghc/compiler/GHC/Core/Lint.hs:1538-1549`); the representation of `forall a. t` is that of `t` (Note
[Kinding rules for types], `ghc/compiler/GHC/Core/Type.hs:2600`). Quick Look "requires no extension to ... intermediate
representation" (Serrano, Hage, Peyton Jones, Vytiniotis, "A quick look at impredicativity", ICFP 2020, section 1), and
since it is always on for `($)`, ordinary Core already holds impredicative instantiations. The predicative IRs keep
their type language small for other reasons: MLton's XML has no quantifier in a type at all
(`mlton/mlton/xml/xml-type.sig`); SML/NJ's FLINT keeps monotypes (`tyc`), which type arguments take, apart from
polymorphic types (`lty`) (`smlnj/compiler/FLINT/kernel/lty.sig:78-115`), and its hash-consed, lazily reduced types cut
compile time by up to 72% (Shao, League, Monnier, "Implementing typed intermediate languages", ICFP 1998, sections 4-7).
OxCaml's type constructors take only `value` arguments, a restriction of representation much like Mid's
(`oxcaml/jane/doc/extensions/_03-unboxed-types/01-intro.md:220-226,316-345`, read online at commit `5ebc700`).

**Type abstraction over a value that is not a function is everywhere.** GHC's Lambda over any expression is erased and
evaluated under: `Lambda a. e` is a value only if `e` is (`ghc/compiler/GHC/Core/Utils.hs:2208`), a type variable is a
one-shot binder so nothing floats out of a Lambda (`ghc/compiler/GHC/Core/Opt/Arity.hs:248-252`), and CoreToStg drops it
(`ghc/compiler/GHC/CoreToStg.hs:426-435`), so one thunk serves every instance. MLton's `PolyVal` abstracts any
expression (`mlton/mlton/xml/xml-tree.sig:107-125`) and wraps an expansive one that keeps type variables in `unit ->`
(`mlton/mlton/defunctorize/defunctorize.fun:784-830`). SML/NJ's `TFN` abstracts any expression
(`smlnj/compiler/FLINT/flint/flint.sig:26-27`) and is reified into a function of type representations, recomputed at
each use (`smlnj/compiler/FLINT/reps/reify.sml:89-202`). Kennedy generalises at `letval` (Kennedy, "Compiling with
continuations, continued", ICFP 2007, section 3.3); MLKit's `LET` carries type variables
(`mlkit/src/Compiler/Lambda/LAMBDA_EXP.sml:54-58,138-147`); Koka's `TypeLam` wraps any expression
(`koka/src/Core/Core.hs:691`).

### Join points, contification and loops

**Recursive join points with contification are the shared core of the optimising IRs.** GHC's rules (Note [Invariants on
join points], `ghc/compiler/GHC/Core.hs:809`): every occurrence is a saturated tail call; a recursive group is all join
points or none; a join point is not polymorphic in its result (`Core.hs:970`). Lint keeps a set of labels and empties it
at every position that is not a tail (`ghc/compiler/GHC/Core/Lint.hs:257`). The occurrence analyser finds the binders
always tail-called, recursive groups included, when their manifest arity equals the arity of every call
(`ghc/compiler/GHC/Core/Opt/OccurAnal.hs:740-758`). Maurer, Downen, Ariola and Peyton Jones, "Compiling without
continuations", PLDI 2017, give contification (section 4) and recursive join points (section 5). Flambda 2's
continuations are "second-class", "do not capture variables" and "may be (mutually-)recursive"
(`oxcaml/middle_end/flambda2/terms/flambda.mli:385-389`; the recursive kind in `let_cont_expr`, `:85-99`); it has no
general contification, only loopify of functions whose every call is a tail call
(`oxcaml/middle_end/flambda2/from_lambda/closure_conversion.ml:3213-3220`). OCaml's Lambda contifies a non-recursive
local function whose every use is a tail call in one scope (`ocaml5/lambda/simplif.ml:800-934`). MLton contifies by
dominators (`mlton/mlton/ssa/contify.fun:298-422`; Fluet and Weeks, "Contification using dominators", ICFP 2001: safe
and maximal, section 5.3; about 2% of compile time and roughly half the functions removed, section 6); its section 6.1
counts 25 contifications lost while the IR could not express mutually recursive continuations. Kennedy's `letcont rec`
and local rewrites reach what dominators reach (ICFP 2007, sections 5.1-5.3).

**The others loop only on self tail calls**, as Rune does now: Chez Scheme from one pattern of `letrec`
(`ChezScheme/s/cpnanopass.ss:1076-1144`), Lean 4 with non-recursive `jp`
(`/home/ruud/spec-ref/lean4/src/Lean/Compiler/LCNF/Check.lean:238-242`), SML/NJ with a preheader
(`smlnj/compiler/FLINT/opt/loopify.sml:153-209`), Koka. CertiCoq does not inline a function whose body is a case,
because that "requires introducing a join point" (Paraskevopoulou, Li, Appel, ICFP 2021, section 3.2).

### Representation, unboxing and several results

**Representation is kept apart from type** in every optimising compiler read: OCaml's `value_kind`
(`ocaml5/lambda/lambda.mli:183-184`) and OxCaml's layouts, GHC's `RuntimeRep` (Eisenberg and Peyton Jones, "Levity
polymorphism", PLDI 2017) with the rule that every binder and argument has a fixed representation (Note [Representation
polymorphism invariants], `ghc/compiler/GHC/Core.hs:652`), Chez's `ptr`, `uptr` and `fp`
(`ChezScheme/s/np-languages.ss:554-558`), Lean's `IRType`. Constant constructors are immediates in OCaml, MLton, SML/NJ,
Chez and Koka. MLton packs small payloads over the tag bits and leaves a lone pointer variant unboxed
(`mlton/mlton/backend/packed-representation.fun:2007-2165`); MLKit steals bits at both ends of a pointer (Elsman,
"Double-ended bit-stealing for algebraic data types", ICFP 2024: 0-26% faster).

**Returning several values** is done in registers by GHC (unboxed tuples flattened by Unarise,
`ghc/compiler/GHC/Stg/Unarise.hs:9-22`; returned by `emitReturn`, `ghc/compiler/GHC/StgToCmm/Layout.hs:83-99`), OxCaml
(`oxcaml/backend/cmm.mli:468,554,672`), SML/NJ (`RET` of a list, `smlnj/compiler/FLINT/flint/flint.sig:20-21`; Shao and
Appel, PLDI 1995, section 5.1), MLKit (`mlkit/src/Compiler/Lambda/LAMBDA_EXP.sml:4-15`) and Chez (values in argument
registers with a count and a separate entry, `ChezScheme/s/cpnanopass.ss:4435-4464`; one value costs nothing extra).
MLton has them in SSA but returns them in stack slots (`mlton/mlton/backend/backend.fun:783-836`); Lean has none
(`@[unbox]` "currently has no effect", `/home/ruud/spec-ref/lean4/src/Lean/Compiler/IR/UnboxResult.lean:14-20`). The
first step elsewhere is to unbox the parameters of join points (Flambda 2's main tool; GHC's worker/wrapper, which
unboxes a join point's arguments though not its result, `ghc/compiler/GHC/Core/Opt/WorkWrap.hs:391-446`); worker/wrapper
for results of direct calls comes after (GHC's CPR, `ghc/compiler/GHC/Core/Opt/WorkWrap/Utils.hs:1725`; Flambda 2's
`[@unboxable]` and its reaper).

### Effects

**A small lattice on primitives, mutability on allocations and loads, and analyses in side tables.** GHC:
`NoEffect | CanFail | ThrowsException | ReadWriteEffect`, with a table of which transformations each level allows
(`ghc/compiler/GHC/Builtin/PrimOps.hs:369-462`); demand and CPR results in `IdInfo`. OCaml: effects and coeffects
(`ocaml5/middle_end/semantics_of_primitives.mli:19-63`); Flambda 2 adds `Immutable_unique` and feeds CSE from them
(`oxcaml/middle_end/flambda2/terms/mutability.mli:17-28`, `.../flambda_primitive.ml:3114-3126`). MLton: four primitive
kinds (`mlton/mlton/atoms/prim.fun:27-34`), mutability per field, CSE only of functional primitives
(`mlton/mlton/ssa/common-subexp.fun:140-165`), no alias analysis. SML/NJ: five CPS classes
(`smlnj/compiler/CPS/cps/cps.sig:71-133`). Chez: primitive flags (`ChezScheme/s/cmacros.ss:1875-1921`). Effects are in
the IR's types only in Koka, for its selective CPS (`koka/src/Core/Monadic.hs:293-335`), and in MLKit, for regions
(`mlkit/src/Compiler/Regions/RTYPE.sig:26`; Tofte and Talpin, "Region-based memory management", 1997): each for one
consumer.

### Dependently typed front ends

**They erase.** No compiler read keeps dependent types past erasure, and MetaRocq verifies the erasure itself (Sozeau et
al., "Coq Coq correct!", POPL 2020). Lean 4 turns propositions into an erased value, stuck types and indices into
`lcAny` (`/home/ruud/spec-ref/lean4/src/Lean/Compiler/LCNF/Types.lean:130-236`), and instantiates every forall with
`lcAny` in its mono phase (`.../LCNF/MonoTypes.lean:49-83`). **It then abandoned type checking in LCNF:** treating the
erased type as a wildcard made compatibility "not transitive", the casts that repaired it "generated a significant
overhead in the code generator", and checking is now off by default
(`/home/ruud/spec-ref/lean4/src/Lean/Compiler/LCNF/Check.lean:16-77`). Rocq's extraction inserts `Obj.magic` where
unification fails (`/home/ruud/spec-ref/rocq/plugins/extraction/mlutil.ml:136-142`; Letouzey, "A new extraction for
Coq", TYPES 2002, sections 2.1-2.2); CertiCoq's IRs are untyped ("Erase the types!": Anand et al., CoqPL 2017, section
2); Idris 2's are untyped after erasing multiplicity-0 arguments (Brady, ECOOP 2021, sections 3.2-3.3); Agda's GHC back
end uses `GHC.Any` and `unsafeCoerce`. What such a front end asks of an IR is an erased type, an unchecked cast in and
out of it, and an `unreachable`: not dependent types, and not impredicativity.

### The cost of a typed IR

FLINT's hash-consed, lazily reduced types cut compile time by up to 72% (above); Lean switched its checker off; GHC's
Lint runs only when asked. Mid's types are already hash-consed (`lib/compiler/core/ty.sml:98,115`) and MidLint runs by
lint level, so Rune has both of the remedies the others found.

### What it means for the decisions

- **D1, D2:** an impredicative Mid has a precedent in GHC Core at no cost below it; a type abstraction over a
  non-function value has one in every typed IR read, with GHC's rules (erased, a value only if its body is, one-shot)
  the ones that suit a strict Mid that shares a thunk [inferred].
- **D3, D4:** recursive join points with GHC's lint rules, found by a GHC-style pass, are what the optimising IRs have;
  dominator contification is MLton's alone, and what it adds over GHC's rules, which take mutually recursive groups too,
  is functions called from several sites, not in tail position, that always return to one place (E2: 0.93% of the
  bootstrap's function entries) [inferred].
- **D6:** every compiler that returns several values in registers did it after unboxing join-point parameters, which
  Rune's `flattenJoin` already does in part (`lib/compiler/core/simplify.sml:1849-1942`) [inferred].
- **D7:** representation is the back end's, kept beside the type; no compiler read puts it in the IR's type system
  [inferred].
- **D8:** effects belong in a lattice on primitives with summaries in side tables; a type-and-effect IR has served one
  consumer each in Koka and MLKit [inferred].
- **D12:** a dependently typed front end needs an erased type and casts, and Lean's experience says the erased type must
  not be a wildcard of compatibility [inferred].

## The experiments

Five agents ran seven experiments, each in its own worktree at `5029347373`, seeded with a built copy of the reference
tree; a survey agent read the other compilers (*What the others do*). Prototypes were never committed: each is a patch
under `~/.cache/claude-rune-drafts/mid-proposals/results/E<n>/`, with the raw data, the scripts and a README that names
each file and the command that made it. Within an experiment, a bare file name is in that directory.

| | Question | Agent | Prototype | Decides |
|---|---|---|---|---|
| E1 | What does each way of lifting rhc's two rank-N limits cost, and buy? | R | impredicative MidLint; `susp`/`ref` exempt; a box; two encodings of limit 2; messages | D1, D2 |
| E2 | Where would each change apply, and how often? | C | a census of Mid after each pass, static and weighted by calls | sizes D3-D9, D12 |
| E3 | Do recursive join points and loopification pay on SML? | J | `JoinRec` in Mid and below; loopification in Simplify | D3, D4, D5 |
| E4 | What would returning several values save, and cost? | M | the register transport of results-in-globals | D6 |
| E5 | What do immediates and unboxing buy, and what is the front ends' own? | U | an allocation census by constructor; rscheme's `Flo` fast path and known support calls | D7, D10 |
| E6 | Do effect summaries and CSE pay; should MidLint check the value restriction? | U | a CSE of dominated pure steps after Simplify; summaries; a lint rule | D8, D9 |
| E7 | What do the passes cost now? | C | none | the compile-time test of every decision |

**How things were measured.** Instruction, byte and object counts come from `runevm --count` on the register VM's
interpreter, and are deterministic but for the bootstrap's, whose runs differ by under 0.0004% (E6); the decisions rest
on tier 2, so where the JIT could change the order, the agents also counted `perf stat -e instructions:u` at
`--jit-tier=2`, pinned with `taskset`, least of five. The machine was shared (load 9-30 on 16 CPUs), so every time is
marked with its load and no decision rests on a time alone: the one that weighs times (D4) waits for them to hold on a
quiet machine. Compile costs are `--pass-stats=count` per stage. A comparison of compiles ran with no store
(`RUNE_CACHE=`), from directories of one name length.

**The workloads,** all in the repository: the bootstrap (the compiler compiling itself), `tests/perf`, the MLton
benchmarks of `docs/performance.md` prepared from `mlton-bench`, rhc's nofib programs and its rank-N tests, the r7rs
kernels and rscheme's experiments, rprolog's experiments.

### E1. Rank-N limits: an impredicative Mid, an exemption or a box; a polymorphic result

**Question.** Limit 1: a lazy slot of a function of a polytype's argument is refused, because `susp` would be given a
forall and Mid is predicative. Limit 2: a function whose result is a polymorphic value that is no function
(`nothing :: Int -> forall a. Maybe a`) is refused. What does each way out cost in lines, tests, rhc's compile and SML's
bytes, and what does each still refuse? Does any pass rely on predicativity, and do the two places SML could use a
forall (a functor's polymorphic slots, Lift's captured schemes) need it? **Settles:** D1, D2 and the messages' defect.

**How.** Agent R, tree `.worktrees/mp-r` at 5029347373. The prototypes are edit scripts (`scripts/edits/`); their diffs
against mp-base are in `patches/`, with line counts in `patches/line-counts.txt`. Every variant is built into its own
copy of bin/rhc (`scripts/build-variants.sh`). Each carries the measurement hook `e1-reach-hook.patch`:
`RHC_E1_REACH=Main.` makes every value of Main a root of the link, so that Core to Mid lowers it even when `main` does
not reach it. The brief's options and the decisions' letters:
- (a), **D1 C**: MidLint's `argTy` loses its forall test (`lib/compiler/core/midlint.sml:264-267`) and checks any forall
  it is given (`forallTy`). rhc's refusal in `suspTy` (`lib/language/haskell/coretomid.sml:590-594`) goes. `a.patch`.
- (b), **D1 B**: `valueTy` checks the argument of `susp` and of `ref` as a value's type
  (`lib/compiler/core/midlint.sml:226`). Every other type argument is checked as before. `b.patch`.
- (c), **D1 A**: no Mid change. rhc puts a suspension of such a type in a box: a datatype of one constructor with one
  field, one per type. The suspension is forced and unboxed, or boxed and cast, at each of the twenty-odd sites that
  make or force one. `c.patch`.
- (i), **D2 A**: the value's code becomes a local function of `unit` over the forall's variables. It is called under a
  Let at a scheme, and the Let's variable is returned at no types. Simplify's `inlineCall.place`
  (`lib/compiler/core/simplify.sml:1724`) skips a Let at a scheme. `limit2-i.patch`.
- (ii), **D2 B**: the value becomes a polymorphic suspension, as `polyBind` makes for a lazy local
  (`lib/language/haskell/coretomid.sml:1373-1387`), forced under a Let at a scheme. `limit2-ii.patch`.
- The messages: `msg.patch`.

The variants:
- V_a: (a), (i) and the messages.
- V_b: (b) and (ii).
- V_c: (c) and (i).
- V_noguard: (a) and (i), without the `place` guard.
- V_a_nofn: V_a without `forallNewtype`'s box.
- base: mp-base with the hook.

The workloads are in `progs/`; `README.md` gives each one's command.
- **Limit 1:**
  - the brief's `rank3.hs`;
  - `rank3b.hs` and `rank3c.hs`: limit 1 in a recursive function, a list and an argument never forced, and in rank3b a
    rank-3 constructor field;
  - `method2.hs`: a class method of rank 2 that the instance defines;
  - `method.hs`: the same method left undefined, GHC's tc161 reached from main.
- **Limit 2:**
  - the brief's `nothing.hs`;
  - `nothing2.hs`: the limit in a recursive function, in a pair, and passed on;
  - `nothing3.hs`: the value's code captures a local bound at a scheme. Lift leaves it in place, so Simplify's `place`
    meets the call at a scheme.
  - `t700.hs`: GHC's T700 with a main.
- **Both limits across two modules,** through the store: `units3/`.
- **Newtypes:** `swizzle.hs` (newtypes of polytypes used from main) and `nouse.hs` (such a newtype's constructor used as
  a value).
- **GHC's tests:** the 28 rank-N tests of `tests/hs/ext/accept`, made into programs (`scripts/prep-ghc28.sh`).
- **M26a's Haskell tests:** its rank-N programs in `tests/hs/ext/lang` (the five `rankntypes*.hs` and
  `unicodesyntax.forall.hs`), and all 97 programs there for byte identity at -O1.
- **M26a's Mid tests:** `tests/ir/rank-n.mid` and `rank-n-passes.mid`, and the predicative lint tests
  (`mid-lint-predicative.mid` and `-name.mid`).
- **An impredicative Mid program:** `progs/ir/mid-impredicative.mid`. It uses the identity at the identity's type,
  builds a list of pairs of the identity and an int, and keeps the polymorphic identity in a `ref`.

How they were run:
- Each Haskell program runs on Core's interpreter. It is then compiled at -O0, -O1 and -O2 for the register target and
  run on runevm's default engine, on its interpreter (`--jit=off`) and at tier 2. It is also compiled for the stack
  target and run on runevm-stack. All at `RUNE_LINT=2` (`scripts/run-progs.sh`).
- The Mid programs are compiled at `--lint=3`, so that Mid's text is read back after every stage.
- SML: the edited compiler is built by base and then by itself (`scripts/sml-bytes.sh`, with `--pass-stats=count`), and
  tests/perf's 17 programs are compiled by base and by it at -O1 and at -O2.
- rhc's own cost: `runevm --count --jit=off` of rhc compiling (`scripts/counts.sh`).

The load was 11 to 28 throughout, from other agents' jobs. No result rests on a time.

**Result.** Programs: how many of the six compiles succeed, and how many of the twelve runs give Core's interpreter's
output and status [counted] (`base2/`, `base3/`, `V_a/`, `V_b/`, `V_c/`, `V_noguard/`, `extra-*/`, each `summary.txt`).

| Program | base | V_a: (a)+(i) | V_b: (b)+(ii) | V_c: (c)+(i) |
|---|---|---|---|---|
| rank3 | 2/6 (-O2 only), 4/4 | 6/6, 12/12 | 6/6, 12/12 | 6/6, 12/12 |
| rank3b | 0/6 | 6/6, 12/12 | 6/6, 12/12 | 0/6: a box with a type variable |
| rank3c | 0/6 | 6/6, 12/12 | 6/6, 12/12 | 2/6: two boxes of one type, MidLint at -O0, -O1 |
| method2 (rank 2) | 0/6 | 6/6, 12/12 | 6/6, 12/12 | 0/6: a box with a type variable |
| method (tc161) | 0/6 | 6/6, 12/12 | 2/6: MidLint at -O0, -O1 | 0/6: a box with a type variable |
| units3, 2 compiles x 3 levels | 0/6 | 6/6, as the interpreter | 6/6, as the interpreter | 0/6 |
| nothing | 2/6 (-O2 only) | 6/6, 12/12 | 6/6, 12/12 | 6/6, 12/12 |
| nothing2, nothing3 | 0/6, 0/6 | 6/6, 12/12 each | 6/6, 12/12 each | 6/6, 12/12 each |
| t700 | 2/6 (-O2 only) | 6/6, 12/12 | 6/6, 12/12 | 6/6, 12/12 |
| swizzle | 6/6, 12/12 | 6/6, 12/12 | 6/6, 12/12 | 6/6, 12/12 |
| nouse | 2/6 (-O2 only) | 2/6 | 2/6 | 2/6 |
| GHC's 28 at -O0, -O1, -O2, -O1 stack, run | 16 | 23 | 22 | 19 |
| M26a's 6 ext/lang rank-N programs, 36 runs against .expected | 36 | 36 | 36 | 36 |
| ext/lang's 97 at -O1, bytecode md5 | | 97 same as base | 97 same as base | 97 same as base |

t700's twelve runs end, as Core's interpreter's run does, with "f forced its argument's field" and status 1: the
program's bottom. units3's compiled runs print what Core's interpreter does (`units3-V_a/interp.txt`). GHC's 28 one by
one, with each refusal's reason, are in `ghc28-table.txt` [counted]:
- base refuses T10390, tc148, tc151, tc158, tc161 and tc163 at limit 1, and T4284, T700 and tc203 at limit 2.
- All three variants pass T4284, T700 and tc203.
- V_a also passes T10390, tc148, tc158 and tc161; V_b also passes T10390, tc148 and tc158.
- V_c's box refuses T10390, tc148, tc151, tc158, tc161 and tc163.
- tc151 and tc163 then meet the defects below under V_a and V_b; so do tc140, tc146 and tc233 under every variant.

Lines, SML and rhc's cost (`patches/line-counts.txt`; `sml-a/`, `sml-b/` `summary.txt`, `x.log`, `y.log`;
`counts-*/counts.txt`) [counted]:

| | (a), D1 C | (b), D1 B | (c), D1 A | (i), D2 A | (ii), D2 B |
|---|---|---|---|---|---|
| code lines added / removed | 2 / 9 (MidLint 1/4, rhc 1/5) | 5 / 6 (MidLint 4/1, rhc 1/5) | 57 / 24 (rhc) | 26 / 3 (rhc 25/2, Simplify 1/1) | 28 / 2 (rhc) |
| comment lines added / removed | 17 / 17 | 10 / 5 | 11 / 4 | 10 / 0 | 6 / 0 |
| SML: bin/rune.rbc built by base and by itself | equal, 5,750,680 bytes (with (i)'s guard) | equal, 5,751,426 bytes | no SML change | in (a)'s column | no SML change |
| tests/perf, -O1 and -O2, by base and by the edited compiler | 34 of 34 the same | 34 of 34 the same | | | |
| the 21 `check` lines of `--pass-stats=count` (MidLint and the other checks at level 2), building the compiler (`check-cost.txt`) | -722,462 of 8,230,763,328 instructions (-0.009%) | -808,145 of 8,230,124,285 (-0.010%) | 0 | | |
| rhc compiling rank3 at -O2, instructions (base 91,627,788) | 91,546,876 | 91,546,448 | 91,645,393 | | |

(c)'s cost is in the boxes and in rhc's scans:
- **Runs:** rank3's runs make two objects more, of 16 bytes each, and execute 4 instructions more at -O0 and -O1 (4,728
  to 4,732 instructions, 825 to 827 objects at -O0). rank3c's runs make five more at -O0 and -O1, and two more at -O2.
- **Compiles:** rhc compiling rank3 or nothing at -O0 takes 1.2 M instructions more than V_a's rhc (+1.3%). `boxOf`
  scans the text of every suspension's type, rank-N or not.

Limit 2's encodings differ by one object per call:
- at -O0, nothing.hs's run under (ii) executes 10 instructions more than under (i) (6,008 to 6,018), allocates 32 bytes
  more (26,688 to 26,720) and makes 2 objects more (1,123 to 1,125). That is one 16-byte suspension for each of its two
  calls of `nothing`.
- at -O1 the difference is the same (+12 instructions, +32 bytes, +2 objects);
- at -O2 Core's simplifier removes both [counted].

Mid's tests (`ir-test/`) [counted]:
- **The impredicative program:** under (a) all 12 runs (three levels, two targets, four engines) print what its
  `.expected` says, its text read back after every stage. Base's MidLint refuses it at every level. (b)'s refuses it
  too, at its first `ref` of a forall: `b.patch` checks `susp`'s and `ref`'s argument with `valueTy`, which takes no
  forall at the top. `polyTy` would take one; the list and the use of the identity at its own type would still be
  refused.
- **M26a's tests:** `rank-n.mid` runs as expected under (a) and (b), 12 of 12 each. `rank-n-passes.mid`'s dump is
  unchanged under (a).
- **The predicative lint tests:** under (a) both now compile, at three levels each, so they and
  `tests/compiler/lint-rules.sml:702-706` would have to be turned round. Under (b) both are still refused.

At `RUNE_LINT=3`, with Mid's text read back after every stage, V_a and V_b compile and run rank3b, method2, nothing2 and
nothing3 right, 6 of 6 and 12 of 12 each (`lint3-V_a/`, `lint3-V_b/`) [counted].

`forallNewtype`'s box can go under (a). V_a_nofn drops it (`orelse forallNewtype t`,
`lib/language/haskell/coretomid.sml:399`), so a newtype of a polytype is erased like any other newtype [counted]:
- **GHC's 28:** 23 of 28 pass, the same as under V_a (`ghc28-table.txt`).
- **ext/lang:** of the 97 programs, only `rankntypes.field` changes code, and it still prints its `.expected`
  (`rhcbytes-V_a_nofn/`, `lang-V_a_nofn/`).
- **Runs:** each construction saves one 16-byte object. swizzle.hs makes 5 objects fewer at -O0 and -O1 (4,075 to 4,070
  at -O0) and 3 fewer at -O2; rankntypes.field makes 2 fewer at -O0 and -O1, 1 fewer at -O2 (`counts-box-V_a/`,
  `counts-box-V_a_nofn/`).
- **rhc's compile** takes 0.03% to 0.3% more instructions.
- **Not fixed:** `nouse.hs`, tc140, tc163 and tc233. The newtype's constructor, now erased, still meets the third gap
  below (`in val Main.MkSwizzle: the polymorphic %x1 used at no type`, `ghc28-V_a_nofn/tc233/O0.err`).

Under (b) the box has to stay: an erased newtype of a polytype puts the forall where a type argument stands, as in
`[Swizzle]` [inferred; not built].

**What broke.** Each defect has a reproducer in `progs/`.
- **`place` drops a Let's scheme** (`lib/compiler/core/simplify.sml:1724-1735`), as exploration read it. A call at a
  scheme that is put in place becomes a join point whose parameter has the scheme's body as its type; nothing binds that
  type's variables. V_noguard reproduces it on `nothing3.hs` at -O1 and -O2, on both targets: "lint after simplify-def:
  internal compiler error: the type of v268438912 names 'a268435579, which no binder around it binds"
  (`V_noguard/summary.txt`). At rhc's default lint level, 0, the program compiles and runs correctly
  (`V_noguard/lint0.txt`): the Mid is ill-typed, the code is right. The defect is latent in base, since no front end
  makes a call at a scheme today [inferred: SML's value restriction makes none, and rhc's only scheme over a step is
  `polyBind`'s `thunk_make`]. Encoding (ii) makes none either: V_b, which has no guard, passes `nothing3.hs` at every
  level.
- **`deliver` compares types as text** (`lib/language/haskell/coretomid.sml:842`). Two types that are equal up to the
  names of a forall's variables fall through to `raise Fail` (`:874`), and nothing handles it: rhc dies of an uncaught
  exception, not with a message. This happens on GHC's tc151 under V_a and V_b at -O0, -O1 and -O1 stack
  (`ghc28-V_a/tc151/O0.err`). Base never reaches it, since limit 1 stops it first. A fix compares the types up to
  renaming: a few lines [estimate].
- **The third gap of Core to Mid's rank-N: "the polymorphic x used at no type"**
  (`lib/language/haskell/coretomid.sml:764`, `:772`). A value of a forall type is used where Core gives it no type
  arguments; a newtype's constructor does this with its field, boxed or not (`nouse.hs`, from main; tc140, tc163 and
  tc233). Every variant refuses it at -O0 and -O1; -O2's Core simplifier removes it.
- **tc146:** CoreLint's kind error ("`()` in the binder %x3 of a let is of kind *, and is applied"), at every level,
  base included. It comes from rhc's desugarer, not from Mid.
- **Limit 1's message misleads.** It says "rank 3 or more", but `method2.hs`, whose method is of rank 2, meets it at
  every level, -O2 included: the dictionary keeps the method lazily. `extra-base3/summary.txt` shows it.
- **The messages name no file.** `compile` prints `#readCore opts` (`src/rhc/main.sml:149-150`), which is empty for a
  Haskell program, so the line begins ": error:". The handler at `:346-347` is unreachable for this exception, because
  `compile` handles it first [read]. `msg.patch` passes the file to `compile` and makes Core to Mid name the value
  (`progs/nouse.hs: error: rhc cannot compile this yet: in val Main.CPS1: ...`, `extra-V_a/`). It adds 9 lines of code
  and removes 7 [counted]. There is no line number to give: Core's declarations carry no position
  (`lib/language/haskell/core.sml:29-50`). A span for each value from the desugarer would take about 30 to 60 lines
  [estimate].
- **Status claims that do not hold as written:**
  - "28 of 31 compile" (`docs/plans/language/haskell2010.md:240`) counts the typecheck-only suite
    (`tests/runner/hslang.sml`, `accept`). Made into programs, with every value lowered, 16 of the 28 compile and run at
    all four levels on base.
  - The brief's "at -O2 it compiles" holds for its two toy programs, because -O2's Core simplifier removes their
    suspension or their polymorphic result. rank3b, rank3c, method2, nothing2 and nothing3 are refused at -O2 too.

**What it means.**
- **D1: the evidence favours C (impredicative Mid), though not because SML needs it.**
  - **SML's two possible uses need rank-N only.** functors-units D3 C (`docs/plans/functors-units.md:2842-2866`) wants
    record fields that are themselves polymorphic, of rank 2, which M26a already allows as a tuple's component
    (`lib/compiler/core/midlint.sml:227`). It also wants higher kinds, which no option here adds. Lift could give a
    captured variable bound at a scheme as a parameter of forall type (`lib/compiler/core/lift.sml:16-18`; today it
    declines to lift, at `:226`). That needs a parameter whose type is a forall
    (`lib/compiler/core/midlint.sml:662-664`) and uses of it at types: rank-N again [read]. So the case for C rests on
    rhc. Between the options for rhc, size and what each passes decide: C is the smallest, and passes the most.
  - **On rhc, C passes strictly more than B.** rhc gives its error a method's polytype when an instance leaves the
    method undefined (`method.hs`, tc161). That instantiation is impredicative in any type position, and B's MidLint
    refuses it. C also lets `forallNewtype`'s box go (one object fewer for each construction), which B cannot [counted].
  - **C is also the smaller change.** It removes a rule: 7 fewer code lines, against B's 1 fewer.
  - **A loses on every count.** It changes seven times the lines of either (81 against 11), adds a 16-byte box for each
    such suspension, costs rhc 1.3% more instructions at `-O0` (0.1% at `-O2`) on the two programs measured, since its
    scan looks at every suspension's type, and passes the fewest programs. To be complete it needs boxes keyed up to
    renaming (rank3c shows two boxes for one type) and boxes over type variables that stay stable under substitution.
  - **D37's reason does not apply to Mid.** haskell2010's D37 kept Mid predicative for Odersky and Läufer's decidability
    of *inference* (`docs/plans/language/haskell2010.md:9663-9672`, `docs/ir.md:741-745`). Mid is explicitly typed: a
    use carries its type arguments (`lib/compiler/core/mid.sml:41`), and MidLint checks; it never infers. Checking
    System F is syntax-directed and decidable, impredicative or not. GHC's Core Lint takes a type application at any
    type of the right kind (`/home/ruud/reference/ghc/compiler/GHC/Core/Lint.hs:1538-1549`) [read].
  - **No pass read relies on predicativity.** The readers of Mid's types read here take a forall wherever it stands
    (`lib/compiler/backend/lower.sml:265`, `lib/compiler/backend/lowshapes.sml:70`, `lib/compiler/core/midcodec.sml:69`,
    `lib/compiler/core/midcanon.sml:53`, `:284`, `lib/compiler/core/expand.sml:207`, `:394`,
    `lib/compiler/core/midtext.sml:138`, `:483`) [read]. `Ty.equal` compares foralls up to renaming in any position
    (`lib/compiler/core/ty.sml:674-703`) [read]. Workers, Simplify's `flattenJoin` and specialisation, and Lift, which
    `docs/ir.md:746-752` and D37 (`docs/plans/language/haskell2010.md:9665-9666`) tie to predicativity, were not read
    for it, nor were Uncurry and Refs; the impredicative program tests them as far as it reaches them. The impredicative
    program goes through every pass at three levels with its text read back [counted]. Two tables key types without
    renaming (`lib/compiler/core/simplify.sml:314`'s `tyKey`, by node, and `lib/compiler/core/expand.sml:430-446`'s
    `copyKey`, by structure with the binders' numbers, which is SML's alone), so two foralls equal up to renaming make
    two keys. That costs at worst one copy too many, never a wrong one [inferred].
  - **The four tests:**
    - *SML '97:* bytes unchanged (`sml-a/`).
    - *Later optimisation:* one rule fewer to keep.
    - *Compile time:* MidLint 0.009% cheaper at level 2, rhc 0.1% cheaper (`counts-*`).
    - *Correctness:* a check is given up. That is the strongest argument against C.
- **D2: the evidence is level between A and B on size and soundness, and B needs no pass changed.**
  - **Size:** (i) is 26 lines added and 3 removed, (ii) 28 and 2.
  - **Soundness:** both are right at every level and on every engine. Both put a scheme over a step that is not a value.
    MidLint accepts that today (`lib/compiler/core/midlint.sml:558`), and rhc already does it for a lazy polymorphic
    local (`lib/language/haskell/coretomid.sml:1385`). It is sound for Haskell because a polymorphic value's code does
    not depend on its types, which are erased, and Haskell makes no polymorphic cell [inferred].
  - **(i) needs `place`'s guard,** a change to a pass that SML shares, or `nothing3.hs` is ill-typed at -O1 and -O2.
    (ii) needs no pass touched, and its step under the scheme is a primitive of the family `thunk_make` already belongs
    to. A D9 B list of sanctioned forms would grow by one primitive for (ii), but by a kind of call for (i).
  - **(ii) costs one 16-byte suspension and 5 or 6 instructions per call** of such a function at -O0 and -O1, and
    nothing at -O2.
  - **So A stands,** narrowly: it was recommended before E1 unless (ii) proved smaller and as sound. (ii) is as sound
    and touches no pass, but it is not smaller. The guard that (i) needs closes a defect that is latent in base, and is
    worth landing either way. Once it lands, what is left between them is one suspension per call against (i)'s new form
    for D9 B to sanction.
  - **The strongest argument against A:** it brings Mid its first call at a scheme, a form that `place` already got
    wrong. Of the other passes that move calls (Workers, Uncurry, Lift), none failed here, but none was read for this
    form [inferred].
- **The messages:** a small fix for the file and the value (`msg.patch`). The line needs positions in Core.

**What would have flipped it.**
- D1 would have gone to B or A if:
  - a pass had relied on predicativity (none found, by reading or by running);
  - SML's bytes had changed (they did not);
  - B had passed every rhc program that C passes. It does not: `method.hs`, tc161.
- D2 would have gone to B had (ii) been smaller, and firmly to A had (ii) needed a pass changed or cost more than a
  suspension per call. Neither happened.

**Not established.**
- **Substitution under (a) may nest a forall inside one that binds the same variable.** `Ty.under` renames a forall's
  variables only where a substituted type has them *free* (`lib/compiler/core/ty.sml:827-840`), and under (a) a
  substituted type may *bind* them. MidLint's `forallTy` refuses such nesting (`lib/compiler/core/midlint.sml:247-249`).
  This was neither met nor constructed: one hand-written attempt (`progs/ir/shadow.mid`) compiled and ran at three
  levels (`ir-test/shadow.txt`). A fix that renames in both cases is about 3 lines [estimate].
- **Not run:**
  - `make check`;
  - the runner's own `ir` and `hs` groups;
  - `tests/compiler/lint-rules.sml`, whose predicative cases (`:702-706`) (a) turns round [inferred];
  - the rest of the 31 GHC tests behind the status row.
- The (c) prototype is not complete. Its line count understates a full A.
- The value restriction lint of D9 B was not prototyped. Which of D2's forms it should sanction is a reading.

### E2. A census of Mid

**Question.** Where would each change the roadmap proposes apply, and how often? For D3 and D4: self-recursive
functions, loops called from one place, and the functions GHC's rule and Fluet and Weeks's would make join points of
(with middle-end M10's count redone). For D6: functions that return a tuple or a constructor, the calls that take the
result apart at once, and what results in globals already takes. For D8: repeated pure steps. For D9: Let-schemes by the
step they bind. For D12: casts to and from `unit`. For D1 and D2: foralls by place. Sizes, not recommendations, unless
the numbers decide.

**How.** Agent C, tree `.worktrees/mp-c` at `5029347373`. The census (`census.patch`, one file; `TOOL.md` says how to
apply it, run it and read every key) is a structure `MidCensus` put before `MidPipeline` in
`lib/compiler/driver/midpipeline.sml`, called from `MidPipeline.lowOfMid`
(`lib/compiler/driver/midpipeline.sml:121-150`) on the front end's Mid (`mid`), after `midcanon`, after each optional
pass by its name (`lib/compiler/driver/midpipeline.sml:84-92`; the second Shake is `shake.2`), on what Lower is given
(`prelower`) and after Lower (`lower`: what results in globals took). All four front ends call `lowOfMid` (Rune through
`Pipeline.lowOfMid`; rhc `src/rhc/main.sml:143`, `src/rhc/units.sml:95`; rscheme
`lib/language/scheme/lower/scm_to_mid.sml:2721`; rprolog `lib/language/prolog/lower/wam_to_mid.sml:5581,5623`), so one
patch counts them all. It reads the program and the tables of `Ty` and `Results` and makes nothing: six programs (Rune
at its default -O1 and at -O2, an MLton benchmark, an rhc, an rscheme and an rprolog program) compile to the same bytes
with the pin's compiler, the patched one with the census off and with it on (`validate.out`, `validate2.out`: the Rune
programs given the same `--lib`, since Rune writes the library's path into its output), and so does the bootstrap (E2's
`boot.rbc` against E7's `bootstrap.off.rbc`, compared by the verifier: 5,760,175 bytes each) [counted]. Workloads
(`README.md`): the bootstrap (whole program, as `compile @boot`), the same 147 files with `--units --no-cache`
(`bootstrap.units`), `tests/perf`, MLton's 49 benchmarks at -O2, 23 of rhc's nofib programs (29 tried; *What broke*),
rscheme's 20 r7rs kernels and 6 E5 programs and its E7 unit graph, rprolog's E5 and E6 programs (14). rscheme and
rprolog lower their libraries and runtime with every program and are not whole programs (no Shake), so each has a
baseline program with only the libraries (`scripts/base/`): `scm.base`, `pl.base`, `rhc.base` are the baselines, and
`scm.own`, `pl.own`, `rhc.own` what the programs add to them, key by key. Commands: `scripts/run_census.py SET` through
`job.sh` (the bootstrap through `mem.sh`), `scripts/summarise.py`, `scripts/views.py`, `scripts/keyfigs.py`. Every count
is static and deterministic [counted] unless marked. Dynamic weights: the census VM
(`bin/runevm-census --census-summary --census-every 0`, `docs/census.md:182`) gives each code byte's executions; a
function's entries are the executions of its `RET`, `TAILCALL` and `TAILCALLK` (`dynweights.py`), joined with the class
the census gave it at `prelower` (`raw/SET/NAME.fids`); `dynamic.tsv` sums them by class.

Terms. A *loop* is a function every self call of which is one Lower makes a jump
(`lib/compiler/backend/lower.sml:399-419`: a self call returned at once, no handler, every argument). A *loop called
once* (`loop1`) is a loop with one call from outside and no other use. *Before Lift* is what Lift is given: Shake's
output for SML (whole programs), the front end's Mid for the others. GHC's rule
(`/home/ruud/reference/ghc/compiler/GHC/Core.hs:809-840`): a local function every use of which is a saturated tail call
in its scope, a recursive group all or none. Fluet and Weeks's (MLton's `A_dom`,
`/home/ruud/reference/mlton/mlton/ssa/contify.fun:296-418`): a function whose immediate dominator in the graph of calls
and continuations is not the root, so every call returns to one place; `cont` if that place is a continuation, `func` if
it is the return of another function. A program that is not whole keeps every function of its top level a root (a later
unit may call it), as results in globals does (`lib/compiler/backend/results.sml:116-118`).

**Result: sizes.** The bootstrap's Mid is 228,412 nodes and 11,692 functions as the front end makes it; 207,363 and
9,908 before Lift; 225,589 and 8,413 when Lower takes it. MLton's 49 programs: 643,000 nodes at `mid`, 271,543 before
Lift, 200,898 at Lower. `tests/perf`'s 17 programs: 82,900, 24,170 and 11,838. rhc's 23 nofib programs add 247,915 at
`mid`, 246,296 before Lift and 274,770 at Lower to a baseline of 4,408 each (rhc compiles whole programs, so Shake keeps
only the library a program uses). rscheme's baseline is 203,912 nodes (10,277 functions) and its 26 programs add
149,674; rprolog's baseline 68,139 nodes and its 14 programs add 238,140 [counted]. rscheme compiles its library into
each program: of `sum.scm`'s 204,404 nodes, the library is 203,912 [counted].

**Result: self-recursive functions and loops called once (D3, D4).**

| | bootstrap | MLton's | tests/perf | rhc.own | scm.base | scm.own | pl.base | pl.own |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| functions, before Lift | 9,908 | 14,753 | 1,200 | 32,444 | 10,277 | 8,096 | 1,725 | 10,739 |
| self-recursive | 984 | 2,184 | 293 | 743 | 195 | 133 | 41 | about 80 |
| of which loops | 539 | 1,238 | 209 | 43 | 111 | 20 | 25 | about 0 |
| loops called once | 461 | 1,039 | 191 | 42 | 111 | 20 | 23 | about 0 |
| . . . called in tail position | 211 | 524 | 63 | 34 | 23 | 8 | 6 | |
| . . . not in tail position | 227 | 418 | 105 | 8 | 88 | 12 | 17 | |
| . . . from a join's argument, a handler | 12, 11 | 84, 13 | 23, 0 | 0, 0 | 0, 0 | 0, 0 | 0, 0 | |
| loops called once at Lower | 2,133 | 1,004 | 76 | 102 | 97 | 9 | 21 | about 0 |
| mutually recursive, before Lift | 210 | 201 | 0 | 0 | 186 | 31 | 111 | 4,107 |

Before Lift [counted]. rhc's self-recursive functions are nearly all *nested* (700 of 743): the self call is inside a
function made in the body (a thunk or a closure), so no rule for loops or joins applies to them [counted]. The
bootstrap's loops called once at Lower (2,133) are five times those before Lift (461): Simplify's specialisation copies
a loop for each call that gives it a known function (`lib/compiler/core/simplify.sml:883-897`, `:1277-1283`), and the
copies are called once: 634 copies of `app`, 420 of `foldl`, 270 of `List.exists`, 115 of `List.find`, 77 of `List.all`
(`details.tsv.gz`) [counted]. Of the not-tail calls of loops called once, what is done first with the result is a
comparison or anything else (176 of 227 in the bootstrap; 369 of 418 in MLton's), a `case` (18; 15), a `select` (29;
31), an `if` (4; 3) [counted]. So the pattern of `peek`, a `case` on what the loop returns, is under a tenth of these
calls; how many of the others are a comparison that would also become known is not separated (`other` holds both). In
Scheme every loop called once returns a Scheme value (a constructor); in Prolog's runtime 16 of 23 return an enumeration
(a `bool` the caller tests: 12 consumers are `if`) [counted]. Prolog's programs add no local loop: their predicates are
functions of the top level, 4,107 of them in mutually recursive groups [counted].

**Result: join points by GHC's rule, before Lift (D4 E).**

| | bootstrap | MLton's | tests/perf | rhc.own | scm.base | scm.own | pl.base |
|---|---:|---:|---:|---:|---:|---:|---:|
| joins, not recursive | 47 (+9 polymorphic) | 185 (+18) | 35 (+1) | 2 (+1) | 0 | 5 | 79 |
| joins, recursive | 197 (+17) | 404 (+77) | 36 (+9) | 0 | 23 | 8 | 20 |
| their calls | 730 | 1,394 | 133 | 3 | 52 | 21 | 206 |
| not joins: escape | 5,129 | 4,872 | 210 | 28,578 | 5,526 | 4,781 | 741 |
| not joins: a call not in tail position | 1,403 | 1,516 | 166 | 482 | 2,211 | 1,580 | 17 |
| not joins: called from a function that is no join | 207 | 149 | 17 | 3 | 2,456 | 1,720 | 1 |
| not joins: another of the group is not | 120 | 89 | 0 | 16 | 61 | 2 | 0 |

[counted]. In rhc's programs nearly every local function escapes (28,578 of 29,339): a thunk or a closure captures it
[counted]. GHC's rule finds the loops called once in tail position (the bootstrap's 211, as recursive joins 197+17) and
no more: a loop whose one call is not a tail call is no join, and those are as many again (227) or, in Scheme's library,
four times as many (88 against 23) [counted]. D4 B, Simplify making such a loop a JoinRec with its continuation a join,
is what reaches them.

**Result: contification by dominators (D4 D), and M10 redone.**

| | bootstrap, before Lift | at Lower | MLton's, before Lift | at Lower | scm.base | pl.base |
|---|---:|---:|---:|---:|---:|---:|
| recursive, into a continuation | 297 | 1,842 | 727 | 872 | 109 | 16 |
| recursive, into a function | 167 | 326 | 314 | 133 | 3 | 5 |
| called once (what inline-once takes) | 1,215 | 961 | 3,170 | 481 | 2,389 | 62 |
| called from two or more places, into a function | 96 (299 calls) | 64 (216) | 258 (709) | 103 (305) | 2 (4) | 33 (135) |
| called from two or more places, into a continuation | 35 (119) | 33 (109) | 31 (128) | 32 (108) | 0 | 0 |

[counted]. The recursive ones are the loops called once again (Fluet and Weeks's rule takes a loop whose one call is not
in tail position, as D4 B does). What Fluet and Weeks find beyond D4 B is the last two rows: functions that are not
recursive, are called from more than one place, and always return to one place. In the bootstrap at Lower: 97 functions
and 325 calls; in MLton's programs 135 and 413; in `tests/perf` 2 and 6 (52 and 105 before Lift, which Simplify
inlines); in rhc's programs 5 and 12 (6 and 14 into a function; none before Lift); in rscheme's library 2 and in
rprolog's runtime 33 (before Lift) [counted]. At Lower rscheme and rprolog have none: their programs are not whole, so
every function of the top level, which is every function after Lift, is a root [counted; the rule, read].

M10's count redone (`docs/plans/middle-end.md:1283-1286`: "12 functions of the compiler (50 calls, all tail calls from
one function)"), on the bootstrap's bytecode at the pin (`scripts/bytecode_calls.py`, `m10.txt`): functions that are
never a value (no `CLOSURE`, `CLOSUREN`, `SELF`) and every call of which is a `TAILCALLK` from one other function,
called from two places or more: 95 functions and 303 calls; 67 and 225 of them not recursive (the other 28 are loops,
whose self calls Lower made jumps, 7 of them with a self call left) [counted]. The census puts all 67 among Fluet and
Weeks's (57 into a function, 10 into a continuation) [counted]. The compiler has grown since M10 and the count is now
five times M10's; the census's own rule, which also takes calls from several functions that all return to one, finds 97
[counted]. The same rule over the other workloads (`m10-all.tsv`, `scripts/m10_all.py`): MLton's 49 programs 115
functions and 327 calls (94 and 278 not recursive; `hamlet` alone 65 and 194); `tests/perf` 1 (3 calls); rhc's 23
programs 27 (56), 23 of them one function of rhc's library in each; rscheme's 27 programs 83 (166), 81 of them the
library's 3 in each; rprolog's 14 programs 1,974 (5,030), about 141 in each, nearly all in what every program carries
(the baseline alone, `_base`, 144 and 382) [counted]. Of `_base`'s 144, 110 are blocks of Prolog predicates
(`user:$phrase_step/8$b1`) in the program's own Mid, the library rprolog lowers with every program, each tail-called
from its predicate only, and 34 are functions of the SML support units [counted: names, and the blocks' entries in
`raw/pl/_base.fids`]. The census finds none of them: rprolog's programs are not whole, so at Lower every function of the
top level is a root. A pass that saw the whole program would take them, or rprolog's lowering could make such blocks
joins itself (D10) [inferred].

Dynamic weight, the bootstrap compiling itself (`dynamic/boot/bootstrap.tsv`; 181.8M function entries, 2,617.6M
instructions) [counted]: the functions Fluet and Weeks take beyond D4 B are entered 1.70M times (0.93% of entries); the
loops called once 6.88M times (3.8%; entries, not iterations); the functions called once that inline-once left (below)
5.53M times (3.0%).

**Result: tuple and constructor returns (D6).** At Lower, functions of the top level and their calls from outside
[counted]:

| | bootstrap | a unit each | MLton's | tests/perf | rhc.own | scm.base | scm.own |
|---|---:|---:|---:|---:|---:|---:|---:|
| return a tuple | 564 | 1,581 | 808 | 35 | 0 | 0 | 0 |
| . . . calls not in tail position | 998 | 775 | 2,204 | 38 | 13 | | |
| . . . of which the tuple is only taken apart | 435 | 465 | 900 | 37 | 13 | | |
| . . . calls in tail position, under a handler | 128, 114 | 516, 23 | 407, 909 | 0, 0 | 0, 0 | | |
| results in globals takes (returns in globals) | 244 | 0 | 431 | 35 | 0 | 0 | 0 |
| return a constructor with an argument | 3,421 | 4,522 | 1,864 | 66 | 6,569 | 2,285 | 1,589 |
| . . . calls not in tail position | 8,863 | 2,941 | 4,591 | 140 | 5,263 | 1,071 | 790 |
| . . . of which the result is only asked its constructor and argument | 2,496 | 570 | 672 | 109 | 0 | 6 | 5 |
| results in globals takes (returns the tag) | 320 | 0 | 121 | 28 | 0 | 0 | 0 |

Results in globals takes 43% of the bootstrap's tuple-returning functions, 53% of MLton's and all 35 of `tests/perf`'s;
none when the bootstrap is compiled a unit each, and none in rscheme or rprolog, whose programs are not whole
(`lib/compiler/backend/results.sml:116-118`) [counted]. rhc's programs return no tuple of their own (a Haskell pair is a
constructor of a lazy datatype; their 13 calls are to the 4 functions of rhc's library that results in globals takes in
each program), and the first thing done with the result of a call to one of their 6,569 constructor-returning functions
is never a `case`, a `select` or a `decon` [counted]. Dynamically, the bootstrap's tuple-returning functions are entered
3.71M times, 0.92M of them ones results in globals takes; its constructor-returning functions 96.4M times (53% of all
entries), 19.1M of them ones it takes [counted]. So at most 2.78M tuples a compile are left for multi-value returns to
save (against 123.3M objects allocated, 2.3%) [counted; an upper bound: some of those tuples are needed whole].

**Result: Let-schemes (D9) and foralls (D1, D2).** SML's Mid has Let-schemes only over values: in the bootstrap 8 over
`functor_cast`, 2 over a tuple, 2 over a global, 2 over a constant at `mid`; none over a call [counted]. Its top-level
`Val`s with a scheme are 20 globals and 105 expressions, all syntactic values by SML's value restriction (a tuple of
functions, `nil`) [counted; the restriction, read]. rscheme and rprolog make no scheme and no forall [counted]. SML
makes no forall in Mid either (none in the bootstrap or MLton's programs at any stage) [counted].

rhc is the one front end whose Let-schemes bind steps that are not values. In its 23 programs as compiled (each with the
part of its library it uses) at `mid`: 486 over a `select`, 103 over an `unsafe_cast`, 70 over a `thunk_make`, and none
over a call; its 124 top-level `Val`s with a scheme are expressions, each a `thunk_make` by Lower [counted]. A `select`
and a cast make nothing; a `thunk_make` makes a cell the first force writes, which is sound under a scheme because
Haskell's code has no effect to share at two types [inferred]. rhc is also the one front end that puts foralls in Mid:
153 Lets at `mid` and 1,031 at Lower whose type has a forall inside it, never at its head; none in a parameter, a
result, an instantiation or a constant, which is where MidLint's predicativity rule looks (D1) [counted].

**Result: casts (D12).** In the bootstrap compiled whole, `functor_cast` appears 1,609 times at `mid` (837 functions to
`unit`, 647 back; 35 tuples and 22 back; 39 and 26 constructors; 1 and 2 exception constructors) and none survives
Shake: Expand leaves them dead [counted]. Compiled a unit each (`--units --no-cache`), 1,567 reach Lower (1,239
functions to `unit`, 203 back) and 8 Let-schemes over a `functor_cast` stay [counted]. No other cast primitive appears
in SML, rscheme or rprolog [counted]. Every `functor_cast` is made by `toUnit` and `fromUnit`
(`lib/compiler/core/translate.sml:691-692`) [read].

rhc's 23 programs make 13,748 `unsafe_cast`s at `mid` (8,378 between two constructed types, 4,638 from a function to a
constructed type, 599 from a type variable, 133 from `unit`) and 16,889 at Lower; none is to `unit` [counted]. The 133
from `unit` are the placeholder a letrec's cell holds until it is set (`lib/language/haskell/coretomid.sml:1452`); the
rest are between two real types: a value as an evaluated suspension (`lib/language/haskell/coretomid.sml:613`), newtypes
(`lib/language/haskell/coretomid.sml:1076-1090`), `stable_cast` (`lib/language/haskell/coretomid.sml:1789-1797`) [read].
The existentials, whose hidden fields rhc casts to `unit` (`lib/language/haskell/coretomid.sml:1563`, `:1649-1668`),
occur in none of the nofib programs [counted].

**Result: repeated steps (D8).** A step that repeats one before it on the way from its function's start, on the same
atoms (`cse.tsv`; `prim-effects.tsv` classes each primitive: pure, reads, effect) [counted]:

| | bootstrap, at Lower | MLton's, at Lower | scm.base | scm.own | pl.own |
|---|---:|---:|---:|---:|---:|
| steps that could repeat | 126,995 | 124,938 | 115,708 | 78,612 | 104,617 |
| repeated, allowed by the step's effects | 4,779 (3.8%) | 3,414 (2.7%) | 120 (0.1%) | 94 (0.1%) | 2,782 (2.7%) |
| . . . a tuple made again | 2,112 | 197 | 0 | 0 | 4 |
| . . . a `select` again | 1,491 | 1,567 | 0 | 0 | 0 |
| . . . a constructor made again | 207 | 548 | 35 | 69 | 2,154 |
| . . . a `decon` again | 204 | 580 | 14 | 23 | 0 |
| . . . an exception's constructor asked again | 58 | 38 | 0 | 0 | 0 |
| . . . a pure primitive again | 579 | 400 | 71 | 2 | 624 |
| . . . a primitive that reads, with no write between | 128 | 84 | 0 | 0 | 0 |

The bootstrap repeats `ref_get` 1,416 times, 127 of them with no call, write or join between (`hitR`) [counted]. In
rscheme the repeated primitive is `array_new` (886 in the library, 874 in the programs), which is an effect and no
candidate [counted]. In rprolog's programs the candidates are the same constructor made of the same atom (2,154) and
`intinf_from_int` of the same constant (624) [counted]: both the representation of small terms, E5's and D7's.
`tests/perf` has 24 candidates in 5,102 steps (0.5%), rhc's programs 240 in 183,004 (0.1%; 235 of them an `unsafe_cast`
again) [counted].

**Result: dynamic weights.** Function entries by the class the census gave the function at `prelower` (`dynamic.tsv`,
`scripts/dynsummary.py`; `dynamic/SET/NAME.tsv`) [counted]:

| | bootstrap compiling itself | 20 of MLton's programs | `tests/perf`, 17 programs |
|---|---:|---:|---:|
| function entries | 181.8M | 650.3M | 0.4M |
| loops called once | 3.8% | 5.9% | 2.0% |
| Fluet and Weeks beyond D4 B (`multi`) | 0.93% | 0.23% | 0.07% |
| called once and left by inline-once | 3.0% | 0.66% | 5.7% |
| return a tuple, not taken by results in globals | 1.5% | 0.32% | 0 |
| return a constructor; taken by results in globals, as a share of all entries | 53.0%; 10.5% | 27.0%; 12.4% | 32.4%; 0.33% |

The MLton programs are the 20 of `run_dyn.sh` (those that allocate under 1 GB at their N; `raytrace`, `mlyacc`, `vliw`,
`ray` and `lexgen` ran in a scratch copy of MLton's `DATA`, `run_dyn2.sh`); `tests/perf`'s programs ran with no
arguments, so they are small. The shares are of entries summed over the programs, which large programs dominate (`tsp`
350.3M, `peek` 100.0M). Program by program the loops called once vary most: every entry of `imp-for` and `fft` is one
(an inner loop entered once per iteration of the outer), 64% of `ratio-regions`', 37% of `zern`'s, 22% of `tyan`'s, 14%
of `boyer`'s, and under 1% of `tsp`'s, `raytrace`'s and `peek`'s. Fluet and Weeks's addition is large only in
`barnes-hut` (17.7% of its entries) and `logic` (3.5%); the tuples left after results in globals only in `nucleic`
(14.5%) and `simple` (4.7%) [counted].

**What broke.** No defect that makes wrong code. Found while measuring:

- *Inline-once misses what specialisation leaves called once.* Simplify takes the functions called once from a table
  made when it starts (`lib/compiler/core/simplify.sml:2156-2164`), before its own specialisation copies loops for the
  functions they are given. A function given to such a loop is then called once, in the copy, and stays a function: 807
  in the bootstrap after Simplify, 944 at Lower after the second Shake removes their other callers; in MLton's programs
  351 and 374 [counted]. They are entered 5.53M times in the bootstrap compiling itself (3.0% of entries) [counted].
  Reproducer: `pin/mlton-bench/psdes-random.sml` (MLton's benchmark as `prepare_mlton.py` prepares it),
  `rune -O2 --dump-before=lower`: `g34 "fn"` is called once, from `g35 "loop"`, a copy of the loop. A second inline-once
  after specialisation, or contification (which takes a function called once wherever it is called), would take them
  [inferred].
- rhc's nofib programs (`scripts/rhc-programs.txt`, 29 tried): `NofibUtils.hs` imports `Char`, Haskell 98's name, which
  rhc's default Haskell 2010 does not have, and Haskell 98 (`--language=haskell98`) refuses the programs'
  `Control.Monad`; I changed `import Char (ord)` to `import Data.Char (ord)` in the scratch copies, and the programs'
  own code is as nofib has it. 23 compile. Six do not: `real_compress` (`hSetBinaryMode`), `real_maillist`
  (`Control.Exception`), `real_prolog` (`catchIOError`; rhc's `System.IO.Error` exports `catch` and `try`,
  `share/rhc/haskell2010/System/IO/Error.hs:9-19`), `spectral_calendar` and `spectral_knights` (CPP's `#`),
  `spectral_eliza` (`hiding (Word)`, which the Report makes an error since its Prelude has no `Word`) [counted;
  `raw/rhc/status.tsv`]. Library gaps or the Report's rules, not defects of Mid; whether the first two names belong to
  the Report's library I did not establish.

- *rprolog compiles nothing outside its tree's root*: `InvalidArc` (found in E7; E7's *What broke* has the reproducer).

**What it means.**

- *D3, recursive join points.* The candidates are there in every front end but rhc and rprolog's programs: loops called
  once before Lift are 461 in the bootstrap, 1,039 in MLton's programs, 191 in `tests/perf`, 111 in rscheme's library,
  23 in rprolog's runtime, and 2,133 in the bootstrap after Simplify's specialisation [counted]. About half are called
  from a position that is not a tail (227 of 461, 49%; 418 of 1,039, 40%; 105 of 191, 55%; 88 of 111 in rscheme, 79%),
  so a form for GHC's joins alone misses about half of them; a JoinRec made by D4 B reaches them [counted; inferred].
  What each saves is a call and a return each time the loop is entered, not each iteration (Lower already makes
  iterations jumps): the bootstrap enters its loops called once 6.88M times, 3.8% of its 181.8M function entries, and
  MLton's programs 5.9% of theirs, all of `imp-for`'s and `fft`'s and 64% of `ratio-regions`' (inner loops entered once
  per iteration of the outer) [counted]. The evidence favours B or C (a form for them) over A; E3 says whether the
  saving pays for the form. The strongest argument against: the gain is per entry and, outside numeric inner loops, a
  few percent of entries; rhc's output has almost no candidate (its recursion is nested in thunks) and rprolog's
  programs none, while a new form costs every walker of Mid an arm.
- *D4, which pass makes them.* GHC's rule (E) finds 244 joins (+26 polymorphic) in the bootstrap, 589 (+95) in MLton's,
  71 (+10) in `tests/perf`, 36 in rscheme's output, 99 in rprolog's runtime and 3 in rhc's programs [counted]. B,
  Simplify's rule for loops called once, adds about as many again (the loops called once not in tail position, above).
  Fluet and Weeks beyond B (D's addition) is 97 functions and 325 calls in the bootstrap, entered 1.70M times (0.93% of
  entries); 135 and 413 in MLton's programs (0.23% of their entries, but 17.7% of `barnes-hut`'s); 2 in `tests/perf`; 6
  in rhc's; none in rscheme or rprolog at Lower, whose programs are not whole, though rprolog's linked programs hold
  93-151 such functions each (their baselines 65-144), most of them blocks of the Prolog library's predicates (M10's
  rule, above) [counted]. The evidence favours B now, and C and D not now: D's addition is under 1% of entries in the
  two SML workloads that have many, and a pass on Mid as rscheme and rprolog compile it today could not see theirs. The
  944 functions inline-once leaves called once (above; 3.0% of entries) are more than D's addition, and a second
  inline-once table after specialisation takes them with no new form [counted; inferred]. The strongest argument
  against: by M10's own rule the count has grown from 12 to 67 as the compiler grew; Fluet and Weeks's one analysis
  takes B's two halves and the inline-once leftovers together (its `rec` and `once` rows), MLton's design, so D could be
  one pass where B, a second inline-once and C are three special cases; and rprolog's programs are full of such
  functions, of a weight not measured, which D would take on a whole program. The census's cost (all of it, dominators
  included, 6.8-7.8% of the compile in E7) bounds the analysis's [counted; inferred].
- *D6, multi-value returns.* The bootstrap's tuple-returning functions that results in globals does not take are entered
  2.78M times a compile, so at most 2.78M tuples are left to save (2.3% of its 123.3M objects); `tests/perf` has none
  left (results in globals takes all 35), MLton's programs 0.32% of their entries (`nucleic` 14.5%); rhc, rscheme and
  rprolog return no tuple of their own in Mid (rhc's library returns 92 in its 23 programs, all taken by results in
  globals) [counted]. What B adds over A is in programs that are not whole: the bootstrap compiled a unit each has 1,581
  tuple-returning functions and 465 calls that only take the tuple apart, and results in globals takes none [counted].
  The larger class is constructors: 53% of the bootstrap's entries, of which results in globals takes a fifth (19.1M of
  96.4M) [counted]. For tuples in whole programs the evidence favours A; B's case rests on separate compilation and on
  returning a constructor's tag and fields, which E4 measures. The strongest argument against A: every program compiled
  with `--units`, and every rscheme and rprolog program, gets nothing from results in globals.
- *D8, effects and CSE.* Repeated steps the effects allow are 3.8% of the bootstrap's steps at Lower, 2.7% of MLton's,
  0.5% of `tests/perf`'s, 0.1% of rscheme's and of rhc's, and 2.7% of rprolog's programs, there all the representation
  of small terms (D7) [counted]. The largest SML classes are a tuple made again (2,112 in the bootstrap) and a `select`
  again (1,491 in the bootstrap, 1,567 in MLton's) [counted]. These are static: how often they run is not known. The
  count sizes a CSE as an SML pass at a few percent of its steps and nothing for rscheme or rhc; it neither favours nor
  rules out B, which E6's measured gain decides. The strongest argument against B: the one front end it serves is SML,
  and there it touches one step in 25.
- *D9, MidLint and the value restriction.* The rule would see SML's Let-schemes over values and 8 over a `functor_cast`
  (compiled a unit each), and rhc's over a `select` (486), an `unsafe_cast` (103) and a `thunk_make` (70), plus rhc's
  124 top-level thunks; rscheme and rprolog make none [counted]. So B's list of sanctioned forms must hold
  `functor_cast`, `unsafe_cast` and `thunk_make`, and its non-expansive steps must include `select` (E6, running the
  rule, refined the list to D9 B's: `unsafe_cast` to `susp` only, and Translate's open constructors); with those,
  nothing the four front ends make today would be refused, and no front end binds a call under a scheme [counted;
  inferred: E6 runs the rule]. The evidence favours B as a check that costs little and refuses nothing today. The
  strongest argument against: the only front end whose schemes bind steps that are not values is rhc, and the exemptions
  are exactly the steps rhc makes, so the rule guards against a call under a scheme, which none makes.
- *D12, casts and `unit`.* Casts to or from `unit`: SML's `functor_cast`, 1,609 at `mid` in the whole bootstrap and none
  after Shake, 1,567 at Lower compiled a unit each; rhc's 133 placeholders; rhc's existentials, none in nofib; none in
  rscheme or rprolog [counted]. rhc's other 13,615 casts are between two real types, which an `any` would not change
  [read]. Those to and from `unit` are made at two places in `translate.sml` (`:691-692`) and two in `coretomid.sml`
  (`:1452`, `:1665`) [read], so B is a small change. The count does not decide between A and B. What favours B is D7: a
  representation that gives `unit` no storage (an immediate, a field dropped) would lose every value hidden as `unit`
  [inferred]. The strongest argument against B: in whole programs no cast to `unit` survives Shake, so no pass after it
  sees one today, and B adds a type every pass must know.

**What would have flipped it.** For D4, Fluet and Weeks's addition over B at a few percent of entries rather than 0.93%
(bootstrap) and 0.23% (MLton's), or candidates in rscheme's or rprolog's programs at Lower: neither overall, though in
one program it is so (`barnes-hut`, 17.7%). For D3, loops called once rare, or all called in tail position (GHC's rule
alone would do): neither. For D6, tuples left after results in globals near a tenth of the objects allocated: 2.3%. For
D9, a Let-scheme over a call in any front end: none. For D12, casts to `unit` surviving Shake in whole programs, or
rhc's casts mostly to `unit`: neither.

**Not established.**

- How often the CSE candidates and the call sites run: the dynamic weights are by function, not by step or site.
- Dynamic weights for rhc, rscheme and rprolog: not measured; for rscheme and rprolog the census's function numbers do
  not match the linked bytecode's (`TOOL.md`, Limits), so the join would need the link's renumbering.
- Whether any candidate pays: E3 (joins), E4 (returns), E6 (CSE, the value restriction).
- The six nofib programs rhc does not compile. rhc's `.own` and rprolog's subtract a baseline whose library part is not
  quite each program's (rprolog's shows small negative counts), so their `.own` figures are approximate.
- GHC's rule is my reading of it (`/home/ruud/reference/ghc/compiler/GHC/Core.hs:809-840`), not GHC's occurrence
  analyser run; Fluet and Weeks's continuations are approximated as `TOOL.md` says.
- A consumer counted as `other` includes comparisons: SML's `case` on an integer is a primitive comparison and an `If`
  in Mid.

### E3. Recursive join points and loopification

**Question.** Do recursive join points in Mid, and a pass that makes them, pay on Rune's SML '97 (and on Scheme and
Prolog), at what compile-time cost and what risk? Which form (D3: a `JoinRec`, a group, or a `rec` flag on `Join`; the
loop's free variables as block parameters, or general loop liveness in Regs and Stack), which pass (D4: GHC's rule
before Lift, E; Simplify putting a loop called once where it is called, B; Fluet and Weeks, C), and which levels and
which gate in place of "SML's bytes unchanged" (D5)?

**How.** Agent J, tree `mp-j` at 5029347373, prototype `joinrec-loopify.patch` (18 files, +753 -21 lines [counted]);
every file and command is in `README.md`. The prototype:

- *The form*: `JoinRec of label * (var * Ty.ty) list * exp * exp` beside `Join` (`lib/compiler/core/mid.sml:69`), one
  label whose body is in its own scope; mutual recursion with one entry nests. MidLint puts the label in scope in the
  body (the rule that a function never jumps to a join point around it, `midlint.sml:5-8`, holds as it is), MidText
  prints and reads `(joinrec jN (ps) body scope)`, the codec gives it tag 10 and Mid's unit version goes from 5 to 6.
- *Below Mid*: Lower (`joinRecOf`) lowers the scope first and then the head and the body, so that the jumps from the
  body are the backward edges; what the body reads of variables bound before it is carried round the loop as extra head
  parameters, so that only head parameters cross a back edge, the invariant of Regs and Stack (`backend/regs.sml:4-9`,
  `backend/stack.sml:11-14`). A virtual tuple is carried as its parts.
- *Simplify*: conservative arms (a JoinRec with no jump from its scope goes; one whose body never jumps to itself is a
  `Join`; no inlining of its body at a jump, no flattening of its parameters). Rule A: a self-recursive function of the
  top level whose self calls are all saturated tail calls outside a handler, called once from outside, is put at that
  call as a JoinRec (a non-tail call's continuation a join) through the inline-once table
  (`core/simplify.sml:818,2156-2163`). Rule B, a small Fluet-Weeks: a function every call of which from outside is a
  tail call in the code of one function, two calls at least, becomes a JoinRec (or a `Join`) at the top of that code.
  Both only for whole programs (`Pass.whole`) and with the inline part (-O1 and up).
- *Guards*, each with a switch that takes the case after all (`README.md`): a `ref` parameter (left to Refs), a static
  parameter of function type (left to specialisation), a call from a small function, a call from a top-level definition,
  a non-tail call of a loop returning a datatype.
- *Two backend changes the measurements asked for*: LowShapes keeps a loop head's facts (*What broke* 1), and a
  JoinRec's own parameters get their types' representations (*What broke* 2). Two more behind switches, measured as
  separate settings: a register hint in Regs (`RUNE_REGHINT`, on by default: a value a jump passes back to a loop's head
  takes the head parameter's register where it can) and representations for a `Join`'s parameters too
  (`RUNE_JOINREP=1`).

Settings, as tags of the raw files: *off00* (both switches off: the baseline's bytes), *hint* (the hint alone), *loop*
(loopification alone), *on* (both: the prototype as built), *jonly* (Join representations alone), *jrep* (all three).
Workloads: the 33 `tests/perf` budgets but bootstrap and runedoc (`scripts/perf.sh`); 33 MLton benchmarks of
`tests/perf/mlton-bench.txt` (`scripts/mlton.sh`; pidigits does not compile as wrapped, for the baseline either); the
bootstrap compile `tests/perf/bootstrap.budget` (`scripts/boot.sh`, `boot-all.sh`); rscheme's 18 r7rs kernels and
rprolog's 5 e6 programs (`scripts/langs.sh`). Counts are `runevm --count` (instructions, bytes, objects of the register
interpreter); timings are tier-2 JIT (the default engine), pinned, best of five alternating rounds.

**Result: the switch off is the baseline** [counted]. With `RUNE_LOOPIFY=0 RUNE_REGHINT=0` the prototype compiles all 66
programs of `raw/inert.tsv` (16 `tests/perf` programs on both targets, 34 MLton benchmarks) to the baseline compiler's
bytes, and the compiler's own sources to the baseline's 5,864,805 bytes (`raw/boot-base.txt`, `raw/boot-off.txt`, md5
`cb106652b3e8`). With both on it changes 47 of the 66 (`inert.tsv`, last column but one).

**Result: what the rules take in the bootstrap** (`raw/boot-on.txt`, `boot-sum1.txt`, `boot-small1.txt`,
`boot-all1.txt`) [counted].

| | A, tail site | A, non-tail site | B loops | B joins | left: ref param | static fn param | small fn | definition | datatype result |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| on | 52 | 79 | 0 | 52 | 94 (+21 B) | 63 (+1 B) | 108 | 1 | 55 |
| every guard but refs off (all1) | 182 | 176 | 1 | 52 | 94 (+21 B) | 0 | 0 | 0 | 0 |

E2 counts 461 loops called once before Lift in the bootstrap, 211 called in tail position and 227 not (E2); rule A's
candidates and the guards' leavings add to 452 of them [counted]. Rule B finds no loop and 52 non-recursive joins
(functions tail-called from one function only), where M10 counted 12 (`docs/plans/middle-end.md:1283-1286`) and E2 67
(95 with the loops) at the bytecode.

**Result: the bootstrap compile** (`raw/boot-TAG.txt`; budget 2,789,025,487) [counted].

| setting | compile instructions | change | bytes allocated | output bytes | change |
|---|---:|---:|---:|---:|---:|
| base (baseline compiler) | 2,655,555,741 | | 3,316,683,800 | 5,864,805 | |
| off00 | 2,662,363,236 | | 3,347,489,592 | 5,864,805 | |
| hint | 2,687,570,268 | +0.95% | 3,330,087,736 | 5,864,072 | -0.01% |
| loop | 2,692,342,238 | +1.13% | 3,370,388,272 | 5,792,851 | -1.23% |
| on | 2,717,434,887 | +2.07% | 3,353,062,200 | 5,791,963 | -1.24% |
| jonly | 2,660,880,203 | -0.06% | 3,343,130,824 | 5,795,906 | -1.17% |
| jrep | 2,715,726,328 | +2.00% | 3,349,407,304 | 5,720,658 | -2.46% |

Changes against off00. The fixpoint holds: the compiler *on* made, compiling the sources again under the same switches,
makes the same 5,791,963 bytes (md5 `23b0dad8c096`, `boot-on.txt`, `boot-st4.txt`); so does *jrep*'s (`541e1a520ecb`,
`boot-jrep.txt`, `boot-jrep-st4.txt`). Where the compile time goes (`boot-ps-on.txt` against `boot-ps-off.txt`,
`--pass-stats=count`): Simplify 475,155,153 to 510,879,699 instructions (+7.5%; with rule A alone 487,792,234,
`boot-a-only.txt`, so rule B costs 23.1 million for its 52 joins), Regs 496,693,560 to 518,725,350 (+4.4%: the hint),
Refs +0.5%, Uncurry +1.0%, Lower -0.75%, Emit -1.2%. The loopified compiler runs no faster: doing the same plain work
(both switches off) it takes 2,662,449,427 instructions against 2,660,602,374 for the same sources compiled plainly
(`boot-sp-on.txt`, `boot-sp-off.txt`, +0.07%) [counted], and 12,818 against 12,589 ms on the JIT (`raw/boot-time.txt`,
best of five, within the spread of either) [timed, load 16.4 to 12.3]. The compiler built with Join representations as
well does *jrep*'s work in 2,674,600,920 instructions against 2,715,726,328 (-1.5%, `boot-jrep-st4.txt`) [counted]. The
off00 compiler allocates 31 MB more than the baseline doing the same work (3,347,489,592 against 3,316,683,800 bytes);
the plainly compiled one too (`boot-sp-off.txt`), so it is the prototype's own code with every switch off: it reads its
switches with `OS.Process.getEnv` at each join point (Lower) and each function (Regs) [inferred: the only code of the
prototype that runs with both switches off and allocates].

**Result: tests/perf** (`raw/perf-off00-registers.tsv` against `perf-on-registers.tsv`) [counted]. Of the 16 programs,
`hash_mod` -3.11% (the hint), `word_bits` -0.26%, `dispatch_wide` +0.27%, `intinf_fact` +0.03%, the rest within 0.01%;
bytes and objects unchanged but for `dispatch_wide` (16 bytes and one object less). The compile budgets move from under
-0.001% (five of them) to +0.84% (compile-sigs). Every count stays under its budget, the bootstrap's at 97.4% of it.
Join representations alone (`perf-jonly-registers.tsv`) take 3.8% to 6.1% off five of the six dispatch programs
(`dispatch_wide` 0.53%), 3.4% off `string_ops` and 2.5% off `net_echo`.

**Result: MLton's benchmarks** (`raw/mlton-TAG.tsv`; run instructions against off00; output the same in every run)
[counted].

| program | off00 | hint | loop | on | jonly | jrep |
|---|---:|---:|---:|---:|---:|---:|
| mandelbrot | 31,826,339,264 | -0.22% | +10.12% | +9.91% | 0.00% | +6.53% |
| fft | 2,527,706,694 | -0.17% | +13.72% | +9.40% | -2.92% | +6.48% |
| tensor | 31,376,034 | 0.00% | +2.48% | +0.58% | 0.00% | +0.58% |
| tsp | 5,423,896,824 | 0.00% | +0.22% | +0.22% | -0.04% | +0.06% |
| hamlet | 543,295,887 | 0.00% | +0.27% | +0.27% | -4.15% | -3.85% |
| fxp | 337,899,193 | -0.43% | -0.04% | -0.47% | -0.35% | -2.31% |
| wc-scanStream | 126,090,824 | 0.00% | 0.00% | 0.00% | -5.32% | -5.32% |
| ratio-regions | 134,802,040 | 0.00% | +0.09% | +0.09% | -3.51% | -3.42% |
| run instructions, geometric mean of 33 | | -0.04% | +1.17% | +0.85% | -0.76% | -0.04% |
| run instructions, change of the sum | | -0.09% | +4.54% | +4.21% | -0.22% | +2.73% |
| compile instructions, geometric mean | | +0.28% | +1.34% | +1.62% | -0.01% | +1.61% |
| compile instructions, change of the sum | | +0.37% | +1.78% | +2.16% | -0.01% | +2.14% |
| `.rbc` bytes, geometric mean | | -0.03% | +0.26% | +0.05% | -0.61% | -0.53% |
| `.rbc` bytes, change of the sum | | -0.01% | -0.16% | -0.20% | -0.75% | -0.97% |

The summary rows are `scripts/mlton-summary.py raw` (`raw/mlton-summary.tsv`), one row per program in each file. The
sums weigh the large programs (`mandelbrot`'s run, `hamlet`'s and `fxp`'s compile and code); by geometric mean most
programs' code grows a little with loopification while the large ones shrink.

Allocation moves by more than 0.01% in two programs only: `fxp` 1,979,160 bytes less (-0.30%), `vliw` 120,336 less
(-0.10%). peek, imp-for, fib, tak, tailfib, even-odd, checksum: no change. Where loopification costs: `mandelbrot`'s
innermost loop is entered 32,768 x 32,768 times and runs a few rounds each; as a function each entry is a `CALLK` with
its arguments, `RESULT` and `RET`; as a JoinRec it is a `MOVE` for each argument and each carried value (its two
loop-invariant reals among them), and one more for the result into the continuation's parameter, while the rounds are
the same instructions either way (`--dump-code` of both, read). The interpreter counts each `MOVE`; the JIT makes most
of them register moves [read: not measured per instruction]. Timings: see *Result: time*.

**Result: Scheme and Prolog** (`raw/langs-off00.tsv`, `langs-on.tsv`) [counted]. No change in any count: rscheme and
rprolog compile a program unit by unit (`Pass.whole := false`, `lib/language/scheme/lower/scm_to_mid.sml:2717`,
`lib/language/prolog/lower/wam_to_mid.sml:5619`), so neither rule runs (no `loopify:` line in any compile log); the hint
takes 18 bytes off each Scheme `.rbc` and 54 off each Prolog one.

**Result: time** [timed, load 9 to 17, recorded per program; indications] (`raw/prog-time.txt`, tier-2 JIT unless said).
`hash_big` (the loop of `tests/perf/hash_mod.sml` 800 times): off00 226 ms, hint 242, on 204; interpreter 1,994, 2,041,
1,825. MLton's `mandelbrot`, whose count rose 9.9%: off00 32,026 ms, on 21,619, jrep 20,813 (load 15.6 to 12.5; off00's
five rounds run 32,026 to 39,980, on's 21,619 to 25,895: they do not overlap); `tsp` (count +0.22%): 11,373, 8,976,
8,908 (load 17.0 to 13.1; the rounds overlap); `fft` (count +9.40%): 15,181, 14,857, 17,764 (load 12.5 to 16.7; off00's
rounds run 15,181 to 25,628: noise); `hamlet` 1,206, 1,081, 1,143; `wc-scanStream` 476, 481, 460. Interpreter `fft`:
29,269, 31,179, 29,495 (load 11.7 to 8.7; rounds 29 to 46 s: noise). The compiler compiling itself, both switches off so
both do the same work (`raw/boot-time.txt`): built loopified 12,818 ms, built without 12,589 (load 16.4 to 12.3): no
difference to be seen. Why the JIT gains where the interpreter's count rises [inferred, not measured apart]: tier 2
compiles a known call (`CALLK`) as some 25 memory operations, writing the caller's homes back, copying the arguments and
pushing a frame (`docs/plans/jit.md:2347-2357`, "Unboxed arguments across known calls: not built"); a JoinRec's entry is
register moves.

**Result: correctness** [counted]. `scripts/check-tests.sh` (five test programs; -O0 and -O2; `RUNE_LINT=2 --lint`;
interpreter, `--checked --jit=all --jit-tier=2`, and the stack target with `--mid-roundtrip` under
`runevm-stack --checked`): 30 runs, every output the baseline's (`logs/check-tests.log`); with `RUNE_JOINREP=1` too
(`logs/check-tests-jrep.log`). `bin/rune-test --tier test-ir`: 171 of 171 pass, no dump changes (`logs/test-ir.log`).
`check-levels`: `levels/rt.*` 102 of 102, `levels/basis.*` 84 of 84, the perf programs' levels 22 of 22, and those 22
again with `RUNE_JOINREP=1` (`logs/levels-rt.log`, `levels-basis.log`, `levels-perf.log`, `levels-perf-jrep.log`). The
compiler builds itself with `--lint --mid-roundtrip` with the prototype on (`logs/build9.log`).

**Lines per part** [counted from the patch; the split of simplify.sml's 406 lines is an estimate]: the constructor,
MidLint, MidText, codec, canon and version 58; the walkers' arms in Shake, Lift, Workers and Uncurry, Refs, Expand,
Results, Fault 58 (each site is a non-exhaustive match until it has its arm; added lines naming `JoinRec`, by file:
`mid.sml` 9, `shake.sml` 2, `lift.sml` 7, `workers.sml` 9, `refs.sml` 8, `expand.sml` 10, `results.sml` 8, `fault.sml`
2, `lower.sml` 7, `simplify.sml` 46, `midlint.sml` 4, `midtext.sml` 3, `midcodec.sml` 3, `midcanon.sml` 2,
`lowshapes.sml` 1, `tools/codecs/compiler.sml` 1: 16 files); Simplify's arms about 50, rule A and the guards about 230,
rule B about 125; Lower 134; LowShapes 42; the Regs hint 55. A group of mutually recursive joins in one node would add a
list to each of the 70-odd arms, roughly half again [estimate]; a `rec` flag on `Join` would touch the same sites, with
no match left non-exhaustive to find them [estimate].

**What broke** (and, where the prototype mends it, how):

1. *LowShapes rejected the compiler's own code once a loop sat in the middle of a function.* It resets a loop head's
   facts to nothing (`backend/lowshapes.sml:704`, and ignores the head's parameters' tags, `:646`), so a `Field` in the
   loop of a variable whose tag was tested before the loop fails its lint ("function f4006 (SigMatch.one), b63: a Field
   of constructor 1 of v5, where no test of its tag comes first", `logs/build2.log`, `build3.log`). In the baseline a
   loop head is a function's entry, where nothing is known, so the reset loses nothing [inferred]. Mended (42 lines): a
   head keeps what held on the ways in from before it, and a parameter every jump back passes on as it is keeps its
   forward arguments' tags. Reproducer: the prototype's build without the `lowshapes.sml` hunk.
2. *A join point's parameters have no representation.* Lower gives a function's loop head its parameters' types'
   representations (`backend/lower.sml:449`) but a `Join`'s parameters none (`:964`), so Regs never gives such a
   parameter the register of a value of a known representation (registers are shared within one representation,
   `regs.sml:155-176`), and every jump to it is a `MOVE` per argument. For JoinRec heads this cost `hash_mod` 9.3% more
   instructions (`raw/build6/perf-off0-registers.tsv` against `perf-on01-registers.tsv`); mended for JoinRec. For `Join`
   it is the baseline's own cost: *jonly* above, -0.76% over MLton's set and -1.17% of the compiler's bytes, at no
   compile cost, by one `setRep` in `joinOf` (five lines with its switch) [counted].
3. *Regs takes the lowest free register* (`regs.sml:163-176`), with no regard for the parameter a value is passed to, so
   the baseline's `go` in `hash_mod` moves two values each round. The hint takes one of them; it costs 0.95% of the
   bootstrap compile as built (`IntTable` and list scans per value) for -0.04% over MLton's set [counted].
4. *Loopification before specialisation undoes performance.md's M8* (`docs/plans/performance.md:2311`, its result at
   `:2381`). `peek`'s `Main.loop` is called once and passes its closures on unchanged; put in place as a JoinRec before
   Simplify specialises it on them (`simplify.sml:907-910,2203-2206`), they stay unknown: 1,280,001,224 bytes and
   80,000,062 objects instead of 1,128 and 58, 3.3% more instructions (`raw/mlton-static1.tsv`,
   `RUNE_LOOPIFY_STATIC=1`). The static guard leaves 63 loops of the bootstrap to specialisation.
5. *Stale inline entries copy loops.* `inlinable` takes a small function before Simplify (`simplify.sml:2147-2154`) and
   again only if it is still small after (`:2196-2202`); one that grew keeps its old body, which calls the loop that was
   put in it, so the loop is kept beside its copy: without the small-function guard the compiler's output is 2.96%
   larger and its compile 5.6% longer than the baseline's, 4.26% and 3.49% more than the prototype's with the guard
   (`raw/boot-small1.txt`, `boot-on.txt`). The same staleness holds for a function a once called callee was put in, in
   the baseline [inferred, not measured].
6. *A loop put in a top-level definition ran slower under the JIT in build6.* `tests/short2.sml` (a loop put in
   `<toplevel>`) against `short3.sml` (the same loop in a function): 0.565 s against 0.341 in build6, without the
   JoinRec head's representations [timed; raw not kept]; with the final prototype `short2` off00 214 ms, on 243, top1
   (guard off) 233, and `short3` 254, 226, 239 (load 8.8 to 8.9, `raw/prog-time.txt`): within noise, so the slowdown was
   the missing representations [inferred], and the guard can probably go. It leaves 1 loop of the bootstrap.
7. *A join parameter loses results in globals.* Results returns a datatype in globals only from a call
   (`backend/results.sml:215-290`; Lower's `Sum` virtuals come from calls only, `lower.sml:703-714`); `wc-input1`'s
   `input1` put in place as a JoinRec gives its `SOME` to a join's parameter, which is made: 3,000,000 objects and 48 MB
   more (`raw/mlton-sum1.tsv`, `RUNE_LOOPIFY_SUM=1`, against `mlton-on.tsv`). The datatype guard leaves 55 loops of the
   bootstrap.
8. *Neither rule runs for rscheme or rprolog* (above), so a pass at Simplify over whole programs is SML's (and rhc's)
   alone.

**What it means.**

- *D3*: a single-label `JoinRec` with the carried variables as head parameters works through every pass, both targets
  and the JIT's tiers, and keeps Regs' and Stack's invariant; no pass needed general loop liveness [counted: the checks
  above]. It needs with it LowShapes' loop heads (1) and the head's representations (2). Its cost is a `MOVE` per
  carried value at each entry, which is what made `mandelbrot` and `fft` 9-10% more instructions in the interpreter
  [counted; the cause read in `mandelbrot`'s code, inferred for `fft`]. A group form would be needed only for mutual
  recursion with two entries, which neither rule produces (rule B found one loop in all1 and none in on); a `rec` flag
  on `Join` would cost every walker that scopes a label a test where `JoinRec` costs an arm (the 58 lines of walkers)
  [inferred]. Recommendation: `JoinRec`, block parameters. The strongest argument against: general loop liveness (a
  value live at a loop head lives to the loop's last block) would not carry invariants through every iteration's moves,
  and is what loop-invariant code motion would need anyway; it is a change to two linear scans, not to Mid, and could
  follow.
- *Proposed beside D3*: a `Join`'s parameters with representations (`RUNE_JOINREP=1`, one `setRep` in the prototype's
  `joinOf`, five lines with its switch). Alone (jonly) it gives MLton's set -0.76% instructions (geometric mean) and the
  compiler's output -1.17% bytes for no compile time; on top of the rest, a compiler built with it does the same work in
  1.5% fewer instructions (`raw/boot-jrep-st4.txt` against `boot-jrep.txt`) [counted]. It is independent of JoinRec and
  the cheapest gain E3 found.
- *D4*: rules A and B as prototyped give the compiler's output -1.24% bytes and MLton's set +0.85% instructions
  (geometric mean; with Join representations -0.04%; code bytes -0.20% in sum, +0.05% by geometric mean) for +2.07% of
  compile instructions (MLton's compiles +1.62% by geometric mean, +2.16% in sum), and nothing for Scheme and Prolog
  [counted]. By the JIT's time, which decides, it wins where it puts a loop in its caller: `mandelbrot` -32.5% in rounds
  that do not overlap, `tsp` -21% best of five in rounds that do (an indication), nothing slower beyond noise [timed,
  load 12 to 17]. The compiler itself runs no faster [counted, timed]. Rule B, a small Fluet-Weeks, found 52
  non-recursive joins and no loop for 23.1 million instructions: not worth its cost as built; the Regs hint gave -0.04%
  for +0.95% of compile: not worth it as built either. GHC's rule before Lift (D4 E) would take only the tail-called
  loops (E2: 197+17 recursive joins in the bootstrap) and is the only one that reaches rscheme and rprolog (E2: 23+8 in
  Scheme's library and kernels, 20 in Prolog's runtime). Recommendation: rule A only (D4 B), at -O1 and up, with its
  guards (the definition guard can probably go), the JoinRec head's representations and LowShapes' loop heads; rule B
  and the hint left out. Rule A without rule B and the hint was not measured on the benchmarks or timed: the figures
  above are of rules A and B together, and rule A's own compile cost is inferred from the bootstrap. The strongest
  argument against: the gain in time is the price of the JIT's known call (`docs/plans/jit.md:2347-2357`), and building
  "unboxed arguments across known calls" would give it to every known call, not just to loops called once, without 2% of
  compile and five guards, four of them found by a regression and the `ref` guard by design [inferred].
- *D5*: what replaced "the same bytes" here and held: (a) a switch that gives the baseline's bytes on every workload and
  on the compiler itself, for the landing commit; (b) the bootstrap fixpoint, as stage 3 = stage 4 of the @boot compile
  (the `make` build of `bin/rune.rbc` uses other options than @boot, so its stage 2 is not byte-comparable); (c)
  `check-levels` and `test-ir` green; (d) no `tests/perf` budget exceeded. "Budgets that only fall" passes; "counts that
  only fall" would not (`dispatch_wide` +0.27%, MLton's `mandelbrot` +9.9%, which has no instruction budget), and would
  have refused the change that made `mandelbrot` a third faster under the JIT: interpreter counts are the gate against
  regressions, not the measure of a change that moves work between calls and jumps; such a change needs JIT timings too.
  Levels: the rules need Simplify's inline part and whole programs, so -O1 and up on SML; LowShapes, the representations
  and Lower's JoinRec are at every level.

**What would have flipped it.** A fixpoint or check-levels failure (none); the switch-off bytes differing (none); a JIT
slowdown on the loops the counts penalise (the opposite: `mandelbrot` and `tsp` ran faster); rscheme or rprolog
compiling whole programs (they do not); the compiler running faster loopified (it does not, by count or time); the JIT's
known calls costing what a jump costs (they do not: `jit.md:2347-2357`).

**Not established.** The stack target's counts (only its outputs were checked); rhc's programs (not run); timings beyond
indications (load 9 to 17 throughout); that the JIT's gain comes from `CALLK` (inferred from `jit.md`, not measured
apart); GHC's rule before Lift and a full dominator contification (not prototyped); whether `Join` representations are
safe everywhere (the MLton set, the perf programs, the five tests, the perf programs' levels and the bootstrap fixpoint
agree; `levels/rt.*` and `levels/basis.*` not run with it); the cost of the prototype's switch reading (31 MB of
allocation in the bootstrap compile, inferred to be `getEnv`, not measured apart).

### E4. Multi-value returns

**Question.** What would returning several values from a known call save, SML first, beside today's results in globals,
and what would it cost to build? Where would it sit in Mid, and do rscheme's `MultiVal` and `errFlag`, and rprolog's
wish for cross-unit returns, need it or only front-end changes? **Settles:** D6, and the D10 items of rscheme and
rprolog that point at D6.

**Asked before.** This is haskell98's D9, built and measured as M30 on branch `hs-a-m30` (its first commit `7a2079f224`:
35 files, +770/-84): Mid's `Values` and `Lets`, a pass `values` that makes a worker returning the fields and a wrapper
that rebuilds the tuple, Low's `RetVal` and `ReturnN`, the register instructions `RETN` and `RETV` and their JIT
emitters. The owner took A on 2026-11-10 (`docs/plans/language/haskell98.md:5732`; M30 at `:93`) on these figures
(`~/.cache/claude-rune-drafts/haskell98/impl/a/m30/summary.txt`): on the compiler compiling itself, values with results
on gained nothing (-0.03% at tier 2, bytes 0.00%); values instead of results won back only 0.64% of the 4.63% of bytes
results saves; rhc's shapes had no candidate. `prolog.md:621` asks for it again ("revisiting haskell98 D9/M30"); the
brief's rscheme item 3 asks for it too, without naming M30. [read] E4 adds what M30 did not measure: the transport alone
(results' own choice of functions, tuples and datatypes of several constructors, moved from globals to registers), the
split of results' saving into tuples and datatypes, a wider choice, and the front ends' cases.

**How.** Agent M, tree `.worktrees/mp-m`. Workloads, each through `scripts/run1.sh` (README.md has every command):
tests/perf's 15 programs that need no network; 26 of the MLton benchmarks of `tests/perf/mlton-bench.txt` at their N,
prepared as the harness does (`scripts/prep-mlton.sh`; 27 tried: fxp needs generated input, pidigits does not compile as
prepared; seven loops of arithmetic were left out for time, `even-odd` run at the pin only); and the bootstrap as a
workload: `bin/rune.rbc` compiled with each variant's flags, then compiling the compiler's 147 files
(`scripts/plan-files.sh rune.plan`) with no store (`scripts/boot1.sh`), its output compared byte for byte with the
default's. Counts are `runevm --jit=off --count` (instructions, bytes and objects allocated: deterministic); tier 2 is
`perf stat -e instructions:u` of `--jit=all --jit-tier=2` (`scripts/tier2.sh`, as M30 measured it), pinned with
`taskset`, on the bootstrap and the nine benchmarks where results acts, with `fft`, which the experiment was asked to
measure. The variants (`scripts/variants.sh`): W the default (-O2, or -O1 for the bootstrap, as `bin/rune.rbc` is built:
results on); X every optional pass of the level but `results` (`--passes`); U `--units` (results cannot run:
`lib/compiler/driver/midpipeline.sml:77`); P the prototype; Q the prototype with a wider choice; T and S the prototype
on tuples alone and on datatypes alone; WT and WS results on tuples alone and on datatypes alone.

The prototype (`multiret.patch`: 246 lines added and 23 removed by hand, in 10 files; `multiret-full.patch` with what
`make isa` generates) keeps Results' analysis (`lib/compiler/backend/results.sml`) and changes only how the values
travel:
- Low gains `Extra i`, the i-th value of the known call just before, and `ReturnN` of a list (`low.sml`); Lower makes
  them where results would set and read globals (`slotParts`, the datatype call's `Let`, `returnSum`, `returnTuple`:
  `lower.sml:575-587,706-714,909-936,1000-1027`), including a nullary constructor's return and a tail call inside a
  handler; the datatype's globals are no longer set at the start.
- The register bytecode gains `RETN n s...` and `RESULTX d i` (`src/isa/regs.sml`). The interpreter's `RETN` writes the
  first value into the caller's `RESULT` register and each other into the register its `RESULTX` names, and passes over
  them, as `RET` passes over `RESULT` today (`docs/bytecode.md:581-584`); so `--count` counts `RETN` alone. It also
  leaves the values after the first in `vm->rets` (`runtime/vm.h`), where the JIT's `RESULTX` reads them, as M30's
  `RETV` did (22 lines of `runtime/register/jit/emit.c`).
- Regs emits them (`regs.sml`), LowLint checks that an `Extra` follows a `CallK` and a `ReturnN` has 2 to 16 values at
  depth 0 (`lowlint.sml`), the stack target refuses them (`stack.sml`). `multiret` and `multiret-wide` are parts of
  Lower that only `--passes` names (`midpipeline.sml`), whole programs on the register target only.
- `RUNE_E4_TUPLES=0` and `RUNE_E4_SUMS=0` leave tuples or datatypes out (of results too); `RUNE_E4_STATS=1` prints what
  Results found.

**Result: the bootstrap** [counted] (`raw/boot.tsv`; the compiler compiled with each variant's flags, then compiling the
compiler's 147 files on `runevm --jit=off --count`). On the prototype's tree, so the sources compiled include the patch:
W1 runs 0.23% more instructions than on the pin's sources (`raw/boot-pin.tsv`: 2,617,285,147), and X1 and U1 stand to W1
as they did there (-0.76% / +4.24% / +6.77% and +10.50% / +39.48% / +43.87%). Every variant's compiler produces W1's
output byte for byte. Instructions / bytes / objects:

| variant | | instructions | bytes | objects | against W1 | against X1 |
|---|---|---|---|---|---|---|
| W1 | results in globals (the default) | 2,623,287,542 | 3,282,542,672 | 123,745,097 | - | +0.77% / -4.09% / -6.37% |
| X1 | results off | 2,603,149,612 | 3,422,520,208 | 132,164,573 | -0.77% / +4.26% / +6.80% | - |
| U1 | `--units` | 2,898,480,010 | 4,577,382,832 | 177,999,269 | +10.49% / +39.45% / +43.84% | +11.35% / +33.74% / +34.68% |
| WT1 | results, tuples only | 2,604,226,370 | 3,408,019,472 | 131,587,248 | -0.73% / +3.82% / +6.34% | +0.04% / -0.42% / -0.44% |
| WS1 | results, datatypes only | 2,622,221,758 | 3,297,052,944 | 124,322,720 | -0.04% / +0.44% / +0.47% | +0.73% / -3.67% / -5.93% |
| P1 | prototype | 2,593,610,343 | 3,282,542,672 | 123,745,097 | -1.13% / 0.00% / 0.00% | -0.37% / -4.09% / -6.37% |
| Q1 | prototype, wider choice | 2,593,610,118 | 3,282,540,656 | 123,745,069 | -1.13% / -0.00% / -0.00% | -0.37% / -4.09% / -6.37% |
| T1 | prototype, tuples only | 2,601,448,105 | 3,408,014,704 | 131,587,099 | -0.83% / +3.82% / +6.34% | -0.07% / -0.42% / -0.44% |
| S1 | prototype, datatypes only | 2,595,311,850 | 3,297,048,176 | 124,322,571 | -1.07% / +0.44% / +0.47% | -0.30% / -3.67% / -5.93% |

- Results saves 139,977,536 bytes and 8,419,476 objects (X1 less W1). Datatypes are 125,467,264 bytes (89.6%) and
  7,841,853 objects (93.1%) of that (X1 less WS1); tuples 14,500,736 bytes and 577,325 objects (X1 less WT1).
- In this count, that saving costs instructions in globals: W1 runs 0.77% more than X1, nearly all of it the datatypes'
  (WS1 +0.73%). In registers the same choice saves them: P1 runs 0.37% fewer than X1 and 1.13% fewer than W1, and
  allocates exactly what W1 does. Tier 2 says otherwise (below).
- The wider choice finds 38 more functions with tuples (below) and changes nothing: 225 instructions, 2,016 bytes.
- `--units`, where neither results nor the prototype runs, costs 33.74% of bytes against results off: results' 4.26
  points are a small part of what units cost the compiler.
- The interpreter's count favours the prototype: `RETN` does the work of the `RESULT` and the `RESULTX`s after the call
  while it passes over them, as `RET` does a `RESULT`'s (`docs/bytecode.md:581-584`), so they are not counted, while W's
  reads of the globals are. Tier 2 counts both, and decides.

**Result: tier 2** [counted: `perf stat -e instructions:u` of `--jit=all --jit-tier=2`, the least of five runs, pinned;
`raw/tier2.tsv`; the five runs of one variant agree within 0.004% on the bootstrap]. The bootstrap, in two batches whose
W1 and P1 agree within 0.004%:

| bootstrap at tier 2 | instructions | against W1 | against X1 |
|---|---|---|---|
| W1 results in globals | 31,061,939,908 | - | -0.76% |
| X1 results off | 31,299,990,033 | +0.77% | - |
| WT1 results, tuples only | 30,970,402,668 | -0.29% | -1.05% |
| WS1 results, datatypes only | 31,361,479,076 | +0.96% | +0.20% |
| P1 prototype | 31,166,865,427 | +0.34% | -0.43% |
| T1 prototype, tuples only | 31,111,705,358 | +0.16% | -0.60% |
| S1 prototype, datatypes only | 31,313,810,207 | +0.81% | +0.04% |

- The prototype runs 0.34% more instructions than results in globals, where the interpreter counted 1.13% fewer.
- Results' tuples are its gain at tier 2 (1.05% against none); its datatypes cost (+0.20% against none).

The benchmarks where results changes the bytes by more than 0.5%, but `tensor` and `raytrace-realarray`, and `fft`,
which the experiment was asked to measure (P, Q against W; X against W for scale):

| workload | W | X against W | P against W | P against X | Q against W |
|---|---|---|---|---|---|
| raytrace | 9,448,717,042 | +0.80% | -1.71% | -2.49% | -1.71% |
| barnes-hut | 743,934,556 | +3.94% | -1.62% | -5.34% | -1.62% |
| nucleic | 1,814,594,411 | -2.27% | -1.59% | +0.69% | +6.55% |
| wc-scanStream | 1,602,655,059 | -1.29% | -1.13% | +0.17% | -1.13% |
| hamlet | 4,797,517,781 | +2.13% | -0.81% | -2.88% | -0.85% |
| vliw | 750,172,853 | +0.53% | -0.60% | -1.13% | -0.60% |
| simple | 888,394,435 | +0.14% | -0.03% | -0.16% | -0.03% |
| tsp | 37,263,994,305 | +0.00% | -0.00% | -0.00% | -0.00% |
| fft | 25,602,548,625 | +0.00% | -0.00% | -0.00% | -0.00% |

- On the six benchmarks where results acts most (raytrace, barnes-hut, nucleic, wc-scanStream, hamlet, vliw) the
  prototype runs 0.6% to 1.7% fewer instructions than results in globals; on simple and tsp it is level. On nucleic and
  wc-scanStream results in globals runs more than no results at all (as M30 found on nucleic-smlnj: +2.2%), and the
  prototype brings them back to about X's.
- The wider choice is the prototype's figure everywhere but nucleic, where it costs 6.55%.
- Cycles and wall time, taken beside, do not separate the variants [timed, load 17-21 on 16 CPUs]: on the bootstrap P1
  took 0.35% fewer cycles than W1 in the first batch, on raytrace 4.5% fewer, on nucleic 5.5% fewer.

Split into tuples and datatypes (`tier2.tsv`, the last batch; its W agrees with the first's within 0.01%):

| workload | W | WT against W | WS against W | T against WT | S against WS |
|---|---|---|---|---|---|
| bootstrap | 31,061,939,908 | -0.29% | +0.96% | +0.46% | -0.15% |
| raytrace | 9,448,788,432 | +0.01% | +0.79% | -1.71% | -0.00% |
| barnes-hut | 744,008,370 | -0.00% | +3.91% | -1.62% | -0.00% |
| nucleic | 1,814,594,497 | -0.00% | -2.27% | -1.59% | +0.00% |
| hamlet | 4,797,517,907 | -2.44% | +0.67% | -1.07% | -0.54% |
| wc-scanStream | 1,602,655,183 | -1.31% | +0.02% | -0.00% | -1.12% |
| vliw | 750,173,130 | +0.22% | +0.30% | -0.43% | -0.17% |

- Registers beat globals for tuples on every benchmark with tuples (T against WT: -0.4% to -1.7%) and lose on the
  bootstrap (+0.46%); they beat globals for datatypes everywhere datatypes are returned (S against WS: -0.15% to
  -1.12%).
- Results' datatypes, in globals, cost instructions at tier 2 where they act most: W runs 0.30% more than WT on the
  bootstrap, 2.50% more on hamlet, 1.32% more on wc-scanStream; they gain only on vliw (0.22%). They save bytes there
  (3.82% of the bootstrap's).


**Result: the benchmarks in the interpreter** [counted] (`raw/counts.tsv`, `raw/counts-pin.tsv`; -O2; `summary.txt`). Of
the 26 MLton benchmarks run (27 tried, and pidigits does not compile as prepared; fib, imp-for, mandelbrot, peek,
tailfib, tak and even-odd, loops of arithmetic, were left out for time, even-odd run at the pin only), results changes
the bytes by more than 0.5% on 12; on the 15 perf programs it saves at most 22,664 bytes (dispatch_wide). Of the 12,
tsp, simple and tensor (about 1%) and raytrace-realarray (raytrace's figures) are left out below; the rest:

| program | W2 instructions | W2 bytes | X2 against W2: ins / bytes / objects | U2 bytes against W2 | P2 ins against W2 | results' bytes from tuples / datatypes |
|---|---|---|---|---|---|---|
| raytrace | 1,268,948,286 | 290,849,304 | +1.52% / +82.64% / +62.51% | +89.50% | -3.62% | 100% / 0% |
| barnes-hut | 85,235,310 | 48,011,152 | +2.00% / +89.51% / +99.17% | +97.48% | -4.27% | 100% / 0% |
| nucleic | 210,986,751 | 194,113,904 | -2.59% / +13.96% / +17.64% | +16.93% | -4.00% | 100% / 0% |
| hamlet | 543,296,079 | 761,922,024 | -0.59% / +16.06% / +23.37% | +26.23% | -2.22% | 32% / 68% |
| vliw | 83,161,614 | 120,747,256 | -0.23% / +10.99% / +11.10% | +21.15% | -1.49% | 79% / 21% |
| wc-scanStream | 126,090,844 | 196,114,232 | +0.00% / +24.48% / +42.84% | +61.22% | -4.76% | 0% / 100% |
| wc-input1 | 135,066,063 | 196,091,104 | -2.22% / +24.48% / +42.83% | +85.70% | -4.44% | 0% / 100% |
| mlyacc | 215,450,466 | 224,969,496 | -0.11% / +1.89% / +2.43% | +16.29% | -0.27% | 44% / 56% |

- P2 and Q2 allocate exactly W2's bytes and objects on every program but nucleic (Q2: 0.63% fewer bytes); W2 and X2 on
  the prototype's compiler give the pin's figures on all 39 programs and variants run on both, so the patch moves
  nothing it is not asked to.
- On these benchmarks the shares are the other way round from the compiler's: raytrace, barnes-hut and nucleic are all
  tuples (vectors of reals), wc-scanStream and wc-input1 all datatypes.
- `--units` costs these programs little beyond results off (U2 against X2: +3.76% bytes on raytrace, +4.21% on
  barnes-hut, +2.61% on nucleic): for them the loss of results is most of what units cost. A program compiled by units
  is one unit that exports nothing a later unit calls, so a choice made per unit, for functions its unit does not
  export, would recover it [inferred; not built].

**Result: what known calls return and take apart** [counted] (`raw/stats.tsv`: `results.sml`'s `stats`, printed by every
compile under `RUNE_E4_STATS=1`; a call is a non-tail `let x = f args` of a function of the top level; "taken apart" is
results' own test: a tuple whose every use is a `Select`, a datatype whose every use asks its constructor or takes a
field, `ConTag`, `Decon` or `ptr_eq` with a nullary constructor, `lib/compiler/backend/results.sml:43-71`). The
bootstrap's compiler at -O1:
- Tuples: 564 functions return a tuple of two or more fields; their 1,181 calls take the result apart in 531 cases.
  Results takes 244 of the functions, with 512 calls (246 of them only take it apart, 266 need the tuple whole at most
  once on each way and rebuild it there) and 105 tail calls. The wider choice takes 282, with 592 calls (253, 326, and
  13 that need it whole more often).
- Datatypes: 3,426 functions return a datatype one of whose constructors has an argument (lists and options among them);
  their 11,988 calls take the result apart in 2,730 cases. Results takes 321 functions, with 640 calls and 269 tail
  calls.
- So 285 calls that only take a tuple apart are calls of functions results does not take, and the wider choice adds 7 of
  them: the rest call a function that escapes or has a return that is not a tuple made there. Which of the two was not
  counted.
- These are not E2's counts for the same compiler (998 non-tail calls of functions that return a tuple, 435 of them only
  taking it apart; 3,421 functions that return a datatype; results taking 320), and need not be: E4 uses results' own
  test and E2 the census's, and E4 compiled the prototype's sources [counted, both].
- Dynamically, what results' choice returns without allocating is the objects X1 allocates beyond W1: 8,419,476 on the
  bootstrap, 6.37% of X1's objects, 93.1% of them constructors of datatypes. On the benchmarks (X2 less W2): hamlet
  6,842,150 (18.94% of X2's), raytrace 6,010,189 (38.46%), wc-scanStream 3,000,746 (29.99%), barnes-hut 1,787,102
  (49.79%), nucleic 846,973 (14.99%).

**Where it would sit in Mid** [read; walker counts by grep, a lower bound]. Four shapes were asked about:
- *A list of result types* (`fundef`'s `result`): every maker of a `fundef` (Workers and Uncurry's workers, Simplify's
  specialised copies, Lift) and every reader of it (MidLint, Lower's result representation) learns it, and the codec of
  `fundef` changes. The heaviest, and nothing gains from it that the next two do not give.
- *`Return` of several atoms*: M30's `Values of atom list`, a step allowed only under `Return`. Cheap for the walkers
  over steps, most of which take atoms through `Mid.atomsOfRhs`, `mapRhs` and `foldAtomsOfRhs`
  (`lib/compiler/core/mid.sml:126-229`).
- *A `Let` binding several*: M30's `Lets of (var * ty) list * rhs * exp`, a new form of `exp`. At the pin 96 arms over
  `exp` in 14 files name `Mark` explicitly (Simplify 32, `workers.sml` with Uncurry 10, Expand 9, Results 8, `mid.sml`
  7, Lift 7, Refs 6, Lower 5, MidLint 3, Shake, MidText, MidCodec and `fault.sml` 2 each, MidCanon 1): each is a walker
  a new `exp` form must reach. M30 put its pass after Simplify, so only Shake, Results, Lower, MidLint, MidText,
  MidCodec, MidCanon and Fault had to learn the forms (35 files with its JIT and ISA).
- *Below Mid*, a constructed-product-result (CPR) decision made in Lower: Results is that already, for whole programs;
  this prototype changes its transport and nothing in Mid learns anything, and no codec moves.

What each pass would learn if the forms came before them (D6 B's "CPR worker/wrapper on direct calls"):
- **Workers**: a CPR split beside its parameter split (`workers.sml:1-23`): the worker returns `Values`, the wrapper
  makes the tuple from a `Lets`.
- **Simplify**: inlining the wrapper into each caller gives a `Lets` and a `Tuple` of its variables, whose `Select`s its
  known-constructor rule must cancel; inlining a function whose body returns `Values` at a non-tail `Let` must make a
  `Lets`; its size census and dead-code rules learn `Lets`. Its 32 arms are the largest share.
- **Results**: retired for tuples (its globals, `Slot`, `LowLint.results`); kept for datatypes unless `Values` also
  carries a constructor's tag and fields, which neither M30 nor GHC's CPR does for a type of several constructors.
- **Uncurry**: walkers only; a curried function's worker keeps the result it had.
- **MidText**: syntax for `values` and `lets`. **MidCodec**: two constructors, generated from
  `tools/codecs/compiler.sml` (`make codecs`), and `UnitMid.version` 5 to 6 (`lib/compiler/driver/unitmid.sml:22`);
  `UnitBasis.version` 25 to 26 (`unitbasis.sml:82`) only if `Ty` gains a form for the result.

**Scheme and Prolog** [read].
- *`MultiVal`.* `(values a b)` in direct style is a vector and a `MultiVal` constructor
  (`lib/language/scheme/lower/scm_to_mid.sml:1903-1909`); an unfused `call-with-values` makes a `k_cwv` closure that
  cases on `MultiVal`, reads the vector's length and calls the consumer through its closure (`:2132-2171`); ScmOpt's
  `fuseCWV` fuses only a literal zero-argument producer whose every tail is `values` or a single value, with any
  consumer (`lib/language/scheme/lower/scm_opt.sml:500-532`, `:550-576`). Nothing at Mid can return the values in
  registers until the front end knows, per procedure, that every return gives exactly n values and the consumer takes n;
  then a direct twin that returns a Mid tuple is enough, and results (or this prototype) would carry it. But rscheme
  compiles by units only (`Pass.whole := false`, `scm_to_mid.sml:2717`), where neither runs. The change is the front
  end's.
- *`errFlag`.* After each slow primitive call (`scm_to_mid.sml:803-842`) and each non-tail known call of a procedure
  that is not total (`:1813-1817`), the code calls `ScmSupport.rt_err_flag` through a closure: support is imported with
  `isFun = false` (`supportSym`, `:452-462`), so the poll is an unknown call that reads a ref. Its cost is the call,
  which agent U's `isFun = true` makes a `CALLK` and a direct read of the flag's ref makes a global read. Returning
  (value, flag) instead would make every fallible procedure return the flag on every path, through support code the
  front end does not compile. Front end only.
- *Prolog's wish* (`docs/plans/language/prolog.md:621`): `Semidet` direct twins returning `(bool, out1, ..., outk)` in
  registers across units. Today a twin returns its value and fails by raising `PlDirectFail`
  (`lib/language/prolog/lower/wam_to_mid.sml:888,4826`; the CPS wrapper from `:5162`), and outputs are bound through
  `Var` cells. A program that links the support layer compiles by `compileUnit` (`:5619`, `Pass.whole := false`;
  `compileWhole` refuses imports, `:5574`), so neither results nor this prototype reaches it. It would carry a success
  bit and k terms; it needs the front end's modes to make outputs results first, and then a convention in the unit's
  interface (Regs' `expectCall` and Link, `UnitFile.version` 4, `lib/compiler/backend/unitfile.sml:18`): only a Mid
  form, as M30's worker exported beside its wrapper, crosses units.

**Touch list for what was not built** [read; line counts are estimates from the prototype's].
- *The stack VM.* `src/isa/stack.sml`: `RETN n` (pops n; the first returned as `RET` does, the others into `vm->rets`)
  and `RESULTX i` (pushes `vm->rets[i]`), about 30 lines beside `RET` (`src/isa/stack.sml:157`); `CALLK` keeps its
  effect of one value (`:244`). `make isa` regenerates `runtime/stack/opcodes.def`, `opcodes.h`, `interp_cases.h`,
  `interp_labels.h`, `ops.h`, `lib/compiler/backend/opcodes.sml` and `runtime/isa.h`, whose stack fingerprint moves, so
  every stack `.rbc` and runeopt's output is rebuilt. `lib/compiler/backend/stack.sml`: `Extra` as `RESULTX` and a
  store, which the tree scheduler must keep right after its `CALLK` (`:261`), `ReturnN` as loads and `RETN` beside
  `Return` (`:412`), about 20 lines; `src/opt/rbccheck.sml`'s depth check learns `RETN`'s pops, about 5. The prototype
  refuses both in `stack.sml` and Lower takes globals on the stack target.
- *runeopt* (`src/opt/x64.sml`, an AOT compiler of stack bytecode): `RETN` as `RET` (`:781-804`) plus a store of each
  further value into the VM's `rets`, `RESULTX` as a load into the operand's home, about 40 lines, and `docs/native.md`.
- *The JIT*: built (M30's way: `runtime/register/jit/emit.c`, 22 lines, and `vm->rets`, `runtime/vm.h`). Values in
  machine registers instead would change the return landing (`jit_h_return`, `runtime/register/jit/compile.c:347-355`;
  `ms_emit_ret_tramp`, `runtime/register/jit/masm.c:2041`; `RETURN_LANDING`, `runtime/register/interp.c:118`); not
  tried.
- *Units and the codecs.* Nothing, as long as the choice stays whole-program: Lower decides from every call, and no
  convention crosses a unit. A cross-unit form needs the callee's count in the unit's interface: `UnitFile` records what
  a unit's code expects of the units before it (`Regs.expectCall`, `lib/compiler/backend/regs.sml:59`; the link checks
  it), so a function returning n values is a new field there, `UnitFile.version` 4 to 5
  (`lib/compiler/backend/unitfile.sml:18`); a Mid form (M30's) is also `UnitMid.version` 5 to 6
  (`lib/compiler/driver/unitmid.sml:22`, codecs generated by `tools/codecs/compiler.sml`), and `UnitBasis.version` 25 to
  26 (`lib/compiler/driver/unitbasis.sml:82`) if `Ty` gains a form for the result.

**What broke** [counted, read]. No wrong output: the compiler of every variant produces W1's output byte for byte
(`boot.tsv`); every program that prints (the 15 perf programs, and hamlet, smith-normal-form, tensor and tyan; the other
MLton benchmarks print nothing) prints W2's output under every variant, and P2 allocates exactly W2's bytes and objects
on every program (`summary.txt`); `smoke-1.txt` passes at `RUNE_LINT=2` on the interpreter, tier 1, tier 2 and five
mixed JIT modes. The build broke twice. The pin's bootstrap compiles `lib/compiler/backend/regs.sml` before `make isa`
has made `R.RESULTX` (`logs/build-isa.log`, `regs.sml:235:31`: "unbound variable or constructor: R.RESULTX"), so an
instruction new to Regs lands in two steps (the ISA and `make isa` first, then its first use), or with its generated
files in one commit, as M30 did. And a bracket of mine in `src/isa/regs.sml` (`logs/build-isa2.log`). pidigits does not
compile as `scripts/prep-mlton.sh` prepares it, in any variant (`IntInf.int` against `int` at its line 130), and is left
out.

**What it means for D6** [inferred from the figures above].
- Tier 2 on the bootstrap decides, and there the prototype loses: 0.34% more instructions than results in globals. It
  wins on six of the benchmarks where results acts, by 0.6% to 1.7%, and is level on simple and tsp. The interpreter's
  count, which favoured it everywhere, is no guide: it does not count what `RETN` passes over.
- The transport is better in registers for datatypes everywhere and for tuples everywhere but the compiler, whose tuples
  lose 0.46%. Why was not found (Not established); a transport that won there too would be worth having, but as a change
  to Lower and the register bytecode, not to Mid.
- The larger effect is results' own choice, not its transport. Its datatypes cost 0.30% at tier 2 on the bootstrap,
  2.50% on hamlet and 1.32% on wc-scanStream against its tuples alone, for 3.82% of the bootstrap's bytes. That is a
  question about Results (keep its datatypes, drop them, or choose fewer), cheaper to answer than any multi-value
  return, and not one the brief asks.
- What results saves in bytes is mostly datatypes, which a CPR worker/wrapper does not take: GHC's constructed product
  result is one constructor (two tags join to no CPR, `/home/ruud/reference/ghc/compiler/GHC/Types/Cpr.hs:55-64`),
  Flambda 2's reaper unboxes a value of a single source (`oxcaml/middle_end/flambda2/docs/reaper.md:46-49`, OxCaml at
  commit `5ebc700`), and M30's `values` took tuples and types of one constructor. So D6 B, "replaces
  results-in-globals", would give back most of results' bytes, as M30 measured (3.96% more on the compiler).
- The evidence therefore favours **D**: A (results in globals stays, no Mid form) with rscheme's and rprolog's fixes in
  their front ends, since their cases need no Mid form (Scheme and Prolog, above). B and C are the largest (M30: 35
  files, a form every walker of Mid learns) and neither M30 nor this experiment measured a gain from a Mid form on the
  compiler. The register transport alone (about 270 lines, no change to Mid or the codecs) is a measured option, not a
  recommended one: it trades 0.34% on the compiler for 0.6% to 1.7% on six of the benchmarks where results acts.
- This is the experiment's reading. The roadmap recommends E, the register transport, for a reason the experiment did
  not weigh: concurrent-runtime's D42 needs a home for results' values on each worker, and E is one, built once for both
  roadmaps (*Decisions*, D6).
- Prolog's cross-unit returns need B's Mid form or a convention in the unit's interface, with Prolog's own mode analysis
  first, measured on Prolog: this experiment does not settle them.

**What would have flipped it.** The bootstrap at tier 2 following the interpreter (P1 below W1): the register transport
as an addition to A, and a case for C's lower half. It did not (+0.34%), though the benchmarks did. Datatypes a small
part of results' saving: B as a replacement. They are 90% of its bytes. The wider choice beating results': a wider rule.
It gains nothing on the bootstrap and loses 6.55% on nucleic. A front end needing several values across units today: B.
Neither does (Prolog's wish waits on its modes).

**Not established.**
- Why tuples lose in registers at tier 2 on the bootstrap. Two differences from results in globals are candidates
  [inferred]: `RETN` carries every field where results sets only those some call reads (`needed`,
  `lib/compiler/backend/results.sml:127-130`, `lower.sml:1007`), and a tail call inside a handler takes every value back
  and returns it again where results leaves the globals as they are. Neither was measured apart.
- Why the wider choice loses on nucleic. `raw/nucleic-jit.txt`: 320 registers of type real with a home at tier 2 against
  P2's 90 and 18% more code; 69 of its 75 calls need the tuple whole and rebuild it [counted]. The cost is presumably
  that traffic [inferred].
- Values in machine registers (the JIT returning in `rax`, `rdx`, ...) were not tried; they change the JIT's return
  landing (`jit_h_return`, `runtime/register/jit/compile.c:347-355`; `ms_emit_ret_tramp`,
  `runtime/register/jit/masm.c:2041`; `RETURN_LANDING`, `runtime/register/interp.c:118`).
- How firm 0.34% is. The five runs of each compiler agree within 0.004%, and the second batch repeated the first's W1
  and P1, so the figure is the instructions these two compilers execute. But it compares two compilers of slightly
  different code, and the sign of such differences has moved before: M30 measured results costing the compiler 0.19% at
  tier 2 (N against A, haskell98's tree, compiling `rune.build`), where here it saves 0.77%; M30 warned that compilers
  built in units differ by up to 2% at tier 2.
- Wall time: cycles and seconds were taken under a load of 12 to 24 on a shared machine (`tier2.tsv`).
- Units: neither results nor the prototype runs there; a function a unit does not export could take the same choice. Not
  built.
- The tuples known calls take apart but results does not choose (285 of 531 calls on the bootstrap): whether the callee
  escapes or a return is not a tuple made there was not counted.

### E5. Immediates and unboxing: what they would buy, and what is the front ends' own

**Question.** How many bytes do constructors of one argument cost on SML, Scheme and Prolog workloads, by the kind of
the argument (char, word8, bool or enumeration, int, real, tuple, other)? Can `runtime/value.h` take sub-tagged
immediates, and at what price? How much of the brief's Scheme figures (sumfp, mbrot, wc, sum) is rscheme's own doing, as
two front-end prototypes measure it? Is there a sound form of Prolog's proposal (`docs/plans/language/prolog.md:619`):
`Var` as the `K_REF` itself, with `cp_gen` in the header's 16-bit `contag`? These settle D7 and the front-end part of
D10.

**How.** Agent U, tree `mp-u` at 5029347373 with `e5-census-and-rscheme.patch` (commands and files: `README.md`). Every
prototype is behind an environment variable; with none set the tree's compilers make byte-identical output to mp-base's
(`../E6/sml/perf-tak.{base,off}.*`; `scm/*.{base,off}.count` equal for all seven kernels) [counted].

- *The census.* `runtime/census/census.c` gains a table of every `K_CON` object of one field (16 bytes) by its contag,
  its argument's tag and bits, the register representation at the allocating site, and the pointee's kind, and by site
  (`## E5` in each `census/NAME.census.txt`). The census VM in summary mode ran the off build of: tests/perf's 15
  programs (net_echo left out); 23 chosen MLton benchmarks (`scripts/mlton-prep.sh`; the list in
  `E6/scripts/batch-mlton.sh`: those of 20 MB to 2 GB and some smaller, without the `-realarray` variants, `fxp` and the
  smallest loops; pidigits does not compile as prepared, *What broke*); the bootstrap (`bin/rune.rbc` on @boot); the
  seven r7rs kernels; ten Prolog workloads of `tests/pl/experiments`. Each census count equals the stock VM's count of
  the same run, but zern's (9 instructions, 24 bytes, one object apart) and the bootstrap's (a different output path;
  its runs vary by a few thousand instructions, `../E6/section.md`) [counted]. `scripts/analyze.py` puts each object in
  a class: *small* (a char, a nullary constructor or unit, which is what B could take with word8; or an int or word of
  at most 47 bits, C's; at a site whose register has that representation), *small_any* (the same values in polymorphic
  code), *int_big*, *real*, *tuple* (a pointer to an unflattened tuple), *ptr* (any other pointer).
  `scripts/scm-sites.py` names rscheme's by constructor, joining each site with its source line.
- *The prototypes* (rscheme only, `lib/language/scheme/lower/scm_to_mid.sml`). `RUNE_MP_FLO`: in `emitFixArith2` and
  `emitFixCmp2` (`scm_to_mid.sml:869-907`), two `Flo` operands go to `real_add`/`real_sub`/ `real_mul` and a
  `Con (tagFlo, ...)`, or to `real_lt`/... and `#t`/`#f`, inline; the slow path stays for the rest (`fx` operations keep
  fixnums only). `RUNE_MP_ISFUN`: support functions imported with `isFun = true` (`scm_to_mid.sml:458` passes `false`;
  rprolog passes `true`, `wam_to_mid.sml:3227`). Each kernel compiled at -O2 under off, flo, isfun and both, run once
  with `--jit=opt --count`, its output checked against `NAME.expected` (`scripts/scm-kernel.sh`,
  `scripts/batch-scm.sh`); all 28 runs print the expected output, and a compile of each kernel with both gates at
  `RUNE_LINT=2` gives no MidLint or LowLint message (`scm/NAME.both-lint2.log`, empty) [counted]. Tier-2 times:
  `scripts/scm-time.sh` (pinned, best of 5).
- *Reading*: `runtime/value.h`, the interpreter's and the JIT's tag operations, `Lower`'s representation choice, and
  rprolog's variables and choice points.

**Result: where the bytes of one-field constructors go** [counted] (`census-table.tsv`; % of the run's bytes)

| Workload | bytes | one-field CON | small: char, nullary, unit | small: int, word | small_any | real | tuple | ptr |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| bootstrap | 3,291,401,704 | 5.91% | 0.04% | 0.30% | 2.10% | 0.00% | 0.81% | 2.66% |
| 23 MLton benchmarks, summed | 4,405,117,512 | 5.68% | 0.06% | 0.57% | 0.00% | 0.08% | 3.66% | 1.29% |
| tests/perf, 15 programs, summed | 6,860,880 | 0.30% | 0.00% | 0.00% | 0.00% | 0.00% | 0.29% | 0.00% |
| MLton tyan | 301,235,864 | 10.57% | 0.02% | 6.30% | 0.00% | 0.00% | 0.11% | 4.14% |
| MLton raytrace | 290,849,304 | 3.63% | 0.82% | 1.31% | 0.00% | 1.23% | 0.02% | 0.02% |
| MLton hamlet | 761,922,024 | 19.45% | 0.00% | 0.01% | 0.00% | 0.00% | 18.87% | 0.57% |
| r7rs sum | 14,153,208 | 92.21% | 0.01% | 91.45% | 0.00% | 0.01% | 0.65% | 0.10% |
| r7rs puzzle | 314,977,472 | 23.94% | 0.00% | 23.89% | 0.00% | 0.00% | 0.03% | 0.01% |
| r7rs wc | 99,014,904 | 27.34% | 1.29% | 25.83% | 0.00% | 0.00% | 0.13% | 0.09% |
| r7rs gcbench | 533,766,344 | 19.94% | 0.44% | 16.92% | 0.00% | 0.18% | 0.14% | 2.27% |
| r7rs sumfp | 161,471,768 | 39.80% | 7.93% | 4.05% | 0.00% | 13.88% | 4.02% | 9.92% |
| r7rs mbrot | 207,823,424 | 35.87% | 2.66% | 7.66% | 0.00% | 12.74% | 5.43% | 7.39% |
| 10 Prolog workloads, summed | 1,689,262,688 | 13.87% | 0.00% | 0.16% | 5.59% | 0.00% | 2.09% | 6.02% |
| Prolog nrev | 28,752,424 | 12.70% | 0.00% | 0.18% | 0.00% | 0.00% | 0.03% | 12.49% |
| Prolog tak | 109,186,800 | 18.42% | 0.00% | 0.00% | 9.32% | 0.00% | 1.64% | 7.46% |

*small* is an upper bound on what sub-tagged immediates could take: it counts the site's knowledge, not the datatype's
declaration, and a constructor of a polymorphic datatype (`SOME n` where the code knows `n : int`) is never eligible,
since a datatype's representation is the same at every instance (`lib/compiler/backend/rep.sml:7-8`) [read]. By name:

- *SML.* The bootstrap's largest are `SOME` in polymorphic code: `IntTable.find`'s `SOME (!r)`
  (`lib/compiler/util/inttable.sml:68`) alone is 1.97% of its bytes (1.39% with a small int inside, 0.58% a pointer)
  (`census/bootstrap.census.txt`, site 406707). The MLton small share is three programs: tyan's 6.32% is
  `datatype field = F of int` (tyan.sml:136, a datatype of one constructor) at `P.plus` and `map`, ints, so C's or an
  unboxed single-constructor datatype's, not B's; its `M of int list` (tyan.sml:211) is another 3.18% under *ptr*;
  raytrace's 2.12% its interpreter's values (0.82% B's); mlyacc's 0.91%, ints. Every other benchmark is at most 0.16%.
  What B could take in SML is 0.04% of the bootstrap's bytes and 0.06% of the MLton set's. The SML lexer's
  `CHAR of char`, which a sub-tagged immediate would take, is not visible: the bootstrap's lexer sites are 0.06%
  (`Lexer.go`) and 0.09% (`Lexer.lexAlpha`, an `ID s`, a pointer). The large shares are *tuple*, `SOME (c, rest)` in
  polymorphic code (hamlet's `StringCvt.getc`, 102,993,024 bytes, 13.5%; vliw 11.61%; barnes-hut 6.66%), and *ptr*
  (logic's `REF r` and `SOME t`, 6.04%) [counted].
- *Scheme* (`scm-sites.txt`). sum: the generated code's `Fix` 90.51%. puzzle: `Fix` 23.71%. gcbench: `Fix` 13.85%,
  `SOME n` in `ScmPrims.asInt` (`scm_prims.sml:72`) 2.45%. wc: `Fix` 16.59%; `SOME c` in `char=?`'s `cmpChain`
  (`scm_prims.sml:462`) 3.60% and `SOME n` in `asInt` 2.81%; `Char` 2.63% (`scm_prims.sml:508`, 1.40%, and generated,
  1.23%); `Bool` 1.22%. nboyer: the `SOME` cells of `listToSml`'s tortoise and hare (`scm_val.sml:635-657`) 5.14%. sumfp
  and mbrot: the numeric tower's wrappers on the slow path (`RFlo`, `RFix`, `SOME`, `NumOk` at `scm_val.sml:586`,
  `scm_num.sml:430`, `scm_num.sml:708`, `scm_num.sml:867`) [counted].
- *Prolog* (`pl-con1.txt`; a constructor's name inferred from its tag, its argument's kind and its site). `Var` over its
  `ref` is 0.69-7.45% of the runs' bytes (nrev the most), `Bound` 0.59-5.02%, `Atom` (an `int`) 0.18-2.56%, `Int` (an
  `IntInf.int`) 0.00-2.80%, and the support layer's `AInt` (an `IntInf.int`,
  `lib/language/prolog/runtime/pl_arith.sml:7-10`) up to 3.26% (tak, `PlArith.eval`) [counted]. *small_any* is mostly
  these `IntInf.int`s, whose register is `ANY`; a datatype over `IntInf.int` cannot take a 47-bit payload, since the
  type has no range [read]. Most of these objects come from the support layer (`PlTerm.freshVar`, `PlTerm.bind`,
  `PlArith`), not from the code `wam_to_mid.sml` emits (`scripts/analyze.py census --sites pl-tak`) [counted].

**Result: the rscheme prototypes** [counted] (`scm-table.tsv`; against off, which equals base)

| Kernel | off instructions | off bytes | flo | isfun | both |
|---|---:|---:|---|---|---|
| sum | 10,580,208 | 14,153,208 | 0 | -0.01% instr | -0.01% instr |
| sumfp | 85,238,888 | 161,471,768 | -90.58% instr, -95.14% bytes | -1.41% instr | -90.58% instr, -95.14% bytes |
| mbrot | 106,438,813 | 207,823,424 | -87.14% instr, -90.36% bytes | -1.51% instr | -87.18% instr, -90.36% bytes |
| wc | 71,171,985 | 99,014,904 | 0 | -2.07% instr | -2.07% instr |
| nboyer | 3,624,521,799 | 1,631,782,744 | 0 | -5.41% instr | -5.41% instr |
| gcbench | 356,572,217 | 533,766,344 | -0.00% | -2.64% instr | -2.64% instr |
| puzzle | 217,128,875 | 314,977,472 | 0 | -3.02% instr | -3.02% instr |

isfun changes no byte; it turns each support call (every `errFlag` poll among them) from an unknown closure call into a
known one. After both, what is left of sumfp's bytes is its `Flo` results, 81.52% (6,400,736 bytes), and of mbrot's
`Flo` 55.60% and the loop counter's `Fix` 22.52% (`scm-sites.txt`, `census/scm-*-both.census.txt`): a real fills its
word (`value.h`, heap-layout's D3 C rotation) and no immediate scheme can take it, and `Fix` is D7 C's. The compile of
each kernel costs 3.25-3.57 billion instructions; flo adds 1.3-1.6% to it (more code at every `+` and `<`), isfun takes
0.4% off (`scm/NAME.VARIANT.ccount`) [counted].

Tier-2 wall times (`scm/time.txt`: `--jit=opt`, pinned to one CPU, best of 5, start-up included) [timed, load 17.5-17.7
on 16 CPUs]: sumfp 558.0 ms off, 287.9 flo, 246.2 both; mbrot 842.4, 361.2, 336.7. sum (147.8-200.4 ms) and wc
(576.1-643.2 ms) move by up to 36% between variants whose instruction counts differ by at most 2.1%: that is the noise
at this load, and those two are not ranked by time.

The brief's figures are those of `tests/scm/experiments/results_e5_e7.txt`, which is stale against mp-base for two of
the four: mbrot is 267,223,884 instructions and 432,252,640 bytes there (line 157) and 106,438,813 and 207,823,424 at
5029347373; sumfp 100,840,037 and 203,073,992 there (line 164), 85,238,888 and 161,471,768 here; sum and wc agree within
411 instructions and 1,936 bytes (lines 163, 166) [counted]. Against the figures of
`tests/scm/experiments/results_e5_e7.txt`, which the brief's bytes come from, the front end's two fixes leave sumfp at
8.0% of its instructions and 3.9% of its bytes, mbrot at 5.1% and 4.6%; against mp-base's, at 9.4%/4.9% and 12.8%/9.6%
[counted]. So most of what the brief reads as Mid's or the VM's cost on flonum code is rscheme's slow path: the argument
vector, the support call, the numeric tower's wrappers and the `errFlag` poll (`scm_to_mid.sml:803-842`). wc and sum are
not: wc's bytes are the generic primitive-call path (`loop$d0`'s argument vectors, `array_new` and `array_to_vector`,
8.66%, and other sites' as many again, 19.7% in all; `rt_prim_call`'s tuple, 6.12%; `ScmSupport.loop`'s list cells,
14.30%: `census/scm-wc.census.txt`, *alloc by site*) and the boxes of `Fix`, `Char`, `Bool` and `SOME`; sum's are `Fix`
[counted]. A `char=?` and `read-char` fast path would take the first group [estimate: a third of wc's bytes or more,
from those sites]; only D7 C takes the second.

**Result: sub-tagged immediates in `runtime/value.h`** [read; inferred where said]

- *No free bit pattern.* A word with bit 0 set is an immediate (`value.h:205`): an int, a char, a word or a nullary
  constructor as 2n+1 (`value.h:131-137`), and a real in heap-layout's D3 C rotation as well (`value.h:158-176`). Which
  it is the type says, not the bits; bits 1 and 2 of a pointer are reserved for heap-layout D4 C (`value.h:463-471`). A
  sub-tagged immediate must therefore be type-directed: the value of `C x` is the int `x * 2^16 + tag(C)`, known to be
  so from `C`'s datatype alone. The runtime, the collector (an immediate is not scanned) and `imm_eq`/`val_same_imm`
  (`value.h:282-293`, a comparison of words; the encoding is canonical) need nothing [inferred].
- *Payload.* An int is 63 bits (`value.h:127-128`), so the payload is 47 bits, signed: a char, a word8, a bool, an
  enumeration fit; an `int` does not, which is D7 C's range restriction [inferred].
- *Tags.* With every tag below 2^16 the tag of any immediate of the datatype is its int's low 16 bits, a nullary
  constructor's included (its int is its tag, `value.h:137`). Constructors with an argument are already held to 65,535
  (`TAG_BOXED_MAX`, `value.h:145`); nullary ones may reach 2^30-1 (`value.h:146`), so a datatype of more than 65,536
  constructors must keep today's layout [read].
- *The tag tests are where it costs.* A datatype whose constructors all carry an argument is `RPtr`
  (`lib/compiler/backend/lower.sml:278-283`), and tier 2 loads its tag from the header without testing the word
  (`runtime/register/jit/masm.c:1472-1477`); a nullary constructor is tested by comparing the whole word with `IMM(c)`
  (`masm.c:1505-1508`, `1522-1523`); the interpreter's `CONTAG` and `JUMPIFNOTTAG` give an immediate's whole value
  (`runtime/register/reg_cases.h:338`, `457`). A datatype with a carried immediate is therefore `RCon`, and Lower must
  test it with `CONTAG`, `int_andb 65535` and a compare rather than `JUMPIFNOTTAG`: one more instruction on every tag
  test of such a datatype, and no change to the VM, the JIT, runeopt or the image format (an image keeps an immediate's
  word as it is, `value.h:277-279`) [inferred]. The other way, `CONTAG` and `JUMPIFNOTTAG` masking every immediate,
  costs that instruction on every test of every datatype.
- *What else must know.* `Rep`/`Lower` (`CON` as `int_lsl`/`int_orb`, `DECON` as `int_asr`), `LowShapes` and `LowLint`,
  the REPL's printer, the unit codec (a layout changes), and the functor descriptors: a functor body compiled once takes
  a parameter datatype's layout from its argument (`open_layout`, pinned layouts, `lib/compiler/core/ty.sml:595-626`),
  so the immediate layout must be one of the descriptors' [read].
- *Who can use it.* Only a constructor whose declared argument type is monomorphic and small: SML's `CHAR of char` or
  `B of bool`; scm_val's `Bool`; not `'a option` at `char`; and not, without C, `Fix of int`, Prolog's `Atom of int`, or
  scm_val's `Char`, which is `Char of int` (`lib/language/scheme/runtime/scm_val.sml:57`), not of `char` as D7 B would
  need [read].

**Result: Prolog's `Var` as the `ref`, and `cp_gen` in its header** [read; counted where said] (`census/pl-cpgen.tsv`,
`pl-con1.txt`)

- *What a variable costs.* A fresh variable is three objects: `Con (tagVar, r)` (16 B), the `ref` (16 B) and
  `Unbound (id, gen, attrs)` (32 B) (`lib/language/prolog/lower/wam_to_mid.sml:966-974`;
  `lib/language/prolog/wam/pl_term.sml:172-178`); binding it adds `Bound t` (16 B). prolog.md:619's "16 B instead of 32
  B" is right for the first two and leaves out the third: the proposal takes 16 B of 64 [read]. The `Var` boxes are
  0.69-7.45% of the Prolog runs' bytes [counted].
- *The stamp does not fit in 16 bits.* `cp_gen` is an unbounded `int` that only grows (`pl_term.sml:157-159`;
  `rt_set_cp_gen` only bumps it, `lib/language/prolog/runtime/pl_support.sml:157-165`), and a binding is trailed if the
  variable's stamp is below it (or it has attributes, or a prompt is open) (`pl_term.sml:195`, `203`;
  `wam_to_mid.sml:1031-1049`). The ten workloads make from 6 (nrev) to 330,208 (queens_gt) choice points; zebra 256,446,
  tak 63,615 (`census/pl-cpgen.tsv`) [counted]. Kept mod 2^16 the stamp wraps, and a variable older than the newest
  choice point can compare as newer and go untrailed: unsound. Serial-number comparison fails the same way for a
  variable 32,768 choice points old. A stamp of choice-point depth is unsound with cut (after a cut, a new choice point
  can have an older variable's depth). A stamp that saturates at 65,535 is sound: past that point every binding is
  trailed, as zebra's already are (657,941 of 657,962) and 61.1% of queens_gt's [counted]. Resetting every live stamp is
  sound only with a walk of the heap: an rprolog hook in the collector [inferred].
- *The 16 bits are wanted twice.* If `Var` is the `ref` itself, a test of `term`'s tag must still find 12 on it: tier 2
  loads the tag of a datatype whose constructors all carry an argument from the header, with no kind test
  (`runtime/register/jit/masm.c:1472-1477`), and the interpreter's `CONTAG` and `JUMPIFNOTTAG` read it from a `K_CON`
  only (`runtime/register/reg_cases.h:339`, `458`). Either the `ref`'s contag holds `tagVar`, and `cp_gen` stays where
  it is, in `Unbound`; or it holds the stamp, and every tag test of `term` must test the kind first, in the interpreter,
  the JIT and runeopt [inferred]. The `id` (for the standard order) and the attributes keep the `Unbound` box either
  way.
- *The sound form* is the first: `Var` as the `ref`, with contag `tagVar`, and no stamp in the header. It saves the 16 B
  `Var` box per variable and an indirection on every dereference. It is a representation for one constructor whose
  argument is a `ref` (D7's ground, Rep and Lower), and needs `Con (tagVar, r)` to write the tag into a `ref` that
  `ref_new` made, which is safe only because no other constructor takes a `binding ref`
  (`lib/language/prolog/wam/pl_term_sig.sml:17-41`) [inferred].

**What broke.** No defect of Rune's was found by E5. pidigits does not compile as `scripts/mlton-prep.sh` prepares it
(`pidigits.sml:108-120` gives `display` an `int` by SML '97's default and calls it with an `IntInf.int`: an MLton-ism,
not Rune's), so it is left out. The first build of the tree failed on this agent's own edit in progress
(`simplify.sml:2451`, `size` shadowed by `Mid.size`), fixed before the second.

**What it means.**

- *D7.* The evidence favours **A** with the front-end fixes now. What B would take (a char, a word8, a nullary or unit
  argument) is 0.04% of the bootstrap's bytes, 0.06% of the MLton set's (raytrace 0.82%), nothing of tests/perf or of
  the Prolog runs, 1.29% of wc's, and of sumfp's 3.96% (its `Bool`s) before the Flo fix and 0.02% after; the rest of
  sumfp's 7.93% is `SOME` and `NumOk` of nullary values, polymorphic and so not B's (`scm-sites.txt`) [counted]. Even
  counting every int of at most 47 bits, which only C could take, the SML shares are 0.30% and 0.57%
  (`census-table.tsv`) [counted]. C (a 47-bit `Fix`) would take 90.51% of sum's bytes, 23.71% of puzzle's (the `Fix`
  boxes alone), 16.59% of wc's, 13.85% of gcbench's and 22.52% of mbrot's after the Flo fix: real, but rscheme's alone
  among the four front ends (Prolog's `Atom of int` is 0.18-2.56%; its `Int` and `AInt` carry an `IntInf.int`, which C
  cannot take), and needing a front end to vouch for a range SML cannot express. The SML costs the census does find are
  of other kinds, for ir-and-optimization: polymorphic constructors over tuples (`SOME (c, rest)`: 3.66% of the MLton
  set, 18.87% of hamlet), and single-constructor datatypes kept boxed (tyan, 9.5% of its bytes) [counted].
- *D10, rscheme.* Adopt the `Flo` fast path (sumfp -90.58% instructions, -95.14% bytes; mbrot -87.14%, -90.36%) and
  `isFun = true` imports (-1.41% to -5.41% instructions on six of the seven kernels, -0.01% on sum, no byte) [counted];
  then fast paths for `char=?` and the port primitives, and the support library's own allocations (`listToSml`'s `SOME`
  per step, the numeric tower's wrappers) [estimate].
- *D10, rprolog.* "Small terms per D7" would take only `Atom` (0.18-2.56%), and only under C [counted]. The `Var` box
  (0.69-7.45%) is a different change: `Var` as the `ref` itself, with `tagVar` in its header.
- *The Prolog stamp.* Refused, because the stamp wraps, and for a second reason: the header's 16 bits are needed for the
  tag once `Var` is the `ref`. A saturating stamp would be sound, but it has no home there [inferred].

**What would have flipped it.** B would have been favoured had small-argument constructors of monomorphic datatypes been
several per cent of the SML workloads' bytes; they are 0.04% and 0.06%, and under 1% in every program. C would have been
favoured for Rune as a whole had another front end than rscheme shown fixnum boxes of that size. Neither did.

**Not established.** Whether *small*'s sites are monomorphic datatypes was read for the largest sites only, so *small*
stays an upper bound for SML. The split between rscheme's and rprolog's support layers and their generated code was read
from site names for the largest sites only. How much a `char=?` and port fast path would take from wc was estimated from
the census, not built. Tier-2 times are indications under a load of about 17.6 on 16 CPUs. The cost of the extra
`int_andb` per tag test was not measured.

### E6. Effect summaries, CSE of pure steps, and the value restriction in MidLint

**Question.** Do per-function effect summaries pay when they are used to drop unused calls of pure, terminating
functions and to share dominated pure steps (`Select`, `Decon`, `ConTag`, the primitives that only compute or raise, tag
tests)? At what cost in compile time? And would a MidLint rule "a non-empty scheme binds a non-expansive step" hold over
everything the four front ends make, and which forms must it sanction? **Settles:** D8 and D9.

**How.** Agent U, tree `mp-u` at 5029347373 with `e6-cse-and-vr.patch` (as measured) and `e6-cse-and-vr.v2.patch` (the
same plus mask 16); commands and files in `README.md`. Nothing changes unless `RUNE_MP_CSE` or `RUNE_MP_VR` is set: with
neither, the tree compiles tak to the same bytes as mp-base's compiler (`sml/perf-tak.{base,off}.*`) and every r7rs
kernel to the same counts (`../E5/scm/*.{base,off}.count`) [counted].

- *The summaries* (`structure MpCse`, appended to `lib/compiler/core/simplify.sml`; run as the pass `mpcse` after
  `simplify`, `lib/compiler/driver/midpipeline.sml`). Every function of the program, global or local, gets three facts
  from its own body: *cse* (no unknown call; only primitives whose effects are `[]` or `[Raises]` in
  `src/isa/prims.sml`, and the casts; no `NewExn`, no `SetGlobal`), *drop* (no `Raise`, only removable primitives that
  do not raise, no `SetGlobal`, no unknown call) and *term* (no recursion, no unknown call). *cse* and *drop* are
  greatest fixpoints over the call graph (a recursive group is pure where nothing in it is not), *term* the least.
  `ref_new` and `thunk_make` count as effects, an immutable `Tuple` or `Con` does not: mutability on allocations, as the
  others mark it. Joins never loop (`lib/compiler/core/mid.sml:7-10`), so *term* needs only the call graph [read].
- *The rewrite.* A walk with an environment from a step's key (its constructor, its atoms with their type arguments, a
  primitive's result type) to the variable that holds it. The environment flows down a `Let`'s body only, so a step is
  reused only where an earlier one dominates it; a function's body starts empty. `RUNE_MP_CSE` is a mask: 1 shares
  `Select`, `Decon`, `ConTag`, `ExnCon`, `ExnArg` and the primitives above; 2 shares calls of *cse* functions (not in a
  `Do`, whose `SetGlobal`s may change what a call reads); 4 drops an unused call of a function that is *drop* and
  *term*; 8 shares `Tuple` and `Con` (measured, not proposed: `Runtime.same`, `ptr_eq` at `lib/basis/runtime.sml:120`,
  tells two of them apart); 16 (v2 only) knows, in the arm of a `Case` on a variable, its tag, and in the branch of an
  `If` on it, its bool, and resolves a nested `Case`, `If` or `ConTag` on it.
- *Workloads* (counts are the same on every engine, `docs/testing.md:3152-3165`): tests/perf's 15 programs and 23 MLton
  benchmarks (`scripts/sml-run.sh`, `scripts/batch-perf.sh`, `scripts/batch-mlton.sh`; the compile with `RUNE_CACHE=`
  empty and `--pass-stats=count`); the bootstrap (`scripts/boot.sh`: the compiler compiled as `bin/rune.rbc` is, under
  each mask, then that compiler compiling @boot); the seven r7rs kernels (E5's `scm-kernel.sh`); ten Prolog workloads of
  `tests/pl/experiments` (`scripts/pl-run.sh`). Every output was compared with off's (a hash of the output; the r7rs
  kernels against their `.expected`; the bootstrap's compiled output).
- *The lint* (`lib/compiler/core/midlint.sml`): where `RUNE_MP_VR` is set, MidLint reports on stderr, without failing,
  every `Let` and every `Val` whose scheme abstracts over type variables and whose step is not a value (`App`, `Prim`,
  `NewExn`, `SetGlobal`; for a `Val`, the first such step of its expression or a `Join`, `If`, `Case`, `Handle` or
  `Raise` in it), with the stage it ran after. Run at `RUNE_LINT=2` (after every pass) over tests/lang's 419 programs,
  tests/hs/lang's 599 (rhc), all 20 r7rs kernels, the ten Prolog workloads and the bootstrap (`scripts/vr-lang.sh`,
  `vr-hs.sh`, `vr-scm-pl.sh`, `boot.sh vr`; `vr-summary.txt`). `vr-hs.sh` ran rhc in its default language, 2010
  (`src/rhc/main.sml:513-527`), which refused the 253 programs that import Haskell 98's library modules (`List`, `IO`,
  `Char`, ...); `vr-hs98.sh` compiled those again as the runner's 98 suite does, with `RHC_LANGUAGE=haskell98`, and all
  253 compiled (`vr/hs98.log`).

**Result: what the CSE takes** [counted] (`totals.tsv`, `summary.tsv`, `boot/`; against off)

| Workload | run instructions, mask 1 | mask 7 | bytes, mask 7 | compile instructions, mask 1 | mask 7 |
|---|---:|---:|---:|---:|---:|
| the compiler (run: compiling @boot; compile: its own build, Basis included) | -0.478% | -0.543% | -184,816 (-0.006%) | +2.589% | +4.010% |
| 23 MLton benchmarks, summed | -0.870% | -0.962% | -1,949,472 (-0.044%) | +1.661% | +2.565% |
| tests/perf, 15 programs | -0.035% | -0.035% | 0 | +1.455% | +1.980% |
| r7rs kernels, 7 | -0.043% | -0.043% | 0 | +1.630% | +2.342% |
| Prolog, 10 workloads | 0 | 0 | 0 | +1.986% | +3.190% |

Every output is the same as off's: tests/perf's, the r7rs kernels', the bootstrap's (the three compilers compile @boot
to byte-identical output, `boot/run-*.sha`), the ten Prolog workloads' [counted]. That is a strong check for the
bootstrap and a weak one for MLton, where 19 of the 23 programs print nothing (`sml/mlton-*.off.outsha`) [counted].

- *Where it pays* (mask 7): MLton simple -14.17% (1,295 `Select`s shared), tyan -5.95%, ratio-regions -3.21% (75
  `Decon`s, 85 primitives), fft -2.32% (31 primitives), vliw -2.05%, ray -1.87%, tensor -1.63%, smith-normal-form
  -1.10%; the other 15 under 1%, 7 of them under 0.01% (`summary.tsv`) [counted].
- *What it shares* (bootstrap, mask 7, static): 2,897 `Select`s, 344 `Decon`s, 0 `ConTag`s, 130 exception steps, 1,134
  primitives, 288 calls, 7 calls dropped (`boot/compile-cse7.stats`) [counted]. A tag test is not a step but a `Case`:
  `ToMid` turns `poly_eq (ConTag v, k)` into one (`lib/compiler/core/tomid.sml:121`), so a `ConTag` step is rare and
  mask 1 shares none anywhere [counted]; tag tests are mask 16's, below.
- *What the summaries add.* Of the bootstrap's 35,934 functions 10,767 are *cse*, 8,647 *drop*, 9,585 *term* [counted].
  Mask 2 and 4 on top of 1 take 0.065 points more on the bootstrap and 0.092 on MLton; dead calls are 7 in the bootstrap
  and none in any other workload: an unused call of a pure function rarely survives Simplify's inlining [counted; the
  reason inferred]. In the CPS front ends the summaries find almost nothing pure: 160 of the 10,827 functions of wc's
  linked program are *cse* (`scm/wc.cse7.stats`) and 73 of the 1,742 of queens's, where mask 7 shares nothing at all
  (`pl/pl-queens.cse7.stats`), since every procedure calls a continuation it is given [counted; the reason read]. Mask
  2's sharing of calls also shares what they allocate (MLton bytes -1,949,472 under mask 7, nucleic -1,728,000),
  observable by `Runtime.same` as mask 8's is [counted].
- *Mask 8, measured only.* Sharing `Tuple`s and `Con`s takes 1.02% of the r7rs kernels' bytes (puzzle -4.90%, gcbench
  -2.77%: a `Fix` boxed twice from one int) and 0.03% of the Prolog runs' (`totals.tsv`, rows cse15) [counted].
- *What it costs.* The prototype pass itself is 201,937,226 instructions of the bootstrap's compile under mask 7 (4.06%
  of off's 4,976,615,909, 26.5% of what `simplify` costs) and 130,184,605 under mask 1; later passes save 2.4 and 1.3
  million (`boot/compile-*.passes`) [counted]. It keys steps by strings and walks the program three times; a pass keyed
  by integers inside Simplify's own walk would cost a fraction of that [estimate].
- *Mask 16, tags known from a dominating arm* (v2; its own baseline, the v2 sources compiled without a mask, since @boot
  is then the v2 sources). On the bootstrap it resolves 107 `Case`s, `If`s and `ConTag`s (`boot/compile-v2-cse23.stats`)
  and mask 23 (16 + 7) takes 0.562% of the run's instructions against mask 7's 0.543% on the earlier sources, for +4.30%
  on the compile against +4.01% (`boot/run-v2-*.count`, `boot/compile-v2-*.count`); its compiler's output is
  byte-identical too (`boot/run-v2-*.sha`) [counted; the comparison across the two source trees inferred]. On the eleven
  MLton programs where mask 7 took 0.4% or more, and on tests/perf, mask 23 takes what mask 7 takes, but for nucleic
  (-0.93% against -0.78%) and smith-normal-form (-1.45% against -1.10%) (`summary.tsv`, rows v2cse23, against v2off)
  [counted]. Few are left because Simplify already does this for `Case`: in an arm of a `Case` on a variable it knows
  the variable's tag, and in the default the tags it has not (`tagFacts` and `knowing`,
  `lib/compiler/core/simplify.sml:229-237`; their use, `:1460-1477`), so a nested test of it is resolved before MpCse
  sees it [read]. The brief's "CSE of tag tests" is in that sense built.
- *Repeat runs.* The bootstrap's run is not exactly repeatable: run-v2-off twice gave 2,634,574,481 and 2,634,583,791
  instructions (`boot-chain-v2.log`), 9,310 apart, under 0.0004%: below every difference this section reports [counted].

**Result: the value restriction in MidLint** [counted] (`vr-summary.txt`, `boot/vr.txt`)

Every program compiles at `RUNE_LINT=2` and passes MidLint as it stands; the report found these binders [counted]:

| Front end, workloads | programs compiled | with findings | report lines | what they bind |
|---|---:|---:|---:|---|
| SML: the bootstrap (@boot) | 1 | 1 | 121 | `functor_cast` alone (105 `Val`s, 16 `Let`s; 113 after `mid`, 8 after `expand`) |
| SML: tests/lang | 419 of 419 | 91 | 4,282 | `functor_cast` (4,242); an open constructor applied (40 lines, two programs) |
| rscheme: the 20 r7rs kernels | 20 of 20 | 0 | 0 | |
| rprolog: 10 workloads | 10 of 10 | 0 | 0 | |
| rhc: tests/hs/lang | 599 of 599 (253 in 98 mode) | 599 | 40,700 | `thunk_make` (29,584); `unsafe_cast` to `susp` (11,116) |

A report line is one binder after one stage; a binder is counted once per stage it survives. Every rhc program has
findings because each carries the Prelude's class methods [inferred]; nearly all of rhc's survive every pass, as values
do (3,368 after `mid`, 3,350 after Simplify) [counted].

- *`functor_cast`*: a structure's slot cast back from `unit` at its own, polymorphic type
  (`lib/compiler/core/translate.sml:688-692`; `docs/ir.md:449-453`), a value by construction. In SML only.
- *An open constructor applied* (`mod.functor.functions_expand`, `mod.functor.functions_review` of tests/lang):
  `val eq = P.Eq size` in a functor body whose parameter leaves `'a prim`'s layout open is a value in SML, so `eq` is
  polymorphic. Translate makes the constructor a function of the layout's descriptor (`openFuns`,
  `translate.sml:838-880`: a chain of `poly_eq` tests on the descriptor, each making the `Con`, and `Match` past the
  last), and the binding is then `let eq : ['a] 'a prim = app con['a] size`: an `App` up to Workers, and, once Workers
  and Simplify have inlined `con`, a `Val` whose first step is the descriptor's `imm_eq` test, after Workers, Shake,
  Simplify, Refs and Uncurry. It is sound (the function makes an immutable constructor and can raise only an impossible
  `Match`) and no syntactic test can see it after inlining [read; inferred].
- *rhc's `thunk_make`*: a suspension of a polymorphic value, most of them class methods of function type
  (`lib/language/haskell/coretomid.sml:607`), and *rhc's `unsafe_cast`* of a value to its `susp`, the evaluated
  suspension (`coretomid.sml:613`) [read]. Both are values in Haskell's sense.

No finding is a binder that a value restriction exists to refuse (a `ref`, an array, a generative exception made at a
type variable) [counted: every line's step is one of the four above].

**What broke.** No CSE miscompilation was seen: every compared output is the same, and the bootstrap's is
byte-identical. The value-restriction report found no breach in any front end's output. The first build of the tree
failed on this agent's own edit in progress (`simplify.sml:2451`, `size` shadowed by `Mid.size`).

**What it means.**

- *D8.* The evidence for **B** is real but small: a CSE of dominated pure steps using the primitive lattice Rune has,
  inside Simplify, is simple to make sound (a dominator-scoped table; joins never loop) and takes 0.5% of the
  bootstrap's instructions and 0.9% of the MLton set's, up to 14% where a program reads the same field many times
  [counted]. Per-function summaries add little beyond that (0.065-0.092 points; dead calls nearly never), and sharing
  calls or allocations changes what `Runtime.same` sees [counted]. Against: 0.5% for a 2.6-4.0% compile cost as
  prototyped, and nothing for the CPS front ends (rscheme -0.04%, rprolog 0): the payoff on SML is real but small, and
  ir-and-optimization (D8 A) may want the summaries in another form [counted; the judgement inferred]. As prototyped,
  its compile cost is larger than its gain on the compiler's own run, which is what *Decisions* weighs: D8 A.
- *D9.* The evidence is for **B, at the front ends' boundary, with a list of four sanctioned forms**: `functor_cast`,
  rhc's `thunk_make`, rhc's `unsafe_cast` to `susp`, and Translate's open constructors (and D2's encoding, when it
  lands). The first two were known before E6; the last two it found [read]. Over everything the four front ends made,
  the rule finds nothing else, so it costs no program and guards the one place a breach could come from today [counted;
  inferred]. Two limits. An open constructor is an `App` of an ordinary function: the rule needs Translate to mark it (a
  primitive of its own, as `open_cast` is, or a flag on the function) or D8's summaries to vouch for `con` (no mutable
  allocation, no unknown call, no `NewExn`) [inferred]. And past `expand` the passes inline it into a computation, so a
  syntactic rule after every pass would refuse sound programs: run it after `mid` and `expand` only, or define
  "non-expansive" by D8 B's summaries (which would then have to sanction `thunk_make`, a mutable allocation, by name)
  [counted: the `imm_eq` lines after five passes; inferred]. Against B: in about 1,050 programs the rule found no
  breach, so the check it adds has caught no bug; its case is D2's encoding (A, or C's `Lambda` over an expression if
  that were chosen) and the front ends to come.

**What would have flipped it.** The CSE would have been dismissed outright had it taken under 0.1% on the bootstrap and
the MLton set, or broken an output; it took 0.5-1% and broke none, so it goes to ir-and-optimization with its figures
(D8 A). A summary-based B (calls, dead calls) would have been favoured had masks 2 and 4 added as much as mask 1; they
added a tenth of it. D9 B would have been refused had the rule needed sanctions for many forms, or found real breaches
only a semantic test could tell from sound ones; it needs four, all named, and found no breach. It would have been
favoured outright had a front end's output contained a real breach; none did.

**Not established.** Tier-2 times of the CSE'd programs (counts only). Whether MLton's silent programs compute the same
results (19 of 23 print nothing). Whether a pass inside Simplify's walk would cost what is estimated. The summaries' use
for anything but CSE and dead calls (code motion, a handler's removal) was not tried.

### E7. What the passes cost at the pin

**Question.** What does each stage of the compilers cost today, in instructions and bytes allocated, with lint off and
at level 2, so that every decision's *Compile time* test has a base to be measured against?

**How.** Agent C, tree `.worktrees/mp-c` at `5029347373`, no patch but for the census cost below: every other run used
the pristine binaries (`mp-c/pin/bin/`, a copy of mp-c's first build whose `rune.rbc`, `rhc.rbc`, `rscheme.rbc` and
`rprolog.rbc` are the same bytes as mp-base's). The bootstrap compiles the pin's own sources (`mp-c/pin/boot/`,
`git archive 5029347373`; the 147 files of `rune.plan`, as `tests/perf/bootstrap.budget` compiles them: default level,
whole program, `RUNE_CACHE=`). `--pass-stats=count` (`src/driver/options.sml:368`) gives each stage's instructions and
bytes and each check's, read from the VM's counters (`lib/compiler/util/pass.sml:66-79`); a stage's line leaves out the
check run on what it made (`lib/compiler/util/pass.sml:244-279`, the check after the line) but keeps the checks run
inside it: AstLint inside `elaborate` (`src/driver/main.sml:66-69`) and `simplify-def` inside `simplify`
(`lib/compiler/core/simplify.sml:2211-2218`). Each workload ran under `runevm --count` at `--lint=off` and `--lint=2`
(the bootstrap also at 0, the default: `lib/compiler/util/pass.sml:20-32`). Workloads besides the bootstrap: `hamlet`
(MLton's largest benchmark, -O2); rhc's two largest nofib programs that compile, `real_symalg` (the largest Mid) and
`real_parser` (the longest compile by E2's wall time; `real_symalg`'s is longer by count), Haskell 2010; rscheme's E7
unit graph compiled `--whole` (r7rs and r6rs) and `nboyer` with the snapshot; rprolog's E7 project `--whole`,
`e5_queens_clpfd` with the clpfd library and `e6_zebra` (all -O2). rscheme and rprolog ran in `pin/` (*What broke*).
Commands: `scripts/run_e7.py NAME LINT` (the bootstrap through `mem.sh 2`, the rest through `job.sh` with
`scripts/run_rest.sh`, `run_rest2.sh`, `run_rhc.sh`); raw stderr, command and load in `raw/NAME.LINT.{err,cmd,load}`;
the table `passes.tsv` (`scripts/parse_e7.py`), the Markdown below (`scripts/table_e7.py`). Counts are exact and repeat
within 0.0004% (E6) [counted]; the 1-minute load (17-29 on this shared machine) is in each `.load`, and no figure below
is a time.

**Result: the bootstrap.**

The compile runs 2,739.9M instructions at lint off, 2,754.3M at the default level 0 (the `results` check, 14.5M) and
5,849.5M at level 2 (+113.5%) [counted]. By part, at lint off: the front end (startup to translate) 889.6M (32.5%),
Mid's passes (mid to the second shake) 941.2M (34.4%), the back end (lower, registers, emit) 863.4M (31.5%) [counted].

| Stage | Instructions | Share | Bytes | Share |
|---|---:|---:|---:|---:|
| `index` | 93.4M | 3.4% | 53.5M | 1.6% |
| `lex` | 186.7M | 6.8% | 126.4M | 3.8% |
| `select` | 64.6M | 2.4% | 22.3M | 0.7% |
| `parse` | 124.1M | 4.5% | 99.2M | 3.0% |
| `elaborate` | 238.9M | 8.7% | 273.6M | 8.2% |
| `translate` | 181.4M | 6.6% | 128.3M | 3.9% |
| `mid` | 81.5M | 3.0% | 142.2M | 4.3% |
| `midcanon` | 65.0M | 2.4% | 76.2M | 2.3% |
| `expand` | 54.0M | 2.0% | 53.1M | 1.6% |
| `shake` | 25.6M | 0.9% | 42.0M | 1.3% |
| `lift` | 66.6M | 2.4% | 82.0M | 2.5% |
| `workers` | 67.2M | 2.5% | 86.9M | 2.6% |
| `simplify` | 464.7M | 17.0% | 674.7M | 20.3% |
| `refs` | 30.8M | 1.1% | 21.7M | 0.7% |
| `uncurry` | 54.9M | 2.0% | 63.2M | 1.9% |
| `shake` (second) | 30.8M | 1.1% | 40.7M | 1.2% |
| `lower` | 299.6M | 10.9% | 292.3M | 8.8% |
| `registers` | 488.7M | 17.8% | 893.9M | 26.9% |
| `emit` | 75.0M | 2.7% | 138.3M | 4.2% |
| whole process | 2,739.9M | 100% | 3,320.2M | 100% |

Registers is the largest stage by instructions and bytes, Simplify the second; together with Lower they are 45.7% of the
compile [counted]. Every other pass on Mid is under 3% (Lift 2.4%, Workers 2.5%, a Shake 0.9-1.1%, Refs 1.1%) [counted].

At level 2 each check, as a share of the compile at lint off [counted]:

| Check | Runs | Instructions | Of the compile at off |
|---|---:|---:|---:|
| `astlint` | 1 | 564.7M | 20.6% |
| `translate` (LambdaLint) | 1 | 227.9M | 8.3% |
| `mid` | 1 | 143.9M | 5.3% |
| `midcanon` | 1 | 97.2M | 3.5% |
| `expand` | 1 | 142.8M | 5.2% |
| `shake` | 2 | 282.2M | 10.3% |
| `lift` | 1 | 133.7M | 4.9% |
| `workers` | 1 | 157.6M | 5.8% |
| `simplify-def` | 7,668 | 247.1M | 9.0% |
| `simplify` | 1 | 229.6M | 8.4% |
| `refs` | 1 | 229.7M | 8.4% |
| `uncurry` | 1 | 230.2M | 8.4% |
| `results` | 1 | 14.5M | 0.5% |
| `lower` (LowLint) | 1 | 143.5M | 5.2% |
| `shapes` | 1 | 112.7M | 4.1% |
| `regverify` | 1 | 116.9M | 4.3% |
| MidLint, all of it | | 1,894.0M | 69.1% |

MidLint after the six optional passes (the two shakes, lift, workers, simplify, refs, uncurry) is 1,263.0M, 46.1% of the
compile at off; with `simplify-def` and the checks after `mid`, `midcanon` and `expand`, MidLint is 1,894.0M, 69.1%
[counted]. One run of MidLint on the program after Simplify costs about 230M instructions (8.4%), whichever pass made it
(simplify, refs, uncurry: 229.6M-230.2M) [counted]: it scales with the program, not the pass.

**What a census of Mid costs.** The census of E2 (three walks, Fluet and Weeks's dominators, Tarjan's components, GHC's
join fixpoint, the CSE walk) run at one stage of the bootstrap adds 187.2M instructions at `shake` and 213.6M at
`prelower` (6.8% and 7.8% of the compile), and 17.5k with it off (`raw/census-cost.*.err`, `scripts/census_cost.sh`, the
patched compiler at lint off) [counted]. It is the upper bound of an analysis that does all that E2 counts; each part
alone costs less [inferred].

**Result: the other workloads.** At lint off, by part, as shares of each compile [counted]:

| Workload | Instructions | Making Mid (`mid`) | Passes on Mid | Lower, Registers, Emit | Not in a named stage | Lint 2 | MidLint at 2 |
|---|---:|---:|---:|---:|---:|---:|---:|
| bootstrap | 2,739.9M | 3.0% | 31.4% | 31.5% | 1.7% | +113.5% | 69.1% |
| `hamlet` | 708.5M | 3.9% | 27.8% | 14.1% | 1.3% | +103.1% | 57.5% |
| rhc `real_symalg` | 578.4M | 38.2% | 16.8% | 13.2% | 2.2% | +76.2% | 58.8% |
| rhc `real_parser` | 426.8M | 43.1% | 14.8% | 11.8% | 1.9% | +68.6% | 50.0% |
| rscheme E7, r7rs | 3,523.6M | | 8.0% | 15.1% | 76.8% | +44.4% | 29.1% |
| rscheme E7, r6rs | 8,443.5M | | 11.6% | 20.8% | 67.5% | +60.3% | 40.5% |
| rscheme `nboyer` | 3,564.1M | | 8.2% | 15.5% | 76.2% | +45.3% | 29.7% |
| rprolog `queens_clpfd` | 1,634.5M | | 18.2% | 32.2% | 49.6% | +96.6% | 48.7% |
| rprolog E7 | 935.8M | | 15.5% | 23.7% | 60.8% | +90.0% | 45.8% |
| rprolog `zebra` | 767.2M | | 13.6% | 21.0% | 65.4% | +77.6% | 39.1% |

(`passes.tsv`; the per-stage tables: `scripts/table_e7.py WORKLOAD`.) Three things the bootstrap does not show:

- *rhc reads its Mid from text.* Core to Mid writes Mid's text and `MidText.parse` reads it back inside the `mid` stage
  (`src/rhc/main.sml:135-142`): 221.0M instructions for `real_symalg` (38.2%) and 184.0M for `real_parser` (43.1%), more
  than all of rhc's passes on Mid together (97.0M and 63.1M) and more than six times Core to Mid itself (35.8M, 30.2M)
  [counted].
- *Most of an rscheme or rprolog compile is in no stage `--pass-stats` names*: 50-77% of it [counted]. Their `mid` stage
  times the identity on Mid already made (`lib/language/scheme/lower/scm_to_mid.sml:2720`,
  `lib/language/prolog/lower/wam_to_mid.sml:5580,5622`), so the reader, the expander or the WAM compiler and the
  lowering to Mid are outside every stage [read]. Of what is named, the back end is larger than the passes on Mid
  (rscheme: Lower 7.8-11.2% and Registers 7.3-9.6% against Simplify 3.3-4.4%) [counted]. rscheme lowers its library with
  each program (E2), so `nboyer` with the snapshot costs the same as the r7rs graph compiled whole (3,564.1M against
  3,523.6M) [counted].
- *MidLint at level 2 is 29-69% of the compile at off everywhere*, and one run after Simplify costs about what one run
  after Lift costs (scm r7rs 142.4M against 149.1M; rprolog E7 63.0M against 57.2M): it scales with the program in every
  front end [counted].

The first rscheme and rprolog runs (from the census tree's root, `raw/cwd-tree/`) differ from the runs from `pin/` by at
most 100 instructions in the totals of the runs that worked (`scm-e7-r7rs` 78, `pl-zebra` 86) [counted].

**What broke.** One defect in Rune. *rprolog compiles nothing outside its tree's root.* A support layer's manifest
(`bin/rprolog.support.layer/registers/units`) names each unit by its path from the build tree's root
(`bin/rprolog.support.layer/registers/0000-initial.rbu`). rprolog's `resolveUnitPath`
(`lib/language/prolog/lower/support_abi.sml:157-166`) tries that path from the working directory, and if it is not there
calls `OS.Path.joinDirFile {dir, file = raw}` with a `raw` that has a `/` in it, which raises `InvalidArc`; the fallback
by the file's name alone (`:164`) is never reached. rscheme's twin (`lib/language/scheme/lower/support_abi.sml:159-172`)
tries the file's name in the layer's directory before the joined path, joins with `OS.Path.concat`, and does not fail.
Reproducer: in `/tmp`, with the paths absolute into `mp-c`,
`pin/bin/rprolog --whole -O2 tests/pl/experiments/e6_nrev.pl -g 'run_e6_nrev(R)' -o x.rbc` stops with "uncaught
exception InvalidArc in RprologMain.main at src/rprolog/main.sml:90:5"; from `pin/` it compiles [counted]. The same from
the scratch directory without `--whole`
(`pin/bin/rprolog --no-store -O2 tests/pl/experiments/e6_zebra.pl -g 'run_e6_zebra(R)'`, which loads the snapshot too)
[counted]: `bin/rprolog` compiles nothing from any directory but its tree's root.

A consequence for both front ends, and a mistake of my own: because the manifest's paths are tried from the working
directory first, the first rscheme and rprolog runs, made from the census tree's root, loaded that tree's support layers
rather than the pin's (each unit the same size and at most 32 bytes different [counted], which I take to be a stamp of
the compiler that made them, the code being the same [inferred]: the totals differ by at most 100 instructions, above),
and `pl-e7-iso`, run in its scratch copy, failed as above. All six were run again from `pin/` (`scripts/run_rest2.sh`);
the first runs are kept in `raw/cwd-tree/`. Two more of my own: nofib's `NofibUtils.hs` imports `Char`, which rhc's
Haskell 2010 does not have (E2's *What broke*); the scratch copies import `Data.Char` and rhc reads them as Haskell
2010, its default. And `job.sh`'s `timeout` counts the time a job waits for a slot: two first runs were killed in the
queue and were run again.

**What it means.**

- *Compile time*, every decision: a new optional pass on Mid costs its own walk, which for a pass that walks once is
  what Shake or Refs cost (0.9-1.1% of the bootstrap), plus, at level 2, one more MidLint run of about 8.4% of the
  compile at off, whatever the pass does [counted for the existing passes; inferred for a new one]. A check folded into
  an existing pass costs nothing at level 2; a new rule in MidLint costs its share of every one of the ten MidLint runs.
  So for D3/D4 the cheapest form is the one that adds no stage: a JoinRec made inside Simplify (which already holds
  17.0% and its `simplify-def` checks) rather than a pass of its own [inferred].
- The order of cost is registers, simplify, lower; not, as `docs/performance.md:465-490` has it in time, simplify,
  lower, elaborate, registers. Instructions are not time (the collector and the JIT are in time, not in instructions),
  so both orders can hold; a decision that moves work from Simplify into Lower or Regs should be measured in both
  [inferred].
- For rscheme and rprolog a change to Mid's passes moves at most what those passes cost them, 8-18% of a compile, and a
  change to Lower or Registers at most 15-32%; most of their compile is in their own front ends [counted]. For rhc the
  largest cost on the way through Mid is reading Mid's text (38-43%), which no Mid decision touches: building Mid
  directly in Core to Mid would, and belongs on rhc's own list (D11) [inferred].

**What would have flipped it.** A Mid pass over 5% of the bootstrap other than Simplify, or MidLint's cost per run
depending on the pass rather than the program: then the compile-time column would have to be measured per proposal.
Neither was so.

**Not established.** Times: the machine was shared (load 16-30), so no figure here is a time and none is `[timed]`. The
JIT's share and the collector's: `runevm --count` counts the interpreter's instructions of the compiler, not what the
JIT runs; the time shares of `docs/performance.md` are of Rune as shipped. Where the other workloads' Mid is mostly
library (rscheme and rprolog lower their libraries with every program), the shares are the library's as much as the
program's. What the 50-77% of an rscheme or rprolog compile outside every named stage is, part by part: `--pass-stats`
does not name it, and I did not profile it.

**Where earlier figures differ.** The figures "simplify 16.9%, lower 14.8%, registers 12.4%" are shares of time of Rune
as shipped (`docs/performance.md:465-490`, "Total processor time 8.66 s"); in instructions at the pin Simplify is 17.0%,
Lower 10.9% and Registers 17.8% [timed there; counted]. "MidLint after the optional passes 39.3%"
(`docs/plans/correctness/linting.md:5071`) is a share of the compile at lint off, measured at `b23d9fbc2`
(`docs/plans/correctness/linting.md:5043`), not a share of the compile at level 2; at the pin it is 46.1% of the compile
at off. `docs/plans/correctness/linting.md:5052` has the compiler's sources at 2,178M at off and +97.2% at level 2
[read]; at the pin they are 2,739.9M and +113.5% [counted].

## Constraints

- **Rune SML '97 comes first.** The brief takes a change to Mid if it helps Rune's SML or at least does not hinder it;
  rhc, rscheme and rprolog are second class. A change that helps one other front end and costs SML compile time or bytes
  needs a measured reason.
- **One Mid for four front ends.** A form or a rule enters Mid only if it has a meaning in every front end that can
  reach it and at least two users, or one user and a plain path to a second (SML, or the dependently typed front end
  that comes next). Whatever serves one front end's own representation stays in that front end: its values, its support
  library, its ABI.
- **Tier 2 decides.** Performance is judged on the register VM with the JIT, by `runevm --count` instructions and the
  VM's allocation counters, with cycles as an indication; the interpreter and the stack VM must stay correct and are
  reported where they differ.
- **The standing gate moves from "unchanged" to "never worse".** Until now a change to Mid had to leave SML's bytes, and
  98 mode's output and budgets, as they were (haskell2010's standing gate,
  `docs/plans/language/haskell2010.md:6807-6812`). A change meant to optimise SML cannot hold its bytes, so each
  milestone here names what it may move, and must keep: the fixpoint of the `@boot` compile, stage 3 equal to stage 4
  (E3; `make bootstrap`, `Makefile:2616`, builds with other options), every lint level (`make check-levels`,
  `Makefile:1770`), and the performance budgets, which may only fall (`make perf-check`, `Makefile:2310`). D5 puts this
  to the owner.
- **The hosts still build the compiler.** Rune's compiler is written in SML '97 and is built by the Rune 0.3 release,
  MLton 20241230, SML/NJ 110.99.9 (64-bit and 32-bit) and 2026.2, Poly/ML 5.9.2 and MLKit 4.7.25 (`Makefile:6-11,75-81`;
  `docs/building.md:170,227`) [read]. Nothing here may use what one of them refuses.
- **Units and their codecs.** A new Mid form changes MidCodec's tags (`lib/compiler/core/midcodec.sml:1-11`) and must
  bump `UnitMid.version` (now 5, `lib/compiler/driver/unitmid.sml:22`) and `UnitBasis.version` (now 25,
  `lib/compiler/driver/unitbasis.sml:82`) [read], so that a stale unit is rebuilt and never misread.
- **Lint costs compile time.** At lint level 2 MidLint after the optional passes costs 46.1% of the compile at lint off
  (E7) [counted]. A rule added to Mid comes with its level and its cost.
- **The haskell2010 branch merges first.** This roadmap is written against its tip, `5029347373`, and starts only once
  it is master; M26a's rank-N Mid is the base every decision here assumes.
- **The ir-and-optimization roadmap comes after.** `docs/plans/performance/ir-and-optimization.md` will decide Mid's
  representation types and whether Mid's types carry effects. This roadmap takes only what that one can build on and
  measures what it hands over, without settling its questions for it.
- **The campaign's process.** Each milestone is implemented by an agent in its own worktree with focused tests and
  reported READY; the lead merges it and runs one `make check`; the campaign's tiers run once at the end.

## The architecture

What Mid and the layers round it are once the recommended decisions have landed, layer by layer. The rest is as *Where
we are* describes it.

| Layer | Today, at the pin | After M1-M8 |
|---|---|---|
| Mid's types | System F, rank-N, predicative (MidLint alone) | impredicative (D1); `any`, the erased type (D12) |
| Mid's forms | `Join`, forward only; self tail calls loop in Lower | `JoinRec` beside `Join` (D3) |
| MidLint | a forall refused in a type argument | the value restriction at the front ends' boundary (D9); `JoinRec`'s scope; `any` only by casts |
| Simplify | `place` drops a scheme; inline-once before specialisation only | `place` keeps it (D2); loopification, rule A (D4); inline-once after specialisation too |
| Low | a loop head only at a function's entry; join parameters with no representation | loop heads mid-function, LowShapes keeping their facts (D3); representations on join parameters (D13) |
| The register VM | results-in-globals in shared globals | the values in the VM's return area, by `RETN` and `RESULTX` (D6) |
| rhc | two rank-N forms refused | both compiled (D1, D2) |
| rscheme | `Flo` slow path; support as closures; named `let` a lifted function | fast path; known support; named `let` a `JoinRec` if it pays (D10) |
| rprolog | compiles only from its tree's root; predicate blocks as functions | path fixed; blocks as joins if it pays (D10) |

**Mid's types.** Mid stays System F, checked and never inferred. A type argument may hold a forall: nothing below
MidLint relies on monotypes (E1, *What the others do*). `any` is one type name more, equal only to itself, made and
taken apart only by `unsafe_cast`; it is not the wildcard Lean's checker gave up on. No dependent type and no effect
enters Mid's types (D8, D12).

**Mid's forms.** One constructor more: `JoinRec`, a single label whose body is in its own scope. A loop called once
becomes one; nothing else does yet. Mid gains no multi-value form (D6), no type abstraction over an expression (D2) and
no annotation of effects (D8). Every optimising IR surveyed (GHC's Core, Flambda 2, MLton's SSA) has recursive join
points or their equivalent (*What the others do*), so ir-and-optimization inherits a form it would keep in any redesign.

**Mid's rules.** MidLint gives up one check (a forall in a type argument) and gains three: the value restriction where
the front ends hand Mid over, with its sanctioned forms named; a `JoinRec`'s scope and tail jumps; `any` only through
casts. The first is the one place where a front end's breach can arise today (E6).

**Below Mid.** Lower makes a `JoinRec` a loop whose head is a block in the middle of a function, and carries the body's
free variables as head parameters, so that Regs and Stack keep their single rule: only a head's parameters cross a back
edge (`lib/compiler/backend/regs.sml:4-17`, `stack.sml:9-14`). LowShapes learns that a loop head can know something.
Every join parameter and loop head has a representation. Results-in-globals keeps its analysis and its choice of
functions; on the register set its values travel through a per-VM area, which becomes per worker under
concurrent-runtime; the stack VM, which never has workers, keeps its globals.

**What stays where it is.** Representation, effects and CSE, general loop liveness, contification beyond loops called
once and results-in-globals' datatype half go to ir-and-optimization with this roadmap's figures (D11); multi-value
returns as a Mid form stay declined (D6). The JIT's known call keeps its cost, which loopification avoids only for loops
called once (D4, *Against*).

## Decisions

The owner took every decision as recommended on 2026-12-16 ("i take all decisions as you recommended"); each section
opens with its Decided line, which wins over the argued text where the two differ. Each is judged on the brief's four
tests: **SML '97** (does it help Rune's SML, or at least not hinder it), **later optimisation** (easier or harder for
ir-and-optimization), **compile time**, **correctness** (a check gained, or a new bug surface).

| | Question | Decided | Lands in |
|---|---|---|---|
| D1 | Limit 1: a forall under `susp` | C: Mid impredicative | M1 |
| D2 | Limit 2: a polymorphic result that is not a function | A: an encoding in Core to Mid, and `place` keeps the scheme | M1 |
| D3 | Recursive join points | B: `JoinRec`, values carried as the head's parameters | M4 |
| D4 | Which pass makes them | B: loopification in Simplify, if quiet timings hold | M5 |
| D5 | The levels, and the standing gate | A: never worse, by budgets, fixpoint and tier-2 times | all |
| D6 | Multi-value returns; where results-in-globals keeps its values | E: no Mid form; the values in the VM's return area, not globals | M6, M7 |
| D7 | Immediates and unboxed constructors | A: to ir-and-optimization, with the front ends' fixes now | M7 |
| D8 | Effect summaries and CSE | A: to ir-and-optimization, with E6's prototype | M9 hands it over |
| D9 | MidLint and the value restriction | B: checked where the front ends hand Mid over | M2 |
| D10 | What each front end changes | as listed | M1, M7, M8 |
| D11 | What is routed elsewhere | as listed | M9 hands it over |
| D12 | Mid and a dependently typed front end | B: a named `any`, never a wildcard | M2 |
| D13 | Representations for join points' parameters | B: from their types | M3 |

### D1. Limit 1: a forall under a suspension

**Decided (the owner, 2026-12-16):** C, as recommended.

**Question.** rhc refuses a lazy slot whose type has a forall in it, because Mid may not give `susp` (or `ref`) such a
type. How should it be lifted?

- **A. No change to Mid: rhc boxes such a slot,** as `forallNewtype` boxes a newtype's polytype field
  (`lib/language/haskell/coretomid.sml:377-399`).
- **B. A small change to MidLint: `susp` and `ref` may take a forall;** every other type name still may not.
- **C. A smaller change to MidLint: Mid becomes impredicative.** `argTy`'s forall test goes
  (`lib/compiler/core/midlint.sml:254-271`) and every other forall rule stays. **Recommended.**
- **D. Leave the limit,** documented as it is.

**The four tests.** *SML '97:* no option changes an SML byte: SML makes no forall; under B and C the compilers built
from the edited sources are fixpoints whose `tests/perf` output is identical (E1) [counted], and A changes only rhc.
*Later optimisation:* C removes a rule rather than adding a case; a pass that needs monotypes (specialisation,
monomorphisation) would key on `Ty.id`, as Simplify's specialisation does, and an alpha-variant costs a duplicate copy,
not a wrong program [inferred]. *Compile time:* MidLint's checks change by under 0.01% on the bootstrap at level 2 under
B or C (E1) [counted]; A costs rhc 1.2-1.3% more instructions than C's at `-O0` (0.1% at `-O2`) on the three programs
counted [counted], and on every program, rank-N or not, since `boxOf` scans every suspension's type (E1) [inferred].
*Correctness:* C gives up the check that catches a front end's stray forall inside a type name's argument; B keeps it
except under `susp` and `ref`; A keeps it and adds a box whose type must be made once per type, which E1's prototype got
wrong (two boxes for one type, refused by MidLint).

**The evidence.** E1: under C, every one of E1's own limit-1 programs compiles and runs at `-O0`, `-O1` and `-O2` on
every engine, and so does GHC's `tc161`, which B refuses (MidLint rejects rhc's `error` used at the method's polytype);
of GHC's 28 rank-N tests as programs, with every value lowered, C passes 23, B 22, A 19, the pin 16; of the six the pin
refuses at limit 1, C passes four, and `tc151` and `tc163` meet defects 2 and 3 (*Appendix: defects*) [counted]. C is
the smallest change (2 lines of code added, 9 removed) and lets rhc drop the newtype box, one object fewer per
construction (E1) [counted]. GHC Core is impredicative and its back end does not notice (*What the others do*). The
reason D37 recorded for predicativity is inference's decidability (`docs/plans/language/haskell2010.md:9663-9672`);
Mid's types are checked, not inferred. Its case for SML is not functors-units D3 C or Lift, which need only the rank-N
types Mid has (E1), but the laziness annotations and rank-N types ir-and-optimization plans for Rune's own language
(`docs/plans/performance/ir-and-optimization.md:31-34`): a lazy polymorphic value there is limit 1 in Rune's own
language once it has laziness; SML '97 itself gains nothing [inferred].

**Against.** MidLint stops catching a front end's mistake of putting a forall where it did not mean to; impredicative
substitution can nest a forall inside another that binds the same variable, which `Ty.under` does not rename
(`lib/compiler/core/ty.sml:827-840`) and MidLint then refuses (`midlint.sml:247-249`): a fix of about 3 lines comes with
C [estimate].

**What would reopen it.** A pass that relies on monotype arguments; a front end whose stray foralls MidLint had caught.

Lands in M1.

### D2. Limit 2: a function whose result is a polymorphic value that is not a function

**Decided (the owner, 2026-12-16):** A, as recommended.

**Question.** Core to Mid cannot place the type abstraction of `\x -> /\a -> e` when `e` is not a function. How should
it?

- **A. An encoding in Core to Mid, no new form:** a local function of `unit` abstracted over `'a`, called under a `Let`
  at a scheme; and Simplify's `place` (`lib/compiler/core/simplify.sml:1722-1738`) keeps the scheme it now drops.
  **Recommended.**
- **B. The polymorphic suspension rhc already makes** (`lib/language/haskell/coretomid.sml:1371-1388`), forced under a
  scheme.
- **C. A type abstraction over an expression in Mid,** with GHC's rules (erased; a value only if its body is one;
  one-shot): at least 96 arms over expressions in 14 files, E4's count for a new form, and a codec bump [counted, a
  lower bound].
- **D. Leave the limit.**

**The four tests.** *SML '97:* none changes SML's output (E1) [counted]. *Later optimisation:* A and B add no form; C
adds one every pass must learn. *Compile time:* A and B within 0.04% of each other on rhc's compile (E1) [counted]; at
run time B costs a 16-byte suspension and 5-6 instructions per call at `-O0` and `-O1`, A nothing measurable (E1)
[counted]. *Correctness:* A fixes a defect that is latent at the pin: `place` drops a `Let`'s type variables, which E1
reproduced at `-O1` and `-O2` (*Appendix: defects*); B adds no new shape below Core to Mid.

**The evidence.** E1: A and B each compile and run every limit-2 program (`nothing`, `nothing2`, `nothing3`, `t700`) at
every level on every engine [counted]. A is 26 lines of code added and 3 removed (one of each in Simplify), B 28 and 2
[counted].

**Against.** A puts the first call of a local function under a scheme (SML already makes one, for an open constructor:
E6); Workers, Uncurry and Lift passed every test with it but were not read for it (E1). Both A and B bind an expansive
step at a scheme, so D9 B must sanction the form by name.

**What would reopen it.** A pass that mishandles a call under a scheme: then B, which keeps the shape rhc already makes.

Lands in M1, with the guard in `place` whichever option is taken.

### D3. Recursive join points

**Decided (the owner, 2026-12-16):** B, as recommended.

**Question.** Should Mid have join points that jump to themselves, and how should the back end take them?

- **A. No:** Lower's self tail calls stay the only loops.
- **B. `JoinRec`, one label whose body is in its own scope,** beside `Join`; Lower carries the body's free variables
  round the loop as extra parameters of its head, so that Regs and Stack keep their rule that only a head's parameters
  cross a back edge; LowShapes keeps a loop head's facts; a head's parameters get their types' representations.
  **Recommended.**
- **C. A group of mutually recursive join points** (GHC's `joinrec`), or a `rec` flag on `Join`.
- **D. B, with general loop liveness in Regs and Stack** in place of the carried parameters.

**The four tests.** *SML '97:* the form alone changes nothing until a pass makes one (D4). *Later optimisation:* loops
in the IR are what GHC's Core, Flambda 2 and MLton's SSA have (*What the others do*), and what loop-invariant code
motion and the unboxing of loop-carried values, ir-and-optimization's tools, start from. *Compile time:* none until a
pass makes one. *Correctness:* a new form: 16 files name it; MidLint checks its scope; E3's prototype passed `test-ir`,
every `check-levels` tier it ran and the fixpoint (E3) [counted].

**The evidence.** E3 built B: 58 lines for the form, its lint, text, codec and version, 58 in the other passes' walkers,
about 50 in Simplify's [estimate], 134 in Lower, 42 in LowShapes [counted]. No pass needed general liveness. LowShapes
rejected the compiler's own code until it kept a loop head's facts, a pass the exploration had wrongly listed among
those that already accept any back edge (E3). A group form is needed only for mutual recursion with two entries, which
no rule of E3's produced.

**Against.** Carrying values round the loop moves each of them at every entry; general liveness (D) would not, and
loop-invariant code motion will want it anyway: a change to Regs' and Stack's two linear scans, not to Mid (E3).

**What would reopen it.** ir-and-optimization choosing another form for loops in its redesign of the IRs.

Lands in M4.

### D4. Which pass makes them

**Decided (the owner, 2026-12-16):** B, as recommended, on its condition: M5 lands only if rule A alone keeps its tier-2
gains on a quiet machine.

**The condition (2026-12-16):** not met cleanly: `mandelbrot`'s gain held, but rule A made eight of MLton's benchmarks
1.0-3.6% slower at tier 2. The owner chose one bounded round of guards; rule A landed narrowed to loops that carry a
`real` in few general registers (*At the close*).

**Question.** Which pass turns functions into recursive join points, and which?

- **A. None for now:** the form waits for ir-and-optimization.
- **B. Loopification in Simplify (E3's rule A):** a self-recursive top-level function whose self calls are all saturated
  tail calls outside a handler, called once from outside, is placed at that call as a `JoinRec`; on whole programs, from
  `-O1`; with E3's guards (no `ref` or static function parameter, no non-tail call of a loop that returns a datatype,
  not from a small function). With it, Simplify's inlining of functions called once is run again after its
  specialisation (E2's defect). **Recommended,** on condition that rule A alone, without rule B and the Regs hint E3
  timed with it, keeps `mandelbrot`'s tier-2 gain on a quiet machine.
- **C. B and a small Fluet-Weeks (E3's rule B):** a function tail-called only from one function's code, at least twice,
  becomes a join there.
- **D. B and contification by dominators,** MLton's.
- **E. GHC's rule before Lift:** a local function whose every use is a saturated tail call becomes a join point where it
  is defined, before Lift, where rscheme's and rprolog's units would see it; it takes tail-called loops only. Not
  prototyped.

**The four tests.** *SML '97:* with rules A and B (*loop*), the compiler's output is 1.23% smaller; the compiler they
make, with the hint too (*on*), runs no faster (+0.07% by count); the MLton benchmarks run 1.17% more instructions by
geometric mean, `mandelbrot` 10.12% and `fft` 13.72% more, a move per carried value per entry (*loop*); under the JIT,
with the hint too (*on*), `mandelbrot` ran 32.5% faster in rounds that do not overlap, and `tsp` 21% faster best of five
in rounds that overlap, an indication only (E3) [counted; timed, load 9-17]. Rule A alone was measured only on the
bootstrap's compile. *Later optimisation:* each loop becomes visible to Mid's passes. *Compile time:* rules A and B
+1.13% of the bootstrap's compile, of which rule B is 23.1M instructions of Simplify's for its 52 joins [counted]; rule
A alone about +0.26% [inferred: the difference]; the Regs hint +0.95% (E3) [counted]. *Correctness:* five guards, four
of them found by a regression and the `ref` guard by design (E3).

**The evidence.** E3: rule A took 131 loops in the bootstrap, 52 at tail sites and 79 not [counted]. E2: loops called
once are 3.8% of the bootstrap's function entries and 5.9% of 20 MLton benchmarks' entries, summed; Fluet-Weeks beyond
them is 0.93% and 0.23% [counted]; the functions inlining misses after specialisation are 3.0% of the bootstrap's
entries [counted]. rscheme and rprolog gain nothing from B: they never compile a whole program (E3).

**Against.** The gain under the JIT is the price of its known call: unboxed arguments across known calls, not built
(`docs/plans/jit.md:2347-2357`), would give it to every known call, and spare rule A's compile and its five guards (E3)
[inferred].

**What would reopen it.** The quiet-machine timing failing the condition; the JIT's known calls taking unboxed
arguments.

Lands in M5.

### D5. The levels, and the standing gate

**Decided (the owner, 2026-12-16):** A, as recommended.

**Question.** At which levels do the new rules run, and what replaces "SML's bytes unchanged" as the gate of a change
meant to move them?

- **A. Recommended:** the form, Lower's and LowShapes' parts and the representations at every level; loopification from
  `-O1` on whole programs. The gate of each milestone: a switch that gives the baseline's bytes everywhere, kept for its
  landing commit; the fixpoint of the `@boot` compile (stage 3 equal to stage 4; the build of `bin/rune.rbc` uses other
  options and is not comparable); `check-levels` and `test-ir` green; no `tests/perf` budget exceeded; and, for a change
  that trades calls for jumps, tier-2 times of the MLton benchmarks on a quiet machine.
- **B. Counts that only fall.** Not recommended: it would have refused the change that made `mandelbrot` a third faster
  under the JIT (E3).

**The evidence.** E3 held the change to A's gate but the quiet-machine times, which it could not have [counted];
"budgets that only fall" passed it and "counts that only fall" did not (`dispatch_wide` +0.27%, `mandelbrot` +9.9%).

**Against.** Times on a shared machine are indications only; a gate that needs a quiet machine needs the owner's.

Lands in every milestone.


### D6. Multi-value returns, and where results-in-globals keeps its values

**Decided (the owner, 2026-12-16):** E, as recommended, on its condition: M6 lands only if the transport costs the
bootstrap nothing at tier 2. Concurrent-runtime's D42 is not decided: M6 puts the area in `struct VM`, which becomes a
worker's own when there are workers, so that D42 can take it as its home.

**Question.** Should a known call return several values, in Mid and below; and where should results-in-globals keep the
values it returns beside the first?

The second half is not the brief's. The concurrent-runtime roadmap (branch `concurrent-runtime`, `ebdbb6cfc2`, not yet
decided or merged) found results-in-globals "the one optimisation that is unsound with two workers": its slots are
globals shared by every function of as many results, and in its E9 programs on 2 to 8 workers went wrong in 98 of 234
runs with the pass on and in none of 312 with it off, by type confusion that tier 2 trusts as well as by wrong answers
(its W11 and D42, `docs/plans/concurrent-runtime/concurrent-runtime.md` on that branch) [counted there]. Its D42 A
recommends "slots per worker, reached from the VM register, by two instructions of their own", with the pass off on more
than one worker until they land; its M5 specifies them as `SETSLOT` and `SLOT`, the write and the read of a slot of the
worker's, what `SETGLOBAL` and `GLOBAL` do for a slot today, and infers, without deciding, that the register set alone
needs them, since the stack VM never has workers [read there]. E4's prototype reaches the same end another way: `RETN`
returns the values with the call and `RESULTX` reads them, through `rets` in `struct VM` (`runtime/vm.h` in E4's patch),
for the register target, with results-in-globals' own choice of functions and no change to Mid (E4) [read]. D42 A keeps
today's protocol and was not measured; E4's changes the return and was. E4 itself read its evidence as favouring D,
before concurrent-runtime's finding was weighed (E4).

- **A. No change:** results-in-globals stays as it is, for whole programs only; concurrent-runtime's D42 must later move
  its slots.
- **B. Several values returned in Mid, Low, both bytecodes, the JIT and runeopt:** a worker/wrapper on returns,
  replacing results-in-globals (haskell98's M30; concurrent-runtime's D42 D).
- **C. B for the register target only.**
- **D. A, and rscheme's `MultiVal` and `errFlag` fixed in its front end;** Prolog's returns wait for its modes (D11).
- **E. No multi-value form in Mid; results-in-globals' values moved from globals into the VM's own area by two
  register-set instructions that return them with the call (E4's `RETN` and `RESULTX`), as the alternative to
  concurrent-runtime's D42 A with the same home, decided with it and built once for both roadmaps; and rscheme's fixes
  as in D.** **Recommended,** on condition that the transport first writes only the fields some call reads and does not
  re-return at a tail call in a handler, and then costs the bootstrap nothing at tier 2.

**The four tests.** *SML '97:* E as prototyped takes 0.60-1.71% off six of the eight MLton benchmarks where results acts
and leaves `simple` and `tsp` level (0.03%, 0.00%), with the same bytes, and adds 0.34% on the compiler at tier 2 (E4)
[counted]; E4 names two candidate causes of its tuples' loss there, writing every field where results writes only those
read and re-returning at tail calls in handlers, neither measured apart, which the condition removes [inferred]. *Later
optimisation:* E changes no Mid form; B and C must reach 96 arms over expressions in 14 files [counted, a lower bound],
126 walkers by haskell98's E12 (`docs/plans/language/haskell98.md:5714`). *Compile time:* E none (the same pass, another
emission); B not measured, M30's build was 35 files. *Correctness:* E removes the one place where the compiler's output
assumes one thread, before workers exist, and with it the start-up initialisation of the datatype slots and the reads of
a slot another worker wrote last (concurrent-runtime saw 343 such reads load a pointer to another worker's young object)
[read]; it adds two instructions to the register set and the JIT (runeopt compiles stack bytecode only, and the stack
target keeps its globals), which must land with what `make isa` generates in the same commit (E4).

**The evidence.** B was haskell98's D9; the owner chose A on 2026-11-10 after M30 built B on the register VM
(`docs/plans/language/haskell98.md:5728-5734`). E4 adds: B cannot replace results-in-globals, because 89.6% of the bytes
it saves on the compiler are datatypes of several constructors, which a CPR worker/wrapper does not cover (E4)
[counted]; in whole programs the tuples results does not take are at most 2.3% of the bootstrap's objects (E2)
[counted]; rscheme's `MultiVal` and `errFlag` are front-end work (E4, E5); Prolog's returns need its modes first, and
then a Mid form or a convention in the unit's interface to cross units, which nothing measured here asks for yet (E4)
[read]. E's return area holds 16 values; a function of more is not chosen and returns its tuple, which is sound (E4's
patch) [read].

**Against E.** It front-runs concurrent-runtime's D42, which is not decided: that roadmap may prefer its own A's
`SETSLOT` and `SLOT`, its D42 B's count in the header or its D42 C's pass off under workers, and if it takes D42 A the
unsoundness is settled there and E's case rests on its speed alone. As prototyped it loses 0.34% on the compiler, and E4
warns that such signs, between two binaries built from different code, have moved before. If the condition cannot be
met, D with the prototype handed to concurrent-runtime is the fall-back.

**What would reopen it.** Concurrent-runtime deciding D42 otherwise; separate compilation becoming the default, where
results-in-globals does not run at all and only B would help; Prolog's modes making a predicate's outputs its results.

Lands in M6 (E's transport) and M7 (rscheme's part, under D as under E).

### D7. Immediates and unboxed constructors

**Decided (the owner, 2026-12-16):** A, as recommended.

**Question.** Should constructors with small arguments, or Scheme's and Prolog's numbers and variables, become
immediates now?

- **A. To ir-and-optimization, whose centre is representation; the front ends' own fixes now.** **Recommended.**
- **B. Sub-tagged immediates now** for constructors of a char, a word8, a nullary or unit argument.
- **C. B, and 47-bit fixnums in the tag word** for small ints.

**The four tests.** *SML '97:* B takes 0.04% of the bootstrap's bytes, 0.06% of the MLton benchmarks', none of
`tests/perf`'s (E5) [counted]. *Later optimisation:* a representation chosen now would be redone by ir-and-optimization.
*Compile time:* negligible for any option. *Correctness:* every tag test of such a datatype becomes one instruction
longer and must mask (E5) [inferred]; Rep, Lower, LowShapes, the REPL's printer, the unit codec and the functors'
layouts all change.

**The evidence.** E5: C would take rscheme's `Fix` boxes (90.51% of `sum`'s bytes, 23.71% of `puzzle`'s) and one SML
benchmark's `F of int` (`tyan`), a single-constructor datatype that wants unboxing, not a tag [counted]. What the brief
measured for `sumfp` and `mbrot` is mostly rscheme's `Flo` slow path, which its own fast path removes (D10). The Prolog
stamp is refused: it wraps, and the 16 bits it would use must hold the variable's tag once `Var` is the `ref` (E5).

**Against.** rscheme's fixnum boxes are large and real, and C done once in Rep and Lower would serve other untyped front
ends.

**What would reopen it.** ir-and-optimization's representation work, to which E5's census goes with the two shapes it
found: unboxed single-constructor datatypes and polymorphic constructors over tuples (3.66% of the MLton benchmarks'
bytes, 18.87% of `hamlet`'s).

Lands in M7 (rscheme's part only).

### D8. Effect summaries and the elimination of common pure steps

**Decided (the owner, 2026-12-16):** A, as recommended.

**Question.** Should Mid's passes get per-function effect summaries and a CSE of dominated pure steps now?

- **A. To ir-and-optimization,** whose brief asks whether Mid becomes a type-and-effect IR and which passes it needs;
  E6's prototype and figures go with it. **Recommended.**
- **B. Now:** summaries in side tables, a CSE of dominated pure steps inside Simplify, at `-O2`.
- **C. A type-and-effect Mid now.** Not recommended: only Koka and MLKit put effects in their IR's types, each for one
  consumer (*What the others do*).

**The four tests.** *SML '97:* the CSE's sound part (mask 1) takes 0.48% off the compiler's run and 0.87% off the MLton
benchmarks' (up to 12.06% on `simple`); mask 7's 0.54%, 0.96% and 14.17% also share calls that allocate, which the CSE
must not do (E6) [counted]. *Later optimisation:* ir-and-optimization plans CSE with effects and may want summaries in
another form. *Compile time:* the prototype adds 2.6-4.0% to the bootstrap's compile, more than it saves on the
compiler's own run; a version inside Simplify's walk would cost less [estimate]. *Correctness:* sharing an allocation is
unsound under `Runtime.same` (`lib/basis/runtime.sml:120`), so the CSE must exclude it; a wrong purity summary
miscompiles.

**The evidence.** E6: summaries add 0.07-0.09 points to the CSE; dead pure calls are 7 in the bootstrap and none
elsewhere; nothing for rscheme (0.04%) or rprolog (0) [counted]. Simplify already decides repeated tag tests in a
`Case`'s arms (*Where we are*). E2: CSE candidates are 3.8% of the bootstrap's steps [counted].

**Against.** The gain on SML is real and the prototype exists; deferring it defers a 0.5-1% gain.

**What would reopen it.** A CSE inside Simplify whose compile cost is below its gain on the bootstrap.

Lands in no milestone; M9 hands E6's prototype and figures over.

### D9. MidLint and the value restriction

**Decided (the owner, 2026-12-16):** B, as recommended.

**Question.** Should MidLint refuse a non-empty scheme over a step that is not a value?

- **A. As today:** the front ends are trusted.
- **B. Checked where the front ends hand Mid over** (after the `mid` and `expand` stages), with the sanctioned forms
  listed: SML's `functor_cast` and Translate's applications of an open datatype's constructors, rhc's `thunk_make` and
  its `unsafe_cast` to `susp`, and D2's encoding. **Recommended.**

**The four tests.** *SML '97:* no finding in the bootstrap or `tests/lang` but the sanctioned forms (E6) [counted].
*Later optimisation:* none; a pass after the boundary may make a scheme over a non-value that is sound (E6 saw it after
five passes), so the rule is not checked after every pass. *Compile time:* a test per `Let` at a scheme within a MidLint
walk that already runs. *Correctness:* a check gained, at the one place a breach can come from today.

**The evidence.** E6 ran the rule over everything the four front ends make, about 1,050 programs: no breach, and every
finding one of the sanctioned forms [counted]. No front end binds a call of its own functions under a scheme;
Translate's open constructors are the one call (E2, E6) [counted].

**Against.** In about 1,050 programs it caught no bug: its case rests on D2's encoding and the next front end.

**What would reopen it.** A sound form the list does not cover, from a new front end.

Lands in M2.

### D10. What each front end changes

**Decided (the owner, 2026-12-16):** as recommended.

**Question.** What do Rune SML '97, rhc, rscheme and rprolog change to use what Mid gains?

- **Rune SML '97:** nothing in its front end; it gains through the passes (D13's representations at every level; D4's
  loopification and D6's return area on whole programs from `-O1`) and the gate (D5).
- **rhc:** D1 C and D2 A; the file in its refusal messages and the word "rank 3" corrected; `deliver`'s comparison of
  types as text (`lib/language/haskell/coretomid.sml:841`, an uncaught `Fail` at `:874`); the third gap, "the
  polymorphic x used at no type" (`coretomid.sml:764,772`), if M1's agent sizes it small (E1).
- **rscheme:** a `Flo` fast path and the support library imported as known functions (E5); `values` fused beyond literal
  lambdas, and `errFlag` read through a known call (E4); a named `let` called once, in tail position, whose every call
  is a saturated tail call in its own body, emitted by ScmToMid as a `JoinRec`, since Simplify's rule never sees a whole
  Scheme program (E3; E2 finds 23 such loops in the library and 8 in its 26 programs, of 111 and 20 loops called once),
  kept only if the r7rs kernels gain at tier 2.
- **rprolog:** the support layer's path fixed (E7's defect); the blocks of a predicate that only that predicate
  tail-calls made its joins by WamToMid (E2: 110 of the 144 functions M10's rule finds in what every program carries),
  and the runtime's loops called once made `JoinRec`s (E2: 23), each kept only if rprolog's E5 and E6 programs gain at
  tier 2 [inferred: not prototyped].

Lands in M1, M7 and M8.

### D11. What is routed elsewhere

**Decided (the owner, 2026-12-16):** as recommended.

- **To ir-and-optimization,** with this roadmap's measurements: representation (E5's census; 47-bit fixnums; unboxed
  single-constructor datatypes; polymorphic constructors over tuples; Prolog's `Var` as the `ref`); effects and CSE
  (E6's prototype and figures); results-in-globals' datatype half, which costs 0.30% at tier 2 on the compiler and 2.50%
  on `hamlet` against tuples alone (E4) [counted], and results per unit for functions a unit does not export (E4);
  general loop liveness in Regs and Stack, which loop-invariant code motion needs (E3); E3's Regs hint, which needs a
  cheaper form (+0.95% of compile for -0.04%) [counted]; GHC's rule before Lift (D4 E), the one rule that would reach
  rscheme and rprolog without their front ends, and contification by dominators (D4 D), neither prototyped.
- **To the JIT's plan:** unboxed arguments across known calls (`docs/plans/jit.md:2347-2357`), which E3 infers is where
  loopification's gain under tier 2 comes from.
- **To rscheme's and rprolog's own lists:** per-unit lowering and a binary unit IR (rscheme 6), closure flattening and
  `Proc0..4` (rscheme 4), Prolog's mode analysis before any cross-unit return.
- **To rhc's own list:** reading its Mid back from text, 38-43% of an rhc compile (E7) [counted]; `tc146`'s kind error
  from the desugarer; the library gaps that refuse 6 of 29 nofib programs (E2).

Lands in M9, which hands each item over with its figures.

### D12. Mid and a dependently typed front end

**Decided (the owner, 2026-12-16):** B, as recommended.

**Question.** What should Mid offer the Lean 4 or Rocq front end that comes next?

- **A. Nothing now:** `unit` stays the type a value is cast to when its type is erased.
- **B. A named erased type, `any`,** with unchecked casts in and out of it and an `unreachable` primitive; never a
  wildcard of type compatibility. **Recommended.**
- **C. Dependent types in Mid.** Not recommended: no compiler surveyed keeps them past erasure.

**The four tests.** *SML '97:* SML's separate compilation casts functor slots to `unit` (1,567 casts reach Lower in a
`--units` bootstrap, none in a whole one) and would use `any` instead (E2) [counted]. *Later optimisation:* a
representation that gives `unit` no storage, which ir-and-optimization may choose, would lose a value hidden as `unit`;
`any` keeps it [inferred]. *Compile time:* none. *Correctness:* a cast says what it means; MidLint can check that `any`
is reached only by a cast.

**The evidence.** E2 [counted]: the users of `unit` as a stand-in today are SML's functor slots under `--units` and
rhc's letrec placeholders (133 casts, `lib/language/haskell/coretomid.sml:1452`); rhc's existentials, a third expected
user, occur in no nofib program. *What the others do*: GHC's `Any`, OCaml's `Obj.t`, Lean's `lcAny`; Lean dropped type
checking in its IR after treating its erased type as a wildcard.

**Against.** In whole programs no cast to `unit` survives Shake; `any` is a type every pass must know, for a front end
not yet begun.

**What would reopen it.** The dependently typed front end's own roadmap choosing another shape.

Lands in M2.

### D13. Representations for the parameters of join points

**Decided (the owner, 2026-12-16):** B, as recommended.

**Question.** Lower gives a join point's parameters a type but no representation (`lib/compiler/backend/lower.sml:964`),
unlike a loop head's (`lower.sml:449`). Should it give them one?

- **A. No.**
- **B. Yes, from their types, as for a loop head:** a function and a test in `joinOf`. **Recommended.**

**The four tests.** *SML '97:* the MLton benchmarks run 0.76% fewer instructions (`hamlet` 4.15%, `wc-scanStream`
5.32%); the compiler's output is 1.17% smaller; five of `tests/perf`'s six dispatch programs and `string_ops` 3.4-6.1%
fewer (`dispatch_wide` 0.53%) (E3) [counted]. *Later optimisation:* the first step the others took towards unboxing
(*What the others do*). *Compile time:* -0.06% on the bootstrap (E3) [counted]. *Correctness:* a representation
LowShapes can check.

**The evidence.** E3, as a setting of its prototype (`RUNE_JOINREP`): 30 `check-tests` runs and the perf programs'
levels passed with it, and the fixpoint with it and loopification together; the `levels/rt.*` and `levels/basis.*` tiers
were not run with it. The compiler built with it, loopification and the hint compiles itself in 1.51% fewer instructions
than the prototype's compiler, built plainly, does the same work; built with loopification and the hint alone, in 0.003%
more [counted], so the gain is the representations' [inferred].

**Against.** None measured; the untried tiers.

Lands in M3.

## The milestones

Each milestone is one commit or a few, and each commit leaves `make check` green. An implementing agent runs the focused
tests named under *Done when*; the lead runs `make check` once on each merged milestone, and the campaign's tiers once
at the end (M9). A milestone that changes counts updates `examples/benchmarks/count-budgets.tsv` and the `tests/perf`
budgets in the same commit. A milestone that changes what a unit stores raises its codec's version in the same commit.
Every milestone meets D5's gate: a switch that gives the baseline's bytes, kept for its landing commit and removed in
the next; the `@boot` fixpoint (stage 3 equal to stage 4); `check-levels` and `test-ir` green; no `tests/perf` budget
exceeded; and, for a change that trades calls for jumps, tier-2 times of the MLton benchmarks on a quiet machine. The
sizes are lines of code and tests [estimate], from the prototypes where there is one. Nothing starts before the
haskell2010 branch is merged into master; the citations are against the pin, `5029347373`, and move with that merge.

**Order.** M1, M3 and M6 stand alone. M2 follows M1, whose encoding its lint sanctions. M4 follows M3, whose
representations its loop heads share; M5 follows M4. M7 and M8 need M4 for their join points only, and can land their
other parts first. M9 is last.

| Milestone | Rests on | After | Size [estimate] |
|---|---|---|---|
| M1. rhc's two rank-N limits | D1 C, D2 A, D10 | none | 350 |
| M2. `any`, and the value restriction checked | D9 B, D12 B | M1 | 450 |
| M3. Representations for join points' parameters | D13 B, D5 | none | 80 |
| M4. `JoinRec` in Mid and below | D3 B, D5 | M3 | 600 |
| M5. Loopification | D4 B, D5 | M4 | 500 |
| M6. Results-in-globals' values in the return area | D6 E | none | 600 |
| M7. rscheme takes what Mid gives | D10, D7 A, D6 | M4 (its join points) | 450 |
| M8. rprolog takes what Mid gives | D10 | M4 (its join points) | 300 |
| M9. The close | D11, D8 A | M1-M8 | documents |

### M1. rhc's two rank-N limits (D1 C, D2 A; size, about 350 lines [estimate]; after none)

* **What:**
  - **Mid impredicative.** MidLint's `argTy` loses its forall test (`lib/compiler/core/midlint.sml:254-271`, the test at
    `:264-267`) and checks a forall it is given as any other type (`forallTy`); the file's header (`:19-25`) says what
    Mid allows. `Ty.under`, which renames a bound variable that a substituted type has free
    (`lib/compiler/core/ty.sml:827-840`), also renames where a substituted forall binds one of its variables, so that
    MidLint's refusal of a forall nested in one binding the same variable (`midlint.sml:247-249`) cannot fire on a
    correct program (D1, *Against*).
  - **rhc's refusal goes.** `suspTy`'s test of the Mid text for a forall (`lib/language/haskell/coretomid.sml:580-594`)
    goes, and with it `forallNewtype`'s box (`:377-399`), one object fewer per construction (E1).
  - **Limit 2 by an encoding.** Core to Mid makes the code of `\x -> /\a -> e`, where `e` is not a function, a local
    function of `unit` abstracted over the forall's variables, calls it under a `Let` at a scheme, and returns the
    `Let`'s variable at no types (E1's `limit2-i.patch`). Simplify's `place`
    (`lib/compiler/core/simplify.sml:1722-1738`) keeps a `Let`'s scheme or does not place it: the guard lands whichever
    option D2 takes (*Appendix: defects*).
  - **The defects E1 found on the way.** `deliver` compares types with `Ty.equal`, not as text (`coretomid.sml:842`), so
    that alpha-equal types no longer raise the uncaught `Fail` at `:874` (GHC's `tc151`). The messages name the file
    (`src/rhc/main.sml:149-150` prints `#readCore opts`, empty for Haskell input) and no longer say "rank 3": a rank-2
    class method meets limit 1 too. The third gap, "the polymorphic x used at no type" (`coretomid.sml:764,772`), lands
    here if the agent sizes it under a hundred lines; otherwise it is recorded in `docs/rhc.md` with its programs (E1's
    `nouse.hs`, GHC's `tc140`, `tc163`, `tc233`).
  - **Docs.** `docs/rhc.md:686-700` (the two refused forms), `docs/ir.md:741` and `:780` ("Mid is predicative"),
    `docs/plans/language/haskell2010.md:12326-12327` (the owner's item 4) marked lifted by this milestone, and its
    status row (`:240`) corrected: its "28 of 31 compile" counts the type-check-only suite, and some of the forms it
    says are refused at `-O0` and `-O1` are refused at `-O2` too (*Appendix: defects*, 14).
* **What does not land:** a box for such slots (D1 A); a type abstraction over an expression in Mid (D2 C); line numbers
  in rhc's messages, which need positions in Core (`lib/language/haskell/core.sml:29-50`; 30-60 lines [estimate]);
  `tc146`'s kind error and the nofib library gaps (D11).
* **Starts from:** `results/E1/patches/V_a_nofn.patch` (D1 C, limit 2's encoding with the guard, the messages, and
  `forallNewtype` without its box: 38 lines of code added, 20 removed).
* **Rests on:** D1 C, D2 A, D10.
* **Done when:**
  - `tests/ir/mid-lint-predicative.mid` and `mid-lint-predicative-name.mid`, and
    `tests/compiler/lint-rules.sml:702-706`, become an accepted impredicative use and type name, and a refused forall
    nested in one that binds the same variable;
  - `tests/hs/ext/errors/rankntypes.rank3.hs` moves to the programs that run; `tests/hs/ext/accept/rankntypes.T700.hs`
    gains a twin in `tests/hs/ext/lang` with its `.expected`, so that it is compiled and run, since `accept` is the
    type-check-only suite (`tests/runner/hslang.sml:250,257`); E1's programs (`rank3b`, `rank3c`, `nothing`, `nothing2`,
    `nothing3`, `t700`) run at `-O0`, `-O1` and `-O2` on the interpreter, tier 2, the stack VM and Core's interpreter;
  - GHC's rank-N tests that now pass as programs (23 of 28 in E1) are added to rhc's tests;
  - SML's output is the same bytes (SML makes no forall: E1 built the compiler twice and compared);
  - `test-ir`, `check-levels` and rhc's tiers green.
* **Touches:** `lib/compiler/core/midlint.sml`, `lib/compiler/core/ty.sml`, `lib/compiler/core/simplify.sml`,
  `lib/language/haskell/coretomid.sml`, `src/rhc/main.sml`, `tests/ir/`, `tests/compiler/lint-rules.sml`, `tests/hs/`,
  `docs/rhc.md`, `docs/ir.md`, `docs/plans/language/haskell2010.md`.

### M2. `any`, and the value restriction checked (D9 B, D12 B; size, about 450 lines [estimate]; after M1)

* **What:**
  - **`any`,** a type name with no constructors, which Lower represents as `RAny`
    (`lib/compiler/backend/lower.sml:254-290`) and MidText prints and reads as `any`. It equals only itself: it is never
    a wildcard (D12). MidLint checks that a value of type `any` is made only by a cast and used only by a cast.
  - **`unreachable`,** a primitive of any result type and no argument, for the branches a dependently typed front end
    knows cannot happen; Lower makes it what a failed match does today [inferred: the agent confirms the shape].
  - **The casts say what they mean.** SML's functors compiled once cast their slots to `any`, not `unit` (`toUnit` and
    `fromUnit`, `lib/compiler/core/translate.sml:691-692`, used at `:696-802`), and so do rhc's letrec placeholders
    (`coretomid.sml:1452`) and the hidden fields of its existentials (`:1563`, `:1649-1651`). `IrRules.cast`, which asks
    a `functor_cast` or a `dynamic_cast` to be from or to `unit` (`lib/compiler/core/irrules.sml:138-139`), asks `any`
    instead. `unsafe_cast` (`lib/compiler/backend/prims.sml:296`) stays the cast; `unreachable` is declared in
    `src/isa/prims.sml` with the primitives only the compiler uses (`compilerOwn`, `:1109`), and `make isa` regenerates
    `prims.sml`, which says it is generated.
  - **The value restriction checked.** MidLint refuses a `Let` or `Val` whose scheme is not empty and whose step is not
    a value, on what the front ends hand over (after the `mid` and `expand` stages), not after every pass. The
    sanctioned forms are named in the rule: `functor_cast`, Translate's applications of an open datatype's constructors,
    rhc's `thunk_make` and its `unsafe_cast` to `susp`, and M1's encoding (a call of a local function of `unit`
    abstracted over the scheme's variables). The rule tells these calls from others by a mark, not by trust: Translate
    marks its applications of open constructors (a flag, or a primitive of their own as E6 suggests), and M1's encoding
    is known by its shape, a call of the local function bound just before it [inferred: the agent settles the mark].
  - UnitMid's and UnitBasis's versions rise if the stored Mid changes (`lib/compiler/driver/unitmid.sml:22`,
    `unitbasis.sml:82`) [inferred: a cast's target type is stored].
* **What does not land:** dependent types in Mid (D12 C); the rule after every pass (a pass may make a sound scheme over
  a non-value: E6 saw one after five passes).
* **Starts from:** the value-restriction report of `results/E6/e6-cse-and-vr.v2.patch` (its `midlint.sml` part only).
* **Rests on:** D9 B, D12 B.
* **Done when:** `tests/compiler/lint-rules.sml` has a case for each sanctioned form accepted, a scheme over a `ref`'s
  allocation refused, a scheme over a call of an unsanctioned function refused, `any` made other than by a cast refused,
  and `unreachable` at two result types; the four front ends' tiers pass at `RUNE_LINT=2` with the rule on; a
  whole-program compile's bytes are unchanged (no cast to `unit` survives Shake: E2); the `compile-*-units` budgets hold
  (`tests/perf/compile-funapp-units.budget` and its kin).
* **Touches:** `lib/compiler/core/ty.sml`, `lib/compiler/elab/types.sml`, `lib/compiler/core/midtext.sml`,
  `lib/compiler/core/midlint.sml`, `lib/compiler/core/irrules.sml`, `lib/compiler/core/translate.sml`,
  `lib/compiler/backend/lower.sml`, `src/isa/prims.sml` and what `make isa` generates,
  `lib/language/haskell/coretomid.sml`, `lib/compiler/driver/unitmid.sml`, `lib/compiler/driver/unitbasis.sml`,
  `tests/compiler/lint-rules.sml`, `tests/ir/`, `docs/ir.md`.

### M3. Representations for join points' parameters (D13 B; size, about 80 lines [estimate]; after none)

* **What:** Lower's `joinOf` (`lib/compiler/backend/lower.sml:958-969`) gives each parameter of a join point its type's
  representation (`:964` gives only the type), as a loop head's parameters get theirs (`:449`). D5's switch is E3's
  `RUNE_JOINREP`, for the landing commit. The change proper is one `setRep`; the rest of the size is its tests in
  `tests/ir/`, the switch and the budgets [estimate].
* **What does not land:** the Regs hint (D11).
* **Starts from:** the `joinOf` hunk of `results/E3/joinrec-loopify.patch` and its switch.
* **Rests on:** D13 B, D5.
* **Done when:** D5's gate; `levels/rt.*` and `levels/basis.*` pass with it, which E3 did not run; the MLton benchmarks'
  counts at least E3's (-0.76% by geometric mean); LowShapes and RegVerify accept every program of `check-levels`.
* **Touches:** `lib/compiler/backend/lower.sml`, the budgets, `docs/ir.md` (*Low*).

### M4. `JoinRec` in Mid and below (D3 B; size, about 600 lines [estimate]; after M3)

* **What:**
  - **The form.** `JoinRec of label * (var * Ty.ty) list * exp * exp` beside `Join` (`lib/compiler/core/mid.sml:69-70`):
    one label, in scope in its own body and in the scope. MidLint checks the label's scope and that every jump to it is
    a saturated tail jump (`midlint.sml:573-588` for `Join`); MidText prints and reads `(joinrec jN (ps) body scope)`;
    MidCodec gives it a tag of its own, in `tools/codecs/compiler.sml`, from which `make codecs` generates MidCodec's
    parts (`Makefile:759-765`); MidCanon renumbers it; UnitMid's version rises (5 to 6,
    `lib/compiler/driver/unitmid.sml:22`).
  - **The walkers.** Shake, Lift, Workers, Refs, Expand, Results and Fault take it in an arm each (58 lines in E3).
  - **Simplify, conservatively.** A `JoinRec` that nothing jumps to goes; one whose body never jumps to itself becomes a
    `Join`; its body is not inlined at a jump, its parameters are not flattened, and `simpJoin`'s placing of a join
    jumped to once (`simplify.sml:1586-1594`) never takes it.
  - **Lower.** The scope first, then the head and the body, so that the body's jumps are the back edges; what the body
    reads of variables bound before it is carried round the loop as extra parameters of the head, so that only a head's
    parameters cross a back edge (`lib/compiler/backend/regs.sml:4-17`, `stack.sml:9-14`); a virtual tuple is carried as
    its parts; the head's parameters get their types' representations.
  - **LowShapes.** A loop head keeps what holds on every way in from before it, and a parameter that every jump back
    passes on unchanged keeps its forward arguments' tags (`lib/compiler/backend/lowshapes.sml:646,704`; 42 lines in
    E3). In the baseline a loop head is a function's entry, where nothing is known.
  - No pass makes a `JoinRec` yet; the tests write them in Mid text. M4 is built first but lands with its first user,
    M5, or M7 or M8 if M5 stops: without one the form has none, against *Constraints*' rule of two users [inferred].
* **What does not land:** a group of mutually recursive join points; general loop liveness in Regs and Stack (D11); any
  pass that makes a `JoinRec` (M5, M7, M8).
* **Starts from:** `results/E3/joinrec-loopify.patch`: its form, walkers, Simplify's arms, Lower and LowShapes hunks.
* **Rests on:** D3 B, D5.
* **Done when:** `tests/ir/` has `JoinRec`s in Mid text (a loop carrying values, one nested in another, one under a
  handler, one whose body never jumps back) through every pass at `-O0` to `-O2`, round-tripped through MidText and the
  codec, on both targets and tier 2; `lint-rules.sml` refuses a jump to a `JoinRec` from outside its scope and a jump
  that is not a tail; the compiler's output and `tests/perf`'s are the same bytes, since no pass makes one.
* **Touches:** `lib/compiler/core/mid.sml`, `midlint.sml`, `midtext.sml`, `midcodec.sml`, `tools/codecs/compiler.sml`
  and what `make codecs` generates, `midcanon.sml`, `simplify.sml`, `shake.sml`, `lift.sml`, `workers.sml`, `refs.sml`,
  `expand.sml`, `lib/compiler/backend/results.sml`, `fault.sml`, `lower.sml`, `lowshapes.sml`,
  `lib/compiler/driver/unitmid.sml`, `tests/ir/`, `tests/compiler/lint-rules.sml`, `docs/ir.md` (*Mid*, *Low*).

### M5. Loopification (D4 B; size, about 500 lines [estimate]; after M4)

* **What:**
  - **Rule A.** A self-recursive function of the top level whose self calls are all saturated tail calls outside a
    handler, and which is called once from outside, is put at that call as a `JoinRec`; a call that is not a tail call
    gets its continuation as a `Join`. It goes through the inline-once table (`simplify.sml:818,2156-2163`), on whole
    programs (`Pass.whole`), from `-O1`.
  - **Its guards,** four found by a regression in E3 and one by design: a `ref` parameter (left to Refs, by design); a
    static parameter of function type (left to specialisation: `peek`'s 1,128 bytes become 1.28 GB without it); a call
    not in tail position of a loop that returns a datatype (results-in-globals' return is lost to a join parameter:
    `wc-input1` 3,000,000 objects more); a call from a small function (stale inline entries copy the loop). The guard on
    a call from a top-level definition is measured again and dropped if E3's finding holds (within noise with the final
    prototype).
  - **Inline-once after specialisation.** Simplify's table of functions called once is built before specialisation
    (`simplify.sml:2154-2165`), so the copies it makes are never inlined (E2: 944 functions at Lower, 3.0% of the
    bootstrap's function entries); it is built again after. Stale inline entries (`:2147-2154`, `:2196-2202`) are
    refreshed, and the small-function guard is measured again afterwards.
  - A `loopify:` statistics line, as E3's.
* **What does not land:** rule B, the small Fluet-Weeks; the Regs hint; GHC's rule before Lift; contification by
  dominators (D11).
* **Starts from:** `results/E3/joinrec-loopify.patch`: rule A and its guards, without rule B and the hint.
* **Rests on:** D4 B, D5.
* **Done when:** D5's gate; rule A's own compile cost measured (E3 infers +0.26% of the bootstrap); tier-2 times of the
  MLton benchmarks on a quiet machine with rule A alone keep `mandelbrot`'s gain (`tsp`'s is an indication: its rounds
  overlapped) and show nothing slower beyond noise, and if they do not, the milestone stops and D4 goes back to the
  owner; `tests/ir/` has a program for each guard, left alone, and one for each case rule A takes; rhc's tiers green,
  which E3 did not run (rule A reaches rhc's whole programs); the budgets updated.
* **Touches:** `lib/compiler/core/simplify.sml`, `tests/ir/`, the budgets, `docs/ir.md` (*The optimisations of Mid*),
  `docs/performance.md`.

### M6. Results-in-globals' values in the return area (D6 E; size, about 600 lines [estimate]; after none)

* **What:**
  - **Two register instructions.** `RETN n s...` returns several values; `RESULTX d i` reads the i-th after a known call
    (`src/isa/regs.sml`), with what `make isa` generates in the same commit: the bootstrap compiles
    `lib/compiler/backend/regs.sml` before `make isa` has made a new instruction (E4).
  - **The return area.** The values after the first travel through `rets` in `struct VM` (`runtime/vm.h`), 16 at most; a
    function of more is not chosen and returns its tuple. Concurrent-runtime's D42 is not decided (2026-12-16), so the
    area is `struct VM`'s: one VM's today, a worker's when there are workers, where D42 can take it as its home rather
    than build its own `SETSLOT` and `SLOT`.
  - **The JIT** reads and writes the area as the interpreter does (`runtime/register/jit/emit.c`). runeopt compiles
    stack bytecode only and takes nothing but `struct VM`'s new offsets.
  - **Low.** `Extra i` and `ReturnN` (`lib/compiler/backend/low.sml`), which LowLint checks (an `Extra` follows a
    `CallK`; a `ReturnN` has 2 to 16 values); Lower makes them where results-in-globals sets and reads its slots today
    (`lower.sml:575-587,706-714,909-936,1000-1027`), and the datatype slots are no longer set at the start. The stack
    target keeps its globals; that it never has workers is concurrent-runtime's inference in its M5, not a decision.
  - **The condition first** (D6), in `lib/compiler/backend/results.sml`, with the cap of 16: write only the fields some
    call reads, as results does, and do not return again at a tail call inside a handler.
* **What does not land:** several values in Mid (D6 B, C); results per unit (D11); rscheme's changes (M7).
* **Starts from:** `results/E4/multiret-full.patch` (18 files with the generated ones; `multiret.patch` is the
  hand-written part).
* **Rests on:** D6 E.
* **Done when:** D5's gate; the bootstrap's tier-2 count no worse than with globals (E4's prototype: +0.34%), the MLton
  benchmarks where results acts at least E4's gain (0.60-1.71% on six of them; `simple` and `tsp` level);
  `lint-rules.sml` refuses an `Extra` that does not follow a `CallK` and a `ReturnN` of one value or of more than 16;
  JIT oracles and the stack target unchanged; with concurrent-runtime merged, its E9 programs right on 2 to 8 workers
  with results on.
* **Touches:** `src/isa/regs.sml` and what `make isa` generates, `runtime/vm.h`, `runtime/register/jit/emit.c`,
  `lib/compiler/backend/results.sml`, `low.sml`, `lower.sml`, `lowlint.sml`, `regs.sml`, `stack.sml`,
  `tests/compiler/lint-rules.sml`, `docs/bytecode.md` (`:565-584`), `docs/ir.md` (`:1420`).

### M7. rscheme takes what Mid gives (D10, D7 A, D6; size, about 450 lines [estimate]; after M4 for its join points)

* **What:**
  - **A `Flo` fast path** in `emitFixArith2` and `emitFixCmp2`: two `Flo` operands go to `real_add`, `real_lt` and the
    rest inline (`lib/language/scheme/lower/scm_to_mid.sml:869-907`; E5: `sumfp` -90.58% of instructions, `mbrot`
    -87.14%, for 1.3-1.6% more compile per kernel).
  - **The support library imported as known functions** (`isFun = true`, `scm_to_mid.sml:452-462`; E5: 1.4-5.4% fewer
    instructions on six of the seven kernels, `sum` level), so that `errFlag`'s poll after a slow primitive or a known
    call (`:803-842`, `:1813-1817`) is a known call; then a direct read of the flag's `ref` (E4).
  - **`values` fused beyond a literal producer:** ScmOpt's `fuseCWV` takes only a literal zero-argument producer whose
    every tail is `values` or a single value, though any consumer (`lib/language/scheme/lower/scm_opt.sml:500-532`,
    `:550-576`); a procedure whose every return gives n values feeds a consumer of n through a direct twin that returns
    a tuple (E4).
  - **A named `let` as a `JoinRec`:** ScmToMid makes one when the loop is called once, from outside by a tail call, and
    every call in its own body is a saturated tail call (E2: 23 in the library, 8 in the 26 programs of the kernels and
    E5; 111 and 20 if the call from outside may be any call), kept only if the r7rs kernels gain at tier 2.
* **What does not land:** fixnums as immediates (D7 A); per-unit lowering, a binary unit IR, `Proc0..4` (D11).
* **Starts from:** the `scm_to_mid.sml` part of `results/E5/e5-census-and-rscheme.patch` (`RUNE_MP_FLO`,
  `RUNE_MP_ISFUN`).
* **Rests on:** D10, D7 A, D6 (D or E).
* **Done when:** `make test-rscheme` (`Makefile:987`) green; E5's kernels' counts reproduced; tier-2 times of the r7rs
  kernels for the named `let`; SML's output the same bytes.
* **Touches:** `lib/language/scheme/lower/scm_to_mid.sml`, `scm_opt.sml`, `tests/scm/`, `docs/rscheme.md`,
  `docs/plans/language/scheme.md` (its list, `:529-535`, answered item by item by its own numbering, which is not the
  brief's: scheme.md has seven items and puts multi-value returns fourth).

### M8. rprolog takes what Mid gives (D10; size, about 300 lines [estimate]; after M4 for its join points)

* **What:**
  - **The support layer's path.** `resolveUnitPath` (`lib/language/prolog/lower/support_abi.sml:157-166`) tries the
    file's name in the layer's directory before the joined path, and joins with `OS.Path.concat`, as rscheme's twin does
    (`lib/language/scheme/lower/support_abi.sml:159-172`): today rprolog compiles nothing outside its tree's root (E7).
  - **A predicate's blocks as its join points.** WamToMid makes a block that only its predicate tail-calls a join of
    that predicate (E2: 110 of the 144 functions M10's rule finds in what every program carries), and the runtime's
    loops called once `JoinRec`s (E2: 23, 20 of them by GHC's rule); each kept only if rprolog's E5 and E6 programs gain
    at tier 2.
* **What does not land:** the 16-bit stamp (refused, D7); `Var` as the `ref` (D11); returns across units, which wait for
  Prolog's modes (D6, D11).
* **Starts from:** no prototype.
* **Rests on:** D10.
* **Done when:** `make test-rprolog` (`Makefile:952`) green; a test that compiles from outside the tree's root; tier-2
  times of the E5 and E6 programs; SML's output the same bytes.
* **Touches:** `lib/language/prolog/lower/support_abi.sml`, `wam_to_mid.sml`, `tests/pl/`, `docs/rprolog.md`,
  `docs/plans/language/prolog.md` (its lists, `:615-623`, `:897`, answered item by item).

### M9. The close (D11, D8 A; documents; after M1-M8)

* **What:** the campaign's tiers once on the merged tip (`make check`, `check-levels`, the four front ends' tiers,
  `perf-check`); `docs/ir.md`, `docs/performance.md` and `docs/bytecode.md` as the milestones left them; *At the close*
  written: what landed, what moved, and the hand-over to ir-and-optimization (D11's list with each figure and patch,
  E6's prototype for D8).
* **Done when:** the tiers green; *At the close* written; *Status* filled in.

## Testing

**What there is.** `test-ir` (171 tests in E3's tree; `tests/ir` holds 77 programs at the pin) runs Mid text and dumps
through the passes; `check-levels` (`Makefile:1770`) compiles `levels/rt.*`, `levels/basis.*` and the perf programs at
every level under the lints; `tests/compiler/lint-rules.sml` holds the lints' rules, each refused where a program breaks
it by hand and accepted where one comes near it; the JIT oracles (`tests/runner/oracles.sml`) compare engines; the four
front ends have their tiers (`test-rprolog`, `Makefile:952`; `test-rscheme`, `:987`; rhc's under `tests/hs`);
`tests/perf` holds the count budgets that `perf-check` (`:2310`) enforces. `--mid-roundtrip` and `RUNE_LINT=2` put every
program through MidText and every lint.

**What the milestones add** (each under its *Done when*):
- Mid text for each new shape: an impredicative type argument (M1), `any` and `unreachable` (M2), `JoinRec`s nested,
  under a handler and never jumped back to (M4), a program per loopification guard (M5).
- Lint rules: a forall nested in one that binds the same variable (M1), each sanctioned form of the value restriction
  and a refused one (M2), a jump into a `JoinRec` from outside (M4), `Extra` and `ReturnN` (M6).
- Programs that run: E1's rank-N programs and GHC's rank-N tests that now pass (M1); rprolog from outside its tree's
  root (M8).

**The gate** (D5). A switch that gives the baseline's bytes on `tests/perf`, the MLton benchmarks and the compiler, for
the landing commit; the fixpoint as stage 3 equal to stage 4 of the `@boot` compile, since the `make` build of
`bin/rune.rbc` uses other options and its stage 2 is not comparable (E3); `check-levels` and `test-ir` green; no budget
exceeded. Counts that rise are allowed when tier-2 times show the change pays: interpreter counts guard against
regressions, they do not measure a change that moves work between calls and jumps (E3).

**Tier-2 times.** On a quiet machine (no other campaign's jobs), pinned with `taskset`, best of five alternating rounds,
the rounds' spread reported; a claim needs rounds that do not overlap. E3's times were taken at load 9-17 and are
indications only.

**Not covered by the experiments, so covered by the milestones:** the stack target's counts under `JoinRec` (E3 checked
its outputs only); rhc's programs under loopification (E3 did not run them, and rule A reaches rhc, which compiles whole
programs: E3); `levels/rt.*` and `levels/basis.*` with join parameters' representations (E3).

## Relation to the other plans

- **haskell2010** (`docs/plans/language/haskell2010.md`). Merged into master before this roadmap begins. Its D37 (b) put
  rank-N types in Mid and kept Mid predicative for the decidability of inference (`:9663-9672`); D1 answers that reason.
  M1 lifts the limit the owner listed (`:12326-12327`). Its status row (`:240`) counts "28 of 31 compile" from the suite
  that only type-checks, and some forms it says are refused at `-O0` and `-O1` are refused at `-O2` too (E1); M1
  corrects it.
- **ir-and-optimization** (`docs/plans/performance/ir-and-optimization.md`). Still a brief, and it comes after this
  roadmap. This one takes only what every surveyed IR has, and hands over representation, effects and CSE, loop
  liveness, contification beyond loops called once and the Regs hint, each with its figures and patch (D11, M9). Its
  plan for Rune's own language (`:31-34`: rank-N types and laziness) is D1's case for SML.
- **concurrent-runtime** (branch `concurrent-runtime`, `ebdbb6cfc2`, not decided). Its W11 and D42 find
  results-in-globals unsound with two workers; M6 builds its D42 A once for both roadmaps. If it decides D42 otherwise,
  D6 reopens.
- **functors-units** (`docs/plans/functors-units.md:2842-2866`). Its D3 C, rank-2 fields in Mid, was not recommended;
  Mid's rank-N types already allow them, and D1 does not decide it. M2 makes `any` the target of its casts.
- **haskell98** (`docs/plans/language/haskell98.md:5728-5734`). Its D9 built multi-value returns as M30 and the owner
  declined them; D6 keeps that answer for Mid's form, and E4 measured what M30 did not.
- **middle-end** (`docs/plans/middle-end.md:652-685`, `:1283-1286`). Its D1 planned contification by dominators and M10
  counted 12 functions for it; E2 counts 95 by M10's rule at the pin, 67 of them not loops; D4 leaves dominators to
  ir-and-optimization.
- **performance** (`docs/plans/performance.md:2361-2363`, `:1951`). It names join points that jump to themselves as what
  MLton's contification needs (D3), and multi-value returns in Mid and Low as complexity left for its row 10 (D6).
- **The JIT** (`docs/plans/jit.md:2347-2357`). Unboxed arguments across known calls, not built, would give every known
  call what loopification gives a loop called once (D4).
- **heap-layout.** Its D3 C rotation and D4 C's pointer bits leave no free bit pattern, so immediates for small
  constructors must be type-directed (E5); D7 hands them on.
- **scheme and prolog** (`docs/plans/language/scheme.md:529-535`, `docs/plans/language/prolog.md:615-623,897`). Their
  lists are this roadmap's brief, which numbers rscheme's items as ir-and-optimization's six, not as scheme.md's seven;
  M7 and M8 answer scheme.md's and prolog.md's lists item by item, by their own numbers.
- **linting** (`docs/plans/correctness/linting.md:5071-5075`). Its 39.3% for MidLint after the optional passes was
  measured at an older commit; E7 finds 46.1% at the pin.

## Risks

- **A loopification that pays only on a loaded machine.** E3's times were taken at load 9-17, with rule B and the hint
  on. If rule A alone does not keep them on a quiet machine, M5 stops and D4 goes back to the owner; M3 stands without
  it; M4 then waits for M7's or M8's verdict on their join points, since without a pass that makes a `JoinRec` the form
  has no user [inferred].
- **Guards found by regression, not by proof.** Four of rule A's five guards were found because something got worse, and
  the `ref` guard by design (E3); a sixth may exist. The switch, the fixpoint and `check-levels` catch a wrong program;
  only the budgets and the tier-2 times catch a slower one, and only on the programs they cover.
- **A new form in fourteen files.** Each walker's arm can get a label's scope wrong. The compiler's warnings of
  non-exhaustive matches find the sites (E3), and M4's tests put every shape through every pass and `--mid-roundtrip`.
- **Impredicative substitution.** A substituted forall can bind the variable of one it lands in, which `Ty.under` does
  not rename (`lib/compiler/core/ty.sml:827-840`); M1 fixes it [estimate: 3 lines]. A pass that needs monotypes and keys
  on `Ty.id` makes a duplicate copy, not a wrong program [inferred]; E1 found no pass that relies on monotypes.
- **D6 E before concurrent-runtime decides.** If that roadmap chooses another option for its D42, M6's two instructions
  are redone or removed. The register set's instructions must land with what `make isa` generates, in one commit (E4).
- **Front-end changes that may not pay.** M7's named `let` and M8's joins are not prototyped; each is kept only if tier
  2 gains.
- **A sound program refused.** The value restriction's list of sanctioned forms is explicit; a new front end's sound
  form is added to it with a test (D9).
- **The switches' own cost.** E3's prototype read its switches with `getEnv` at each join point and each function, 31 MB
  more allocation in the bootstrap [inferred]. A landing commit's switch is read once.
- **Lines move with the haskell2010 merge.** The citations are against the pin, the haskell2010 tip; an implementing
  agent opens each again on master.

## Measuring

- **Counts.** `runevm --count` on the register VM's interpreter gives instructions, bytes and objects, and is
  deterministic but for the bootstrap, whose runs differ by under 0.0004% (E6). Tier 2 is `perf stat -e instructions:u`
  of `--jit=all --jit-tier=2`, pinned with `taskset`, least of five.
- **Compile cost.** `--pass-stats=count` per stage; the bootstrap against `tests/perf/bootstrap.budget`.
- **Summaries.** A summary over a benchmark set names what it is: a geometric mean of the programs' changes, or the
  change of the sum, which the large programs dominate. The two differ in sign for loopification's code size (E3's *on*:
  -0.20% in sum, +0.05% by geometric mean), so a milestone reports both (`results/E3/scripts/mlton-summary.py`).
- **Shapes.** The census client (`results/E2/census.patch`, a measuring tool never to be committed) counts what each
  pass leaves: loops called once, Fluet and Weeks's functions, Let-schemes, casts, repeated pure steps. Applied to a
  milestone's tree, it shows whether the milestone took what the experiments counted.
- **Times.** As *Testing* says: a quiet machine, pinned, best of five alternating rounds, the spread reported.

## At the close

Written 2026-12-16 on branch `mid-proposals` (not pushed: no push was asked for). Its code is that of `060077813f`, the
merge of M4 and M5; the commits after it change compiler mutant M01's text and this document. Each milestone was
implemented by an agent in its own worktree, tested there, and merged by the lead, who ran one `make check` per merge,
with `check-levels` (D5) for each merge that touched the compiler and the front ends' tiers for M7a's and M8a's, which
touched only rscheme and rprolog. The raw outputs, the agents' progress files and the scripts are under
`~/.cache/claude-rune-drafts/mid-proposals/impl/`.

The campaign's tiers ran once, on `060077813f` (`impl/checks/m45.log`) [counted]:

| Tier | Result |
|---|---|
| `make check` | 12,970 pass, 1 fails: compiler mutant M01's text, which M5 moved; re-pointed after (`ca974bd2d3`; its preparation and M01 pass, 17 of 17) |
| `check-levels` | 444 of 444 |
| `make test-rhc` | 314 of 314 |
| `make test-rscheme` | 91 of 93: `scm/unit/eval_layer` and its `@short`, which fail before this roadmap (*Found on the way*) |
| `make test-rprolog` | 24 of 24 |
| `make check-campaign` | 60,168 pass, 416 skipped, 3 fail: the same three |

### What landed

| Milestone | Merge | What | Figures |
|---|---|---|---|
| M1 | `7aee4b18ed` | Mid impredicative: MidLint's forall test on type arguments gone, a substitution renames where it puts a forall under a binder of the same variable; rhc's lazy slots of a forall's type and its polymorphic results (a Let at a scheme) | 27 of GHC's 28 rank-N tests compile and run (with E1's measuring hook, not landed); SML's bytes unchanged [counted] |
| M2 | `2937942960` | `any` (`Types.anyTycon`), `unreachable`, casts through `any` (a cast into `any` is no instruction in Lower); the value restriction checked where the front ends hand Mid over | UnitMid 6, UnitBasis 26; rhc's bytes the baseline's on 720 of 723 programs, the other 3 existentials differ in representations only; `@boot` +0.031% [counted] |
| M3 | `d79631e450` | representations for join points' parameters | MLton's benchmarks -0.76% instructions by geometric mean (interpreted), `@boot`'s compile -1.50%; 28 budgets re-based [counted] |
| M6 | `1748711932` | results-in-globals' values in a return area of 16 in `struct VM` (`RETN`, `RESULTX`; Low's `ReturnN` and `Extra`) | D6's condition held: the bootstrap at tier 2 -0.38% (31,193.9M to 31,073.9M instructions); MLton's benchmarks -0.63% to -1.73% at tier 2 [counted] |
| M7a | `35492c7c42` | rscheme: a `Flo` fast path, the support library as known functions, `values` fused beyond a literal producer | `sumfp` -90.59%, `mbrot` -87.27%, `nboyer` -21.49%, `puzzle` -12.05%, `gcbench` -9.74%, `wc` -7.29% instructions [counted] |
| M8a | `961120b3b9` | rprolog finds its support layer from any directory (E7's `InvalidArc` reproducer); `prolog.md`'s lists answered item by item | the reproducer compiles and runs [counted] |
| M4, M5 | `060077813f` | M4: `JoinRec`, a recursive join point, in Mid (MidLint, MidText, MidCodec's tag 10, every pass's arms) and below (Lower carries what a loop's body reads as extra head parameters; LowShapes keeps a head's facts); M5: rule A, a self-recursive function of the top level called once, put at its call as a `JoinRec`, under seven guards, two of them for tier 2 (a parameter of type `real`; at most four general registers) | MLton's benchmarks at tier 2: `mandelbrot` -34.99%, `simple` -0.34%, `nucleic` -0.02%, the other 38 the same bytes; the compiler the same bytes; UnitMid 7, UnitBasis 27 [counted] |

### What did not land, and why

- **M7b, a named `let` as a `JoinRec`** (`impl/m7b/m7b-named-let-joinrec.patch`). The 20 r7rs kernels' own run is the
  same on 13 and up to 12,000 instructions more on the other 7; tier 2 moves -0.02% to +0.01% of the whole process
  [counted]. Lower already makes a named `let`'s self tail calls a loop: a loop entered by one tail call gains nothing
  from a `JoinRec`.
- **M8b, a predicate's blocks as joins** (`impl/m8/m8b-joins-prototype.patch`): tier 2 +0.10% to +0.18% [counted]. The
  hot predicates have no such blocks; the library's functions grow.
- **M8c, WamToMid's local loops called once as `JoinRec`s** (`impl/m8c/m8c-loops-as-joinrecs.patch`): 21 per program,
  all on cold runtime paths (`pl_acyclic_go`, `pl_ground_go`, ...); the programs' run +6 instructions, rprolog's
  compile +1.4% [counted]. The hot loops (`pl_deref`, `pl_trail_undo`) are top-level functions, which only M5's rule A
  reaches.
- **SML's `functor_cast` and `dynamic_cast` into `any`** still lower to an instruction: one line in Lower, but it moves
  SML's `--units` bytes and would need D5's switch.
- **Rule A as M5 wrote it, without the two tier-2 guards** (`impl/m5/m5-as-built-6d914a260d.patch`): eight of MLton's
  benchmarks 1.0-3.6% slower at tier 2 than without it (`tensor`, `mlyacc`, `fft-realarray`, `fft`, `vliw`, `hamlet`,
  `ratio-regions`, `lexgen`) [counted]. The cost is inferred to be the JIT's larger code for the function a loop is
  put in: `vliw`'s tier-2 code is 16% larger, and its loop alone costs nothing under `--jit=all` [counted; the cause
  inferred].
- **The inline-once table counted again after specialisation, and stale inline entries refreshed** (the same patch).
  The recount took 3.4% more tier-2 instructions on the compiler's own compile and about 10% more on
  `matrix-multiply` and `tensor`; the refresh took 65% more on `vector32-concat` [counted]. Their gains go with them:
  `vector64-concat` -17.8%, `model-elimination` -13.8%, `psdes-random` -8.5%, `checksum` -5.9% [counted].
- **Rule A for Prolog's runtime:** as landed it takes no loop without a `real`, so it does not reach `pl_deref` or
  `pl_trail_undo`, which M8c found are the hot loops [read].

### What moved

- **Budgets.** M3 re-based 28 (measured + measured div 10, instructions only, where it lowered the count); M6 its own,
  and its merge took the lower of each of 20 budgets both had changed; M5 as landed changes none.
  `tests/perf/intinf_fact.budget` was lowered by M3 from a run without `RUNEVM_INTINF=sml` and restored
  (`437b78c237`): `make check` exports it (`Makefile:2619`) and counted 69,278 at M3's merge.
- **Versions.** UnitMid 5 to 6 and UnitBasis 25 to 26 (M2), then to 7 and 27 (M4: MidCodec's tag for `JoinRec`, which a
  basis writes in the bodies of functors and of functions to be inlined).
- **Compiler mutants L07 and M01** point at the code M6 and M5 moved: L07 at the return area's read of a datatype's
  results (`678e705f8c`), M01 at the plain inline copy, which M5 split from a loop's (`ca974bd2d3`).

### Departures from the milestones as written

- **M1:** the front end's delivery compares texts with foralls' variables renamed (`sameTy`), not `Ty.equal`, because
  Core to Mid has only texts; a third gap was fixed in about 45 lines; `tc158`'s twin uses `\c -> const c`, because
  rhc's checker refuses `\c _ -> c` against `u -> forall x. x -> u`, which GHC accepts (a checker limit, not M1's).
- **M2:** casts into `any` are free only from rhc's and Mid's own casts, not SML's (above).
- **M4:** a jump that is not a tail call cannot be written in Mid, so M4 has no form for it.
- **M6:** the area's bound of 16 values also holds on the stack target, so that the register oracle sees both VMs
  allocate alike (`wide17`).
- **M5:** D4's condition did not hold cleanly. On the quiet machine's wall times `mandelbrot`'s gain held (-38.6%) and
  nothing was slower beyond the 10-20% spread of the times, but the tier-2 instruction counts, which agree to 0.001%
  between rounds, showed the losses above; and the compiler built with all of M5 ran its own compile in 1.95% more
  tier-2 instructions [counted]. The milestone stopped and D4 went back to the owner, who chose one bounded round to
  find guards: no MLton benchmark more than 1% slower than without M5, the compiler no slower, `mandelbrot`'s gain kept.
  The round met them by the two tier-2 guards and by dropping the recount and the refresh. The guards were set on the
  41 benchmarks they were then judged by, and rule A takes four loops among them and none in the compiler: that it
  helps SML beyond loops of reals like `mandelbrot`'s is not shown [inferred]. The guard on a call from a definition of
  the top level stays: without it `tests/perf`'s `real_nbody` ran in 26.6% more instructions at tier 2 [counted].

### Found on the way

- `@boot`'s instruction count follows the compiler's identity in `build/config.sml`: the same sources count
  2,601.4M with one config and 2,694.9M with the config of two hours before (+3.6%); `--no-cache` changes neither
  [counted]. Compare `@boot` counts only between compilers built with one config. Cause not traced.
- M6: the tier-2 count of one binary is bimodal in some sessions (-2.6%), the same in tiering, collections and
  children [counted]; cause not found.
- `scm/unit/eval_layer` fails before this roadmap: 46 delta units against a limit of 45, on both targets [counted].
- `mutants/listpair` 5 and 7 survive, before and after every milestone.
- `RPROLOG_TEST_COMPILE` is set by no runner.
- R7RS programs whose top level is boxed miss M7a's `values` fusion.
- `pidigits` of `tests/perf/mlton-bench.txt` does not compile, with or without M5.
- `pl/ext/ext_tabling`'s compile under a 30 s timeout fails at a load of 10-14.
- Timing at this machine's usual load spreads 10-20% within one setting: wall times cannot resolve the 1-4% that
  tier-2 instruction counts show deterministically (M5's condition).

### Handed over

- **To ir-and-optimization** (D11, D8 A), each with its figures in *The experiments* and its patch under
  `~/.cache/claude-rune-drafts/mid-proposals/results/`:
  - representation (E5's census, `E5/e5-census-and-rscheme.patch`; 47-bit fixnums; unboxed single-constructor
    datatypes; polymorphic constructors over tuples; Prolog's `Var` as the `ref`);
  - effects and CSE (E6, `E6/e6-cse-and-vr.v2.patch`: 0.48% off the compiler's run, 0.87% off MLton's benchmarks, for
    2.6-4.0% more compile) [counted];
  - results-in-globals' datatype half (0.30% at tier 2 on the compiler, 2.50% on `hamlet`, E4) and results per unit for
    functions a unit does not export;
  - general loop liveness in Regs and Stack, and E3's Regs hint (+0.95% of compile for -0.04%);
  - GHC's rule before Lift and contification by dominators, neither prototyped;
  - M5's rule A without its tier-2 guards, the recount after specialisation and the refresh of stale inline entries,
    with the figures above (`impl/m5/m5-as-built-6d914a260d.patch`, and the round's `m5-fix-round-4d910fb92c.patch`):
    what makes a loop cost tier 2 more than it saves is the question; `JoinRec` itself is in Mid for any rule that
    answers it.
- **To the JIT's plan:** unboxed arguments across known calls (`docs/plans/jit.md:2347-2357`).
- **To rscheme's and rprolog's lists:** per-unit lowering and a binary unit IR; closure flattening and `Proc0..4`;
  Prolog's mode analysis before any cross-unit return.
- **To rhc's list:** reading its Mid back from text (38-43% of a compile, E7); `tc146`'s kind error; the library gaps
  that refuse 6 of 29 nofib programs.

### After the close

Asked by the owner on 2026-12-17, and done on this branch after M9:

- **`scm/unit/eval_layer`** (`d1e8261a6e`). The eval layer's 46th unit is the basis's seal of `CharArray`
  (`lib/basis/seal_chararray.sml`), which the networking roadmap added on 2026-12-14; the eval layer takes it as it
  takes the basis's other seals that the support layer does not. The bound is 46; both of its tests pass [counted].
- **The settings of the optional optimisations, and `--loopify`** (`fbaab5b626`). One record, `MidOptions`
  (`lib/compiler/settings.sml`), holds what a front end may say of the optimisations from Mid down besides the level and
  `--passes`. Rune, `rhc`, `rscheme` and `rprolog` hand it the arguments they do not know, take its lines for their
  `--help`, and put its fields that are not their defaults in their store keys. Its first field is rule A's mode,
  `--loopify=off|auto|on` (`docs/ir.md`, *The optional optimisations' settings*):
  - `auto`, the default, is rule A as it landed: the 66 programs of M5's tables and MLton's 41 benchmarks compile to the
    bytes they had at `d1e8261a6e` [counted];
  - `off` puts no loop: it differs from `auto` on `mandelbrot`, `nucleic` and `simple` alone, by the bytes that M4 and
    M5 differed by (+74, +37, +55) [counted];
  - `on` drops every guard of what pays and keeps the one of a static parameter of function type, without which `peek`
    would allocate 1.28 GB. MLton's 41 benchmarks print and exit as at `off`; a compiler built with `on` compiles
    `@boot` to the default compiler's bytes [counted]. It takes more loops than M5's rule A as built, which kept
    every guard but the two for tier 2, and it has neither the recount nor the refresh: a setting to measure by.

  Rule A needs a whole program, so the flag changes Rune's code without `--units`, `rhc`'s link and
  `rprolog --standalone`; `rscheme`, and `rprolog` with its support layer, compile a unit at a time and take the flag
  without effect.

  The merge's gate (`impl/checks/o.log`) [counted]: `make check` 12,976 pass, none fail; `check-levels` 444 of 444;
  `make test-rhc` 314 of 314; `make test-rscheme` 93 of 93; `make test-rprolog` 24 of 24.

## References

### Papers

- Anand, Appel, Morrisett, Paraskevopoulou, Pollack, Savary Bélanger, Sozeau, Weaver. "CertiCoq: A verified compiler for
  Coq." CoqPL 2017.
- Brady. "Idris 2: Quantitative Type Theory in practice." ECOOP 2021.
- Eisenberg, Peyton Jones. "Levity polymorphism." PLDI 2017.
- Elsman. "Double-ended bit-stealing for algebraic data types." ICFP 2024 (PACMPL 8, ICFP, article 239).
- Fluet, Weeks. "Contification using dominators." ICFP 2001.
- Kennedy. "Compiling with continuations, continued." ICFP 2007.
- Letouzey. "A new extraction for Coq." TYPES 2002.
- Maurer, Downen, Ariola, Peyton Jones. "Compiling without continuations." PLDI 2017.
- Odersky, Läufer. "Putting type annotations to work." POPL 1996.
- Paraskevopoulou, Li, Appel. "Compositional optimizations for CertiCoq." ICFP 2021.
- Serrano, Hage, Peyton Jones, Vytiniotis. "A quick look at impredicativity." ICFP 2020.
- Shao, Appel. "A type-based compiler for Standard ML." PLDI 1995.
- Shao, League, Monnier. "Implementing typed intermediate languages." ICFP 1998.
- Sozeau, Boulier, Forster, Tabareau, Winterhalter. "Coq Coq correct! Verification of type checking and erasure for Coq,
  in Coq." POPL 2020.
- Tofte, Talpin. "Region-based memory management." Information and Computation 132, 1997.

### Sources

Under `/home/ruud/reference`: `ghc` (commit `902339d`), `ocaml5` (OCaml 5.5.1), `mlton`, `smlnj`, `mlkit`, `ChezScheme`
(10.4.1), `racket`, `koka`. Under `/home/ruud/spec-ref`: `lean4`, `rocq`. OxCaml at commit
`5ebc7008fe1f5285934579debd3b0b61b4735c36` (`https://github.com/oxcaml/oxcaml`), a copy in the drafts'
`survey/oxcaml-src/`; Idris 2, Agda, CertiCoq, MetaRocq and Malfunction from their published repositories, with the
files read under the drafts' `survey/` (`dl-idris2`, `dl-agda`, `dl-certicoq`, `dl-metarocq`, `dl-malfunction`,
`dl-coqmalf`).

### Rune's plans this roadmap rests on

- `docs/plans/language/haskell2010.md`: D37 (b), M26a and M26b, the two limits, the standing gate.
- `docs/plans/middle-end.md`: D1 (contification as a pass), M10 (the count that left it unbuilt).
- `docs/plans/performance.md`: D8 (middle-end alternatives to multi-value returns), MLton's contification.
- `docs/plans/functors-units.md`: D3 option C, rank-2 fields in Mid.
- `docs/plans/jit.md`: what tier 2 unboxes, and what it defers to counts.
- `docs/plans/language/scheme.md`, `docs/plans/language/prolog.md`: the wishlists and the experiments behind them.
- `docs/plans/performance/ir-and-optimization.md`: the roadmap after this one.

## Appendix: defects

Found while writing this roadmap, at the pin. Each names what found it and where it goes.

| # | Defect | Where | Found by | Goes to |
|---|---|---|---|---|
| 1 | Simplify's `place` builds a join from a `Let` at a scheme and drops its type variables; latent, reproduced by `nothing3.hs` at `-O1` and `-O2` once limit 2 is lifted | `lib/compiler/core/simplify.sml:1722-1738` | E1 (`V_noguard`) | M1 |
| 2 | rhc's `deliver` compares types as text, and raises an uncaught `Fail` on alpha-equal types (GHC's `tc151` under D1 B or C) | `lib/language/haskell/coretomid.sml:842,874` | E1 | M1 |
| 3 | A third rank-N gap: a polymorphic variable used at no type (a newtype's constructor used as a value: E1's `nouse.hs`, GHC's `tc140`, `tc163`, `tc233`) | `coretomid.sml:764,772` | E1 | M1, if small |
| 4 | Limit 1's message says "rank 3 or more", but a rank-2 class method meets it, its dictionary holding the method lazily | `coretomid.sml:580-594` | E1 | M1 |
| 5 | rhc's refusals name no file: the message prints `#readCore opts`, empty for Haskell input | `src/rhc/main.sml:149-150` | E1 | M1 (the file; positions later) |
| 6 | `tc146`: a kind error of CoreLint's from the desugarer, at every level | rhc's desugarer | E1 | rhc's list (D11) |
| 7 | rprolog compiles nothing outside its tree's root: `resolveUnitPath` joins a path with a `/` in it and raises `InvalidArc` before its fallback | `lib/language/prolog/lower/support_abi.sml:157-166` | E7 | M8 |
| 8 | Simplify's table of functions called once is built before specialisation, so the copies it makes are never inlined (944 functions at Lower, 3.0% of the bootstrap's function entries; `rune -O2 --dump-before=lower` of MLton's `psdes-random`: `g34` called once from `g35`'s loop) | `simplify.sml:2154-2165` | E2 | M5 |
| 9 | Stale inline entries: a small function that grew keeps its old body [inferred at the pin; measured under loopification: 2.96% more output] | `simplify.sml:2147-2154,2196-2202` | E3 | M5 |
| 10 | LowShapes resets a loop head's facts and ignores its parameters' tags; latent, since every loop head is a function's entry at the pin | `lib/compiler/backend/lowshapes.sml:646,704` | E3 | M4 |
| 11 | A join point's parameters get a type and no representation, unlike a loop head's: a move per argument at every jump | `lib/compiler/backend/lower.sml:964` against `:449` | E3 | M3 |
| 12 | Results-in-globals returns a datatype only from a call, so a join parameter that takes one makes it (`wc-input1`: 3,000,000 objects more under loopification) | `lib/compiler/backend/results.sml:215-290`, `lower.sml:703-714` | E3 | M5's guard |
| 13 | Regs takes the lowest free register, so values passed back to a loop's head move each round (`hash_mod`'s `go`) | `lib/compiler/backend/regs.sml:163-176` | E3 | ir-and-optimization (D11) |
| 14 | haskell2010's status counts "28 of 31 compile" from the suite that only type-checks (as programs, with every value lowered, the pin passes 16 of 28), and says forms are refused at -O0 and -O1 that are refused at -O2 too (`rank3b`, `rank3c`, `method2`, `nothing2`, `nothing3`) | `docs/plans/language/haskell2010.md:240` | E1 | M1 |

## Appendix: prototypes

Every prototype is a patch against the pin under `~/.cache/claude-rune-drafts/mid-proposals/results/`, never committed;
each applies with `git apply` to a tree at `5029347373` (checked when this roadmap was written). The line counts are
`git apply --numstat`'s [counted].

| Experiment | Patch | Files | Lines | What it is | Milestone |
|---|---|---:|---|---|---|
| E1 | `E1/patches/V_a_nofn.patch` | 5 | +66 -37 | D1 C, limit 2's encoding with the `place` guard, the messages, `forallNewtype` without its box | M1 |
| E1 | `E1/patches/V_b.patch`, `V_c.patch`, `limit2-ii.patch` | 2, 2, 1 | +50 -13, +107 -31, +35 -2 | D1 B with D2 B; D1 A with D2 A; D2 B alone | none |
| E2 | `E2/census.patch` | 1 | +755 -6 | the census client in `midpipeline.sml` (`RUNE_MID_CENSUS`); a measuring tool (`E2/TOOL.md`) | none |
| E3 | `E3/joinrec-loopify.patch` | 18 | +753 -21 | `JoinRec`, Lower, LowShapes, rules A and B, the guards, the Regs hint, join representations, behind switches | M3, M4, M5 |
| E4 | `E4/multiret-full.patch` (`multiret.patch` by hand) | 18 (10) | +371 -43 (+246 -23) | `RETN`, `RESULTX`, the return area, `Extra` and `ReturnN`, results' transport | M6 |
| E5 | `E5/e5-census-and-rscheme.patch` | 2 | +79 -7 | the runtime's census of one-field constructors; rscheme's `Flo` fast path and known support | M7 |
| E6 | `E6/e6-cse-and-vr.v2.patch` | 3 | +396 -5 | effect summaries and a CSE of dominated pure steps (`mpcse`); the value-restriction report | M2 (the report); D8's hand-over |
| E7 | none | | | `--pass-stats=count` runs only | |

Each experiment's directory also holds its raw data, its scripts and a README that names every file and the command that
made it.
