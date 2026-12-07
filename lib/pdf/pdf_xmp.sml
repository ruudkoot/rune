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

  fun trimAscii (s : string) : string =
    let
      val n = String.size s
      fun isSp c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun left i = if i < n andalso isSp (String.sub (s, i)) then left (i + 1) else i
      fun right i = if i > 0 andalso isSp (String.sub (s, i - 1)) then right (i - 1) else i
      val l = left 0
      val r = right n
    in
      if l >= r then "" else String.substring (s, l, r - l)
    end

  fun splitKeywords (s : string) : string list =
    List.filter (fn k => String.size k > 0)
      (List.map trimAscii (String.fields (fn c => c = #",") s))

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

  (* ---- XMP Packet Parser via Xml.parseBytes ---- *)

  fun qnameMatches (qn : XmlName.qname, uri : string, localNm : string) : bool =
    #uri qn = SOME uri andalso #localName qn = localNm

  fun textOfNodes (nodes : Xml.node list) : string =
    String.concat (List.map (fn n =>
      case n of
        Xml.Text s => s
      | Xml.Element e => textOfNodes (#children e)
      | _ => "") nodes)

  fun findChildElems (nodes : Xml.node list) : Xml.element list =
    List.foldr (fn (n, acc) =>
      case n of
        Xml.Element e => e :: acc
      | _ => acc) [] nodes

  fun extractRdfListItems (el : Xml.element) : string list =
    let
      val childEls = findChildElems (#children el)
      fun liTexts container =
        List.map (fn li => textOfNodes (#children li))
          (List.filter (fn c => qnameMatches (#name c, nsRdf, "li"))
             (findChildElems (#children container)))
      val containerOpt =
        List.find (fn c =>
          qnameMatches (#name c, nsRdf, "Alt")
          orelse qnameMatches (#name c, nsRdf, "Seq")
          orelse qnameMatches (#name c, nsRdf, "Bag")) childEls
    in
      case containerOpt of
        SOME container => liTexts container
      | NONE =>
          let val t = trimAscii (textOfNodes (#children el))
          in if String.size t > 0 then [t] else [] end
    end

  fun extractRdfAltFirst (el : Xml.element) : string option =
    let
      val childEls = findChildElems (#children el)
      val altOpt = List.find (fn c => qnameMatches (#name c, nsRdf, "Alt")) childEls
    in
      case altOpt of
        SOME alt =>
          let
            val lis = List.filter (fn c => qnameMatches (#name c, nsRdf, "li"))
                        (findChildElems (#children alt))
            fun isXDefault (li : Xml.element) =
              List.exists (fn a =>
                #uri (#name a) = SOME XmlName.xmlNamespace
                andalso #localName (#name a) = "lang"
                andalso #value a = "x-default") (#attributes li)
          in
            case List.find isXDefault lis of
              SOME li => SOME (textOfNodes (#children li))
            | NONE =>
                (case lis of
                   li :: _ => SOME (textOfNodes (#children li))
                 | [] => NONE)
          end
      | NONE =>
          (case extractRdfListItems el of
             x :: _ => SOME x
           | [] => NONE)
    end

  fun parseXmpPacket (bytes : Word8Vector.vector) : xmp_info =
    let
      val xmlDoc =
        Xml.parseBytes XmlConfig.default bytes
        handle XmlPos.XmlError {message, ...} =>
          PdfLex.fail PdfCos.SyntaxError NONE ("XMP XML parse failed: " ^ message)

      val titleRef       : string option ref = ref NONE
      val authorsRef     : string list ref   = ref []
      val subjectRef     : string option ref = ref NONE
      val keywordsRef    : string list ref   = ref []
      val creatorToolRef : string option ref = ref NONE
      val producerRef    : string option ref = ref NONE
      val createDateRef  : string option ref = ref NONE
      val modifyDateRef  : string option ref = ref NONE
      val pdfaPartNumRef : int option ref    = ref NONE
      val pdfaConfRef    : string option ref = ref NONE

      fun setIfNone (r, v) =
        case !r of NONE => r := SOME v | SOME _ => ()

      fun processAttr (a : Xml.attribute) : unit =
        let val qn = #name a val v = #value a
        in
          if qnameMatches (qn, nsDc, "title") then setIfNone (titleRef, v)
          else if qnameMatches (qn, nsDc, "description") then setIfNone (subjectRef, v)
          else if qnameMatches (qn, nsPdf, "Keywords") then
            (if List.null (!keywordsRef) then keywordsRef := splitKeywords v else ())
          else if qnameMatches (qn, nsPdf, "Producer") then setIfNone (producerRef, v)
          else if qnameMatches (qn, nsXmp, "CreatorTool") then setIfNone (creatorToolRef, v)
          else if qnameMatches (qn, nsXmp, "CreateDate") then setIfNone (createDateRef, v)
          else if qnameMatches (qn, nsXmp, "ModifyDate") then setIfNone (modifyDateRef, v)
          else if qnameMatches (qn, nsPdfaid, "part") then
            (case Int.fromString (trimAscii v) of
               SOME p => setIfNone (pdfaPartNumRef, p)
             | NONE => ())
          else if qnameMatches (qn, nsPdfaid, "conformance") then
            setIfNone (pdfaConfRef, trimAscii v)
          else ()
        end

      fun processPropElem (el : Xml.element) : unit =
        let val qn = #name el
        in
          if qnameMatches (qn, nsDc, "title") then
            (case extractRdfAltFirst el of SOME t => setIfNone (titleRef, t) | NONE => ())
          else if qnameMatches (qn, nsDc, "creator") then
            (if List.null (!authorsRef) then authorsRef := extractRdfListItems el else ())
          else if qnameMatches (qn, nsDc, "description") then
            (case extractRdfAltFirst el of SOME s => setIfNone (subjectRef, s) | NONE => ())
          else if qnameMatches (qn, nsDc, "subject") then
            (if List.null (!keywordsRef) then keywordsRef := extractRdfListItems el else ())
          else if qnameMatches (qn, nsPdf, "Keywords") then
            keywordsRef := splitKeywords (textOfNodes (#children el))
          else if qnameMatches (qn, nsPdf, "Producer") then
            setIfNone (producerRef, textOfNodes (#children el))
          else if qnameMatches (qn, nsXmp, "CreatorTool") then
            setIfNone (creatorToolRef, textOfNodes (#children el))
          else if qnameMatches (qn, nsXmp, "CreateDate") then
            setIfNone (createDateRef, textOfNodes (#children el))
          else if qnameMatches (qn, nsXmp, "ModifyDate") then
            setIfNone (modifyDateRef, textOfNodes (#children el))
          else if qnameMatches (qn, nsPdfaid, "part") then
            (case Int.fromString (trimAscii (textOfNodes (#children el))) of
               SOME p => setIfNone (pdfaPartNumRef, p)
             | NONE => ())
          else if qnameMatches (qn, nsPdfaid, "conformance") then
            setIfNone (pdfaConfRef, trimAscii (textOfNodes (#children el)))
          else ()
        end

      fun walkElem (el : Xml.element) : unit =
        if qnameMatches (#name el, nsRdf, "Description") then (
          List.app processAttr (#attributes el);
          List.app processPropElem (findChildElems (#children el))
        ) else
          List.app walkElem (findChildElems (#children el))

      val () = walkElem (#root xmlDoc)
      val pdfaOpt =
        case !pdfaPartNumRef of
          SOME p => SOME (p, case !pdfaConfRef of SOME c => c | NONE => "")
        | NONE => NONE
    in
      {
        title = !titleRef,
        authors = !authorsRef,
        subject = !subjectRef,
        keywords = !keywordsRef,
        creatorTool = !creatorToolRef,
        producer = !producerRef,
        createDate = !createDateRef,
        modifyDate = !modifyDateRef,
        pdfaPart = pdfaOpt
      }
    end
end
