(* Standalone Rune-only example: FLRW cosmology (Planck18, WMAP9, Flatw0waCDM)
   distances, ages, and zAtValue inversion; AB/ST/Lupton photometry, Morton/Ciddor
   air-vacuum, cm/s barycentric RV & BJD_TDB light-time corrections, and
   CCM89/Fitzpatrick99/Calzetti00 blackbody dust dereddening, exported as a
   multi-panel SED + Hubble diagram figure to SVG 2 and PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure CosmologyAndSpectroscopyExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("cosmology_and_spectroscopy failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
    end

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
      (* 1. FLRW Cosmology comparison & zAtValue inversion. *)
      val planck = AstroCosmo.planck18
      val wmap = AstroCosmo.wmap9
      val w0wa = AstroCosmo.make {
        name = "Flatw0waCDM",
        h0 = 67.66,
        omegaM0 = 0.30966,
        omegaDe0 = 0.69034,
        omegaB0 = SOME 0.04897,
        tCmb0K = 2.7255,
        nEff = 3.046,
        mNuEv = [],
        darkEnergy = AstroCosmo.ChevallierPolarskiLinder {w0 = ~0.92, wa = ~0.25}
      }

      val age0Gyr = AstroCosmo.ageGyr planck 0.0
      val dlAt1 = AstroCosmo.luminosityDistanceMpc planck 1.0
      val daAt1 = AstroCosmo.angularDiameterDistanceMpc planck 1.0
      val () = need (age0Gyr > 13.5 andalso age0Gyr < 14.0, "Planck18 age out of range")
      val () = need (approx (1.0e~6, dlAt1, 4.0 * daAt1), "Etherington reciprocity D_L = (1+z)^2 D_A failed at z=1")

      val zLookback5 = AstroCosmo.zAtValue {
        func = AstroCosmo.lookbackTimeGyr planck,
        target = 5.0,
        zMin = 0.0,
        zMax = 5.0,
        tol = 1.0e~8
      }
      val () = need (approx (1.0e~5, AstroCosmo.lookbackTimeGyr planck zLookback5, 5.0),
                     "zAtValue lookback time inversion failed")

      val zGrid = Vector.tabulate (40, fn i => 0.05 + 0.15 * Real.fromInt i)
      val muPlanck = Vector.map (fn z => (z, AstroCosmo.distanceModulus planck z)) zGrid
      val muWmap = Vector.map (fn z => (z, AstroCosmo.distanceModulus wmap z)) zGrid
      val muW0wa = Vector.map (fn z => (z, AstroCosmo.distanceModulus w0wa z)) zGrid

      (* 2. Photometry, blackbody, air-vacuum, Doppler & barycentric corrections. *)
      val jy = AstroSpec.abMagToJy 18.5
      val () = need (approx (1.0e~9, AstroSpec.jyToAbMag jy, 18.5), "AB mag round-trip failed")
      val flam = AstroSpec.stMagToFlam 18.5
      val () = need (approx (1.0e~9, AstroSpec.flamToStMag flam, 18.5), "ST mag round-trip failed")
      val lup = AstroSpec.luptonAsinhMag {flux = 1.0e~5, f0 = 1.0, softeningB = 1.4e~10}
      val () = need (Real.isFinite lup, "non-finite Lupton mag")

      val haVac = 6564.614
      val haAirM = AstroSpec.vacToAir (AstroSpec.Morton2000, haVac)
      val haAirC = AstroSpec.vacToAir (AstroSpec.Ciddor1996, haVac)
      val () = need (approx (1.0e~3, AstroSpec.airToVac (AstroSpec.Morton2000, haAirM), haVac),
                     "Morton2000 air-vac round-trip failed")
      val () = need (approx (1.0e~3, AstroSpec.airToVac (AstroSpec.Ciddor1996, haAirC), haVac),
                     "Ciddor1996 air-vac round-trip failed")

      val vRel = AstroSpec.redshiftToVelocity (AstroSpec.DopplerRelativistic, 0.25)
      val zBack = AstroSpec.velocityToRedshift (AstroSpec.DopplerRelativistic, vRel)
      val () = need (approx (1.0e~12, zBack, 0.25), "relativistic Doppler round-trip failed")

      val paranal = AstroFrame.makeLocation {lonDeg = ~70.404, latDeg = ~24.627, heightM = 2635.0}
      val obsCtx : AstroFrame.obs_context = {
        time = AstroTime.fromIsoUtc "2026-06-15T06:30:00",
        timeCtx = AstroTime.defaultContext,
        location = SOME paranal,
        weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000A
      }
      val target = AstroFrame.icrsDeg (279.2347, ~23.5)
      val bvc = AstroEphem.barycentricVelCorr AstroEphem.BuiltInEpv00 obsCtx target
      val hvc = AstroEphem.heliocentricVelCorr AstroEphem.BuiltInEpv00 obsCtx target
      val btc = AstroEphem.barycentricTimeCorr AstroEphem.BuiltInEpv00 obsCtx target
      val () = need (Real.abs bvc < 35000.0 andalso Real.abs hvc < 35000.0
                     andalso Real.abs btc < 550.0,
                     "barycentric correction outside physical bounds")
      val airm = AstroSpec.airmass (AstroSpec.KastenYoung1989, AstroConst.deg 45.0)
      val () = need (approx (0.01, airm, 1.412), "KastenYoung airmass mismatch at 45 deg")

      (* 3. Blackbody SED & dust extinction / dereddening (CCM89, F99, Calzetti00). *)
      val tempK = 9500.0
      val wienNm = AstroSpec.wienPeakWavelengthM tempK * 1.0e9
      val waveGrid = Vector.tabulate (36, fn i => 1800.0 + 550.0 * Real.fromInt i)
      val fluxIntrinsic = Vector.map (fn lamA =>
        AstroSpec.planckBlambda {tempK = tempK, wavelengthM = lamA * 1.0e~10}) waveGrid
      val ebv = 0.35
      val rv = 3.1
      val ccm = AstroSpec.Ccm89 {rv = rv}
      val f99 = AstroSpec.Fitzpatrick99 {rv = rv}
      val calz = AstroSpec.Calzetti00 {rv = 4.05}
      val av = rv * ebv
      val fluxReddened = Vector.tabulate (Vector.length waveGrid, fn i =>
        let
          val lamA = Vector.sub (waveGrid, i)
          val f0 = Vector.sub (fluxIntrinsic, i)
          val aLam = AstroSpec.extinctionAv (ccm, av, lamA)
        in
          f0 * Math.pow (10.0, ~0.4 * aLam)
        end)
      val fluxDereddened = Vector.tabulate (Vector.length waveGrid, fn i =>
        AstroSpec.dereddenFlux (ccm, ebv, Vector.sub (waveGrid, i), Vector.sub (fluxReddened, i)))
      val () = need (approx (1.0e~6, Vector.sub (fluxDereddened, 10) / Vector.sub (fluxIntrinsic, 10), 1.0),
                     "CCM89 dereddening failed to recover intrinsic flux")
      val aF99V = AstroSpec.extinctionAv (f99, av, 5500.0)
      val aCalzV = AstroSpec.extinctionAv (calz, av, 5500.0)
      val () = need (aF99V > 0.5 andalso aCalzV > 0.5, "unexpected V-band extinction")

      (* 4. Multi-panel SED + Hubble Diagram figure -> SVG 2 & PDF 2.0. *)
      val sedP =
        Plot.withSizePt (360.0, 260.0)
          (AstroPlot.sedPlot {
             wavelengthAngstrom = waveGrid,
             flux = fluxDereddened,
             fluxErrOpt = NONE,
             title = "9500 K Blackbody SED (CCM89 Dereddened)"
           })
      val hubbleP =
        Plot.withSizePt (360.0, 260.0)
          (Plot.withTitle "FLRW Distance Modulus mu(z)"
             (Plot.withXLabel "Redshift z"
                (Plot.withYLabel "Distance Modulus mu (mag)"
                   (Plot.withLegend Plot.LegendBottomRight
                      (Plot.plot2d [
                        Plot.withLabel "Planck18" (Plot.line muPlanck),
                        Plot.withLabel "WMAP9" (Plot.withDash [5.0, 3.0] (Plot.line muWmap)),
                        Plot.withLabel "Flatw0waCDM" (Plot.withDash [2.0, 2.0] (Plot.line muW0wa))
                      ])))))
      val fig =
        VizFigure.withTitle "Cosmological Distances & Blackbody Spectroscopy"
          (VizFigure.row 14.0 [Plot.single sedP, Plot.single hubbleP])
      val book = FontBook.default ()
      val drawScene = VizFigure.toDraw book fig
      val svgText = Svg.toString (SvgDraw.fromDraw drawScene)
      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Cosmology and Spectroscopy",
        author = SOME "Rune lib/astro",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) drawScene
      val () = need (String.isSubstring "<svg" svgText, "invalid SVG output")
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "invalid PDF 2.0 header")

      val (svgSz, pdfSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "cosmo_spec.svg")
            val pPdf = OS.Path.concat (dir, "cosmo_spec.pdf")
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val s1 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s2 = Position.toInt (OS.FileSys.fileSize pPdf)
            val () = need (s1 > 0 andalso s2 > 0, "empty SVG/PDF output")
          in (s1, s2) end)
    in
      print "FLRW Cosmology & Spectroscopy / Extinction Example\n";
      print ("  Planck18: age0=" ^ fmtFix (3, age0Gyr) ^
             "Gyr D_L(1)=" ^ fmtFix (1, dlAt1) ^
             "Mpc z(t_L=5Gyr)=" ^ fmtFix (4, zLookback5) ^ "\n");
      print ("  Spec: wien9500K=" ^ fmtFix (1, wienNm) ^
             "nm HalphaAir=" ^ fmtFix (3, haAirM) ^
             "A BVC=" ^ fmtFix (2, bvc) ^
             "m/s BJD_corr=" ^ fmtFix (2, btc) ^ "s\n");
      print ("  artifacts: svg=" ^ Int.toString svgSz ^ "B pdf=" ^ Int.toString pdfSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (cosmo_spec.svg, cosmo_spec.pdf)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: cosmology_and_spectroscopy [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = CosmologyAndSpectroscopyExample.main ()
