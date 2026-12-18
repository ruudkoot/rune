# signature HTML_CURSOR

[HTML](../README.md) &rsaquo; XML and Web &rsaquo; **HTML_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/html/html\_cursor\_sig.sml](../../../../lib/html/html_cursor_sig.sml) |

## Synopsis

```sml
signature HTML_CURSOR
structure HtmlCursor :> HTML_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`HtmlCursor`](../str/HtmlCursor.md) |  | [lib/html/html\_cursor.sml](../../../../lib/html/html_cursor.sml) |

Pure Huet zipper cursor over HTML documents, elements, and inert `<template>`
fragments with XPath axes, HTML contextual resolution, and functional edits.

## Contents

[Focus inspection and O(1) local navigation](#focus-inspection-and-o1-local-navigation) &middot;
[Inert \`\<template\>\` Navigation](#inert-template-navigation) &middot;
[XPath-aligned axes](#xpath-aligned-axes) &middot;
[Contextual Resolution &amp; Lookup](#contextual-resolution--lookup) &middot;
[Functional Editing &amp; Reconstruction](#functional-editing--reconstruction)

## Interface

<pre>
signature HTML_CURSOR =
sig
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromdocument">fromDocument</a> : Html.document -&gt; cursor option
  val <a href="#val-fromelement">fromElement</a> : Html.element -&gt; cursor
  val <a href="#val-current">current</a> : cursor -&gt; Html.node
  val <a href="#val-currentelement">currentElement</a> : cursor -&gt; Html.element option
  val <a href="#val-quirksmode">quirksMode</a> : cursor -&gt; Html.quirks_mode
  val <a href="#val-parent">parent</a> : cursor -&gt; cursor option
  val <a href="#val-root">root</a> : cursor -&gt; cursor
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-lastchild">lastChild</a> : cursor -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
  val <a href="#val-entertemplate">enterTemplate</a> : cursor -&gt; cursor option
  val <a href="#val-isinsidetemplate">isInsideTemplate</a> : cursor -&gt; bool
  val <a href="#val-children">children</a> : cursor -&gt; cursor list
  val <a href="#val-childelements">childElements</a> : cursor -&gt; cursor list
  val <a href="#val-ancestors">ancestors</a> : cursor -&gt; cursor list
  val <a href="#val-ancestorsorself">ancestorsOrSelf</a> : cursor -&gt; cursor list
  val <a href="#val-descendants">descendants</a> : cursor -&gt; cursor list
  val <a href="#val-descendantsorself">descendantsOrSelf</a> : cursor -&gt; cursor list
  val <a href="#val-precedingsiblings">precedingSiblings</a> : cursor -&gt; cursor list
  val <a href="#val-followingsiblings">followingSiblings</a> : cursor -&gt; cursor list
  val <a href="#val-preceding">preceding</a> : cursor -&gt; cursor list
  val <a href="#val-following">following</a> : cursor -&gt; cursor list
  val <a href="#val-lang">lang</a> : cursor -&gt; string option
  val <a href="#val-dir">dir</a> : cursor -&gt; string option
  val <a href="#val-baseuri">baseUri</a> : cursor -&gt; Uri.t option
  val <a href="#val-resolvehref">resolveHref</a> : cursor * string -&gt; Uri.t option
  val <a href="#val-findbyid">findById</a> : Html.document * string -&gt; cursor option
  val <a href="#val-replace">replace</a> : Html.node -&gt; cursor -&gt; cursor
  val <a href="#val-insertbefore">insertBefore</a> : Html.node -&gt; cursor -&gt; cursor option
  val <a href="#val-insertafter">insertAfter</a> : Html.node -&gt; cursor -&gt; cursor option
  val <a href="#val-appendchild">appendChild</a> : Html.node -&gt; cursor -&gt; cursor option
  val <a href="#val-prependchild">prependChild</a> : Html.node -&gt; cursor -&gt; cursor option
  val <a href="#val-remove">remove</a> : cursor -&gt; cursor option
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
  val <a href="#val-setattr">setAttr</a> : Html.attribute -&gt; cursor -&gt; cursor option
  val <a href="#val-removeattr">removeAttr</a> : string -&gt; cursor -&gt; cursor option
  val <a href="#val-toelement">toElement</a> : cursor -&gt; Html.element
  val <a href="#val-todocument">toDocument</a> : cursor -&gt; Html.document option
end
</pre>

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

A pure functional cursor focused on a node inside an HTML tree.

### <a name="val-fromdocument"></a>`fromDocument`

```sml
val fromDocument : Html.document -> cursor option
```

`fromDocument doc` focuses on the root element of `doc`, returning `NONE` if the document has no root element.

### <a name="val-fromelement"></a>`fromElement`

```sml
val fromElement : Html.element -> cursor
```

`fromElement elem` focuses on `elem` as a standalone root element.

## Focus inspection and O(1) local navigation

### <a name="val-current"></a>`current`

```sml
val current : cursor -> Html.node
```

`current c` is the [`Html.node`](../sig/HTML.md#type-node) currently focused by `c`.

### <a name="val-currentelement"></a>`currentElement`

```sml
val currentElement : cursor -> Html.element option
```

`currentElement c` is `SOME e` when `current c` is `Html.Element e`, or `NONE` otherwise.

### <a name="val-quirksmode"></a>`quirksMode`

```sml
val quirksMode : cursor -> Html.quirks_mode
```

`quirksMode c` is the quirks mode of the enclosing document, or [`Html.NoQuirks`](../sig/HTML.md#con-noquirks) if created from an element.

### <a name="val-parent"></a>`parent`

```sml
val parent : cursor -> cursor option
```

`parent c` moves up to the enclosing element, or returns `NONE` at the root.

### <a name="val-root"></a>`root`

```sml
val root : cursor -> cursor
```

`root c` moves up to the root element of the tree.

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` moves to the first child of the focused element, or `NONE`.

### <a name="val-lastchild"></a>`lastChild`

```sml
val lastChild : cursor -> cursor option
```

`lastChild c` moves to the last child of the focused element, or `NONE`.

### <a name="val-nextsibling"></a>`nextSibling`

```sml
val nextSibling : cursor -> cursor option
```

`nextSibling c` moves to the immediately following sibling, or `NONE`.

### <a name="val-prevsibling"></a>`prevSibling`

```sml
val prevSibling : cursor -> cursor option
```

`prevSibling c` moves to the immediately preceding sibling, or `NONE`.

## Inert \`\<template\>\` Navigation

### <a name="val-entertemplate"></a>`enterTemplate`

```sml
val enterTemplate : cursor -> cursor option
```

`enterTemplate c` enters the inert `templateContent` fragment of a `<template>` element, focusing on its first child node.

### <a name="val-isinsidetemplate"></a>`isInsideTemplate`

```sml
val isInsideTemplate : cursor -> bool
```

`isInsideTemplate c` evaluates to `true` iff `c` is currently focused inside an inert `<template>` fragment.

## XPath-aligned axes

### <a name="val-children"></a>`children`

```sml
val children : cursor -> cursor list
```

`children c` lists cursors for every direct child of `c` in document order.

### <a name="val-childelements"></a>`childElements`

```sml
val childElements : cursor -> cursor list
```

`childElements c` lists cursors for direct [`Html.Element`](../sig/HTML.md#con-element) children of `c`.

### <a name="val-ancestors"></a>`ancestors`

```sml
val ancestors : cursor -> cursor list
```

`ancestors c` lists cursors for every ancestor of `c`, nearest parent first.

### <a name="val-ancestorsorself"></a>`ancestorsOrSelf`

```sml
val ancestorsOrSelf : cursor -> cursor list
```

`ancestorsOrSelf c` is `c :: ancestors c`.

### <a name="val-descendants"></a>`descendants`

```sml
val descendants : cursor -> cursor list
```

`descendants c` lists cursors for every strict descendant of `c` in document (preorder) order.

### <a name="val-descendantsorself"></a>`descendantsOrSelf`

```sml
val descendantsOrSelf : cursor -> cursor list
```

`descendantsOrSelf c` is `c :: descendants c`.

### <a name="val-precedingsiblings"></a>`precedingSiblings`

```sml
val precedingSiblings : cursor -> cursor list
```

`precedingSiblings c` lists sibling cursors before `c` in document order.

### <a name="val-followingsiblings"></a>`followingSiblings`

```sml
val followingSiblings : cursor -> cursor list
```

`followingSiblings c` lists sibling cursors after `c` in document order.

### <a name="val-preceding"></a>`preceding`

```sml
val preceding : cursor -> cursor list
```

`preceding c` lists all non-ancestor cursors occurring before `c` in document order.

### <a name="val-following"></a>`following`

```sml
val following : cursor -> cursor list
```

`following c` lists all non-descendant cursors occurring after `c` in document order.

## Contextual Resolution &amp; Lookup

### <a name="val-lang"></a>`lang`

```sml
val lang : cursor -> string option
```

`lang c` returns the effective inherited [`lang`](#val-lang) or `xml:lang` language tag at `c`, or `NONE` if unspecified or empty.

### <a name="val-dir"></a>`dir`

```sml
val dir : cursor -> string option
```

`dir c` returns the effective inherited text directionality (`"ltr"`, `"rtl"`, or `"auto"`) at `c`, or `NONE` if unspecified.

### <a name="val-baseuri"></a>`baseUri`

```sml
val baseUri : cursor -> Uri.t option
```

`baseUri c` returns the effective base URI at `c` per WHATWG section 4.2.2 and RFC 3986.

### <a name="val-resolvehref"></a>`resolveHref`

```sml
val resolveHref : cursor * string -> Uri.t option
```

`resolveHref (c, href)` resolves a relative or absolute URL reference against the effective `baseUri c`.

### <a name="val-findbyid"></a>`findById`

```sml
val findById : Html.document * string -> cursor option
```

`findById (doc, id)` searches the document tree for an element with matching `id`.

Strictly respects inert template boundaries: elements inside `<template>`
`templateContent` are excluded and can only be queried after focusing
inside the template via [`enterTemplate`](#val-entertemplate).

## Functional Editing &amp; Reconstruction

### <a name="val-replace"></a>`replace`

```sml
val replace : Html.node -> cursor -> cursor
```

`replace n c` returns a new cursor with [`current`](#val-current) replaced by `n`.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : Html.node -> cursor -> cursor option
```

`insertBefore n c` inserts node `n` immediately before `c` as a sibling, returning `NONE` at the root.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : Html.node -> cursor -> cursor option
```

`insertAfter n c` inserts node `n` immediately after `c` as a sibling, returning `NONE` at the root.

### <a name="val-appendchild"></a>`appendChild`

```sml
val appendChild : Html.node -> cursor -> cursor option
```

`appendChild n c` appends `n` as the last child of element `c`, or `NONE` if `c` is not an element.

### <a name="val-prependchild"></a>`prependChild`

```sml
val prependChild : Html.node -> cursor -> cursor option
```

`prependChild n c` prepends `n` as the first child of element `c`, or `NONE` if `c` is not an element.

### <a name="val-remove"></a>`remove`

```sml
val remove : cursor -> cursor option
```

`remove c` deletes the focused node and focuses on an adjacent sibling or parent, returning `NONE` at the root.

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` is an alias for `remove c`.

### <a name="val-setattr"></a>`setAttr`

```sml
val setAttr : Html.attribute -> cursor -> cursor option
```

`setAttr attr c` sets or replaces an attribute on the focused element `c`, or returns `NONE` if `c` is not an element.

### <a name="val-removeattr"></a>`removeAttr`

```sml
val removeAttr : string -> cursor -> cursor option
```

`removeAttr name c` removes an attribute matching `name` (case-insensitive in HTML) from `c`, or returns `NONE` if `c` is not an element.

### <a name="val-toelement"></a>`toElement`

```sml
val toElement : cursor -> Html.element
```

`toElement c` zips back to the root and returns the reconstructed root [`Html.element`](../sig/HTML.md#type-element).

### <a name="val-todocument"></a>`toDocument`

```sml
val toDocument : cursor -> Html.document option
```

`toDocument c` zips back to the root and returns the reconstructed [`Html.document`](../sig/HTML.md#type-document), or `NONE` if created from an element.

---

<sub>Generated by runedoc from lib/html/html\_cursor\_sig.sml; do not edit.</sub>
