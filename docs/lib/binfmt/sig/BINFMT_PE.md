# signature BINFMT_PE

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; **BINFMT_PE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 56 of 56 entries documented |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_pe\_sig.sml](../../../../lib/binfmt/binfmt_pe_sig.sml) |

## Synopsis

```sml
signature BINFMT_PE
structure BinfmtPe :> BINFMT_PE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinfmtPe`](../str/BinfmtPe.md) | Complete Windows COFF (.obj) &amp; PE32/PE32+ (.exe/.dll) reader and writer (docs/plans/lib/binfmt.md, M4). | [lib/binfmt/binfmt\_pe.sml](../../../../lib/binfmt/binfmt_pe.sml) |

Complete Windows COFF (`.obj`) and PE32/PE32+ (`.exe`/`.dll`) reader,
writer, RFC 1071 image checksum, and RVA/offset mapper
(docs/plans/lib/binfmt.md, M4).

## Contents

[Types](#types) &middot;
[Well-Known Section Characteristics](#well-known-section-characteristics) &middot;
[Detection, Parsing &amp; Utilities](#detection-parsing--utilities) &middot;
[Writing Linkable COFF \`.obj\` and PE32+ \`.exe\`](#writing-linkable-coff-obj-and-pe32-exe) &middot;
[What a Linker Reads of an Object](#what-a-linker-reads-of-an-object) &middot;
[Relocatable Objects by Index (compilers)](#relocatable-objects-by-index-compilers) &middot;
[Encoding PE32+ Records (linkers)](#encoding-pe32-records-linkers)

## Interface

<pre>
signature BINFMT_PE =
sig
  datatype <a href="#type-pe_kind">pe_kind</a> = <a href="#con-coffobject">CoffObject</a> | <a href="#con-pe32">Pe32</a> | <a href="#con-pe32plus">Pe32Plus</a>
  type <a href="#type-coff_header">coff_header</a> = {
    <a href="#fld-coff_header.kind">kind</a> : pe_kind,
    <a href="#fld-coff_header.machine">machine</a> : int,
    <a href="#fld-coff_header.arch">arch</a> : BinfmtArch.arch,
    <a href="#fld-coff_header.numberofsections">numberOfSections</a> : int,
    <a href="#fld-coff_header.timestamp">timestamp</a> : Word32.word,
    <a href="#fld-coff_header.pointertosymboltable">pointerToSymbolTable</a> : int,
    <a href="#fld-coff_header.numberofsymbols">numberOfSymbols</a> : int,
    <a href="#fld-coff_header.sizeofoptionalheader">sizeOfOptionalHeader</a> : int,
    <a href="#fld-coff_header.characteristics">characteristics</a> : int
  }
  type <a href="#type-optional_header">optional_header</a> = {
    <a href="#fld-optional_header.ispe32plus">isPe32Plus</a> : bool,
    <a href="#fld-optional_header.entrypointrva">entryPointRva</a> : Word32.word,
    <a href="#fld-optional_header.imagebase">imageBase</a> : IntInf.int,
    <a href="#fld-optional_header.sectionalignment">sectionAlignment</a> : int,
    <a href="#fld-optional_header.filealignment">fileAlignment</a> : int,
    <a href="#fld-optional_header.sizeofimage">sizeOfImage</a> : int,
    <a href="#fld-optional_header.sizeofheaders">sizeOfHeaders</a> : int,
    <a href="#fld-optional_header.checksum">checksum</a> : Word32.word,
    <a href="#fld-optional_header.subsystem">subsystem</a> : int,
    <a href="#fld-optional_header.dllcharacteristics">dllCharacteristics</a> : int,
    <a href="#fld-optional_header.datadirectories">dataDirectories</a> : (Word32.word * Word32.word) vector
  }
  type <a href="#type-section">section</a> = {
    <a href="#fld-section.index">index</a> : int,
    <a href="#fld-section.name">name</a> : string,
    <a href="#fld-section.virtualsize">virtualSize</a> : int,
    <a href="#fld-section.virtualaddress">virtualAddress</a> : Word32.word,
    <a href="#fld-section.sizeofrawdata">sizeOfRawData</a> : int,
    <a href="#fld-section.pointertorawdata">pointerToRawData</a> : int,
    <a href="#fld-section.pointertorelocations">pointerToRelocations</a> : int,
    <a href="#fld-section.numberofrelocations">numberOfRelocations</a> : int,
    <a href="#fld-section.characteristics">characteristics</a> : Word32.word,
    <a href="#fld-section.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-symbol">symbol</a> = {
    <a href="#fld-symbol.index">index</a> : int,
    <a href="#fld-symbol.name">name</a> : string,
    <a href="#fld-symbol.value">value</a> : Word32.word,
    <a href="#fld-symbol.sectionnumber">sectionNumber</a> : int,
    <a href="#fld-symbol.symtype">symType</a> : int,
    <a href="#fld-symbol.storageclass">storageClass</a> : int,
    <a href="#fld-symbol.aux">aux</a> : Word8Vector.vector
  }
  type <a href="#type-relocation">relocation</a> = {
    <a href="#fld-relocation.sectionindex">sectionIndex</a> : int,
    <a href="#fld-relocation.virtualaddress">virtualAddress</a> : Word32.word,
    <a href="#fld-relocation.symbolindex">symbolIndex</a> : int,
    <a href="#fld-relocation.symbolname">symbolName</a> : string,
    <a href="#fld-relocation.rawtype">rawType</a> : int,
    <a href="#fld-relocation.kind">kind</a> : BinfmtArch.reloc_kind
  }
  type <a href="#type-import_entry">import_entry</a> = {
    <a href="#fld-import_entry.dllname">dllName</a> : string,
    <a href="#fld-import_entry.functions">functions</a> : string list
  }
  type <a href="#type-export_entry">export_entry</a> = {
    <a href="#fld-export_entry.ordinal">ordinal</a> : int,
    <a href="#fld-export_entry.name">name</a> : string option,
    <a href="#fld-export_entry.rva">rva</a> : Word32.word
  }
  type <a href="#type-base_reloc">base_reloc</a> = {
    <a href="#fld-base_reloc.rva">rva</a> : Word32.word,
    <a href="#fld-base_reloc.reloctype">relocType</a> : int
  }
  type <a href="#type-runtime_function">runtime_function</a> = {
    <a href="#fld-runtime_function.beginrva">beginRva</a> : Word32.word,
    <a href="#fld-runtime_function.endrva">endRva</a> : Word32.word,
    <a href="#fld-runtime_function.unwindinforva">unwindInfoRva</a> : Word32.word
  }
  type <a href="#type-pdb_info">pdb_info</a> = {
    <a href="#fld-pdb_info.guid">guid</a> : Word8Vector.vector,
    <a href="#fld-pdb_info.age">age</a> : Word32.word,
    <a href="#fld-pdb_info.path">path</a> : string
  }
  type <a href="#type-pe">pe</a> = {
    <a href="#fld-pe.coff">coff</a> : coff_header,
    <a href="#fld-pe.optional">optional</a> : optional_header option,
    <a href="#fld-pe.sections">sections</a> : section list,
    <a href="#fld-pe.symbols">symbols</a> : symbol list,
    <a href="#fld-pe.relocations">relocations</a> : relocation list,
    <a href="#fld-pe.imports">imports</a> : import_entry list,
    <a href="#fld-pe.exports">exports</a> : export_entry list,
    <a href="#fld-pe.baserelocs">baseRelocs</a> : base_reloc list,
    <a href="#fld-pe.runtimefunctions">runtimeFunctions</a> : runtime_function list,
    <a href="#fld-pe.pdb">pdb</a> : pdb_info option
  }
  val <a href="#val-scncntcode">scnCntCode</a> : Word32.word
  val <a href="#val-scncntinitializeddata">scnCntInitializedData</a> : Word32.word
  val <a href="#val-scncntuninitializeddata">scnCntUninitializedData</a> : Word32.word
  val <a href="#val-scnmemexecute">scnMemExecute</a> : Word32.word
  val <a href="#val-scnmemread">scnMemRead</a> : Word32.word
  val <a href="#val-scnmemwrite">scnMemWrite</a> : Word32.word
  val <a href="#val-scnlnkcomdat">scnLnkComdat</a> : Word32.word
  val <a href="#val-scnlnkinfo">scnLnkInfo</a> : Word32.word
  val <a href="#val-scnlnkremove">scnLnkRemove</a> : Word32.word
  val <a href="#val-scnmemdiscardable">scnMemDiscardable</a> : Word32.word
  val <a href="#val-ispe">isPe</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-iscoff">isCoff</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-parse">parse</a> : BinfmtLimits.limits -&gt; Word8Vector.vector -&gt; pe
  val <a href="#val-rvatooffset">rvaToOffset</a> : pe * Word32.word -&gt; int option
  val <a href="#val-computepechecksum">computePeChecksum</a> : Word8Vector.vector -&gt; Word32.word
  val <a href="#val-relockindfromcoff">relocKindFromCoff</a> : BinfmtArch.arch * int -&gt; BinfmtArch.reloc_kind
  val <a href="#val-relockindtocoff">relocKindToCoff</a> : BinfmtArch.arch * BinfmtArch.reloc_kind -&gt; int
  type <a href="#type-coff_section_spec">coff_section_spec</a> = {
    <a href="#fld-coff_section_spec.name">name</a> : string,
    <a href="#fld-coff_section_spec.characteristics">characteristics</a> : Word32.word,
    <a href="#fld-coff_section_spec.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-coff_symbol_spec">coff_symbol_spec</a> = {
    <a href="#fld-coff_symbol_spec.name">name</a> : string,
    <a href="#fld-coff_symbol_spec.value">value</a> : Word32.word,
    <a href="#fld-coff_symbol_spec.sectionname">sectionName</a> : string option,
    <a href="#fld-coff_symbol_spec.isfunction">isFunction</a> : bool,
    <a href="#fld-coff_symbol_spec.isexternal">isExternal</a> : bool
  }
  type <a href="#type-coff_reloc_spec">coff_reloc_spec</a> = {
    <a href="#fld-coff_reloc_spec.sectionname">sectionName</a> : string,
    <a href="#fld-coff_reloc_spec.offset">offset</a> : Word32.word,
    <a href="#fld-coff_reloc_spec.symname">symName</a> : string,
    <a href="#fld-coff_reloc_spec.kind">kind</a> : BinfmtArch.reloc_kind
  }
  val <a href="#val-encodecoff">encodeCoff</a> : {
    <a href="#fld-encodecoff.arch">arch</a> : BinfmtArch.arch,
    <a href="#fld-encodecoff.sections">sections</a> : coff_section_spec list,
    <a href="#fld-encodecoff.symbols">symbols</a> : coff_symbol_spec list,
    <a href="#fld-encodecoff.relocations">relocations</a> : coff_reloc_spec list
  } -&gt; Word8Vector.vector
  val <a href="#val-encodepe64">encodePe64</a> : {
    <a href="#fld-encodepe64.arch">arch</a> : BinfmtArch.arch,
    <a href="#fld-encodepe64.imagebase">imageBase</a> : IntInf.int,
    <a href="#fld-encodepe64.entryoffset">entryOffset</a> : Word32.word,
    <a href="#fld-encodepe64.subsystem">subsystem</a> : int,
    <a href="#fld-encodepe64.code">code</a> : Word8Vector.vector,
    <a href="#fld-encodepe64.rdata">rdata</a> : Word8Vector.vector,
    <a href="#fld-encodepe64.data">data</a> : Word8Vector.vector
  } -&gt; Word8Vector.vector
  val <a href="#val-sectionalign">sectionAlign</a> : Word32.word -&gt; int
  datatype <a href="#type-selection">selection</a> = <a href="#con-noduplicates">NoDuplicates</a> | <a href="#con-any">Any</a> | <a href="#con-samesize">SameSize</a> | <a href="#con-exactmatch">ExactMatch</a> | <a href="#con-associative">Associative</a> of int | <a href="#con-largest">Largest</a>
  val <a href="#val-comdat">comdat</a> : symbol -&gt; selection option
  val <a href="#val-weakdefault">weakDefault</a> : symbol -&gt; int option
  datatype <a href="#type-contents">contents</a> = <a href="#con-bytes">Bytes</a> of Word8Vector.vector | <a href="#con-nobits">NoBits</a> of int
  type <a href="#type-object_section">object_section</a> = {<a href="#fld-object_section.name">name</a> : string, <a href="#fld-object_section.characteristics">characteristics</a> : Word32.word, <a href="#fld-object_section.align">align</a> : int, <a href="#fld-object_section.contents">contents</a> : contents}
  datatype <a href="#type-sym_place">sym_place</a> = <a href="#con-undefined">Undefined</a> | <a href="#con-absolute">Absolute</a> | <a href="#con-insection">InSection</a> of int
  type <a href="#type-object_symbol">object_symbol</a> = {<a href="#fld-object_symbol.name">name</a> : string, <a href="#fld-object_symbol.place">place</a> : sym_place, <a href="#fld-object_symbol.value">value</a> : int, <a href="#fld-object_symbol.function">function</a> : bool, <a href="#fld-object_symbol.external">external</a> : bool}
  datatype <a href="#type-reloc_target">reloc_target</a> = <a href="#con-tosymbol">ToSymbol</a> of int | <a href="#con-tosection">ToSection</a> of int
  type <a href="#type-object_reloc">object_reloc</a> = {<a href="#fld-object_reloc.offset">offset</a> : int, <a href="#fld-object_reloc.rawtype">rawType</a> : int, <a href="#fld-object_reloc.target">target</a> : reloc_target, <a href="#fld-object_reloc.addend">addend</a> : IntInf.int}
  val <a href="#val-encodeobject">encodeObject</a> : {
    <a href="#fld-encodeobject.arch">arch</a> : BinfmtArch.arch,
    <a href="#fld-encodeobject.file">file</a> : string,
    <a href="#fld-encodeobject.sections">sections</a> : object_section list,
    <a href="#fld-encodeobject.symbols">symbols</a> : object_symbol list,
    <a href="#fld-encodeobject.relocations">relocations</a> : (int * object_reloc list) list
  } -&gt; Word8Vector.vector
  type <a href="#type-image_section">image_section</a> = {
    <a href="#fld-image_section.name">name</a> : string,
    <a href="#fld-image_section.virtualsize">virtualSize</a> : int,
    <a href="#fld-image_section.rva">rva</a> : int,
    <a href="#fld-image_section.rawsize">rawSize</a> : int,
    <a href="#fld-image_section.rawoffset">rawOffset</a> : int,
    <a href="#fld-image_section.characteristics">characteristics</a> : Word32.word
  }
  type <a href="#type-image">image</a> = {
    <a href="#fld-image.arch">arch</a> : BinfmtArch.arch,
    <a href="#fld-image.characteristics">characteristics</a> : int,
    <a href="#fld-image.dllcharacteristics">dllCharacteristics</a> : int,
    <a href="#fld-image.imagebase">imageBase</a> : IntInf.int,
    <a href="#fld-image.entryrva">entryRva</a> : int,
    <a href="#fld-image.subsystem">subsystem</a> : int,
    <a href="#fld-image.stack">stack</a> : int * int,
    <a href="#fld-image.heap">heap</a> : int * int,
    <a href="#fld-image.directories">directories</a> : (int * int * int) list,
    <a href="#fld-image.symbols">symbols</a> : int * int,
    <a href="#fld-image.sections">sections</a> : image_section list
  }
  val <a href="#val-imageheaderssize">imageHeadersSize</a> : int -&gt; int
  val <a href="#val-filealignment">fileAlignment</a> : int
  val <a href="#val-sectionalignment">sectionAlignment</a> : int
  val <a href="#val-encodeimageheaders">encodeImageHeaders</a> : image -&gt; Word8Vector.vector
  datatype <a href="#type-symbol_name">symbol_name</a> = <a href="#con-short">Short</a> of string | <a href="#con-long">Long</a> of int
  val <a href="#val-encodesymbol">encodeSymbol</a> : {<a href="#fld-encodesymbol.name">name</a> : symbol_name, <a href="#fld-encodesymbol.value">value</a> : Word32.word, <a href="#fld-encodesymbol.section">section</a> : int, <a href="#fld-encodesymbol.function">function</a> : bool, <a href="#fld-encodesymbol.storageclass">storageClass</a> : int} -&gt; Word8Vector.vector
  val <a href="#val-encodebaserelocations">encodeBaseRelocations</a> : int list -&gt; Word8Vector.vector
  datatype <a href="#type-unwind_op">unwind_op</a> = <a href="#con-push">Push</a> of int | <a href="#con-allocate">Allocate</a> of int | <a href="#con-savexmm">SaveXmm</a> of int * int
  val <a href="#val-encodeunwindinfo">encodeUnwindInfo</a> : unwind_op list -&gt; Word8Vector.vector
end
</pre>

## Types

### <a name="type-pe_kind"></a>`pe_kind`

```sml
datatype pe_kind = CoffObject | Pe32 | Pe32Plus
```

Windows PE/COFF container variant ([`CoffObject`](#con-coffobject), [`Pe32`](#con-pe32), or [`Pe32Plus`](#con-pe32plus)).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-coffobject"></a>`CoffObject` |  |  |
| <a name="con-pe32"></a>`Pe32` |  |  |
| <a name="con-pe32plus"></a>`Pe32Plus` |  |  |

### <a name="type-coff_header"></a>`coff_header`

```sml
type coff_header = {
  kind : pe_kind,
  machine : int,
  arch : BinfmtArch.arch,
  numberOfSections : int,
  timestamp : Word32.word,
  pointerToSymbolTable : int,
  numberOfSymbols : int,
  sizeOfOptionalHeader : int,
  characteristics : int
}
```

Parsed COFF file header (`IMAGE_FILE_HEADER`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coff_header.kind"></a>`kind` | `pe_kind` |  |
| <a name="fld-coff_header.machine"></a>`machine` | `int` |  |
| <a name="fld-coff_header.arch"></a>`arch` | `BinfmtArch.arch` |  |
| <a name="fld-coff_header.numberofsections"></a>`numberOfSections` | `int` |  |
| <a name="fld-coff_header.timestamp"></a>`timestamp` | `Word32.word` |  |
| <a name="fld-coff_header.pointertosymboltable"></a>`pointerToSymbolTable` | `int` |  |
| <a name="fld-coff_header.numberofsymbols"></a>`numberOfSymbols` | `int` |  |
| <a name="fld-coff_header.sizeofoptionalheader"></a>`sizeOfOptionalHeader` | `int` |  |
| <a name="fld-coff_header.characteristics"></a>`characteristics` | `int` |  |

### <a name="type-optional_header"></a>`optional_header`

```sml
type optional_header = {
  isPe32Plus : bool,
  entryPointRva : Word32.word,
  imageBase : IntInf.int,
  sectionAlignment : int,
  fileAlignment : int,
  sizeOfImage : int,
  sizeOfHeaders : int,
  checksum : Word32.word,
  subsystem : int,
  dllCharacteristics : int,
  dataDirectories : (Word32.word * Word32.word) vector
}
```

Parsed PE Optional Header (`IMAGE_OPTIONAL_HEADER32` / `IMAGE_OPTIONAL_HEADER64`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-optional_header.ispe32plus"></a>`isPe32Plus` | `bool` |  |
| <a name="fld-optional_header.entrypointrva"></a>`entryPointRva` | `Word32.word` |  |
| <a name="fld-optional_header.imagebase"></a>`imageBase` | `IntInf.int` |  |
| <a name="fld-optional_header.sectionalignment"></a>`sectionAlignment` | `int` |  |
| <a name="fld-optional_header.filealignment"></a>`fileAlignment` | `int` |  |
| <a name="fld-optional_header.sizeofimage"></a>`sizeOfImage` | `int` |  |
| <a name="fld-optional_header.sizeofheaders"></a>`sizeOfHeaders` | `int` |  |
| <a name="fld-optional_header.checksum"></a>`checksum` | `Word32.word` |  |
| <a name="fld-optional_header.subsystem"></a>`subsystem` | `int` |  |
| <a name="fld-optional_header.dllcharacteristics"></a>`dllCharacteristics` | `int` |  |
| <a name="fld-optional_header.datadirectories"></a>`dataDirectories` | `(Word32.word * Word32.word) vector` | 16 `(rva, size)` pairs |

### <a name="type-section"></a>`section`

```sml
type section = {
  index : int,
  name : string,
  virtualSize : int,
  virtualAddress : Word32.word,
  sizeOfRawData : int,
  pointerToRawData : int,
  pointerToRelocations : int,
  numberOfRelocations : int,
  characteristics : Word32.word,
  data : Word8Vector.vector
}
```

Parsed COFF / PE section header and payload bytes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-section.index"></a>`index` | `int` | 1-based COFF section index. |
| <a name="fld-section.name"></a>`name` | `string` |  |
| <a name="fld-section.virtualsize"></a>`virtualSize` | `int` |  |
| <a name="fld-section.virtualaddress"></a>`virtualAddress` | `Word32.word` |  |
| <a name="fld-section.sizeofrawdata"></a>`sizeOfRawData` | `int` |  |
| <a name="fld-section.pointertorawdata"></a>`pointerToRawData` | `int` |  |
| <a name="fld-section.pointertorelocations"></a>`pointerToRelocations` | `int` |  |
| <a name="fld-section.numberofrelocations"></a>`numberOfRelocations` | `int` |  |
| <a name="fld-section.characteristics"></a>`characteristics` | `Word32.word` |  |
| <a name="fld-section.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-symbol"></a>`symbol`

```sml
type symbol = {
  index : int,
  name : string,
  value : Word32.word,
  sectionNumber : int,
  symType : int,
  storageClass : int,
  aux : Word8Vector.vector
}
```

Parsed COFF symbol (`IMAGE_SYMBOL`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symbol.index"></a>`index` | `int` |  |
| <a name="fld-symbol.name"></a>`name` | `string` |  |
| <a name="fld-symbol.value"></a>`value` | `Word32.word` |  |
| <a name="fld-symbol.sectionnumber"></a>`sectionNumber` | `int` | `0` \= undefined, `~1` \= absolute, `~2` \= debug, `>= 1` \= 1-based section. |
| <a name="fld-symbol.symtype"></a>`symType` | `int` |  |
| <a name="fld-symbol.storageclass"></a>`storageClass` | `int` | `2` \= `IMAGE_SYM_CLASS_EXTERNAL`, `3` \= `IMAGE_SYM_CLASS_STATIC`, `105` \= `IMAGE_SYM_CLASS_WEAK_EXTERNAL`. |
| <a name="fld-symbol.aux"></a>`aux` | `Word8Vector.vector` | Its auxiliary records, 18 bytes each; `#index` counts them as the file does. |

### <a name="type-relocation"></a>`relocation`

```sml
type relocation = {
  sectionIndex : int,
  virtualAddress : Word32.word,
  symbolIndex : int,
  symbolName : string,
  rawType : int,
  kind : BinfmtArch.reloc_kind
}
```

Parsed COFF relocation (`IMAGE_RELOCATION`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relocation.sectionindex"></a>`sectionIndex` | `int` |  |
| <a name="fld-relocation.virtualaddress"></a>`virtualAddress` | `Word32.word` |  |
| <a name="fld-relocation.symbolindex"></a>`symbolIndex` | `int` |  |
| <a name="fld-relocation.symbolname"></a>`symbolName` | `string` |  |
| <a name="fld-relocation.rawtype"></a>`rawType` | `int` |  |
| <a name="fld-relocation.kind"></a>`kind` | `BinfmtArch.reloc_kind` |  |

### <a name="type-import_entry"></a>`import_entry`

```sml
type import_entry = {
  dllName : string,
  functions : string list
}
```

Parsed PE Import Directory entry (one DLL and its imported symbols/ordinals).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-import_entry.dllname"></a>`dllName` | `string` |  |
| <a name="fld-import_entry.functions"></a>`functions` | `string list` |  |

### <a name="type-export_entry"></a>`export_entry`

```sml
type export_entry = {
  ordinal : int,
  name : string option,
  rva : Word32.word
}
```

Parsed PE Export Directory symbol entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-export_entry.ordinal"></a>`ordinal` | `int` |  |
| <a name="fld-export_entry.name"></a>`name` | `string option` |  |
| <a name="fld-export_entry.rva"></a>`rva` | `Word32.word` |  |

### <a name="type-base_reloc"></a>`base_reloc`

```sml
type base_reloc = {
  rva : Word32.word,
  relocType : int
}
```

Parsed PE Base Relocation (`.reloc`) entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-base_reloc.rva"></a>`rva` | `Word32.word` |  |
| <a name="fld-base_reloc.reloctype"></a>`relocType` | `int` |  |

### <a name="type-runtime_function"></a>`runtime_function`

```sml
type runtime_function = {
  beginRva : Word32.word,
  endRva : Word32.word,
  unwindInfoRva : Word32.word
}
```

Parsed x64 `.pdata` `RUNTIME_FUNCTION` unwind entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-runtime_function.beginrva"></a>`beginRva` | `Word32.word` |  |
| <a name="fld-runtime_function.endrva"></a>`endRva` | `Word32.word` |  |
| <a name="fld-runtime_function.unwindinforva"></a>`unwindInfoRva` | `Word32.word` |  |

### <a name="type-pdb_info"></a>`pdb_info`

```sml
type pdb_info = {
  guid : Word8Vector.vector,
  age : Word32.word,
  path : string
}
```

Parsed PE CodeView PDB70 debug directory entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pdb_info.guid"></a>`guid` | `Word8Vector.vector` |  |
| <a name="fld-pdb_info.age"></a>`age` | `Word32.word` |  |
| <a name="fld-pdb_info.path"></a>`path` | `string` |  |

### <a name="type-pe"></a>`pe`

```sml
type pe = {
  coff : coff_header,
  optional : optional_header option,
  sections : section list,
  symbols : symbol list,
  relocations : relocation list,
  imports : import_entry list,
  exports : export_entry list,
  baseRelocs : base_reloc list,
  runtimeFunctions : runtime_function list,
  pdb : pdb_info option
}
```

Complete decoded COFF object or PE32/PE32+ image.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pe.coff"></a>`coff` | `coff_header` |  |
| <a name="fld-pe.optional"></a>`optional` | `optional_header option` |  |
| <a name="fld-pe.sections"></a>`sections` | `section list` |  |
| <a name="fld-pe.symbols"></a>`symbols` | `symbol list` |  |
| <a name="fld-pe.relocations"></a>`relocations` | `relocation list` |  |
| <a name="fld-pe.imports"></a>`imports` | `import_entry list` |  |
| <a name="fld-pe.exports"></a>`exports` | `export_entry list` |  |
| <a name="fld-pe.baserelocs"></a>`baseRelocs` | `base_reloc list` |  |
| <a name="fld-pe.runtimefunctions"></a>`runtimeFunctions` | `runtime_function list` |  |
| <a name="fld-pe.pdb"></a>`pdb` | `pdb_info option` |  |

## Well-Known Section Characteristics

### <a name="val-scncntcode"></a>`scnCntCode`

```sml
val scnCntCode : Word32.word
```

`IMAGE_SCN_CNT_CODE` executable code section flag (`0x20`).

### <a name="val-scncntinitializeddata"></a>`scnCntInitializedData`

```sml
val scnCntInitializedData : Word32.word
```

`IMAGE_SCN_CNT_INITIALIZED_DATA` initialized data section flag (`0x40`).

### <a name="val-scncntuninitializeddata"></a>`scnCntUninitializedData`

```sml
val scnCntUninitializedData : Word32.word
```

`IMAGE_SCN_CNT_UNINITIALIZED_DATA` BSS section flag (`0x80`).

### <a name="val-scnmemexecute"></a>`scnMemExecute`

```sml
val scnMemExecute : Word32.word
```

`IMAGE_SCN_MEM_EXECUTE` executable memory section flag (`0x20000000`).

### <a name="val-scnmemread"></a>`scnMemRead`

```sml
val scnMemRead : Word32.word
```

`IMAGE_SCN_MEM_READ` readable memory section flag (`0x40000000`).

### <a name="val-scnmemwrite"></a>`scnMemWrite`

```sml
val scnMemWrite : Word32.word
```

`IMAGE_SCN_MEM_WRITE` writable memory section flag (`0x80000000`).

### <a name="val-scnlnkcomdat"></a>`scnLnkComdat`

```sml
val scnLnkComdat : Word32.word
```

`IMAGE_SCN_LNK_COMDAT`, a section of which a link keeps one (`0x1000`).

### <a name="val-scnlnkinfo"></a>`scnLnkInfo`

```sml
val scnLnkInfo : Word32.word
```

`IMAGE_SCN_LNK_INFO`, a section for the linker, such as `.drectve` (`0x200`).

### <a name="val-scnlnkremove"></a>`scnLnkRemove`

```sml
val scnLnkRemove : Word32.word
```

`IMAGE_SCN_LNK_REMOVE`, a section no image has (`0x800`).

### <a name="val-scnmemdiscardable"></a>`scnMemDiscardable`

```sml
val scnMemDiscardable : Word32.word
```

`IMAGE_SCN_MEM_DISCARDABLE`, a section needed at load alone (`0x2000000`).

## Detection, Parsing &amp; Utilities

### <a name="val-ispe"></a>`isPe`

```sml
val isPe : Word8Vector.vector -> bool
```

`isPe bytes` returns `true` iff `bytes` is a DOS MZ + `PE\0\0` image.

### <a name="val-iscoff"></a>`isCoff`

```sml
val isCoff : Word8Vector.vector -> bool
```

`isCoff bytes` returns `true` iff `bytes` looks like a raw COFF `.obj` file.

### <a name="val-parse"></a>`parse`

```sml
val parse : BinfmtLimits.limits -> Word8Vector.vector -> pe
```

`parse limits bytes` parses either a PE32/PE32+ image or a COFF `.obj` file.

### <a name="val-rvatooffset"></a>`rvaToOffset`

```sml
val rvaToOffset : pe * Word32.word -> int option
```

`rvaToOffset (pe, rva)` converts a PE Relative Virtual Address to a file offset.

### <a name="val-computepechecksum"></a>`computePeChecksum`

```sml
val computePeChecksum : Word8Vector.vector -> Word32.word
```

`computePeChecksum bytes` computes the standard Windows RFC 1071 folded PE image checksum.

### <a name="val-relockindfromcoff"></a>`relocKindFromCoff`

```sml
val relocKindFromCoff : BinfmtArch.arch * int -> BinfmtArch.reloc_kind
```

`relocKindFromCoff (arch, raw)` maps a COFF relocation type code to [`BinfmtArch.reloc_kind`](../sig/BINFMT_ARCH.md#type-reloc_kind).

### <a name="val-relockindtocoff"></a>`relocKindToCoff`

```sml
val relocKindToCoff : BinfmtArch.arch * BinfmtArch.reloc_kind -> int
```

`relocKindToCoff (arch, kind)` maps a neutral [`BinfmtArch.reloc_kind`](../sig/BINFMT_ARCH.md#type-reloc_kind) to its COFF relocation code.

## Writing Linkable COFF \`.obj\` and PE32+ \`.exe\`

### <a name="type-coff_section_spec"></a>`coff_section_spec`

```sml
type coff_section_spec = {
  name : string,
  characteristics : Word32.word,
  data : Word8Vector.vector
}
```

Section specification for [`encodeCoff`](#val-encodecoff).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coff_section_spec.name"></a>`name` | `string` |  |
| <a name="fld-coff_section_spec.characteristics"></a>`characteristics` | `Word32.word` |  |
| <a name="fld-coff_section_spec.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-coff_symbol_spec"></a>`coff_symbol_spec`

```sml
type coff_symbol_spec = {
  name : string,
  value : Word32.word,
  sectionName : string option,
  isFunction : bool,
  isExternal : bool
}
```

Symbol specification for [`encodeCoff`](#val-encodecoff).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coff_symbol_spec.name"></a>`name` | `string` |  |
| <a name="fld-coff_symbol_spec.value"></a>`value` | `Word32.word` |  |
| <a name="fld-coff_symbol_spec.sectionname"></a>`sectionName` | `string option` | `NONE` \= undefined external |
| <a name="fld-coff_symbol_spec.isfunction"></a>`isFunction` | `bool` |  |
| <a name="fld-coff_symbol_spec.isexternal"></a>`isExternal` | `bool` |  |

### <a name="type-coff_reloc_spec"></a>`coff_reloc_spec`

```sml
type coff_reloc_spec = {
  sectionName : string,
  offset : Word32.word,
  symName : string,
  kind : BinfmtArch.reloc_kind
}
```

Relocation specification for [`encodeCoff`](#val-encodecoff).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-coff_reloc_spec.sectionname"></a>`sectionName` | `string` |  |
| <a name="fld-coff_reloc_spec.offset"></a>`offset` | `Word32.word` |  |
| <a name="fld-coff_reloc_spec.symname"></a>`symName` | `string` |  |
| <a name="fld-coff_reloc_spec.kind"></a>`kind` | `BinfmtArch.reloc_kind` |  |

### <a name="val-encodecoff"></a>`encodeCoff`

```sml
val encodeCoff : {
  arch : BinfmtArch.arch,
  sections : coff_section_spec list,
  symbols : coff_symbol_spec list,
  relocations : coff_reloc_spec list
} -> Word8Vector.vector
```

`encodeCoff spec` emits a linkable Windows COFF `.obj` file (accepted directly by `x86_64-w64-mingw32-gcc` and `llvm-readobj`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodecoff.arch"></a>`arch` | `BinfmtArch.arch` |  |
| <a name="fld-encodecoff.sections"></a>`sections` | `coff_section_spec list` |  |
| <a name="fld-encodecoff.symbols"></a>`symbols` | `coff_symbol_spec list` |  |
| <a name="fld-encodecoff.relocations"></a>`relocations` | `coff_reloc_spec list` |  |

### <a name="val-encodepe64"></a>`encodePe64`

```sml
val encodePe64 : {
  arch : BinfmtArch.arch,
  imageBase : IntInf.int,
  entryOffset : Word32.word,
  subsystem : int,
  code : Word8Vector.vector,
  rdata : Word8Vector.vector,
  data : Word8Vector.vector
} -> Word8Vector.vector
```

`encodePe64 spec` emits a valid Windows PE32+ (`.exe`) image with DOS MZ stub, Optional Header, section alignment, and computed PE checksum.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodepe64.arch"></a>`arch` | `BinfmtArch.arch` |  |
| <a name="fld-encodepe64.imagebase"></a>`imageBase` | `IntInf.int` |  |
| <a name="fld-encodepe64.entryoffset"></a>`entryOffset` | `Word32.word` |  |
| <a name="fld-encodepe64.subsystem"></a>`subsystem` | `int` |  |
| <a name="fld-encodepe64.code"></a>`code` | `Word8Vector.vector` |  |
| <a name="fld-encodepe64.rdata"></a>`rdata` | `Word8Vector.vector` |  |
| <a name="fld-encodepe64.data"></a>`data` | `Word8Vector.vector` |  |

## What a Linker Reads of an Object

### <a name="val-sectionalign"></a>`sectionAlign`

```sml
val sectionAlign : Word32.word -> int
```

`sectionAlign flags` returns the alignment the characteristics `flags` of an object's section ask for, 16 where they ask for none.

**Example** `BinfmtPe.sectionAlign 0wx00700000 = 64`

### <a name="type-selection"></a>`selection`

```sml
datatype selection = NoDuplicates | Any | SameSize | ExactMatch | Associative of int | Largest
```

How a linker picks among the COMDAT sections of one name (`IMAGE_COMDAT_SELECT_*`): the first, or [`Associative`](#con-associative) with the section of that index.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-noduplicates"></a>`NoDuplicates` |  |  |
| <a name="con-any"></a>`Any` |  |  |
| <a name="con-samesize"></a>`SameSize` |  |  |
| <a name="con-exactmatch"></a>`ExactMatch` |  |  |
| <a name="con-associative"></a>`Associative` | `int` |  |
| <a name="con-largest"></a>`Largest` |  |  |

### <a name="val-comdat"></a>`comdat`

```sml
val comdat : symbol -> selection option
```

`comdat sym` returns the selection of the COMDAT section whose own symbol (static, value 0, with an auxiliary record) is `sym`.

### <a name="val-weakdefault"></a>`weakDefault`

```sml
val weakDefault : symbol -> int option
```

`weakDefault sym` returns the index of the symbol that stands in for the weak external `sym` where nothing else defines it.

## Relocatable Objects by Index (compilers)

### <a name="type-contents"></a>`contents`

```sml
datatype contents = Bytes of Word8Vector.vector | NoBits of int
```

A section's bytes for [`encodeObject`](#val-encodeobject): given, or uninitialized data of a size.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bytes"></a>`Bytes` | `Word8Vector.vector` |  |
| <a name="con-nobits"></a>`NoBits` | `int` |  |

### <a name="type-object_section"></a>`object_section`

```sml
type object_section = {name : string, characteristics : Word32.word, align : int, contents : contents}
```

Section specification for [`encodeObject`](#val-encodeobject): `align` is a power of two up to 8192, which its characteristics are given.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-object_section.name"></a>`name` | `string` |  |
| <a name="fld-object_section.characteristics"></a>`characteristics` | `Word32.word` |  |
| <a name="fld-object_section.align"></a>`align` | `int` |  |
| <a name="fld-object_section.contents"></a>`contents` | `contents` |  |

### <a name="type-sym_place"></a>`sym_place`

```sml
datatype sym_place = Undefined | Absolute | InSection of int
```

Where a symbol of [`encodeObject`](#val-encodeobject) is defined: in a section by its index in the list given, or nowhere (`IMAGE_SYM_UNDEFINED`), or a number.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-undefined"></a>`Undefined` |  |  |
| <a name="con-absolute"></a>`Absolute` |  |  |
| <a name="con-insection"></a>`InSection` | `int` |  |

### <a name="type-object_symbol"></a>`object_symbol`

```sml
type object_symbol = {name : string, place : sym_place, value : int, function : bool, external : bool}
```

Symbol specification for [`encodeObject`](#val-encodeobject).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-object_symbol.name"></a>`name` | `string` |  |
| <a name="fld-object_symbol.place"></a>`place` | `sym_place` |  |
| <a name="fld-object_symbol.value"></a>`value` | `int` |  |
| <a name="fld-object_symbol.function"></a>`function` | `bool` |  |
| <a name="fld-object_symbol.external"></a>`external` | `bool` |  |

### <a name="type-reloc_target"></a>`reloc_target`

```sml
datatype reloc_target = ToSymbol of int | ToSection of int
```

What a relocation of [`encodeObject`](#val-encodeobject) names: a symbol by its index in the list given, or a section's own symbol by the section's index.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tosymbol"></a>`ToSymbol` | `int` |  |
| <a name="con-tosection"></a>`ToSection` | `int` |  |

### <a name="type-object_reloc"></a>`object_reloc`

```sml
type object_reloc = {offset : int, rawType : int, target : reloc_target, addend : IntInf.int}
```

Relocation specification for [`encodeObject`](#val-encodeobject): `rawType` is the machine's `IMAGE_REL_*` number.

The addend is written over the field, of eight bytes for
`IMAGE_REL_AMD64_ADDR64`, two for `IMAGE_REL_AMD64_SECTION` and four for
the others; one that the field does not hold, signed or not, is refused
(`RelocationOverflow`), and one from 2^31 on where the field is a
distance, `IMAGE_REL_AMD64_REL32` to `REL32_5`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-object_reloc.offset"></a>`offset` | `int` |  |
| <a name="fld-object_reloc.rawtype"></a>`rawType` | `int` |  |
| <a name="fld-object_reloc.target"></a>`target` | `reloc_target` |  |
| <a name="fld-object_reloc.addend"></a>`addend` | `IntInf.int` |  |

### <a name="val-encodeobject"></a>`encodeObject`

```sml
val encodeObject : {
  arch : BinfmtArch.arch,
  file : string,
  sections : object_section list,
  symbols : object_symbol list,
  relocations : (int * object_reloc list) list
} -> Word8Vector.vector
```

`encodeObject {arch, file, sections, symbols, relocations}` builds a COFF object whose symbols and relocations name each other by index.

It takes time linear in the object's size. Its symbol table is the
source `file`'s name (none where it is empty), a symbol for each section
with its auxiliary record, then `symbols` in the order given; a section of more than
65,534 relocations has their count as COFF has it
(`IMAGE_SCN_LNK_NRELOC_OVFL`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeobject.arch"></a>`arch` | `BinfmtArch.arch` |  |
| <a name="fld-encodeobject.file"></a>`file` | `string` |  |
| <a name="fld-encodeobject.sections"></a>`sections` | `object_section list` |  |
| <a name="fld-encodeobject.symbols"></a>`symbols` | `object_symbol list` |  |
| <a name="fld-encodeobject.relocations"></a>`relocations` | `(int * object_reloc list) list` |  |

## Encoding PE32+ Records (linkers)

### <a name="type-image_section"></a>`image_section`

```sml
type image_section = {
  name : string,
  virtualSize : int,
  rva : int,
  rawSize : int,
  rawOffset : int,
  characteristics : Word32.word
}
```

A section header as written: `name` has at most eight characters (`/N`, an offset in the string table, for a longer one).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-image_section.name"></a>`name` | `string` |  |
| <a name="fld-image_section.virtualsize"></a>`virtualSize` | `int` |  |
| <a name="fld-image_section.rva"></a>`rva` | `int` |  |
| <a name="fld-image_section.rawsize"></a>`rawSize` | `int` |  |
| <a name="fld-image_section.rawoffset"></a>`rawOffset` | `int` |  |
| <a name="fld-image_section.characteristics"></a>`characteristics` | `Word32.word` |  |

### <a name="type-image"></a>`image`

```sml
type image = {
  arch : BinfmtArch.arch,
  characteristics : int,
  dllCharacteristics : int,
  imageBase : IntInf.int,
  entryRva : int,
  subsystem : int,
  stack : int * int,
  heap : int * int,
  directories : (int * int * int) list,
  symbols : int * int,
  sections : image_section list
}
```

What [`encodeImageHeaders`](#val-encodeimageheaders) writes of an image.

`characteristics` and `dllCharacteristics` are the file header's and
the optional header's flags; a stack or heap of
`(reserve, commit)` bytes; `directories` the data directories there
are, each its number, its address and its size; `symbols` where the file's
symbol table is and how many records it has, `(0, 0)` for none.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-image.arch"></a>`arch` | `BinfmtArch.arch` |  |
| <a name="fld-image.characteristics"></a>`characteristics` | `int` |  |
| <a name="fld-image.dllcharacteristics"></a>`dllCharacteristics` | `int` |  |
| <a name="fld-image.imagebase"></a>`imageBase` | `IntInf.int` |  |
| <a name="fld-image.entryrva"></a>`entryRva` | `int` |  |
| <a name="fld-image.subsystem"></a>`subsystem` | `int` |  |
| <a name="fld-image.stack"></a>`stack` | `int * int` |  |
| <a name="fld-image.heap"></a>`heap` | `int * int` |  |
| <a name="fld-image.directories"></a>`directories` | `(int * int * int) list` |  |
| <a name="fld-image.symbols"></a>`symbols` | `int * int` |  |
| <a name="fld-image.sections"></a>`sections` | `image_section list` |  |

### <a name="val-imageheaderssize"></a>`imageHeadersSize`

```sml
val imageHeadersSize : int -> int
```

`imageHeadersSize n` returns the bytes of the headers of an image of `n` sections, in whole units of [`fileAlignment`](#val-filealignment).

### <a name="val-filealignment"></a>`fileAlignment`

```sml
val fileAlignment : int
```

[`fileAlignment`](#val-filealignment) is the unit of an image's file [`encodeImageHeaders`](#val-encodeimageheaders) writes, 512,

### <a name="val-sectionalignment"></a>`sectionAlignment`

```sml
val sectionAlignment : int
```

and [`sectionAlignment`](#val-sectionalignment) that of its memory, 4096.

### <a name="val-encodeimageheaders"></a>`encodeImageHeaders`

```sml
val encodeImageHeaders : image -> Word8Vector.vector
```

`encodeImageHeaders image` returns the DOS header and stub, the PE signature, the file header, the PE32+ optional header and the section headers of `image`.

The sections are in the order of their addresses, the first at the
first unit of memory after the headers. No time and no checksum is
written, so that the same image has the same bytes.

### <a name="type-symbol_name"></a>`symbol_name`

```sml
datatype symbol_name = Short of string | Long of int
```

A symbol's name as a record has it: itself, or its offset in the string table.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-short"></a>`Short` | `string` |  |
| <a name="con-long"></a>`Long` | `int` |  |

### <a name="val-encodesymbol"></a>`encodeSymbol`

```sml
val encodeSymbol : {name : symbol_name, value : Word32.word, section : int, function : bool, storageClass : int} -> Word8Vector.vector
```

`encodeSymbol {name, value, section, function, storageClass}` returns the 18-byte symbol record.

A name of more than eight characters is given by its offset in the
string table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodesymbol.name"></a>`name` | `symbol_name` |  |
| <a name="fld-encodesymbol.value"></a>`value` | `Word32.word` |  |
| <a name="fld-encodesymbol.section"></a>`section` | `int` |  |
| <a name="fld-encodesymbol.function"></a>`function` | `bool` |  |
| <a name="fld-encodesymbol.storageclass"></a>`storageClass` | `int` |  |

### <a name="val-encodebaserelocations"></a>`encodeBaseRelocations`

```sml
val encodeBaseRelocations : int list -> Word8Vector.vector
```

`encodeBaseRelocations rvas` returns the `.reloc` section of the 64-bit words at `rvas`, which rise.

### <a name="type-unwind_op"></a>`unwind_op`

```sml
datatype unwind_op = Push of int | Allocate of int | SaveXmm of int * int
```

One step of a prologue that an unwinder takes back (`UNWIND_CODE`), registers by their numbers.

`Push r` a register pushed; `Allocate n` room of `n` bytes made on the
stack; `SaveXmm (r, k)` the 128 bits of an xmm register kept `k` bytes
above the stack's pointer as it is after the prologue.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-push"></a>`Push` | `int` |  |
| <a name="con-allocate"></a>`Allocate` | `int` |  |
| <a name="con-savexmm"></a>`SaveXmm` | `int * int` |  |

### <a name="val-encodeunwindinfo"></a>`encodeUnwindInfo`

```sml
val encodeUnwindInfo : unwind_op list -> Word8Vector.vector
```

`encodeUnwindInfo ops` returns the `UNWIND_INFO` of code that runs, from its first byte, after the prologue `ops`, given in the order it was run.

So has code that is entered with its frame made: the size of its
own prologue is 0.

**Example** `BinfmtPe.encodeUnwindInfo [BinfmtPe.Push 3, BinfmtPe.Allocate 32] = Word8Vector.fromList [0w1, 0w0, 0w2, 0w0, 0w0, 0wx32, 0w0, 0wx30]`

## See also

[`BINFMT_ARCH`](../sig/BINFMT_ARCH.md), `BINFMT_OBJ`, [`BINFMT_AR`](../sig/BINFMT_AR.md)

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_pe\_sig.sml; do not edit.</sub>
