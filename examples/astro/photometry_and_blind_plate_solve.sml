(* Standalone Rune-only example: End-to-end observatory reduction pipeline.
   Loads bright_stars.tsv, synthesizes a rotated + SIP-distorted 320x240 star
   field with uneven sky gradient & noise, estimates/subtracts SEP background,
   runs DAOStarFind + deblended segmentation, exact analytical aperture
   photometry + empirical ePSF group fitting, builds a HEALPix 4-star quad
   index and blind-solves the field, exports VOTable 1.4 + Rel.t skyJoin, and
   renders an annotated WCS finder chart to PNG and SVG.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure PhotometryAndBlindPlateSolveExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("photometry_and_blind_plate_solve failed: " ^ msg)

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun trimStr s =
    let
      fun ws c = c = #" " orelse c = #"\t" orelse c = #"\r" orelse c = #"\n"
      val n = String.size s
      fun lo i = if i < n andalso ws (String.sub (s, i)) then lo (i + 1) else i
      val i0 = lo 0
      fun hi i = if i > i0 andalso ws (String.sub (s, i - 1)) then hi (i - 1) else i
      val i1 = hi n
    in
      String.substring (s, i0, i1 - i0)
    end

  fun loadBrightStars () : AstroSolve.catalog_star vector * bool =
    let
      val candidates = [
        "tests/lib/astro/fixtures/bright_stars.tsv",
        "../tests/lib/astro/fixtures/bright_stars.tsv",
        "../../tests/lib/astro/fixtures/bright_stars.tsv"
      ]
      fun tryOpen [] = NONE
        | tryOpen (p :: rest) =
            (SOME (TextIO.openIn p) handle IO.Io _ => tryOpen rest)
      fun parseLines (ins, acc) =
        case TextIO.inputLine ins of
          NONE => Vector.fromList (List.rev acc)
        | SOME ln =>
            let
              val t = trimStr ln
            in
              if t = "" orelse String.isPrefix "hr_id" t then parseLines (ins, acc)
              else
                case String.tokens (fn c => c = #"\t") t of
                  [idS, raS, decS, magS] =>
                    (case (Int.fromString idS, Real.fromString raS,
                           Real.fromString decS, Real.fromString magS) of
                       (SOME idV, SOME raV, SOME decV, SOME magV) =>
                         let
                           val cs : AstroSolve.catalog_star = {
                             id = Int64.fromInt idV,
                             raDeg = raV,
                             decDeg = decV,
                             mag = magV
                           }
                         in
                           parseLines (ins, cs :: acc)
                         end
                     | _ => parseLines (ins, acc))
                | _ => parseLines (ins, acc)
            end
    in
      case tryOpen candidates of
        SOME ins =>
          let
            val v = parseLines (ins, []) handle ex => (TextIO.closeIn ins; raise ex)
            val () = TextIO.closeIn ins
          in
            (v, true)
          end
      | NONE =>
          (* Fallback subset of Orion bright stars if executed outside repo tree. *)
          (Vector.fromList [
             {id = 1543, raDeg = 72.4600, decDeg = 6.9614, mag = 3.19},
             {id = 1552, raDeg = 72.8017, decDeg = 5.6050, mag = 3.69},
             {id = 1567, raDeg = 73.5629, decDeg = 2.4406, mag = 3.72},
             {id = 1666, raDeg = 76.9625, decDeg = ~5.0864, mag = 2.79},
             {id = 1713, raDeg = 78.6346, decDeg = ~8.2017, mag = 0.12},
             {id = 1735, raDeg = 79.4017, decDeg = ~6.8444, mag = 3.60},
             {id = 1788, raDeg = 81.1192, decDeg = ~2.3969, mag = 3.36},
             {id = 1790, raDeg = 81.2829, decDeg = 6.3497, mag = 1.64},
             {id = 1839, raDeg = 82.6963, decDeg = 5.9481, mag = 4.20},
             {id = 1852, raDeg = 83.0017, decDeg = ~0.2992, mag = 2.23},
             {id = 1879, raDeg = 83.7846, decDeg = 9.9342, mag = 3.54},
             {id = 1899, raDeg = 83.8583, decDeg = ~5.9100, mag = 2.77},
             {id = 1903, raDeg = 84.0533, decDeg = ~1.2019, mag = 1.70},
             {id = 1931, raDeg = 84.6867, decDeg = ~2.6000, mag = 3.81},
             {id = 1948, raDeg = 85.1896, decDeg = ~1.9428, mag = 2.05},
             {id = 2004, raDeg = 86.9392, decDeg = ~9.6697, mag = 2.06},
             {id = 2061, raDeg = 88.7929, decDeg = 7.4069, mag = 0.50}
           ],
           false)
    end

  fun runExample (outOpt : string option) : unit =
    let
      val (catalogStars, loadedTsv) = loadBrightStars ()
      val nCat = Vector.length catalogStars
      val () = need (nCat >= 17, "insufficient catalog stars")

      (* 1. Construct a ground-truth rotated + SIP-distorted wide-field WCS in Orion. *)
      val width = 320
      val height = 240
      val scaleDegPix = 240.0 / 3600.0 (* 240 arcsec/pix => ~21.3 x 16.0 deg FOV *)
      val rotRad = 18.0 * AstroConst.degToRad
      val cosR = Math.cos rotRad
      val sinR = Math.sin rotRad
      val sipTrue : Wcs.sip_distortion = {
        aOrder = 2,
        bOrder = 2,
        aCoeffs = [(2, 0, 1.5e~5), (0, 2, ~1.2e~5)],
        bCoeffs = [(1, 1, 1.4e~5)],
        apOrder = NONE,
        bpOrder = NONE,
        apCoeffs = [],
        bpCoeffs = []
      }
      val trueWcs = Wcs.makeCelestialTan {
        frame = AstroFrame.ICRS,
        crpix = (160.5, 120.5),
        crvalDeg = (80.5, ~0.5),
        cdMatrix = ((~scaleDegPix * cosR, scaleDegPix * sinR),
                    (scaleDegPix * sinR, scaleDegPix * cosR)),
        distortion = Wcs.Sip sipTrue
      }
      val obsCtx = AstroFrame.defaultObsContext AstroTime.j2000TT

      (* Project bright catalog stars within 25 deg of field center into the synthetic 320x240 image frame. *)
      val fieldCenter = AstroFrame.icrsDeg (80.5, ~0.5)
      val injectedStars =
        let
          fun collect (i, acc) =
            if i >= nCat then List.rev acc
            else
              let
                val cs = Vector.sub (catalogStars, i)
                val sky = AstroFrame.icrsDeg (#raDeg cs, #decDeg cs)
                val sepDeg = AstroConst.toDeg (AstroFrame.separation (sky, fieldCenter))
              in
                if sepDeg > 25.0 then collect (i + 1, acc)
                else
                  let
                    val pixOpt =
                      SOME (Wcs.skyToPix Wcs.ZeroBased obsCtx trueWcs sky)
                      handle AstroError.AstroError _ => NONE
                  in
                    case pixOpt of
                      NONE => collect (i + 1, acc)
                    | SOME (px, py) =>
                        let
                          val margin = 10.0
                        in
                          if Real.isFinite px andalso Real.isFinite py
                             andalso px >= margin andalso px <= Real.fromInt width - margin
                             andalso py >= margin andalso py <= Real.fromInt height - margin
                          then
                            let
                              (* Avoid exact duplicate double-star overlap within 2.5 pix for clean photometry. *)
                              val tooClose =
                                List.exists (fn (_, ox, oy, _) =>
                                  (px - ox) * (px - ox) + (py - oy) * (py - oy) < 6.25) acc
                            in
                              if tooClose then collect (i + 1, acc)
                              else
                                let
                                  val flux = 12000.0 * Math.pow (10.0, ~0.35 * (#mag cs - 2.0))
                                  val amp = Real.max (350.0, Real.min (12000.0, flux))
                                in
                                  collect (i + 1, (cs, px, py, amp) :: acc)
                                end
                            end
                          else collect (i + 1, acc)
                        end
                  end
              end
        in
          collect (0, [])
        end
      val nInjected = List.length injectedStars
      val () = need (nInjected >= 12, "expected >= 12 Orion stars in FOV")

      (* 2. Synthesize noisy 2D F32 image with uneven sky gradient & Gaussian PSFs. *)
      val psfSigma = 1.65
      val invTwoSig2 = 1.0 / (2.0 * psfSigma * psfSigma)
      val rng0 = Random.fromSeed 0w20261221
      val rawImg =
        FitsArray.Buffer.withBuffer {bitpix = FitsArray.F32, shape = [width, height], scaling = FitsArray.unitScaling}
          (fn buf =>
            let
              fun loopY (y, g) =
                if y >= height then ()
                else
                  let
                    val fy = Real.fromInt y
                    fun loopX (x, gx) =
                      if x >= width then gx
                      else
                        let
                          val fx = Real.fromInt x
                          val bgVal = 240.0 + 0.16 * fx - 0.11 * fy + 18.0 * Math.sin (fx / 85.0)
                          val starVal =
                            List.foldl (fn ((_, sx, sy, amp), acc) =>
                              let
                                val dx = fx - sx
                                val dy = fy - sy
                                val d2 = dx * dx + dy * dy
                              in
                                if d2 > 64.0 then acc
                                else acc + amp * Math.exp (~d2 * invTwoSig2)
                              end) 0.0 injectedStars
                          val (u1, g1) = Random.real gx
                          val (u2, g2) = Random.real g1
                          val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1)))
                                  * Math.cos (AstroConst.twoPi * u2)
                          val pix = bgVal + starVal + 3.5 * z
                        in
                          FitsArray.Buffer.setRawReal (buf, [x, y], pix);
                          loopX (x + 1, g2)
                        end
                    val gy = loopX (0, g)
                  in
                    loopY (y + 1, gy)
                  end
            in
              loopY (0, rng0)
            end)

      (* 3. SEP background modeling & subtraction, DAOStarFind, segmentation, aperture & ePSF photometry. *)
      val rawImg2d = AstroIo.fitsArrayToImage2d rawImg
      val bg = AstroPhot.estimateBackground AstroPhot.defaultBgConfig {
        image = rawImg2d,
        maskOpt = NONE
      }
      val subImg = AstroPhot.subtractBackground (rawImg2d, bg)

      val daoSrcs = AstroPhot.daoStarFind {
        fwhm = 2.355 * psfSigma,
        threshold = 25.0,
        sharpLo = 0.2,
        sharpHi = 1.2,
        roundLo = ~0.8,
        roundHi = 0.8,
        excludeBorder = true,
        limits = AstroError.defaultLimits
      } {image = subImg, maskOpt = NONE}
      val () = need (Vector.length daoSrcs >= 10, "DAOStarFind detected too few stars")

      val segOut = AstroPhot.detectSources {
        threshold = 18.0,
        minArea = 5,
        connectivity = 8,
        deblendLevels = 16,
        deblendContrast = 0.005,
        limits = AstroError.defaultLimits
      } {image = subImg, rmsOpt = SOME (#rmsMap bg), maskOpt = NONE}
      val () = need (Vector.length (#sources segOut) >= 10, "segmentation detected too few stars")

      val aps = Vector.map (fn s : AstroPhot.source =>
        AstroPhot.CircleAp {x = #x s, y = #y s, r = 4.5}) daoSrcs
      val annuli = Vector.map (fn s : AstroPhot.source =>
        SOME (AstroPhot.CircularAnnulus {x = #x s, y = #y s, rIn = 6.5, rOut = 9.5})) daoSrcs
      val apRes = AstroPhot.aperturePhotometry {
        mode = AstroPhot.Exact,
        annulusOpt = SOME annuli
      } {image = subImg, errorOpt = SOME (#rmsMap bg), maskOpt = NONE, apertures = aps}
      val () = need (Vector.length apRes = Vector.length daoSrcs, "aperture result count mismatch")

      val psfCenters = Vector.tabulate (Int.min (6, Vector.length daoSrcs), fn i =>
        let val s = Vector.sub (daoSrcs, i)
        in (#x s, #y s) end)
      val epsf = AstroPhot.buildEpsf {
        cutoutSize = 11,
        oversample = 2,
        maxIters = 3
      } {image = subImg, stars = psfCenters}
      val psfFits = AstroPhot.fitEpsfGroup {
        epsf = epsf,
        fitRadius = 4.5,
        groupRadius = 9.0
      } {image = subImg, errorOpt = SOME (#rmsMap bg), stars = psfCenters}
      val () = need (Vector.length psfFits = Vector.length psfCenters, "ePSF fit count mismatch")

      (* 4. Build HEALPix 4-star quad index from bright_stars.tsv and blind-solve the field! *)
      val buildCfg : AstroSolve.build_config = {
        name = "bright-stars-wide",
        healpixNside = 2,
        scaleLoArcmin = 60.0,
        scaleHiArcmin = 1200.0,
        maxStarsPerCell = 30,
        maxQuadsPerCell = 450,
        limits = AstroError.defaultLimits
      }
      val quadIdx = AstroSolve.buildIndex buildCfg catalogStars
      val idxInfo = AstroSolve.indexInfo quadIdx
      val () = need (#quadCount idxInfo > 100, "expected > 100 quads in bright-star index")

      val solveCfg0 = AstroSolve.defaultSolveConfig {imageWidth = width, imageHeight = height}
      val solveCfg : AstroSolve.solve_config = {
        imageWidth = #imageWidth solveCfg0,
        imageHeight = #imageHeight solveCfg0,
        scaleLoArcsecPix = SOME 180.0,
        scaleHiArcsecPix = SOME 300.0,
        centerHintOpt = NONE,
        sipOrder = SOME 2,
        matchTolPix = 2.5,
        logOddsThreshold = 15.0,
        maxImageStars = 60,
        enableTriangleFallback = true,
        limits = AstroError.defaultLimits
      }
      val (solveOpt, _) = AstroSolve.solveFromPhotSources solveCfg {
        indexes = [quadIdx],
        sources = daoSrcs,
        rng = Random.fromSeed 0w99
      }
      val solveRes =
        case solveOpt of
          SOME r => r
        | NONE => raise Fail "blind plate solve failed to lock onto Orion field"
      val nMatched = Vector.length (#matchedStars solveRes)
      val () = need (nMatched >= 8, "too few matched stars in plate solve")

      (* 5. Export solved catalog to Rel.t + AstroRel.skyJoin + VOTable 1.4. *)
      val relSrc = AstroRel.sourcesToRel daoSrcs
      val solvedWcs = #wcs solveRes
      val raVec = Vector.map (fn s : AstroPhot.source =>
        AstroConst.toDeg (#lon (Wcs.pixToSky Wcs.ZeroBased solvedWcs (#x s, #y s)))) daoSrcs
      val decVec = Vector.map (fn s : AstroPhot.source =>
        AstroConst.toDeg (#lat (Wcs.pixToSky Wcs.ZeroBased solvedWcs (#x s, #y s)))) daoSrcs
      val colSrcRa = RelCol.real "RA_SOLVED"
      val colSrcDec = RelCol.real "DEC_SOLVED"
      val relSolved =
        Rel.hstack [
          relSrc,
          Rel.fromColumns [
            RelCol.fromVector colSrcRa raVec,
            RelCol.fromVector colSrcDec decVec
          ]
        ]

      val colRefId = RelCol.int64 "HR_ID"
      val colRefRa = RelCol.real "REF_RA"
      val colRefDec = RelCol.real "REF_DEC"
      val colRefMag = RelCol.real "VMAG"
      val relRef = Rel.fromColumns [
        RelCol.fromVector colRefId (Vector.map #id catalogStars),
        RelCol.fromVector colRefRa (Vector.map #raDeg catalogStars),
        RelCol.fromVector colRefDec (Vector.map #decDeg catalogStars),
        RelCol.fromVector colRefMag (Vector.map #mag catalogStars)
      ]
      val colSep = RelCol.real "SEP_ARCSEC"
      val relCross = AstroRel.skyJoin {
        left = relSolved,
        right = relRef,
        leftRa = colSrcRa,
        leftDec = colSrcDec,
        rightRa = colRefRa,
        rightDec = colRefDec,
        maxSep = AstroConst.arcsec 600.0,
        sepCol = colSep
      }
      val () = need (Rel.nrows relCross >= 8, "AstroRel.skyJoin matched too few solved sources")

      val voTbl = AstroRel.relToVotable {
        name = SOME "SOLVED_CATALOG",
        coosys = [{id = "ICRS", system = "ICRS", equinox = SOME "J2000", epoch = SOME "J2000"}],
        rel = relCross
      }
      val voDoc : AstroVo.votable_doc = {
        version = "1.4",
        description = SOME "Blind-solved Orion photometry catalog",
        tables = [voTbl]
      }
      val _ = AstroVo.parseVotable AstroError.defaultLimits (AstroVo.toVotableXml AstroVo.VoTableData voDoc)

      (* 6. Render WCS finder chart with N/E compass, graticules, apertures & matched stars. *)
      val basePanelCfg = AstroPlot.defaultWcsPanelConfig
      val panelCfg : AstroPlot.wcs_panel_config = {
        sizePt = (480.0, 360.0),
        title = SOME "Blind-Solved Orion Finder Chart (TAN+SIP)",
        imageConfig = #imageConfig basePanelCfg,
        gridFrameOpt = NONE,
        showGraticule = true,
        graticuleColor = #graticuleColor basePanelCfg,
        showCompass = true,
        scaleBarArcsec = SOME 3600.0,
        apertures = Vector.foldr (op ::) [] aps,
        regions = [],
        matchedStars = Vector.foldr (op ::) [] (#matchedStars solveRes)
      }
      val wcsPanel = AstroPlot.wcsImagePanel panelCfg {
        image = AstroIo.image2dToFitsArray subImg,
        wcs = solvedWcs,
        obsCtx = obsCtx
      }
      val fig = VizFigure.withTitle "Photometry, ePSF & Blind Plate Solve" (VizFigure.single wcsPanel)
      val book = FontBook.default ()
      val drawScene = VizFigure.toDraw book fig
      val svgText = Svg.toString (SvgDraw.fromDraw drawScene)
      val rasterImg = VizFigure.toImage (book, {dpi = 110.0, supersample = 1}) fig
      val pngBytes = Png.encode rasterImg
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr > 200 andalso #height pngHdr > 200, "unexpected PNG dimensions")
      val () = need (String.isSubstring "<svg" svgText, "invalid SVG output")

      val (pngSz, svgSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pPng = OS.Path.concat (dir, "finder_chart.png")
            val pSvg = OS.Path.concat (dir, "finder_chart.svg")
            val () = writeBytes (pPng, pngBytes)
            val () = writeText (pSvg, svgText)
            val s1 = Position.toInt (OS.FileSys.fileSize pPng)
            val s2 = Position.toInt (OS.FileSys.fileSize pSvg)
            val () = need (s1 > 0 andalso s2 > 0, "empty output artifacts")
          in (s1, s2) end)
    in
      print "Photometry, ePSF & Blind Plate-Solving Example\n";
      print ("  catalog=" ^ Int.toString nCat ^
             " (fromTsv=" ^ Bool.toString loadedTsv ^ ")" ^
             " injected=" ^ Int.toString nInjected ^
             " daoFound=" ^ Int.toString (Vector.length daoSrcs) ^
             " epsfFits=" ^ Int.toString (Vector.length psfFits) ^ "\n");
      print ("  blindSolve: quads=" ^ Int.toString (#quadCount idxInfo) ^
             " matched=" ^ Int.toString nMatched ^
             " scaleArcsecPix=" ^ fmtFix (2, #pixelScaleArcsec solveRes) ^
             " rmsArcsec=" ^ fmtFix (2, #rmsArcsec solveRes) ^
             " logOdds=" ^ fmtFix (1, #logOdds solveRes) ^ "\n");
      print ("  skyJoinRows=" ^ Int.toString (Rel.nrows relCross) ^
             " artifacts: png=" ^ Int.toString pngSz ^
             "B svg=" ^ Int.toString svgSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (finder_chart.png, finder_chart.svg)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: photometry_and_blind_plate_solve [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = PhotometryAndBlindPlateSolveExample.main ()
