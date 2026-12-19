# structure BinfmtPe

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **BinfmtPe**

|  |  |
| --- | --- |
| Signature | [`BINFMT_PE`](../sig/BINFMT_PE.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_pe.sml](../../../../lib/binfmt/binfmt_pe.sml) |

## Synopsis

```sml
structure BinfmtPe :> BINFMT_PE
```

Complete Windows COFF (.obj) &amp; PE32/PE32+ (.exe/.dll) reader and writer
(docs/plans/lib/binfmt.md, M4).

## Members

What each means is on [`BINFMT_PE`](../sig/BINFMT_PE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`base_reloc`](../sig/BINFMT_PE.md#type-base_reloc) | `{relocType : int, rva : Word32.word}` |
| type | [`coff_header`](../sig/BINFMT_PE.md#type-coff_header) | `{arch : BinfmtArch.arch, characteristics : int, kind : pe_kind, machine : int, numberOfSections : int, numberOfSymbols : int, pointerToSymbolTable : int, sizeOfOptionalHeader : int, timestamp : Word32.word}` |
| type | [`coff_reloc_spec`](../sig/BINFMT_PE.md#type-coff_reloc_spec) | `{kind : BinfmtArch.reloc_kind, offset : Word32.word, sectionName : string, symName : string}` |
| type | [`coff_section_spec`](../sig/BINFMT_PE.md#type-coff_section_spec) | `{characteristics : Word32.word, data : Word8Vector.vector, name : string}` |
| type | [`coff_symbol_spec`](../sig/BINFMT_PE.md#type-coff_symbol_spec) | `{isExternal : bool, isFunction : bool, name : string, sectionName : string option, value : Word32.word}` |
| type | [`export_entry`](../sig/BINFMT_PE.md#type-export_entry) | `{name : string option, ordinal : int, rva : Word32.word}` |
| type | [`import_entry`](../sig/BINFMT_PE.md#type-import_entry) | `{dllName : string, functions : string list}` |
| type | [`optional_header`](../sig/BINFMT_PE.md#type-optional_header) | `{checksum : Word32.word, dataDirectories : (Word32.word * Word32.word) vector, dllCharacteristics : int, entryPointRva : Word32.word, fileAlignment : int, imageBase : IntInf.int, isPe32Plus : bool, sectionAlignment : int, sizeOfHeaders : int, sizeOfImage : int, subsystem : int}` |
| type | [`pdb_info`](../sig/BINFMT_PE.md#type-pdb_info) | `{age : Word32.word, guid : Word8Vector.vector, path : string}` |
| type | [`pe`](../sig/BINFMT_PE.md#type-pe) | `{baseRelocs : base_reloc list, coff : coff_header, exports : export_entry list, imports : import_entry list, optional : optional_header option, pdb : pdb_info option, relocations : relocation list, runtimeFunctions : runtime_function list, sections : section list, symbols : symbol list}` |
| datatype | [`pe_kind`](../sig/BINFMT_PE.md#type-pe_kind) | `CoffObject` &#124; `Pe32` &#124; `Pe32Plus` |
| type | [`relocation`](../sig/BINFMT_PE.md#type-relocation) | `{kind : BinfmtArch.reloc_kind, rawType : int, sectionIndex : int, symbolIndex : int, symbolName : string, virtualAddress : Word32.word}` |
| type | [`runtime_function`](../sig/BINFMT_PE.md#type-runtime_function) | `{beginRva : Word32.word, endRva : Word32.word, unwindInfoRva : Word32.word}` |
| type | [`section`](../sig/BINFMT_PE.md#type-section) | `{characteristics : Word32.word, data : Word8Vector.vector, index : int, name : string, numberOfRelocations : int, pointerToRawData : int, pointerToRelocations : int, sizeOfRawData : int, virtualAddress : Word32.word, virtualSize : int}` |
| type | [`symbol`](../sig/BINFMT_PE.md#type-symbol) | `{index : int, name : string, sectionNumber : int, storageClass : int, symType : int, value : Word32.word}` |
| val | [`computePeChecksum`](../sig/BINFMT_PE.md#val-computepechecksum) | `Word8Vector.vector -> Word32.word` |
| val | [`encodeCoff`](../sig/BINFMT_PE.md#val-encodecoff) | `{arch : BinfmtArch.arch, relocations : coff_reloc_spec list, sections : coff_section_spec list, symbols : coff_symbol_spec list} -> Word8Vector.vector` |
| val | [`encodePe64`](../sig/BINFMT_PE.md#val-encodepe64) | `{arch : BinfmtArch.arch, code : Word8Vector.vector, data : Word8Vector.vector, entryOffset : Word32.word, imageBase : IntInf.int, rdata : Word8Vector.vector, subsystem : int} -> Word8Vector.vector` |
| val | [`isCoff`](../sig/BINFMT_PE.md#val-iscoff) | `Word8Vector.vector -> bool` |
| val | [`isPe`](../sig/BINFMT_PE.md#val-ispe) | `Word8Vector.vector -> bool` |
| val | [`parse`](../sig/BINFMT_PE.md#val-parse) | `{maxArchiveMembers : int, maxDecompressedBytes : int, maxDwarfDepth : int, maxFileBytes : int, maxRelocations : int, maxSections : int, maxSegments : int, maxSymbols : int, mode : BinfmtLimits.parse_mode} -> Word8Vector.vector -> pe` |
| val | [`relocKindFromCoff`](../sig/BINFMT_PE.md#val-relockindfromcoff) | `BinfmtArch.arch * int -> BinfmtArch.reloc_kind` |
| val | [`relocKindToCoff`](../sig/BINFMT_PE.md#val-relockindtocoff) | `BinfmtArch.arch * BinfmtArch.reloc_kind -> int` |
| val | [`rvaToOffset`](../sig/BINFMT_PE.md#val-rvatooffset) | `pe * Word32.word -> int option` |
| val | [`scnCntCode`](../sig/BINFMT_PE.md#val-scncntcode) | `Word32.word` |
| val | [`scnCntInitializedData`](../sig/BINFMT_PE.md#val-scncntinitializeddata) | `Word32.word` |
| val | [`scnCntUninitializedData`](../sig/BINFMT_PE.md#val-scncntuninitializeddata) | `Word32.word` |
| val | [`scnMemExecute`](../sig/BINFMT_PE.md#val-scnmemexecute) | `Word32.word` |
| val | [`scnMemRead`](../sig/BINFMT_PE.md#val-scnmemread) | `Word32.word` |
| val | [`scnMemWrite`](../sig/BINFMT_PE.md#val-scnmemwrite) | `Word32.word` |

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_pe.sml; do not edit.</sub>
