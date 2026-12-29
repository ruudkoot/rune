# signature BINFMT_OBJ

[Object Formats, Static Linker, and Binary Inspection](../README.md) &rsaquo; Compiler and languages &rsaquo; **BINFMT_OBJ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/binfmt/obj/binfmt\_obj\_sig.sml](../../../../lib/binfmt/obj/binfmt_obj_sig.sml) |

## Synopsis

```sml
signature BINFMT_OBJ
structure BinfmtObj :> BINFMT_OBJ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinfmtObj`](../str/BinfmtObj.md) | Unified cross-platform binary reader, debugger lookups, cross-platform object builder (ELF/COFF/Mach-O), and mini static linker (docs/plans/lib/binfmt.md, M8). | [lib/binfmt/obj/binfmt\_obj.sml](../../../../lib/binfmt/obj/binfmt_obj.sml) |

Unified binary reader, debugger lookups, cross-platform object builder, and
mini static linker (docs/plans/lib/binfmt.md, M8).

Supports ELF, PE/COFF, Mach-O/Fat, `ar`, and WebAssembly inspection plus
ELF, COFF, and Mach-O relocatable object emission and ELF64 static linking.

## Contents

[Unified Read Model](#unified-read-model) &middot;
[Auto-Detecting Reader &amp; Debugger Lookups](#auto-detecting-reader--debugger-lookups) &middot;
[Cross-Platform Relocatable Object Builder](#cross-platform-relocatable-object-builder) &middot;
[Pure-SML Mini Static Linker (ELF64)](#pure-sml-mini-static-linker-elf64)

## Interface

<pre>
signature BINFMT_OBJ =
sig
  datatype <a href="#type-obj_kind">obj_kind</a> = <a href="#con-object">Object</a> | <a href="#con-executable">Executable</a> | <a href="#con-sharedlibrary">SharedLibrary</a> | <a href="#con-coredump">CoreDump</a> | <a href="#con-archive">Archive</a>
  datatype <a href="#type-section_kind">section_kind</a> = <a href="#con-code">Code</a> | <a href="#con-readonlydata">ReadOnlyData</a> | <a href="#con-data">Data</a> | <a href="#con-bss">Bss</a> | <a href="#con-debug">Debug</a> | <a href="#con-metadata">Metadata</a> | <a href="#con-othersection">OtherSection</a>
  type <a href="#type-section">section</a> = {
    <a href="#fld-section.name">name</a> : string,
    <a href="#fld-section.kind">kind</a> : section_kind,
    <a href="#fld-section.addr">addr</a> : IntInf.int,
    <a href="#fld-section.size">size</a> : IntInf.int,
    <a href="#fld-section.align">align</a> : int,
    <a href="#fld-section.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-symbol">symbol</a> = {
    <a href="#fld-symbol.name">name</a> : string,
    <a href="#fld-symbol.sectionname">sectionName</a> : string option,
    <a href="#fld-symbol.address">address</a> : IntInf.int,
    <a href="#fld-symbol.size">size</a> : IntInf.int,
    <a href="#fld-symbol.isglobal">isGlobal</a> : bool,
    <a href="#fld-symbol.isdefined">isDefined</a> : bool,
    <a href="#fld-symbol.isfunction">isFunction</a> : bool
  }
  type <a href="#type-relocation">relocation</a> = {
    <a href="#fld-relocation.sectionname">sectionName</a> : string,
    <a href="#fld-relocation.offset">offset</a> : IntInf.int,
    <a href="#fld-relocation.symbolname">symbolName</a> : string,
    <a href="#fld-relocation.kind">kind</a> : BinfmtArch.reloc_kind,
    <a href="#fld-relocation.addend">addend</a> : IntInf.int
  }
  type <a href="#type-binary">binary</a> = {
    <a href="#fld-binary.target">target</a> : BinfmtArch.target,
    <a href="#fld-binary.kind">kind</a> : obj_kind,
    <a href="#fld-binary.entrypoint">entryPoint</a> : IntInf.int option,
    <a href="#fld-binary.sections">sections</a> : section list,
    <a href="#fld-binary.symbols">symbols</a> : symbol list,
    <a href="#fld-binary.relocations">relocations</a> : relocation list,
    <a href="#fld-binary.imports">imports</a> : string list,
    <a href="#fld-binary.exports">exports</a> : string list,
    <a href="#fld-binary.buildid">buildId</a> : Word8Vector.vector option,
    <a href="#fld-binary.lineprograms">linePrograms</a> : BinfmtDwarf.line_program list,
    <a href="#fld-binary.ehframe">ehFrame</a> : {cies : BinfmtDwarf.cie list, fdes : BinfmtDwarf.fde list} option
  }
  val <a href="#val-parse">parse</a> : BinfmtLimits.limits -&gt; Word8Vector.vector -&gt; binary
  val <a href="#val-parsefile">parseFile</a> : BinfmtLimits.limits -&gt; string -&gt; binary
  val <a href="#val-findsection">findSection</a> : string * binary -&gt; section option
  val <a href="#val-findsymbol">findSymbol</a> : string * binary -&gt; symbol option
  val <a href="#val-symbolataddress">symbolAtAddress</a> : binary * IntInf.int -&gt; symbol option
  val <a href="#val-sourcelocationataddress">sourceLocationAtAddress</a> : binary * IntInf.int -&gt; BinfmtDwarf.line_row option
  type <a href="#type-build_section">build_section</a> = {
    <a href="#fld-build_section.name">name</a> : string,
    <a href="#fld-build_section.kind">kind</a> : section_kind,
    <a href="#fld-build_section.align">align</a> : int,
    <a href="#fld-build_section.data">data</a> : Word8Vector.vector
  }
  type <a href="#type-build_symbol">build_symbol</a> = {
    <a href="#fld-build_symbol.name">name</a> : string,
    <a href="#fld-build_symbol.sectionname">sectionName</a> : string option,
    <a href="#fld-build_symbol.offset">offset</a> : IntInf.int,
    <a href="#fld-build_symbol.size">size</a> : IntInf.int,
    <a href="#fld-build_symbol.isglobal">isGlobal</a> : bool,
    <a href="#fld-build_symbol.isfunction">isFunction</a> : bool
  }
  type <a href="#type-build_reloc">build_reloc</a> = {
    <a href="#fld-build_reloc.sectionname">sectionName</a> : string,
    <a href="#fld-build_reloc.offset">offset</a> : IntInf.int,
    <a href="#fld-build_reloc.symname">symName</a> : string,
    <a href="#fld-build_reloc.kind">kind</a> : BinfmtArch.reloc_kind,
    <a href="#fld-build_reloc.addend">addend</a> : IntInf.int
  }
  type <a href="#type-object_spec">object_spec</a> = {
    <a href="#fld-object_spec.target">target</a> : BinfmtArch.target,
    <a href="#fld-object_spec.sections">sections</a> : build_section list,
    <a href="#fld-object_spec.symbols">symbols</a> : build_symbol list,
    <a href="#fld-object_spec.relocations">relocations</a> : build_reloc list
  }
  val <a href="#val-buildobject">buildObject</a> : object_spec -&gt; Word8Vector.vector
  val <a href="#val-linkelf64">linkElf64</a> : {
    <a href="#fld-linkelf64.target">target</a> : BinfmtArch.target,
    <a href="#fld-linkelf64.baseaddr">baseAddr</a> : IntInf.int,
    <a href="#fld-linkelf64.entrysymbol">entrySymbol</a> : string,
    <a href="#fld-linkelf64.objects">objects</a> : Word8Vector.vector list,
    <a href="#fld-linkelf64.archives">archives</a> : Word8Vector.vector list
  } -&gt; Word8Vector.vector
end
</pre>

## Unified Read Model

### <a name="type-obj_kind"></a>`obj_kind`

```sml
datatype obj_kind = Object | Executable | SharedLibrary | CoreDump | Archive
```

High-level binary artifact role.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-object"></a>`Object` |  |  |
| <a name="con-executable"></a>`Executable` |  |  |
| <a name="con-sharedlibrary"></a>`SharedLibrary` |  |  |
| <a name="con-coredump"></a>`CoreDump` |  |  |
| <a name="con-archive"></a>`Archive` |  |  |

### <a name="type-section_kind"></a>`section_kind`

```sml
datatype section_kind = Code | ReadOnlyData | Data | Bss | Debug | Metadata | OtherSection
```

High-level semantic classification of a binary section.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-code"></a>`Code` |  |  |
| <a name="con-readonlydata"></a>`ReadOnlyData` |  |  |
| <a name="con-data"></a>`Data` |  |  |
| <a name="con-bss"></a>`Bss` |  |  |
| <a name="con-debug"></a>`Debug` |  |  |
| <a name="con-metadata"></a>`Metadata` |  |  |
| <a name="con-othersection"></a>`OtherSection` |  |  |

### <a name="type-section"></a>`section`

```sml
type section = {
  name : string,
  kind : section_kind,
  addr : IntInf.int,
  size : IntInf.int,
  align : int,
  data : Word8Vector.vector
}
```

Format-independent section record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-section.name"></a>`name` | `string` |  |
| <a name="fld-section.kind"></a>`kind` | `section_kind` |  |
| <a name="fld-section.addr"></a>`addr` | `IntInf.int` |  |
| <a name="fld-section.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-section.align"></a>`align` | `int` |  |
| <a name="fld-section.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-symbol"></a>`symbol`

```sml
type symbol = {
  name : string,
  sectionName : string option,
  address : IntInf.int,
  size : IntInf.int,
  isGlobal : bool,
  isDefined : bool,
  isFunction : bool
}
```

Format-independent symbol record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symbol.name"></a>`name` | `string` |  |
| <a name="fld-symbol.sectionname"></a>`sectionName` | `string option` |  |
| <a name="fld-symbol.address"></a>`address` | `IntInf.int` |  |
| <a name="fld-symbol.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-symbol.isglobal"></a>`isGlobal` | `bool` |  |
| <a name="fld-symbol.isdefined"></a>`isDefined` | `bool` |  |
| <a name="fld-symbol.isfunction"></a>`isFunction` | `bool` |  |

### <a name="type-relocation"></a>`relocation`

```sml
type relocation = {
  sectionName : string,
  offset : IntInf.int,
  symbolName : string,
  kind : BinfmtArch.reloc_kind,
  addend : IntInf.int
}
```

Format-independent relocation record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-relocation.sectionname"></a>`sectionName` | `string` |  |
| <a name="fld-relocation.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-relocation.symbolname"></a>`symbolName` | `string` |  |
| <a name="fld-relocation.kind"></a>`kind` | `BinfmtArch.reloc_kind` |  |
| <a name="fld-relocation.addend"></a>`addend` | `IntInf.int` |  |

### <a name="type-binary"></a>`binary`

```sml
type binary = {
  target : BinfmtArch.target,
  kind : obj_kind,
  entryPoint : IntInf.int option,
  sections : section list,
  symbols : symbol list,
  relocations : relocation list,
  imports : string list,
  exports : string list,
  buildId : Word8Vector.vector option,
  linePrograms : BinfmtDwarf.line_program list,
  ehFrame : {cies : BinfmtDwarf.cie list, fdes : BinfmtDwarf.fde list} option
}
```

Unified view of any ELF, PE/COFF, Mach-O/Fat, `ar`, or WASM file.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-binary.target"></a>`target` | `BinfmtArch.target` |  |
| <a name="fld-binary.kind"></a>`kind` | `obj_kind` |  |
| <a name="fld-binary.entrypoint"></a>`entryPoint` | `IntInf.int option` |  |
| <a name="fld-binary.sections"></a>`sections` | `section list` |  |
| <a name="fld-binary.symbols"></a>`symbols` | `symbol list` |  |
| <a name="fld-binary.relocations"></a>`relocations` | `relocation list` |  |
| <a name="fld-binary.imports"></a>`imports` | `string list` |  |
| <a name="fld-binary.exports"></a>`exports` | `string list` |  |
| <a name="fld-binary.buildid"></a>`buildId` | `Word8Vector.vector option` |  |
| <a name="fld-binary.lineprograms"></a>`linePrograms` | `BinfmtDwarf.line_program list` |  |
| <a name="fld-binary.ehframe"></a>`ehFrame` | `{cies : BinfmtDwarf.cie list, fdes : BinfmtDwarf.fde list} option` |  |

## Auto-Detecting Reader &amp; Debugger Lookups

### <a name="val-parse"></a>`parse`

```sml
val parse : BinfmtLimits.limits -> Word8Vector.vector -> binary
```

`parse limits bytes` auto-detects ELF, PE/COFF, Mach-O/Fat, `ar`, or WASM and returns a unified [`binary`](#type-binary).

**Raises** [`BinfmtError.Error`](../../binfmt/sig/BINFMT_ERROR.md#exn-error) on unrecognized format, malformed headers, or exceeded limits.

### <a name="val-parsefile"></a>`parseFile`

```sml
val parseFile : BinfmtLimits.limits -> string -> binary
```

`parseFile limits path` reads `path` from disk up to `#maxFileBytes limits` and parses it via [`parse`](#val-parse).

**Raises** [`BinfmtError.Error`](../../binfmt/sig/BINFMT_ERROR.md#exn-error) if the file exceeds `#maxFileBytes limits` or fails parsing.

### <a name="val-findsection"></a>`findSection`

```sml
val findSection : string * binary -> section option
```

`findSection (name, bin)` looks up section `name` in `bin`.

### <a name="val-findsymbol"></a>`findSymbol`

```sml
val findSymbol : string * binary -> symbol option
```

`findSymbol (name, bin)` looks up symbol `name` in `bin`.

### <a name="val-symbolataddress"></a>`symbolAtAddress`

```sml
val symbolAtAddress : binary * IntInf.int -> symbol option
```

`symbolAtAddress (bin, addr)` finds the defined symbol enclosing `addr` (for disassemblers and stack traces).

### <a name="val-sourcelocationataddress"></a>`sourceLocationAtAddress`

```sml
val sourceLocationAtAddress : binary * IntInf.int -> BinfmtDwarf.line_row option
```

`sourceLocationAtAddress (bin, addr)` resolves machine PC `addr` via DWARF `.debug_line` to its source `line_row`.

## Cross-Platform Relocatable Object Builder

### <a name="type-build_section"></a>`build_section`

```sml
type build_section = {
  name : string,
  kind : section_kind,
  align : int,
  data : Word8Vector.vector
}
```

Section specification for [`buildObject`](#val-buildobject).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build_section.name"></a>`name` | `string` |  |
| <a name="fld-build_section.kind"></a>`kind` | `section_kind` |  |
| <a name="fld-build_section.align"></a>`align` | `int` |  |
| <a name="fld-build_section.data"></a>`data` | `Word8Vector.vector` |  |

### <a name="type-build_symbol"></a>`build_symbol`

```sml
type build_symbol = {
  name : string,
  sectionName : string option,
  offset : IntInf.int,
  size : IntInf.int,
  isGlobal : bool,
  isFunction : bool
}
```

Symbol specification for [`buildObject`](#val-buildobject).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build_symbol.name"></a>`name` | `string` |  |
| <a name="fld-build_symbol.sectionname"></a>`sectionName` | `string option` | `NONE` \= undefined external symbol |
| <a name="fld-build_symbol.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-build_symbol.size"></a>`size` | `IntInf.int` |  |
| <a name="fld-build_symbol.isglobal"></a>`isGlobal` | `bool` |  |
| <a name="fld-build_symbol.isfunction"></a>`isFunction` | `bool` |  |

### <a name="type-build_reloc"></a>`build_reloc`

```sml
type build_reloc = {
  sectionName : string,
  offset : IntInf.int,
  symName : string,
  kind : BinfmtArch.reloc_kind,
  addend : IntInf.int
}
```

Relocation specification for [`buildObject`](#val-buildobject).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build_reloc.sectionname"></a>`sectionName` | `string` |  |
| <a name="fld-build_reloc.offset"></a>`offset` | `IntInf.int` |  |
| <a name="fld-build_reloc.symname"></a>`symName` | `string` |  |
| <a name="fld-build_reloc.kind"></a>`kind` | `BinfmtArch.reloc_kind` |  |
| <a name="fld-build_reloc.addend"></a>`addend` | `IntInf.int` |  |

### <a name="type-object_spec"></a>`object_spec`

```sml
type object_spec = {
  target : BinfmtArch.target,
  sections : build_section list,
  symbols : build_symbol list,
  relocations : build_reloc list
}
```

Complete platform-neutral object file specification for [`buildObject`](#val-buildobject).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-object_spec.target"></a>`target` | `BinfmtArch.target` |  |
| <a name="fld-object_spec.sections"></a>`sections` | `build_section list` |  |
| <a name="fld-object_spec.symbols"></a>`symbols` | `build_symbol list` |  |
| <a name="fld-object_spec.relocations"></a>`relocations` | `build_reloc list` |  |

### <a name="val-buildobject"></a>`buildObject`

```sml
val buildObject : object_spec -> Word8Vector.vector
```

`buildObject spec` emits a native linkable object file (ELF `.o`, Windows COFF `.obj`, or macOS Mach-O `.o`) matching `#target spec`.

**Raises** [`BinfmtError.Error`](../../binfmt/sig/BINFMT_ERROR.md#exn-error) on unsupported target format/width, unknown section names, or out-of-range offsets.

## Pure-SML Mini Static Linker (ELF64)

### <a name="val-linkelf64"></a>`linkElf64`

```sml
val linkElf64 : {
  target : BinfmtArch.target,
  baseAddr : IntInf.int,
  entrySymbol : string,
  objects : Word8Vector.vector list,
  archives : Word8Vector.vector list
} -> Word8Vector.vector
```

`linkElf64 {target, baseAddr, entrySymbol, objects, archives}` links ELF64 `.o` objects and `.a` archives into a static executable.

Merges `.text`, `.rodata`, and `.data` sections, pulls archive members
satisfying undefined references, resolves local and global symbol addresses,
and patches relocations using [`BinfmtArch.applyRelocation`](../../binfmt/sig/BINFMT_ARCH.md#val-applyrelocation).

**Raises** [`BinfmtError.Error`](../../binfmt/sig/BINFMT_ERROR.md#exn-error) on unsupported targets, undefined symbols, out-of-bounds relocation offsets, or relocation overflow.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linkelf64.target"></a>`target` | `BinfmtArch.target` |  |
| <a name="fld-linkelf64.baseaddr"></a>`baseAddr` | `IntInf.int` |  |
| <a name="fld-linkelf64.entrysymbol"></a>`entrySymbol` | `string` |  |
| <a name="fld-linkelf64.objects"></a>`objects` | `Word8Vector.vector list` |  |
| <a name="fld-linkelf64.archives"></a>`archives` | `Word8Vector.vector list` |  |

## See also

`BINFMT_ARCH`, `BINFMT_ELF`, `BINFMT_PE`, `BINFMT_MACHO`, `BINFMT_AR`, `BINFMT_DWARF`

---

<sub>Generated by runedoc from lib/binfmt/obj/binfmt\_obj\_sig.sml; do not edit.</sub>
