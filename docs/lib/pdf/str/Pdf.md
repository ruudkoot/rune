# structure Pdf

[PDF 1.7 and PDF 2.0](../README.md) &rsaquo; Graphics &rsaquo; [Structures](../structures.md) &rsaquo; **Pdf**

|  |  |
| --- | --- |
| Signature | [`PDF`](../sig/PDF.md) |
| Status | required |
| Members | 48 |
| Tests | not listed |
| Source | [lib/pdf/pdf.sml](../../../../lib/pdf/pdf.sml) |

## Synopsis

```sml
structure Pdf : PDF
```

## Members

What each means is on [`PDF`](../sig/PDF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`document`](../sig/PDF.md#type-document) | *a type of its own* |
| type | [`limits`](../sig/PDF.md#type-limits) | `{maxFilterDepth : int, maxObjects : int, maxPages : int, maxRefDepth : int, maxStreamBytes : int}` |
| datatype | [`outline_item`](../sig/PDF.md#type-outline_item) | `OutlineItem` |
| type | [`output_intent`](../sig/PDF.md#type-output_intent) | `{destOutputProfile : Icc.profile, info : string, outputConditionIdentifier : string, registryName : string option, subtype : string}` |
| datatype | [`struct_elem`](../sig/PDF.md#type-struct_elem) | `StructElem` |
| datatype | [`version`](../sig/PDF.md#type-version) | `Pdf1_7` &#124; `Pdf2_0` |
| type | [`write_options`](../sig/PDF.md#type-write_options) | `{compressStreams : bool, deterministicId : bool, version : version, xref : xref_mode}` |
| type | [`xmp_info`](../sig/PDF.md#type-xmp_info) | `{authors : string list, createDate : string option, creatorTool : string option, keywords : string list, modifyDate : string option, pdfaPart : (int * string) option, producer : string option, subject : string option, title : string option}` |
| datatype | [`xref_mode`](../sig/PDF.md#type-xref_mode) | `ClassicXref` &#124; `XrefStream` |
| val | [`addBlankPage`](../sig/PDF.md#val-addblankpage) | `document * {llx : real, lly : real, urx : real, ury : real} -> document * int` |
| val | [`addFont`](../sig/PDF.md#val-addfont) | `document * string * PdfFont.font_handle -> document * string` |
| val | [`addImage`](../sig/PDF.md#val-addimage) | `document * string * Image.t -> document * string` |
| val | [`addJpeg`](../sig/PDF.md#val-addjpeg) | `document * string * Word8Vector.vector -> document * string` |
| val | [`addTiffG4`](../sig/PDF.md#val-addtiffg4) | `document * string * Word8Vector.vector -> document * string` |
| val | [`attachXmpBytes`](../sig/PDF.md#val-attachxmpbytes) | `Word8Vector.vector -> document -> document` |
| val | [`buildXmpPacket`](../sig/PDF.md#val-buildxmppacket) | `xmp_info -> Word8Vector.vector` |
| val | [`catalogRef`](../sig/PDF.md#val-catalogref) | `document -> {gen : int, objNum : int}` |
| val | [`defaultLimits`](../sig/PDF.md#val-defaultlimits) | `limits` |
| val | [`defaultWriteOptions`](../sig/PDF.md#val-defaultwriteoptions) | `write_options` |
| val | [`empty`](../sig/PDF.md#val-empty) | `unit -> document` |
| val | [`emptyWith`](../sig/PDF.md#val-emptywith) | `version -> document` |
| val | [`emptyXmp`](../sig/PDF.md#val-emptyxmp) | `xmp_info` |
| val | [`extractPageText`](../sig/PDF.md#val-extractpagetext) | `document * int -> string` |
| val | [`getPage`](../sig/PDF.md#val-getpage) | `document * int -> PdfPage.page` |
| val | [`openFile`](../sig/PDF.md#val-openfile) | `string -> document` |
| val | [`openFileWithLimits`](../sig/PDF.md#val-openfilewithlimits) | `limits -> string -> document` |
| val | [`pageCount`](../sig/PDF.md#val-pagecount) | `document -> int` |
| val | [`pages`](../sig/PDF.md#val-pages) | `document -> PdfPage.page vector` |
| val | [`parse`](../sig/PDF.md#val-parse) | `Word8Vector.vector -> document` |
| val | [`parseWithLimits`](../sig/PDF.md#val-parsewithlimits) | `limits -> Word8Vector.vector -> document` |
| val | [`parseXmpPacket`](../sig/PDF.md#val-parsexmppacket) | `Word8Vector.vector -> xmp_info` |
| val | [`store`](../sig/PDF.md#val-store) | `document -> PdfCos.store` |
| val | [`toPretty`](../sig/PDF.md#val-topretty) | `document -> unit Pretty.doc` |
| val | [`updatePage`](../sig/PDF.md#val-updatepage) | `document * int * (PdfPage.page -> PdfPage.page) -> document` |
| val | [`version`](../sig/PDF.md#val-version) | `document -> version` |
| val | [`withOutlines`](../sig/PDF.md#val-withoutlines) | `outline_item list -> document -> document` |
| val | [`withOutputIntents`](../sig/PDF.md#val-withoutputintents) | `output_intent list -> document -> document` |
| val | [`withStore`](../sig/PDF.md#val-withstore) | `PdfCos.store -> document -> document` |
| val | [`withStructTree`](../sig/PDF.md#val-withstructtree) | `struct_elem -> document -> document` |
| val | [`withXmpMetadata`](../sig/PDF.md#val-withxmpmetadata) | `xmp_info -> document -> document` |
| val | [`wrapXmpPacket`](../sig/PDF.md#val-wrapxmppacket) | `{attributes : {attrType : XmlDtd.attr_type, name : {localName : string, prefix : string option, uri : string option}, specified : bool, value : string} list, children : Xml.node list, name : {localName : string, prefix : string option, uri : string option}, namespaces : {prefix : string option, uri : string} list} -> Word8Vector.vector` |
| val | [`write`](../sig/PDF.md#val-write) | `document -> Word8Vector.vector` |
| val | [`writeAtomic`](../sig/PDF.md#val-writeatomic) | `string * document -> unit` |
| val | [`writeFile`](../sig/PDF.md#val-writefile) | `string * document -> unit` |
| val | [`writeIncremental`](../sig/PDF.md#val-writeincremental) | `{modified : document, original : Word8Vector.vector} -> Word8Vector.vector` |
| val | [`writeWith`](../sig/PDF.md#val-writewith) | `write_options -> document -> Word8Vector.vector` |
| val | [`xmpMetadata`](../sig/PDF.md#val-xmpmetadata) | `document -> xmp_info option` |
| val | [`xmpRawBytes`](../sig/PDF.md#val-xmprawbytes) | `document -> Word8Vector.vector option` |

---

<sub>Generated by runedoc from lib/pdf/pdf.sml; do not edit.</sub>
