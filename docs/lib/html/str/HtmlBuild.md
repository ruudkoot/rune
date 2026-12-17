# structure HtmlBuild

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **HtmlBuild**

|  |  |
| --- | --- |
| Signature | [`HTML_BUILD`](../sig/HTML_BUILD.md) |
| Status | required |
| Members | 148 |
| Tests | not listed |
| Source | [lib/html/html\_build.sml](../../../../lib/html/html_build.sml) |

## Synopsis

```sml
structure HtmlBuild :> HTML_BUILD
```

## Members

What each means is on [`HTML_BUILD`](../sig/HTML_BUILD.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| val | [`a`](../sig/HTML_BUILD.md#val-a) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`abbr`](../sig/HTML_BUILD.md#val-abbr) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`action`](../sig/HTML_BUILD.md#val-action) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`alt`](../sig/HTML_BUILD.md#val-alt) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`ariaAttr`](../sig/HTML_BUILD.md#val-ariaattr) | `string * string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`article`](../sig/HTML_BUILD.md#val-article) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`aside`](../sig/HTML_BUILD.md#val-aside) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`async`](../sig/HTML_BUILD.md#val-async) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`attr`](../sig/HTML_BUILD.md#val-attr) | `string * string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`attrNs`](../sig/HTML_BUILD.md#val-attrns) | `Html.attr_ns * string option * string * string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`attrOpt`](../sig/HTML_BUILD.md#val-attropt) | `string * string option -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list` |
| val | [`audio`](../sig/HTML_BUILD.md#val-audio) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`base`](../sig/HTML_BUILD.md#val-base) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`blockquote`](../sig/HTML_BUILD.md#val-blockquote) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`body`](../sig/HTML_BUILD.md#val-body) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`boolAttr`](../sig/HTML_BUILD.md#val-boolattr) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`br`](../sig/HTML_BUILD.md#val-br) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`button`](../sig/HTML_BUILD.md#val-button) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`canvas`](../sig/HTML_BUILD.md#val-canvas) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`caption`](../sig/HTML_BUILD.md#val-caption) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`charset`](../sig/HTML_BUILD.md#val-charset) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`checked`](../sig/HTML_BUILD.md#val-checked) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`classes`](../sig/HTML_BUILD.md#val-classes) | `string list -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`cls`](../sig/HTML_BUILD.md#val-cls) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`code`](../sig/HTML_BUILD.md#val-code) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`col`](../sig/HTML_BUILD.md#val-col) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`colgroup`](../sig/HTML_BUILD.md#val-colgroup) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`colspan`](../sig/HTML_BUILD.md#val-colspan) | `int -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`comment`](../sig/HTML_BUILD.md#val-comment) | `string -> Html.node` |
| val | [`content`](../sig/HTML_BUILD.md#val-content) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`dataAttr`](../sig/HTML_BUILD.md#val-dataattr) | `string * string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`dd`](../sig/HTML_BUILD.md#val-dd) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`defer`](../sig/HTML_BUILD.md#val-defer) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`details`](../sig/HTML_BUILD.md#val-details) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`dialog`](../sig/HTML_BUILD.md#val-dialog) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`dir`](../sig/HTML_BUILD.md#val-dir) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`disabled`](../sig/HTML_BUILD.md#val-disabled) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`div`](../sig/HTML_BUILD.md#val-div) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`dl`](../sig/HTML_BUILD.md#val-dl) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`doc`](../sig/HTML_BUILD.md#val-doc) | `{attributes : {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list, children : Html.node list, ns : Html.namespace, tag : string, templateContent : Html.node list option} -> {baseUri : string option, encoding : WhatwgEncoding.encoding, nodes : Html.doc_node list, quirks : Html.quirks_mode}` |
| val | [`docWith`](../sig/HTML_BUILD.md#val-docwith) | `{baseUri : string option, doctype : {name : string option, publicId : string option, systemId : string option} option, epilogComments : string list, prologComments : string list, quirks : Html.quirks_mode} -> {attributes : {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list, children : Html.node list, ns : Html.namespace, tag : string, templateContent : Html.node list option} -> {baseUri : string option, encoding : WhatwgEncoding.encoding, nodes : Html.doc_node list, quirks : Html.quirks_mode}` |
| val | [`dt`](../sig/HTML_BUILD.md#val-dt) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`el`](../sig/HTML_BUILD.md#val-el) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`elem`](../sig/HTML_BUILD.md#val-elem) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> {attributes : {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list, children : Html.node list, ns : Html.namespace, tag : string, templateContent : Html.node list option}` |
| val | [`em`](../sig/HTML_BUILD.md#val-em) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`fieldset`](../sig/HTML_BUILD.md#val-fieldset) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`figcaption`](../sig/HTML_BUILD.md#val-figcaption) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`figure`](../sig/HTML_BUILD.md#val-figure) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`footer`](../sig/HTML_BUILD.md#val-footer) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`for_`](../sig/HTML_BUILD.md#val-for_) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`form`](../sig/HTML_BUILD.md#val-form) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`frag`](../sig/HTML_BUILD.md#val-frag) | `Html.node list -> Html.node list` |
| val | [`fragment`](../sig/HTML_BUILD.md#val-fragment) | `Html.node list -> Html.node list` |
| val | [`h1`](../sig/HTML_BUILD.md#val-h1) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`h2`](../sig/HTML_BUILD.md#val-h2) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`h3`](../sig/HTML_BUILD.md#val-h3) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`h4`](../sig/HTML_BUILD.md#val-h4) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`h5`](../sig/HTML_BUILD.md#val-h5) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`h6`](../sig/HTML_BUILD.md#val-h6) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`head`](../sig/HTML_BUILD.md#val-head) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`header`](../sig/HTML_BUILD.md#val-header) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`height`](../sig/HTML_BUILD.md#val-height) | `int -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`hidden`](../sig/HTML_BUILD.md#val-hidden) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`hr`](../sig/HTML_BUILD.md#val-hr) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`href`](../sig/HTML_BUILD.md#val-href) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`html`](../sig/HTML_BUILD.md#val-html) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> {attributes : {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list, children : Html.node list, ns : Html.namespace, tag : string, templateContent : Html.node list option}` |
| val | [`html5Doctype`](../sig/HTML_BUILD.md#val-html5doctype) | `{name : string option, publicId : string option, systemId : string option}` |
| val | [`httpEquiv`](../sig/HTML_BUILD.md#val-httpequiv) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`id`](../sig/HTML_BUILD.md#val-id) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`iframe`](../sig/HTML_BUILD.md#val-iframe) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`img`](../sig/HTML_BUILD.md#val-img) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`input`](../sig/HTML_BUILD.md#val-input) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`intText`](../sig/HTML_BUILD.md#val-inttext) | `int -> Html.node` |
| val | [`label`](../sig/HTML_BUILD.md#val-label) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`lang`](../sig/HTML_BUILD.md#val-lang) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`legend`](../sig/HTML_BUILD.md#val-legend) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`li`](../sig/HTML_BUILD.md#val-li) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`link`](../sig/HTML_BUILD.md#val-link) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`main`](../sig/HTML_BUILD.md#val-main) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`mark`](../sig/HTML_BUILD.md#val-mark) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`mathEl`](../sig/HTML_BUILD.md#val-mathel) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`meta`](../sig/HTML_BUILD.md#val-meta) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`method`](../sig/HTML_BUILD.md#val-method) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`multiple`](../sig/HTML_BUILD.md#val-multiple) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`name`](../sig/HTML_BUILD.md#val-name) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`nav`](../sig/HTML_BUILD.md#val-nav) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`node`](../sig/HTML_BUILD.md#val-node) | `{attributes : {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list, children : Html.node list, ns : Html.namespace, tag : string, templateContent : Html.node list option} -> Html.node` |
| val | [`noscript`](../sig/HTML_BUILD.md#val-noscript) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`novalidate`](../sig/HTML_BUILD.md#val-novalidate) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`ol`](../sig/HTML_BUILD.md#val-ol) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`open_`](../sig/HTML_BUILD.md#val-open_) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`optgroup`](../sig/HTML_BUILD.md#val-optgroup) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`option`](../sig/HTML_BUILD.md#val-option) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`p`](../sig/HTML_BUILD.md#val-p) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`page`](../sig/HTML_BUILD.md#val-page) | `{body : Html.node list, bodyAttrs : {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list, head : Html.node list, lang : string option, title : string} -> {baseUri : string option, encoding : WhatwgEncoding.encoding, nodes : Html.doc_node list, quirks : Html.quirks_mode}` |
| val | [`picture`](../sig/HTML_BUILD.md#val-picture) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`placeholder`](../sig/HTML_BUILD.md#val-placeholder) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`pre`](../sig/HTML_BUILD.md#val-pre) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`processingInstruction`](../sig/HTML_BUILD.md#val-processinginstruction) | `string -> string -> Html.node` |
| val | [`rawHtml`](../sig/HTML_BUILD.md#val-rawhtml) | `string -> Html.node list` |
| val | [`readonly`](../sig/HTML_BUILD.md#val-readonly) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`rel`](../sig/HTML_BUILD.md#val-rel) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`required`](../sig/HTML_BUILD.md#val-required) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`role`](../sig/HTML_BUILD.md#val-role) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`rowspan`](../sig/HTML_BUILD.md#val-rowspan) | `int -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`script`](../sig/HTML_BUILD.md#val-script) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> string -> Html.node` |
| val | [`scriptSrc`](../sig/HTML_BUILD.md#val-scriptsrc) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> string -> Html.node` |
| val | [`scriptText`](../sig/HTML_BUILD.md#val-scripttext) | `string -> Html.node` |
| val | [`section`](../sig/HTML_BUILD.md#val-section) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`select`](../sig/HTML_BUILD.md#val-select) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`selected`](../sig/HTML_BUILD.md#val-selected) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`selectedcontent`](../sig/HTML_BUILD.md#val-selectedcontent) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`slot`](../sig/HTML_BUILD.md#val-slot) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`small`](../sig/HTML_BUILD.md#val-small) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`source`](../sig/HTML_BUILD.md#val-source) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`span`](../sig/HTML_BUILD.md#val-span) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`src`](../sig/HTML_BUILD.md#val-src) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`strong`](../sig/HTML_BUILD.md#val-strong) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`style`](../sig/HTML_BUILD.md#val-style) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> string -> Html.node` |
| val | [`styleAttr`](../sig/HTML_BUILD.md#val-styleattr) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`styleText`](../sig/HTML_BUILD.md#val-styletext) | `string -> Html.node` |
| val | [`sub`](../sig/HTML_BUILD.md#val-sub) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`summary`](../sig/HTML_BUILD.md#val-summary) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`sup`](../sig/HTML_BUILD.md#val-sup) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`svgEl`](../sig/HTML_BUILD.md#val-svgel) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`tabindex`](../sig/HTML_BUILD.md#val-tabindex) | `int -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`table`](../sig/HTML_BUILD.md#val-table) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`target`](../sig/HTML_BUILD.md#val-target) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`tbody`](../sig/HTML_BUILD.md#val-tbody) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`td`](../sig/HTML_BUILD.md#val-td) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`template`](../sig/HTML_BUILD.md#val-template) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`text`](../sig/HTML_BUILD.md#val-text) | `string -> Html.node` |
| val | [`textarea`](../sig/HTML_BUILD.md#val-textarea) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> string -> Html.node` |
| val | [`tfoot`](../sig/HTML_BUILD.md#val-tfoot) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`th`](../sig/HTML_BUILD.md#val-th) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`thead`](../sig/HTML_BUILD.md#val-thead) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`time`](../sig/HTML_BUILD.md#val-time) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`title`](../sig/HTML_BUILD.md#val-title) | `string -> Html.node` |
| val | [`titleAttr`](../sig/HTML_BUILD.md#val-titleattr) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`tr`](../sig/HTML_BUILD.md#val-tr) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`txt`](../sig/HTML_BUILD.md#val-txt) | `string -> Html.node` |
| val | [`type_`](../sig/HTML_BUILD.md#val-type_) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`ul`](../sig/HTML_BUILD.md#val-ul) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`value`](../sig/HTML_BUILD.md#val-value) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |
| val | [`video`](../sig/HTML_BUILD.md#val-video) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node list -> Html.node` |
| val | [`voidEl`](../sig/HTML_BUILD.md#val-voidel) | `string -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`wbr`](../sig/HTML_BUILD.md#val-wbr) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} list -> Html.node` |
| val | [`width`](../sig/HTML_BUILD.md#val-width) | `int -> {localName : string, ns : Html.attr_ns, prefix : string option, value : string}` |

---

<sub>Generated by runedoc from lib/html/html\_build.sml; do not edit.</sub>
