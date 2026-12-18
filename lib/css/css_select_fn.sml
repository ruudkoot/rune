(* DOM-agnostic CSS Selectors Level 3/4 matcher functor over any `DOM_TREE`
   (`lib/xml`, `lib/html`, etc.).

   Implements: CSS_SELECT_DOM *)
functor CssSelectFn (Dom : DOM_TREE) :>
  CSS_SELECT_DOM where type document = Dom.document and type elem_cursor = Dom.elem_cursor =
struct
  type document = Dom.document
  type elem_cursor = Dom.elem_cursor

  val asciiLower = Ascii.toLower
  val isCssWsChar = Ascii.isSpace
  val xmlNs = "http://www.w3.org/XML/1998/namespace"
  val htmlNs = "http://www.w3.org/1999/xhtml"

  fun splitCssWs (s : string) : string list =
    String.tokens isCssWsChar s

  fun hasCssWs (s : string) : bool =
    let
      val n = String.size s
      fun go i = i < n andalso (isCssWsChar (String.sub (s, i)) orelse go (i + 1))
    in
      go 0
    end

  fun containsSubstring (needle : string, hay : string) : bool =
    let
      val nLen = String.size needle
      val hLen = String.size hay
      fun matchAt (i, j) =
        if j >= nLen then true
        else String.sub (hay, i + j) = String.sub (needle, j) andalso matchAt (i, j + 1)
      fun search i =
        if i + nLen > hLen then false
        else if matchAt (i, 0) then true
        else search (i + 1)
    in
      if nLen = 0 then true else search 0
    end

  fun isHtmlNsElem (cur : elem_cursor) : bool =
    Dom.asciiCaseInsensitiveNames
    andalso (case Dom.namespaceUri cur of NONE => true | SOME u => u = htmlNs)

  fun eqElemName (cur : elem_cursor, a : string, b : string) : bool =
    if isHtmlNsElem cur then asciiLower a = asciiLower b else a = b

  fun lookupNs (nsList : (string option * string) list, key : string option) : string option =
    case nsList of
        [] => NONE
      | (k, u) :: rest => if k = key then SOME u else lookupNs (rest, key)

  fun matchesElementNs (env : CssSelect.match_env, ns : CssSelect.ns_prefix, elemUri : string option) : bool =
    case ns of
        CssSelect.AnyNs => true
      | CssSelect.NoNs => not (Option.isSome elemUri)
      | CssSelect.DefaultNs =>
          (case lookupNs (#namespaces env, NONE) of
               NONE => true
             | SOME defUri => elemUri = SOME defUri)
      | CssSelect.PrefixNs p =>
          (case lookupNs (#namespaces env, SOME p) of
               NONE => false
             | SOME uri => elemUri = SOME uri)

  fun matchesAttrNs (env : CssSelect.match_env, ns : CssSelect.ns_prefix, attrUri : string option) : bool =
    case ns of
        CssSelect.AnyNs => true
      | CssSelect.NoNs => not (Option.isSome attrUri)
      | CssSelect.DefaultNs => not (Option.isSome attrUri)
      | CssSelect.PrefixNs p =>
          (case lookupNs (#namespaces env, SOME p) of
               NONE => false
             | SOME uri => attrUri = SOME uri)

  fun normCase (CssSelect.CaseSensitive, s) = s
    | normCase (CssSelect.CaseInsensitive, s) = asciiLower s

  fun isHtmlCaseInsensitiveAttr (name : string) : bool =
    case asciiLower name of
        "accept" => true | "accept-charset" => true | "align" => true | "alink" => true
      | "axis" => true | "bgcolor" => true | "charset" => true | "checked" => true
      | "clear" => true | "codetype" => true | "color" => true | "compact" => true
      | "declare" => true | "defer" => true | "dir" => true | "direction" => true
      | "disabled" => true | "enctype" => true | "face" => true | "frame" => true
      | "hreflang" => true | "http-equiv" => true | "lang" => true | "language" => true
      | "link" => true | "media" => true | "method" => true | "multiple" => true
      | "nohref" => true | "noresize" => true | "noshade" => true | "nowrap" => true
      | "readonly" => true | "rel" => true | "rev" => true | "rules" => true
      | "scope" => true | "scrolling" => true | "selected" => true | "shape" => true
      | "target" => true | "text" => true | "type" => true | "valign" => true
      | "valuetype" => true | "vlink" => true
      | _ => false

  fun matchAttrValue (op_ : CssSelect.attr_op, case_ : CssSelect.attr_case, rawVal : string) : bool =
    case op_ of
        CssSelect.AttrExists => true
      | CssSelect.AttrEq target => normCase (case_, rawVal) = normCase (case_, target)
      | CssSelect.AttrIncludes target =>
          if target = "" orelse hasCssWs target then false
          else
            let val t = normCase (case_, target)
            in List.exists (fn w => normCase (case_, w) = t) (splitCssWs rawVal) end
      | CssSelect.AttrDashMatch target =>
          let
            val v = normCase (case_, rawVal)
            val t = normCase (case_, target)
          in
            v = t orelse String.isPrefix (t ^ "-") v
          end
      | CssSelect.AttrPrefix target =>
          target <> "" andalso String.isPrefix (normCase (case_, target)) (normCase (case_, rawVal))
      | CssSelect.AttrSuffix target =>
          target <> "" andalso String.isSuffix (normCase (case_, target)) (normCase (case_, rawVal))
      | CssSelect.AttrSubstr target =>
          target <> "" andalso containsSubstring (normCase (case_, target), normCase (case_, rawVal))

  fun hasAttrNamed (c : elem_cursor, target : string) : bool =
    List.exists (fn (uriOpt, lname, _) =>
      not (Option.isSome uriOpt) andalso eqElemName (c, lname, target)) (Dom.attributes c)

  fun hasElementId (c : elem_cursor, target : string) : bool =
    List.exists (fn (uriOpt, lname, value) =>
      value = target
      andalso ((not (Option.isSome uriOpt) andalso eqElemName (c, lname, "id"))
               orelse (uriOpt = SOME xmlNs andalso lname = "id")))
      (Dom.attributes c)

  fun hasElementClass (c : elem_cursor, cls : string) : bool =
    cls <> ""
    andalso List.exists (fn (uriOpt, lname, value) =>
      not (Option.isSome uriOpt)
      andalso eqElemName (c, lname, "class")
      andalso List.exists (fn w => w = cls) (splitCssWs value))
      (Dom.attributes c)

  fun precedingElementSiblings (c : elem_cursor) : elem_cursor list =
    let
      fun lp (cur, acc) =
        case Dom.prevElementSibling cur of
            NONE => acc
          | SOME p => lp (p, p :: acc)
    in
      lp (c, [])
    end

  fun followingElementSiblings (c : elem_cursor) : elem_cursor list =
    let
      fun lp (cur, accRev) =
        case Dom.nextElementSibling cur of
            NONE => List.rev accRev
          | SOME n => lp (n, n :: accRev)
    in
      lp (c, [])
    end

  fun ancestors (c : elem_cursor) : elem_cursor list =
    let
      fun lp (cur, accRev) =
        case Dom.parent cur of
            NONE => List.rev accRev
          | SOME p => lp (p, p :: accRev)
    in
      lp (c, [])
    end

  fun descendantsOrSelf (c : elem_cursor) : elem_cursor list =
    let
      fun dfsRev (cur, accRev) =
        List.foldl dfsRev (cur :: accRev) (Dom.childElements cur)
    in
      List.rev (dfsRev (c, []))
    end

  fun descendants (c : elem_cursor) : elem_cursor list =
    case descendantsOrSelf c of
        _ :: rest => rest
      | [] => []

  fun matchesNth ({a, b} : CssSelect.nth, idx : int) : bool =
    if idx < 1 then false
    else if a = 0 then idx = b
    else if a > 0 then idx >= b andalso Int.rem (idx - b, a) = 0
    else idx <= b andalso Int.rem (b - idx, ~a) = 0

  fun sameElementType (c1 : elem_cursor, c2 : elem_cursor) : bool =
    Dom.namespaceUri c1 = Dom.namespaceUri c2
    andalso eqElemName (c1, Dom.localName c1, Dom.localName c2)

  fun hasActiveState (env : CssSelect.match_env, st : string) : bool =
    List.exists (fn s => asciiLower s = st) (#activeStates env)

  fun isActuallyDisabled (c : elem_cursor) : bool =
    hasAttrNamed (c, "disabled")
    orelse
    let
      val tag = asciiLower (Dom.localName c)
      val isFormCtrl = tag = "button" orelse tag = "input" orelse tag = "select" orelse tag = "textarea"
    in
      isFormCtrl andalso
      List.exists (fn aCur =>
        asciiLower (Dom.localName aCur) = "fieldset" andalso hasAttrNamed (aCur, "disabled"))
        (ancestors c)
    end

  fun isHtmlLink (c : elem_cursor) : bool =
    let val tag = asciiLower (Dom.localName c)
    in (tag = "a" orelse tag = "area" orelse tag = "link") andalso hasAttrNamed (c, "href") end

  fun matchSimple (env : CssSelect.match_env) (sel : CssSelect.simple_selector, cur : elem_cursor) : bool =
    case sel of
        CssSelect.Universal ns => matchesElementNs (env, ns, Dom.namespaceUri cur)
      | CssSelect.TypeSel (ns, lname) =>
          eqElemName (cur, Dom.localName cur, lname)
          andalso matchesElementNs (env, ns, Dom.namespaceUri cur)
      | CssSelect.IdSel id => hasElementId (cur, id)
      | CssSelect.ClassSel cls => hasElementClass (cur, cls)
      | CssSelect.AttrSel {ns, name, op_, case_} =>
          let
            val effectiveCase =
              case case_ of
                  CssSelect.CaseInsensitive => CssSelect.CaseInsensitive
                | CssSelect.CaseSensitive =>
                    if isHtmlNsElem cur
                       andalso isHtmlCaseInsensitiveAttr name
                    then CssSelect.CaseInsensitive
                    else CssSelect.CaseSensitive
          in
            List.exists (fn (attrUri, aname, value) =>
              eqElemName (cur, aname, name)
              andalso matchesAttrNs (env, ns, attrUri)
              andalso matchAttrValue (op_, effectiveCase, value))
              (Dom.attributes cur)
          end
      | CssSelect.PseudoElement _ => false
      | CssSelect.PseudoClass pc => matchPseudoClass env (pc, cur)

  and matchPseudoClass (env : CssSelect.match_env) (pc : CssSelect.pseudo_class, cur : elem_cursor) : bool =
    case pc of
        CssSelect.PcRoot => not (Option.isSome (Dom.parent cur))
      | CssSelect.PcEmpty => Dom.isEmptyElement cur
      | CssSelect.PcFirstChild => not (Option.isSome (Dom.prevElementSibling cur))
      | CssSelect.PcLastChild => not (Option.isSome (Dom.nextElementSibling cur))
      | CssSelect.PcOnlyChild =>
          not (Option.isSome (Dom.prevElementSibling cur))
          andalso not (Option.isSome (Dom.nextElementSibling cur))
      | CssSelect.PcFirstOfType =>
          not (List.exists (fn s => sameElementType (s, cur)) (precedingElementSiblings cur))
      | CssSelect.PcLastOfType =>
          not (List.exists (fn s => sameElementType (s, cur)) (followingElementSiblings cur))
      | CssSelect.PcOnlyOfType =>
          not (List.exists (fn s => sameElementType (s, cur)) (precedingElementSiblings cur))
          andalso not (List.exists (fn s => sameElementType (s, cur)) (followingElementSiblings cur))
      | CssSelect.PcNthChild (nth, NONE) =>
          matchesNth (nth, 1 + List.length (precedingElementSiblings cur))
      | CssSelect.PcNthChild (nth, SOME sels) =>
          matchList env (sels, cur)
          andalso
          let
            val prevMatching =
              List.filter (fn s => matchList env (sels, s)) (precedingElementSiblings cur)
          in
            matchesNth (nth, 1 + List.length prevMatching)
          end
      | CssSelect.PcNthLastChild (nth, NONE) =>
          matchesNth (nth, 1 + List.length (followingElementSiblings cur))
      | CssSelect.PcNthLastChild (nth, SOME sels) =>
          matchList env (sels, cur)
          andalso
          let
            val nextMatching =
              List.filter (fn s => matchList env (sels, s)) (followingElementSiblings cur)
          in
            matchesNth (nth, 1 + List.length nextMatching)
          end
      | CssSelect.PcNthOfType nth =>
          let
            val prevSame =
              List.filter (fn s => sameElementType (s, cur)) (precedingElementSiblings cur)
          in
            matchesNth (nth, 1 + List.length prevSame)
          end
      | CssSelect.PcNthLastOfType nth =>
          let
            val nextSame =
              List.filter (fn s => sameElementType (s, cur)) (followingElementSiblings cur)
          in
            matchesNth (nth, 1 + List.length nextSame)
          end
      | CssSelect.PcIs sels => matchList env (sels, cur)
      | CssSelect.PcWhere sels => matchList env (sels, cur)
      | CssSelect.PcNot sels => not (matchList env (sels, cur))
      | CssSelect.PcHas rels => List.exists (fn r => matchHasRelative env (r, cur)) rels
      | CssSelect.PcLang ranges =>
          (case Dom.langOf cur of
               NONE => false
             | SOME langTag =>
                 List.exists (fn r => Bcp47.matchExtended {tag = langTag, range = r}) ranges)
      | CssSelect.PcTarget =>
          (case #targetId env of
               SOME tid => hasElementId (cur, tid)
             | NONE => false)
      | CssSelect.PcHover => hasActiveState (env, "hover")
      | CssSelect.PcActive => hasActiveState (env, "active")
      | CssSelect.PcFocus => hasActiveState (env, "focus")
      | CssSelect.PcLink =>
          if Dom.asciiCaseInsensitiveNames then
            isHtmlLink cur andalso not (hasActiveState (env, "visited"))
          else hasActiveState (env, "link")
      | CssSelect.PcVisited =>
          if Dom.asciiCaseInsensitiveNames then
            isHtmlLink cur andalso hasActiveState (env, "visited")
          else hasActiveState (env, "visited")
      | CssSelect.PcUnknown (name, NONE) =>
          if not Dom.asciiCaseInsensitiveNames then false
          else
            (case asciiLower name of
                 "disabled" => isActuallyDisabled cur
               | "enabled" => not (isActuallyDisabled cur)
               | "checked" =>
                   let val tag = asciiLower (Dom.localName cur)
                   in
                     if tag = "option" then
                       hasAttrNamed (cur, "selected") orelse hasAttrNamed (cur, "checked")
                     else hasAttrNamed (cur, "checked")
                   end
               | "selected" => hasAttrNamed (cur, "selected")
               | "required" => hasAttrNamed (cur, "required")
               | "optional" => not (hasAttrNamed (cur, "required"))
               | "read-only" => hasAttrNamed (cur, "readonly")
               | "read-write" => not (hasAttrNamed (cur, "readonly"))
               | _ => false)
      | CssSelect.PcUnknown (_, SOME _) => false

  and matchCompound (env : CssSelect.match_env) (comp : CssSelect.compound_selector, cur : elem_cursor) : bool =
    List.all (fn s => matchSimple env (s, cur)) comp

  and stepForward (comb : CssSelect.combinator, cur : elem_cursor) : elem_cursor list =
    case comb of
        CssSelect.Descendant => descendants cur
      | CssSelect.Child => Dom.childElements cur
      | CssSelect.NextSibling =>
          (case Dom.nextElementSibling cur of SOME n => [n] | NONE => [])
      | CssSelect.SubsequentSibling => followingElementSiblings cur

  and matchHasRelative (env : CssSelect.match_env)
      ((combOpt, CssSelect.Complex {head, tail}) : CssSelect.combinator option * CssSelect.complex_selector, anchor : elem_cursor) : bool =
    let
      val firstComb = Option.getOpt (combOpt, CssSelect.Descendant)
      fun advance ([], _) = true
        | advance ((comb, comp) :: rest, cur) =
            List.exists (fn nxt =>
              matchCompound env (comp, nxt) andalso advance (rest, nxt))
              (stepForward (comb, cur))
    in
      List.exists (fn firstNode =>
        matchCompound env (head, firstNode) andalso advance (tail, firstNode))
        (stepForward (firstComb, anchor))
    end

  and matchComplex (env : CssSelect.match_env) (CssSelect.Complex {head, tail}, cur : elem_cursor) : bool =
    let
      fun reverseSteps (prevComp, [], acc) = (prevComp, acc)
        | reverseSteps (prevComp, (comb, nextComp) :: rest, acc) =
            reverseSteps (nextComp, rest, (comb, prevComp) :: acc)
      val (subjectComp, revChain) = reverseSteps (head, tail, [])

      fun walkBack ([], _) = true
        | walkBack ((comb, comp) :: rest, nodeCur) =
            (case comb of
                 CssSelect.Child =>
                   (case Dom.parent nodeCur of
                        NONE => false
                      | SOME p => matchCompound env (comp, p) andalso walkBack (rest, p))
               | CssSelect.Descendant =>
                   List.exists (fn anc =>
                     matchCompound env (comp, anc) andalso walkBack (rest, anc))
                     (ancestors nodeCur)
               | CssSelect.NextSibling =>
                   (case Dom.prevElementSibling nodeCur of
                        NONE => false
                      | SOME p => matchCompound env (comp, p) andalso walkBack (rest, p))
               | CssSelect.SubsequentSibling =>
                   List.exists (fn sib =>
                     matchCompound env (comp, sib) andalso walkBack (rest, sib))
                     (precedingElementSiblings nodeCur))
    in
      matchCompound env (subjectComp, cur) andalso walkBack (revChain, cur)
    end

  and matchList (env : CssSelect.match_env) (sels : CssSelect.selector_list, cur : elem_cursor) : bool =
    List.exists (fn csel => matchComplex env (csel, cur)) sels

  fun matches env (sels, cur) = matchList env (sels, cur)

  fun queryAllFrom env (sels, cur) =
    List.filter (fn c => matchList env (sels, c)) (descendantsOrSelf cur)

  fun queryFirstFrom env (sels, cur) =
    let
      fun search [] = NONE
        | search (c :: rest) = if matchList env (sels, c) then SOME c else search rest
    in
      search (descendantsOrSelf cur)
    end

  fun queryAll env (sels, doc) =
    case Dom.rootElement doc of
        NONE => []
      | SOME r => queryAllFrom env (sels, r)

  fun queryFirst env (sels, doc) =
    case Dom.rootElement doc of
        NONE => NONE
      | SOME r => queryFirstFrom env (sels, r)

  fun select selStr doc =
    queryAll CssSelect.defaultMatchEnv (CssSelect.parse selStr, doc)

  fun selectFirst selStr doc =
    queryFirst CssSelect.defaultMatchEnv (CssSelect.parse selStr, doc)
end
