# structure BinfmtElf

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **BinfmtElf**

|  |  |
| --- | --- |
| Signature | [`BINFMT_ELF`](../sig/BINFMT_ELF.md) |
| Status | required |
| Members | 55 |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_elf.sml](../../../../lib/binfmt/binfmt_elf.sml) |

## Synopsis

```sml
structure BinfmtElf :> BINFMT_ELF
```

Complete ELF32 &amp; ELF64 (little- and big-endian) reader, SHF\_COMPRESSED
decompressor, linkable ET\_REL and standalone ET\_EXEC writer
(docs/plans/lib/binfmt.md, M3).

## Members

What each means is on [`BINFMT_ELF`](../sig/BINFMT_ELF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`dynamic_entry`](../sig/BINFMT_ELF.md#type-dynamic_entry) | `{strValue : string option, tag : IntInf.int, value : IntInf.int}` |
| type | [`elf`](../sig/BINFMT_ELF.md#type-elf) | `{dynSymbols : symbol list, dynamic : dynamic_entry list, header : header, interp : string option, notes : note list, phdrs : phdr list, relocations : relocation list, sections : section list, symbols : symbol list}` |
| datatype | [`elf_type`](../sig/BINFMT_ELF.md#type-elf_type) | `EtNone` &#124; `EtRel` &#124; `EtExec` &#124; `EtDyn` &#124; `EtCore` &#124; `EtOther` |
| type | [`header`](../sig/BINFMT_ELF.md#type-header) | `{abiVersion : int, arch : BinfmtArch.arch, elfType : elf_type, endian : Binary.order, entry : IntInf.int, flags : Word32.word, machine : int, osAbi : int, phnum : int, phoff : IntInf.int, shnum : int, shoff : IntInf.int, shstrndx : int, width : BinfmtArch.bit_width}` |
| type | [`note`](../sig/BINFMT_ELF.md#type-note) | `{desc : Word8Vector.vector, name : string, noteType : Word32.word}` |
| type | [`obj_reloc`](../sig/BINFMT_ELF.md#type-obj_reloc) | `{addend : IntInf.int, kind : BinfmtArch.reloc_kind, offset : IntInf.int, sectionName : string, symName : string}` |
| type | [`obj_section`](../sig/BINFMT_ELF.md#type-obj_section) | `{addrAlign : IntInf.int, data : Word8Vector.vector, entSize : IntInf.int, flags : IntInf.int, name : string, shType : Word32.word}` |
| type | [`obj_symbol`](../sig/BINFMT_ELF.md#type-obj_symbol) | `{bind : sym_bind, name : string, sectionName : string option, size : IntInf.int, symType : sym_type, value : IntInf.int, visibility : sym_vis}` |
| type | [`phdr`](../sig/BINFMT_ELF.md#type-phdr) | `{align : IntInf.int, filesz : IntInf.int, flags : Word32.word, memsz : IntInf.int, offset : IntInf.int, pType : Word32.word, paddr : IntInf.int, vaddr : IntInf.int}` |
| type | [`relocation`](../sig/BINFMT_ELF.md#type-relocation) | `{addend : IntInf.int, kind : BinfmtArch.reloc_kind, offset : IntInf.int, rawType : int, sectionIndex : int, symIndex : int, symName : string, targetSectionIndex : int}` |
| type | [`section`](../sig/BINFMT_ELF.md#type-section) | `{addr : IntInf.int, addrAlign : IntInf.int, data : Word8Vector.vector, entSize : IntInf.int, flags : IntInf.int, index : int, info : int, link : int, name : string, offset : IntInf.int, shType : Word32.word, size : IntInf.int}` |
| datatype | [`sym_bind`](../sig/BINFMT_ELF.md#type-sym_bind) | `StbLocal` &#124; `StbGlobal` &#124; `StbWeak` &#124; `StbOther` |
| datatype | [`sym_type`](../sig/BINFMT_ELF.md#type-sym_type) | `SttNotype` &#124; `SttObject` &#124; `SttFunc` &#124; `SttSection` &#124; `SttFile` &#124; `SttCommon` &#124; `SttTls` &#124; `SttOther` |
| datatype | [`sym_vis`](../sig/BINFMT_ELF.md#type-sym_vis) | `StvDefault` &#124; `StvInternal` &#124; `StvHidden` &#124; `StvProtected` |
| type | [`symbol`](../sig/BINFMT_ELF.md#type-symbol) | `{bind : sym_bind, index : int, name : string, shndx : int, size : IntInf.int, symType : sym_type, value : IntInf.int, visibility : sym_vis}` |
| val | [`buildId`](../sig/BINFMT_ELF.md#val-buildid) | `elf -> Word8Vector.vector option` |
| val | [`encodeExecutable`](../sig/BINFMT_ELF.md#val-encodeexecutable) | `{baseAddr : IntInf.int, code : Word8Vector.vector, data : Word8Vector.vector, entryOffset : IntInf.int, extraSections : obj_section list, rodata : Word8Vector.vector, symbols : obj_symbol list, target : {arch : BinfmtArch.arch, endian : Binary.order, format : BinfmtArch.format_kind, os : BinfmtArch.os_abi, width : BinfmtArch.bit_width}} -> Word8Vector.vector` |
| val | [`encodeNote`](../sig/BINFMT_ELF.md#val-encodenote) | `note -> Word8Vector.vector` |
| val | [`encodeObject`](../sig/BINFMT_ELF.md#val-encodeobject) | `{relocations : obj_reloc list, sections : obj_section list, symbols : obj_symbol list, target : {arch : BinfmtArch.arch, endian : Binary.order, format : BinfmtArch.format_kind, os : BinfmtArch.os_abi, width : BinfmtArch.bit_width}} -> Word8Vector.vector` |
| val | [`findSection`](../sig/BINFMT_ELF.md#val-findsection) | `string * elf -> section option` |
| val | [`isElf`](../sig/BINFMT_ELF.md#val-iself) | `Word8Vector.vector -> bool` |
| val | [`neededLibs`](../sig/BINFMT_ELF.md#val-neededlibs) | `elf -> string list` |
| val | [`parse`](../sig/BINFMT_ELF.md#val-parse) | `{maxArchiveMembers : int, maxDecompressedBytes : int, maxDwarfDepth : int, maxFileBytes : int, maxRelocations : int, maxSections : int, maxSegments : int, maxSymbols : int, mode : BinfmtLimits.parse_mode} -> Word8Vector.vector -> elf` |
| val | [`pfR`](../sig/BINFMT_ELF.md#val-pfr) | `Word32.word` |
| val | [`pfW`](../sig/BINFMT_ELF.md#val-pfw) | `Word32.word` |
| val | [`pfX`](../sig/BINFMT_ELF.md#val-pfx) | `Word32.word` |
| val | [`ptDynamic`](../sig/BINFMT_ELF.md#val-ptdynamic) | `Word32.word` |
| val | [`ptGnuEhFrame`](../sig/BINFMT_ELF.md#val-ptgnuehframe) | `Word32.word` |
| val | [`ptGnuRelro`](../sig/BINFMT_ELF.md#val-ptgnurelro) | `Word32.word` |
| val | [`ptGnuStack`](../sig/BINFMT_ELF.md#val-ptgnustack) | `Word32.word` |
| val | [`ptInterp`](../sig/BINFMT_ELF.md#val-ptinterp) | `Word32.word` |
| val | [`ptLoad`](../sig/BINFMT_ELF.md#val-ptload) | `Word32.word` |
| val | [`ptNote`](../sig/BINFMT_ELF.md#val-ptnote) | `Word32.word` |
| val | [`relocKindFromElf`](../sig/BINFMT_ELF.md#val-relockindfromelf) | `BinfmtArch.arch * int -> BinfmtArch.reloc_kind` |
| val | [`relocKindToElf`](../sig/BINFMT_ELF.md#val-relockindtoelf) | `BinfmtArch.arch * BinfmtArch.reloc_kind -> int` |
| val | [`sectionDataDecompressed`](../sig/BINFMT_ELF.md#val-sectiondatadecompressed) | `{maxArchiveMembers : int, maxDecompressedBytes : int, maxDwarfDepth : int, maxFileBytes : int, maxRelocations : int, maxSections : int, maxSegments : int, maxSymbols : int, mode : BinfmtLimits.parse_mode} -> elf * section -> Word8Vector.vector` |
| val | [`setBuildId`](../sig/BINFMT_ELF.md#val-setbuildid) | `Word8Vector.vector * Word8Vector.vector -> Word8Vector.vector` |
| val | [`shfAlloc`](../sig/BINFMT_ELF.md#val-shfalloc) | `IntInf.int` |
| val | [`shfCompressed`](../sig/BINFMT_ELF.md#val-shfcompressed) | `IntInf.int` |
| val | [`shfExecInstr`](../sig/BINFMT_ELF.md#val-shfexecinstr) | `IntInf.int` |
| val | [`shfInfoLink`](../sig/BINFMT_ELF.md#val-shfinfolink) | `IntInf.int` |
| val | [`shfMerge`](../sig/BINFMT_ELF.md#val-shfmerge) | `IntInf.int` |
| val | [`shfStrings`](../sig/BINFMT_ELF.md#val-shfstrings) | `IntInf.int` |
| val | [`shfWrite`](../sig/BINFMT_ELF.md#val-shfwrite) | `IntInf.int` |
| val | [`shtDynamic`](../sig/BINFMT_ELF.md#val-shtdynamic) | `Word32.word` |
| val | [`shtDynsym`](../sig/BINFMT_ELF.md#val-shtdynsym) | `Word32.word` |
| val | [`shtNobits`](../sig/BINFMT_ELF.md#val-shtnobits) | `Word32.word` |
| val | [`shtNote`](../sig/BINFMT_ELF.md#val-shtnote) | `Word32.word` |
| val | [`shtNull`](../sig/BINFMT_ELF.md#val-shtnull) | `Word32.word` |
| val | [`shtProgbits`](../sig/BINFMT_ELF.md#val-shtprogbits) | `Word32.word` |
| val | [`shtRel`](../sig/BINFMT_ELF.md#val-shtrel) | `Word32.word` |
| val | [`shtRela`](../sig/BINFMT_ELF.md#val-shtrela) | `Word32.word` |
| val | [`shtStrtab`](../sig/BINFMT_ELF.md#val-shtstrtab) | `Word32.word` |
| val | [`shtSymtab`](../sig/BINFMT_ELF.md#val-shtsymtab) | `Word32.word` |
| val | [`vaddrToOffset`](../sig/BINFMT_ELF.md#val-vaddrtooffset) | `elf * IntInf.int -> IntInf.int option` |

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_elf.sml; do not edit.</sub>
