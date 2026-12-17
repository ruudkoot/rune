(* Declarative combinator DSL for programmatic HTML document construction.
   Enforces void-element safety, breakout rejection, and structured pages. *)

(* Implements: HTML_BUILD *)
structure HtmlBuild :> HTML_BUILD =
struct
  (* ---- Generic Attributes ---- *)

  fun attr (name, value) : Html.attribute =
    {ns = Html.NoNs, prefix = NONE, localName = name, value = value}

  fun attrNs (ns, prefix, localName, value) : Html.attribute =
    {ns = ns, prefix = prefix, localName = localName, value = value}

  fun boolAttr name = attr (name, "")

  fun attrOpt (name, opt) =
    case opt of
      SOME v => [attr (name, v)]
    | NONE => []

  fun dataAttr (name, value) =
    attr (if String.isPrefix "data-" name then name else "data-" ^ name, value)

  fun ariaAttr (name, value) =
    attr (if String.isPrefix "aria-" name then name else "aria-" ^ name, value)

  (* ---- Named HTML5 Attributes ---- *)

  fun id v = attr ("id", v)
  fun cls v = attr ("class", v)
  fun classes cs = attr ("class", String.concatWith " " cs)
  fun href v = attr ("href", v)
  fun src v = attr ("src", v)
  fun alt v = attr ("alt", v)
  fun name v = attr ("name", v)
  fun value v = attr ("value", v)
  fun type_ v = attr ("type", v)
  fun charset v = attr ("charset", v)
  fun content v = attr ("content", v)
  fun httpEquiv v = attr ("http-equiv", v)
  fun rel v = attr ("rel", v)
  fun lang v = attr ("lang", v)
  fun dir v = attr ("dir", v)
  fun titleAttr v = attr ("title", v)
  fun styleAttr v = attr ("style", v)
  fun target v = attr ("target", v)
  fun role v = attr ("role", v)
  fun tabindex n = attr ("tabindex", Int.toString n)
  fun placeholder v = attr ("placeholder", v)
  fun action v = attr ("action", v)
  fun method v = attr ("method", v)
  fun for_ v = attr ("for", v)
  fun width n = attr ("width", Int.toString n)
  fun height n = attr ("height", Int.toString n)
  fun colspan n = attr ("colspan", Int.toString n)
  fun rowspan n = attr ("rowspan", Int.toString n)

  val disabled = boolAttr "disabled"
  val checked = boolAttr "checked"
  val selected = boolAttr "selected"
  val required = boolAttr "required"
  val readonly = boolAttr "readonly"
  val hidden = boolAttr "hidden"
  val defer = boolAttr "defer"
  val async = boolAttr "async"
  val open_ = boolAttr "open"
  val multiple = boolAttr "multiple"
  val novalidate = boolAttr "novalidate"

  (* ---- Generic Node & Element Combinators ---- *)

  fun frag nodes =
    let
      fun loop [] acc = List.rev acc
        | loop (Html.Text "" :: rest) acc = loop rest acc
        | loop (Html.Text s1 :: rest) (Html.Text s0 :: acc) =
            loop rest (Html.Text (s0 ^ s1) :: acc)
        | loop (n :: rest) acc = loop rest (n :: acc)
    in
      loop nodes []
    end

  val fragment = frag

  fun elem tag attrs children =
    let
      val ltag = HtmlTables.lowerStr tag
    in
      if ltag = "template" then
        {
          ns = Html.HtmlNs,
          tag = "template",
          attributes = attrs,
          children = [],
          templateContent = SOME (frag children)
        }
      else
        {
          ns = Html.HtmlNs,
          tag = ltag,
          attributes = attrs,
          children = frag children,
          templateContent = NONE
        }
    end

  fun el tag attrs children =
    Html.Element (elem tag attrs children)

  fun voidEl tag attrs =
    if not (HtmlTables.isVoidElement tag) then
      raise HtmlPos.HtmlError {
        category = HtmlPos.Validation,
        code = "non-void-element",
        message = "Tag <" ^ tag ^ "> is not an HTML5 void element",
        span = {source = NONE, startPos = HtmlPos.start, endPos = HtmlPos.start}
      }
    else
      Html.Element {
        ns = Html.HtmlNs,
        tag = HtmlTables.lowerStr tag,
        attributes = attrs,
        children = [],
        templateContent = NONE
      }

  fun template attrs children =
    Html.Element {
      ns = Html.HtmlNs,
      tag = "template",
      attributes = attrs,
      children = [],
      templateContent = SOME (frag children)
    }

  fun svgEl tag attrs children =
    Html.Element {
      ns = Html.SvgNs,
      tag = tag,
      attributes = attrs,
      children = frag children,
      templateContent = NONE
    }

  fun mathEl tag attrs children =
    Html.Element {
      ns = Html.MathMlNs,
      tag = tag,
      attributes = attrs,
      children = frag children,
      templateContent = NONE
    }

  fun node (e : Html.element) = Html.Element e

  fun txt s = Html.Text s
  val text = txt

  fun intText n =
    let
      val s = Int.toString n
    in
      if String.isPrefix "~" s then
        Html.Text ("-" ^ String.extract (s, 1, NONE))
      else
        Html.Text s
    end

  fun comment text =
    if String.isSubstring "-->" text orelse String.isSubstring "--!>" text then
      raise HtmlPos.HtmlError {
        category = HtmlPos.Validation,
        code = "combinator-breakout",
        message = "HTML comment cannot contain '-->' or '--!>'",
        span = {source = NONE, startPos = HtmlPos.start, endPos = HtmlPos.start}
      }
    else
      Html.Comment text

  fun processingInstruction target data =
    let
      fun isStart c = Char.isAlpha c orelse c = #"_"
      fun isRest c = Char.isAlphaNum c orelse c = #"-" orelse c = #"_"
      val lowered = HtmlTables.lowerStr target
      val validTarget =
        String.size target > 0 andalso isStart (String.sub (target, 0))
        andalso CharVector.all isRest target
        andalso lowered <> "xml" andalso lowered <> "xml-stylesheet"
    in
      if not validTarget then
        raise HtmlPos.HtmlError {
          category = HtmlPos.Validation,
          code = "invalid-pi-target",
          message = "Not a valid HTML processing instruction target: " ^ target,
          span = {source = NONE, startPos = HtmlPos.start, endPos = HtmlPos.start}
        }
      else if String.isSubstring ">" data then
        raise HtmlPos.HtmlError {
          category = HtmlPos.Validation,
          code = "combinator-breakout",
          message = "HTML processing instruction data cannot contain '>'",
          span = {source = NONE, startPos = HtmlPos.start, endPos = HtmlPos.start}
        }
      else
        Html.ProcessingInstruction {target = target, data = data}
    end

  fun scriptText text =
    if String.isSubstring "</script" (HtmlTables.lowerStr text) then
      raise HtmlPos.HtmlError {
        category = HtmlPos.Validation,
        code = "combinator-breakout",
        message = "Script content cannot contain '</script'",
        span = {source = NONE, startPos = HtmlPos.start, endPos = HtmlPos.start}
      }
    else
      Html.Text text

  fun styleText text =
    if String.isSubstring "</style" (HtmlTables.lowerStr text) then
      raise HtmlPos.HtmlError {
        category = HtmlPos.Validation,
        code = "combinator-breakout",
        message = "Style content cannot contain '</style'",
        span = {source = NONE, startPos = HtmlPos.start, endPos = HtmlPos.start}
      }
    else
      Html.Text text

  fun rawHtml s =
    Html.parseFragment HtmlConfig.default {contextNs = Html.HtmlNs, contextTag = "body"} s

  (* ---- Document Constructors ---- *)

  val html5Doctype : Html.doctype = {
    name = SOME "html",
    publicId = NONE,
    systemId = NONE
  }

  fun doc root : Html.document =
    {
      quirks = Html.NoQuirks,
      encoding = WhatwgEncoding.Utf8,
      baseUri = NONE,
      nodes = [Html.DocDoctype html5Doctype, Html.DocElement root]
    }

  fun docWith {doctype, quirks, baseUri, prologComments, epilogComments} root : Html.document =
    let
      val dtNodes = case doctype of SOME dt => [Html.DocDoctype dt] | NONE => []
      val prologNodes = List.map Html.DocComment prologComments
      val rootNode = [Html.DocElement root]
      val epilogNodes = List.map Html.DocComment epilogComments
    in
      {
        quirks = quirks,
        encoding = WhatwgEncoding.Utf8,
        baseUri = baseUri,
        nodes = dtNodes @ prologNodes @ rootNode @ epilogNodes
      }
    end

  fun page {lang = langOpt, title = titleText, head = headChildren, bodyAttrs, body = bodyChildren} =
    let
      val htmlAttrs = case langOpt of SOME l => [attr ("lang", l)] | NONE => []
      val titleNode = el "title" [] [txt titleText]
      val headEl = el "head" [] (titleNode :: headChildren)
      val bodyEl = el "body" bodyAttrs bodyChildren
      val htmlRoot = elem "html" htmlAttrs [headEl, bodyEl]
    in
      doc htmlRoot
    end

  (* ---- Named Elements ---- *)

  fun html attrs children = elem "html" attrs children
  fun head attrs children = el "head" attrs children
  fun body attrs children = el "body" attrs children
  fun title s = el "title" [] [txt s]
  fun base attrs = voidEl "base" attrs
  fun link attrs = voidEl "link" attrs
  fun meta attrs = voidEl "meta" attrs
  fun style attrs s = el "style" attrs [styleText s]
  fun script attrs s = el "script" attrs [scriptText s]
  fun scriptSrc attrs srcUrl = el "script" (attr ("src", srcUrl) :: attrs) []
  fun noscript attrs children = el "noscript" attrs children

  fun header attrs children = el "header" attrs children
  fun footer attrs children = el "footer" attrs children
  fun nav attrs children = el "nav" attrs children
  fun main attrs children = el "main" attrs children
  fun section attrs children = el "section" attrs children
  fun article attrs children = el "article" attrs children
  fun aside attrs children = el "aside" attrs children
  fun h1 attrs children = el "h1" attrs children
  fun h2 attrs children = el "h2" attrs children
  fun h3 attrs children = el "h3" attrs children
  fun h4 attrs children = el "h4" attrs children
  fun h5 attrs children = el "h5" attrs children
  fun h6 attrs children = el "h6" attrs children
  fun op div attrs children = el "div" attrs children
  fun p attrs children = el "p" attrs children
  fun pre attrs children = el "pre" attrs children
  fun blockquote attrs children = el "blockquote" attrs children
  fun ul attrs children = el "ul" attrs children
  fun ol attrs children = el "ol" attrs children
  fun li attrs children = el "li" attrs children
  fun dl attrs children = el "dl" attrs children
  fun dt attrs children = el "dt" attrs children
  fun dd attrs children = el "dd" attrs children
  fun figure attrs children = el "figure" attrs children
  fun figcaption attrs children = el "figcaption" attrs children
  fun hr attrs = voidEl "hr" attrs

  fun a attrs children = el "a" attrs children
  fun span attrs children = el "span" attrs children
  fun em attrs children = el "em" attrs children
  fun strong attrs children = el "strong" attrs children
  fun small attrs children = el "small" attrs children
  fun code attrs children = el "code" attrs children
  fun mark attrs children = el "mark" attrs children
  fun abbr attrs children = el "abbr" attrs children
  fun time attrs children = el "time" attrs children
  fun sub attrs children = el "sub" attrs children
  fun sup attrs children = el "sup" attrs children
  fun br attrs = voidEl "br" attrs
  fun wbr attrs = voidEl "wbr" attrs

  fun img attrs = voidEl "img" attrs
  fun picture attrs children = el "picture" attrs children
  fun source attrs = voidEl "source" attrs
  fun iframe attrs = el "iframe" attrs []
  fun audio attrs children = el "audio" attrs children
  fun video attrs children = el "video" attrs children
  fun canvas attrs children = el "canvas" attrs children
  fun table attrs children = el "table" attrs children
  fun caption attrs children = el "caption" attrs children
  fun thead attrs children = el "thead" attrs children
  fun tbody attrs children = el "tbody" attrs children
  fun tfoot attrs children = el "tfoot" attrs children
  fun tr attrs children = el "tr" attrs children
  fun th attrs children = el "th" attrs children
  fun td attrs children = el "td" attrs children
  fun colgroup attrs children = el "colgroup" attrs children
  fun col attrs = voidEl "col" attrs
  fun form attrs children = el "form" attrs children
  fun fieldset attrs children = el "fieldset" attrs children
  fun legend attrs children = el "legend" attrs children
  fun label attrs children = el "label" attrs children
  fun input attrs = voidEl "input" attrs
  fun button attrs children = el "button" attrs children
  fun select attrs children = el "select" attrs children
  fun optgroup attrs children = el "optgroup" attrs children
  fun option attrs children = el "option" attrs children
  fun selectedcontent attrs = el "selectedcontent" attrs []
  fun textarea attrs s = el "textarea" attrs [txt s]
  fun details attrs children = el "details" attrs children
  fun summary attrs children = el "summary" attrs children
  fun dialog attrs children = el "dialog" attrs children
  fun slot attrs children = el "slot" attrs children
end
