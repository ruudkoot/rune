# signature CSS_BUILD

[CSS](../README.md) &rsaquo; XML and Web &rsaquo; **CSS_BUILD**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_build\_sig.sml](../../../../lib/css/css_build_sig.sml) |

## Synopsis

```sml
signature CSS_BUILD
structure CssBuild :> CSS_BUILD
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssBuild`](../str/CssBuild.md) |  | [lib/css/css\_build.sml](../../../../lib/css/css_build.sml) |

Fluent CSS builder combinators constructing [`CssSyntax.declaration`](../sig/CSS_SYNTAX.md#type-declaration),
[`CssSelect.selector_list`](../sig/CSS_SELECT.md#type-selector_list), and structured [`CssSheet.t`](../sig/CSS_SHEET.md#type-t) stylesheets.

## Interface

<pre>
signature CSS_BUILD =
sig
  val <a href="#val-sel">sel</a> : string -&gt; CssSelect.selector_list
  val <a href="#val-decl">decl</a> : string * string -&gt; CssSyntax.declaration
  val <a href="#val-importantdecl">importantDecl</a> : string * string -&gt; CssSyntax.declaration
  val <a href="#val-customprop">customProp</a> : string * string -&gt; CssSyntax.declaration
  val <a href="#val-decls">decls</a> : (string * string) list -&gt; CssSyntax.declaration list
  val <a href="#val-rule">rule</a> : string * CssSyntax.declaration list -&gt; CssSheet.sheet_item
  val <a href="#val-rulewith">ruleWith</a> : CssSelect.selector_list * CssSyntax.declaration list -&gt; CssSheet.sheet_item
  val <a href="#val-rules">rules</a> : (string * (string * string) list) list -&gt; CssSheet.t
  val <a href="#val-media">media</a> : string * CssSheet.sheet_item list -&gt; CssSheet.sheet_item
  val <a href="#val-supports">supports</a> : string * CssSheet.sheet_item list -&gt; CssSheet.sheet_item
  val <a href="#val-namespace">namespace</a> : string option * string -&gt; CssSheet.sheet_item
  val <a href="#val-importrule">importRule</a> : string * string option -&gt; CssSheet.sheet_item
  val <a href="#val-fontface">fontFace</a> : CssSyntax.declaration list -&gt; CssSheet.sheet_item
  val <a href="#val-keyframes">keyframes</a> : string * (string list * CssSyntax.declaration list) list -&gt; CssSheet.sheet_item
  val <a href="#val-sheet">sheet</a> : CssSheet.sheet_item list -&gt; CssSheet.t
end
</pre>

### <a name="val-sel"></a>`sel`

```sml
val sel : string -> CssSelect.selector_list
```

`sel s` parses selector list `s`.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) (`Selector`) if `s` is invalid.

**Example** `CssSelect.toString (CssBuild.sel "a > b.c") = "a > b.c"`

### <a name="val-decl"></a>`decl`

```sml
val decl : string * string -> CssSyntax.declaration
```

`decl (name, value)` constructs a CSS declaration `name: value`.

**Example** `#name (CssBuild.decl ("color", "red")) = "color"`

### <a name="val-importantdecl"></a>`importantDecl`

```sml
val importantDecl : string * string -> CssSyntax.declaration
```

`importantDecl (name, value)` constructs an `!important` CSS declaration.

### <a name="val-customprop"></a>`customProp`

```sml
val customProp : string * string -> CssSyntax.declaration
```

`customProp (name, value)` constructs a `--*` custom property declaration.

### <a name="val-decls"></a>`decls`

```sml
val decls : (string * string) list -> CssSyntax.declaration list
```

`decls pairs` constructs a list of declarations from `(name, value)` pairs.

### <a name="val-rule"></a>`rule`

```sml
val rule : string * CssSyntax.declaration list -> CssSheet.sheet_item
```

`rule (selector, ds)` builds a qualified [`CssSheet.StyleRule`](../sig/CSS_SHEET.md#con-stylerule) from `selector` and `ds`.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) (`Selector`) if `selector` is invalid.

### <a name="val-rulewith"></a>`ruleWith`

```sml
val ruleWith : CssSelect.selector_list * CssSyntax.declaration list -> CssSheet.sheet_item
```

`ruleWith (sels, ds)` builds a qualified [`CssSheet.StyleRule`](../sig/CSS_SHEET.md#con-stylerule) from parsed `sels`.

### <a name="val-rules"></a>`rules`

```sml
val rules : (string * (string * string) list) list -> CssSheet.t
```

`rules pairs` constructs a [`CssSheet.t`](../sig/CSS_SHEET.md#type-t) from `(selector, declarationPairs)` entries.

**Raises** [`CssPos.CssError`](../sig/CSS_POS.md#exn-csserror) (`Selector`) if any selector is invalid.

### <a name="val-media"></a>`media`

```sml
val media : string * CssSheet.sheet_item list -> CssSheet.sheet_item
```

`media (queryStr, items)` wraps `items` in a `@media` rule.

### <a name="val-supports"></a>`supports`

```sml
val supports : string * CssSheet.sheet_item list -> CssSheet.sheet_item
```

`supports (condStr, items)` wraps `items` in a `@supports` rule.

### <a name="val-namespace"></a>`namespace`

```sml
val namespace : string option * string -> CssSheet.sheet_item
```

`namespace (prefixOpt, uri)` constructs a `@namespace` rule.

### <a name="val-importrule"></a>`importRule`

```sml
val importRule : string * string option -> CssSheet.sheet_item
```

`importRule (uri, mediaOpt)` constructs an `@import` rule.

### <a name="val-fontface"></a>`fontFace`

```sml
val fontFace : CssSyntax.declaration list -> CssSheet.sheet_item
```

`fontFace ds` constructs a `@font-face` rule extracting standard descriptors.

### <a name="val-keyframes"></a>`keyframes`

```sml
val keyframes : string * (string list * CssSyntax.declaration list) list -> CssSheet.sheet_item
```

`keyframes (name, stopsList)` constructs a `@keyframes` rule.

### <a name="val-sheet"></a>`sheet`

```sml
val sheet : CssSheet.sheet_item list -> CssSheet.t
```

`sheet items` wraps a list of [`CssSheet.sheet_item`](../sig/CSS_SHEET.md#type-sheet_item) values as a [`CssSheet.t`](../sig/CSS_SHEET.md#type-t).

---

<sub>Generated by runedoc from lib/css/css\_build\_sig.sml; do not edit.</sub>
