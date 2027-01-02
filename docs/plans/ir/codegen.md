# Roadmap: a native back end of LLVM's class

**Rune's native code can run MLton's programs in three quarters of today's instructions, and the compiler in 0.88.** A
compile at `-O1` should then cost no more than now [inferred]; at `-O2` it costs a tenth more VM instructions [counted].
LLVM's whole `-O2`, given the same input, saves 15%. The prototypes of M5 to M8, M10, M11, M13 and the first step of M9,
together in one compiler, take 0.749 (median 0.771; loops 0.683, calls 0.799) of the instructions of the 49 programs,
and need no IR of LLVM's kind for it (E1, E7, E16) [counted; x86-64, one tree at the pin, nothing landed].

**What the brief asks for,** and the short answer:
- *Code of LLVM's and GCC's quality:* yes, by a few of their passes. Beyond selection, allocation and layout, the
  removal of what is computed twice is worth 3% on Rune's programs as a group, joining neighbouring moves 1.4%, and
  hardly another pass half a percent (E1).
- *Optimising IRs below `Low`:* no new one. `Low` itself is opened just before selection, late in the roadmap (D1, E6).
- *A better JIT, in C and in SML:* neither. A third tier would win a quarter over tier 2; native code made ahead of
  time, for units and in the REPL too, wins more with the back end that exists (D17, D18, E12).
- *C as a measure:* a small reader of LLVM's IR, in tests alone (D23, E9).
- *Dropping the stack bytecode:* yes, after five checks have taken its place (D20, E13).
- *Raw reals in records and arrays:* yes, in three steps; arrays have them (D14, E10).

**What it plans,** in 20 milestones:
- **Right first** (M1, M3, M4). The faults of master, and five gaps in its tests. Then a check of what the allocator
  made, and an interpreter of `Low` fed with random programs, before the passes that they judge: the prototypes made
  wrong code at least twelve times, and four of those passed all of `tests/lang`.
- **Native code for all of a native program** (M20, by D29, the owner's). No function of a program is left to the JIT or
  the interpreter because the back end cannot make it, nor is one run there because of how it is entered. Today loops
  with many reals are, the top level of large programs, callbacks from C, closures given more arguments than they take,
  the first step of each fiber, and whatever makes, forces or updates a suspension, which is most of a Haskell program.
- **Cheaper compiles** (M2): the native stage at 0.79 of its VM instructions, for the same code (E4).
- **Selection by rules, layout, one allocator with all its parts** (M5 to M8): 16% of the instructions of MLton's
  programs, 18% with what a datatype says at a test (E8, E7).
- **Checks proved away and loops cloned** (M9): on programs that loop over arrays 4.5% at `-O1` and 17% at `-O2`,
  nothing on others (E5).
- **Calls** (M10, M11): one test of the stack for a tree of calls, arguments in registers, reals raw: 4%, and 5% where
  calls are the time (E16).
- **Raw reals in constructors and tuples** (M12): with M11 a quarter of the cycles of five programs that compute; beyond
  M11 7 to 24% on the three that were timed so (E10).
- **`Low` opened** (M13, M18): 3 points, 6 on loops (E6).
- **Native units, a native REPL, native code into a running program** (M14, M15): a session's compiling in 0.7 of its
  time (E12).
- **The stack VM removed** (M16): 4,540 lines, and about 12% of `make check` (E13).

**What it does not reach.** Native `-O2` runs 2.46 times the instructions of MLton's own code today
(`docs/performance.md:341`); this leaves it at about 1.85 [inferred]. The rest is in what is inlined, in the collector
and allocation in C (42% of the compiler's instructions) and in large integers: none of it below Mid.

**It objects to the brief** where the measurements do (*What the brief gets wrong, leaves open, or makes dangerous*):
two IRs below `Low` are not what is missing; most of LLVM's passes have little to do here; a third tier costs more than
it is worth in either language; C's benchmarks mislead as a measure of this back end; and nothing in the brief says how
anyone will know that the code is right.

**It started** on 2027-01-01, with `concurrent-runtime` merged (D27), on master `15237642c4`. Every figure of an
experiment here is of the tree before it, the pin; what was looked at again since says so.

## Status

Written 2026-12-25 and 2026-12-26 against master `f384075dac` (the pin), on branch `native-codegen`. Moved on 2027-01-01
onto master `15237642c4`, *the base*, 1,149 commits later, in which `concurrent-runtime` (its pull requests 136, 142 and
143) and `audit1` (144) are complete. Every `path:line` is at the pin unless it says *at the base*. What is cited of
`concurrent-runtime` is of its branch at `31eae724cc`. What the experiments built is kept as patches against the pin.

**All decisions are taken.** The owner on 2027-01-01: D1 to D26 as recommended, D29 new, which took in suspensions on
2027-01-02. D27 and D28 were taken on 2026-12-26. Four of them say more than yes:
- D17 and D16: no third tier, and no 64-bit numbers raw in objects, although both were in the scope;
- D4 relaxes a rule of `AGENTS.md` (the sequences of opened operations are written in SML), from the day M13 lands;
- D20 changes `concurrent-runtime`'s D62 (the stack VM as a reference) and lowers what the coverage guard counts: its
  baseline is taken again in M16.

**Decided before,** 2026-12-25 and 2026-12-26:
- the scope: beside the core, a tier 3 for the JIT, dropping the stack bytecode, and raw reals and 64-bit numbers in
  records and arrays; not a portable bytecode, which is a follow-on (N2);
- C reaches the back end through a reader of LLVM's IR, as a tool of tests; `rcc` is a later roadmap (N1);
- every fault found on master is listed here with a planned fix (D28).

**State of the milestones** (2027-01-02):
- **M1 is done:** each line of *Defects of master* says what came of it. What native programs run without native code is
  held to `tests/native-left.txt`, which `bin/rune-test native-left` shortens.
- **M5 is done:** natively, MLton's programs run 0.970 of their instructions at `-O1` and 0.967 at `-O2`, and the
  compiler 0.957, where at least 1.5 points and 2 were asked for.
- **M20, steps 1 to 3 are done:** no function of SML's programs is refused for its moves or its frame, and what the VM
  adds to a program has native code, fibers included. What is left are suspensions, callbacks from C and the handler of
  an exception that nothing catches.
- **In work:** M2, M4, and M20's steps 4 and 5.

`docs/plans/codegen.md` is another file: the roadmap of `runeopt`, which this one's predecessor retired.

## Found while writing this roadmap

- **Eight faults of master and five gaps in its tests,** in *Defects of master* with their fixes: a crash of native code
  when an interrupt waits behind a mask (A1), a callback from C that fails without a word under the debugger (A2), loops
  with many reals or `Word64`s that fall back to bytecode without a word (A3), and five smaller. Thirteen things that
  are slow and need not be, and fourteen places where a document or a comment says what is no longer so. By the base two
  of the eight are mended (A1, A4).
- **`-O1`'s native stage spends 7,545 VM instructions for an operation of `Low`,** not the 8,039 that the last roadmap
  measured at its M18; sources and compiler have both changed since (E4).
- **F1's brief in the last roadmap is out of date:** no function of MLton's programs, of the compiler or of `tests/perf`
  is refused any more, reals are spilled raw, and allocation is 35% of the stage. That none is refused *anywhere* was
  wrong, as the libraries' programs show (D29).
- **`perf stat` exits 0 for a program that a signal killed.** The runs behind every figure here were gone over for it;
  the judges that the figures rest on read messages, bytes and objects (*Measuring*).

## The request

The owner's brief, as it stood uncommitted in the main tree on 2026-12-25 (md5 `895322c3f1d91a0599f68da5f336c8f7`), word
for word:

> - this is a draft roadmap to improves rune's lower level irs and code generation
>   - read critically and object where you disagree
> - this follows docs/plans/perforamnce/ir-and-optimization.md
>   - this roadmap planned two IRs below Low but we ended up directly emitting code from Low
>   - the full stack was left as follow-up F2 (and to some degree F1, F11 and others)
>   - this roadmap is this follow-up
> - the goal of this roadmap is to add llvm/gcc quality native code generation and optimization to rune's backend
> - other things to consider are (not necessarily part of this roadmap):
>   - we would like improve the jit. e.g. a tier 3 that does more aggressive optimziation. or an improved (faster/better optimizing) tier 2. we would probably want both c and sml97 implementation of tier 3 and possibly tier 2 so we can compare performance between the implementations to see if it makes sense to switch the jit to sml97 (from a certain tier up)
>   - the stack bytecode can be dropped. the register bytecode may be changed (backward compatibility is no concern). one of the future intentions of the bytecode is to send code accross the network between process (potentially running on different machine architectures)
>   - we would like to be able to run spec/coremark like benchmark against rune's backend to be able to benchmark the quality of our code gen. some ways to go about this is to have llvm compile them to llvm ir and then translate llvm ir into Low or a lower level IR and then have rune compile this to native code. or we may build a full C compiler (rcc) as another rune front end. however, statically typed functional languages remain rune's primary focus to we should avoid designing the IRs around C-like languages
> - research existing implementations and the literature to ensure we are state-of-the-art

On the same day the owner was asked four things before the work began, and answered:

| Asked | Answer |
|---|---|
| How large may the preparation be? | large, in waves of agents, at most four at once, `concurrent-runtime` having the machine first |
| What is in scope beyond IRs, passes, selection, allocation and scheduling? | a tier 3 of the JIT; dropping the stack bytecode; raw reals and 64-bit numbers in records and arrays. The portable bytecode was not chosen: a follow-on, with the condition that nothing here blocks it |
| How do C's benchmarks reach the back end? | by a reader of LLVM's IR, written in SML, as a tool for tests; `rcc` is a later roadmap |
| Is there a quiet machine for timings? | no; what the load hides is written down as not established |

And on 2026-12-26: every fault found on master is listed here with a planned fix, unless the owner decides otherwise for
one (D28).

On 2027-01-01, before the work began, word for word:

> * master has moved since last time. move onto it before we start
> * i take all the decisions as you recommended
> * we found several instanced where native code is falling back to the jit. these need to be fixed in this roadmap as well. in native code the jit is for dynamically loaded code, not a fallback for cased the native code generator cannot handle

and, a little later: "sorry just rune/sml97, we can leave the other front-end for other roadmap". On 2027-01-02, after
the work had begun: "please have suspensions working in native code too". All three are D29.

## What the brief gets wrong, leaves open, or makes dangerous

The brief asks to be read critically. Where it is right this section is silent.

### Where the evidence goes against the brief

1. **"Two IRs below Low" are not what is missing.** The last roadmap planned them, built one level of items, and the
   brief takes the rest as the work to do. Built side by side, a separate IR made the same code as `Low` with a second
   set of operations, at the same cost and with a lint, a printer and a way back still to be written (E6). And four
   fifths of what LLVM gains on Rune's code comes with no new IR at all, from selection, copies and the order of blocks
   (E8). So the roadmap has no new IR. It has a second dialect of `Low`, late (D1).
2. **"LLVM and GCC quality" is nearer than the brief supposes, and is not the largest gap.** LLVM's whole `-O2` on
   Rune's own `Low` saves 15% of the instructions on MLton's programs, 12% in the median (E1). The prototypes together
   save 21%, and 25% with those of the calls (E7, E16), since they use what LLVM is never told: which constructors are
   constants. But native `-O2` runs 2.46 times MLton's instructions (`docs/performance.md:341`), and LLVM's 15% would
   leave it at about 2.1 [inferred]. The rest is elsewhere. The protocol of calls is 14% of the native code that MLton's
   programs execute and 21.5% of the compiler's, about 11% of all instructions in both (E2); reals in boxes cost some
   programs a quarter of their cycles (E10); the collector and allocation in C are 42% of the compiler. LLVM's pass list
   touches none of the three.
3. **Most of LLVM's passes have little to do here.** Alone, hardly a scalar or loop pass is worth 0.5% on these
   programs; sinking is, with 0.7% (E1). Those that remove what is computed twice are worth 3.0% together, and they are
   planned (D5, M13); joining neighbouring moves into vectors is worth 1.4%. Unrolling, vectors for loops, strength
   reduction, reassociation and scheduling bring nothing that can be counted (D5, D8, D10).
4. **A tier 3 is not worth its cost, in SML or in C** (E12, D17). It would win a quarter of tier 2's instructions; the
   same code made ahead of time, or when a unit is linked, wins more and needs no trigger, no second back end and no
   code taken back. The brief expects both, to compare them. The comparison was made on one allocator in both languages:
   natively compiled SML takes 5 times C's instructions, and it hardly matters, since what is hot is eight functions.
   What matters is whether the compiler itself is native code when it is needed. The same back end, ahead of time, in
   units and in the REPL, serves better (D18).
5. **A better tier 2 has little left to give:** 2 to 4 points for a second allocator in C, and nothing from better
   bytecode (E12, D19, D22).
6. **C's benchmarks mislead as a measure of this back end.** On SML it needs fewer instructions than LLVM, on C 30% more
   (E7, E9). What C asks for beyond that, SML hardly asks. The brief sees the danger for the IRs; it is there for the
   order of the work as well. So C is a report and never a gate (D23).

### What the brief leaves open

- **What compile time may be spent.** `-O1` has 13% of its budget left. The roadmap begins by winning back three tenths
  of the back end's machine instructions (E4, M2), and ends with compiles that cost less than today's (E15, D25).
- **How anyone will know that the code is right.** The brief does not mention it. The prototypes made wrong code at
  least twelve times: E7's allocator eight times, E8's steps twice, E6's dialect and E16's raw arguments once each. Four
  of the twelve passed all of `tests/lang` and the kernels. A check of the allocation and an interpreter of `Low`
  therefore come before the passes they judge (D26).
- **What replaces the stack bytecode as a reference** (E13, D20, D21). The brief says that it can be dropped, and it
  can; it is also the second opinion of two oracles.
- **AArch64 and Windows,** on which no prototype ran (D13).

### What the brief makes dangerous

- **Raw fields change what every reader of the heap may assume,** 37 places, 14 of them in the C of the heap, images and
  equality (E10), while `concurrent-runtime` gives the byte that was kept for them to its collector and rewrites the
  collector's walks. Four bits remain, and both roadmaps have agreed on them (D15).
- **Two roadmaps in five files.** `concurrent-runtime`'s M23 and this one's M6 to M8 rewrite the same files of the back
  end. The owner has settled it: one after the other (D27).
- **`Overflow` and `Subscript` are part of what a program means.** Passes copied from a C compiler move work to where it
  is cheap; in SML nothing that raises may move forward. Loops are cloned instead (D6).
- **Speed judged by the clock on a loaded machine.** Under the load here a difference of less than 3.5% cannot be told
  from the accident of where code lies (experiment E0), and `perf stat` reports success for a program that has crashed
  (*Measuring*).

## Where we are

At master `f384075dac`. The last roadmap built native code from `Low` for whole programs, on x86-64 under Linux and
Windows and on AArch64. What it left to follow-ons (its F1, F2, and in part F11 and F14) is this roadmap.

### The way from `Low` to machine code

- **`Low`** (`lib/compiler/backend/low.sml`) is in SSA form with parameters of blocks. Its operations are whole
  operations of the language: an element of an array is read by one operation that checks the index, takes its tag off,
  finds the length and loads. From `-O1` one pass runs on it, `gvn`; `hoist` runs at no level
  (`lib/compiler/driver/midpipeline.sml:109-115`).
- **The selector** (`lib/native/backend/select.sml`, 2,296 lines, by hand) makes items of it. An item says which
  registers it reads, writes and needs, and holds its code as a function (`lib/native/backend/items.sml:111-115`). So no
  pass after selection can see a tag test, an overflow test or a barrier. One rewrites items, the allocator.
- **The allocator** (`lib/native/backend/alloc.sml`) is a linear scan. A value has one range without holes and one place
  for its whole life; what lives across a call of SML is in its slot throughout; the victim is what lives longest, with
  no regard to loops.
- **The emitter** (`lib/native/backend/emit.sml`) writes blocks in the order of `Low`, with slow paths behind the
  function.
- **The runtime's sequences** come from the JIT's macro-assembler as SML text (`lib/native/native_sequences.sml`, made
  by `make templates`), so that the C and the SML cannot differ on the layout of an object.
- **What the last roadmap called the neutral level** is an interface of functions, not an IR. The two IRs that it
  planned below `Low` were not built.

What is missing, against a C compiler's back end: loads folded into their readers, dead items, the order of blocks,
branches turned round, jumps of one block to the next left out in more than the plain case, joined moves, split ranges.
What is there: compare and branch as one, constants in instructions, division by a constant by multiplication, tables of
jumps from five cases, a real's box used again.

### What it is worth today

Native `-O2` runs 0.683 of tier 2's instructions on MLton's programs and 2.46 times those of MLton's own code
(`docs/performance.md:147`, `:341`). Where native `-O1` spends its instructions (`docs/performance.md:1276-1293`)
[counted]:

| | MLton's programs | The compiler | Who can shrink it here |
|---|---:|---:|---|
| Calls and returns | 14.1% | 12.8% | D12 |
| Tests and jumps | 11.0% | 10.9% | D7, D9, D10 |
| Arithmetic on ints, with overflow | 10.2% | 4.5% | D9, D6 |
| Moves between registers and the stack | 10.1% | 5.2% | D11 |
| Elements, with bounds | 9.9% | 6.2% | D6, D5 |
| Reals and 64-bit numbers into words and back | 5.5% | 0.0% | D14, D5 |
| Objects made and read | 9.2% | 8.7% | not here: Mid's |
| The collector, and allocation in C | 10.6% | 42.4% | not here |
| Large integers and the rest of the runtime | 14.4% | 7.9% | not here |

E2 counts the calls' share of native code alone, with the moves of arguments and results, and finds 14.2% and 21.5%,
about 11% of all instructions in both. So a perfect back end below Mid still leaves a third of what MLton's programs
execute, and three fifths of what the compiler does, where it is.

### What it costs

`-O1` allows the native stage 8,700 VM instructions for an operation of `Low`. The pin spends 7,545: emission 52%,
allocation 34%, selection 8% (E4). Native code makes a compile 1.63 times as dear in machine instructions as bytecode
alone (E15).

### The engines beside it

- **The register VM** interprets, compiles a function by templates at 100 calls (tier 1, or by default tier 2, which
  keeps some registers in machine registers for the whole function), and runs native code that was loaded with the
  program. A function is compiled once (`runtime/register/jit.c:211`), native code is loaded once in a process
  (`runtime/register/jit.c:163-164`), and a unit that is linked later has none (`:336`).
- **The REPL** is a resident compiler without the native back end.
- **The stack VM** ships beside it and runs no user's program: it is the reference of two oracles (E13).

### Who else is in these files

`concurrent-runtime` is being executed and is expected to be complete before this roadmap starts (D27). It changes the
poll, frames, the header's writers, and with its M23 every file of the back end.

## What the literature and the implementations say

Three readings of 2026-12-25, each by one agent. They begin where the last roadmap's survey ends
(`docs/plans/performance/ir-and-optimization.md`, *What the literature and the implementations say*) and repeat nothing
of it. Three things decided most:

- **A small core carries nearly everything,** in every study of LLVM and GCC, and no study says what one pass is worth
  on programs like Rune's (S1.3). Hence E1.
- **Compilers of functional languages do little below their closed IR,** and what they do is about tags, allocation and
  safepoints. LLVM behind them gains much on loops and little on calls (S2). E1 and E6 found the same.
- **No system lets a pointer into a moving object live over a safepoint without a table for it** (S2, D2), and a checker
  of the allocation is the cheapest judge that there is (S3.1, D26).

The trees that were read are LLVM 24 and GCC 17 as of November 2026; what was run here is LLVM 18.1 and gcc 13.3.

### S1. LLVM, GCC and the other production back ends, pass by pass

Read by agent S1 on 2026-12-25. The last roadmap's S2, S3.3 to S3.5, S3.12, S3.13 and S3.16
(`docs/plans/performance/ir-and-optimization.md`) are the base and are not repeated: "the last S2.1" means that one. It
has the shape of these back ends; this section has what each pass is worth and what it needs. In the paths below `R/` is
`/home/ruud/reference/` and `P/` is `~/.cache/claude-rune-drafts/native-codegen/survey/papers/`; a bare commit hash is
of the repository just named. Rune's own paths are against `cg-base` at `f384075dac`. Everything here was read or is
reported by others; nothing was built or timed. Line counts are `wc -l` `[counted]`.

The trees read are newer than the brief asked for: LLVM `e5009d8acf2c` (24.0.0git, November 2026) and GCC `9961d5f117c`
(17.0.0). What matters here and is newer than LLVM 21 or GCC 15 is dated where it is named.

**The answer first.**

- **No study says what one classic pass is worth on a program like ours.** The published ablations are of C, C++, Rust
  and Java programs, or of numeric kernels, and most take passes out in groups. The nearest thing to a per-pass record
  for a compiler of Rune's size is Go's commit log (S1.4). E1 can fill the gap: LLVM has had an option since July 2025
  that leaves out passes by name (`-opt-disable`, `81eb7defa23d`).
- **A small core carries nearly everything.** In every study the same names come first: control-flow simplification,
  local simplification rules, dominator CSE, sinking, block placement, loop rotation, invariant motion. GVN and
  dead-store elimination together are worth about half a percent on SPEC CPU 2017 once those are there `[reported]`.
- **-O3 over -O2 is within noise on SPEC CPU2006** (LLVM, 2013), and half the passes of -O3 cannot be told from nothing
  on 30 kernels (LLVM 21, 2026) `[reported]`.
- **An allocator that splits live ranges is worth 2% on integer programs and 24% on floating-point loops** over one that
  does not (LLVM's greedy against its basic, SPEC CPU 2017 `[computed here from a published table]`). JavaScriptCore
  deleted both its linear scan and its graph colouring in 2026 for one greedy allocator with splitting: "faster compile
  times and performs better on benchmarks" `[reported]`.
- **Do not build an instruction scheduler for x86-64 or AArch64.** GCC turned the early one off on both: a third of the
  build time for 0.1% on SPEC `[reported]`. V8, C2 and LLVM's generic x86-64 have the late one off `[read]`.
- **Layout without a profile gains by not executing jumps and by moving cold code away**, not by a clever order. The
  elaborate algorithms (Ext-TSP) need profiles and very large binaries to show 0.5 to 1% `[reported]`.
- **Loops and vectors matter for arrays of reals and hardly at all elsewhere.** The whole step from SSE2 to AVX2 and BMI
  is worth 0 to 1% on SPECint 2017 and 5 to 10% on SPECfp 2017 `[computed here from published run times]`.
- **V8 ships loop peeling and keeps invariant motion experimental** `[read]`. Peeling needs no speculation, so it suits
  a language whose checks raise.

#### S1.1 LLVM: which passes, what they need, what they cost

**What it is.** The new pass manager's default pipelines (`R/llvm-project/llvm/lib/Passes/PassBuilderPipelines.cpp`: -O1
at `:369-503`, -O2 and -O3 from `:505`, the vector part from about `:1250`) and the machine passes
(`llvm/lib/CodeGen/TargetPassConfig.cpp:1181-1215`, `:1335-1412`) `[read]`.

**The passes, by what they are for** `[read; sizes counted]`. "C" marks what exists, wholly or mostly, because of C.

| Group | Passes (level) | What it removes | Facts it needs | Lines | For Rune |
|---|---|---|---|---:|---|
| Memory to values | SROA (1) | locals in memory, struct copies | aliasing of one stack slot | 6,712 | C. `Low` is in values already. What is left is boxes and tuples (S2.6) |
| Aggregates and library calls | MemCpyOpt (1), LoopIdiom (1), LibCallsShrinkWrap (1), MergedLoadStoreMotion (2) | copies, hand-written `memset` | memory SSA, C's library semantics | 2,275 + 3,998 | C |
| Local rules | InstCombine (1, seven times at -O2 before the vector part), AggressiveInstCombine (2), Reassociate (1), BDCE (1) | redundant arithmetic, casts, comparisons | known bits, no-wrap flags | about 57,000 + 2,868 | the idea, with some hundreds of rules; not reassociation of checked `int` |
| Value numbering | EarlyCSE (1), GVN with load PRE (2), DSE (2), SCCP (1) | recomputation, loads, dead stores | dominators, memory SSA, aliasing | 1,858; 4,465; 2,898 | dominator CSE over exposed sequences and loads |
| Control flow | SimplifyCFG (1, as often), JumpThreading (2), CorrelatedValuePropagation (2), DFAJumpThreading (2, default since November 2025), TailCallElim (2) | branches whose outcome is known, empty blocks, repeated tests | ranges per edge | 9,530; 3,299; 1,513 | the first; a little of the second, for tags |
| Checks | ConstraintElimination (2) | comparisons implied by dominating ones, with linear arithmetic | a constraint system per dominating branch | 2,903 | yes: bounds, overflow |
| Loops, enabling | LoopSimplify, LCSSA, LoopRotate (1) | the test at the head | loop forest | 90 (wrapper) | yes |
| Loops, scalar | LICM (1), IndVarSimplify (1), LoopDeletion (1), LoopFullUnroll (1), SimpleLoopUnswitch (trivial at 1, full at 3), LoopUnroll (2), LSR | invariants, exit tests, multiplications in addresses | scalar evolution (16,334), memory SSA (2,654) | 2,878; 2,214; 3,501; 3,610; 7,352 | the first; small parts of others |
| Vectors | LoopVectorize (2), SLPVectorizer (2), VectorCombine (2) | scalar iterations | dependence (4,197), costs, run-time checks | about 24,000; 37,637 | last |
| Selection | CodeGenPrepare, SelectionDAG, X86ISelLowering | address arithmetic, folded loads | uses across blocks | 9,474 + 7,169 + 66,011 | folding and sinking only |
| Machine, before allocation | EarlyMachineLICM, MachineCSE, MachineSink, Peephole, EarlyIfConversion (AArch64), coalescer | what selection exposed | machine SSA, pressure | 1,743; 973; 2,358; 2,282; 1,616; 4,430 | sinking; the rest by doing it on one IR |
| Allocation | greedy, splitting, spiller, remat | spills in hot code | block frequencies | 3,145 + 1,943 + 1,959 + 430 | yes, a tenth of the size |
| Machine, after | ShrinkWrap, BranchFolder, TailDuplicator, copy propagation, post-RA scheduler, block placement | saves, jumps | frequencies | 1,068; 2,259; 1,106; 1,653; 721; 3,934 | layout and branch folding |

Four readings.

- *Repetition is the price of small passes.* At -O1 InstCombine and SimplifyCFG each run five times (`:369-503`)
  `[counted]`, to clean up after another. The two are first in every ablation because every other pass leaves its
  residue to them, so their share is partly the others' (readers of DebugTuner's post say the same of LoopRotate). A
  design that applies the rules as nodes are made, as Cranelift and Maglev do, pays once.
- *C's undefined behaviour buys little on average.* Popescu and Lopes (*Exploiting Undefined Behavior in C/C++ Programs
  for Optimization*, PLDI 2025; `P/ub-popescu-pldi25/`) switched off every use of it in LLVM 16: the averages stay
  within their 2% band on AMD and Intel, with ARM the exception; single programs lose 2 to 4%, one 13% `[reported]`. So
  its absence is no reason to expect less from these passes in SML.
- *SML gives back the one fact loops need.* IndVars and scalar evolution live on "no signed wrap", which C asserts.
  After a checked addition that did not raise, the same fact holds, by the check itself `[inferred]`. The
  addition's *result* carries it, not its operands before the test.
- *Off by default after years*: `gvn-hoist`, `gvn-sink`, `newgvn`, `loop-flatten`, `loop-versioning-licm`,
  `partial-inlining`, `unroll-and-jam` (`llvm/lib/Passes/PassesOptions.td:36-84`) `[read]`. NewGVN is the optimistic,
  partition-based value numbering of the textbooks (4,237 lines): it never displaced the hash-based one.

#### S1.2 GCC, where it differs

**What it is.** `R/gcc/gcc/passes.def` and the table of what each level turns on, `R/gcc/gcc/opts.cc:575-735` `[read]`.

- **-O1** is conditional constants, dominator optimisation, value numbering, dead code and stores, sinking, loop header
  copying (its loop rotation), invariant motion, block reordering, shrink-wrapping, jump threading, if-conversion,
  points-to analysis. So GCC, unlike LLVM, has global value numbering (FRE) and jump threading at its first level.
- **-O2** adds PRE, value-range propagation, code hoisting, cross-jumping, late scheduling, store merging,
  rematerialisation in the allocator, alignment, and since GCC 12 both vectorisers with a "very cheap" model: no loop
  that needs a run-time check (`opts.cc:676-677`). On x86 it also unrolls loops of at most four instructions twice
  (`common/config/i386/i386-common.cc`).
- **-O3** adds unswitching, splitting, peeling, distribution, interchange, unroll-and-jam, predictive commoning and the
  dynamic vector model (`opts.cc:714`).
- **Its x86 and AArch64 back ends have the pre-allocation scheduler off** below -O3 on AArch64 and at every level on
  x86: "It tends to make the problem with not enough registers even worse" (`i386-common.cc`, the last entry of the
  table; `common/config/aarch64/aarch64-common.cc:50-59`).
- **What it removed.** `-fsplit-paths`, a tail duplication of the join block in front of a loop's back edge, was deleted
  in June 2026 (`5c23bb074af`): it grew the text by 0.32% at -O3, and it blocked load commoning, if-conversion and
  unrolling by running before them `[reported]`.

#### S1.3 What passes are worth: the published measurements

All `[reported]` but where the last column says otherwise. A negative figure is a loss of speed when the thing is *left
out*; "+" is a gain from putting it in.

**Whole levels and groups**

| What | Setting | Figure | Source |
|---|---|---|---|
| -O3 over -O2; -O2 over -O1 | LLVM, SPEC CPU2006, layout randomised | not significant; significant only at the 90% level | Curtsinger and Berger, *Stabilizer*, ASPLOS 2013, 6.1 (`P/stabilizer/`) |
| -O2 over -O3 in run energy | GCC 4 to 13, the C programs of SPEC CPU 2017 | -O2 uses 8.1% more | Keiserås et al., ESEM 2026, 4.2 (`P/gcc-energy-esem26/`) |
| -O1 without SimplifyCFG, MachineSink, InstCombine | clang, SPEC CPU 2017 | -3.6% | DebugTuner, CGO 2026; figures from its authors' post (`P/debugtuner/page.txt`) |
| ... and BranchFolder, EarlyCSE | same | -4.7% | same |
| ... and LSR, block placement | same | -12.2% | same |
| ... and LoopRotate, SROA | same | -18.6% | same |
| -O2 without JumpThreading, MachineSink, SimplifyCFG | same | -6.3% | same |
| ... and LSR, BranchFolder | same | -5.4% | same |
| ... and DSE, GVN | same | -5.9% | same |
| ... and LoopRotate, SROA | same | -13.6% | same |
| -O3 without MachineSink, JumpThreading, LSR | same | -0.8% | same |
| ... and SimplifyCFG, block placement | same | -6.6% | same |
| ... and DSE, LoopUnroll | same | -6.6% | same |
| ... and BranchFolder, SROA | same | -15.2% | same |
| Each prefix of -O3's 113 passes | LLVM 21.1.8, 30 PolyBench kernels, i9-12900KF | the core is EarlyCSE, LICM, InstCombine, LoopVectorize, LoopRotate, then LoopUnroll, SimplifyCFG, SROA, IndVars; the lower half cannot be told from zero; 6.6 to 9.7% of steps make it slower | Bruzzone and Cazzola, arXiv 2606.31238, 2026 (`P/llvm-per-pass-2026/`) |
| One pass alone over none | LLVM 19, zkVMs with x86 beside them | inlining best by far; LICM alone among the worst, for want of what cleans up after it | Gassmann et al., arXiv 2508.17518, 2025 (`P/zkvm-passes-2025/`) |
| LTO with a profile | GCC 14.2, -O2, SPECint 2017 rate, Zen 5 | +16.5% (GCC 15.2: +15.6%) | SUSE's guides (`P/suse-gcc14/`, `P/suse-gcc15/`) |
| `-ffast-math` | GCC 14.2, -O3, SPECfp 2017 rate | +13%; imagick +60% | SUSE's guide, 7.3 |

What the DebugTuner rows say, read as differences `[inferred]`: SimplifyCFG is worth about 5 points by itself at -O2
and -O3 (the first -O2 row against the first -O3 row, which differ in it and LSR). MachineSink, JumpThreading and LSR
together are worth under one. GVN with DSE is worth half a point, unrolling with DSE nothing. LoopRotate with SROA is
worth 6 to 8, and SROA is C's. Block placement and LSR are worth 7.5 points at -O1; which of the two is not said, but
LSR is worth nothing visible at -O2.

**Single passes and choices**

| What | Setting | Figure | Source |
|---|---|---|---|
| Splitting, eviction (greedy over basic) | LLVM 10, x86-64, nine programs of each suite | SPEC CPU 2017: five integer programs -2.1% time, four floating-point -23.6%; SPEC CPU2006: -0.8% | VenkataKeerthy et al., RL4ReAl, CC 2023, table 3 (`P/rl4real/`); sums computed here |
| PBQP allocation over greedy | LLVM, AArch64, 2014 | 1% slower code, 17% slower compiling | developers' meeting slides (`P/llvm-pbqp-slides/`) |
| Rematerialising instructions with register operands | LLVM test suite, -O3 | reloads: -6.5% x86-64, -11.6% AArch64 | `795a115d1919`, October 2025 |
| Early scheduling | GCC, AArch64 | about 0.1% on SPEC; a third of build time | `c5db3f50bdf`, November 2024 |
| 13% from DFA jump threading | LLVM, CoreMark, Rocket Lake | one state machine; SPEC was run for correctness only | `0ba7bfc34fa2` |
| Small loops unrolled twice at -O2 | GCC, Ice Lake and Zen 3 | exchange2 +9% and +7.4%, "minor" elsewhere, size +0.2% | `071e428c24e`, 2022 |
| The same, up to 20 instructions | GCC, Power | over 2% on SPEC CPU 2017 | `6d099a76a0f`, 2019 |
| Vectorisation at -O2 | GCC 12 over 11 | x264 37% faster | SUSE's guide to GCC 12 |
| x86-64-v3 over plain x86-64 | GCC 12.1, LTO, Zen 3 and Cascade Lake | SPECint 2017 at -O2: 0.3 and 1.0% less time; at -Ofast 0.35% more and 0.3% less. SPECfp 2017 at -O2: 4.7 and 7.1% less; at -Ofast 9.2 and 9.6% less | Jambor's run times (`P/jamborm-spec-levels/`); geometric means computed here |
| Function alignment 16 for 8 | GCC, AArch64 | SPECint 2017 +0.2%, size +0.12% | `4e55aefa3ee` |
| Speculative guard motion; vectorisation with it | Graal, Renaissance | 15% on log-regression, 8% on dec-tree; about 10% on als. Without guard motion the vectoriser hardly fires | Prokopec et al., PLDI 2019 (`P/renaissance-pldi19/`) |
| Duplication of merges, simulated first | Graal | +5.9% mean, code +9.9%, compile time +18.4% | Leopoldseder et al., CGO 2018 (`P/dbds-cgo18/`) |
| Integer overflow checks | LLVM 19, SPECint 2017 | costs 14.9%: 8.4 points are optimisations lost, the rest the branches. Checks put in late: 11.7%; none on vector code: 4.4% | Zhang et al., USENIX Security 2026 (`P/int-overflow-usenix26/`) |

The last row is the one nearest to SML. More than half the price of checked arithmetic there is what the
check *prevents*, not the check. That argues for an IR in which the operation is pure and the check beside it, which is
S2.8's finding by another road.

#### S1.4 Go: the nearest in size, and its record of measurements

**What it is.** `R/golang/go` at `862c888e61` (1.27.1), the last S2.9. One SSA form from the front end to the registers.
It is the production compiler nearest to Rune's circumstances: garbage-collected, with checked bounds, compiling fast,
written by few people.

**The passes**, some 60 in one list (`R/golang/go/src/cmd/compile/internal/ssa/compile.go:458-519`) `[read]`. The
optimising ones, with their size `[counted]`: rules run to a fixed point (three times), CSE (546), `prove` (3,177),
`fuse` (343), short-circuit (596), branch elimination (475), SCCP (601), dead stores, memory combining (841), addressing
modes, CSE again after lowering, invariant motion (159), `tighten` (277), static branch likelihood (424), layout (185),
schedule (599), register allocation (3,623), loop rotation (192). No vectoriser, no unrolling, no PRE, no latency
scheduling, no induction-variable rewriting. Allocation runs *after* layout and scheduling.

**What it measured** `[reported]`, from the commits; the geometric means are over the whole of `go1` or of what is
named.

| Commit | What | Result |
|---|---|---|
| `39ce5907ca` (2017) | the loop's test at its bottom, by rotating blocks | append loops -33%, a BLAS kernel -22%; `go1` mixed, Fannkuch +7.5% |
| `638ebb04f2` (2017) | keep a run of blocks together when rotating | append loops -11 and -19% more; the compiler -0.7% |
| `600259b099` (2020) | layout by depth-first topological order | text -1.7%; the compiler's own time -0.4% on amd64, +0.5% on arm64 |
| `886e9e6065` (2017) | spill just above where it is needed, lower in the dominator tree | Fannkuch -4.9%, three formatting tests -6 to -7%, JSON decoding -6.3%, the rest within 3% |
| `983dcf70ba` (2017) | keep values in registers over a loop whose call is on a side path | the cases that prompted it -4 to -15%; `go1` none |
| `3a9e4440fd` (2018) | sink values to their uses, after lowering | the compiler -1.2% |
| `2d0172c3a7` (2017), `a35ec9a59e`, `25813f9f91` (2018) | conditional moves | arm64 -0.8%; amd64: formatting -5 to -31%, JSON +3.8%. A month later limited by a cost rule, which made other code up to 29% faster again |
| `f49369b67c` and before (2018) | bounds checks removed by ordering facts and induction ranges | Fannkuch -5.7%, templates -7.5%, seven others 1 to 6% slower and one 15% with wide variance; the compiler's largest package 5% slower to compile |
| `d96eb826cb` (2022) | the same for constants at joins | text -1.4% |
| `c34b99a5e2` (2024, landed 2026) | loads made common over stores that cannot alias | -0.9% on two programs, text -0.06% |
| `284379cdfc` (2025) | nothing rematerialisable kept live across a call | text -0.25%, time unchanged |

**What Rune should take.** The size of the effects. Single passes move whole programs by about 1% and small loops by 10
to 30%. A list of passes that adds up well on whole programs is made of such steps, so no milestone should expect more
from one pass. The order also: rules, CSE, checks, lowering, CSE, motion, sinking, layout, allocation. Go added
invariant motion only in April 2026, took a wrong turn on divisions within two weeks, and answered with a list of
what *may* move (S2.8).

#### S1.5 Cranelift in 2025 and 2026

**What it is.** `R/wasmtime` at `46c23a87da` (49.0.1), the last S2.2. Its mid-end is still one forward pass over the
dominator tree that numbers, rewrites, forwards loads and now removes dead stores, then an extraction that places
values.

**What changed** `[read]`, by commit:

- March 2025, `82c0a09b54`: the union-find and the "canonical" class numbers are gone. A class's latest number stands
  for it. "It's an awful lot of complexity and has led to some fairly subtle bugs"; one benchmark compiled up to 1%
  faster and one ran up to 1% slower, "in the noise" `[reported]`.
- `66f1b3bce6` (May 2026): a budget of 500 matches for each rewrite, since classes multiplied against each other: one
  function went from 2.31 s to 0.01 s, and from 855 MB to 17 MB `[reported]`.
- `46c4e84b5f` (July 2026): dead stores, in the same forward pass, with three repairs in the five weeks after
  (`6943d835fc`, `b17fa0c15e`, `0b2b61355d`).
- `a80dd80da2`, `e04ccb5be0`, `d95a3ec9e5` (June 2025 and 2026): a branch to a block that only traps becomes a
  conditional trap, whose jump goes to out-of-line code; every block that ends in a trap counts as cold without being
  told.
- An inliner (1,624 lines, July 2025).
- `05e792100f` and others: the ISLE rules are proved by an SMT solver, which now runs in the project's tests (S3.1).
- regalloc2 is at 0.15 and still its allocator, with a single-pass mode beside the backtracking one.

**A successor to regalloc2** exists outside the project: regalloc3 (`P/regalloc3/`, begun July 2024, last change 19
December 2026) `[read]`. Its design notes list what its author thinks was wrong: splitting is put off until all
evictions are done; block frequencies are given rather than guessed; constants are rematerialised; coalescing goes by
frequency; the order of trying registers is not randomised, which "turned out to not help compilation speed while
reducing the quality". It splits by growing a region from the heaviest use while it stays heavier than what it would
evict. No published timing was found, and Wasmtime does not use it.

**Against LLVM.** The last S2.1's table stands (Engelke and Schwarz, CGO 2024): on 6,678 functions of database queries
Cranelift compiles 10.6 times faster than LLVM's optimising pipeline, for code 12% slower. Nothing newer that compares
run time was found. For rustc the gain in time for an incremental build is 5 to 12% over LLVM without optimisation, in
the project's own statement of February 2026 (`P/rust-cgclif-goal-2026/`) `[reported]`.

**What one person can rebuild** `[counted]`: the e-graph pass 2,386 lines, alias analysis 1,542, the rules 3,526 of
ISLE, loop analysis 432, branch and label handling 3,166 (`buffer.rs`), block order 486. The lowering rules for the two
machines are 8,536 lines. So the mid-end is about 7,500 lines of Rust with its rules.

**What Rune should take, and what not.** Take the fused forward pass (number, rewrite, forward loads, drop stores in one
walk), pure operations off the block list, traps as cold by their nature, and the budget. Do not take classes of several
values: the last S2.2 records 0.1% for them, and two of the changes above repair their cost.

#### S1.6 The JITs' back ends since 2024

**JavaScriptCore: one greedy allocator** `[read]`. The local tree predates it; the sources and the log were fetched
(`P/jsc-greedy-src/`). It landed on 19 February 2025 (`f74305d8e5`) beside linear scan (used at the lower level) and
graph colouring. By January 2026 linear scan was deleted (`a8f748629b`), and in July graph colouring (`bfb1b1183b`):
"The greedy allocator results in faster compile times and performs better on benchmarks." It is 3,764 lines. In order:
live ranges by one backward walk, coalescing by affinity groups, a queue by size, then assign, evict what costs less,
split, spill.

- It splits *around clobbers* (a value over a call goes to its slot there only) and *within a block* around clusters of
  uses (`823ded11d0`, December 2025).
- Splitting around *loops* was written in May 2026 and is **off** (`899099b0cc`): "improvements to the splitting policy
  ... are needed to realize the potential."
- The spill cost had to be tuned: the size of the range counted too much for eight months, by a wrong type
  (`d95cccd380`), and a comparison of two costs in different units made it always spill (`b0ca3d39ab`). Both were
  quality bugs that no test saw.

**V8** `[read]` (`R/javascript/v8`, `7b50b62cb18`). TurboFan's front half is being replaced by Maglev's graph (Turbolev,
still off by default) in front of Turboshaft's phases.

- *Loops.* Peeling is on in both; Maglev's invariant motion and Turboshaft's loop phase are "experimental"
  (`src/flags/flag-definitions.h:593`, `:1698`). Peeling the first iteration and then numbering values takes invariant
  loads and checks out of the loop, since the peeled copy dominates it. Unrolling is limited to small loops.
- *Scheduling.* Off (`:1601`); a machine model and a backward pass were written in June and July 2026 behind another
  flag (`c9e6c657355`, `234e85c284a`), one part of it reverted and landed again.
- *Allocation.* Linear scan with splitting (5,271 lines) stays. In January 2026 the pass that moves a spill down into
  the rare blocks that need it was turned on for all values, after one interpreter loop was seen spilling at its head
  (`51d20674162`).
- *Testing.* A phase that reorders operations at random within their effects, for fuzzing (`631b7ec5a94`).

**Graal** (`R/java/graal`, `95ce1499c8c`). Its community edition gained loop vectorisation (25.3) in 2026, a call-graph
inliner, duplication and pulling operations through joins (25.4), read elimination over array elements with unknown
indices (`compiler/CHANGELOG.md:9-29`) `[read]`. The trace allocator is gone from the tree; linear scan stays. In August
2026 it learnt to keep a spill caused by pressure on a slow path off the fast path (`7a5ffeb8685`, 922 lines with its
test): with one linear order, "the spilled interval covers" the fast block too.

**HotSpot C2** (`R/java/jdk`, `2365ecc5fd8`). The allocator is still Chaitin and Briggs's. Scheduling after allocation
is off on x86 and AArch64 (`src/hotspot/cpu/x86/c2_globals_x86.hpp:60`, `cpu/aarch64/c2_globals_aarch64.hpp:63`);
ordering for register pressure *before* it is on for x86 only (`:62`, `:65`) `[read]`. Most of the work since 2024 was
on SuperWord: a graph and cost model (`72989e0fac7`, November 2025), run-time alias checks with two versions of the loop
(`443b1726387`), and penalties for loads that hit narrower stores (`75420e9314c`). Escape analysis learnt to split
allocations at a join (`ReduceAllocationMerges`, on).

**What Rune should take.** Four teams changed the same thing in the same two years, and it is spilling on cold paths:
JavaScriptCore's clobber splits, V8's spill placer, Graal's fast-path hints, Go's spill placement. In Rune every value
live across any call is in its slot from its definition (`lib/native/backend/alloc.sml:3-6`), slow paths that are SML
calls included. That is the gap to close, and it needs the allocator to know which blocks are cold.

#### S1.7 Layout, threading, duplication, if-conversion

**Block layout.** The algorithms, by what they need:

| Algorithm | Needs | Lines | Gain reported |
|---|---|---:|---|
| Depth-first or topological order, unlikely successors last (Go; GCC's "simple") | branch hints | 185 | text -1.7%; see S1.4 |
| Trace growing by probability with loop chains (LLVM's placement; GCC's traces) | probabilities, frequencies, loops | 3,934; 3,301 | part of 7.5 points at -O1 (S1.3) |
| Ext-TSP (Newell and Pupyrev, IEEE Trans. Computers 2020) | a real profile | 1,488 | 0.5 to 1% over the older profile-guided orders on data-centre programs; on SPEC CPU 2017 only three binaries gain significantly, the largest 1.5%, and two lose 0.5 to 1.5% |

- *Without a profile.* Static probabilities are Ball and Larus's (a loop repeats, a pointer is not null, a call is
  colder than none); LLVM and GCC have them (1,254 and 4,847 lines). VESPA (Moreira et al., OOPSLA 2021;
  `P/vespa-oopsla21/`) learned better ones and re-laid four large programs: 5.5% over `clang -O3`, where a real profile
  gives 34% (19% without indirect branches). Wu and Larus's hand-written ones gave no more than calling every branch
  even, "due to the fact that clang already employs" them `[reported]`.
- *Rune's hints are better than C's* `[inferred]`. A collector's slow path, a raise, an `Overflow`, a `Subscript`, a
  poll: the compiler made these branches and knows their odds. What Ball and Larus guess is left for `case`.
- *Alignment.* 0.2% for functions, as above. Go aligns hot blocks only with a profile, on amd64 and 386; on Apple's
  machines it gained nothing (`18d0e6a14f`) `[reported]`.
- *Branch inversion.* Rune's `cmpbr` emits `jcc` to the false target, then `jmp` to the true one
  (`lib/native/backend/select.sml:1929`). The emitter leaves the `jmp` out where the true block comes next
  (`lib/native/backend/emit.sml:160`, `:267-271`), but where the false block comes next nothing inverts the condition:
  the true path runs a `jcc` and a `jmp` where one `jcc` would do. Nor does anything choose the order of blocks. How
  often this is executed is E2's to count. `[read]` (Corrected: the first draft said that nothing removes the jump.)

**Jump threading and duplication.** LLVM's general form is worth under a point (S1.3) and costs 3,299 lines and the lazy
value analysis's 2,369. The gains are at two shapes: a state machine in a loop (CoreMark, 13%), and an interpreter's
dispatch, where a limit on duplicating the indirect jump had to be lifted for computed gotos, and the duplication then
moved behind allocation, since the many joins cost some Python programs 3% (`dd21aacd76e3`, `078d214672e2`, 2025)
`[reported]`. Graal's DBDS duplicates a merge only when a trial shows a gain: 5.9% for 18% more compile time. ML's shape
is the first: a tag tested, joined and tested again. Mid can do most of it better, since it sees the constructors
`[inferred]`.

**If-conversion.** Go's record is the fairest: large gains and large losses in one suite. A conditional move waits for
both inputs, so it loses where the branch was predictable. LLVM undoes it in loops (`X86CmovConversion.cpp`, 904 lines).
Worth having for `min`, `max`, `abs`, comparisons made into values, and arms of one cheap operation outside a loop's
critical path.

#### S1.8 Scheduling on wide out-of-order machines

| When | Machine | What is on by default `[read]` | What it is worth `[reported]` |
|---|---|---|---|
| Before allocation | x86-64 | LLVM yes (its scheduler also limits pressure); GCC never; C2 for pressure only; V8 no; Go orders by fixed scores | an *optimal* one over LLVM's: +0.46% SPECint2006, +2.38% SPECfp2006 of which one program 21% (Shobaki, `P/shobaki-discourse/`); 1.2 to 1.7% SPECfp 2017 on Intel (Shobaki et al., CC 2022, table 6) |
| Before allocation | AArch64 | LLVM yes; GCC at -O3 only, for one program | about 0.1% on SPEC, 0.2% larger code; build 56% faster without (`c5db3f50bdf`, `f870302515d`) |
| After allocation | x86-64 | LLVM for named AMD models and Atom, not for generic x86-64 nor for any Intel Core; GCC yes; C2, V8 no | no figure found |
| After allocation | AArch64 | LLVM for many models; C2, V8 no | -0.16 to -0.30% cycles, called noise; 1 to 3.8% on the *in-order* A55 (`adec92236164`) |

It can lose. GCC's scheduler doubled the instructions of one SPEC program on RISC-V by spilling (`7bef3482f27`), and
turning LLVM's latency heuristic off gained 20% on "a key workload" on Neoverse V2 (`1540ed52eeb2`, June 2025).

**The cheapest form worth having** `[inferred]`: keep the source order; put the comparison next to its branch so that
they fuse; sink a value of one use to it, and constants last; put the induction step last in a loop. This is Go's
`schedule` with its ten or so fixed scores (`R/golang/go/src/cmd/compile/internal/ssa/schedule.go`), and it orders for
the allocator, not for the machine. On AArch64 add the pairing of neighbouring loads and stores.

#### S1.9 Loops and vectors under SML's rules

**What each gains** `[reported unless marked]`:

| Pass | Evidence | Works without wrap or reassociation? |
|---|---|---|
| Rotation | S1.3 (with SROA, 6 to 8 points), S1.4 (10 to 30% of small loops) | yes |
| Invariant motion | in the core of the per-pass study; no figure for it alone on whole programs was found; alone it harms (more values live) | yes, for operations that cannot raise or fault |
| Peeling, then numbering | V8's and LuaJIT's choice; no figure in V8's log | yes, raising ones too: the first iteration raises where it should |
| Check removal by induction ranges | S1.4; the last S3.12 for Java | yes; the step's own check gives the range |
| Strength reduction of addresses | nothing visible at -O2 | yes, but a derived pointer may not live across a collection (S2.7) |
| Unswitching | -O3 only in LLVM and GCC | yes |
| Small unrolling | S1.3: one or two programs | yes, but each copy keeps its checks |
| Full unrolling, then vectors | the largest steps of the 30 kernels | see below |
| Loop vectorisation | goSLP's and Jambor's tables; fires on about half of 151 loops (GCC 54%, Intel 50%, clang 46%), and vector code is not always faster (arXiv 2502.11906, `P/vect-compare-25/`) | partly |
| SLP | LLVM's +2.9%, Intel's +3.3%, an optimal one +7.6% on SPECfp 2017 and NAS (Mendis and Amarasinghe, OOPSLA 2018, `P/goslp/`) | yes for reals element by element |

**What survives in SML.**

- *Reals, element by element* (`a[i] := b[i] * c + d[i]`): allowed exactly as written, given that indices are in range
  for the whole loop, which needs one test in front and the old loop behind it.
- *Reductions of reals* (a sum, a dot product): not allowed; the order of additions is the program's. SUSE's 13% for
  `-ffast-math` measures this and other licences together. It could be offered as a library function that promises an
  order of its own.
- *Checked `int`*: a vector addition has no overflow flag. Zhang et al. put a vector test beside it: 11.7% overhead
  where no test on vector code gives 4.4%. So 7 points go to the checks on vectors
  `[reported; difference computed here]`. Only ranges proved beforehand, or `word` arithmetic, vectorise cheaply.
- *Tagged slots*: an array of 63-bit integers can be moved, compared and added by vectors as it is; one of boxed reals
  cannot. Everything here waits on flat arrays of reals.
- *A raise in the middle*: the iterations before it must have happened. A test in front that falls back to the scalar
  loop keeps this (S2.8, method 3).

**The prior for Rune.** The gain is large on few programs. On SPECint the step to AVX2 gives at most about 1%.

#### S1.10 The list: fourteen passes, ranked

For a compiler of Rune's size, by expected gain over cost on SML programs. The order is mine `[inferred]`; so are the
sizes in SML, from the counterparts' `[estimate]`. "Cost" is compile time where a source gives it.

| # | Pass | Evidence | Needs | Lines | Cost |
|---:|---|---|---|---:|---|
| 1 | Layout: cold blocks last, branches inverted, jumps removed, loop tests at the bottom | S1.3 (7.5 points with LSR), S1.4, S1.7; `select.sml:1929` | blocks known cold, a loop forest | 400 | small; two linear walks |
| 2 | Rules and dominator CSE in one walk, over exposed tags, untags, checks and field loads | SimplifyCFG, InstCombine and EarlyCSE in the core of both studies | an IR in which `Low`'s sequences are operations; effects by class | 1,500 | Cranelift: 7 to 8% more compile time than separate passes (the last S2.2) |
| 3 | Control-flow clean-up: known branches, empty and single-entry blocks, a test repeated at a join | about 5 points for SimplifyCFG | facts per edge; run with 2 | 400 | small |
| 4 | Allocation with splitting: around calls on cold paths, then around clusters of uses; victims by weight, not by furthest end; rematerialisation | 2% integer, 24% floating point; JavaScriptCore; S1.6 | block weights from 1; liveness with holes | 1,500 to 2,500 | JavaScriptCore's got faster than what it replaced |
| 5 | Sinking to the use; loads and addresses folded into instructions | MachineSink in every first group; Go -1.2% | use counts, loop depth | 400 | small |
| 6 | Load forwarding across what cannot alias, with dead stores | Go -0.9%; GVN and DSE half a point | alias classes: immutable, mutable, array, header, stack | 400 | within 2's walk |
| 7 | Rotation with invariant motion of pure operations, on a list of what may move | core of the per-pass study | loop forest, pressure limit, 2 afterwards | 400 | small; must be followed by 5 |
| 8 | Peeling one iteration where it exposes raising invariants | V8, LuaJIT | loop forest, a size limit | 300 | code size |
| 9 | Checks removed by dominating facts and induction ranges | Go: 5 to 8% on two programs, 5% more compile time; the last S3.12 | ordering facts, the step's own check | 800 to 1,500 | the dearest scalar pass |
| 10 | Two versions of a loop: checks tested once in front | S1.3 (guard motion 8 to 15% on Java's loops), S2.8 | 7 and 9 | 500 | code size |
| 11 | Threading of a tag through a join, one join deep | CoreMark's 13% | 3, a duplication budget | 300 | code size |
| 12 | Conditional moves for one-operation arms | Go: gains and losses | a cost rule, not in a loop's chain | 150 | none |
| 13 | Unrolling of loops of a few instructions, by two or four | one or two programs; size +0.2% | 7 | 200 | code size |
| 14 | Vectors for flat arrays of reals without reductions | up to 10% on SPECfp | flat arrays, 9, 10 | 2,000 or more | high |

**Not on the list, on purpose:** instruction scheduling (S1.8); Ext-TSP; partial redundancy elimination (within GVN's
half point); an e-graph with classes; NewGVN; loop interchange, distribution, tiling, unroll-and-jam (reals and
dependence); strength reduction of addresses (x86-64's modes absorb it, and S2.7 forbids the pointer); alignment beyond
16; superblocks.

**The strongest argument against this list** is that it is LLVM's profile of C++, sorted by my reading of Rune. Rune's
own measured shares may differ: if calls and allocation dominate, conventions (S2.10) come before all of it, and 1 and 4
are the only entries that touch them. MLton's median program gains 2% from the whole of LLVM (S2.3). E1 should decide.

**What it says of the IR.** Entries 2, 3, 6, 7, 9 want the same thing: a graph of blocks in SSA, pure operations free to
move, effects ordered by class, checks as pure predicates with a branch, memory by class. One IR serves all. None wants
an e-graph or a sea of nodes, and V8 left the latter (the last S2.11). Entry 4 wants frequencies, which must therefore
survive selection.

#### S1.11 What the evidence does not say

- **Nothing here is about a functional language.** SPEC has few closures, few allocations and predictable loops. Go and
  Java are nearest, and their numbers are smaller (medians of 1.8 to 6.4% per suite for a *significant* effect of one
  Graal optimisation, in the Renaissance paper).
- **Whether the passes add up.** The per-pass study puts an upper bound of 46% (the mean) on the speed lost by
  interference on its kernels; the DebugTuner rows are not additive either (-6.3, then -5.4 with more removed). Every
  figure for one pass depends on the rest.
- **Load folding, branch inversion and rematerialisation by themselves**: no ablation in time was found for any of them.
- **Block placement apart from LSR**, and post-allocation scheduling on current Intel machines: no figure found.
- **JavaScriptCore gives no numbers** for "performs better on benchmarks"; nor does V8 for the spill placer.
- **Compile time per pass** as a share of the whole: no table was found, and LLVM's and GCC's passes are far larger than
  ours would be. The line counts above are the better guide.
- **The authors measure on their own machines.** Stabilizer's lesson applies: under 1 or 2%, layout luck is as large as
  the effect (S3.5).

### S2. Functional compilers at machine level, tags and boxes, and tiers in the host language

Read by agent S2 on 2026-12-25. The last roadmap's S1.4, S1.5, S1.8, S1.9, S2.4 to S2.8, S3.11 to S3.13 and S4.9
(`docs/plans/performance/ir-and-optimization.md`) are the base and are not repeated: where this section says "the last
S2.5", it means that one. In the paths below `R/` is `/home/ruud/reference/`, `P/` is
`~/.cache/claude-rune-drafts/native-codegen/survey/papers/`, `OX/` is `P/oxcaml-src/oxcaml/` (OxCaml at `f0ec1956ae`,
2026-12-24), and Rune's own paths are against `cg-base` at `f384075dac`. Everything here was read or is reported by
others; nothing was built or timed.

**The answer first.**

- The functional compilers that optimise below their closure-converted IR do few passes there, and the ones they do are
  about tags, allocation and safepoints. MLton does none of the classic ones on RSSA; GHC does sinking and common
  blocks. OxCaml is the exception and the closest precedent: in September 2026 it put a new SSA IR between Cmm and its
  CFG, because neither was a place where such passes could be written. It is still off by default `[read]`.
- LLVM behind a functional compiler gains little on call-heavy programs and much on loops. MLton's LLVM route against
  its native one: geometric mean 0.78, median 0.98, over 44 programs in 2019 `[reported; ratios computed here]`. GHC's:
  equal on nofib, 1.6 to 2.9 times faster on two of three array kernels `[reported]`.
- Three systems with checked arithmetic (MLton, C2, Graal) hold a wrapping operation and a pure overflow predicate; two
  fuse them late, and C2 computes the sum twice. MLton moved to this from trapping operations in 2018-19: 5,399 lines
  added and 546 deleted by the first request, 372 added and 2,434 deleted by the second, which took the old form out;
  native code 0.997 over the second `[reported]`.
- No system read lets a derived pointer into a moving heap live across a safepoint without a table that names its base.
  Those that have no table forbid it or cannot write it; Dart checks it in a verifier.
- Tiers written in the host language reach the same peak as those in C++. What they cost is warm-up, and both costs the
  literature names (a cold compiler, a shared heap) were removed by one step: compiling the compiler ahead of time and
  giving it its own heap (libgraal).

#### S2.1 OxCaml's back end in December 2026

**What it is.** Jane Street's OCaml. The last S2.5 read its CFG back end; this is what changed and what was not read.

**The IRs** `[read]`:

| IR | Typed? | Effects? | Form | What for |
|---|---|---|---|---|
| Flambda 2 | kinds: value, naked immediate, naked float, naked int32/64, vectors | yes, with coeffects | CPS, closed later | inlining, unboxing decisions |
| Cmm | `machtype`: 13 components | on C calls and operations | expression trees | tag and box arithmetic written out |
| SSA (new) | machtypes, by block parameter | per operation | SSA, block parameters | sinking, simplification; loops proposed |
| CFG | a machtype for each register | per operation | blocks over mutable registers | allocation, CSE, polling, combined allocation |
| Linear | none | none | a list | emission |

*Types.* `Val` is a root; `Int`, `Float`, code pointers and out-of-heap pointers are ignored by the collector; `Addr` is
a pointer into the middle of a block, and "must never be live across an allocation point or function call"
(`OX/backend/cmm.mli:20-63`) `[read]`. This is the kind system Rune lacks: its registers are G (tagged words, all roots)
and F (`lib/native/backend/items.sml`, `emit.sml:215-226`) `[read]`.

*Operations.* Loads carry a memory chunk (width and sign, and whether the word is a value), whether the place is
mutable, and whether the access is atomic; stores say initialisation or assignment; allocation carries its mode and
block kind; a poll is an operation. No operation traps: OCaml's integers wrap (`OX/backend/cmm.mli:330-600`) `[read]`.

*Tags cancel in the constructors of Cmm*, not in a pass: `tag_int` and `untag_int` look at their argument and undo each
other, shifts merge, and `ignore_low_bit_int` drops a tag nobody will read (`OX/backend/cmm_helpers.ml:1146-1165`,
`:747-782`) `[read]`. This needs trees, so the translation from Flambda 2 substitutes single-use bindings back into
expressions. Its authors call that "the most important optimization to perform when translating to cmm", since it
"completely eliminates the cost of tagging/untagging of intermediate values" in `(a+b)+c`
(`OX/middle_end/flambda2/docs/to_cmm.md:113-121`) `[read]`. It does not cross a join. A loop variable's representation
is chosen above, in Flambda 2, where tagged and untagged integers are different kinds.

**The passes** below Cmm, in order (`OX/asmcomp/asmgen.ml:511-622`; defaults in `driver/oxcaml_flags.ml:50-185`, copy at
`P/oxcaml-src/extra/`) `[read]`: vectorise (off by default, one block at a time); polling; the zero-allocation check;
combined allocation; CSE; dead code; copy propagation (off); allocation (IRC), **with its validator on by default**;
prologue with shrink-wrapping, validated; simplification; a CFG peephole; merging of blocks (off); block layout (off);
linear; an x86 peephole (off). The new SSA IR (`OX/backend/ssa/`, 5,221 lines with interfaces) replaces selection's
direct route when `-use-ssa` is given; it is off.

*Two safety rules worth copying as they stand:*

- CSE forgets every register of type `Addr` at an allocation or poll, since keeping one would extend a derived pointer's
  life across it. OCaml learnt this from a miscompilation, PR#6484. It also forgets every mutable load there, since a
  finaliser, a signal handler or a context switch may run (`OX/backend/cfg/cfg_cse.ml:381-390`) `[read]`.
- Combining allocations hoists the later block's reservation to the first while its stores stay, so the merged region
  may cross only instructions that are neither safepoints nor able to raise (`OX/backend/cfg/cfg_comballoc.ml:48-60`)
  `[read]`.

*The SSA IR's design.* Block parameters; explicit definitions; a call is a terminator with a continuation (go to a
block, return, raise, unreachable); selection's operations as its operations (`OX/backend/ssa/ssa_of_cmm.ml:26`); a
framework of reducers modelled on V8's Turboshaft, where a pass is a set of hooks on visiting and emitting an operation
and passes combine into one walk (`OX/backend/ssa/ssa_reducer.mli`) `[read]`. The sinking pass (merged 2026-12-04) never
sinks into a loop, never sinks what has an `Addr` argument (it would stretch that argument's life), and of loads sinks
only immutable ones (`OX/backend/ssa/ssa_sink.ml:16`, `:66-98`) `[read]`. Open requests extend it: bounds-check
elimination whose decisions are proved in Rocq (#7802, 29,240 lines added, not merged), recognition and sinking of
allocations (#8010, #8137), and machine-independent operations with selection as a later pass (#8643, "SSA with Cmm
primitives", which adds `ssa_selection.ml`) (`P/oxcaml-prs/`) `[read]`.

**What it measured or reports.** No run-time figure for the SSA IR, the validator or the LLVM route was found in what
was read.

**History.** The IR was not designed early and frozen. OCaml goes from expression trees to a machine list (`Mach`);
OxCaml replaced the list by a CFG over mutable registers, and in 2026 put SSA in front of that. The request ran from
April to September 2026. It was validated by comparing its CFG with the old selector's; on 2026-12-17 that check was
turned off by default, since optimisations make the two differ (#8725) `[read]`.

**The LLVM route** exists beside it and is labelled experimental. It needs a patched LLVM with three calling
conventions, passes the domain state and allocation pointer through every call as arguments and results, encodes frame
facts in statepoint identifiers, and in an open request marks heap pointers by an address space so that derived ones are
recomputed after calls (`OX/backend/llvm/llvmize.ml:399-440`; #8786) `[read]`.

**What Rune should take.** The machtypes; the rule for `Addr`; the invariant of combined allocation; the reducer idea
(one walk for many local rewrites keeps compile time down); a validator that is on by default. **What not:** the delay.
OxCaml's SSA holds machine instructions because selection already happened, and #8643 is now undoing that. An IR below
`Low` should be machine-independent from the start.

#### S2.2 SML/NJ: `cfg.sml` and LLVM

**What it is.** Release line 2026.x, `R/smlnj` at `6c476227`; the IR is `R/smlnj/compiler/CodeGen/cfg/cfg.sml`, 189
lines, read in full. The last S1.5 has the chain above it.

**The IR** `[read]`:

| Question | Its answer (`cfg.sml`) |
|---|---|
| Types | `LABt`, `PTRt`, `TAGt`, `NUMt{sz}`, `FLTt{sz}` (`:109-114`). For the collector the first three are one class |
| Raw values | sized in bits: `NUMt`, `FLTt`; extension, truncation, bit casts and conversions are operations (`:61-67`) |
| Arithmetic | two families: `ARITH`, a statement, "may overflow" (`:25-41`); `PURE_ARITH`, an expression, wraps (`:43-62`) |
| Division | in both; the divisor "is never zero", tested before. A comment asks whether it should leave the first |
| Memory reads | `LOOKER` (mutable: `DEREF`, `SUBSCRIPT`, `RAW_LOAD{kind,sz}`) apart from `PURE` (`PURE_SUBSCRIPT`, `RAW_SELECT`) |
| Memory writes | `SETTER`; `UPDATE` against `UNBOXED_UPDATE` says whether a barrier is needed |
| Allocation | `RECORD{desc,mut}`, `RAW_RECORD{desc,align,fields}`, `RAW_ALLOC{desc,align,len}` (`:19-23`) |
| Calls | `APPLY`, `THROW`, `GOTO`; arguments with types; no return: continuations are explicit |
| Safepoints | `LIMIT` as a branch, `CALLGC` as a statement with its roots and new names |
| Derived pointers | none: an address exists only inside a load or store, as base and index |
| Form | trees of expressions under a CPS-like sequence; branches carry a probability in thousandths |

*Tag arithmetic is local and at the translation* (`R/smlnj/compiler/CodeGen/cps-to-cfg/tagged-arith.sml`, 234 lines): an
addition strips one operand's tag and adds with a trap, a multiplication strips one and untags the other, a quotient can
overflow only where its result is tagged again (`:187`). A value used once is substituted into its use, so tags cancel
in trees; a mutable read or a trapping operation is always bound to a name, so it never moves `[read]`.

*LLVM's passes* are chosen by hand: lower-expect, CFG simplification, instruction combining, reassociation, early CSE,
GVN, SCCP, dead code, CFG and instruction combining again, at the code generator's level `Less`. No loop pass, and no
switch table, since code objects move (`P/smlnj-llvm21-src/mc-gen.cpp:104-133`) `[read]`.

**What it measured or reports.** The paper (Farvardin and Reppy, IFL 2020) could not be fetched: the author's host fails
certificate verification. No run-time figure is established.

**What Rune should take.** The split between reads that may move and reads that may not, and the barrier in the store's
name; raw records with a field list; address arithmetic only inside memory operations. **What not:** trapping arithmetic
as an effect (S2.8). SML/NJ can afford it because it optimises nothing across it.

#### S2.3 MLton below SSA, and two measurements of LLVM

**What it is.** `R/mlton` at `b15e2d289`. The last S1.4 has its SSA passes and S2.4 its frames.

**The IR** `[read]`. RSSA: statements bind, move, make objects, apply primitives; transfers call, switch, raise, return.
Addresses are operands (`Offset{base,offset,ty}`, `SequenceOffset{base,index,offset,scale,ty}`), never values, so a
derived pointer cannot be written (`R/mlton/mlton/backend/rssa-tree.sig`). Every operand has a representation type: bit
width, object pointer with its set of type constructors, C pointer, real (`backend/rep-type.sig`).

**The passes** (`R/mlton/mlton/backend/rssa-simplify.fun:19-37`) `[read]`: shrink, collect statics, insert checks,
bounce variables, implement handlers and profiling, order functions. No CSE, no motion, no strength reduction: MLton
does them on SSA, with overflow predicates and array operations visible there, and leaves the rest to its code
generators.

- *Checks.* One limit check covers all allocation on the paths up to the next, placed by default at loop headers and at
  their exits; allocations below a fixed slop need no addition to test (`backend/insert-checks.fun:10-60`) `[read]`.
- *Bounce variables* (2019) splits live ranges around loops, in front of an allocator that gives a variable one place
  for its life (`backend/bounce-vars.fun:9-21`) `[read]`. Rune's allocator has the same limit (`alloc.sml`), so this is
  a cheap step before a new one.

**What it measured or reports: LLVM against the native code generator** `[reported; ratios computed here]`:

| Source | Programs | Geometric mean | Median | Faster by > 5% | Slower by > 5% |
|---|---:|---:|---:|---:|---:|
| Leibig, MS project, RIT, 2013, table 4.5 (`P/mlton-llvm-leibig/`) | 41 | 0.90 | 0.96 | 19 | 12 |
| Pull request #292's table, 2019, both with the new overflow primitives (`P/mlton-overflow-prs/`) | 44 | 0.78 | 0.98 | 18 | 9 |

`flat-array` is left out of both: LLVM computes it at compile time. In 2019 the winners are loops (`mandelbrot` 0.29,
`vector32-concat` 0.28, `peek` 0.16, `tensor` 0.31, `imp-for` 0.45, `matrix-multiply` 0.48) and the losers are
call-heavy (`hamlet` 2.21, `model-elimination` 1.47, `knuth-bendix` 1.45, `fib` 1.22). The median program gains 2%, and
without the eleven best the mean of the rest is 1.02.

**What Rune should take.** The table is the best published prior for E1 and it supports the plan's first objection: half
the programs gain nothing. It also warns against reading a mean, since eleven of 44 programs make all of it. Coalesced
limit checks need no new IR. **What not:** RSSA's lack of passes as an argument that none are needed. MLton's SSA
already sees what Rune's `Low` hides.

#### S2.4 GHC: Cmm and LLVM

**What it is.** `R/ghc` at `902339d332` (2025-12-17); the paper is Terei and Chakravarty, "An LLVM Backend for GHC",
Haskell Symposium 2010 (`P/ghc-llvm-haskell10/`), which the last S2.6 had not read.

**The IR** `[read]`. Cmm types have a category (GC pointer, bits, float, vector) and a width
(`R/ghc/compiler/GHC/Cmm/Type.hs:57-76`). An addition to a GC pointer keeps the category (`Cmm/MachOp.hs:446`), so an
interior pointer has a root's type; nothing in the type system stops it from living across a call. The code generator
must never bind one. Overflow is a second result (`MO_AddIntC`, `MO_SubIntC`), since Haskell's `Int` wraps and only some
libraries ask.

**The passes** (`Cmm/Pipeline.hs:67-175`) `[read]`: control flow, common blocks, switch plans, proc points, stack
layout, sinking and inlining, control flow. Sinking moves an assignment towards its use and inlines single uses,
tracking which memory each reads; it gives up at joins, and its comments list the loop it does not improve
(`Cmm/Sink.hs:29-133`).

**What it measured or reports** `[reported]`. On nofib the native generator and LLVM are equal (native 0.1% faster,
table 3). On LLVM's own code, `-O2` against no optimisation gains 2.4% and `-O3` 1.3% (table 4). On Repa, one core, LLVM
is 2.88 times faster on matrix multiplication, 1.59 on Laplace, 1.01 on FFT (table 5). Compiling natively takes 64.8%
less time (table 6). The authors' guess is that Cmm is "essentially memory bound" with little register pressure. Type
checks in LLVM found 10 of 15 late bugs (section 6.3).

**History.** Fifteen years later the native generator is still the default (`R/ghc/docs/users_guide/codegens.rst:24-27`)
`[read]`. The equal result and the compile time are reason enough `[inferred]`.

**What Rune should take.** The second measurement of objection 1. A kind for each value with a check, which GHC lacks.

#### S2.5 Chez, SBCL and Manticore

**Chez Scheme** 10 (`R/ChezScheme/s/cpnanopass.ss`; the last S1.9 has its history) `[read]`. Flonums are unboxed within
a procedure by one pass of union-find: variables joined by copies and loop arguments form a class, any use that needs
the box makes the whole class boxed (`:2789-2958`). It is all or nothing, linear, and has no costs. A second pass places
stack-overflow and event checks and strips those dominated by another (`:2960-3150`), and a third marks blocks that lead
to errors as cold. Release notes give the change and no figure.

**SBCL** (`P/sbcl-src/`, `604c63799c`, 2026-12-24) `[read]`. Each temporary gets the storage class of least summed cost
over all its reads and writes, from cost tables of the instruction templates, and coercions are inserted where a
template wants another (`src/compiler/represent.lisp:231-292`, `:480`). In September 2026 a pass was added in front of
it, because costs alone "will select fixnum VOPs even if the values are untagged" (commit `bbb33ff89f`): it draws a
graph of values with tagged as source and untagged as sink, edge capacities as conversion costs, and takes the minimum
cut (`select-tagging.lisp:17-19`, `:138-300`). It reported 3.5 KB less code in SBCL itself, and one follow-up commit is
titled "Select tagging is slow" `[reported]`. No run-time figure was found.

**Manticore** (`R/manticore/src/tools/mc/cfg/cfg.sml`, 2020) `[read]`. First-order CPS blocks: select, update, allocate
in the local or global heap, promote, `HeapCheck` as a transfer with its byte count. It has an address-of-field
operation (`E_AddrOf`), so a derived pointer is a value, with no rule about safepoints in the IR. Its LLVM result is in
the last S1.5.

**What Rune should take.** Chez's union-find is the right size for reals and 64-bit integers. SBCL is the
counter-example (greedy choice by local cost was not enough after decades), but its gain on tags is small and its cost
was felt.

#### S2.6 Removing tags and boxes

**What works locally, and what needs the whole function** `[read]`:

| System | Method | Where | Crosses joins? |
|---|---|---|---|
| OCaml, OxCaml | constructors that cancel; trees by substitution | translation to Cmm | no (boxes: `let` and `if`, not calls) |
| SML/NJ | rules at translation; trees | CPS to CFG | no |
| MLton | none needed: integers have no tags; conversions cancel by rule | SSA | it has no tags |
| Chez | union-find over copies and loop arguments | one procedure | yes, all or nothing |
| Dart | a representation for each phi, then conversions at each use | one function | yes, by phi |
| V8 | use information backwards to a fixpoint, types forwards, then lowering | one function | yes |
| SBCL | least cost for each temporary; now a minimum cut for tags | one component | yes |

*Dart* is the simplest that handles loops. A phi of doubles is unboxed by its type; an integer phi is unboxed if all its
inputs are, and ahead of time on 64-bit machines always; then each use converts where representations differ
(`R/dart-lang/sdk/runtime/vm/compiler/backend/flow_graph.cc:2343-2440`, `:2520-2570`). *V8* needs three phases, 6,185
lines, because the use decides the lowering: a value only used as 32 bits may drop its overflow test
(`R/javascript/v8/src/compiler/simplified-lowering.cc:54-85`, `:1220-1252`, `:1828-1838`). Its problem is type feedback;
SML's types answer it before `Low`. *PyPy* and *Graal* remove boxes by escape analysis, which the last S3.12 has.

**For Rune the two problems have different sizes** `[inferred]`.

- *Tags of `int` are cheap and carry the overflow test.* A 63-bit integer held as `2n+1` or `2n` overflows exactly when
  the 64-bit addition does, so the processor's flag is the test (`lib/native/native_sequences.sml:135-142`: three
  instructions, and with a constant one addition and a branch, `select.sml:1230-1239`). Held as plain `n` it does not,
  and an addition needs a further test. Untagging everything would make additions worse. What helps is a third form,
  `2n`: chains of additions strip once and tag once. Multiplication, comparison with a length and indexing want `n`
  (`:140-144`, `:112-115`), unless the index is scaled by 4 instead of 8, as OCaml does
  (`R/ocaml5/asmcomp/cmm_helpers.ml:728-753`).
- So integers need the *forms* as distinct operations (strip, untag, tag) and local cancelling, which GVN and rewriting
  give. A choice for each phi saves at most an instruction or two an iteration.
- *Boxes of `real` are dear*: about 6 instructions to encode and 8 to decode (planning report A, line 85). Class F
  already keeps them raw inside a function. What is left is arguments, results and fields.
- `2n` has the low bit clear, so in a slot the collector would take it for a pointer. It cannot exist before values have
  kinds. This is the strongest argument for kinds, stronger than derived pointers.

#### S2.7 A moving collector and an optimiser

**Who allows what across a safepoint** `[read]`:

| System | Heap moves? | Derived pointer across a safepoint | How it is kept safe |
|---|---|---|---|
| OCaml, OxCaml | yes | forbidden | type `Addr`; CSE kills it (S2.1) |
| Dart | yes | forbidden, and across a block | graph checker |
| MLton, SML/NJ | yes | cannot be written | addresses are operands |
| HotSpot C2 | yes | allowed | map entries pair it with its base; the base's life is stretched |
| LLVM statepoints | yes | allowed | relocation names the base |
| .NET | yes | allowed, inside an object only | the collector finds the object `[inferred]` |
| Julia | mostly not | allowed | an address space; the base is rooted instead |
| Go | no | allowed, if it points into its object | the heap does not move |
| GHC | yes | not prevented by the type | convention of the code generator |

- Dart's checker is the rule to copy, as an assertion: an unsafe untagged pointer's uses lie in the defining block, not
  in a phi or return, with no instruction between that can collect
  (`R/dart-lang/sdk/runtime/vm/compiler/backend/flow_graph_checker.cc:466-484`). It made address calculation its own
  operation so that nobody hides one in an integer (`il.h:8076-8084`).
- C2's price is a pass that finds the base of every derived phi and stretches its life to every safepoint
  (`R/java/jdk/src/hotspot/share/opto/chaitin.hpp:683-688`), and a table filled and emptied at each collection
  (`compiler/oopMap.hpp:477-483`). Rune's collector finds roots by tag in slots that describe themselves; pairs would
  need a map for each safepoint, which it does not have.
- .NET has real interior pointers, and its new strength reduction still refuses to make one in a loop with a suspension
  point, or where it cannot prove that the pointer stays inside its object
  (`P/dotnet-jit-src/inductionvariableopts.cpp:1619-1633`).
- Go's heap does not move, and still its loop-invariant motion refuses pointer arithmetic: it "may be guarded by
  conditionals and thus could materialize a bad pointer across a safepoint"
  (`R/golang/go/src/cmd/compile/internal/ssa/licm.go:65-67`).
- Julia places roots late and runs LLVM first, so that a value used only on a dead path is never rooted
  (`R/JuliaLang/julia/doc/src/devdocs/llvm.md:215-245`). Casts between pointers and integers are forbidden in its heap
  address spaces, or the optimiser would hide a root.

**What is lost if none may cross.** A pointer that walks an array in a loop with a call or an allocation; an address
hoisted out of such a loop. The loop must then form the address again from base and index. x86-64 does that inside the
access, `[b + i*8 + 8]`; AArch64 needs one addition for the header's displacement `[inferred]`. A loop without a
safepoint loses nothing. A loop whose only safepoint is a poll at its back edge can keep the pointer if the poll's slow
path forms it again. The loss is small; the loss of *hoisted lengths and raw values* would be larger, and those are
integers, which may cross.

**Combining allocations.** Clifford, Payer, Starzinger and Titzer, "Allocation Folding Based on Dominance", ISMM 2014
(`P/alloc-folding-ismm14/`): V8 folds an allocation into one that dominates it if nothing between can move the first.
The saving is less in the limit tests than in the barriers: objects of one group are young together, so stores among
them need none. RayTrace gains over 10% from folding alone, over 20% from removing barriers by dominance alone, over 70%
from both; with both, EarleyBoyer gains 14%, Splay over 10%, TypeScript 4%, others 2 to 3%, most of Kraken under 1%
(section 4) `[reported]`. Two warnings: reserved space that a branch does not use is waste (groups were 50 to 80% used
in most programs), and V8's barrier was dear.

In SML most stores into fresh objects are initialisations already, which take no barrier. The gain left is the limit
test and the counter, one of each a group instead of one of each an object `[inferred]`.

**Barriers.** Every system decides by the same local facts `[read]`: the object is the youngest allocation of this group
(`R/javascript/v8/src/compiler/memory-lowering.cc:681-690`), the value cannot be a young pointer (a constant, a small
integer), or the old contents are known to be zero (`R/golang/go/src/cmd/compile/internal/ssa/writebarrier.go:81-140`).
The fact dies at a safepoint. Rune's barrier is about 30 instructions when taken
(`lib/native/native_sequences.sml:60-93`); `setElementImm` is the same store without it.

#### S2.8 Checks that raise

**How a check is represented** `[read]`:

| System | Language rule | Form in the IR | What is done |
|---|---|---|---|
| MLton | raises, catchable | wrapping op, and a pure predicate; an ordinary branch | removed by dominating tests; fused in the back end |
| C2 | `Math.addExact` raises | `OverflowAddI`, a comparison | folded by ranges; never fused: the sum is computed twice |
| Graal | the same | logic node, and an exact op guarded by it | fused into a split with two successors |
| PyPy | falls back to big integers | op that sets a flag, then a guard | dropped by integer bounds; fact used after |
| SML/NJ | raises | trapping statement | nothing moves across it |
| Swift | the process ends | pair of value and bit, then `cond_fail` | removed, and hoisted out of loops |
| Go | bounds panic; no overflow test | `IsInBounds`, a pure comparison, and a branch to the panic | removed by `prove`; not hoisted |
| .NET | bounds throw | check node | removed; loops and blocks cloned |
| Ada | raises, but loosely | front end | may be omitted, or raised early |

**MLton's change is the best evidence there is on the form.** Until 2018 checked arithmetic was a transfer with an
overflow successor. It was replaced by `Word_add` with `Word_addCheckP`, both functional
(`R/mlton/mlton/atoms/prim.fun:878-898`), in two requests, October 2018 and March 2019. What they report `[reported]`
(`P/mlton-overflow-prs/`):

- Native code: the first request lists seven programs, `md5` at 1.06, `lexgen` at 0.92, the rest within 2%; over the
  second 0.997 geometric mean on 45 programs, median 1.00, none off by more than 5%. Lines: 5,399 added and 546 deleted,
  then 372 added and 2,434 deleted.
- Fusion is not free. C2 never does it: `x86.ad:15813-15824` adds into a register it throws away
  (`R/java/jdk/src/hotspot/cpu/x86/`). GCC did not always merge the pair, and `md5` computed everything twice; an
  explicit fusion was added to the C and LLVM routes (`68f8512b6`), but is off by default (`control-flags.sml:260`). The
  native peephole fuses only adjacent ones.
- One thing was lost: after `if CheckP (n, m) then raise`, a second test of the same sum is a second branch, unless a
  pass carries facts down from a branch. Trapping operations gave that by dominance.

**Precision decides what may be done** `[inferred]` from the systems above. In SML `Overflow` and `Subscript` are values
that a handler sees, so a check may be removed if implied, and moved only over operations without effects. Hoisting out
of a loop must not raise early. Nor may what a check *guards* be hoisted above it. Go learnt this in 2026: its motion
pass lifted a division out from under its test for zero (commit `9c688e3f4d`), and ten days later the rule was turned
round, from a list of operations that may not be lifted to a mark on each that may (`f93424692d`) `[read]`. In Rune the
same holds for a field read under a tag test. That leaves three methods for checks:

1. *Remove what a dominating fact implies*: Go's `prove`, .NET's range check, MLton's tests of `x+1` after `x < n`
   (`R/mlton/mlton/ssa/redundant-tests.fun:360-420`). It asks whether the induction variable itself can overflow
   (`P/dotnet-jit-src/rangecheck.h:47-49`).
2. *Combine neighbours by cloning.* .NET tests `i >= 0 && i < n - 8` once in front of four accesses, and keeps the block
   with its checks as the slow path (`P/dotnet-jit-src/rangecheckcloning.cpp:12-36`). The order of exceptions is the
   slow path's. This is the form that suits SML best: no deoptimisation, exact, and it is local.
3. *Clone the loop* on the same condition.

Not available: C2's and Graal's predicates, which leave the code by deoptimisation
(`R/java/jdk/src/hotspot/share/opto/loopPredicate.cpp:41-50`); Swift's hoisting, legal since a trap ends the process
(`R/swiftlang/swift/lib/SILOptimizer/LoopTransforms/BoundsCheckOpts.cpp:1460-1478`); Ada's permission to raise somewhere
in the sequence of statements, "possibly earlier" (Ada RM 2022, 11.6(6/5)).

Swift merges neighbouring `cond_fail`s into one test of a disjunction, but **not overflow checks**: "We typically
generate more efficient code with separate jump-on-overflow"
(`R/swiftlang/swift/SwiftCompilerSources/Sources/Optimizer/FunctionPasses/MergeCondFails.swift:45-46`). GNAT chose not
to use Ada's licence, since its back end's CSE works poorly on expressions that can raise
(`R/gcc/gcc/ada/exp_util.adb:14629-14637`): the same finding as MLton's, from the other side.

#### S2.9 Tiers written in the host language

**What was found, system by system.**

- **Graal in the Java heap, and libgraal.** The compiler's own documentation names two faults of the first form: it "can
  reduce application object locality and increase GC pause times" and makes heap sizes hard to set; and it starts in the
  interpreter. Compiling it with C1 only helps, "at the cost of slower compilation speed". libgraal, a native image of
  the compiler, "uses memory separate from the HotSpot heap and it runs compiled from the start"
  (`R/java/graal/compiler/README.md:82-102`) `[read]`. The figures in the project's article could not be fetched.
- **What the first form cost.** Barrett, Bolz-Tereick, Killick, Mount and Tratt, "Virtual Machine Warmup Blows Hot and
  Cold", OOPSLA 2017 (`P/warmup-barrett-oopsla17/`): on binary trees Graal 0.18 and HotSpot have the same steady time
  (0.186 and 0.183 s an iteration), but Graal needs 6.6 s to reach it and HotSpot 1.2 s; on the older machine 25.8 s
  and 0.84 s. Start-up is 0.35 s against 0.15 s (table 3) `[reported]`. Few other cells of the tables can be compared,
  since most runs reached no steady state.
- **Jikes RVM** (Jalapeno). Arnold, Fink, Grove, Hind and Sweeney, "Adaptive Optimization in the Jalapeno JVM", OOPSLA
  2000 (`P/jalapeno-adaptive-oopsla00/`): the boot image holds the optimising compiler compiled by itself; compilation
  runs in threads. All adaptive work takes 8.6% of a short run's time and 6.0% of a long one's, about half of it
  compiling (section 6.4), on two processors `[reported]`. A model weighs a method's expected time against its compile
  time; compiling everything at the top level was the worst choice for short programs and the best for long ones. Within
  a year of a port its performance was 95% of IBM's product (Alpern et al., IBM Systems Journal 44(2), 2005)
  `[reported]`.
- **Julia** splits: inference and optimisation in Julia, code generation in LLVM. Three guards: the compiler runs in a
  frozen *world*, so a user who redefines a library function does not change it; a counter stops inference entered from
  inference at depth three; a method already being inferred on this thread is not inferred again but interpreted
  (`R/JuliaLang/julia/src/gf.c:420-476`) `[read]`. To save start-up it caches native code for each package.
- **SBCL** compiles in the program's heap, always. Its one concession is that `compile` leaves the user's arena before
  it allocates (`P/sbcl-src/sbcl/src/compiler/main.lisp:1894`) `[read]`.
- **Racket on Chez** compiles forms up to 10,000 terms and interprets the outside of larger ones
  (`R/racket/racket/src/cs/README.txt:150-153`) `[read]`: a resident compiler needs a size limit.
- **PyPy** writes its JIT in RPython and translates it to C ahead of time. The compiler is never cold; the program is.
  Its FAQ asks for runs of "at least one second, preferably at least a few seconds"
  (`R/python/pypy/pypy/doc/faq.rst:265-270`). Releases 4.0 and 5.0 cut warm-up by 20 to 30% and JIT metadata by as much
  `[reported]`.
- **Sista** (Bera, Miranda, Felgentreff, Denker, Ducasse, ManLang 2017, `P/bera-sista-manlang17/`): an optimiser in
  Smalltalk that writes *optimised bytecode*, kept in the image, over a C baseline JIT that turns it into machine code.
  Machine code takes under 1% of the time. The optimiser may take up to 0.4 s a method. Its authors liked debugging it
  while it ran; against it, any library class the optimiser uses becomes part of the runtime, and editing one "may break
  the optimizer compiler and crash the runtime" (section 7.4) `[reported]`.
- **Bee** (Pimas, Burroni, Arnaud, Marr, DLS 2017, `P/pimas-dls17/`): a whole Smalltalk runtime in Smalltalk, close to
  Pharo's C one at its peak. The figures are of code compiled ahead of time, without the JIT loaded `[reported]`.
- **.NET** is the reverse: the ahead-of-time compiler ILC is C#, and its code generator is the C++ JIT
  (`P/dotnet-jit-src/ilc-architecture.md:45`) `[read]`.
- **Maxine**: the paper (Wimmer et al., TACO 2013) was not found in an open copy. Nothing is claimed.

**What nobody reports** is the ratio this roadmap needs: the same algorithm in the host language and in C. Graal and C2
are different compilers. E12 has to measure it.

**What the evidence says of an SML tier 3.**

- *Peak quality is no argument for C.* Graal, Jikes and Bee came level with their C and C++ rivals, or close to them.
- *A cold compiler is.* The compiler must be native code before the program starts. Rune has the means: `rune --native`.
- *Its heap must be its own.* Graal's own documentation names longer pauses as the price of sharing. Rune's collector
  copies, so a compiler's live graph is copied with the program's; memory limits, `Runtime.save`, finalisers and counts
  would see it. A second VM in the process, with bytecode in and a code object out, is libgraal's shape `[inferred]`. It
  also removes the self-tiering loop, since that VM runs native code only, and masked interrupts and world changes with
  it.
- *It will run on the program's thread* (`concurrent-runtime` D57, planning report D), as in SBCL, Racket and Julia;
  Graal and Jikes compile in threads of their own. At about 1.1 million instructions a function (planning report B) that
  is a pause of a fraction of a millisecond each `[estimate]`; it must be capped by size, as Racket does, and paid back,
  as Jikes' model demands.
- *Sista shows a cheaper split*: the optimiser in SML, its output register bytecode, tier 2 as its back end. It gives up
  machine-level gains and keeps inlining by profile, which is where Jikes saw 11% on average and 73% on one program
  (section 6.3) `[reported]`.

**Strongest argument against any of it.** For Rune's programs there is an ahead-of-time compiler with the whole program
in view, which none of these systems had. A tier 3 serves only code that arrives late: the REPL and `Runtime.link`. The
cheaper answer for those may be to load ahead-of-time code into a running VM.

#### S2.10 Calls and registers

**Unboxed conventions** `[read]`. GHC splits a function by strictness into a wrapper and a worker that takes and returns
unboxed values, several at once in registers; a worker gets at most 10 arguments unless the original had more
(`R/ghc/docs/users_guide/using-optimisation.rst:964-973`). OxCaml does the same by annotation: `[@unboxable]` makes the
function "a thin wrapper around the unboxed version", inlined at known calls, while an indirect call still boxes
(`OX/middle_end/flambda2/docs/unboxed_params.md:16`, `:54-55`); a whole-program pass that changes conventions exists and
is off by default. Both leave the back end one job: a signature with a class for each argument and result. SML/NJ puts
the types in the call itself (`APPLY of exp * exp list * ty list`). MLton passes in stack slots with their real types.

**Registers a callee leaves alone.** Go has none: "There are no callee-save registers"
(`R/golang/go/src/cmd/compile/abi-internal.md:221-223`). Nor do OCaml's own calls (`OX/backend/amd64/proc.ml:788`) or
Rune's. The published figures:

| Source | What | Result `[reported]` |
|---|---|---|
| Chow, PLDI 1988, table 1 (`P/chow-pldi88/`) | allocation across calls, bottom-up over the call graph, 13 C and Pascal programs | cycles -0.2 to -12.0%, one +2.6%; median -2.5%. Scalar loads and stores: median -14.6% |
| the same | shrink-wrapping alone | "barely noticeable" but for one program |
| Appel and Shao, Princeton TR-326-91, figures 6 and 7 (`P/appel-shao-callee/`) | 2 or 3 callee-saved registers in SML/NJ's continuations | 7% on MIPS, 18% on SPARC |
| LLVM's IPRA, 2016 | on the test suite | reported mixed on the list; on by default for AMDGPU only (`AMDGPUTargetMachine.h:103`) |

**For Rune** `[inferred]`. A value kept in a register across a call that may collect must be found there. Rune finds
roots in slots, by tag. So a register can survive only a known callee that reaches no safepoint, or hold a value that is
not a root: a raw integer, a real. Both are clobber sets computed bottom-up over `CallK`, which needs no new convention.
Appel and Shao's gain came largely from smaller continuation closures on the heap, which Rune does not have, so 7 and
18% do not transfer; Chow's 2.5% is the better prior. Raw arguments and results are the larger prize where reals are
used, since each crossing costs an encoding and a decoding.

#### S2.11 What the IR below `Low` should contain

One level: SSA with block parameters, machine-independent, between `Low` and items that are data. Each row is a
recommendation, its precedent, and the strongest counter-example.

| Part | Recommendation | Precedent | Strongest counter-example, and the answer |
|---|---|---|---|
| The level | one, before selection | OxCaml's SSA (2026), #8643 | MLton optimises nothing on RSSA and wins. Its SSA sees overflow, lengths and representations; `Low` does not |
| Types | `i8` to `i64`, `f64`; widths for the future C reader | SML/NJ, Cmm | OCaml has one `Int` and does well. Widths cost little and `Word8` arrays need them |
| Kinds of a word | value (a root); raw; derived address, with its base; code | `machtype` | SML/NJ treats tags and pointers alike. But `2n` and an address must not reach a slot |
| Safepoints | on operations: allocation, poll, call | all of them | none |
| Derived pointers | allowed as values; a verifier refuses one that lives across a safepoint | OCaml, Dart | C2 allows it and pays with tables. MLton's operands are simpler still: start there if strength reduction is not planned |
| Overflow | wrapping op and pure predicate, over the same operands | MLton, Graal | SML/NJ traps; C2 pays the second addition always. Selection must fuse at any distance in a block, and a test must count the pairs left |
| Early | on each operation, whether it may be computed before the test that guards it; no by default | Go (2026) | none |
| Other checks | a pure comparison and a branch to a block marked cold | MLton, Go | .NET has a check node, easier to recognise. Keep a mark that says which exception and which position |
| Facts | carried down from branches | Go's `prove`, MLton | without it a repeated check stays twice. It is a must with pure predicates |
| Tags | `strip`, `untag`, `tag` as operations; rewriting | OCaml, SML/NJ | SBCL found local costs insufficient. For `int` the difference is an instruction or two an iteration |
| Boxes | one representation for each class of phis and copies | Chez, Dart | V8 needs three phases; it lacks types |
| Memory | base, index, scale, displacement; width; mutable or not; initialising or not; alias class; atomic | Cmm, SML/NJ | none against. `concurrent-runtime` D46 needs the last |
| Barrier | in the store's operation, removable until selection | SML/NJ, V8 | generated from `masm.c` today; keep that, expanded at selection |
| Allocation | one operation with header and bytes; a group formed by a pass between safepoints and raises | OxCaml, V8 | MLton coalesces only the check. Same saving without groups, but no barrier facts |
| Calls | arguments and results with types; clobber set; may collect; may raise; may suspend | SML/NJ, OxCaml | `Low`'s calls are words. M23 of `concurrent-runtime` needs the last |
| Exceptions | explicit edges, as in `Low` | OxCaml's terminators | none |

**Checks on it.** A verifier for kinds, dominance and safepoints after every pass (Dart); the allocator's validator on
by default (OxCaml); type checks found two thirds of GHC's late LLVM bugs. OxCaml first compared its SSA's output to the
old selector's, then had to turn that off once passes changed the code: a comparison is good for the first milestone
only.

**Order that this evidence favours.** Kinds first, since nothing else is safe without them. Then the overflow predicate
with its fusion and facts from branches. Then memory operations and local tag rewriting. Then allocation groups. Loops
last: cloning for bounds checks before anything that hoists.

**The strongest argument against all of it** is GHC's table 4: LLVM's whole `-O2` gained 2.4% on code of this kind. The
answer is that GHC's Cmm had already lost what LLVM needed to know (which memory is immutable, which words are tags),
and that Rune's own census is what must decide, not a survey: E1 and E2.

#### S2.12 Not established

- SML/NJ's gain from LLVM: the paper could not be read.
- libgraal's effect in figures, and any published ratio of one compiler algorithm in C and in a host language.
- Maxine's results; LLVM IPRA's final table (behind a linked document).
- OxCaml's gain from its SSA IR, its validator's compile time, and why the IR is still off.
- Whether tag choices by minimum cut change SBCL's run time.
- The run-time effect of Rune's 2n form: it is an instruction count by inspection, not a measurement.

### S3. Trust, raw fields, portable code, and measuring under noise

Read by agent S3 on 2026-12-25; nothing was built. It continues S2.17, S2.18, S4.9 and S4.16 of
`docs/plans/performance/ir-and-optimization.md` and does not repeat them. Rune is cited at `f384075dac` (`cg-base`).
`papers/` below is `~/.cache/claude-rune-drafts/native-codegen/survey/papers/`; each directory there has a `SOURCE.txt`
with the address and the date. S3.1 to S3.5 are the survey, S3.6 to S3.8 what follows from it: a test plan, a
recommendation on raw fields and a protocol for measuring.

#### S3.1 Checking an optimising back end

**What it is.** Six ways to find a wrong compiler without proving it right. They differ in what they need: a second
description of the machine, a solver, a second engine, or only the compiler's own data.

| Method | Example | Its size | What it found | What it misses |
|---|---|---|---|---|
| Allocator checker | regalloc2, `checker.rs` | 1,011 lines | run in fuzzing, no public count | the rest of the back end |
| | CompCert (Rideau and Leroy, CC 2010) | 350 lines, 900 of proof | "several mistakes" in its authors' own spilling | |
| | OxCaml, `regalloc_validate.ml` | 1,937 lines | no public count | |
| Translation validation | Alive2 (Lopes et al., PLDI 2021) | large; needs Z3 | 47 bugs reported, 28 fixed, in LLVM's middle end | loops past a bound; big functions |
| | arm-tv (Berger et al., OOPSLA 2025) | 14,400 lines | 45 miscompilations, 39 fixed, in LLVM's AArch64 back end | 40% of SPEC's functions time out |
| Checked rewrite rules | Crocus (VanHattum et al., ASPLOS 2024) | specifications by hand | 3 known bugs again, 2 new | a wrong specification |
| | Arrival (McLoughlin et al., OOPSLA 2025) | 12,600 generated lines of machine semantics | an `sdiv` fault that Crocus could not see | a rule applied in the wrong place |
| Random programs | Csmith (Yang et al., PLDI 2011) | large | over 325 bugs in 11 C compilers in three years | what the generator never makes |
| | YARPGen (Livinskii et al., OOPSLA 2020) | large | over 220 | |
| | Midtgaard et al., ICFP 2017 (OCaml) | about 1,000 lines | 6 bugs, 4 of them new, all in OCaml's native back end | |
| Metamorphic | Orion, EMI (Le et al., PLDI 2014) | small, on existing programs | 147 confirmed, most of them wrong code | |
| | alive-mutate (Fan and Regehr, CGO 2024) | on Alive2 | 33 bugs: 19 wrong code, 14 crashes | |
| An IR's interpreter | Cranelift | 4,455 lines, and 2,689 of generator | part of its fuzzing, no count of its own | what the IR does not say |

All figures `[reported]`, line counts of sources `[counted]`: `papers/regalloc2-src/src/checker.rs`,
`papers/oxcaml-regalloc-src/backend/regalloc/regalloc_validate.ml`,
`/home/ruud/reference/wasmtime/cranelift/interpreter/src` and `.../cranelift/fuzzgen/src`.

**The allocator checkers** agree on the idea and differ in direction.
- regalloc2 goes forward: for each place, the set of virtual registers whose value it holds, intersected where paths
  meet; a use must find its register in its place's set. Cranelift runs it behind the flag `regalloc_checker`
  (`/home/ruud/reference/wasmtime/cranelift/codegen/src/machinst/compile.rs:80-93`), which its fuzz target turns on
  (`/home/ruud/reference/wasmtime/fuzz/fuzz_targets/compile.rs:12-20`) `[read]`.
- Rideau and Leroy go backward: equations between a virtual register and a place, which must be satisfied at the entry.
  Validating costs 20% of allocation and 6% of compiling, had no false alarm on their tests, and replaces a proof of
  more than 4,300 lines about the allocator (their Section 5) `[reported]`.
- OxCaml's is that design carried to a control-flow graph, with exceptions and rematerialisation. It is an option,
  `-regalloc-validate`, with a test of its own that feeds it wrong allocations `[read]`.

Rune has one already: `NativeAlloc.check`, 67 lines, "regalloc2's in kind" (`lib/native/backend/alloc.sml:609-677`)
`[read]`. It has two limits that a new allocator will meet. It holds *one* origin per place, not a set, so a move that
coalescing deleted would be refused although it is right. And the entry of a handler is *trusted*: every slot is taken
to hold its register's value (`lib/native/backend/alloc.sml:636-644`), so an allocator that splits a range around a
call, or lets two ranges share a slot, could leave a stale slot on the way into a handler and the check would pass it
`[inferred]`. `NativeVerify` works out the slots' liveness again and does cover handlers, for the collector's masks
(`lib/native/backend/verify.sml:10-22`), but not which value a slot holds.

**Translation validation** asks a solver whether the code after a pass refines the code before it.
- Alive2 has no false alarm by design and pays with incompleteness. LLVM's unit tests take 2.5 hours on 8 cores. On
  gzip, 2,600 pairs differed: 884 were proved, 4 refuted, 905 timed out, 60 ran out of memory and 754 were not supported
  (Section 8). It found 29 of 36 known bugs, and 6 faults in Z3 `[reported]`.
- arm-tv lifts AArch64 code to LLVM IR and asks Alive2. It found *no* miscompilation in SPEC's code. Its bugs came from
  fuzzers whose small programs it judged; most of the fixes were in files that all of LLVM's back ends share; many turn
  on undefined behaviour `[reported]`. Rune's IR need have none.

So a validator finds bugs when small, odd programs are put in front of it, and says little about large ones.

**Checked rewrite rules.** Crocus had each ISLE rule's meaning written by hand and covered 50 of the 253 rules that its
reference suite reaches. Arrival derives the machine's side from Arm's published description and chains rules, so that
an intermediate term needs no specification: 10,807 of 10,834 instances verified and 27 timed out, all on division,
remainder and population count. 97.8% of its scope took 11 minutes `[reported]`. It lives in Cranelift's tree with its
cached queries (`/home/ruud/reference/wasmtime/cranelift/isle/veri`) `[read]`. Two lessons carry over: a rule that is
right on values may be wrong about a trap or a flag, which is what `sdiv` was and what Crocus's purely functional
specifications cannot say; and 64-bit division is beyond a solver.

**Random programs in a functional language.** This is the literature nearest to Rune, and it is small.
- Palka et al. (AST 2011) made typed lambda terms and found a fault in GHC's strictness analysis after about 20,000
  terms, 15 minutes' work, by putting 1,000 terms in a module to share the compiler's start `[reported]`.
- Midtgaard et al. (ICFP 2017) annotate the generator's types with *effects*, so that it makes only programs whose
  result does not depend on OCaml's open evaluation order. They compare bytecode with native code. In all six bugs an
  effect was dropped or delayed, in four of them at a division by zero (Section 7) `[reported]`. SML fixes the order, so
  Rune needs no such restriction, and that class of fault is the one an IR with GVN, code motion and dead-code removal
  invites.
- Frank, Quiring and Lampropoulos (POPL 2024) find Palka's bugs about four times faster by avoiding arguments that are
  never used; only the abstract was read `[reported]`.

**What Rune should take, and what not.** Rune is better placed than any of these projects in one respect: it has several
engines that must agree, no undefined behaviour, and a compiler that compiles itself to the same bytes. What it lacks is
programs that no person wrote, and an oracle *between* the source and the machine code. It should take the allocator
checker, extended; an interpreter of the new IR; an effect-aware generator; and a solver for rewrite rules, in tests
only. It should not take translation validation of whole functions or of machine code: arm-tv's 14,400 lines are more
than twice the size of today's `lib/native/backend` (5,622 lines `[counted]`), and its yield on real code was nil. Nor a
verified compiler: for one allocator the proof alone is over 4,300 lines. S3.6 puts these in order.

#### S3.2 Finding rules offline

**What it is.** A search for code sequences better than the compiler's, run once and kept as rules, or run in the
compiler behind a cache.

| Work | What it reports on whole programs | On kernels |
|---|---|---|
| Bansal and Aiken, ASPLOS 2006 | SPEC CINT2000 1 to 5% over gcc, under 1% over icc | 1.7 to 10 times |
| STOKE (Schkufza et al., ASPLOS 2013) | none | 1.6 times gcc `-O3` on Montgomery multiplication |
| Souper (Sasnauskas et al., arXiv 1711.04422) | Clang 4.4% smaller and about 2% *slower*; first compile 5 to 25 times longer | |
| Minotaur (Liu et al., OOPSLA 2024) | SPEC CPU 2017 1.5% on average, 4.5% at best | GMP 7.3%, libYUV 2.2% |
| Hydra (Mukherjee and Regehr, OOPSLA 2024) | 196 rules about as good as LLVM's InstCombine on SPEC int; 4% more compile time | |
| LPO (ASPLOS 2026, with a language model) | none; 62 missed optimisations reported, 28 confirmed, 13 fixed | |

All `[reported]`; `papers/{bansal-aiken-asplos06,stoke-asplos13,minotaur-oopsla24,hydra-oopsla24,lpo-llm-peephole}`.

- The honest summary: against a mature compiler of today, 1 to 2% on whole programs `[inferred]`. Three quarters of
  Minotaur's gain on GMP came from integer vector rules.
- Hydra's result is the useful one. Rules found for concrete constants are nearly worthless until they
  are *generalised*: afterwards they match 23.7 times as often, and 196 of them do the work of a pass that took
  thousands of commits. Against a compiler *without* an InstCombine, which is what Rune is, a small checked set should
  be most of the gain `[inferred]`.
- Language models propose good candidates cheaply (LPO's 5,000 sequences cost about 5 dollars) and cannot be trusted:
  each needs the solver. PeepholeBench (arXiv 2607.02684) finds no agent that matches people on correctness and profit
  at once `[reported]`.
- E-graph synthesis (Ruler, OOPSLA 2021; Enumo, OOPSLA 2023) yields smaller rule sets faster than earlier tools, for
  small algebraic domains `[reported]`.
- A cheaper way to find *missed* optimisations: put a call to an unknown function in every block, and compare which
  calls survive in two compilers or at two levels (Theodoridis et al., ASPLOS 2022). They reported 84 to GCC and LLVM;
  62 were confirmed and 23 fixed `[reported]`.

**What Rune should take, and what not.** Not a superoptimiser, in the compiler or beside it, in this roadmap. What it
should do is keep the door open, which costs one decision: *the algebraic rules of the new IR are data*, from which both
the rewriter and an SMT-LIB file are made. Then z3 checks every rule now (S3.6, item 5), and a later search has
somewhere to put what it finds. The domain worth searching is narrow and Rune's own: tag, untag, overflow test, bounds
test and comparison, at one or two operations, which no published rule set covers `[inferred]`. The census of E2 names
the sequences; a person or a model writes the rule; z3 judges it. The markers of Theodoridis et al. are worth a day once
the IR has dead-code removal: a raise that `-O1` removes and `-O3` keeps is a fault in the pass order.

#### S3.3 Raw fields in heap objects under a precise moving collector

**What it is.** How nine systems keep an unboxed number in an object that a precise collector scans, and who can still
read the object without knowing its type.

| System | What says which fields are raw | Order of fields | Readers without a type |
|---|---|---|---|
| OCaml | the tag `Double_array_tag`: all or nothing | declared | generic array code tests the tag |
| OxCaml, mixed blocks | 8 reserved header bits: length of the scanned prefix, plus one | values, then raw | equality, hashing and marshalling *raise* |
| MLton | 19-bit index into a table of the program's types | raw, then pointers | none exist: every type is monomorphic |
| GHC | info table: count of pointers, count of others | pointers, then raw | none: a field's readers know the constructor |
| Go | a bitmap at the span's end, or the type before the object | declared | reflection, through the type; objects do not move |
| Java, Valhalla | the class | flat layout per class | through the class |
| .NET | runs of pointers stored before the method table | pointer runs grouped | through the method table |
| V8, 2014 to 2019 | a layout descriptor in the hidden class | declared | through the hidden class |
| V8 now | none: a double field is a boxed number | | |
| MLKit | record tag: size, and how many words to skip | raw, then pointers | none for a mixed record |
| Rune | the kind, for the whole object (`K_REAL`, `K_REALS`, ...) | declared | every reader: a word says what it is |

`[read]`: `/home/ruud/reference/ocaml5/typing/typedecl.ml:460-470` and `runtime/array.c:35`;
`papers/ocaml-mixed-src/runtime/caml/mlvalues.h:200-216`; `/home/ruud/reference/mlton/runtime/gc/object.h:41,109-138`;
`/home/ruud/reference/ghc/rts/include/rts/storage/InfoTables.h:139-143`;
`/home/ruud/reference/golang/go/src/runtime/mbitmap.go:15-51`;
`/home/ruud/reference/java/jdk/src/hotspot/share/oops/layoutKind.hpp:31-91`; `papers/dotnet-gcdesc/gcdesc.h`;
`/home/ruud/reference/javascript/v8/docs/objects/fields-and-elements.md:18`;
`/home/ruud/reference/mlkit/src/Runtime/Tagging.h:19,47-55`.

**Three designs, by who may read.**
1. *The layout belongs to a declared type, and every reader knows the type.* GHC, OCaml's float records, OxCaml's mixed
   records, Java. A field's reader tests nothing; only the runtime's own walks go by the header. The type checker guards
   the boundary: OCaml refuses a signature whose record is "unboxed float" on one side only
   (`/home/ruud/reference/ocaml5/typing/includecore.ml:631-635`).
2. *The whole program is known and monomorphic.* MLton makes equality and hashing for each type
   (`/home/ruud/reference/mlton/mlton/ssa/poly-equal.fun:14-40`) and no polymorphic reader is left.
3. *The object says what it is, and polymorphic readers ask.* OCaml's generic arrays. Every generic access tests a tag,
   and a maker must know at run time that it holds a float: OCaml looks at the first element's tag.

**OxCaml** is the nearest to what Rune might do: a precise moving collector, separate compilation, 8-byte words. The
scannable values come first and the raw suffix after, and the header holds the prefix's length. The price was that every
traversal in the runtime had to exclude mixed blocks, raise on them or use the prefix length
(`papers/ocaml-mixed-src/runtime/compare.c:211-214`, `hash.c:291-292`, `extern.c:833-840`). The layout has changed often
enough that C code must assert its version, now 7. Bytecode keeps every field boxed and marks the block with a sentinel
`[read]`.

**V8 is not evidence against raw fields.** It had them from 2014, reverted them twice in March 2015 when the remembered
set kept slots that had since become doubles, and turned them off on 2019-10-02 because they were "incompatible with
pointer compression": a field had shrunk to 4 bytes (`papers/v8-unbox-commits/commits.txt`). Losing them cost 3% of
Octane (`papers/v8-pointer-compression-blog/page.txt`) `[reported]`. Both causes are absent in Rune: a field stays 8
bytes, and a tuple's or constructor's layout never changes after it is made. The lesson that does carry over is the
first: a store barrier must never record a raw field.

**Where Rune stands** `[read]`.
- The header is a kind, a spare byte, a constructor's tag and a length (`runtime/value.h:112-121`). The spare byte is
  the concurrent collector's by the owner's decision of 2026-12-25 (concurrent-runtime, D39 A), and the CAF tables use
  its first bit already (`runtime/gc/gc.h:534-541`), although `runtime/value.h:114` still says it is zero.
- The kinds 1 to 15 are all taken, in four bits (`runtime/value.h:54-80,321`). "A descriptor by kind", E10's second
  layout, has no number left there.
- The *high* four bits of the kind's byte are unused in every build but one that tests that they could be used
  (`runtime/value.h:297-313`), and D39 A leaves them so: "the collector's four bits of byte 0 stay unused".
- Every collector, and the image writer, ask one function how many fields to scan (`obj_scanned_fields`,
  `runtime/value.h:409-413`), and an ordinary object leaves it after one comparison, `k < K_THUNK`.
- A constructor's arguments already lie flat in its object, by the *declaration*: "A datatype a body declares has the
  layout its declared types give it there, a parameter's type boxed" (`docs/ir.md:1103-1108`), and MidLint holds every
  maker of a layout to every reader of it (`docs/ir.md:2656-2662`). That is design 1's machinery, built for another
  purpose.
- Structural equality walks objects without types (`runtime/runtime.c:657-751`). `real` admits no equality in SML '97,
  so the walk can never meet a raw real; it can meet a raw `Int64.int` or `Word64.word`, for which equal bits are equal
  values `[inferred]`.

**What it would gain.** Rune's real is an encoded immediate, seldom a box, so the gain is conversions and not
allocation: less than OCaml's or V8's would suggest. The upper bounds in native instructions are 38.8% for
`nucleic`, 35.3% for `ray`, 22.1% for `barnes-hut`, 21.5% for `tsp` and 16.8% for `raytrace`
(`docs/plans/performance/jit.md:70-75`) `[counted]`. Where those reals live decides the design. In `ray` and `tsp` they
are arguments of declared constructors (`/home/ruud/reference/mlton/benchmark/tests/ray.sml:13-31`, `tsp.sml:12-19`). In
`nucleic`, `raytrace` and `barnes-hut` they are in structural tuples and records (`nucleic.sml:73-74`,
`barnes-hut.sml:1139-1140`), which any polymorphic function may make or read `[read]`. The compiler has no reals and
gains nothing.

**What Rune should take, and what not.** Design 1, for constructors, with OxCaml's order (values first, raw last) and
its count in the header; S3.7 says where the count goes. Not a type index in the header as in MLton: Rune's units are
compiled apart, and a table would have to be merged at link and in every image. Not a bitmap: a constructor's fields may
be laid out in any order, so a count says as much. Not design 3 for tuples until E10 has counted the readers.

#### S3.4 Portable code formats

**What it is.** One page on formats that carry a program between machines and are compiled where they arrive, for a
follow-on roadmap. The question here is what must not be blocked.

| Format | Form | How it is checked | Its lesson |
|---|---|---|---|
| JVM | stack code | since version 50, by types written at each join: one pass, no inference | ship the types at joins |
| WebAssembly 3.0 | structured stack code with GC types, tail calls, exceptions | one linear pass | the control structure is a type |
| .NET | stack code with metadata | optional | generics kept in the format |
| BEAM | register code | in the compiler (`beam_validator`), not a boundary of trust | code compiled at load, simply and fast |
| SafeTSA | SSA; a value is named by its dominator's level and an index | a bad reference cannot be written | checking by construction |
| Slim Binaries | compressed syntax trees | parsing | small, and compiled while loading |
| Dart kernel | typed syntax trees | by the compiler | "unstable": an internal format |
| LLVM bitcode | SSA | a verifier | not portable |

`[read]`: JVMS 21, 4.10 (`papers/jvms21`); `/home/ruud/reference/erlang/otp/lib/compiler/src/beam_validator.erl:49-54`;
`papers/safetsa-talk-amme` (a talk of 2009: the PLDI 2001 paper was not to be had);
`/home/ruud/reference/dart-lang/sdk/pkg/kernel/README.md:10`. Slim Binaries (Franz and Kistler, CACM 40(12), 1997) from
summaries only.

- *Why LLVM bitcode is not one.* The front end has already fixed `sizeof(long)`, the preprocessor's choices and the
  calling convention's lowering (`/home/ruud/reference/llvm-project/llvm/docs/FAQ.md:139-155`). The format is stable:
  any bitcode since 3.0 loads (`/home/ruud/reference/llvm-project/llvm/docs/DeveloperPolicy.md:706`). What it says is
  not portable.
- *What makes a format checkable:* types where paths meet, so that checking is one pass; names that can only refer to
  what dominates; no undefined behaviour.
- *What makes it fast to compile:* registers or SSA rather than a stack that must be undone; the expensive
  machine-independent work done before sending.
- *What the best known target costs.* Compiled to WebAssembly, managed languages run about 1.4 times slower than native
  on average and over 8 times at worst (Serrano and Findler, MPLR 2025) `[reported]`.

**What Rune must not block.** Four rules, each cheap now:
1. Nothing above the new IR holds a number of the target: no offset, word size, instruction-set level or template. The
   sequences from `masm.c` are chosen on the receiving side.
2. A layout is stated (this constructor: two values, then three reals), not implied by code that adds offsets.
3. Primitives are named, and each check (overflow, bounds, tag) is an operation and not a pattern of others.
4. The IR's block parameters carry their types. They are then the JVM's stack maps, for nothing.

With these, serialised Mid, or Low before selection, can be that format later, checked by the lints Rune has. The new IR
itself should *not* be the format: it is machine-typed on purpose, and freezing it would cost this roadmap its freedom.

#### S3.5 Measuring small differences on a noisy, virtualised, shared machine

**What it is.** The machine is a Xeon E5-1680 v3 (Haswell), 8 cores and 16 threads, seen through Hyper-V. Its load was
31 to 37 while this was written `[timed]`.

**What the literature establishes** `[reported]`.
- *Layout is a bias, and repeating does not remove it.* The size of the environment changed one program's time often by
  33% and once by nearly 300%, and none of 133 papers had looked (Mytkowicz et al., ASPLOS 2009). Link order alone costs
  up to 57% (Curtsinger and Berger, ASPLOS 2013). Stabilizer randomises layout at a median cost under 7%; with it,
  LLVM's `-O2` beat `-O1` significantly on 17 of 18 programs, and `-O3` could not be told from `-O2` over the suite.
- *One number is not a result.* "Best of n" can reverse a conclusion (Georges et al., OOPSLA 2007). Repeat at the
  highest level that varies, and give an interval on the *ratio* (Kalibera and Jones, ISMM 2013).
- *The minimum* is the better estimate where delays can only add (Chen and Revels, 2016). That holds until every run is
  disturbed.
- *Pairing pays when the disturbance is shared.* Running both artefacts at once on two virtual cores narrowed the
  interval 5 times for ScalaBench and 37 times for SPEC CPU 2017, in clouds (Bulej et al., ICPE 2020). The gain comes
  from disturbances that hit both; it misleads where the two programs have different bottlenecks.
- *Counts are not perfectly exact:* retired instructions gain about one for each interrupt and page fault (Weaver et
  al., ISPASS 2013).

**What works here.**
- `cycles:u`, `instructions:u`, `branch-misses:u`, `L1-dcache-load-misses:u`, `dTLB-load-misses:u` and three of the five
  `topdown-*` events count. `LLC-load-misses` and `topdown-total-slots` do not, and the named Haswell events are unknown
  to this `perf` (`survey/S3/machine.txt`). Top-down shares and last-level misses are therefore not to be had
  `[counted]`.
- Eight runs of `/bin/true` at load 32 to 37 gave 177,597 to 177,626 instructions, and 504,167 to 589,453 cycles: a
  standard deviation of 4.9% for one run, for a program of a sixth of a millisecond `[timed, load 32-37]`.
- A Windows client schedules virtual processors by its root scheduler, which may put one on any logical processor
  (Microsoft, *Hyper-V hypervisor scheduler types*, read 2026-12-25) `[reported]`. So `taskset` pins to a virtual
  processor, not to a core; that two of them are siblings is not a promise.

**Models of the processor, on Haswell.** Mean error against hardware on basic blocks (BHive's set; U unrolled, L as
loops), from uiCA's Table 3 (Abel and Reineke, ICS 2022) and Facile's Table 2 (IISWC 2023) `[reported]`:

| Model | Error, U | Error, L |
|---|---:|---:|
| uiCA | 0.76% | 0.59% |
| Facile | 1.26% | 1.50% |
| Ithemal | 7.38% | 16.19% |
| IACA 3.0 | 15.04% | 12.00% |
| `llvm-mca` | 20.29% | 18.97% |
| a trivial formula (the papers' baseline) | 17.30% | 7.57% |

`llvm-mca` on Haswell is worse than a formula that divides instruction and memory counts by the machine's widths. It
models no front end, no fusion and no move elimination. The plan's E0, E2 and E8 lean on it. uiCA is a Python program
that supports Haswell and is the one to use; `llvm-mca` may stay for a picture of the ports. Every one of these assumes
that loads hit the first cache and branches are predicted: they judge a loop body, never a program.

**How many runs.** Pairs needed to detect a difference with 95% confidence and 80% power, and the half-width of the 95%
interval (`survey/S3/power.txt`, from the t distribution) `[estimate]`; *s* is the standard deviation of one pair's
log-ratio:

| s | 1% | 2% | 3% | 5% | 10% | half-width, 20 pairs | 40 pairs |
|---|---:|---:|---:|---:|---:|---:|---:|
| 2% | 34 | 11 | 6 | 6 | 6 | 0.9% | 0.7% |
| 5% | 201 | 53 | 25 | 11 | 6 | 2.4% | 1.6% |
| 10% | 795 | 203 | 92 | 35 | 11 | 4.8% | 3.3% |
| 20% | 3,173 | 803 | 362 | 134 | 37 | 9.9% | 6.7% |

*Minimum or median* `[estimate]`, simulated with bursts of up to 40% and 20 runs a side: with bursts in three runs of
ten the minimum's ratio spreads by 0.8% and the median of pairs by 1.0%. With bursts in nine of ten and the pairs
disturbed together, the median of pairs spreads by 0.5% and the minimum by 1.4%. The minimum suits a quiet machine, the
paired median a busy one; where they disagree, the measurement is not finished.

*Layout sets a floor* `[estimate]`. If layout moves a program by 2%, comparing one layout with one other cannot resolve
less than 5.7% for one program however often it is run, 1.8% for a mean over 10 and 0.8% over 49. Five layouts a side
bring the first to about 2.5%.

**What Rune should take, and what not.** Counts first, then a block model, then paired cycles over several layouts. Not
wall time, not a full Stabilizer (it moves code while the program runs, and native images are loaded whole), and not a
cycle-accurate simulator: none was found validated for Haswell to better than the effects in question `[inferred]`.

#### S3.6 A test plan for the new back end, in order of value for effort

Sizes are SML lines, `[estimate]`. Rune has the engines' oracles, the bootstrap, lints at each stage, `--fuel` with
`bisect-fuel` (`docs/ir.md:2964`), the compiler's mutants and a property-testing engine (`lib/test/property`). What
follows is what they do not cover.

| | What | Lines | Runs | Catches |
|---|---|---:|---|---|
| 1 | The IR's verifier, after every pass | 400-600 | every lint build | types, dominance, a GC kind lost, an effect reordered |
| 2 | The allocator's checker, extended | 150-300 on today's 67 | every lint build | a wrong place, a stale slot, an untagged value the collector sees |
| 3 | Existing oracles at every level and under collector stress; mutants for each new pass | 200-400 | milestone, campaign | whole-program disagreement; a test that tests nothing |
| 4 | An interpreter of the IR, run before and after each pass | 800-1,200 | small tests always, `tests/lang` in the campaign | *which* pass, without a machine |
| 5 | z3 on every algebraic rule | 300-500 | when a rule changes; result committed | a wrong rule, before any program meets it |
| 6 | Random SML programs, with effects | 800-1,200 | a fixed seed in the milestone, hours at night | what nobody wrote a test for |
| 7 | Random IR functions | 400-700 | night | the allocator and selector on shapes SML never makes |
| 8 | `gcc.c-torture` and Csmith through the LLVM reader | the reader is E9's | by hand | integer semantics, as a yardstick |

**1. The verifier.** Besides types and dominance: every value has a machine type and a GC kind; a *derived pointer or an
untagged word is not live across a safepoint* unless its kind says raw; a load or a trapping operation is ordered by its
effect. It is first because it is cheap and because 2, 4 and 7 rely on it.

**2. The allocator's checker.** Today's holds one origin for a place. It becomes regalloc2's set, so that coalescing is
understood. It must also:
- stop trusting a handler's entry: what a place holds there is the meet over every operation that may raise into it;
- know rematerialisation: a place may hold "the constant 5" or "the address of global 7";
- hold the kind with the register: at a safepoint a slot in the mask holds a value, and a raw one is not in it.

It needs a test of its own that corrupts right allocations (swap two registers, drop a reload, widen a mask) and
requires each to be refused, as OxCaml's has. A checker that passes everything looks the same as a right allocator.

**3. What exists.** `check-levels`, the register, JIT and native oracles and the byte-identical bootstrap are worth more
than anything new, since they run real programs. The bootstrap has one blind spot: the compiler has no reals, few
exceptions across frames and little arithmetic near overflow. Each new pass gets mutants when it lands: a rewrite made
wrong by one token, which some test must catch.

**4. The interpreter.** Its value is not that it finds more bugs but that it says which pass is wrong, on any machine
and with no register or template involved. It also gives E13 a second engine to put beside `runevm` if the stack VM
goes. It must be written plainly and share no arithmetic with the constant folder; one that uses the folder's functions
agrees with the folder's mistakes. Cranelift's is 4,455 lines for a much larger instruction set `[counted]`.

**5. z3.** Each rule is data: a pattern, a condition, a replacement. The rewriter is made from it, and so is an SMT-LIB
file that asserts the two sides differ, in result *or in whether they raise*. The answer must be `unsat`. Tags, overflow
and comparison at 64 bits are quick; division and remainder time out, so check those at 8 and 16 bits and by random
values at 64. z3 is not needed to build or to run `make check`: the committed file lists each rule with a fingerprint
and its verdict, and the check fails when a rule has none.

**6. Random SML.** Typed terms after Palka, effects after Midtgaard, 200 to 1,000 functions in one program to share the
compiler's start. SML fixes the order of evaluation, so every program is a valid test. What to weigh the generator
towards, from the bugs of S3.1 and from what this roadmap adds:
- `div`, `mod`, overflow and `Subscript` whose result is not used, and two of them in a row that raise different
  exceptions;
- handlers around calls, with variables live into the handler that change before the raise;
- values at the edges: the smallest `int`, `~1`, NaN, minus zero, reals whose encoding is a box;
- a polymorphic function applied to a record with a real in it, and a constructor with raw fields matched, copied,
  compared and passed through a functor;
- loops with two induction variables and a bound at the end of an array; tail calls with more arguments than registers.

Compare output, exception and exit status between `runevm` and native code at `-O0`, `-O2` and `-O3`, with a small
nursery. Shrink with `lib/test/property`. A failure becomes a file in `tests/`.

**7. Random IR.** For the parts SML programs exercise thinly: loops with two entries if the IR allows them, 40 values
live at once, a switch in a loop in a handler. The verifier says that what was made is valid; the interpreter is the
oracle.

**What is left out, and why.** Translation validation with a solver: arm-tv is 14,400 lines and timed out on 40% of real
functions. EMI: it needs a run's coverage and a mutator of programs; reconsider it when 6 stops finding things. A
verified compiler. An encoder check is not on the list because the JIT's encoder tests exist and the native code uses
the same bytes.

*Strongest argument against the order:* item 6 is the only one that finds what nobody thought of, and it is sixth. It is
there because its failures are expensive to diagnose without 1, 2 and 4. If the roadmap can afford only four items, they
are 1, 2, 3 and 6.

#### S3.7 A recommendation on raw fields that does not use the spare byte

**Recommended: the high four bits of the kind's byte hold the number of raw fields at the object's end, 0 to 15.**
Values come first, raw words last. `len` stays the number of all fields and `contag` the constructor. An all-boxed
object is byte for byte what it is today.

*Why there.* `pad` is the collector's. The kinds are used up. `len` is read for an object's size at every copy, so bits
taken from it would cost every object a mask. The four bits are unused and D39 A leaves them unused; the byte is the
program's to write, so there is no race with the collector; the header is written as one constant store, so making such
an object costs nothing more `[read]`, `[inferred]`. E10's two layouts, "raw last with a count" and "a descriptor by
kind", become one: the byte is a kind with a count in it.

*What it costs an ordinary object: nothing in the collector's scan,* and one `and` in the C code that asks for a kind
elsewhere. A byte with a count is 16 or more, so it is above `K_THUNK`, and `obj_scanned_fields` reaches its second
branch only for such objects:

    if (k < K_THUNK) return o->len; /* as today */ if (k > 15) return o->len - (k >> 4); /* new, on the path of lazy
    kinds */

The object's size needs no change: the default of `obj_payload_bytes` is 8 bytes a field (`runtime/value.h:501-507`).

**Step 1: constructors.** A constructor's argument of *declared* type `real`, `Int64.int` or `Word64.word` is raw. A
type parameter's is not, even at `real`. The layout is part of the datatype, fixed where it is declared, and travels
with it as the flat layout does now (`docs/ir.md:1103-1108`). Every maker and reader knows the constructor, so no reader
tests anything. The work:
- the front end: which fields are raw and the permutation, in the datatype's layout, in Mid's codecs and in a unit's
  basis; MidLint compares makers with readers as it does now;
- the engines: `CONN` and `FIELD` in a raw form. `FIELD` on a raw field makes a value, and may allocate, since a real or
  an `Int64.int` outside the immediates' range is a box. Native code reads the word into a register and is done;
- the C runtime: about 20 places test for `K_CON` (`runtime/runtime.c:598,700`, `runtime/gc/share.c:49`,
  `runtime/gc/gc.h:259`, `runtime/prims.c:871`, `runtime/register/jit/masm.c:1291,1505,2146`, the instruction bodies in
  `src/isa/`) `[counted]`. `obj_kind` takes the low four bits except in `obj_scanned_fields`;
- equality compares the raw tail as words. Two objects of one type and one constructor have the same count;
- `Runtime.share` must compare the *whole* byte. Two datatypes may each have a constructor 0 of two fields, one with a
  raw field; if their words agree, merging them would hand the collector a raw word as a pointer;
- images: the count is in the byte already written; raw words go as a box's bits do (`runtime/image.c:163-165`);
- the heap checker, the chunk walk and the image reader refuse a kind above `K_LAST` (`runtime/gc/check.c:105`,
  `runtime/gc/chunk.c:467`, `runtime/image.c:561`): they take the low bits and accept a count only on the kinds that may
  have one;
- the printer of the REPL and the debugger know the type and use the layout;
- opened constructors (`docs/ir.md:1088-1102`): a functor's body sees such an object through a type whose fields are all
  values. The descriptor must say which fields are raw, and of which type. This is the most awkward part.

**Step 2, if E10 says so: tuples.** A tuple can be made and read at `'a`, and `#2` must find the second field, so no
permutation: only a *trailing run* of reals can be raw. That covers the all-real tuples of `nucleic`, `raytrace` and
`barnes-hut`. The object says what it is, and:
- a reader at a known type tests the byte once per object, after which every field is a plain load;
- a reader at `'a` tests it too, and encodes. Only `real` may be raw here, or it would not know how;
- a maker at `'a` makes a boxed tuple, which is why the known reader must test.

It is a cost for every polymorphic reader, and the compiler is made of those. So it waits for a count.

**Step 3, later:** closures that capture reals (only their own code reads the capture, so it is step 1's argument again;
a suspension made of one keeps the bits, `runtime/value.h:429`), `real ref`, and polymorphic arrays at `real`. Unboxed
arguments and results of known calls come before all of these: they need no layout, and in `simple` and
`matrix-multiply` they are most of the conversions (`docs/plans/performance/jit.md:77-78`).

**What has to be agreed.** `RUNE_GC_BITS` builds a VM whose collector *sets* these four bits to prove that it could
(`Makefile:1333,1868`, `tests/runtime/heap_test.c`). It tests a promise that D39 A made void. It is retired, or tests
`pad` instead, in concurrent-runtime's M16 or before it. D39's own text names "the raw-field descriptor wanted back" as
something that would reopen it; this does not, since it asks nothing of `pad`.

**The strongest arguments against.**
- *It misses the programs it is for.* Of the five benchmarks with reals in fields, step 1 reaches `ray` and `tsp`. The
  other three keep them in tuples. An owner of such code can write `datatype`, but benchmarks are not rewritten.
- *A reader that was missed is memory corruption,* not a wrong answer: OxCaml's authors needed a check in every
  traversal. The heap checker finds it only if a test makes such an object.
- *The gain may be small in cycles.* An encode or a decode is two or three simple instructions, and Haswell runs up to
  four a cycle. 35% of instructions may be 10% of cycles. E10 should measure step 1 by hand on `ray` before anything is
  built.
- *At most 15 raw fields.* A constructor with more keeps the rest encoded.

**What would flip it.** If E10 finds under 5% in cycles on `ray` and `tsp`, do none of this: raw loops, arguments and
results are worth more. If it finds that most real fields are in tuples *and* that few polymorphic reads are of tuples,
start with step 2.

**What E10 should count,** by executed reads: real fields of declared constructors; of all-real tuples; in a trailing
run; elsewhere. And reads of tuples at an unknown type, in the compiler and in the benchmarks, which price step 2.

#### S3.8 A protocol for cycle claims

It assumes a load of 5 to 30 on 16 threads. The resolutions are `[estimate]` until E0 replaces them.

1. **Count first.** Instructions, loads, allocation and code size are the first evidence and need no repetition. Two
   runs that disagree by more than 0.01% and a hundred instructions are a fault to explain. State whether a claim is
   about counts or cycles; never infer one from the other.
2. **Judge a block by uiCA.** For a scheduling or selection choice inside a loop, compare uiCA's prediction for both
   versions. Differences under 2% are noise in the model. `llvm-mca` does not decide anything on Haswell.
3. **Measure `cycles:u`, not time.** One run takes 0.3 to 3 seconds: long enough that start-up does not matter, short
   enough that both halves of a pair see the same machine. Lengthen a short program by a loop inside it.
4. **Interleave.** A block is A B B A, the next B A A B. Its value is the log of the ratio of the sums. Never all of A
   and then all of B.
5. **Vary the layout.** At least five layouts of each side: the order of functions and the padding between them from a
   seed, and the environment's length. Eight blocks for each. Without this a claim about one program is worth nothing
   under 5%, whatever the number of runs.
6. **Report** the median of the blocks' ratios with a 95% bootstrap interval that resamples layouts first and blocks
   within them; the ratio of the minima beside it; the number of layouts and blocks; the load before and after. If
   median and minimum differ by more than the interval, say so and run again. No run is dropped.
7. **Measure the ruler.** Beside each session, an A/A comparison of the same length, on a copy of the binary. Its
   interval is the session's limit.
8. **A claim needs both:** the interval excludes zero, and the effect is larger than the A/A limit. Otherwise it is "not
   established", with the interval given.
9. **Screen cheaply.** Two layouts and three blocks for every program; the full protocol for those that moved by more
   than 3%, and for three that did not.
10. **Over a suite,** the geometric mean with an interval over programs, and the list of programs that lost. One mean
    hides a loss.

| Load | s of a block, guessed | One program, 5 layouts and 8 blocks | Mean over 49 programs |
|---|---:|---:|---:|
| 5-10 | 2.5% | 3.1% | 0.4% |
| 15 | 5% | 3.4% | 0.4% |
| 30 | 10% | 4.7% | 0.6% |

The figures are half-widths of the 95% interval, with a layout SD of 2% (`survey/S3/protocol.txt`); an effect must be
about 1.4 times as large to be found four times in five. The last column assumes that the programs' errors are
independent, which a shared machine does not grant: claim nothing under 1% for a suite. So the expected resolution is
about 4 to 5% for one program at load up to 15, 7% at 30, and 1% for the suite.

The full protocol is 160 runs a program: about 3 minutes at one second a run, and over two hours for 49 programs. That
is why step 9 exists.

*Two at once instead of in turn* (the duet) is worth testing in E0 as a second design at load above 15: A and B start
together on two virtual processors and swap places each round. It resolves more where disturbance is common to both. It
also makes them compete if the two land on one core, and hides a difference in the resource they compete for. E0 should
run A/A under both designs and keep the narrower.

*Strongest argument against:* the layout seeds need support in the native back end (order and padding), some 50 lines,
and five times the runs. The answer is that Rune's native images have one layout for each compile, any change to the
compiler moves everything after it, and a 2% gain that is a layout's accident would be kept as a milestone. If only one
thing is dropped, drop the environment's length and keep the functions' order.

*When nothing here resolves the question,* the honest course is a quiet hour: ask the owner to stop the other campaigns
for the few measurements that a decision rests on, instead of raising the number of runs.

#### S3.9 Not established

- Slim Binaries, the SafeTSA paper of 2001, the BHive paper and Frank et al.'s full text were not read: summaries, a
  later talk, two papers that use BHive's set, and an abstract stand for them.
- No raw layout was tried. The gain in cycles, and the number of polymorphic readers of tuples, are E10's.
- The scheduler type of this machine's host was not checked: the root scheduler is Microsoft's default for clients.
- All resolutions in S3.8 are computed from guessed spreads.

## The experiments

Seventeen, on 2026-12-25 and 2026-12-26: sixteen by an agent each in a tree of its own at the pin, and E15 by whoever
wrote this. Headline figures were computed again from the raw files by another than who measured them. None ran
`make check`, and none ran on AArch64 or Windows.

**How a claim is marked.** [counted]: instructions, bytes or events, which repeat; [timed, load L]: cycles under E0's
protocol; [read]: in a source, at the place given; [reported]: by others, or by an agent and not checked again;
[inferred]; [estimate].

**The programs.** The MLton set is the 49 programs of MLton's benchmark that Rune runs; E1 split them, before anything
was measured, into 20 whose time is in loops and 29 whose time is in calls (`results/E1/groups.tsv`). A figure for the
set is a geometric mean, net of start-up, unless its section says otherwise: E3's and E5's are arithmetic means, E7's
are gross, which changes them by 0.001 at the most. E1's LLVM runs 47 of the 49, and E7's tables 48. The compiler
compiling itself is a row of its own.

**Where a section says what should come before `concurrent-runtime`'s M23,** it was written before the owner put that
roadmap first (D27).

**The names of the bases.** *The pin* is master. *p10* is the pin with E4's ten changes to the back end's compile time,
which make the same code but for the order of ties. *A* is all that can be built on today's `Low`; *B* is that with
`Low` opened (D1); both with E7's allocator unless said otherwise.

| # | Question | Answer in a line |
|---|---|---|
| E0 | what difference in cycles can be told here? | 3.5% with one layout of the code; less needs several |
| E1 | what would LLVM gain on Rune's `Low`? | 15% of instructions; hardly a pass over its IR alone 0.5% |
| E2 | what does today's code waste? | mostly tests of constructors, moves and the protocol of calls |
| E3 | how much is the allocator? | 4.5% on the set, 3.1% in the median: moves joined, stores placed, values split at calls; not a cleverer search |
| E4 | where can compile time come from? | the native stage at 0.79 of its VM instructions, the same code |
| E5 | which checks can go? | 17% on programs with loops, nothing on calls |
| E6 | which IR below `Low`? | none; `Low` opened before selection gives the same code |
| E7 | which allocator? | one linear scan with all its parts, at every level |
| E8 | selection, layout, scheduling? | rules from a text; four fifths of LLVM's gain; no scheduler |
| E9 | can C reach the back end? | yes, by 1,100 lines of SML; 1.30 of LLVM's instructions |
| E10 | reals raw in objects? | a quarter of the cycles of five programs, in three steps |
| E11 | vector code? | no: 7% of the time of the numeric libraries is in loops over reals, and few of those suit |
| E12 | a tier 3, in SML or C? | neither; native units, a native REPL, loading at link |
| E13 | can the stack bytecode go? | yes; it alone saw one planted fault of 95, a harmless one |
| E14 | what makes this trustworthy? | random programs and the lints together see 16 of 18 planted faults; an interpreter of `Low` sees what random programs see, and says where |
| E15 | which steps at which level, what cost? | whole compiles at 0.90 to 0.95 of today's |
| E16 | what can a call cost less? | 4% of the set and 5% of its calls: fewer tests of the stack, arguments in registers, raw reals |

### E0. What a difference in cycles is worth on this machine

**Question.** The machine is never quiet: 16 threads on 8 cores (Xeon E5-1680 v3, Haswell, under WSL2), a load of 30 to
49, every processor about 95% busy. What difference in cycles can be established there, with how many runs, and by which
estimator? Is it worth looking for a processor whose other thread is idle? Do uiCA and `llvm-mca` predict Rune's loops?
S3.8 proposed a protocol and guessed its resolutions.

**How.** In the tree `cg-m`. Four sides of each program: A and B the same file (A/A), C and D with 2% and 5% more work
of the same kind (a larger argument), so that the true ratio is known from the instructions. Programs: a loop of 100
dependent `lea`; `fib`, `mandelbrot`, `checksum`, `boyer` (allocates) of E7's set, natively at `-O1`; `chase` (a walk
through 64 MB in random order: misses the cache). A round is A B B A or B A A B, a run about 0.3 s, all of a round
pinned to the processor least busy just before it, `perf stat -e cycles:u,instructions:u`. 40 rounds (`raw/s1.tsv`), and
the duet, two runs at once on two cores and then swapped (`raw/s1.duet.tsv`). What n rounds resolve is found by drawing
n of the 40 rounds 4,000 times: the half-width that holds 95 of 100 estimates about the truth (`scripts/estimate.py`).

**Result: rounds.** The limit by the number of rounds, in per cent: under it a difference is not established [timed,
load 29-46]. The estimator is the median of the rounds' ratios.

| Program | sd of a run | sd of a round's ratio | 3 rounds | 6 | 10 | 20 | 40 |
|---|---:|---:|---:|---:|---:|---:|---:|
| loop | 0.5 | 0.4 | 0.6 | 0.4 | 0.3 | 0.3 | 0.2 |
| checksum | 1.9 | 1.6 | 2.3 | 1.5 | 1.0 | 0.9 | 0.9 |
| mandelbrot | 2.5 | 1.6 | 2.1 | 1.5 | 1.2 | 0.9 | 0.9 |
| boyer | 2.4 | 2.1 | 3.3 | 2.2 | 1.9 | 1.5 | 1.5 |
| fib | 3.0 | 2.8 | 3.6 | 2.7 | 2.3 | 1.7 | 1.7 |
| chase (25 rounds) | 6.3 | 4.0 | 5.8 | 3.5 | 2.1 | 2.1 | - |

(The worst of the three sides against A. For 20 and 40 the 40 rounds of the session are themselves the limit.)

- **The rule.** One pair of files, a minute (10 rounds of runs of a second, or 40 of a quarter): a difference under 2.5%
  is not established for a program that calls or allocates, under 1.5% for a loop. With 3 rounds, under 4%. S3.8's guess
  of 10% for the standard deviation of a block at load 30 is far too high: it is 0.4 to 2.8%, 4 for a program that
  misses the cache.
- **Known differences come back.** For the true +4.9 to +5.0% the median gives +4.98 (loop), +4.57 (fib), +4.83
  (mandelbrot), +5.36 (checksum), +4.52% (boyer); for +2.0% it gives +2.06, +0.86 (fib: not established), +2.08, +1.78,
  and +1.2 for boyer's true +2.4 [timed, load 29-45].
- **The minimum is the worst estimator,** up to 6% off at any number of rounds: once in some tens of runs the core's
  other thread is idle, and the side that catches that moment wins. The lower quartile is about as good as the median.
- **Intervals.** An interval of 95% by the bootstrap over the rounds holds the truth in 93 to 95 of 100 draws of 9
  rounds, one from the order statistics of the rounds in 97 to 98 (`scripts/cover.py`): `e0-pair.sh` prints the second.
- **The duet** gives, with 10 rounds, 0.2% (loop), 1.2 to 1.3 (fib), 0.5 to 1.1 (mandelbrot), 0.8 to 1.0 (checksum), 0.6
  to 0.9% (boyer): a little narrower than turns, in half the time. It hides a difference in what the two compete for.
  Good for a screen, not for a claim about memory.

**Result: the core's other thread.** It is never idle: busy 90% of the wall in the least busy twentieth of the runs, 95%
in the middle, 100% in the busiest twentieth. Regressed on that share, a run costs 21% (mandelbrot) to 38% (fib) more
cycles beside a thread that is always busy than beside an idle one; the dependent loop 3% (`scripts/sibling.py`, r2 0.05
to 0.25) [timed, load 29-46]. So its effect is large and nearly constant, and it cancels in a ratio of neighbours. Nor
is it worth choosing: A/A runs of fib, checksum and boyer, 10 rounds each, on the processor least busy (its other thread
counted), on processor 6 always, and not pinned at all: the standard deviation of a round's ratio is 2.5, 2.4, 2.2%
(fib), 1.9, 1.7, 1.3 (checksum), 1.9, 1.8, 1.9 (boyer), the median cycles within 1.3% [timed, load 25-33] (`raw/s3.tsv`,
`raw/picktable.txt`).

**Result: layouts.** The same program with its functions in another order and with gaps of 0 to 15 units of 16 bytes
before them (`layout-seed.patch`): five layouts and the one as built, 6 rounds of all six [timed, load 28-39;
matrix-multiply 23-25] (`raw/s2.tsv`, `raw/s2b.tsv`, `scripts/layoutsd.py`):

| Program | fastest to slowest | sd of the layouts, the runs' error taken off |
|---|---:|---:|
| fib | 12.0% | 5.9% |
| matrix-multiply | 3.3% | 1.2% |
| checksum | 2.5% | 0.7% |
| boyer | 2.5% | 0.5% |
| mandelbrot | 1.6% | 0.3% |
| chase | 2.7% | under the error (1.7%) |
| knuth-bendix | 1.3% | under the error (0.5%) |

So a layout is worth 1 to 3% for most programs, and once 12: fib's six layouts fall into two groups, the three whose
function begins at 0 modulo 32 bytes fast, the three at 16 modulo 32 slow. Rune aligns functions at 16. (The cause is
not established: fib's loop in bursts at the four places in its 64 bytes gives medians within 2% of each other in no
order, `raw/fib-align.txt`.) A comparison of two files, one layout a side, therefore establishes nothing under 3.5%, and
for a kernel of one small function nothing under 12%, however many rounds it has. `e0-full.sh` takes five layouts a
side. Tried with 3 blocks on known differences [timed, load 33-46] (`raw/full-test.log`): boyer with 5% more work, 1.047
(95%: 1.030 to 1.060), established; checksum against itself in other layouts, 0.997 (0.985 to 1.009), nothing
established; fib with 5% more work, 1.057 (0.970 to 1.147), not established: its layouts' ratios run from 0.94 to 1.19,
and five a side are too few for fib.

**Result: the models.** Ten inner loops and ways of Rune's native code at `-O1`, cut out of the executables and run
alone in bursts of 0.3 to 10 microseconds, a few of which fall where the core's other thread is idle (`bursts/`); each
as it is and with its redundancies taken out by hand (E2). "Alone" is the least burst of some 200,000 on each of three
processors: the best first centile is within 3% of it, but for two of the loops by hand (5 and 22%). "Beside a busy
thread" is the median burst. Cycles a round [timed, load 33-34; the models counted] (`raw/bursts.txt`,
`raw/models.txt`):

| Loop | instructions | alone | first centile on each CPU | beside a busy thread | uiCA | uiCA, jumps mended | llvm-mca |
|---|---:|---:|---|---:|---:|---:|---:|
| 5 dependent `lea` | 7.1 | 4.98 | 4.99 4.99 5.00 | 5.1 | 5.00 | 5.00 | 5.00 |
| vector-rev, fill | 18.3 | 4.01 | 4.02 4.02 4.58 | 7.3 | 5.00 | 4.00 | 5.00 |
| the same by hand | 12.3 | 2.69 | 3.28 3.29 3.30 | 5.0 | 4.00 | 2.67 | 3.67 |
| md5, fill | 24.3 | 5.04 | 5.32 5.45 5.04 | 8.3 | 6.00 | 5.00 | 6.34 |
| the same by hand | 10.3 | 2.16 | 2.54 2.17 2.56 | 3.8 | 3.00 | 2.00 | 3.00 |
| DLXSimulator, `List.take` | 25.4 | 6.11 | 7.96 6.21 6.19 | 11.8 | 6.00 | 6.00 | 8.00 |
| the same by hand | 16.4 | 4.01 | 4.17 4.41 4.11 | 6.7 | 4.00 | 4.00 | 5.00 |
| life, `exists` | 17.5 | 6.03 | 6.30 6.07 6.30 | 8.3 | 5.00 | 5.00 | 7.00 |
| the same by hand | 10.5 | 4.15 | 4.37 4.42 4.40 | 5.0 | 3.98 | 3.98 | 5.50 |
| mandelbrot, middle loop | 59.4 | 16.00 | 16.00 16.01 23.09 | 29.9 | 15.00 | 15.15 | 16.02 |
| the same by hand | 24.2 | 7.04 | 7.07 9.86 7.07 | 12.3 | 7.00 | 6.97 | 7.02 |
| matrix-multiply, inner loop, two calls | 125.7 | 35.91 | 36.07 36.15 50.94 | 67.9 | 29.43 | 29.00 | 32.52 |
| the same by hand | 44.8 | 9.73 | 14.45 9.99 9.89 | 19.6 | 11.00 | 9.17 | 10.77 |
| knuth-bendix, `match_rec`, the commonest way | 47.4 | 14.24 | 14.84 14.57 14.77 | 25.9 | 12.00 | 10.00 | 13.51 |
| the same by hand | 28.4 | 8.06 | 8.13 8.15 8.10 | 12.7 | 9.00 | 6.97 | 8.51 |
| count-graphs, `connected` | 28.3 | 6.84 | 6.96 7.05 8.85 | 12.2 | 6.00 | 6.00 | 7.52 |
| the same by hand | 20.3 | 6.39 | 6.47 6.42 6.47 | 9.5 | 4.98 | 5.04 | 5.27 |
| nbody, inner loop | 38.4 | 78.89 | 78.92 78.92 79.27 | 79.7 | 54.00 | 54.00 | 77.00 |
| the same by hand | 27.4 | 77.97 | 78.10 78.08 78.10 | 78.4 | 52.00 | 52.00 | 75.00 |
| fib, a call | 19.9 | 7.77 | 7.87 7.86 10.06 | 12.2 | - | - | - |
| the same by hand | 17.4 | 6.41 | 6.46 7.98 6.47 | 10.0 | - | - | - |

- uiCA takes every conditional jump for a taken one. With that mended (`scripts/uica-path.py`: a jump not taken may use
  port 0 as well) it is right to 2% on six of the eighteen it was asked and 4 to 33% low on the others: those with
  several taken jumps in a round (13 in matrix-multiply, 6 in `match_rec`), a jump through memory (`connected`) and
  nbody, whose time is the divider's.
- `llvm-mca-18 -mcpu=haswell` is 17% low to 39% high: it decides nothing about these loops.
- The burst harness repeats to 3% on three processors at a load of 34 for nine of the ten loops as they are
  (`connected`: 19% higher on one), so it decides where a loop can be cut out; uiCA says why.

**What broke.** Nothing of Rune's. `chase` was stopped at 25 rounds. `perf`'s user-space counter reads (`rdpmc`) work
under this WSL2 kernel, which the harness needs. One of the harness's own loops lost its way out and ran beside the
measurements for an hour; what it disturbed was found and done again (README.md).

**What it means.** Every timed claim of the roadmap: the protocol is S3.8's with the measured figures, as two scripts
for all experiments (`scripts/e0-pair.sh`, `e0-full.sh`). S3.8's last resort, a quiet hour, is not needed for effects of
3% and more. The scheduling and selection experiments (E8) should judge loops by the burst harness first and by uiCA
second.

**What would have flipped it.** A pair's standard deviation of 10%, as guessed: then only effects of 7% and more could
have been claimed for one program, and the machine-level work would have had to rest on counts and models.

**Not established.** The limits at loads under 29: there was no such hour. How the limits grow for runs of several
seconds, or for programs of several threads. Whether the first centile of the bursts is the loop at the full clock:
`cycles:u` counts cycles, not time, so a clock that changes does not show.

### E1. LLVM's quality on Rune's own code

**Question.** If Rune's native back end were as good as LLVM's on the same `Low`, how many instructions and cycles would
Rune's programs save, and which passes bring it? **Settles:** whether the scalar passes are worth planning (the plan's
threshold: 10% on the MLton set), and their order; S1.10's ranking is the prior.

**How.** In the tree `.worktrees/cg-l` at `f384075dac`, prototype `e1-translator.patch` (never to land). With
`RUNE_LLVM_OUT` set, the back end also writes each function of `Low` as LLVM IR (`lib/native/backend/llvm.sml` of the
patch): the runtime's sequences are written out as IR (tags, overflow, bounds, field reads, allocation, reals, polls), a
primitive without a sequence stays a call of today's helper. `opt-18` and `llc-18` compile it; `e1.py` puts the code
into the native image that `runevm --native` loads, beside today's code for what is left. It is LLVM 18.1.3 and
gcc 13.3, not the versions that S1 read.
- *A call of SML code is inline assembly that clobbers every register*, not the end of an LLVM function, as the brief
  had it: LLVM so keeps a loop with a call in it whole. What lives across a call is in its frame slot, as today. So LLVM
  allocates nothing across calls, inlines nothing, and lays out no frame. E1 measures the code between a function's
  calls, and nothing else; arguments go in six registers in both.
- *Coverage:* 5 functions of 6,889 in 48 programs of the MLton set stay in today's code [counted, `cost.py`].
- *A run counts* when output, exit code, stderr, bytes and objects allocated are those of plain `runevm`. Output alone
  is no check here: most of these programs print nothing.
- *Groups,* fixed in `groups.tsv` before anything was measured: loops over arrays and numbers; calls, allocation and
  data structures. Ratios are net of start-up (1.29 M instructions).
- *The ablation* compiles by LLVM only the functions that hold 99.7% of the instructions in translated code (`hot.py`),
  and compares two pipelines only on programs where both compiled the same functions.

**Result 1: the gain is over the threshold on every reading.** Instructions against today's native code [counted,
`results.tsv`, by `table.py` and `threshold.py`]:

| Programs, Rune's level | Pipeline | n | Geo. mean | Median | >5% better | >5% worse | Loops | Calls |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| MLton set, `-O2`, hot functions | `opt -O2`, `llc -O2` | 47 | 0.848 | 0.882 | 38 | 1 | 0.788 | 0.892 |
| the same without its 11 best | | 36 | 0.904 | 0.913 | 27 | 1 | 0.852 | 0.935 |
| the same, all functions | | 47 | 0.847 | 0.882 | 38 | 1 | 0.787 | 0.891 |
| hot functions | `llc -O2` alone | 47 | 0.881 | 0.910 | 36 | 2 | 0.842 | 0.909 |
| | `opt -O1`, `llc -O2` | 47 | 0.859 | 0.893 | 36 | 1 | 0.800 | 0.900 |
| | `opt -O3`, `llc -O3` | 47 | 0.846 | 0.872 | 38 | 1 | 0.783 | 0.892 |
| | the same for Haswell | 46 | 0.831 | 0.864 | 38 | 1 | 0.765 | 0.882 |
| MLton set, `-O1` | `opt -O2`, `llc -O2` | 45 | 0.863 | 0.882 | 36 | 1 | 0.806 | 0.899 |
| E7's small kernels, `-O2` | `llc -O0` | 11 | 2.384 | 2.702 | 0 | 11 | 2.066 | 2.830 |
| | `opt -O2`, `llc -O2` | 11 | 0.838 | 0.850 | 9 | 0 | 0.801 | 0.885 |
| `tests/perf`, `-O2` | `opt -O2`, `llc -O2` | 15 | 0.812 | 0.814 | 12 | 0 | 0.763 | 0.920 |

- *The spread* (MLton set, `-O2`): quartiles 0.80, 0.88, 0.93; five programs under 0.70, eight between 0.95 and 1.05.
  The best: psdes-random 0.556, fft-realarray 0.605, raytrace-realarray 0.651, mpuz 0.662. The one loss: even-odd 1.226.
- *Cycles* [timed, load 17 to 32; E0's paired screen, 34 programs, `cycles-table.py`]: 0.827, median 0.838, loops 0.790,
  calls 0.848; 30 over 5% better, one worse. On the same 34 programs instructions give 0.850. The one worse is
  fib, 1.127: one layout a side, and E0 allows 12% for a kernel of one small function. even-odd, the loss in
  instructions, is 3.4% faster.
- *Against MLton's own table* (S2.3: mean 0.782, median 0.975, 1.019 without the eleven best): the mean is alike, the
  body is not. Rune's set without its eleven best still gains 10%: our native code starts further behind than MLton's
  [inferred].
- *Which programs do not move, and why.* The collector and C dominate in tailmerge (78% of the samples), merge (81%),
  DLXSimulator (73%), wc-scanStream (65%), wc-input1 (62%), checksum (61%), output1 (44%) [counted, perf samples,
  `mix.tsv`]. Within SML code alone the geometric mean is 0.813, the median 0.814. SML code itself does not improve in
  fib, imp-for, tailmerge and output1 (0.99 to 1.00): each step is a call, or a loop already at its least.

**Result 2: half of the gain is selection, coalescing and allocation, before any optimiser.** The same 26 programs of
the MLton set at each stage, and the 11 kernels [counted, `steps.py`]:

| Stage | MLton, geo. | points | loops | calls | kernels, geo. | points |
|---|---:|---:|---:|---:|---:|---:|
| `llc -O2` with every pass off that can be, but the peephole pass | 0.930 | 7.0 | 0.894 | 0.958 | 0.928 | 7.2 |
| `llc -O2` whole: layout, CodeGenPrepare, machine CSE, sinking | 0.893 | 3.7 | 0.846 | 0.929 | 0.888 | 4.0 |
| and `opt -O1` | 0.874 | 1.9 | 0.807 | 0.927 | 0.857 | 3.1 |
| and `opt -O2` | 0.858 | 1.6 | 0.787 | 0.915 | 0.838 | 1.9 |

Where the instructions go that LLVM's code no longer executes, in points of all that today's executes in SML code, the
mean of 46 programs [counted, sampled by basic block, `mix-saved.py`]: register copies 4.7, arithmetic on tags and
addresses 3.6, jumps 3.5, loads 2.8, stores 2.2, compares 1.1; conditional branches rise by 0.5. For loops copies
are 8.1. What that is in code [read, `code/`]:
- *A copy into a scratch register in front of a fixed sequence.* 185 of the 419 register copies in ten hot functions go
  to `rax` or `r11` [counted, static]: an index is copied, untagged and compared (`select.sml:746-748`), a real's word
  is copied before it is decoded.
- *A constant index is treated as a variable one:* put in a register, untagged, compared with a length read again
  (`native_sequences.sml:111-114`): six instructions where LLVM has `cmp $3, %ecx; jbe` (raytrace's `vmul`, 1,029
  instructions against 489).
- *The offset of a small real is made again at each read* (`native_sequences.sml:197-209`, a ten-byte `mov`); LLVM keeps
  it in a register. nucleic's hottest function has 36 such reads: 8 instructions for a small real, 5 in LLVM's code, and
  4 in both for a boxed one. LLVM cannot remove the tag test; raw fields (E10) would make each read one load.
- *A stack argument that stays in memory is moved twice,* through a second slot (mpuz).
- *Two tests that meet in one jump* are not threaded (`test; jne; cmpw; jmp; cmp; jne`: mpuz, boyer).
- Loads folded into compares (life), copies at the back edge, a spilled value read again in a loop, a 33-bit mask made
  again at each use (psdes-random), masks of `word32` delayed (md5).
- *One trick of ours is better:* an addition in place, undone on the overflow path (`select.sml:1213-1226`). LLVM keeps
  the old value in a copy at each step: that is even-odd's 1.226.

**Result 3: the ablation.** Instructions with a pass left out of `-O2`, against `-O2` whole: over 1 is what it brings
[counted; `ablation.py mlton.hot 2`; at most 29 programs of the MLton set]:

| Left out | Geo. mean | >5% worse | Loops | Calls | Moves |
|---|---:|---:|---:|---:|---|
| Coalescing of copies | 1.192 | 15 of 18 | 1.309 | 1.138 | everything |
| The peephole pass (see below) | 1.057 | 18 | 1.075 | 1.047 | nearly everything |
| Overflow from the flags (a plain test instead) | 1.048 | 10 | 1.115 | 1.008 | tensor 1.22, imp-for 1.19 |
| Layout: placement, branch folding, tail duplication and rotation at once | 1.031 | 5 | 1.030 | 1.032 | 25 programs by over 1% |
| Redundancy: EarlyCSE, GVN, DSE, machine CSE at once | 1.030 | 5 | 1.064 | 1.008 | fft-realarray 1.27, tensor 1.12 |
| CodeGenPrepare: addresses and compares sunk to the use | 1.024 | 3 | 1.027 | 1.021 | imp-for, logic, barnes-hut |
| Greedy allocation (LLVM's basic one instead) | 1.019 | 1 | 1.018 | 1.019 | fft 1.07; 18 programs by over 1% |
| SLP vectoriser | 1.014 | 3 | 1.022 | 1.008 | ratio-regions 1.16, barnes-hut, mpuz |
| Group 1: SimplifyCFG, InstCombine, sinking | 1.008 | 0 | 1.011 | 1.005 | knuth-bendix 1.04 |
| All loop passes at once | 1.006 | 2 | 1.015 | 1.000 | zern 1.08, string-concat 1.05 |
| Group 2: EarlyCSE, BranchFolder | 1.005 | 2 | 1.000 | 1.008 | the two raytraces |
| Group 5: jump threading | 1.003 | 0 | 1.003 | 1.004 | ratio-regions, barnes-hut 1.03 |
| Group 4: LoopRotate | 1.003 | 1 | 1.008 | 1.000 | string-concat 1.05 |
| Group 6: GVN, DSE | 1.001 | 0 | 1.001 | 1.001 | none |
| Group 3: LSR, block placement | 0.995 | 1 | 0.998 | 0.994 | peek 0.95 |

Alone, each of these is within 0.5% of nothing: GVN, DSE, EarlyCSE, SROA, LICM, IndVarSimplify, unrolling, the loop
vectoriser, correlated propagation, constraint elimination, reassociation, LSR, block placement, branch folding, tail
duplication, machine LICM, machine CSE, the scheduler. Those that are something in E7's kernels are it for one program:
loop passes 1.17, IndVarSimplify 1.13 and SLP 1.26, all real_nbody.
- *Passes cover for one another.* Placement, branch folding, tail duplication and rotation read 0.995, 1.001, 1.000
  and 1.003 one at a time, and 1.031 together. The same holds for redundancy: 1.004 is the most of any one, 1.030
  together, and fft-realarray, which loses 27% without all four, loses nothing without EarlyCSE or without GVN. A list
  of single passes would put both near the bottom.
- *The peephole pass is mostly LLVM repairing itself:* its selection writes a compare as a subtraction into a register
  that nothing reads, and leaves it to this pass to make a `cmp` of it. Rune's selection writes `cmp`. The row is no
  forecast for us.
- *SLP is hardly a vectoriser here.* It moves two neighbouring slots of a frame through one `xmm` register. Packed
  arithmetic occurs in two programs, real_nbody and raytrace [counted, static]. A rule that pairs moves (`ldp` and `stp`
  on AArch64) gives most of it.
- *From the other side,* one pass of `opt` in front of `llc -O2` brings 1.3% at most (EarlyCSE), SLP 0.8%.
- Facts that the translation can state and that change nothing: branch weights 1.002, that an int's low bit is
  set 1.000, alias classes 1.001 (kernels). A poll whose slow path does not come back: 1.004, no gain.

**Overflow.** As the intrinsic, which becomes the operation and `jo`. The plain test on sign bits costs 4.8% more
instructions, 12% in loops.

**GCC** [counted, `gcc.tsv`]: one hot loop without calls of a program, as C from the same IR, `gcc -O2`, the whole
program's instructions against LLVM's `-O2`: mandelbrot 1.000, vector-rev 0.910, barnes-hut 1.090, imp-for 1.100,
tailfib 1.094, fft-realarray 1.120, life 1.217 (1.030 without its SLP, which builds a vector on the hot path for a cold
one). `-O3` changes none by over 0.5%. GCC is no better a model than LLVM. Each entry pays for a shim of some
instructions: imp-for and tailfib are mostly that.

**Cost.** LLVM's code is 0.854 of today's in bytes (MLton set; geo. mean 0.797, from 0.49 to 1.56) [counted]. `opt` and
`llc` take 806 s of user time for 48 programs [timed]; for life 13.6 G instructions against 14.6 M in today's back end,
930 times as many, 0.84 G of it to read the text [counted]. It says nothing of what a pass costs in our back end.

**What broke** (all in the prototype; no defect of Rune was found)
- LLVM keeps constants in its own stack frame across a call of SML code, where the callee's spills overwrite them.
  `spillcheck.py` stores them again after the landing and gives a function that keeps anything else back to today's
  code.
- `perf stat` gives exit code 0 for a child killed by a signal: a crash of life at `llc -O0` was counted as a success
  with 1% of the instructions, until bytes and objects were compared. No figure from before that check is used.
- 24 of the 48 whole-program images at `-O2` hold such constants, and seven functions in five of them other values
  (`spill-all.txt`); most were linked before the repair existed, and the cycles are taken from them. They pass the
  check, and their mean is that of the repaired hot functions to 0.001. The table's first row is the repaired one.
- What zern allocates depends on the time of day, and any program's object count on what kind of file stdin is.

**What it means**
- *The threshold (the first objection): the scalar work stays in the plan.* Instructions 15%, median 12%, cycles 17%;
  11% for the group of calls. But it is not a plan for an LLVM in small: nearly half comes without any pass over IR.
- *The order for Rune,* against S1.10's list (S1.10's number in brackets): 1. selection over opened sequences, with
  coalescing (not on S1.10's list as such; its 2 and 5 are parts); 2. overflow kept as a flag test (a thing to keep, not
  a gain: D2's fusion must be counted by a test); 3. layout as one pass [1]; 4. dominator CSE and load forwarding in one
  walk [2, 6]; 5. sinking addresses, compares and constants to the use [5]; 6. allocation with splitting [4]; 7. moves
  in pairs (new); 8. rules with control-flow clean-up [2, 3]; 9. rotation, invariant motion, induction variables
  [7]; 10. threading of a test through a join [11].
- *Where it contradicts S1.10.* Coalescing is missing from the list. Its 1.192 is what LLVM loses without it, not what
  Rune would gain: today's allocator joins copies by hints (`alloc.sml:477`), and copies are 4.7 of the points above.
  Splitting is worth 1.9% over LLVM's plain allocator, not S1.10's fourth place, as far as code between calls goes (E3
  has the calls). Control-flow clean-up alone is 0.2%: Mid has done it. Unrolling [13] is 0.1% and loop vectors [14]
  nothing: LLVM vectorises no loop of these programs. It confirms S1.10 and D5 on what to leave out: without the
  scheduler the code is 0.1% better, and LSR brings nothing.
- *The strongest argument against a new IR* is in Result 2. Seven of the fourteen points came with every pass over the
  IR off, and layout is a pass over today's items: a better selector, a coalescer and a layout pass on today's `Low`
  would reach two thirds to three quarters of what LLVM reaches [inferred]. What needs SSA is the rest: redundancy,
  loops, threading, 3.5 points here (6 in the loops group), and whatever calls and raw reals ask of it.
- *Raw reals come before loop passes for number code* [inferred]: LLVM leaves every tag test of a boxed or small real
  standing.

**What would have flipped it.** Under 10% on the MLton set. It did not, on the mean, the median or either group; without
the eleven best programs it is 9.6%, just under.

**Not established.** What LLVM would do with values in registers across calls, and with SML functions inlined: nothing
here measures it. Selection apart from allocation: LLVM has no switch for the one without the other. fib's cycles over
several layouts. smith-normal-form (30 MB of IR; `opt` stopped after 11 minutes), pidigits for Haswell (the prototype
crashes), one function of barnes-hut in GCC.

### E2. What today's native code wastes

**Question.** Which of the instructions that Rune's native code runs would another code not run, how many are they, and
at which level can they go? What must a new IR show that `Low` hides? How much could a peephole pass over items alone
win at `-O1`? Do these instructions cost cycles, or are they off the critical path?

**How.** In the tree `cg-m` at the pin. Three workloads, each at `-O1` and `-O2`: the MLton set at its small sizes (49
programs), E7's kernels (12), and the compiler, compiled natively, compiling `hamlet.sml` (4.1 billion instructions; it
writes the bytecode that `bin/rune` writes). The back end writes a map from addresses to items
(`itemmap-and-layout.patch`), callgrind counts every instruction and every jump, and `scripts/waste.py` takes the
machine code of every function apart: it gives every value in a register, a slot, a flag or an address a number, to a
fixed point over the function's blocks, and charges each instruction that computes, tests, loads or moves what is there
already, with the times it ran (README.md). A run was stopped after 45 seconds of callgrind: 31 of the 49 at `-O1` are
such prefixes, each of 0.6 billion instructions or more (`data/O1/mlton/NAME.perf`).

An instruction is charged to the smallest view in which it is seen to be needless:

| Level | What a pass must see |
|---|---|
| B | the block |
| E | an extended block: the block and those before it on the one way in |
| F | every way through the function since the last call (no value stays in a register over a call today) |
| L | the innermost loop, where it has no call: the same in each round |
| P | nothing: the same work has a shorter form |
| Y | the order of the blocks |
| A | what the allocator chose: moves, spills and reloads that another allocation does not need |
| T | a fact of the value's type that Low lacks |

The account was held to three checks: every instruction of `fib` and `mandelbrot` read by hand, and samples of 74 events
in five more programs; every branch that it calls decided held to callgrind's counts of both ways (one did not, for the
fault with "rip" below); and an oracle that runs the program one instruction at a time and compares each value that the
account calls computed before with the one computed then (`scripts/oracle.py`: 49 programs of the MLton set, 10.0
million instructions, 9.4 million comparisons, 0 disagreements).

**Result: the kinds, over the MLton set.** Shares of the instructions of native code, the mean over the programs,
ranked. "Of all" counts the collector and the runtime's C too: native code is 76.5% of all. The first digit is the
brief's number of the kind [counted] (`data/table-mlton.txt`).

| Kind | `-O1` | of all | `-O2` | over 1% in | most in | levels | where it goes | what `Low` hides |
|---|---:|---:|---:|---:|---|---|---|---|
| 6 move whose source dies (one register would do) | 3.72 | 2.92 | 3.63 | 46 | vector64-concat 8.0 | A 3.72 | allocator: coalescing | - |
| 1 constructor test were its datatype known | 2.92 | 1.96 | 3.07 | 24 | DLXSimulator 14.2 | T 2.92 | Low to IR: `IfTag` told which constructors are constants | the datatype: `IfTag` has the tag asked for alone |
| 7 jump that the blocks' order would save | 1.86 | 1.48 | 1.96 | 29 | vector64-concat 8.0 | Y 1.86 | block layout | - |
| 7 jump inside an item (tag test, real decoded) | 1.70 | 1.22 | 1.71 | 26 | tailmerge 6.1 | P 1.70 | selection: the rare way out of line | - |
| 6 reload of a value a register had | 1.14 | 0.95 | 1.25 | 12 | ratio-regions 8.7 | B 0.29 E 0.33 F 0.53 | allocator: splitting | - |
| 2 length loaded again | 0.85 | 0.71 | 1.02 | 11 | fft-realarray 4.9 | E 0.20 F 0.11 L 0.54 | IR: the length a load of its own | the length inside `array_sub` |
| 8 constant loaded again | 0.83 | 0.64 | 0.84 | 9 | vector32-concat 8.0 | B 0.19 E 0.03 F 0.22 L 0.33 C 0.06 | IR: large constants as values, moved out of loops; allocator: made again at will | the constant is a value of Low; masks inside items are not |
| 9 address that one operand holds | 0.72 | 0.63 | 0.80 | 6 | tensor 11.1 | P 0.72 | selection: address forms | - |
| 3 overflow test proved | 0.69 | 0.58 | 0.73 | 10 | imp-for 5.6 | F 0.69 | IR: ranges | the test inside `int_add` |
| 1 untag again | 0.57 | 0.45 | 0.59 | 8 | fft 5.2 | B 0.03 E 0.31 F 0.21 L 0.02 | IR: untag and tag as operations, numbered | the shifts inside items |
| 9 copy and change that one lea does | 0.53 | 0.43 | 0.55 | 6 | tailfib 6.4 | P 0.53 | selection | - |
| 9 arithmetic computed again | 0.49 | 0.39 | 0.66 | 3 | fft-realarray 11.1 | E 0.48 F 0.01 | IR: numbering | the steps inside items |
| 9 load its reader could do (memory operand) | 0.48 | 0.39 | 0.47 | 6 | peek 4.1 | P 0.48 | selection | - |
| 6 move whose source dies, made far off | 0.43 | 0.35 | 0.41 | 7 | wc-scanStream 2.2 | A 0.43 | allocator: coalescing, splitting | - |
| 6 spill on a way that never needs it | 0.41 | 0.32 | 0.41 | 6 | ratio-regions 4.9 | A 0.41 | allocator: splitting | - |
| 9 arithmetic of constants | 0.37 | 0.31 | 0.34 | 4 | raytrace-realarray 4.6 | B 0.37 | IR: folding | the steps inside items |
| 4 constant carried to a join and tested | 0.33 | 0.29 | 0.14 | 3 | matrix-multiply 7.9 | F 0.33 | IR: jumps threaded; or select fused with `If` | little: the branch is in Low |
| 2 VM table address loaded again | 0.32 | 0.26 | 0.25 | 3 | nucleic 3.0 | B 0.07 E 0.22 F 0.04 | IR, or the item itself | the calls' table inside the item |
| 6 real copied for a two-operand instruction (AVX form) | 0.32 | 0.29 | 0.33 | 6 | mandelbrot 5.1 | P 0.32 | selection: AVX forms | - |
| 2 global loaded again | 0.31 | 0.23 | 0.35 | 2 | mandelbrot 10.2 | E 0.01 F 0.24 L 0.06 | IR: the table and the global two loads | the table's address inside the item |
| 8 real decoded or encoded again | 0.28 | 0.28 | 0.32 | 1 | mandelbrot 13.6 | F 0.28 | IR: decode and encode as operations | the form a real is held in |
| 1 tag put on or taken off again | 0.26 | 0.23 | 0.29 | 5 | matrix-multiply 3.2 | B 0.05 E 0.19 L 0.02 | IR: untag and tag as operations, numbered | the shifts inside items |
| 5 limit tested again | 0.24 | 0.20 | 0.22 | 2 | logic 2.9 | E 0.22 F 0.02 | IR: allocations of a block made one | the limit inside the item |
| 3 bounds check proved | 0.23 | 0.19 | 0.25 | 3 | fft-realarray 5.0 | E 0.15 F 0.08 | IR: checks as predicates | the check inside `array_sub` |

Counted, but not proposed: work that the representation, the protocol of the calls or the count of registers asks for,
so that no pass over the same `Low` takes it away.

| Kind | `-O1` | of all | `-O2` | over 1% in | most in | 
|---|---:|---:|---:|---:|---|
| 1 which constructor: tag tested, then compared | 5.32 | 3.54 | 5.59 | 28 | tailmerge 24.5 |
| 10 return address and frame of a known call | 5.19 | 4.10 | 5.32 | 36 | fib 25.5 |
| 8 real decoded or encoded | 4.78 | 4.20 | 4.30 | 11 | nucleic 39.0 |
| 5 pointer, limit, header | 4.48 | 2.79 | 3.95 | 28 | tailmerge 25.2 |
| 10 call of a closure | 3.44 | 2.70 | 2.31 | 18 | vector-rev 26.6 |
| 6 spill | 3.23 | 2.59 | 3.32 | 34 | tak 19.5 |
| 3 bounds check | 2.49 | 2.15 | 2.59 | 23 | zern 10.6 |
| 6 copy for a two-operand instruction | 2.43 | 2.03 | 2.64 | 29 | zern 10.9 |
| 1 tag taken off or put on | 2.36 | 1.95 | 2.52 | 27 | string-concat 13.6 |
| 5 fields stored | 2.35 | 1.50 | 2.05 | 26 | md5 10.5 |
| 3 overflow test | 2.12 | 1.91 | 2.22 | 24 | even-odd 22.6 |
| 10 poll in a loop | 2.07 | 1.81 | 2.32 | 17 | tailfib 12.8 |
| 6 reload | 1.45 | 1.27 | 1.33 | 21 | tak 15.9 |
| 10 frame test at entry | 1.45 | 1.09 | 1.38 | 21 | fib 10.2 |
| 10 return | 1.44 | 1.14 | 1.34 | 28 | fib 7.6 |
| 6 move between two values that live at once | 1.35 | 1.02 | 1.24 | 24 | tailfib 12.8 |
| 10 arguments and results moved | 1.29 | 1.12 | 1.67 | 18 | ratio-regions 7.8 |
| 10 call of the runtime in C | 1.29 | 0.59 | 1.30 | 9 | checksum 31.6 |
| 10 frame test at entry of a function that calls nothing | 1.14 | 0.98 | 0.98 | 23 | even-odd 6.5 |
| 10 write barrier | 0.81 | 0.60 | 0.82 | 5 | wc-input1 16.0 |
| 5 objects counted one by one | 0.79 | 0.50 | 0.70 | 16 | tailmerge 4.2 |
| 10 handler pushed or popped | 0.72 | 0.57 | 0.78 | 7 | knuth-bendix 8.2 |
| 10 raise | 0.63 | 0.51 | 0.72 | 4 | knuth-bendix 13.2 |
| 8 64-bit number's operation | 0.52 | 0.38 | 0.53 | 3 | vector64-concat 20.0 |
| 2 global read | 0.47 | 0.33 | 0.48 | 7 | tsp 5.6 |
| 10 parameters moved at entry | 0.23 | 0.18 | 0.15 | 3 | vector-rev 1.7 |

**Result: the compiler.** 50.4% of its instructions are native code; the rest is the runtime's C, 38 points of it the
collector's (`promote` 17.3, `scan_object` 10.6; `data/csplit-rune-O1.txt`). Every share halves for the whole [counted]
(`data/table-rune.txt`).

| Kind | `-O1` | of all | `-O2` | levels | where it goes | what `Low` hides |
|---|---:|---:|---:|---|---|---|
| 1 constructor test were its datatype known | 5.15 | 2.60 | 5.18 | T 5.15 | Low to IR: `IfTag` told which constructors are constants | the datatype: `IfTag` has the tag asked for alone |
| 6 move whose source dies (one register would do) | 3.00 | 1.51 | 2.88 | A 3.00 | allocator: coalescing | - |
| 7 jump inside an item (tag test, real decoded) | 1.74 | 0.88 | 1.75 | P 1.74 | selection: the rare way out of line | - |
| 7 jump that the blocks' order would save | 1.73 | 0.87 | 1.73 | Y 1.73 | block layout | - |
| 6 reload of a value a register had | 1.20 | 0.61 | 1.62 | B 0.25 E 0.14 F 0.81 | allocator: splitting | - |
| 1 untag again | 1.12 | 0.57 | 1.13 | B 0.52 E 0.60 F 0.01 | IR: untag and tag as operations, numbered | the shifts inside items |
| 9 load its reader could do (memory operand) | 0.57 | 0.29 | 0.56 | P 0.57 | selection | - |
| 6 spill on a way that never needs it | 0.55 | 0.28 | 0.60 | A 0.55 | allocator: splitting | - |
| 7 branch decided before | 0.47 | 0.23 | 0.47 | E 0.47 | IR, facts along the ways | nothing |
| 5 limit tested again | 0.45 | 0.23 | 0.45 | E 0.44 F 0.01 | IR: allocations of a block made one | the limit inside the item |
| 4 constant carried to a join and tested | 0.43 | 0.22 | 0.38 | F 0.43 | IR: jumps threaded; or select fused with `If` | little: the branch is in Low |
| 2 global loaded again | 0.42 | 0.21 | 0.42 | E 0.34 F 0.02 L 0.06 | IR: the table and the global two loads | the table's address inside the item |
| 6 result never read | 0.40 | 0.20 | 0.51 | F 0.40 | dead code | - |
| 2 length loaded again | 0.39 | 0.19 | 0.41 | E 0.06 F 0.20 L 0.13 | IR: the length a load of its own | the length inside `array_sub` |
| 2 VM table address loaded again | 0.35 | 0.18 | 0.34 | E 0.35 | IR, or the item itself | the calls' table inside the item |
| 6 move whose source dies, made far off | 0.32 | 0.16 | 0.31 | A 0.32 | allocator: coalescing, splitting | - |
| 9 copy and change that one lea does | 0.31 | 0.16 | 0.32 | P 0.31 | selection | - |
| 9 arithmetic of constants | 0.29 | 0.14 | 0.29 | B 0.29 | IR: folding | the steps inside items |
| 4 boolean made and tested again | 0.24 | 0.12 | 0.18 | E 0.24 | selection | nothing |
| 1 tag test proved | 0.21 | 0.11 | 0.21 | E 0.21 | IR, facts along the ways | the test inside the item |

| Kind | `-O1` | of all | `-O2` | 
|---|---:|---:|---:|
| 1 which constructor: tag tested, then compared | 9.99 | 5.04 | 10.05 |
| 10 return address and frame of a known call | 7.19 | 3.62 | 6.96 |
| 5 pointer, limit, header | 5.75 | 2.90 | 5.52 |
| 10 call of a closure | 5.43 | 2.74 | 5.26 |
| 6 spill | 4.54 | 2.29 | 4.85 |
| 5 fields stored | 3.07 | 1.55 | 2.97 |
| 10 frame test at entry | 2.68 | 1.35 | 2.60 |
| 10 return | 2.54 | 1.28 | 2.32 |
| 10 arguments and results moved | 2.00 | 1.01 | 2.00 |
| 3 bounds check | 1.79 | 0.90 | 1.78 |
| 1 tag taken off or put on | 1.77 | 0.89 | 1.78 |
| 2 global read | 1.75 | 0.88 | 1.77 |
| 10 frame test at entry of a function that calls nothing | 1.35 | 0.68 | 1.11 |
| 6 reload | 1.25 | 0.63 | 1.33 |
| 10 poll in a loop | 1.19 | 0.60 | 1.23 |
| 6 copy for a two-operand instruction | 1.05 | 0.53 | 1.06 |
| 5 objects counted one by one | 1.03 | 0.52 | 0.99 |
| 6 move between two values that live at once | 1.00 | 0.51 | 1.00 |
| 10 write barrier | 0.96 | 0.49 | 0.97 |
| 10 call of the runtime in C | 0.55 | 0.28 | 0.55 |
| 3 overflow test | 0.44 | 0.22 | 0.45 |
| 10 parameters moved at entry | 0.35 | 0.18 | 0.34 |
| 4 boolean made | 0.30 | 0.15 | 0.32 |

**Result: together.** The kinds overlap: an instruction saved for two reasons is counted once here. Shares of native
code [counted].

| Levels | MLton set, `-O1`: mean | median | loops | calls | `-O2`: mean | median | E7, `-O1` | `-O2` | compiler, `-O1` | `-O2` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| B: the block | 1.2 | 0.3 | 1.8 | 0.8 | 1.2 | 0.2 | 1.7 | 1.7 | 1.2 | 1.5 |
| P: shorter forms | 3.8 | 3.4 | 4.2 | 3.5 | 3.9 | 3.6 | 3.2 | 3.6 | 2.9 | 2.9 |
| BP: both: the most of a pass over items | 5.0 | 4.5 | 6.0 | 4.3 | 5.1 | 4.5 | 4.9 | 5.3 | 4.1 | 4.4 |
| BEP: and the extended block | 7.2 | 5.6 | 9.6 | 5.6 | 7.4 | 6.0 | 5.8 | 6.1 | 7.4 | 7.6 |
| BEFP: and the function | 10.3 | 7.6 | 15.2 | 7.0 | 10.4 | 7.6 | 9.8 | 9.6 | 9.5 | 9.9 |
| BEFLP: and the innermost loop | 11.6 | 8.4 | 17.9 | 7.2 | 12.0 | 8.7 | 10.9 | 11.9 | 9.8 | 10.2 |
| BEFLPA: and moves, spills, reloads | 16.3 | 13.7 | 22.7 | 11.9 | 16.7 | 14.2 | 16.8 | 17.8 | 13.6 | 14.0 |
| BEFLPAY: and the blocks' order | 18.2 | 16.0 | 25.5 | 13.2 | 18.6 | 16.4 | 18.4 | 19.6 | 15.4 | 15.7 |
| BEFLPAYT: and the type of a tested value | 20.2 | 19.3 | 25.8 | 16.3 | 20.7 | 19.5 | 19.8 | 21.3 | 18.9 | 19.3 |

The two groups are those of E1 (`results/E1/groups.tsv`), fixed before anything was measured.

**Result: a peephole pass over items at `-O1`.** Its most is the levels B and P together: 5.0% of native instructions on
the MLton set in the mean, 4.5% in the median, 4.9% on E7's kernels, 4.1% for the compiler, half of that for the
compiler's run as a whole.
- **It cannot be written over today's items.** An item holds its code as a function (`emit : 'env -> unit`,
  `lib/native/backend/items.sml:113-115`): a pass sees the item's name and its registers, and no instruction.
- **Most of it needs no pass.** 3.8 of the 5.0 points are P: longer forms, which are mended where the selection writes
  the item. The largest is the jump over the rare way of a tag test or of a real's decoding
  (`lib/native/backend/select.sml:2069-2072`): the rare way put out of line saves it. Only the memory operands ask the
  selection to look at two operations of `Low` at once.
- What is left for a pass, B alone, is 1.2% in the mean and 0.3% in the median.

**Result: the critical path.** The ten hottest blocks cut out and run alone (E0's bursts), as they are and with the
needless instructions taken out by hand; the bounds are uiCA's [timed, load 33-34; bounds counted]:

| Block | instructions | by hand | cycles alone | by hand | beside a busy thread | by hand | instructions | cycles alone | beside | bound by |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| mandelbrot, middle loop | 59.4 | 24.2 | 16.00 | 7.04 | 29.9 | 12.3 | -59% | -56% | -59% | issue 14.25, ports 9.12, dependences 1.00 |
| matrix-multiply, inner loop, two calls | 125.7 | 44.8 | 35.91 | 9.73 | 67.9 | 19.6 | -64% | -73% | -71% | issue 27.25, ports 18.50, dependences 9.00 |
| md5, fill | 24.3 | 10.3 | 5.04 | 2.16 | 8.3 | 3.8 | -58% | -57% | -54% | issue 5.00, ports 4.50, dependences 1.00 |
| life, `exists` | 17.5 | 10.5 | 6.03 | 4.15 | 8.3 | 5.0 | -40% | -31% | -40% | issue 3.50, ports 3.50, dependences 4.00 |
| knuth-bendix, `match_rec`, the commonest way | 47.4 | 28.4 | 14.24 | 8.06 | 25.9 | 12.7 | -40% | -43% | -51% | issue 9.75, ports 8.00, dependences 1.00 |
| DLXSimulator, `List.take` | 25.4 | 16.4 | 6.11 | 4.01 | 11.8 | 6.7 | -35% | -34% | -43% | issue 5.75, ports 5.00, dependences 6.00 |
| vector-rev, fill | 18.3 | 12.3 | 4.01 | 2.69 | 7.3 | 5.0 | -33% | -33% | -32% | issue 4.00, ports 3.50, dependences 1.00 |
| count-graphs, `connected` | 28.3 | 20.3 | 6.84 | 6.39 | 12.2 | 9.5 | -28% | -7% | -21% | issue 6.00, ports 5.50, dependences 1.00 |
| nbody, inner loop | 38.4 | 27.4 | 78.89 | 77.97 | 79.7 | 78.4 | -29% | -1% | -2% | issue 9.25, ports 7.50, dependences 44.00 |
| fib, a call | 19.9 | 17.4 | 7.77 | 6.41 | 12.2 | 10.0 | -13% | -18% | -18% | - |

The needless instructions are mostly off the chains of dependences: in six of the nine loops that uiCA was asked the
longest chain is a third of the round or less, in `List.take` and `exists` (walks down a list) it is as long as the
round, in nbody it is the round. But the round is bound by issue, four instructions a cycle, so they cost their share of
the cycles all the same: in eight of the ten the cycles fell with the instructions (by 18 to 73% for 13 to 64%). In
`connected` they cost little: its time is that of its jumps [inferred]. In nbody they cost nothing: its time is the
divider's. Beside a busy thread, which is how this machine always runs, the share is about the same or larger. So
counted instructions are a fair measure for code like the first eight, and a wrong one for a loop that waits for the
divider, for memory or for a jump foretold wrongly.

**Result: jumps** (for D10). Conditional jumps are 16.7% of native instructions on the MLton set, those mostly
taken 4.3% (16.9 and 4.7% in the compiler). Unconditional jumps between blocks are 3.6% (3.6%); the best order of the
blocks by the counts, those inside items moved too, would leave 0.6% (1.0%). A branch turned round where the false block
comes next would save 0.04% (0.07%) by itself.

**Result: overflow and allocation.** The tests of `Overflow` are 2.8% of native instructions, those on loop
counters 1.0%; 0.7% are proved needless by ranges. Of the allocations, 16% have another before them in the same extended
block, whose limit test could cover both (21% in the compiler).

**Result: four wastes that E1 and S1 read in the code,** counted (they overlap with the kinds of the tables above, whose
number is given; shares of native instructions, mean over the MLton set, then the compiler) [counted]
(`data/table-asked.txt`):

| Waste | run | of it needless | most in | compiler: run | needless | in kinds |
|---|---:|---:|---|---:|---:|---|
| A constant index: put in a register, untagged, compared with a length read again (`select.sml:746-748`) | 0.71 | 0.52 | raytrace-realarray 20.8 | 0.05 | 0.04 | 1, 2, 9 |
| The constant that decodes a small real, made again at every read (`native_sequences.sml:205`) | 0.79 | 0.79 | nucleic 6.6 | 0.00 | 0.00 | 8 |
| Copies into `rax` or `r11` in front of a fixed sequence | 3.34 | 1.65 | zern 12.7 | 2.15 | 0.84 | 6, 9 |
| Stack parameters moved to a second slot (`select.sml:2199-2205`) | 0.60 | all | barnes-hut 10.6 | 0.54 | all | 10 |
| A `jcc` and a `jmp` where the false block comes next, so that the branch turned round drops the `jmp` | 0.04 | all | output1 0.9 | 0.07 | all | 7 |

**Result: `IfTag`.** The test of a constructor tests whether the value is a constant and then compares, whatever the
datatype is (`select.sml:2066-2074`), though the pattern's compiler knows which constructors are constants. A prototype
(`iftag-fact.patch`, 80 changed lines) hands that fact down: the whole programs run 13.4% (life), 11.0 (tyan), 6.9
(boyer), 6.8 (mlyacc) and 6.7% (knuth-bendix) fewer instructions at `-O1`, seven others 0 to 3.3%; mean 4.9, median 3.1;
at `-O2` 5.4 and 3.1 [counted] (`data/iftag/count.tsv`). The outputs are the same and the code is a little smaller. The
account had foretold it: 13.3, 10.9, 4.8, 6.1, 4.2%.

**What broke.** Nothing of Rune's: no program's output changed under any of this. The account had seven faults of its
own, found by its checks. Six were mended before the figures here were made: it took a loop's header for the join of an
item that ends right before it, and so held a loop's counter for the same in every round (vector64-concat: 88% of its
instructions "needless" where 32% are); it read negative constants as large ones; it let what an item's fast path shows
hold after its slow path came back; it gave the results of two calls of C in one block one number; it let the slots go
free that a tail call's callee reads; it gave a slow path to the item before where a call that never returns lies
between. The seventh is mended in the script, but the accounts were not made again: it lost the jumps of functions with
"rip" in their names, which run 0.06% of the compiler's instructions, 0.0003% of DLXSimulator's and none of the other
programs' [counted]. Reading `fib` and `mandelbrot` by hand had found neither the first four nor the last two. Found on
the way, all of it slow and none of it wrong:
- **Primitives without native code.** `bytes_sub_word` and `string_sub_word`, which are what `PackWord*` reads through,
  have no form in line and call C (`runtime/prims.c:3355-3366`): in checksum native code is a third of all instructions,
  and a third of that is the frame of these calls. `real_is_nan`, `real_copy_sign` and `int_sub_wrap` are the same.
- **A call of a closure tests the stack twice.** The caller loads the callee's frame size from the table and tests the
  room for it (`select.sml:1719-1723`), and the callee tests its frame again at its entry (`2190-2194`): 5 of about 21
  instructions of such a call. Whether the entry's test alone is enough, since the arguments lie past the caller's frame
  before it, was not tried [inferred].
- **A function that calls nothing tests its frame**: 1.1% of native instructions on the MLton set, 1.4% in the compiler.
- **Objects are counted one by one**: `add [objects_allocated], 1` at every allocation
  (`runtime/register/jit/masm.c:1731-1781`), 0.8% and 1.0%.

**What it means.**
- **The new IR** (D2). What `Low` hides is inside its operations: the untag and the tag, the length's load, the check,
  `Overflow`'s test, the decoding of a real, the tables of the globals and of the calls. D2 names the tags, the checks
  and the classes of the loads. It does not name three that count here: the decoding and encoding of a real as
  operations of their own (nearly 5% of native instructions are theirs), the two tables as loads that can be numbered,
  and what a constructor test knows of its datatype. With all of it in sight the levels B to L are worth 11.6% of native
  instructions in the mean, 8.4% in the median: 17.9% for programs of loops, 7.2% for those that call and allocate. The
  case for the new IR on SML code is the loops.
- **No peephole pass at `-O1`** over today's items. Mend the items' own forms (P), which needs none; items with opcodes
  come with the new back end if they come at all (E4, E8).
- **D10.** Turning a branch round where the false block comes next is not worth a change of its own (0.04%). The order
  of the blocks is worth 1.9%, and with it goes most of what jumps cost: it belongs in the new back end, from the lowest
  level on.
- **The calls and the allocations are the larger part,** and no redundancy: the return address, the frame, the frame's
  test, the return, the closure's call and the arguments are 14.2% of native instructions on the MLton set (18.1% in the
  group of calls) and 21.5% in the compiler; an allocation's pointer, limit, header and count 5.3 and 6.8%. For the
  group of calls a third of that saved would be 6%, close to what all the scalar passes bring it. fib by hand with the
  machine's `call` and `ret` runs 14.4 instructions for 19.9 and 5.3 cycles for 7.8 (E0's bursts, `fib-c`).
- **A constant index, a real's constant, a parameter's second slot** are small mends of the selection, each worth 0.5
  to 0.8% in the mean and 7 to 21% in the program that has it most. The constant of a real can be an operand in memory
  (`sub r, [rip + c]`), which drops the instruction and asks for no register.
- **`IfTag` now.** The largest single kind but one is a small change to today's back end, which needs nothing of the new
  IR: 4.9% fewer instructions in the mean of twelve programs (chosen as ones that match on datatypes, but fib), for 80
  lines. It asks `Lower` for the types that it keeps for its lint alone today (`keepTys`,
  `lib/compiler/backend/lower.sml:259, 1573`), which costs a compile nothing: compiling mlyacc and hamlet natively
  runs 0.03 and 0.24% fewer instructions with it, since there is less to emit [counted] (`data/iftag/compile.tsv`). The
  JIT's tier 2 has the same test and gains only if the register bytecode carries the fact.
- **The compiler's own speed.** Native code is half of its instructions: the best back end of this table makes the
  compiler run 10% fewer instructions. The other half is mostly the collector's.
- **Machine-level choices** can be judged by counts, but not where a loop waits (nbody, `connected`).

**What would have flipped it.** A share of B and P of 10% or more, spread over the programs: then a peephole pass at
`-O1` would have been the first thing to build. Needless instructions that cost no cycles in most of the ten loops: then
the counts would have been the wrong measure for the roadmap.

**Not established.** What inlining, unboxed arguments and a call protocol of another kind bring: no redundancy shows
them. Loads that a store between makes unknown (the account takes a store into the heap to change every mutable field of
its class), and facts that need algebra or the whole program: the levels F and L are lower bounds. The levels say what
is needless, not what a pass finds within its budget. What the kinds bring in cycles for whole programs: only the ten
loops were timed. AArch64.

### E3. How much a better register allocator gains

**Question.** The moves, spills and reloads of the native back end are about a tenth of the instructions of MLton's
programs and a twentieth of the compiler's. How much of that can a better allocator remove, which feature removes it,
what does each cost in compile time, and what do calls cost that no allocator can remove?

**How.** In the tree `cg-a`, with `dump.patch` against `cg-base`. The instrumented back end writes each function's
allocation problem and what today's allocator did with it (`FORMAT.md`), and makes code that counts its blocks. A
simulator in Rust (`sim/`) reads both, allocates each function again under other rules, and counts what is executed:
loads from slots, stores, operands an instruction reads from a slot, and copies between registers. An operand read from
a slot counts as one, though it is no instruction of its own; where that matters it is said.

- *Workloads:* 48 programs of MLton's benchmark set (795G instructions; `output1` is left out, 212G alone), the 13
  kernels of the last roadmap's E7 at a small size, 17 programs of `tests/perf`, and the compiler compiling itself
  (27.5G instructions, a heap that begins at 1 GiB). All at -O1. Shares are of all instructions of a run, the runtime's
  among them; each program counts alike. *Loops* and *calls* are E1's two groups (20 and 28 programs).
- *Checks:* the port of today's allocator gives the real one's items, registers and slots in every function of the
  compiler (12,245 functions, 473,941 items, 0 differ) and of the MLton set (0 differ) [counted, `sim validate`]. Every
  allocation of the sets was checked: no two live values in one register, no register read that does not hold the value
  (0 failures; a simulator broken on purpose was caught on `boyer`). No row stores less than the bound.
- *Commands:* `scripts/tables.sh`, `boot.sh`, `boot2.sh`, `boot3.sh`, `time2.sh`, `time-sample.sh`, `parts.sh`; the
  figures below are `work/mlton/agg.txt`'s (`scripts/agg.py`) and those of `work/boot/`.

**Result: what today's allocation costs** [counted], per cent of a run's instructions:

| | mean | median | loops | calls | the compiler |
|---|---|---|---|---|---|
| loads from slots | 2.18 | 0.97 | 2.52 | 1.94 | 0.98 |
| stores into slots | 2.61 | 2.05 | 1.80 | 3.18 | 2.22 |
| operands read from slots | 1.60 | 1.16 | 1.39 | 1.74 | 1.43 |
| the base of the raw slots | 0.18 | 0.00 | 0.15 | 0.19 | 0.00 |
| moves at jumps | 2.07 | 0.85 | 3.85 | 0.80 | 0.51 |
| arguments, into and out of their registers | 0.38 | 0.05 | 0.13 | 0.56 | 0.52 |
| results, into and out of rax | 1.79 | 1.58 | 1.04 | 2.33 | 1.33 |
| the first operand copied (two-operand forms) | 1.47 | 0.46 | 2.72 | 0.57 | 0.10 |
| **together** | **12.28** | **10.99** | **13.61** | **11.32** | **7.09** |

Without the operands read from slots it is 10.7% and 5.7%: the last roadmap's 10.1% and 5.2%, counted another way. The
two-operand copies belong to selection, but most go where the scan can give both values one register.

**Result: what each feature takes away, one after another.** Points of a run's instructions, cumulative [counted]:

| | mean | geomean | median | loops | calls | the compiler |
|---|---|---|---|---|---|---|
| the values of a jump's moves joined before the scan | 1.82 | 1.87 | 0.76 | 3.23 | 0.82 | 0.43 |
| and hints: the register that saves most moves | 2.29 | 2.34 | 1.43 | 3.44 | 1.47 | 0.88 |
| and stores placed: at the definitions or before the calls | 3.39 | 3.44 | 2.65 | 4.54 | 2.56 | 1.50 |
| and reloads kept over joins | 3.64 | 3.74 | 2.72 | 4.55 | 2.99 | 1.59 |
| and what the frame holds already not stored again | 3.86 | 3.97 | 2.82 | 4.96 | 3.07 | 1.78 |
| and victims by weight (uses by loop depth, by length) | 4.07 | 4.18 | 2.94 | 5.26 | 3.21 | 1.81 |
| and ranges with holes | 4.48 | 4.62 | 3.05 | 5.65 | 3.64 | 2.15 |
| the same with registers without end | 4.90 | 5.06 | 3.09 | 5.89 | 4.20 | 2.50 |

The rows are `c.today`, `c.hints`, `c.sink.simple`, `k.joins.simple`, `k.home`, `k.home.weights`, `k.home.hw` and
`k.home.hw.many` of `sim features`. So 4.5 of 12.3 points go, 36%; in instructions alone 4.3 of 10.7. The most is
`tak`'s 29%, `ratio-regions` 16%, `tailfib` 13%, `imp-for` 12%, `mpuz` 11%. The kernels agree: 4.8 of 12.8.

- *Alone, most features do little.* Reloads kept over joins save 0.05 points alone, since what they save in loads they
  spend in moves; after hints and joining they save 0.25. Hints alone save 0.52, weights 0.29, stores placed 1.00.
- *Holes matter for moves, not for want of registers.* A value has one range today
  (`lib/native/backend/alloc.sml:419-440`), so a loop's variable and the value that replaces it always meet and the
  jump's move is never saved. Holes alone save 1.79 points, of which 1.68 are moves; joining the two values first
  saves 1.82 with today's scan as it is.
- *Stores.* Today each definition of a spilled value is stored at once (`alloc.sml:357-371`), also on ways that reach no
  call. The cheaper of two places for each value, at its definitions or before each call that some way to it has not
  stored, by a guess from loop depth, saves all but 0.06 points of what a minimum cut on the same guess saves.
- *Reloads put on the edges into a join or a loop* where that is cheaper by the guess (splitting around loops) lose 0.09
  on top of all this and 0.16 alone: the reloads they save come back as moves.
- *Constants* are made again at each use by selection already (`lib/native/backend/select.sml:460-463`), so there was
  nothing to rematerialise.
- *Cheaper hints:* the registers of what is placed already, without looking further, save 0.14 to 0.22 less.

**Result: want of registers.** With registers without end today's allocator would save 1.03 points in the mean and 0.00
in the median: 8 of the 48 programs have nine tenths of it (`barnes-hut` 10.0, `psdes-random` 9.2, `ratio-regions` 8.0,
`nucleic` 7.5, `fft` 4.9, `mpuz` 2.5, `fft-realarray` 2.3, `hamlet` 1.5) [counted]. The nine general registers are what
is short, but in `nucleic` the reals' thirteen too. After the features above 0.42 points are left. One general register
more is then worth 0.06 points and three 0.21; to today's allocator one is worth 0.27.

- *Splitting wherever registers want.* The spilling half of an SSA allocator (Braun and Hack, CC 2009), its next uses
  ending at a call, makes 4.13 points of loads, stores and slot operands where `k.home.hw` makes 4.27 (`sim spilling`).
  It is better by more than 0.3 in 8 programs (`barnes-hut` 4.2, `boyer` 1.3) and by 0.29 in the compiler, worse in 2
  (`mpuz` 3.8), and the register moves it causes are not counted. The better of the two in each program would save 0.25
  more than the linear scan.
- *regalloc2* 0.13.5, its backtracking allocator with splitting, on the same problems: 2.56 points under today's, where
  the linear scan with the features is 4.48 under; in instructions alone 1.69 and 4.33; on the compiler 0.73
  against 2.15. It joins moves as well as they do, but loads and stores more. Its fast allocator is 21 points worse than
  today's. What it refuses (66 allocations of the set's, 159 of the compiler's 24,490, both allocators together) counts
  as today's. It and the six crates it needs build with rustc 1.75 alone (`scripts/build-ra2.sh`), nothing stubbed,
  after two small changes (`regalloc2-rustc175.patch`: a method newer than that compiler, and where `Error` lives).

**Result: what the calls cost.** No register survives a call, and a collection may move what a value points to, so a
value live over a call is stored before it and loaded after it. The least of that is a minimum cut for each value, with
registers without end [counted]:

| | mean | median | loops | calls | the compiler |
|---|---|---|---|---|---|
| loads and stores the rule asks for | 3.62 | 3.21 | 3.15 | 3.96 | 2.92 |
| what `k.home.hw` makes, for comparison | 4.39 | 3.97 | 3.64 | 4.93 | 3.46 |
| raw values (reals, integers) free over every call | 2.14 | 2.04 | 1.56 | 2.55 | 2.30 |
| raw values free over calls whose clobbers are known | 3.21 | 3.01 | 2.33 | 3.83 | 2.62 |
| any value free over calls whose clobbers are known | 2.45 | 1.97 | 1.54 | 3.11 | 1.82 |
| saved by two registers a callee keeps, for integers | 0.41 | 0.03 | 0.81 | 0.13 | 0.09 |
| saved by five, for integers | 0.53 | 0.03 | 1.08 | 0.13 | 0.10 |
| saved by five, for any value (C's rule) | 1.20 | 0.42 | 1.67 | 0.87 | 0.50 |

With no rule at all 0.12 are left, the values that handlers read. A callee pays for a register it keeps with a store and
a load each time it runs, so C's rule saves a third of the cost and not all of it: in `fib` and `tak` every value is an
integer and kept registers save nothing, since each call pays again. A callee's known clobbers do not help a recursive
call.

**Result: the result register.** rax is never given to a value (`lib/native/backend/x64_machine.sml:4-6`), so a call's
result is moved out of it and a function's into it: 1.79 points, as much as the largest single feature above, and 1.56
are left after all of them. Of the calls' results (0.93) 0.22 are stored at once and 0.54 read by the next item alone;
of the returns (0.69) 0.46 were made by the item before (`sim rax`) [counted]. The dump does not say which items use rax
as scratch, so how much would go is not established.

**Result: slots.** Sharing slots among values that jumps join takes the compiler's frames from 6.1 slots a call to 2.8,
beside 2.2 of parameters [counted, `sim slots`]; it saves instructions only where it saves a copy.

**Result: compile time.** Today, compiling the compiler: 1,141M VM instructions of the native back end's 3,229M, 2,744
an operation of Low [counted, `RUNE_CG_PARTS=1`, `work/boot/parts.log`]:

| rewriting | liveness | the scan | sorting by start | ranges, last | across calls | ranges, first | hints |
|---|---|---|---|---|---|---|---|
| 39.0% | 14.7% | 13.0% | 10.1% | 8.3% | 5.4% | 5.2% | 4.0% |

There are 15,659 rounds for 12,248 functions, and the items are rewritten in each. The scan proper is an eighth, so what
a better scan costs is not what an allocation costs.

What each part costs in the simulator, in machine instructions for an item of the dump on `hamlet`'s 1,477 functions,
less the liveness every method begins with (`scripts/time-sample.sh`, `work/mlton/time-hamlet.tsv`) [counted]. The
simulator is Rust written to be read, so only the ratios are of use:

| | instructions an item | of today's | points it gains, after those above it |
|---|---|---|---|
| today's allocator | 8,000 | 1 | |
| the jumps' moves joined | 3,120 | 0.39 | 1.82 |
| hints by worth, of what is placed | 1,540 | 0.19 | 0.24 (0.47 where they look further: 1,780) |
| stores placed | 1,020 | 0.13 | 1.10 |
| the values split at calls, reloads kept over joins | 5,730 | 0.72 | 0.25 |
| what the frame holds not stored again | 15 | 0.00 | 0.22 |
| victims by weight | 40 | 0.01 | 0.21 |
| holes | 3,000 to 3,760 | 0.38 to 0.47 | 0.41 |
| the whole without holes; with them | 20,980; 23,980 | 2.6; 3.0 | |
| regalloc2: its splitting allocator; its fast one | 5,880; 1,580 | 0.74; 0.20 | |

On the compiler's functions regalloc2 takes 1.27 of today's (7,760 of 6,100, `work/boot/time2.tsv`). Of the whole's
instructions 60% allocate and copy items: they are made again by the split and by the join, and once more by the scan's
own rewriting. That is how the prototype is written and not what the passes need: what is live across a call is known
before the scan, so one rewriting could do for all three [inferred]. The last roadmap's budget for -O1 is 8,700 VM
instructions an operation of Low; the back end takes 7,762 in this run and took 8,039 at the last roadmap's close, so
660 to 940 are left at the pin, a quarter to a third of today's allocation. After E4's ten patches the stage takes 5,952
(E4, result 2) and about 2,750 are left, more than the whole of the allocation then (1,898).

**What broke.** No wrong code was found. Found while reading and measuring:

- `lib/native/backend/items.sml:49`: "a stable merge sort" is not stable: it deals its input out in turns, and the equal
  elements 1, 2, 3, 4 come out as 1, 3, 2, 4. Only the order of values that start together depends on it.
- `lib/native/backend/select.sml:2199-2205` and `:1795`: a parameter from the seventh on, and the closure, are in the
  frame already and get a second slot when they are spilled. Not storing them again is worth 0.22 points, 5.7 in
  `ratio-regions`.
- `lib/native/backend/alloc.sml:411-413` describes a variant that is not there.
- `lib/native/backend/select.sml:650`: an allocation's result is written before its operands are read, so `x :: acc`
  cannot take `acc`'s register: one move in each turn of such a loop, 0.4% of `DLXSimulator`.
- A block that nothing reaches after a tail call is allocated and emitted.
- The base of the raw slots is loaded from the VM again for each run of accesses to them
  (`lib/native/backend/emit.sml:164-167`): 2.9% of `nucleic`, 1.6% of `matrix-multiply`, 1.3% of `simple`. As a value of
  the allocation it would be loaded once between two calls [inferred].

**What it means.** For the allocator's decision (D25 of the last roadmap: linear scan now, an SSA scan with splitting as
the follow-on):

- *The evidence favours keeping the linear scan at every level,* with passes before it (join the jumps' moves; place the
  stores; split at the calls and keep reloads over joins; do not store what the frame holds) and two changes in it
  (hints by worth, victims by weight): 4.1 of the 12.3 points, and holes 0.4 more. Nothing tried is better on the whole
  set.
- *Joining, stores, hints and weights come first:* about 3.4 points for 0.7 of today's cost in the simulator. Reloads
  over joins and holes gain 0.7 for 1.1 of it.
- *Splitting pays at calls, not where registers want.* Splitting for want of registers is worth 0.1 to 0.25 points more,
  most of it in one program.
- *One allocator for -O1 and for -O2 and -O3*, with the split at calls, holes and the longer look in the hints as the
  switches of the higher levels if their cost asks for it. A second allocator is not worth its bugs for what is left.
- *The strongest argument against:* the passes cost 1.6 to 2 times today's allocation as the simulator has them, over
  any budget for -O1, while the median program gains 3 points of 11 and the compiler 2.2 of 7.1. regalloc2 shows that an
  allocator with splitting need cost no more than today's when it works on arrays and leaves the items alone. A single
  SSA scan with splitting (Wimmer and Franz) would do the splitting, the joining and the reloads in one walk; it was not
  built here, and only its spilling was measured.
- *Calls set the floor.* 3.6 points are the calling rule's, and only other calls remove them. Registers that callees
  keep for integers are worth 0.5 points in the mean and 1.1 in the loops; that belongs to the decision on calls. rax
  for results, up to 1.8 points, belongs to selection and is worth more.
- *The collector's masks change.* Today a spilled value's slot holds it wherever it lives (`alloc.sml:10-11`), and the
  masks are made from liveness (`alloc.sml:578-585`). With stores before calls a slot is stale until then. That is right
  at a call, where all is stored; at a point inside an item where a helper may collect
  (`lib/native/backend/emit.sml:225`) the mask must leave out what is not stored yet. A value that a handler reads must
  still be stored at its definition.
- *The check changes.* It trusts every slot at a handler's entry and holds one value for each place
  (`alloc.sml:636-644`). Joined values and shared slots need a set for each place, and the slots a mask names must be
  shown to hold what they should at each sync.

**What would have flipped it.** Want of registers above two or three points after the cheap features, or regalloc2
clearly under the improved scan. Neither happened. More inlining and more values in registers over loops would raise the
want of registers: `barnes-hut`, `nucleic` and `psdes-random` are such programs now. AArch64, with 19 general registers
(`lib/native/backend/a64_machine.sml:29`), wants them less [inferred].

**Not established.**

- Cycles: all is counted, nothing timed. A load forwarded from the store buffer costs more than a move.
- The cost in SML, and whether one rewriting of the items is enough: E7 builds it. On the compiler's functions the cost
  of the hints and of the whole was not measured again after a fault of the simulator's was mended.
- How much of the results' moves goes if rax may hold a value.
- The exact optimum. The minimum cuts bound the loads and stores without a limit on registers; no solver was run, since
  the best row's loads and stores are 0.8 points above that bound.
- The effect of stores placed later on the ranges: the simulator does not lengthen a range to its store. Want of
  registers is small enough that it should not matter [inferred].
- What later passes change: code motion and more unboxed values make other problems than these.

### E4. Where the native back end's compile time goes, and what can be won back

**Question.** `-O1` may spend 8,700 VM instructions of a tier-2 compiler per operation of Low (D24 of
`ir-and-optimization.md`), and spends most of it on emission and allocation. What can be won back, and by which change
of representation? **Settles:** the budget of each level; whether a new IR below Low can run at `-O1` or starts at
`-O2`; the data structures of the new back end.

**How.** In the tree `.worktrees/cg-t` at `f384075dac`; the repairs are `patches/p01.patch` to `p10.patch`, one each,
measured one after another. Main input: the compiler's own sources (`boot`: 12,223 functions, 415,208 operations of
Low, 18.8 MB of code); beside it raytrace, nucleic, mlyacc and hamlet. VM instructions and bytes by `runevm --count` and
`--pass-stats=count` (`cost.sh`); machine instructions by `perf stat -e instructions:u` of the native compiler with
`--native` less without, in a 3 GB heap (`mach.sh`); by function by callgrind on mlyacc (`cgdiff.py`). Every command is
in `README.md`.

**Result 1: the stage is not one hot spot.** At the pin it costs 7,545 VM instructions and 10,703 bytes an operation,
and 39,821 machine instructions [counted] (`raw/cost.base.boot.O1.err`, `raw/mach.txt`). The plan's 8,039 is M18's, on
older sources and an older compiler; M22b had 7,901 [read]. By phase, VM instructions an operation (`raw/subfix.txt`: a
clock in the code, its own cost taken off) [counted]:

| Part | Pin | After p10 | What it is |
|---|---:|---:|---|
| selection | 584 | 600 | |
| allocation: liveness, spills across calls | 556 | 375 | |
| allocation: ranges, order, hints, scan | 1,057 | 928 | |
| allocation: the rewrite | 954 | 595 | items copied with loads and stores put in |
| emission: item code and encoders | 968 | 813 | |
| emission: `safe` (sync, call, reload) | 1,158 | 752 | what a call that may collect needs around it |
| emission: slow paths | 477 | 293 | the code out of line, and its labels |
| emission: landings, masks, frame tables | 452 | 447 | |
| emission: positions, jumps, live registers | 359 | 219 | |
| emission: layout of a function, the copy | 457 | 395 | |
| layout of the image | 257 | 269 | |
| the rest (image written, checks) | 266 | 266 | |

- So the encoder and the items' closures are a quarter of emission; the tables and the calls into C around them are over
  half (54%). The closures, the brief's central question, are not where the time goes (result 3).
- Bytes: allocation 4,072 an operation, emission 5,245, the rest 1,386 [counted]. The collector is 12.8% of the stage's
  machine instructions on mlyacc [counted] (`raw/cgdiff.base.mlyacc.txt`); compiling hamlet with `--native` makes 280
  minor collections for 145 without [counted] (`raw/gc.base.hamlet.{on,off}.log`). Nurseries of 16 and 64 MB for 4 save
  4% and 7% of the instructions; no gain in cycles is established (`raw/nursery.tsv`) [counted; timed, load 36-38].
- The twenty largest functions are 40% of the stage and none is over 5.6% [counted] (same file, percent of the stage):

| Functions | Share | Why they cost what they do |
|---|---:|---|
| `promote`, `scan_object`, `minor_pass` | 10.9 | the collector copying what survives of 10.7 KB an operation |
| `OrdMapFn.balR`, `find` (twice), `insert`, `balL` | 9.9 | labels and helpers in balanced trees keyed by small numbers |
| `X64.emitMem`, `putInt4`, `X64Buffer.room` | 6.0 | a call for each byte put (`putInt4` divides), a check of room for each instruction |
| `__printf_buffer` | 2.0 | `Int.toString` for the keys of source places and the names of places |
| `RuneStringVectorFn.go` | 1.8 | the hash of the `.rbc`, a byte at a time (`native_image.sml:17-21`) |
| `allocate`, `memcpy`, `memset` | 4.3 | arrays: a new 4,096-byte buffer for every function (`x64_buffer.sml:36`) |
| `NativeItems.merge`, `split` | 3.0 | live ranges sorted twice (`alloc.sml:474`, `emit.sml:179`) |
| `NativeAlloc.spilledOrig` | 1.0 | asked for each operand of each round |
| `NativeEmitFn.envFor` | 1.0 | a record of some 25 closures made for every item (`emit.sml:194`) |

**Result 2: the repairs.** Each step on top of the one before [counted] (`raw/steps.txt`, `raw/mach.txt`; change of the
stage against the pin). p01 to p09 write the pin's `.rbc` and `.nat` byte for byte on `boot`, and on raytrace and mlyacc
also for AArch64, for Windows, and at `-O0` and `-O2` (`raw/targets.p09.txt`).

| Repair | VM | Bytes | Machine | Risk |
|---|---:|---:|---:|---|
| p01 source places as numbers, not strings | -2.0% | -1.9% | | none seen |
| p02 one environment a function | -2.5% | -13.9% | -12.4% | the closures share state: an item may not keep one |
| p03 encoders that write directly | -5.4% | -19.2% | -15.9% | a second encoder to keep in step with the first |
| p04 flat buffers, used again | -4.8% | -24.4% | -16.9% | state left over from the function before |
| p05 label arrays; unchanged items not copied | -9.7% | -28.7% | -19.9% | low |
| p06 liveness as rows of bits | -2.7% | -31.8% | -17.4% | slower as written: do not take alone |
| p07 the order shared, a register mask in the scan | -8.9% | -37.5% | -22.4% | low |
| p08 rows walked by their set bits | -16.0% | -37.7% | -25.5% | low |
| p09 the sync sequence a template with holes | -18.7% | -39.0% | not run | a template a machine |
| p10 order by buckets; no rewrite without a spill | -21.1% | -44.7% | -29.8% | changes the code: ties in the order |

- p10 with r1 (below) is -30.7% in machine instructions. p10 leaves 5,952 VM instructions, 5,921 bytes and 27,967
  machine instructions an operation. On the four programs the stage falls 19% to 28% in VM instructions
  (`raw/cost.p10.*.O1.err`) [counted]. Its code is 544 bytes shorter on `boot`.
- p10 was checked, since its bytes differ: the compiler that p10 made native writes the same `.nat` as p10 on the VM
  (`raw/self.p10.txt`); 67 of 76 test programs, compiled with the allocation checker and the verifier on, print their
  `.expected`; the other nine, which my script does not run as the suite does (no arguments, no VM options), print what
  the pin's print (`raw/expected.p10.txt`, `raw/valid.p10.txt`).
- **VM instructions mislead here.** p01 and p02 are 2.5% of them and 12.4% of the machine's: a VM instruction hides the
  runtime's C and the collector. p06 shows the reverse trap: bytes fell and the work grew, since each row was walked bit
  by bit.
- The rewrite is still the largest phase of allocation. A list of edits in place of new items would save less than it
  seems: of 846,747 items given to a rewrite, 374,963 change; it puts in 205,295 loads, stores and moves and turns
  186,485 operands to their slots [counted] (`raw/cnt.p10.boot.txt`).

**Result 3: items as data, and an expanded IR.** Every function of `boot` was made from Low into an SSA form in which
the runtime's sequences are spelled out, then walked (`work/e4_expand.sml`, `work/e4_slice.sml`;
`raw/e4.slice-p09.boot.count`) [counted]. *Explicit:* a slow path is a cold block and its join has a parameter:
1,620,561 operations, 3.90 for each of Low's. *Folded:* the slow path is a mark on the operation that may take it:
1,346,907, or 3.24, and 124,480 blocks for 348,506. VM instructions (and bytes) an operation of Low:

| Phase | Explicit, arrays | Explicit, lists | Folded, arrays | Folded, lists |
|---|---:|---:|---:|---:|
| made from Low | 304 (167) | 203 (448) | 214 (42) | 176 (347) |
| uses counted | 130 (10) | 83 (29) | 104 (0) | 67 (25) |
| value numbering | 218 (11) | 176 (420) | 174 (1) | 148 (338) |
| dead code, uses counted again | 208 (0) | 196 (257) | 165 (0) | 164 (196) |
| rebuilt with a change of each operation | 188 (99) | | 117 (0) | |
| encoded, registers given | 752 (184) | | 543 (56) | |

- So **one more pass over a folded IR costs 65 to 175 VM instructions an operation of Low**: 1% to 2% of today's stage.
- **Lists look cheaper and are not.** They take fewer VM instructions, but in machine instructions of the native
  compiler, the collector's among them, on hamlet (`raw/e4mach.slice-p09.tsv`, explicit form) [counted], arrays against
  lists are: made 1,079 against 1,680 an operation of Low, numbered 848 against 2,017, dead code 618 against 1,225; only
  the count of uses favours lists (413 against 330). In arrays, a pass over the folded form is 334 to 710: 1% to 2% of
  today's 39,821.
- **Closures against data**, on a slice of 335,935 items (whole-number arithmetic, compares, field reads, moves, calls):
  making them 121 against 104, three walks 97 against 71, emitting 219 against 214, and 82 for either to finish: data is
  9% cheaper in all [counted]; without finishing, and in machine instructions on hamlet, 24% (1,329 against 1,743).
  Either way they are a small part of the stage. What data buys is that a pass can read and change an item.
- Allocation is what an expanded IR would make dear, and it was not built. p10 spends 1,323 VM instructions on an item
  (788.2M over 595,860), against some 30 to 40 for one walk over one [counted].

**Result 4: what `-O1` could skip.** Cost is close to linear in size, 6,000 to 7,400 VM instructions an operation from 6
to 640 operations [counted] (`raw/funcs.p00.txt`).
- Small functions: under 6 operations 7.9% of the functions and 0.9% of the cost. One block: 14.4% and 4.8%. One block
  and no call: 8.6% and 1.5%. A cheaper path for them wins at most these figures.
- Large ones: 36 functions (0.3%) over 640 operations are 23.5% of the cost, at 10,436 an operation; nucleic's one large
  function has 86.6% of its operations at 12,193. There allocation costs about twice what it does in functions of 11 to
  80 operations, and emission half as much again.
- Cold ones: when the compiler compiled hamlet, 29.6% of its functions ran, with 35.5% of the cost; 99% of the run was
  in functions with 12.5% of it (`raw/hot.rune.hamlet.txt`). This is the one large saving, and it needs a profile or
  tier-up: nothing in Low says which functions are cold.

**What broke, and cheap wins that need no roadmap.**
- `lib/native/backend/items.sml:49` calls its sort stable. It is not: `split` deals the list out in turn, so three equal
  elements come back first, third, second (`repro/msort-stable.sml` prints `a1 a3 a2`) [counted]. Two of its eight calls
  order live ranges by their starts (`lib/native/backend/alloc.sml:474`, `emit.sml:179`), where equal keys occur; the
  others sort distinct keys, or what is only printed. So the code is right; only which of two equal ranges goes first is
  an accident.
- `runtime/prims.c:244-255`, and `runtime/prims.c:400-406` for 64 bits: `Int.toString` goes through `snprintf`, 4.4% of
  the stage on mlyacc [counted]. `patches/r1-int-to-string.patch` takes 4.5% off the stage and 1.2% off a compile
  without native code (`raw/mach.txt`), and a loop of `Int.toString` to half; its text is the same at the edges of both
  widths (`repro/int-to-string.sml`) [counted]. Every program gains, not the compiler alone. No suite was run with it.
- `lib/native/native_image.sml:17-21` hashes the `.rbc` a byte at a time through a fold: 1.8% of the stage on mlyacc
  [counted]. `runtime/register/jit/aot.c:262` computes the same, so both have to change together. Not tried.
- `lib/native/backend/emit.sml:24` looks a helper up in a list, and `lib/native/backend/emit.sml:350-359` reads a
  function's or a real's number, or a helper's name, back out of a string for every fix-up; p07 remembers both.
- At `-O0` the back end refuses a sum of two constants (`lib/native/backend/select.sml:1233`), which only Mid's passes
  fold: 2 functions of `boot`, 1,304 operations, are left to the bytecode. `fun f () = 40 + 2` shows it
  (`repro/int-add-constants.sml`); the program is still right [counted].
- `lib/native/backend/alloc.sml:411-413` describes a variant that is not there.

**What it means.**
- *Budgets* (D24's figure, and the levels of this roadmap). State each in VM instructions **and** in machine
  instructions of the native compiler, since the two disagree by up to a factor of five here (result 2).

  | Level | Pin: the stage, an operation | Share of the compile | After p10 | Proposed ceiling, VM | Machine |
  |---|---:|---:|---:|---:|---:|
  | `-O0` | 11,497 | 65% | 8,939 | 9,000 | |
  | `-O1`, until the new IR lands | 7,545 | 44% | 5,952 | 6,500 | 30,000 |
  | `-O1`, with it | | | | 8,700 | 40,000 |
  | `-O2` | 7,942 | 43% | 6,207 | 20,000 | |
  | `-O3` | not run | | | 60,000 | |

  The first columns are [counted] (`raw/cost.{base,p10}.boot.{O0,O1,O2}.err`), the ceilings [estimate]. `-O2` compiles
  `boot` in 1.20 times `-O1`'s VM instructions today, and the owner allows 4: the stage alone could take 50,700 an
  operation, so 20,000 (2.0 times in all) leaves half for Mid. At 60,000 the whole is 4.6 times, with `-O2`'s other
  passes, of the 16 allowed. Passes are cheap beside these figures; `-O1` is the level that binds.
- *`-O0` is not the cheap level it is meant to be.* Its stage costs 4,009M VM instructions where `-O1`'s costs 3,133M,
  since code that nothing has simplified is more code (23.3 MB against 18.8): emission is 7,598 an operation. The whole
  compile is 0.87 of `-O1`'s. Emitting less (a shared stub for each sequence instead of its fast path in line) would do
  more there than a cheaper allocator [inferred].
- *The new IR can run at `-O1`, folded, and only just.* Measured parts, VM instructions an operation of Low: made,
  numbered, dead code dropped and rebuilt, 670; selection 600, emission 2,945 and the rest 508 as p10 has them. With
  allocation as p10 does it, the sum is 6,622 if the items stay as many as today (1.44 for each of Low's operations),
  and 9,010 if every operation of the folded form becomes an item (3.24) [estimate]. The budget of 8,700 holds up to 3.0
  items an operation, or at 1,227 VM instructions an item for all 3.24. So the allocator's cost for an item, not the
  IR's, decides.
- *What the evidence favours:* one path for every level, in the folded form; `-O1` runs numbering and dead code and no
  other pass; the loop passes start at `-O2`; slow paths become blocks only where code is laid out.
- *The strongest argument against:* the repairs would be spent on the IR, and `-O1`'s compile would end where it is
  today instead of a fifth shorter. Starting the IR at `-O2` keeps that fifth, at the price of two back ends to check
  and keep in step.
- *Data structures:* operations in arrays of whole numbers (opcode, operands, immediate), used again for each function:
  what is allocated costs more than VM instructions show. Rows of bits only if walked by their set bits. Sequences of
  more than one instruction as encoded templates with holes. Labels and vregs index arrays, never trees. Slow paths
  shared by helper and register set: they are 477 of emission's 3,871 VM instructions an operation, and `safe` another
  1,158 (result 1). Copying items for a rewrite is worth replacing by edits only together with the rest (result 2).
- *Order:* p01 to p09 can land before any of this, p06 only together with p08; their bytes are the pin's, which is their
  test. p01 to p04 and p09 outlive a new back end; the allocator's (p05 to p08, p10) do not if it is rewritten.

**What would have flipped it.** Closures costing twice what data does: they cost a tenth to a quarter more. A pass over
the expanded IR costing over 500 VM instructions an operation: it costs 67 to 218. The repairs winning less than the
IR's 670: they win 1,593. None did.

**Not established.**
- What allocation costs over an expanded IR: no allocator was built on it. This is the figure the choice hangs on.
- Cycles. No difference here is claimed in time; the machine's load was 27 to 38 throughout.
- p01 and p09 in machine instructions by themselves.
- p10 on AArch64 and Windows, and any suite of the test runner, for every patch.
- Why M18's 8,039 became 7,545: the sources and the compiler both changed, and the two were not taken apart.
- The slices' machine instructions on `boot` (measured on hamlet), and those of the folded form's dead code and rebuild.

### E5. The checks and loops that algorithms remove

**Question.** What do algorithms one can really build remove, with SML's exceptions precise (`Subscript`, `Overflow`,
`Div`, `Chr` and the order of effects)? The oracle's bound is a mean of 4.6% of bytecode in checked accesses and of 4.4%
in loop invariants (medians 1.3 and 0.4) on the MLton set at `-O1`
(`docs/plans/performance/ir-and-optimization.md:6458-6620`) [counted there]; its simple prover proved none of the checks
on an induction index. **Settles:** which check and loop passes are planned, on which IR and from which level.

**How.** In the tree `.worktrees/cg-k` at `f384075dac`, prototype `e5-checks.patch` (never to land).
- *The prover* (`lib/compiler/backend/checks.sml` of the patch, a pass on Low after `gvn`) is ABCD's (Bodik, Gupta,
  Sarkar, PLDI 2000): on demand, it searches for a proof of `x <= y + c` between ints, lengths, 0 and the least and
  greatest int, over definitions, the branches and passed checks that dominate, and block parameters, by induction at a
  loop's head. An addition that did not raise is exact: that is what lets it chain through checked arithmetic.
- *Its steps, each a switch:* `dom` (definitions and dominating tests), `range` (block parameters), `ipa` (a function's
  parameters, where every call is known), `ver` with `sum` (a loop cloned on conditions tested once before it),
  `combine` (a run of blocks cloned on fewer conditions than it has checks); `interval` bounds a variable by numbers and
  lengths alone. No check is moved: where a condition fails the code as it was runs, and raises where it did.
- *A check* is an access's index test, an overflow test, a divisor's, a `chr`'s, or a comparison one side of which does
  nothing but raise, as `Array2` writes its own (`lib/basis/array2.sml:35-37`): the tables' "tests".
- *Verified.* A check removed becomes a twin of its primitive. In a counting run the twin makes the check and ends the
  program where it would have failed; native code leaves it out. A run counts when its output, messages, exit code,
  bytes and objects allocated are the stock compiler's. A prover made wrong by one on purpose was caught in every mode
  (`raw/log/06-control.log`). No check removed would have failed in any run: the MLton set, `tests/perf`, E7's kernels,
  the compiler, three examples of the libraries, and 352 programs of `tests/lang` (33.0 of their 54.8 million checks
  removed; four differ, by a program's own path or environment in a string, or as native code does with no pass)
  [counted, `raw/log/25-lang*.log`].
- *Programs:* E1's split of the MLton set (`results/E1/groups.tsv`): 17 whose time goes in loops, 22 whose time goes in
  calls.

**Against the oracle.** Over the 46 programs of the MLton set at `-O2`, accesses are 4.26% of the bytecodes, where the
oracle has 4.6% at `-O1`, and all steps together remove 2.53 points of it (59%); overflow tests, which the oracle did
not count, are 7.22%, and 3.76 points go (52%); tests that only raise are 1.27%, and 0.49 go (`raw/table-all46-O2.txt`)
[counted]. The gain is in loops: 6.62 of 8.78 points of accesses in the 17 loop programs, below.

**What the loops look like** (`-O2`, the 17 loop programs; `agg.py loops`) [counted]. Natural loops with a counter are
what there is: of the rounds, as a mean over the programs, 59.9% count up to a value that does not change in the
loop, 12.6% down to a constant, 5.9% up to a constant; 8.9% walk a list, 6.9% step by a variable, 5.8% end on another
comparison or a tag. **0.1% count up to a length**: the bound is a parameter, and that it is a length, or below one, is
known to the caller alone. A loop up to a parameter runs 62 rounds an entry, one down to a constant 46, a list walk 1.9.
Over all 46 programs list walks lead: 37.0% of the rounds, against 25.2% up to an invariant and 15.9% down to a
constant. All loops cloned were the whole of their function. What stood in the way of the oracle's prover, in the
hottest loops [read, dumps of Low]:
- `tensor` counts a number of trips down to 0 and steps its indices up beside it, all of them parameters. The two
  counters' sum stays what it was, so `0 <= start`, `0 <= trips` and `start + trips <= length`, tested once, prove every
  access (`sum`).
- `fft-realarray`'s `loop_i0` steps by a parameter and accesses two arrays at `i`, `i+k`, `i+2k` and `i+3k`. Of its 16
  checks 8 repeat an earlier one; the lower bounds need conditions before the loop; the upper ones hold by the
  algorithm's arithmetic, which no such prover sees: they are left, or combined within the round.
- `matrix-multiply` calls `Array2.sub` twice a round, since it is over the inliner's 16 nodes at `-O2`
  (`lib/compiler/settings.sml:107`), and no loop sees its tests. In line (`--inline-size=40`) its tests and overflow
  tests all go; the access to `i * cols + j` stays, since that `rows * cols` is the length is known to `Array2` alone.

**Checks removed** (shares of all bytecodes, the oracle's measure; mean of the 17 loop programs, `-O2`;
`raw/table-oracle-O2.txt`) [counted, each run a verification]:

| Steps | accesses, of 8.78 | overflow tests, of 13.16 | tests, of 3.40 | all checks, mean share |
|---|---|---|---|---|
| `dom` | 1.06 | 4.66 | 0.18 | 22.6% |
| + `range` | 1.06 | 4.66 | 0.18 | 22.6% |
| + `ipa` | 4.91 | 7.51 | 1.19 | 53.3% |
| `dom range` + `ver sum` | 5.64 | 6.55 | 0.72 | 44.6% |
| + `combine` | 5.79 | 6.55 | 0.72 | 45.1% |
| all | 6.62 | 8.11 | 1.31 | 60.6% |

- *Dominating tests* do most for overflow tests: a counter below anything is below the greatest int. *Induction inside a
  function* (`range` alone) adds nothing in any of the 17: a loop's first values are its function's parameters, of which
  it knows nothing.
- *The calls* (`ipa`) know them: accesses removed go from 1.06 to 4.91 points.
- *Cloning a loop* gets as far without the calls, and both together remove 75% of the accesses and 62% of the overflow
  tests. The fast copies were entered 5,624,978 times, the slow ones 1,672 times.
- *Combining* the checks of a round gains in one program of 17 (`fft-realarray`, 19.8 to 22.4 points of 25.4).
- *What stays* is overflow tests on sums and products of values nothing bounds (`!sum + j`: half of `mandelbrot`'s and
  most of `peek`'s), and accesses whose index is data (`ratio-regions`, `simple`). No loop pass reaches those.
- At `-O1` (inline size 12) the same steps remove 5.16 of 8.18 points of accesses and 6.46 of 12.28 of overflow tests,
  `dom` alone 1.03 and 4.36 (`raw/table-oracle-O1.txt`).

**Native instructions** (`instructions:u` against the same compiler without the pass, `-O2`; `raw/native.tsv`)
[counted]:

| Program | `dom` | `dom range ipa` | `dom range ver sum combine` | all | code, `dom` | code, `ipa` | code, all |
|---|---|---|---|---|---|---|---|
| `vector-rev` | -5.6% | -41.9% | -27.9% | -41.9% | -15.0% | -27.0% | -27.0% |
| `tensor` | -10.9% | -14.9% | -37.3% | -37.4% | -2.1% | -2.8% | +6.0% |
| `zern` | -6.4% | -20.3% | -29.9% | -33.2% | -6.3% | -11.2% | -2.3% |
| `string-concat` | -9.0% | -31.5% | -31.5% | -31.5% | -3.9% | -8.3% | -8.3% |
| `fft-realarray` | -16.8% | -19.8% | -29.4% | -29.8% | -5.1% | -9.0% | +12.9% |
| `mpuz` | -0.3% | -17.0% | -2.8% | -17.0% | -0.8% | -7.6% | -7.6% |
| `tailfib` | 0.0% | -12.8% | 0.0% | -12.8% | 0.0% | -4.6% | -4.6% |
| `matrix-multiply` | 0.0% | -8.0% | 0.0% | -8.0% | -2.9% | -16.3% | -16.3% |
| 17 loop programs, geometric mean | **-4.82%** | **-14.40%** | **-13.74%** | **-17.44%** | -5.02% | -9.13% | -6.80% |
| 22 call programs, geometric mean | | | | **-0.35%** | | | -1.84% |
| 15 of `tests/perf`, geometric mean | | | | **-2.09%** | | | -2.63% |

- The gain is several times the share of bytecodes: an `array_sub` is six instructions with its untagging, length load,
  compare and branch and one without them, a `reals_sub` nine and two (`lib/native/backend/select.sml:747`,
  `lib/native/native_sequences.sml:109-114`).
- *Time:* the least user cycles of five runs in turn, all steps against none: `tensor` -28.4%, `vector-rev` -26.1%,
  `zern` -23.1%, `matrix-multiply` in line -21.6%; `string-concat` -19.7% and `fft-realarray` -12.1%, both under the 20%
  E0 takes for established; `dom` alone between +4.7% and -12.0%, not established either (`raw/cycles.tsv`; runs of one
  program differ by 2% to 13%) [timed, load 20 to 27]. That is about two thirds of the instructions' gain, since what
  goes is mostly branches that were predicted.
- *The compiler* (compiling `mlyacc.sml`, `raw/self/`): 15.1 million checks executed, of which all steps remove 35.6%
  (48.0% of the overflow tests, 31.0% of the accesses, 16.9% of the divisors'); 70.6% of its loops' rounds walk lists.
  Natively -0.36% with the intervals alone and -0.24% with all of it, code -1.9% and -1.4% [counted].
- *Three examples of the libraries* (compiled whole at `-O2`, `raw/log/24-lib.log`, `raw/log/28-lib.log`): of 46.5
  million checks `tensor/svd_pca_compression` loses 12.2 million by `dom` and 15.5 million by all steps,
  `fft/nufft_mri_recon` 23.3 and 48.6 of 76.3 million, `sparse/circuit_klu_btf_lu` 0.10 and 0.25 of 0.35 million
  [counted].
- *At `-O1`* the loop programs gain 4.53% from the intervals and 13.28% from all steps, code -4.67% and -5.39%
  [counted].
- With `Array2` in line `matrix-multiply` executes 36.9% fewer (11,174.9 M to 7,050.6 M); in line without the pass 21.2%
  fewer than at the default size. The inliner's size and the check pass have to be chosen together.
- *Code growth:* cloning alone adds 6.3% to the loop programs' code, and with the calls known the pass makes it smaller:
  a check gone takes its slow path with it, and fewer loops need a clone.
- The slow copy as a function of its own, tail-called where a condition fails, or beside the fast one in the same
  function: the same instructions to six digits (`raw/log/zx-form.log`).

**Intervals or the inequality graph?** Intervals, and one relation for the counters of loops. A variable's least and
greatest value and the lengths it is at most, kept while walking the dominators, prove what the graph's `dom` proves but
for a handful of checks in seven dumps (products, and one variable below another), and the native gain is the
same: -4.80% against -4.82%, code -4.96% against -5.02% [counted]. The pass (`lib/compiler/backend/bounds.sml` of the
patch) is 273 lines with its own dominators, has no search and no budget, and costs half or less (below). It needs two
things that a textbook interval analysis lacks: a set of symbolic upper bounds rather than one, and a root and an offset
for `i + k`, so that a test of `i + 1` says something of `i`. For the parameters of functions and the conditions of
clones the graph's own rules were held to what intervals know (`interval`; `raw/table-interval-O2.txt`) [counted]:

| `dom range ipa ver` | accesses, of 8.78 | overflow tests, of 13.16 | tests, of 3.40 |
|---|---|---|---|
| as intervals | 5.16 | 7.44 | 1.02 |
| as the graph | 5.98 | 7.99 | 1.31 |
| the graph with `sum` and `combine` | 6.62 | 8.11 | 1.31 |

So 86% of the accesses and 93% of the overflow tests. The rest is in four programs (`mpuz`, `vector-rev`,
`fft-realarray`, `matrix-multiply`), mostly loops that end where the counter *equals* a variable: that it is at most
that variable is a relation between two, which an interval cannot hold. A loop's counter and its bound are recognised
anyhow for the clone; that one relation, and the sum of two counters that go opposite ways (`tensor`: 10.73 to 19.02
points of accesses), are worth a rule each. The rest of the graph is not.

**Compile cost** (VM instructions an operation of Low, the pass compiled at `-O1`, on dumps made at `-O2`;
`raw/cost-quick.txt`, `raw/cost.txt`; the native stage is 7,545 at the pin) [counted]:

| Program (operations) | intervals, one walk | graph, `dom` | graph, `dom range ipa` | + `ver sum` | + `combine` |
|---|---|---|---|---|---|
| `hamlet` (53,565) | 204 | 424 | 890 | 919 | 1,372 |
| `mlyacc` (20,905) | 198 | 365 | 520 | 611 | 1,505 |
| `tensor` (3,051) | 223 | 445 | 1,314 | 1,958 | 9,230 |
| `fft-realarray` (611) | 290 | 1,208 | 4,864 | 7,322 | 37,129 |

The graph's search is what grows: 14 to 30 questions of `fft-realarray` run out of their 200 steps. `combine` asks again
of every run of blocks and costs more than all the rest for the gain of one program.

**Hoisting.** Little is left for it, and natively nothing. At `-O2` the 17 loop programs repeat, each round, as shares
of all bytecodes (`agg.py again`) [counted]: length loads *inside* accesses 6.74%; operations that are free to
move 1.27%, of which half are constants, which native code has as immediates; operations that may raise 1.16%; reads of
refs and arrays the loop also writes 0.95%; fields read under a test 0.20%. Today's `hoist` changes the native
instructions of 20 programs by **-0.07%** (geometric mean; at most -0.5%, `peek`; code +0.14%)
(`raw/native-rbc-sizes.tsv`) [counted]. So what keeps it off is not register pressure but that the values worth hoisting
are not there to hoist:
- *the length load* is hidden in the access. Where the check goes the load goes with it; where it stays the compare
  reads the length from memory, and hoisting saves one load and costs a register;
- *what may raise* cannot move, but in a loop's fast copy it no longer raises, and then can;
- *what the loop writes* needs memory dependence (E6), not hoisting.

**What broke.**
- Removing 87% of the inlined `matrix-multiply`'s checks first made it execute 2.3% *more* instructions: a test become a
  jump left its comparison behind, and an unfused comparison is five instructions. **A check pass needs dead-code
  elimination after it.** My first guess, that two loops in a function make the allocator spill, was wrong: the slow
  copy as a function of its own changed nothing.
- `ipa` and `ver` in one search spent each other's budget, so that adding `ipa` lost checks; two searches in turn mended
  it.
- Counters inserted for measuring made runs too large to clone: what is cloned must not count them.

**What Low cannot say, and the new IR must** (each met in the prototype):
1. *A check apart from what it guards.* An access is one primitive, so a proof had to become a second primitive: 18
   twins, in the descriptions, two VMs and the selector. The IR needs a check that yields a proof value, which the
   access takes: then removal is replacing the proof, dead code takes the length load and the untagging, and nothing can
   float above its proof.
2. *Overflow as a wrapping operation and a pure predicate* (D2), for the same reason: 13.2% of the loop programs'
   bytecodes test for it, and 8.1 points of that go.
3. *Loops*: a loop tree, a place before the loop, and invariants that are not parameters. In Low only the head's
   parameters may live across a jump back (`lib/compiler/backend/gvn.sml:37-38`), so the pass finds again that each jump
   back passes a value on unchanged.
4. *Blocks that only raise*, marked: the pass looks three blocks ahead for a `raise` to know a test for a check.
5. *Facts on parameters and results*, kept with the function and carried across units: `ipa` needs every call
   (`Pass.whole`), so with `--units` an exported function has none.
6. *Invariants of a representation*: that `rows * cols` is `data`'s length in `Array2`. An assumption the library states
   where it makes the record would remove the last check of the inlined `matrix-multiply`'s loop, 6.05% of its
   bytecodes.
7. *Alias classes*, for the 0.95% of reads the loop's own writes seem to touch.

**What it means.** For the check and loop passes of the new IR, in the order of gain for the money:

| Pass | IR and level | Gain, 17 loop programs | Lines (estimate) | Needs |
|---|---|---|---|---|
| Bounds from dominating tests, as intervals of numbers and lengths, in the walk that numbers values | the optimiser's SSA, `-O1` | -4.8% instructions, -5.0% code (at `-O1` -4.5%, -4.7%) | 270 | checks and overflow as predicates (1, 2), blocks that raise (4), dead code after |
| The same through the parameters of functions whose every call is known | `-O2` | with the first, -14.4%, code -9.1% | 100 more | facts on functions (5) |
| Cloning a loop on conditions tested once before it | `-O2` | with both above -17.4%, code -6.8%; without the calls -13.7%, code +6.3% | 350 more | loop tree (3) |
| Combining the checks of a round | not planned | one program of 17 | 60 | |
| A hoisting pass of its own | not planned | -0.07% | 0 | what is pure and what a clone made pure moves with the loop tree |

- The order matters: the calls come before the clones. They reach most of what a clone reaches with no code added, and
  they leave fewer loops to clone. Where a unit cannot see the calls (`--units`), the clone is what remains.
- `-O1` keeps numbering and dead code alone (D1); the first row is an addition to the numbering's walk, not a pass of
  its own.
- The gain is all in programs whose time goes in loops over arrays: on the others it is 0.35%. The compiler is one of
  the others.
- *Strongest argument against:* the gain is in loops over arrays, which the compiler, `hamlet` and most programs hardly
  have; and a third of it is lost between instructions and cycles. The first row costs 2.7% of the native stage and 1.2%
  of a compile (200 of 7,545 and of 17,095 a Low operation) and gives the compiler 0.36% back, with 2% to 5% less code
  to select and allocate: it is worth its place for the loops of others, not for the compiler's own speed.

**What would have flipped it.** Loops without recognisable counters: they have them. Conditions that fail: 1,672 entries
of 5.6 million went the slow way. Code growth past the gain: with the calls known the code shrinks. An inequality graph
that proves much more than intervals: none more by dominating tests, 0.82 of 5.98 points of accesses with calls and
clones.

**Not established.**
- Time on a quiet machine: the cycles above were taken beside other work on the machine, and differences under 20% are
  not to be relied on.
- The gain of the calls' facts under `--units`: every program here was compiled whole.
- Intervals for parameters and clones as a pass of their own: what they would prove was found by holding the graph to
  their rules, not by building them, so the 100 and 350 lines are estimates; so is their compile cost.
- Machines other than x86-64. On AArch64 an overflow test and an access's check cost other numbers of instructions.
- Merging several overflow tests of a round into one, or doing sums in a wider word and testing once: not built. What is
  left after the passes are sums of values nothing bounds, one or two a round, each of whose raises has to come at its
  own operation.
- Nested loops: only innermost loops were cloned, and no loop was unrolled or peeled.

### E6. The IR below `Low`: is there one, and what is it?

**Question.** Three designs: no new IR (A); `Low` with a second, opened set of operations for the native back end (B); a
separate IR with machine types, effects and passes of its own (C). Which one, on evidence? **Settles:** the central
decision, and with it D1, one path at every level. E8 set the bar: with E7's allocator, today's `Low` has some 93% of
LLVM's gain, so B or C must show what A cannot do.

**How.** In the tree `.worktrees/cg-t`: the pin with E4's ten patches (p10), E8's step 5 and two mends of its step 6,
E7's allocator, E5's prover and twins. So A is all that E5, E7 and E8 have made, in one compiler, with the datatype's
fact at constructor tests; `Aq` is A with E5's quick checks on. B and C are a step more, just before the selection; `Bq`
is B with the same checks.
- *B* (`opened.sml`, 1,060 lines) rewrites a function's `Low`. The blocks, variables, printer and selector are the same.
  New are primitives (`r.*` on 64 bits, `f.dec` and `f.enc`, `o.len`, `o.chk.P`, `o.get*`, `o.set*`) and two
  representations, `raw` and `bits`. Calls, allocation and constructor tests stay as they are. Three passes follow:
  value numbering along the dominators, with reads by alias class and the checks among it; motion out of loops; dead
  code, which also puts an address's constant in its access.
- *C* (`folded.sml`, 401 lines) puts the same opened function in arrays of whole numbers, runs the same passes there,
  and gives `Low` back to the same selector. It is a slice: it opens in B's form first, and has no lint and no printer
  of its own.
- *On paper first:* `paper.md` has three functions in each design.
- *Programs, checks and groups* are E1's and E8's. Ratios are of instructions over p10's, net of start-up, at `-O2`
  unless another level is named [counted, `results.tsv`, by `results/E6/scripts/table6.py`; `tables/`].

**Result 1: B is 3.2 points beyond A on the MLton set, and nearly all of it is in loops.** LLVM is over the 47 programs
that it compiled; there A is 0.835, B 0.801 and `Bq` 0.791:

| | n | Geo. mean | Median | Loops | Calls | Code |
|---|---:|---:|---:|---:|---:|---:|
| *MLton set:* A | 49 | 0.839 | 0.854 | 0.793 | 0.871 | 0.967 |
| B | 49 | 0.806 | 0.832 | 0.727 | 0.866 | 0.939 |
| A with E5's checks | 49 | 0.829 | 0.841 | 0.773 | 0.870 | 0.942 |
| B with E5's checks | 49 | 0.796 | 0.823 | 0.706 | 0.864 | 0.918 |
| LLVM, `opt -O2` and `llc -O2` | 47 | 0.849 | 0.882 | 0.788 | 0.892 | |
| *Kernels:* A | 12 | 0.837 | 0.856 | 0.846 | 0.827 | 0.977 |
| B; C is the same | 12 | 0.797 | 0.831 | 0.774 | 0.820 | 0.946 |
| LLVM | 12 | 0.845 | 0.872 | 0.798 | 0.896 | |
| *`tests/perf`:* A | 15 | 0.873 | 0.893 | 0.875 | 0.870 | 0.939 |
| B | 15 | 0.858 | 0.859 | 0.851 | 0.872 | 0.909 |
| LLVM | 15 | 0.812 | 0.814 | 0.763 | 0.920 | |
| *The compiler compiling itself* (`raw/self.tsv`): A | 1 | 0.911 | | | | 0.976 |
| B | 1 | 0.910 | | | | 0.959 |

- *A few programs have it.* 11 of the 49 gain 5% or more over A, ten of them loops; 32 move by less than 2%. Four are
  worse by over 0.2%, fft most (0.781 to 0.790) [counted].
- *At `-O1` it is worth as much:* A 0.843, B 0.815 over 49 programs; loops 0.796 and 0.743, calls 0.877 and 0.869
  [counted, `tables/mlton.O1.txt`].
- *It adds to E5's checks* and does not overlap with them: 3.3 points with them, 3.2 without.
- *The compiler gains nothing:* 0.1%. Symbolic code hides nothing twice within a function, as `paper.md` found for
  knuth-bendix.
- *A is at LLVM's count or below it* in 30 of 47 programs, B in 36.

**Result 2: three of the five programs that E8 left behind are now level with LLVM or past it; the other two are not an
IR's to mend.**

| | A | B | B with E5 | LLVM | What does it |
|---|---:|---:|---:|---:|---|
| psdes-random | 0.754 | 0.501 | 0.501 | 0.556 | words raw through the row and round the loop; constants moved out |
| mpuz | 0.718 | 0.658 | 0.656 | 0.662 | lengths moved out of the loops, indices kept without a tag |
| vector64-concat | 0.879 | 0.727 | 0.666 | 0.788 | 64-bit words raw from load to store; lengths out |
| nucleic | 0.840 | 0.821 | 0.821 | 0.722 | LLVM's lead is there with no optimiser (`llc` alone 0.736); without its register coalescer it is 0.905 |
| real_nbody (kernel) | 0.830 | 0.830 | 0.830 | 0.569 | LLVM packs pairs of reals (E1: SLP is worth 1.26 here); ours has 10 copies for two-address `sse2` in a turn of 31 |

**Result 3: which step brings it, and what it makes needless of E8's.** Over 18 programs, fourteen that B or the facts
touch and four of symbols [counted, `tables/mlton.O2.sub.txt`]:

| Cumulative | Geo. mean | | What is left out | A | B |
|---|---:|---|---|---:|---:|
| A | 0.800 | | nothing | 0.800 | 0.732 |
| opened, no pass | 0.794 | | E8's `facts` | 0.824 | 0.737 |
| numbering | 0.782 | | `seq` | 0.884 | 0.736 |
| reads by alias class | 0.772 | | `bits` | 0.808 | 0.735 |
| motion out of loops | 0.737 | | `facts`, `seq` and `bits` | 0.900 | 0.745 |
| constants in addresses | 0.732 | | `fold` | 0.806 | 0.740 |

- *Motion is half of it,* 3.5 of 6.9 points: a length, a constant, a decode at the loop's edge. The pin's own `hoist`
  cannot, since in `Low` they are no operations. E5 found that hoisting whole operations brings 0.07% (D5); that stands,
  and this is another thing.
- *Forms for block parameters are needed:* without them B is at 0.782, and mandelbrot is worse than p10. A real then
  goes round a loop as a value, encoded and decoded at each turn.
- *The parts do not stand alone:* reals opened without the accesses are at 0.885, worse than A.
- *B makes E8's `facts`, `seq` and `bits` nearly needless.* A loses 9.9 points without the three; B loses 1.4, and is
  then still 5.5 points ahead of A with them. `fold` stays: a load made by its reader is a matter of selection.

**Result 4: what it costs.** VM instructions of the native stage for an operation of `Low`, the compiler as input
[counted, `raw/cost.*`, by `results/E6/scripts/cost6.sh`]; the budget is 8,700 (D25):

| | Open and passes | Select | Allocate | Emit | Rest | All | Code, MB |
|---|---:|---:|---:|---:|---:|---:|---:|
| `-O1`: p10 | | 748 | 1,931 | 3,195 | 530 | 6,404 | 20.02 |
| A | | 1,357 | 1,572 | 3,488 | 529 | 6,945 | 19.52 |
| B | 991 | 1,513 | 1,576 | 3,458 | 528 | 8,065 | 19.24 |
| C | 1,164 | 1,511 | 1,576 | 3,458 | 528 | 8,237 | 19.24 |
| `-O2`: p10 | | 757 | 2,246 | 3,171 | 477 | 6,652 | 21.98 |
| A | | 1,395 | 1,641 | 3,475 | 476 | 6,987 | 21.44 |
| B | 1,007 | 1,550 | 1,645 | 3,440 | 476 | 8,118 | 21.09 |
| C | 1,214 | 1,549 | 1,645 | 3,440 | 476 | 8,324 | 21.09 |

- *B adds 16% to the native stage* at either level, 6 to 7% to the whole compile, and stays inside the budget. Of the
  1,355 an opened operation costs, opening is 421, numbering 480, motion 149, dead code 145 and the parameters that
  never change 160.
- *In machine instructions:* the experiment's compiler, itself compiled natively, takes 26,434 an operation for A's
  stage at `-O2`, 31,205 for B's and 31,188 for C's; at `-O1` 26,437, 31,215 and 31,133 [counted, `raw/mach.tsv`]. That
  is 18% more for the stage and 5 to 6% for the whole compile.
- *C's passes are a fifth cheaper than B's* (628 against 774 VM instructions an opened operation), and its two
  conversions cost 425, more than it saves: 2.5% more for the stage in VM instructions, and the same as B in machine
  instructions. If the selector read C's arrays and the opening wrote them, C would be some 110 an operation cheaper
  than B, or 1.4% of the stage [estimate].
- *What C might still win:* the opening itself (421), which allocates lists; nothing here measures it. And it could open
  what B leaves closed, the limit's test and the loads of the VM's tables: 0.6% of the instructions at the most (E2).

**Result 5: what the lints see.** Eighteen faults put into B on purpose (`RUNE_E6=all,mutK`), each over 15 programs at
`--lint=2` [counted, `raw/mutants.txt`, by `results/E6/scripts/mutants.py`]. B's lint asks for the kind of each operand,
for definitions before uses, for the low bit of what is called a value or an even number, and that each access stands
behind a check of the same object and the same number.

| Fault | Who sees it |
|---|---|
| A form taken for another (two); a real's arithmetic on a value; a load's index in the wrong form; a jump that gives the wrong form (five faults) | the lint, in 17 of the 17 cases where the code changed |
| A wrong dominator tree; a check shared by the wrong index; an access moved without its check; checks dropped as unread (four) | the lint, in 25 of 26 |
| Bits where the collector looks, or not marked for the allocator (two) | E7's check of the allocation and one test in the selector, in 22 of 22 |
| An overflow not tested; a constant one too large; a store that ends no knowledge; a ref's read moved out of a loop that writes it; the wrong sign (five) | only a run, in 8 of 29 |
| A word with a loose low bit; a call that ends no knowledge (two) | not exercised by these programs |

- *E8's two bugs.* `via` no lint of B or C would have seen: it is below any IR, and needs `rax` given out by the
  allocator (D11). `fold` is still the selector's in B, so neither. If loads were folded by a pass over opened
  operations, a lint of what a handler reads would see it.
- *A lint does not see a wrong number.* My own worst fault was such a one: a negative `Int64.int` out of a list was
  taken for a word, and `Int64.toInt` raised `Overflow`. No lint, no program of the MLton set and none of `tests/lang`
  showed it; I found it by reading the code of `peek`. It needs an interpreter to compare with, or random programs
  (E14).

**Result 6: lines.** [counted, but for the last column]

| | Lines | It would let us delete, if every level opens |
|---|---|---|
| A | none | |
| B | 1,060 in `opened.sml`: opening 432, numbering 149, motion 98, dead code 41, lints 150, graph, tables, reports and switches 190; 185 in the selector; some 120 for registers that hold no value, in the allocator, its check and the emitter | at most 350 of closed forms in the selector, 150 of `facts`, 100 for E5's twins [estimate] |
| C | 401, and the opening again in its own form; a lint, a printer, a reader of its own in the selector (some 1,500 closed and opened forms to port) [estimate] | the same |

- *E5's 18 twins go.* A proved check is an `o.chk` that is not made. For the lint a token `o.ok.P` stands in its place;
  it is dropped before selection. The twins' rows in `src/isa/prims.sml`, the C functions and the counting run are then
  a test's matter.
- *Run at `-O2` alone, B deletes nothing,* since the levels below still need the closed forms and `facts`. B is then an
  addition of some 1,350 lines.

**Result 7: where the sequences come from.** The opened form is written in SML, not generated from `masm.c`. Offsets,
shifts and kinds are already generated (`native_layout.sml`), and whole sequences are (`native_sequences.sml`), so one
layout fact is written by hand: a number's word is 2x + 1. Generating the opened form would need `masm.c`'s machine code
read back into operations. The check is cheap instead: `tests/opt/prims.sml` with the opening on, off and without
passes, at two levels, prints the same 5,498 lines (`results/E6/scripts/prims.sh`). But that program lacks every
conversion out of a 64-bit number, which is where my fault was.

**Correctness.** B on the MLton set, the kernels and `tests/perf`: every program passed E1's check, but for zern, whose
bytes differ from `runevm`'s with p10 too. On `tests/lang` at `-O1` and at `-O2`, with every lint on, 417 of 434
programs do what `runevm` does, 133 of them under `--gc-stress 3` too; ten are skipped, and the seven that are not right
are the seven of E8 with every step off [counted, `raw/lang.O*.B.txt`]. One of the 417 the proof lint first refused,
wrongly: its constant index was past what the lint counted with. That was mended and the program run alone. B and C
leave the same text on nine dumps (`results/E6/scripts/same.sh`) and native code of the same size for the compiler (its
contents were not compared). For AArch64 the 13 kernels compile as A and as B and pass E7's check and the verifier
(`raw/a64.txt`). Of 3,594 overflow tests that B has on raw numbers in the MLton set, each is read from the flags of its
own operation, since the two are one primitive (`r.addo`) [counted, `raw/selected.o2.txt`]. The addition stays in place
(D5), and nothing has to be undone: the slow way raises, and needs no operand.

**What broke**
- *E7's allocator with E8's `join`:* mlyacc and raytrace were refused by E7's check. A parameter that lives in its slot
  had a second definition, a constant that `join` makes at a jump, and the allocator stored only the first. Mended in
  `regalloc.sml` (`isHome`, `storesDef`): every definition but the parameter's own is stored. E7's and E8's trees need
  it too.
- *E7's check did not know registers that hold no value;* it does now: "holds bits, is kept as a value" is one of its
  messages.
- *`commute` with E7's allocator* costs real_nbody four instructions a turn (0.830 for 0.757): `commute` asks for an
  early result where a real's first operand lives on, and the allocator then finds no register to share.
- *The verifier refuses fxp's code* at lint level 2, in A as in B: a table without its case ("item 3 without its case at
  offset 1882"). The program runs right. The table is one that E8's layout leaves with a case that is never taken
  [inferred].

**What it means**
- *The answer: A first, B after it, and no separate IR.* E8's selection and layout, E7's allocator and the datatype's
  fact come first, on today's `Low`, and need nothing of B. Then the opening, as passes on `Low` for the native back end
  alone. It passes the bar that was set (2 points), and it alone brings psdes-random, mpuz and vector64-concat to LLVM's
  level. C makes the same code at the same cost, with a lint, a printer and a way back to be written.
- *D1 is no longer a choice between two paths.* The selector reads both dialects, so there is one path at every level,
  and the opening is a pass that a level runs or does not. It should land at `-O2`. For `-O1` the figures allow it: the
  same gain, inside the budget. Against it, each compile costs 6.7% more, the compiler gains nothing, and what is left
  of the budget is 635. So `-O1` waits until the opening is written for speed.
- *The deletions wait for that too,* and for `-O0`, which uses the same selector: only when every level opens can the
  closed forms go.
- *What each design makes easier or harder afterwards* [inferred, but for AArch64]:

| Later work | A | B | C |
|---|---|---|---|
| Raw fields (E10) | each access written into the selector, decodes put off by hand | a load and a store more, as `o.getf` is; numbering and motion take them at once | the same as B |
| Raw arguments and results | nothing carries a raw word between functions | a parameter may be `raw` or `bits` already; the call's rule in the lint has to be relaxed, and the call given their places | the same as B, with types that say it |
| Fibers (M23) | only `bits` in raw slots | more raw slots live over a call: they lie in the second area of a frame, which a fiber's stack must carry | the same as B |
| AArch64 | what E7 and E8 have | three functions more in the machine's signature; 13 kernels compile and pass both checks; nothing was run | the same as B |
| The reader of LLVM's IR (E9) | cannot hold it | some 15 operations more [estimate]: extend from 8, 16 and 32 bits, loads and stores by width at a raw address, a frame's memory, a foreign call. Every value is raw, so the lint's rule for calls and the choice of forms do nothing | its natural home |
| An interpreter as an oracle (E14) | one for `Low` | the same one with some 40 primitives more | its own, or one of `Low` with the way back |

- *The order of memory* (D46 of concurrent-runtime): a call ends all classes in the numbering, and so does every
  primitive that writes or asks the system, unless one table says otherwise. An atomic operation would be such a one,
  with no line written.
- *Equality graphs:* no. Cranelift's own measurement gives 0.1% to the choice among equal forms, and its bad cases
  took 2.3 s and 855 MB for one function (S1.5) [reported]. Here 14.0 thousand of 375 thousand operations were shared
  and 636 moved, so there is little to choose among; what needs a global choice is the form of a block's parameter, and
  such a graph does not hold that. What is worth taking is the budget and one pass forward, which B has.
- *Tier 2 takes nothing directly:* it compiles bytecode, in C, and `Low` is gone by then. A tier 3 that runs this back
  end in the program would have B for its price: 1,000 VM instructions an operation more.
- *The strongest case for A alone.* 3.2 points come from eleven programs of 49, ten of them loops; the compiler
  gains 0.1%, `tests/perf` 1.5 points. For the same 1,350 lines there is more to be had elsewhere: the calls' protocol
  is 14.2% of the instructions, 21.5% of the compiler's (D12), and B does nothing for it.
- *The strongest case for C.* Its passes are a fifth cheaper; a constant is an operand, an effect is stated and not
  looked up by a primitive's name; and if E9 is decided, B's second dialect grows to be C under another name, with
  `Low`'s lists as its price. Then C should be built once, at that time, and B's passes moved to it: they are the same
  passes, and B's text is the test for them (the slices leave the same code).
- *Against B itself:* two sets of primitives that mean the same are two places for one bug, and mine was there.

**What would have flipped it.** Under a point beyond A: then A alone. A gain on calls or on the compiler: then B at
every level. C well under B's cost with its conversions counted, or E9 decided before the opening is begun: then C.

**Not established.** Cycles: nothing was timed; the ratios are of instructions. AArch64 was compiled, by a build an hour
older than the last, and not run. What the opening costs when it is written for speed rather than as a switchable
prototype. The MLton set under C: the slices leave the same text on nine dumps and the same code for the compiler, and
only the kernels were run. Raw words over calls, which both B and C allow and neither has. Whether the two faults that
no program exercised would be seen.

### E7. A better register allocator in the real back end

**Question.** E3's simulator says that better passes around today's linear scan take 3.4 to 4.5 points of the 12.3 that
allocation costs MLton's programs, and that they cost 1.6 to 2 times today's allocation again. Is that so in SML, in the
real back end, with one rewriting of the items for all of them? Does it stay within `-O1`'s budget over the larger IR
that is planned? And, since E8: can the allocator give out rax, so that `via`, `home` and `join` need no code outside it
(D11)? **Settles:** the allocator of each level (D11); whether a larger IR can run at `-O1` (D1); the milestone's "done
when".

**How.** In the tree `cg-a`: `cg-base` at `f384075dac` with E4's ten patches, then `patches/e7-over-p10.patch`. The new
allocator is `lib/native/backend/regalloc.sml` (1,413 lines), beside today's; the new check is
`lib/native/backend/check.sml` (306 lines). Each part has a switch (`README.md`), so the figures of a table are of one
compiler with parts left out. `old` is p10's allocator in the same compiler. The part for rax needs items that leave rax
alone, which E8's selector has: `patches/e7-rax-over-e8.patch`, over E8's tree. `patches/e7-rax-over-e6.patch` puts the
same over E6's tree, with `Low` opened (D1's B).

- *The parts, by the letters of the switch:* `j`, the values of a jump's moves joined; `h`, the register chosen by what
  it saves; `p`, stores at a value's definitions or before the calls, whichever a guess of the blocks' counts has run
  less; `r`, values split at the calls and reloads kept over joins; `m`, what the frame holds already not stored again;
  `w`, victims by weight; `o`, ranges with holes; `a`, rax given out.
- *One rewriting:* the parts write notes beside the items (what an operand is called there, reloads and stores before
  it) and only the end makes items, once. Today each round makes them again (E3: 15,659 rounds for 12,248 functions).
- *Differences from the simulator, found by building it.* A store before a call was not an item in the simulator, so its
  register was free too early; here the store is made where the value is last read before the call. The simulator took a
  reload for valid at a join where only one way had stored the value. And it gave a parameter past the sixth that the
  scan puts out a slot of its own; here it is read where the caller left it.
- *Compilers.* The parts one by one are of state a15; the whole alone is a19, with E8's steps c24, with E6's B d3 (the
  checks of result 5 with rax were run at c19 and c22, which c24 differs from in what one item does to rax and in one
  wish). They differ from a15 in that last point and in what they check. The compiler compiles itself with a15 and with
  a19 to the same instructions within 0.01%.
- *Workloads:* as E3: MLton's programs, the kernels, the compiler compiling itself; E7 alone at `-O1`, with E8 and E6 at
  `-O2`, as those experiments.

**Result 1: what it gains.** Saved, in % of a program's executed instructions, over `old`; in brackets what the
simulator said [counted, `raw/steps.s15.tsv`, `raw/alloc.a19.O1.tsv`, `raw/boot.b15.tsv`, `raw/boot.check19.tsv`, by
`scripts/tab1.py` and `alloctab.py`; by program in `raw/table.s15.txt`]:

| Parts | Mean | Median | Worst | Worse than `old` | The compiler |
|---|---|---|---|---|---|
| `j` | 1.90 (1.49) | 1.12 (0.45) | -2.11 | 3 | 0.54 (0.43) |
| `jh` | 2.08 (1.79) | 1.15 (1.03) | -2.11 | 1 | 0.51 (0.74) |
| `jhp` | 2.08 (3.39) | 1.15 (2.74) | -2.11 | 1 | 0.51 (1.50) |
| `jhpr` | 2.83 (3.54) | 1.42 (2.63) | -1.00 | 1 | 0.71 (1.46) |
| `jhprm` | 3.80 (3.80) | 2.27 (2.90) | -0.00 | 0 | 1.11 (1.66) |
| `jhprmw` | 4.05 (3.93) | 2.66 (2.95) | -0.00 | 0 | 1.50 (1.68) |
| all seven, the 36 programs | 4.40 (4.42) | 2.85 (3.05) | -0.03 | 0 | 1.88 (2.13) |
| all seven, 48 programs | 4.34 (4.34) | 2.82 (3.01) | -0.03 | 0 |  |
| all seven at a19, 48 programs | 4.56 (4.34) | 2.82 (3.01) | -0.00 | 0 | 1.87 |

- *The simulator is right:* in the mean of the 48 programs to 0.0 points at a15, by program to 0.6 in the mean (38 of 48
  within one point, correlation 0.98), for the compiler 1.88% for 2.13%. The largest differences: ratio-regions 20.6
  (15.5), fib 2.6 (0.1), tak 29.3 (26.8) above it; fft 3.7 (5.7), logic 1.4 (2.8), hamlet 3.4 (4.5) below.
- *Then it was passed in one program.* At a19 barnes-hut saves 16.3% (5.7 predicted): its hot function has eleven
  parameters, and each was loaded and stored again into a second slot at every entry.
- *The parts lean on one another.* `p` gives nothing until `r` splits at the calls (the simulator gave it 1.6 points
  alone). With `j` alone boyer is 1.1% and mpuz 2.1% worse than today. With `m` no program is worse.

**Result 2: cycles** (E0's full protocol, five layouts a side; `scripts/cyc.sh`, `raw/cyc/`) [timed, load 23 to 34]:

| Program | Cycles, 95% interval | Instructions | E0's limit | |
|---|---|---:|---:|---|
| ratio-regions | 0.743 (0.729 to 0.755) | 0.791 | 0.9% | faster |
| barnes-hut | 0.810 (0.793 to 0.826) | 0.837 | 1.7% | faster |
| imp-for | 0.930 (0.882 to 0.983) | 0.881 | 1.2% | faster; the layouts differ by 6.8% |
| tensor | 0.940 (0.887 to 0.996) | 0.922 | 3.7% | faster |
| fxp | 0.953 (0.938 to 0.967) | 0.936 | 1.6% | faster |
| zern | 0.959 (0.946 to 0.973) | 0.935 | 2.4% | faster |
| hamlet | 0.967 (0.954 to 0.979) | 0.966 | 1.2% | faster |
| knuth-bendix | 0.968 (0.954 to 0.984) | 0.973 | 1.0% | faster |
| tyan | 0.976 (0.953 to 0.997) | 0.952 | 2.5% | not established |
| mlyacc | 0.978 (0.967 to 0.989) | 0.961 | 0.9% | faster |
| nucleic | 0.984 (0.973 to 0.994) | 0.976 | 1.6% | at the limit |
| simple | 0.994 (0.972 to 1.022) | 0.980 | 3.3% | not established |

- Of twelve programs, chosen among those that the instructions move most and at the median, none is slower and ten are
  faster. In the large ones cycles follow at a half to all of the instructions. Two blocks a pair of layouts were run,
  for E0's eight, because of the load; tak, tailfib, mpuz and mandelbrot were not run.

**Result 3: what it costs.** The compiler's own sources at `-O1`, VM instructions an operation of Low (415,208 of them)
[counted, `raw/cost.a15.*.boot.txt`, by `scripts/costs.py`; the clock's own cost is in it]:

| | `old` | the scan alone | `jhp` | all seven |
|---|---:|---:|---:|---:|
| liveness, ranges, the counts guessed | | 601 | 601 | 601 |
| webs, what the frame holds, stored or not | | 72 | 135 | 174 |
| kept over joins, pieces | | 348 | 348 | 367 |
| moves joined, starts | | 99 | 123 | 88 |
| the scan, what is put out | | 263 | 302 | 281 |
| the items made | | 137 | 137 | 137 |
| allocation in all | 1,901 | 1,525 | 1,651 | 1,653 |
| of it an item of the selection | 1,585 | 1,271 | 1,377 | 1,378 |
| the native stage | 5,994 | 5,702 | 5,825 | 5,844 |

- *It is cheaper than what it replaces*, not 1.6 to 2 times dearer: E3's price was that of making the items again for
  each part. The seven parts add 8% to the scan alone. In the final state (a19, with the parameters read where they lie)
  it is 1,684 and the stage 5,874 (`raw/cost.a19.jhpwrmo.boot.txt`): 11% and 2% below `old`.
- In machine instructions, the compiler native and compiling itself natively: the native stage 11,465 million for
  `old`'s 11,941, 4.0% less [counted, `raw/mach.a15.tsv`].
- The other levels: the stage at `-O0` 3,025 million VM instructions for 3,136, at `-O2` 2,717 for 2,900 [counted,
  `raw/cost.a15.*.O0.boot.txt`, `.O2.`].
- *Large functions* [counted, `raw/cost.a15.funcs.*.boot.err`]: the 36 largest are 18.3% of the allocation's cost, 24.3%
  under `old`; the largest (21,944 items) takes 1,155 VM instructions an item, for 3,326. The dearest function of over
  300 items takes 3,751 an item, for 9,768. 11,452 of 12,223 functions have fewer than 100 items and are half the cost.
- Code: 18.77 MB for 18.85. The slots of all frames: 83,553 for 94,388; the largest frame 1,420 for 1,417.

**Result 4: the gate.** `lib/native/backend/e7_expand.sml` (`patches/e7-expand.patch`, never to land) makes every
function of the compiler from Low into items as E4's folded form has them, with their real operands, edges, handlers and
calls: 1,451,259 items, 3.50 for each of Low's operations, the 124,480 labels among them, and gives them to the same
allocator [counted, `raw/cost.*.x.boot.txt`]:

| | VM instructions an item | an operation of Low |
|---|---:|---:|
| `old` | 1,451 | 5,071 |
| the scan alone | 992 | 3,468 |
| `jhp` | 1,083 | 3,785 |
| `jhpwo` | 1,017 | 3,554 |
| all seven (a15) | 1,046 | 3,657 |
| all seven (a19, the final state) | 1,060 | 3,704 |
| all seven and rax (c23, over E8's tree) | 1,091 | 3,813 |

- *It passes:* E4 allows 1,227 an item. Leaving parts out is no cheaper: `p` without `m` and `w` makes more to put out.
- *E6 has since made the question smaller, and here is its answer over the real thing.* `Low` opened (B) gives 1.19
  items an operation at `-O1`, not 3.5. Over E6's tree, this allocator with rax takes 1,670 VM instructions an
  operation, and B's native stage 7,886 of the 8,700 [counted, `raw/cost.d1.Br.n.boot.txt`]. E6 has 1,576 and 8,065 for
  state a7 without rax. The gate is met: nothing is missing on the allocator's side.
- If a level one day took the fully expanded form: 4,723 for the rest (E4) and 3,704 for the allocation, 3,813 with rax,
  are 8,427 to 8,536 of 8,700, and emission, which grows with the items, adds 118 to 290 [estimate]. That is at the
  limit, and not below it by more than the error of the sum.

**Result 5: is the code right.** The check walks the made items forwards and keeps, for each register and each slot, the
set of the selection's values it holds; where ways join it keeps what both have. It knows nothing of how the allocation
was made. Today's (`lib/native/backend/alloc.sml:636-644`) has less. New are: a place may hold several values; a
handler's block starts with what the slots held at every item that can raise into it; a mask may name only slots that
hold a value, after which what it does not name is lost; a value still to be read is somewhere after every item
(result 6); a temporary, or a result made before the operands are read, is in no operand's register. From lint level 2
it runs on every function, and the moves made in parallel are played again in the order they were given. p10's allocator
passes it on the whole compiler.

- *Runs with the check on* [counted]. `tests/lang` natively, a19 at `-O1` and with E8's steps and rax at `-O2`
  (`raw/lang.all19.txt`, `raw/lang.rax22.O2.txt`): 417 programs print what they should, the check refuses none. The
  other 17 need arguments or options that my script does not give; they print the same under `old`. The 17 programs of
  `kern.sh`: all as on `runevm`, for both. The compiler compiled so, then compiling the reference tree: the same `.rbc`
  as the pin's, for a19, for E8's steps with rax and for B with rax (`raw/boot.check19.tsv`, `boot.rax22.tsv`,
  `boot.d1.Br.notag.tsv`).
- *With a collection at every eleventh allocation*, no nursery and the heap checked before and after each: 237 programs
  of `tests/lang` for a15, 201 with rax (`raw/lang.stress15.txt`, `raw/lang.rax19.stress.txt`): none differs but 15 of
  the 17; seven ran out of time in each.
- *MLton's programs* mostly print nothing, so they are held to p10's code by exit status, output, messages, and bytes
  and objects allocated (`scripts/alloc.sh`, after E1's check; `raw/alloc.*.tsv`): 48 of 48 for a19 at `-O1`; 47 of 48
  with E8's steps, rax and the datatype's fact at `-O2` (c24), and with B as well (d3). The one is zern, which allocates
  by the time of day (E1).
- 44 programs compiled with the check on for `aarch64-linux`, `x86_64-windows` and the levels 0, 2 and 3 at a15: none
  refused. They were not run.
- *Faults put in on purpose*, one kind at a time, in every place that could have it, in 25 programs
  (`scripts/faults.sh`, `raw/faults.f19.tsv`, `f19b`) [counted]. "Wrong": without the check the program prints something
  else; "right": it prints what it should, and the fault is there all the same:

| | Fault | Programs with it | Check refuses: wrong / right | Others |
|---|---|---:|---|---|
| 1 | a store before a call dropped | 16 | 15 / 1 | |
| 2 | a handler's value not stored at its definition | 24 | 1 / 0 | verifier refuses 2 that are right; 21 are right and pass |
| 3 | two values that live at once given one slot | 4 | 3 / 1 | |
| 4 | a cycle of moves without the scratch register | 4 | | the replay of the moves refuses all: 3 / 1 |
| 5 | a mask that names slots not stored yet | 17 | 0 / 8 | 9 are right and pass |
| 6 | a range one item short | 25 | 24 / 0 | one compile ran past its 40 s |
| 7 | a mask that leaves out a live slot | 25 | 3 / 22 | |
| 8 | a poll's register not kept, and the record says so | 25 | 18 / 7 | |
| 9 | a reload kept over a join that one way lacks | 25 | 15 / 1 | 9 are right and pass |
| 10 | a reload dropped | 25 | 18 / 5 | two compiles ran past their 40 s |
| 11 | a jump's slots written in the wrong order | 14 | 1 / 0 | 13 are right and pass |
| 12 | a store at a definition dropped | 25 | 21 / 4 | |
| 13 | as 8, but the record says that it was kept | 25 | 0 / 0 | 18 wrong and 7 right pass |
| 14 | a second definition of a value found in its slot not stored | mlyacc | refused, and wrong without the check | none of the 25 has it |
| 15 | a result made early in an operand's register | 25 | 20 / 5 | |

- What the check cannot see is what the code does beside the allocation: that a slow path keeps the registers its record
  says (13). A program alone finds it, and only if it takes that path. It wants a check in the verifier of the code.
- *Programs find little.* A stale slot at a handler (2) is in 24 programs, of which 21 are right with it and the
  verifier refuses two. A program written for it (`repro/fault-handler-stale.sml`) prints a wrong number without the
  check.

**Result 6: with E8's selection, and rax given out.** *Why E8's `join` broke this allocator.* A value that an item finds
in its slot (a parameter past the sixth, the closure) was taken to have no other definition, so no definition of it was
stored. `join` gives a loop's variable the parameter's register and slot, and makes the constants it is given by an item
of their own: a second definition, in a register, of a value whose slot then keeps the old one (mlyacc,
`LrParser.tryChange`; raytrace). Now only the item that finds the value is left without a store. The check says so at
the cause: a second walk, over the settled states, asks after every item that each value still to be read is in some
register or slot. Put back on purpose (fault 14), it is refused as "v0, defined by item (const, selected as 55), is in
no place after it, and is read later"; before, the check refused the read, three items on. This is also the rule that E8
asked for. The same fault was mended in E6's copy (`isHome`, `storesDef`): right too, and it always stores at the
definition; here the store may go before the calls when that is cheaper, and the masks know of it. On raytrace and
mlyacc both are right.

*Rax.* Each item says of rax whether it reads there before it writes, may leave its result there, and leaves it alone
otherwise (`items.sml`, `freeOf`: a table by the item's name). A value gets rax where every item its range goes over
allows it, last of the registers or by a wish: a call's result, a return's value. So `via` is a range of one item in
rax, and `home` and `join` have nothing left to do. Executed instructions over the pin's items (p10, neither), at `-O2`,
48 programs [counted; the first three rows `raw/comb.final.tsv`, the last two `raw/alloc.c24.O2.tsv`,
`raw/alloc.d3.O2.tsv`; by program in `raw/table.final.txt`, `table.c24.txt`, `table.d3.txt`; the compiler
`raw/boot.*.tsv`, which is at `-O1`]:

| | Geo. mean | Median | Loops (20) | Calls (28) | Code | The compiler, at `-O1` |
|---|---:|---:|---:|---:|---:|---:|
| E8's steps, p10's allocator | 0.879 | 0.908 | 0.833 | 0.913 | 0.997 | 0.950 |
| with this allocator | 0.849 | 0.882 | 0.793 | 0.891 | 0.996 | 0.943 |
| and rax given out | 0.840 | 0.862 | 0.789 | 0.879 | 0.996 | 0.935 |
| and the datatype's fact (IfTag, E8's `tag`) | 0.818 | 0.827 | 0.779 | 0.848 | 0.992 | 0.908 |
| and `Low` opened (E6's B) | 0.787 | 0.806 | 0.717 | 0.842 | 0.991 | 0.907 |

- *On the same 48 programs E6 has 0.837 for A and 0.804 for B* with state a7 of this allocator, without rax; the last
  two rows are 0.818 and 0.787. LLVM's `-O2` is at 0.849 (E6). rax, the parameters read where they lie, and `commute`
  mended bring 1.7 to 1.9 points. Most of it is in barnes-hut, ratio-regions, fib, raytrace and tak.
- *rax wins on calls:* fib 0.898 to 0.822, zebra 0.898 to 0.869, simple 0.913 to 0.881, hamlet 0.913 to 0.890. No
  program is worse than with E8's steps alone by more than 0.1%.
- *`via`, `home` and `join` can go.* `via` and `home` were off in the last three rows; with `join` off as well, 36
  programs take the same instructions to one part in a million (`raw/comb.c21.tsv`, `raxj`).
- The part for rax costs the allocation 62 VM instructions an operation (1,622 to 1,684, `raw/cost.c23.*.boot.txt`)
  [counted].
- r11 stays the items' own (*What it means*).

**What broke.**

- *Rune: a native loop loses values when an interrupt waits behind a mask.* The poll of a jump back calls C and may come
  back, when the interrupt is masked; the jump's own operands are read after it, and nothing keeps those that are in
  registers C may change (`lib/native/backend/select.sml:1855`, `also = []`; the JIT leaves for the interpreter there
  and is right). `repro/masked-poll.sml` ends in a segmentation fault at the pin and with p10, and is right on `runevm`
  with and without its JIT (`raw/poll.reproduced.txt`) [counted]. `patches/poll.patch`, four lines against the pin,
  mends it (`raw/poll.mended.txt`) and makes code 0.04% to 0.06% larger (`raw/poll.size.txt`). The check found it, not a
  program.
- *The prototype made wrong code eight times.* The check found four: masks that named slots not stored yet; masks read
  from arrays that the next function had used again; a jump that copied a slot after it was overwritten; a value's piece
  in a register over a call. The last two showed only when the compiler itself was compiled, after all of `tests/lang`
  and the kernels had passed. The other four have each made the check, or a companion of it, stricter:
  - `join` above: refused, but at a read and not at the cause.
  - A comparison's result was made through rax (`lib/native/backend/x64_machine.sml:177`) while the table said that the
    item leaves rax alone. One program of `tests/lang` and the compiler showed it; the check could not.
    `scripts/scratch.py` now holds the table to the code (`objdump` against the items' places): of the compiler it
    refused 23 places before the mend.
  - The mask for a real's sign (`real_neg`, `real_abs`; `mask` in `x64_machine.sml`) is made in rax too, and the table
    said that it is not. It passed everything named in result 5 up to then: only fft-realarray over E6's tree had a
    value there, and raised `Subscript`. `scratch.py` had asked only where a value was in rax; now it asks every item
    that may leave one alone, and over `tests/opt/prims.sml`, which has every primitive. That found one more, a shift by
    a variable of E6's. My first mend, r11 for rax, was wrong as well: E8 keeps the base of the raw slots in r11 over
    that item, by another table of names (`keepers`, `emit.sml` of E8's tree), and four programs crashed. `alloc.sh`
    caught that. Since then `scratch.py` has asked 370,219 times over every primitive, MLton's programs, the kernels and
    80 programs of `tests/lang`, and 377,233 times over the compiler with B, and refused nothing
    (`raw/scratch.c24.O2.txt`, `raw/scratch.boot.d3.txt`).
  - A result that has to be made apart from its operands was put in one's register, by a rule of mine for `commute` that
    also caught "constant less value" (md5). The check never looked at that; now it does (fault 15).
- *E8's `commute` cost this allocator four instructions a turn of real_nbody* (E6's finding: 0.757 became 0.830): it
  keeps a difference apart from both operands wherever the first has another reader, also where this is its last. The
  allocator knows which, and now decides it: real_nbody is at 0.72 of p10's, less the start in both.
- *E8's `tag` and the verifier of the code disagree:* fxp and the compiler are refused at lint level 2 ("the table of
  item 3 without its case"), and run right. A `switchtag` tells its constants apart by comparisons and its other
  constructors by a table, and the verifier wants every case of the item in the table (`verify.sml` of E8's tree). A
  false alarm; the verifier has to be told of the two parts [read]. E6 has the same finding.
- An allocation without end (nucleic) was found by running it.
- Known from E3 and E4 and not mended here: `lib/native/backend/items.sml:49` (a sort called stable that is not);
  `lib/native/backend/alloc.sml:411-413` (a comment on a variant that is not there).

**What it means.**

- *D11 (the allocator).* The evidence favours one allocator at every level, the linear scan with all its parts. In SML
  it takes 4.6 points of MLton's programs in the mean, 2.8 in the median and 1.9% of the compiler, and it costs less
  than what it replaces. No subset is cheaper over the large problem, so there is nothing for `-O1` to leave out.
- *D1 (more items at `-O1`).* The allocator does not forbid it: 1,060 VM instructions an item, where 1,227 was the most,
  over a problem three times as large as the one that E6 chose. What decides B at `-O1` is B's own 991.
- *D11 (rax).* The evidence favours rax as one register among the others, given out where the items allow it. It takes
  the place of `via`, `home` and `join`, whose two wrong programs no check could see, and it is worth more than they
  were. r11 stays the items' own: they need one, the raw slots are reached through it, and E3 puts one more register
  at 0.06 points.
- *The table of what an item does to rax is a claim about code*, and the one part of this that the check takes on trust.
  It was wrong twice, and E8's table for r11 is of the same kind. In D9's selector the generator can work it out from
  the rules. Until then the assembler can tell: a flag that says whether an instruction since the item's start wrote
  rax, asked at lint level 2 [estimate: 50 lines]. `a` had better not land without one of the two; `scratch.py` stands
  in for it.
- *No second allocator.* A scan over SSA form in one walk (Wimmer and Franz, CGO 2010) was not built, since the gate is
  passed. Their own measure of the same scan with and without SSA form: the back end 13% to 19% faster, run time
  "generally below the random noise" (sections 7.1 and 7.2) [reported]. The most it could take away here is liveness and
  the joining, about 370 of 1,653. In code E3 bounds what is left: registers without end are worth 0.42 points after
  these parts.
- *The order of landing.* (1) `poll.patch` and its test, now: it is a defect. (2) The check, with today's allocator,
  which passes it, and the planted faults as mutants of the runner. (3) The allocator with all parts but `a`, today's
  kept behind a switch for one milestone. (4) E8's selection, without `via`, `home`, `join`, and `a` with it, since its
  items leave rax alone; E8's own `commute` as a wish and not a rule. (5) Today's scan and its rewriting taken out:
  about 600 lines. If the selection lands first, as D11 has it, then (4) is `a` alone and nothing else changes. The
  parts are not worth a landing each: the first alone makes some programs worse, and most of the machinery is shared.
- *Done when:* the mean of MLton's 48 programs gains 4% or more over the same compiler with today's allocator, and no
  program loses more than 0.5%; the compiler gains 1.8% or more; the native stage costs no more than before; at most
  1,100 VM instructions an item over the expanded problem; `tests/lang` and the compiler compile with the check on, on
  x86-64, AArch64 and Windows; the faults are refused wherever they make a program wrong, but 13, for which the verifier
  has a check of its own; with `a`, 1% or more beyond that and the table held to the code.
- *Two owners.* M23 of the concurrent runtime (fibers in native code) touches `select`, `items`, `emit`, `alloc` and
  `verify`: whoever lands second has to teach the check its rules about frames.
- *The strongest argument against.* 1,700 new lines in the part of the compiler where a mistake is silent, for 2.8% in
  the median program and 1.9% in the compiler. Three of the eight mistakes passed all of `tests/lang` and the kernels,
  and three passed the check as it was then. The selector (E8) and the calling convention (E3: 3.6 points) win more for
  each line. The answer is that each mistake left a rule behind in the check, that the check costs nothing when off, and
  that today's code, which this replaces, has no such check. Alone, as (3) lands it, the argument is weaker still: those
  three came with E8's items and `a`.

**What would have flipped it.** More than 1,227 VM instructions an item: a cheaper first level, with the parts at `-O2`,
or the larger IR starting there. Less than about 2 points in the mean, or programs made worse: the simulator wrong, and
E3's tables with it. None of these came about. A fault that the check passes and a program shows, in the allocation
itself: one was found (fault 15), and the check has the rule now.

**Not established.**

- `make check` or any suite of the runner. AArch64 and Windows were compiled with the check on and not run; the table
  for rax was held to the code of x86-64 alone.
- What emission costs over the fully expanded problem: the prototype puts out items without code there.
- Cycles of most programs, beyond the table above.
- Whether a better guess of the blocks' counts (a profile, or Mid's knowledge of loops) helps: the weights are E3's, by
  loop depth.
- rax with E8's `pair`, which E8 leaves off as well, and at `-O0`.

### E8. Selection, copies and layout on today's Low

**Question.** E1 found that seven of LLVM's fourteen points come before any optimiser runs, and four more with layout.
How much of LLVM's gain do a better selector, fewer copies and a layout pass reach on today's `Low`, with no new
IR? **Settles:** the selector and how it is described, layout, whether to schedule, and what a new IR may still claim.
E6 is judged against it (D9).

**How.** In the tree `.worktrees/cg-l`: the pin with E4's ten patches (p10), and `patches/step5.patch` over them. The
steps are switches of one compiler, `RUNE_E8`; with none on it makes p10's code, 1.000 of its instructions. The
programs, the check of each run and the two groups are E1's: output, exit code, messages, bytes and objects allocated
are those of plain `runevm`. Ratios are of instructions, net of start-up. The steps, in four groups:

| Group | Steps |
|---|---|
| Selection | `seq`: numbers in instructions, the tag taken off in the address, a product kept untagged for the addition after it, a shift's count wanted in `rcx`. `facts`: a length read once, an index checked once, a global tested once, within a block and from the block that dominates it; the reals' constant kept in a register. `fold`: a load read once is made by its reader, in memory where that takes it. `bits`: masks that a narrower mask makes needless |
| Copies | `commute`: of an addition's operands, the one that dies is written over. `via`: a result that only the next item reads stays in `rax`. `home`, `join`: a parameter that came in a slot is spilled to that slot, and a loop's parameter that it starts shares it. `slot`: a spilled operand is read from its slot by the instruction |
| Layout | `order`: chains of blocks, cold ones last, branches turned round, loop tests at the bottom, jumps to jumps. `dup`: a small block copied in place of a jump to it. `rare`: the rare way of a test inside an item goes behind the function. `thread`: a jump to a block that only tests or returns becomes the test or the return |
| By itself | `frame`: after a call the base register stays where the callee left it, until something reads the frame; the next call often finds it there |

Two more stand apart. `pair` moves two slots at once through an `xmm` register. `tag` gives `Low` what the datatype says
of a value whose constructor is tested (E2's prototype, and the same for `Switch`). LLVM did not have that fact in E1,
so `all` is everything but these two.

**Result 1: four fifths of LLVM's gain on the MLton set, two thirds on the kernels and on `tests/perf`.** Instructions
against the pin's code, at `-O2` [counted, `results.tsv`, by `table8.py`; `tables/`]:

| | n | Geo. mean | Median | Loops | Calls |
|---|---:|---:|---:|---:|---:|
| *MLton set, every program with LLVM's end point:* `all` | 47 | 0.876 | 0.907 | 0.823 | 0.914 |
| `all` and `tag` | 47 | 0.854 | 0.873 | 0.816 | 0.882 |
| `all` and `pair` | 47 | 0.871 | 0.907 | 0.818 | 0.909 |
| LLVM, `opt -O2` and `llc -O2` | 47 | 0.849 | 0.882 | 0.788 | 0.892 |
| *MLton set, where every stage of E1 compiled the same functions:* `all` | 26 | 0.882 | 0.932 | 0.799 | 0.948 |
| `all` and `tag` | 26 | 0.857 | 0.900 | 0.786 | 0.914 |
| LLVM, every pass off but the peephole pass | 26 | 0.930 | 0.951 | 0.894 | 0.958 |
| LLVM, `llc -O2` whole | 26 | 0.893 | 0.920 | 0.846 | 0.929 |
| LLVM, `opt -O1` and `llc -O2` | 26 | 0.874 | 0.908 | 0.807 | 0.927 |
| LLVM, `opt -O2` and `llc -O2` | 26 | 0.858 | 0.895 | 0.787 | 0.915 |
| *Kernels:* `all` | 12 | 0.898 | 0.880 | 0.883 | 0.914 |
| LLVM, `opt -O2` and `llc -O2` | 12 | 0.845 | 0.872 | 0.798 | 0.896 |
| *`tests/perf`:* `all` | 15 | 0.927 | 0.944 | 0.928 | 0.923 |
| `all`, `table` and `range` | 15 | 0.878 | 0.866 | 0.857 | 0.923 |
| LLVM, `opt -O2` and `llc -O2` | 15 | 0.812 | 0.814 | 0.763 | 0.920 |

- *MLton set:* `all` has 82% of LLVM's mean gain, 79% of the median's, 83% of the loops' and 80% of the calls'. On the
  26 programs of the stages these are 83, 65, 94 and 61%. It is ahead of the whole of `llc -O2`, which is LLVM without
  an optimiser over IR, in the mean and in loops, and behind in the median and in calls.
- *None of the 49 programs measured is worse* by over 0.2%; 47 are better. Best: fft-realarray 0.619,
  ratio-regions 0.705, tensor 0.713. In 11 of the 47 `all` is as good as LLVM or better; LLVM's losses are not ours
  (even-odd 1.226 and 1.000, fib 0.988 and 0.873, imp-for 1.004 and 0.931). Furthest behind: psdes-random by 0.19,
  vector64-concat 0.12, nucleic and mpuz 0.10.
- *With `tag`* it is level with LLVM: 96% of the mean gain, over all of the median's. That is no like for like: one fact
  from the elaborator is worth 2.2 points, and LLVM would gain from it too.
- *`tests/perf` was where the case failed:* `all` has 39% of LLVM's gain there. Six of its fifteen programs are a switch
  over constants in a loop (`dispatch_*`): 0.952 against 0.758. LLVM makes a table of results of a switch whose cases
  are only constants, and shortens a remainder by a constant from 24 instructions to 7, because it knows the dividend's
  range [read]. Neither needs a new IR. Two more steps, `table` and `range` (`patches/step6.patch`, some 170 lines), do
  both: each number has one definition in `Low`, so its bound is a table by variable. They bring the set to 65% of
  LLVM's gain and leave every program of the MLton set within 0.2% of where it was. The figures below are without them,
  unless they say so.
- *At `-O1`:* MLton set, the 45 programs with LLVM's end point: `all` 0.884 (median 0.923), with `tag` 0.862, LLVM 0.863
  (median 0.882). Kernels 0.898 against 0.853. `tests/perf` as at `-O2`.
- *The compiler compiling itself:* native at `-O2`, making its own bytecode, the collector and C included: 0.948 of
  p10's instructions, 0.920 with `tag`; the same bytes come out [counted, one run each, `raw/self.tsv`; with `table` and
  `range`].
- *Within SML code alone* (46 programs of the MLton set, by kind of instruction, `mix8.py`): `all` saves 13.6 of 100
  points, LLVM 17.3. Copies (4.6 and 4.7), loads (3.1 and 2.8) and jumps (3.5 and 3.5) are level. LLVM saves 1.4 points
  more of branches, 1.1 of stores and 1.1 of arithmetic.
- *Cycles:* 0.840 on 23 programs, median 0.882; their instructions give 0.849 [timed, load 11 to 23; one layout a side,
  six rounds, `cycles/`]. 20 are faster beyond their 95% interval; even-odd, whose instructions are the same, is (not
  established, one layout a side) 1.5% slower. On the 21 that E1 timed too it is 0.840 against LLVM's 0.814. Best:
  ratio-regions 0.672, zern 0.710, tensor 0.715.

**Result 2: by step.** Over p10 with the step alone, and over `all` without it, so that the second is what it still
brings among the others [counted]:

| Step | Kernels: alone | left out | MLton set: alone | left out | Moves most |
|---|---:|---:|---:|---:|---|
| **Selection** | 0.957 | 1.046 | 0.940 | 1.068 | fft-realarray 0.670, tensor 0.734, zern 0.760 |
| `seq` | 0.979 | | 0.977 | | fft-realarray 0.792 |
| `facts`, with `seq` | 0.973 | 1.007 | 0.961 | | fft-realarray 0.672 |
| `fold` | 0.991 | 1.011 | 0.994 | | mandelbrot 0.949, life 0.950 |
| `bits` | 0.995 | 1.006 | 1.000 | | md5 0.946 |
| **Copies** | 0.978 | 1.025 | 0.974 | 1.031 | ratio-regions 0.804, barnes-hut 0.852 |
| `via` | 0.990 | 1.014 | 0.993 | | tak 0.939 |
| `slot` | 0.995 | 1.006 | 0.996 | | fib 0.975 |
| `home` | 0.999 | 1.000 | 0.990 | | barnes-hut 0.860 |
| `join` | 0.999 | 1.000 | 0.997 | | fft-realarray 0.981 |
| `commute` | 0.996 | 1.004 | 1.000 | | real_nbody 0.953 |
| **Layout** | 0.973 | 1.030 | 0.970 | 1.034 | life 0.897, tsp 0.924 |
| `rare` | 0.988 | 1.014 | 0.984 | | life 0.947, logic 0.956 |
| `dup`, with `order` | 0.986 | 1.011 | 0.988 | | imp-for 0.938, life 0.949 |
| `order` | 0.995 | 1.017 | 0.993 | | imp-for 0.944 |
| `thread` | 1.000 | 1.000 | 0.999 | | hamlet 0.989 |
| *`table`, on `tests/perf`, not the kernels* | 0.986 | | 1.000 (both) | | dispatch_ofchar 0.929 |
| *`range`, the same* | 0.964 | | | | dispatch_ofint 0.859 |
| **`frame`** | 0.990 | 1.012 | 0.997 | 1.004 | fib 0.949, tak 0.951 |
| *`pair`, over `all`* | 1.000 | | 0.994 | | ratio-regions 0.915 |
| *`tag`, over `all`* | 0.980 | | 0.976 | | life 0.871, logic 0.891 |

Kernels: 12. MLton set: the groups, `frame`, `pair` and `tag` on all 49 programs; a step alone on 20 of the first 22 by
name, not picked by what they gave (`README.md`).
- *The groups hardly overlap:* alone they bring 6.0, 2.6, 3.0 and 0.3%, and 12.0% together.
- *Selection is half of it, and `facts` most of selection in loops:* 0.895 in the loops of the 20 programs, 0.992 in the
  calls.
- *`home` is one program.* `thread` gives nothing: Mid has done the threading that one block of depth can do.
- E1's ablation forecast 3.1% for layout and got 3.0. It gave SLP 1.4%; `pair` gives 0.6.

**Result 3: what LLVM still does that this does not** [read, the hot code of the programs furthest behind]:
- *psdes-random*, 0.743 against 0.556: constants and shift counts carried out of the loop, tag arithmetic joined across
  a row of word operations, loop variables in registers that we spill, a shift past the width done with `cmov`.
- *vector64-concat*, 0.909 against 0.788, and *md5*, 0.852 against 0.801: words kept raw from one operation to the next.
  Each of our operations takes the tag off and puts it on.
- *mpuz, the raytraces, nucleic*, 0.05 to 0.10 behind: values that move from slot to slot at a call or a jump, and
  lengths and tests that repeat round a loop or on both ways into a join.
- *tak, tailfib*, 0.05 to 0.06 behind: a value stored where it is made and read back although it stayed in its register,
  and a copy a turn. These are the allocator's (E7).
- Our facts live within a block and flow down from the one block that dominates it. They stop at joins and loops.

**Result 4: with E7's allocator it is level with LLVM.** E7's allocator (its state `e7-a7.patch`, not its last) merged
into this tree, with every step of `all` but `home`, which E7 has a form of [counted, `tables/mlton.O2.combined.txt`,
`combined/`]:

| MLton set, `-O2`, 45 programs | Geo. mean | Median | Loops | Calls |
|---|---:|---:|---:|---:|
| E7's allocator alone | 0.958 | 0.970 | 0.945 | 0.967 |
| E8's `all` alone (47 programs) | 0.876 | 0.907 | 0.823 | 0.914 |
| both | 0.859 | 0.885 | 0.797 | 0.903 |
| both and `tag` | 0.838 | 0.849 | 0.789 | 0.872 |
| LLVM, `opt -O2` and `llc -O2` | 0.850 | 0.882 | 0.793 | 0.891 |

- Both together have 94% of LLVM's mean gain and 97% of its median gain, with no fact that LLVM lacked. On the kernels
  they are 0.852, LLVM 0.845.
- They bring 87% of what the two would add up to: `via`, `slot`, `home` and `join` do by hand some of what an allocator
  does.
- *Not yet a finished pair.* mlyacc went wrong: `join` breaks what E7's allocator takes for granted. E7's check at lint
  level 2 refuses the code (`raw/combined.mlyacc.check.txt`), and without `join` the program is right, at 0.928.
  barnes-hut (0.854 against 0.779), ratio-regions (0.750 and 0.705) and raytrace (0.796 and 0.770) are worse than with
  E8 alone, since `home` is off [inferred].

**Selection: by hand or by a table?** The same twenty patterns three ways, on 118 operations a thousand times; all three
make the same code [counted, `patterns/counts.txt`]:

| | By hand | A table that is read | A table compiled to SML |
|---|---:|---:|---:|
| VM instructions an operation, selection | 37 | 127 | 37 |
| with emission | 74 | 262 | 74 |
| Lines | 71 | 70 | 21 rules, 38 for the generator |

- A table that is read at run time costs 3.4 times as much, and a budget of 8,700 an operation would notice 190 more.
- Compiled, it costs what the hand's costs and is a third of the lines. It is also what Go and Cranelift do.
- AArch64 can share the rules without a field in memory, 16 of the 21; what differs is the emission.
- *Against it:* twenty patterns are the easy ones. Of the thousand lines that E8 adds to `select.sml`, about half
  [estimate] are patterns of this form. The rest decides what is known and when a load may wait, and no table says that.

**The rule that layout facts come from `masm.c`.** An opened sequence reads its offsets and tags by name from the
generated `NativeLayout`, or calls a smaller generated sequence. Two literals are left in the prototype (`~2097152`, the
chunk's mask in the barrier), which the generated `native_sequences.sml:42` has as a number too. For production the
pieces that E8 opens (the untag in an address, the length's test with a number, the barrier's two halves) become
functions of `masm.c`, and `make templates` writes them: then the JIT and native code still have one source.

**Items that say what they are.** Today an item is a name, its uses and definitions, and a function that emits it
(`items.sml:111-115`); passes that need more ask the name, a string. E8 needed: which uses may be a number, a field or a
slot; which two operands may be exchanged; which items leave a scratch register alone; which read the frame; and which
are a jump, a move, a load or a store. The compiler makes 498,029 items of 224 names; twenty names are 92% of them and
forty are 98% [counted, `raw/items.none.boot.O1.txt`]. An operation code with a table of such marks covers all of E8. It
is a change of the item's type, not a second IR.

**Order of instructions.** Five hot loops in the present order, with the compare next to its branch, with single-use
values sunk to their use, and the best of up to 143 random orders that keep the dependences; cycles a turn by uiCA's
Haswell model [counted by the model, `raw/order.tsv`]:

| Loop (instructions) | Present | Fused | Sunk | Best found | LLVM's |
|---|---:|---:|---:|---:|---:|
| mandelbrot (50) | 13.00 | 13.00 | 13.19 | 12.88 | 12.06 |
| life (14) | 5.00 | 5.00 | 3.98 | 3.98 | 5.00 |
| vector-rev (26) | 5.97 | 5.97 | 5.97 | 5.97 | 6.00 |
| real_nbody (35) | 54.00 | 54.00 | 53.50 | 52.00 | |
| matrix-multiply (90) | 21.00 | 21.00 | 21.00 | 20.60 | 22.22 |

- In life, swapping two loads saves a cycle by the model, a fifth of the loop. The other loops give 0 to 4%.
- *By the clock none of it is there* [timed, load 16 to 23; ten pairs each, `cycles/`]: of the fifteen comparisons (five
  loops, each in the three orders, against the present one) none is established. The medians go from 0.983 to 1.046, and
  each 95% interval holds 1. life's better order gives 0.998, its sunk one 0.991.
- The machine reorders more than these loops hold. A pass has nothing to win here, and `br` already puts a compare next
  to its branch.

**AArch64.** Every step compiles for AArch64 with the verifier on; nothing was run there. Bytes of code of eight kernels
over p10, x86-64 first [counted, static, `raw/a64.tsv`]: `all` 0.977 and 0.979, `alltag` 0.970 and 0.975; `facts` with
`seq` 0.980 and 0.979; `via` 0.998 both. `facts`, `via`, `commute`, `bits` and the layout carry over as they are. `fold`
and `slot` do not (1.000 and 1.000 there): the machine has no operand in memory, so they become a load and the
operation, and should be off. `frame` gives less (1.000 against 0.999). `pair` is `ldp` and `stp` there; the prototype
does not make them.

**What it costs.** VM instructions of the native stage for an operation of `Low`, the compiler compiling itself at
`-O1`, 415,208 operations [counted, `raw/cost.*`]; the budget is 8,700 (D25):

| | Select | Allocate | Emit | Layout | Rest | All | Code, MB |
|---|---:|---:|---:|---:|---:|---:|---:|
| p10 in this tree, no step on | 703 | 1,912 | 3,157 | 283 | 242 | 6,297 | 18.84 |
| selection | 1,077 | 1,896 | 3,135 | 281 | 243 | 6,632 | 18.66 |
| copies | 724 | 1,712 | 3,150 | 283 | 242 | 6,111 | 18.48 |
| layout | 918 | 1,885 | 3,473 | 283 | 243 | 6,802 | 19.19 |
| `frame` | 703 | 1,912 | 3,158 | 283 | 243 | 6,299 | 18.73 |
| `all` | 1,308 | 1,674 | 3,445 | 281 | 243 | 6,951 | 18.56 |
| `all` and `tag` | 1,310 | 1,672 | 3,364 | 281 | 243 | 6,870 | 18.09 |
| `all`, at `-O2` | 1,346 | 1,928 | 3,428 | 257 | 215 | 7,174 | 20.46 |

- `all` costs 10% over the same tree with no step, and is 20% inside the budget. p10 itself is 5,952 in E4's tree: 345
  more here are the switches' tests and the wider items, which a production version loses in part.
- `table` and `range` make it 7,090, and 7,320 at `-O2`.
- Better copies pay for themselves: fewer values to allocate. Layout is the dear one, and the only one that adds bytes.

**Correctness.** The allocation check and the verifier ran on every function of `tests/lang` and of the edge cases of
`tests/table_range.sml`. With `step6.patch`, 434 programs of `tests/lang` [counted, `raw/lang.O*.txt`]: at `-O2` 417 do
what `runevm` does, 133 of them under `--gc-stress 3` too; at `-O1`, with `pair` and `tag` on, 417. Ten are skipped
(they restore an image). Seven are not right, and the same seven are not with every step off (`raw/lang.odd.none.txt`:
where they run, and what `--count` counts). Every measured program passed E1's check.
- *That was not enough.* The build of the step tables had a fault that no measured program showed: a value that `via`
  keeps in `rax` was overwritten when the comparison that read a field of it took its other operand from a slot. It
  needs `via`, `fold` and `slot` together. One program of `tests/lang` crashed, at `-O1` only (`basis.date_year_of_c`),
  and so did the compiler compiling itself. With both mends every program of the MLton set is within 0.2% of its count
  before.
- *Neither check could see it:* the allocation check knows registers that the allocator gave, and `via` goes round it. A
  second hole of the kind was found by reading: a test at a loop's end may poll before it reads `rax`.

**What broke** (in the prototype, unless marked)
- `fold` first let a load wait past an operation that may raise; the handler then lacked the value. The verifier refused
  it. A load now waits only within its block.
- `home` dropped each definition of a value that lives in its parameter's slot, not only the first: raytrace crashed.
  The allocation check had passed it. It now refuses a definition that is kept nowhere; E7's own check should have the
  same rule.
- *Defect of the pin* [read; seen through my own fault]: a function that emission refuses, in a group whose results come
  back in registers, makes the native stage loop for ever. `settleMade` gives the group its result registers again, and
  `settle` takes them away again (`native.sml:459-476`). Nothing on the pin is known to reach it. A bound on the rounds,
  or leaving out what was refused before, mends it.
- *`frame` and the debugger:* `native_object.sml:68-73` finds a frame's base by the `sub` at a landing and the `add`
  before a call's jump. With `frame` on the `sub` has moved. LLVM's code in E1 has the same trouble. The place must be
  told, not read from the code.
- *Changes to `alloc.sml` that are not the scan:* slots given beforehand, a definition of `param` dropped where its slot
  is its home, a real operand read from its slot, and the check's first state and its new rule. E7's allocator takes
  over the first two.

**What it means**
- *The case that no new IR is needed.* On the items and the `Low` of today, some 1,500 lines have four fifths of LLVM's
  gain on the MLton set, in the loops' group and in the calls' alike, inside the budget, and with less code. With E7's
  allocator it is 94% of the mean and 97% of the median. LLVM's passes over IR bring 3.5 points of its 14; one fact
  about datatypes brings 2.2 here and is had for nothing. Where E8 first fell short, on `tests/perf`, two steps of 170
  lines took two fifths of what was missing. So the first milestone of the back end can be selection, layout and
  allocation, and each part can land by itself.
- *What an IR may still claim,* on this set: 2.8 points of the mean, 2.5 of the median, 3.5 for loops, 2.2 for calls;
  after E7's allocator 0.9, 0.3, 0.4 and 1.2. The single programs show it better than the mean: psdes-random, mpuz,
  nucleic, vector64-concat and real_nbody are 0.10 to 0.36 behind. And it may claim what no figure here measures: raw
  fields and unboxed words across operations and calls. It may not claim E1's 14 points.
- *What the case misses.* (1) `facts` is value numbering over the dominator tree, written into the selector by hand for
  four kinds of fact, in some 150 lines [estimate]; `range` is a fifth. An IR with explicit loads and checks has them
  all in one pass, and a sixth costs a line. (2) Nothing crosses a join or a loop. (3) Words stay tagged between
  operations. (4) `fold`, `via` and `frame` each carry a rule of their own of what may pass what, and each of `fold` and
  `via` broke on it. In an IR with effects and uses that is one rule, and a check can hold it.
- *So an IR is argued for by how the next steps are written, and by raw values, not by the gain that is on the table.*
- *The selector:* rules in a text, compiled to SML; opened sequences from `masm.c`.
- *Layout:* one pass over the items (`order`, `dup`, `rare`). `thread` brings nothing and should not land.
- *No scheduler* (D10). Five loops, three orders, no gain that can be measured.
- *The order to land in:* `seq` with `facts`, `rare`, `dup` with `order`, `fold`, `frame`, then `table` and `range`,
  `slot`, `bits`, `commute`. `home`, `join` and `via` belong to the allocator: `rax` given out by it, so that its check
  sees it.

**What would have flipped it.** Under half of LLVM's gain would have made the new IR the first step. Nine tenths of it,
in both groups and on every set, would have made an IR needless for speed. By itself E8 is between the two. With E7's
allocator the MLton set is there (94% of the mean, 98% of the loops', 89% of the calls'), the kernels in the mean (96%)
and not in their loops (76%); `tests/perf` was not measured with the pair, and E8's own 65% there is well short.

**Not established.** What LLVM would reach with `tag`. The steps on concurrent-runtime's M5 and M8a, which change
`select.sml` too; the tree has neither. AArch64 was compiled and verified but not run. A single step on the other 29
programs of the MLton set, and `table` and `range` with E7's allocator. The compiler as an input at `-O1`, and what LLVM
would make of it. Whether `via`'s mended form has a third hole.

### E9. A reader of LLVM IR, and what C asks of the back end

**Question.** The owner wants a test tool in SML that reads clang's LLVM IR, so that C programs measure Rune's back end
against LLVM and gcc on the same input. E6 decided for a second dialect of `Low` (design B) and warned that C might turn
it into an IR of its own. Is that so? What does the reader need that B has not, where does each thing live, and is the
yardstick worth it? **Settles:** whether the reader is a milestone, its size and place, the operations it adds to `Low`,
and whether C is reason for a separate IR.

**How.** In the tree `.worktrees/cg-l`: E6's tree and `results/E9/patches/e9-own.patch` over it. The input is the text
of clang 18.1.3 for CoreMark, the nineteen programs of Embench, zlib and 300 programs of `gcc.c-torture/execute`, taken
in the order of the SHA-1 of their names. Paths of data below are under `results/E9`. First a census of that text at
`-O0`, `-O1` and `-O2`. Then a slice: `tools/llread`, text to opened `Low`, then E6's numbering and motion, E8's
selection, E7's allocation, and bytes for gcc's assembler. The code has C's calling convention, no polls and no
collector. What the reader refuses goes to `llc`, function by function, so every program runs whole; it is held to what
clang's own code prints. "O2s" is `-O2` without vectors.

**Result 1: C does not make a second IR of B.** The slice changes no type of `Low`, adds no pass, and reuses the
numbering, the motion, the dead code and the allocator as they were. What it costs [counted, lines added]:

| Where | Lines |
|---|---:|
| The reader: the text 308, to `Low` 642, the driver 85 | 1,035 |
| The selector: the operations, comparisons that branch, entry, return, call | 194 |
| The machine: 32-bit forms, extensions, `cmov`, division, calls | 81 |
| The effects of the new names in `opened.sml` | 11 |
| Elsewhere: the flag and the types of the hook, one mend of the allocator, two switches | 31 |

It takes all functions of CoreMark and zlib and all but seven of Embench's; 234 to 241 of the 300 torture programs, by
level, run with every function ours [counted, `raw/torture-ops.tsv`]. The flag "this is C" is asked in twelve places of
the selector: no polls, no frame of the VM, truth is 0 or 1 and not a constructor. A separate IR would not remove one of
them, since they are about the convention and not about the form of the code.

**Result 2: the gap.** Shares are of functions at O2s, CoreMark / Embench / zlib [counted, `tables/census.txt`]. What B
has covers 2, 9 and 3% of them by itself.

| What C has | Share | Where it lives | Lowered to B as it is | Who else would use the operation |
|---|---|---|---|---|
| Loads and stores of 8, 16 and 32 bits at an address | 61/48/82% | new: `ld.K`, `st.K` | cannot be | the FFI's `address_peek_*` and `address_poke_*` (`src/isa/prims.sml:1079`), which the native code makes by a call of the VM; `bytes_sub_word` (`:1109`), PackWord; rhc's `Storable` |
| Arithmetic, comparisons and shifts on 32 bits, rotations | 59/30/70% | new: `OP32`, `CC.32`, `rol`, `ror` | yes, with masks: 16% more instructions | SML's `Word32` and `Int32`, rhc's `Word32` and `Int32`: see Result 3 |
| 8 and 16-bit arithmetic | in the row above | the reader: 32-bit operations, and an extension where a use asks for clean bits | | |
| Extension, sign and zero | 49/43/73% | new: `zx.W`, `sx.W` | masks; two shifts for a sign | `Word8`, `Word16`, `toIntX`, the same loads |
| `select` | 27/16/49% | new: `sel.CC.W` | as a branch | `Int.min`, `Int.max`, `abs`; needs a pass on Mid or `Low` that makes them |
| Addresses: pointer and index | 63/55/84% | B's `r.lea`, `r.add` | as it is | |
| A global's address; the frame's memory (`alloca`) | 7/26/33%; 5/8/12% | new: `sym`, `frame`, the two as forms of an address | cannot be | nobody today |
| C calls, by name and by address; variadic ones | 37/45/48% | new: `arg`, `call`, `calli`, and the selector's entry and return | cannot be | a direct call of a C function in place of libffi (`runtime/foreign.c`) |
| Division by a variable | 2/2/0% | new: `divs.W`, `divu.W` and the remainders | cannot be | SML's are closed operations that raise; the machine code is shared |
| Division by a constant | 7/9/10% | the reader: a product of 64 bits | as it is | the native back end has it (`lib/native/backend/divide.sml:46-58`) |
| `switch` | 7/6/25% | the reader makes dense runs and a tree of tests; `SwitchWord` | as it is | SML's sparse matches are tests in turn (`lib/compiler/backend/lower.sml:892`): the tree would serve them |
| `phi` | all | parameters of blocks, an edge's block where needed | as it is | |
| `memcpy` and its like, `bswap`, minima, saturation | 5/13/37% | the reader | as it is | |
| No overflow traps, no collector | all | nothing: `r.add`, every value raw | as it is | |
| 128-bit products, `float`, vectors, `byval`, `va_arg`, computed `goto` | at most 1.2% each | refused | | 128-bit products: `IntInf`, `lib/crypto` |

So some twelve families of operations, near E6's estimate of fifteen. Five are earned by others: sized loads and stores,
32-bit arithmetic with rotations, extensions, selection, and the call of a C function. `sym` and `frame` are C's alone.

**Result 3: SML earns the 32-bit operations.** `Word32` keeps a word of the VM and clears its upper half after each
operation (`lib/basis/wordn_fn.sml:11,33-39`). A round of MurmurHash3 on it, as E6's compiler makes it, is 26
instructions, of which three are masks and ten are two rotations. The reader's code for the same round in C, with B's
operations and masks, is 22; with 32-bit operations and a rotation 13; `llc`'s 12 [counted, `tests/w32.sml`,
`tests/w32.c`, `raw/w32-*.txt`]. `Word32` is an abstract word of the VM by the time it reaches `Low`, so the opening has
to see it: a sum whose only reader is a mask of 32 bits is the 32-bit sum.

**Result 4: the yardstick.** Instructions of whole programs against `llc -O2` on the same functions, the rest
`llc -O2`'s in every column [counted, `tables/yard.txt`]:

| 19 programs | Ours | Ours, masks | `llc -O2`, position-independent | `llc -O0` | gcc 13 `-O2` on the C |
|---|---:|---:|---:|---:|---:|
| Geometric mean | 1.30 | 1.51 | 1.01 | 1.83 | 1.09 |
| Median | 1.27 | 1.51 | 1.00 | 1.95 | 1.03 |
| CoreMark | 1.27 | 1.51 | 1.03 | 2.12 | 0.88 |
| zlib | 1.75 | 2.23 | 1.00 | 3.72 | 1.03 |

The best are `nettle-sha256` 1.06 and `edn` 1.09, the worst `crc32` 2.08 and zlib. In cycles the mean is 1.21 [timed,
load 18 to 26]. Two programs of Embench are left out: their hot functions were refused. On SML programs the same back
end was ahead of LLVM (0.796 against 0.849, E6), because there the VM's protocol, not the code between, sets what LLVM
can do. C takes the protocol away and shows the rest. Of 100 instructions of `llc`'s we run 134 [counted,
`tables/mix.txt`]:

- *Memory operands, 5.* `llc` folds a load into a comparison, a sum or a product; we never do so for a raw address.
- *Copies, 8.* A two-operand instruction whose first operand lives on; five moves round a shift by a variable, because
  its count must be in `rcx` and the allocator knows wishes for a register, not demands.
- *The frame, 7.* No instruction but a move reads a raw value from its slot, and no register survives a call. Taking the
  kept registers from `llc` costs it 3% on average, but 29% on `crc32` and 23% on `tarfind`, whose loops call [counted,
  `tables/limit.txt`].
- *`lea`, 7.* An address used only where a loop is left is computed at each step: nothing sinks it (`longest_match` of
  zlib). Some are sums that `llc` makes with `add`.
- *Comparisons, 3.* The flags of a subtraction are not used; a test follows it.
- *Not strength reduction:* without it `llc` loses 0.7%.
- *Division:* `llc` tests whether both numbers fit in 32 bits and divides so. `ud` is 1.26 in instructions and 1.80 in
  cycles for it. SML's `div` by a variable has the same gain to make.

SML's programs did not show the first, the sinking, the demand for `rcx` and the division.

**Result 5: as a test, one fault, and it is in today's compiler.** 1,800 runs of the torture programs, 300 in both forms
at three levels, found no wrong code (`990208-1` fails, and does so under clang's own `-O1`). They found one function
that could not be compiled: a jump that gives more raw values than there are registers, each of which wanted one, though
it was only moved from slot to slot. SML has it too, and on the pin: a loop with eighteen variables of `Word64` or
`real` fails with "out of registers for the temporaries of one item: goto" (`lib/native/backend/alloc.sml:325,535`;
`tests/many64.sml`, `tests/manyreal.sml`). The function is then left to the bytecode without a word: 1.84 thousand
million instructions, where the same loop with nine variables runs 0.12 natively and 1.02 on the JIT. The mend for words
is six lines in `regalloc.sml` and `select.sml`; reals want the same.

Two faults that E6 planted in its passes act on C's code. A store or a call that ends no knowledge gave the same code on
all fifteen of E6's SML programs; at `-O0` 30 of the 300 torture programs fail with it, at `-O1` one. A wrong dominator
tree in the numbering: two programs at `-O0`, one at `-O1` (E6's lint sees it at once) [counted, `raw/mutant-*.tsv`]. So
C at `-O0` tests what is known of memory better than SML does.

**What broke.** `select.sml` relies on a definition standing before its uses in the list of blocks, which `low.sml` does
not say; the reader sorts them. `switchCode` makes a table over any range it is given. E8's rule for operands that
commute was not carried to the opened operations; carried there it is worth up to 0.6% on three programs, and a sum in a
third register by `lea` 1.3% on `qrduino`. Both are in the patch. CoreMark's licence forbids calling these counts a
CoreMark score.

**What it means.** No separate IR. The five shared families go into B's milestone on their own merit, with a raw address
as an operand's form and the 32-bit pattern in the opening. The reader is a small milestone after B's, not a gate of
anything: about 1,100 lines in `tools/llread` with its tests in `tests/`, built by no default target, and never a
library the compiler needs. `sym`, `frame`, C's entry and return stay with it, behind the hook, until the FFI wants
direct calls. The texts it reads are made by the tester's own clang: CoreMark, Embench and the torture programs are not
ours to commit.

**The strongest case for leaving C out.** Everything of worth here was had from the slice, once. The fault, the
rotation, the narrow division and the memory operand can each be written as an SML test today. What remains is a
yardstick that pulls towards C: kept registers and copies in long blocks matter there and little in SML, where E6 is
already ahead of LLVM. The text of LLVM's IR changes with each release, and the tool needs clang on the machine. The
interpreter of `Low` (E14) is a better oracle, since it judges SML's own code.

**What would have flipped it.** A pass that had to be written twice, or a type of `Low` that C needed and SML could not
use.

**Not established.** The gain of the 32-bit operations on the SML benchmarks: one kernel was read, no compiler was built
with them. AArch64: the hook is a stub there. The cost in compile time of the new names. How much of the copies a better
allocator would remove. The share of `select` in the gap.

### E10. Reals and 64-bit numbers raw in objects, in arrays and across calls

**Question.** What do raw reals, `Int64.int` and `Word64.word` gain where a value lives in an object or crosses a call:
in constructors, in tuples and records, in arrays, as arguments and as results? What does the layout of D15 (values
first, raw words last, their count in the high four bits of the kind's byte) ask of the collector, the runtime and the
engines? **Settles:** whether raw fields come in at all, for which types first, and what has to be agreed with
concurrent-runtime before its M16.

**How.** In the tree `.worktrees/cg-r` at `f384075dac`, `patches/raw-fields.patch` (never to land; every step is a
letter of `RUNE_R_RAW`), native code on x86-64, MLton's benchmarks at E2's sizes.
- *A census* (`RUNE_R_CENSUS`, `scripts/table.py`): Low's types kept to the selection (`Lower.lastTys`), every block
  counting its runs, and for each operation where the number it reads or writes lives and which conversion it costs.
- *A prototype that runs.* `c`: declared `real`, `Int64.int` and `Word64.word` arguments of constructors raw, values
  first. `t`: the trailing run of reals of a tuple raw; a reader at a known type tests the header's byte, one at an
  unknown type tests it and makes a value; `u` is `t` whose known readers do not test, a bound that is not safe. `a`: a
  real argument of a known call between native functions in an xmm register where the callee reads its bits, at most 13
  of them. `r`: the first four results of a function raw where all its callers are known calls. `k`: every reader of a
  raw constructor checks the header, and stops.
- *The VM of it* (`-DRUNE_RAW_FIELDS`, `rt/raw`): `obj_kind` masked, `obj_scanned_fields` as S3.7 writes it, and
  equality, images, `Runtime.share` and the frozen image's relocation taught (`readers.txt`). The interpreter and the
  JIT are not: the programs are native whole.
- *Cycles* by E0's `e0-pair.sh`, one binary a side: nothing under 3.5% is claimed.

**Where the conversions are** (`-O2`; percent of the program's instructions, a decode 8 and an encode 6; "area" is
results past the first and what a constructor returned in registers carries) [counted, `raw/census-tables.txt`].

| Program | instructions | conversions | constructors | tuples | arrays | arguments | first results | area |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| ray | 437M | 34.5 | 28.3 | 0.7 | 0 | 1.4 | 0 | 4.0 |
| tsp | 25,031M | 32.5 | 21.6 | 0 | 0 | 0.5 | 10.2 | 0 |
| nucleic | 1,147M | 40.4 | 0 | 14.1 | 0 | 19.6 | 1.5 | 4.2 |
| raytrace | 6,374M | 37.9 | 0.1 | 1.2 | 14.7 | 16.2 | 0.9 | 4.6 |
| barnes-hut | 414M | 31.0 | 1.4 | 16.3 | 0 | 9.9 | 0 | 0.8 |
| simple | 453M | 21.1 | 0 | 0.1 | 5.3 | 5.1 | 9.7 | 0.1 |
| fft | 15,466M | 24.9 | 0 | 0 | 23.1 | 1.8 | 0 | 0 |
| matrix-multiply | 14,181M | 14.1 | 0 | 0 | 0 | 0 | 14.1 | 0 |
| tensor | 84M | 5.6 | 0 | 3.4 | 0 | 0.5 | 0.8 | 0 |
| mandelbrot | 64,247M | 13.4 | 0 | 0 | 0 | 0 | 0 | 0 |
| real_nbody | 383M | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

- All of `mandelbrot`'s are one global: `delta`, a real computed once at the top level and read as a word, then decoded,
  1,074 million times in the inner loop. No field explains it; a decode moved out of the loop, or a real's global kept
  raw, would.
- **Most reads of a real field of a tuple are not decoded where they are read.** `nucleic` reads 31.0 million and
  passes 17.3 on as words, `raytrace` 52.3 and 45.2: into a call's argument, where the callee decodes them. That decides
  what follows.
- The tuples are nearly all reals: a trailing run after values is 0.7 of `barnes-hut`'s 16.3 and a real before a value,
  which cannot be raw, 0.7 of `raytrace`'s 1.2. Reads of a tuple at an unknown type: 0.11% of `simple`, 0.00% of the
  others.
- `ref` cells cost `barnes-hut` 2.5%. Closures and exceptions hold no real that is read often. No program here
  reaches 0.1% with `Int64.int` or `Word64.word` in a field.
- **The compiler converts nothing** (0.0% of 27,983M instructions compiling itself): it has next to no real or 64-bit
  field.

**What the prototype saves**, in instructions [counted, `scripts/final.py` over `raw/c*.log`]:

| Program | constructors `c` | tuples `t` with `c` | `u` with `c` | arguments `a` | results `r` | `a`, `r` | `a`, `r`, `c` | **all, `t`** | all, `u` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| ray | -25.7 |  |  | -0.4 * | 0 * | -0.4 * | -26.0 | **-27.4** | -27.5 * |
| tsp | -22.3 |  |  | -0.5 | -10.3 | -11.1 | -33.6 | **-33.6** | -33.6 |
| nucleic | 0 | +4.0 | -1.5 | -7.7 | -0.6 | -8.3 | -8.3 | **-25.5** | -30.9 |
| barnes-hut | -1.1 | -14.9 | -19.0 | -9.6 | +4.4 | -14.5 | -15.7 | **-33.8** | -37.9 |
| raytrace | +0.7 | +6.3 | +4.8 | -12.7 | -6.0 | -18.8 | -19.4 | **-24.6** | -26.1 |
| simple | 0 | +0.5 | +0.5 | -0.8 | -9.3 | -10.4 | -10.4 | **-9.9** | -9.9 |
| fft |  |  |  | +0.1 |  |  |  |  |  |
| matrix-multiply |  |  |  | 0 | 0 | 0 | 0 |  | 0 |
| tensor | 0 | -2.9 | -3.4 |  |  |  | -0.6 | **-3.5** |  |
| real_nbody | 0 | 0 | 0 | 0 | 0 | 0 | 0 |  | 0 |
| mandelbrot | 0 | 0 | 0 |  |  |  |  |  |  |

`*`: of `ray` at E2's size; the row is `ray` four times as long. `tsp` and `barnes-hut` are at smaller sizes than in the
census (`src/mlton`). Blank: not run.

The benchmarks print nothing, so that equal outputs say nothing: variants that print every digit of what they compute
(`src/chk`: `nucleic`, `simple`, `tsp`, `barnes-hut`) and the pictures `ray` and `raytrace` write are the same to the
byte in all nine modes [counted, `raw/c21.log`]. Only `u` fails, in the test written for it (`src/chk/rawtest2.sml`): it
is a bound and no design.

- *Constructors alone* give `ray` a quarter of its instructions and `tsp` a fifth, and nothing to the others. S3's rule
  (at least 5% in cycles on both) is met with room: **-20.7% cycles on `ray`** (0.774 to 0.799) and **-14.3% on `tsp`**
  (0.842 to 0.881) [timed, load 16 to 23].
- *Tuples without raw arguments lose*: +4.0% on `nucleic`, +6.3% on `raytrace`. A raw field that goes into a call as a
  word is encoded for it. `barnes-hut`, which computes with what it reads, gains 14.9%.
- *Tuples with raw arguments and results are the largest step*: from -8.3% to **-25.5%** on `nucleic`, from -15.7%
  to **-33.8%** on `barnes-hut`, from -19.4% to -24.6% on `raytrace`. The two are worth more than their sum, so they are
  one decision.
- *Arguments and results alone* give the five programs that pass reals in calls 8 to 19%, with no change to any object,
  the collector or the interpreter.
- *`matrix-multiply` gains nothing*, against the brief's expectation. Its 250 million decoded results are those of
  `Array2.sub`, one function compiled at `'a` (`lib/basis/array2.sml`) whose result is a word: only inlining or a copy
  at `real` helps it.
- *No byte is saved.* A real is an immediate already. `ray`, `tsp`, `nucleic` and `barnes-hut` allocate the same bytes
  and objects with `c` and `t` as without, the collector copies as much, and no program makes a box of a real but
  `simple`, one [counted, `raw/gclog.txt`].

**Cycles** (`e0-pair.sh`, one binary a side; `raw/pair.*.tsv`) [timed]:

| Program | mode | cycles, new over old (95%) | instructions | load |
|---|---|---:|---:|---:|
| ray | constructors | **0.794** (0.774 to 0.799) | 0.743 | 16 to 19 |
| ray | all | **0.762** (0.750 to 0.772) | 0.726 | 27 to 30 |
| tsp | constructors | **0.857** (0.842 to 0.881) | 0.777 | 19 to 23 |
| tsp | all | **0.741** (0.732 to 0.745) | 0.664 | 27 to 30 |
| nucleic | constructors and tuples | 1.024 (0.999 to 1.067), not established | 1.040 | 11 to 12 |
| nucleic | all | **0.745** (0.738 to 0.752) | 0.745 | 22 to 24 |
| barnes-hut | constructors and tuples | **0.879** (0.840 to 0.924) | 0.851 | 12 to 13 |
| barnes-hut | all | **0.715** (0.706 to 0.724) | 0.662 | 24 to 26 |
| raytrace | constructors, arguments, results | **0.774** (0.767 to 0.797) | 0.806 | 27 to 30 |
| raytrace | all | **0.726** (0.711 to 0.735) | 0.754 | 24 to 31 |
| nucleic | constructors, arguments, results | **0.910** (0.902 to 0.919) | 0.917 | 26 to 29 |
| simple | arguments, results | **0.915** (0.906 to 0.927) | 0.896 | 27 to 29 |

The share of cycles saved is 0.64 to 1.16 times the share of instructions: "35% of instructions may be 10% of cycles"
(S3.7) is not what is seen.

**The price for programs without reals.** The compiler compiling itself, natively, boxed layout, on the raw VM: +0.32%
of its instructions (+0.55% before the byte was compared whole wherever the kind asked for never has a count). S3.7
expected nothing in the scan, but a profile puts it in the collector: `scan_object` 1,942 samples to 2,132, `promote`
2,181 to 2,267, a sample a million instructions, one run each, which is little above the noise of such counts [counted,
`work/c19.sh`]. With tuples raw as well, whose every reader at an unknown type tests the header: +0.09% more [counted,
`raw/c14.log`, `raw/c17.log`]. Reads of a tuple's field at an unknown type are 1.7 million of its 176 million tuple
reads; S3.7's objection to step 2, that "the compiler is made of those", does not hold. The code grows by 1.7% (33.52
for 32.96 MB).

**Libraries** [counted, `raw/c18.log`, `raw/census-tables.txt`]. Eight programs over `lib/tensor`, `gis`, `geom3d` with
`mesh`, and `astro`, percent of each one's instructions:

| Program | instructions | conversions | constructors | tuples | arrays, vectors | arguments | results | globals |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| control_qz_expm (tensor) | 18M | 0.3 | 0 | 0.1 | 0 | 0.1 | 0.1 | 0 |
| einsum_tensor_network (tensor) | 41M | 1.8 | 0 | 0.3 | 0 | 0 | 0.7 | 0.4 |
| geometry_s2_and_proj (gis) | 61M | 5.9 | 0 | 1.3 | 0 | 2.1 | 0.2 | 1.9 |
| dggs_h3_s2_and_index (gis) | 317M | 9.2 | 0 | 3.4 | 0 | 1.2 | 0 | 4.1 |
| geometry_processing_pipeline (geom3d, mesh) | 2,028M | 4.2 | 0 | 1.7 | 0 | 1.1 | 0.3 | 0.6 |
| implicit_dual_contouring_and_raytrace (geom3d, mesh) | 2,975M | 14.3 | 0 | 1.7 | 0.2 | 6.3 | 0.9 | 3.8 |
| healpix_cmb_and_moc_survey (astro) | 7,425M | 5.7 | 0 | 0.9 | 1.9 | 1.4 | 0.1 | 0.8 |
| ephemeris_and_eclipse_almanac (astro) | 52,828M | 21.5 | 0 | 3.2 | 17.2 | 0 | 0 | 1.1 |

- **No library keeps a real in a constructor's declared argument that is read often.** They keep them in tuples and
  records, and five of these programs decode four fifths and more of them where they read them: less is passed on than
  in `nucleic`. In `ephemeris` a third of the tuples' share is a real before a value, which cannot be raw.
- `ephemeris`'s 17.2% are 1,133 million reads of `real vector`s, the tables of its series (`AstroEphem`): `RealVector`
  is the cure today, and a flat array would have to be a flat vector too.
- *Global reals* cost up to 4.1%, more than tuples in half of these. A real of the top level is a word in its global and
  is decoded at each use: bits kept beside it, or in its place, need nothing of the collector.

**Arrays.** What stays boxed where a program says `real array`, and what a flat one would need (no prototype):
- *The prize.* 23.1% of `fft`'s instructions, 14.7% of `raytrace`'s, 5.3% of `simple`'s are conversions at `array_sub`
  and `array_update`. The same programs written with `RealArray` run 27.8% and 7.8% fewer instructions than with `array`
  today (`fft-realarray` 11,166M, `raytrace-realarray` 5,879M) [counted, `raw/census/O2/*.instr`].
- *The object exists:* `K_REALS`, len doubles, which the collector, images and `Runtime.share` treat as bytes.
- *Who makes it.* `Array.array` is a primitive, taken in line where it is used, so its makers see `real`: 1,351 arrays
  in `raytrace`, 30 in `fft`, 30 in `simple`, 2 in `matrix-multiply` [counted]; what `Array.fromList` makes (563 in
  `raytrace`) has the list's type. A maker at `'a` cannot tell: an immediate's type "is the program's, not the word's"
  (`runtime/value.h:39-41`), so OCaml's test of the first element has no counterpart. `Array.tabulate` and `Array.map`,
  compiled once at `'a`, would make boxed arrays of reals.
- *So every reader tests.* At `real` for a boxed one, at `'a` for a flat one: a compare and a branch each. The
  compiler's reads and writes at `'a` are 2.2 million of 28 billion instructions, so the test costs it nothing;
  `matrix-multiply` would encode 250 million times what it decodes again, 10% worse.
- *What must learn it:* the primitives over `K_ARRAY` (`runtime/prims.c:1940-1995`: `array_new`, `_length`, `_sub`,
  `_update`, `_from_list`, `_to_vector`, `_freeze`), the loops' and the JIT's versions of them, and vectors:
  `Vector.tabulate` freezes an array in place (`:1990`), so a flat array makes a flat vector, and a vector is a
  `K_TUPLE` that every tuple primitive reads.
- *What it means.* A second layout with a test at each access of every array, for programs that can write `RealArray`
  today. It is the last step, after calls, constructors and tuples, and only with copies of the polymorphic makers and
  readers at `real`.

**Who has to know** [read; every line opened]: `readers.txt`, in three lists: 37 places that are wrong as they stand (14
of them in the C of the heap, images and equality), about 45 that are right once `obj_kind` masks and
`obj_scanned_fields` subtracts, and those that never see such an object. Where S3 is wrong or silent:
- *"Every collector, and the image writer, ask one function"* (S3.3) is not so. `relocate_fields`
  (`runtime/gc/chunk.c:466-476`) walks `obj_length`: a frozen image loaded at another address would have a raw word
  moved as a pointer. The image writer does ask, and writes what lies past the answer as unit
  (`runtime/image.c:175-180`): the raw words would be lost.
- *`gc_select`* (`runtime/gc/gc.h:248-262`), the short cut for selectors in lazy programs, takes field *i* of a
  constructor by its number. S3.7 lists the line as a test of the kind; masking the kind is what makes it wrong: with
  values first, field *i* is another field or a raw word, and the collector itself then follows it. It must refuse an
  object with a count.
- *A vector is a `K_TUPLE`:* the maker of a literal vector of reals must not take it for a tuple. The first prototype
  did.
- *A datatype of a functor's body* keeps the layout the body gave it, whatever the instance's types say (`Ty.pinned`,
  `docs/ir.md:1103-1108`): which fields are raw has to be part of the layout that is pinned. The prototype works it out
  from the types, which no program here showed to be wrong and which would be.
- *A variable without a type.* Lower keeps none for 563 reads of constructors in the compiler (handlers' parameters,
  `defAny`); the prototype reads those as values. A maker and a reader that disagree there are the bug to fear, so a
  landing types them all.

**Which check finds a missed reader.** Three mutants of the raw VM, each with one reader left out, under `ray`, `tsp`,
`nucleic`, `barnes-hut` and the test [counted, `raw/c20.log`, `c22.log`, `c23.log`]:

| Left out | A plain run | `--gc-verify` | What finds it |
|---|---|---|---|
| the collector's scan | crashes, all five | stops before the first collection, all five: "a field that is no object's" | any program that makes one |
| `Runtime.share`'s comparison | two objects that differ in a raw word become one: a wrong answer, exit 0 | silent | only the test written for it |
| equality's walk | right at `-O1` and `-O2`, crashes at `-O0` | the same | only a test at `-O0`: from `-O1` the compiler writes equality functions of its own |

- The heap checker finds what follows a raw word, at once, and nothing else. The other readers each need a test that
  names them: sharing, equality at `-O0` and at an unknown type, an image saved and loaded at another address, a
  selector in rhc.
- `k` (every reader of a raw constructor checks the header's byte and stops) costs a compare a read; as a debug build it
  finds a maker and a reader that disagree, which the heap checker does not. It never fired.
- With everything on, `ray`, `tsp`, `nucleic`, `barnes-hut` and `simple` run clean under `--gc-verify`, with a
  collection every 100,000 bytes and with a small heap in each of the five old spaces. `--gc low-pause` is clean on
  three; `tsp` and `barnes-hut` reach the time limit there, as the pin does. The compiler, native and all raw, compiles
  itself to the same bytecode [counted, `raw/c17.log`, `c14.log`, `c24.log`].

**What it means.**
- *The decision on raw fields: they come in, for reals.* The five programs that keep reals in data run in 24 to 29%
  fewer cycles with everything on. No 64-bit number earned its place, and leaving them out takes both walks of equality
  off the list of readers, since `real` admits no equality [inferred]. The layout leaves room for them.
- *The order: calls, constructors, tuples.*
  1. *Raw arguments and results of known calls* (the decision on calls). 8 to 19% of instructions for five programs; in
     cycles 22.6% of `raytrace`, 9.0% of `nucleic` (both with constructors on, which do nothing for them) and 8.5% of
     `simple`. No object changes, the collector learns nothing new, and without them tuples lose.
  2. *Constructors.* 21% of `ray`'s cycles and 14% of `tsp`'s, no test at any reader. But of 20 programs only those two
     gain more than 1.1% of instructions, and no library does. They come second because they are the smallest step that
     proves the header, the collector and the images.
  3. *Tuples,* a trailing run of reals, each reader testing the byte. They are where programs and libraries keep reals.
     Here each field read tests; S3.7's one test an object is worth up to the 5 points between `t` and `u` on `nucleic`.
- *The convention that was tried:* a real argument goes in the next of xmm2 to xmm14 where the callee, or a function it
  passes the argument to, reads its bits; the VM's entry decodes; the first four results come in xmm0 and xmm2 to xmm4,
  for functions that only known calls enter. The return barrier's stub saves those four besides (`ms_emit_barrier`,
  `runtime/register/jit/masm.c:2106`). Limiting real arguments to functions of at most six parameters left `nucleic`
  with 1.1% of its 7.7 (`raw/c10.log`). Raw results alone can lose (+4.4% on `barnes-hut`): they need the arguments'
  question, who reads the bits.
- *Globals:* a global real's bits kept raw is a small change by itself, worth up to 13.4% of `mandelbrot`'s instructions
  and 4.1% of a library program's [estimate, from the census].
- *Loops:* the first plan put raw fields before loop passes for number code; for programs whose reals are in data these
  figures agree.
- *Against it.* A missed reader is memory corruption, and the heap checker does not find all of them (above). Two
  instruction sets, the interpreter, the JIT, the codecs and functors' layouts all have to learn a second form of six
  operations, for programs that the compiler, and most SML, are not. The first step alone, calls, takes a third to three
  quarters of the gain in the three programs with tuples and none of that risk: a roadmap short of time stops there.

**What must be agreed with concurrent-runtime, before its M16.**
1. The high four bits of the kind's byte belong to the *program*, written once at allocation as part of the header's
   constant. D39 A leaves them unused and stays as it is; **D39 B (age, remembered, pinned there) is closed**, so a
   survivor space's age goes to `pad` or a side table, as D39's *What would reopen it* has it. `pad` is not asked for.
2. `RUNE_GC_BITS` (`Makefile:1333,1868`, `runtime/gc/copy.c:64`, `runtime/gc/minor.c:147`) sets those bits on every
   copy: it is removed, or moved to `pad`, before the first raw object is made.
3. Nobody rewrites the byte of an object that may have a count: today suspensions, indirections and an array being
   frozen are rewritten (`runtime/value.h:429-456`), which have none.
4. Forwarding by compare-and-swap (its M17) copies the header it read before the swap: that byte has the count.
5. A collector's scan loop asks `obj_scanned_fields`, and nothing else, for how far to go.

**What would have flipped it.** Under 5% in cycles on `ray` and `tsp`: they are 20.7 and 14.3. Polymorphic readers
costing the compiler: 0.09%. Tuples paying alone would have made them a first step: they do not.

**Not established.** The interpreter, the JIT and the bytecode with raw fields: six instructions of each set need a raw
form, not written. 64-bit numbers: no program here keeps any in a declared field that is read often, so nothing was
gained. Images and `Runtime.save` of a raw heap were written but not run, nor any lazy program. Raw values kept across
calls (D12). Compile time of the prototype. Windows and AArch64. `a` and `r` only for reals.

### E11. Vector code

**Question.** Do Rune's numeric libraries (`lib/tensor`, `lib/fft`, `lib/sparse`, `lib/nn`, `lib/ml`, `lib/stats`) spend
their time in loops that vector code speeds up, and what is the cheapest way to have it? The last roadmap left
vectorisation out (`docs/plans/performance/ir-and-optimization.md:10889`) and named what would reopen it: "A front end
or library (numeric arrays) that makes such loops common" (`:10913`). The libraries are there now. **Settles:** D8 (a
milestone, a follow-on roadmap, or primitives of a library) and D13's question whether an instruction-set level beyond
the baseline is needed.

**How.** In the tree `.worktrees/cg-l` (E9's state: B of E6, E7's allocator, E8's selection). Paths of data are under
`results/E11`, whose `README.md` lists scripts and commands. Four steps:

- Forty-six workloads: every example of the six libraries that has a build file, and the benchmarks
  `tests/lib/tensor/bench.sml` and `tests/lib/nn/bench.sml`; compiled whole at `-O2` by the pin's compiler, run natively
  under callgrind, whose exact counts are laid over the machine code. Four run for over 9,000 million instructions and
  were left out.
- The loops of six of them through LLVM 18 by E1's translation, with obstacles taken out one by one.
- Four kernels (dot, axpy, matrix product, an FFT's butterfly) in SML, and by hand in C at one double, SSE2, AVX2, and
  AVX2 with fused multiply-add. Digests of the results' bits are compared.
- C kernels and FFTW behind the hooks that `lib/tensor` and `lib/fft` have, on whole workloads.

"B+checks" is B with E5's removal of checks, without its step `combine`. Cycles are the least of five or seven under a
load of 25 to 48; differences under 20% are not established.

**Result 1: the time is not in loops over reals.** Medians, in % of the instructions after start-up [counted,
`tables/census.txt`]:

| | Workloads | Loops over flat reals | The same and code left to the JIT (greatest) | The VM's C | A closure called for each element | Loops over bytes |
|---|---:|---:|---:|---:|---:|---:|
| `lib/fft` | 7 | 4.0 | 4.1 (46.2) | 17.4 | 0.9 | 23.2 |
| `lib/ml` | 7 | 9.0 | 11.8 (32.4) | 30.4 | 3.9 | 0.3 |
| `lib/nn` | 6 | 6.8 | 18.1 (28.7) | 16.7 | 32.6 | 0.0 |
| `lib/sparse` | 8 | 6.8 | 7.5 (29.7) | 46.4 | 3.9 | 0.4 |
| `lib/stats` | 7 | 9.0 | 9.2 (19.2) | 22.7 | 6.6 | 0.9 |
| `lib/tensor` | 7 | 0.7 | 1.6 (70.3) | 62.2 | 2.1 | 0.0 |
| all | 42 | 6.8 | 9.7 (70.3) | 24.1 | 4.3 | 0.5 |

Three of the 42 are over a third: `lib/tensor`'s own benchmark (70%), a spectral estimate (46%) and an SVD (38%). Eight
workloads, four of `lib/tensor` and four of `lib/sparse`, run for under 100 million instructions, and their C is mostly
what loads a program. They do not make the picture: over the 33 of 200 million and more the medians of the three columns
are 8.5, 10.7 and 20.8. The rest of the time goes elsewhere: PNG files (the bytes), printing of reals and GMP (the C),
elementwise operations that call a function of the user for each element (`lib/nn`), polymorphic slots.

And the loops over reals are mostly not a vectoriser's. The 32 with 3% or more of their program hold 206 points of share
together [counted, `tables/loops.txt`; the kind read in the source]:

| What the loop does | Loops | Points | Can vectors take it with the same bits? |
|---|---:|---:|---|
| Writes no real: a sum, a search, a walk of a tree | 14 | 97 | no: a sum in lanes is another sum |
| Writes down a column of a matrix stored by rows (`lib/tensor/lapack_spectral.sml:341`, `:536`, `:583`) | 7 | 56 | no gain: the elements are not neighbours |
| Writes neighbouring elements | 9 | 37 | yes; the largest is 8.4% of its program |
| Writes through an array of indices (`lib/ml/ml_svm.sml:1176`) | 2 | 15 | no, without gather and scatter |

The program with most of the third kind, `fft-autograd_fourier_filter`, has 12 points in two such loops and 12 more in
small ones. Made four times faster, that is 9% of the program, or 18% if every small loop followed [inferred]. No other
comes near it outside the matrix product.

**Result 2: the matrix product runs on the JIT.** The hottest loop of all, the 4x4 inner kernel
(`lib/tensor/tensor_storage.sml:1974`), keeps sixteen sums and reads eight elements a round. The native back end refuses
it, "out of registers for the temporaries of one item" (`lib/native/backend/alloc.sml:535`), leaves the function to the
JIT and says so only under `RUNE_NATIVE_STATS`. It is the one function left out of 1,269, and it is 61% of the tensor
benchmark, 20% of `transformer_lora_muon`, 18% of the nn benchmark. B with E7's allocator refuses it too. Written two
rows at a time, with the same sums in the same order (`results/E11/patches/tensor-2x4.patch`, some thirty lines), it is
native, and the library's tests of the product pass:

| Tensor benchmark | Instructions, millions [counted] | Cycles, the pin's = 1 [timed, load 27 to 33] |
|---|---:|---:|
| Pin | 968 | 1.000 |
| Pin, two rows | 695 | 0.695 |
| B, two rows | 483 | 0.505 |
| B+checks, two rows | 446 | 0.477 |
| The product in C, scalar | 409 | 0.488 |
| The product in C, SSE2 | 319 | 0.375 |
| The product in C, AVX2 | 298 | 0.366 |
| The product in C, AVX2 with fused multiply-add | 293 | 0.348 |

The four lines for C are over B+checks. Scalar C gains nothing on it. Vectors take 23% of the cycles that are left, 21%
of them with SSE2 alone. On the nn benchmark the same steps read 1.000, 0.907, 0.810, 0.775, and 0.754 with AVX2: what
vectors add there is not established. The SVD gains 2% of its instructions from the product in C, and the image, audio
and MRI examples nothing from the product or from FFTW. FFTW takes 7% of the instructions of
`fft-autograd_fourier_filter` [counted, `raw/accel.tsv`].

**Result 3: most of the distance to C is scalar.** Instructions / cycles for one element, one multiply-add or one
butterfly, over small arrays [counted; timed, load 32 to 41; `raw/kern.tsv`]:

| | Pin | B | B+checks | C, scalar | C, SSE2 | C, AVX2 |
|---|---:|---:|---:|---:|---:|---:|
| dot, in order | 30.1 / 11.8 | 16.1 / 6.1 | 10.1 / 4.3 | 6.0 / 3.2 | | |
| dot, in lanes: other bits | | | | | 2.5 / 1.1 | 1.0 / 0.5 |
| axpy | 38.0 / 16.5 | 15.0 / 6.2 | 10.0 / 4.0 | 5.5 / 2.9 | 3.3 / 1.6 | 1.2 / 0.8 |
| matrix product, by rows | 47.7 / 22.9 | 22.5 / 10.2 | 21.5 / 9.0 | 6.1 / 3.0 | 3.8 / 1.7 | 1.7 / 1.0 |
| butterfly | 141 / 61.4 | 71.1 / 29.2 | 56.1 / 25.1 | 27.0 / 13.0 | 20.0 / 9.7 | 9.5 / 6.4 |

The pin takes 3.7 to 7.6 times the cycles of scalar C, B+checks 1.3 to 3.0 times. Vectors are 1.3 to 1.8 times faster
than scalar C with SSE2 and 2.0 to 3.5 with AVX2. The scalar work comes first in size and in order: a vector loop needs
the same things out of the way. A blocked product in C shows vectors at their best: 5.1 cycles a multiply-add
scalar, 1.1 with SSE2, 0.7 with AVX2; the two-row kernel in SML takes 4.0 with B+checks (`raw/micro.txt`).

**Result 4: why LLVM vectorises none of it.** The loops over flat reals of six workloads, 1,344 with those that share
library code counted again [counted, `raw/vstat.tsv`]:

| Taken out of the way | Vectorised at AVX2 |
|---|---:|
| Nothing | 0 |
| Overflow, bounds and polls | 4 |
| And the tag of an index | 211 (16%) |
| And reals may be reassociated | 363 (27%) |

For `lib/tensor` polls alone, polls with overflow and polls with bounds were tried as well: 0 of 255 each time. All must
go at once. With all of them gone what refuses is a number of rounds that is not known before the loop (half of the
loops), a value used after it, control flow inside, and arrays whose ends LLVM cannot name. The four kernels behave the
same: 0 of 4 with any one obstacle left, 3 of 4 without them, and the sum only with reassociation. The tag is LLVM's
obstacle and not ours: E8's selection already addresses with the tagged index times four.

A vectoriser of our own on `Low` would start from what B+checks leaves. In the tensor benchmark's image that is 253
loops over flat reals: 72 call something, 156 keep an overflow test, 12 a bounds test, 8 have control flow, and 5 are
clean but for the poll [counted, `raw/own.tsv`]. It would have five loops to work on.

**Result 5: three routes.** Lines are [estimate] but where a source is named.

| | A vectoriser on `Low` | Vector types in the language | Whole-array primitives |
|---|---|---|---|
| Gain on these workloads | none today; at most 9 to 18% of one program outside the product | what a library's author writes: the product, some elementwise loops | 23% of the cycles of the tensor benchmark; nothing established elsewhere |
| Lines | 4,000 to 6,000; OxCaml's is 3,266 for one block at a time, off by default, and LLVM's loop part about 24,000 (S1) | 3,000 to 4,000; OxCaml's descriptions and selection are 2,303 for amd64 and 1,243 for arm64 | about 150 for a product's kernel, about 300 with axpy and its like; the C of E11's kernels is 59 |
| Compile time | an analysis of every loop | none for who does not use them | none |
| Needs first | B, E5's checks, polls taken out of the loop, tests of overlap, vectors in the allocator, the JIT and the interpreter held to the same bits | registers and slots of 16 bytes; every operation three times (C, the JIT, native code) | nothing |
| AArch64 | its own selection | its own selection | GCC's vector types: the same source |
| The same bits | element by element yes; sums never | as written | the same digests, by test, for every kernel in order at one, two and four doubles; not with fused multiply-add, nor for a sum in lanes |
| Who maintains it | the back end, with every new operation | the instruction set, the JIT, the back end | a file of C |

A call of such a primitive costs 127 instructions and 70 cycles (`raw/call.txt`), so it pays from about five elements
against today's code and about twenty against B+checks. The hooks exist: `Blas.registerBackend`
(`lib/tensor/blas.sml:99`), `FftBackend.registerBackend` (`lib/fft/fft_backend.sml:86`), `SparseBackend.registerBackend`
(`lib/sparse/sparse_backend.sml:54`); each default is SML. No library outside can stand behind them today, since the FFI
lends only byte arrays and copies them both ways (`docs/ffi/layout.md:49`, `lib/ffi/runtime/memory.sml:32`). Reals of 32
bits lie in byte arrays (`lib/tensor/tensor_dtype.sml:89`, `:561`), which no route reaches as it stands.

**Result 6: two leaf functions are worth more than vectors.** `Int.abs` and `Real.isNan` are calls of C
(`lib/basis/int.sml:35`, `lib/basis/real.sml:27`), and `Real.isFinite` calls the second. A call costs 79 instructions
and 42 to 49 cycles more than the same in SML (`raw/leaf.txt`). Finite checks and PNG's filters make them often: at that
price they are 6.4% of the instructions at the median and over 12% in 14 of the 42 workloads [estimate from counts,
`tables/leaf.txt`]. Written in SML (`results/E11/patches/basis-abs-isnan.patch`, three lines), six workloads take 0.882
of their instructions and 0.880 of their cycles as a geometric mean, 0.82 to 0.95 each, and print the same; the 6,658
checks of the Basis suite on `Int`, `Real`, `Math` and `Int16` pass as before (`raw/basistest.txt`).

**What broke.**

- The allocator's refusal of many reals (E9's defect) is not a corner case: it takes the main kernel of `lib/tensor`, in
  every program that multiplies matrices, and nothing is said. Reproducers: `tests/micro.sml` with the argument `44`,
  and `results/E9/tests/manyreal.sml`.
- E5's `combine` makes a butterfly of 145 instructions out of one of 56 (`b-checks-combine` in `raw/kern.tsv`). Its
  cloned loops are slow where a function falls back to the JIT: the 4x4 kernel takes 179 instructions a multiply-add in
  place of 31, and the tensor benchmark 3.9 times its instructions on the pin.
- `lib/fft/stft.sml` never asks the hook of `FftBackend`, so no back end can reach the audio example.
- `Int.abs` has no form in line. DEFECTS C5 has `real_is_nan` and not this one.

**What it means.**

- *D8: no milestone, and no vectoriser in this roadmap.* The evidence favours whole-array primitives, as a small
  follow-on of `lib/tensor` and not of the compiler, and after three cheaper things: the kernel two rows at a time
  (today) or an allocator that spills reals inside one item; `Int.abs` and `Real.isNan` in SML; then B and the removal
  of checks.
- *The primitive.* The kernel of one packed block is enough, about a quarter of a million multiply-adds at 64x64x64: SML
  keeps the packing, the bounds and the loops between blocks, and polls between them, so a collection or a fiber waits
  some 0.1 ms [inferred]. It is one C function with GCC's vector types, compiled with `-ffp-contract=off`, whose digest
  a test holds to SML's at each width. A dot product in lanes may only have a name of its own that promises its order.
- *D13: no level beyond the baseline.* SSE2 is x86-64's baseline and takes 21% off the tensor benchmark's cycles where
  AVX2 takes 23, a difference that is not established; NEON is AArch64's. The compiler needs no `-march`, the cache no
  new key, an executable no check at its start. If AVX2 is wanted later it belongs inside that one C function and is
  asked for at run time (`__builtin_cpu_supports`), since its results are the same bits. Fused multiply-add is never
  chosen silently: it changes the bits of the matrix product and of the butterfly (`raw/kern.tsv`), and SML has
  `Real.*+` for who wants it.
- *Vector types* can wait for a user. They are the only route by which a library's author can write a kernel nobody
  foresaw. They cost the most machinery, and B's raw reals (D14) have to exist first.
- *What helps the numeric libraries more* [counted]: elementwise operations that call a closure for each element (33% of
  `lib/nn` at the median, over half of `fft-autograd_fourier_filter`), column walks in `lib/tensor/lapack_spectral.sml`,
  and the C of printing and of leaf functions. The first is specialisation in Mid.

**The strongest case against.** The workloads are examples and tests, small so that they run quickly, and a quarter of
them end in a PNG. A user of `lib/tensor` or `lib/nn` runs large products, and there the block above is nearly all of
the time: 4.0 cycles a multiply-add in the best SML of this experiment against 1.1 with SSE2 and 0.7 with AVX2. That is
four to six times, and no scalar work closes it. A numeric library five times slower than others is little used for
large work. This is an argument for the primitive, and for doing it soon; it is hardly one for a vectoriser, which must
leave the sums of a dot product alone. It also argues for lending a `RealArray` to a C library through the FFI: OpenBLAS
would bring threads and larger blocks as well.

**What would have flipped it.** Loops over neighbouring reals with a third of the time in several libraries, or a
vectoriser finding most of them clean after B+checks. The loops over reals hold 7% of the instructions at the median,
and B+checks leaves 5 of 253 clean.

**Not established.** Compile time of a vectoriser. Anything on AArch64: nothing was run there. Differences between SSE2
and AVX2 on whole workloads. The four workloads over 9,000 million instructions. The size of the matrices that users
have. The gain of the two patches on B for other programs than the two benchmarks. Whether loops of our own could be
cleaned further by testing a whole range before the loop, which E5's `ver` and `sum` do only in part.

### E12. A tier 3: SML, C, a cheaper variant, or none

**Question.** Whole programs have `--native`. The REPL, `Runtime.link`, a bare `.rbc` and SML called back from C have
tier 2 at most. Is a tier 3 for them worth building, in which language, and what is the least that serves? **Settles:**
tier 3 in SML, in C or none; its trigger and its input; what becomes of tier 2; the order with M23 of the
concurrent-runtime roadmap.

**How.** In the tree `.worktrees/cg-j`. Three things were built. (1) The back end's allocator, with its liveness, in C
beside the SML it is in today, on E3's dumps (`alloc/`). (2) A prototype that loads a program's native code into the VM
that is running it (`patches/t3-load.patch`, 270 lines over 17 files), and native code of programs compiled a unit at a
time, which `rune --units --native` refuses today (`src/driver/main.sml:1995`). (3) A model of what native code made at
run time would win, from each function's instructions on tier 2 and as native code (`scripts/p3-model.py`,
`p3-trigger.py`), held against the prototype. Programs: the MLton set at `-O2`. The SML back end is the pin's with E4's
ten patches (p10), and where it says so its code is taken as E8's, 0.876 of today's instructions.

**Result 1: the same algorithm costs 5 times as much in Rune's SML as in C: 2.3 times for the SML, by MLton, and 2.3
again for Rune.** One pass of liveness, ranges, linear scan and spills over the functions of `hamlet` (59,043 items);
every version gives the same registers [counted; timed, load 13 to 14; `raw/alloc.hamlet.log`]:

| | Instructions an item | to C | Cycles an item | to C |
|---|---:|---:|---:|---:|
| C, gcc -O2 (clang the same) | 1,631 | 1.00 | 1,250 | 1.00 |
| The back end's SML (p10), MLton | 3,705 | 2.27 | 3,587 | 2.87 |
| The same, Rune's native code | 8,412 | 5.16 | 6,894 | 5.52 |
| The same, tier 2, warm | 11,159 | 6.84 | 7,965 | 6.37 |
| C's data structures in SML, Rune's native code | 8,183 | 5.02 | 5,105 | 4.09 |
| The pin's SML, Rune's native code | 14,904 | 9.14 | 13,133 | 10.51 |

Over the compiler's own 473,941 items the ratios are 4.96, and 6.55 on tier 2 (`raw/part1b.log`). p10 allocates 1,961
bytes an item, 116 MB a pass; the version with C's arrays 79. That version runs no fewer instructions, so allocation is
not what makes SML slow here; it is a quarter of the cycles (6,894 and 5,105).

*From cold* the picture is another. The first 20 functions of `hamlet`, less the start: C 1.15 M instructions, native
SML 4.7 M, tier 2 39.8 M, which is 35 times C [counted, `raw/alloc.cold.tsv`]. After 400 functions tier 2 is still at
twice the native code.

**Result 2: a compile.** Instructions of the machine [counted, `raw/tier2-cost.txt`, `raw/p2-cold.*.tsv`]:

| | an operation of `Low` | a function of the compiler | once |
|---|---:|---:|---:|
| Tier 2's compiler, in C | 10,634 | 361,700 | |
| Tier 1's | 9,000 | 306,100 | |
| SML back end (p10), native, `-O1` | 27,967 | 950,000 | |
| SML back end (p10) on tier 2, warm (`hamlet`, `-O2`) | 51,143 | | |
| the same, cold, programs of 280 to 2,700 operations | 95,000 | | about 130 M |
| the SML back end's work in C [estimate: Result 1's ratio] | 5,600 | | |

- *Tier 2's compiler is not cheap.* It is 2.6 times as fast as the whole SML back end is natively, and by the estimate
  that back end in C would be nearly twice as fast as it. 157 to 193 microseconds a function [timed, load 19], where the
  JIT's roadmap had 76 for hot ones. A sixth of it is one function that writes one byte (`x64_byte`, 17.6%); a label
  made and freed for each byte of bytecode is 6.4%, `malloc` and `free` 10%. A trial that changes some 25 lines
  (`patches/tier2-compile-time.patch`, for x86-64 alone: the byte written in line, a label's memory freed only where it
  has some) takes 20% off tier 2's compile and off tier 1's, 0.84 of the cycles, and makes code of the same size
  [counted; timed, load 23; `raw/vmfast.txt`].
- *The SML back end as native code* costs 30,000 instructions an operation at `-O2` in the median of 23 programs (17,000
  to 67,000 beyond the smallest; `hamlet` 38,600), and nothing extra the first time: 6 M instructions for a program of
  300 operations where the one on tier 2 pays 160 M [counted, `raw/p2-cold.nat.tsv`]. By function 0.3 to 2.2 M;
  `nucleic`, with functions of 174 operations, 11 M and twice the median an operation.
- *One hot function* through the whole back end: `Terms.unify1` of `boyer`, 60 operations and 29% of the program's time,
  costs 1.25 M instructions natively and 26.6 M on tier 2, whose compiler is cold; it saves 96 M of the run [counted,
  `raw/one-function.txt`; the saving by samples].

**Result 3: native code is worth 28% of tier 2's instructions, in a handful of functions, and who compiles them hardly
matters once the compiler itself is native code.** 23 programs of the MLton set that run 0.02 to 2.9 G instructions on
tier 2: native code runs 0.743 of them (geometric mean; median 0.719) [counted, `raw/p4-table.txt`]. 95% of the time is
in 8 functions and 330 operations in the median program; the most is 66 functions and 4,704 operations (`mlyacc`)
[counted by samples, `raw/p3-model.1.0.txt`]. What is won of tier 2's instructions, the compile taken off, median of 22
programs (without `pidigits`, whose time is GMP's) [estimate, from counts: `raw/p3-trigger.*.txt`]:

| Compiled | functions, operations | C | SML, native | SML, on tier 2 in the host |
|---|---:|---:|---:|---:|
| Every function that runs, at the start | 63, 3,188 | 23.4 | 8.7 | -15.0 |
| After 1,000 calls and turns of loops | 18, 788 | 26.1 | 21.7 | 1.0 |
| After 10,000 | 12, 426 | 26.1 | **24.9** | 4.0 |
| After 30,000 | 10, 248 | 24.5 | 23.8 | 3.4 |
| After 100,000 | 8, 191 | 21.8 | 20.6 | 0.4 |
| After 10,000, with E8's code and what its passes cost | 12, 426 | 34.5 | 32.3 | 11.4 |
| After 10,000, runs a tenth as long | 8, 191 | 19.6 | 13.2 | -140.5 |
| After 10,000, runs ten times as long | 18, 788 | 27.6 | 26.9 | 23.0 |

- *C is worth one point* over native SML at the length of these runs (about a third of a second), under one at ten times
  it, and six at a tenth of it: 30 ms.
- *SML that runs in the program's own VM, on tier 2, is the worst of the three:* it has to be warmed by the program it
  serves. It wins nothing before some 600 M instructions of tier 2 in the median, against 35 M for native SML and 6 M
  for C. The model charges it 140 M once and 51,143 an operation, which is kind: cold, an operation costs more
  (Result 2).
- *The trigger is flat.* From 1,000 to 100,000 calls and turns the gain moves by four points. Tier 2's own is 100
  (`runtime/register/jit.c:18-19`).
- *The rest of the set runs for seconds,* 1.8 to 283 G instructions, and pays any compile: over its 49 programs native
  code runs 0.711 of tier 2's instructions (median 0.713), with 95% of the time in 5 functions and 160 operations
  [counted, `raw/p3-all.txt`].
- *`tests/perf` at its default sizes runs for milliseconds* (5 to 33 M instructions; native code 0.591 over 13
  programs), and there nothing pays but C, and it not always: compiled at the start, by the native SML, the median of
  the 9 programs long enough to sample costs three runs more. Five of them are one function of 340 to 2,040 operations,
  up to 61 M instructions to compile. So a trigger has to weigh the work done against the function's size, not count
  calls alone.

**Result 4: native code can be loaded into a program that runs; the prototype does it, and the model holds.** What
stands in the way at the pin is small: `nat_load` is called once in a process (`runtime/register/jit.c:163-164`), never
from `jit_grow` after a `Runtime.link` (`jit.c:336`), and the frames of a function are taken to be all of one layout
(`Function.native_slots`, `runtime/register/jit/aot.c:470`). The prototype stops at the poll that tier 2 and the
interpreter have (`vm->interrupt`), goes to the driver with the frame exact, and loads there. Its second form gives the
native code function numbers of its own, beside the old: calls go to it through the table of calls that compiled code
reads, while the frames under way go on in the bytecode and climb to tier 2 again. In both forms tier 2's code of these
functions is taken back. Loading takes 1.2 to 5.0 ms for programs of up to 21,000 operations and 7 to 14 for 53,000 to
61,000, much of it for the second form's own tables, and 26 and 56 ms where 560,000 and a million frames were under way;
the first form took 0.4 to 0.7 on three small programs [timed, load 23].

All of a program's native code, loaded while it runs, 23 programs, three moments; every one of the 69 runs prints and
exits as the plain run does [counted, one run each; `raw/p4-load.tsv`, `raw/p4-table.txt`]:

| Loaded | after 2 functions of tier 2 | after 20 ms | after 100 ms | from the start |
|---|---:|---:|---:|---:|
| Of tier 2's instructions, geo. mean | 0.776 | 0.858 | 0.899 | 0.743 |
| Median | 0.744 | 0.835 | 0.932 | 0.719 |

The model of Result 3 -- tier 2 up to the moment, native code after it -- is 1.0 point too good in the median for the
first moment, 3.0 for the second and 2.5 for the third. The loading is most of what it leaves out.

- *One hot loop that never returns gets nothing:* `checksum` stays at tier 2's figure, since its time is one activation.
  It needs an entry into the native code at the head of a loop. The VM has the table for it (`co->osr_pcs`, which
  `nat_load` fills for the top level alone, `aot.c:453-460`); what is missing is a stub for each head that takes the
  bytecode's registers to the native code's places, which the compiler knows, since both are made from one `Low`
  [inferred].
- *Results in registers* (D29 B of the roadmap before) are refused in a program that has begun (`aot.c:482`): the
  prototype compiles without them, which costs nothing here: 1.0005 of the instructions over 22 programs, 1.005 at most
  [counted, `raw/p4-plain.tsv`].
- *Tests:* 77 programs of `tests/aot` and `tests/lang`, each at six moments and with two sets of thresholds and
  nurseries, one of them with the heap checked at every collection: 924 runs print and exit as the plain run does, 457
  of them with code loaded [counted, `raw/tests.log`, `scripts/t3-lang.sh`].

**Result 5: what it costs the program that hosts it.**

| | In the program's heap | A second VM in the process | A compiler process beside it |
|---|---|---|---|
| Heap | 6,100 to 6,600 bytes an operation (`raw/heap-cost.txt`): 2.7 MB for 426 operations, two thirds of the nursery; and the compiler's live data, 30 MB, in every full collection | its own | its own, 44 to 53 MB [counted] |
| `--count`, `Runtime`'s counters, `--heap-limit` | change with what is compiled: a program's count is no longer its own | kept, if counted apart | kept |
| `Runtime.save`, `fork` | the compiler goes into the image; refused in a process started with native code (`runtime/image.c:421,440`) in all three | refused | refused |
| Start | a bare `.rbc` has no compiler: 275 M instructions to load it on tier 2 | the same, or 178 M native | 178 M, 80 to 110 ms, once [counted; timed, load 21]; then 7 M for a program of one line |
| What stops it now | nothing in the REPL, which holds the compiler | process-wide state: `the_program`, `jit_landing_seen`, `the_vm`, `native_loaded` (`jit.c:89-97,163`), eight in `gc/caf.c:386-407`, `isa_regs.c:394-398`, `the_compaction`, `the_share`, `intinf.c:346`, the terminal's and the signals' in `sys_posix.c` | a protocol, and `Low` on the wire: it has no codec (`Mid` has, `midcodec.sml`) |

A compiler on tier 2 pays 133 M instructions for a program of one line, 19 times what the native one pays
(`raw/startup.tsv`).

**Result 6: the cheaper variants.**

*(a) Better bytecode for tier 2 (Sista).* The bytecode has been through the optimiser already. On tier 2, whole
programs, 19 of the MLton set, to `-O2` [counted, `raw/p6-units.tsv`]:

| | `-O0` | `-O1` | `-O2` | `-O3` | `-O2`, a unit at a time | native, `-O2`, a unit at a time | native, `-O2`, whole |
|---|---:|---:|---:|---:|---:|---:|---:|
| Geo. mean | 2.336 | 1.046 | 1.000 | 1.000 | 1.088 | 0.814 | 0.719 |
| Median | 2.053 | 1.017 | 1.000 | 1.000 | 1.047 | 0.829 | 0.717 |

All that `-O2` adds over `-O1` is 4.6%, and `-O3` adds nothing. What a run-time optimiser could still give the bytecode
without a profile is what the units cost, 8.8%, and that is inlining over units (`tensor` 1.45, `knuth-bendix` 1.39),
which the compiler can do when it compiles the unit, with no tier.

*(b) The REPL and its libraries ahead of time.* The prototype compiles the REPL a unit at a time, as `make` does, with
native code of every unit: the compiler, the Basis and the REPL, 31,055 functions, 584,261 operations, 27.9 MB of code.
It starts from the REPL's image, as `bin/rune-repl` does; what is typed runs on tier 2 in both [counted, three rounds
within 0.01%; timed, load 23, medians of three; `raw/repl.tsv`]:

| Declarations typed | Today, M instructions | Native | | Today, ms | Native |
|---:|---:|---:|---:|---:|---:|
| 0 | 653 | 795 | 1.22 | 227 | 377 |
| 10 | 1,259 | 891 | 0.71 | 607 | 451 |
| 20 | 1,511 | 983 | 0.65 | 775 | 512 |
| 50 | 2,074 | 1,259 | 0.61 | 1,298 | 711 |
| 100 | 2,877 | 1,782 | 0.62 | 1,764 | 1,135 |

- *The first ten declarations cost 96 M instructions rather than 607 M,* since the compiler no longer warms up. Later
  ones cost 10.5 M rather than 16 M each.
- *The start is dearer by 142 M,* which is the reading and checking of the image of native code. An executable has its
  code linked in and pays none of it (`hello`: 1.3 M against 0.7 M in all, `raw/hello.txt`).
- *Native code for what is typed* would add 4%: a declaration is 14 operations of `Low` at `-O2`, 0.4 M instructions of
  the native back end [counted: 1,224 operations for 90 declarations; the sum is an estimate]. So no trigger is needed.
- *What it loses today:* `:save-image` (`src/repl/commands.sml:206`), since a run with native code saves nothing.

*(c) E3's features in tier 2's C.* E3's simulator with tier 2's 6 general homes and 14 for reals in place of native
code's 9 and 13, over E3's 48 dumps [counted, `raw/sim6.txt`; in % of the native code's instructions, so a quarter less
of tier 2's]: spills and moves cost 14.5 with the six and 12.3 with the nine. Holes save 2.2, holes with hints and
joined moves 2.4, everything E3 has 4.7 (median 3.1). By what tier 2's instructions are for (`scripts/p6-roles.sh`),
loading homes after calls and writing them back before is 3.8% of them (median 3.6, the most 10.7, `nucleic`): the
ceiling of a better allocator there. Six general homes hold 84 to 99% of the uses. The rest of native code's lead is in
the instructions' own work: it is made from `Low`, which knows representations that the bytecode has lost.

**What broke.** In the prototype, the first two mended since: (1) three of the first 69 loading runs ended with "a frame
returns to no code", because the driver loaded when the interpreter had just handed it an address in tier 2's code,
which the loading then took back; code may be taken back only when the interpreter has the frame. (2) A load due while
SML was called back from C made the callback fail, since the poll left the callback's own loop. (3) `wc-scanStream`,
loaded at 20 ms in the midst of a recursion a million calls deep, runs 1.49 of tier 2's instructions: every frame that
returns into code taken back is walked, and the collector then reads the whole stack again. No code need be taken back
if a jump at the old code's entry leads to the new [inferred]; the frames under way then finish in tier 2's code.

In Rune, a wrong result found on the way: *with debug mode on, every callback from C that polls fails.* The debugger
sets bit 2 of `vm->interrupt` (`runtime/debug.c:60`), at which the plain interpreter's poll returns to a driver
(`runtime/register/interp.c:84-90`); in a callback that is `runtime/callback.c:75-77`, which takes the return for a
failure and gives C the default. A `qsort` with an SML comparison leaves its array unsorted, with no message
(`repro/debug-callback.sml`) [counted, on the pin]. And a cost: tier 2 makes, and frees, a label for each byte of a
function's bytecode (`runtime/register/jit/compile.c:1383-1386,1563`) and writes its code a byte at a time through a
call with a check of the room (`runtime/register/jit/x64.c:38-40`): 24% of its compile time together.

**What it means.**
- *No tier 3 in C.* It would win one point over the SML that exists at runs of a third of a second, six at 30 ms, and it
  is a second copy of 5,200 lines of back end, with E8's 1,500 and E7's allocator to come, kept in step by hand.
- *No tier 3 that runs on tier 2 inside the program it serves.* It loses on runs under about 600 M instructions.
- *What pays is the back end that exists, as native code, resident, and used where a unit is linked.* It needs no
  trigger: a function that has not run has no frames under way, so nothing is taken back and nothing is numbered twice.
  The input is the unit's `Low`, which the process that compiled it still has. In order of what each brings:
  1. `rune --units --native`, a unit's native code kept beside its bytecode (F14 of the roadmap before), and the REPL an
     executable made so: 0.6 to 0.7 of a session's instructions from ten declarations on, with the VM as it is; then
     `rprolog`, `rscheme`, `rlisp` and `rhc` with their libraries. It needs an image that can hold a native program's
     frames, for `:save-image`;
  2. the loader: a unit's native code taken by `jit_grow` when the unit is linked (Result 4: the work is small);
  3. the back end in the REPL's own program, and each unit typed compiled as it is linked;
  4. small functions of a unit offered in line to the units after it: 12% of native code's instructions (`units-O2` to
     whole), 8.8% of tier 2's.
- *A trigger, if one is wanted,* for a loop typed as bytecode or a unit without native code: 10,000 calls and turns of
  loops. Tier 2's code keeps no counter, so a timer that looks at the running frame is the cheaper way [inferred].
- *The best tier 3 all the same:* the same back end, native, in the process that has the unit's `Low`; triggered as
  above; the new code beside the old, reached by a jump at the old entry; a stub at each head of a loop for a frame
  under way; results in registers left out. It is step 3 with a trigger, and starts from `patches/t3-load.patch`.
- *Tier 2 stays,* as what runs a bare `.rbc`, a function until its native code is there, the debugger and the oracles.
  It gets the repair of its compile time and nothing of E3: at most three points for a second allocator in C.
- *A bare `.rbc`* gets nothing from any tier 3: it has no `Low`, and its compiler is 275 M instructions away.
  `rune --native` on it is the answer. *Callbacks from C* run in the plain interpreter by design
  (`runtime/register/interp.c:286-291`), which no tier changes; native code there is F14's and needs its own stack, so
  after M23.
- *Order.* Steps 1 and 2 may come before M23: they load at a link, where no code has to be taken back, and touch neither
  the polls nor the frames that M23 changes [inferred]. A trigger after it, since taking code back is allowed only at a
  stop that walks every fiber's stack (D57 of the concurrent-runtime roadmap).

*The strongest argument against:* a REPL's programs are short, and the units' native code gives up 12% of what whole
programs have; whoever has a long run can compile it. The numbers answer half of it: step 1 makes the REPL itself
faster, whatever is typed to it.

**What would have flipped it.** C at ten times rather than five would have made a C back end worth its copy at runs of a
tenth of a second; it is five, and the difference is worth more to the ahead-of-time compiler, where it is spent for
every user. A hot set of hundreds of functions would have asked for a trigger with a budget; it is 8 functions in the
median. `-O3` or a better order of bytecode gaining on tier 2 would have favoured Sista's split; it gains nothing. None
did.

**Not established.** What a profile would add to either form of code: inlining by it was not tried. Cycles of the loaded
code: only instructions were counted, one run each at a load of 20 or more. The stub at the head of a loop is designed,
not built. The jump at the old entry likewise. A second VM in the process was read, not tried. AArch64 and Windows were
not run. The C back end's 5,600 instructions an operation rest on the allocator's ratio; selection may differ. What
`--runtime` with several workers does to loading.

### E13. Rune without the stack bytecode

**Question.** What is lost when the stack bytecode and its VM go, what replaces them as the reference of the oracles,
and when can they go?

**How.** In the tree `.worktrees/cg-y` at `f384075dac`.
- *The trial removal:* `remove-stack.patch` and `replace-oracle.patch`, made by `results/E13/scripts/remove.py`,
  `results/E13/scripts/remove_gen.py` and `results/E13/scripts/replace_oracle.py`.
- *The oracles against mutants:* `results/E13/scripts/e13.py`. A mutant is an exact edit of the compiler or of the VMs,
  or a fault asked for by an environment variable (`RUNE_FAULT`, `RUNE_REGVERIFY_INJECT`). Each program of the sample is
  compiled for both targets and run in ten ways: the stack VM at `-O0`; the registers at `-O0` interpreted, at tier 1,
  at tier 2, native, and interpreted by a VM whose `prim_fast` declines everything; the registers at `-O2` interpreted,
  at tier 2 and native; and both VMs under `--count` at the default level. The record says what each oracle would have
  said (`raw/mut/`, `results/E13/scripts/report.py`).
- *The samples:* 85 programs of `tests/lang` and `tests/opt/prims.sml` among them for a fault of the VMs, 31 for one of
  the compiler (85 for four of them), 5 or 6 for an injected one, and 15 named ones more for nine that the samples
  missed. The unchanged compiler and VMs differ nowhere on 183 programs, but for `basis.runtime`, which reads the counts
  that native code does not keep.
- *The rest* is read, or taken from the runner's histories (`results/E13/scripts/share.py`,
  `results/E13/scripts/saving.py`). No level of the runner and no mutant campaign was run.

**Result: the trial removal** `[counted]` (`raw/lines.txt`, `logs/build-removed-1.log`, `logs/lang-removed.log`). `make`
and `bin/runeisa` build without the stack, and `tests/lang` and `tests/errors` pass on `runevm`: 1,098 of 1,098 tests.
62 files change: 4,540 lines go, of them 1,418 generated, and 182 come.

| Folder | Lines removed | of them generated | Added |
|---|---:|---:|---:|
| `runtime/stack` | 2,099 | 1,341 | 0 |
| `src/isa` | 1,300 | 0 | 18 |
| `lib/compiler/backend` | 525 | 70 | 13 |
| `runtime`, the rest | 146 | 7 | 3 |
| `Makefile` and build files, plans | 178 | 0 | 76 |
| `src/driver` | 130 | 0 | 12 |
| `lib/compiler`, the rest | 80 | 0 | 13 |
| `tests/runner` | 30 | 0 | 26 |
| `src/{rhc,rprolog,rscheme,rlisp,lsp}` | 52 | 0 | 21 |

- The register bytecode of seven programs at three levels is the same bytes as before, 21 of 21. `bin/runevm` keeps its
  1,042,864 bytes. `bin/rune.rbc` goes from 8,491,122 to 8,345,916 bytes, `lib/cache` from 46.8 to 25.1 MB, and
  `bin/runevm-stack` (636,424 bytes) goes.
- *Still to do in a real removal,* counted by the files that name the stack: 27 of `docs` (the plans left out), about
  160 of `tests`, 7 of `tools`, 2 of `scripts`, 4 of `share`, 2 of `.github`, 30 lines of `AGENTS.md`. The tests' part
  is mostly ways, tags and benchmark configurations to delete; 21 budget files and `tests/opt/every-opcode.rasm` go
  whole.

*What could not go with it, and why:*
- `rbcVersion` lives in the stack's description and is read by both (`src/isa/stack.sml:14`, `src/isa/reggen.sml:293`,
  `lib/compiler/backend/emit.sml:117`). The patch moves it to the register set's.
- The runtime's frames are read through an interface with two answers (`runtime/vm.h:966-1050`). `VM.frames`,
  `frames_cap`, `Frame` and `FrameRef.closure_root` have no other user once the stack goes, and `isa_frame_header` is
  then a constant for its readers (`runtime/debug.c:155`, `runtime/gc/gc.h:608`, `:634`). The patch leaves them: taking
  them out touches the collector, images, traces and `struct VM`, which concurrent-runtime is splitting.
- The compiler keeps a second way to return results, in globals (`Results.slotGlobals`,
  `lib/compiler/backend/results.sml:157`), and an optional representations section (`runtime/loader.c:195-200`), both
  for the stack alone `[read]`. They are clean-up after the removal, not part of it.

**Result: what the stack is the reference of today** `[read]`.
- *The oracle `levels`* builds each program of `tests/lang` ten ways and holds every run to the stack's at `-O0`
  (`tests/runner/oracles.sml:109-114`, `:221-228`).
- *The oracle `register`* holds the bytes and objects that a program allocates to be the same on both VMs, the compiler
  to make the same bytes on both, and `tests/opt/prims.sml`, which has no expected output, to print the same on both
  (`tests/runner/oracles.sml:280-357`).
- *The oracle `jit`* needs no stack: it holds every JIT mode to the register interpreter, output and counts.
- *No test compares `--count` between the two VMs.* The instructions differ by design. `portability/count/*` runs one
  `.rbc` on this machine's VM and on the other machines' VMs *of the same set*, once for each set
  (`tests/runner/portability.sml:27-55`); the register set has its own family of three machines, and loses nothing.
  `docs/building.md:537` names only `runevm-stack` and is out of date, and so is the planning report that rests on it.

**Result: on `tests/lang` the reference decides almost nothing** `[counted]` (`raw/stderrs.txt`). Every one of the 434
programs has a hand-written expected output, and each build could be held to that. All 434 print and exit as expected on
the register interpreter. None prints to standard error where nothing is expected of it. For 26 the first line alone is
expected, and the trace below it is held by the oracle and by nothing else. Twenty-six `.stderr` files would close that.
What an oracle is still needed for is what has no expectation: `tests/opt/prims.sml`, the compiler's own output, the
allocation, and the random programs of E14.

**Result: native code can stand in for the stack in the allocation check** `[counted]` (`raw/allocnative.txt`).
`--count` gives the bytes and objects of a native run too. Of 182 programs at `-O0` and `-O2`, 364 of 364 builds
allocate the same interpreted and native. `levels` makes both runs already, so the check costs no compile. It holds
until the new back end removes allocations that the bytecode keeps; from then on it is "no more than".

**Result: what only the stack oracle catches** `[counted]` (`raw/summary.txt`, `raw/mutants.txt`, `raw/mut/`). 95
faults: 18 of the tree's compiler mutants; two defects of the history put back (H1, H2); 16 of my own, 14 of them where
the stack and the registers share nothing; and the twelve kinds each of `RUNE_REGVERIFY_INJECT` and `RUNE_FAULT`, at two
or three places. A column counts the faults that its check sees in some program of the sample. "The registers" is the
registers at `-O0`, interpreted, against every other mode; "allocation" is the oracle `register`'s.

| Fault in | Faults | Lint | The program's expectation | Stack at `-O0` | The registers | of them native code alone | Stack alone, output | Stack alone, allocation | Seen by nothing |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| passes of Mid | 3 | 0 | 3 | 3 | 3 | 0 | 0 | 0 | 0 |
| `Lower` | 6 | 3 | 4 | 4 | 4 | 0 | 0 | 1 | 1 |
| `Lower`, injected | 23 | 22 | 13 | 11 | 12 | 5 | 0 | 0 | 1 |
| `Regs` | 11 | 5 | 8 | 8 | 8 | 3 | 0 | 0 | 3 |
| `Regs`, injected | 36 | 23 | 15 | 15 | 15 | 0 | 0 | 0 | 13 |
| `Emit` | 2 | 0 | 2 | 2 | 2 | 1 | 0 | 0 | 0 |
| the registers' runtime | 4 | 0 | 3 | 3 | 3 | 0 | 0 | 0 | 1 |
| the register loop | 5 | 0 | 0 | 3 | 3 | 0 | 0 | 0 | 2 |
| the JIT | 1 | 0 | 1 | 1 | 1 | 0 | 0 | 0 | 0 |
| the shared runtime | 2 | 0 | 1 | 2 | 1 | 0 | 0 | 0 | 0 |
| the stack target itself | 2 | 0 | 2 | 2 | 0 | 0 | | | 0 |
| together | 95 | 53 | 52 | 54 | 52 | 9 | 0 | 1 | 21 |

- *No fault is seen by the stack's output alone.* Where the stack at `-O0` shows a fault, the lint, the program's own
  expectation, another mode of the registers, or the VM without fast paths shows it too.
- *Why the registers see faults of `Regs`, though they share it:* native code of the same build comes from `Low` and not
  from the register code. For R01, a branch that goes the wrong way, the interpreter, tier 1 and tier 2 give the same
  wrong answer in nine programs, and native code alone disagrees.
- *One fault is seen by the stack alone, by its allocation:* H1, a constant that nothing reads (d329e49e80), 16 bytes
  and one object in one program. It harms nothing. No part of the replacement sees it; a rule of `LowLint`, that no idle
  operation is left that nothing reads, would `[inferred]`.
- *Program by program the stack alone sees two more things,* of faults that are caught elsewhere, and a file closes
  each: the lines of a trace below the first (Y1, two programs), which are the 26 `.stderr` files; and an answer of
  `tests/opt/prims.sml`, which has no expected output (R06). The stack VM's answers are kept for that:
  `raw/prims.expected`, 5,498 lines, which the register VM prints too, interpreted, compiled, native and without fast
  paths.
- *The three faults of `fastprim.h`* (`Int.mod` of a negative number, `Word.>>` by 64, a string compared with its
  prefix) show in `tests/opt/prims.sml` and in no other program of the sample. The stack sees them, and so does the JIT,
  which has forms of its own. A fault that both had would be seen by the interpreter built without fast paths, as Z1 is:
  the same fault put into `prims.c`, which only the stack and that VM see.
- *The stack's own faults cost work and save nothing:* S01 and S02 fail 26 of 31 programs on the stack and none of what
  ships; an injected fault of `Low` (`callk`) broke only the stack's code in five programs.
- *The lint does most of the work:* 53 of the 95, and 14 of them that no output shows in the sample.
- *Seen by nothing:* for 15 of the 21 no program's code changed. The other six are R05, which nothing in the tree kills
  either (`tests/guard/baseline.tsv:26`), and Y5, which only spends registers; a trace that places a waiting frame one
  instruction late (Y6), where the line is the same `[inferred]`; a loop that does not poll for the interrupt and a tail
  call that keeps its caller's closure (Y12, Y13), which the samples do not reach; and an `INT` dropped at the top level
  (`unset@7`) whose register had been set before: `RegVerify` asks whether a register was set on every way, not by what,
  so a stale register passes it. An interpreter of `Low` compared at the function's end would see that one, where the
  value is used.
- *The history* `[read]`: the difference between the two VMs found H1, by its allocation; and H2, a limit test that
  failed on the registers at `-O2` alone (28458aa797), which the registers at `-O0` as the reference see as well. A
  third, a dropped limb of an `IntInf` in Rune's own arithmetic (c2929ef70c), was found because the stack VM is built
  without GMP and the register VM with it, not because one is a stack. Thirty-six commits that name the stack VM were
  gone through by their titles alone.

**Result: what each reference shares with the code under test** `[read]`. "Shares" means: a fault there makes both sides
wrong alike.

| Reference | Shares with the registers at `-O2`, the JIT and native code | Is independent of |
|---|---|---|
| The stack at `-O0` | the front end, `Lower`, `Emit`, the loader, `prims.c`, the collector, traces' printing | the optional passes, `Regs`, `RegVerify`, the register loop and `fastprim.h`, `isa_regs.c`, `live.c`, the JIT, native code |
| The registers at `-O0`, interpreted | the same, and `Regs`, the register loop, `fastprim.h`, `isa_regs.c`, `live.c` | the optional passes, the JIT, native code |
| The same on a VM whose `prim_fast` declines all | the same less `fastprim.h` | also `fastprim.h` against `prims.c` |
| Native code of the same build (`--native`) | the front end, `Lower`, `prims.c`, the collector, the runtime's stubs | `Regs`, `RegVerify`, the register loop, `fastprim.h`, `live.c`; not of the lines that traces print, where Y1 is wrong in both |
| An interpreter of `Low` in SML (E14, D21) | the front end, `Lower`; `prims.c` where it calls the primitives; what the register VM does to the interpreter itself | `Regs` or its successor, the register loop on the *program*, the JIT, native code, the passes of `Low` it runs before and after |
| `.expected`, `.stderr` | nothing | everything, on what the program shows |

- *The tree has a second engine from `Low` already.* The native back end starts at `Low` (`docs/native.md:311`), not at
  the register code. The planning reports count the engines that are left as sharing `Regs`; that is so of the JIT and
  not of native code. An interpreted run and a native run of one build are therefore as independent of each other as the
  registers and the stack are. This back end is the one this roadmap rewrites, so it cannot be the only other.
- `Stack` starts from `Low`, as `Regs` does. So a stack reference never saw a fault of `Lower` that both targets
  inherit; what sees those is `.expected`.
- The interpreter of `Low` is therefore the like-for-like replacement: it stands at the point where the stack target
  leaves the common path. It is better placed than the stack for this roadmap's passes, since it can run a function
  before and after one pass and say which pass broke it, and it is to know the second dialect of `Low` (D1), which
  `Stack` does not.
- Its one weakness is that it runs on `runevm`. A fault of the register loop that the interpreter's own code meets is
  then in both. The guard is to run it as the last release's bytecode on the last release's VM in the nightly level, or
  as Poly/ML's or MLton's build in the hosts' suites, which exist and are outside Rune altogether.

**Result: what else uses it** `[read]`.

| Use | Where | After |
|---|---|---|
| `runeisa` is built for and run on the stack VM | `Makefile:756-757` | built and run by `bin/rune`; the patch does it. The set is still described by a program that runs on it: a broken description needs the release's VM (`BOOTHOST=rune`), as today |
| The default way of `tests/lang`, the Basis suite's `rune`, MLton's regression corpus | `tests/runner/lang.sml:117`, `basis.sml:69-71`, `externalchecks.sml:21-22` | the register VM |
| The hosts' builds of Rune, compared by `--target=stack` | `tests/runner/lang.sml:118` | by register bytecode |
| Windows, 32-bit and big-endian suites | `Makefile:1500-1507`, `:1650-1657` | each has its register twin already |
| The configuration without GMP and without the JIT | `bin/runevm-stack` is built so | `bin/runevm-sml` for GMP; `--jit=off` for the JIT. A real defect was found by this difference (c2929ef70c), so `bin/runevm-sml` has to run programs in the milestone level when the stack VM goes |
| FFI without libffi in CI | `.github/workflows/check.yml:298-299` | the same on `runevm` |
| The release and the air-gap kit ship `runevm-stack` | `scripts/install.sh:121`, `:171`, `:570`; `Makefile:3503-3504` | dropped; nothing shipped runs on it. Stage 0 is the release's `runevm` (`scripts/boot-host.sh`) |
| rprolog, rscheme and rlisp ship their support layers for both targets | `Makefile:977-979`, `:1014-1024`, `:1068-1078` | one |
| Budgets, benchmarks | `tests/perf/stack` (21 files), `rune:stack` | dropped |
| A browser or an embedding | none found | |

- *The stack VM as "the portable VM"* (`docs/plans/performance/ir-and-optimization.md:9710`) is no longer a reason. The
  register VM built as ISO C99 with no JIT, no GMP, no libffi and the empty system layer `sys_none.c` is one compiler
  command, one warning and 897,416 bytes at `-O1`, and runs three programs of `tests/lang` as expected `[counted]`
  (`results/E13/scripts/portable.sh`, `raw/portable.txt`). It already runs on 32-bit x86, PowerPC and AArch64 in the
  suites.
- *Time saved* `[estimate]` from medians of six trees' histories, wall seconds of a shared machine, and the stack's part
  of a `levels` test, 39% of its CPU on three programs `[timed, load 26]` (`raw/saving.txt`, `raw/levelshare.txt`):

| Level | Tests | of them the stack's | Seconds with a history | of them the stack's |
|---|---:|---:|---:|---:|
| milestone (`make check`) | 13,777 | 1,559 | 12,916 | 1,506 (12%) |
| campaign | 66,350 | 10,063 | 88,747 | 15,137 (17%) |
| nightly | 80,337 | 10,065 | 97,633 | 15,776 (16%) |

  A third of the campaign's tests have no history, so the shares are of what is known. The guard's baseline
  (`tests/guard/baseline.tsv`) has to be taken again, which needs the owner's word (`AGENTS.md`, the coverage guard).

**Result: what the register bytecode may then change** `[read]`. All of it is allowed only once nothing else reads it.
1. *`rbcVersion` and the fingerprint* belong to the register set; the format has one reader.
2. *The representations section* becomes mandatory (`runtime/loader.c:195-200` accepts none). An arity is then always
   there, and `fill_from`, `all_meta` and the fills for a callee without one can go (`runtime/register/jit.c:165-170`)
   `[inferred]`.
3. *The return area's bound.* Sixteen values, on every target, "so that the two targets choose the same functions"
   (`lib/compiler/backend/results.sml:150-154`). It becomes a choice of the register VM and native code (D12, E16).
4. *Results in globals* (`slotGlobals`) go.
5. *Idle operations* are left out by `Lower` because the stack makes none (`lib/compiler/backend/lower.sml:1432-1447`).
   The rule is good and may stay; it is no longer a constraint.
6. *A primitive's calling form.* Every primitive takes its arguments from the top of the value stack and leaves its
   result there (`ret`, `runtime/prims.c:40`). With one engine family the arguments can be read in the frame and the
   result written to its register, as `fastprim.h` does for the ones done in the loop.
7. *Raw fields and registers* (D14) need one new set of instructions and one loop that runs them, not two. While the
   oracle `register` stands, a raw field that only the registers have is a difference in allocation on every program
   that uses one.
8. *The frames' interface* (`runtime/vm.h:966-1050`) may lose its second implementation, `closure_root` and the array.

*A portable format later: S3.4's four conditions.* Nothing here blocks one, and one is nearer than S3.4 says.
- The register bytecode is itself a format one file of which runs on every machine: `portability/count/register` runs
  the same `.rbc` on 32 and 64 bits and both byte orders with equal counts. Removing the stack leaves that alone.
- *(1) No target number above the new IR:* the `.rbc` holds none today. Keep it so when raw fields come: an instruction
  names a field by its kind and place, never by a byte offset.
- *(2) A layout is stated:* a raw constructor's count of values and of raw words must be in the instruction or the
  section, or the 32-bit VM cannot lay it out. That is the one condition this roadmap could break.
- *(3) Primitives are named:* they are, by the fingerprint's table. *(4) Types at joins:* the representations section
  has one for each register and block; making it mandatory (2 above) is a step towards it.

**The case for keeping it,** as strong as I can make it.
- It is the only other implementation of the last stage, and this roadmap replaces the last stage. An independent engine
  is worth most in the years when the code generator changes.
- It is the simplest engine Rune has: `Stack` is 439 lines and its loop has no fast paths, no tiers and no rewriting of
  frames. When two complicated engines disagree, a simple one says which is right.
- It costs little to keep: 72 commits touched it since the register VM became the default on 2026-10-09, but with 2,387
  lines added in eleven weeks, a part of them generated; 43 commits changed its budgets `[counted]`.
- It has found real defects, H1 and H2 above, and it is the only check of the 95 faults' run that saw H1.
- What is deleted rots in the history: after a year of new instructions nobody will bring it back.

**What broke, and defects found in Rune.**
- The tests `levels/*` run `bin/rune-stack` and `bin/runevm-stack` and declare neither (`made` in
  `tests/runner/oracles.sml:2188-2194` has no case for them), so a missing or stale stack VM is not rebuilt and not
  reported: `bin/rune-test run levels/exp.case_match --dry-run` names two targets, `bin/rune` and `bin/runevm`.
  concurrent-runtime could measure nothing on the stack VM because the tree's was stale (its line 223); whether this is
  why is not established.
- `hs/lang/test/*` and `hs/lang/stack-gc-stress/*` run `bin/runevm-stack` and declare `bin/rhc` alone, whose rule does
  not depend on it (`Makefile:955`): `bin/rune-test explain hs/lang/test/exp.if.true`.
- `docs/building.md:537` says the counts of `runevm-stack` alone are compared between machines; the register family is
  compared too.
- `jit_fill_from` (`runtime/register/jit/compile.c:68-142`) serves register code without a representations section,
  which the compiler never makes (`lib/compiler/backend/regs.sml:428`) `[read]`.

**What it means.**
- *The stack bytecode can go, and its replacement is small.* Of 95 faults it is the only one to see one, a harmless
  constant. Everything else it sees is seen by the lint, by hand-written expectations, or by comparing the engines that
  stay, of which native code is made from `Low` and is as independent of `Regs` as the stack is.
- *The replacement, in the order of what it catches:*
  1. every build of `levels` held to the program's own expectation, with a `.stderr` for the 26 programs that have only
     a first line, and `raw/prims.expected` as the reviewed expectation of `tests/opt/prims.sml`;
  2. the registers at `-O0`, interpreted, `--checked`, as the reference of `levels` (done in `replace-oracle.patch`, 195
     lines), and the bytes and objects of its interpreted run held to those of its native run, for the oracle
     `register`;
  3. a build of the register VM whose `prim_fast` declines everything, as the reference of `tests/opt/prims.sml` and as
     one more way of `levels`: three lines of C and a rule of the `Makefile`. It takes over what the oracle `register`
     does for `fastprim.h`;
  4. the interpreter of `Low` (D21, E14), the one that takes the stack's place against `Regs` and the register loop on
     programs that have no expectation, and that stays independent when this roadmap's own back end takes native code's
     place.
- *Where the milestone stands.* Two steps. (a) Items 1 to 3 change tests, and three lines of C, and can land at once,
  beside the stack, so that both references run for a while. (b) The removal itself lands after the interpreter of `Low`
  runs in the level milestone, and before the milestones that add instructions for raw fields and raw registers (D14),
  since each of those would otherwise be written twice.
- *Against concurrent-runtime.* D62 keeps the stack VM for programs without fibers; nothing of it is needed for programs
  with them, whose oracle is the register interpreter. So D62 needs one sentence changed: "the stack VM stays the oracle
  of programs without fibers" becomes "the registers at `-O0`, interpreted, and the interpreter of `Low`". The files
  collide: 16 of the 62 the removal changes are already changed on that branch, among them `runtime/vm.h`, `Makefile`
  and six files of `runtime/stack` `[counted]`. The removal should land between that branch's merges into master, best
  at its gate G1 or after its M9, never under its open work on `struct VM`. For that campaign it is a saving: it has
  already edited seven files of the stack's, 51 lines added and 61 removed, for engines that will never run a fiber
  `[counted]`.

**What would have flipped it.** A mutant of `Regs`, the register loop or their runtime that the stack alone sees, of a
kind that no lint, no expectation and no other mode sees, and that an interpreter of `Low` would not see either. None of
95 was one. H1 is a fault of `Lower`'s output that the stack hid, not one it was needed for.

**Not established.**
- The faults ran on samples of 5 to 100 programs and not on the suites. A fault that nothing sees here may be caught
  there, and one that two checks see here says nothing of how often each would.
- The faults were chosen, by me and by the authors of the tree's own; no sample of real faults of `Regs` exists that is
  large enough to judge by.
- What the interpreter of `Low` costs and catches: E14.
- The time saved is from histories of a loaded machine, and a third of the campaign's tests have none.
- The dead code that is left in the shared runtime (`VM.frames`, `closure_root`, `isa_frame_header`) was listed, not
  removed; nor were the documents, benchmarks, budgets and the front ends' tests changed.
- The removal was not run under Windows, on the other machines, under the sanitizers or with the Haskell, Prolog, Scheme
  and Lisp suites. Those compilers were typechecked without the stack, not run.

### E14. Trust: which check sees which fault

**Question.** Which checks would have caught the faults that these experiments made, at what cost, and what is the
reference once the stack bytecode is gone?

**How.** In the tree `.worktrees/cg-t` over E6's state. `results/E14/README.md` says what each file is and how it was
made. Built:
- an interpreter of `Low`, both dialects (`src/interp.sml`, `src/interp_value.sml`, `src/interp_prims.sml`);
- a generator of typed SML programs with effects (`src/rsml.sml`), and a harness (`results/E14/scripts/rand14.py`);
- the rewrite rules of E6 and E8 as data for z3 (`results/E14/scripts/rules14.py`, `results/E14/scripts/lemma14.py`);
- E7's allocator with three of its own past faults put back (`results/E14/scripts/te7.sh`,
  `results/E14/scripts/alloc14.py`).

The faults to judge by are the experiments' own: E6's eighteen planted ones, those of E5, E7, E8, E9 and E10, and the
defect of the pin's polls. The reference of every random program is the pin's bytecode at `-O0` on its plain VM, so no
pass, switch or native code of the prototypes is on both sides. A verdict is an exit code and an output, taken from the
program itself and not through `perf`.

**Result 1: the interpreter** [counted, but for the times].
- *Whole programs, not a function at a time.* It takes the `Low` that the back end is given and runs the program in the
  compiler, instead of writing it. A function at a time against native code would need the heap carried between two
  layouts. What that would have bought, which function is wrong, comes another way: only the functions below K are
  opened, and K is halved. `results/E14/scripts/where14.py` names the function in 13 runs and 27 s [timed, load 38].
- *Size.* 528 lines by hand (`interp.sml`, `interp_value.sml`), and 902 that a script of 96 lines makes from
  `src/isa/prims.sml` (`results/E14/scripts/genprims.py`): one line for each of 435 primitives, which calls the C by its
  type.
- *What it checks that a lint cannot:* overflow, by `IntInf` wherever an int may leave 30 bits; the kind of every value
  against what its operation takes and what its variable is declared; every access against its object's length; a check
  proved away that would have failed; raw words where a value is kept.
- *What it shares with the code under test:* the front end, the passes of Mid, `Lower`, the primitives' C for the 435
  that it calls by their types (`raw/genprims.txt`), and the register VM that runs it. It shares no arithmetic of ints
  with the folder, and nothing with `Regs`, the register loop on the program, the selector, the allocator or the JIT.
- *What it can run.* Of the 434 programs of `tests/lang` 396 print what they should, in both dialects at `-O2`, and none
  is judged wrong (`raw/lang.O2.*.tsv`). The other 38, the same in both, ask the runtime about itself, which it has not:
  images (10), limits of the heap, the stack and an equality's work (8), sizes of values (7), interrupts and a poll (4),
  traces (3), callbacks from C (3), linked units (1), and an `=` of values that share, which it walks without end (2).
  `tests/opt/prims.sml`, every primitive on its edges, prints its 5,498 lines in both.
- *How slow.* It does 8 million operations a second, in either dialect: 12 to 18 times slower than `runevm --jit=off` on
  the same two loops, and some 200 times slower than with the JIT (`raw/speed.txt`) [timed, load 44]. In the opened
  dialect it was eight times slower until small numbers were kept out of `IntInf`.
- *It needs Rune:* it uses the 63-bit `int` and `_prim`. As a tool of tests it may; it could not be built by MLton or
  Poly/ML.

**Result 2: random programs** [counted].
- *`lib/test/property` is the base.* The generator is 245 lines on its `Gen`, typed by construction. Its shrinker is not
  enough: each run of a property is a compile here, and in 150 runs and 14 minutes it made a program of 35,345 bytes
  into one of 33,938. A script that cuts whole functions first (`results/E14/scripts/cut14.py`, 39 lines) made the same
  program two functions, 2,640 bytes with its fixed head, in 40 runs and 108 s [timed, load 40]. `Check.replay` wants a
  bound on its runs, which I gave it from outside, and a sentence in its documentation: a generator drawn alone and one
  drawn by a property start at different places of a seed.
- *A program* of size 90 is 31 functions, 30 to 47 thousand bytes and 155 lines of output. Every one was typed, and
  every one ended. It costs 3.9 s of CPU: 0.8 for the reference, 1.6 for native code, 1.5 for the interpreter
  (`raw/cost.txt`) [timed, load 37]. Much of that is the compiler's start, so large programs are cheaper than many.
- *What it is weighed towards decides what it finds.* The interpreter saw 6 of E6's 18 faults with the first version, in
  12 programs of size 24, and 11 with the fourth, in 22 of size 90 (`raw/seeded.interp.tsv`, `raw/seeded4.tsv`). What
  was added, a few lines each: an element read, something written, the same element read again; vectors, strings and
  arrays of a datatype; sums at the edge of `int`. A fifth version has an access next to the counter of the loop that
  goes over the array, for E5's fault. Each addition answers a planted fault that nothing had seen. So planted faults
  are how a generator is tested, and it should count which rewrites its programs reach: faults 5, 10 and 18 changed no
  code in 21 programs.
- *What it found that nobody planted.* 305 programs with nothing planted, each at a level and with switches drawn at
  random, under three judges (`raw/real.tsv`): native code was right in all of them, with E6's dialect, E8's steps, E7's
  allocator and E5's checks on and off. So no fault of the prototypes is left that these programs reach. Of the 45
  programs at `-O0`, 20 had functions that native code refused without a word, 28 in all, for one cause known from E4
  (below); at the other levels none had. The interpreter was wrong in 13, and is mended.

**Result 3: the table.** "Programs" is the number of the first random program that showed it, of size 90 but where said.
`no, 60` is: 60 programs, none did.

| | Fault | Before a run: lints, the allocation's check | Interpreter | Native against bytecode | What else sees it |
|---|---|---|---:|---:|---|
| E6 | 1 a raw index where a value is wanted | lint, 1 | 1 | 1 | |
| | 2 a load's index in the wrong form | lint, 1 | 1 | 3 | z3 |
| | 3 a wrong dominator tree | lint, 1 | 1 | 1 | |
| | 4 checks shared by the object alone | lint, 1 | 3 | 3 | |
| | 5 a load moved out of a loop, its check not | not reached, 22 | not reached | not reached | all three, by E6's own test |
| | 6 a store that ends no knowledge | no, 21 | 21 | 21 | |
| | 7 an overflow not tested | no, 21 | 2 | 2 | z3 |
| | 8 bits not marked for the allocator | selector's test, 1 | no, 21 | no, 21 | |
| | 9 bits where the collector looks | allocation's check, 1 | no, 21 | no, 21 | |
| | 10 a loose low bit taken for clear | lint, 6 (size 24) | 6 (size 24) | 6 (size 24) | z3 |
| | 11 checks dropped as unread | lint, 1 | 1 | 1 | |
| | 12 a real's arithmetic on a value | lint, 1 | no, 21 | no, 21 | |
| | 13 a jump that gives the wrong form | lint, 2 | 4 | 4 | |
| | 14 a constant one too large | no, 21 | 1 | 1 | z3 |
| | 15 a ref's read moved out of a loop that writes it | no, 21 | 2 | 2 | |
| | 16 a call or a primitive's write that ends no knowledge | no, 21 | 10 | 10 | E9's C programs |
| | 17 a value compared with a raw length | lint, 1 | no, 21 | no, 21 | |
| | 18 a negative `Int64.int` read with no sign | not reached, 21 | not reached | not reached | z3; a run and the interpreter, by E6's own test |
| E5 | the prover wrong by one | no | 28 | 28 | three lines written for it |
| E9 | a loop with 18 raw variables goes to bytecode without a word | none | none | none | a count of refused functions |
| E8 | `via`: a value left in `rax` that another path misses | no: below the check then | cannot | one program of `tests/lang`, at `-O1` only | gone with `rax` given out (D11) |
| | `fold`: a load past what may raise | verifier | cannot | | |
| | `home`: a parameter's second definition dropped | E7's check now; not then | cannot | raytrace | |
| E7 | masks of slots not stored; masks read too late; a slot copied too late; a piece in a register over a call | E7's check | cannot | two of the four only in the compiler itself | |
| | `join`, by a value found in its slot (14) | E7's check, 5 | cannot | no, 30 | mlyacc, raytrace |
| | 15 a result made early in an operand's register | E7's check, since then; 1 | cannot | 1 | md5 |
| | 21 a comparison made through `rax` | the table against the code, by `tests/table.sml` | cannot | no, 30; stressed, 13 | one of `tests/lang`; the compiler |
| | 22 a real's sign made through `rax` | the table against the code, 1 | cannot | no, 30; stressed, 1 | fft-realarray |
| | 23 the mend with `r11` | no: that table is another | cannot | 25 | four of MLton's programs |
| | 13 a slow path that does not keep what its record says | the table against the code, 1 | cannot | 1 (size 24) | |
| E10 | the collector's scan misses a raw field | none | cannot | any program crashes | `--gc-verify`, at once |
| | `Runtime.share` compares without the raw words | none | cannot | silent | only the test written for it |
| | equality's walk likewise | none | cannot | right at `-O1` and `-O2` | crashes at `-O0` |
| The pin | a poll in a loop, an interrupt behind the mask | E7's check | cannot | not without an interrupt | random programs with one, 1 |
| | two constants added at `-O0` go to bytecode without a word | none | none | none | a count of refused functions: 20 of 45 random programs |

Of E6's eighteen, on random programs, the lints, the allocation's check and one test in the selector see eleven, the
interpreter twelve (10 with an earlier generator), and the two together sixteen. The last two, 5 and 18, no random
program reached; E6's own test shows both to the interpreter, and 5 to the lint (`raw/alias.tsv`). Six are seen by
nothing but a run: 6, 7, 14, 15, 16, 18. Two things in the table were not expected:
- *Fault 16, which E9 found with C programs* (30 of 300 at `-O0`, none of E6's fifteen SML programs), random SML shows
  at the tenth program (and at the fifth, of size 24, of an earlier generator). Cut to what matters it is
  `val x = CharArray.sub (b1, 3)`, then `CharArray.copy {src = b2, dst = b1, di = 0}`, then `x = CharArray.sub (b1, 3)`,
  which was taken for true (`results/E14/tests/mut16.sml`): a primitive writes into an array between two reads of one
  element. So the reader of LLVM's IR is not needed as a test.
- *Native code held to bytecode saw each of E6's and E5's faults that the interpreter saw, and none that it did not.*
  The interpreter's gain is not one more fault on this list. It is that it says where, and that it does not rest on the
  register set, its loop or the JIT (below).

**Result 4: z3** [counted; z3 4.8.12; `results/E14/scripts/rules14.py`, `results/E14/scripts/lemma14.py`].
- *The rules of E6 and E8* (tags, untagged sums, compares, masks, shifts, tables, folded constants) can be stated in bit
  vectors: 59 to 64 of them at 8, 16, 32 and 64 bits, and seven wrong ones, among them faults 2, 7, 10, 14 and 18. z3
  refuses all seven at each width with the two numbers that show it, and proves all the others but one in 44 s at 64
  bits [timed]: a product of two unknown numbers holds at 8 bits and has no answer in 20 s from 16.
- *Division by a constant* has no answer as one question: of the rules asked for ten seconds only those for a power of
  two ended. In two parts all of them do, at 64 bits: the property of the magic number, one inequality on whole numbers
  that the script checks exactly; and the rest, with the product as an unknown function that has this property. 120 of
  120 rules hold (`div`, `mod`, `quot`, `rem` of four types by eleven divisors), 377 s in all, 13 s at the most
  (`raw/z3/lemma.tsv`). The survey's plan for division, 8 and 16 bits and random numbers at 64, is not needed.
- *The weak place is the copy.* I wrote the rules a second time, by hand. A rule changed in SML alone is not checked. So
  it is worth its lines only once the selector's rules are data (D9): then the questions are printed from them, and a
  file in the tree says which text of a rule was proved, so that no test needs z3 but the one after a rule has changed.

**Result 5: below `Low`** [counted]. The interpreter ends where selection begins. What stands guard there:
- *E7's check* (306 lines) proves what a handler finds at its entry. Of E8's `via` and `home` nothing is outside it,
  since `rax` is given out and both are gone (D11).
- *Outside it are three tables:* what an item does to `rax`, what keeps `r11`, and what a slow path keeps.
  `results/E7/scripts/scratch.py` holds the first and the last to the assembler's output. On one random program it
  refuses faults 13 and 22; 21 needs a program with that very item, and `results/E14/tests/table.sml`, nine lines, shows
  it. 23 it does not see, for it asks after `rax` alone: the list for `r11` (`keepers`) wants the same question
  (`raw/table.txt`).
- *Random programs and the check complete each other.* Of E7's fifteen planted faults the check refused all but 13, the
  last at the tenth program; native code against bytecode showed ten, all within four programs, and 4, 5, 7, 11 and 14
  not in thirty (`raw/alloc.tsv`). Of the three faults in the tables it showed 23 at the 25th, and 21 and 22 not in
  thirty.
- *A stressed allocator makes them speak.* Two lines changed: `rax` is the first register given, not the last, and reals
  get four registers. Right code stays right (20 programs). Fault 22 now crashes the first program and 21 the thirteenth
  (`results/E14/scripts/te7s.sh`, `raw/alloc.stress.tsv`). So a wrong table shows by a run after all, where a program
  takes the path; the table held to the code asks on every path.
- *The poll behind a mask.* A test for it needs an interrupt that waits while a loop runs. Each random program was given
  three lines at its head: catch the interrupt, mask it, send it to itself. From then on every poll goes the slow way
  and comes back. The pin's native code hangs on both programs tried, at `-O1` and `-O2`; with E7's mend those and 35
  more are right (`results/E14/scripts/poll14.py`, `raw/poll.tsv`). No option of the VM is needed.

**Result 6: functions refused without a word** [counted]. The pin's native back end at `-O2` over the 434 programs of
`tests/lang` and the 17 of `tests/perf` (`results/E14/scripts/refused14.py`, `raw/refused.pin-rune.O2.tsv`): every
function of 450 of them is native code. One is not, `rwide` of `rt.int64_homes`, for the cause that E9 found: out of
registers for the temporaries of a jump. So "none, but those listed" is a test that can be had now, with a list of one,
and it would have shown E9's loop the day that program was written. It costs nothing where `tests/lang` is compiled
natively anyway.

**Result 7: what there is already.** `--lint=3` runs in the tests after every pass of `Low`
(`tests/runner/gate.sml:19`); the opened dialect's lint has to join it. The runner has lists of mutants for the
compiler, the cache and `rhc`, so E6's `mutK` and E7's `RUNE_CG_FAULT` fit as rows. `Pass.spend` and `--fuel` find the
rewrite that broke a program; E6's passes do not call it, and must: bisection by function, which I used, says which
function and not which rewrite. Of the 30% of random runs that had a collection at every third allocation, none showed
anything more.

**What broke.**
- *The interpreter, not the compiler, was wrong in all thirteen differences:* ten in the first 100 programs, three in
  the next 204, those of one cause. Each new reference is first a source of false alarms. Two causes are worth knowing.
  `Low` calls a part of an open structure `unit` that holds a number or a tuple, and the marker of a functor `ptr`
  though it is a unit (`lib/compiler/backend/lower.sml:288, 578-581`). Harmless today: three programs are right
  natively, also under `--gc-stress`. But native code leaves out the write barrier for what `Low` calls `unit`
  (`isImmRep`, `lib/native/backend/select.sml:80`), and a back end that dropped values of `unit` would break. No lint
  sees it; B's lint takes `Low`'s word for the kinds. And `Low` reads a call's further results before it asks which
  constructor came back, so some are read that nobody set.
- *The pin adds no two constants at `-O0`* (`lib/native/backend/select.sml:1233`), known from E4: random programs found
  it on their own, in 20 of 45 programs, and only because the harness counts what was refused.
- *A generator can hide a fault from its own shrinker.* Two versions ran the property's program from another place of
  the seed than the one printed; what it then made smaller passed.

**What it means.**
- *For D21* the evidence favours the interpreter as a reference, for two reasons and not for a third. It ends the
  dependence on `Regs`, the loop and the JIT once the stack goes. It names the function, at once for six of the thirteen
  faults it saw and by bisection for the others, where a wrong output names a line of output; and it sees a state that
  is wrong and prints right: the kinds of `Low` under *What broke* were seen by nothing else. The third, that it finds
  faults which native code against bytecode does not, did not come about on this list.
- *For D26 the order is this,* cheapest first, and each is there before the pass that needs it:

| | Layer | Lines | CPU in `make check` | Before or with the passes |
|---|---|---:|---:|---|
| 1 | The lint of the opened dialect, after each pass; `Pass.spend` in each | 150 (E6 has them) | seconds: in every compile of a test | with each pass |
| 2 | E7's check, its faults as mutants, the tables held to the code | 306 and 100 | seconds | before the allocator |
| 3 | A count of refused functions: none, or listed | 20 | none: in `tests/lang`'s native way | before |
| 4 | Random programs, native against bytecode, one in four with an interrupt behind the mask | 410 | 60 s for 20 programs | before, and grows with each pass |
| 5 | The interpreter, on those programs and `tests/lang` | 620 | 30 s, and 280 s a dialect [estimate] | before |
| 6 | Mutants: each pass brings one for each rule that it could break | 10 a pass | in the campaign | with each pass |
| 7 | z3 on the rules | 200 | none: when a rule changes | with the rules as data |

- *Random programs come with the interpreter, not after it.* The first plan left that open. They cost less than it does
  and are what makes it speak: over E6's fifteen fixed programs the same faults were seen by a run in 8 of 29 cases.
- *A night of one CPU* is some 7,000 programs at 3.9 s each [estimate].
- *A pass's milestone is done when its mutants die.* Each needs a program, and the generator is where it goes.

**The strongest argument against the interpreter** is that it is a third meaning of each primitive, after the C and the
emitters: 435 are called and not written again, but the other 106 are written again, or not done, and a change to one of
those has another place to be made. Over `tests/lang` it found one thing that the expected output does not show, the
wrong kinds, and that is harmless today. If one layer has to go, it is this one and not the random programs.

**What would have flipped it.** A fault of the list seen by the interpreter alone: none was. An interpreter that needed
its own copy of the heap, the collector or the runtime, or that ran so slowly that `tests/lang` was out of reach: it did
not. Random programs that found nothing: they found twelve of eighteen planted faults, two known defects of the pin and
a wrong kind in `Low`.

**Not established.** Whether the generator reaches what E10's raw fields, E16's results in registers or M9's loops
cloned need: each must bring its own weights. How many faults a month of nights finds: two hours is what was run. The
interpreter on functions with captured raw values, which no design makes yet. AArch64: nothing here ran on it; the
interpreter ends above it, and random programs under qemu cost some ten times as much [estimate]. Whether a test of an
interrupt behind the mask finds more than the one defect: 37 programs were run, 35 of them on the mended code. How well
the interpreter's second meaning of 100 primitives ages.

### E15. The pipeline by mode and level, its budgets, and the order with `concurrent-runtime`

**Question.** Which step runs at which level and in which way of using Rune, what does the whole cost, and in what order
can it land beside `concurrent-runtime`? **Settles:** D25 and D27. Worked out from the figures of E4 to E12; nothing new
was run.

**Result 1: what a compile costs with all of it.** The compiler, itself native, compiling its own sources to native code
at `-O1`, machine instructions [counted, `results/E4/raw/mach.txt`, `results/E6/raw/mach.tsv`; the last column inferred,
since E4 and E6 are two builds and their ratios are multiplied]:

| | E4's build | E6's build | Against today's whole compile |
|---|---:|---:|---:|
| without native code | 26,171 M | 24,198 M | 0.61 |
| today's | 42,708 M | | 1 |
| E4's ten patches | 37,783 M | 34,764 M | 0.885 |
| and selection, layout, the allocator, IfTag (A) | | 35,175 M | 0.90 |
| and `Low` opened (B) | | 37,159 M | 0.95 |

- *With M2, M5 to M8 and M13 on, `-O1` compiles in fewer instructions than today.* M9 adds about 200 VM instructions an
  operation, M10 0.6% of a compile (E16) and M11 at most 1%, if it meets its *Done when*. E6 weighed B's 5.6% at `-O1`
  against A; against what users have now it is a gain in both.
- At `-O2` A is 41,499 M and B 43,714 M: B's `-O2` is 1.24 times A's `-O1` and 1.18 times B's. The owner's rule allows
  `-O2` four times `-O1`'s compile and twice its code (2026-12-20). The executable is 21.1 MB for 19.5, its code 20.3
  for 18.4.
- So the budget binds at `-O1` alone. Above it the question is what is worth running, and E1 to E8 have found no more
  than D5 and D6 name.

**Result 2: the levels.**

| | `-O0` | `-O1` | `-O2` | `-O3` |
|---|---|---|---|---|
| Datatype facts (M5) | yes | yes | yes | yes |
| Selection: `seq`, `fold`, `frame`, `slot`, `bits`, `table`, `range` (M6) | patterns of one operation | all | all | all |
| `facts` (M6) | no | until M18 | until M13 | until M13 |
| Layout (M7) | `rare` | all | all | all |
| The allocator (M8) | all: no subset is cheaper (E7) | all | all | all |
| Checks: intervals (M9) | no | yes | yes | yes |
| Checks: callers' facts, cloned loops (M9) | no | no | yes | with a larger bound on the clones |
| `Low` opened (M13) | no; M18 decides | M18 | yes | yes |
| Raw arguments and results (M11) | no | yes | yes | yes |
| Raw fields (M12) | yes: the layout is the program's, not the level's | yes | yes | yes |
| The allocation's check, the verifier, the lints | `--lint=2`, and in the tests at every level | | | |

- `-O0`'s native stage costs more than `-O1`'s today, 4,009 M VM instructions for 3,133 (E4), since it has more
  operations to allocate. Selection that joins one operation's parts makes fewer items; M2 finds the cause and M6 has to
  mend it.
- `-O3` has nothing of its own below Mid but the bound on clones. Its room is Mid's (inlining), which this roadmap
  leaves to a follow-on.

**Result 3: the ways of using Rune.**

| | Gets | By |
|---|---|---|
| `rune --native`, whole program | all of it | M5 to M13 |
| `rune --units --native` | all but what needs every caller: raw arguments over a unit's edge, callers' facts, and small functions in line; 13% more instructions than whole (E12) | M14 |
| The REPL: its own code | as units | M14 |
| The REPL: what is typed | tier 2, then the back end in the REPL | M15 |
| `Runtime.link` of a unit | its native code, if it has one | M15 |
| A bare `.rbc` | tier 2 | |
| SML called back from C | the interpreter, by design (`runtime/register/interp.c:286-291`) | |
| rhc, rprolog, rscheme, rlisp | all of it, by the same hook | M5 to M13 |

**Result 4: what the two roadmaps both write.** `concurrent-runtime` at `31eae724cc`, against the pin [counted,
`git diff`]: `lib/native/backend/select.sml` +89 -1, no other file of the back end; `native_layout.sml`,
`native_sequences.sml` and their C tables regenerated; `runtime/register/jit/aot.c` 80 lines, `masm.c` 85. Its M7 to M10
are being built in worktrees and touch `lib/native` only in generated tables. Its M23, fibers in native code, is the
collision: it names `select`, `items`, `emit`, `alloc` and `verify`, all five of the files that M3, M6, M7 and M8
rewrite, and it changes what a poll and a switching primitive are (calls, with a landing).

| This roadmap | Meets | In what way |
|---|---|---|
| M2, M3, M5 | nothing that has begun | small, or beside the code |
| M6, M7, M8 | M23 | the same five files |
| M10 (calls) | M23, M5 | frames, landings, the stack's test; the stack is a fiber's |
| M11 | M23 | raw values over a call lie in `VM.raw`, which M23 gives to each fiber |
| M12 | M16, M17, M18 | who writes the header's first byte; every scan, in parallel ones too |
| M13 | its D46 | none, by the table of effects (D3) |
| M14, M15 | its M9 and D57 | images; code is taken back only at a stop, and M15 takes none back |
| M16 | its D62 | the stack VM as an oracle |

**What it means.** One file set can have one owner at a time. The check of M3 is what lets a second hand change frames
safely, so it goes first in either order. After it, whoever begins first keeps the five files until its milestone lands.
The owner has settled the order since: `concurrent-runtime` is complete before this roadmap starts (D27).

**Not established.** Compile times on other programs than the compiler with all steps on. The whole's cost at `-O0`.
What fibers in native code cost the new allocator.

### E16. What a call costs and what a better one would save

**Question.** The calls' protocol is 14.2% of the native instructions of MLton's set and 21.5% of the compiler's (E2).
Which parts of it are needed, which are not, and what would halve it? What do registers that a known callee leaves alone
bring, and raw arguments and results on the base that is planned? And is inlining the other answer? **Settles:** the
milestones on calls, their order with M5, M8a and concurrent-runtime's M23, and what has to be left to fibers.

**How.** In the tree `.worktrees/cg-r` at `f384075dac`, on E6's tree and E7's last allocator, which gives out rax
(`patches/e16-r1.patch`, never to land; every step is a name in `RUNE_E16`). The base is E6's B with quick checks
(`Bq`). x86-64 alone.
- *The bill* (`scripts/bill.py`, `calls.py`): E2's map of items and callgrind's counts, each instruction of the protocol
  given to one part. On the pin for 49 programs and the compiler; on the base, before and after, for four and the
  compiler.
- *Prototypes that run:*
  - `cover`: no test of the stack on the way in from a known caller that has tested for the callee's frame, up to 160
    slots of the 256 that lie above the limit; a call through a closure comes in by an entry that tests. Functions are
    compiled callees first; one that a cycle comes back to always tests.
  - `sink`: a function that tests does so at the first block that all of its calls lie behind; the way that calls
    nothing has no test.
  - `entry`, `regs`: a closure call's room is tested by the callee's entry alone; up to six arguments go in registers,
    through a second table of entries.
  - `raw`, `res`: a real argument or result of a known call in an xmm register, where someone reads its bits.
  - `pool`: the first result in rdi instead of rax. Without rax given out it gave what rax gives (`fib` 0.920 with
    either); beside rax it gives nothing more. Dropped.
- *Counts:* MLton's set (49 programs), `tests/perf`, the compiler. A run counts where its output, its messages and
  `--count`'s bytes and objects are the pin's. *Cycles* by `e0-full.sh`, five layouts a side, and by `e0-pair.sh`, one
  binary a side, where nothing under 3.5% is claimed.

**A call today.** For `fib`, ten instructions of the protocol a call: the return word two (`lea`, `mov` into the frame),
the base moved and moved back two, the jump, the callee's test two, its jump back, and the result into rax and out of
it. `tak` adds the arguments' moves. A call through a closure takes about 23: which function and how many arguments it
wants 3, the caller's test of the room 5, closure and arguments into slots 2 or more, the return word 2, the entry's
address 2, base and jump 3, the arguments loaded again at the entry 1 or more, the callee's own test 2, back 1, the
result 2. OCaml 4.14 takes four for `fib`: `call`, `sub rsp`, `add rsp`, `ret`; the first argument and the result are
both rax, and that version tests no stack [counted, `raw/other/fib.s`]. OCaml 5 tests with three more, and only where a
function has calls other than tail calls or a frame of 32 words or more
(`/home/ruud/reference/ocaml5/asmcomp/amd64/emit.mlp:905-920`) [read]. MLton's own back end makes the call that Rune
made: return word two, base two, the jump, one test of the stack at the start of each function two, the jump back, and
arguments and results through the frame's memory, a store and a load each (`raw/other/mlton-fib.s`, `mlton-tak.s`)
[read]. MLton is not ahead by its call; it has fewer of them.

**Result 1: the bill** on the pin at `-O2`, points of the native instructions [counted, `raw/pin/bill.O2.txt`]. "Mean"
is of MLton's 49 programs, "loops" and "calls" are E1's groups.

| Part | mean | loops | calls | fib | tak | knuth-bendix | hamlet | compiler | needed? |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| known call: return word | 1.76 | 0.95 | 2.32 | 10.19 | 7.32 | 2.23 | 2.21 | 2.35 | one of the two |
| base moved, moved back | 1.73 | 0.95 | 2.26 | 10.19 | 7.32 | 1.44 | 2.18 | 2.35 | one move a run of calls |
| jump there, jump back | 2.02 | 0.98 | 2.74 | 10.19 | 7.32 | 2.32 | 2.99 | 2.98 | yes |
| arguments | 2.95 | 2.78 | 3.06 | 0 | 6.10 | 3.43 | 2.69 | 3.93 | most |
| result into rax, out of rax | 2.21 | 1.17 | 2.94 | 10.19 | 7.32 | 0.71 | 3.64 | 3.10 | no |
| the callee's test of the stack | 2.37 | 1.00 | 3.31 | 10.19 | 7.32 | 3.99 | 3.83 | 3.71 | one in three |
| parameters moved at the entry | 0.97 | 0.97 | 0.97 | 0 | 0 | 0 | 0 | 0.98 | most |
| closure call: which function | 0.45 | 0.04 | 0.73 | 0 | 0 | 0.15 | 1.65 | 1.02 | yes |
| room tested by the caller too | 0.72 | 0.07 | 1.18 | 0 | 0 | 0.25 | 2.75 | 1.70 | no |
| entry's address, jump, return word, base | 0.97 | 0.09 | 1.59 | 0 | 0 | 0.33 | 3.85 | 2.16 | most |
| closure and arguments by way of slots, result | 0.59 | 0.05 | 0.97 | 0 | 0 | 0.20 | 2.57 | 1.35 | the closure's store |
| **the protocol** | **16.7** | **9.0** | **22.1** | **51.0** | **42.7** | **15.0** | **28.4** | **25.6** | |
| values saved over calls, read back or read there | 7.13 | 5.64 | 8.15 | 12.8 | 37.8 | 6.25 | 9.69 | 8.51 | D12 |
| polls of loops | 2.32 | 4.30 | 0.96 | 0 | 0 | 1.24 | 0.57 | 1.23 | M23 needs them |

(E2's 14.2% and 21.5% counted fewer of the moves of arguments and results.) There are 11.8 calls in 1,000
instructions, 16.5 in the calls' group and 18.6 in the compiler; of these 78, 70 and 63% are calls of known functions,
10, 13 and 18% known tail calls and 13, 17 and 18% go through a closure.

**Result 2: what the changes save**, instructions over the base's on MLton's 49 programs at `-O2` [counted,
`results.tsv`, `scripts/table16.py`]:

| Over `Bq` | all | loops | calls | better, worse by 0.2% | code | the most |
|---|---:|---:|---:|---|---:|---|
| `cover` | 0.992 | 0.993 | 0.991 | 28, 1 | 1.008 | peek 0.955, logic 0.963 |
| `cover`, `sink` | 0.988 | 0.992 | 0.985 | 29, 1 | 1.018 | tak 0.922, fib 0.938 |
| and closure calls (`entry`, `regs`) | **0.980** | 0.991 | 0.973 | 32, 0 | 0.999 | zebra 0.885, hamlet 0.946 |
| raw arguments and results alone | **0.981** | 0.991 | 0.973 | 9, 0 | 1.003 | raytrace-realarray 0.812, raytrace 0.838 |
| raw results alone | 0.993 | 0.995 | 0.991 | 5, 0 | 1.001 | tsp 0.873, simple 0.914 |
| **all** | **0.961** | **0.982** | **0.947** | 35, 0 | 1.002 | raytrace-realarray 0.804, tsp 0.851 |

The one that `cover` makes worse is `output1`, by 1.0%, and closure calls bring it to 0.985. Over the pin's items (p10)
the base is 0.780 (loops 0.696, calls 0.843) and all of it 0.749 (0.683, 0.799); that base is E7's 0.787 with quick
checks and `output1`.

**Result 3: what each call pays now.** Instructions of the protocol for each call, of any kind, and of them the tests of
the stack [counted, `raw/{pin,Bq,Bq-new}/O2`, callgrind]:

| Program | the pin | the base (E8's items, rax given out) | with E16 | with the two steps below [estimate] |
|---|---:|---:|---:|---:|
| fib | 10.0 (2.0) | 7.5 (2.0) | 6.5 (1.0) | 5.5 |
| tak | 11.7 (2.0) | 9.3 (2.0) | 8.0 (0.7) | 7.0 |
| knuth-bendix | 7.5 (2.1) | 7.4 (2.1) | 6.2 (1.0) | 5.6 |
| hamlet | 14.8 (3.4) | 12.8 (3.4) | 10.1 (0.9) | 8.7 |
| the compiler | 13.8 (2.9) | 12.3 (2.9) | 10.1 (0.8) | 9.0 |

Nothing here halves the protocol. About three tenths of it go: 2 to 25% with the planned selection and allocator, which
leave the base where the callee left it and the result in rax, and 13 to 21% of what is left with E16. The rest is the
call: a word to come back to, the base, two jumps, the arguments, and which function a closure is.

What is left, and what would take more of it (not built):
- *The return word in one instruction*, `mov qword [r14+n], address`, instead of `lea` and `mov`: one less for each call
  that is not a tail call, 0.88 points of the pin's mean, 1.16 in the calls' group, 1.18 in the compiler [counted from
  the bill]. The address has to fit 31 bits: an executable that is not position-independent, or code that `runevm` maps
  below 2 GB; then every call has a word that the loader writes.
- *The test of a closure call's arity.* Nearly every call through a closure has one argument. A table of entries that
  reaches below zero, whose entries there make the partial application, needs no range test for them: two instructions
  less a call, 0.7 points in the compiler, 1.1 in `hamlet` [estimate from the bill]. The table then has to cover every
  negative word that a partial application may hold.
- *`call` and `ret`* were measured for the last roadmap and gave nothing (1.003 of the cycles,
  `/home/ruud/.cache/claude-rune-drafts/ir-and-optimization/impl/progress/M18.md`) [reported].
- *A leaf without a frame of its own:* leaves have none any more. The base moves only where a call follows, by E8's
  `frame`.

**Result 4: registers of a known callee: do not build it.** Of the executed known calls 45% go to a function that calls
nothing (loops 76%, calls 23%, the compiler 31%) and 39% to one that can stop on slow paths alone, with all it
calls; **3.3% reach no safepoint** (5, 2 and 2%): nearly every function has an overflow, an allocation or a failed test
somewhere that calls C [counted, `raw/pin/bill.O2.txt`].

E3's cuts bound what any such rule can save [counted there]: any value that stays in a register over calls whose
clobbers are known, 1.17 points of the mean, 0.85 in the calls' group, 1.10 in the compiler; numbers alone 0.41; five
registers that callees keep, C's rule, 1.20, 0.87 and 0.50. Pointers are most of the first figure, and a pointer in a
register over a call that can collect needs maps of registers that the walk of the frames carries from callee to caller:
the machinery of a second kind of frame, for about one point. Over calls of functions that reach no safepoint no map is
needed, but they are 3.3% of the known calls (the compiler 2.2%; `hamlet` 16.5% once E5's checks are gone). E9's C
programs show the exception: where a loop calls and its state is numbers (`crc32`, `tarfind`), kept registers are worth
23 to 29%. In SML that loop is the inliner's to mend.

**Result 5: raw arguments and results on the planned base.** The gains of E10 stay whole: they do not overlap with E6's
and E8's [counted; E10's column is over the pin's code, at its sizes]:

| Program | E10, over the pin | here, over `Bq` | of it results alone |
|---|---:|---:|---:|
| raytrace-realarray | not run | -18.8% | -6.2% |
| raytrace | -18.8% | -16.2% | -5.4% |
| tsp | -11.1% | -13.1% | -12.7% |
| nucleic | -8.3% | -12.2% | -0.5% |
| barnes-hut | -14.5% | -11.8% | 0 |
| simple | -10.4% | -10.0% | -8.6% |
| fft-realarray, fft | about 0 | -3.8%, -2.0% | 0 |
| tensor | not run | -1.1% | -0.2% |

*The test for results is not needed.* A result goes raw where every return gives a real (0), or where besides one return
makes its bits and one caller reads them (1, the rule here), or where every return makes them (2): the same instructions
to 2 in 10,000 on twelve programs, 0.923 in the mean, and rule 0 makes 0.1% more code (`resrule=N`) [counted]. The type
of what is returned decides, and no walk over the callers is wanted. For an argument the test stays: the callee reads
its bits, or passes it to one that does, which a walk with callees first finds but for cycles.

**Result 6: inlining is not the other answer; it adds.** MLton's set at `-O2`, over `Bq` with the inliner as it is
(`inlineSize` 16, `lib/compiler/settings.sml:106-107`; `-O3` has the same limits) [counted]:

| Inliner | without E16 | with E16 | what E16 saves there | code |
|---|---:|---:|---:|---:|
| none (`--inline-size=0`) | 1.688 | 1.517 | 10.1% | 1.35 |
| 16, today's | 1 | 0.961 | 3.9% | 1.00 |
| 24 | not run | 0.936 | | 1.15 |
| 32 | 0.967 | **0.929** | 3.9% | 1.18 |
| 48, with `--growth=200` | 0.971 | 0.933 | 4.0% | 1.27 |

The inliner has taken what it can of the small leaf calls: a larger limit does not make E16 worth less, since what E16
saves is on calls that stay (recursion, the calls' group, closures). It is worth something for itself, and not what the
last roadmap measured on bytecode (`docs/plans/performance/ir-and-optimization.md:6327`: 16 gave 1.4%, 24 gave 2.0%):
with Low opened behind it, a call that goes takes its conversions along. At 32 `tsp` is at 0.579,
`matrix-multiply` 0.631 (`Array2.sub`, which E10 found out of reach of raw results), `nucleic` 0.794, `ray` 0.825,
`tensor` 0.830, `mlyacc` 0.915; and nine programs lose, without this experiment's changes: `raytrace` 1.072,
`raytrace-realarray` 1.083, `vliw` 1.031, `count-graphs` 1.027, `hamlet` 1.017. At 48 `peek` takes twice its
instructions. At `-O3`, whose inliner has the same limits, E16 saves the same 3.9% (0.961; loops 0.982, calls 0.947). On
`tests/perf` it is 0.990 of 15 programs: `tak` 0.928, `fib` 0.929, and none of the others moves by 0.1% [counted]. What
to take from this: D6's wish, *the inliner's limit chosen again on native code*, is worth 3.3% of the mean, nearly as
much as E16, for 18% more code, and the two add up. With this experiment's changes in, 32 still loses on seven,
`hamlet` 1.051, `count-graphs` 1.032 and `vliw` 1.028 the worst, and `raytrace` no longer. It needs a rule for the
programs that lose: why they do was not looked into, nor what the larger limit allocates (D6: `md5` half as much again
at 40). The compiler pays and does not gain: at 32 it runs 0.4% fewer instructions (23,591M for 23,697M) with 32% more
native code (25.8 MB for 19.5 MB), and compiling it costs 28% more (11,530M VM instructions for 8,989M) [counted,
`raw/self.tsv`, `raw/cost.Bq.i32.boot.O2.err`]. So a larger limit belongs to the functions whose copies make conversions
go, not to every call.

**Result 7: cycles**, all of E16 over the base [timed, load 25 to 44, `raw/pairs/*.txt`]:

| Program | layouts a side | instructions | cycles, 95% interval |
|---|---:|---:|---|
| hamlet | 5 | 0.946 | **0.951** (0.940 to 0.966) |
| tak | 5 | 0.922 | **0.952** (0.915 to 0.989) |
| knuth-bendix | 5 | 0.977 | **0.981** (0.973 to 0.991) |
| fib | 5 | 0.938 | **1.103** (1.059 to 1.148): slower |
| raytrace | 1 | 0.830 | **0.814** (0.778 to 0.833) |
| nucleic | 1 | 0.868 | **0.882** (0.856 to 0.892) |
| barnes-hut | 1 | 0.882 | **0.902** (0.883 to 0.913) |
| zebra | 1 | 0.885 | **0.930** (0.901 to 0.951) |
| lexgen | 1 | 0.959 | 0.979, not established |
| the compiler, `hamlet.sml` | 1 | 0.980 | 0.986 (0.949 to 1.018), not established |
| the compiler, itself, two runs | 1 | 0.977 | 0.976, not established |

Fewer instructions of the protocol become fewer cycles at about the same rate, but in `fib`. E0's five layouts keep
where in its 16 bytes a function starts. Twelve that move it in steps of 2 bytes give `fib` 0.980 in the median
and 0.987 in the mean, from 0.868 to 1.087, with about as many wrong predictions (13.0M for 12.0M), and `tak` 0.945 in
the median, from 0.840 to 1.109 (`scripts/lay16.sh`, `raw/pairs/*.lay.tsv`) [timed]. So `fib` is decided by where its
branches and returns lie for the predictor, and the 1.10 is one unlucky place, which the code as it is laid out today
does have.

**Result 8: the compiler, and what compiling costs.** An executable of the compiler that compiles itself takes 23,153M
instructions for 23,697M (0.977), with the closure calls and the tests alone as with all of it (it has no reals), and
writes the same bytes; rax alone brought it from 23,907M [counted, `raw/self.tsv`]. Of its native code alone, without
the runtime's C, E16 takes 4.6% (1,819M to 1,735M for `hamlet.sml`, callgrind). What the changes cost where the compiler
makes its own native code at `-O2` (463,437 operations of Low; VM instructions; `raw/cost.*.boot.O2.err`) [counted]:

| | the native pass | an operation | the whole compile |
|---|---:|---:|---:|
| `Bq` | 3,881M | 8,375 | 8,989M |
| tests and closure calls | 3,928M | 8,476 | 9,036M, +0.5% |
| and raw arguments and results | 4,293M | 9,263 | 9,400M, +4.6% |

The first is cheap enough for every level: at `-O1`, over A, it adds 46M to 7,176M, 0.6%, and saves 2.4% of MLton's set
there (0.976 of 48 programs; loops 0.986, calls 0.969). The second pays for a walk over the whole program of its own
(`rawcalls.sml`, 143 lines), which finds nothing in a program without reals. About half of it asks who makes and who
reads a result, which *Result 5* shows is not needed; it repeats itself until nothing changes, where one walk with
callees first would do for most; and with no real parameter in the program it need not start.

**What broke.** *Three faults, each found by `tests/lang` or MLton's set and mended.* (1) Lint level 2 refused raw
arguments before a function was opened (31 programs; the rule was the check's, not the code's). (2) With `pool` the JIT
compiled the loader's own functions for partial applications, whose results went to rax (`rt.closure_apply-paths`,
`model-elimination`: a crash): where a result lies is known to native code, to the JIT's code and to the VM's stubs
(`runtime/register/jit/masm.c`), and a change must reach all three. (3) The table of what an item does to rax (D11) had
to learn the new item for a test made late; I read its code to fill it in, which is what D11 wants done by a machine.
The last state: `tests/lang` natively at `-O2` with lint 2, 434 programs, 417 right, 132 of them under `--gc-stress 3`
as well; the other 17 are E6's known ones and those that restore an image [counted, `raw/lang.O2.Bq-new.txt`]. Recursion
700,000 deep through functions without tests, the stack's growth, handlers 200,000 deep, the trace of an uncaught
exception below functions without tests, an interrupted loop, and fifteen reals through tail calls, closures and
collections are right at `-O1` and `-O2` (`scripts/checks16.sh`).

**What it means.** *Keep the frame, change the call.* The frame in the VM's stack, the return word, the landing and "no
register survives a call" stay as they are; E12's loading, the walk of the frames, traces and M23's fibers rest on them.
Two milestones:

1. *The test of the stack, and closure calls* (`cover`, `sink`, `entry`, `regs`; about 270 lines of the 510 that E16
   adds [estimate]). After B's selection and the allocator with rax, whose files it edits; **before M23**.
   - Every function has three ways in, one after another in the same code: with its arguments in slots, tested with its
     arguments in registers, and past the test. A caller that does not know the callee takes the second.
   - A lint of its own comes with it: from the code made, that each cycle of known calls holds a test and that no chain
     between two tests is deeper than the slack. A mistake here writes past the stack and says nothing.
2. *Raw arguments and results of known calls* (`raw`, `res`; D14's first step), after 1 or beside it: the two do not
   touch the same lines but for the entry. Its analysis has to be written into a walk that exists (*Result 8*).

- *E12, code loaded into a running program.* The frame has one layout still. A function's record gains two numbers, the
  room it needs past its test and whether callers may go past it, so that a unit that comes later can use the third way
  in; without them it uses the second, which is always right. The second table of entries grows with the program as the
  first does. An interpreted function's word in it has to lead to a stub that stores the arguments: the prototype
  refuses a program that is not native whole (`runtime/register/jit/aot.c` of the patch). Raw arguments and results stay
  inside a unit: E12's refusal of results in registers once a program has begun then holds for calls between units
  alone.
- *M23, fibers.* A fiber's stack needs the 256 slots above its limit, as every stack does today. Functions without a
  test are no place to switch; each cycle of calls still has one, so a fiber that runs is asked within a bounded number
  of calls. Fewer tests are fewer landings for M23 to make. A test or a poll that switches has to keep raw arguments as
  it keeps the raw values of a loop, in raw slots. The other way about, M23 first and then this, would build landings
  and remove many of them.
- *M5 and M8a* are ahead of this. `nat_entries` is a field of the program's part of `struct VM`, not of a worker's.
- *Fibers are asked for nothing else.* A primitive that may switch, made as a call is (M23), is a call in this protocol
  too.

**The case for leaving the protocol as it is.** The two largest parts that were not needed, the base moved back at once
and the result through rax, go with milestones that are planned anyway. What E16 adds without reals is 2.0% of the
instructions of MLton's set, and 23 of the 49 programs change by less than 1%. They are cheap instructions, a comparison
and a branch that is never taken: `fib` takes no fewer cycles for 6% fewer of them. For that every function's frame
becomes a matter for its callers, and a mistake writes past the stack without a word, where today each function answers
for itself. The files are the ones that M23 has to edit. If one of the two milestones is to be cut, it is the first: raw
arguments and results gain as much in the mean and 10 to 19% in six programs, are checked by types, and touch no call of
a program without reals. *Against that:* the programs that Rune is used for are of the calls' kind. `hamlet` gains 5% of
its cycles, `zebra` 7%, the compiler 2.3% of its instructions, for 0.5% more to compile it; after A no proposal gives
the compiler as much (B gives it 0.1%, E7).

**What would have flipped it.** Cycles that did not follow the instructions in `hamlet`, `knuth-bendix` and `zebra`
(they do, 0.951, 0.981 and 0.930); a fault that only a run under stress could find; or an inliner at `-O2` that took the
calls away (it does not: *Result 6*). For registers of a known callee: many calls of functions without a safepoint;
there are 3%.

**Not established.**
- Cycles of the compiler: two measurements, 0.976 and 0.986, neither outside its limit.
- AArch64 and Windows: nothing was run. AArch64 has registers to spare for the same rules.
- A program that is not native whole, with `regs`: refused by the prototype.
- The two steps that were not built (one instruction for the return word, no range test for one argument): counts alone.
- Whether 160 slots is the best limit for `cover`; 256 is all the slack there is.
- The lint for the rooms: not written. The evidence is that nothing failed.
- What a debugger stepping through a function without a test would miss: it runs bytecode, so nothing is expected.

## Constraints

What holds for every decision and milestone, by the owner's word, by `AGENTS.md` or by the language.

1. **SML '97 as the language defines it.** `Overflow`, `Subscript`, `Div` are raised where the program says and not
   earlier; reals are IEEE doubles with no reassociation; evaluation order is kept.
2. **SML first.** rhc second; the front ends for Prolog, Scheme and Lisp where they share the gain; C as a yardstick.
3. **Correct before fast.** Every rewrite leaves the lints satisfied at any `--fuel`; `-O0` to `-O3` print the same,
   traces included.
4. **The owner's levels:** `-O1` is the base; `-O2` may take four times its compile and twice its code; `-O3` sixteen
   and four. Passes are judged as a set.
5. **The compiler builds with itself, with MLton and with Poly/ML,** to the same bytes. The back end is part of it. Its
   sources allow an `int` of 31 bits.
6. **One layout.** What an object looks like is said in `runtime/value.h` and `runtime/register/jit/masm.c`; what the
   back end knows of it is generated, but for what D4 allows.
7. **A dependency only in tests.** clang, z3 and the C programs are tools of tests that may be absent; nothing that
   ships needs them.
8. **Every fault found on master is planned here** (D28).
9. **GMP stays** (the owner, 2026-12-23); large integers are not this roadmap's.
10. **What `concurrent-runtime` leaves is the base** (D27): no atomic operation is moved, merged or dropped; what is
    known of mutable memory ends at every point where fibers may switch.

## The architecture

```text
 SML, Haskell, Prolog, Scheme, Lisp            (C, by tools/llread, in tests: D23)
        |                                              |
       Mid        inlining, specialisation: unchanged  |
        |                                              |
       Low        numbering; datatype facts (D7);      |
        |         checks removed, loops cloned (D6)    |
        |\                                             |
        | \----> Regs: register bytecode ----> interpreter, tier 1, tier 2 (D19, D22)
        |                                              |
        |   +------------------------------------------+
        |   v
        |         -O2 (-O1 from M18):
       Low, opened: lengths, tags, tests, accesses as operations (D1, D2)
        |         numbering with memory, motion, dead code (D3, D5)
        |
     items        selection by rules (D9); layout (D10)
        |
     registers    one linear scan with all its parts; its check (D11)
        |
     x86-64, AArch64: executable (whole, or of units: D18), image, or a unit's code for a running program

 held to: an interpreter of Low, both dialects; the lints; the allocation's check; the verifier; the engines
          against one another; expected outputs (D21, D26)
```

**What is new,** beside today's: the second dialect and its four passes; two steps on `Low`; rules for selection; a pass
for layout; another allocator with another check; an interpreter of `Low`. **What goes:** today's allocator, `hoist`,
the copies of primitives without their checks, the stack bytecode with its VM, and from M18 the closed forms that the
dialect replaces.

**One path.** A level runs a pass or leaves it out. There is one selector, one allocator and one emitter for all levels
and machines.

**Three rules hold it together.**
- *No pointer into an object is ever a value* (D2), so the collector and fibers see only what they see today.
- *What a pass may assume of memory is one table* (D3), used by the numbering, the motion, the selector's folding and
  the interpreter.
- *What an item does to registers, flags and memory is one table* (D9, D11), generated or checked against the code.

## Decisions

Each says what is asked, what the options are with their size, which one this roadmap recommends and by what evidence,
the strongest argument against it, and what would open it again. **The owner has taken all of them:** D1 to D26 as
recommended, on 2027-01-01. **Bold** in the table: those that the owner gave.

| # | About | Decided | Lands in |
|---|---|---|---|
| D1 | IRs below `Low` | none: first all on today's `Low`, then `Low` opened before selection, at `-O2` | M13, M18 |
| D2 | what the opened dialect has | lengths, tags, tests and accesses as operations; no pointer into an object is a value | M13 |
| D3 | what is known of memory | by class of object; a call, a poll, a store of the class end it | M4, M13 |
| D4 | where the runtime's sequences are written | for opened operations in SML, held to the C by a test | M13 |
| D5 | scalar passes | numbering with memory, motion, dead code; not the rest of LLVM's list | M13 |
| D6 | checks and loops | ranges at `-O1`; facts from calls and cloned loops at `-O2` | M9 |
| D7 | tests of constructors | say which constructors are constants | M5 |
| D8 | vector code | none; a kernel in C for the matrix product as a follow-on (N8) | |
| D9 | selection | rules in a text, compiled to SML | M6 |
| D10 | layout, scheduling | order and rare ways moved out; no scheduler | M7 |
| D11 | the allocator | one linear scan with all its parts at every level, its check first | M3, M8 |
| D12 | calls | the frame stays; one test of the stack for a tree of calls; closure calls by registers | M10 |
| D13 | machines | each milestone on AArch64 and Windows before it is done | all |
| D14 | reals without boxes | in known calls, then in constructors, then in tuples | M11, M12 |
| D15 | how an object says it has raw fields | a count in four free bits of its header | M12 |
| D16 | what stays boxed | 64-bit fields; arrays at a type variable; a global real goes raw | M11 |
| D17 | a tier 3 | none | |
| D18 | native code for units, the REPL, a running program | all three, in that order | M14, M15 |
| D19 | tier 2 | stays, its compile time mended | M2 |
| D20 | the stack bytecode | goes, with its VM, once five other checks are in | M16 |
| D21 | what tests compare with | an interpreter of `Low`, registers at `-O0`, expected outputs | M4 |
| D22 | the register bytecode | only raw fields change it; nothing blocks a portable one | M12 |
| D23 | the reader of LLVM's IR | a small tool of tests, late, never a gate | M17 |
| D24 | operations shared with C | five families, each for a program of SML's | M13 |
| D25 | levels and budgets | the budget as it is, and a second one for the whole compile | M2 on |
| D26 | verification | seven layers: lints, the allocation's check, no refusals, random programs, the interpreter, mutants, z3 on rules | M3, M4, M20 |
| D27 | order with `concurrent-runtime` | **it is complete first** | |
| D28 | faults of master | **all planned here** | M1 |
| D29 | functions without native code | **none in a program of `rune`'s or of `rhc`'s; the JIT runs what is loaded while the program runs** | M20, M14 |

### D1. How many IRs below `Low`

**Question.** The brief asks for the lower IRs of an optimising compiler. Does the native back end get one of its own,
and where does its work happen?

- **A. Medium: none. Selection, layout, the allocator and the datatypes' facts are built on today's `Low`** (E4, E7,
  E8).
- **B. Medium, after A: `Low`, opened. A second dialect of the same IR, made just before selection, in which the
  runtime's sequences are operations;** the same blocks, variables, printer and selector, with numbering, motion out of
  loops and dead code over it (E6). **Recommended: A first, then B, at `-O2`.**
- **C. Large: a separate IR** with machine types, stated effects, and passes, a lint and a printer of its own.

**The tests.** *SML '97:* over 48 of MLton's programs A runs 0.818 of today's native instructions and B 0.787,
medians 0.827 and 0.806; LLVM's `-O2` on the same `Low` runs 0.849, without the datatypes' fact (E1, E7)
[counted]. *Later optimisation:* B is where raw fields, checks that need no unchecked copy of a primitive and C's narrow
integers have a place; in A each is written into the selector. *Compile time:* A leaves the native stage at its present
cost; B adds about 1,000 VM instructions an operation, 5 to 7% of a whole compile (E6) [counted]. *Correctness:* B's
lint sees 42 of the 43 cases of wrong forms and broken proofs, and 8 of 29 of wrong numbers (E6), which is why D21's
interpreter comes before it. *The future:* a call and an atomic end what B knows of memory by the table that primitives
have already (D3).

**The evidence.** E1 set the size of the prize; E6 built the three designs in one compiler. C made the same code as B on
the kernels, at the same cost once its two conversions are counted. E9 then put C programs through B and changed no type
of `Low` and added no pass.

**The strongest argument against.** B's 3 points lie in eleven programs of 49, ten of them loops; its median gain over A
is 0.2% and the compiler gets 0.1% (E6). For the same 1,350 lines the calls may give more (D12). That is why B is a
milestone after A, before or after the calls as G1 decides, and can be left out without touching them.

**Basic now, state of the art later.** Now: B at `-O2`, the selector's closed forms kept for the other levels. Later in
this roadmap: `-O1`, when the opening is written for speed, and then about 600 lines deleted (M18). A separate IR is a
question for `rcc`, if that roadmap finds that C's own needs outgrow the dialect.

**What would reopen it.** C's needs in the dialect growing past the five shared families of D24; B's opening costing
more than 1,300 VM instructions an operation when it is built.

A lands in M5 to M8, B in M13.

### D2. The opened dialect: its operations, representations and what may not exist in it

**Question.** What does the second dialect say that `Low` does not, and what does it forbid?

- **A. Small: open the numbers only** (untag, tag, arithmetic on 64 bits, reals' decode and encode).
- **B. Medium: open numbers, lengths, bounds tests and accesses; leave calls, allocation, constructor tests and the
  loads of the VM's tables closed.** Two more representations: `raw` (a word the collector must not see) and `bits` (a
  real's bits). **Recommended.**
- **C. Large: open everything,** the allocation's limit test, header words and card marks among it.

Three rules hold in every option. *No derived pointer:* an address inside an object is made in the access that uses it
and is never a value, so nothing has to be found or mended by the collector. *Overflow is one operation with its test,*
read from the flags of the addition itself. *A check that was proved is not made;* for the lint a token stands in its
place until selection, where E5 needed a second copy, without its check, of 18 primitives.

**The tests.** *SML '97:* reals opened without the accesses run 0.885 of today's code, worse than A's 0.800 over the
same 18 programs: the parts do not stand alone, so option A is out (E6) [counted]. *Compile time:* E4 counted 3.90
operations for one of `Low`'s with everything spelled out, B's form has 1.19 (E4, E7) [counted]. *Correctness:* each
opened operation is one more claim about the layout; D4 says how it is held.

**The evidence.** Of what B leaves closed, the limit's test and the tables' loads are 0.6% of the instructions at the
most (E2, E6). Moving lengths, constants and decodes to a loop's edge is 3.5 of the 6.9 points on those 18 programs, and
giving a block's parameter its raw form another 5: both need exactly what B opens.

**The strongest argument against.** Two sets of primitives that mean the same are two places for one bug, and the
prototype's worst was there: a negative `Int64.int` taken for a word, found by reading (E6).

**What would reopen it.** Raw fields that need the allocation opened (M12): then allocation is opened too, alone.

Lands in M13.

### D3. What is known of memory, and what ends it

**Question.** Reads that are known already are worth 1.0 point on the 18 programs where the dialect matters and motion
of reads out of loops more (E6). Which operations end that knowledge, now and with fibers?

- **A. Small: alias classes by the kind of object and whether it changes** (immutable fields, `ref`s, arrays by element,
  lengths); a store ends its class; a call, a poll, a raise into a handler and every primitive that writes or asks the
  system end all that changes. **Recommended.**
- **B. Medium: the same with types from Mid** (two arrays of different element types never overlap).
- **C. Large: points-to analysis over the program.**

*Fibers and workers* (D46 of `docs/plans/concurrent-runtime/concurrent-runtime.md` ): a racing read gives some value
that was written, and no atomic operation is moved, merged or dropped. Atomics are primitives with that effect in
`concurrent-runtime`'s table already, so the numbering respects them with no line written [read]. A poll may become a
switch (its M23); it ends all mutable knowledge here from the start. If the allocation's poll may switch, as that
milestone tries first, allocation is one more line of the same table. Its M7 brings an effect `Switches` in
`src/isa/isa.sml`, which its M11 gives to every primitive that may wait (read in its tree at `5277b7d9dd`,
`src/isa/isa.sml:116`); forcing a suspension that another fiber evaluates and a poll may switch too [reported, by its
session on 2026-12-26]. The table here reads that effect and names the two that are no primitives.

**The tests.** *SML '97:* most of what SML reads never changes, and that knowledge survives calls: immutable fields and
lengths need no rule but dominance. *Correctness:* a store or a call that ended no knowledge gave the same code on all
fifteen SML programs of E6 and wrong code in 30 of 300 C programs at `-O0` (E9) [counted]: this rule needs a test that
is made for it (D26).

**The strongest argument against A.** It forgets more than it must: B is cheap where Mid's types reach `Low`. Nobody has
measured what B adds.

**What would reopen it.** A count, in M13, of the reads that B would share and A does not: over 0.5% of the MLton set's
instructions.

Lands in M13; the table of what ends what is written in M4, for the interpreter to use too.

### D4. Where the runtime's sequences are written

**Question.** Today a sequence of the runtime (a length, a barrier, an allocation) is generated from the JIT's
macro-assembler (`runtime/register/jit/masm.c`) into `lib/native/native_sequences.sml`, and AGENTS.md forbids a layout
fact in the back end. The opened dialect states some of them as operations. Where do those come from?

- **A. Small: written in SML by the opening, with offsets, shifts and kinds from the generated tables, and held to the C
  by a test** that runs every primitive opened and closed. **Recommended.**
- **B. Medium: generated,** by reading `masm.c`'s machine code back into operations.
- **C. Medium: turned round:** the SML form is the source, and `masm.c`'s macros are generated from it.

**The tests.** *Correctness:* one fact is written by hand in A, that a number's word is 2x + 1; all others come from
`native_layout.sml` (E6) [read]. `tests/opt/prims.sml` with the opening on, off and without passes prints the same 5,498
lines at two levels [counted]. That test lacks every conversion out of a 64-bit number, where the prototype's fault hid;
M1 adds them. *Later optimisation:* C would serve a third machine; it touches the JIT, which this roadmap leaves alone.

*What stays generated.* The machine code of an opened operation is still a piece that `masm.c` prints: the untag inside
an address, a length's test against a number and the two halves of the barrier become functions of `masm.c`, and
`make templates` writes them (E8). So the JIT and native code keep one source for code; what is written in SML is only
which pieces a closed operation falls apart into.

**The strongest argument against A.** AGENTS.md's rule exists because such facts drift. The answer is that they are in
one file, by name, and a layout change that the test does not see would break the closed form as well.

**What would reopen it.** A second layout fact by hand; a change of a value's layout.

Lands in M13, with the sentence of AGENTS.md that allows it.

### D5. The scalar passes, and those that are left out

**Question.** LLVM's `-O2` runs over a hundred passes. Which of them does Rune's code need below Mid?

- **A. Small: over the opened dialect at `-O2`: value numbering along the dominators, with reads by class and checks;
  motion out of loops, from a list of operations that may move; dead code; constants into addresses.** **Recommended.**
- **B. Medium: A with partial redundancy elimination, reassociation, strength reduction of addresses, sinking, and a
  second round.**
- **C. Large: an equality graph** (Cranelift) in place of separate passes.

**The tests.** *SML '97:* in E1's ablation, leaving out one of LLVM's scalar groups costs 0.8% at the most, one pass
against redundancy 0.4%, and all of those together 3.0% [counted]. A's passes are 6.9 points of the 18 programs they
touch (E6). *Compile time:* one more pass over the dialect costs 65 to 175 VM instructions an operation of `Low` (E4)
[counted]; A's four cost about 570 together, B's opening the rest (E6).

**What is left out, and why.**
- *A pass over machine instructions after selection (a peephole):* 5.0% at the very most, 3.8 of it in forms that the
  selector mends (E2).
- *Strength reduction of addresses:* nothing in E1; 0.7% on C (E9), and it lengthens live ranges.
- *Reassociation:* not allowed for reals, and for `int` only where no `Overflow` can come of it.
- *Unrolling:* nothing on these programs (E1).
- *An equality graph:* Cranelift's authors give the choice among equal forms 0.1%, and its bad cases took 2.3 s and 855
  MB for one function (S1.5) [reported]. Here 14,000 of 375,000 operations were shared and 636 moved: there is little to
  choose among (E6).
- *Hoisting whole operations of today's `Low`:* 0.07% (E5). `lib/compiler/backend/hoist.sml`, which runs at no level,
  goes when M13 lands.

**The strongest argument against.** Passes help one another, and each was judged against a set that A does not have.

**Basic now, state of the art later.** The follow-on *Loops* (*Follow-on roadmaps*) may add partial redundancy and
unrolling when a program asks for them.

**What would reopen it.** A program of the MLton set, `tests/perf` or the libraries more than 10% behind LLVM's count
for want of one of B's passes.

Lands in M13.

### D6. Checks removed, and loops cloned

**Question.** Bounds and overflow tests are the largest thing that LLVM cannot remove from SML's code, since each may
raise. How far does Rune go?

- **A. Small: intervals from the tests that dominate, inside the numbering walk,** with one relation for a loop's
  counter against a length; 270 lines, from `-O1`.
- **B. Medium: A, then what every known caller passes, then loops cloned on conditions that are tested once before
  them;** the last two at `-O2`. **Recommended, each a step that lands alone.**
- **C. Large: the graph of inequalities** (ABCD) with a search.

**The tests.** *SML '97:* over 17 programs with array loops 17.4% fewer native instructions at `-O2` (median 12.8), over
22 programs of calls 0.35% (median 0.04), over `tests/perf` 2.1% (median 0.2); at `-O1`, where A runs alone, 4.5% for
the loop programs (13.3% with all three steps there) (E5) [counted]. In cycles about two thirds of that [timed, load 20
to 27]. The compiler gains 0.24 to 0.36%. *Later optimisation:* the gain adds to D1's: 0.806 becomes 0.796 (E6). It does
not overlap, since the opened dialect shares checks and does not disprove them. *Compile time:* about 200 VM
instructions an operation for A, 100 and 350 more for the other two [estimate]. *Correctness:* a wrong proof reads
outside an array. The proof is written down as a token and checked by the lint; a prover made wrong by one on purpose
was caught in every mode.

**SML's own rule.** A check may not be moved to raise earlier than it did. So a loop is cloned: one copy without checks,
entered when a test before the loop says that none can fail, and the old one otherwise.

**The strongest argument against.** This is for users' loops over arrays and does nothing for symbolic programs. And
steps two and three were modelled by restricting the graph, not built on intervals (E5): their lines and cost are
estimates.

**The inliner is chosen with it**: with `Array2` in line matrix-multiply runs 21% fewer instructions, and with its
checks then removed half, and at `--inline-size=40` MLton's md5 allocates half as much again. M9 tunes them as one set,
by the owner's rule.

**What would reopen it.** Step two or three giving less than half of what the model says.

Lands in M9; the unchecked copies of primitives that it needs go in M13.

### D7. What a datatype says at a test

**Question.** `Low`'s test of a constructor's tag does not say which constructors are constants and which are objects,
so the code tests for a pointer before it reads a tag, even where the type rules one of them out.

- **A. Small: the test carries which constructors of the datatype are constants;** the selector drops the test that the
  type answers. **Recommended.**
- **B. Medium: types on every value of `Low`.**

**The tests.** *SML '97:* 11 of 12 programs that match on datatypes run fewer instructions, up to 13.4% (E2) [counted];
with E8's selection and the allocator it takes the MLton set from 0.840 to 0.818 and the compiler, at `-O1`, from 0.935
to 0.908 (E7) [counted]. That is the largest gain for the compiler of any single step. *Compile time:* none that could
be counted. *Correctness:* a wrong fact reads a small number as an address. The fact comes from the datatype's own
table, and the lint compares the two. *Size:* about 80 lines.

**The strongest argument against.** None was found. One repair goes with it: the verifier of the code asks for every
case in a table, and a match that tells its constants apart by comparisons is refused (E7, E8), a false alarm.

**What would reopen it.** Nothing foreseen; B is a question for unboxed sums, which are not in this roadmap.

Lands in M5, before selection changes (M6).

### D8. Vector code

**Question.** The last roadmap left vectorisation out and would open it again for "a front end or library (numeric
arrays) that makes such loops common" (its D22). `lib/tensor`, `lib/fft` and four others are there now. Does Rune
vectorise?

- **A. None: no vectoriser, no vector types; a kernel in C for the matrix product as a follow-on of `lib/tensor`
  (N8).** **Recommended.**
- **B. Large: vector types in the language,** 3,000 to 4,000 lines [estimate]: each operation in C, in the JIT and in
  native code.
- **C. Large: a vectoriser on `Low`,** 4,000 to 6,000 lines [estimate].

**The evidence** (E11). *The time is elsewhere:* over 42 workloads of the six libraries, loops over flat reals take 6.8%
of the instructions at the median, 9.7% with what is left to the JIT; three are over a third [counted]. *The loops do
not suit:* of the 32 hottest, 14 are sums, searches and walks of trees, whose order the language fixes, 7 go down a
column, and 9 write neighbouring elements, the largest 8.4% of its program. *LLVM vectorises none of 1,344 as they are,*
4 without overflow, bounds and polls, 211 with the tags gone too; one of our own would find 5 clean loops of 253 in the
benchmark of `lib/tensor` after D6 [counted]. *The scalar work is larger:* with the kernel written two rows at a time,
`Low` opened and checks removed that benchmark takes 0.477 of its cycles, and SSE2 in the product takes a further 21% of
what is left, AVX2 23% [timed, load 27 to 33].

**The tests.** *SML '97:* a sum in lanes, or with fused multiply-add, has other bits; no compiler may choose
it. *Correctness:* B and C need the interpreter, the JIT and native code held to the same bits. *The future:* a kernel
in C written with GCC's vector types serves AArch64 from the same source [read; not run].

**The strongest argument against.** The workloads are small. Whoever multiplies large matrices spends nearly all the
time in the product, at 4.0 cycles a multiply-add in the best SML here against 1.1 with SSE2 and 0.7 with AVX2. That
speaks for doing N8 soon, and for lending a `RealArray` through the FFI, hardly for C.

**What would reopen it.** A library whose loops over neighbouring elements hold a third of its programs' time, or a user
who writes kernels: then B.

Lands nowhere here.

### D9. Selection

**Question.** How are instructions chosen from `Low`, and from what description?

- **A. Small: today's selector, extended by hand.**
- **B. Medium: the patterns as rules in a text, compiled to SML when the compiler is built; what is known and when a
  load may wait stays SML. An item gets an operation code with a table of what it does to operands, flags, scratch
  registers and memory, in place of a name.** **Recommended.**
- **C. Large: a table of patterns read at run time, or tree covering.**

**What it selects that today's does not,** in the order to land: numbers in instructions and the tag taken off inside an
address (`seq`), with lengths, checks and globals read once along the dominators (`facts`); a load made by its only
reader (`fold`); the base register left where the callee put it (`frame`); tables of results and short remainders for
switches over constants (`table`, `range`); spilled operands read in memory (`slot`); masks made needless (`bits`).

**The tests.** *SML '97:* E8's steps together run the MLton set at 0.876 of today's instructions, median 0.907, and none
of the 49 programs is worse by over 0.2%; selection is half of that [counted]. *Compile time:* rules compiled to SML
cost 37 VM instructions an operation, as by hand; read at run time 127 (E8) [counted]. *Later optimisation:* the
operation codes are what D11's table for `rax` is generated from, and what a peephole or a second machine would
need. *Correctness:* 21 rules replace 71 lines, and each can be asked of an SMT solver (D26); `fold` broke once, when a
load waited past an operation that may raise, and the verifier refused it.

**The strongest argument against.** Twenty patterns are the easy ones. About half of what E8 adds is logic that no rule
states [estimate], so there will be two places to look.

**Basic now, state of the art later.** In M13 `facts`, `seq` and `bits` become needless, since the opened dialect does
the same in one pass (without them B loses 1.4 points and A 9.9, on the 18 programs where the two differ; E6). They are
built all the same: M13 comes late, and `-O0` and `-O1` run without it until M18.

**What would reopen it.** The rules covering less than a third of the selector when M6 is done.

Lands in M6.

### D10. Layout of blocks, and no scheduler

**Question.** In which order do blocks and instructions lie?

- **A. Small: one pass over the items: chains of blocks with cold ones last and loop tests at the bottom; a small block
  copied in place of a jump to it; the rare way of a test inside an item put behind the function.** **Recommended.**
- **B. Medium: A by measured or estimated frequencies** (Ext-TSP).
- **C. Medium: A and a list scheduler** with a model of the machine.

**The tests.** *SML '97:* A is 3.0 points on the kernels and the MLton set (E8), as E1's ablation of LLVM forecast (3.1)
[counted]. Its parts read 0 to 1.6% each and 3.0% together. *Compile time:* about 500 VM instructions an operation, the
dearest of E8's steps, and the only one that makes code larger, by 1.9% [counted].

**No scheduler, and this is settled.** Five hot loops in three orders, the best of them out of 143 random ones by a
model of the machine: no difference could be established by the clock [timed, load 16 to 23] (E8). LLVM's own code
is 0.1% better without its scheduler (E1) [counted]. The brief asks for scheduling; the machines that Rune runs on
reorder more than these loops hold.

**What is not planned:** threading of jumps below Mid, which gave nothing (E8), and Ext-TSP, for which Rune has no
frequencies.

**The strongest argument against.** Scheduling matters on in-order machines, and AArch64 has some. Nothing here was run
on one.

**What would reopen it.** An in-order AArch64 becoming a machine that Rune is measured on; profile guidance (a
follow-on), for B.

Lands in M7.

### D11. The register allocator

**Question.** The last roadmap built a linear scan without splitting and named a splitting allocator as its follow-on
(its D25 and F1). Which one now, and at which levels?

- **A. Small: today's scan, with better hints.**
- **B. Medium: a linear scan with all of these: a jump's moves joined, registers chosen by what they save, stores where
  they run least, values split at calls and kept over joins, ranges with holes, victims by weight; `rax` given out as
  one register among the others; at every level.** **Recommended.**
- **C. Large: regalloc2's design, or a scan over SSA form in one walk.**

**The tests.** *SML '97:* over today's allocator alone B saves 4.56% of the MLton set's instructions, median 2.82, no
program worse, and 1.87% of the compiler's; nine of twelve programs take fewer cycles and none more [timed, load 23 to
34]; `rax` is about a point beyond that (E7) [counted]. regalloc2 on the same problems does worse than B, 2.56 for 4.48
(E3). *Compile time:* B is cheaper than what it replaces, 1,684 VM instructions an operation for 1,901, since it makes
the items once (E7) [counted]. *Correctness:* this is where the risk is. The prototype made wrong code eight times;
three of them passed all of `tests/lang` and the kernels, and three passed the allocation's check as it then was. *The
future:* fibers in native code change frames and safepoints (D27).

**So the check comes first** (M3), over today's allocator, which passes it, with planted faults as mutants. Two rules
were learnt: after every item each value that is still to be read is in some register or slot; and the table of what an
item does to `rax` is either generated from D9's rules or held to the assembler's output. Without one of the two `rax`
does not land.

**The strongest argument against.** 1,700 new lines in the part of the compiler where a mistake is silent, for 2.8% in
the median program. The answer: today's allocator has no such check, about 600 lines of it go, and a loop with eighteen
`Word64` variables, which it refuses (*Defects*, A3), has to be mended in either case.

**Basic now, state of the art later.** Unlimited registers would be worth another 0.42 points (E3), so nothing better is
planned. What lies beyond is the rule that a call saves everything, which is D12's.

**What would reopen it.** M8 gaining under 2 points in the mean, or costing more than 1,227 VM instructions an item over
M13's dialect.

Lands in M3 (the check) and M8.

### D12. What a call costs

**Question.** The protocol of calls takes 16.7% of the native instructions of MLton's programs and 25.6% of the
compiler's, about 13% of all in both, when every move of an argument and a result is counted with it (E16). Which parts
are needed?

- **A. Small: keep the frame and change the call.** One test of the stack covers a function and the known functions that
  it calls, as far as the room above the limit goes; a function tests at the first point that all its calls lie behind,
  not at its entry; a call through a closure tests once and passes up to six arguments in registers. **Recommended.**
- **B. Medium: A, and registers that a known callee leaves alone** stay in use over the call.
- **C. Large: another frame:** the machine's stack, `call` and `ret`, or registers that every callee keeps.

**The evidence** (E16) [counted]. *A* saves 2.0% of the instructions of the set over everything else planned here, 2.7%
on its calls, 11.5% on `zebra`, and makes no program worse by 0.2%. *B* has little to work on: 3.3% of the known calls
that run go to a function that can reach no safepoint, since nearly every function has an overflow or an allocation
somewhere; keeping any value over any call is worth 1.2 points at the most and needs maps of registers. *C:* the last
roadmap measured `call` and `ret` at 1.003 of the cycles; five registers kept by callees are worth 1.2 points before
their cost. In cycles all of E16, raw reals with it, gives 0.951 on `hamlet`, 0.952 on `tak`, 0.981 on
`knuth-bendix`, 0.930 on `zebra`; `fib` is 1.10 by E0's five layouts, and between 0.87 and 1.09 over twelve that move
where its code starts, 0.98 in the median [timed, load 25 to 44]. The compiler takes 2.3% fewer instructions, for 0.5%
more to compile it [counted]. MLton makes the same call that Rune makes. It has fewer of them, which is the inliner's
work (N3).

**The tests.** *Correctness:* a wrong answer about who has tested writes past the end of the stack without a word. So a
check comes with it that reads the finished code: every cycle of known calls holds a test, and no chain between two
tests is deeper than the room. *The future:* fibers switch at a test or a poll, and each cycle still has one. A
function's record gains the room that it needs past its test, so that a unit linked later can call it either way.

**The strongest argument against.** The two largest wastes of the call, the base moved back at once and the result
through `rax`, go with D9 and D11. What is left is 2% of cheap instructions, for a rule that spans functions, where
everything else in the back end can be judged one function at a time.

**What would reopen it.** Fibers in native code that need a test in every function: then only the closure calls' part
stays, about 0.8 points [counted, as the difference of two rows of E16's table].

Lands in M10.

### D13. The machines, in step

**Question.** Native code runs on x86-64 under Linux and Windows and on AArch64. Does each step land on all of them?

- **A. Small: each milestone lands on all three, with what a machine lacks switched off there by its description, and is
  run on AArch64 and on Windows before it is done.** **Recommended.** AArch64 runs under qemu here, and on a real
  machine in CI: the `native` job of `.github/workflows/aarch64.yml`, by hand, which gives times too.
- **B. Small: x86-64 first; AArch64 follows in a milestone of its own.**

**The tests.** Every step of E8 and E7 compiled for AArch64 with the checks on and none was run there: that no prototype
was run is this roadmap's largest gap [counted, static]. `fold` and `slot` are off there, since the machine has no
operand in memory; moves in pairs are worth having there and not on x86-64 (E8). *Correctness:* B lets the table for
`rax` and its like grow for one machine alone.

**Levels of the x86-64 instruction set.** The baseline stays the x86-64 of 2003. `cmov`, `lea` and `sse2` are all that
the steps of this roadmap ask for; vectors need no more (D8): SSE2, which is in the baseline, takes 21% off the cycles
of the one workload that has a use for them, and AVX2 23%, a difference that is not established (E11). So there is no
option for a level and nothing new in the cache's key. A kernel in C that wants AVX2 asks the processor when it runs.

**The strongest argument against.** qemu makes each milestone slower to finish by hours.

**What would reopen it.** Nothing foreseen.

Holds in every milestone that touches native code, the JIT or the runtime.

### D14. Reals without boxes

**Question.** A real in a record, a constructor, an argument or a result is a tagged word that has to be decoded and
encoded, or a box. Where do raw bits go, and in which order?

- **A. Medium: arguments and results of known calls,** an argument where some reader wants the bits, a result where
  every return gives a real; no object changes.
- **B. Large: A, then constructors that are declared with reals,** laid out with their raw fields last.
- **C. Large: B, then tuples and records.** **Recommended: A, then B, then C, each a step that can be the last.**
- **D. As C, with arrays at any type kept flat.** See D16.

**The tests.** *SML '97:* all three steps of C take 24 to 29% off the cycles of ray, tsp, nucleic, barnes-hut and
raytrace [timed, load 22 to 31, one layout a side], against the pin's code; A is 8 to 19% of the instructions of tsp,
nucleic, barnes-hut, raytrace and simple (E10) [counted], and nothing of ray's. Tuples alone lose 4 to 6% on nucleic and
raytrace, since a real is then decoded at each call: C needs A. On top of everything else planned here A saves 1.9% of
the instructions of MLton's set, and 10 to 19% of six programs (E16) [counted]; B and C were measured over the pin's
code alone. *The compiler* gains nothing and pays 0.4% for the collector's test of raw fields. *Correctness:* a reader
of an object that does not know of raw fields writes over memory. 37 places were found, among them the relocation of
chunks (`runtime/gc/chunk.c:466-476`), the writer of images (`runtime/image.c:175-180`) and pattern selectors
(`runtime/gc/gc.h:248-262`).

**What it depends on.** The collector's bits (D15). A constructor's layout is a fact of its declaration, the same at
every level and in every unit, so a level cannot switch B off: it is part of the format of units and images. C's tuples
have no declaration, so readers at a polymorphic type test the header.

**The strongest argument against.** B and C change the heap's layout while `concurrent-runtime` changes the collector,
for programs that compute with reals. A does neither. By instructions it has a third of the whole gain on tsp and
nucleic, three quarters on raytrace, and none on ray.

**Basic now, state of the art later.** Unboxed records and sums, chosen by the programmer as in OxCaml, are a follow-on.

**Where programs keep their reals** (E10): of twenty programs only two gain more than 1.1% from B, and no library does;
tuples are where programs and libraries keep them. So B is worth its lines as the step that C stands on, and for those
who declare a constructor for the purpose, and M12 brings figures for C before it is cut.

**What would reopen it.** A bringing most of the gain over D11 and D12: then B and C wait.

A lands in M11, B and C in M12.

### D15. Where an object says that it has raw fields

**Question.** The byte `pad` was kept free for this, as its comment says (`runtime/value.h:114`). `concurrent-runtime`
gives it to the collector (its D39, taken 2026-12-25).

- **A. Small: a count of 0 to 15 raw words, which come last, in the high four bits of the kind's byte, written once when
  the object is made.** **Recommended.**
- **B. Medium: kinds of their own.** All fifteen kinds that fit are taken (`runtime/value.h:54-80`).
- **C. Medium: a longer header, or a table beside the heap.**

**What `concurrent-runtime` has agreed to** (its session's answer of 2026-12-26; its milestones carry the rules, and its
document is to state them) [reported]:
1. the high four bits of byte 0 are the program's; its M16 moves the bits of `RUNE_GC_BITS`, the build that tests them
   for the collector, to `pad` or drops that build, and it says so before it takes another way;
2. walks over fields that its M16 to M18 add or change ask `obj_scanned_fields`;
3. its M17's copy takes the header from the word that was read before the swap;
4. its M9 leaves room for a third rule in the writer of images.

At `31eae724cc` its branch does no more with `pad` than master (`CAF_ONLY`, within a collection,
`runtime/gc/gc.h:536-541`; its D39 lands in its M16) and leaves the four bits alone, and `cr-m10`'s claims of
suspensions write `contag` and field 0 only [read]. So the bits are free today.

**What it brings that this must respect.** Its fibers and waits are suspensions with one field that is not scanned and
is no raw word either. So the number of raw fields is what the four bits say, never the length less what is scanned; and
the writer of images, which writes unit for a field that is not scanned (`runtime/image.c:176-180`), needs three cases:
a value, a raw word, and a fiber's.

**The tests.** *Correctness:* two tests must exist before the first raw field, because no verifier of the heap sees a
miss there: `Runtime.share` over objects with raw fields, and equality at `-O0` (E10).

**The strongest argument against.** Four bits are the last room in the header's first half.

**What would reopen it.** `concurrent-runtime` needing the bits: then C, with a table by code address.

Lands in M12, whose first step reads what `concurrent-runtime` left.

### D16. What stays boxed or tagged

**Question.** The owner's scope names 64-bit numbers and arrays beside reals. Do they follow?

- **A. Small: neither. A global real is kept raw, as a change of its own.** **Recommended.**
- **B. Medium: raw `Int64` and `Word64` fields.**
- **C. Large: every `real array` flat,** also where it is made at a polymorphic type.

**The tests.** *B:* across all the programs of E10 almost nothing reads such a field [counted]; what 64-bit code needs
is to stay raw between operations, which M13 gives it (psdes-random 0.754 to 0.501, vector64-concat 0.879 to 0.727;
E6). *C:* every reader of an array at a type variable would have to ask what it holds, and `RealArray` has the gain
already; matrix-multiply, which the brief of E10 expected to win, reads through `Array2` compiled at a variable, and
gains nothing (E10). *The global:* 13.4% of mandelbrot's instructions decode one global real in a loop.

**The strongest argument against.** C needs nothing of the programmer, where `RealArray` has to be asked for, and the
owner named arrays in this roadmap's scope.

**What would reopen it.** Specialisation of functions by representation (a follow-on on inlining), which makes C's test
rare.

The global lands in M11, as a step of its own.

### D17. A third tier of the JIT

**Question.** The owner asked for a tier 3 (2026-12-25), in SML or in C. Is there one, in which language, and what
starts it?

- **A. None: native code comes from the back end ahead of the run, and gets into a running program where a unit is
  linked** (D18). **Recommended.**
- **B. Medium: a tier 3 in SML:** the back end inside the program, started by a count of calls and loop turns.
- **C. Large: a tier 3 in C:** a second copy of the back end in the runtime.

**The tests.** Median net gain over tier 2 in 22 programs, with a trigger at 10,000 calls and turns (E12) [estimate from
counts]:

| | C | SML as native code | SML on tier 2 |
|---|---:|---:|---:|
| the programs as they are, about 0.3 s | 26.1% | 24.9% | 4.0% |
| runs a tenth as long | 19.6% | 13.2% | -140.5% |
| runs ten times as long | 27.6% | 26.9% | 23.0% |

*Size:* C is 5,200 lines a second time, and what E7 and E8 add to the back end after them. *Compile time:* what is hot
is 8 functions in the median program. *Correctness:* two back ends to hold to one another. *The future:* fibers let code
be taken back only at a stop (D57 of `concurrent-runtime`), so a trigger would wait for its M23.

**The evidence.** The same allocator in C and in SML takes 1 to 5.2 times the instructions when Rune compiles the SML
natively; 2.3 of that is SML as a language, by MLton, and 2.3 is Rune (E12). C's column rests on that ratio: the C back
end was not written. Loading native code into a running VM was built, and was right in 69 of 69 runs and in all 924 test
runs, in 457 of which code was loaded.

**If the owner wants a tier 3 all the same:** B, after D18's three steps and `concurrent-runtime`'s M23: the back end as
native code in the REPL's own program, a trigger of 10,000 calls and turns weighed against the function's size and
sampled by a timer, new code beside the old, entered by a jump at the old entry and by a stub at each loop's head, and
no results in registers. It starts from `results/E12/patches/t3-load.patch`.

**The strongest argument against A.** A long run of a program that was given as bytecode stays at tier 2, 1.4 times the
instructions of native code [counted]. Whoever has such a run can compile it.

**What would reopen it.** A use of Rune in which code arrives as units at run time and runs for seconds: a server that
links plug-ins, or the portable bytecode of a follow-on.

Lands nowhere; what replaces it is D18.

### D18. Native code for units, for the REPL and into a running program

**Question.** `rune --native` takes whole programs only (`src/driver/main.sml:1995`), and native code is loaded once, at
the start of a process (`runtime/register/jit.c:163-164`). What is lifted, and in which order?

- **A. Medium: `rune --units --native`, and the REPL shipped as a native executable.**
- **B. Medium, after A: the loader takes a unit's native code when it is linked.**
- **C. Medium, after B: the back end inside the REPL's program, for what is typed.**
- **D. Large: small functions in line across units.**
- **Recommended: A, then B, then C. D goes to a follow-on on inlining.**

**The tests.** *Speed of the REPL:* with ten declarations typed 891 M instructions for 1,259 M, and 451 ms for 607
[timed, load 23]; with a hundred 1,135 ms for 1,764. *Its start:* with none typed 377 ms for 227: reading the native
image costs more than it saves. A linked executable does not read it [read], so the start is a condition of A: no slower
than today. *What a unit at a time costs:* 8.8% more instructions on tier 2 and 13% more natively, for want of what D
brings [counted] (E12). *C* would add about 4% to a session [estimate].

**What A must decide on the way: images.** `Runtime.save` is refused in every process that was started with native code,
whatever its frames are (`runtime/image.c:440`; the emulated fork likewise, `:421`), so a native REPL loses
`:save-image`. Either the image's format takes native frames by their landings, or the frames are turned into the
interpreter's before the save, as the debugger does already. The second is tried first: it changes no format. In either
case that test changes too.

**The strongest argument against.** Sessions in a REPL are short, and nobody has asked for a faster one. The first of
these steps also serves whoever compiles by units and wants native code (the last roadmap's F14).

**What would reopen it.** A's start staying slower than today's.

A lands in M14, B and C in M15. D29 adds to A: a unit that a store holds has its native code there too, and an image of
a native program's own goes on in native code.

### D19. Tier 2

**Question.** With native code ahead of time and none at run time, what becomes of the JIT's second tier?

- **A. Small: it stays as it is, with a repair of its compile time.** **Recommended.**
- **B. Medium: the allocator's better parts in C too.**
- **C. Large: it goes, and tier 1 with the interpreter serves bytecode.**
- **D. Large: a tier 2 in SML,** as the brief asks to consider.

**The tests.** It is what runs a bare `.rbc`, a function that has no native code, a debugged program and the JIT's
oracles. *B* is worth 2 to 4 points (E12). *D:* tier 2 spends 10,634 instructions for an operation of `Low`, and the SML
back end as native code 27,967 (E12) [counted]; it would have to be native code beside the VM in every process that runs
a bare `.rbc`, which carries no compiler. *The repair:* its compiler makes and frees a label for every byte of bytecode
(`runtime/register/jit/compile.c:1383-1386`) and writes code a byte at a time with a check each
(`runtime/register/jit/x64.c:38-40`); without that both tiers compile in 20% fewer instructions, to the same code
[counted]. The patch does not compile for AArch64 yet, whose label has no such field.

**The strongest argument against.** Tier 2 is the largest piece of C that this roadmap leaves with a second register
assignment of its own.

**What would reopen it.** M15's step 2 making native code usual wherever tier 2 runs now.

Lands in M2.

### D20. The stack bytecode

**Question.** The brief says that the stack bytecode can be dropped, and the owner put it in scope. What is lost, and
when does it go?

- **A. Medium: it goes, with `runevm-stack`, in two steps: what replaces it as a reference lands first and runs beside
  it; the removal follows when the interpreter of `Low` runs in `make check`, and before the bytecode gets raw
  fields.** **Recommended.**
- **B. None: it stays** as an independent second engine, for tests alone.
- **C. Small: it stays until this roadmap closes.**

**The tests.** *Correctness:* of 95 faults planted in the compiler and the VMs, no fault was seen by the stack's output
alone, and one by its allocation alone, a constant that nothing reads (E13) [counted]; no other reference sees that one,
so a rule of `LowLint` comes with M4, that no idle operation is left that nothing reads. *Size:* 4,540 lines go, 1,418
of them generated, and 182 come; `tests/lang` and `tests/errors` pass without it, 1,098 of 1,098 [counted]. *Compile
time of the tests:* about 12% of `make check`, 17% of the campaign [estimate, from the runner's histories]. *Later
optimisation:* one set of instructions for M12 where there would be two; the bound of sixteen results is no longer
shared; the representations section can be required. *Portability* is no reason to keep it: the register VM builds as
C99 without the JIT, GMP, libffi or an operating system, and runs.

**The strongest argument against.** This roadmap replaces the last stage of the compiler, and that is when a simple,
independent second engine is worth most. `Stack` is 439 lines, with no fast paths and no tiers, and cost 2,387 added
lines in eleven weeks. Once it is gone nobody will bring it back. The answer is D21, and that it lands first.

**What depends on the owner.** D62 of `concurrent-runtime` names the stack VM as the oracle of programs without fibers:
that sentence changes. The baseline of the coverage guard is taken again, which needs the owner's word (`AGENTS.md`).

**What would reopen it.** During the time that both run, a fault that the stack sees and D21's references do not.

Lands in M4 (what replaces it) and M16 (the removal).

### D21. What the tests compare with

**Question.** Without the stack VM every engine that is left has a part in common with the code under test. What is the
reference?

- **A. Medium: several, each for what it does not share.** **Recommended.**

| Reference | For | Shares with what it judges |
|---|---|---|
| the program's own expected output, for every build of `levels` | all that a program shows | nothing |
| the registers at `-O0`, interpreted | what has no expected output, and the levels against each other | the front end, `Lower`, `Regs`, the register loop |
| native code of the same build, and its allocation | `Regs`, the loop and the JIT | the front end, `Lower`, the primitives in C |
| a register VM whose fast primitives all decline | `runtime/register/fastprim.h` | all else |
| an interpreter of `Low`, in both dialects | every pass on `Low`, selection and allocation; one function before and after one pass | the front end, `Lower`; the VM that runs it |

- **B. Small: the registers at `-O0` alone.**

**The tests.** *Correctness:* the registers at `-O0` saw 52 of the 95 faults where the stack saw 54 (E13) [counted]. Two
that only the stack saw are faults of the stack target itself; a third is in a primitive's C, and the register VM
without fast primitives sees it; and the registers saw one that the stack did not. They see faults of `Regs`, though
they share it, because native code is made from `Low`: in nine faults native code alone disagreed. But the native back
end is what this roadmap rewrites, so it cannot be the only other. That is the interpreter's place. *Allocation:* 364 of
364 builds allocate the same interpreted and native [counted]; when M13 removes allocations it becomes "no more
than". *GMP:* a dropped limb in Rune's own `IntInf` (c2929ef70c) was once found because the stack VM is built without
GMP, so `bin/runevm-sml` runs programs in `make check` from then on.

**The interpreter's weakness** is that it runs on `runevm`. In the nightly it also runs as the last release's program on
the last release's VM.

**The strongest argument against A.** Five references are more to keep than one engine. Four of them exist and cost no
extra compile.

**What E14 found.** The interpreter was built: 528 lines by hand and 902 generated. It runs whole programs from the
`Low` that selection is given, at eight million operations a second, and prints what it should for 396 of the 434
programs of `tests/lang`; the others ask the runtime about itself. Of eighteen planted faults it saw twelve, and native
code held to bytecode saw the same twelve [counted]. So it is kept because it shares nothing with the registers and
because it names the place, not for faults that it alone would see.

Lands in M4.

### D22. The register bytecode, and a portable one

**Question.** May this roadmap change the register bytecode, and does anything in it block the portable, checked network
bytecode that the owner left to a later roadmap?

- **A. Small: no change of format but what D14 needs** (a raw field said in the instruction and in the representations
  section). **Recommended.**
- **B. Medium: bytecode of a lower level,** so that tier 2 gains from D1's passes.

**The tests.** *B:* `-O3`'s bytecode equals `-O2`'s on tier 2, and `-O1`'s is 4.6% behind (E12) [counted]: better
bytecode has little to give. One fact would be worth carrying: tier 2 makes the same test of a constructor as native
code, and gains from D7 only if the bytecode says which constructors are constants (E2). That is a small addition to the
section, and M5 measures it. *Portability:* the representations section is trusted by tier 2 without a test, and a file
that lies there can crash [read]. So a program from an untrusted peer needs either a verifier of that section or tier 1.
That is so today, and D14 B adds one more claim of the same kind to it. Nothing here makes it worse in kind.

**What the follow-on on a portable bytecode gets from here:** the interpreter of `Low` (M4), which gives the meaning of
an operation without a machine, and the list of what a verifier would have to prove.

**What would reopen it.** That roadmap being started before M12 lands: then the claims about raw fields are designed
with its verifier.

Lands in M12.

### D23. A reader of LLVM's IR

**Question.** The owner chose a reader of clang's output as the way to put C's benchmarks through Rune's back end
(2026-12-25). What is it for, where does it live, and what depends on it?

- **A. Small: a tool in `tools/llread`, about 1,100 lines, built by no default target; no milestone and no gate waits
  for it.** **Recommended.**
- **B. None: its findings become SML tests.**
- **C. Large: a front end for C,** `rcc`, which the owner made a later roadmap.

**The tests.** *What it showed:* over 19 C programs our back end runs 1.30 of the instructions of `llc -O2`
(median 1.27) and 1.21 of its cycles [timed, load 18 to 26]; `llc -O0` is at 1.83 and gcc 13's `-O2` at 1.09 (E9)
[counted]. On SML the order is the other way: 0.787 against 0.849 (E7, E1). *Correctness:* C at `-O0` found a planted
fault in what is known of memory that none of fifteen SML programs showed (30 of 300 programs fail). M4 has to find it
with random SML programs, and then this argument falls away. *Independence:* the text changes with each release of LLVM,
and the tool needs clang on the machine.

**Why these programs.** SPEC's sources need a licence, so its figures here are others' (S1.3). CoreMark, the nineteen
programs of Embench, zlib and gcc's torture programs are free and small, and check themselves.

**The strongest argument against A.** What C asks of a back end, registers kept over calls and loads folded at raw
addresses, is little of what SML asks. As a yardstick it pulls the work the wrong way. So its figures are reported and
are no gate.

**Licences.** None of the C programs enters the tree: Embench and gcc's tests are under the GPL, and CoreMark has an
agreement of its own, by which no figure here may be called a CoreMark score.

**What would reopen it.** `rcc` being started: then the reader is its first test.

Lands in M17, the first milestone to be cut.

### D24. Operations that C asked for and Rune has a use for

**Question.** E9 found twelve families of operations that C needs and the opened dialect lacks. Which belong to Rune?

- **A. Medium: five of them, in M13:** loads and stores of 8 to 32 bits at a raw address; arithmetic on 32 bits with
  rotations; sign and zero extension; a choice without a jump (`select`); a direct call of a C
  function. **Recommended.**
- **B. Small: none until a program of Rune's asks.**

**The tests.** *SML '97:* `Word32` and `Int32`, `PackWord`'s reads (a third of checksum's native instructions is the
frame of such calls, E2), `Int.min`, `Int.max` and `abs`, and the FFI's `address_peek` and `address_poke`, which are
calls of the VM from native code today. *Evidence of a gain:* one round of a hash on `Word32` is 26 instructions from
E6's compiler; the same round in C through our back end is 13 with 32-bit operations [counted, one kernel]. What the
five bring to the SML benchmarks was not measured. *rhc* uses the first and the last for `Storable` and foreign calls.

**What stays with the reader:** a global's address, memory in the frame, C's entry and return.

**Two that were seen and are not taken up:** a division by a variable that is done in 32 bits where both numbers fit
(E9), and a closure's call without a range test of its arity, 0.7 points of the compiler (E16). Both are small, and wait
for a program that needs them.

**The strongest argument against.** They are planned on use and not on a measured gain. So each lands with a program of
`tests/perf` that it speeds up, or does not land.

**What would reopen it.** None foreseen.

Lands in M13; the direct call may be left to a follow-on of the FFI.

### D25. Levels and budgets

**Question.** Which step runs at which level, and what may the native stage cost?

- **A. Small: the table of E15: one path of code for all levels, all of the machine level's steps from `-O1`, the opened
  dialect at `-O2` first and at `-O1` when it is written for speed; two budgets at `-O1` and the owner's ratios above
  it.** **Recommended.**
- **B. Small: as A, with the opened dialect at `-O1` from the start.**
- **C. Medium: a fast back end for `-O0` and `-O1`, and a second one that optimises.**

**The budgets.** At `-O1`, over the compiler's sources: at most 8,700 VM instructions of the native stage for an
operation of `Low`, as the last roadmap has it, and *no whole compile dearer in machine instructions than at the tree on
which M1 begins*. The second is new and is the stricter one: VM instructions hide the runtime's C and the collector
(E4). At `-O2` and `-O3` the owner's rule: four and sixteen times `-O1`'s compile, twice and four times its code.

**The tests.** *Compile time:* today's `-O1` spends 7,545; E4's patches bring that to 5,952, all of A's steps to about
6,950, and the opened dialect to 7,886 (E4, E6, E7) [counted]. In machine instructions the whole compile is then 0.90 of
today's with A and 0.95 with B (E15) [inferred]; M9 to M11 add about 2 to 3% to that [estimate]. *SML '97:* B at `-O1`
is worth what it is at `-O2`: 0.843 becomes 0.815 (E6) [counted]. *Correctness:* C is two back ends to check; A is one.

**The strongest argument against A.** Users run `-O1`, and B gives them three points for 5% of a compile, still under
today's price. What speaks for A is order: the dialect is the newest code, and `-O2` is where it can be wrong with the
least harm. M18 follows as soon as M13 has stood four hours of random programs and the owner has seen its figures (G3).

**What would reopen it.** M2 giving less than E4 measured: then B waits for a budget of its own.

Lands in M2 (the second budget's test) and in each milestone.

### D26. How the back end is verified

**Question.** Which checks guard the new passes, and which of them must be there before the first pass?

- **A. Small: today's lints and `tests/lang`,** with a mutant for each pass.
- **B. Medium: seven layers, each for what the others cannot see.** **Recommended.**
  1. The lint of each representation after each pass, and `Pass.spend` before each rewrite.
  2. The allocation's check, with what a handler finds at its entry proved, and the tables of what an item does to a
     scratch register held to the assembler's output (M3); then an option of the tests that hands those registers out
     first, under which a wrong table makes a wrong program (M8).
  3. No function that native code refuses: a refusal ends the compile (D29, M20).
  4. Random programs, native code against bytecode, every fourth with an interrupt that waits behind the mask (M4).
  5. The interpreter of `Low` over those programs and `tests/lang` (M4).
  6. For each rule that a pass could break a mutant, and in the generator a program that shows it (the pass's own
     milestone).
  7. z3 on the rules of selection and of the opened dialect, asked when a rule changes (M6, M13).
- **C. Large: each function before and after each pass put to a solver.**

**The tests.** *Correctness* (E14) [counted]: of eighteen faults planted in the opened dialect's passes the lints and
the check of the allocation see eleven, random programs twelve, the two together sixteen. What no lint can see is a test
of an overflow left out, a constant one too large, a store or a call that ends no knowledge, a read moved out of a loop
that writes it. Below `Low` the check refused fourteen of fifteen planted faults of the allocator, and random programs
showed ten. 305 random programs with nothing planted were right in every combination of the prototypes' steps. *The
cost:* 80 s of CPU in `make check` for twenty random programs, about 280 s for `tests/lang` interpreted in one dialect
[estimate], of some 12,000.

**The strongest argument against B.** Layers 4 and 5 saw the same faults, so one of them would do. If one goes it is the
interpreter: it is a third meaning for a hundred primitives, and random programs need only the bytecode that exists.
What is lost then is the one reference that shares nothing with the registers and their loop, once the stack bytecode is
gone (D20, D21), and the one that says where.

**Basic now, state of the art later.** C is what Alive2 does for LLVM. Rules as data (D9) are the first half of it.

**What would reopen it.** A fault that reaches a campaign and that none of the seven sees.

Lands in M20 (3), M3 and M8 (2), M4 (4, 5), M6 and M13 (7), and with each pass (1, 6).

### D27. The order with `concurrent-runtime`

**Question.** That roadmap is being executed, and its M23, fibers in native code, rewrites the five files that this
one's M6 to M8 rewrite. Who goes first?

**Decided (the owner, 2026-12-26):** `concurrent-runtime` is expected to be complete before this roadmap starts. So M1
begins on the tree that it leaves, and no file has two owners.

**What follows from it.**
- Every citation and line number here is of the pin. Each milestone opens its own again, M3, M6 to M8 and M10 above all,
  since frames, landings and polls will have changed.
- The prototypes' patches will not apply as they are. What they establish is the design and the figures; the first step
  of each milestone is to measure its base again.
- M1 looks first at which of its defects still stand: M23 rewrites the poll of A1.
- The check of M3 is written with M23's rules in it: a poll or a switching primitive is a call with a landing.
- What must hold when that roadmap ends was agreed with it on 2026-12-26: the four bits of the header (D15), scans that
  ask `obj_scanned_fields`, the effect of a switch stated in one table (D3), and nothing new built on the stack VM
  (D20). It has seen A1 and A2 on its own tree; their fixes stay here, and A1's program becomes a test of its M23.

**The strongest argument against.** The first gains for a program (M5 needs nothing of the other roadmap) wait too. M1,
M2 and M5 could land earlier if that roadmap takes longer than expected.

**How it came out** (at the base). That roadmap is merged, its M23 as well. It left what was agreed: the header's four
high bits of the first byte are zero in every object and kept for D15 (`runtime/value.h:376-381`), scans ask
`obj_scanned_fields` (`runtime/value.h:570`), and a primitive that may switch has the effect `Switches` in
`src/isa/prims.sml`. It mended A1, with a test. It put more into the files of M6 to M10: landings at polls and at
switching primitives, a log that every store into an old object asks for, code made for fibers and code that is not.
`AGENTS.md` has its rules (*Fibers*, *Several workers*), and every milestone here keeps them.

Holds for the whole roadmap.

### D28. Defects of master

**Question.** What happens to faults of the compiler and the runtime that were found on the way?

- **A. Small: each is listed with a planned fix and a regression test; those that give wrong results, crash or lose
  something silently are the first milestone.**
- **B. None: they are reported and left to their own changes.**

**Decided (the owner, 2026-12-26):** A, for every fault that is found on master, unless the owner decides otherwise for
one. The fix of the segmentation fault (*Defects*, A1) lands here too and not ahead of the roadmap.

Lands in M1, and where *Defects of master* names a later milestone.

### D29. Functions without native code

**Question.** A function that the back end cannot make stays bytecode, and the JIT or the interpreter runs it, without a
word (`docs/native.md`, *Another engine*). Is that how a native program should be?

**Decided (the owner, 2027-01-01):** no. In a native program the JIT is for code that is loaded while the program runs.
It is no fallback for what the native code generator cannot handle. This held for `rune` and SML alone at first. On
2027-01-02 the owner added suspensions, which are Haskell's: so it holds for the programs of `rhc` too, where nothing
else was refused (below, i). What is left to other roadmaps is the support layers of Prolog, Scheme and Common Lisp,
which are linked as bytecode and never reach the back end (N10).

**What falls back today,** at the base [counted; `results/F1`]. `--count` and `--jit-stats` of a native run say what was
interpreted and what the JIT compiled; `RUNE_NATIVE_STATS=2` says what the back end refused.

| | What | Cause | Seen in |
|---|---|---|---|
| a | a loop, or a jump, that passes more values in registers than there are | a jump's item wants all its temporaries in registers at once (`lib/native/backend/alloc.sml:582` at the base) | 85 functions in 74 of the libraries' 284 programs; in 62 of these it is one loop of `lib/tensor` (`TensorInternal.loop`). One program of `tests/lang` (`rt.int64_homes`), one of `tests/fibers` (`numbers`) |
| b | a function with more than 4,000 slots, above all the top level of a large program | the word that tells the collector where a frame ends has 12 bits for it (`syncTopBits`), and slots are never shared | the top level of 14 of the libraries' programs |
| c | a closure given more arguments than it takes | the runtime makes `<apply K R>` and `<apply return>` as bytecode when it loads the program (`runtime/register/isa_regs.c:1262`) | 4 programs of `tests/lang`, 124,440 instructions in one; knuth-bendix and model-elimination of MLton's |
| d | the first step of every fiber | `<fiber start>`, made in the same way | 480,004 instructions in `tests/fibers/born.sml`, two for each fiber, and a change of engine for each |
| e | a callback from C | it runs in the plain interpreter by design (`docs/ffi/callbacks.md`) | 4 programs of `tests/lang`; 7.5 million instructions in `tests/fibers/callbacks.sml` |
| f | what runs after an uncaught exception | entered as a callback is (`vm_last_words`, `runtime/callback.c:47`) | 1 program of `tests/lang` |
| g | units from a store | `rune --units --native` is refused, and a link has no native code of a unit (`src/driver/main.sml:2022`) | by reading |
| h | an image read at the start (`--restore`), even of the program itself, if its code returns results in registers | `runtime/register/jit/aot.c:584` | by reading |
| i | a function that makes, forces, claims or updates a suspension | the back end has no code for the five primitives `thunk_*` (`lib/native/backend/select.sml:1949` at the base) | Haskell: 3,150 of the 3,660 functions of ten programs of `tests/hs`, and no function there for another reason (`results/F2`, 2027-01-02); in SML only tests that name the primitives, `tests/aot/deepapply.sml` and 24 of `tests/fibers` |

**In all:** of the 284 programs that the libraries' examples and tests build at `-O1`, 79 have a function without native
code, 99 functions of 745,796 [counted]. MLton's 48 programs, the 17 of `tests/perf` and the compiler (12,740
functions at `-O1`, 11,517 at `-O2`) have none that the back end refuses; nor does `tests/lang` at `-O0`, and at `-O1`
to `-O3` it has one.

**What stays with the JIT or the interpreter,** since it is not the native program's own code: units and images of
other programs that a running program loads (until M15 for units that bring native code), what is typed into the REPL
(until M15), and a program under Rune's debugger.

- **A. Medium: every cause is mended, and then a refusal is an error of the compile.** Nothing can come back unseen.
  **Taken.**
- **B. Small: the causes are mended, and refusals are counted by a test.** What M1 planned before. A program that no
  test has goes on falling back without a word.
- **C. Small: a refusal becomes an error at once, and the causes are mended as they are met.** Large programs would stop
  compiling natively on the first day.

**How each is mended.**
- *a:* the values that a jump moves may be in their slots, on both sides. What holds for words has to hold for raw reals
  and 64-bit numbers. Then no item's count of temporaries depends on the program, and the largest of any item is held
  against the machine's registers by a test.
- *b:* a frame of any size. Past 4,000 slots a sync writes the frame's end and the function in two words, and AArch64
  makes a far slot's address in a scratch register. Sharing slots (M8) makes such frames rare; it does not replace this.
- *c, d:* the compiler puts these functions into the program itself, as `Low`, under the names that the runtime looks
  for. The loader makes only those that it does not find (`vm_isa_after_load`), which is already so for images.
- *e, f:* the callback's loop enters a function's native code where it has some. It still compiles nothing and takes no
  code back. *No engine calls another* (`AGENTS.md`) stays true of the JIT: a callback is a new delimiter on C's stack
  as it is now.
- *g, h:* in M14, with the store's native code and with the frames of images.
- *i:* the five primitives get native code. The JIT has all of them in line, over the macro-assembler from which the back
  end's sequences are generated, so what they do to an object is written once already. New is the force, which is a test
  and, where the suspension has not run yet, a call of other native code. In the median of 26 programs of nofib 49
  suspensions are made for 121 forces (`docs/performance.md`, *The Haskell base*): three in five find a value at least.
- *The rest* of the back end's refusals are read one by one. Each is either mended too, or cannot happen and becomes an
  internal error that names itself.

**Judged.** *SML '97 first:* the kernel of matrix products and the top level of every large program are what falls back
now. *Speed:* a loop of (a) runs at tier 2, where native code takes 0.7 of the instructions [inferred, from E12];
d and c cost a change of engine at each entry. *Compile time:* nothing for a program with none of these; c and d add a
few small functions. *Correctness:* one engine fewer in a native run, so fewer pairs to test. *The future:* an
executable without the JIT in it becomes possible, which nobody asks for yet.

**The strongest argument against A.** A fault in the back end that today costs speed will stop a compile. That is the
point, and random programs (M4) and the libraries' programs are there to find it first. Until M20 is complete the
refusal stays a fallback.

**What would reopen it.** A machine on which some function cannot be made at all.

Lands in M20, and g and h in M14.

**Changed since:** (i) was left to N10 until 2027-01-02.

## Milestones

Each milestone lands by itself with `make check` green, follows the owner's process (focused tests by the agent that
builds it, one `make check` for a batch, the campaign once at the close), and runs on x86-64 under Linux and Windows and
on AArch64 before it is done (D13). Figures of gain are over MLton's 49 programs at `-O2` (48 where they are E7's, which
left out `zern`) unless another set is named. A milestone that misses its *Done when* by more than half stops and is put
to the owner.

**What every milestone owes** (`AGENTS.md`), beside its own list: `make plans` after a new file; a new pass through
`Pass.stage`, with a test in `tests/ir` and its representation in `docs/ir.md`; `make isa`, `make templates` or
`make codecs` where a description changed; a row in `tests/runner/cacheflags.sml` for each switch or variable that the
compiler reads; `docs/native.md` or `runtime/register/README.md` where they say how it works; and, for what it changes
in `lib/compiler` or `lib/native`, a build with MLton and one with Poly/ML before it is done, since both have to build
the back end and an `int` of 31 bits has to do. Each milestone that adds a rule plants a fault in it, as a mutant, with
a program that shows it.

Paths that begin with `results/` are under `~/.cache/claude-rune-drafts/native-codegen/`. *The base* of a threshold is
master `15237642c4`, on which M1 begins, measured again there. M20 came last and keeps its number; it is among the
first.

| # | Title | After | Gain expected | Size, lines [estimate] |
|---|---|---|---|---|
| M1 | Defects of master | at once | right results | 500 |
| M20 | Native code for all of a native program | at once; its *b* beside M2 | nothing falls back: loops of (a) 0.7 of tier 2 [inferred] | 1,600 |
| M2 | The back end's compile time | at once | -11% of a native compile | 900 |
| M3 | The allocation's check, and planted faults | M1, M20 | none: a check | 600 |
| M4 | An interpreter of `Low`, and random programs | M1 | none: a check | 1,100, and 900 generated |
| M5 | Datatype facts at tests | at once | 2 points; the compiler 2.7 at `-O1` | 120 |
| M6 | Selection by rules | M2, M3 | 6 to 7 points | 1,300 |
| M7 | Layout | M6 | 3 points | 400 |
| M8 | The register allocator | M3; `rax` after M6 | 4 points | 1,700, less 600 |
| M9 | Checks removed on `Low` | M4; its tuning after M11 | loop programs 4.5% at `-O1`, 17% at `-O2`; others none | 720 |
| M10 | Calls | M8 | 2 points; calls 2.7 | 400 |
| M11 | Raw arguments and results | M10 | 2 points; 10 to 19% on six programs that compute with reals | 450 |
| M12 | Raw fields | M11, M16 | with M11 a quarter of the cycles of five such programs; beyond it 7 to 24% on the three timed | 1,200 |
| M13 | `Low` opened, at `-O2` | M4, M6 to M8, M9's steps | 3 points; loops 6 | 1,500 |
| M14 | Native units and a native REPL | M8, M20 | a session's work in 0.7 of the time, its start no slower | 900 |
| M15 | Native code into a running program | M14 | units linked at run time 0.8 of tier 2 on the same units | 700 |
| M16 | The stack bytecode goes | M4; before M12 | 4,540 lines less; 12% of `make check` | less 4,500 |
| M17 | The reader of LLVM's IR | M13 | a yardstick | 1,100 |
| M18 | `Low` opened at `-O1`; what it replaces deleted | M13 | 3 points at `-O1`; 600 lines less | |
| M19 | Close | all | | |

The gains do not add up exactly: E7's table (*The experiments*) has M5 to M8 and M13 measured together, 0.818 and 0.787.

### M1. Defects of master (D28; about 500 lines with their tests [estimate]; at once)

* **What:** every line of groups A, B and D of *Defects of master*, and the causes of C8 to C10. In this order, each
  with a test that fails before its fix:
  1. **A1** is mended at the base, by `concurrent-runtime` (`4a8b86fd29`, `tests/aot/maskedpoll.sml`), and A4 is gone:
     nothing to do but to keep the reproducer of A4 as a test. Random programs with a waiting interrupt come in M4.
  2. **A2,** callbacks from C in debug mode: the callback's own loop has to go on when the debugger's bit makes a poll
     return. At the base the program ends there with a fatal error, where it went on with a wrong result before. Two
     ways to try: the callback's loop serves the bit itself, or it is masked while a callback runs and the debugger
     stops behind it. The first is wanted, since a breakpoint in a callback then works.
  3. **A3 and A5** are M20's: the first is one of its causes, and the second cannot happen once no function is refused.
  4. **A6 to A8,** and the count by which M20 is judged: a test that holds the functions refused, by program, to a list
     that may only get shorter.
  5. **B1 to B5:** the tests that do not say what they run, conversions out of 64-bit numbers, what `RegVerify` asks of
     a register, and the kinds that `Low` gives to parts of open datatypes.
  6. **D,** the documents and comments, in one commit.
  7. **C11 to C13,** three small changes of libraries that need nothing of the compiler: `Int.abs`, `Real.isNan` and
     `Real.isFinite` in SML (0.88 of the cycles of six numeric workloads), the kernel of `lib/tensor` two rows at a time
     (0.70 of its benchmark's), and the hook that `lib/fft/stft.sml` never asks.
* **And one look:** whether the writer of images has room for a raw word. The four bits are free (D27). It has: the
  kind's byte written whole, a third rule in `put_object`, checks in `get_heap`, and a new number of the format.
* **What does not land:** the rest of what is slow and not wrong (group C goes to the milestone that it names).
* **Starts from:** `results/E6/tests/alias.sml`; `results/E11/patches/`; the reproducers that *Defects of
  master* names.
* **Rests on:** D28, D15.
* **Done when:** each reproducer is a test of the tree and passes on every engine and machine it applies to; the count
  of refused functions is held; `make check-docs` is green.
* **Touches:** `lib/native/backend/items.sml`; `runtime/debug.c`,
  `runtime/callback.c`, `runtime/register/interp.c`; `lib/compiler/driver/storepolicy.sml`,
  `lib/compiler/util/literal.sml`; `lib/compiler/backend/lower.sml`, `lowlint.sml`, `regverify.sml`;
  `lib/basis/int.sml`, `real.sml`, `lib/tensor/tensor_storage.sml`, `lib/fft/stft.sml`; `Makefile`,
  `tests/runner/oracles.sml`, `tests/opt/prims.sml`; `docs/`.

### M20. Native code for all of a native program (D29; about 1,600 lines [estimate]; at once, its step 2 beside M2)

* **What:** in this order; each step takes its programs off the list of M1 that says what is refused or interpreted.
  1. **Moves of any number of values** (D29 a): in a jump, a jump back and a call of the function itself, sources and
     targets may be slots, of words and of raw values alike, and the order of the moves is worked out over registers and
     slots together. Then each kind of item says how many temporaries it wants at most, and a test holds that against
     the machine's registers.
  2. **Frames of any size** (D29 b), on x86-64 and on AArch64: the sync in two words past 4,000 slots, far slots, the
     room that such a function claims at its entry, the collector's sets of live slots past the 64th, and the
     verifier's own limit.
  3. **The functions that the runtime makes** (D29 c, d): `<apply K R>`, `<apply return>` and `<fiber start>` made by
     the compiler as `Low`, in the program, for the arities that it has, and compiled as any others. A unit that is
     loaded later and needs more of them gets them as now.
  4. **Callbacks from C, and what runs after an uncaught exception** (D29 e, f): the callback's loop enters native code.
     What a callback may not do stays as it is: no compiling, no code taken back, no wait.
  5. **Suspensions** (D29 i): native code for the five primitives, on x86-64 and AArch64.
     - *Made:* the fresh closure becomes a suspension by its header; one that captures nothing is copied first.
     - *Forced:* an immediate, or an object that is no suspension, is the value; an updated one holds it; a selector asks
       C and is tested again; any other is called as a closure is, returns to a landing, and gives its result.
     - *Claimed and updated:* the code of a suspension writes the header of its own closure, and its value through the
       barrier. Where fibers own suspensions, where somebody waits for one and while a cycle marks, C does it as in tier
       2. Code made for fibers takes the claim that holds among several workers.
     - *A raise* out of a suspension's code leaves it as in the other engines. Where suspensions run again (lazy ML's,
       `Program.reruns`) what a fiber holds as it leaves stays the C's.
     Every sequence comes out of `masm.c` (`make templates`), none is written in the back end.
  6. **What is left of the refusals,** each of the back end's places read: mended, or an internal error.
  7. **A refusal ends the compile,** with the function's name and the reason, whatever the front end.
  8. **The test:** a native run interprets nothing and compiles nothing, over the programs that *Testing* names.
* **What does not land:** the support layers of `rprolog`, `rscheme` and `rlisp` (N10); units from a store and images
  (M14); code for what is typed (M15); a VM without the JIT.
* **Variants to build and tune:** for (a) slots as operands of the jump's item, or the values past the registers moved
  by items of their own before it: by the instructions of the loops that fall back, and on a tie the first. For (b) two
  words always, or past the limit alone: the second unless the first costs under 0.1% on MLton's programs. For a
  force: what lives across it in its slot from its definition on, as at any call; or in registers on the quick way, and
  written to the slots and read back around the call alone. By the instructions of `tests/hs/perf` and of the 26
  programs of nofib that `docs/performance.md` counts (*The Haskell base*). The second is expected to win, since most
  forces find a value.
* **Starts from:** `results/F1` (the programs and the two scripts that count); `results/E9/patches/e9-own.patch`, six
  lines for E7's allocator and words alone, as a model; `results/E9/tests/many64.sml`, `manyreal.sml`,
  `results/E11/tests/micro.sml`.
* **Rests on:** D29.
* **Done when:** no function of SML is refused at `-O0` to `-O3` in `tests/lang`, `tests/fibers`, `tests/perf`, MLton's
  programs, the compiler, and the tests and examples of every library, on x86-64 and AArch64, nor one of Haskell in
  `tests/hs`; native runs of them interpret no instruction and compile no function, but for the list; MLton's programs
  and the compiler take no more instructions than at the base, and a program without suspensions has the same code as
  before step 5; no program of `tests/hs/perf` or of nofib's 26 takes more instructions natively than in tier 2; the
  suspensions of `tests/fibers` hold natively with several workers, under every collector's stress and under
  ThreadSanitizer; a mutant puts one refusal back and the test sees it.
* **Touches:** `lib/native/backend/alloc.sml`, `select.sml`, `emit.sml`, `native.sml`, `verify.sml`, `x64_machine.sml`,
  `a64_machine.sml`, the generated `lib/native/native_sequences*.sml`; `lib/compiler/backend/lower.sml`,
  `lib/compiler/driver/midpipeline.sml`; `runtime/callback.c`, `runtime/register/interp.c`, `isa_regs.c`, `jit/aot.c`,
  `jit/masm.c`; `docs/native.md`, `docs/ir.md`, `docs/rhc.md`, `docs/ffi/callbacks.md`, `AGENTS.md`;
  `tests/runner/oracles.sml`, `tests/concurrency/mutants.tsv`.

### M2. The back end's compile time (D25, D19; about 900 lines changed [estimate]; at once)

* **What:**
  - **E4's ten patches,** in their order, the sixth to the eighth only together: source places as numbers, one
    environment for a function, encoders that write directly, flat buffers used again, arrays for labels, liveness as
    rows of bits, the order shared, rows walked by their set bits, the sync sequence as a template with holes, order by
    buckets.
  - **Three small ones beside them:** `Int.toString` without `snprintf` (`runtime/prims.c:244-255`, `:400-406`), the
    bytecode's fingerprint a word at a time (`lib/native/native_image.sml:17-21` with `runtime/register/jit/aot.c:262`),
    and the cause of `-O0`'s stage costing more than `-O1`'s (E4).
  - **The JIT's own compile time** (D19): one label for a block and not for a byte, and room asked for once for each
    instruction, with AArch64's encoder given the same.
  - **The second budget of D25** as a test: machine instructions of the native compiler compiling itself.
* **What does not land:** anything that changes what code is made, but the order of ties in the allocator, from the
  tenth.
* **Variants to build and tune:** the flat buffers kept for a function or for a program; by machine instructions, and on
  a tie for a function.
* **What lasts:** the five that concern emission and labels. Those of the allocator go when M8 rewrites it; they are
  taken all the same, since they are written and M8 comes late.
* **Starts from:** `results/E4/patches/`, `results/E12/patches/tier2-compile-time.patch`.
* **Rests on:** D19, D25.
* **Done when:** the first nine leave every byte of the compiler's native code as it was; the native stage at most 6,000
  VM instructions an operation and 0.72 of its machine instructions; a whole native compile at most 0.90 of the base's;
  tiers 1 and 2 compile in 0.82 of theirs, to the same code; `make test-register-jit`.
* **Touches:** `lib/native/backend/*.sml`, `lib/x64`, `lib/native/native_asm*.sml`, `lib/native/native_image.sml`,
  `runtime/prims.c`, `runtime/register/jit/compile.c`, `x64.c`, `a64.c`.

### M3. The allocation's check, and planted faults (D11, D26; about 600 lines [estimate]; after M1)

* **What:**
  - **The check of E7** (new: `lib/native/backend/check.sml`, 306 lines) in place of today's: a set of values for each
    place in place of one; nothing taken on trust at a handler's entry; after every item each value that is still to be
    read is in some register or slot; a result that must be made apart from its operands is so.
  - **It passes today's allocator** on `tests/lang`, MLton's programs, the libraries and the compiler, on each machine.
  - **Faults as mutants** of the runner: E7's 4, 8 and 13, and those of the others that today's allocator can have (2,
    3, 6, 7, 10, 11, 12), planted in `alloc.sml`; the rest come with M8. Each that can make a program wrong has a
    program that shows it.
  - **The verifier of the code** asks that a slow path keeps the registers that its record names (fault 13, which E7's
    check passes).
  - **The table of what an item does to scratch registers held to the code:** the assembler notes which registers an
    item wrote, and at lint level 2 that is compared with the table.
  - **A page in `docs/native.md`** that states the rules, for whoever changes frames next (D27).
* **What does not land:** any change of the allocator.
* **Starts from:** `check.sml` in `results/E7/patches/e7-over-p10.patch`; `results/E7/scripts/scratch.py`, which did
  from outside what the assembler is to do.
* **Rests on:** D11, D26, D27.
* **Done when:** every mutant that makes a program wrong is refused, fault 13 (a register that a slow path does not
  keep) among them; no function of the sets above is refused; at `--lint=1` a compile takes no more instructions than
  before.
* **Touches:** `lib/native/backend/check.sml`, `alloc.sml`, `verify.sml`, `emit.sml`, `lib/native/native_asm*.sml`,
  `tests/runner/`.

### M4. An interpreter of `Low`, and random programs (D21, D26; about 1,100 lines, and 900 generated [estimate]; after M1)

* **What:**
  1. **The generator,** on `lib/test/property`: typed SML with arrays, vectors, strings, refs, datatypes, exceptions,
     reals and 64-bit numbers, with numbers at the edges. Every program ends, prints what it computes and leaves its
     state printed. `Check.replay` gets a bound on its runs and a sentence on where a seed starts.
  2. **The harness in the runner:** a seed and a level; native code against the bytecode of `-O0`. Where they differ
     whole functions are cut first, then the library's shrinking goes on, and what is left is kept. Every fourth program
     has an interrupt that waits behind the mask. A function that native code refuses is a failure. Twenty fixed seeds
     in the level milestone, seeds of the day at night.
  3. **The interpreter,** on today's `Low`, as a mode of the compiler for tests in a file of its own that needs Rune (it
     uses the 63-bit `int`, so the host builds leave it out). Most primitives call the C by their types, from
     `src/isa/prims.sml`. Its forms for the opened dialect come with M13.
  4. **`tests/lang` interpreted** at `-O2`, with a list of what it cannot run and why.
  5. **The table of what ends knowledge of memory** (D3), which it reads as the passes do.
  6. **A rule of `LowLint`:** no idle operation is left that nothing reads. It is the one thing that the stack VM alone
     showed (E13).
  7. **Mutants** of today's passes on `Low`; those of the opened dialect come with M13.
  8. **The other references of D21:** expected output for every build of `levels`, the registers at `-O0`, allocation
     compared, a register VM whose fast primitives decline, `bin/runevm-sml` in `make check`.
* **What does not land:** a reader of `Low` from text; random `Low`; z3.
* **Starts from:** `results/E14/src/`, `results/E14/scripts/rand14.py`, `cut14.py`,
  `results/E14/patches/e14-only.patch`; for step 8 `results/E13/`.
* **Rests on:** D3, D20, D21, D26.
* **Done when:** the interpreter prints what is expected for all of `tests/lang` but the listed (38 of 434 in the
  prototype) and for `tests/opt/prims.sml`; each mutant that changes a program's code is seen by one of the two; four
  hours of random programs find nothing that is not in *Defects of master*; at night the last release's program on its
  own VM interprets the same set; all of it takes at most 600 s of CPU in `make check`.
* **Touches:** new `lib/native/backend/interp*.sml`, `lib/native/backend/native.sml`, `lib/test/property/check.sml`, a
  new `tests/random/`, `tests/runner/oracles.sml`, `docs/testing.md`, `docs/ir.md`.

### M5. Datatype facts at tests (D7; about 120 lines [estimate]; at once)

* **What:** the test of a constructor and the switch over constructors carry which of them are constants; the selector
  drops the test for a pointer where the type answers it; the lint compares the fact with the datatype's table; the
  verifier of code learns that a match may tell its constants apart outside its table.
* **What does not land:** types on other values of `Low`.
* **Starts from:** `results/E2/iftag-fact.patch`, and the change named `tag` in `results/E8/patches/step5.patch`, which
  has the switch too.
* **Rests on:** D7.
* **Done when:** at least 1.5 points on the MLton set and 2 on the compiler (2.2 and 2.7 were counted on top of M6 to
  M8's prototypes; alone it was measured on twelve programs); no program worse; rhc's, rprolog's, rscheme's and rlisp's
  suites green, since they make their own datatypes; `--lint=2` passes fxp and the compiler.
* **Touches:** `lib/compiler/backend/low.sml`, `lower.sml`, `lowlint.sml`, `lib/native/backend/select.sml`,
  `verify.sml`.

### M6. Selection by rules (D9; about 1,300 lines [estimate]; after M2 and M3)

* **What,** each step a commit that lands alone:
  1. **Items that say what they are:** an operation code with a table of its marks (which operands may be a number, a
     field or a slot; which may be exchanged; what it does to scratch registers, flags, the frame and memory) in place
     of names compared as strings.
  2. **The rules' text and its generator,** with today's patterns moved to it and the same code made. The SML that it
     makes is committed, and a check like `make check-codecs` refuses it when it is stale, so that MLton and Poly/ML
     build without the generator. The block that nothing reaches after a tail call goes, and the raw slots' base is
     loaded once (C7).
  3. `seq` with `facts`; `fold`; `frame`; `table` and `range`; `slot`; `bits`; the operands of a sum exchanged where the
     allocator wishes it (`commute`).
  4. **Each rule stated for z3** where it can be (D26).
* **What does not land:** E8's own treatment of copies (`via`, `home`, `join`), which M8 makes needless; two moves of a
  slot in one instruction (`pair`) on x86-64; jumps threaded through blocks (`thread`).
* **Variants to build and tune:** `pair` on AArch64 (`ldp`, `stp`): by code size, and on a tie not. How far `fold` lets
  a load wait: within its block, or down the dominators; by instructions, and on a tie its block.
* **Starts from:** `results/E8/patches/step5.patch`, `step6.patch`, `results/E8/patterns/`.
* **Rests on:** D9, D4.
* **Done when:** 0.94 or better on the MLton set for this milestone alone, and 0.92 on `tests/perf`, where 0.90 was
  counted with layout in; `-O0`'s native stage at most as dear as `-O1`'s (*Defects of master*, C4); no program worse by
  over 0.5%; selection at most 700 VM instructions an operation more; the debugger finds a frame's base from what the
  back end tells it, not from the code (`lib/native/native_object.sml:68-73`).
* **Touches:** `lib/native/backend/select.sml`, `items.sml`, `emit.sml`, `*_machine.sml`, a rules' text and its
  generator, the build files; `runtime/register/jit/masm.c` for the smaller pieces (D4).

### M7. Layout (D10; about 400 lines [estimate]; after M6)

* **What:** one pass over the items: the rare way of a test put behind the function (E8's `rare`), then small blocks
  copied in place of a jump (`dup`) with the order of blocks (`order`).
* **What does not land:** a scheduler; Ext-TSP; jumps threaded.
* **Variants to build and tune:** how large a block `dup` copies: by instructions at no more than 2% of code, and on a
  tie the smaller.
* **Starts from:** `results/E8/patches/step5.patch`.
* **Rests on:** D10.
* **Done when:** 2.5 points or more on the MLton set; code at most 2% larger; at most 550 VM instructions an operation;
  traces, the native debugger's lines and unwinding right for code that lies behind its function.
* **Touches:** `lib/native/backend/emit.sml`, `items.sml`, a new `layout.sml`, `lib/native/native_object.sml`.

### M8. The register allocator (D11; about 1,700 new lines and 600 deleted [estimate]; after M3, its last part after M6)

* **What:**
  1. **E7's allocator with all its parts but `rax`,** today's kept behind a switch until step 3. The spilled parameter's
     second slot and the move after an allocation go (C7).
  2. **`rax` given out,** once M6's items leave it alone, with M3's comparison of the table and the code. E8's own
     treatment of copies is not taken over.
  3. **Today's scan and its rewriting deleted,** after a week of nights with random programs has compared the two. E7's
     other faults join M3's mutants.
  4. **An option of the tests** that hands out `rax` first and few registers for reals, so that a wrong table makes a
     wrong program (E14).
* **What does not land:** a second allocator for any level; a scan over SSA form.
* **Variants to build and tune:** the weight of a loop's depth in the guess of a block's count: E3's, or Mid's knowledge
  of loops; by instructions on the MLton set, on a tie E3's.
* **Starts from:** `results/E7/patches/e7-over-p10.patch`, `e7-rax-over-e8.patch`.
* **Rests on:** D11, D27.
* **Done when:** part 1 gains 3% or more at `-O2` over the same compiler with today's allocator (3.4% after M6 and M7 in
  the prototypes, 4.6% before them), the compiler 1.8%, and no program loses over 0.5%; part 2 1% or more beyond; the
  native stage no dearer than before; at most 1,100 VM instructions an item over the problem with every operation
  spelled out (`results/E7/patches/e7-expand.patch`); `tests/lang` and the compiler compiled with the check on, on each
  machine; every mutant of M3 still refused; loops with thirty raw variables compile.
* **Touches:** `lib/native/backend/regalloc.sml` (new), `alloc.sml`, `items.sml`, `emit.sml`, `native.sml`, `check.sml`.

### M9. Checks removed on `Low` (D6; about 720 lines [estimate]; after M4; its tuning after M11)

* **What,** each a step that lands alone:
  1. **Intervals from the tests that dominate,** in the numbering walk, with one relation of a counter to a length; from
     `-O1`; 270 lines.
  2. **What every known caller passes,** at `-O2`.
  3. **Loops cloned** on conditions tested once before them, at `-O2`, a larger bound at `-O3`; then dead code. A proof
     is a token that the lint holds against the tests it names.
  4. **The inliner's limits chosen again** (below), with M10 and M11 in.

  The prototype's bounds are `int`s of up to 2^61; MLton's have 32 bits and Rune's are to have 31, so here they are kept
  in the width of the language's `int` or not at all.
* **What does not land:** a pass that combines or hoists checks; anything that could raise earlier than the program
  says; a clone that takes a function over 64 registers of the bytecode, beyond which tier 2 keeps none of them in a
  register of the machine (`runtime/register/jit/compile.c:679-680`): the kernel of `lib/tensor`, cloned, ran 5.8 times
  as many instructions there (E11).
* **Variants to build and tune, as one set** (the owner's rule on passes): `--inline-size` with checks removed, since
  `Array2` in line and then without its checks halves matrix-multiply and size 40 costs md5 half its allocation again;
  by the MLton set and `tests/perf` together, and on a tie today's size. The cause of md5's allocation is found first
  (*Defects*, C8). It waits for M10 and M11, since calls that go take their conversions along there: 24 gave 2.6% on the
  MLton set for 15% more code and 32 gave 3.3% for 17% (E16), with seven programs worse at either, `hamlet` by 5 to 6%,
  `count-graphs` and `vliw` by 3%, and the compiler 28% dearer to compile. Without M10 and M11 nine are worse,
  `raytrace` by 7%. So a plain larger limit is not wanted: a rule that lets a function grow where the copy makes
  conversions or tests go. Why those programs lose is found first.
* **Starts from:** `results/E5/e5-checks.patch`, without its step `combine`, which made 145 instructions of a butterfly
  of 56 (E11).
* **Rests on:** D6, D21.
* **Done when:** 4% or more on E5's 17 loop programs at `-O1`, where step 1 runs alone, and 15% at `-O2` (17.4 were
  counted with `combine`, which is dropped); step 4 gives 2% more on the MLton set, or today's limits stay; no program
  worse by over 0.5%, natively or at tier 2, which E5 did not measure, `lib/tensor`'s and `lib/nn`'s benchmarks among
  them; at most 250 VM instructions an operation at `-O1`; a bound that is wrong by one, planted, is seen; the
  interpreter of M4 agrees over random programs with arrays whose tests are at the edge.
* **Touches:** `lib/compiler/backend/gvn.sml`, new `bounds.sml` and `checks.sml`, `lowlint.sml`, `src/isa/prims.sml` (a
  copy without its check of each of 18 primitives, until M13), `lib/native/backend/select.sml`, `runtime/prims.c` and
  the tables that `make isa` writes, `docs/bytecode.md`, `docs/ir.md`.

### M10. Calls (D12; about 400 lines [estimate]; after M8)

* **What,** each step for itself:
  1. **The check of the rooms,** from the finished code: a test in every cycle of known calls, and no chain between two
     tests deeper than the room above the limit. It passes today's code, where every function tests.
  2. **One test for a function and what it calls;** the test moved to where all calls lie behind it.
  3. **Closure calls:** one test in place of two; up to six arguments in registers through a second table of entries,
     with a stub for a function that is interpreted.
  4. **Objects counted with the allocation's own addition,** if that can be had (C6: 0.8% of the MLton set, 1.0% of the
     compiler); if not, the reason is written down.
  5. **The room a function needs, in its record** in the image, for units that are linked later.
* **What it costs:** 0.5% of a whole compile at `-O2` and 0.6% at `-O1` (E16), so it runs at every level.
* **What does not land:** another frame; registers kept over calls; `call` and `ret`; the return word made in one
  instruction (it needs addresses of 31 bits, a follow-on for executables at a fixed place).
* **Variants to build and tune:** how much of the 256 slots above the limit a covered chain may use: 96, 128, 160, 192,
  by the tests left on the MLton set, and on a tie the smaller, since fibers' stacks pay for the room.
* **Starts from:** `results/E16/patches/e16-r1.patch` (its switches `cover`, `sink` and `entry` are step 2, `regs`
  step 3).
* **Rests on:** D12, D27.
* **Done when:** 1.8% fewer instructions on the MLton set and 2.4% on its calls, over M8's compiler; no program worse by
  over 0.2%; deep recursion through each kind of call, on a stack of the least size and with it growing, prints what the
  interpreter prints; a planted fault (a covered cycle without a test) refused by the check; a program with interpreted
  functions among native ones right.
* **Touches:** `lib/native/backend/select.sml`, `emit.sml`, `native.sml`, a new `rooms.sml`;
  `runtime/register/jit/aot.c`, `runtime/vm.h`, `runtime/native/native_offsets.h`; `docs/native.md`.

### M11. Real arguments and results of known calls (D14; about 450 lines [estimate]; after M10)

* **What:** a real result goes in an xmm register as raw bits where every return gives a real: the type decides, and no
  walk over the callers is wanted (E16: the same instructions to 2 in 10,000). A real argument does where the callee
  reads its bits or passes it to one that does, found by one walk with callees first, inside the walk that places
  results today. In a program without a real parameter nothing runs. Then, as a step of its own, a real of the top level
  is kept as raw bits in its global (D16).
* **What does not land:** `Word64` arguments, until a program is named that gains; anything over the edge of a unit.
* **Variants to build and tune:** arguments of functions that call one another in a circle: left as words, or found by
  going round again; by the MLton set, and under 0.1 points the first.
* **Starts from:** `results/E16/patches/e16-r1.patch` (its switches `raw`, arguments, and `res`, results;
  `rawcalls.sml`).
* **Rests on:** D14, D16.
* **Done when:** 1.7% fewer instructions on the MLton set over M10's compiler, with raytrace at 15% fewer or better and
  tsp at 11%; no program worse by over 0.2%; a real argument that is nowhere read as bits stays a word; `mandelbrot`,
  which decodes a global real in its loop, 10% fewer; a planted fault (an argument sent raw to a callee that wants a
  word) seen; at most 1% more for a whole compile, where the prototype took 4.1% for a walk of its own; cycles stated
  for five programs.
* **Touches:** `lib/native/backend/select.sml`, `emit.sml`, `native.sml`, `lib/compiler/backend/lower.sml`;
  `runtime/register/jit/aot.c`.

### M12. Raw fields (D14 to D16; about 1,200 lines [estimate]; after M11 and M16)

* **What,** each step a possible last one:
  1. **The runtime first:** the count of raw fields in the high four bits of the first byte, written at allocation;
     every walk over an object's fields asks `obj_scanned_fields`; the 14 readers in C of `results/E10/readers.txt`
     mended, relocation of chunks and the image's writer among them; the other 23, in the instruction sets, the JIT and
     the back end, come with step 3. `Runtime.share` hashes and compares raw words as bits (today it looks at scanned
     fields alone, `runtime/gc/share.c:60`, `:69`), and the writer of images has its three cases (D15). No program has a
     raw field yet. The build with `RUNE_GC_BITS` moved to `pad` or gone, as `concurrent-runtime` left it (D15).
  2. **Two tests that must exist before the first raw field:** `Runtime.share` over objects that have some, and equality
     at `-O0`; no verifier of the heap sees a miss in either.
  3. **Constructors declared with reals,** laid out with raw fields last, at every level: allocation, field reads and
     patterns in the bytecode's one instruction set, the interpreter, the JIT and native code; functors' layouts; codecs
     of units; images.
  4. **Tuples and records,** with the test in readers at a polymorphic type.
* **What does not land:** raw 64-bit fields; flat arrays at a type variable (D16); unboxed records in others.
* **Variants to build and tune:** the least number of reals for which a tuple is laid out raw (1, 2 or 3): by cycles of
  the five programs of E10 and the compiler, and on a tie the larger.
* **Starts from:** `results/E10/patches/raw-fields.patch`.
* **Rests on:** D14 to D16, D20, D22.
* **Done when:** step 1 costs the compiler at most 0.4% of its instructions and other programs nothing that can be
  counted; step 3 takes 15% off the cycles of ray and 10% off tsp's, over M11's compiler; step 4 loses on no program by
  over 1%, and is taken out again if it does; `--gc-verify`, `make test-heap`, `make test-portability` and images
  between machines green; the instruction names a field by its kind and place, never by an offset in bytes (E13), so
  that a 32-bit VM can lay it out.
* **Touches:** `runtime/value.h`, `runtime/gc/*`, `runtime/image.c`, `runtime/register/jit/masm.c`, `src/isa/regs.sml`,
  `lib/compiler/core/translate.sml`, `lib/compiler/backend/*`, `lib/native/backend/*`, `tools/codecs/compiler.sml`,
  `lib/compiler/driver/unitbasis.sml` (its oracle of fingerprints), `docs/bytecode.md`, `runtime/register/README.md`.

### M13. `Low` opened, at `-O2` (D1 to D5, D24; about 1,500 lines [estimate]; after M4, M6 to M8 and M9's steps 1 to 3)

* **What,** in this order:
  1. **The dialect:** its primitives and two representations in `low.sml`, the printer, the lint (kinds of operands, the
     low bit of a value, each access behind its check), and their meaning in M4's interpreter.
  2. **The opening,** with block parameters given their raw form, and the selector's rules for it.
  3. **Numbering with memory; motion out of loops; dead code; constants into addresses.** Each a pass with its test in
     `tests/ir`, `Pass.spend` before each rewrite, and a mutant.
  4. **The five families of D24,** each with a program of `tests/perf` that it speeds up, or not at all; with them the
     primitives of C5 that have no form in line.
  5. **M9's copies of primitives without their checks deleted:** a proved check is one that is not made.
* **What does not land:** `-O1` (M18); a pass that D5 leaves out.
* **Variants to build and tune:** how far reads are known: by class (D3 A) or by class and element type (B), by the
  reads shared, and under 0.5% A. The number of raw values that motion may put into a loop's registers: by the MLton
  set.
* **Starts from:** `results/E6/patches/e6-tree.patch`; for step 4 `results/E9/patches/e9-own.patch`.
* **Rests on:** D1 to D5, D21, D24.
* **Done when:** 2.5 points beyond M8's compiler on the MLton set and 5 on its loops, no program worse by over 0.5% but
  `fft`, 1.3% in the prototype, whose cause is found first; at most 1,300 VM instructions an operation; the interpreter
  agrees with native code on `tests/lang` and 10,000 random programs with the dialect on; the planted fault of memory (a
  store or a call that ends no knowledge) found by an SML test; psdes-random, a loop with `Word64`, at 0.55 of the
  base's instructions or below.
* **Touches:** `lib/compiler/backend/low.sml`, `lowlint.sml`, `lowshapes.sml`, `gvn.sml`, a new `opened.sml`;
  `hoist.sml` deleted; `lib/native/backend/select.sml` and its rules; `src/isa/prims.sml`; `docs/ir.md`; `AGENTS.md`
  (D4).

### M14. Native units and a native REPL (D18 A, D29; about 1,100 lines [estimate]; after M8 and M20)

* **What:**
  1. **`rune --units --native`:** a unit's native code is made with its bytecode and kept beside it in the store, under
     a key that names the machine and the back end; the link joins them. Calls over a unit's edge go through the table
     of calls.
  2. **The REPL as a native executable,** with the compiler and the Basis in it; what is typed stays at tier 2.
  3. **Its start:** no slower than today's. The executable is mapped and not read; what E12 measured was an image that
     is read.
  4. **Images:** `:save-image` from a native REPL, by turning native frames into the interpreter's before the save, and
     with the test that refuses a save in every process with native code (`runtime/image.c:440`) narrowed to match.
  5. **An image of the program's own** goes on natively (D29 h). The frames in it finish in the interpreter, and
     whatever they call is native code, with results in registers too, given to such a frame by a landing that puts them
     where the bytecode reads them.
* **What does not land:** small functions in line across units (a follow-on); results in registers over a unit's edge,
  unless both sides say so in their interface.
* **Variants to build and tune:** native code for all units, or for those that the profile of a session shows: by the
  start's milliseconds against ten and a hundred declarations typed, and on a tie all.
* **Starts from:** `src/driver/main.sml` and `unitsnative.sml` in `results/E12/patches/t3-load.patch`.
* **Rests on:** D18, D19.
* **Done when:** ten declarations typed take at most 0.75 of today's time and none typed no more than today's; a warm
  compile by units with native code makes only what changed; `make check-units` with native code; the cache's checks
  (`tests/runner/cacheflags.sml`, `make test-cache-random`) know the new part of the key; `:save-image` works; a program
  linked of units interprets nothing, and one restored from its own image only what the frames in it had left.
* **Touches:** `src/driver/main.sml`, `lib/compiler/driver/midnative.sml`, the store's keys,
  `lib/native/native_object.sml`, `src/repl`, `rune-repl.build`, `runtime/image.c`, `scripts/install.sh`.

### M15. Native code into a running program (D18 B and C; about 700 lines [estimate]; after M14)

* **What:**
  1. **The loader takes a unit's native code when it links it** (`jit_grow`, `runtime/register/jit.c:336`), more than
     once in a process.
  2. **The back end in the REPL's program:** what is typed is compiled natively as a unit when it is linked, if it has a
     loop or is called by one.
* **What does not land:** a trigger, code replaced while it runs, code taken back (D17).
* **Variants to build and tune:** compile every unit that is typed, or those with a loop: by the milliseconds between a
  line and its answer over E12's sessions, and on a tie those with a loop.
* **Starts from:** `results/E12/patches/t3-load.patch`.
* **Rests on:** D17, D18.
* **Done when:** E12's 23 programs, linked as units, run at most 0.80 of tier 2's instructions on the same units; no
  line typed in the sessions takes over 20 ms longer than today; the runs of `results/E12/scripts/t3-lang.sh` right
  again; with several workers either right or refused with a message.
* **Touches:** `runtime/register/jit.c`, `runtime/register/jit/aot.c`, `runtime/loader.c`, `src/repl`,
  `rune-repl.build`.

### M16. The stack bytecode goes (D20; 4,540 lines out, 182 in, and about 200 files of tests and documents; after M4, before M12)

* **What:**
  - `runtime/stack`, `src/isa`'s stack set, `Stack` and its checks, `bin/runevm-stack`, `bin/rune-stack`,
    `--target=stack`.
  - `runeisa` built for and run on the register VM. `rbcVersion` moves to the register set.
  - Tests: the stack's ways, tags, budgets and configurations deleted; the default way of `tests/lang` and of the Basis
    suite is the register VM; the hosts' builds are compared by register bytecode.
  - Then, as clean-up of its own: the second implementation (`runtime/stack/isa_stack.c`) of the interface by which the
    runtime reads frames (`runtime/vm.h:966-1050`), results in globals (`lib/compiler/backend/results.sml:157`), the
    representations section required, `jit_fill_from` deleted.
  - `AGENTS.md`, 27 documents, the release and the air-gap kit.
* **What does not land:** a change of the register set beyond what the removal allows to be deleted.
* **Starts from:** `results/E13/remove-stack.patch`, `results/E13/scripts/remove.py`.
* **Rests on:** D20, D21.
* **Done when:** M4's references have run beside the stack VM in `make check` through three batches of milestones, and
  it saw nothing that they did not; the register bytecode of the compiler is the same bytes before and after; every
  suite that had a stack way runs on the register VM; the coverage guard's baseline is taken again with the owner's
  word; Windows, 32 bits and big-endian green.
* **Touches:** the list in `results/E13/raw/lines.txt`.

### M17. The reader of LLVM's IR (D23; about 1,100 lines [estimate]; after M13; the first to be cut)

* **What:** `tools/llread`: clang's text to the opened dialect, for the subset that E9 lists; what it refuses goes to
  `llc`, function by function; a harness that builds, runs and compares CoreMark, zlib, Embench and gcc's torture
  programs when they are on the machine; a table for `docs/performance.md`.
* **What does not land:** any C program in the tree; any gate; `float`, vectors, variable arguments; a use of the reader
  by anything that ships.
* **Starts from:** `tools/llread` in `results/E9/patches/e9-tree.patch`.
* **Rests on:** D23, D24.
* **Done when:** 19 programs of E9 right at 1.30 of `llc -O2`'s instructions or below; the torture programs give no
  wrong answer; the tests are skipped with a reason where clang is missing; the versions of LLVM that it reads are
  stated.
* **Touches:** `tools/llread`, `tests/`, `docs/`.

### M18. `Low` opened at `-O1`, and what it replaces deleted (D1, D25; about 600 lines fewer [estimate]; after M13, and G3)

* **What:** the opening written for speed; the dialect on at `-O1`; then at `-O0` without passes, if that is no dearer
  than the closed forms; then the closed forms of the selector and its numbering of lengths and checks (`facts`)
  deleted. If `-O0` stays closed the closed forms stay, and `facts` alone goes.
* **Variants to build and tune:** which of the four passes `-O1` runs: by the MLton set and the budget, as sets.
* **Rests on:** D1, D25.
* **Done when:** 2.5 points at `-O1` over M13's compiler; at most 8,700 VM instructions an operation for the native
  stage, and a whole compile in at most the base's machine instructions; if one of the two does not hold, `-O1` stays
  closed, nothing is deleted, and this section says so.
* **Touches:** `lib/compiler/backend/opened.sml`, `lib/native/backend/select.sml`,
  `lib/compiler/driver/midpipeline.sml`.

### M19. Close

* **What:** `make check-campaign` and `make check-hosts HOSTS='mlton polyml'`; the tables of `docs/performance.md` made
  again, before and after, by one protocol; `docs/ir.md`, `docs/native.md` and `AGENTS.md` say what is so; the switches
  of variants that lost are deleted; *At the close* of this file filled in; the register of defects with each one's
  state.
* **Done when:** both are green, and nothing in *Defects of master* is open without the owner's word.

## Gates

Three points where work stops for the owner, with what is brought.

| Gate | After | What is brought | What may be decided |
|---|---|---|---|
| G1 | M8 | the MLton set, the compiler and both budgets against the figures here, measured on what `concurrent-runtime` left; cycles on five programs | go on to `Low` opened (M13), or first to calls and raw fields |
| G2 | M12 step 1 | what the runtime's part costs with no raw field in any program | whether the layout changes at all |
| G3 | M13 | the gain at `-O2` and its cost; how often the interpreter and the random programs found a fault | the dialect at `-O1` (M18), or not |

Within a milestone nothing waits: a *Done when* that is not met is reported in its section, with the figure; one missed
by more than half goes to the owner (*Milestones*).

## Testing

As in the last roadmaps: who builds a milestone runs focused tests; what is ready is gathered into one `make check`; the
campaign and the two hosts' suites run once, at the close.

**Beyond the levels,** for this roadmap:

| When | What |
|---|---|
| every milestone in `lib/native` | `make test-register-native`; the allocation's check at lint level 2 over `tests/lang`, MLton's programs, the libraries and the compiler; the fault that the milestone plants |
| M20 on | a native run of `tests/lang`, `tests/fibers`, MLton's programs, the libraries' tests and `tests/hs` interprets no instruction and compiles no function, but for a list with reasons (units and images loaded, the debugger) |
| M4 on | the interpreter over `tests/lang`, and random programs over night, seeds kept |
| every milestone in native code, the JIT or the runtime | AArch64 and Windows, before it is done (D13); builds of the compiler by MLton and Poly/ML |
| M10 to M12 | `--gc-stress`, `--gc-verify`, `make test-heap`, `make test-stress`; deep recursion on a small stack |
| M12 | `make test-portability`, images between machines |
| M14, M15 | `make check-units` natively, `make test-cache-random`, `make test-cache-mutants` |
| M16 | the coverage guard before and after |

**What each judge sees,** by the faults that were planted (E7, E13, E14): of eighteen in the passes over `Low` opened
the lints and the allocation's check see eleven, random programs twelve, both sixteen; two no random program reached. Of
fifteen in the allocator its check sees fourteen and random programs ten. Three wrong entries in the tables of scratch
registers show once a test hands those registers out first. The interpreter sees nothing below `Low`. Readers of the
heap that miss a raw field are seen by `--gc-verify`, by equality at `-O0` and by a test for `Runtime.share`; a function
that falls back to bytecode, by the compile, which ends there from M20 on, and by what a native run interprets.

## Follow-on roadmaps

Each is a brief for a roadmap of its own, with what this one leaves ready for it.

| # | Title | What | What is ready | Evidence that it pays |
|---|---|---|---|---|
| N1 | `rcc`, a C compiler as a front end | the owner's; a front end for C over the opened dialect | the dialect with C's operations behind a hook, the reader as its first test, a table of what C needs (E9) | none asked: a goal of the owner's |
| N2 | A portable, checked bytecode for the network | a register bytecode that a receiver need not trust, over machines of any width and byte order | an interpreter of `Low` that says what an operation means; one `.rbc` runs on every machine already; four conditions of S3.4, of which M12 could break the second and is held to it | one of the owner's intentions |
| N3 | What to inline, and specialisation by representation | calls are the largest part that no back end removes; a function specialised to raw reals needs no test at `'a` | M9's tuning of size with checks; D16's arrays | calls 14 to 21% of native code (E2); matrix-multiply 21% by the inlining, 50% with the checks gone (E5) |
| N4 | Small functions in line across units | what a program compiled by units lacks against a whole one | M14's units with native code | 8.8% on tier 2, 13% natively (E12) |
| N5 | Unboxed records and sums, by the programmer's word | as OxCaml's layouts | M12's raw fields | ray, tsp (E10) |
| N6 | Profile guidance | block order and inlining by counts | E3's counters; M7's pass | not measured |
| N7 | The collector's cost for the compiler | with allocation in C 42% of what the compiler executes; the collector alone 38 (E2) | nothing here | `docs/performance.md:1290` |
| N10 | The support layers of `rprolog`, `rscheme` and `rlisp` natively | their runtimes in SML are linked as units of bytecode, which the JIT runs in a native program. Suspensions were here until the owner took them into M20 (2027-01-02) | M20's rule and its test; M14's units with native code, which the layers are | with the layers native three programs take 0.67 to 0.80 of tier 2 where now they take 0.81 to 0.99 (`docs/performance.md:1209` at the base) |
| N9 | Loops | what D5 leaves out: partial redundancy, unrolling, checks of a whole range before a loop | M9's clones, M13's dialect | nothing on today's programs (E1); `lib/tensor` keeps 156 loops with a test of overflow (E11) |
| N8 | A kernel in C for `lib/tensor` | the product of one packed block, 150 to 300 lines with GCC's vector types, behind the hook that `Blas` has; results held to SML's bits; then a `RealArray` lent through the FFI. Vector types in the language only when a user asks | the hooks of `lib/tensor`, `lib/fft`, `lib/sparse`; E11's kernels and digests | 21% of the cycles left on `lib/tensor`'s benchmark; four to six times on large products (E11) |

F2 of the last roadmap closes with this one. Of its F1, linear scan with splitting and the checker land here, and
allocation over calls is D12's. Of F11 the resident native back end lands in M15 and the tier does not (D17). F14 is
M14. Of F3 raw fields land in M12, and flat arrays at any type are decided against (D16). Of F6 ranges, cloned loops and
motion land in M9 and M13; partial redundancy and unrolling stay with it.

## Relation to the other plans

| Plan | Relation |
|---|---|
| `docs/plans/concurrent-runtime/concurrent-runtime.md` | complete and merged before this one started (D27). Agreed with it on 2026-12-26: the header's four bits, scans that ask `obj_scanned_fields`, the header in forwarding, the poll of M23 with A1's test, the effect of a switch in one table, nothing new on the stack VM. Its D62 changes with D20 |
| `docs/plans/performance/ir-and-optimization.md` | closed; this is its F2, and parts of F1, F11 and F14. Its D24 (the budget) holds; its D25 and D26 are taken further by D11 and D9 |
| `docs/plans/codegen.md` | the old roadmap of `runeopt`, another thing under the same name |
| `docs/plans/jit.md` | the JIT's roadmap; as built it is in `runtime/register/README.md`. D19 leaves tier 2, with its repair |
| `docs/plans/performance/jit.md` | what the JIT pays for reals; M12 and M13 take up the same places for native code |
| `docs/plans/language/rml.md`, `docs/plans/language/rtt.md`, `docs/plans/language/haskell-outsidein.md` | front ends to come, whose documents are not on master yet: they reach the back end through Mid and `Low` and need nothing of it |
| `docs/ffi/` | the direct call of C and the narrow loads of D24 replace calls of the VM |
| A GMP-free Rune (the owner, 2026-12-23) | apart: large integers stay as they are |

## Risks

| Risk | How likely, how bad | What is done |
|---|---|---|
| An allocator or a selector that makes wrong code which no test shows | happened at least twelve times in prototypes; four passed `tests/lang` | the check before the allocator (M3), the interpreter and random programs before the dialect (M4), a mutant for each pass, each step switchable for one milestone |
| `concurrent-runtime` left frames, polls and landings other than read here | happened | every milestone opens its citations again and measures its base first (D27) |
| A function that the back end cannot make stops a compile, once a refusal is an error | a user's program does not compile natively | the error comes last in M20, after every cause is mended; the libraries' programs at every level and random programs are compiled first; `rune` without `--native` still compiles it |
| AArch64 or Windows differs | no prototype ran there | D13: each milestone runs on both before it is done |
| The gains do not hold in cycles | instructions were counted for nearly all, cycles for some | each milestone states cycles for the programs that E0's protocol can resolve; one layout a side claims nothing under 3.5% |
| Raw fields break a reader of the heap | silent corruption | the runtime's part lands with no raw field in any program; two tests first; tuples last (M12) |
| The compile gets dearer step by step | each milestone adds some | two budgets, one of them the whole compile in machine instructions (D25) |
| A dialect that nobody but its author understands | two sets of primitives for one meaning | the interpreter is its definition; `docs/ir.md` states it |

## What is cut first

If time or patience runs short, in this order; what is left stands by itself.

1. **M17,** the reader of LLVM's IR.
2. **M12's step 4,** tuples and records with raw fields.
3. **M18,** the dialect at `-O1`: then nothing is deleted either.
4. **M15,** native code into a running program.
5. **M12** whole: M11 has a third or more of the gain on four of five programs, and none of it on ray.
6. **M14,** native units and the REPL.
7. **M10,** tests of the stack and closure calls: 2 points, 2.3% of the compiler. M11 stands without it.

What is not cut without the owner's word: M1; M20; M3 and M4 before what they judge. M9, M11 and M13 are where the gains
of loops, reals and arrays lie, and M16 is needed by M12; each can be left out without harm to the others. The shortest
roadmap worth having is M1 to M8 and M20.

## Measuring

- **Instructions first.** They repeat to the digit and do not depend on the load. A figure of gain is the geometric mean
  over the MLton set, net of start-up, with the median beside it, and the two groups of E1 (loops, calls), which were
  fixed before anything was measured (`results/E1/groups.tsv`).
- **Then cycles,** by E0's protocol (`scripts/e0-pair.sh`): interleaved pairs, pinned, the median of the ratios. With
  one layout of the code on each side nothing under 3.5% is claimed; below that `e0-full.sh` varies the layout. No quiet
  machine is needed for effects above that. A program of one small function needs more: E0's five layouts never change
  where in 16 bytes a function starts, and `fib` moved by 25% over twelve that do (`results/E16/scripts/lay16.sh`).
- **The compiler is a program of its own row,** never averaged with others. Its instructions jump with a full collection
  more or less, so it runs in a heap of 3 GB.
- **`perf stat` exits 0 when the program was killed by a signal,** with `timeout` between them too, and most of MLton's
  programs print nothing. A run counts as right only by its messages, its exit code taken without `perf`, and the bytes
  and objects of `--count`.
- **`runevm X.rbc` does not run native code;** `runevm --native X.rbc` or an executable does.
- **Machine instructions beside VM instructions** for every cost of compiling: the second hide the runtime's C.
- **Passes are judged as sets** (the owner, 2026-12-20): alone each of LLVM's layout passes reads nothing,
  together 3.1%.
- **uiCA is an aid:** within 2% on 6 of 18 loops, up to 33% off on the rest (E0). `llvm-mca` decides nothing.

Raw data, prototypes and scripts: `~/.cache/claude-rune-drafts/native-codegen/`.

## Not established

Each experiment ends with its own list. What matters for the decisions:

- **How anything here behaves on what `concurrent-runtime` left.** All was measured on the pin (D27); at the base only
  what falls back was looked at (D29).
- **AArch64 and Windows:** compiled in some experiments, run in none.
- **Cycles of the whole:** instructions were counted for every program, cycles for five to ten. One layout a side;
  under 3.5% nothing is claimed.
- **Compile times with all steps on,** on any program but the compiler, and at `-O0` (E15).
- **What `Low` opened costs when it is written for speed.** The prototype can switch every step (E6). M18 rests on it.
- **Raw fields under the interpreter, the JIT, images and units:** designed and partly written, not run (E10).
- **Whether knowing the element type of arrays** would let more reads be shared (D3 B).
- **The compiler's own collector,** with allocation in C 42% of its instructions, which nothing here touches (N7).
- **How faults of the kinds that nobody planted** would fare.

## At the close

Empty until M19.

## References

What was fetched lies in `~/.cache/claude-rune-drafts/native-codegen/survey/papers/`, a directory for each, with the
address and the date where they were noted. Not every one is cited above. Authors and titles are as the copy has them.

### Papers and reports

- Abel, Reineke, "uiCA: Accurate Throughput Prediction of Basic Blocks on Recent Intel Microarchitectures", ICS 2022.
  `uica-ics22/`, <https://arxiv.org/pdf/2107.14210>
- Abel, Reineke, "uops.info: Characterizing Latency, Throughput, and Port Usage of Instructions on Intel
  Microarchitectures", ASPLOS 2019. `uopsinfo-asplos19/`, <https://arxiv.org/pdf/1810.04610>
- Abel, Sharma, Reineke, "Facile: Fast, Accurate, and Interpretable Basic-Block Throughput Prediction", IISWC 2023.
  `facile-iiswc23/`, <https://arxiv.org/pdf/2310.13212>
- Amme, "SSA-Based Mobile Code: Construction and Empirical Evaluation", slides. `safetsa-talk-amme/`,
  <https://compilers.cs.uni-saarland.de/ssasem/talks/Wolfram.Amme.pdf>
- Appel, Shao, "Callee-save Registers in Continuation-passing Style", Princeton CS-TR-326-91, 1991.
  `appel-shao-callee/`, <https://www.cs.princeton.edu/techreports/1991/326.pdf>
- Arnold et al., "Adaptive Optimization in the Jalapeño JVM", OOPSLA 2000. `jalapeno-adaptive-oopsla00/`,
  <https://www.cs.tufts.edu/comp/150IPL/papers/arnold00adaptive.pdf>
- Bansal, Aiken, "Automatic Generation of Peephole Superoptimizers", ASPLOS 2006. `bansal-aiken-asplos06/`,
  <https://theory.stanford.edu/~aiken/publications/papers/asplos06.pdf>
- Barrett et al., "Virtual Machine Warmup Blows Hot and Cold", OOPSLA 2017. `barrett-warmup-17/`,
  <https://arxiv.org/pdf/1602.00602>
- Berger et al., "Translation Validation for LLVM's AArch64 Backend", OOPSLA 2025. `armtv-oopsla25/`,
  <https://www2.cs.utah.edu/~regehr/papers/arm-tv.pdf>
- Bruzzone, Cazzola, "A Multi-Dimensional, Per-Pass Empirical Study of the LLVM Optimization Pipeline", 2026.
  `llvm-per-pass-2026/`
- Bulej et al., "Duet Benchmarking: Improving Measurement Accuracy in the Cloud", ICPE 2020. `duet-icpe20/`,
  <https://arxiv.org/pdf/2001.05811>
- Béra et al., "Sista: Saving Optimized Code in Snapshots for Fast Start-Up", ManLang 2017. `bera-sista-manlang17/`,
  <https://www.hpi.uni-potsdam.de/swa/publications/media/BeraMirandaFelgentreffDenkerDucasse_2017_SistaSavingOptimizedCodeInSnapshotsForFastStartUp_AcmDL.pdf>
- Chen, Revels, "Robust benchmarking in noisy environments", 2016. `chen-revels-16/`, <https://arxiv.org/pdf/1608.04295>
- Chow, "Minimizing Register Usage Penalty at Procedure Calls", PLDI 1988. `chow-pldi88/`,
  <https://www.cs.tufts.edu/~nr/cs257/archive/fred-chow/p85-chow.pdf>
- Clifford, Payer, Starzinger, Titzer, "Allocation Folding Based on Dominance", ISMM 2014. `alloc-folding-ismm14/`
- Curtsinger, Berger, "Stabilizer: Statistically Sound Performance Evaluation", ASPLOS 2013. `stabilizer-asplos13/`,
  <https://people.cs.umass.edu/~emery/pubs/stabilizer-asplos13.pdf>
- Eisl et al., "Trace-based Register Allocation in a JIT Compiler", 2016. `trace-ra-16/`,
  <https://oberon.ssw.jku.at/General/Staff/Eisl/papers/2016_PPPJ_TraceRA-preprint.pdf>
- Eisl, Marr et al., "Trace Register Allocation Policies", 2017. `trace-ra-policies-17/`,
  <https://oberon.ssw.jku.at/General/Staff/Eisl/papers/ManLang_2017_TraceRAPolicies.pdf>
- Fan, Regehr, "High-Throughput, Formal-Methods-Assisted Fuzzing for LLVM", CGO 2024. `alive-mutate-cgo24/`,
  <https://www2.cs.utah.edu/~regehr/papers/cgo24.pdf>
- Gassmann et al., "Evaluating Compiler Optimization Impacts on zkVM Performance", 2025. `zkvm-passes-2025/`
- Georges, Buytaert, Eeckhout, "Statistically Rigorous Java Performance Evaluation", OOPSLA 2007. `georges-oopsla07/`,
  <https://dri.es/files/oopsla07-georges.pdf>
- Interprocedural register allocation in LLVM, a report to llvm-dev, August 2016. `llvm-ipra-gsoc16/`,
  <https://lists.llvm.org/pipermail/llvm-dev/2016-August/104145.html>
- Jambor, SPEC CPU 2017 at several levels of GCC and LLVM, 2022. `jamborm-spec-levels/`,
  <https://jamborm.github.io/spec-2022-07-29-levels/>
- Kalibera, Jones, "Rigorous Benchmarking in Reasonable Time", ISMM 2013. `kalibera-ismm13/`,
  <https://kar.kent.ac.uk/33611/45/p63-kaliber.pdf>
- Keiserås et al., "Does GCC Compiler Development Pay for Itself?", ESEM 2026. `gcc-energy-esem26/`,
  <https://drops.dagstuhl.de/storage/00lipics/lipics-vol394-esem2026/LIPIcs.ESEM.2026.38/LIPIcs.ESEM.2026.38.pdf>
- Le, Afshari, Su, "Compiler Validation via Equivalence Modulo Inputs", PLDI 2014. `emi-pldi14/`,
  <https://web.cs.ucdavis.edu/~su/publications/emi.pdf>
- Leibig, "An LLVM Back-end for MLton", project report. `mlton-llvm-leibig/`
- Leopoldseder et al., "Dominance-Based Duplication Simulation (DBDS)", CGO 2018. `dbds-cgo18/`,
  <https://ssw.jku.at/General/Staff/Leopoldseder/DBDS_CGO18_Preprint.pdf>
- Liu, Mada, Regehr, "Minotaur: A SIMD-Oriented Synthesizing Superoptimizer", OOPSLA 2024. `minotaur-oopsla24/`,
  <https://arxiv.org/pdf/2306.00229>
- Livinskii, Babokin, Regehr, "Random Testing for C and C++ Compilers with YARPGen", OOPSLA 2020. `yarpgen-oopsla20/`,
  <https://users.cs.utah.edu/~regehr/yarpgen-oopsla20.pdf>
- Lopes et al., "Alive2: Bounded Translation Validation for LLVM", PLDI 2021. `alive2-pldi21/`,
  <https://users.cs.utah.edu/~regehr/alive2-pldi21.pdf>
- McLoughlin et al., "Scaling Instruction-Selection Verification against Authoritative ISA Semantics", OOPSLA 2025.
  `arrival-oopsla25/`, <https://cs.wellesley.edu/~avh/scaling-isa-preprint.pdf>
- Mendis, Amarasinghe, "goSLP: Globally Optimized Superword Level Parallelism Framework", OOPSLA 2018. `goslp/`,
  <https://arxiv.org/pdf/1804.08733>
- Midtgaard et al., "Effect-Driven QuickChecking of Compilers", ICFP 2017. `midtgaard-icfp17/`,
  <https://janmidtgaard.dk/papers/Midtgaard-al%3aICFP17-full.pdf>
- Moreira, Ottoni, Pereira, "VESPA: Static Profiling for Binary Optimization", OOPSLA 2021. `vespa-oopsla21/`,
  <https://research.facebook.com/file/1069107583863481/VESPA-Static-Profiling-for-Binary-Optimization.pdf>
- Mukherjee, Regehr, "Hydra: Generalizing Peephole Optimizations with Program Synthesis", OOPSLA 2024.
  `hydra-oopsla24/`, <https://users.cs.utah.edu/~regehr/generalization-oopsla24.pdf>
- Mytkowicz, Diwan, Hauswirth, Sweeney, "Producing Wrong Data Without Doing Anything Obviously Wrong!", ASPLOS 2009.
  `mytkowicz-asplos09/`, <https://users.cs.northwestern.edu/~robby/courses/322-2013-spring/mytkowicz-wrong-data.pdf>
- Nandi et al., "Rewrite Rule Inference Using Equality Saturation", OOPSLA 2021. `ruler-oopsla21/`,
  <https://arxiv.org/pdf/2108.10436>
- Newell, Pupyrev, "Improved Basic Block Reordering". `ext-tsp-newell-pupyrev/`
- Pal et al., "Equality Saturation Theory Exploration à la Carte", OOPSLA 2023. `enumo-oopsla23/`,
  <https://ztatlock.net/pubs/2023-oopsla-enumo/2023-oopsla-enumo.pdf>
- Pałka, Claessen, Russo, Hughes, "Testing an Optimising Compiler by Generating Random Lambda Terms", AST 2011.
  `palka-ast11/`, <https://www.cs.tufts.edu/~nr/cs257/archive/koen-claessen/icsews11astfull-24-palka.pdf>
- Pimás et al., "Garbage Collection and Efficiency in Dynamic Metacircular Runtimes", DLS 2017. `pimas-dls17/`,
  <https://oberon.ssw.jku.at/Research/Papers/Marr/dls17-pimas-et-al-garbage-collection-and-efficiency-in-dynamic-metacircular-runtimes.pdf>
- Popescu et al., "Exploiting Undefined Behavior in C/C++ Programs for Optimization", PLDI 2025. `ub-popescu-pldi25/`,
  <https://web.ist.utl.pt/nuno.lopes/pubs/ub-pldi25.pdf>
- Prokopec et al., "Renaissance: Benchmarking Suite for Parallel Applications on the JVM", PLDI 2019.
  `renaissance-pldi19/`, <https://d3s.mff.cuni.cz/files/publications/prokopec_renaissance_2019.pdf>
- Rideau, Leroy, "Validating Register Allocation and Spilling", CC 2010. `compcert-regalloc-cc10/`,
  <https://xavierleroy.org/publi/validation-regalloc.pdf>
- Sakib et al., "Comparison of Vectorization Capabilities of Different Compilers for X86 and ARM CPUs", 2025.
  `vect-compare-25/`, <https://arxiv.org/pdf/2502.11906v1>
- Schkufza, Sharma, Aiken, "Stochastic Superoptimization", ASPLOS 2013. `stoke-asplos13/`,
  <https://theory.stanford.edu/~aiken/publications/papers/asplos13.pdf>
- Serrano, Findler, "A Snapshot of the Performance of Wasm Backends for Managed Languages", MPLR 2025.
  `wasm-managed-mplr25/`, <https://users.cs.northwestern.edu/~robby/pubs/papers/mplr2025-sf.pdf>
- Shobaki, Bassett et al., "Graph Transformations for Register-Pressure-Aware Instruction Scheduling", CC 2022.
  `shobaki-cc22/`, <https://par.nsf.gov/servlets/purl/10379551>
- Shobaki, Kerbow et al., "Optimizing Occupancy and ILP on the GPU using a Combinatorial Approach", 2019.
  `shobaki-taco19/`, <https://par.nsf.gov/servlets/purl/10167428>
- Terei, Chakravarty, "An LLVM Backend for GHC", Haskell Symposium 2010. `ghc-llvm-haskell10/`
- "The Jikes Research Virtual Machine project: Building an open-source research community", IBM Systems Journal, 2005.
  `jikes-ibm-2005/`, <https://cs.utexas.edu/~mckinley/papers/jikes-ibm-2005.pdf>
- Theodoridis, Rigger, Su, "Finding Missed Optimizations through the Lens of Dead Code Elimination", ASPLOS 2022.
  `dce-lens-asplos22/`,
  <https://ethz.ch/content/dam/ethz/special-interest/infk/ast-dam/documents/Theodoridis-ASPLOS22-DCE-Paper.pdf>
- Titzer et al., "Improving Compiler-Runtime Separation with XIR", VEE 2010. `titzer-vee10/`,
  <https://oberon.ssw.jku.at/Research/Papers/Titzer10/TitzerVEE10.pdf>
- Tristan, Leroy, "Formal Verification of Translation Validators", POPL 2008. `compcert-sched-popl08/`,
  <https://xavierleroy.org/publi/validation-scheduling.pdf>
- VanHattum et al., "Lightweight, Modular Verification for WebAssembly-to-Native Instruction Selection", ASPLOS 2024.
  `crocus-asplos24/`, <https://cfallin.org/pubs/asplos2024_veri_isle.pdf>
- VenkataKeerthy et al., "RL4ReAl: Reinforcement Learning for Register Allocation", 2023. `rl4real/`,
  <https://arxiv.org/pdf/2204.02013>
- Weaver et al., "Non-Determinism and Overcount on Modern Hardware Performance Counter Implementations", ISPASS 2013.
  `weaver-ispass13/`, <https://web.eece.maine.edu/~vweaver/projects/deterministic/deterministic_counters.pdf>
- WebKit bug 287663, "Introduce the Greedy Register Allocator for B3 Air". `jsc-greedy/`,
  <https://bugs.webkit.org/show_bug.cgi?id=287663>
- Wimmer, Franz, "Linear Scan Register Allocation on SSA Form", CGO 2010. `wimmer10a/`
- Yang, Chen, Eide, Regehr, "Finding and Understanding Bugs in C Compilers", PLDI 2011. `csmith-pldi11/`,
  <https://users.cs.utah.edu/~regehr/papers/pldi11-preprint.pdf>
- Zhang et al., "An Integer Overflow Endgame", USENIX Security 2026. `int-overflow-usenix26/`,
  <https://mktrm.github.io/files/int_overflow_usenix26.pdf>

### Sources, issues and pages, by directory

`ada-rm-11-6/`, `debugtuner/`, `debugtuner-iris/`, `dotnet-gcdesc/`, `dotnet-jit-src/`, `gcc-o2-vect/`,
`jsc-greedy-src/`, `jvms21/`, `libgraal-blog/`, `llvm-misched-v2/`, `llvm-pass-contrib-discourse/`, `llvm-pbqp-slides/`,
`lpg-2026/`, `lpo-llm-peephole/`, `mlton-overflow-prs/`, `ocaml-mixed-src/`, `oxcaml-docs/`, `oxcaml-prs/`,
`oxcaml-regalloc-src/`, `oxcaml-src/`, `peepholebench-2026/`, `regalloc2-src/`, `regalloc3/`, `regehr-overflow/`,
`renaissance-tr/`, `rust-cgclif-goal-2026/`, `sbcl-src/`, `shobaki-discourse/`, `smlnj-llvm21-src/`, `stabilizer/`,
`suse-gcc12/`, `suse-gcc14/`, `suse-gcc15/`, `v8-pointer-compression-blog/`, `v8-unbox-commits/`,
`warmup-barrett-oopsla17/`.

### Trees read in place

Under `/home/ruud/reference/`, at the commits that the survey names where it cites them: LLVM (24.0.0git), GCC (17.0.0),
wasmtime with Cranelift, Go, V8, OpenJDK, Graal, SML/NJ, MLton, MLKit, GHC, Chez Scheme, Racket, OCaml 5, Manticore,
Dart, Erlang/OTP, Swift, Julia and PyPy.

## Defects of master

Every fault of Rune that was found while this roadmap was prepared, with its planned fix (D28). *Confirmed* means that
it was seen again on an unmodified tree at the pin; *read* means seen in the source alone. Group A was run again at the
base on 2027-01-01, and its column *State* says what came of it. The others were opened again by M1. The last column says
what is planned, or the commit that did it. Reproducers are under
`~/.cache/claude-rune-drafts/native-codegen/results/`.

### A. Wrong results, crashes, silent loss
| # | What | Where | Reproducer | State | Planned fix |
|---|---|---|---|---|---|
| A1 | native loop loses values, segfault, when an interrupt waits behind Runtime.maskInterrupt | lib/native/backend/select.sml:1855 | E7/repro/masked-poll.sml (`runevm --native`) | confirmed, -O1 and -O2; **mended at the base** by `4a8b86fd29`, with `tests/aot/maskedpoll.sml`; the reproducer is right there | none left |
| A2 | with debug mode on, a callback from C that polls fails silently, C gets the default | runtime/debug.c:60, runtime/register/interp.c:84-90, runtime/callback.c:75-77 | E12/repro/debug-callback.sml | confirmed, with and without JIT; at the base a fatal error, "a callback that ended otherwise than by its return (1)" | **mended** by `df0899f37d`: the callback's loop goes on in debug mode, so that a breakpoint in a callback works |
| A3 | loop with 18 Word64 or real variables refused natively, falls back to bytecode without a word; `lib/tensor`'s matrix kernel is one | lib/native/backend/alloc.sml:325, 535; lib/tensor/tensor_storage.sml:1974 | E9/tests/many64.sml, manyreal.sml; E11/tests/micro.sml with 44 | confirmed; the same at the base, where it also takes a program of `tests/lang` (`rt.int64_homes`) and functions of the libraries (D29 a) | **mended** by `84fd49fc6a`: M20's step 1 |
| A4 | sum of two constants refused at -O0, function falls back to bytecode | lib/native/backend/select.sml:1233 | E4/repro/int-add-constants.sml | confirmed; **gone at the base**: all 44 functions are native | **held** by `24495253de`: a test alone |
| A5 | a function refused at emission in a group with results in registers makes the choice of who returns in registers (`settle`) go round without end | lib/native/backend/native.sml:459-476 | none; nothing on the pin known to reach it | read, twice | M20: no function is refused, so the rounds go; until then a bound on them |
| A6 | with --units, `--cache-dir ""` writes the store into the current directory (an empty RUNE_CACHE means none) | lib/compiler/driver/storepolicy.sml:31 | one-line program, E5 | confirmed, at the base too | **mended** by `bf30a5db7c` |
| A7 | `msort`, called stable, is not | lib/native/backend/items.sml:49 | E4/repro/msort-stable.sml | confirmed, in the source at the base too; harmless today | **mended** by `6c5911b25e`: bytes compared once: hamlet's code is 64 bytes shorter |
| A8 | an Int64 constant prints as an int, a dump of Low cannot be read back | lib/compiler/util/literal.sml:18 | E5 | read | **mended** by `168239ff09` |
| A9 | a native function with a large frame (some 70 slots and more) leaves the slots between the stack's clean part and the frame's end as an earlier frame had them: a collection follows pointers to what an earlier one moved | lib/native/backend/emit.sml:319-322; runtime/register/jit/aot.c, `nat_h_growp`, `nat_h_growf` | `tests/aot/claimed.sml`, `claimedfiber.sml` (`runevm --gc-verify`) | found 2027-01-01 by M20's step 2; confirmed at the base, at every level | **mended** by `1f2da879a5` |
| A10 | in code made for fibers, a trace of a fiber that waits at a function's entry names a line of the next function, where the frame has more than 64 slots | lib/native/backend/emit.sml, `landPc` at an entry | `native/exe/debug/aot.claimedfiber`; `tests/fibers/syncs`, `caught` and `numbers` under the same check | found 2027-01-02 by M20's step 2; confirmed with the base's tools | **mended** by `dd813b5c68` |

### B. Tests that do not declare what they run, gaps in tests
| # | What | Where | State | Planned fix |
|---|---|---|---|---|
| B1 | `levels/*` run bin/rune-stack and bin/runevm-stack and declare neither: a stale stack VM is neither rebuilt nor reported | tests/runner/oracles.sml:2188-2194 | read (`made` has no case for `levels`) | **mended** by `f2349898ec` |
| B2 | `hs/lang/test/*`, `hs/lang/stack-gc-stress/*` run bin/runevm-stack and declare bin/rhc alone | Makefile:955; tests/runner/hslang.sml:193, 241, 271 | read (the rule of bin/rhc names no stack VM) | **mended** by `f2349898ec` |
| B3 | no test of conversions out of a 64-bit number | tests/opt/prims.sml | confirmed (E6) | **mended** by `e27dcf6700`: no fault found by it |
| B4 | RegVerify asks whether a register was set on every way, not by what: a stale value passes (`RUNE_REGVERIFY_INJECT=unset@7`) | lib/compiler/backend/regverify.sml | seen in E13's runs | **mended** by `44be8886e1`: at the lint's levels 1 and 2, for 1.8% of hamlet's compile |
| B5 | `Low` calls parts of an open datatype's values `unit` that hold a number or a tuple, and a functor's marker `ptr` that is a unit. Harmless today: each is cast back before it is stored, and value numbering leaves casts alone; but native code makes no write barrier for `unit` (`lib/native/backend/select.sml:80`), and no lint sees it. `RuneDynamic` did the same by a cast of its own: the slots of a dynamic module, a tuple, were a `unit` (`lib/basis/dynamic.sml` at the base; found 2027-01-02 by the lint that M1 adds) | lib/compiler/backend/lower.sml:288, 578-581; lib/compiler/core/translate.sml:856-873 | seen by E14's interpreter; and right under `--gc-verify` | **mended** by `d76bb69670`: and `e82a14b6c6` for RuneDynamic |
| B6 | `cl/oracles/differential/ansi/ch03_eval` fails on CLISP's side: it interprets the file and evaluates a `load-time-value` again at each call, which Common Lisp leaves open; `rlisp` and SBCL are right | tests/cl/ansi/ch03_eval.lisp:98 | confirmed 2027-01-02, CLISP alone, 3 runs of 3 | **mended** by `bf70855090` |

### C. Slow where it need not be (each belongs to a milestone of its own subject)
| # | What | Where | Planned in |
|---|---|---|---|
| C1 | tier 2 makes a label for each byte of bytecode and writes code a byte at a time: 24% of its compile time | runtime/register/jit/compile.c:1383-1386, 1563; runtime/register/jit/x64.c:38-40 | D19: M2 (E12/patches/tier2-compile-time.patch, AArch64 to be finished) |
| C2 | Int.toString through snprintf | runtime/prims.c:244-255, 400-406 | M2: E4/patches/r1-int-to-string.patch |
| C3 | the .rbc hashed a byte at a time | lib/native/native_image.sml:17-21, runtime/register/jit/aot.c:262 | M2 |
| C4 | -O0's native stage costs more than -O1's | lib/native/backend | M2: the cause; M6: the mend |
| C5 | PackWord's reads, real_is_nan, real_copy_sign, int_sub_wrap have no form in line | runtime/prims.c:3355-3366 | M13 (D24) |
| C6 | a closure call tests the stack's room twice; leaf functions test it; objects counted one at a time | lib/native/backend/select.sml:1719-1723, 2190-2194; runtime/register/jit/masm.c:1731-1781 | M10 |
| C7 | second slots for spilled parameters and the closure; an allocation's result not in an operand's register; base of raw slots loaded again; unreachable block after a tail call emitted | lib/native/backend/select.sml:2199-2205, 1795, 650; lib/native/backend/emit.sml:164-167 | M6, M8 |
| C8 | --inline-size=40 makes MLton's md5 allocate 55.8 GB for 35.8 | cause unknown | **mended** by `36959980f5`: at 18 and up `md5`'s round functions are known calls only after `valfun`, which ran after `reworkers`, so nothing took their tuples apart; the two are the other way round, and `md5` allocates 2.3% of its bytes at 16 too |
| C9 | --gc low-pause with --gc-verify takes over 20 s on tsp and barnes-hut | not looked into | **looked at,** `ecfbb043f5`: no fault: the whole heap is walked at each minor collection, which docs/runtime.md says now |
| C10 | fxp and zern now and then allocate 8 to 56 bytes more or fewer (zern reads the clock) | fxp's cause unknown | **looked at**: no fault: the bytes are those of the names of the working directory and of the program |
| C11 | `Int.abs`, `Real.isNan` and `Real.isFinite` call C, 79 instructions a call; over 12% of 14 of 42 numeric workloads [estimate] | lib/basis/int.sml:35, lib/basis/real.sml:27, 37 | **mended** by `3e0d08fb92`: three examples run natively in 0.83 of their instructions; an overloaded `abs` still calls C, for M13 |
| C12 | `lib/tensor`'s kernel four rows at a time wants more registers than a machine has | lib/tensor/tensor_storage.sml:1974 | **mended** by `969ee2dd85`: the kernel's benchmark in 0.72 of its instructions, products identical |
| C13 | the short-time transform never asks the hook of `FftBackend`, as the other transforms do | lib/fft/stft.sml | **mended** by `4cb6af7ecc`: `fft_conv`, `harmonic`, `nufft`, `spectral`, `spectral_window` and `wavelet` do not ask it either: theirs are left to a roadmap of that library |
| C14 | native code makes every partial application in C, where the JIT makes it in line: 209 to 245 instructions more for each | runtime/register/jit/aot.c, `nat_h_apply` | M10; found 2027-01-02 by M20's step 3 |

### D. Documents and comments that say what is not so (one commit of M1)
runtime/register/jit/compile.c:68-142 (`jit_fill_from`) serves code without a representations section, which the
compiler never makes [read]: goes with M16. The rest: docs/ir.md:2883, 2893; docs/bytecode.md:676, 688;
docs/building.md:537; docs/plans/jit.md:1805 (closed roadmap: note only); runtime/vm.h:1184;
runtime/register/jit.h:69, 193; runtime/register/README.md:345 against 1058; runtime/value.h:114 (`pad` is not free:
gc.h, CAF_ONLY); lib/native/backend/alloc.sml:411-413.
