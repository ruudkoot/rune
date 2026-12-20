(* ISO 16684-1 XMP packet and RDF/XML graph bridge over `lib/pdf` and `lib/rdf`.

   Provides full `RdfGraph.graph` round-tripping for arbitrary custom XMP
   schemas alongside Dublin Core, Adobe PDF, XMP Basic, and PDF/A-4 (`pdfaid`)
   properties in PDF `/Metadata` streams.

   Area: Graphics *)
signature PDF_XMP =
sig
  (* Alias for `Pdf.xmp_info` document XMP metadata properties. *)
  type xmp_info = Pdf.xmp_info

  (* Empty XMP metadata record with all optional fields `NONE` and empty lists.

     Example: `not (Option.isSome (#title emptyXmp)) andalso List.null (#authors emptyXmp)` *)
  val emptyXmp : xmp_info

  (* `buildXmpPacket xmp` serializes `xmp` into an ISO 16684-1 UTF-8 XMP packet wrapped in `<?xpacket ...?>`.

     Example: `#title (parseXmpPacket (buildXmpPacket {title = SOME "Rune PDF", authors = ["Alice"], subject = NONE, keywords = ["pdf"], creatorTool = NONE, producer = NONE, createDate = NONE, modifyDate = NONE, pdfaPart = SOME (4, "")})) = SOME "Rune PDF"` *)
  val buildXmpPacket : xmp_info -> Word8Vector.vector

  (* `parseXmpPacket bytes` parses an ISO 16684-1 XMP packet into an `xmp_info` record via `Pdf.parseXmpPacket`.

     Raises: `PdfCos.PdfError` with `PdfCos.SyntaxError` on malformed XML. *)
  val parseXmpPacket : Word8Vector.vector -> xmp_info

  (* `parseXmpRdfGraph bytes` parses an ISO 16684-1 XMP packet into a full `RdfGraph.graph` supporting arbitrary custom XMP schemas.

     Raises: `PdfCos.PdfError` with `PdfCos.SyntaxError` on malformed XML or RDF/XML.

     Example: `RdfGraph.size (parseXmpRdfGraph (buildXmpPacket {title = SOME "Doc", authors = [], subject = NONE, keywords = [], creatorTool = NONE, producer = NONE, createDate = NONE, modifyDate = NONE, pdfaPart = NONE})) >= 1` *)
  val parseXmpRdfGraph : Word8Vector.vector -> RdfGraph.graph

  (* `buildXmpRdfPacket g` serializes an `RdfGraph.graph` into an ISO 16684-1 UTF-8 XMP packet wrapped in `<?xpacket ...?>`.

     Raises: `PdfCos.PdfError` with `PdfCos.SyntaxError` if XML serialization fails.

     Example: `RdfGraph.size (parseXmpRdfGraph (buildXmpRdfPacket RdfGraph.empty)) >= 0` *)
  val buildXmpRdfPacket : RdfGraph.graph -> Word8Vector.vector

  (* `xmpRdfGraph doc` reads and parses the catalog `/Metadata` XMP stream of `doc` as an `RdfGraph.graph`, or returns `NONE` if absent.

     Raises: `PdfCos.PdfError` with `PdfCos.SyntaxError` on malformed XML or RDF/XML. *)
  val xmpRdfGraph : Pdf.document -> RdfGraph.graph option

  (* `withXmpRdfGraph g doc` attaches an uncompressed UTF-8 XMP `/Metadata` stream serialized from `RdfGraph.graph` `g` to `doc`.

     Example: `Option.isSome (xmpRdfGraph (withXmpRdfGraph RdfGraph.empty (Pdf.empty ())))` *)
  val withXmpRdfGraph : RdfGraph.graph -> Pdf.document -> Pdf.document
end
