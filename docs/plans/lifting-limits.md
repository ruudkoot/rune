# Roadmap: lifting Rune's limits

**Rune stops where it need not, and stops in ways a program cannot handle.**
- **One `=` may take a million steps,** then the VM ends with status 2. The budget catches no bug: immutable SML data
  cannot be cyclic, so the walk always ends. It trips on big data: HOL4's Milawa term, a whole file's syntax tree, two
  vectors of a million elements.
- **No object may exceed 1,014,845,440 bytes,** on 32-bit and 64-bit machines alike, because its card table must sit in
  front of it inside 2 MiB. `String.maxSize` promises more: 58,896,391 string lengths pass the `Size` check and then
  end the VM.
- **The Basis caps arrays at 100,000,000 elements,** a literal, the same on every machine.
- **Every resource limit ends the VM.** None is an exception a program can catch.

**What it plans** (the figures are the experiments', marked there):
- **Equality with no budget** (M1, D1): the walk unchanged for its first 2^20 steps, then union-find, so that shared
  values cost what their distinct objects cost. Nothing measurable on the bootstrap.
- **The compile-time budgets set so nothing overrides them** (M2, D2): `--type-work` is already high enough, but
  `--match-work` refuses a `case` over 535 constructors and a fixed depth refuses a 171-element list pattern; its
  budget grows, the depth goes, and its redundancy check becomes linear in the rules.
- **A refused request raises `Size`** (M3, D6), exactly, on every engine: past the object cap, past `--heap-limit`
  after a collection, when the system refuses a mapping.
- **Huge objects** (M4-M6, D3, D4, D7): their own chunks with tables reached from the chunk's header, 4 GiB strings and
  32 GiB arrays at no cost to lengths, then a 64-bit length escape for objects to half the address space: 64 TiB on
  x86-64 Linux. 2 GB objects on 32-bit machines while the address space allows.
- **`maxLen` from the runtime** (M5, D5), per width, at load.
- **Asynchronous exceptions by the program's own call** (M7), and IntInf's budgets as `Size` (M8).
- **A kit for the owner's 1.5 TB machine** (M9): one tarball, one script, one line of output to retype.

**It objects to the brief in five places** (*What the brief gets wrong*): a budget of 1G only moves the abort, and one
of the heap's size fires in the wrong place, because steps are paths, not bytes; removing the budget alone leaves an
exponential walk that cannot be interrupted; the Basis's caps cannot be literals; 3 GB objects on 32-bit machines are
not to be had; and limits can be exceptions only where the engines can raise, never asynchronously by default.

Writing it found 26 defects (*Appendix: defects*), 25 on master and one in HOL4's fork, among them the
`String.maxSize` abort, a whole-file read that returns 10 bytes of a 4 GiB file, and `--stack-size` letting a runaway
recursion reach 3.5 GiB.

It was written on 2026-11-28 against master `50dc48a43`, on branch `lifting-limits`, and decided on 2026-11-29. The
owner took every recommendation but three: D2 adds the linear redundancy check to the raised budget; D8 keeps no
default heap limit, so M10 is dropped; D9 raises `Size` from IntInf's budgets but keeps their values.

What it rests on:
- **The code:** a reading of the equality walk, the compiler's budgets, the heap's chunks and cards, the Basis's caps
  and every way the runtime stops (*Where we are*).
- **Eight experiments and a survey** (*The experiments*): equality on real workloads and its algorithms (E1, E2); the
  compile-time budgets on everything in the repository (E3); huge-object chunks and a length escape, their cost, and
  objects of up to 10 GB on them (E4, E5); an audit of every narrowing and every limit (E6); limits as exceptions on
  every engine (E7); the air-gap kit (E8); what MLton, SML/NJ, Poly/ML, MLKit, OCaml, GHC, Chez Scheme, the JVM, .NET
  and Go do (S).
- **Throwaway prototypes,** kept as patches (*Appendix: prototypes*).

## Status

Written 2026-11-28 against master `50dc48a43`; decided by the owner on 2026-11-29 (*Decisions*); implemented on
2026-11-29 and 2026-11-30 on branch `lifting-limits`, each milestone merged there and pushed once `make check`,
`test-portability` and `test-windows` passed on the merged tip in a fresh worktree (*At the close*).

| Milestone | Decision | State |
|---|---|---|
| M1. Equality without a budget | D1 | done: `6e83451bd` |
| M2. The compile-time budgets | D2 | done: `232c5cfc3` |
| M3. Refusing a request: synchronous `Size` | D6 | done: `63c502e78`; `e0340a7cf` (tests bounded without their `.vmargs`), `8313af9f9` (the perf budgets), `871989016` (the hs runners' `.vmargs`) |
| M4. Huge-object chunks | D4, D7, D10 | done: `4d7dfde2d`; `0dd7d6b80` (its test made cheap) |
| M5. The Basis's caps to the 32-bit length | D5, D3 | done: `f925056c1` |
| M6. The length escape | D3, D5 | done: `f86b0468f`; `7f8cfcac8` (its VMs built for `make check`) |
| M7. Asynchronous exceptions by the program's call | D6 | done: `c8f26c9c2`; `153049d13` (the soft heap limit with no nursery) |
| M8. IntInf's budgets as `Size` | D9 | done: `7626d7993` |
| M9. The air-gap kit | | done: `cdda3d65a`, `8e7708dab`, `9ebe3ebbc`, `91196e3ba`; the owner's run waits |
| M10. A default heap limit | D8 | dropped: D8 decided A |

**Open with the owner.** The kit's run on the 1.5 TB machine (*Validating on the 1.5 TB machine*), and what *At the
close* puts to the owner. Until the run, every claim about an object larger than 12 GB, or a run of more than about
14 GB in all, is [inferred].

## Found while writing this roadmap

Each item's figures are its experiment's, marked there.

- **The 1 GB cap is the card table's, and `String.maxSize` is above it** (E5): every engine ends the VM on a string of
  1,014,845,433 bytes. Defect 1.
- **Equality's hits are size, not sharing** (E1): no real workload visits a pair of objects more than 1.58 times;
  HOL4's override is needed only because the Milawa term is large. Two of the three overrides are not needed at all
  (the oracle's on `rune.build`; its corpora tier was not run).
- **The budget that is too low is `--match-work`** (E3), not `--type-work`: 535 constructors in one `case` do not
  compile. Defects 22 and 23.
- **`--stack-size` does not bound what it says** (E7): values, frames and handlers each get the full size. Defect 18.
- **A whole-file read returns the wrong string past 4 GiB** (E5): latent, since `TextIO.inputAll` reads in chunks and
  only programs naming the primitive reach it. Defects 3 and 4.
- **An image can never be without an equality budget** (E2): a restore keeps the stricter of two, and "none" is
  written as 1,000,000. Defect 14; the reason HOL4's fork patches its image.
- **Raises at allocations did not give stale registers** (E7): a deliberately wrong prototype raised at `TUPLE`s on
  three engines and every handler read correct values. What did go wrong was semantic: exceptions landing where no
  handler expected one, and delivery at different instructions on different engines.
- **The air-gap machine needs one symbol pinned** (E8): of everything the VMs need, only `fmod@GLIBC_2.38` is newer
  than RHEL 9's glibc 2.34.
- **Corrections to what the planning assumed:** `TextIO.inputAll` does not reach the whole-file primitive (E6, E5); a
  32-bit process on this 64-bit kernel has 4 GiB of address space, not 3 (E5); MLton's 606 files compile in 5.7 GiB,
  not 10.5 (E3); `scripts/check-jit.sh` does not exist at `50dc48a43`, the JIT's oracle is `tests/runner/oracles.sml`
  (E2, E7); no workload's comparison nests deeper than 34, so the pending cap was never near (E1).

## The request

The owner's brief, as written. It is `docs/plans/lifting-limits.md` on master (added in `8dae1e982`, md5
`42241d2377f964a9cf6a742bed642896`), which this roadmap replaces on its branch:

> - this is a draft roadmap to lift some limits in rune (e.g. basis library and runtime/vm)
>   - please consider critically and object to anything you disagree with
> - the equality-work and type-work options need to be raised to a default setting such that it does not need to be overrridden anywhere in the repo to make tests or builds pass (type-work already high enough? and equality-work to 1G? the reason for the equality-work limit is seems to be there mostly to catch bugs causing it to go in an infinite loop? we have found no such bugs and have hit the equality-work limit in production several times. so if on 32-bit the max object size is 1G then 1G of equality should not abort in all situations? maybe propose a better way for 64-bit machines. if equality work is set to e.g. heap size does that prevent false positives? or should be just remove the equality-work limit completely if we are sure there are no bugs?)
> - in the sml basis library strings and arrays are limitted to 100M elements. this has proven to be an issue in production use. the limit needs to be raised as far as possible.
> - another agent reviewing the limits found during production workloads suggested the vm/gc currently only supports large objects to just over 1G.
>   - for 32-bit machines this seems reasonable, though if we can raised to closer to 2GB or 3GB nearly for free then then we should do so
>   - for 64-bit machines this is a bottleneck and the limit should be raised to at least 1TB and if reasonably possible far larger
>   - if possible the runtime and basis library should co-operate such that opartions exceeding the vm limits throw an sml exception (e.g. Size) that can be handled cleanly (w/o introducing soundness, security or other issues) instead of a hard runtime/vm abort.
>     - this should be a general pattern: runtime resource limit contraints should be turned into sml exceptions that the program can choose to catch and handle (as long as this can be done soundly and w/o security or other issues) and only e.g. bugs or malformed bytecode should result in a hard runtime/vm abort.

Read as requests, it asks for four things, and asks that each be questioned:

1. **The work budgets:** `--equality-work` and `--type-work` set so that nothing in the repository overrides them, with
   the equality budget's purpose, its size on 64-bit machines, a heap-sized budget and its removal all in question.
2. **The Basis's caps:** strings and arrays past 100M elements, as far as possible.
3. **Single objects past 1 GB:** towards 2-3 GB on 32-bit machines if nearly free, at least 1 TB on 64-bit ones.
4. **A pattern:** a resource limit becomes an SML exception a program may catch, where that is sound and safe; only
   bugs and malformed bytecode end the VM.

## What the brief gets wrong, leaves open, or makes dangerous

The brief asks to be questioned. Where the evidence disagrees with it, or adds to it:

**On the equality budget.**
- **It catches no loop.** Immutable SML data cannot be cyclic, so the walk always ends; the budget only bounds time
  (*Where we are*). It came in as hardening in `fd101794e`, and nothing records a bug it caught. The brief is right
  that it can go.
- **"1G" only moves the abort, and a heap-sized budget fires in the wrong place.** A step is a pair of values, not a
  byte: a 1 GB string is one step, while two equal `int vector`s of a million elements are a million. Steps follow
  paths, not objects: a value of 30 shared levels is 31 objects, about 720 bytes a side, and 2^31 steps; a tree costs
  about a step a field, so a budget of the heap's size in words never fires on one [inferred]. 1G would end today's
  false aborts of big data up to that size, but not the exponential case, nor the image keeping the smallest budget
  ever given (D1 A). The hits on record are big data, not sharing: HOL4's Milawa term, modelled on HOL's kernel, is
  15.4M steps at 1.000 visits a pair (E1's proxy) [counted].
- **Removing it alone is not enough.** With no budget, a value whose parts are shared takes exponential time, and the
  walk cannot be interrupted: Ctrl-C only sets a flag the walk never reads (E2). The recommendation removes the
  reason for a budget instead: union-find past 2^20 steps, which costs nothing measurable (D1).
- **There is a second limit behind it,** 65,536 pending comparisons, and it goes too; no workload came near it (E1).
- **Two of the three overrides are already unnecessary** (E1): the oracle's on `rune.build` (its corpora tier was not
  run) and hs-syntax's. HOL4's is necessary today, and only because of size.

**On the compile-time budgets.** `--type-work` is high enough: MLton's worst declaration takes a third of it, and every
other workload under 1.2% (E3). The 1e9 overrides predate the 50M default. **The brief misses the budget that is too
low:** `--match-work` refuses a `case` over 535 constructors, and match analysis's fixed depth of 512 refuses a list
pattern of 171 elements (E3; D2).

**On the Basis's caps.**
- **A literal cannot go "as far as possible".** The compiler and the Basis build on hosts whose `int` has 31 or 32 bits;
  no literal above 2^30 - 1 can stand in them (E6). The caps must come from the runtime at load (D5).
- **Today's `String.maxSize` is already too large.** It promises 2^30 - 1 bytes; the heap holds 1,014,845,432. Between
  the two, 58,896,391 lengths end the VM instead of raising `Size`, on every engine (E5). Before any cap rises it
  must first become true (M3).

**On large objects.**
- **The 1 GB figure is right; its cause is not the header.** It is the card table, which must sit before the object
  inside its first 2 MiB, on 32-bit and 64-bit machines alike (*Where we are*, E5). Moving the table removes it for
  -0.20% of the bootstrap's instructions at the default tiering, +0.40% with the JIT off (D4). Behind it is the 32-bit
  length: 4 GiB strings, 32 GiB arrays.
- **"2-3 GB on 32-bit nearly free"** is half right. 2 GB is free early in a run: a 32-bit process here gets a single
  mapping of 2.7 GB at start, 2.2 GB after 512 MB, 1.4 GB after 1.5 GB. 3 GB is not to be had in one piece (E5; D7).
- **1 TB needs a length escape,** which touches about 120 sites (E6), costs +0.18% on the bootstrap with the table
  move (E4), and has been run here on objects up to 10 GB, 13 GB in all. Its pointer arrays past 2^32 elements cannot
  be run on this machine; the owner's run is the first test (B07). Some aarch64 kernels give a process only 512 GiB.

**On limits as exceptions.**
- **Only where the engines can raise.** A primitive that refuses before acting can raise `Size` exactly on every engine
  (E7: 108 of 108). An allocation inside ordinary code cannot: it is not a raise point. The equality budget need not
  become one: once the walk is near-linear there is nothing left to raise for, and a `Size` from `=` would name no
  size the program asked for (D1 removes the budget instead).
- **Real memory exhaustion is not a limit the VM sees.** Linux grants reservations of 64 TiB on a 31 GB machine (E5);
  without a limit of the VM's own, an over-large program is killed by the kernel while filling its memory, and may
  take another process with it [inferred, not provoked]. An exception for it needs a limit of the VM's own,
  `--heap-limit` (D8: the owner keeps no default).
- **Asynchronous exceptions by default would be dangerous:** `handle _ =>` swallows them, and rhc's catch-all would turn
  ruling 58's status 2 into a bottom (E7 provoked exactly that). They are the program's choice, by its own call (D6).

**What it leaves open, found on the way.** `--stack-size` bounds the values, the frames and the handlers each, not
their sum: a runaway recursion at the default 1 GiB reached 3.5 GiB resident (E7). Images keep the smallest equality
budget ever given, so no saved world can be without one (E2). IntInf's budgets end the VM where they could raise (D9).
Windows commits whole mappings (D10). *Appendix: defects* lists all 26.

## Where we are

Everything here is master `50dc48a43`, read in `.worktrees/ll-base`. *Appendix: every limit* lists each limit with its
default, its place and what exceeding it does (E6); this section explains the four the brief names, and how the
runtime stops.

### Polymorphic equality and its budget

**One walk serves every engine.** `values_equal` (`runtime/runtime.c:171-250`) compares two values with an explicit
worklist. The register interpreter decides the easy cases first in `fast_equal` (`runtime/register/fastprim.h:39-52`):
immediates, the same pointer, kinds that differ, strings, refs and arrays. The JIT does the same inline and calls the
walk through `jit_h_values_equal` (`runtime/register/jit/emit.c:306-340`, `jit/compile.c:463`). runeopt's code decides
two immediates inline and calls `p_poly_eq` (`src/opt/x64.sml:239-242`, `runtime/prims.c:106`). So there is one
algorithm and one budget [read].

**What a step is.** Every value pair the walk visits costs one step, an immediate included (`runtime.c:178-182`). A
string is one step whatever its length: it is compared with `memcmp` (`:200-202`). Refs, arrays, byte arrays, real
arrays, closures and exception constructors compare by address (`:203-204`). The same pointer on both sides ends that
branch at once (`:197`). The budget is per call: `--equality-work N`, default 1,000,000 (`runtime/main.c:17,136-137`,
`runtime/vm.h:514`). Exceeding it is `vm_limit`: a message, a trace, exit status 2 (`runtime.c:69-74`), which no SML
handler can catch.

**A second limit hides behind it.** The worklist holds one entry for each object entered through a field that is not
its last. Past 65,536 such entries the walk stops with "equality exceeds 65536 pending comparisons" (`:211-214`), also
status 2. A list costs nothing here, since its tail is the last field; a structure nested more than 65,536 deep
through an earlier field does: a snoc list, a left-associated syntax tree. No workload measured came near it: the
deepest was 34 (E1). The worklist is
`malloc`'d outside `--heap-limit` and its failure is reported as a VM bug (`vm_fatal`, `:219-223`).

**The walk cannot loop.** An immutable SML value cannot be cyclic: a cycle must pass through a ref, an array or a
closure, and those compare by address. `val rec` binds only functions. So the budget catches no infinite loop; it
bounds time. E1 asks whether anything lazy (rhc's knot-tied values, indirections short-cut by the collector) can make
an immutable cycle the walk would follow [read].

**What the budget actually bounds.** Steps are not bytes, and not objects either. A tree costs about a step per field,
so a budget counted in words of the heap would never fire on one [inferred]. A value whose parts are shared costs one
step per *path*: `tests/lang/rt.equality_work-limit.sml` builds `Node (t, t)` twenty deep twice, 21 distinct objects a
side, and the walk visits 2^21 - 1 pairs. Thirty deep is 31 objects, about 720 bytes a side, and 2^31 steps. A budget
of 1G, or of the heap's size, still stops that program, and a large tree passes under either. Two callers in the
repository pass 2e9, though E1 finds that neither needs it [read; the counts are E1's].

**Images keep the smallest budget ever given.** A saved image records the budget, writing 1,000,000 where none was
given (`runtime/image.c:201`); a restore takes the smaller of the image's and the flag's (`:615-623`; the comment at
`:619-621`: "a restore cannot relax a limit supplied by this process"). An image saved without the flag is held at 1M
for good, and no flag can raise it. A forked world inherits the budget (`:976`).

**-O2 compiles most `=` with no budget at all.** Since 2026-10-12 an `=` at a ground datatype or tuple type of at most
256 nodes is a call of an equality function made for that type (`lib/compiler/core/simplify.sml:296-310`, `eqBound`
`:346`). That is compiled code, which the budget does not see, and it recurses on the VM's stack. The same program can
end with status 2 at `-O1`, the default, and run at `-O2`. `rt.equality_work-limit` is compiled at `-O1` for this
reason (`tests/lang/rt.equality_work-limit.cargs`; `docs/language.md:215`; `docs/plans/performance.md:1802-1806`).

**The budget is pure in the compiler's eyes.** `poly_eq` is declared with `effects = []` (`src/isa/prims.sml:22`) and is
among the primitives the middle end may drop when nothing uses the result (`lib/compiler/backend/prims.sml:449-452`).
A primitive wrongly called pure is a miscompilation (`src/isa/isa.sml:91-107`). An exception from the budget would
vanish with a comparison the compiler dropped, and would name no size the program asked for.

**Who overrides it, and why.**

| Where | Budget | What compares | Source |
|---|---|---|---|
| `Makefile:476` (`ORACLE`, the LSP oracle) | 1e9 | answers of the oracle, probably one `=` on whole `string list`s (`tools/lsp/oracle.sml:260`) | `ac9fa2908`, no reason given |
| `Makefile:2253` (`bin/rune-hs-syntax`), `tests/runner/hssyntax.sml:108` | 2e9 | a whole file's syntax tree, `tree = tree2` (`tests/hs/syntax/driver.sml:128`) | `f6df4a7b8`, no reason given |
| HOL4's `tools-rune/configure.sh` (the fork in `corpus/hol4/HOL`) | 1e9, written into `buildheap.img` | `Term.identical` on the Milawa core term | `corpus/hol4.md:227-234` |
| `tests/runner/tools.sml:1131-1139` | 10, 1000, 1 | the budget itself, across save and restore | deliberate |

`lib/compiler/syntax/incremental.sml:92-93` was rewritten in `476e125b7` to compare token keys one by one, because "past
the VM's budget for one comparison the process aborts". The budget arrived in `fd101794e` (2026-10-01, "Preserve
Astra compiler checks, resource limits and regressions") with the worklist; no commit, test or document records a bug
it caught [read].

### The compile-time budgets

`--type-work` bounds type inference and, separately, the translation of types, per top-level declaration
(`lib/compiler/elab/types.sml:40-62`, reset at `elab/elaborate.sml:2826` and
`lib/compiler/core/translate.sml:442,946`). Its default is 50,000,000 steps (`types.sml:44`), raised from 10M in
`423057479` because MLton's `BASIS_EXTRA`, one declaration, needs about 21M. Exceeding it is an ordinary located
compile error, "type inference exceeds N steps", exit 1. Inference is DEXPTIME-complete, which is why it stays a
budget (`docs/plans/performance.md:1370,1690-1697`). `--match-work` bounds match analysis at 1,000,000
(`lib/compiler/elab/exhaust.sml:11`), with a fixed depth of 512 that no option changes (`:23`). `--functor-budget`
(1,000,000, `lib/compiler/core/expand.sml:38`) is not an error: past it an application stays a call. All three are in
the unit cache's key since `089daa847` (`lib/compiler/driver/unitcache.sml:164-167`), so a non-default value drops the
frozen Basis layer. The option parser accepts 1 to 1,000,000,000 for `--type-work` and `--match-work` and nothing else
(`src/driver/options.sml:396-397,441-449`), so those budgets can be neither larger nor off; `--functor-budget` takes
any count (`:392-394`).

The overrides are all at 1e9 and all for MLton's 606 files: `scripts/gc-eval.tsv:100`,
`tools/measure/perf-units.sml:40`, `tests/runner/mltonincremental.sml:45`, `tests/runner/layerchecks.sml:87`,
`docs/performance.md:495,599`. They date from `4d88489a0` (2026-10-07), before the default became 50M; nothing records
a declaration of MLton's above 50M. HOL4's closure through the language server needed no override
(`docs/plans/build-system/build-system-v2.md:4206,4252`). E3 measures whether any still is needed. Lower values in the
tests are deliberate (`tests/errors/err.ty_astra-inference-limit.cargs`, 10M, so that the error comes in seconds on
slow hosts; `tests/runner/tools.sml:603-630`, `tests/runner/incremental.sml:259`,
`tests/runner/cacheflags.sml:79-83`; its `:84` pins `--match-work`'s default).

### Objects and the heap

**The header** is eight bytes on every machine: a kind byte (four bits of kind, four of the collector's), a spare byte
kept for a descriptor of raw fields, a 16-bit constructor tag, and a 32-bit `len` that counts fields, or bytes for a
string (`runtime/value.h:111-120`). A value is a 64-bit word on every build, the 32-bit ones included (`value.h:49`),
and `Int` has 63 bits everywhere but under `RUNE_INT64` (`lib/basis/int.sml:12-19`, `Makefile:1098-1117`). The
heap-layout roadmap gave the spare byte and the kind byte's spare half to a raw-field descriptor and the collector
(`docs/plans/heap-layout.md:4177-4196`, D4 A); the 32-bit plan foresees a 12-bit length whose all-ones value says the
length follows (`docs/plans/32-bit-vm.md:24-29`).

**What the 32-bit `len` allows.** A string or byte array of 4 GiB - 1 bytes; a pointer array of 2^32 - 1 fields, 32 GiB.
`vm_alloc` takes a `uint32_t` length (`runtime/vm.h:697-700`) and the primitives cast to it. The JIT stores, loads and
compares lengths 32 bits wide (`runtime/register/jit/masm.c:1676,1693,1729,1773-1782`); its bounds check compares the
64-bit index with the zero-extended length, which is right up to 2^32 - 1 (`emit.c:180-186`). runeopt's templates are
32-bit too (`src/opt/x64_layout.sml:258,330-339`), and so is the image (`runtime/image.c:146,519`). On a 32-bit machine
`obj_payload_bytes` multiplies a 32-bit length by eight in a 32-bit `size_t` (`value.h:426-431`), which wraps at
2^29 fields: harmless at today's caps, a heap overflow once they rise.

**What actually stops a large object: the card table.** The heap is made of chunks of 2 MiB aligned to their size
(`runtime/gc/gc.h:56`); an object's chunk is found by masking its header's address (`chunk_of`, `gc.h:95`). The write
barrier marks a card for every 512 bytes and a dirty byte for every 32 KiB, both indexed from the chunk's base, the
cards at a fixed offset of 128 bytes (`gc_remember`, `gc.h:239-244`; the JIT's barrier, `masm.c:1794-1830`; runeopt's,
`src/opt/x64_layout.sml:313-326`). An object larger than half a chunk gets a mapping of its own (`chunk.c:65-77`), but
its cards and dirty bytes must still sit in front of it, inside the first 2 MiB, or its header would mask to the wrong
place (`runtime/gc/chunk.c:14-24`, from `2dea043b3`, 2026-10-22). The prefix grows by 1/512 of the mapping, so the
largest object is 1,014,845,440 bytes with its header, in a mapping of 1,055,064,064 [read; E5 confirms by running].
The limit is the same on 32-bit and 64-bit machines. Behind it are the 32-bit offsets of the chunk header's tables,
which cap a mapping at 4 GiB (`chunk.c:39,74`; `gc.h:69-77`), and then the 32-bit `len`.

**A one-object mapping carries every table.** After the payload it keeps tables sized for any use of a chunk: crossing
maps, units and their marks, an object-start bitmap of one bit per eight bytes, lines and blocks for the non-moving
spaces (`chunk.c:26-34`). They cost 3.6% of the mapping [read], and at 1 TB the bitmap alone would be 16 GiB of
address space [inferred]. The large-object space also writes a 16-bit entry for every 4 KiB of an object when it
places it (`gc/los.c:20,36`): 512 MiB of writes for 1 TB. On Linux mappings are reserved with `MAP_NORESERVE`
(`runtime/sys/sys_posix.c:1741`), so untouched tables cost nothing; Windows commits the whole mapping
(`runtime/sys/sys_win.c:4173-4182`). Strings, byte arrays and real arrays hold no pointers and need no cards at all.

**How much a heap may hold.** On a 64-bit machine the heap may grow to `SIZE_MAX - SIZE_MAX/4` (`gc/copy.c:461-464`):
the machine's memory. On a 32-bit one, 3 GiB, with a 2 GiB guard on a single mapping (`chunk.c:71`); 3,079 MiB of live
data has been measured (`docs/runtime.md:1016`). `--heap-limit` is unlimited by default and is enforced in one place,
after a collection (`gc/copy.c:581`).

### The Basis's caps

| Structure | `maxLen` / `maxSize` | Where |
|---|---|---|
| `Array`, and the monomorphic arrays built on it | 100,000,000 | `lib/basis/array.sml:8`; `mono_array_fn.sml:10` |
| `Vector`, the monomorphic vectors on it, `WideString` | 100,000,000 | `vector.sml:7`; `mono_poly_vector_fn.sml:11`; `widestring.sml:15` |
| `CharArray`, `Word8Array` | 100,000,000 | `byte_array_fn.sml:18` (its comment, `:15-17`: "the VM would hold more") |
| `RealArray`, `RealVector` | 100,000,000 | `mono_real.sml:10` |
| `String`, `CharVector`, `Word8Vector` | 1,073,741,823 (2^30 - 1) | `string.sml:10`; `mono_vector_fn.sml:9` |
| `Array2` and its monomorphic forms | rows times columns at most `Array.maxLen` | `array2.sml:26`; `mono_array2_fn.sml:14` |
| `StringCvt.padLeft`/`padRight` | 2^30 - 1, a literal of its own | `stringcvt.sml:27` |

The runtime checks the same numbers again and raises `Size` above them: `MAX_STRING` (`runtime/prims.c:56`) in
concatenation, `implode`, reads and `bytes_new`; 100,000,000 in `array_new` (`:1737`), the list conversions (`:1763`),
vector concatenation (`MAX_VECTOR`, `:1793`) and real arrays (`MAX_REALS`, `:2949`). None depends on the machine.
The compiler leans on the caps too: its pickles stop at `CharArray.maxLen` (`lib/compiler/util/pickle.sml:20-29`).

Three of these are wrong today [read; E5 runs them]:
- **`String.maxSize` is larger than the heap's largest object.** A string between 1,014,845,433 bytes and 2^30 - 1
  passes the `Size` check and then ends the VM with "runevm: out of memory" (`chunk.c:22`). `bytes_new` accepts the
  same (`prims.c:2958`).
- **The whole-file primitives neither check nor fail cleanly.** `read_all` and `read_line` grow their buffer with an
  unchecked `realloc` and cast the length to 32 bits (`prims.c:1919-1950`): past 1 GB the VM ends, past 4 GiB the
  string silently has the wrong length. The Basis's `TextIO.inputAll` does not reach them: `StreamIO` reads in chunks
  and joins them with `V.concat` (`lib/basis/streamio_fn.sml:172-177`), which raises `Size` above `maxSize` and ends
  the VM between the object cap and `maxSize`. Programs that name `_prim "input_all"` or `"file_read_all"` reach them
  (E6).
- **Silent clamps:** `utf8_decode` caps its count (`prims.c:1869`), and `RuneRuntime.randomBytes` clamps its length to
  2^30 - 1 (`:2802`); the object cap hides the second today, as a status 2 from 1,014,845,433 bytes up (E6, E5).

The equality budget meets the caps too: `=` on two vectors costs a step per element, so two equal `int vector`s of
more than about a million elements end the VM at `-O1` today (E8's B11).

### How the runtime stops, and what it raises

**Ways to stop.** `vm_fatal` (`runtime/runtime.c:43-62`) prints the pc, the function and a trace and exits 2; it is
meant for a wrong VM or wrong bytecode (`docs/runtime.md:777-781`), yet about thirty `malloc` failures in the
primitives report themselves through it. `vm_limit` (`runtime.c:69-74`) is for limits: the equality budget, the heap
limit (`gc/copy.c:581`), IntInf's budgets (`runtime/intinf.c:291,361,374` and others). `stack_overflow`
(`runtime.c:75-78`) is one line; the stack is capped at 1 GiB by default (`:67`, `--stack-size`). The chunk
allocator's `out_of_memory()` (`gc/chunk.c:9-12`) and its copies in the collectors and the JIT print "runevm: out of
memory". Three calls of `abort()`, two in the JIT's assembler and one in IntInf (`register/jit/masm.c:95-98,1619`;
`intinf.c:343-345`), a SIGABRT the status table (`docs/runtime.md:766-781`) does not list. File-descriptor exhaustion
is not among them: `file_open` returns `NONE` and the library raises `Io` (`prims.c:1984-1986`). E7 classifies every
site.

**How C raises an SML exception.** The VM makes the built-in exceptions at start (`runtime.c:352-353`); a primitive
raises one with `raise_with` (`prims.c:60-63`), which calls `vm_raise_builtin` (`runtime.c:309-316`), which *allocates*
the exception value before `vm_raise` unwinds to the handler (`:268-307`). Every engine continues correctly after a
primitive that raises: the stack interpreter reloads the pc (`stack/interp_cases.h:340-353`), the register interpreter
goes to `RAISED` (`register/reg_cases.h:228-256`, `register/interp.c:123-128`), the JIT's helpers return the handler's
code or hand over to the interpreter (`register/jit/compile.c:283-301,410-413,490-502`), and runeopt's code goes through
`native_unusual` (`runtime/native/native.c:255-261`). `p_array_new` is the model of a sound limit: it checks the length
before it allocates and raises `Size` (`prims.c:1734-1741`).

**Where a raise is not sound today.** Only three register instructions are raise points: `PRIM`, `PRIMPUSH` and
`RAISE` (`register/regops.h:391`). Liveness keeps what a handler needs live at those, at calls and at backward jumps
(`register/live.c:104-110`), and nowhere else. An allocation in `TUPLE`, `CON`, `CLOSURE` and the rest is not a raise
point, so raising there could enter a handler with stale registers [read: tier 2 writes back only the registers live
at the pc, `masm.c:1040-1052`]; a deliberately wrong prototype that raised at `TUPLE`s did not show it on three engines
(E7). The JIT's allocation slow path has no way to raise
(`compile.c:819-832`), and tier 2 boxes a number in the middle of writing registers back (`masm.c:1100-1126`). About
170 C call sites assume an allocation succeeds, some after a side effect (`file_open` opens the file, then allocates,
`prims.c:2001`). There is no `setjmp` anywhere in `runtime/`.

**The precedent for an asynchronous exception.** Since `0dd79e335` a program that calls `Runtime.catchInterrupt` gets
`SML90.Interrupt` on Ctrl-C. The signal handler only sets a flag (`runtime.c:105-117`); the engines poll at calls and
backward jumps (`stack/interp.c:48`, `register/interp.c:63-87`, the JIT's `SLOW_INTERRUPT`, `compile.c:766-799`), which
are exactly the points where liveness keeps a handler's state. runeopt's code does not poll (`docs/runtime.md:838-839`).

### rhc

rhc, the Haskell 98 compiler, runs on the same runtime. Its `main` runs under a catch-all handler that prints
`rhc: bottom: NAME: MSG` and exits 1 (`lib/language/haskell/coretomid.sml:1770-1790`). Running out of stack is not
bottom in its reading of the Report: ruling 58 keeps it the VM's status 2 (`tests/hs/readings.md:302-308`;
`docs/plans/language/haskell98.md:6134-6160`, D18), and `tests/hs/lang/std.eq.neither_loops` pins it. An exception for
stack or heap exhaustion that rhc's catch-all could see would turn that status 2 into status 1.

## What the implementations do

Agent B read the sources under `/home/ruud/reference` (MLton, SML/NJ 2026.2 and 110.99, Poly/ML 5.9, MLKit, OCaml 4.14
and 5.5, GHC, Chez Scheme 10.4, HotSpot, Go), two papers and the SML Basis Library's own words; nothing was run. The
.NET runtime is not in the reference tree (its `dotnet` directory is the VMR without `src/runtime`): its rows rest on
Microsoft's documentation and one copy of a constant, and say so. Paths below are under `/home/ruud/reference/`.
Every entry is [read] unless it carries another marker; arithmetic on read constants is [inferred]. References are
in `results/S/refs.md`.

**What the Basis Library says.** `General.Size` is "the exception indicating an attempt to create an aggregate data
structure (such as an array, string, or vector) whose size is too large or negative"; `Array.maxLen` is "the maximum
length of arrays supported by this implementation. Attempts to create larger arrays will result in the Size exception
being raised" (Gansner and Reppy, *The Standard ML Basis Library*, General and ARRAY). The specification asks Size
above `maxLen`; it does not say what happens below it when memory runs out, so a primitive that refuses a length below
`maxLen` with Size is within the words of `General.Size` [inferred].

### The longest array and string

| System | Arrays, 64-bit | Strings, 64-bit | 32-bit | How the value is made | Above it |
|---|---|---|---|---|---|
| Rune today | 100,000,000 (`lib/basis/array.sml:8`, `vector.sml:7`) | 1,073,741,823 (`string.sml:10`) | the same | literals in the Basis | `Size`; the runtime's object cap is lower (*Where we are*) |
| MLton | 2^31-1 with the default `int`; 2^63-1 under `-default-type int64` | = `maxLen` (`basis-library/text/string.sml:33`) | 2^31-1 | the smaller of `Int.maxInt` and the sequence index's (`basis-library/arrays-and-vectors/sequence0.sml:48-69`; `mlton/control/control-flags.sml:283`) [inferred values] | `Size` (`sequence0.sml:75-78`) |
| SML/NJ (both lines) | 2^56-1 | 2^56-1 | 2^24-1 = 16,777,215 | `(1 << (63 - 7)) - 1`, the descriptor's length field (`smlnj/system/smlnj/init/target64-core.sml:135-151`; `smlnj-legacy/base/system/smlnj/init/target32-core.sml:136-151`) [inferred values] | `Size` (`target64-core.sml:153-155`) |
| Poly/ML | 2^56-1 words | 2^59-16 bytes | 2^24-1 words, 2^26-8 bytes (also 32-in-64) | runtime calls at load, `PolyGetMaxAllocationSize` and `PolyGetMaxStringSize` (`polyml/basis/LibrarySupport.sml:133-140`; `libpolyml/process_env.cpp:317-330`; `globals.h:222-261`) [inferred values] | `Size`, at `len >= maxLen`: one short of the specification (`basis/Array.sml:55-72`) |
| MLKit | 2^38 | 2^38 | (native backend is 64-bit only) | literals (`mlkit/basis/Initial.sml:60-62`) | `Size` (`basis/polytable.sml:36-46`) |
| OCaml 4 and 5 | 2^54-1 (`Sys.max_array_length`) | 2^57-9 | 4,194,303 and 16,777,211 | from the header's size field (`ocaml5/stdlib/sys.ml.in:50-52`; `ocaml4/runtime/caml/mlvalues.h:153-158`; `ocaml5/runtime/caml/mlvalues.h:144-155,203-206`) [inferred values] | `Invalid_argument "Array.make"`, `"Bytes.create"` (`ocaml5/runtime/array.c:208,235`; `str.c:75-76`) |
| GHC | no library maximum; an object of 2^31 blocks of 4 KiB (8 TiB) or more, or above `-M`, fails [inferred] | the same (`ByteArray#`) | | `ghc/rts/sm/Storage.c:1093-1113` | `HeapOverflow`, raised in the allocating thread (`rts/PrimOps.cmm:114-120`) |
| Chez Scheme | 2^60-1 | 2^60-1 | vectors 2^29-1, strings 2^28-1 | the header's length field and `most-positive-fixnum` (`ChezScheme/s/cmacros.ss:918-925,954-973`) [inferred values] | a condition, "not a valid vector length" (`s/prims.ss:395-398`) |
| HotSpot | about 2^31-1 elements (`int` length less the header) | `byte[]` (Latin-1) or fewer than 2^30 UTF-16 chars | | `java/jdk/src/hotspot/share/oops/arrayOop.hpp:140-156`; `java.base/.../StringUTF16.java:2033` | `OutOfMemoryError` "Requested array size exceeds VM limit" (`hotspot/share/oops/klass.cpp:919-931`) |
| .NET | `Array.MaxLength` 0x7FFFFFC7 (a copy: `dotnet/src/sdk/src/Dotnet.Watch/HotReloadClient/Utilities/ArrayBufferWriter.cs:22-24`); objects over 2 GB only with `gcAllowVeryLargeObjects` [read in the documentation] | strings keep the 2 GB object limit [documentation] | | | `OutOfMemoryException` [documentation, not the source] |
| Go | `maxAlloc` = 2^48 bytes | the same | 2^32-1 bytes | `golang/go/src/runtime/malloc.go:210-220` | a recoverable panic, "makeslice: len out of range" (`runtime/slice.go:26-30,101-115`) |

Every SML system but Rune and MLKit computes the limit from the word size or asks the runtime; MLKit's literal
(2^38) serves a 64-bit-only native backend. Poly/ML is the only one that asks at load time, the precedent for D5 B or
C. MLton's 2^31-1 comes from its default 32-bit `int`, not from its heap. The JVM's and .NET's limits are constants
too, fixed by their 32-bit `int` lengths.

### The largest object, and what bounds it

| System | Where the length lives | Large objects | What bounds one object |
|---|---|---|---|
| Rune today | `u32 len` in the header (`runtime/value.h:111-120`) | own mapping above `CHUNK_ROOM/2` | the per-object card prefix in a 2 MiB chunk: 1,014,845,440 bytes (*Where we are*, E5) |
| MLton | a separate length word, 32 or 64 bits (`mlton/runtime/gc/sequence.h:13-28`); the header holds no length (`object.h:36-44`) | sequences of 1 MiB or more go to the old generation (`sequence-allocate.c:49`, `init.c:286`) | `size_t` overflow, then `die` "Unable to allocate sequence" (`sequence-allocate.c:28-40,119-121`) |
| SML/NJ | the descriptor above 7 tag bits (`smlnj/runtime/include/tags.h:40-42,120-122`) | over 512 words, straight into a generation-1 arena after a collection (`include/ml-limits.h:56-58`; `gc/ml-objects.c:300-326`) | memory; the loop counter there is an `int` over a `Word_t` length (`ml-objects.c:308`) [inferred: wrong past 2^31] |
| Poly/ML | the length word's low 56 (or 24) bits, flags in the top byte (`libpolyml/globals.h:222-261`) | allocated apart from the segments when larger than one | `Size` from the allocator itself above `MAX_OBJECT_SIZE` (`run_time.cpp:70-88`) |
| MLKit | the tag word above 6 bits (`mlkit/src/Runtime/Tagging.h:20,48`) | larger than a region page: `malloc`'d (`Region.c:910-913`) | memory; `alloc_lobjs(int n)` takes an `int` (`Region.c:757-768`) [inferred: wrong past 2^31 words] |
| OCaml 4 and 5 | 54 bits of the header (fewer under OCaml 5's reserved bits) | OCaml 5: a plain `malloc` | the size field |
| GHC | the block group | an object of 80% of a 4 KiB block or more gets its own group (`rts/include/rts/storage/Block.h:63`) | fewer than 2^31 blocks, and `-M` (`Storage.c:1093-1113`) |
| HotSpot | an `int` | | `max_jint` less the header, "parts of the code ... uses an int for passing around the size (in words) of an object" (`arrayOop.hpp:148-153`) |

Only Rune ties the largest object to a card table's layout; the others are bounded by their length field, by `int`
arithmetic in places (HotSpot by design; SML/NJ and MLKit by what look like slips), or by memory.

### When the heap runs out

| System | Default limit | What happens | A program can catch it |
|---|---|---|---|
| Rune today | none (`--heap-limit`; mappings `MAP_NORESERVE`, `runtime/sys/sys_posix.c:1741`) | over `--heap-limit`: "heap limit exceeded", status 2 (`runtime/gc/copy.c:581`, `runtime.c:69-74`); without it the OOM killer | no |
| MLton | none hard; sizing aims at half the physical memory (`ram-slop` 0.5, `mlton/runtime/gc/init.c:295,366`); `fixed-heap`, `max-heap` | `die` "Out of memory with max heap size", status 1 (`heap.c:124-135`; `runtime/util/die.c:10-18`) | no |
| SML/NJ | none | `Die` "unable to allocate minimum size" (`smlnj/runtime/gc/flip.c:158-168`; `kernel/error.c:55-66`) | no |
| Poly/ML | 80% of physical memory (`libpolyml/heapsizing.cpp:146-156`) | "Run out of store - interrupting threads": `Interrupt` raised in every thread that accepts broadcasts, the main thread among them; a second failure exits (`processes.cpp:1018-1049`, `:1305-1312`) | yes, as `Interrupt`, always on |
| MLKit | none | `perror` and `exit(-1)` (`mlkit/src/Runtime/Region.c:808-814`) | no |
| OCaml 4 and 5 | none | `Out_of_memory`, raised where a major-heap allocation fails (`ocaml4/runtime/memory.c:510-520`; `ocaml5/runtime/memory.c:422-429`); a fatal error during a minor collection (`ocaml5/runtime/minor_gc.c:155-160`). Documented "Not reliable for allocations on the minor heap" (`ocaml5/stdlib/stdlib.mli:80-83`) | yes, synchronous, unreliable |
| GHC | `-M` off (`ghc/rts/RtsFlags.c:162`) | past `-M`, `HeapOverflow` thrown asynchronously to the main thread (`rts/Schedule.c:2044-2056`); an array past it, `HeapOverflow` in the allocating thread; the OS refusing memory ends the program (`rts/posix/OSMem.c:271-275`); uncaught, status 251 (`ghc-internal/.../TopHandler.hs:197-199`) | yes, opt-in by `-M` |
| Chez Scheme | none | "out of memory" and `abort()` (`ChezScheme/c/segment.c:84-87`; `c/scheme.c:1013-1018`) | no |
| HotSpot | `-Xmx` = 25% of physical memory (`hotspot/share/gc/shared/gc_globals.hpp:271`) | `OutOfMemoryError` "Java heap space" at the allocation (`gc/shared/memAllocator.cpp:113-135`), from preallocated error objects (`memory/universe.cpp:139-153`) | yes, synchronous |
| .NET | none | `OutOfMemoryException` [documentation] | yes |
| Go | none | `throw("out of memory")`: "fatal error", not recoverable (`runtime/mcache.go:255-260`; `panic.go:1236-1243`) | no |

Three designs: abort (MLton, SML/NJ, MLKit, Chez, Go), a synchronous exception at the allocation (HotSpot always;
OCaml on the major heap, unreliably), an asynchronous one (GHC only past an explicit `-M`; Poly/ML always, as
`Interrupt`). Of the systems that raise, Poly/ML and HotSpot are the two whose exception comes from a limit of their
own, derived from physical memory; OCaml's and .NET's come only when an allocation fails, which under Linux's overcommit
rarely happens before the kernel kills the process [inferred].

### When the stack runs out

| System | Limit | What happens |
|---|---|---|
| Rune today | `--stack-size`, 1 GiB (`runtime/main.c:18,146-147`) | "stack overflow", status 2 (`runtime/runtime.c:75-78`) |
| MLton | none; the stack is a heap object, grown by doubling (`mlton/runtime/gc/garbage-collection.c:52-70`; `init.c:296`) | heap exhaustion [inferred] |
| SML/NJ | none: continuations are heap closures (`smlnj/compiler/CPS/clos/closure.sml:597`) [inferred from the design] | heap exhaustion [inferred] |
| Poly/ML | per thread, unlimited by default (`libpolyml/processes.cpp:1311`); grows by doubling | "Unable to increase stack - interrupting thread", `Interrupt` raised whatever the thread's interrupt mode (`run_time.cpp:293-327`) |
| MLKit | the C stack, its soft limit raised to the hard one (`mlkit/src/Runtime/Runtime.c:60-70,390-393`) | a segmentation fault [inferred: the handler is commented out] |
| OCaml 4 | native: the system stack; bytecode 1M words (`ocaml4/runtime/caml/config.h:199`) | `Stack_overflow` from a SIGSEGV handler when the fault is in OCaml code (`ocaml4/runtime/signals_nat.c:198-251`), else a crash; bytecode `Stack_overflow` (`stacks.c:52-55`) |
| OCaml 5 | its own stacks, 128M words = 1 GiB (`ocaml5/runtime/caml/config.h:185-189`) | `Stack_overflow`, also when a larger stack cannot be allocated (`runtime/fiber.c:484-507`) |
| GHC | `-K`, 80% of physical memory (`ghc/rts/RtsFlags.c:139-148`) | `StackOverflow`, an asynchronous exception the thread throws to itself, deferred while masked (`rts/Threads.c:553-580`; `rts/RaiseAsync.c:97-106`); uncaught, status 2 (`TopHandler.hs:193-195`) |
| Chez Scheme | none; segments on the heap, the old part turned into a continuation (`ChezScheme/c/schsig.c:224-228`; `s/cmacros.ss:2162-2166`) | heap exhaustion |
| HotSpot | 1 MB a thread (`hotspot/os_cpu/linux_x86/globals_linux_x86.hpp:32`) | `StackOverflowError` from the yellow guard zone; the red zone crashes the VM (`hotspot/share/runtime/stackOverflow.hpp:142-154`) |
| .NET | the thread's stack | the process ends; "You can't catch a `StackOverflowException`" [documentation] |
| Go | 1 GB a goroutine (`runtime/proc.go:158-173`) | "fatal error: stack overflow" (`runtime/stack.go:1198-1208`) |

### Structural equality

| System | How | Budget | Sharing (DAGs) | Cycles |
|---|---|---|---|---|
| Rune today | one C walk, `values_equal` (`runtime/runtime.c:171-249`); at `-O2` generated functions | 1,000,000 steps and 65,536 pending, then status 2 (`runtime.c:174-181,212-214`) | same-pointer shortcut only: exponential on a DAG | not reachable (refs and arrays by address) |
| MLton | a generated function per type (`mlton/mlton/ssa/poly-equal.fun:16-34`) | none | "Deep equality always does an eq test first" (`:32`) | refs, arrays by address (`:400-403,427-428`) |
| SML/NJ | generated code to depth 10, else `polyequal`, written in SML (`smlnj/compiler/FLINT/trans/pequal.sml:285-287,394-400,410-432`; `system/smlnj/init/target64-core.sml:229-286`) | none (the 10 bounds code size) | pointer test first | refs, arrays by pointer (`target64-core.sml:274-275`) |
| Poly/ML | equality functions passed with the types (`polyml/mlsource/MLCompiler/TYPEIDCODE.sml:55-61`) | none | pointer test for datatypes of several constructors (`:840-842`) | refs by pointer (`:653-654`) |
| MLKit | generated per type (`mlkit/src/Common/Flags.sml:44-45`); fallback, a recursive C walk (`src/Runtime/Runtime.c:249-305`) | none | pointer test for recursive datatypes (`src/Compiler/Lambda/EliminateEq.sml:428-436`) and in the walk (`Runtime.c:257`) | refs by address |
| OCaml 4 and 5 | an iterative C walk with its own stack (`ocaml5/runtime/compare.c:28-33`) | the stack: 1,048,576 entries, then `Out_of_memory` (`:50-57`) | no shortcut for `=` (only for `compare`: `:139-142`; `ocaml4/runtime/compare.c:320-326`) | "may not terminate" (`ocaml4/stdlib/stdlib.mli:125-127`); OCaml 5 polls every 1,024 steps (`ocaml5/runtime/compare.c:40`) |
| GHC | derived `Eq`, per type (`ghc/compiler/GHC/Tc/Deriv/Generate.hs:218`) | none | none | the program's |
| Chez Scheme | Adams and Dybvig: a walk of 200 steps, then a tree walk interleaved with union-find (`ChezScheme/s/5_1.ss:31-34,111-126,357-361`) | none | near-linear | terminates |

No implementation has an equality budget. The only bound anywhere is OCaml's walk stack, a million entries (Rune's
pending cap is 65,536), and it ends in a catchable `Out_of_memory`, not an abort. Every walk but Chez's is
exponential on shared DAGs; Chez is the only one built to be near-linear on them, and its fast phase is of random
length, which Rune would make fixed for reproducible counts.

### Bignums

| System | Representation | Limit | Past it |
|---|---|---|---|
| Rune today | GMP | `--intinf-max-bits` 134,217,728 bits, GMP memory 256 MiB (`runtime/main.c:79-80`) | status 2 |
| MLton | GMP writing into the heap, room reserved first (`mlton/basis-library/integer/int-inf0.sml:956-963`) | `INT_MAX` limbs (`runtime/gc/int-inf.c:121`) | heap exhaustion [inferred] |
| SML/NJ | SML lists of 62-bit digits (`smlnj/system/smlnj/init/target64-core-intinf.sml:12-18`) | none | heap exhaustion [inferred] |
| Poly/ML | GMP's `mpn` on Poly/ML cells (`polyml/libpolyml/arb.cpp:83-84`) | `MAX_OBJECT_SIZE` | `Size` (`run_time.cpp:75-76`); `pow` with a long exponent raises `Size` up front (`basis/IntInf.sml:117-125`) |
| MLKit | lists of 30-bit digits (`mlkit/basis/IntInf.sml:341-356`) | none | heap exhaustion [inferred] |
| OCaml | none in the distribution (Num removed, `ocaml4/Changes:5432`) | | |
| GHC | `ByteArray#` (`ghc-internal/.../Bignum/BigNat.hs:38`) | as arrays; sizes not checked for overflow (`Bignum/WordArray.hs:384`) | `HeapOverflow` [inferred] |
| Chez Scheme | 32-bit bigits | 2^58-1 bigits on 64-bit (`ChezScheme/s/cmacros.ss:958-963`) | a condition, "invalid bignum size request" (`c/alloc.c:1078-1082`); `expt` and shifts checked first, "out of memory" (`s/5_3.ss:1715-1718`) |

No system but Rune caps a bignum by a policy of its own: the others stop at their largest object, or at GMP's `int`
limb count (MLton: 2^31-1 limbs, 16 GiB [inferred]). Poly/ML and Chez raise for an over-long result, both by checking
the size before they compute.

### What it means for the decisions

- **D1.** No other implementation has an equality budget, and none aborts on a large comparison; OCaml's one bound is
  a million-entry stack that raises. Chez's union-find is the precedent for C. Adams and Dybvig, ICFP 2008, section
  3.2: the union-find walk makes at most l+1 calls for l edges, each `union-find` O(alpha(n)), so the whole is
  "effectively O(l)"; section 3.3: the plain walk "treats dags as if they were in their exponentially expanded tree
  forms", and they gave up running it on degenerate DAGs past depth 16 (Figure 11). The final algorithm (section 6,
  Figure 15) "is at worst about a factor of six slower than the minimum" of the plain walk and union-find, the worst
  case being long lists. Their bounds were `k0` = 400, `kb` = -40 (section 5, section 6); Chez now ships 200 and -20.
  The random restart (section 5) "reduces the likelihood of repeatedly tripping on worst-case behavior in cases where
  the sizes of the input graphs happen to be related to the chosen bounds in a bad way": a fixed schedule gives that
  up, which Rune's reproducible counts require.
- **D5.** Poly/ML takes `maxLen` from the runtime at load (B); MLton, SML/NJ, OCaml and Chez compute it from word
  sizes when their library is built, which a single bytecode across widths cannot do [inferred]; MLKit's literal is
  the only precedent for A. On 64-bit SML/NJ, Poly/ML, OCaml and Chez allow 2^54 or more; MLKit 2^38, Go 2^48 bytes,
  GHC objects below 8 TiB; MLton 2^31-1 (from its 32-bit `int`), the JVM and .NET about 2^31.
- **D6.** Size, or its equivalent, at the allocation that asks for too much is universal and synchronous: Size (the
  SML systems), `Invalid_argument` (OCaml), `OutOfMemoryError` (HotSpot), `HeapOverflow` in the allocating thread
  (GHC's large arrays), a panic (Go). Heap and stack exhaustion as exceptions split: synchronous where the runtime can
  stop at the allocation (HotSpot, OCaml's major heap), asynchronous where it cannot (GHC, Poly/ML). Marlow, Peyton
  Jones, Moran and Reppy (PLDI 2001, section 2) list resource exhaustion among the asynchronous exceptions: "since
  such exceptions can occur at almost any program point, it is natural to treat them as asynchronous", and make them
  safe only with scoped `block`/`unblock` and interruptible operations (section 5.1-5.3); GHC's own comment calls its
  heap overflow exception "neither reliable ... nor very usable" (`ghc/rts/Schedule.c:2044-2050`) and its
  documentation warns that a program can catch and ignore it and "greatly exceed" `-M`
  (`docs/users_guide/runtime_control.rst:923-928`). SML has no `block`; Poly/ML's always-on `Interrupt` is the one SML
  precedent for raising on exhaustion, and any `handle _ =>` swallows it [inferred], the reason the roadmap keeps
  asynchronous exceptions opt-in.
- **D8.** Poly/ML (80% of physical memory) and HotSpot (25%) derive a default heap limit; GHC, OCaml, MLton (a sizing
  target, not a limit), SML/NJ, Chez and Go do not. They are the two whose exhaustion exception is reachable
  before the kernel's OOM killer; OCaml and .NET raise only when an allocation itself fails [inferred].
- **D9.** No other system caps bignums by policy; where one raises (Poly/ML's Size, Chez's condition) it checks the
  size before computing, which is Rune's `vm_intinf_check` pattern (`runtime/intinf.c:289-292`).

**Not established.** The .NET runtime's source (not in the reference tree); Go's `GOMEMLIMIT` (soft, not read);
the JVM's and .NET's `BigInteger` limits; MLton's and Poly/ML's behaviour when GMP's own `malloc` fails (GMP's source is
not in the tree); whether SML/NJ's and MLKit's `int` counters are reachable in practice (a reading, not a run).

## The experiments

Eight experiments and a survey came before the writing, by five agents on 2026-11-28. The survey is reading; E6 is
reading but for a probe of the hosts and one reproducer; the rest ran.

**How they were gathered**
- **The tree.** Everything measures master `50dc48a43`. `.worktrees/ll-base` is the reference: built once and never
  modified, and every `path:line` here is against it. Each agent that changed Rune worked in a detached worktree of
  its own (`ll-q`, `ll-b`, `ll-h`, `ll-x`, `ll-a`), seeded from the reference's build.
- **The evidence.** Every number comes from a script kept with its raw output, under the drafts directory
  `~/.cache/claude-rune-drafts/lifting-limits/results/`. Within an experiment a bare file name is in that experiment's
  directory; each has a `README.md` that gives the command behind every file.
- **The claims rest on instruction counts:** `runevm --count` for bytecode and `perf stat -e instructions:u` for machine
  instructions, which is where the equality walk, the barrier and the collectors are. Seconds and cycles are
  indications: the machine is WSL2 with 16 hardware threads and 31 GB, shared with another campaign, and every timing
  names its load.
- **The prototypes** were throwaway, kept as patches (*Appendix: prototypes*). None lands as it stands.
- **The size of what ran.** Nothing larger than about 13 GB in all ran here, and no pointer array of more than 2^32
  elements. Larger claims are [inferred] until the owner's machine has run the kit (*Validating on the 1.5 TB
  machine*).
- **Marks.** [read] is from reading. [inferred] is reasoned and was not run. [estimate] is a judgement. [counted] and
  [timed, load L] ran.

**The flips.** The plan wrote down what would flip each experiment before it ran. The figures in the last column
are their sections', marked there: [counted], but E5's pauses, which are [timed, load 8.1-9.7].

| | What | By | Settles | What would have flipped it | Did it? |
|---|---|---|---|---|---|
| E1 | Equality on real workloads: steps, sharing, depth; which overrides are needed | Q | D1; the overrides | Real values visited many times per pair: sharing, not size | No: at most 1.58 visits a pair; HOL4's override is size |
| E2 | No budget, and union-find: their cost | Q | D1 | Union-find over 0.5% on the bootstrap or a heavy program | No: -0.007% on the bootstrap, at most +0.001% |
| E3 | The compile-time budgets on every workload in the repository | B | D2 | A workload past 50M of type work | No: 16.1M at most; but `--match-work` failed the other way: too low |
| E4 | Huge-object chunks and a length escape: their cost and correctness | H | D3, D4 | Either over 0.3% of the bootstrap's instructions | Chunks no (-0.20%); the escape alone yes, by 0.08%, and no in sum (+0.18%) |
| E5 | Today's caps, run; huge objects on the prototype; 32-bit | H | D4's details, D5, D7, D8, D10 | Minor pauses growing with a large array's size | No: flat from 0.8 to 10 GB |
| E6 | The audit: every narrowing, every pin; every limit | A | The milestones' scope; D3, D5 | None set | Its size: about 120 sites for the escape |
| E7 | Limits as exceptions on every engine | X | D6, D9 | A handler seeing a wrong value after a synchronous `Size` | No: 108 of 108 |
| E8 | The air-gap kit, made and checked at small scale | A | M9 and *Validating* | A kit unable to tell today's caps from the roadmap's | No: it fails exactly at today's caps |
| S | What the other implementations do | B | Every decision's precedents | None set | No flip; no other system has an equality budget |

### E1. What real comparisons need

**Question.** Do the comparisons of real workloads blow up on sharing, or are they only big? Which overrides of
`--equality-work` do the repository's workloads need? Can a value an SML program sees be cyclic without a ref, an
array or a closure on the cycle, so that a walk with no budget could run for ever? **Settles:** D1, with E2, and
which overrides go.

**How.** Agent Q, tree `.worktrees/ll-q`. `e1-instrument.patch` makes `values_equal` (`runtime/runtime.c:171-249`)
record, behind `-DRUNE_E1` and `RUNE_E1_LOG=file`, per call: its steps (the budget's count), its deepest worklist,
how often it compared the fields of a pair of objects, and how many DISTINCT pairs those were (a hash set per
call). Visits over distinct pairs is the sharing a walk that remembers pairs (E2's C) could exploit: 1 means none.
`RUNE_E1_UNLIMITED=1` lifts the budget and the pending cap to see a run through; otherwise the walk and its
verdicts are base's, and the bootstrap's output under it is byte-identical to base's [counted: a `cmp` of two
scratch outputs, which were not kept]. The VM is built by `mkvm.sh` with the Makefile's commands. Workloads, each
with its command in `README.md`:
- the bootstrap: `bin/rune.rbc` compiling `rune.build`, whole, no cache;
- the LSP oracle's walk run on `rune.build` (`Makefile:484-487`), all fifteen scenarios of
  `tests/lsp/oracle/rune.tsv` in three runs of 6, 5 and 4 scenarios (`oracle-chunks.sh`: 303, 184 and 136 s of
  wall, waiting for the campaign's slots included [timed]);
- hs-syntax: the shipped -O2 driver on the four commands of the tier's three quick jobs (errors, expansions and two
  generate runs, `tests/runner/hssyntax.sml:338-340`) and on `roundtrip`, five runs; the tier's mutants and budget
  jobs (`:341-342`) were not run; the driver compiled at -O1 on the round trip's 140 files, and at -O1 and at -O2
  on all 3,737 Haskell files in the repository;
- every smoke profile of `examples/benchmarks` (510) at -O1 and at -O2, and the 13 with the most walked calls at
  their normal profile;
- every program of `tests/lang` (379), and of `tests/basis` but its 112 signature checks (`*_sig.sml`): 128 of the
  240 that E3 compiles;
- a proxy for HOL4's `milawa_coreTheory` (below).

**Result.** [counted] (`README.md`, *Results*; raw logs beside it.)

| Workload | Walked calls | Largest call, steps | Deepest worklist | Most visits per pair |
|---|---:|---:|---:|---:|
| Bootstrap | 728,530 | 255 | 2 | 1.000 |
| LSP oracle, walk, all of `rune.tsv` | 18,179,322 | 42,895 | 5 | 1.321 |
| hs-syntax, shipped -O2 driver, the tier's five runs | 0 | - | - | - |
| hs-syntax round trip at -O1, 3,737 files | 1,092,435 | 50,372 | 34 | 1.000 |
| the same, -O2 driver | 76 | 3 | 1 | 1.000 |
| 510 benchmarks, smoke, -O1 / -O2 | 8,808,634 / 7,456,449 | 2,835 / 35 | 5 / 5 | 1.000 |
| 13 heavy benchmarks, normal, -O1 | up to 86,094,701 (knights) | 3,169 (grep) | 15 | 1.577 (model-elimination) |
| tests/basis, 128 programs (no `_sig`) | 1,557,765 | 200,001 (vector) | 2 | 1.000 |
| tests/lang, 379 programs | 109,180 | 1,000,000 (`rt.equality_work-limit`, by design) | 10,000 (`rt.equality_deep-worklist`) | 25,000 (`rt.equality_work-limit`'s DAG) |
| HOL4 proxy, constants shared / fresh | 2 (one of 2 steps) | 1,384,003 / 15,418,799 | 2 / 7 | 1.000 |

The comparisons are big, not shared. Outside the test written to exhaust the budget, no call met a pair of objects
more than 1.58 times on average, and no real call came near 65,536 pending comparisons (the deepest, 34, is a
Haskell syntax tree). Only the HOL4 proxy passes the million steps, by size: the Milawa core term is 692,001
applications, none met twice. A walk costs 39-46 instructions a step and about 5 s per 10^9 steps (E2,
`perf-synth.tsv`, `timed.tsv`): the HOL4 comparison is 7-80 ms [inferred].

The overrides:
- **`Makefile:476`, the oracle's 10^9:** not needed on `rune.build`. The largest comparison of the walk run, 42,895
  steps, is 4.3% of the default. The corpora tier (HOL4's boss closure, MLton's 606 files) was not run.
- **`Makefile:2253` and `tests/runner/hssyntax.sml:108`, 2x10^9:** dead. The -O2 driver's `tree = tree2`
  (`tests/hs/syntax/driver.sml:128`) is an equality function of the pass `equality`
  (`lib/compiler/core/simplify.sml:296-306`), which no budget stops [read]. The tier's runs walk nothing; on all
  3,737 files the -O2 driver walks 76 times, at most 3 steps each (`hs-all-O2-hier.log`). Compiled at -O1, the round
  trip of every Haskell file in the repository peaks at 50,372 steps.
- **HOL4's fork, 10^9 written into `buildheap.img` (`corpus/hol4.md:227-234`):** needed under base for the size of
  the comparison. The proxy's comparison is 1.38 M steps with every constant shared and 15.4 M with none [counted on
  the proxy, inferred for HOL]. The override cannot be applied at 50dc48a43 [read; not run]: the fork's
  `tools-rune/configure.sh:157-158` (`/home/ruud/rune/corpus/hol4/HOL` at `65ab0d8e6`, the script of `bb1f9e06f`,
  2026-10-31) wants an image that starts `runevm image 15 isa `, and master writes format 16
  (`runtime/register/isa_regs.c:8`, `runtime/stack/isa_stack.c:10`, `runtime/vm.h:1078`) since `7d780d714`
  (2026-11-16); under `set -eu` configure stops there, before it writes anything (*Appendix: defects*, 26).
- **`tests/runner/tools.sml:1131-1139`:** deliberate; it tests the budget kept in an image.
- **`lib/compiler/syntax/incremental.sml:92-101`:** not an override but a rewrite to dodge the budget (476e125b7):
  one `=` on a large declaration's token key had passed it [read]. A token list: big data.

The HOL4 proxy. The main tree's HOL4 checkout is unbuilt, and the two built HOL4 trees on the machine are Poly/ML's.
Building HOL4 on Rune up to `milawa_coreTheory` costs more than two hours of the campaign's slots: twenty core
directories of `src/` took about 1,800 s of directory wall at `-j16`, lisp-runtime's three 293 s and the theory
itself 699 s (`docs/plans/hol4/selftest-rune.txt:1915`) [estimate]. So `hol-proxy/milawa_term.sml` builds the term
that `milawa_coreScript.sml:28` makes, `stringSyntax.fromMLstring` of `core.lisp` (copied out, 73,897 bytes), in a
model of HOL4's standard kernel (`src/0/KernelTypes.sml:18-44`) constructed as `src/string/stringSyntax.sml:60-86`
and `src/parse/Literal.sml:112-121,238-248` construct it, twice, and compares the copies with `=` as
`Term.identical` does first (`src/0/Term.sml:1202-1203`) [read]. These HOL4 paths are in the main tree's checkout,
`/home/ruud/rune/corpus/hol4/HOL` at `65ab0d8e6` (`milawa_coreScript.sml` and `core.lisp` under
`examples/theorem-prover/milawa-prover/`); HOL4 is not under `/home/ruud/reference`. Which two terms the real call
compares, and how much of them is one object, is not known.

**Cyclic values** [read]. The walk follows the fields of constructors, tuples and exception packets only
(`runtime/runtime.c:205-232`); refs, arrays, closures and exception names compare by address (`:203-204`); a
suspension or an indirection is unequal to anything but itself (`:197`, `:233`). The collector, though, gives a
field that points to an indirection the value it holds (`runtime/gc/gc.h:158-166,212-224`), so rhc's knot-tied
`xs = 1 : xs` becomes a constructor whose tail field points to itself. No SML program reaches one with `=`: SML has
no lazy extension, `susp` does not admit equality and needs `--allow-prim`
(`lib/compiler/elab/types.sml:101-107`), and rhc applies `poly_eq` only at int, char and Integer
(`lib/language/haskell/coretomid.sml:1335-1338,1431-1439`) and at string, to exception names in its runtime's
preamble (`:134-144`). What remains is unsafe code, a suspension laundered by `RuneDynamic.cast`
(`lib/basis/dynamic.sml:12`) or `Compiler.cast` (`lib/basis/compiler.sml:290`). On such a value a walk with no
budget never ends, and without growing its worklist, since a cycle through a last field is a loop. Union-find ends
on it. No cyclic value was built.

**What broke.**
- Two overrides are stale (above): `Makefile:2253` with `tests/runner/hssyntax.sml:108`, and `Makefile:476` for
  `rune.build`.
- A long walk cannot be interrupted [read]. `on_interrupt` only sets a flag (`runtime/sys/sys_posix.c:1465-1467`)
  that bytecode polls; `values_equal` polls nothing. Under `catchInterrupt` or the REPL, Ctrl-C waits for the walk.
  Today the budget bounds that wait; with no budget, a shared DAG makes it exponential.
- An image saved without the flag records 1,000,000 (`runtime/image.c:201`), and a restore keeps the stricter
  (`:615-623`), so no saved world can be without a budget: the reason HOL4's fork patches the header (known,
  plan.md), a patch that master's format 16 has already broken (above).

**What it means.** D1: every real comparison measured is a tree walk, and the budget fires only on big data
(the HOL4 term; the LSP's token keys before 476e125b7; E8's large vectors, one step an element). The budget is
what fails these workloads, not what protects them. A heap-sized budget (D1 D) counted in heap words would not fire
on a tree, whose steps are about its fields plus one (a 10^7-element list is 20,000,001 steps, E2's `summary.txt`),
and it does not bound a DAG [inferred]. Raising the default (D1 A) to 10^9 passes every workload here, but keeps an
abort that nothing real needs and that big data will meet again. The evidence favours removing the budget's reason,
B or C (E2). Under B or C all three overrides go, with `rt.equality_work-limit` given a `.vmargs` of
`--equality-work 1000000`, and the HOL4 fork's patch goes with them. No real workload needs union-find; its case is
the pathological one.

**What would have flipped it.** A real workload with many visits per pair, a DAG, would have made C a requirement
rather than a safeguard. A real worklist past 65,536 would have made the worklist the main issue. Neither
occurred: the most is 1.58 visits per pair and 34 pending.

**Not established.**
- The Milawa run itself; the proxy stands for its size, not its sharing.
- The oracle's focus and store runs, and its corpora tier (HOL4, MLton), which take hours and need their build files.
- What the -O2 equality functions do on these workloads: they are compiled code, which the instrument cannot see.
- The LSP token-key comparison that 476e125b7 rewrote, and the tiers of `make check` not listed above.

### E2. No budget, and union-find

**Question.** What does a walk with no budget and a growable worklist (D1 B) cost, and what does Adams and Dybvig's
union-find on top of it (D1 C) cost, on the bootstrap, on the programs that compare most, and on the cases the
budget and the pending cap exist for? Are the -O2 equality functions exponential on a shared DAG too, and is a
fallback to the runtime's walk after some nodes cheap? **Settles:** D1, C if it costs at most 0.5% on the bootstrap
and on the heavy programs, and its -O2 sub-decision.

**How.** Agent Q, tree `.worktrees/ll-q`, the VMs built by `../E1/mkvm.sh` with the Makefile's commands.
- **B** (`b-no-budget.patch`): no step budget unless `--equality-work N` gives one (0 = none, in the VM and in the
  image); the 65536 cap gone, the worklist doubling as before, a failed growth a resource-limit message instead of
  `vm_fatal` (`runtime/runtime.c:219-222`); the image format 16 -> 17, since a format-16 image records 1,000,000
  for "no flag" (`runtime/image.c:201`) and cannot be told from an explicit one.
- **C** (`c-union-find.patch`, B included): B's plain walk for its first 2^20 steps, then `eq_remembering`, out of
  line, from the same pair and worklist. At a pair of objects whose fields it would compare it asks a union-find
  over their addresses (open addressing, union by size, path splitting): a pair already of one class is taken as
  equal and not walked; otherwise the two are made one class. The schedule is fixed: 20 merges remembered, then
  4,000 steps that remember nothing, then again; a pair found of one class starts the 20 again. Chez Scheme's
  `equal?` (`/home/ruud/reference/ChezScheme/s/5_1.ss:31-33,112-126,359-360`) has 200 plain steps first and a
  random stretch of up to 400; a fixed schedule keeps the counts the same from run to run. Nothing in the prim
  allocates on the heap, so no collection moves an object while the table keys on its address.
- Programs (`progs/`): a DAG `Node (t, t)` d deep built twice, with and without a differing last leaf; values nested
  10^6 deep in their first field; a list of 10^7; a tree of 2^20 nodes; many small compares; the 13 benchmarks with
  the most walked calls in E1 (`heavy.txt`) at their normal profile, -O1 and -O2; the bootstrap.
- `perf stat -e instructions:u` (the walk is C, which `--count` does not see), base as ll-base's `bin/runevm`; per
  step from repetitions (`summarise.py`). The engine check: the nine equality programs of `tests/lang` and the
  synthetic ones, in the eight modes of `tests/runner/oracles.sml:400-408` and on runevm-stack, with `--count`.

**Why union-find answers right** [inferred]. The walk follows pairs that the same path reaches in both values, so a
mismatch it finds is a real difference: a false answer is right whatever was skipped. Union-find only ever skips a
pair; it never decides one unequal. Suppose the walk ends with true, and let E be the equivalence generated by every
pair whose fields the walk compared, merged into a class or not: the stretches that remember nothing compare pairs
without merging them. Each such pair matched in kind, constructor and length, and each of its field pairs is equal
leaves (immediates, strings, objects compared by address), the same object, a pair the walk compared in turn, or a
pair skipped as of one class already; a class is generated by merged pairs, which are compared pairs, so a skipped
pair lies in E too. So the fields of every generating pair lie pairwise in E or are equal leaves, and by
transitivity so do those of every pair of E, whose objects share kind, constructor and length: E is a bisimulation.
On acyclic values bisimilar is equal, by induction on height; the two roots are in E; so true is right. The
equivalence of the merged pairs alone is not a bisimulation: a merged pair whose fields were compared in a stretch
that remembered nothing has fields in no common class. Values are not always acyclic: the collector makes rhc's
knot-tied list a constructor whose tail field points to itself (E1), which an unsafe cast lets `=` reach; on such a
value true means bisimilar, and the walk ends. M1 must not adopt the argument of `c-union-find.patch`'s comment as
written: it takes the equivalence of the merged pairs, and calls immutable values acyclic.

**Result.** [counted] (`summary.txt` from the raw files; `[timed]` marked.)

| Case | base | B | C |
|---|---:|---:|---:|
| DAG depth 20 (2,097,151 steps as a tree) | aborts at 1M | 96.8 M | 47.5 M |
| DAG depth 30 | aborts | 97,711.9 M | 47.5 M |
| DAG depth 60 / 1,000 / 10,000 | aborts | 2^61 steps, centuries [inferred] | 48.2 M / 49.0 M / 56.7 M |
| Nested 10^6 deep, one compare | aborts at 65,536 pending | 93.4 M | 92.3 M |
| List of 10^7, one compare | aborts at 1M | 910.0 M (45.5 a step) | 942.7 M (47.1 a step) |
| Tree of 2^20 nodes, one compare | aborts at 1M | 123.7 M | 126.5 M |
| 2 M small walked compares | 854.8 M | -0.47% | -1.87% |
| Bootstrap, 50.4 G, two rounds | spread 0.0003% | -0.0013% | -0.0072% |
| 13 heavy benchmarks, -O1 and -O2 | spread <= 0.002% | -0.48% to +0.000% | -1.02% to +0.001% |

- **The walk:** 38-46 instructions a step under base, B and C (base alone 39.7-46.1, C 38.0 on the tree), about 5 s per 10^9 steps (B on the depth-24 DAG,
  0.17 s for 33.5 M steps, best of 5) [timed, load 9.5]. B is exponential on the DAG, x4 per two levels; C is flat,
  its cost the 2^20 plain steps (47 M) and then nearly linear in depth. Answers with a differing leaf are false, at
  the same cost.
- **C past 2^20 steps on a tree:** +1.72 instructions a step, +3.6% on the 10^7 list, for one lookup per about 100
  pairs (93,880 lookups).
- **C below 2^20 steps:** B's code but one comparison. The first cut, which gcc inlined `eq_remembering` into, cost
  up to +0.555% (FuhMishra -O1) and +0.182% (boyer -O1) from register pressure in the plain loop; out of line
  (`noinline`) the worst is +0.001%. C's plain loop is shorter than B's (the growth moved into a helper), so part of
  its lead over B is B's to have too.
- **Memory under C** (`memory.tsv`): the depth-10,000 DAG, 19,998 slots and 9,999 classes, peak RSS +1.5 MiB over a
  B run that never ends; the 10^7 list, +12.6 MiB over B's 483.5 MiB. At most about 40 bytes per object reached past 2^20, on
  the C heap, outside `--heap-limit` [inferred from the code]. The worklist of the 10^6-deep value is 25.2 MB in B
  and C alike (1,048,576 entries of 24 bytes).
- **The engines** (`engines-check.txt`, `engines-c3-check.txt`): 531 runs, 0 differences between modes. B and C give
  the same `--count` everywhere, and base's wherever base finishes.
- **The image** (`image-limits.txt`): `tests/runner/tools.sml:1117-1139`'s checks hold under B and C; an image saved
  without the flag restores with none. That B refuses base's format-16 image is in `README.md` only: no raw file
  keeps the run, and `image-limits.sh` does not test it [inferred from the format's bump].
- **-O2's equality functions** on the DAG: 74.5 M at depth 20, 4,632.7 M at 26, x4 per two levels, 34.5 instructions
  a node, and nothing stops them. A fallback by hand (`progs/fuel.sml`): a counter in a global ref costs +55.6% of
  the function's own instructions, fuel passed down and back as Chez threads `k` +19.0%. MLton's poly-equal pass has
  no fallback either (`/home/ruud/reference/mlton/mlton/ssa/poly-equal.fun:14-40,136-150`) [read].

**What broke.**
- `tests/lang/rt.equality_work-limit` prints `true` under B and C. It keeps its meaning with a `.vmargs` of
  `--equality-work 1000000`.
- Every saved image is refused until rebuilt (format 17). HOL4's fork writes 10^9 at a fixed offset of
  `buildheap.img` (`corpus/hol4.md:227-234`); under B or C that write would set a cap, and must go. At 50dc48a43 the
  write does not happen at all: the fork's script wants format 15's header and master writes 16 (E1) [read]. M1's
  change to the fork follows the format to 17 too.
- The docs that state the default and the cap: `docs/language.md:215`, `docs/bytecode.md:865-870`,
  `runtime/main.c:17`, `runtime/vm.h:514`.
- The worklist's field index is 32 bits (`runtime/runtime.c:172`); a `size_t` costs nothing, since the entry is 24
  bytes on 64-bit and 12 on 32-bit either way [inferred from the layout]. It matters only past 2^32 fields (D3 B).

**What it means.**
- **D1:** B and C both cost nothing measurable where base runs, and both run what base aborts. They differ on a
  shared DAG: B walks it as a tree, exponential and uninterruptible (E1), C in time about linear in its size in the
  heap [inferred: from the schedule, and the DAG's flat counts above]. The evidence favours C: below 2^20 steps it is B, and past them it costs +3.6% on a tree and bounds the
  rest. `--equality-work` stays as an optional cap, 0 = none, in the image too.
- **The -O2 sub-decision:** the functions are exponential on a shared DAG, as MLton's are. Fuel would make -O1 and
  -O2 agree, at +19% of the functions' own time threaded or +56% through a ref. How much of a program's time the
  functions are is not measured here; performance M5 credited the pass (`lib/compiler/core/simplify.sml:296-306`)
  with 2.2% of boyer's instructions (`docs/plans/performance.md:2253`) [read]. No real workload compares a DAG (E1), so the evidence leaves the
  functions as they are and documents the case.

**What would have flipped it.** C over 0.5% on the bootstrap or a heavy program would have meant B. The first cut
did pass it, on FuhMishra at -O1; the cause was inlining, not the algorithm. A real workload with DAG sharing would
have made fuel at -O2 worth its cost; E1 found none.

**Not established.**
- The schedule's constants (2^20, 20, 4,000) were not tuned: a smaller first stretch makes a DAG cheaper and a tree
  past it dearer.
- C on 32-bit and Windows VMs, under runeopt-built programs, `--gc-stress` and the ASan VMs. `bin/rune-test` and
  `make test` were not run (they run the tree's `bin/runevm`, and make would rebuild it); the checks of
  `tests/runner/oracles.sml`'s JIT oracle and of `tests/runner/tools.sml:1117-1139` were replicated by hand.
- The -O2 fallback in the compiler itself: the cost is from a hand-written equivalent; its share of real programs
  is not measured.
- Interrupting a long walk: neither prototype polls.

### E3. The compile-time budgets with no override

**Question.** Are `--type-work` (50,000,000 steps per top-level declaration, `lib/compiler/elab/types.sml:44`),
`--match-work` (1,000,000 steps per match, `lib/compiler/elab/exhaust.sml:11`, with a fixed depth of 512 at
`:22-23`) and `--functor-budget` (1,000,000 Mid nodes per top-level application, `lib/compiler/core/expand.sml:38`)
high enough that nothing in the repo needs to override them? What does a budget cost where it fires? **Settles:**
D2: the defaults, whether `0 = unlimited` should exist, which overrides go, the depth cap.

**How.** Agent B, tree `.worktrees/ll-b`. The prototype `worktrace.patch` (+42 -5, never committed) prints, under
`RUNE_WORK_TRACE=N`, every budgeted span that spent at least N steps: each top-level declaration's inference
(`Types.startWork`, `lib/compiler/elab/elaborate.sml:2826`), each top-level declaration's type translation
(`Types.startWorkOn`, `lib/compiler/core/translate.sml:442,946`) and each match (`Exhaust.startWork`), with the
deepest level a match reached. It reads the counters the budgets already keep. `--pass-stats=elab`
(`elaborate.sml:2807`) gave each declaration's time beside its steps, and `--pass-stats=expand` the functor budget's
report (`expand.sml:1453-1458`). Every compile below ran at the default budgets: no `--type-work`, `--match-work` or
`--functor-budget` anywhere.
- MLton's 606 files at `5fe943391` (`bin/rune-build setup-mlton`), whole program and `--units --no-cache`, with the
  command of `scripts/gc-eval.tsv:100` less its `--type-work=1000000000` (`run-mlton.sh`, through `mem.sh`).
- Every program of the repo that has a `.build` outside `lib/` (the compiler, rhc, the LSP, runedoc, runeopt and the
  test and tool programs) and `rune-hs-syntax` at `-O2` (`run-builds.sh`, `builds/`): 46 compiled; the other 14 failed
  for reasons that are not budgets: a path variable or a generated library missing (the SDL and Win32 contract
  builds), a program that must be built in units (`examples/virtual/table/dynamic.build`), a function since removed
  (`tests/compiler/mid-client-elab.build`).
- tests/lang (379 files), tests/errors (220), ten smaller test directories (97), tests/basis (240, its 112
  signature checks, `*_sig.sml`, included, which E1 leaves out; each with its `uses` files), the 510 benchmarks of `examples/benchmarks/manifest.tsv`, the five host Basis Libraries of
  tests/basis/xc2 (`bin/rune-generate xc2-HOST`) and rune-corpus-sml97's harness (`compile-list.sh`, `files/`).
- Synthetic programs: a `fn` naming each of N constructors (`synth/gen-cons.py`), list, tuple and record patterns of N
  elements (`synth/gen-depth.py`), `err.ty_astra-inference-limit` and its doubling continued to `x27`
  (`synth/infer27.sml`). Times pinned with `taskset -c 5` on ll-base's `bin/rune` (`timing/`).
- Not run: HOL4's closure (no recipe in the repo; E1 held the HOL4 lock) and rune-corpus-sml97's workloads.

**Result: no override is needed.** No budget refused any compile but `err.pat_astra-analysis-limit`, which exists to
be refused. The largest span of each kind (`summary.txt`, made from the raw files by `make-summary.sh`) [counted]:

| Workload | Inference | Translation | Match steps | Match depth |
|---|---:|---:|---:|---:|
| MLton, whole program | 16,066,398 (`x86-codegen.fun`) | 2,104,831 | **768,244** (`dot-color.sml`) | 63 |
| MLton, `--units --no-cache` | 16,066,668 | 926,662 | 768,244 | 63 |
| The repo's 46 programs | 563,067 (`lib/compiler/api/analysis.sml`) | 180,239 | 23,268 | 52 |
| tests/lang | 12,369 | 245,388 | 81,412 | **386** |
| tests/errors (220) | 26,399 | | 1,000,000 (`err.pat_astra-analysis-limit`, by design) | 4 |
| tests/basis, the ten smaller directories, the corpus harness | 75,134 | 10,215 | 1,327 | 24 |
| examples/benchmarks (510) | 345,069 | 96,302 | 343,266 (`hamlet`) | 67 |
| xc2, five host libraries | 337,928 | 127,666 | 2,348 | 34 |
| Budget | 50,000,000 | 50,000,000 | 1,000,000 | 512 |

In `/home/ruud/reference/mlton/` the two MLton lines are `mlton/codegen/x86-codegen/x86-codegen.fun:10`, the functor
whose declaration is the inference span, and `lib/mlton/basic/dot-color.sml:172`, the match [read].

- MLton's whole compile took 81.9 s and 5.7 GiB, the units compile 194.5 s and 3.0 GiB (`mlton-*.time`) [timed, load
  9-19]. Three of its declarations pass 10M steps, all functor declarations whose bodies apply many functors (the x86
  and amd64 code generators, `main/compile.fun` at 11,372,370); 52 pass 1M (`mlton-default.err.gz`) [counted].
- Inference's margin is 3.1 times on MLton and 89 times on everything else; translation's 24 times. BASIS_EXTRA, the
  declaration that made the default 50M (423057479: "some 21 million steps"), now takes 130,740 steps for the
  signature and 337,928 for its structure (`files/xc2.all.gz`) [counted]; performance M2 (sharing by union-find)
  took its time from 1.48 s to 0.02 s (`docs/plans/performance.md:57`) [read].
- The functor budget is not an error: past it an application stays a call (`lib/compiler/core/expand.sml:26-28`)
  [read]. MLton's whole compile expanded 391 applications, none past the budget, the most for one top-level
  application 486,385 nodes (a margin of 2.1); the compiler, rhc, the LSP, runedoc and runeopt at most 1,405, `hamlet`
  17,422 (`expand/expand-summary.txt`) [counted].

**Result: what the type budget costs where it fires.** Inference on the exponential `err.ty_astra-inference-limit`
(`val xN = (xN-1, xN-1)`, each declaration twice the last: 12 * 2^N - 2 steps) [counted]:

| `--type-work` | Steps spent in all | Time (best of 5; the 1e9 rows one run) | Peak memory | How it ends |
|---|---:|---:|---:|---|
| 10,000,000 (its `.cargs`) | 22,582,870 | 3.60 s (3.19 s user) | 591 MiB | `type inference exceeds` at `x20` |
| 50,000,000 (the default) | 100,331,602 | 18.23 s (16.57 s user) | 2,285 MiB | at `x22` |
| 1,000,000,000, `--heap-limit` 4 GiB | over 100.6M [inferred] | 34.9 s | 4,290 MiB | **`heap limit exceeded`**, status 2, in `x23` |
| 1,000,000,000, no heap limit, `ulimit -v 6000000` | | 70.5 s | 5,775 MiB | status 2 |

At 1e9 the test itself is no longer refused: its last declaration, `x22`, needs 50,331,646 steps (`run-1e9.err`)
[counted]. The times are [timed, load 12-20] (`timing/timing.txt`, `run-1e9.*`; the last row's run was not taken through
`mem.sh`, a slip of the experiment), the step totals [counted] (`timing/steps-total.txt`). Memory grows with the
steps, about 24 to 27 bytes a step [inferred from the rows]: the instantiations the steps count are the copies the
program keeps. MLton's elaboration runs at 0.13 to 0.22 s per million steps (`timing/elab-rate.txt`, unpinned) and
the exponential test at 0.14 to 0.17 s [timed, load 9-19]. So at 50M a pathological declaration is refused after
at most about 10 s and 1.2 GiB of its own; one that spent 1e9 would take 2.5 to 3 minutes and 24 to 27 GB, and
this file, whose declarations before it spend as much again, 5 to 6 minutes and some 50 GB [estimate from the
rates]. On this machine's 31 GB, as on most, the heap or the machine gives out first and the budget never fires.
The compiler runs with no heap limit (`bin/rune-boot`, `Makefile:2157-2158`, passes only `--heap-size`), so on
Linux the end is the OOM killer [inferred; not run].

**Result: the match budget is quadratic in a match's rules.** The redundancy check runs `useful` of each rule against
all rules before it, and `specialize` spends a step a row (`exhaust.sml:149-158,257-265`); the exhaustiveness check
does it again per constructor (`:189-215`). A `fn` naming each of N constructors spends 3.5 N^2 steps: 35,351 at 100,
1,717,451 at 700, 14,007,001 at 2,000 (`synth/match-cons.txt`) [counted]. At the default **a `case` over 535
constructors is a compile error** (`match analysis exceeds 1000000 steps`), 534 compiles (`synth/refuse.txt`); MLton's
`/home/ruud/reference/mlton/lib/mlton/basic/dot-color.sml:172`, a `toString` of some 468 rules [inferred from
3.5 N^2], is at 77% of the budget. The analysis is
cheap: 14.0M steps cost at most 0.51 s with the whole type check (`--typecheck-only`, `timing/match-steps.txt`), about
36 ns a step, in at most 70 MiB [timed, load 11]. A budget of 1e8 steps would cost at most about 4 s, 1e9 about 36 s
[estimate]. `tests/errors/err.pat_astra-analysis-limit` (1,100 integer clauses, 1,821,053 steps) relies on the
default.

**Result: the depth cap refuses ordinary patterns.** Each element of a list pattern costs three levels, each component
of a tuple or record one (`synth/depth.txt`) [counted]: a list pattern of 171 elements, a tuple of 512 components or a
record of 600 fields is refused with `match analysis exceeds depth 512`; a list of 170 and a tuple of 511 compile.
That a record of 512 fields is refused, and one of 511 compiles, is [inferred] from the tuple's count: no record of
those sizes was compiled. tests/lang already holds a list pattern at depth 386
(`dec.fun.clauses_astra-function-clause-list-depth`). A compiler with the cap at 1e8 (`worktrace-nodepth.patch`)
compiled and ran a 5,000-element list pattern, a 20,000-tuple and a 5,000-field record; the steps stay linear, five
per element (25,014 at 5,000), so the step budget bounds the analysis without the cap (`synth/depth-nocap.txt`)
[counted]. The compiles took 0.2 to 21.8 s, nearly all outside the match analysis [timed, load 9.5-10.3; inferred from
the 36 ns a step].

**What broke.**
1. A match over 535 or more constructors, or a `fun` of some 800 clauses on integer constants (1,100 spend
   1,821,053 steps; about 1.5 N^2 [inferred]), does not compile at the defaults, though SML sets no limit
   (`synth/cons535.sml`). Generated code meets this first: lexer and parser tables, opcode decoders, colour or
   keyword tables (the actions of `hamlet`'s generated parser spend 343,266,
   `examples/benchmarks/hamlet/benchmark.sml:15967`).
2. The depth cap refuses a 171-element list pattern or a 512-tuple (`synth/depth-list-171.sml`,
   `depth-tuple-512.sml`), and the step budget already bounds the analysis.
3. The records of why the default is 50M are stale: `docs/plans/type-checker.md:86-91` (the compiler at most
   "about 58000" steps, now 441,609 at `lib/compiler/driver/unitbasis.sml:57`; BASIS_EXTRA "some 21 million", now
   130,740) and `tests/basis/xc2/README.md:60-62`.
4. Overrides at 1e9 that nothing needs (MLton compiles whole and in units at the defaults): `scripts/gc-eval.tsv:100`,
   `tools/measure/perf-units.sml:40`, `tests/runner/mltonincremental.sml:45`, `tests/runner/layerchecks.sml:87`,
   and the commands of `docs/performance.md:495,599`. `layerchecks.sml:87` compiles `rune.build` and whatever
   `RUNE_LAYER_TREES` names, MLton's and HOL4's (`:5-6`): `rune.build` and MLton were compiled here at the defaults,
   HOL4's build was not. The settings that test the budgets stay: `tests/errors/err.ty_astra-inference-limit.cargs`,
   `tests/runner/tools.sml:603-630`, `tests/runner/incremental.sml:258-259`, and `tests/runner/cacheflags.sml:79-83`
   (the cache key's rows at 1 and at 1e9, and `--type-work`'s default). `cacheflags.sml:84` is not one of them: a
   `free` row (`:40`, a flag that changes no key) of `--match-work=1000000`, it pins today's default and must
   become `--match-work=100000000` with D2 [read].

**What it means for D2.** The evidence favours keeping `--type-work` at 50M: the heaviest real declaration in the repo
is a third of it, every other workload under 2%, and the budget is the only bound that fires before memory on a
pathological program (inference is DEXPTIME-complete, `docs/plans/performance.md:1369`), since the compiler runs with
no heap limit; raising it towards 1e9 gives up that bound for nothing the repo needs. It does not favour a
`0 = unlimited` setting: 1e9, the most `src/driver/options.sml:441-449` accepts (a ceiling for the 31-bit hosts
[inferred]: the code gives no reason), already lets one declaration take 24 to 27 GB before it is refused. Every 1e9
override can go. `--match-work` is the budget that is too low: it favours a default of 1e8 (a margin of 130 over
MLton, at most seconds where it fires), with `err.pat_astra-analysis-limit` given a `.cargs` of `--match-work=1000000`
as its sibling has, and the depth cap removed (or raised to a bound of the stack, not of the pattern). A redundancy
check indexed by head would make the budget linear for constructor and constant matches, which is a larger change
[inferred]. `--functor-budget` needs nothing. The strongest argument against keeping 50M: MLton's code generators
reach a third of it in one functor declaration, whose time goes mostly to the 12 applications checked in its body
(2.41 of 2.75 s, `appcheck`, `mlton-default.err.gz`) [timed, load 8.9-15.4], so a program that applies three times as
many functors in one declaration would be refused [inferred]; raising the default to 200M would cover it at the price
of some 5 GB [estimate] before a pathological declaration is refused, which a 32-bit VM cannot give.

**What would have flipped it.** A workload past 50M of type work: none, and none within twice it either (MLton's
largest declaration is 16.1M). Nor did the others: MLton failing at the defaults (it did not, whole or in units);
memory per step small enough that 1e9 fits a heap (it is 24-27 bytes).

**Not established.** HOL4's closure and theory scripts were not traced. That the HOL4 build passes at the defaults is
[read, not verified at 50dc48a43]: its fork's `tools-rune/configure.sh` sets only the equality budget, and at this
commit stops before it, on the image's format (E1). Also `runevm32`, where the default's 100M steps of the
exponential test would need 2.2 GiB of its 4 GiB [inferred: `Value` is 64-bit on every build,
`runtime/value.h:49`]; the time per step of the compilers built by the hosts (`bin/rune-mlton` and the others);
whether `scripts/gc-eval.tsv`, whose head says the set is fixed and "not to be changed", may lose its flag (it changes
no work: MLton's compile needs no budget raised [inferred]).

### E4. Out-of-line cards and a length escape

**Question.** What do huge-object chunks and a saturating length escape cost, and do they hold? (a) An object of
more than half a chunk gets a mapping of its own whose header page holds nothing proportional to its size: the
object at 4 KiB, its cards and dirty bytes after it at 64-bit offsets the Chunk header gives, none at all for a
string, bytes or reals; a per-chunk summary byte that the barrier sets and the minor collection tests first; a unit
map of one entry; and `Array.array` of a large array made with no young pointer, so that the next minor does not scan
it whole. (b) `len` stays u32 but saturates at `LEN_ESCAPE` = 0xFFFFFFFF, the real length kept in the object's chunk
header. **Settles:** D3, D4 (the plan's bar: each at most 0.3% more instructions on the bootstrap).

**How.** Agent H, tree `ll-h`, patches `protoA-huge-chunks.patch` (A) and `protoAB-final.patch` (A and B), against
50dc48a43. A changes the chunk layout (`runtime/gc/chunk.c:19-81`, `gc.h:68-84`), the barrier in C (`gc.h:239-244`)
and in compiled code (`runtime/register/jit/masm.c:1794-1830`; runeopt's templates follow from it,
`src/opt/x64_layout.sml:265-326`), the minor collection's dirty scan (`gc/minor.c:328-349`), the large-object space
(`gc/los.c:18-136`) and `p_array_new` (`runtime/prims.c:1734-1741`). B adds `obj_length` beside `obj_len`
(`runtime/value.h:306`), a 64-bit length in `vm_alloc` (`runtime/heap.c:144`), and the escape's tests where a length
is a value: the C primitives, the interpreter's fast primitives, the JIT's inline length (`emit.c:188-192`) and string
equality (`masm.c:1361-1396`), `values_equal` (`runtime.c:171-249`), and in the collectors only where an object of a
huge chunk can be met. Bound checks keep reading `len` alone: a bound below the length is sound (`emit.c:180-186`)
[read]. The costs are `perf stat -e instructions:u` of ll-base's `bin/runevm` (base), `runevm-A` and `runevm-Bfinal`,
each pinned to one CPU, on the bootstrap (`bin/rune.rbc` compiling its 130 files, the same bytecode for every VM) and
on 8 benchmarks of `examples/benchmarks`, at the default tiering, `--jit=off`, `--jit=baseline`, `--gc low-pause` and
`--nursery 0` (`measure.sh`, `run-matrix.sh`, `run-matrix-final.sh`). Run to run, instructions:u of the bootstrap
differ by at most 1.32e-5 over two runs (`pilot.tsv`: base 2e-8, A 1.32e-5, B 1.21e-5) and by less than 1e-5 over five
(`timed.tsv`) [counted]. Attribution by callgrind (`callgrind-*.txt`); perf record undercounts under WSL2 and was not
used for figures.

**Result: the cost** (`matrix-final-ratios.txt`; [counted]).

| Workload | base instructions | A / base | B / base | B / A |
|---|---:|---:|---:|---:|
| bootstrap, default tiering | 28,652,124,926 | -0.20% | +0.18% | +0.38% |
| bootstrap, `--jit=baseline` | 36,351,972,046 | -0.16% | +0.14% | +0.30% |
| bootstrap, `--jit=off` | 129,670,231,861 | +0.40% | +1.24% | +0.84% |
| bootstrap, `--gc low-pause` | 29,988,620,230 | -0.34% | -0.72% | -0.38% |
| bootstrap, `--nursery 0` | 22,069,866,192 | -0.13% | +0.92% | +1.05% |
| hashtbl_add_resizing (large), default | 3,085,156,795 | -1.09% | -0.82% | +0.27% |
| knuth-bendix, default | 3,158,709,253 | -0.00% | +0.36% | +0.36% |
| life (large), default | 5,623,871,582 | +0.00% | +0.93% | +0.93% |
| boyer (large), default | 1,805,382,492 | +0.02% | +0.16% | +0.15% |
| imp-for (large), `--jit=off` | 4,404,941,957 | +0.00% | +1.21% | +1.21% |
| array_iter (large), `--jit=off` | 35,726,393,704 | -0.00% | +1.40% | +1.40% |

The other 26 rows are in the file. Cycles: the bootstrap's best of five is 22.2G (base), 23.5G (A), 23.6G (B), with
the runs of one VM spread from 22.2G to 26.5G at load 5 to 7 (`timed-summary.txt`; [timed, load 5.1-7.2]): they
cannot resolve a 0.3% difference here, and nothing below rests on them.

**Result: where A's instructions go.** The barrier's card-marking path is two instructions longer in every engine: one
more add (the cards' offset is read from the header, `add 8(%r8), %r11; add %r8, %r11` for
`lea 128(%r8,%r11,1), %r11`) and the summary's store (`movb $1, 85(%r8)`); the dirty offset is a 64-bit load
(`x64_layout.diff`, what `make templates` would write for runeopt; [read]). That path is rare: the barrier marks a
card 5,268,311 times in the whole bootstrap under `--jit=off` (4,572 at the default tiering), 1,026,507 in
hashtbl_add_resizing (large), 1,000,000 in hashtbl_add_sized (large), 240 in knuth-bendix and none in the other five
(`card-stores.tsv`, counted in C by `runevm-cards`; [counted]). So the barrier's part is about 10.5M instructions on
the bootstrap at `--jit=off`'s rate of card stores, 0.04% of the default tiering's total; at the default tiering's own
4,572 it is nothing [inferred: two instructions a store]. What A saves is the summary: a minor collection skips every
chunk whose summary is clear, where base reads each chunk's 64 dirty bytes, and a full collection clears only the
cards of chunks that have any (-1.09% on hashtbl_add_resizing, -0.20% on the bootstrap). Under `--jit=off` A costs
knuth-bendix +0.80% and boyer +0.61% with 240 and 0 card stores: the interpreter's code, not the barrier [inferred].

**Result: where B's instructions go.** The first B read the escape in `obj_size` and `obj_scanned_fields`, which every
collector calls for every object, and cost the bootstrap +1.78% over A (`decomp.tsv`, B). Leaving the escape out of
each in turn (`-DE4_RAW_SIZE`, `-DE4_RAW_FIELDS`, measurement only): the size's test 120M instructions, the fields'
218M, both 338M; the JIT's two tests 57M (`rawjit`), the rest 113M ([counted]). The final B reads the escape only
where an object of a huge chunk is met: the large-object space's walks and sweep, the born scan, a dirty card's
object, the copier's branch for an object that does not fit the chunk it copies into, and a separate huge queue that a
full collection's scan takes when its queue is empty (so the queue's loops are as before). Of the final's 108M
instructions over A on the bootstrap, callgrind (A against B5, `callgrind-boot-A-B5.txt`; B5 had 67M more, since taken
out of the string primitives and the full collection's loops) puts 56M in compiled code's tests (0.20%: the inline
`String.size`, `Array.length` and the others, and `=` on strings of equal length, `cmpl $-1, 4(%rax); je slow`) and
17M in `vm_alloc_born`, the body of `vm_alloc` that tests the length (the patch's `runtime/heap.c`) ([counted]); the
remaining 35M is the string primitives' and code layout ([inferred]). The 0.20% of compiled code is inherent to any
escape in the header: a length read in line must test it [inferred]. Over A, `--jit=off` pays +0.84% and `--nursery 0`
+1.05%: in the interpreter not from the escape's tests (imp-for reads no length and pays +1.21% on its large profile;
on its normal profile, +1.07%, callgrind puts all of it in `loop_fast`, its lines reshuffled by the compiler around
the fast primitives, `callgrind-impfor-jitoff-A-B9-lines.txt`), in the copier from its loops ([inferred]). Life's
+0.93% at the default tiering is `values_equal`'s, one test a pushed tuple and the code around it [inferred: no
decomposition was made]; E2's redesign of the walk replaces that code anyway.

**Result: runeopt** (`runeopt/`; [counted]). runeopt built with the prototype's templates in place of
`src/opt/x64_layout.sml` (`runeopt/build-runeopt.sh`; the tree's file unchanged), linked with the prototype's
`build/librune.a`, against ll-base's runeopt and runtime: hashtbl_add_resizing (large) -0.33%, boyer (large) +0.09%,
knuth-bendix +0.33%, life (large) +0.84%, each printing PASS (`runeopt/native-ratios.txt`).

**Result: does it hold** (outcomes [counted]). A passed `bin/rune-test run --tier test-gc`, 4174 of 4174
(`tests/test-gc-protoA.txt`). The final B passed test-gc (4174 of 4174) and the register, JIT, tier-2 and stress ways
(4174 of 4174) (`tests/test-gc-final.txt`, `tests/test-jit-stress-final.txt`). No test of the repository makes an
object of 4 GiB, so the escape was also built at 2^21 (`-DLEN_ESCAPE=0x200000`, `runevm-esc21f`), where every object
of 2 MiB or more takes it, and `esc/esc.sml` (strings by `^`, `concat`, `implode`, `translate`, compared by `=`, `<`
and `String.compare`; Word8Array, CharArray, RealArray; arrays and vectors with young pointers at high indices across
minor and full collections; `Vector.concat`, slices, `Array.copy`) printed the same as on ll-base in 19 engine and
collector configurations: the JIT tiers, `--deopt-stress`, the interpreter, the stack VM, `--nursery 0`, low-pause,
every old space, compaction, `--gc-verify` and `--gc-stress` (`esc/run-esc-esc21-final.txt`). The twentieth, the
low-pause collector's cycles under `--gc-stress` with `--gc-verify` at a 64 KiB nursery, did not finish in 900 s (a
timeout, not a difference); the low-pause collector with `--gc-verify` on both VMs, and its cycles under
`--gc-stress 1001`, passed apart (`esc/run-esc-extra-esc21-final.txt`). The escape ran for real in E5: a 5 GiB string
and two strings of 2^32 + 16 bytes.

**What broke.**
1. **The escape needs an object alone in its chunk.** Built at 2^20, the differential test failed under
   `--nursery 0`, for strings and byte arrays of 2 and 4 MiB (`esc/run-esc-esc20b-invalid-2pow20.txt`): their size by
   the header alone, 1 MiB, fitted the chunk the copier copied into, and the copier, which reads the escape only where
   an object does not fit, copied 1 MiB of each. Without a nursery an object gets a run of its own only above
   `CHUNK_ROOM` (2,015,232 bytes, `gc.h:93`; `chunk.c:221-229`), so escaped objects of 1 MiB would also have shared a
   chunk header [inferred]. `LEN_ESCAPE` must exceed a chunk's room; the final asserts it (`value.h`, `gc.h` in the
   patch), and the escape-test build moved to 2^21. For 0xFFFFFFFF it holds 2000 times over.
2. **A huge chunk of exactly 2 MiB was pooled** as an ordinary chunk by `chunk_give` (`chunk.c:111`, size alone);
   the prototype tests `huge` too. Not a defect of master, whose own mappings of that size have the ordinary layout.
3. **Every test of the length is a place to forget one.** The prototype has 33 calls of the escape-aware size and
   fields in the collectors, 103 of `obj_length` in `prims.c` and the JIT's two tests; the audit (E6) counts the rest.
   Missing one is a wrong length for an object of 4 GiB or more only, which only a build like `runevm-esc21f`
   shows here.

**What it means.** D4: A is the answer, and it is nearly free: on the bootstrap it saves 0.20% at the default tiering
and costs 0.40% in the interpreter, with the barrier's own part at most 0.04% (above). It lifts the single-object cap
from 1,014,845,440 bytes to the 32-bit length: 2^32 - 1 bytes or fields, 4 GiB of bytes or 32 GiB of pointers
[inferred from the layout]. Of E5's runs, all on the final A and B, the 10 GB pointer array (1.25e9 fields) is within
A's reach and evidence for it, as are the byte arrays of 2e9 and 4e9 bytes; the 8e9-byte arrays and the 5 GiB string
are past it and needed B. D3: the saturating escape in the Chunk header works end to end and costs 0.38% over A at the
default tiering, 0.30% at baseline, of which 0.20% is the inherent test of compiled code's inline lengths; with A's
saving the sum is +0.18% against master. So B passes the bar only together with A; alone it is 0.08% over. The
interpreter (+0.84% over A, +1.24% over master) and the copier without a nursery (+1.05% over A, +0.92% over master)
are over it, by code generation more than by the tests. The strongest argument against B: it doubles every length's
meaning for the sake of objects of 4 GiB, and its faults show only at 4 GiB; D3's option A (A alone, `len` u32)
already gives 4 GiB strings and 32 GiB arrays with no length changed [inferred]. One escape for 32 and 64 bits it is
not: `docs/plans/32-bit-vm.md:24-29` escapes a 12-bit length, at 4095 elements, objects that share chunks; that one
needs the length in the object (its next word, as that plan says).

**What would have flipped it.** The plan's bar: either change over 0.3% of the bootstrap's instructions. Chunks stayed
under it (-0.20%). The escape alone exceeded it, by 0.08%: B over A is +0.38% at the default tiering, after the hot
paths were split, so by the bar as written E4 flipped for B, and D3 would favour A alone and a 16-byte header for huge
objects only. In sum with A it passes, +0.18% over master; D3's recommendation of B rests on reading the bar on the
sum, which the owner should weigh as a flip.

**Not established.** runeopt's `length` (`src/opt/x64.sml:166-169`) lacks the escape's test, which the prototype
leaves out; so the native figures above price A and B's runtime but not that test. aarch64 was not built
(`as_add_rm` exists for it, `asm_a64.c:107`). Images refuse an escaped object rather than store it (a format change
the prototype leaves to M6). No pointer array of more than 2^32 elements ran here (32 GiB); only the 2 MiB build
exercised that path. `share.c` keeps 32-bit field loops. Cycles were too noisy to state a time cost.

### E5. Huge objects here, and on 32-bit

**Question.** Where does a single object stop today, and how does it stop? On E4's prototype, do objects of 2 to
10 GB and of more than 2^32 bytes work, and what do they cost the collector? What does a 32-bit process get?
**Settles:** D4's details, D5's values per width, D7, D8; D10 by reading.

**How.** Agent H. Part 1 on ll-base's binaries (50dc48a43), part 2 on E4's final prototype (ll-h's `bin/runevm`, E4's
`protoAB-final.patch`), part 3 on 32-bit builds of both. Every run of more than 1 GB went through the campaign's
`~/.cache/claude-rune-drafts/lifting-limits/scripts/mem.sh` with NEED = ulimit + 8 GB, one at a time, with
`ulimit -v`, `--heap-limit` and `timeout` (`part1*.sh`, `run-big.sh`, `probe32/run-vm32.sh` name each). Programs:
`progs/caps.sml` (strings by doubling with `^`, `String.concat`, `Array.array`, `Word8Array.array`, `RuneBytes.new`,
`TextIO.inputAll`), `progs/readall.sml` (the primitive `file_read_all`, `--allow-prim`), `progs/huge.sml` (`bytes`,
`string`, `streq`, `array` with young pointers stored at high indices across collections; `--allow-prim` for
`array_new`, whose Basis cap is 100M).

**Result: today's cap, run** (`part1.txt`, `part1b.txt`; [counted]). The largest object a one-object mapping holds is
1,014,845,440 bytes with its header, in a mapping of 1,055,064,064 bytes: the cards and dirty bytes in front must
leave the header in the first 2 MiB (`runtime/gc/chunk.c:19-24`), and the next mapping, 1,055,129,600 bytes, needs a
2,097,152-byte prefix (`capcalc.out`, from `chunk.c:19-81`, `gc.h:56-93`). Running it agrees to the byte:

| Request | JIT | `--jit=off` | stack VM | `--nursery 0` |
|---|---|---|---|---|
| string of 1,014,845,432 bytes (by `^`) | made | made | made | made |
| string of 1,014,845,433 bytes | abort: `runevm: out of memory`, status 2 | the same | the same | the same |
| string of 1,020,000,000 and of 2^30-1 (= `String.maxSize`) | abort, status 2 | | | |
| string of 2^30 | `Size` | | | |
| `String.concat` to 1,020,000,000 | abort, status 2 | | | |
| `RuneBytes.new` (Word8Array's `bytes_new`) 1,014,845,433 and 2^30-1 | abort, status 2 | | the same | the same |
| `RuneBytes.new` 2^30 | `Size` | | | |
| `Array.array (100000000, 0)`, `Word8Array.array (100000000, _)` | made | | | |
| one more element of either | `Size` (the Basis's 100M) | | | |

So `String.maxSize` (1,073,741,823, `lib/basis/string.sml:10`) and `MAX_STRING` (`runtime/prims.c:56`) promise
58,896,391 bytes that end the program instead of raising `Size`, on every engine. Word8Array and CharArray are capped
at 100M by the Basis (`lib/basis/byte_array_fn.sml:18`), below the object cap; `RuneBytes`, which user code can name,
is not. `TextIO.inputAll` of a sparse file of 1.1e9 or 2.2e9 bytes raises `Size`: it reads 4 KiB chunks
(`lib/basis/runefile.sml:21,31`) and concatenates them (`streamio_fn.sml:172-176`), and `string_concat_list` checks
`MAX_STRING` (`prims.c:1714`); a file of 1,014,845,433 to 2^30-1 bytes would abort there as the row above does
[inferred]. `inputAll` of 2^32 + 10 bytes stopped at `--heap-limit 4000000000` ("heap limit exceeded", status 2,
`part1c.txt`): a million chunks of 4 KiB take more than the file [inferred].

**Result: `read_all`** (`part1c.txt`, `part1d.txt`; [counted]). The primitive `file_read_all` (`p_file_read_all`,
`prims.c:2040-2045`, through `read_all`, `:1938-1949`), which no Basis function calls (only `--allow-prim` code
reaches it), read a sparse file of 4,294,967,306 bytes and returned a string of **10 bytes**: `(uint32_t)n` wraps,
after a buffer of at least 2^32 + 10 bytes (4.29e9; the run's peak resident set 4,197,072 KB). At 1.1e9 it aborts
("out of memory", the object cap), as at 2.2e9 under `ulimit -v` 3 GB. Its `realloc` is unchecked, as `read_line`'s
(`prims.c:1944`, `:1926`; [read]); at 600e6 bytes under `ulimit -v` 1.1 GB the run aborts "out of memory": the
following mapping fails first [inferred], so the NULL buffer was not reached.

**Result: huge objects on the prototype** (`big/*.txt`, `big/*.gclog.gz`, `analyse-gclog.py`, its summary
`big/gclog-summary.txt`; outputs [counted], times [timed, load 8.1-9.7]).

| Case | Made in | Result | Full collection (median, max) |
|---|---:|---|---:|
| bytes, 2e9 / 4e9 / 8e9 | 1.3 / 5.2 / 10.2 s | last byte written and read; 3 collections | 0.06-0.07 ms, 0.09 ms |
| string, 5 GiB (5,368,709,120) | 21.2 s | size, last byte, `String.substring` at its end, `^`, `=` | 262 ms, 524 ms |
| two strings of 2^32 + 16 bytes, differing in the last | 22.2 s | `=` false, `String.compare` LESS, 1.5 s for both | 0.07 ms, 0.10 ms |
| pointer array, 0.8 GB (100M), ll-base | 0.6 s | 100 rounds; sum 5050 PASS | 120 ms, 138 ms |
| pointer array, 0.8 / 2 / 4 / 8 / 10 GB | 0.6 / 1.4 / 2.9 / 7.3 / 14.7 s | each 100 rounds, PASS | 130 / 285 / 646 / 1045 / 1431 ms |
| pointer array, 10 GB, `--gc low-pause` | 10.6 s | PASS; 9601 marking slices, median 0.13 ms, longest 0.67 ms | 1248 ms (forced) |

The `array` rounds store a young `SOME r` at index N-1-4099r, allocate 7 MB of lists (minor collections), read it
back, and force a full collection every 16 rounds; every value survived (`sum=5050 again=5050`). The minor collections
do not grow with the array: median 4.5 ms at 0.8 GB on ll-base, 4.2 to 5.0 ms from 0.8 to 10 GB on the prototype, 74
cards scanned per minor at every size. Where they differ is the first minor after the array is made: on ll-base it
scans all 100M fields as a born object (`gc/minor.c:375-380`), 167 ms; on the prototype, which makes it with no young
pointer, the longest minor is 11 ms at 0.8 GB and 34 ms at 10 GB. At 10 GB ll-base's born scan would be 1.25e9 fields,
about 2 s [inferred]. A full collection marks every field of a pointer array, 1.1 ns a field at 10 GB, and nothing of
a pointer-free object (0.06 ms at 8 GB). Making an object is first touch of its pages: the system time of a run is
about what its making took (8 GB of bytes: made in 10.2 s, 10.9 s of system time in a run of 11.4 s; the 10 GB array:
made in 14.7 s, 13.1 s of system time in 26.5 s) [timed; that the system time is the making's, inferred], on WSL2 with
transparent huge pages at `madvise`, which the VM does not ask for (read from the system's settings at the time,
`/sys/kernel/mm/transparent_hugepage/enabled`; no raw file keeps it). The string's full collection of 524 ms is the
unmapping of the 5 GiB byte array it was copied from [inferred].

**Result: 32-bit** (`probe32/`; [counted]). A 32-bit process on this 64-bit kernel has 4 GiB of address space. At
start its largest single mapping is 2,706,046,976 bytes and the free space 4,290,510,848 bytes in 4 pieces; after
512 MB mapped in 64 MB pieces, as a heap of that size, the largest is 2,155,544,576; after 1,536 MB, 1,448,345,600
(`probe32-*.txt`). The 32-bit VM of ll-base's sources stops every object between 1,008,730,112 bytes (made) and
1,017,118,720 (refused) whatever the live data (`runevm32-base`); that the bound is the 64-bit VM's 1,014,845,440 is
[inferred] from `capcalc.out`, a 64-bit computation. The prototype's (`runevm32-probe`, its `Size` bound raised to
0x7fff0000) made 2,143,289,344 bytes with 0 or 256 MB live (the bound, not the mapping, ran out) and 1,441,792,000
with 1 GB live, and aborted at 1,450,180,608 (`runevm: out of memory`, status 2: the prototype refuses a mapping by
the abort, not by `Size`), the bisection's last step (`probe32/run-vm32.txt`). No run had more than 1 GB live. On a
32-bit kernel (3 GiB) every figure would be lower [inferred].

**Result: what Linux refuses** (`probe32/mapprobe64.txt`; [counted]). With `vm.overcommit_memory` 0 on this 31 GB
machine with 8 GB of swap (both read from the system at the time, `/proc/sys/vm/overcommit_memory` and
`/proc/meminfo`; no raw file keeps them), a MAP_NORESERVE read-write mapping as the VM makes
(`runtime/sys/sys_posix.c:1741-1753`) is granted up to 64 TiB and refused only at 128 TiB, the address space; without
MAP_NORESERVE it is refused from 64 GiB. So an object larger than the machine is never refused by the kernel: it is
made, then killed by the OOM killer as its fill touches its pages [inferred; not run].

**Result: Windows** [read]. `sys_mem_reserve` reserves and commits every chunk whole
(`runtime/sys/sys_win.c:4172-4186`), so a huge object's mapping counts against the commit limit (RAM and page file) at
once, its tables too; the prototype gives a pointer-free one none. `runevm.exe` was not run.

**What broke.** On master, the cap and the Basis disagree (above), and `read_all` wraps at 4 GiB and does not check
its `realloc`; both are for the appendix. On the prototype nothing failed.

**What it means.** D4: A's details hold at size: the minor collection's cost does not grow with a huge array, a new
large array costs no whole scan, a pointer-free object costs a full collection nothing. What remains proportional to
size is the full collection's marking of a pointer array (1.4 s at 10 GB), which the low-pause collector already cuts
into slices of under 1 ms, and first touch. D5: on 64-bit the limit is the address space and memory, not a number a
Basis literal can know; on 32-bit it is about 2.1 GB early in a run and 1.4 GB after 1 GB of live data (more was not
tried), so a fixed `maxLen` near 2^31, D5's value for 32-bit, is what a program gets only early in a run, and `Size`
from a refused mapping is the only exact answer [inferred]. D7: 32-bit objects past 1 GiB come with A and a raised
primitive bound alone (the 32-bit build needed nothing else), but what a program gets depends on when it asks. D8:
since Linux grants 64 TiB, an over-large request can be refused as `Size` only by a limit of the VM's own,
`--heap-limit` or a default from physical memory; with neither it ends in SIGKILL [inferred; not run]. The strongest
argument against a default limit: a program that today runs in 90% of memory would be stopped by a default that leaves
headroom, and the limit must count what the VM maps for tables and the stack too.

**What would have flipped it.** A minor pause that grew with the array, or a full collection that did not finish at
10 GB, would have sent D4 to coarser cards per huge chunk (option B). Neither happened.

**Not established.** Nothing above 10 GB live or 13 GB in all ran here; 1 TB is the air-gap kit's. No pointer array
of more than 2^32 elements (32 GiB). `runevm.exe` and the aarch64 VM not run. The OOM kill of an over-large object
was inferred, not provoked (it could take another campaign's process). The huge objects' times are under load 8.1 to
9.7 on a shared machine.

### E6. How big is the audit?

**Question.** How many places narrow an object's length or size to 32 bits, size a buffer by what a program asks
for rather than by what exists, clamp or wrap silently, or pin today's caps in code, tests and documents? Which of
them must change to reach the u32 limits (4 GiB strings, 32 GiB pointer arrays), and which only for a length
escape past them? What `Int` do the hosts that compile lib/basis and lib/compiler have? And what is every limit
Rune has? **Settles:** the scope of M3, M4, M5 and M6, D3's cost, D5's options; the table becomes *Appendix: every
limit*.

**How.** Agent A, against `ll-base`, by reading, with two runs: a probe of the hosts and one reproducer. `audit.sh`
holds the greps (raw output in `raw/grep-*.txt`); each line they found was read and classified by hand:
`raw/obj_len.tsv` (170 lines; its first column equals the grep's, 170 = 170), `raw/obj_scanned_fields.tsv`,
`raw/machine_code.tsv`. The classes: B, a bound check, sound if the length saturates; B32, one through a `uint32_t`
parameter; S, a size use in a 64-bit context; S32, a size use narrowed to 32 bits at the site; F, an object that
cannot be large; DEF, a definition. The hosts' widths come from a probe (`hosts/probe.sml`, `hosts/*.out`) run on
the SML/NJ, Poly/ML, MLton and MLKit of `~/.local/rune-hosts`; its HaMLet and Moscow ML were not probed. The
reproducer is `defects/rand.sml`, run on ll-a's build of 50dc48a43 (`defects/rand.out`). The result files are
`checklist.md` and `limits.md`.

**Result: length reads.** All counts [counted]; classes [read].

| What | Lines | B | B32 | S | S32 | F |
|---|---:|---:|---:|---:|---:|---:|
| `obj_len` (`runtime/value.h:306`), in 21 files, 92 of the lines in `runtime/prims.c`; the 170th line is its definition | 170 | 24 | 3 | 77 | 36 | 29 |
| `obj_scanned_fields` (`runtime/value.h:361-365`): field loops, 17 in `runtime/gc/` and 3 in `image.c`, `value.h`, `vm.h` | 20 | | | 2 | 18 | |
| compiled code reading the header's 32-bit `len` (JIT and runeopt; and 4 definitions, 2 barriers, 2 runeopt image caps) | 39 | 6 | | 4 | | 21 |

The 36 S32 sites (`checklist.md` A) are locals, parameters and loop indices of `uint32_t`: `string_concat_list`'s
offset (`runtime/prims.c:1719-1720`), the vector copies (`runtime/prims.c:1774`, `:1801`, `:1819`), `values_equal`'s
`Pending.next` (`runtime/runtime.c:172`, `:244`), `obj_payload_bytes` and `obj_size_of` (`runtime/value.h:426`,
`:432`), image relocation (`runtime/gc/chunk.c:410`), the image's header (`runtime/image.c:146`, `:519`) and loops,
IntInf's lengths (`runtime/intinf.c:67-721`, bounded by `--intinf-max-bits`), and the census VM's records [read].
Beside them, three narrowings the brief did not name [read]:

- **Field indices.** `obj_field`, `obj_fill_field` and `obj_set_field` take `uint32_t i` (`runtime/value.h:320`,
  `:322`, `:348`), and the register interpreter's store casts its index (`HEAP_STORE`,
  `runtime/register/fastprim.h:20`, `:23`). `array_sub` passes its `int64_t` index straight in
  (`runtime/prims.c:1749`). Past 2^32 an index would be taken modulo 2^32: inside the object, the wrong element,
  silently [inferred]. 21 of 134 calls take an index from SML or a length loop [counted].
- **The allocation API.** `vm_alloc`, `vm_alloc_fields`, `vm_alloc_string`, `vm_string_from` take `uint32_t`
  (`runtime/vm.h:697-700`); 34 calls pass a `(uint32_t)` cast of a computed length [counted], each behind a cap but
  two (`runtime/prims.c:1932`, `:1946`, below).
- **The JIT's in-line length uses**, four: `length_of` (`runtime/register/jit/emit.c:190`, five length primitives) and
  `ms_string_equal`'s two loads (`runtime/register/jit/masm.c:1366-1367`); runeopt's `length`
  (`src/opt/x64.sml:166-170`). Every in-line `sub` and `update` goes through one bound check, `index_of`
  (`runtime/register/jit/emit.c:179-185`) or runeopt's `index` (`src/opt/x64.sml:96-99`), whose slow path is the C
  primitive: sound under a saturated length. Arrays and strings are only ever allocated by C.

**Result: what D3 A needs of them.** On a 64-bit VM, nothing [inferred]: every S32 value stays below 2^32 when lengths
do, sums are bounded by caps of at most 2^32 - 1, and the 32-bit loads zero-extend. The u32 limits are reached by
raising caps (each `(uint32_t)` cast then needs its cap kept at or below `UINT32_MAX`), by E4's chunk tables, and on a
32-bit VM by one checked size computation: `(size_t)len * 8` wraps there at 2^29 elements (`runtime/value.h:426-431`;
also `runtime/prims.c:3007`, `:893`, `:1926`, `:1944`). **What D3 B needs:** the 3 B32 and 36 S32 `obj_len` sites, the
18 S32 field loops, three accessor parameters and two macros plus eight `uint32_t` loops for field indices, the four
allocation prototypes and `obj_init` (`runtime/value.h:310`) and the 34 casts, slow paths at the JIT's three S sites
and runeopt's one, the image format (and its version), the census format, and `Runtime.share`'s numbers: about 120
sites [counted], most mechanical once `obj_len` returns 64 bits [inferred].

**Result: buffers, clamps, arithmetic** (`checklist.md` G) [read]. Seven primitives malloc a buffer sized by an
argument before anything is read: six by the count asked for, `posix_read` (`runtime/prims.c:1051-1053`),
`file_read_vec` (`:2051-2055`), `socket_recv` and `socket_recvfrom` (`receive_buffer`, `:1484-1488`), `term_read`
(`:3069-3070`) and `rt_random_bytes` (`:2802-2803`), and `date_format` by its format, 16 bytes per byte (`:893-894`).
StreamIO reads only `chunkSize` (`lib/basis/streamio_fn.sml:75`), so `TextIO` is safe; `Posix.IO.readVec`,
`Socket.recvVec` and a PrimIO reader called directly are not. With a maxLen of 2^40 each of the six would ask malloc
for up to a terabyte for a read of a few bytes [inferred], and a refusal is `vm_fatal "out of memory"`. E7's
catalogue counts stop lines, not primitives: its seven request-sized lines are the six's (two of them
`receive_buffer`'s, which both socket primitives share) and `rt_link`'s copy of the unit it is given
(`runtime/prims.c:2857-2858`), while it counts `date_format`'s two (`:890`, `:895`) among the small buffers.

**Result: what pins the values** (`checklist.md` H) [counted]. 13 Basis literals or derived caps (two of them second
copies: `StringCvt`'s 1073741823, `lib/basis/stringcvt.sml:27`, and the byte arrays' 100000000,
`lib/basis/byte_array_fn.sml:18`); 3 doc `Example:` lines that run as tests (`lib/basis/sig_array.sml:36`,
`lib/basis/mono_sigs.sml:264`, `:71`); 12 primitive doc strings in `src/isa/prims.sml` and their 12 generated
copies; the xc1 hosts' copy of the VM's caps (`tests/basis/host/rune-prim.sml:398-522`); one expectation file,
`tests/lang/basis.string_ops.expected:11`; docs (`docs/runtime.md:1008-1016`, `docs/language.md:240`, `:277`,
`:280`, `docs/bytecode.md:752-760`); the compiler's pickle cap, which is the host's `CharArray.maxLen`
(`lib/compiler/util/pickle.sml:20-29`); the HOL4 fork's image patch at a fixed offset of `runevm image 15`, which
master's format 16 has already broken (E1). The tests/basis checks compute from maxLen and adapt; none breaks, some
change which checks run (`tests/basis/fn/mono_vector_fn.sml:326`, `tests/basis/stringcvt.sml:190`,
`tests/basis/substring.sml:390`) [read].

**Result: the hosts** (`hosts/*.out`; [counted], run here, but the Rune row, [read] from `lib/basis/int.sml:12-19`,
`lib/basis/array.sml:8` and `lib/basis/string.sml:10`):

| Host | `Int.precision` | `Array.maxLen` | `String.maxSize` |
|---|---:|---:|---:|
| MLton 20241230 | 32 | 2147483647 | 2147483647 |
| SML/NJ 110.99.9, 32-bit | 31 | 16777215 | 16777215 |
| SML/NJ 110.99.9 and 2026.2, 64-bit | 63 | 72057594037927935 | 72057594037927935 |
| Poly/ML 5.9.2 | 63 | 72057594037927935 | 576460752303423472 |
| MLKit 4.7.25 | 63 | 274877906944 | 274877906944 |
| Rune, every VM | 63 | 100000000 | 1073741823 |

lib/basis is compiled by every xc1 host and lib/compiler by MLton and 32-bit SML/NJ among others, so neither may hold
a literal above 1073741823 [inferred]: today's `String.maxSize` is that ceiling. MLton has one value on every width:
its `maxLen` is the smaller of the default `Int`'s `maxInt` and the sequence index's
(`/home/ruud/reference/mlton/basis-library/arrays-and-vectors/sequence0.sml:46-69`), and its default `Int` is 32 bits,
so 2147483647 on 32- and 64-bit targets alike [read]. SML/NJ's value changes with the width (the two rows above).

**What broke** (defects for the appendix; reproducers are E5's and E8's, and `defects/rand.sml` for 4):
1. `read_line` and `read_all` cast a length that `realloc` doubled without a check to `uint32_t`
   (`runtime/prims.c:1919-1949`): 4 GiB or more becomes the length modulo 2^32, silently; a failed `realloc` is a
   NULL write [read; the wrap run by E5]. Reached by `_prim "input_line"`, `"input_all"`, `"file_read_all"` and
   hand-written Mid; not by `TextIO`.
2. `Runtime.share` numbers classes in `uint32_t` and casts its count (`runtime/gc/share.c:32`, `:85`), with
   `UINT32_MAX` the empty mark (`:92`): past 2^32 - 1 classes unequal objects could be made one [read]. Latent: about
   100 GB of heap [estimate].
3. `socket_recv` above `MAX_STRING` is `vm_fatal "bad length"` (`runtime/prims.c:1485`), a VM bug's exit. Latent:
   the Basis raises `Size` above `Word8Vector.maxLen` first (`lib/basis/socket.sml:187`, `:204`, `:215`), which is
   `MAX_STRING` today; it becomes reachable the day the two caps part [read].
4. `RuneRuntime.randomBytes n` (`lib/basis/runtime.sml:214-217`, visible to programs; the REPL engine asks for 16,
   `src/front/engine.sml:94`) caps n at 2^30 - 1 without a word (`runtime/prims.c:2802`) [read]; today the object
   cap hides it. `defects/rand.out` [counted]: 1,014,845,000 bytes pass, and 1,014,845,440, 1,073,741,823 and
   2,000,000,000 end `runevm: out of memory`, exit 2. The result is a string, so the abort starts past the string
   cap's 1,014,845,432 bytes (E5), at 1,014,845,433 [inferred: the sizes between were not run].
5. `bytes_new` checks `MAX_STRING` (`runtime/prims.c:2958`) where the Basis allows 100000000: the two caps disagree,
   and the gap above the 1,014,845,440-byte object cap aborts (plan.md's defect; E5 runs it) [read].
6. `--stack-size` cannot be given to a native program (`runtime/native/native.c:341-431`), and images do not store
   it (`runtime/runtime.c:63-68`) [read].
7. runeopt `--from-image` refuses objects of more than 134,217,727 fields or bytes (`src/opt/rbcimage.sml:85`)
   [read].
8. `docs/runtime.md:1008-1016` states no per-object cap; the real one is 1,014,845,440 bytes (E5) [read].

**What it means.**
- **D3.** A is nearly free in the code that reads lengths: its cost is caps, E4's tables and a checked size on
  32-bit. B is about 120 sites, and its failure modes are silent: a missed S32 site wraps an offset (a heap overflow
  in `string_concat_list`) or an index (the wrong element), where the cap today makes a crash impossible. The
  evidence favours A as its own milestone, B after it with every S32 class covered by a test past 2^32. Strings and
  byte arrays past 4 GiB fit this machine; a pointer array of 2^32 elements is 32 GiB and does not, so B's
  pointer-array paths can be tested only on the 1.5 TB machine (E8).
- **D5.** A host-compilable literal (A) stops at 1073741823 for every structure: it cannot meet the brief's goal.
  Per-width values from a primitive (B) are what SML/NJ has; on the xc1 hosts `rune-prim.sml` would give the host's
  own value. One value everywhere (C) is what MLton has, by its 32-bit `Int`; what it saves Rune is small: one
  expectation file and two doc examples print or compare a maxLen.
- **The milestones.** M3 (refusing a request) takes section G: the buffers sized by the request, `date_format`'s
  among them, the clamps and the unchecked arithmetic; and defects 1, 3, 4, 5 and 6. M6 (the length escape) takes
  sections A-F's S32, B32, field-index, allocation and compiled-code lists, and defects 2 (`Runtime.share`) and 7
  (`--from-image`). Defect 8, the documented per-object cap, changes with M4 and M5, which raise the cap. *Appendix:
  every limit* is `limits.md`.

**What would have flipped it.** An S32 site on the 64-bit path that overflows below 2^32 would have put work into D3
A; none was found. A host with a 63-bit `Int` on every build would have allowed D5 A; MLton and 32-bit SML/NJ rule
it out.

**Not established.** Whether the field-index and offset wraps are the only silent modes past 2^32 (a static read of
2,200 grep lines can miss a site whose narrowing is not spelled `uint32_t`, `obj_len` or a cast); the collectors'
own size arithmetic was read only through `obj_size`; the FFI's sizes (`runtime/foreign.c`) were not audited beyond
their mallocs; rhc and the LSP have no limits of their own in this table.

### E7. Limits as exceptions

**Question.** Can a resource limit become an SML exception that a handler takes with its state exact, on every engine
(the stack VM, the register interpreter, both JIT tiers, `--deopt-stress`, `--gc-stress`, runeopt)? Which of the
runtime's stops are resource limits, which can be refused before anything else is done, and where can an engine raise?
What does a synchronous `Size` cost, and an opt-in asynchronous exception for the stack and a soft heap limit? Does
rhc keep ruling 58 (stack overflow is status 2)? What would D9's options cost?

**How.** Agent X, tree `.worktrees/ll-x` at 50dc48a43; files under `results/E7/` (README.md lists each with its
command). The catalogue is static: every `vm_fatal`, `vm_limit`, `out_of_memory`, `stack_overflow`, `exit(2)`,
`abort()`, `FATAL` and `_exit` line of `runtime/` (343 lines, `sites-raw.txt`), classed by `scripts/catalogue.py`
(`catalogue.md`). Two prototypes, both in `e7-prototypes.patch` (+365 -27 lines, 12 files [counted]):

- *Prototype 1, synchronous `Size`.* The eight builtin exceptions' packets are made once in `vm_start`
  (`runtime/runtime.c:348-365`) and after an image is read, roots beside the constructors (`runtime/gc/gc.h:530-567`),
  so `vm_raise_builtin` (`runtime.c:309-316`, which allocates today [read]) allocates nothing. `vm_try_alloc` is
  `vm_alloc` (`runtime/heap.c:144-168`) that returns NULL with nothing changed but what its collection did, where the
  object is larger than a chunk's tables allow (worked out from the size alone, before anything: the arithmetic of
  `gc/chunk.c:19-77` without its five `out_of_memory()`), where the collection leaves less room than `--heap-limit`
  (`gc/copy.c:581`, made a 0 rather than `vm_limit`), or where the system refuses the object's mapping (`chunk.c:79`).
  The prototype reorders the large-object space and the copier's runs so that they take the chunk before they change
  any count: in base `los_alloc` adds to `los_bytes` before `los_place` (`gc/los.c:66-74`), and `alloc_next` changes
  `gc.last->used` and `gc.closed` before `chunk_take` (`chunk.c:218-235`) [read]. Eleven primitives that raise `Size`
  already, or are raise points, use it: `string_concat`, `string_concat_list`, `string_implode`, `array_new`,
  `array_from_list`, `vector_from_list`, `vector_concat`, `vector_concat_list`, `bytes_new`, `reals_new`, and
  `array_to_vector` (`Vector.tabulate`'s second allocation, `[ReadsHeap, Allocates]` in `src/isa/prims.sml:862`
  [read]). A refused request raises `Size` from the primitive, which has done nothing else yet.
- *Prototype 2, opt-in asynchronous exceptions.* For the prototype the opt-in is an environment variable read as the
  program begins, `RUNE_E7_LIMITS=stack` and `=heap:N`, and the exceptions are constructors of the VM's own, as
  `Loop`'s is (`runtime/vm.h:457-462`), matched by `exnName`. A stack past `--stack-size` is not an abort where it is
  met: the stack grows by a reserve (an eighth of the limit, at least 256 KiB) in which the operation finishes, bit 4
  of `VM.interrupt` is set and `stack_room` made 0, and the next poll raises `StackOverflow`, as the user's interrupt
  is raised (`docs/runtime.md:783-851`, the incremental roadmap's D11): the stack VM's `POLL` (`stack/interp.c:48`),
  the register loop's `poll_slow` (`register/interp.c:63-87`), the JIT's `jit_h_interrupt` from a jump back or from a
  call's room check (`register/jit/compile.c:444-450,833-848`). The reserve is lent until a raise lands below the
  limit; the stack's `stack_cap` becomes the size it may use, apart from what is allocated, so that the next crossing
  is seen again. A soft heap limit raises `HeapLimit` at the next poll once a full collection leaves more than N live;
  the heap grows no further than N until then, and back under N the limit is armed again.
- *A wrong implementation for the tests to catch,* `bin/runevm-e7mutant` (`-DE7_MUTANT`): prototype 2's exception
  raised where an allocation finds it waiting, the JIT's `SLOW_ALLOC` (`compile.c:819-832`) and the register loop's
  TUPLE, which are no raise points (`rop_raises`, `runtime/register/regops.h:391`; `register/live.c:104-110`).

Tests (`tests/`): t1 to t6 catch `Size` and carry on, their handlers and the code after them using values made before
the request, of every representation and more of them than the machine has registers, a few frames between: t1 under
`--heap-limit 64M` (60 rounds), t2 a request over the object cap (`bytes_new` of 1,020,000,000 bytes through
`--allow-prim`: no memory touched), t3 a mapping refused under `ulimit -v 600000`, t4 each primitive's case through
the Basis, t5 `Array.fromList` and `Vector.fromList`, t6 `Vector.tabulate` and `Array.vector`. a1 catches
`StackOverflow` ten times (the last through a handler of `Div` at every level, each re-raising it), a2 `HeapLimit` six
times. m1 to m4 put a handler around a lone TUPLE. t1 to t6 run on 18 configurations (`scripts/matrix.sh`), a1 on 16
of them and a2 on 17, m1 to m4 on three engines (`--jit=off`, `--jit=all`, tier 2): runevm-stack plain and under
`--gc-stress 3`; runevm `--jit=off` plain and under `--gc-stress`; the default; `--jit=all` and
`--jit=all --jit-tier=2`, each under `--deopt-stress`; tier 2 under `--gc-stress`, `--gc-stress-full`,
`--jit-stress=3`, `--gc-verify`; `--gc low-pause`, `--nursery 0`, `--old-space compact --gc-compact`; runeopt plain
and under `--gc-stress`. On ll-base's VMs too, with the same bytecode (prototype 1 leaves the compiler alone).
`scripts/oracle.sh` compares output and `--count` across `--jit=off`, `--jit=all`, tier 2 (what the JIT oracle of
`tests/runner/oracles.sml` checks; the brief's `scripts/check-jit.sh` is not in the tree). `--count` on every smoke
benchmark on both VMs (`counts/`); rhc's `std.eq.neither_loops`; `bin/rune-test run 'lang/<suite>/*'` on ll-x; D9's
cost by compiling the IntInf benchmarks with two compilers that differ only in the seven `intinf_*` primitives being
removable (`d9/`).

**Result: the catalogue.** Of the 296 lines that are not the stop functions' own (`catalogue.md`) [counted], 135 are
malformed bytecode (all `vm_fatal`), 30 are broken invariants of the runtime, 90 are resource limits, 3 bad options, 7
the census VM's own, 31 not stops of the VM (a child's `_exit` before `exec`, `OS.Process.exit`) [counted; each `bug`
and `resource` line read]. Of the 90 resource lines:

| Lines | Limit | Refused before anything else? | Where an engine can raise | Becomes |
|---:|---|---|---|---|
| 7 | the object cap (`chunk.c:22,32,39,71,74`), an object's own mapping (`:79`), `--heap-limit` for a sized request (`copy.c:581`) | yes (for `:79`, only where the mapping is the object's own chunk) | the PRIM | `Size` (prototype 1) |
| 9 | `--intinf-max-bits`, a shift or exponent past `ULONG_MAX`, an IntInf past 2^30-1 bytes, scratch digits (`intinf.c:31,122,291,426,511,518,530,533,554`) | yes (`vm_intinf_check`, `intinf.c:289-292`) | the PRIM | D9 |
| 7 | buffers of the requested n: reads (`prims.c:1053,2055,3071`), sockets (`:1485,1487`), random bytes (`:2804`), `rt_link` (`:2858`) | yes | the PRIM | `Size` |
| 6 | `--stack-size` (`runtime.c:84,98,145`) and the stack's `realloc` (`:86,100,147`) | no: mid-call | the next poll | opt-in (prototype 2); `realloc` stays |
| 3 | the equality budget and worklist (`runtime.c:180,214,221`) | no | none (`poly_eq` is removable) | D1 |
| 4 | `--intinf-gmp-memory`, GMP's `malloc` (`intinf.c:361,363,374,376`) | no: in GMP's hook | none (`docs/runtime.md:54-57`) | stays |
| 22 | small C buffers: paths, names, argv, poll sets (`prims.c`) | mostly | the PRIM | stays, as "out of memory" |
| 32 | collector tables (15), the frames walked, a chunk's lines, an image's segments, JIT bookkeeping (9), apply stubs, a native program's options | no: mid-collection, at load | none | stays |

So 23 of the 90 can raise synchronously at the PRIM they are already in, 6 only asynchronously, 3 go with D1, and 58
stay aborts: GMP's 4, the 22 small buffers and the collector's and start-up's 32 [counted from `catalogue.tsv`,
`catalogue.counts.txt`]. `date_format`'s two buffers (`prims.c:890`, `:895`), which grow with its format, are among
the 22 here; E6 counts them with the request-sized ones, and M3 takes them with those. 34 resource lines end through
`vm_fatal`, whose message says the bytecode or the VM is wrong (`docs/runtime.md:777-781`) [counted].

**Result: prototype 1 on every engine.** t1 to t6 pass on all 18 configurations on ll-x, 108 of 108, and fail on all
on ll-base, 0 of 108, exit 2: `heap limit exceeded` for t1, t4, t5, t6 and `out of memory` for t2, t3
(`tests/sync.proto.tsv`, `tests/sync.base.tsv`) [counted]. Output and `--count` are the same under `--jit=off`,
`--jit=all` and tier 2 for t1, t2, t4, t5, t6 (`tests/oracle.txt`) [counted]. The handler's values are right after the
collection that the refused request made first, under `--gc-verify`, `--gc-stress` and its full form, deopt and JIT
invalidation stress; t1's 60 refusals leave the heap within its limit (t1's own check of `Runtime.stats`: no count is
leaked by a refusal). `tests/lang`
on ll-x's final build (`bin/rune-test run 'lang/<suite>/*'`, `tests/suite.*.txt`): one test changes,
`rt.gc_heap-limit`, which now ends `uncaught exception Size`, status 1, where it expects `heap limit exceeded`, status
2; 762 of 763 pass under each of `lang/register`, `lang/register-opt`, `lang/stress-register`, `lang/register-verify`,
`lang/test` (runevm-stack) and `lang/stress-stack` (`tests/suites.summary`) [counted]. An earlier build that left the
packets out of the counts failed `basis.runtime` too (`bytes >= live`); counting them, as the final build does, fixes
it.

**The cost of the packets** [counted, `counts/`]. Instructions are unchanged on all 510 smoke benchmarks; outputs and
exits are the same. Each raise of a builtin exception made a 24-byte object, which the packet saves: 482 benchmarks
raise only the Basis's own two as it begins, 28 more, up to 502 (`reptile`), 402 (`veritas`), 186 (`game_of_life`)
(`counts/packets-hidden.txt`). Counted as the constructors are, the packets add 8 objects and 192 bytes as a program
begins, so a benchmark that raises nothing of its own counts 6 objects and 144 bytes more, and
`examples/benchmarks/count-budgets.tsv`'s eight rows each move by that [inferred for its `rune:stack` and `rune:opt`
rows: measured on the register VM's default engine only]: 482 of the 510 count exactly 144 bytes and 6 objects more.
Of the 28 that raise more, 12 count fewer, `reptile` 11,856 bytes and 494 objects fewer, and 16 count more by less
than 144 bytes and 6 objects (`hamming` +96 and +4, `fulsom` +120 and +5) (`counts/packets.txt`,
`counts/packets.summary`).

**Result: prototype 2.** With the opt-in, a1 passes on 15 of its 16 configurations and a2 on 14 of 17
(`tests/async.tsv`, `tests/async.summary`) [counted]. The run that fails for both is tier 2 under `--gc-stress-full`,
which timed out at 120 s with a full collection every 5 allocations for a1 and every 200 for a2; rerun with one every
100 for a1 and every 2000 for a2 and a timeout of 900 s, it passes for both (`tests/async.slowstress.tsv`), so that
counting the reruns a1 passes on all 16 and a2 on 15 of 17 [counted]. a2 fails on runeopt, which does not poll
(`docs/runtime.md:838-839`): `HeapLimit` never comes and the run ends `heap limit exceeded`; a1 on runeopt (default
stack, no `--stack-size` for a native program) grows into the reserve and ends `out of memory (frames)` under
`ulimit -v 6000000` (`tests/out/ll-x/a1.native.err`). a2 also fails under the copier (`--nursery 0`) on the final
build, after passing on the one before it (an earlier `async.tsv`, overwritten): the copier collects only when its
semispace is full, and the full collection that would find more than the soft limit live can fall where the semispace
has already doubled to the hard limit [inferred: a debugging build's trace of a smaller program showed the copier's
heap at exactly the soft limit after one collection and at the hard limit by the next; the final build's run was not
traced]. Without the opt-in both end with status 2 as today.

The point of delivery is the engine's, not the program's: a1 counts 17,146,834 instructions under `--jit=off` and
17,144,861 under either JIT tier, the same output and allocation (`tests/oracle.txt`) [counted]. The interpreters meet
the limit making a frame after their call's poll and raise at the next one, the JIT at the call's room check, which
polls at once [read]. The JIT oracle, which wants the same count compiled and interpreted, would fail on such a
program.

**Result: the wrong implementation.** The mutant fails m3 and m4 on `--jit=off`, `--jit=all` and tier 2 alike, and m2
on the first two (its tier-2 run took more than 300 s): `HeapLimit` lands in the handler around the TUPLE 73 times in
m2, 46 in m3, 2 in m4, where the prototype's never runs (`inner 0`; the outer handler takes it at the next poll, 20,
33 and 100 times) (`tests/m2.txt`, `tests/m3.tsv` with the mutant's lines in `tests/out/ll-x/m3.mut.out` and
`m3.mut2.out`, `tests/m4.tsv`) [counted]. Under m1 (`StackOverflow`) the mutant's interpreter lands in that handler,
which is `handle _`, so the exception is swallowed, the recursion goes on through the reserve and the run ends
`stack overflow`, status 2; the JIT calls poll as the stack grows, so no exception waits for an allocation and m1
passes there (`tests/m1.tsv`). In none of the 8 mutant runs that landed in the handler did it read a wrong value
(`bad 0`), tier 2 included [counted], though in m4 the value was live only in the handler and made hot so that tier 2
would give it a machine register [inferred: the `--jit-stats` output that showed it was not kept]. Tier 2 writes a
home back where it is live at the pc (`register/jit/masm.c:1040-1052`), and a TUPLE adds no handler to what is live
(`live.c:104-110`) [read]; that the handler's value was right all the same is [inferred: a sync or a slot write
between its definition and the TUPLE that the code reading did not find].

**Result: rhc.** `std.eq.neither_loops` ends `runevm: stack overflow: the stack would exceed 16777216 bytes
(--stack-size N raises the limit)`, status 2, on ll-base and on ll-x's default, `--jit=all`, tier 2 and `--jit=off`
alike (`tests/rhc.neither.tsv`) [counted]. With `RUNE_E7_LIMITS=stack` in the environment it ends `rhc: bottom:
StackOverflow:`, status 1, on all three engines tried: rhc's `main` runs under a handler of everything
(`lib/language/haskell/coretomid.sml:1770-1790`) [read], so an opt-in that reaches rhc's programs breaks ruling 58
(`tests/hs/readings.md:302-307`).

**Result: D9's cost** [counted, `d9/d9.txt`, `d9/d9.summary`]. The 115 smoke benchmarks whose source names `IntInf`,
compiled at `-O2` by a control compiler and by one with the seven `Allocates`-only `intinf_*` primitives
(`intinf_add`, `_sub`, `_mul`, `_neg`, `_from_int`, `_parts`, `_make`) taken out of `Prims.removables`, as `Raises`
would take them (`d9-removables.diff`; both built by ll-x's compiler with `--build rune.build --whole --no-cache`, the
first in at most 25 s by the stamps of `d9-build.log` and `d9-build-ctl.log` [timed, load 7.8]): every program's
bytecode grows, by 95 to 209 bytes (178 in 67 of them), and every run by 6 to 15 instructions (12 in 101), allocation
the same and every check passing; 742,166,048 instructions in all become 742,167,386, +0.00018%. The same few
instructions in nearly every program are the Basis's own: IntInf operations whose results nothing uses, which the
control drops [inferred].

**What broke.**
1. `String.maxSize` and `bytes_new`'s `MAX_STRING` (2^30 - 1, `runtime/prims.c:56`) exceed the object cap: a request of
   1,014,845,433 to 1,073,741,823 bytes passes the primitive's check and the run ends `out of memory` (t2 on ll-base, 18
   of 18) [counted].
2. `--stack-size` bounds the value stack and the handlers each by its bytes, and the frames by their count, as many as
   the stack has values (`runtime/runtime.c:95-98`: the limit over 8, and 256 more) [read]: never their sum.
   runevm-stack and runeopt keep a 40-byte frame (`runtime/vm.h:157-177`) beside the 8-byte values, so the frames
   alone may take five times the limit [inferred], and a runaway recursion under the default 1 GiB reached
   3,672,548 KB resident before `stack overflow` (runeopt 3,672,436 KB; `tests/so_deep.base.tsv`,
   `tests/so_deep.sml`) [counted: GNU time's maximum resident set].
3. 34 resource lines report as a fatal error of the VM (`catalogue.md`, *Misreported*); a socket receive above
   `MAX_STRING` is `vm_fatal` "bad length" (`prims.c:1485`) where it is a `Size` (latent while the Basis checks first,
   E6); three `abort()`s have no status in `docs/runtime.md:766-773`; `:739-740` names `out of memory (stack)` where a
   stack past its limit prints `stack overflow: ...` (`runtime.c:76`) [read].
4. `Vector.tabulate`'s second allocation, `array_to_vector`'s (`prims.c:1773-1779`), ends the run at `--heap-limit`
   (t6 on ll-base, 18 of 18) where its first, `array_new`'s, raises `Size` for a request past `maxLen` [counted]; it
   and 21 other allocating primitives are `Allocates`-only (22 effect lists with `Allocates` and no `Raises` in
   `src/isa/prims.sml`), so the effects table says they cannot raise (`lib/compiler/backend/prims.sml:452-606`)
   [read].

**What it means.**
- *D6.* The evidence favours synchronous `Size` by default where the request is a primitive's, refused before the
  primitive does anything else: every `PRIM` is a raise point to the VM (`rop_raises`; `live.c:104-110`;
  `jit_h_prim`, `compile.c:283-301`; runeopt's `native_unusual`, `native/native.c:255-261`), and the compiler uses a
  primitive's effects only to drop a call nothing uses (`Prims.removable`: `core/simplify.sml:102-106,1503`,
  `core/shake.sml:26`), so no primitive needs `Raises` for the VM to be exact, and one that lacks it at worst has an
  unused call dropped with the `Size` it would have raised. The packets are needed only where nothing may be allocated
  before the raise; they cost no instruction. Asynchronous exceptions are exact at polls and nowhere else, opt-in, and
  never in runeopt's code until it polls; an opt-in must be the program's own act, as `Runtime.catchInterrupt` is (a
  primitive given the exception, kept by an image), never an environment or a VM option that rhc's programs would
  inherit, and the point of delivery must be one point on every engine (the callee's entry after its frame is made,
  where the JIT already polls) for the JIT oracle. Stack overflow without the opt-in stays status 2, and nothing in E7
  needs a new exit status; the 34 misreported lines want the message "out of memory", not "fatal error". The
  strongest argument against `Size` by default: a program that ends cleanly at `--heap-limit` today would raise, and a
  `handle _` (HOL4's `src/` has 353 `handle _ =>` in 89 files, `/home/ruud/rune/corpus/hol4/HOL` at `65ab0d8e6`
  [read: a `git grep`]) would take it and go on down another path, where an abort said plainly what happened; and
  a refusal does not tell "this request is too big" from "the heap is full of other things" (t1's handler cannot
  know which).
- *What else changes.* `tests/lang/rt.gc_heap-limit` (status 2 to `uncaught exception Size`, status 1) and
  `count-budgets.tsv` (+144 bytes, +6 objects a row), no other test in the suites run.
- *D9.* The IntInf limits that are budgets (`--intinf-max-bits` and the representation's 2^30 - 1 bytes) are checked
  before the operation, at a PRIM, so `Overflow` or `Size` there would be as exact as prototype 1's; GMP's memory limit
  is met inside GMP's allocation hook and stays an abort. Marking the seven `intinf_*` primitives `Raises` costs 6 to
  15 instructions a run and about 180 bytes a program (above): cost decides nothing. What decides is the language: the
  Basis gives `IntInf` no precision, so `Overflow` from `+` would be a deviation, and `Size` names a size the program
  asked for; `docs/language.md:308` keeps the limit a diagnostic deliberately. The evidence favours keeping the aborts
  (A), with the misreported and undocumented ones fixed, and leaves raising the defaults (B) to E6's table.

**What would have flipped it.** A handler reading a wrong value after a synchronous refusal on any configuration (none
in 108 runs, nor in the oracle's comparison); a primitive found to have acted before its allocation (none of the
eleven); a non-zero instruction delta from the packets (none in 510). For the asynchronous case, the mutant passing
the tests (it fails three of four); it did not flip, but the tests catch it by where the exception lands, not by a
wrong value.

**Not established.**
- That a raise at a non-raise point gives tier 2's handler a stale home: argued from `masm.c:1040-1052` and
  `live.c:104-110` [read], not shown (`bad 0` in every run).
- Size at a refused mapping on Windows, whose system layer commits the whole mapping (`sys_win.c`): not run.
- An image of a program that opted in: prototype 2 reads its opt-in only as a program begins, so an image's world does
  not catch again (the prototype's `vm_make_packets` call in `read_image`, `runtime/image.c:939-945` in
  `e7-prototypes.patch`, remakes the packets, not the opt-in).
- 32-bit VMs and runeopt under `--gc low-pause`: not run.
- `make check`: not run (the rules forbid it); the suites in `tests/suites.summary` are the ones run.

### E8. The air-gap kit

**Question.** What does a test kit look like that the owner can carry to an air-gapped Linux x86-64 machine with
1.5 TB of RAM, run there without building anything, and report back by retyping one line? Does it fail exactly
where today's caps are, and does it survive aborts, signals and hangs? **Settles:** the kit's milestone (M9) and
*Validating on the 1.5 TB machine*; it gives D3, D4, D5 and D6 the test that the sizes this machine cannot hold
will be measured by.

**How.** Agent A, in `$D/airgap/`. The kit changed nothing in ll-a; the glibc floor (below) is one uncommitted edit of
ll-a (`glibc-floor.patch`), rebuilt there after the runs on master (`build-glibc234.log`). `big.sml` is one program
whose case and sizes are arguments; it prints one line (`OK`, `SKIP`, `NO`, `EXN`). `make-kit.sh` turns a built tree
into `rune-big-COMMIT.tar.gz`: the x86-64 part of `make dist`'s Linux tarball as laid out by docs/building.md:594-606
(`runtime/x86_64/runevm`, `lib/rune/rune.rbc`, `lib/basis`), from the tree's own build rather than `make dist`
(Makefile:2400-2410 cross-builds every VM), plus what the cases need beyond it: the stack VM, the cases compiled for
both bytecodes and by runeopt, and a manifest. `run.sh` (POSIX sh) runs each case on each engine as its own process
under `ulimit -v`, `--heap-limit` and `timeout`. `validate.sh` made the kit of ll-a (master, 50dc48a43) and ran it
five ways at small scale (`raw/master-*`).

**The design.**
- **Precompiled programs, not a compile there.** The cases ship as `progs/big.rbc`, `progs/big-stack.rbc` and
  runeopt's `progs/big-native`, made with the kit. A compile on the target would add the compiler, its library and its
  cache to what can fail, and runeopt needs a C compiler to link (`--cc`, default `cc`: src/opt/optmain.sml:27, 71),
  which the target may lack. B13 still compiles `src/big.sml` with the kit's compiler and checks that what it makes
  gives B01's line: the bytes cannot be compared, since a program's line table holds the library's absolute paths
  (199,795 bytes compiled in the kit against 196,243 at the kit's making [counted]).
- **Scale-free verdicts.** Each case first checks the relevant maxLen against its full-scale target (2^32 + 16
  bytes, 2^36, 2^32 + 10 elements, 2^33 reals, 2^40 bytes) and says `NO cap` if it is lower. So master fails them at
  every scale (code `c`), and a build with lifted caps can be tried at 1/1024 here with the same verdicts there.
  `--ignore-caps` drops the check, to try the cases themselves on today's build.
- **Indices that catch a wrap.** The cases write and read at 0, 1, 2^32 - 1, 2^32, 2^32 + 1 and the end, with
  values that differ between i and i mod 2^32: strings and vectors are built of a block of 65,521 elements (prime,
  so the element at 2^32 is the one at 225, not at 0). E6's field-index and offset wraps would show as `w`.
- **Every limit on every run.** `--heap-limit` is what the case needs, an eighth more and a GiB; `ulimit -v` the
  heap limit and 4 GiB, never above the shell's own; the timeout 300 s and 4 to 12 s per GiB. A case whose heap
  limit exceeds `MemAvailable` (or `--mem-gb`) is skipped with `M`.
- **One line back.** `RUNE-BIG <commit> s<scale> m<GiB> <passed>/<run> F:<case><engines>:<code>,... S:... N:... #cc`:
  engines `i j o s n` grouped, `*` for all a case ran on; a failure code per group (`c` cap, `w` wrong, `z` Size not
  expected, `e` another exception, `h` heap limit, `m` out of memory, `q` equality limit, `o` stack, `f` fatal, `a`
  another exit 2, `k` signal, `t` timeout); `K:n` when n files differ from the manifest; `#cc`, two base-36
  characters from the line (each byte times its place, mod 1296), which shows a wrong or swapped character in
  retyping (`$D/airgap/check-line.sh` checks one).

**The cases.** B00 the engine starts (its maxLens and VmSize); B01 `maxLen + 1` raises `Size` before anything is
made, 67 checks over every array, vector and string structure; B02 an object of exactly each maxLen where 70% of
memory holds it; B03 `Size` from `--heap-limit` 64 MiB, then the program carries on with its data; B04 `Size` from a
mapping `ulimit -v` refuses (48 MiB above the VM's VmSize), then carries on; B05 three strings of 2^32 + 16 bytes,
`=` (string and polymorphic) with a copy and with one differing in the last byte, `compare`, `sub` at the boundary;
B06 a 64 GiB Word8Array; B07 an array of 2^32 + 10 elements with young pairs stored at the boundary and at 64 high
indices over six rounds of minor collections and three forced major ones, every value checked after each round;
B08 2^33 reals; B09 a 1 TiB Word8Array; B10 an image holding a 4 GiB string, saved and restored, or refused cleanly
(a pass noted `r`); B11 three vectors of 2^32 + 10, `=` and `<>`; B12 `TextIO.inputAll` of a sparse file of
2^32 + 10 bytes; B13 the compile. Engines: interpreter, JIT tier 1, tier 2 (`--jit=all`, every function compiled
at load), the stack VM, runeopt; the C-only cases B02, B09, B12 and B13 on the interpreter alone. 50 runs in all.

**Result on master** (outcomes [counted]: each is a deterministic exit status and first line; `raw/master-*.txt`):

| Run | What | Summary | Passed |
|---|---|---|---:|
| V1 | 1/1024, caps checked | `F:B02i:m,B03*:h,B04*:m,B05*:c,B06*:c,B07*:c,B08*:c,B09i:c,B10*:c,B11*:c,B12i:c` | 11/50 |
| V2 | 1/1024, `--ignore-caps` | `F:B02i:m,B03*:h,B04*:m,B09i:z,B11*:q` | 36/50 |
| V3 | each case just above today's cap, `--ignore-caps` | every case `z` on every engine: 28 runs | 0/28 |
| V4 | each case just below today's cap, `--ignore-caps` | B05, B07, B08, B10, B12 pass on every engine; B11 `q` | 20/22 |
| V5 | SIGKILL, SIGABRT, a hang, a missing engine, an edited file | `k`, `k`, `t`, `S:B00n:E,B01n:E K:1`, `K:1`; each run printed its summary | |

- Where today's caps are, master fails, with today's behaviour: B02 aborts at `String.maxSize` (`runevm: out of
  memory` at 1,073,741,823 bytes, plan.md's defect, on the first allocation); B03 stops with `heap limit exceeded`
  and B04 with `out of memory` (exit 2) on all five engines, where D6 wants `Size`; B11's 4,194,304-element
  vectors stop at the equality budget (`q`), D1's subject.
- Just above a cap every case raises `Size` on every engine (V3: strings and the image at 1,073,741,828 bytes, the
  file at 1,073,741,826, arrays, reals, byte arrays and vectors at 134,217,728 elements): today's caps are clean
  `Size` everywhere but the gap B02 shows.
- Just below, the cases hold with real objects (V4): three strings of 858,993,462 bytes, an array of 99,882,960
  fields with 14 minor and 3 major collections in each run, 99,882,960 reals, an 858,993,462-byte string through an
  image and back on four engines, an 858,993,461-byte file. At most 7 s a run [timed, load 9.6-10.4].
- The whole validation, the kit made and 21 runs of run.sh with 173 case lines, took 1 min 41 s [timed, load
  9.2-10.4].

**Result on E7's prototype** (ll-x, agent X's synchronous `Size` from a refused request, always on; the kit made
from it read-only; `raw/x-*`). Against master, line for line, only B02, B03 and B04 differ, in V1 and V2 alike;
V3, V4 and V5 give the same codes [counted]:

| Case | master | ll-x | Why |
|---|---|---|---|
| B03, all five engines | `h` (exit 2, `heap limit exceeded`) | PASS: `Size twice, carried on` | prototype 1 raises `Size` when the request cannot fit under `--heap-limit` after a collection |
| B04, all five engines | `m` (exit 2, `out of memory`) | PASS: `Size, carried on` (the 100,000,000-byte request under `ulimit -v` 48 MiB above the VM) | `Size` from a refused mapping |
| B02 (interpreter) | `m` | `z`: `EXN Size` at `String.maxSize`'s 1,073,741,823 bytes | the object cap now raises `Size` instead of aborting; `String.maxSize` still promises more than the cap gives, which the case reports |

So V1 is 21/50 on ll-x against 11/50 on master, and V2 46/50 against 36/50. B02's `z` is the right verdict: making
`String.maxSize` truthful is M3's, not E7's.

**Result on E4/E5's prototype** (ll-h, agent H's final A+B: huge-object chunks, the length escape at
0xFFFFFFFF, MAX_STRING 2^40 and MAX_FIELDS 2^37; master's Basis, so `--ignore-caps`; `raw/h-*`, per case and
engine in `raw/h-compare.txt`). Three kits, made read-only from ll-h with `--glibc-max 2.38`: `h` (ll-h's VMs, the
native program made by runeopt with the prototype's templates, E4's `runeopt-proto.rbc`), `htree` (the native
program made by ll-h's own runeopt, whose templates were not regenerated), `esc` (the VMs built with
`LEN_ESCAPE=0x200000`, so that every object of 2^21 elements or bytes takes the escape; no native program, since
no runtime library was built with that escape). Outcomes [counted]; times [timed, load 1.0-5.2]:

| Case | master | ll-h | esc21f (1/1024) | Why |
|---|---|---|---|---|
| B01, every engine | PASS | `w`: 15 of 67 checks | `w` | `Array.array`, `RealArray.array` and the 13 monomorphic arrays built on `Array` (`raw/h-b01-all.txt`) make `maxLen + 1` elements: they trust the primitive's old 100,000,000, and MAX_FIELDS is now 2^37. A Basis cap below the primitive's is no cap |
| B02 | `m` at `String.maxSize` | PASS: `String.maxSize` (1,073,741,823 bytes) and every other maxLen made | PASS | the object cap is gone |
| B03, B04 | `h`, `m` | the same | the same | E7's change, not in ll-h |
| B05-B08, B10, B12 at 1/1024 | PASS | PASS (B07's 32 MiB array is a huge chunk: H's cards at 64-bit offsets, on every engine) | PASS, through the escape, on i j o s; B10 refused cleanly (`OS.SysErr`) | |
| B05 at full size: three strings of 4,294,967,312 bytes | | PASS on i j o s (37, 15, 17, 13 s); `w` on n: `size` | | runeopt's in-line `String.size` (src/opt/x64.sml:166-170, E6's S site) reads the 32-bit length: 4,294,967,295. H's prototype templates fix the barrier, not this |
| B10 at full size | | PASS `r`: `Runtime.save` raises `OS.SysErr` on i j s n | | images refuse an escaped object, cleanly |
| B12 at full size: `inputAll` of 4,294,967,306 bytes | | PASS (25 s) | | |
| B11 | `q` at 4,194,304 elements | `q` | PASS, under the 1,000,000-step budget | H's `huge_equal` compares an escaped vector field by field with a fresh `values_equal` each: the budget no longer bounds the whole `=` (D1 must say which it wants) |
| B07, native from ll-h's own runeopt | | `w`: `round 1 at 0` | | the tree's barrier template writes the card where the old layout had it; a huge pointer array loses its young pointers. M4 must regenerate runeopt's templates (`make templates`) |

Summary lines: V1 `RUNE-BIG 50dc48a43+925e4b-h s1024 m4 6/50 F:B01*:w,B03*:h,B04*:m,B05*:c,...,B12i:c,B13i:w`
(B13 fails only because it compares with B01's line); V2 `31/50 F:B01*:w,B03*:h,B04*:m,B09i:z,B11*:q,B13i:w`; on
esc21f `27/41 F:B01*:w,B03*:h,B04*:m,B09i:z,B13i:w S:- N:B10*:r`, and B11 2/2 with the budget lifted; full size
`s1u m14 4/5 F:B05n:w` (B05), `1/1` (B12), `4/4 N:B10*:r` (B10). Only after M5 raises the Basis caps can B06, B07,
B08 and B09 run past 100,000,000 elements at all, and B01 pass on ll-h's primitives; with the caps checked (no
`--ignore-caps`), every case of B05-B12 is `c` until then. B05, B11 and B12 already pass the caps today through
`String.concat` and `Vector.concat`, which reach the primitives unchecked: the same mismatch as B01 the other way
(`String.maxSize` says 2^30 - 1, and a 4 GiB string is made). What only the owner's machine can show: B07 at 2^32 + 10
elements (cards and field indices past 2^32 on every engine; 40 GiB here), B11 past 2^32 (114 GiB), B06, B08 and
B09 at size, and whether runeopt's native programs are right with escaped lengths (no librune.a with a small
escape exists to try them here).

**Result: glibc 2.34.** The owner's machine is RHEL 9.8, glibc 2.34. Built here (glibc 2.39), `runevm`,
`runevm-stack` and runeopt's programs ask for nothing above `GLIBC_2.34` but `fmod@GLIBC_2.38`, glibc 2.38's new
`fmod` [read: objdump]. `glibc-floor.patch` binds `fmod` to its old version, `GLIBC_2.2.5`, in a header that every
runtime file includes through `value.h`; after `build.sh ll-a build/librune.a bin/runevm bin/runevm-stack`, objdump's
highest version is `GLIBC_2.34` in both VMs [counted]. The old `fmod` gives the same `Real.rem` bits on 256
special and 200,000 random pairs, on the interpreter, the JIT and the stack VM (`glibc/rem.out`), and the four
real-number tests of tests/lang pass on both engines (`glibc/real-tests.txt`) [counted]. make-kit.sh now refuses
any binary of the kit with a `GLIBC_` version above `--glibc-max` (2.34 by default) and lists the symbols: it
refuses ll-x's (`fmod@GLIBC_2.38` in all three) [counted].

**What broke.** Nothing new in Rune: V1-V4 reproduce plan.md's `String.maxSize` defect and the aborts D6 is about. In
the kit: the first B13 compared bytes and failed on the paths in the line table (fixed: it compares what the program
does); the native program and this build's `runevm` need libffi.so.8 (and `runevm` libgmp.so.10)
(`raw/master-KIT.txt`), and every binary needs glibc 2.38 for `fmod` alone: on the owner's glibc 2.34 nothing would
start [read: objdump of the binaries]; fixed above. The kit skips such an engine (`E`) rather than failing it, but the
real kit must not depend on it (below).

**What it means.**
- **M9 (the kit).** `make airgap-kit` is `make-kit.sh` over the `make dist` tarball, with three changes from the
  prototype: the VMs and the native program linked with static GMP and static libffi (the dist VM has static GMP; its
  libffi is static only when `FFI_PREFIX` names a `libffi.a`, Makefile:165-176; RHEL 9 has libffi.so.8 and
  libgmp.so.10 anyway), with `glibc_floor.h` and make-kit's check at 2.34; `runevm-stack` added to the tarball
  (`make dist` ships only the register VM); and a check in the kit's own test (`make test-airgap-kit`: the kit made,
  then `run.sh --scale 1024 --mem-gb 4` here, its line compared with the expected one). The kit's cases are also the
  natural content of `tests/huge` and of `make check-big` (M5) at the largest scale this machine allows.
- **D3, D4.** Strings and byte arrays past 4 GiB fit this machine: B05 at full scale passed under
  `--heap-limit 13500000000` (12.6 GiB, `raw/h-h-F05.txt`), where run.sh's own plan, an eighth more than its estimate
  and a GiB, would ask 15.4 GiB. A pointer array past 2^32 elements does not (run.sh plans 39.7 GiB for B07, 113.5 GiB
  for B11). Whatever D3 and D4 choose, the card marking and the field indices past 2^32 are tested only on the 1.5 TB
  machine; the milestones should land them with B07 and B11 green at 1/1024 here and red-before, green-after there.
- **D5.** The kit reads every maxLen at run time and checks it against the brief's targets; it needs no change
  whichever value D5 picks, and a literal cap (D5 A, at most 1,073,741,823) fails B05-B12 there by design.
- **D6.** B03 and B04 are the synchronous `Size` of D6 on every engine; they accept `Size` only (an argument of the
  program, so a decided `Runtime` exception is a one-word change).

**What would have flipped it.** A case that passed on master above a cap would have meant the case tested nothing;
V3 shows each one reaches the runtime's own `Size`. A run.sh that stopped at the first abort or signal would have
lost the summary; V5 shows it does not.

**Not established.**
- What this machine cannot hold: B07 at 2^32 + 10 elements (cards and field indices past 2^32 on every engine; about
  40 GiB) and B11 past 2^32 (about 114 GiB); B06, B08 and B09 at size, which on ll-h's primitives also wait for M5's
  Basis caps.
- Whether runeopt's native programs are right with escaped lengths: no `librune.a` with a small escape was built.
- run.sh's own heap limits and memory factors at full scale: the three full-size runs (B05, B10, B12 on ll-h) were
  given their heap limits by hand, so the planned limits (15.4 GiB for B05), and the factors and timeouts of the
  cases not run at size, are [estimate], from V4's rates and those three runs.
- That the 2.34 build starts on RHEL 9.8 itself (objdump says it should; no RHEL machine was at hand), and how the
  kit behaves under transparent huge pages, NUMA or a swap file there.

## Constraints

What any design here must keep. Each is a decision already taken elsewhere, or a property the tests hold.

- **One bytecode, one layout on every machine.** A value is an 8-byte word everywhere, `Int` and `Word` have 63 bits,
  and bytes allocated, objects and images are equal across widths: `make test-portability` and `make test-windows`
  compare them (`docs/plans/32-bit-vm.md:14-19`). A limit that differs by width may change what a program prints, but
  not what it allocates below that limit.
- **The header is decided.** Eight bytes on 64-bit machines, the spare byte and the kind byte's spare half promised to
  a raw-field descriptor and the collector (`docs/plans/heap-layout.md:4177-4196`, D4 A); a 4-byte header with a 12-bit
  length and an escape on 32-bit machines, decided and not built (`docs/plans/32-bit-vm.md:22-29`). A longer length
  must not take those bits. The 32-bit escape lives in the object, because its objects share chunks; the 64-bit one
  (D3) need not.
- **The compiler builds on its hosts.** MLton, SML/NJ 110.99.9 and 2026.2, Poly/ML and MLKit compile the compiler and
  run `tests/basis` and `make test-lib-hosts` against their own Basis (`AGENTS.md`). On the 32-bit SML/NJ an `int` has
  31 bits and on MLton 32, so no literal in shared sources may exceed 2^30 - 1 (E6 lists each host's width).
- **Side tables per chunk, one barrier in every engine.** The collector's marks, cards and dirty bytes are bytes in the
  tables of each chunk, which a concurrent marker can set with plain stores; every store into an existing object goes
  through one barrier in both interpreters, the JIT and runeopt's code (`docs/plans/garbage-collector-v3.md:15-37`). A
  huge-object layout must keep both.
- **What the compiler believes about primitives is the truth.** A primitive that can raise must say `Raises`
  (`src/isa/isa.sml:91-107`); one without effects may be dropped or moved (`lib/compiler/backend/prims.sml:449-452`).
  No limit may raise from a primitive the compiler thinks cannot.
- **A raise happens only where a handler's state is live:** at `PRIM`, `PRIMPUSH`, `RAISE`, calls and backward jumps
  (`runtime/register/live.c:104-110`). Anything else must first make its site such a point.
- **rhc's ruling 58:** running out of stack stays the VM's status 2, not bottom (`tests/hs/readings.md:302-308`;
  `docs/plans/language/haskell98.md:6134-6160`, D18).
- **Counts are reproducible.** `runevm --count` and the budgets in `examples/benchmarks/count-budgets.tsv` must not
  depend on the clock, the address of a mapping or a random choice; an algorithm with phases picks them
  deterministically.
- **The owner's decision of 2026-10-12:** `=` at small ground types is compiled at `-O2`, and the runtime's budget stays
  as it was at `-O1` (`docs/plans/performance.md:1802-1806,2260-2264`). Changing the budget revisits that decision.
- **This machine:** 16 hardware threads and 31 GB, shared. Single objects up to 10 GB, and runs of about 13 GB in all,
  were built here (E5, E8) [counted]; past that, claims wait for the owner's 1.5 TB machine (*Validating on the 1.5 TB
  machine*).

## The architecture

What Rune looks like once the recommended decisions are built. Each part names the decision it rests on.

### Three kinds of stop

Every stop in `runtime/` is one of three kinds, and says which (D6; E7's catalogue):

| Kind | Example | What the program sees |
|---|---|---|
| A request the runtime refuses before acting | an array past the object cap, a string that does not fit under `--heap-limit` after a collection, a mapping the system refuses, an IntInf past its budget | `Size`, synchronously, from the primitive that asked |
| A resource exhausted where no handler can safely run | the stack passing `--stack-size`, the heap passing its limit during ordinary allocation, a collector's table, GMP's memory | status 2 with a limit's message; or, if the program has asked (M7), its own exception at the next poll |
| A wrong VM or wrong bytecode | a bad opcode, a broken invariant | status 2 with `fatal error`, as today |

Nothing that is the first kind ends the VM, and nothing that is the second reports itself as the third.

### The allocation contract (M3)

- An allocation either succeeds or, for a primitive that may refuse, returns nothing and changes nothing: no partial
  object, no mapping kept, no counter moved. The plain allocation, for everything that cannot raise, keeps aborting.
- One checked size computation turns a kind and a length into bytes on every width (`runtime/value.h:426-431` today
  wraps on 32-bit machines).
- A primitive that may refuse checks before any side effect, then raises `Size` through the built-in exceptions made
  once at start, so the raise allocates nothing. It raises from `PRIM`, which every engine already treats as a raise
  point (`runtime/register/regops.h:391`, `live.c:104-110`).
- A primitive whose `Size` the Basis requires (a length past `maxLen`) is `Raises`; one whose `Size` is only for a
  resource may stay removable: dropping an unused allocation drops its demand with it.

### Objects and their lengths (M4, M5, M6)

- **Shared chunks** are unchanged: 2 MiB, tables in front, the barrier's cards at a fixed offset.
- **Huge chunks** hold one object larger than half a chunk: a 4 KiB header page, the object, then, for an array of
  pointers only, its cards and dirty bytes at 64-bit offsets in the chunk's header, and a summary byte the barrier
  sets. Strings, byte arrays and real arrays have no tables. The barrier is two instructions longer on its rare card
  path (D4).
- **Lengths** are 32 bits in the header; an object of 2^32 - 1 elements or more stores 0xFFFFFFFF there and its real
  length in its huge chunk's header. Bound checks against the 32-bit length stay sound; sizes read the escape, which
  only a huge chunk's object can have (D3).
- **Widths.** On a 64-bit machine one object may be as large as half the user address space; on a 32-bit machine
  up to 0x7fff0000 bytes, as the address space allows at the time (D7).

### What the Basis says (M5, M6)

`maxLen` and `maxSize` are computed at load from a primitive that reports the runtime's bounds, per element size, on
the machine running the program (D5). A request at or below them that cannot be met raises `Size` (D6). Each host of
`tests/basis` gives its own values.

### Equality (M1)

`=` that the runtime walks has no budget. The walk is today's for its first 2^20 steps; past them it remembers which
objects it has found equal, by union-find, so that a value whose parts are shared costs what its distinct objects
cost. `--equality-work N` remains a cap for those who want one (D1).

### What a program may ask for (M7)

A program, by its own call, may ask that running out of stack, or passing a soft heap limit, raise an exception it
names, at the next poll, with room left for its handler. rhc never asks, so ruling 58 holds.

### What stays as it is

`--type-work` and `--functor-budget` keep their defaults; `--match-work` grows, loses its fixed depth, and its
redundancy check becomes linear in the rules (D2). IntInf's budgets keep their values and raise `Size` where they are
checked before computing; GMP's own memory limit stays an abort (D9). There is no
default heap limit (D8 A): a `Size` for a request the heap cannot hold needs `--heap-limit`, or a mapping the system
refuses.

## Decisions

Ten decisions, each with its options, the evidence and a recommendation. The owner decided them on 2026-11-29: every
one as recommended but D2, D8 and D9, as each says under its heading. Grades say how much of Rune changes: none,
small, medium, large.

| | Decision | Recommended | Decided (2026-11-29) | Rests on |
|---|---|---|---|---|
| D1 | Polymorphic equality without a budget | C: no budget by default; union-find past 2^20 steps; `--equality-work` an optional cap; -O2's functions left | C, as recommended | E1, E2, S |
| D2 | The compile-time budgets | B: keep `--type-work` at 50M; `--match-work` to 1e8; no fixed depth of 512; remove the overrides | **B and D:** the linear redundancy check as well | E3 |
| D3 | How long an object's length may be | B, in two steps: 32 bits with D4 first; then a saturating escape to 64 bits | B, as recommended | E4, E5, E6 |
| D4 | Cards for a huge array of pointers | A: tables reached from the chunk's header; none for pointer-free objects; a summary byte | A, as recommended | E4, E5 |
| D5 | What `maxLen` and `maxSize` say | B: a value per width from a primitive at load | B, as recommended | E5, E6, S |
| D6 | Which limit becomes which exception | B with C: synchronous `Size` by default; asynchronous exceptions only by the program's own call | B with C, as recommended | E7, S |
| D7 | The largest object on a 32-bit machine | B: up to 0x7fff0000 bytes, `Size` on a refused mapping | B, as recommended | E5 |
| D8 | A default heap limit | B: derived from the machine's memory, overridable | **A: no default limit**, against the recommendation | E5, S |
| D9 | IntInf's budgets | C with B: `Size` where the budget is checked first; defaults raised with the caps | **C without B:** the budgets keep their values | E7, S |
| D10 | Huge objects on Windows | A: commit all, `Size` on refusal | A, as recommended | E5 (reading) |

### D1. Polymorphic equality without a budget

**Decided (the owner, 2026-11-29):** C, as recommended.

**The question.** What should bound one `=` that the runtime's walk does, if anything?

- **A. Small: raise the default** to 1e9 or 1e10. One line. It ends the false aborts of big data up to that size and
  keeps the exponential case on shared values an abort. The image keeps the smallest budget ever given, so HOL4's
  heap patch stays.
- **B. Small: no budget by default.** `--equality-work` stays as an optional cap; 0, the default, means none, in the
  VM and in images (format 16 to 17: format 16 writes 1,000,000 for "no flag", `runtime/image.c:201`, and cannot be
  told from a cap). The 65,536 pending cap goes; a worklist that cannot grow ends with a limit's message, not a VM
  bug's. About 15 lines (E2's `b-no-budget.patch`).
- **C. Medium: B, and union-find past a bound.** **Recommended.** The first 2^20 steps are B's walk. Past them the
  walk carries on from the same pair with Adams and Dybvig's union-find over object pairs (ICFP 2008), keyed by
  address, on a fixed schedule: 20 merges, then 4,000 steps that remember nothing, repeated. About 280 lines in
  `runtime/runtime.c` (E2's `c-union-find.patch`).
- **D. Small: a budget proportional to the heap.** Rejected: it never fires on a tree, where steps are about fields,
  and it still fires on a shared value, where steps are paths (*Where we are*).

**The evidence.**
- *Real comparisons are big, not shared* (E1). The bootstrap's largest is 255 steps; the language server's oracle on
  `rune.build`, 42,895 (4.3% of today's budget); the 13 heaviest benchmarks, 3,169; `tests/basis`, 200,001. No
  workload visits a pair more than 1.58 times. HOL4's Milawa term, modelled on HOL's kernel (E1's proxy: 692,001
  combinations), takes 15,418,799 steps between fresh copies at 1.000 visits per pair: it is size, not sharing, that
  needs HOL4's override today. The deepest worklist in any real workload was 34 entries (tests/lang's deliberate one
  is 10,000).
- *Two of the three overrides are not needed* (E1): the oracle's on `rune.build`, and hs-syntax's, whose `-O2` driver
  never calls the walk. HOL4's is, under today's budget.
- *What each costs* (E2, instructions [counted]): per step 38-48 under all three. On the bootstrap, B -0.0013% and C
  -0.0072%, within noise; on the 13 heavy benchmarks at `-O1` and `-O2`, C -1.02% to +0.001%. On the shared value
  `Node (t, t)`, B grows fourfold every two levels (96.8M at depth 20, 97,711.9M at 30) while C stays flat (47.5M at 20
  and 30, 48.2M at 60, 56.7M at 10,000). A 10^7-element list costs C 3.6% more past its first 2^20 steps. C's table
  holds about 40 bytes per object reached past 2^20 steps, outside `--heap-limit` [inferred]: 12.6 MB on that list.
- *Every engine agrees* (E2): 531 runs over the JIT's eight modes and the stack VM, 0 differences; `--count` is B's and
  C's alike, and base's wherever base finishes.
- *No other implementation has a budget* (*What the implementations do*): MLton, SML/NJ, Poly/ML and MLKit generate
  equality and walk without one; OCaml's only bound is a stack of a million entries that raises `Out_of_memory`; Chez
  Scheme runs Adams and Dybvig's algorithm with a random phase length.

**Why C and not B.** B is what every other SML system does, and E1 found no real value that needs more. But B on a
shared value runs for centuries and cannot be stopped: the walk is one C call, the interrupt handler only sets a flag
(`runtime/sys/sys_posix.c:1465-1467`), and `values_equal` never polls. The REPL, which catches interrupts, would hang
on one mistaken `=`. C bounds every comparison by the objects it reaches, so "no budget" is safe to say of it. It also
terminates on the one kind of cyclic value a program can make (by an unsafe cast, E1), where B loops.

**Why union-find is sound here** [inferred]. The walk's answer is true only if no pair it compared differed.
Union-find skips a pair already in one class, and merges two objects' classes before it compares their fields; in the
stretches that remember nothing, pairs are compared and not merged. If the answer is true, the equivalence generated
by every pair whose fields the walk compared, merged or not, is a bisimulation: each pair in it either was compared
field by field, or is in a class with one that was. On acyclic values bisimilar is equal, by induction on height, and
the two roots are related. If any pair differs the answer is false, whatever was merged. So C answers exactly as the
plain walk does, on every value the plain walk finishes (E2). The prototype's comment argues from the merged pairs
alone, which the stretches that remember nothing break: M1 restates it.

**Interrupts.** Union-find removes the exponential case, not the length: a linear `=` on huge data is still one C
call. At about 5 s per 10^9 steps (E2) [timed], two equal vectors of 2^32 elements take about 21 s, and at M6's
largest arrays, hours [inferred]. So the walk also reads the interrupt flag every 2^16 steps and, when the program has
asked with `Runtime.catchInterrupt`, raises its exception from the primitive, which every engine treats as a raise
point; dropping an unused comparison drops the wait with it.

**The strongest argument against.** No real workload needs union-find, and C is about 280 lines of C where B is 15: a
second walk to keep correct, and memory outside `--heap-limit`. If the owner prefers the smaller change, B is sound,
and C can follow when a shared value is first met.

**-O2's equality functions.** They are exponential on a shared value too (E2: 74.5M at depth 20, 4,632.7M at 26), as
MLton's are, but they are compiled code, which polls. A fallback after k nodes costs +19% of the functions' own
instructions with fuel passed down, +55.6% with a counter in a global [counted, E2's `perf-fuel.tsv`]. Recommended:
leave them, and document the case. Against: under C the default `-O1` finishes in linear time where `-O2` may not,
the reverse of today's mismatch.

*SML.* The Definition gives `=` no bound; neither does the Basis. *Rune.* This revisits the owner's decision of
2026-10-12 that the runtime's budget stays as it was at `-O1` (`docs/plans/performance.md:2260-2264`); the test of the
budget (`tests/lang/rt.equality_work-limit`) keeps it by naming `--equality-work 1000000` in a `.vmargs`.

**What would reopen it.** A workload where C's table costs more than the heap's own growth would; or a concurrent
collector that moves objects during a primitive, which the address-keyed table assumes it does not (*Relation to the
other plans*).

Lands in M1.

### D2. The compile-time budgets

**Decided (the owner, 2026-11-29):** B and D, against the recommendation of B alone: the budget raised to 1e8 and the
fixed depth removed, and the redundancy check made linear in the rules as well (M2).

**The question.** Are `--type-work`, `--match-work` and `--functor-budget` set so that nothing in the repository needs
to override them, and is anything else in the compiler's analyses a limit that real programs meet?

- **A. Small: keep all three, remove the overrides.**
- **B. Small: as A, and raise `--match-work` to 1e8 and remove match analysis's fixed depth of 512.**
  **Recommended.**
- **C. Small: as B, and add "0 = unlimited"** to the option parser (`src/driver/options.sml:441-449`).
- **D. Medium: as B, and make the redundancy check linear in the rules** (indexed by the head constructor), so that
  `--match-work` bounds only truly exponential matches.

**The evidence** (E3, all [counted] with the default budgets):
- *`--type-work` is high enough.* MLton's 606 files peak at 16,066,398 steps in one declaration
  (`codegen/x86-codegen/x86-codegen.fun:10`), a margin of 3.1 over 50M; every other workload in the repository, at
  most 563,067, a margin of 89. `BASIS_EXTRA`, whose 21M steps were the reason for 50M in `423057479`, now takes
  130,740 after the performance roadmap's M2 (sharing by union-find). The 1e9 overrides predate the 50M default and
  are not needed.
- *`--match-work` is too low.* Its steps are quadratic in the rules, about 3.5 N^2 for a `fn` over N constructors
  (`lib/compiler/elab/exhaust.sml:149-158,257-265`). At the default, a `case` over 534 constructors compiles and one
  over 535 is refused (`synth/refuse.txt`); a `fun` of about 800 integer clauses is refused; MLton's
  `lib/mlton/basic/dot-color.sml:172` already uses 77%. A step costs about 36 ns, so 1e8 is at most about 4 s before a
  refusal [timed, load 11; estimate].
- *The depth of 512 refuses ordinary patterns.* A list pattern costs three levels an element and a tuple or record one
  a component: a 171-element list pattern, a 512-tuple and a 600-field record are refused (`synth/depth.txt`; 512
  fields [inferred]); `tests/lang` already reaches 386. With the cap removed a 5,000-element list pattern, a
  20,000-tuple and a 5,000-field record compile and run, at five steps an element (`synth/depth-nocap.txt`).
- *`--functor-budget` is high enough:* MLton's largest application copies 486,385 nodes of 1M.
- *What a budget buys when it fires* (E3's `timing/`): on `tests/errors/err.ty_astra-inference-limit`, 10M refuses in
  3.6 s and 591 MiB, 50M in 18.2 s and 2,285 MiB; at 1e9 the declaration grows past a 4 GiB heap before the budget
  fires. Memory grows about 25 bytes a step [inferred], and the compiler runs with no heap limit
  (`Makefile:2157-2158`), so a larger budget means the kernel's OOM killer rather than an error.

**Why not C.** "Unlimited" removes the one bound that fires before memory, on a problem that is DEXPTIME-complete;
1e9, the parser's ceiling, already lets one declaration take about 25 GB. The ceiling exists because the compiler
builds on 31-bit hosts.

**The strongest argument against B.** At 1e8 a truly exponential match takes seconds before it is refused; D fixes the
cause instead of the symptom, at the cost of rewriting the redundancy check. Against keeping 50M: MLton's code
generator spends a third of it in one declaration, mostly checking 12 functor applications in its body [timed: 2.41 of
2.75 s]), so a program with three times as many would be refused [inferred]; 200M would cover it, at about 5 GB before
a pathological declaration is refused, which a 32-bit compiler cannot hold.

*Rune.* The budgets are in the unit cache's key (`lib/compiler/driver/unitcache.sml:164-167`): changing
`--match-work`'s default changes every key once. The deliberately low settings in the tests stay
(`tests/errors/err.ty_astra-inference-limit.cargs`, `tests/runner/tools.sml:603-630`,
`tests/runner/incremental.sml:258-259`, `tests/runner/cacheflags.sml:79-83`), `cacheflags.sml:84`, which pins today's
`--match-work` default, changes with it, and `err.pat_astra-analysis-limit` gets a `.cargs` of `--match-work=1000000`.

**What would reopen it.** A program in the repository past 50M of type work, or a match that 1e8 refuses.

Lands in M2.

### D3. How long an object's length may be

**Decided (the owner, 2026-11-29):** B, as recommended, in two milestones.

**The question.** `len` is 32 bits (`runtime/value.h:111-120`): 4 GiB - 1 bytes, or 2^32 - 1 fields. The brief asks for
at least 1 TB. How does a length grow past 32 bits without taking the header's spare bits, which the heap-layout
roadmap gave to a raw-field descriptor (`docs/plans/heap-layout.md:4177-4196`)?

- **A. Medium: stay at 32 bits** and lift only the card table's cap (D4): strings to 4 GiB, pointer arrays to 32 GiB,
  no change to the image, the JIT's length code or runeopt's.
- **B. Medium: A, then a saturating escape.** **Recommended, as two milestones.** A length of 2^32 - 1 or more stores
  0xFFFFFFFF in `len`; the real 64-bit length sits in the header of the object's own chunk. Every bound check against
  the zero-extended 32-bit length stays sound unchanged (`runtime/register/jit/emit.c:180-186`); a site that uses the
  length as a size reads the escape. Only an object alone in a huge chunk can escape.
- **C. Small but rejected: 40 or 48 bits from the spare byte and the constructor tag.** It takes bits heap-layout
  D4 A has promised, and costs every length read a shift and a mask.
- **D. Large and rejected: a 16-byte header** for every object: a third more memory for list cells.

**The evidence.**
- *What A gives at no cost to lengths* (E6): on a 64-bit VM no site that reads a length needs a change while lengths
  stay 32 bits; A's work is the caps, D4's chunk layout, the 34 casts to `uint32_t` in the allocation calls, and one
  checked size computation for 32-bit machines.
- *What B costs* (E4, instructions [counted], `matrix-final-ratios.txt`): the escape over A is +0.38% on the
  bootstrap at the default tiering, +0.30% under the baseline JIT, +0.84% with the JIT off, and -0.38% under the
  low-pause collector; with A's savings, +0.18% over master at the default tiering. Of B's cost, 56M instructions of
  the bootstrap's 108M are compiled code's inline length tests, inherent to any escape, and 17M `vm_alloc`'s test
  (callgrind). A first version that tested the escape in every object's size cost +1.78%; the escape is now read
  only where a huge chunk's object can appear (33 calls of `obj_size_huge` and `obj_scanned_fields_huge`, a separate
  queue of huge objects in full collections, the copier's rare branch), the JIT's inline length and string equality
  test it, the interpreter's fast primitives decline an escaped object, and the primitives read `obj_length`
  (103 uses).
- *It works end to end* (E5): two strings of 2^32 + 16 bytes differing in their last byte compare unequal, and
  `String.compare` says `LESS`, in 1.5 s [timed, load 8-10]. A build that escapes every object of 2 MiB or more ran
  E4's differential program in 19 configurations of 20 with master's output (the twentieth timed out) (E4) [counted];
  it found a real fault on the way: an escape at 2^20 broke the collector without a nursery, because an escaped object
  must be alone in its chunk.
- *What it touches* (E6): about 120 sites, mostly mechanical once `obj_length` returns 64 bits; but a missed one fails
  silently (*Risks*).
- *Other systems* (*What the implementations do*): MLton keeps the length in a separate word, Poly/ML in 56 bits of
  its length word, SML/NJ in the descriptor above 7 tag bits; none takes it from bits promised elsewhere.

**Why two milestones.** A alone gives 4 GiB strings and 32 GiB arrays, for the cost of D4, and changes no format; B
then changes the image and every length's meaning. If the owner wants less, A stops there.

**The strongest argument against B.** Every length has two meanings, and its faults appear only past 4 GiB, where the
tests of `make check` cannot go except through the lowered-threshold build (*Testing*). Interpreted code pays about
1% (E4: `imp-for`, which reads no length, pays +1.21%, from the interpreter loop's code layout).

*Rune.* It is not one escape for both widths. The 32-bit header's 12-bit length (`docs/plans/32-bit-vm.md:22-29`)
escapes for objects that share chunks and must keep the length in the object. The 64-bit escape bends heap-layout
D4 A's "size from the header alone" for huge objects only, and takes no header bits.

**What would reopen it.** The owner's run showing a cost at 1 TB that the design did not foresee (a second level of
dirty summary, D4).

Lands in M4 and M5 (A), M6 (B).

### D4. Cards for a huge array of pointers

**Decided (the owner, 2026-11-29):** A, as recommended.

**The question.** The card table must sit before the object in its first 2 MiB, which caps an object at
1,014,845,440 bytes (*Where we are*). Where do a huge array's cards go, and what do minor collections do with them?

- **A. Medium: tables reached from the chunk's header.** **Recommended.** A huge chunk keeps a 4 KiB header page, the
  object, and after it the cards and dirty bytes, at 64-bit offsets in the `Chunk` header (`runtime/gc/gc.h:69-77`
  holds 32-bit offsets today); strings, byte arrays and real arrays get no cards and no dirty bytes at all; a
  summary byte per chunk, set by the barrier, is tested before any card is scanned or cleared; a one-entry unit map;
  an array made with no young pointer is not scanned at its first minor collection.
- **B. Medium: coarser cards for huge chunks:** a shift per chunk in the barrier.
- **C. Small: no cards; remember the object and rescan it whole** at every minor collection: work in proportion to
  its size, every time.
- **D. Medium: one table for the whole address space,** indexed by address: a reservation of 1/512 of the address
  space, and a departure from tables per chunk (`docs/plans/garbage-collector-v3.md:18-21`).

**The evidence** (E4, E5).
- *Its cost:* the bootstrap -0.20% at the default tiering, -0.16% under the baseline JIT, -0.34% under the low-pause
  collector, +0.40% with the JIT off (instructions [counted]). The barrier's card path is two instructions longer in
  C, the JIT and runeopt, and rare: 5,268,311 card stores in the whole bootstrap with the JIT off, about 10.5M
  instructions, at most 0.04% [inferred: the default tiering itself makes 4,572 card stores]. A saves up to 1.09% on
  `hashtbl_add_resizing`.
- *Minor collections do not grow with an array's size:* pointer arrays of 0.8, 2, 4, 8 and 10 GB, with young values
  stored at high indices across 81 minor and 8 full collections, all correct; the median minor pause 4.2-5.0 ms at
  every size, 74 cards scanned a minor [timed, load 8-11; counted]. On master the first minor after a 0.8 GB array is
  made scans all its 100M fields, 167 ms; on A the longest minor is 11 ms at 0.8 GB and 34 ms at 10 GB.
- *Full collections* mark the whole array, about 1.1 ns a field: 1,431 ms at 10 GB. Under the low-pause collector at
  10 GB the marking runs in 9,601 slices, the median 0.13 ms and the longest 0.67 ms.
- *Pointer-free objects cost the collector nothing:* byte arrays of 2, 4 and 8 GB take full collections of 0.06-0.09
  ms.
- With 64-bit offsets, a mapping is no longer capped at 4 GiB (`runtime/gc/chunk.c:39,74`).

**The strongest argument against.** Once a huge chunk's summary is set, a minor collection still scans its dirty
bytes, one per 32 KiB: 320 KB at 10 GB, but 32 MB a minor at 1 TB [inferred]. A second level of summary may be needed
at that size; the owner's run (B07) is the first that can show it.

*Rune.* Keeps GC v3's tables per chunk and its one barrier (*Constraints*).

**What would reopen it.** Minor pauses at 1 TB that grow with the array (the kit's B07 records them).

Lands in M4.

### D5. What `maxLen` and `maxSize` say

**Decided (the owner, 2026-11-29):** B, as recommended.

**The question.** The Basis's caps are literals today, 100,000,000 for arrays and vectors and 2^30 - 1 for strings,
the same on every machine. What should they be, and where should the value come from?

- **A. Small: a literal every host compiles,** at most 2^30 - 1: the 32-bit SML/NJ has 31-bit integers and MLton 32
  (E6). It cannot meet the brief.
- **B. Medium: a value per width from a primitive at load,** **Recommended.** As `Int.precision` already is
  (`lib/basis/int.sml:12-19`) and as Poly/ML does (`polyml/basis/LibrarySupport.sml:133-140`): the runtime's real
  bound for each element size on the machine that runs the program; the hosts of `tests/basis` give their own through
  `tests/basis/host/rune-prim.sml`.
- **C. Medium: one value on every VM from a primitive,** the largest any width allows, the primitives checking the
  real bound and raising `Size` below it. MLton is its precedent: 2,147,483,647 on every width, from its 32-bit `Int`
  (`/home/ruud/reference/mlton/basis-library/arrays-and-vectors/sequence0.sml:46-69`).

**The evidence.**
- *No literal is true on 64-bit* (E5): the bound there is the address space, the memory or `--heap-limit`. Linux grants
  `MAP_NORESERVE` mappings of up to 64 TiB on this machine and refuses at 128 TiB (`probe32/mapprobe64.txt`)
  [counted].
- *The hosts* (E6): MLton's `Int` has 32 bits (maxLen 2^31 - 1), the 32-bit SML/NJ's 31 (16,777,215), the 64-bit SML/NJ,
  Poly/ML and MLKit 63 (2^56 - 1, 2^56 - 1, 2^38): no literal above 1,073,741,823 may stand in `lib/basis` or
  `lib/compiler`.
- *What pins today's values* (E6): one expectation (`tests/lang/basis.string_ops.expected:11`), two doc examples
  run as tests that pin 100,000,000 (`lib/basis/sig_array.sml:36`, `mono_sigs.sml:264`) and one that pins
  `maxLen = String.maxSize` (`mono_sigs.sml:71`), twelve primitive descriptions and their
  generated copies, the docs. The tests of `tests/basis` compute from `maxLen` and adapt.
- *Every SML system but MLKit computes it* (*What the implementations do*): MLton, SML/NJ and OCaml from the word
  size when their library is built, Poly/ML from the runtime at load. Rune has one bytecode for both widths, so only
  the load-time form fits.

**The values.** After M5, on 64-bit machines: strings and byte vectors 2^32 - 2 bytes, arrays and vectors 2^32 - 2
elements (0xFFFFFFFF is kept for M6's escape). After M6: half the user address space, in bytes for strings and in
elements of eight bytes for arrays: 2^46 bytes and 2^43 elements on x86-64 Linux with 4-level paging (64 TiB), 2^38
and 2^35 on a 39-bit aarch64 kernel. On 32-bit machines (D7): 0x7fff0000 bytes (E5's prototype bound, 2^31 - 2^16) and
(0x7fff0000 - 8) / 8 = 268,427,263 elements. [inferred from E5's probes; the owner picks the fraction.]

**Why B and not C.** C prints the same value everywhere, which keeps `make test-portability`'s outputs equal across
widths and saves one expectation file and two doc examples. But it makes `maxLen` a promise the 32-bit VM cannot keep
for any request past 2 GiB, where B says what is true.

**The strongest argument against.** A value from the machine makes the printed `maxLen` differ between widths and
between kernels; an image restored on another machine keeps the value it was saved with (harmless, because the
primitives check the real bound, but untidy).

*SML.* The Basis asks `Size` above `maxLen` and says nothing of memory below it; with D6 a request below `maxLen`
that cannot be met raises `Size` too, which `General.Size`'s words allow [inferred].

**What would reopen it.** A host that cannot be given its own value.

Lands in M5 (to the 32-bit length) and M6 (to the address space).

### D6. Which limit becomes which exception

**Decided (the owner, 2026-11-29):** B with C, as recommended (confirmed by the owner the same day): synchronous
`Size` by default, and asynchronous exceptions only by the program's own call.

**The question.** The brief asks that a resource limit become an SML exception the program may catch, where that is
sound and safe, and that only bugs and malformed bytecode end the VM. Which limits, which exception, raised where,
and by whose choice?

- **A. None: document the aborts.** Every limit stays a status 2, with honest messages.
- **B. Medium: synchronous `Size` by default, nothing asynchronous.** **Recommended, with C's opt-in.** A primitive
  whose request cannot be met refuses it before it does anything else and raises `Size`: a length past the object
  cap, a request that does not fit under `--heap-limit` after a collection, a mapping the system refuses. A
  try-allocation that changes nothing when it fails, and the built-in exceptions made once at start, so that raising
  allocates nothing.
- **C. Medium: B, and asynchronous exceptions by the program's choice.** A program that asks, through a primitive in
  the manner of `Runtime.catchInterrupt`, and gives the exception to raise, gets it at the next poll when its stack
  passes the limit, or when the heap passes a soft limit below `--heap-limit`, with a reserve so its handler can run.
  Without asking, nothing changes.
- **D. Large: asynchronous exceptions by default.** Rejected (below).
- **E. A new exception** (`Runtime.HeapExhausted`, `Runtime.StackOverflow`) instead of `Size`, for B's cases.

**The evidence.**
- *Synchronous `Size` is exact on every engine* (E7, prototype 1). Eleven primitives refuse before acting; on 6
  programs times 18 configurations (both interpreters, the JIT's tiers with and without `--deopt-stress`,
  `--gc-stress` and `--gc-verify`, the low-pause and compacting collectors, no nursery, runeopt) it passes 108 of 108
  [counted], where master fails all 108, with status 2. Output and `--count` are the same at every JIT tier.
  `tests/lang` passes 762 of 763 in six configurations; the one change is `rt.gc_heap-limit`, which now raises `Size`
  where it expected status 2.
- *It needs no new raise point.* Every `PRIM` already is one (`runtime/register/regops.h:391`, `live.c:104-110`). The
  compiler reads a primitive's effects only to drop an unused call (`lib/compiler/core/simplify.sml:102-106,1503`,
  `shake.sml:26`). Dropping an unused allocation drops its demand too, so a primitive that raises `Size` only for a
  resource may stay removable; one that raises `Size` for a length past `maxLen`, which the Basis requires, must say
  `Raises`. `array_to_vector`, `Vector.tabulate`'s second allocation, is today the one that ends the run where its
  sibling `array_new` raises (`runtime/prims.c:1773-1779`; E7's `t6`).
- *The built-in exceptions made once* add 192 bytes at start; 482 of the 510 benchmarks count exactly 144 more bytes
  and 6 more objects, and those that raise often count less (E7's `counts/packets.txt`) [counted].
- *What can be refused before acting* (E7's catalogue): of 90 resource stops in `runtime/`, 23 sit in a primitive
  that can check first (7 of the heap, 9 of IntInf's budgets, 7 buffers sized by the request); 6 are the stack,
  reachable only at a poll; 3 are equality's (D1 removes them); 4 are GMP's hooks, 22 small `malloc`s and 32 the
  collector's, the JIT's and start-up's, which stay aborts.
- *Asynchronous exceptions work only at polls and only by choice* (E7, prototype 2). Stack overflow caught ten times
  and re-armed passes 15 configurations of 16, and the sixteenth under gentler stress; a soft heap limit passes 14 of
  17, and 15 with the rerun, failing in runeopt's code, which
  does not poll, and once without a nursery. The point of delivery differs by engine today (17,146,834 instructions
  interpreted against 17,144,861 under the JIT, the same output), which the JIT's oracle would flag: delivery must be
  at one point on every engine, a callee's entry once its frame is made, where the JIT already polls.
- *rhc.* With the opt-in given by an environment variable, rhc's catch-all turned a stack overflow into
  `rhc: bottom: StackOverflow:`, status 1, against ruling 58 (E7's `tests/rhc.neither.tsv`). Asked for by the
  program's own call, it reaches only programs that make the call, and rhc makes none.
- *What the others do* (*What the implementations do*): every system refuses an over-large request synchronously;
  of the systems that raise on exhaustion, only Poly/ML and HotSpot do so from a limit of their own, derived from
  physical memory; OCaml and .NET raise only when an allocation fails.

**Why not D.** A `handle _ =>` anywhere would swallow the exception, and HOL4 has 640 of them in 164 files (`git grep`
in `corpus/hol4/HOL` at `65ab0d8e6`) [counted]; an exception at an allocation without a raise point would need every
allocating instruction made one. Marlow and others make asynchronous exceptions safe only with scoped masking (PLDI
2001, section 5), which SML lacks.

**Why `Size` and not E.** `General.Size` is "an attempt to create an aggregate data structure ... whose size is too
large": a request the heap cannot hold is that. A new exception would be one more thing for a handler to name, and
every SML library already handles `Size` where it builds large things. C's exceptions are the program's own, as
`catchInterrupt`'s is.

**The strongest argument against.** Today's abort is plain; a `Size` from the heap limit can be swallowed by
`handle _ =>` and the program carries on in a state its author did not foresee. A refusal also cannot tell "this
request is too big" from "the heap is full of other data". Against C: a second mechanism to keep exact on every
engine (the point of delivery, the reserve, images), absent from runeopt, and of use mainly to REPL-like programs.

*SML.* The Basis requires `Size` above `maxLen` and says nothing of memory; raising it below `maxLen` for a request
that cannot be met is within `General.Size`'s words [inferred]. *Rune.* No new exit status: a limit that stays an
abort keeps status 2, but the 34 resource stops that now report as a VM fault (`vm_fatal`) report as limits, and the
three `abort()` calls get a status in `docs/runtime.md`'s table.

**What would reopen it.** A miscompilation from a resource `Size` raised by a removable primitive; a need for heap
exhaustion as an exception in runeopt's code.

Lands in M3 (synchronous) and M7 (the opt-in).

### D7. The largest object on a 32-bit machine

**Decided (the owner, 2026-11-29):** B, as recommended.

**The question.** The brief says 1 GB is reasonable on 32-bit machines, and asks for 2-3 GB if nearly free.

- **A. None: keep about 1 GiB.**
- **B. Small: up to 0x7fff0000 bytes (2^31 - 64 KiB), with `Size` when the mapping is refused.** **Recommended.**

**The evidence** (E5, `probe32/`) [counted]. A 32-bit process on this 64-bit kernel has 4 GiB of address space. Its
largest single mapping is 2,706,046,976 bytes at start, 2,155,544,576 after 512 MB has been mapped, and 1,448,345,600
after 1,536 MB. Master's 32-bit VM stops at about 1.01 GB. The prototype's, with its bound raised to 0x7fff0000,
made objects of 2,143,289,344 bytes with 0 or 256 MB live, and 1,441,792,000 with 1 GB live; at 1,450,180,608 its
mapping was refused, which ends that prototype with "out of memory" (nothing between was tried; M3's path makes it
`Size`). It costs nothing beyond D4 A and a raised bound. Arrays stop at (0x7fff0000 - 8) / 8 = 268,427,263 elements,
within what the checked size computation of M3 holds (`runtime/value.h:426-431` wraps at 2^29 today).

**The strongest argument against.** What a program gets depends on when it asks: 2 GB early, 1.4 GB once a gigabyte
is live, less on a 32-bit kernel's 3 GiB. "Nearly free" holds for the VM, not for the program's predictability; `Size`
on refusal is what makes it safe.

**What would reopen it.** A 32-bit platform whose loader fragments the address space early, so that 2 GB is never to
be had.

Lands in M4.

### D8. A default heap limit

**Decided (the owner, 2026-11-29):** A, against the recommendation: no default limit. `Size` for a request the heap
cannot hold comes from `--heap-limit` when one is given, or from a mapping the system refuses; without either, on
Linux, an over-large program is still killed by the kernel. M10 is dropped, and `docs/runtime.md` says this (M3).

**The question.** Without `--heap-limit` the heap may grow to the machine's memory (`runtime/gc/copy.c:461-464`).
Should there be a default limit?

- **A. None: keep "unlimited".**
- **B. Small: a default derived from the machine:** a fraction of physical memory, or of the control group's limit
  where one is set; `--heap-limit 0` means unlimited, and a flag or image overrides it. **Recommended,** at a generous
  fraction.

**The evidence.** Linux grants `MAP_NORESERVE` mappings up to 64 TiB on this 31 GB machine, refusing only at 128 TiB;
without `MAP_NORESERVE` it refuses from 64 GiB (E5's `probe32/mapprobe64.txt`) [counted]. So with no limit an
over-large request is never refused: it is killed by the kernel while it is being filled [inferred, not provoked],
and on a shared machine the kernel may kill another process instead. D6's `Size` on a refused request can only fire
if something refuses. Poly/ML (80% of physical memory) and HotSpot (25%) derive a default; they are the two systems
whose exhaustion exception comes from a limit of their own, below the point where the kernel steps in. OCaml and .NET
raise too, but only when an allocation fails, which under Linux's overcommit rarely comes first [inferred] (*What the
implementations do*).

**The strongest argument against.** Programs that run near the machine's memory today would stop; several VMs on one
machine (a `make -j16` of tests) would each assume the whole of it; the limit must count the collector's tables and
the stack; and the same program would behave differently on two machines.

*Rune.* A derived default changes no count (`runevm --count` never meets it on the suites) but does change when a
program near the limit collects; images keep their own limit as today (`runtime/image.c:615-623`).

**What would reopen it.** Users who run Rune under a container's limit, where the control group already bounds memory
and a fraction of the host's would be wrong.

Lands nowhere: M10 is dropped (decided A).

### D9. IntInf's budgets

**Decided (the owner, 2026-11-29):** C without B, against the recommendation of both: `Size` where the budget is
checked first, and the budgets keep their values and bounds. The owner's reason: IntInf's limits are there to avoid
soundness issues of the kind Lean has had, so they are not raised with the caps.

**The question.** `--intinf-max-bits` (128M bits) and `--intinf-gmp-memory` (256 MiB) end the VM today, by design
(`docs/language.md:308`, `7a3b49db2`). Should they raise?

- **A. Small: keep the aborts,** fix their messages and document them.
- **B. Small: raise the defaults** as the string and array caps rise: the upper bound of `--intinf-max-bits` exists so
  that a number's binary text fits a string and the scanner's scratch fits an array (`docs/runtime.md:36-42`).
- **C. Small: `Size` where the budget is checked before computing** (`vm_intinf_check`, `runtime/intinf.c:289-292`),
  as Poly/ML raises `Size` for a bignum past its largest object; the GMP hook's memory limit stays an abort.
  **Recommended, with B.**

**The evidence.** The budget checks are pre-checks in a primitive, so a raise there is exact on every engine (E7). The
seven `intinf_*` primitives are `Allocates` only (`src/isa/prims.sml:880-914`); marking them `Raises` costs 95-209
bytes of bytecode a program and 6-15 instructions a run, +0.00018% of instructions over 115 IntInf benchmarks, with
the same allocation and every check passing (E7's `d9/`) [counted]. GMP's hooks cannot unwind
(`docs/runtime.md:54-59`), so a limit met inside GMP stays an abort. No other system caps bignums by a policy of its
own; Poly/ML and Chez raise for an over-long result, checking the size first (*What the implementations do*).

**The strongest argument against** (X's, E7): `IntInf` has no precision, so `Overflow` would be a deviation, and
`Size` names a size the program asked for, which `a * b` does not obviously do; the abort was chosen on purpose. For
C: a REPL or a HOL session cannot recover from an accidental `IntInf.pow (2, 1099511627776)` today.

*SML.* `IntInf` has no precision (`precision = NONE`), so `Overflow` from its arithmetic would deviate from the Basis;
`General.Size` speaks of an aggregate "whose size is too large", which a number past the budget's bits is in Rune's
representation, and which Poly/ML raises for the same case [inferred].

**What would reopen it.** A Basis reading under which `Size` from arithmetic is wrong.

Lands in M8.

### D10. Huge objects on Windows

**Decided (the owner, 2026-11-29):** A, as recommended.

**The question.** Windows commits a whole mapping when it is made (`runtime/sys/sys_win.c:4172-4186`), where Linux
reserves it and touches pages as they are used. How should a huge object be mapped there?

- **A. Small: commit it all, and raise `Size` when the commit is refused.** **Recommended** [read only].
- **B. Medium: reserve, then commit as the object is filled and its tables are touched.**

**The evidence** [read; `runevm.exe` was not run]. An object is filled when it is made (`Array.array`, `CharVector`'s
constructors), so committing it at once costs nothing that filling it would not; D4 A already drops the tables of
pointer-free objects, which were most of what a huge mapping committed for nothing. A refused commit is a refused
mapping, which D6 turns into `Size`.

**The strongest argument against.** Untested; and a pointer array's cards and dirty bytes still commit with it.

**What would reopen it.** A Windows run (not yet made) in which committing a huge pointer array's tables costs more
than its fill.

*Rune.* `runtime/sys/sys_win.c` is also the win32 work's (*Relation to the other plans*): M4's Windows part waits for
that work's branches or goes through them.

Lands in M4.

## The milestones

Each milestone is one commit or a few, and each commit leaves `make check` green. One that touches the runtime also
passes `make test-portability` and `make test-windows`; one that touches the compiler's sources passes the host builds
and `make check-cross`; one that changes counts updates `examples/benchmarks/count-budgets.tsv` in the same commit.
The sizes are lines of code and tests [estimate], from the prototypes where there is one.

**Order.** M1 and M2 stand alone and can go first, side by side. M3 comes before everything that raises `Size` or
lifts a cap. M4, M5 and M6 follow one another: chunks, then the 32-bit length's full reach, then the escape. M7 and
M8 need only M3. M10 was dropped by D8. M9 needs M6 for its full run, and can deliver its kit, with the cases that
pass by then, after M5.

| Milestone | Rests on | After | Size [estimate] |
|---|---|---|---|
| M1. Equality without a budget | D1 | none | 450 |
| M2. The compile-time budgets | D2 | none | 350 |
| M3. Refusing a request: synchronous `Size` | D6 B | none | 900 |
| M4. Huge-object chunks | D4, D7, D10 | M3 | 900 |
| M5. The Basis's caps to the 32-bit length | D5, D3 A | M4 | 500 |
| M6. The length escape | D3 B, D5 | M5 | 1,500 |
| M7. Asynchronous exceptions by the program's call | D6 C | M3 | 700 |
| M8. IntInf's budgets as `Size` | D9 | M3 | 200 |
| M9. The air-gap kit | the owner's request | M5 (part), M6 (all) | 1,000 |
| M10. A default heap limit (dropped: D8 decided A) | D8 | | |

### M1. Equality without a budget (D1; size, about 450 lines [estimate]; after none)

* **What:**
  - `values_equal` (`runtime/runtime.c:171-250`) runs with no budget by default; past 2^20 steps it continues as
    Adams and Dybvig's union-find over object pairs, keyed by address, on a fixed schedule (20 merges, then 4,000
    steps that remember nothing, repeated), in an out-of-line function marked not to be inlined (E2: inlining it cost
    +0.555% on a benchmark). The schedule's constants are named and documented.
  - The walk reads the interrupt flag every 2^16 steps and, when the program has asked with
    `Runtime.catchInterrupt`, raises its exception from the primitive (D1, *Interrupts*): a linear walk over two
    vectors of 2^32 elements takes about 21 s [inferred].
  - The 65,536 pending cap goes; the worklist's index widens to `size_t` (`runtime.c:172`); a worklist or table that
    cannot grow ends with a limit's message (`vm_limit`), not `vm_fatal`.
  - `--equality-work N` stays as an optional cap; 0, the default, means none, in the VM, in native programs'
    `RUNEVM_OPTIONS` and in images (format 16 to 17: `runtime/image.c:201,615-623`); a restore keeps the smaller of two
    caps and "none" only if both are none; format-16 images are refused with a message.
  - The overrides go: `Makefile:476`, `Makefile:2253`, `tests/runner/hssyntax.sml:108`. `corpus/hol4.md:227-234` is
    rewritten, and the HOL4 fork's `tools-rune/configure.sh` stops writing the budget into its image (a change to the
    fork, made with it). That script today refuses master's images altogether: it looks for the header of format 15,
    and master writes 16 (defect 26); removing the patch removes the refusal.
  - Docs: `docs/language.md:215`, `docs/bytecode.md:854-877`, `docs/runtime.md`'s flag list;
    `docs/plans/performance.md`'s decision of 2026-10-12 noted as revisited.
* **What does not land:** a fallback in `-O2`'s equality functions (D1: left as they are, documented); a budget's
  return as the default.
* **Starts from:** `results/E2/c-union-find.patch` (+280 -30, 6 files); its comment's soundness argument is replaced by
  D1's, over every compared pair.
* **Rests on:** D1.
* **Done when:**
  - `rt.equality_work-limit` passes with a `.vmargs` of `--equality-work 1000000`; new tests: a shared value 60 deep
    equal and unequal at its last leaf, a structure 10^6 deep through first fields, a 10^7-element list, a cyclic value
    made by `RuneDynamic.cast`, each on every engine of `tests/runner/oracles.sml:400-408` and the stack VM;
  - `tests/runner/tools.sml:1117-1153` rewritten for "none" and the cap; a format-16 image refused;
  - the bootstrap and the heavy benchmarks within 0.3% of instructions (E2: the bootstrap -0.007%, the heavy benchmarks
    at most +0.001%);
  - `make test-lsp-oracle` and the hs-syntax tier pass with no override.
* **Touches:** `runtime/runtime.c`, `runtime/image.c`, `runtime/main.c`, `runtime/vm.h`, `runtime/native/native.c`,
  `runtime/register/isa_regs.c`, `runtime/stack/isa_stack.c`, `Makefile`, `tests/lang/rt.equality_*`,
  `tests/runner/tools.sml`, `tests/runner/hssyntax.sml`, docs.

### M2. The compile-time budgets (D2; size, about 350 lines [estimate]; after none)

* **What:**
  - The four `--type-work=1000000000` overrides go (`scripts/gc-eval.tsv:100`, `tools/measure/perf-units.sml:40`,
    `tests/runner/mltonincremental.sml:45`, `tests/runner/layerchecks.sml:87`) with their mentions in
    `docs/performance.md:495,599`; `--type-work` stays at 50M.
  - `--match-work`'s default becomes 100,000,000 (`lib/compiler/elab/exhaust.sml:11`); the fixed depth of 512 goes
    (`:22-23`); `err.pat_astra-analysis-limit` gets a `.cargs` of `--match-work=1000000`.
  - **The redundancy check made linear in the rules** (D2 D): beside the pattern matrix, a table from the first
    column's head to its rows and a list of the rows that begin with a wildcard, both in the rules' order;
    `specialize` reads the head's rows and the wildcard rows instead of filtering every row
    (`lib/compiler/elab/exhaust.sml:149-158`); `heads` is the table's keys in order of first appearance (`:129-136`),
    so that the warnings name the same missing case as today; `checkRedundant` adds each rule to the index as it goes
    instead of reversing the prefix for every rule (`:257-265`).
  - The stale reasons are corrected: `docs/plans/type-checker.md:86-91`, `tests/basis/xc2/README.md:60-62`.
* **What does not land:** "0 = unlimited"; a choice of column other than the first (a first column of wildcards gains
  nothing from the index; usefulness stays NP-complete in general, which is why the budget stays).
* **Starts from:** `results/E3/worktrace-nodepth.patch` (the depth cap's removal); no prototype of the index.
* **Rests on:** D2 B and D.
* **Done when:** E3's `synth/cons535.sml`, `cons1000.sml`, `depth-list-171.sml`, `depth-tuple-512.sml` and a 512-field
  record compile and run as `tests/lang` programs; a `case` over 10,000 constructors takes steps in proportion to its
  rules, not their square (`RUNE_WORK_TRACE`, E3's patch); every warning of `tests/` (redundant rules, missing cases
  and their witnesses) is the same as before, byte for byte; `err.pat_astra-analysis-limit` still exceeds its budget,
  with a pattern that is hard for the indexed check too; MLton's 606 files compile with no override at every level the
  runners use; `tests/runner/cacheflags.sml` passes with the new default in the key; the host builds pass.
* **Touches:** `lib/compiler/elab/exhaust.sml`, the four files above, `tests/runner/cacheflags.sml`, `tests/errors/`,
  `tests/lang/`, docs.

### M3. Refusing a request: synchronous `Size` (D6 B; size, about 900 lines [estimate]; after none)

* **What:**
  - **The allocation contract.** A try-allocation (`vm_try_alloc` and its kin) that returns NULL and changes nothing
    when the request exceeds the object cap, cannot fit under `--heap-limit` after a collection, or is refused a
    mapping (`runtime/gc/chunk.c:22,32,39,71,74,79`, `gc/copy.c:581`, `gc/los.c`); the plain allocation keeps
    aborting, for everything that cannot raise.
  - **One checked size computation** for every object (`obj_payload_bytes`, `runtime/value.h:426-431`), overflow-safe on
    32-bit machines.
  - **The built-in exceptions made once** at start (`runtime/runtime.c:309-316,352-353`), so that raising allocates
    nothing.
  - **`Size` from every primitive that sizes an object by its argument,** checked before any side effect: E7's eleven
    (`array_new`, `bytes_new`, the list conversions, vector and string concatenation, `implode`, `array_to_vector` and
    the rest of `results/E7/catalogue.md`'s 23 that can raise synchronously) and the buffers sized by the request
    (`posix_read`, `file_read_vec`, socket receive, `term_read`, `rt_random_bytes`, `rt_link`, `date_format`'s buffer
    at `prims.c:893-895`); `prims.c:1485`'s `vm_fatal` becomes `Size`.
  - **Primitives that raise `Size` for a length past `maxLen`** are marked `Raises` (`src/isa/prims.sml`); those that
    raise it only for a resource stay removable (D6).
  - **Truthful caps until M4:** `MAX_STRING` and `String.maxSize` no larger than the object cap
    (`runtime/prims.c:56`, `lib/basis/string.sml:10`); `read_all` and `read_line` check their sizes and their
    `realloc` (`prims.c:1919-1950`); `RuneRuntime.randomBytes` raises instead of clamping (`prims.c:2802`).
  - **Honest stops:** the 34 resource stops that report through `vm_fatal` report as limits; the three `abort()`
    calls are given a status in `docs/runtime.md:766-781`; `--stack-size` bounds the sum of values, frames and
    handlers, not each (E7: 3.5 GiB resident at the 1 GiB default), and native programs accept it.
  - `docs/runtime.md` says that with no `--heap-limit` (there is no default, D8 A) an over-large program on Linux meets
    the kernel's OOM killer, not `Size`.
  - `examples/benchmarks/count-budgets.tsv` updated (+144 bytes, +6 objects for most programs, E7).
* **What does not land:** asynchronous exceptions (M7); any cap above today's (M4, M5).
* **Starts from:** `results/E7/e7-prototypes.patch` (prototype 1: `chunk.c`, `copy.c`, `heap.c`, `los.c`, `prims.c`,
  `runtime.c`, `vm.h`; prototype 2 left out), `results/E7/catalogue.md`.
* **Rests on:** D6 B.
* **Done when:** E7's `t1`-`t6` as `tests/lang/rt.size_*` pass on the 18 configurations of E7 (both interpreters, the
  JIT's tiers with and without `--deopt-stress`, `--gc-stress`, `--gc-verify`, low-pause, compaction, no nursery,
  runeopt); `rt.gc_heap-limit` expects `Size`; a string of 1,014,845,433 bytes raises `Size` (E5's
  `progs/caps.rbc`); `file_read_all` of a sparse file of 2^32 + 10 bytes raises `Size`; `tests/hs` unchanged.
* **Touches:** `runtime/gc/{chunk,copy,los}.c`, `runtime/heap.c`, `runtime/value.h`, `runtime/vm.h`,
  `runtime/runtime.c`, `runtime/prims.c`, `src/isa/prims.sml` (and its generated `runtime/prims.def`),
  `lib/basis/string.sml`, `tests/lang/`, `docs/runtime.md`, `docs/language.md`,
  `examples/benchmarks/count-budgets.tsv`.

### M4. Huge-object chunks (D4, D7, D10; size, about 900 lines [estimate]; after M3)

* **What:**
  - An object larger than half a chunk gets a mapping of its own laid out as a huge chunk: a 4 KiB header page, the
    object, then its cards and dirty bytes at 64-bit offsets in the `Chunk` header (`runtime/gc/gc.h:69-77`); no cards
    and no dirty bytes for strings, byte arrays and real arrays; none of the trailing tables a shared chunk needs
    (`chunk.c:26-34`); a one-entry unit map (`gc/los.c:20,36`).
  - A summary byte per huge chunk, set by the barrier, tested before cards are scanned or cleared (`gc/minor.c:328`,
    `gc/los.c:129`); a new array with no young pointer not scanned at its first minor (`minor.c:375-380`).
  - The barrier in C (`gc_remember`, `gc.h:239-244`), the JIT (`register/jit/masm.c:1794-1830`) and runeopt's templates
    (`src/opt/x64_layout.sml:313-326`), regenerated by `make templates` in the same commit: with stale templates the
    native barrier writes the card where the old layout had it, and a huge pointer array loses its young pointers
    (E8: B07 under the tree's runeopt, "round 1 at 0").
  - Mappings past 4 GiB. The primitives' caps do NOT rise here: they rise in M5, together with the Basis's (E8 on E4's
    prototype: raising the primitives' caps alone made 15 array structures stop raising `Size` at `maxLen + 1`,
    because the Basis relied on the primitive's check, and let `String.concat` make a 4 GiB string while
    `String.maxSize` said 2^30 - 1).
  - 32-bit VMs: the bound raised to 0x7fff0000 bytes, `Size` on refusal (D7).
  - Windows: commit all, `Size` on a refused commit (D10), after or through the win32 work's branches.
  - The two faults E4 found: a huge chunk of exactly 2 MiB must not be pooled; a static assertion that no shared
    chunk's object can exceed the huge threshold.
* **What does not land:** the length escape (M6); the Basis's new caps (M5).
* **Starts from:** `results/E4/protoA-huge-chunks.patch` (+175 -65, 11 files).
* **Rests on:** D4 A, D7 B, D10 A.
* **Done when:** `make test-native` (its template check) passes; pointer arrays of 100,000,000 elements, already huge
  chunks under today's caps, keep young values stored at high indices across minor and full collections on every
  engine and collector; their first minor collection does not scan them, and minor pauses do not grow with their
  number (`--gc-log`); the bootstrap's instructions within *Measuring*'s bars (E4: -0.20% at the default tiering,
  +0.40% with the JIT off); E4's test-gc ways pass. Objects past today's caps wait for M5.
* **Touches:** `runtime/gc/{gc.h,chunk.c,los.c,minor.c,copy.c,mark.c}`, `runtime/heap.c`, `runtime/register/jit/masm.c`,
  `src/opt/x64_layout.sml`, `runtime/sys/sys_win.c`, `runtime/prims.c`, `tests/`, `docs/runtime.md:144-156,1008-1016`.

### M5. The Basis's caps to the 32-bit length (D5, D3 A; size, about 500 lines [estimate]; after M4)

* **What:**
  - **One source for the caps.** A primitive that gives the runtime's bounds per element size, which the primitives
    themselves check and the Basis reads, so that the two can never disagree (E8's B01); `Array.maxLen`,
    `Vector.maxLen`, `String.maxSize` and the monomorphic structures' values computed from it at load, as
    `Int.precision` is (`lib/basis/int.sml:12-19`); the literals at `lib/basis/array.sml:8`, `vector.sml:7`,
    `byte_array_fn.sml:18`, `mono_real.sml:10`, `string.sml:10`, `stringcvt.sml:27` and the primitives' 100,000,000s
    (`runtime/prims.c:1737, 1763,1793,2949,3158`) replaced.
  - On 64-bit machines: 2^32 - 2 bytes and 2^32 - 2 elements; on 32-bit, 0x7fff0000 bytes and 268,427,263
    elements (D5).
  - The hosts' shim gives each host its own (`tests/basis/host/rune-prim.sml:398-522`); the compiler's pickles
    re-read their cap (`lib/compiler/util/pickle.sml:20-29`).
  - The pins: `tests/lang/basis.string_ops.expected:11`, the doc examples `lib/basis/sig_array.sml:36`,
    `mono_sigs.sml:264,71`, the primitives' descriptions (`src/isa/prims.sml`), `docs/language.md:240,277,280`,
    `docs/bytecode.md:752-760`, `docs/runtime.md:1008-1016`.
  - `make check-big`: the kit's cases at up to about 10 GB a single object here, outside `make check`.
* **What does not land:** lengths past 32 bits (M6).
* **Rests on:** D5 B.
* **Done when:** `tests/basis` passes on Rune and on every host; `make test-portability` passes with the per-width
  expectations; `make check-big` passes: E5's huge objects up to 10 GB (pointer arrays with young values at high
  indices across minor and full collections, byte arrays, a 4 GiB - 2 string); the 32-bit VM makes a 2 GB object at
  start and raises `Size` when its mapping is refused; the kit's B01 passes on every engine (every `maxLen + 1`
  raises `Size`).
* **Touches:** `lib/basis/`, `runtime/prims.c`, `src/isa/prims.sml`, `tests/basis/host/rune-prim.sml`,
  `lib/compiler/util/pickle.sml`, `tests/`, docs, `Makefile`.

### M6. The length escape (D3 B, D5; size, about 1,500 lines [estimate]; after M5)

* **What:**
  - `len` saturates at 0xFFFFFFFF; the real length sits in the huge chunk's header; `obj_length` returns 64 bits and
    every size-use site of E6's checklist reads it (`results/E6/checklist.md`: the S32 class, the field indices, the
    collectors' loops, `string_concat_list`'s offset `prims.c:1719-1720`, the equality worklist).
  - The escape read only where a huge chunk's object can be: `obj_size_huge`, `obj_scanned_fields_huge`, the full
    collection's queue of huge objects, the copier's branch; the JIT's inline length and string equality, runeopt's
    `length` (below), the interpreter's fast primitives declining escaped objects.
  - Equality over an escaped object is D1's one walk with a 64-bit index, not a fresh walk per field (E4's
    `huge_equal` restarted the budget per field: E8's B11), and costs `life` no more than the bar (E4's prototype:
    +0.93% at the default tiering).
  - runeopt's inline `String.size` and `length` read the escape (`src/opt/x64.sml:166-170`): on E4's prototype the
    native program read 4,294,967,295 for a string of 4,294,967,312 bytes (E8: B05 at full size, engine n).
  - Images store escaped objects (a new format) or refuse them with a message (E4's prototype raises `OS.SysErr` from
    `Runtime.save`); runeopt's `--from-image` lifts its 134,217,727 cap (`src/opt/rbcimage.sml:85`); `Runtime.share`'s
    object numbers widen to 64 bits (`runtime/gc/share.c:32,85,92`).
  - `MAX_STRING` and the field cap, and with them D5's values, to half the user address space (2^46 bytes on x86-64
    Linux).
  - A test VM whose escape threshold is 2 MiB, run in `make check` on every engine and collector (E4 found a real
    fault with it).
  - A second level of dirty summary for huge chunks, if the owner's run shows minor pauses growing at 1 TB (D4).
* **What does not land:** an escape on the 32-bit header (`docs/plans/32-bit-vm.md`'s, a different design).
* **Starts from:** `results/E4/protoAB-final.patch` (+611 -279, 22 files, A included).
* **Rests on:** D3 B, D5 B.
* **Done when:** the escape-threshold VM passes `tests/lang` and the GC tests on every engine and collector; two
  strings of 2^32 + 16 bytes compare as E5's did; a 5 GiB string and its substring, `^` and `=` work; the bootstrap's
  instructions within 0.3% of master at the default tiering (E4: +0.18%); the kit's B05 and B12 pass here at full size
  (B11 past 2^32 elements needs about 114 GiB: the owner's run).
* **Touches:** `runtime/value.h`, `runtime/vm.h`, `runtime/heap.c`, `runtime/gc/*`, `runtime/prims.c`,
  `runtime/runtime.c`, `runtime/image.c`, `runtime/register/fastprim.h`, `runtime/register/jit/{masm.c,emit.c}`,
  `src/opt/{x64.sml,x64_layout.sml,rbcimage.sml}`, `lib/basis/`, `tests/`, docs.

### M7. Asynchronous exceptions by the program's call (D6 C; size, about 700 lines [estimate]; after M3)

* **What:**
  - A primitive, in the manner of `rt_interrupt_catch` (`runtime/prims.c:2909-2917`), by which a program asks for an
    exception of its own when its stack passes `--stack-size`, or when its heap passes a soft limit below
    `--heap-limit`; kept by images; never an environment variable or a VM flag.
  - Delivered at one point on every engine, a callee's entry once its frame is made (where the JIT polls), with a
    stack reserve for the handler; maskable as `Runtime.maskInterrupt` is; re-armed by the program.
  - Not in runeopt's code, which does not poll (`docs/runtime.md:838-839`): there the limit stays an abort, and the
    documentation says so.
* **What does not land:** asynchronous exceptions by default (D6 D).
* **Starts from:** prototype 2 of `results/E7/e7-prototypes.patch`, with its opt-in changed from `RUNE_E7_LIMITS` to
  the primitive.
* **Rests on:** D6 C.
* **Done when:** E7's `a1` and `a2` pass on every engine but runeopt, with the same instruction count compiled and
  interpreted (the JIT's oracle); `tests/hs` unchanged and `tests/hs/lang/std.eq.neither_loops` still status 2;
  without the call, both limits end as today.
* **Touches:** `runtime/runtime.c`, `runtime/prims.c`, `runtime/register/interp.c`, `runtime/register/jit/compile.c`,
  `runtime/stack/interp.c`, `lib/basis/runtime.sml`, `docs/runtime.md`, `tests/lang/`.

### M8. IntInf's budgets as `Size` (D9; size, about 200 lines [estimate]; after M3)

* **What:** the seven `intinf_*` primitives marked `Raises` (`src/isa/prims.sml:880-914`); `vm_intinf_check`
  (`runtime/intinf.c:289-292`) and the size checks before GMP (`:122,426,554`) raise `Size`; GMP's hooks keep their
  aborts (`docs/runtime.md:54-59`); `docs/language.md:308` rewritten.
* **What does not land:** a `Size` from inside GMP; `Overflow` from `IntInf`; any change to the budgets' defaults or
  bounds (D9: they stay, against soundness issues of the kind Lean has had).
* **Starts from:** E7's `d9/d9-removables.diff` (the cost measurement).
* **Rests on:** D9 C.
* **Done when:** `tests/runner/intinfbackends.sml:32-68` and `intinfhardening.sml:88-89` expect `Size` where they
  expected status 2; the 115 IntInf benchmarks within 0.01% of instructions (E7: +0.00018%).
* **Touches:** `src/isa/prims.sml`, `runtime/intinf.c`, `runtime/main.c`, `tests/runner/`, docs.

### M9. The air-gap kit (the owner's request; size, about 1,000 lines [estimate]; after M5 for part, M6 for all)

* **What:**
  - The kit of E8 in the tree: `tools/airgap/` (or `tests/huge/`) with `big.sml`, `run.sh` and the kit's tool `kit.sml`
    (which replaced E8's `make-kit.sh` and `check-line.sh`); `make airgap-kit` builds it from `make dist`'s Linux x86-64
    layout, adding `runevm-stack` and the native program; `make test-airgap-kit` runs it here at `--scale 1024` and
    checks its summary line.
  - The glibc floor: `runtime/sys/glibc_floor.h` pins `fmod` to `GLIBC_2.2.5` on x86-64 glibc
    (`results/E8/glibc-floor.patch`), in `VM_HDRS`; the kit's tool refuses a binary that needs a glibc newer than 2.34
    (RHEL 9) and names the symbols.
  - *Validating on the 1.5 TB machine* moved into `docs/testing.md`.
* **What does not land:** a kit for Windows or aarch64; a run on the owner's machine (the owner's, after M9).
* **Starts from:** `airgap/` and `results/E8/` in the drafts.
* **Rests on:** the owner's request (2026-11-28); D5 and D6 for what the cases expect.
* **Done when:** `make test-airgap-kit` prints `RUNE-BIG <commit> s1024 m4 49/49 F:- S:B02i:P` or better here; every
  binary in the kit needs at most `GLIBC_2.34`; the owner's run is recorded in *At the close*.
* **Touches:** `tools/airgap/`, `runtime/sys/glibc_floor.h`, `runtime/value.h`, `Makefile`, `docs/testing.md`.

### M10. A default heap limit (D8): dropped

The owner decided D8 A on 2026-11-29: no default heap limit. What follows is kept as it was planned, in case D8 is
reopened.

* **What:** without `--heap-limit` (or an image's), the limit is a fraction of physical memory, or of the control
  group's limit where one is set; `--heap-limit 0` means unlimited; the collector's tables and the stack count
  towards it; `docs/runtime.md` says so.
* **What does not land:** a limit per thread (the concurrent runtime's).
* **Starts from:** nothing: no prototype was made.
* **Rests on:** D8 B.
* **Done when:** a request past the derived limit raises `Size` (M3's path) where today it would be killed;
  `make check` and `make check-big` pass unchanged on this machine.
* **Touches:** `runtime/main.c`, `runtime/gc/copy.c`, `runtime/sys/sys_{posix,win}.c`, `docs/runtime.md`.

## Testing

Every milestone keeps `make check` green at each commit. What this roadmap adds to the tests, and where:

- **Limits are tested at a lowered limit, not at their size.** A limit that is a parameter (`--heap-limit`,
  `--stack-size`, `--equality-work` as a cap, the object cap behind a build switch, the length escape's threshold)
  is tested in `make check` at a value small enough to reach in milliseconds, on every engine. The real sizes are
  tested by `make check-big` here and by the kit on the owner's machine.
- **Equality** (M1): `tests/lang/rt.equality_work-limit` keeps the cap by naming it in a `.vmargs`; new tests for a
  shared value 60 deep (C finishes, B would not), a structure nested 10^6 deep through a first field (today's pending
  cap), equal and unequal at the last leaf, and a cyclic value made by `RuneDynamic.cast` (C ends). The JIT's oracle
  (`tests/runner/oracles.sml`, modes at `:400-408`) runs them in every mode; images saved without the flag restore
  with no budget, and format-16 images are refused (`tests/runner/tools.sml:1117-1153`, rewritten).
- **Compile-time budgets** (M2): E3's `synth/cons535.sml`, `depth-list-171.sml`, `depth-tuple-512.sml` become
  `tests/lang` programs that compile; `err.pat_astra-analysis-limit` names its budget in a `.cargs`; the four 1e9
  overrides are deleted and the runs they served still pass.
- **Synchronous `Size`** (M3): E7's `t1`-`t6` become `tests/lang/rt.size_*` (the heap limit, the object cap, a refused
  mapping under a lowered address-space limit, `Vector.tabulate`'s second allocation, list conversions, each carrying
  on after the handler); each runs on the stack VM, the register VM, the JIT's tiers with `--deopt-stress`,
  `--gc-stress`, `--gc-verify`, the low-pause collector, no nursery and runeopt, as E7's 18 configurations did.
  `rt.gc_heap-limit` expects `Size`.
- **Huge objects** (M4-M6): the escape path is tested in `make check` by a build that lowers the threshold at which
  a length escapes (as `RUNE_GC_BITS` stress-tests the header), so that small objects take the 64-bit path on every
  engine and collector; E6's checklist names the sites each test must reach. Pointer arrays past 2^32 elements need
  40 GiB or more and run only on the owner's machine (B07).
- **`make check-big`** (M5): the kit's cases at the largest scale this machine holds (single objects to about 10 GB),
  outside `make check`, each case under `mem.sh`-style serialisation, `ulimit -v` and `--heap-limit`.
- **The kit** (M9): `make test-airgap-kit` builds the kit here and runs it at `--scale 1024`, checking its summary line
  (`RUNE-BIG ... 49/49 F:- S:B02i:P` once the roadmap is implemented, E8), and that every binary in it needs at most
  GLIBC_2.34.
- **Asynchronous exceptions** (M7): E7's `a1` and `a2`, with the opt-in made by the program's call; `tests/hs` unchanged
  (ruling 58), `tests/hs/lang/std.eq.neither_loops` still status 2; the JIT's oracle compares the instruction count of
  the delivery under every mode.
- **Hosts.** Basis tests that read `maxLen` compute from it and adapt (E6); the doc examples that pin 100,000,000
  (`lib/basis/sig_array.sml:36`, `mono_sigs.sml:264`) change with D5 (`mono_sigs.sml:71`'s `maxLen = String.maxSize`
  keeps holding), and `tests/lang/basis.string_ops.expected:11`
  with `String.maxSize`.

## Validating on the 1.5 TB machine

This machine has 31 GB under WSL2, and no run here passed about 14 GB in all (single objects to 12 GB). Everything
this roadmap says about strings past 4 GiB, pointer arrays past 2^32 elements, byte arrays of a terabyte, and `Size`
at those sizes is [inferred] until the air-gap kit (M9; `docs/testing.md`, *The air-gap kit*) has run on the owner's
air-gapped machine (Linux x86-64, 1.5 TB of RAM, RHEL 9.8 with glibc 2.34, by the owner's answer of 2026-11-28). With
M1 to M8 landed, the kit tests objects to 2^46 bytes: `String.maxSize` and the byte arrays' `maxLen` are 2^46 - 8,
`Array.maxLen`, `Vector.maxLen` and `RealArray.maxLen` 2^43 - 1, lengths past 2^32 - 1 take the escape, and an image
refuses an object that took it [counted: the kit's B00 at f86b0468f prints these maxLens]. This section is what to do
there and how to read what comes back. It is done once, from the master the milestones landed on, and again whenever a
later change touches them.

### Before it is carried

1. **Make the kit** from that master: `make airgap-kit`, which writes `dist/rune-big-VERSION.tar.gz` (3.1 MB at
   f86b0468f), `VERSION` being `runtime/version.h`'s. It holds the x86-64 register VM, `runevm-stack`, the compiler,
   `lib/basis`, the case program as register bytecode, stack bytecode and runeopt's native program, its source,
   `run.sh`, `README.md` and the manifest `KIT`. The kit's tool (`tools/airgap/kit.sml`, run as
   `bin/runevm build/airgap/kit.rbc make`) refuses a binary that asks for a `GLIBC_` symbol version above 2.34 and
   names the symbols (`AIRGAP_GLIBC_MAX` changes the bound). On this machine (glibc 2.39) the only such symbol would be
   `fmod@GLIBC_2.38`; `runtime/sys/glibc_floor.h` binds it to `GLIBC_2.2.5`, so `objdump -T` shows nothing above
   `GLIBC_2.34` in either VM or in the native program, and the older `fmod` gives bit-identical `Real.rem` (E8
   `glibc/rem.out`) [counted]. The VMs link `libgmp.so.10` (`AIRGAP_VM=bin/dist/runevm` links GMP in) and
   `libffi.so.8`; the native program `libffi.so.8`, `libm.so.6` and `libc.so.6`. RHEL 9 has all of them.
2. **Run it here first:** `make test-airgap-kit`, which unpacks the kit, runs `run.sh --scale 1024 --mem-gb 4` under
   `ulimit -v 6000000`, and holds the line to `tools/airgap/expected`. The line is
   `RUNE-BIG VERSION s1024 m4 49/49 F:- S:B02i:P #cc` (`RUNE-BIG f86b0468f s1024 m4 49/49 F:- S:B02i:P #03` at
   f86b0468f [counted]): B02 tries each maxLen itself, above the 1.8 GiB it is given at that scale, and skips. B10's
   4 MiB string does not take the escape at 1/1024, so it is saved and restored there; `N:B10*:r` appears at full
   scale. Any other line is a bug to fix before the trip: the kit cannot be debugged there.
3. **Check `KIT`:** its line `glibc-needs` says 2.34 or less (2.34 at f86b0468f).

### What to carry

One file, `rune-big-VERSION.tar.gz`, on any medium. Nothing is built or installed there, and nothing needs the
network or root.

### What the owner checks first, on the machine

```
ldd --version | head -n 1                          # ldd (GNU libc) 2.34: at least KIT's glibc-needs
grep -E '^(MemTotal|MemAvailable|SwapTotal):' /proc/meminfo
df -h ~                                            # at least 10 GB free where the kit is unpacked
ulimit -v                                          # unlimited
cat /proc/sys/vm/overcommit_memory                 # 0 (the default) or 1
cat /sys/kernel/mm/transparent_hugepage/enabled    # whatever it is: written down, not changed
cat /proc/sys/vm/max_map_count
ls /usr/bin/timeout /usr/bin/sha256sum
```

and, once the kit is unpacked (below), in its directory:

```
ldd rune/runtime/x86_64/runevm rune/runtime/x86_64/runevm-stack progs/big-native | grep 'not found'   # prints nothing
```

- `MemAvailable` with the machine idle decides what runs. Each case's heap limit is what its program holds at its
  peak, an eighth more and a GiB (`tools/airgap/run.sh`, `plan`), and a case whose limit exceeds `MemAvailable` is
  skipped (`M`): B09 (1 TiB) needs 1,299,871,852,133 bytes, so `m` of 1,211 or more in the line; B11 113.5 GiB; B08
  and B06 78 and 76.6 GiB; B07 39.7 GiB; B05 15.4 GiB; B12 12.7 GiB; B10 10.5 GiB [counted: run.sh's arithmetic].
- The disk: B10 asks for 5.4 GB free in `work/` before it saves (its image is then refused, so nothing is written at
  full scale), and B12 makes a 4 GiB sparse file there.
- `ulimit -v` must be `unlimited` or large: run.sh never asks for more than the shell has, so a limit of, say,
  100 GB refuses B09's and B11's mappings, which now raise `Size` (code `z`).
- `vm.overcommit_memory`: Rune reserves its mappings with `MAP_NORESERVE` (`runtime/sys/sys_posix.c`, `map_rw`),
  which mode 2 (strict) ignores: then every mapping counts against `CommitLimit` (swap and `overcommit_ratio`, 50% by
  default, of RAM: about 750 GB there [inferred from the kernel's documented rule]), and B09 is refused (`z`). Mode 2
  needs root to change (`sysctl vm.overcommit_memory=0`); if it stays, read B09's `z` so.
- Transparent huge pages change how fast the first touch of a huge object is, not what the cases compute
  [inferred]; the setting is recorded, not changed.
- `vm.max_map_count` (65530 by default): each chunk is a mapping of its own, and the kernel merges neighbours only
  where it can; a run with hundreds of thousands of chunks might reach it [inferred]. B07 and B11 make the most; a
  failure there with `m` or `z` and this count at its default is the first suspect.
- No compiler, no network, no root: `timeout` and `sha256sum` are coreutils, which RHEL 9 installs; the `ldd` line
  shows that every binary of the kit finds its libraries.

run.sh writes all of these into `work/run.log` itself (the system, glibc, `ulimit -v`, overcommit, THP,
`max_map_count`, CPUs, NUMA nodes, `CommitLimit`, free disk, and whether every file matches `KIT`).

### The commands there

```
mkdir -p ~/rune-big && cd ~/rune-big
tar xzf /media/usb/rune-big-VERSION.tar.gz
cd rune-big-VERSION
sed -n 's/^glibc-needs //p' KIT                    # 2.34 or less
sh run.sh --only B00,B01                           # a few seconds: every engine starts and B01 passes
sh run.sh 2>&1 | tee screen.txt                    # the run: about an hour
```

These are the commands this machine ran, in a fresh directory outside the tree, under
`env -i HOME=... PATH=/usr/bin:/bin` so that nothing of the tree could be reached (the drafts' `impl/m9c/owner/`): the
`--only B00,B01` line `RUNE-BIG f86b0468f s1 m22 10/10 F:- S:- #v9`, then the whole kit at the largest scale this
machine holds, `sh run.sh --scale 94 --mem-gb 14` (B09's 1 TiB / 94 = 11.7 GB, the largest single case), through
`mem.sh`: `RUNE-BIG f86b0468f s94 m14 49/49 F:- S:B02i:P #7a`, and B10 and B12 at full size,
`sh run.sh --only B10,B12 --mem-gb 14`: `RUNE-BIG f86b0468f s1 m14 5/5 F:- S:- N:B10*:r #z9` (each B10 "OK refused
SysErr"; B12 "OK 4294967306 bytes") [counted]. No run's log names a path of the tree.

Run it on an otherwise idle machine, as an ordinary user. Each case is its own process under `ulimit -v`,
`--heap-limit` and a timeout, so an abort, a crash or a hang ends that case only and the run goes on; nothing needs
watching. If B09 is skipped with `M`, free memory and run `sh run.sh --only B09` alone.

### How long it takes [estimate]

The whole kit at 1/94 took 39 s here, 38 s of it in cases, B09's 11.7 GB byte array the longest at 17 s (the drafts'
`impl/m9c/owner/step-full-94.txt`) [timed, load 7.2]. Scaled linearly to full size that is about an hour: B09 about 27
minutes, B11 about 5, B07 and B08 2 to 3 an engine, the rest under a minute; B02 skips at once (every maxLen is far
above 70% of memory). Page faults on a 1.5 TB NUMA machine may be slower than here; the timeouts allow about four times
these (B09 4,600 s, B11 1,300 s, B07 640 s, B10 396 s), and every case at its timeout would be about ten hours.

### What to send back

The last line, retyped exactly. With every case passing and B09 run it is

```
RUNE-BIG VERSION s1 mNNNN 49/49 F:- S:B02i:P N:B10*:r #cc
```

for example `RUNE-BIG f86b0468f s1 m1348 49/49 F:- S:B02i:P N:B10*:r #n6`: 59 characters. B02 skips (`P`) at full
scale, every maxLen being above 70% of memory, and B10 passes by refusing its image cleanly (`r`), as M6 decided for an
escaped object. With less than 1,211 GiB available, B09 is skipped too:
`RUNE-BIG f86b0468f s1 m1100 48/48 F:- S:B02i:P,B09i:M N:B10*:r #wy`. Each failing group adds about 9 characters, as
in `RUNE-BIG f86b0468f s1 m1348 48/49 F:B07n:w S:B02i:P N:B10*:r #pj`. On a second message, if the lead asks: the
three lines of one case from the log, `grep -A3 '== B07n' work/run.log`.

### How the lead reads it

1. **Check the line**, in the tree after `make airgap-kit`: `bin/runevm build/airgap/kit.rbc check-line 'THE LINE'`
   (`check ok: n6`, or `check differs: ...`; the two characters after `#` are each byte times its place, mod 1296,
   in base 36). A mismatch means a slip in copying: ask again before reading anything.
2. **Check the run:** the version is the kit's; `s1`, a full-scale run; `m` 1,211 or more for B09 to have run (1,210
   may or may not); no `K:` (no file of the kit changed); `N:B10*:r` present.
3. **Read the failures** (`F:case engines:code`; `*` is every engine the case ran on). With the roadmap implemented,
   each is a regression in the milestone named:

| Code | Means | Where to look |
|---|---|---|
| `c` | a maxLen is below the case's full-size target | the caps: `rt_max_length` (M5), the escape's 2^46 (M6) |
| `w` | a wrong answer: an index or offset past 2^32 wrapped, an equality wrong, a value lost | B05, B11, B12: a length narrowed to 32 bits (E6's S32 and field-index sites; M6); B07: the cards of high indices (M4) or a field index (M6); B10: an image that took an escaped object (M6) |
| `z` | `Size` where none was expected, or not `Size` where it was | B05-B12: a cap below the maxLen, or a mapping the system refused (`ulimit -v`, overcommit mode 2); B03, B04: M3's synchronous `Size` |
| `e` | another exception | the log's stdout line names it |
| `h`, `m` | the VM stopped at the heap limit, or out of memory (status 2) | a request M3's `Size` does not cover: a collector's table, a table that grew with the object (M4) |
| `q` | the equality budget or worklist (status 2) | M1 removed it: a regression |
| `o`, `f`, `a` | stack overflow, a fatal error (a VM bug), another status 2 | the log's stderr lines |
| `k` | killed by a signal: a crash, or the kernel's OOM killer | a heap or address-space limit too high for the machine, or a crash past 2^32 |
| `t` | the timeout | a pass in proportion to an object's size where there should be none (E4: dirty-byte scans, the LOS map, a second fill) |

   Skips (`S:`): `M` memory (B09 below 1,211 GiB), `D` disk, `E` an engine that cannot start there (glibc, a missing
   library: the `ldd` line above), `P` nothing the case could try (B02 at full scale, always). Notes (`N:`): `B10*:r`,
   B10 passed by refusing the image cleanly, which is what M6 decided.
4. **What it changes in this roadmap:** each case that passed turns the claims it covers from [inferred] into
   [counted] (an outcome) with the kit's version; each failure is a defect against the milestone the table names, and
   the kit is run there again after its fix. The line is recorded in *At the close*.

## Relation to the other plans

- **Concurrent runtime** (`docs/plans/concurrent-runtime/concurrent-runtime.md`, a brief on master; its roadmap is being
  written beside this one). It plans allocation per thread, a concurrent collector and asynchronous I/O, so it touches
  the same places: the chunk layout and its tables, the barrier, the allocation slow paths, the polls. This roadmap's
  huge-object chunks keep side tables per chunk and one barrier, as GC v3 asks; its exceptions are raised only at
  polls and pre-checked primitives, which threads keep; union-find equality (D1 C) assumes that nothing moves an object
  during one comparison, which a concurrent collector must keep true for a primitive's duration or make the table
  key on something stable. Whichever lands second rebases on the other; neither needs the other first.
- **Heap layout** (`docs/plans/heap-layout.md`, D1 B, D4 A, D13 B). Decided the header this roadmap must not take bits
  from (*Constraints*). The length escape (D3 B) takes none of its bits.
- **The 32-bit VM** (`docs/plans/32-bit-vm.md`). Its 4-byte header and 12-bit length, decided and not built, need an
  escape of their own, in the object, since its objects share chunks (D3: not one escape for both widths), and the
  same checked size arithmetic, which M3 supplies.
- **Garbage collector v3** (`docs/plans/garbage-collector-v3.md`). An idea list. Its "large object space" and "reserved
  header bits" meet D3 and D4; nothing here forecloses its BIBOP or concurrent marking.
- **Performance** (`docs/plans/performance.md`, retired). Its owner's decision of 2026-10-12 kept the runtime's
  equality budget at `-O1` and the compiled equality functions behind `-O2`; D1 revisits the first half. Its decision
  to keep `--type-work` as a budget stands (D2).
- **Haskell 98** (`docs/plans/language/haskell98.md`, D18, ruling 58). Stack overflow stays status 2 for rhc's
  programs (D6).
- **Haskell 2010** (branch `haskell2010`, not merged). It changes `runtime/prims.c` (integer primitives raising `Div`
  through `raise_with`), the primitive table and the JIT's fast primitives; branch `h10i-v` changes `vm_raise` for
  foreign callbacks. M3 and M7 here touch the same functions: whichever merges second rebases, and a raise from a
  limit must respect the callback delimiter.
- **Build system v2** (`docs/plans/build-system/build-system-v2.md`). Put the compile-time budgets into the unit cache's
  key; M2 here changes their defaults, which changes keys once.
- **The win32 and FFI work.** Touches `runtime/foreign.c` and `runtime/sys/sys_win.c`; D10's commit-on-demand would
  change the latter, so M4's Windows part waits for that work's branches to merge, or goes through them.

## Risks

- **A missed narrowing fails silently.** Past 2^32 a field index taken modulo 2^32 picks the wrong element, a 32-bit
  offset in `string_concat_list` overflows the heap, a 32-bit `next` in the equality worklist compares the wrong fields
  (E6). The audit lists every site; the lowered-threshold build of *Testing* makes each reachable in `make check`;
  the kit's indices are chosen so that a wrap shows (E8).
- **Pointer arrays past 2^32 elements cannot be tested here.** They need 40 GiB or more (B07, B11) [estimate, from
  run.sh's plan]. Until the owner's run, the cards and indices of such arrays rest on the lowered-threshold build and
  on reading.
- **A resource `Size` swallowed.** `handle _ =>` turns a refused request into a program that carries on (D6). The
  documentation says so; a program that wants today's abort raises `--heap-limit` or does not catch.
- **No default heap limit** (D8 A). On Linux, with `MAP_NORESERVE` and no `--heap-limit`, a request larger than the
  machine is neither refused nor raised: the kernel kills the process while it fills the memory, and on a shared
  machine may kill another. `Size` covers it only for programs run with `--heap-limit`.
- **The linear redundancy check** (D2 D) is more code in a checker whose mistakes are silent: a missed "not
  exhaustive" warning, or a false "redundant" one. It changes no code the compiler makes; M2 holds every warning of
  the suites byte for byte.
- **The address-keyed union-find table assumes nothing moves during one comparison** (D1 C). A concurrent collector
  that moves objects while a primitive runs breaks it; the concurrent runtime's roadmap must keep a primitive's objects
  still, or key the table differently.
- **Images change format twice** (D1's "no budget" and D3's length escape). HOL4's heaps and every saved image are
  rebuilt; the fork's configure script stops patching the budget into its image (`corpus/hol4.md:227-234`). Do both in
  one release if they land close together.
- **Counts move.** The built-in exceptions made at start add 144 bytes and 6 objects to almost every program's
  `--count` (E7); `examples/benchmarks/count-budgets.tsv` is updated in M3, once.
- **The kit has not run on RHEL 9.** Its glibc floor is checked by `objdump` alone (E8); `ldd --version` is the owner's
  first step, and a short glibc shows as `SKIP E` on every engine rather than as a wrong result.
- **Windows commits whole mappings** (`runtime/sys/sys_win.c:4173-4182`), so a huge object costs its full size in
  commit charge at once, and its tables too. D10 decides; until then the Windows VMs keep today's caps.
- **Other branches touch the same code**: `haskell2010` (`runtime/prims.c`, the JIT's fast primitives), `h10i-v`
  (`vm_raise`), the concurrent runtime (allocation, barriers, polls). Whichever merges second rebases (*Relation to the
  other plans*).

## Measuring

- **Instruction counts decide.** `runevm --count` for bytecode, `perf stat -e instructions:u` for C code, which is
  where the equality walk, the barrier's slow path and the collectors run, and which `--count` cannot see. Cycles
  and seconds are indications on this machine (WSL2, shared, 16 threads); every timing names its load.
- **The bars.** A milestone that touches a hot path (the barrier, a length read, the equality walk, an allocation slow
  path) costs at most 0.3% of instructions on the bootstrap and on the heavy benchmarks of `examples/benchmarks`, at
  `-O1` and `-O2`, at the default tiering and under runeopt, measured against master; with the JIT off, where the
  interpreter loop's code layout alone moves by about 1% with unrelated edits to the header (E4), at most 2%. D1 C was
  held to 0.5% and came in at -0.007% on the bootstrap (E2); D4 A and D3 B together are +0.18% at the default tiering
  and +1.24% with the JIT off, +1.81% at worst on `knuth-bendix`; at the default tiering `life` pays +0.93% from the
  prototype's change to the equality walk, which M6 must bring under the bar on D1's walk (E4) [counted].
- **Memory.** Huge-object runs record peak resident size (`/usr/bin/time -f %M`) and `--gc-log`; minor-collection
  pauses are measured against the size of the large objects alive (E5).
- **Where the experiments' tools are.** E1's instrumented walk (`results/E1/e1-instrument.patch`), E3's work trace
  (`results/E3/worktrace.patch`), E7's configurations script and mutant, and the kit (`airgap/`) are kept with the
  drafts; M1, M2, M3 and M9 bring what they need into the tree.

## At the close

The milestones were built on 2026-11-29 and 2026-11-30 by five agents in worktrees of their own. Each milestone's
branch was merged into `lifting-limits`, and the merged tip was checked in a fresh worktree (`make check`, `check-isa`,
`check-templates`, `check-docs`, `test-portability`, `test-windows`) before it was pushed. Implementing it found four
more defects (27 to 30, *Appendix: defects*).

### What was built against what was planned

- **M1** (D1 C), as planned. Defect 12, the worklist's 32-bit field index, was fixed in M6 with the escape. The big
  equality cases run in `tests/runner/tools.sml` (every oracle mode and the stack VM), not in `tests/lang`. FuhMishra at
  -O1 costs +0.357% in instructions, over the 0.3% bar (-O2 +0.235%, the bootstrap -0.004%): the per-call test of the
  interrupt that D1's *Interrupts* asks for; accepted.
- **M2** (D2 B and D), as planned. A datatype of 10,000 constructors now takes about 10 s to compile (39 s at 20,000),
  from quadratic costs in simplification, translation and elaboration, now that match analysis is linear: outside this
  roadmap.
- **M3** (D6 B), as planned. The built-in exception packets made once at start cost every program 6 objects and 144
  bytes (fib: 408 to 552 bytes); the perf budgets were re-based. `tests/runner/thunks.sml` (haskell98's CAF check)
  allows less than a byte an element of floating garbage under `--gc low-pause` (`34e673c98`). Two crashes of the
  machine on 2026-11-29 came from M3's `rt.gc_heap-exhausted`, which only its `.vmargs` stopped, run without them
  (defect 28): every test is now bounded without its `.vmargs`, the runners give them (defects 28 and 29), and the
  runner gives its children other than sanitizer jobs a 16 GiB address-space limit.
- **M4** (D4 A, D7, D10), as planned: the bootstrap +0.03%, a benchmark at most +0.22% (+0.48% with the JIT off).
- **M5** (D5 B). The 32-bit byte bound is 2,147,418,104, not D5's 0x7fff0000: the bound holds the object with its
  8-byte header. `Word8Array.maxLen` and `CharArray.maxLen` are `String.maxSize` (they were `Array.maxLen`; the two
  differ on 32-bit machines). `make check-big` is an SML program, `tests/big/check-big.sml`. The bootstrap +0.07% to
  +0.17%.
- **M6** (D3 B). Objects to 2^46 bytes on 64-bit machines: `String.maxSize` 2^46 - 8, `Array.maxLen` 2^43 - 1. An
  image refuses an object that took the escape, with `OS.SysErr` (EOVERFLOW) before anything is written, rather than
  storing it: no new image format. The bootstrap +0.18% (E4 measured +0.18%), a benchmark at most +0.29%.
- **M7** (D6 C), as planned: the bootstrap +0.17%, a benchmark at most +1.4% with the JIT off. A soft heap limit with
  no nursery let the copier's heap double past it to `--heap-limit` (`153049d13`).
- **M8** (D9 C without B), as planned. IntInf's comparisons read a number's form only and no longer stop on the
  budget; the compiler's bytecode grew by 108 bytes.
- **M9.** `tools/airgap/kit.sml` replaced E8's `make-kit.sh` and `check-line.sh`; `run.sh` stays (retained in
  `tests/runner/migration.tsv` as an installer under test). The kit ran here as the owner receives it, to 1/94 scale and
  with B10 and B12 at full size; `make test-airgap-kit` prints `s1024 m4 49/49 F:- S:B02i:P`.

### For the owner

1. **The HOL4 fork.** Branch `lifting-limits-m1` (`0c8554fe5`, in `.worktrees/hol4-lli`) carries M1's change to
   `tools-rune/configure.sh`. It is not pushed, and rune's `corpus/hol4/HOL` pointer is unchanged: push the branch and
   bump the pointer.
2. **Defect 27.** HOL4's Holmake does not compile on Rune, so `configure.sh` cannot run to the end and HOL4's
   `milawa_coreTheory`, E1's workload, was not run on M1.
3. **Departures to confirm:** M5's 32-bit byte bound and byte arrays' `maxLen`, M6's refused images, M3's looser CAF
   check in `thunks.sml` (all above). `std.eq.neither_loops` stays in `tests/hs/lang-nightly.txt`, though its runs now
   take 7 to 23 s.
4. **The kit's run.** `make airgap-kit` from the master these land on, then *Validating on the 1.5 TB machine*.

### The owner's run of the kit

Not yet run. Its summary line goes here, read back as *Validating on the 1.5 TB machine* describes, with what it
changed in this roadmap.

## References

The papers, specifications and implementations cited here; Rune's own files are cited where they are used.


### Papers and specifications

- Michael D. Adams and R. Kent Dybvig. Efficient nondestructive equality checking for trees and graphs. ICFP '08,
  pages 179-188, ACM, 2008. doi:10.1145/1411204.1411230. Author's copy:
  https://michaeldadams.org/papers/efficient_equality/efficient_equality.pdf (read 2026-11-28). Used: section 3.2
  (union-find bound: at most l+1 calls, O(l alpha(n))), section 3.3 and Figure 11 (the plain walk on degenerate DAGs,
  abandoned past depth 16), section 4 (pre-check bound k0 = 400 "determined through experimentation"), section 5 and
  Figure 7 (interleave?, k0 = 400, kb = -40, the random restart), section 6 and Figure 15 (worst case about six times
  the faster simple algorithm).
- Simon Marlow, Simon Peyton Jones, Andrew Moran, John Reppy. Asynchronous exceptions in Haskell. PLDI 2001, pages
  274-285, ACM. Read in the authors' revised copy of 12 December 2006:
  https://www.microsoft.com/en-us/research/wp-content/uploads/2016/07/asynch-exns.pdf. Used: section 2 (resource
  exhaustion among the asynchronous exceptions; polling incompatible with a pure language), section 5.1 (safe
  locking), section 5.2 (scoped block and unblock), section 5.3 (interruptible operations).
- Emden R. Gansner and John H. Reppy (eds.). The Standard ML Basis Library. Cambridge University Press, 2004. Online
  at https://smlfamily.github.io/Basis/: General (`exception Size`), ARRAY (`maxLen`, `array`) (read 2026-11-28).
- Microsoft Learn: `System.StackOverflowException` (Remarks: "You can't catch a StackOverflowException object with a
  try/catch block, and the corresponding process is terminated by default"),
  https://learn.microsoft.com/en-us/dotnet/api/system.stackoverflowexception; `<gcAllowVeryLargeObjects>` (arrays over
  2 GB on 64-bit; at most UInt32.MaxValue elements; 0x7FFFFFC7 per dimension for byte arrays; the limit for strings
  unchanged),
  https://learn.microsoft.com/en-us/dotnet/framework/configure-apps/file-schema/runtime/gcallowverylargeobjects-element
  (both read 2026-11-28).

### Sources (under /home/ruud/reference)

| System | Tree | Version |
|---|---|---|
| MLton | `mlton/` | git b15e2d289 |
| SML/NJ | `smlnj/` (2026.2 development line), `smlnj-legacy/base/` (110.99) | |
| Poly/ML | `polyml/` | 5.9 |
| MLKit | `mlkit/` | |
| OCaml | `ocaml4/` (4.14.4), `ocaml5/` (5.5.1) | `VERSION` files |
| GHC | `ghc/` | |
| Chez Scheme | `ChezScheme/` | 10.4.1 (`s/cmacros.ss:360`) |
| HotSpot | `java/jdk/` | |
| .NET | `dotnet/` | the VMR without `src/runtime`: only `src/sdk/.../ArrayBufferWriter.cs:22-24` used |
| Go | `golang/go/` | |

Every citation in section.md was opened by agent B on 2026-11-28 (four read-only search agents located candidates;
each line cited was then reopened). Rune's own citations are against ll-base at 50dc48a43.

## Appendix: defects

Found on master `50dc48a43`, and in HOL4's fork as it stands against it (26), while writing this roadmap. "Latent"
means no Basis function reaches it today. The reproducers are under the drafts' `results/`.

| | Defect | Where | Found by | Fixed in |
|---|---|---|---|---|
| 1 | `String.maxSize` and `MAX_STRING` (2^30 - 1) exceed the heap's largest object: 58,896,391 lengths, 1,014,845,433 to 2^30 - 1 bytes, end the VM with "out of memory" instead of raising `Size`, on every engine | `runtime/prims.c:56`, `lib/basis/string.sml:10`, `runtime/gc/chunk.c:22` | E5 (`progs/caps.rbc str 1014845433`), E8 (B02) | M3 |
| 2 | `bytes_new` checks `MAX_STRING` where the Basis caps byte arrays at 100M; only `RuneBytes.new` reaches it | `prims.c:2958` | E6, E5 | M3 |
| 3 | `read_all` casts its length to 32 bits: a sparse file of 4,294,967,306 bytes reads as a 10-byte string (latent: only `_prim "file_read_all"` and `"input_all"`) | `prims.c:1947-1948` | E5 (`progs/readall.sml`) | M3 |
| 4 | `read_all` and `read_line` grow their buffers with an unchecked `realloc` | `prims.c:1926,1944` | E5, E6 [read] | M3 |
| 5 | `RuneRuntime.randomBytes` silently clamps to 2^30 - 1; masked today by defect 1's abort | `prims.c:2802` | E6 (`defects/rand.out`) | M3 |
| 6 | `utf8_decode` silently caps its count | `prims.c:1869` | E6 [read] | M3 |
| 7 | A socket receive above `MAX_STRING` is `vm_fatal` "bad length", not `Size` (latent) | `prims.c:1485` | E6, E7 | M3 |
| 8 | `array_to_vector`, `Vector.tabulate`'s second allocation, ends the run at `--heap-limit` where `array_new` raises `Size` | `prims.c:1773-1779` | E7 (`tests/t6_size_tovector.sml`) | M3 |
| 9 | `obj_payload_bytes` multiplies a 32-bit length by eight in a 32-bit `size_t`: wraps at 2^29 fields on 32-bit machines (latent at today's caps) | `runtime/value.h:426-431` | E6 [read] | M3 |
| 10 | `Runtime.share` numbers objects in `uint32_t`, with `UINT32_MAX` as the empty mark (latent: about 100 GB of heap) | `runtime/gc/share.c:32,85,92` | E6 [read] | M6 |
| 11 | runeopt's `--from-image` refuses objects above 134,217,727 | `src/opt/rbcimage.sml:85` | E6 [read] | M6 |
| 12 | The equality worklist's field index is 32 bits (latent) | `runtime/runtime.c:172` | E2 [read] | M6 |
| 13 | A long equality walk cannot be interrupted: the handler sets a flag the walk never reads | `runtime/sys/sys_posix.c:1465-1467`, `runtime.c:171-250` | E2 [read] | M1 |
| 14 | An image records 1,000,000 for "no budget given" and a restore keeps the stricter: no saved world can be without the equality budget, which is why HOL4's fork patches its image | `runtime/image.c:201,615-623` | E2 | M1 |
| 15 | A worklist that cannot grow is reported as a VM bug | `runtime.c:219-223` | E1, E7 | M1 |
| 16 | 34 resource stops report through `vm_fatal`, the stop for a wrong VM or wrong bytecode (`docs/runtime.md:777-781`) | E7's `catalogue.md` | E7 | M3 |
| 17 | Three `abort()` calls (SIGABRT) have no place in the status table | `runtime/register/jit/masm.c:98,1619`, `runtime/intinf.c:345`; `docs/runtime.md:766-781` | E7 | M3 |
| 18 | `--stack-size` bounds the values and the handlers each by its bytes, and the frames by a count (the limit over 8, plus 256: up to five times the limit in bytes), not their sum: a runaway recursion at the default 1 GiB reached 3,672,548 KiB resident | `runtime/runtime.c:80-150` | E7 (`tests/so_deep.sml`) | M3 |
| 19 | Native programs take no `--stack-size`; images do not keep it | `runtime/native/native.c:341-431`; `runtime.c:63-68` | E6, E7 | M3 |
| 20 | `docs/runtime.md:739-740` names only the `realloc` failure's message for the stack; `runtime.c:67`'s comment says 1 GiB is 67 million values (it is 134 million) | docs, comment | E6, E7 | M3 |
| 21 | `docs/runtime.md:1008-1016` states no per-object cap | docs | E6 | M4 |
| 22 | `--match-work` refuses a `case` over 535 constructors, or a `fun` of about 800 integer clauses | `lib/compiler/elab/exhaust.sml:11` | E3 (`synth/cons535.sml`) | M2 |
| 23 | Match analysis's fixed depth of 512 refuses a 171-element list pattern, a 512-tuple, a 600-field record (512 fields [inferred]) | `exhaust.sml:22-23` | E3 (`synth/depth-*.sml`) | M2 |
| 24 | Stale reasons for the budgets: the compiler's "about 58000" steps (now 441,609) and `BASIS_EXTRA`'s "21 million" (now 130,740) | `docs/plans/type-checker.md:86-91`, `tests/basis/xc2/README.md:60-62` | E3 | M2 |
| 25 | Overrides no longer needed: `--equality-work` at `Makefile:476`, `Makefile:2253` and `tests/runner/hssyntax.sml:108`; four `--type-work=1000000000` | see M1, M2 | E1, E3 | M1, M2 |
| 26 | HOL4's fork cannot configure against master: `tools-rune/configure.sh:157-158` requires an image header of format 15 (`runevm image 15 isa`), and master writes 16 since `7d780d714` (`runtime/vm.h:1078`) | `corpus/hol4/HOL/tools-rune/configure.sh` (the fork, 65ab0d8e6) | V2 [read] | M1 |

Found while implementing it, on master or in HOL4's fork:

| | Defect | Where | Found by | Fixed in |
|---|---|---|---|---|
| 27 | HOL4's Holmake does not compile on Rune, on master too: an `int` where `LargeInt.int` is wanted, so the fork's `tools-rune/configure.sh` cannot run to the end | `corpus/hol4/HOL/tools/Holmake/poly/MB_Monitor.sml:49` (the fork) | M1 | open: the fork's |
| 28 | The native counts job ran every `tests/out/*.rbc` without its `.vmargs`: a test that only they bound grows without end (two crashes of the machine on 2026-11-29, with M3's `rt.gc_heap-exhausted`) | `tests/runner/nativechecks.sml` | M3 | M3 (`e0340a7cf`) |
| 29 | Four hs runners ran `std.eq.neither_loops` without its `.vmargs`: 6.7 GB a run | `tests/runner/hsinterp.sml`, `hsdesugar.sml`, `hssnapshot.sml`, `hssimplify.sml` | M7 | M3 (`871989016`) |
| 30 | `VectorSlice.concat` and the monomorphic slices' `concat` copy every slice before refusing with `Size` | `lib/basis/vectorslice.sml`, `lib/basis/mono_vector_slice_fn.sml` | M5 | M5 |

## Appendix: prototypes

Every prototype is a patch against `50dc48a43`, under the drafts' `results/`. None was committed, and none lands as it
stands: each milestone that starts from one rewrites it to the tree's standards and tests.

| Patch | What it is | Size | Starts |
|---|---|---|---|
| `E1/e1-instrument.patch` | `values_equal` logging steps, depth and distinct pairs per call (`-DRUNE_E1`, `RUNE_E1_LOG`) | +154 -2, 1 file | a measuring tool, not a milestone |
| `E2/b-no-budget.patch` | D1 B: no default budget, the pending cap removed, image format 17 | +22 -18, 6 files | M1, if the owner takes D1 B |
| `E2/c-union-find.patch` | D1 C: B plus union-find past 2^20 steps, on a fixed schedule | +280 -30, 6 files | M1 |
| `E3/worktrace.patch` | the compiler printing every budgeted span's steps (`RUNE_WORK_TRACE`) | +42 -5, 2 files | a measuring tool |
| `E3/worktrace-nodepth.patch` | the same, with match analysis's fixed depth removed | +42 -5, 2 files | M2's depth change |
| `E4/protoA-huge-chunks.patch` | D4 A: huge chunks, tables at 64-bit offsets, none for pointer-free objects, a summary byte, no born scan | +175 -65, 11 files | M4 |
| `E4/protoAB-final.patch` | D4 A and D3 B: the length escape on top (A included) | +611 -279, 22 files | M6 |
| `E4/protoAB-v1-with-measurement-macros.patch`, `E4/protoAB-huge-chunks-and-escape.patch` | earlier versions, kept for the record (v1 tested the escape in every object's size: +1.78%) | | none |
| `E7/e7-prototypes.patch` | D6: prototype 1 (synchronous `Size`: try-allocation, built-in exceptions made once, eleven primitives), prototype 2 (opt-in asynchronous stack and heap limits by `RUNE_E7_LIMITS`), and a mutant under `E7_MUTANT` | +365 -27, 12 files | M3 (prototype 1), M7 (prototype 2) |
| `E7/p1-sync-size.patch`, `E7/p2-async-limits.patch` | earlier snapshots of the two | | none |
| `E8/glibc-floor.patch` | `runtime/sys/glibc_floor.h`: `fmod` pinned to `GLIBC_2.2.5` so that the VMs run on glibc 2.34 | +15, 2 files | M9 |
| `airgap/` (`big.sml`, `run.sh`, `make-kit.sh`, `check-line.sh`) | the air-gap kit | 804 lines | M9 |

Also kept: E1's census scripts and the HOL proxy (`E1/hol-proxy/`), E3's synthetic matches (`E3/synth/`), E5's probes
(`E5/probe32/`, `E5/progs/`), E7's eighteen-configuration script and test programs (`E7/tests/`), E8's validation runs
(`E8/raw/`).

## Appendix: every limit

Against `ll-base` at `50dc48a43`. Each row was read in the code [read]; nothing here was run except the hosts'
probe (section 8) and one reproducer (`defects/rand.out`, row 3's `rt_random_bytes`). "Exit 2" names how the VM stops: `vm_limit` prints `runevm: MESSAGE` and the trace
(runtime.c:69-74); `stack_overflow` prints one line (runtime.c:75-78); `out_of_memory` prints `runevm: out of
memory` (chunk.c:9-12 and copies in gc/*.c, heap.c, jit.c, native.c); `vm_fatal` prints `runevm: fatal error at pc
N in F: MESSAGE` and the trace, the exit of a VM bug or bad bytecode (runtime.c:43-62). None of them can be caught.
`docs/runtime.md:1008-1016` (*What a program may have*) is today's documented subset of this table.

Proposal classes (E6's first proposals, made before the decisions; where they differ, *Decisions* is right):
- **LIFT**: raise or remove the value.
- **SIZE**: make exceeding it raise `Size` synchronously, checked before any side effect (D6).
- **OPT**: an asynchronous exception, opt-in only (D6).
- **KEEP**: keep the value and the behaviour, and document it.
- **FIX**: a defect: the behaviour is wrong whatever the value.

### 1. Runtime flags (`runevm --help`, runtime/main.c:12-94; native programs take the same through `RUNEVM_OPTIONS`, native.c:341-431)

| Limit | Default | Where | On exceeding | Class |
|---|---|---|---|---|
| `--heap-limit N` | unlimited (0); at least 4096 | main.c:16, 113, 134-135; image keeps the smaller of image and flag (image.c:615-622) | exit 2 `heap limit exceeded` from the collector (gc/copy.c:581), after growth stops at the limit (copy.c:474-506) | SIZE at pre-checked allocating prims (E7); OPT for the rest |
| `--heap-size N` | 4194304; below 4096 taken as 4096 | main.c:15, 112, 131-133 | not a limit (the start) | KEEP |
| `--equality-work N` | 1000000 steps per `=`; N >= 1 | main.c:17, 136-137; runtime.c:174-180; image saves 0 as 1000000 (image.c:201) and keeps the stricter on restore (image.c:620-622) | exit 2 `equality work limit exceeded` | LIFT: remove the default (D1, E1, E2); never an exception (plan.md objection 2) |
| `=`'s pending comparisons | 65536 | runtime.c:211-215 | exit 2 `equality exceeds 65536 pending comparisons` | LIFT: growable worklist (D1) |
| `=`'s worklist memory | malloc, outside `--heap-limit` | runtime.c:216-226 | `vm_fatal` `out of memory comparing values` (a VM bug's exit for a resource) | FIX: a limit message, or no worklist (D1 C) |
| `--stack-size N` | 1073741824 bytes; at least 65536 | main.c:18, 112, 146-147; runtime.c:63-68 (an image's VM has the default: images do not store it); covers values, frames, handlers (runtime.c:80-150; bytecode.md:800) | exit 2 `stack overflow: the stack would exceed N bytes` (runtime.c:75-78); `runtime.md:739-740` names only the realloc failure's `out of memory (stack)` (runtime.c:86) | KEEP status 2 by default (rhc ruling 58); OPT exception (D6) |
| `--stack-size` in a native program | none: no such option | native.c:341-431 | the default | FIX: accept it in `RUNEVM_OPTIONS` |
| `--intinf-max-bits N` | 134217728; 64..1073741822 | main.c:79, 141-142; intinf.h:6, 10; intinf.c:289-292 | exit 2 `intinf magnitude limit exceeded (--intinf-max-bits)` (also intinf.c:511, 530) | KEEP an abort or D9 (language.md:308 makes it a limit, not Overflow) |
| `--intinf-gmp-memory N` | 268435456 bytes | main.c:80, 143-144; intinf.h:7; intinf.c:358-377 | exit 2 `intinf GMP memory limit exceeded`; malloc failure exit 2 `intinf GMP allocation failed`; GMP hooks cannot unwind (runtime.md:54-59) | KEEP (D9) |
| `--nursery N`, `--nursery-max N` | 1048576 (at least 4096), 8388608 | main.c:41-43, 113, 176-197 | not limits | KEEP |
| `--heap-fill P` | 50; 1..100 | main.c:27-28, 201-203 | usage error | KEEP |
| `--gc-stress N`, `--jit-calls`, `--jit-work` and the rest | | main.c:23-77 | testing options | KEEP |

### 2. The heap and objects

| Limit | Value | Where | On exceeding | Class |
|---|---|---|---|---|
| Largest object | 1,014,845,440 bytes with its header (64 and 32-bit), in a 1,055,064,064-byte mapping | chunk.c:19-24 (the card and dirty prefix must fit the first 2 MiB, `CHUNK_SIZE` gc.h:56, because `chunk_of` masks the header, gc.h:95); plan.md, E5 confirms | exit 2 `out of memory` (chunk.c:22) even below `String.maxSize` | LIFT (D4, E4); SIZE above the new cap |
| A mapping | at most 4 GiB (u32 table offsets) | chunk.c:39, 74; gc.h:69-77 | exit 2 `out of memory` | LIFT with D3/D4 |
| A refused mapping (mmap or VirtualAlloc fails, ulimit -v) | the system's | chunk.c:79 (`sys_mem_reserve`, sys_posix.c:1741 `MAP_NORESERVE`) | exit 2 `out of memory` | SIZE where a prim asked for one object (E7); abort mid-collection |
| Heap growth, 64-bit | `HEAP_MOST` = SIZE_MAX - SIZE_MAX/4 | gc/copy.c:464 | none in practice; past physical memory, Linux's OOM killer (SIGKILL, MAP_NORESERVE) | KEEP; D8 decides a default limit |
| Heap growth, 32-bit | 3 GiB (`HEAP_MOST`); about 3079 MiB live measured | copy.c:461-464; runtime.md:1016 | exit 2 `out of memory` | D7 |
| One-object mappings above 2 GiB on 32-bit | refused | chunk.c:71 (`bytes > SIZE_MAX / 2`) | exit 2 `out of memory` | D7 |
| Objects in a chunk's own run | above `CHUNK_ROOM / 2` | chunk.c:65-77; gc.h:93 | not a limit | KEEP |
| LOS threshold | min(nursery / 4, 8192) bytes | gc/minor.c:66; heap.c:124; minor.c:97 | not a limit | KEEP |
| Collector tables during a collection (mark stacks, remembered sets, the copy's to-space) | malloc | gc/minor.c, immix.c, segfit.c, cycle.c, compact.c, check.c (E7's catalogue) | exit 2 `out of memory` | KEEP an abort (cannot unwind mid-collection) |
| `Runtime.share` object numbers | 2^32 - 1 classes (`uint32_t`, `UINT32_MAX` the empty mark) | gc/share.c:32, 37, 85, 92 | silent: numbers wrap and unequal objects may be made one | FIX (latent; about 100 GB heaps) |
| `Runtime.share` table | 24 bytes per object, malloc | share.c:25-27 | does nothing when it cannot be had (documented there) | KEEP |
| Handles (what C holds across a collection) | grows by doubling | heap.c:195-205 | exit 2 `out of memory` | KEEP |
| Windows: a mapping is committed whole | MEM_RESERVE \| MEM_COMMIT | sys_win.c:4172-4186 | refused above the commit limit: exit 2 `out of memory` | D10 |

### 3. Primitives (runtime/prims.c; `MAX_STRING` = 0x3fffffff, prims.c:56)

| Limit | Value | Where | On exceeding | Class |
|---|---|---|---|---|
| String results (`^`, `implode`, `concat`, `posix_read`, `file_read_vec`, `term_read`, `intinf_pack`) | 1073741823 bytes | prims.c:653, 1681, 1714, 1051, 2051, 3069, 3201 | `Size` | LIFT with D5; but strings above the object cap abort (row 2.1) |
| `bytes_new` (Word8Array, CharArray) | 1073741823 bytes, while the Basis allows 100000000 | prims.c:2958 | `Size`; a request between the object cap and MAX_STRING aborts | LIFT; FIX the mismatch |
| `array_new`, `array_from_list`, `vector_from_list` | 100000000 elements (literals) | prims.c:1737, 1763 | `Size` | LIFT (D5) |
| `vector_concat`, `vector_concat_list` (`MAX_VECTOR`) | 100000000 | prims.c:1793, 1798, 1813 | `Size` | LIFT |
| `reals_new` (`MAX_REALS`) | 100000000 | prims.c:2949, 3006 | `Size` | LIFT |
| `intinf_unpack` digits | 100000000 | prims.c:3158 | `Size` | KEEP (bounded by intinf-max-bits) |
| `socket_recv`, `socket_recvfrom` length | MAX_STRING | prims.c:1484-1488 | `vm_fatal` `bad length` (the Basis checks `Word8Vector.maxLen` first, socket.sml:187, 204, 215) | FIX: Size |
| `utf8_decode` count | n capped at 100000000 | prims.c:1869 | silent cap; documented (prims.sml:857) and the reader loops | KEEP |
| `rt_random_bytes` (`RuneRuntime.randomBytes n`) | n capped at MAX_STRING | prims.c:2802 | silent: fewer bytes than asked; today exit 2 `out of memory` from 1,014,845,433 up (E5's string cap; E6 `defects/rand.out`) | FIX: Size |
| `read_line`, `read_all` (`input_line`, `input_all`, `file_read_all`) | 4 GiB | prims.c:1919-1949 | silent wrap of the length (`(uint32_t)n`), and an unchecked `realloc` | FIX |
| `real_printf` digits (`Real.fmt (FIX (SOME n))`, `SCI`, `GEN`) | 100000 | prims.c:587 | `Size` | KEEP |
| `Real.ldexp`'s exponent, the decimal reader's exponent | clamped to +-100000, +-1e9 | prims.c:573-574, 452-453 | silent; the result is the same (saturates) | KEEP |
| malloc of a primitive's scratch buffer (about 30 sites, E7's catalogue) | the system's | prims.c:518, 590, 722, 890-3071 and others | `vm_fatal` `out of memory` (a VM bug's exit) | FIX: a limit message; SIZE where pre-checked |
| Request-sized buffers (`posix_read`, `file_read_vec`, `receive_buffer`, `term_read`, `rt_random_bytes`, `date_format`) | malloc of n | prims.c:1051-1053, 2051-2055, 1484-1488, 3069-3070, 2802-2803, 893-894 | as the row above, for a request far beyond what exists | FIX before maxLen rises (M3) |
| Field and element index | 2^32 (`uint32_t` parameter) | value.h:320, 322, 348; fastprim.h:20, 23 | nothing below the length cap; past 2^32 under D3 B, the wrong element silently | FIX with D3 B |

### 4. The Basis Library (lib/basis)

| Limit | Value | Where | On exceeding | Class |
|---|---|---|---|---|
| `Array.maxLen` | 100000000 | array.sml:8 (check :20) | `Size` | LIFT (D5) |
| `Vector.maxLen` | 100000000 | vector.sml:7 (check :27) | `Size` | LIFT |
| `CharArray.maxLen`, `Word8Array.maxLen` | 100000000 (own literal) | byte_array_fn.sml:15-18, 22, 25, 32 | `Size` | LIFT |
| `RealArray.maxLen`, `RealVector.maxLen` (and Real64, LargeReal) | 100000000 | mono_real.sml:10, 12, 77 | `Size` | LIFT |
| `String.maxSize` | 1073741823 | string.sml:10 | `Size`; **a string from 1014845433 bytes up to it aborts** (row 2.1) | FIX now (make it truthful); LIFT (D5) |
| `CharVector.maxLen`, `Word8Vector.maxLen` | = String.maxSize | mono_vector_fn.sml:9, 20 | `Size` | follows String |
| Other monomorphic vectors and arrays (Bool, Int*, Word*, Real32, LargeInt, WideChar) | = Vector.maxLen, Array.maxLen | mono_poly_vector_fn.sml:11, mono_array_fn.sml:10 | `Size` | follows |
| `WideString.maxSize` | = Vector.maxLen | widestring.sml:15; widestringcvt.sml:20, 24 | `Size` | follows |
| `Array2`, the mono Array2s | rows * columns <= Array.maxLen | array2.sml:26; mono_array2_fn.sml:14 | `Size` | follows |
| `StringCvt.padLeft`, `padRight` | 1073741823 (own literal) | stringcvt.sml:27-31 | `Size` | LIFT with String (one name, not a second literal) |
| `Socket.recvVec`, `recvVecFrom`, `recvArr` | Word8Vector.maxLen | socket.sml:182-215 | `Size` | follows |
| `RuneRuntime.randomBytes` | 1073741823 bytes, silently | runtime.sml:214-217 over prims.c:2802 | silent (masked today by the object cap) | FIX |
| Basis literal ceiling | 1073741823 | the xc1 hosts compile lib/basis: MLton's Int is 32-bit, SML/NJ 32-bit's 31-bit (E6 section I) | a larger literal does not compile there | KEEP the rule; compute larger values (D5) |

### 5. The compiler

| Limit | Default | Where | On exceeding | Class |
|---|---|---|---|---|
| `--type-work N` | 50000000 per top-level declaration | lib/compiler/elab/types.sml:44; reset elaborate.sml:2826, translate.sml:442, 946; options.sml:157 | compile error, exit 1 | KEEP as a budget (inference is DEXPTIME-complete); D2 the value (E3) |
| `--match-work N` | 1000000 per match | exhaust.sml:11, 18-20; options.sml:158 | compile error `match analysis exceeds N steps` | D2 |
| Match analysis depth | 512, fixed | exhaust.sml:23 | compile error `match analysis exceeds depth 512` | D2 |
| `--functor-budget N` | 1000000 Mid nodes per top-level application | expand.sml:36-38; options.sml:392-394 | not an error: expansion stops | KEEP |
| Budget flags' range | `--type-work`, `--match-work`: 1..1000000000; `--functor-budget`: any count | options.sml:392-397,441-449; language.md:334 | usage error; cannot be off | D2 |
| Budgets in the cache key | | unitcache.sml:164-167 | an override drops the frozen Basis layer | KEEP |
| `-O2` structural equality functions | types of at most 256 nodes (`eqBound`) | core/simplify.sml:346 | larger types use the runtime walk; the -O2 functions have no step budget (performance.md:1802-1806) | D1's sub-decision |
| A unit's pickle | CharArray.maxLen of the compiler's host | util/pickle.sml:20-29; driver/pipeline.sml:176-181 | compile error naming the maxLen | follows D5 |
| Bytecode immediates (`INT i`) | +-2^30 | lower.sml:67, regs.sml:29, stack.sml:35; bytecode.md:508 | larger constants go to the constant pool | KEEP |
| The compile cache | 4 GiB (`--cache-max-size`) | driver/storepolicy.sml:80 | eviction | KEEP |

### 6. Loading, images, native programs

| Limit | Value | Where | On exceeding | Class |
|---|---|---|---|---|
| Bytecode tables: frame size, files, lines, inlined names, inlines, masks | 1000000, 1000000, 100000000, 100000000, 100000000, 1000000 | loader.c:92, 105, 117, 149, 160, 719 | load error (malformed bytecode) | KEEP |
| Bytecode counts and offsets | u32 | loader.c:19, 82-218 | a program's code and constants are below 4 GiB | KEEP |
| The image's object length | u32 | image.c:146, 519 | none today (the object cap is lower); under D3 B a format change and a version bump | LIFT with D3 |
| The image's equality budget | saved as 1000000 when unset; restore keeps the stricter | image.c:201, 615-622 | a later `--equality-work` cannot raise it (HOL4's fork patches the header, and its `configure.sh` fails at `50dc48a43`: it looks for format 15, defect 26; the HOL4 fork patches the file, configure.sh:147-166) | FIX with D1 (0 = none) |
| The image's stack size | not stored: the default | runtime.c:63-68 | | KEEP or store it |
| runeopt `--from-image` | objects of at most 134217727 fields or bytes | src/opt/rbc.sml:44; rbcimage.sml:85 | `an object of the image is too large` | LIFT (read lengths as IntInf or check 64-bit) |
| A JIT's code region | 64 MiB, one mapping | register/jit/compile.c:1154, 188 | graceful: compilation stops (jit.c:201), the interpreter runs the rest | KEEP |
| JIT bookkeeping (code objects, tables) | malloc | register/jit.c:123-375 | exit 2 `out of memory (code objects)` | KEEP |
| runeopt: polls | none | runtime.md:839 | an interrupt or an asynchronous exception never reaches native code | KEEP (D6 must say so) |

### 7. What the system gives, not Rune

| Limit | Where | On exceeding | Class |
|---|---|---|---|
| Open files | file_open (prims.c:1984-1986) | `NONE`, then `IO.Io` with the errno | KEEP |
| Address space under `ulimit -v` | every mapping | as a refused mapping (row 2.3) | as 2.3 |
| Physical memory, Linux | MAP_NORESERVE (sys_posix.c:1741) | the OOM killer: SIGKILL, possibly of another process | D8 |
| Aarch64 kernels with 39-bit user space | 512 GiB of address space | a refused mapping | KEEP; document |
| `write` of more than 2 GiB on Linux | returns a partial count | `Posix.IO.writeVec` returns it; `fwrite` loops | KEEP |

### 8. The hosts (lib/basis and lib/compiler compile on them)

From E6's probe (`hosts/*.out`) [counted]: MLton `Int` 32 bits, every maxLen 2147483647; SML/NJ 32-bit `Int` 31 bits,
every maxLen 16777215; SML/NJ 64-bit and 2026.2 `Int` 63 bits, maxLen 72057594037927935; Poly/ML `Int` 63 bits,
Array.maxLen 72057594037927935, String.maxSize 576460752303423472; MLKit `Int` 63 bits, every maxLen 274877906944
(2^38). The largest literal lib/basis and lib/compiler may hold is 1073741823 [inferred].
