# signature DOT_HTML

[DOT](../README.md) &rsaquo; Data formats &rsaquo; **DOT_HTML**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/dot/dot\_html\_sig.sml](../../../../lib/dot/dot_html_sig.sml) |

## Synopsis

```sml
signature DOT_HTML
structure DotHtml :> DOT_HTML
```

| Implementation |  | Source |
| --- | --- | --- |
| [`DotHtml`](../str/DotHtml.md) | Graphviz HTML-like label AST and iterative depth-capped parser. | [lib/dot/dot\_html.sml](../../../../lib/dot/dot_html.sml) |

Graphviz HTML-like label AST and iterative depth-capped parser with W3C
HTML entity decoding via `lib/entities`.

## Interface

<pre>
signature DOT_HTML =
sig
  datatype <a href="#type-align">align</a> = <a href="#con-alignleft">AlignLeft</a> | <a href="#con-aligncenter">AlignCenter</a> | <a href="#con-alignright">AlignRight</a> | <a href="#con-aligntext">AlignText</a>
  datatype <a href="#type-valign">valign</a> = <a href="#con-valigntop">VAlignTop</a> | <a href="#con-valignmiddle">VAlignMiddle</a> | <a href="#con-valignbottom">VAlignBottom</a>
  datatype <a href="#type-scale_mode">scale_mode</a> = <a href="#con-scalefalse">ScaleFalse</a> | <a href="#con-scaletrue">ScaleTrue</a> | <a href="#con-scalewidth">ScaleWidth</a> | <a href="#con-scaleheight">ScaleHeight</a> | <a href="#con-scaleboth">ScaleBoth</a>
  type <a href="#type-font_spec">font_spec</a> = {
    <a href="#fld-font_spec.color">color</a> : string option,
    <a href="#fld-font_spec.face">face</a> : string option,
    <a href="#fld-font_spec.pointsize">pointSize</a> : real option,
    <a href="#fld-font_spec.rawattrs">rawAttrs</a> : (string * string) list
  }
  type <a href="#type-table_attrs">table_attrs</a> = {
    <a href="#fld-table_attrs.align">align</a> : align option,
    <a href="#fld-table_attrs.balign">balign</a> : align option,
    <a href="#fld-table_attrs.bgcolor">bgcolor</a> : string option,
    <a href="#fld-table_attrs.border">border</a> : int option,
    <a href="#fld-table_attrs.cellborder">cellborder</a> : int option,
    <a href="#fld-table_attrs.cellpadding">cellpadding</a> : int option,
    <a href="#fld-table_attrs.cellspacing">cellspacing</a> : int option,
    <a href="#fld-table_attrs.color">color</a> : string option,
    <a href="#fld-table_attrs.columns">columns</a> : string option,
    <a href="#fld-table_attrs.fixedsize">fixedsize</a> : bool option,
    <a href="#fld-table_attrs.gradientangle">gradientangle</a> : int option,
    <a href="#fld-table_attrs.height">height</a> : int option,
    <a href="#fld-table_attrs.href">href</a> : string option,
    <a href="#fld-table_attrs.id">id</a> : string option,
    <a href="#fld-table_attrs.port">port</a> : string option,
    <a href="#fld-table_attrs.rows">rows</a> : string option,
    <a href="#fld-table_attrs.sides">sides</a> : string option,
    <a href="#fld-table_attrs.style">style</a> : string option,
    <a href="#fld-table_attrs.target">target</a> : string option,
    <a href="#fld-table_attrs.title">title</a> : string option,
    <a href="#fld-table_attrs.tooltip">tooltip</a> : string option,
    <a href="#fld-table_attrs.valign">valign</a> : valign option,
    <a href="#fld-table_attrs.width">width</a> : int option,
    <a href="#fld-table_attrs.rawattrs">rawAttrs</a> : (string * string) list
  }
  type <a href="#type-td_attrs">td_attrs</a> = {
    <a href="#fld-td_attrs.align">align</a> : align option,
    <a href="#fld-td_attrs.balign">balign</a> : align option,
    <a href="#fld-td_attrs.bgcolor">bgcolor</a> : string option,
    <a href="#fld-td_attrs.border">border</a> : int option,
    <a href="#fld-td_attrs.cellpadding">cellpadding</a> : int option,
    <a href="#fld-td_attrs.cellspacing">cellspacing</a> : int option,
    <a href="#fld-td_attrs.color">color</a> : string option,
    <a href="#fld-td_attrs.colspan">colspan</a> : int,
    <a href="#fld-td_attrs.fixedsize">fixedsize</a> : bool option,
    <a href="#fld-td_attrs.gradientangle">gradientangle</a> : int option,
    <a href="#fld-td_attrs.height">height</a> : int option,
    <a href="#fld-td_attrs.href">href</a> : string option,
    <a href="#fld-td_attrs.id">id</a> : string option,
    <a href="#fld-td_attrs.port">port</a> : string option,
    <a href="#fld-td_attrs.rowspan">rowspan</a> : int,
    <a href="#fld-td_attrs.sides">sides</a> : string option,
    <a href="#fld-td_attrs.style">style</a> : string option,
    <a href="#fld-td_attrs.target">target</a> : string option,
    <a href="#fld-td_attrs.title">title</a> : string option,
    <a href="#fld-td_attrs.tooltip">tooltip</a> : string option,
    <a href="#fld-td_attrs.valign">valign</a> : valign option,
    <a href="#fld-td_attrs.width">width</a> : int option,
    <a href="#fld-td_attrs.rawattrs">rawAttrs</a> : (string * string) list
  }
  datatype <a href="#type-inline">inline</a> =
      <a href="#con-text">Text</a> of string
    | <a href="#con-br">Br</a> of align option
    | <a href="#con-bold">Bold</a> of inline list
    | <a href="#con-italic">Italic</a> of inline list
    | <a href="#con-underline">Underline</a> of inline list
    | <a href="#con-overline">Overline</a> of inline list
    | <a href="#con-strike">Strike</a> of inline list
    | <a href="#con-sub">Sub</a> of inline list
    | <a href="#con-sup">Sup</a> of inline list
    | <a href="#con-font">Font</a> of font_spec * inline list
    | <a href="#con-img">Img</a> of {<a href="#fld-img.src">src</a> : string, <a href="#fld-img.scale">scale</a> : scale_mode option, <a href="#fld-img.rawattrs">rawAttrs</a> : (string * string) list}
  datatype <a href="#type-html_label">html_label</a> =
      <a href="#con-inline">Inline</a> of inline list
    | <a href="#con-table">Table</a> of table
  and <a href="#type-cell_content">cell_content</a> =
      <a href="#con-cellempty">CellEmpty</a>
    | <a href="#con-cellinline">CellInline</a> of inline list
    | <a href="#con-celltable">CellTable</a> of table
  and <a href="#type-td">td</a> = <a href="#con-td">Td</a> of {
    <a href="#fld-td.attrs">attrs</a> : td_attrs,
    <a href="#fld-td.content">content</a> : cell_content
  }
  and <a href="#type-tr_item">tr_item</a> =
      <a href="#con-tdcell">TdCell</a> of td
    | <a href="#con-vr">Vr</a>
  and <a href="#type-table_row">table_row</a> =
      <a href="#con-tr">Tr</a> of {<a href="#fld-tr.attrs">attrs</a> : (string * string) list, <a href="#fld-tr.cells">cells</a> : tr_item list}
    | <a href="#con-hr">Hr</a>
  and <a href="#type-table">table</a> = <a href="#con-tablenode">TableNode</a> of {
    <a href="#fld-tablenode.attrs">attrs</a> : table_attrs,
    <a href="#fld-tablenode.rows">rows</a> : table_row list
  }
  val <a href="#val-parse">parse</a> : string -&gt; html_label
  val <a href="#val-parsewithlimits">parseWithLimits</a> : DotLimits.limits -&gt; string -&gt; html_label
  val <a href="#val-tostring">toString</a> : html_label -&gt; string
  val <a href="#val-toplaintext">toPlainText</a> : html_label -&gt; string
  val <a href="#val-collectports">collectPorts</a> : html_label -&gt; string list
end
</pre>

### <a name="type-align"></a>`align`

```sml
datatype align = AlignLeft | AlignCenter | AlignRight | AlignText
```

Horizontal alignment inside `<TABLE>`, `<TD>`, or `<BR/>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-alignleft"></a>`AlignLeft` |  |  |
| <a name="con-aligncenter"></a>`AlignCenter` |  |  |
| <a name="con-alignright"></a>`AlignRight` |  |  |
| <a name="con-aligntext"></a>`AlignText` |  |  |

### <a name="type-valign"></a>`valign`

```sml
datatype valign = VAlignTop | VAlignMiddle | VAlignBottom
```

Vertical alignment inside `<TABLE>` or `<TD>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valigntop"></a>`VAlignTop` |  |  |
| <a name="con-valignmiddle"></a>`VAlignMiddle` |  |  |
| <a name="con-valignbottom"></a>`VAlignBottom` |  |  |

### <a name="type-scale_mode"></a>`scale_mode`

```sml
datatype scale_mode = ScaleFalse | ScaleTrue | ScaleWidth | ScaleHeight | ScaleBoth
```

Image scaling mode for `<IMG/>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-scalefalse"></a>`ScaleFalse` |  |  |
| <a name="con-scaletrue"></a>`ScaleTrue` |  |  |
| <a name="con-scalewidth"></a>`ScaleWidth` |  |  |
| <a name="con-scaleheight"></a>`ScaleHeight` |  |  |
| <a name="con-scaleboth"></a>`ScaleBoth` |  |  |

### <a name="type-font_spec"></a>`font_spec`

```sml
type font_spec = {
  color : string option,
  face : string option,
  pointSize : real option,
  rawAttrs : (string * string) list
}
```

Attributes of a `<FONT>` inline formatting element.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-font_spec.color"></a>`color` | `string option` |  |
| <a name="fld-font_spec.face"></a>`face` | `string option` |  |
| <a name="fld-font_spec.pointsize"></a>`pointSize` | `real option` |  |
| <a name="fld-font_spec.rawattrs"></a>`rawAttrs` | `(string * string) list` |  |

### <a name="type-table_attrs"></a>`table_attrs`

```sml
type table_attrs = {
  align : align option,
  balign : align option,
  bgcolor : string option,
  border : int option,
  cellborder : int option,
  cellpadding : int option,
  cellspacing : int option,
  color : string option,
  columns : string option,
  fixedsize : bool option,
  gradientangle : int option,
  height : int option,
  href : string option,
  id : string option,
  port : string option,
  rows : string option,
  sides : string option,
  style : string option,
  target : string option,
  title : string option,
  tooltip : string option,
  valign : valign option,
  width : int option,
  rawAttrs : (string * string) list
}
```

Attributes of a `<TABLE>` element.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table_attrs.align"></a>`align` | `align option` |  |
| <a name="fld-table_attrs.balign"></a>`balign` | `align option` |  |
| <a name="fld-table_attrs.bgcolor"></a>`bgcolor` | `string option` |  |
| <a name="fld-table_attrs.border"></a>`border` | `int option` |  |
| <a name="fld-table_attrs.cellborder"></a>`cellborder` | `int option` |  |
| <a name="fld-table_attrs.cellpadding"></a>`cellpadding` | `int option` |  |
| <a name="fld-table_attrs.cellspacing"></a>`cellspacing` | `int option` |  |
| <a name="fld-table_attrs.color"></a>`color` | `string option` |  |
| <a name="fld-table_attrs.columns"></a>`columns` | `string option` |  |
| <a name="fld-table_attrs.fixedsize"></a>`fixedsize` | `bool option` |  |
| <a name="fld-table_attrs.gradientangle"></a>`gradientangle` | `int option` |  |
| <a name="fld-table_attrs.height"></a>`height` | `int option` |  |
| <a name="fld-table_attrs.href"></a>`href` | `string option` |  |
| <a name="fld-table_attrs.id"></a>`id` | `string option` |  |
| <a name="fld-table_attrs.port"></a>`port` | `string option` |  |
| <a name="fld-table_attrs.rows"></a>`rows` | `string option` |  |
| <a name="fld-table_attrs.sides"></a>`sides` | `string option` |  |
| <a name="fld-table_attrs.style"></a>`style` | `string option` |  |
| <a name="fld-table_attrs.target"></a>`target` | `string option` |  |
| <a name="fld-table_attrs.title"></a>`title` | `string option` |  |
| <a name="fld-table_attrs.tooltip"></a>`tooltip` | `string option` |  |
| <a name="fld-table_attrs.valign"></a>`valign` | `valign option` |  |
| <a name="fld-table_attrs.width"></a>`width` | `int option` |  |
| <a name="fld-table_attrs.rawattrs"></a>`rawAttrs` | `(string * string) list` |  |

### <a name="type-td_attrs"></a>`td_attrs`

```sml
type td_attrs = {
  align : align option,
  balign : align option,
  bgcolor : string option,
  border : int option,
  cellpadding : int option,
  cellspacing : int option,
  color : string option,
  colspan : int,
  fixedsize : bool option,
  gradientangle : int option,
  height : int option,
  href : string option,
  id : string option,
  port : string option,
  rowspan : int,
  sides : string option,
  style : string option,
  target : string option,
  title : string option,
  tooltip : string option,
  valign : valign option,
  width : int option,
  rawAttrs : (string * string) list
}
```

Attributes of a `<TD>` table cell element.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-td_attrs.align"></a>`align` | `align option` |  |
| <a name="fld-td_attrs.balign"></a>`balign` | `align option` |  |
| <a name="fld-td_attrs.bgcolor"></a>`bgcolor` | `string option` |  |
| <a name="fld-td_attrs.border"></a>`border` | `int option` |  |
| <a name="fld-td_attrs.cellpadding"></a>`cellpadding` | `int option` |  |
| <a name="fld-td_attrs.cellspacing"></a>`cellspacing` | `int option` |  |
| <a name="fld-td_attrs.color"></a>`color` | `string option` |  |
| <a name="fld-td_attrs.colspan"></a>`colspan` | `int` |  |
| <a name="fld-td_attrs.fixedsize"></a>`fixedsize` | `bool option` |  |
| <a name="fld-td_attrs.gradientangle"></a>`gradientangle` | `int option` |  |
| <a name="fld-td_attrs.height"></a>`height` | `int option` |  |
| <a name="fld-td_attrs.href"></a>`href` | `string option` |  |
| <a name="fld-td_attrs.id"></a>`id` | `string option` |  |
| <a name="fld-td_attrs.port"></a>`port` | `string option` |  |
| <a name="fld-td_attrs.rowspan"></a>`rowspan` | `int` |  |
| <a name="fld-td_attrs.sides"></a>`sides` | `string option` |  |
| <a name="fld-td_attrs.style"></a>`style` | `string option` |  |
| <a name="fld-td_attrs.target"></a>`target` | `string option` |  |
| <a name="fld-td_attrs.title"></a>`title` | `string option` |  |
| <a name="fld-td_attrs.tooltip"></a>`tooltip` | `string option` |  |
| <a name="fld-td_attrs.valign"></a>`valign` | `valign option` |  |
| <a name="fld-td_attrs.width"></a>`width` | `int option` |  |
| <a name="fld-td_attrs.rawattrs"></a>`rawAttrs` | `(string * string) list` |  |

### <a name="type-inline"></a>`inline`

```sml
datatype inline =
    Text of string
  | Br of align option
  | Bold of inline list
  | Italic of inline list
  | Underline of inline list
  | Overline of inline list
  | Strike of inline list
  | Sub of inline list
  | Sup of inline list
  | Font of font_spec * inline list
  | Img of {src : string, scale : scale_mode option, rawAttrs : (string * string) list}
```

Inline text, break, font, style, and image elements.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-text"></a>`Text` | `string` |  |
| <a name="con-br"></a>`Br` | `align option` |  |
| <a name="con-bold"></a>`Bold` | `inline list` |  |
| <a name="con-italic"></a>`Italic` | `inline list` |  |
| <a name="con-underline"></a>`Underline` | `inline list` |  |
| <a name="con-overline"></a>`Overline` | `inline list` |  |
| <a name="con-strike"></a>`Strike` | `inline list` |  |
| <a name="con-sub"></a>`Sub` | `inline list` |  |
| <a name="con-sup"></a>`Sup` | `inline list` |  |
| <a name="con-font"></a>`Font` | `font_spec * inline list` |  |
| <a name="con-img"></a>`Img` | `{src : string, scale : scale_mode option, rawAttrs : (string * string) list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-img.src"></a>`src` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-img.scale"></a>`scale` | `scale_mode option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-img.rawattrs"></a>`rawAttrs` | `(string * string) list` |  |

### <a name="type-html_label"></a>`html_label`

```sml
datatype html_label =
    Inline of inline list
  | Table of table
```

Root of a Graphviz HTML-like label: inline markup or a `<TABLE>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-inline"></a>`Inline` | `inline list` |  |
| <a name="con-table"></a>`Table` | `table` |  |

### <a name="type-cell_content"></a>`cell_content`

```sml
datatype cell_content =
    CellEmpty
  | CellInline of inline list
  | CellTable of table
```

Content inside a `<TD>` cell.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cellempty"></a>`CellEmpty` |  |  |
| <a name="con-cellinline"></a>`CellInline` | `inline list` |  |
| <a name="con-celltable"></a>`CellTable` | `table` |  |

### <a name="type-td"></a>`td`

```sml
datatype td = Td of {
  attrs : td_attrs,
  content : cell_content
}
```

A `<TD>` cell with attributes and content.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-td"></a>`Td` | `{ attrs : td_attrs, content : cell_content }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-td.attrs"></a>`attrs` | `td_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-td.content"></a>`content` | `cell_content` |  |

### <a name="type-tr_item"></a>`tr_item`

```sml
datatype tr_item =
    TdCell of td
  | Vr
```

An item inside a `<TR>` row: a `<TD>` cell or a vertical rule `<VR/>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tdcell"></a>`TdCell` | `td` |  |
| <a name="con-vr"></a>`Vr` |  |  |

### <a name="type-table_row"></a>`table_row`

```sml
datatype table_row =
    Tr of {attrs : (string * string) list, cells : tr_item list}
  | Hr
```

A row inside a `<TABLE>`: a `<TR>` element or a horizontal rule `<HR/>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tr"></a>`Tr` | `{attrs : (string * string) list, cells : tr_item list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tr.attrs"></a>`attrs` | `(string * string) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tr.cells"></a>`cells` | `tr_item list` |  |
| <a name="con-hr"></a>`Hr` |  |  |

### <a name="type-table"></a>`table`

```sml
datatype table = TableNode of {
  attrs : table_attrs,
  rows : table_row list
}
```

A `<TABLE>` element with attributes and rows.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tablenode"></a>`TableNode` | `{ attrs : table_attrs, rows : table_row list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablenode.attrs"></a>`attrs` | `table_attrs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tablenode.rows"></a>`rows` | `table_row list` |  |

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> html_label
```

`parse s` parses a Graphviz HTML-like label string (without outer `< >` delimiters)
under [`DotLimits.defaultLimits`](../sig/DOT_LIMITS.md#val-defaultlimits).

Decodes W3C named entities (`&amp;`, `&copy;`, `&alpha;`, ...) via [`Entities`](../../entities/str/Entities.md)
and numeric `&#...;` / `&#x...;` character references.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `HtmlError` or `LimitExceeded`.

**Example** `case DotHtml.parse "<B>hi &amp; bye</B>" of DotHtml.Inline [DotHtml.Bold [DotHtml.Text "hi & bye"]] => true | _ => false`

### <a name="val-parsewithlimits"></a>`parseWithLimits`

```sml
val parseWithLimits : DotLimits.limits -> string -> html_label
```

`parseWithLimits lim s` parses an HTML-like label while enforcing `lim`.

**Raises** [`DotError.DotError`](../sig/DOT_ERROR.md#exn-doterror) with `HtmlError` or `LimitExceeded`.

### <a name="val-tostring"></a>`toString`

```sml
val toString : html_label -> string
```

`toString lbl` formats `lbl` back into HTML-like label markup (without outer `< >`).

**Example** `DotHtml.toString (DotHtml.parse "<B>x</B>") = "<B>x</B>"`

### <a name="val-toplaintext"></a>`toPlainText`

```sml
val toPlainText : html_label -> string
```

`toPlainText lbl` extracts plain UTF-8 text from `lbl` (stripping tags and inserting spaces/newlines).

**Example** `DotHtml.toPlainText (DotHtml.parse "<B>a</B><BR/>b") = "a\nb"`

### <a name="val-collectports"></a>`collectPorts`

```sml
val collectPorts : html_label -> string list
```

`collectPorts lbl` lists all `PORT` attribute names occurring in `lbl` in document order.

**Example** `DotHtml.collectPorts (DotHtml.parse "<TABLE><TR><TD PORT=\"p0\">x</TD></TR></TABLE>") = ["p0"]`

---

<sub>Generated by runedoc from lib/dot/dot\_html\_sig.sml; do not edit.</sub>
