# signature ODF_FORMULA

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; **ODF_FORMULA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/odf/odf\_formula\_sig.sml](../../../../lib/odf/odf_formula_sig.sml) |

## Synopsis

```sml
signature ODF_FORMULA
structure OdfFormula :> ODF_FORMULA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfFormula`](../str/OdfFormula.md) | OASIS ODF Part 4 OpenFormula (of:=...) lexer, parser, AST, serializer, relative shifter, Excel A1 bridge, and pure-SML evaluator delegating to shared `lib/formula` (`Formula`). | [lib/odf/odf\_formula.sml](../../../../lib/odf/odf_formula.sml) |

OASIS ODF Part 4 Recalculated Formula (OpenFormula `of:=...`) lexer, parser,
AST, serializer, relative address shifter, Excel A1 syntax converter, and
pure-SML evaluator with configurable `<table:null-date>`.

## Interface

<pre>
signature ODF_FORMULA =
sig
  type <a href="#type-cell_ref">cell_ref</a> = {
    <a href="#fld-cell_ref.sheet">sheet</a> : string option,
    <a href="#fld-cell_ref.sheetabs">sheetAbs</a> : bool,
    <a href="#fld-cell_ref.col">col</a> : int,
    <a href="#fld-cell_ref.row">row</a> : int,
    <a href="#fld-cell_ref.colabs">colAbs</a> : bool,
    <a href="#fld-cell_ref.rowabs">rowAbs</a> : bool
  }
  datatype <a href="#type-area_ref">area_ref</a> =
      <a href="#con-singlecell">SingleCell</a> of cell_ref
    | <a href="#con-cellrange">CellRange</a> of {<a href="#fld-cellrange.topleft">topLeft</a> : cell_ref, <a href="#fld-cellrange.bottomright">bottomRight</a> : cell_ref}
  datatype <a href="#type-formula_error">formula_error</a> =
      <a href="#con-errdiv0">ErrDiv0</a> | <a href="#con-errvalue">ErrValue</a> | <a href="#con-errref">ErrRef</a> | <a href="#con-errname">ErrName</a> | <a href="#con-errnum">ErrNum</a> | <a href="#con-errna">ErrNA</a> | <a href="#con-errnull">ErrNull</a> | <a href="#con-errcode">ErrCode</a> of int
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
    | <a href="#con-ename">EName</a> of string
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
    <a href="#fld-eval_env.nulldate">nullDate</a> : CivilDate.t,
    <a href="#fld-eval_env.resolvecell">resolveCell</a> : string * int * int -&gt; value,
    <a href="#fld-eval_env.resolvename">resolveName</a> : string -&gt; expr option
  }
  val <a href="#val-defaultnulldate">defaultNullDate</a> : CivilDate.t
  val <a href="#val-coltoletters">colToLetters</a> : int -&gt; string
  val <a href="#val-letterstocol">lettersToCol</a> : string -&gt; int option
  val <a href="#val-parse">parse</a> : string -&gt; expr
  val <a href="#val-tostring">toString</a> : expr -&gt; string
  val <a href="#val-toexcela1">toExcelA1</a> : expr -&gt; string
  val <a href="#val-fromexcela1">fromExcelA1</a> : string -&gt; expr
  val <a href="#val-shift">shift</a> : {<a href="#fld-shift.drow">dRow</a> : int, <a href="#fld-shift.dcol">dCol</a> : int} -&gt; expr -&gt; expr
  val <a href="#val-eval">eval</a> : eval_env -&gt; expr -&gt; value
  val <a href="#val-datetoserial">dateToSerial</a> : CivilDate.t -&gt; CivilDate.t -&gt; real
  val <a href="#val-serialtodate">serialToDate</a> : CivilDate.t -&gt; real -&gt; CivilDate.t
  val <a href="#val-errortostring">errorToString</a> : formula_error -&gt; string
end
</pre>

### <a name="type-cell_ref"></a>`cell_ref`

```sml
type cell_ref = {
  sheet : string option,
  sheetAbs : bool,
  col : int,
  row : int,
  colAbs : bool,
  rowAbs : bool
}
```

A 1-based cell reference with optional sheet name and absolute flags.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell_ref.sheet"></a>`sheet` | `string option` |  |
| <a name="fld-cell_ref.sheetabs"></a>`sheetAbs` | `bool` |  |
| <a name="fld-cell_ref.col"></a>`col` | `int` |  |
| <a name="fld-cell_ref.row"></a>`row` | `int` |  |
| <a name="fld-cell_ref.colabs"></a>`colAbs` | `bool` |  |
| <a name="fld-cell_ref.rowabs"></a>`rowAbs` | `bool` |  |

### <a name="type-area_ref"></a>`area_ref`

```sml
datatype area_ref =
    SingleCell of cell_ref
  | CellRange of {topLeft : cell_ref, bottomRight : cell_ref}
```

Single cell or rectangular range reference.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-singlecell"></a>`SingleCell` | `cell_ref` |  |
| <a name="con-cellrange"></a>`CellRange` | `{topLeft : cell_ref, bottomRight : cell_ref}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cellrange.topleft"></a>`topLeft` | `cell_ref` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cellrange.bottomright"></a>`bottomRight` | `cell_ref` |  |

### <a name="type-formula_error"></a>`formula_error`

```sml
datatype formula_error =
    ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA | ErrNull | ErrCode of int
```

OpenFormula evaluation error values.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-errdiv0"></a>`ErrDiv0` |  |  |
| <a name="con-errvalue"></a>`ErrValue` |  |  |
| <a name="con-errref"></a>`ErrRef` |  |  |
| <a name="con-errname"></a>`ErrName` |  |  |
| <a name="con-errnum"></a>`ErrNum` |  |  |
| <a name="con-errna"></a>`ErrNA` |  |  |
| <a name="con-errnull"></a>`ErrNull` |  |  |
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

OpenFormula runtime value.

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
  | EName of string
  | EArray of expr list list
  | EUnary of string * expr
  | EBinary of string * expr * expr
  | EPostfix of string * expr
  | ECall of string * expr list
  | EMissingArg
```

OpenFormula expression AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-enum"></a>`ENum` | `real` |  |
| <a name="con-estr"></a>`EStr` | `string` |  |
| <a name="con-ebool"></a>`EBool` | `bool` |  |
| <a name="con-eerr"></a>`EErr` | `formula_error` |  |
| <a name="con-eref"></a>`ERef` | `area_ref` |  |
| <a name="con-ename"></a>`EName` | `string` |  |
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

Raised on lexical or syntactic errors in OpenFormula or Excel A1 formulas.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formulaerror.offset"></a>`offset` | `int` |  |
| <a name="fld-formulaerror.message"></a>`message` | `string` |  |

### <a name="type-eval_env"></a>`eval_env`

```sml
type eval_env = {
  currentSheet : string,
  currentCell : {row : int, col : int},
  nullDate : CivilDate.t,
  resolveCell : string * int * int -> value,
  resolveName : string -> expr option
}
```

Evaluation environment with configurable ODF `<table:null-date>` (`1899-12-30` default, no Lotus bug).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eval_env.currentsheet"></a>`currentSheet` | `string` |  |
| <a name="fld-eval_env.currentcell"></a>`currentCell` | `{row : int, col : int}` |  |
| <a name="fld-eval_env.nulldate"></a>`nullDate` | `CivilDate.t` |  |
| <a name="fld-eval_env.resolvecell"></a>`resolveCell` | `string * int * int -> value` |  |
| <a name="fld-eval_env.resolvename"></a>`resolveName` | `string -> expr option` |  |

### <a name="val-defaultnulldate"></a>`defaultNullDate`

```sml
val defaultNullDate : CivilDate.t
```

ODF default null-date epoch (`1899-12-30`, no Lotus 1900 leap-year bug).

**Example** `CivilDate.toYmd defaultNullDate = {year = 1899, month = 12, day = 30}`

### <a name="val-coltoletters"></a>`colToLetters`

```sml
val colToLetters : int -> string
```

`colToLetters col` converts 1-based column index to A1 letters (`1 -> "A"`, `27 -> "AA"`).

**Example** `colToLetters 1 = "A" andalso colToLetters 27 = "AA"`

### <a name="val-letterstocol"></a>`lettersToCol`

```sml
val lettersToCol : string -> int option
```

`lettersToCol s` parses A1 column letters into a 1-based column index.

**Example** `lettersToCol "AA" = SOME 27`

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> expr
```

`parse src` parses an OpenFormula string (with optional `of:=` or `=` prefix).

**Example** `case parse "of:=SUM([.A1:.A3])" of ECall ("SUM", [_]) => true | _ => false`

### <a name="val-tostring"></a>`toString`

```sml
val toString : expr -> string
```

`toString e` serializes `e` into canonical OpenFormula syntax (`of:=...`).

**Example** `toString (parse "of:=SUM([.A1:.B2])") = "of:=SUM([.A1:.B2])"`

### <a name="val-toexcela1"></a>`toExcelA1`

```sml
val toExcelA1 : expr -> string
```

`toExcelA1 e` converts an OpenFormula AST into Excel A1 formula syntax (without leading `=`).

**Example** `toExcelA1 (parse "of:=SUM([.A1:.A5];10)") = "SUM(A1:A5,10)"`

### <a name="val-fromexcela1"></a>`fromExcelA1`

```sml
val fromExcelA1 : string -> expr
```

`fromExcelA1 src` parses an Excel A1 formula (with optional leading `=`) into an OpenFormula AST.

**Example** `toString (fromExcelA1 "SUM(A1:B2, 5)") = "of:=SUM([.A1:.B2];5)"`

### <a name="val-shift"></a>`shift`

```sml
val shift : {dRow : int, dCol : int} -> expr -> expr
```

`shift {dRow, dCol} e` shifts all non-absolute cell references in `e` by `(dRow, dCol)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shift.drow"></a>`dRow` | `int` |  |
| <a name="fld-shift.dcol"></a>`dCol` | `int` |  |

### <a name="val-eval"></a>`eval`

```sml
val eval : eval_env -> expr -> value
```

`eval env e` evaluates OpenFormula expression `e` under `env`.

**Example** `case eval {currentSheet = "Sheet1", currentCell = {row = 1, col = 1}, nullDate = defaultNullDate, resolveCell = fn _ => VEmpty, resolveName = fn _ => NONE} (parse "of:=1+2*3") of VNum r => Real.== (r, 7.0) | _ => false`

### <a name="val-datetoserial"></a>`dateToSerial`

```sml
val dateToSerial : CivilDate.t -> CivilDate.t -> real
```

`dateToSerial nullDate d` converts civil date `d` to an ODF day serial relative to `nullDate`.

### <a name="val-serialtodate"></a>`serialToDate`

```sml
val serialToDate : CivilDate.t -> real -> CivilDate.t
```

`serialToDate nullDate serial` converts an ODF day serial back to a [`CivilDate.t`](../../calendar/sig/CIVIL_DATE.md#type-t).

### <a name="val-errortostring"></a>`errorToString`

```sml
val errorToString : formula_error -> string
```

`errorToString e` formats a [`formula_error`](#type-formula_error) as `#DIV/0!`, `#VALUE!`, etc.

**Example** `errorToString ErrDiv0 = "#DIV/0!"`

---

<sub>Generated by runedoc from lib/odf/odf\_formula\_sig.sml; do not edit.</sub>
