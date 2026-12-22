# AArch64

<!-- Area: Compiler and languages -->

The AArch64 (A64) instruction set as Standard ML constructors, encoded to
machine code, and a code buffer that resolves labels and lengthens the
branches that do not reach theirs. It is the encoder of Rune's native back end
for AArch64 (docs/plans/performance/ir-and-optimization.md, M21) and builds
with Rune, MLton and Poly/ML, assuming no more than a 31-bit `int`.

`A64` holds the instructions a compiler of scalar code uses: additions and
logic with every form of second operand, the moves, bitfields, multiplications
and divisions, conditional selections and comparisons, loads and stores of
every width and addressing mode, the branches, and the scalar floating-point
operations. `A64.encode` makes an instruction's word and what its field that
names a symbol or a label is to hold; `A64.relocate` fills such a field, as the
buffer, the back end's image and the linker (`lib/link`) do; `A64.bitmask`
finds the form of a logical immediate; `A64.toString` prints an instruction as
GNU as and LLVM read it. Each form matches GNU as and LLVM word for word
(`tests/lib/aarch64/forms.sml`), and the JIT's encoder
(`runtime/register/jit/a64.c`) on the forms it has.

`A64Buffer` collects instructions and data with labels and, at `finish`, writes
the references to its labels: a conditional branch that does not reach becomes
the opposite one over a `b`, an `adr` that does not reach a distance added. The
references to symbols come back by offset for an object writer or a linker.
