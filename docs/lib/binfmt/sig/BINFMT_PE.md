# signature BINFMT_PE

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; **BINFMT_PE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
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
[Writing Linkable COFF \`.obj\` and PE32+ \`.exe\`](#writing-linkable-coff-obj-and-pe32-exe)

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
    <a href="#fld-symbol.storageclass">storageClass</a> : int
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
  storageClass : int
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
| <a name="fld-symbol.storageclass"></a>`storageClass` | `int` | `2` \= `IMAGE_SYM_CLASS_EXTERNAL`, `3` \= `IMAGE_SYM_CLASS_STATIC`. |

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

## See also

[`BINFMT_ARCH`](../sig/BINFMT_ARCH.md), [`BINFMT_OBJ`](../sig/BINFMT_OBJ.md), [`BINFMT_AR`](../sig/BINFMT_AR.md)

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_pe\_sig.sml; do not edit.</sub>
