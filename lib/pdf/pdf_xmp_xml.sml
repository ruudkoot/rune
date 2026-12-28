(* Pure XML ISO 16684-1 XMP metadata packet builder and parser for core lib/pdf.
   Supports Dublin Core, Adobe PDF, XMP Basic, and PDF/A-1..4 (pdfaid) fields
   over lib/xml without pulling lib/rdf. *)
structure PdfXmpCore =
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
    String.concatWith ", " ks

  fun splitKeywords (s : string) : string list =
    List.filter (fn k => String.size k > 0)
      (List.map Ascii.trim (String.fields (fn c => c = #",") s))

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
      val rdfEl  = #el rdfNs "RDF" [#decl rdfNs] [descEl]
    in
      wrapXmpPacket rdfEl
    end

  and wrapXmpPacket (rdfRoot : Xml.element) : Word8Vector.vector =
    let
      val xNs = XmlBuild.ns {prefix = SOME "x", uri = nsX}
      val rootEl = #el xNs "xmpmeta" [#decl xNs] [Xml.Element rdfRoot]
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

  fun parseXmpPacket (bytes : Word8Vector.vector) : xmp_info =
    let
      val xmlDoc =
        Xml.parseBytes XmlConfig.default bytes
        handle XmlPos.XmlError {message, ...} =>
          PdfLex.fail PdfCos.SyntaxError NONE ("XMP XML parse failed: " ^ message)

      fun qnameIs (qn : XmlName.qname, nsUri : string, loc : string) : bool =
        #uri qn = SOME nsUri andalso #localName qn = loc

      fun collectDescriptions (el : Xml.element, acc : Xml.element list) : Xml.element list =
        if qnameIs (#name el, nsRdf, "Description") then el :: acc
        else List.foldl collectDescriptions acc (Xml.childElements el)

      val descs = List.rev (collectDescriptions (#root xmlDoc, []))

      fun findAttrInDescs (nsUri : string, loc : string) : string option =
        let
          fun checkEl [] = NONE
            | checkEl (d :: ds) =
                case Xml.attrValQ (d, {uri = SOME nsUri, localName = loc}) of
                  SOME v => SOME v
                | NONE => checkEl ds
        in
          checkEl descs
        end

      fun findChildInDescs (nsUri : string, loc : string) : Xml.element option =
        let
          fun checkEl [] = NONE
            | checkEl (d :: ds) =
                case Xml.findChild (d, {uri = SOME nsUri, localName = loc}) of
                  SOME ch => SOME ch
                | NONE => checkEl ds
        in
          checkEl descs
        end

      fun containerItems (propEl : Xml.element) : Xml.element list =
        let
          fun isCont el =
            #uri (#name el) = SOME nsRdf andalso
            let val ln = #localName (#name el)
            in ln = "Alt" orelse ln = "Seq" orelse ln = "Bag" end
        in
          case List.find isCont (Xml.childElements propEl) of
            SOME cont =>
              List.filter (fn c => qnameIs (#name c, nsRdf, "li")) (Xml.childElements cont)
          | NONE => []
        end

      fun extractAltFirst (nsUri : string, loc : string) : string option =
        case findChildInDescs (nsUri, loc) of
          SOME el =>
            let val items = containerItems el
            in
              if List.null items then SOME (Xml.textContent el)
              else
                let
                  val xdef = List.find (fn li =>
                    case Xml.attrValQ (li, {uri = SOME XmlName.xmlNamespace, localName = "lang"}) of
                      SOME lg => Ascii.toLower lg = "x-default"
                    | NONE => false) items
                in
                  case xdef of
                    SOME li => SOME (Xml.textContent li)
                  | NONE => SOME (Xml.textContent (hd items))
                end
            end
        | NONE => findAttrInDescs (nsUri, loc)

      fun extractSeqStrings (nsUri : string, loc : string) : string list =
        case findChildInDescs (nsUri, loc) of
          SOME el =>
            let val items = containerItems el
            in
              if List.null items then
                let val t = Xml.textContent el
                in if String.size (Ascii.trim t) > 0 then [t] else [] end
              else
                List.map Xml.textContent items
            end
        | NONE =>
            (case findAttrInDescs (nsUri, loc) of
               SOME s => if String.size (Ascii.trim s) > 0 then [s] else []
             | NONE => [])

      fun firstText (nsUri : string, loc : string) : string option =
        case findChildInDescs (nsUri, loc) of
          SOME el => SOME (Xml.textContent el)
        | NONE => findAttrInDescs (nsUri, loc)

      val title = extractAltFirst (nsDc, "title")
      val authors = extractSeqStrings (nsDc, "creator")
      val subject = extractAltFirst (nsDc, "description")
      val keywords =
        case firstText (nsPdf, "Keywords") of
          SOME s => splitKeywords s
        | NONE => extractSeqStrings (nsDc, "subject")
      val producer = firstText (nsPdf, "Producer")
      val creatorTool = firstText (nsXmp, "CreatorTool")
      val createDate = firstText (nsXmp, "CreateDate")
      val modifyDate = firstText (nsXmp, "ModifyDate")
      fun parsePartInt (raw : string) : int option =
        let
          val s = Ascii.trim raw
        in
          case PdfLex.parseNonNegIntToken s of
            SOME p => if p > 0 then SOME p else NONE
          | NONE => NONE
        end

      val pdfaPart =
        case Option.mapPartial parsePartInt (firstText (nsPdfaid, "part")) of
          SOME p => SOME (p, Option.getOpt (Option.map Ascii.trim (firstText (nsPdfaid, "conformance")), ""))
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
