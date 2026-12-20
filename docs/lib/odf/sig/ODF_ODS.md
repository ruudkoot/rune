# signature ODF_ODS

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; **ODF_ODS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/odf/odf\_ods\_sig.sml](../../../../lib/odf/odf_ods_sig.sml) |

## Synopsis

```sml
signature ODF_ODS
structure OdfOds :> ODF_ODS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfOds`](../str/OdfOds.md) | OASIS ODF Part 3 Spreadsheets (.ods/.ots/.fods) reader, OpenFormula evaluator with cycle detection, RELAX-NG-valid creator, and surgical updater with automatic repeated-row/col splitting (docs/plans/lib/odf.md, M7-M8). | [lib/odf/odf\_ods.sml](../../../../lib/odf/odf_ods.sml) |

OASIS ODF Part 3 Spreadsheets (`.ods`, `.ots`, `.fods`): all 8
`office:value-type`s, bounded repetition defense, `<table:null-date>`,
named expressions, OpenFormula evaluation with cycle detection,
RELAX-NG-valid creation, and lossless surgical updating with automatic
`table:number-rows-repeated` / `table:number-columns-repeated` splitting.

## Contents

[Reading &amp; Evaluation](#reading--evaluation) &middot;
[Creation &amp; Lossless Surgical Editor](#creation--lossless-surgical-editor)

## Interface

<pre>
signature ODF_ODS =
sig
  type <a href="#type-workbook">workbook</a>
  type <a href="#type-editor">editor</a>
  datatype <a href="#type-cell_value">cell_value</a> =
      <a href="#con-cellempty">CellEmpty</a>
    | <a href="#con-cellfloat">CellFloat</a> of real
    | <a href="#con-cellpercentage">CellPercentage</a> of real
    | <a href="#con-cellcurrency">CellCurrency</a> of {<a href="#fld-cellcurrency.amount">amount</a> : real, <a href="#fld-cellcurrency.currency">currency</a> : string}
    | <a href="#con-celldate">CellDate</a> of string
    | <a href="#con-celltime">CellTime</a> of DateTime.duration
    | <a href="#con-cellbool">CellBool</a> of bool
    | <a href="#con-cellstring">CellString</a> of string
  type <a href="#type-cell">cell</a> = {
    <a href="#fld-cell.row">row</a> : int,
    <a href="#fld-cell.col">col</a> : int,
    <a href="#fld-cell.value">value</a> : cell_value,
    <a href="#fld-cell.formula">formula</a> : string option,
    <a href="#fld-cell.displaytext">displayText</a> : string,
    <a href="#fld-cell.stylename">styleName</a> : string option,
    <a href="#fld-cell.colspan">colSpan</a> : int,
    <a href="#fld-cell.rowspan">rowSpan</a> : int,
    <a href="#fld-cell.annotation">annotation</a> : string option
  }
  type <a href="#type-sheet_info">sheet_info</a> = {
    <a href="#fld-sheet_info.index">index</a> : int,
    <a href="#fld-sheet_info.name">name</a> : string,
    <a href="#fld-sheet_info.protected">protected</a> : bool
  }
  type <a href="#type-named_expr">named_expr</a> = {
    <a href="#fld-named_expr.name">name</a> : string,
    <a href="#fld-named_expr.expression">expression</a> : string,
    <a href="#fld-named_expr.basecell">baseCell</a> : string option
  }
  type <a href="#type-read_limits">read_limits</a> = {
    <a href="#fld-read_limits.maxexpandedcells">maxExpandedCells</a> : int,
    <a href="#fld-read_limits.maxexpandedrows">maxExpandedRows</a> : int
  }
  val <a href="#val-defaultreadlimits">defaultReadLimits</a> : read_limits
  val <a href="#val-frompackage">fromPackage</a> : OdfPackage.package -&gt; workbook
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; workbook
  val <a href="#val-openfile">openFile</a> : string -&gt; workbook
  val <a href="#val-close">close</a> : workbook -&gt; unit
  val <a href="#val-packageof">packageOf</a> : workbook -&gt; OdfPackage.package
  val <a href="#val-nulldateof">nullDateOf</a> : workbook -&gt; CivilDate.t
  val <a href="#val-sheets">sheets</a> : workbook -&gt; sheet_info list
  val <a href="#val-sheetnames">sheetNames</a> : workbook -&gt; string list
  val <a href="#val-namedexpressions">namedExpressions</a> : workbook -&gt; named_expr list
  val <a href="#val-stylesheet">styleSheet</a> : workbook -&gt; OdfStyle.style_sheet
  val <a href="#val-datastyles">dataStyles</a> : workbook -&gt; OdfDataStyle.registry
  val <a href="#val-readsheetcellswith">readSheetCellsWith</a> : read_limits -&gt; workbook * string -&gt; cell list
  val <a href="#val-readsheetcells">readSheetCells</a> : workbook * string -&gt; cell list
  val <a href="#val-readcell">readCell</a> : workbook * string * int * int -&gt; cell option
  val <a href="#val-evaluatecell">evaluateCell</a> : workbook * string * int * int -&gt; Formula.value
  val <a href="#val-extracttext">extractText</a> : workbook -&gt; string
  val <a href="#val-topretty">toPretty</a> : workbook -&gt; unit Pretty.doc
  val <a href="#val-createeditor">createEditor</a> : {<a href="#fld-createeditor.version">version</a> : OdfNs.odf_version} -&gt; editor
  val <a href="#val-editworkbook">editWorkbook</a> : workbook -&gt; editor
  val <a href="#val-editbytes">editBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-editfile">editFile</a> : string -&gt; editor
  val <a href="#val-closeeditor">closeEditor</a> : editor -&gt; unit
  val <a href="#val-packageeditor">packageEditor</a> : editor -&gt; OdfPackage.editor
  val <a href="#val-addsheet">addSheet</a> : editor -&gt; string -&gt; unit
  val <a href="#val-renamesheet">renameSheet</a> : editor -&gt; {<a href="#fld-renamesheet.from">from</a> : string, <a href="#fld-renamesheet.to">to</a> : string} -&gt; bool
  val <a href="#val-removesheet">removeSheet</a> : editor -&gt; string -&gt; bool
  val <a href="#val-setcell">setCell</a> : editor -&gt; {<a href="#fld-setcell.sheet">sheet</a> : string, <a href="#fld-setcell.row">row</a> : int, <a href="#fld-setcell.col">col</a> : int, <a href="#fld-setcell.value">value</a> : cell_value} -&gt; unit
  val <a href="#val-setformula">setFormula</a> : editor -&gt; {<a href="#fld-setformula.sheet">sheet</a> : string, <a href="#fld-setformula.row">row</a> : int, <a href="#fld-setformula.col">col</a> : int, <a href="#fld-setformula.formula">formula</a> : string, <a href="#fld-setformula.cachedvalue">cachedValue</a> : cell_value option} -&gt; unit
  val <a href="#val-clearcell">clearCell</a> : editor -&gt; {<a href="#fld-clearcell.sheet">sheet</a> : string, <a href="#fld-clearcell.row">row</a> : int, <a href="#fld-clearcell.col">col</a> : int} -&gt; unit
  val <a href="#val-addcomment">addComment</a> : editor -&gt; {<a href="#fld-addcomment.sheet">sheet</a> : string, <a href="#fld-addcomment.row">row</a> : int, <a href="#fld-addcomment.col">col</a> : int, <a href="#fld-addcomment.creator">creator</a> : string, <a href="#fld-addcomment.text">text</a> : string} -&gt; unit
  val <a href="#val-setnamedrange">setNamedRange</a> : editor -&gt; {<a href="#fld-setnamedrange.name">name</a> : string, <a href="#fld-setnamedrange.range">range</a> : string, <a href="#fld-setnamedrange.basecell">baseCell</a> : string} -&gt; unit
  val <a href="#val-recalculate">recalculate</a> : editor -&gt; int
  val <a href="#val-committobytes">commitToBytes</a> : OdfPackage.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : OdfPackage.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : OdfPackage.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-committoflatxml">commitToFlatXml</a> : editor -&gt; Xml.document
end
</pre>

### <a name="type-workbook"></a>`workbook`

```sml
type workbook
```

An opened ODF spreadsheet workbook.

### <a name="type-editor"></a>`editor`

```sml
type editor
```

A mutable lossless surgical edit session over an ODF spreadsheet.

### <a name="type-cell_value"></a>`cell_value`

```sml
datatype cell_value =
    CellEmpty
  | CellFloat of real
  | CellPercentage of real
  | CellCurrency of {amount : real, currency : string}
  | CellDate of string
  | CellTime of DateTime.duration
  | CellBool of bool
  | CellString of string
```

Typed ODF cell value covering all 8 `office:value-type` kinds.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cellempty"></a>`CellEmpty` |  |  |
| <a name="con-cellfloat"></a>`CellFloat` | `real` |  |
| <a name="con-cellpercentage"></a>`CellPercentage` | `real` |  |
| <a name="con-cellcurrency"></a>`CellCurrency` | `{amount : real, currency : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cellcurrency.amount"></a>`amount` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cellcurrency.currency"></a>`currency` | `string` |  |
| <a name="con-celldate"></a>`CellDate` | `string` |  |
| <a name="con-celltime"></a>`CellTime` | `DateTime.duration` |  |
| <a name="con-cellbool"></a>`CellBool` | `bool` |  |
| <a name="con-cellstring"></a>`CellString` | `string` |  |

### <a name="type-cell"></a>`cell`

```sml
type cell = {
  row : int,
  col : int,
  value : cell_value,
  formula : string option,
  displayText : string,
  styleName : string option,
  colSpan : int,
  rowSpan : int,
  annotation : string option
}
```

One parsed spreadsheet cell at 1-based `(row, col)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell.row"></a>`row` | `int` |  |
| <a name="fld-cell.col"></a>`col` | `int` |  |
| <a name="fld-cell.value"></a>`value` | `cell_value` |  |
| <a name="fld-cell.formula"></a>`formula` | `string option` |  |
| <a name="fld-cell.displaytext"></a>`displayText` | `string` |  |
| <a name="fld-cell.stylename"></a>`styleName` | `string option` |  |
| <a name="fld-cell.colspan"></a>`colSpan` | `int` |  |
| <a name="fld-cell.rowspan"></a>`rowSpan` | `int` |  |
| <a name="fld-cell.annotation"></a>`annotation` | `string option` |  |

### <a name="type-sheet_info"></a>`sheet_info`

```sml
type sheet_info = {
  index : int,
  name : string,
  protected : bool
}
```

Sheet metadata summary.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sheet_info.index"></a>`index` | `int` |  |
| <a name="fld-sheet_info.name"></a>`name` | `string` |  |
| <a name="fld-sheet_info.protected"></a>`protected` | `bool` |  |

### <a name="type-named_expr"></a>`named_expr`

```sml
type named_expr = {
  name : string,
  expression : string,
  baseCell : string option
}
```

Named expression or named range (`<table:named-expressions>`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-named_expr.name"></a>`name` | `string` |  |
| <a name="fld-named_expr.expression"></a>`expression` | `string` |  |
| <a name="fld-named_expr.basecell"></a>`baseCell` | `string option` |  |

### <a name="type-read_limits"></a>`read_limits`

```sml
type read_limits = {
  maxExpandedCells : int,
  maxExpandedRows : int
}
```

Limits protecting against 17-billion-cell repetition bombs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-read_limits.maxexpandedcells"></a>`maxExpandedCells` | `int` |  |
| <a name="fld-read_limits.maxexpandedrows"></a>`maxExpandedRows` | `int` |  |

### <a name="val-defaultreadlimits"></a>`defaultReadLimits`

```sml
val defaultReadLimits : read_limits
```

Default safe spreadsheet expansion limits.

**Example** `#maxExpandedCells defaultReadLimits > 0`

## Reading &amp; Evaluation

### <a name="val-frompackage"></a>`fromPackage`

```sml
val fromPackage : OdfPackage.package -> workbook
```

`fromPackage pkg` wraps an opened [`OdfPackage.package`](../../odf-package/sig/ODF_PACKAGE.md#type-package) as a workbook.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> workbook
```

`openBytes bv` opens an `.ods` or `.fods` workbook from `bv`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> workbook
```

`openFile path` opens an `.ods` or `.fods` workbook from `path`.

### <a name="val-close"></a>`close`

```sml
val close : workbook -> unit
```

`close wb` closes the underlying package.

### <a name="val-packageof"></a>`packageOf`

```sml
val packageOf : workbook -> OdfPackage.package
```

`packageOf wb` returns the underlying [`OdfPackage.package`](../../odf-package/sig/ODF_PACKAGE.md#type-package).

### <a name="val-nulldateof"></a>`nullDateOf`

```sml
val nullDateOf : workbook -> CivilDate.t
```

`nullDateOf wb` returns the workbook's `<table:null-date>` epoch (default `1899-12-30`).

### <a name="val-sheets"></a>`sheets`

```sml
val sheets : workbook -> sheet_info list
```

`sheets wb` returns metadata for all worksheets in order.

### <a name="val-sheetnames"></a>`sheetNames`

```sml
val sheetNames : workbook -> string list
```

`sheetNames wb` returns worksheet names in order.

### <a name="val-namedexpressions"></a>`namedExpressions`

```sml
val namedExpressions : workbook -> named_expr list
```

`namedExpressions wb` returns all workbook-level `<table:named-range>` and `<table:named-expression>` entries.

### <a name="val-stylesheet"></a>`styleSheet`

```sml
val styleSheet : workbook -> OdfStyle.style_sheet
```

`styleSheet wb` returns the combined [`OdfStyle.style_sheet`](../sig/ODF_STYLE.md#type-style_sheet).

### <a name="val-datastyles"></a>`dataStyles`

```sml
val dataStyles : workbook -> OdfDataStyle.registry
```

`dataStyles wb` returns the compiled [`OdfDataStyle.registry`](../sig/ODF_DATA_STYLE.md#type-registry).

### <a name="val-readsheetcellswith"></a>`readSheetCellsWith`

```sml
val readSheetCellsWith : read_limits -> workbook * string -> cell list
```

`readSheetCellsWith limits (wb, sheetName)` reads all non-empty cells of `sheetName` safely under `limits`.

### <a name="val-readsheetcells"></a>`readSheetCells`

```sml
val readSheetCells : workbook * string -> cell list
```

`readSheetCells (wb, sheetName)` reads all non-empty cells of `sheetName` under [`defaultReadLimits`](#val-defaultreadlimits).

### <a name="val-readcell"></a>`readCell`

```sml
val readCell : workbook * string * int * int -> cell option
```

`readCell (wb, sheetName, row, col)` reads the cell at 1-based `(row, col)` (returning `NONE` if empty).

### <a name="val-evaluatecell"></a>`evaluateCell`

```sml
val evaluateCell : workbook * string * int * int -> Formula.value
```

`evaluateCell (wb, sheetName, row, col)` evaluates the cell's OpenFormula (or returns its literal value) with cycle detection.

### <a name="val-extracttext"></a>`extractText`

```sml
val extractText : workbook -> string
```

`extractText wb` extracts tab/newline-separated plain text of all sheets.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : workbook -> unit Pretty.doc
```

`toPretty wb` renders a readable workbook summary as a `unit Pretty.doc`.

## Creation &amp; Lossless Surgical Editor

### <a name="val-createeditor"></a>`createEditor`

```sml
val createEditor : {version : OdfNs.odf_version} -> editor
```

`createEditor {version}` creates a new RELAX-NG-valid ODF spreadsheet editor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createeditor.version"></a>`version` | `OdfNs.odf_version` |  |

### <a name="val-editworkbook"></a>`editWorkbook`

```sml
val editWorkbook : workbook -> editor
```

`editWorkbook wb` opens a lossless surgical editor over `wb`.

### <a name="val-editbytes"></a>`editBytes`

```sml
val editBytes : Word8Vector.vector -> editor
```

`editBytes bv` opens a surgical editor over `.ods`/`.fods` bytes `bv`.

### <a name="val-editfile"></a>`editFile`

```sml
val editFile : string -> editor
```

`editFile path` opens a surgical editor over `.ods`/`.fods` file `path`.

### <a name="val-closeeditor"></a>`closeEditor`

```sml
val closeEditor : editor -> unit
```

`closeEditor ed` closes the editor.

### <a name="val-packageeditor"></a>`packageEditor`

```sml
val packageEditor : editor -> OdfPackage.editor
```

`packageEditor ed` returns the underlying [`OdfPackage.editor`](../../odf-package/sig/ODF_PACKAGE.md#type-editor).

### <a name="val-addsheet"></a>`addSheet`

```sml
val addSheet : editor -> string -> unit
```

`addSheet ed name` appends a new empty worksheet named `name`.

### <a name="val-renamesheet"></a>`renameSheet`

```sml
val renameSheet : editor -> {from : string, to : string} -> bool
```

`renameSheet ed {from, to}` renames worksheet `from` to `to`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-renamesheet.from"></a>`from` | `string` |  |
| <a name="fld-renamesheet.to"></a>`to` | `string` |  |

### <a name="val-removesheet"></a>`removeSheet`

```sml
val removeSheet : editor -> string -> bool
```

`removeSheet ed name` deletes worksheet `name`.

### <a name="val-setcell"></a>`setCell`

```sml
val setCell : editor -> {sheet : string, row : int, col : int, value : cell_value} -> unit
```

`setCell ed {sheet, row, col, value}` sets 1-based `(row, col)` to `value`, automatically splitting any repeated rows or columns.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setcell.sheet"></a>`sheet` | `string` |  |
| <a name="fld-setcell.row"></a>`row` | `int` |  |
| <a name="fld-setcell.col"></a>`col` | `int` |  |
| <a name="fld-setcell.value"></a>`value` | `cell_value` |  |

### <a name="val-setformula"></a>`setFormula`

```sml
val setFormula : editor -> {sheet : string, row : int, col : int, formula : string, cachedValue : cell_value option} -> unit
```

`setFormula ed {sheet, row, col, formula, cachedValue}` sets an OpenFormula (`of:=...`) and optional cached value at `(row, col)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setformula.sheet"></a>`sheet` | `string` |  |
| <a name="fld-setformula.row"></a>`row` | `int` |  |
| <a name="fld-setformula.col"></a>`col` | `int` |  |
| <a name="fld-setformula.formula"></a>`formula` | `string` |  |
| <a name="fld-setformula.cachedvalue"></a>`cachedValue` | `cell_value option` |  |

### <a name="val-clearcell"></a>`clearCell`

```sml
val clearCell : editor -> {sheet : string, row : int, col : int} -> unit
```

`clearCell ed {sheet, row, col}` clears `(row, col)` to empty.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clearcell.sheet"></a>`sheet` | `string` |  |
| <a name="fld-clearcell.row"></a>`row` | `int` |  |
| <a name="fld-clearcell.col"></a>`col` | `int` |  |

### <a name="val-addcomment"></a>`addComment`

```sml
val addComment : editor -> {sheet : string, row : int, col : int, creator : string, text : string} -> unit
```

`addComment ed {sheet, row, col, creator, text}` attaches an `<office:annotation>` comment to `(row, col)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addcomment.sheet"></a>`sheet` | `string` |  |
| <a name="fld-addcomment.row"></a>`row` | `int` |  |
| <a name="fld-addcomment.col"></a>`col` | `int` |  |
| <a name="fld-addcomment.creator"></a>`creator` | `string` |  |
| <a name="fld-addcomment.text"></a>`text` | `string` |  |

### <a name="val-setnamedrange"></a>`setNamedRange`

```sml
val setNamedRange : editor -> {name : string, range : string, baseCell : string} -> unit
```

`setNamedRange ed {name, range, baseCell}` adds or updates a `<table:named-range>` entry.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setnamedrange.name"></a>`name` | `string` |  |
| <a name="fld-setnamedrange.range"></a>`range` | `string` |  |
| <a name="fld-setnamedrange.basecell"></a>`baseCell` | `string` |  |

### <a name="val-recalculate"></a>`recalculate`

```sml
val recalculate : editor -> int
```

`recalculate ed` evaluates all OpenFormula cells across all sheets and refreshes their cached values and display text.

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : OdfPackage.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` commits `ed` to ODF `.ods` bytes.

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : OdfPackage.write_options -> editor -> string -> unit
```

`commitToFile opts ed path` writes `ed` to `path`.

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : OdfPackage.write_options -> editor -> string -> unit
```

`commitAtomic opts ed path` atomically replaces `path`.

### <a name="val-committoflatxml"></a>`commitToFlatXml`

```sml
val commitToFlatXml : editor -> Xml.document
```

`commitToFlatXml ed` serializes `ed` as Flat XML `.fods`.

---

<sub>Generated by runedoc from lib/odf/odf\_ods\_sig.sml; do not edit.</sub>
