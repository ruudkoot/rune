# signature MD_CURSOR

[Markdown](../README.md) &rsaquo; Markdown &rsaquo; **MD_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/markdown/md\_cursor\_sig.sml](../../../../lib/markdown/md_cursor_sig.sml) |

## Synopsis

```sml
signature MD_CURSOR
structure MdCursor :> MD_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MdCursor`](../str/MdCursor.md) |  | [lib/markdown/md\_cursor.sml](../../../../lib/markdown/md_cursor.sml) |

Pure functional Huet zipper over [`MdDoc.doc`](../sig/MD_DOC.md#type-doc).

Provides O(1) parent, child, and sibling navigation across top-level blocks
and nested heading sections together with local lossless CST edits, mirroring
`XmlCursor`, [`YamlCursor`](../../yaml/str/YamlCursor.md), and [`TomlCursor`](../../toml/str/TomlCursor.md).

## Contents

[Focus inspection](#focus-inspection) &middot;
[O(1) navigation](#o1-navigation) &middot;
[Local lossless CST edits &amp; zip-back](#local-lossless-cst-edits--zip-back)

## Interface

<pre>
signature MD_CURSOR =
sig
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromdoc">fromDoc</a> : MdDoc.doc -&gt; cursor
  val <a href="#val-currentblock">currentBlock</a> : cursor -&gt; MdAst.block option
  val <a href="#val-currentindex">currentIndex</a> : cursor -&gt; int option
  val <a href="#val-path">path</a> : cursor -&gt; MdPath.path
  val <a href="#val-parent">parent</a> : cursor -&gt; cursor option
  val <a href="#val-root">root</a> : cursor -&gt; cursor
  val <a href="#val-downsection">downSection</a> : cursor * string -&gt; cursor option
  val <a href="#val-downblock">downBlock</a> : cursor * int -&gt; cursor option
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-lastchild">lastChild</a> : cursor -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
  val <a href="#val-children">children</a> : cursor -&gt; cursor list
  val <a href="#val-replaceblock">replaceBlock</a> : MdAst.block -&gt; cursor -&gt; cursor
  val <a href="#val-insertafter">insertAfter</a> : MdAst.block -&gt; cursor -&gt; cursor
  val <a href="#val-insertbefore">insertBefore</a> : MdAst.block -&gt; cursor -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
  val <a href="#val-todoc">toDoc</a> : cursor -&gt; MdDoc.doc
end
</pre>

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

A pure cursor focused on the document root, a heading section, or a block.

### <a name="val-fromdoc"></a>`fromDoc`

```sml
val fromDoc : MdDoc.doc -> cursor
```

`fromDoc d` focuses on the document root of `d`.

## Focus inspection

### <a name="val-currentblock"></a>`currentBlock`

```sml
val currentBlock : cursor -> MdAst.block option
```

`currentBlock c` returns `SOME b` when focused on a block or section heading.

### <a name="val-currentindex"></a>`currentIndex`

```sml
val currentIndex : cursor -> int option
```

`currentIndex c` returns `SOME i` when focused on top-level block `i`.

### <a name="val-path"></a>`path`

```sml
val path : cursor -> MdPath.path
```

`path c` returns the concrete [`MdPath.path`](../sig/MD_PATH.md#type-path) from root to `c`.

## O(1) navigation

### <a name="val-parent"></a>`parent`

```sml
val parent : cursor -> cursor option
```

`parent c` moves up to the enclosing section or root, or `NONE` at root.

### <a name="val-root"></a>`root`

```sml
val root : cursor -> cursor
```

`root c` moves back to the document root.

### <a name="val-downsection"></a>`downSection`

```sml
val downSection : cursor * string -> cursor option
```

`downSection (c, headingOrSlug)` moves to child section matching `headingOrSlug`.

### <a name="val-downblock"></a>`downBlock`

```sml
val downBlock : cursor * int -> cursor option
```

`downBlock (c, i)` moves to the `i`\-th block in the current scope.

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` moves to the first child block in the current scope.

### <a name="val-lastchild"></a>`lastChild`

```sml
val lastChild : cursor -> cursor option
```

`lastChild c` moves to the last child block in the current scope.

### <a name="val-nextsibling"></a>`nextSibling`

```sml
val nextSibling : cursor -> cursor option
```

`nextSibling c` moves to the next sibling block in the current scope.

### <a name="val-prevsibling"></a>`prevSibling`

```sml
val prevSibling : cursor -> cursor option
```

`prevSibling c` moves to the previous sibling block in the current scope.

### <a name="val-children"></a>`children`

```sml
val children : cursor -> cursor list
```

`children c` returns cursors for all direct blocks in the current scope.

## Local lossless CST edits &amp; zip-back

### <a name="val-replaceblock"></a>`replaceBlock`

```sml
val replaceBlock : MdAst.block -> cursor -> cursor
```

`replaceBlock b c` replaces the focused block with `b` in place.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : MdAst.block -> cursor -> cursor
```

`insertAfter b c` inserts `b` immediately after the focused block.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : MdAst.block -> cursor -> cursor
```

`insertBefore b c` inserts `b` immediately before the focused block.

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` removes the focused block and focuses on its parent (or `NONE` at root).

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : cursor -> MdDoc.doc
```

`toDoc c` zips `c` back to the root and returns the updated lossless [`MdDoc.doc`](../sig/MD_DOC.md#type-doc).

---

<sub>Generated by runedoc from lib/markdown/md\_cursor\_sig.sml; do not edit.</sub>
