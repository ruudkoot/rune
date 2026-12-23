# Native

<!-- Area: Compiler and languages -->

The target level of Rune's native back end and the images it writes
(docs/plans/performance/ir-and-optimization.md, M13, M21): x86-64 or AArch64 code made of a
program's Low ahead of time, which the register VM loads beside the program and
runs in place of its JIT's code (`rune --native`, `runevm --native`). It builds
with Rune, MLton and Poly/ML, assuming no more than a 31-bit `int`.

`NativeAsm` is the neutral level the back end and the generated sequences are
written over: the JIT's portable assembler's operations (`runtime/register/jit/asm.h`)
as calls that append `X64` instructions to an `X64Buffer`, and `NativeAsmA64`
the same level over `A64` and an `A64Buffer`, where a copy and the operation on it,
which x86-64 needs two instructions for, are one, and so a test and the jump on
it. `NativeSequences`, and `NativeSequencesA64` over the other,
is what the JIT's macro-assembler (`runtime/register/jit/masm.c`) emits for
tagging, overflow, the allocation, the barrier, an element and a real's word,
and `NativeLayout` the register VM's layout and the VM's fields, both generated
from that C by `make templates` (`bin/runenative-templates`), so that a change
to the layout changes the back end with it; `make check-templates` refuses a
stale file. `NativeImage` encodes and decodes the image: the code, its
functions with their frames and landings, and the slots of the helpers and
real constants the loader fills, named by the hash of the program's file and
the key of the layout it was made for. `NativeObject` writes an image and its
program's bytecode as an ELF relocatable object (on `lib/binfmt`), which the
compiler links with `lib/link` into an executable for Linux on x86-64 or
AArch64 (`rune --native=TARGET -o PROG`, M15, M21; `runtime/register/README.md`
says how one starts and runs), or as a COFF one for Windows on x86-64
(`--native=x86_64-windows`, M20, whose sections and unwind data that page
gives): the code in `.text`, the slots in `.bss`, the bytecode and
the image's table in `.rodata`, the symbol `rune_program` that tells the
runtime where they are, and on x86-64 the note that the code keeps to the shadow stack;
and for debuggers and profilers a symbol for each function, `.eh_frame`,
DWARF's line table and function names, and `.debug_frame`, by which gdb and
lldb show every SML function that waits (M17; `docs/native.md`, *Debug
information*).

The back end itself, from Low to the image, is the compiler's
(`backend/backend.build`, which `rune.build` uses, M14): selection over virtual
registers, a linear-scan allocation checked from level 2 of the lint, the
emission, and from that level the verifier. The selection and the emission are
functors over a machine (`NATIVE_MACHINE`, `backend/machine_sig.sml`), written
once over the neutral level, the sequences and what a machine adds to them:
its registers and their roles, its calls into C, its branches' places and some
thirty operations; `NativeX64` and `NativeA64` are the two (M21). The verifier holds each function's code to
its frame's layout, its labels and the slots live at its landings and syncs.
Its known calls pass arguments in registers, and results past the first where
every caller of a function is native code; its compile cost per Low operation
of the compiler compiled whole at -O1 is within the roadmap's budget (D24).
