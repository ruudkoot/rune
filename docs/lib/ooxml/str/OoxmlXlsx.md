# structure OoxmlXlsx

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OoxmlXlsx**

|  |  |
| --- | --- |
| Signature | [`OOXML_XLSX`](../sig/OOXML_XLSX.md) |
| Status | required |
| Members | 58 |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_xlsx.sml](../../../../lib/ooxml/ooxml_xlsx.sml) |

## Synopsis

```sml
structure OoxmlXlsx :> OOXML_XLSX
```

ISO/IEC 29500-1 section 18 &amp; Part 4 SpreadsheetML (.xlsx/.xlsm/.xltx/.xltm)
reader, style/formula resolver, creator, and lossless surgical updater
(docs/plans/lib/ooxml.md, M7-M8).

## Members

What each means is on [`OOXML_XLSX`](../sig/OOXML_XLSX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cell`](../sig/OOXML_XLSX.md#type-cell) | `{col : int, formula : cell_formula option, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, row : int, styleIdx : int option, value : cell_value}` |
| type | [`cell_formula`](../sig/OOXML_XLSX.md#type-cell_formula) | `{kind : formula_kind, text : string}` |
| type | [`cell_style`](../sig/OOXML_XLSX.md#type-cell_style) | `{bold : bool, fillColor : OoxmlColor.color_spec option, fontColor : OoxmlColor.color_spec option, fontName : string option, fontSizePt : real option, hAlign : string option, italic : bool, numFmtCode : string option, numFmtId : int, vAlign : string option, wrapText : bool}` |
| datatype | [`cell_value`](../sig/OOXML_XLSX.md#type-cell_value) | `CEmpty` &#124; `CNumber` &#124; `CString` &#124; `CBool` &#124; `CError` &#124; `CDate` |
| type | [`comment_entry`](../sig/OOXML_XLSX.md#type-comment_entry) | `{author : string, cellRef : string, isThreaded : bool, parentId : string option, text : string}` |
| type | [`defined_name`](../sig/OOXML_XLSX.md#type-defined_name) | `{formula : string, hidden : bool, localSheetId : int option, name : string}` |
| type | [`editor`](../sig/OOXML_XLSX.md#type-editor) | *a type of its own* |
| datatype | [`formula_kind`](../sig/OOXML_XLSX.md#type-formula_kind) | `FNormal` &#124; `FArray` &#124; `FSharedMaster` &#124; `FSharedRef` &#124; `FDataTable` |
| type | [`sheet_info`](../sig/OOXML_XLSX.md#type-sheet_info) | `{isChartsheet : bool, name : string, partName : OpcUri.part_name, relId : string, sheetId : int, state : sheet_state}` |
| datatype | [`sheet_state`](../sig/OOXML_XLSX.md#type-sheet_state) | `Visible` &#124; `Hidden` &#124; `VeryHidden` |
| type | [`table_def`](../sig/OOXML_XLSX.md#type-table_def) | `{columns : string list, displayName : string, id : int, name : string, refRange : string, styleName : string option, totalsRowShown : bool}` |
| type | [`workbook`](../sig/OOXML_XLSX.md#type-workbook) | *a type of its own* |
| val | [`addComment`](../sig/OOXML_XLSX.md#val-addcomment) | `editor -> {author : string, cellRef : string, sheet : string, text : string} -> unit` |
| val | [`addSheet`](../sig/OOXML_XLSX.md#val-addsheet) | `editor -> string -> unit` |
| val | [`addStyle`](../sig/OOXML_XLSX.md#val-addstyle) | `editor -> cell_style -> int` |
| val | [`clearCell`](../sig/OOXML_XLSX.md#val-clearcell) | `editor -> {col : int, row : int, sheet : string} -> unit` |
| val | [`close`](../sig/OOXML_XLSX.md#val-close) | `workbook -> unit` |
| val | [`closeEditor`](../sig/OOXML_XLSX.md#val-closeeditor) | `editor -> unit` |
| val | [`commitAtomic`](../sig/OOXML_XLSX.md#val-commitatomic) | `{interleaveChunkBytes : int option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/OOXML_XLSX.md#val-committobytes) | `{interleaveChunkBytes : int option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/OOXML_XLSX.md#val-committofile) | `{interleaveChunkBytes : int option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`conformanceOf`](../sig/OOXML_XLSX.md#val-conformanceof) | `workbook -> OoxmlNs.conformance` |
| val | [`createEditor`](../sig/OOXML_XLSX.md#val-createeditor) | `{conformance : OoxmlNs.conformance, dateSystem : OoxmlNumFmt.date_system} -> editor` |
| val | [`dateSystemOf`](../sig/OOXML_XLSX.md#val-datesystemof) | `workbook -> OoxmlNumFmt.date_system` |
| val | [`defaultCellStyle`](../sig/OOXML_XLSX.md#val-defaultcellstyle) | `cell_style` |
| val | [`definedNames`](../sig/OOXML_XLSX.md#val-definednames) | `workbook -> defined_name list` |
| val | [`editBytes`](../sig/OOXML_XLSX.md#val-editbytes) | `Word8Vector.vector -> editor` |
| val | [`editFile`](../sig/OOXML_XLSX.md#val-editfile) | `string -> editor` |
| val | [`editWorkbook`](../sig/OOXML_XLSX.md#val-editworkbook) | `workbook -> editor` |
| val | [`evaluateCell`](../sig/OOXML_XLSX.md#val-evaluatecell) | `workbook * string * {col : int, row : int} -> OoxmlFormula.value` |
| val | [`findSheet`](../sig/OOXML_XLSX.md#val-findsheet) | `workbook * string -> sheet_info option` |
| val | [`formatCell`](../sig/OOXML_XLSX.md#val-formatcell) | `workbook -> cell -> string` |
| val | [`fromPackage`](../sig/OOXML_XLSX.md#val-frompackage) | `Opc.package -> workbook` |
| val | [`hasMacros`](../sig/OOXML_XLSX.md#val-hasmacros) | `workbook -> bool` |
| val | [`mergeCells`](../sig/OOXML_XLSX.md#val-mergecells) | `editor -> {refRange : string, sheet : string} -> unit` |
| val | [`mergedRanges`](../sig/OOXML_XLSX.md#val-mergedranges) | `workbook * sheet_info -> string list` |
| val | [`opcEditorOf`](../sig/OOXML_XLSX.md#val-opceditorof) | `editor -> Opc.editor` |
| val | [`openBytes`](../sig/OOXML_XLSX.md#val-openbytes) | `Word8Vector.vector -> workbook` |
| val | [`openFile`](../sig/OOXML_XLSX.md#val-openfile) | `string -> workbook` |
| val | [`packageOf`](../sig/OOXML_XLSX.md#val-packageof) | `workbook -> Opc.package` |
| val | [`pivotTableParts`](../sig/OOXML_XLSX.md#val-pivottableparts) | `workbook * sheet_info -> OpcUri.part_name list` |
| val | [`readCell`](../sig/OOXML_XLSX.md#val-readcell) | `workbook * sheet_info * {col : int, row : int} -> cell option` |
| val | [`readSheetCells`](../sig/OOXML_XLSX.md#val-readsheetcells) | `workbook * sheet_info -> cell list` |
| val | [`recalculate`](../sig/OOXML_XLSX.md#val-recalculate) | `editor -> unit` |
| val | [`removeSheet`](../sig/OOXML_XLSX.md#val-removesheet) | `editor -> string -> bool` |
| val | [`renameSheet`](../sig/OOXML_XLSX.md#val-renamesheet) | `editor -> {from : string, to : string} -> unit` |
| val | [`setCell`](../sig/OOXML_XLSX.md#val-setcell) | `editor -> {col : int, row : int, sheet : string, styleIdx : int option, value : cell_value} -> unit` |
| val | [`setDefinedName`](../sig/OOXML_XLSX.md#val-setdefinedname) | `editor -> defined_name -> unit` |
| val | [`setFormula`](../sig/OOXML_XLSX.md#val-setformula) | `editor -> {cachedValue : cell_value option, col : int, formula : string, row : int, sheet : string, styleIdx : int option} -> unit` |
| val | [`sharedStrings`](../sig/OOXML_XLSX.md#val-sharedstrings) | `workbook -> string vector` |
| val | [`sheetCharts`](../sig/OOXML_XLSX.md#val-sheetcharts) | `workbook * sheet_info -> (OpcUri.part_name * {axes : {crossAx : int, id : int, kind : string, maxVal : real option, minVal : real option, numFmt : string option, position : string, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, title : string option} list, externalDataRelId : string option, legendPos : string option, plots : (OoxmlChart.chart_kind * {bubbleSizes : {formatCode : string option, formula : string option, values : (int * real) list} option, categories : {formula : string option, values : (int * string) list} option, idx : int, name : {formula : string option, values : (int * string) list} option, order : int, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} option, values : {formatCode : string option, formula : string option, values : (int * real) list} option, xValues : {formatCode : string option, formula : string option, values : (int * real) list} option} list) list, raw : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option, title : string option}) list` |
| val | [`sheetComments`](../sig/OOXML_XLSX.md#val-sheetcomments) | `workbook * sheet_info -> comment_entry list` |
| val | [`sheetDrawings`](../sig/OOXML_XLSX.md#val-sheetdrawings) | `workbook * sheet_info -> OoxmlDrawing.sheet_anchor list` |
| val | [`sheetTables`](../sig/OOXML_XLSX.md#val-sheettables) | `workbook * sheet_info -> table_def list` |
| val | [`sheets`](../sig/OOXML_XLSX.md#val-sheets) | `workbook -> sheet_info list` |
| val | [`styleOf`](../sig/OOXML_XLSX.md#val-styleof) | `workbook * int -> cell_style option` |
| val | [`theme`](../sig/OOXML_XLSX.md#val-theme) | `workbook -> {clrSchemeName : string, colors : (OoxmlColor.scheme_slot * OoxmlColor.color_spec) list, fontSchemeName : string, majorFont : {complexScript : string, eastAsia : string, latin : string, scripts : (string * string) list}, minorFont : {complexScript : string, eastAsia : string, latin : string, scripts : (string * string) list}, name : string, raw : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option} option` |
| val | [`toPretty`](../sig/OOXML_XLSX.md#val-topretty) | `workbook -> unit Pretty.doc` |

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_xlsx.sml; do not edit.</sub>
