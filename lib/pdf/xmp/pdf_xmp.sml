(* ISO 16684-1 XMP packet builder and RDF/XML graph bridge over lib/pdf and lib/rdf.

   Implements: PDF_XMP *)
structure PdfXmp :> PDF_XMP =
struct
  type xmp_info = Pdf.xmp_info

  val emptyXmp : xmp_info = Pdf.emptyXmp

  val nsRdf    = RdfVocab.nsRdf
  val nsDc     = RdfVocab.nsDc
  val nsPdf    = RdfVocab.nsPdf
  val nsXmp    = RdfVocab.nsXmp
  val nsPdfaid = RdfVocab.nsPdfaid

  val xmpBaseIri = "urn:xmp:document"

  fun failSyntax (msg : string) =
    raise PdfCos.PdfError {code = PdfCos.SyntaxError, offset = NONE, message = msg}

  val buildXmpPacket = Pdf.buildXmpPacket
  val parseXmpPacket = Pdf.parseXmpPacket

  fun buildXmpRdfPacket (g : RdfGraph.graph) : Word8Vector.vector =
    let
      val rdfDoc = RdfXml.toXml {
        baseIri = NONE,
        prefixes = [
          ("dc", nsDc), ("pdf", nsPdf), ("xmp", nsXmp), ("pdfaid", nsPdfaid)
        ] @ RdfVocab.standardPrefixes
      } g
    in
      Pdf.wrapXmpPacket (#root rdfDoc)
    end

  fun parseXmpRdfGraph (bytes : Word8Vector.vector) : RdfGraph.graph =
    let
      val xmlDoc =
        Xml.parseBytes XmlConfig.default bytes
        handle XmlPos.XmlError {message, ...} =>
          failSyntax ("XMP XML parse failed: " ^ message)
      fun findRdfRoot (el : Xml.element) : Xml.element option =
        if #uri (#name el) = SOME nsRdf andalso #localName (#name el) = "RDF" then SOME el
        else
          let
            fun lp [] = NONE
              | lp (c :: cs) = case findRdfRoot c of SOME r => SOME r | NONE => lp cs
          in lp (Xml.childElements el) end
      val rdfRoot =
        case findRdfRoot (#root xmlDoc) of
          SOME r => r
        | NONE => #root xmlDoc
      val rdfDoc : Xml.document = {
        version = #version xmlDoc, encoding = #encoding xmlDoc, standalone = #standalone xmlDoc,
        baseUri = SOME xmpBaseIri, prolog = [], doctype = NONE, root = rdfRoot, epilog = []
      }
    in
      RdfXml.parseXml {baseIri = SOME xmpBaseIri, profile = RdfTerm.Rdf1_2, limits = RdfLimits.defaults} rdfDoc
      handle RdfError.Error e =>
        failSyntax ("XMP RDF/XML parse failed: " ^ RdfError.toString e)
    end

  fun xmpRdfGraph (doc : Pdf.document) : RdfGraph.graph option =
    Option.map parseXmpRdfGraph (Pdf.xmpRawBytes doc)

  fun withXmpRdfGraph (g : RdfGraph.graph) (doc : Pdf.document) : Pdf.document =
    Pdf.attachXmpBytes (buildXmpRdfPacket g) doc
end
