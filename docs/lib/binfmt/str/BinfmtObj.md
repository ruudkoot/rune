# structure BinfmtObj

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **BinfmtObj**

|  |  |
| --- | --- |
| Signature | [`BINFMT_OBJ`](../sig/BINFMT_OBJ.md) |
| Status | required |
| Members | 18 |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_obj.sml](../../../../lib/binfmt/binfmt_obj.sml) |

## Synopsis

```sml
structure BinfmtObj :> BINFMT_OBJ
```

Unified cross-platform binary reader, debugger lookups, cross-platform
object builder (ELF/COFF/Mach-O), and mini static linker
(docs/plans/lib/binfmt.md, M8).

## Members

What each means is on [`BINFMT_OBJ`](../sig/BINFMT_OBJ.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`binary`](../sig/BINFMT_OBJ.md#type-binary) | `{buildId : Word8Vector.vector option, ehFrame : {cies : {augmentation : string, codeAlign : int, dataAlign : int, fdeEncoding : int, initialOps : BinfmtDwarf.cfi_op list, offset : int, retAddrReg : int, version : int} list, fdes : {cieOffset : int, offset : int, ops : BinfmtDwarf.cfi_op list, pcBegin : IntInf.int, pcRange : IntInf.int} list} option, entryPoint : IntInf.int option, exports : string list, imports : string list, kind : obj_kind, linePrograms : {directories : string list, files : string list, rows : {address : IntInf.int, column : int, endSequence : bool, file : string, isStmt : bool, line : int} list, version : int} list, relocations : relocation list, sections : section list, symbols : symbol list, target : {arch : BinfmtArch.arch, endian : Binary.order, format : BinfmtArch.format_kind, os : BinfmtArch.os_abi, width : BinfmtArch.bit_width}}` |
| type | [`build_reloc`](../sig/BINFMT_OBJ.md#type-build_reloc) | `{addend : IntInf.int, kind : BinfmtArch.reloc_kind, offset : IntInf.int, sectionName : string, symName : string}` |
| type | [`build_section`](../sig/BINFMT_OBJ.md#type-build_section) | `{align : int, data : Word8Vector.vector, kind : section_kind, name : string}` |
| type | [`build_symbol`](../sig/BINFMT_OBJ.md#type-build_symbol) | `{isFunction : bool, isGlobal : bool, name : string, offset : IntInf.int, sectionName : string option, size : IntInf.int}` |
| datatype | [`obj_kind`](../sig/BINFMT_OBJ.md#type-obj_kind) | `Object` &#124; `Executable` &#124; `SharedLibrary` &#124; `CoreDump` &#124; `Archive` |
| type | [`object_spec`](../sig/BINFMT_OBJ.md#type-object_spec) | `{relocations : build_reloc list, sections : build_section list, symbols : build_symbol list, target : {arch : BinfmtArch.arch, endian : Binary.order, format : BinfmtArch.format_kind, os : BinfmtArch.os_abi, width : BinfmtArch.bit_width}}` |
| type | [`relocation`](../sig/BINFMT_OBJ.md#type-relocation) | `{addend : IntInf.int, kind : BinfmtArch.reloc_kind, offset : IntInf.int, sectionName : string, symbolName : string}` |
| type | [`section`](../sig/BINFMT_OBJ.md#type-section) | `{addr : IntInf.int, align : int, data : Word8Vector.vector, kind : section_kind, name : string, size : IntInf.int}` |
| datatype | [`section_kind`](../sig/BINFMT_OBJ.md#type-section_kind) | `Code` &#124; `ReadOnlyData` &#124; `Data` &#124; `Bss` &#124; `Debug` &#124; `Metadata` &#124; `OtherSection` |
| type | [`symbol`](../sig/BINFMT_OBJ.md#type-symbol) | `{address : IntInf.int, isDefined : bool, isFunction : bool, isGlobal : bool, name : string, sectionName : string option, size : IntInf.int}` |
| val | [`buildObject`](../sig/BINFMT_OBJ.md#val-buildobject) | `object_spec -> Word8Vector.vector` |
| val | [`findSection`](../sig/BINFMT_OBJ.md#val-findsection) | `string * binary -> section option` |
| val | [`findSymbol`](../sig/BINFMT_OBJ.md#val-findsymbol) | `string * binary -> symbol option` |
| val | [`linkElf64`](../sig/BINFMT_OBJ.md#val-linkelf64) | `{archives : Word8Vector.vector list, baseAddr : IntInf.int, entrySymbol : string, objects : Word8Vector.vector list, target : {arch : BinfmtArch.arch, endian : Binary.order, format : BinfmtArch.format_kind, os : BinfmtArch.os_abi, width : BinfmtArch.bit_width}} -> Word8Vector.vector` |
| val | [`parse`](../sig/BINFMT_OBJ.md#val-parse) | `{maxArchiveMembers : int, maxDecompressedBytes : int, maxDwarfDepth : int, maxFileBytes : int, maxRelocations : int, maxSections : int, maxSegments : int, maxSymbols : int, mode : BinfmtLimits.parse_mode} -> Word8Vector.vector -> binary` |
| val | [`parseFile`](../sig/BINFMT_OBJ.md#val-parsefile) | `{maxArchiveMembers : int, maxDecompressedBytes : int, maxDwarfDepth : int, maxFileBytes : int, maxRelocations : int, maxSections : int, maxSegments : int, maxSymbols : int, mode : BinfmtLimits.parse_mode} -> string -> binary` |
| val | [`sourceLocationAtAddress`](../sig/BINFMT_OBJ.md#val-sourcelocationataddress) | `binary * IntInf.int -> {address : IntInf.int, column : int, endSequence : bool, file : string, isStmt : bool, line : int} option` |
| val | [`symbolAtAddress`](../sig/BINFMT_OBJ.md#val-symbolataddress) | `binary * IntInf.int -> symbol option` |

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_obj.sml; do not edit.</sub>
