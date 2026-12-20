# structure OdfOdt

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OdfOdt**

|  |  |
| --- | --- |
| Signature | [`ODF_ODT`](../sig/ODF_ODT.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/odf/odf\_odt.sml](../../../../lib/odf/odf_odt.sml) |

## Synopsis

```sml
structure OdfOdt :> ODF_ODT
```

OASIS ODF Part 3 Text Documents (.odt/.ott/.fodt/.odm) reader, creator,
and lossless surgical editor (docs/plans/lib/odf.md, M5-M6).

## Members

What each means is on [`ODF_ODT`](../sig/ODF_ODT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`annotation`](../sig/ODF_ODT.md#type-annotation) | `{creator : string option, date : string option, text : string}` |
| datatype | [`block`](../sig/ODF_ODT.md#type-block) | `Heading` &#124; `Paragraph` &#124; `ListBlock` &#124; `TableBlock` &#124; `SectionBlock` &#124; `OtherBlock` |
| type | [`document`](../sig/ODF_ODT.md#type-document) | *a type of its own* |
| type | [`editor`](../sig/ODF_ODT.md#type-editor) | *a type of its own* |
| type | [`note`](../sig/ODF_ODT.md#type-note) | `{citation : string option, id : string option, isEndnote : bool, text : string}` |
| type | [`table_cell`](../sig/ODF_ODT.md#type-table_cell) | `{colSpan : int, rowSpan : int, styleName : string option, text : string}` |
| type | [`tracked_change`](../sig/ODF_ODT.md#type-tracked_change) | `{creator : string option, date : string option, id : string, kind : string}` |
| val | [`acceptAllRevisions`](../sig/ODF_ODT.md#val-acceptallrevisions) | `editor -> int` |
| val | [`addComment`](../sig/ODF_ODT.md#val-addcomment) | `editor -> {creator : string, date : string option, text : string} -> unit` |
| val | [`addFootnote`](../sig/ODF_ODT.md#val-addfootnote) | `editor -> {citation : string, id : string, text : string} -> unit` |
| val | [`addImage`](../sig/ODF_ODT.md#val-addimage) | `editor -> {bytes : Word8Vector.vector, caption : string option, heightMm : real option, widthMm : real option} -> string` |
| val | [`addMath`](../sig/ODF_ODT.md#val-addmath) | `editor -> {formula : {altimg : string option, alttext : string option, attrs : {arg : string option, class : string option, dir : MathmlTypes.direction option, displaystyle : bool option, extraAttrs : (string * string) list, href : string option, id : string option, intent : string option, mathbackground : string option, mathcolor : string option, mathsize : MathmlTypes.length option, mathvariant : MathmlOpDict.math_variant option, scriptlevel : string option, style : string option, xref : string option}, body : MathmlTypes.node list, cdgroup : string option, dir : MathmlTypes.direction option, display : MathmlTypes.display_mode, maxwidth : MathmlTypes.length option, overflow : MathmlTypes.overflow_mode option, xmlDoc : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option}, heightMm : real, widthMm : real} -> string` |
| val | [`annotations`](../sig/ODF_ODT.md#val-annotations) | `document -> annotation list` |
| val | [`appendHeading`](../sig/ODF_ODT.md#val-appendheading) | `editor -> {level : int, styleName : string option, text : string} -> unit` |
| val | [`appendList`](../sig/ODF_ODT.md#val-appendlist) | `editor -> {items : string list, styleName : string option} -> unit` |
| val | [`appendParagraph`](../sig/ODF_ODT.md#val-appendparagraph) | `editor -> {styleName : string option, text : string} -> unit` |
| val | [`appendTable`](../sig/ODF_ODT.md#val-appendtable) | `editor -> {name : string, rows : string list list} -> unit` |
| val | [`bodyBlocks`](../sig/ODF_ODT.md#val-bodyblocks) | `document -> block list` |
| val | [`close`](../sig/ODF_ODT.md#val-close) | `document -> unit` |
| val | [`closeEditor`](../sig/ODF_ODT.md#val-closeeditor) | `editor -> unit` |
| val | [`commitAtomic`](../sig/ODF_ODT.md#val-commitatomic) | `{encrypt : ({cipher : OdfCrypto.cipher_alg, kdf : OdfCrypto.kdf_alg, rngSeed : Word64.word option} * string) option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/ODF_ODT.md#val-committobytes) | `{encrypt : ({cipher : OdfCrypto.cipher_alg, kdf : OdfCrypto.kdf_alg, rngSeed : Word64.word option} * string) option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/ODF_ODT.md#val-committofile) | `{encrypt : ({cipher : OdfCrypto.cipher_alg, kdf : OdfCrypto.kdf_alg, rngSeed : Word64.word option} * string) option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`commitToFlatXml`](../sig/ODF_ODT.md#val-committoflatxml) | `editor -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`createEditor`](../sig/ODF_ODT.md#val-createeditor) | `{version : OdfNs.odf_version} -> editor` |
| val | [`decodeWhitespaceNodes`](../sig/ODF_ODT.md#val-decodewhitespacenodes) | `Xml.node list -> string` |
| val | [`editBytes`](../sig/ODF_ODT.md#val-editbytes) | `Word8Vector.vector -> editor` |
| val | [`editDocument`](../sig/ODF_ODT.md#val-editdocument) | `document -> editor` |
| val | [`editFile`](../sig/ODF_ODT.md#val-editfile) | `string -> editor` |
| val | [`encodeWhitespaceNodes`](../sig/ODF_ODT.md#val-encodewhitespacenodes) | `string -> Xml.node list` |
| val | [`extractText`](../sig/ODF_ODT.md#val-extracttext) | `document -> string` |
| val | [`footers`](../sig/ODF_ODT.md#val-footers) | `document -> string list` |
| val | [`fromPackage`](../sig/ODF_ODT.md#val-frompackage) | `OdfPackage.package -> document` |
| val | [`headers`](../sig/ODF_ODT.md#val-headers) | `document -> string list` |
| val | [`notes`](../sig/ODF_ODT.md#val-notes) | `document -> note list` |
| val | [`openBytes`](../sig/ODF_ODT.md#val-openbytes) | `Word8Vector.vector -> document` |
| val | [`openFile`](../sig/ODF_ODT.md#val-openfile) | `string -> document` |
| val | [`packageEditor`](../sig/ODF_ODT.md#val-packageeditor) | `editor -> OdfPackage.editor` |
| val | [`packageOf`](../sig/ODF_ODT.md#val-packageof) | `document -> OdfPackage.package` |
| val | [`rejectAllRevisions`](../sig/ODF_ODT.md#val-rejectallrevisions) | `editor -> int` |
| val | [`replaceText`](../sig/ODF_ODT.md#val-replacetext) | `editor -> {find : string, replace : string} -> int` |
| val | [`setFooter`](../sig/ODF_ODT.md#val-setfooter) | `editor -> string -> unit` |
| val | [`setHeader`](../sig/ODF_ODT.md#val-setheader) | `editor -> string -> unit` |
| val | [`setTableCellText`](../sig/ODF_ODT.md#val-settablecelltext) | `editor -> {col : int, row : int, tableIdx : int, text : string} -> bool` |
| val | [`setUserField`](../sig/ODF_ODT.md#val-setuserfield) | `editor -> {name : string, value : string} -> unit` |
| val | [`styleSheet`](../sig/ODF_ODT.md#val-stylesheet) | `document -> OdfStyle.style_sheet` |
| val | [`toPretty`](../sig/ODF_ODT.md#val-topretty) | `document -> unit Pretty.doc` |
| val | [`trackedChanges`](../sig/ODF_ODT.md#val-trackedchanges) | `document -> tracked_change list` |
| val | [`userFields`](../sig/ODF_ODT.md#val-userfields) | `document -> (string * string) list` |

---

<sub>Generated by runedoc from lib/odf/odf\_odt.sml; do not edit.</sub>
