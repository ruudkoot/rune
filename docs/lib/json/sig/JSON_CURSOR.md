# signature JSON_CURSOR

[JSON](../README.md) &rsaquo; Data formats &rsaquo; **JSON_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/json/json\_cursor\_sig.sml](../../../../lib/json/json_cursor_sig.sml) |

## Synopsis

```sml
signature JSON_CURSOR
structure JsonCursor :> JSON_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`JsonCursor`](../str/JsonCursor.md) |  | [lib/json/json\_cursor.sml](../../../../lib/json/json_cursor.sml) |

Pure functional Huet zipper over [`JsonDoc.doc`](../sig/JSON_DOC.md#type-doc).

Provides O(1) parent, child, and sibling navigation together with local
lossless CST edits without mutable pointers, mirroring `XmlCursor`,
`YamlCursor`, `TomlCursor`, and `MdCursor`.

## Contents

[Focus inspection](#focus-inspection) &middot;
[O(1) navigation](#o1-navigation) &middot;
[Local lossless CST edits &amp; zip-back](#local-lossless-cst-edits--zip-back)

## Interface

<pre>
signature JSON_CURSOR =
sig
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromdoc">fromDoc</a> : JsonDoc.doc -&gt; cursor
  val <a href="#val-currentvalue">currentValue</a> : cursor -&gt; Json.value
  val <a href="#val-currentkey">currentKey</a> : cursor -&gt; string option
  val <a href="#val-currentindex">currentIndex</a> : cursor -&gt; int option
  val <a href="#val-pointer">pointer</a> : cursor -&gt; JsonPointer.pointer
  val <a href="#val-parent">parent</a> : cursor -&gt; cursor option
  val <a href="#val-root">root</a> : cursor -&gt; cursor
  val <a href="#val-downkey">downKey</a> : cursor * string -&gt; cursor option
  val <a href="#val-downindex">downIndex</a> : cursor * int -&gt; cursor option
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-lastchild">lastChild</a> : cursor -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
  val <a href="#val-children">children</a> : cursor -&gt; cursor list
  val <a href="#val-replacevalue">replaceValue</a> : Json.value -&gt; cursor -&gt; cursor
  val <a href="#val-modifyvalue">modifyValue</a> : (Json.value -&gt; Json.value) -&gt; cursor -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
  val <a href="#val-insertafterarray">insertAfterArray</a> : Json.value -&gt; cursor -&gt; cursor
  val <a href="#val-insertafterkey">insertAfterKey</a> : string * Json.value -&gt; cursor -&gt; cursor
  val <a href="#val-setheadercomment">setHeaderComment</a> : string option -&gt; cursor -&gt; cursor
  val <a href="#val-setinlinecomment">setInlineComment</a> : string option -&gt; cursor -&gt; cursor
  val <a href="#val-todoc">toDoc</a> : cursor -&gt; JsonDoc.doc
end
</pre>

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

A pure cursor focused on a value inside a [`JsonDoc.doc`](../sig/JSON_DOC.md#type-doc).

### <a name="val-fromdoc"></a>`fromDoc`

```sml
val fromDoc : JsonDoc.doc -> cursor
```

`fromDoc d` focuses on the root value of `d`.

## Focus inspection

### <a name="val-currentvalue"></a>`currentValue`

```sml
val currentValue : cursor -> Json.value
```

`currentValue c` returns the [`Json.value`](../sig/JSON.md#type-value) focused by `c`.

### <a name="val-currentkey"></a>`currentKey`

```sml
val currentKey : cursor -> string option
```

`currentKey c` returns `SOME k` when focused on an object member's value.

### <a name="val-currentindex"></a>`currentIndex`

```sml
val currentIndex : cursor -> int option
```

`currentIndex c` returns `SOME i` when focused on element `i` of an array.

### <a name="val-pointer"></a>`pointer`

```sml
val pointer : cursor -> JsonPointer.pointer
```

`pointer c` returns the RFC 6901 [`JsonPointer.pointer`](../sig/JSON_POINTER.md#type-pointer) from root to `c`.

## O(1) navigation

### <a name="val-parent"></a>`parent`

```sml
val parent : cursor -> cursor option
```

`parent c` moves up to the enclosing object or array, or `NONE` at root.

### <a name="val-root"></a>`root`

```sml
val root : cursor -> cursor
```

`root c` moves back to the document root.

### <a name="val-downkey"></a>`downKey`

```sml
val downKey : cursor * string -> cursor option
```

`downKey (c, k)` moves from an object to the value bound to key `k`.

### <a name="val-downindex"></a>`downIndex`

```sml
val downIndex : cursor * int -> cursor option
```

`downIndex (c, i)` moves from an array to element `i` (0-based).

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` moves to the first array element or object member value.

### <a name="val-lastchild"></a>`lastChild`

```sml
val lastChild : cursor -> cursor option
```

`lastChild c` moves to the last array element or object member value.

### <a name="val-nextsibling"></a>`nextSibling`

```sml
val nextSibling : cursor -> cursor option
```

`nextSibling c` moves to the immediately following sibling item or member.

### <a name="val-prevsibling"></a>`prevSibling`

```sml
val prevSibling : cursor -> cursor option
```

`prevSibling c` moves to the immediately preceding sibling item or member.

### <a name="val-children"></a>`children`

```sml
val children : cursor -> cursor list
```

`children c` lists cursors for every direct child of `c` in document order.

## Local lossless CST edits &amp; zip-back

### <a name="val-replacevalue"></a>`replaceValue`

```sml
val replaceValue : Json.value -> cursor -> cursor
```

`replaceValue v c` replaces the focused value with `v`, preserving
surrounding formatting and inline comments.

### <a name="val-modifyvalue"></a>`modifyValue`

```sml
val modifyValue : (Json.value -> Json.value) -> cursor -> cursor
```

`modifyValue f c` applies `f` to the focused [`Json.value`](../sig/JSON.md#type-value).

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` removes the focused member or element and returns a cursor
focused on its parent (or `NONE` if deleting the document root).

### <a name="val-insertafterarray"></a>`insertAfterArray`

```sml
val insertAfterArray : Json.value -> cursor -> cursor
```

`insertAfterArray v c` inserts `v` immediately after the focused array
element while keeping focus on the original element.

### <a name="val-insertafterkey"></a>`insertAfterKey`

```sml
val insertAfterKey : string * Json.value -> cursor -> cursor
```

`insertAfterKey (k, v) c` inserts `(k, v)` immediately after the focused
object member while keeping focus on the original member.

### <a name="val-setheadercomment"></a>`setHeaderComment`

```sml
val setHeaderComment : string option -> cursor -> cursor
```

`setHeaderComment opt c` sets or clears the header comment of the focused node.

### <a name="val-setinlinecomment"></a>`setInlineComment`

```sml
val setInlineComment : string option -> cursor -> cursor
```

`setInlineComment opt c` sets or clears the inline comment of the focused node.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : cursor -> JsonDoc.doc
```

`toDoc c` zips `c` back to the root and returns the updated lossless [`JsonDoc.doc`](../sig/JSON_DOC.md#type-doc).

---

<sub>Generated by runedoc from lib/json/json\_cursor\_sig.sml; do not edit.</sub>
