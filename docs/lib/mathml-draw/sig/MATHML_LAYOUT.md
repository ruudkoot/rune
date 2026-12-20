# signature MATHML_LAYOUT

[MathML Layout and Rendering](../README.md) &rsaquo; XML and Web &rsaquo; **MATHML_LAYOUT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/mathml/draw/mathml\_layout\_sig.sml](../../../../lib/mathml/draw/mathml_layout_sig.sml) |

## Synopsis

```sml
signature MATHML_LAYOUT
structure MathmlLayout :> MATHML_LAYOUT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MathmlLayout`](../str/MathmlLayout.md) | MathmlLayout: W3C MathML Core + MathML 3.0 OpenType MATH layout engine (docs/plans/lib/mathml.md, M9). | [lib/mathml/draw/mathml\_layout.sml](../../../../lib/mathml/draw/mathml_layout.sml) |

W3C MathML Core and MathML 3.0 OpenType [`MATH`](../../basis/sig/MATH.md) layout engine built over
[`OpenTypeMath`](../../opentype/str/OpenTypeMath.md), [`FontBook`](../../font/str/FontBook.md), [`MathmlCss.mathmlRegistry`](../../mathml/sig/MATHML_CSS.md#val-mathmlregistry), and
[`MathmlOpDict`](../../mathml/str/MathmlOpDict.md).

## Interface

<pre>
signature MATHML_LAYOUT =
sig
  type <a href="#type-layout_config">layout_config</a> = {
    <a href="#fld-layout_config.typeface">typeface</a> : FontBook.typeface_pair,
    <a href="#fld-layout_config.fontsizept">fontSizePt</a> : real,
    <a href="#fld-layout_config.maxwidthpt">maxWidthPt</a> : real option,
    <a href="#fld-layout_config.csssheets">cssSheets</a> : CssSheet.t list,
    <a href="#fld-layout_config.defaultcolor">defaultColor</a> : Color.t,
    <a href="#fld-layout_config.limits">limits</a> : MathmlLimits.limits
  }
  datatype <a href="#type-prim">prim</a> =
      <a href="#con-lglyph">LGlyph</a> of {
        <a href="#fld-lglyph.font">font</a> : OpenType.font,
        <a href="#fld-lglyph.glyphid">glyphId</a> : int,
        <a href="#fld-lglyph.codepoint">codepoint</a> : int option,
        <a href="#fld-lglyph.sizept">sizePt</a> : real,
        <a href="#fld-lglyph.xpt">xPt</a> : real,
        <a href="#fld-lglyph.ypt">yPt</a> : real,
        <a href="#fld-lglyph.color">color</a> : Color.t
      }
    | <a href="#con-lrule">LRule</a> of {
        <a href="#fld-lrule.xpt">xPt</a> : real,
        <a href="#fld-lrule.ypt">yPt</a> : real,
        <a href="#fld-lrule.widthpt">widthPt</a> : real,
        <a href="#fld-lrule.heightpt">heightPt</a> : real,
        <a href="#fld-lrule.color">color</a> : Color.t
      }
    | <a href="#con-lpath">LPath</a> of {
        <a href="#fld-lpath.contours">contours</a> : Geom2d.segment list list,
        <a href="#fld-lpath.stroke">stroke</a> : DrawPath.stroke_style option,
        <a href="#fld-lpath.strokecolor">strokeColor</a> : Color.t option,
        <a href="#fld-lpath.fillcolor">fillColor</a> : Color.t option
      }
    | <a href="#con-lbackground">LBackground</a> of {
        <a href="#fld-lbackground.xpt">xPt</a> : real,
        <a href="#fld-lbackground.ypt">yPt</a> : real,
        <a href="#fld-lbackground.widthpt">widthPt</a> : real,
        <a href="#fld-lbackground.heightpt">heightPt</a> : real,
        <a href="#fld-lbackground.color">color</a> : Color.t
      }
    | <a href="#con-ltag">LTag</a> of {
        <a href="#fld-ltag.nodeid">nodeId</a> : int,
        <a href="#fld-ltag.role">role</a> : string,
        <a href="#fld-ltag.xpt">xPt</a> : real,
        <a href="#fld-ltag.ypt">yPt</a> : real,
        <a href="#fld-ltag.widthpt">widthPt</a> : real,
        <a href="#fld-ltag.heightpt">heightPt</a> : real,
        <a href="#fld-ltag.children">children</a> : prim list
      }
  type <a href="#type-layout_box">layout_box</a> = {
    <a href="#fld-layout_box.widthpt">widthPt</a> : real,
    <a href="#fld-layout_box.ascentpt">ascentPt</a> : real,
    <a href="#fld-layout_box.descentpt">descentPt</a> : real,
    <a href="#fld-layout_box.italiccorrpt">italicCorrPt</a> : real,
    <a href="#fld-layout_box.prims">prims</a> : prim list
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : layout_config
  val <a href="#val-layout">layout</a> : FontBook.t * layout_config -&gt; MathmlTypes.document -&gt; layout_box
  val <a href="#val-layoutnode">layoutNode</a> : FontBook.t * layout_config * MathmlTypes.display_mode -&gt; MathmlTypes.node -&gt; layout_box
end
</pre>

### <a name="type-layout_config"></a>`layout_config`

```sml
type layout_config = {
  typeface : FontBook.typeface_pair,
  fontSizePt : real,
  maxWidthPt : real option,
  cssSheets : CssSheet.t list,
  defaultColor : Color.t,
  limits : MathmlLimits.limits
}
```

Configuration for laying out a MathML document.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layout_config.typeface"></a>`typeface` | `FontBook.typeface_pair` |  |
| <a name="fld-layout_config.fontsizept"></a>`fontSizePt` | `real` |  |
| <a name="fld-layout_config.maxwidthpt"></a>`maxWidthPt` | `real option` |  |
| <a name="fld-layout_config.csssheets"></a>`cssSheets` | `CssSheet.t list` |  |
| <a name="fld-layout_config.defaultcolor"></a>`defaultColor` | `Color.t` |  |
| <a name="fld-layout_config.limits"></a>`limits` | `MathmlLimits.limits` |  |

### <a name="type-prim"></a>`prim`

```sml
datatype prim =
    LGlyph of {
      font : OpenType.font,
      glyphId : int,
      codepoint : int option,
      sizePt : real,
      xPt : real,
      yPt : real,
      color : Color.t
    }
  | LRule of {
      xPt : real,
      yPt : real,
      widthPt : real,
      heightPt : real,
      color : Color.t
    }
  | LPath of {
      contours : Geom2d.segment list list,
      stroke : DrawPath.stroke_style option,
      strokeColor : Color.t option,
      fillColor : Color.t option
    }
  | LBackground of {
      xPt : real,
      yPt : real,
      widthPt : real,
      heightPt : real,
      color : Color.t
    }
  | LTag of {
      nodeId : int,
      role : string,
      xPt : real,
      yPt : real,
      widthPt : real,
      heightPt : real,
      children : prim list
    }
```

Positioned drawing primitive inside a [`layout_box`](#type-layout_box) in baseline-relative Y-up points.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lglyph"></a>`LGlyph` | `{ font : OpenType.font, glyphId : int, codepoint : int option, sizePt : real, xPt : real, yPt : real, color : Color.t }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lglyph.font"></a>`font` | `OpenType.font` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lglyph.glyphid"></a>`glyphId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lglyph.codepoint"></a>`codepoint` | `int option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lglyph.sizept"></a>`sizePt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lglyph.xpt"></a>`xPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lglyph.ypt"></a>`yPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lglyph.color"></a>`color` | `Color.t` |  |
| <a name="con-lrule"></a>`LRule` | `{ xPt : real, yPt : real, widthPt : real, heightPt : real, color : Color.t }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lrule.xpt"></a>`xPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lrule.ypt"></a>`yPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lrule.widthpt"></a>`widthPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lrule.heightpt"></a>`heightPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lrule.color"></a>`color` | `Color.t` |  |
| <a name="con-lpath"></a>`LPath` | `{ contours : Geom2d.segment list list, stroke : DrawPath.stroke_style option, strokeColor : Color.t option, fillColor : Color.t option }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lpath.contours"></a>`contours` | `Geom2d.segment list list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lpath.stroke"></a>`stroke` | `DrawPath.stroke_style option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lpath.strokecolor"></a>`strokeColor` | `Color.t option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lpath.fillcolor"></a>`fillColor` | `Color.t option` |  |
| <a name="con-lbackground"></a>`LBackground` | `{ xPt : real, yPt : real, widthPt : real, heightPt : real, color : Color.t }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lbackground.xpt"></a>`xPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lbackground.ypt"></a>`yPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lbackground.widthpt"></a>`widthPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lbackground.heightpt"></a>`heightPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-lbackground.color"></a>`color` | `Color.t` |  |
| <a name="con-ltag"></a>`LTag` | `{ nodeId : int, role : string, xPt : real, yPt : real, widthPt : real, heightPt : real, children : prim list }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ltag.nodeid"></a>`nodeId` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ltag.role"></a>`role` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ltag.xpt"></a>`xPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ltag.ypt"></a>`yPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ltag.widthpt"></a>`widthPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ltag.heightpt"></a>`heightPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ltag.children"></a>`children` | `prim list` |  |

### <a name="type-layout_box"></a>`layout_box`

```sml
type layout_box = {
  widthPt : real,
  ascentPt : real,
  descentPt : real,
  italicCorrPt : real,
  prims : prim list
}
```

Measured MathML formula box aligned to baseline `y = 0` (Y-up points).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-layout_box.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-layout_box.ascentpt"></a>`ascentPt` | `real` |  |
| <a name="fld-layout_box.descentpt"></a>`descentPt` | `real` |  |
| <a name="fld-layout_box.italiccorrpt"></a>`italicCorrPt` | `real` |  |
| <a name="fld-layout_box.prims"></a>`prims` | `prim list` |  |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : layout_config
```

Default layout configuration ([`FontBook.latinModernPair`](../../font/sig/FONT_BOOK.md#val-latinmodernpair), `12.0` pt, [`Color.black`](../../color/sig/COLOR.md#val-black), [`MathmlLimits.defaults`](../../mathml/sig/MATHML_LIMITS.md#val-defaults)).

### <a name="val-layout"></a>`layout`

```sml
val layout : FontBook.t * layout_config -> MathmlTypes.document -> layout_box
```

`layout (book, cfg) doc` measures and positions every Presentation, Content (via `ctop`), and elementary math element in `doc`.

### <a name="val-layoutnode"></a>`layoutNode`

```sml
val layoutNode : FontBook.t * layout_config * MathmlTypes.display_mode -> MathmlTypes.node -> layout_box
```

`layoutNode (book, cfg, display) node` lays out a single MathML node.

## See also

[`MATHML_DRAW`](../sig/MATHML_DRAW.md), `MATHML_TYPES`, `OPENTYPE_MATH`, `FONT_BOOK`

---

<sub>Generated by runedoc from lib/mathml/draw/mathml\_layout\_sig.sml; do not edit.</sub>
