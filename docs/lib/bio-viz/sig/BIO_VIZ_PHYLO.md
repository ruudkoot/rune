# signature BIO_VIZ_PHYLO

[Bio Visualization](../README.md) &rsaquo; Science and engineering &rsaquo; **BIO_VIZ_PHYLO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/bio/viz/bio\_viz\_phylo\_sig.sml](../../../../lib/bio/viz/bio_viz_phylo_sig.sml) |

## Synopsis

```sml
signature BIO_VIZ_PHYLO
structure BioVizPhylo :> BIO_VIZ_PHYLO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BioVizPhylo`](../str/BioVizPhylo.md) |  | [lib/bio/viz/bio\_viz\_phylo.sml](../../../../lib/bio/viz/bio_viz_phylo.sml) |

Pure-SML phylogenetic tree rendering (rectangular, slanted, and radial /
circular phylograms and cladograms) with branch-length scale bars, bootstrap
support badges, clade highlights, and tip annotation strips over `lib/draw`,
`lib/svg`, and `lib/viz`.

## Contents

[Types](#types) &middot;
[Default Config &amp; Renderers](#default-config--renderers)

## Interface

<pre>
signature BIO_VIZ_PHYLO =
sig
  datatype <a href="#type-layout">layout</a> =
      <a href="#con-rectangular">Rectangular</a>
    | <a href="#con-slanted">Slanted</a>
    | <a href="#con-circular">Circular</a>
    | <a href="#con-fan">Fan</a> of {<a href="#fld-fan.startdeg">startDeg</a> : real, <a href="#fld-fan.sweepdeg">sweepDeg</a> : real}
  type <a href="#type-clade_highlight">clade_highlight</a> = {
    <a href="#fld-clade_highlight.nodeid">nodeId</a> : int,
    <a href="#fld-clade_highlight.label">label</a> : string option,
    <a href="#fld-clade_highlight.fill">fill</a> : Color.t
  }
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.layout">layout</a> : layout,
    <a href="#fld-config.usebranchlengths">useBranchLengths</a> : bool,
    <a href="#fld-config.widthpt">widthPt</a> : real,
    <a href="#fld-config.heightpt">heightPt</a> : real,
    <a href="#fld-config.title">title</a> : string option,
    <a href="#fld-config.showtiplabels">showTipLabels</a> : bool,
    <a href="#fld-config.showsupport">showSupport</a> : bool,
    <a href="#fld-config.minsupporttoshow">minSupportToShow</a> : real,
    <a href="#fld-config.showscalebar">showScaleBar</a> : bool,
    <a href="#fld-config.highlights">highlights</a> : clade_highlight list,
    <a href="#fld-config.collapsednodes">collapsedNodes</a> : (int * string) list,
    <a href="#fld-config.tipcolors">tipColors</a> : (string * Color.t) list,
    <a href="#fld-config.theme">theme</a> : BioVizTheme.theme
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-todraw">toDraw</a> : FontBook.t * config * BioPhylo.tree -&gt; Draw.scene
  val <a href="#val-topanel">toPanel</a> : config * BioPhylo.tree -&gt; VizFigure.panel
  val <a href="#val-tosvg">toSvg</a> : FontBook.t * config * BioPhylo.tree -&gt; Svg.document
end
</pre>

## Types

### <a name="type-layout"></a>`layout`

```sml
datatype layout =
    Rectangular
  | Slanted
  | Circular
  | Fan of {startDeg : real, sweepDeg : real}
```

Tree geometric layout style.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rectangular"></a>`Rectangular` |  | Orthogonal rectangular phylogram / cladogram. |
| <a name="con-slanted"></a>`Slanted` |  | Diagonal / slanted cladogram branches. |
| <a name="con-circular"></a>`Circular` |  | Radial circular tree spanning `[0, 360)` degrees. |
| <a name="con-fan"></a>`Fan` | `{startDeg : real, sweepDeg : real}` | Partial circular fan tree. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fan.startdeg"></a>`startDeg` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fan.sweepdeg"></a>`sweepDeg` | `real` |  |

### <a name="type-clade_highlight"></a>`clade_highlight`

```sml
type clade_highlight = {
  nodeId : int,
  label : string option,
  fill : Color.t
}
```

Colored background highlight spanning all descendants of a clade root node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clade_highlight.nodeid"></a>`nodeId` | `int` |  |
| <a name="fld-clade_highlight.label"></a>`label` | `string option` |  |
| <a name="fld-clade_highlight.fill"></a>`fill` | `Color.t` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  layout : layout,
  useBranchLengths : bool,
  widthPt : real,
  heightPt : real,
  title : string option,
  showTipLabels : bool,
  showSupport : bool,
  minSupportToShow : real,
  showScaleBar : bool,
  highlights : clade_highlight list,
  collapsedNodes : (int * string) list,
  tipColors : (string * Color.t) list,
  theme : BioVizTheme.theme
}
```

Configuration for phylogenetic tree rendering.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.layout"></a>`layout` | `layout` |  |
| <a name="fld-config.usebranchlengths"></a>`useBranchLengths` | `bool` |  |
| <a name="fld-config.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-config.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-config.title"></a>`title` | `string option` |  |
| <a name="fld-config.showtiplabels"></a>`showTipLabels` | `bool` |  |
| <a name="fld-config.showsupport"></a>`showSupport` | `bool` |  |
| <a name="fld-config.minsupporttoshow"></a>`minSupportToShow` | `real` |  |
| <a name="fld-config.showscalebar"></a>`showScaleBar` | `bool` |  |
| <a name="fld-config.highlights"></a>`highlights` | `clade_highlight list` |  |
| <a name="fld-config.collapsednodes"></a>`collapsedNodes` | `(int * string) list` |  |
| <a name="fld-config.tipcolors"></a>`tipColors` | `(string * Color.t) list` |  |
| <a name="fld-config.theme"></a>`theme` | `BioVizTheme.theme` |  |

## Default Config &amp; Renderers

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default rectangular phylogram configuration (`480 x 360 pt`, [`BioVizTheme.publication`](../sig/BIO_VIZ_THEME.md#val-publication)).

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : FontBook.t * config * BioPhylo.tree -> Draw.scene
```

`toDraw (book, cfg, t)` renders phylogenetic tree `t` into a [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) using font book `book`.

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : config * BioPhylo.tree -> VizFigure.panel
```

`toPanel (cfg, t)` lifts phylogenetic tree `t` into a composable [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel).

### <a name="val-tosvg"></a>`toSvg`

```sml
val toSvg : FontBook.t * config * BioPhylo.tree -> Svg.document
```

`toSvg (book, cfg, t)` renders `t` directly into a typed [`Svg.document`](../../svg/sig/SVG.md#type-document).

---

<sub>Generated by runedoc from lib/bio/viz/bio\_viz\_phylo\_sig.sml; do not edit.</sub>
