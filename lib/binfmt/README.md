# Executable, Object, Static Archive, and Debug/Unwind Binary Formats

<!-- Area: Compiler and languages -->

Pure Standard ML '97 cross-platform binary format library supporting **ELF32 &
ELF64** (little- and big-endian, `SHF_COMPRESSED` zlib/zstd, `ET_REL`/`ET_EXEC`/
`ET_DYN`), **Windows PE32 / PE32+ & COFF** (`.exe`/`.dll`/`.obj`), **Mach-O
32/64 & Universal Fat Binaries**, **Unix GNU/BSD & Windows COFF `ar` static
archives** (`.a`/`.lib`), **DWARF v2–v5** (`.debug_line`, `.debug_info`,
`.eh_frame`/CFI unwind), and **WebAssembly** modules/objects—plus a unified
auto-detecting reader, cross-platform object builder, mini static linker /
relocator, and `readelf`/`objdump`-style `Pretty` and JSON formatters.

## Modules

- `BinfmtError` (`BINFMT_ERROR`) — Structured error categories and diagnostics.
- `BinfmtLimits` (`BINFMT_LIMITS`) — Pre-allocation resource caps and strict/lenient parse modes.
- `BinfmtArch` (`BINFMT_ARCH`) — Target architectures, triples, unified relocation kinds, and buffer relocation patcher.
- `BinfmtElf` (`BINFMT_ELF`) — ELF32/64 (LE & BE) reader, linkable `ET_REL` & standalone `ET_EXEC` writer, and surgical updates.
- `BinfmtPe` (`BINFMT_PE`) — Windows COFF `.obj` and PE32/PE32+ `.exe`/`.dll` reader and writer.
- `BinfmtMacho` (`BINFMT_MACHO`) — Mach-O 32/64 (LE & BE) and Universal Fat binary reader and writer.
- `BinfmtAr` (`BINFMT_AR`) — GNU/SysV, BSD/macOS, and Windows COFF static archive (`.a`/`.lib`) reader and writer.
- `BinfmtDwarf` (`BINFMT_DWARF`) — DWARF v2–v5 `.debug_line`, `.debug_info`, and `.eh_frame` CFI unwind codec & evaluator.
- `BinfmtWasm` (`BINFMT_WASM`) — WebAssembly binary module and relocatable object codec.
- `BinfmtObj` (`BINFMT_OBJ`) — Unified auto-detecting reader, address/source lookup, cross-platform object builder, and mini static linker.
- `BinfmtPretty` (`BINFMT_PRETTY`) — `readelf`/`objdump`/`nm`-style pretty dumps and JSON export.
