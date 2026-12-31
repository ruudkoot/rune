# Native

The target level of Rune's native back end and the images it writes
(docs/plans/performance/ir-and-optimization.md, M13, M21): x86-64 or AArch64 code made of a
program's Low ahead of time, which the register VM loads beside the program and
runs in place of its JIT's code (`rune --native`, `runevm --native`). It builds
with Rune, MLton and Poly/ML, assuming no more than a 31-bit `int`.

[`NativeAsm`](str/NativeAsm.md) is the neutral level the back end and the generated sequences are
written over: the JIT's portable assembler's operations (`runtime/register/jit/asm.h`)
as calls that append `X64` instructions to an `X64Buffer`, and [`NativeAsmA64`](str/NativeAsmA64.md)
the same level over `A64` and an `A64Buffer`, where a copy and the operation on it,
which x86-64 needs two instructions for, are one, and so a test and the jump on
it. [`NativeSequences`](str/NativeSequences.md), and [`NativeSequencesA64`](str/NativeSequencesA64.md) over the other,
is what the JIT's macro-assembler (`runtime/register/jit/masm.c`) emits for
tagging, overflow, the allocation, the barrier, an element and a real's word,
and [`NativeLayout`](str/NativeLayout.md) the register VM's layout and the VM's fields, both generated
from that C by `make templates` (`bin/runenative-templates`), so that a change
to the layout changes the back end with it; `make check-templates` refuses a
stale file. [`NativeImage`](str/NativeImage.md) encodes and decodes the image: the code, its
functions with their frames and landings, and the slots of the helpers and
real constants the loader fills, named by the hash of the program's file and
the key of the layout it was made for. [`NativeObject`](str/NativeObject.md) writes an image and its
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
lldb show every SML function that waits (M17; `docs/native.md`, \*Debug
information\*).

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

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md)

## Not yet assigned to an area

| Signature |  |
| --- | --- |
| [`NATIVE_ASM`](sig/NATIVE_ASM.md) | The neutral level of the native back end: the operations of the JIT's portable assembler (runtime/register/jit/asm.h), in SML, over a code buffer, which the generated sequences ([`NativeSequences`](str/NativeSequences.md)) and the items of the back end are written in (docs/plans/performance/ir-and-optimization.md, M13, D24). What an operation promises is asm.h's: add, sub, cmp, test and neg set the flags a following `jcc` or `setcc` reads, the others leave them undefined; after an addition `Below`, `AboveEq`, `BelowEq` and `Above` are not to be read, since x86-64 says `Below` where the sum is past 64 bits and AArch64 where it is not; a displacement is 32 bits; an immediate of the arithmetic is 32 bits, signed, and of `movRI` 64\. Registers are the target's numbers; `vm`, `heap` and `base` are those the code keeps. Area: Compiler and languages |
| [`NATIVE_IMAGE`](sig/NATIVE_IMAGE.md) | An image of native code (docs/plans/performance/ir-and-optimization.md, M13, delivery (a)): the code the back end made of a program's functions, which the register VM places in its JIT's region beside the program (runtime/register/jit/aot.c, `runevm --native`). |
| [`NATIVE_LAYOUT`](sig/NATIVE_LAYOUT.md) | The register VM's layout as the native back end's code names it: the offsets of the VM's fields, the sizes and the numbers of the kinds, and the key an image carries, which the runtime's loader compares with its own (docs/plans/performance/ir-and-optimization.md, M13). |
| [`NATIVE_OBJECT`](sig/NATIVE_OBJECT.md) | A native executable's object (docs/plans/performance/ ir-and-optimization.md, M15, M20, R42): the code of an image (NATIVE\_IMAGE), its table and the program's bytecode, as a relocatable object, ELF for Linux on x86-64 or AArch64 (M21) and COFF for Windows on x86-64, that lib/link links against the register VM built for executables (`build/librunevm.a`, `build/aarch64-linux`, `build/x86_64-windows`; `rune --native -o PROG`, runtime/register/README.md, Native executables). |
| [`NATIVE_SEQUENCES`](sig/NATIVE_SEQUENCES.md) | The runtime's sequences the native back end's items are made of, each what the JIT's macro-assembler emits for it, over the neutral level ([`NativeAsm`](str/NativeAsm.md)), its registers parameters (docs/plans/performance/ir-and-optimization.md, M13, R32). A register an operation reads, writes or clobbers is one of its parameters: the item that uses it gives it a register of the allocation, or a temporary for one it clobbers. |

---

<sub>Generated by runedoc; do not edit.</sub>
