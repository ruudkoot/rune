# structure BinfmtDwarf

[Executable, Object, Static Archive, and Debug/Unwind Binary Formats](../README.md) &rsaquo; Compiler and languages &rsaquo; [Structures](../structures.md) &rsaquo; **BinfmtDwarf**

|  |  |
| --- | --- |
| Signature | [`BINFMT_DWARF`](../sig/BINFMT_DWARF.md) |
| Status | required |
| Members | 25 |
| Tests | not listed |
| Source | [lib/binfmt/binfmt\_dwarf.sml](../../../../lib/binfmt/binfmt_dwarf.sml) |

## Synopsis

```sml
structure BinfmtDwarf :> BINFMT_DWARF
```

DWARF v2-v5 .debug\_line, .debug\_info/.debug\_abbrev, and .eh\_frame CFI
decoder, evaluator, and encoder (docs/plans/lib/binfmt.md, M7), the last
of v4, for addresses known or left to a linker (docs/plans/performance/
ir-and-optimization.md, M17).

## Members

What each means is on [`BINFMT_DWARF`](../sig/BINFMT_DWARF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`cfi_op`](../sig/BINFMT_DWARF.md#type-cfi_op) | `CfaAdvanceLoc` &#124; `CfaDefCfa` &#124; `CfaDefCfaRegister` &#124; `CfaDefCfaOffset` &#124; `CfaOffset` &#124; `CfaSameValue` &#124; `CfaRestore` &#124; `CfaNop` &#124; `CfaUndefined` &#124; `CfaDefCfaExpression` &#124; `CfaExpression` &#124; `CfaValExpression` |
| type | [`cie`](../sig/BINFMT_DWARF.md#type-cie) | `{augmentation : string, codeAlign : int, dataAlign : int, fdeEncoding : int, initialOps : cfi_op list, offset : int, retAddrReg : int, version : int}` |
| type | [`compile_unit`](../sig/BINFMT_DWARF.md#type-compile_unit) | `{compDir : string, highPc : IntInf.int, lowPc : IntInf.int, name : string, producer : string, stmtListOffset : IntInf.int option, subprograms : subprogram_die list, version : int}` |
| datatype | [`dw_op`](../sig/BINFMT_DWARF.md#type-dw_op) | `OpConst` &#124; `OpRegister` &#124; `OpPlusConst` &#124; `OpDeref` &#124; `OpDerefSize` &#124; `OpDup` &#124; `OpDrop` &#124; `OpSwap` &#124; `OpAnd` &#124; `OpMinus` &#124; `OpMul` &#124; `OpNeg` &#124; `OpPlus` &#124; `OpShl` &#124; `OpShr` &#124; `OpShra` &#124; `OpEq` &#124; `OpNe` &#124; `OpChoose` |
| type | [`fde`](../sig/BINFMT_DWARF.md#type-fde) | `{cieOffset : int, offset : int, ops : cfi_op list, pcBegin : IntInf.int, pcRange : IntInf.int}` |
| type | [`line_program`](../sig/BINFMT_DWARF.md#type-line_program) | `{directories : string list, files : string list, rows : line_row list, version : int}` |
| type | [`line_row`](../sig/BINFMT_DWARF.md#type-line_row) | `{address : IntInf.int, column : int, endSequence : bool, file : string, isStmt : bool, line : int}` |
| type | [`object_section`](../sig/BINFMT_DWARF.md#type-object_section) | `{bytes : Word8Vector.vector, places : (int * place) list}` |
| datatype | [`place`](../sig/BINFMT_DWARF.md#type-place) | `InCode` &#124; `InLines` &#124; `InAbbrevs` &#124; `InFrames` |
| type | [`subprogram_die`](../sig/BINFMT_DWARF.md#type-subprogram_die) | `{highPc : IntInf.int, lowPc : IntInf.int, name : string}` |
| type | [`unwind_row`](../sig/BINFMT_DWARF.md#type-unwind_row) | `{cfaOffset : int, cfaReg : int, pc : IntInf.int, savedRegs : (int * int) list}` |
| val | [`decodeCompileUnits`](../sig/BINFMT_DWARF.md#val-decodecompileunits) | `{debugAbbrev : Word8Vector.vector, debugInfo : Word8Vector.vector, debugStr : Word8Vector.vector, order : Binary.order} -> compile_unit list` |
| val | [`decodeDebugFrame`](../sig/BINFMT_DWARF.md#val-decodedebugframe) | `{addressSize : int, order : Binary.order} -> Word8Vector.vector -> {cies : cie list, fdes : fde list}` |
| val | [`decodeEhFrame`](../sig/BINFMT_DWARF.md#val-decodeehframe) | `{addressSize : int, order : Binary.order, sectionVaddr : IntInf.int} -> Word8Vector.vector -> {cies : cie list, fdes : fde list}` |
| val | [`decodeLineProgram`](../sig/BINFMT_DWARF.md#val-decodelineprogram) | `{addressSize : int, order : Binary.order} -> Word8Vector.vector -> line_program list` |
| val | [`encodeCompileUnitV4`](../sig/BINFMT_DWARF.md#val-encodecompileunitv4) | `{addressSize : int, cu : compile_unit, order : Binary.order} -> {debugAbbrev : Word8Vector.vector, debugInfo : Word8Vector.vector}` |
| val | [`encodeEhFrameX64`](../sig/BINFMT_DWARF.md#val-encodeehframex64) | `{fdes : {ops : cfi_op list, pcBegin : IntInf.int, pcRange : IntInf.int} list, sectionVaddr : IntInf.int} -> Word8Vector.vector` |
| val | [`encodeLineProgramV4`](../sig/BINFMT_DWARF.md#val-encodelineprogramv4) | `{addressSize : int, directories : string list, endAddress : IntInf.int, files : (string * int) list, order : Binary.order, rows : {address : IntInf.int, column : int, fileIndex : int, isStmt : bool, line : int} list} -> Word8Vector.vector` |
| val | [`evaluateUnwind`](../sig/BINFMT_DWARF.md#val-evaluateunwind) | `cie * fde * IntInf.int -> unwind_row` |
| val | [`expression`](../sig/BINFMT_DWARF.md#val-expression) | `dw_op list -> Word8Vector.vector` |
| val | [`lookupAddress`](../sig/BINFMT_DWARF.md#val-lookupaddress) | `line_program list * IntInf.int -> line_row option` |
| val | [`objectDebugFrames`](../sig/BINFMT_DWARF.md#val-objectdebugframes) | `{functions : {ops : cfi_op list, rule : int, size : int, start : int} list, returnAddress : int, rules : cfi_op list list} -> object_section` |
| val | [`objectFrames`](../sig/BINFMT_DWARF.md#val-objectframes) | `{functions : {ops : cfi_op list, rule : int, size : int, start : int} list, returnAddress : int, rules : cfi_op list list} -> object_section` |
| val | [`objectLines`](../sig/BINFMT_DWARF.md#val-objectlines) | `{addressSize : int, begins : int list, directories : string list, files : (string * int) list, order : Binary.order, rows : {at : int, column : int, file : int, line : int} list, size : int} -> object_section` |
| val | [`objectUnit`](../sig/BINFMT_DWARF.md#val-objectunit) | `{addressSize : int, compDir : string, functions : {name : string, size : int, start : int} list, name : string, order : Binary.order, producer : string, size : int} -> {debugAbbrev : Word8Vector.vector, debugInfo : object_section}` |

---

<sub>Generated by runedoc from lib/binfmt/binfmt\_dwarf.sml; do not edit.</sub>
