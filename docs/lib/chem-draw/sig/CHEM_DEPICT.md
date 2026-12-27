# signature CHEM_DEPICT

[Molecular Visualization](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_DEPICT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
| Tests | not listed |
| Source | [lib/chem/draw/chem\_depict\_sig.sml](../../../../lib/chem/draw/chem_depict_sig.sml) |

## Synopsis

```sml
signature CHEM_DEPICT
structure ChemDepict :> CHEM_DEPICT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemDepict`](../str/ChemDepict.md) | Publication-grade 2D skeletal chemical depiction over Draw, SvgDraw, and VizFigure. | [lib/chem/draw/chem\_depict.sml](../../../../lib/chem/draw/chem_depict.sml) |

Publication-grade 2D skeletal chemical depiction ([`Draw.scene`](../../draw/sig/DRAW.md#type-scene), [`Svg.document`](../../svg/sig/SVG.md#type-document),
and [`Image.t`](../../image/sig/IMAGE.md#type-t) rasterization) with stereo wedges, inner-ring double bonds,
aromatic rendering, highlights, reaction schemes, and [`VizFigure`](../../viz/str/VizFigure.md) grids.

## Interface

<pre>
signature CHEM_DEPICT =
sig
  type <a href="#type-highlight">highlight</a> = {
    <a href="#fld-highlight.atoms">atoms</a> : (int * Color.t) list,
    <a href="#fld-highlight.bonds">bonds</a> : (int * Color.t) list,
    <a href="#fld-highlight.haloradiuspt">haloRadiusPt</a> : real
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.widthpt">widthPt</a> : real,
    <a href="#fld-options.heightpt">heightPt</a> : real,
    <a href="#fld-options.theme">theme</a> : ChemDrawTheme.t,
    <a href="#fld-options.kekule">kekule</a> : bool,
    <a href="#fld-options.showexplicith">showExplicitH</a> : bool,
    <a href="#fld-options.showatomindices">showAtomIndices</a> : bool,
    <a href="#fld-options.atomlabels">atomLabels</a> : (int * string) list,
    <a href="#fld-options.highlight">highlight</a> : highlight option
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-moltodraw">molToDraw</a> : FontBook.t * options -&gt; ChemMol.t -&gt; Draw.scene
  val <a href="#val-moltosvg">molToSvg</a> : FontBook.t * options -&gt; ChemMol.t -&gt; Svg.document
  val <a href="#val-moltoimage">molToImage</a> : FontBook.t * options * {<a href="#fld-moltoimage.dpi">dpi</a> : real} -&gt; ChemMol.t -&gt; Image.t
  val <a href="#val-reactiontodraw">reactionToDraw</a> : FontBook.t * options -&gt; ChemReaction.reaction -&gt; Draw.scene
  val <a href="#val-gridtodraw">gridToDraw</a> : FontBook.t * {
    <a href="#fld-gridtodraw.cols">cols</a> : int,
    <a href="#fld-gridtodraw.cellwidthpt">cellWidthPt</a> : real,
    <a href="#fld-gridtodraw.cellheightpt">cellHeightPt</a> : real,
    <a href="#fld-gridtodraw.gappt">gapPt</a> : real,
    <a href="#fld-gridtodraw.theme">theme</a> : ChemDrawTheme.t
  } -&gt; (string * ChemMol.t) list -&gt; Draw.scene
  val <a href="#val-topanel">toPanel</a> : options -&gt; ChemMol.t -&gt; VizFigure.panel
end
</pre>

### <a name="type-highlight"></a>`highlight`

```sml
type highlight = {
  atoms : (int * Color.t) list,
  bonds : (int * Color.t) list,
  haloRadiusPt : real
}
```

Substructure highlight specification with per-atom/per-bond colors and circular halo radius.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-highlight.atoms"></a>`atoms` | `(int * Color.t) list` |  |
| <a name="fld-highlight.bonds"></a>`bonds` | `(int * Color.t) list` |  |
| <a name="fld-highlight.haloradiuspt"></a>`haloRadiusPt` | `real` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  widthPt : real,
  heightPt : real,
  theme : ChemDrawTheme.t,
  kekule : bool,
  showExplicitH : bool,
  showAtomIndices : bool,
  atomLabels : (int * string) list,
  highlight : highlight option
}
```

Rendering options controlling canvas size, visual theme, Kekule/H display,
atom indices, custom atom labels, and substructure highlights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-options.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-options.theme"></a>`theme` | `ChemDrawTheme.t` |  |
| <a name="fld-options.kekule"></a>`kekule` | `bool` |  |
| <a name="fld-options.showexplicith"></a>`showExplicitH` | `bool` |  |
| <a name="fld-options.showatomindices"></a>`showAtomIndices` | `bool` |  |
| <a name="fld-options.atomlabels"></a>`atomLabels` | `(int * string) list` |  |
| <a name="fld-options.highlight"></a>`highlight` | `highlight option` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default depiction options (`320 x 240` pt, [`ChemDrawTheme.rdkitLight`](../sig/CHEM_DRAW_THEME.md#val-rdkitlight), aromatic bonds, implicit H).

**Example** `Real.== (#widthPt defaultOptions, 320.0) andalso Real.== (#heightPt defaultOptions, 240.0) andalso not (#kekule defaultOptions)`

### <a name="val-moltodraw"></a>`molToDraw`

```sml
val molToDraw : FontBook.t * options -> ChemMol.t -> Draw.scene
```

`molToDraw (book, opts) mol` depicts `mol` as a 2D vector [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

Auto-computes 2D coordinates and stereo wedges via [`ChemCoord2d.add2dConformer`](../../chem/sig/CHEM_COORD2D.md#val-add2dconformer) if `mol` has no 2D conformer, and masks bond endpoints behind labeled heteroatoms and terminal methyls.

**Example** `let val sc = molToDraw (FontBook.default (), defaultOptions) ChemMol.empty in Real.== (#widthPt sc, 320.0) andalso Real.== (#heightPt sc, 240.0) end`

### <a name="val-moltosvg"></a>`molToSvg`

```sml
val molToSvg : FontBook.t * options -> ChemMol.t -> Svg.document
```

`molToSvg (book, opts) mol` depicts `mol` and exports it as an [`Svg.document`](../../svg/sig/SVG.md#type-document) via [`SvgDraw.fromDraw`](../../svg-draw/sig/SVG_DRAW.md#val-fromdraw).

**Example** `let val doc = molToSvg (FontBook.default (), defaultOptions) ChemMol.empty in Option.isSome (#viewBox (#root doc)) end`

### <a name="val-moltoimage"></a>`molToImage`

```sml
val molToImage : FontBook.t * options * {dpi : real} -> ChemMol.t -> Image.t
```

`molToImage (book, opts, {dpi}) mol` depicts `mol` and rasterizes it into an [`Image.t`](../../image/sig/IMAGE.md#type-t) via [`DrawRaster.rasterize`](../../draw/sig/DRAW_RASTER.md#val-rasterize).

**Raises** [`DrawRaster.RasterLimitError`](../../draw/sig/DRAW_RASTER.md#exn-rasterlimiterror) if `dpi` or canvas dimensions exceed [`DrawRaster.defaultLimits`](../../draw/sig/DRAW_RASTER.md#val-defaultlimits).

**Example** `let val img = molToImage (FontBook.default (), {widthPt = 64.0, heightPt = 48.0, theme = ChemDrawTheme.acs1996, kekule = false, showExplicitH = false, showAtomIndices = false, atomLabels = [], highlight = NONE}, {dpi = 72.0}) ChemMol.empty in Image.width img = 64 andalso Image.height img = 48 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-moltoimage.dpi"></a>`dpi` | `real` |  |

### <a name="val-reactiontodraw"></a>`reactionToDraw`

```sml
val reactionToDraw : FontBook.t * options -> ChemReaction.reaction -> Draw.scene
```

`reactionToDraw (book, opts) rxn` renders reaction `rxn` as reactants `+` reactants `->` (agents above arrow) products `+` products.

**Example** `let val sc = reactionToDraw (FontBook.default (), defaultOptions) (ChemReaction.fromParts {reactants = [], agents = [], products = [], props = [], title = ""}) in Real.== (#widthPt sc, 320.0) end`

### <a name="val-gridtodraw"></a>`gridToDraw`

```sml
val gridToDraw : FontBook.t * {
  cols : int,
  cellWidthPt : real,
  cellHeightPt : real,
  gapPt : real,
  theme : ChemDrawTheme.t
} -> (string * ChemMol.t) list -> Draw.scene
```

`gridToDraw (book, cfg) items` lays out labeled molecules into a multi-column [`VizFigure.grid`](../../viz/sig/VIZ_FIGURE.md#val-grid) scene.

**Example** `let val sc = gridToDraw (FontBook.default (), {cols = 2, cellWidthPt = 120.0, cellHeightPt = 90.0, gapPt = 8.0, theme = ChemDrawTheme.rdkitLight}) [("empty", ChemMol.empty)] in #widthPt sc >= 120.0 andalso #heightPt sc >= 90.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gridtodraw.cols"></a>`cols` | `int` |  |
| <a name="fld-gridtodraw.cellwidthpt"></a>`cellWidthPt` | `real` |  |
| <a name="fld-gridtodraw.cellheightpt"></a>`cellHeightPt` | `real` |  |
| <a name="fld-gridtodraw.gappt"></a>`gapPt` | `real` |  |
| <a name="fld-gridtodraw.theme"></a>`theme` | `ChemDrawTheme.t` |  |

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : options -> ChemMol.t -> VizFigure.panel
```

`toPanel opts mol` wraps a 2D skeletal depiction of `mol` as a composable [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel).

**Example** `let val fig = VizFigure.single (toPanel defaultOptions ChemMol.empty) val sc = VizFigure.toDraw (FontBook.default ()) fig in Real.== (#widthPt sc, 320.0) end`

## See also

[`CHEM_DRAW_THEME`](../sig/CHEM_DRAW_THEME.md), [`CHEM_DRAW3D`](../sig/CHEM_DRAW3D.md), `ChemCoord2d`, `ChemReaction`, `VizFigure`

---

<sub>Generated by runedoc from lib/chem/draw/chem\_depict\_sig.sml; do not edit.</sub>
