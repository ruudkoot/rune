(* libraries: test/unit test/property color font image geom2d geom3d draw svg viz chem chem/io chem/draw *)
(* Consolidated unit and QuickCheck property tests for lib/chem/draw:
   ChemDrawTheme, ChemDepict, and ChemDraw3d. *)
structure ChemDrawDepict3dTests =
struct
  val check = Expect.that

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = SOME (0w20261221 : Word64.word),
        tests = cases,
        maxSize = 20,
        maxDiscards = cases * 5,
        maxShrinks = 50,
        exhaustiveBelow = 0,
        smallScope = 5
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun isNonEmptyFiniteBox (Geom2d.Box b) =
        Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
        andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
        andalso #maxX b > #minX b andalso #maxY b > #minY b
    | isNonEmptyFiniteBox Geom2d.EmptyBox = false

  fun testThemes () =
    let
      val themes = [
        ChemDrawTheme.acs1996,
        ChemDrawTheme.rsc,
        ChemDrawTheme.rdkitLight,
        ChemDrawTheme.dark,
        ChemDrawTheme.monochrome
      ]
      val namesOk =
        List.map #name themes = ["acs1996", "rsc", "rdkitLight", "dark", "monochrome"]
      val monoOk =
        Color.approxEqual 1.0e~6 (
          ChemDrawTheme.elementColor ChemDrawTheme.monochrome 8,
          #foreground ChemDrawTheme.monochrome
        )
        andalso Color.approxEqual 1.0e~6 (
          ChemDrawTheme.elementColor ChemDrawTheme.acs1996 7,
          #foreground ChemDrawTheme.acs1996
        )
      val cpkOk =
        not (Color.approxEqual 1.0e~3 (
          ChemDrawTheme.elementColor ChemDrawTheme.rdkitLight 8,
          ChemDrawTheme.elementColor ChemDrawTheme.rdkitLight 7
        ))
        andalso Color.luminance (#background ChemDrawTheme.dark) < 0.1
        andalso Color.luminance (ChemDrawTheme.elementColor ChemDrawTheme.dark 6) > 0.2
      val darkViaWithBase = ChemDrawTheme.withBase VizTheme.dark ChemDrawTheme.rdkitLight
      val withBaseOk =
        #name darkViaWithBase = "rdkitLight"
        andalso #name (#base darkViaWithBase) = "dark"
        andalso Color.luminance (#background darkViaWithBase) < 0.1
        andalso Color.luminance (#foreground darkViaWithBase) > 0.7
        andalso Color.luminance (#bondColor darkViaWithBase) > 0.7
    in
      check ("All 5 ChemDrawTheme presets have expected names", namesOk);
      check ("Monochrome and acs1996 themes use foreground ink", monoOk);
      check ("RDKit/RSC/dark themes provide distinct element colors with dark contrast", cpkOk);
      check ("ChemDrawTheme.withBase syncs base, background, foreground, and bondColor", withBaseOk)
    end

  fun testDepict2d () =
    let
      val book = FontBook.default ()
      val asp = ChemSmiles.parse "CC(=O)Oc1ccccc1C(=O)O"
      val lAla = ChemSmiles.parse "C[C@H](N)C(=O)O"

      val scAsp = ChemDepict.molToDraw (book, ChemDepict.defaultOptions) asp
      val hlOpts : ChemDepict.options = {
        widthPt = 200.0,
        heightPt = 160.0,
        theme = ChemDrawTheme.rsc,
        kekule = true,
        showExplicitH = false,
        showAtomIndices = true,
        atomLabels = [(0, "Me")],
        highlight = SOME {
          atoms = [(0, Color.fromRgb8 (255, 180, 180)), (1, Color.fromRgb8 (180, 220, 255))],
          bonds = [(0, Color.fromRgb8 (255, 120, 120))],
          haloRadiusPt = 6.0
        }
      }
      val scHl = ChemDepict.molToDraw (book, hlOpts) lAla
      val svgDoc = ChemDepict.molToSvg (book, ChemDepict.defaultOptions) asp
      val img = ChemDepict.molToImage (book, {
        widthPt = 96.0, heightPt = 72.0,
        theme = ChemDrawTheme.rdkitLight,
        kekule = false, showExplicitH = false, showAtomIndices = false,
        atomLabels = [], highlight = NONE
      }, {dpi = 72.0}) asp

      val rxn = ChemReactionIo.parseSmirks "CC(=O)O.CN>[H+]>CC(=O)NC.O"
      val scRxn = ChemDepict.reactionToDraw (book, ChemDepict.defaultOptions) rxn

      (* Gate 2 regression: multi-component reactionToDraw tight-canvas width fit *)
      val tightRxn = ChemReactionIo.parseSmirks
        "CC(=O)Oc1ccccc1C(=O)O.OCC.c1ccccc1>[Na+].[OH-]>CC(=O)OCC.Oc1ccccc1C(=O)O.c1ccccc1"
      val tightOpts : ChemDepict.options = {
        widthPt = 160.0, heightPt = 100.0,
        theme = ChemDrawTheme.rdkitLight,
        kekule = false, showExplicitH = false, showAtomIndices = false,
        atomLabels = [], highlight = NONE
      }
      val scTightRxn = ChemDepict.reactionToDraw (book, tightOpts) tightRxn
      val tightFitsOk =
        Real.== (#widthPt scTightRxn, 160.0)
        andalso Real.== (#heightPt scTightRxn, 100.0)
        andalso (case Draw.bounds (#root scTightRxn) of
                   Geom2d.Box b =>
                     Real.isFinite (#minX b) andalso Real.isFinite (#maxX b)
                     andalso #minX b >= ~1.0 andalso #maxX b <= 161.0
                     andalso #maxX b > #minX b
                     andalso #minY b >= ~1.0 andalso #maxY b <= 101.0
                 | Geom2d.EmptyBox => false)

      val scGrid = ChemDepict.gridToDraw (book, {
        cols = 2, cellWidthPt = 140.0, cellHeightPt = 100.0,
        gapPt = 10.0, theme = ChemDrawTheme.rdkitLight
      }) [("Aspirin", asp), ("L-Alanine", lAla), ("Benzene", ChemSmiles.parse "c1ccccc1")]
    in
      check ("molToDraw produces non-empty finite bounding box for aspirin",
             Real.== (#widthPt scAsp, 320.0) andalso isNonEmptyFiniteBox (Draw.bounds (#root scAsp)));
      check ("molToDraw handles highlights, Kekule mode, atom indices, and custom labels",
             isNonEmptyFiniteBox (Draw.bounds (#root scHl)));
      check ("molToSvg and molToImage export valid SVG and 96x72 Image.t",
             Option.isSome (#viewBox (#root svgDoc))
             andalso Image.width img = 96 andalso Image.height img = 72);
      check ("reactionToDraw produces non-empty finite bounding box",
             isNonEmptyFiniteBox (Draw.bounds (#root scRxn)));
      check ("reactionToDraw multi-component tight-canvas fits within 160x100 width/height", tightFitsOk);
      check ("gridToDraw renders VizFigure multi-column sheet",
             #widthPt scGrid >= 280.0 andalso #heightPt scGrid >= 200.0
             andalso isNonEmptyFiniteBox (Draw.bounds (#root scGrid)))
    end

  fun testDraw3d () =
    let
      val vp : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = 120.0, maxY = 90.0}
      val etohH = ChemMol.addHydrogens {explicitOnly = false, addCoords = false} (ChemSmiles.parse "CCO")
      val c3d = ChemGeom3d.embedConformer {seed = 0w11, enforceChirality = true, useTorsions = true} etohH
      val etoh3d = ChemMol.withConformer (etohH, {id = 0, is3d = true, coords = c3d})

      val styles3d = [
        ChemDraw3d.Wireframe,
        ChemDraw3d.Licorice,
        ChemDraw3d.BallAndStick,
        ChemDraw3d.SpaceFillingCpk
      ]
      val molScenesOk = List.all (fn st =>
        let
          val sc3 = ChemDraw3d.molToScene3d {
            style = st, theme = ChemDrawTheme.rdkitLight, confId = 0, camera = NONE, viewport = vp
          } etoh3d
          val d = ChemDraw3d.toDraw Draw3d.DepthSortPainter sc3
        in
          Real.== (#widthPt d, 120.0) andalso isNonEmptyFiniteBox (Draw.bounds (#root d))
        end) styles3d

      val pdbStr =
        "ATOM      1  N   ALA A   1       0.000   0.000   0.000  1.00 10.00           N\n"
        ^ "ATOM      2  CA  ALA A   1       1.450   0.000   0.000  1.00 10.00           C\n"
        ^ "ATOM      3  C   ALA A   1       2.000   1.400   0.000  1.00 10.00           C\n"
        ^ "ATOM      4  O   ALA A   1       1.300   2.400   0.000  1.00 10.00           O\n"
        ^ "ATOM      5  N   GLY A   2       3.300   1.500   0.000  1.00 10.00           N\n"
        ^ "ATOM      6  CA  GLY A   2       4.000   2.800   0.000  1.00 10.00           C\n"
        ^ "ATOM      7  C   GLY A   2       5.500   2.700   0.000  1.00 10.00           C\n"
        ^ "ATOM      8  O   GLY A   2       6.100   1.600   0.000  1.00 10.00           O\n"
        ^ "HETATM    9  C1  LIG A  10       8.000   0.000   0.000  1.00  0.00           C\n"
        ^ "END\n"
      val bioSt = ChemBio.parsePdb pdbStr
      val bioOk = List.all (fn bst =>
        let
          val sc3 = ChemDraw3d.bioToScene3d {
            style = bst, theme = ChemDrawTheme.rdkitLight, modelIndex = 0, camera = NONE, viewport = vp
          } bioSt
          val d = ChemDraw3d.toDraw Draw3d.DepthSortPainter sc3
        in
          isNonEmptyFiniteBox (Draw.bounds (#root d))
        end) [ChemDraw3d.BackboneTrace, ChemDraw3d.CartoonRibbon, ChemDraw3d.LicoriceAndLigand]

      val cell = ChemCrystal.fromCellParams {
        a = 4.0, b = 4.0, c = 4.0, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val cr : ChemCrystal.crystal = {
        title = "Cu", cell = cell, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList [{atomicNum = 29, label = "Cu1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = 0.0}]
      }
      val scCr = ChemDraw3d.crystalToScene3d {
        style = ChemDraw3d.BallAndStick, theme = ChemDrawTheme.rdkitLight,
        showUnitCell = true, camera = NONE, viewport = vp
      } cr
      val dCr = ChemDraw3d.toDraw Draw3d.DepthSortPainter scCr

      val cubeGrid : ChemQuantum.cube_grid = {
        title = "orb", comment = "", origin = Geom3d.origin3, counts = (2, 2, 2),
        axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
        atomicNums = Vector.fromList [1], charges = Vector.fromList [1.0],
        coords = Vector.fromList [Geom3d.pt3 (0.5, 0.5, 0.5)],
        values = Vector.fromList [~0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, ~0.5]
      }
      val scOrb = ChemDraw3d.orbitalToScene3d {
        posColor = Color.fromRgb8 (40, 100, 220),
        negColor = Color.fromRgb8 (220, 60, 60),
        isoLevel = 0.2,
        theme = ChemDrawTheme.rdkitLight,
        camera = NONE,
        viewport = vp
      } NONE cubeGrid
      val dOrb = ChemDraw3d.toDraw Draw3d.DepthSortPainter scOrb
      val svgOrb = ChemDraw3d.toSvg Draw3d.DepthSortPainter scOrb
      val imgOrb = ChemDraw3d.toImage {dpi = 72.0, supersample = 1} (
        ChemDraw3d.molToScene3d {
          style = ChemDraw3d.BallAndStick, theme = ChemDrawTheme.dark, confId = 0,
          camera = NONE, viewport = {minX = 0.0, minY = 0.0, maxX = 48.0, maxY = 36.0}
        } etoh3d
      )
      val crOrbImgOk =
        isNonEmptyFiniteBox (Draw.bounds (#root dCr))
        andalso isNonEmptyFiniteBox (Draw.bounds (#root dOrb))
        andalso Option.isSome (#viewBox (#root svgOrb))
        andalso Image.width imgOrb = 48 andalso Image.height imgOrb = 36

      val book = FontBook.default ()
      val p2d = ChemDepict.toPanel ChemDepict.defaultOptions etohH
      val sc3ForPanel = ChemDraw3d.molToScene3d {
        style = ChemDraw3d.BallAndStick, theme = ChemDrawTheme.rdkitLight, confId = 0,
        camera = NONE, viewport = {minX = 0.0, minY = 0.0, maxX = 160.0, maxY = 120.0}
      } etoh3d
      val p3d = ChemDraw3d.toPanel Draw3d.DepthSortPainter sc3ForPanel
      val panelFig = VizFigure.row 8.0 [VizFigure.single p2d, VizFigure.single p3d]
      val panelComp = VizFigure.compile book panelFig
      val panelsOk =
        Vector.length (#panels panelComp) = 2
        andalso #widthPt (#scene panelComp) > 400.0
        andalso isNonEmptyFiniteBox (Draw.bounds (#root (#scene panelComp)))
    in
      check ("molToScene3d projects finite 2D scenes for all 4 style3d modes", molScenesOk);
      check ("bioToScene3d projects finite 2D scenes for all 3 bio_style modes", bioOk);
      check ("crystalToScene3d, orbitalToScene3d, toSvg, and rasterizeZBuffer toImage", crOrbImgOk);
      check ("ChemDepict.toPanel and ChemDraw3d.toPanel compose cleanly in VizFigure", panelsOk)
    end

  val sampleMols = Vector.fromList [
    "C", "CCO", "c1ccccc1", "C[C@H](N)C(=O)O",
    "CC(=O)Oc1ccccc1C(=O)O", "c1ccc2ccccc2c1", "C/C=C/C", "CC#CC"
  ]

  val sampleThemes = Vector.fromList [
    ChemDrawTheme.acs1996, ChemDrawTheme.rsc, ChemDrawTheme.rdkitLight,
    ChemDrawTheme.dark, ChemDrawTheme.monochrome
  ]

  val sampleStyles3d = Vector.fromList [
    ChemDraw3d.Wireframe, ChemDraw3d.Licorice,
    ChemDraw3d.BallAndStick, ChemDraw3d.SpaceFillingCpk
  ]

  fun propDepictFiniteNonEmptyBounds () =
    let
      val book = FontBook.default ()
      val gen = Gen.triple (Gen.elements sampleMols, Gen.elements sampleThemes, Gen.bool)
    in
      runProp ("chem-draw-depict-finite-bounds", 20,
        Prop.forAllGen (gen, fn (smi, th, kek) => smi ^ "/" ^ #name th ^ "/" ^ Bool.toString kek)
          (fn (smi, theme, kekule) =>
            let
              val mol = ChemSmiles.parse smi
              val opts : ChemDepict.options = {
                widthPt = 240.0, heightPt = 180.0,
                theme = theme, kekule = kekule,
                showExplicitH = false, showAtomIndices = false,
                atomLabels = [], highlight = NONE
              }
              val sc = ChemDepict.molToDraw (book, opts) mol
            in
              Prop.holds (isNonEmptyFiniteBox (Draw.bounds (#root sc)))
            end))
    end

  fun propDraw3dFiniteNonEmptyBounds () =
    let
      val vp : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = 120.0, maxY = 90.0}
      val gen = Gen.triple (Gen.elements sampleMols, Gen.elements sampleStyles3d, Gen.elements sampleThemes)
      fun showStyle ChemDraw3d.Wireframe = "Wireframe"
        | showStyle ChemDraw3d.Licorice = "Licorice"
        | showStyle ChemDraw3d.BallAndStick = "BallAndStick"
        | showStyle ChemDraw3d.SpaceFillingCpk = "SpaceFillingCpk"
    in
      runProp ("chem-draw-3d-finite-bounds", 20,
        Prop.forAllGen (gen, fn (smi, st, th) => smi ^ "/" ^ showStyle st ^ "/" ^ #name th)
          (fn (smi, style, theme) =>
            let
              val mol = ChemSmiles.parse smi
              val coords = ChemGeom3d.embedConformer {seed = 0w7, enforceChirality = true, useTorsions = true} mol
              val mol3d = ChemMol.withConformer (mol, {id = 0, is3d = true, coords = coords})
              val sc3 = ChemDraw3d.molToScene3d {
                style = style, theme = theme, confId = 0, camera = NONE, viewport = vp
              } mol3d
              val d = ChemDraw3d.toDraw Draw3d.DepthSortPainter sc3
            in
              Prop.holds (isNonEmptyFiniteBox (Draw.bounds (#root d)))
            end))
    end

  val tests =
    Test.describe "chem/draw/depict_draw3d"
      [Test.it "themes" testThemes,
       Test.it "depict-2d" testDepict2d,
       Test.it "draw3d-and-raster" testDraw3d,
       Test.it "prop-depict-finite-non-empty-bounds" propDepictFiniteNonEmptyBounds,
       Test.it "prop-draw3d-finite-non-empty-bounds" propDraw3dFiniteNonEmptyBounds]
end

structure ChemDrawDepict3dMain = Main (struct val name = "chem/draw/depict_draw3d" val tests = ChemDrawDepict3dTests.tests end)
val () = ChemDrawDepict3dMain.main ()
