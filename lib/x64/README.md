# X64

<!-- Area: Compiler and languages -->

The x86-64 instruction set as Standard ML constructors, encoded to machine code
in the forms GNU as chooses, and a code buffer that relaxes jumps and resolves
labels. It is the encoder of Rune's native back end
(docs/plans/performance/ir-and-optimization.md, D32 B) and builds with Rune,
MLton and Poly/ML, assuming no more than a 31-bit `int`.

`X64` holds the instructions the back end and runeopt's assembly use: the ALU
group, moves and extensions, shifts, bit tests, multiplication and division,
`call`/`jmp`/`jcc`, `setcc`, `cmovcc` and the SSE scalar operations, with every
addressing mode. `X64.encode` appends one instruction's bytes to a `ByteBuf`
and returns the fixups it leaves for symbols and labels; `X64.encodeInto`
writes them straight into an array, as `X64Buffer` does; `X64.toString` prints
it in AT&T syntax. Each form matches GNU as 2.42 byte for byte
(`tests/lib/x64/forms.sml`, 45,868 forms).

`X64Buffer` collects instructions, data and alignments with labels and, at
`finish`, lays them out: jumps to labels as short as reaches (GNU as's
relaxation order), NOP or zero fills, label references patched, and the
remaining fixups returned by offset for an object writer or linker. `lib/gas`
assembles text through it.
