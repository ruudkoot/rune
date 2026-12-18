# signature OOXML_DOCX

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; **OOXML_DOCX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 70 of 70 entries documented |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_docx\_sig.sml](../../../../lib/ooxml/ooxml_docx_sig.sml) |

## Synopsis

```sml
signature OOXML_DOCX
structure OoxmlDocx :> OOXML_DOCX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OoxmlDocx`](../str/OoxmlDocx.md) | ISO/IEC 29500-1 section 17 &amp; Part 4 WordprocessingML (.docx/.docm/.dotx/.dotm) reader, style/numbering cascade resolver, creator, and lossless surgical updater (docs/plans/lib/ooxml.md, M5-M6). | [lib/ooxml/ooxml\_docx.sml](../../../../lib/ooxml/ooxml_docx.sml) |

ISO/IEC 29500-1 section 17 &amp; Part 4 WordprocessingML (`.docx`, `.docm`,
`.dotx`, `.dotm`) reader, style/numbering cascade resolver, creator, and
lossless surgical updater ([`editor`](#type-editor)).

## Contents

[Opening &amp; Inspection](#opening--inspection) &middot;
[From-Scratch Creation &amp; Lossless Surgical Editor](#from-scratch-creation--lossless-surgical-editor)

## Interface

<pre>
signature OOXML_DOCX =
sig
  type <a href="#type-document">document</a>
  type <a href="#type-editor">editor</a>
  type <a href="#type-run_props">run_props</a> = {
    <a href="#fld-run_props.styleid">styleId</a> : string option,
    <a href="#fld-run_props.bold">bold</a> : bool option,
    <a href="#fld-run_props.italic">italic</a> : bool option,
    <a href="#fld-run_props.underline">underline</a> : string option,
    <a href="#fld-run_props.strike">strike</a> : bool option,
    <a href="#fld-run_props.smallcaps">smallCaps</a> : bool option,
    <a href="#fld-run_props.allcaps">allCaps</a> : bool option,
    <a href="#fld-run_props.vanish">vanish</a> : bool option,
    <a href="#fld-run_props.fontascii">fontAscii</a> : string option,
    <a href="#fld-run_props.fonthansi">fontHAnsi</a> : string option,
    <a href="#fld-run_props.fonteastasia">fontEastAsia</a> : string option,
    <a href="#fld-run_props.fontcs">fontCs</a> : string option,
    <a href="#fld-run_props.sizehalfpt">sizeHalfPt</a> : int option,
    <a href="#fld-run_props.color">color</a> : string option,
    <a href="#fld-run_props.highlight">highlight</a> : string option,
    <a href="#fld-run_props.vertalign">vertAlign</a> : string option,
    <a href="#fld-run_props.lang">lang</a> : string option,
    <a href="#fld-run_props.rtl">rtl</a> : bool option,
    <a href="#fld-run_props.raw">raw</a> : Xml.element option
  }
  val <a href="#val-emptyrunprops">emptyRunProps</a> : run_props
  datatype <a href="#type-run_item">run_item</a> =
      <a href="#con-rtext">RText</a> of string
    | <a href="#con-rtab">RTab</a>
    | <a href="#con-rbreak">RBreak</a> of string
    | <a href="#con-rcr">RCr</a>
    | <a href="#con-rsofthyphen">RSoftHyphen</a>
    | <a href="#con-rnobreakhyphen">RNoBreakHyphen</a>
    | <a href="#con-rsym">RSym</a> of {<a href="#fld-rsym.font">font</a> : string, <a href="#fld-rsym.charhex">charHex</a> : string}
    | <a href="#con-rdrawing">RDrawing</a> of OoxmlDrawing.word_drawing
    | <a href="#con-rpict">RPict</a> of OoxmlDrawing.vml_shape
    | <a href="#con-rfootnoteref">RFootnoteRef</a> of int
    | <a href="#con-rendnoteref">REndnoteRef</a> of int
    | <a href="#con-rcommentref">RCommentRef</a> of int
    | <a href="#con-rfldchar">RFldChar</a> of {<a href="#fld-rfldchar.kind">kind</a> : string, <a href="#fld-rfldchar.dirty">dirty</a> : bool}
    | <a href="#con-rinstrtext">RInstrText</a> of string
    | <a href="#con-rdeltext">RDelText</a> of string
    | <a href="#con-rpagenum">RPageNum</a>
    | <a href="#con-rraw">RRaw</a> of Xml.element
  type <a href="#type-run">run</a> = {
    <a href="#fld-run.props">props</a> : run_props,
    <a href="#fld-run.items">items</a> : run_item list,
    <a href="#fld-run.raw">raw</a> : Xml.element option
  }
  datatype <a href="#type-inline_node">inline_node</a> =
      <a href="#con-irun">IRun</a> of run
    | <a href="#con-ihyperlink">IHyperlink</a> of {<a href="#fld-ihyperlink.relid">relId</a> : string option, <a href="#fld-ihyperlink.anchor">anchor</a> : string option, <a href="#fld-ihyperlink.tooltip">tooltip</a> : string option, <a href="#fld-ihyperlink.children">children</a> : inline_node list, <a href="#fld-ihyperlink.raw">raw</a> : Xml.element option}
    | <a href="#con-isimplefield">ISimpleField</a> of {<a href="#fld-isimplefield.instr">instr</a> : string, <a href="#fld-isimplefield.children">children</a> : inline_node list, <a href="#fld-isimplefield.raw">raw</a> : Xml.element option}
    | <a href="#con-imath">IMath</a> of OoxmlMath.math_expr
    | <a href="#con-ibookmarkstart">IBookmarkStart</a> of {<a href="#fld-ibookmarkstart.id">id</a> : int, <a href="#fld-ibookmarkstart.name">name</a> : string}
    | <a href="#con-ibookmarkend">IBookmarkEnd</a> of int
    | <a href="#con-icommentrangestart">ICommentRangeStart</a> of int
    | <a href="#con-icommentrangeend">ICommentRangeEnd</a> of int
    | <a href="#con-iins">IIns</a> of {<a href="#fld-iins.id">id</a> : int, <a href="#fld-iins.author">author</a> : string, <a href="#fld-iins.date">date</a> : string option, <a href="#fld-iins.children">children</a> : inline_node list}
    | <a href="#con-idel">IDel</a> of {<a href="#fld-idel.id">id</a> : int, <a href="#fld-idel.author">author</a> : string, <a href="#fld-idel.date">date</a> : string option, <a href="#fld-idel.children">children</a> : inline_node list}
    | <a href="#con-isdtinline">ISdtInline</a> of {<a href="#fld-isdtinline.tag">tag</a> : string option, <a href="#fld-isdtinline.alias">alias</a> : string option, <a href="#fld-isdtinline.xpathbinding">xpathBinding</a> : string option, <a href="#fld-isdtinline.children">children</a> : inline_node list, <a href="#fld-isdtinline.raw">raw</a> : Xml.element option}
    | <a href="#con-iraw">IRaw</a> of Xml.element
  type <a href="#type-para_props">para_props</a> = {
    <a href="#fld-para_props.styleid">styleId</a> : string option,
    <a href="#fld-para_props.align">align</a> : string option,
    <a href="#fld-para_props.outlinelvl">outlineLvl</a> : int option,
    <a href="#fld-para_props.numid">numId</a> : int option,
    <a href="#fld-para_props.ilvl">ilvl</a> : int option,
    <a href="#fld-para_props.spacebeforetwip">spaceBeforeTwip</a> : int option,
    <a href="#fld-para_props.spaceaftertwip">spaceAfterTwip</a> : int option,
    <a href="#fld-para_props.linespacingtwip">lineSpacingTwip</a> : int option,
    <a href="#fld-para_props.indentlefttwip">indentLeftTwip</a> : int option,
    <a href="#fld-para_props.indentrighttwip">indentRightTwip</a> : int option,
    <a href="#fld-para_props.indentfirstlinetwip">indentFirstLineTwip</a> : int option,
    <a href="#fld-para_props.keepnext">keepNext</a> : bool option,
    <a href="#fld-para_props.keeplines">keepLines</a> : bool option,
    <a href="#fld-para_props.pagebreakbefore">pageBreakBefore</a> : bool option,
    <a href="#fld-para_props.bidi">bidi</a> : bool option,
    <a href="#fld-para_props.raw">raw</a> : Xml.element option
  }
  val <a href="#val-emptyparaprops">emptyParaProps</a> : para_props
  type <a href="#type-paragraph">paragraph</a> = {
    <a href="#fld-paragraph.props">props</a> : para_props,
    <a href="#fld-paragraph.inlines">inlines</a> : inline_node list,
    <a href="#fld-paragraph.raw">raw</a> : Xml.element option
  }
  type 'b <a href="#type-table_cell_data">table_cell_data</a> = {
    <a href="#fld-table_cell_data.gridspan">gridSpan</a> : int,
    <a href="#fld-table_cell_data.vmerge">vMerge</a> : string option,
    <a href="#fld-table_cell_data.widthtwip">widthTwip</a> : int option,
    <a href="#fld-table_cell_data.blocks">blocks</a> : 'b list,
    <a href="#fld-table_cell_data.raw">raw</a> : Xml.element option
  }
  type 'b <a href="#type-table_row_data">table_row_data</a> = {
    <a href="#fld-table_row_data.isheader">isHeader</a> : bool,
    <a href="#fld-table_row_data.cantsplit">cantSplit</a> : bool,
    <a href="#fld-table_row_data.cells">cells</a> : 'b table_cell_data list,
    <a href="#fld-table_row_data.raw">raw</a> : Xml.element option
  }
  type 'b <a href="#type-table_data">table_data</a> = {
    <a href="#fld-table_data.styleid">styleId</a> : string option,
    <a href="#fld-table_data.gridcolstwip">gridColsTwip</a> : int list,
    <a href="#fld-table_data.rows">rows</a> : 'b table_row_data list,
    <a href="#fld-table_data.raw">raw</a> : Xml.element option
  }
  datatype <a href="#type-block">block</a> =
      <a href="#con-bparagraph">BParagraph</a> of paragraph
    | <a href="#con-btable">BTable</a> of block table_data
    | <a href="#con-bsdtblock">BSdtBlock</a> of {<a href="#fld-bsdtblock.tag">tag</a> : string option, <a href="#fld-bsdtblock.alias">alias</a> : string option, <a href="#fld-bsdtblock.xpathbinding">xpathBinding</a> : string option, <a href="#fld-bsdtblock.blocks">blocks</a> : block list, <a href="#fld-bsdtblock.raw">raw</a> : Xml.element option}
    | <a href="#con-braw">BRaw</a> of Xml.element
  type <a href="#type-table_cell">table_cell</a> = block table_cell_data
  type <a href="#type-table_row">table_row</a> = block table_row_data
  type <a href="#type-table">table</a> = block table_data
  type <a href="#type-section_props">section_props</a> = {
    <a href="#fld-section_props.pagewidthtwip">pageWidthTwip</a> : int,
    <a href="#fld-section_props.pageheighttwip">pageHeightTwip</a> : int,
    <a href="#fld-section_props.landscape">landscape</a> : bool,
    <a href="#fld-section_props.margintoptwip">marginTopTwip</a> : int,
    <a href="#fld-section_props.marginbottomtwip">marginBottomTwip</a> : int,
    <a href="#fld-section_props.marginlefttwip">marginLeftTwip</a> : int,
    <a href="#fld-section_props.marginrighttwip">marginRightTwip</a> : int,
    <a href="#fld-section_props.differentfirstpage">differentFirstPage</a> : bool,
    <a href="#fld-section_props.headerrels">headerRels</a> : (string * string) list,
    <a href="#fld-section_props.footerrels">footerRels</a> : (string * string) list,
    <a href="#fld-section_props.raw">raw</a> : Xml.element option
  }
  type <a href="#type-comment">comment</a> = {
    <a href="#fld-comment.id">id</a> : int,
    <a href="#fld-comment.author">author</a> : string,
    <a href="#fld-comment.initials">initials</a> : string option,
    <a href="#fld-comment.date">date</a> : DateTime.instant option,
    <a href="#fld-comment.paraid">paraId</a> : string option,
    <a href="#fld-comment.parentparaid">parentParaId</a> : string option,
    <a href="#fld-comment.resolved">resolved</a> : bool,
    <a href="#fld-comment.blocks">blocks</a> : block list
  }
  type <a href="#type-note">note</a> = {<a href="#fld-note.id">id</a> : int, <a href="#fld-note.notetype">noteType</a> : string option, <a href="#fld-note.blocks">blocks</a> : block list}
  type <a href="#type-style_def">style_def</a> = {
    <a href="#fld-style_def.id">id</a> : string,
    <a href="#fld-style_def.kind">kind</a> : string,
    <a href="#fld-style_def.name">name</a> : string option,
    <a href="#fld-style_def.basedon">basedOn</a> : string option,
    <a href="#fld-style_def.isdefault">isDefault</a> : bool,
    <a href="#fld-style_def.ppr">pPr</a> : para_props option,
    <a href="#fld-style_def.rpr">rPr</a> : run_props option
  }
  val <a href="#val-frompackage">fromPackage</a> : Opc.package -&gt; document
  val <a href="#val-openbytes">openBytes</a> : Word8Vector.vector -&gt; document
  val <a href="#val-openfile">openFile</a> : string -&gt; document
  val <a href="#val-close">close</a> : document -&gt; unit
  val <a href="#val-packageof">packageOf</a> : document -&gt; Opc.package
  val <a href="#val-conformanceof">conformanceOf</a> : document -&gt; OoxmlNs.conformance
  val <a href="#val-bodyblocks">bodyBlocks</a> : document -&gt; block list
  val <a href="#val-finalsection">finalSection</a> : document -&gt; section_props
  val <a href="#val-styles">styles</a> : document -&gt; style_def list
  val <a href="#val-resolveparaprops">resolveParaProps</a> : document -&gt; paragraph -&gt; para_props
  val <a href="#val-resolverunprops">resolveRunProps</a> : document -&gt; paragraph * run -&gt; run_props
  val <a href="#val-resolvenumberlabel">resolveNumberLabel</a> : document -&gt; {<a href="#fld-resolvenumberlabel.numid">numId</a> : int, <a href="#fld-resolvenumberlabel.ilvl">ilvl</a> : int, <a href="#fld-resolvenumberlabel.counters">counters</a> : int list} -&gt; string option
  val <a href="#val-headers">headers</a> : document -&gt; (string * block list) list
  val <a href="#val-footers">footers</a> : document -&gt; (string * block list) list
  val <a href="#val-footnotes">footnotes</a> : document -&gt; note list
  val <a href="#val-endnotes">endnotes</a> : document -&gt; note list
  val <a href="#val-comments">comments</a> : document -&gt; comment list
  val <a href="#val-theme">theme</a> : document -&gt; OoxmlColor.theme option
  val <a href="#val-charts">charts</a> : document -&gt; (OpcUri.part_name * OoxmlChart.chart) list
  val <a href="#val-hasmacros">hasMacros</a> : document -&gt; bool
  val <a href="#val-extracttext">extractText</a> : document -&gt; string
  val <a href="#val-topretty">toPretty</a> : document -&gt; unit Pretty.doc
  val <a href="#val-simpleparagraph">simpleParagraph</a> : string -&gt; paragraph
  val <a href="#val-styledparagraph">styledParagraph</a> : {<a href="#fld-styledparagraph.styleid">styleId</a> : string option, <a href="#fld-styledparagraph.runs">runs</a> : run list} -&gt; paragraph
  val <a href="#val-simplerun">simpleRun</a> : string -&gt; run
  val <a href="#val-simpletable">simpleTable</a> : string list list -&gt; table
  val <a href="#val-createeditor">createEditor</a> : {<a href="#fld-createeditor.conformance">conformance</a> : OoxmlNs.conformance} -&gt; editor
  val <a href="#val-editdocument">editDocument</a> : document -&gt; editor
  val <a href="#val-editbytes">editBytes</a> : Word8Vector.vector -&gt; editor
  val <a href="#val-editfile">editFile</a> : string -&gt; editor
  val <a href="#val-closeeditor">closeEditor</a> : editor -&gt; unit
  val <a href="#val-opceditorof">opcEditorOf</a> : editor -&gt; Opc.editor
  val <a href="#val-appendparagraph">appendParagraph</a> : editor -&gt; paragraph -&gt; unit
  val <a href="#val-insertparagraphat">insertParagraphAt</a> : editor -&gt; int * paragraph -&gt; unit
  val <a href="#val-appendtable">appendTable</a> : editor -&gt; table -&gt; unit
  val <a href="#val-settablecelltext">setTableCellText</a> : editor -&gt; {<a href="#fld-settablecelltext.tableindex">tableIndex</a> : int, <a href="#fld-settablecelltext.row">row</a> : int, <a href="#fld-settablecelltext.col">col</a> : int, <a href="#fld-settablecelltext.text">text</a> : string} -&gt; unit
  val <a href="#val-replacetext">replaceText</a> : editor -&gt; {<a href="#fld-replacetext.find">find</a> : string, <a href="#fld-replacetext.replace">replace</a> : string} -&gt; int
  val <a href="#val-fillmergefields">fillMergeFields</a> : editor -&gt; (string * string) list -&gt; int
  val <a href="#val-setsdttextbytag">setSdtTextByTag</a> : editor -&gt; {<a href="#fld-setsdttextbytag.tag">tag</a> : string, <a href="#fld-setsdttextbytag.text">text</a> : string} -&gt; int
  val <a href="#val-addimage">addImage</a> : editor -&gt; {<a href="#fld-addimage.bytes">bytes</a> : Word8Vector.vector, <a href="#fld-addimage.name">name</a> : string, <a href="#fld-addimage.descr">descr</a> : string, <a href="#fld-addimage.cx">cx</a> : OoxmlUnit.emu option, <a href="#fld-addimage.cy">cy</a> : OoxmlUnit.emu option} -&gt; OoxmlDrawing.word_drawing
  val <a href="#val-addcomment">addComment</a> : editor -&gt; {<a href="#fld-addcomment.author">author</a> : string, <a href="#fld-addcomment.initials">initials</a> : string option, <a href="#fld-addcomment.date">date</a> : DateTime.instant option, <a href="#fld-addcomment.text">text</a> : string} -&gt; int
  val <a href="#val-addfootnote">addFootnote</a> : editor -&gt; string -&gt; int
  val <a href="#val-setheader">setHeader</a> : editor -&gt; {<a href="#fld-setheader.kind">kind</a> : string, <a href="#fld-setheader.blocks">blocks</a> : block list} -&gt; unit
  val <a href="#val-setfooter">setFooter</a> : editor -&gt; {<a href="#fld-setfooter.kind">kind</a> : string, <a href="#fld-setfooter.blocks">blocks</a> : block list} -&gt; unit
  val <a href="#val-acceptallrevisions">acceptAllRevisions</a> : editor -&gt; int
  val <a href="#val-rejectallrevisions">rejectAllRevisions</a> : editor -&gt; int
  val <a href="#val-committobytes">commitToBytes</a> : Opc.write_options -&gt; editor -&gt; Word8Vector.vector
  val <a href="#val-committofile">commitToFile</a> : Opc.write_options -&gt; editor -&gt; string -&gt; unit
  val <a href="#val-commitatomic">commitAtomic</a> : Opc.write_options -&gt; editor -&gt; string -&gt; unit
end
</pre>

### <a name="type-document"></a>`document`

```sml
type document
```

An open WordprocessingML document.

### <a name="type-editor"></a>`editor`

```sml
type editor
```

Mutable lossless surgical editor for creating or updating `.docx`/`.docm` files.

### <a name="type-run_props"></a>`run_props`

```sml
type run_props = {
  styleId : string option,
  bold : bool option,
  italic : bool option,
  underline : string option,
  strike : bool option,
  smallCaps : bool option,
  allCaps : bool option,
  vanish : bool option,
  fontAscii : string option,
  fontHAnsi : string option,
  fontEastAsia : string option,
  fontCs : string option,
  sizeHalfPt : int option,
  color : string option,
  highlight : string option,
  vertAlign : string option,
  lang : string option,
  rtl : bool option,
  raw : Xml.element option
}
```

Run formatting properties (`w:rPr`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-run_props.styleid"></a>`styleId` | `string option` |  |
| <a name="fld-run_props.bold"></a>`bold` | `bool option` |  |
| <a name="fld-run_props.italic"></a>`italic` | `bool option` |  |
| <a name="fld-run_props.underline"></a>`underline` | `string option` |  |
| <a name="fld-run_props.strike"></a>`strike` | `bool option` |  |
| <a name="fld-run_props.smallcaps"></a>`smallCaps` | `bool option` |  |
| <a name="fld-run_props.allcaps"></a>`allCaps` | `bool option` |  |
| <a name="fld-run_props.vanish"></a>`vanish` | `bool option` |  |
| <a name="fld-run_props.fontascii"></a>`fontAscii` | `string option` |  |
| <a name="fld-run_props.fonthansi"></a>`fontHAnsi` | `string option` |  |
| <a name="fld-run_props.fonteastasia"></a>`fontEastAsia` | `string option` |  |
| <a name="fld-run_props.fontcs"></a>`fontCs` | `string option` |  |
| <a name="fld-run_props.sizehalfpt"></a>`sizeHalfPt` | `int option` |  |
| <a name="fld-run_props.color"></a>`color` | `string option` |  |
| <a name="fld-run_props.highlight"></a>`highlight` | `string option` |  |
| <a name="fld-run_props.vertalign"></a>`vertAlign` | `string option` |  |
| <a name="fld-run_props.lang"></a>`lang` | `string option` |  |
| <a name="fld-run_props.rtl"></a>`rtl` | `bool option` |  |
| <a name="fld-run_props.raw"></a>`raw` | `Xml.element option` |  |

### <a name="val-emptyrunprops"></a>`emptyRunProps`

```sml
val emptyRunProps : run_props
```

Default empty [`run_props`](#type-run_props) record with all fields `NONE`.

### <a name="type-run_item"></a>`run_item`

```sml
datatype run_item =
    RText of string
  | RTab
  | RBreak of string
  | RCr
  | RSoftHyphen
  | RNoBreakHyphen
  | RSym of {font : string, charHex : string}
  | RDrawing of OoxmlDrawing.word_drawing
  | RPict of OoxmlDrawing.vml_shape
  | RFootnoteRef of int
  | REndnoteRef of int
  | RCommentRef of int
  | RFldChar of {kind : string, dirty : bool}
  | RInstrText of string
  | RDelText of string
  | RPageNum
  | RRaw of Xml.element
```

One child item inside a WordprocessingML run (`w:r`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rtext"></a>`RText` | `string` |  |
| <a name="con-rtab"></a>`RTab` |  |  |
| <a name="con-rbreak"></a>`RBreak` | `string` |  |
| <a name="con-rcr"></a>`RCr` |  |  |
| <a name="con-rsofthyphen"></a>`RSoftHyphen` |  |  |
| <a name="con-rnobreakhyphen"></a>`RNoBreakHyphen` |  |  |
| <a name="con-rsym"></a>`RSym` | `{font : string, charHex : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rsym.font"></a>`font` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rsym.charhex"></a>`charHex` | `string` |  |
| <a name="con-rdrawing"></a>`RDrawing` | `OoxmlDrawing.word_drawing` |  |
| <a name="con-rpict"></a>`RPict` | `OoxmlDrawing.vml_shape` |  |
| <a name="con-rfootnoteref"></a>`RFootnoteRef` | `int` |  |
| <a name="con-rendnoteref"></a>`REndnoteRef` | `int` |  |
| <a name="con-rcommentref"></a>`RCommentRef` | `int` |  |
| <a name="con-rfldchar"></a>`RFldChar` | `{kind : string, dirty : bool}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rfldchar.kind"></a>`kind` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-rfldchar.dirty"></a>`dirty` | `bool` |  |
| <a name="con-rinstrtext"></a>`RInstrText` | `string` |  |
| <a name="con-rdeltext"></a>`RDelText` | `string` |  |
| <a name="con-rpagenum"></a>`RPageNum` |  |  |
| <a name="con-rraw"></a>`RRaw` | `Xml.element` |  |

### <a name="type-run"></a>`run`

```sml
type run = {
  props : run_props,
  items : run_item list,
  raw : Xml.element option
}
```

A WordprocessingML run (`w:r`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-run.props"></a>`props` | `run_props` |  |
| <a name="fld-run.items"></a>`items` | `run_item list` |  |
| <a name="fld-run.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-inline_node"></a>`inline_node`

```sml
datatype inline_node =
    IRun of run
  | IHyperlink of {relId : string option, anchor : string option, tooltip : string option, children : inline_node list, raw : Xml.element option}
  | ISimpleField of {instr : string, children : inline_node list, raw : Xml.element option}
  | IMath of OoxmlMath.math_expr
  | IBookmarkStart of {id : int, name : string}
  | IBookmarkEnd of int
  | ICommentRangeStart of int
  | ICommentRangeEnd of int
  | IIns of {id : int, author : string, date : string option, children : inline_node list}
  | IDel of {id : int, author : string, date : string option, children : inline_node list}
  | ISdtInline of {tag : string option, alias : string option, xpathBinding : string option, children : inline_node list, raw : Xml.element option}
  | IRaw of Xml.element
```

Inline child inside a WordprocessingML paragraph (`w:p`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-irun"></a>`IRun` | `run` |  |
| <a name="con-ihyperlink"></a>`IHyperlink` | `{relId : string option, anchor : string option, tooltip : string option, children : inline_node list, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ihyperlink.relid"></a>`relId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ihyperlink.anchor"></a>`anchor` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ihyperlink.tooltip"></a>`tooltip` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ihyperlink.children"></a>`children` | `inline_node list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ihyperlink.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-isimplefield"></a>`ISimpleField` | `{instr : string, children : inline_node list, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isimplefield.instr"></a>`instr` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isimplefield.children"></a>`children` | `inline_node list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isimplefield.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-imath"></a>`IMath` | `OoxmlMath.math_expr` |  |
| <a name="con-ibookmarkstart"></a>`IBookmarkStart` | `{id : int, name : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ibookmarkstart.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ibookmarkstart.name"></a>`name` | `string` |  |
| <a name="con-ibookmarkend"></a>`IBookmarkEnd` | `int` |  |
| <a name="con-icommentrangestart"></a>`ICommentRangeStart` | `int` |  |
| <a name="con-icommentrangeend"></a>`ICommentRangeEnd` | `int` |  |
| <a name="con-iins"></a>`IIns` | `{id : int, author : string, date : string option, children : inline_node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iins.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iins.author"></a>`author` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iins.date"></a>`date` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iins.children"></a>`children` | `inline_node list` |  |
| <a name="con-idel"></a>`IDel` | `{id : int, author : string, date : string option, children : inline_node list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-idel.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-idel.author"></a>`author` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-idel.date"></a>`date` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-idel.children"></a>`children` | `inline_node list` |  |
| <a name="con-isdtinline"></a>`ISdtInline` | `{tag : string option, alias : string option, xpathBinding : string option, children : inline_node list, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isdtinline.tag"></a>`tag` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isdtinline.alias"></a>`alias` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isdtinline.xpathbinding"></a>`xpathBinding` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isdtinline.children"></a>`children` | `inline_node list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-isdtinline.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-iraw"></a>`IRaw` | `Xml.element` |  |

### <a name="type-para_props"></a>`para_props`

```sml
type para_props = {
  styleId : string option,
  align : string option,
  outlineLvl : int option,
  numId : int option,
  ilvl : int option,
  spaceBeforeTwip : int option,
  spaceAfterTwip : int option,
  lineSpacingTwip : int option,
  indentLeftTwip : int option,
  indentRightTwip : int option,
  indentFirstLineTwip : int option,
  keepNext : bool option,
  keepLines : bool option,
  pageBreakBefore : bool option,
  bidi : bool option,
  raw : Xml.element option
}
```

Paragraph formatting properties (`w:pPr`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-para_props.styleid"></a>`styleId` | `string option` |  |
| <a name="fld-para_props.align"></a>`align` | `string option` |  |
| <a name="fld-para_props.outlinelvl"></a>`outlineLvl` | `int option` |  |
| <a name="fld-para_props.numid"></a>`numId` | `int option` |  |
| <a name="fld-para_props.ilvl"></a>`ilvl` | `int option` |  |
| <a name="fld-para_props.spacebeforetwip"></a>`spaceBeforeTwip` | `int option` |  |
| <a name="fld-para_props.spaceaftertwip"></a>`spaceAfterTwip` | `int option` |  |
| <a name="fld-para_props.linespacingtwip"></a>`lineSpacingTwip` | `int option` |  |
| <a name="fld-para_props.indentlefttwip"></a>`indentLeftTwip` | `int option` |  |
| <a name="fld-para_props.indentrighttwip"></a>`indentRightTwip` | `int option` |  |
| <a name="fld-para_props.indentfirstlinetwip"></a>`indentFirstLineTwip` | `int option` |  |
| <a name="fld-para_props.keepnext"></a>`keepNext` | `bool option` |  |
| <a name="fld-para_props.keeplines"></a>`keepLines` | `bool option` |  |
| <a name="fld-para_props.pagebreakbefore"></a>`pageBreakBefore` | `bool option` |  |
| <a name="fld-para_props.bidi"></a>`bidi` | `bool option` |  |
| <a name="fld-para_props.raw"></a>`raw` | `Xml.element option` |  |

### <a name="val-emptyparaprops"></a>`emptyParaProps`

```sml
val emptyParaProps : para_props
```

Default empty [`para_props`](#type-para_props) record with all fields `NONE`.

### <a name="type-paragraph"></a>`paragraph`

```sml
type paragraph = {
  props : para_props,
  inlines : inline_node list,
  raw : Xml.element option
}
```

A WordprocessingML paragraph (`w:p`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-paragraph.props"></a>`props` | `para_props` |  |
| <a name="fld-paragraph.inlines"></a>`inlines` | `inline_node list` |  |
| <a name="fld-paragraph.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-table_cell_data"></a>`table_cell_data`

```sml
type 'b table_cell_data = {
  gridSpan : int,
  vMerge : string option,
  widthTwip : int option,
  blocks : 'b list,
  raw : Xml.element option
}
```

Parameterized table cell record (`SML '97` forbids `withtype` inside signatures).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table_cell_data.gridspan"></a>`gridSpan` | `int` |  |
| <a name="fld-table_cell_data.vmerge"></a>`vMerge` | `string option` |  |
| <a name="fld-table_cell_data.widthtwip"></a>`widthTwip` | `int option` |  |
| <a name="fld-table_cell_data.blocks"></a>`blocks` | `'b list` |  |
| <a name="fld-table_cell_data.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-table_row_data"></a>`table_row_data`

```sml
type 'b table_row_data = {
  isHeader : bool,
  cantSplit : bool,
  cells : 'b table_cell_data list,
  raw : Xml.element option
}
```

Parameterized table row record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table_row_data.isheader"></a>`isHeader` | `bool` |  |
| <a name="fld-table_row_data.cantsplit"></a>`cantSplit` | `bool` |  |
| <a name="fld-table_row_data.cells"></a>`cells` | `'b table_cell_data list` |  |
| <a name="fld-table_row_data.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-table_data"></a>`table_data`

```sml
type 'b table_data = {
  styleId : string option,
  gridColsTwip : int list,
  rows : 'b table_row_data list,
  raw : Xml.element option
}
```

Parameterized table record.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-table_data.styleid"></a>`styleId` | `string option` |  |
| <a name="fld-table_data.gridcolstwip"></a>`gridColsTwip` | `int list` |  |
| <a name="fld-table_data.rows"></a>`rows` | `'b table_row_data list` |  |
| <a name="fld-table_data.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-block"></a>`block`

```sml
datatype block =
    BParagraph of paragraph
  | BTable of block table_data
  | BSdtBlock of {tag : string option, alias : string option, xpathBinding : string option, blocks : block list, raw : Xml.element option}
  | BRaw of Xml.element
```

Block-level element inside a WordprocessingML body, table cell, header, footer, or note.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bparagraph"></a>`BParagraph` | `paragraph` |  |
| <a name="con-btable"></a>`BTable` | `block table_data` |  |
| <a name="con-bsdtblock"></a>`BSdtBlock` | `{tag : string option, alias : string option, xpathBinding : string option, blocks : block list, raw : Xml.element option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bsdtblock.tag"></a>`tag` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bsdtblock.alias"></a>`alias` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bsdtblock.xpathbinding"></a>`xpathBinding` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bsdtblock.blocks"></a>`blocks` | `block list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bsdtblock.raw"></a>`raw` | `Xml.element option` |  |
| <a name="con-braw"></a>`BRaw` | `Xml.element` |  |

### <a name="type-table_cell"></a>`table_cell`

```sml
type table_cell = block table_cell_data
```

A WordprocessingML table cell (`w:tc`).

### <a name="type-table_row"></a>`table_row`

```sml
type table_row = block table_row_data
```

A WordprocessingML table row (`w:tr`).

### <a name="type-table"></a>`table`

```sml
type table = block table_data
```

A WordprocessingML table (`w:tbl`).

### <a name="type-section_props"></a>`section_props`

```sml
type section_props = {
  pageWidthTwip : int,
  pageHeightTwip : int,
  landscape : bool,
  marginTopTwip : int,
  marginBottomTwip : int,
  marginLeftTwip : int,
  marginRightTwip : int,
  differentFirstPage : bool,
  headerRels : (string * string) list,
  footerRels : (string * string) list,
  raw : Xml.element option
}
```

Page section properties (`w:sectPr`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-section_props.pagewidthtwip"></a>`pageWidthTwip` | `int` |  |
| <a name="fld-section_props.pageheighttwip"></a>`pageHeightTwip` | `int` |  |
| <a name="fld-section_props.landscape"></a>`landscape` | `bool` |  |
| <a name="fld-section_props.margintoptwip"></a>`marginTopTwip` | `int` |  |
| <a name="fld-section_props.marginbottomtwip"></a>`marginBottomTwip` | `int` |  |
| <a name="fld-section_props.marginlefttwip"></a>`marginLeftTwip` | `int` |  |
| <a name="fld-section_props.marginrighttwip"></a>`marginRightTwip` | `int` |  |
| <a name="fld-section_props.differentfirstpage"></a>`differentFirstPage` | `bool` |  |
| <a name="fld-section_props.headerrels"></a>`headerRels` | `(string * string) list` |  |
| <a name="fld-section_props.footerrels"></a>`footerRels` | `(string * string) list` |  |
| <a name="fld-section_props.raw"></a>`raw` | `Xml.element option` |  |

### <a name="type-comment"></a>`comment`

```sml
type comment = {
  id : int,
  author : string,
  initials : string option,
  date : DateTime.instant option,
  paraId : string option,
  parentParaId : string option,
  resolved : bool,
  blocks : block list
}
```

Comment or Office 365 threaded comment (`word/comments.xml` and extended comments).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-comment.id"></a>`id` | `int` |  |
| <a name="fld-comment.author"></a>`author` | `string` |  |
| <a name="fld-comment.initials"></a>`initials` | `string option` |  |
| <a name="fld-comment.date"></a>`date` | `DateTime.instant option` |  |
| <a name="fld-comment.paraid"></a>`paraId` | `string option` |  |
| <a name="fld-comment.parentparaid"></a>`parentParaId` | `string option` |  |
| <a name="fld-comment.resolved"></a>`resolved` | `bool` |  |
| <a name="fld-comment.blocks"></a>`blocks` | `block list` |  |

### <a name="type-note"></a>`note`

```sml
type note = {id : int, noteType : string option, blocks : block list}
```

Footnote or endnote (`word/footnotes.xml` / `word/endnotes.xml`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-note.id"></a>`id` | `int` |  |
| <a name="fld-note.notetype"></a>`noteType` | `string option` |  |
| <a name="fld-note.blocks"></a>`blocks` | `block list` |  |

### <a name="type-style_def"></a>`style_def`

```sml
type style_def = {
  id : string,
  kind : string,
  name : string option,
  basedOn : string option,
  isDefault : bool,
  pPr : para_props option,
  rPr : run_props option
}
```

Style definition from `word/styles.xml`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-style_def.id"></a>`id` | `string` |  |
| <a name="fld-style_def.kind"></a>`kind` | `string` |  |
| <a name="fld-style_def.name"></a>`name` | `string option` |  |
| <a name="fld-style_def.basedon"></a>`basedOn` | `string option` |  |
| <a name="fld-style_def.isdefault"></a>`isDefault` | `bool` |  |
| <a name="fld-style_def.ppr"></a>`pPr` | `para_props option` |  |
| <a name="fld-style_def.rpr"></a>`rPr` | `run_props option` |  |

## Opening &amp; Inspection

### <a name="val-frompackage"></a>`fromPackage`

```sml
val fromPackage : Opc.package -> document
```

`fromPackage pkg` wraps an open OPC package as a WordprocessingML document.

### <a name="val-openbytes"></a>`openBytes`

```sml
val openBytes : Word8Vector.vector -> document
```

`openBytes data` opens a `.docx`/`.docm` document from raw ZIP bytes.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> document
```

`openFile path` opens a `.docx`/`.docm` document from disk.

### <a name="val-close"></a>`close`

```sml
val close : document -> unit
```

`close doc` closes any owned underlying package handle.

### <a name="val-packageof"></a>`packageOf`

```sml
val packageOf : document -> Opc.package
```

`packageOf doc` returns the underlying [`Opc.package`](../../opc/sig/OPC.md#type-package).

### <a name="val-conformanceof"></a>`conformanceOf`

```sml
val conformanceOf : document -> OoxmlNs.conformance
```

`conformanceOf doc` returns whether `doc` is `Strict` or `Transitional`.

### <a name="val-bodyblocks"></a>`bodyBlocks`

```sml
val bodyBlocks : document -> block list
```

`bodyBlocks doc` returns all top-level block elements in `w:body`.

### <a name="val-finalsection"></a>`finalSection`

```sml
val finalSection : document -> section_props
```

`finalSection doc` returns the trailing document `w:sectPr` page layout.

### <a name="val-styles"></a>`styles`

```sml
val styles : document -> style_def list
```

`styles doc` returns all style definitions parsed from `word/styles.xml`.

### <a name="val-resolveparaprops"></a>`resolveParaProps`

```sml
val resolveParaProps : document -> paragraph -> para_props
```

`resolveParaProps doc p` resolves effective paragraph properties through the style cascade.

### <a name="val-resolverunprops"></a>`resolveRunProps`

```sml
val resolveRunProps : document -> paragraph * run -> run_props
```

`resolveRunProps doc (p, r)` resolves effective run properties through character, paragraph, and default styles.

### <a name="val-resolvenumberlabel"></a>`resolveNumberLabel`

```sml
val resolveNumberLabel : document -> {numId : int, ilvl : int, counters : int list} -> string option
```

`resolveNumberLabel doc spec` formats the list counter label for `numId`/`ilvl`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolvenumberlabel.numid"></a>`numId` | `int` |  |
| <a name="fld-resolvenumberlabel.ilvl"></a>`ilvl` | `int` |  |
| <a name="fld-resolvenumberlabel.counters"></a>`counters` | `int list` |  |

### <a name="val-headers"></a>`headers`

```sml
val headers : document -> (string * block list) list
```

`headers doc` returns all linked `(kind, blocks)` headers for the final section.

### <a name="val-footers"></a>`footers`

```sml
val footers : document -> (string * block list) list
```

`footers doc` returns all linked `(kind, blocks)` footers for the final section.

### <a name="val-footnotes"></a>`footnotes`

```sml
val footnotes : document -> note list
```

`footnotes doc` returns all footnotes from `word/footnotes.xml`.

### <a name="val-endnotes"></a>`endnotes`

```sml
val endnotes : document -> note list
```

`endnotes doc` returns all endnotes from `word/endnotes.xml`.

### <a name="val-comments"></a>`comments`

```sml
val comments : document -> comment list
```

`comments doc` returns all comments and Office 365 threaded comments.

### <a name="val-theme"></a>`theme`

```sml
val theme : document -> OoxmlColor.theme option
```

`theme doc` parses the document theme if present.

### <a name="val-charts"></a>`charts`

```sml
val charts : document -> (OpcUri.part_name * OoxmlChart.chart) list
```

`charts doc` returns all DrawingML charts linked from the main document part.

### <a name="val-hasmacros"></a>`hasMacros`

```sml
val hasMacros : document -> bool
```

`hasMacros doc` is `true` iff a VBA macro project part is linked.

### <a name="val-extracttext"></a>`extractText`

```sml
val extractText : document -> string
```

`extractText doc` extracts readable plain text from all body paragraphs, tables, and math.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : document -> unit Pretty.doc
```

`toPretty doc` renders a human-readable document summary as a `unit Pretty.doc`.

### <a name="val-simpleparagraph"></a>`simpleParagraph`

```sml
val simpleParagraph : string -> paragraph
```

`simpleParagraph s` builds a plain unstyled paragraph containing text `s`.

### <a name="val-styledparagraph"></a>`styledParagraph`

```sml
val styledParagraph : {styleId : string option, runs : run list} -> paragraph
```

`styledParagraph spec` builds a paragraph with optional `styleId` and explicit `runs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-styledparagraph.styleid"></a>`styleId` | `string option` |  |
| <a name="fld-styledparagraph.runs"></a>`runs` | `run list` |  |

### <a name="val-simplerun"></a>`simpleRun`

```sml
val simpleRun : string -> run
```

`simpleRun s` builds a plain unstyled text run containing `s`.

### <a name="val-simpletable"></a>`simpleTable`

```sml
val simpleTable : string list list -> table
```

`simpleTable rows` builds a simple bordered table from string rows.

## From-Scratch Creation &amp; Lossless Surgical Editor

### <a name="val-createeditor"></a>`createEditor`

```sml
val createEditor : {conformance : OoxmlNs.conformance} -> editor
```

`createEditor {conformance}` creates a fresh schema-valid WordprocessingML editor.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createeditor.conformance"></a>`conformance` | `OoxmlNs.conformance` |  |

### <a name="val-editdocument"></a>`editDocument`

```sml
val editDocument : document -> editor
```

`editDocument doc` opens a lossless surgical edit session over `doc`.

### <a name="val-editbytes"></a>`editBytes`

```sml
val editBytes : Word8Vector.vector -> editor
```

`editBytes data` opens a lossless surgical edit session from raw `.docx` bytes.

### <a name="val-editfile"></a>`editFile`

```sml
val editFile : string -> editor
```

`editFile path` opens a lossless surgical edit session over an on-disk `.docx` file.

### <a name="val-closeeditor"></a>`closeEditor`

```sml
val closeEditor : editor -> unit
```

`closeEditor ed` releases any owned package handle.

### <a name="val-opceditorof"></a>`opcEditorOf`

```sml
val opcEditorOf : editor -> Opc.editor
```

`opcEditorOf ed` returns the underlying [`Opc.editor`](../../opc/sig/OPC.md#type-editor) for properties, signing, or custom parts.

### <a name="val-appendparagraph"></a>`appendParagraph`

```sml
val appendParagraph : editor -> paragraph -> unit
```

`appendParagraph ed p` appends `p` before the trailing `w:sectPr`.

### <a name="val-insertparagraphat"></a>`insertParagraphAt`

```sml
val insertParagraphAt : editor -> int * paragraph -> unit
```

`insertParagraphAt ed (idx, p)` inserts `p` at 0-based body index `idx`.

### <a name="val-appendtable"></a>`appendTable`

```sml
val appendTable : editor -> table -> unit
```

`appendTable ed t` appends table `t` before the trailing `w:sectPr`.

### <a name="val-settablecelltext"></a>`setTableCellText`

```sml
val setTableCellText : editor -> {tableIndex : int, row : int, col : int, text : string} -> unit
```

`setTableCellText ed spec` replaces the text of `(row, col)` in table `tableIndex`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-settablecelltext.tableindex"></a>`tableIndex` | `int` |  |
| <a name="fld-settablecelltext.row"></a>`row` | `int` |  |
| <a name="fld-settablecelltext.col"></a>`col` | `int` |  |
| <a name="fld-settablecelltext.text"></a>`text` | `string` |  |

### <a name="val-replacetext"></a>`replaceText`

```sml
val replaceText : editor -> {find : string, replace : string} -> int
```

`replaceText ed {find, replace}` replaces all occurrences of `find` in text runs, returning the replacement count.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-replacetext.find"></a>`find` | `string` |  |
| <a name="fld-replacetext.replace"></a>`replace` | `string` |  |

### <a name="val-fillmergefields"></a>`fillMergeFields`

```sml
val fillMergeFields : editor -> (string * string) list -> int
```

`fillMergeFields ed bindings` populates `MERGEFIELD` fields matching `bindings`, returning the count filled.

### <a name="val-setsdttextbytag"></a>`setSdtTextByTag`

```sml
val setSdtTextByTag : editor -> {tag : string, text : string} -> int
```

`setSdtTextByTag ed {tag, text}` updates content controls tagged `tag`, returning the count updated.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setsdttextbytag.tag"></a>`tag` | `string` |  |
| <a name="fld-setsdttextbytag.text"></a>`text` | `string` |  |

### <a name="val-addimage"></a>`addImage`

```sml
val addImage : editor -> {bytes : Word8Vector.vector, name : string, descr : string, cx : OoxmlUnit.emu option, cy : OoxmlUnit.emu option} -> OoxmlDrawing.word_drawing
```

`addImage ed spec` embeds PNG/JPEG/TIFF bytes into `word/media/` and returns an inline `word_drawing`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addimage.bytes"></a>`bytes` | `Word8Vector.vector` |  |
| <a name="fld-addimage.name"></a>`name` | `string` |  |
| <a name="fld-addimage.descr"></a>`descr` | `string` |  |
| <a name="fld-addimage.cx"></a>`cx` | `OoxmlUnit.emu option` |  |
| <a name="fld-addimage.cy"></a>`cy` | `OoxmlUnit.emu option` |  |

### <a name="val-addcomment"></a>`addComment`

```sml
val addComment : editor -> {author : string, initials : string option, date : DateTime.instant option, text : string} -> int
```

`addComment ed spec` adds a comment to `word/comments.xml` and returns its allocated ID.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addcomment.author"></a>`author` | `string` |  |
| <a name="fld-addcomment.initials"></a>`initials` | `string option` |  |
| <a name="fld-addcomment.date"></a>`date` | `DateTime.instant option` |  |
| <a name="fld-addcomment.text"></a>`text` | `string` |  |

### <a name="val-addfootnote"></a>`addFootnote`

```sml
val addFootnote : editor -> string -> int
```

`addFootnote ed text` adds a footnote to `word/footnotes.xml` and returns its allocated ID.

### <a name="val-setheader"></a>`setHeader`

```sml
val setHeader : editor -> {kind : string, blocks : block list} -> unit
```

`setHeader ed {kind, blocks}` writes and links a section header (`"default"`, `"first"`, or `"even"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setheader.kind"></a>`kind` | `string` |  |
| <a name="fld-setheader.blocks"></a>`blocks` | `block list` |  |

### <a name="val-setfooter"></a>`setFooter`

```sml
val setFooter : editor -> {kind : string, blocks : block list} -> unit
```

`setFooter ed {kind, blocks}` writes and links a section footer (`"default"`, `"first"`, or `"even"`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-setfooter.kind"></a>`kind` | `string` |  |
| <a name="fld-setfooter.blocks"></a>`blocks` | `block list` |  |

### <a name="val-acceptallrevisions"></a>`acceptAllRevisions`

```sml
val acceptAllRevisions : editor -> int
```

`acceptAllRevisions ed` unwraps all `w:ins` and deletes all `w:del` tracked changes, returning the count.

### <a name="val-rejectallrevisions"></a>`rejectAllRevisions`

```sml
val rejectAllRevisions : editor -> int
```

`rejectAllRevisions ed` deletes all `w:ins` and restores all `w:del` tracked changes, returning the count.

### <a name="val-committobytes"></a>`commitToBytes`

```sml
val commitToBytes : Opc.write_options -> editor -> Word8Vector.vector
```

`commitToBytes opts ed` writes the updated `.docx` package to a byte vector.

### <a name="val-committofile"></a>`commitToFile`

```sml
val commitToFile : Opc.write_options -> editor -> string -> unit
```

`commitToFile opts ed path` writes the updated `.docx` package to `path`.

### <a name="val-commitatomic"></a>`commitAtomic`

```sml
val commitAtomic : Opc.write_options -> editor -> string -> unit
```

`commitAtomic opts ed path` atomically replaces `path` with the updated `.docx` package.

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_docx\_sig.sml; do not edit.</sub>
