# `lib/binfmt/obj`

<!-- Area: Compiler and languages -->

The Rune-only part of `lib/binfmt`: DWARF v2–v5 (`.debug_line`, `.debug_info`,
`.eh_frame`/CFI unwind), WebAssembly modules and objects, the decompression of
`SHF_COMPRESSED` ELF sections, the unified auto-detecting reader with its
cross-platform object builder and mini static linker, and the
`readelf`/`objdump`-style `Pretty` and JSON formatters. Split out of
`lib/binfmt` so the ELF, PE, Mach-O and `ar` codecs the native back end links
build with MLton and Poly/ML without `lib/compress`, `lib/pretty` or `lib/json`
(docs/plans/performance/ir-and-optimization.md, M12).

## Modules

- `BinfmtDwarf` (`BINFMT_DWARF`) — DWARF v2–v5 `.debug_line`, `.debug_info`, and `.eh_frame` CFI unwind codec & evaluator.
- `BinfmtWasm` (`BINFMT_WASM`) — WebAssembly binary module and relocatable object codec.
- `BinfmtElfCompressed` (`BINFMT_ELF_COMPRESSED`) — Section data of `SHF_COMPRESSED` ELF sections, inflated (zlib, zstd).
- `BinfmtObj` (`BINFMT_OBJ`) — Unified auto-detecting reader, address/source lookup, cross-platform object builder, and mini static linker.
- `BinfmtPretty` (`BINFMT_PRETTY`) — `readelf`/`objdump`/`nm`-style pretty dumps and JSON export.
