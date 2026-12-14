# signature CSS_SHEET

[CSS](../README.md) &rsaquo; Text and terminals &rsaquo; **CSS_SHEET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/css/css\_sheet\_sig.sml](../../../../lib/css/css_sheet_sig.sml) |

## Synopsis

```sml
signature CSS_SHEET
structure CssSheet : CSS_SHEET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CssSheet`](../str/CssSheet.md) |  | [lib/css/css\_sheet.sml](../../../../lib/css/css_sheet.sml) |

Structured CSS stylesheet AST, conversion from [`CssSyntax`](../str/CssSyntax.md), and canonical
and [`Pretty`](../../pretty/str/Pretty.md)\-backed serialization.

Lifts raw [`CssSyntax.stylesheet`](../sig/CSS_SYNTAX.md#type-stylesheet) rules into typed [`StyleRule`](#con-stylerule), [`MediaRule`](#con-mediarule),
[`SupportsRule`](#con-supportsrule), [`NamespaceRule`](#con-namespacerule), [`ImportRule`](#con-importrule), [`FontFaceRule`](#con-fontfacerule),
[`KeyframesRule`](#con-keyframesrule), and [`OtherAtRule`](#con-otheratrule) nodes while dropping rules with invalid
selectors per W3C CSS error recovery.

## Contents

[Structured stylesheet AST](#structured-stylesheet-ast) &middot;
[Parsing, conversion, and formatting](#parsing-conversion-and-formatting)

## Interface

<pre>
signature CSS_SHEET =
sig
  type <a href="#type-style_rule">style_rule</a> = {
    <a href="#fld-style_rule.selectors">selectors</a> : CssSelect.selector_list,
    <a href="#fld-style_rule.declarations">declarations</a> : CssSyntax.declaration list
  }
  type <a href="#type-font_face">font_face</a> = {
    <a href="#fld-font_face.family">family</a> : string option,
    <a href="#fld-font_face.src">src</a> : string list,
    <a href="#fld-font_face.weight">weight</a> : string option,
    <a href="#fld-font_face.style">style</a> : string option,
    <a href="#fld-font_face.unicoderange">unicodeRange</a> : string option,
    <a href="#fld-font_face.declarations">declarations</a> : CssSyntax.declaration list
  }
  type <a href="#type-keyframe_block">keyframe_block</a> = {
    <a href="#fld-keyframe_block.stops">stops</a> : string list,
    <a href="#fld-keyframe_block.declarations">declarations</a> : CssSyntax.declaration list
  }
  datatype <a href="#type-sheet_item">sheet_item</a> =
      <a href="#con-stylerule">StyleRule</a> of style_rule
    | <a href="#con-mediarule">MediaRule</a> of {<a href="#fld-mediarule.query">query</a> : CssMedia.query_list, <a href="#fld-mediarule.items">items</a> : sheet_item list}
    | <a href="#con-supportsrule">SupportsRule</a> of {<a href="#fld-supportsrule.condition">condition</a> : CssSyntax.component_value list, <a href="#fld-supportsrule.items">items</a> : sheet_item list}
    | <a href="#con-namespacerule">NamespaceRule</a> of {<a href="#fld-namespacerule.prefix">prefix</a> : string option, <a href="#fld-namespacerule.uri">uri</a> : string}
    | <a href="#con-importrule">ImportRule</a> of {<a href="#fld-importrule.uri">uri</a> : string, <a href="#fld-importrule.query">query</a> : CssMedia.query_list option}
    | <a href="#con-fontfacerule">FontFaceRule</a> of font_face
    | <a href="#con-keyframesrule">KeyframesRule</a> of {<a href="#fld-keyframesrule.name">name</a> : string, <a href="#fld-keyframesrule.blocks">blocks</a> : keyframe_block list}
    | <a href="#con-otheratrule">OtherAtRule</a> of {
        <a href="#fld-otheratrule.name">name</a> : string,
        <a href="#fld-otheratrule.prelude">prelude</a> : CssSyntax.component_value list,
        <a href="#fld-otheratrule.block">block</a> : CssSyntax.component_value list option
      }
  type <a href="#type-t">t</a> = sheet_item list
  val <a href="#val-parse">parse</a> : string -&gt; t
  val <a href="#val-fromsyntax">fromSyntax</a> : CssSyntax.stylesheet -&gt; t
  val <a href="#val-tostring">toString</a> : t -&gt; string
  val <a href="#val-pretty">pretty</a> : int -&gt; t -&gt; string
end
</pre>

## Structured stylesheet AST

### <a name="type-style_rule"></a>`style_rule`

```sml
type style_rule = {
  selectors : CssSelect.selector_list,
  declarations : CssSyntax.declaration list
}
```

A qualified style rule with parsed selectors and declarations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-style_rule.selectors"></a>`selectors` | `CssSelect.selector_list` |  |
| <a name="fld-style_rule.declarations"></a>`declarations` | `CssSyntax.declaration list` |  |

### <a name="type-font_face"></a>`font_face`

```sml
type font_face = {
  family : string option,
  src : string list,
  weight : string option,
  style : string option,
  unicodeRange : string option,
  declarations : CssSyntax.declaration list
}
```

Parsed `@font-face` descriptor summary alongside its full declaration
list.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-font_face.family"></a>`family` | `string option` |  |
| <a name="fld-font_face.src"></a>`src` | `string list` |  |
| <a name="fld-font_face.weight"></a>`weight` | `string option` |  |
| <a name="fld-font_face.style"></a>`style` | `string option` |  |
| <a name="fld-font_face.unicoderange"></a>`unicodeRange` | `string option` |  |
| <a name="fld-font_face.declarations"></a>`declarations` | `CssSyntax.declaration list` |  |

### <a name="type-keyframe_block"></a>`keyframe_block`

```sml
type keyframe_block = {
  stops : string list,
  declarations : CssSyntax.declaration list
}
```

A single stop block inside `@keyframes` (e.g. `from`, `50%`, `to`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-keyframe_block.stops"></a>`stops` | `string list` |  |
| <a name="fld-keyframe_block.declarations"></a>`declarations` | `CssSyntax.declaration list` |  |

### <a name="type-sheet_item"></a>`sheet_item`

```sml
datatype sheet_item =
    StyleRule of style_rule
  | MediaRule of {query : CssMedia.query_list, items : sheet_item list}
  | SupportsRule of {condition : CssSyntax.component_value list, items : sheet_item list}
  | NamespaceRule of {prefix : string option, uri : string}
  | ImportRule of {uri : string, query : CssMedia.query_list option}
  | FontFaceRule of font_face
  | KeyframesRule of {name : string, blocks : keyframe_block list}
  | OtherAtRule of {
      name : string,
      prelude : CssSyntax.component_value list,
      block : CssSyntax.component_value list option
    }
```

A structured rule inside a stylesheet or conditional group rule.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-stylerule"></a>`StyleRule` | `style_rule` |  |
| <a name="con-mediarule"></a>`MediaRule` | `{query : CssMedia.query_list, items : sheet_item list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mediarule.query"></a>`query` | `CssMedia.query_list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mediarule.items"></a>`items` | `sheet_item list` |  |
| <a name="con-supportsrule"></a>`SupportsRule` | `{condition : CssSyntax.component_value list, items : sheet_item list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supportsrule.condition"></a>`condition` | `CssSyntax.component_value list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-supportsrule.items"></a>`items` | `sheet_item list` |  |
| <a name="con-namespacerule"></a>`NamespaceRule` | `{prefix : string option, uri : string}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-namespacerule.prefix"></a>`prefix` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-namespacerule.uri"></a>`uri` | `string` |  |
| <a name="con-importrule"></a>`ImportRule` | `{uri : string, query : CssMedia.query_list option}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-importrule.uri"></a>`uri` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-importrule.query"></a>`query` | `CssMedia.query_list option` |  |
| <a name="con-fontfacerule"></a>`FontFaceRule` | `font_face` |  |
| <a name="con-keyframesrule"></a>`KeyframesRule` | `{name : string, blocks : keyframe_block list}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-keyframesrule.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-keyframesrule.blocks"></a>`blocks` | `keyframe_block list` |  |
| <a name="con-otheratrule"></a>`OtherAtRule` | `{ name : string, prelude : CssSyntax.component_value list, block : CssSyntax.component_value list option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-otheratrule.name"></a>`name` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-otheratrule.prelude"></a>`prelude` | `CssSyntax.component_value list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-otheratrule.block"></a>`block` | `CssSyntax.component_value list option` |  |

### <a name="type-t"></a>`t`

```sml
type t = sheet_item list
```

A structured stylesheet as an ordered list of [`sheet_item`](#type-sheet_item) values.

## Parsing, conversion, and formatting

### <a name="val-parse"></a>`parse`

```sml
val parse : string -> t
```

`parse s` parses CSS text `s` into a structured stylesheet.

**Example** `List.length (parse "rect { fill: red; } @media screen { circle { r: 4px; } }") = 2`

### <a name="val-fromsyntax"></a>`fromSyntax`

```sml
val fromSyntax : CssSyntax.stylesheet -> t
```

`fromSyntax sheet` lifts a raw [`CssSyntax.stylesheet`](../sig/CSS_SYNTAX.md#type-stylesheet) into structured
[`sheet_item`](#type-sheet_item) values, dropping qualified rules whose selectors fail to
parse.

**Example** `List.length (fromSyntax (CssSyntax.parseStylesheet "@namespace svg \"http://www.w3.org/2000/svg\";")) = 1`

### <a name="val-tostring"></a>`toString`

```sml
val toString : t -> string
```

`toString sheet` serializes `sheet` to valid CSS text.

**Example** `List.length (parse (toString (parse "rect { fill: red; }"))) = 1`

### <a name="val-pretty"></a>`pretty`

```sml
val pretty : int -> t -> string
```

`pretty width sheet` pretty-prints `sheet` to target column width `width`
using [`Pretty`](../../pretty/str/Pretty.md).

**Example** `List.length (parse (pretty 80 (parse "@media screen { a { color: red; } }"))) = 1`

---

<sub>Generated by runedoc from lib/css/css\_sheet\_sig.sml; do not edit.</sub>
