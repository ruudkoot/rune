# signature PLOT_THEME

[Mathematical and statistical plotting](../README.md) &rsaquo; Graphics &rsaquo; **PLOT_THEME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/plot/plot\_theme\_sig.sml](../../../../lib/plot/plot_theme_sig.sml) |

## Synopsis

```sml
signature PLOT_THEME
structure PlotTheme :> PLOT_THEME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PlotTheme`](../str/PlotTheme.md) |  | [lib/plot/plot\_theme.sml](../../../../lib/plot/plot_theme.sml) |

Publication and scientific plot visual themes controlling typography,
colorblind-safe series cycles, spines, gridlines, and layout margins.

## Contents

[Types](#types) &middot;
[Curated scientific themes](#curated-scientific-themes)

## Interface

<pre>
signature PLOT_THEME =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.name">name</a> : string,
    <a href="#fld-t.widthpt">widthPt</a> : real,
    <a href="#fld-t.heightpt">heightPt</a> : real,
    <a href="#fld-t.background">background</a> : Color.t,
    <a href="#fld-t.panelbackground">panelBackground</a> : Color.t,
    <a href="#fld-t.foreground">foreground</a> : Color.t,
    <a href="#fld-t.gridcolor">gridColor</a> : Color.t,
    <a href="#fld-t.minorgridcolor">minorGridColor</a> : Color.t option,
    <a href="#fld-t.showmajorgrid">showMajorGrid</a> : bool,
    <a href="#fld-t.showminorgrid">showMinorGrid</a> : bool,
    <a href="#fld-t.showtoprightspines">showTopRightSpines</a> : bool,
    <a href="#fld-t.typeface">typeface</a> : FontBook.typeface_pair,
    <a href="#fld-t.titlesizept">titleSizePt</a> : real,
    <a href="#fld-t.axislabelsizept">axisLabelSizePt</a> : real,
    <a href="#fld-t.ticklabelsizept">tickLabelSizePt</a> : real,
    <a href="#fld-t.legendsizept">legendSizePt</a> : real,
    <a href="#fld-t.linewidthpt">lineWidthPt</a> : real,
    <a href="#fld-t.palette">palette</a> : Color.t vector,
    <a href="#fld-t.colormap">colormap</a> : (real * Color.t) list
  }
  val <a href="#val-publication">publication</a> : t
  val <a href="#val-classic">classic</a> : t
  val <a href="#val-minimal">minimal</a> : t
  val <a href="#val-ggplotgray">ggplotGray</a> : t
  val <a href="#val-dark">dark</a> : t
  val <a href="#val-tufte">tufte</a> : t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t = {
  name : string,
  widthPt : real,
  heightPt : real,
  background : Color.t,
  panelBackground : Color.t,
  foreground : Color.t,
  gridColor : Color.t,
  minorGridColor : Color.t option,
  showMajorGrid : bool,
  showMinorGrid : bool,
  showTopRightSpines : bool,
  typeface : FontBook.typeface_pair,
  titleSizePt : real,
  axisLabelSizePt : real,
  tickLabelSizePt : real,
  legendSizePt : real,
  lineWidthPt : real,
  palette : Color.t vector,
  colormap : (real * Color.t) list
}
```

Visual theme record specifying dimensions, colors, gridlines, spines, typography, and palettes.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.name"></a>`name` | `string` |  |
| <a name="fld-t.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-t.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-t.background"></a>`background` | `Color.t` |  |
| <a name="fld-t.panelbackground"></a>`panelBackground` | `Color.t` |  |
| <a name="fld-t.foreground"></a>`foreground` | `Color.t` |  |
| <a name="fld-t.gridcolor"></a>`gridColor` | `Color.t` |  |
| <a name="fld-t.minorgridcolor"></a>`minorGridColor` | `Color.t option` |  |
| <a name="fld-t.showmajorgrid"></a>`showMajorGrid` | `bool` |  |
| <a name="fld-t.showminorgrid"></a>`showMinorGrid` | `bool` |  |
| <a name="fld-t.showtoprightspines"></a>`showTopRightSpines` | `bool` |  |
| <a name="fld-t.typeface"></a>`typeface` | `FontBook.typeface_pair` |  |
| <a name="fld-t.titlesizept"></a>`titleSizePt` | `real` |  |
| <a name="fld-t.axislabelsizept"></a>`axisLabelSizePt` | `real` |  |
| <a name="fld-t.ticklabelsizept"></a>`tickLabelSizePt` | `real` |  |
| <a name="fld-t.legendsizept"></a>`legendSizePt` | `real` |  |
| <a name="fld-t.linewidthpt"></a>`lineWidthPt` | `real` |  |
| <a name="fld-t.palette"></a>`palette` | `Color.t vector` |  |
| <a name="fld-t.colormap"></a>`colormap` | `(real * Color.t) list` |  |

## Curated scientific themes

### <a name="val-publication"></a>`publication`

```sml
val publication : t
```

Clean journal-ready theme using [`FontBook.latinModernPair`](../../font/sig/FONT_BOOK.md#val-latinmodernpair), Okabe-Ito series colors, and Viridis colormap.

**Example** `#name publication = "publication" andalso not (#showTopRightSpines publication)`

### <a name="val-classic"></a>`classic`

```sml
val classic : t
```

Traditional four-spine scientific plot theme with major and minor gridlines.

**Example** `#name classic = "classic" andalso #showTopRightSpines classic`

### <a name="val-minimal"></a>`minimal`

```sml
val minimal : t
```

Low-clutter light theme with subtle gridlines, Tableau-10 palette, and Cividis colormap.

**Example** `#name minimal = "minimal" andalso #showMajorGrid minimal`

### <a name="val-ggplotgray"></a>`ggplotGray`

```sml
val ggplotGray : t
```

Grammar-of-Graphics gray panel theme with crisp white major and minor gridlines.

**Example** `#name ggplotGray = "ggplotGray" andalso #showMinorGrid ggplotGray`

### <a name="val-dark"></a>`dark`

```sml
val dark : t
```

High-contrast dark-background scientific theme with bright colorblind-safe series palette and Plasma colormap.

**Example** `#name dark = "dark" andalso Color.luminance (#background dark) < 0.1`

### <a name="val-tufte"></a>`tufte`

```sml
val tufte : t
```

Edward Tufte high data-ink ratio theme without background grids or top/right spines.

**Example** `#name tufte = "tufte" andalso not (#showMajorGrid tufte)`

---

<sub>Generated by runedoc from lib/plot/plot\_theme\_sig.sml; do not edit.</sub>
