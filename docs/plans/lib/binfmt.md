# Roadmap: Pure Standard ML Cross-Platform Executable, Object, Archive, and Debug/Unwind Library (`lib/binfmt`)

**Status:** Complete (`M0`–`M12`, 2026-12-19; owner confirmed `D1` reuse of 6-host-portable `Leb128` in `lib/binary` + `lib/compress`/`lib/digest`/`lib/pretty`/`lib/json`, `D2` full ELF32/64 LE+BE + PE32/PE32+/COFF + Mach-O 32/64/Fat + GNU/BSD/COFF `ar` + DWARF v2-v5/`.eh_frame` + WebAssembly, `D3` read + write + surgical edit + cross-platform `BinfmtObj.buildObject` + mini relocation linker leaving ISA instruction codecs to a separate layer, `D4` `RuneOnly` policy for `lib/binfmt` & `examples/binfmt/*` with strictly Basis-portable code so `runeopt` can adopt it cleanly, and `D5` 3-tier `bin/rune-external binfmtconf` verified against live GNU Binutils 2.42 / GCC 13.3 incl. link-and-execute + standalone ELF execution, LLVM 18.1.3 10-target `clang` + `llvm-readobj` + `llvm-dwarfdump --verify`, MinGW-w64 PE/COFF, and `gdb` plus `--binfmt-corpus DIR`).

`lib/binfmt` provides Rune's pure-SML executable, relocatable object, static archive, and debug/unwind binary-format foundation—designed to power Rune's native code generator (`runeopt`), debugger (`lib/dap`), JIT loader, assembler/disassembler, and linker across Linux/BSD, Windows, macOS, and WebAssembly:

- **6-Host-Portable `lib/binary` `Leb128` Reuse (`M1`, zero `rune.plan` churn):** Reuses `lib/binary`'s 6-host-portable `Leb128` (`decodeUnsigned`, `decodeSigned`, `pushUnsigned`, `pushSigned`) from `lib-refactor2` with $O(1)$ terminator-bound checks for DWARF, Mach-O, and WebAssembly.
- **11 Sealed Demand-Loaded Modules in `lib/binfmt` (`M2`–`M8`):**
  - `BinfmtError`, `BinfmtLimits`, `BinfmtArch` (cross-platform targets, triples, neutral relocation kinds, `applyRelocation` patcher).
  - `BinfmtElf` (ELF32 & ELF64 LE+BE, `SHF_COMPRESSED` zlib/zstd, `SHN_XINDEX`, phdrs/shdrs/symtab/rela/rel/dynamic/notes, linkable `ET_REL` + standalone `ET_EXEC` writers, surgical section/note/build-ID updates).
  - `BinfmtPe` (Windows COFF `.obj` + PE32/PE32+ `.exe`/`.dll`, DOS/MZ, Optional Header, Imports, Exports, `.reloc`, `.pdata`, Debug Directory, RFC 1071 PE checksum, RVA<->offset).
  - `BinfmtMacho` (Mach-O 32/64 LE+BE & Universal Fat `FAT_MAGIC`/`FAT_MAGIC_64`, load commands, object relocations, symtab, dylibs, `LC_MAIN`, `LC_UUID`, `LC_BUILD_VERSION`, ad-hoc SHA-256 `LC_CODE_SIGNATURE`).
  - `BinfmtAr` (Unix GNU/SysV `/`/`/SYM64/`/`//`, BSD/macOS `#1/`/`__.SYMDEF`, Windows COFF `.lib`, automatic symbol-index builder).
  - `BinfmtDwarf` (DWARF v2–v5 `.debug_line`, `.debug_info`/`.debug_abbrev`/`.debug_str`, and `.eh_frame`/`.debug_frame` CIE/FDE CFI unwind codec & evaluator).
  - `BinfmtWasm` (WebAssembly binary module & LLVM relocatable `linking`/`reloc.*` object codec).
  - `BinfmtObj` (auto-detecting unified reader, `symbolAtAddress`/`sourceLocationAtAddress`, cross-platform `buildObject` emitting ELF/COFF/Mach-O, mini static linker & relocation resolver) and `BinfmtPretty` (`readelf`/`objdump`/`nm`-style pretty dumps + JSON export).

---

## Owner-Confirmed Architectural Decisions (`D1`–`D5`)

- **D1 (`lib/binary` `Leb128` reuse):** Reuse 6-host-portable `Leb128` in `lib/binary` (added by `lib-refactor2`, zero `rune.plan` churn); build `lib/binfmt` over `binary unicode digest compress pretty json` (pruning dead `requires`).
- **D2 (Format breadth):** Include ELF32/64 (LE & BE), PE32/PE32+/COFF, Mach-O 32/64 & Universal Fat, GNU/BSD/COFF `ar`, DWARF v2–v5 & `.eh_frame`/CFI, and WebAssembly (`BinfmtWasm`).
- **D3 (Capabilities & boundary):** Full read, write, surgical update, cross-platform object builder, DWARF/CFI writer, and mini relocation linker; machine instruction encoding/disassembly remains in a separate layer above `lib/binfmt`.
- **D4 (Host-portability policy):** Mark `lib/binfmt` and `examples/binfmt/*` as `RuneOnly` while keeping `lib/binary` 6-host-portable and `lib/binfmt` strictly Basis-portable so `runeopt` can adopt it cleanly later.
- **D5 (`bin/rune-external binfmtconf` oracles):** Offline KATs (`--no-oracle`), live GNU Binutils 2.42 / GCC 13.3 (real link-and-execute of Rune `.o`/`.a` + standalone Linux ELF64 execution), live LLVM 18.1.3 10-target `clang` + `llvm-readobj` + `llvm-dwarfdump --verify`, live MinGW-w64 PE32/PE32+ & COFF link, live `gdb`, plus `--binfmt-corpus DIR`.

---

## Status & Milestone DAG (`M0`–`M12`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote roadmap to `docs/plans/lib/binfmt.md` | Owner approval | Done |
| **M1** | **6-host-portable `lib/binary` `Leb128` reuse:** Wire DWARF, Mach-O, and WebAssembly onto `lib/binary`'s `Leb128` with $O(1)$ terminator bounds | M0 | Done |
| **M2** | **`lib/binfmt` foundation:** `BinfmtError`, `BinfmtLimits`, `BinfmtArch` (targets, triples, unified relocation kinds, `applyRelocation`) | M1 | Done |
| **M3** | **`BinfmtElf`:** ELF32/64 (LE & BE) reader (`SHF_COMPRESSED`, `SHN_XINDEX`, phdrs/shdrs/symtab/rela/rel/dynamic/notes), linkable `ET_REL` + standalone `ET_EXEC` writer, surgical updates | M2 | Done |
| **M4** | **`BinfmtPe`:** COFF (`.obj`) & PE32/PE32+ (`.exe`/`.dll`) reader & writer (DOS/MZ, Optional Header, Imports, Exports, `.reloc`, `.pdata`, Debug Dir, PE checksum) | M2 | Done |
| **M5** | **`BinfmtMacho`:** Mach-O 32/64 (LE & BE) & Universal Fat (`FAT_MAGIC`/`FAT_MAGIC_64`) reader & writer (segments, sections, relocations, symtab, dylibs, `LC_MAIN`, `LC_UUID`, `LC_BUILD_VERSION`, ad-hoc SHA-256 `LC_CODE_SIGNATURE`) | M2 | Done |
| **M6** | **`BinfmtAr`:** GNU/SysV (`/`/`/SYM64/`/`//`), BSD/macOS (`#1/`/`__.SYMDEF`), and Windows COFF `.lib` archive reader & writer with automatic symbol-table generation | M3, M4, M5 | Done |
| **M7** | **`BinfmtDwarf`:** DWARF v2–v5 `.debug_line`, `.debug_info`/`.debug_abbrev`/`.debug_str`, and `.eh_frame`/`.debug_frame` CFI unwind decoder, evaluator & encoder | M1, M2 | Done |
| **M8** | **`BinfmtWasm`, `BinfmtObj` & `BinfmtPretty`:** WASM codec, unified auto-detecting `BinfmtObj.parse`, `symbolAtAddress`/`sourceLocationAtAddress`, cross-platform `BinfmtObj.buildObject`, mini static linker/relocator, `Pretty` & JSON dumps | M3–M7 | Done |
| **M9** | **Unit, QuickCheck, Benchmark & 16 MiB Fixed-Heap Bomb Proof:** `tests/lib/binary/`, `tests/lib/binfmt/*`, and `tests/runner/binfmt-bomb-bound.sml` (`lib/binfmt/@bomb-bound`) | M8 | Done |
| **M10** | **Multi-Engine Conformance Runner (`bin/rune-external binfmtconf`):** offline KATs + live GNU Binutils 2.42 / GCC 13.3, LLVM 18.1.3 10-target + `llvm-dwarfdump --verify`, MinGW-w64 PE/COFF, `gdb`, + `--binfmt-corpus DIR` | M9 | Done |
| **M11** | **5 Standalone Examples (`examples/binfmt/`, `RuneOnly`)** | M9 | Done |
| **M12** | **Repo Wiring, `runedoc` & Final Verification:** `Makefile`, `AGENTS.md`, `tests/runner/*`, `docs/lib/{binfmt,index,README.md}`, `make docs && make check-docs`, full `bin/rune-test`, and `bin/rune-external binfmtconf --require-oracles` | M10, M11 | Done |

---

## Library Structure

- **`lib/binfmt`** (11 sealed `RuneOnly` demand-loaded modules):
  `BinfmtError`, `BinfmtLimits`, `BinfmtArch`, `BinfmtElf`, `BinfmtPe`, `BinfmtMacho`, `BinfmtAr`, `BinfmtDwarf`, `BinfmtWasm`, `BinfmtObj`, `BinfmtPretty`.

## Examples (`examples/binfmt/`, `RuneOnly`)

1. `examples/binfmt/inspect_self_binary.build` — Inspect Rune's own native ELF64 runtime (`bin/runevm`) and static archive (`build/librune.a`), printing headers, segments, sections, symbols, and `Pretty`/JSON reports.
2. `examples/binfmt/emit_and_link_elf_object.build` — Emit a linkable ELF64 x86-64 `.o` object with machine code, PC-relative relocation, DWARF `.debug_line`, and `.eh_frame` CFI, plus a standalone minimal static Linux x86-64 ELF64 executable.
3. `examples/binfmt/cross_platform_objects.build` — Emit valid relocatable objects for Linux ELF64 (x86-64 & AArch64), Windows COFF (x86-64), macOS Mach-O 64 (x86-64 & ARM64 + Universal Fat Binary), and a Unix `ar` archive from one neutral `BinfmtObj.object_spec`.
4. `examples/binfmt/mini_linker_and_relocator.build` — Link two separate object files + a static `.a` archive in pure SML using `BinfmtObj` relocation resolution (`Abs64`, `PcRel32`) into an executable ELF64 image.
5. `examples/binfmt/dwarf_debugger_lookup.build` — Encode and decode DWARF v4/v5 `.debug_line`, `.debug_info`, and `.eh_frame` CFI unwind tables, mapping machine PCs to `(file, line, col)` and CFA/register unwind rules.
