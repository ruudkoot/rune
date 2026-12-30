# signature HTML_BUILD

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 148 of 148 entries documented |
| Tests | not listed |
| Source | [lib/html/html\_build\_sig.sml](../../../../lib/html/html_build_sig.sml) |

## Synopsis

```sml
signature HTML_BUILD
structure HtmlBuild :> HTML_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HtmlBuild`](../str/HtmlBuild.md) |  | [lib/html/html\_build.sml](../../../../lib/html/html_build.sml) |

Declarative combinator DSL for programmatic HTML document construction.
Enforces void-element safety, breakout rejection, and structured pages.

## Contents

[Generic Attributes](#generic-attributes) &middot;
[Named HTML5 Attributes](#named-html5-attributes) &middot;
[Generic Node &amp; Element Combinators](#generic-node--element-combinators) &middot;
[Document Constructors](#document-constructors) &middot;
[Named Elements](#named-elements)

## Interface

<pre>
signature HTML_BUILD =
sig
  val <a href="#val-attr">attr</a> : string * string -&gt; Html.attribute
  val <a href="#val-attrns">attrNs</a> : Html.attr_ns * string option * string * string -&gt; Html.attribute
  val <a href="#val-boolattr">boolAttr</a> : string -&gt; Html.attribute
  val <a href="#val-attropt">attrOpt</a> : string * string option -&gt; Html.attribute list
  val <a href="#val-dataattr">dataAttr</a> : string * string -&gt; Html.attribute
  val <a href="#val-ariaattr">ariaAttr</a> : string * string -&gt; Html.attribute
  val <a href="#val-id">id</a> : string -&gt; Html.attribute
  val <a href="#val-cls">cls</a> : string -&gt; Html.attribute
  val <a href="#val-classes">classes</a> : string list -&gt; Html.attribute
  val <a href="#val-href">href</a> : string -&gt; Html.attribute
  val <a href="#val-src">src</a> : string -&gt; Html.attribute
  val <a href="#val-alt">alt</a> : string -&gt; Html.attribute
  val <a href="#val-name">name</a> : string -&gt; Html.attribute
  val <a href="#val-value">value</a> : string -&gt; Html.attribute
  val <a href="#val-type_">type_</a> : string -&gt; Html.attribute
  val <a href="#val-charset">charset</a> : string -&gt; Html.attribute
  val <a href="#val-content">content</a> : string -&gt; Html.attribute
  val <a href="#val-httpequiv">httpEquiv</a> : string -&gt; Html.attribute
  val <a href="#val-rel">rel</a> : string -&gt; Html.attribute
  val <a href="#val-lang">lang</a> : string -&gt; Html.attribute
  val <a href="#val-dir">dir</a> : string -&gt; Html.attribute
  val <a href="#val-titleattr">titleAttr</a> : string -&gt; Html.attribute
  val <a href="#val-styleattr">styleAttr</a> : string -&gt; Html.attribute
  val <a href="#val-target">target</a> : string -&gt; Html.attribute
  val <a href="#val-role">role</a> : string -&gt; Html.attribute
  val <a href="#val-tabindex">tabindex</a> : int -&gt; Html.attribute
  val <a href="#val-placeholder">placeholder</a> : string -&gt; Html.attribute
  val <a href="#val-action">action</a> : string -&gt; Html.attribute
  val <a href="#val-method">method</a> : string -&gt; Html.attribute
  val <a href="#val-for_">for_</a> : string -&gt; Html.attribute
  val <a href="#val-width">width</a> : int -&gt; Html.attribute
  val <a href="#val-height">height</a> : int -&gt; Html.attribute
  val <a href="#val-colspan">colspan</a> : int -&gt; Html.attribute
  val <a href="#val-rowspan">rowspan</a> : int -&gt; Html.attribute
  val <a href="#val-disabled">disabled</a> : Html.attribute
  val <a href="#val-checked">checked</a> : Html.attribute
  val <a href="#val-selected">selected</a> : Html.attribute
  val <a href="#val-required">required</a> : Html.attribute
  val <a href="#val-readonly">readonly</a> : Html.attribute
  val <a href="#val-hidden">hidden</a> : Html.attribute
  val <a href="#val-defer">defer</a> : Html.attribute
  val <a href="#val-async">async</a> : Html.attribute
  val <a href="#val-open_">open_</a> : Html.attribute
  val <a href="#val-multiple">multiple</a> : Html.attribute
  val <a href="#val-novalidate">novalidate</a> : Html.attribute
  val <a href="#val-el">el</a> : string -&gt; Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-elem">elem</a> : string -&gt; Html.attribute list -&gt; Html.node list -&gt; Html.element
  val <a href="#val-voidel">voidEl</a> : string -&gt; Html.attribute list -&gt; Html.node
  val <a href="#val-template">template</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-svgel">svgEl</a> : string -&gt; Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-mathel">mathEl</a> : string -&gt; Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-node">node</a> : Html.element -&gt; Html.node
  val <a href="#val-txt">txt</a> : string -&gt; Html.node
  val <a href="#val-text">text</a> : string -&gt; Html.node
  val <a href="#val-inttext">intText</a> : int -&gt; Html.node
  val <a href="#val-comment">comment</a> : string -&gt; Html.node
  val <a href="#val-processinginstruction">processingInstruction</a> : string -&gt; string -&gt; Html.node
  val <a href="#val-scripttext">scriptText</a> : string -&gt; Html.node
  val <a href="#val-styletext">styleText</a> : string -&gt; Html.node
  val <a href="#val-rawhtml">rawHtml</a> : string -&gt; Html.node list
  val <a href="#val-frag">frag</a> : Html.node list -&gt; Html.node list
  val <a href="#val-fragment">fragment</a> : Html.node list -&gt; Html.node list
  val <a href="#val-html5doctype">html5Doctype</a> : Html.doctype
  val <a href="#val-doc">doc</a> : Html.element -&gt; Html.document
  val <a href="#val-docwith">docWith</a> : {
    <a href="#fld-docwith.doctype">doctype</a> : Html.doctype option,
    <a href="#fld-docwith.quirks">quirks</a> : Html.quirks_mode,
    <a href="#fld-docwith.baseuri">baseUri</a> : string option,
    <a href="#fld-docwith.prologcomments">prologComments</a> : string list,
    <a href="#fld-docwith.epilogcomments">epilogComments</a> : string list
  } -&gt; Html.element -&gt; Html.document
  val <a href="#val-page">page</a> : {
    <a href="#fld-page.lang">lang</a> : string option,
    <a href="#fld-page.title">title</a> : string,
    <a href="#fld-page.head">head</a> : Html.node list,
    <a href="#fld-page.bodyattrs">bodyAttrs</a> : Html.attribute list,
    <a href="#fld-page.body">body</a> : Html.node list
  } -&gt; Html.document
  val <a href="#val-html">html</a> : Html.attribute list -&gt; Html.node list -&gt; Html.element
  val <a href="#val-head">head</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-body">body</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-title">title</a> : string -&gt; Html.node
  val <a href="#val-base">base</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-link">link</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-meta">meta</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-style">style</a> : Html.attribute list -&gt; string -&gt; Html.node
  val <a href="#val-script">script</a> : Html.attribute list -&gt; string -&gt; Html.node
  val <a href="#val-scriptsrc">scriptSrc</a> : Html.attribute list -&gt; string -&gt; Html.node
  val <a href="#val-noscript">noscript</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-header">header</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-footer">footer</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-nav">nav</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-main">main</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-section">section</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-article">article</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-aside">aside</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-h1">h1</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-h2">h2</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-h3">h3</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-h4">h4</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-h5">h5</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-h6">h6</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val op <a href="#val-div">div</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-p">p</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-pre">pre</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-blockquote">blockquote</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-ul">ul</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-ol">ol</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-li">li</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-dl">dl</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-dt">dt</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-dd">dd</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-figure">figure</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-figcaption">figcaption</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-hr">hr</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-a">a</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-span">span</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-em">em</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-strong">strong</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-small">small</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-code">code</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-mark">mark</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-abbr">abbr</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-time">time</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-sub">sub</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-sup">sup</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-br">br</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-wbr">wbr</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-img">img</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-picture">picture</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-source">source</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-iframe">iframe</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-audio">audio</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-video">video</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-canvas">canvas</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-table">table</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-caption">caption</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-thead">thead</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-tbody">tbody</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-tfoot">tfoot</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-tr">tr</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-th">th</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-td">td</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-colgroup">colgroup</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-col">col</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-form">form</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-fieldset">fieldset</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-legend">legend</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-label">label</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-input">input</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-button">button</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-select">select</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-optgroup">optgroup</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-option">option</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-selectedcontent">selectedcontent</a> : Html.attribute list -&gt; Html.node
  val <a href="#val-textarea">textarea</a> : Html.attribute list -&gt; string -&gt; Html.node
  val <a href="#val-details">details</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-summary">summary</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-dialog">dialog</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
  val <a href="#val-slot">slot</a> : Html.attribute list -&gt; Html.node list -&gt; Html.node
end
</pre>

## Generic Attributes

### <a name="val-attr"></a>`attr`

```sml
val attr : string * string -> Html.attribute
```

`attr (name, value)` constructs an HTML attribute with no namespace.

### <a name="val-attrns"></a>`attrNs`

```sml
val attrNs : Html.attr_ns * string option * string * string -> Html.attribute
```

`attrNs (ns, prefixOpt, localName, value)` constructs an attribute with explicit namespace and optional prefix.

### <a name="val-boolattr"></a>`boolAttr`

```sml
val boolAttr : string -> Html.attribute
```

`boolAttr name` constructs a boolean attribute with an empty string value.

### <a name="val-attropt"></a>`attrOpt`

```sml
val attrOpt : string * string option -> Html.attribute list
```

`attrOpt (name, optValue)` returns a singleton list containing the attribute if `optValue` is `SOME`, or `[]` if `NONE`.

### <a name="val-dataattr"></a>`dataAttr`

```sml
val dataAttr : string * string -> Html.attribute
```

`dataAttr (name, value)` constructs a `data-*` custom data attribute.

### <a name="val-ariaattr"></a>`ariaAttr`

```sml
val ariaAttr : string * string -> Html.attribute
```

`ariaAttr (name, value)` constructs an `aria-*` accessibility attribute.

## Named HTML5 Attributes

### <a name="val-id"></a>`id`

```sml
val id : string -> Html.attribute
```

`id v` constructs an [`id`](#val-id) attribute.

### <a name="val-cls"></a>`cls`

```sml
val cls : string -> Html.attribute
```

`cls v` constructs a `class` attribute.

### <a name="val-classes"></a>`classes`

```sml
val classes : string list -> Html.attribute
```

`classes cs` constructs a `class` attribute from a list of class names separated by spaces.

### <a name="val-href"></a>`href`

```sml
val href : string -> Html.attribute
```

`href v` constructs an [`href`](#val-href) attribute.

### <a name="val-src"></a>`src`

```sml
val src : string -> Html.attribute
```

`src v` constructs a [`src`](#val-src) attribute.

### <a name="val-alt"></a>`alt`

```sml
val alt : string -> Html.attribute
```

`alt v` constructs an [`alt`](#val-alt) attribute.

### <a name="val-name"></a>`name`

```sml
val name : string -> Html.attribute
```

`name v` constructs a [`name`](#val-name) attribute.

### <a name="val-value"></a>`value`

```sml
val value : string -> Html.attribute
```

`value v` constructs a [`value`](#val-value) attribute.

### <a name="val-type_"></a>`type_`

```sml
val type_ : string -> Html.attribute
```

`type_ v` constructs a `type` attribute.

### <a name="val-charset"></a>`charset`

```sml
val charset : string -> Html.attribute
```

`charset v` constructs a [`charset`](#val-charset) attribute.

### <a name="val-content"></a>`content`

```sml
val content : string -> Html.attribute
```

`content v` constructs a [`content`](#val-content) attribute.

### <a name="val-httpequiv"></a>`httpEquiv`

```sml
val httpEquiv : string -> Html.attribute
```

`httpEquiv v` constructs an `http-equiv` attribute.

### <a name="val-rel"></a>`rel`

```sml
val rel : string -> Html.attribute
```

`rel v` constructs a [`rel`](#val-rel) attribute.

### <a name="val-lang"></a>`lang`

```sml
val lang : string -> Html.attribute
```

`lang v` constructs a [`lang`](#val-lang) attribute.

### <a name="val-dir"></a>`dir`

```sml
val dir : string -> Html.attribute
```

`dir v` constructs a [`dir`](#val-dir) attribute.

### <a name="val-titleattr"></a>`titleAttr`

```sml
val titleAttr : string -> Html.attribute
```

`titleAttr v` constructs a [`title`](#val-title) attribute.

### <a name="val-styleattr"></a>`styleAttr`

```sml
val styleAttr : string -> Html.attribute
```

`styleAttr v` constructs a [`style`](#val-style) attribute.

### <a name="val-target"></a>`target`

```sml
val target : string -> Html.attribute
```

`target v` constructs a [`target`](#val-target) attribute.

### <a name="val-role"></a>`role`

```sml
val role : string -> Html.attribute
```

`role v` constructs an ARIA [`role`](#val-role) attribute.

### <a name="val-tabindex"></a>`tabindex`

```sml
val tabindex : int -> Html.attribute
```

`tabindex n` constructs a [`tabindex`](#val-tabindex) attribute.

### <a name="val-placeholder"></a>`placeholder`

```sml
val placeholder : string -> Html.attribute
```

`placeholder v` constructs a [`placeholder`](#val-placeholder) attribute.

### <a name="val-action"></a>`action`

```sml
val action : string -> Html.attribute
```

`action v` constructs an [`action`](#val-action) attribute.

### <a name="val-method"></a>`method`

```sml
val method : string -> Html.attribute
```

`method v` constructs a [`method`](#val-method) attribute.

### <a name="val-for_"></a>`for_`

```sml
val for_ : string -> Html.attribute
```

`for_ v` constructs a `for` attribute.

### <a name="val-width"></a>`width`

```sml
val width : int -> Html.attribute
```

`width n` constructs a [`width`](#val-width) attribute.

### <a name="val-height"></a>`height`

```sml
val height : int -> Html.attribute
```

`height n` constructs a [`height`](#val-height) attribute.

### <a name="val-colspan"></a>`colspan`

```sml
val colspan : int -> Html.attribute
```

`colspan n` constructs a [`colspan`](#val-colspan) attribute.

### <a name="val-rowspan"></a>`rowspan`

```sml
val rowspan : int -> Html.attribute
```

`rowspan n` constructs a [`rowspan`](#val-rowspan) attribute.

### <a name="val-disabled"></a>`disabled`

```sml
val disabled : Html.attribute
```

The boolean [`disabled`](#val-disabled) attribute (`disabled=""`).

### <a name="val-checked"></a>`checked`

```sml
val checked : Html.attribute
```

The boolean [`checked`](#val-checked) attribute (`checked=""`).

### <a name="val-selected"></a>`selected`

```sml
val selected : Html.attribute
```

The boolean [`selected`](#val-selected) attribute (`selected=""`).

### <a name="val-required"></a>`required`

```sml
val required : Html.attribute
```

The boolean [`required`](#val-required) attribute (`required=""`).

### <a name="val-readonly"></a>`readonly`

```sml
val readonly : Html.attribute
```

The boolean [`readonly`](#val-readonly) attribute (`readonly=""`).

### <a name="val-hidden"></a>`hidden`

```sml
val hidden : Html.attribute
```

The boolean [`hidden`](#val-hidden) attribute (`hidden=""`).

### <a name="val-defer"></a>`defer`

```sml
val defer : Html.attribute
```

The boolean [`defer`](#val-defer) attribute (`defer=""`).

### <a name="val-async"></a>`async`

```sml
val async : Html.attribute
```

The boolean [`async`](#val-async) attribute (`async=""`).

### <a name="val-open_"></a>`open_`

```sml
val open_ : Html.attribute
```

The boolean `open` attribute (`open=""`).

### <a name="val-multiple"></a>`multiple`

```sml
val multiple : Html.attribute
```

The boolean [`multiple`](#val-multiple) attribute (`multiple=""`).

### <a name="val-novalidate"></a>`novalidate`

```sml
val novalidate : Html.attribute
```

The boolean [`novalidate`](#val-novalidate) attribute (`novalidate=""`).

## Generic Node &amp; Element Combinators

### <a name="val-el"></a>`el`

```sml
val el : string -> Html.attribute list -> Html.node list -> Html.node
```

`el tag attrs children` constructs an HTML element node.

### <a name="val-elem"></a>`elem`

```sml
val elem : string -> Html.attribute list -> Html.node list -> Html.element
```

`elem tag attrs children` constructs an HTML element record.

### <a name="val-voidel"></a>`voidEl`

```sml
val voidEl : string -> Html.attribute list -> Html.node
```

`voidEl tag attrs` constructs a void element with no children.

Enforces that `tag` is an official HTML5 void element (`area`, [`base`](#val-base),
[`br`](#val-br), [`col`](#val-col), `embed`, [`hr`](#val-hr), [`img`](#val-img), [`input`](#val-input), [`link`](#val-link), [`meta`](#val-meta), `param`,
[`source`](#val-source), `track`, [`wbr`](#val-wbr)); raises [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) if called with a
non-void tag name.

### <a name="val-template"></a>`template`

```sml
val template : Html.attribute list -> Html.node list -> Html.node
```

`template attrs children` constructs an inert `<template>` element with `children` in its `templateContent`.

### <a name="val-svgel"></a>`svgEl`

```sml
val svgEl : string -> Html.attribute list -> Html.node list -> Html.node
```

`svgEl tag attrs children` constructs an element in the SVG namespace.

### <a name="val-mathel"></a>`mathEl`

```sml
val mathEl : string -> Html.attribute list -> Html.node list -> Html.node
```

`mathEl tag attrs children` constructs an element in the MathML namespace.

### <a name="val-node"></a>`node`

```sml
val node : Html.element -> Html.node
```

`node elem` wraps an element record as an [`Html.Element`](../sig/HTML.md#con-element) node.

### <a name="val-txt"></a>`txt`

```sml
val txt : string -> Html.node
```

`txt s` constructs an [`Html.Text`](../sig/HTML.md#con-text) node.

### <a name="val-text"></a>`text`

```sml
val text : string -> Html.node
```

`text s` is an alias for `txt s`.

### <a name="val-inttext"></a>`intText`

```sml
val intText : int -> Html.node
```

`intText n` constructs `Html.Text (Int.toString n)` with ASCII `-` for negative integers.

### <a name="val-comment"></a>`comment`

```sml
val comment : string -> Html.node
```

`comment text` constructs an HTML comment node.

Raises [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) if `text` starts with `>` or `->`, contains
`<!--`, `-->`, or `--!>`, or ends with `<!-`.

### <a name="val-processinginstruction"></a>`processingInstruction`

```sml
val processingInstruction : string -> string -> Html.node
```

`processingInstruction target data` constructs a processing instruction
node, serialized as `<?target data?>`.

`target` must be what the parser accepts as a target: ASCII letters,
digits, `-` and `_`, not starting with a digit or `-`, and not `xml` or
`xml-stylesheet` in any case. Raises [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) with code
`invalid-pi-target` for any other, and with code `combinator-breakout` if
`data` contains `>`, which would end the instruction.

**Example** `Html.writeNode Html.defaultWriteConfig (HtmlBuild.processingInstruction "php" "echo 1;") = "<?php echo 1;?>"`

### <a name="val-scripttext"></a>`scriptText`

```sml
val scriptText : string -> Html.node
```

`scriptText text` constructs text for a `<script>` element.

Validates that `text` contains no `</script` (case-insensitive) breakout
sequence; raises [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) on violation.

### <a name="val-styletext"></a>`styleText`

```sml
val styleText : string -> Html.node
```

`styleText text` constructs text for a `<style>` element.

Validates that `text` contains no `</style` (case-insensitive) breakout
sequence; raises [`HtmlPos.HtmlError`](../sig/HTML_POS.md#exn-htmlerror) on violation.

### <a name="val-rawhtml"></a>`rawHtml`

```sml
val rawHtml : string -> Html.node list
```

`rawHtml s` parses an HTML fragment via the section 13.4 fragment parser in the context of `<body>`.

### <a name="val-frag"></a>`frag`

```sml
val frag : Html.node list -> Html.node list
```

`frag nodes` coalesces adjacent text nodes and eliminates empty text nodes.

### <a name="val-fragment"></a>`fragment`

```sml
val fragment : Html.node list -> Html.node list
```

`fragment nodes` is an alias for `frag nodes`.

## Document Constructors

### <a name="val-html5doctype"></a>`html5Doctype`

```sml
val html5Doctype : Html.doctype
```

The standard HTML5 doctype `<!DOCTYPE html>`.

### <a name="val-doc"></a>`doc`

```sml
val doc : Html.element -> Html.document
```

`doc root` constructs an [`Html.document`](../sig/HTML.md#type-document) with standard HTML5 doctype and `root` element.

### <a name="val-docwith"></a>`docWith`

```sml
val docWith : {
  doctype : Html.doctype option,
  quirks : Html.quirks_mode,
  baseUri : string option,
  prologComments : string list,
  epilogComments : string list
} -> Html.element -> Html.document
```

`docWith opts root` constructs an [`Html.document`](../sig/HTML.md#type-document) with custom doctype, quirks mode, base URI, and comment nodes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-docwith.doctype"></a>`doctype` | `Html.doctype option` |  |
| <a name="fld-docwith.quirks"></a>`quirks` | `Html.quirks_mode` |  |
| <a name="fld-docwith.baseuri"></a>`baseUri` | `string option` |  |
| <a name="fld-docwith.prologcomments"></a>`prologComments` | `string list` |  |
| <a name="fld-docwith.epilogcomments"></a>`epilogComments` | `string list` |  |

### <a name="val-page"></a>`page`

```sml
val page : {
  lang : string option,
  title : string,
  head : Html.node list,
  bodyAttrs : Html.attribute list,
  body : Html.node list
} -> Html.document
```

`page opts` constructs a complete HTML document with `<html>`, `<head>`, `<title>`, and `<body>`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-page.lang"></a>`lang` | `string option` |  |
| <a name="fld-page.title"></a>`title` | `string` |  |
| <a name="fld-page.head"></a>`head` | `Html.node list` |  |
| <a name="fld-page.bodyattrs"></a>`bodyAttrs` | `Html.attribute list` |  |
| <a name="fld-page.body"></a>`body` | `Html.node list` |  |

## Named Elements

### <a name="val-html"></a>`html`

```sml
val html : Html.attribute list -> Html.node list -> Html.element
```

`html attrs children` constructs an `<html>` element.

### <a name="val-head"></a>`head`

```sml
val head : Html.attribute list -> Html.node list -> Html.node
```

`head attrs children` constructs a `<head>` element node.

### <a name="val-body"></a>`body`

```sml
val body : Html.attribute list -> Html.node list -> Html.node
```

`body attrs children` constructs a `<body>` element node.

### <a name="val-title"></a>`title`

```sml
val title : string -> Html.node
```

`title s` constructs a `<title>` element node containing text `s`.

### <a name="val-base"></a>`base`

```sml
val base : Html.attribute list -> Html.node
```

`base attrs` constructs a void `<base>` element node.

### <a name="val-link"></a>`link`

```sml
val link : Html.attribute list -> Html.node
```

`link attrs` constructs a void `<link>` element node.

### <a name="val-meta"></a>`meta`

```sml
val meta : Html.attribute list -> Html.node
```

`meta attrs` constructs a void `<meta>` element node.

### <a name="val-style"></a>`style`

```sml
val style : Html.attribute list -> string -> Html.node
```

`style attrs s` constructs a `<style>` element node containing `s`.

### <a name="val-script"></a>`script`

```sml
val script : Html.attribute list -> string -> Html.node
```

`script attrs s` constructs an inline `<script>` element node containing `s`.

### <a name="val-scriptsrc"></a>`scriptSrc`

```sml
val scriptSrc : Html.attribute list -> string -> Html.node
```

`scriptSrc attrs srcUrl` constructs an external `<script src="...">` element node.

### <a name="val-noscript"></a>`noscript`

```sml
val noscript : Html.attribute list -> Html.node list -> Html.node
```

`noscript attrs children` constructs a `<noscript>` element node.

### <a name="val-header"></a>`header`

```sml
val header : Html.attribute list -> Html.node list -> Html.node
```

`header attrs children` constructs a `<header>` element node.

### <a name="val-footer"></a>`footer`

```sml
val footer : Html.attribute list -> Html.node list -> Html.node
```

`footer attrs children` constructs a `<footer>` element node.

### <a name="val-nav"></a>`nav`

```sml
val nav : Html.attribute list -> Html.node list -> Html.node
```

`nav attrs children` constructs a `<nav>` element node.

### <a name="val-main"></a>`main`

```sml
val main : Html.attribute list -> Html.node list -> Html.node
```

`main attrs children` constructs a `<main>` element node.

### <a name="val-section"></a>`section`

```sml
val section : Html.attribute list -> Html.node list -> Html.node
```

`section attrs children` constructs a `<section>` element node.

### <a name="val-article"></a>`article`

```sml
val article : Html.attribute list -> Html.node list -> Html.node
```

`article attrs children` constructs an `<article>` element node.

### <a name="val-aside"></a>`aside`

```sml
val aside : Html.attribute list -> Html.node list -> Html.node
```

`aside attrs children` constructs an `<aside>` element node.

### <a name="val-h1"></a>`h1`

```sml
val h1 : Html.attribute list -> Html.node list -> Html.node
```

`h1 attrs children` constructs an `<h1>` element node.

### <a name="val-h2"></a>`h2`

```sml
val h2 : Html.attribute list -> Html.node list -> Html.node
```

`h2 attrs children` constructs an `<h2>` element node.

### <a name="val-h3"></a>`h3`

```sml
val h3 : Html.attribute list -> Html.node list -> Html.node
```

`h3 attrs children` constructs an `<h3>` element node.

### <a name="val-h4"></a>`h4`

```sml
val h4 : Html.attribute list -> Html.node list -> Html.node
```

`h4 attrs children` constructs an `<h4>` element node.

### <a name="val-h5"></a>`h5`

```sml
val h5 : Html.attribute list -> Html.node list -> Html.node
```

`h5 attrs children` constructs an `<h5>` element node.

### <a name="val-h6"></a>`h6`

```sml
val h6 : Html.attribute list -> Html.node list -> Html.node
```

`h6 attrs children` constructs an `<h6>` element node.

### <a name="val-div"></a>`div`

```sml
val op div : Html.attribute list -> Html.node list -> Html.node
```

`op div attrs children` constructs a `<div>` element node.

### <a name="val-p"></a>`p`

```sml
val p : Html.attribute list -> Html.node list -> Html.node
```

`p attrs children` constructs a `<p>` element node.

### <a name="val-pre"></a>`pre`

```sml
val pre : Html.attribute list -> Html.node list -> Html.node
```

`pre attrs children` constructs a `<pre>` element node.

### <a name="val-blockquote"></a>`blockquote`

```sml
val blockquote : Html.attribute list -> Html.node list -> Html.node
```

`blockquote attrs children` constructs a `<blockquote>` element node.

### <a name="val-ul"></a>`ul`

```sml
val ul : Html.attribute list -> Html.node list -> Html.node
```

`ul attrs children` constructs a `<ul>` element node.

### <a name="val-ol"></a>`ol`

```sml
val ol : Html.attribute list -> Html.node list -> Html.node
```

`ol attrs children` constructs an `<ol>` element node.

### <a name="val-li"></a>`li`

```sml
val li : Html.attribute list -> Html.node list -> Html.node
```

`li attrs children` constructs an `<li>` element node.

### <a name="val-dl"></a>`dl`

```sml
val dl : Html.attribute list -> Html.node list -> Html.node
```

`dl attrs children` constructs a `<dl>` element node.

### <a name="val-dt"></a>`dt`

```sml
val dt : Html.attribute list -> Html.node list -> Html.node
```

`dt attrs children` constructs a `<dt>` element node.

### <a name="val-dd"></a>`dd`

```sml
val dd : Html.attribute list -> Html.node list -> Html.node
```

`dd attrs children` constructs a `<dd>` element node.

### <a name="val-figure"></a>`figure`

```sml
val figure : Html.attribute list -> Html.node list -> Html.node
```

`figure attrs children` constructs a `<figure>` element node.

### <a name="val-figcaption"></a>`figcaption`

```sml
val figcaption : Html.attribute list -> Html.node list -> Html.node
```

`figcaption attrs children` constructs a `<figcaption>` element node.

### <a name="val-hr"></a>`hr`

```sml
val hr : Html.attribute list -> Html.node
```

`hr attrs` constructs a void `<hr>` element node.

### <a name="val-a"></a>`a`

```sml
val a : Html.attribute list -> Html.node list -> Html.node
```

`a attrs children` constructs an `<a>` element node.

### <a name="val-span"></a>`span`

```sml
val span : Html.attribute list -> Html.node list -> Html.node
```

`span attrs children` constructs a `<span>` element node.

### <a name="val-em"></a>`em`

```sml
val em : Html.attribute list -> Html.node list -> Html.node
```

`em attrs children` constructs an `<em>` element node.

### <a name="val-strong"></a>`strong`

```sml
val strong : Html.attribute list -> Html.node list -> Html.node
```

`strong attrs children` constructs a `<strong>` element node.

### <a name="val-small"></a>`small`

```sml
val small : Html.attribute list -> Html.node list -> Html.node
```

`small attrs children` constructs a `<small>` element node.

### <a name="val-code"></a>`code`

```sml
val code : Html.attribute list -> Html.node list -> Html.node
```

`code attrs children` constructs a `<code>` element node.

### <a name="val-mark"></a>`mark`

```sml
val mark : Html.attribute list -> Html.node list -> Html.node
```

`mark attrs children` constructs a `<mark>` element node.

### <a name="val-abbr"></a>`abbr`

```sml
val abbr : Html.attribute list -> Html.node list -> Html.node
```

`abbr attrs children` constructs an `<abbr>` element node.

### <a name="val-time"></a>`time`

```sml
val time : Html.attribute list -> Html.node list -> Html.node
```

`time attrs children` constructs a `<time>` element node.

### <a name="val-sub"></a>`sub`

```sml
val sub : Html.attribute list -> Html.node list -> Html.node
```

`sub attrs children` constructs a `<sub>` element node.

### <a name="val-sup"></a>`sup`

```sml
val sup : Html.attribute list -> Html.node list -> Html.node
```

`sup attrs children` constructs a `<sup>` element node.

### <a name="val-br"></a>`br`

```sml
val br : Html.attribute list -> Html.node
```

`br attrs` constructs a void `<br>` element node.

### <a name="val-wbr"></a>`wbr`

```sml
val wbr : Html.attribute list -> Html.node
```

`wbr attrs` constructs a void `<wbr>` element node.

### <a name="val-img"></a>`img`

```sml
val img : Html.attribute list -> Html.node
```

`img attrs` constructs a void `<img>` element node.

### <a name="val-picture"></a>`picture`

```sml
val picture : Html.attribute list -> Html.node list -> Html.node
```

`picture attrs children` constructs a `<picture>` element node.

### <a name="val-source"></a>`source`

```sml
val source : Html.attribute list -> Html.node
```

`source attrs` constructs a void `<source>` element node.

### <a name="val-iframe"></a>`iframe`

```sml
val iframe : Html.attribute list -> Html.node
```

`iframe attrs` constructs an `<iframe>` element node.

### <a name="val-audio"></a>`audio`

```sml
val audio : Html.attribute list -> Html.node list -> Html.node
```

`audio attrs children` constructs an `<audio>` element node.

### <a name="val-video"></a>`video`

```sml
val video : Html.attribute list -> Html.node list -> Html.node
```

`video attrs children` constructs a `<video>` element node.

### <a name="val-canvas"></a>`canvas`

```sml
val canvas : Html.attribute list -> Html.node list -> Html.node
```

`canvas attrs children` constructs a `<canvas>` element node.

### <a name="val-table"></a>`table`

```sml
val table : Html.attribute list -> Html.node list -> Html.node
```

`table attrs children` constructs a `<table>` element node.

### <a name="val-caption"></a>`caption`

```sml
val caption : Html.attribute list -> Html.node list -> Html.node
```

`caption attrs children` constructs a `<caption>` element node.

### <a name="val-thead"></a>`thead`

```sml
val thead : Html.attribute list -> Html.node list -> Html.node
```

`thead attrs children` constructs a `<thead>` element node.

### <a name="val-tbody"></a>`tbody`

```sml
val tbody : Html.attribute list -> Html.node list -> Html.node
```

`tbody attrs children` constructs a `<tbody>` element node.

### <a name="val-tfoot"></a>`tfoot`

```sml
val tfoot : Html.attribute list -> Html.node list -> Html.node
```

`tfoot attrs children` constructs a `<tfoot>` element node.

### <a name="val-tr"></a>`tr`

```sml
val tr : Html.attribute list -> Html.node list -> Html.node
```

`tr attrs children` constructs a `<tr>` element node.

### <a name="val-th"></a>`th`

```sml
val th : Html.attribute list -> Html.node list -> Html.node
```

`th attrs children` constructs a `<th>` element node.

### <a name="val-td"></a>`td`

```sml
val td : Html.attribute list -> Html.node list -> Html.node
```

`td attrs children` constructs a `<td>` element node.

### <a name="val-colgroup"></a>`colgroup`

```sml
val colgroup : Html.attribute list -> Html.node list -> Html.node
```

`colgroup attrs children` constructs a `<colgroup>` element node.

### <a name="val-col"></a>`col`

```sml
val col : Html.attribute list -> Html.node
```

`col attrs` constructs a void `<col>` element node.

### <a name="val-form"></a>`form`

```sml
val form : Html.attribute list -> Html.node list -> Html.node
```

`form attrs children` constructs a `<form>` element node.

### <a name="val-fieldset"></a>`fieldset`

```sml
val fieldset : Html.attribute list -> Html.node list -> Html.node
```

`fieldset attrs children` constructs a `<fieldset>` element node.

### <a name="val-legend"></a>`legend`

```sml
val legend : Html.attribute list -> Html.node list -> Html.node
```

`legend attrs children` constructs a `<legend>` element node.

### <a name="val-label"></a>`label`

```sml
val label : Html.attribute list -> Html.node list -> Html.node
```

`label attrs children` constructs a `<label>` element node.

### <a name="val-input"></a>`input`

```sml
val input : Html.attribute list -> Html.node
```

`input attrs` constructs a void `<input>` element node.

### <a name="val-button"></a>`button`

```sml
val button : Html.attribute list -> Html.node list -> Html.node
```

`button attrs children` constructs a `<button>` element node.

### <a name="val-select"></a>`select`

```sml
val select : Html.attribute list -> Html.node list -> Html.node
```

`select attrs children` constructs a `<select>` element node.

### <a name="val-optgroup"></a>`optgroup`

```sml
val optgroup : Html.attribute list -> Html.node list -> Html.node
```

`optgroup attrs children` constructs an `<optgroup>` element node.

### <a name="val-option"></a>`option`

```sml
val option : Html.attribute list -> Html.node list -> Html.node
```

`option attrs children` constructs an `<option>` element node.

### <a name="val-selectedcontent"></a>`selectedcontent`

```sml
val selectedcontent : Html.attribute list -> Html.node
```

`selectedcontent attrs` constructs an empty `<selectedcontent>` element node.

Belongs in the `<button>` that is the first child of a `<select>`
(customizable select). Its content model is nothing: the parser fills
it with a clone of the selected option's children, so the node is built
empty and gets its content when the serialized document is parsed.

**Example** `Html.writeNode Html.defaultWriteConfig (HtmlBuild.selectedcontent []) = "<selectedcontent></selectedcontent>"`

### <a name="val-textarea"></a>`textarea`

```sml
val textarea : Html.attribute list -> string -> Html.node
```

`textarea attrs s` constructs a `<textarea>` element node containing text `s`.

### <a name="val-details"></a>`details`

```sml
val details : Html.attribute list -> Html.node list -> Html.node
```

`details attrs children` constructs a `<details>` element node.

### <a name="val-summary"></a>`summary`

```sml
val summary : Html.attribute list -> Html.node list -> Html.node
```

`summary attrs children` constructs a `<summary>` element node.

### <a name="val-dialog"></a>`dialog`

```sml
val dialog : Html.attribute list -> Html.node list -> Html.node
```

`dialog attrs children` constructs a `<dialog>` element node.

### <a name="val-slot"></a>`slot`

```sml
val slot : Html.attribute list -> Html.node list -> Html.node
```

`slot attrs children` constructs a `<slot>` element node.

---

<sub>Generated by runedoc from lib/html/html\_build\_sig.sml; do not edit.</sub>
