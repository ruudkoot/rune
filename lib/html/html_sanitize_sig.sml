(* Allowlist-based HTML XSS sanitizer with composable policies.

   Operates directly on parsed DOM trees with dangerous subtree dropping,
   benign tag unwrapping, URL scheme and `srcset` validation, and mXSS-safe
   serialization.

   Area: XML and Web *)
signature HTML_SANITIZE =
sig
  (* Sanitization policy configuring allowed elements, attributes, URL schemes,
     subtree-dropped tags, and link relation handling. *)
  type policy

  (* `defaultPolicy` is the safe rich-text policy allowing standard text formatting,
     links, images, and tables while dropping active content.

     Form controls are not allowed. A policy that allows `select`, `button`,
     `option` and `selectedcontent` stays safe: the parser's clone of the
     selected option in `selectedcontent` is sanitized like the option, and
     parsing the output clones the sanitized option again.

     Example: String.size (HtmlSanitize.sanitizeHtml HtmlSanitize.defaultPolicy "<b>safe</b>") > 0 *)
  val defaultPolicy : policy

  (* `strictPolicy` permits only inline and block text formatting without links, images,
     or interactive elements.

     Example: HtmlSanitize.sanitizeHtml HtmlSanitize.strictPolicy "<a href=\"https://example.com\">link</a>" = "link" *)
  val strictPolicy : policy

  (* `emptyPolicy` strips all markup tags (unwrapping safe text and dropping dangerous subtrees),
     leaving only plain text.

     Example: HtmlSanitize.sanitizeHtml HtmlSanitize.emptyPolicy "<b>hello</b>" = "hello" *)
  val emptyPolicy : policy

  (* `allowElements tags policy` adds element `tags` to the allowlist of `policy`.

     Example: HtmlSanitize.sanitizeHtml (HtmlSanitize.allowElements ["custom"] HtmlSanitize.emptyPolicy) "<custom>text</custom>" = "<custom>text</custom>" *)
  val allowElements : string list -> policy -> policy

  (* `removeElements tags policy` removes element `tags` from the allowlist of `policy`.

     Example: HtmlSanitize.sanitizeHtml (HtmlSanitize.removeElements ["b"] HtmlSanitize.defaultPolicy) "<b>text</b>" = "text" *)
  val removeElements : string list -> policy -> policy

  (* `dropSubtreeElements tags policy` marks `tags` for subtree dropping (discarding the element and all its children).

     Example: HtmlSanitize.sanitizeHtml (HtmlSanitize.dropSubtreeElements ["aside"] HtmlSanitize.defaultPolicy) "<aside>hidden</aside>" = "" *)
  val dropSubtreeElements : string list -> policy -> policy

  (* `dropElements tags policy` is an alias for `dropSubtreeElements tags policy`.

     Example: HtmlSanitize.sanitizeHtml (HtmlSanitize.dropElements ["aside"] HtmlSanitize.defaultPolicy) "<aside>hidden</aside>" = "" *)
  val dropElements : string list -> policy -> policy

  (* `allowAttributes (tag, attrs) policy` allows `attrs` on element `tag` in `policy`.

     Example: String.size (HtmlSanitize.sanitizeHtml (HtmlSanitize.allowAttributes ("p", ["id"]) HtmlSanitize.defaultPolicy) "<p id=\"x\">hi</p>") > 0 *)
  val allowAttributes : string * string list -> policy -> policy

  (* `allowGlobalAttributes attrs policy` allows `attrs` on all permitted elements in `policy`.

     Example: String.size (HtmlSanitize.sanitizeHtml (HtmlSanitize.allowGlobalAttributes ["title"] HtmlSanitize.strictPolicy) "<b title=\"t\">b</b>") > 0 *)
  val allowGlobalAttributes : string list -> policy -> policy

  (* `allowUrlSchemes schemes policy` adds URL `schemes` to the scheme allowlist in `policy`.

     Example: String.size (HtmlSanitize.sanitizeHtml (HtmlSanitize.allowUrlSchemes ["ftp"] HtmlSanitize.defaultPolicy) "<a href=\"ftp://example.com\">ftp</a>") > 0 *)
  val allowUrlSchemes : string list -> policy -> policy

  (* `allowSchemes schemes policy` is an alias for `allowUrlSchemes schemes policy`.

     Example: String.size (HtmlSanitize.sanitizeHtml (HtmlSanitize.allowSchemes ["ftp"] HtmlSanitize.defaultPolicy) "<a href=\"ftp://example.com\">ftp</a>") > 0 *)
  val allowSchemes : string list -> policy -> policy

  (* `allowDataAttrs allow policy` configures whether `data-*` attributes are permitted on elements.

     Example: HtmlSanitize.sanitizeHtml (HtmlSanitize.allowDataAttrs true HtmlSanitize.defaultPolicy) "<p data-user=\"1\">hi</p>" = "<p data-user=\"1\">hi</p>" *)
  val allowDataAttrs : bool -> policy -> policy

  (* `allowAriaAttrs allow policy` configures whether `aria-*` attributes and `role` are permitted.

     Example: HtmlSanitize.sanitizeHtml (HtmlSanitize.allowAriaAttrs false HtmlSanitize.defaultPolicy) "<p aria-hidden=\"true\">hi</p>" = "<p>hi</p>" *)
  val allowAriaAttrs : bool -> policy -> policy

  (* `allowComments allow policy` configures whether HTML comments are preserved.

     Processing instructions (`<?target data?>`) are never preserved.

     Example: HtmlSanitize.sanitizeHtml (HtmlSanitize.allowComments false HtmlSanitize.defaultPolicy) "<!-- c -->hi" = "hi" *)
  val allowComments : bool -> policy -> policy

  (* `withRelForLinks relOpt policy` sets the `rel` attribute value to enforce on `<a>` elements with `href`.

     Example: HtmlSanitize.sanitizeHtml (HtmlSanitize.withRelForLinks NONE HtmlSanitize.defaultPolicy) "<a href=\"https://example.com\">link</a>" = "<a href=\"https://example.com\">link</a>" *)
  val withRelForLinks : string option -> policy -> policy

  (* `sanitizeDocument policy doc` sanitizes HTML document `doc` according to `policy`.

     Example: List.null (#nodes (HtmlSanitize.sanitizeDocument HtmlSanitize.emptyPolicy {quirks = Html.NoQuirks, encoding = Encoding.Utf8, baseUri = NONE, nodes = []})) *)
  val sanitizeDocument : policy -> Html.document -> Html.document

  (* `sanitizeFragment policy nodes` sanitizes the HTML fragment `nodes` according to `policy`.

     Example: not (List.null (HtmlSanitize.sanitizeFragment HtmlSanitize.defaultPolicy [Html.Text "hello"])) *)
  val sanitizeFragment : policy -> Html.node list -> Html.node list

  (* `sanitizeElement policy el` sanitizes element `el`, returning its sanitized replacement node list.

     Example: List.null (HtmlSanitize.sanitizeElement HtmlSanitize.defaultPolicy {ns = Html.HtmlNs, tag = "script", attributes = [], children = [Html.Text "bad"], templateContent = NONE}) *)
  val sanitizeElement : policy -> Html.element -> Html.node list

  (* `sanitizeHtml policy s` parses HTML string `s` as a fragment, cleans it with `policy`, and serializes the result.

     Example: HtmlSanitize.sanitizeHtml HtmlSanitize.defaultPolicy "<script>bad()</script><p>good</p>" = "<p>good</p>" *)
  val sanitizeHtml : policy -> string -> string

  (* `sanitizeString policy s` is an alias for `sanitizeHtml policy s`.

     Example: HtmlSanitize.sanitizeString HtmlSanitize.defaultPolicy "<b>ok</b>" = "<b>ok</b>" *)
  val sanitizeString : policy -> string -> string

  (* `sanitize s` cleans HTML string `s` using `defaultPolicy`.

     Example: HtmlSanitize.sanitize "<script>alert(1)</script><p>hello</p>" = "<p>hello</p>" *)
  val sanitize : string -> string

  (* `sanitizeWith policy s` cleans HTML string `s` using `policy`.

     Example: HtmlSanitize.sanitizeWith HtmlSanitize.strictPolicy "<b>hi</b>" = "<b>hi</b>" *)
  val sanitizeWith : policy -> string -> string
end
