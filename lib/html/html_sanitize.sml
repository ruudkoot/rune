(* Implements: HTML_SANITIZE *)
structure HtmlSanitize :> HTML_SANITIZE =
struct
  type policy = {
    allowedElements : string list,
    dropSubtreeElements : string list,
    allowedAttributes : (string * string list) list,
    allowedGlobalAttributes : string list,
    allowedSchemes : string list,
    allowDataAttrs : bool,
    allowAriaAttrs : bool,
    allowComments : bool,
    relForLinks : string option
  }

  val toLower = Ascii.toLower

  fun member (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun addUnique (x : string, xs : string list) : string list =
    if member (x, xs) then xs else x :: xs

  val defaultDropSubtree = [
    "script", "style", "iframe", "object", "embed", "svg", "math",
    "applet", "base", "frame", "frameset", "link", "meta",
    "noscript", "template", "portal", "noembed", "noframes",
    "xmp", "plaintext"
  ]

  val defaultAllowedElements = [
    "a", "abbr", "address", "article", "aside", "b", "bdi", "bdo",
    "blockquote", "br", "caption", "cite", "code", "col", "colgroup",
    "data", "dd", "del", "details", "dfn", "div", "dl", "dt",
    "em", "figcaption", "figure", "footer", "h1", "h2", "h3",
    "h4", "h5", "h6", "header", "hgroup", "hr", "i", "img",
    "ins", "kbd", "li", "main", "mark", "nav", "ol", "p",
    "picture", "pre", "q", "rp", "rt", "ruby", "s", "samp",
    "section", "small", "source", "span", "strong", "sub", "summary",
    "sup", "table", "tbody", "td", "tfoot", "th", "thead", "time",
    "tr", "track", "u", "ul", "var", "video", "audio", "wbr",
    "html", "head", "body", "title"
  ]

  val defaultAllowedGlobalAttributes = [
    "class", "id", "title", "lang", "dir", "tabindex"
  ]

  val defaultAllowedAttributes : (string * string list) list = [
    ("a", ["href", "title", "target", "rel", "name"]),
    ("img", ["src", "alt", "title", "width", "height", "loading", "decoding"]),
    ("video", ["src", "controls", "width", "height", "poster", "loop", "muted", "preload"]),
    ("audio", ["src", "controls", "loop", "muted", "preload"]),
    ("source", ["src", "srcset", "type", "media", "width", "height"]),
    ("track", ["src", "kind", "label", "srclang", "default"]),
    ("blockquote", ["cite"]),
    ("q", ["cite"]),
    ("del", ["cite", "datetime"]),
    ("ins", ["cite", "datetime"]),
    ("time", ["datetime"]),
    ("col", ["span", "width"]),
    ("colgroup", ["span", "width"]),
    ("td", ["colspan", "rowspan", "headers", "scope"]),
    ("th", ["colspan", "rowspan", "headers", "scope"]),
    ("details", ["open"]),
    ("ol", ["start", "reversed", "type"]),
    ("li", ["value"]),
    ("data", ["value"]),
    ("meter", ["value", "min", "max", "low", "high", "optimum"]),
    ("progress", ["value", "max"])
  ]

  val defaultAllowedSchemes = ["http", "https", "mailto"]

  val defaultPolicy : policy = {
    allowedElements = defaultAllowedElements,
    dropSubtreeElements = defaultDropSubtree,
    allowedAttributes = defaultAllowedAttributes,
    allowedGlobalAttributes = defaultAllowedGlobalAttributes,
    allowedSchemes = defaultAllowedSchemes,
    allowDataAttrs = false,
    allowAriaAttrs = true,
    allowComments = false,
    relForLinks = SOME "noopener noreferrer"
  }

  val strictAllowedElements = [
    "b", "i", "em", "strong", "u", "s", "small", "sub", "sup",
    "code", "kbd", "samp", "var", "mark", "p", "br", "wbr",
    "blockquote", "pre", "span", "div", "abbr", "cite", "q",
    "del", "ins", "time", "dfn", "bdi", "bdo",
    "html", "head", "body", "title"
  ]

  val strictPolicy : policy = {
    allowedElements = strictAllowedElements,
    dropSubtreeElements = defaultDropSubtree,
    allowedAttributes = [
      ("del", ["datetime"]),
      ("ins", ["datetime"]),
      ("time", ["datetime"])
    ],
    allowedGlobalAttributes = ["title", "lang", "dir"],
    allowedSchemes = defaultAllowedSchemes,
    allowDataAttrs = false,
    allowAriaAttrs = false,
    allowComments = false,
    relForLinks = NONE
  }

  val emptyPolicy : policy = {
    allowedElements = [],
    dropSubtreeElements = defaultDropSubtree,
    allowedAttributes = [],
    allowedGlobalAttributes = [],
    allowedSchemes = [],
    allowDataAttrs = false,
    allowAriaAttrs = false,
    allowComments = false,
    relForLinks = NONE
  }

  fun allowElements tags (p : policy) : policy =
    let
      val lowerTags = List.map toLower tags
      val newAllowed = List.foldl (fn (t, acc) => addUnique (t, acc)) (#allowedElements p) lowerTags
      val newDrop = List.filter (fn t => not (member (t, lowerTags))) (#dropSubtreeElements p)
    in
      {
        allowedElements = newAllowed,
        dropSubtreeElements = newDrop,
        allowedAttributes = #allowedAttributes p,
        allowedGlobalAttributes = #allowedGlobalAttributes p,
        allowedSchemes = #allowedSchemes p,
        allowDataAttrs = #allowDataAttrs p,
        allowAriaAttrs = #allowAriaAttrs p,
        allowComments = #allowComments p,
        relForLinks = #relForLinks p
      }
    end

  fun removeElements tags (p : policy) : policy =
    let
      val lowerTags = List.map toLower tags
      val newAllowed = List.filter (fn t => not (member (t, lowerTags))) (#allowedElements p)
    in
      {
        allowedElements = newAllowed,
        dropSubtreeElements = #dropSubtreeElements p,
        allowedAttributes = #allowedAttributes p,
        allowedGlobalAttributes = #allowedGlobalAttributes p,
        allowedSchemes = #allowedSchemes p,
        allowDataAttrs = #allowDataAttrs p,
        allowAriaAttrs = #allowAriaAttrs p,
        allowComments = #allowComments p,
        relForLinks = #relForLinks p
      }
    end

  fun dropSubtreeElements tags (p : policy) : policy =
    let
      val lowerTags = List.map toLower tags
      val newDrop = List.foldl (fn (t, acc) => addUnique (t, acc)) (#dropSubtreeElements p) lowerTags
      val newAllowed = List.filter (fn t => not (member (t, lowerTags))) (#allowedElements p)
    in
      {
        allowedElements = newAllowed,
        dropSubtreeElements = newDrop,
        allowedAttributes = #allowedAttributes p,
        allowedGlobalAttributes = #allowedGlobalAttributes p,
        allowedSchemes = #allowedSchemes p,
        allowDataAttrs = #allowDataAttrs p,
        allowAriaAttrs = #allowAriaAttrs p,
        allowComments = #allowComments p,
        relForLinks = #relForLinks p
      }
    end

  val dropElements = dropSubtreeElements

  fun allowAttributes (tag, attrs) (p : policy) : policy =
    let
      val tagLower = toLower tag
      val lowerAttrs = List.map toLower attrs
      fun update [] = [(tagLower, lowerAttrs)]
        | update ((k, vs) :: rest) =
            if toLower k = tagLower then
              let
                val merged = List.foldl (fn (a, acc) => addUnique (a, acc)) vs lowerAttrs
              in
                (tagLower, merged) :: rest
              end
            else
              (k, vs) :: update rest
    in
      {
        allowedElements = #allowedElements p,
        dropSubtreeElements = #dropSubtreeElements p,
        allowedAttributes = update (#allowedAttributes p),
        allowedGlobalAttributes = #allowedGlobalAttributes p,
        allowedSchemes = #allowedSchemes p,
        allowDataAttrs = #allowDataAttrs p,
        allowAriaAttrs = #allowAriaAttrs p,
        allowComments = #allowComments p,
        relForLinks = #relForLinks p
      }
    end

  fun allowGlobalAttributes attrs (p : policy) : policy =
    let
      val lowerAttrs = List.map toLower attrs
      val newGlobal = List.foldl (fn (a, acc) => addUnique (a, acc)) (#allowedGlobalAttributes p) lowerAttrs
    in
      {
        allowedElements = #allowedElements p,
        dropSubtreeElements = #dropSubtreeElements p,
        allowedAttributes = #allowedAttributes p,
        allowedGlobalAttributes = newGlobal,
        allowedSchemes = #allowedSchemes p,
        allowDataAttrs = #allowDataAttrs p,
        allowAriaAttrs = #allowAriaAttrs p,
        allowComments = #allowComments p,
        relForLinks = #relForLinks p
      }
    end

  fun allowUrlSchemes schemes (p : policy) : policy =
    let
      val lowerSchemes = List.map toLower schemes
      val newSchemes = List.foldl (fn (s, acc) => addUnique (s, acc)) (#allowedSchemes p) lowerSchemes
    in
      {
        allowedElements = #allowedElements p,
        dropSubtreeElements = #dropSubtreeElements p,
        allowedAttributes = #allowedAttributes p,
        allowedGlobalAttributes = #allowedGlobalAttributes p,
        allowedSchemes = newSchemes,
        allowDataAttrs = #allowDataAttrs p,
        allowAriaAttrs = #allowAriaAttrs p,
        allowComments = #allowComments p,
        relForLinks = #relForLinks p
      }
    end

  val allowSchemes = allowUrlSchemes

  fun allowDataAttrs b (p : policy) : policy =
    {
      allowedElements = #allowedElements p,
      dropSubtreeElements = #dropSubtreeElements p,
      allowedAttributes = #allowedAttributes p,
      allowedGlobalAttributes = #allowedGlobalAttributes p,
      allowedSchemes = #allowedSchemes p,
      allowDataAttrs = b,
      allowAriaAttrs = #allowAriaAttrs p,
      allowComments = #allowComments p,
      relForLinks = #relForLinks p
    }

  fun allowAriaAttrs b (p : policy) : policy =
    {
      allowedElements = #allowedElements p,
      dropSubtreeElements = #dropSubtreeElements p,
      allowedAttributes = #allowedAttributes p,
      allowedGlobalAttributes = #allowedGlobalAttributes p,
      allowedSchemes = #allowedSchemes p,
      allowDataAttrs = #allowDataAttrs p,
      allowAriaAttrs = b,
      allowComments = #allowComments p,
      relForLinks = #relForLinks p
    }

  fun allowComments b (p : policy) : policy =
    {
      allowedElements = #allowedElements p,
      dropSubtreeElements = #dropSubtreeElements p,
      allowedAttributes = #allowedAttributes p,
      allowedGlobalAttributes = #allowedGlobalAttributes p,
      allowedSchemes = #allowedSchemes p,
      allowDataAttrs = #allowDataAttrs p,
      allowAriaAttrs = #allowAriaAttrs p,
      allowComments = b,
      relForLinks = #relForLinks p
    }

  fun withRelForLinks relOpt (p : policy) : policy =
    {
      allowedElements = #allowedElements p,
      dropSubtreeElements = #dropSubtreeElements p,
      allowedAttributes = #allowedAttributes p,
      allowedGlobalAttributes = #allowedGlobalAttributes p,
      allowedSchemes = #allowedSchemes p,
      allowDataAttrs = #allowDataAttrs p,
      allowAriaAttrs = #allowAriaAttrs p,
      allowComments = #allowComments p,
      relForLinks = relOpt
    }

  fun isUrlAttr (attrName : string) : bool =
    case toLower attrName of
        "href" => true
      | "src" => true
      | "action" => true
      | "poster" => true
      | "formaction" => true
      | "cite" => true
      | "data" => true
      | "background" => true
      | "xlink:href" => true
      | "longdesc" => true
      | "dynsrc" => true
      | "lowsrc" => true
      | "usemap" => true
      | "profile" => true
      | "codebase" => true
      | "classid" => true
      | "manifest" => true
      | "archive" => true
      | "icon" => true
      | _ => false

  fun isSrcsetAttr (attrName : string) : bool =
    let val n = toLower attrName in n = "srcset" orelse n = "imagesrcset" end

  fun isUrlListAttr (attrName : string) : bool =
    toLower attrName = "ping"

  fun isAsciiSpace (c : char) : bool =
    c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r" orelse c = #"\012"

  fun stripControlsAndWhitespace (s : string) : string =
    let
      val n = String.size s
      fun loop (i, acc) =
        if i >= n then String.implode (List.rev acc)
        else
          let
            val c = String.sub (s, i)
            val ord = Char.ord c
          in
            if ord <= 32 orelse ord = 127 then
              loop (i + 1, acc)
            else
              loop (i + 1, c :: acc)
          end
    in
      loop (0, [])
    end

  fun isAllowedUrl (allowedSchemes : string list) (rawUrl : string) : bool =
    let
      val cleaned = stripControlsAndWhitespace rawUrl
      val n = String.size cleaned
      fun findDelim i =
        if i >= n then NONE
        else
          let val c = String.sub (cleaned, i) in
            if c = #":" orelse c = #"/" orelse c = #"?" orelse c = #"#" then
              SOME (c, i)
            else
              findDelim (i + 1)
          end
    in
      case findDelim 0 of
          NONE => true
        | SOME (#":", 0) => false
        | SOME (#":", colonIdx) =>
            let
              val candidate = String.substring (cleaned, 0, colonIdx)
              val first = String.sub (candidate, 0)
              fun validSchemeChars idx =
                if idx >= colonIdx then true
                else
                  let val ch = String.sub (candidate, idx) in
                    if Ascii.isAlphaNum ch orelse ch = #"+" orelse ch = #"-" orelse ch = #"." then
                      validSchemeChars (idx + 1)
                    else false
                  end
            in
              if Ascii.isAlpha first andalso validSchemeChars 1 then
                member (toLower candidate, allowedSchemes)
              else
                false
            end
        | SOME _ => true
    end

  (* Validate every candidate URL in a WHATWG section 4.8.4.2.1 `srcset` attribute. *)
  fun isAllowedSrcset (allowedSchemes : string list) (rawVal : string) : bool =
    let
      val n = String.size rawVal
      fun skipWsAndCommas i =
        if i < n andalso (isAsciiSpace (String.sub (rawVal, i)) orelse String.sub (rawVal, i) = #",")
        then skipWsAndCommas (i + 1)
        else i
      fun scanUrl i =
        if i < n andalso not (isAsciiSpace (String.sub (rawVal, i)))
        then scanUrl (i + 1)
        else i
      fun stripTrailingCommas (s, e) =
        if e > s andalso String.sub (rawVal, e - 1) = #"," then stripTrailingCommas (s, e - 1)
        else e
      fun skipDescriptor (i, inParen) =
        if i >= n then n
        else
          let val c = String.sub (rawVal, i) in
            if inParen then skipDescriptor (i + 1, c <> #")")
            else if c = #"(" then skipDescriptor (i + 1, true)
            else if c = #"," then i + 1
            else skipDescriptor (i + 1, false)
          end
      fun loop (i, count) =
        let val start = skipWsAndCommas i in
          if start >= n then count > 0
          else
            let
              val uEnd = scanUrl start
              val hadTrailingComma = uEnd > start andalso String.sub (rawVal, uEnd - 1) = #","
              val cleanEnd = stripTrailingCommas (start, uEnd)
              val url = String.substring (rawVal, start, cleanEnd - start)
            in
              if cleanEnd <= start orelse not (isAllowedUrl allowedSchemes url) then false
              else if hadTrailingComma then loop (uEnd, count + 1)
              else loop (skipDescriptor (uEnd, false), count + 1)
            end
        end
    in
      loop (0, 0)
    end

  fun isAllowedUrlList (allowedSchemes : string list) (rawVal : string) : bool =
    let
      val toks = String.tokens isAsciiSpace rawVal
    in
      not (List.null toks) andalso List.all (isAllowedUrl allowedSchemes) toks
    end

  fun isDataAttr (name : string) : bool =
    String.isPrefix "data-" name andalso String.size name > 5

  fun isAriaAttr (name : string) : bool =
    (String.isPrefix "aria-" name andalso String.size name > 5) orelse name = "role"

  fun allowedAttrsForTag (policy : policy, tag : string) : string list =
    let
      val t = toLower tag
      fun find [] = []
        | find ((k, v) :: rest) =
            if toLower k = t then v else find rest
    in
      find (#allowedAttributes policy)
    end

  fun sanitizeAttributes (policy : policy) (elNs : Html.namespace) (tag : string) (attrs : Html.attribute list) : Html.attribute list =
    let
      val tagLower = toLower tag
      val tagAllowed = allowedAttrsForTag (policy, tagLower)
      val globalAllowed = #allowedGlobalAttributes policy
      val schemes = #allowedSchemes policy

      fun isAllowedAttrName (name : string) : bool =
        if String.isPrefix "on" name then false
        else if name = "style" orelse name = "srcdoc" then false
        else if #allowAriaAttrs policy andalso isAriaAttr name then true
        else if #allowDataAttrs policy andalso isDataAttr name then true
        else member (name, globalAllowed) orelse member (name, tagAllowed)

      fun filterAttr (attr : Html.attribute) : Html.attribute option =
        let
          val name = toLower (#localName attr)
          val fullName =
            case #prefix attr of
                SOME p => toLower p ^ ":" ^ name
              | NONE => name
          val outLocal = if elNs = Html.HtmlNs then name else #localName attr
          val keepAttr = {ns = #ns attr, prefix = #prefix attr, localName = outLocal, value = #value attr}
        in
          if elNs = Html.HtmlNs andalso #ns attr <> Html.NoNs then NONE
          else if not (isAllowedAttrName fullName) then NONE
          else if isSrcsetAttr fullName then
            if isAllowedSrcset schemes (#value attr) then SOME keepAttr else NONE
          else if isUrlListAttr fullName then
            if isAllowedUrlList schemes (#value attr) then SOME keepAttr else NONE
          else if isUrlAttr name orelse isUrlAttr fullName then
            if isAllowedUrl schemes (#value attr) then SOME keepAttr else NONE
          else
            SOME keepAttr
        end

      (* Deduplicate attributes first-wins to prevent duplicate-attribute confusion. *)
      fun filterAndDedup ([], _, accRev) = List.rev accRev
        | filterAndDedup (a :: rest, seen, accRev) =
            case filterAttr a of
                NONE => filterAndDedup (rest, seen, accRev)
              | SOME a' =>
                  let
                    val key =
                      (case #prefix a' of SOME p => toLower p ^ ":" | NONE => "") ^ toLower (#localName a')
                  in
                    if StringSet.member (seen, key) then
                      filterAndDedup (rest, seen, accRev)
                    else
                      filterAndDedup (rest, StringSet.add (seen, key), a' :: accRev)
                  end

      val filtered = filterAndDedup (attrs, StringSet.empty, [])

      val withRel =
        if elNs = Html.HtmlNs andalso tagLower = "a" then
          case #relForLinks policy of
              NONE => filtered
            | SOME relVal =>
                let
                  val hasHref = List.exists (fn a => #localName a = "href") filtered
                in
                  if not hasHref then filtered
                  else
                    let
                      val reqTokens = String.tokens isAsciiSpace (toLower relVal)
                      fun updateRel ([], found) =
                            if found then []
                            else [{ns = Html.NoNs, prefix = NONE, localName = "rel", value = relVal}]
                        | updateRel (a :: rest, found) =
                            if #localName a = "rel" then
                              if found then updateRel (rest, true)
                              else
                                let
                                  val curTokens = String.tokens isAsciiSpace (toLower (#value a))
                                  val mergedTokens =
                                    List.foldl
                                      (fn (tok, acc) => if member (tok, acc) then acc else acc @ [tok])
                                      curTokens
                                      reqTokens
                                  val mergedVal = String.concatWith " " mergedTokens
                                  val updatedAttr = {ns = #ns a, prefix = #prefix a, localName = "rel", value = mergedVal}
                                in
                                  updatedAttr :: updateRel (rest, true)
                                end
                            else
                              a :: updateRel (rest, found)
                    in
                      updateRel (filtered, false)
                    end
                end
        else filtered
    in
      withRel
    end

  fun isRawTextHtmlTag (tagLower : string) : bool =
    HtmlTables.isRawTextElement tagLower
    orelse HtmlTables.isScriptElement tagLower
    orelse HtmlTables.isPlaintextElement tagLower
    orelse tagLower = "noscript"

  fun isSafeRawTextForTag (tagLower : string, s : string) : bool =
    let
      val lower = toLower s
    in
      not (String.isSubstring ("</" ^ tagLower) lower)
      andalso (tagLower <> "script" orelse not (String.isSubstring "<!--" lower))
    end

  datatype san_frame =
      SanElem of {
        ns : Html.namespace,
        tag : string,
        tagLower : string,
        attributes : Html.attribute list,
        isRaw : bool,
        hasTemplate : bool,
        templateNodes : Html.node list,
        inTemplate : bool,
        doneChildren : Html.node list,
        pending : Html.node list list,
        doneRev : Html.node list
      }
    | SanRoot of {
        pending : Html.node list list,
        doneRev : Html.node list
      }

  fun sanitizeNodes (policy : policy) (initNodes : Html.node list) : Html.node list =
    let
      val svgAllowed =
        not (member ("svg", #dropSubtreeElements policy))
        andalso member ("svg", #allowedElements policy)
      val mathAllowed =
        not (member ("math", #dropSubtreeElements policy))
        andalso member ("math", #allowedElements policy)

      fun pushPending ([], stack) = stack
        | pushPending (xs, stack) = xs :: stack

      fun pushResult (nsOut : Html.node list, SanRoot r :: rest) =
            step (SanRoot {pending = #pending r, doneRev = List.revAppend (nsOut, #doneRev r)} :: rest)
        | pushResult (nsOut, SanElem f :: rest) =
            step (SanElem {
              ns = #ns f, tag = #tag f, tagLower = #tagLower f,
              attributes = #attributes f, isRaw = #isRaw f,
              hasTemplate = #hasTemplate f, templateNodes = #templateNodes f,
              inTemplate = #inTemplate f, doneChildren = #doneChildren f,
              pending = #pending f, doneRev = List.revAppend (nsOut, #doneRev f)
            } :: rest)
        | pushResult (nsOut, []) = nsOut

      and prependPending (extra : Html.node list, SanRoot r :: rest) =
            step (SanRoot {pending = pushPending (extra, #pending r), doneRev = #doneRev r} :: rest)
        | prependPending (extra, SanElem f :: rest) =
            step (SanElem {
              ns = #ns f, tag = #tag f, tagLower = #tagLower f,
              attributes = #attributes f, isRaw = #isRaw f,
              hasTemplate = #hasTemplate f, templateNodes = #templateNodes f,
              inTemplate = #inTemplate f, doneChildren = #doneChildren f,
              pending = pushPending (extra, #pending f), doneRev = #doneRev f
            } :: rest)
        | prependPending (_, []) = []

      and handleNode (node : Html.node, frames : san_frame list) : Html.node list =
        case node of
            Html.Text s => pushResult ([Html.Text s], frames)
          | Html.Comment c =>
              if #allowComments policy andalso HtmlTables.isSafeCommentText c then
                pushResult ([Html.Comment c], frames)
              else
                step frames
          | Html.ProcessingInstruction _ => step frames
          | Html.Element el =>
              let
                val tagLower = toLower (#tag el)
                val ns = #ns el
                val dropForeign =
                  (ns = Html.SvgNs andalso not svgAllowed)
                  orelse (ns = Html.MathMlNs andalso not mathAllowed)
              in
                if member (tagLower, #dropSubtreeElements policy) orelse dropForeign then
                  step frames
                else if member (tagLower, #allowedElements policy) then
                  let
                    val cleanAttrs = sanitizeAttributes policy ns tagLower (#attributes el)
                    val outTag = if ns = Html.HtmlNs then tagLower else #tag el
                    val isRaw = (ns = Html.HtmlNs andalso isRawTextHtmlTag tagLower)
                    val (hasTpl, tplNodes) =
                      case #templateContent el of
                          SOME tc => (true, tc)
                        | NONE => (false, [])
                    val frame = SanElem {
                      ns = ns, tag = outTag, tagLower = tagLower,
                      attributes = cleanAttrs, isRaw = isRaw,
                      hasTemplate = hasTpl, templateNodes = tplNodes,
                      inTemplate = false, doneChildren = [],
                      pending = pushPending (#children el, []), doneRev = []
                    }
                  in
                    step (frame :: frames)
                  end
                else if ns = Html.SvgNs orelse ns = Html.MathMlNs then
                  step frames
                else
                  prependPending (#children el, frames)
              end

      and step [] = []
        | step (SanRoot r :: rest) =
            (case #pending r of
                 [] => List.rev (#doneRev r)
               | [] :: moreLists =>
                   step (SanRoot {pending = moreLists, doneRev = #doneRev r} :: rest)
               | (n :: more) :: moreLists =>
                   handleNode (n, SanRoot {pending = pushPending (more, moreLists), doneRev = #doneRev r} :: rest))
        | step (SanElem f :: rest) =
            (case #pending f of
                 [] =>
                   if #hasTemplate f andalso not (#inTemplate f) then
                     step (SanElem {
                       ns = #ns f, tag = #tag f, tagLower = #tagLower f,
                       attributes = #attributes f, isRaw = #isRaw f,
                       hasTemplate = true, templateNodes = [],
                       inTemplate = true, doneChildren = List.rev (#doneRev f),
                       pending = pushPending (#templateNodes f, []), doneRev = []
                     } :: rest)
                   else
                     let
                       val rawKids = if #inTemplate f then #doneChildren f else List.rev (#doneRev f)
                       val finalKids =
                         if #isRaw f then
                           let
                             val combined = String.concat (List.mapPartial (fn Html.Text s => SOME s | _ => NONE) rawKids)
                           in
                             if combined = "" then []
                             else if isSafeRawTextForTag (#tagLower f, combined) then [Html.Text combined]
                             else []
                           end
                         else rawKids
                       val finalTpl =
                         if #hasTemplate f then SOME (List.rev (#doneRev f)) else NONE
                       val cleanElem : Html.element = {
                         ns = #ns f,
                         tag = #tag f,
                         attributes = #attributes f,
                         children = finalKids,
                         templateContent = finalTpl
                       }
                     in
                       pushResult ([Html.Element cleanElem], rest)
                     end
               | [] :: moreLists =>
                   step (SanElem {
                     ns = #ns f, tag = #tag f, tagLower = #tagLower f,
                     attributes = #attributes f, isRaw = #isRaw f,
                     hasTemplate = #hasTemplate f, templateNodes = #templateNodes f,
                     inTemplate = #inTemplate f, doneChildren = #doneChildren f,
                     pending = moreLists, doneRev = #doneRev f
                   } :: rest)
               | (n :: more) :: moreLists =>
                   handleNode (n, SanElem {
                     ns = #ns f, tag = #tag f, tagLower = #tagLower f,
                     attributes = #attributes f, isRaw = #isRaw f,
                     hasTemplate = #hasTemplate f, templateNodes = #templateNodes f,
                     inTemplate = #inTemplate f, doneChildren = #doneChildren f,
                     pending = pushPending (more, moreLists), doneRev = #doneRev f
                   } :: rest))
    in
      step [SanRoot {pending = pushPending (initNodes, []), doneRev = []}]
    end

  fun sanitizeElement (policy : policy) (el : Html.element) : Html.node list =
    sanitizeNodes policy [Html.Element el]

  fun sanitizeFragment (policy : policy) (nodes : Html.node list) : Html.node list =
    sanitizeNodes policy nodes

  fun sanitizeDocument (policy : policy) (doc : Html.document) : Html.document =
    let
      fun sanitizeDocNode (dn : Html.doc_node) : Html.doc_node list =
        case dn of
            Html.DocDoctype dt => [Html.DocDoctype dt]
          | Html.DocComment c =>
              if #allowComments policy andalso HtmlTables.isSafeCommentText c then
                [Html.DocComment c]
              else []
          | Html.DocProcessingInstruction _ => []
          | Html.DocElement el =>
              let
                val nodes = sanitizeElement policy el
              in
                List.mapPartial (fn Html.Element e => SOME (Html.DocElement e)
                                 | Html.Comment c =>
                                     if #allowComments policy andalso HtmlTables.isSafeCommentText c then
                                       SOME (Html.DocComment c)
                                     else NONE
                                 | Html.ProcessingInstruction _ => NONE
                                 | Html.Text _ => NONE) nodes
              end

      val cleanNodes = List.concat (List.map sanitizeDocNode (#nodes doc))
      val cleanBaseUri =
        case #baseUri doc of
            NONE => NONE
          | SOME u => if isAllowedUrl (#allowedSchemes policy) u then SOME u else NONE
    in
      {
        quirks = #quirks doc,
        encoding = #encoding doc,
        baseUri = cleanBaseUri,
        nodes = cleanNodes
      }
    end

  fun sanitizeHtml (policy : policy) (s : string) : string =
    let
      val nodes = Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "body"} s
      val cleanNodes = sanitizeFragment policy nodes
    in
      Html.writeFragment Html.defaultWriteConfig cleanNodes
    end

  val sanitizeString = sanitizeHtml
  fun sanitize s = sanitizeHtml defaultPolicy s
  fun sanitizeWith policy s = sanitizeHtml policy s
end
