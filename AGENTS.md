# Working on Rune

Rules for contributors and coding agents. Read `docs/architecture.md` first.

## Keep the documentation in sync (enforced)

`docs/language.md` is the contract for what Rune accepts. `make check-docs`
fails the build when it drifts from the code or tests, so every change must
keep these invariants:

* **Any change to what the language accepts or how programs behave**
  (`lib/compiler/frontend/`, `lib/compiler/elab/`, `lib/compiler/core/translate.sml`, `lib/basis/`)
  must update `docs/language.md` (add a row, change a status, or extend the
  *Notes*/*Deviations*) **and** add or adjust a test in `tests/lang/`.
* Feature rows have an id (`exp.case`, `basis.list`, ...). A row marked
  *Supported* or *Partial* needs a test file `tests/lang/<id>_<name>.sml` with
  a hand-verified `.expected` file; a test needs a row. New ids use the
  prefixes `lex. dec. exp. pat. ty. mod. rt. basis.`. Ids contain no `_`.
* Every signature of every library under `lib` is documented in full: a
  member added to one needs a doc comment, a function among them a usage
  head, and so does a new signature (`docs/doc-comments.md`, Documented in
  full): `make docs` and `make check-docs` fail otherwise.
* A program sees of a basis structure what its signature names and nothing
  else: a structure that is not ascribed its signature where it is declared
  is bound to it again in a seal file at the end of `lib/basis/library.build`
  (`seal_list.sml`: `structure List : LIST = List`), which is loaded for the
  programs that mention the structure and for no file of the library, so the
  library keeps its helpers. `make docs` fails for a structure that shows a
  program more. A seal is opaque (`:>`) where it makes abstract a type that
  the specification keeps so, with a `where type` for every type that another
  signature names, since that signature was read with the structure whole; a
  type that several structures share has to be made abstract where it is
  declared instead. `docs/lib/basis/types.md` lists what still leaks.
* A basis structure says which signature it implements in the comment above
  it (`Implements: SIG where type ...`, `docs/doc-comments.md`), and
  `tests/basis/<name>_sig.sml` matches it against the transcription;
  `make check-docs` (`bin/rune-doc-check docs-claims`) wants both.
* Several fibers may use what `lib/basis` keeps in a cell of its own: such a
  cell is changed by `RuneLock.change`, by the ticket and the swap that it is
  made of where a closure is too dear, or by the one fiber that has a
  `RuneLock.lock` (`lib/basis/runelock.sml`; docs/runtime.md, *The library's
  locks*), and costs a program without fibers one look at
  `RuneLock.fibers` at most. The compiler's state and the session's, in the
  REPL, are used inside `ReplSession.alone` (`src/repl/session.sml`;
  docs/repl.md, *Several fibers*), which holds no code of the program's.
* When adding a basis structure, add a `basis.<name>` row listing its members
  and add the file to `lib/basis/library.build` in a block of its class
  (`docs/build.md`). What it provides and requires is worked out from the
  source: the library's index, which every compile derives and keeps in its
  store, and which is never a file in the tree (`rune --basis-index
  lib/basis` prints it; `rune --basis-check`, part of `make check-docs`,
  verifies that a file loaded on demand declares modules and types only). A signature of the
  specification is transcribed in `tests/basis/spec-sigs` first;
  `bin/rune-generate basis-signatures` then makes `lib/basis/sig_<sig>.sml` and its
  line in the build file, and from there on the library's file is edited by hand
  (`make check-docs` wants the same tokens in both). Its test belongs to the Basis
  Library suite: `tests/basis/<name>.sml` and `tests/basis/<name>_sig.sml`,
  written as `tests/basis/README.md` describes, with expected values worked
  out from the text of the specification. `make check-docs` wants a check for
  every member the specification's signature names, and `make test-basis` an
  explanation in `tests/basis/deviations.txt` for every check that fails. A
  reading of the specification, a deviation from it or a choice it leaves
  open is written down once, as a note in the doc comment of the member
  (`docs/doc-comments.md`); a `rune` line of `deviations.txt` needs such a
  note (`bin/rune-doc-check docs-notes`). After changing a line of
  `deviations.txt` about a host, run `bin/rune-generate annotations` and
  `make docs`: the documentation shows those lines under the members, from
  the committed `tests/basis/annotations.txt`.
  After a library change, `bin/rune-test run --level milestone --component
  basis` runs its suites (`--changed` adds those of what uses it). The suite
  on Rune's library compiled by each host (MLton, SML/NJ 110.99.9 in 64 and
  32 bits, SML/NJ 2026.2, Poly/ML, MLKit; `make matrix-quick`), and on each
  host's own library (`make matrix`), is of the hosts' suites (`host:NAME`).
  MLton's and Poly/ML's, the hosts that must build Rune (*Build and
  verification*), run each night and at a campaign's close (`make
  check-hosts`, or `make check-hosts HOSTS=mlton` for one host); the
  others' by hand (`make check-hosts HOSTS=mlkit`).
* **Instruction set / primitives** change only through their descriptions,
  `src/isa/stack.sml` and `src/isa/prims.sml` (then `make isa`, which writes
  the generated files and `runtime/stack/opcodes.def` and `runtime/prims.def`; `make
  check-isa` fails when they are stale), with the corresponding implementation in
  `runtime/` and a description in `docs/bytecode.md`. A primitive that needs the
  operating system goes behind a new call of `runtime/sys/sys.h` that every layer
  answers -- `sys_posix.c`, `sys_win.c` and `sys_none.c`, with `ENOSYS` where
  there is nothing to do -- and is written on the hosts in
  `tests/basis/host/rune-prim.sml`, which the `xc1` configurations of the
  Basis Library suite run. Bump `rbcVersion` in
  `src/isa/stack.sml` if the file layout changes; a change to the
  instructions or the primitives changes the fingerprint of the instruction
  set by itself, which the `.rbc` and images carry. The number of primitives
  and the offsets of the VM's fields are part of the key of the layout that
  native code is made for: after adding a primitive or a field, and after a
  merge that brings one, run `make templates` as well as `make isa`, or the
  VM refuses every program of `rune --native` (the test `native/templates`).
* **A unit's basis and its Mid** are written, read, compared and fingerprinted
  by codecs generated from one description, `tools/codecs/compiler.sml`
  (`docs/units.md`, *Codecs*): a field added to a type it describes -- a
  value's status, a type's, an environment, a signature, a functor, a type of
  Mid -- is added there too, with its layer and what the fingerprint and the
  sameness make of it (or why they leave it out), then `make codecs`, which
  writes the parts of `lib/compiler/driver/unitbasis.sml`,
  `lib/compiler/core/midcodec.sml` and `lib/compiler/driver/unitmid.sml`
  marked as generated; never edit those by hand, and `make check-codecs`
  (the test `make/check-codecs`, in the level milestone) fails when they
  are stale. What a fingerprint reads
  of the compiler's tables is written by hand (`valFacts`, `definition`): a
  fact added there gets its change in `UnitBasis.fpOracle` too, which the
  scenario `fp-oracle` holds to the fingerprint.
* **Native code** (`rune --native`, `docs/native.md`, *Keeping it in step*) is
  made from `Low` by `lib/native/backend`, for x86-64 on Linux and on Windows
  and for AArch64 (what a machine gives it is `machine_sig.sml`), and run by
  `runevm`; `rhc`,
  `rprolog`, `rscheme` and `rlisp` use the same hook. A field of the VM that
  the code touches is named in the tables of `runtime/native/native_offsets.h`
  and `runtime/register/jit/native_layout.h`, never written as a number.
  Whatever the code does to a value or an object -- a tag test, a field, a
  header, an allocation -- it does through
  `lib/native/native_sequences.sml` (`native_sequences_a64.sml` for AArch64),
  which is generated from the JIT's macro-assembler (`runtime/register/jit/masm.c`, run against an assembler
  that prints SML by `bin/runenative-templates`): never write a layout fact
  into the back end; after a change to `masm.c`, to `runtime/value.h`, to the
  layout of `struct VM` or to those tables run `make templates`, since
  `check-templates` refuses a stale file. A primitive the code does in line
  changes with its C code in
  `runtime/prims.c`; `tests/opt/prims.sml` runs each on its edge cases. A rule
  of the frames that tier 2 keeps, native code keeps. `make
  test-register-native` holds it to what `runevm` prints.
* **The stack bytecode** has a reader and a check of its own in the compiler
  (`src/isa/rbc.sml`, with the loader's messages, and `src/isa/rbccheck.sml`,
  `docs/bytecode.md`, *What the stack target promises*): a change to the
  `.rbc` format or to what an instruction does to the stack changes them, and
  a new instruction of the stack set goes into `tests/opt/every-opcode.rasm`,
  which runs every instruction, and its `.expected`.
* **A pass of the compiler** (docs/ir.md) runs through `Pass.stage`, with the
  printer and the size of what it makes and the lint of its representation;
  a pass that rewrites asks `Pass.spend` before each rewrite, and one that
  optimises says from which level it runs. It comes with a test in
  `tests/ir`, and what its representation keeps is written down in
  `docs/ir.md`. Code is made by `Lower` and a target (`Stack`, `Regs`) at
  every level, after the optimisations of Mid from `-O1` (`Shake`, `Lift`,
  `Workers`, `Simplify` with its inlining and specialisation): `make
  check-levels` holds `-O0` (no optional pass but `trees` and `shake`),
  `-O2` and `-O3` to the same output, traces included, and exit status for every program. A pass that
  moves code into another function keeps its frames for traces (`Mid.pos`,
  docs/ir.md, *Positions*). A rewrite must leave every lint satisfied at
  any `--fuel`: what it makes of several parts is one rewrite, or each part
  is valid alone. A pass that deletes a binding of the top level, or
  assumes it sees every use of one, asks `Pass.whole` first: with
  `rune --units` it sees one unit, and a unit after it may name the
  binding (docs/units.md). `make check-units` holds every program of
  `tests/lang` and `tests/perf` compiled so to its output compiled whole,
  and the compiler compiled in units to compiling itself byte for byte.
* **The cache** holds a unit's key to what its compile reads, and nothing but
  tests ties the two together (`docs/testing.md`, *The checks of the cache*):
  a new option of `rune`, or a `RUNE_` variable the compiler reads, has a row in
  `tests/runner/cacheflags.sml` that says whether it reaches a key; a root a
  compile reads has a line in `tests/incremental/roots.tsv`; a change to a key
  runs `make test-cache-random`; and a change to the code of a mutant of
  `tests/runner/cachemutantlist.sml` keeps that mutant applying and caught
  (`make test-cache-mutants`).
* **The folders of `runtime/`** say what depends on what. The runtime both
  VMs link is directly under it (`vm.h`, `value.h`, the heap, the loader,
  the primitives, images, `main.c`, and the generated `isa.h` with what the
  two instruction sets share), with the collector in `gc/`; `sys/` is the
  system layer; `stack/` is
  `runevm-stack`'s loop and instruction set and `register/` is `runevm`'s,
  with its JIT in `register/jit/`; `native/` is what native
  code needs of its own (`rune --native`); `census/` is the instrumented build. A file names a header of
  another folder by its path from `runtime/` (`sys/sys.h`,
  `register/jit.h`), which the one include path `-Iruntime` finds, so a
  dependency across folders shows in the include. The shared files include
  nothing of `stack/`; keep it so. What is outside an engine -- the
  collector, images, traces and raises, the debugger and its primitives,
  the census -- reads frames only through the walk of `vm.h` (*The frames,
  as the runtime reads them*: `vm_frame_top`, `vm_frame_down`,
  `vm_frames_from` and the rest), which each instruction set gives
  (`runtime/stack/isa_stack.c`, `runtime/register/isa_regs.c`), never
  through `vm->frames`; a handler, the stack's watermark and the debugger
  hold a frame's id, not its index (native-frames.md, M3).
* **Fibers** (`runtime/fiber.h`, `runtime/fiber.c`, `runtime/gc/fibers.c`;
  docs/runtime.md, *Fibers*) are the register VM's, in its loop, in its JIT and in
  native code made of a program that can have more than one. Nothing makes a fiber
  ready before its context is saved, and what a worker holds for the running
  one is a line of `FIBER_RUNNING` (`runtime/vm.h`), which the switch moves:
  a new field of the running frame, of the stack or of the handlers goes
  there or is made again by `fiber_run`. A suspension under evaluation names
  its fiber and those that wait for it in field 0 (`thunk_owned`,
  `runtime/value.h`): what puts one there, updates it or leaves its code by a
  raise looks at `View.thunks` first, and a collector that reaches one reaches
  them. Where suspensions run again (`Program.reruns`, lazy ML's) a fiber that
  leaves marks those it evaluates as held (`hold_thunks`), so that no switch
  in line is made for such a program. Compiled code has the switch in line
  as well (`switch_to_next`, `runtime/register/jit/emit.c`), which changes
  with `fiber_leaves`, `fiber_run` and the queue; it takes the lines of
  `FIBER_RUNNING` from the table. A primitive that may switch has the
  effect `Switches` in `src/isa/prims.sml`, so that `PRIMPUSH` calls it, and
  native code gives it the landing where it goes on (docs/native.md,
  *Fibers*), as it does at every poll; what native code calls in C without one
  gives the worker to no other fiber. One
  that may have to wait for something outside the program does not wait in
  the call where `fiber_may_wait` says that others could run: it asks
  `fiber_answer` first, tries without waiting, and gives what is not to be
  had yet to `fiber_waits` (`runtime/fiber.h`), after which it is called
  again. A descriptor that the program may have named is closed by
  `fiber_close_fd`. An operation has the bytes of an object of the heap where
  they lie only while `vm_hold` keeps it there, whose answer is the
  operation's `pin`, and is freed by `fiber_op_free`. Code
  that writes a value to the stack or the fields of a fiber that does not run
  puts it on the list of the minor collection (`fiber_touch`), and code that
  walks frames beside the running stack does it through `fiber_walk_in` and
  `reg_stacks_each`. What ends a fiber's wait, whatever its reason, does it by
  `fiber_wait_close` and goes on only where that gave it the fiber; an
  interrupt does so in `fiber_cut` alone. A turn ends at a poll and nowhere
  else, in any engine: none falls between a `RET` and its caller's reads of
  `VM.rets`, nor between the entry of a suspension's code and its claim, and
  what is asked of a worker for the next poll is decided in `fiber_asked`. In
  native code made for fibers an allocation is no poll, though it is one in
  other native code.
  Other threads write `VM.interrupt`, which changes through
  `vm_interrupt_bits` alone, and `VM.stack_room` and `VM.alloc_limit`, after
  each write of which it is read again. A test that expects counts or what
  one order alone gives runs under `--slice=N`, the deterministic schedule
  (0: no turn ends by itself; in native code `N` counts polls, another
  schedule), and what holds in every order by the clock too
  (`fibers/monitor`). A field of an object that the collector does not follow
  has its case in `unscanned_field` (`runtime/image.c`), or an image loses it.
  `bin/rune-test run 'fibers/*'` runs them in every engine under every
  collector's stress.
* **Several workers** (`runevm --workers=N`; docs/runtime.md, *Workers*): the
  stop and the locks are `runtime/world.c`'s, whose header says the five rules
  that each line of it keeps, and a change to one of them runs
  `concurrency/directed/*` and the mutants `stop-*`. The loop of a worker
  among several is `runtime/register/many_loop.c`, over the same bodies: a
  body polls with `POLLED()` after it and calls a primitive by `CALL_PRIM`. Code
  that the JIT makes for several workers is what `Masm.shares` adds
  (`runtime/register/README.md`, *Several workers*): an emitter asks it, never
  the VM as the code runs, so that one worker's code has no instruction more;
  only who has `JitProgram.compiling` writes the JIT's tables, or who stopped
  the world, and each is read without a lock, so an array of them grows by
  `jit_grown` and an entry is written after what it names. A
  worker may be stopped, and every object moved, at a poll, in the slow path of
  an allocation and wherever it takes the scheduler's lock (`world_take`), so
  C holds no heap pointer in a local across any of the three. A primitive that
  touches more than the heap, the worker and its fiber has the effect
  *System*, which has it called with that lock; a call of the system's in it
  that may take long is made in C (`IN_C`, and `IN_C_LONG` where what it waits
  for may be another fiber's doing, which gives the lock back, as `IN_FILE` does
  for a file of the VM's table, which is the worker's meanwhile; docs/runtime.md,
  *In C*), with no value and nothing of the `VM` touched inside; and one that
  needs every worker still says so in `prim_needs`. A fiber is made ready
  through `ready` alone (`runtime/fiber.c`), let go of in `next_among` alone, or
  in `parks_at_once` before it says that it parks, after which it is another's,
  and its wait ended by the calls of `runtime/parking.h` alone, whose steps GenMC
  checks as they stand there: a change to them runs `concurrency/queues/genmc`
  with GenMC at hand, and `concurrency/knob/*`. What a worker counts is its own
  (`fibers_own`), and is summed where it is asked for. The locks are taken in one
  order: foreign code's (`world_foreign_take`), then the scheduler's, and
  with `World.lists` or `World.tables` none. A collection of theirs is the work of
  several (`runtime/gc/collectors.h`), of the nursery (`runtime/gc/minor_many.c`)
  and of the whole heap (`runtime/gc/mark_many.c`): a walk over frames, cards or fields is
  written once, in `runtime/gc/minor_body.h`, for the first and for `minor.c`, the
  one worker's, and what `mark.c` does to an object `mark_many.c` does too, so
  that a rule of the one is changed in both; what a cycle of the
  low-pause collector has found is marked by several beside the fibers that run in
  `runtime/gc/beside.c`, whose marks are those of `cycle.c`; what one collector writes and another reads meanwhile goes
  through the calls of `runtime/gc/together.h`, which GenMC checks as they
  stand; and a change to any of these runs `concurrency/directed/collectors/*`,
  the mutants `young-*` and `mark-*` and, with GenMC at hand, `concurrency/queues/genmc`.
  What a worker does that a trace should tell is an `EVENT`
  (`runtime/events.h`). A program of `tests/fibers` is in one of the lists of
  `tests/runner/workers.sml`.
* **The stack VM's loop** (`runtime/stack/interp.c`, `runtime/stack/loop.h`) keeps its state in
  its own variables: a body of `src/isa/stack.sml` that is not shared is
  written in the loop's words (`PUSH`, `POP`, `TOP`, `LOCALV`, `JUMP_TO`,
  and `SYNC()` before anything that reads the VM's stack pointer or pc --
  the collector, a raise, a primitive, a frame pushed -- with `RELOAD()`
  after what may change them); a shared one (runtime/stack/ops.h) is written against
  the VM. A push does not check: the loader works
  out each function's deepest stack (`runtime/stack/isa_stack.c`), so an instruction's
  `pops`/`pushes` must say what it does.
* **runtime/register** (`runtime/register/`, `bin/runevm`; `runtime/register/README.md` is the
  VM as built, and every change to `runtime/register` keeps it so) runs the register
  bytecode (`src/isa/regs.sml`, what `rune` makes unless told `--target=stack`) on the runtime
  of `runevm-stack`, whose part that is the stack bytecode's is `runtime/stack/isa_stack.c`
  and runtime/register's `runtime/register/isa_regs.c`. Its loop keeps its state in its own
  variables as the stack VM's does: a body of `src/isa/regs.sml` is written
  in the loop's words (`R`, `PUSH`, `POP`, `ENTER`, `ROOM`, `FATAL`,
  `EXPECT`, and `SYNC()` before anything that reads the VM's stack pointer,
  pc or count, with `RELOAD()` after what may change them or move the
  stack); a push does not check, since the checker works out each
  function's deepest stack (`runtime/register/isa_regs.c`). A primitive done in the
  loop (`runtime/register/fastprim.h`) gives the primitive's result or declines, and
  changes with its C in `runtime/prims.c`; the oracle `register` of `tests/runner/oracles.sml` holds
  `tests/opt/prims.sml` to the same output on both VMs. `make test-register`
  (the tag `test-register`, in the level campaign and most of it in the
  milestone) holds runtime/register to what `runevm-stack` prints and allocates;
  a change to the register instruction set is `make isa` and a test, as
  for the stack one; a change to `runtime/register` also runs `make test-register-asan`
  and `make test-stress`, and the Windows and portability rules below,
  whose VMs it is built for too. `vm_loop` is a driver, as `loop_many` is
  for several workers, and no engine calls another (`runtime/register/jit.h`): the interpreter hands the VM back, exact,
  where a frame's code is native (`HANDOVER`, `RETURN_NATIVE`, `RAISED`),
  native code hands it back where a frame is interpreted, and a helper
  native code calls never runs bytecode nor compiles any; `make
  test-register-jit` (the tag `test-register-jit`, in the level campaign, a
  part of it in the milestone) holds the driver to never nesting.
  `runevm` tiers up to tier 2 by default (`--jit=opt`, M10; M6 to
  M9 `--jit=baseline`), so every suite runs that way; the oracle runs
  the other modes. **The JIT**
  (`runtime/register/jit/`, `runtime/register/README.md`, Tier 1): an instruction of the
  register set has, beside its body, an emitter in `runtime/register/jit/emit.c`
  (its prototype is generated into `runtime/register/jit_emit.h`, so the build fails
  without it) that does what the body does in the same frame, written
  over the macro-assembler (`runtime/register/jit/masm.h`) and the portable
  assembler (`runtime/register/jit/asm.h`, M12) -- never an encoder: `make
  test-register-jit` checks that no `x64_` or `a64_` name occurs in the
  emitters, the macro-assembler or the compiler, and an operation a
  target lacks is added to `asm.h` with both implementations and a
  line in README.md's *The targets*. The macro-assembler's rules
  the emitter keeps:
  the VM exact (`ms_sync`) before any call into C and reloaded
  (`ms_reload`) after -- unless the C is a helper declared as touching
  nothing of the VM (`compile.h`) -- no heap pointer in a machine register
  across one, every store into an object through `ms_store_field`, or
  `ms_set_field` (`ms_set_element` for an array's element) where the
  object exists, a field of the VM by `offsetof`, never a number, and the size of a
  `Frame` computed, never written as a shift (`ms_frame`). A primitive
  done in line (`prim_inline`) gives exactly what `fastprim.h`'s
  `prim_fast` gives and goes to its slow path wherever that would answer
  0. What the loop does to `--count`, the code
  does too: the oracle `jit` of `tests/runner/oracles.sml` (in `make test-register-jit`) holds every
  program, and the compiler compiling itself, to the same output and
  counts interpreted, compiled, with every other function compiled
  (`--jit-only=odd`) and under `--jit-stress`, and every instruction to
  occurring in them. A primitive done in line by the loop and by the
  code changes with its C in `runtime/prims.c`. A native address lives in a
  frame's return word (its header in the value stack, native-frames.md
  M4: an odd number, which the code objects' landings name), a handler's
  `native`, the worker's `jit_own.at`, a waiting fiber's `Fiber.at` and the
  table of calls (`JitProgram.calls`) and nowhere else -- a known
  call's jump into its callee's code, which a caller compiled after its
  callee has (one compiled before goes through the table for good: code
  once published is never written again, and `jit_code_write` alone writes
  the region, which is mapped twice so that no page's protection changes),
  makes the caller depend on it (`jit_depend`) -- so that
  invalidating a function's code is a walk over the frames and handlers
  and a store into the table (`jit_invalidate`). Compiled code keeps the
  frame in `r14` alone: `VM.fp` and `VM.func` are right only where the
  code has synced (`ms_sync`, `ms_exit`, the stubs), so a helper called
  without a sync (a lean call) reads neither them nor the frames, and
  `VM.fp_low` changes in C through the walk's functions alone
  (`vm_frames_mark_low`, and in `isa_regs.c` the return barrier that
  keeps it, native-frames.md M5: a reader of a frame's return word sees
  through the barrier's). Compiled code keeps the allocation pointer in
  `rbp` and writes `alloc.used` and `bytes_allocated` back at its syncs
  (native-frames.md, M8), so C that changes `alloc.from` or `alloc.size`
  ends with `vm_alloc_limit`, the limit the code compares with, and C
  that reads `alloc.used` does so where the code has synced. **The homes** (tier 2,
  README.md): an emitter reads and writes a register through the
  macro-assembler's accessors only, never `[r14 + 16 k]`; `rbx`, `rsi`,
  `rdi` and `xmm2` to `xmm15` are homes, so an emitter that uses one as
  scratch, or sets a call's arguments, writes the homes back first
  (`ms_writeback`) and loads them again after (`ms_reload`,
  `ms_reload_homes`, `ms_call_lean`); a place code is entered from
  outside is a landing (`jit_landing`), never a label. A home may hold a
  pointer (M7): a call into C that may collect is made after `ms_sync`
  and followed by `ms_reload`, never as a lean call, and a helper's
  arguments come from scratch registers, never from homes. Tier 2 trusts
  the representations section for the shape of a value (`ms_trusts`):
  an emitter that tests a tag, a kind or a length asks it first, and
  the loop and tier 1 keep every test, so the oracle's interpreted run
  is what a wrong program is held to. A frame that compiled code makes
  lies in the stack's clean part, whose slots hold unit or values
  written since the last collection (`VM.stack_clean`): no code fills
  its registers with unit, but a caller of a callee without an arity in
  the section. An
  instruction's effects are complete at its end, and the code may
  leave for the interpreter at any boundary (`ms_exit`,
  `--deopt-stress`): an emitter that keeps anything outside the frame
  across a boundary -- other than a comparison's flags for the branch
  fused onto it -- breaks that. Tier 2 is run by the oracle `jit` of `tests/runner/oracles.sml` on
  every program (`--jit=all --jit-tier=2`, every other function, and
  leaving after every instruction). **The representations
  section** (`docs/bytecode.md`): a new instruction that writes a register
  of a known representation says so in the register checker's lint
  (`runtime/register/isa_regs.c`), and the compiler's `Lower.repOfRhs` says the same
  of the operation.
* **What threads share** (docs/testing.md, *Tests of the concurrent
  runtime*): a change to the scheduler, to a protocol between workers (the
  stop, parking, the claim of a suspension) or to an access in the C of
  `runtime/` that more than one thread makes runs `make test-tsan`, the VM
  under ThreadSanitizer, which is held to no report, and changes the model of
  the protocol beside the code (`tests/concurrency/models`, and
  `tests/concurrency/litmus` for a barrier or the order of an access) with
  the verdicts in its table; `bin/rune-test run 'concurrency/models/*'`
  checks them. A rule that the C keeps and only a test can hold has a row in
  `tests/concurrency/mutants.tsv`, with the edit that leaves it out and what
  sees that: a new rule brings its row, and a change that moves the text of
  an edit moves the row (`concurrency/tables`, in `check`, fails otherwise).
  A new variable of the process has a line in `tests/runtime/state.tsv` that says
  why several VMs may share it (`bin/rune-test run 'vm-state/*'`), and code
  that changes a field of the shared part that `View` (`runtime/vm.h`)
  copies ends with `vm_view`.
* Compile-error behaviour is covered by `tests/errors/` (first error line must
  contain the `.expected` text). Warnings are covered by a `.cwarn` file next
  to a `tests/lang/` test (the compiler's stderr, compared exactly); a test
  without one must compile silently. `--typecheck-only` must judge every
  program as the compile does, but where a `.typecheck-error` or
  `.typecheck-ok` beside it says otherwise (docs/testing.md).

## Build and verification

* Compiler sources are listed in `rune.build` (ordered, after the libraries
  it names, through `lib/compiler/internal.build`, which the compiler's
  library names it a friend to use, and in its `files ... end` block;
  docs/build.md), those of `runeisa` in `runeisa.build` and those of
  `runeffi` in `runeffi.build`; the MLton, SML/NJ, Poly/ML and MLKit build
  files are generated from the plans committed beside them (`rune.plan`, ...) —
  never edit `build/`, nor a plan by hand. Those of the documentation
  generator `runedoc` are in `runedoc.build` (Rune-only; its plan
  `runedoc.plan` is in `RUNE_ONLY_PLANS` and read by no host), those of rhc,
  the haskell98 roadmap's compiler, are in `rhc.build`, whose plan `rhc.plan`
  no host reads (below); those of rprolog, the Prolog roadmap's compiler, are in
  `rprolog.build`, whose plan `rprolog.plan` is likewise in `RUNE_ONLY_PLANS`
  and read by no host (below); those of rscheme, the Scheme roadmap's compiler,
  are in `rscheme.build`, whose plan `rscheme.plan` is likewise in
  `RUNE_ONLY_PLANS` and read by no host (below); those of rlisp, the Common Lisp
  roadmap's compiler, are in `rlisp.build`, whose plan `rlisp.plan` is likewise
  in `RUNE_ONLY_PLANS` and read by no host (below). After an edit of one of these
  build files, or of a build file they use, run `make plans` and commit what it
  prints (docs/building.md, How a host gets its list).
* The Rune release that stage 0 starts from comes from `make hosts`
  (`${RUNE_HOSTS:-~/.local/rune-hosts}`; `make` fetches it itself when it
  is missing), and the host SML systems from `make hosts HOSTS=all` (or
  `HOSTS=mlton`, one of them), never from the machine's PATH. Only the
  hosts' suites need them: `make`, `make check` and `make doctor` need no
  host but the release (`make doctor SCOPE=all` checks the rest).
* In a cloud coding environment (e.g. `CLAUDE_CODE_REMOTE=true`), follow
  `cloud/SETUP.md` first. On Claude Code on the web its session-start hook
  (or the environment's setup script, where several repositories keep the
  hook from running) prepares the machine and writes what it did to
  `/tmp/rune-session-start.status`; where that file is missing, run
  `make doctor` and ask the user before installing the packages it reports.
* The compiler has no built-in library path: `--lib DIR` is required, and each
  `bin/rune*` is a generated wrapper that passes it and execs the payload next
  to it. Nothing absolute is baked into the bytecode. `make install` writes the
  same kind of wrapper for the installed tree (`scripts/install.sh`).
* The compiler, and the 17 libraries it and its build/ISA/FFI tools need
  (`aarch64`, `binary`, `binfmt`, `checksum`, `collections`, `compiler`,
  `digest`, `ffi/model`, `io`, `json`, `language/c`, `link`, `native`,
  `pretty`, `source`, `unicode`, and `x64` — the transitive closure of
  `rune.build`, `runeisa.build`, `runeffi.build`, and
  `tools/builder/native.mlb`),
  must build with itself (`make boot`) and with MLton and Poly/ML, and
  those builds must produce identical bytecode (the owner's rule,
  2026-12-20). SML/NJ (110.99.9 in 64 and 32 bits, and 2026.2) and MLKit
  are no longer required, being too buggy: a build of theirs that breaks is
  dropped, not worked around, until a newer release brings it back, and
  since 2026-12-24 all four are, from the nightly, from the comparison and
  from what `make check-hosts` runs unless told their names. Nothing else -- rhc, rprolog, rscheme, rlisp, runedoc, a library
  the compiler does not need -- has to build with a compiler other than
  Rune. The host builds and the comparison are the hosts' suites (the tags
  `host:NAME`, `docs/testing.md`, *Hosts*): MLton's and Poly/ML's run each
  night and at each campaign's close (`make check-hosts
  HOSTS='mlton polyml'`), not in `make check`. Follow the portability rules
  in `docs/building.md` (Basis-only code, no dependence on `Int` being
  wider than 31 bits, since 32-bit Rune will move to a 31-bit `int`,
  deterministic iteration, and sources that stay inside the language
  described in `docs/language.md`: explicit `IntInf` operations, Rune's
  Basis subset).
* What to run when (`docs/testing.md`, *Levels* and *CI*). The levels nest:
  `quick` is in `milestone`, `milestone` in `campaign` and `campaign` in
  `nightly`; the tag `measure`, the harnesses that measure rather than
  judge, is in none.

  | When | Run | What it is |
  |---|---|---|
  | While editing, any time | `bin/rune-test run --level milestone --changed`, or `make quick` | the level milestone's tests of the components a change since `HEAD` touched (`tests/runner/components.tsv`) and of those whose build files reach it; `--component NAME` keeps one component's, and a filter any test (`bin/rune-test list` names them). `make quick` is the level quick, a smoke test of under a minute: `tests/lang` in its first way, a smoke test of each library, `tests/doc` and the canaries, no test of 5 s or more and no host's build |
  | Before finishing any change, and after each milestone's commit | `make check` | `make`, then the level milestone, about 16 minutes with the machine to itself: the compiles of `tests/lang` and its default way, every test under 4 s of CPU, every test that caught a catalogued fault, and differential checks as its budget leaves |
  | At a campaign's close, before it merges | `make check-campaign`, then `make check-hosts HOSTS='mlton polyml'` | the level campaign, every test of the tags `check` and `nightly` but the hosts' and `measure` (about 11 h here at `-j 8`, and less than two in CI's twelve shards); then the suites of the two hosts that must build Rune (`host:mlton`, `host:polyml`): their builds of the compiler compiling and running the tests, their matrices of the Basis and the libraries on them, with what those wait for (a library the compiler does not need that fails there is marked `HOST-BUG`, never worked around). `make check-hosts` alone runs those two, `cross/*` and the outside oracles, the level nightly less the campaign, `measure` and the hosts that build Rune no more; `make check-hosts HOSTS=NAME` runs one host's suite and what it waits for, `HOSTS=all` every one's (5.4 h here at `-j 8` on 2026-12-13, most of it MLKit's), with the hosts that `make hosts HOSTS=all` installs |
  | Each pull request and push to `master` (CI) | `.github/workflows/check.yml` | the level campaign, built once, with the Rune release kept in the Actions cache and no other host, and run in twelve shards at `-j 2` (`bin/rune-test run --no-build --level campaign --shard I/12`), each with the runner's history (`build/test-history.tsv`) kept there too; a pull request is not ready until it passes there |
  | Every night (CI) | `.github/workflows/nightly.yml` | the level campaign, a job for each group of components; MLton's and Poly/ML's suites in a job each (with its host and the release alone, `make hosts HOSTS="rune NAME"`), one for `cross/*` (with both) and one for the outside oracles, whose failure fails none of Rune's (a failure of MLton's or Poly/ML's build of the compiler is still a defect to fix); the compiler's mutants in four shards; SDL; the tag `measure`, alone on its runner; and the coverage guard, `make guard`, with `make guard-weekly` on Sundays and after a day that changed the compiler: what the level milestone reaches, kills and catches, held to `tests/guard/baseline.tsv` (a change to the level that lowers it needs the owner's word; `docs/testing.md`, *The coverage guard*) |

* The tests are those of the runner `bin/rune-test` (`docs/testing.md`,
  *Running the tests*). `make` alone does not build it: run `make
  bin/rune-test` once before running it by hand. It runs the tests at once
  where they share no files; a passing test prints nothing, a failure
  prints a block with its reason, the directory its output is kept in and
  the command that reruns it, and the last line begins `RESULT:`. A test
  names the targets it needs (`Test.needs`), and the runner makes them
  before the test starts (*What a test needs made*): a filtered run builds
  only what its tests need, `--no-build` makes nothing and turns a missing
  or stale target into an error that names `make TARGET`, `--dry-run` says
  what a run would make and run, and `--failed` runs again what failed last
  time. A `make test-*` or `make check-*` target that runs a suite runs its
  tag, an alias kept for one release (`make test-register` is
  `bin/rune-test run --tier test-register`, the tests of the filter
  `tag:test-register`); `bin/rune-test list` shows among a test's tags the
  levels that hold it (`milestone`, `campaign`). A profile adds what a kind
  of change also needs beyond the level milestone: `bin/rune-test run
  --profile vm` (`runtime/register` and the VMs: the sanitizers, stress,
  Windows, portability), `--profile layout` (the heap and its headers),
  `--profile library` (the matrix and the hosts) and `--profile docs`
  (`docs/testing.md`, *Tiers, profiles and what changed*). A test whose tool
  the machine lacks (a PTY backend, qemu, Windows, a host) is skipped with
  how to install it, and is an error in `make check` and `make
  check-campaign` when it is of the tag `check`; `bin/rune-test doctor`
  lists what a selection needs. A test that fails now and then:
  `bin/rune-test run FILTER --until-fail --under-load` catches it. Only the
  hosts' tests are `flaky`, run once more when they fail; a flake of Rune's
  own tests is load or a fault to find. A known failure not yet mended goes
  into `tests/runner/quarantine.txt` with its end date and who looks, never
  into a file of expectations as a `HOST-FLAKY` line (`docs/testing.md`,
  *Flaky tests*). `bin/rune` is the self-hosted compiler, so it is what
  every test uses by default, and no test of the levels needs another
  host: `runeisa` and `runedoc` are Rune's builds too. For
  VM changes also run the suite with the
  sanitizer build, `make vm-asan && bin/rune-suite --vm bin/runevm-stack-asan`,
  and with a collection at (nearly) every allocation, `make test-stress`.
  A read of an object's kind is `obj_kind` in C and `kind_is` in the
  macro-assembler, and a store into an object that exists is `obj_set_field`
  (which takes the VM) in C and `ms_set_field` or `ms_set_element` in
  compiled code, the store and the barrier together, which native code's
  sequences are made from (a fill of a fresh
  object is `obj_fill_field` and `ms_store_field`): the header's second
  byte, `pad`, is the collector's, four bits of it zero in every build but
  the one that tests them, and the first byte's high four are kept for the
  native-codegen roadmap; a field, a byte or a real of an object that
  another worker may write is read and written through `value.h`'s accessors
  (`obj_field`, `obj_byte`, `obj_real` and their `set`), never through a
  pointer into it; and the barrier marks the card of an old
  object's field that is given a pointer into the nursery, so that a store
  around it loses an object at the next minor collection. `make test-heap`
  (the tag `test-heap`, in the level campaign, a part of it in the
  milestone) holds both, on a VM whose collector sets the bits of `pad`,
  and runs the language's tests with the heap checked before and after
  every collection of a small heap and nursery (`runevm --gc-verify`),
  which finds a store the barrier did not see; run it for a change to the
  heap, to the header or to an emitter that reads or writes an object.
* The native build of the register VM also runs in GitHub Actions on
  aarch64-linux (`.github/workflows/aarch64.yml`, the `ubuntu-24.04-arm`
  runner): `make bin/runevm`, whose GMP configuration `bin/rune-build`
  writes; `bin/rune-build` is built by the first of the Rune release,
  Poly/ML and MLton that `scripts/boot-host.sh` finds, which there is the
  release, which it fetches itself (it ships a VM for aarch64); the job
  installs MLton too (`scripts/fetch-hosts.sh mlton`), which would build
  it were the release not to be had.
  That is this machine's VM. The qemu build of `bin/runevm-aarch64` is a
  different one.
* `make check` never compiles `runtime/sys/sys_win.c`, so a green `make check` says
  nothing about Windows. A change to the VM core, to `runtime/sys/sys.h` or to the
  system layers is done only once `make windows` builds all four VMs and
  `make test-windows` passes on them (`tests/lang`, `tests/runtime` and the Basis
  Library suite, for the stack bytecode and the register one; about 15
  minutes). It needs the mingw-w64 toolchains and a
  Windows to run the `.exe`s, which is what `make doctor` reports.
* `make check` also builds the VM for one machine only, so it says nothing
  about a machine of another width or another byte order; the level
  campaign holds the tests below, which CI runs for every pull request,
  but not the milestone. `make portability`
  builds it for a 32-bit x86 and for a big-endian 64-bit PowerPC, and
  `make test-portability` runs `tests/lang`, `tests/runtime` and the Basis Library
  suite on both -- the PowerPC one under qemu -- checks that the counts of
  `--count` agree to the byte on every VM, and carries an image of
  `Runtime.save` between them in every direction. A change to the layout of a
  value, to the heap, to the bytecode format or to `runtime/image.c` is not done
  until it passes. The layout itself lives in two places and nowhere else:
  `runtime/value.h` (how a value is represented and an object laid out: every
  tag test, construction, unboxing, header read and write, field access,
  size and forwarding is a function there, and the rest of `runtime/` is
  written over those names) and `runtime/register/jit/masm.c` (the same operations
  as machine code, its numbers asserted against `value.h` at compile
  time), from which native code's sequences are generated. A new `.tag`,
  `->kind`, `->len` or `OBJ_FIELDS` outside `value.h` is a mistake, and
  so is an offset or a size in an emitter (heap-layout M3). It needs a 32-bit libc, clang, a powerpc64 sysroot and
  qemu, which `make doctor --scope portability` reports. Two bugs it found
  when it was written: a `Value` of 12 bytes where the 32-bit System V ABI
  aligns an `int64_t` to four, and `realpath` undeclared under an older
  glibc's headers.
* `bin/rune-external regression DIR` runs MLton's regression programs
  (`regression/` of github.com/MLton/mlton, not part of this repository) as
  an external conformance corpus; `tests/external/mlton-skip.txt` lists the
  programs that need Basis Library parts Rune lacks or MLton-specific
  behaviour, each with its reason. A program that fails and is not on that
  list is a bug.
* Comments are written in the language of `docs/doc-comments.md`, and in a
  signature every comment documents something, is a `----` heading or is
  prose; `make check-docs` lints `lib/basis` and `src`. The documentation in
  `docs/lib` is made from the libraries' comments, and `docs/lib/README.md`
  lists the libraries. A library's overview is `README.md` beside its sources:
  the heading is the name that list uses (`docs/doc-comments.md`). After
  changing a signature, a comment or that file, run `make docs`
  and commit what it writes (`make check-docs` fails on a stale tree). Never
  edit it by hand.
  Every piece of an `Example:` is a claim, a closed `bool` that is true; it is
  compiled by `make docs` and run by `make test-basis`; give a description an example where it shows
  what prose cannot, and find its value by running it.
* A library beside the basis library (`lib/NAME`, compiled with `rune --library
  NAME`) has a `library.build` in the basis library's form, whose header
  says what it `requires` and what it `exports` (docs/build.md, *A library's
  header*): a client names each library it uses a name of, since `requires`
  is not transitive, and a header `bin/rune-migrate` wrote it writes again
  (docs/build.md, *Migrating a tree*); its index records what each file uses
  of the basis library as well (`rune --basis-check --library NAME` checks
  it). It may not use `_prim`,
  and what it exports is ASCII, so that a program in every mode can name it
  (docs/build.md, *A library's build file*). Nor may it take `allowAddress`,
  the elaborator's wall around the raw-address primitives (the driver does
  not read it from a library's build file): of the whole tree, only rhc's
  door, `src/rhc/address.sml`, one unit of rhc's program build, is annotated
  `allowAddress`, to hand Core's interpreter its address operations
  (docs/ffi/addresses.md; the owner's rule, 2026-12-07). Annotating any
  other unit with it, or copying the door, is refused in review, as
  `--allow-prim` is. The mechanism's tests are in
  `tests/lib` (`make test-lib`), and a library's own tests, `tests/lib/NAME`, are suites on
  `lib/test/unit` (`Test`, `Expect`, `Main`; docs/lib/test/unit), whose
  `PASS`/`FAIL` lines both targets read. After a change to such a library,
  `bin/rune-test run --level milestone --changed` runs its suites and those
  of what uses it. Its tests on MLton, SML/NJ 110.99.9, SML/NJ 2026.2,
  Poly/ML and MLKit, against their own Basis (`make test-lib-hosts`, the
  tests `lib-hosts/*`), are the hosts' suites (`host:NAME`), of which MLton's
  and Poly/ML's run each night and at a campaign's close (`make check-hosts
  HOSTS='mlton polyml'`). Only the libraries the compiler needs have to
  build on MLton and Poly/ML (*Build and verification*); for any other
  these runs are informational. **Never work around a
  bug of a compiler other than Rune in such a library** (the owner's rule, 2026-09-27): write it plainly, and mark the
  failure as `HOST-BUG` in `tests/lib/deviations.txt`, with a report in
  `docs/bugreport/HOST`.
  Since the owner's rule of 2026-12-20 (and `D2` of `docs/plans/lib/lib-refactor4.md`)
  every library outside the 17-library mandatory compiler closure (`aarch64`,
  `binary`, `binfmt`, `checksum`, `collections`, `compiler`, `digest`,
  `ffi/model`, `io`, `json`, `language/c`, `link`, `native`, `pretty`,
  `source`, `unicode`, `x64`) is Rune's alone; `tests/runner/libhosts.sml`
  is pruned to that 17-library closure (retaining `lib/random`,
  `lib/test/property`, and `lib/test/unit` solely as the host test harness
  for those 17 suites). `lib/language/haskell` and rhc (`rhc.build`, `src/rhc`) were the first
  (docs/plans/language/haskell98.md, D42): Rune alone is required to build
  them, and their tests run on Rune; the other hosts are informational, so
  `make test-lib-hosts`, the host builds and `make check-cross` leave them
  out. The same Rune-only policy applies to `lib/language/cpp`, `lib/random`, `lib/test/property`, `lib/test/property/basis`, `lib/test/unit`, `lib/test/runner`, `lib/suffix`, `lib/protobuf`, `lib/pretty/repl`, `lib/encoding`, `lib/entities`, `lib/idna`, `lib/uri`, `lib/regex`, `lib/color`, `lib/geom2d`, `lib/geom3d`, `lib/math/float`,
  `lib/font`, `lib/draw`, `lib/viz`, `lib/calendar`, `lib/plot`, `lib/calendar/plot`, `lib/graphviz`, `lib/finance`,
  `lib/logic`, `lib/logic/sat`, `lib/rational`, `lib/bdd`, `lib/fd`, `lib/simplex`, `lib/graph`, `lib/graph/exact`, `lib/graph/sparse`, `lib/dot`, `lib/dot/graph`, `lib/dot/viz`, `lib/graphio`, `lib/graphio/viz`, `lib/math/realinf`, `lib/math/algebra`, `lib/math/data`, `lib/math/nt`, `lib/math/poly`, `lib/math/padic`, `lib/math/linalg`, `lib/math/nf`, `lib/math/csa`, `lib/math/curve`, `lib/math/modform`, `lib/math/lfun`, `lib/math/opt`, `lib/math/opt/io`, `lib/math/cpsat`, `lib/math/cpsat/io`, `lib/math/routing`, `lib/math/routing/io`, `lib/math/combopt`, `lib/math/combopt/io`, `lib/compat/pari`, `lib/compat/pari/plot`, `lib/compat/ortools`, `lib/compat/ortools/*`, `lib/tensor`, `lib/tensor/io`, `lib/tensor/image`, `lib/tensor/audio`, `lib/tensor/relation`, `lib/tensor/realinf`, `lib/sparse`, `lib/sparse/io`, `lib/sparse/plot`, `lib/autograd`, `lib/fft`, `lib/fft/autograd`, `lib/fft/plot`, `lib/nn`, `lib/nn/onnx`, `lib/nn/llm`, `lib/nn/whisper`, `lib/ml`, `lib/ml/io`, `lib/ml/relation`, `lib/ml/plot`, `lib/stats/core`, `lib/stats`, `lib/stats/relation`, `lib/stats/io`, `lib/stats/plot`, `lib/css`, `lib/html`, `lib/xml`, `lib/xlink`, `lib/xinclude`, `lib/xdm`, `lib/xpath`, `lib/xsd`, `lib/xquery`, `lib/xslt`, `lib/xproc`, `lib/yaml`, `lib/toml`, `lib/markdown`, `lib/markdown/frontmatter`, `lib/json/path`, `lib/jsonrpc`, `lib/lsp`, `lib/dap`, `lib/terminal`, `lib/asn1`, `lib/asn1/xer`, `lib/asn1/jer`, `lib/ini`, `lib/sexpr`, `lib/sgml`, `lib/compress`, `lib/archive`, `lib/zip`, `lib/arj`, `lib/lha`, `lib/7z`, `lib/tar`, `lib/crypto`, `lib/pki`, `lib/tls`, `lib/quic`, `lib/http`, `lib/zmtp`, `lib/jupyter`, `lib/xmldsig`, `lib/formula`, `lib/opc`, `lib/ooxml`, `lib/relaxng`, `lib/odf/package`, `lib/odf`, `lib/mathml`, `lib/mathml/draw`, `lib/mathml/eval`, `lib/rdf`, `lib/rdf/http`, `lib/rdf/sqlite`, `lib/sqlite`, `lib/csv`, `lib/relation`, `lib/cube`, `lib/icc`, `lib/exif`, `lib/image`, `lib/png`, `lib/jpeg`, `lib/tiff`, `lib/opentype`, `lib/svg`, `lib/svg/draw`, `lib/pdf`, `lib/pdf/draw`, `lib/pdf/xmp`, `lib/riff`, `lib/ogg`, `lib/midi`, `lib/midi/net`, `lib/audio`, `lib/wav`, `lib/flac`, `lib/binfmt/obj`, `lib/astro`, `lib/astro/io`, `lib/astro/ephem`, `lib/astro/healpix`, `lib/astro/plot`, `lib/astro/relation`, `lib/bio`, `lib/bio/io`, `lib/bio/plot`, `lib/bio/graph`, `lib/bio/relation`, `lib/chem`, `lib/chem/io`, `lib/chem/draw`, `lib/gis`, `lib/gis/io`, `lib/gis/sqlite`, `lib/gis/raster`, `lib/gis/viz`, `lib/gis/geoip`, `lib/gis/network`, `lib/gis/network/io`, `lib/nlp`, `lib/nlp/tokenizers`, `lib/nlp/morph`, `lib/nlp/speech`, `lib/nlp/draw`, `lib/nlp/relation`, `lib/mesh`, `lib/mesh/csg`, `lib/mesh/geom`, `lib/mesh/io`, `lib/mesh/draw`, `lib/units`, `lib/units/tensor`, `lib/units/realinf`, `lib/units/relation`, `lib/units/plot`, `lib/ffi/marshal`, `lib/ffi/runtime`, `lib/sdl`, `lib/ffi/win32/common`, `lib/ffi/win32/model`, `lib/ffi/win32/mock`, `lib/ffi/win32/sdldriver`, `lib/ffi/win32/native`, and their `RuneOnly` examples under
  `examples/{font,draw,calendar,plot,finance,logic,graph,dot,graphio,graphviz,realinf,math,tensor,sparse,fft,nn,ml,stats,html,yaml,toml,markdown,asn1,ini,sgml,idna,zip,arj,lha,7z,tar,ooxml,relaxng,odf,crypto,pki,tls,quic,http,mathml,rdf,midi,audio,flac,binfmt,sqlite,relation,cube,net,astro,bio,chem,gis,nlp,mesh,units}/` (along with `bin/rune-external sparseconf`, `tests/runner/sparseconf.sml`, `bin/rune-external fftconf`, `tests/runner/fftconf.sml`, `bin/rune-external nnconf`, `tests/runner/nnconf.sml`, `bin/rune-external mlconf`, `tests/runner/mlconf.sml`, `bin/rune-external statsconf`, `tests/runner/statsconf.sml`, `bin/rune-external nlpconf`, `tests/runner/nlpconf.sml`, `bin/rune-external meshconf`, `tests/runner/meshconf.sml`, `bin/rune-external unitsconf`, `tests/runner/unitsconf.sml`)
  (`docs/plans/lib/plot.md`, D9; `docs/plans/lib/calendar.md`, D9;
  `docs/plans/lib/finance.md`, D11; `docs/plans/lib/logic.md`, D11;
  `docs/plans/lib/realinf.md`, D13; `docs/plans/math/pari.md`, D14; `docs/plans/lib/tensor.md`, D11; `docs/plans/lib/sparse.md`, D1; `docs/plans/lib/fft.md`, D1/D2; `docs/plans/lib/nn.md`, D1; `docs/plans/lib/html.md`, D13;
  `docs/plans/lib/yaml.md`, D9;
  `docs/plans/lib/toml.md`, D9; `docs/plans/lib/markdown.md`, D9;
  `docs/plans/lib/asn1.md`, D9; `docs/plans/lib/ini.md`, D9;
  `docs/plans/lib/sgml.md`, D1; `docs/plans/lib/idna.md`, D2;
  `docs/plans/lib/zip.md`, D2; `docs/plans/lib/arj.md`, D2;
  `docs/plans/lib/lha.md`, D2; `docs/plans/lib/7zip.md`, D2;
  `docs/plans/lib/tar.md`, D2; `docs/plans/lib/ooxml.md`, D1;
  `docs/plans/lib/relaxng.md`, D5; `docs/plans/lib/odf.md`, D3;
  `docs/plans/lib/pki.md`, D3; `docs/plans/lib/tls.md`, D1;
  `docs/plans/lib/http.md`, D1; `docs/plans/lib/mathml.md`, D1;
  `docs/plans/lib/rdf.md`, D1; `docs/plans/lib/midi.md`, D1;
  `docs/plans/lib/audio.md`, D4; `docs/plans/lib/flac.md`, D4;
  `docs/plans/lib/relation.md`, D2/D12; `docs/plans/lib/cube.md`, D1/D12;
  `docs/plans/lib/binfmt.md`, D4 (and `docs/plans/performance/ir-and-optimization.md`,
  M12: the rest of `lib/binfmt` is one the compiler links); `docs/plans/lib/astro.md`, D10; `docs/plans/lib/bio.md`, D2; `docs/plans/lib/chem.md`, D3; `docs/plans/lib/gis.md`, D1; `docs/plans/lib/nlp.md`, D1/D2; `docs/plans/lib/mesh.md`, D1/D2; `docs/plans/lib/units.md`, D6): Rune alone
  builds and tests them (`make test-lib`), while `make test-lib-hosts`, the
  host builds, and `make check-cross` leave them out.
  The same Rune-only rule applies to `lib/language/prolog` and rprolog
  (`rprolog.build`, `src/rprolog`)
  (docs/plans/language/prolog.md, D17): Rune alone builds and tests them
  (`make test-lib`, `make test-rprolog`), and other SML host compilers are not
  tested (`tests/runner/libhosts.sml`, `make test-lib-hosts`, the host builds,
  and `make check-cross` leave them out).
  The same Rune-only rule applies to `lib/net`, `lib/net/addr`, and `lib/net/sim`
  (docs/plans/lib/net.md, D1 and Q1; `lib-refactor4.md`, D2): Rune alone builds
  and tests them (`make test-lib`), while `make test-lib-hosts`, the host builds,
  and `make check-cross` leave them out.
  The same Rune-only rule applies to the libraries of `lib/concurrent`
  (`lock`, `channel`, `task`, `sync`, `scope`, `actor`, `polyml` and `stm`)
  and their examples under `examples/concurrent/`, which are over `Fiber` and
  `Atomic`, structures that no host has: `make test-lib-hosts`, the host
  builds and `make check-cross` leave them out.
  The same Rune-only rule applies to `lib/language/scheme` and rscheme
  (`rscheme.build`, `src/rscheme`) (docs/plans/language/scheme.md, D17): Rune
  alone builds and tests them (`make test-rscheme`), while `make test-lib-hosts`,
  the host builds, and `make check-cross` leave them out (`lib/unicode` is one
  of the 17 mandatory compiler-portable libraries, so `CaseFold` additions stay
  host-portable).
  The same Rune-only rule applies to `lib/language/lisp` and rlisp
  (`rlisp.build`, `src/rlisp`) (docs/plans/language/lisp.md, D17): Rune alone
  builds and tests them (`make test-rlisp`), while `make test-lib-hosts`, the
  host builds, and `make check-cross` leave them out.
  The compiler library retains the compiler's existing documented host
  compatibility adaptations when its sources move under `lib/compiler`;
  this extraction exception does not authorize workarounds in other
  libraries. Keep compiler adaptations documented and covered by the
  compiler's cross-host/bootstrap checks.
* **The libraries of `lib/concurrent`** hold wherever a fiber's turn ends, and on
  several workers. What fibers share is guarded by a `Lock`, taken after
  `Lock.mask` and let go before any wait, or is one cell of `Atomic`; what is
  read without the lock on the way to it is a hint, and is read again under it;
  and a fiber waits through `Line.park`, `Line.parkUntil` or, where it has to
  know what it was given though an exception came, `Line.hold`. Nothing that may
  raise an exception runs under a lock: no function of the program, and no array
  of a size that it chooses. In a function that foreign code has called back a
  wait raises `Fail`, that for a lock too, and an operation has done nothing
  then and holds nothing (`tests/lib/concurrent/sync/called.sml`). A suite of
  theirs (`tests/lib/concurrent`) states what holds in every order:
  `concurrent/PART/NAME` runs it at the slices, engines, collections and
  backends of `tests/runner/concurrent.sml`, beside `lib/concurrent/...`,
  which runs it once, and `concurrent/examples/NAME` does so with a program of
  `examples/concurrent` that has a `NAME.expected`, as each is to have: what it
  prints no schedule changes. A lock, a second look or a mask that is added gets a row
  of `tests/concurrency/mutants.tsv` (the tier `library`), and an operation its
  limit in `tests/perf/operations/operations.tsv`.
* A `Law:` of lib/basis is Standard ML that runedoc elaborates and `make
  test-laws` runs at every structure that implements its signature, with its
  variables drawn by lib/test/property/basis, the arbitraries of the Basis
  Library's types on the engine lib/test/property (`docs/doc-comments.md`,
  *Laws*). Write
  a condition as Standard ML after "for" or "when", not in prose, or the law
  is run without it. `make test-laws` (the tag `test-laws`) is in the level
  campaign, and half of it in the milestone: every law
  holds, or `tests/basis/law-skips.txt` lists it, which runedoc marks on its
  page (docs/plans/quickcheck.md, D12). A law that a change breaks is
  restated, or the implementation fixed, with the owner; a law is listed only
  where neither can be done.
* A change to the documentation generator (`src/doc`) needs a test in
  `tests/doc` (`make test-doc`): an input and the expected `.ir`, `.md` and `.diag` next to it,
  reviewed line by line like any `.expected` file.
* `.expected` files are written by hand or reviewed line by line after
  `bin/rune-test run --accept 'lang/test/<name>'` (or
  `bin/rune-suite --update <filter>`); never accept generated output
  blindly.

## Conventions

* SML: one main `structure` (or `functor`) per file, no top-level `open`, 2-space indentation,
  `Error.error (span, msg)` for user errors and `Error.bug` for invariant
  violations. Error messages start lowercase and name the construct.
* C: C17 (`-std=c17`), with anything beyond C99 behind a test of
  `__STDC_VERSION__` so that `-std=c99` still builds the VMs (`runtime/vm.h`'s
  `Value` shows how); no platform-specific code, every primitive validates argument tags
  (`vm_fatal` on bytecode type errors), heap pointers never live in C locals
  across an allocation or a poll (see the GC discipline in `docs/architecture.md`).
* Commit messages: imperative, one line summary.
* Commits are authored by Ruud Koot <inbox@ruudkoot.nl>, also when an agent
  makes them; an agent commits as Claude <noreply@anthropic.com>, whose
  commits a cloud session can sign (git's `author.*` and `committer.*`
  settings, which the session-start hook sets). An agent ends the message
  with its `Co-Authored-By:` line and nothing else: no `Claude-Session:` or
  other link to the session.
