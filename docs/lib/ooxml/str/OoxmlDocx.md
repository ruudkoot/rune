# structure OoxmlDocx

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OoxmlDocx**

|  |  |
| --- | --- |
| Signature | [`OOXML_DOCX`](../sig/OOXML_DOCX.md) |
| Status | required |
| Members | 70 |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_docx.sml](../../../../lib/ooxml/ooxml_docx.sml) |

## Synopsis

```sml
structure OoxmlDocx :> OOXML_DOCX
```

ISO/IEC 29500-1 section 17 &amp; Part 4 WordprocessingML (.docx/.docm/.dotx/.dotm)
reader, style/numbering cascade resolver, creator, and lossless surgical
updater (docs/plans/lib/ooxml.md, M5-M6).

## Members

What each means is on [`OOXML_DOCX`](../sig/OOXML_DOCX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`block`](../sig/OOXML_DOCX.md#type-block) | `BParagraph` &#124; `BTable` &#124; `BSdtBlock` &#124; `BRaw` |
| type | [`comment`](../sig/OOXML_DOCX.md#type-comment) | `{author : string, blocks : block list, date : DateTime.instant option, id : int, initials : string option, paraId : string option, parentParaId : string option, resolved : bool}` |
| type | [`document`](../sig/OOXML_DOCX.md#type-document) | *a type of its own* |
| type | [`editor`](../sig/OOXML_DOCX.md#type-editor) | *a type of its own* |
| datatype | [`inline_node`](../sig/OOXML_DOCX.md#type-inline_node) | `IRun` &#124; `IHyperlink` &#124; `ISimpleField` &#124; `IMath` &#124; `IBookmarkStart` &#124; `IBookmarkEnd` &#124; `ICommentRangeStart` &#124; `ICommentRangeEnd` &#124; `IIns` &#124; `IDel` &#124; `ISdtInline` &#124; `IRaw` |
| type | [`note`](../sig/OOXML_DOCX.md#type-note) | `{blocks : block list, id : int, noteType : string option}` |
| type | [`para_props`](../sig/OOXML_DOCX.md#type-para_props) | `{align : string option, bidi : bool option, ilvl : int option, indentFirstLineTwip : int option, indentLeftTwip : int option, indentRightTwip : int option, keepLines : bool option, keepNext : bool option, lineSpacingTwip : int option, numId : int option, outlineLvl : int option, pageBreakBefore : bool option, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, spaceAfterTwip : int option, spaceBeforeTwip : int option, styleId : string option}` |
| type | [`paragraph`](../sig/OOXML_DOCX.md#type-paragraph) | `{inlines : inline_node list, props : para_props, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option}` |
| type | [`run`](../sig/OOXML_DOCX.md#type-run) | `{items : run_item list, props : run_props, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option}` |
| datatype | [`run_item`](../sig/OOXML_DOCX.md#type-run_item) | `RText` &#124; `RTab` &#124; `RBreak` &#124; `RCr` &#124; `RSoftHyphen` &#124; `RNoBreakHyphen` &#124; `RSym` &#124; `RDrawing` &#124; `RPict` &#124; `RFootnoteRef` &#124; `REndnoteRef` &#124; `RCommentRef` &#124; `RFldChar` &#124; `RInstrText` &#124; `RDelText` &#124; `RPageNum` &#124; `RRaw` |
| type | [`run_props`](../sig/OOXML_DOCX.md#type-run_props) | `{allCaps : bool option, bold : bool option, color : string option, fontAscii : string option, fontCs : string option, fontEastAsia : string option, fontHAnsi : string option, highlight : string option, italic : bool option, lang : string option, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, rtl : bool option, sizeHalfPt : int option, smallCaps : bool option, strike : bool option, styleId : string option, underline : string option, vanish : bool option, vertAlign : string option}` |
| type | [`section_props`](../sig/OOXML_DOCX.md#type-section_props) | `{differentFirstPage : bool, footerRels : (string * string) list, headerRels : (string * string) list, landscape : bool, marginBottomTwip : int, marginLeftTwip : int, marginRightTwip : int, marginTopTwip : int, pageHeightTwip : int, pageWidthTwip : int, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option}` |
| type | [`style_def`](../sig/OOXML_DOCX.md#type-style_def) | `{basedOn : string option, id : string, isDefault : bool, kind : string, name : string option, pPr : para_props option, rPr : run_props option}` |
| type | [`table`](../sig/OOXML_DOCX.md#type-table) | `{gridColsTwip : int list, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, rows : table_row list, styleId : string option}` |
| type | [`table_cell`](../sig/OOXML_DOCX.md#type-table_cell) | `{blocks : block list, gridSpan : int, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, vMerge : string option, widthTwip : int option}` |
| type | [`table_cell_data`](../sig/OOXML_DOCX.md#type-table_cell_data) | `{blocks : 'a list, gridSpan : int, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, vMerge : string option, widthTwip : int option}` |
| type | [`table_data`](../sig/OOXML_DOCX.md#type-table_data) | `{gridColsTwip : int list, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, rows : 'a table_row_data list, styleId : string option}` |
| type | [`table_row`](../sig/OOXML_DOCX.md#type-table_row) | `{cantSplit : bool, cells : table_cell list, isHeader : bool, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option}` |
| type | [`table_row_data`](../sig/OOXML_DOCX.md#type-table_row_data) | `{cantSplit : bool, cells : 'a table_cell_data list, isHeader : bool, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option}` |
| val | [`acceptAllRevisions`](../sig/OOXML_DOCX.md#val-acceptallrevisions) | `editor -> int` |
| val | [`addComment`](../sig/OOXML_DOCX.md#val-addcomment) | `editor -> {author : string, date : DateTime.instant option, initials : string option, text : string} -> int` |
| val | [`addFootnote`](../sig/OOXML_DOCX.md#val-addfootnote) | `editor -> string -> int` |
| val | [`addImage`](../sig/OOXML_DOCX.md#val-addimage) | `editor -> {bytes : Word8Vector.vector, cx : IntInf.int option, cy : IntInf.int option, descr : string, name : string} -> OoxmlDrawing.word_drawing` |
| val | [`appendParagraph`](../sig/OOXML_DOCX.md#val-appendparagraph) | `editor -> paragraph -> unit` |
| val | [`appendTable`](../sig/OOXML_DOCX.md#val-appendtable) | `editor -> table -> unit` |
| val | [`bodyBlocks`](../sig/OOXML_DOCX.md#val-bodyblocks) | `document -> block list` |
| val | [`charts`](../sig/OOXML_DOCX.md#val-charts) | `document -> (OpcUri.part_name * {axes : {crossAx : int, id : int, kind : string, maxVal : real option, minVal : real option, numFmt : string option, position : string, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, title : string option} list, externalDataRelId : string option, legendPos : string option, plots : (OoxmlChart.chart_kind * {bubbleSizes : {formatCode : string option, formula : string option, values : (int * real) list} option, categories : {formula : string option, values : (int * string) list} option, idx : int, name : {formula : string option, values : (int * string) list} option, order : int, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, values : {formatCode : string option, formula : string option, values : (int * real) list} option, xValues : {formatCode : string option, formula : string option, values : (int * real) list} option} list) list, raw : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option, title : string option}) list` |
| val | [`close`](../sig/OOXML_DOCX.md#val-close) | `document -> unit` |
| val | [`closeEditor`](../sig/OOXML_DOCX.md#val-closeeditor) | `editor -> unit` |
| val | [`comments`](../sig/OOXML_DOCX.md#val-comments) | `document -> comment list` |
| val | [`commitAtomic`](../sig/OOXML_DOCX.md#val-commitatomic) | `{interleaveChunkBytes : int option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/OOXML_DOCX.md#val-committobytes) | `{interleaveChunkBytes : int option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/OOXML_DOCX.md#val-committofile) | `{interleaveChunkBytes : int option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`conformanceOf`](../sig/OOXML_DOCX.md#val-conformanceof) | `document -> OoxmlNs.conformance` |
| val | [`createEditor`](../sig/OOXML_DOCX.md#val-createeditor) | `{conformance : OoxmlNs.conformance} -> editor` |
| val | [`editBytes`](../sig/OOXML_DOCX.md#val-editbytes) | `Word8Vector.vector -> editor` |
| val | [`editDocument`](../sig/OOXML_DOCX.md#val-editdocument) | `document -> editor` |
| val | [`editFile`](../sig/OOXML_DOCX.md#val-editfile) | `string -> editor` |
| val | [`emptyParaProps`](../sig/OOXML_DOCX.md#val-emptyparaprops) | `para_props` |
| val | [`emptyRunProps`](../sig/OOXML_DOCX.md#val-emptyrunprops) | `run_props` |
| val | [`endnotes`](../sig/OOXML_DOCX.md#val-endnotes) | `document -> note list` |
| val | [`extractText`](../sig/OOXML_DOCX.md#val-extracttext) | `document -> string` |
| val | [`fillMergeFields`](../sig/OOXML_DOCX.md#val-fillmergefields) | `editor -> (string * string) list -> int` |
| val | [`finalSection`](../sig/OOXML_DOCX.md#val-finalsection) | `document -> section_props` |
| val | [`footers`](../sig/OOXML_DOCX.md#val-footers) | `document -> (string * block list) list` |
| val | [`footnotes`](../sig/OOXML_DOCX.md#val-footnotes) | `document -> note list` |
| val | [`fromPackage`](../sig/OOXML_DOCX.md#val-frompackage) | `Opc.package -> document` |
| val | [`hasMacros`](../sig/OOXML_DOCX.md#val-hasmacros) | `document -> bool` |
| val | [`headers`](../sig/OOXML_DOCX.md#val-headers) | `document -> (string * block list) list` |
| val | [`insertParagraphAt`](../sig/OOXML_DOCX.md#val-insertparagraphat) | `editor -> int * paragraph -> unit` |
| val | [`opcEditorOf`](../sig/OOXML_DOCX.md#val-opceditorof) | `editor -> Opc.editor` |
| val | [`openBytes`](../sig/OOXML_DOCX.md#val-openbytes) | `Word8Vector.vector -> document` |
| val | [`openFile`](../sig/OOXML_DOCX.md#val-openfile) | `string -> document` |
| val | [`packageOf`](../sig/OOXML_DOCX.md#val-packageof) | `document -> Opc.package` |
| val | [`rejectAllRevisions`](../sig/OOXML_DOCX.md#val-rejectallrevisions) | `editor -> int` |
| val | [`replaceText`](../sig/OOXML_DOCX.md#val-replacetext) | `editor -> {find : string, replace : string} -> int` |
| val | [`resolveNumberLabel`](../sig/OOXML_DOCX.md#val-resolvenumberlabel) | `document -> {counters : int list, ilvl : int, numId : int} -> string option` |
| val | [`resolveParaProps`](../sig/OOXML_DOCX.md#val-resolveparaprops) | `document -> paragraph -> para_props` |
| val | [`resolveRunProps`](../sig/OOXML_DOCX.md#val-resolverunprops) | `document -> paragraph * run -> run_props` |
| val | [`setFooter`](../sig/OOXML_DOCX.md#val-setfooter) | `editor -> {blocks : block list, kind : string} -> unit` |
| val | [`setHeader`](../sig/OOXML_DOCX.md#val-setheader) | `editor -> {blocks : block list, kind : string} -> unit` |
| val | [`setSdtTextByTag`](../sig/OOXML_DOCX.md#val-setsdttextbytag) | `editor -> {tag : string, text : string} -> int` |
| val | [`setTableCellText`](../sig/OOXML_DOCX.md#val-settablecelltext) | `editor -> {col : int, row : int, tableIndex : int, text : string} -> unit` |
| val | [`simpleParagraph`](../sig/OOXML_DOCX.md#val-simpleparagraph) | `string -> paragraph` |
| val | [`simpleRun`](../sig/OOXML_DOCX.md#val-simplerun) | `string -> run` |
| val | [`simpleTable`](../sig/OOXML_DOCX.md#val-simpletable) | `string list list -> table` |
| val | [`styledParagraph`](../sig/OOXML_DOCX.md#val-styledparagraph) | `{runs : run list, styleId : string option} -> paragraph` |
| val | [`styles`](../sig/OOXML_DOCX.md#val-styles) | `document -> style_def list` |
| val | [`theme`](../sig/OOXML_DOCX.md#val-theme) | `document -> {clrSchemeName : string, colors : (OoxmlColor.scheme_slot * OoxmlColor.color_spec) list, fontSchemeName : string, majorFont : {complexScript : string, eastAsia : string, latin : string, scripts : (string * string) list}, minorFont : {complexScript : string, eastAsia : string, latin : string, scripts : (string * string) list}, name : string, raw : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option} option` |
| val | [`toPretty`](../sig/OOXML_DOCX.md#val-topretty) | `document -> unit Pretty.doc` |

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_docx.sml; do not edit.</sub>
