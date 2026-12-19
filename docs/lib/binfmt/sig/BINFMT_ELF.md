# signature BINFMT_ELF

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; **BINFMT_ELF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 55 of 55 entries documented |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_elf\_sig.sml](../../../../lib/binfmt/binfmt_elf_sig.sml) |

## Synopsis

```sml
signature BINFMT_ELF
structure BinfmtElf :> BINFMT_ELF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinfmtElf`](../str/BinfmtElf.md) | Complete ELF32 &amp; ELF64 (little- and big-endian) reader, SHF\_COMPRESSED decompressor, linkable ET\_REL and standalone ET\_EXEC writer (docs/plans/lib/binfmt.md, M3). | [lib/binfmt/binfmt\_elf.sml](../../../../lib/binfmt/binfmt_elf.sml) |

Complete ELF32 and ELF64 (little- and big-endian) reader, `SHF_COMPRESSED`
decompressor, linkable `ET_REL` and standalone `ET_EXEC` writer, and surgical
section/note/symbol updater (docs/plans/lib/binfmt.md, M3).

## Contents

[Types](#types) &middot;
[Well-Known ELF Constants](#well-known-elf-constants) &middot;
[Reading, Inspection &amp; Decompression](#reading-inspection--decompression) &middot;
[Relocation Code Conversion](#relocation-code-conversion) &middot;
[Writing Linkable Objects (\`ET\_REL\`) &amp; Standalone Executables (\`ET\_EXEC\`)](#writing-linkable-objects-etrel--standalone-executables-etexec) &middot;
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
  val <a href="#val-shfwrite">shfWrite</a> : IntInf.int
  val <a href="#val-shfalloc">shfAlloc</a> : IntInf.int
  val <a href="#val-shfexecinstr">shfExecInstr</a> : IntInf.int
  val <a href="#val-shfmerge">shfMerge</a> : IntInf.int
  val <a href="#val-shfstrings">shfStrings</a> : IntInf.int
  val <a href="#val-shfinfolink">shfInfoLink</a> : IntInf.int
  val <a href="#val-shfcompressed">shfCompressed</a> : IntInf.int
  val <a href="#val-ptload">ptLoad</a> : Word32.word
  val <a href="#val-ptdynamic">ptDynamic</a> : Word32.word
  val <a href="#val-ptinterp">ptInterp</a> : Word32.word
  val <a href="#val-ptnote">ptNote</a> : Word32.word
  val <a href="#val-ptgnuehframe">ptGnuEhFrame</a> : Word32.word
  val <a href="#val-ptgnustack">ptGnuStack</a> : Word32.word
  val <a href="#val-ptgnurelro">ptGnuRelro</a> : Word32.word
  val <a href="#val-pfx">pfX</a> : Word32.word
  val <a href="#val-pfw">pfW</a> : Word32.word
  val <a href="#val-pfr">pfR</a> : Word32.word
  val <a href="#val-iself">isElf</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-parse">parse</a> : BinfmtLimits.limits -&gt; Word8Vector.vector -&gt; elf
  val <a href="#val-findsection">findSection</a> : string * elf -&gt; section option
  val <a href="#val-sectiondatadecompressed">sectionDataDecompressed</a> : BinfmtLimits.limits -&gt; elf * section -&gt; Word8Vector.vector
  val <a href="#val-buildid">buildId</a> : elf -&gt; Word8Vector.vector option
  val <a href="#val-vaddrtooffset">vaddrToOffset</a> : elf * IntInf.int -&gt; IntInf.int option
  val <a href="#val-neededlibs">neededLibs</a> : elf -&gt; string list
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

### <a name="val-sectiondatadecompressed"></a>`sectionDataDecompressed`

```sml
val sectionDataDecompressed : BinfmtLimits.limits -> elf * section -> Word8Vector.vector
```

`sectionDataDecompressed limits (elf, sec)` returns `sec`'s payload, transparently decompressing `SHF_COMPRESSED` ([`Zlib`](../../compress/str/Zlib.md) or [`Zstd`](../../compress/str/Zstd.md)) sections.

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

## Surgical Updates

### <a name="val-encodenote"></a>`encodeNote`

```sml
val encodeNote : note -> Word8Vector.vector
```

`encodeNote {name, noteType, desc}` encodes one 4-byte-aligned ELF note record.

### <a name="val-setbuildid"></a>`setBuildId`

```sml
val setBuildId : Word8Vector.vector * Word8Vector.vector -> Word8Vector.vector
```

`setBuildId (buildIdBytes, elfBytes)` appends or replaces `.note.gnu.build-id` in an `ET_REL` object.

## See also

[`BINFMT_ARCH`](../sig/BINFMT_ARCH.md), [`BINFMT_OBJ`](../sig/BINFMT_OBJ.md), [`BINFMT_DWARF`](../sig/BINFMT_DWARF.md)

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_elf\_sig.sml; do not edit.</sub>
