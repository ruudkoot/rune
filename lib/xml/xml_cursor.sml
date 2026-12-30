(* Pure Huet zipper cursor over Xml.document / Xml.element
   (docs/plans/lib/xml.md, M7). *)

(* Implements: XML_CURSOR *)
structure XmlCursor :> XML_CURSOR =
struct
  type crumb = {
    name : XmlName.qname,
    namespaces : XmlStream.ns_decl list,
    attributes : Xml.attribute list,
    leftRev : Xml.node list,
    right : Xml.node list
  }

  type cursor = {
    docBaseUri : string option,
    focus : Xml.node,
    crumbs : crumb list
  }

  fun fromDocument (doc : Xml.document) : cursor =
    {docBaseUri = #baseUri doc, focus = Xml.Element (#root doc), crumbs = []}

  fun fromElement (elem : Xml.element) : cursor =
    {docBaseUri = NONE, focus = Xml.Element elem, crumbs = []}

  fun current (c : cursor) = #focus c

  fun currentElement (c : cursor) =
    case #focus c of
      Xml.Element e => SOME e
    | _ => NONE

  fun parent (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | cr :: rest =>
        let
          val ch = List.revAppend (#leftRev cr, #focus c :: #right cr)
          val el : Xml.element = {
            name = #name cr,
            namespaces = #namespaces cr,
            attributes = #attributes cr,
            children = ch
          }
        in
          SOME {docBaseUri = #docBaseUri c, focus = Xml.Element el, crumbs = rest}
        end

  fun root (c : cursor) : cursor =
    case parent c of
      NONE => c
    | SOME p => root p

  fun firstChild (c : cursor) : cursor option =
    case #focus c of
      Xml.Element e =>
        (case #children e of
           [] => NONE
         | ch :: rest =>
             let
               val cr : crumb = {
                 name = #name e,
                 namespaces = #namespaces e,
                 attributes = #attributes e,
                 leftRev = [],
                 right = rest
               }
             in
               SOME {docBaseUri = #docBaseUri c, focus = ch, crumbs = cr :: #crumbs c}
             end)
    | _ => NONE

  fun lastChild (c : cursor) : cursor option =
    case #focus c of
      Xml.Element e =>
        (case List.rev (#children e) of
           [] => NONE
         | ch :: leftRev =>
             let
               val cr : crumb = {
                 name = #name e,
                 namespaces = #namespaces e,
                 attributes = #attributes e,
                 leftRev = leftRev,
                 right = []
               }
             in
               SOME {docBaseUri = #docBaseUri c, focus = ch, crumbs = cr :: #crumbs c}
             end)
    | _ => NONE

  fun nextSibling (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | cr :: rest =>
        (case #right cr of
           [] => NONE
         | r :: rs =>
             let
               val cr' : crumb = {
                 name = #name cr,
                 namespaces = #namespaces cr,
                 attributes = #attributes cr,
                 leftRev = #focus c :: #leftRev cr,
                 right = rs
               }
             in
               SOME {docBaseUri = #docBaseUri c, focus = r, crumbs = cr' :: rest}
             end)

  fun prevSibling (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | cr :: rest =>
        (case #leftRev cr of
           [] => NONE
         | l :: ls =>
             let
               val cr' : crumb = {
                 name = #name cr,
                 namespaces = #namespaces cr,
                 attributes = #attributes cr,
                 leftRev = ls,
                 right = #focus c :: #right cr
               }
             in
               SOME {docBaseUri = #docBaseUri c, focus = l, crumbs = cr' :: rest}
             end)

  fun followingSiblings (c : cursor) : cursor list =
    let
      fun loop (cur, accRev) =
        case nextSibling cur of
          NONE => List.rev accRev
        | SOME nxt => loop (nxt, nxt :: accRev)
    in
      loop (c, [])
    end

  fun precedingSiblings (c : cursor) : cursor list =
    let
      fun loop (cur, acc) =
        case prevSibling cur of
          NONE => acc
        | SOME prv => loop (prv, prv :: acc)
    in
      loop (c, [])
    end

  fun children (c : cursor) : cursor list =
    case firstChild c of
      NONE => []
    | SOME fc => fc :: followingSiblings fc

  fun childElements (c : cursor) : cursor list =
    List.filter (fn ch => isSome (currentElement ch)) (children c)

  fun ancestors (c : cursor) : cursor list =
    let
      fun loop (cur, accRev) =
        case parent cur of
          NONE => List.rev accRev
        | SOME p => loop (p, p :: accRev)
    in
      loop (c, [])
    end

  fun ancestorsOrSelf (c : cursor) : cursor list = c :: ancestors c

  fun descendantsOrSelf (c : cursor) : cursor list =
    let
      fun go (cur, accRev) =
        List.foldl (fn (ch, a) => go (ch, a)) (cur :: accRev) (children cur)
    in
      List.rev (go (c, []))
    end

  fun descendants (c : cursor) : cursor list =
    case descendantsOrSelf c of
      [] => []
    | _ :: ds => ds

  fun preceding (c : cursor) : cursor list =
    (* All nodes before c in document order, excluding ancestors: walk from
       ancestors-or-self (top-down from root), taking precedingSiblings and
       their descendantsOrSelf in document order. *)
    let
      val pathTopDown = List.rev (ancestorsOrSelf c)
      fun collect ([], accRev) = List.rev accRev
        | collect (nodeCur :: rest, accRev) =
            let
              val sibs = precedingSiblings nodeCur
              val acc1 =
                List.foldl
                  (fn (s, a) => List.foldl (fn (d, a2) => d :: a2) a (descendantsOrSelf s))
                  accRev sibs
            in
              collect (rest, acc1)
            end
    in
      collect (pathTopDown, [])
    end

  fun following (c : cursor) : cursor list =
    (* All nodes after c in document order, excluding descendants: walk up
       from c to root, taking followingSiblings and their descendantsOrSelf. *)
    let
      fun collect ([], accRev) = List.rev accRev
        | collect (nodeCur :: rest, accRev) =
            let
              val sibs = followingSiblings nodeCur
              val acc1 =
                List.foldl
                  (fn (s, a) => List.foldl (fn (d, a2) => d :: a2) a (descendantsOrSelf s))
                  accRev sibs
            in
              collect (rest, acc1)
            end
    in
      collect (ancestorsOrSelf c, [])
    end

  (* Collect element metadata along path from root down to nearest element at or above c. *)
  fun elementChainTopDown (c : cursor) : (XmlStream.ns_decl list * Xml.attribute list) list =
    let
      val fromCrumbs =
        List.map (fn cr => (#namespaces cr, #attributes cr)) (List.rev (#crumbs c))
    in
      case #focus c of
        Xml.Element e => fromCrumbs @ [(#namespaces e, #attributes e)]
      | _ => fromCrumbs
    end

  fun inScopeNamespaces (c : cursor) : (string option * string) list =
    let
      val chain = elementChainTopDown c
      val defRef = ref (NONE : string option)
      val prefRef = ref (XmlMap.insert (XmlMap.empty, "xml", XmlName.xmlNamespace))
      val () =
        List.app
          (fn (nsList, _) =>
            List.app
              (fn {prefix = NONE, uri} =>
                    defRef := (if size uri = 0 then NONE else SOME uri)
                | {prefix = SOME p, uri} =>
                    if p = "xml" then ()
                    else if size uri = 0 then prefRef := XmlMap.remove (!prefRef, p)
                    else prefRef := XmlMap.insert (!prefRef, p, uri))
              nsList)
          chain
      val prefPairs =
        List.map (fn (p, u) => (SOME p, u)) (XmlMap.toList (!prefRef))
    in
      case !defRef of
        SOME u => (NONE, u) :: prefPairs
      | NONE => prefPairs
    end

  fun lookupNamespaceUri (c : cursor, prefixOpt : string option) : string option =
    let
      fun find [] = NONE
        | find ((p, u) :: rest) = if p = prefixOpt then SOME u else find rest
    in
      find (inScopeNamespaces c)
    end

  fun resolveQName (c : cursor, {useDefault : bool}, qstr : string) : XmlName.qname option =
    case XmlName.splitQName qstr of
      NONE => NONE
    | SOME (NONE, loc) =>
        let val u = if useDefault then lookupNamespaceUri (c, NONE) else NONE
        in SOME {uri = u, localName = loc, prefix = NONE} end
    | SOME (SOME p, loc) =>
        (case lookupNamespaceUri (c, SOME p) of
           SOME u => SOME {uri = SOME u, localName = loc, prefix = SOME p}
         | NONE => NONE)

  fun findXmlAttr (loc : string, attrs : Xml.attribute list) : string option =
    let
      fun loop [] = NONE
        | loop ({name = {prefix, localName, uri}, value, ...} :: rest) =
            if (uri = SOME XmlName.xmlNamespace andalso localName = loc)
               orelse (prefix = NONE andalso localName = ("xml:" ^ loc))
            then SOME value
            else loop rest
    in
      loop attrs
    end

  fun baseUri (c : cursor) : Uri.t option =
    let
      val initBase =
        case #docBaseUri c of
          NONE => NONE
        | SOME s => (SOME (Uri.parse (Uri.Rfc3987, s)) handle Uri.InvalidUri _ => NONE)
      val chain = elementChainTopDown c
      fun step ((_, attrs), acc) =
        case findXmlAttr ("base", attrs) of
          NONE => acc
        | SOME raw =>
            (let val r = Uri.parse (Uri.Rfc3987, raw)
             in
               case acc of
                 NONE => SOME r
               | SOME b => SOME (Uri.resolveSchemeless {base = b, reference = r})
             end
             handle Uri.InvalidUri _ => acc)
    in
      List.foldl step initBase chain
    end

  fun xmlLang (c : cursor) : string option =
    let
      val chain = elementChainTopDown c
      fun step ((_, attrs), acc) =
        case findXmlAttr ("lang", attrs) of
          NONE => acc
        | SOME "" => NONE
        | SOME v => SOME v
    in
      List.foldl step NONE chain
    end

  fun preserveSpace (c : cursor) : bool =
    let
      val chain = elementChainTopDown c
      fun step ((_, attrs), acc) =
        case findXmlAttr ("space", attrs) of
          SOME "preserve" => true
        | SOME "default" => false
        | _ => acc
    in
      List.foldl step false chain
    end

  fun hasMatchingId (elem : Xml.element, target : string) : bool =
    List.exists
      (fn {name, value, attrType, ...} =>
        value = target
        andalso (attrType = XmlDtd.Id
                 orelse (#uri name = SOME XmlName.xmlNamespace andalso #localName name = "id")
                 orelse (#prefix name = NONE andalso #localName name = "xml:id")))
      (#attributes elem)

  fun findById (doc : Xml.document, target : string) : cursor option =
    let
      fun searchSubtree (cur : cursor) : cursor option =
        case #focus cur of
          Xml.Element e =>
            if hasMatchingId (e, target) then SOME cur
            else
              (case firstChild cur of
                 NONE => NONE
               | SOME ch => searchSiblings ch)
        | _ => NONE
      and searchSiblings (cur : cursor) : cursor option =
        case searchSubtree cur of
          SOME found => SOME found
        | NONE =>
            (case nextSibling cur of
               NONE => NONE
             | SOME nxt => searchSiblings nxt)
    in
      searchSubtree (fromDocument doc)
    end

  fun cursorErr (code, msg) =
    raise XmlPos.XmlError {
      category = XmlPos.Serialization,
      code = code,
      message = msg,
      span = XmlPos.emptySpan,
      context = NONE
    }

  fun replace (newNode : Xml.node) (c : cursor) : cursor =
    {docBaseUri = #docBaseUri c, focus = newNode, crumbs = #crumbs c}

  fun insertBefore (n : Xml.node) (c : cursor) : cursor =
    case #crumbs c of
      [] => cursorErr ("CURSOR-AT-ROOT", "cannot insert sibling before root element")
    | cr :: rest =>
        let
          val cr' : crumb = {
            name = #name cr, namespaces = #namespaces cr, attributes = #attributes cr,
            leftRev = n :: #leftRev cr, right = #right cr
          }
        in {docBaseUri = #docBaseUri c, focus = #focus c, crumbs = cr' :: rest} end

  fun insertAfter (n : Xml.node) (c : cursor) : cursor =
    case #crumbs c of
      [] => cursorErr ("CURSOR-AT-ROOT", "cannot insert sibling after root element")
    | cr :: rest =>
        let
          val cr' : crumb = {
            name = #name cr, namespaces = #namespaces cr, attributes = #attributes cr,
            leftRev = #leftRev cr, right = n :: #right cr
          }
        in {docBaseUri = #docBaseUri c, focus = #focus c, crumbs = cr' :: rest} end

  fun modifyElement (f : Xml.element -> Xml.element) (c : cursor) : cursor =
    case #focus c of
      Xml.Element e => {docBaseUri = #docBaseUri c, focus = Xml.Element (f e), crumbs = #crumbs c}
    | _ => cursorErr ("CURSOR-NOT-ELEMENT", "focused XML cursor node is not an element")

  fun prependChild (n : Xml.node) (c : cursor) : cursor =
    modifyElement (fn e => {
      name = #name e, namespaces = #namespaces e, attributes = #attributes e,
      children = n :: #children e
    }) c

  fun appendChild (n : Xml.node) (c : cursor) : cursor =
    modifyElement (fn e => {
      name = #name e, namespaces = #namespaces e, attributes = #attributes e,
      children = #children e @ [n]
    }) c

  fun delete (c : cursor) : cursor option =
    case #crumbs c of
      [] => NONE
    | cr :: rest =>
        (case (#right cr, #leftRev cr) of
           (r :: rs, _) =>
             SOME {
               docBaseUri = #docBaseUri c,
               focus = r,
               crumbs = {
                 name = #name cr, namespaces = #namespaces cr, attributes = #attributes cr,
                 leftRev = #leftRev cr, right = rs
               } :: rest
             }
         | ([], l :: ls) =>
             SOME {
               docBaseUri = #docBaseUri c,
               focus = l,
               crumbs = {
                 name = #name cr, namespaces = #namespaces cr, attributes = #attributes cr,
                 leftRev = ls, right = []
               } :: rest
             }
         | ([], []) =>
             let
               val el : Xml.element = {
                 name = #name cr, namespaces = #namespaces cr,
                 attributes = #attributes cr, children = []
               }
             in
               SOME {docBaseUri = #docBaseUri c, focus = Xml.Element el, crumbs = rest}
             end)

  fun setAttr (q : XmlName.qname, v : string) (c : cursor) : cursor =
    modifyElement (fn e =>
      let
        val defaultType =
          if (#uri q = SOME XmlName.xmlNamespace andalso #localName q = "id")
             orelse (#prefix q = NONE andalso #localName q = "xml:id")
          then XmlDtd.Id
          else XmlDtd.CData
        val newAttr : Xml.attribute = {name = q, value = v, attrType = defaultType, specified = true}
        fun go ([], replaced) = if replaced then [] else [newAttr]
          | go (a :: rest, replaced) =
              if XmlName.equalExpanded (#name a, q) then
                if replaced then go (rest, true)
                else {name = q, value = v, attrType = #attrType a, specified = true} :: go (rest, true)
              else a :: go (rest, replaced)
      in
        {name = #name e, namespaces = #namespaces e, attributes = go (#attributes e, false), children = #children e}
      end) c

  fun removeAttr (q : XmlName.qname) (c : cursor) : cursor =
    modifyElement (fn e =>
      {name = #name e, namespaces = #namespaces e,
       attributes = List.filter (fn a => not (XmlName.equalExpanded (#name a, q))) (#attributes e),
       children = #children e}) c

  fun setNamespaces (ns : XmlStream.ns_decl list) (c : cursor) : cursor =
    modifyElement (fn e =>
      {name = #name e, namespaces = ns, attributes = #attributes e, children = #children e}) c

  fun toElement (c : cursor) : Xml.element =
    case #focus (root c) of
      Xml.Element e => e
    | _ => cursorErr ("CURSOR-NOT-ELEMENT", "root of XML cursor was replaced with a non-element node")

  fun toDocument (doc : Xml.document, c : cursor) : Xml.document =
    {
      version = #version doc,
      encoding = #encoding doc,
      standalone = #standalone doc,
      baseUri = #baseUri doc,
      prolog = #prolog doc,
      doctype = #doctype doc,
      root = toElement c,
      epilog = #epilog doc
    }
end
