# Link

<!-- Area: Compiler and languages -->

A linker of x86-64 ELF relocatable objects, `ar` archives and shared objects
into a dynamically linked, non-PIE executable: the linker of Rune's native back
end (docs/plans/performance/ir-and-optimization.md, D32 B, M12). It is built on
`lib/binfmt`'s ELF and `ar` codecs and builds with Rune, MLton and Poly/ML,
assuming no more than a 31-bit `int`; addresses and addends are `IntInf.int`.

`ElfLink.link` takes its inputs in order (paths and `-lNAME`), pulls archive
members for the strong symbols still undefined, binds what is left to the
shared objects named (following GNU ld scripts and symbol versions), and lays
out four segments (R, RX, R, RW) at 0x400000 with `.interp`, `.dynamic`,
`.hash`, `.dynsym`, versions, a GOT bound at load and PLT stubs, `COPY`
relocations and local-exec TLS. After the segments come the inputs' symbols
(`.symtab`) and, where asked, their debug sections, joined by name and
relocated (M17); the inputs' `.eh_frame` are joined without a gap or an end
between them. It is pure: the caller reads the inputs and writes the file. It links glibc's C runtime, `build/librune.a` and the
objects `lib/gas` makes from runeopt's assembly into programs that run.

It does not make PIE, RELRO, CET notes or `.eh_frame_hdr`, merge `SHF_MERGE`
sections, relax GOT loads or link statically.
