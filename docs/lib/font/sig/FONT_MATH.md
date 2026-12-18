# signature FONT_MATH

[Font shaping, LaTeX math, and rasterization](../README.md) &rsaquo; Graphics &rsaquo; **FONT_MATH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/font/font\_math\_sig.sml](../../../../lib/font/font_math_sig.sml) |

## Synopsis

```sml
signature FONT_MATH
structure FontMath :> FONT_MATH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FontMath`](../str/FontMath.md) |  | [lib/font/font\_math.sml](../../../../lib/font/font_math.sml) |

LaTeX math parser and ISO/IEC 14496-22 section 6.3.6 OpenType MATH table
plus Knuth TeXbook Appendix G formula layout engine.

## Contents

[Types](#types) &middot;
[Shared OpenType MATH metrics, stretching, and layout combinators](#shared-opentype-math-metrics-stretching-and-layout-combinators) &middot;
[Parsing, layout, and vector outline export](#parsing-layout-and-vector-outline-export)

## Interface

<pre>
signature FONT_MATH =
sig
  datatype <a href="#type-math_style">math_style</a> =
      <a href="#con-displaystyle">DisplayStyle</a>
    | <a href="#con-textstyle">TextStyle</a>
    | <a href="#con-scriptstyle">ScriptStyle</a>
    | <a href="#con-scriptscriptstyle">ScriptScriptStyle</a>
  datatype <a href="#type-math_font_style">math_font_style</a> =
      <a href="#con-mathdefault">MathDefault</a>
    | <a href="#con-mathroman">MathRoman</a>
    | <a href="#con-mathbold">MathBold</a>
    | <a href="#con-mathitalic">MathItalic</a>
    | <a href="#con-mathsans">MathSans</a>
    | <a href="#con-mathmono">MathMono</a>
    | <a href="#con-mathcal">MathCal</a>
    | <a href="#con-mathblackboard">MathBlackboard</a>
  datatype <a href="#type-math_ast">math_ast</a> =
      <a href="#con-mord">MOrd</a> of string
    | <a href="#con-mop">MOp</a> of {<a href="#fld-mop.text">text</a> : string, <a href="#fld-mop.limits">limits</a> : bool option}
    | <a href="#con-mbin">MBin</a> of string
    | <a href="#con-mrel">MRel</a> of string
    | <a href="#con-mopen">MOpen</a> of string
    | <a href="#con-mclose">MClose</a> of string
    | <a href="#con-mpunct">MPunct</a> of string
    | <a href="#con-mfrac">MFrac</a> of {<a href="#fld-mfrac.num">num</a> : math_ast, <a href="#fld-mfrac.den">den</a> : math_ast, <a href="#fld-mfrac.barthickness">barThickness</a> : real option}
    | <a href="#con-msqrt">MSqrt</a> of {<a href="#fld-msqrt.index">index</a> : math_ast option, <a href="#fld-msqrt.radicand">radicand</a> : math_ast}
    | <a href="#con-mscript">MScript</a> of {<a href="#fld-mscript.base">base</a> : math_ast, <a href="#fld-mscript.sub">sub</a> : math_ast option, <a href="#fld-mscript.sup">sup</a> : math_ast option}
    | <a href="#con-maccent">MAccent</a> of {<a href="#fld-maccent.accent">accent</a> : string, <a href="#fld-maccent.wide">wide</a> : bool, <a href="#fld-maccent.body">body</a> : math_ast}
    | <a href="#con-mdelim">MDelim</a> of {<a href="#fld-mdelim.left">left</a> : string, <a href="#fld-mdelim.right">right</a> : string, <a href="#fld-mdelim.body">body</a> : math_ast}
    | <a href="#con-mmatrix">MMatrix</a> of {<a href="#fld-mmatrix.left">left</a> : string, <a href="#fld-mmatrix.right">right</a> : string, <a href="#fld-mmatrix.rows">rows</a> : math_ast list list}
    | <a href="#con-mtext">MText</a> of string
    | <a href="#con-mstyled">MStyled</a> of math_font_style * math_ast
    | <a href="#con-mspace">MSpace</a> of real
    | <a href="#con-mrow">MRow</a> of math_ast list
  datatype <a href="#type-math_prim">math_prim</a> =
      <a href="#con-mathglyph">MathGlyph</a> of {
        <a href="#fld-mathglyph.font">font</a> : OpenType.font,
        <a href="#fld-mathglyph.glyphid">glyphId</a> : int,
        <a href="#fld-mathglyph.codepoint">codepoint</a> : int option,
        <a href="#fld-mathglyph.sizept">sizePt</a> : real,
        <a href="#fld-mathglyph.xpt">xPt</a> : real,
        <a href="#fld-mathglyph.ypt">yPt</a> : real
      }
    | <a href="#con-mathrule">MathRule</a> of {<a href="#fld-mathrule.xpt">xPt</a> : real, <a href="#fld-mathrule.ypt">yPt</a> : real, <a href="#fld-mathrule.widthpt">widthPt</a> : real, <a href="#fld-mathrule.heightpt">heightPt</a> : real}
  type <a href="#type-math_box">math_box</a> = {
    <a href="#fld-math_box.widthpt">widthPt</a> : real,
    <a href="#fld-math_box.ascentpt">ascentPt</a> : real,
    <a href="#fld-math_box.descentpt">descentPt</a> : real,
    <a href="#fld-math_box.italiccorrpt">italicCorrPt</a> : real,
    <a href="#fld-math_box.prims">prims</a> : math_prim list
  }
  exception <a href="#exn-mathparseerror">MathParseError</a> of {<a href="#fld-mathparseerror.offset">offset</a> : int, <a href="#fld-mathparseerror.message">message</a> : string}
  type <a href="#type-box_metrics">box_metrics</a> = {
    <a href="#fld-box_metrics.widthpt">widthPt</a> : real,
    <a href="#fld-box_metrics.ascentpt">ascentPt</a> : real,
    <a href="#fld-box_metrics.descentpt">descentPt</a> : real,
    <a href="#fld-box_metrics.italiccorrpt">italicCorrPt</a> : real
  }
  val <a href="#val-glyphmetricspt">glyphMetricsPt</a> : {
    <a href="#fld-glyphmetricspt.font">font</a> : OpenType.font,
    <a href="#fld-glyphmetricspt.mathtable">mathTable</a> : OpenTypeMath.math_table option,
    <a href="#fld-glyphmetricspt.glyphid">glyphId</a> : int,
    <a href="#fld-glyphmetricspt.sizept">sizePt</a> : real,
    <a href="#fld-glyphmetricspt.emptyascdescfallback">emptyAscDescFallback</a> : bool
  } -&gt; {advancePt : real, ascentPt : real, descentPt : real, italicCorrPt : real}
  val <a href="#val-stretchglyph">stretchGlyph</a> : {
    <a href="#fld-stretchglyph.mathfont">mathFont</a> : OpenType.font,
    <a href="#fld-stretchglyph.mathtable">mathTable</a> : OpenTypeMath.math_table,
    <a href="#fld-stretchglyph.codepoint">codepoint</a> : int,
    <a href="#fld-stretchglyph.glyphid">glyphId</a> : int,
    <a href="#fld-stretchglyph.sizept">sizePt</a> : real,
    <a href="#fld-stretchglyph.isvertical">isVertical</a> : bool,
    <a href="#fld-stretchglyph.targetpt">targetPt</a> : real,
    <a href="#fld-stretchglyph.centeronaxis">centerOnAxis</a> : bool
  } -&gt; math_box
  val <a href="#val-layoutfractiongeom">layoutFractionGeom</a> : {
    <a href="#fld-layoutfractiongeom.mathtable">mathTable</a> : OpenTypeMath.math_table,
    <a href="#fld-layoutfractiongeom.unitsperem">unitsPerEm</a> : int,
    <a href="#fld-layoutfractiongeom.sizept">sizePt</a> : real,
    <a href="#fld-layoutfractiongeom.display">display</a> : bool,
    <a href="#fld-layoutfractiongeom.rulethicknesspt">ruleThicknessPt</a> : real option,
    <a href="#fld-layoutfractiongeom.padxpt">padXPt</a> : real,
    <a href="#fld-layoutfractiongeom.numalign">numAlign</a> : int,
    <a href="#fld-layoutfractiongeom.denalign">denAlign</a> : int,
    <a href="#fld-layoutfractiongeom.num">num</a> : box_metrics,
    <a href="#fld-layoutfractiongeom.den">den</a> : box_metrics
  } -&gt; {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    numX : real,
    numY : real,
    denX : real,
    denY : real,
    rule : {xPt : real, yPt : real, widthPt : real, heightPt : real} option
  }
  val <a href="#val-layoutscriptsgeom">layoutScriptsGeom</a> : {
    <a href="#fld-layoutscriptsgeom.mathtable">mathTable</a> : OpenTypeMath.math_table,
    <a href="#fld-layoutscriptsgeom.unitsperem">unitsPerEm</a> : int,
    <a href="#fld-layoutscriptsgeom.sizept">sizePt</a> : real,
    <a href="#fld-layoutscriptsgeom.cramped">cramped</a> : bool,
    <a href="#fld-layoutscriptsgeom.ispre">isPre</a> : bool,
    <a href="#fld-layoutscriptsgeom.singlechar">singleChar</a> : bool,
    <a href="#fld-layoutscriptsgeom.basefirstgid">baseFirstGid</a> : int option,
    <a href="#fld-layoutscriptsgeom.baselastgid">baseLastGid</a> : int option,
    <a href="#fld-layoutscriptsgeom.base">base</a> : box_metrics,
    <a href="#fld-layoutscriptsgeom.sub">sub</a> : box_metrics option,
    <a href="#fld-layoutscriptsgeom.sup">sup</a> : box_metrics option
  } -&gt; {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    subX : real,
    subY : real,
    supX : real,
    supY : real
  }
  val <a href="#val-layoutlimitsgeom">layoutLimitsGeom</a> : {
    <a href="#fld-layoutlimitsgeom.mathtable">mathTable</a> : OpenTypeMath.math_table,
    <a href="#fld-layoutlimitsgeom.unitsperem">unitsPerEm</a> : int,
    <a href="#fld-layoutlimitsgeom.sizept">sizePt</a> : real,
    <a href="#fld-layoutlimitsgeom.isaccent">isAccent</a> : bool,
    <a href="#fld-layoutlimitsgeom.base">base</a> : box_metrics,
    <a href="#fld-layoutlimitsgeom.under">under</a> : box_metrics option,
    <a href="#fld-layoutlimitsgeom.over">over</a> : box_metrics option
  } -&gt; {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    baseX : real,
    underX : real,
    underY : real,
    overX : real,
    overY : real
  }
  val <a href="#val-layoutradicalgeom">layoutRadicalGeom</a> : {
    <a href="#fld-layoutradicalgeom.mathtable">mathTable</a> : OpenTypeMath.math_table,
    <a href="#fld-layoutradicalgeom.unitsperem">unitsPerEm</a> : int,
    <a href="#fld-layoutradicalgeom.sizept">sizePt</a> : real,
    <a href="#fld-layoutradicalgeom.display">display</a> : bool,
    <a href="#fld-layoutradicalgeom.radicand">radicand</a> : box_metrics,
    <a href="#fld-layoutradicalgeom.surd">surd</a> : box_metrics,
    <a href="#fld-layoutradicalgeom.degree">degree</a> : box_metrics option,
    <a href="#fld-layoutradicalgeom.ruleoverhangpt">ruleOverhangPt</a> : real
  } -&gt; {
    widthPt : real,
    ascentPt : real,
    descentPt : real,
    surdX : real,
    surdY : real,
    radX : real,
    degX : real,
    degY : real,
    rule : {xPt : real, yPt : real, widthPt : real, heightPt : real}
  }
  val <a href="#val-parselatex">parseLatex</a> : string -&gt; math_ast
  val <a href="#val-layoutast">layoutAst</a> : FontBook.t * {
    <a href="#fld-layoutast.typeface">typeface</a> : FontBook.typeface_pair,
    <a href="#fld-layoutast.sizept">sizePt</a> : real,
    <a href="#fld-layoutast.style">style</a> : math_style
  } -&gt; math_ast -&gt; math_box
  val <a href="#val-typeset">typeset</a> : FontBook.t * {
    <a href="#fld-typeset.typeface">typeface</a> : FontBook.typeface_pair,
    <a href="#fld-typeset.sizept">sizePt</a> : real,
    <a href="#fld-typeset.style">style</a> : math_style
  } -&gt; string -&gt; math_box
  val <a href="#val-tooutlinespt">toOutlinesPt</a> : math_box -&gt; Geom2d.segment list list
end
</pre>

## Types

### <a name="type-math_style"></a>`math_style`

```sml
datatype math_style =
    DisplayStyle
  | TextStyle
  | ScriptStyle
  | ScriptScriptStyle
```

TeX math display style level controlling scaling, limits, and mu-spacing.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-displaystyle"></a>`DisplayStyle` |  | Display equation style (`\displaystyle`). |
| <a name="con-textstyle"></a>`TextStyle` |  | Inline text math style (`\textstyle`). |
| <a name="con-scriptstyle"></a>`ScriptStyle` |  | First-level subscript and superscript style (`\scriptstyle`). |
| <a name="con-scriptscriptstyle"></a>`ScriptScriptStyle` |  | Second-level and deeper script style (`\scriptscriptstyle`). |

### <a name="type-math_font_style"></a>`math_font_style`

```sml
datatype math_font_style =
    MathDefault
  | MathRoman
  | MathBold
  | MathItalic
  | MathSans
  | MathMono
  | MathCal
  | MathBlackboard
```

Mathematical alphabet style selected by font commands such as `\mathbf` or `\mathbb`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mathdefault"></a>`MathDefault` |  | Default TeX math styling: italic variables, upright digits and operators. |
| <a name="con-mathroman"></a>`MathRoman` |  | Upright roman alphabet (`\mathrm`). |
| <a name="con-mathbold"></a>`MathBold` |  | Bold mathematical alphabet (`\mathbf`). |
| <a name="con-mathitalic"></a>`MathItalic` |  | Explicit mathematical italic alphabet (`\mathit`). |
| <a name="con-mathsans"></a>`MathSans` |  | Sans-serif mathematical alphabet (`\mathsf`). |
| <a name="con-mathmono"></a>`MathMono` |  | Monospace typewriter alphabet (`\mathtt`). |
| <a name="con-mathcal"></a>`MathCal` |  | Calligraphic script alphabet (`\mathcal`). |
| <a name="con-mathblackboard"></a>`MathBlackboard` |  | Blackboard bold alphabet (`\mathbb`). |

### <a name="type-math_ast"></a>`math_ast`

```sml
datatype math_ast =
    MOrd of string
  | MOp of {text : string, limits : bool option}
  | MBin of string
  | MRel of string
  | MOpen of string
  | MClose of string
  | MPunct of string
  | MFrac of {num : math_ast, den : math_ast, barThickness : real option}
  | MSqrt of {index : math_ast option, radicand : math_ast}
  | MScript of {base : math_ast, sub : math_ast option, sup : math_ast option}
  | MAccent of {accent : string, wide : bool, body : math_ast}
  | MDelim of {left : string, right : string, body : math_ast}
  | MMatrix of {left : string, right : string, rows : math_ast list list}
  | MText of string
  | MStyled of math_font_style * math_ast
  | MSpace of real
  | MRow of math_ast list
```

Typed abstract syntax tree produced by [`parseLatex`](#val-parselatex) and consumed by [`layoutAst`](#val-layoutast).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mord"></a>`MOrd` | `string` | Ordinary symbol, variable, or numeral atom. |
| <a name="con-mop"></a>`MOp` | `{text : string, limits : bool option}` | Large or named operator with optional `\limits`/`\nolimits` override. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mop.text"></a>`text` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mop.limits"></a>`limits` | `bool option` |  |
| <a name="con-mbin"></a>`MBin` | `string` | Binary operator atom (subject to unary demotion to ordinary). |
| <a name="con-mrel"></a>`MRel` | `string` | Relational or arrow atom. |
| <a name="con-mopen"></a>`MOpen` | `string` | Opening delimiter atom. |
| <a name="con-mclose"></a>`MClose` | `string` | Closing delimiter atom. |
| <a name="con-mpunct"></a>`MPunct` | `string` | Punctuation atom (such as comma or semicolon). |
| <a name="con-mfrac"></a>`MFrac` | `{num : math_ast, den : math_ast, barThickness : real option}` | Stacked fraction or binomial with optional explicit rule thickness. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.num"></a>`num` | `math_ast` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.den"></a>`den` | `math_ast` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mfrac.barthickness"></a>`barThickness` | `real option` |  |
| <a name="con-msqrt"></a>`MSqrt` | `{index : math_ast option, radicand : math_ast}` | Square or nth root radical expression. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msqrt.index"></a>`index` | `math_ast option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-msqrt.radicand"></a>`radicand` | `math_ast` |  |
| <a name="con-mscript"></a>`MScript` | `{base : math_ast, sub : math_ast option, sup : math_ast option}` | Base atom with optional subscript and superscript. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscript.base"></a>`base` | `math_ast` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscript.sub"></a>`sub` | `math_ast option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mscript.sup"></a>`sup` | `math_ast option` |  |
| <a name="con-maccent"></a>`MAccent` | `{accent : string, wide : bool, body : math_ast}` | Diacritical accent, wide hat/tilde, overline, or underline. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maccent.accent"></a>`accent` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maccent.wide"></a>`wide` | `bool` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-maccent.body"></a>`body` | `math_ast` |  |
| <a name="con-mdelim"></a>`MDelim` | `{left : string, right : string, body : math_ast}` | Extensible `\left ... \right` delimited subformula. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mdelim.left"></a>`left` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mdelim.right"></a>`right` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mdelim.body"></a>`body` | `math_ast` |  |
| <a name="con-mmatrix"></a>`MMatrix` | `{left : string, right : string, rows : math_ast list list}` | Matrix, cases, or aligned grid with optional enclosing delimiters. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mmatrix.left"></a>`left` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mmatrix.right"></a>`right` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mmatrix.rows"></a>`rows` | `math_ast list list` |  |
| <a name="con-mtext"></a>`MText` | `string` | Embedded prose run shaped on the paired prose typeface (`\text{...}`). |
| <a name="con-mstyled"></a>`MStyled` | `math_font_style * math_ast` | Subexpression rendered in an explicit mathematical alphabet style. |
| <a name="con-mspace"></a>`MSpace` | `real` | Explicit horizontal math glue in `mu` (`1/18 em`). |
| <a name="con-mrow"></a>`MRow` | `math_ast list` | Horizontal sequence of math atoms. |

### <a name="type-math_prim"></a>`math_prim`

```sml
datatype math_prim =
    MathGlyph of {
      font : OpenType.font,
      glyphId : int,
      codepoint : int option,
      sizePt : real,
      xPt : real,
      yPt : real
    }
  | MathRule of {xPt : real, yPt : real, widthPt : real, heightPt : real}
```

Positioned drawing primitive emitted inside a [`math_box`](#type-math_box) in baseline-relative Y-up points.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mathglyph"></a>`MathGlyph` | `{ font : OpenType.font, glyphId : int, codepoint : int option, sizePt : real, xPt : real, yPt : real }` | Positioned glyph from the resolved math or paired prose font. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathglyph.font"></a>`font` | `OpenType.font` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathglyph.glyphid"></a>`glyphId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathglyph.codepoint"></a>`codepoint` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathglyph.sizept"></a>`sizePt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathglyph.xpt"></a>`xPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathglyph.ypt"></a>`yPt` | `real` |  |
| <a name="con-mathrule"></a>`MathRule` | `{xPt : real, yPt : real, widthPt : real, heightPt : real}` | Filled horizontal or vertical rule such as a fraction bar or radical vinculum. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathrule.xpt"></a>`xPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathrule.ypt"></a>`yPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathrule.widthpt"></a>`widthPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mathrule.heightpt"></a>`heightPt` | `real` |  |

### <a name="type-math_box"></a>`math_box`

```sml
type math_box = {
  widthPt : real,
  ascentPt : real,
  descentPt : real,
  italicCorrPt : real,
  prims : math_prim list
}
```

Measured and laid-out mathematical formula box aligned to baseline `y = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-math_box.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-math_box.ascentpt"></a>`ascentPt` | `real` |  |
| <a name="fld-math_box.descentpt"></a>`descentPt` | `real` |  |
| <a name="fld-math_box.italiccorrpt"></a>`italicCorrPt` | `real` |  |
| <a name="fld-math_box.prims"></a>`prims` | `math_prim list` |  |

### <a name="exn-mathparseerror"></a>`MathParseError`

```sml
exception MathParseError of {offset : int, message : string}
```

Raised by [`parseLatex`](#val-parselatex) and [`typeset`](#val-typeset) on syntax errors or excessive nesting depth (`> 64`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mathparseerror.offset"></a>`offset` | `int` |  |
| <a name="fld-mathparseerror.message"></a>`message` | `string` |  |

## Shared OpenType MATH metrics, stretching, and layout combinators

### <a name="type-box_metrics"></a>`box_metrics`

```sml
type box_metrics = {
  widthPt : real,
  ascentPt : real,
  descentPt : real,
  italicCorrPt : real
}
```

4-field formula box extents in points, relative to baseline `y = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-box_metrics.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-box_metrics.ascentpt"></a>`ascentPt` | `real` |  |
| <a name="fld-box_metrics.descentpt"></a>`descentPt` | `real` |  |
| <a name="fld-box_metrics.italiccorrpt"></a>`italicCorrPt` | `real` |  |

### <a name="val-glyphmetricspt"></a>`glyphMetricsPt`

```sml
val glyphMetricsPt : {
  font : OpenType.font,
  mathTable : OpenTypeMath.math_table option,
  glyphId : int,
  sizePt : real,
  emptyAscDescFallback : bool
} -> {advancePt : real, ascentPt : real, descentPt : real, italicCorrPt : real}
```

`glyphMetricsPt cfg` measures glyph `glyphId` of `font` at `sizePt` points,
including optional [`OpenTypeMath`](../../opentype/str/OpenTypeMath.md) italic correction.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-glyphmetricspt.font"></a>`font` | `OpenType.font` |  |
| <a name="fld-glyphmetricspt.mathtable"></a>`mathTable` | `OpenTypeMath.math_table option` |  |
| <a name="fld-glyphmetricspt.glyphid"></a>`glyphId` | `int` |  |
| <a name="fld-glyphmetricspt.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-glyphmetricspt.emptyascdescfallback"></a>`emptyAscDescFallback` | `bool` |  |

### <a name="val-stretchglyph"></a>`stretchGlyph`

```sml
val stretchGlyph : {
  mathFont : OpenType.font,
  mathTable : OpenTypeMath.math_table,
  codepoint : int,
  glyphId : int,
  sizePt : real,
  isVertical : bool,
  targetPt : real,
  centerOnAxis : bool
} -> math_box
```

`stretchGlyph cfg` selects a discrete size variant or builds a multi-part
`GlyphAssembly` from `mathTable` for `glyphId` (horizontal or vertical) to cover `targetPt`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stretchglyph.mathfont"></a>`mathFont` | `OpenType.font` |  |
| <a name="fld-stretchglyph.mathtable"></a>`mathTable` | `OpenTypeMath.math_table` |  |
| <a name="fld-stretchglyph.codepoint"></a>`codepoint` | `int` |  |
| <a name="fld-stretchglyph.glyphid"></a>`glyphId` | `int` |  |
| <a name="fld-stretchglyph.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-stretchglyph.isvertical"></a>`isVertical` | `bool` |  |
| <a name="fld-stretchglyph.targetpt"></a>`targetPt` | `real` |  |
| <a name="fld-stretchglyph.centeronaxis"></a>`centerOnAxis` | `bool` |  |

### <a name="val-layoutfractiongeom"></a>`layoutFractionGeom`

```sml
val layoutFractionGeom : {
  mathTable : OpenTypeMath.math_table,
  unitsPerEm : int,
  sizePt : real,
  display : bool,
  ruleThicknessPt : real option,
  padXPt : real,
  numAlign : int,
  denAlign : int,
  num : box_metrics,
  den : box_metrics
} -> {
  widthPt : real,
  ascentPt : real,
  descentPt : real,
  numX : real,
  numY : real,
  denX : real,
  denY : real,
  rule : {xPt : real, yPt : real, widthPt : real, heightPt : real} option
}
```

`layoutFractionGeom cfg` computes OpenType [`MATH`](../../basis/sig/MATH.md) / TeX Appendix G numerator, denominator, and bar coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layoutfractiongeom.mathtable"></a>`mathTable` | `OpenTypeMath.math_table` |  |
| <a name="fld-layoutfractiongeom.unitsperem"></a>`unitsPerEm` | `int` |  |
| <a name="fld-layoutfractiongeom.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-layoutfractiongeom.display"></a>`display` | `bool` |  |
| <a name="fld-layoutfractiongeom.rulethicknesspt"></a>`ruleThicknessPt` | `real option` |  |
| <a name="fld-layoutfractiongeom.padxpt"></a>`padXPt` | `real` |  |
| <a name="fld-layoutfractiongeom.numalign"></a>`numAlign` | `int` |  |
| <a name="fld-layoutfractiongeom.denalign"></a>`denAlign` | `int` |  |
| <a name="fld-layoutfractiongeom.num"></a>`num` | `box_metrics` |  |
| <a name="fld-layoutfractiongeom.den"></a>`den` | `box_metrics` |  |

### <a name="val-layoutscriptsgeom"></a>`layoutScriptsGeom`

```sml
val layoutScriptsGeom : {
  mathTable : OpenTypeMath.math_table,
  unitsPerEm : int,
  sizePt : real,
  cramped : bool,
  isPre : bool,
  singleChar : bool,
  baseFirstGid : int option,
  baseLastGid : int option,
  base : box_metrics,
  sub : box_metrics option,
  sup : box_metrics option
} -> {
  widthPt : real,
  ascentPt : real,
  descentPt : real,
  subX : real,
  subY : real,
  supX : real,
  supY : real
}
```

`layoutScriptsGeom cfg` computes Appendix G side-script offsets with [`OpenTypeMath`](../../opentype/str/OpenTypeMath.md) cut-in kerning.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layoutscriptsgeom.mathtable"></a>`mathTable` | `OpenTypeMath.math_table` |  |
| <a name="fld-layoutscriptsgeom.unitsperem"></a>`unitsPerEm` | `int` |  |
| <a name="fld-layoutscriptsgeom.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-layoutscriptsgeom.cramped"></a>`cramped` | `bool` |  |
| <a name="fld-layoutscriptsgeom.ispre"></a>`isPre` | `bool` |  |
| <a name="fld-layoutscriptsgeom.singlechar"></a>`singleChar` | `bool` |  |
| <a name="fld-layoutscriptsgeom.basefirstgid"></a>`baseFirstGid` | `int option` |  |
| <a name="fld-layoutscriptsgeom.baselastgid"></a>`baseLastGid` | `int option` |  |
| <a name="fld-layoutscriptsgeom.base"></a>`base` | `box_metrics` |  |
| <a name="fld-layoutscriptsgeom.sub"></a>`sub` | `box_metrics option` |  |
| <a name="fld-layoutscriptsgeom.sup"></a>`sup` | `box_metrics option` |  |

### <a name="val-layoutlimitsgeom"></a>`layoutLimitsGeom`

```sml
val layoutLimitsGeom : {
  mathTable : OpenTypeMath.math_table,
  unitsPerEm : int,
  sizePt : real,
  isAccent : bool,
  base : box_metrics,
  under : box_metrics option,
  over : box_metrics option
} -> {
  widthPt : real,
  ascentPt : real,
  descentPt : real,
  baseX : real,
  underX : real,
  underY : real,
  overX : real,
  overY : real
}
```

`layoutLimitsGeom cfg` computes stacked upper/lower limit offsets centered above/below `base`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layoutlimitsgeom.mathtable"></a>`mathTable` | `OpenTypeMath.math_table` |  |
| <a name="fld-layoutlimitsgeom.unitsperem"></a>`unitsPerEm` | `int` |  |
| <a name="fld-layoutlimitsgeom.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-layoutlimitsgeom.isaccent"></a>`isAccent` | `bool` |  |
| <a name="fld-layoutlimitsgeom.base"></a>`base` | `box_metrics` |  |
| <a name="fld-layoutlimitsgeom.under"></a>`under` | `box_metrics option` |  |
| <a name="fld-layoutlimitsgeom.over"></a>`over` | `box_metrics option` |  |

### <a name="val-layoutradicalgeom"></a>`layoutRadicalGeom`

```sml
val layoutRadicalGeom : {
  mathTable : OpenTypeMath.math_table,
  unitsPerEm : int,
  sizePt : real,
  display : bool,
  radicand : box_metrics,
  surd : box_metrics,
  degree : box_metrics option,
  ruleOverhangPt : real
} -> {
  widthPt : real,
  ascentPt : real,
  descentPt : real,
  surdX : real,
  surdY : real,
  radX : real,
  degX : real,
  degY : real,
  rule : {xPt : real, yPt : real, widthPt : real, heightPt : real}
}
```

`layoutRadicalGeom cfg` computes OpenType [`MATH`](../../basis/sig/MATH.md) radical surd, degree index, and vinculum coordinates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layoutradicalgeom.mathtable"></a>`mathTable` | `OpenTypeMath.math_table` |  |
| <a name="fld-layoutradicalgeom.unitsperem"></a>`unitsPerEm` | `int` |  |
| <a name="fld-layoutradicalgeom.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-layoutradicalgeom.display"></a>`display` | `bool` |  |
| <a name="fld-layoutradicalgeom.radicand"></a>`radicand` | `box_metrics` |  |
| <a name="fld-layoutradicalgeom.surd"></a>`surd` | `box_metrics` |  |
| <a name="fld-layoutradicalgeom.degree"></a>`degree` | `box_metrics option` |  |
| <a name="fld-layoutradicalgeom.ruleoverhangpt"></a>`ruleOverhangPt` | `real` |  |

## Parsing, layout, and vector outline export

### <a name="val-parselatex"></a>`parseLatex`

```sml
val parseLatex : string -> math_ast
```

`parseLatex src` parses LaTeX math source `src` into a [`math_ast`](#type-math_ast).

Enforces a maximum nesting depth of 64 levels.

**Raises** [`MathParseError`](#exn-mathparseerror) on malformed syntax, unmatched delimiters, or excessive nesting.

**Example** `case parseLatex "\\frac{a}{b}" of MFrac _ => true | _ => false`

### <a name="val-layoutast"></a>`layoutAst`

```sml
val layoutAst : FontBook.t * {
  typeface : FontBook.typeface_pair,
  sizePt : real,
  style : math_style
} -> math_ast -> math_box
```

`layoutAst (book, cfg) ast` typesets `ast` into a positioned [`math_box`](#type-math_box) using OpenType [`MATH`](../../basis/sig/MATH.md) and Knuth Appendix G rules.

Applies the 8-state cramped style lattice, 8x8 mu-spacing with unary `+/-` demotion,
`ssty`/`dtls` substitutions, and paired prose shaping for [`MText`](#con-mtext).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layoutast.typeface"></a>`typeface` | `FontBook.typeface_pair` |  |
| <a name="fld-layoutast.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-layoutast.style"></a>`style` | `math_style` |  |

### <a name="val-typeset"></a>`typeset`

```sml
val typeset : FontBook.t * {
  typeface : FontBook.typeface_pair,
  sizePt : real,
  style : math_style
} -> string -> math_box
```

`typeset (book, cfg) latex` parses and lays out LaTeX formula `latex` into a [`math_box`](#type-math_box).

**Raises** [`MathParseError`](#exn-mathparseerror) if `latex` fails to parse.

**Example** `let val b = FontBook.default () val box = typeset (b, {typeface = FontBook.latinModernPair, sizePt = 12.0, style = DisplayStyle}) "x^2 + 1" in #widthPt box > 0.0 andalso not (List.null (#prims box)) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-typeset.typeface"></a>`typeface` | `FontBook.typeface_pair` |  |
| <a name="fld-typeset.sizept"></a>`sizePt` | `real` |  |
| <a name="fld-typeset.style"></a>`style` | `math_style` |  |

### <a name="val-tooutlinespt"></a>`toOutlinesPt`

```sml
val toOutlinesPt : math_box -> Geom2d.segment list list
```

`toOutlinesPt box` converts all glyphs and rules in `box` into closed 2D vector contours in points.

**Example** `let val b = FontBook.default () val box = typeset (b, {typeface = FontBook.latinModernPair, sizePt = 12.0, style = TextStyle}) "\\frac{1}{2}" in not (List.null (toOutlinesPt box)) end`

---

<sub>Generated by runedoc from lib/font/font\_math\_sig.sml; do not edit.</sub>
