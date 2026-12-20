# structure OdfOdp

[OpenDocument Format](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OdfOdp**

|  |  |
| --- | --- |
| Signature | [`ODF_ODP`](../sig/ODF_ODP.md) |
| Status | required |
| Members | 35 |
| Tests | not listed |
| Source | [lib/odf/odf\_odp.sml](../../../../lib/odf/odf_odp.sml) |

## Synopsis

```sml
structure OdfOdp :> ODF_ODP
```

OASIS ODF Part 3 Presentations (.odp/.otp/.fodp) and Drawings (.odg/.otg/.fodg)
reader, creator, and lossless surgical editor (docs/plans/lib/odf.md, M9).

## Members

What each means is on [`ODF_ODP`](../sig/ODF_ODP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`deck`](../sig/ODF_ODP.md#type-deck) | *a type of its own* |
| type | [`editor`](../sig/ODF_ODP.md#type-editor) | *a type of its own* |
| type | [`page`](../sig/ODF_ODP.md#type-page) | `{index : int, layoutName : string option, masterPageName : string option, name : string, notes : string option, shapes : OdfDraw.shape list, transition : string option}` |
| val | [`addBlankPage`](../sig/ODF_ODP.md#val-addblankpage) | `editor -> string -> int` |
| val | [`addImage`](../sig/ODF_ODP.md#val-addimage) | `editor -> {box : {height : real, width : real, x : real, y : real}, bytes : Word8Vector.vector, pageIdx : int} -> string option` |
| val | [`addPathShape`](../sig/ODF_ODP.md#val-addpathshape) | `editor -> {box : {height : real, width : real, x : real, y : real}, name : string, pageIdx : int, svgD : string, viewBox : string} -> bool` |
| val | [`addRectShape`](../sig/ODF_ODP.md#val-addrectshape) | `editor -> {box : {height : real, width : real, x : real, y : real}, name : string, pageIdx : int, text : string option} -> bool` |
| val | [`addTitleAndBodySlide`](../sig/ODF_ODP.md#val-addtitleandbodyslide) | `editor -> {bullets : string list, name : string, notes : string option, title : string} -> int` |
| val | [`clonePage`](../sig/ODF_ODP.md#val-clonepage) | `editor -> {newName : string, pageIdx : int} -> int` |
| val | [`close`](../sig/ODF_ODP.md#val-close) | `deck -> unit` |
| val | [`closeEditor`](../sig/ODF_ODP.md#val-closeeditor) | `editor -> unit` |
| val | [`commitAtomic`](../sig/ODF_ODP.md#val-commitatomic) | `{encrypt : ({cipher : OdfCrypto.cipher_alg, kdf : OdfCrypto.kdf_alg, rngSeed : Word64.word option} * string) option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/ODF_ODP.md#val-committobytes) | `{encrypt : ({cipher : OdfCrypto.cipher_alg, kdf : OdfCrypto.kdf_alg, rngSeed : Word64.word option} * string) option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/ODF_ODP.md#val-committofile) | `{encrypt : ({cipher : OdfCrypto.cipher_alg, kdf : OdfCrypto.kdf_alg, rngSeed : Word64.word option} * string) option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`commitToFlatXml`](../sig/ODF_ODP.md#val-committoflatxml) | `editor -> {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version}` |
| val | [`createDrawingEditor`](../sig/ODF_ODP.md#val-createdrawingeditor) | `{version : OdfNs.odf_version} -> editor` |
| val | [`createPresentationEditor`](../sig/ODF_ODP.md#val-createpresentationeditor) | `{version : OdfNs.odf_version} -> editor` |
| val | [`editBytes`](../sig/ODF_ODP.md#val-editbytes) | `Word8Vector.vector -> editor` |
| val | [`editDeck`](../sig/ODF_ODP.md#val-editdeck) | `deck -> editor` |
| val | [`editFile`](../sig/ODF_ODP.md#val-editfile) | `string -> editor` |
| val | [`extractText`](../sig/ODF_ODP.md#val-extracttext) | `deck -> string` |
| val | [`fromPackage`](../sig/ODF_ODP.md#val-frompackage) | `OdfPackage.package -> deck` |
| val | [`isDrawing`](../sig/ODF_ODP.md#val-isdrawing) | `deck -> bool` |
| val | [`openBytes`](../sig/ODF_ODP.md#val-openbytes) | `Word8Vector.vector -> deck` |
| val | [`openFile`](../sig/ODF_ODP.md#val-openfile) | `string -> deck` |
| val | [`packageEditor`](../sig/ODF_ODP.md#val-packageeditor) | `editor -> OdfPackage.editor` |
| val | [`packageOf`](../sig/ODF_ODP.md#val-packageof) | `deck -> OdfPackage.package` |
| val | [`pageCount`](../sig/ODF_ODP.md#val-pagecount) | `deck -> int` |
| val | [`pages`](../sig/ODF_ODP.md#val-pages) | `deck -> page list` |
| val | [`removePage`](../sig/ODF_ODP.md#val-removepage) | `editor -> int -> bool` |
| val | [`reorderPages`](../sig/ODF_ODP.md#val-reorderpages) | `editor -> int list -> unit` |
| val | [`replaceText`](../sig/ODF_ODP.md#val-replacetext) | `editor -> {find : string, replace : string} -> int` |
| val | [`setSlideNotes`](../sig/ODF_ODP.md#val-setslidenotes) | `editor -> {notes : string, pageIdx : int} -> bool` |
| val | [`styleSheet`](../sig/ODF_ODP.md#val-stylesheet) | `deck -> OdfStyle.style_sheet` |
| val | [`toPretty`](../sig/ODF_ODP.md#val-topretty) | `deck -> unit Pretty.doc` |

---

<sub>Generated by runedoc from lib/odf/odf\_odp.sml; do not edit.</sub>
