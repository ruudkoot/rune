# signature YAML_CURSOR

[YAML](../README.md) &rsaquo; Data formats &rsaquo; **YAML_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 28 of 28 entries documented |
| Tests | not listed |
| Source | [lib/yaml/yaml\_cursor\_sig.sml](../../../../lib/yaml/yaml_cursor_sig.sml) |

## Synopsis

```sml
signature YAML_CURSOR
structure YamlCursor :> YAML_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YamlCursor`](../str/YamlCursor.md) |  | [lib/yaml/yaml\_cursor.sml](../../../../lib/yaml/yaml_cursor.sml) |

Pure functional Huet zipper over [`YamlDoc.doc`](../sig/YAML_DOC.md#type-doc) and [`YamlDoc.stream`](../sig/YAML_DOC.md#type-stream).

Provides O(1) parent, child, and sibling navigation together with local
lossless CST edits without mutable pointers, mirroring `XmlCursor`.

## Contents

[Focus inspection](#focus-inspection) &middot;
[O(1) navigation](#o1-navigation) &middot;
[Local lossless CST edits &amp; zip-back](#local-lossless-cst-edits--zip-back)

## Interface

<pre>
signature YAML_CURSOR =
sig
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromdoc">fromDoc</a> : YamlDoc.doc -&gt; cursor
  val <a href="#val-fromstream">fromStream</a> : YamlDoc.stream * int -&gt; cursor
  val <a href="#val-currentnode">currentNode</a> : cursor -&gt; YamlNode.node
  val <a href="#val-currentvalue">currentValue</a> : YamlConfig.config -&gt; cursor -&gt; Yaml.value
  val <a href="#val-currentkey">currentKey</a> : cursor -&gt; Yaml.value option
  val <a href="#val-currentindex">currentIndex</a> : cursor -&gt; int option
  val <a href="#val-path">path</a> : cursor -&gt; YamlPath.path
  val <a href="#val-parent">parent</a> : cursor -&gt; cursor option
  val <a href="#val-root">root</a> : cursor -&gt; cursor
  val <a href="#val-downkey">downKey</a> : cursor * string -&gt; cursor option
  val <a href="#val-downvaluekey">downValueKey</a> : cursor * Yaml.value -&gt; cursor option
  val <a href="#val-downindex">downIndex</a> : cursor * int -&gt; cursor option
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-lastchild">lastChild</a> : cursor -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
  val <a href="#val-children">children</a> : cursor -&gt; cursor list
  val <a href="#val-replacevalue">replaceValue</a> : Yaml.value -&gt; cursor -&gt; cursor
  val <a href="#val-replacenode">replaceNode</a> : YamlNode.node -&gt; cursor -&gt; cursor
  val <a href="#val-modifyvalue">modifyValue</a> : YamlConfig.config -&gt; (Yaml.value -&gt; Yaml.value) -&gt; cursor -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
  val <a href="#val-insertafterseq">insertAfterSeq</a> : Yaml.value -&gt; cursor -&gt; cursor
  val <a href="#val-insertaftermap">insertAfterMap</a> : string * Yaml.value -&gt; cursor -&gt; cursor
  val <a href="#val-setheadercomment">setHeaderComment</a> : string option -&gt; cursor -&gt; cursor
  val <a href="#val-setinlinecomment">setInlineComment</a> : string option -&gt; cursor -&gt; cursor
  val <a href="#val-todoc">toDoc</a> : cursor -&gt; YamlDoc.doc
  val <a href="#val-tostream">toStream</a> : cursor -&gt; YamlDoc.stream
end
</pre>

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

A pure cursor focused on a CST node inside a [`YamlDoc.doc`](../sig/YAML_DOC.md#type-doc).

### <a name="val-fromdoc"></a>`fromDoc`

```sml
val fromDoc : YamlDoc.doc -> cursor
```

`fromDoc d` focuses on the root node of `d`.

### <a name="val-fromstream"></a>`fromStream`

```sml
val fromStream : YamlDoc.stream * int -> cursor
```

`fromStream (strm, docIdx)` focuses on the root node of document `docIdx`
inside multi-document `strm`.

## Focus inspection

### <a name="val-currentnode"></a>`currentNode`

```sml
val currentNode : cursor -> YamlNode.node
```

`currentNode c` returns the [`YamlNode.node`](../sig/YAML_NODE.md#type-node) focused by `c`.

### <a name="val-currentvalue"></a>`currentValue`

```sml
val currentValue : YamlConfig.config -> cursor -> Yaml.value
```

`currentValue cfg c` resolves the focused node into a [`Yaml.value`](../sig/YAML.md#type-value).

### <a name="val-currentkey"></a>`currentKey`

```sml
val currentKey : cursor -> Yaml.value option
```

`currentKey c` returns `SOME k` when focused on a mapping entry's value.

### <a name="val-currentindex"></a>`currentIndex`

```sml
val currentIndex : cursor -> int option
```

`currentIndex c` returns `SOME i` when focused on element `i` of a sequence.

### <a name="val-path"></a>`path`

```sml
val path : cursor -> YamlPath.path
```

`path c` returns the concrete [`YamlPath.path`](../sig/YAML_PATH.md#type-path) from the document root to `c`.

## O(1) navigation

### <a name="val-parent"></a>`parent`

```sml
val parent : cursor -> cursor option
```

`parent c` moves up to the enclosing sequence or mapping, or `NONE` at root.

### <a name="val-root"></a>`root`

```sml
val root : cursor -> cursor
```

`root c` moves back to the document root.

### <a name="val-downkey"></a>`downKey`

```sml
val downKey : cursor * string -> cursor option
```

`downKey (c, k)` moves from a mapping to the value bound to string key `k`.

### <a name="val-downvaluekey"></a>`downValueKey`

```sml
val downValueKey : cursor * Yaml.value -> cursor option
```

`downValueKey (c, k)` moves from a mapping to the value bound to YAML key `k`.

### <a name="val-downindex"></a>`downIndex`

```sml
val downIndex : cursor * int -> cursor option
```

`downIndex (c, i)` moves from a sequence to element `i` (0-based).

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` moves to the first sequence element or first mapping value.

### <a name="val-lastchild"></a>`lastChild`

```sml
val lastChild : cursor -> cursor option
```

`lastChild c` moves to the last sequence element or last mapping value.

### <a name="val-nextsibling"></a>`nextSibling`

```sml
val nextSibling : cursor -> cursor option
```

`nextSibling c` moves to the immediately following sibling item or entry.

### <a name="val-prevsibling"></a>`prevSibling`

```sml
val prevSibling : cursor -> cursor option
```

`prevSibling c` moves to the immediately preceding sibling item or entry.

### <a name="val-children"></a>`children`

```sml
val children : cursor -> cursor list
```

`children c` lists cursors for every direct child of `c` in document order.

## Local lossless CST edits &amp; zip-back

### <a name="val-replacevalue"></a>`replaceValue`

```sml
val replaceValue : Yaml.value -> cursor -> cursor
```

`replaceValue v c` replaces the focused node with `v`, preserving surrounding
indentation and the focused line's inline comment.

### <a name="val-replacenode"></a>`replaceNode`

```sml
val replaceNode : YamlNode.node -> cursor -> cursor
```

`replaceNode n c` replaces the focused node with styled [`YamlNode.node`](../sig/YAML_NODE.md#type-node) `n`.

### <a name="val-modifyvalue"></a>`modifyValue`

```sml
val modifyValue : YamlConfig.config -> (Yaml.value -> Yaml.value) -> cursor -> cursor
```

`modifyValue cfg f c` applies `f` to the focused resolved value.

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` removes the focused sequence item or mapping entry and returns
a cursor focused on its parent (or `NONE` if deleting the document root).

### <a name="val-insertafterseq"></a>`insertAfterSeq`

```sml
val insertAfterSeq : Yaml.value -> cursor -> cursor
```

`insertAfterSeq v c` inserts `v` immediately after the focused sequence item.

### <a name="val-insertaftermap"></a>`insertAfterMap`

```sml
val insertAfterMap : string * Yaml.value -> cursor -> cursor
```

`insertAfterMap (k, v) c` inserts `(k, v)` immediately after the focused
mapping entry.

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
val toDoc : cursor -> YamlDoc.doc
```

`toDoc c` zips `c` back to the root and returns the updated lossless [`YamlDoc.doc`](../sig/YAML_DOC.md#type-doc).

### <a name="val-tostream"></a>`toStream`

```sml
val toStream : cursor -> YamlDoc.stream
```

`toStream c` zips `c` back into its parent [`YamlDoc.stream`](../sig/YAML_DOC.md#type-stream) when created via
[`fromStream`](#val-fromstream), or wraps `toDoc c` as a 1-document stream.

---

<sub>Generated by runedoc from lib/yaml/yaml\_cursor\_sig.sml; do not edit.</sub>
