# Object Formats, Static Linker, and Binary Inspection

<!-- Area: Compiler and languages -->

The Rune-only part of `lib/binfmt`: WebAssembly modules and objects, the
decompression of `SHF_COMPRESSED` ELF sections, the unified auto-detecting
reader with its cross-platform object builder and mini static linker, and the
`readelf`/`objdump`-style `Pretty` and JSON formatters. Split out of
`lib/binfmt` so the ELF, PE, Mach-O, `ar` and DWARF codecs the native back end
links build with MLton and Poly/ML without `lib/compress`, `lib/pretty` or
`lib/json` (docs/plans/performance/ir-and-optimization.md, M12 and M17).

## Modules

- `BinfmtWasm` (`BINFMT_WASM`) — WebAssembly binary module and relocatable object codec.
- `BinfmtElfCompressed` (`BINFMT_ELF_COMPRESSED`) — Section data of `SHF_COMPRESSED` ELF sections, inflated (zlib, zstd).
- `BinfmtObj` (`BINFMT_OBJ`) — Unified auto-detecting reader, address/source lookup, cross-platform object builder, and mini static linker.
- `BinfmtPretty` (`BINFMT_PRETTY`) — `readelf`/`objdump`/`nm`-style pretty dumps and JSON export.
