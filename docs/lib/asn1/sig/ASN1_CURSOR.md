# signature ASN1_CURSOR

[ASN.1](../README.md) &rsaquo; Data formats &rsaquo; **ASN1_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 30 of 30 entries documented |
| Tests | not listed |
| Source | [lib/asn1/asn1\_cursor\_sig.sml](../../../../lib/asn1/asn1_cursor_sig.sml) |

## Synopsis

```sml
signature ASN1_CURSOR
structure Asn1Cursor :> ASN1_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Asn1Cursor`](../str/Asn1Cursor.md) |  | [lib/asn1/asn1\_cursor.sml](../../../../lib/asn1/asn1_cursor.sml) |

Pure functional Huet zipper over [`Asn1Doc.doc`](../sig/ASN1_DOC.md#type-doc) providing O(1) parent, child,
and sibling navigation together with local lossless binary/PEM CST edits.

## Interface

<pre>
signature ASN1_CURSOR =
sig
  type <a href="#type-cursor">cursor</a>
  val <a href="#val-fromdoc">fromDoc</a> : Asn1Doc.doc -&gt; cursor
  val <a href="#val-frompemblock">fromPemBlock</a> : Asn1Doc.doc * int -&gt; cursor option
  val <a href="#val-todoc">toDoc</a> : cursor -&gt; Asn1Doc.doc
  val <a href="#val-node">node</a> : cursor -&gt; Asn1.tlv
  val <a href="#val-current">current</a> : cursor -&gt; Asn1.tlv
  val <a href="#val-tag">tag</a> : cursor -&gt; Asn1Tag.tag
  val <a href="#val-rawbytes">rawBytes</a> : cursor -&gt; Word8Vector.vector
  val <a href="#val-path">path</a> : cursor -&gt; Asn1Path.path
  val <a href="#val-depth">depth</a> : cursor -&gt; int
  val <a href="#val-up">up</a> : cursor -&gt; cursor option
  val <a href="#val-parent">parent</a> : cursor -&gt; cursor option
  val <a href="#val-top">top</a> : cursor -&gt; cursor
  val <a href="#val-root">root</a> : cursor -&gt; cursor
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-lastchild">lastChild</a> : cursor -&gt; cursor option
  val <a href="#val-nthchild">nthChild</a> : cursor * int -&gt; cursor option
  val <a href="#val-downindex">downIndex</a> : cursor * int -&gt; cursor option
  val <a href="#val-findtag">findTag</a> : cursor * Asn1Tag.tag -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
  val <a href="#val-goto">goto</a> : Asn1Doc.doc * Asn1Path.path -&gt; cursor option
  val <a href="#val-replacetlv">replaceTlv</a> : cursor * Asn1.tlv -&gt; cursor
  val <a href="#val-replacevalue">replaceValue</a> : cursor * Asn1.value -&gt; cursor
  val <a href="#val-modifytlv">modifyTlv</a> : cursor * (Asn1.tlv -&gt; Asn1.tlv) -&gt; cursor
  val <a href="#val-insertbefore">insertBefore</a> : cursor * Asn1.tlv -&gt; cursor
  val <a href="#val-insertafter">insertAfter</a> : cursor * Asn1.tlv -&gt; cursor
  val <a href="#val-appendchild">appendChild</a> : cursor * Asn1.tlv -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
  val <a href="#val-reencodeder">reencodeDer</a> : cursor -&gt; cursor
end
</pre>

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

Immutable zipper focused on a single TLV node inside [`Asn1Doc.doc`](../sig/ASN1_DOC.md#type-doc).

### <a name="val-fromdoc"></a>`fromDoc`

```sml
val fromDoc : Asn1Doc.doc -> cursor
```

`fromDoc d` focuses on the root TLV (or first PEM block's root TLV) of `d`.

### <a name="val-frompemblock"></a>`fromPemBlock`

```sml
val fromPemBlock : Asn1Doc.doc * int -> cursor option
```

`fromPemBlock (d, idx)` focuses on the root TLV of PEM block `idx`.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : cursor -> Asn1Doc.doc
```

`toDoc c` zips `c` back to the root and returns the updated [`Asn1Doc.doc`](../sig/ASN1_DOC.md#type-doc).

### <a name="val-node"></a>`node`

```sml
val node : cursor -> Asn1.tlv
```

`node c` returns the [`Asn1.tlv`](../sig/ASN1.md#type-tlv) currently under focus.

### <a name="val-current"></a>`current`

```sml
val current : cursor -> Asn1.tlv
```

`current c` returns the [`Asn1.tlv`](../sig/ASN1.md#type-tlv) currently under focus (alias for [`node`](#val-node)).

### <a name="val-tag"></a>`tag`

```sml
val tag : cursor -> Asn1Tag.tag
```

`tag c` returns the [`Asn1Tag.tag`](../sig/ASN1_TAG.md#type-tag) of the focused TLV.

### <a name="val-rawbytes"></a>`rawBytes`

```sml
val rawBytes : cursor -> Word8Vector.vector
```

`rawBytes c` returns the exact raw encoded bytes of the focused TLV.

### <a name="val-path"></a>`path`

```sml
val path : cursor -> Asn1Path.path
```

`path c` returns the [`Asn1Path.path`](../sig/ASN1_PATH.md#type-path) from root to the current focus.

### <a name="val-depth"></a>`depth`

```sml
val depth : cursor -> int
```

`depth c` returns the nesting depth of `c` (root = 0).

### <a name="val-up"></a>`up`

```sml
val up : cursor -> cursor option
```

`up c` moves focus to the parent container, or `NONE` at root.

### <a name="val-parent"></a>`parent`

```sml
val parent : cursor -> cursor option
```

`parent c` moves focus to the parent container, or `NONE` at root (alias for [`up`](#val-up)).

### <a name="val-top"></a>`top`

```sml
val top : cursor -> cursor
```

`top c` moves focus to the root TLV.

### <a name="val-root"></a>`root`

```sml
val root : cursor -> cursor
```

`root c` moves focus to the root TLV (alias for [`top`](#val-top)).

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` moves focus to the first child of a constructed TLV, or `NONE`.

### <a name="val-lastchild"></a>`lastChild`

```sml
val lastChild : cursor -> cursor option
```

`lastChild c` moves focus to the last child of a constructed TLV, or `NONE`.

### <a name="val-nthchild"></a>`nthChild`

```sml
val nthChild : cursor * int -> cursor option
```

`nthChild (c, i)` moves focus to child `i` (0-based or negative from end), or `NONE`.

### <a name="val-downindex"></a>`downIndex`

```sml
val downIndex : cursor * int -> cursor option
```

`downIndex (c, i)` moves focus to child `i` (0-based or negative from end), or `NONE` (alias for [`nthChild`](#val-nthchild)).

### <a name="val-findtag"></a>`findTag`

```sml
val findTag : cursor * Asn1Tag.tag -> cursor option
```

`findTag (c, tg)` moves focus to the first child matching tag identity `tg`, or `NONE`.

### <a name="val-nextsibling"></a>`nextSibling`

```sml
val nextSibling : cursor -> cursor option
```

`nextSibling c` moves focus to the next sibling, or `NONE`.

### <a name="val-prevsibling"></a>`prevSibling`

```sml
val prevSibling : cursor -> cursor option
```

`prevSibling c` moves focus to the previous sibling, or `NONE`.

### <a name="val-goto"></a>`goto`

```sml
val goto : Asn1Doc.doc * Asn1Path.path -> cursor option
```

`goto (d, p)` navigates directly from `d` to concrete path `p`, or `NONE`.

### <a name="val-replacetlv"></a>`replaceTlv`

```sml
val replaceTlv : cursor * Asn1.tlv -> cursor
```

`replaceTlv (c, t)` replaces the focused TLV with `t` losslessly.

### <a name="val-replacevalue"></a>`replaceValue`

```sml
val replaceValue : cursor * Asn1.value -> cursor
```

`replaceValue (c, v)` replaces the focused TLV with DER-encoded `v`.

### <a name="val-modifytlv"></a>`modifyTlv`

```sml
val modifyTlv : cursor * (Asn1.tlv -> Asn1.tlv) -> cursor
```

`modifyTlv (c, f)` transforms the focused TLV with `f`.

### <a name="val-insertbefore"></a>`insertBefore`

```sml
val insertBefore : cursor * Asn1.tlv -> cursor
```

`insertBefore (c, t)` inserts `t` immediately before the focused node.

### <a name="val-insertafter"></a>`insertAfter`

```sml
val insertAfter : cursor * Asn1.tlv -> cursor
```

`insertAfter (c, t)` inserts `t` immediately after the focused node.

### <a name="val-appendchild"></a>`appendChild`

```sml
val appendChild : cursor * Asn1.tlv -> cursor
```

`appendChild (c, t)` appends `t` to the focused constructed container.

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` removes the focused node, returning focus on its parent or `NONE` at root.

### <a name="val-reencodeder"></a>`reencodeDer`

```sml
val reencodeDer : cursor -> cursor
```

`reencodeDer c` canonicalizes the focused subtree to strict DER.

---

<sub>Generated by runedoc from lib/asn1/asn1\_cursor\_sig.sml; do not edit.</sub>
