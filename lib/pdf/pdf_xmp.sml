(* Internal XMP (ISO 16684-1) packet builder and parser over lib/xml for
   PDF /Metadata streams, including Dublin Core, Adobe PDF, XMP Basic, and
   PDF/A-1..4 (pdfaid) identification properties. *)
structure PdfXmp =
struct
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

  val emptyXmp : xmp_info = {
    title = NONE,
    authors = [],
    subject = NONE,
    keywords = [],
    creatorTool = NONE,
    producer = NONE,
    createDate = NONE,
    modifyDate = NONE,
    pdfaPart = NONE
  }

  val nsX      = "adobe:ns:meta/"
  val nsRdf    = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
  val nsDc     = "http://purl.org/dc/elements/1.1/"
  val nsPdf    = "http://ns.adobe.com/pdf/1.3/"
  val nsXmp    = "http://ns.adobe.com/xap/1.0/"
  val nsPdfaid = "http://www.aiim.org/pdfa/ns/id/"

  fun joinKeywords (ks : string list) : string =
    case ks of
      [] => ""
    | [k] => k
    | k :: rest => k ^ ", " ^ joinKeywords rest

  fun splitKeywords (s : string) : string list =
    List.filter (fn k => String.size k > 0)
      (List.map Ascii.trim (String.fields (fn c => c = #",") s))

  (* ---- XMP Packet Builder via XmlBuild + Xml.write ---- *)

  fun buildXmpPacket (info : xmp_info) : Word8Vector.vector =
    let
      val xNs      = XmlBuild.ns {prefix = SOME "x", uri = nsX}
      val rdfNs    = XmlBuild.ns {prefix = SOME "rdf", uri = nsRdf}
      val dcNs     = XmlBuild.ns {prefix = SOME "dc", uri = nsDc}
      val pdfNs    = XmlBuild.ns {prefix = SOME "pdf", uri = nsPdf}
      val xmpNs    = XmlBuild.ns {prefix = SOME "xmp", uri = nsXmp}
      val pdfaidNs = XmlBuild.ns {prefix = SOME "pdfaid", uri = nsPdfaid}

      fun langAltNode (propEl : XmlBuild.attr_item list -> Xml.node list -> Xml.node, text : string) : Xml.node =
        propEl [] [
          #node rdfNs "Alt" [] [
            #node rdfNs "li" [XmlBuild.xmlLang "x-default"] [XmlBuild.txt text]
          ]
        ]

      fun seqNode (propEl : XmlBuild.attr_item list -> Xml.node list -> Xml.node, items : string list) : Xml.node =
        propEl [] [
          #node rdfNs "Seq" []
            (List.map (fn s => #node rdfNs "li" [] [XmlBuild.txt s]) items)
        ]

      val children : Xml.node list =
        (case #title info of
           SOME t => [langAltNode (#node dcNs "title", t)]
         | NONE => [])
        @ (case #authors info of
             [] => []
           | xs => [seqNode (#node dcNs "creator", xs)])
        @ (case #subject info of
             SOME s => [langAltNode (#node dcNs "description", s)]
           | NONE => [])
        @ (case #keywords info of
             [] => []
           | ks => [#node pdfNs "Keywords" [] [XmlBuild.txt (joinKeywords ks)]])
        @ (case #producer info of
             SOME p => [#node pdfNs "Producer" [] [XmlBuild.txt p]]
           | NONE => [])
        @ (case #creatorTool info of
             SOME c => [#node xmpNs "CreatorTool" [] [XmlBuild.txt c]]
           | NONE => [])
        @ (case #createDate info of
             SOME d => [#node xmpNs "CreateDate" [] [XmlBuild.txt d]]
           | NONE => [])
        @ (case #modifyDate info of
             SOME d => [#node xmpNs "ModifyDate" [] [XmlBuild.txt d]]
           | NONE => [])
        @ (case #pdfaPart info of
             NONE => []
           | SOME (part, conf) =>
               let
                 val pNode = #node pdfaidNs "part" [] [XmlBuild.intText part]
                 val revNodes =
                   if part = 4 then [#node pdfaidNs "rev" [] [XmlBuild.txt "2020"]]
                   else []
                 val confNodes =
                   if String.size conf > 0 then
                     [#node pdfaidNs "conformance" [] [XmlBuild.txt conf]]
                   else []
               in
                 pNode :: (revNodes @ confNodes)
               end)

      val descAttrs : XmlBuild.attr_item list =
        [#attr rdfNs ("about", ""),
         #decl dcNs,
         #decl pdfNs,
         #decl xmpNs]
        @ (case #pdfaPart info of SOME _ => [#decl pdfaidNs] | NONE => [])

      val descEl = #node rdfNs "Description" descAttrs children
      val rdfEl  = #node rdfNs "RDF" [#decl rdfNs] [descEl]
      val rootEl = #el xNs "xmpmeta" [#decl xNs] [rdfEl]

      (* UTF-8 BOM U+FEFF written in pure 7-bit ASCII octal escapes *)
      val beginPi = Xml.PrologPI {
        target = "xpacket",
        data = "begin=\"\239\187\191\" id=\"W5M0MpCehiHzreSzNTczkc9d\""
      }
      val endPi = Xml.PrologPI {
        target = "xpacket",
        data = "end=\"w\""
      }
      val xmlDoc = XmlBuild.docWith {
        version = XmlName.V1_0,
        standalone = NONE,
        prolog = [beginPi],
        doctype = NONE,
        epilog = [endPi]
      } rootEl
      val wcfg : Xml.write_config = {
        writeXmlDecl = false,
        emptyElementSyntax = true,
        escapeNonAscii = false
      }
      val serialized =
        (Xml.write wcfg xmlDoc ^ "\n")
        handle XmlPos.XmlError {message, ...} =>
          PdfLex.fail PdfCos.SyntaxError NONE ("XMP serialization failed: " ^ message)
    in
      Byte.stringToBytes serialized
    end

  (* ---- XMP Packet Parser & Graph Bridge delegated onto lib/rdf ---- *)

  val xmpBaseIri = "urn:xmp:document"

  fun buildXmpRdfPacket (g : RdfGraph.graph) : Word8Vector.vector =
    let
      val xNs = XmlBuild.ns {prefix = SOME "x", uri = nsX}
      val rdfDoc = RdfXml.toXml {
        baseIri = NONE,
        prefixes = [
          ("dc", nsDc), ("pdf", nsPdf), ("xmp", nsXmp), ("pdfaid", nsPdfaid)
        ] @ RdfVocab.standardPrefixes
      } g
      val rootEl = #el xNs "xmpmeta" [#decl xNs] [Xml.Element (#root rdfDoc)]
      val beginPi = Xml.PrologPI {
        target = "xpacket",
        data = "begin=\"\239\187\191\" id=\"W5M0MpCehiHzreSzNTczkc9d\""
      }
      val endPi = Xml.PrologPI {
        target = "xpacket",
        data = "end=\"w\""
      }
      val xmlDoc = XmlBuild.docWith {
        version = XmlName.V1_0,
        standalone = NONE,
        prolog = [beginPi],
        doctype = NONE,
        epilog = [endPi]
      } rootEl
      val wcfg : Xml.write_config = {
        writeXmlDecl = false,
        emptyElementSyntax = true,
        escapeNonAscii = false
      }
      val serialized =
        (Xml.write wcfg xmlDoc ^ "\n")
        handle XmlPos.XmlError {message, ...} =>
          PdfLex.fail PdfCos.SyntaxError NONE ("XMP serialization failed: " ^ message)
    in
      Byte.stringToBytes serialized
    end

  fun parseXmpRdfGraph (bytes : Word8Vector.vector) : RdfGraph.graph =
    let
      val xmlDoc =
        Xml.parseBytes XmlConfig.default bytes
        handle XmlPos.XmlError {message, ...} =>
          PdfLex.fail PdfCos.SyntaxError NONE ("XMP XML parse failed: " ^ message)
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
        PdfLex.fail PdfCos.SyntaxError NONE ("XMP RDF/XML parse failed: " ^ RdfError.toString e)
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
end
