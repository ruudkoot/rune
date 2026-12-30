(* ISO 16684-1 XMP packet builder and RDF/XML graph bridge over lib/pdf and lib/rdf.

   Implements: PDF_XMP *)
structure PdfXmp :> PDF_XMP =
struct
  type xmp_info = Pdf.xmp_info

  val emptyXmp : xmp_info = Pdf.emptyXmp

  val nsX      = "adobe:ns:meta/"
  val nsRdf    = RdfVocab.nsRdf
  val nsDc     = RdfVocab.nsDc
  val nsPdf    = RdfVocab.nsPdf
  val nsXmp    = RdfVocab.nsXmp
  val nsPdfaid = RdfVocab.nsPdfaid

  val xmpBaseIri = "urn:xmp:document"
  val maxXmpBytes = 16 * 1024 * 1024

  val xmpLimits : XmlConfig.limits = {
    maxInputBytes = SOME maxXmpBytes,
    maxElementDepth = SOME 256,
    maxEntityDepth = SOME 0,
    maxEntityExpansions = SOME 0,
    maxExpandedBytes = SOME 0,
    maxAttributes = SOME 2048,
    maxTokenBytes = SOME maxXmpBytes,
    maxDtdStates = SOME 0
  }

  val xmpXmlCfg : XmlConfig.config =
    XmlConfig.withReportDtd true
      (XmlConfig.withResolver XmlConfig.Deny
        (XmlConfig.withLimits xmpLimits XmlConfig.default))

  fun failSyntax (msg : string) =
    raise PdfCos.PdfError {code = PdfCos.SyntaxError, offset = NONE, message = msg}

  fun isDtdLimitCode (code : string) : bool =
    String.isPrefix "LIMIT-ENTITY-" code
    orelse String.isPrefix "LIMIT-EXPANDED-" code
    orelse String.isPrefix "LIMIT-DTD-" code

  fun checkNoUnexpanded (el : Xml.element) : unit =
    List.app (fn node =>
      case node of
        Xml.UnexpandedEntity nm =>
          failSyntax ("XMP forbids unexpanded entity reference '&" ^ nm ^ ";'")
      | Xml.Element ch => checkNoUnexpanded ch
      | _ => ()) (#children el)

  fun parseXmpXmlSafe (bytes : Word8Vector.vector) : Xml.document =
    if Word8Vector.length bytes > maxXmpBytes then
      failSyntax "XMP packet exceeds maximum allowed byte length"
    else
      let
        (* Reject <!DOCTYPE> / DTD bombs in the prolog before parsing the body. *)
        val reader =
          XmlStream.fromBytes xmpXmlCfg bytes
          handle XmlPos.XmlError {message, ...} =>
            failSyntax ("XMP XML parse failed: " ^ message)
        fun scanProlog () =
          case XmlStream.next reader of
            NONE => ()
          | SOME (XmlStream.Doctype _, _) =>
              failSyntax "XMP forbids <!DOCTYPE> declarations (ISO 16684-1)"
          | SOME (XmlStream.StartElement _, _) => ()
          | SOME _ => scanProlog ()
        val () =
          scanProlog ()
          handle e as PdfCos.PdfError _ => raise e
               | XmlPos.XmlError {category, code, message, ...} =>
                   if category = XmlPos.Limit andalso isDtdLimitCode code then
                     failSyntax "XMP forbids <!DOCTYPE> / entity expansion (ISO 16684-1)"
                   else failSyntax ("XMP XML parse failed: " ^ message)
        val xmlDoc =
          Xml.parseBytes xmpXmlCfg bytes
          handle XmlPos.XmlError {message, ...} =>
            failSyntax ("XMP XML parse failed: " ^ message)
        val () =
          if Option.isSome (#doctype xmlDoc) then
            failSyntax "XMP forbids <!DOCTYPE> declarations (ISO 16684-1)"
          else ()
        val () = checkNoUnexpanded (#root xmlDoc)
      in
        xmlDoc
      end

  fun mergeOuterNs (outerNs : XmlStream.ns_decl list, innerNs : XmlStream.ns_decl list) : XmlStream.ns_decl list =
    let
      fun hasPrefix p = List.exists (fn {prefix, ...} => prefix = p) innerNs
      val inherited = List.filter (fn {prefix, ...} => not (hasPrefix prefix)) outerNs
    in
      inherited @ innerNs
    end

  fun mergeOuterXmlAttrs (outerAttrs : Xml.attribute list, innerAttrs : Xml.attribute list) : Xml.attribute list =
    let
      fun hasXmlAttr loc =
        List.exists (fn a => #uri (#name a) = SOME XmlName.xmlNamespace andalso #localName (#name a) = loc) innerAttrs
      val inherited =
        List.filter (fn a =>
          #uri (#name a) = SOME XmlName.xmlNamespace
          andalso (#localName (#name a) = "lang" orelse #localName (#name a) = "base")
          andalso not (hasXmlAttr (#localName (#name a)))) outerAttrs
    in
      inherited @ innerAttrs
    end

  val buildXmpPacket = Pdf.buildXmpPacket

  fun parseXmpPacket (bytes : Word8Vector.vector) : xmp_info =
    let
      val _ = parseXmpXmlSafe bytes
    in
      Pdf.parseXmpPacket bytes
    end

  fun buildXmpRdfPacket (g : RdfGraph.graph) : Word8Vector.vector =
    let
      val rdfDoc =
        RdfXml.toXml {
          baseIri = NONE,
          prefixes = [
            ("dc", nsDc), ("pdf", nsPdf), ("xmp", nsXmp), ("pdfaid", nsPdfaid)
          ] @ RdfVocab.standardPrefixes
        } g
        handle RdfError.Error e =>
                 failSyntax ("XMP RDF/XML serialization failed: " ^ RdfError.toString e)
             | XmlPos.XmlError {message, ...} =>
                 failSyntax ("XMP XML serialization failed: " ^ message)
    in
      Pdf.wrapXmpPacket (#root rdfDoc)
    end

  fun parseXmpRdfGraph (bytes : Word8Vector.vector) : RdfGraph.graph =
    let
      val xmlDoc = parseXmpXmlSafe bytes
      val root = #root xmlDoc
      val rdfRoot : Xml.element =
        if #uri (#name root) = SOME nsRdf andalso #localName (#name root) = "RDF" then
          root
        else if #uri (#name root) = SOME nsX
                andalso (#localName (#name root) = "xmpmeta" orelse #localName (#name root) = "xapmeta") then
          (case Xml.findChildren (root, {uri = SOME nsRdf, localName = "RDF"}) of
             [r] =>
               {name = #name r,
                namespaces = mergeOuterNs (#namespaces root, #namespaces r),
                attributes = mergeOuterXmlAttrs (#attributes root, #attributes r),
                children = #children r}
           | [] => failSyntax "XMP packet <x:xmpmeta> missing <rdf:RDF> child"
           | _ => failSyntax "XMP packet <x:xmpmeta> contains multiple <rdf:RDF> children")
        else
          failSyntax "XMP packet root element must be <x:xmpmeta> or <rdf:RDF>"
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
