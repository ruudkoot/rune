# runtime/register as built

The virtual machine for the register bytecode, as it is: enough, with the
sources it names, to build it again. Every change to `runtime/register` keeps this
current (`AGENTS.md`). What is planned for it is
[docs/plans/jit.md](../../docs/plans/jit.md); what a program can count on is
[docs/runtime.md](../../docs/runtime.md); the instruction set is described
in [docs/bytecode.md](../../docs/bytecode.md) and `src/isa/regs.sml`.

## What it is made of

`bin/runevm` is `runtime/main.c`, `runtime/register/interp.c`, `runtime/register/isa_regs.c`,
`runtime/register/live.c` (what is live where, for tier 2 and for the collector),
`runtime/register/jit.c` and the compiler in `runtime/register/jit/` linked against
`build/librune.a`, the runtime `runevm-stack` is built from
(`Makefile`, `bin/runevm`): the heap and collector (`runtime/heap.c`),
frames, handlers, raising and traces (`runtime/runtime.c`), the loader
(`runtime/loader.c`), the primitives (`runtime/prims.c`), images (`runtime/image.c`) and
the system layer (`runtime/sys/sys_*.c`). The archive also holds the stack
bytecode's part (`runtime/stack/isa_stack.c`); `runtime/register/isa_regs.c` is linked before
it and takes its place: the fingerprint an `.rbc` and an image carry, the
check of a program, the disassembler. The Windows, 32-bit and PowerPC
builds (`bin/runevm.exe`, `bin/runevm32.exe`, `bin/runevm32`,
`bin/runevm-ppc64`) and the sanitiser builds are made from the same
sources with `runtime/stack/isa_stack.c` left out (`NEW_SRCS`, `WIN_NEW_SRCS`).

The generated files -- `runtime/register/regs.def`, `regops.h`, `reg_cases.h`,
`reg_labels.h`, `jit_emit.h`, `jit_cases.h` and `lib/compiler/backend/regcodes.sml`
-- are written by `runeisa`
from `src/isa/regs.sml` (`make isa`; `make check-isa` fails when they are
stale) and committed, so that the VM builds with a C compiler alone.

## Values, objects and the heap

As `runevm-stack`'s ([docs/runtime.md](../../docs/runtime.md)): a `Value` is
one 64-bit word (`runtime/value.h`), an immediate where its low bit is set
-- an int, a word, a char or a tag as 2n + 1, or a real in its encoding --
and a pointer where it is clear, so that a value is made in one register
and stored in one store; a real outside the encoding and an `Int64.int` or
`Word64.word` past 63 bits are boxes of 8 raw bytes; objects have an 8-byte
header and a payload in multiples of 8;
the collector is generational, a nursery that a minor collection copies
out of and an old space that a full one copies (`runtime/gc/`), and runs
only inside `vm_alloc`, with the value stack below `sp`, the globals, the
constants, each frame's closure and the built-in exceptions as its roots,
and for a minor collection the cards the barrier marked. There are no
stack maps: every slot is a word whose low bit tells an immediate from a
pointer. Of the stack, the registers of a frame that waits for a call
are roots as far as they are live there (`VMShared.frame_live`, which
`vm_loop` sets to `reg_frame_live` of `live.c`): the collector asks with
the frame's function and the pc its callee returns to, gets the
registers live at that instruction joined with what the innermost
handler of the function's installed at the call needs (one the callee
may raise into; none of the function's others, `inner_handlers` of
`live.c`), and writes unit into a dead register that holds a pointer, so
that the frame, running again with all its registers roots, has nothing
that points into the space left behind. The answer for a function is
made from its code when first asked for -- the pcs its calls return to
and for each a word of the first 64 registers (`Function.live_pc`,
`live_at`), and of a function of more the set of the others that are
live, which most of its calls have alike (`live_more`; an analysis of
its own, over blocks: `far_liveness`), the dead ones past the 64th made
unit before the frame is walked (`vm_frame_far`), so that the walk of
the frames of a deep recursion pays nothing for them -- and goes with
the program. The frame that runs keeps every register where the
interpreter runs it; where compiled code does, the code said which are
live at the call into C it made (`VM.top_live`, at every sync; the
driver forgets it when the code hands back), and the frame is taken as
one that waits -- since M6 of docs/plans/performance.md a frame's
registers are not filled with unit, and one not written yet may hold
what an earlier frame there left. That word is of the first 64
registers: the JIT's code keeps those past them until the frame waits,
and native code made ahead of time tells of them by the pc of its sync
(`vm_top_far`). The liveness is the one tier 2 writes its homes back by,
so an instruction's registers are its operands, as the tables say
(`reg_uses_defs`): one that read a register its operands do not name
would lose it at a collection. `-DRUNE_ROOTS_ALL` builds a VM with every
register a root, to measure against. The
stores into the heap are `SETENV`, the primitives `ref_set` and
`array_update` (in `runtime/prims.c`, and in the loop through `HEAP_STORE` of
`runtime/register/fastprim.h`) and a few more primitives; each is
`obj_set_field` (`runtime/value.h`), whose barrier (`gc_barrier`,
`runtime/vm.h`) marks the card of an old object's field given a pointer
into the nursery, and `ms_set_field` or `ms_set_element` in compiled
code. The collector's state is the program's (`GcState`, `GcRun`) and the
allocation state a worker's (`AllocState`, `runtime/vm.h`; docs/runtime.md, *The state, in three*): the
fast path bumps `alloc.used` against `alloc.size` -- in compiled code a
pointer in a register of its own against `VM.alloc_limit`, below.

**Suspensions** (docs/ir.md, *Suspensions*; docs/plans/language/haskell98.md,
D11): a lazy front end's suspension is a `K_THUNK`, a flat closure that
`thunk_make` makes of a fresh one in place (`fastprim.h`, and `emit.c` in
line), its state in the header's tag: unevaluated, or under evaluation
once its code has said `BLACKHOLE`, when `obj_scanned_fields` gives the
collector none of its fields -- the code read what it captured at its entry
(`Low.hoistEnv`), so that a suspension running lets go of them. `UPDATE`
makes it a `K_IND` of its value in place (`obj_become_ind`), whose first
field alone the collector follows and which it shortcuts. `FORCE` takes a
value that is no unevaluated suspension, an indirection's through it, and
jumps on; else `ENTER` enters the suspension as `CALL` enters a closure,
`RESULT` after it. What `ENTER` finds that is neither unevaluated nor a
selector no fiber holds (`obj_is_unentered`, `obj_is_free_selector`) is for
`vm_enter_slow` to tell (`runtime/fiber.c`; docs/runtime.md, *Fibers*): a
loop, raised as `RAISE` raises; a suspension that another fiber evaluates,
which is waited for, another fiber running meanwhile (`PRIM_SWITCHED`, as
after a primitive that switches); a value by now, on the stack for the
`RESULT`; or one to run after all. A frame that runs a suspension's code reads its closure
(`Function.reads_closure`: `BLACKHOLE` and `UPDATE` as `ENV` and `SELF`),
which it updates; `CALL` stops a `K_THUNK`, where the interpreter and tier
1 test the kind, and tier 2 does not where the section says the register
holds a pointer. Both ask one word first, `VM.view.thunks`, which is 0 while
neither says anything more than its store: once the program has spawned a
fiber (`THUNKS_OWNED`), `BLACKHOLE` names the running fiber in the
suspension and `UPDATE` looks whether anyone waits for it, and while the
low-pause collector's cycle marks (`THUNKS_MARKING`) `BLACKHOLE` shades the
fields it lets go and `UPDATE` stores through the barrier (`vm_blackhole`,
`vm_update`). Compiled code does the first two out of line (`SLOW_OWNED`)
and the rest in C (`SLOW_THUNK`). In the loop of several workers `ENTER` claims
the suspension once all is done that may have it begin again (`CLAIM`,
`many_loop.c`), and `vm_enter_slow` may also say that it is to begin again
(`ENTER_AGAIN`), and both instructions of its code make the VM exact, since they
may wait for a lock (docs/runtime.md, *What the workers share*). Compiled `ENTER` compares the first four bytes
of the header with an unevaluated suspension's, once
(`ms_unless_unentered`); a selector no fiber holds goes on out of line, and
for everything else the code leaves for the interpreter at the start of the
instruction (`SLOW_ENTER`), whose `ENTER` calls `vm_enter_slow`; the driver
is told `RUN_STAY`, so that it does not enter the code there again.

## Frames, registers and the stack

A frame lives in the value stack (docs/plans/native-frames.md, M4): its
registers from its base, and below them a header of three words its
caller writes (`isa_regs.c`, `regvm.h`) -- the *info word*, an immediate
of the caller's function and the pc of the `RESULT` the call returns to;
the closure the frame runs in, where it was called through one, else
`unit` or what the slot held; and the *return word*, where compiled
code's `RET` goes, an odd number and so an immediate to the collector: the
interpreter's return stub (`VMShared.ret_word`; 1 before the JIT's region
exists) or the landing of a call in the caller's compiled code. The
interpreter and the runtime write all three; compiled code writes the
return word, and the closure for a call through one or to a function that
reads its closure (`Function.reads_closure`: `ENV`, `SELF`), whose closure
is then `unit`. A frame's caller's registers end where its header
begins (a frame `vm_frame_push` makes above values of its own, the
debugger's `<debug>`, keeps its caller's base in a fourth word below), the
top level's frame says it has no caller -- and stays when the program
ends, its `RET` leaving the value above the header, for what walks the
frames after the end (the census's last collection) -- and the frame's
size is its registers and three. `VM.fp` is the running frame's base,
which names it (an id that grows with the depth), and `VM.func` its
function: the loop keeps both, compiled code tells them at a sync. The
handlers `{pc, func, sp, fp, native}` are an array of their own, `fp` the
handler's frame's base. The stack and the handlers grow by doubling
(`realloc`), which moves the value stack. The rest of the runtime reads
frames through the walk this instruction set gives (`vm.h`, *The frames,
as the runtime reads them*): the running frame from the VM, and each
frame's caller from its header -- the info word where the return word
is the interpreter's, else the landing's code object, which says the
caller's function and pc for each of its landings (`jit_landing_info`:
the code by address among the region's code objects, the landing by its
offset, the return words asked last kept by the worker that asked, one a
slot of 4096 by a hash
of the word -- `JIT_SEEN_BITS`, `jit.h`: with 256 the code's layout
decided which of a program's landings shared a slot, and so what a
collection of a deep stack cost -- with how far below the frame the
caller's base is; code that dies forgets them, the slots written since
the last time emptied).
The walks of the collections and of the barrier (`vm_frames_from`,
`reg_barrier_pass`) step down without a call: a return word one of the
two they met last, as a deep recursion's frames are, or one the cache
holds, is read in line. A full collection's walk, as a minor one's, goes
down to the lowest frame that has run since the last collection, and takes
the roots of the frames below from the stack's summary that the walks keep
(`gc/copy.c`; docs/runtime.md, *The roots*). Of a header the collector scans
the closure alone, made `unit` where the frame's function does not read
one, so that it keeps nothing alive, and makes `unit` the info word of a
frame compiled code called, which does not write it, where the slot
holds a pointer from before (`FrameRef.stale_slot`, `GC_BELOW_FRAME` in
`gc/gc.h`); an image keeps the layout of every engine, without the
headers, which the writer leaves out and the reader makes
(`vm_frames_install`), so that images cross between the engines of this
instruction set and its builds before M4.

A function's registers are its slots on the value stack from its frame's
base, `nlocals` of them (the function table; the last is the scratch
register the compiler uses for a value nothing reads). The loop's calls
make them `unit`, compiled code's take them as the stack's *clean part*
has them (below), and a register no longer used still holds a value,
which the collector sees. Above the registers a frame pushes only the arguments of
a primitive, the value a call returns and the exception a raise leaves
for `CATCH`: the checker works out how deep that goes for each function
(`maxstack`: the arity of its widest `PRIM` or `PRIMPUSH`, or 1), a call
makes room for `nlocals + maxstack` (`ROOM`), and a push does not check.
It holds each function to that shape too (docs/bytecode.md, *What is
checked*): a `RESULT` where a call or a `PRIMPUSH` leaves a value and nowhere
else, a `CATCH` where a handler begins and nowhere else, and as many handlers
installed on every way to an instruction, none where the function is left
(`handlers_walk`, a walk for the functions that install one alone).
`make_room` does the same for the frames of an image or of `vm_start`.

**The stack's clean part** (docs/plans/performance.md, M6; `VM.stack_clean`):
the slots from the stack pointer up to it hold `unit`, or a value
written since the last collection -- never what a collection left behind
-- so a frame compiled code makes there needs no `unit` in its
registers, every one being a root as it is. Compiled code's room checks
claim from it, comparing an address with its end's less `ROOM_SLACK`
values (`VM.stack_room`, `vm_room`; in a program of native code
`NATIVE_SLACK`, since its functions want 72 values past their frame): a
known call whose frame, header and room want no more compares its own
frame's base, `r14`, and others that base plus the rest
(native-frames.md, M4). Their slow path claims more (`vm_claim_stack`:
the stack grown, the slots made `unit`, `CLEAN_AHEAD` past what is
wanted, and the slack past the compared address at least). Where the
stack ends before the slack does, which the check would find at every
call made there, it is grown once more, unless that brings it near its
limit (`vm_stack_ahead`): a fiber's stack of 64 values is 128 long after
its first call in compiled code. Every collection makes the slots above
the stack pointer `unit` and keeps claimed no more than `CLEAN_AHEAD` of
them (`vm_clean_stack`), and an image's stack is clean to its pointer. The
clean part is the calls' poll too: the user's interrupt and the
debugger's make `VM.stack_room` 0 (`sys_interrupt_catch`,
`vm_poll_soon`), so that the next room check goes to its slow path,
which claims and then looks at `VM.interrupt`. The user's makes
`VM.alloc_limit` 0 too, for the code made ahead of time (*Native code made
ahead of time*, Polls); in the JIT's an allocation then goes to C, which
makes the limit again once the interrupt is taken or the mask holds it
(`jit_h_alloc`).

Calls: `CALL f x` and `CALLK f n a...` push a frame whose header begins
at the caller's stack pointer, make the callee's registers above it (the
argument, or the `n` arguments, then `unit`) and enter its code;
`TAILCALL` and `TAILCALLK` replace the frame, its header's caller and
return kept and its closure the callee's, the arguments copied above the
frame first and moved down. `RET s` pops the frame as its header says --
into the interpreter's caller at the pc its info word gives, or, where
the return word is a landing of compiled code, handing the VM to the
driver with the value (`VM.ret_value`), which enters the landing --
lowers the stack's watermark, below which a minor collection does not
scan, to the frame that runs again, and, since the caller goes on at a
`RESULT d`, writes the value into the caller's register `d` and passes
over the `RESULT` (one instruction fewer per call in `--count`); where the
instruction at `ret_pc` is not a `RESULT` -- a program resumed from an
image stops at one with its value on the stack -- the value is pushed and
`RESULT` takes it. `RETN n s...` is a `RET` of its first register that
first writes the others into the VM's return area (`VM.rets`, places 1
to `n-1`), which the caller's `RESULTX d i` after its `RESULT` read, each
an instruction of its own, counted, in the loop and in compiled code
(where the area is `OFF(rets)` from the VM's register: a store and a
load). The area is the collector's roots, `unit` at the start and after
an image is loaded (docs/bytecode.md, *Calls*; mid-proposals M6). A
raise (`vm_raise`) resets the frame, the stack and
the handlers to the innermost handler's, pushes the exception and enters
the handler's code, which begins with `CATCH d`.

Calls through a closure test its parameters (D15 C; [docs/bytecode.md](../../docs/bytecode.md),
*Calls through a closure*): `CALL` enters a closure whose field 0 is a
function, a closure of one, testing nothing else (item 24, option 1: a
closure of k >= 2 parameters holds `CLOSURE_NARY(f)`, `-2 - f`, there, and a
partial application -1, both negative, which the check of the index finds),
`CALLN f n a...` one whose contag is `n` (`CLOSUREN` makes them), its
function `CLOSURE_NARY` of its field 0 again, and any
other -- a closure of another number of parameters, a partial application
(field 0 the int -1) -- goes to the general path, `reg_apply`
(`isa_regs.c`), with the closure and the arguments pushed above the
registers (`APPLY`, `reg_words.h`; each frame's `maxstack` has room for
them): a partial application made, which the `RESULT` after takes, or in a
tail call returned through `<apply return>`; a closure of fewer parameters
entered through `<apply K R>`, which calls it with its first and what it
gives with the rest; a partial application's held values put before the
arguments and the call made again. `vm_isa_after_load` adds `<apply return>`
and the `<apply K R>` a program needs (the most parameters a `CLOSUREN`
gives, the most arguments a `CALLN` gives: `Program.apply_amax`,
`apply_nmax`, found by the check of the code) and has not: a program of
`rune --native` comes with them, and with `<fiber start>`, which have native
code then (`VmFuncs`, [docs/ir.md](../../docs/ir.md), *The native back end*). `RUNE_APPLY_STATS=1`
prints the general path's uses at exit, and the compiled code's
(*Tier 1*); `=2` the uses by site too.

## The loop

`runtime/register/reg_words.h` and `loop_words.h` define the words the bodies of
`src/isa/regs.sml` are written in, and `runtime/register/reg_loop.h` is the loop. It
is included three times: as `loop_fast`, as `loop_traced` (`--trace`), both in
`interp.c`, and in `slice_loop.c` as `loop_sliced`, which asks at each poll
whether the fiber's slice is over (`--slice=N`; `SLICED`, `SLICE_OVER`), so that
the first has nothing of it. A fourth is the debugger's, with words of its own
(`debug_loop.c`). The loop keeps in its own variables the
program's code, the pc (already past the instruction being run), the
count of instructions, the frame's registers (`base`) and the stack
pointer (`sp`), and in the VM, exact throughout, the frame's base and
function (`VM.fp`, `VM.func`):

* `R(x)` is register `x`; `LIST(i)` the `i`-th register of the
  instruction's list; `PUSH`, `POP` push and pop above the registers,
  unchecked;
* `SYNC()` writes `sp`, the pc and the count to the VM, before anything
  that reads them there: the collector (every allocation), a raise, a
  primitive, `vm_push_handler`, a fatal error; `RELOAD()` reads back the
  code, the pc, `base` and `sp` after anything that may have
  changed them or moved the stack; `ROOM(top, fn)` makes room for a frame
  of `fn` at `top`, and reloads `base` and `sp` if the stack moved;
  `HEADER(top, pc, closure)` writes the header of a frame whose registers
  begin at `top`, and `CLOSURE()` is the running frame's closure in its
  own;
* `ENTER(slot, fn)` makes `slot` the registers and enters `fn`'s code;
  `FATAL(...)` is a fatal error at this instruction; `EXPECT(v, kind,
  what)` the object `v` points to, of that kind, or a fatal error; `NEXT`
  goes on to the next instruction.

Each case (`reg_cases.h`, generated) reads its own operands -- the fixed
ones, and for a list where it begins and how long it is (a count operand,
or the arity of the primitive named) -- moves the pc past the instruction,
counts it, does its body and goes on. Under gcc and clang the cases are
labels and `NEXT` a computed goto through the table of `reg_labels.h`;
elsewhere, and with `-DRUNE_SWITCH`, a `switch`.

`PRIM p d a...` first asks `prim_fast` (`runtime/register/fastprim.h`) to do the
primitive from the registers: the common case of the primitives compiled
code does in line -- the arithmetic and comparisons of ints, words, reals and
chars (an int's arithmetic modulo its bits and its bit operations, Haskell's
`Int`, among them), `=` on values not in the heap, `!` and `:=`, the length and elements
of strings, vectors and arrays. It gives the result `runtime/prims.c` gives or
declines (an overflow, a divisor of zero or of `~1`, an index out of
bounds, an argument of the wrong kind), and then the arguments are pushed,
the VM made exact, the primitive called and its result popped, or its
raise taken. Either way a `PRIM` counts one.

## The driver and the JIT's view of a program

`vm_loop` is a driver (`runtime/register/jit.h`): it runs whatever frame is on top
at that frame's tier -- the interpreter's, or the native code the JIT
made -- and no engine calls another. The interpreter hands the VM back
to the driver, exact, when the function it is about to enter has a
native entry (`HANDOVER` in `CALL`, `CALLK`, `TAILCALL` and `TAILCALLK`)
and when a `RET` lands in a frame whose function has code, which goes on
at the place a run begins after its call (`RESUME_NATIVE`); native code
hands it back when it must run an interpreted frame or returns into one. So the machine stack is one C
frame deep whatever the program does, plus the call into C in progress:
`make test-register-jit` runs a recursion 200,000 deep under a machine stack
of 1 MB with every function handed to the JIT. That is what lets the
frames of one fiber be put aside for another's (docs/runtime.md, *Fibers*)
and rebuilt (deoptimisation).

**A switch of fibers** is a `PRIMPUSH` whose primitive answers
`PRIM_SWITCHED`, the VM then being another fiber's, at the `RESULT` of the
primitive that one waited in or at the first instruction of `<fiber
start>`. The interpreter takes its state from the VM again and goes on
there, or hands the VM to the driver where that fiber left compiled code or
its function has code that may be entered (`FIBER_GOES_ON`, whose work,
`reg_goes_on`, is a function out of the loops' way: in the loops it cost an
interpreted program that has no fibers up to half a per cent of its
instructions, by what the C compiler then made of the rest). Native code makes the switch of `fiber_yield` and of
`fiber_wait_park` itself (`switch_to_next`, `emit.c`), one sequence for both:
its homes written back, the fields of `FIBER_RUNNING` moved out of the `VM`
and the next fiber's into it, the queue changed, and a jump to the landing of
the `RESULT` at which that fiber left (`Fiber.at`), the count and the
allocation pointer staying in their registers. That is some 95 instructions,
a third of what the way through the driver takes. It leaves to the primitive
in C (`jit_h_primpush`), having changed nothing, whatever has more to do: a
wait that was given its value before the park, or is not the fiber's present
one, a park with no other fiber ready, two rounding modes, an interrupt or a
limit that waits, and a fiber that a minor collection took off the list of
those that ran (a yield with no other ready is done where it stands). And
where the next fiber left in the interpreter (`Fiber.at` is NULL), or its
code died while it waited (`jit_invalidate` makes it NULL), the VM goes to
the driver (`ms_handback_rax`), which enters that fiber's code as it enters
any frame's. A primitive that has to wait for something outside the program
answers the same way, and its second call, once that is over, is the
scheduler's (`comes_back`, `runtime/fiber.c`) and no loop's: what goes on is
its `RESULT`, as after any switch. The switch in line leaves to C such a
fiber's turn (`Fiber.again`, read with the limit that waits), and every 61st
switch, at which the scheduler looks at what is over outside. Liveness has the instruction after a primitive that switches as
a return point (`waits_after`, `live.c`), so that a collection takes of the
topmost frame of a fiber that waits what it takes of the frames below it.

The JIT's view of the program (`JitProgram`, made by `jit_program` when
the driver first sees a program and again when it becomes another,
`Runtime.restore`, or grows, `Runtime.link`) is a code object per function: its entry, NULL while
it is interpreted; its tier; the counters tier 0 keeps for the tiering
policy; and its code's table of pc to address. An entry is published
last, with one store. `--jit=off` runs the interpreter alone, `--jit=all`
gives every function an entry at load, `--jit=baseline` compiles a
function at tier 1 when its counters say so, `--jit=opt` (the default
since M10) at tier 2 (M9);
`--jit-stats` prints at exit what the JIT did. What the workers of a VM
run in common is the VM's (`VMShared.jit_program`): the code region, the
tables, the counts of what was compiled. What a run writes as it goes is
the worker's own (`VM.jit_own`, `JitOwn` in `vm.h`), so that two workers
write no word of each other's: the address its next entry into native code
goes to, its cache of the return words it asked for, and its counts --
hand-overs, exits, the raises and the rest that `--jit-stats` adds up over
the workers. So several VMs of a process compile each by
itself (docs/runtime.md, *The process's state*). It outlives the end of the
run, which may come from inside compiled code: `vm_exit` and `vm_stop`
(`runtime/runtime.c`) print the statistics (`vm_isa_report`) and end the
process, or tell the VM's host, whose thread that joins the VM's gives the
code back (`vm_isa_release`).

**Tiering (M6).** Tier 0 counts, per function, its calls (in
`HANDOVER`, at every call) and its work -- the iterations of its loops
(in `BACKWARD`, at every `JUMP` back), and its calls again (in
`HANDOVER`, whose frame on top is the function called) -- and compiles
the function at the threshold (`--jit-calls=N`, `--jit-work=N`; the
defaults are the sweep's, docs/plans/jit.md M6). The work counts for a
function called once that runs long in a loop: a driver loop, or the
compiler's passes; its code is entered at the loop's head. (This said
before that the work counted the calls a function makes, for the caller,
as the code's comment meant; counting the caller's work so was measured
in native-frames.md, *M8*: more functions compiled, 0.6% more
instructions on the bootstrap and 0.2% on HOL's kernel work, and the
code kept as it is.) The counters are instruction-based, so
which functions are compiled, and when, is the same on every run of a
program, and `--count` is the same in every mode. The interpreter goes
on in a function's code wherever a run of instructions begins: the
table of pc to address (`jit_osr`) has an entry for every target of the
compiler's scan -- a jump's target, a loop's head, a handler, the
instruction after a call, the `RESULT` after a `PRIMPUSH` -- and since a
run's count is added where the run begins, entering there is exact.
So a loop that got hot is entered at its head with the frame as it is
(`BACKWARD`), a frame pushed before its function was compiled goes on
in the code when its callee returns (`RESUME_NATIVE` in `RET`), a
handler pushed by the interpreter runs its code when raised into
(`RESUME_NATIVE` in `RAISED`), and the driver enters the code of any
frame it is handed at such a place -- the top level's at its first
instruction, an image's at its resume point. Tier 1 has no OSR exit:
its frame is the interpreter's, so there is nothing to
reconstruct; leaving code for the interpreter is handing the VM back.
Tier 2, which keeps values in machine registers, has one
(*Deoptimisation*, below).

**Invalidation.** `jit_invalidate` marks what dies, the function and
every one whose code jumps straight into code that does (`dies`), then walks
the stacks once, however many die: a frame whose return word is a landing
in code that dies is given the interpreter's, and its info word the
caller's function and pc from the code's landings
(`reg_frames_to_interpreter`), and every `Handler.native` in such code
becomes NULL, so that a return or a raise into it goes to the interpreter,
which goes on from that pc or the handler's; and last it resets the
functions' entries and counters and frees their tables (`code_dies`). That
is the whole of it, because the frames are the VM's (D4) and because no
native code is on the machine stack while the interpreter runs (the
driver's protocol): invalidation is only ever called from tier 0. The
code's bytes stay in the region (dead bytes, counted by `--jit-stats`;
reclaiming them is a later concern).

**Every stack.** The stacks that are walked are all there are,
the workers' and those of the fibers that wait (`reg_stacks_each`, over
`VMShared.fibers`; docs/runtime.md, *The state, in three*), since an address
of the region may lie in any of them: so for an invalidation, for the
region's return stub and barrier when the region is made or the program
becomes another (`jit_stubs_everywhere`), and for the debugger and an image,
which send every frame to the interpreter (`vm_frames_to_interpreter`). No
other worker runs meanwhile. A program that spawns no fiber has one stack. The
stack of a fiber that waits is walked in the VM's place, its context the
VM's while it is (`fiber_walk_in`, `runtime/gc/fibers.c`), as the
collector walks it. What a walk costs is
its frames and handlers, live or not, so `--jit-stats` says how many stacks,
frames and handlers the invalidations walked.

**A program that grows.** `Runtime.link` appends a unit's functions to the
program (`runtime/loader.c`, `load_unit_mem`; docs/units.md), which the
JIT's tables, indexed by function, are too short for. The primitive is a
`PRIMPUSH` that says `PRIM_NEW_WORLD` once its result is pushed, which the
loop and compiled code answer as they do for `Runtime.restore`: the VM is
handed to the driver, which asks `jit_program` for the view again. Where
the program is the same one grown (`VMShared.prog_epoch`, a new number for each
program read, the same while units are loaded), `jit_grow` extends the
code objects, the fills, the table of calls and the names and keeps all
the code: compiled code never holds the address of a table that grows --
a call loads the table of calls from the VM (`VM.view.jit_calls`, a copy of
`VMShared.jit_calls`), and
`fill_unit_dynamic` the fills' from the JitProgram, `closure_function`
the number of functions from the VM -- and the primitives' helpers (`jit_h_prim`,
`jit_h_primpush`) are given where their operands are in the code, which a
load may move. A unit that brings the program's first suspensions, or its
first of lazy ML, takes the code there is with it, since a raise and a
`FORCE` are compiled by the `Program`'s `suspends` and `reruns`
(`fibers/linked`). Where it became another, `jit_make` invalidates every
function that has code and makes the view again. `--jit-stress=N` invalidates the
callee's code at every Nth call into compiled code, so that
the oracle `jit` of `tests/runner/oracles.sml` holds every program to the interpreter's output
and counts while functions are compiled, entered mid-way, invalidated
and compiled again. The calls counted are the interpreter's and those that
compiled code makes through the table of calls, which under the stress keeps
the interpreter's stub for a function that has code (`jit_h_enter_interp`
counts it and goes on in the code): a call to itself, and one that jumps
straight into its callee, are not. Until the concurrent runtime's M6 only the
interpreter's were counted, and a program whose functions are all compiled
at their first call, as the oracle's are, makes none: nothing was
invalidated in most runs. The job `jit/@stress` wants invalidations, and frames
and handlers walked for them.
`--jit-check` asks the system layer for memory for code as the JIT does
(`sys_code_twice`, or where that is refused, which it says and why,
`sys_code_alloc` and `sys_code_protect`; `runtime/sys/sys.h`), writes a few
bytes of this machine's code into it and runs them. A VM built with `RUNE_JIT=0` has the interpreter
alone and refuses `--jit`.

`jit_run` enters native code through the enter stub (*Tier 1*). Under
`--jit=all` every function is compiled when the program is first seen
(since M5; M4 compiled the leaves); a call from interpreted code into
compiled code, a return out of it and a raise into a handler of the other
tier (`RAISED` in the loop's words) each cross the driver once, which is
the cost of the protocol, measured in M3 with stubs for entries.
`--jit-only=LO-HI`, `odd` or `even` gives code to those functions alone:
for finding a function whose code is wrong by halving, and for the run of
the oracle `jit` of `tests/runner/oracles.sml` in which every other function is compiled, so
that calls, returns and raises cross between the tiers both ways.
`--trace` runs the interpreter alone. `RUNEVM_JIT` in the environment
names the mode where no `--jit=` does, for the runners that start a VM
they cannot give options.

## Tier 1: the baseline compiler

`runtime/register/jit/` compiles a function of the register bytecode to x86-64
machine code (docs/plans/jit.md, D3 and M4): one instruction at a time,
in the order of the bytecode, each doing what its case in the loop does,
in the same frame, with every value in its slot.

* **`x64.h`, `x64.c`**: the encoder. A buffer of bytes, labels bound and
  patched (a rel32 to a label, or a table entry relative to a table's
  start), and the instructions the macro-assembler is written in: moves,
  8-byte copies through an xmm register, arithmetic, SSE2 on doubles,
  branches, calls. Nothing here knows a Value or a VM. Where the
  machine has a shorter form for what is asked, the encoder gives it:
  a move of an immediate that 32 bits hold is the move to the low half,
  a test of bits the low byte has is a test of that byte (a tag's test
  is two to four bytes, not seven), a multiplication by a small
  constant has it in a byte. Allocation failure stops emission and label
  patching; each successful reallocation immediately replaces its owned
  pointer, so cleanup is safe if the next allocation fails. The
  `x64-allocation-failures` check moves every reallocated buffer and fails
  each allocation in turn.
* **`masm.h`, `masm.c`**: the macro-assembler, and the conventions the
  code keeps. `r13` is the VM (`r12` would make every memory operand
  based on it a byte longer), `r14` the frame's registers (the stack plus
  8 times the base), `r15` the count of instructions; register k is the
  8 bytes at `[r14 + 8 k]`, and the frame's header the three words below
  (`[r14 - 8]` the return word, `[r14 - 16]` the closure, which `ENV`,
  `SELF` and a tail call read and write, `[r14 - 24]` the info word).
  `rbp` is the allocation pointer since native-frames.md's M8 (M4 freed
  it; performance M6 kept the frame's record in it).
  The stack itself has no register: what moves between frames reads it
  from the VM. The pinned register names a worker's `VM` (docs/runtime.md,
  *The state, in three*), which holds the running fiber's fields that the
  code reads and copies of what it reads of the program's (`VM.view`), so
  that each is one load; `SHARED_OFF` is the offset of a field reached by a
  second one. The fields that the code names most are the
  VM's first 128 bytes (`vm.h`), where an offset is one byte of an
  instruction and not four. The
  machine stack holds only the call into C in progress, aligned by the
  enter stub; the code never pushes. `SYNC` writes the stack pointer (the
  frame's base plus its registers, plus what a primitive's arguments
  push), the pc after the instruction, the count and the frame's base
  and function to the VM before any call into C -- the code keeps the
  frame in `r14` alone, a call and a return touching no `VM.fp` (M6), so
  the base is made from it there (`ms_store_fp`: `r14` less the stack,
  over 8), as on the way into the interpreter and in the stubs;
  `RELOAD` takes the stack, the frame and its registers back
  after one, since a call may move the stack and a raise the frame. A
  call into C takes the System V or the Windows convention (`ms_call`;
  the VM is argument 0). The allocation fast path is `vm_alloc`'s in
  line (native-frames.md, M8): the allocation pointer, `alloc.from` plus
  `alloc.used`, is in `rbp` (`x21`), and an object is `mov rax, rbp; add
  rbp, size; cmp rbp, [vm.alloc_limit]; ja slow`, the count of objects
  and the header -- `VM.alloc_limit` the end of `alloc`'s room, which C
  makes again wherever it changes (`vm_alloc_limit`; `--gc-verify` checks
  it), and 0 under `--gc-stress`, so that every allocation goes to C, which
  stresses as the loop does, and while the user's interrupt waits. The bytes are counted from the pointer's
  progress: `SYNC` writes `alloc.used` back and adds what the pointer moved
  since to `bytes_allocated`, and `RELOAD` takes the pointer again, as do
  the stubs that leave for the interpreter and the enter stub; the slow
  path takes its bump back first. A store into an object that exists (`ref_set`,
  `array_update`, `SETENV`) is `ms_set_field`, or `ms_set_element` for an
  array's element, the store and the barrier in one operation, which sees
  the object, the field and the value as C's `gc_barrier` does (the array
  kept beside its element's address, since a barrier finds what it marks
  from the object), and emits the store, then the barrier: where the value
  stored is a pointer into alloc's room and the object is not in it, and
  there is a nursery, the card of the field in the object's chunk, the
  card's block and the chunk's summary are marked, the tables at the
  offsets the chunk's header holds (a huge chunk's follow its object,
  `runtime/gc/gc.h`; R_S2, R_S3 and R_S6 clobbered); a fill of a
  fresh object is `ms_store_field` alone. A field that fibers share
  (`Atomic`'s cells and arrays: `atomic_set`, `atomic_swap` and the others)
  is read by the plain load, and written by `ms_exchange_field`,
  `ms_swap_field` or `ms_add_field`, one locked instruction that comes
  last, after the barrier: the slow path, which does the primitive again
  in C, is left for before it alone, and a swap's flags are the bool's
  that a branch is fused onto. A kind is tested by `kind_is`: the
  header's first byte compared whole, as `obj_kind` reads it in C. The arrays of bytes and
  of reals are in line as strings and arrays are (`bytes_length`,
  `bytes_sub`, `bytes_update`, `reals_length`, `reals_sub`,
  `reals_update`): an element of an array of reals is loaded into a
  home and stored from one as the double it is, no word between. An
  int as a real and a real as an int are in line too (`int_to_real`,
  `real_abs`, `real_trunc`, `real_floor`, `real_ceil`): one conversion,
  with the primitive for what an int does not hold and for a NaN. A
  suspension of a fresh closure (`thunk_make`, a lazy front end's) is in
  line: of one that captures, the closure's kind rewritten, the
  bits beside it kept (`ms_set_kind`), as the loop has it; of one that
  captures nothing, which may be a constant the program shares, a
  suspension of one field made beside it, its function's (an allocation
  in line, `FILL_SUSP`), as the primitive makes it. A selector's mark
  (`thunk_selector`, D17's C) is in line too, in the loop and at both
  tiers: the suspension's kind, state, length and first field tested, and
  the state's low byte written (`ms_set_selector`), as BLACKHOLE writes
  it; an `i` that is no int is the primitive's, and where tier 2's homes
  vouch for an int it has no slow path at all. `FORCE` of a selector, in
  a program that does not rerun, calls the select stub of the region
  from its slow path (`ms_emit_select`), which takes the selector's step
  in code -- the selector as it is where its tuple is not evaluated, the
  field where it is -- and calls `vm_selected` only for a chain of
  selectors, keeping every home C clobbers itself, so that each FORCE's
  slow path is a call; a program that reruns calls it synced. The
  primitives that are a function of the C library on reals and nothing
  else (`real_exp`, `real_ln`, `real_sin`, `real_cos`, `real_tan`,
  `real_atan`, `real_sinh`, `real_cosh`, `real_tanh`, `real_atan2`,
  `real_pow`: `jit_libm_of`) are that function called by the code
  itself, the double in `xmm0` (and `xmm1`) and back in `xmm0`, with no
  sync and no reload: the homes C would clobber that are live at the
  instruction's start or after it wait in the VM's cells as they are
  and are loaded again (`ms_call_pure`) -- the result's own too where the
  instruction reads it, for the primitive's C, which a result that is no
  immediate goes to, reads it again. Slow paths (a fatal
  error, an allocation the fast path could not make) are emitted after
  the function's code. A fatal error -- the check of something the
  bytecode should guarantee, which a typed program never fails -- is
  ten bytes there: the number of a record of what its message says in
  `rax`, and a jump to the stub of fatal errors at the region's start
  (`ms_emit_fatal`), which tells `jit_h_fatal_at`. The message and the
  trace read the pc, which the record has, and the frames, which are
  exact; nothing is written back (each was a sync and a call of its
  own, a fifth of the compiler's code). The stubs: `enter(vm, at)` saves the callee-saved
  registers, loads the VM's into the code's and jumps to `at`; `leave`
  restores them and returns what `rax` says. An emitter that names a
  register the frame has not, or a field the object just allocated has
  not, is a mistake of the VM's own, and the macro-assembler says so and
  stops, on every machine: the code it would have made faults only where
  the stray access leaves what is mapped (the first such mistake, a
  closure filled with one capture too many, read a register 1,553 slots
  up and ran on Linux, and crashed on Windows).
* **`compile.h`, `compile.c`**: the compiler. A scan of the function finds
  where instructions begin, which are targets of jumps (and of a
  `SWITCH`'s table, whose `JUMP`s are data, never run) and which end a
  run; every instruction is compiled (since M5; a `RESULT` after a call
  is a phantom, which the callee's `RET` does, and the instruction after
  it a target). Then each instruction's emitter, with a run's length
  added to the count where the run begins (docs/native.md, *Counting*) --
  a run ends where control goes elsewhere or comes from elsewhere, not
  where it may leave (a raise: M6 of docs/plans/performance.md, counting
  per extended block), so a sync in its middle gives the VM the count
  less the rest of the run (`Masm.ahead`), and a raise into a handler's
  code takes the count back from the VM. At tier 2 a run that ends in a
  branch leaves its count to the two places the branch leads to, where
  nothing else leads to either: each adds it with its own run's, one
  addition for two (`leaves_count`), and a sync before the branch gives
  the VM the count and what is owed --
  the slow paths that something jumps to, and the code copied into the
  region, 64 MB of memory for code (*The region*, below). At
  its start (`jit_region_init`) are the enter and leave stubs, the stub
  of fatal errors, the return trampoline, the stub of a call into the
  interpreter, the return barrier's stub (`ms_emit_barrier`: where the
  `RET` of the frame at the stack's watermark goes; native-frames.md,
  M5) and a trampoline for every call into C the code makes
  -- every primitive and every helper -- where a function anywhere in
  the region reaches them by a direct jump or call (`ms_call`,
  `ms_handback`; `placed` in the masm says the code knows where it will
  run). A code object's entry is
  written last. The helpers native code calls: `jit_h_prim` (the
  primitive from the registers, `fastprim.h`'s way, or pushed and
  called), `jit_h_alloc`, `jit_h_return` (a `RET` into a caller that is
  not compiled code, and the top level's, through the return trampoline
  `VMShared.ret_tramp`, answering what the driver is to do next),
  `jit_h_enter_interp` (a call into a function that has no code, through
  the stub the table of calls gives it), `jit_h_fatal_at` (the
  loop's message, from the stub), `jit_h_push_handler` (where the
  table of handlers is full), `jit_h_raise`, `jit_h_interrupt` (the
  user's interrupt raised from a poll), `jit_h_primpush`,
  `jit_h_barrier` (a return through the stack's return barrier, which
  lowers the watermark: native-frames.md, M5) and `jit_h_grow` (the
  stack's clean part claimed where a call finds no room).
* **`emit.c`**: the emitters, one per instruction, over the
  macro-assembler. `runeisa` writes `runtime/register/jit_emit.h`, their
  prototypes, so that an instruction without one does not build, and
  `runtime/register/jit_cases.h`, the walk that reads each instruction's operands as
  the loop reads them and calls its emitter; the flow, raises and handlers
  of each instruction are the tables of `regops.h`.

**The region** (the concurrent runtime's M6, D56) is mapped twice, at one
address to run, readable and executable, and at another to write
(`JitProgram.code_mem`, `code_write`; `sys_code_twice`). So no page of it is
both, no page's protection changes once it is made, and the code that one
thread runs stays runnable while another adds some. One function writes it,
`jit_code_write`: the stubs, a function's code from the start up, the
code that calls share from the end down, and an image of native code
(`jit/aot.c`, whose slots are filled before it is copied). It writes where
there is no code yet and refuses anything else, so that what is published is
never written: no known call is patched (below), and invalidating a function
leaves its bytes. Until then the pages a function's code landed on were made
writable and executable again for each, and those of a call that was patched:
7,383 changes of a protection while the compiler compiled `nucleic`.

* On Linux the memory is shared and has no file: a mapping of `mmap`'s,
  executable from the first, and `mremap`'s second mapping of it, made
  writable. Where that is refused, as under qemu, it is a file in memory
  (`memfd_create`) mapped twice. The first is preferred because it wants no
  file, asks for no page to become executable that was not (which systemd's
  `MemoryDenyWriteExecute` refuses, and the VM of before with it), and
  because `perf` names code in it by `/tmp/perf-PID.map`, as it does not code
  in a file. On Windows it is a section of the paging file and two views.
* Such memory is a forked child's as well as its parent's, whose code the
  child would write over. So the child takes a copy, at the same two
  addresses, before it first writes (`vm_isa_forked`,
  `sys_code_twice_again`); a child that starts another program, as most do,
  takes none. `tests/register/code-memory.sml` is that.
* Where the system refuses the two mappings -- a sandbox, a system that is
  neither Linux nor Windows, an executable of `rune --native` for Windows,
  whose region is a section of its own file -- the region is mapped once and
  the pages code lands on change their protection as before, which is right
  only while no other thread runs code there: of several workers the one that
  compiles stops the world for it. Where the system refuses any executable page, nothing is
  compiled and the program runs interpreted. `--jit-stats` says which it was
  and how often a protection changed; `--jit-region=once` and
  `--jit-region=none` are the two for a test (`jit/@region`,
  `windows/jit-region`, and the compiler compiling itself in the modes `odd`
  and `deopt` of `jit/@boot-*`).
* What the kernel counts as a process's resident memory has the pages of code
  twice, once an address, though they are there once.

Calls, returns, handlers and `PRIMPUSH` in tier 1 (M5, made lean by M6
of docs/plans/performance.md and by native-frames.md's M4): a known call
(`CALLK`, `TAILCALLK`) is in line -- the room checked in the stack's
clean part (whose slow path claims more, and is the call's poll), the
callee's registers made above the frame and a header from the caller's
(the rest as the clean part has them), the header's return word written
-- the address of the call's *landing* in line after it, at an odd
address (a `nop` before it on x86-64; on aarch64, whose instructions are
words, the address and 1, `JIT_RET_BIAS`) -- and its closure `unit` where
the callee reads one, `r14` moved to the callee's registers, and its
code jumped to: a call to the function itself to its entry's label,
another's that has code by `jmp rel32` to its address, the code's
placement being known before it is emitted (a function whose code jumps
into another's goes with it when that one is invalidated: `jit_depend`,
the callers recorded at the jump, or the code not used where there is no
memory to, `jit_invalidate` walking them), and
another's, which has no code as the caller is compiled, by a jump where
the *table of calls* says (`JitProgram.calls`, `VMShared.jit_calls`;
`CallInfo`): per
function where a call goes in -- its code's entry, which compiling it
puts there, or the stub that hands the frame, its header and registers
made, to the interpreter (`ms_emit_call_interp`, `jit_h_enter_interp`,
the callee's function's word in `r11`) -- and the room its frame wants.
Three instructions in line (`table_entry`: the table from the VM, the
callee's word, the jump through the entry), and the call stays so when the
callee is compiled: **code in the region is never written again**, so that
a worker may run a function's code while another compiles (the concurrent
runtime's M6, D57). Before that the jump was made one into the callee's
code when the callee was compiled (performance M6): 1,604 writes over
published code while the compiler compiled `nucleic`, for 0.04% of its
instructions; what loses most is a program of small functions that call
functions compiled after them, `logic` 1.4%. A tail call writes the arguments
straight into the slots that are the callee's registers where no
argument is read from a slot an earlier one wrote, else above the frame
first and then down. Those slots are the callee's, as many as it takes
(more than this function's frame has, it may be, in the room the call
made), so they are written by their place from the frame's base
(`ms_store_nth`, `ms_nth_from_nth`), never as this function's registers,
which the macro-assembler checks against its frame (`slot`: "a register
the frame does not have"). **Arguments in registers** (native-frames.md, M6):
where the callee is this function or one compiled already at tier 2,
whose code takes its parameters at its *register entry* -- its first
instruction's label, past the entry's landing, which loads them from
their slots (`CodeObject.reg_entry`, `param_home`) -- a known call, and a
tail call that leaves no argument to a slot, puts each argument's word
straight into the callee's home for it, as a parallel move (`rax` breaks
a cycle), a parameter without a home into its slot and one the callee
never reads nowhere, and jumps there; the callee's slots of those
parameters are written when its homes are, at its first safepoint. A
parameter whose home is raw, a register read at the entry that no
argument gives, and tier 1 keep the slots; so do calls through a closure,
whose callee is not known. A call through a closure (`CALL`, `TAILCALL`) finds
both in that table by the word of the closure's function (`2f + 1`: the
entry at 8 times it less 8, the room at 8 times it; checked against the
number of functions even where the section vouches for the closure,
unsigned, so that a negative word -- a closure of more parameters, a
partial application -- goes to the cases below: a call of one argument
tests nothing else, item 24),
the room claimed (a slow path claims and starts the instruction over),
the registers made, the header's closure and return word written and
the entry jumped to; `CALLN` and `TAILCALLN` the same for a closure whose
contag is their number of arguments, the function's word `-2 - w` of the
word `w` of its `CLOSURE_NARY(f)`. A closure of another number of
parameters, or a partial application, is taken after the call's code,
out of the way of the call that finds what it wants, by four cases kept in
compiled code (D15 C, `apply_fast` and `apply_fast_tail` in `emit.c`): a
partial application made in line (the call's value, as a callee's return
leaves it at the landing; a tail call's frame returning it), a partial
application of as many more arguments as the call gives entered as a call
of its closure with what it holds and then the arguments (in a tail call
gathered above the frame and moved down to its base), one given fewer
than it wants made another (`ms_alloc_dynamic`), and a closure of one
given more entered through the program's `<apply 1 n-1>`, a known call
(in a tail call the arguments and the closure gathered above the frame:
its room is claimed by the grow that makes the call again, since a claim
makes the clean part unit from the frame's registers' end, where they are
-- `tests/thunks/overtail.sml`, at both tiers under `--deopt-stress`);
anything else -- the nursery full, a closure of k >= 2 given more than k
-- goes to `reg_apply` in C (`SLOW_APPLY`, `jit_h_apply`), which goes on in
the code of the function it entered, or after the `RESULT` in the
caller's. A call of up to 8 arguments (`VM_APPLY_ARGS`) does not carry
the cases in line (the haskell98 roadmap's item 24: they were most of its
code, and of a compile's time): it hands its arguments' words over in
`VM.apply_args` and, in `r8`, the address of a record after its jump --
its landing's offset, its general path's, its frame's size -- to the
cases' code that every call of as many arguments shares, and every tail
call of as many another (`apply_shared` in `emit.c`), made when a call
first wants it and placed at the region's top (`jit_place_shared`). That
code tests the closure with the registers that are no home and goes on at
the call's general path, with everything as the call left it, where no
case applies or the room is short; a case it makes, it makes as the
cases in line do, a tail call's arguments straight to the frame's base.
The cases are off under `--jit-returns=call` and for a program
without every arity in the section, and `RUNE_JIT_APPLY_FAST=0` turns them
off, for a measurement. `RET` takes the value's word into `rax` and jumps
where the frame's return word says, testing nothing: two instructions
-- to the landing of the caller's compiled call, which moves `r14` back
by the caller's registers and the header, loads the homes needed after
the call and stores the value into the register of the `RESULT` -- or,
for a caller that is not compiled code
and for the top level, to the return stub `VMShared.ret_tramp`, whose word
every frame the interpreter or the runtime pushes keeps (`VMShared.ret_word`;
the debugger's debug mode, invalidation and a new world give it to the
frames that need it, and frames there before the region was made get
it then), and which hands the return to the interpreter (`jit_h_return`,
which pops the frame as its info word says; the top level's has no
caller). The interpreter's `RET` into a frame whose return word is a
landing hands the VM to the driver, which enters the landing with the
value (`VM.ret_value`, which the enter stub loads into `rax`) and the
frame that returns still the VM's. **Under `--jit-returns=call`**
(native-frames.md, M7) a call is a `call` and a return `push [r14-8];
ret`, so that the processor predicts the return: the call's landing is
its return address, made odd by the length of the `lea` that moves `r14`
before it (a byte of SIB more or not), and the callee's *call entry*
stores it as the return word (`pop [r14-8]`; on aarch64 `bl`, the link
register and 1 stored, and `ldr`, `sub` and `ret` to return). A
function's code then begins with its call entry -- the parameters' homes
loaded, the return address stored, and on at the first instruction, where
a call with its arguments in registers enters past the loads -- and the
driver's entry, which has nothing to store, loads them after the code and
jumps there; the table of calls gives call entries, the stub of the
interpreter stores the address too, and a jump to such an entry (a tail
call through a closure, or through the table) pushes the return word
first. **The stack's watermark**, below
which a minor collection does not scan, is kept by a *return barrier*
(native-frames.md, M5; `isa_regs.c`): the frame at the watermark -- the
frame that ran when the last collection ended, or the lowest a return
or a raise has reached since -- has the barrier's stub for its return
word (`VMShared.barrier_stub`, at `VM.barrier_at`, its own word in
`VM.barrier_word`), so that its return, the only one that goes below the
watermark, goes through the stub, which lowers the watermark to the
caller, moves the barrier there and goes on where the frame's own word
says (`jit_h_barrier`, `reg_barrier_pass`; the loop's `RET` likewise).
No other return compares anything. Each return through the barrier since
the last collection moves it twice as many frames down as the one before
(to 1024), so that a deep recursion that unwinds passes it at every
2^k-th return, not at every one, and the next collection scans at most
twice the frames that ran. A collection moves the barrier to the
frame that runs (`vm_frames_mark_low`), a raise or the debugger's frame
dropped below it to the frame they leave running; the walk and every
reader of a return word see through it; `--gc-verify` checks that it is
at the watermark, and `--jit-stats` counts the returns through it.
So a `RESULT` after a `CALL` or `CALLK` is passed over by every engine
and counted by none (compile.c, a phantom), where a `RESULT` after a
`PRIMPUSH` runs and takes the value the primitive left above the
registers. `PUSHHANDLER` records, beside the pc, the address of the
handler's code (`Handler.native`, `runtime/vm.h`; NULL from the loop's and from
an image), so that a raise -- `RAISE` through `jit_h_raise`, a primitive's
through `jit_h_prim` -- lands in the handler's native code where it has
some, from the interpreter too (`RAISED` in the loop's words). Since
docs/plans/performance.md's M5 the handler is written in line where the
table has room, as `vm_push_handler` writes it, and a `RAISE` unwinds in
line where nothing else is to be done -- no debugger watching raises
(`Debugger.raise_mode`), no suspensions to let go in a program that has some
and fibers (`VM.view.thunks`, compared only where the program has
suspensions), a handler there that is not the REPL's
(`VM.raise_mark`, whose raise records the frames it leaves) and whose code
is compiled and whose frame is not below the stack's watermark (where
the barrier must move, which the helper does): the handler popped, its
frame the VM's, the exception at its stack pointer, and on into its code,
which loads its homes from the slots (written back first in a function
with handlers). `--trace`
runs the interpreter alone. The user's interrupt is polled where the loop
polls it (`POLL`): at a jump back, a compare of `VM.interrupt` and a
branch, before the instruction does anything, to a slow path that goes
back while the mask holds it and else raises it through
`jit_h_interrupt`, as `RAISE` raises; at a call, by its room check,
whose slow path claims and then looks at the flag the same way (the
stack's clean part above: the interrupt makes its end 0), or, at a call
that goes to the general path in C, by that (`jit_h_apply`): there a
partial application finds its room short, which nothing else asks before
its function runs
([docs/runtime.md](../../docs/runtime.md), *Interrupts*).

Where a VM runs the deterministic schedule (`--slice=N`), whatever polls
begins with a comparison of the count with `VM.slice_end` (`polls`,
`compile.c`). It is there and not in the room check, since a call of a closure
of another arity makes none. An instruction that polls ends its run, so
`COUNTR` is what the loop's count is at the same poll, and the slow path
(`SLOW_SLICE`) leaves the instruction to the interpreter from its start, as a
`--deopt-stress` leave does: the loop's poll finds the slice over too, and
ends the fiber's turn. A switch that compiled code makes itself begins the
next fiber's slice.

Made fast (M7): **the primitives of `fastprim.h` are in line**
(`prim_inline` in `emit.c`), each exactly what `prim_fast` gives and to
a slow path -- the helper, which does the primitive as the loop would
and may raise -- wherever `prim_fast` would answer 0 (a tag that is not
the one, an overflow, a divisor of 0 or -1, an index out of bounds);
`=`, `ptr_eq` and the order of strings are in line too (performance M5;
`fastprim.h` does the same in the loop): `poly_eq` on a pointer decides
in line what needs no walk (`ms_equal_heap`, `masm.c`) -- an immediate
against a pointer, a pointer against itself (but a real's box: a NaN),
objects of different kinds, refs and arrays by their address, boxes of
numbers by their bits, strings by their lengths and then a word at a time
(`ms_string_equal`) -- and `--jit-stats` counts its calls and those
walked in C; `string_eq`, the compiler's `=` of strings, is the same
compare of strings, in line whatever their length; `ptr_eq` is a compare of words, but for two boxes of one
number; `string_order` and `String.<`, `<=`, `>` and `>=` compare in line
where the shorter string is at most 8 bytes (a word of each, its bytes in
the other order, the rest shifted out: `ms_string_order_short`), else call
`jit_h_string_order`, which touches nothing of the VM and is called with
nothing synced or reloaded: the homes C clobbers wait in the VM's cells
around it (`ms_save_volatile`), and its arguments come from scratch
registers, never from homes, which the arguments' registers may be.
Else `poly_eq` on a pointer
or a real calls `jit_h_values_equal` with the VM exact and reloaded after:
structural equality can end the process at a cap `--equality-work` gives it,
and where its walk gives up for the user's interrupt (-1) the code goes to
the primitive's slow path, whose C walks again and raises it. `ref_new` is an allocation
in line. **A primitive not in line is called as the loop calls it:** its
arguments pushed above the registers, the VM exact, the primitive's own
C, the result it left on the stack taken; after a raise, on in the
handler's code where it has some, else the interpreter. **A comparison
and its branch are one:** the comparison leaves its bool in the flags
(`flags_for`), the count of a run is added with `lea`, which leaves the
flags alone, and a `JUMPIF` or `JUMPIFNOT` on that register right after
branches on them, with no tag test and no load; a comparison's slow path
puts the bool back into the flags. At tier 2, where the bool goes to
that branch alone -- dead after it either way, and the branch reached
from the comparison only -- and the section vouches for both words in
their homes, no bool is made at all: the words are compared where they
are and the branch reads the comparison's own condition (`cc_for`,
performance M6), as `int_add` and `int_sub` on two such words compute
where they are, `rax` the one scratch. **Unit goes only where it is
needed:** for a callee without an arity in the section, a call fills
its registers from the lowest one not provably written before the
first instruction at which a collection could see it or control could
arrive from elsewhere (`jit_fill_from`, from the generator's
`rop_dest`, the operand an instruction writes); every other frame is
made in the stack's clean part and needs none (M6). And
`--jit-stats` counts the calls of each primitive from code, most called
first, and `--jit-perf-map` writes `/tmp/perf-PID.map` for `perf record`
(with `--native`, the native code's functions too, as `jit3`).

Correctness is `--count`: the code counts every instruction the loop
would, allocates every object it would, and prints what it prints, which
`make test-register-jit` holds it to on every suite (`--jit=all`) and with
every other function compiled (`--jit-only=odd`), with the program of
every instruction, `tests/opt/prims.sml` on their edge cases and the
compiler compiling itself, `--gc-stress` and the sanitisers.

## Tier 2: the registers given homes

Tier 2 (docs/plans/jit.md, M9) is tier 1's code with the values of some
of the frame's registers kept in machine registers -- their *homes* --
for the whole of the function, rather than in their tagged slots. The
roadmap planned an SSA form and a linear scan here; what the bytecode
brings since M8 made that redundant: the compiler's `Regs` has already
allocated the function's registers by liveness, within a representation
class, and the representations section says what each register holds.
So tier 2 takes the registers as they are and chooses, per function,
which of them live in a machine register:

* **Which.** A register whose representation a machine register can
  hold -- an int, a word, a char, a nullary constructor, an `Int64.int`
  or a `Word64.word`, and since M7 of docs/plans/performance.md a
  pointer, a constructor or anything at all, in one of six general registers (`rbx`, `r12`,
  `rsi`, `rdi`, `r10`, `r9`; `as_home_g`, `asm.h`), a real in `xmm2`
  to `xmm15` -- the most used first, a use inside a loop (the section's
  loop heads to the last jump back) counting for eight, and a number
  that is raw in its home for four more (`choose_homes`, `compile.c`).
  aarch64 has twelve general homes and thirty for reals.
* **Not for nothing.** A register live across a call of a function is
  written to its slot before the call and loaded again after it: a
  store and a load, where each use of the home saved one of the two --
  and for a raw home an encoding and a decoding. So a register has a
  home only where its uses outweigh the calls it is live across, twice
  over for a word and six times for a raw one (`HOME_CALL`,
  `HOME_CALL_RAW`), a call in a loop weighing eight as a use there
  does. Measured, not derived: `barnes-hut` ran in 0.83 of the
  instructions for it, the compiler in 0.998. Code that leaves the
  function from within a loop's -- a return, a tail call, a raise, and
  what runs straight into one -- counts once (`run_leaves`).
* **A real by its conversions** (`real_gain`; the ir-and-optimization
  roadmap's M8). The home of a real holds the double and its slot the
  word, and a use saves something only where it is the double's: where
  arithmetic reads or makes it (`jit_prim_double`, `emit.c`, beside the
  code in line it speaks of). A field taken from an object or stored in
  one, an argument, a result, a primitive called in C want the word, and
  with a home each is a conversion of seven or eight instructions where a
  slot has a load or a store. A real gets a home where the first outweigh
  the second, a call it is live across counting for one each way and a
  parameter for its loading at the entry. Counted as a use like any
  other, a real only passed on -- `nucleic`'s transforms, twelve reals
  from a tuple into a call's arguments -- was decoded and encoded again
  for nothing: `nucleic` runs 14% fewer instructions for it, `barnes-hut`
  12%, `raytrace` 8% (`heap/jitdump/real-homes` holds which reals have
  homes).
* **What C keeps.** `as_keeps_g` and `as_keeps_f` say which registers
  a call into C leaves as they were, by the machine and its convention
  (Linux on x86-64: `rbx`, `rbp`, `r12` to `r15` and no register of
  reals; Windows: `rsi`, `rdi` and `xmm6` to `xmm15` too; aarch64:
  `x19` to `x28` and the doubles of `v8` to `v15`). The homes are
  given out with those first, so the order differs by convention
  (Windows's reals start at `xmm6`), and a home C keeps is not saved
  around the helper that boxes a number nor loaded again after a call
  into C -- unless it is the register the instruction defines, whose
  slot the helper may have written (`ms_reload`, `ms_reload_clobbered`,
  `ms_emit_box`).
  The emitters keep the other general registers as scratch and for the
  arguments of calls into C; `r9` and `r10` are scratch too, but only
  in a call's or a return's sequence after it has read its last home
  (`emit.c`).
* **Pointers** (M7 of docs/plans/performance.md, D6 A). The collector's
  roots are the slots, as at tier 1: a home that holds a pointer is
  written back at every safepoint like any other, and since the
  collector moves what it points to, it is loaded again from its slot
  after every call into C that may collect, though C keeps its register
  (`may_move`, `masm.c`); a lean call collects nothing and leaves it be.
  Such a home -- a pointer's, a constructor's, or one of a register the
  section says nothing of, all tagged `T_PTR` (`is_any_word`) -- holds
  the word as the slot would, whatever it is: its tag, kind and length
  are tested as a slot's are where the section does not vouch for them
  (`ms_check_tag`, `ms_load_obj`, `ms_load_tag_of_con`). A real or a
  number of 64 bits moved into it from a raw home goes through its slot,
  boxed there where it has no immediate (`ms_move`, `ms_need_word`; a
  result of 64 bits into it, `ms_set_num64`). Under `--gc-verify` and
  `--gc-stress` the code checks after every call into C, where it synced
  first, its frame is the VM's still and no collection ran, that every
  home C kept and that is live at the instruction's entry -- but the one
  it defines -- agrees with its slot, a pointer's before it is loaded
  again: one that does not is a fatal error naming the register
  (`ms_reload`). A helper that may have left the frame -- a raise, the
  general path of a call, `Runtime.restore` -- has its answer tested
  before any home is loaded: the frame is then another function's, whose
  slots are not these homes, and a real's home is read through what its
  slot holds. Code that goes on in a handler takes the frame's registers
  alone (`ms_reload_frame`), and code that is left to the driver
  nothing. And `--gc-verify` fills the nursery with garbage after
  a minor collection, so that a home not loaded again holds a pointer to
  no object at once (`runtime/gc/minor.c`). A string's comparison in C
  takes its arguments from scratch registers, never from homes, which
  the arguments' registers may be (E12's bug;
  `tests/lang/rt.gc_pointer-homes.sml`).
* **Shared.** Two registers have one home where they are never live
  together. They interfere where both are live at the entry of an
  instruction, and where an instruction defines one while the other is
  live at its entry; each register, in the order above, takes the
  first home that no register it interferes with has. The register an
  instruction defines so never has the home of one it reads, and an
  emitter may write it before it has read them all. What is in a home
  is then its register's only while that register is live: the
  write-back and the loading go by what is live at a pc, as before,
  and the loading after a call into C in the middle of an instruction
  takes the registers live at its entry first and then the one it
  defines (`ms_reload`, `masm.c`). `--jit-stats` says how many of the
  registers that could have a home have one, and what share of their
  uses one home, two, three and so on would hold: a register that gets
  none is numbered on past the homes there are, so the line answers
  what another home would be worth before it is found a register.
* **Constants.** A real's constant goes to its home as the double, and
  an `Int64.int`'s or a `Word64.word`'s as its 64 bits, made when the
  function is compiled: a constant past 63 bits is a box, and nothing
  reads it while the code runs (`emit_CONST`).
  The home of an int, a word, a char or a tag holds its word, as the
  slot does. The home of a real, of an `Int64.int` and of a
  `Word64.word` is *raw*: the double, or the 64 bits themselves, which
  for a number past 63 bits no word has -- its slot gets the word, or
  a box, where the value leaves the register (`Home`, `masm.h`;
  `is_raw`, `masm.c`).
* **Constants known, and division by them** (functors-units M1). The
  emitter knows which registers hold a constant at the instruction it is
  emitting: those an `INT`, a `CONST` of a number (an immediate, or a
  box of 64 bits) or a `MOVE` of such a register set earlier in the run,
  and that nothing has written since (`Jit.known`, `known_after` in
  `compile.c`; at most eight, the oldest forgotten). It forgets them all
  where control arrives from elsewhere -- a target, which every landing
  is -- and after an instruction that does not go on to the next. A
  `PRIM` of `int_div`, `int_mod`, `int_quot`, `int_rem`, `word_div` or
  `word_mod`, or of `Int64.int`'s and `Word64.word`'s, whose divisor is
  such a constant other than 0 (and -1, signed) is then a plan worked
  out when the code is made (`divplan.h`) and its steps on the
  dividend's payload or 64 bits (`ms_div_const`): a power of two by
  shifts and masks; a signed `div` or `mod` by a positive divisor as
  `s ^ floor((n ^ s) / c)`, `s` the sign's mask, by Granlund and
  Montgomery's unsigned magic number; `quot`, `rem` and a negative
  divisor by *Hacker's Delight*'s signed one and the floor's fix-up; a
  word by the unsigned one, of 65 bits where its dividend has 64. No
  test of the divisor and no branch: `Pickle.hash`'s `x mod 16777213` is
  17 instructions from the dividend's home to the result's, one `mul`
  among them, where `cqo; idiv` was behind three tests and before a
  fix-up with branches. The divisor 0 and -1 keep the general
  path, which raises `Div` and `Overflow`; so does a divisor read when
  the code runs, and every division at tier 1. `--jit-stats` counts the
  divisions of code by a constant and the rest
  (`tests/lang/rt.div_constant.sml`, `tests/register/divconst_test.c`).
* **The accessors know.** Every operation of the macro-assembler that
  reads or writes a register (`ms_copy`, `ms_set`, `ms_load_payload`,
  `ms_check_tag`, `ms_store_field`, `ms_value_to`, ...) consults the
  homes, so the emitters are tier 1's, unchanged: a tag test of a homed
  register is decided when the code is made (the tag is the
  representation's), and the slot of a raw home is given its word where
  the word is wanted (`ms_need_word`, a `RET`).
* **Liveness.** The registers live at the entry of each instruction are
  computed backwards over the function (`liveness`; `live.c`), the
  innermost handler of the function's installed at an instruction that
  may raise or call being a successor of it -- at its entry, since a raise
  happens before it defines anything. `FORCE`, the one branch that writes a
  register, does so on the way to its label alone, and what the instruction
  after it needs is live before it. The others are not: until the
  ir-and-optimization roadmap's M8 every handler of the function was, and
  a function with many, which inlining makes, wrote back at each call the
  homes that handlers long popped had needed (MLton's `boyer` and `wc`
  run 1.3-1.7% fewer instructions without). What it cost the collector,
  whose roots are the same liveness, was more: docs/runtime.md, *What is
  kept that the program no longer needs*.
* **Safepoints.** `ms_sync` writes the homes live at the instruction's
  entry back to their slots -- a raw one encoded, or boxed by a helper
  where it has no immediate -- before the VM is made exact; `ms_reload` loads again, after the call into C, the homes live
  at the entry and at the end of the instruction (C may have written the
  slot of the register the instruction defines, and clobbered `rsi`,
  `rdi` and the xmm registers). A helper that touches nothing of the VM
  (`ms_call_lean`) still clobbers the homes, so the emitter writes them
  back before it sets the arguments -- the arguments' registers are
  homes -- and the call loads them again. The slow path that grows the
  stack and starts the instruction over keeps its argument in `r11`
  across the write-back for the same reason.
* **Calls.** A `CALL` or `CALLK` writes back first the homes the frame
  needs after it -- live where it returns, but for the register it
  returns into -- since the callee has the machine registers; they are
  loaded again at the call's *landing*. An argument that dies at the
  call goes from its home into the callee's register and is not written
  back (where its home is raw, its slot is given its word first,
  `ms_need_word`), nor is one that an earlier call's landing loaded from
  its slot and nothing has defined since, whose word is there still
  (`Masm.slots`). In a function with a handler every home live at the
  call is written back, what a handler needs being live at every call
  in its scope, and so at a call through a closure under
  `--jit-profile`, whose helper loads them again (`ms_writeback_call`,
  `masm.c`). A `TAILCALL` replaces the
  frame: only its argument wants a word.
* **Landings.** Wherever code is entered from outside -- the entry,
  the instruction after a call, a handler, the loop heads and run starts
  the interpreter enters mid-way (`jit_osr`) -- a landing loads the homes
  live there and goes on to the instruction's label (`jit_landing`); a
  place that one branch before it alone leads to has none, and the
  interpreter that is there goes on to the next that has one;
  the entry's landing loads the parameters' homes, and a call to the
  function itself jumps to it. Jumps within the function go to the
  labels, since the homes are the function's throughout. The OSR table
  and a handler's `native` hold landings; a frame's return word holds
  the call's own, which loads the homes needed after the call in line.
* **Windows.** The convention there has C keep `xmm6` to `xmm15`, which
  the homes use, so the enter stub saves them and the leave stub restores
  them; and it gives C 32 bytes above its return address to write in,
  which the enter stub's frame has at its bottom, so that no code moves
  the stack's pointer to call C. From `rsp`: those 32 bytes, 32 where
  native code keeps `xmm2` to `xmm5` across a slow path's call, the ten
  registers, 8 to align and the eight registers pushed. Only the return
  barrier and `--jit-profile`'s count of a call keep registers on the
  stack across a call, and make its room themselves (`as_call_room`).

Tier 2 also **trusts the section for the shape of a value** (M10): a
register the section says holds a pointer holds a pointer to an object
of the kind the instruction expects, and a tuple or a constructor has
the field the instruction names, so the tag, kind and length tests the
loop and tier 1 make are left out (`ms_trusts`, `ms_load_obj`; a
`SELECT` or `FIELD` on a trusted register is a load; a datatype value
that is not nullary is a pointer to a constructor,
`ms_load_tag_of_con`), and `=` on two
values of one immediate representation compares the payloads alone
(`ms_immediate`). A constructor's tag is tested by what the section
says of its register (native-frames.md, M2; `ms_jump_unless_tag`, and
`ms_load_tag_of_con` for `SWITCH`): a datatype of nullary constructors
alone is its immediate, so `JUMPIFNOTTAG` compares the word with the
tag's; one whose constructors all carry a value is a pointer, whose tag
is loaded with no test of the word; a mixed one is tested for its low
bit and then compared as the immediate it is or by its object's tag,
with no kind tested. At either tier, a `SWITCH`, a `SWITCHINT` and a
`SWITCHWORD` go through a table of offsets in the code, but where four
entries of the instruction's table or fewer go elsewhere than to the
rest: those are compared with (`switch_few`), and the count is kept as
the interpreter has it, a hole of the table going to the rest at once
and what is past the table by the `JUMP` that follows. Also at either
tier, the test of a constructor's tag
under `--checked` (`FIELD`, `DECON`) is compiled in only when the VM runs
under it, which the command line says before any code is made; and
`int_mod` by a positive power of two -- the size of a hash table -- is an
`and` with one less than it, which is the floor's remainder of a
negative dividend too, where an `idiv` takes tens of cycles; no negative
divisor passes the test, a payload being 63 bits (`Int64.int`'s keeps
the division). The loader's lint holds a program to its section as far as
the code says what a register holds; a
program that lies to it otherwise runs wrongly at tier 2 where the interpreter
and tier 1 would have stopped it (docs/bytecode.md, *What is trusted*). A unit
linked to a program that has the section has it too, or is refused
(`jit->all_meta`, below, is true of every program or of none of it). **A function's code fills none of its
registers with unit** (M6 of docs/plans/performance.md; M10 to M5 of
it, the code filled from its arity up): its caller made its frame in the
stack's clean part, whose slots are unit or values written since the
last collection, roots as they are; a caller fills for a callee without
an arity in the section (`fill_unit`, `fill_unit_dynamic`;
`jit->all_meta` says every function has an arity). `Math.sqrt` is in
line (`sqrtsd`).

`--jit=opt`, the default since M10, compiles at tier 2 what
`--jit=baseline` would at tier 1, by the same counters; `--jit-tier=N` fixes the tier under any mode, so
`--jit=all --jit-tier=2` is every function at tier 2 (the oracle's fifth
mode, and its sixth every other function, so that tiers 1 and 2 call and
raise into each other); `--jit-stats` says how many were compiled at
tier 2, and the perf map names them `jit2:NAME`. A function whose
registers give no home is compiled as tier 1's code. The counts of
`--count` are unchanged by construction: the code is tier 1's, and the
run counting with it.

## Deoptimisation: leaving the code (M11)

The roadmap planned maps from machine registers to the interpreter's
at every safepoint, and inline frames made VM frames again. The design
as built needs neither: tier 2 has no inlining, and at every safepoint
the frame is the interpreter's -- the slots hold every value as its
word (the homes written back), the VM its stack pointer, pc and count.
So leaving the code for the interpreter -- an *OSR exit*, the
deoptimisation this JIT has -- is a jump to the leave stub with
`RUN_INTERP` and the pc to go on at, which the code did for a callee
without code, a return into a frame that returns to the interpreter and a raise
into a handler without `native` since M5, and which invalidation with
frames live relies on since M6 (`jit_invalidate` walks the frames and
handlers, and a frame returning into code that is gone returns to the
interpreter; `--jit-stress=N` tests that at every Nth call).

What M11 adds is the exit at an arbitrary *instruction boundary*
(`ms_exit`): after an instruction whose effects are complete and whose
successor is the next -- not a branch, a call, a return, a raise, nor a
`PRIMPUSH`, whose `RESULT` takes its value from the stack -- and not
between a comparison and the branch fused onto it, the homes live at
the boundary are written back, the VM made exact, and the count of the
run, which was added at the run's start for all of its instructions,
reduced by the instructions of the run the interpreter will now count
itself, so that `--count` stays exact. `--deopt-stress=N` makes the
code leave at every Nth such boundary (a counter in the code, a slow
path per boundary): the oracle runs every program with `N = 1`, the
code leaving after every instruction it enters, and the compiler
compiling itself with `N = 7`, and holds both to the interpreter's
output and counts. `--jit-stats` counts the exits (`left mid-way`).
Speculation without a fallback, which would need a deoptimisation with
a reason, was not built: M10 found no site where it would pay.

## Several workers

`runevm --workers=N` (docs/runtime.md, *Workers*, and there *Compiled code*, which
says what holds for the JIT as a whole) has a loop and a driver of its own,
`many_loop.c`: `loop_many` goes between the loop and compiled code as `vm_loop`
does, and `loop_many_called` is the interpreter alone, for a callback. The JIT is
made with `JitProgram.shares` where the VM has a world, before the program's
first instruction, and every function is then compiled with `Masm.shares`. What
code for one worker does is not changed by it: no instruction more, and none
asked as it runs. What it says where there are several:

* **`ENTER`** claims (`ms_claim`): after the room and the poll, one locked
  compare-and-swap puts `THUNK_HELD` beside the state, and who fails begins the
  instruction again in the interpreter (`SLOW_CLAIM`), which waits where it has to.
  `BLACKHOLE` writes the name, which the VM keeps made (`VM.names`), and then the
  state (`ms_own_claimed`), and `UPDATE`
  the state, looks at the byte beside it, and then the value before the kind
  (`ms_settles`). One comparison comes before either: whether the suspension
  is of the nursery, with a size that is 0 where that is not all there is to ask
  (`View.young_thunks`, `ms_need_young_thunk`). One of the old space goes out of
  line (`SLOW_OLD`), where `BLACKHOLE` logs what it captured (`ms_log_captures`) before it lets go of
  it, and `UPDATE` has the barrier. Anything else -- a suspension of lazy ML's, one that a fiber
  waits for, a log that is full -- is C's. `--jit-stats` counts them, and
  `jit/@suspensions` holds that to be so from the program's first instruction.
* **A store** into an object that exists leaves what it overwrites in the worker's
  log (`VM.log`, `ms_need_unmarked`), unless the object is in the nursery; where that is full, in C.
  Native code's sequence for it is made of the same (`ms_log_reg`).
* **An atomic operation** is what it is for one worker, whose instructions
  are locked already (`as_cas_mr`); so is a load or a store of a cell.
* **A primitive** that touches more than the heap and the worker's own is called
  by `reg_prim_many`, with the scheduler's lock or in a stop, as the loop calls it
  (`jit_h_prim_many`, `jit_h_primpush_many`, `jit_h_prim_call`); of the others the C is called as ever
  (`reg_prim_alone`). What is done in line touches the heap or the worker's own; the switch between fibers,
  which for one worker is in line, is C's. It is called with the landing at which the fiber goes on
  (`jit_h_primpush_goes`; `jit_h_parks` for `fiber_wait_park`, whose wait it reads in its register, and which takes
  the general way where the fiber may not park at once, `fiber_may_park`; else `fiber_parks` leaves out what the
  JIT's code of several workers does without: slices, native code's raw slots and room for its frames, and the events), and where the next fiber left compiled code too
  (`Fiber.at`) the code jumps there from the call, and neither to the driver nor by a search for the pc. In a run
  with native code it is `jit_h_primpush_many` and the driver.
* **A poll**, the general path's of a call among them (`jit_h_apply`), that finds `INTERRUPT_STOP` stops there (`jit_stops`) and goes on behind the
  poll where nothing else was asked: a call into C with the VM exact before it and everything read again after, as
  a poll that finds an interrupt masked. The homes are in the frame meanwhile, which another's
  collection reads and writes, and `VM.top_live` says which of them are live.

The code region is written while others run code in it, which its second mapping
allows; an address in it is written into no code again (above), so nobody meets half an instruction.
`JitProgram.ranges`, by which a return word is looked up without a lock, has the
landings of each piece of code, those of code that was taken away among them, and grows by a copy
(`jit_grown`). So does what a code that ends the program says (`JitProgram.fatals`).

Native code made ahead of time runs on several workers without a change, but
for what its slots hold: a primitive's is the C that asks for the lock
(`nat_many`, `aot.c`), and the helpers of its polls stop. The poll of a call by the
general path (`nat_h_applyp`) comes when the closure and the arguments are already
above the frame, where a collection takes nothing for a root and leaves `unit`: it
counts them in (`VM.sp`) for as long as it may stop. A program that is not
made for fibers spawns none, and has one worker that runs.

All this is x86-64's, where a store passes no earlier store and a load no earlier
load. The AArch64 VM keeps one worker (`runtime/world.h`), and what it would need
before it has more is not built, and is this: a store with release order for what is
published by it (the state after the name in `ms_own_claimed`, the kind after the
value in `ms_settles`, an object's address stored into another that is shared, and a cell
that `Atomic` writes), a load with acquire order for an entry, a state and a
cell, and a compare-and-swap with acquire order for the claim. The look at `THUNK_WAITED`
after the state needs nothing more there either: who waits has every other thread do the
fence (`world_fence`).

What the code for several workers costs where there is one is measured by a build with
`-DRUNE_SHARES=1`, which has all of it (`=2`: without the claim). It is no way to run a program.

## Native code made ahead of time (ir-and-optimization M13, M14)

`rune --native` (a whole program of the register bytecode; off by
default) has the compiler's native back end, `lib/native`, make code of
this machine's (x86-64 or AArch64, *For AArch64* below; or
`--native=TARGET`'s) of the program's Low after `Regs.program` -- of every function, the
top level too (the compiler's 10,243 of 10,243) -- and writes it beside the
`.rbc` (`P.nat` for `P.rbc`; its format `lib/native/native_image.sml`).
A compile in units (`rune --units`) makes none: its code is no whole
program's.
`runevm --native` (or `--native=FILE`) loads it when the driver first
makes the program's tables (`jit_make`; `runtime/register/jit/aot.c`,
included by `jit.c` on those two), before the JIT compiles a function,
whose code jumps straight into its callees' (`--jit=all` compiles the
rest there): into the JIT's region, the slots of
its helpers and its real constants filled, every function it has given
its code as a code object of tier 3, which the interpreter and tier 2
enter as they enter tier 2's. A function the back end refused stays with
the JIT. The loader refuses an image made for another build of the VM
whose tables the file or the program does not bear out (`nat_load`,
`runtime/register/jit/aot.c`: every offset, length, function, register and
slot; not the instructions), one made for another build of the VM
(the key of `runtime/register/jit/native_layout.h`, which the back end's
`NativeLayout` repeats) or for another machine or system (its flags 4 and
2), or of another program (the `.rbc`'s bytes, hashed), and `--native` with `--jit=off` or `--jit-stress` (native code
is never taken back: its frames are not the bytecode's). The top level's
code is entered where the image is loaded at the program's start (the
driver's first look at it), its frame grown to the code's; anywhere else
the top level stays the interpreter's, and an image whose functions give
results in registers (its flag 1, below) is refused.

The code keeps tier 2's frames and protocols (the registers named here
are x86-64's; the paragraph on AArch64 has its own): the frame in `r14`,
the allocation pointer in `rbp`, the header of return word, closure and
info word below the base; the frame's slots those the code uses, its
parameters' and its spills' (`NativeItems.frameSlots`,
`Function.native_slots`), not the bytecode's registers, which a deep
recursion would have the memory of. The interpreter makes frames of the
same functions, of the bytecode's size, in a callback and from an image;
a frame is the native code's where the frame above it returns into such
(`vm_frame_slots`); a call's landings at odd addresses, each with the
slots live there (`reg_frame_live_set`, `runtime/register/live.c`, makes
a native function's table of them, which the collector reads as it reads
one worked out from the bytecode), and of a frame of more than 64 slots
each sync as well, with a pc of its own, by which the collector finds
the slots live past the 64th (`NativeImage.sync`;
`tests/aot/deadslots.sml`); the VM made exact before a call into C (a
stub that writes `fp`, `func`, `sp`, `top_live`, `top_frame` and the
allocation pointer, the site the `pc`); the handlers' `native`
addresses. A frame's pc, where it waits and where it runs, is one of the
bytecode's code of the position its Low came from, a landing's its own,
so that a trace names the lines the bytecode's would. What it does not
keep: the count (`--count` counts the interpreter's instructions alone,
D31), and the bytecode's frames: an image of the run (`Runtime.save`,
the emulated fork) is refused, `EBUSY` (`runtime/image.c`), and there is
no debugger (`dbg_get`), whose debug mode has every frame return into
the interpreter. The code of `Runtime.restore` leaves for the driver
where the world became another (`PRIM_NEW_WORLD`), and `Runtime.link`
has the JIT's tables grow and goes on (`nat_h_link`).

Code made for fibers (its flag 16; docs/native.md, *Fibers*) gives the worker to
another fiber where C does, called with the landing where the code goes on
(`leaves`, `lib/native/backend/emit.sml`; `VM.landing`): `nat_h_switch` for a
primitive with the effect `Switches`, `nat_h_pollf` and `nat_h_growf` for a
poll. `fiber_leaves` makes the landing the fiber's `Fiber.at`, its pc the
frame's, and a wait that is over goes on there as in the JIT's code
(*A switch of fibers*, above), but for a raise, which goes to the handler's
address (`raised_at`): native code has no place in the interpreter. The
area of raw slots (`VM.raw`) is a field of the fiber's (`FIBER_RUNNING`), 0
until it enters a function that has any; and since the JIT's switch in line
does not move that one, the JIT makes none in a run with native code.

* **Calls** to a function the image has pass the arguments in registers
  (D29 B: `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`; more, in the callee's
  slots) and jump to its register entry; any other call goes as tier 2's
  do, the arguments in the callee's first slots and the function's word in
  `r11`, through the table of calls -- into tier 2's code or the
  interpreter, which return to the call's landing as to tier 2's. Nobody
  fills the callee's other registers: they lie in the stack's clean part
  (above), and the code of a function that has its arity in the section
  reads none that it has not written. Every function of an image has one
  (`NativeBackend.imageOf` makes no other), and those of a unit loaded
  since are called by the general path, which fills the registers of one
  that has none (`tests/aot/fillregs.sml`).
  **Results** past the first (`RETN`'s places, from -O2) go in registers
  too, `rdx`, `rcx`, `r8` and `r9` (the rest in `VM.rets`), between
  functions whose every caller is the image's: the back end joins the
  functions a return reaches the callers of (tail calls, a return that
  passes on its last call's places) and gives a group registers where all
  of them and all their callers are native, the area otherwise
  (`NativeBackend.resultGroups`); a return that fills fewer places than a
  caller reads fills the others with unit, since a register holds no value
  else. The return barrier (`ms_emit_barrier`) keeps the four across its
  call (`tests/aot/results.sml`). A call through a closure whose check
  fails (a partial application, a closure of another arity, a function of
  a unit loaded since) takes the general path, `nat_h_apply`, which sorts the arguments out as
  `reg_apply` does and gives the function's word; in a tail call it moves
  the callee's frame down onto the caller's once it has allocated, the
  return word kept, so that a loop through it runs in constant stack
  (`tests/aot/tail.sml`).
* **Switches** (`switchCode`, `lib/native/backend/select.sml`): as in
  tier 2 a table for each `Switch` of `Low`, but where it has fewer
  than five cases, which are told apart by comparisons there too
  (`switch_few`), two at a time where they are the least there are. The
  table lies after the function's code and has of each number from the
  least case's to the greatest's how far its block is from the table's
  start, 32 bits, so that nothing in it is relocated. One unsigned
  comparison, of the number less the least case's, is for both ends.
  The tables are no instructions, and what reads the code is told so: a
  function's symbol and what the debug sections say of it end before
  its tables, whose own symbol, `NAME#N.tables`, is of data (on AArch64
  there are the ABI's `$d` and `$x` too), and the dump says how large
  they are. The verifier holds each entry to the start of a block that
  the switch goes to (`tests/aot/switch.sml`; `native/switches`, of ten
  thousand cases; `native/verify`).
* **Reals across a call** (D27 B): no register survives one, and a frame's
  slots hold values, so a value that waits in the frame is in its slot. A
  real does not: its 64 bits go to a *raw slot*, in the area beside the
  stack (`VM.raw`), which has as many words as the stack has values and
  which the collector never reads. Raw slot r of the frame at base b is
  word b + r, and a frame has no fewer slots than raw ones, so a callee's
  begin past its caller's. No value is ever in the area and none of its
  words in the stack, whose clean part (above) so needs nothing of it: a
  return and a raise leave what is there. The code adds the area's
  distance from the stack, `VM.raw_delta`, to its frame's base, read again
  by each run of accesses (`NATIVE_MACHINE.rawBase`), since the stack may
  move in any call; the area grows, shrinks and moves with it
  (`vm_raw_area`). It is made where the image says it has such slots
  (its flag 8), and `--stack-size` does not count it: a page of it is
  memory once a frame there has kept a real. The registers that a scan
  finds none for are spilled so as well. The verifier holds raw slots to
  the frame and to being written before they are read
  (`tests/aot/rawslots.sml`, `rawlimit.sml`).
* **64-bit numbers**: an `Int64.int` or a `Word64.word` that an
  operation makes and another reads is kept as its 64 bits, in a
  floating-point register, and across a call in a raw slot, as a real
  is; an operation moves its operands' bits to the general scratch
  registers and its result's back, one instruction each. Its value -- an
  immediate, or a box past 63 bits (`mkint64`, `mkword64`) -- is made
  where one is wanted: a field, an argument, a result, a primitive not
  done in line. One that is only passed on, or widened from an int or a
  word and narrowed again, stays the value it came as. But what a loop
  keeps for one within it, a real or such a number that it only passes
  on in jumps to what is kept as bits, and is given as bits in every
  jump to it, is kept as bits too, or each of those jumps would decode
  it (`fPassed`, `lib/native/backend/select.sml`;
  `tests/aot/realpass.sml`). Which operations read their operands signed
  is told by the operation, since the representations section does not
  know every operand's (`tests/aot/bits64.sml`).
* **Polls** (D30 B): a call's is its room check, whose limit an interrupt
  sets to 0 -- at a native function's entry, or before the call where the
  VM's protocol makes the callee's frame -- and an allocation's is its
  compare with `VM.alloc_limit`, which an interrupt sets to 0 as well. The
  slow path claims the room or makes the object once it has polled
  (`nat_h_growp`, `nat_h_allocp`; `nat_h_applyp` before the general path
  of a call), and the code goes on past the check it came from: the
  room's limit stays 0 while an interrupt waits that the poll leaves. At
  an entry the code says that the stack ends at the arguments, so that
  the claim makes every slot of the frame past the clean part `unit`, and
  `nat_claim` has it end past the frame before the poll
  (`tests/aot/claimed.sml`). A
  jump back -- a branch's to an earlier block too -- and a self tail call
  test `VM.interrupt` only where the loop could go round without either:
  where the block that jumps does neither and some way from the block it
  jumps to reaches it through blocks that do neither, a block that does
  one counted as left for a handler before it does (`pollsAt`,
  `lib/native/backend/select.sml`). A poll that finds the flag set calls
  `nat_h_poll`, which raises the interrupt as `vm_interrupt` does (a limit
  the program catches first, at a call), into the handler's native code or
  the interpreter (`tests/aot/interrupt.sml`). In code made for fibers
  (below) an allocation polls nothing (`jit_h_alloc`), and the loops are
  told so.
* **Raises** are tier 2's in line where the handler has native code,
  `jit_h_raise` where it has not; a handler is pushed in line, with its
  block's address, or by `jit_h_push_handler` where the array is full,
  its top then put back to the frame's (`tests/aot/handlers.sml`).
* **The primitives done in line** are tier 2's and more: reals'
  arithmetic, comparisons, `floor`, `trunc`, `ceil`, the C library's
  functions called with nothing of the VM, real arrays, `Word64`, `Int64`
  and `IntInf`'s small cases, `bytes_update`, the orders of ints, chars,
  words and strings; a store's barrier marks its card in line, C only
  while the low-pause collector marks (`tests/aot/fastpaths.sml`). A real
  whose bits did not change is given as the box it was decoded from.
* **The verifier** (D9, `NativeVerify`, from level 2 of the lint): each
  function's frame within the layout and its spill slots inside it,
  every label bound, each landing's mask holding the slots live while
  the call waits (with those a handler reads) and each sync's those live
  there, nothing read before it is written, each switch's table right;
  and the image's functions in order, aligned and inside its code.
`RUNE_NATIVE_STATS=1` makes `rune` say how much of the program the back
end made and why it left the rest (`=2`: each function it left), and
`runevm` the image it loaded; `RUNE_NATIVE_ONLY=LO-HI` (or `odd`, `even`, `~K`)
has the back end make those functions alone, as `--jit-only` does the
JIT's, for finding a function whose code is wrong, and for calls both
ways between native code and the JIT's. The oracle `aot` of
`tests/runner/oracles.sml` (the tag `test-register-native`, in `make
test-register`) holds every program of `tests/aot` at every level and in
units, `tests/perf`, and in the level campaign `tests/lang`, to the
output, exit status and messages, traces included, under `runevm
--native` that it has under `runevm`; the oracle `levels` builds the
register bytecode's programs with native code but in units linked, and
runs them natively too (its way `native`), and the Basis Library suite
has the configuration `rune:native`. A program that writes an image, or
reads the count of instructions (native code keeps none, D31 B), is left
out.

**For AArch64** (M21): `--native=aarch64-linux`, what `--native` alone makes
on such a machine. The back end is one, written over what a machine gives it
(`NATIVE_MACHINE`, `lib/native/backend/machine_sig.sml`): the selection
(`select.sml`), the emission, the allocation, the verifier and the driver
are the same text for both machines, over the neutral level (`NativeAsm`,
`NativeAsmA64`) and the runtime's sequences, which `make templates` writes
for each from its side of the macro-assembler (`NativeSequences`,
`NativeSequencesA64`); `x64_machine.sml` and `a64_machine.sml` hold the rest,
the calls into C, the syncs, the divisions, the orders and the conversions of
reals. The VM's layout is one on both.

* **The registers** are the JIT's (`asm.h`): the VM in `x19`, the allocation
  pointer in `x21`, the frame in `x22`, the count in `x23`, the function's
  word of a call by the VM's protocol in `x14`; `x0`, `x9`, `x16`, `x17`,
  `v0`, `v1` and `v31` any item's scratch. The scan gives out nineteen
  others, those C keeps first (`x20`, `x24` to `x28`), and twenty-nine for
  reals. A known call's arguments go in `x1` to `x8`, its results in `x0` and
  `x1` to `x4`, which the return barrier keeps (`as_result`).
* **A landing** is at an instruction's address, which is even, so that a
  frame's return word is that and one (`JIT_RET_BIAS`), and a return takes
  the one off before it jumps.
* **The image** is loaded at the beginning of a page of 4 KB, since the code
  names its slots by their page (`adrp`) and their place in it.
* **The code** sets few flags: a comparison with 0 and the jump on it are one
  `cbz` or `tbz`, a copy and an operation in place on it one instruction of
  three registers (`NativeAsmA64`). A jump that does not reach is
  lengthened by the buffer (`A64Buffer`).

The oracle `aot-aarch64` holds `tests/aot` at every level, `tests/perf` and
`tests/lang`, their images run by `bin/runevm-aarch64` under qemu or on such
a machine by its own VM, to what `runevm` prints here
(`tests/runner/oracles.sml`; the tag `test-portability`, in the level
campaign, and `.github/workflows/aarch64.yml`).

## Native executables (ir-and-optimization M15, M16)

`rune --native -o PROG`, where `PROG` is not a `P.rbc`, writes an
executable in place of the image, for Linux on x86-64 as this section has
it, or for Windows or AArch64 (*For Windows* and *For AArch64* below), and runs no
assembler, linker or C compiler to do so. `NativeObject` (`lib/native`)
writes the image's code, its table and the program's `.rbc` as an ELF
relocatable object -- `.text` the code; `.bss` the slots of its helpers
and real constants; `.bss.rune.jit` the place of the JIT's region, 64 MB,
in reach of the code, which the VM maps as *The region* says;
`.rodata` the bytecode, the table (the image's file without its code) and
`rune_program`, the `LinkedProgram` of `runtime/vm.h` that says where the
rest is, each place as its distance from its own word, so that nothing of
it is relocated at load -- and `lib/link` links it, in the compiler,
against this VM built for executables, which is two files (`make
native-runtime`, part of `make` on Linux on x86-64) and all that a link
reads: no start file, shared library or linker script of a C compiler's.
`rune --runtime DIR` names another directory with the two (by default the
library's `../build`; the wrapper of an installed `rune` names its own).

* `build/librunevm.a` is the runtime of `bin/runevm` as an archive, compiled
  for this linker: `runtime/main.c` built with `RUNE_EMBEDDED`; what a C
  compiler's own files would give it, in `runtime/native/start.c` (the entry
  point, `atexit`, `__popcountdi2`); and the members of the libraries that
  the VM links as archives (a static GMP or libffi). It is
  position-independent and reaches everything not of its own object through
  the global offset table, functions included (`-fPIC -fno-plt`), which
  `lib/link` takes away again for what turns out to be the archive's
  (`GOTPCRELX`: a load of the address is a `lea`, a call through the slot a
  call), so that no call goes through a stub and nothing of a shared
  library's is copied into the executable; and its names are hidden, so that
  the compiler may call and inline within a file as in the VMs.
* `build/native-link.txt` is the table of its imports
  (`scripts/native-link.sh`): the dynamic loader, the shared libraries, and
  each function and datum taken from them with its version -- what the
  machine's own linker bound when it linked the archive with an empty
  program, without start files, once, when the runtime is built. A symbol
  that no shared library has stops that build, not a user's link. An
  executable needs the versions of glibc that this machine's headers and
  libraries ask for, as `bin/runevm` does.

The result is a position-independent executable, dynamically linked against
libc, libm, libgmp and libffi alone (those of them that are shared): the VM
is in it, and it reads no other file to start. It is hardened as the
distributions' compilers make theirs: its imports are bound when it is
loaded and everything the loader writes is read-only from then on (full
RELRO), no segment is writable and executable, the stack is not executable,
and `.note.gnu.property` says that it keeps to the shadow stack of CET. It
does: SML's calls and returns are jumps, whose return words lie in the VM's
stack, and the calls the native code and the JIT make -- of C, and of their
own stubs -- return where they were made (`--jit-returns=call`, which would
not, is refused with native code). It does not say that indirect branches
are tracked, since a landing does not begin with `endbr64`; so the archive
is compiled without them too (`-fcf-protection=return`). The note is what
every input says, so that it is left out where one says nothing, as the
assembly of a GMP linked as an archive does. It carries the
search table of the frame descriptions (`.eh_frame_hdr`), by which a
debugger or an unwinder finds a function's, and a build-id of eight bytes, a
hash of the program's object, the archive's digest and the file's headers,
so that the same program, compiled in the same directory (which its debug
information names) and linked with the same runtime, has the same.

Its `main` takes the VM's options from `RUNEVM_OPTIONS` and the program's
name from `RUNEVM_NAME` (`runevm --name`; `docs/native.md`, *Executables*), and takes both
out of the environment the program sees; every argument is the program's,
and `RUNEVM_JIT` and `RUNEVM_JIT_TIER` are not read. It loads the bytecode
it carries (`load_program_mem`), whose code is not checked, since it is
trusted (`runtime/vm.h` says why, at that function; `docs/native.md`, what
becomes of a damaged one): `program_facts` reads it once for what the
check works out besides (`Function.maxstack` and `reads_closure`, and
`Program`'s `reruns`, `suspends`, `apply_amax` and `apply_nmax`), an
instruction at a time by the same function as the check (`facts_of`,
`isa_regs.c`).
`--check-bytecode` has it checked, and holds what the check found of any
program to what `program_facts` reads. Where the driver first makes the
program's tables `nat_load` reads the table it carries in place of an
image's file (`VMShared.linked`): the code runs where it was linked, nothing
copied, and the slots are filled in the executable's bss; the program's
hash is not checked, the two having been linked together. The JIT's region
is the executable's own (`jit_region_init`), within a direct jump's reach
of the native code -- a region the system gives is anywhere in the
address space -- so that tier 2's code calls native code as it does under
`runevm --native`. Everything else of `runevm --native` holds of it: not
with `--jit=off` or `--jit-stress`, an image of the run refused
(`EBUSY`), `--count` the interpreter's alone. A world it is started with
(`RUNEVM_OPTIONS=--restore`) keeps the native code where it is of the same
program (`linked_same`) and that code gives
no results in registers (the table's flag 1, which `runevm --native`
refuses there). Otherwise it runs without the native code, as does a world
that `Runtime.restore` brings into the process, of whatever program, which
may be saved and forked as under `runevm`. The oracle `exe` of `tests/runner/oracles.sml` (the tag
`test-register-native`) holds `examples/hello.sml`, `tests/perf` and
`tests/aot` made so to the output, exit status and messages they have
under `runevm`, the executable's headers to `readelf` and `llvm-readobj`
and to the hardening above, and the link to running with no `as`, `ld` or
`cc` on the path; `tests/lib/link` the linker by itself; and `make
test-install` an installed `rune` to making one.

**What a debugger, a profiler and an unwinder read** (M17, D33 A), which
the back end makes of what it knows of its code (`NativeEmit`'s rows and
depths, `NativeObject` by `BinfmtDwarf`) and `lib/link` puts together with
the runtime's own:

* **`.symtab`**: a local symbol for each function, its name (white space
  made `_`) and its index, `List.go#13`, from the place that every call of it
  passes to its end; one for what is before that place, which takes the
  arguments of a call by the VM's protocol from its frame,
  `List.go#13.entry`; the shared stubs `rune_native_sync` and
  `rune_native_reload`; and every symbol of the C it is linked with. `perf`,
  `nm` and `objdump` name SML functions by them.
* **`.eh_frame`**: the C frames. The code runs in the frame of the enter
  stub, where C's registers are kept and whose caller's frame begins 64 bytes
  above `rsp` (`as_stub_enter`, `asm_x64.c`). Functions that follow each
  other and leave the machine stack's pointer alone share an entry; one that
  moves it (the reals kept across a slow path's call into C, the register a
  division pushes) has its own, from where `.debug_info` has it begin (lldb
  counts from there), which says from where to where. The two stubs are
  called and have entries of their own. So `perf --call-graph=dwarf` and
  libgcc's unwinder get from any instruction of a function, and from the C it
  calls, to `jit_run` and `main`; not to the SML functions between, whose
  frames are in the value stack. The JIT's region has one entry, the same for
  all of it: right for tier 2's code and for the stub that returns to C, not
  within the stubs that enter and leave the region nor in the C the return
  barrier's calls, which keeps registers on the stack.
* **`.debug_frame`**: every SML frame, for debuggers (`NativeObject`,
  `walkOf`): the walk of `isa_regs.c` (`read_header`) as DWARF expressions,
  over the fields that `NativeLayout` names. A frame's caller is what its
  return word says: a landing, in native code or the JIT's; the word the
  return barrier keeps (`VM.barrier_word`); or, where it is `VMShared.ret_word`, by
  the info word, an interpreted function at a pc or, below the outermost,
  C. How far the caller's base is below, its registers and the header, is in
  no table: the code says it, by the instruction that takes it off the base,
  the first at every landing, and at a call's jump by the one before it,
  which adds it (`select.sml`, `callK` and `closureCall`, keep it so; in the
  JIT's code the landing's alone, `call_landing`). So these entries are as
  few as `.eh_frame`'s. In the region the walk goes wrong for the length of
  a stub that enters or leaves it and of a reload of `r14` (`ms_reload`), and
  in all code between C's moving the stack and the reload. The CFA of a frame is its base's negative, twice that
  on AArch64: higher the further out, as gdb wants, distinct for each, and a
  multiple of 16 there, as lldb wants.
  An interpreted function has no code to be at. Its frame's address is its
  pc's in a run of `.bss` as long as the bytecode (on AArch64 four times that:
  lldb wants an address of code to be a multiple of 4), which nothing else
  uses, and a second compilation unit has the names and the lines of the functions
  without native code there; what the runtime adds to the program, as a unit
  is loaded (`<apply K R>`), is `rune_apply`.
  The outermost frame's caller is a piece of `.text` that nothing runs, with
  `.eh_frame`'s rule: its name for a debugger is `rune_native_entered` and its
  symbol `__morestack`, the one name whose frame gdb lets lie further in than
  the one before it, which is so where the walk goes from the value stack back
  to the machine's. The region has a symbol, `rune_jit`, since what it holds
  has none.
  gdb takes these where both tables have an entry that begins at one place
  (`dwarf2/frame.c`); lldb for a caller, but for the function a thread has
  stopped in it takes the first entry of `.eh_frame` (`FuncUnwinders.cpp`),
  so they stand there too, before its own of the same places, and the search
  table `lib/link` makes, `.eh_frame_hdr`, has the last of the entries of a
  place. What unwinds at run time looks there. (They are also what is left of
  the walk after `strip -g`.)
* **DWARF 4**: `.debug_line`, a row where the code's position changes, file,
  line and column as the bytecode's line table has them (an inlined
  function's code is of its own source; code of no position, and what a
  function does before the place every call of it passes, is of line 0, and
  of the file of the row before, since gdb leaves the lines of that file
  open where line 0 is of another). A function begins where it is declared,
  as in the bytecode's table (`docs/ir.md`, *Positions*). The row there is
  written twice, the second time with `prologue_end`, since lldb, and gdb on
  AArch64, else put a breakpoint on the name where the line changes, which
  may be past a branch (two rows of one place say it to a gdb before 15);
  and `.debug_info`, a compilation unit, named after the program's last
  file and with the directory the compiler ran in, which its files' names
  are relative to, and in it each function, by its symbol's name, from the
  place every call passes, so that a breakpoint on a name or a line is
  reached however the function is called. Its symbol is at the same place:
  gdb and lldb take one at another for a second function of the name, and
  stop at both. There are no variables (F9).

`strip` takes away all but `.eh_frame`; `strip -g` DWARF alone, `.debug_frame`
with it.
`tests/runner/nativechecks.sml` (`native/exe`) holds the lines at every
landing to the bytecode's at the pc a trace would read there, the reading of
the line table by `llvm-dwarfdump` to `readelf`'s and `addr2line`'s, the
frames' ranges to the functions', all of it to `llvm-dwarfdump --verify`,
each function's symbol to its place in `.debug_info` and in the line table,
and gdb and lldb to one place for a function's name, at its own first line,
and to stopping at a line, at a function's name and in the runtime's C with
every frame below by name and line, where all functions are native, where one
is interpreted and where that one is tier 2's; gdb also at each instruction
of a function that moves the machine stack's pointer.
`tests/lib/native/object.sml` does the walk's expressions itself, over a stack
of every kind of frame, for both machines.

**For Windows** (M20): `rune --native=x86_64-windows -o PROG.exe` makes the
same of a program for Windows on x86-64, on Linux as on Windows, where it is
what `--native` alone makes. The runtime it is linked with is in the
directory `x86_64-windows` of `--runtime`'s (`build/x86_64-windows`; `make
native-runtime-windows`, by mingw-w64).

* **The code** differs in its calls into C alone (`NativeTarget.windows`):
  the convention's registers for the arguments, `rsi`, `rdi` and `xmm6` to
  `xmm15` not kept across a slow path's call, since C keeps them, and the
  machine stack's pointer never moved: the enter stub's frame has the room
  a callee is given and that of the registers kept (*Tier 2*, Windows). An
  image (`P.nat`) says by its flag 2 which convention it follows, and
  `runevm --native` refuses the other's. The VM's layout is one on both.
* **The object** is COFF: `.text`; `.rdata`, `.rodata`'s bytes; `.bss` the
  slots; `.jit` the JIT's region; and the unwind data below.
* **`lib/link`'s `PeLink`** links it, as `ElfLink` does for Linux, from two
  files. `librunevm.a` is `bin/runevm.exe`'s runtime with the main of a
  program linked in, and what mingw-w64's compiler adds to a program: the
  start file and the members of `libmingw32`, `libmingwex`, `libmsvcrt` and
  `libgcc` that the runtime needs, without their debug information.
  `native-link.txt` is the table of its imports, each function with its DLL
  and the DLL's name for it, as mingw's linker bound them when the runtime
  was built (`scripts/native-link-windows.sh`): a link reads no import
  library and no linker script.
* **The result** is a PE32+ console program that imports from Windows' own
  DLLs alone. It may be loaded anywhere (`DYNAMIC_BASE`,
  `HIGH_ENTROPY_VA`), no section is writable and executable, its import
  slots are read-only once it is loaded, and it has no time or checksum, so
  that the same program makes the same bytes. The JIT's region is the
  section `.jit`, in reach of the code and known to the unwinder, and Windows
  maps nothing else in the place of a section: so it is mapped once, not twice as
  under `bin/runevm.exe` (*The region*), and its pages change their
  protection as code is added.
* **Unwinding.** `.pdata` has one `RUNTIME_FUNCTION` for the code of all
  the functions, and one for the JIT's region, both with the enter stub's
  frame as their `UNWIND_INFO` (`.xdata`): eight registers pushed, 232
  bytes, `xmm6` to `xmm15` from 64 bytes up. No prologue is described, for
  the code is entered with the frame made. The two stubs that syncs and
  reloads call have no entry, which is how Windows is told that a
  function's caller is where `rsp` points. So Windows' unwinder, and a
  debugger that uses it, walks from the runtime's C through the SML code it
  was called from to `jit_run`, `main` and the start code; as `.eh_frame`
  does on Linux it shows the innermost SML function alone, and
  `.debug_frame`, which is there too, every one to gdb and lldb (gdb asks it
  first, then `.pdata`). An exception raised in C inside
  such a call (an access violation, `RaiseException`) is dispatched by the
  same walk: it finds no handler in SML code, whose entries name none, and
  goes on to the C runtime's in the start code, which ends the process as
  it ends `runevm.exe`'s. SML's own exceptions never take that way. It is
  wrong at three places: within the enter and leave stubs; in the C that
  the return barrier calls, with registers on the stack; and, if the
  program is stopped at just that instruction, at a jump through a slot (`jmp
  *slot`), which the unwinder takes for the end of a function that has
  taken its frame down.
* **DWARF** is in the executable's `.debug_*` sections, as gdb and lldb
  read it in mingw's programs, and the symbols in COFF's table. There is no
  CodeView (F9): Visual Studio sees the unwind data and no names.

`tests/runner/windowschecks.sml` (`windows/exe`, in the tier
`test-windows`) holds `tests/aot`, `tests/perf` and `tests/lang` made so to
what the VM prints here, the headers to `llvm-readobj`, the walk to Windows' own
(`tests/windows/unwind.c`), and the compiler made so to compiling itself to
the bytes of `bin/rune.rbc`.

**For AArch64** (M21): `rune --native=aarch64-linux -o PROG` makes the same of
a program for Linux on AArch64, on x86-64 as on such a machine, where it is
what `--native` alone makes. The runtime it is linked with is in the
directory `aarch64-linux` of `--runtime`'s (`build/aarch64-linux`; `make
native-runtime-aarch64`, by the machine's own compiler or, elsewhere, by the
cross toolchain of `bin/runevm-aarch64`).

* **The object** is ELF, its relocations AArch64's, and it has no
  `.note.gnu.property`: the code marks no landing for branch target
  identification. Its JIT's region is on a page of 64 KB, the largest such a
  machine may have.
* **`lib/link`'s `ElfLink`** links it, told by the first object's header
  which machine it is for: AArch64's relocations (`A64.relocate`), a call
  into a shared library through a stub of four instructions, thread-local
  storage by the local-exec model alone, no relocation that copies a shared
  library's datum, the segments on pages of 64 KB. The global offset table
  is left as the objects ask for it, and a program whose calls do not reach
  (128 MB either way) is refused. It does not mend the erratum 843419 of
  early Cortex-A53s (an `adrp` in the last two words of a page of 4 KB, and
  a load or store by its register soon after), which GNU `ld` does where
  gcc asks it to.
* **The archive** calls the shared libraries through those stubs (there is no
  `-fno-plt`), and asks libgcc for nothing: its atomics are in line
  (`-mno-outline-atomics`), and `start.c` has the `__clear_cache` that the JIT
  calls. Where the C compiler guards its frames unasked, as Ubuntu's gcc
  does (`-fstack-protector-strong`), the guard is a datum of the dynamic
  loader's, `__stack_chk_guard`: the loader is then among the libraries
  needed, and the guard read by its slot.
* **`.eh_frame`** says that the caller's frame begins 160 bytes above `sp`
  (`as_stub_enter`, `asm_a64.c`) and where C's registers are kept below it;
  a stub that the functions call has its return address in `x30`.
  `.debug_frame` is as x86-64's, of a base in `x22`.

The oracle `exe-aarch64` holds `tests/aot`, `tests/perf`, the examples and the
compiler compiling itself, made so, to what the VM prints and makes here.

## The targets: what a machine must provide (M12)

The emitters, the macro-assembler and the compiler are written over the
*portable assembler* (`runtime/register/jit/asm.h`) alone -- `make test-register-jit`
holds them to naming no encoder -- and a target is one implementation
of it over its encoder: x86-64 in `asm_x64.c` over `x64.c`, aarch64 in
`asm_a64.c` over `a64.c` (each encoder tested against the bytes
`llvm-mc` gives, `tests/register/x64_test.c` and `a64_test.c`). Both encoders
stop emitting, recording references and patching labels after allocation failure,
and check patch offsets against the emitted buffer. `x64_fail_test.c` and
`a64_fail_test.c` fail every allocation in a workload with a moving
allocator, then finish and destroy it; they also fail a table word at the
buffer's end with forward and already bound labels. The AArch64 encoder
uses a single array of references, so it has no paired-reallocation
ownership to keep, but its table patches need the same failure guards.
Trampoline padding also stops on failure; otherwise its alignment loop,
or the Windows x86-64 trailing padding loop, can wait forever for a failed
buffer to grow. Both allocation fixtures cover these paths too.
What the implementation gives:

* **The registers**, under the portable names: the three the code keeps
  (`R_VM`, `R_BASER`, `R_COUNT`; and `R_BASEI`, the allocation pointer
  since native-frames.md's M8), seven scratch registers
  (`R_S0`, the return value of a call into C, to `R_S6`) and two
  floating (`F_S0`, `F_S1`); and tier 2's homes, which have no names
  but a table by the convention of the calls into C: `as_home_g` and
  `as_home_f` give the kth, `as_keeps_g` and `as_keeps_f` say what a
  call into C keeps. x86-64 keeps `r13`, `r14`, `r15` and `rbp`; its
  homes are `rbx`, `r12`, `rsi`, `rdi`, `r10`, `r9` and `xmm2` to
  `xmm15` (on Windows from `xmm6`); its scratch `rax`, `rcx`, `rdx`,
  `r8` to `r11`, `xmm0`, `xmm1` -- sixteen registers for seventeen
  roles, so `R_S4` and `R_S5` are the last two homes, and an emitter
  names them (and `R_H1`, `R_H2`: `rsi`, `rdi`) as scratch only where
  no home is live any more. aarch64 keeps `x19`, `x21` to `x23`; its
  homes are `x24` to `x26`, `x20`, `x28`, `x27`, then `x15` and `x4`
  to `x8`, and `v8` to `v31`, then `v2` to `v7`; its scratch `x0`,
  `x9` to `x14`, `v0`, `v1`, with `x16` the encoder's own and `x17`
  the assembler's. The VM has a cell for each of the machine's
  registers, by its number, where a home waits across the helper that
  boxes (`jit_gspill`, `jit_fspill`).
* **The operations**, with x86-64's meanings where the machines differ:
  `add`, `sub`, `cmp`, `test` and `neg` set the flags a `jcc` or `setcc`
  reads, and nothing else promises to (an emitter that wants the sign
  of an `xor` tests it); the bytes of a register in the other order are
  `as_bswap` (`bswap`, `rev`: M5's order of strings); a multiply that may overflow is one operation
  with its jump (`as_mul_jo`: `imul` and `jo`, or `mul`, `smulh` and a
  compare); a word that fibers share (`Atomic`) is exchanged with a
  register, and compared with `R_S0` and stored, in one step each
  (`as_xchg_mr` and `as_cas_mr`: `xchg` and `lock cmpxchg`; and
  `as_cas16_mr`, of the 16 bits of a header that say a suspension's state;
  on aarch64 plain loads and stores, right for the one worker a VM has there, and
  `swpal`, `casal`, `casalh` and, for the loads, `ldar` are what several would
  need: concurrent-runtime's D4 and D47); a divide gives the quotient in `R_S0` and the remainder in
  `R_S2` (`cqo` and `idiv`, or `sdiv` and `msub`), and the high half
  of a product `R_S2` too (`as_smulhi` and `as_umulhi`: the one-operand
  `imul` and `mul`, which take `rax` and leave the low half there, or
  `smulh` and `umulh`); a shift by a
  register takes the count in `R_S1`; a comparison of reals is read
  by `CC_FA`, `CC_FAE` and `CC_FE`, which are false on a NaN on every
  target (`ja` and `jae` after `ucomisd`, and `setcc` with the parity
  bit for equality; `gt`, `ge` and `eq` after `fcmp`); a memory operand
  is `[base + disp]`, or with an index for `lea` and the 16-byte moves,
  and the aarch64 side puts an offset or an immediate the instruction
  cannot hold in its own register first; a push moves the stack by 16
  on both, so it stays aligned; a table of 32-bit offsets is jumped
  through the same way (`as_ld32sx`), and a jump to an address in memory
  is `as_jmp_m` (`jmp [m]`, or a load into the aarch64 side's own
  register and `br`).
* **The conventions**: the enter stub's saving of what C keeps and its
  taking of the VM and the address to go to (`as_stub_enter`), the
  leave stub (`as_stub_leave`), the register of the i-th argument of
  a call into C (`as_arg`) and the call (`as_call_c`: through `rax`,
  or `blr x16`); the trampoline
  (`as_trampoline`: the VM moved into argument 0, then a jump through
  the helper's address beside it), which compiled code calls directly
  (`as_call_to`: a `call rel32`, five bytes, or a `bl`), where the long
  way is fifteen bytes, and five or six instructions on
  aarch64. On aarch64 every general home is a callee-saved register,
  so a call into C keeps it: the code writes it back where a sync
  wants the slot exact, and does not load it again (`as_keeps_g`).
* **The system**: memory for code (*The region*) and the
  instruction-cache flush, asked for the address the code runs at
  (`sys_code_flush`, `__builtin___clear_cache`, which x86-64 needs not).

`bin/runevm-aarch64` is the register VM built for aarch64 with its
JIT (`make portability`, clang with the arm64 cross packages, run by
`qemu-aarch64`); `make test-portability` runs `tests/lang`, the Basis
suite and the JIT's oracle on it, so every mode of the JIT is held to
the interpreter's output and counts on the second target as on the
first, and the steps of a division by a constant against C's division
(`tests/register/divconst_test.c`, built for aarch64).

## Calls into C: the transition, and the FFI's

Native code calls into C in one way, wherever it does (`masm.c`, `ms_sync`,
`ms_call`, `ms_reload`), and this is the sequence a foreign function
call will take too (docs/plans/jit.md, *Prerequisites and flags*, the
FFI):

1. **`SYNC`:** the VM is made exact where C can look -- `vm->pc` the pc
   after the instruction (what a trace, an error and an image would
   name), `vm->sp` the frame's base plus its registers plus what the
   instruction has pushed, `vm->instructions` the count, `vm->fp` and
   `vm->func` the frame's base, from `r14`, and its function (since
   performance M6 the code keeps its frame in a register alone). The
   frames below are exact in the stack, each header written by its
   caller (native-frames.md, M4).
2. **The arguments:** the VM in argument 0, the rest in the convention's
   registers (`ms_arg`); a `Value` never crosses the ABI by value, only
   by its register number or a pointer, since the two conventions pass a
   16-byte struct differently.
3. **The call:** a direct call of the helper's trampoline at the start
   of the region, which puts the VM in argument 0 and goes on through
   the helper's absolute address (the code and the runtime may be
   anywhere in the address space; Windows puts them far apart); a
   helper without one, the same in line (`as_call_c`). The machine
   stack is aligned by the enter stub, whose frame has the room that
   Windows's convention gives a callee, and holds nothing else.
4. **What C may do:** allocate and so collect (every register of the
   frame that runs is a root, since every value is in its slot), grow the value stack (which moves
   it), push and pop frames, raise (which pops frames and handlers and
   leaves the handler's frame on top), change the program
   (`Runtime.restore`) or end the process. A helper that does none of
   these -- compares two strings -- is called with
   nothing synced or reloaded (M7), and says so where it is declared; a
   function of the C library on reals (`sin` and the like) is called
   so too, the VM not its argument (`ms_call_pure`). What it may not do is run
   bytecode: a helper never calls the loop or native code (no nesting;
   *The driver*), and a foreign function that calls back into SML is the
   one thing this sequence does not give (the FFI's decision, before M9).
5. **`RELOAD`:** the stack, the frame's base and its registers taken back
   from the VM. Nothing that pointed into the heap or the stack before
   the call is used after it; what the code needs it loads again from a
   slot.
6. **The answer:** a helper that may have changed what runs next (a
   raise into another frame's handler, a call, a primitive that made the
   program another) answers with where to go: an address to jump to, or
   a code the driver takes (`RUN_INTERP`, `RUN_STAY`, `RUN_NATIVE`, `RUN_HALT`)
   through the leave stub.

## What the compiler says beside the code

The register bytecode's representations section (docs/bytecode.md; the
compiler-runtime contract of docs/plans/jit.md, M8) says, per function,
its arity, what each register holds -- one representation per register,
since the compiler shares a register only among values of one -- its
blocks with their parameters' registers, and its loop heads; the loader
(`runtime/loader.c`) reads it into the `Function`, the register set's checker
(`runtime/register/isa_regs.c`) holds it to the code, an image carries it. Tier 1
reads none of it; tier 2 (M9) is its reader: a register whose
representation is an int, a word or a real can live in a machine register
without a tag test, one in the heap can be dereferenced without a kind
test, and the blocks and loops give the control-flow graph back.

## Images

An image (`runtime/image.c`) is in bytecode terms and shared with `runevm-stack`, with
the register instruction set's fingerprint in its magic. The places a
program resumes at are the `RESULT` after a `PRIMPUSH` (`rt_save`,
`rt_restore`, `posix_fork`, which leave their result on the stack) and,
for each frame, the `RESULT` after its call. A resumed VM enters
`vm_loop`, which makes room for its frames first. The frames of an image
carry no native return address and its handlers no native code, so each
runs interpreted until it returns or is unwound, and what it calls runs
at its own tier; entering a resumed frame's code at its resume point is
the table of pc to address, M6. Under `--jit=all` `make test-register-jit`
holds `--restore`, `Runtime.restore` and the emulated fork to the
interpreter's output and counts. A frame's closure may be a suspension,
evaluated or not, and an image writes unit for the fields of an object the
collector does not follow (an indirection's but its first, a suspension's
under evaluation), which may point to what is gone (`put_object`); the
kernel `tests/thunks/image.sml` saves from inside a suspension's code and
goes on there when restored (`tests/runner/thunks.sml`).

## What is measured, and how

`runevm --count` counts instructions executed and bytes and objects
allocated, and `make perf-check` holds them to `tests/perf/*.budget`.
Cycles are `bin/rune-measure perf-cycles`, whose configuration `rune` is this VM
as shipped (docs/plans/jit.md, *Measuring*; docs/performance.md).
`--jit-dump=DIR` (docs/plans/performance.md, M1; `jit/dump.c`) writes the
code of every function compiled, as placed, and what each part of it is
for: the bytecode instruction it does and its *role* -- the instruction's
own work, or what the protocol around it costs: the count of a run, the
poll, a call's write-back of the homes, its arguments, its room checks,
its frame's header and its jump, the fill with unit, a landing, a return, a
slow path, the VM made exact for C, a closure's lookup, a pointer loaded
from its slot, a tag test, an allocation (`MsRole`, `masm.h`). The
macro-assembler keeps the marks where the role changes (`ms_role`,
`ms_mark_pc`) when the dump asks for them, and nothing else; an emitter
that adds a part of the protocol says its role, so that the dump keeps
telling what a call, a return or a primitive costs. `bin/rune-measure jit-dump`
disassembles the code with each machine instruction's role, and counts
the instructions callgrind saw by role (the cost of a call is the
difference of two runs, per call); the same directory holds perf's
jitdump of the code, so that `perf record -k mono`, `perf inject --jit`
and `perf annotate` read it. `make test-register-jit` holds the dump to
its format (`tests/runner/jitdumpcheck.sml`).
`make test-register-jit` (`bin/rune-test run 'tag:test-register-jit'`; in
the level campaign, a part of it in the milestone) runs `tests/lang` and the Basis
Library suite with every function given to the JIT (`--jit=all`), holds
every program of `tests/lang` and `tests/perf` and the primitives' edge
cases to the same output and `--count` in both modes and every
instruction to occurring in them (the oracle `jit` of `tests/runner/oracles.sml`), runs
`--jit-check`, and a recursion 200,000 deep under a machine stack of 1
MB; `make test-stress`, `make test-register-asan` and `make test-windows` run
the suites under the JIT as well.
`make test-register` (`bin/rune-test run 'tag:test-register'`; in the
level campaign, most of it in the milestone) runs `tests/lang` on it, holds every
program's allocation and the compiler's own output to `runevm-stack`'s and the
primitives of `fastprim.h` to their edge cases (the oracle `register` of `tests/runner/oracles.sml`),
and runs the Basis Library suite; `make test-register-asan` and `make
test-stress` run `tests/lang` with the sanitisers and with a collection
every 101st allocation; `make test-windows` and `make test-portability`
run the suites on the other machines' builds.

## Optional IntInf arithmetic

The register VM can link `runtime/intinf.c` with GMP ahead of the shared
GMP-free archive. SML dispatch reads the current VM's capability on each
large operation; every tier calls the same generated primitives. Values and
images contain canonical small integers or immutable magnitude bytes, with
no GMP pointers. GMP objects are scoped to a primitive call and its allocator
is separately budgeted. See `docs/runtime.md` and `docs/plans/gmp.md`. Count
comparisons across stack, native and register engines force SML; comparisons
across register tiers also run separately with GMP.


Cross builds select a separately checked GMP prefix for each ABI. Build
availability changes no primitive identity or bytecode fingerprint. Image
format 14 keeps only canonical Rune values, finite arithmetic limits, and
fork policy; a saved world's backend is selected by the restoring VM.
The cross-platform arithmetic suite compares counts within each backend,
with distinct records for GMP's native allocations and conversion costs.

## Foreign callback delimiters

A synchronous callback enters `vm_callback_loop`, the plain interpreter with
no `JitProgram`. Its root frame's RET returns to an explicit delimiter before
reading its parked caller's return word. No callback compiles, tiers up,
invalidates code, changes executable pages, enters native code, or calls the
ordinary `vm_loop` driver. Nested foreign calls may open another bounded
callback scope. Suspended native frames retain exact GC live masks by frame
identity; stack and frame relocation restore native safepoint addresses by
index. A function with native code made ahead of time is interpreted in a
callback, in a frame of the bytecode's size: its table of live slots is
that code's, so every register of such a frame is a root
(`vm_frame_slots`). See
[the callback contract](../../docs/ffi/callbacks.md).
