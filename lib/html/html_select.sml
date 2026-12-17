(* CSS Selectors Level 3 and Level 4 matching over `HtmlCursor` adhering to
   HTML Living Standard §4.16.3 and quirks-mode case-insensitivity rules. *)

(* Implements: HTML_SELECT *)
structure HtmlSelect :> HTML_SELECT =
struct
  type match_env = {
    namespaces : (string option * string) list,
    targetId : string option,
    activeStates : string list,
    quirks : Html.quirks_mode option
  }

  val defaultMatchEnv : match_env = {
    namespaces = [],
    targetId = NONE,
    activeStates = [],
    quirks = NONE
  }

  fun asciiLower (s : string) : string =
    String.map (fn c => if c >= #"A" andalso c <= #"Z" then chr (ord c + 32) else c) s

  fun isCssWs (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012"

  fun splitCssWs (s : string) : string list =
    String.tokens isCssWs s

  fun hasCssWs (s : string) : bool =
    CharVector.exists isCssWs s

  fun containsSubstring (sub : string, s : string) : bool =
    let
      val nSub = String.size sub
      val nS = String.size s
      fun loop i =
        if i + nSub > nS then false
        else if String.substring (s, i, nSub) = sub then true
        else loop (i + 1)
    in
      if nSub = 0 then true
      else if nSub > nS then false
      else loop 0
    end

  fun isHtmlCaseInsensitiveAttr (name : string) : bool =
    case asciiLower name of
        "accept" => true
      | "accept-charset" => true
      | "align" => true
      | "alink" => true
      | "axis" => true
      | "bgcolor" => true
      | "charset" => true
      | "checked" => true
      | "clear" => true
      | "codetype" => true
      | "color" => true
      | "compact" => true
      | "declare" => true
      | "defer" => true
      | "dir" => true
      | "direction" => true
      | "disabled" => true
      | "enctype" => true
      | "face" => true
      | "frame" => true
      | "hreflang" => true
      | "http-equiv" => true
      | "lang" => true
      | "language" => true
      | "link" => true
      | "media" => true
      | "method" => true
      | "multiple" => true
      | "nohref" => true
      | "noresize" => true
      | "noshade" => true
      | "nowrap" => true
      | "readonly" => true
      | "rel" => true
      | "rev" => true
      | "rules" => true
      | "scope" => true
      | "scrolling" => true
      | "selected" => true
      | "shape" => true
      | "target" => true
      | "text" => true
      | "type" => true
      | "valign" => true
      | "valuetype" => true
      | "vlink" => true
      | "autocomplete" => true
      | "autocapitalize" => true
      | "autofocus" => true
      | "autoplay" => true
      | "controls" => true
      | "crossorigin" => true
      | "decoding" => true
      | "default" => true
      | "hidden" => true
      | "inert" => true
      | "ismap" => true
      | "itemscope" => true
      | "kind" => true
      | "loading" => true
      | "loop" => true
      | "muted" => true
      | "novalidate" => true
      | "open" => true
      | "playsinline" => true
      | "preload" => true
      | "reversed" => true
      | "sandbox" => true
      | "spellcheck" => true
      | "translate" => true
      | "wrap" => true
      | _ => false

  fun isQuirks (env : match_env, cur : HtmlCursor.cursor) : bool =
    case #quirks env of
      SOME q => q = Html.Quirks
    | NONE => HtmlCursor.quirksMode cur = Html.Quirks

  fun lookupNs ([], _) = NONE
    | lookupNs ((k, u) :: rest, key) =
        if k = key then SOME u else lookupNs (rest, key)

  fun matchesElementNs (env : match_env, ns : CssSelect.ns_prefix, elemUri : string option) : bool =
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

  fun matchesAttrNs (env : match_env, ns : CssSelect.ns_prefix, attrUri : string option) : bool =
    case ns of
      CssSelect.AnyNs => true
    | CssSelect.NoNs => not (Option.isSome attrUri)
    | CssSelect.DefaultNs => not (Option.isSome attrUri)
    | CssSelect.PrefixNs p =>
        (case lookupNs (#namespaces env, SOME p) of
           NONE => false
         | SOME uri => attrUri = SOME uri)

  fun attrUri (ns : Html.attr_ns) : string option =
    case ns of
      Html.NoNs => NONE
    | Html.XmlNs => SOME "http://www.w3.org/XML/1998/namespace"
    | Html.XmlnsNs => SOME "http://www.w3.org/2000/xmlns/"
    | Html.XlinkNs => SOME Html.xlinkNamespace

  fun normCase (CssSelect.CaseSensitive, s) = s
    | normCase (CssSelect.CaseInsensitive, s) = asciiLower s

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

  fun hasElementId (isQuirksMode : bool, elem : Html.element, target : string) : bool =
    case Html.getAttr (elem, "id") of
      SOME v =>
        if isQuirksMode
        then asciiLower v = asciiLower target
        else v = target
    | NONE => false

  fun hasElementClass (isQuirksMode : bool, elem : Html.element, cls : string) : bool =
    cls <> ""
    andalso
    let
      val elemClasses = Html.classes elem
    in
      if isQuirksMode
      then
        let val targetLo = asciiLower cls
        in List.exists (fn c => asciiLower c = targetLo) elemClasses end
      else
        List.exists (fn c => c = cls) elemClasses
    end

  fun precedingElementSiblings (cur : HtmlCursor.cursor) : HtmlCursor.cursor list =
    List.filter (fn c => Option.isSome (HtmlCursor.currentElement c))
      (HtmlCursor.precedingSiblings cur)

  fun followingElementSiblings (cur : HtmlCursor.cursor) : HtmlCursor.cursor list =
    List.filter (fn c => Option.isSome (HtmlCursor.currentElement c))
      (HtmlCursor.followingSiblings cur)

  fun prevElementSibling (cur : HtmlCursor.cursor) : HtmlCursor.cursor option =
    case HtmlCursor.prevSibling cur of
      NONE => NONE
    | SOME p =>
        if Option.isSome (HtmlCursor.currentElement p) then SOME p
        else prevElementSibling p

  fun nextElementSibling (cur : HtmlCursor.cursor) : HtmlCursor.cursor option =
    case HtmlCursor.nextSibling cur of
      NONE => NONE
    | SOME n =>
        if Option.isSome (HtmlCursor.currentElement n) then SOME n
        else nextElementSibling n

  fun matchesNth ({a, b} : CssSelect.nth, idx : int) : bool =
    if idx < 1 then false
    else if a = 0 then idx = b
    else if a > 0 then idx >= b andalso Int.rem (idx - b, a) = 0
    else idx <= b andalso Int.rem (b - idx, ~a) = 0

  fun sameElementType (c1 : HtmlCursor.cursor, elem : Html.element) : bool =
    case HtmlCursor.currentElement c1 of
      SOME e1 =>
        #ns e1 = #ns elem
        andalso
        (if #ns elem = Html.HtmlNs
         then asciiLower (#tag e1) = asciiLower (#tag elem)
         else #tag e1 = #tag elem)
    | NONE => false

  fun hasActiveState (env : match_env, st : string) : bool =
    List.exists (fn s => asciiLower s = st) (#activeStates env)

  fun matchLangRange (langTag : string, range : string) : bool =
    let
      val l = asciiLower langTag
      val r = asciiLower range
    in
      if r = "*" then l <> ""
      else if String.isPrefix "*-" r then
        let val suffix = String.extract (r, 1, NONE)
        in String.isSuffix suffix l orelse containsSubstring (suffix ^ "-", l) end
      else l = r orelse String.isPrefix (r ^ "-") l
    end

  fun isEmptyElement (elem : Html.element) : bool =
    not (List.exists (fn n =>
      case n of
        Html.Element _ => true
      | Html.Text s => String.size s > 0
      | Html.Comment _ => false
      | Html.ProcessingInstruction _ => false) (#children elem))

  fun isActuallyDisabled (cur : HtmlCursor.cursor, elem : Html.element) : bool =
    Html.hasAttr (elem, "disabled")
    orelse
    let
      val tag = if #ns elem = Html.HtmlNs then asciiLower (#tag elem) else #tag elem
      val isFormCtrl = tag = "button" orelse tag = "input" orelse tag = "select" orelse tag = "textarea"
    in
      isFormCtrl andalso
      List.exists (fn aCur =>
        case HtmlCursor.currentElement aCur of
          SOME aElem =>
            (if #ns aElem = Html.HtmlNs then asciiLower (#tag aElem) else #tag aElem) = "fieldset"
            andalso Html.hasAttr (aElem, "disabled")
        | NONE => false) (HtmlCursor.ancestors cur)
    end

  fun isLink (elem : Html.element) : bool =
    let val tag = if #ns elem = Html.HtmlNs then asciiLower (#tag elem) else #tag elem
    in (tag = "a" orelse tag = "area" orelse tag = "link") andalso Html.hasAttr (elem, "href") end

  fun matchSimple (env : match_env) (sel : CssSelect.simple_selector, cur : HtmlCursor.cursor, elem : Html.element) : bool =
    case sel of
      CssSelect.Universal ns =>
        matchesElementNs (env, ns, SOME (Html.namespaceUri (#ns elem)))
    | CssSelect.TypeSel (ns, localName) =>
        let
          val tagMatches =
            if #ns elem = Html.HtmlNs
            then asciiLower (#tag elem) = asciiLower localName
            else #tag elem = localName
        in
          tagMatches andalso matchesElementNs (env, ns, SOME (Html.namespaceUri (#ns elem)))
        end
    | CssSelect.IdSel id =>
        hasElementId (isQuirks (env, cur), elem, id)
    | CssSelect.ClassSel cls =>
        hasElementClass (isQuirks (env, cur), elem, cls)
    | CssSelect.AttrSel {ns, name, op_, case_} =>
        let
          val effectiveCase =
            case case_ of
              CssSelect.CaseInsensitive => CssSelect.CaseInsensitive
            | CssSelect.CaseSensitive =>
                if #ns elem = Html.HtmlNs andalso isHtmlCaseInsensitiveAttr name
                then CssSelect.CaseInsensitive
                else CssSelect.CaseSensitive
          fun attrMatches (a : Html.attribute) =
            let
              val nameMatch =
                if #ns elem = Html.HtmlNs
                then asciiLower (#localName a) = asciiLower name
                else #localName a = name
            in
              nameMatch
              andalso matchesAttrNs (env, ns, attrUri (#ns a))
              andalso matchAttrValue (op_, effectiveCase, #value a)
            end
        in
          List.exists attrMatches (#attributes elem)
        end
    | CssSelect.PseudoElement _ => false
    | CssSelect.PseudoClass pc => matchPseudoClass env (pc, cur, elem)

  and matchPseudoClass (env : match_env) (pc : CssSelect.pseudo_class, cur : HtmlCursor.cursor, elem : Html.element) : bool =
    case pc of
      CssSelect.PcRoot => not (Option.isSome (HtmlCursor.parent cur))
    | CssSelect.PcEmpty => isEmptyElement elem
    | CssSelect.PcFirstChild => not (Option.isSome (prevElementSibling cur))
    | CssSelect.PcLastChild => not (Option.isSome (nextElementSibling cur))
    | CssSelect.PcOnlyChild =>
        not (Option.isSome (prevElementSibling cur))
        andalso not (Option.isSome (nextElementSibling cur))
    | CssSelect.PcFirstOfType =>
        not (List.exists (fn s => sameElementType (s, elem)) (precedingElementSiblings cur))
    | CssSelect.PcLastOfType =>
        not (List.exists (fn s => sameElementType (s, elem)) (followingElementSiblings cur))
    | CssSelect.PcOnlyOfType =>
        not (List.exists (fn s => sameElementType (s, elem)) (precedingElementSiblings cur))
        andalso not (List.exists (fn s => sameElementType (s, elem)) (followingElementSiblings cur))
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
            List.filter (fn s => sameElementType (s, elem)) (precedingElementSiblings cur)
        in
          matchesNth (nth, 1 + List.length prevSame)
        end
    | CssSelect.PcNthLastOfType nth =>
        let
          val nextSame =
            List.filter (fn s => sameElementType (s, elem)) (followingElementSiblings cur)
        in
          matchesNth (nth, 1 + List.length nextSame)
        end
    | CssSelect.PcIs sels => matchList env (sels, cur)
    | CssSelect.PcWhere sels => matchList env (sels, cur)
    | CssSelect.PcNot sels => not (matchList env (sels, cur))
    | CssSelect.PcHas rels => List.exists (fn r => matchHasRelative env (r, cur)) rels
    | CssSelect.PcLang ranges =>
        (case HtmlCursor.lang cur of
           NONE => false
         | SOME langTag => List.exists (fn r => matchLangRange (langTag, r)) ranges)
    | CssSelect.PcTarget =>
        (case #targetId env of
           SOME tid => hasElementId (isQuirks (env, cur), elem, tid)
         | NONE => false)
    | CssSelect.PcHover => hasActiveState (env, "hover")
    | CssSelect.PcActive => hasActiveState (env, "active")
    | CssSelect.PcFocus => hasActiveState (env, "focus")
    | CssSelect.PcLink => isLink elem andalso not (hasActiveState (env, "visited"))
    | CssSelect.PcVisited => isLink elem andalso hasActiveState (env, "visited")
    | CssSelect.PcUnknown (name, NONE) =>
        (case asciiLower name of
           "disabled" => isActuallyDisabled (cur, elem)
         | "enabled" => not (isActuallyDisabled (cur, elem))
         | "checked" =>
             let val tag = if #ns elem = Html.HtmlNs then asciiLower (#tag elem) else #tag elem
             in
               if tag = "input" then Html.hasAttr (elem, "checked")
               else if tag = "option" then Html.hasAttr (elem, "selected") orelse Html.hasAttr (elem, "checked")
               else Html.hasAttr (elem, "checked")
             end
         | "selected" => Html.hasAttr (elem, "selected")
         | "required" => Html.hasAttr (elem, "required")
         | "optional" => not (Html.hasAttr (elem, "required"))
         | "read-only" => Html.hasAttr (elem, "readonly")
         | "read-write" => not (Html.hasAttr (elem, "readonly"))
         | _ => false)
    | CssSelect.PcUnknown (_, SOME _) => false

  and matchCompound (env : match_env) (comp : CssSelect.compound_selector, cur : HtmlCursor.cursor) : bool =
    case HtmlCursor.currentElement cur of
      NONE => false
    | SOME elem => List.all (fn s => matchSimple env (s, cur, elem)) comp

  and stepForward (comb : CssSelect.combinator, cur : HtmlCursor.cursor) : HtmlCursor.cursor list =
    case comb of
      CssSelect.Descendant =>
        List.filter (fn c => Option.isSome (HtmlCursor.currentElement c))
          (HtmlCursor.descendants cur)
    | CssSelect.Child => HtmlCursor.childElements cur
    | CssSelect.NextSibling =>
        (case nextElementSibling cur of
           SOME n => [n]
         | NONE => [])
    | CssSelect.SubsequentSibling => followingElementSiblings cur

  and matchHasRelative (env : match_env)
      ((combOpt, CssSelect.Complex {head, tail}) : CssSelect.combinator option * CssSelect.complex_selector, anchor : HtmlCursor.cursor) : bool =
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

  and matchComplex (env : match_env) (CssSelect.Complex {head, tail}, cur : HtmlCursor.cursor) : bool =
    let
      fun reverseSteps (prevComp, [], acc) = (prevComp, acc)
        | reverseSteps (prevComp, (comb, nextComp) :: rest, acc) =
            reverseSteps (nextComp, rest, (comb, prevComp) :: acc)
      val (subjectComp, revChain) = reverseSteps (head, tail, [])

      fun walkBack ([], _) = true
        | walkBack ((comb, comp) :: rest, nodeCur) =
            (case comb of
               CssSelect.Child =>
                 (case HtmlCursor.parent nodeCur of
                    NONE => false
                  | SOME p => matchCompound env (comp, p) andalso walkBack (rest, p))
             | CssSelect.Descendant =>
                 List.exists (fn anc =>
                   matchCompound env (comp, anc) andalso walkBack (rest, anc))
                   (HtmlCursor.ancestors nodeCur)
             | CssSelect.NextSibling =>
                 (case prevElementSibling nodeCur of
                    NONE => false
                  | SOME p => matchCompound env (comp, p) andalso walkBack (rest, p))
             | CssSelect.SubsequentSibling =>
                 List.exists (fn sib =>
                   matchCompound env (comp, sib) andalso walkBack (rest, sib))
                   (precedingElementSiblings nodeCur))
    in
      matchCompound env (subjectComp, cur) andalso walkBack (revChain, cur)
    end

  and matchList (env : match_env) (sels : CssSelect.selector_list, cur : HtmlCursor.cursor) : bool =
    List.exists (fn csel => matchComplex env (csel, cur)) sels

  fun matches (env : match_env) (sels : CssSelect.selector_list, cur : HtmlCursor.cursor) : bool =
    matchList env (sels, cur)

  fun allElementCursorsFrom (cur : HtmlCursor.cursor) : HtmlCursor.cursor list =
    List.filter (fn c => Option.isSome (HtmlCursor.currentElement c))
      (HtmlCursor.descendantsOrSelf cur)

  fun queryFrom (env : match_env) (sels : CssSelect.selector_list, cur : HtmlCursor.cursor) : HtmlCursor.cursor list =
    List.filter (fn c => matches env (sels, c)) (allElementCursorsFrom cur)

  fun queryAll (env : match_env) (sels : CssSelect.selector_list, doc : Html.document) : HtmlCursor.cursor list =
    case HtmlCursor.fromDocument doc of
      NONE => []
    | SOME rootCur => queryFrom env (sels, rootCur)

  fun queryFirst (env : match_env) (sels : CssSelect.selector_list, doc : Html.document) : HtmlCursor.cursor option =
    case HtmlCursor.fromDocument doc of
      NONE => NONE
    | SOME rootCur =>
        let
          fun search [] = NONE
            | search (c :: rest) =
                if matches env (sels, c) then SOME c else search rest
        in
          search (allElementCursorsFrom rootCur)
        end

  fun select (selector : string) (doc : Html.document) : HtmlCursor.cursor list =
    queryAll defaultMatchEnv (CssSelect.parse selector, doc)

  fun selectFirst (selector : string) (doc : Html.document) : HtmlCursor.cursor option =
    queryFirst defaultMatchEnv (CssSelect.parse selector, doc)

  fun selectCursor (selector : string) (cur : HtmlCursor.cursor) : HtmlCursor.cursor list =
    queryFrom defaultMatchEnv (CssSelect.parse selector, cur)

  fun selectFirstCursor (selector : string) (cur : HtmlCursor.cursor) : HtmlCursor.cursor option =
    let
      val sels = CssSelect.parse selector
      fun search [] = NONE
        | search (c :: rest) =
            if matches defaultMatchEnv (sels, c) then SOME c else search rest
    in
      search (allElementCursorsFrom cur)
    end

  fun filter (selector : string) (cursors : HtmlCursor.cursor list) : HtmlCursor.cursor list =
    let
      val sels = CssSelect.parse selector
    in
      List.filter (fn c => matches defaultMatchEnv (sels, c)) cursors
    end
end
