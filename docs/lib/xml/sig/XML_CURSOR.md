# signature XML_CURSOR

[XML](../README.md) &rsaquo; XML and Web &rsaquo; **XML_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 40 of 40 entries documented |
| Tests | not listed |
| Source | [lib/xml/xml\_cursor\_sig.sml](../../../../lib/xml/xml_cursor_sig.sml) |

## Synopsis

```sml
signature XML_CURSOR
structure XmlCursor :> XML_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`XmlCursor`](../str/XmlCursor.md) |  | [lib/xml/xml\_cursor.sml](../../../../lib/xml/xml_cursor.sml) |

Pure functional Huet zipper over [`Xml.document`](../sig/XML.md#type-document) and [`Xml.element`](../sig/XML.md#type-element).

Provides O(1) parent, child and sibling navigation, all XPath document-order
axes, inherited Infoset / XDM context ([`inScopeNamespaces`](#val-inscopenamespaces), [`resolveQName`](#val-resolveqname),
[`baseUri`](#val-baseuri), [`xmlLang`](#val-xmllang), [`preserveSpace`](#val-preservespace)), ID lookup and immutable tree edits
without introducing cyclic `ref` pointers into [`Xml.node`](../sig/XML.md#type-node).

## Contents

[Focus inspection and O(1) local navigation](#focus-inspection-and-o1-local-navigation) &middot;
[XPath-aligned axes](#xpath-aligned-axes) &middot;
[Inherited Infoset / XDM context](#inherited-infoset--xdm-context) &middot;
[Functional editing and tree reconstruction](#functional-editing-and-tree-reconstruction)

## Interface

<pre>
signature XML_CURSOR =
sig
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromdocument">fromDocument</a> : Xml.document -&gt; cursor
  val <a href="#val-fromelement">fromElement</a> : Xml.element -&gt; cursor
  val <a href="#val-current">current</a> : cursor -&gt; Xml.node
  val <a href="#val-currentelement">currentElement</a> : cursor -&gt; Xml.element option
  val <a href="#val-parent">parent</a> : cursor -&gt; cursor option
  val <a href="#val-root">root</a> : cursor -&gt; cursor
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-lastchild">lastChild</a> : cursor -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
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
  val <a href="#val-inscopenamespaces">inScopeNamespaces</a> : cursor -&gt; (string option * string) list
  val <a href="#val-lookupnamespaceuri">lookupNamespaceUri</a> : cursor * string option -&gt; string option
  val <a href="#val-resolveqname">resolveQName</a> : cursor * {<a href="#fld-resolveqname.usedefault">useDefault</a> : bool} * string -&gt; XmlName.qname option
  val <a href="#val-baseuri">baseUri</a> : cursor -&gt; Uri.t option
  val <a href="#val-xmllang">xmlLang</a> : cursor -&gt; string option
  val <a href="#val-preservespace">preserveSpace</a> : cursor -&gt; bool
  val <a href="#val-findbyid">findById</a> : Xml.document * string -&gt; cursor option
  val <a href="#val-replace">replace</a> : Xml.node -&gt; cursor -&gt; cursor
  val <a href="#val-insertbefore">insertBefore</a> : Xml.node -&gt; cursor -&gt; cursor
  val <a href="#val-insertafter">insertAfter</a> : Xml.node -&gt; cursor -&gt; cursor
  val <a href="#val-prependchild">prependChild</a> : Xml.node -&gt; cursor -&gt; cursor
  val <a href="#val-appendchild">appendChild</a> : Xml.node -&gt; cursor -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
  val <a href="#val-modifyelement">modifyElement</a> : (Xml.element -&gt; Xml.element) -&gt; cursor -&gt; cursor
  val <a href="#val-setattr">setAttr</a> : XmlName.qname * string -&gt; cursor -&gt; cursor
  val <a href="#val-removeattr">removeAttr</a> : XmlName.qname -&gt; cursor -&gt; cursor
  val <a href="#val-setnamespaces">setNamespaces</a> : XmlStream.ns_decl list -&gt; cursor -&gt; cursor
  val <a href="#val-toelement">toElement</a> : cursor -&gt; Xml.element
  val <a href="#val-todocument">toDocument</a> : Xml.document * cursor -&gt; Xml.document
end
</pre>

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

A pure cursor focused on a node inside an XML tree.

### <a name="val-fromdocument"></a>`fromDocument`

```sml
val fromDocument : Xml.document -> cursor
```

`fromDocument doc` focuses on the root element of `doc`, retaining
`#baseUri doc` for [`baseUri`](#val-baseuri) resolution.

**Example** `case currentElement (fromDocument (Xml.parse "<a/>")) of SOME e => #localName (#name e) = "a" | NONE => false`

### <a name="val-fromelement"></a>`fromElement`

```sml
val fromElement : Xml.element -> cursor
```

`fromElement elem` focuses on `elem` as a standalone root element.

## Focus inspection and O(1) local navigation

### <a name="val-current"></a>`current`

```sml
val current : cursor -> Xml.node
```

`current c` is the [`Xml.node`](../sig/XML.md#type-node) currently focused by `c`.

### <a name="val-currentelement"></a>`currentElement`

```sml
val currentElement : cursor -> Xml.element option
```

`currentElement c` is `SOME e` when `current c` is `Xml.Element e`,
or `NONE` otherwise.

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

`childElements c` lists cursors for direct [`Xml.Element`](../sig/XML.md#con-element) children of `c`.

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

`descendants c` lists cursors for every strict descendant of `c` in
document (preorder) order.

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

`preceding c` lists all non-ancestor cursors occurring before `c` in
document order.

### <a name="val-following"></a>`following`

```sml
val following : cursor -> cursor list
```

`following c` lists all non-descendant cursors occurring after `c` in
document order.

## Inherited Infoset / XDM context

### <a name="val-inscopenamespaces"></a>`inScopeNamespaces`

```sml
val inScopeNamespaces : cursor -> (string option * string) list
```

`inScopeNamespaces c` returns all non-empty in-scope `(prefixOpt, uri)`
bindings at `c`, including the implicit `xml` binding.

### <a name="val-lookupnamespaceuri"></a>`lookupNamespaceUri`

```sml
val lookupNamespaceUri : cursor * string option -> string option
```

`lookupNamespaceUri (c, prefixOpt)` resolves `prefixOpt` (`NONE` for
default namespace) in the in-scope namespaces of `c`.

**Example** `lookupNamespaceUri (fromDocument (Xml.parse "<a xmlns:p=\"urn:x\"/>"), SOME "p") = SOME "urn:x"`

### <a name="val-resolveqname"></a>`resolveQName`

```sml
val resolveQName : cursor * {useDefault : bool} * string -> XmlName.qname option
```

`resolveQName (c, {useDefault}, qstr)` resolves lexical QName `qstr`
against `inScopeNamespaces c`.

Unprefixed names use the default namespace only when `useDefault = true`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolveqname.usedefault"></a>`useDefault` | `bool` |  |

### <a name="val-baseuri"></a>`baseUri`

```sml
val baseUri : cursor -> Uri.t option
```

`baseUri c` computes the effective XML Base URI at `c` by resolving
inherited `xml:base` attributes against the document base URI via [`Uri.resolve`](../../uri/sig/URI.md#val-resolve).

### <a name="val-xmllang"></a>`xmlLang`

```sml
val xmlLang : cursor -> string option
```

`xmlLang c` returns the effective inherited `xml:lang` value at `c`, or
`NONE` when unset or reset to `""`.

### <a name="val-preservespace"></a>`preserveSpace`

```sml
val preserveSpace : cursor -> bool
```

`preserveSpace c` is whether the nearest inherited `xml:space` is `"preserve"`.

### <a name="val-findbyid"></a>`findById`

```sml
val findById : Xml.document * string -> cursor option
```

`findById (doc, id)` locates the first element in `doc` carrying an `ID`
or `xml:id` attribute equal to `id`.

**Example** `isSome (findById (Xml.parse "<a xml:id=\"x1\"/>", "x1"))`

## Functional editing and tree reconstruction

### <a name="val-replace"></a>`replace`

```sml
val replace : Xml.node -> cursor -> cursor
```

`replace n c` returns a new cursor with [`current`](#val-current) replaced by `n`.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : Xml.node -> cursor -> cursor
```

`insertBefore n c` inserts sibling `n` immediately before `current c`,
keeping focus on `current c`. Raises [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) at the root.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : Xml.node -> cursor -> cursor
```

`insertAfter n c` inserts sibling `n` immediately after `current c`,
keeping focus on `current c`. Raises [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) at the root.

### <a name="val-prependchild"></a>`prependChild`

```sml
val prependChild : Xml.node -> cursor -> cursor
```

`prependChild n c` prepends `n` to the children of the focused element
(keeping focus on the element). Raises [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) if focus is not an element.

### <a name="val-appendchild"></a>`appendChild`

```sml
val appendChild : Xml.node -> cursor -> cursor
```

`appendChild n c` appends `n` to the children of the focused element
(keeping focus on the element). Raises [`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) if focus is not an element.

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` removes the focused node and returns a cursor focused on its
next sibling, previous sibling, or parent (or `NONE` if `c` is at the root).

### <a name="val-modifyelement"></a>`modifyElement`

```sml
val modifyElement : (Xml.element -> Xml.element) -> cursor -> cursor
```

`modifyElement f c` applies `f` to the focused element, raising
[`XmlPos.XmlError`](../sig/XML_POS.md#exn-xmlerror) if focus is not an [`Xml.Element`](../sig/XML.md#con-element).

### <a name="val-setattr"></a>`setAttr`

```sml
val setAttr : XmlName.qname * string -> cursor -> cursor
```

`setAttr (q, v) c` sets or replaces attribute `q` to value `v` on the
focused element (matching by expanded name `(uri, localName)`).

### <a name="val-removeattr"></a>`removeAttr`

```sml
val removeAttr : XmlName.qname -> cursor -> cursor
```

`removeAttr q c` removes any attribute matching expanded name `q` from the
focused element.

### <a name="val-setnamespaces"></a>`setNamespaces`

```sml
val setNamespaces : XmlStream.ns_decl list -> cursor -> cursor
```

`setNamespaces ns c` replaces the namespace declarations on the focused element.

### <a name="val-toelement"></a>`toElement`

```sml
val toElement : cursor -> Xml.element
```

`toElement c` zips back to the root and returns the reconstructed root
[`Xml.element`](../sig/XML.md#type-element).

### <a name="val-todocument"></a>`toDocument`

```sml
val toDocument : Xml.document * cursor -> Xml.document
```

`toDocument (origDoc, c)` zips `c` back to the root and updates `#root origDoc`,
preserving version, encoding, standalone, baseUri, prolog, doctype, and epilog.

---

<sub>Generated by runedoc from lib/xml/xml\_cursor\_sig.sml; do not edit.</sub>
