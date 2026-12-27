# signature MESH_DRAW_THEME

[3D Mesh Visualization and Rendering](../README.md) &rsaquo; Graphics &rsaquo; **MESH_DRAW_THEME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/mesh/draw/mesh\_draw\_theme\_sig.sml](../../../../lib/mesh/draw/mesh_draw_theme_sig.sml) |

## Synopsis

```sml
signature MESH_DRAW_THEME
structure MeshDrawTheme :> MESH_DRAW_THEME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshDrawTheme`](../str/MeshDrawTheme.md) |  | [lib/mesh/draw/mesh\_draw\_theme.sml](../../../../lib/mesh/draw/mesh_draw_theme.sml) |

Curated visual themes, lighting rigs, diagnostic edge/normal colors, and
perceptual scalar colormaps for `lib/mesh/draw` inspection sheets and
software PBR rendering.

## Contents

[Types](#types) &middot;
[Curated themes](#curated-themes)

## Interface

<pre>
signature MESH_DRAW_THEME =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.name">name</a> : string,
    <a href="#fld-t.base">base</a> : VizTheme.t,
    <a href="#fld-t.surfacecolor">surfaceColor</a> : Color.t,
    <a href="#fld-t.wirecolor">wireColor</a> : Color.t,
    <a href="#fld-t.wirewidthpt">wireWidthPt</a> : real,
    <a href="#fld-t.boundarycolor">boundaryColor</a> : Color.t,
    <a href="#fld-t.nonmanifoldcolor">nonManifoldColor</a> : Color.t,
    <a href="#fld-t.normalarrowcolor">normalArrowColor</a> : Color.t,
    <a href="#fld-t.bvhboxcolor">bvhBoxColor</a> : Color.t,
    <a href="#fld-t.sectioncolor">sectionColor</a> : Color.t,
    <a href="#fld-t.keylightdir">keyLightDir</a> : Geom3d.vec3,
    <a href="#fld-t.filllightdir">fillLightDir</a> : Geom3d.vec3,
    <a href="#fld-t.ambient">ambient</a> : real,
    <a href="#fld-t.skycolor">skyColor</a> : Color.t,
    <a href="#fld-t.groundcolor">groundColor</a> : Color.t
  }
  val <a href="#val-studio">studio</a> : t
  val <a href="#val-blueprint">blueprint</a> : t
  val <a href="#val-clay">clay</a> : t
  val <a href="#val-cadshaded">cadShaded</a> : t
  val <a href="#val-darkinspect">darkInspect</a> : t
  val <a href="#val-wireframepaper">wireframePaper</a> : t
  val <a href="#val-withbase">withBase</a> : VizTheme.t -&gt; t -&gt; t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  name : string,
  base : VizTheme.t,
  surfaceColor : Color.t,
  wireColor : Color.t,
  wireWidthPt : real,
  boundaryColor : Color.t,
  nonManifoldColor : Color.t,
  normalArrowColor : Color.t,
  bvhBoxColor : Color.t,
  sectionColor : Color.t,
  keyLightDir : Geom3d.vec3,
  fillLightDir : Geom3d.vec3,
  ambient : real,
  skyColor : Color.t,
  groundColor : Color.t
}
```

3D mesh visualization and inspection theme paired with [`VizTheme.t`](../../viz/sig/VIZ_THEME.md#type-t).

![Color swatches for the six curated MeshDrawTheme presets.](../fig/MESH_DRAW_THEME-type-t-themes.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val presets = [
    ("studio", studio),
    ("blueprint", blueprint),
    ("clay", clay),
    ("cadShaded", cadShaded),
    ("darkInspect", darkInspect),
    ("wireframePaper", wireframePaper)
  ]
  val rowH = 26.0
  val w = 360.0
  val h = 16.0 + Real.fromInt (List.length presets) * rowH
  fun drawRow (i, (label, th : t)) =
    let
      val y = 8.0 + Real.fromInt i * rowH
      val bg = Draw.FillAndStroke {
        contours = DrawPath.roundedRect (
          {minX = 8.0, minY = y, maxX = w - 8.0, maxY = y + rowH - 4.0},
          3.0, 3.0),
        rule = Draw.NonZero,
        fill = Draw.Solid (#surface (#base th)),
        style = {widthPt = 0.7, cap = DrawPath.CapButt, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
        stroke = Draw.Solid (#borderColor (#base th))
      }
      val para = FontLayout.layoutParagraph {
        book = book, typeface = #typeface (#base th), sizePt = 9.0,
        maxWidthPt = NONE, lineHeightFactor = 1.15, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } label
      val lbl = Draw.Paragraph {
        origin = Geom2d.pt (16.0, y + 5.0),
        paragraph = para,
        paint = Draw.Solid (#foreground (#base th))
      }
      val cols = [
        #surfaceColor th, #wireColor th, #boundaryColor th,
        #nonManifoldColor th, #normalArrowColor th, #bvhBoxColor th,
        #sectionColor th
      ]
      val sw = List.tabulate (List.length cols, fn k =>
        let val sx = 128.0 + Real.fromInt k * 30.0
        in
          Draw.FillAndStroke {
            contours = DrawPath.rect {minX = sx, minY = y + 4.0, maxX = sx + 22.0, maxY = y + rowH - 8.0},
            rule = Draw.NonZero,
            fill = Draw.Solid (List.nth (cols, k)),
            style = {widthPt = 0.5, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
            stroke = Draw.Solid (#borderColor (#base th))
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
| <a name="fld-t.base"></a>`base` | `VizTheme.t` |  |
| <a name="fld-t.surfacecolor"></a>`surfaceColor` | `Color.t` |  |
| <a name="fld-t.wirecolor"></a>`wireColor` | `Color.t` |  |
| <a name="fld-t.wirewidthpt"></a>`wireWidthPt` | `real` |  |
| <a name="fld-t.boundarycolor"></a>`boundaryColor` | `Color.t` |  |
| <a name="fld-t.nonmanifoldcolor"></a>`nonManifoldColor` | `Color.t` |  |
| <a name="fld-t.normalarrowcolor"></a>`normalArrowColor` | `Color.t` |  |
| <a name="fld-t.bvhboxcolor"></a>`bvhBoxColor` | `Color.t` |  |
| <a name="fld-t.sectioncolor"></a>`sectionColor` | `Color.t` |  |
| <a name="fld-t.keylightdir"></a>`keyLightDir` | `Geom3d.vec3` |  |
| <a name="fld-t.filllightdir"></a>`fillLightDir` | `Geom3d.vec3` |  |
| <a name="fld-t.ambient"></a>`ambient` | `real` |  |
| <a name="fld-t.skycolor"></a>`skyColor` | `Color.t` |  |
| <a name="fld-t.groundcolor"></a>`groundColor` | `Color.t` |  |

## Curated themes

### <a name="val-studio"></a>`studio`

```sml
val studio : t
```

Clean neutral studio lighting over white paper for publication figures.

**Example** `#name studio = "studio" andalso Color.luminance (#background (#base studio)) > 0.9`

### <a name="val-blueprint"></a>`blueprint`

```sml
val blueprint : t
```

Technical CAD blueprint aesthetic with crisp white lines on deep Prussian blue.

**Example** `#name blueprint = "blueprint" andalso Color.luminance (#background (#base blueprint)) < 0.1`

### <a name="val-clay"></a>`clay`

```sml
val clay : t
```

Warm terracotta clay shading emphasizing curvature and silhouette flow.

**Example** `#name clay = "clay" andalso Color.luminance (#background (#base clay)) > 0.9`

### <a name="val-cadshaded"></a>`cadShaded`

```sml
val cadShaded : t
```

Engineering shaded-with-edges CAD theme using cool steel blue and crisp dark wireframes.

**Example** `#name cadShaded = "cadShaded" andalso #wireWidthPt cadShaded > 0.0`

### <a name="val-darkinspect"></a>`darkInspect`

```sml
val darkInspect : t
```

High-contrast dark-background diagnostic inspection theme with bright magenta/cyan highlights.

**Example** `#name darkInspect = "darkInspect" andalso Color.luminance (#background (#base darkInspect)) < 0.1`

### <a name="val-wireframepaper"></a>`wireframePaper`

```sml
val wireframePaper : t
```

Monochrome ink-on-paper vector wireframe theme suited to LaTeX/PDF publication diagrams.

**Example** `#name wireframePaper = "wireframePaper" andalso #ambient wireframePaper > 0.0`

### <a name="val-withbase"></a>`withBase`

```sml
val withBase : VizTheme.t -> t -> t
```

`withBase viz theme` returns `theme` with its underlying [`VizTheme.t`](../../viz/sig/VIZ_THEME.md#type-t) replaced by `viz`.

**Example** `#name (#base (withBase VizTheme.dark studio)) = "dark"`

## See also

[`MESH_DRAW`](../sig/MESH_DRAW.md), `VizTheme`, `Color`

---

<sub>Generated by runedoc from lib/mesh/draw/mesh\_draw\_theme\_sig.sml; do not edit.</sub>
