# signature BINFMT_MACHO

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; **BINFMT_MACHO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_macho\_sig.sml](../../../../lib/binfmt/binfmt_macho_sig.sml) |

## Synopsis

```sml
signature BINFMT_MACHO
structure BinfmtMacho :> BINFMT_MACHO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinfmtMacho`](../str/BinfmtMacho.md) | Complete Mach-O 32/64-bit (LE &amp; BE) and Universal Fat binary reader, writer, and ad-hoc SHA-256 CodeDirectory builder (docs/plans/lib/binfmt.md, M5). | [lib/binfmt/binfmt\_macho.sml](../../../../lib/binfmt/binfmt_macho.sml) |

Complete Mach-O 32/64-bit (little- and big-endian) and Universal Fat Binary
(`FAT_MAGIC` / `FAT_MAGIC_64`) reader, writer, and ad-hoc SHA-256 code
signature builder (docs/plans/lib/binfmt.md, M5).

## Contents

[Types](#types) &middot;
[Detection &amp; Parsing](#detection--parsing) &middot;
[Writing Mach-O 64-bit Objects, Fat Binaries &amp; Ad-Hoc Code Signatures](#writing-mach-o-64-bit-objects-fat-binaries--ad-hoc-code-signatures)

## Interface

<pre>
signature BINFMT_MACHO =
sig
  datatype <a href="#type-file_type">file_type</a> = <a href="#con-mhobject">MhObject</a> | <a href="#con-mhexecute">MhExecute</a> | <a href="#con-mhdylib">MhDylib</a> | <a href="#con-mhbundle">MhBundle</a> | <a href="#con-mhdsym">MhDsym</a> | <a href="#con-mhother">MhOther</a> of int
  type <a href="#type-header">header</a> = {
    <a href="#fld-header.width">width</a> : BinfmtArch.bit_width,
    <a href="#fld-header.endian">endian</a> : Binary.order,
    <a href="#fld-header.cputype">cpuType</a> : Word32.word,
    <a href="#fld-header.cpusubtype">cpuSubType</a> : Word32.word,
    <a href="#fld-header.arch">arch</a> : BinfmtArch.arch,
    <a href="#fld-header.filetype">fileType</a> : file_type,
    <a href="#fld-header.ncmds">ncmds</a> : int,
    <a href="#fld-header.sizeofcmds">sizeofcmds</a> : int,
    <a href="#fld-header.flags">flags</a> : Word32.word
  }
  type <a href="#type-relocation">relocation</a> = {
    <a href="#fld-relocation.address">address</a> : int,
    <a href="#fld-relocation.symbolnum">symbolNum</a> : int,
    <a href="#fld-relocation.symbolname">symbolName</a> : string,
    <a href="#fld-relocation.pcrel">pcRel</a> : bool,
    <a href="#fld-relocation.lengthlog2">lengthLog2</a> : int,
    <a href="#fld-relocation.isextern">isExtern</a> : bool,
    <a href="#fld-relocation.rawtype">rawType</a> : int,
    <a href="#fld-relocation.kind">kind</a> : BinfmtArch.reloc_kind
  }
  type <a href="#type-section">section</a> = {
    <a href="#fld-section.index">index</a> : int,
    <a href="#fld-section.sectname">sectName</a> : string,
    <a href="#fld-section.segname">segName</a> : string,
    <a href="#fld-section.addr">addr</a> : IntInf.int,
    <a href="#fld-section.size">size</a> : IntInf.int,
    <a href="#fld-section.offset">offset</a> : int,
    <a href="#fld-section.alignlog2">alignLog2</a> : int,
    <a href="#fld-section.flags">flags</a> : Word32.word,
    <a href="#fld-section.data">data</a> : Word8Vector.vector,
    <a href="#fld-section.relocations">relocations</a> : relocation list
  }
  type <a href="#type-segment">segment</a> = {
    <a href="#fld-segment.segname">segName</a> : string,
    <a href="#fld-segment.vmaddr">vmAddr</a> : IntInf.int,
    <a href="#fld-segment.vmsize">vmSize</a> : IntInf.int,
    <a href="#fld-segment.fileoff">fileOff</a> : IntInf.int,
    <a href="#fld-segment.filesize">fileSize</a> : IntInf.int,
    <a href="#fld-segment.maxprot">maxProt</a> : Word32.word,
    <a href="#fld-segment.initprot">initProt</a> : Word32.word,
    <a href="#fld-segment.flags">flags</a> : Word32.word,
    <a href="#fld-segment.sections">sections</a> : section list
  }
  type <a href="#type-symbol">symbol</a> = {
    <a href="#fld-symbol.index">index</a> : int,
    <a href="#fld-symbol.name">name</a> : string,
    <a href="#fld-symbol.ntype">nType</a> : int,
    <a href="#fld-symbol.isexternal">isExternal</a> : bool,
    <a href="#fld-symbol.isdefined">isDefined</a> : bool,
    <a href="#fld-symbol.nsect">nSect</a> : int,
    <a href="#fld-symbol.ndesc">nDesc</a> : int,
    <a href="#fld-symbol.value">value</a> : IntInf.int
  }
  type <a href="#type-fat_slice">fat_slice</a> = {
    <a href="#fld-fat_slice.cputype">cpuType</a> : Word32.word,
    <a href="#fld-fat_slice.cpusubtype">cpuSubType</a> : Word32.word,
    <a href="#fld-fat_slice.arch">arch</a> : BinfmtArch.arch,
    <a href="#fld-fat_slice.offset">offset</a> : IntInf.int,
    <a href="#fld-fat_slice.size">size</a> : IntInf.int,
    <a href="#fld-fat_slice.alignlog2">alignLog2</a> : int,
    <a href="#fld-fat_slice.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-macho">macho</a> = {
    <a href="#fld-macho.header">header</a> : header,
    <a href="#fld-macho.segments">segments</a> : segment list,
    <a href="#fld-macho.sections">sections</a> : section list,
    <a href="#fld-macho.symbols">symbols</a> : symbol list,
    <a href="#fld-macho.dylibs">dylibs</a> : string list,
    <a href="#fld-macho.rpaths">rpaths</a> : string list,
    <a href="#fld-macho.uuid">uuid</a> : Word8Vector.vector option,
    <a href="#fld-macho.entryoff">entryOff</a> : IntInf.int option,
    <a href="#fld-macho.functionstarts">functionStarts</a> : IntInf.int list,
    <a href="#fld-macho.hascodesignature">hasCodeSignature</a> : bool
  }
  val <a href="#val-ismacho">isMachO</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-isfat">isFat</a> : Word8Vector.vector -&gt; bool
  val <a href="#val-parse">parse</a> : BinfmtLimits.limits -&gt; Word8Vector.vector -&gt; macho
  val <a href="#val-parsefat">parseFat</a> : BinfmtLimits.limits -&gt; Word8Vector.vector -&gt; fat_slice list
  val <a href="#val-extractarch">extractArch</a> : BinfmtLimits.limits -&gt; BinfmtArch.arch * Word8Vector.vector -&gt; macho option
  type <a href="#type-obj_section_spec">obj_section_spec</a> = {
    <a href="#fld-obj_section_spec.sectname">sectName</a> : string,
    <a href="#fld-obj_section_spec.segname">segName</a> : string,
    <a href="#fld-obj_section_spec.alignlog2">alignLog2</a> : int,
    <a href="#fld-obj_section_spec.flags">flags</a> : Word32.word,
    <a href="#fld-obj_section_spec.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-obj_symbol_spec">obj_symbol_spec</a> = {
    <a href="#fld-obj_symbol_spec.name">name</a> : string,
    <a href="#fld-obj_symbol_spec.sectionindex">sectionIndex</a> : int,
    <a href="#fld-obj_symbol_spec.isexternal">isExternal</a> : bool,
    <a href="#fld-obj_symbol_spec.value">value</a> : IntInf.int
  }
  type <a href="#type-obj_reloc_spec">obj_reloc_spec</a> = {
    <a href="#fld-obj_reloc_spec.sectionindex">sectionIndex</a> : int,
    <a href="#fld-obj_reloc_spec.address">address</a> : int,
    <a href="#fld-obj_reloc_spec.symname">symName</a> : string,
    <a href="#fld-obj_reloc_spec.kind">kind</a> : BinfmtArch.reloc_kind
  }
  val <a href="#val-encodeobject64">encodeObject64</a> : {
    <a href="#fld-encodeobject64.arch">arch</a> : BinfmtArch.arch,
    <a href="#fld-encodeobject64.sections">sections</a> : obj_section_spec list,
    <a href="#fld-encodeobject64.symbols">symbols</a> : obj_symbol_spec list,
    <a href="#fld-encodeobject64.relocations">relocations</a> : obj_reloc_spec list
  } -&gt; Word8Vector.vector
  val <a href="#val-encodefat">encodeFat</a> : Word8Vector.vector list -&gt; Word8Vector.vector
  val <a href="#val-encodeadhoccodesignature">encodeAdhocCodeSignature</a> : {<a href="#fld-encodeadhoccodesignature.identifier">identifier</a> : string, <a href="#fld-encodeadhoccodesignature.imagebytes">imageBytes</a> : Word8Vector.vector} -&gt; Word8Vector.vector
end
</pre>

## Types

### <a name="type-file_type"></a>`file_type`

```sml
datatype file_type = MhObject | MhExecute | MhDylib | MhBundle | MhDsym | MhOther of int
```

Mach-O file type (`MH_OBJECT`, `MH_EXECUTE`, `MH_DYLIB`, etc.).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mhobject"></a>`MhObject` |  |  |
| <a name="con-mhexecute"></a>`MhExecute` |  |  |
| <a name="con-mhdylib"></a>`MhDylib` |  |  |
| <a name="con-mhbundle"></a>`MhBundle` |  |  |
| <a name="con-mhdsym"></a>`MhDsym` |  |  |
| <a name="con-mhother"></a>`MhOther` | `int` |  |

### <a name="type-header"></a>`header`

```sml
type header = {
  width : BinfmtArch.bit_width,
  endian : Binary.order,
  cpuType : Word32.word,
  cpuSubType : Word32.word,
  arch : BinfmtArch.arch,
  fileType : file_type,
  ncmds : int,
  sizeofcmds : int,
  flags : Word32.word
}
```

Parsed Mach-O header (`mach_header` / `mach_header_64`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-header.width"></a>`width` | `BinfmtArch.bit_width` |  |
| <a name="fld-header.endian"></a>`endian` | `Binary.order` |  |
| <a name="fld-header.cputype"></a>`cpuType` | `Word32.word` |  |
| <a name="fld-header.cpusubtype"></a>`cpuSubType` | `Word32.word` |  |
| <a name="fld-header.arch"></a>`arch` | `BinfmtArch.arch` |  |
| <a name="fld-header.filetype"></a>`fileType` | `file_type` |  |
| <a name="fld-header.ncmds"></a>`ncmds` | `int` |  |
| <a name="fld-header.sizeofcmds"></a>`sizeofcmds` | `int` |  |
| <a name="fld-header.flags"></a>`flags` | `Word32.word` |  |

### <a name="type-relocation"></a>`relocation`

```sml
type relocation = {
  address : int,
  symbolNum : int,
  symbolName : string,
  pcRel : bool,
  lengthLog2 : int,
  isExtern : bool,
  rawType : int,
  kind : BinfmtArch.reloc_kind
}
```

Parsed Mach-O relocation (`relocation_info`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relocation.address"></a>`address` | `int` |  |
| <a name="fld-relocation.symbolnum"></a>`symbolNum` | `int` |  |
| <a name="fld-relocation.symbolname"></a>`symbolName` | `string` |  |
| <a name="fld-relocation.pcrel"></a>`pcRel` | `bool` |  |
| <a name="fld-relocation.lengthlog2"></a>`lengthLog2` | `int` | `0`\=1B, `1`\=2B, `2`\=4B, `3`\=8B. |
| <a name="fld-relocation.isextern"></a>`isExtern` | `bool` |  |
| <a name="fld-relocation.rawtype"></a>`rawType` | `int` |  |
| <a name="fld-relocation.kind"></a>`kind` | `BinfmtArch.reloc_kind` |  |

### <a name="type-section"></a>`section`

```sml
type section = {
  index : int,
  sectName : string,
  segName : string,
  addr : IntInf.int,
  size : IntInf.int,
  offset : int,
  alignLog2 : int,
  flags : Word32.word,
  data : Word8Vector.vector,
  relocations : relocation list
}
```

Parsed Mach-O section inside a segment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-section.index"></a>`index` | `int` | 1-based section ordinal. |
| <a name="fld-section.sectname"></a>`sectName` | `string` |  |
| <a name="fld-section.segname"></a>`segName` | `string` |  |
| <a name="fld-section.addr"></a>`addr` | `IntInf.int` |  |
| <a name="fld-section.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-section.offset"></a>`offset` | `int` |  |
| <a name="fld-section.alignlog2"></a>`alignLog2` | `int` |  |
| <a name="fld-section.flags"></a>`flags` | `Word32.word` |  |
| <a name="fld-section.data"></a>`data` | `Word8Vector.vector` |  |
| <a name="fld-section.relocations"></a>`relocations` | `relocation list` |  |

### <a name="type-segment"></a>`segment`

```sml
type segment = {
  segName : string,
  vmAddr : IntInf.int,
  vmSize : IntInf.int,
  fileOff : IntInf.int,
  fileSize : IntInf.int,
  maxProt : Word32.word,
  initProt : Word32.word,
  flags : Word32.word,
  sections : section list
}
```

Parsed Mach-O segment (`LC_SEGMENT` / `LC_SEGMENT_64`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-segment.segname"></a>`segName` | `string` |  |
| <a name="fld-segment.vmaddr"></a>`vmAddr` | `IntInf.int` |  |
| <a name="fld-segment.vmsize"></a>`vmSize` | `IntInf.int` |  |
| <a name="fld-segment.fileoff"></a>`fileOff` | `IntInf.int` |  |
| <a name="fld-segment.filesize"></a>`fileSize` | `IntInf.int` |  |
| <a name="fld-segment.maxprot"></a>`maxProt` | `Word32.word` |  |
| <a name="fld-segment.initprot"></a>`initProt` | `Word32.word` |  |
| <a name="fld-segment.flags"></a>`flags` | `Word32.word` |  |
| <a name="fld-segment.sections"></a>`sections` | `section list` |  |

### <a name="type-symbol"></a>`symbol`

```sml
type symbol = {
  index : int,
  name : string,
  nType : int,
  isExternal : bool,
  isDefined : bool,
  nSect : int,
  nDesc : int,
  value : IntInf.int
}
```

Parsed Mach-O symbol (`nlist` / `nlist_64`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symbol.index"></a>`index` | `int` |  |
| <a name="fld-symbol.name"></a>`name` | `string` |  |
| <a name="fld-symbol.ntype"></a>`nType` | `int` |  |
| <a name="fld-symbol.isexternal"></a>`isExternal` | `bool` |  |
| <a name="fld-symbol.isdefined"></a>`isDefined` | `bool` |  |
| <a name="fld-symbol.nsect"></a>`nSect` | `int` | `0` \= `NO_SECT`, `>= 1` \= 1-based section ordinal. |
| <a name="fld-symbol.ndesc"></a>`nDesc` | `int` |  |
| <a name="fld-symbol.value"></a>`value` | `IntInf.int` |  |

### <a name="type-fat_slice"></a>`fat_slice`

```sml
type fat_slice = {
  cpuType : Word32.word,
  cpuSubType : Word32.word,
  arch : BinfmtArch.arch,
  offset : IntInf.int,
  size : IntInf.int,
  alignLog2 : int,
  data : Word8Vector.vector
}
```

One slice inside a Mach-O Universal Fat binary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fat_slice.cputype"></a>`cpuType` | `Word32.word` |  |
| <a name="fld-fat_slice.cpusubtype"></a>`cpuSubType` | `Word32.word` |  |
| <a name="fld-fat_slice.arch"></a>`arch` | `BinfmtArch.arch` |  |
| <a name="fld-fat_slice.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-fat_slice.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-fat_slice.alignlog2"></a>`alignLog2` | `int` |  |
| <a name="fld-fat_slice.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-macho"></a>`macho`

```sml
type macho = {
  header : header,
  segments : segment list,
  sections : section list,
  symbols : symbol list,
  dylibs : string list,
  rpaths : string list,
  uuid : Word8Vector.vector option,
  entryOff : IntInf.int option,
  functionStarts : IntInf.int list,
  hasCodeSignature : bool
}
```

Complete decoded thin Mach-O binary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-macho.header"></a>`header` | `header` |  |
| <a name="fld-macho.segments"></a>`segments` | `segment list` |  |
| <a name="fld-macho.sections"></a>`sections` | `section list` |  |
| <a name="fld-macho.symbols"></a>`symbols` | `symbol list` |  |
| <a name="fld-macho.dylibs"></a>`dylibs` | `string list` |  |
| <a name="fld-macho.rpaths"></a>`rpaths` | `string list` |  |
| <a name="fld-macho.uuid"></a>`uuid` | `Word8Vector.vector option` |  |
| <a name="fld-macho.entryoff"></a>`entryOff` | `IntInf.int option` |  |
| <a name="fld-macho.functionstarts"></a>`functionStarts` | `IntInf.int list` |  |
| <a name="fld-macho.hascodesignature"></a>`hasCodeSignature` | `bool` |  |

## Detection &amp; Parsing

### <a name="val-ismacho"></a>`isMachO`

```sml
val isMachO : Word8Vector.vector -> bool
```

`isMachO bytes` returns `true` iff `bytes` begins with a thin Mach-O 32/64-bit magic.

### <a name="val-isfat"></a>`isFat`

```sml
val isFat : Word8Vector.vector -> bool
```

`isFat bytes` returns `true` iff `bytes` begins with `FAT_MAGIC` or `FAT_MAGIC_64`.

### <a name="val-parse"></a>`parse`

```sml
val parse : BinfmtLimits.limits -> Word8Vector.vector -> macho
```

`parse limits bytes` parses a thin Mach-O 32- or 64-bit file.

### <a name="val-parsefat"></a>`parseFat`

```sml
val parseFat : BinfmtLimits.limits -> Word8Vector.vector -> fat_slice list
```

`parseFat limits bytes` extracts all architecture slices from a Universal Fat binary (`FAT_MAGIC` or `FAT_MAGIC_64`).

### <a name="val-extractarch"></a>`extractArch`

```sml
val extractArch : BinfmtLimits.limits -> BinfmtArch.arch * Word8Vector.vector -> macho option
```

`extractArch limits (arch, fatBytes)` locates and parses the slice matching `arch` inside a Fat binary.

## Writing Mach-O 64-bit Objects, Fat Binaries &amp; Ad-Hoc Code Signatures

### <a name="type-obj_section_spec"></a>`obj_section_spec`

```sml
type obj_section_spec = {
  sectName : string,
  segName : string,
  alignLog2 : int,
  flags : Word32.word,
  data : Word8Vector.vector
}
```

Section specification for [`encodeObject64`](#val-encodeobject64).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-obj_section_spec.sectname"></a>`sectName` | `string` |  |
| <a name="fld-obj_section_spec.segname"></a>`segName` | `string` |  |
| <a name="fld-obj_section_spec.alignlog2"></a>`alignLog2` | `int` |  |
| <a name="fld-obj_section_spec.flags"></a>`flags` | `Word32.word` |  |
| <a name="fld-obj_section_spec.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-obj_symbol_spec"></a>`obj_symbol_spec`

```sml
type obj_symbol_spec = {
  name : string,
  sectionIndex : int,
  isExternal : bool,
  value : IntInf.int
}
```

Symbol specification for [`encodeObject64`](#val-encodeobject64).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-obj_symbol_spec.name"></a>`name` | `string` |  |
| <a name="fld-obj_symbol_spec.sectionindex"></a>`sectionIndex` | `int` | `0` \= external undefined, `>= 1` \= 1-based section index. |
| <a name="fld-obj_symbol_spec.isexternal"></a>`isExternal` | `bool` |  |
| <a name="fld-obj_symbol_spec.value"></a>`value` | `IntInf.int` |  |

### <a name="type-obj_reloc_spec"></a>`obj_reloc_spec`

```sml
type obj_reloc_spec = {
  sectionIndex : int,
  address : int,
  symName : string,
  kind : BinfmtArch.reloc_kind
}
```

Relocation specification for [`encodeObject64`](#val-encodeobject64).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-obj_reloc_spec.sectionindex"></a>`sectionIndex` | `int` | 1-based section index |
| <a name="fld-obj_reloc_spec.address"></a>`address` | `int` |  |
| <a name="fld-obj_reloc_spec.symname"></a>`symName` | `string` |  |
| <a name="fld-obj_reloc_spec.kind"></a>`kind` | `BinfmtArch.reloc_kind` |  |

### <a name="val-encodeobject64"></a>`encodeObject64`

```sml
val encodeObject64 : {
  arch : BinfmtArch.arch,
  sections : obj_section_spec list,
  symbols : obj_symbol_spec list,
  relocations : obj_reloc_spec list
} -> Word8Vector.vector
```

`encodeObject64 spec` emits a valid Mach-O 64-bit `MH_OBJECT` (`.o`) file for `x86_64` or `arm64`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeobject64.arch"></a>`arch` | `BinfmtArch.arch` |  |
| <a name="fld-encodeobject64.sections"></a>`sections` | `obj_section_spec list` |  |
| <a name="fld-encodeobject64.symbols"></a>`symbols` | `obj_symbol_spec list` |  |
| <a name="fld-encodeobject64.relocations"></a>`relocations` | `obj_reloc_spec list` |  |

### <a name="val-encodefat"></a>`encodeFat`

```sml
val encodeFat : Word8Vector.vector list -> Word8Vector.vector
```

`encodeFat slices` packs multiple thin Mach-O binaries into an Apple Universal Fat binary (`FAT_MAGIC`).

### <a name="val-encodeadhoccodesignature"></a>`encodeAdhocCodeSignature`

```sml
val encodeAdhocCodeSignature : {identifier : string, imageBytes : Word8Vector.vector} -> Word8Vector.vector
```

`encodeAdhocCodeSignature {identifier, imageBytes}` builds a SHA-256 Apple SuperBlob (`0xFADE0CC0`) + `CodeDirectory` (`0xFADE0C02`) for `LC_CODE_SIGNATURE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeadhoccodesignature.identifier"></a>`identifier` | `string` |  |
| <a name="fld-encodeadhoccodesignature.imagebytes"></a>`imageBytes` | `Word8Vector.vector` |  |

## See also

[`BINFMT_ARCH`](../sig/BINFMT_ARCH.md), [`BINFMT_OBJ`](../sig/BINFMT_OBJ.md), `SHA256`

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_macho\_sig.sml; do not edit.</sub>
