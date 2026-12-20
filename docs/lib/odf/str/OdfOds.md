# structure OdfOds

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OdfOds**

|  |  |
| --- | --- |
| Signature | [`ODF_ODS`](../sig/ODF_ODS.md) |
| Status | required |
| Members | 44 |
| Tests | not listed |
| Source | [lib/odf/odf\_ods.sml](../../../../lib/odf/odf_ods.sml) |

## Synopsis

```sml
structure OdfOds :> ODF_ODS
```

OASIS ODF Part 3 Spreadsheets (.ods/.ots/.fods) reader, OpenFormula
evaluator with cycle detection, RELAX-NG-valid creator, and surgical
updater with automatic repeated-row/col splitting (docs/plans/lib/odf.md, M7-M8).

## Members

What each means is on [`ODF_ODS`](../sig/ODF_ODS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cell`](../sig/ODF_ODS.md#type-cell) | `{annotation : string option, col : int, colSpan : int, displayText : string, formula : string option, row : int, rowSpan : int, styleName : string option, value : cell_value}` |
| datatype | [`cell_value`](../sig/ODF_ODS.md#type-cell_value) | `CellEmpty` &#124; `CellFloat` &#124; `CellPercentage` &#124; `CellCurrency` &#124; `CellDate` &#124; `CellTime` &#124; `CellBool` &#124; `CellString` |
| type | [`editor`](../sig/ODF_ODS.md#type-editor) | *a type of its own* |
| type | [`named_expr`](../sig/ODF_ODS.md#type-named_expr) | `{baseCell : string option, expression : string, name : string}` |
| type | [`read_limits`](../sig/ODF_ODS.md#type-read_limits) | `{maxExpandedCells : int, maxExpandedRows : int}` |
| type | [`sheet_info`](../sig/ODF_ODS.md#type-sheet_info) | `{index : int, name : string, protected : bool}` |
| type | [`workbook`](../sig/ODF_ODS.md#type-workbook) | *a type of its own* |
| val | [`addComment`](../sig/ODF_ODS.md#val-addcomment) | `editor -> {col : int, creator : string, row : int, sheet : string, text : string} -> unit` |
| val | [`addSheet`](../sig/ODF_ODS.md#val-addsheet) | `editor -> string -> unit` |
| val | [`clearCell`](../sig/ODF_ODS.md#val-clearcell) | `editor -> {col : int, row : int, sheet : string} -> unit` |
| val | [`close`](../sig/ODF_ODS.md#val-close) | `workbook -> unit` |
| val | [`closeEditor`](../sig/ODF_ODS.md#val-closeeditor) | `editor -> unit` |
| val | [`commitAtomic`](../sig/ODF_ODS.md#val-commitatomic) | `{encrypt : ({cipher : OdfCrypto.cipher_alg, kdf : OdfCrypto.kdf_alg, rngSeed : Word64.word option} * string) option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/ODF_ODS.md#val-committobytes) | `{encrypt : ({cipher : OdfCrypto.cipher_alg, kdf : OdfCrypto.kdf_alg, rngSeed : Word64.word option} * string) option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/ODF_ODS.md#val-committofile) | `{encrypt : ({cipher : OdfCrypto.cipher_alg, kdf : OdfCrypto.kdf_alg, rngSeed : Word64.word option} * string) option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`commitToFlatXml`](../sig/ODF_ODS.md#val-committoflatxml) | `editor -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`createEditor`](../sig/ODF_ODS.md#val-createeditor) | `{version : OdfNs.odf_version} -> editor` |
| val | [`dataStyles`](../sig/ODF_ODS.md#val-datastyles) | `workbook -> OdfDataStyle.registry` |
| val | [`defaultReadLimits`](../sig/ODF_ODS.md#val-defaultreadlimits) | `read_limits` |
| val | [`editBytes`](../sig/ODF_ODS.md#val-editbytes) | `Word8Vector.vector -> editor` |
| val | [`editFile`](../sig/ODF_ODS.md#val-editfile) | `string -> editor` |
| val | [`editWorkbook`](../sig/ODF_ODS.md#val-editworkbook) | `workbook -> editor` |
| val | [`evaluateCell`](../sig/ODF_ODS.md#val-evaluatecell) | `workbook * string * int * int -> Formula.value` |
| val | [`extractText`](../sig/ODF_ODS.md#val-extracttext) | `workbook -> string` |
| val | [`fromPackage`](../sig/ODF_ODS.md#val-frompackage) | `OdfPackage.package -> workbook` |
| val | [`namedExpressions`](../sig/ODF_ODS.md#val-namedexpressions) | `workbook -> named_expr list` |
| val | [`nullDateOf`](../sig/ODF_ODS.md#val-nulldateof) | `workbook -> CivilDate.t` |
| val | [`openBytes`](../sig/ODF_ODS.md#val-openbytes) | `Word8Vector.vector -> workbook` |
| val | [`openFile`](../sig/ODF_ODS.md#val-openfile) | `string -> workbook` |
| val | [`packageEditor`](../sig/ODF_ODS.md#val-packageeditor) | `editor -> OdfPackage.editor` |
| val | [`packageOf`](../sig/ODF_ODS.md#val-packageof) | `workbook -> OdfPackage.package` |
| val | [`readCell`](../sig/ODF_ODS.md#val-readcell) | `workbook * string * int * int -> cell option` |
| val | [`readSheetCells`](../sig/ODF_ODS.md#val-readsheetcells) | `workbook * string -> cell list` |
| val | [`readSheetCellsWith`](../sig/ODF_ODS.md#val-readsheetcellswith) | `read_limits -> workbook * string -> cell list` |
| val | [`recalculate`](../sig/ODF_ODS.md#val-recalculate) | `editor -> int` |
| val | [`removeSheet`](../sig/ODF_ODS.md#val-removesheet) | `editor -> string -> bool` |
| val | [`renameSheet`](../sig/ODF_ODS.md#val-renamesheet) | `editor -> {from : string, to : string} -> bool` |
| val | [`setCell`](../sig/ODF_ODS.md#val-setcell) | `editor -> {col : int, row : int, sheet : string, value : cell_value} -> unit` |
| val | [`setFormula`](../sig/ODF_ODS.md#val-setformula) | `editor -> {cachedValue : cell_value option, col : int, formula : string, row : int, sheet : string} -> unit` |
| val | [`setNamedRange`](../sig/ODF_ODS.md#val-setnamedrange) | `editor -> {baseCell : string, name : string, range : string} -> unit` |
| val | [`sheetNames`](../sig/ODF_ODS.md#val-sheetnames) | `workbook -> string list` |
| val | [`sheets`](../sig/ODF_ODS.md#val-sheets) | `workbook -> sheet_info list` |
| val | [`styleSheet`](../sig/ODF_ODS.md#val-stylesheet) | `workbook -> OdfStyle.style_sheet` |
| val | [`toPretty`](../sig/ODF_ODS.md#val-topretty) | `workbook -> unit Pretty.doc` |

---

<sub>Generated by runedoc from lib/odf/odf\_ods.sml; do not edit.</sub>
