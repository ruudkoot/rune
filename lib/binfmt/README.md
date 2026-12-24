# Executable, Object, Static Archive, and Debug/Unwind Binary Formats

<!-- Area: Compiler and languages -->

Pure Standard ML '97 cross-platform binary format library supporting **ELF32 &
ELF64** (little- and big-endian, `ET_REL`/`ET_EXEC`/`ET_DYN`), **Windows PE32 /
PE32+ & COFF** (`.exe`/`.dll`/`.obj`), **Mach-O 32/64 & Universal Fat
Binaries**, and **Unix GNU/BSD & Windows COFF `ar` static archives**
(`.a`/`.lib`). Its ELF codec also writes relocatable objects by index and the
records a linker lays out (headers, symbols, `RELA`, `.dynamic`, `.hash`,
symbol versions), and reads shared objects' versions and `DT_SONAME`, and its
PE/COFF codec writes COFF objects by index and PE32+'s headers, base
relocations and unwind data, and reads what COFF leaves to a linker (COMDAT
sections, weak externals): what `lib/link` and Rune's native back end need. Its
DWARF codec reads v2–v5 and writes v4, for an image by address or for a relocatable object with
the places an address goes named, which is how the back end makes a native
executable's debug information. This part builds with MLton and Poly/ML and
assumes no more than a 31-bit `int`
(docs/plans/performance/ir-and-optimization.md, M12, M17 and M20).

WebAssembly, compressed ELF sections, the unified reader and mini static
linker, and the `readelf`/`objdump`-style `Pretty` and JSON formatters are in
[`lib/binfmt/obj`](obj/README.md), which is Rune-only.

## Modules

- `BinfmtError` (`BINFMT_ERROR`) — Structured error categories and diagnostics.
- `BinfmtLimits` (`BINFMT_LIMITS`) — Pre-allocation resource caps and strict/lenient parse modes.
- `BinfmtArch` (`BINFMT_ARCH`) — Target architectures, triples, unified relocation kinds, and buffer relocation patcher.
- `BinfmtElf` (`BINFMT_ELF`) — ELF32/64 (LE & BE) reader, linkable `ET_REL` & standalone `ET_EXEC` writer, record encoders for linkers, and surgical updates.
- `BinfmtPe` (`BINFMT_PE`) — Windows COFF `.obj` and PE32/PE32+ `.exe`/`.dll` reader and writer, and record encoders for linkers.
- `BinfmtMacho` (`BINFMT_MACHO`) — Mach-O 32/64 (LE & BE) and Universal Fat binary reader and writer.
- `BinfmtAr` (`BINFMT_AR`) — GNU/SysV, BSD/macOS, and Windows COFF static archive (`.a`/`.lib`) reader and writer.
- `BinfmtDwarf` (`BINFMT_DWARF`) — DWARF v2–v5 `.debug_line`, `.debug_info`, and `.eh_frame` and `.debug_frame` CFI unwind codec & evaluator, with expressions written.
