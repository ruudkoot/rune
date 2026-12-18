# signature FORMULA

[Spreadsheet Formulas](../README.md) &rsaquo; Data formats &rsaquo; **FORMULA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 25 of 25 entries documented |
| Tests | not listed |
| Source | [lib/formula/formula\_sig.sml](../../../../lib/formula/formula_sig.sml) |

## Synopsis

```sml
signature FORMULA
structure Formula :> FORMULA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Formula`](../str/Formula.md) | Shared spreadsheet formula lexer, parser, AST, dialect converter, relative address shifter, dependency extractor, and pure-SML evaluator for both ECMA-376 SpreadsheetML ([`ExcelA1`](#con-excela1)) and OASIS OpenFormula ([`OpenFormula`](#con-openformula)). | [lib/formula/formula.sml](../../../../lib/formula/formula.sml) |

Shared spreadsheet formula lexer, parser, AST, dialect converter, relative
address shifter, dependency extractor, and pure-SML evaluator for both
ECMA-376 SpreadsheetML ([`ExcelA1`](#con-excela1)) and OASIS OpenFormula ([`OpenFormula`](#con-openformula)).

Cell coordinates use canonical 0-based indices (`col = 0` is `"A"`,
`row = 0` is row `1`), eliminating the 0-based vs 1-based drift between
`lib/ooxml` and `lib/odf`.

## Interface

<pre>
signature FORMULA =
sig
  datatype <a href="#type-dialect">dialect</a> = <a href="#con-excela1">ExcelA1</a> | <a href="#con-openformula">OpenFormula</a>
  datatype <a href="#type-date_epoch">date_epoch</a> =
      <a href="#con-epochexcel1900">EpochExcel1900</a>
    | <a href="#con-epochexcel1904">EpochExcel1904</a>
    | <a href="#con-epochnulldate">EpochNullDate</a> of CivilDate.t
  type <a href="#type-cell_ref">cell_ref</a> = {
    <a href="#fld-cell_ref.col">col</a> : int,
    <a href="#fld-cell_ref.row">row</a> : int,
    <a href="#fld-cell_ref.colabs">colAbs</a> : bool,
    <a href="#fld-cell_ref.rowabs">rowAbs</a> : bool
  }
  datatype <a href="#type-area_ref">area_ref</a> =
      <a href="#con-singlecell">SingleCell</a> of {<a href="#fld-singlecell.sheet">sheet</a> : string option, <a href="#fld-singlecell.sheetabs">sheetAbs</a> : bool, <a href="#fld-singlecell.endsheet">endSheet</a> : string option, <a href="#fld-singlecell.cell">cell</a> : cell_ref}
    | <a href="#con-cellrange">CellRange</a> of {<a href="#fld-cellrange.sheet">sheet</a> : string option, <a href="#fld-cellrange.sheetabs">sheetAbs</a> : bool, <a href="#fld-cellrange.endsheet">endSheet</a> : string option, <a href="#fld-cellrange.topleft">topLeft</a> : cell_ref, <a href="#fld-cellrange.bottomright">bottomRight</a> : cell_ref}
    | <a href="#con-colrange">ColRange</a> of {<a href="#fld-colrange.sheet">sheet</a> : string option, <a href="#fld-colrange.col1">col1</a> : int, <a href="#fld-colrange.abs1">abs1</a> : bool, <a href="#fld-colrange.col2">col2</a> : int, <a href="#fld-colrange.abs2">abs2</a> : bool}
    | <a href="#con-rowrange">RowRange</a> of {<a href="#fld-rowrange.sheet">sheet</a> : string option, <a href="#fld-rowrange.row1">row1</a> : int, <a href="#fld-rowrange.abs1">abs1</a> : bool, <a href="#fld-rowrange.row2">row2</a> : int, <a href="#fld-rowrange.abs2">abs2</a> : bool}
    | <a href="#con-structref">StructRef</a> of {<a href="#fld-structref.table">table</a> : string option, <a href="#fld-structref.spec">spec</a> : string}
  datatype <a href="#type-formula_error">formula_error</a> =
      <a href="#con-errnull">ErrNull</a> | <a href="#con-errdiv0">ErrDiv0</a> | <a href="#con-errvalue">ErrValue</a> | <a href="#con-errref">ErrRef</a> | <a href="#con-errname">ErrName</a> | <a href="#con-errnum">ErrNum</a> | <a href="#con-errna">ErrNA</a>
    | <a href="#con-errgettingdata">ErrGettingData</a> | <a href="#con-errspill">ErrSpill</a> | <a href="#con-errcalc">ErrCalc</a> | <a href="#con-errcode">ErrCode</a> of int
  datatype <a href="#type-value">value</a> =
      <a href="#con-vempty">VEmpty</a>
    | <a href="#con-vnum">VNum</a> of real
    | <a href="#con-vstr">VStr</a> of string
    | <a href="#con-vbool">VBool</a> of bool
    | <a href="#con-verr">VErr</a> of formula_error
    | <a href="#con-varray">VArray</a> of value list list
  datatype <a href="#type-expr">expr</a> =
      <a href="#con-enum">ENum</a> of real
    | <a href="#con-estr">EStr</a> of string
    | <a href="#con-ebool">EBool</a> of bool
    | <a href="#con-eerr">EErr</a> of formula_error
    | <a href="#con-eref">ERef</a> of area_ref
    | <a href="#con-ename">EName</a> of {<a href="#fld-ename.sheet">sheet</a> : string option, <a href="#fld-ename.name">name</a> : string}
    | <a href="#con-earray">EArray</a> of expr list list
    | <a href="#con-eunary">EUnary</a> of string * expr
    | <a href="#con-ebinary">EBinary</a> of string * expr * expr
    | <a href="#con-epostfix">EPostfix</a> of string * expr
    | <a href="#con-ecall">ECall</a> of string * expr list
    | <a href="#con-emissingarg">EMissingArg</a>
  exception <a href="#exn-formulaerror">FormulaError</a> of {<a href="#fld-formulaerror.offset">offset</a> : int, <a href="#fld-formulaerror.message">message</a> : string}
  type <a href="#type-eval_env">eval_env</a> = {
    <a href="#fld-eval_env.currentsheet">currentSheet</a> : string,
    <a href="#fld-eval_env.currentcell">currentCell</a> : {row : int, col : int},
    <a href="#fld-eval_env.dateepoch">dateEpoch</a> : date_epoch,
    <a href="#fld-eval_env.resolvecell">resolveCell</a> : string * int * int -&gt; value,
    <a href="#fld-eval_env.resolvename">resolveName</a> : string option * string -&gt; expr option,
    <a href="#fld-eval_env.resolvestructref">resolveStructRef</a> : string option * string -&gt; value option
  }
  val <a href="#val-odfdefaultepoch">odfDefaultEpoch</a> : date_epoch
  val <a href="#val-coltoletters">colToLetters</a> : int -&gt; string
  val <a href="#val-letterstocol">lettersToCol</a> : string -&gt; int option
  val <a href="#val-parsea1">parseA1</a> : string -&gt; cell_ref option
  val <a href="#val-formata1">formatA1</a> : cell_ref -&gt; string
  val <a href="#val-parser1c1">parseR1C1</a> : {<a href="#fld-parser1c1.baserow">baseRow</a> : int, <a href="#fld-parser1c1.basecol">baseCol</a> : int} -&gt; string -&gt; cell_ref option
  val <a href="#val-formatr1c1">formatR1C1</a> : {<a href="#fld-formatr1c1.baserow">baseRow</a> : int, <a href="#fld-formatr1c1.basecol">baseCol</a> : int} -&gt; cell_ref -&gt; string
  val <a href="#val-parse">parse</a> : dialect -&gt; string -&gt; expr
  val <a href="#val-tostring">toString</a> : dialect -&gt; expr -&gt; string
  val <a href="#val-shift">shift</a> : {<a href="#fld-shift.drow">dRow</a> : int, <a href="#fld-shift.dcol">dCol</a> : int} -&gt; expr -&gt; expr
  val <a href="#val-referencedareas">referencedAreas</a> : expr -&gt; area_ref list
  val <a href="#val-datetoserial">dateToSerial</a> : date_epoch -&gt; CivilDate.t -&gt; real
  val <a href="#val-serialtodate">serialToDate</a> : date_epoch -&gt; real -&gt; CivilDate.t
  val <a href="#val-eval">eval</a> : eval_env -&gt; expr -&gt; value
  val <a href="#val-errortostring">errorToString</a> : formula_error -&gt; string
  val <a href="#val-parseerror">parseError</a> : string -&gt; formula_error option
end
</pre>

### <a name="type-dialect"></a>`dialect`

```sml
datatype dialect = ExcelA1 | OpenFormula
```

Concrete formula syntax dialect.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-excela1"></a>`ExcelA1` |  |  |
| <a name="con-openformula"></a>`OpenFormula` |  |  |

### <a name="type-date_epoch"></a>`date_epoch`

```sml
datatype date_epoch =
    EpochExcel1900
  | EpochExcel1904
  | EpochNullDate of CivilDate.t
```

Spreadsheet date-serial epoch convention.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-epochexcel1900"></a>`EpochExcel1900` |  | 1899-12-31 with Lotus 1900-02-29 leap-year bug |
| <a name="con-epochexcel1904"></a>`EpochExcel1904` |  | 1904-01-01 |
| <a name="con-epochnulldate"></a>`EpochNullDate` | `CivilDate.t` | ODF `<table:null-date>`, e.g. 1899-12-30 |

### <a name="type-cell_ref"></a>`cell_ref`

```sml
type cell_ref = {
  col : int,
  row : int,
  colAbs : bool,
  rowAbs : bool
}
```

A canonical 0-based worksheet cell coordinate (`col >= 0`, `row >= 0`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell_ref.col"></a>`col` | `int` |  |
| <a name="fld-cell_ref.row"></a>`row` | `int` |  |
| <a name="fld-cell_ref.colabs"></a>`colAbs` | `bool` |  |
| <a name="fld-cell_ref.rowabs"></a>`rowAbs` | `bool` |  |

### <a name="type-area_ref"></a>`area_ref`

```sml
datatype area_ref =
    SingleCell of {sheet : string option, sheetAbs : bool, endSheet : string option, cell : cell_ref}
  | CellRange of {sheet : string option, sheetAbs : bool, endSheet : string option, topLeft : cell_ref, bottomRight : cell_ref}
  | ColRange of {sheet : string option, col1 : int, abs1 : bool, col2 : int, abs2 : bool}
  | RowRange of {sheet : string option, row1 : int, abs1 : bool, row2 : int, abs2 : bool}
  | StructRef of {table : string option, spec : string}
```

Worksheet cell, range, 3D sheet range, full row/column, or structured table reference.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-singlecell"></a>`SingleCell` | `{sheet : string option, sheetAbs : bool, endSheet : string option, cell : cell_ref}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-singlecell.sheet"></a>`sheet` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-singlecell.sheetabs"></a>`sheetAbs` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-singlecell.endsheet"></a>`endSheet` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-singlecell.cell"></a>`cell` | `cell_ref` |  |
| <a name="con-cellrange"></a>`CellRange` | `{sheet : string option, sheetAbs : bool, endSheet : string option, topLeft : cell_ref, bottomRight : cell_ref}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cellrange.sheet"></a>`sheet` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cellrange.sheetabs"></a>`sheetAbs` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cellrange.endsheet"></a>`endSheet` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cellrange.topleft"></a>`topLeft` | `cell_ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cellrange.bottomright"></a>`bottomRight` | `cell_ref` |  |
| <a name="con-colrange"></a>`ColRange` | `{sheet : string option, col1 : int, abs1 : bool, col2 : int, abs2 : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colrange.sheet"></a>`sheet` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colrange.col1"></a>`col1` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colrange.abs1"></a>`abs1` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colrange.col2"></a>`col2` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-colrange.abs2"></a>`abs2` | `bool` |  |
| <a name="con-rowrange"></a>`RowRange` | `{sheet : string option, row1 : int, abs1 : bool, row2 : int, abs2 : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rowrange.sheet"></a>`sheet` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rowrange.row1"></a>`row1` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rowrange.abs1"></a>`abs1` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rowrange.row2"></a>`row2` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rowrange.abs2"></a>`abs2` | `bool` |  |
| <a name="con-structref"></a>`StructRef` | `{table : string option, spec : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-structref.table"></a>`table` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-structref.spec"></a>`spec` | `string` |  |

### <a name="type-formula_error"></a>`formula_error`

```sml
datatype formula_error =
    ErrNull | ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA
  | ErrGettingData | ErrSpill | ErrCalc | ErrCode of int
```

Standard spreadsheet evaluation errors.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-errnull"></a>`ErrNull` |  |  |
| <a name="con-errdiv0"></a>`ErrDiv0` |  |  |
| <a name="con-errvalue"></a>`ErrValue` |  |  |
| <a name="con-errref"></a>`ErrRef` |  |  |
| <a name="con-errname"></a>`ErrName` |  |  |
| <a name="con-errnum"></a>`ErrNum` |  |  |
| <a name="con-errna"></a>`ErrNA` |  |  |
| <a name="con-errgettingdata"></a>`ErrGettingData` |  |  |
| <a name="con-errspill"></a>`ErrSpill` |  |  |
| <a name="con-errcalc"></a>`ErrCalc` |  |  |
| <a name="con-errcode"></a>`ErrCode` | `int` |  |

### <a name="type-value"></a>`value`

```sml
datatype value =
    VEmpty
  | VNum of real
  | VStr of string
  | VBool of bool
  | VErr of formula_error
  | VArray of value list list
```

Runtime value produced by formula evaluation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vempty"></a>`VEmpty` |  |  |
| <a name="con-vnum"></a>`VNum` | `real` |  |
| <a name="con-vstr"></a>`VStr` | `string` |  |
| <a name="con-vbool"></a>`VBool` | `bool` |  |
| <a name="con-verr"></a>`VErr` | `formula_error` |  |
| <a name="con-varray"></a>`VArray` | `value list list` |  |

### <a name="type-expr"></a>`expr`

```sml
datatype expr =
    ENum of real
  | EStr of string
  | EBool of bool
  | EErr of formula_error
  | ERef of area_ref
  | EName of {sheet : string option, name : string}
  | EArray of expr list list
  | EUnary of string * expr
  | EBinary of string * expr * expr
  | EPostfix of string * expr
  | ECall of string * expr list
  | EMissingArg
```

Dialect-independent spreadsheet formula abstract syntax tree.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-enum"></a>`ENum` | `real` |  |
| <a name="con-estr"></a>`EStr` | `string` |  |
| <a name="con-ebool"></a>`EBool` | `bool` |  |
| <a name="con-eerr"></a>`EErr` | `formula_error` |  |
| <a name="con-eref"></a>`ERef` | `area_ref` |  |
| <a name="con-ename"></a>`EName` | `{sheet : string option, name : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ename.sheet"></a>`sheet` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ename.name"></a>`name` | `string` |  |
| <a name="con-earray"></a>`EArray` | `expr list list` |  |
| <a name="con-eunary"></a>`EUnary` | `string * expr` |  |
| <a name="con-ebinary"></a>`EBinary` | `string * expr * expr` |  |
| <a name="con-epostfix"></a>`EPostfix` | `string * expr` |  |
| <a name="con-ecall"></a>`ECall` | `string * expr list` |  |
| <a name="con-emissingarg"></a>`EMissingArg` |  |  |

### <a name="exn-formulaerror"></a>`FormulaError`

```sml
exception FormulaError of {offset : int, message : string}
```

Raised on lexical or syntactic formula errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formulaerror.offset"></a>`offset` | `int` |  |
| <a name="fld-formulaerror.message"></a>`message` | `string` |  |

### <a name="type-eval_env"></a>`eval_env`

```sml
type eval_env = {
  currentSheet : string,
  currentCell : {row : int, col : int},
  dateEpoch : date_epoch,
  resolveCell : string * int * int -> value,
  resolveName : string option * string -> expr option,
  resolveStructRef : string option * string -> value option
}
```

Pure evaluation context for [`eval`](#val-eval).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eval_env.currentsheet"></a>`currentSheet` | `string` |  |
| <a name="fld-eval_env.currentcell"></a>`currentCell` | `{row : int, col : int}` |  |
| <a name="fld-eval_env.dateepoch"></a>`dateEpoch` | `date_epoch` |  |
| <a name="fld-eval_env.resolvecell"></a>`resolveCell` | `string * int * int -> value` |  |
| <a name="fld-eval_env.resolvename"></a>`resolveName` | `string option * string -> expr option` |  |
| <a name="fld-eval_env.resolvestructref"></a>`resolveStructRef` | `string option * string -> value option` |  |

### <a name="val-odfdefaultepoch"></a>`odfDefaultEpoch`

```sml
val odfDefaultEpoch : date_epoch
```

Standard ODF default null-date epoch (`1899-12-30`, no Lotus 1900 bug).

### <a name="val-coltoletters"></a>`colToLetters`

```sml
val colToLetters : int -> string
```

`colToLetters col` converts 0-based column index `col` to letters (`0 -> "A"`, `26 -> "AA"`).

**Example** `Formula.colToLetters 0 = "A" andalso Formula.colToLetters 26 = "AA"`

### <a name="val-letterstocol"></a>`lettersToCol`

```sml
val lettersToCol : string -> int option
```

`lettersToCol s` parses column letters into a 0-based column index.

**Example** `Formula.lettersToCol "AA" = SOME 26`

### <a name="val-parsea1"></a>`parseA1`

```sml
val parseA1 : string -> cell_ref option
```

`parseA1 s` parses an A1 cell reference into a 0-based [`cell_ref`](#type-cell_ref).

### <a name="val-formata1"></a>`formatA1`

```sml
val formatA1 : cell_ref -> string
```

`formatA1 ref` formats a 0-based [`cell_ref`](#type-cell_ref) in A1 notation.

### <a name="val-parser1c1"></a>`parseR1C1`

```sml
val parseR1C1 : {baseRow : int, baseCol : int} -> string -> cell_ref option
```

`parseR1C1 {baseRow, baseCol} s` resolves an R1C1 reference relative to `(baseRow, baseCol)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-parser1c1.baserow"></a>`baseRow` | `int` |  |
| <a name="fld-parser1c1.basecol"></a>`baseCol` | `int` |  |

### <a name="val-formatr1c1"></a>`formatR1C1`

```sml
val formatR1C1 : {baseRow : int, baseCol : int} -> cell_ref -> string
```

`formatR1C1 {baseRow, baseCol} ref` formats `ref` in R1C1 notation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatr1c1.baserow"></a>`baseRow` | `int` |  |
| <a name="fld-formatr1c1.basecol"></a>`baseCol` | `int` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : dialect -> string -> expr
```

`parse dialect src` parses a formula in `dialect` ([`ExcelA1`](#con-excela1) or [`OpenFormula`](#con-openformula)).

**Example** `Formula.toString Formula.ExcelA1 (Formula.parse Formula.ExcelA1 "SUM(A1:A10) + 1") = "SUM(A1:A10)+1"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : dialect -> expr -> string
```

`toString dialect e` serializes `e` into canonical `dialect` syntax.

### <a name="val-shift"></a>`shift`

```sml
val shift : {dRow : int, dCol : int} -> expr -> expr
```

`shift {dRow, dCol} e` translates all non-absolute cell references in `e` by `(dRow, dCol)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shift.drow"></a>`dRow` | `int` |  |
| <a name="fld-shift.dcol"></a>`dCol` | `int` |  |

### <a name="val-referencedareas"></a>`referencedAreas`

```sml
val referencedAreas : expr -> area_ref list
```

`referencedAreas e` returns all [`area_ref`](#type-area_ref)s referenced in `e`.

### <a name="val-datetoserial"></a>`dateToSerial`

```sml
val dateToSerial : date_epoch -> CivilDate.t -> real
```

`dateToSerial epoch d` converts civil date `d` to a spreadsheet day serial under `epoch`.

### <a name="val-serialtodate"></a>`serialToDate`

```sml
val serialToDate : date_epoch -> real -> CivilDate.t
```

`serialToDate epoch serial` converts a spreadsheet day serial back to a civil date.

### <a name="val-eval"></a>`eval`

```sml
val eval : eval_env -> expr -> value
```

`eval env e` evaluates `e` under `env`.

### <a name="val-errortostring"></a>`errorToString`

```sml
val errorToString : formula_error -> string
```

`errorToString err` formats `err` as `"#DIV/0!"`, `"#N/A"`, etc.

**Example** `Formula.errorToString Formula.ErrDiv0 = "#DIV/0!"`

### <a name="val-parseerror"></a>`parseError`

```sml
val parseError : string -> formula_error option
```

`parseError s` parses a spreadsheet error literal.

---

<sub>Generated by runedoc from lib/formula/formula\_sig.sml; do not edit.</sub>
