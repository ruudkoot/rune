(* Bidirectional SGML <-> `lib/xml` bridge (`osx`-equivalent). *)
structure SgmlXml =
struct
  structure T = SgmlTypes
  structure M = SgmlModel

  type xml_bridge_config = {
    lowercaseNames : bool,
    mapSdataViaEntities : bool,
    sdataFallbackPI : bool
  }

  val defaultXmlBridgeConfig : xml_bridge_config = {
    lowercaseNames = true,
    mapSdataViaEntities = true,
    sdataFallbackPI = true
  }

  fun mapAttrType (at : SgmlDtd.attr_type) : XmlDtd.attr_type =
    case at of
      M.CData => XmlDtd.CData
    | M.Id => XmlDtd.Id
    | M.IdRef => XmlDtd.IdRef
    | M.IdRefs => XmlDtd.IdRefs
    | M.Entity => XmlDtd.Entity
    | M.Entities => XmlDtd.Entities
    | M.Nmtoken => XmlDtd.Nmtoken
    | M.Nmtokens => XmlDtd.Nmtokens
    | M.NotationAttr xs => XmlDtd.NotationAttr xs
    | M.NameTokenGroup xs => XmlDtd.Enumeration xs
    | _ => XmlDtd.CData

  fun unmapAttrType (at : XmlDtd.attr_type) : SgmlDtd.attr_type =
    case at of
      XmlDtd.CData => M.CData
    | XmlDtd.Id => M.Id
    | XmlDtd.IdRef => M.IdRef
    | XmlDtd.IdRefs => M.IdRefs
    | XmlDtd.Entity => M.Entity
    | XmlDtd.Entities => M.Entities
    | XmlDtd.Nmtoken => M.Nmtoken
    | XmlDtd.Nmtokens => M.Nmtokens
    | XmlDtd.NotationAttr xs => M.NotationAttr xs
    | XmlDtd.Enumeration xs => M.NameTokenGroup xs

  fun splitPI (s : string) : {target : string, data : string} =
    let
      val trimmed = Ascii.trimLeft s
      val ss = Substring.full trimmed
      val (t, rest) = Substring.splitl (fn c => not (Ascii.isSpace c)) ss
      val tStr = Substring.string t
      val dStr = Ascii.trimLeft (Substring.string rest)
    in
      if tStr = "" orelse Ascii.eqIgnoreCase (tStr, "xml") then
        {target = "sgml-pi", data = trimmed}
      else
        {target = tStr, data = dStr}
    end

  fun mapSdataName (entityName : string, text : string) : string option =
    let
      val stripped =
        if String.size text >= 2 andalso String.sub (text, 0) = #"["
           andalso String.sub (text, String.size text - 1) = #"]" then
          String.substring (text, 1, String.size text - 2)
        else text
    in
      case (if entityName <> "" then Entities.lookup entityName else NONE) of
        SOME u => SOME u
      | NONE => Entities.lookup stripped
    end

  fun toXml (cfg : xml_bridge_config) (T.DocumentRec doc : T.document) : Xml.document =
    let
      val foldCase =
        if #lowercaseNames cfg andalso #generalCaseFold (#naming (SgmlDecl.syntaxOf (#decl doc))) then
          Ascii.toLower
        else (fn s => s)

      fun mkQName s : XmlName.qname = {uri = NONE, prefix = NONE, localName = foldCase s}

      fun convElem (e : T.element) : Xml.element =
        let
          val attrs =
            List.map (fn (a : T.attribute) => {
              name = mkQName (#name a),
              value = #value a,
              attrType = mapAttrType (#attrType a),
              specified = #specified a
            }) (#attributes e)
          val rawKids = List.mapPartial convNode (#children e)
          (* Coalesce adjacent Xml.Text nodes in O(n) per XDM 3.1 invariant *)
          fun flushTxt ([], acc) = acc
            | flushTxt ([s], acc) = if s = "" then acc else Xml.Text s :: acc
            | flushTxt (partsRev, acc) = Xml.Text (String.concat (List.rev partsRev)) :: acc
          fun coalesce ([], txtRev, acc) = List.rev (flushTxt (txtRev, acc))
            | coalesce (Xml.Text "" :: rest, txtRev, acc) = coalesce (rest, txtRev, acc)
            | coalesce (Xml.Text a :: rest, txtRev, acc) = coalesce (rest, a :: txtRev, acc)
            | coalesce (x :: rest, txtRev, acc) = coalesce (rest, [], x :: flushTxt (txtRev, acc))
        in
          {
            name = mkQName (#gi e),
            namespaces = [],
            attributes = attrs,
            children = coalesce (rawKids, [], [])
          }
        end

      and convNode (n : T.node) : Xml.node option =
        case n of
          T.Element e => SOME (Xml.Element (convElem e))
        | T.Text "" => NONE
        | T.Text s => SOME (Xml.Text s)
        | T.Sdata {entityName, text} =>
            if #mapSdataViaEntities cfg then
              (case mapSdataName (entityName, text) of
                 SOME u => SOME (Xml.Text u)
               | NONE =>
                   if #sdataFallbackPI cfg then
                     SOME (Xml.PI {target = "sdata", data = entityName ^ " " ^ text})
                   else SOME (Xml.Text text))
            else if #sdataFallbackPI cfg then
              SOME (Xml.PI {target = "sdata", data = entityName ^ " " ^ text})
            else SOME (Xml.Text text)
        | T.ExternalData name =>
            SOME (Xml.PI {target = "sgml-entity", data = name})
        | T.Subdoc {doc = T.DocumentRec sr, ...} =>
            SOME (Xml.Element (convElem (#root sr)))
        | T.Comment s => SOME (Xml.Comment s)
        | T.PI s => SOME (Xml.PI (splitPI s))

      fun convProlog (T.PrologComment s) = Xml.PrologComment s
        | convProlog (T.PrologPI s) = Xml.PrologPI (splitPI s)
    in
      {
        version = XmlName.V1_0,
        encoding = NONE,
        standalone = NONE,
        baseUri = #baseUri doc,
        prolog = List.map convProlog (#prolog doc),
        doctype = NONE,
        root = convElem (#root doc),
        epilog = List.map convProlog (#epilog doc)
      }
    end

  fun fromXml (xdoc : Xml.document) : T.document =
    let
      fun qnameToGi (q : XmlName.qname) : string =
        case #prefix q of
          NONE => #localName q
        | SOME p => p ^ ":" ^ #localName q

      fun convElem (e : Xml.element) : T.element =
        let
          val nsAttrs =
            List.map (fn {prefix, uri} => {
              name = case prefix of NONE => "xmlns" | SOME p => "xmlns:" ^ p,
              value = uri,
              attrType = M.CData,
              specified = true
            }) (#namespaces e)
          val ownAttrs =
            List.map (fn a => {
              name = qnameToGi (#name a),
              value = #value a,
              attrType = unmapAttrType (#attrType a),
              specified = #specified a
            }) (#attributes e)
          val kids = List.mapPartial convNode (#children e)
        in
          {
            gi = qnameToGi (#name e),
            attributes = nsAttrs @ ownAttrs,
            linkAttributes = [],
            children = T.coalesceNodes kids,
            omittedStart = false,
            omittedEnd = false,
            included = false
          }
        end

      and convNode (n : Xml.node) : T.node option =
        case n of
          Xml.Element e => SOME (T.Element (convElem e))
        | Xml.Text "" => NONE
        | Xml.Text s => SOME (T.Text s)
        | Xml.Comment s => SOME (T.Comment s)
        | Xml.PI {target, data} =>
            SOME (T.PI (if data = "" then target else target ^ " " ^ data))
        | Xml.UnexpandedEntity nm => SOME (T.ExternalData nm)

      fun convProlog (Xml.PrologComment s) = T.PrologComment s
        | convProlog (Xml.PrologPI {target, data}) =
            T.PrologPI (if data = "" then target else target ^ " " ^ data)

      val root = convElem (#root xdoc)
    in
      T.DocumentRec {
        decl = SgmlDecl.xml10,
        encoding = SOME Encoding.Utf8,
        baseUri = #baseUri xdoc,
        prolog = List.map convProlog (#prolog xdoc),
        doctypeName = SOME (#gi root),
        publicId = Option.mapPartial #publicId (#doctype xdoc),
        systemId = Option.mapPartial #systemId (#doctype xdoc),
        dtd = SgmlDtd.empty,
        root = root,
        concur = [],
        epilog = List.map convProlog (#epilog xdoc),
        entityInventory = []
      }
    end
end
