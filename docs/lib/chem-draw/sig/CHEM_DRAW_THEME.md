# signature CHEM_DRAW_THEME

[Molecular Visualization](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_DRAW_THEME**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/chem/draw/chem\_draw\_theme\_sig.sml](../../../../lib/chem/draw/chem_draw_theme_sig.sml) |

## Synopsis

```sml
signature CHEM_DRAW_THEME
structure ChemDrawTheme :> CHEM_DRAW_THEME
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemDrawTheme`](../str/ChemDrawTheme.md) | Publication color, typography, and bond-geometry themes for 2D/3D chemistry. | [lib/chem/draw/chem\_draw\_theme.sml](../../../../lib/chem/draw/chem_draw_theme.sml) |

Publication color, typography, and bond-geometry themes for 2D skeletal
depiction and 3D molecular visualization.

## Interface

<pre>
signature CHEM_DRAW_THEME =
sig
  type <a href="#type-t">t</a> = {
    <a href="#fld-t.base">base</a> : VizTheme.t,
    <a href="#fld-t.name">name</a> : string,
    <a href="#fld-t.background">background</a> : Color.t,
    <a href="#fld-t.foreground">foreground</a> : Color.t,
    <a href="#fld-t.bondcolor">bondColor</a> : Color.t,
    <a href="#fld-t.fontsizept">fontSizePt</a> : real,
    <a href="#fld-t.bondwidthpt">bondWidthPt</a> : real,
    <a href="#fld-t.doublebondoffsetpt">doubleBondOffsetPt</a> : real,
    <a href="#fld-t.wedgewidthpt">wedgeWidthPt</a> : real,
    <a href="#fld-t.paddingpt">paddingPt</a> : real,
    <a href="#fld-t.colorbyelement">colorByElement</a> : bool,
    <a href="#fld-t.typeface">typeface</a> : FontBook.typeface_pair
  }
  val <a href="#val-acs1996">acs1996</a> : t
  val <a href="#val-rsc">rsc</a> : t
  val <a href="#val-rdkitlight">rdkitLight</a> : t
  val <a href="#val-dark">dark</a> : t
  val <a href="#val-monochrome">monochrome</a> : t
  val <a href="#val-elementcolor">elementColor</a> : t -&gt; int -&gt; Color.t
  val <a href="#val-withbase">withBase</a> : VizTheme.t -&gt; t -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t = {
  base : VizTheme.t,
  name : string,
  background : Color.t,
  foreground : Color.t,
  bondColor : Color.t,
  fontSizePt : real,
  bondWidthPt : real,
  doubleBondOffsetPt : real,
  wedgeWidthPt : real,
  paddingPt : real,
  colorByElement : bool,
  typeface : FontBook.typeface_pair
}
```

Visual theme controlling background, bond/atom ink, typography, bond
metrics, canvas padding, and element-coloring policy.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-t.base"></a>`base` | `VizTheme.t` |  |
| <a name="fld-t.name"></a>`name` | `string` |  |
| <a name="fld-t.background"></a>`background` | `Color.t` |  |
| <a name="fld-t.foreground"></a>`foreground` | `Color.t` |  |
| <a name="fld-t.bondcolor"></a>`bondColor` | `Color.t` |  |
| <a name="fld-t.fontsizept"></a>`fontSizePt` | `real` |  |
| <a name="fld-t.bondwidthpt"></a>`bondWidthPt` | `real` |  |
| <a name="fld-t.doublebondoffsetpt"></a>`doubleBondOffsetPt` | `real` |  |
| <a name="fld-t.wedgewidthpt"></a>`wedgeWidthPt` | `real` |  |
| <a name="fld-t.paddingpt"></a>`paddingPt` | `real` |  |
| <a name="fld-t.colorbyelement"></a>`colorByElement` | `bool` |  |
| <a name="fld-t.typeface"></a>`typeface` | `FontBook.typeface_pair` |  |

### <a name="val-acs1996"></a>`acs1996`

```sml
val acs1996 : t
```

ACS Document 1996 publication style (crisp black-on-white geometry, 10 pt labels, 0.6 pt bonds).

**Example** `#name acs1996 = "acs1996" andalso not (#colorByElement acs1996)`

### <a name="val-rsc"></a>`rsc`

```sml
val rsc : t
```

Royal Society of Chemistry publication style with slightly heavier strokes and element coloring.

**Example** `#name rsc = "rsc" andalso #colorByElement rsc`

### <a name="val-rdkitlight"></a>`rdkitLight`

```sml
val rdkitLight : t
```

RDKit-inspired light theme with high-contrast Jmol/CPK heteroatom colors on white.

**Example** `#name rdkitLight = "rdkitLight" andalso #colorByElement rdkitLight`

### <a name="val-dark"></a>`dark`

```sml
val dark : t
```

High-contrast dark-background theme for dark-mode interfaces and presentations.

**Example** `#name dark = "dark" andalso Color.luminance (#background dark) < 0.1`

### <a name="val-monochrome"></a>`monochrome`

```sml
val monochrome : t
```

Pure monochrome theme rendering all atoms and bonds in `#foreground monochrome`.

**Example** `#name monochrome = "monochrome" andalso not (#colorByElement monochrome)`

### <a name="val-elementcolor"></a>`elementColor`

```sml
val elementColor : t -> int -> Color.t
```

`elementColor theme z` returns the theme-adapted [`Color.t`](../../color/sig/COLOR.md#type-t) for atomic number `z`.

Uses [`ChemElement.cpkColor`](../../chem/sig/CHEM_ELEMENT.md#val-cpkcolor) adapted for background contrast when `#colorByElement theme` is `true`, and `#foreground theme` when `false` or for neutral carbon in 2D light/dark themes.

**Example** `Color.approxEqual 1.0e~6 (elementColor monochrome 8, #foreground monochrome) andalso not (Color.approxEqual 1.0e~3 (elementColor rdkitLight 8, elementColor rdkitLight 7))`

### <a name="val-withbase"></a>`withBase`

```sml
val withBase : VizTheme.t -> t -> t
```

`withBase viz theme` returns `theme` with `#base`, `#background`, `#foreground`, and `#typeface` updated from `viz`.

**Example** `Color.luminance (#background (withBase VizTheme.dark rdkitLight)) < 0.1`

## See also

[`CHEM_DEPICT`](../sig/CHEM_DEPICT.md), [`CHEM_DRAW3D`](../sig/CHEM_DRAW3D.md), `ChemElement`, `Color`, `VizTheme`

---

<sub>Generated by runedoc from lib/chem/draw/chem\_draw\_theme\_sig.sml; do not edit.</sub>
