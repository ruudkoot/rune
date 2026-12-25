(* Standalone Rune-only example: Mock CMB sky synthesis via Healpix.synfast,
   SHT map2alm/anafast C_l recovery, Gaussian beam smoothing, FITS HEALPix
   BINTABLE round-trip, IVOA MOC 2.0 SMOC set algebra + ASCII/JSON/FITS codecs,
   and Mollweide all-sky + D_l power spectrum figure exported to PNG and SVG.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure HealpixCmbAndMocSurveyExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("healpix_cmb_and_moc_survey failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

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

  fun runExample (outOpt : string option) : unit =
    let
      val nside : Int64.int = 32
      val lmax = 48
      val npixW = Healpix.nsideToNpix nside
      val () = need (npixW = 0w12288, "unexpected npix for nside=32")

      (* 1. Synthesize a mock CMB sky map via Healpix.synfast and recover C_l. *)
      val clInput = Vector.tabulate (lmax + 1, fn l =>
        if l < 2 then 0.0
        else
          let val fl = Real.fromInt l
          in 4500.0 / (fl * (fl + 1.0)) * (1.0 + 0.4 * Math.sin (fl / 6.0)) end)
      val rng0 = Random.fromSeed 0w20261221
      val (cmbMap, _) = Healpix.synfast {
        nside = nside,
        cl = clInput,
        fwhmRadOpt = SOME (AstroConst.degToRad * 2.5)
      } rng0
      val () = need (Vector.length cmbMap = 12288, "synfast map length mismatch")

      val alm = Healpix.map2alm {nside = nside, lmax = lmax, iter = 3} cmbMap
      val clRec = Healpix.alm2cl alm
      val clAna = Healpix.anafast {nside = nside, lmax = lmax, iter = 3} cmbMap
      val () = need (Vector.length clRec = lmax + 1 andalso Vector.length clAna = lmax + 1,
                     "recovered C_l length mismatch")
      val () = need (approx (1.0e~6, Vector.sub (clRec, 10), Vector.sub (clAna, 10)),
                     "alm2cl vs anafast mismatch")

      val smoothedMap = Healpix.smoothMap {
        nside = nside,
        lmax = lmax,
        fwhmRad = AstroConst.degToRad * 4.5,
        iter = 1
      } cmbMap
      val degraded = Healpix.udGrade {
        fromOrd = Healpix.Ring,
        fromNside = nside,
        toOrd = Healpix.Nested,
        toNside = 16,
        mode = Healpix.GradeMean
      } cmbMap
      val () = need (Vector.length degraded = 3072, "udGrade map length mismatch")
      val pTest = 0w1234 : Healpix.pix
      val () = need (Healpix.ring2nest nside (Healpix.nest2ring nside pTest) = pTest,
                     "nest2ring/ring2nest bijection failed")

      (* 2. FITS HEALPix BINTABLE round-trip. *)
      val hpHdu = Healpix.writeFitsMap {
        ordering = Healpix.Ring,
        nside = nside,
        coordsys = SOME "C",
        columns = [("TEMPERATURE", cmbMap), ("SMOOTHED", smoothedMap)]
      }
      val hpDoc0 = Vector.fromList [Fits.primaryHdu (Fits.emptyHeader, NONE), hpHdu]
      val hpBytes = Fits.writeBytes {writeChecksums = true, gzipOutput = false} hpDoc0
      val hpDoc1 = Fits.readBytes {
        limits = AstroError.defaultLimits,
        strict = true,
        verifyChecksums = true,
        autoGunzip = false,
        decompressTiles = false
      } hpBytes
      val hpMap1 = Healpix.readFitsMap (Vector.sub (hpDoc1, 1))
      val () = need (#nside hpMap1 = nside andalso List.length (#columns hpMap1) = 2,
                     "HEALPix FITS round-trip mismatch")

      (* 3. Multi-survey IVOA MOC 2.0 SMOC footprints + ASCII / JSON / FITS codecs. *)
      val smocA = AstroMoc.smocFromCone {
        order = 5,
        lon = AstroConst.deg 165.0,
        lat = AstroConst.deg 22.0,
        radius = AstroConst.deg 26.0
      }
      val smocB = AstroMoc.smocFromCone {
        order = 5,
        lon = AstroConst.deg 195.0,
        lat = AstroConst.deg 28.0,
        radius = AstroConst.deg 24.0
      }
      val smocPoly = AstroMoc.smocFromPolygon {
        order = 5,
        vertices = Vector.fromList [
          AstroConst.sphericalToUnit {lon = AstroConst.deg 35.0, lat = AstroConst.deg ~35.0},
          AstroConst.sphericalToUnit {lon = AstroConst.deg 80.0, lat = AstroConst.deg ~35.0},
          AstroConst.sphericalToUnit {lon = AstroConst.deg 80.0, lat = AstroConst.deg 5.0},
          AstroConst.sphericalToUnit {lon = AstroConst.deg 35.0, lat = AstroConst.deg 5.0}
        ]
      }
      val smocUnion = AstroMoc.smocUnion (smocA, smocB)
      val smocInter = AstroMoc.smocIntersection (smocA, smocB)
      val smocDiff = AstroMoc.smocDifference (smocA, smocB)
      val fU = AstroMoc.smocSkyFraction smocUnion
      val fI = AstroMoc.smocSkyFraction smocInter
      val fA = AstroMoc.smocSkyFraction smocA
      val fB = AstroMoc.smocSkyFraction smocB
      val () = need (approx (1.0e~12, fA + fB - fI, fU), "SMOC inclusion-exclusion failed")
      val () = need (approx (1.0e~12, AstroMoc.smocSkyFraction smocDiff + fI, fA),
                     "SMOC difference identity failed")

      val asciiTxt = AstroMoc.smocToAscii smocUnion
      val smocFromAsc = AstroMoc.smocFromAscii AstroError.defaultLimits asciiTxt
      val () = need (approx (1.0e~12, AstroMoc.smocSkyFraction smocFromAsc, fU),
                     "SMOC ASCII round-trip failed")

      val jsonVal = AstroMoc.smocToJson smocUnion
      val smocFromJs = AstroMoc.smocFromJson AstroError.defaultLimits jsonVal
      val () = need (approx (1.0e~12, AstroMoc.smocSkyFraction smocFromJs, fU),
                     "SMOC JSON round-trip failed")

      val smocFitsHdu = AstroMoc.smocToFits smocUnion
      val smocFromFt = AstroMoc.smocFromFits smocFitsHdu
      val () = need (approx (1.0e~12, AstroMoc.smocSkyFraction smocFromFt, fU),
                     "SMOC FITS round-trip failed")
      val smocFitsBytes = Fits.writeBytes Fits.defaultWriteOptions
        (Vector.fromList [Fits.primaryHdu (Fits.emptyHeader, NONE), smocFitsHdu])

      (* 4. Mollweide all-sky map + D_l power spectrum figure -> PNG & SVG. *)
      val allskyCfg : AstroPlot.allsky_config = {
        sizePt = (480.0, 250.0),
        title = SOME "CMB Sky Realization (Nside=32) with IVOA SMOC Survey Footprints",
        projection = AstroPlot.SkyMollweide,
        palette = ColorPalette.viridis,
        stretch = AstroImage.Linear,
        vminOpt = NONE,
        vmaxOpt = NONE,
        showGraticule = true,
        showColorbar = true,
        unitLabel = SOME "uK"
      }
      val skyPanel = AstroPlot.healpixPanel allskyCfg {
        ordering = Healpix.Ring,
        nside = nside,
        values = cmbMap,
        mocOverlays = [
          (smocA, Color.fromRgb8 (255, 100, 60)),
          (smocB, Color.fromRgb8 (70, 220, 255)),
          (smocPoly, Color.fromRgb8 (130, 255, 130))
        ],
        scatterPoints = [
          (AstroFrame.icrsDeg (165.0, 22.0), Color.white),
          (AstroFrame.icrsDeg (195.0, 28.0), Color.white),
          (AstroFrame.icrsDeg (57.5, ~15.0), Color.white)
        ]
      }
      val clPlot =
        Plot.withSizePt (480.0, 210.0)
          (AstroPlot.powerSpectrumPlot {
             cl = clRec,
             scaleDl = true,
             title = "Recovered Angular Power Spectrum D_l"
           })
      val fig =
        VizFigure.withTitle "HEALPix CMB Synthesis & IVOA MOC Survey"
          (VizFigure.col 12.0 [VizFigure.single skyPanel, Plot.single clPlot])

      val book = FontBook.default ()
      val drawScene = VizFigure.toDraw book fig
      val svgText = Svg.toString (SvgDraw.fromDraw drawScene)
      val rasterImg = VizFigure.toImage (book, {dpi = 110.0, supersample = 1}) fig
      val pngBytes = Png.encode rasterImg
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr > 200 andalso #height pngHdr > 200, "unexpected PNG dimensions")
      val () = need (String.isSubstring "<svg" svgText, "invalid SVG output")

      val (fitsSz, smocSz, pngSz, svgSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pFits = OS.Path.concat (dir, "cmb_healpix.fits")
            val pSmoc = OS.Path.concat (dir, "survey_smoc.fits")
            val pPng = OS.Path.concat (dir, "cmb_and_moc.png")
            val pSvg = OS.Path.concat (dir, "cmb_and_moc.svg")
            val () = writeBytes (pFits, hpBytes)
            val () = writeBytes (pSmoc, smocFitsBytes)
            val () = writeBytes (pPng, pngBytes)
            val () = writeText (pSvg, svgText)
            val s1 = Position.toInt (OS.FileSys.fileSize pFits)
            val s2 = Position.toInt (OS.FileSys.fileSize pSmoc)
            val s3 = Position.toInt (OS.FileSys.fileSize pPng)
            val s4 = Position.toInt (OS.FileSys.fileSize pSvg)
            val () = need (s1 > 0 andalso s2 > 0 andalso s3 > 0 andalso s4 > 0,
                           "empty artifact written")
          in (s1, s2, s3, s4) end)
    in
      print "HEALPix CMB Synthesis, SHT & IVOA MOC Survey Example\n";
      print ("  nside=32 npix=" ^ Word64.fmt StringCvt.DEC npixW ^
             " lmax=" ^ Int.toString lmax ^
             " C_10=" ^ fmtFix (4, Vector.sub (clRec, 10)) ^ "\n");
      print ("  smoc: unionFrac=" ^ fmtFix (4, fU) ^
             " interFrac=" ^ fmtFix (4, fI) ^
             " asciiLen=" ^ Int.toString (String.size asciiTxt) ^ "\n");
      print ("  artifacts: healpixFits=" ^ Int.toString fitsSz ^
             "B smocFits=" ^ Int.toString smocSz ^
             "B png=" ^ Int.toString pngSz ^
             "B svg=" ^ Int.toString svgSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (cmb_healpix.fits, survey_smoc.fits, cmb_and_moc.png, cmb_and_moc.svg)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: healpix_cmb_and_moc_survey [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = HealpixCmbAndMocSurveyExample.main ()
