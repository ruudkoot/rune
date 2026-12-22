# Gas

<!-- Area: Compiler and languages -->

An assembler of the GNU as syntax that runeopt wrote (`-S`), Rune's
translator of the stack bytecode before `rune --native`, into x86-64 ELF
relocatable objects: the test oracle of Rune's native back end
(docs/plans/performance/ir-and-optimization.md, M12). It reads `.s` text,
encodes it through `lib/x64` (`X64Buffer` relaxes the jumps as GNU as does),
and writes the object with `BinfmtElf.encodeRelocatable`; its `.text`,
`.rodata` and relocations match GNU as 2.42 byte for byte on its output.

`Gas.assemble` returns the object's bytes and what it counted (lines,
instructions, short and long jumps, relaxation passes, relocations);
`Gas.instructions` returns the instructions alone, to measure the encoder.
It handles the directives runeopt wrote (sections, data, alignment,
`.include`, `.set`, symbol binding and types), not the whole of GNU as. It is
Rune-only.
