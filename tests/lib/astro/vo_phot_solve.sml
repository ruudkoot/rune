(* libraries: test/unit test/property io xml math/float random astro astro/io *)
(* Unit and QuickCheck property tests for AstroVo, AstroPhot, and AstroSolve. *)
structure AstroVoPhotSolveTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxRel (rel, absTol, a, b) =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun wrapDiag (f : unit -> unit) : unit =
    f ()
    handle AstroError.Error e => Expect.fail (AstroError.format e)

  fun isAstroErr expectedCode (AstroError.Error {code, ...}) = (code = expectedCode)
    | isAstroErr _ _ = false

  fun colSpec (name, ct, rep, tnull) : FitsTable.column_spec = {
    name = name,
    colType = ct,
    repeat = rep,
    tdim = NONE,
    unit = NONE,
    tscale = NONE,
    tzero = NONE,
    tnull = tnull,
    tdisp = NONE,
    comment = NONE
  }

  (* ---- AstroVo ---- *)

  fun testVotableAndRegions () =
    let
      val tbl = FitsTable.fromColumns [
        {spec = colSpec ("ID", FitsTable.ColInt32, FitsTable.Fixed 1, NONE),
         cells = Vector.fromList [
           FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 101]),
           FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 102]),
           FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 103])
         ]},
        {spec = colSpec ("NAME", FitsTable.ColAscii, FitsTable.Fixed 10, NONE),
         cells = Vector.fromList [
           FitsTable.AsciiCell "Alpheratz ",
           FitsTable.AsciiCell "Mirach    ",
           FitsTable.AsciiCell "Almach    "
         ]},
        {spec = colSpec ("RA", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE),
         cells = Vector.fromList [
           FitsTable.Float64Cell (Vector.fromList [2.097]),
           FitsTable.Float64Cell (Vector.fromList [17.433]),
           FitsTable.Float64Cell (Vector.fromList [30.975])
         ]},
        {spec = colSpec ("VMAG", FitsTable.ColFloat32, FitsTable.Fixed 1, NONE),
         cells = Vector.fromList [
           FitsTable.Float32Cell (Vector.fromList [2.06]),
           FitsTable.NullCell,
           FitsTable.Float32Cell (Vector.fromList [2.10])
         ]},
        {spec = colSpec ("OBS", FitsTable.ColLogical, FitsTable.Fixed 1, NONE),
         cells = Vector.fromList [
           FitsTable.LogicalCell (Vector.fromList [true]),
           FitsTable.LogicalCell (Vector.fromList [false]),
           FitsTable.LogicalCell (Vector.fromList [true])
         ]}
      ]
      val vt = AstroVo.fromFitsTable {
        name = SOME "ANDROMEDA",
        coosys = [{id = "J2000", system = "ICRS", equinox = SOME "J2000", epoch = SOME "J2000"}],
        table = tbl
      }
      val vdoc : AstroVo.votable_doc = {
        version = "1.4",
        description = SOME "Synthetic VOTable",
        tables = [vt]
      }
      val encs = [AstroVo.VoTableData, AstroVo.VoBinary, AstroVo.VoBinary2]
      val voOk =
        List.all (fn enc =>
          let
            val xmlDoc = AstroVo.toVotableXml enc vdoc
            val parsed = AstroVo.parseVotable AstroLimits.default xmlDoc
            val parsed2 = AstroVo.parseVotableString AstroLimits.default (Xml.toString xmlDoc)
            val tBack = #data (List.hd (#tables parsed))
            val tBack2 = #data (List.hd (#tables parsed2))
            val ras = FitsTable.getReals (tBack, "RA")
            val vmags = FitsTable.getReals (tBack, "VMAG")
            val names = FitsTable.getStrings (tBack, "NAME")
          in
            FitsTable.nrows tBack = 3
            andalso FitsTable.nrows tBack2 = 3
            andalso Vector.sub (names, 0) = "Alpheratz"
            andalso (case Vector.sub (ras, 2) of SOME r => approx (1.0e~6, r, 30.975) | NONE => false)
            andalso (case enc of
                       AstroVo.VoBinary2 => (case Vector.sub (vmags, 1) of NONE => true | SOME _ => false)
                     | AstroVo.VoTableData => (case Vector.sub (vmags, 1) of NONE => true | SOME _ => false)
                     | AstroVo.VoBinary => true)
          end) encs

      (* DS9 and CRTF regions + WCS sky/pixel containment *)
      val ds9Text = String.concatWith "\n" [
        "# Region file format: DS9 version 4.1",
        "icrs",
        "circle(180.0, 30.0, 0.5)",
        "-circle(180.0, 30.0, 0.1)",
        "image",
        "box(50.0, 50.0, 20.0, 10.0, 0.0)"
      ]
      val ds9Regs = AstroVo.parseDs9Regions ds9Text
      val ds9Fmt = AstroVo.formatDs9Regions ds9Regs
      val ds9Back = AstroVo.parseDs9Regions ds9Fmt

      val crtfText = String.concatWith "\n" [
        "#CRTFv0",
        "circle[[180.0deg, 30.0deg], 0.5deg]",
        "ellipse[[180.0deg, 30.0deg], [0.4deg, 0.2deg], 30.0deg]"
      ]
      val crtfRegs = AstroVo.parseCrtfRegions crtfText
      val crtfFmt = AstroVo.formatCrtfRegions crtfRegs
      val crtfBack = AstroVo.parseCrtfRegions crtfFmt

      val w = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (100.0, 100.0),
        crvalDeg = (180.0, 30.0),
        cdMatrix = ((~0.01, 0.0), (0.0, 0.01)),
        distortion = Wcs.NoDistortion
      }
      val ctx = AstroFrame.defaultObsContext AstroTime.j2000TT
      val skyCircle = List.hd ds9Regs
      val pixBox = List.nth (ds9Regs, 2)
    in
      check ("VOTable TABLEDATA/BINARY/BINARY2 round-trip", voOk);
      check ("DS9 & CRTF parse/format round-trip",
        List.length ds9Regs = 3 andalso List.length ds9Back = 3
        andalso List.length crtfRegs = 2 andalso List.length crtfBack = 2);
      check ("regionContainsPixel (WCS sky + pixel) and regionContainsSky",
        AstroVo.regionContainsSky (ctx, skyCircle) (AstroFrame.icrsDeg (180.2, 30.1))
        andalso not (AstroVo.regionContainsSky (ctx, skyCircle) (AstroFrame.icrsDeg (182.0, 30.0)))
        andalso AstroVo.regionContainsPixel (SOME w, skyCircle) (90.0, 105.0)
        andalso AstroVo.regionContainsPixel (NONE, pixBox) (55.0, 52.0)
        andalso not (AstroVo.regionContainsPixel (NONE, pixBox) (70.0, 50.0)));

      (* Gate 2 Challenger regression: zero-radius pole coneSearch, nearestK, and crossMatch *)
      let
        val spA = AstroFrame.icrsDeg (10.0, ~90.0)
        val spB = AstroFrame.icrsDeg (200.0, ~90.0)
        val npA = AstroFrame.icrsDeg (10.0, 90.0)
        val npB = AstroFrame.icrsDeg (200.0, 90.0)
        val idxPole = AstroVo.buildSkyIndex (Vector.fromList [(spB, "south"), (npB, "north")])
        val coneSP = AstroVo.coneSearch idxPole {center = spA, radius = AstroConst.deg 0.0}
        val coneNP = AstroVo.coneSearch idxPole {center = npA, radius = AstroConst.deg 0.0}
        val nearSP = AstroVo.nearestK idxPole {center = spA, k = 1}
        val nearNP = AstroVo.nearestK idxPole {center = npA, k = 1}
        val xmPole = AstroVo.crossMatch {
          catA = Vector.fromList [spA, npA],
          catB = Vector.fromList [spB, npB],
          maxSep = AstroConst.deg 0.0
        }
      in
        check ("zero-radius pole coneSearch, nearestK, and crossMatch match with sepRad=0",
          List.length coneSP = 1 andalso #3 (List.hd coneSP) = "south"
          andalso approx (1.0e~12, #2 (List.hd coneSP), 0.0)
          andalso List.length coneNP = 1 andalso #3 (List.hd coneNP) = "north"
          andalso approx (1.0e~12, #2 (List.hd coneNP), 0.0)
          andalso List.length nearSP = 1 andalso #3 (List.hd nearSP) = "south"
          andalso List.length nearNP = 1 andalso #3 (List.hd nearNP) = "north"
          andalso Vector.length xmPole = 2
          andalso #idxB (Vector.sub (xmPole, 0)) = 0
          andalso #idxB (Vector.sub (xmPole, 1)) = 1
          andalso approx (1.0e~12, #sepRad (Vector.sub (xmPole, 0)), 0.0)
          andalso approx (1.0e~12, #sepRad (Vector.sub (xmPole, 1)), 0.0))
      end
    end

  fun propSkyKdTreeVsBruteForce () =
    let
      val gen = Gen.pair (Gen.intRange (1, 10000), Gen.intRange (10, 45))
      fun show (seed, n) = "seed=" ^ Int.toString seed ^ " n=" ^ Int.toString n
    in
      runProp ("astrovo-kdtree-vs-vincenty", 60,
        Prop.forAllGen (gen, show) (fn (seed, n) =>
          let
            val rng0 = Random.fromSeed (Word64.fromInt seed)
            fun genCoords (0, g, acc) = (Vector.fromList (List.rev acc), g)
              | genCoords (k, g, acc) =
                  let
                    val (u1, g1) = Random.real g
                    val (u2, g2) = Random.real g1
                    val ra = u1 * 360.0
                    val dec = (u2 - 0.5) * 160.0
                  in
                    genCoords (k - 1, g2, AstroFrame.icrsDeg (ra, dec) :: acc)
                  end
            val (coords, rng1) = genCoords (n, rng0, [])
            val entries = Vector.tabulate (n, fn i => (Vector.sub (coords, i), i))
            val idx = AstroVo.buildSkyIndex entries
            val center = Vector.sub (coords, 0)
            val radDeg = 40.0
            val rad = AstroConst.deg radDeg
            val kdHits = AstroVo.coneSearch idx {center = center, radius = rad}
            val bruteHits =
              List.filter (fn (_, sep) => sep <= AstroConst.toRad rad + 1.0e~12)
                (List.tabulate (n, fn i => (i, AstroConst.toRad (AstroFrame.separation (center, Vector.sub (coords, i))))))
            val near3 = AstroVo.nearestK idx {center = center, k = 3}
            val catB = Vector.tabulate (5, fn j =>
              let val (u, _) = Random.real (Random.fromSeed (Word64.fromInt (seed + j + 1)))
              in AstroFrame.offsetBy {origin = Vector.sub (coords, j), posAngle = AstroConst.deg (u * 360.0), separation = AstroConst.arcsec 5.0} end)
            val xmatch = AstroVo.crossMatch {catA = coords, catB = catB, maxSep = AstroConst.arcsec 10.0}
          in
            Prop.holds (
              List.length kdHits = List.length bruteHits
              andalso List.length near3 = 3
              andalso Vector.length xmatch >= 1
            )
          end))
    end

  (* ---- AstroPhot ---- *)

  fun testAstroPhot () =
    let
      val w = 96
      val h = 96
      val bgLevel = 100.0
      (* Inject 3 well-separated Gaussian stars + 1 blended pair *)
      val starsTruth = [
        (25.3, 28.7, 5000.0, 2.2),
        (68.2, 30.4, 4200.0, 2.2),
        (32.5, 72.1, 6000.0, 2.2),
        (64.0, 70.0, 3500.0, 2.0),
        (69.5, 70.0, 2800.0, 2.0)
      ]
      val img = FitsArray.fromReals2d {width = w, height = h, bitpix = FitsArray.F64} (fn (x, y) =>
        let
          val fx = Real.fromInt x
          val fy = Real.fromInt y
          fun contrib (sx, sy, flux, sigma) =
            let
              val dx = fx - sx
              val dy = fy - sy
              val norm = flux / (2.0 * Math.pi * sigma * sigma)
            in
              norm * Math.exp (~0.5 * (dx * dx + dy * dy) / (sigma * sigma))
            end
          val sky = bgLevel + 0.02 * fx - 0.01 * fy
          val noise = 0.2 * Math.sin (Real.fromInt (x * 13 + y * 29))
        in
          List.foldl (fn (s, acc) => acc + contrib s) (sky + noise) starsTruth
        end)

      val bgCfg : AstroPhot.bg_config = {
        boxWidth = 32, boxHeight = 32,
        filterWidth = 3, filterHeight = 3,
        sigmaClip = 3.0, maxIters = 5
      }
      val bg = AstroPhot.estimateBackground bgCfg {image = AstroIo.fitsArrayToImage2d img, maskOpt = NONE}
      val sub = AstroPhot.subtractBackground (AstroIo.fitsArrayToImage2d img, bg)

      val daoCfg : AstroPhot.dao_config = {
        fwhm = 5.18,
        threshold = 15.0,
        sharpLo = 0.1, sharpHi = 1.5,
        roundLo = ~1.0, roundHi = 1.0,
        excludeBorder = true,
        limits = AstroLimits.default
      }
      val daoSrcs = AstroPhot.daoStarFind daoCfg {image = sub, maskOpt = NONE}

      val segCfg : AstroPhot.seg_config = {
        threshold = 10.0,
        minArea = 5,
        connectivity = 8,
        deblendLevels = 32,
        deblendContrast = 0.005,
        limits = AstroLimits.default
      }
      val {sources = segSrcs, segMap} = AstroPhot.detectSources segCfg {
        image = sub, rmsOpt = SOME (#rmsMap bg), maskOpt = NONE
      }

      (* Exact analytical circle & ellipse area test on unit image *)
      val ones = FitsArray.fromReals2d {width = 40, height = 40, bitpix = FitsArray.F64} (fn _ => 1.0)
      val aps = Vector.fromList [
        AstroPhot.CircleAp {x = 20.3, y = 19.7, r = 4.5},
        AstroPhot.EllipseAp {x = 20.0, y = 20.0, a = 5.0, b = 3.0, thetaRad = 0.4},
        AstroPhot.CircularAnnulus {x = 20.0, y = 20.0, rIn = 3.0, rOut = 6.0}
      ]
      val apExact = AstroPhot.aperturePhotometry {mode = AstroPhot.Exact, annulusOpt = NONE} {
        image = AstroIo.fitsArrayToImage2d ones, errorOpt = NONE, maskOpt = NONE, apertures = aps
      }
      val apSub = AstroPhot.aperturePhotometry {mode = AstroPhot.Subpixel 7, annulusOpt = NONE} {
        image = AstroIo.fitsArrayToImage2d ones, errorOpt = NONE, maskOpt = NONE, apertures = aps
      }
      val apCen = AstroPhot.aperturePhotometry {mode = AstroPhot.Center, annulusOpt = NONE} {
        image = AstroIo.fitsArrayToImage2d ones, errorOpt = NONE, maskOpt = NONE, apertures = aps
      }
      val circAreaExact = Math.pi * 4.5 * 4.5
      val ellAreaExact = Math.pi * 5.0 * 3.0
      val annAreaExact = Math.pi * (36.0 - 9.0)

      (* PSF fitting: Gaussian2d & Moffat2d *)
      val fitGauss = AstroPhot.fitPsfStar {
        model = AstroPhot.Gaussian2d {sigmaX = 2.2, sigmaY = 2.2, thetaRad = 0.0},
        fitBoxSize = 15,
        gainOpt = NONE
      } {image = sub, errorOpt = NONE, initX = 25.1, initY = 28.9}

      val moffatImg = FitsArray.fromReals2d {width = 41, height = 41, bitpix = FitsArray.F64} (fn (x, y) =>
        let
          val dx = Real.fromInt x - 20.4
          val dy = Real.fromInt y - 19.6
          val r2 = dx * dx + dy * dy
          val alpha = 2.5
          val beta = 3.0
          val norm = (beta - 1.0) / (Math.pi * alpha * alpha)
        in
          2000.0 * norm * Math.pow (1.0 + r2 / (alpha * alpha), ~beta)
        end)
      val fitMoff = AstroPhot.fitPsfStar {
        model = AstroPhot.Moffat2d {alpha = 2.5, beta = 3.0, ellip = 0.0, thetaRad = 0.0},
        fitBoxSize = 17,
        gainOpt = NONE
      } {image = AstroIo.fitsArrayToImage2d moffatImg, errorOpt = NONE, initX = 20.0, initY = 20.0}

      (* Empirical ePSF build + crowded group fit *)
      val epsf = AstroPhot.buildEpsf {cutoutSize = 15, oversample = 2, maxIters = 3} {
        image = sub,
        stars = Vector.fromList [(25.3, 28.7), (68.2, 30.4), (32.5, 72.1)]
      }
      val eVal0 = AstroPhot.evalEpsf (epsf, 0.0, 0.0)
      val grpFits = AstroPhot.fitEpsfGroup {epsf = epsf, fitRadius = 5.0, groupRadius = 12.0} {
        image = sub,
        errorOpt = NONE,
        stars = Vector.fromList [(64.0, 70.0), (69.5, 70.0)]
      }
      val photTbl = AstroIo.sourcesToFitsTable segSrcs
    in
      check ("estimateBackground recovers global sky ~100",
        approx (2.0, #globalBack bg, bgLevel) andalso #globalRms bg < 5.0);
      check ("daoStarFind detects injected point sources accurately",
        Vector.length daoSrcs >= 4
        andalso Vector.exists (fn s => Real.abs (#x s - 25.3) < 0.25 andalso Real.abs (#y s - 28.7) < 0.25) daoSrcs);
      check ("detectSources deblends blended pair into separate sources",
        Vector.length segSrcs >= 5
        andalso FitsArray.shape (AstroIo.segMapToFitsArray segMap) = [w, h]);
      check ("exact analytical aperture areas match pi*r^2, pi*a*b, pi*(rOut^2-rIn^2)",
        approx (1.0e~6, #area (Vector.sub (apExact, 0)), circAreaExact)
        andalso approx (1.0e~6, #area (Vector.sub (apExact, 1)), ellAreaExact)
        andalso approx (1.0e~6, #area (Vector.sub (apExact, 2)), annAreaExact)
        andalso approx (0.3, #flux (Vector.sub (apSub, 0)), circAreaExact)
        andalso #area (Vector.sub (apCen, 0)) > 50.0);
      check ("fitPsfStar Gaussian2d and Moffat2d converge accurately",
        #converged fitGauss
        andalso approx (0.2, #x fitGauss, 25.3) andalso approx (0.2, #y fitGauss, 28.7)
        andalso approxRel (0.05, 0.0, #flux fitGauss, 5000.0)
        andalso #converged fitMoff
        andalso approx (0.2, #x fitMoff, 20.4) andalso approx (0.2, #y fitMoff, 19.6));
      check ("buildEpsf, evalEpsf, fitEpsfGroup, and sourcesToFitsTable",
        eVal0 > 0.0 andalso Vector.length grpFits = 2
        andalso Vector.all #converged grpFits
        andalso FitsTable.nrows photTbl = Vector.length segSrcs);

      (* Audit regressions: estimateBackground huge box/filter clamping, daoStarFind huge fwhm limit,
         aperturePhotometry huge coords/radius/Subpixel guard, multi-pair deblend stamp advance *)
      let
        val smallImg = AstroIo.fitsArrayToImage2d (
          FitsArray.fromReals2d {width = 16, height = 16, bitpix = FitsArray.F64} (fn _ => 42.0))
        val bgHugeBox = AstroPhot.estimateBackground {
          boxWidth = 1000000, boxHeight = 1000000,
          filterWidth = 1000000, filterHeight = 1000000,
          sigmaClip = 3.0, maxIters = 3
        } {image = smallImg, maskOpt = NONE}
        val apExtreme = AstroPhot.aperturePhotometry {mode = AstroPhot.Exact, annulusOpt = NONE} {
          image = AstroIo.fitsArrayToImage2d ones,
          errorOpt = NONE,
          maskOpt = NONE,
          apertures = Vector.fromList [
            AstroPhot.CircleAp {x = 1.0e100, y = 1.0e100, r = 3.0},
            AstroPhot.CircleAp {x = 0.0, y = 0.0, r = 1.0e9}
          ]
        }
        val twoPairs = [
          (20.0, 20.0, 4000.0, 2.0), (25.5, 20.0, 3500.0, 2.0),
          (60.0, 60.0, 4000.0, 2.0), (65.5, 60.0, 3500.0, 2.0)
        ]
        val twoPairImg = AstroIo.fitsArrayToImage2d (
          FitsArray.fromReals2d {width = 88, height = 88, bitpix = FitsArray.F64} (fn (x, y) =>
            let val fx = Real.fromInt x val fy = Real.fromInt y in
              List.foldl (fn ((sx, sy, fl, sigma), acc) =>
                let val d2 = (fx - sx) * (fx - sx) + (fy - sy) * (fy - sy)
                in acc + (fl / (2.0 * Math.pi * sigma * sigma)) * Math.exp (~0.5 * d2 / (sigma * sigma)) end)
                0.0 twoPairs
            end))
        val {sources = twoPairSrcs, ...} = AstroPhot.detectSources {
          threshold = 8.0, minArea = 5, connectivity = 8,
          deblendLevels = 32, deblendContrast = 0.005, limits = AstroLimits.default
        } {image = twoPairImg, rmsOpt = NONE, maskOpt = NONE}
      in
        check ("estimateBackground clamps huge box/filter dimensions without Overflow/OOM",
          approx (1.0e~9, #globalBack bgHugeBox, 42.0));
        check ("aperturePhotometry handles extreme off-image and huge-radius apertures without Overflow",
          approx (1.0e~12, #flux (Vector.sub (apExtreme, 0)), 0.0)
          andalso approx (1.0e~6, #area (Vector.sub (apExtreme, 1)), 1600.0));
        check ("detectSources deblends two distinct blended pairs without stamp collision",
          Vector.length twoPairSrcs = 4);
        Expect.raises ("daoStarFind rejects huge fwhm=1e10 with LimitExceeded",
          isAstroErr AstroError.LimitExceeded,
          fn () => AstroPhot.daoStarFind {
            fwhm = 1.0e10, threshold = 10.0, sharpLo = 0.1, sharpHi = 1.5,
            roundLo = ~1.0, roundHi = 1.0, excludeBorder = true, limits = AstroLimits.default
          } {image = smallImg, maskOpt = NONE});
        Expect.raises ("aperturePhotometry rejects Subpixel 1000 with InvalidArgument",
          isAstroErr AstroError.InvalidArgument,
          fn () => AstroPhot.aperturePhotometry {mode = AstroPhot.Subpixel 1000, annulusOpt = NONE} {
            image = smallImg, errorOpt = NONE, maskOpt = NONE,
            apertures = Vector.fromList [AstroPhot.CircleAp {x = 8.0, y = 8.0, r = 2.0}]
          })
      end
    end

  (* ---- AstroSolve ---- *)

  fun loadBrightStarsTsv (path : string) : AstroSolve.catalog_star vector =
    let
      val ins = TextIO.openIn path
      fun loop acc =
        case TextIO.inputLine ins of
          NONE => (TextIO.closeIn ins; Vector.fromList (List.rev acc))
        | SOME line =>
            let
              val trimmed = Substring.string (Substring.dropr (fn c => c = #"\n" orelse c = #"\r") (Substring.full line))
            in
              if trimmed = "" orelse String.isPrefix "hr_id" trimmed then loop acc
              else
                case String.tokens (fn c => c = #"\t") trimmed of
                  [idS, raS, decS, magS] =>
                    let
                      val st : AstroSolve.catalog_star = {
                        id = Int64.fromInt (Option.valOf (Int.fromString idS)),
                        raDeg = Option.valOf (Real.fromString raS),
                        decDeg = Option.valOf (Real.fromString decS),
                        mag = Option.valOf (Real.fromString magS)
                      }
                    in
                      loop (st :: acc)
                    end
                | _ => loop acc
            end
    in
      loop []
    end

  fun makeSyntheticAstrometryNetFits (stars : AstroSolve.catalog_star vector,
                                      quads : (int * int * int * int) list,
                                      codes : (real * real * real * real) list) : Word8Vector.vector =
    let
      val nStars = Vector.length stars
      val starTbl = FitsTable.fromColumns [
        {spec = colSpec ("ID", FitsTable.ColInt64, FitsTable.Fixed 1, NONE),
         cells = Vector.tabulate (nStars, fn i => FitsTable.Int64Cell (Vector.fromList [#id (Vector.sub (stars, i))]))},
        {spec = colSpec ("RA", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE),
         cells = Vector.tabulate (nStars, fn i => FitsTable.Float64Cell (Vector.fromList [#raDeg (Vector.sub (stars, i))]))},
        {spec = colSpec ("DEC", FitsTable.ColFloat64, FitsTable.Fixed 1, NONE),
         cells = Vector.tabulate (nStars, fn i => FitsTable.Float64Cell (Vector.fromList [#decDeg (Vector.sub (stars, i))]))},
        {spec = colSpec ("MAG", FitsTable.ColFloat32, FitsTable.Fixed 1, NONE),
         cells = Vector.tabulate (nStars, fn i => FitsTable.Float32Cell (Vector.fromList [#mag (Vector.sub (stars, i))]))}
      ]
      val quadTbl = FitsTable.fromColumns [
        {spec = colSpec ("STARS", FitsTable.ColInt32, FitsTable.Fixed 4, NONE),
         cells = Vector.fromList (List.map (fn (a, b, c, d) =>
           FitsTable.Int32Cell (Vector.fromList (List.map Int32.fromInt [a, b, c, d]))) quads)}
      ]
      val codeTbl = FitsTable.fromColumns [
        {spec = colSpec ("CODES", FitsTable.ColFloat64, FitsTable.Fixed 4, NONE),
         cells = Vector.fromList (List.map (fn (c0, c1, c2, c3) =>
           FitsTable.Float64Cell (Vector.fromList [c0, c1, c2, c3])) codes)}
      ]
      val priHdr =
        Fits.setCard (
          Fits.setCard (
            Fits.setCard (Fits.emptyHeader, "HEALPIX", Fits.ValInt 0, NONE),
            "SCALE_LO", Fits.ValReal 60.0, NONE),
          "SCALE_HI", Fits.ValReal 1800.0, NONE)
      val doc = Vector.fromList [
        Fits.primaryHdu (priHdr, NONE),
        Fits.binTableHdu (SOME "STARS", Fits.emptyHeader, starTbl),
        Fits.binTableHdu (SOME "QUADS", Fits.emptyHeader, quadTbl),
        Fits.binTableHdu (SOME "CODES", Fits.emptyHeader, codeTbl)
      ]
    in
      Fits.writeBytes Fits.defaultWriteOptions doc
    end

  fun testAstroSolve () =
    let
      val bright = loadBrightStarsTsv "tests/lib/astro/fixtures/bright_stars.tsv"
      val buildCfg : AstroSolve.build_config = {
        name = "bright-wide",
        healpixNside = 2,
        scaleLoArcmin = 120.0,
        scaleHiArcmin = 1800.0,
        maxStarsPerCell = 40,
        maxQuadsPerCell = 80,
        limits = AstroLimits.default
      }
      val idx = AstroSolve.buildIndex buildCfg bright
      val (sink, getBytes) = ByteSink.toBytes ()
      val () = AstroIo.writeQuadIndex (idx, sink)
      val idxBytes = getBytes ()
      val idxBack = AstroIo.readQuadIndex AstroLimits.default (ByteSource.fromBytes idxBytes)
      val info = AstroSolve.indexInfo idxBack

      val ctx = AstroFrame.defaultObsContext AstroTime.j2000TT

      (* Test 1: Wide field around Orion (RA ~ 83 deg, Dec ~ 0 deg) with rotation + SIP distortion *)
      val sip : Wcs.sip_distortion = {
        aOrder = 2, bOrder = 2,
        aCoeffs = [(2, 0, 1.0e~5), (0, 2, ~1.0e~5)],
        bCoeffs = [(1, 1, 1.0e~5)],
        apOrder = NONE, bpOrder = NONE, apCoeffs = [], bpCoeffs = []
      }
      val angle = 37.0 * AstroConst.degToRad
      val scale = 0.2 (* deg/pix = 720 arcsec/pix -> 200x200 = 40x40 deg wide field *)
      val cdRot = (
        (~scale * Math.cos angle, scale * Math.sin angle),
        (scale * Math.sin angle, scale * Math.cos angle)
      )
      val trueWcsRot = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (100.0, 100.0),
        crvalDeg = (83.0, 0.0),
        cdMatrix = cdRot,
        distortion = Wcs.Sip sip
      }
      val imgStarsRot =
        let
          fun collect (i, acc) =
            if i >= Vector.length bright then Vector.fromList (List.rev acc)
            else
              let
                val st = Vector.sub (bright, i)
                val coord = AstroFrame.icrsDeg (#raDeg st, #decDeg st)
              in
                if AstroConst.toDeg (AstroFrame.separation (AstroFrame.icrsDeg (83.0, 0.0), coord)) < 18.0 then
                  let
                    val (px, py) = Wcs.skyToPix Wcs.ZeroBased ctx trueWcsRot coord
                  in
                    if px >= 5.0 andalso px <= 195.0 andalso py >= 5.0 andalso py <= 195.0 then
                      let
                        val flux = Math.pow (10.0, ~0.4 * (#mag st - 5.0))
                        val s : AstroSolve.image_star = {x = px, y = py, flux = flux}
                      in
                        collect (i + 1, s :: acc)
                      end
                    else collect (i + 1, acc)
                  end
                else collect (i + 1, acc)
              end
        in
          collect (0, [])
        end

      val solveCfgRot : AstroSolve.solve_config = {
        imageWidth = 200,
        imageHeight = 200,
        scaleLoArcsecPix = SOME 500.0,
        scaleHiArcsecPix = SOME 900.0,
        centerHintOpt = NONE,
        sipOrder = SOME 2,
        matchTolPix = 3.0,
        logOddsThreshold = 15.0,
        maxImageStars = 80,
        enableTriangleFallback = true,
        limits = AstroLimits.default
      }
      val (resRotOpt, rng1) = AstroSolve.solve solveCfgRot {
        indexes = [idxBack],
        stars = imgStarsRot,
        rng = Random.fromSeed 0w2026
      }

      (* Test 2: Parity-flipped field solve *)
      val cdFlip = ((scale, 0.0), (0.0, scale)) (* det > 0 -> flipped relative to standard E-left N-up *)
      val trueWcsFlip = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (100.0, 100.0),
        crvalDeg = (83.0, 0.0),
        cdMatrix = cdFlip,
        distortion = Wcs.NoDistortion
      }
      val imgStarsFlip =
        Vector.map (fn st =>
          let
            val (px, py) = Wcs.skyToPix Wcs.ZeroBased ctx trueWcsFlip (AstroFrame.icrsDeg (#raDeg st, #decDeg st))
          in
            {x = px, y = py, flux = Math.pow (10.0, ~0.4 * (#mag st - 5.0))} : AstroSolve.image_star
          end)
          (Vector.fromList (List.filter (fn st =>
            AstroConst.toDeg (AstroFrame.separation (AstroFrame.icrsDeg (83.0, 0.0), AstroFrame.icrsDeg (#raDeg st, #decDeg st))) < 18.0)
            (List.tabulate (Vector.length bright, fn i => Vector.sub (bright, i)))))
      val (resFlipOpt, rng2) = AstroSolve.solve solveCfgRot {
        indexes = [idxBack],
        stars = imgStarsFlip,
        rng = rng1
      }

      (* Test 3: End-to-end synthetic image -> daoStarFind -> solveFromPhotSources *)
      val wImg = 200
      val hImg = 200
      val cdSmall = ((~0.2, 0.0), (0.0, 0.2)) (* 40x40 deg field *)
      val wcsPhot = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (100.0, 100.0),
        crvalDeg = (83.0, 0.0),
        cdMatrix = cdSmall,
        distortion = Wcs.NoDistortion
      }
      val fieldStars = List.filter (fn st =>
        let
          val coord = AstroFrame.icrsDeg (#raDeg st, #decDeg st)
        in
          if AstroConst.toDeg (AstroFrame.separation (AstroFrame.icrsDeg (83.0, 0.0), coord)) >= 25.0 then false
          else
            let val (px, py) = Wcs.skyToPix Wcs.ZeroBased ctx wcsPhot coord
            in px >= 12.0 andalso px <= 188.0 andalso py >= 12.0 andalso py <= 188.0 end
        end)
        (List.tabulate (Vector.length bright, fn i => Vector.sub (bright, i)))
      val fieldPixels = List.map (fn st =>
        let val (px, py) = Wcs.skyToPix Wcs.ZeroBased ctx wcsPhot (AstroFrame.icrsDeg (#raDeg st, #decDeg st))
        in (px, py, 2000.0 * Math.pow (10.0, ~0.4 * (#mag st - 3.0))) end) fieldStars
      val skyImg = FitsArray.fromReals2d {width = wImg, height = hImg, bitpix = FitsArray.F64} (fn (x, y) =>
        let
          val fx = Real.fromInt x
          val fy = Real.fromInt y
        in
          List.foldl (fn ((sx, sy, fl), acc) =>
            let val d2 = (fx - sx) * (fx - sx) + (fy - sy) * (fy - sy)
            in if d2 > 64.0 then acc else acc + (fl / (2.0 * Math.pi * 1.6 * 1.6)) * Math.exp (~0.5 * d2 / (1.6 * 1.6)) end)
            0.0 fieldPixels
        end)
      val daoFound = AstroPhot.daoStarFind {
        fwhm = 3.8, threshold = 10.0, sharpLo = 0.1, sharpHi = 1.5,
        roundLo = ~1.0, roundHi = 1.0, excludeBorder = true, limits = AstroLimits.default
      } {image = AstroIo.fitsArrayToImage2d skyImg, maskOpt = NONE}
      val (resPhotOpt, _) = AstroSolve.solveFromPhotSources {
        imageWidth = wImg, imageHeight = hImg,
        scaleLoArcsecPix = SOME 500.0, scaleHiArcsecPix = SOME 900.0,
        centerHintOpt = NONE, sipOrder = NONE,
        matchTolPix = 3.0, logOddsThreshold = 15.0,
        maxImageStars = 60, enableTriangleFallback = true,
        limits = AstroLimits.default
      } {indexes = [idxBack], sources = daoFound, rng = rng2}

      (* Test 4: solveTriangleInMemory + synthetic astrometry.net reader *)
      val triCat = Vector.tabulate (12, fn i =>
        let
          val st = Vector.sub (bright, i)
        in
          st
        end)
      val localStars = Vector.fromList (List.take (fieldStars, Int.min (12, List.length fieldStars)))
      val localImgStars = Vector.map (fn st =>
        let val (px, py) = Wcs.skyToPix Wcs.ZeroBased ctx wcsPhot (AstroFrame.icrsDeg (#raDeg st, #decDeg st))
        in {x = px, y = py, flux = Math.pow (10.0, ~0.4 * (#mag st - 3.0))} : AstroSolve.image_star end) localStars
      val triResOpt = AstroSolve.solveTriangleInMemory {
        imageWidth = wImg, imageHeight = hImg,
        scaleLoArcsecPix = SOME 500.0, scaleHiArcsecPix = SOME 900.0,
        centerHintOpt = NONE, sipOrder = NONE,
        matchTolPix = 2.5, logOddsThreshold = 10.0,
        maxImageStars = 40, enableTriangleFallback = true,
        limits = AstroLimits.default
      } {catalog = localStars, stars = localImgStars}

      (* Synthetic astrometry.net index reader check *)
      val synStarSubset = Vector.tabulate (6, fn i => Vector.sub (localStars, i))
      val synQuads = [(0, 1, 2, 3), (0, 2, 4, 5)]
      val synCodes = [(0.3, 0.4, 0.6, 0.7), (0.2, 0.5, 0.4, 0.8)]
      val anetBytes = makeSyntheticAstrometryNetFits (synStarSubset, synQuads, synCodes)
      val anetIdx = AstroIo.readAstrometryNetIndex AstroLimits.default (ByteSource.fromBytes anetBytes)
      val anetInfo = AstroSolve.indexInfo anetIdx
      val _ = ignore triCat
    in
      check ("bright_stars.tsv loaded and quad index built + FITS round-tripped",
        Vector.length bright > 1400
        andalso #starCount info = Vector.length bright
        andalso #quadCount info > 100
        andalso #format info = "rune-quad-v1");
      check ("blind solve on rotated + SIP-distorted wide field",
        case resRotOpt of
          SOME res =>
            #logOdds res >= 15.0
            andalso Vector.length (#matchedStars res) >= 6
            andalso approx (30.0, #pixelScaleArcsec res, 720.0)
            andalso AstroConst.toDeg (AstroFrame.separation (
              Wcs.pixToSky Wcs.ZeroBased (#wcs res) (100.0, 100.0),
              AstroFrame.icrsDeg (83.0, 0.0))) < 0.5
        | NONE => false);
      check ("blind solve detects parity flip",
        case resFlipOpt of
          SOME res => #parityFlipped res andalso #logOdds res >= 15.0
        | NONE => false);
      check ("solveFromPhotSources end-to-end from daoStarFind detections",
        case resPhotOpt of
          SOME res => #logOdds res >= 15.0 andalso Vector.length (#matchedStars res) >= 5
        | NONE => false);
      (case triResOpt of
         SOME res => (
           check ("solveTriangleInMemory matched >= 4", Vector.length (#matchedStars res) >= 4);
           check ("solveTriangleInMemory rmsArcsec=" ^ Real.toString (#rmsArcsec res), #rmsArcsec res < 720.0)
         )
       | NONE => Expect.fail "solveTriangleInMemory returned NONE");
      check ("readAstrometryNetIndex parses synthetic astrometry.net FITS index",
        #format anetInfo = "astrometry.net"
        andalso #starCount anetInfo = 6
        andalso #quadCount anetInfo = 2);

      (* Audit regressions: polar plate solve near Dec=89.5 (fitFastTan tangent basis rotation),
         fromRawIndex / makeSkyQuadCode / centerHintOpt validation *)
      let
        val poleWcs = Wcs.makeCelestialTan {
          frame = AstroFrame.ICRS,
          crpix = (100.0, 100.0),
          crvalDeg = (90.0, 89.5),
          cdMatrix = ((~0.2, 0.0), (0.0, 0.2)),
          distortion = Wcs.NoDistortion
        }
        val poleStars =
          let
            fun collect (i, acc) =
              if i >= Vector.length bright then Vector.fromList (List.rev acc)
              else
                let
                  val st = Vector.sub (bright, i)
                  val coord = AstroFrame.icrsDeg (#raDeg st, #decDeg st)
                in
                  if AstroConst.toDeg (AstroFrame.separation (AstroFrame.icrsDeg (90.0, 89.5), coord)) < 18.0 then
                    let val (px, py) = Wcs.skyToPix Wcs.ZeroBased ctx poleWcs coord in
                      if px >= 5.0 andalso px <= 195.0 andalso py >= 5.0 andalso py <= 195.0 then
                        collect (i + 1, {x = px, y = py, flux = Math.pow (10.0, ~0.4 * (#mag st - 5.0))} :: acc)
                      else collect (i + 1, acc)
                    end
                  else collect (i + 1, acc)
                end
          in
            collect (0, [])
          end
        val (poleResOpt, _) = AstroSolve.solve {
          imageWidth = 200, imageHeight = 200,
          scaleLoArcsecPix = SOME 500.0, scaleHiArcsecPix = SOME 900.0,
          centerHintOpt = NONE, sipOrder = NONE,
          matchTolPix = 3.0, logOddsThreshold = 12.0,
          maxImageStars = 80, enableTriangleFallback = true,
          limits = AstroLimits.default
        } {indexes = [idxBack], stars = poleStars, rng = Random.fromSeed 0w77}
        val unit3 = Vector.fromList [1.0, 0.0, 0.0, 0.0]
        val dupQuad = AstroSolve.makeSkyQuadCode {
          ux = unit3, uy = unit3, uz = unit3,
          s0 = 0, s1 = 0, s2 = 1, s3 = 2,
          scaleLoRad = 0.0, scaleHiRad = 1.0
        }
        val badQuad : AstroSolve.raw_quad = {
          iA = 0, iB = 1, iC = 2, iD = 99,
          c0 = 0.2, c1 = 0.3, c2 = 0.4, c3 = 0.5,
          scaleRad = 0.1, mx = 1.0, my = 0.0, mz = 0.0
        }
        val badInfo : AstroSolve.index_info = {
          name = "bad", format = "rune-quad-v1", healpixNside = 1,
          scaleLoArcmin = 1.0, scaleHiArcmin = 10.0,
          starCount = 1, quadCount = 1
        }
      in
        check ("blind plate solve succeeds directly at North Celestial Pole Dec=89.5",
          case poleResOpt of
            SOME res =>
              #logOdds res >= 12.0
              andalso AstroConst.toDeg (AstroFrame.separation (
                Wcs.pixToSky Wcs.ZeroBased (#wcs res) (100.0, 100.0),
                AstroFrame.icrsDeg (90.0, 89.5))) < 0.5
          | NONE => false);
        check ("makeSkyQuadCode returns NONE for duplicate star indices",
          not (Option.isSome dupQuad));
        Expect.raises ("makeSkyQuadCode rejects out-of-bounds star index",
          isAstroErr AstroError.InvalidArgument,
          fn () => AstroSolve.makeSkyQuadCode {
            ux = unit3, uy = unit3, uz = unit3,
            s0 = 0, s1 = 1, s2 = 2, s3 = 9,
            scaleLoRad = 0.0, scaleHiRad = 1.0
          });
        Expect.raises ("fromRawIndex rejects out-of-bounds quad star index",
          isAstroErr AstroError.InvalidArgument,
          fn () => AstroSolve.fromRawIndex {
            info = badInfo,
            stars = Vector.fromList [{id = Int64.fromInt 1, raDeg = 0.0, decDeg = 0.0, mag = 5.0}],
            quads = Vector.fromList [badQuad]
          });
        Expect.raises ("solve rejects negative centerHintOpt radius",
          isAstroErr AstroError.InvalidArgument,
          fn () => AstroSolve.solve {
            imageWidth = 200, imageHeight = 200,
            scaleLoArcsecPix = NONE, scaleHiArcsecPix = NONE,
            centerHintOpt = SOME {center = AstroFrame.icrsDeg (0.0, 0.0), radius = AstroConst.deg ~5.0},
            sipOrder = NONE, matchTolPix = 2.5, logOddsThreshold = 15.0,
            maxImageStars = 40, enableTriangleFallback = false,
            limits = AstroLimits.default
          } {indexes = [idxBack], stars = poleStars, rng = Random.fromSeed 0w1})
      end
    end

  fun testVoIoAuditRegressions () =
    let
      (* 1. VOTable TABLEDATA parses 1.e5 / 1.5D-3 / .25e+2 and rejects trailing junk *)
      val sciVoXml = String.concatWith "\n" [
        "<VOTABLE version=\"1.4\" xmlns=\"http://www.ivoa.net/xml/VOTable/v1.4\">",
        "  <RESOURCE><TABLE name=\"SCI\">",
        "    <FIELD name=\"A\" datatype=\"double\"/>",
        "    <FIELD name=\"B\" datatype=\"double\"/>",
        "    <FIELD name=\"C\" datatype=\"double\"/>",
        "    <DATA><TABLEDATA>",
        "      <TR><TD>1.e5</TD><TD>1.5D-3</TD><TD>.25e+2</TD></TR>",
        "    </TABLEDATA></DATA>",
        "  </TABLE></RESOURCE>",
        "</VOTABLE>"
      ]
      val sciVo = AstroVo.parseVotableString AstroLimits.default sciVoXml
      val sciTbl = #data (List.hd (#tables sciVo))
      val sciA = FitsTable.getReals (sciTbl, "A")
      val sciB = FitsTable.getReals (sciTbl, "B")
      val sciC = FitsTable.getReals (sciTbl, "C")

      val badVoJunkXml = String.concatWith "\n" [
        "<VOTABLE version=\"1.4\"><RESOURCE><TABLE>",
        "  <FIELD name=\"X\" datatype=\"double\"/>",
        "  <DATA><TABLEDATA><TR><TD>12.3abc</TD></TR></TABLEDATA></DATA>",
        "</TABLE></RESOURCE></VOTABLE>"
      ]

      (* 2. VOTable maxElements enforcement on TABLEDATA and BINARY bit expansion *)
      val tinyElemLim : AstroLimits.t = {
        maxFileBytes = #maxFileBytes AstroLimits.default,
        maxHeaderCards = #maxHeaderCards AstroLimits.default,
        maxHdus = #maxHdus AstroLimits.default,
        maxAxes = #maxAxes AstroLimits.default,
        maxElements = 64,
        maxHeapBytes = #maxHeapBytes AstroLimits.default,
        maxTileBytes = #maxTileBytes AstroLimits.default,
        maxTableRows = #maxTableRows AstroLimits.default,
        maxTableCols = #maxTableCols AstroLimits.default,
        maxSpkSegments = #maxSpkSegments AstroLimits.default,
        maxMocRanges = #maxMocRanges AstroLimits.default,
        maxSources = #maxSources AstroLimits.default,
        maxXmlDepth = #maxXmlDepth AstroLimits.default
      }
      val bitBombVoXml = String.concatWith "\n" [
        "<VOTABLE version=\"1.4\"><RESOURCE><TABLE>",
        "  <FIELD name=\"BITS\" datatype=\"bit\" arraysize=\"128\"/>",
        "  <DATA><BINARY><STREAM encoding=\"base64\">AAAAAAAAAAAAAAAAAAAAAA==</STREAM></BINARY></DATA>",
        "</TABLE></RESOURCE></VOTABLE>"
      ]

      (* 3. toVotableXml rejects mismatched field datatype vs FitsTable schema *)
      val mismatchTbl = FitsTable.fromColumns [
        {spec = colSpec ("X", FitsTable.ColInt32, FitsTable.Fixed 1, NONE),
         cells = Vector.fromList [FitsTable.Int32Cell (Vector.fromList [Int32.fromInt 1])]}
      ]
      val mismatchDoc : AstroVo.votable_doc = {
        version = "1.4",
        description = NONE,
        tables = [{
          id = NONE, name = SOME "MISMATCH", description = NONE,
          fields = [{
            id = NONE, name = "X", datatypeName = "double",
            arraysize = NONE, unit = NONE, ucd = NONE, utype = NONE, xtype = NONE, description = NONE
          }],
          coosys = [],
          data = mismatchTbl
        }]
      }

      (* 4. fromFitsTable VarArray32 0 with TDIM=[3,4] emits "3x4x*" *)
      val varTdimTbl = FitsTable.empty [{
        name = "ARR",
        colType = FitsTable.ColFloat32,
        repeat = FitsTable.VarArray32 0,
        tdim = SOME [3, 4],
        unit = NONE, tscale = NONE, tzero = NONE, tnull = NONE, tdisp = NONE, comment = NONE
      }]
      val varTdimVo = AstroVo.fromFitsTable {name = SOME "VT", coosys = [], table = varTdimTbl}

      (* 5. DS9 multi-statement global + coordSys preservation + quoted paren text + bad unit/NaN rejection *)
      val ds9Multi = AstroVo.parseDs9Regions (String.concatWith "\n" [
        "global color=green; circle(180.0, 30.0, 1.e-1d)",
        "image",
        "global color=red",
        "text(10, 20, \"NGC 1234 (core)\")"
      ])
      val rMulti0 = List.nth (ds9Multi, 0)
      val rMulti1 = List.nth (ds9Multi, 1)

      (* 6. CRTF deeply nested brackets (>64) rejected cleanly *)
      val deepCrtf = "circle" ^ CharVector.tabulate (80, fn _ => #"[") ^ "0,0" ^ CharVector.tabulate (80, fn _ => #"]")

      (* 7. Spherical KD-tree & region boundary guards *)
      val nanVal = 0.0 / 0.0
      val validPt = AstroFrame.icrsDeg (10.0, 20.0)
      val smallIdx = AstroVo.buildSkyIndex (Vector.fromList [(validPt, 0)])

      (* 8. AstroIo.segMapToFitsArray bounds check & readAstrometryNetIndex under AstroLimits.unlimited *)
      val badSeg : AstroPhot.seg_map = {width = 4, height = 4, data = Vector.fromList [0, 1, 2]}
      val bright = loadBrightStarsTsv "tests/lib/astro/fixtures/bright_stars.tsv"
      val synStars = Vector.tabulate (6, fn i => Vector.sub (bright, i))
      val anetBytes = makeSyntheticAstrometryNetFits (
        synStars, [(0, 1, 2, 3), (0, 2, 4, 5)], [(0.3, 0.4, 0.6, 0.7), (0.2, 0.5, 0.4, 0.8)])
      val anetUnlim = AstroIo.readAstrometryNetIndex AstroLimits.unlimited (ByteSource.fromBytes anetBytes)
    in
      check ("VOTable TABLEDATA parses 1.e5, 1.5D-3, .25e+2 accurately",
        (case Vector.sub (sciA, 0) of SOME v => approx (1.0e~6, v, 1.0e5) | NONE => false)
        andalso (case Vector.sub (sciB, 0) of SOME v => approx (1.0e~12, v, 1.5e~3) | NONE => false)
        andalso (case Vector.sub (sciC, 0) of SOME v => approx (1.0e~9, v, 25.0) | NONE => false));
      Expect.raises ("VOTable TABLEDATA rejects trailing junk 12.3abc",
        isAstroErr AstroError.FormatError,
        fn () => AstroVo.parseVotableString AstroLimits.default badVoJunkXml);
      Expect.raises ("VOTable BINARY bit expansion bomb rejected by maxElements",
        isAstroErr AstroError.LimitExceeded,
        fn () => AstroVo.parseVotableString tinyElemLim bitBombVoXml);
      Expect.raises ("toVotableXml rejects mismatched field datatype vs FitsTable column",
        isAstroErr AstroError.InvalidArgument,
        fn () => AstroVo.toVotableXml AstroVo.VoBinary mismatchDoc);
      check ("fromFitsTable VarArray32 0 with TDIM=[3,4] emits 3x4x*",
        #arraysize (List.hd (#fields varTdimVo)) = SOME "3x4x*");
      check ("DS9 multi-stmt global, coordSys preservation, 1.e-1d, and quoted paren text",
        List.length ds9Multi = 2
        andalso #color rMulti0 = SOME "green"
        andalso (case #shape rMulti0 of AstroVo.RegCircle {radius, ...} => approx (1.0e~12, radius, 0.1) | _ => false)
        andalso (case #coordSys rMulti1 of AstroVo.RegionPixel => true | _ => false)
        andalso #color rMulti1 = SOME "red"
        andalso (case #shape rMulti1 of AstroVo.RegText {label, ...} => label = "NGC 1234 (core)" | _ => false));
      Expect.raises ("DS9 rejects unknown unit suffix 10mas with FormatError",
        isAstroErr AstroError.FormatError,
        fn () => AstroVo.parseDs9Regions "icrs\ncircle(10, 20, 10mas)\n");
      Expect.raises ("DS9 rejects NaN radius with FormatError",
        isAstroErr AstroError.FormatError,
        fn () => AstroVo.parseDs9Regions "image\ncircle(10, 20, NaN)\n");
      Expect.raises ("CRTF rejects deep bracket nesting (>64) with FormatError",
        isAstroErr AstroError.FormatError,
        fn () => AstroVo.parseCrtfRegions deepCrtf);
      Expect.raises ("coneSearch rejects negative radius with InvalidArgument",
        isAstroErr AstroError.InvalidArgument,
        fn () => AstroVo.coneSearch smallIdx {center = validPt, radius = AstroConst.deg ~1.0});
      Expect.raises ("crossMatch rejects negative maxSep with InvalidArgument",
        isAstroErr AstroError.InvalidArgument,
        fn () => AstroVo.crossMatch {
          catA = Vector.fromList [validPt], catB = Vector.fromList [validPt],
          maxSep = AstroConst.deg ~0.1
        });
      Expect.raises ("regionContainsPixel rejects NaN coordinates with InvalidArgument",
        isAstroErr AstroError.InvalidArgument,
        fn () => AstroVo.regionContainsPixel (NONE, rMulti1) (nanVal, 10.0));
      Expect.raises ("AstroIo.segMapToFitsArray rejects mismatched width*height vs data length",
        isAstroErr AstroError.InvalidArgument,
        fn () => AstroIo.segMapToFitsArray badSeg);
      check ("AstroIo.readAstrometryNetIndex works under AstroLimits.unlimited without Int overflow",
        #quadCount (AstroSolve.indexInfo anetUnlim) = 2)
    end

  val tests =
    Test.describe "astro/vo_phot_solve"
      [Test.it "votable-and-regions" (fn () => wrapDiag testVotableAndRegions),
       Test.it "vo-io-audit-regressions" (fn () => wrapDiag testVoIoAuditRegressions),
       Test.it "prop-kdtree-vs-vincenty" propSkyKdTreeVsBruteForce,
       Test.it "phot-bg-dao-seg-ap-psf-epsf" (fn () => wrapDiag testAstroPhot),
       Test.it "solve-bright-stars-sip-flip-phot-anet" (fn () => wrapDiag testAstroSolve)]
end

structure AstroVoPhotSolveTestsMain =
  Main (struct val name = "astro/vo_phot_solve" val tests = AstroVoPhotSolveTests.tests end)
val () = AstroVoPhotSolveTestsMain.main ()
