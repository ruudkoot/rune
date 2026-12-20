# signature PDF

[PDF 1.7 and PDF 2.0](../README.md) &rsaquo; Graphics &rsaquo; **PDF**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 48 of 48 entries documented |
| Tests | not listed |
| Source | [lib/pdf/pdf\_sig.sml](../../../../lib/pdf/pdf_sig.sml) |

## Synopsis

```sml
signature PDF
structure Pdf : PDF
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Pdf`](../str/Pdf.md) |  | [lib/pdf/pdf.sml](../../../../lib/pdf/pdf.sml) |

High-level PDF 1.7 and PDF 2.0 (ISO 32000-2:2020) document reader, author,
XMP/OutputIntent/Outline/StructTree builder, and text extractor.

Parses PDF 1.0-2.0 files (classic `xref`, `/XRef` streams, `/ObjStm`
compressed objects, `/Prev` revision chains, and inherited `/Pages` trees)
under security limits, authors PDF 1.7 and PDF 2.0 documents with subsetted
OpenType fonts, color-managed images, XMP `/Metadata`, PDF/A-4
`/OutputIntents`, `/Outlines` bookmarks, Tagged PDF `/StructTreeRoot`, and
exact-prefix incremental updates, and extracts Unicode page text.

## Contents

[Types](#types) &middot;
[Default configuration values](#default-configuration-values) &middot;
[Document construction, parsing, and serialization](#document-construction-parsing-and-serialization) &middot;
[Document inspection and authoring](#document-inspection-and-authoring) &middot;
[Metadata, color intents, navigation, tagging, and text extraction](#metadata-color-intents-navigation-tagging-and-text-extraction)

## Interface

<pre>
signature PDF =
sig
  datatype <a href="#type-version">version</a> =
      <a href="#con-pdf1_7">Pdf1_7</a>
    | <a href="#con-pdf2_0">Pdf2_0</a>
  datatype <a href="#type-xref_mode">xref_mode</a> =
      <a href="#con-classicxref">ClassicXref</a>
    | <a href="#con-xrefstream">XrefStream</a> of {<a href="#fld-xrefstream.useobjectstreams">useObjectStreams</a> : bool}
  type <a href="#type-xmp_info">xmp_info</a> = {
    <a href="#fld-xmp_info.title">title</a> : string option,
    <a href="#fld-xmp_info.authors">authors</a> : string list,
    <a href="#fld-xmp_info.subject">subject</a> : string option,
    <a href="#fld-xmp_info.keywords">keywords</a> : string list,
    <a href="#fld-xmp_info.creatortool">creatorTool</a> : string option,
    <a href="#fld-xmp_info.producer">producer</a> : string option,
    <a href="#fld-xmp_info.createdate">createDate</a> : string option,
    <a href="#fld-xmp_info.modifydate">modifyDate</a> : string option,
    <a href="#fld-xmp_info.pdfapart">pdfaPart</a> : (int * string) option
  }
  datatype <a href="#type-outline_item">outline_item</a> =
      <a href="#con-outlineitem">OutlineItem</a> of {
        <a href="#fld-outlineitem.title">title</a> : string,
        <a href="#fld-outlineitem.targetpage">targetPage</a> : int,
        <a href="#fld-outlineitem.targety">targetY</a> : real option,
        <a href="#fld-outlineitem.openbydefault">openByDefault</a> : bool,
        <a href="#fld-outlineitem.children">children</a> : outline_item list
      }
  type <a href="#type-output_intent">output_intent</a> = {
    <a href="#fld-output_intent.subtype">subtype</a> : string,
    <a href="#fld-output_intent.outputconditionidentifier">outputConditionIdentifier</a> : string,
    <a href="#fld-output_intent.info">info</a> : string,
    <a href="#fld-output_intent.registryname">registryName</a> : string option,
    <a href="#fld-output_intent.destoutputprofile">destOutputProfile</a> : Icc.profile
  }
  datatype <a href="#type-struct_elem">struct_elem</a> =
      <a href="#con-structelem">StructElem</a> of {
        <a href="#fld-structelem.role">role</a> : string,
        <a href="#fld-structelem.lang">lang</a> : string option,
        <a href="#fld-structelem.alttext">altText</a> : string option,
        <a href="#fld-structelem.pageindex">pageIndex</a> : int option,
        <a href="#fld-structelem.mcid">mcid</a> : int option,
        <a href="#fld-structelem.children">children</a> : struct_elem list
      }
  type <a href="#type-limits">limits</a> = {
    <a href="#fld-limits.maxobjects">maxObjects</a> : int,
    <a href="#fld-limits.maxpages">maxPages</a> : int,
    <a href="#fld-limits.maxstreambytes">maxStreamBytes</a> : int,
    <a href="#fld-limits.maxfilterdepth">maxFilterDepth</a> : int,
    <a href="#fld-limits.maxrefdepth">maxRefDepth</a> : int
  }
  type <a href="#type-write_options">write_options</a> = {
    <a href="#fld-write_options.version">version</a> : version,
    <a href="#fld-write_options.xref">xref</a> : xref_mode,
    <a href="#fld-write_options.compressstreams">compressStreams</a> : bool,
    <a href="#fld-write_options.deterministicid">deterministicId</a> : bool
  }
  type <a href="#type-document">document</a>
  val <a href="#val-defaultlimits">defaultLimits</a> : limits
  val <a href="#val-defaultwriteoptions">defaultWriteOptions</a> : write_options
  val <a href="#val-emptyxmp">emptyXmp</a> : xmp_info
  val <a href="#val-empty">empty</a> : unit -&gt; document
  val <a href="#val-emptywith">emptyWith</a> : version -&gt; document
  val <a href="#val-parse">parse</a> : Word8Vector.vector -&gt; document
  val <a href="#val-parsewithlimits">parseWithLimits</a> : limits -&gt; Word8Vector.vector -&gt; document
  val <a href="#val-openfile">openFile</a> : string -&gt; document
  val <a href="#val-openfilewithlimits">openFileWithLimits</a> : limits -&gt; string -&gt; document
  val <a href="#val-write">write</a> : document -&gt; Word8Vector.vector
  val <a href="#val-writewith">writeWith</a> : write_options -&gt; document -&gt; Word8Vector.vector
  val <a href="#val-writefile">writeFile</a> : string * document -&gt; unit
  val <a href="#val-writeatomic">writeAtomic</a> : string * document -&gt; unit
  val <a href="#val-topretty">toPretty</a> : document -&gt; unit Pretty.doc
  val <a href="#val-writeincremental">writeIncremental</a> : {<a href="#fld-writeincremental.original">original</a> : Word8Vector.vector, <a href="#fld-writeincremental.modified">modified</a> : document} -&gt; Word8Vector.vector
  val <a href="#val-version">version</a> : document -&gt; version
  val <a href="#val-store">store</a> : document -&gt; PdfCos.store
  val <a href="#val-withstore">withStore</a> : PdfCos.store -&gt; document -&gt; document
  val <a href="#val-catalogref">catalogRef</a> : document -&gt; PdfCos.obj_ref
  val <a href="#val-pagecount">pageCount</a> : document -&gt; int
  val <a href="#val-pages">pages</a> : document -&gt; PdfPage.page vector
  val <a href="#val-getpage">getPage</a> : document * int -&gt; PdfPage.page
  val <a href="#val-addblankpage">addBlankPage</a> : document * PdfPage.box -&gt; document * int
  val <a href="#val-addfont">addFont</a> : document * string * PdfFont.font_handle -&gt; document * string
  val <a href="#val-addimage">addImage</a> : document * string * Image.t -&gt; document * string
  val <a href="#val-addjpeg">addJpeg</a> : document * string * Word8Vector.vector -&gt; document * string
  val <a href="#val-addtiffg4">addTiffG4</a> : document * string * Word8Vector.vector -&gt; document * string
  val <a href="#val-updatepage">updatePage</a> : document * int * (PdfPage.page -&gt; PdfPage.page) -&gt; document
  val <a href="#val-xmpmetadata">xmpMetadata</a> : document -&gt; xmp_info option
  val <a href="#val-withxmpmetadata">withXmpMetadata</a> : xmp_info -&gt; document -&gt; document
  val <a href="#val-withoutputintents">withOutputIntents</a> : output_intent list -&gt; document -&gt; document
  val <a href="#val-withoutlines">withOutlines</a> : outline_item list -&gt; document -&gt; document
  val <a href="#val-withstructtree">withStructTree</a> : struct_elem -&gt; document -&gt; document
  val <a href="#val-extractpagetext">extractPageText</a> : document * int -&gt; string
  val <a href="#val-buildxmppacket">buildXmpPacket</a> : xmp_info -&gt; Word8Vector.vector
  val <a href="#val-parsexmppacket">parseXmpPacket</a> : Word8Vector.vector -&gt; xmp_info
  val <a href="#val-wrapxmppacket">wrapXmpPacket</a> : Xml.element -&gt; Word8Vector.vector
  val <a href="#val-xmprawbytes">xmpRawBytes</a> : document -&gt; Word8Vector.vector option
  val <a href="#val-attachxmpbytes">attachXmpBytes</a> : Word8Vector.vector -&gt; document -&gt; document
end
</pre>

## Types

### <a name="type-version"></a>`version`

```sml
datatype version =
    Pdf1_7
  | Pdf2_0
```

Target PDF specification version for serialization and inspection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-pdf1_7"></a>`Pdf1_7` |  | PDF 1.7 (`%PDF-1.7`, ISO 32000-1). |
| <a name="con-pdf2_0"></a>`Pdf2_0` |  | PDF 2.0 (`%PDF-2.0`, ISO 32000-2:2020). |

### <a name="type-xref_mode"></a>`xref_mode`

```sml
datatype xref_mode =
    ClassicXref
  | XrefStream of {useObjectStreams : bool}
```

Cross-reference table format used when writing a full PDF file.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-classicxref"></a>`ClassicXref` |  | Classic ASCII `xref` table and `trailer` dictionary. |
| <a name="con-xrefstream"></a>`XrefStream` | `{useObjectStreams : bool}` | PDF 1.5/2.0 `/Type /XRef` stream with optional `/ObjStm` object compression. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-xrefstream.useobjectstreams"></a>`useObjectStreams` | `bool` |  |

### <a name="type-xmp_info"></a>`xmp_info`

```sml
type xmp_info = {
  title : string option,
  authors : string list,
  subject : string option,
  keywords : string list,
  creatorTool : string option,
  producer : string option,
  createDate : string option,
  modifyDate : string option,
  pdfaPart : (int * string) option
}
```

Document-level XMP (ISO 16684-1) metadata properties carried in `/Metadata`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xmp_info.title"></a>`title` | `string option` |  |
| <a name="fld-xmp_info.authors"></a>`authors` | `string list` |  |
| <a name="fld-xmp_info.subject"></a>`subject` | `string option` |  |
| <a name="fld-xmp_info.keywords"></a>`keywords` | `string list` |  |
| <a name="fld-xmp_info.creatortool"></a>`creatorTool` | `string option` |  |
| <a name="fld-xmp_info.producer"></a>`producer` | `string option` |  |
| <a name="fld-xmp_info.createdate"></a>`createDate` | `string option` |  |
| <a name="fld-xmp_info.modifydate"></a>`modifyDate` | `string option` |  |
| <a name="fld-xmp_info.pdfapart"></a>`pdfaPart` | `(int * string) option` |  |

### <a name="type-outline_item"></a>`outline_item`

```sml
datatype outline_item =
    OutlineItem of {
      title : string,
      targetPage : int,
      targetY : real option,
      openByDefault : bool,
      children : outline_item list
    }
```

Hierarchical document bookmark entry for `/Outlines` (ISO 32000-2 section 12.3.3).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-outlineitem"></a>`OutlineItem` | `{ title : string, targetPage : int, targetY : real option, openByDefault : bool, children : outline_item list }` | A bookmark node linking to 0-based `targetPage` with optional vertical position and child bookmarks. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-outlineitem.title"></a>`title` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-outlineitem.targetpage"></a>`targetPage` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-outlineitem.targety"></a>`targetY` | `real option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-outlineitem.openbydefault"></a>`openByDefault` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-outlineitem.children"></a>`children` | `outline_item list` |  |

### <a name="type-output_intent"></a>`output_intent`

```sml
type output_intent = {
  subtype : string,
  outputConditionIdentifier : string,
  info : string,
  registryName : string option,
  destOutputProfile : Icc.profile
}
```

Color-managed PDF `/OutputIntent` entry (ISO 32000-2 section 14.11.5 / ISO 19005-4).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-output_intent.subtype"></a>`subtype` | `string` |  |
| <a name="fld-output_intent.outputconditionidentifier"></a>`outputConditionIdentifier` | `string` |  |
| <a name="fld-output_intent.info"></a>`info` | `string` |  |
| <a name="fld-output_intent.registryname"></a>`registryName` | `string option` |  |
| <a name="fld-output_intent.destoutputprofile"></a>`destOutputProfile` | `Icc.profile` |  |

### <a name="type-struct_elem"></a>`struct_elem`

```sml
datatype struct_elem =
    StructElem of {
      role : string,
      lang : string option,
      altText : string option,
      pageIndex : int option,
      mcid : int option,
      children : struct_elem list
    }
```

Logical structure element node for Tagged PDF `/StructTreeRoot` (ISO 32000-2 section 14.7).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-structelem"></a>`StructElem` | `{ role : string, lang : string option, altText : string option, pageIndex : int option, mcid : int option, children : struct_elem list }` | A Tagged PDF structure node with role name, optional language/alt-text, page/MCID link, and children. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-structelem.role"></a>`role` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-structelem.lang"></a>`lang` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-structelem.alttext"></a>`altText` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-structelem.pageindex"></a>`pageIndex` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-structelem.mcid"></a>`mcid` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-structelem.children"></a>`children` | `struct_elem list` |  |

### <a name="type-limits"></a>`limits`

```sml
type limits = {
  maxObjects : int,
  maxPages : int,
  maxStreamBytes : int,
  maxFilterDepth : int,
  maxRefDepth : int
}
```

Pre-allocation resource bounds enforced by [`parse`](#val-parse) and [`parseWithLimits`](#val-parsewithlimits).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-limits.maxobjects"></a>`maxObjects` | `int` |  |
| <a name="fld-limits.maxpages"></a>`maxPages` | `int` |  |
| <a name="fld-limits.maxstreambytes"></a>`maxStreamBytes` | `int` |  |
| <a name="fld-limits.maxfilterdepth"></a>`maxFilterDepth` | `int` |  |
| <a name="fld-limits.maxrefdepth"></a>`maxRefDepth` | `int` |  |

### <a name="type-write_options"></a>`write_options`

```sml
type write_options = {
  version : version,
  xref : xref_mode,
  compressStreams : bool,
  deterministicId : bool
}
```

Serialization options controlling version, cross-reference format, stream compression, and deterministic `/ID`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-write_options.version"></a>`version` | `version` |  |
| <a name="fld-write_options.xref"></a>`xref` | `xref_mode` |  |
| <a name="fld-write_options.compressstreams"></a>`compressStreams` | `bool` |  |
| <a name="fld-write_options.deterministicid"></a>`deterministicId` | `bool` |  |

### <a name="type-document"></a>`document`

```sml
type document
```

An immutable high-level PDF document backed by a COS indirect object store.

## Default configuration values

### <a name="val-defaultlimits"></a>`defaultLimits`

```sml
val defaultLimits : limits
```

Default resource limits: 200000 objects, 10000 pages, 64 MiB streams, filter depth 8, ref depth 64.

**Example** `#maxPages defaultLimits = 10000 andalso #maxFilterDepth defaultLimits = 8`

### <a name="val-defaultwriteoptions"></a>`defaultWriteOptions`

```sml
val defaultWriteOptions : write_options
```

Default write options: [`Pdf2_0`](#con-pdf2_0), `XrefStream {useObjectStreams = false}`, `compressStreams = true`, `deterministicId = true`.

**Example** `#version defaultWriteOptions = Pdf2_0 andalso #compressStreams defaultWriteOptions andalso #deterministicId defaultWriteOptions`

### <a name="val-emptyxmp"></a>`emptyXmp`

```sml
val emptyXmp : xmp_info
```

Empty XMP metadata record with all optional fields `NONE` and empty lists.

**Example** `not (Option.isSome (#title emptyXmp)) andalso List.null (#authors emptyXmp)`

## Document construction, parsing, and serialization

### <a name="val-empty"></a>`empty`

```sml
val empty : unit -> document
```

`empty ()` creates a new empty PDF 2.0 document with a valid `/Catalog` and zero pages.

**Example** `pageCount (empty ()) = 0 andalso version (empty ()) = Pdf2_0`

### <a name="val-emptywith"></a>`emptyWith`

```sml
val emptyWith : version -> document
```

`emptyWith ver` creates a new empty document targeting PDF specification version `ver`.

**Example** `pageCount (emptyWith Pdf1_7) = 0 andalso version (emptyWith Pdf1_7) = Pdf1_7`

### <a name="val-parse"></a>`parse`

```sml
val parse : Word8Vector.vector -> document
```

`parse bytes` parses a PDF 1.0-2.0 file from `bytes` under [`defaultLimits`](#val-defaultlimits).

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) on malformed headers, cross-references, cycles,
`/Encrypt` encryption, or exceeded limits.

### <a name="val-parsewithlimits"></a>`parseWithLimits`

```sml
val parseWithLimits : limits -> Word8Vector.vector -> document
```

`parseWithLimits lim bytes` parses a PDF 1.0-2.0 file from `bytes` under explicit resource bounds `lim`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) on invalid syntax, encryption, cycles, or any violation of `lim`.

### <a name="val-openfile"></a>`openFile`

```sml
val openFile : string -> document
```

`openFile path` reads and parses a PDF document from `path` under [`defaultLimits`](#val-defaultlimits).

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) on I/O error, malformed PDF syntax, encryption, or limit violations.

### <a name="val-openfilewithlimits"></a>`openFileWithLimits`

```sml
val openFileWithLimits : limits -> string -> document
```

`openFileWithLimits lim path` reads and parses a PDF document from `path` under explicit resource bounds `lim`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) on I/O error, malformed PDF syntax, encryption, or limit violations.

### <a name="val-write"></a>`write`

```sml
val write : document -> Word8Vector.vector
```

`write doc` serializes `doc` as a PDF 2.0 byte vector using [`defaultWriteOptions`](#val-defaultwriteoptions).

**Example** `let val (d, _) = addBlankPage (empty (), PdfPage.a4) val d2 = parse (write d) in pageCount d2 = 1 end`

### <a name="val-writewith"></a>`writeWith`

```sml
val writeWith : write_options -> document -> Word8Vector.vector
```

`writeWith opts doc` serializes `doc` according to `opts`.

### <a name="val-writefile"></a>`writeFile`

```sml
val writeFile : string * document -> unit
```

`writeFile (path, doc)` writes serialized `doc` bytes to `path`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) if writing fails.

### <a name="val-writeatomic"></a>`writeAtomic`

```sml
val writeAtomic : string * document -> unit
```

`writeAtomic (path, doc)` crash-atomically replaces `path` with serialized `doc` bytes via [`FileIo.writeBytesAtomic`](../../io/sig/FILE_IO.md#val-writebytesatomic).

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) if atomic replacement fails.

### <a name="val-topretty"></a>`toPretty`

```sml
val toPretty : document -> unit Pretty.doc
```

`toPretty doc` renders a concise `lib/pretty` summary of `doc` (version, page count, object count).

**Example** `String.isSubstring "PDF 2.0" (Pretty.render 80 (toPretty (empty ())))`

### <a name="val-writeincremental"></a>`writeIncremental`

```sml
val writeIncremental : {original : Word8Vector.vector, modified : document} -> Word8Vector.vector
```

`writeIncremental {original, modified}` appends an incremental update to `original` preserving its exact byte prefix.

Emits only objects added, modified, or removed in `modified` followed by an
incremental cross-reference section linked via `/Prev`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-writeincremental.original"></a>`original` | `Word8Vector.vector` |  |
| <a name="fld-writeincremental.modified"></a>`modified` | `document` |  |

## Document inspection and authoring

### <a name="val-version"></a>`version`

```sml
val version : document -> version
```

`version doc` returns the PDF specification version of `doc`.

### <a name="val-store"></a>`store`

```sml
val store : document -> PdfCos.store
```

`store doc` returns the finalized COS indirect object store of `doc`.

### <a name="val-withstore"></a>`withStore`

```sml
val withStore : PdfCos.store -> document -> document
```

`withStore st doc` replaces the COS object store of `doc` with `st` and refreshes its page view.

### <a name="val-catalogref"></a>`catalogRef`

```sml
val catalogRef : document -> PdfCos.obj_ref
```

`catalogRef doc` returns the indirect COS object reference of the document `/Catalog`.

### <a name="val-pagecount"></a>`pageCount`

```sml
val pageCount : document -> int
```

`pageCount doc` returns the number of pages in `doc`.

### <a name="val-pages"></a>`pages`

```sml
val pages : document -> PdfPage.page vector
```

`pages doc` returns all pages of `doc` in document order.

### <a name="val-getpage"></a>`getPage`

```sml
val getPage : document * int -> PdfPage.page
```

`getPage (doc, idx)` returns the 0-based page at `idx` in `doc`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) if `idx` is out of bounds.

### <a name="val-addblankpage"></a>`addBlankPage`

```sml
val addBlankPage : document * PdfPage.box -> document * int
```

`addBlankPage (doc, box)` appends a blank page with `/MediaBox` `box`, returning the updated document and new 0-based page index.

### <a name="val-addfont"></a>`addFont`

```sml
val addFont : document * string * PdfFont.font_handle -> document * string
```

`addFont (doc, name, fh)` registers font handle `fh` on `doc` under a unique resource name based on `name`.

Returns the updated document and the assigned resource name for use in [`PdfContent.SetFont`](../sig/PDF_CONTENT.md#con-setfont).

### <a name="val-addimage"></a>`addImage`

```sml
val addImage : document * string * Image.t -> document * string
```

`addImage (doc, name, img)` embeds `img` on `doc` under a unique XObject resource name based on `name`.

Returns the updated document and the assigned resource name for use in [`PdfContent.PaintXObject`](../sig/PDF_CONTENT.md#con-paintxobject).

### <a name="val-addjpeg"></a>`addJpeg`

```sml
val addJpeg : document * string * Word8Vector.vector -> document * string
```

`addJpeg (doc, name, jpegBytes)` embeds raw JPEG bytes on `doc` under a unique XObject resource name based on `name`.

### <a name="val-addtiffg4"></a>`addTiffG4`

```sml
val addTiffG4 : document * string * Word8Vector.vector -> document * string
```

`addTiffG4 (doc, name, tiffBytes)` embeds a TIFF image (using zero-recompression CCITT Group 4 when eligible) under a unique XObject resource name.

### <a name="val-updatepage"></a>`updatePage`

```sml
val updatePage : document * int * (PdfPage.page -> PdfPage.page) -> document
```

`updatePage (doc, idx, f)` applies `f` to page `idx` and synchronizes its modified geometry, content, or annotations into `doc`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) if `idx` is out of bounds.

## Metadata, color intents, navigation, tagging, and text extraction

### <a name="val-xmpmetadata"></a>`xmpMetadata`

```sml
val xmpMetadata : document -> xmp_info option
```

`xmpMetadata doc` reads and parses the catalog `/Metadata` XMP stream of `doc`, or returns `NONE` if absent.

### <a name="val-withxmpmetadata"></a>`withXmpMetadata`

```sml
val withXmpMetadata : xmp_info -> document -> document
```

`withXmpMetadata xmp doc` attaches an uncompressed UTF-8 XMP `/Metadata` stream built from `xmp` to `doc`.

### <a name="val-withoutputintents"></a>`withOutputIntents`

```sml
val withOutputIntents : output_intent list -> document -> document
```

`withOutputIntents intents doc` attaches `/OutputIntents` with embedded ICC profiles to the catalog of `doc`.

### <a name="val-withoutlines"></a>`withOutlines`

```sml
val withOutlines : outline_item list -> document -> document
```

`withOutlines items doc` builds a doubly-linked `/Outlines` bookmark tree on the catalog of `doc`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) if any bookmark targets an out-of-range page index.

### <a name="val-withstructtree"></a>`withStructTree`

```sml
val withStructTree : struct_elem -> document -> document
```

`withStructTree rootElem doc` builds a Tagged PDF `/StructTreeRoot`, `/ParentTree`, and `/MarkInfo` on `doc`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) if any structure element references an out-of-range page index.

### <a name="val-extractpagetext"></a>`extractPageText`

```sml
val extractPageText : document * int -> string
```

`extractPageText (doc, idx)` extracts decoded Unicode text from page `idx` and any painted Form XObjects.

Decodes text operators using each font's `/ToUnicode` CMap or `/Encoding`
(including `/Differences`), inserting spaces on large negative `TJ` kerning
adjustments and newlines on vertical line moves.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.MissingObject`](../sig/PDF_COS.md#con-missingobject) if `idx` is out of bounds.

### <a name="val-buildxmppacket"></a>`buildXmpPacket`

```sml
val buildXmpPacket : xmp_info -> Word8Vector.vector
```

`buildXmpPacket xmp` serializes `xmp` into an ISO 16684-1 UTF-8 XMP packet wrapped in `<?xpacket ...?>`.

**Example** `#title (parseXmpPacket (buildXmpPacket {title = SOME "Rune PDF", authors = ["Alice"], subject = NONE, keywords = ["pdf"], creatorTool = NONE, producer = NONE, createDate = NONE, modifyDate = NONE, pdfaPart = SOME (4, "")})) = SOME "Rune PDF"`

### <a name="val-parsexmppacket"></a>`parseXmpPacket`

```sml
val parseXmpPacket : Word8Vector.vector -> xmp_info
```

`parseXmpPacket bytes` parses an ISO 16684-1 XMP packet into an [`xmp_info`](#type-xmp_info) record via `lib/xml`.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.SyntaxError`](../sig/PDF_COS.md#con-syntaxerror) on malformed XML.

### <a name="val-wrapxmppacket"></a>`wrapXmpPacket`

```sml
val wrapXmpPacket : Xml.element -> Word8Vector.vector
```

`wrapXmpPacket rdfRoot` wraps an `<rdf:RDF>` element in `<x:xmpmeta>` and ISO 16684-1 `<?xpacket ...?>` markers.

**Raises** [`PdfCos.PdfError`](../sig/PDF_COS.md#exn-pdferror) with [`PdfCos.SyntaxError`](../sig/PDF_COS.md#con-syntaxerror) if XML serialization fails.

**Example** `let val r = XmlBuild.ns {prefix = SOME "rdf", uri = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"} in String.isSubstring "xpacket" (Byte.bytesToString (wrapXmpPacket (#el r "RDF" [#decl r] []))) end`

### <a name="val-xmprawbytes"></a>`xmpRawBytes`

```sml
val xmpRawBytes : document -> Word8Vector.vector option
```

`xmpRawBytes doc` decodes the raw catalog `/Metadata` XMP packet bytes from `doc`, or returns `NONE` if absent.

### <a name="val-attachxmpbytes"></a>`attachXmpBytes`

```sml
val attachXmpBytes : Word8Vector.vector -> document -> document
```

`attachXmpBytes xmpBytes doc` attaches uncompressed UTF-8 XML bytes `xmpBytes` as `doc`'s catalog `/Metadata` stream.

---

<sub>Generated by runedoc from lib/pdf/pdf\_sig.sml; do not edit.</sub>
