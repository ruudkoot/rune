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

  fun isFiniteOrEmptyBox (Geom2d.Box b) =
        Real.isFinite (#minX b) andalso Real.isFinite (#minY b)
        andalso Real.isFinite (#maxX b) andalso Real.isFinite (#maxY b)
    | isFiniteOrEmptyBox Geom2d.EmptyBox = true

  fun collectCodepoints (node : Draw.node) : int list =
    let
      fun walk (n, acc) =
        case n of
          Draw.Paragraph {paragraph, ...} =>
            List.foldl (fn (line, a1) =>
              List.foldl (fn (g, a2) =>
                case #codepoint g of SOME cp => cp :: a2 | NONE => a2)
                a1 (#glyphs line)) acc (#lines paragraph)
        | Draw.Group ns => List.foldl walk acc ns
        | Draw.Tagged {child, ...} => walk (child, acc)
        | Draw.Transform (_, child) => walk (child, acc)
        | Draw.Clip {child, ...} => walk (child, acc)
        | Draw.Mask {child, ...} => walk (child, acc)
        | Draw.Opacity (_, child) => walk (child, acc)
        | Draw.Blend (_, child) => walk (child, acc)
        | Draw.DropShadow {child, ...} => walk (child, acc)
        | _ => acc
    in
      walk (node, [])
    end

  fun mkAtom (z : int, chg : int, iso : int option, impH : int, rad : int, mp : int option) : ChemMol.atom = {
    atomicNum = z,
    formalCharge = chg,
    isotope = iso,
    explicitH = 0,
    implicitH = impH,
    radicals = rad,
    aromatic = false,
    hybridization = ChemMol.HybUnspecified,
    stereo = ChemMol.AtomStereoNone,
    cip = NONE,
    atomMap = mp,
    props = []
  }

  fun mkBond (u : int, v : int, ord : ChemMol.bond_order, dir : ChemMol.bond_dir) : ChemMol.bond = {
    src = u,
    dst = v,
    order = ord,
    aromatic = (ord = ChemMol.Aromatic),
    conjugated = false,
    stereo = ChemMol.BondStereoNone,
    cip = NONE,
    dir = dir,
    stereoAtoms = NONE
  }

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

      (* All 119 CPK elements (Z = 0..118) must achieve legible contrast on light and dark themes *)
      fun allContrastOk z =
        if z > ChemElement.maxAtomicNum then true
        else
          let
            val cl = ChemDrawTheme.elementColor ChemDrawTheme.rdkitLight z
            val cd = ChemDrawTheme.elementColor ChemDrawTheme.dark z
            val okL = Color.contrastRatio (#background ChemDrawTheme.rdkitLight, cl) >= 3.19
            val okD = Color.contrastRatio (#background ChemDrawTheme.dark, cd) >= 3.99
          in
            okL andalso okD andalso allContrastOk (z + 1)
          end
      val oobColorOk =
        let
          val cNeg = ChemDrawTheme.elementColor ChemDrawTheme.rdkitLight ~5
          val cHi = ChemDrawTheme.elementColor ChemDrawTheme.dark 999
        in
          Color.contrastRatio (#background ChemDrawTheme.rdkitLight, cNeg) >= 3.19
          andalso Color.contrastRatio (#background ChemDrawTheme.dark, cHi) >= 3.99
        end
      val nan = 0.0 / 0.0
      val badTheme : ChemDrawTheme.t = {
        base = VizTheme.publication,
        name = "bad",
        background = Color.white,
        foreground = Color.black,
        bondColor = Color.black,
        fontSizePt = nan,
        bondWidthPt = ~2.0,
        doubleBondOffsetPt = Real.posInf,
        wedgeWidthPt = Real.negInf,
        paddingPt = ~10.0,
        colorByElement = true,
        typeface = FontBook.latinModernPair
      }
      val fixedTheme = ChemDrawTheme.withBase VizTheme.classic badTheme
      val sanitizeThemeOk =
        Real.isFinite (#fontSizePt fixedTheme) andalso #fontSizePt fixedTheme > 0.0
        andalso Real.isFinite (#bondWidthPt fixedTheme) andalso #bondWidthPt fixedTheme > 0.0
        andalso Real.isFinite (#doubleBondOffsetPt fixedTheme) andalso #doubleBondOffsetPt fixedTheme > 0.0
        andalso Real.isFinite (#wedgeWidthPt fixedTheme) andalso #wedgeWidthPt fixedTheme > 0.0
        andalso Real.isFinite (#paddingPt fixedTheme) andalso #paddingPt fixedTheme >= 0.0
    in
      check ("All 5 ChemDrawTheme presets have expected names", namesOk);
      check ("Monochrome and acs1996 themes use foreground ink", monoOk);
      check ("RDKit/RSC/dark themes provide distinct element colors with dark contrast", cpkOk);
      check ("ChemDrawTheme.withBase syncs base, background, foreground, and bondColor", withBaseOk);
      check ("All 119 CPK element colors meet contrast targets on light and dark themes",
             allContrastOk 0 andalso oobColorOk);
      check ("ChemDrawTheme.withBase sanitizes negative and non-finite metrics", sanitizeThemeOk)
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

  fun testDepictEdgeCases () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      val minI = case Int.minInt of SOME m => m | NONE => ~1073741824
      val maxI = case Int.maxInt of SOME m => m | NONE => 1073741823

      (* 1. Empty and single-atom molecules *)
      val scEmpty = ChemDepict.molToDraw (book, ChemDepict.defaultOptions) ChemMol.empty
      val emptyOk =
        Real.== (#widthPt scEmpty, 320.0)
        andalso Real.== (#heightPt scEmpty, 240.0)
        andalso (case Draw.bounds (#root scEmpty) of Geom2d.EmptyBox => true | Geom2d.Box _ => false)

      val singleMols = [
        ChemSmiles.parse "C",
        ChemSmiles.parse "[Na+]",
        ChemSmiles.parse "[O-2]",
        ChemSmiles.parse "[Fe+3]"
      ]
      val singlesOk = List.all (fn m =>
        isNonEmptyFiniteBox (Draw.bounds (#root (ChemDepict.molToDraw (book, ChemDepict.defaultOptions) m)))) singleMols

      (* 2. Negative charges, Int.minInt formal charge, negative atomMap, non-positive isotope, radicals:
            must never raise Overflow and must never emit SML '~' (0x7E) in rendered glyphs *)
      val bChg = ChemMol.Builder.new ()
      val _ = ChemMol.Builder.addAtom (bChg, mkAtom (8, minI, SOME ~3, 0, 2, SOME ~7))
      val _ = ChemMol.Builder.addAtom (bChg, mkAtom (7, ~2, SOME 15, 1, 1, SOME 4))
      val _ = ChemMol.Builder.addBond (bChg, mkBond (0, 1, ChemMol.Single, ChemMol.DirNone))
      val chgMol = ChemMol.Builder.freeze bChg
      val scChg = ChemDepict.molToDraw (book, ChemDepict.defaultOptions) chgMol
      val cpsChg = collectCodepoints (#root scChg)
      val tildeOrd = Char.ord #"~"
      val minusOrd = Char.ord #"-"
      val chargeAsciiOk =
        isNonEmptyFiniteBox (Draw.bounds (#root scChg))
        andalso not (List.exists (fn cp => cp = tildeOrd) cpsChg)
        andalso List.exists (fn cp => cp = minusOrd) cpsChg

      (* 3. Coincident / zero-length bonds, huge (1e300, 1e308), tiny (1e-7), and NaN/Inf 2D conformers *)
      fun twoAtomWithCoords (z0, z1, ord, p0, p1) =
        let
          val b = ChemMol.Builder.new ()
          val _ = ChemMol.Builder.addAtom (b, mkAtom (z0, 0, NONE, 0, 0, NONE))
          val _ = ChemMol.Builder.addAtom (b, mkAtom (z1, 0, NONE, 0, 0, NONE))
          val _ = ChemMol.Builder.addBond (b, mkBond (0, 1, ord, ChemMol.DirNone))
          val _ = ChemMol.Builder.setConformer (b, {
            id = 0, is3d = false, coords = Vector.fromList [p0, p1]
          })
        in
          ChemMol.Builder.freeze b
        end

      val molCoinc = twoAtomWithCoords (8, 7, ChemMol.Double, Geom3d.pt3 (5.0, 5.0, 0.0), Geom3d.pt3 (5.0, 5.0, 0.0))
      val scCoinc = ChemDepict.molToDraw (book, ChemDepict.defaultOptions) molCoinc

      val molHuge300 = twoAtomWithCoords (6, 8, ChemMol.Double, Geom3d.pt3 (~1.0e300, 0.0, 0.0), Geom3d.pt3 (1.0e300, 0.0, 0.0))
      val scHuge300 = ChemDepict.molToDraw (book, ChemDepict.defaultOptions) molHuge300

      val molHuge308 = twoAtomWithCoords (6, 8, ChemMol.Single, Geom3d.pt3 (~1.0e308, 0.0, 0.0), Geom3d.pt3 (1.0e308, 0.0, 0.0))
      val scHuge308 = ChemDepict.molToDraw (book, ChemDepict.defaultOptions) molHuge308

      val molTiny = twoAtomWithCoords (6, 8, ChemMol.Single, Geom3d.pt3 (0.0, 0.0, 0.0), Geom3d.pt3 (1.0e~7, 0.0, 0.0))
      val scTiny = ChemDepict.molToDraw (book, ChemDepict.defaultOptions) molTiny

      val molNan = twoAtomWithCoords (6, 8, ChemMol.Double, Geom3d.pt3 (nan, Real.posInf, 0.0), Geom3d.pt3 (Real.negInf, nan, 0.0))
      val scNan = ChemDepict.molToDraw (book, ChemDepict.defaultOptions) molNan

      val extremeCoordsOk =
        isNonEmptyFiniteBox (Draw.bounds (#root scCoinc))
        andalso isNonEmptyFiniteBox (Draw.bounds (#root scHuge300))
        andalso isNonEmptyFiniteBox (Draw.bounds (#root scHuge308))
        andalso isNonEmptyFiniteBox (Draw.bounds (#root scTiny))
        andalso isNonEmptyFiniteBox (Draw.bounds (#root scNan))

      (* 4. Kekule benzene inner double-bond offset points strictly inward toward ring centroid *)
      val benz = ChemSmiles.parse "c1ccccc1"
      val kekOpts : ChemDepict.options = {
        widthPt = 200.0, heightPt = 200.0,
        theme = ChemDrawTheme.rdkitLight,
        kekule = true, showExplicitH = false, showAtomIndices = false,
        atomLabels = [], highlight = NONE
      }
      val scKek = ChemDepict.molToDraw (book, kekOpts) benz
      fun segMid (Geom2d.SegLine (p0, p1)) = SOME (Geom2d.lerpPt 0.5 (p0, p1))
        | segMid _ = NONE
      fun extractDoublePairs (Draw.Group ns) =
            List.concat (List.map extractDoublePairs ns)
        | extractDoublePairs (Draw.Tagged {role = "bond", child = Draw.Group [
            Draw.Stroke {contours = [[s1]], ...},
            Draw.Stroke {contours = [[s2]], ...}
          ], ...}) =
            (case (segMid s1, segMid s2) of
               (SOME m1, SOME m2) => [(m1, m2)]
             | _ => [])
        | extractDoublePairs _ = []
      val dblPairs = extractDoublePairs (#root scKek)
      val ringCenter = Geom2d.pt (100.0, 100.0)
      val kekuleInwardOk =
        List.length dblPairs = 3
        andalso List.all (fn (outerMid, innerMid) =>
          Geom2d.dist (innerMid, ringCenter) < Geom2d.dist (outerMid, ringCenter)) dblPairs

      (* 5. Adversarial theme metrics, NaN/Inf dimensions, duplicate/out-of-range highlights *)
      val badTheme : ChemDrawTheme.t = {
        base = VizTheme.publication,
        name = "bad",
        background = Color.white,
        foreground = Color.black,
        bondColor = Color.black,
        fontSizePt = Real.posInf,
        bondWidthPt = nan,
        doubleBondOffsetPt = ~3.0,
        wedgeWidthPt = Real.posInf,
        paddingPt = Real.posInf,
        colorByElement = false,
        typeface = FontBook.latinModernPair
      }
      val badOpts : ChemDepict.options = {
        widthPt = nan, heightPt = ~10.0,
        theme = badTheme, kekule = false,
        showExplicitH = false, showAtomIndices = false,
        atomLabels = [(~1, "x"), (999, "y"), (0, "L1\nL2")],
        highlight = SOME {
          atoms = [(~1, Color.black), (0, Color.fromRgb8 (255, 240, 240)), (0, Color.black), (999, Color.black)],
          bonds = [(~1, Color.black), (0, Color.black), (0, Color.black), (999, Color.black)],
          haloRadiusPt = Real.posInf
        }
      }
      val scBad = ChemDepict.molToDraw (book, badOpts) (ChemSmiles.parse "C[C@H](N)C(=O)O")
      val badOptsOk =
        Real.== (#widthPt scBad, 320.0) andalso Real.== (#heightPt scBad, 240.0)
        andalso isNonEmptyFiniteBox (Draw.bounds (#root scBad))

      (* 6. molToImage rejects invalid DPI and oversized / non-finite dimensions *)
      val imgRejectsDpi =
        ((ignore (ChemDepict.molToImage (book, ChemDepict.defaultOptions, {dpi = 0.0}) benz); false)
         handle DrawRaster.RasterLimitError _ => true)
        andalso
        ((ignore (ChemDepict.molToImage (book, ChemDepict.defaultOptions, {dpi = nan}) benz); false)
         handle DrawRaster.RasterLimitError _ => true)
      val imgRejectsDim =
        let
          val hugeOpts : ChemDepict.options = {
            widthPt = 20000.0, heightPt = 200.0,
            theme = ChemDrawTheme.rdkitLight, kekule = false,
            showExplicitH = false, showAtomIndices = false,
            atomLabels = [], highlight = NONE
          }
          val infOpts : ChemDepict.options = {
            widthPt = Real.posInf, heightPt = 200.0,
            theme = ChemDrawTheme.rdkitLight, kekule = false,
            showExplicitH = false, showAtomIndices = false,
            atomLabels = [], highlight = NONE
          }
        in
          ((ignore (ChemDepict.molToImage (book, hugeOpts, {dpi = 72.0}) benz); false)
           handle DrawRaster.RasterLimitError _ => true)
          andalso
          ((ignore (ChemDepict.molToImage (book, infOpts, {dpi = 72.0}) benz); false)
           handle DrawRaster.RasterLimitError _ => true)
        end

      (* 7. reactionToDraw: multi-atom agents on tight canvas + extreme 1e300 reactant *)
      val agentRxn = ChemReaction.fromParts {
        reactants = [ChemSmiles.parse "CCO"],
        agents = [benz, ChemSmiles.parse "CC(=O)O"],
        products = [ChemSmiles.parse "CC=O"],
        props = [], title = ""
      }
      val tightAgentOpts : ChemDepict.options = {
        widthPt = 160.0, heightPt = 100.0,
        theme = ChemDrawTheme.rdkitLight, kekule = false,
        showExplicitH = false, showAtomIndices = false,
        atomLabels = [], highlight = NONE
      }
      val scAgentRxn = ChemDepict.reactionToDraw (book, tightAgentOpts) agentRxn
      val agentFitsOk =
        case Draw.bounds (#root scAgentRxn) of
          Geom2d.Box b =>
            Real.isFinite (#minX b) andalso Real.isFinite (#maxX b)
            andalso #minX b >= ~2.0 andalso #maxX b <= 162.0
            andalso #minY b >= ~2.0 andalso #maxY b <= 102.0
        | Geom2d.EmptyBox => false

      val extremeRxn = ChemReaction.fromParts {
        reactants = [molHuge300],
        agents = [],
        products = [ChemSmiles.parse "CCO"],
        props = [], title = ""
      }
      val scExtRxn = ChemDepict.reactionToDraw (book, ChemDepict.defaultOptions) extremeRxn
      val extRxnOk = isNonEmptyFiniteBox (Draw.bounds (#root scExtRxn))

      (* 8. gridToDraw: Int.maxInt cols overflow safety, >16 rows without truncation, small cell height *)
      val scGridEmpty = ChemDepict.gridToDraw (book, {
        cols = maxI, cellWidthPt = 80.0, cellHeightPt = 60.0,
        gapPt = 4.0, theme = ChemDrawTheme.rdkitLight
      }) []
      val scGridMaxCols = ChemDepict.gridToDraw (book, {
        cols = maxI, cellWidthPt = 80.0, cellHeightPt = 60.0,
        gapPt = 4.0, theme = ChemDrawTheme.rdkitLight
      }) [("A", benz), ("B", benz)]
      val twentyItems = List.tabulate (20, fn i => ("M" ^ Int.toString i, ChemMol.empty))
      val scGrid20 = ChemDepict.gridToDraw (book, {
        cols = 1, cellWidthPt = 60.0, cellHeightPt = 40.0,
        gapPt = 4.0, theme = ChemDrawTheme.rdkitLight
      }) twentyItems
      val scGridSmallCell = ChemDepict.gridToDraw (book, {
        cols = 2, cellWidthPt = 24.0, cellHeightPt = 20.0,
        gapPt = 2.0, theme = ChemDrawTheme.rdkitLight
      }) [("H2O", ChemSmiles.parse "O"), ("CH4", ChemSmiles.parse "C")]
      val gridEdgeOk =
        Real.== (#widthPt scGridEmpty, 80.0)
        andalso isNonEmptyFiniteBox (Draw.bounds (#root scGridMaxCols))
        andalso #heightPt scGrid20 >= 20.0 * 40.0
        andalso isNonEmptyFiniteBox (Draw.bounds (#root scGridSmallCell))
    in
      check ("ChemDepict handles empty and single-atom molecules cleanly", emptyOk andalso singlesOk);
      check ("ChemDepict handles Int.minInt charges and negative maps with ASCII '-' and never '~'", chargeAsciiOk);
      check ("ChemDepict handles coincident, 1e300, 1e308, 1e-7, and NaN/Inf coordinates", extremeCoordsOk);
      check ("ChemDepict offsets Kekule ring double bonds inward toward ring centroid", kekuleInwardOk);
      check ("ChemDepict sanitizes adversarial theme/options/highlights and multiline labels", badOptsOk);
      check ("ChemDepict.molToImage rejects invalid DPI and oversized/non-finite dimensions",
             imgRejectsDpi andalso imgRejectsDim);
      check ("ChemDepict.reactionToDraw fits multi-atom agents on tight canvas and handles 1e300 coords",
             agentFitsOk andalso extRxnOk);
      check ("ChemDepict.gridToDraw avoids Int.maxInt overflow, preserves >16 rows, and handles small cells",
             gridEdgeOk)
    end

  fun testDraw3dEdgeCases () =
    let
      val nan = 0.0 / 0.0
      val vp : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = 96.0, maxY = 72.0}
      val allStyles = [
        ChemDraw3d.Wireframe, ChemDraw3d.Licorice,
        ChemDraw3d.BallAndStick, ChemDraw3d.SpaceFillingCpk
      ]

      fun mkScaledMol (z0, z1, ord, p0, p1) =
        let
          val b = ChemMol.Builder.new ()
          val _ = ChemMol.Builder.addAtom (b, mkAtom (z0, 0, NONE, 0, 0, NONE))
          val _ = ChemMol.Builder.addAtom (b, mkAtom (z1, 0, NONE, 0, 0, NONE))
          val _ = ChemMol.Builder.addBond (b, mkBond (0, 1, ord, ChemMol.DirNone))
          val _ = ChemMol.Builder.setConformer (b, {
            id = 0, is3d = true, coords = Vector.fromList [p0, p1]
          })
        in
          ChemMol.Builder.freeze b
        end

      (* 1. Single-atom Cs (large vdW radius 3.0) and coincident zero-length bonds (Double/Triple) *)
      val bCs = ChemMol.Builder.new ()
      val _ = ChemMol.Builder.addAtom (bCs, mkAtom (55, 0, NONE, 0, 0, NONE))
      val _ = ChemMol.Builder.setConformer (bCs, {id = 0, is3d = true, coords = Vector.fromList [Geom3d.origin3]})
      val csMol = ChemMol.Builder.freeze bCs
      val csSc = ChemDraw3d.molToScene3d {
        style = ChemDraw3d.SpaceFillingCpk, theme = ChemDrawTheme.rdkitLight,
        confId = 0, camera = NONE, viewport = vp
      } csMol
      val csOk = isNonEmptyFiniteBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter csSc)))

      val coincMol = mkScaledMol (6, 7, ChemMol.Triple, Geom3d.pt3 (1.0, 2.0, 3.0), Geom3d.pt3 (1.0, 2.0, 3.0))
      val coincOk = List.all (fn st =>
        let
          val sc = ChemDraw3d.molToScene3d {
            style = st, theme = ChemDrawTheme.rdkitLight, confId = 0, camera = NONE, viewport = vp
          } coincMol
        in
          isFiniteOrEmptyBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter sc)))
        end) allStyles

      (* 2. Partial and all-NaN/Inf 3D coordinates must never raise Domain or emit NaN bounds *)
      val partNanMol = mkScaledMol (6, 8, ChemMol.Double, Geom3d.pt3 (0.0, 0.0, 0.0), Geom3d.pt3 (nan, Real.posInf, 0.0))
      val allNanMol = mkScaledMol (6, 8, ChemMol.Single, Geom3d.pt3 (nan, nan, nan), Geom3d.pt3 (Real.negInf, 0.0, 0.0))
      val nan3dOk = List.all (fn st =>
        let
          val scP = ChemDraw3d.molToScene3d {
            style = st, theme = ChemDrawTheme.rdkitLight, confId = 0, camera = NONE, viewport = vp
          } partNanMol
          val scA = ChemDraw3d.molToScene3d {
            style = st, theme = ChemDrawTheme.rdkitLight, confId = 0, camera = NONE, viewport = vp
          } allNanMol
        in
          isNonEmptyFiniteBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter scP)))
          andalso isFiniteOrEmptyBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter scA)))
        end) allStyles

      (* 3. Extreme molecule scales 1e-7 and 1e7 across all 4 styles + healthy far/near depth ratio *)
      val tinyMol = mkScaledMol (6, 8, ChemMol.Double, Geom3d.origin3, Geom3d.pt3 (1.5e~7, 0.0, 0.0))
      val hugeMol = mkScaledMol (6, 8, ChemMol.Double, Geom3d.origin3, Geom3d.pt3 (1.5e7, 0.0, 0.0))
      fun goodDepthRatio (sc : Draw3d.scene3d) =
        case #projection (#camera sc) of
          Geom3d.Perspective {near, far, ...} =>
            Real.isFinite near andalso Real.isFinite far
            andalso near > 0.0 andalso far > near andalso (far / near) < 20.0
        | _ => true
      val scalesOk = List.all (fn st =>
        let
          val scLo = ChemDraw3d.molToScene3d {
            style = st, theme = ChemDrawTheme.rdkitLight, confId = 0, camera = NONE, viewport = vp
          } tinyMol
          val scHi = ChemDraw3d.molToScene3d {
            style = st, theme = ChemDrawTheme.rdkitLight, confId = 0, camera = NONE, viewport = vp
          } hugeMol
          val dLo = ChemDraw3d.toDraw Draw3d.DepthSortPainter scLo
          val dHi = ChemDraw3d.toDraw Draw3d.DepthSortPainter scHi
        in
          goodDepthRatio scLo andalso goodDepthRatio scHi
          andalso isNonEmptyFiniteBox (Draw.bounds (#root dLo))
          andalso isNonEmptyFiniteBox (Draw.bounds (#root dHi))
        end) allStyles

      (* Also exercise BspExactVector on small valid molecule *)
      val bspSc = ChemDraw3d.molToScene3d {
        style = ChemDraw3d.BallAndStick, theme = ChemDrawTheme.rdkitLight,
        confId = 0, camera = NONE, viewport = vp
      } (ChemSmiles.parse "CCO")
      val bspOk = isNonEmptyFiniteBox (Draw.bounds (#root (ChemDraw3d.toDraw (Draw3d.BspExactVector {maxBspFragments = 5000}) bspSc)))

      (* 4. Invalid custom camera (near >= far, NaN eye) recovers cleanly without raising Domain *)
      val badCam : Geom3d.camera = {
        eye = Geom3d.pt3 (nan, 0.0, 5.0),
        target = Geom3d.origin3,
        up = Geom3d.unitY,
        projection = Geom3d.Perspective {fovYRad = 0.0, aspect = ~1.0, near = 10.0, far = 5.0}
      }
      val scBadCam = ChemDraw3d.molToScene3d {
        style = ChemDraw3d.BallAndStick, theme = ChemDrawTheme.rdkitLight,
        confId = 0, camera = SOME badCam, viewport = vp
      } csMol
      val badCamOk = isNonEmptyFiniteBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter scBadCam)))

      (* 5. bioToScene3d: 1-residue chain, NaN gap splitting, OOB atomicNum, BackboneTrace camera ignoring distant HETATM *)
      fun mkBioAtom (ser, name, z, p, isHet) : ChemBio.bio_atom = {
        serial = ser, name = name, altLoc = "", atomicNum = z, element = "C",
        pos = p, occupancy = 1.0, bFactor = 10.0, charge = "", isHet = isHet
      }
      val bioEdge : ChemBio.structure_bio = {
        id = "EDGE", title = "",
        models = Vector.fromList [{
          id = 1,
          chains = Vector.fromList [{
            id = "A",
            residues = Vector.fromList [
              {name = "ALA", seqId = 1, iCode = "", isHet = false, secStruct = ChemBio.HelixAlpha,
               atoms = Vector.fromList [mkBioAtom (1, "CA", 6, Geom3d.pt3 (0.0, 0.0, 0.0), false)]},
              {name = "GLY", seqId = 2, iCode = "", isHet = false, secStruct = ChemBio.HelixAlpha,
               atoms = Vector.fromList [mkBioAtom (2, "CA", 6, Geom3d.pt3 (nan, 0.0, 0.0), false)]},
              {name = "SER", seqId = 3, iCode = "", isHet = false, secStruct = ChemBio.StrandBeta,
               atoms = Vector.fromList [mkBioAtom (3, "CA", 6, Geom3d.pt3 (3.8, 0.0, 0.0), false)]},
              {name = "VAL", seqId = 4, iCode = "", isHet = false, secStruct = ChemBio.StrandBeta,
               atoms = Vector.fromList [mkBioAtom (4, "CA", 6, Geom3d.pt3 (7.6, 1.0, 0.0), false)]},
              {name = "LIG", seqId = 99, iCode = "", isHet = true, secStruct = ChemBio.Coil,
               atoms = Vector.fromList [
                 mkBioAtom (10, "X1", 999, Geom3d.pt3 (1000.0, 0.0, 0.0), true),
                 mkBioAtom (11, "X2", ~5, Geom3d.pt3 (1001.5, 0.0, 0.0), true)
               ]}
            ]
          }]
        }],
        spaceGroup = NONE, unitCell = NONE, conect = [(10, 11)]
      }
      val scBioTrace = ChemDraw3d.bioToScene3d {
        style = ChemDraw3d.BackboneTrace, theme = ChemDrawTheme.rdkitLight,
        modelIndex = 0, camera = NONE, viewport = vp
      } bioEdge
      val scBioRibbon = ChemDraw3d.bioToScene3d {
        style = ChemDraw3d.CartoonRibbon, theme = ChemDrawTheme.rdkitLight,
        modelIndex = 0, camera = NONE, viewport = vp
      } bioEdge
      val scBioLig = ChemDraw3d.bioToScene3d {
        style = ChemDraw3d.LicoriceAndLigand, theme = ChemDrawTheme.rdkitLight,
        modelIndex = 0, camera = NONE, viewport = vp
      } bioEdge
      val bioEdgeOk =
        #x (#target (#camera scBioTrace)) < 50.0
        andalso isNonEmptyFiniteBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter scBioTrace)))
        andalso isNonEmptyFiniteBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter scBioRibbon)))
        andalso isNonEmptyFiniteBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter scBioLig)))

      (* 6. crystalToScene3d: singular cell, tiny 0.05 A cell, non-finite cell, OOB atomicNum *)
      val singCell : ChemCrystal.cell = {
        a = Geom3d.zeroVec3, b = Geom3d.zeroVec3, c = Geom3d.zeroVec3,
        periodic = (true, true, true)
      }
      val tinyCell = ChemCrystal.fromCellParams {
        a = 0.05, b = 0.05, c = 0.05, alphaDeg = 90.0, betaDeg = 90.0, gammaDeg = 90.0,
        periodic = (true, true, true)
      }
      val crSing : ChemCrystal.crystal = {
        title = "sing", cell = singCell, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList [
          {atomicNum = 999, label = "X1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0},
          {atomicNum = ~3, label = "X2", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = 0.0}
        ]
      }
      val crTiny : ChemCrystal.crystal = {
        title = "tiny", cell = tinyCell, spaceGroup = NONE, hallNumber = NONE,
        sites = Vector.fromList [
          {atomicNum = 6, label = "C1", frac = (0.0, 0.0, 0.0), occupancy = 1.0, charge = 0.0},
          {atomicNum = 8, label = "O1", frac = (0.5, 0.5, 0.5), occupancy = 1.0, charge = 0.0}
        ]
      }
      val crystEdgeOk =
        isNonEmptyFiniteBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter (
          ChemDraw3d.crystalToScene3d {
            style = ChemDraw3d.BallAndStick, theme = ChemDrawTheme.rdkitLight,
            showUnitCell = true, camera = NONE, viewport = vp
          } crSing))))
        andalso isNonEmptyFiniteBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter (
          ChemDraw3d.crystalToScene3d {
            style = ChemDraw3d.BallAndStick, theme = ChemDrawTheme.rdkitLight,
            showUnitCell = true, camera = NONE, viewport = vp
          } crTiny))))

      (* 7. orbitalToScene3d: origin-atom Bohr scale detection + corrupt/bomb cube grid safety *)
      val h2Ang = mkScaledMol (1, 1, ChemMol.Single, Geom3d.origin3, Geom3d.pt3 (1.0, 0.0, 0.0))
      val h2Grid : ChemQuantum.cube_grid = {
        title = "h2", comment = "", origin = Geom3d.origin3, counts = (2, 2, 2),
        axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
        atomicNums = Vector.fromList [1, 1],
        charges = Vector.fromList [1.0, 1.0],
        coords = Vector.fromList [Geom3d.origin3, Geom3d.pt3 (ChemQuantum.angToBohr, 0.0, 0.0)],
        values = Vector.fromList [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
      }
      val scH2Orb = ChemDraw3d.orbitalToScene3d {
        posColor = Color.fromRgb8 (40, 100, 220),
        negColor = Color.fromRgb8 (220, 60, 60),
        isoLevel = 0.2,
        theme = ChemDrawTheme.rdkitLight,
        camera = NONE,
        viewport = vp
      } (SOME h2Ang) h2Grid
      fun maxMeshX (Draw3d.Mesh3d {vertices, ...}) =
            Vector.foldl (fn (p, acc) => Real.max (acc, #x p)) ~1.0e30 vertices
        | maxMeshX (Draw3d.Group3d ns) =
            List.foldl (fn (n, acc) => Real.max (acc, maxMeshX n)) ~1.0e30 ns
        | maxMeshX _ = ~1.0e30
      val bohrDetectOk = maxMeshX (#root scH2Orb) > 1.5

      val bombGrid : ChemQuantum.cube_grid = {
        title = "bomb", comment = "", origin = Geom3d.origin3, counts = (10000, 10000, 10000),
        axes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ),
        atomicNums = Vector.fromList [], charges = Vector.fromList [],
        coords = Vector.fromList [], values = Vector.fromList []
      }
      val scBombOrb = ChemDraw3d.orbitalToScene3d {
        posColor = Color.fromRgb8 (40, 100, 220),
        negColor = Color.fromRgb8 (220, 60, 60),
        isoLevel = nan,
        theme = ChemDrawTheme.rdkitLight,
        camera = NONE,
        viewport = vp
      } NONE bombGrid
      val bombOrbOk = isFiniteOrEmptyBox (Draw.bounds (#root (ChemDraw3d.toDraw Draw3d.DepthSortPainter scBombOrb)))

      (* 8. toImage rejects invalid DPI / oversized viewport; toPanel handles orthographic resize *)
      val img3dRejects =
        ((ignore (ChemDraw3d.toImage {dpi = 0.0, supersample = 1} csSc); false)
         handle DrawRaster.RasterLimitError _ => true)
        andalso
        let
          val hugeSc = ChemDraw3d.molToScene3d {
            style = ChemDraw3d.Wireframe, theme = ChemDrawTheme.rdkitLight,
            confId = 0, camera = NONE,
            viewport = {minX = 0.0, minY = 0.0, maxX = 20000.0, maxY = 20000.0}
          } csMol
        in
          (ignore (ChemDraw3d.toImage {dpi = 72.0, supersample = 1} hugeSc); false)
          handle DrawRaster.RasterLimitError _ => true
        end

      val orthoCam : Geom3d.camera = {
        eye = Geom3d.pt3 (0.0, 0.0, 10.0),
        target = Geom3d.origin3,
        up = Geom3d.unitY,
        projection = Geom3d.Orthographic {
          left = 4.0, right = ~4.0, bottom = ~3.0, top = 3.0, near = 1.0, far = 20.0
        }
      }
      val scOrtho = ChemDraw3d.molToScene3d {
        style = ChemDraw3d.BallAndStick, theme = ChemDrawTheme.rdkitLight,
        confId = 0, camera = SOME orthoCam, viewport = vp
      } csMol
      val pOrtho = ChemDraw3d.toPanel Draw3d.DepthSortPainter scOrtho
      val figOrtho = VizFigure.inset {
        parent = VizFigure.single pOrtho,
        overlay = pOrtho,
        rectFrac = {minX = 0.5, minY = 0.5, maxX = 0.95, maxY = 0.95}
      }
      val orthoPanelOk = isNonEmptyFiniteBox (Draw.bounds (#root (VizFigure.toDraw (FontBook.default ()) figOrtho)))
    in
      check ("ChemDraw3d handles single large CPK atom and coincident zero-length bonds", csOk andalso coincOk);
      check ("ChemDraw3d handles partial and all-NaN/Inf 3D coordinates cleanly", nan3dOk);
      check ("ChemDraw3d handles 1e-7 and 1e7 scales with healthy far/near ratio and BSP HSR",
             scalesOk andalso bspOk);
      check ("ChemDraw3d recovers from invalid custom camera without raising Domain", badCamOk);
      check ("ChemDraw3d.bioToScene3d handles NaN backbone gaps, OOB atomicNum, and BackboneTrace framing",
             bioEdgeOk);
      check ("ChemDraw3d.crystalToScene3d handles singular, tiny, and OOB-Z crystals safely", crystEdgeOk);
      check ("ChemDraw3d.orbitalToScene3d detects Bohr scale with origin atom and guards cube bombs",
             bohrDetectOk andalso bombOrbOk);
      check ("ChemDraw3d.toImage enforces raster limits and toPanel handles orthographic resize",
             img3dRejects andalso orthoPanelOk)
    end

  val tests =
    Test.describe "chem/draw/depict_draw3d"
      [Test.it "themes" testThemes,
       Test.it "depict-2d" testDepict2d,
       Test.it "depict-2d-edge-cases" testDepictEdgeCases,
       Test.it "draw3d-and-raster" testDraw3d,
       Test.it "draw3d-edge-cases" testDraw3dEdgeCases,
       Test.it "prop-depict-finite-non-empty-bounds" propDepictFiniteNonEmptyBounds,
       Test.it "prop-draw3d-finite-non-empty-bounds" propDraw3dFiniteNonEmptyBounds]
end

structure ChemDrawDepict3dMain = Main (struct val name = "chem/draw/depict_draw3d" val tests = ChemDrawDepict3dTests.tests end)
val () = ChemDrawDepict3dMain.main ()
