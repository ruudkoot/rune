(* Bi-directional XML interop between Html and Xml libraries.
   Converts between immutable Html.document and Xml.document representations. *)

structure HtmlXml =
struct
  open HtmlDom

  val dummySpan : HtmlPos.span = {
    source = NONE,
    startPos = HtmlPos.start,
    endPos = HtmlPos.start
  }

  fun validateXmlName (name : string) : unit =
    if XmlName.isNCName name then ()
    else
      raise HtmlPos.HtmlError {
        category = HtmlPos.Validation,
        code = "invalid-xml-name",
        message = "Element or attribute name is not a valid XML NCName: " ^ name,
        span = dummySpan,
        context = NONE
      }

  fun validateXmlText (s : string) : unit =
    let
      val n = String.size s
      fun check i =
        if i >= n then ()
        else
          let
            val (cp, sz) = Utf8.next (s, i)
          in
            if XmlName.isChar (XmlName.V1_0, cp) then
              check (i + sz)
            else
              raise HtmlPos.HtmlError {
                category = HtmlPos.Validation,
                code = "invalid-xml-char",
                message = "Invalid XML 1.0 character code point: " ^ Int.toString cp,
                span = dummySpan,
                context = NONE
              }
          end
    in
      check 0
    end

  fun validateXmlComment (s : string) : unit =
    let
      val () = validateXmlText s
      val () =
        if String.isSubstring "--" s then
          raise HtmlPos.HtmlError {
            category = HtmlPos.Validation,
            code = "invalid-xml-comment",
            message = "XML comment contains '--': " ^ s,
            span = dummySpan,
            context = NONE
          }
        else ()
      val () =
        if String.size s > 0 andalso String.sub (s, String.size s - 1) = #"-" then
          raise HtmlPos.HtmlError {
            category = HtmlPos.Validation,
            code = "invalid-xml-comment",
            message = "XML comment ends with '-': " ^ s,
            span = dummySpan,
            context = NONE
          }
        else ()
    in
      ()
    end

  fun coerceName (s : string) : string =
    let
      val n = String.size s
      fun fixChar c =
        if (c >= #"a" andalso c <= #"z") orelse (c >= #"A" andalso c <= #"Z") orelse (c >= #"0" andalso c <= #"9") orelse c = #"_" orelse c = #"-" orelse c = #"." then
          str c
        else
          "_"
      val fixed = String.concat (List.map fixChar (String.explode s))
      val final =
        if fixed = "" then "elem"
        else
          let val c0 = String.sub (fixed, 0)
          in
            if (c0 >= #"a" andalso c0 <= #"z") orelse (c0 >= #"A" andalso c0 <= #"Z") orelse c0 = #"_" then
              fixed
            else
              "_" ^ fixed
          end
    in
      final
    end

  fun coerceText (s : string) : string =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else
          let
            val (cp, sz) = Utf8.next (s, i)
          in
            if XmlName.isChar (XmlName.V1_0, cp) then
              loop (i + sz, String.substring (s, i, sz) :: acc)
            else
              loop (i + sz, " " :: acc)
          end
    in
      loop (0, [])
    end

  (* A processing instruction target of XML (2.6): a name of ASCII letters,
     digits, '-', '_' and '.', not starting with a digit, '-' or '.', and not
     "xml" in any case. *)
  fun isXmlPiTarget (t : string) : bool =
    let
      fun isNameStart c = Char.isAlpha c orelse c = #"_"
      fun isNameChar c = Char.isAlphaNum c orelse c = #"-" orelse c = #"_" orelse c = #"."
    in
      String.size t > 0 andalso isNameStart (String.sub (t, 0))
      andalso CharVector.all isNameChar t
      andalso String.map Char.toLower t <> "xml"
    end

  fun validateXmlPi ({target, data} : processing_instruction) : unit =
    let
      val () =
        if isXmlPiTarget target then ()
        else
          raise HtmlPos.HtmlError {
            category = HtmlPos.Validation,
            code = "invalid-xml-pi-target",
            message = "Not a valid XML processing instruction target: " ^ target,
            span = dummySpan,
            context = NONE
          }
      val () = validateXmlText data
    in
      if String.isSubstring "?>" data then
        raise HtmlPos.HtmlError {
          category = HtmlPos.Validation,
          code = "invalid-xml-pi-data",
          message = "XML processing instruction data contains '?>': " ^ data,
          span = dummySpan,
          context = NONE
        }
      else ()
    end

  (* The processing instruction repaired for XML, or NONE when its target
     cannot be one. *)
  fun coercePi ({target, data} : processing_instruction) : processing_instruction option =
    if not (isXmlPiTarget target) then NONE
    else
      let
        val d = coerceText data
        val n = String.size d
        fun fix (i, acc) =
          if i >= n then String.concat (List.rev acc)
          else if i + 1 < n andalso String.sub (d, i) = #"?" andalso String.sub (d, i + 1) = #">" then
            fix (i + 2, "? >" :: acc)
          else fix (i + 1, str (String.sub (d, i)) :: acc)
      in
        SOME {target = target, data = fix (0, [])}
      end

  fun sanitizeCommentText (s : string) : string =
    let
      val s' = coerceText s
      val n = String.size s'
      fun fixDashes (i, acc) =
        if i >= n then String.concat (List.rev acc)
        else if i + 1 < n andalso String.sub (s', i) = #"-" andalso String.sub (s', i + 1) = #"-" then
          fixDashes (i + 1, "- " :: acc)
        else
          fixDashes (i + 1, str (String.sub (s', i)) :: acc)
      val fixed = fixDashes (0, [])
      val final =
        if String.size fixed > 0 andalso String.sub (fixed, String.size fixed - 1) = #"-" then
          fixed ^ " "
        else fixed
    in
      final
    end

  fun convertAttrStrict (a : attribute) : Xml.attribute =
    let
      val () = validateXmlName (#localName a)
      val () = validateXmlText (#value a)
      val (uri, pfx) =
        case #ns a of
            NoNs => (NONE, NONE)
          | XmlNs => (SOME XmlName.xmlNamespace, SOME "xml")
          | XmlnsNs => (SOME XmlName.xmlnsNamespace, #prefix a)
          | XlinkNs => (SOME xlinkNamespace, SOME "xlink")
      val qname : XmlName.qname = {
        uri = uri,
        prefix = pfx,
        localName = #localName a
      }
    in
      {
        name = qname,
        value = #value a,
        attrType = XmlDtd.CData,
        specified = true
      }
    end

  fun convertAttrCoerce (a : attribute) : Xml.attribute =
    let
      val coercedName = coerceName (#localName a)
      val coercedVal = coerceText (#value a)
      val (uri, pfx) =
        case #ns a of
            NoNs => (NONE, NONE)
          | XmlNs => (SOME XmlName.xmlNamespace, SOME "xml")
          | XmlnsNs => (SOME XmlName.xmlnsNamespace, #prefix a)
          | XlinkNs => (SOME xlinkNamespace, SOME "xlink")
      val qname : XmlName.qname = {
        uri = uri,
        prefix = pfx,
        localName = coercedName
      }
    in
      {
        name = qname,
        value = coercedVal,
        attrType = XmlDtd.CData,
        specified = true
      }
    end

  fun convertElementStrict (isRoot : bool) (el : element) : Xml.element =
    let
      val () = validateXmlName (#tag el)
      val (uri, pfx) =
        case #ns el of
            HtmlNs => (SOME htmlNamespace, NONE)
          | SvgNs => (SOME svgNamespace, SOME "svg")
          | MathMlNs => (SOME mathMlNamespace, SOME "math")
      val qname : XmlName.qname = {
        uri = uri,
        prefix = pfx,
        localName = #tag el
      }
      val attrs = List.map convertAttrStrict (#attributes el)
      val nsDecls =
        if isRoot then
          [{prefix = NONE, uri = htmlNamespace},
           {prefix = SOME "svg", uri = svgNamespace},
           {prefix = SOME "math", uri = mathMlNamespace}]
        else []
      val initSeen =
        if isRoot then ["xmlns", "xmlns:svg", "xmlns:math"]
        else []
      fun checkDups ([], _) = ()
        | checkDups (a :: rest, seen) =
            let
              val aq = #name a
              val qstr = case #prefix aq of SOME p => p ^ ":" ^ #localName aq | NONE => #localName aq
              val expKey = (case #uri aq of SOME u => u | NONE => "") ^ ":" ^ #localName aq
            in
              if List.exists (fn s => s = qstr orelse s = expKey) seen then
                raise HtmlPos.HtmlError {
                  category = HtmlPos.Validation,
                  code = "duplicate-xml-attribute",
                  message = "Duplicate attribute on XML element: " ^ qstr,
                  span = dummySpan,
                  context = NONE
                }
              else
                checkDups (rest, qstr :: expKey :: seen)
            end
      val () = checkDups (attrs, initSeen)
      val childrenToConvert =
        case #templateContent el of
            SOME tcontent => tcontent
          | NONE => #children el
      val xmlChildren = List.mapPartial (convertNodeStrict) childrenToConvert
    in
      {
        name = qname,
        namespaces = nsDecls,
        attributes = attrs,
        children = xmlChildren
      }
    end

  and convertNodeStrict (n : node) : Xml.node option =
    case n of
        Text s =>
          (validateXmlText s; SOME (Xml.Text s))
      | Comment s =>
          (validateXmlComment s; SOME (Xml.Comment s))
      | ProcessingInstruction pi =>
          (validateXmlPi pi; SOME (Xml.PI pi))
      | Element el =>
          SOME (Xml.Element (convertElementStrict false el))

  fun convertElementCoerce (isRoot : bool) (el : element) : Xml.element =
    let
      val coercedTag = coerceName (#tag el)
      val (uri, pfx) =
        case #ns el of
            HtmlNs => (SOME htmlNamespace, NONE)
          | SvgNs => (SOME svgNamespace, SOME "svg")
          | MathMlNs => (SOME mathMlNamespace, SOME "math")
      val qname : XmlName.qname = {
        uri = uri,
        prefix = pfx,
        localName = coercedTag
      }
      val nsDecls =
        if isRoot then
          [{prefix = NONE, uri = htmlNamespace},
           {prefix = SOME "svg", uri = svgNamespace},
           {prefix = SOME "math", uri = mathMlNamespace}]
        else []
      val initSeen =
        if isRoot then ["xmlns", "xmlns:svg", "xmlns:math"]
        else []
      fun dedupeAttrs ([], _, acc) = List.rev acc
        | dedupeAttrs (a :: rest, seen, acc) =
            let
              val xmlAttr = convertAttrCoerce a
              val aq = #name xmlAttr
              val qstr = case #prefix aq of SOME p => p ^ ":" ^ #localName aq | NONE => #localName aq
              val expKey = (case #uri aq of SOME u => u | NONE => "") ^ ":" ^ #localName aq
            in
              if List.exists (fn s => s = qstr orelse s = expKey) seen then
                dedupeAttrs (rest, seen, acc)
              else
                dedupeAttrs (rest, qstr :: expKey :: seen, xmlAttr :: acc)
            end
      val attrs = dedupeAttrs (#attributes el, initSeen, [])
      val childrenToConvert =
        case #templateContent el of
            SOME tcontent => tcontent
          | NONE => #children el
      val xmlChildren = List.mapPartial (convertNodeCoerce) childrenToConvert
    in
      {
        name = qname,
        namespaces = nsDecls,
        attributes = attrs,
        children = xmlChildren
      }
    end

  and convertNodeCoerce (n : node) : Xml.node option =
    case n of
        Text s =>
          SOME (Xml.Text (coerceText s))
      | Comment s =>
          SOME (Xml.Comment (sanitizeCommentText s))
      | ProcessingInstruction pi =>
          Option.map Xml.PI (coercePi pi)
      | Element el =>
          SOME (Xml.Element (convertElementCoerce false el))

  fun partitionDocNodes (nodes : doc_node list) =
    let
      fun walk ([], dopt, prolog, rootOpt, epilog) = (dopt, List.rev prolog, rootOpt, List.rev epilog)
        | walk (DocDoctype dt :: rest, dopt, prolog, rootOpt, epilog) =
            walk (rest, SOME dt, prolog, rootOpt, epilog)
        | walk (DocComment s :: rest, dopt, prolog, NONE, epilog) =
            walk (rest, dopt, Xml.PrologComment s :: prolog, NONE, epilog)
        | walk (DocComment s :: rest, dopt, prolog, SOME r, epilog) =
            walk (rest, dopt, prolog, SOME r, Xml.PrologComment s :: epilog)
        | walk (DocProcessingInstruction pi :: rest, dopt, prolog, NONE, epilog) =
            walk (rest, dopt, Xml.PrologPI pi :: prolog, NONE, epilog)
        | walk (DocProcessingInstruction pi :: rest, dopt, prolog, SOME r, epilog) =
            walk (rest, dopt, prolog, SOME r, Xml.PrologPI pi :: epilog)
        | walk (DocElement el :: rest, dopt, prolog, NONE, epilog) =
            walk (rest, dopt, prolog, SOME el, epilog)
        | walk (DocElement _ :: rest, dopt, prolog, SOME r, epilog) =
            walk (rest, dopt, prolog, SOME r, epilog)
    in
      walk (nodes, NONE, [], NONE, [])
    end

  fun toXml (doc : document) : Xml.document =
    let
      val (dtOpt, prolog, rootOpt, epilog) = partitionDocNodes (#nodes doc)
      fun validateProlog (Xml.PrologComment s) = validateXmlComment s
        | validateProlog (Xml.PrologPI pi) = validateXmlPi pi
      val () = List.app validateProlog prolog
      val () = List.app validateProlog epilog
      val rootEl =
        case rootOpt of
            SOME el => convertElementStrict true el
          | NONE =>
              {
                name = {uri = SOME htmlNamespace, prefix = NONE, localName = "html"},
                namespaces = [{prefix = NONE, uri = htmlNamespace}],
                attributes = [],
                children = []
              }
      val dtdDecl =
        case dtOpt of
            SOME dt =>
              SOME {
                name = Option.getOpt (#name dt, "html"),
                publicId = #publicId dt,
                systemId = #systemId dt,
                notations = [],
                unparsedEntities = []
              }
          | NONE => NONE
    in
      {
        version = XmlName.V1_0,
        encoding = SOME "UTF-8",
        standalone = NONE,
        baseUri = #baseUri doc,
        prolog = prolog,
        doctype = dtdDecl,
        root = rootEl,
        epilog = epilog
      }
    end

  fun toXmlCoerce (doc : document) : Xml.document =
    let
      val (dtOpt, prolog, rootOpt, epilog) = partitionDocNodes (#nodes doc)
      fun coerceProlog (Xml.PrologComment s) = SOME (Xml.PrologComment (sanitizeCommentText s))
        | coerceProlog (Xml.PrologPI pi) = Option.map Xml.PrologPI (coercePi pi)
      val coercedProlog = List.mapPartial coerceProlog prolog
      val coercedEpilog = List.mapPartial coerceProlog epilog
      val rootEl =
        case rootOpt of
            SOME el => convertElementCoerce true el
          | NONE =>
              {
                name = {uri = SOME htmlNamespace, prefix = NONE, localName = "html"},
                namespaces = [{prefix = NONE, uri = htmlNamespace}],
                attributes = [],
                children = []
              }
      val dtdDecl =
        case dtOpt of
            SOME dt =>
              SOME {
                name = coerceName (Option.getOpt (#name dt, "html")),
                publicId = #publicId dt,
                systemId = #systemId dt,
                notations = [],
                unparsedEntities = []
              }
          | NONE => NONE
    in
      {
        version = XmlName.V1_0,
        encoding = SOME "UTF-8",
        standalone = NONE,
        baseUri = #baseUri doc,
        prolog = coercedProlog,
        doctype = dtdDecl,
        root = rootEl,
        epilog = coercedEpilog
      }
    end

  fun fromXmlElement (el : Xml.element) : element =
    let
      val q = #name el
      val ns =
        case #uri q of
            SOME u =>
              if u = svgNamespace then SvgNs
              else if u = mathMlNamespace then MathMlNs
              else HtmlNs
          | NONE => HtmlNs
      fun convAttr (a : Xml.attribute) : attribute =
        let
          val aq = #name a
          val ans =
            case #uri aq of
                SOME u =>
                  if u = XmlName.xmlNamespace then XmlNs
                  else if u = XmlName.xmlnsNamespace then XmlnsNs
                  else if u = xlinkNamespace then XlinkNs
                  else NoNs
              | NONE => NoNs
        in
          {
            ns = ans,
            prefix = #prefix aq,
            localName = #localName aq,
            value = #value a
          }
        end
      fun convChild (Xml.Element cel) = SOME (Element (fromXmlElement cel))
        | convChild (Xml.Text s) = SOME (Text s)
        | convChild (Xml.Comment s) = SOME (Comment s)
        | convChild (Xml.PI pi) = SOME (ProcessingInstruction pi)
        | convChild _ = NONE
      val hchildren = List.mapPartial convChild (#children el)
    in
      {
        ns = ns,
        tag = #localName q,
        attributes = List.map convAttr (#attributes el),
        children = hchildren,
        templateContent = NONE
      }
    end

  fun fromXml (xmlDoc : Xml.document) : document =
    let
      val dtNode =
        case #doctype xmlDoc of
            SOME dt =>
              [DocDoctype {
                name = SOME (#name dt),
                publicId = #publicId dt,
                systemId = #systemId dt
              }]
          | NONE => []
      fun convProlog (Xml.PrologComment s) = SOME (DocComment s)
        | convProlog (Xml.PrologPI pi) = SOME (DocProcessingInstruction pi)
      val prologNodes = List.mapPartial convProlog (#prolog xmlDoc)
      val rootNode = [DocElement (fromXmlElement (#root xmlDoc))]
      fun convEpilog (Xml.PrologComment s) = SOME (DocComment s)
        | convEpilog (Xml.PrologPI pi) = SOME (DocProcessingInstruction pi)
      val epilogNodes = List.mapPartial convEpilog (#epilog xmlDoc)
    in
      {
        quirks = NoQuirks,
        encoding = WhatwgEncoding.Utf8,
        baseUri = #baseUri xmlDoc,
        nodes = dtNode @ prologNodes @ rootNode @ epilogNodes
      }
    end
end
