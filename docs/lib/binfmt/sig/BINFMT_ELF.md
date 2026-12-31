# signature BINFMT_ELF

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; **BINFMT_ELF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 127 of 127 entries documented |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_elf\_sig.sml](../../../../lib/binfmt/binfmt_elf_sig.sml) |

## Synopsis

```sml
signature BINFMT_ELF
structure BinfmtElf :> BINFMT_ELF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinfmtElf`](../str/BinfmtElf.md) | Complete ELF32 &amp; ELF64 (little- and big-endian) reader, SHF\_COMPRESSED header reader, linkable ET\_REL and standalone ET\_EXEC writer (docs/plans/lib/binfmt.md, M3). | [lib/binfmt/binfmt\_elf.sml](../../../../lib/binfmt/binfmt_elf.sml) |

Complete ELF32 and ELF64 (little- and big-endian) reader, `SHF_COMPRESSED`
header reader, linkable `ET_REL` and standalone `ET_EXEC` writer, and surgical
section/note/symbol updater (docs/plans/lib/binfmt.md, M3).

## Contents

[Types](#types) &middot;
[Well-Known ELF Constants](#well-known-elf-constants) &middot;
[Reading, Inspection &amp; Decompression](#reading-inspection--decompression) &middot;
[Relocation Code Conversion](#relocation-code-conversion) &middot;
[Writing Linkable Objects (\`ET\_REL\`) &amp; Standalone Executables (\`ET\_EXEC\`)](#writing-linkable-objects-etrel--standalone-executables-etexec) &middot;
[Relocatable Objects by Index (assemblers and compilers)](#relocatable-objects-by-index-assemblers-and-compilers) &middot;
[Encoding ELF Records (linkers)](#encoding-elf-records-linkers) &middot;
[Surgical Updates](#surgical-updates)

## Interface

<pre>
signature BINFMT_ELF =
sig
  datatype <a href="#type-elf_type">elf_type</a> = <a href="#con-etnone">EtNone</a> | <a href="#con-etrel">EtRel</a> | <a href="#con-etexec">EtExec</a> | <a href="#con-etdyn">EtDyn</a> | <a href="#con-etcore">EtCore</a> | <a href="#con-etother">EtOther</a> of int
  datatype <a href="#type-sym_bind">sym_bind</a> = <a href="#con-stblocal">StbLocal</a> | <a href="#con-stbglobal">StbGlobal</a> | <a href="#con-stbweak">StbWeak</a> | <a href="#con-stbother">StbOther</a> of int
  datatype <a href="#type-sym_type">sym_type</a> = <a href="#con-sttnotype">SttNotype</a> | <a href="#con-sttobject">SttObject</a> | <a href="#con-sttfunc">SttFunc</a> | <a href="#con-sttsection">SttSection</a> | <a href="#con-sttfile">SttFile</a> | <a href="#con-sttcommon">SttCommon</a> | <a href="#con-stttls">SttTls</a> | <a href="#con-sttother">SttOther</a> of int
  datatype <a href="#type-sym_vis">sym_vis</a>  = <a href="#con-stvdefault">StvDefault</a> | <a href="#con-stvinternal">StvInternal</a> | <a href="#con-stvhidden">StvHidden</a> | <a href="#con-stvprotected">StvProtected</a>
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.width">width</a> : BinfmtArch.bit_width,
    <a href="#fld-header.endian">endian</a> : Binary.order,
    <a href="#fld-header.osabi">osAbi</a> : int,
    <a href="#fld-header.abiversion">abiVersion</a> : int,
    <a href="#fld-header.elftype">elfType</a> : elf_type,
    <a href="#fld-header.arch">arch</a> : BinfmtArch.arch,
    <a href="#fld-header.machine">machine</a> : int,
    <a href="#fld-header.entry">entry</a> : IntInf.int,
    <a href="#fld-header.phoff">phoff</a> : IntInf.int,
    <a href="#fld-header.shoff">shoff</a> : IntInf.int,
    <a href="#fld-header.flags">flags</a> : Word32.word,
    <a href="#fld-header.phnum">phnum</a> : int,
    <a href="#fld-header.shnum">shnum</a> : int,
    <a href="#fld-header.shstrndx">shstrndx</a> : int
  }
  type <a href="#type-phdr">phdr</a> = {
    <a href="#fld-phdr.ptype">pType</a> : Word32.word,
    <a href="#fld-phdr.flags">flags</a> : Word32.word,
    <a href="#fld-phdr.offset">offset</a> : IntInf.int,
    <a href="#fld-phdr.vaddr">vaddr</a> : IntInf.int,
    <a href="#fld-phdr.paddr">paddr</a> : IntInf.int,
    <a href="#fld-phdr.filesz">filesz</a> : IntInf.int,
    <a href="#fld-phdr.memsz">memsz</a> : IntInf.int,
    <a href="#fld-phdr.align">align</a> : IntInf.int
  }
  type <a href="#type-section">section</a> = {
    <a href="#fld-section.index">index</a> : int,
    <a href="#fld-section.name">name</a> : string,
    <a href="#fld-section.shtype">shType</a> : Word32.word,
    <a href="#fld-section.flags">flags</a> : IntInf.int,
    <a href="#fld-section.addr">addr</a> : IntInf.int,
    <a href="#fld-section.offset">offset</a> : IntInf.int,
    <a href="#fld-section.size">size</a> : IntInf.int,
    <a href="#fld-section.link">link</a> : int,
    <a href="#fld-section.info">info</a> : int,
    <a href="#fld-section.addralign">addrAlign</a> : IntInf.int,
    <a href="#fld-section.entsize">entSize</a> : IntInf.int,
    <a href="#fld-section.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-symbol">symbol</a> = {
    <a href="#fld-symbol.index">index</a> : int,
    <a href="#fld-symbol.name">name</a> : string,
    <a href="#fld-symbol.bind">bind</a> : sym_bind,
    <a href="#fld-symbol.symtype">symType</a> : sym_type,
    <a href="#fld-symbol.visibility">visibility</a> : sym_vis,
    <a href="#fld-symbol.shndx">shndx</a> : int,
    <a href="#fld-symbol.value">value</a> : IntInf.int,
    <a href="#fld-symbol.size">size</a> : IntInf.int
  }
  type <a href="#type-relocation">relocation</a> = {
    <a href="#fld-relocation.sectionindex">sectionIndex</a> : int,
    <a href="#fld-relocation.targetsectionindex">targetSectionIndex</a> : int,
    <a href="#fld-relocation.offset">offset</a> : IntInf.int,
    <a href="#fld-relocation.symindex">symIndex</a> : int,
    <a href="#fld-relocation.symname">symName</a> : string,
    <a href="#fld-relocation.rawtype">rawType</a> : int,
    <a href="#fld-relocation.kind">kind</a> : BinfmtArch.reloc_kind,
    <a href="#fld-relocation.addend">addend</a> : IntInf.int
  }
  type <a href="#type-dynamic_entry">dynamic_entry</a> = {
    <a href="#fld-dynamic_entry.tag">tag</a> : IntInf.int,
    <a href="#fld-dynamic_entry.value">value</a> : IntInf.int,
    <a href="#fld-dynamic_entry.strvalue">strValue</a> : string option
  }
  type <a href="#type-note">note</a> = {
    <a href="#fld-note.name">name</a> : string,
    <a href="#fld-note.notetype">noteType</a> : Word32.word,
    <a href="#fld-note.desc">desc</a> : Word8Vector.vector
  }
  type <a href="#type-elf">elf</a> = {
    <a href="#fld-elf.header">header</a> : header,
    <a href="#fld-elf.phdrs">phdrs</a> : phdr list,
    <a href="#fld-elf.sections">sections</a> : section list,
    <a href="#fld-elf.symbols">symbols</a> : symbol list,
    <a href="#fld-elf.dynsymbols">dynSymbols</a> : symbol list,
    <a href="#fld-elf.relocations">relocations</a> : relocation list,
    <a href="#fld-elf.dynamic">dynamic</a> : dynamic_entry list,
    <a href="#fld-elf.notes">notes</a> : note list,
    <a href="#fld-elf.interp">interp</a> : string option
  }
  val <a href="#val-shtnull">shtNull</a> : Word32.word
  val <a href="#val-shtprogbits">shtProgbits</a> : Word32.word
  val <a href="#val-shtsymtab">shtSymtab</a> : Word32.word
  val <a href="#val-shtstrtab">shtStrtab</a> : Word32.word
  val <a href="#val-shtrela">shtRela</a> : Word32.word
  val <a href="#val-shtdynamic">shtDynamic</a> : Word32.word
  val <a href="#val-shtnote">shtNote</a> : Word32.word
  val <a href="#val-shtnobits">shtNobits</a> : Word32.word
  val <a href="#val-shtrel">shtRel</a> : Word32.word
  val <a href="#val-shtdynsym">shtDynsym</a> : Word32.word
  val <a href="#val-shthash">shtHash</a> : Word32.word
  val <a href="#val-shtinitarray">shtInitArray</a> : Word32.word
  val <a href="#val-shtfiniarray">shtFiniArray</a> : Word32.word
  val <a href="#val-shtpreinitarray">shtPreinitArray</a> : Word32.word
  val <a href="#val-shtgroup">shtGroup</a> : Word32.word
  val <a href="#val-shtgnuhash">shtGnuHash</a> : Word32.word
  val <a href="#val-shtgnuverdef">shtGnuVerdef</a> : Word32.word
  val <a href="#val-shtgnuverneed">shtGnuVerneed</a> : Word32.word
  val <a href="#val-shtgnuversym">shtGnuVersym</a> : Word32.word
  val <a href="#val-shtx86_64unwind">shtX86_64Unwind</a> : Word32.word
  val <a href="#val-shfwrite">shfWrite</a> : IntInf.int
  val <a href="#val-shfalloc">shfAlloc</a> : IntInf.int
  val <a href="#val-shfexecinstr">shfExecInstr</a> : IntInf.int
  val <a href="#val-shfmerge">shfMerge</a> : IntInf.int
  val <a href="#val-shfstrings">shfStrings</a> : IntInf.int
  val <a href="#val-shfinfolink">shfInfoLink</a> : IntInf.int
  val <a href="#val-shfcompressed">shfCompressed</a> : IntInf.int
  val <a href="#val-shfgroup">shfGroup</a> : IntInf.int
  val <a href="#val-shftls">shfTls</a> : IntInf.int
  val <a href="#val-shnundef">shnUndef</a> : int
  val <a href="#val-shnabs">shnAbs</a> : int
  val <a href="#val-shncommon">shnCommon</a> : int
  val <a href="#val-ptload">ptLoad</a> : Word32.word
  val <a href="#val-ptdynamic">ptDynamic</a> : Word32.word
  val <a href="#val-ptinterp">ptInterp</a> : Word32.word
  val <a href="#val-ptnote">ptNote</a> : Word32.word
  val <a href="#val-ptphdr">ptPhdr</a> : Word32.word
  val <a href="#val-pttls">ptTls</a> : Word32.word
  val <a href="#val-ptgnuehframe">ptGnuEhFrame</a> : Word32.word
  val <a href="#val-ptgnustack">ptGnuStack</a> : Word32.word
  val <a href="#val-ptgnurelro">ptGnuRelro</a> : Word32.word
  val <a href="#val-ptgnuproperty">ptGnuProperty</a> : Word32.word
  val <a href="#val-pfx">pfX</a> : Word32.word
  val <a href="#val-pfw">pfW</a> : Word32.word
  val <a href="#val-pfr">pfR</a> : Word32.word
  val <a href="#val-dtnull">dtNull</a> : IntInf.int
  val <a href="#val-dtneeded">dtNeeded</a> : IntInf.int
  val <a href="#val-dthash">dtHash</a> : IntInf.int
  val <a href="#val-dtstrtab">dtStrtab</a> : IntInf.int
  val <a href="#val-dtsymtab">dtSymtab</a> : IntInf.int
  val <a href="#val-dtrela">dtRela</a> : IntInf.int
  val <a href="#val-dtrelasz">dtRelasz</a> : IntInf.int
  val <a href="#val-dtrelaent">dtRelaent</a> : IntInf.int
  val <a href="#val-dtstrsz">dtStrsz</a> : IntInf.int
  val <a href="#val-dtsyment">dtSyment</a> : IntInf.int
  val <a href="#val-dtinit">dtInit</a> : IntInf.int
  val <a href="#val-dtfini">dtFini</a> : IntInf.int
  val <a href="#val-dtsoname">dtSoname</a> : IntInf.int
  val <a href="#val-dtdebug">dtDebug</a> : IntInf.int
  val <a href="#val-dtinitarray">dtInitArray</a> : IntInf.int
  val <a href="#val-dtfiniarray">dtFiniArray</a> : IntInf.int
  val <a href="#val-dtinitarraysz">dtInitArraysz</a> : IntInf.int
  val <a href="#val-dtfiniarraysz">dtFiniArraysz</a> : IntInf.int
  val <a href="#val-dtflags">dtFlags</a> : IntInf.int
  val <a href="#val-dtpreinitarray">dtPreinitArray</a> : IntInf.int
  val <a href="#val-dtpreinitarraysz">dtPreinitArraysz</a> : IntInf.int
  val <a href="#val-dtgnuhash">dtGnuHash</a> : IntInf.int
  val <a href="#val-dtversym">dtVersym</a> : IntInf.int
  val <a href="#val-dtrelacount">dtRelacount</a> : IntInf.int
  val <a href="#val-dtflags1">dtFlags1</a> : IntInf.int
  val <a href="#val-dtverneed">dtVerneed</a> : IntInf.int
  val <a href="#val-dtverneednum">dtVerneednum</a> : IntInf.int
  val <a href="#val-iself">isElf</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-parse">parse</a> : BinfmtLimits.limits -&gt; Word8Vector.vector -&gt; elf
  val <a href="#val-findsection">findSection</a> : string * elf -&gt; section option
  val <a href="#val-compressionheader">compressionHeader</a> : elf * section -&gt; {<a href="#fld-compressionheader.chtype">chType</a> : Word32.word, <a href="#fld-compressionheader.size">size</a> : IntInf.int, <a href="#fld-compressionheader.addralign">addrAlign</a> : IntInf.int, <a href="#fld-compressionheader.payload">payload</a> : Word8Vector.vector} option
  val <a href="#val-buildid">buildId</a> : elf -&gt; Word8Vector.vector option
  val <a href="#val-vaddrtooffset">vaddrToOffset</a> : elf * IntInf.int -&gt; IntInf.int option
  val <a href="#val-neededlibs">neededLibs</a> : elf -&gt; string list
  val <a href="#val-soname">soname</a> : elf -&gt; string option
  val <a href="#val-symbolversions">symbolVersions</a> : elf -&gt; int vector
  type <a href="#type-version_def">version_def</a> = {<a href="#fld-version_def.index">index</a> : int, <a href="#fld-version_def.flags">flags</a> : int, <a href="#fld-version_def.name">name</a> : string}
  val <a href="#val-versiondefinitions">versionDefinitions</a> : elf -&gt; version_def list
  type <a href="#type-version_need">version_need</a> = {<a href="#fld-version_need.index">index</a> : int, <a href="#fld-version_need.flags">flags</a> : int, <a href="#fld-version_need.name">name</a> : string, <a href="#fld-version_need.hash">hash</a> : Word32.word}
  val <a href="#val-versionneeds">versionNeeds</a> : elf -&gt; (string * version_need list) list
  val <a href="#val-elfhash">elfHash</a> : string -&gt; Word32.word
  val <a href="#val-reloctypename">relocTypeName</a> : BinfmtArch.arch * int -&gt; string
  val <a href="#val-relockindfromelf">relocKindFromElf</a> : BinfmtArch.arch * int -&gt; BinfmtArch.reloc_kind
  val <a href="#val-relockindtoelf">relocKindToElf</a> : BinfmtArch.arch * BinfmtArch.reloc_kind -&gt; int
  type <a href="#type-obj_section">obj_section</a> = {
    <a href="#fld-obj_section.name">name</a> : string,
    <a href="#fld-obj_section.shtype">shType</a> : Word32.word,
    <a href="#fld-obj_section.flags">flags</a> : IntInf.int,
    <a href="#fld-obj_section.addralign">addrAlign</a> : IntInf.int,
    <a href="#fld-obj_section.entsize">entSize</a> : IntInf.int,
    <a href="#fld-obj_section.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-obj_symbol">obj_symbol</a> = {
    <a href="#fld-obj_symbol.name">name</a> : string,
    <a href="#fld-obj_symbol.bind">bind</a> : sym_bind,
    <a href="#fld-obj_symbol.symtype">symType</a> : sym_type,
    <a href="#fld-obj_symbol.visibility">visibility</a> : sym_vis,
    <a href="#fld-obj_symbol.sectionname">sectionName</a> : string option,
    <a href="#fld-obj_symbol.value">value</a> : IntInf.int,
    <a href="#fld-obj_symbol.size">size</a> : IntInf.int
  }
  type <a href="#type-obj_reloc">obj_reloc</a> = {
    <a href="#fld-obj_reloc.sectionname">sectionName</a> : string,
    <a href="#fld-obj_reloc.offset">offset</a> : IntInf.int,
    <a href="#fld-obj_reloc.symname">symName</a> : string,
    <a href="#fld-obj_reloc.kind">kind</a> : BinfmtArch.reloc_kind,
    <a href="#fld-obj_reloc.addend">addend</a> : IntInf.int
  }
  val <a href="#val-encodeobject">encodeObject</a> : {
    <a href="#fld-encodeobject.target">target</a> : BinfmtArch.target,
    <a href="#fld-encodeobject.sections">sections</a> : obj_section list,
    <a href="#fld-encodeobject.symbols">symbols</a> : obj_symbol list,
    <a href="#fld-encodeobject.relocations">relocations</a> : obj_reloc list
  } -&gt; Word8Vector.vector
  val <a href="#val-encodeexecutable">encodeExecutable</a> : {
    <a href="#fld-encodeexecutable.target">target</a> : BinfmtArch.target,
    <a href="#fld-encodeexecutable.baseaddr">baseAddr</a> : IntInf.int,
    <a href="#fld-encodeexecutable.entryoffset">entryOffset</a> : IntInf.int,
    <a href="#fld-encodeexecutable.code">code</a> : Word8Vector.vector,
    <a href="#fld-encodeexecutable.rodata">rodata</a> : Word8Vector.vector,
    <a href="#fld-encodeexecutable.data">data</a> : Word8Vector.vector,
    <a href="#fld-encodeexecutable.symbols">symbols</a> : obj_symbol list,
    <a href="#fld-encodeexecutable.extrasections">extraSections</a> : obj_section list
  } -&gt; Word8Vector.vector
  datatype <a href="#type-contents">contents</a> = <a href="#con-bytes">Bytes</a> of Word8Vector.vector | <a href="#con-nobits">NoBits</a> of IntInf.int
  type <a href="#type-rel_section">rel_section</a> = {
    <a href="#fld-rel_section.name">name</a> : string,
    <a href="#fld-rel_section.shtype">shType</a> : Word32.word,
    <a href="#fld-rel_section.flags">flags</a> : IntInf.int,
    <a href="#fld-rel_section.addralign">addrAlign</a> : IntInf.int,
    <a href="#fld-rel_section.entsize">entSize</a> : IntInf.int,
    <a href="#fld-rel_section.contents">contents</a> : contents
  }
  datatype <a href="#type-sym_place">sym_place</a> = <a href="#con-undefined">Undefined</a> | <a href="#con-absolute">Absolute</a> | <a href="#con-common">Common</a> | <a href="#con-insection">InSection</a> of int
  type <a href="#type-rel_symbol">rel_symbol</a> = {
    <a href="#fld-rel_symbol.name">name</a> : string,
    <a href="#fld-rel_symbol.bind">bind</a> : sym_bind,
    <a href="#fld-rel_symbol.symtype">symType</a> : sym_type,
    <a href="#fld-rel_symbol.visibility">visibility</a> : sym_vis,
    <a href="#fld-rel_symbol.place">place</a> : sym_place,
    <a href="#fld-rel_symbol.value">value</a> : IntInf.int,
    <a href="#fld-rel_symbol.size">size</a> : IntInf.int
  }
  datatype <a href="#type-reloc_target">reloc_target</a> = <a href="#con-tosymbol">ToSymbol</a> of int | <a href="#con-tosection">ToSection</a> of int
  type <a href="#type-rel_reloc">rel_reloc</a> = {
    <a href="#fld-rel_reloc.offset">offset</a> : IntInf.int,
    <a href="#fld-rel_reloc.rawtype">rawType</a> : int,
    <a href="#fld-rel_reloc.target">target</a> : reloc_target,
    <a href="#fld-rel_reloc.addend">addend</a> : IntInf.int
  }
  val <a href="#val-encoderelocatable">encodeRelocatable</a> : {
    <a href="#fld-encoderelocatable.target">target</a> : BinfmtArch.target,
    <a href="#fld-encoderelocatable.sections">sections</a> : rel_section list,
    <a href="#fld-encoderelocatable.symbols">symbols</a> : rel_symbol list,
    <a href="#fld-encoderelocatable.relocations">relocations</a> : (int * rel_reloc list) list
  } -&gt; Word8Vector.vector
  type <a href="#type-shdr">shdr</a> = {
    <a href="#fld-shdr.nameoff">nameOff</a> : int,
    <a href="#fld-shdr.shtype">shType</a> : Word32.word,
    <a href="#fld-shdr.flags">flags</a> : IntInf.int,
    <a href="#fld-shdr.addr">addr</a> : IntInf.int,
    <a href="#fld-shdr.offset">offset</a> : IntInf.int,
    <a href="#fld-shdr.size">size</a> : IntInf.int,
    <a href="#fld-shdr.link">link</a> : int,
    <a href="#fld-shdr.info">info</a> : int,
    <a href="#fld-shdr.addralign">addrAlign</a> : IntInf.int,
    <a href="#fld-shdr.entsize">entSize</a> : IntInf.int
  }
  type <a href="#type-sym_entry">sym_entry</a> = {
    <a href="#fld-sym_entry.nameoff">nameOff</a> : int,
    <a href="#fld-sym_entry.bind">bind</a> : sym_bind,
    <a href="#fld-sym_entry.symtype">symType</a> : sym_type,
    <a href="#fld-sym_entry.visibility">visibility</a> : sym_vis,
    <a href="#fld-sym_entry.shndx">shndx</a> : int,
    <a href="#fld-sym_entry.value">value</a> : IntInf.int,
    <a href="#fld-sym_entry.size">size</a> : IntInf.int
  }
  type <a href="#type-rela_entry">rela_entry</a> = {
    <a href="#fld-rela_entry.offset">offset</a> : IntInf.int,
    <a href="#fld-rela_entry.symindex">symIndex</a> : int,
    <a href="#fld-rela_entry.rawtype">rawType</a> : int,
    <a href="#fld-rela_entry.addend">addend</a> : IntInf.int
  }
  val <a href="#val-encodeheader">encodeHeader</a> : header -&gt; Word8Vector.vector
  val <a href="#val-encodeprogramheader">encodeProgramHeader</a> : BinfmtArch.bit_width * Binary.order -&gt; phdr -&gt; Word8Vector.vector
  val <a href="#val-encodesectionheader">encodeSectionHeader</a> : BinfmtArch.bit_width * Binary.order -&gt; shdr -&gt; Word8Vector.vector
  val <a href="#val-encodesymbol">encodeSymbol</a> : BinfmtArch.bit_width * Binary.order -&gt; sym_entry -&gt; Word8Vector.vector
  val <a href="#val-encoderela">encodeRela</a> : BinfmtArch.bit_width * Binary.order -&gt; rela_entry -&gt; Word8Vector.vector
  val <a href="#val-encodedynamicentry">encodeDynamicEntry</a> : BinfmtArch.bit_width * Binary.order -&gt; {<a href="#fld-encodedynamicentry.tag">tag</a> : IntInf.int, <a href="#fld-encodedynamicentry.value">value</a> : IntInf.int} -&gt; Word8Vector.vector
  val <a href="#val-encodehashtable">encodeHashTable</a> : Binary.order -&gt; {<a href="#fld-encodehashtable.nbucket">nbucket</a> : int, <a href="#fld-encodehashtable.names">names</a> : string vector} -&gt; Word8Vector.vector
  val <a href="#val-encodeversionsymbols">encodeVersionSymbols</a> : Binary.order -&gt; int vector -&gt; Word8Vector.vector
  val <a href="#val-encodeversionneeds">encodeVersionNeeds</a> : Binary.order -&gt; {<a href="#fld-encodeversionneeds.fileoff">fileOff</a> : int, <a href="#fld-encodeversionneeds.versions">versions</a> : {index : int, flags : int, nameOff : int, hash : Word32.word} list} list -&gt; Word8Vector.vector
  val <a href="#val-encodenote">encodeNote</a> : note -&gt; Word8Vector.vector
  val <a href="#val-setbuildid">setBuildId</a> : Word8Vector.vector * Word8Vector.vector -&gt; Word8Vector.vector
end
</pre>

## Types

### <a name="type-elf_type"></a>`elf_type`

```sml
datatype elf_type = EtNone | EtRel | EtExec | EtDyn | EtCore | EtOther of int
```

ELF object file type (`e_type`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-etnone"></a>`EtNone` |  |  |
| <a name="con-etrel"></a>`EtRel` |  |  |
| <a name="con-etexec"></a>`EtExec` |  |  |
| <a name="con-etdyn"></a>`EtDyn` |  |  |
| <a name="con-etcore"></a>`EtCore` |  |  |
| <a name="con-etother"></a>`EtOther` | `int` |  |

### <a name="type-sym_bind"></a>`sym_bind`

```sml
datatype sym_bind = StbLocal | StbGlobal | StbWeak | StbOther of int
```

ELF symbol binding (`STB_*`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stblocal"></a>`StbLocal` |  |  |
| <a name="con-stbglobal"></a>`StbGlobal` |  |  |
| <a name="con-stbweak"></a>`StbWeak` |  |  |
| <a name="con-stbother"></a>`StbOther` | `int` |  |

### <a name="type-sym_type"></a>`sym_type`

```sml
datatype sym_type = SttNotype | SttObject | SttFunc | SttSection | SttFile | SttCommon | SttTls | SttOther of int
```

ELF symbol type (`STT_*`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-sttnotype"></a>`SttNotype` |  |  |
| <a name="con-sttobject"></a>`SttObject` |  |  |
| <a name="con-sttfunc"></a>`SttFunc` |  |  |
| <a name="con-sttsection"></a>`SttSection` |  |  |
| <a name="con-sttfile"></a>`SttFile` |  |  |
| <a name="con-sttcommon"></a>`SttCommon` |  |  |
| <a name="con-stttls"></a>`SttTls` |  |  |
| <a name="con-sttother"></a>`SttOther` | `int` |  |

### <a name="type-sym_vis"></a>`sym_vis`

```sml
datatype sym_vis  = StvDefault | StvInternal | StvHidden | StvProtected
```

ELF symbol visibility (`STV_*`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stvdefault"></a>`StvDefault` |  |  |
| <a name="con-stvinternal"></a>`StvInternal` |  |  |
| <a name="con-stvhidden"></a>`StvHidden` |  |  |
| <a name="con-stvprotected"></a>`StvProtected` |  |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  width : BinfmtArch.bit_width,
  endian : Binary.order,
  osAbi : int,
  abiVersion : int,
  elfType : elf_type,
  arch : BinfmtArch.arch,
  machine : int,
  entry : IntInf.int,
  phoff : IntInf.int,
  shoff : IntInf.int,
  flags : Word32.word,
  phnum : int,
  shnum : int,
  shstrndx : int
}
```

Parsed ELF file header (`Elf32_Ehdr` / `Elf64_Ehdr`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.width"></a>`width` | `BinfmtArch.bit_width` |  |
| <a name="fld-header.endian"></a>`endian` | `Binary.order` |  |
| <a name="fld-header.osabi"></a>`osAbi` | `int` |  |
| <a name="fld-header.abiversion"></a>`abiVersion` | `int` |  |
| <a name="fld-header.elftype"></a>`elfType` | `elf_type` |  |
| <a name="fld-header.arch"></a>`arch` | `BinfmtArch.arch` |  |
| <a name="fld-header.machine"></a>`machine` | `int` |  |
| <a name="fld-header.entry"></a>`entry` | `IntInf.int` |  |
| <a name="fld-header.phoff"></a>`phoff` | `IntInf.int` |  |
| <a name="fld-header.shoff"></a>`shoff` | `IntInf.int` |  |
| <a name="fld-header.flags"></a>`flags` | `Word32.word` |  |
| <a name="fld-header.phnum"></a>`phnum` | `int` |  |
| <a name="fld-header.shnum"></a>`shnum` | `int` |  |
| <a name="fld-header.shstrndx"></a>`shstrndx` | `int` |  |

### <a name="type-phdr"></a>`phdr`

```sml
type phdr = {
  pType : Word32.word,
  flags : Word32.word,
  offset : IntInf.int,
  vaddr : IntInf.int,
  paddr : IntInf.int,
  filesz : IntInf.int,
  memsz : IntInf.int,
  align : IntInf.int
}
```

Parsed ELF program header (`Elf32_Phdr` / `Elf64_Phdr`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-phdr.ptype"></a>`pType` | `Word32.word` |  |
| <a name="fld-phdr.flags"></a>`flags` | `Word32.word` |  |
| <a name="fld-phdr.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-phdr.vaddr"></a>`vaddr` | `IntInf.int` |  |
| <a name="fld-phdr.paddr"></a>`paddr` | `IntInf.int` |  |
| <a name="fld-phdr.filesz"></a>`filesz` | `IntInf.int` |  |
| <a name="fld-phdr.memsz"></a>`memsz` | `IntInf.int` |  |
| <a name="fld-phdr.align"></a>`align` | `IntInf.int` |  |

### <a name="type-section"></a>`section`

```sml
type section = {
  index : int,
  name : string,
  shType : Word32.word,
  flags : IntInf.int,
  addr : IntInf.int,
  offset : IntInf.int,
  size : IntInf.int,
  link : int,
  info : int,
  addrAlign : IntInf.int,
  entSize : IntInf.int,
  data : Word8Vector.vector
}
```

Parsed ELF section header and payload bytes (`Elf32_Shdr` / `Elf64_Shdr`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-section.index"></a>`index` | `int` |  |
| <a name="fld-section.name"></a>`name` | `string` |  |
| <a name="fld-section.shtype"></a>`shType` | `Word32.word` |  |
| <a name="fld-section.flags"></a>`flags` | `IntInf.int` |  |
| <a name="fld-section.addr"></a>`addr` | `IntInf.int` |  |
| <a name="fld-section.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-section.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-section.link"></a>`link` | `int` |  |
| <a name="fld-section.info"></a>`info` | `int` |  |
| <a name="fld-section.addralign"></a>`addrAlign` | `IntInf.int` |  |
| <a name="fld-section.entsize"></a>`entSize` | `IntInf.int` |  |
| <a name="fld-section.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-symbol"></a>`symbol`

```sml
type symbol = {
  index : int,
  name : string,
  bind : sym_bind,
  symType : sym_type,
  visibility : sym_vis,
  shndx : int,
  value : IntInf.int,
  size : IntInf.int
}
```

Parsed ELF symbol (`Elf32_Sym` / `Elf64_Sym`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symbol.index"></a>`index` | `int` |  |
| <a name="fld-symbol.name"></a>`name` | `string` |  |
| <a name="fld-symbol.bind"></a>`bind` | `sym_bind` |  |
| <a name="fld-symbol.symtype"></a>`symType` | `sym_type` |  |
| <a name="fld-symbol.visibility"></a>`visibility` | `sym_vis` |  |
| <a name="fld-symbol.shndx"></a>`shndx` | `int` | `0` \= `SHN_UNDEF`, `0xFFF1` \= `SHN_ABS`, `0xFFF2` \= `SHN_COMMON`. |
| <a name="fld-symbol.value"></a>`value` | `IntInf.int` |  |
| <a name="fld-symbol.size"></a>`size` | `IntInf.int` |  |

### <a name="type-relocation"></a>`relocation`

```sml
type relocation = {
  sectionIndex : int,
  targetSectionIndex : int,
  offset : IntInf.int,
  symIndex : int,
  symName : string,
  rawType : int,
  kind : BinfmtArch.reloc_kind,
  addend : IntInf.int
}
```

Parsed ELF relocation (`Elf*_Rel` / `Elf*_Rela`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relocation.sectionindex"></a>`sectionIndex` | `int` |  |
| <a name="fld-relocation.targetsectionindex"></a>`targetSectionIndex` | `int` |  |
| <a name="fld-relocation.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-relocation.symindex"></a>`symIndex` | `int` |  |
| <a name="fld-relocation.symname"></a>`symName` | `string` |  |
| <a name="fld-relocation.rawtype"></a>`rawType` | `int` |  |
| <a name="fld-relocation.kind"></a>`kind` | `BinfmtArch.reloc_kind` |  |
| <a name="fld-relocation.addend"></a>`addend` | `IntInf.int` |  |

### <a name="type-dynamic_entry"></a>`dynamic_entry`

```sml
type dynamic_entry = {
  tag : IntInf.int,
  value : IntInf.int,
  strValue : string option
}
```

Parsed `PT_DYNAMIC` / `.dynamic` entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dynamic_entry.tag"></a>`tag` | `IntInf.int` |  |
| <a name="fld-dynamic_entry.value"></a>`value` | `IntInf.int` |  |
| <a name="fld-dynamic_entry.strvalue"></a>`strValue` | `string option` |  |

### <a name="type-note"></a>`note`

```sml
type note = {
  name : string,
  noteType : Word32.word,
  desc : Word8Vector.vector
}
```

Parsed ELF note (`SHT_NOTE` / `PT_NOTE`, e.g. `NT_GNU_BUILD_ID`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-note.name"></a>`name` | `string` |  |
| <a name="fld-note.notetype"></a>`noteType` | `Word32.word` |  |
| <a name="fld-note.desc"></a>`desc` | `Word8Vector.vector` |  |

### <a name="type-elf"></a>`elf`

```sml
type elf = {
  header : header,
  phdrs : phdr list,
  sections : section list,
  symbols : symbol list,
  dynSymbols : symbol list,
  relocations : relocation list,
  dynamic : dynamic_entry list,
  notes : note list,
  interp : string option
}
```

Complete decoded ELF file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-elf.header"></a>`header` | `header` |  |
| <a name="fld-elf.phdrs"></a>`phdrs` | `phdr list` |  |
| <a name="fld-elf.sections"></a>`sections` | `section list` |  |
| <a name="fld-elf.symbols"></a>`symbols` | `symbol list` |  |
| <a name="fld-elf.dynsymbols"></a>`dynSymbols` | `symbol list` |  |
| <a name="fld-elf.relocations"></a>`relocations` | `relocation list` |  |
| <a name="fld-elf.dynamic"></a>`dynamic` | `dynamic_entry list` |  |
| <a name="fld-elf.notes"></a>`notes` | `note list` |  |
| <a name="fld-elf.interp"></a>`interp` | `string option` |  |

## Well-Known ELF Constants

### <a name="val-shtnull"></a>`shtNull`

```sml
val shtNull : Word32.word
```

`SHT_NULL` inactive section type (`0`).

### <a name="val-shtprogbits"></a>`shtProgbits`

```sml
val shtProgbits : Word32.word
```

`SHT_PROGBITS` program-defined section type (`1`).

### <a name="val-shtsymtab"></a>`shtSymtab`

```sml
val shtSymtab : Word32.word
```

`SHT_SYMTAB` symbol table section type (`2`).

### <a name="val-shtstrtab"></a>`shtStrtab`

```sml
val shtStrtab : Word32.word
```

`SHT_STRTAB` string table section type (`3`).

### <a name="val-shtrela"></a>`shtRela`

```sml
val shtRela : Word32.word
```

`SHT_RELA` relocation with explicit addends section type (`4`).

### <a name="val-shtdynamic"></a>`shtDynamic`

```sml
val shtDynamic : Word32.word
```

`SHT_DYNAMIC` dynamic linking section type (`6`).

### <a name="val-shtnote"></a>`shtNote`

```sml
val shtNote : Word32.word
```

`SHT_NOTE` note section type (`7`).

### <a name="val-shtnobits"></a>`shtNobits`

```sml
val shtNobits : Word32.word
```

`SHT_NOBITS` zero-filled BSS section type (`8`).

### <a name="val-shtrel"></a>`shtRel`

```sml
val shtRel : Word32.word
```

`SHT_REL` relocation without explicit addends section type (`9`).

### <a name="val-shtdynsym"></a>`shtDynsym`

```sml
val shtDynsym : Word32.word
```

`SHT_DYNSYM` dynamic symbol table section type (`11`).

### <a name="val-shthash"></a>`shtHash`

```sml
val shtHash : Word32.word
```

`SHT_HASH` System V symbol hash table section type (`5`).

### <a name="val-shtinitarray"></a>`shtInitArray`

```sml
val shtInitArray : Word32.word
```

`SHT_INIT_ARRAY` array of initialisers section type (`14`).

### <a name="val-shtfiniarray"></a>`shtFiniArray`

```sml
val shtFiniArray : Word32.word
```

`SHT_FINI_ARRAY` array of finalisers section type (`15`).

### <a name="val-shtpreinitarray"></a>`shtPreinitArray`

```sml
val shtPreinitArray : Word32.word
```

`SHT_PREINIT_ARRAY` array of pre-initialisers section type (`16`).

### <a name="val-shtgroup"></a>`shtGroup`

```sml
val shtGroup : Word32.word
```

`SHT_GROUP` section group (COMDAT) section type (`17`).

### <a name="val-shtgnuhash"></a>`shtGnuHash`

```sml
val shtGnuHash : Word32.word
```

`SHT_GNU_HASH` GNU symbol hash table section type (`0x6FFFFFF6`).

### <a name="val-shtgnuverdef"></a>`shtGnuVerdef`

```sml
val shtGnuVerdef : Word32.word
```

`SHT_GNU_verdef` version definitions section type (`0x6FFFFFFD`).

### <a name="val-shtgnuverneed"></a>`shtGnuVerneed`

```sml
val shtGnuVerneed : Word32.word
```

`SHT_GNU_verneed` versions needed section type (`0x6FFFFFFE`).

### <a name="val-shtgnuversym"></a>`shtGnuVersym`

```sml
val shtGnuVersym : Word32.word
```

`SHT_GNU_versym` symbol version indices section type (`0x6FFFFFFF`).

### <a name="val-shtx86_64unwind"></a>`shtX86_64Unwind`

```sml
val shtX86_64Unwind : Word32.word
```

`SHT_X86_64_UNWIND` x86-64 unwind tables (`.eh_frame`) section type (`0x70000001`).

### <a name="val-shfwrite"></a>`shfWrite`

```sml
val shfWrite : IntInf.int
```

`SHF_WRITE` writable section flag (`0x1`).

### <a name="val-shfalloc"></a>`shfAlloc`

```sml
val shfAlloc : IntInf.int
```

`SHF_ALLOC` memory-resident section flag (`0x2`).

### <a name="val-shfexecinstr"></a>`shfExecInstr`

```sml
val shfExecInstr : IntInf.int
```

`SHF_EXECINSTR` executable code section flag (`0x4`).

### <a name="val-shfmerge"></a>`shfMerge`

```sml
val shfMerge : IntInf.int
```

`SHF_MERGE` mergeable constants section flag (`0x10`).

### <a name="val-shfstrings"></a>`shfStrings`

```sml
val shfStrings : IntInf.int
```

`SHF_STRINGS` null-terminated strings section flag (`0x20`).

### <a name="val-shfinfolink"></a>`shfInfoLink`

```sml
val shfInfoLink : IntInf.int
```

`SHF_INFO_LINK` section `sh_info` holds section index flag (`0x40`).

### <a name="val-shfcompressed"></a>`shfCompressed`

```sml
val shfCompressed : IntInf.int
```

`SHF_COMPRESSED` zlib/zstd compressed section flag (`0x800`).

### <a name="val-shfgroup"></a>`shfGroup`

```sml
val shfGroup : IntInf.int
```

`SHF_GROUP` member of a section group flag (`0x200`).

### <a name="val-shftls"></a>`shfTls`

```sml
val shfTls : IntInf.int
```

`SHF_TLS` thread-local storage section flag (`0x400`).

### <a name="val-shnundef"></a>`shnUndef`

```sml
val shnUndef : int
```

`SHN_UNDEF` undefined symbol section index (`0`).

### <a name="val-shnabs"></a>`shnAbs`

```sml
val shnAbs : int
```

`SHN_ABS` absolute symbol section index (`0xFFF1`).

### <a name="val-shncommon"></a>`shnCommon`

```sml
val shnCommon : int
```

`SHN_COMMON` common symbol section index (`0xFFF2`).

### <a name="val-ptload"></a>`ptLoad`

```sml
val ptLoad : Word32.word
```

`PT_LOAD` loadable program segment type (`1`).

### <a name="val-ptdynamic"></a>`ptDynamic`

```sml
val ptDynamic : Word32.word
```

`PT_DYNAMIC` dynamic linking segment type (`2`).

### <a name="val-ptinterp"></a>`ptInterp`

```sml
val ptInterp : Word32.word
```

`PT_INTERP` dynamic linker path segment type (`3`).

### <a name="val-ptnote"></a>`ptNote`

```sml
val ptNote : Word32.word
```

`PT_NOTE` auxiliary note segment type (`4`).

### <a name="val-ptphdr"></a>`ptPhdr`

```sml
val ptPhdr : Word32.word
```

`PT_PHDR` program header table segment type (`6`).

### <a name="val-pttls"></a>`ptTls`

```sml
val ptTls : Word32.word
```

`PT_TLS` thread-local storage template segment type (`7`).

### <a name="val-ptgnuehframe"></a>`ptGnuEhFrame`

```sml
val ptGnuEhFrame : Word32.word
```

`PT_GNU_EH_FRAME` unwind header segment type (`0x6474E550`).

### <a name="val-ptgnustack"></a>`ptGnuStack`

```sml
val ptGnuStack : Word32.word
```

`PT_GNU_STACK` stack executability segment type (`0x6474E551`).

### <a name="val-ptgnurelro"></a>`ptGnuRelro`

```sml
val ptGnuRelro : Word32.word
```

`PT_GNU_RELRO` read-only after relocation segment type (`0x6474E552`).

### <a name="val-ptgnuproperty"></a>`ptGnuProperty`

```sml
val ptGnuProperty : Word32.word
```

`PT_GNU_PROPERTY` program properties segment type (`0x6474E553`).

### <a name="val-pfx"></a>`pfX`

```sml
val pfX : Word32.word
```

`PF_X` executable segment permission flag (`1`).

### <a name="val-pfw"></a>`pfW`

```sml
val pfW : Word32.word
```

`PF_W` writable segment permission flag (`2`).

### <a name="val-pfr"></a>`pfR`

```sml
val pfR : Word32.word
```

`PF_R` readable segment permission flag (`4`).

### <a name="val-dtnull"></a>`dtNull`

```sml
val dtNull : IntInf.int
```

`DT_NULL` end of the dynamic section tag (`0`).

### <a name="val-dtneeded"></a>`dtNeeded`

```sml
val dtNeeded : IntInf.int
```

`DT_NEEDED` a needed shared object's name tag (`1`).

### <a name="val-dthash"></a>`dtHash`

```sml
val dtHash : IntInf.int
```

`DT_HASH` System V hash table address tag (`4`).

### <a name="val-dtstrtab"></a>`dtStrtab`

```sml
val dtStrtab : IntInf.int
```

`DT_STRTAB` dynamic string table address tag (`5`).

### <a name="val-dtsymtab"></a>`dtSymtab`

```sml
val dtSymtab : IntInf.int
```

`DT_SYMTAB` dynamic symbol table address tag (`6`).

### <a name="val-dtrela"></a>`dtRela`

```sml
val dtRela : IntInf.int
```

`DT_RELA` relocation table address tag (`7`).

### <a name="val-dtrelasz"></a>`dtRelasz`

```sml
val dtRelasz : IntInf.int
```

`DT_RELASZ` relocation table size tag (`8`).

### <a name="val-dtrelaent"></a>`dtRelaent`

```sml
val dtRelaent : IntInf.int
```

`DT_RELAENT` relocation entry size tag (`9`).

### <a name="val-dtstrsz"></a>`dtStrsz`

```sml
val dtStrsz : IntInf.int
```

`DT_STRSZ` dynamic string table size tag (`10`).

### <a name="val-dtsyment"></a>`dtSyment`

```sml
val dtSyment : IntInf.int
```

`DT_SYMENT` dynamic symbol entry size tag (`11`).

### <a name="val-dtinit"></a>`dtInit`

```sml
val dtInit : IntInf.int
```

`DT_INIT` initialisation function address tag (`12`).

### <a name="val-dtfini"></a>`dtFini`

```sml
val dtFini : IntInf.int
```

`DT_FINI` termination function address tag (`13`).

### <a name="val-dtsoname"></a>`dtSoname`

```sml
val dtSoname : IntInf.int
```

`DT_SONAME` a shared object's own name tag (`14`).

### <a name="val-dtdebug"></a>`dtDebug`

```sml
val dtDebug : IntInf.int
```

`DT_DEBUG` debugger hook tag (`21`).

### <a name="val-dtinitarray"></a>`dtInitArray`

```sml
val dtInitArray : IntInf.int
```

`DT_INIT_ARRAY` initialiser array address tag (`25`).

### <a name="val-dtfiniarray"></a>`dtFiniArray`

```sml
val dtFiniArray : IntInf.int
```

`DT_FINI_ARRAY` finaliser array address tag (`26`).

### <a name="val-dtinitarraysz"></a>`dtInitArraysz`

```sml
val dtInitArraysz : IntInf.int
```

`DT_INIT_ARRAYSZ` initialiser array size tag (`27`).

### <a name="val-dtfiniarraysz"></a>`dtFiniArraysz`

```sml
val dtFiniArraysz : IntInf.int
```

`DT_FINI_ARRAYSZ` finaliser array size tag (`28`).

### <a name="val-dtflags"></a>`dtFlags`

```sml
val dtFlags : IntInf.int
```

`DT_FLAGS` flags tag (`30`); `DF_BIND_NOW` is `8`.

### <a name="val-dtpreinitarray"></a>`dtPreinitArray`

```sml
val dtPreinitArray : IntInf.int
```

`DT_PREINIT_ARRAY` pre-initialiser array address tag (`32`).

### <a name="val-dtpreinitarraysz"></a>`dtPreinitArraysz`

```sml
val dtPreinitArraysz : IntInf.int
```

`DT_PREINIT_ARRAYSZ` pre-initialiser array size tag (`33`).

### <a name="val-dtgnuhash"></a>`dtGnuHash`

```sml
val dtGnuHash : IntInf.int
```

`DT_GNU_HASH` GNU hash table address tag (`0x6FFFFEF5`).

### <a name="val-dtversym"></a>`dtVersym`

```sml
val dtVersym : IntInf.int
```

`DT_VERSYM` `.gnu.version` address tag (`0x6FFFFFF0`).

### <a name="val-dtrelacount"></a>`dtRelacount`

```sml
val dtRelacount : IntInf.int
```

`DT_RELACOUNT` number of relative relocations tag (`0x6FFFFFF9`), which come first in the table.

### <a name="val-dtflags1"></a>`dtFlags1`

```sml
val dtFlags1 : IntInf.int
```

`DT_FLAGS_1` more flags tag (`0x6FFFFFFB`); `DF_1_NOW` is `1`, `DF_1_PIE` `0x08000000`.

### <a name="val-dtverneed"></a>`dtVerneed`

```sml
val dtVerneed : IntInf.int
```

`DT_VERNEED` `.gnu.version_r` address tag (`0x6FFFFFFE`).

### <a name="val-dtverneednum"></a>`dtVerneednum`

```sml
val dtVerneednum : IntInf.int
```

`DT_VERNEEDNUM` number of `.gnu.version_r` entries tag (`0x6FFFFFFF`).

## Reading, Inspection &amp; Decompression

### <a name="val-iself"></a>`isElf`

```sml
val isElf : Word8Vector.vector -> bool
```

`isElf bytes` returns `true` iff `bytes` begins with `\x7FELF`.

**Example** `BinfmtElf.isElf (Word8Vector.fromList [0wx7F, 0wx45, 0wx4C, 0wx46])`

### <a name="val-parse"></a>`parse`

```sml
val parse : BinfmtLimits.limits -> Word8Vector.vector -> elf
```

`parse limits bytes` parses an ELF32 or ELF64 (LE or BE) binary into [`elf`](#type-elf).

### <a name="val-findsection"></a>`findSection`

```sml
val findSection : string * elf -> section option
```

`findSection (name, elf)` returns the first section with matching `name`.

### <a name="val-compressionheader"></a>`compressionHeader`

```sml
val compressionHeader : elf * section -> {chType : Word32.word, size : IntInf.int, addrAlign : IntInf.int, payload : Word8Vector.vector} option
```

`compressionHeader (elf, sec)` reads the `Elf32_Chdr`/`Elf64_Chdr` of an `SHF_COMPRESSED` section: `NONE` for a section without the flag.

The algorithm `chType` is `0w1` for zlib and `0w2` for zstd; [`size`](../../basis/sig/STRING.md#val-size) and
`addrAlign` are the uncompressed section's, and `payload` is the
compressed stream after the header. Decompressing it is
BinfmtElfCompressed.sectionDataDecompressed's, in lib/binfmt/obj.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compressionheader.chtype"></a>`chType` | `Word32.word` |  |
| <a name="fld-compressionheader.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-compressionheader.addralign"></a>`addrAlign` | `IntInf.int` |  |
| <a name="fld-compressionheader.payload"></a>`payload` | `Word8Vector.vector` |  |

### <a name="val-buildid"></a>`buildId`

```sml
val buildId : elf -> Word8Vector.vector option
```

`buildId elf` extracts the `NT_GNU_BUILD_ID` bytes if present in `notes`.

### <a name="val-vaddrtooffset"></a>`vaddrToOffset`

```sml
val vaddrToOffset : elf * IntInf.int -> IntInf.int option
```

`vaddrToOffset (elf, vaddr)` maps virtual address `vaddr` to its file byte offset via `PT_LOAD` segments.

### <a name="val-neededlibs"></a>`neededLibs`

```sml
val neededLibs : elf -> string list
```

`neededLibs elf` returns all `DT_NEEDED` shared library names in order.

### <a name="val-soname"></a>`soname`

```sml
val soname : elf -> string option
```

`soname elf` returns a shared object's `DT_SONAME`, if it has one.

### <a name="val-symbolversions"></a>`symbolVersions`

```sml
val symbolVersions : elf -> int vector
```

`symbolVersions elf` returns the `.gnu.version` index of each of `#dynSymbols elf`, in order.

`0` is local, `1` global (unversioned), and `2` up a version of
[`versionDefinitions`](#val-versiondefinitions) or [`versionNeeds`](#val-versionneeds); `0x8000` is set on a hidden
(non-default) one. Without the section every index is `1`.

### <a name="type-version_def"></a>`version_def`

```sml
type version_def = {index : int, flags : int, name : string}
```

A version a shared object defines (`Elf64_Verdef` and its first `Elf64_Verdaux`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-version_def.index"></a>`index` | `int` |  |
| <a name="fld-version_def.flags"></a>`flags` | `int` |  |
| <a name="fld-version_def.name"></a>`name` | `string` |  |

### <a name="val-versiondefinitions"></a>`versionDefinitions`

```sml
val versionDefinitions : elf -> version_def list
```

`versionDefinitions elf` lists the versions `.gnu.version_d` defines, in order.

### <a name="type-version_need"></a>`version_need`

```sml
type version_need = {index : int, flags : int, name : string, hash : Word32.word}
```

A version a file needs of a shared object (`Elf64_Vernaux`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-version_need.index"></a>`index` | `int` |  |
| <a name="fld-version_need.flags"></a>`flags` | `int` |  |
| <a name="fld-version_need.name"></a>`name` | `string` |  |
| <a name="fld-version_need.hash"></a>`hash` | `Word32.word` |  |

### <a name="val-versionneeds"></a>`versionNeeds`

```sml
val versionNeeds : elf -> (string * version_need list) list
```

`versionNeeds elf` lists, for each shared object `.gnu.version_r` names, the versions needed of it.

### <a name="val-elfhash"></a>`elfHash`

```sml
val elfHash : string -> Word32.word
```

`elfHash name` returns the System V ABI hash of `name`, as `.hash`, `vd_hash` and `vna_hash` use it.

**Example** `BinfmtElf.elfHash "GLIBC_2.2.5" = 0wx09691A75`

### <a name="val-reloctypename"></a>`relocTypeName`

```sml
val relocTypeName : BinfmtArch.arch * int -> string
```

`relocTypeName (arch, raw)` names an ELF relocation type, `"R_X86_64_PLT32"` for `(BinfmtArch.X86_64, 4)`.

A type it does not know, or of an architecture other than x86-64, is
written with its number: `"R_X86_64_99"`, `"R_aarch64_257"`.

## Relocation Code Conversion

### <a name="val-relockindfromelf"></a>`relocKindFromElf`

```sml
val relocKindFromElf : BinfmtArch.arch * int -> BinfmtArch.reloc_kind
```

`relocKindFromElf (arch, raw)` maps an ELF machine relocation code to [`BinfmtArch.reloc_kind`](../sig/BINFMT_ARCH.md#type-reloc_kind).

### <a name="val-relockindtoelf"></a>`relocKindToElf`

```sml
val relocKindToElf : BinfmtArch.arch * BinfmtArch.reloc_kind -> int
```

`relocKindToElf (arch, kind)` maps a neutral [`BinfmtArch.reloc_kind`](../sig/BINFMT_ARCH.md#type-reloc_kind) to its ELF relocation code.

## Writing Linkable Objects (\`ET\_REL\`) &amp; Standalone Executables (\`ET\_EXEC\`)

### <a name="type-obj_section"></a>`obj_section`

```sml
type obj_section = {
  name : string,
  shType : Word32.word,
  flags : IntInf.int,
  addrAlign : IntInf.int,
  entSize : IntInf.int,
  data : Word8Vector.vector
}
```

Section specification for [`encodeObject`](#val-encodeobject).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-obj_section.name"></a>`name` | `string` |  |
| <a name="fld-obj_section.shtype"></a>`shType` | `Word32.word` |  |
| <a name="fld-obj_section.flags"></a>`flags` | `IntInf.int` |  |
| <a name="fld-obj_section.addralign"></a>`addrAlign` | `IntInf.int` |  |
| <a name="fld-obj_section.entsize"></a>`entSize` | `IntInf.int` |  |
| <a name="fld-obj_section.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-obj_symbol"></a>`obj_symbol`

```sml
type obj_symbol = {
  name : string,
  bind : sym_bind,
  symType : sym_type,
  visibility : sym_vis,
  sectionName : string option,
  value : IntInf.int,
  size : IntInf.int
}
```

Symbol specification for [`encodeObject`](#val-encodeobject).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-obj_symbol.name"></a>`name` | `string` |  |
| <a name="fld-obj_symbol.bind"></a>`bind` | `sym_bind` |  |
| <a name="fld-obj_symbol.symtype"></a>`symType` | `sym_type` |  |
| <a name="fld-obj_symbol.visibility"></a>`visibility` | `sym_vis` |  |
| <a name="fld-obj_symbol.sectionname"></a>`sectionName` | `string option` | `NONE` \= `SHN_UNDEF` external symbol. |
| <a name="fld-obj_symbol.value"></a>`value` | `IntInf.int` |  |
| <a name="fld-obj_symbol.size"></a>`size` | `IntInf.int` |  |

### <a name="type-obj_reloc"></a>`obj_reloc`

```sml
type obj_reloc = {
  sectionName : string,
  offset : IntInf.int,
  symName : string,
  kind : BinfmtArch.reloc_kind,
  addend : IntInf.int
}
```

Relocation specification for [`encodeObject`](#val-encodeobject).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-obj_reloc.sectionname"></a>`sectionName` | `string` |  |
| <a name="fld-obj_reloc.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-obj_reloc.symname"></a>`symName` | `string` |  |
| <a name="fld-obj_reloc.kind"></a>`kind` | `BinfmtArch.reloc_kind` |  |
| <a name="fld-obj_reloc.addend"></a>`addend` | `IntInf.int` |  |

### <a name="val-encodeobject"></a>`encodeObject`

```sml
val encodeObject : {
  target : BinfmtArch.target,
  sections : obj_section list,
  symbols : obj_symbol list,
  relocations : obj_reloc list
} -> Word8Vector.vector
```

`encodeObject spec` builds a compliant linkable ELF32/ELF64 `ET_REL` (`.o`) object file.

Automatically orders `STB_LOCAL` before `STB_GLOBAL`/`STB_WEAK`, sets
`.symtab` `sh_info`, emits `.rela.<sec>` sections, and includes a
non-executable `.note.GNU-stack` section.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeobject.target"></a>`target` | `BinfmtArch.target` |  |
| <a name="fld-encodeobject.sections"></a>`sections` | `obj_section list` |  |
| <a name="fld-encodeobject.symbols"></a>`symbols` | `obj_symbol list` |  |
| <a name="fld-encodeobject.relocations"></a>`relocations` | `obj_reloc list` |  |

### <a name="val-encodeexecutable"></a>`encodeExecutable`

```sml
val encodeExecutable : {
  target : BinfmtArch.target,
  baseAddr : IntInf.int,
  entryOffset : IntInf.int,
  code : Word8Vector.vector,
  rodata : Word8Vector.vector,
  data : Word8Vector.vector,
  symbols : obj_symbol list,
  extraSections : obj_section list
} -> Word8Vector.vector
```

`encodeExecutable spec` builds a standalone runnable static ELF64 `ET_EXEC` binary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeexecutable.target"></a>`target` | `BinfmtArch.target` |  |
| <a name="fld-encodeexecutable.baseaddr"></a>`baseAddr` | `IntInf.int` |  |
| <a name="fld-encodeexecutable.entryoffset"></a>`entryOffset` | `IntInf.int` |  |
| <a name="fld-encodeexecutable.code"></a>`code` | `Word8Vector.vector` |  |
| <a name="fld-encodeexecutable.rodata"></a>`rodata` | `Word8Vector.vector` |  |
| <a name="fld-encodeexecutable.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-encodeexecutable.symbols"></a>`symbols` | `obj_symbol list` |  |
| <a name="fld-encodeexecutable.extrasections"></a>`extraSections` | `obj_section list` |  |

## Relocatable Objects by Index (assemblers and compilers)

### <a name="type-contents"></a>`contents`

```sml
datatype contents = Bytes of Word8Vector.vector | NoBits of IntInf.int
```

A section's bytes for [`encodeRelocatable`](#val-encoderelocatable): given, or `SHT_NOBITS` zeros of a size.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bytes"></a>`Bytes` | `Word8Vector.vector` |  |
| <a name="con-nobits"></a>`NoBits` | `IntInf.int` |  |

### <a name="type-rel_section"></a>`rel_section`

```sml
type rel_section = {
  name : string,
  shType : Word32.word,
  flags : IntInf.int,
  addrAlign : IntInf.int,
  entSize : IntInf.int,
  contents : contents
}
```

Section specification for [`encodeRelocatable`](#val-encoderelocatable).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rel_section.name"></a>`name` | `string` |  |
| <a name="fld-rel_section.shtype"></a>`shType` | `Word32.word` |  |
| <a name="fld-rel_section.flags"></a>`flags` | `IntInf.int` |  |
| <a name="fld-rel_section.addralign"></a>`addrAlign` | `IntInf.int` |  |
| <a name="fld-rel_section.entsize"></a>`entSize` | `IntInf.int` |  |
| <a name="fld-rel_section.contents"></a>`contents` | `contents` |  |

### <a name="type-sym_place"></a>`sym_place`

```sml
datatype sym_place = Undefined | Absolute | Common | InSection of int
```

Where a symbol of [`encodeRelocatable`](#val-encoderelocatable) is defined: in a section by its index in the list given, or `SHN_UNDEF`, `SHN_ABS`, `SHN_COMMON`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-undefined"></a>`Undefined` |  |  |
| <a name="con-absolute"></a>`Absolute` |  |  |
| <a name="con-common"></a>`Common` |  |  |
| <a name="con-insection"></a>`InSection` | `int` |  |

### <a name="type-rel_symbol"></a>`rel_symbol`

```sml
type rel_symbol = {
  name : string,
  bind : sym_bind,
  symType : sym_type,
  visibility : sym_vis,
  place : sym_place,
  value : IntInf.int,
  size : IntInf.int
}
```

Symbol specification for [`encodeRelocatable`](#val-encoderelocatable).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rel_symbol.name"></a>`name` | `string` |  |
| <a name="fld-rel_symbol.bind"></a>`bind` | `sym_bind` |  |
| <a name="fld-rel_symbol.symtype"></a>`symType` | `sym_type` |  |
| <a name="fld-rel_symbol.visibility"></a>`visibility` | `sym_vis` |  |
| <a name="fld-rel_symbol.place"></a>`place` | `sym_place` |  |
| <a name="fld-rel_symbol.value"></a>`value` | `IntInf.int` |  |
| <a name="fld-rel_symbol.size"></a>`size` | `IntInf.int` |  |

### <a name="type-reloc_target"></a>`reloc_target`

```sml
datatype reloc_target = ToSymbol of int | ToSection of int
```

What a relocation of [`encodeRelocatable`](#val-encoderelocatable) names: a symbol by its index in the list given, or a section's own `STT_SECTION` symbol by the section's index.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tosymbol"></a>`ToSymbol` | `int` |  |
| <a name="con-tosection"></a>`ToSection` | `int` |  |

### <a name="type-rel_reloc"></a>`rel_reloc`

```sml
type rel_reloc = {
  offset : IntInf.int,
  rawType : int,
  target : reloc_target,
  addend : IntInf.int
}
```

Relocation specification for [`encodeRelocatable`](#val-encoderelocatable): `rawType` is the machine's `R_*` number.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rel_reloc.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-rel_reloc.rawtype"></a>`rawType` | `int` |  |
| <a name="fld-rel_reloc.target"></a>`target` | `reloc_target` |  |
| <a name="fld-rel_reloc.addend"></a>`addend` | `IntInf.int` |  |

### <a name="val-encoderelocatable"></a>`encodeRelocatable`

```sml
val encodeRelocatable : {
  target : BinfmtArch.target,
  sections : rel_section list,
  symbols : rel_symbol list,
  relocations : (int * rel_reloc list) list
} -> Word8Vector.vector
```

`encodeRelocatable {target, sections, symbols, relocations}` builds an `ET_REL` object whose symbols and relocations name each other by index.

It takes time linear in the object's size. The object holds the null section, `sections` in order, a relocation
section for each `(i, relocs)` of `relocations` that is not empty
(`.rela` \+ the name of section `i`; `.rel` for i386), `.symtab`,
`.strtab` and `.shstrtab`. Its symbol table is the null symbol, an
`STT_SECTION` symbol for each section, the `STB_LOCAL` symbols of
`symbols`, then the others, each group in the order given. A string is
written once each time it is named: no table is searched.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encoderelocatable.target"></a>`target` | `BinfmtArch.target` |  |
| <a name="fld-encoderelocatable.sections"></a>`sections` | `rel_section list` |  |
| <a name="fld-encoderelocatable.symbols"></a>`symbols` | `rel_symbol list` |  |
| <a name="fld-encoderelocatable.relocations"></a>`relocations` | `(int * rel_reloc list) list` |  |

## Encoding ELF Records (linkers)

### <a name="type-shdr"></a>`shdr`

```sml
type shdr = {
  nameOff : int,
  shType : Word32.word,
  flags : IntInf.int,
  addr : IntInf.int,
  offset : IntInf.int,
  size : IntInf.int,
  link : int,
  info : int,
  addrAlign : IntInf.int,
  entSize : IntInf.int
}
```

A section header as written: `nameOff` is an offset into `.shstrtab`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shdr.nameoff"></a>`nameOff` | `int` |  |
| <a name="fld-shdr.shtype"></a>`shType` | `Word32.word` |  |
| <a name="fld-shdr.flags"></a>`flags` | `IntInf.int` |  |
| <a name="fld-shdr.addr"></a>`addr` | `IntInf.int` |  |
| <a name="fld-shdr.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-shdr.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-shdr.link"></a>`link` | `int` |  |
| <a name="fld-shdr.info"></a>`info` | `int` |  |
| <a name="fld-shdr.addralign"></a>`addrAlign` | `IntInf.int` |  |
| <a name="fld-shdr.entsize"></a>`entSize` | `IntInf.int` |  |

### <a name="type-sym_entry"></a>`sym_entry`

```sml
type sym_entry = {
  nameOff : int,
  bind : sym_bind,
  symType : sym_type,
  visibility : sym_vis,
  shndx : int,
  value : IntInf.int,
  size : IntInf.int
}
```

A symbol as written: `nameOff` is an offset into its string table, `shndx` a section index or an `SHN_*`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sym_entry.nameoff"></a>`nameOff` | `int` |  |
| <a name="fld-sym_entry.bind"></a>`bind` | `sym_bind` |  |
| <a name="fld-sym_entry.symtype"></a>`symType` | `sym_type` |  |
| <a name="fld-sym_entry.visibility"></a>`visibility` | `sym_vis` |  |
| <a name="fld-sym_entry.shndx"></a>`shndx` | `int` |  |
| <a name="fld-sym_entry.value"></a>`value` | `IntInf.int` |  |
| <a name="fld-sym_entry.size"></a>`size` | `IntInf.int` |  |

### <a name="type-rela_entry"></a>`rela_entry`

```sml
type rela_entry = {
  offset : IntInf.int,
  symIndex : int,
  rawType : int,
  addend : IntInf.int
}
```

A relocation with an addend as written (`Elf64_Rela`, `Elf32_Rela`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rela_entry.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-rela_entry.symindex"></a>`symIndex` | `int` |  |
| <a name="fld-rela_entry.rawtype"></a>`rawType` | `int` |  |
| <a name="fld-rela_entry.addend"></a>`addend` | `IntInf.int` |  |

### <a name="val-encodeheader"></a>`encodeHeader`

```sml
val encodeHeader : header -> Word8Vector.vector
```

`encodeHeader hdr` returns the 64- or 52-byte ELF header of `hdr`; its `phentsize` and `shentsize` follow `#width hdr`.

### <a name="val-encodeprogramheader"></a>`encodeProgramHeader`

```sml
val encodeProgramHeader : BinfmtArch.bit_width * Binary.order -> phdr -> Word8Vector.vector
```

`encodeProgramHeader (width, order) ph` returns the 56- or 32-byte program header of `ph`.

### <a name="val-encodesectionheader"></a>`encodeSectionHeader`

```sml
val encodeSectionHeader : BinfmtArch.bit_width * Binary.order -> shdr -> Word8Vector.vector
```

`encodeSectionHeader (width, order) sh` returns the 64- or 40-byte section header of `sh`.

### <a name="val-encodesymbol"></a>`encodeSymbol`

```sml
val encodeSymbol : BinfmtArch.bit_width * Binary.order -> sym_entry -> Word8Vector.vector
```

`encodeSymbol (width, order) sym` returns the 24- or 16-byte symbol table entry of `sym`.

### <a name="val-encoderela"></a>`encodeRela`

```sml
val encodeRela : BinfmtArch.bit_width * Binary.order -> rela_entry -> Word8Vector.vector
```

`encodeRela (width, order) r` returns the 24- or 12-byte relocation entry of `r`.

### <a name="val-encodedynamicentry"></a>`encodeDynamicEntry`

```sml
val encodeDynamicEntry : BinfmtArch.bit_width * Binary.order -> {tag : IntInf.int, value : IntInf.int} -> Word8Vector.vector
```

`encodeDynamicEntry (width, order) {tag, value}` returns the 16- or 8-byte `.dynamic` entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodedynamicentry.tag"></a>`tag` | `IntInf.int` |  |
| <a name="fld-encodedynamicentry.value"></a>`value` | `IntInf.int` |  |

### <a name="val-encodehashtable"></a>`encodeHashTable`

```sml
val encodeHashTable : Binary.order -> {nbucket : int, names : string vector} -> Word8Vector.vector
```

`encodeHashTable order {nbucket, names}` returns the System V `.hash` section of the dynamic symbols named `names` (index 0, the null symbol, first).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodehashtable.nbucket"></a>`nbucket` | `int` |  |
| <a name="fld-encodehashtable.names"></a>`names` | `string vector` |  |

### <a name="val-encodeversionsymbols"></a>`encodeVersionSymbols`

```sml
val encodeVersionSymbols : Binary.order -> int vector -> Word8Vector.vector
```

`encodeVersionSymbols order indices` returns the `.gnu.version` section: one 16-bit index per dynamic symbol.

### <a name="val-encodeversionneeds"></a>`encodeVersionNeeds`

```sml
val encodeVersionNeeds : Binary.order -> {fileOff : int, versions : {index : int, flags : int, nameOff : int, hash : Word32.word} list} list -> Word8Vector.vector
```

`encodeVersionNeeds order files` returns the `.gnu.version_r` section: per needed file (its name's offset in `.dynstr`), the versions needed of it.

Each version is `{index, flags, nameOff, hash}`: the `.gnu.version`
index that names it, its `vna_flags`, its name's offset in `.dynstr`
and [`elfHash`](#val-elfhash) of its name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeversionneeds.fileoff"></a>`fileOff` | `int` |  |
| <a name="fld-encodeversionneeds.versions"></a>`versions` | `{index : int, flags : int, nameOff : int, hash : Word32.word} list` |  |

## Surgical Updates

### <a name="val-encodenote"></a>`encodeNote`

```sml
val encodeNote : note -> Word8Vector.vector
```

`encodeNote {name, noteType, desc}` encodes one 4-byte-aligned ELF note record, in little-endian order.

### <a name="val-setbuildid"></a>`setBuildId`

```sml
val setBuildId : Word8Vector.vector * Word8Vector.vector -> Word8Vector.vector
```

`setBuildId (buildIdBytes, elfBytes)` appends or replaces `.note.gnu.build-id` in an `ET_REL` object.

## See also

[`BINFMT_ARCH`](../sig/BINFMT_ARCH.md), `BINFMT_OBJ`, [`BINFMT_DWARF`](../sig/BINFMT_DWARF.md)

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_elf\_sig.sml; do not edit.</sub>
