# Native code

`runeopt` translates a `.rbc` of the stack bytecode (`rune --target=stack`)
into a program for Linux on x86-64, linked
against the runtime `runevm-stack` is built from. This page is how it does that as
built: the rules its code keeps, what the executable holds, and what has to
change together when the runtime or the instruction set does. How it came
to be, and what is left to revisit, is [plans/codegen.md](plans/codegen.md).
How fast it is, and what would make it faster, is
[plans/performance.md](plans/performance.md). What a program sees of it is
under *A native program* in [runtime.md](runtime.md), and the modules are
listed in [architecture.md](architecture.md).

The compiler has a native back end of its own, which this page is not
about: `rune --native` makes x86-64 code of a whole program of the register
bytecode ahead of time (`lib/native`, from Low, with its own selection,
register allocation and verifier), and `runevm --native` runs it as an
engine beside the interpreter and the JIT, on the register VM's runtime and
frames ([runtime.md](runtime.md), *Native code made ahead of time*;
`runtime/register/README.md`). It shares with `runeopt` the layout, which
both take from the JIT's macro-assembler; and `rune --native -o PROG` links
a program, its native code and the register VM into an executable with
`lib/link`, with no assembler, linker or C compiler and no file of one's
(the runtime is built for that linker: `make native-runtime`), which takes its
options from the environment as a program of `runeopt` does
(`runtime/register/README.md`, *Native executables*, which says what debug
information it carries too).

## The other front ends

`rhc`, `rprolog`, `rscheme` and `rlisp` take `--native` and `--runtime` as
`rune` does, with `-o`:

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
* **`rprolog`, `rscheme` and `rlisp`** compile a program to a unit, which is
  linked with units kept as bytecode, so the unit's functions are native code
  and the others' are the JIT's: their runtime in SML, and the Common Lisp
  library. The Prolog and the Scheme libraries a program uses are of its unit.
  A Prolog program compiled with `--standalone`, which has no runtime of SML,
  is native code whole.

The link memo of their stores is not used with `--native`: the code is made of
the compile that it would leave out (`MidNative`,
`lib/compiler/driver/midnative.sml`).

## The stack VM's translator

The runtime directory's `foreign-libs` metadata supplies the archive's foreign
link dependencies. A flag beginning `@RUNTIME@/` resolves inside that directory
before shell quoting, so an installed static `libffi.a` follows a relocated
runtime, including paths with spaces. System libffi remains an external linker
dependency. Installation retains the verified static archive when `FFI_PREFIX`
selected it for the VM build.

## The contract

**An instruction at a time.** Every instruction of the `.rbc` becomes a
template of machine code, in the order of the bytecode. The template does
what the instruction's case in `runtime/stack/interp.c` does. Nothing is reordered,
merged or dropped, and every instruction the interpreter would count is
counted. The one fused test, `JUMPIFNOTTAG`, is an opcode of the compiler,
not something the translator merges.

**The VM is exact where C can look.** The value stack, the frames and the
handlers are the interpreter's own structures, so the collector, traces,
`Runtime.stats` and images see the machine they see under `runevm-stack`. State
may sit in registers between the points where it must be exact:

* `vm->sp` and `vm->fp` before every call into C that reads them (all but
  `vm_grow_stack`);
* `vm->pc`, the instruction after this one, before every call into C that
  can raise, collect, write an image or end the program;
* `ret_pc` and the rest of a frame when a CALL pushes it;
* no heap pointer is kept in a register across a call into C, and after one
  the code reloads the base of the stack; the frames, the constants, the
  globals and the closure are loaded afresh where they are used.

**Foreign callbacks have a delimiter.** An FFI-enabled native executable
retains the stack-bytecode callback interpreter. An owning-thread callback
enters that bounded interpreter above its parked native caller and returns
at the callback root frame; it never reenters `rune_enter`. The suspended
native frames remain GC roots, and stack/frame relocation restores their
addresses from stable identities. Nested foreign calls use the same bounded
scope protocol. Exceptions return an annotated foreign failure first, then
propagate after native return and cleanup. Loading, image operations and
other lifecycle changes obey [the callback guards](ffi/callbacks.md).

**Three freedoms**, none of which changes what runs or what a counter says:

* the count is added once for each straight run of instructions (see
  *Counting*);
* 59 primitives are done inline, with the C primitive as the slow path (see
  *Primitives done inline*);
* the value a LOCAL pushes may stay in its local, for the instruction after
  it to read there (see *A pushed local read in place*).

**What the translation relies on.** `src/opt/rbccheck.sml` checks it and
refuses a file that breaks it, with a message. `runevm-stack` stays the place
where any file its loader accepts can run. The compiler runs the same check
on the stack code it makes, from level 2 of the lint ([ir.md](ir.md), *The
stack target*). It checks:

* on every path into an instruction, the stack height and the handler depth
  agree: at a jump target, at a handler (its height and the exception), and
  after a call;
* no path underflows, jumps out of its function, or runs off the end of it;
* no TAILCALL or RET happens with a handler of its own function installed;
* every operand fits 31 bits, so that the 32-bit SML/NJ build of `runeopt`
  reads what the others read;
* every function is given one number of arguments: every known call of it
  (CALLK, TAILCALLK) passes as many, a function made a closure one (or k,
  where ARITY k follows its CLOSURE: an ARITY anywhere else is refused), the
  top level one, and a function of the general path's (`<apply K R>`, added
  where runeopt reads the program as the loader adds it) all its locals; its
  entry sets the rest of its locals to unit.

Since the height before every instruction is known, a slot is an address in
the frame, and the room a function needs (its locals and its highest stack)
is checked once at its entry, where `vm_push` checks at every push. A jump
backwards within a function is allowed -- the compiler makes one of a self
tail call (a loop, middle-end M8) -- and counting handles it, since a jump
target starts a run.

## Registers and the machine stack

| Register | Holds |
|---|---|
| `r12` | the VM |
| `r13` | `vm->stack`, reloaded after every call into C |
| `rbp` | the base of the current frame in bytes (its index times the size of a value), reloaded where the frame changes: at a return, at a handler, at an entry from C |
| `r15` | the count of instructions executed |

A slot at height `k` is `16 * (nlocals + k)(%r13,%rbp)`. `rbx` and `r14` are
saved by `rune_enter` but unused. The code never pushes onto the machine
stack: every function runs in the frame of `rune_enter`, which its CFI
describes, so a debugger unwinds from any SML function to `main`, and every
call into C finds the stack aligned.

## Calls, returns and raises

The frames are the VM's (option B of the roadmap's D3). A frame is
`{func, ret_pc, base, closure, native_ret}`; `native_ret`, the machine
address the frame returns to, is never written into an image.

* **CALL** checks that the value is a closure and that its function index is
  in range, pushes the frame itself when the array of frames has room, moves
  the argument into the closure's slot (the callee's local 0), sets `rbp` to
  the new base and jumps to the callee's entry for calls.
* **A function's entry for calls** is its symbol (and the second column of
  `rune_functions`; the first is the glue's entry, a stub that takes `rbp`
  from the frame and jumps there). It checks the room the frame needs
  against `stack_cap`, calling `vm_grow_stack` if it must, and sets the
  locals after its arguments to unit, a store each.
* **TAILCALL** makes the same checks, keeps the frame (its `func` and
  `closure` change), moves the argument into local 0 and jumps.
* **A closure's parameters** (D15 C; [bytecode.md](bytecode.md), *Calls
  through a closure*): CALL and TAILCALL take the glue (`native_call`,
  `native_tailcall`) for a closure whose contag is not 0, of more
  parameters or a partial application, which the general path does
  (`stack_apply`); **ARITY**, **CALLN** and **TAILCALLN** call the glue
  (`native_arity`, `native_calln`, `native_tailcalln`), the last two
  through the general path, which enters a closure of as many parameters
  at once. The program runeopt translates has the general path's functions
  `<apply return>` and `<apply K R>` added as the loader adds them
  (`Rbc.withApply`), so that each has its native code at the index the
  loaded program gives it.
* **CALLK f, n** (a known call, middle-end M8) checks nothing: it pushes the
  frame, with no closure and its base at the first of the `n` arguments,
  which are already the callee's first locals, and jumps straight to `f`'s
  entry for calls. **TAILCALLK** keeps the frame, moves the arguments down
  to its first locals and jumps there too. A full array of frames is
  `native_callk`'s.
* **DECON** and **FIELD** test the constructor's tag only under
  `--checked`, out of line; FIELD tests its index against the object's
  length always, as SELECT does. **CONN** allocates in line, as TUPLE
  does, with the tag in the header.
* **`imm_eq`** is inlined with no call and no tests of its operands' kinds:
  the compiler gives it only values that are never in the heap.
* **SWITCH** finds the tag as CONTAG does and jumps through a table of
  the native addresses of its `JUMP`s' targets, which are never run
  themselves (the checker finds them unreachable); a tag past the table
  goes on after it.
* **RET** puts the result in local 0, pops the frame and jumps through
  `native_ret`. The code there reloads `r13` and `rbp` from the frame.
* **The slow paths** are `runtime/native/native.c`'s `native_call`, `native_tailcall`
  and `native_ret`, the interpreter's cases taken out of the loop, which
  answer with the native code to go on at: for a value that is no closure,
  an index out of range, a full array of frames, and the RET of the top
  level, which ends the run.
* **FORCE** (a suspension's, [ir.md](ir.md), *Suspensions*) takes what an
  indirection holds in its place, or leaves a value that is no unevaluated
  suspension as it is, and jumps; an unevaluated one goes on to `ENTER`,
  which is `native_enter`, the interpreter's case taken out of the loop as
  `native_call` is, and `BLACKHOLE` and `UPDATE` call the glue
  (`native_blackhole`, `native_update`), which calls the bodies the
  interpreter shares (`runtime/stack/ops.h`).
* **RAISE** calls `native_raise`: `vm_raise` unwinds as it does for the
  interpreter, and `native_handler` finds the handler's code by its pc in
  `rune_handlers`. A handler's code reloads the frame.
* **PRIM** calls through `prim_table`. It answers 0 (go on), 1 (it raised) or
  2 (`Runtime.restore` made this another world); the last two go through
  `rune_unusual` to `native_unusual`, which answers with a handler or the
  place an image resumes at.
* **A check that fails** (a SELECT of what is no tuple, a global read before
  it is set) calls `native_fatal`, which stops with the interpreter's
  message.

## Allocation

TUPLE, CON, CLOSURE, NEWEXN and MKEXN allocate in the template when
`--gc-stress` is off and the object fits in the space left. They do what
`vm_alloc` does:

* bump `alloc.used` by 8 + 8 n bytes;
* add to `bytes_allocated` and `objects_allocated`, which `--count` prints;
* write the header in two stores (kind, pad and constructor tag; length);
* write the fields from their slots.

Otherwise they call the glue's `native_tuple` and the like, which call
`vm_alloc` and may collect. MKEXN of a value that is no exception
constructor also goes to the glue, which reports it after allocating, as the
interpreter does.

## A pushed local read in place

A LOCAL emits nothing when the next instruction is in the same run, has no
position of its own in the line table, and is in the list `reads` of
`x64.sml`: an instruction that reads the top of the stack without writing it
in place. That instruction reads the local itself (`rslot`, `rpayload`), and
each of its slow paths first copies the value to its slot (`unforward`), so
the VM is exact before C sees it.

The rule this adds: an instruction in `reads` may read its top operand where
a LOCAL left it but must never write it in place, or it writes into the
local. That is why the primitives of one argument, which write their result
over their argument, are not in the list.

## Primitives done inline

`fastPrim` in `x64.sml` (`runeopt --inlined`) does the common case of 73
primitives:

* the arithmetic and comparisons of ints, words, reals and chars, and the
  conversions between them, and an int's arithmetic modulo its bits and its
  bit operations (Haskell's `Int`);
* `=` on two values that are neither pointers nor reals;
* `!` and `:=`;
* the length and elements of strings, vectors and arrays.

Each one checks its arguments' tags (and kinds and bounds), does the
operation, and tests for overflow, a zero divisor or an index out of
bounds as the C code does. Anything else calls the C primitive, which then
raises or stops with its own message, so a program cannot tell the
difference and a PRIM still counts as one instruction. Reals use SSE2,
whose MXCSR holds the rounding mode C uses. None of them allocates.

`tests/opt/prims.sml` runs every one on its edge values, natively and on
`runevm-stack`, and wants the same output and counts; `tests/opt` fails if the
program stops using one of them.

## Counting

The count lives in `r15`. A run of instructions ends after a CALL, TAILCALL,
CALLK, TAILCALLK, PRIM, RAISE, RET, JUMP, a conditional jump or HALT, and before a jump
target or a handler; each run adds its length where it begins. That is
exact: the interpreter counts an instruction before running it, and control
leaves a run early only at a PRIM or a RAISE, which end runs.

`r15` is written to `vm->instructions` before every PRIM and RAISE, before
HALT and before the RET that ends the top level. No other path reaches a
reader of the count. `vm_fatal` and running out of memory end the program
without printing it. `r15` is reloaded after a primitive answers with a new
world and when a program starts from an image.

`tests/runner/nativechecks.sml` holds `--count` to `runevm-stack`'s for every program of
`tests/lang`, and the Basis Library suite runs as `rune:opt`, so the bytes
and objects agree only if every allocation is made as the interpreter makes
it.

## What the executable holds

`runeopt` writes GNU assembler text (`runeopt -S` keeps it), which `cc`
assembles and links with `build/librune.a`: `runtime/runtime.c`, `heap.c`,
`loader.c`, `prims.c`, `image.c`, the system layer, and the glue
`runtime/native/native.c`.

* **Position independent.** Everything is reached through `%rip`, and the
  tables hold 32-bit offsets from their own start. A
  `.note.GNU-stack` section keeps the stack non-executable.
* **Symbolic layout.** `runtime/native/native_offsets.c` prints the offsets and numbers
  of the VM's layout as `build/rune-offsets.s`, which the code includes. The
  translation writes names, never numbers, so it does not depend on the
  layout, and the five builds of `runeopt` write the same text
  (the oracle `cross` of `tests/runner/oracles.sml`).
* **The `.rbc`**, whole (`.incbin`), loaded at start-up by the same loader.
  So the constants are made in the same order, and the counts agree from the
  first instruction; the names and the line table are there for traces; and
  the bytecode is there for images.
* **`rune_functions`**: three numbers for each function, its entry from C,
  its entry for calls, and its highest stack above its locals.
* **`rune_handlers`**: the code of every handler, by pc.
* **`rune_resume`**: the places an image can stop at, by pc.
* **`rune_options`**: what `runeopt --options` was given.
* **Symbols**: each function has one, its name and its index
  (`place#235`), since names repeat, with white space made `_`, which the
  tools that print symbols (`nm`, `objdump`, perf, a backtrace) take for the
  end of one: a functor's function, named `functor F`, is `functor_F#236`.

## Images

A native program writes the image `runevm-stack` writes, since its frames,
handlers and pc are in bytecode terms. It resumes one, whoever wrote it, if
the image's program is its own. That covers `RUNEVM_OPTIONS="--restore
FILE"`, `Runtime.restore`, and the child of `--emulate-fork`.

* **The places an image can stop at** are the instruction after a CALL or a
  CALLK and
  the instruction after `rt_save` and `posix_fork`, whose code (a `.Lr`
  stub) reloads the frame first. Handlers are in `rune_handlers`.
* **Restoring:** `same_program` compares the image's code, functions,
  globals and constants with those carried. It reads the constants under
  `FE_TONEAREST`, since `strtod` follows the rounding mode the image has
  restored. `prepare_resume` then gives every frame its `native_ret` from
  `rune_resume`, checks that every handler and the pc are places of this
  code, and makes room on the stack.
* **An image of another program** is refused. `Runtime.restore` raises
  `OS.SysErr` with `ENOEXEC`, and `--restore` exits with a message.
* **`runeopt --from-image`** makes the program of an image (`RbcImage`),
  writing each real constant as C's hexadecimal notation from its bits.
  Image version 15 includes the foreign identity allocator floor; native
  restore preserves the same stale-resource rejection as interpretation.

Images cross between native programs and every VM, of every width and byte
order.

## Interrupts

Native code does not look at the user's interrupt: a program that asked
for it with `Runtime.catchInterrupt` (docs/runtime.md, *Interrupts*) gets
it where it masks and unmasks it, in a read from a terminal and in the walk
of `=`, which are the runtime's own, and not at a jump back or a call, which the VM's
engines poll at and native code does not. `=` compiled into a function of
its type (docs/ir.md, `equality`) gives its comparison to the walk after
at most 2^20 steps, so that native code reads the interrupt in it there
(`rt.equality_interrupt-budget`, whose counts alone are left out of `make
test-native`: the VMs raise it sooner, at a call's poll). A program that loops without
end in native code ends at Ctrl-C only as the system ends it, where it did
not ask. `rt.interrupt_self` is left out of `make test-native` for it.

The limits a program catches (`Runtime.catchStackLimit`,
`Runtime.catchHeapLimit`; docs/runtime.md, *Limits a program catches*)
are raised at a call's poll, which native code has none of: in a program
`runeopt` made both calls are false, and the stack's limit ends the run
with `stack overflow`, `--heap-limit` with `heap limit exceeded`, status 2,
as where nothing was asked. `rt.limit_stack` and `rt.limit_heap` are left
out of `make test-native` for it.

## Debug information

A `.file` for each file of the `.rbc`, a `.loc` where each entry of its line
table begins, CFI for every function, and a symbol for each. gdb and lldb
stop at a line of an `.sml`, lldb names the function, and `addr2line` and
perf name SML functions.

Its limits:

* **A function's first row** is at its symbol, which is its entry for
  calls, where every call enters: a breakpoint on the line is reached
  however the function is called. The glue enters at a stub that takes the
  frame's base first and jumps there.
* **Entries without code.** An entry that covers only instructions that
  emit no code (a POP) has no row, since two `.loc` at one address leave
  one. A LOCAL left in its local is not left so before an instruction with
  a position of its own, which keeps the LOCAL's row.
* **Relative paths.** The `.rbc` records its files as the compiler was
  given them, and a debugger resolves them against the directory the
  program was assembled in (`DW_AT_comp_dir`). A program translated where
  it was compiled finds its sources.
* **Backtraces.** Since the frames are the VM's, `bt` shows only the
  innermost SML function.

`tests/runner/nativechecks.sml` checks the line table as `llvm-dwarfdump` and
`readelf` read it against the positions `runeopt --disasm` prints, checks
`addr2line` on every function, and runs gdb and lldb.

## The command line and the environment

* **The options of `runevm-stack`** (`--count`, `--stats`, `--heap-size`,
  `--heap-limit`, `--stack-size`, `--heap-fill`, `--heap-stack`, `--nursery`, `--nursery-max`, `--gc`, `--old-space`, `--gc-stress`, `--gc-stress-cycles`, `--gc-stress-full`, `--caf-tables`, `--gc-verify`, `--gc-compact`, `--gc-log`, `--checked`, `--emulate-fork`,
  `--restore`)
  come from `runeopt --options` and then the environment variable
  `RUNEVM_OPTIONS`.
* **`RUNEVM_NAME`** is the name `CommandLine.name ()` gives, a restored
  world's too (`runevm --name`). The suites' wrapper sets it to the `.rbc`,
  or to the name its `--name` gives.
* **Both variables** are taken out of the environment, so the program and
  its children see the environment they would see under `runevm-stack`.
* **Messages** begin `runevm:`, as the runtime's always have.
* **The child of an emulated fork** is started as `runevm-stack --resume TOKEN`.
  A native program takes itself for one only when its `argv[0]` is
  `runevm-stack`, which no shell gives a program.

## Tests

* **`make test-opt`** (`tests/runner/nativechecks.sml`):
  * the loader's refusals with its messages, and the contract's with
    `runeopt`'s;
  * `--disasm` against `runevm-stack --disasm`;
  * `every-opcode.rasm`, which runs every instruction;
  * `prims.sml`;
  * images crossing both ways, and the image of another program.
* **`make test-native`**, part of `make check`:
  * `tests/lang` and the Basis Library suite run through `bin/runevm-native`,
    a wrapper that translates each `.rbc` once, keeping it by its checksum
    (the Makefile empties that cache whenever it builds `runeopt` or the
    runtime again), with `tests/opt-skip.txt`, which leaves out the one
    program that wants an interrupt where native code does not poll;
  * `--count` against `runevm-stack`;
  * the native compiler compiling itself to `bin/rune.stack.rbc` byte for byte;
  * the debug information.
* **`make test-native-stress`** and **`make test-native-asan`**, outside
  `make check`: the suites with a collection every 101st allocation, and
  with the runtime built with ASan and UBSan. The stress run is what finds
  a heap pointer kept across an allocation.
* **`check-cross`** runs the oracle `cross` of `tests/runner/oracles.sml`, which wants the same
  output from the five builds of `runeopt`.

## Keeping it in step

`AGENTS.md` has the short form of these rules.

* **An opcode** has its description in `src/isa/stack.sml` -- its operands,
  stack effect, flow and body, from which `runeisa` writes the interpreter's
  case, the loader's and `Rbc`'s checks and `RbcCheck`'s effects -- its
  template, which MLton's build refuses to go without, a helper in
  `runtime/native/native.c` if it calls into C (for a shared body, `op_<NAME>` of the
  generated `runtime/stack/ops.h`), its prose in [bytecode.md](bytecode.md), and a use
  in `every-opcode.rasm`.
* **A field of the VM** that the code touches is named in the table of
  `runtime/native/native_offsets.h`, never written as a number.
* **The layout of a value or an object** -- a tag test, a field, a
  header, an allocation -- is `src/opt/x64_layout.sml`, generated from the
  JIT's macro-assembler: `bin/runeopt-templates` (`runtime/register/jit/templates.c`)
  runs each operation of `runtime/register/jit/masm.c` against the text backend of
  the JIT's assembler (`asm_text.c`), which prints it as the assembler
  lines runeopt writes, with the operation's parameters as holes, and
  `x64.sml` is written over those templates as the JIT's emitters are
  over the macro-assembler. So the three engines have one layout, in
  `masm.c` and the runtime; `make templates` after a change there, and
  `make check-templates` refuses a stale file (heap-layout D11, M3). The
  compiler's back end takes its sequences and the VM's layout from the
  same C (`lib/native/native_sequences.sml`, `native_layout.sml`), which
  `make templates` writes and `make check-templates` compares too.
* **A primitive done inline** changes with its C code, and `prims.sml` has
  its edge cases.
* **Frames:** the templates of CALL, TAILCALL, CALLK, TAILCALLK, RET and
  the entry for calls do what `vm_push_frame`, `native_call`,
  `native_callk` and `native_ret` do; RET lowers the stack's watermark to
  the frame it returns to, as `vm_frame_pop` does. A change to
  `Frame` or to how a frame is pushed or popped changes them too.
* **Allocation:** the five allocating templates are the macro-assembler's
  `ms_alloc` (the fast path of `vm_alloc`: when it collects, `--gc-stress`,
  the size, the header, the counts), through `X64Layout.alloc`. A change to
  the allocator changes `ms_alloc`, and the templates follow with `make
  templates`; so does the write barrier, in `ms_set_field` and
  `ms_set_element`: `:=` and `Array.update` store through their templates
  (`X64Layout.setField`, `setElement`, which read the nursery's range and
  mark a card in the object's chunk, [runtime.md](runtime.md), *The garbage
  collector*), a fill of a fresh object through `storeField`.
* **`reads`:** an instruction in it never writes its top operand in place.
* **Resuming:** every place a frame returns to must be in `rune_resume`.

What could still go wrong, and what would notice:

* **The interpreter and the templates drift apart:** `--count` equality and
  `every-opcode.rasm`.
* **A template keeps a pointer across a call into C:** it works until the
  first collection or growth at that point. `--gc-stress` and ASan find
  it.
* **The compiler emits what the contract forbids:** `runeopt` refuses the
  file and `make test-native` fails. The fix then goes in deliberately.
* **The hosts disagree** (an `i32` in a 31-bit `int`, a real printed
  differently): `check-opt-cross`.
* **A missing toolchain:** `runeopt` needs `cc` and `as` when it runs, and
  the doctor's `native` scope reports them.


The optional GMP dependency is linked into register VMs only. Native output
continues to use the SML IntInf implementation in `librune.a`, including when
`runeopt` itself runs on a GMP-enabled register VM. The installed runtime and
wrapper remain relocatable; the register VM's GMP provenance and relinking
material are described in [building.md](building.md#gmp-dependency).
