# signature BINFMT_DWARF

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; **BINFMT_DWARF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 21 of 21 entries documented |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_dwarf\_sig.sml](../../../../lib/binfmt/binfmt_dwarf_sig.sml) |

## Synopsis

```sml
signature BINFMT_DWARF
structure BinfmtDwarf :> BINFMT_DWARF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BinfmtDwarf`](../str/BinfmtDwarf.md) | DWARF v2-v5 .debug\_line, .debug\_info/.debug\_abbrev, and .eh\_frame CFI decoder, evaluator, and encoder (docs/plans/lib/binfmt.md, M7), the last of v4, for addresses known or left to a linker (docs/plans/performance/ ir-and-optimization.md, M17). | [lib/binfmt/binfmt\_dwarf.sml](../../../../lib/binfmt/binfmt_dwarf.sml) |

DWARF v2-v5 Debug Information (`.debug_line`, `.debug_info`/`.debug_abbrev`)
and `.eh_frame` / `.debug_frame` Call Frame Information (CFI) unwind codec
and evaluator (docs/plans/lib/binfmt.md, M7).

## Contents

[\`.debug\_line\` Line Number Program](#debugline-line-number-program) &middot;
[\`.debug\_info\` &amp; \`.debug\_abbrev\` Compilation Unit &amp; Subprogram DIEs](#debuginfo--debugabbrev-compilation-unit--subprogram-dies) &middot;
[\`.eh\_frame\` / CFI Call Frame Unwind](#ehframe--cfi-call-frame-unwind) &middot;
[Sections of a Relocatable Object](#sections-of-a-relocatable-object)

## Interface

<pre>
signature BINFMT_DWARF =
sig
  type <a href="#type-line_row">line_row</a> = {
    <a href="#fld-line_row.address">address</a> : IntInf.int,
    <a href="#fld-line_row.file">file</a> : string,
    <a href="#fld-line_row.line">line</a> : int,
    <a href="#fld-line_row.column">column</a> : int,
    <a href="#fld-line_row.isstmt">isStmt</a> : bool,
    <a href="#fld-line_row.endsequence">endSequence</a> : bool
  }
  type <a href="#type-line_program">line_program</a> = {
    <a href="#fld-line_program.version">version</a> : int,
    <a href="#fld-line_program.directories">directories</a> : string list,
    <a href="#fld-line_program.files">files</a> : string list,
    <a href="#fld-line_program.rows">rows</a> : line_row list
  }
  val <a href="#val-decodelineprogram">decodeLineProgram</a> : {<a href="#fld-decodelineprogram.order">order</a> : Binary.order, <a href="#fld-decodelineprogram.addresssize">addressSize</a> : int} -&gt; Word8Vector.vector -&gt; line_program list
  val <a href="#val-lookupaddress">lookupAddress</a> : line_program list * IntInf.int -&gt; line_row option
  val <a href="#val-encodelineprogramv4">encodeLineProgramV4</a> : {
    <a href="#fld-encodelineprogramv4.order">order</a> : Binary.order,
    <a href="#fld-encodelineprogramv4.addresssize">addressSize</a> : int,
    <a href="#fld-encodelineprogramv4.directories">directories</a> : string list,
    <a href="#fld-encodelineprogramv4.files">files</a> : (string * int) list,
    <a href="#fld-encodelineprogramv4.rows">rows</a> : {address : IntInf.int, fileIndex : int, line : int, column : int, isStmt : bool} list,
    <a href="#fld-encodelineprogramv4.endaddress">endAddress</a> : IntInf.int
  } -&gt; Word8Vector.vector
  type <a href="#type-subprogram_die">subprogram_die</a> = {
    <a href="#fld-subprogram_die.name">name</a> : string,
    <a href="#fld-subprogram_die.lowpc">lowPc</a> : IntInf.int,
    <a href="#fld-subprogram_die.highpc">highPc</a> : IntInf.int
  }
  type <a href="#type-compile_unit">compile_unit</a> = {
    <a href="#fld-compile_unit.version">version</a> : int,
    <a href="#fld-compile_unit.producer">producer</a> : string,
    <a href="#fld-compile_unit.name">name</a> : string,
    <a href="#fld-compile_unit.compdir">compDir</a> : string,
    <a href="#fld-compile_unit.lowpc">lowPc</a> : IntInf.int,
    <a href="#fld-compile_unit.highpc">highPc</a> : IntInf.int,
    <a href="#fld-compile_unit.stmtlistoffset">stmtListOffset</a> : IntInf.int option,
    <a href="#fld-compile_unit.subprograms">subprograms</a> : subprogram_die list
  }
  val <a href="#val-decodecompileunits">decodeCompileUnits</a> : {
    <a href="#fld-decodecompileunits.order">order</a> : Binary.order,
    <a href="#fld-decodecompileunits.debuginfo">debugInfo</a> : Word8Vector.vector,
    <a href="#fld-decodecompileunits.debugabbrev">debugAbbrev</a> : Word8Vector.vector,
    <a href="#fld-decodecompileunits.debugstr">debugStr</a> : Word8Vector.vector
  } -&gt; compile_unit list
  val <a href="#val-encodecompileunitv4">encodeCompileUnitV4</a> : {
    <a href="#fld-encodecompileunitv4.order">order</a> : Binary.order,
    <a href="#fld-encodecompileunitv4.addresssize">addressSize</a> : int,
    <a href="#fld-encodecompileunitv4.cu">cu</a> : compile_unit
  } -&gt; {debugInfo : Word8Vector.vector, debugAbbrev : Word8Vector.vector}
  datatype <a href="#type-cfi_op">cfi_op</a> =
      <a href="#con-cfaadvanceloc">CfaAdvanceLoc</a> of int
    | <a href="#con-cfadefcfa">CfaDefCfa</a> of int * int
    | <a href="#con-cfadefcfaregister">CfaDefCfaRegister</a> of int
    | <a href="#con-cfadefcfaoffset">CfaDefCfaOffset</a> of int
    | <a href="#con-cfaoffset">CfaOffset</a> of int * int
    | <a href="#con-cfasamevalue">CfaSameValue</a> of int
    | <a href="#con-cfarestore">CfaRestore</a> of int
    | <a href="#con-cfanop">CfaNop</a>
  type <a href="#type-cie">cie</a> = {
    <a href="#fld-cie.offset">offset</a> : int,
    <a href="#fld-cie.version">version</a> : int,
    <a href="#fld-cie.augmentation">augmentation</a> : string,
    <a href="#fld-cie.codealign">codeAlign</a> : int,
    <a href="#fld-cie.dataalign">dataAlign</a> : int,
    <a href="#fld-cie.retaddrreg">retAddrReg</a> : int,
    <a href="#fld-cie.fdeencoding">fdeEncoding</a> : int,
    <a href="#fld-cie.initialops">initialOps</a> : cfi_op list
  }
  type <a href="#type-fde">fde</a> = {
    <a href="#fld-fde.offset">offset</a> : int,
    <a href="#fld-fde.cieoffset">cieOffset</a> : int,
    <a href="#fld-fde.pcbegin">pcBegin</a> : IntInf.int,
    <a href="#fld-fde.pcrange">pcRange</a> : IntInf.int,
    <a href="#fld-fde.ops">ops</a> : cfi_op list
  }
  type <a href="#type-unwind_row">unwind_row</a> = {
    <a href="#fld-unwind_row.pc">pc</a> : IntInf.int,
    <a href="#fld-unwind_row.cfareg">cfaReg</a> : int,
    <a href="#fld-unwind_row.cfaoffset">cfaOffset</a> : int,
    <a href="#fld-unwind_row.savedregs">savedRegs</a> : (int * int) list
  }
  val <a href="#val-decodeehframe">decodeEhFrame</a> : {<a href="#fld-decodeehframe.order">order</a> : Binary.order, <a href="#fld-decodeehframe.addresssize">addressSize</a> : int, <a href="#fld-decodeehframe.sectionvaddr">sectionVaddr</a> : IntInf.int} -&gt; Word8Vector.vector -&gt; {cies : cie list, fdes : fde list}
  val <a href="#val-evaluateunwind">evaluateUnwind</a> : cie * fde * IntInf.int -&gt; unwind_row
  val <a href="#val-encodeehframex64">encodeEhFrameX64</a> : {
    <a href="#fld-encodeehframex64.sectionvaddr">sectionVaddr</a> : IntInf.int,
    <a href="#fld-encodeehframex64.fdes">fdes</a> : {pcBegin : IntInf.int, pcRange : IntInf.int, ops : cfi_op list} list
  } -&gt; Word8Vector.vector
  datatype <a href="#type-place">place</a> = <a href="#con-incode">InCode</a> of int | <a href="#con-inlines">InLines</a> | <a href="#con-inabbrevs">InAbbrevs</a>
  type <a href="#type-object_section">object_section</a> = {<a href="#fld-object_section.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-object_section.places">places</a> : (int * place) list}
  val <a href="#val-objectlines">objectLines</a> : {
    <a href="#fld-objectlines.order">order</a> : Binary.order,
    <a href="#fld-objectlines.addresssize">addressSize</a> : int,
    <a href="#fld-objectlines.directories">directories</a> : string list,
    <a href="#fld-objectlines.files">files</a> : (string * int) list,
    <a href="#fld-objectlines.rows">rows</a> : {at : int, file : int, line : int, column : int} list,
    <a href="#fld-objectlines.size">size</a> : int
  } -&gt; object_section
  val <a href="#val-objectunit">objectUnit</a> : {
    <a href="#fld-objectunit.order">order</a> : Binary.order,
    <a href="#fld-objectunit.addresssize">addressSize</a> : int,
    <a href="#fld-objectunit.producer">producer</a> : string,
    <a href="#fld-objectunit.name">name</a> : string,
    <a href="#fld-objectunit.compdir">compDir</a> : string,
    <a href="#fld-objectunit.size">size</a> : int,
    <a href="#fld-objectunit.functions">functions</a> : {name : string, start : int, size : int} list
  } -&gt; {debugInfo : object_section, debugAbbrev : Word8Vector.vector}
  val <a href="#val-objectframes">objectFrames</a> : {
    <a href="#fld-objectframes.returnaddress">returnAddress</a> : int,
    <a href="#fld-objectframes.rules">rules</a> : cfi_op list list,
    <a href="#fld-objectframes.functions">functions</a> : {rule : int, start : int, size : int, ops : cfi_op list} list
  } -&gt; object_section
end
</pre>

## \`.debug\_line\` Line Number Program

### <a name="type-line_row"></a>`line_row`

```sml
type line_row = {
  address : IntInf.int,
  file : string,
  line : int,
  column : int,
  isStmt : bool,
  endSequence : bool
}
```

One decoded source-location row emitted by a DWARF `.debug_line` state machine.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-line_row.address"></a>`address` | `IntInf.int` |  |
| <a name="fld-line_row.file"></a>`file` | `string` |  |
| <a name="fld-line_row.line"></a>`line` | `int` |  |
| <a name="fld-line_row.column"></a>`column` | `int` |  |
| <a name="fld-line_row.isstmt"></a>`isStmt` | `bool` |  |
| <a name="fld-line_row.endsequence"></a>`endSequence` | `bool` |  |

### <a name="type-line_program"></a>`line_program`

```sml
type line_program = {
  version : int,
  directories : string list,
  files : string list,
  rows : line_row list
}
```

Decoded DWARF line program unit (directories, files, and sorted PC rows).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-line_program.version"></a>`version` | `int` |  |
| <a name="fld-line_program.directories"></a>`directories` | `string list` |  |
| <a name="fld-line_program.files"></a>`files` | `string list` |  |
| <a name="fld-line_program.rows"></a>`rows` | `line_row list` |  |

### <a name="val-decodelineprogram"></a>`decodeLineProgram`

```sml
val decodeLineProgram : {order : Binary.order, addressSize : int} -> Word8Vector.vector -> line_program list
```

`decodeLineProgram {order, addressSize} bytes` decodes all DWARF v2-v5 `.debug_line` compilation units in `bytes`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodelineprogram.order"></a>`order` | `Binary.order` |  |
| <a name="fld-decodelineprogram.addresssize"></a>`addressSize` | `int` |  |

### <a name="val-lookupaddress"></a>`lookupAddress`

```sml
val lookupAddress : line_program list * IntInf.int -> line_row option
```

`lookupAddress (programs, pc)` resolves machine PC `pc` to its closest preceding [`line_row`](#type-line_row).

### <a name="val-encodelineprogramv4"></a>`encodeLineProgramV4`

```sml
val encodeLineProgramV4 : {
  order : Binary.order,
  addressSize : int,
  directories : string list,
  files : (string * int) list,
  rows : {address : IntInf.int, fileIndex : int, line : int, column : int, isStmt : bool} list,
  endAddress : IntInf.int
} -> Word8Vector.vector
```

`encodeLineProgramV4 spec` encodes a compliant DWARF v4 `.debug_line` section from directory, files, and rows.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodelineprogramv4.order"></a>`order` | `Binary.order` |  |
| <a name="fld-encodelineprogramv4.addresssize"></a>`addressSize` | `int` |  |
| <a name="fld-encodelineprogramv4.directories"></a>`directories` | `string list` |  |
| <a name="fld-encodelineprogramv4.files"></a>`files` | `(string * int) list` | `(filename, dirIndex)` where `dirIndex` is 0 or 1-based |
| <a name="fld-encodelineprogramv4.rows"></a>`rows` | `{address : IntInf.int, fileIndex : int, line : int, column : int, isStmt : bool} list` |  |
| <a name="fld-encodelineprogramv4.endaddress"></a>`endAddress` | `IntInf.int` |  |

## \`.debug\_info\` &amp; \`.debug\_abbrev\` Compilation Unit &amp; Subprogram DIEs

### <a name="type-subprogram_die"></a>`subprogram_die`

```sml
type subprogram_die = {
  name : string,
  lowPc : IntInf.int,
  highPc : IntInf.int
}
```

Decoded `DW_TAG_subprogram` DIE describing a function's PC range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subprogram_die.name"></a>`name` | `string` |  |
| <a name="fld-subprogram_die.lowpc"></a>`lowPc` | `IntInf.int` |  |
| <a name="fld-subprogram_die.highpc"></a>`highPc` | `IntInf.int` |  |

### <a name="type-compile_unit"></a>`compile_unit`

```sml
type compile_unit = {
  version : int,
  producer : string,
  name : string,
  compDir : string,
  lowPc : IntInf.int,
  highPc : IntInf.int,
  stmtListOffset : IntInf.int option,
  subprograms : subprogram_die list
}
```

Decoded `DW_TAG_compile_unit` DIE with metadata and child subprograms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compile_unit.version"></a>`version` | `int` |  |
| <a name="fld-compile_unit.producer"></a>`producer` | `string` |  |
| <a name="fld-compile_unit.name"></a>`name` | `string` |  |
| <a name="fld-compile_unit.compdir"></a>`compDir` | `string` |  |
| <a name="fld-compile_unit.lowpc"></a>`lowPc` | `IntInf.int` |  |
| <a name="fld-compile_unit.highpc"></a>`highPc` | `IntInf.int` |  |
| <a name="fld-compile_unit.stmtlistoffset"></a>`stmtListOffset` | `IntInf.int option` |  |
| <a name="fld-compile_unit.subprograms"></a>`subprograms` | `subprogram_die list` |  |

### <a name="val-decodecompileunits"></a>`decodeCompileUnits`

```sml
val decodeCompileUnits : {
  order : Binary.order,
  debugInfo : Word8Vector.vector,
  debugAbbrev : Word8Vector.vector,
  debugStr : Word8Vector.vector
} -> compile_unit list
```

`decodeCompileUnits {order, debugInfo, debugAbbrev, debugStr}` parses DWARF v4/v5 compilation units and subprograms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodecompileunits.order"></a>`order` | `Binary.order` |  |
| <a name="fld-decodecompileunits.debuginfo"></a>`debugInfo` | `Word8Vector.vector` |  |
| <a name="fld-decodecompileunits.debugabbrev"></a>`debugAbbrev` | `Word8Vector.vector` |  |
| <a name="fld-decodecompileunits.debugstr"></a>`debugStr` | `Word8Vector.vector` |  |

### <a name="val-encodecompileunitv4"></a>`encodeCompileUnitV4`

```sml
val encodeCompileUnitV4 : {
  order : Binary.order,
  addressSize : int,
  cu : compile_unit
} -> {debugInfo : Word8Vector.vector, debugAbbrev : Word8Vector.vector}
```

`encodeCompileUnitV4 {order, addressSize, cu}` emits `(debugInfoBytes, debugAbbrevBytes)` verified by `llvm-dwarfdump --verify`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodecompileunitv4.order"></a>`order` | `Binary.order` |  |
| <a name="fld-encodecompileunitv4.addresssize"></a>`addressSize` | `int` |  |
| <a name="fld-encodecompileunitv4.cu"></a>`cu` | `compile_unit` |  |

## \`.eh\_frame\` / CFI Call Frame Unwind

### <a name="type-cfi_op"></a>`cfi_op`

```sml
datatype cfi_op =
    CfaAdvanceLoc of int
  | CfaDefCfa of int * int
  | CfaDefCfaRegister of int
  | CfaDefCfaOffset of int
  | CfaOffset of int * int
  | CfaSameValue of int
  | CfaRestore of int
  | CfaNop
```

Call Frame Information (`DW_CFA_*`) unwind bytecode operation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cfaadvanceloc"></a>`CfaAdvanceLoc` | `int` |  |
| <a name="con-cfadefcfa"></a>`CfaDefCfa` | `int * int` |  |
| <a name="con-cfadefcfaregister"></a>`CfaDefCfaRegister` | `int` |  |
| <a name="con-cfadefcfaoffset"></a>`CfaDefCfaOffset` | `int` |  |
| <a name="con-cfaoffset"></a>`CfaOffset` | `int * int` | `(reg, signedOffset)` |
| <a name="con-cfasamevalue"></a>`CfaSameValue` | `int` |  |
| <a name="con-cfarestore"></a>`CfaRestore` | `int` |  |
| <a name="con-cfanop"></a>`CfaNop` |  |  |

### <a name="type-cie"></a>`cie`

```sml
type cie = {
  offset : int,
  version : int,
  augmentation : string,
  codeAlign : int,
  dataAlign : int,
  retAddrReg : int,
  fdeEncoding : int,
  initialOps : cfi_op list
}
```

Decoded `.eh_frame` Common Information Entry (CIE).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cie.offset"></a>`offset` | `int` |  |
| <a name="fld-cie.version"></a>`version` | `int` |  |
| <a name="fld-cie.augmentation"></a>`augmentation` | `string` |  |
| <a name="fld-cie.codealign"></a>`codeAlign` | `int` |  |
| <a name="fld-cie.dataalign"></a>`dataAlign` | `int` |  |
| <a name="fld-cie.retaddrreg"></a>`retAddrReg` | `int` |  |
| <a name="fld-cie.fdeencoding"></a>`fdeEncoding` | `int` |  |
| <a name="fld-cie.initialops"></a>`initialOps` | `cfi_op list` |  |

### <a name="type-fde"></a>`fde`

```sml
type fde = {
  offset : int,
  cieOffset : int,
  pcBegin : IntInf.int,
  pcRange : IntInf.int,
  ops : cfi_op list
}
```

Decoded `.eh_frame` Frame Description Entry (FDE) covering one function's PC range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fde.offset"></a>`offset` | `int` |  |
| <a name="fld-fde.cieoffset"></a>`cieOffset` | `int` |  |
| <a name="fld-fde.pcbegin"></a>`pcBegin` | `IntInf.int` |  |
| <a name="fld-fde.pcrange"></a>`pcRange` | `IntInf.int` |  |
| <a name="fld-fde.ops"></a>`ops` | `cfi_op list` |  |

### <a name="type-unwind_row"></a>`unwind_row`

```sml
type unwind_row = {
  pc : IntInf.int,
  cfaReg : int,
  cfaOffset : int,
  savedRegs : (int * int) list
}
```

Evaluated unwind rule at a specific PC address.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unwind_row.pc"></a>`pc` | `IntInf.int` |  |
| <a name="fld-unwind_row.cfareg"></a>`cfaReg` | `int` |  |
| <a name="fld-unwind_row.cfaoffset"></a>`cfaOffset` | `int` |  |
| <a name="fld-unwind_row.savedregs"></a>`savedRegs` | `(int * int) list` | `(dwarfReg, offsetFromCfa)` |

### <a name="val-decodeehframe"></a>`decodeEhFrame`

```sml
val decodeEhFrame : {order : Binary.order, addressSize : int, sectionVaddr : IntInf.int} -> Word8Vector.vector -> {cies : cie list, fdes : fde list}
```

`decodeEhFrame {order, addressSize, sectionVaddr} bytes` parses all CIEs and FDEs in an `.eh_frame` section.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decodeehframe.order"></a>`order` | `Binary.order` |  |
| <a name="fld-decodeehframe.addresssize"></a>`addressSize` | `int` |  |
| <a name="fld-decodeehframe.sectionvaddr"></a>`sectionVaddr` | `IntInf.int` |  |

### <a name="val-evaluateunwind"></a>`evaluateUnwind`

```sml
val evaluateUnwind : cie * fde * IntInf.int -> unwind_row
```

`evaluateUnwind (cie, fde, targetPc)` evaluates CFI instructions up to `targetPc` to recover the CFA and saved register offsets.

### <a name="val-encodeehframex64"></a>`encodeEhFrameX64`

```sml
val encodeEhFrameX64 : {
  sectionVaddr : IntInf.int,
  fdes : {pcBegin : IntInf.int, pcRange : IntInf.int, ops : cfi_op list} list
} -> Word8Vector.vector
```

`encodeEhFrameX64 {sectionVaddr, fdes}` encodes a standard x86-64 `.eh_frame` section (`CIE` \+ `FDE`s + zero terminator).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-encodeehframex64.sectionvaddr"></a>`sectionVaddr` | `IntInf.int` |  |
| <a name="fld-encodeehframex64.fdes"></a>`fdes` | `{pcBegin : IntInf.int, pcRange : IntInf.int, ops : cfi_op list} list` |  |

## Sections of a Relocatable Object

### <a name="type-place"></a>`place`

```sml
datatype place = InCode of int | InLines | InAbbrevs
```

What a field of an object's debug section names, which a linker puts there.

A place in the code's section, by its offset in it; the start of the
object's `.debug_line`; or of its `.debug_abbrev`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-incode"></a>`InCode` | `int` |  |
| <a name="con-inlines"></a>`InLines` |  |  |
| <a name="con-inabbrevs"></a>`InAbbrevs` |  |  |

### <a name="type-object_section"></a>`object_section`

```sml
type object_section = {bytes : Word8Vector.vector, places : (int * place) list}
```

A section of a relocatable object: its bytes, and the fields that name a place, by their offsets, which hold zeros.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-object_section.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-object_section.places"></a>`places` | `(int * place) list` |  |

### <a name="val-objectlines"></a>`objectLines`

```sml
val objectLines : {
  order : Binary.order,
  addressSize : int,
  directories : string list,
  files : (string * int) list,
  rows : {at : int, file : int, line : int, column : int} list,
  size : int
} -> object_section
```

`objectLines {order, addressSize, directories, files, rows, size}` is the DWARF v4 `.debug_line` of an object's code of `size` bytes, one sequence.

Each row holds from the offset `at` in the code to the next row's, so
the rows go by `at`; `file` counts from 1 in `files`, whose elements
are as [`encodeLineProgramV4`](#val-encodelineprogramv4)'s, and a line of 0 says that the code is
of no line. Its one place is an address, of `addressSize` bytes.

Raises [`BinfmtError.Error`](../sig/BINFMT_ERROR.md#exn-error) where the rows are not by `at` or pass `size`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-objectlines.order"></a>`order` | `Binary.order` |  |
| <a name="fld-objectlines.addresssize"></a>`addressSize` | `int` |  |
| <a name="fld-objectlines.directories"></a>`directories` | `string list` |  |
| <a name="fld-objectlines.files"></a>`files` | `(string * int) list` |  |
| <a name="fld-objectlines.rows"></a>`rows` | `{at : int, file : int, line : int, column : int} list` |  |
| <a name="fld-objectlines.size"></a>`size` | `int` |  |

### <a name="val-objectunit"></a>`objectUnit`

```sml
val objectUnit : {
  order : Binary.order,
  addressSize : int,
  producer : string,
  name : string,
  compDir : string,
  size : int,
  functions : {name : string, start : int, size : int} list
} -> {debugInfo : object_section, debugAbbrev : Word8Vector.vector}
```

`objectUnit {order, addressSize, producer, name, compDir, size, functions}` is the DWARF v4 compilation unit of an object's code, and its abbreviations.

The code has `size` bytes; the unit has a `DW_TAG_subprogram` for each
function, whose `start` is its offset in the code. The places are the
addresses, of `addressSize` bytes, and the offsets of the
abbreviations and of the line program, of 4.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-objectunit.order"></a>`order` | `Binary.order` |  |
| <a name="fld-objectunit.addresssize"></a>`addressSize` | `int` |  |
| <a name="fld-objectunit.producer"></a>`producer` | `string` |  |
| <a name="fld-objectunit.name"></a>`name` | `string` |  |
| <a name="fld-objectunit.compdir"></a>`compDir` | `string` |  |
| <a name="fld-objectunit.size"></a>`size` | `int` |  |
| <a name="fld-objectunit.functions"></a>`functions` | `{name : string, start : int, size : int} list` |  |

### <a name="val-objectframes"></a>`objectFrames`

```sml
val objectFrames : {
  returnAddress : int,
  rules : cfi_op list list,
  functions : {rule : int, start : int, size : int, ops : cfi_op list} list
} -> object_section
```

`objectFrames {returnAddress, rules, functions}` is the `.eh_frame` of an object's code, but for the zeros that end the section.

A linker puts those after every object's. The return address is in
the register the ABI numbers `returnAddress`: 16 (`rip`) on x86-64, 30
(`x30`) on AArch64. It has a CIE for each
element of `rules`, its instructions that element, and an FDE for each
function, of the CIE that `rule` counts to from 0, its own instructions
`ops`. The places are the functions' starts, each
in 32 bits the distance from its own field. Every record is a multiple
of 8 bytes.

Raises [`BinfmtError.Error`](../sig/BINFMT_ERROR.md#exn-error) where a `rule` is of no CIE.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-objectframes.returnaddress"></a>`returnAddress` | `int` |  |
| <a name="fld-objectframes.rules"></a>`rules` | `cfi_op list list` |  |
| <a name="fld-objectframes.functions"></a>`functions` | `{rule : int, start : int, size : int, ops : cfi_op list} list` |  |

## See also

[`BINFMT_ELF`](../sig/BINFMT_ELF.md), `BINFMT_OBJ`, `BINARY`

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_dwarf\_sig.sml; do not edit.</sub>
