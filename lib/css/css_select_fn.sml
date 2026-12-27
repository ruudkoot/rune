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

  fun normCase (CssSelect.CaseInsensitive, s) = asciiLower s
    | normCase (_, s) = s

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
    target <> ""
    andalso List.exists (fn (uriOpt, lname, value) =>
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

  fun precedingSiblingsNearestFirst (c : elem_cursor) : elem_cursor list =
    let
      fun lp (cur, accRev) =
        case Dom.prevElementSibling cur of
            NONE => List.rev accRev
          | SOME p => lp (p, p :: accRev)
    in
      lp (c, [])
    end

  fun countPrevSiblings (c : elem_cursor) : int =
    let
      fun lp (cur, k) =
        case Dom.prevElementSibling cur of
            NONE => k
          | SOME p => lp (p, k + 1)
    in
      lp (c, 0)
    end

  fun countNextSiblings (c : elem_cursor) : int =
    let
      fun lp (cur, k) =
        case Dom.nextElementSibling cur of
            NONE => k
          | SOME n => lp (n, k + 1)
    in
      lp (c, 0)
    end

  fun countPrevMatching (pred : elem_cursor -> bool, c : elem_cursor) : int =
    let
      fun lp (cur, k) =
        case Dom.prevElementSibling cur of
            NONE => k
          | SOME p => lp (p, if pred p then k + 1 else k)
    in
      lp (c, 0)
    end

  fun countNextMatching (pred : elem_cursor -> bool, c : elem_cursor) : int =
    let
      fun lp (cur, k) =
        case Dom.nextElementSibling cur of
            NONE => k
          | SOME n => lp (n, if pred n then k + 1 else k)
    in
      lp (c, 0)
    end

  fun existsPrevMatching (pred : elem_cursor -> bool, c : elem_cursor) : bool =
    let
      fun lp cur =
        case Dom.prevElementSibling cur of
            NONE => false
          | SOME p => pred p orelse lp p
    in
      lp c
    end

  fun existsNextMatching (pred : elem_cursor -> bool, c : elem_cursor) : bool =
    let
      fun lp cur =
        case Dom.nextElementSibling cur of
            NONE => false
          | SOME n => pred n orelse lp n
    in
      lp c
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
    else
      let
        val ai = IntInf.fromInt a
        val bi = IntInf.fromInt b
        val ii = IntInf.fromInt idx
        val zero = IntInf.fromInt 0
      in
        if a > 0 then
          IntInf.>= (ii, bi) andalso IntInf.rem (IntInf.- (ii, bi), ai) = zero
        else
          IntInf.<= (ii, bi) andalso IntInf.rem (IntInf.- (bi, ii), IntInf.~ ai) = zero
      end

  fun sameElementType (c1 : elem_cursor, c2 : elem_cursor) : bool =
    Dom.namespaceUri c1 = Dom.namespaceUri c2
    andalso eqElemName (c1, Dom.localName c1, Dom.localName c2)

  fun hasActiveState (env : CssSelect.match_env, st : string) : bool =
    List.exists (fn s => asciiLower s = st) (#activeStates env)

  fun isDisableableElement (c : elem_cursor) : bool =
    case asciiLower (Dom.localName c) of
        "button" => true
      | "input" => true
      | "select" => true
      | "textarea" => true
      | "optgroup" => true
      | "option" => true
      | "fieldset" => true
      | _ => false

  fun isActuallyDisabled (c : elem_cursor) : bool =
    isDisableableElement c
    andalso
    (hasAttrNamed (c, "disabled")
     orelse
     let
       val tag = asciiLower (Dom.localName c)
       val isFormCtrl = tag = "button" orelse tag = "input" orelse tag = "select" orelse tag = "textarea"
     in
       isFormCtrl andalso
       List.exists (fn aCur =>
         asciiLower (Dom.localName aCur) = "fieldset" andalso hasAttrNamed (aCur, "disabled"))
         (ancestors c)
     end)

  fun isHtmlLink (c : elem_cursor) : bool =
    let val tag = asciiLower (Dom.localName c)
    in (tag = "a" orelse tag = "area" orelse tag = "link") andalso hasAttrNamed (c, "href") end

  fun runChainDP
      (nodes : elem_cursor vector,
       steps : (bool * (elem_cursor -> bool)) list) : bool =
    let
      val n = Vector.length nodes
      val initActive = Array.tabulate (n, fn i => i = 0)
      fun firstTrue (arr, i) =
        if i >= n then ~1
        else if Array.sub (arr, i) then i
        else firstTrue (arr, i + 1)
      fun loop (active, []) = firstTrue (active, 0) >= 0
        | loop (active, (isDirect, pred) :: rest) =
            let
              val nxt = Array.array (n, false)
              val anyHit = ref false
              val isLast = List.null rest
              fun scanDirect j =
                if j >= n then ()
                else if Array.sub (active, j - 1) andalso pred (Vector.sub (nodes, j)) then
                  (Array.update (nxt, j, true); anyHit := true;
                   if isLast then () else scanDirect (j + 1))
                else scanDirect (j + 1)
              fun scanAny j =
                if j >= n then ()
                else if pred (Vector.sub (nodes, j)) then
                  (Array.update (nxt, j, true); anyHit := true;
                   if isLast then () else scanAny (j + 1))
                else scanAny (j + 1)
            in
              if isDirect then scanDirect 1
              else
                let val f = firstTrue (active, 0)
                in if f < 0 then () else scanAny (f + 1) end;
              if !anyHit then loop (nxt, rest) else false
            end
    in
      loop (initActive, steps)
    end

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
                | CssSelect.CaseSensitive => CssSelect.CaseSensitive
                | CssSelect.CaseDefault =>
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
          not (existsPrevMatching (fn s => sameElementType (s, cur), cur))
      | CssSelect.PcLastOfType =>
          not (existsNextMatching (fn s => sameElementType (s, cur), cur))
      | CssSelect.PcOnlyOfType =>
          not (existsPrevMatching (fn s => sameElementType (s, cur), cur))
          andalso not (existsNextMatching (fn s => sameElementType (s, cur), cur))
      | CssSelect.PcNthChild (nth, NONE) =>
          matchesNth (nth, 1 + countPrevSiblings cur)
      | CssSelect.PcNthChild (nth, SOME sels) =>
          matchList env (sels, cur)
          andalso matchesNth (nth, 1 + countPrevMatching (fn s => matchList env (sels, s), cur))
      | CssSelect.PcNthLastChild (nth, NONE) =>
          matchesNth (nth, 1 + countNextSiblings cur)
      | CssSelect.PcNthLastChild (nth, SOME sels) =>
          matchList env (sels, cur)
          andalso matchesNth (nth, 1 + countNextMatching (fn s => matchList env (sels, s), cur))
      | CssSelect.PcNthOfType nth =>
          matchesNth (nth, 1 + countPrevMatching (fn s => sameElementType (s, cur), cur))
      | CssSelect.PcNthLastOfType nth =>
          matchesNth (nth, 1 + countNextMatching (fn s => sameElementType (s, cur), cur))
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
               | "enabled" => isDisableableElement cur andalso not (isActuallyDisabled cur)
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

      (* Group right-to-left combinator chain into vertical (Child/Descendant)
         levels, each with a horizontal (NextSibling/SubsequentSibling) chain.
         Because siblings share identical ancestors, each level depends only on
         its anchor node and the entire chain evaluates in polynomial O(|sel|*(D+S))
         time via DP with zero exponential backtracking. *)
      fun groupLevels (leadComp, [], curSibsRev, prevVertOpt, levelsRev) =
            List.rev ((prevVertOpt, (leadComp, List.rev curSibsRev)) :: levelsRev)
        | groupLevels (leadComp, (comb, comp) :: rest, curSibsRev, prevVertOpt, levelsRev) =
            case comb of
                CssSelect.NextSibling =>
                  groupLevels (leadComp, rest, (true, comp) :: curSibsRev, prevVertOpt, levelsRev)
              | CssSelect.SubsequentSibling =>
                  groupLevels (leadComp, rest, (false, comp) :: curSibsRev, prevVertOpt, levelsRev)
              | CssSelect.Child =>
                  groupLevels (comp, rest, [], SOME true,
                               (prevVertOpt, (leadComp, List.rev curSibsRev)) :: levelsRev)
              | CssSelect.Descendant =>
                  groupLevels (comp, rest, [], SOME false,
                               (prevVertOpt, (leadComp, List.rev curSibsRev)) :: levelsRev)

      fun matchLevel (leadComp, sibSteps) (u : elem_cursor) : bool =
        if not (matchCompound env (leadComp, u)) then false
        else
          case sibSteps of
              [] => true
            | [(true, c1)] =>
                (case Dom.prevElementSibling u of
                     NONE => false
                   | SOME p => matchCompound env (c1, p))
            | [(false, c1)] =>
                existsPrevMatching (fn s => matchCompound env (c1, s), u)
            | _ =>
                let
                  val sibVec = Vector.fromList (u :: precedingSiblingsNearestFirst u)
                  val dpSteps =
                    List.map (fn (isDirect, c) => (isDirect, fn nd => matchCompound env (c, nd))) sibSteps
                in
                  runChainDP (sibVec, dpSteps)
                end

      val levels = groupLevels (subjectComp, revChain, [], NONE, [])
    in
      case levels of
          [] => false
        | (_, lvl0) :: restLevels =>
            if not (matchLevel lvl0 cur) then false
            else
              case restLevels of
                  [] => true
                | [(SOME true, lvl1)] =>
                    (case Dom.parent cur of
                         NONE => false
                       | SOME p => matchLevel lvl1 p)
                | [(SOME false, lvl1)] =>
                    let
                      fun scanAnc c =
                        case Dom.parent c of
                            NONE => false
                          | SOME p => matchLevel lvl1 p orelse scanAnc p
                    in
                      scanAnc cur
                    end
                | _ =>
                    let
                      val ancVec = Vector.fromList (cur :: ancestors cur)
                      val dpSteps =
                        List.map (fn (vOpt, lvl) =>
                          (Option.getOpt (vOpt, false), matchLevel lvl)) restLevels
                    in
                      runChainDP (ancVec, dpSteps)
                    end
    end

  and matchList (env : CssSelect.match_env) (sels : CssSelect.selector_list, cur : elem_cursor) : bool =
    List.exists (fn csel => matchComplex env (csel, cur)) sels

  fun matches env (sels, cur) = matchList env (sels, cur)

  fun queryAllFrom env (sels, cur) =
    List.filter (fn c => matchList env (sels, c)) (descendantsOrSelf cur)

  fun queryFirstFrom env (sels, cur) =
    let
      fun dfs c =
        if matchList env (sels, c) then SOME c
        else dfsChildren (Dom.childElements c)
      and dfsChildren [] = NONE
        | dfsChildren (ch :: rest) =
            case dfs ch of
                SOME hit => SOME hit
              | NONE => dfsChildren rest
    in
      dfs cur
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
