# Native code

`rune --native` makes machine code of a whole program ahead of time, for the
machine it runs on or for the one that `--native=TARGET` names (*The
targets*). With `-o P.rbc` the code goes into an image beside the program,
`P.nat`, which `runevm --native P.rbc` runs; with `-o PROG`, any other name,
the program, its code and the register VM go into an executable:

```sh
rune --native fib.sml -o fib          # an executable
./fib
rune --native fib.sml -o fib.rbc      # fib.rbc and fib.nat
runevm --native fib.rbc
rune --native=x86_64-windows fib.sml -o fib.exe
```

No assembler, linker or C compiler is run for either, and no file of one is
read. This page is what native code is and does, where its parts are, and what
has to change together. How a program sees it is under *Native code made ahead
of time* in [runtime.md](runtime.md); the register VM's side is in
`runtime/register/README.md` (*Native code made ahead of time*, *Native
executables*); the back end's stages are in [ir.md](ir.md) (*The native back
end*); and why it is so is
[plans/performance/ir-and-optimization.md](plans/performance/ir-and-optimization.md).

It took the place of `runeopt`, which translated the stack bytecode an
instruction at a time into the text of an assembler, and needed `as` and `cc`
where it ran ([plans/codegen.md](plans/codegen.md)). The stack bytecode and
`runevm-stack`, the portable interpreter, stay.

## The targets

| `TARGET` | What it makes | The runtime it links | Run by the tests |
|---|---|---|---|
| `x86_64-linux` | an ELF executable for Linux on x86-64 | `make native-runtime`, part of `make` there | here (`native/*`, `aot/*`, `exe/*`, `lang/native*`) |
| `x86_64-windows` | a PE32+ executable for Windows on x86-64 | `make native-runtime-windows`, by mingw-w64 | on Windows (`windows/exe/*`, `make test-windows`) |
| `aarch64-linux` | an ELF executable for Linux on AArch64 | `make native-runtime-aarch64`, by the machine's compiler or a cross one | under qemu or on such a machine (`aot-aarch64/*`, `exe-aarch64/*`, `make test-portability`) |

Every target is to be had on every machine that runs `rune`: the code is the
same whichever makes it. `--native` alone is the target of the machine the
compiler runs on. An image (`P.nat`) is for the VM of its target, which
refuses another's. What each target has of its own -- the calls into C, the
object, the link, what a debugger and an unwinder are told -- is in
`runtime/register/README.md`: *Native code made ahead of time*, *For AArch64*,
and *Native executables*, *For Windows* and *For AArch64*. What follows holds
of all three but where it names one.

## Another engine

Native code is an engine of the register VM, beside its interpreter and its
JIT, not a runtime of its own. A program that has it also has its bytecode,
whole: a function the back end leaves (`RUNE_NATIVE_STATS=2` says why of each)
runs as it does under `runevm`, tiering up to the JIT, and the engines call
each other. The functions that the VM adds to a program as it loads it -- those
of a call's general path and the one that a fiber begins in -- the compiler
puts into a program that has native code, which has code for them too
([ir.md](ir.md), *The native back end*). So the collector, traces, exceptions, the foreign interface and
every primitive are the VM's, and a program prints, raises, traces and exits as
it does under `runevm`.

* **Frames** are in the VM's value stack, laid out as tier 2's: the collector
  and a trace walk them as they walk any other. A value that lives across a
  call is in its slot there; no heap pointer is in a machine register across
  a call into C that may collect. The code tells the collector which slots
  hold a live value, at each call it waits for and at each call into C it
  runs in: a word of the first 64, and in a frame of more the set of the
  others, which the image has by the frame's pc (`NativeImage.sync`). A dead
  slot is no root, however large the frame.
* **Registers:** on x86-64 `r13` holds the VM, `r14` the frame, `rbp` the
  allocation pointer; AArch64 has registers of its own for them. The rest are
  allocated in each function.
* **Calls** between native functions pass up to six arguments in registers
  (eight on AArch64), and results past the first too where every caller is native. Any other call
  goes by the VM's protocol, through its table of calls. Calls and returns
  are jumps: SML code leaves nothing on the machine stack from one call to
  the next.
* **The runtime's sequences** -- tagging, overflow, allocation, the write
  barrier, an array's element, a real's word -- are those of the JIT's
  macro-assembler, generated from its C (*Keeping it in step*).
* **Fibers** give the worker to each other in native code as in the JIT's
  (*Fibers*, below), in a program that can have more than one. With several
  workers (`runevm --workers=N`, [runtime.md](runtime.md), *Compiled code*) the
  code is the same: a poll and an allocation that finds no room are where a
  worker stands while another collects, a slot of a primitive that touches more
  than the heap holds C that takes the scheduler's lock for it (`nat_many`,
  `runtime/register/jit/aot.c`), the switch between fibers is made in C, and
  a store into an object that exists keeps what it overwrites in the worker's log
  first, out of line (`NS.log`), behind the one test that every such store has
  (`NS.needUnmarked`); while a cycle marks, and where the log is full, the store is C's.
* **Cells that fibers share** (`Atomic`, [ir.md](ir.md), *What fibers share*)
  are read by one load and written by one locked instruction (`xchg`,
  `lock cmpxchg`), the barrier before it, as at tier 2; on AArch64 by plain
  loads and stores, which is right while a VM there has one worker.
* **Division by a constant** divides nothing, as at tier 2: a power of two is a
  shift or a mask, and any other divisor the high half of a product with a
  number the compiler works out (`lib/native/backend/divide.sml`). This is so
  of `div`, `mod`, `quot` and `rem` of `int` and `Int64.int`, `div` and `mod`
  of `word` and `Word64.word`, and `IntInf`'s `quot` and `rem` of small
  numbers. By an `int` or a `word` that is no constant the machine divides
  (`idiv`, `sdiv`), after a test for 0 and ~1, by which the primitive does, in
  C, since it may raise; but `mod` by a power of two, as the size of a hash
  table often is, takes the low bits, a test and a mask for the division, on
  both machines as at tier 2. The primitive divides also by any other
  `Int64.int` or `Word64.word`.
* **A match on many cases** goes through a table where the bytecode's does
  (`SWITCH`, `SWITCHINT`, `SWITCHWORD`), as in the JIT's code: the compiler
  judges once, as it makes `Low` ([ir.md](ir.md)), whether a table is worth its
  holes. The exception, in both, is a table of two to four cases, which are
  compared one after the other, since the one jump through a table is
  mispredicted more often.
* **Tests of constructors** ask no more than the datatype leaves open, where
  `Low` says what it has ([ir.md](ir.md), *Low*): a constant is compared with
  its word alone; an object is told by a test for a pointer where the
  datatype has constants too, and by the tag in its header where it has other
  objects. A `SWITCH` tests for a pointer where the datatype has both kinds,
  and tells the constants apart by the word and the objects by the header,
  each by comparisons or a table of its own, and where every constructor of a
  kind is a case the last needs no comparison and the table no test of its
  ends. Where `Low` says nothing, every test asks for a pointer, as the
  JIT's do. What `Low`
  says is trusted: a constant said to be an object would be read as an
  address, so lint level 1 holds it to the datatype's own table
  (`LowShapes`), and the back end's verifier, at level 2, holds each case to
  an entry of one of the switch's tables or a jump of its code.

## What differs from runevm

* **Counting.** Native code counts no instructions: `--count` and
  `Runtime.stats` give what the interpreter ran. The bytes and the objects
  allocated are counted.
* **Images.** A run with native code writes no image: `Runtime.save` and the
  emulated fork (`--emulate-fork`) fail with `EBUSY`, since its frames are not
  the bytecode's. It reads one: an executable started with
  `RUNEVM_OPTIONS="--restore FILE"` carries on the image of a VM, in native
  code where the image is of its own program and that code gives no results in
  registers, else in the JIT; and `Runtime.restore` in a run with native code
  becomes the other world, of whatever program, which runs without native code
  from there on and may be saved again.
* **No debugger of Rune's:** the REPL and the debug adapter run programs
  without native code. gdb and lldb debug an executable (*Debug
  information*).
* **A slice counts polls.** Under `--slice=N`
  ([runtime.md](runtime.md), *Turns*) a fiber's turn ends at its `N`th poll
  that native code makes, since no instruction is counted: a schedule that
  every run has again, and another one than `runevm`'s.
* **Not with some options** of the JIT's, which native code refuses:
  `--jit=off`, `--jit-stress` and `--jit-returns=call`.

## What is left

Nearly every program runs in its native code alone. What of one does not, the
register VM runs (*Another engine*):

* **A function that the back end leaves:** one that makes, evaluates or ends a
  suspension, which it has no code for yet. Suspensions come from Haskell's
  front end ([rhc.md](rhc.md)), and of the programs in SML only from tests
  that name their primitives by `_prim`.
* **Code that the runtime makes for itself,** a few instructions of bytecode
  between functions that are native: what calls a function from C; the
  handlers that run after an exception that nothing catches; and, where the
  first spawn of a program is in a unit that it loads, what a fiber begins in
  (*Fibers*).

`RUNE_NATIVE_STATS=2` has the compiler say how many functions it made, and why
it left each of the others; `--count` has a run with native code say how many
instructions it interpreted, and `--jit-stats` how many functions the JIT
compiled. `tests/native-left.txt` has the three numbers, and why, of each
program of `tests/lang`, `tests/perf`, `tests/aot` and `tests/fibers` that has
one of them above nought, and would have the first of a project of `examples`,
of which none has one; the oracles `aot` and `levels` and the tests
`native-left/*` ask each program for them, and fail where a program has more
than the list says, or nothing where the list says something. So the list gets
shorter only, and `bin/rune-test native-left` prints it as it would have to be
([testing.md](testing.md), *Expectations*).

## Interrupts and limits

Native code looks at the user's interrupt (`Runtime.catchInterrupt`) and at
the limits a program catches (`Runtime.catchStackLimit`,
`Runtime.catchHeapLimit`) where the other engines do: at a call, and, for the
interrupt, in every loop ([runtime.md](runtime.md), *Interrupts*, *Limits a
program catches*). It costs next to nothing: a call's look is its check of the
stack's room and an allocation's is its compare with the allocation's limit,
both of which an interrupt sets to 0; only a loop that neither calls nor
allocates tests the interrupt's flag of its own. Where the look goes on, as
under `Runtime.maskInterrupt`, the code goes on with what it had in its
registers: the call into C keeps what is read after the look, the values that
the jump itself moves or tests among it.

## Fibers

A program that can have more than one fiber ([runtime.md](runtime.md),
*Fibers*) is *made for fibers*: its bytecode, that of the units it was linked
with as well, names `fiber_spawn`, or `rt_link`, by which
a unit that does may come in while it runs
(`NativeBackend.spawns`; flag 16 of the image). It is a
program's property and not a unit's, decided where all of its code is known: a
unit from a store, whose functions are the JIT's, has no native code to be made
otherwise. The code of any other program has nothing of what follows, and
`RUNE_NATIVE_FIBERS=1` makes any program so, for a test and for what it costs.

* **A frame waits at a landing, whatever it waits for.** A call into C that may
  give the worker to another fiber -- of a primitive whose effect is
  `Switches` (`src/isa/prims.sml`, from which `Prims.switches` is generated),
  and of a poll's slow path at a call and at a jump back -- is made as a call
  is: what lives across it is in the frame's slots or right above the frame
  (`leaves`, `lib/native/backend/emit.sml`), a real there as two words that are
  no pointers. C is told where the code goes on, a landing right behind the
  call, with a pc of its own by which the collector finds the slots live
  there; `fiber_leaves` (`runtime/fiber.c`) makes that the fiber's
  `Fiber.at`, and whoever runs the fiber next goes there, from native code,
  from the JIT's or from the interpreter. A primitive's result is above the
  frame, where its first argument was.
* **A fiber begins in native code**: `<fiber start>`, the function that calls
  what was spawned, is one of the program's ([ir.md](ir.md), *The native back
  end*), and the fiber's first frame is made with the slots of its code, which it
  is entered at by whoever runs the fiber first (`isa_fiber_frame`,
  `runtime/register/isa_regs.c`). That of a program whose first spawn is in a
  unit it loads is the VM's, interpreted and then the JIT's.
* **The fiber that goes on may be in another engine**: the answer of the call
  into C is its place (`nat_h_switch`, `nat_h_pollf`,
  `runtime/register/jit/aot.c`), the interpreter's where it has none.
* **A poll at which a fiber left is over when it comes back.** The other
  engines begin that instruction again, and so come to the poll again; native
  code goes on past it, and what waits for the fiber by then is raised as it
  comes back (`comes_back`; `tests/fibers/handed.sml`).
* **An allocation is no poll**, as it is one in other native code: neither a
  turn ends at one nor is an interrupt raised there, and a loop that
  allocates and calls nothing polls at its jump back. An allocation may lie
  between a function's return and the reads of its results in the cells all
  fibers share; and the libraries count on nothing coming between two steps
  with no call and no jump back between them, as nothing does on the other
  engines: no turn (`tests/fibers/numbers.sml`: two fibers that cons on one
  list, none lost), and no exception between the step that takes a lock or a
  message and the one that says that it was taken (`RuneLock.run`;
  `tests/fibers/handed.sml`).
* **Raising.** A raise to a handler of the same function is done in line only
  while no fiber owns a suspension (`View.thunks`): else it is C's, which gives
  back those that it leaves (`vm_thunks_left`).
* **The room past a frame** that a call's check promises is
  `NATIVE_FIBER_SLACK` values instead of `NATIVE_SLACK` (`vm_slack`,
  `runtime/vm.h`): each fiber's stack holds as many past its last frame.
* **The area of raw slots** (*Reals*, `runtime/register/README.md`) is a
  fiber's own, made as it first enters a function that keeps reals there.
* **What it costs**, in user instructions on x86-64. A program made so that has
  one fiber: 1.0007 of what it was at the median of the standing gate's strict
  programs, 1.010 at most (a loop that allocates and calls nothing polls at
  its jump back; each raise looks whether fibers own suspensions), 1.0024 for
  the compiler, whose code is 3.3% larger. A fiber that gives way to another
  that is ready: 294 with the loop around it, where the JIT, which makes the
  switch in line, takes 154 and the interpreter 694. A fiber that waits
  holds 1,224 bytes where its first function waits or one that it calls, and
  2,248 from some six calls to some twenty, as in the JIT; and as much as its
  stack again where it keeps reals in raw slots.

## Foreign calls and callbacks

A foreign call is a call into the runtime's C, as in every engine. A callback
from C runs in the register VM's plain interpreter, over the bytecode the
program carries: its frame is pushed above the parked native caller's, it runs
to that frame's return with no JIT and no native code, and its result goes back
to C ([ffi/callbacks.md](ffi/callbacks.md)). It never enters native code, whose
suspended frames stay the collector's roots. So a callback that does much work
does it at the interpreter's speed.

## Executables

An executable is position-independent, dynamically linked against the system's
libraries -- on Linux libc, libm, libgmp and libffi, those of them that are
shared; on Windows its own DLLs -- hardened as the distributions' compilers
harden theirs, and needs no file beside it.

* **The runtime it is linked with** is two files that its target's make target
  makes (*The targets*) and `make install` installs where they are built:
  `librunevm.a`, the register VM as an archive, and `native-link.txt`, the
  libraries it needs and what it imports of each. `rune` looks for them in
  `build` beside its library, for a target other than `x86_64-linux` in the
  directory of its name there; `--runtime DIR` names another directory than
  `build`, which the wrapper of an installed `rune` does. A release (`make
  dist`) carries those of all three targets, with GMP linked in
  ([building.md](building.md), *Distribution*).
* **The VM's options** come from the environment variable `RUNEVM_OPTIONS`,
  as `runevm` takes them on its command line (`--heap-size`, `--heap-limit`,
  `--stack-size`, `--gc`, `--stats`, `--gc-stress`, `--gc-log`, `--io` and the rest),
  since every argument is the program's.
* **`RUNEVM_NAME`** is the name `CommandLine.name ()` gives, the executable's
  own where it is not set.
* **Both variables** are taken out of the environment, so that the program and
  its children see the environment they would see under `runevm`.
  `RUNEVM_JIT`, `RUNEVM_JIT_TIER` and `RUNEVM_IO` are not read.
* **Messages** begin `runevm:`, as the runtime's always have.
* **The bytecode it carries is trusted:** its code is read once as the program
  starts, for what the runtime keeps of it beside it (each function's deepest
  stack and whether it reads its closure, the widest call through a closure),
  and not checked, which was two fifths of the start of a program as large as
  the compiler (296 million instructions, now 167). It was written by the
  `rune` that made the executable, in one file with the machine code made of it
  and the runtime that reads it, which nobody checks either.
  All else is checked as ever: a `.rbc`'s file, `RUNEVM_OPTIONS`' image
  (`--restore`), a unit the program loads while it runs.
  `RUNEVM_OPTIONS=--check-bytecode` has the executable's own checked too,
  before anything runs; the suites give it to one run of each program.
* **An executable that was damaged** is as any other program that was: no part
  of it is checked against the rest. Where the damage is in the bytecode, it was
  refused before anything ran (`runevm: PROG: bad operand for CONST at 1234`,
  exit status 2) if the check saw it, which it does not of, say, another
  character in a string; and is so still under `--check-bytecode`. Without it,
  bytes that are no instruction are refused in the same way (`damaged bytecode
  at 1234`), and so are tables that do not add up; any other damage to the code
  is seen by nobody: it changes nothing where the function's native code runs,
  and where its bytecode does -- a callback from C, a function the back end
  left -- the program may do anything, crash among it, as it may where the
  machine code itself is damaged.

* **How large one can be.** The machine code of a program is some two and a
  half times its bytecode, nearly four times that of a Scheme program; the runtime
  adds 3 MB. On x86-64 the bounds are 1 GiB for the object of the program and
  2 GiB for the executable in memory, which its distances of 32 bits reach; on
  AArch64 128 MB, which is as far as a call goes, there being no veneers
  between the program's functions. A program past one of them is refused, with
  an error that says which (`--native: N bytes of native code, more than the
  machine's calls reach`). An image beside a `.rbc` has another, 64 MB, the
  part of memory `runevm` keeps for the code it runs (*Another engine*): larger
  is for an executable.

## Debug information

An executable has a symbol for each function, `NAME#INDEX` (`List.go#13`: a
name may repeat, an index does not), DWARF's line table and function names,
and two tables of frames. So gdb and lldb stop at a line of an `.sml` and at
a function's name and show every function that waits below, SML's by name and
line, then C's down to `main`; `perf` and `nm` name SML functions,
`addr2line` gives lines, and `perf --call-graph=dwarf` and libgcc's unwinder
get from an SML function to the C below it. A function's name is one place to
a debugger, where its body begins, at its own first line: every call comes to
a breakpoint there. A few instructions before it, which only the VM's way of
calling runs, have a symbol of their own, `NAME#INDEX.entry`, by which those
tools name the function there too. `strip -g` takes the DWARF away, which
leaves a backtrace its functions' names and no lines; `strip` takes the
symbols too.

```text
(gdb) bt
#0  0x000055555561bb10 in p_file_write ()
#1  0x000055555556a90a in fn#2 () at lib/basis/pervasive.sml:62
#2  0x000055555556b2f9 in leaf#5 () at frames.sml:2
#3  0x000055555556b3cb in leaf#5 () at frames.sml:4
#4  0x000055555556b76d in middle#6 () at frames.sml:6
#5  0x000055555556bba7 in fn#8 () at frames.sml:9
#6  0x000055555556b97f in each#7 () at frames.sml:8
#7  0x0000555555569747 in <toplevel>#0 () at frames.sml:10
#8  0x000055555556bd98 in rune_native_entered ()
#9  0x00005555555ac7d0 in jit_run ()
#10 0x000055555557f059 in vm_loop ()
#11 0x000055555556dc1a in vm_main.constprop ()
#12 0x000055555556e76c in main ()
```

The two tables answer the same question, who called this code, from two
stacks. The frames of SML's functions are in the VM's value stack; on the
machine stack there is one frame for all of them, that of the C which entered
native code (`rune_native_entered` above stands for it).

| Table | Says | Read by |
|---|---|---|
| `.debug_frame` | each SML function's caller, from the value stack | gdb, wherever a thread is; lldb, for every frame but the innermost |
| `.eh_frame`, by its search table `.eh_frame_hdr`; on Windows `.pdata` | the C that entered the code, from the machine stack | `perf`, libgcc and the other unwinders of a running program, Windows' own |

Where both have an entry of one place gdb takes `.debug_frame`'s. lldb takes
`.eh_frame`'s for the function a thread has stopped in, not by the search
table, so there `.eh_frame` has the first table's entries as well, before its
own, and the search table leaves them out. `perf` gets the C frames alone
because it can have no others: a sample holds bytes of the machine stack.
Seen: gdb 15.1 and lldb 18.1.3 on x86-64; gdb 15.1 on AArch64 under qemu, and
lldb 18.1.3 there from C (at a stop in SML code it shows one frame: qemu does
not tell it which register `.eh_frame` means by the pc); gdb 17.1 and lldb 9
on Windows.

Its limits:

* **An inlined function** is no frame of its own: the frame is the
  function's it was put into, at the inlined function's line (the first
  `leaf#5` above, in `say`).
* **A function that is interpreted** has its name and line in a backtrace
  like any other, and no breakpoint in it is ever reached. Where the
  interpreter itself is what runs, or has called the C that runs, a backtrace
  is C's alone, whatever waits below.
* **A function of the JIT's** is a frame named `rune_jit`, with no name of its
  own and no line; those it waits for and those that wait for it are whole.
  Stopped at one of the few instructions by which its code takes the frame's
  place from the VM again, or the runtime's enters or leaves it, it is all
  that is shown.
* **While the value stack grows**, from where C has moved it to where the
  code takes its new place, the frames are read where they were, and the
  outermost may be gone.
* **`Runtime.trace`** and the trace of an uncaught exception show every SML
  frame everywhere, inlined ones too.
* **No variables** are described.
* **Paths are relative** where the compiler was given relative ones, to the
  directory it ran in, which the DWARF names.
* **On Windows** a debugger that reads CodeView alone (Visual Studio) sees the
  unwind data, which is one entry for all SML code, and no names.

## The other front ends

`rhc`, `rprolog`, `rscheme` and `rlisp` take `--native`, `--native=TARGET` and
`--runtime` as `rune` does, with `-o`:

```sh
rhc --native Main.hs -o main
rprolog --native prog.pl -g main -o prog
rscheme --native prog.scm -o prog
rlisp --native prog.lisp -o prog
```

A function the back end does not take is the JIT's, as in a program of
`rune`'s; which those are differs:

* **`rhc`** compiles a program with what it uses of the libraries whole, so
  every function goes to the back end, which leaves the ones that make, force
  or update a suspension: it has no code for those.
* **`rprolog`, `rscheme` and `rlisp`** compile a program to units, which are
  linked with units kept as bytecode. The units compiled in this process are
  native code and the others are the JIT's: their runtime in SML, and the
  Common Lisp library, but with `rlisp --whole -O2`, which compiles that with
  the program. The Prolog and the Scheme libraries a program uses are
  compiled with it, where a compile to bytecode takes their units from the
  layer beside the compiler (`rprolog.stdlib.layer`, `rscheme.stdlib.layer`)
  or from the store: there is no `Low` in a unit's bytecode to make native code
  of. For the same reason no program is linked on a base linked before
  (`base*.rbl`).
  A Prolog program compiled with `--standalone`, which has no runtime of SML,
  is native code whole.

The link memo of their stores is not used with `--native` either.

## The parts

| Part | Where | What it does |
|---|---|---|
| The hook | `lib/compiler/driver/midpipeline.sml` (`nativeHook`, `nativeWrite`) | gives the back end the `Low` and the register code of a whole program, and has it write once the program's file is written |
| A program linked of units | `lib/compiler/driver/midnative.sml` | keeps the `Low` of the units compiled in the process, and gives it to the hook numbered as the link numbered their code: the front ends' above |
| The back end | `lib/native/backend/` | `Low` to code: selection, a linear-scan register allocation and its checker, emission, the verifier, and the driver (`native.sml`), one text for both machines over what each gives it (`machine_sig.sml`; `x64_machine.sml`, `a64_machine.sml`) |
| Its target level | `lib/native/` | the operations the code is made of (`NativeAsm`, `NativeAsmA64`), the generated sequences and layout, the image (`NativeImage`) and the object an executable is linked of (`NativeObject`) |
| The toolchain | `lib/x64`, `lib/aarch64`, `lib/binfmt`, `lib/link` | the encoders, ELF, PE and DWARF, the linkers (`ElfLink`, `PeLink`) |
| The loader and the helpers | `runtime/register/jit/aot.c` | reads the image or finds the code linked in, fills its slots, and is what native code calls in C |
| The executable's start | `runtime/main.c` (`RUNE_EMBEDDED`), `runtime/native/start.c`, `scripts/native-link.sh`, `scripts/native-link-windows.sh` | its `main`, its entry point, and the table of the runtime's imports |

## Tests

`make test-register-native` runs all but the nightly ones and those of the
other two targets (the level campaign has every one but Windows', `make check`
a part):

* **`tests/lang` against its expectations:** the ways `native`, of the native
  code that the suite's register compile makes beside each program's
  bytecode (in the level milestone), and `native-cycles`, with a collection
  at every 101st allocation and the low-pause collector always marking.
  `tests/native-skip.txt` says which programs they leave out: those that
  write an image or print the count.
* **Runs against `runevm`**, output, errors, traces and exit status: the
  oracles `aot` (an image, held to the bytes and objects `runevm` allocates
  too) and `exe` (an executable) on `tests/aot`, whose programs take the
  paths native code has of its own, `tests/perf`, the primitives' edge cases
  (`tests/opt/prims.sml`) and, in the level campaign, `tests/lang`; the
  oracle `levels`, at every level, both of which also hold what runs without
  native code to `tests/native-left.txt` (*What is left*); `native-left/*`,
  which hold the programs of `tests/fibers` and the projects of `examples` to
  it, the latter compiled and not run, and but for four of them in the level
  campaign; the Basis Library
  suite (`rune:native`);
  and the limits of `tests/runtime` that native code has a part in (`tags`,
  `heap-stack`, `sizes`, `gc-log`).
* **Nothing left to the bytecode:** `aot/@whole.*` runs programs whose calls go
  through a call's general path, and whose fibers begin and end, and holds
  them to no instruction interpreted (`--count`) and no function that the JIT
  compiled (`--jit-stats`).
* **Calls both ways:** `exe` runs each program of `tests/aot` again with
  every other function left out of its native code, those at tier 2, at tier 1
  and interpreted.
* **Switches:** `native/switches` (and `switches-aarch64`), of ten thousand
  constructors and ints, run with the heap checked too, whose tables `readelf`
  must take for data, and in the code of two matches, one of 200 cases five
  apart and one of the fewest that take a table, no comparisons but the
  table's; and `native/verify`, what the verifier refuses of a
  table (`tests/compiler/native-verify.sml`).
* **Tests of constructors:** `native/constructors` (and
  `constructors-aarch64`), in whose code `objdump` must find no test for a
  pointer where a datatype has objects alone and one where it has both kinds,
  and two tables for a match on six of each; the first two also of a datatype
  that another file declares and of one of a functor's parameter, in a program
  compiled whole and in one made of units; and
  `tests/lang/exp.case_constructor_kinds.sml`, matches on every mix of the
  two kinds.
* **Room for a call's arguments:** `native/room` (and `room-aarch64`), a
  function of 1,500 arguments called at 1,000 depths of the stack, made for
  fibers and not: the arguments are above the frame that calls, which asks for
  the room of the most that a call of it passes.
* **Frames of any size:** `native/frames` (and `frames-aarch64`), of a
  function that keeps 4,092 values across a call of itself and of one that
  keeps 4,300, on either side of what a sync's word has room for, with the
  heap checked; none of either is left to the JIT.
* **Moves of more values than registers** (`tests/aot/manymoves.sml`):
  twenty ints, strings, 64-bit words and reals moved round in cycles, or
  given to several places, by jumps and self tail calls, and a return of
  fourteen; and in `native/verify` functions made by chance, allocated in
  as few registers as one item may want
  (`tests/compiler/native-registers.sml`).
* **What is live:** in `native/verify`, what the allocation has as live in
  each block, across each call and where a handler begins, and the masks that
  it gives, of functions made by chance with handlers in handlers and frames
  on either side of 64 slots, against the same worked out item by item
  (`tests/compiler/native-liveness.sml`).
* **Two compiles in one process:** in `native/verify`, a small program's
  image and a large one's, each made after the other and after a compile that
  an error ended at each of its steps, hold the same bytes, and the back end
  keeps nothing of a large function after any (`tests/compiler/native-twice.sml`).
* **Divisions by a constant:** `native/divisions` (and `divisions-aarch64`),
  in whose code `objdump` must find no division, and in that of `mod` by a
  variable the mask of a power of two; and in `native/verify` the
  steps against `IntInf`'s division (`tests/compiler/native-divide.sml`).
* **Random programs** (`native/random/*`; [testing.md](testing.md), *Random
  programs*): twenty seeds, and other ones each night, whose programs print
  natively what their bytecode at `-O0` prints, with no function left.
* **The compiler as an executable** compiles itself to `bin/rune.rbc`'s bytes
  (`exe/@bootstrap`).
* **Executables:** made with no toolchain on the path (`exe/@toolless`), run
  alone in an empty directory, their headers and hardening (`exe/@alone`),
  images (`exe/@images`), units loaded at run time (`exe/@load`), another
  runtime directory (`exe/@runtime`), and the bytecode carried
  (`exe/@bytecode`): what is read of it is what its check finds, of the
  compiler too, and what each says of an executable and a unit that were
  damaged. Every other executable is run once with its bytecode checked, but
  AArch64's under qemu, and the way `native` of `tests/lang` holds what is
  read of each program's bytecode to what the check finds.
* **Debug information** (`native/exe/*`, `tests/runner/nativechecks.sml`):
  the line table at every landing against the bytecode's, `readelf`,
  `llvm-dwarfdump --verify` and `addr2line` against each other, the frames'
  ranges, each function's symbol against `.debug_info`, and gdb and lldb at
  lines, at functions' names and in C, with whole backtraces by name and line
  through functions that are native, inlined, interpreted and the JIT's; on
  AArch64 lldb's, of a program run by qemu.
* **With stress and the sanitizers**, nightly: the ways `stress-native` (`make
  test-stress`) and `register-asan-native` (`make test-register-asan`), and
  the Basis Library suite with a collection every 1,009th allocation
  (`native/basis-stress/native`).
* **The other front ends:** the way `native` of the Haskell suites (`hs`,
  `hs2010`, `hs/ext`), and a native run beside the other engines' in the
  suites of `rprolog`, `rscheme` and `rlisp`.
* **The other targets:** `windows/exe/*` (`make test-windows`) and
  `aot-aarch64/*`, `exe-aarch64/*` and `native/exe/debug-aarch64/*` (`make
  test-portability`) hold `tests/aot`, `tests/perf`, `tests/lang` and the
  compiler to the same; `aot/@windows` makes and checks the code for Windows
  without its runtime.
* **The hosts:** the builds of the compiler by MLton and Poly/ML make the same
  images and executables as `bin/rune` (`cross/@native`).

From level 2 of the lint, which the tests run at, the compiler checks each
allocation and the code made ([ir.md](ir.md)).

## Keeping it in step

* **The layout and the sequences:** after a change to `runtime/value.h`, to a
  field of the VM that native code reads (`runtime/native/native_offsets.h`,
  `runtime/register/jit/native_layout.h`) or to the macro-assembler
  (`runtime/register/jit/masm.c`), run `make templates`, which writes
  `lib/native/native_sequences.sml`, `native_sequences_a64.sml`, their
  signature and `native_layout.sml` with `bin/runenative-templates`
  (`runtime/register/jit/templates.c`: each operation of the macro-assembler
  run once against an assembler that prints SML). `make check-templates`
  refuses a stale file, and an image names the layout it was made for, which
  the loader compares.
* **A machine** gives all that `lib/native/backend/machine_sig.sml` asks: an
  operation one of them lacks is added there with both.
* **A primitive done in line** (`lib/native/backend/select.sml`) gives what its
  C in `runtime/prims.c` gives, or goes to it; `tests/opt/prims.sml` has its
  edge cases, `tests/aot/fastpaths.sml` more.
* **An operation of `Low`** the back end does not know leaves its function to
  the JIT, and is a line of `RUNE_NATIVE_STATS=2`.
* **A rule of the VM's frames** (`runtime/register/README.md`) that tier 2
  keeps, native code keeps: the return barrier, the watermark, a landing's
  live slots, the clean part of the stack.
