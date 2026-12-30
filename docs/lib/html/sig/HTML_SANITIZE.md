# signature HTML_SANITIZE

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML_SANITIZE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/html/html\_sanitize\_sig.sml](../../../../lib/html/html_sanitize_sig.sml) |

## Synopsis

```sml
signature HTML_SANITIZE
structure HtmlSanitize :> HTML_SANITIZE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HtmlSanitize`](../str/HtmlSanitize.md) |  | [lib/html/html\_sanitize.sml](../../../../lib/html/html_sanitize.sml) |

Allowlist-based HTML XSS sanitizer with composable policies.

Operates directly on parsed DOM trees with dangerous subtree dropping,
benign tag unwrapping, URL scheme and `srcset` validation, and mXSS-safe
serialization.

## Interface

<pre>
signature HTML_SANITIZE =
sig
  type <a href="#type-policy">policy</a>
  val <a href="#val-defaultpolicy">defaultPolicy</a> : policy
  val <a href="#val-strictpolicy">strictPolicy</a> : policy
  val <a href="#val-emptypolicy">emptyPolicy</a> : policy
  val <a href="#val-allowelements">allowElements</a> : string list -&gt; policy -&gt; policy
  val <a href="#val-removeelements">removeElements</a> : string list -&gt; policy -&gt; policy
  val <a href="#val-dropsubtreeelements">dropSubtreeElements</a> : string list -&gt; policy -&gt; policy
  val <a href="#val-dropelements">dropElements</a> : string list -&gt; policy -&gt; policy
  val <a href="#val-allowattributes">allowAttributes</a> : string * string list -&gt; policy -&gt; policy
  val <a href="#val-allowglobalattributes">allowGlobalAttributes</a> : string list -&gt; policy -&gt; policy
  val <a href="#val-allowurlschemes">allowUrlSchemes</a> : string list -&gt; policy -&gt; policy
  val <a href="#val-allowschemes">allowSchemes</a> : string list -&gt; policy -&gt; policy
  val <a href="#val-allowdataattrs">allowDataAttrs</a> : bool -&gt; policy -&gt; policy
  val <a href="#val-allowariaattrs">allowAriaAttrs</a> : bool -&gt; policy -&gt; policy
  val <a href="#val-allowcomments">allowComments</a> : bool -&gt; policy -&gt; policy
  val <a href="#val-withrelforlinks">withRelForLinks</a> : string option -&gt; policy -&gt; policy
  val <a href="#val-sanitizedocument">sanitizeDocument</a> : policy -&gt; Html.document -&gt; Html.document
  val <a href="#val-sanitizefragment">sanitizeFragment</a> : policy -&gt; Html.node list -&gt; Html.node list
  val <a href="#val-sanitizeelement">sanitizeElement</a> : policy -&gt; Html.element -&gt; Html.node list
  val <a href="#val-sanitizehtml">sanitizeHtml</a> : policy -&gt; string -&gt; string
  val <a href="#val-sanitizestring">sanitizeString</a> : policy -&gt; string -&gt; string
  val <a href="#val-sanitize">sanitize</a> : string -&gt; string
  val <a href="#val-sanitizewith">sanitizeWith</a> : policy -&gt; string -&gt; string
end
</pre>

### <a name="type-policy"></a>`policy`

```sml
type policy
```

Sanitization policy configuring allowed elements, attributes, URL schemes,
subtree-dropped tags, and link relation handling.

### <a name="val-defaultpolicy"></a>`defaultPolicy`

```sml
val defaultPolicy : policy
```

[`defaultPolicy`](#val-defaultpolicy) is the safe rich-text policy allowing standard text formatting,
links, images, and tables while dropping active content.

Form controls are not allowed. A policy that allows `select`, `button`,
[`option`](../../basis/sig/OPTION.md#type-option) and `selectedcontent` stays safe: the parser's clone of the
selected option in `selectedcontent` is sanitized like the option, and
parsing the output clones the sanitized option again.

**Example** String.size (HtmlSanitize.sanitizeHtml HtmlSanitize.defaultPolicy "\<b\>safe\</b\>") \> 0

### <a name="val-strictpolicy"></a>`strictPolicy`

```sml
val strictPolicy : policy
```

[`strictPolicy`](#val-strictpolicy) permits only inline and block text formatting without links, images,
or interactive elements.

**Example** HtmlSanitize.sanitizeHtml HtmlSanitize.strictPolicy "\<a href=\\"<https://example.com\">link</a>"> \= "link"

### <a name="val-emptypolicy"></a>`emptyPolicy`

```sml
val emptyPolicy : policy
```

[`emptyPolicy`](#val-emptypolicy) strips all markup tags (unwrapping safe text and dropping dangerous subtrees),
leaving only plain text.

**Example** HtmlSanitize.sanitizeHtml HtmlSanitize.emptyPolicy "\<b\>hello\</b\>" = "hello"

### <a name="val-allowelements"></a>`allowElements`

```sml
val allowElements : string list -> policy -> policy
```

`allowElements tags policy` adds element `tags` to the allowlist of `policy`.

**Example** HtmlSanitize.sanitizeHtml (HtmlSanitize.allowElements \["custom"\] HtmlSanitize.emptyPolicy) "\<custom\>text\</custom\>" = "\<custom\>text\</custom\>"

### <a name="val-removeelements"></a>`removeElements`

```sml
val removeElements : string list -> policy -> policy
```

`removeElements tags policy` removes element `tags` from the allowlist of `policy`.

**Example** HtmlSanitize.sanitizeHtml (HtmlSanitize.removeElements \["b"\] HtmlSanitize.defaultPolicy) "\<b\>text\</b\>" = "text"

### <a name="val-dropsubtreeelements"></a>`dropSubtreeElements`

```sml
val dropSubtreeElements : string list -> policy -> policy
```

`dropSubtreeElements tags policy` marks `tags` for subtree dropping (discarding the element and all its children).

**Example** HtmlSanitize.sanitizeHtml (HtmlSanitize.dropSubtreeElements \["aside"\] HtmlSanitize.defaultPolicy) "\<aside\>hidden\</aside\>" = ""

### <a name="val-dropelements"></a>`dropElements`

```sml
val dropElements : string list -> policy -> policy
```

`dropElements tags policy` is an alias for `dropSubtreeElements tags policy`.

**Example** HtmlSanitize.sanitizeHtml (HtmlSanitize.dropElements \["aside"\] HtmlSanitize.defaultPolicy) "\<aside\>hidden\</aside\>" = ""

### <a name="val-allowattributes"></a>`allowAttributes`

```sml
val allowAttributes : string * string list -> policy -> policy
```

`allowAttributes (tag, attrs) policy` allows `attrs` on element `tag` in `policy`.

**Example** String.size (HtmlSanitize.sanitizeHtml (HtmlSanitize.allowAttributes ("p", \["id"\]) HtmlSanitize.defaultPolicy) "\<p id=\\"x\\"\>hi\</p\>") \> 0

### <a name="val-allowglobalattributes"></a>`allowGlobalAttributes`

```sml
val allowGlobalAttributes : string list -> policy -> policy
```

`allowGlobalAttributes attrs policy` allows `attrs` on all permitted elements in `policy`.

**Example** String.size (HtmlSanitize.sanitizeHtml (HtmlSanitize.allowGlobalAttributes \["title"\] HtmlSanitize.strictPolicy) "\<b title=\\"t\\"\>b\</b\>") \> 0

### <a name="val-allowurlschemes"></a>`allowUrlSchemes`

```sml
val allowUrlSchemes : string list -> policy -> policy
```

`allowUrlSchemes schemes policy` adds URL `schemes` to the scheme allowlist in `policy`.

**Example** String.size (HtmlSanitize.sanitizeHtml (HtmlSanitize.allowUrlSchemes \["ftp"\] HtmlSanitize.defaultPolicy) "\<a href=\\"ftp://example.com\\"\>ftp\</a\>") \> 0

### <a name="val-allowschemes"></a>`allowSchemes`

```sml
val allowSchemes : string list -> policy -> policy
```

`allowSchemes schemes policy` is an alias for `allowUrlSchemes schemes policy`.

**Example** String.size (HtmlSanitize.sanitizeHtml (HtmlSanitize.allowSchemes \["ftp"\] HtmlSanitize.defaultPolicy) "\<a href=\\"ftp://example.com\\"\>ftp\</a\>") \> 0

### <a name="val-allowdataattrs"></a>`allowDataAttrs`

```sml
val allowDataAttrs : bool -> policy -> policy
```

`allowDataAttrs allow policy` configures whether `data-*` attributes are permitted on elements.

**Example** HtmlSanitize.sanitizeHtml (HtmlSanitize.allowDataAttrs true HtmlSanitize.defaultPolicy) "\<p data-user=\\"1\\"\>hi\</p\>" = "\<p data-user=\\"1\\"\>hi\</p\>"

### <a name="val-allowariaattrs"></a>`allowAriaAttrs`

```sml
val allowAriaAttrs : bool -> policy -> policy
```

`allowAriaAttrs allow policy` configures whether `aria-*` attributes and `role` are permitted.

**Example** HtmlSanitize.sanitizeHtml (HtmlSanitize.allowAriaAttrs false HtmlSanitize.defaultPolicy) "\<p aria-hidden=\\"true\\"\>hi\</p\>" = "\<p\>hi\</p\>"

### <a name="val-allowcomments"></a>`allowComments`

```sml
val allowComments : bool -> policy -> policy
```

`allowComments allow policy` configures whether HTML comments are preserved.

Processing instructions (`<?target data?>`) are never preserved.

**Example** HtmlSanitize.sanitizeHtml (HtmlSanitize.allowComments false HtmlSanitize.defaultPolicy) "\<!-- c --\>hi" = "hi"

### <a name="val-withrelforlinks"></a>`withRelForLinks`

```sml
val withRelForLinks : string option -> policy -> policy
```

`withRelForLinks relOpt policy` sets the `rel` attribute value to enforce on `<a>` elements with `href`.

**Example** HtmlSanitize.sanitizeHtml (HtmlSanitize.withRelForLinks NONE HtmlSanitize.defaultPolicy) "\<a href=\\"<https://example.com\">link</a>"> \= "\<a href=\\"<https://example.com\">link</a>">

### <a name="val-sanitizedocument"></a>`sanitizeDocument`

```sml
val sanitizeDocument : policy -> Html.document -> Html.document
```

`sanitizeDocument policy doc` sanitizes HTML document `doc` according to `policy`.

**Example** List.null (\#nodes (HtmlSanitize.sanitizeDocument HtmlSanitize.emptyPolicy {quirks = Html.NoQuirks, encoding = Encoding.Utf8, baseUri = NONE, nodes = \[\]}))

### <a name="val-sanitizefragment"></a>`sanitizeFragment`

```sml
val sanitizeFragment : policy -> Html.node list -> Html.node list
```

`sanitizeFragment policy nodes` sanitizes the HTML fragment `nodes` according to `policy`.

**Example** not (List.null (HtmlSanitize.sanitizeFragment HtmlSanitize.defaultPolicy \[Html.Text "hello"\]))

### <a name="val-sanitizeelement"></a>`sanitizeElement`

```sml
val sanitizeElement : policy -> Html.element -> Html.node list
```

`sanitizeElement policy el` sanitizes element `el`, returning its sanitized replacement node list.

**Example** List.null (HtmlSanitize.sanitizeElement HtmlSanitize.defaultPolicy {ns = Html.HtmlNs, tag = "script", attributes = \[\], children = \[Html.Text "bad"\], templateContent = NONE})

### <a name="val-sanitizehtml"></a>`sanitizeHtml`

```sml
val sanitizeHtml : policy -> string -> string
```

`sanitizeHtml policy s` parses HTML string `s` as a fragment, cleans it with `policy`, and serializes the result.

**Example** HtmlSanitize.sanitizeHtml HtmlSanitize.defaultPolicy "\<script\>bad()\</script\>\<p\>good\</p\>" = "\<p\>good\</p\>"

### <a name="val-sanitizestring"></a>`sanitizeString`

```sml
val sanitizeString : policy -> string -> string
```

`sanitizeString policy s` is an alias for `sanitizeHtml policy s`.

**Example** HtmlSanitize.sanitizeString HtmlSanitize.defaultPolicy "\<b\>ok\</b\>" = "\<b\>ok\</b\>"

### <a name="val-sanitize"></a>`sanitize`

```sml
val sanitize : string -> string
```

`sanitize s` cleans HTML string `s` using [`defaultPolicy`](#val-defaultpolicy).

**Example** HtmlSanitize.sanitize "\<script\>alert(1)\</script\>\<p\>hello\</p\>" = "\<p\>hello\</p\>"

### <a name="val-sanitizewith"></a>`sanitizeWith`

```sml
val sanitizeWith : policy -> string -> string
```

`sanitizeWith policy s` cleans HTML string `s` using `policy`.

**Example** HtmlSanitize.sanitizeWith HtmlSanitize.strictPolicy "\<b\>hi\</b\>" = "\<b\>hi\</b\>"

---

<sub>Generated by runedoc from lib/html/html\_sanitize\_sig.sml; do not edit.</sub>
