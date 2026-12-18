# signature TOML_CURSOR

[TOML](../README.md) &rsaquo; Data formats &rsaquo; **TOML_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/toml/toml\_cursor\_sig.sml](../../../../lib/toml/toml_cursor_sig.sml) |

## Synopsis

```sml
signature TOML_CURSOR
structure TomlCursor :> TOML_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`TomlCursor`](../str/TomlCursor.md) |  | [lib/toml/toml\_cursor.sml](../../../../lib/toml/toml_cursor.sml) |

Pure functional Huet zipper over [`TomlDoc.doc`](../sig/TOML_DOC.md#type-doc).

Provides O(1) parent, child, and sibling navigation together with local
lossless CST edits without mutable pointers, mirroring `XmlCursor` and
`YamlCursor`.

## Contents

[Focus inspection](#focus-inspection) &middot;
[O(1) navigation](#o1-navigation) &middot;
[Local lossless CST edits &amp; zip-back](#local-lossless-cst-edits--zip-back)

## Interface

<pre>
signature TOML_CURSOR =
sig
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromdoc">fromDoc</a> : TomlDoc.doc -&gt; cursor
  val <a href="#val-currentvalue">currentValue</a> : cursor -&gt; Toml.value
  val <a href="#val-currentkey">currentKey</a> : cursor -&gt; string option
  val <a href="#val-currentindex">currentIndex</a> : cursor -&gt; int option
  val <a href="#val-path">path</a> : cursor -&gt; TomlPath.path
  val <a href="#val-parent">parent</a> : cursor -&gt; cursor option
  val <a href="#val-root">root</a> : cursor -&gt; cursor
  val <a href="#val-downkey">downKey</a> : cursor * string -&gt; cursor option
  val <a href="#val-downindex">downIndex</a> : cursor * int -&gt; cursor option
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-lastchild">lastChild</a> : cursor -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
  val <a href="#val-children">children</a> : cursor -&gt; cursor list
  val <a href="#val-replacevalue">replaceValue</a> : Toml.value -&gt; cursor -&gt; cursor
  val <a href="#val-modifyvalue">modifyValue</a> : (Toml.value -&gt; Toml.value) -&gt; cursor -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
  val <a href="#val-insertafterarray">insertAfterArray</a> : Toml.value -&gt; cursor -&gt; cursor
  val <a href="#val-insertafterkey">insertAfterKey</a> : string * Toml.value -&gt; cursor -&gt; cursor
  val <a href="#val-setheadercomment">setHeaderComment</a> : string option -&gt; cursor -&gt; cursor
  val <a href="#val-setinlinecomment">setInlineComment</a> : string option -&gt; cursor -&gt; cursor
  val <a href="#val-todoc">toDoc</a> : cursor -&gt; TomlDoc.doc
end
</pre>

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

A pure cursor focused on a table, array, or leaf value inside a [`TomlDoc.doc`](../sig/TOML_DOC.md#type-doc).

### <a name="val-fromdoc"></a>`fromDoc`

```sml
val fromDoc : TomlDoc.doc -> cursor
```

`fromDoc d` focuses on the root table of `d`.

## Focus inspection

### <a name="val-currentvalue"></a>`currentValue`

```sml
val currentValue : cursor -> Toml.value
```

`currentValue c` returns the resolved [`Toml.value`](../sig/TOML.md#type-value) focused by `c`.

### <a name="val-currentkey"></a>`currentKey`

```sml
val currentKey : cursor -> string option
```

`currentKey c` returns `SOME k` when focused on a table entry's value.

### <a name="val-currentindex"></a>`currentIndex`

```sml
val currentIndex : cursor -> int option
```

`currentIndex c` returns `SOME i` when focused on element `i` of an array.

### <a name="val-path"></a>`path`

```sml
val path : cursor -> TomlPath.path
```

`path c` returns the concrete [`TomlPath.path`](../sig/TOML_PATH.md#type-path) from the document root to `c`.

## O(1) navigation

### <a name="val-parent"></a>`parent`

```sml
val parent : cursor -> cursor option
```

`parent c` moves up to the enclosing table or array, or `NONE` at root.

### <a name="val-root"></a>`root`

```sml
val root : cursor -> cursor
```

`root c` moves back to the document root table.

### <a name="val-downkey"></a>`downKey`

```sml
val downKey : cursor * string -> cursor option
```

`downKey (c, k)` moves from a table to the value bound to key `k`.

### <a name="val-downindex"></a>`downIndex`

```sml
val downIndex : cursor * int -> cursor option
```

`downIndex (c, i)` moves from an array to element `i` (0-based).

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` moves to the first array element or first table entry.

### <a name="val-lastchild"></a>`lastChild`

```sml
val lastChild : cursor -> cursor option
```

`lastChild c` moves to the last array element or last table entry.

### <a name="val-nextsibling"></a>`nextSibling`

```sml
val nextSibling : cursor -> cursor option
```

`nextSibling c` moves to the immediately following sibling entry or item.

### <a name="val-prevsibling"></a>`prevSibling`

```sml
val prevSibling : cursor -> cursor option
```

`prevSibling c` moves to the immediately preceding sibling entry or item.

### <a name="val-children"></a>`children`

```sml
val children : cursor -> cursor list
```

`children c` lists cursors for every direct child of `c` in document order.

## Local lossless CST edits &amp; zip-back

### <a name="val-replacevalue"></a>`replaceValue`

```sml
val replaceValue : Toml.value -> cursor -> cursor
```

`replaceValue v c` replaces the focused value with `v`, preserving
surrounding formatting and inline comment.

### <a name="val-modifyvalue"></a>`modifyValue`

```sml
val modifyValue : (Toml.value -> Toml.value) -> cursor -> cursor
```

`modifyValue f c` applies `f` to the focused [`Toml.value`](../sig/TOML.md#type-value).

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` removes the focused entry or element and returns a cursor
focused on its parent (or `NONE` if deleting the document root).

### <a name="val-insertafterarray"></a>`insertAfterArray`

```sml
val insertAfterArray : Toml.value -> cursor -> cursor
```

`insertAfterArray v c` inserts `v` immediately after the focused array item.

### <a name="val-insertafterkey"></a>`insertAfterKey`

```sml
val insertAfterKey : string * Toml.value -> cursor -> cursor
```

`insertAfterKey (k, v) c` inserts `(k, v)` immediately after the focused
table entry.

### <a name="val-setheadercomment"></a>`setHeaderComment`

```sml
val setHeaderComment : string option -> cursor -> cursor
```

`setHeaderComment opt c` sets or clears the header comment of the focused item.

### <a name="val-setinlinecomment"></a>`setInlineComment`

```sml
val setInlineComment : string option -> cursor -> cursor
```

`setInlineComment opt c` sets or clears the inline comment of the focused item.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : cursor -> TomlDoc.doc
```

`toDoc c` zips `c` back to the root and returns the updated lossless [`TomlDoc.doc`](../sig/TOML_DOC.md#type-doc).

---

<sub>Generated by runedoc from lib/toml/toml\_cursor\_sig.sml; do not edit.</sub>
