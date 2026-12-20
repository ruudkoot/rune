# signature SGML_CURSOR

[SGML](../README.md) &rsaquo; XML and Web &rsaquo; **SGML_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 35 of 35 entries documented |
| Tests | not listed |
| Source | [lib/sgml/sgml\_cursor\_sig.sml](../../../../lib/sgml/sgml_cursor_sig.sml) |

## Synopsis

```sml
signature SGML_CURSOR
structure SgmlCursor :> SGML_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SgmlCursor`](../str/SgmlCursor.md) | Pure functional Huet zipper over [`SgmlDoc.doc`](../sig/SGML_DOC.md#type-doc) and [`Sgml.document`](../sig/SGML.md#type-document). | [lib/sgml/sgml\_cursor.sml](../../../../lib/sgml/sgml_cursor.sml) |

Pure functional Huet zipper over [`SgmlDoc.doc`](../sig/SGML_DOC.md#type-doc) (supporting local surgical
lossless CST edits) and [`Sgml.document`](../sig/SGML.md#type-document) (read-only grove-ready navigation).

Provides O(1) parent, child, and sibling movement, document-order axes,
ID and `treeloc` addressing, and inherited SGML context without mutable
parent pointers, mirroring [`XmlCursor`](../../xml/str/XmlCursor.md), `YamlCursor`, `TomlCursor`,
`JsonCursor`, `MarkdownCursor`, `Asn1Cursor`, and `IniCursor`.

## Contents

[O(1) focus inspection &amp; local navigation](#o1-focus-inspection--local-navigation) &middot;
[Document-order axes &amp; HyTime-aligned addressing](#document-order-axes--hytime-aligned-addressing) &middot;
[Inherited SGML context](#inherited-sgml-context) &middot;
[Local surgical lossless edits &amp; reconstruction](#local-surgical-lossless-edits--reconstruction)

## Interface

<pre>
signature SGML_CURSOR =
sig
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromdoc">fromDoc</a> : SgmlDoc.doc -&gt; cursor
  val <a href="#val-fromdocument">fromDocument</a> : Sgml.document -&gt; cursor
  val <a href="#val-current">current</a> : cursor -&gt; Sgml.node
  val <a href="#val-currentelement">currentElement</a> : cursor -&gt; Sgml.element option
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
  val <a href="#val-findbyid">findById</a> : Sgml.document * string -&gt; cursor option
  val <a href="#val-treelocof">treeLocOf</a> : cursor -&gt; int list
  val <a href="#val-activeusemap">activeUseMap</a> : cursor -&gt; string option
  val <a href="#val-inscopeinclusions">inScopeInclusions</a> : cursor -&gt; string list
  val <a href="#val-inscopeexclusions">inScopeExclusions</a> : cursor -&gt; string list
  val <a href="#val-setattr">setAttr</a> : string * string -&gt; cursor -&gt; cursor
  val <a href="#val-removeattr">removeAttr</a> : string -&gt; cursor -&gt; cursor
  val <a href="#val-settext">setText</a> : string -&gt; cursor -&gt; cursor
  val <a href="#val-replace">replace</a> : Sgml.node -&gt; cursor -&gt; cursor
  val <a href="#val-insertbefore">insertBefore</a> : Sgml.node -&gt; cursor -&gt; cursor
  val <a href="#val-insertafter">insertAfter</a> : Sgml.node -&gt; cursor -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
  val <a href="#val-todoc">toDoc</a> : cursor -&gt; SgmlDoc.doc option
  val <a href="#val-todocument">toDocument</a> : cursor -&gt; Sgml.document
end
</pre>

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

A pure cursor focused on a node in an SGML tree or CST document.

### <a name="val-fromdoc"></a>`fromDoc`

```sml
val fromDoc : SgmlDoc.doc -> cursor
```

`fromDoc d` focuses on the governing root element of lossless CST `d`.

**Example** `Option.map #gi (SgmlCursor.currentElement (SgmlCursor.fromDoc (SgmlDoc.parse "<!DOCTYPE a [<!ELEMENT a - - (#PCDATA)>]><a>hi</a>"))) = SOME "A"`

### <a name="val-fromdocument"></a>`fromDocument`

```sml
val fromDocument : Sgml.document -> cursor
```

`fromDocument d` focuses on the governing root element of [`Sgml.document`](../sig/SGML.md#type-document).

## O(1) focus inspection &amp; local navigation

### <a name="val-current"></a>`current`

```sml
val current : cursor -> Sgml.node
```

`current c` returns the [`Sgml.node`](../sig/SGML.md#type-node) focused by `c`.

### <a name="val-currentelement"></a>`currentElement`

```sml
val currentElement : cursor -> Sgml.element option
```

`currentElement c` returns `SOME e` when `current c` is `Sgml.Element e`.

### <a name="val-parent"></a>`parent`

```sml
val parent : cursor -> cursor option
```

`parent c` moves to the enclosing element, or `NONE` at the root.

### <a name="val-root"></a>`root`

```sml
val root : cursor -> cursor
```

`root c` moves back to the root element.

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` moves to the first child of `c`, or `NONE`.

### <a name="val-lastchild"></a>`lastChild`

```sml
val lastChild : cursor -> cursor option
```

`lastChild c` moves to the last child of `c`, or `NONE`.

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

## Document-order axes &amp; HyTime-aligned addressing

### <a name="val-children"></a>`children`

```sml
val children : cursor -> cursor list
```

`children c` lists cursors for every direct child of `c`.

### <a name="val-childelements"></a>`childElements`

```sml
val childElements : cursor -> cursor list
```

`childElements c` lists cursors for direct [`Sgml.Element`](../sig/SGML.md#con-element) children of `c`.

### <a name="val-ancestors"></a>`ancestors`

```sml
val ancestors : cursor -> cursor list
```

`ancestors c` lists cursors for every ancestor of `c`, nearest parent first.

### <a name="val-ancestorsorself"></a>`ancestorsOrSelf`

```sml
val ancestorsOrSelf : cursor -> cursor list
```

`ancestorsOrSelf c` lists `c` followed by `ancestors c`.

### <a name="val-descendants"></a>`descendants`

```sml
val descendants : cursor -> cursor list
```

`descendants c` lists cursors for every strict descendant in preorder.

### <a name="val-descendantsorself"></a>`descendantsOrSelf`

```sml
val descendantsOrSelf : cursor -> cursor list
```

`descendantsOrSelf c` lists `c` followed by `descendants c` in preorder.

### <a name="val-precedingsiblings"></a>`precedingSiblings`

```sml
val precedingSiblings : cursor -> cursor list
```

`precedingSiblings c` lists preceding siblings in document order.

### <a name="val-followingsiblings"></a>`followingSiblings`

```sml
val followingSiblings : cursor -> cursor list
```

`followingSiblings c` lists following siblings in document order.

### <a name="val-preceding"></a>`preceding`

```sml
val preceding : cursor -> cursor list
```

`preceding c` lists all nodes preceding `c` in document order excluding
ancestors of `c`.

### <a name="val-following"></a>`following`

```sml
val following : cursor -> cursor list
```

`following c` lists all nodes following `c` in document order excluding
descendants of `c`.

### <a name="val-findbyid"></a>`findById`

```sml
val findById : Sgml.document * string -> cursor option
```

`findById (doc, id)` locates the first element in `doc` carrying an
`ID` attribute equal to `id`.

**Example** `isSome (SgmlCursor.findById (Sgml.parse "<!DOCTYPE a [<!ELEMENT a - - (#PCDATA)><!ATTLIST a id ID #REQUIRED>]><a id=\"x1\">hi</a>", "x1"))`

### <a name="val-treelocof"></a>`treeLocOf`

```sml
val treeLocOf : cursor -> int list
```

`treeLocOf c` returns the 1-based child-node index path from root to `c`,
counting all sibling node kinds (`Element`, [`Text`](../../basis/str/Text.md), `Comment`, `PI`, etc.).

## Inherited SGML context

### <a name="val-activeusemap"></a>`activeUseMap`

```sml
val activeUseMap : cursor -> string option
```

`activeUseMap c` returns the active `SHORTREF` map name in scope at `c`.

### <a name="val-inscopeinclusions"></a>`inScopeInclusions`

```sml
val inScopeInclusions : cursor -> string list
```

`inScopeInclusions c` returns inherited `+(...)` included element GIs.

### <a name="val-inscopeexclusions"></a>`inScopeExclusions`

```sml
val inScopeExclusions : cursor -> string list
```

`inScopeExclusions c` returns inherited `-(...)` excluded element GIs.

## Local surgical lossless edits &amp; reconstruction

### <a name="val-setattr"></a>`setAttr`

```sml
val setAttr : string * string -> cursor -> cursor
```

`setAttr (name, value) c` updates attribute `name` on the focused element.

### <a name="val-removeattr"></a>`removeAttr`

```sml
val removeAttr : string -> cursor -> cursor
```

`removeAttr name c` removes attribute `name` from the focused element.

### <a name="val-settext"></a>`setText`

```sml
val setText : string -> cursor -> cursor
```

`setText text c` replaces direct text content of the focused element.

### <a name="val-replace"></a>`replace`

```sml
val replace : Sgml.node -> cursor -> cursor
```

`replace n c` replaces the focused node with `n`.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : Sgml.node -> cursor -> cursor
```

`insertBefore n c` inserts `n` immediately before the focused node.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : Sgml.node -> cursor -> cursor
```

`insertAfter n c` inserts `n` immediately after the focused node.

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` removes the focused node and moves focus to its parent.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : cursor -> SgmlDoc.doc option
```

`toDoc c` zips back to root and returns `SOME doc` when `c` originated
from [`fromDoc`](#val-fromdoc) (or `NONE` for a read-only [`fromDocument`](#val-fromdocument) cursor).

### <a name="val-todocument"></a>`toDocument`

```sml
val toDocument : cursor -> Sgml.document
```

`toDocument c` zips back to root and returns the logical [`Sgml.document`](../sig/SGML.md#type-document).

---

<sub>Generated by runedoc from lib/sgml/sgml\_cursor\_sig.sml; do not edit.</sub>
