(* High-level PDF 1.7 and PDF 2.0 (ISO 32000-2:2020) document reader, author,
   XMP/OutputIntent/Outline/StructTree builder, and text extractor.

   Parses PDF 1.0-2.0 files (classic `xref`, `/XRef` streams, `/ObjStm`
   compressed objects, `/Prev` revision chains, and inherited `/Pages` trees)
   under security limits, authors PDF 1.7 and PDF 2.0 documents with subsetted
   OpenType fonts, color-managed images, XMP `/Metadata`, PDF/A-4
   `/OutputIntents`, `/Outlines` bookmarks, Tagged PDF `/StructTreeRoot`, and
   exact-prefix incremental updates, and extracts Unicode page text.

   Area: Graphics *)
signature PDF =
sig
  (* ---- Types ---- *)

  (* Target PDF specification version for serialization and inspection. *)
  datatype version =
      Pdf1_7 (* PDF 1.7 (`%PDF-1.7`, ISO 32000-1). *)
    | Pdf2_0 (* PDF 2.0 (`%PDF-2.0`, ISO 32000-2:2020). *)

  (* Cross-reference table format used when writing a full PDF file. *)
  datatype xref_mode =
      ClassicXref (* Classic ASCII `xref` table and `trailer` dictionary. *)
    | XrefStream of {useObjectStreams : bool} (* PDF 1.5/2.0 `/Type /XRef` stream with optional `/ObjStm` object compression. *)

  (* Document-level XMP (ISO 16684-1) metadata properties carried in `/Metadata`. *)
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

  (* Hierarchical document bookmark entry for `/Outlines` (ISO 32000-2 section 12.3.3). *)
  datatype outline_item =
      OutlineItem of {
        title : string,
        targetPage : int,
        targetY : real option,
        openByDefault : bool,
        children : outline_item list
      } (* A bookmark node linking to 0-based `targetPage` with optional vertical position and child bookmarks. *)

  (* Color-managed PDF `/OutputIntent` entry (ISO 32000-2 section 14.11.5 / ISO 19005-4). *)
  type output_intent = {
    subtype : string,
    outputConditionIdentifier : string,
    info : string,
    registryName : string option,
    destOutputProfile : Icc.profile
  }

  (* Logical structure element node for Tagged PDF `/StructTreeRoot` (ISO 32000-2 section 14.7). *)
  datatype struct_elem =
      StructElem of {
        role : string,
        lang : string option,
        altText : string option,
        pageIndex : int option,
        mcid : int option,
        children : struct_elem list
      } (* A Tagged PDF structure node with role name, optional language/alt-text, page/MCID link, and children. *)

  (* Pre-allocation resource bounds enforced by `parse` and `parseWithLimits`. *)
  type limits = {
    maxObjects : int,
    maxPages : int,
    maxStreamBytes : int,
    maxFilterDepth : int,
    maxRefDepth : int
  }

  (* Serialization options controlling version, cross-reference format, stream compression, and deterministic `/ID`. *)
  type write_options = {
    version : version,
    xref : xref_mode,
    compressStreams : bool,
    deterministicId : bool
  }

  (* An immutable high-level PDF document backed by a COS indirect object store. *)
  type document

  (* ---- Default configuration values ---- *)

  (* Default resource limits: 200000 objects, 10000 pages, 64 MiB streams, filter depth 8, ref depth 64.

     Example: `#maxPages defaultLimits = 10000 andalso #maxFilterDepth defaultLimits = 8` *)
  val defaultLimits : limits

  (* Default write options: `Pdf2_0`, `XrefStream {useObjectStreams = false}`, `compressStreams = true`, `deterministicId = true`.

     Example: `#version defaultWriteOptions = Pdf2_0 andalso #compressStreams defaultWriteOptions andalso #deterministicId defaultWriteOptions` *)
  val defaultWriteOptions : write_options

  (* Empty XMP metadata record with all optional fields `NONE` and empty lists.

     Example: `not (Option.isSome (#title emptyXmp)) andalso List.null (#authors emptyXmp)` *)
  val emptyXmp : xmp_info

  (* ---- Document construction, parsing, and serialization ---- *)

  (* `empty ()` creates a new empty PDF 2.0 document with a valid `/Catalog` and zero pages.

     Example: `pageCount (empty ()) = 0 andalso version (empty ()) = Pdf2_0` *)
  val empty : unit -> document

  (* `emptyWith ver` creates a new empty document targeting PDF specification version `ver`.

     Example: `pageCount (emptyWith Pdf1_7) = 0 andalso version (emptyWith Pdf1_7) = Pdf1_7` *)
  val emptyWith : version -> document

  (* `parse bytes` parses a PDF 1.0-2.0 file from `bytes` under `defaultLimits`.

     Raises: `PdfCos.PdfError` on malformed headers, cross-references, cycles,
     `/Encrypt` encryption, or exceeded limits. *)
  val parse : Word8Vector.vector -> document

  (* `parseWithLimits lim bytes` parses a PDF 1.0-2.0 file from `bytes` under explicit resource bounds `lim`.

     Raises: `PdfCos.PdfError` on invalid syntax, encryption, cycles, or any violation of `lim`. *)
  val parseWithLimits : limits -> Word8Vector.vector -> document

  (* `openFile path` reads and parses a PDF document from `path` under `defaultLimits`.

     Raises: `PdfCos.PdfError` on I/O error, malformed PDF syntax, encryption, or limit violations. *)
  val openFile : string -> document

  (* `openFileWithLimits lim path` reads and parses a PDF document from `path` under explicit resource bounds `lim`.

     Raises: `PdfCos.PdfError` on I/O error, malformed PDF syntax, encryption, or limit violations. *)
  val openFileWithLimits : limits -> string -> document

  (* `write doc` serializes `doc` as a PDF 2.0 byte vector using `defaultWriteOptions`.

     Example: `let val (d, _) = addBlankPage (empty (), PdfPage.a4) val d2 = parse (write d) in pageCount d2 = 1 end` *)
  val write : document -> Word8Vector.vector

  (* `writeWith opts doc` serializes `doc` according to `opts`. *)
  val writeWith : write_options -> document -> Word8Vector.vector

  (* `writeFile (path, doc)` writes serialized `doc` bytes to `path`.

     Raises: `PdfCos.PdfError` if writing fails. *)
  val writeFile : string * document -> unit

  (* `writeAtomic (path, doc)` crash-atomically replaces `path` with serialized `doc` bytes via `FileIo.writeBytesAtomic`.

     Raises: `PdfCos.PdfError` if atomic replacement fails. *)
  val writeAtomic : string * document -> unit

  (* `toPretty doc` renders a concise `lib/pretty` summary of `doc` (version, page count, object count).

     Example: `String.isSubstring "PDF 2.0" (Pretty.render 80 (toPretty (empty ())))` *)
  val toPretty : document -> unit Pretty.doc

  (* `writeIncremental {original, modified}` appends an incremental update to `original` preserving its exact byte prefix.

     Emits only objects added, modified, or removed in `modified` followed by an
     incremental cross-reference section linked via `/Prev`. *)
  val writeIncremental : {original : Word8Vector.vector, modified : document} -> Word8Vector.vector

  (* ---- Document inspection and authoring ---- *)

  (* `version doc` returns the PDF specification version of `doc`. *)
  val version : document -> version

  (* `store doc` returns the finalized COS indirect object store of `doc`. *)
  val store : document -> PdfCos.store

  (* `withStore st doc` replaces the COS object store of `doc` with `st` and refreshes its page view. *)
  val withStore : PdfCos.store -> document -> document

  (* `catalogRef doc` returns the indirect COS object reference of the document `/Catalog`. *)
  val catalogRef : document -> PdfCos.obj_ref

  (* `pageCount doc` returns the number of pages in `doc`. *)
  val pageCount : document -> int

  (* `pages doc` returns all pages of `doc` in document order. *)
  val pages : document -> PdfPage.page vector

  (* `getPage (doc, idx)` returns the 0-based page at `idx` in `doc`.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` if `idx` is out of bounds. *)
  val getPage : document * int -> PdfPage.page

  (* `addBlankPage (doc, box)` appends a blank page with `/MediaBox` `box`, returning the updated document and new 0-based page index. *)
  val addBlankPage : document * PdfPage.box -> document * int

  (* `addFont (doc, name, fh)` registers font handle `fh` on `doc` under a unique resource name based on `name`.

     Returns the updated document and the assigned resource name for use in `PdfContent.SetFont`. *)
  val addFont : document * string * PdfFont.font_handle -> document * string

  (* `addImage (doc, name, img)` embeds `img` on `doc` under a unique XObject resource name based on `name`.

     Returns the updated document and the assigned resource name for use in `PdfContent.PaintXObject`. *)
  val addImage : document * string * Image.t -> document * string

  (* `addJpeg (doc, name, jpegBytes)` embeds raw JPEG bytes on `doc` under a unique XObject resource name based on `name`. *)
  val addJpeg : document * string * Word8Vector.vector -> document * string

  (* `addTiffG4 (doc, name, tiffBytes)` embeds a TIFF image (using zero-recompression CCITT Group 4 when eligible) under a unique XObject resource name. *)
  val addTiffG4 : document * string * Word8Vector.vector -> document * string

  (* `updatePage (doc, idx, f)` applies `f` to page `idx` and synchronizes its modified geometry, content, or annotations into `doc`.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` if `idx` is out of bounds. *)
  val updatePage : document * int * (PdfPage.page -> PdfPage.page) -> document

  (* ---- Metadata, color intents, navigation, tagging, and text extraction ---- *)

  (* `xmpMetadata doc` reads and parses the catalog `/Metadata` XMP stream of `doc`, or returns `NONE` if absent. *)
  val xmpMetadata : document -> xmp_info option

  (* `withXmpMetadata xmp doc` attaches an uncompressed UTF-8 XMP `/Metadata` stream built from `xmp` to `doc`. *)
  val withXmpMetadata : xmp_info -> document -> document

  (* `withOutputIntents intents doc` attaches `/OutputIntents` with embedded ICC profiles to the catalog of `doc`. *)
  val withOutputIntents : output_intent list -> document -> document

  (* `withOutlines items doc` builds a doubly-linked `/Outlines` bookmark tree on the catalog of `doc`.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` if any bookmark targets an out-of-range page index. *)
  val withOutlines : outline_item list -> document -> document

  (* `withStructTree rootElem doc` builds a Tagged PDF `/StructTreeRoot`, `/ParentTree`, and `/MarkInfo` on `doc`.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` if any structure element references an out-of-range page index. *)
  val withStructTree : struct_elem -> document -> document

  (* `extractPageText (doc, idx)` extracts decoded Unicode text from page `idx` and any painted Form XObjects.

     Decodes text operators using each font's `/ToUnicode` CMap or `/Encoding`
     (including `/Differences`), inserting spaces on large negative `TJ` kerning
     adjustments and newlines on vertical line moves.

     Raises: `PdfCos.PdfError` with `PdfCos.MissingObject` if `idx` is out of bounds. *)
  val extractPageText : document * int -> string

  (* `buildXmpPacket xmp` serializes `xmp` into an ISO 16684-1 UTF-8 XMP packet wrapped in `<?xpacket ...?>`.

     Example: `#title (parseXmpPacket (buildXmpPacket {title = SOME "Rune PDF", authors = ["Alice"], subject = NONE, keywords = ["pdf"], creatorTool = NONE, producer = NONE, createDate = NONE, modifyDate = NONE, pdfaPart = SOME (4, "")})) = SOME "Rune PDF"` *)
  val buildXmpPacket : xmp_info -> Word8Vector.vector

  (* `parseXmpPacket bytes` parses an ISO 16684-1 XMP packet into an `xmp_info` record via `lib/xml`.

     Raises: `PdfCos.PdfError` with `PdfCos.SyntaxError` on malformed XML. *)
  val parseXmpPacket : Word8Vector.vector -> xmp_info

  (* `wrapXmpPacket rdfRoot` wraps an `<rdf:RDF>` element in `<x:xmpmeta>` and ISO 16684-1 `<?xpacket ...?>` markers.

     Raises: `PdfCos.PdfError` with `PdfCos.SyntaxError` if XML serialization fails.

     Example: `let val r = XmlBuild.ns {prefix = SOME "rdf", uri = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"} in String.isSubstring "xpacket" (Byte.bytesToString (wrapXmpPacket (#el r "RDF" [#decl r] []))) end` *)
  val wrapXmpPacket : Xml.element -> Word8Vector.vector

  (* `xmpRawBytes doc` decodes the raw catalog `/Metadata` XMP packet bytes from `doc`, or returns `NONE` if absent. *)
  val xmpRawBytes : document -> Word8Vector.vector option

  (* `attachXmpBytes xmpBytes doc` attaches uncompressed UTF-8 XML bytes `xmpBytes` as `doc`'s catalog `/Metadata` stream. *)
  val attachXmpBytes : Word8Vector.vector -> document -> document
end
