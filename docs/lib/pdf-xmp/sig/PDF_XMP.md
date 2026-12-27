# signature PDF_XMP

[PDF XMP Metadata](../README.md) &rsaquo; Graphics &rsaquo; **PDF_XMP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/pdf/xmp/pdf\_xmp\_sig.sml](../../../../lib/pdf/xmp/pdf_xmp_sig.sml) |

## Synopsis

```sml
signature PDF_XMP
structure PdfXmp :> PDF_XMP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdfXmp`](../str/PdfXmp.md) | ISO 16684-1 XMP packet builder and RDF/XML graph bridge over lib/pdf and lib/rdf. | [lib/pdf/xmp/pdf\_xmp.sml](../../../../lib/pdf/xmp/pdf_xmp.sml) |

ISO 16684-1 XMP packet and RDF/XML graph bridge over `lib/pdf` and `lib/rdf`.

Provides full [`RdfGraph.graph`](../../rdf/sig/RDF_GRAPH.md#type-graph) round-tripping for arbitrary custom XMP
schemas alongside Dublin Core, Adobe PDF, XMP Basic, and PDF/A-4 (`pdfaid`)
properties in PDF `/Metadata` streams.

## Interface

<pre>
signature PDF_XMP =
sig
  type <a href="#type-xmp_info">xmp_info</a> = Pdf.xmp_info
  val <a href="#val-emptyxmp">emptyXmp</a> : xmp_info
  val <a href="#val-buildxmppacket">buildXmpPacket</a> : xmp_info -&gt; Word8Vector.vector
  val <a href="#val-parsexmppacket">parseXmpPacket</a> : Word8Vector.vector -&gt; xmp_info
  val <a href="#val-parsexmprdfgraph">parseXmpRdfGraph</a> : Word8Vector.vector -&gt; RdfGraph.graph
  val <a href="#val-buildxmprdfpacket">buildXmpRdfPacket</a> : RdfGraph.graph -&gt; Word8Vector.vector
  val <a href="#val-xmprdfgraph">xmpRdfGraph</a> : Pdf.document -&gt; RdfGraph.graph option
  val <a href="#val-withxmprdfgraph">withXmpRdfGraph</a> : RdfGraph.graph -&gt; Pdf.document -&gt; Pdf.document
end
</pre>

### <a name="type-xmp_info"></a>`xmp_info`

```sml
type xmp_info = Pdf.xmp_info
```

Alias for [`Pdf.xmp_info`](../../pdf/sig/PDF.md#type-xmp_info) document XMP metadata properties.

### <a name="val-emptyxmp"></a>`emptyXmp`

```sml
val emptyXmp : xmp_info
```

Empty XMP metadata record with all optional fields `NONE` and empty lists.

**Example** `not (Option.isSome (#title emptyXmp)) andalso List.null (#authors emptyXmp)`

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

`parseXmpPacket bytes` parses an ISO 16684-1 XMP packet into an [`xmp_info`](#type-xmp_info) record via [`Pdf.parseXmpPacket`](../../pdf/sig/PDF.md#val-parsexmppacket).

**Raises** [`PdfCos.PdfError`](../../pdf/sig/PDF_COS.md#exn-pdferror) with [`PdfCos.SyntaxError`](../../pdf/sig/PDF_COS.md#con-syntaxerror) on malformed XML.

### <a name="val-parsexmprdfgraph"></a>`parseXmpRdfGraph`

```sml
val parseXmpRdfGraph : Word8Vector.vector -> RdfGraph.graph
```

`parseXmpRdfGraph bytes` parses an ISO 16684-1 XMP packet into a full [`RdfGraph.graph`](../../rdf/sig/RDF_GRAPH.md#type-graph) supporting arbitrary custom XMP schemas.

**Raises** [`PdfCos.PdfError`](../../pdf/sig/PDF_COS.md#exn-pdferror) with [`PdfCos.SyntaxError`](../../pdf/sig/PDF_COS.md#con-syntaxerror) on malformed XML or RDF/XML.

**Example** `RdfGraph.size (parseXmpRdfGraph (buildXmpPacket {title = SOME "Doc", authors = [], subject = NONE, keywords = [], creatorTool = NONE, producer = NONE, createDate = NONE, modifyDate = NONE, pdfaPart = NONE})) >= 1`

### <a name="val-buildxmprdfpacket"></a>`buildXmpRdfPacket`

```sml
val buildXmpRdfPacket : RdfGraph.graph -> Word8Vector.vector
```

`buildXmpRdfPacket g` serializes an [`RdfGraph.graph`](../../rdf/sig/RDF_GRAPH.md#type-graph) into an ISO 16684-1 UTF-8 XMP packet wrapped in `<?xpacket ...?>`.

**Raises** [`PdfCos.PdfError`](../../pdf/sig/PDF_COS.md#exn-pdferror) with [`PdfCos.SyntaxError`](../../pdf/sig/PDF_COS.md#con-syntaxerror) if XML serialization fails.

**Example** `RdfGraph.size (parseXmpRdfGraph (buildXmpRdfPacket RdfGraph.empty)) >= 0`

### <a name="val-xmprdfgraph"></a>`xmpRdfGraph`

```sml
val xmpRdfGraph : Pdf.document -> RdfGraph.graph option
```

`xmpRdfGraph doc` reads and parses the catalog `/Metadata` XMP stream of `doc` as an [`RdfGraph.graph`](../../rdf/sig/RDF_GRAPH.md#type-graph), or returns `NONE` if absent.

**Raises** [`PdfCos.PdfError`](../../pdf/sig/PDF_COS.md#exn-pdferror) with [`PdfCos.SyntaxError`](../../pdf/sig/PDF_COS.md#con-syntaxerror) on malformed XML or RDF/XML.

### <a name="val-withxmprdfgraph"></a>`withXmpRdfGraph`

```sml
val withXmpRdfGraph : RdfGraph.graph -> Pdf.document -> Pdf.document
```

`withXmpRdfGraph g doc` attaches an uncompressed UTF-8 XMP `/Metadata` stream serialized from [`RdfGraph.graph`](../../rdf/sig/RDF_GRAPH.md#type-graph) `g` to `doc`.

**Example** `Option.isSome (xmpRdfGraph (withXmpRdfGraph RdfGraph.empty (Pdf.empty ())))`

---

<sub>Generated by runedoc from lib/pdf/xmp/pdf\_xmp\_sig.sml; do not edit.</sub>
