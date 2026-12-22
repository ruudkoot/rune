# signature VIZ_THEME

[Visualization Primitives](../README.md) &rsaquo; Graphics &rsaquo; **VIZ_THEME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/viz/viz\_theme\_sig.sml](../../../../lib/viz/viz_theme_sig.sml) |

## Synopsis

```sml
signature VIZ_THEME
structure VizTheme :> VIZ_THEME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`VizTheme`](../str/VizTheme.md) |  | [lib/viz/viz\_theme.sml](../../../../lib/viz/viz_theme.sml) |

Shared base visual themes controlling typography, surface/foreground
colors, colorblind-safe categorical palettes, and perceptual colormaps.

## Contents

[Types](#types) &middot;
[Curated themes](#curated-themes)

## Interface

<pre>
signature VIZ_THEME =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.name">name</a> : string,
    <a href="#fld-t.background">background</a> : Color.t,
    <a href="#fld-t.surface">surface</a> : Color.t,
    <a href="#fld-t.foreground">foreground</a> : Color.t,
    <a href="#fld-t.mutedforeground">mutedForeground</a> : Color.t,
    <a href="#fld-t.bordercolor">borderColor</a> : Color.t,
    <a href="#fld-t.typeface">typeface</a> : FontBook.typeface_pair,
    <a href="#fld-t.titlesizept">titleSizePt</a> : real,
    <a href="#fld-t.subtitlesizept">subtitleSizePt</a> : real,
    <a href="#fld-t.labelsizept">labelSizePt</a> : real,
    <a href="#fld-t.smallsizept">smallSizePt</a> : real,
    <a href="#fld-t.palette">palette</a> : Color.t vector,
    <a href="#fld-t.colormap">colormap</a> : (real * Color.t) list,
    <a href="#fld-t.divergingcolormap">divergingColormap</a> : (real * Color.t) list
  }
  val <a href="#val-publication">publication</a> : t
  val <a href="#val-classic">classic</a> : t
  val <a href="#val-minimal">minimal</a> : t
  val <a href="#val-ggplotgray">ggplotGray</a> : t
  val <a href="#val-dark">dark</a> : t
  val <a href="#val-tufte">tufte</a> : t
  val <a href="#val-tikz">tikz</a> : t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  name : string,
  background : Color.t,
  surface : Color.t,
  foreground : Color.t,
  mutedForeground : Color.t,
  borderColor : Color.t,
  typeface : FontBook.typeface_pair,
  titleSizePt : real,
  subtitleSizePt : real,
  labelSizePt : real,
  smallSizePt : real,
  palette : Color.t vector,
  colormap : (real * Color.t) list,
  divergingColormap : (real * Color.t) list
}
```

Shared base visual theme record specifying colors, typography, and palettes.

![Color swatches and sample typography across all seven curated VizTheme presets.](../fig/VIZ_THEME-type-t.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val presets = [publication, classic, minimal, ggplotGray, dark, tufte, tikz]
  val rowH = 30.0
  val w = 380.0
  val h = 16.0 + Real.fromInt (List.length presets) * rowH
  fun drawRow (i, th : t) =
    let
      val y = 8.0 + Real.fromInt i * rowH
      val bg = Draw.FillAndStroke {
        contours = DrawPath.roundedRect ({minX = 8.0, minY = y, maxX = w - 8.0, maxY = y + rowH - 4.0}, 3.0, 3.0),
        rule = Draw.NonZero,
        fill = Draw.Solid (#surface th),
        style = {widthPt = 0.7, cap = DrawPath.CapButt, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
        stroke = Draw.Solid (#borderColor th)
      }
      val para = FontLayout.layoutParagraph {
        book = book, typeface = #typeface th, sizePt = 9.5,
        maxWidthPt = NONE, lineHeightFactor = 1.15, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } (#name th)
      val lbl = Draw.Paragraph {
        origin = Geom2d.pt (16.0, y + 6.0),
        paragraph = para,
        paint = Draw.Solid (#foreground th)
      }
      val nSw = Int.min (8, Vector.length (#palette th))
      val sw = List.tabulate (nSw, fn k =>
        let val sx = 120.0 + Real.fromInt k * 28.0
        in
          Draw.Fill {
            contours = DrawPath.rect {minX = sx, minY = y + 5.0, maxX = sx + 22.0, maxY = y + rowH - 9.0},
            rule = Draw.NonZero,
            paint = Draw.Solid (Vector.sub (#palette th, k))
          }
        end)
    in
      Draw.Group (bg :: lbl :: sw)
    end
in
  {
    widthPt = w,
    heightPt = h,
    background = SOME Color.white,
    root = Draw.Group (List.tabulate (List.length presets, fn i => drawRow (i, List.nth (presets, i))))
  }
end
```

</details>

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.name"></a>`name` | `string` |  |
| <a name="fld-t.background"></a>`background` | `Color.t` |  |
| <a name="fld-t.surface"></a>`surface` | `Color.t` |  |
| <a name="fld-t.foreground"></a>`foreground` | `Color.t` |  |
| <a name="fld-t.mutedforeground"></a>`mutedForeground` | `Color.t` |  |
| <a name="fld-t.bordercolor"></a>`borderColor` | `Color.t` |  |
| <a name="fld-t.typeface"></a>`typeface` | `FontBook.typeface_pair` |  |
| <a name="fld-t.titlesizept"></a>`titleSizePt` | `real` |  |
| <a name="fld-t.subtitlesizept"></a>`subtitleSizePt` | `real` |  |
| <a name="fld-t.labelsizept"></a>`labelSizePt` | `real` |  |
| <a name="fld-t.smallsizept"></a>`smallSizePt` | `real` |  |
| <a name="fld-t.palette"></a>`palette` | `Color.t vector` |  |
| <a name="fld-t.colormap"></a>`colormap` | `(real * Color.t) list` |  |
| <a name="fld-t.divergingcolormap"></a>`divergingColormap` | `(real * Color.t) list` |  |

## Curated themes

### <a name="val-publication"></a>`publication`

```sml
val publication : t
```

Clean journal-ready theme using [`FontBook.latinModernPair`](../../font/sig/FONT_BOOK.md#val-latinmodernpair), Okabe-Ito palette, and Viridis colormap.

**Example** `#name publication = "publication" andalso Color.contrastRatio (#surface publication, #foreground publication) >= 7.0`

### <a name="val-classic"></a>`classic`

```sml
val classic : t
```

Traditional high-contrast black-on-white theme with Okabe-Ito palette and Viridis colormap.

**Example** `#name classic = "classic" andalso Color.contrastRatio (#surface classic, #foreground classic) >= 7.0`

### <a name="val-minimal"></a>`minimal`

```sml
val minimal : t
```

Low-clutter light theme with subtle borders, Tableau-10 palette, and Cividis colormap.

**Example** `#name minimal = "minimal" andalso Vector.length (#palette minimal) = 10`

### <a name="val-ggplotgray"></a>`ggplotGray`

```sml
val ggplotGray : t
```

Grammar-of-Graphics gray panel surface theme with Okabe-Ito palette and Viridis colormap.

**Example** `#name ggplotGray = "ggplotGray" andalso Color.luminance (#surface ggplotGray) < Color.luminance (#background ggplotGray)`

### <a name="val-dark"></a>`dark`

```sml
val dark : t
```

High-contrast dark-background theme with bright colorblind-safe palette and Plasma colormap.

**Example** `#name dark = "dark" andalso Color.luminance (#background dark) < 0.1`

### <a name="val-tufte"></a>`tufte`

```sml
val tufte : t
```

Edward Tufte high data-ink ratio theme with crisp dark ink and Magma colormap.

**Example** `#name tufte = "tufte" andalso Color.contrastRatio (#surface tufte, #foreground tufte) >= 7.0`

### <a name="val-tikz"></a>`tikz`

```sml
val tikz : t
```

LaTeX/PGF-inspired crisp monochrome-framed theme using [`FontBook.latinModernPair`](../../font/sig/FONT_BOOK.md#val-latinmodernpair) and Viridis colormap.

**Example** `#name tikz = "tikz" andalso #mathFamily (#typeface tikz) = "Latin Modern Math"`

---

<sub>Generated by runedoc from lib/viz/viz\_theme\_sig.sml; do not edit.</sub>
