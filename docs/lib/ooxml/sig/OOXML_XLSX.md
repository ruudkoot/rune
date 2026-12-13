# signature OOXML_XLSX

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_XLSX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 58 of 58 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_xlsx\_sig.sml](../../../../lib/ooxml/ooxml_xlsx_sig.sml) |

## Synopsis

```sml
signature OOXML_XLSX
structure OoxmlXlsx :> OOXML_XLSX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlXlsx`](../str/OoxmlXlsx.md) | ISO/IEC 29500-1 section 18 &amp; Part 4 SpreadsheetML (.xlsx/.xlsm/.xltx/.xltm) reader, style/formula resolver, creator, and lossless surgical updater (docs/plans/lib/ooxml.md, M7-M8). | [lib/ooxml/ooxml\_xlsx.sml](../../../../lib/ooxml/ooxml_xlsx.sml) |

ISO/IEC 29500-1 section 18 &amp; Part 4 SpreadsheetML (`.xlsx`, `.xlsm`,
`.xltx`, `.xltm`) random-access reader, style/formula resolver, creator,
and lossless surgical updater ([`editor`](#type-editor)).

## Contents

[Opening &amp; Inspection](#opening--inspection) &middot;
[From-Scratch Creation &amp; Lossless Surgical Editor](#from-scratch-creation--lossless-surgical-editor)

## Interface

<pre>
signature OOXML_XLSX =
sig
  type <a href="#type-workbook">workbook</a>
  type <a href="#type-editor">editor</a>
  datatype <a href="#type-sheet_state">sheet_state</a> = <a href="#con-visible">Visible</a> | <a href="#con-hidden">Hidden</a> | <a href="#con-veryhidden">VeryHidden</a>
  datatype <a href="#type-cell_value">cell_value</a> =
      <a href="#con-cempty">CEmpty</a>
    | <a href="#con-cnumber">CNumber</a> of real
    | <a href="#con-cstring">CString</a> of string
    | <a href="#con-cbool">CBool</a> of bool
    | <a href="#con-cerror">CError</a> of OoxmlFormula.excel_error
    | <a href="#con-cdate">CDate</a> of DateTime.plain
  datatype <a href="#type-formula_kind">formula_kind</a> =
      <a href="#con-fnormal">FNormal</a>
    | <a href="#con-farray">FArray</a> of string
    | <a href="#con-fsharedmaster">FSharedMaster</a> of {<a href="#fld-fsharedmaster.si">si</a> : int, <a href="#fld-fsharedmaster.refrange">refRange</a> : string}
    | <a href="#con-fsharedref">FSharedRef</a> of int
    | <a href="#con-fdatatable">FDataTable</a> of string
  type <a href="#type-cell_formula">cell_formula</a> = {
    <a href="#fld-cell_formula.text">text</a> : string,
    <a href="#fld-cell_formula.kind">kind</a> : formula_kind
  }
  type <a href="#type-cell">cell</a> = {
    <a href="#fld-cell.row">row</a> : int,
    <a href="#fld-cell.col">col</a> : int,
    <a href="#fld-cell.value">value</a> : cell_value,
    <a href="#fld-cell.styleidx">styleIdx</a> : int option,
    <a href="#fld-cell.formula">formula</a> : cell_formula option,
    <a href="#fld-cell.raw">raw</a> : Xml.element option
  }
  type <a href="#type-sheet_info">sheet_info</a> = {
    <a href="#fld-sheet_info.name">name</a> : string,
    <a href="#fld-sheet_info.sheetid">sheetId</a> : int,
    <a href="#fld-sheet_info.relid">relId</a> : string,
    <a href="#fld-sheet_info.partname">partName</a> : OpcUri.part_name,
    <a href="#fld-sheet_info.state">state</a> : sheet_state,
    <a href="#fld-sheet_info.ischartsheet">isChartsheet</a> : bool
  }
  type <a href="#type-defined_name">defined_name</a> = {
    <a href="#fld-defined_name.name">name</a> : string,
    <a href="#fld-defined_name.formula">formula</a> : string,
    <a href="#fld-defined_name.localsheetid">localSheetId</a> : int option,
    <a href="#fld-defined_name.hidden">hidden</a> : bool
  }
  type <a href="#type-table_def">table_def</a> = {
    <a href="#fld-table_def.id">id</a> : int,
    <a href="#fld-table_def.name">name</a> : string,
    <a href="#fld-table_def.displayname">displayName</a> : string,
    <a href="#fld-table_def.refrange">refRange</a> : string,
    <a href="#fld-table_def.columns">columns</a> : string list,
    <a href="#fld-table_def.totalsrowshown">totalsRowShown</a> : bool,
    <a href="#fld-table_def.stylename">styleName</a> : string option
  }
  type <a href="#type-comment_entry">comment_entry</a> = {
    <a href="#fld-comment_entry.cellref">cellRef</a> : string,
    <a href="#fld-comment_entry.author">author</a> : string,
    <a href="#fld-comment_entry.text">text</a> : string,
    <a href="#fld-comment_entry.isthreaded">isThreaded</a> : bool,
    <a href="#fld-comment_entry.parentid">parentId</a> : string option
  }
  type <a href="#type-cell_style">cell_style</a> = {
    <a href="#fld-cell_style.numfmtid">numFmtId</a> : int,
    <a href="#fld-cell_style.numfmtcode">numFmtCode</a> : string option,
    <a href="#fld-cell_style.fontname">fontName</a> : string option,
    <a href="#fld-cell_style.fontsizept">fontSizePt</a> : real option,
    <a href="#fld-cell_style.bold">bold</a> : bool,
    <a href="#fld-cell_style.italic">italic</a> : bool,
    <a href="#fld-cell_style.fontcolor">fontColor</a> : OoxmlColor.color_spec option,
    <a href="#fld-cell_style.fillcolor">fillColor</a> : OoxmlColor.color_spec option,
    <a href="#fld-cell_style.halign">hAlign</a> : string option,
    <a href="#fld-cell_style.valign">vAlign</a> : string option,
    <a href="#fld-cell_style.wraptext">wrapText</a> : bool
  }
  val <a href="#val-defaultcellstyle">defaultCellStyle</a> : cell_style
  val <a href="#val-frompackage">fromPackage</a> : Opc.package -&gt; workbook
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; workbook
  val <a href="#val-openfile">openFile</a> : string -&gt; workbook
  val <a href="#val-close">close</a> : workbook -&gt; unit
  val <a href="#val-packageof">packageOf</a> : workbook -&gt; Opc.package
  val <a href="#val-conformanceof">conformanceOf</a> : workbook -&gt; OoxmlNs.conformance
  val <a href="#val-datesystemof">dateSystemOf</a> : workbook -&gt; OoxmlNumFmt.date_system
  val <a href="#val-hasmacros">hasMacros</a> : workbook -&gt; bool
  val <a href="#val-sheets">sheets</a> : workbook -&gt; sheet_info list
  val <a href="#val-findsheet">findSheet</a> : workbook * string -&gt; sheet_info option
  val <a href="#val-definednames">definedNames</a> : workbook -&gt; defined_name list
  val <a href="#val-sharedstrings">sharedStrings</a> : workbook -&gt; string vector
  val <a href="#val-styleof">styleOf</a> : workbook * int -&gt; cell_style option
  val <a href="#val-theme">theme</a> : workbook -&gt; OoxmlColor.theme option
  val <a href="#val-readsheetcells">readSheetCells</a> : workbook * sheet_info -&gt; cell list
  val <a href="#val-readcell">readCell</a> : workbook * sheet_info * {<a href="#fld-readcell.row">row</a> : int, <a href="#fld-readcell.col">col</a> : int} -&gt; cell option
  val <a href="#val-formatcell">formatCell</a> : workbook -&gt; cell -&gt; string
  val <a href="#val-mergedranges">mergedRanges</a> : workbook * sheet_info -&gt; string list
  val <a href="#val-sheettables">sheetTables</a> : workbook * sheet_info -&gt; table_def list
  val <a href="#val-sheetcomments">sheetComments</a> : workbook * sheet_info -&gt; comment_entry list
  val <a href="#val-sheetdrawings">sheetDrawings</a> : workbook * sheet_info -&gt; OoxmlDrawing.sheet_anchor list
  val <a href="#val-sheetcharts">sheetCharts</a> : workbook * sheet_info -&gt; (OpcUri.part_name * OoxmlChart.chart) list
  val <a href="#val-pivottableparts">pivotTableParts</a> : workbook * sheet_info -&gt; OpcUri.part_name list
  val <a href="#val-evaluatecell">evaluateCell</a> : workbook * string * {<a href="#fld-evaluatecell.row">row</a> : int, <a href="#fld-evaluatecell.col">col</a> : int} -&gt; OoxmlFormula.value
  val <a href="#val-topretty">toPretty</a> : workbook -&gt; unit Pretty.doc
  val <a href="#val-createeditor">createEditor</a> : {<a href="#fld-createeditor.conformance">conformance</a> : OoxmlNs.conformance, <a href="#fld-createeditor.datesystem">dateSystem</a> : OoxmlNumFmt.date_system} -&gt; editor
  val <a href="#val-editworkbook">editWorkbook</a> : workbook -&gt; editor
  val <a href="#val-editbytes">editBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-editfile">editFile</a> : string -&gt; editor
  val <a href="#val-closeeditor">closeEditor</a> : editor -&gt; unit
  val <a href="#val-opceditorof">opcEditorOf</a> : editor -&gt; Opc.editor
  val <a href="#val-addsheet">addSheet</a> : editor -&gt; string -&gt; unit
  val <a href="#val-renamesheet">renameSheet</a> : editor -&gt; {<a href="#fld-renamesheet.from">from</a> : string, <a href="#fld-renamesheet.to">to</a> : string} -&gt; unit
  val <a href="#val-removesheet">removeSheet</a> : editor -&gt; string -&gt; bool
  val <a href="#val-setcell">setCell</a> : editor -&gt; {<a href="#fld-setcell.sheet">sheet</a> : string, <a href="#fld-setcell.row">row</a> : int, <a href="#fld-setcell.col">col</a> : int, <a href="#fld-setcell.value">value</a> : cell_value, <a href="#fld-setcell.styleidx">styleIdx</a> : int option} -&gt; unit
  val <a href="#val-setformula">setFormula</a> : editor -&gt; {<a href="#fld-setformula.sheet">sheet</a> : string, <a href="#fld-setformula.row">row</a> : int, <a href="#fld-setformula.col">col</a> : int, <a href="#fld-setformula.formula">formula</a> : string, <a href="#fld-setformula.cachedvalue">cachedValue</a> : cell_value option, <a href="#fld-setformula.styleidx">styleIdx</a> : int option} -&gt; unit
  val <a href="#val-clearcell">clearCell</a> : editor -&gt; {<a href="#fld-clearcell.sheet">sheet</a> : string, <a href="#fld-clearcell.row">row</a> : int, <a href="#fld-clearcell.col">col</a> : int} -&gt; unit
  val <a href="#val-mergecells">mergeCells</a> : editor -&gt; {<a href="#fld-mergecells.sheet">sheet</a> : string, <a href="#fld-mergecells.refrange">refRange</a> : string} -&gt; unit
  val <a href="#val-setdefinedname">setDefinedName</a> : editor -&gt; defined_name -&gt; unit
  val <a href="#val-addstyle">addStyle</a> : editor -&gt; cell_style -&gt; int
  val <a href="#val-addcomment">addComment</a> : editor -&gt; {<a href="#fld-addcomment.sheet">sheet</a> : string, <a href="#fld-addcomment.cellref">cellRef</a> : string, <a href="#fld-addcomment.author">author</a> : string, <a href="#fld-addcomment.text">text</a> : string} -&gt; unit
  val <a href="#val-recalculate">recalculate</a> : editor -&gt; unit
  val <a href="#val-committobytes">commitToBytes</a> : Opc.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : Opc.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : Opc.write_options -&gt; editor -&gt; string -&gt; unit
end
</pre>

### <a name="type-workbook"></a>`workbook`

```sml
type workbook
```

An open SpreadsheetML workbook.

### <a name="type-editor"></a>`editor`

```sml
type editor
```

Mutable lossless surgical workbook editor.

### <a name="type-sheet_state"></a>`sheet_state`

```sml
datatype sheet_state = Visible | Hidden | VeryHidden
```

Worksheet visibility state (`sheet/@state`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-visible"></a>`Visible` |  |  |
| <a name="con-hidden"></a>`Hidden` |  |  |
| <a name="con-veryhidden"></a>`VeryHidden` |  |  |

### <a name="type-cell_value"></a>`cell_value`

```sml
datatype cell_value =
    CEmpty
  | CNumber of real
  | CString of string
  | CBool of bool
  | CError of OoxmlFormula.excel_error
  | CDate of DateTime.plain
```

Typed cell value.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cempty"></a>`CEmpty` |  |  |
| <a name="con-cnumber"></a>`CNumber` | `real` |  |
| <a name="con-cstring"></a>`CString` | `string` |  |
| <a name="con-cbool"></a>`CBool` | `bool` |  |
| <a name="con-cerror"></a>`CError` | `OoxmlFormula.excel_error` |  |
| <a name="con-cdate"></a>`CDate` | `DateTime.plain` |  |

### <a name="type-formula_kind"></a>`formula_kind`

```sml
datatype formula_kind =
    FNormal
  | FArray of string
  | FSharedMaster of {si : int, refRange : string}
  | FSharedRef of int
  | FDataTable of string
```

Formula kind on `<c><f ...>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fnormal"></a>`FNormal` |  |  |
| <a name="con-farray"></a>`FArray` | `string` |  |
| <a name="con-fsharedmaster"></a>`FSharedMaster` | `{si : int, refRange : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fsharedmaster.si"></a>`si` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fsharedmaster.refrange"></a>`refRange` | `string` |  |
| <a name="con-fsharedref"></a>`FSharedRef` | `int` |  |
| <a name="con-fdatatable"></a>`FDataTable` | `string` |  |

### <a name="type-cell_formula"></a>`cell_formula`

```sml
type cell_formula = {
  text : string,
  kind : formula_kind
}
```

Formula attached to a cell.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell_formula.text"></a>`text` | `string` |  |
| <a name="fld-cell_formula.kind"></a>`kind` | `formula_kind` |  |

### <a name="type-cell"></a>`cell`

```sml
type cell = {
  row : int,
  col : int,
  value : cell_value,
  styleIdx : int option,
  formula : cell_formula option,
  raw : Xml.element option
}
```

One worksheet cell (`row` and `col` are 0-based).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell.row"></a>`row` | `int` |  |
| <a name="fld-cell.col"></a>`col` | `int` |  |
| <a name="fld-cell.value"></a>`value` | `cell_value` |  |
| <a name="fld-cell.styleidx"></a>`styleIdx` | `int option` |  |
| <a name="fld-cell.formula"></a>`formula` | `cell_formula option` |  |
| <a name="fld-cell.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-sheet_info"></a>`sheet_info`

```sml
type sheet_info = {
  name : string,
  sheetId : int,
  relId : string,
  partName : OpcUri.part_name,
  state : sheet_state,
  isChartsheet : bool
}
```

Metadata for one sheet or chartsheet in `xl/workbook.xml`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sheet_info.name"></a>`name` | `string` |  |
| <a name="fld-sheet_info.sheetid"></a>`sheetId` | `int` |  |
| <a name="fld-sheet_info.relid"></a>`relId` | `string` |  |
| <a name="fld-sheet_info.partname"></a>`partName` | `OpcUri.part_name` |  |
| <a name="fld-sheet_info.state"></a>`state` | `sheet_state` |  |
| <a name="fld-sheet_info.ischartsheet"></a>`isChartsheet` | `bool` |  |

### <a name="type-defined_name"></a>`defined_name`

```sml
type defined_name = {
  name : string,
  formula : string,
  localSheetId : int option,
  hidden : bool
}
```

Workbook- or sheet-scoped defined name (`definedName`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defined_name.name"></a>`name` | `string` |  |
| <a name="fld-defined_name.formula"></a>`formula` | `string` |  |
| <a name="fld-defined_name.localsheetid"></a>`localSheetId` | `int option` |  |
| <a name="fld-defined_name.hidden"></a>`hidden` | `bool` |  |

### <a name="type-table_def"></a>`table_def`

```sml
type table_def = {
  id : int,
  name : string,
  displayName : string,
  refRange : string,
  columns : string list,
  totalsRowShown : bool,
  styleName : string option
}
```

Structured Table / ListObject (`xl/tables/tableN.xml`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table_def.id"></a>`id` | `int` |  |
| <a name="fld-table_def.name"></a>`name` | `string` |  |
| <a name="fld-table_def.displayname"></a>`displayName` | `string` |  |
| <a name="fld-table_def.refrange"></a>`refRange` | `string` |  |
| <a name="fld-table_def.columns"></a>`columns` | `string list` |  |
| <a name="fld-table_def.totalsrowshown"></a>`totalsRowShown` | `bool` |  |
| <a name="fld-table_def.stylename"></a>`styleName` | `string option` |  |

### <a name="type-comment_entry"></a>`comment_entry`

```sml
type comment_entry = {
  cellRef : string,
  author : string,
  text : string,
  isThreaded : bool,
  parentId : string option
}
```

Legacy or Office 365 threaded worksheet comment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-comment_entry.cellref"></a>`cellRef` | `string` |  |
| <a name="fld-comment_entry.author"></a>`author` | `string` |  |
| <a name="fld-comment_entry.text"></a>`text` | `string` |  |
| <a name="fld-comment_entry.isthreaded"></a>`isThreaded` | `bool` |  |
| <a name="fld-comment_entry.parentid"></a>`parentId` | `string option` |  |

### <a name="type-cell_style"></a>`cell_style`

```sml
type cell_style = {
  numFmtId : int,
  numFmtCode : string option,
  fontName : string option,
  fontSizePt : real option,
  bold : bool,
  italic : bool,
  fontColor : OoxmlColor.color_spec option,
  fillColor : OoxmlColor.color_spec option,
  hAlign : string option,
  vAlign : string option,
  wrapText : bool
}
```

Resolved cell style summary from `xl/styles.xml`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell_style.numfmtid"></a>`numFmtId` | `int` |  |
| <a name="fld-cell_style.numfmtcode"></a>`numFmtCode` | `string option` |  |
| <a name="fld-cell_style.fontname"></a>`fontName` | `string option` |  |
| <a name="fld-cell_style.fontsizept"></a>`fontSizePt` | `real option` |  |
| <a name="fld-cell_style.bold"></a>`bold` | `bool` |  |
| <a name="fld-cell_style.italic"></a>`italic` | `bool` |  |
| <a name="fld-cell_style.fontcolor"></a>`fontColor` | `OoxmlColor.color_spec option` |  |
| <a name="fld-cell_style.fillcolor"></a>`fillColor` | `OoxmlColor.color_spec option` |  |
| <a name="fld-cell_style.halign"></a>`hAlign` | `string option` |  |
| <a name="fld-cell_style.valign"></a>`vAlign` | `string option` |  |
| <a name="fld-cell_style.wraptext"></a>`wrapText` | `bool` |  |

### <a name="val-defaultcellstyle"></a>`defaultCellStyle`

```sml
val defaultCellStyle : cell_style
```

Default unstyled [`cell_style`](#type-cell_style).

## Opening &amp; Inspection

### <a name="val-frompackage"></a>`fromPackage`

```sml
val fromPackage : Opc.package -> workbook
```

`fromPackage pkg` wraps an open OPC package as a SpreadsheetML workbook.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> workbook
```

`openBytes data` opens a `.xlsx`/`.xlsm` workbook from raw ZIP bytes.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> workbook
```

`openFile path` opens a `.xlsx`/`.xlsm` workbook from disk.

### <a name="val-close"></a>`close`

```sml
val close : workbook -> unit
```

`close wb` closes any owned underlying package handle.

### <a name="val-packageof"></a>`packageOf`

```sml
val packageOf : workbook -> Opc.package
```

`packageOf wb` returns the underlying [`Opc.package`](../../opc/sig/OPC.md#type-package).

### <a name="val-conformanceof"></a>`conformanceOf`

```sml
val conformanceOf : workbook -> OoxmlNs.conformance
```

`conformanceOf wb` returns whether `wb` is `Strict` or `Transitional`.

### <a name="val-datesystemof"></a>`dateSystemOf`

```sml
val dateSystemOf : workbook -> OoxmlNumFmt.date_system
```

`dateSystemOf wb` returns whether `wb` uses the 1900 or 1904 date system.

### <a name="val-hasmacros"></a>`hasMacros`

```sml
val hasMacros : workbook -> bool
```

`hasMacros wb` is `true` iff a VBA macro project part is linked.

### <a name="val-sheets"></a>`sheets`

```sml
val sheets : workbook -> sheet_info list
```

`sheets wb` returns all worksheets and chartsheets in workbook order.

### <a name="val-findsheet"></a>`findSheet`

```sml
val findSheet : workbook * string -> sheet_info option
```

`findSheet (wb, name)` locates a sheet case-insensitively by `name`.

### <a name="val-definednames"></a>`definedNames`

```sml
val definedNames : workbook -> defined_name list
```

`definedNames wb` returns all workbook- and sheet-scoped defined names.

### <a name="val-sharedstrings"></a>`sharedStrings`

```sml
val sharedStrings : workbook -> string vector
```

`sharedStrings wb` returns the decoded `xl/sharedStrings.xml` table.

### <a name="val-styleof"></a>`styleOf`

```sml
val styleOf : workbook * int -> cell_style option
```

`styleOf (wb, idx)` returns the resolved [`cell_style`](#type-cell_style) at `cellXfs` index `idx`.

### <a name="val-theme"></a>`theme`

```sml
val theme : workbook -> OoxmlColor.theme option
```

`theme wb` parses the workbook theme if present.

### <a name="val-readsheetcells"></a>`readSheetCells`

```sml
val readSheetCells : workbook * sheet_info -> cell list
```

`readSheetCells (wb, sh)` reads all cells of `sh`, expanding shared formulas.

### <a name="val-readcell"></a>`readCell`

```sml
val readCell : workbook * sheet_info * {row : int, col : int} -> cell option
```

`readCell (wb, sh, pos)` reads the cell at 0-based `(row, col)` if present.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-readcell.row"></a>`row` | `int` |  |
| <a name="fld-readcell.col"></a>`col` | `int` |  |

### <a name="val-formatcell"></a>`formatCell`

```sml
val formatCell : workbook -> cell -> string
```

`formatCell wb c` formats cell `c` according to its number format and workbook date system.

### <a name="val-mergedranges"></a>`mergedRanges`

```sml
val mergedRanges : workbook * sheet_info -> string list
```

`mergedRanges (wb, sh)` returns all merged range references on `sh`.

### <a name="val-sheettables"></a>`sheetTables`

```sml
val sheetTables : workbook * sheet_info -> table_def list
```

`sheetTables (wb, sh)` returns all ListObject table definitions linked from `sh`.

### <a name="val-sheetcomments"></a>`sheetComments`

```sml
val sheetComments : workbook * sheet_info -> comment_entry list
```

`sheetComments (wb, sh)` returns all legacy and threaded comments on `sh`.

### <a name="val-sheetdrawings"></a>`sheetDrawings`

```sml
val sheetDrawings : workbook * sheet_info -> OoxmlDrawing.sheet_anchor list
```

`sheetDrawings (wb, sh)` returns all DrawingML anchors linked from `sh`.

### <a name="val-sheetcharts"></a>`sheetCharts`

```sml
val sheetCharts : workbook * sheet_info -> (OpcUri.part_name * OoxmlChart.chart) list
```

`sheetCharts (wb, sh)` returns all DrawingML charts linked via drawings on `sh`.

### <a name="val-pivottableparts"></a>`pivotTableParts`

```sml
val pivotTableParts : workbook * sheet_info -> OpcUri.part_name list
```

`pivotTableParts (wb, sh)` returns the OPC part names of any PivotTables linked from `sh`.

### <a name="val-evaluatecell"></a>`evaluateCell`

```sml
val evaluateCell : workbook * string * {row : int, col : int} -> OoxmlFormula.value
```

`evaluateCell (wb, sheet, pos)` evaluates `(row, col)` on `sheet` via [`OoxmlFormula`](../str/OoxmlFormula.md) with cycle detection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluatecell.row"></a>`row` | `int` |  |
| <a name="fld-evaluatecell.col"></a>`col` | `int` |  |

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : workbook -> unit Pretty.doc
```

`toPretty wb` renders a readable workbook summary as a `unit Pretty.doc`.

## From-Scratch Creation &amp; Lossless Surgical Editor

### <a name="val-createeditor"></a>`createEditor`

```sml
val createEditor : {conformance : OoxmlNs.conformance, dateSystem : OoxmlNumFmt.date_system} -> editor
```

`createEditor spec` creates a fresh schema-valid SpreadsheetML editor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createeditor.conformance"></a>`conformance` | `OoxmlNs.conformance` |  |
| <a name="fld-createeditor.datesystem"></a>`dateSystem` | `OoxmlNumFmt.date_system` |  |

### <a name="val-editworkbook"></a>`editWorkbook`

```sml
val editWorkbook : workbook -> editor
```

`editWorkbook wb` opens a lossless surgical edit session over `wb`.

### <a name="val-editbytes"></a>`editBytes`

```sml
val editBytes : Word8Vector.vector -> editor
```

`editBytes data` opens a lossless surgical edit session from raw `.xlsx` bytes.

### <a name="val-editfile"></a>`editFile`

```sml
val editFile : string -> editor
```

`editFile path` opens a lossless surgical edit session over an on-disk `.xlsx` file.

### <a name="val-closeeditor"></a>`closeEditor`

```sml
val closeEditor : editor -> unit
```

`closeEditor ed` releases any owned package handle.

### <a name="val-opceditorof"></a>`opcEditorOf`

```sml
val opcEditorOf : editor -> Opc.editor
```

`opcEditorOf ed` returns the underlying [`Opc.editor`](../../opc/sig/OPC.md#type-editor).

### <a name="val-addsheet"></a>`addSheet`

```sml
val addSheet : editor -> string -> unit
```

`addSheet ed name` adds a new empty worksheet named `name`.

### <a name="val-renamesheet"></a>`renameSheet`

```sml
val renameSheet : editor -> {from : string, to : string} -> unit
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

`removeSheet ed name` deletes worksheet `name`, returning whether it existed.

### <a name="val-setcell"></a>`setCell`

```sml
val setCell : editor -> {sheet : string, row : int, col : int, value : cell_value, styleIdx : int option} -> unit
```

`setCell ed spec` sets a cell value and optional style index on `sheet`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setcell.sheet"></a>`sheet` | `string` |  |
| <a name="fld-setcell.row"></a>`row` | `int` |  |
| <a name="fld-setcell.col"></a>`col` | `int` |  |
| <a name="fld-setcell.value"></a>`value` | `cell_value` |  |
| <a name="fld-setcell.styleidx"></a>`styleIdx` | `int option` |  |

### <a name="val-setformula"></a>`setFormula`

```sml
val setFormula : editor -> {sheet : string, row : int, col : int, formula : string, cachedValue : cell_value option, styleIdx : int option} -> unit
```

`setFormula ed spec` sets a cell formula with optional cached value and style index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setformula.sheet"></a>`sheet` | `string` |  |
| <a name="fld-setformula.row"></a>`row` | `int` |  |
| <a name="fld-setformula.col"></a>`col` | `int` |  |
| <a name="fld-setformula.formula"></a>`formula` | `string` |  |
| <a name="fld-setformula.cachedvalue"></a>`cachedValue` | `cell_value option` |  |
| <a name="fld-setformula.styleidx"></a>`styleIdx` | `int option` |  |

### <a name="val-clearcell"></a>`clearCell`

```sml
val clearCell : editor -> {sheet : string, row : int, col : int} -> unit
```

`clearCell ed spec` removes the cell at `(row, col)` on `sheet`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clearcell.sheet"></a>`sheet` | `string` |  |
| <a name="fld-clearcell.row"></a>`row` | `int` |  |
| <a name="fld-clearcell.col"></a>`col` | `int` |  |

### <a name="val-mergecells"></a>`mergeCells`

```sml
val mergeCells : editor -> {sheet : string, refRange : string} -> unit
```

`mergeCells ed {sheet, refRange}` appends a `<mergeCell>` range to `sheet`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mergecells.sheet"></a>`sheet` | `string` |  |
| <a name="fld-mergecells.refrange"></a>`refRange` | `string` |  |

### <a name="val-setdefinedname"></a>`setDefinedName`

```sml
val setDefinedName : editor -> defined_name -> unit
```

`setDefinedName ed dn` inserts or replaces a defined name in `xl/workbook.xml`.

### <a name="val-addstyle"></a>`addStyle`

```sml
val addStyle : editor -> cell_style -> int
```

`addStyle ed st` appends a cell style to `xl/styles.xml` and returns its `cellXfs` index.

### <a name="val-addcomment"></a>`addComment`

```sml
val addComment : editor -> {sheet : string, cellRef : string, author : string, text : string} -> unit
```

`addComment ed spec` adds a worksheet comment part and relationship for `cellRef`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addcomment.sheet"></a>`sheet` | `string` |  |
| <a name="fld-addcomment.cellref"></a>`cellRef` | `string` |  |
| <a name="fld-addcomment.author"></a>`author` | `string` |  |
| <a name="fld-addcomment.text"></a>`text` | `string` |  |

### <a name="val-recalculate"></a>`recalculate`

```sml
val recalculate : editor -> unit
```

`recalculate ed` evaluates all formulas via [`OoxmlFormula`](../str/OoxmlFormula.md) and updates their cached `<v>` values.

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : Opc.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` writes the updated `.xlsx` package to a byte vector, invalidating any stale calculation chain.

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : Opc.write_options -> editor -> string -> unit
```

`commitToFile opts ed path` writes the updated `.xlsx` package to `path`.

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : Opc.write_options -> editor -> string -> unit
```

`commitAtomic opts ed path` atomically replaces `path` with the updated `.xlsx` package.

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_xlsx\_sig.sml; do not edit.</sub>
