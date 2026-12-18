(* ISO 16684-1 XMP packet builder and RDF/XML parser over lib/pdf and lib/rdf.

   Implements: PDF_XMP *)
structure PdfXmp :> PDF_XMP =
struct
  type xmp_info = Pdf.xmp_info

  val emptyXmp : xmp_info = Pdf.emptyXmp

  val nsRdf    = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
  val nsDc     = "http://purl.org/dc/elements/1.1/"
  val nsPdf    = "http://ns.adobe.com/pdf/1.3/"
  val nsXmp    = "http://ns.adobe.com/xap/1.0/"
  val nsPdfaid = "http://www.aiim.org/pdfa/ns/id/"

  val xmpBaseIri = "urn:xmp:document"

  fun failSyntax (msg : string) =
    raise PdfCos.PdfError {code = PdfCos.SyntaxError, offset = NONE, message = msg}

  fun splitKeywords (s : string) : string list =
    List.filter (fn k => String.size k > 0)
      (List.map Ascii.trim (String.fields (fn c => c = #",") s))

  val buildXmpPacket = Pdf.buildXmpPacket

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

  fun parseXmpPacket (bytes : Word8Vector.vector) : xmp_info =
    let
      val g = parseXmpRdfGraph bytes

      fun objectsForPred (predUri : string) : RdfTerm.term list =
        List.map #obj (RdfGraph.match g {s = NONE, p = SOME (RdfTerm.Iri predUri), obj = NONE})

      fun extractContainerStrings (obj : RdfTerm.term) : string list =
        case obj of
          RdfTerm.Literal {lex, ...} => if String.size (Ascii.trim lex) > 0 then [lex] else []
        | _ => List.map RdfTerm.lexicalForm (RdfGraph.readContainer (g, obj))

      fun extractAltFirst (predUri : string) : string option =
        case objectsForPred predUri of
          [] => NONE
        | obj :: _ =>
            (case obj of
               RdfTerm.Literal {lex, ...} => SOME lex
             | _ =>
                 let val items = RdfGraph.readContainer (g, obj)
                     val xdef = List.find (fn RdfTerm.Literal {lang = SOME lg, ...} => Ascii.toLower lg = "x-default" | _ => false) items
                 in
                   case xdef of
                     SOME t => SOME (RdfTerm.lexicalForm t)
                   | NONE => (case items of t :: _ => SOME (RdfTerm.lexicalForm t) | [] => NONE)
                 end)

      fun firstText (predUri : string) : string option =
        case objectsForPred predUri of
          obj :: _ => SOME (RdfTerm.lexicalForm obj)
        | [] => NONE

      val title = extractAltFirst (nsDc ^ "title")
      val authors =
        case objectsForPred (nsDc ^ "creator") of
          obj :: _ => extractContainerStrings obj
        | [] => []
      val subject = extractAltFirst (nsDc ^ "description")
      val keywords =
        case objectsForPred (nsPdf ^ "Keywords") of
          obj :: _ => splitKeywords (RdfTerm.lexicalForm obj)
        | [] =>
            (case objectsForPred (nsDc ^ "subject") of
               obj :: _ => extractContainerStrings obj
             | [] => [])
      val producer = firstText (nsPdf ^ "Producer")
      val creatorTool = firstText (nsXmp ^ "CreatorTool")
      val createDate = firstText (nsXmp ^ "CreateDate")
      val modifyDate = firstText (nsXmp ^ "ModifyDate")
      val pdfaPart =
        case Option.mapPartial (Int.fromString o Ascii.trim) (firstText (nsPdfaid ^ "part")) of
          SOME p => SOME (p, Option.getOpt (Option.map Ascii.trim (firstText (nsPdfaid ^ "conformance")), ""))
        | NONE => NONE
    in
      {
        title = title,
        authors = authors,
        subject = subject,
        keywords = keywords,
        creatorTool = creatorTool,
        producer = producer,
        createDate = createDate,
        modifyDate = modifyDate,
        pdfaPart = pdfaPart
      }
    end

  fun xmpRawBytes (doc : Pdf.document) : Word8Vector.vector option =
    let
      val st = Pdf.store doc
    in
      case PdfCos.resolve (st, PdfCos.Ref (Pdf.catalogRef doc)) of
        PdfCos.Dict catDict =>
          (case PdfCos.dictGet (catDict, "Metadata") of
             NONE => NONE
           | SOME mObj =>
               (case PdfCos.resolve (st, mObj) of
                  PdfCos.Stream {dict, rawData} =>
                    SOME (PdfFilter.decodeStream
                            {maxOutputBytes = #maxStreamBytes Pdf.defaultLimits,
                             maxChainDepth = #maxFilterDepth Pdf.defaultLimits}
                            (st, dict, rawData))
                | _ => NONE))
      | _ => NONE
    end

  fun xmpRdfGraph (doc : Pdf.document) : RdfGraph.graph option =
    Option.map parseXmpRdfGraph (xmpRawBytes doc)

  fun attachXmpBytes (xmpBytes : Word8Vector.vector) (doc : Pdf.document) : Pdf.document =
    let
      val st0 = Pdf.store doc
      val catRef = Pdf.catalogRef doc
      val catDict =
        case PdfCos.resolve (st0, PdfCos.Ref catRef) of
          PdfCos.Dict d => d
        | _ => []
      val stm = PdfCos.Stream {
        dict = [
          ("Type", PdfCos.Name "Metadata"),
          ("Subtype", PdfCos.Name "XML"),
          ("Length", PdfCos.Int (Word8Vector.length xmpBytes))
        ],
        rawData = xmpBytes
      }
      val (st1, metaRef) =
        case PdfCos.dictGet (catDict, "Metadata") of
          SOME (PdfCos.Ref r) => (PdfCos.update (st0, r, stm), r)
        | _ => PdfCos.alloc (st0, stm)
      val catDict' = PdfCos.dictSet (catDict, "Metadata", PdfCos.Ref metaRef)
      val st2 = PdfCos.update (st1, catRef, PdfCos.Dict catDict')
    in
      Pdf.withStore st2 doc
    end

  fun withXmpRdfGraph (g : RdfGraph.graph) (doc : Pdf.document) : Pdf.document =
    attachXmpBytes (buildXmpRdfPacket g) doc
end
