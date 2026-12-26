# signature CHEM_DRAW3D

[Molecular Visualization](../README.md) &rsaquo; Science and engineering &rsaquo; **CHEM_DRAW3D**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/chem/draw/chem\_draw3d\_sig.sml](../../../../lib/chem/draw/chem_draw3d_sig.sml) |

## Synopsis

```sml
signature CHEM_DRAW3D
structure ChemDraw3d :> CHEM_DRAW3D
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChemDraw3d`](../str/ChemDraw3d.md) | Native 3D molecular, macromolecular, periodic crystal, and orbital rendering over Draw3d. | [lib/chem/draw/chem\_draw3d.sml](../../../../lib/chem/draw/chem_draw3d.sml) |

Native 3D molecular, macromolecular, periodic crystal, and Marching Cubes
orbital rendering over [`Draw3d`](../../draw/str/Draw3d.md) (`projectTo2d` BSP vector and `rasterizeZBuffer`).

## Interface

<pre>
signature CHEM_DRAW3D =
sig
  datatype <a href="#type-style3d">style3d</a> =
      <a href="#con-wireframe">Wireframe</a>
    | <a href="#con-licorice">Licorice</a>
    | <a href="#con-ballandstick">BallAndStick</a>
    | <a href="#con-spacefillingcpk">SpaceFillingCpk</a>
  datatype <a href="#type-bio_style">bio_style</a> =
      <a href="#con-backbonetrace">BackboneTrace</a>
    | <a href="#con-cartoonribbon">CartoonRibbon</a>
    | <a href="#con-licoriceandligand">LicoriceAndLigand</a>
  val <a href="#val-moltoscene3d">molToScene3d</a> : {
    <a href="#fld-moltoscene3d.style">style</a> : style3d,
    <a href="#fld-moltoscene3d.theme">theme</a> : ChemDrawTheme.t,
    <a href="#fld-moltoscene3d.confid">confId</a> : int,
    <a href="#fld-moltoscene3d.camera">camera</a> : Geom3d.camera option,
    <a href="#fld-moltoscene3d.viewport">viewport</a> : Geom2d.box
  } -&gt; ChemMol.t -&gt; Draw3d.scene3d
  val <a href="#val-biotoscene3d">bioToScene3d</a> : {
    <a href="#fld-biotoscene3d.style">style</a> : bio_style,
    <a href="#fld-biotoscene3d.theme">theme</a> : ChemDrawTheme.t,
    <a href="#fld-biotoscene3d.modelindex">modelIndex</a> : int,
    <a href="#fld-biotoscene3d.camera">camera</a> : Geom3d.camera option,
    <a href="#fld-biotoscene3d.viewport">viewport</a> : Geom2d.box
  } -&gt; ChemBio.structure_bio -&gt; Draw3d.scene3d
  val <a href="#val-crystaltoscene3d">crystalToScene3d</a> : {
    <a href="#fld-crystaltoscene3d.style">style</a> : style3d,
    <a href="#fld-crystaltoscene3d.theme">theme</a> : ChemDrawTheme.t,
    <a href="#fld-crystaltoscene3d.showunitcell">showUnitCell</a> : bool,
    <a href="#fld-crystaltoscene3d.camera">camera</a> : Geom3d.camera option,
    <a href="#fld-crystaltoscene3d.viewport">viewport</a> : Geom2d.box
  } -&gt; ChemCrystal.crystal -&gt; Draw3d.scene3d
  val <a href="#val-orbitaltoscene3d">orbitalToScene3d</a> : {
    <a href="#fld-orbitaltoscene3d.poscolor">posColor</a> : Color.t,
    <a href="#fld-orbitaltoscene3d.negcolor">negColor</a> : Color.t,
    <a href="#fld-orbitaltoscene3d.isolevel">isoLevel</a> : real,
    <a href="#fld-orbitaltoscene3d.theme">theme</a> : ChemDrawTheme.t,
    <a href="#fld-orbitaltoscene3d.camera">camera</a> : Geom3d.camera option,
    <a href="#fld-orbitaltoscene3d.viewport">viewport</a> : Geom2d.box
  } -&gt; ChemMol.t option -&gt; ChemQuantum.cube_grid -&gt; Draw3d.scene3d
  val <a href="#val-todraw">toDraw</a> : Draw3d.hsr_mode -&gt; Draw3d.scene3d -&gt; Draw.scene
  val <a href="#val-tosvg">toSvg</a> : Draw3d.hsr_mode -&gt; Draw3d.scene3d -&gt; Svg.document
  val <a href="#val-toimage">toImage</a> : VizText.image_options -&gt; Draw3d.scene3d -&gt; Image.t
  val <a href="#val-topanel">toPanel</a> : Draw3d.hsr_mode -&gt; Draw3d.scene3d -&gt; VizFigure.panel
end
</pre>

### <a name="type-style3d"></a>`style3d`

```sml
datatype style3d =
    Wireframe
  | Licorice
  | BallAndStick
  | SpaceFillingCpk
```

3D representation style for small molecules and crystal unit cells.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-wireframe"></a>`Wireframe` |  | Bond line segments colored by endpoint elements. |
| <a name="con-licorice"></a>`Licorice` |  | Uniform-radius cylinders and spherical joint caps. |
| <a name="con-ballandstick"></a>`BallAndStick` |  | Scaled atomic spheres joined by thinner bond cylinders. |
| <a name="con-spacefillingcpk"></a>`SpaceFillingCpk` |  | Overlapping van der Waals radius spheres. |

### <a name="type-bio_style"></a>`bio_style`

```sml
datatype bio_style =
    BackboneTrace
  | CartoonRibbon
  | LicoriceAndLigand
```

3D representation style for macromolecular protein and nucleic-acid structures.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-backbonetrace"></a>`BackboneTrace` |  | C-alpha / backbone polyline colored by secondary structure. |
| <a name="con-cartoonribbon"></a>`CartoonRibbon` |  | Smooth spline ribbon mesh colored by secondary structure plus ligands. |
| <a name="con-licoriceandligand"></a>`LicoriceAndLigand` |  | Backbone trace paired with full-atom licorice bound ligands. |

### <a name="val-moltoscene3d"></a>`molToScene3d`

```sml
val molToScene3d : {
  style : style3d,
  theme : ChemDrawTheme.t,
  confId : int,
  camera : Geom3d.camera option,
  viewport : Geom2d.box
} -> ChemMol.t -> Draw3d.scene3d
```

`molToScene3d {style, theme, confId, camera, viewport} mol` builds a [`Draw3d.scene3d`](../../draw/sig/DRAW3D.md#type-scene3d) for `mol`.

Uses conformer `confId` (falling back to the first 3D or 2D conformer, or auto-generated 2D coords) and auto-centers an orbit camera when `camera` is `NONE`.

**Example** `let val vp = {minX = 0.0, minY = 0.0, maxX = 120.0, maxY = 90.0} val sc = molToScene3d {style = BallAndStick, theme = ChemDrawTheme.rdkitLight, confId = 0, camera = NONE, viewport = vp} ChemMol.empty in Real.== (#widthPt sc, 120.0) andalso Real.== (#heightPt sc, 90.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-moltoscene3d.style"></a>`style` | `style3d` |  |
| <a name="fld-moltoscene3d.theme"></a>`theme` | `ChemDrawTheme.t` |  |
| <a name="fld-moltoscene3d.confid"></a>`confId` | `int` |  |
| <a name="fld-moltoscene3d.camera"></a>`camera` | `Geom3d.camera option` |  |
| <a name="fld-moltoscene3d.viewport"></a>`viewport` | `Geom2d.box` |  |

### <a name="val-biotoscene3d"></a>`bioToScene3d`

```sml
val bioToScene3d : {
  style : bio_style,
  theme : ChemDrawTheme.t,
  modelIndex : int,
  camera : Geom3d.camera option,
  viewport : Geom2d.box
} -> ChemBio.structure_bio -> Draw3d.scene3d
```

`bioToScene3d {style, theme, modelIndex, camera, viewport} st` builds a [`Draw3d.scene3d`](../../draw/sig/DRAW3D.md#type-scene3d) for macromolecule `st`.

Renders polymer chains in `style` colored by [`ChemBio.sec_struct`](../../chem-io/sig/CHEM_BIO.md#type-sec_struct) and auto-centers an orbit camera when `camera` is `NONE`.

**Example** `let val vp = {minX = 0.0, minY = 0.0, maxX = 120.0, maxY = 90.0} val st : ChemBio.structure_bio = {id = "0", title = "", models = Vector.fromList [], spaceGroup = NONE, unitCell = NONE, conect = []} val sc = bioToScene3d {style = CartoonRibbon, theme = ChemDrawTheme.rdkitLight, modelIndex = 0, camera = NONE, viewport = vp} st in Real.== (#widthPt sc, 120.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-biotoscene3d.style"></a>`style` | `bio_style` |  |
| <a name="fld-biotoscene3d.theme"></a>`theme` | `ChemDrawTheme.t` |  |
| <a name="fld-biotoscene3d.modelindex"></a>`modelIndex` | `int` |  |
| <a name="fld-biotoscene3d.camera"></a>`camera` | `Geom3d.camera option` |  |
| <a name="fld-biotoscene3d.viewport"></a>`viewport` | `Geom2d.box` |  |

### <a name="val-crystaltoscene3d"></a>`crystalToScene3d`

```sml
val crystalToScene3d : {
  style : style3d,
  theme : ChemDrawTheme.t,
  showUnitCell : bool,
  camera : Geom3d.camera option,
  viewport : Geom2d.box
} -> ChemCrystal.crystal -> Draw3d.scene3d
```

`crystalToScene3d {style, theme, showUnitCell, camera, viewport} cryst` builds a [`Draw3d.scene3d`](../../draw/sig/DRAW3D.md#type-scene3d) for crystal `cryst`.

Draws periodic sites and in-cell bonds in `style` plus optional parallelepiped unit-cell edges when `showUnitCell` is `true`.

**Example** `let val vp = {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 100.0} val c = ChemCrystal.fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr : ChemCrystal.crystal = {title = "c", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []} val sc = crystalToScene3d {style = BallAndStick, theme = ChemDrawTheme.rdkitLight, showUnitCell = true, camera = NONE, viewport = vp} cr in Real.== (#widthPt sc, 100.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-crystaltoscene3d.style"></a>`style` | `style3d` |  |
| <a name="fld-crystaltoscene3d.theme"></a>`theme` | `ChemDrawTheme.t` |  |
| <a name="fld-crystaltoscene3d.showunitcell"></a>`showUnitCell` | `bool` |  |
| <a name="fld-crystaltoscene3d.camera"></a>`camera` | `Geom3d.camera option` |  |
| <a name="fld-crystaltoscene3d.viewport"></a>`viewport` | `Geom2d.box` |  |

### <a name="val-orbitaltoscene3d"></a>`orbitalToScene3d`

```sml
val orbitalToScene3d : {
  posColor : Color.t,
  negColor : Color.t,
  isoLevel : real,
  theme : ChemDrawTheme.t,
  camera : Geom3d.camera option,
  viewport : Geom2d.box
} -> ChemMol.t option -> ChemQuantum.cube_grid -> Draw3d.scene3d
```

`orbitalToScene3d {posColor, negColor, isoLevel, theme, camera, viewport} molOpt grid` extracts orbital isosurfaces from `grid` around `molOpt`.

Evaluates [`ChemQuantum.marchingCubes`](../../chem/sig/CHEM_QUANTUM.md#val-marchingcubes) at `+isoLevel` (`posColor`) and `-isoLevel` (`negColor`) into shaded [`Draw3d.Mesh3d`](../../draw/sig/DRAW3D.md#con-mesh3d) lobes alongside the molecular frame.

**Example** `let val vp = {minX = 0.0, minY = 0.0, maxX = 80.0, maxY = 80.0} val g : ChemQuantum.cube_grid = {title = "o", comment = "", origin = Geom3d.origin3, counts = (2, 2, 2), axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ), atomicNums = Vector.fromList [], charges = Vector.fromList [], coords = Vector.fromList [], values = Vector.fromList [~1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]} val sc = orbitalToScene3d {posColor = Color.fromRgb8 (40, 100, 220), negColor = Color.fromRgb8 (220, 60, 60), isoLevel = 0.2, theme = ChemDrawTheme.rdkitLight, camera = NONE, viewport = vp} NONE g in Real.== (#widthPt sc, 80.0) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-orbitaltoscene3d.poscolor"></a>`posColor` | `Color.t` |  |
| <a name="fld-orbitaltoscene3d.negcolor"></a>`negColor` | `Color.t` |  |
| <a name="fld-orbitaltoscene3d.isolevel"></a>`isoLevel` | `real` |  |
| <a name="fld-orbitaltoscene3d.theme"></a>`theme` | `ChemDrawTheme.t` |  |
| <a name="fld-orbitaltoscene3d.camera"></a>`camera` | `Geom3d.camera option` |  |
| <a name="fld-orbitaltoscene3d.viewport"></a>`viewport` | `Geom2d.box` |  |

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : Draw3d.hsr_mode -> Draw3d.scene3d -> Draw.scene
```

`toDraw hsr sc3` projects 3D scene `sc3` into a 2D vector [`Draw.scene`](../../draw/sig/DRAW.md#type-scene) using [`Draw3d.projectTo2d`](../../draw/sig/DRAW3D.md#val-projectto2d).

**Example** `let val vp = {minX = 0.0, minY = 0.0, maxX = 64.0, maxY = 48.0} val sc3 = molToScene3d {style = Wireframe, theme = ChemDrawTheme.acs1996, confId = 0, camera = NONE, viewport = vp} ChemMol.empty val d = toDraw Draw3d.DepthSortPainter sc3 in Real.== (#widthPt d, 64.0) end`

### <a name="val-tosvg"></a>`toSvg`

```sml
val toSvg : Draw3d.hsr_mode -> Draw3d.scene3d -> Svg.document
```

`toSvg hsr sc3` projects 3D scene `sc3` and exports an [`Svg.document`](../../svg/sig/SVG.md#type-document) via [`SvgDraw.fromDraw`](../../svg-draw/sig/SVG_DRAW.md#val-fromdraw).

**Example** `let val vp = {minX = 0.0, minY = 0.0, maxX = 64.0, maxY = 48.0} val sc3 = molToScene3d {style = Wireframe, theme = ChemDrawTheme.acs1996, confId = 0, camera = NONE, viewport = vp} ChemMol.empty val doc = toSvg Draw3d.DepthSortPainter sc3 in Option.isSome (#viewBox (#root doc)) end`

### <a name="val-toimage"></a>`toImage`

```sml
val toImage : VizText.image_options -> Draw3d.scene3d -> Image.t
```

`toImage opts sc3` rasterizes 3D scene `sc3` directly into an [`Image.t`](../../image/sig/IMAGE.md#type-t) via [`Draw3d.rasterizeZBuffer`](../../draw/sig/DRAW3D.md#val-rasterizezbuffer).

**Raises** [`DrawRaster.RasterLimitError`](../../draw/sig/DRAW_RASTER.md#exn-rasterlimiterror) if `dpi` or canvas dimensions exceed [`DrawRaster.defaultLimits`](../../draw/sig/DRAW_RASTER.md#val-defaultlimits).

**Example** `let val vp = {minX = 0.0, minY = 0.0, maxX = 32.0, maxY = 24.0} val sc3 = molToScene3d {style = Wireframe, theme = ChemDrawTheme.acs1996, confId = 0, camera = NONE, viewport = vp} ChemMol.empty val img = toImage {dpi = 72.0, supersample = 1} sc3 in Image.width img = 32 andalso Image.height img = 24 end`

### <a name="val-topanel"></a>`toPanel`

```sml
val toPanel : Draw3d.hsr_mode -> Draw3d.scene3d -> VizFigure.panel
```

`toPanel hsr sc3` wraps 3D scene `sc3` projected with `hsr` as a composable [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel).

**Example** `let val vp = {minX = 0.0, minY = 0.0, maxX = 64.0, maxY = 48.0} val sc3 = molToScene3d {style = Wireframe, theme = ChemDrawTheme.acs1996, confId = 0, camera = NONE, viewport = vp} ChemMol.empty val d = VizFigure.toDraw (FontBook.default ()) (VizFigure.single (toPanel Draw3d.DepthSortPainter sc3)) in Real.== (#widthPt d, 64.0) end`

## See also

[`CHEM_DRAW_THEME`](../sig/CHEM_DRAW_THEME.md), [`CHEM_DEPICT`](../sig/CHEM_DEPICT.md), `Draw3d`, `ChemBio`, `ChemCrystal`, `ChemQuantum`

---

<sub>Generated by runedoc from lib/chem/draw/chem\_draw3d\_sig.sml; do not edit.</sub>
