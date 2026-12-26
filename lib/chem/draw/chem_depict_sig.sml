(* Publication-grade 2D skeletal chemical depiction (`Draw.scene`, `Svg.document`,
   and `Image.t` rasterization) with stereo wedges, inner-ring double bonds,
   aromatic rendering, highlights, reaction schemes, and `VizFigure` grids.

   Area: Science and engineering

   See also: `CHEM_DRAW_THEME`, `CHEM_DRAW3D`, `ChemCoord2d`, `ChemReaction`, `VizFigure` *)
signature CHEM_DEPICT =
sig
  (* Substructure highlight specification with per-atom/per-bond colors and circular halo radius. *)
  type highlight = {
    atoms : (int * Color.t) list,
    bonds : (int * Color.t) list,
    haloRadiusPt : real
  }

  (* Rendering options controlling canvas size, visual theme, Kekule/H display,
     atom indices, custom atom labels, and substructure highlights. *)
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

  (* Default depiction options (`320 x 240` pt, `ChemDrawTheme.rdkitLight`, aromatic bonds, implicit H).

     Example: `Real.== (#widthPt defaultOptions, 320.0) andalso Real.== (#heightPt defaultOptions, 240.0) andalso not (#kekule defaultOptions)` *)
  val defaultOptions : options

  (* `molToDraw (book, opts) mol` depicts `mol` as a 2D vector `Draw.scene`.

     Auto-computes 2D coordinates and stereo wedges via `ChemCoord2d.add2dConformer` if `mol` has no 2D conformer, and masks bond endpoints behind labeled heteroatoms and terminal methyls.

     Example: `let val sc = molToDraw (FontBook.default (), defaultOptions) ChemMol.empty in Real.== (#widthPt sc, 320.0) andalso Real.== (#heightPt sc, 240.0) end` *)
  val molToDraw : FontBook.t * options -> ChemMol.t -> Draw.scene

  (* `molToSvg (book, opts) mol` depicts `mol` and exports it as an `Svg.document` via `SvgDraw.fromDraw`.

     Example: `let val doc = molToSvg (FontBook.default (), defaultOptions) ChemMol.empty in Option.isSome (#viewBox (#root doc)) end` *)
  val molToSvg : FontBook.t * options -> ChemMol.t -> Svg.document

  (* `molToImage (book, opts, {dpi}) mol` depicts `mol` and rasterizes it into an `Image.t` via `DrawRaster.rasterize`.

     Raises: `DrawRaster.RasterLimitError` if `dpi` or canvas dimensions exceed `DrawRaster.defaultLimits`.

     Example: `let val img = molToImage (FontBook.default (), {widthPt = 64.0, heightPt = 48.0, theme = ChemDrawTheme.acs1996, kekule = false, showExplicitH = false, showAtomIndices = false, atomLabels = [], highlight = NONE}, {dpi = 72.0}) ChemMol.empty in Image.width img = 64 andalso Image.height img = 48 end` *)
  val molToImage : FontBook.t * options * {dpi : real} -> ChemMol.t -> Image.t

  (* `reactionToDraw (book, opts) rxn` renders reaction `rxn` as reactants `+` reactants `->` (agents above arrow) products `+` products.

     Example: `let val sc = reactionToDraw (FontBook.default (), defaultOptions) (ChemReaction.fromParts {reactants = [], agents = [], products = [], props = [], title = ""}) in Real.== (#widthPt sc, 320.0) end` *)
  val reactionToDraw : FontBook.t * options -> ChemReaction.reaction -> Draw.scene

  (* `gridToDraw (book, cfg) items` lays out labeled molecules into a multi-column `VizFigure.grid` scene.

     Example: `let val sc = gridToDraw (FontBook.default (), {cols = 2, cellWidthPt = 120.0, cellHeightPt = 90.0, gapPt = 8.0, theme = ChemDrawTheme.rdkitLight}) [("empty", ChemMol.empty)] in #widthPt sc >= 120.0 andalso #heightPt sc >= 90.0 end` *)
  val gridToDraw : FontBook.t * {
    cols : int,
    cellWidthPt : real,
    cellHeightPt : real,
    gapPt : real,
    theme : ChemDrawTheme.t
  } -> (string * ChemMol.t) list -> Draw.scene

  (* `toPanel opts mol` wraps a 2D skeletal depiction of `mol` as a composable `VizFigure.panel`.

     Example: `let val fig = VizFigure.single (toPanel defaultOptions ChemMol.empty) val sc = VizFigure.toDraw (FontBook.default ()) fig in Real.== (#widthPt sc, 320.0) end` *)
  val toPanel : options -> ChemMol.t -> VizFigure.panel
end
