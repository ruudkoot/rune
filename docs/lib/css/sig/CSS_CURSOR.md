# signature CSS_CURSOR

[CSS](../README.md) &rsaquo; XML and Web &rsaquo; **CSS_CURSOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_cursor\_sig.sml](../../../../lib/css/css_cursor_sig.sml) |

## Synopsis

```sml
signature CSS_CURSOR
structure CssCursor :> CSS_CURSOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssCursor`](../str/CssCursor.md) |  | [lib/css/css\_cursor.sml](../../../../lib/css/css_cursor.sml) |

Pure functional Huet zipper over [`CssDoc.doc`](../sig/CSS_DOC.md#type-doc) providing O(1) rule,
at-rule block, and declaration navigation with local lossless CST edits.

## Interface

<pre>
signature CSS_CURSOR =
sig
  type <a href="#type-cursor">cursor</a>
  datatype <a href="#type-focus_kind">focus_kind</a> =
      <a href="#con-focusrule">FocusRule</a> of CssSheet.style_rule
    | <a href="#con-focusdecl">FocusDecl</a> of CssSyntax.declaration
    | <a href="#con-focusatblock">FocusAtBlock</a> of CssSheet.sheet_item
    | <a href="#con-focusother">FocusOther</a> of CssSheet.sheet_item
  val <a href="#val-fromdoc">fromDoc</a> : CssDoc.doc -&gt; cursor option
  val <a href="#val-todoc">toDoc</a> : cursor -&gt; CssDoc.doc
  val <a href="#val-current">current</a> : cursor -&gt; focus_kind
  val <a href="#val-rawtext">rawText</a> : cursor -&gt; string
  val <a href="#val-parent">parent</a> : cursor -&gt; cursor option
  val <a href="#val-root">root</a> : cursor -&gt; cursor
  val <a href="#val-firstchild">firstChild</a> : cursor -&gt; cursor option
  val <a href="#val-lastchild">lastChild</a> : cursor -&gt; cursor option
  val <a href="#val-downindex">downIndex</a> : cursor * int -&gt; cursor option
  val <a href="#val-nextsibling">nextSibling</a> : cursor -&gt; cursor option
  val <a href="#val-prevsibling">prevSibling</a> : cursor -&gt; cursor option
  val <a href="#val-replacedeclaration">replaceDeclaration</a> : string * string * bool -&gt; cursor -&gt; cursor
  val <a href="#val-insertdeclarationafter">insertDeclarationAfter</a> : CssSyntax.declaration -&gt; cursor -&gt; cursor
  val <a href="#val-appenddeclaration">appendDeclaration</a> : CssSyntax.declaration -&gt; cursor -&gt; cursor
  val <a href="#val-delete">delete</a> : cursor -&gt; cursor option
end
</pre>

### <a name="type-cursor"></a>`cursor`

```sml
type cursor
```

Immutable zipper focused on a stylesheet item or declaration inside [`CssDoc.doc`](../sig/CSS_DOC.md#type-doc).

### <a name="type-focus_kind"></a>`focus_kind`

```sml
datatype focus_kind =
    FocusRule of CssSheet.style_rule
  | FocusDecl of CssSyntax.declaration
  | FocusAtBlock of CssSheet.sheet_item
  | FocusOther of CssSheet.sheet_item
```

AST view of the node currently under focus.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-focusrule"></a>`FocusRule` | `CssSheet.style_rule` |  |
| <a name="con-focusdecl"></a>`FocusDecl` | `CssSyntax.declaration` |  |
| <a name="con-focusatblock"></a>`FocusAtBlock` | `CssSheet.sheet_item` |  |
| <a name="con-focusother"></a>`FocusOther` | `CssSheet.sheet_item` |  |

### <a name="val-fromdoc"></a>`fromDoc`

```sml
val fromDoc : CssDoc.doc -> cursor option
```

`fromDoc d` focuses on the first top-level rule in `d`, or `NONE` if empty.

### <a name="val-todoc"></a>`toDoc`

```sml
val toDoc : cursor -> CssDoc.doc
```

`toDoc c` zips `c` back to the root and returns the updated lossless [`CssDoc.doc`](../sig/CSS_DOC.md#type-doc).

### <a name="val-current"></a>`current`

```sml
val current : cursor -> focus_kind
```

`current c` returns the AST view of the focused rule, at-block, or declaration.

### <a name="val-rawtext"></a>`rawText`

```sml
val rawText : cursor -> string
```

`rawText c` returns the current CSS source text of the focused item or declaration.

### <a name="val-parent"></a>`parent`

```sml
val parent : cursor -> cursor option
```

`parent c` moves focus up to the enclosing rule or at-block, or `NONE` at top level.

### <a name="val-root"></a>`root`

```sml
val root : cursor -> cursor
```

`root c` moves focus to the first enclosing top-level rule.

### <a name="val-firstchild"></a>`firstChild`

```sml
val firstChild : cursor -> cursor option
```

`firstChild c` descends into the first nested rule (of `@media`/`@supports`)
or first declaration (of a style rule), or `NONE`.

### <a name="val-lastchild"></a>`lastChild`

```sml
val lastChild : cursor -> cursor option
```

`lastChild c` descends into the last nested rule or declaration, or `NONE`.

### <a name="val-downindex"></a>`downIndex`

```sml
val downIndex : cursor * int -> cursor option
```

`downIndex (c, i)` descends into 0-based (or negative from-end) child `i`, or `NONE`.

### <a name="val-nextsibling"></a>`nextSibling`

```sml
val nextSibling : cursor -> cursor option
```

`nextSibling c` moves focus in O(1) to the next sibling rule or declaration.

### <a name="val-prevsibling"></a>`prevSibling`

```sml
val prevSibling : cursor -> cursor option
```

`prevSibling c` moves focus in O(1) to the previous sibling rule or declaration.

### <a name="val-replacedeclaration"></a>`replaceDeclaration`

```sml
val replaceDeclaration : string * string * bool -> cursor -> cursor
```

`replaceDeclaration (prop, valueText, important) c` replaces the focused declaration
losslessly while keeping untouched sibling declarations verbatim.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) if `c` is not focused on a declaration.

### <a name="val-insertdeclarationafter"></a>`insertDeclarationAfter`

```sml
val insertDeclarationAfter : CssSyntax.declaration -> cursor -> cursor
```

`insertDeclarationAfter d c` inserts declaration `d` immediately after the
focused declaration while keeping focus on the original declaration.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) if `c` is not focused on a declaration.

### <a name="val-appenddeclaration"></a>`appendDeclaration`

```sml
val appendDeclaration : CssSyntax.declaration -> cursor -> cursor
```

`appendDeclaration d c` appends declaration `d` to the focused style rule.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) if `c` is not focused on a style rule.

### <a name="val-delete"></a>`delete`

```sml
val delete : cursor -> cursor option
```

`delete c` removes the focused item or declaration, returning focus on its
parent container (or a sibling / `NONE` if the document becomes empty).

---

<sub>Generated by runedoc from lib/css/css\_cursor\_sig.sml; do not edit.</sub>
