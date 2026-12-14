# signature FONT_LAYOUT

[Font shaping, LaTeX math, and rasterization](../README.md) &rsaquo; Graphics &rsaquo; **FONT_LAYOUT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/font/font\_layout\_sig.sml](../../../../lib/font/font_layout_sig.sml) |

## Synopsis

```sml
signature FONT_LAYOUT
structure FontLayout :> FONT_LAYOUT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FontLayout`](../str/FontLayout.md) |  | [lib/font/font\_layout.sml](../../../../lib/font/font_layout.sml) |

Multi-line bidirectional paragraph layout with greedy and Knuth-Plass (1981)
optimal line breaking and mixed prose / inline LaTeX math spans.

## Contents

[Types](#types) &middot;
[Paragraph layout entry points](#paragraph-layout-entry-points)

## Interface

<pre>
signature FONT_LAYOUT =
sig
  datatype <a href="#type-wrap_mode">wrap_mode</a> =
      <a href="#con-nowrap">NoWrap</a>
    | <a href="#con-greedywrap">GreedyWrap</a>
    | <a href="#con-knuthplassoptimal">KnuthPlassOptimal</a>
  datatype <a href="#type-align">align</a> =
      <a href="#con-alignleft">AlignLeft</a>
    | <a href="#con-aligncenter">AlignCenter</a>
    | <a href="#con-alignright">AlignRight</a>
    | <a href="#con-alignjustify">AlignJustify</a>
  datatype <a href="#type-inline">inline</a> =
      <a href="#con-textspan">TextSpan</a> of {
        <a href="#fld-textspan.text">text</a> : string,
        <a href="#fld-textspan.query">query</a> : FontBook.query,
        <a href="#fld-textspan.sizept">sizePt</a> : real,
        <a href="#fld-textspan.features">features</a> : FontShape.feature list
      }
    | <a href="#con-inlinemath">InlineMath</a> of {
        <a href="#fld-inlinemath.latex">latex</a> : string,
        <a href="#fld-inlinemath.sizept">sizePt</a> : real,
        <a href="#fld-inlinemath.style">style</a> : FontMath.math_style
      }
  type <a href="#type-positioned_glyph">positioned_glyph</a> = {
    <a href="#fld-positioned_glyph.font">font</a> : OpenType.font,
    <a href="#fld-positioned_glyph.glyphid">glyphId</a> : int,
    <a href="#fld-positioned_glyph.codepoint">codepoint</a> : int option,
    <a href="#fld-positioned_glyph.sizept">sizePt</a> : real,
    <a href="#fld-positioned_glyph.xpt">xPt</a> : real,
    <a href="#fld-positioned_glyph.ypt">yPt</a> : real,
    <a href="#fld-positioned_glyph.cluster">cluster</a> : int
  }
  type <a href="#type-rule_box">rule_box</a> = {<a href="#fld-rule_box.xpt">xPt</a> : real, <a href="#fld-rule_box.ypt">yPt</a> : real, <a href="#fld-rule_box.widthpt">widthPt</a> : real, <a href="#fld-rule_box.heightpt">heightPt</a> : real}
  type <a href="#type-line">line</a> = {
    <a href="#fld-line.glyphs">glyphs</a> : positioned_glyph list,
    <a href="#fld-line.rules">rules</a> : rule_box list,
    <a href="#fld-line.widthpt">widthPt</a> : real,
    <a href="#fld-line.ascentpt">ascentPt</a> : real,
    <a href="#fld-line.descentpt">descentPt</a> : real,
    <a href="#fld-line.baselineypt">baselineYPt</a> : real
  }
  type <a href="#type-paragraph">paragraph</a> = {
    <a href="#fld-paragraph.lines">lines</a> : line list,
    <a href="#fld-paragraph.widthpt">widthPt</a> : real,
    <a href="#fld-paragraph.heightpt">heightPt</a> : real,
    <a href="#fld-paragraph.firstbaselineypt">firstBaselineYPt</a> : real
  }
  type <a href="#type-paragraph_options">paragraph_options</a> = {
    <a href="#fld-paragraph_options.book">book</a> : FontBook.t,
    <a href="#fld-paragraph_options.typeface">typeface</a> : FontBook.typeface_pair,
    <a href="#fld-paragraph_options.sizept">sizePt</a> : real,
    <a href="#fld-paragraph_options.maxwidthpt">maxWidthPt</a> : real option,
    <a href="#fld-paragraph_options.lineheightfactor">lineHeightFactor</a> : real,
    <a href="#fld-paragraph_options.basedir">baseDir</a> : FontBidi.base_dir,
    <a href="#fld-paragraph_options.wrap">wrap</a> : wrap_mode,
    <a href="#fld-paragraph_options.align">align</a> : align,
    <a href="#fld-paragraph_options.tabularnums">tabularNums</a> : bool
  }
  val <a href="#val-layoutparagraph">layoutParagraph</a> : paragraph_options -&gt; string -&gt; paragraph
  val <a href="#val-layoutmixedmath">layoutMixedMath</a> : paragraph_options -&gt; string -&gt; paragraph
  val <a href="#val-layoutrich">layoutRich</a> : {
    <a href="#fld-layoutrich.book">book</a> : FontBook.t,
    <a href="#fld-layoutrich.maxwidthpt">maxWidthPt</a> : real option,
    <a href="#fld-layoutrich.lineheightfactor">lineHeightFactor</a> : real,
    <a href="#fld-layoutrich.basedir">baseDir</a> : FontBidi.base_dir,
    <a href="#fld-layoutrich.wrap">wrap</a> : wrap_mode,
    <a href="#fld-layoutrich.align">align</a> : align
  } -&gt; inline list -&gt; paragraph
end
</pre>

## Types

### <a name="type-wrap_mode"></a>`wrap_mode`

```sml
datatype wrap_mode =
    NoWrap
  | GreedyWrap
  | KnuthPlassOptimal
```

Line-wrapping algorithm used to break paragraphs across `maxWidthPt`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nowrap"></a>`NoWrap` |  | Break only on explicit mandatory newlines. |
| <a name="con-greedywrap"></a>`GreedyWrap` |  | Fit as many breakable tokens as possible on each line left-to-right. |
| <a name="con-knuthplassoptimal"></a>`KnuthPlassOptimal` |  | Knuth-Plass (1981) dynamic-programming minimum-demerits line breaking. |

### <a name="type-align"></a>`align`

```sml
datatype align =
    AlignLeft
  | AlignCenter
  | AlignRight
  | AlignJustify
```

Horizontal alignment of lines within the paragraph measure.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-alignleft"></a>`AlignLeft` |  | Flush left at `x = 0`. |
| <a name="con-aligncenter"></a>`AlignCenter` |  | Horizontally centered within the line measure. |
| <a name="con-alignright"></a>`AlignRight` |  | Flush right against the line measure. |
| <a name="con-alignjustify"></a>`AlignJustify` |  | Expand inter-word spaces on non-final lines to fill the measure. |

### <a name="type-inline"></a>`inline`

```sml
datatype inline =
    TextSpan of {
      text : string,
      query : FontBook.query,
      sizePt : real,
      features : FontShape.feature list
    }
  | InlineMath of {
      latex : string,
      sizePt : real,
      style : FontMath.math_style
    }
```

A single inline element in a rich styled paragraph.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-textspan"></a>`TextSpan` | `{ text : string, query : FontBook.query, sizePt : real, features : FontShape.feature list }` | Prose text span with explicit font query, point size, and OpenType features. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textspan.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textspan.query"></a>`query` | `FontBook.query` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textspan.sizept"></a>`sizePt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-textspan.features"></a>`features` | `FontShape.feature list` |  |
| <a name="con-inlinemath"></a>`InlineMath` | `{ latex : string, sizePt : real, style : FontMath.math_style }` | Inline LaTeX math span aligned on the shared prose baseline. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inlinemath.latex"></a>`latex` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inlinemath.sizept"></a>`sizePt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-inlinemath.style"></a>`style` | `FontMath.math_style` |  |

### <a name="type-positioned_glyph"></a>`positioned_glyph`

```sml
type positioned_glyph = {
  font : OpenType.font,
  glyphId : int,
  codepoint : int option,
  sizePt : real,
  xPt : real,
  yPt : real,
  cluster : int
}
```

A shaped glyph positioned relative to its line's `y = 0` baseline (Y-up in points).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-positioned_glyph.font"></a>`font` | `OpenType.font` |  |
| <a name="fld-positioned_glyph.glyphid"></a>`glyphId` | `int` |  |
| <a name="fld-positioned_glyph.codepoint"></a>`codepoint` | `int option` |  |
| <a name="fld-positioned_glyph.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-positioned_glyph.xpt"></a>`xPt` | `real` |  |
| <a name="fld-positioned_glyph.ypt"></a>`yPt` | `real` |  |
| <a name="fld-positioned_glyph.cluster"></a>`cluster` | `int` |  |

### <a name="type-rule_box"></a>`rule_box`

```sml
type rule_box = {xPt : real, yPt : real, widthPt : real, heightPt : real}
```

A filled axis-aligned rule (such as a fraction bar or radical vinculum) relative to the line baseline.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rule_box.xpt"></a>`xPt` | `real` |  |
| <a name="fld-rule_box.ypt"></a>`yPt` | `real` |  |
| <a name="fld-rule_box.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-rule_box.heightpt"></a>`heightPt` | `real` |  |

### <a name="type-line"></a>`line`

```sml
type line = {
  glyphs : positioned_glyph list,
  rules : rule_box list,
  widthPt : real,
  ascentPt : real,
  descentPt : real,
  baselineYPt : real
}
```

One laid-out horizontal line with shared-baseline glyphs, math rules, and vertical metrics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-line.glyphs"></a>`glyphs` | `positioned_glyph list` |  |
| <a name="fld-line.rules"></a>`rules` | `rule_box list` |  |
| <a name="fld-line.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-line.ascentpt"></a>`ascentPt` | `real` |  |
| <a name="fld-line.descentpt"></a>`descentPt` | `real` |  |
| <a name="fld-line.baselineypt"></a>`baselineYPt` | `real` |  |

### <a name="type-paragraph"></a>`paragraph`

```sml
type paragraph = {
  lines : line list,
  widthPt : real,
  heightPt : real,
  firstBaselineYPt : real
}
```

A laid-out multi-line paragraph with aggregate dimensions and first-line baseline offset.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-paragraph.lines"></a>`lines` | `line list` |  |
| <a name="fld-paragraph.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-paragraph.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-paragraph.firstbaselineypt"></a>`firstBaselineYPt` | `real` |  |

### <a name="type-paragraph_options"></a>`paragraph_options`

```sml
type paragraph_options = {
  book : FontBook.t,
  typeface : FontBook.typeface_pair,
  sizePt : real,
  maxWidthPt : real option,
  lineHeightFactor : real,
  baseDir : FontBidi.base_dir,
  wrap : wrap_mode,
  align : align,
  tabularNums : bool
}
```

Formatting, wrapping, alignment, and typeface options for paragraph layout.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-paragraph_options.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-paragraph_options.typeface"></a>`typeface` | `FontBook.typeface_pair` |  |
| <a name="fld-paragraph_options.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-paragraph_options.maxwidthpt"></a>`maxWidthPt` | `real option` |  |
| <a name="fld-paragraph_options.lineheightfactor"></a>`lineHeightFactor` | `real` |  |
| <a name="fld-paragraph_options.basedir"></a>`baseDir` | `FontBidi.base_dir` |  |
| <a name="fld-paragraph_options.wrap"></a>`wrap` | `wrap_mode` |  |
| <a name="fld-paragraph_options.align"></a>`align` | `align` |  |
| <a name="fld-paragraph_options.tabularnums"></a>`tabularNums` | `bool` |  |

## Paragraph layout entry points

### <a name="val-layoutparagraph"></a>`layoutParagraph`

```sml
val layoutParagraph : paragraph_options -> string -> paragraph
```

`layoutParagraph opts text` lays out plain bidirectional UTF-8 prose `text` into wrapped lines.

**Example** `let val b = FontBook.default () val p = layoutParagraph {book = b, typeface = FontBook.latinModernPair, sizePt = 12.0, maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirAuto, wrap = NoWrap, align = AlignLeft, tabularNums = true} "Hello world" in List.length (#lines p) = 1 andalso #widthPt p > 0.0 end`

### <a name="val-layoutmixedmath"></a>`layoutMixedMath`

```sml
val layoutMixedMath : paragraph_options -> string -> paragraph
```

`layoutMixedMath opts text` splits `text` on unescaped `$...$` math spans (honoring `\$`) and lays out prose and math on one shared `y = 0` baseline.

**Example** `let val b = FontBook.default () val p = layoutMixedMath {book = b, typeface = FontBook.latinModernPair, sizePt = 12.0, maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr, wrap = NoWrap, align = AlignLeft, tabularNums = true} "Value $x^2 + 1$" in List.length (#lines p) = 1 andalso #widthPt p > 0.0 end`

### <a name="val-layoutrich"></a>`layoutRich`

```sml
val layoutRich : {
  book : FontBook.t,
  maxWidthPt : real option,
  lineHeightFactor : real,
  baseDir : FontBidi.base_dir,
  wrap : wrap_mode,
  align : align
} -> inline list -> paragraph
```

`layoutRich cfg spans` lays out a heterogeneous list of styled [`TextSpan`](#con-textspan) and [`InlineMath`](#con-inlinemath) items.

**Example** `let val b = FontBook.default () val p = layoutRich {book = b, maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr, wrap = NoWrap, align = AlignLeft} [TextSpan {text = "A ", query = FontBook.defaultQuery, sizePt = 12.0, features = []}, InlineMath {latex = "x+1", sizePt = 12.0, style = FontMath.TextStyle}] in List.length (#lines p) = 1 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layoutrich.book"></a>`book` | `FontBook.t` |  |
| <a name="fld-layoutrich.maxwidthpt"></a>`maxWidthPt` | `real option` |  |
| <a name="fld-layoutrich.lineheightfactor"></a>`lineHeightFactor` | `real` |  |
| <a name="fld-layoutrich.basedir"></a>`baseDir` | `FontBidi.base_dir` |  |
| <a name="fld-layoutrich.wrap"></a>`wrap` | `wrap_mode` |  |
| <a name="fld-layoutrich.align"></a>`align` | `align` |  |

---

<sub>Generated by runedoc from lib/font/font\_layout\_sig.sml; do not edit.</sub>
