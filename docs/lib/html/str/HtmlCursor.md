# structure HtmlCursor

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; [Structures](../structures.md) &rsaquo; **HtmlCursor**

|  |  |
| --- | --- |
| Signature | [`HTML_CURSOR`](../sig/HTML_CURSOR.md) |
| Status | required |
| Members | 40 |
| Tests | not listed |
| Source | [lib/html/html\_cursor.sml](../../../../lib/html/html_cursor.sml) |

## Synopsis

```sml
structure HtmlCursor :> HTML_CURSOR
```

## Members

What each means is on [`HTML_CURSOR`](../sig/HTML_CURSOR.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`cursor`](../sig/HTML_CURSOR.md#type-cursor) | *a type of its own* |
| val | [`ancestors`](../sig/HTML_CURSOR.md#val-ancestors) | `cursor -> cursor list` |
| val | [`ancestorsOrSelf`](../sig/HTML_CURSOR.md#val-ancestorsorself) | `cursor -> cursor list` |
| val | [`appendChild`](../sig/HTML_CURSOR.md#val-appendchild) | `Html.node -> cursor -> cursor option` |
| val | [`baseUri`](../sig/HTML_CURSOR.md#val-baseuri) | `cursor -> Uri.t option` |
| val | [`childElements`](../sig/HTML_CURSOR.md#val-childelements) | `cursor -> cursor list` |
| val | [`children`](../sig/HTML_CURSOR.md#val-children) | `cursor -> cursor list` |
| val | [`current`](../sig/HTML_CURSOR.md#val-current) | `cursor -> Html.node` |
| val | [`currentElement`](../sig/HTML_CURSOR.md#val-currentelement) | `cursor -> {attributes : {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list, children : Html.node list, ns : Html.namespace, tag : string, templateContent : Html.node list option} option` |
| val | [`delete`](../sig/HTML_CURSOR.md#val-delete) | `cursor -> cursor option` |
| val | [`descendants`](../sig/HTML_CURSOR.md#val-descendants) | `cursor -> cursor list` |
| val | [`descendantsOrSelf`](../sig/HTML_CURSOR.md#val-descendantsorself) | `cursor -> cursor list` |
| val | [`dir`](../sig/HTML_CURSOR.md#val-dir) | `cursor -> string option` |
| val | [`enterTemplate`](../sig/HTML_CURSOR.md#val-entertemplate) | `cursor -> cursor option` |
| val | [`findById`](../sig/HTML_CURSOR.md#val-findbyid) | `{baseUri : string option, encoding : WhatwgEncoding.encoding, nodes : Html.doc_node list, quirks : Html.quirks_mode} * string -> cursor option` |
| val | [`firstChild`](../sig/HTML_CURSOR.md#val-firstchild) | `cursor -> cursor option` |
| val | [`following`](../sig/HTML_CURSOR.md#val-following) | `cursor -> cursor list` |
| val | [`followingSiblings`](../sig/HTML_CURSOR.md#val-followingsiblings) | `cursor -> cursor list` |
| val | [`fromDocument`](../sig/HTML_CURSOR.md#val-fromdocument) | `{baseUri : string option, encoding : WhatwgEncoding.encoding, nodes : Html.doc_node list, quirks : Html.quirks_mode} -> cursor option` |
| val | [`fromElement`](../sig/HTML_CURSOR.md#val-fromelement) | `{attributes : {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list, children : Html.node list, ns : Html.namespace, tag : string, templateContent : Html.node list option} -> cursor` |
| val | [`insertAfter`](../sig/HTML_CURSOR.md#val-insertafter) | `Html.node -> cursor -> cursor option` |
| val | [`insertBefore`](../sig/HTML_CURSOR.md#val-insertbefore) | `Html.node -> cursor -> cursor option` |
| val | [`isInsideTemplate`](../sig/HTML_CURSOR.md#val-isinsidetemplate) | `cursor -> bool` |
| val | [`lang`](../sig/HTML_CURSOR.md#val-lang) | `cursor -> string option` |
| val | [`lastChild`](../sig/HTML_CURSOR.md#val-lastchild) | `cursor -> cursor option` |
| val | [`nextSibling`](../sig/HTML_CURSOR.md#val-nextsibling) | `cursor -> cursor option` |
| val | [`parent`](../sig/HTML_CURSOR.md#val-parent) | `cursor -> cursor option` |
| val | [`preceding`](../sig/HTML_CURSOR.md#val-preceding) | `cursor -> cursor list` |
| val | [`precedingSiblings`](../sig/HTML_CURSOR.md#val-precedingsiblings) | `cursor -> cursor list` |
| val | [`prependChild`](../sig/HTML_CURSOR.md#val-prependchild) | `Html.node -> cursor -> cursor option` |
| val | [`prevSibling`](../sig/HTML_CURSOR.md#val-prevsibling) | `cursor -> cursor option` |
| val | [`quirksMode`](../sig/HTML_CURSOR.md#val-quirksmode) | `cursor -> Html.quirks_mode` |
| val | [`remove`](../sig/HTML_CURSOR.md#val-remove) | `cursor -> cursor option` |
| val | [`removeAttr`](../sig/HTML_CURSOR.md#val-removeattr) | `string -> cursor -> cursor option` |
| val | [`replace`](../sig/HTML_CURSOR.md#val-replace) | `Html.node -> cursor -> cursor` |
| val | [`resolveHref`](../sig/HTML_CURSOR.md#val-resolvehref) | `cursor * string -> Uri.t option` |
| val | [`root`](../sig/HTML_CURSOR.md#val-root) | `cursor -> cursor` |
| val | [`setAttr`](../sig/HTML_CURSOR.md#val-setattr) | `{localName : string, ns : Html.attr_ns, prefix : string option, value : string} -> cursor -> cursor option` |
| val | [`toDocument`](../sig/HTML_CURSOR.md#val-todocument) | `cursor -> {baseUri : string option, encoding : WhatwgEncoding.encoding, nodes : Html.doc_node list, quirks : Html.quirks_mode} option` |
| val | [`toElement`](../sig/HTML_CURSOR.md#val-toelement) | `cursor -> {attributes : {localName : string, ns : Html.attr_ns, prefix : string option, value : string} list, children : Html.node list, ns : Html.namespace, tag : string, templateContent : Html.node list option}` |

---

<sub>Generated by runedoc from lib/html/html\_cursor.sml; do not edit.</sub>
