# signature ODF_ODT

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; **ODF_ODT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 49 of 49 entries documented |
| Tests | not listed |
| Source | [lib/odf/odf\_odt\_sig.sml](../../../../lib/odf/odf_odt_sig.sml) |

## Synopsis

```sml
signature ODF_ODT
structure OdfOdt :> ODF_ODT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OdfOdt`](../str/OdfOdt.md) | OASIS ODF Part 3 Text Documents (.odt/.ott/.fodt/.odm) reader, creator, and lossless surgical editor (docs/plans/lib/odf.md, M5-M6). | [lib/odf/odf\_odt.sml](../../../../lib/odf/odf_odt.sml) |

OASIS ODF Part 3 Text Documents (`.odt`, `.ott`, `.fodt`, `.odm`):
exact section 6.1.2 `<text:s>`/`<text:tab/>`/`<text:line-break/>` whitespace
codec, rich block reader, RELAX-NG-valid creator, and preservation-first
lossless surgical editor over [`OdfPackage.editor`](../../odf-package/sig/ODF_PACKAGE.md#type-editor).

## Contents

[Reading &amp; Inspection](#reading--inspection) &middot;
[Creation &amp; Lossless Surgical Editor](#creation--lossless-surgical-editor)

## Interface

<pre>
signature ODF_ODT =
sig
  type <a href="#type-document">document</a>
  type <a href="#type-editor">editor</a>
  type <a href="#type-table_cell">table_cell</a> = {
    <a href="#fld-table_cell.text">text</a> : string,
    <a href="#fld-table_cell.colspan">colSpan</a> : int,
    <a href="#fld-table_cell.rowspan">rowSpan</a> : int,
    <a href="#fld-table_cell.stylename">styleName</a> : string option
  }
  datatype <a href="#type-block">block</a> =
      <a href="#con-heading">Heading</a> of {<a href="#fld-heading.level">level</a> : int, <a href="#fld-heading.text">text</a> : string, <a href="#fld-heading.stylename">styleName</a> : string option}
    | <a href="#con-paragraph">Paragraph</a> of {<a href="#fld-paragraph.text">text</a> : string, <a href="#fld-paragraph.stylename">styleName</a> : string option}
    | <a href="#con-listblock">ListBlock</a> of {<a href="#fld-listblock.items">items</a> : string list, <a href="#fld-listblock.stylename">styleName</a> : string option}
    | <a href="#con-tableblock">TableBlock</a> of {<a href="#fld-tableblock.name">name</a> : string option, <a href="#fld-tableblock.rows">rows</a> : table_cell list list}
    | <a href="#con-sectionblock">SectionBlock</a> of {<a href="#fld-sectionblock.name">name</a> : string, <a href="#fld-sectionblock.blocks">blocks</a> : block list}
    | <a href="#con-otherblock">OtherBlock</a> of Xml.element
  type <a href="#type-note">note</a> = {
    <a href="#fld-note.id">id</a> : string option,
    <a href="#fld-note.isendnote">isEndnote</a> : bool,
    <a href="#fld-note.citation">citation</a> : string option,
    <a href="#fld-note.text">text</a> : string
  }
  type <a href="#type-annotation">annotation</a> = {
    <a href="#fld-annotation.creator">creator</a> : string option,
    <a href="#fld-annotation.date">date</a> : string option,
    <a href="#fld-annotation.text">text</a> : string
  }
  type <a href="#type-tracked_change">tracked_change</a> = {
    <a href="#fld-tracked_change.id">id</a> : string,
    <a href="#fld-tracked_change.kind">kind</a> : string,
    <a href="#fld-tracked_change.creator">creator</a> : string option,
    <a href="#fld-tracked_change.date">date</a> : string option
  }
  val <a href="#val-decodewhitespacenodes">decodeWhitespaceNodes</a> : Xml.node list -&gt; string
  val <a href="#val-encodewhitespacenodes">encodeWhitespaceNodes</a> : string -&gt; Xml.node list
  val <a href="#val-frompackage">fromPackage</a> : OdfPackage.package -&gt; document
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; document
  val <a href="#val-openfile">openFile</a> : string -&gt; document
  val <a href="#val-close">close</a> : document -&gt; unit
  val <a href="#val-packageof">packageOf</a> : document -&gt; OdfPackage.package
  val <a href="#val-stylesheet">styleSheet</a> : document -&gt; OdfStyle.style_sheet
  val <a href="#val-bodyblocks">bodyBlocks</a> : document -&gt; block list
  val <a href="#val-headers">headers</a> : document -&gt; string list
  val <a href="#val-footers">footers</a> : document -&gt; string list
  val <a href="#val-notes">notes</a> : document -&gt; note list
  val <a href="#val-annotations">annotations</a> : document -&gt; annotation list
  val <a href="#val-trackedchanges">trackedChanges</a> : document -&gt; tracked_change list
  val <a href="#val-userfields">userFields</a> : document -&gt; (string * string) list
  val <a href="#val-extracttext">extractText</a> : document -&gt; string
  val <a href="#val-topretty">toPretty</a> : document -&gt; unit Pretty.doc
  val <a href="#val-createeditor">createEditor</a> : {<a href="#fld-createeditor.version">version</a> : OdfNs.odf_version} -&gt; editor
  val <a href="#val-editdocument">editDocument</a> : document -&gt; editor
  val <a href="#val-editbytes">editBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-editfile">editFile</a> : string -&gt; editor
  val <a href="#val-closeeditor">closeEditor</a> : editor -&gt; unit
  val <a href="#val-packageeditor">packageEditor</a> : editor -&gt; OdfPackage.editor
  val <a href="#val-appendheading">appendHeading</a> : editor -&gt; {<a href="#fld-appendheading.level">level</a> : int, <a href="#fld-appendheading.text">text</a> : string, <a href="#fld-appendheading.stylename">styleName</a> : string option} -&gt; unit
  val <a href="#val-appendparagraph">appendParagraph</a> : editor -&gt; {<a href="#fld-appendparagraph.text">text</a> : string, <a href="#fld-appendparagraph.stylename">styleName</a> : string option} -&gt; unit
  val <a href="#val-appendlist">appendList</a> : editor -&gt; {<a href="#fld-appendlist.items">items</a> : string list, <a href="#fld-appendlist.stylename">styleName</a> : string option} -&gt; unit
  val <a href="#val-appendtable">appendTable</a> : editor -&gt; {<a href="#fld-appendtable.name">name</a> : string, <a href="#fld-appendtable.rows">rows</a> : string list list} -&gt; unit
  val <a href="#val-settablecelltext">setTableCellText</a> : editor -&gt; {<a href="#fld-settablecelltext.tableidx">tableIdx</a> : int, <a href="#fld-settablecelltext.row">row</a> : int, <a href="#fld-settablecelltext.col">col</a> : int, <a href="#fld-settablecelltext.text">text</a> : string} -&gt; bool
  val <a href="#val-replacetext">replaceText</a> : editor -&gt; {<a href="#fld-replacetext.find">find</a> : string, <a href="#fld-replacetext.replace">replace</a> : string} -&gt; int
  val <a href="#val-setuserfield">setUserField</a> : editor -&gt; {<a href="#fld-setuserfield.name">name</a> : string, <a href="#fld-setuserfield.value">value</a> : string} -&gt; unit
  val <a href="#val-addimage">addImage</a> : editor -&gt; {<a href="#fld-addimage.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-addimage.widthmm">widthMm</a> : real option, <a href="#fld-addimage.heightmm">heightMm</a> : real option, <a href="#fld-addimage.caption">caption</a> : string option} -&gt; string
  val <a href="#val-addmath">addMath</a> : editor -&gt; {<a href="#fld-addmath.formula">formula</a> : OdfMath.mathml, <a href="#fld-addmath.widthmm">widthMm</a> : real, <a href="#fld-addmath.heightmm">heightMm</a> : real} -&gt; string
  val <a href="#val-addcomment">addComment</a> : editor -&gt; {<a href="#fld-addcomment.creator">creator</a> : string, <a href="#fld-addcomment.date">date</a> : string option, <a href="#fld-addcomment.text">text</a> : string} -&gt; unit
  val <a href="#val-addfootnote">addFootnote</a> : editor -&gt; {<a href="#fld-addfootnote.id">id</a> : string, <a href="#fld-addfootnote.citation">citation</a> : string, <a href="#fld-addfootnote.text">text</a> : string} -&gt; unit
  val <a href="#val-setheader">setHeader</a> : editor -&gt; string -&gt; unit
  val <a href="#val-setfooter">setFooter</a> : editor -&gt; string -&gt; unit
  val <a href="#val-acceptallrevisions">acceptAllRevisions</a> : editor -&gt; int
  val <a href="#val-rejectallrevisions">rejectAllRevisions</a> : editor -&gt; int
  val <a href="#val-committobytes">commitToBytes</a> : OdfPackage.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : OdfPackage.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : OdfPackage.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-committoflatxml">commitToFlatXml</a> : editor -&gt; Xml.document
end
</pre>

### <a name="type-document"></a>`document`

```sml
type document
```

An opened ODF text document.

### <a name="type-editor"></a>`editor`

```sml
type editor
```

A mutable surgical lossless edit session over an ODF text document.

### <a name="type-table_cell"></a>`table_cell`

```sml
type table_cell = {
  text : string,
  colSpan : int,
  rowSpan : int,
  styleName : string option
}
```

One cell inside an ODF `<table:table>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table_cell.text"></a>`text` | `string` |  |
| <a name="fld-table_cell.colspan"></a>`colSpan` | `int` |  |
| <a name="fld-table_cell.rowspan"></a>`rowSpan` | `int` |  |
| <a name="fld-table_cell.stylename"></a>`styleName` | `string option` |  |

### <a name="type-block"></a>`block`

```sml
datatype block =
    Heading of {level : int, text : string, styleName : string option}
  | Paragraph of {text : string, styleName : string option}
  | ListBlock of {items : string list, styleName : string option}
  | TableBlock of {name : string option, rows : table_cell list list}
  | SectionBlock of {name : string, blocks : block list}
  | OtherBlock of Xml.element
```

Top-level block inside `<office:text>`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-heading"></a>`Heading` | `{level : int, text : string, styleName : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-heading.level"></a>`level` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-heading.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-heading.stylename"></a>`styleName` | `string option` |  |
| <a name="con-paragraph"></a>`Paragraph` | `{text : string, styleName : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paragraph.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-paragraph.stylename"></a>`styleName` | `string option` |  |
| <a name="con-listblock"></a>`ListBlock` | `{items : string list, styleName : string option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-listblock.items"></a>`items` | `string list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-listblock.stylename"></a>`styleName` | `string option` |  |
| <a name="con-tableblock"></a>`TableBlock` | `{name : string option, rows : table_cell list list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tableblock.name"></a>`name` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tableblock.rows"></a>`rows` | `table_cell list list` |  |
| <a name="con-sectionblock"></a>`SectionBlock` | `{name : string, blocks : block list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sectionblock.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-sectionblock.blocks"></a>`blocks` | `block list` |  |
| <a name="con-otherblock"></a>`OtherBlock` | `Xml.element` |  |

### <a name="type-note"></a>`note`

```sml
type note = {
  id : string option,
  isEndnote : bool,
  citation : string option,
  text : string
}
```

A parsed `<text:note>` footnote or endnote.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-note.id"></a>`id` | `string option` |  |
| <a name="fld-note.isendnote"></a>`isEndnote` | `bool` |  |
| <a name="fld-note.citation"></a>`citation` | `string option` |  |
| <a name="fld-note.text"></a>`text` | `string` |  |

### <a name="type-annotation"></a>`annotation`

```sml
type annotation = {
  creator : string option,
  date : string option,
  text : string
}
```

A parsed `<office:annotation>` comment.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-annotation.creator"></a>`creator` | `string option` |  |
| <a name="fld-annotation.date"></a>`date` | `string option` |  |
| <a name="fld-annotation.text"></a>`text` | `string` |  |

### <a name="type-tracked_change"></a>`tracked_change`

```sml
type tracked_change = {
  id : string,
  kind : string,
  creator : string option,
  date : string option
}
```

A parsed `<text:changed-region>` tracked change.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tracked_change.id"></a>`id` | `string` |  |
| <a name="fld-tracked_change.kind"></a>`kind` | `string` |  |
| <a name="fld-tracked_change.creator"></a>`creator` | `string option` |  |
| <a name="fld-tracked_change.date"></a>`date` | `string option` |  |

### <a name="val-decodewhitespacenodes"></a>`decodeWhitespaceNodes`

```sml
val decodeWhitespaceNodes : Xml.node list -> string
```

`decodeWhitespaceNodes nodes` decodes ODF section 6.1.2 text nodes,
`<text:s>`, `<text:tab/>`, and `<text:line-break/>` into plain text.

**Example** `decodeWhitespaceNodes (encodeWhitespaceNodes "a   b\tc\nd") = "a   b\tc\nd"`

### <a name="val-encodewhitespacenodes"></a>`encodeWhitespaceNodes`

```sml
val encodeWhitespaceNodes : string -> Xml.node list
```

`encodeWhitespaceNodes s` encodes plain text `s` into ODF section 6.1.2
XML nodes using `<text:s text:c="..."/>`, `<text:tab/>`, and `<text:line-break/>`.

## Reading &amp; Inspection

### <a name="val-frompackage"></a>`fromPackage`

```sml
val fromPackage : OdfPackage.package -> document
```

`fromPackage pkg` wraps an opened [`OdfPackage.package`](../../odf-package/sig/ODF_PACKAGE.md#type-package) as a text document.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> document
```

`openBytes bv` opens an `.odt` or `.fodt` document from `bv`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> document
```

`openFile path` opens an `.odt` or `.fodt` document from `path`.

### <a name="val-close"></a>`close`

```sml
val close : document -> unit
```

`close doc` closes the underlying package.

### <a name="val-packageof"></a>`packageOf`

```sml
val packageOf : document -> OdfPackage.package
```

`packageOf doc` returns the underlying [`OdfPackage.package`](../../odf-package/sig/ODF_PACKAGE.md#type-package).

### <a name="val-stylesheet"></a>`styleSheet`

```sml
val styleSheet : document -> OdfStyle.style_sheet
```

`styleSheet doc` returns the combined [`OdfStyle.style_sheet`](../sig/ODF_STYLE.md#type-style_sheet).

### <a name="val-bodyblocks"></a>`bodyBlocks`

```sml
val bodyBlocks : document -> block list
```

`bodyBlocks doc` returns all top-level blocks in `<office:text>`.

### <a name="val-headers"></a>`headers`

```sml
val headers : document -> string list
```

`headers doc` extracts plain text of master-page headers from styles.xml.

### <a name="val-footers"></a>`footers`

```sml
val footers : document -> string list
```

`footers doc` extracts plain text of master-page footers from styles.xml.

### <a name="val-notes"></a>`notes`

```sml
val notes : document -> note list
```

`notes doc` extracts all footnotes and endnotes in content.xml.

### <a name="val-annotations"></a>`annotations`

```sml
val annotations : document -> annotation list
```

`annotations doc` extracts all `<office:annotation>` comments.

### <a name="val-trackedchanges"></a>`trackedChanges`

```sml
val trackedChanges : document -> tracked_change list
```

`trackedChanges doc` extracts all `<text:changed-region>` records.

### <a name="val-userfields"></a>`userFields`

```sml
val userFields : document -> (string * string) list
```

`userFields doc` returns all `(name, value)` pairs from `<text:user-field-decls>`.

### <a name="val-extracttext"></a>`extractText`

```sml
val extractText : document -> string
```

`extractText doc` extracts full document plain text in reading order.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : document -> unit Pretty.doc
```

`toPretty doc` renders a readable document summary as a `unit Pretty.doc`.

## Creation &amp; Lossless Surgical Editor

### <a name="val-createeditor"></a>`createEditor`

```sml
val createEditor : {version : OdfNs.odf_version} -> editor
```

`createEditor {version}` creates a new RELAX-NG-valid ODF text document editor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createeditor.version"></a>`version` | `OdfNs.odf_version` |  |

### <a name="val-editdocument"></a>`editDocument`

```sml
val editDocument : document -> editor
```

`editDocument doc` opens a lossless surgical editor over `doc`.

### <a name="val-editbytes"></a>`editBytes`

```sml
val editBytes : Word8Vector.vector -> editor
```

`editBytes bv` opens a lossless surgical editor over raw `.odt`/`.fodt` bytes `bv`.

### <a name="val-editfile"></a>`editFile`

```sml
val editFile : string -> editor
```

`editFile path` opens a lossless surgical editor over `.odt`/`.fodt` file `path`.

### <a name="val-closeeditor"></a>`closeEditor`

```sml
val closeEditor : editor -> unit
```

`closeEditor ed` closes the editor.

### <a name="val-packageeditor"></a>`packageEditor`

```sml
val packageEditor : editor -> OdfPackage.editor
```

`packageEditor ed` exposes the underlying [`OdfPackage.editor`](../../odf-package/sig/ODF_PACKAGE.md#type-editor) for metadata/signing/encryption.

### <a name="val-appendheading"></a>`appendHeading`

```sml
val appendHeading : editor -> {level : int, text : string, styleName : string option} -> unit
```

`appendHeading ed {level, text, styleName}` appends `<text:h>` to `<office:text>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-appendheading.level"></a>`level` | `int` |  |
| <a name="fld-appendheading.text"></a>`text` | `string` |  |
| <a name="fld-appendheading.stylename"></a>`styleName` | `string option` |  |

### <a name="val-appendparagraph"></a>`appendParagraph`

```sml
val appendParagraph : editor -> {text : string, styleName : string option} -> unit
```

`appendParagraph ed {text, styleName}` appends `<text:p>` with section 6.1.2 whitespace encoding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-appendparagraph.text"></a>`text` | `string` |  |
| <a name="fld-appendparagraph.stylename"></a>`styleName` | `string option` |  |

### <a name="val-appendlist"></a>`appendList`

```sml
val appendList : editor -> {items : string list, styleName : string option} -> unit
```

`appendList ed {items, styleName}` appends a `<text:list>` block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-appendlist.items"></a>`items` | `string list` |  |
| <a name="fld-appendlist.stylename"></a>`styleName` | `string option` |  |

### <a name="val-appendtable"></a>`appendTable`

```sml
val appendTable : editor -> {name : string, rows : string list list} -> unit
```

`appendTable ed {name, rows}` appends a `<table:table>` block.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-appendtable.name"></a>`name` | `string` |  |
| <a name="fld-appendtable.rows"></a>`rows` | `string list list` |  |

### <a name="val-settablecelltext"></a>`setTableCellText`

```sml
val setTableCellText : editor -> {tableIdx : int, row : int, col : int, text : string} -> bool
```

`setTableCellText ed {tableIdx, row, col, text}` surgically updates one cell (0-based) inside a table.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-settablecelltext.tableidx"></a>`tableIdx` | `int` |  |
| <a name="fld-settablecelltext.row"></a>`row` | `int` |  |
| <a name="fld-settablecelltext.col"></a>`col` | `int` |  |
| <a name="fld-settablecelltext.text"></a>`text` | `string` |  |

### <a name="val-replacetext"></a>`replaceText`

```sml
val replaceText : editor -> {find : string, replace : string} -> int
```

`replaceText ed {find, replace}` replaces all occurrences of `find` with `replace` across body paragraphs/headings/tables, returning replacement count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-replacetext.find"></a>`find` | `string` |  |
| <a name="fld-replacetext.replace"></a>`replace` | `string` |  |

### <a name="val-setuserfield"></a>`setUserField`

```sml
val setUserField : editor -> {name : string, value : string} -> unit
```

`setUserField ed {name, value}` sets or adds a `<text:user-field-decl>` and updates matching `<text:user-field-get>` elements.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setuserfield.name"></a>`name` | `string` |  |
| <a name="fld-setuserfield.value"></a>`value` | `string` |  |

### <a name="val-addimage"></a>`addImage`

```sml
val addImage : editor -> {bytes : Word8Vector.vector, widthMm : real option, heightMm : real option, caption : string option} -> string
```

`addImage ed {bytes, widthMm, heightMm, caption}` embeds a PNG/JPEG/TIFF image under `Pictures/` and appends a `<draw:frame>` paragraph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addimage.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-addimage.widthmm"></a>`widthMm` | `real option` |  |
| <a name="fld-addimage.heightmm"></a>`heightMm` | `real option` |  |
| <a name="fld-addimage.caption"></a>`caption` | `string option` |  |

### <a name="val-addmath"></a>`addMath`

```sml
val addMath : editor -> {formula : OdfMath.mathml, widthMm : real, heightMm : real} -> string
```

`addMath ed {formula, widthMm, heightMm}` embeds a MathML formula subdocument (`Object N/content.xml`) and appends a `<draw:frame>` paragraph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addmath.formula"></a>`formula` | `OdfMath.mathml` |  |
| <a name="fld-addmath.widthmm"></a>`widthMm` | `real` |  |
| <a name="fld-addmath.heightmm"></a>`heightMm` | `real` |  |

### <a name="val-addcomment"></a>`addComment`

```sml
val addComment : editor -> {creator : string, date : string option, text : string} -> unit
```

`addComment ed {creator, date, text}` appends an `<office:annotation>` comment paragraph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addcomment.creator"></a>`creator` | `string` |  |
| <a name="fld-addcomment.date"></a>`date` | `string option` |  |
| <a name="fld-addcomment.text"></a>`text` | `string` |  |

### <a name="val-addfootnote"></a>`addFootnote`

```sml
val addFootnote : editor -> {id : string, citation : string, text : string} -> unit
```

`addFootnote ed {id, citation, text}` appends a footnote inside a paragraph.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addfootnote.id"></a>`id` | `string` |  |
| <a name="fld-addfootnote.citation"></a>`citation` | `string` |  |
| <a name="fld-addfootnote.text"></a>`text` | `string` |  |

### <a name="val-setheader"></a>`setHeader`

```sml
val setHeader : editor -> string -> unit
```

`setHeader ed text` sets the default master-page header text in styles.xml.

### <a name="val-setfooter"></a>`setFooter`

```sml
val setFooter : editor -> string -> unit
```

`setFooter ed text` sets the default master-page footer text in styles.xml.

### <a name="val-acceptallrevisions"></a>`acceptAllRevisions`

```sml
val acceptAllRevisions : editor -> int
```

`acceptAllRevisions ed` accepts all tracked insertions and removes tracked deletions, returning the count resolved.

### <a name="val-rejectallrevisions"></a>`rejectAllRevisions`

```sml
val rejectAllRevisions : editor -> int
```

`rejectAllRevisions ed` removes tracked insertions and restores tracked deletions, returning the count resolved.

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : OdfPackage.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` commits `ed` to ODF `.odt` bytes.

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

`commitToFlatXml ed` serializes `ed` as Flat XML `.fodt`.

---

<sub>Generated by runedoc from lib/odf/odf\_odt\_sig.sml; do not edit.</sub>
