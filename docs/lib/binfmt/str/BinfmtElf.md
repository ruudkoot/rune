# structure BinfmtElf

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **BinfmtElf**

|  |  |
| --- | --- |
| Signature | [`BINFMT_ELF`](../sig/BINFMT_ELF.md) |
| Status | required |
| Members | 127 |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_elf.sml](../../../../lib/binfmt/binfmt_elf.sml) |

## Synopsis

```sml
structure BinfmtElf :> BINFMT_ELF
```

Complete ELF32 &amp; ELF64 (little- and big-endian) reader, SHF\_COMPRESSED
header reader, linkable ET\_REL and standalone ET\_EXEC writer
(docs/plans/lib/binfmt.md, M3).

## Members

What each means is on [`BINFMT_ELF`](../sig/BINFMT_ELF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`contents`](../sig/BINFMT_ELF.md#type-contents) | `Bytes` &#124; `NoBits` |
| type | [`dynamic_entry`](../sig/BINFMT_ELF.md#type-dynamic_entry) | `{strValue : string option, tag : IntInf.int, value : IntInf.int}` |
| type | [`elf`](../sig/BINFMT_ELF.md#type-elf) | `{dynSymbols : symbol list, dynamic : dynamic_entry list, header : header, interp : string option, notes : note list, phdrs : phdr list, relocations : relocation list, sections : section list, symbols : symbol list}` |
| datatype | [`elf_type`](../sig/BINFMT_ELF.md#type-elf_type) | `EtNone` &#124; `EtRel` &#124; `EtExec` &#124; `EtDyn` &#124; `EtCore` &#124; `EtOther` |
| type | [`header`](../sig/BINFMT_ELF.md#type-header) | `{abiVersion : int, arch : BinfmtArch.arch, elfType : elf_type, endian : Binary.order, entry : IntInf.int, flags : Word32.word, machine : int, osAbi : int, phnum : int, phoff : IntInf.int, shnum : int, shoff : IntInf.int, shstrndx : int, width : BinfmtArch.bit_width}` |
| type | [`note`](../sig/BINFMT_ELF.md#type-note) | `{desc : Word8Vector.vector, name : string, noteType : Word32.word}` |
| type | [`obj_reloc`](../sig/BINFMT_ELF.md#type-obj_reloc) | `{addend : IntInf.int, kind : BinfmtArch.reloc_kind, offset : IntInf.int, sectionName : string, symName : string}` |
| type | [`obj_section`](../sig/BINFMT_ELF.md#type-obj_section) | `{addrAlign : IntInf.int, data : Word8Vector.vector, entSize : IntInf.int, flags : IntInf.int, name : string, shType : Word32.word}` |
| type | [`obj_symbol`](../sig/BINFMT_ELF.md#type-obj_symbol) | `{bind : sym_bind, name : string, sectionName : string option, size : IntInf.int, symType : sym_type, value : IntInf.int, visibility : sym_vis}` |
| type | [`phdr`](../sig/BINFMT_ELF.md#type-phdr) | `{align : IntInf.int, filesz : IntInf.int, flags : Word32.word, memsz : IntInf.int, offset : IntInf.int, pType : Word32.word, paddr : IntInf.int, vaddr : IntInf.int}` |
| type | [`rel_reloc`](../sig/BINFMT_ELF.md#type-rel_reloc) | `{addend : IntInf.int, offset : IntInf.int, rawType : int, target : reloc_target}` |
| type | [`rel_section`](../sig/BINFMT_ELF.md#type-rel_section) | `{addrAlign : IntInf.int, contents : contents, entSize : IntInf.int, flags : IntInf.int, name : string, shType : Word32.word}` |
| type | [`rel_symbol`](../sig/BINFMT_ELF.md#type-rel_symbol) | `{bind : sym_bind, name : string, place : sym_place, size : IntInf.int, symType : sym_type, value : IntInf.int, visibility : sym_vis}` |
| type | [`rela_entry`](../sig/BINFMT_ELF.md#type-rela_entry) | `{addend : IntInf.int, offset : IntInf.int, rawType : int, symIndex : int}` |
| datatype | [`reloc_target`](../sig/BINFMT_ELF.md#type-reloc_target) | `ToSymbol` &#124; `ToSection` |
| type | [`relocation`](../sig/BINFMT_ELF.md#type-relocation) | `{addend : IntInf.int, kind : BinfmtArch.reloc_kind, offset : IntInf.int, rawType : int, sectionIndex : int, symIndex : int, symName : string, targetSectionIndex : int}` |
| type | [`section`](../sig/BINFMT_ELF.md#type-section) | `{addr : IntInf.int, addrAlign : IntInf.int, data : Word8Vector.vector, entSize : IntInf.int, flags : IntInf.int, index : int, info : int, link : int, name : string, offset : IntInf.int, shType : Word32.word, size : IntInf.int}` |
| type | [`shdr`](../sig/BINFMT_ELF.md#type-shdr) | `{addr : IntInf.int, addrAlign : IntInf.int, entSize : IntInf.int, flags : IntInf.int, info : int, link : int, nameOff : int, offset : IntInf.int, shType : Word32.word, size : IntInf.int}` |
| datatype | [`sym_bind`](../sig/BINFMT_ELF.md#type-sym_bind) | `StbLocal` &#124; `StbGlobal` &#124; `StbWeak` &#124; `StbOther` |
| type | [`sym_entry`](../sig/BINFMT_ELF.md#type-sym_entry) | `{bind : sym_bind, nameOff : int, shndx : int, size : IntInf.int, symType : sym_type, value : IntInf.int, visibility : sym_vis}` |
| datatype | [`sym_place`](../sig/BINFMT_ELF.md#type-sym_place) | `Undefined` &#124; `Absolute` &#124; `Common` &#124; `InSection` |
| datatype | [`sym_type`](../sig/BINFMT_ELF.md#type-sym_type) | `SttNotype` &#124; `SttObject` &#124; `SttFunc` &#124; `SttSection` &#124; `SttFile` &#124; `SttCommon` &#124; `SttTls` &#124; `SttOther` |
| datatype | [`sym_vis`](../sig/BINFMT_ELF.md#type-sym_vis) | `StvDefault` &#124; `StvInternal` &#124; `StvHidden` &#124; `StvProtected` |
| type | [`symbol`](../sig/BINFMT_ELF.md#type-symbol) | `{bind : sym_bind, index : int, name : string, shndx : int, size : IntInf.int, symType : sym_type, value : IntInf.int, visibility : sym_vis}` |
| type | [`version_def`](../sig/BINFMT_ELF.md#type-version_def) | `{flags : int, index : int, name : string}` |
| type | [`version_need`](../sig/BINFMT_ELF.md#type-version_need) | `{flags : int, hash : Word32.word, index : int, name : string}` |
| val | [`buildId`](../sig/BINFMT_ELF.md#val-buildid) | `elf -> Word8Vector.vector option` |
| val | [`compressionHeader`](../sig/BINFMT_ELF.md#val-compressionheader) | `elf * section -> {addrAlign : IntInf.int, chType : Word32.word, payload : Word8Vector.vector, size : IntInf.int} option` |
| val | [`dtDebug`](../sig/BINFMT_ELF.md#val-dtdebug) | `IntInf.int` |
| val | [`dtFini`](../sig/BINFMT_ELF.md#val-dtfini) | `IntInf.int` |
| val | [`dtFiniArray`](../sig/BINFMT_ELF.md#val-dtfiniarray) | `IntInf.int` |
| val | [`dtFiniArraysz`](../sig/BINFMT_ELF.md#val-dtfiniarraysz) | `IntInf.int` |
| val | [`dtFlags`](../sig/BINFMT_ELF.md#val-dtflags) | `IntInf.int` |
| val | [`dtFlags1`](../sig/BINFMT_ELF.md#val-dtflags1) | `IntInf.int` |
| val | [`dtGnuHash`](../sig/BINFMT_ELF.md#val-dtgnuhash) | `IntInf.int` |
| val | [`dtHash`](../sig/BINFMT_ELF.md#val-dthash) | `IntInf.int` |
| val | [`dtInit`](../sig/BINFMT_ELF.md#val-dtinit) | `IntInf.int` |
| val | [`dtInitArray`](../sig/BINFMT_ELF.md#val-dtinitarray) | `IntInf.int` |
| val | [`dtInitArraysz`](../sig/BINFMT_ELF.md#val-dtinitarraysz) | `IntInf.int` |
| val | [`dtNeeded`](../sig/BINFMT_ELF.md#val-dtneeded) | `IntInf.int` |
| val | [`dtNull`](../sig/BINFMT_ELF.md#val-dtnull) | `IntInf.int` |
| val | [`dtPreinitArray`](../sig/BINFMT_ELF.md#val-dtpreinitarray) | `IntInf.int` |
| val | [`dtPreinitArraysz`](../sig/BINFMT_ELF.md#val-dtpreinitarraysz) | `IntInf.int` |
| val | [`dtRela`](../sig/BINFMT_ELF.md#val-dtrela) | `IntInf.int` |
| val | [`dtRelacount`](../sig/BINFMT_ELF.md#val-dtrelacount) | `IntInf.int` |
| val | [`dtRelaent`](../sig/BINFMT_ELF.md#val-dtrelaent) | `IntInf.int` |
| val | [`dtRelasz`](../sig/BINFMT_ELF.md#val-dtrelasz) | `IntInf.int` |
| val | [`dtSoname`](../sig/BINFMT_ELF.md#val-dtsoname) | `IntInf.int` |
| val | [`dtStrsz`](../sig/BINFMT_ELF.md#val-dtstrsz) | `IntInf.int` |
| val | [`dtStrtab`](../sig/BINFMT_ELF.md#val-dtstrtab) | `IntInf.int` |
| val | [`dtSyment`](../sig/BINFMT_ELF.md#val-dtsyment) | `IntInf.int` |
| val | [`dtSymtab`](../sig/BINFMT_ELF.md#val-dtsymtab) | `IntInf.int` |
| val | [`dtVerneed`](../sig/BINFMT_ELF.md#val-dtverneed) | `IntInf.int` |
| val | [`dtVerneednum`](../sig/BINFMT_ELF.md#val-dtverneednum) | `IntInf.int` |
| val | [`dtVersym`](../sig/BINFMT_ELF.md#val-dtversym) | `IntInf.int` |
| val | [`elfHash`](../sig/BINFMT_ELF.md#val-elfhash) | `string -> Word32.word` |
| val | [`encodeDynamicEntry`](../sig/BINFMT_ELF.md#val-encodedynamicentry) | `BinfmtArch.bit_width * Binary.order -> {tag : IntInf.int, value : IntInf.int} -> Word8Vector.vector` |
| val | [`encodeExecutable`](../sig/BINFMT_ELF.md#val-encodeexecutable) | `{baseAddr : IntInf.int, code : Word8Vector.vector, data : Word8Vector.vector, entryOffset : IntInf.int, extraSections : obj_section list, rodata : Word8Vector.vector, symbols : obj_symbol list, target : {arch : BinfmtArch.arch, endian : Binary.order, format : BinfmtArch.format_kind, os : BinfmtArch.os_abi, width : BinfmtArch.bit_width}} -> Word8Vector.vector` |
| val | [`encodeHashTable`](../sig/BINFMT_ELF.md#val-encodehashtable) | `Binary.order -> {names : string vector, nbucket : int} -> Word8Vector.vector` |
| val | [`encodeHeader`](../sig/BINFMT_ELF.md#val-encodeheader) | `header -> Word8Vector.vector` |
| val | [`encodeNote`](../sig/BINFMT_ELF.md#val-encodenote) | `note -> Word8Vector.vector` |
| val | [`encodeObject`](../sig/BINFMT_ELF.md#val-encodeobject) | `{relocations : obj_reloc list, sections : obj_section list, symbols : obj_symbol list, target : {arch : BinfmtArch.arch, endian : Binary.order, format : BinfmtArch.format_kind, os : BinfmtArch.os_abi, width : BinfmtArch.bit_width}} -> Word8Vector.vector` |
| val | [`encodeProgramHeader`](../sig/BINFMT_ELF.md#val-encodeprogramheader) | `BinfmtArch.bit_width * Binary.order -> phdr -> Word8Vector.vector` |
| val | [`encodeRela`](../sig/BINFMT_ELF.md#val-encoderela) | `BinfmtArch.bit_width * Binary.order -> rela_entry -> Word8Vector.vector` |
| val | [`encodeRelocatable`](../sig/BINFMT_ELF.md#val-encoderelocatable) | `{relocations : (int * rel_reloc list) list, sections : rel_section list, symbols : rel_symbol list, target : {arch : BinfmtArch.arch, endian : Binary.order, format : BinfmtArch.format_kind, os : BinfmtArch.os_abi, width : BinfmtArch.bit_width}} -> Word8Vector.vector` |
| val | [`encodeSectionHeader`](../sig/BINFMT_ELF.md#val-encodesectionheader) | `BinfmtArch.bit_width * Binary.order -> shdr -> Word8Vector.vector` |
| val | [`encodeSymbol`](../sig/BINFMT_ELF.md#val-encodesymbol) | `BinfmtArch.bit_width * Binary.order -> sym_entry -> Word8Vector.vector` |
| val | [`encodeVersionNeeds`](../sig/BINFMT_ELF.md#val-encodeversionneeds) | `Binary.order -> {fileOff : int, versions : {flags : int, hash : Word32.word, index : int, nameOff : int} list} list -> Word8Vector.vector` |
| val | [`encodeVersionSymbols`](../sig/BINFMT_ELF.md#val-encodeversionsymbols) | `Binary.order -> int vector -> Word8Vector.vector` |
| val | [`findSection`](../sig/BINFMT_ELF.md#val-findsection) | `string * elf -> section option` |
| val | [`isElf`](../sig/BINFMT_ELF.md#val-iself) | `Word8Vector.vector -> bool` |
| val | [`neededLibs`](../sig/BINFMT_ELF.md#val-neededlibs) | `elf -> string list` |
| val | [`parse`](../sig/BINFMT_ELF.md#val-parse) | `{maxArchiveMembers : int, maxDecompressedBytes : int, maxDwarfDepth : int, maxFileBytes : int, maxRelocations : int, maxSections : int, maxSegments : int, maxSymbols : int, mode : BinfmtLimits.parse_mode} -> Word8Vector.vector -> elf` |
| val | [`pfR`](../sig/BINFMT_ELF.md#val-pfr) | `Word32.word` |
| val | [`pfW`](../sig/BINFMT_ELF.md#val-pfw) | `Word32.word` |
| val | [`pfX`](../sig/BINFMT_ELF.md#val-pfx) | `Word32.word` |
| val | [`ptDynamic`](../sig/BINFMT_ELF.md#val-ptdynamic) | `Word32.word` |
| val | [`ptGnuEhFrame`](../sig/BINFMT_ELF.md#val-ptgnuehframe) | `Word32.word` |
| val | [`ptGnuProperty`](../sig/BINFMT_ELF.md#val-ptgnuproperty) | `Word32.word` |
| val | [`ptGnuRelro`](../sig/BINFMT_ELF.md#val-ptgnurelro) | `Word32.word` |
| val | [`ptGnuStack`](../sig/BINFMT_ELF.md#val-ptgnustack) | `Word32.word` |
| val | [`ptInterp`](../sig/BINFMT_ELF.md#val-ptinterp) | `Word32.word` |
| val | [`ptLoad`](../sig/BINFMT_ELF.md#val-ptload) | `Word32.word` |
| val | [`ptNote`](../sig/BINFMT_ELF.md#val-ptnote) | `Word32.word` |
| val | [`ptPhdr`](../sig/BINFMT_ELF.md#val-ptphdr) | `Word32.word` |
| val | [`ptTls`](../sig/BINFMT_ELF.md#val-pttls) | `Word32.word` |
| val | [`relocKindFromElf`](../sig/BINFMT_ELF.md#val-relockindfromelf) | `BinfmtArch.arch * int -> BinfmtArch.reloc_kind` |
| val | [`relocKindToElf`](../sig/BINFMT_ELF.md#val-relockindtoelf) | `BinfmtArch.arch * BinfmtArch.reloc_kind -> int` |
| val | [`relocTypeName`](../sig/BINFMT_ELF.md#val-reloctypename) | `BinfmtArch.arch * int -> string` |
| val | [`setBuildId`](../sig/BINFMT_ELF.md#val-setbuildid) | `Word8Vector.vector * Word8Vector.vector -> Word8Vector.vector` |
| val | [`shfAlloc`](../sig/BINFMT_ELF.md#val-shfalloc) | `IntInf.int` |
| val | [`shfCompressed`](../sig/BINFMT_ELF.md#val-shfcompressed) | `IntInf.int` |
| val | [`shfExecInstr`](../sig/BINFMT_ELF.md#val-shfexecinstr) | `IntInf.int` |
| val | [`shfGroup`](../sig/BINFMT_ELF.md#val-shfgroup) | `IntInf.int` |
| val | [`shfInfoLink`](../sig/BINFMT_ELF.md#val-shfinfolink) | `IntInf.int` |
| val | [`shfMerge`](../sig/BINFMT_ELF.md#val-shfmerge) | `IntInf.int` |
| val | [`shfStrings`](../sig/BINFMT_ELF.md#val-shfstrings) | `IntInf.int` |
| val | [`shfTls`](../sig/BINFMT_ELF.md#val-shftls) | `IntInf.int` |
| val | [`shfWrite`](../sig/BINFMT_ELF.md#val-shfwrite) | `IntInf.int` |
| val | [`shnAbs`](../sig/BINFMT_ELF.md#val-shnabs) | `int` |
| val | [`shnCommon`](../sig/BINFMT_ELF.md#val-shncommon) | `int` |
| val | [`shnUndef`](../sig/BINFMT_ELF.md#val-shnundef) | `int` |
| val | [`shtDynamic`](../sig/BINFMT_ELF.md#val-shtdynamic) | `Word32.word` |
| val | [`shtDynsym`](../sig/BINFMT_ELF.md#val-shtdynsym) | `Word32.word` |
| val | [`shtFiniArray`](../sig/BINFMT_ELF.md#val-shtfiniarray) | `Word32.word` |
| val | [`shtGnuHash`](../sig/BINFMT_ELF.md#val-shtgnuhash) | `Word32.word` |
| val | [`shtGnuVerdef`](../sig/BINFMT_ELF.md#val-shtgnuverdef) | `Word32.word` |
| val | [`shtGnuVerneed`](../sig/BINFMT_ELF.md#val-shtgnuverneed) | `Word32.word` |
| val | [`shtGnuVersym`](../sig/BINFMT_ELF.md#val-shtgnuversym) | `Word32.word` |
| val | [`shtGroup`](../sig/BINFMT_ELF.md#val-shtgroup) | `Word32.word` |
| val | [`shtHash`](../sig/BINFMT_ELF.md#val-shthash) | `Word32.word` |
| val | [`shtInitArray`](../sig/BINFMT_ELF.md#val-shtinitarray) | `Word32.word` |
| val | [`shtNobits`](../sig/BINFMT_ELF.md#val-shtnobits) | `Word32.word` |
| val | [`shtNote`](../sig/BINFMT_ELF.md#val-shtnote) | `Word32.word` |
| val | [`shtNull`](../sig/BINFMT_ELF.md#val-shtnull) | `Word32.word` |
| val | [`shtPreinitArray`](../sig/BINFMT_ELF.md#val-shtpreinitarray) | `Word32.word` |
| val | [`shtProgbits`](../sig/BINFMT_ELF.md#val-shtprogbits) | `Word32.word` |
| val | [`shtRel`](../sig/BINFMT_ELF.md#val-shtrel) | `Word32.word` |
| val | [`shtRela`](../sig/BINFMT_ELF.md#val-shtrela) | `Word32.word` |
| val | [`shtStrtab`](../sig/BINFMT_ELF.md#val-shtstrtab) | `Word32.word` |
| val | [`shtSymtab`](../sig/BINFMT_ELF.md#val-shtsymtab) | `Word32.word` |
| val | [`shtX86_64Unwind`](../sig/BINFMT_ELF.md#val-shtx86_64unwind) | `Word32.word` |
| val | [`soname`](../sig/BINFMT_ELF.md#val-soname) | `elf -> string option` |
| val | [`symbolVersions`](../sig/BINFMT_ELF.md#val-symbolversions) | `elf -> int vector` |
| val | [`vaddrToOffset`](../sig/BINFMT_ELF.md#val-vaddrtooffset) | `elf * IntInf.int -> IntInf.int option` |
| val | [`versionDefinitions`](../sig/BINFMT_ELF.md#val-versiondefinitions) | `elf -> version_def list` |
| val | [`versionNeeds`](../sig/BINFMT_ELF.md#val-versionneeds) | `elf -> (string * version_need list) list` |

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_elf.sml; do not edit.</sub>
