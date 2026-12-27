(* Native 3D molecular, macromolecular, periodic crystal, and Marching Cubes
   orbital rendering over `Draw3d` (`projectTo2d` BSP vector and `rasterizeZBuffer`).

   Area: Science and engineering

   See also: `CHEM_DRAW_THEME`, `CHEM_DEPICT`, `Draw3d`, `ChemBio`, `ChemCrystal`, `ChemQuantum` *)
signature CHEM_DRAW3D =
sig
  (* 3D representation style for small molecules and crystal unit cells. *)
  datatype style3d =
      Wireframe        (* Bond line segments colored by endpoint elements. *)
    | Licorice         (* Uniform-radius cylinders and spherical joint caps. *)
    | BallAndStick     (* Scaled atomic spheres joined by thinner bond cylinders. *)
    | SpaceFillingCpk  (* Overlapping van der Waals radius spheres. *)

  (* 3D representation style for macromolecular protein and nucleic-acid structures. *)
  datatype bio_style =
      BackboneTrace       (* C-alpha / backbone polyline colored by secondary structure. *)
    | CartoonRibbon       (* Smooth spline ribbon mesh colored by secondary structure plus ligands. *)
    | LicoriceAndLigand   (* Backbone trace paired with full-atom licorice bound ligands. *)

  (* `molToScene3d {style, theme, confId, camera, viewport} mol` builds a `Draw3d.scene3d` for `mol`.

     Uses conformer `confId` (falling back to the first 3D or 2D conformer, or auto-generated 2D coords) and auto-centers an orbit camera when `camera` is `NONE`.

     Example: `let val vp = {minX = 0.0, minY = 0.0, maxX = 120.0, maxY = 90.0} val sc = molToScene3d {style = BallAndStick, theme = ChemDrawTheme.rdkitLight, confId = 0, camera = NONE, viewport = vp} ChemMol.empty in Real.== (#widthPt sc, 120.0) andalso Real.== (#heightPt sc, 90.0) end` *)
  val molToScene3d : {
    style : style3d,
    theme : ChemDrawTheme.t,
    confId : int,
    camera : Geom3d.camera option,
    viewport : Geom2d.box
  } -> ChemMol.t -> Draw3d.scene3d

  (* `bioToScene3d {style, theme, modelIndex, camera, viewport} st` builds a `Draw3d.scene3d` for macromolecule `st`.

     Renders polymer chains in `style` colored by `ChemBio.sec_struct` and auto-centers an orbit camera when `camera` is `NONE`.

     Example: `let val vp = {minX = 0.0, minY = 0.0, maxX = 120.0, maxY = 90.0} val st : ChemBio.structure_bio = {id = "0", title = "", models = Vector.fromList [], spaceGroup = NONE, unitCell = NONE, conect = []} val sc = bioToScene3d {style = CartoonRibbon, theme = ChemDrawTheme.rdkitLight, modelIndex = 0, camera = NONE, viewport = vp} st in Real.== (#widthPt sc, 120.0) end` *)
  val bioToScene3d : {
    style : bio_style,
    theme : ChemDrawTheme.t,
    modelIndex : int,
    camera : Geom3d.camera option,
    viewport : Geom2d.box
  } -> ChemBio.structure_bio -> Draw3d.scene3d

  (* `crystalToScene3d {style, theme, showUnitCell, camera, viewport} cryst` builds a `Draw3d.scene3d` for crystal `cryst`.

     Draws periodic sites and in-cell bonds in `style` plus optional parallelepiped unit-cell edges when `showUnitCell` is `true`.

     Example: `let val vp = {minX = 0.0, minY = 0.0, maxX = 100.0, maxY = 100.0} val c = ChemCrystal.fromCellParams {a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0, periodic = (true, true, true)} val cr : ChemCrystal.crystal = {title = "c", cell = c, spaceGroup = NONE, hallNumber = NONE, sites = Vector.fromList []} val sc = crystalToScene3d {style = BallAndStick, theme = ChemDrawTheme.rdkitLight, showUnitCell = true, camera = NONE, viewport = vp} cr in Real.== (#widthPt sc, 100.0) end` *)
  val crystalToScene3d : {
    style : style3d,
    theme : ChemDrawTheme.t,
    showUnitCell : bool,
    camera : Geom3d.camera option,
    viewport : Geom2d.box
  } -> ChemCrystal.crystal -> Draw3d.scene3d

  (* `orbitalToScene3d {posColor, negColor, isoLevel, theme, camera, viewport} molOpt grid` extracts orbital isosurfaces from `grid` around `molOpt`.

     Evaluates `ChemQuantum.marchingCubes` at `+isoLevel` (`posColor`) and `-isoLevel` (`negColor`) into shaded `Draw3d.Mesh3d` lobes alongside the molecular frame.

     Example: `let val vp = {minX = 0.0, minY = 0.0, maxX = 80.0, maxY = 80.0} val g : ChemQuantum.cube_grid = {title = "o", comment = "", origin = Geom3d.origin3, counts = (2, 2, 2), axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ), atomicNums = Vector.fromList [], charges = Vector.fromList [], coords = Vector.fromList [], values = Vector.fromList [~1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]} val sc = orbitalToScene3d {posColor = Color.fromRgb8 (40, 100, 220), negColor = Color.fromRgb8 (220, 60, 60), isoLevel = 0.2, theme = ChemDrawTheme.rdkitLight, camera = NONE, viewport = vp} NONE g in Real.== (#widthPt sc, 80.0) end` *)
  val orbitalToScene3d : {
    posColor : Color.t,
    negColor : Color.t,
    isoLevel : real,
    theme : ChemDrawTheme.t,
    camera : Geom3d.camera option,
    viewport : Geom2d.box
  } -> ChemMol.t option -> ChemQuantum.cube_grid -> Draw3d.scene3d

  (* `toDraw hsr sc3` projects 3D scene `sc3` into a 2D vector `Draw.scene` using `Draw3d.projectTo2d`.

     Example: `let val vp = {minX = 0.0, minY = 0.0, maxX = 64.0, maxY = 48.0} val sc3 = molToScene3d {style = Wireframe, theme = ChemDrawTheme.acs1996, confId = 0, camera = NONE, viewport = vp} ChemMol.empty val d = toDraw Draw3d.DepthSortPainter sc3 in Real.== (#widthPt d, 64.0) end` *)
  val toDraw : Draw3d.hsr_mode -> Draw3d.scene3d -> Draw.scene

  (* `toSvg hsr sc3` projects 3D scene `sc3` and exports an `Svg.document` via `SvgDraw.fromDraw`.

     Example: `let val vp = {minX = 0.0, minY = 0.0, maxX = 64.0, maxY = 48.0} val sc3 = molToScene3d {style = Wireframe, theme = ChemDrawTheme.acs1996, confId = 0, camera = NONE, viewport = vp} ChemMol.empty val doc = toSvg Draw3d.DepthSortPainter sc3 in Option.isSome (#viewBox (#root doc)) end` *)
  val toSvg : Draw3d.hsr_mode -> Draw3d.scene3d -> Svg.document

  (* `toImage opts sc3` rasterizes 3D scene `sc3` directly into an `Image.t` via `Draw3d.rasterizeZBuffer`.

     Raises: `DrawRaster.RasterLimitError` if `dpi` or canvas dimensions exceed `DrawRaster.defaultLimits`.

     Example: `let val vp = {minX = 0.0, minY = 0.0, maxX = 32.0, maxY = 24.0} val sc3 = molToScene3d {style = Wireframe, theme = ChemDrawTheme.acs1996, confId = 0, camera = NONE, viewport = vp} ChemMol.empty val img = toImage {dpi = 72.0, supersample = 1} sc3 in Image.width img = 32 andalso Image.height img = 24 end` *)
  val toImage : VizText.image_options -> Draw3d.scene3d -> Image.t

  (* `toPanel hsr sc3` wraps 3D scene `sc3` projected with `hsr` as a composable `VizFigure.panel`.

     Example: `let val vp = {minX = 0.0, minY = 0.0, maxX = 64.0, maxY = 48.0} val sc3 = molToScene3d {style = Wireframe, theme = ChemDrawTheme.acs1996, confId = 0, camera = NONE, viewport = vp} ChemMol.empty val d = VizFigure.toDraw (FontBook.default ()) (VizFigure.single (toPanel Draw3d.DepthSortPainter sc3)) in Real.== (#widthPt d, 64.0) end` *)
  val toPanel : Draw3d.hsr_mode -> Draw3d.scene3d -> VizFigure.panel
end
