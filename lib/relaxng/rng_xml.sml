(* ISO/IEC 19757-2 XML Syntax (.rng) stream/tree parser and serializer
   (docs/plans/lib/relaxng.md, M2).

   Implements: RNG_XML *)
structure RngXml :> RNG_XML =
struct
  structure A = RngAst

  fun fail (code : string, msg : string, sp : XmlPos.span option) : 'a =
    raise A.SchemaError {code = code, message = msg, span = sp}

  fun isXmlSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"

  fun isWhitespaceOnly (s : string) : bool =
    let
      val n = size s
      fun loop i = i >= n orelse (isXmlSpace (String.sub (s, i)) andalso loop (i + 1))
    in
      loop 0
    end

  fun trimXml (s : string) : string =
    let
      val n = size s
      fun left i = if i < n andalso isXmlSpace (String.sub (s, i)) then left (i + 1) else i
      fun right j = if j > 0 andalso isXmlSpace (String.sub (s, j - 1)) then right (j - 1) else j
      val i = left 0
      val j = right n
    in
      if i >= j then "" else String.substring (s, i, j - i)
    end

  val maxXmlAstDepth : int = 512

  (* ---- Internal spanned XML tree ---- *)

  datatype snode =
      SElem of selem
    | SText of string * XmlPos.span option

  withtype selem = {
    name : XmlName.qname,
    namespaces : (string option * string) list,
    attrs : (XmlName.qname * string) list,
    children : snode list,
    span : XmlPos.span option
  }

  fun elemFromXmlDepth (depth : int, e : Xml.element) : selem =
    if depth > maxXmlAstDepth then
      fail ("RNG-LIMIT-DEPTH", "XML schema element nesting depth exceeded (" ^ Int.toString maxXmlAstDepth ^ ")", NONE)
    else
      {
        name = #name e,
        namespaces = List.map (fn {prefix, uri} => (prefix, uri)) (#namespaces e),
        attrs = List.map (fn a => (#name a, #value a)) (#attributes e),
        children = List.mapPartial (fn n =>
          case n of
            Xml.Element ch => SOME (SElem (elemFromXmlDepth (depth + 1, ch)))
          | Xml.Text s => SOME (SText (s, NONE))
          | Xml.Comment _ => NONE
          | Xml.PI _ => NONE
          | Xml.UnexpandedEntity _ => NONE) (#children e),
        span = NONE
      }

  fun elemFromXml (e : Xml.element) : selem = elemFromXmlDepth (0, e)

  datatype raw_child =
      RawElem of selem
    | RawTextRev of string list * XmlPos.span option

  fun finalizeChildren (revItems : raw_child list) : snode list =
    let
      fun lp ([], acc) = acc
        | lp (RawElem el :: rest, acc) = lp (rest, SElem el :: acc)
        | lp (RawTextRev (chunksRev, sp) :: rest, acc) =
            lp (rest, SText (String.concat (List.rev chunksRev), sp) :: acc)
    in
      lp (revItems, [])
    end

  fun parseStreamTree (reader : XmlStream.reader) : selem =
    let
      type frame = {
        name : XmlName.qname,
        namespaces : (string option * string) list,
        attrs : (XmlName.qname * string) list,
        childrenRev : raw_child list,
        span : XmlPos.span option
      }
      fun loop (stack : frame list, rootOpt : selem option) : selem =
        case (XmlStream.next reader
              handle XmlPos.XmlError e =>
                fail ("RNG-XML-WF", XmlPos.formatError e, SOME (#span e))) of
          NONE =>
            (case rootOpt of
               SOME r => r
             | NONE => fail ("RNG-XML-EMPTY", "Empty XML schema document", NONE))
        | SOME (ev, sp) =>
            (case ev of
               XmlStream.StartElement {name, namespaces, attributes, empty = _} =>
                 let
                   val fr : frame = {
                     name = name,
                     namespaces = List.map (fn {prefix, uri} => (prefix, uri)) namespaces,
                     attrs = List.map (fn a => (#name a, #value a)) attributes,
                     childrenRev = [],
                     span = SOME sp
                   }
                 in
                   loop (fr :: stack, rootOpt)
                 end
             | XmlStream.EndElement _ =>
                 (case stack of
                    [] => fail ("RNG-XML-WF", "Unexpected end element", SOME sp)
                  | fr :: rest =>
                      let
                        val el : selem = {
                          name = #name fr,
                          namespaces = #namespaces fr,
                          attrs = #attrs fr,
                          children = finalizeChildren (#childrenRev fr),
                          span = #span fr
                        }
                      in
                        case rest of
                          [] => loop ([], SOME el)
                        | parent :: pRest =>
                            let
                              val parent' : frame = {
                                name = #name parent,
                                namespaces = #namespaces parent,
                                attrs = #attrs parent,
                                childrenRev = RawElem el :: #childrenRev parent,
                                span = #span parent
                              }
                            in
                              loop (parent' :: pRest, rootOpt)
                            end
                      end)
             | XmlStream.Characters {text, ...} =>
                 (case stack of
                    [] => loop ([], rootOpt)
                  | fr :: rest =>
                      let
                        val chRev =
                          case #childrenRev fr of
                            RawTextRev (chunks, psp) :: more => RawTextRev (text :: chunks, psp) :: more
                          | more => RawTextRev ([text], SOME sp) :: more
                        val fr' : frame = {
                          name = #name fr,
                          namespaces = #namespaces fr,
                          attrs = #attrs fr,
                          childrenRev = chRev,
                          span = #span fr
                        }
                      in
                        loop (fr' :: rest, rootOpt)
                      end)
             | _ => loop (stack, rootOpt))
    in
      loop ([], NONE)
    end

  (* ---- Namespace & xml:base scope tracking ---- *)

  fun mergeNamespaces (parent : (string option * string) list,
                       decls : (string option * string) list) : (string option * string) list =
    let
      fun apply ((k, u), acc) =
        let val filtered = List.filter (fn (k', _) => k' <> k) acc
        in if u = "" then filtered else (k, u) :: filtered end
    in
      List.foldl apply parent decls
    end

  val initialNamespaces : (string option * string) list =
    [(SOME "xml", XmlName.xmlNamespace)]

  fun resolveBaseUri (parentBase : string option, xmlBaseOpt : string option) : string option =
    case xmlBaseOpt of
      NONE => parentBase
    | SOME rel =>
        (case parentBase of
           NONE => SOME rel
         | SOME base =>
             (SOME (Uri.toString (Uri.resolve {
                base = Uri.parse (Uri.Rfc3987, base),
                reference = Uri.parse (Uri.Rfc3987, rel)
              }))
              handle Uri.InvalidUri _ => SOME rel))

  fun isRngElem (el : selem) : bool =
    #uri (#name el) = SOME A.rngNamespace

  (* ---- Foreign annotation node conversion ---- *)

  fun toAnnNode (el : selem) : A.annotation_node =
    let
      val attrs = List.map (fn (q, v) => {name = q, value = v}) (#attrs el)
      val children = List.map (fn n =>
        case n of
          SElem c => toAnnNode c
        | SText (s, _) => A.AnnText s) (#children el)
    in
      A.AnnElement {name = #name el, attrs = attrs, children = children}
    end

  fun textContentOf (el : selem) : string =
    let
      fun collect (SElem c, acc) = List.foldl collect acc (#children c)
        | collect (SText (s, _), acc) = s :: acc
    in
      String.concat (List.rev (List.foldl collect [] (#children el)))
    end

  (* ---- Common attribute inspection & validation ---- *)

  fun parseCommonAttrs (el : selem, allowedUnqual : string list, parentBase : string option)
      : {
          unqual : (string * string) list,
          ns : string option,
          datatypeLibrary : string option,
          baseUri : string option,
          foreignAttrs : A.annotation_attr list
        } =
    let
      val nsRef = ref (NONE : string option)
      val dtRef = ref (NONE : string option)
      val xmlBaseRef = ref (NONE : string option)
      val unqualRev = ref ([] : (string * string) list)
      val foreignRev = ref ([] : A.annotation_attr list)
      fun checkOne (q : XmlName.qname, v : string) =
        case #uri q of
          NONE =>
            let val loc = #localName q
            in
              if loc = "ns" then nsRef := SOME v
              else if loc = "datatypeLibrary" then dtRef := SOME v
              else if List.exists (fn a => a = loc) allowedUnqual then
                unqualRev := (loc, v) :: !unqualRev
              else
                fail ("RNG-XML-ATTR",
                  "Illegal attribute '" ^ loc ^ "' on <" ^ #localName (#name el) ^ ">",
                  #span el)
            end
        | SOME u =>
            if u = A.rngNamespace then
              fail ("RNG-XML-ATTR",
                "Foreign attribute must not be in RELAX NG namespace: " ^ #localName q,
                #span el)
            else if u = XmlName.xmlNamespace andalso #localName q = "base" then
              (xmlBaseRef := SOME v;
               foreignRev := {name = q, value = v} :: !foreignRev)
            else
              foreignRev := {name = q, value = v} :: !foreignRev
      val () = List.app checkOne (#attrs el)
    in
      {
        unqual = List.rev (!unqualRev),
        ns = !nsRef,
        datatypeLibrary = !dtRef,
        baseUri = resolveBaseUri (parentBase, !xmlBaseRef),
        foreignAttrs = List.rev (!foreignRev)
      }
    end

  fun findAttr (attrs : (string * string) list, name : string) : string option =
    case List.find (fn (k, _) => k = name) attrs of
      SOME (_, v) => SOME v
    | NONE => NONE

  fun reqAttr (attrs : (string * string) list, name : string, elemName : string, sp : XmlPos.span option) : string =
    case findAttr (attrs, name) of
      SOME v => v
    | NONE => fail ("RNG-XML-ATTR", "Missing required attribute '" ^ name ^ "' on <" ^ elemName ^ ">", sp)

  fun parseCombine (vOpt : string option, sp : XmlPos.span option) : A.combine option =
    case vOpt of
      NONE => NONE
    | SOME raw =>
        (case trimXml raw of
           "choice" => SOME A.CombineChoice
         | "interleave" => SOME A.CombineInterleave
         | other => fail ("RNG-XML-COMBINE", "Invalid combine attribute value '" ^ other ^ "'", sp))

  (* Partition children of an ordinary RELAX NG element (rejecting non-whitespace text,
     collecting a:documentation and other foreign elements). *)
  fun splitChildren (el : selem) : {rngElems : selem list, docs : string list, foreignElems : A.annotation_node list} =
    let
      val rngRev = ref ([] : selem list)
      val docsRev = ref ([] : string list)
      val foreignRev = ref ([] : A.annotation_node list)
      fun visit (SText (s, tsp)) =
            if isWhitespaceOnly s then ()
            else fail ("RNG-XML-TEXT",
                   "Unexpected character content in <" ^ #localName (#name el) ^ ">",
                   case tsp of SOME _ => tsp | NONE => #span el)
        | visit (SElem c) =
            if isRngElem c then rngRev := c :: !rngRev
            else if #uri (#name c) = SOME A.compatNamespace andalso #localName (#name c) = "documentation" then
              docsRev := textContentOf c :: !docsRev
            else
              foreignRev := toAnnNode c :: !foreignRev
      val () = List.app visit (#children el)
    in
      {
        rngElems = List.rev (!rngRev),
        docs = List.rev (!docsRev),
        foreignElems = List.rev (!foreignRev)
      }
    end

  (* Read pure text content (for <name>, <value>, <param>): forbid ALL child elements! *)
  fun parseTextOnly (el : selem, elemName : string) : string =
    let
      val partsRev = ref ([] : string list)
      fun visit (SText (s, _)) = partsRev := s :: !partsRev
        | visit (SElem c) =
            fail ("RNG-XML-CHILD",
              "<" ^ elemName ^ "> cannot contain child element <" ^ #localName (#name c) ^ ">",
              #span c)
      val () = List.app visit (#children el)
    in
      String.concat (List.rev (!partsRev))
    end

  fun mkMeta (ca : {unqual : (string * string) list, ns : string option, datatypeLibrary : string option,
                    baseUri : string option, foreignAttrs : A.annotation_attr list},
              docs : string list, foreignElems : A.annotation_node list, sp : XmlPos.span option) : A.meta =
    {
      ns = #ns ca,
      datatypeLibrary = #datatypeLibrary ca,
      baseUri = #baseUri ca,
      ann = {
        docComments = docs,
        attrs = #foreignAttrs ca,
        elems = foreignElems,
        followElems = []
      },
      span = sp
    }

  (* ---- Recursive Name Class, Pattern, and Grammar Content Parsers ---- *)

  fun parseNameClass (inScopeParent : (string option * string) list,
                      parentBase : string option,
                      el : selem) : A.name_class =
    let
      val () =
        if isRngElem el then ()
        else fail ("RNG-XML-NC", "Expected RELAX NG name class element", #span el)
      val loc = #localName (#name el)
      val inScope = mergeNamespaces (inScopeParent, #namespaces el)
    in
      case loc of
        "name" =>
          let
            val ca = parseCommonAttrs (el, [], parentBase)
            val txt = trimXml (parseTextOnly (el, "name"))
            val m = mkMeta (ca, [], [], #span el)
          in
            A.NcName {qnameRaw = txt, inScopeNs = inScope, fromAttrShorthand = false, meta = m}
          end
      | "anyName" =>
          let
            val ca = parseCommonAttrs (el, [], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val m = mkMeta (ca, docs, foreignElems, #span el)
            val exc = parseNameClassExcept (inScope, #baseUri ca, rngElems, "anyName", #span el)
          in
            A.NcAnyName {except = exc, meta = m}
          end
      | "nsName" =>
          let
            val ca = parseCommonAttrs (el, [], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val m = mkMeta (ca, docs, foreignElems, #span el)
            val exc = parseNameClassExcept (inScope, #baseUri ca, rngElems, "nsName", #span el)
          in
            A.NcNsName {except = exc, meta = m}
          end
      | "choice" =>
          let
            val ca = parseCommonAttrs (el, [], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val m = mkMeta (ca, docs, foreignElems, #span el)
            val () =
              if null rngElems then
                fail ("RNG-XML-NC", "Name class <choice> requires at least one child name class", #span el)
              else ()
            val ncs = List.map (fn c => parseNameClass (inScope, #baseUri ca, c)) rngElems
          in
            A.NcChoice (ncs, m)
          end
      | other =>
          fail ("RNG-XML-NC", "Unexpected element <" ^ other ^ "> in name class", #span el)
    end

  and parseNameClassExcept (inScope, baseUri, rngElems : selem list, parentName : string, sp)
      : A.name_class option =
    case rngElems of
      [] => NONE
    | [excEl] =>
        if #localName (#name excEl) <> "except" then
          fail ("RNG-XML-NC", "Expected <except> inside <" ^ parentName ^ ">, got <" ^ #localName (#name excEl) ^ ">", #span excEl)
        else
          let
            val excInScope = mergeNamespaces (inScope, #namespaces excEl)
            val ca = parseCommonAttrs (excEl, [], baseUri)
            val {rngElems = inner, docs, foreignElems} = splitChildren excEl
            val m = mkMeta (ca, docs, foreignElems, #span excEl)
            val () =
              if null inner then
                fail ("RNG-XML-NC", "<except> inside <" ^ parentName ^ "> requires at least one name class", #span excEl)
              else ()
            val ncs = List.map (fn c => parseNameClass (excInScope, #baseUri ca, c)) inner
          in
            case ncs of
              [single] =>
                (* Preserve except's own ns/meta if set by wrapping in NcChoice [single] *)
                if isSome (#ns ca) orelse isSome (#datatypeLibrary ca) then
                  SOME (A.NcChoice ([single], m))
                else SOME single
            | many => SOME (A.NcChoice (many, m))
          end
    | _ :: extra :: _ =>
        fail ("RNG-XML-NC", "<" ^ parentName ^ "> may contain at most one <except> element", #span extra)

  fun parsePattern (inScopeParent : (string option * string) list,
                    parentBase : string option,
                    el : selem) : A.pattern =
    let
      val () =
        if isRngElem el then ()
        else fail ("RNG-XML-PAT", "Expected RELAX NG pattern element, got <" ^ #localName (#name el) ^ ">", #span el)
      val loc = #localName (#name el)
      val inScope = mergeNamespaces (inScopeParent, #namespaces el)
    in
      case loc of
        "element" =>
          let
            val ca = parseCommonAttrs (el, ["name"], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val m = mkMeta (ca, docs, foreignElems, #span el)
            val (nc, bodyElems) =
              case findAttr (#unqual ca, "name") of
                SOME qraw =>
                  let
                    val ncMeta : A.meta = {
                      ns = NONE, datatypeLibrary = NONE, baseUri = #baseUri ca,
                      ann = A.emptyAnnotations, span = #span el
                    }
                    val nc = A.NcName {
                      qnameRaw = trimXml qraw, inScopeNs = inScope,
                      fromAttrShorthand = false, meta = ncMeta
                    }
                  in
                    (nc, rngElems)
                  end
              | NONE =>
                  (case rngElems of
                     [] => fail ("RNG-XML-ELEM", "<element> requires a name attribute or child name class", #span el)
                   | ncEl :: rest => (parseNameClass (inScope, #baseUri ca, ncEl), rest))
            val () =
              if null bodyElems then
                fail ("RNG-XML-ELEM", "<element> requires at least one content pattern", #span el)
              else ()
            val body = List.map (fn c => parsePattern (inScope, #baseUri ca, c)) bodyElems
          in
            A.PElement {nameClass = nc, body = body, meta = m}
          end
      | "attribute" =>
          let
            val ca = parseCommonAttrs (el, ["name"], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val m = mkMeta (ca, docs, foreignElems, #span el)
            val (nc, bodyElems) =
              case findAttr (#unqual ca, "name") of
                SOME qraw =>
                  let
                    val ncMeta : A.meta = {
                      ns = NONE, datatypeLibrary = NONE, baseUri = #baseUri ca,
                      ann = A.emptyAnnotations, span = #span el
                    }
                    val nc = A.NcName {
                      qnameRaw = trimXml qraw, inScopeNs = inScope,
                      fromAttrShorthand = not (isSome (#ns ca)), meta = ncMeta
                    }
                  in
                    (nc, rngElems)
                  end
              | NONE =>
                  (case rngElems of
                     [] => fail ("RNG-XML-ATTR", "<attribute> requires a name attribute or child name class", #span el)
                   | ncEl :: rest => (parseNameClass (inScope, #baseUri ca, ncEl), rest))
            val bodyOpt =
              case bodyElems of
                [] => NONE
              | [pEl] => SOME (parsePattern (inScope, #baseUri ca, pEl))
              | _ :: extra :: _ =>
                  fail ("RNG-XML-ATTR", "<attribute> may contain at most one pattern", #span extra)
          in
            A.PAttribute {nameClass = nc, body = bodyOpt, meta = m}
          end
      | "group" => parseMultiPat (inScope, parentBase, el, "group", A.PGroup)
      | "interleave" => parseMultiPat (inScope, parentBase, el, "interleave", A.PInterleave)
      | "choice" => parseMultiPat (inScope, parentBase, el, "choice", A.PChoice)
      | "optional" => parseMultiPat (inScope, parentBase, el, "optional", A.POptional)
      | "zeroOrMore" => parseMultiPat (inScope, parentBase, el, "zeroOrMore", A.PZeroOrMore)
      | "oneOrMore" => parseMultiPat (inScope, parentBase, el, "oneOrMore", A.POneOrMore)
      | "list" => parseMultiPat (inScope, parentBase, el, "list", A.PList)
      | "mixed" => parseMultiPat (inScope, parentBase, el, "mixed", A.PMixed)
      | "ref" =>
          let
            val ca = parseCommonAttrs (el, ["name"], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val () =
              if null rngElems then ()
              else fail ("RNG-XML-CHILD", "<ref> cannot contain RELAX NG child elements", #span (hd rngElems))
            val name = trimXml (reqAttr (#unqual ca, "name", "ref", #span el))
          in
            A.PRef {name = name, meta = mkMeta (ca, docs, foreignElems, #span el)}
          end
      | "parentRef" =>
          let
            val ca = parseCommonAttrs (el, ["name"], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val () =
              if null rngElems then ()
              else fail ("RNG-XML-CHILD", "<parentRef> cannot contain RELAX NG child elements", #span (hd rngElems))
            val name = trimXml (reqAttr (#unqual ca, "name", "parentRef", #span el))
          in
            A.PParentRef {name = name, meta = mkMeta (ca, docs, foreignElems, #span el)}
          end
      | "empty" =>
          let
            val ca = parseCommonAttrs (el, [], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val () =
              if null rngElems then ()
              else fail ("RNG-XML-CHILD", "<empty> cannot contain RELAX NG child elements", #span (hd rngElems))
          in
            A.PEmpty (mkMeta (ca, docs, foreignElems, #span el))
          end
      | "text" =>
          let
            val ca = parseCommonAttrs (el, [], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val () =
              if null rngElems then ()
              else fail ("RNG-XML-CHILD", "<text> cannot contain RELAX NG child elements", #span (hd rngElems))
          in
            A.PText (mkMeta (ca, docs, foreignElems, #span el))
          end
      | "notAllowed" =>
          let
            val ca = parseCommonAttrs (el, [], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val () =
              if null rngElems then ()
              else fail ("RNG-XML-CHILD", "<notAllowed> cannot contain RELAX NG child elements", #span (hd rngElems))
          in
            A.PNotAllowed (mkMeta (ca, docs, foreignElems, #span el))
          end
      | "value" =>
          let
            val ca = parseCommonAttrs (el, ["type"], parentBase)
            val txt = parseTextOnly (el, "value")
            val tyOpt = Option.map trimXml (findAttr (#unqual ca, "type"))
            val m = mkMeta (ca, [], [], #span el)
          in
            A.PValue {typeName = tyOpt, value = txt, inScopeNs = inScope, meta = m}
          end
      | "data" =>
          let
            val ca = parseCommonAttrs (el, ["type"], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val tyName = trimXml (reqAttr (#unqual ca, "type", "data", #span el))
            val m = mkMeta (ca, docs, foreignElems, #span el)
            fun parseDataChildren ([], paramsRev, excOpt) = (List.rev paramsRev, excOpt)
              | parseDataChildren (ch :: rest, paramsRev, excOpt) =
                  case #localName (#name ch) of
                    "param" =>
                      if isSome excOpt then
                        fail ("RNG-XML-DATA", "<param> cannot appear after <except> inside <data>", #span ch)
                      else
                        let
                          val pca = parseCommonAttrs (ch, ["name"], #baseUri ca)
                          val pname = trimXml (reqAttr (#unqual pca, "name", "param", #span ch))
                          val pval = parseTextOnly (ch, "param")
                          val pm = mkMeta (pca, [], [], #span ch)
                        in
                          parseDataChildren (rest, (pname, pval, pm) :: paramsRev, NONE)
                        end
                  | "except" =>
                      if isSome excOpt then
                        fail ("RNG-XML-DATA", "<data> may contain at most one <except>", #span ch)
                      else
                        let
                          val excInScope = mergeNamespaces (inScope, #namespaces ch)
                          val eca = parseCommonAttrs (ch, [], #baseUri ca)
                          val {rngElems = inner, docs = edocs, foreignElems = efor} = splitChildren ch
                          val em = mkMeta (eca, edocs, efor, #span ch)
                          val () =
                            if null inner then
                              fail ("RNG-XML-DATA", "<except> inside <data> requires at least one pattern", #span ch)
                            else ()
                          val pats = List.map (fn p => parsePattern (excInScope, #baseUri eca, p)) inner
                          val excPat =
                            case pats of
                              [single] =>
                                if isSome (#ns eca) orelse isSome (#datatypeLibrary eca) then
                                  A.PChoice ([single], em)
                                else single
                            | many => A.PChoice (many, em)
                        in
                          parseDataChildren (rest, paramsRev, SOME excPat)
                        end
                  | other =>
                      fail ("RNG-XML-DATA", "Unexpected element <" ^ other ^ "> inside <data>", #span ch)
            val (params, excOpt) = parseDataChildren (rngElems, [], NONE)
          in
            A.PData {typeName = tyName, params = params, except = excOpt, inScopeNs = inScope, meta = m}
          end
      | "externalRef" =>
          let
            val ca = parseCommonAttrs (el, ["href"], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val () =
              if null rngElems then ()
              else fail ("RNG-XML-CHILD", "<externalRef> cannot contain RELAX NG child elements", #span (hd rngElems))
            val href = trimXml (reqAttr (#unqual ca, "href", "externalRef", #span el))
          in
            A.PExternalRef {href = href, meta = mkMeta (ca, docs, foreignElems, #span el)}
          end
      | "grammar" =>
          let
            val ca = parseCommonAttrs (el, [], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val comps = List.map (fn c => parseGrammarContent (inScope, #baseUri ca, false, c)) rngElems
          in
            A.PGrammar {components = comps, meta = mkMeta (ca, docs, foreignElems, #span el)}
          end
      | other =>
          fail ("RNG-XML-PAT", "Unexpected RELAX NG element <" ^ other ^ "> where pattern expected", #span el)
    end

  and parseMultiPat (inScope, parentBase, el : selem, elemName : string,
                     ctor : A.pattern list * A.meta -> A.pattern) : A.pattern =
    let
      val ca = parseCommonAttrs (el, [], parentBase)
      val {rngElems, docs, foreignElems} = splitChildren el
      val () =
        if null rngElems then
          fail ("RNG-XML-PAT", "<" ^ elemName ^ "> requires at least one child pattern", #span el)
        else ()
      val pats = List.map (fn c => parsePattern (inScope, #baseUri ca, c)) rngElems
    in
      ctor (pats, mkMeta (ca, docs, foreignElems, #span el))
    end

  and parseGrammarContent (inScopeParent : (string option * string) list,
                           parentBase : string option,
                           inInclude : bool,
                           el : selem) : A.grammar_content =
    let
      val () =
        if isRngElem el then ()
        else fail ("RNG-XML-GRAM", "Expected RELAX NG grammar component", #span el)
      val loc = #localName (#name el)
      val inScope = mergeNamespaces (inScopeParent, #namespaces el)
    in
      case loc of
        "start" =>
          let
            val ca = parseCommonAttrs (el, ["combine"], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val comb = parseCombine (findAttr (#unqual ca, "combine"), #span el)
            val body =
              case rngElems of
                [pEl] => parsePattern (inScope, #baseUri ca, pEl)
              | [] => fail ("RNG-XML-START", "<start> requires exactly one child pattern", #span el)
              | _ :: extra :: _ => fail ("RNG-XML-START", "<start> must contain at most one pattern", #span extra)
          in
            A.GStart {combine = comb, body = body, meta = mkMeta (ca, docs, foreignElems, #span el)}
          end
      | "define" =>
          let
            val ca = parseCommonAttrs (el, ["name", "combine"], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val name = trimXml (reqAttr (#unqual ca, "name", "define", #span el))
            val comb = parseCombine (findAttr (#unqual ca, "combine"), #span el)
            val () =
              if null rngElems then
                fail ("RNG-XML-DEF", "<define name=\"" ^ name ^ "\"> requires at least one child pattern", #span el)
              else ()
            val body = List.map (fn c => parsePattern (inScope, #baseUri ca, c)) rngElems
          in
            A.GDefine {name = name, combine = comb, body = body, meta = mkMeta (ca, docs, foreignElems, #span el)}
          end
      | "div" =>
          let
            val ca = parseCommonAttrs (el, [], parentBase)
            val {rngElems, docs, foreignElems} = splitChildren el
            val comps = List.map (fn c => parseGrammarContent (inScope, #baseUri ca, inInclude, c)) rngElems
          in
            A.GDiv {components = comps, meta = mkMeta (ca, docs, foreignElems, #span el)}
          end
      | "include" =>
          if inInclude then
            fail ("RNG-XML-INC", "<include> cannot be nested inside <include>", #span el)
          else
            let
              val ca = parseCommonAttrs (el, ["href"], parentBase)
              val {rngElems, docs, foreignElems} = splitChildren el
              val href = trimXml (reqAttr (#unqual ca, "href", "include", #span el))
              val overrides = List.map (fn c => parseGrammarContent (inScope, #baseUri ca, true, c)) rngElems
            in
              A.GInclude {href = href, overrides = overrides, meta = mkMeta (ca, docs, foreignElems, #span el)}
            end
      | other =>
          fail ("RNG-XML-GRAM", "Unexpected element <" ^ other ^ "> in grammar content", #span el)
    end

  fun buildSchemaDoc (baseUri : string option, root : selem) : A.schema_doc =
    let
      val pat = parsePattern (initialNamespaces, baseUri, root)
      val nsList =
        List.mapPartial (fn (SOME p, u) =>
          if p = "xml" orelse u = A.rngNamespace then NONE else SOME (p, u)
        | (NONE, _) => NONE) (#namespaces root)
      val dtList =
        case #datatypeLibrary (A.patternMeta pat) of
          SOME u => if u = XsdDatatypes.datatypesUri then [("xsd", u)] else []
        | NONE => []
    in
      {
        defaultNs = #ns (A.patternMeta pat),
        namespaces = nsList,
        datatypes = dtList,
        baseUri = baseUri,
        pattern = pat
      }
    end

  fun parseDocument (doc : Xml.document) : A.schema_doc =
    buildSchemaDoc (#baseUri doc, elemFromXml (#root doc))

  fun parseStream {baseUri : string option} (reader : XmlStream.reader) : A.schema_doc =
    buildSchemaDoc (baseUri, parseStreamTree reader)

  fun parseString (s : string) : A.schema_doc =
    parseStream {baseUri = NONE} (XmlStream.fromString XmlConfig.default s)

  fun parseFile (path : string) : A.schema_doc =
    let
      val () =
        case #maxInputBytes (XmlConfig.limitsOf XmlConfig.default) of
          NONE => ()
        | SOME lim =>
            let val fszOpt = (SOME (OS.FileSys.fileSize path)) handle OS.SysErr _ => NONE
            in
              case fszOpt of
                SOME sz =>
                  if Position.> (sz, Position.fromInt lim) then
                    fail ("RNG-LIMIT-SIZE", "RELAX NG schema file exceeds maxInputBytes", NONE)
                  else ()
              | NONE => ()
            end
      val bv = FileIo.readBytes path
        handle IO.Io {name, ...} => fail ("RNG-IO", "Cannot open RELAX NG file '" ^ name ^ "'", NONE)
             | OS.SysErr (msg, _) => fail ("RNG-IO", "Cannot open RELAX NG file '" ^ path ^ "': " ^ msg, NONE)
      val absPath = (OS.FileSys.fullPath path) handle OS.SysErr _ => path
      val bu = SOME ("file://" ^ absPath)
      val cfg = XmlConfig.withBaseUri bu XmlConfig.default
    in
      parseStream {baseUri = bu} (XmlStream.fromBytes cfg bv)
    end

  (* ---- Serializer: RngAst.schema_doc -> Xml.document ---- *)

  fun rngQ (loc : string) : XmlName.qname =
    {uri = SOME A.rngNamespace, localName = loc, prefix = NONE}

  fun plainAttr (k : string, v : string) : Xml.attribute =
    {name = {uri = NONE, localName = k, prefix = NONE}, value = v, attrType = XmlDtd.CData, specified = true}

  fun annAttrToXml (a : A.annotation_attr) : Xml.attribute =
    {name = #name a, value = #value a, attrType = XmlDtd.CData, specified = true}

  fun annNodeToXml (n : A.annotation_node) : Xml.node =
    case n of
      A.AnnText s => Xml.Text s
    | A.AnnElement {name, attrs, children} =>
        Xml.Element {
          name = name,
          namespaces = [],
          attributes = List.map annAttrToXml attrs,
          children = List.map annNodeToXml children
        }

  fun docNodesOf (ann : A.annotations) : Xml.node list =
    List.map (fn txt =>
      Xml.Element {
        name = {uri = SOME A.compatNamespace, localName = "documentation", prefix = SOME "a"},
        namespaces = [],
        attributes = [],
        children = if txt = "" then [] else [Xml.Text txt]
      }) (#docComments ann)

  fun metaAttrs (m : A.meta, extra : Xml.attribute list) : Xml.attribute list =
    let
      val nsA = case #ns m of SOME u => [plainAttr ("ns", u)] | NONE => []
      val dtA = case #datatypeLibrary m of SOME u => [plainAttr ("datatypeLibrary", u)] | NONE => []
      val forA = List.map annAttrToXml (#attrs (#ann m))
    in
      extra @ nsA @ dtA @ forA
    end

  fun metaAnnElems (m : A.meta) : Xml.node list =
    docNodesOf (#ann m) @ List.map annNodeToXml (#elems (#ann m)) @ List.map annNodeToXml (#followElems (#ann m))

  fun mkRngElem (loc : string, m : A.meta, extraAttrs : Xml.attribute list, children : Xml.node list) : Xml.element =
    {
      name = rngQ loc,
      namespaces = [],
      attributes = metaAttrs (m, extraAttrs),
      children = metaAnnElems m @ children
    }

  fun ncToXml (nc : A.name_class) : Xml.element =
    case nc of
      A.NcName {qnameRaw, fromAttrShorthand, meta, ...} =>
        let
          val hasColon = CharVector.exists (fn c => c = #":") qnameRaw
          val extraNs =
            if fromAttrShorthand andalso not hasColon andalso not (isSome (#ns meta)) then
              [plainAttr ("ns", "")]
            else []
        in
          {
            name = rngQ "name",
            namespaces = [],
            attributes = metaAttrs (meta, extraNs),
            children = if qnameRaw = "" then [] else [Xml.Text qnameRaw]
          }
        end
    | A.NcAnyName {except, meta} =>
        let
          val ch =
            case except of
              NONE => []
            | SOME e => [Xml.Element (mkRngElem ("except", A.emptyMeta, [], [Xml.Element (ncToXml e)]))]
        in
          mkRngElem ("anyName", meta, [], ch)
        end
    | A.NcNsName {except, meta} =>
        let
          val ch =
            case except of
              NONE => []
            | SOME e => [Xml.Element (mkRngElem ("except", A.emptyMeta, [], [Xml.Element (ncToXml e)]))]
        in
          mkRngElem ("nsName", meta, [], ch)
        end
    | A.NcChoice (ncs, meta) =>
        mkRngElem ("choice", meta, [], List.map (Xml.Element o ncToXml) ncs)

  fun combineAttr (NONE) = []
    | combineAttr (SOME A.CombineChoice) = [plainAttr ("combine", "choice")]
    | combineAttr (SOME A.CombineInterleave) = [plainAttr ("combine", "interleave")]

  fun patToXml (p : A.pattern) : Xml.element =
    case p of
      A.PElement {nameClass, body, meta} =>
        mkRngElem ("element", meta, [],
          Xml.Element (ncToXml nameClass) :: List.map (Xml.Element o patToXml) body)
    | A.PAttribute {nameClass, body, meta} =>
        let
          val bodyNodes = case body of NONE => [] | SOME b => [Xml.Element (patToXml b)]
        in
          mkRngElem ("attribute", meta, [], Xml.Element (ncToXml nameClass) :: bodyNodes)
        end
    | A.PGroup (ps, m) => mkRngElem ("group", m, [], List.map (Xml.Element o patToXml) ps)
    | A.PInterleave (ps, m) => mkRngElem ("interleave", m, [], List.map (Xml.Element o patToXml) ps)
    | A.PChoice (ps, m) => mkRngElem ("choice", m, [], List.map (Xml.Element o patToXml) ps)
    | A.POptional (ps, m) => mkRngElem ("optional", m, [], List.map (Xml.Element o patToXml) ps)
    | A.PZeroOrMore (ps, m) => mkRngElem ("zeroOrMore", m, [], List.map (Xml.Element o patToXml) ps)
    | A.POneOrMore (ps, m) => mkRngElem ("oneOrMore", m, [], List.map (Xml.Element o patToXml) ps)
    | A.PList (ps, m) => mkRngElem ("list", m, [], List.map (Xml.Element o patToXml) ps)
    | A.PMixed (ps, m) => mkRngElem ("mixed", m, [], List.map (Xml.Element o patToXml) ps)
    | A.PRef {name, meta} => mkRngElem ("ref", meta, [plainAttr ("name", name)], [])
    | A.PParentRef {name, meta} => mkRngElem ("parentRef", meta, [plainAttr ("name", name)], [])
    | A.PEmpty m => mkRngElem ("empty", m, [], [])
    | A.PText m => mkRngElem ("text", m, [], [])
    | A.PNotAllowed m => mkRngElem ("notAllowed", m, [], [])
    | A.PValue {typeName, value, meta, ...} =>
        let
          val tyA = case typeName of SOME t => [plainAttr ("type", t)] | NONE => []
        in
          {
            name = rngQ "value",
            namespaces = [],
            attributes = metaAttrs (meta, tyA),
            children = if value = "" then [] else [Xml.Text value]
          }
        end
    | A.PData {typeName, params, except, meta, ...} =>
        let
          val pNodes = List.map (fn (pn, pv, pm) =>
            Xml.Element {
              name = rngQ "param",
              namespaces = [],
              attributes = metaAttrs (pm, [plainAttr ("name", pn)]),
              children = if pv = "" then [] else [Xml.Text pv]
            }) params
          val excNodes =
            case except of
              NONE => []
            | SOME ep => [Xml.Element (mkRngElem ("except", A.emptyMeta, [], [Xml.Element (patToXml ep)]))]
        in
          mkRngElem ("data", meta, [plainAttr ("type", typeName)], pNodes @ excNodes)
        end
    | A.PExternalRef {href, meta} => mkRngElem ("externalRef", meta, [plainAttr ("href", href)], [])
    | A.PGrammar {components, meta} =>
        mkRngElem ("grammar", meta, [], List.map (Xml.Element o gramToXml) components)

  and gramToXml (g : A.grammar_content) : Xml.element =
    case g of
      A.GStart {combine, body, meta} =>
        mkRngElem ("start", meta, combineAttr combine, [Xml.Element (patToXml body)])
    | A.GDefine {name, combine, body, meta} =>
        mkRngElem ("define", meta, plainAttr ("name", name) :: combineAttr combine,
          List.map (Xml.Element o patToXml) body)
    | A.GDiv {components, meta} =>
        mkRngElem ("div", meta, [], List.map (Xml.Element o gramToXml) components)
    | A.GInclude {href, overrides, meta} =>
        mkRngElem ("include", meta, [plainAttr ("href", href)], List.map (Xml.Element o gramToXml) overrides)

  (* Collect any non-RNG namespace prefixes referenced by annotations or QNames so root declares them. *)
  fun collectNeededNs (doc : A.schema_doc, rootElem : Xml.element) : XmlStream.ns_decl list =
    let
      val seen = ref StringMap.empty
      fun add (p, u) =
        if p = "xml" orelse p = "" orelse u = "" then ()
        else case StringMap.find (!seen, p) of
               SOME _ => ()
             | NONE => seen := StringMap.insert (!seen, p, u)
      val () = List.app add (#namespaces doc)
      fun scanQ (q : XmlName.qname) =
        case (#prefix q, #uri q) of
          (SOME p, SOME u) => add (p, u)
        | _ => ()
      fun scanElem (e : Xml.element) =
        (scanQ (#name e);
         List.app (fn a => scanQ (#name a)) (#attributes e);
         List.app (fn Xml.Element c => scanElem c | _ => ()) (#children e))
      val () = scanElem rootElem
      val extras = List.map (fn (p, u) => {prefix = SOME p, uri = u}) (StringMap.toList (!seen))
    in
      {prefix = NONE, uri = A.rngNamespace} :: extras
    end

  fun toXmlDocument (doc : A.schema_doc) : Xml.document =
    let
      val root0 = patToXml (#pattern doc)
      val nsDecls = collectNeededNs (doc, root0)
      val root : Xml.element = {
        name = #name root0,
        namespaces = nsDecls,
        attributes = #attributes root0,
        children = #children root0
      }
    in
      {
        version = XmlName.V1_0,
        encoding = SOME "UTF-8",
        standalone = NONE,
        baseUri = #baseUri doc,
        prolog = [],
        doctype = NONE,
        root = root,
        epilog = []
      }
    end

  fun toString (doc : A.schema_doc) : string =
    Xml.toString (toXmlDocument doc)
end
