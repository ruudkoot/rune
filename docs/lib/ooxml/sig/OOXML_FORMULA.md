# signature OOXML_FORMULA

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_FORMULA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_formula\_sig.sml](../../../../lib/ooxml/ooxml_formula_sig.sml) |

## Synopsis

```sml
signature OOXML_FORMULA
structure OoxmlFormula :> OOXML_FORMULA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlFormula`](../str/OoxmlFormula.md) | ECMA-376 section 18.17 SpreadsheetML formula lexer, parser, AST, A1 \<-\> R1C1 codec, shared-formula shifter, and pure-SML evaluator delegating to shared `lib/formula` (`Formula`). | [lib/ooxml/ooxml\_formula.sml](../../../../lib/ooxml/ooxml_formula.sml) |

ECMA-376 section 18.17 SpreadsheetML formula lexer, parser, AST,
A1 \<-\> R1C1 reference codec, shared-formula relative shifter, dependency
extractor, and pure-SML evaluator over `calendar`, `math`, and `finance`.

## Interface

<pre>
signature OOXML_FORMULA =
sig
  type <a href="#type-cell_ref">cell_ref</a> = {
    <a href="#fld-cell_ref.col">col</a> : int,
    <a href="#fld-cell_ref.row">row</a> : int,
    <a href="#fld-cell_ref.colabs">colAbs</a> : bool,
    <a href="#fld-cell_ref.rowabs">rowAbs</a> : bool
  }
  datatype <a href="#type-area_ref">area_ref</a> =
      <a href="#con-singlecell">SingleCell</a> of {<a href="#fld-singlecell.sheet">sheet</a> : string option, <a href="#fld-singlecell.endsheet">endSheet</a> : string option, <a href="#fld-singlecell.cell">cell</a> : cell_ref}
    | <a href="#con-cellrange">CellRange</a> of {<a href="#fld-cellrange.sheet">sheet</a> : string option, <a href="#fld-cellrange.endsheet">endSheet</a> : string option, <a href="#fld-cellrange.topleft">topLeft</a> : cell_ref, <a href="#fld-cellrange.bottomright">bottomRight</a> : cell_ref}
    | <a href="#con-colrange">ColRange</a> of {<a href="#fld-colrange.sheet">sheet</a> : string option, <a href="#fld-colrange.col1">col1</a> : int, <a href="#fld-colrange.abs1">abs1</a> : bool, <a href="#fld-colrange.col2">col2</a> : int, <a href="#fld-colrange.abs2">abs2</a> : bool}
    | <a href="#con-rowrange">RowRange</a> of {<a href="#fld-rowrange.sheet">sheet</a> : string option, <a href="#fld-rowrange.row1">row1</a> : int, <a href="#fld-rowrange.abs1">abs1</a> : bool, <a href="#fld-rowrange.row2">row2</a> : int, <a href="#fld-rowrange.abs2">abs2</a> : bool}
    | <a href="#con-structref">StructRef</a> of {<a href="#fld-structref.table">table</a> : string option, <a href="#fld-structref.spec">spec</a> : string}
  datatype <a href="#type-excel_error">excel_error</a> =
      <a href="#con-errnull">ErrNull</a> | <a href="#con-errdiv0">ErrDiv0</a> | <a href="#con-errvalue">ErrValue</a> | <a href="#con-errref">ErrRef</a> | <a href="#con-errname">ErrName</a> | <a href="#con-errnum">ErrNum</a> | <a href="#con-errna">ErrNA</a>
    | <a href="#con-errgettingdata">ErrGettingData</a> | <a href="#con-errspill">ErrSpill</a> | <a href="#con-errcalc">ErrCalc</a>
  datatype <a href="#type-value">value</a> =
      <a href="#con-vempty">VEmpty</a>
    | <a href="#con-vnum">VNum</a> of real
    | <a href="#con-vstr">VStr</a> of string
    | <a href="#con-vbool">VBool</a> of bool
    | <a href="#con-verr">VErr</a> of excel_error
    | <a href="#con-varray">VArray</a> of value list list
  datatype <a href="#type-expr">expr</a> =
      <a href="#con-enum">ENum</a> of real
    | <a href="#con-estr">EStr</a> of string
    | <a href="#con-ebool">EBool</a> of bool
    | <a href="#con-eerr">EErr</a> of excel_error
    | <a href="#con-eref">ERef</a> of area_ref
    | <a href="#con-ename">EName</a> of {<a href="#fld-ename.sheet">sheet</a> : string option, <a href="#fld-ename.name">name</a> : string}
    | <a href="#con-earray">EArray</a> of expr list list
    | <a href="#con-eunary">EUnary</a> of string * expr
    | <a href="#con-ebinary">EBinary</a> of string * expr * expr
    | <a href="#con-epostfix">EPostfix</a> of string * expr
    | <a href="#con-ecall">ECall</a> of string * expr list
    | <a href="#con-emissingarg">EMissingArg</a>
  exception <a href="#exn-formulaerror">FormulaError</a> of {<a href="#fld-formulaerror.offset">offset</a> : int, <a href="#fld-formulaerror.message">message</a> : string}
  val <a href="#val-coltoletters">colToLetters</a> : int -&gt; string
  val <a href="#val-letterstocol">lettersToCol</a> : string -&gt; int option
  val <a href="#val-parsea1">parseA1</a> : string -&gt; cell_ref option
  val <a href="#val-formata1">formatA1</a> : cell_ref -&gt; string
  val <a href="#val-parser1c1">parseR1C1</a> : {<a href="#fld-parser1c1.baserow">baseRow</a> : int, <a href="#fld-parser1c1.basecol">baseCol</a> : int} -&gt; string -&gt; cell_ref option
  val <a href="#val-formatr1c1">formatR1C1</a> : {<a href="#fld-formatr1c1.baserow">baseRow</a> : int, <a href="#fld-formatr1c1.basecol">baseCol</a> : int} -&gt; cell_ref -&gt; string
  val <a href="#val-parse">parse</a> : string -&gt; expr
  val <a href="#val-tostring">toString</a> : expr -&gt; string
  val <a href="#val-shift">shift</a> : {<a href="#fld-shift.drow">dRow</a> : int, <a href="#fld-shift.dcol">dCol</a> : int} -&gt; expr -&gt; expr
  val <a href="#val-referencedareas">referencedAreas</a> : expr -&gt; area_ref list
  type <a href="#type-eval_env">eval_env</a> = {
    <a href="#fld-eval_env.currentsheet">currentSheet</a> : string,
    <a href="#fld-eval_env.currentcell">currentCell</a> : {row : int, col : int},
    <a href="#fld-eval_env.datesystem">dateSystem</a> : OoxmlNumFmt.date_system,
    <a href="#fld-eval_env.resolvecell">resolveCell</a> : string * int * int -&gt; value,
    <a href="#fld-eval_env.resolvename">resolveName</a> : string option * string -&gt; expr option,
    <a href="#fld-eval_env.resolvestructref">resolveStructRef</a> : string option * string -&gt; value option
  }
  val <a href="#val-eval">eval</a> : eval_env -&gt; expr -&gt; value
  val <a href="#val-errortostring">errorToString</a> : excel_error -&gt; string
  val <a href="#val-parseerror">parseError</a> : string -&gt; excel_error option
end
</pre>

### <a name="type-cell_ref"></a>`cell_ref`

```sml
type cell_ref = {
  col : int,
  row : int,
  colAbs : bool,
  rowAbs : bool
}
```

A single worksheet cell coordinate (`col` 0-based `A=0..XFD=16383`, `row` 0-based `1=0..1048575`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell_ref.col"></a>`col` | `int` |  |
| <a name="fld-cell_ref.row"></a>`row` | `int` |  |
| <a name="fld-cell_ref.colabs"></a>`colAbs` | `bool` |  |
| <a name="fld-cell_ref.rowabs"></a>`rowAbs` | `bool` |  |

### <a name="type-area_ref"></a>`area_ref`

```sml
datatype area_ref =
    SingleCell of {sheet : string option, endSheet : string option, cell : cell_ref}
  | CellRange of {sheet : string option, endSheet : string option, topLeft : cell_ref, bottomRight : cell_ref}
  | ColRange of {sheet : string option, col1 : int, abs1 : bool, col2 : int, abs2 : bool}
  | RowRange of {sheet : string option, row1 : int, abs1 : bool, row2 : int, abs2 : bool}
  | StructRef of {table : string option, spec : string}
```

Worksheet cell, range, 3D sheet range, full row/column, or structured table reference.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-singlecell"></a>`SingleCell` | `{sheet : string option, endSheet : string option, cell : cell_ref}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-singlecell.sheet"></a>`sheet` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-singlecell.endsheet"></a>`endSheet` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-singlecell.cell"></a>`cell` | `cell_ref` |  |
| <a name="con-cellrange"></a>`CellRange` | `{sheet : string option, endSheet : string option, topLeft : cell_ref, bottomRight : cell_ref}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cellrange.sheet"></a>`sheet` | `string option` |  |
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

### <a name="type-excel_error"></a>`excel_error`

```sml
datatype excel_error =
    ErrNull | ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA
  | ErrGettingData | ErrSpill | ErrCalc
```

Standard Excel / OOXML error literals.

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

### <a name="type-value"></a>`value`

```sml
datatype value =
    VEmpty
  | VNum of real
  | VStr of string
  | VBool of bool
  | VErr of excel_error
  | VArray of value list list
```

Runtime value produced by formula evaluation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vempty"></a>`VEmpty` |  |  |
| <a name="con-vnum"></a>`VNum` | `real` |  |
| <a name="con-vstr"></a>`VStr` | `string` |  |
| <a name="con-vbool"></a>`VBool` | `bool` |  |
| <a name="con-verr"></a>`VErr` | `excel_error` |  |
| <a name="con-varray"></a>`VArray` | `value list list` |  |

### <a name="type-expr"></a>`expr`

```sml
datatype expr =
    ENum of real
  | EStr of string
  | EBool of bool
  | EErr of excel_error
  | ERef of area_ref
  | EName of {sheet : string option, name : string}
  | EArray of expr list list
  | EUnary of string * expr
  | EBinary of string * expr * expr
  | EPostfix of string * expr
  | ECall of string * expr list
  | EMissingArg
```

ECMA-376 section 18.17 formula abstract syntax tree.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-enum"></a>`ENum` | `real` |  |
| <a name="con-estr"></a>`EStr` | `string` |  |
| <a name="con-ebool"></a>`EBool` | `bool` |  |
| <a name="con-eerr"></a>`EErr` | `excel_error` |  |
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

Raised on formula syntax errors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formulaerror.offset"></a>`offset` | `int` |  |
| <a name="fld-formulaerror.message"></a>`message` | `string` |  |

### <a name="val-coltoletters"></a>`colToLetters`

```sml
val colToLetters : int -> string
```

`colToLetters col` converts 0-based column index `col` to Excel letters (`0 -> "A"`, `26 -> "AA"`, `16383 -> "XFD"`).

**Example** `colToLetters 0 = "A" andalso colToLetters 26 = "AA" andalso colToLetters 16383 = "XFD"`

### <a name="val-letterstocol"></a>`lettersToCol`

```sml
val lettersToCol : string -> int option
```

`lettersToCol s` parses Excel column letters to a 0-based column index.

**Example** `lettersToCol "XFD" = SOME 16383`

### <a name="val-parsea1"></a>`parseA1`

```sml
val parseA1 : string -> cell_ref option
```

`parseA1 s` parses an A1 cell reference such as `"$B$12"` or `"AA1"`.

### <a name="val-formata1"></a>`formatA1`

```sml
val formatA1 : cell_ref -> string
```

`formatA1 ref` formats `ref` in A1 notation.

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

`formatR1C1 {baseRow, baseCol} ref` formats `ref` in R1C1 notation relative to `(baseRow, baseCol)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-formatr1c1.baserow"></a>`baseRow` | `int` |  |
| <a name="fld-formatr1c1.basecol"></a>`baseCol` | `int` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> expr
```

`parse s` parses an ECMA-376 formula string (with or without leading `'='`) into [`expr`](#type-expr).

**Example** `toString (parse "SUM(A1:A10) + 1") = "SUM(A1:A10)+1"`

### <a name="val-tostring"></a>`toString`

```sml
val toString : expr -> string
```

`toString e` serializes `e` into a canonical Excel formula string (without leading `'='`).

### <a name="val-shift"></a>`shift`

```sml
val shift : {dRow : int, dCol : int} -> expr -> expr
```

`shift {dRow, dCol} e` translates all relative cell references in `e` by `(dRow, dCol)` (shared-formula expansion).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shift.drow"></a>`dRow` | `int` |  |
| <a name="fld-shift.dcol"></a>`dCol` | `int` |  |

### <a name="val-referencedareas"></a>`referencedAreas`

```sml
val referencedAreas : expr -> area_ref list
```

`referencedAreas e` returns all [`area_ref`](#type-area_ref)s referenced inside `e`.

### <a name="type-eval_env"></a>`eval_env`

```sml
type eval_env = {
  currentSheet : string,
  currentCell : {row : int, col : int},
  dateSystem : OoxmlNumFmt.date_system,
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
| <a name="fld-eval_env.datesystem"></a>`dateSystem` | `OoxmlNumFmt.date_system` |  |
| <a name="fld-eval_env.resolvecell"></a>`resolveCell` | `string * int * int -> value` |  |
| <a name="fld-eval_env.resolvename"></a>`resolveName` | `string option * string -> expr option` |  |
| <a name="fld-eval_env.resolvestructref"></a>`resolveStructRef` | `string option * string -> value option` |  |

### <a name="val-eval"></a>`eval`

```sml
val eval : eval_env -> expr -> value
```

`eval env e` evaluates `e` under `env`.

### <a name="val-errortostring"></a>`errorToString`

```sml
val errorToString : excel_error -> string
```

`errorToString err` returns the Excel literal (`"#DIV/0!"`, `"#N/A"`, etc.).

### <a name="val-parseerror"></a>`parseError`

```sml
val parseError : string -> excel_error option
```

`parseError s` parses an Excel error literal.

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_formula\_sig.sml; do not edit.</sub>
