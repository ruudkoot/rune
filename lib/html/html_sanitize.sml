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

  fun toLower s = String.map Char.toLower s

  fun member (x : string, xs : string list) : bool =
    List.exists (fn y => y = x) xs

  fun addUnique (x : string, xs : string list) : string list =
    if member (x, xs) then xs else x :: xs

  val defaultDropSubtree = [
    "script", "style", "iframe", "object", "embed", "svg", "math",
    "applet", "base", "frame", "frameset", "link", "meta",
    "noscript", "template", "portal", "noembed", "noframes"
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
      | _ => false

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
                    if Char.isAlphaNum ch orelse ch = #"+" orelse ch = #"-" orelse ch = #"." then
                      validSchemeChars (idx + 1)
                    else false
                  end
            in
              if Char.isAlpha first andalso validSchemeChars 1 then
                member (toLower candidate, allowedSchemes)
              else
                false
            end
        | SOME _ => true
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

  fun sanitizeAttributes (policy : policy) (tag : string) (attrs : Html.attribute list) : Html.attribute list =
    let
      val tagLower = toLower tag
      val tagAllowed = allowedAttrsForTag (policy, tagLower)
      val globalAllowed = #allowedGlobalAttributes policy
      val schemes = #allowedSchemes policy

      fun isAllowedAttrName (name : string) : bool =
        if String.isPrefix "on" name then false
        else if name = "style" then false
        else if #allowAriaAttrs policy andalso isAriaAttr name then true
        else if #allowDataAttrs policy andalso isDataAttr name then true
        else member (name, globalAllowed) orelse member (name, tagAllowed)

      fun filterAttr (attr : Html.attribute) : Html.attribute option =
        let
          val name = toLower (#localName attr)
        in
          if not (isAllowedAttrName name) then NONE
          else if isUrlAttr name then
            if isAllowedUrl schemes (#value attr) then
              SOME {ns = #ns attr, prefix = #prefix attr, localName = name, value = #value attr}
            else NONE
          else
            SOME {ns = #ns attr, prefix = #prefix attr, localName = name, value = #value attr}
        end

      val filtered = List.mapPartial filterAttr attrs

      val withRel =
        if tagLower = "a" then
          case #relForLinks policy of
              NONE => filtered
            | SOME relVal =>
                let
                  val hasHref = List.exists (fn a => #localName a = "href") filtered
                in
                  if not hasHref then filtered
                  else
                    let
                      val reqTokens = String.tokens Char.isSpace (toLower relVal)
                      fun updateRel ([], found) =
                            if found then []
                            else [{ns = Html.NoNs, prefix = NONE, localName = "rel", value = relVal}]
                        | updateRel (a :: rest, found) =
                            if #localName a = "rel" then
                              let
                                val curTokens = String.tokens Char.isSpace (toLower (#value a))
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

  fun sanitizeElement (policy : policy) (el : Html.element) : Html.node list =
    let
      val tagLower = toLower (#tag el)
      val ns = #ns el
    in
      if member (tagLower, #dropSubtreeElements policy) then []
      else if (ns = Html.SvgNs orelse ns = Html.MathMlNs) andalso not (member (tagLower, #allowedElements policy)) then []
      else if member (tagLower, #allowedElements policy) then
        let
          val cleanAttrs = sanitizeAttributes policy tagLower (#attributes el)
          val cleanChildren = sanitizeNodes policy (#children el)
          val cleanTemplate =
            case #templateContent el of
                NONE => NONE
              | SOME tc => SOME (sanitizeNodes policy tc)
          val cleanElem : Html.element = {
            ns = ns,
            tag = tagLower,
            attributes = cleanAttrs,
            children = cleanChildren,
            templateContent = cleanTemplate
          }
        in
          [Html.Element cleanElem]
        end
      else
        sanitizeNodes policy (#children el)
    end

  and sanitizeNode (policy : policy) (node : Html.node) : Html.node list =
    case node of
        Html.Text s => [Html.Text s]
      | Html.Comment c =>
          if #allowComments policy then
            if String.isSubstring "-->" c orelse String.isSubstring "--!>" c then []
            else [Html.Comment c]
          else []
      | Html.ProcessingInstruction _ => []
      | Html.Element el => sanitizeElement policy el

  and sanitizeNodes (policy : policy) (nodes : Html.node list) : Html.node list =
    List.concat (List.map (sanitizeNode policy) nodes)

  fun sanitizeFragment (policy : policy) (nodes : Html.node list) : Html.node list =
    sanitizeNodes policy nodes

  fun sanitizeDocument (policy : policy) (doc : Html.document) : Html.document =
    let
      fun sanitizeDocNode (dn : Html.doc_node) : Html.doc_node list =
        case dn of
            Html.DocDoctype dt => [Html.DocDoctype dt]
          | Html.DocComment c =>
              if #allowComments policy then
                if String.isSubstring "-->" c orelse String.isSubstring "--!>" c then []
                else [Html.DocComment c]
              else []
          | Html.DocProcessingInstruction _ => []
          | Html.DocElement el =>
              let
                val nodes = sanitizeElement policy el
              in
                List.mapPartial (fn Html.Element e => SOME (Html.DocElement e)
                                 | Html.Comment c =>
                                     if #allowComments policy then
                                       if String.isSubstring "-->" c orelse String.isSubstring "--!>" c then NONE
                                       else SOME (Html.DocComment c)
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
