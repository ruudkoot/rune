(* Validating XML document and fragment combinators (docs/plans/lib/xml.md, M8). *)

(* Implements: XML_BUILD *)
structure XmlBuild :> XML_BUILD =
struct
  datatype attr_item =
      Attr of Xml.attribute
    | NsDecl of XmlStream.ns_decl

  fun fail code msg =
    raise XmlPos.XmlError {
      category = XmlPos.Serialization,
      code = code,
      message = msg,
      span = XmlPos.emptySpan,
      context = NONE
    }

  fun validateText s = XmlStreamCore.validateTextChars (XmlName.V1_1, s)

  fun uname localName =
    if XmlName.isNCName localName then
      {uri = NONE, localName = localName, prefix = NONE}
    else
      fail "BUILD-NAME" ("invalid local XML name '" ^ localName ^ "'")

  fun qname {uri, prefix, localName} =
    let
      val () =
        if not (XmlName.isNCName localName) then
          fail "BUILD-NAME" ("invalid NCName '" ^ localName ^ "'")
        else ()
      val () =
        case prefix of
          NONE => ()
        | SOME p =>
            if not (XmlName.isNCName p) then
              fail "BUILD-PREFIX" ("invalid namespace prefix '" ^ p ^ "'")
            else if p = "xmlns" then
              fail "BUILD-PREFIX" "prefix 'xmlns' is reserved"
            else if not (isSome uri) then
              fail "BUILD-PREFIX" ("prefixed QName '" ^ p ^ ":" ^ localName ^ "' requires a namespace URI")
            else ()
    in
      {uri = uri, localName = localName, prefix = prefix}
    end

  fun attrQ (q, v) =
    let
      val _ = XmlStreamCore.validateQName q
      val () =
        case #prefix q of
          SOME "xmlns" => fail "BUILD-PREFIX" "prefix 'xmlns' is reserved"
        | SOME p =>
            if not (isSome (#uri q)) then
              fail "BUILD-PREFIX" ("prefixed attribute '" ^ p ^ ":" ^ #localName q ^ "' requires a namespace URI")
            else ()
        | NONE => ()
      val () = validateText v
    in
      Attr {name = q, value = v, attrType = XmlDtd.CData, specified = true}
    end

  fun attr (name, v) = attrQ (uname name, v)

  fun xmlns uri =
    let
      val () = validateText uri
      val () =
        if uri = XmlName.xmlNamespace orelse uri = XmlName.xmlnsNamespace then
          fail "BUILD-NS" ("cannot bind default namespace to reserved URI '" ^ uri ^ "'")
        else ()
    in
      NsDecl {prefix = NONE, uri = uri}
    end

  fun xmlnsPrefix (p, uri) =
    let
      val () = validateText uri
      val () =
        if not (XmlName.isNCName p) then
          fail "BUILD-NS" ("invalid namespace prefix '" ^ p ^ "'")
        else if p = "xmlns" then
          fail "BUILD-NS" "prefix 'xmlns' must not be declared"
        else if p = "xml" andalso uri <> XmlName.xmlNamespace then
          fail "BUILD-NS" "prefix 'xml' may only bind to the XML namespace URI"
        else if p <> "xml" andalso (uri = XmlName.xmlNamespace orelse uri = XmlName.xmlnsNamespace) then
          fail "BUILD-NS" ("prefix '" ^ p ^ "' cannot bind to reserved URI '" ^ uri ^ "'")
        else ()
    in
      NsDecl {prefix = SOME p, uri = uri}
    end

  fun xmlAttr (localName, v, ty) =
    let
      val () = validateText v
      val q : XmlName.qname = {
        uri = SOME XmlName.xmlNamespace,
        localName = localName,
        prefix = SOME "xml"
      }
    in
      Attr {name = q, value = v, attrType = ty, specified = true}
    end

  fun xmlLang lang = xmlAttr ("lang", lang, XmlDtd.CData)
  fun xmlSpace preserve = xmlAttr ("space", if preserve then "preserve" else "default", XmlDtd.CData)
  fun xmlBase uri = xmlAttr ("base", uri, XmlDtd.CData)

  fun xmlId id =
    if XmlName.isNCName id then xmlAttr ("id", id, XmlDtd.Id)
    else fail "BUILD-XMLID" ("xml:id value '" ^ id ^ "' must be a valid NCName")

  fun frag (nodes : Xml.node list) : Xml.node list =
    let
      fun go ([], textRev, outRev) =
            let
              val out1 =
                case textRev of
                  [] => outRev
                | ts =>
                    let val s = String.concat (List.rev ts)
                    in if size s = 0 then outRev else Xml.Text s :: outRev end
            in
              List.rev out1
            end
        | go (Xml.Text s :: rest, textRev, outRev) =
            if size s = 0 then go (rest, textRev, outRev)
            else go (rest, s :: textRev, outRev)
        | go (n :: rest, textRev, outRev) =
            let
              val out1 =
                case textRev of
                  [] => outRev
                | ts =>
                    let val s = String.concat (List.rev ts)
                    in if size s = 0 then outRev else Xml.Text s :: outRev end
            in
              go (rest, [], n :: out1)
            end
    in
      go (nodes, [], [])
    end

  fun elQ (q : XmlName.qname) (items : attr_item list) (children : Xml.node list) : Xml.element =
    let
      val _ = XmlStreamCore.validateQName q
      val () =
        case #prefix q of
          SOME "xmlns" => fail "BUILD-PREFIX" "prefix 'xmlns' is reserved"
        | _ => ()
      fun split ([], nsRev, atRev, _, _) = (List.rev nsRev, List.rev atRev)
        | split (NsDecl d :: rest, nsRev, atRev, seenRaw, seenAtts) =
            let
              val rawKey =
                case #prefix d of
                  NONE => "xmlns"
                | SOME p => "xmlns:" ^ p
              val () =
                case XmlMap.find (seenRaw, rawKey) of
                  SOME _ => fail "BUILD-DUP-NS" ("duplicate namespace declaration '" ^ rawKey ^ "'")
                | NONE => ()
            in
              split (rest, d :: nsRev, atRev, XmlMap.insert (seenRaw, rawKey, ()), seenAtts)
            end
        | split (Attr a :: rest, nsRev, atRev, seenRaw, seenAtts) =
            let
              val aq = #name a
              val rawKey = XmlName.qualifiedName aq
              val () =
                case XmlMap.find (seenRaw, rawKey) of
                  SOME _ => fail "BUILD-DUP-ATTR" ("duplicate attribute '" ^ rawKey ^ "'")
                | NONE => ()
              val key =
                (case #uri aq of SOME u => "1:" ^ u | NONE => "0:") ^ "\000" ^ #localName aq
              val () =
                case XmlMap.find (seenAtts, key) of
                  SOME _ => fail "BUILD-DUP-ATTR" ("duplicate attribute '" ^ #localName aq ^ "'")
                | NONE => ()
            in
              split (rest, nsRev, a :: atRev, XmlMap.insert (seenRaw, rawKey, ()), XmlMap.insert (seenAtts, key, ()))
            end
      val (nsList, attList) = split (items, [], [], XmlMap.empty, XmlMap.empty)
    in
      {name = q, namespaces = nsList, attributes = attList, children = frag children}
    end

  fun el name items children = elQ (uname name) items children

  fun node e = Xml.Element e

  fun txt s = (validateText s; Xml.Text s)

  fun intText n =
    if n < 0 then
      (* Avoid overflow on Int.minInt by using IntInf *)
      let val s = IntInf.toString (IntInf.fromInt n)
      in
        if size s > 0 andalso String.sub (s, 0) = #"~" then
          Xml.Text ("-" ^ String.extract (s, 1, NONE))
        else Xml.Text s
      end
    else Xml.Text (Int.toString n)

  fun comment s =
    (XmlStreamCore.validateComment (XmlName.V1_0, s); Xml.Comment s)

  fun pi (target, data) =
    (XmlStreamCore.validatePI (XmlName.V1_0, target, data);
     Xml.PI {target = target, data = data})

  fun ns {prefix, uri} =
    let
      val d =
        case prefix of
          NONE => xmlns uri
        | SOME p => xmlnsPrefix (p, uri)
      fun mkQ localName =
        qname {uri = if size uri = 0 then NONE else SOME uri, prefix = prefix, localName = localName}
      fun mkEl localName items children = elQ (mkQ localName) items children
      fun mkNode localName items children = Xml.Element (mkEl localName items children)
      fun mkAttr (localName, v) =
        case prefix of
          NONE => attr (localName, v)
        | SOME _ => attrQ (mkQ localName, v)
    in
      {decl = d, qname = mkQ, el = mkEl, node = mkNode, attr = mkAttr}
    end

  fun doc root = {
    version = XmlName.V1_0,
    encoding = NONE,
    standalone = NONE,
    baseUri = NONE,
    prolog = [],
    doctype = NONE,
    root = root,
    epilog = []
  }

  fun docWith {version, standalone, prolog, doctype, epilog} root = {
    version = version,
    encoding = NONE,
    standalone = standalone,
    baseUri = NONE,
    prolog = prolog,
    doctype = doctype,
    root = root,
    epilog = epilog
  }
end
