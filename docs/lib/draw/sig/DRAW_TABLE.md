# signature DRAW_TABLE

[2D and 3D vector graphics](../README.md) &rsaquo; Graphics &rsaquo; **DRAW_TABLE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/draw/draw\_table\_sig.sml](../../../../lib/draw/draw_table_sig.sml) |

## Synopsis

```sml
signature DRAW_TABLE
structure DrawTable :> DRAW_TABLE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DrawTable`](../str/DrawTable.md) |  | [lib/draw/draw\_table.sml](../../../../lib/draw/draw_table.sml) |

Constraint-solved grid and table layout engine supporting colspan, rowspan,
alignment, padding, spacing, per-side borders, rounded corners, port
bounding boxes, inline LaTeX math, and Graphviz record parsing.

## Contents

[Types](#types) &middot;
[Defaults and presets](#defaults-and-presets) &middot;
[Constraint-solved layout and Graphviz record parser](#constraint-solved-layout-and-graphviz-record-parser)

## Interface

<pre>
signature DRAW_TABLE =
sig
  datatype <a href="#type-h_align">h_align</a> = <a href="#con-left">Left</a> | <a href="#con-center">Center</a> | <a href="#con-right">Right</a>
  datatype <a href="#type-v_align">v_align</a> = <a href="#con-top">Top</a> | <a href="#con-middle">Middle</a> | <a href="#con-bottom">Bottom</a>
  type <a href="#type-sides">sides</a> = {
    <a href="#fld-sides.left">left</a> : bool,
    <a href="#fld-sides.right">right</a> : bool,
    <a href="#fld-sides.top">top</a> : bool,
    <a href="#fld-sides.bottom">bottom</a> : bool
  }
  type <a href="#type-cell">cell</a> = {
    <a href="#fld-cell.row">row</a> : int,
    <a href="#fld-cell.col">col</a> : int,
    <a href="#fld-cell.rowspan">rowspan</a> : int,
    <a href="#fld-cell.colspan">colspan</a> : int,
    <a href="#fld-cell.text">text</a> : string,
    <a href="#fld-cell.fontsizept">fontSizePt</a> : real option,
    <a href="#fld-cell.textcolor">textColor</a> : Color.t option,
    <a href="#fld-cell.fill">fill</a> : Color.t option,
    <a href="#fld-cell.borderwidthpt">borderWidthPt</a> : real option,
    <a href="#fld-cell.bordercolor">borderColor</a> : Color.t option,
    <a href="#fld-cell.sides">sides</a> : sides option,
    <a href="#fld-cell.cornerradiuspt">cornerRadiusPt</a> : real,
    <a href="#fld-cell.paddingpt">paddingPt</a> : real option,
    <a href="#fld-cell.halign">hAlign</a> : h_align,
    <a href="#fld-cell.valign">vAlign</a> : v_align,
    <a href="#fld-cell.minwidthpt">minWidthPt</a> : real,
    <a href="#fld-cell.minheightpt">minHeightPt</a> : real,
    <a href="#fld-cell.port">port</a> : string option
  }
  type <a href="#type-table">table</a> = {
    <a href="#fld-table.cells">cells</a> : cell list,
    <a href="#fld-table.cellspacingpt">cellSpacingPt</a> : real,
    <a href="#fld-table.paddingpt">paddingPt</a> : real,
    <a href="#fld-table.borderwidthpt">borderWidthPt</a> : real,
    <a href="#fld-table.bordercolor">borderColor</a> : Color.t,
    <a href="#fld-table.fill">fill</a> : Color.t option,
    <a href="#fld-table.cornerradiuspt">cornerRadiusPt</a> : real,
    <a href="#fld-table.sides">sides</a> : sides,
    <a href="#fld-table.defaulttextcolor">defaultTextColor</a> : Color.t,
    <a href="#fld-table.maxcellwidthpt">maxCellWidthPt</a> : real option
  }
  val <a href="#val-allsides">allSides</a> : sides
  val <a href="#val-nosides">noSides</a> : sides
  val <a href="#val-defaultcell">defaultCell</a> : {<a href="#fld-defaultcell.row">row</a> : int, <a href="#fld-defaultcell.col">col</a> : int, <a href="#fld-defaultcell.text">text</a> : string} -&gt; cell
  val <a href="#val-emptytable">emptyTable</a> : table
  val <a href="#val-layout">layout</a> : {
    <a href="#fld-layout.book">book</a> : FontBook.t,
    <a href="#fld-layout.typeface">typeface</a> : FontBook.typeface_pair,
    <a href="#fld-layout.defaultsizept">defaultSizePt</a> : real,
    <a href="#fld-layout.table">table</a> : table
  } -&gt; {
    node : Draw.node,
    bounds : Geom2d.box,
    ports : (string * Geom2d.box) list
  }
  val <a href="#val-parserecord">parseRecord</a> : string -&gt; table
end
</pre>

## Types

### <a name="type-h_align"></a>`h_align`

```sml
datatype h_align = Left | Center | Right
```

Horizontal alignment of cell text within its padded inner rectangle.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-left"></a>`Left` |  |  |
| <a name="con-center"></a>`Center` |  |  |
| <a name="con-right"></a>`Right` |  |  |

### <a name="type-v_align"></a>`v_align`

```sml
datatype v_align = Top | Middle | Bottom
```

Vertical alignment of cell text within its padded inner rectangle.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-top"></a>`Top` |  |  |
| <a name="con-middle"></a>`Middle` |  |  |
| <a name="con-bottom"></a>`Bottom` |  |  |

### <a name="type-sides"></a>`sides`

```sml
type sides = {
  left : bool,
  right : bool,
  top : bool,
  bottom : bool
}
```

Per-side border visibility flags for tables and individual cells.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sides.left"></a>`left` | `bool` |  |
| <a name="fld-sides.right"></a>`right` | `bool` |  |
| <a name="fld-sides.top"></a>`top` | `bool` |  |
| <a name="fld-sides.bottom"></a>`bottom` | `bool` |  |

### <a name="type-cell"></a>`cell`

```sml
type cell = {
  row : int,
  col : int,
  rowspan : int,
  colspan : int,
  text : string,
  fontSizePt : real option,
  textColor : Color.t option,
  fill : Color.t option,
  borderWidthPt : real option,
  borderColor : Color.t option,
  sides : sides option,
  cornerRadiusPt : real,
  paddingPt : real option,
  hAlign : h_align,
  vAlign : v_align,
  minWidthPt : real,
  minHeightPt : real,
  port : string option
}
```

Single grid cell with position, spans, text/math content, styling, and optional port name.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cell.row"></a>`row` | `int` |  |
| <a name="fld-cell.col"></a>`col` | `int` |  |
| <a name="fld-cell.rowspan"></a>`rowspan` | `int` |  |
| <a name="fld-cell.colspan"></a>`colspan` | `int` |  |
| <a name="fld-cell.text"></a>`text` | `string` |  |
| <a name="fld-cell.fontsizept"></a>`fontSizePt` | `real option` |  |
| <a name="fld-cell.textcolor"></a>`textColor` | `Color.t option` |  |
| <a name="fld-cell.fill"></a>`fill` | `Color.t option` |  |
| <a name="fld-cell.borderwidthpt"></a>`borderWidthPt` | `real option` |  |
| <a name="fld-cell.bordercolor"></a>`borderColor` | `Color.t option` |  |
| <a name="fld-cell.sides"></a>`sides` | `sides option` |  |
| <a name="fld-cell.cornerradiuspt"></a>`cornerRadiusPt` | `real` |  |
| <a name="fld-cell.paddingpt"></a>`paddingPt` | `real option` |  |
| <a name="fld-cell.halign"></a>`hAlign` | `h_align` |  |
| <a name="fld-cell.valign"></a>`vAlign` | `v_align` |  |
| <a name="fld-cell.minwidthpt"></a>`minWidthPt` | `real` |  |
| <a name="fld-cell.minheightpt"></a>`minHeightPt` | `real` |  |
| <a name="fld-cell.port"></a>`port` | `string option` |  |

### <a name="type-table"></a>`table`

```sml
type table = {
  cells : cell list,
  cellSpacingPt : real,
  paddingPt : real,
  borderWidthPt : real,
  borderColor : Color.t,
  fill : Color.t option,
  cornerRadiusPt : real,
  sides : sides,
  defaultTextColor : Color.t,
  maxCellWidthPt : real option
}
```

Grid table specification with spacing, outer border, background, and defaults.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table.cells"></a>`cells` | `cell list` |  |
| <a name="fld-table.cellspacingpt"></a>`cellSpacingPt` | `real` |  |
| <a name="fld-table.paddingpt"></a>`paddingPt` | `real` |  |
| <a name="fld-table.borderwidthpt"></a>`borderWidthPt` | `real` |  |
| <a name="fld-table.bordercolor"></a>`borderColor` | `Color.t` |  |
| <a name="fld-table.fill"></a>`fill` | `Color.t option` |  |
| <a name="fld-table.cornerradiuspt"></a>`cornerRadiusPt` | `real` |  |
| <a name="fld-table.sides"></a>`sides` | `sides` |  |
| <a name="fld-table.defaulttextcolor"></a>`defaultTextColor` | `Color.t` |  |
| <a name="fld-table.maxcellwidthpt"></a>`maxCellWidthPt` | `real option` |  |

## Defaults and presets

### <a name="val-allsides"></a>`allSides`

```sml
val allSides : sides
```

Border visibility record with all four sides enabled.

**Example** `#left allSides andalso #bottom allSides`

### <a name="val-nosides"></a>`noSides`

```sml
val noSides : sides
```

Border visibility record with all four sides disabled.

**Example** `not (#top noSides) andalso not (#right noSides)`

### <a name="val-defaultcell"></a>`defaultCell`

```sml
val defaultCell : {row : int, col : int, text : string} -> cell
```

`defaultCell {row, col, text}` builds a 1x1 centered cell at `(row, col)` with inherited table styling.

**Example** `#rowspan (defaultCell {row = 1, col = 2, text = "x"}) = 1 andalso #colspan (defaultCell {row = 1, col = 2, text = "x"}) = 1`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultcell.row"></a>`row` | `int` |  |
| <a name="fld-defaultcell.col"></a>`col` | `int` |  |
| <a name="fld-defaultcell.text"></a>`text` | `string` |  |

### <a name="val-emptytable"></a>`emptyTable`

```sml
val emptyTable : table
```

Empty table template with 0 pt cell spacing, 6 pt padding, 1 pt black border, and no cells.

**Example** `List.null (#cells emptyTable) andalso Real.== (#paddingPt emptyTable, 6.0)`

## Constraint-solved layout and Graphviz record parser

### <a name="val-layout"></a>`layout`

```sml
val layout : {
  book : FontBook.t,
  typeface : FontBook.typeface_pair,
  defaultSizePt : real,
  table : table
} -> {
  node : Draw.node,
  bounds : Geom2d.box,
  ports : (string * Geom2d.box) list
}
```

`layout cfg` solves grid column widths and row heights and renders [`table`](#type-table) to a [`Draw.node`](../sig/DRAW.md#type-node).

Typesets cell text including inline LaTeX `$...$` via [`FontLayout.layoutMixedMath`](../../font/sig/FONT_LAYOUT.md#val-layoutmixedmath) and returns overall `bounds` and named `ports`.

**Example** `let val b = FontBook.default () val tbl = {cells = [defaultCell {row = 0, col = 0, text = "A"}, defaultCell {row = 0, col = 1, text = "$x^2$"}], cellSpacingPt = 0.0, paddingPt = 4.0, borderWidthPt = 1.0, borderColor = Color.black, fill = NONE, cornerRadiusPt = 0.0, sides = allSides, defaultTextColor = Color.black, maxCellWidthPt = NONE} val r = layout {book = b, typeface = FontBook.latinModernPair, defaultSizePt = 10.0, table = tbl} in #maxX (#bounds r) > 0.0 andalso #maxY (#bounds r) > 0.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layout.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-layout.typeface"></a>`typeface` | `FontBook.typeface_pair` |  |
| <a name="fld-layout.defaultsizept"></a>`defaultSizePt` | `real` |  |
| <a name="fld-layout.table"></a>`table` | `table` |  |

### <a name="val-parserecord"></a>`parseRecord`

```sml
val parseRecord : string -> table
```

`parseRecord spec` parses a Graphviz `record`/`Mrecord` label string into a grid [`table`](#type-table).

Supports alternating `{...}` horizontal/vertical groups, `|` dividers, `<port>` tags, and `\n`/`\l`/`\r` line breaks.

**Example** `let val t = parseRecord "{a|<p>b|{c|d}}" in List.length (#cells t) = 4 end`

---

<sub>Generated by runedoc from lib/draw/draw\_table\_sig.sml; do not edit.</sub>
