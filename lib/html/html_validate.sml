(* Static HTML Living Standard conformance validator.
   Implements HTML Living Standard section 3.2, section 4, section 13.1, and section 16 conformance rules. *)

structure HtmlValidate :> HTML_VALIDATE =
struct
  datatype severity =
      Error
    | Warning
    | Info

  datatype category =
      Structure
    | ContentModel
    | Attribute
    | DuplicateId
    | Obsolete
    | Microsyntax
    | QuirksMode

  type diagnostic = {
    severity : severity,
    category : category,
    code : string,
    path : string,
    element : string option,
    message : string
  }

  type options = {
    checkQuirks : bool,
    checkContentModels : bool,
    checkAttributes : bool,
    checkDuplicateIds : bool,
    checkObsolete : bool,
    checkMicrosyntaxes : bool,
    allowCustomElements : bool
  }

  val defaultOptions : options = {
    checkQuirks = true,
    checkContentModels = true,
    checkAttributes = true,
    checkDuplicateIds = true,
    checkObsolete = true,
    checkMicrosyntaxes = true,
    allowCustomElements = true
  }

  val lowerStr = Ascii.toLower

  fun trimWhitespace s =
    let
      val n = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012"
      fun findStart i =
        if i >= n then n
        else if isWs (String.sub (s, i)) then findStart (i + 1)
        else i
      fun findEnd i =
        if i < 0 then 0
        else if isWs (String.sub (s, i)) then findEnd (i - 1)
        else i + 1
      val sIdx = findStart 0
      val eIdx = findEnd (n - 1)
    in
      if sIdx >= eIdx then ""
      else String.substring (s, sIdx, eIdx - sIdx)
    end

  fun isAllWhitespace s =
    let
      val n = String.size s
      fun check i =
        if i >= n then true
        else
          let val c = String.sub (s, i) in
            (c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012")
            andalso check (i + 1)
          end
    in
      check 0
    end

  (* Element categories *)

  fun isVoidElement tag =
    case lowerStr tag of
        "area" => true
      | "base" => true
      | "br" => true
      | "col" => true
      | "embed" => true
      | "hr" => true
      | "img" => true
      | "input" => true
      | "link" => true
      | "meta" => true
      | "param" => true
      | "source" => true
      | "track" => true
      | "wbr" => true
      | _ => false

  fun isMetadataElement tag =
    case lowerStr tag of
        "base" => true
      | "link" => true
      | "meta" => true
      | "noscript" => true
      | "script" => true
      | "style" => true
      | "template" => true
      | "title" => true
      | _ => false

  fun isHeadingElement tag =
    case lowerStr tag of
        "h1" => true
      | "h2" => true
      | "h3" => true
      | "h4" => true
      | "h5" => true
      | "h6" => true
      | "hgroup" => true
      | _ => false

  fun isSectioningElement tag =
    case lowerStr tag of
        "article" => true
      | "aside" => true
      | "nav" => true
      | "section" => true
      | _ => false

  fun isPhrasingElement tag =
    case lowerStr tag of
        "a" => true
      | "abbr" => true
      | "audio" => true
      | "b" => true
      | "bdi" => true
      | "bdo" => true
      | "br" => true
      | "button" => true
      | "canvas" => true
      | "cite" => true
      | "code" => true
      | "data" => true
      | "datalist" => true
      | "del" => true
      | "dfn" => true
      | "em" => true
      | "embed" => true
      | "i" => true
      | "iframe" => true
      | "img" => true
      | "input" => true
      | "ins" => true
      | "kbd" => true
      | "label" => true
      | "map" => true
      | "mark" => true
      | "math" => true
      | "meter" => true
      | "noscript" => true
      | "object" => true
      | "picture" => true
      | "progress" => true
      | "q" => true
      | "ruby" => true
      | "s" => true
      | "samp" => true
      | "script" => true
      | "select" => true
      | "selectedcontent" => true
      | "slot" => true
      | "small" => true
      | "span" => true
      | "strong" => true
      | "sub" => true
      | "sup" => true
      | "svg" => true
      | "template" => true
      | "textarea" => true
      | "time" => true
      | "u" => true
      | "var" => true
      | "video" => true
      | "wbr" => true
      | _ => false

  fun isFlowOnlyElement tag =
    case lowerStr tag of
        "address" => true
      | "article" => true
      | "aside" => true
      | "blockquote" => true
      | "details" => true
      | "dialog" => true
      | "div" => true
      | "dl" => true
      | "fieldset" => true
      | "figure" => true
      | "footer" => true
      | "form" => true
      | "h1" => true
      | "h2" => true
      | "h3" => true
      | "h4" => true
      | "h5" => true
      | "h6" => true
      | "header" => true
      | "hgroup" => true
      | "hr" => true
      | "main" => true
      | "menu" => true
      | "nav" => true
      | "ol" => true
      | "p" => true
      | "pre" => true
      | "search" => true
      | "section" => true
      | "table" => true
      | "ul" => true
      | _ => false

  fun isFlowElement tag =
    isPhrasingElement tag orelse isFlowOnlyElement tag

  fun isTransparentElement tag =
    case lowerStr tag of
        "a" => true
      | "ins" => true
      | "del" => true
      | "slot" => true
      | "canvas" => true
      | _ => false

  fun isInteractiveElement (tag, attrs) =
    case lowerStr tag of
        "button" => true
      | "details" => true
      | "embed" => true
      | "iframe" => true
      | "label" => true
      | "select" => true
      | "textarea" => true
      | "a" => List.exists (fn a => lowerStr (#localName a) = "href") attrs
      | "audio" => List.exists (fn a => lowerStr (#localName a) = "controls") attrs
      | "video" => List.exists (fn a => lowerStr (#localName a) = "controls") attrs
      | "img" => List.exists (fn a => lowerStr (#localName a) = "usemap") attrs
      | "input" =>
          (case List.find (fn a => lowerStr (#localName a) = "type") attrs of
               SOME a => lowerStr (trimWhitespace (#value a)) <> "hidden"
             | NONE => true)
      | _ => false

  fun isObsoleteElement tag =
    case lowerStr tag of
        "applet" => true
      | "acronym" => true
      | "bgsound" => true
      | "dir" => true
      | "frame" => true
      | "frameset" => true
      | "noframes" => true
      | "isindex" => true
      | "keygen" => true
      | "listing" => true
      | "menuitem" => true
      | "nextid" => true
      | "noembed" => true
      | "param" => true
      | "plaintext" => true
      | "rb" => true
      | "rtc" => true
      | "strike" => true
      | "basefont" => true
      | "big" => true
      | "blink" => true
      | "center" => true
      | "font" => true
      | "marquee" => true
      | "multicol" => true
      | "nobr" => true
      | "spacer" => true
      | "tt" => true
      | _ => false

  fun isObsoleteAttribute attrName =
    case lowerStr attrName of
        "align" => true
      | "alink" => true
      | "background" => true
      | "bgcolor" => true
      | "border" => true
      | "clear" => true
      | "color" => true
      | "compact" => true
      | "frameborder" => true
      | "hspace" => true
      | "link" => true
      | "marginheight" => true
      | "marginwidth" => true
      | "noshade" => true
      | "nowrap" => true
      | "scrolling" => true
      | "size" => true
      | "text" => true
      | "valign" => true
      | "vlink" => true
      | "vspace" => true
      | _ => false

  fun isValidInputType t =
    case t of
        "text" => true
      | "password" => true
      | "checkbox" => true
      | "radio" => true
      | "submit" => true
      | "image" => true
      | "reset" => true
      | "button" => true
      | "hidden" => true
      | "file" => true
      | "datetime-local" => true
      | "date" => true
      | "month" => true
      | "time" => true
      | "week" => true
      | "number" => true
      | "range" => true
      | "email" => true
      | "url" => true
      | "search" => true
      | "tel" => true
      | "color" => true
      | _ => false

  (* Ancestor forbidden descendant restrictions *)
  datatype restriction =
      NoAnchor
    | NoInteractive
    | NoLabel
    | NoHeaderFooter
    | NoAddressRestricted
    | NoDfn
    | NoCaptionTable
    | NoProgress
    | NoMeter
    (* Markers rather than restrictions: the element is a child of a
       `select`, or inside the `button` that is the first child of one
       (where `selectedcontent` belongs). *)
    | SelectChild
    | SelectButton

  (* Context content model expectation for children *)
  datatype context_model =
      AnyContent
    | FlowContent
    | PhrasingContent

  (* ID set backed by persistent AVL set for O(log n) lookup and insertion. *)
  type id_set = StringSet.set

  fun idSetMember (id : string, set : id_set) : bool =
    StringSet.member (set, id)

  fun idSetAdd (id : string, set : id_set) : id_set =
    StringSet.add (set, id)

  (* WHATWG HTML section 2.3.4 integer microsyntax parsers (no SML `~`, no trailing junk, no Overflow). *)
  fun parseInteger (s : string) : IntInf.int option =
    let
      val t = trimWhitespace s
      val n = String.size t
    in
      if n = 0 then NONE
      else
        let
          val (neg, start) =
            if String.sub (t, 0) = #"-" then (true, 1)
            else (false, 0)
          fun loop (i, acc) =
            if i >= n then SOME (if neg then IntInf.~ acc else acc)
            else
              let val c = String.sub (t, i) in
                if Ascii.isDigit c then
                  loop (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (Char.ord c - Char.ord #"0")))
                else NONE
              end
        in
          if start >= n then NONE else loop (start, IntInf.fromInt 0)
        end
    end

  fun parseNonNegativeInteger (s : string) : IntInf.int option =
    let
      val t = trimWhitespace s
      val n = String.size t
      fun loop (i, acc) =
        if i >= n then SOME acc
        else
          let val c = String.sub (t, i) in
            if Ascii.isDigit c then
              loop (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 10), IntInf.fromInt (Char.ord c - Char.ord #"0")))
            else NONE
          end
    in
      if n = 0 then NONE else loop (0, IntInf.fromInt 0)
    end

  fun parsePositiveInteger (s : string) : IntInf.int option =
    case parseNonNegativeInteger s of
        SOME i => if IntInf.> (i, IntInf.fromInt 0) then SOME i else NONE
      | NONE => NONE

  (* Helper to build child path *)
  fun makeChildPath (parentPath, tag, siblingIndex, totalOfTag) =
    let
      val tagStr = lowerStr tag
      val suffix = if totalOfTag > 1 then tagStr ^ ":nth-child(" ^ Int.toString siblingIndex ^ ")" else tagStr
    in
      if parentPath = "" then suffix
      else parentPath ^ " > " ^ suffix
    end

  (* Validate a single element's attributes *)
  fun validateAttributes (opts : options, path : string, elem : Html.element) : diagnostic list =
    let
      val tag = #tag elem
      val attrs = #attributes elem
      val diags = ref ([] : diagnostic list)

      fun emit (sev, cat, code, msg) =
        diags := {severity = sev, category = cat, code = code, path = path, element = SOME tag, message = msg} :: (!diags)

      (* Check obsolete attributes *)
      val () =
        if #checkObsolete opts then
          List.app (fn a =>
            let val name = #localName a in
              if isObsoleteAttribute name then
                emit (Warning, Obsolete, "obsolete-attribute",
                      "Attribute \"" ^ name ^ "\" on <" ^ tag ^ "> is obsolete")
              else ()
            end) attrs
        else ()

      (* Check required attributes *)
      val () =
        if #checkAttributes opts then
          case lowerStr tag of
              "img" =>
                if not (List.exists (fn a => lowerStr (#localName a) = "src") attrs) then
                  emit (Error, Attribute, "missing-required-attribute",
                        "<img> element must have a \"src\" attribute")
                else ()
            | "area" =>
                if List.exists (fn a => lowerStr (#localName a) = "href") attrs
                   andalso not (List.exists (fn a => lowerStr (#localName a) = "alt") attrs) then
                  emit (Error, Attribute, "missing-required-attribute",
                        "<area> with href must have an \"alt\" attribute")
                else ()
            | _ => ()
        else ()

      (* Check boolean attributes *)
      val () =
        if #checkAttributes opts then
          List.app (fn a =>
            let
              val name = lowerStr (#localName a)
              val value = trimWhitespace (#value a)
            in
              if HtmlTables.isBooleanAttr name then
                if value <> "" andalso lowerStr value <> name then
                  emit (Warning, Attribute, "invalid-boolean-attribute-value",
                        "Boolean attribute \"" ^ name ^ "\" should not have value \"" ^ value ^ "\"")
                else ()
              else ()
            end) attrs
        else ()

      (* Check id attribute *)
      val () =
        if #checkAttributes opts then
          case List.find (fn a => lowerStr (#localName a) = "id") attrs of
              SOME a =>
                if #value a = "" then
                  emit (Error, Attribute, "empty-id", "Attribute id must not be empty")
                else ()
            | NONE => ()
        else ()

      (* Check enum attribute values *)
      val () =
        if #checkAttributes opts then
          List.app (fn a =>
            let
              val name = lowerStr (#localName a)
              val value = lowerStr (trimWhitespace (#value a))
            in
              case (lowerStr tag, name) of
                  ("form", "method") =>
                    if value <> "get" andalso value <> "post" andalso value <> "dialog" then
                      emit (Error, Attribute, "invalid-attribute-value",
                            "Invalid method \"" ^ value ^ "\" on <form>; expected get, post, or dialog")
                    else ()
                | ("button", "type") =>
                    if value <> "submit" andalso value <> "reset" andalso value <> "button" then
                      emit (Error, Attribute, "invalid-attribute-value",
                            "Invalid type \"" ^ value ^ "\" on <button>; expected submit, reset, or button")
                    else ()
                | ("input", "type") =>
                    if not (isValidInputType value) then
                      emit (Error, Attribute, "invalid-attribute-value",
                            "Invalid type \"" ^ value ^ "\" on <input>")
                    else ()
                | (_, "dir") =>
                    if value <> "ltr" andalso value <> "rtl" andalso value <> "auto" then
                      emit (Error, Attribute, "invalid-attribute-value",
                            "Invalid dir \"" ^ value ^ "\"; expected ltr, rtl, or auto")
                    else ()
                | _ => ()
            end) attrs
        else ()

      (* Check microsyntaxes *)
      val () =
        if #checkMicrosyntaxes opts then
          List.app (fn a =>
            let
              val name = lowerStr (#localName a)
              val value = #value a
            in
              case name of
                  "colspan" =>
                    (case parsePositiveInteger value of
                         SOME _ => ()
                       | NONE => emit (Error, Microsyntax, "invalid-integer",
                                       "Attribute colspan must be a positive integer > 0"))
                | "rowspan" =>
                    (case parseNonNegativeInteger value of
                         SOME _ => ()
                       | NONE => emit (Error, Microsyntax, "invalid-integer",
                                       "Attribute rowspan must be a non-negative integer >= 0"))
                | "tabindex" =>
                    (case parseInteger value of
                         SOME _ => ()
                       | NONE => emit (Error, Microsyntax, "invalid-integer",
                                       "Attribute tabindex must be a valid integer"))
                | "width" =>
                    (case parseNonNegativeInteger value of
                         SOME _ => ()
                       | NONE => emit (Error, Microsyntax, "invalid-integer",
                                       "Attribute width must be a non-negative integer"))
                | "height" =>
                    (case parseNonNegativeInteger value of
                         SOME _ => ()
                       | NONE => emit (Error, Microsyntax, "invalid-integer",
                                       "Attribute height must be a non-negative integer"))
                | _ => ()
            end) attrs
        else ()
    in
      List.rev (!diags)
    end

  (* Iterative validator for an element subtree: O(N log N) time, O(1) call stack. *)
  datatype val_task =
      ValElem of {
        path : string,
        contextModel : context_model,
        restrictions : restriction list,
        idsRef : id_set ref,
        elem : Html.element
      }

  fun validateSubtree (opts : options)
                      (initPath : string)
                      (initContextModel : context_model)
                      (initRestrictions : restriction list)
                      (initIdsRef : id_set ref)
                      (initElem : Html.element) : diagnostic list =
    let
      val allDiagsRev = ref ([] : diagnostic list)

      fun pushDiag (d : diagnostic) =
        allDiagsRev := d :: (!allDiagsRev)

      fun countTagMap (nodes : Html.node list) : int StringMap.map =
        List.foldl (fn (n, m) =>
          case n of
              Html.Element e =>
                let val t = lowerStr (#tag e) in
                  StringMap.insertWith (op +) (m, t, 1)
                end
            | _ => m) StringMap.empty nodes

      fun buildChildTasks (path : string, nextModel : context_model,
                           childRes : restriction list, idsRef : id_set ref,
                           children : Html.node list) : val_task list =
        let
          val totals = countTagMap children
          fun go ([], _, accRev) = List.rev accRev
            | go (Html.Element child :: rest, idxMap, accRev) =
                let
                  val ctag = lowerStr (#tag child)
                  val count = Option.getOpt (StringMap.find (totals, ctag), 1)
                  val curIdx = Option.getOpt (StringMap.find (idxMap, ctag), 0) + 1
                  val nextIdxMap = StringMap.insert (idxMap, ctag, curIdx)
                  val childPath = makeChildPath (path, #tag child, curIdx, count)
                  val task = ValElem {
                    path = childPath,
                    contextModel = nextModel,
                    restrictions = childRes,
                    idsRef = idsRef,
                    elem = child
                  }
                in
                  go (rest, nextIdxMap, task :: accRev)
                end
            | go (_ :: rest, idxMap, accRev) = go (rest, idxMap, accRev)
        in
          go (children, StringMap.empty, [])
        end

      fun buildTemplateTasks (path : string, tchildren : Html.node list) : val_task list =
        let
          val templateIdsRef = ref StringSet.empty
          val templatePath = path ^ " > #template"
          fun go ([], accRev) = List.rev accRev
            | go (Html.Element child :: rest, accRev) =
                let
                  val cpath = templatePath ^ " > " ^ lowerStr (#tag child)
                  val task = ValElem {
                    path = cpath,
                    contextModel = FlowContent,
                    restrictions = [],
                    idsRef = templateIdsRef,
                    elem = child
                  }
                in
                  go (rest, task :: accRev)
                end
            | go (_ :: rest, accRev) = go (rest, accRev)
        in
          go (tchildren, [])
        end

      fun processOne (ValElem {path, contextModel, restrictions, idsRef, elem}) : val_task list =
        let
          val tag = #tag elem
          val lowerTag = lowerStr tag
          val attrs = #attributes elem
          val children = #children elem

          fun emit (sev, cat, code, msg) =
            pushDiag {severity = sev, category = cat, code = code, path = path, element = SOME tag, message = msg}

          (* Unique ID check applies across HTML, SVG, and MathML elements *)
          val () =
            if #checkDuplicateIds opts then
              case List.find (fn a => lowerStr (#localName a) = "id") attrs of
                  SOME a =>
                    let val idVal = #value a in
                      if idVal <> "" then
                        if idSetMember (idVal, !idsRef) then
                          emit (Error, DuplicateId, "duplicate-id", "Duplicate element ID: \"" ^ idVal ^ "\"")
                        else
                          idsRef := idSetAdd (idVal, !idsRef)
                      else ()
                    end
                | NONE => ()
            else ()
        in
          if #ns elem <> Html.HtmlNs then
            (* Foreign SVG/MathML elements: do not apply HTML-only content model rules;
               HTML descendants inside integration points are validated in FlowContent. *)
            buildChildTasks (path, FlowContent, [], idsRef, children)
          else
            let
              (* 1. Obsolete element check *)
              val () =
                if #checkObsolete opts andalso isObsoleteElement lowerTag then
                  emit (Warning, Obsolete, "obsolete-element", "Element <" ^ tag ^ "> is obsolete")
                else ()

              (* 3. Forbidden descendants check *)
              val () =
                if #checkContentModels opts then
                  List.app (fn r =>
                    case r of
                        NoAnchor =>
                          if lowerTag = "a" then
                            emit (Error, ContentModel, "forbidden-descendant",
                                  "<a> cannot be a descendant of <a>")
                          else ()
                      | NoInteractive =>
                          if isInteractiveElement (tag, attrs) then
                            emit (Error, ContentModel, "forbidden-descendant",
                                  "<" ^ tag ^ "> cannot be a descendant of an interactive element")
                          else ()
                      | NoLabel =>
                          if lowerTag = "label" then
                            emit (Error, ContentModel, "forbidden-descendant",
                                  "<label> cannot be a descendant of <label>")
                          else ()
                      | NoHeaderFooter =>
                          if lowerTag = "header" orelse lowerTag = "footer" then
                            emit (Error, ContentModel, "forbidden-descendant",
                                  "<" ^ tag ^ "> cannot be a descendant of <header> or <footer>")
                          else ()
                      | NoAddressRestricted =>
                          if lowerTag = "address" orelse lowerTag = "header" orelse lowerTag = "footer"
                             orelse isHeadingElement lowerTag orelse isSectioningElement lowerTag then
                            emit (Error, ContentModel, "forbidden-descendant",
                                  "<" ^ tag ^ "> cannot be a descendant of <address>")
                          else ()
                      | NoDfn =>
                          if lowerTag = "dfn" then
                            emit (Error, ContentModel, "forbidden-descendant",
                                  "<dfn> cannot be a descendant of <dfn>")
                          else ()
                      | NoCaptionTable =>
                          if lowerTag = "table" then
                            emit (Error, ContentModel, "forbidden-descendant",
                                  "<table> cannot be a descendant of <caption>")
                          else ()
                      | NoProgress =>
                          if lowerTag = "progress" then
                            emit (Error, ContentModel, "forbidden-descendant",
                                  "<progress> cannot be a descendant of <progress>")
                          else ()
                      | NoMeter =>
                          if lowerTag = "meter" then
                            emit (Error, ContentModel, "forbidden-descendant",
                                  "<meter> cannot be a descendant of <meter>")
                          else ()
                      | SelectChild => ()
                      | SelectButton => ()
                  ) restrictions
                else ()

              (* 3b. `selectedcontent` belongs in the button of a select *)
              val () =
                if #checkContentModels opts andalso lowerTag = "selectedcontent"
                   andalso not (List.exists (fn r => r = SelectButton) restrictions) then
                  emit (Error, ContentModel, "misplaced-selectedcontent",
                        "<selectedcontent> must be inside the <button> child of a <select>")
                else ()

              (* 4. Content model compliance with enclosing context *)
              val () =
                if #checkContentModels opts then
                  case contextModel of
                      PhrasingContent =>
                        if not (isPhrasingElement lowerTag) andalso not (isTransparentElement lowerTag) then
                          emit (Error, ContentModel, "disallowed-child",
                                "Element <" ^ tag ^ "> is not allowed in phrasing context")
                        else ()
                    | _ => ()
                else ()

              (* 5. Void element check: cannot have children *)
              val () =
                if #checkContentModels opts andalso isVoidElement lowerTag then
                  let
                    val hasBadChild = List.exists (fn node =>
                      case node of
                          Html.Element _ => true
                        | Html.Text s => not (isAllWhitespace s)
                        | Html.Comment _ => false
                        | Html.ProcessingInstruction _ => false) children
                  in
                    if hasBadChild then
                      emit (Error, ContentModel, "void-element-children",
                            "Void element <" ^ tag ^ "> must not contain children")
                    else ()
                  end
                else ()

              fun checkListLike (name, first, allowed) =
                let
                  fun go (_, []) = ()
                    | go (atStart, node :: rest) =
                        case node of
                            Html.Element child =>
                              let val ctag = lowerStr (#tag child) in
                                if atStart andalso ctag = first then ()
                                else if List.exists (fn t => t = ctag) allowed then ()
                                else
                                  emit (Error, ContentModel, "disallowed-child",
                                        "<" ^ name ^ "> cannot contain <" ^ #tag child ^ ">"
                                        ^ (if ctag = first then " except as its first child" else ""));
                                go (false, rest)
                              end
                          | Html.Text s =>
                              (if isAllWhitespace s then ()
                               else emit (Error, ContentModel, "disallowed-child",
                                          "<" ^ name ^ "> cannot contain non-whitespace text");
                               go (atStart, rest))
                          | Html.Comment _ => go (atStart, rest)
                          | Html.ProcessingInstruction _ => go (atStart, rest)
                in
                  go (true, children)
                end

              (* 6. Specific container parent-child checks *)
              val () =
                if #checkContentModels opts then
                  case lowerTag of
                      "p" =>
                        List.app (fn node =>
                          case node of
                              Html.Element child =>
                                let val ctag = lowerStr (#tag child) in
                                  if #ns child = Html.HtmlNs andalso isFlowOnlyElement ctag then
                                    emit (Error, ContentModel, "disallowed-child",
                                          "<p> element cannot contain <" ^ (#tag child) ^ ">")
                                  else ()
                                end
                            | _ => ()) children
                    | "ul" =>
                        List.app (fn node =>
                          case node of
                              Html.Element child =>
                                let val ctag = lowerStr (#tag child) in
                                  if ctag <> "li" andalso ctag <> "script" andalso ctag <> "template" then
                                    emit (Error, ContentModel, "disallowed-child",
                                          "<ul> can only contain <li>, <script>, or <template>")
                                  else ()
                                end
                            | Html.Text s =>
                                if not (isAllWhitespace s) then
                                  emit (Error, ContentModel, "disallowed-child",
                                        "<ul> cannot contain non-whitespace text")
                                else ()
                            | _ => ()) children
                    | "ol" =>
                        List.app (fn node =>
                          case node of
                              Html.Element child =>
                                let val ctag = lowerStr (#tag child) in
                                  if ctag <> "li" andalso ctag <> "script" andalso ctag <> "template" then
                                    emit (Error, ContentModel, "disallowed-child",
                                          "<ol> can only contain <li>, <script>, or <template>")
                                  else ()
                                end
                            | Html.Text s =>
                                if not (isAllWhitespace s) then
                                  emit (Error, ContentModel, "disallowed-child",
                                        "<ol> cannot contain non-whitespace text")
                                else ()
                            | _ => ()) children
                    | "dl" =>
                        List.app (fn node =>
                          case node of
                              Html.Element child =>
                                let val ctag = lowerStr (#tag child) in
                                  if ctag <> "dt" andalso ctag <> "dd" andalso ctag <> "div"
                                     andalso ctag <> "script" andalso ctag <> "template" then
                                    emit (Error, ContentModel, "disallowed-child",
                                          "<dl> can only contain <dt>, <dd>, <div>, <script>, or <template>")
                                  else ()
                                end
                            | _ => ()) children
                    | "table" =>
                        List.app (fn node =>
                          case node of
                              Html.Element child =>
                                let val ctag = lowerStr (#tag child) in
                                  if ctag <> "caption" andalso ctag <> "colgroup" andalso ctag <> "thead"
                                     andalso ctag <> "tbody" andalso ctag <> "tr" andalso ctag <> "tfoot"
                                     andalso ctag <> "script" andalso ctag <> "template" then
                                    emit (Error, ContentModel, "disallowed-child",
                                          "<table> cannot directly contain <" ^ (#tag child) ^ ">")
                                  else ()
                                end
                            | _ => ()) children
                    | "tr" =>
                        List.app (fn node =>
                          case node of
                              Html.Element child =>
                                let val ctag = lowerStr (#tag child) in
                                  if ctag <> "th" andalso ctag <> "td" andalso ctag <> "script"
                                     andalso ctag <> "template" then
                                    emit (Error, ContentModel, "disallowed-child",
                                          "<tr> can only contain <th>, <td>, <script>, or <template>")
                                  else ()
                                end
                            | _ => ()) children
                    | "select" =>
                        checkListLike ("select", "button",
                                       ["option", "optgroup", "hr", "script", "template",
                                        "noscript", "div"])
                    | "optgroup" =>
                        checkListLike ("optgroup", "legend",
                                       ["option", "script", "template", "noscript", "div"])
                    | "option" =>
                        if List.exists (fn a => lowerStr (#localName a) = "label") attrs then
                          List.app (fn node =>
                            case node of
                                Html.Element child =>
                                  emit (Error, ContentModel, "disallowed-child",
                                        "<option> with a label attribute cannot contain <"
                                        ^ #tag child ^ ">")
                              | _ => ()) children
                        else
                          List.app (fn node =>
                            case node of
                                Html.Element child =>
                                  let val ctag = lowerStr (#tag child) in
                                    if #ns child = Html.HtmlNs andalso not (isPhrasingElement ctag) andalso ctag <> "div" then
                                      emit (Error, ContentModel, "disallowed-child",
                                            "<option> can only contain phrasing content or <div>")
                                    else ()
                                  end
                              | _ => ()) children
                    | _ => ()
                else ()

              (* 7. Validate element's own attributes *)
              val () = List.app pushDiag (validateAttributes (opts, path, elem))

              (* 8. Determine restrictions to propagate to children *)
              val childRestrictions =
                let
                  val base = restrictions
                  val r1 = if lowerTag = "a" then NoAnchor :: NoInteractive :: base else base
                  val r2 = if lowerTag = "button" then NoInteractive :: r1 else r1
                  val r3 = if lowerTag = "label" then NoLabel :: r2 else r2
                  val r4 = if lowerTag = "header" orelse lowerTag = "footer" then NoHeaderFooter :: r3 else r3
                  val r5 = if lowerTag = "address" then NoAddressRestricted :: r4 else r4
                  val r6 = if lowerTag = "dfn" then NoDfn :: r5 else r5
                  val r7 = if lowerTag = "caption" then NoCaptionTable :: r6 else r6
                  val r8 = if lowerTag = "progress" then NoProgress :: r7 else r7
                  val r9 = if lowerTag = "meter" then NoMeter :: r8 else r8
                  val inSelect = List.exists (fn r => r = SelectChild) base
                  val r10 = List.filter (fn r => r <> SelectChild) r9
                  val r11 = if lowerTag = "select" then SelectChild :: r10
                            else if lowerTag = "button" andalso inSelect then SelectButton :: r10
                            else r10
                in
                  r11
                end

              (* 9. Determine context model for children *)
              val nextContextModel =
                if isTransparentElement lowerTag then
                  contextModel
                else if lowerTag = "select" orelse lowerTag = "optgroup" orelse lowerTag = "option" then
                  AnyContent
                else if lowerTag = "p" then
                  PhrasingContent
                else if lowerTag = "button" orelse lowerTag = "h1" orelse lowerTag = "h2"
                        orelse lowerTag = "h3" orelse lowerTag = "h4" orelse lowerTag = "h5"
                        orelse lowerTag = "h6" orelse lowerTag = "dt" orelse lowerTag = "summary" then
                  PhrasingContent
                else if isPhrasingElement lowerTag then
                  PhrasingContent
                else
                  FlowContent

              val childTasks = buildChildTasks (path, nextContextModel, childRestrictions, idsRef, children)
              val templateTasks =
                case #templateContent elem of
                    SOME tchildren => buildTemplateTasks (path, tchildren)
                  | NONE => []
            in
              childTasks @ templateTasks
            end
        end

      fun loop [] = ()
        | loop (task :: stack) =
            let
              val nextTasks = processOne task
            in
              loop (nextTasks @ stack)
            end
    in
      loop [ValElem {
        path = initPath,
        contextModel = initContextModel,
        restrictions = initRestrictions,
        idsRef = initIdsRef,
        elem = initElem
      }];
      List.rev (!allDiagsRev)
    end

  (* Validate document structure (doctype, html, head, body, title) *)
  fun validateDocumentStructure (opts : options, doc : Html.document) : diagnostic list =
    let
      val diags = ref ([] : diagnostic list)

      fun emit (sev, cat, code, p, el, msg) =
        diags := {severity = sev, category = cat, code = code, path = p, element = el, message = msg} :: (!diags)

      (* Doctype checks *)
      val () =
        case Html.doctypeOf doc of
            NONE =>
              emit (Error, Structure, "missing-doctype", "html", SOME "html",
                    "Document is missing a <!DOCTYPE html> declaration")
          | SOME dt =>
              let
                val name = case #name dt of SOME n => lowerStr n | NONE => ""
              in
                if name <> "html" then
                  emit (Error, Structure, "invalid-doctype-name", "html", SOME "html",
                        "DOCTYPE name must be \"html\"")
                else ()
              end

      (* Quirks mode checks *)
      val () =
        if #checkQuirks opts then
          case #quirks doc of
              Html.Quirks =>
                emit (Error, QuirksMode, "quirks-mode", "html", SOME "html",
                      "Document triggers quirks mode")
            | Html.LimitedQuirks =>
                emit (Warning, QuirksMode, "limited-quirks-mode", "html", SOME "html",
                      "Document triggers limited quirks mode")
            | Html.NoQuirks => ()
        else ()

      (* Root element checks *)
      val root = Html.rootElement doc
      val () =
        case root of
            NONE =>
              emit (Error, Structure, "missing-root", "", NONE,
                    "Document has no root element")
          | SOME elem =>
              if lowerStr (#tag elem) <> "html" then
                emit (Error, Structure, "invalid-root", lowerStr (#tag elem), SOME (#tag elem),
                      "Root element must be <html>")
              else ()

      (* HTML children: head and body order and counts *)
      val () =
        case root of
            SOME htmlElem =>
              let
                val children = #children htmlElem
                val elemChildren = List.mapPartial (fn n => case n of Html.Element e => SOME e | _ => NONE) children
                val heads = List.filter (fn e => lowerStr (#tag e) = "head") elemChildren
                val bodies = List.filter (fn e => lowerStr (#tag e) = "body") elemChildren

                (* Check head count *)
                val () =
                  if List.null heads then
                    emit (Error, Structure, "missing-head", "html", SOME "html",
                          "Document is missing a <head> element")
                  else if List.length heads > 1 then
                    emit (Error, Structure, "duplicate-head", "html > head", SOME "head",
                          "Document contains multiple <head> elements")
                  else ()

                (* Check body count *)
                val () =
                  if List.null bodies then
                    emit (Error, Structure, "missing-body", "html", SOME "html",
                          "Document is missing a <body> element")
                  else if List.length bodies > 1 then
                    emit (Error, Structure, "duplicate-body", "html > body", SOME "body",
                          "Document contains multiple <body> elements")
                  else ()

                (* Check head before body order *)
                val () =
                  if List.length heads = 1 andalso List.length bodies = 1 then
                    let
                      fun findIndices ([], _, _, _) = (NONE, NONE)
                        | findIndices (e :: rest, idx, hIdx, bIdx) =
                            let
                              val tag = lowerStr (#tag e)
                              val nextH = if tag = "head" andalso not (Option.isSome hIdx) then SOME idx else hIdx
                              val nextB = if tag = "body" andalso not (Option.isSome bIdx) then SOME idx else bIdx
                            in
                              findIndices (rest, idx + 1, nextH, nextB)
                            end
                      val (hPos, bPos) = findIndices (elemChildren, 0, NONE, NONE)
                    in
                      case (hPos, bPos) of
                          (SOME hi, SOME bi) =>
                            if hi > bi then
                              emit (Error, Structure, "head-after-body", "html > head", SOME "head",
                                    "<head> element must precede <body> element")
                            else ()
                        | _ => ()
                    end
                  else ()

                (* Check for invalid children directly in <html> *)
                val () =
                  List.app (fn e =>
                    let val t = lowerStr (#tag e) in
                      if t <> "head" andalso t <> "body" then
                        emit (Error, Structure, "invalid-html-child", "html > " ^ t, SOME (#tag e),
                              "<html> can only contain <head> and <body> elements")
                      else ()
                    end) elemChildren

                (* Check head contents: metadata elements and unique title *)
                val () =
                  case heads of
                      [hElem] =>
                        let
                          val hChildren = #children hElem
                          val hElems = List.mapPartial (fn n => case n of Html.Element e => SOME e | _ => NONE) hChildren
                          val titles = List.filter (fn e => lowerStr (#tag e) = "title") hElems
                          val bases = List.filter (fn e => lowerStr (#tag e) = "base") hElems

                          (* Title checks *)
                          val () =
                            if List.null titles then
                              emit (Error, Structure, "missing-title", "html > head", SOME "head",
                                    "<head> must contain a <title> element")
                            else if List.length titles > 1 then
                              emit (Error, Structure, "duplicate-title", "html > head > title", SOME "title",
                                    "<head> must contain exactly one <title> element")
                            else ()

                          (* Base check *)
                          val () =
                            if List.length bases > 1 then
                              emit (Error, Structure, "duplicate-base", "html > head > base", SOME "base",
                                    "<head> cannot contain more than one <base> element")
                            else ()

                          (* Check that all head children are metadata elements *)
                          val () =
                            List.app (fn e =>
                              let val t = lowerStr (#tag e) in
                                if not (isMetadataElement t) then
                                  emit (Error, Structure, "invalid-head-child", "html > head > " ^ t, SOME (#tag e),
                                        "<head> cannot contain element <" ^ (#tag e) ^ ">")
                                else ()
                              end) hElems
                        in
                          ()
                        end
                    | _ => ()
              in
                ()
              end
          | NONE => ()
    in
      List.rev (!diags)
    end

  fun validateWith (opts : options) (doc : Html.document) : diagnostic list =
    let
      val structDiags = validateDocumentStructure (opts, doc)
      val idsRef = ref StringSet.empty
      val treeDiags =
        case Html.rootElement doc of
            SOME root => validateSubtree opts (lowerStr (#tag root)) FlowContent [] idsRef root
          | NONE => []
    in
      structDiags @ treeDiags
    end

  fun validate doc =
    validateWith defaultOptions doc

  fun validateElement (opts : options) (elem : Html.element) : diagnostic list =
    let
      val idsRef = ref StringSet.empty
      val path = lowerStr (#tag elem)
    in
      validateSubtree opts path FlowContent [] idsRef elem
    end

  fun validateFragment (opts : options) ({contextTag} : {contextTag : string}) (nodes : Html.node list) : diagnostic list =
    let
      val idsRef = ref StringSet.empty
      val path = lowerStr contextTag
      val cModel = if lowerStr contextTag = "p" orelse isPhrasingElement contextTag then PhrasingContent else FlowContent
      fun valNodes ([], accRev) = List.rev accRev
        | valNodes (node :: rest, accRev) =
            case node of
                Html.Element elem =>
                  let
                    val cpath = path ^ " > " ^ lowerStr (#tag elem)
                    val d = validateSubtree opts cpath cModel [] idsRef elem
                  in
                    valNodes (rest, List.revAppend (d, accRev))
                  end
              | _ => valNodes (rest, accRev)
    in
      valNodes (nodes, [])
    end

  fun isValid (doc : Html.document) : bool =
    not (List.exists (fn d => #severity d = Error) (validate doc))

  fun formatDiagnostic ({severity, category, code, path, element = _, message} : diagnostic) : string =
    let
      val sevStr = case severity of Error => "Error" | Warning => "Warning" | Info => "Info"
      val catStr = case category of
          Structure => "Structure"
        | ContentModel => "ContentModel"
        | Attribute => "Attribute"
        | DuplicateId => "DuplicateId"
        | Obsolete => "Obsolete"
        | Microsyntax => "Microsyntax"
        | QuirksMode => "QuirksMode"
      val locStr = if path = "" then "" else path ^ ": "
    in
      "[" ^ sevStr ^ "] (" ^ catStr ^ "/" ^ code ^ ") " ^ locStr ^ message
    end
end
