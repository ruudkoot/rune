# structure OoxmlPptx

[Office Open XML](../README.md) &rsaquo; Data formats &rsaquo; [Structures](../structures.md) &rsaquo; **OoxmlPptx**

|  |  |
| --- | --- |
| Signature | [`OOXML_PPTX`](../sig/OOXML_PPTX.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/ooxml/ooxml\_pptx.sml](../../../../lib/ooxml/ooxml_pptx.sml) |

## Synopsis

```sml
structure OoxmlPptx :> OOXML_PPTX
```

ISO/IEC 29500-1 section 19 &amp; Part 4 PresentationML (.pptx/.pptm/.potx/.ppsx)
reader with 3-tier Master -\> Layout -\> Slide inheritance, creator, and
lossless surgical updater (docs/plans/lib/ooxml.md, M9).

## Members

What each means is on [`OOXML_PPTX`](../sig/OOXML_PPTX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`editor`](../sig/OOXML_PPTX.md#type-editor) | *a type of its own* |
| type | [`placeholder_ref`](../sig/OOXML_PPTX.md#type-placeholder_ref) | `{idx : int option, phType : string option}` |
| type | [`presentation`](../sig/OOXML_PPTX.md#type-presentation) | *a type of its own* |
| type | [`slide`](../sig/OOXML_PPTX.md#type-slide) | `{comments : slide_comment list, hasAnimations : bool, hidden : bool, index : int, layoutPart : OpcUri.part_name option, notesText : string option, partName : OpcUri.part_name, shapes : slide_shape list, slideId : int, transition : slide_transition option}` |
| type | [`slide_comment`](../sig/OOXML_PPTX.md#type-slide_comment) | `{authorId : int, authorName : string option, date : DateTime.instant option, text : string}` |
| type | [`slide_layout`](../sig/OOXML_PPTX.md#type-slide_layout) | `{layoutType : string option, name : string, partName : OpcUri.part_name, shapes : slide_shape list}` |
| type | [`slide_master`](../sig/OOXML_PPTX.md#type-slide_master) | `{colorMap : (OoxmlColor.scheme_slot * OoxmlColor.scheme_slot) list, layouts : slide_layout list, partName : OpcUri.part_name, shapes : slide_shape list, theme : {clrSchemeName : string, colors : (OoxmlColor.scheme_slot * OoxmlColor.color_spec) list, fontSchemeName : string, majorFont : {complexScript : string, eastAsia : string, latin : string, scripts : (string * string) list}, minorFont : {complexScript : string, eastAsia : string, latin : string, scripts : (string * string) list}, name : string, raw : {baseUri : string option, doctype : {name : string, notations : {baseUri : string option, name : string, publicId : string option, systemId : string option} list, publicId : string option, systemId : string option, unparsedEntities : {baseUri : string option, name : string, notationName : string, publicId : string option, systemId : string} list} option, encoding : string option, epilog : Xml.prolog_item list, prolog : Xml.prolog_item list, root : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, standalone : bool option, version : XmlName.version} option} option}` |
| type | [`slide_shape`](../sig/OOXML_PPTX.md#type-slide_shape) | `{node : OoxmlDrawing.shape_node, placeholder : placeholder_ref option}` |
| type | [`slide_transition`](../sig/OOXML_PPTX.md#type-slide_transition) | `{advanceAfterMs : int option, advanceOnClick : bool, kind : string, raw : {attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list}, speed : string option}` |
| val | [`addBlankSlide`](../sig/OOXML_PPTX.md#val-addblankslide) | `editor -> int` |
| val | [`addSlideImage`](../sig/OOXML_PPTX.md#val-addslideimage) | `editor -> {bytes : Word8Vector.vector, name : string, slideIndex : int, xfrm : {extCx : IntInf.int, extCy : IntInf.int, flipH : bool, flipV : bool, offX : IntInf.int, offY : IntInf.int, rotDeg : real}} -> unit` |
| val | [`addTitleAndBodySlide`](../sig/OOXML_PPTX.md#val-addtitleandbodyslide) | `editor -> {body : string list, title : string} -> int` |
| val | [`cloneSlide`](../sig/OOXML_PPTX.md#val-cloneslide) | `editor -> int -> int` |
| val | [`close`](../sig/OOXML_PPTX.md#val-close) | `presentation -> unit` |
| val | [`closeEditor`](../sig/OOXML_PPTX.md#val-closeeditor) | `editor -> unit` |
| val | [`commitAtomic`](../sig/OOXML_PPTX.md#val-commitatomic) | `{interleaveChunkBytes : int option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`commitToBytes`](../sig/OOXML_PPTX.md#val-committobytes) | `{interleaveChunkBytes : int option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> Word8Vector.vector` |
| val | [`commitToFile`](../sig/OOXML_PPTX.md#val-committofile) | `{interleaveChunkBytes : int option, stripSignaturesOnEdit : bool, xmlWriteConfig : {emptyElementSyntax : bool, escapeNonAscii : bool, writeXmlDecl : bool}, zipOptions : {bzip2BlockSize : int, codecs : (int * {name : string, newDecoder : IntInf.int option -> {feed : Word8VectorSlice.slice -> {consumed : int, finished : bool, out : Word8Vector.vector}, finish : unit -> unit}, newEncoder : (Deflate.level -> {feed : Word8VectorSlice.slice -> Word8Vector.vector, finish : unit -> Word8Vector.vector}) option}) list, comment : string, defaultMethod : ZipFormat.method, deflateLevel : Deflate.level, emitExtendedTimestamp : bool, fixedTime : DateTime.instant option, forceZip64 : bool, lzmaProps : {dictSize : int, lc : int, lp : int, pb : int}, prefix : Word8Vector.vector, reproducible : bool, rngSeed : Word64.word option, sortEntries : bool, useDataDescriptor : bool, zstdOptions : {checksum : bool, level : Deflate.level, windowLog : int}}} -> editor -> string -> unit` |
| val | [`conformanceOf`](../sig/OOXML_PPTX.md#val-conformanceof) | `presentation -> OoxmlNs.conformance` |
| val | [`createEditor`](../sig/OOXML_PPTX.md#val-createeditor) | `{conformance : OoxmlNs.conformance, height : IntInf.int, width : IntInf.int} -> editor` |
| val | [`editBytes`](../sig/OOXML_PPTX.md#val-editbytes) | `Word8Vector.vector -> editor` |
| val | [`editFile`](../sig/OOXML_PPTX.md#val-editfile) | `string -> editor` |
| val | [`editPresentation`](../sig/OOXML_PPTX.md#val-editpresentation) | `presentation -> editor` |
| val | [`extractText`](../sig/OOXML_PPTX.md#val-extracttext) | `presentation -> string` |
| val | [`fromPackage`](../sig/OOXML_PPTX.md#val-frompackage) | `Opc.package -> presentation` |
| val | [`hasMacros`](../sig/OOXML_PPTX.md#val-hasmacros) | `presentation -> bool` |
| val | [`masters`](../sig/OOXML_PPTX.md#val-masters) | `presentation -> slide_master list` |
| val | [`opcEditorOf`](../sig/OOXML_PPTX.md#val-opceditorof) | `editor -> Opc.editor` |
| val | [`openBytes`](../sig/OOXML_PPTX.md#val-openbytes) | `Word8Vector.vector -> presentation` |
| val | [`openFile`](../sig/OOXML_PPTX.md#val-openfile) | `string -> presentation` |
| val | [`packageOf`](../sig/OOXML_PPTX.md#val-packageof) | `presentation -> Opc.package` |
| val | [`removeSlide`](../sig/OOXML_PPTX.md#val-removeslide) | `editor -> int -> bool` |
| val | [`reorderSlides`](../sig/OOXML_PPTX.md#val-reorderslides) | `editor -> int list -> unit` |
| val | [`replaceSlidePlaceholder`](../sig/OOXML_PPTX.md#val-replaceslideplaceholder) | `editor -> {phType : string, slideIndex : int, text : string} -> bool` |
| val | [`replaceText`](../sig/OOXML_PPTX.md#val-replacetext) | `editor -> {find : string, replace : string} -> int` |
| val | [`resolveShapeXfrm`](../sig/OOXML_PPTX.md#val-resolveshapexfrm) | `presentation * slide * slide_shape -> {extCx : IntInf.int, extCy : IntInf.int, flipH : bool, flipV : bool, offX : IntInf.int, offY : IntInf.int, rotDeg : real} option` |
| val | [`setSlideNotes`](../sig/OOXML_PPTX.md#val-setslidenotes) | `editor -> {notes : string, slideIndex : int} -> unit` |
| val | [`size16x9`](../sig/OOXML_PPTX.md#val-size16x9) | `{height : IntInf.int, width : IntInf.int}` |
| val | [`size4x3`](../sig/OOXML_PPTX.md#val-size4x3) | `{height : IntInf.int, width : IntInf.int}` |
| val | [`slideSize`](../sig/OOXML_PPTX.md#val-slidesize) | `presentation -> {cx : IntInf.int, cy : IntInf.int}` |
| val | [`slides`](../sig/OOXML_PPTX.md#val-slides) | `presentation -> slide list` |
| val | [`toPretty`](../sig/OOXML_PPTX.md#val-topretty) | `presentation -> unit Pretty.doc` |

---

<sub>Generated by runedoc from lib/ooxml/ooxml\_pptx.sml; do not edit.</sub>
