(* Standalone Rune-only example: Multi-body ephemeris via full untruncated
   VSOP87 + ELP2000-82B, rise/set/transit & twilights, lunar phases, 2026
   solar/lunar eclipses, Vallado SGP4 ISS pass prediction, and night target
   visibility plot exported to SVG 2 and PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure EphemerisAndEclipseAlmanacExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("ephemeris_and_eclipse_almanac failed: " ^ msg)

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

  fun eclipseKindToString k =
    case k of
      AstroEphem.SolarTotal => "SolarTotal"
    | AstroEphem.SolarAnnular => "SolarAnnular"
    | AstroEphem.SolarHybrid => "SolarHybrid"
    | AstroEphem.SolarPartial => "SolarPartial"
    | AstroEphem.LunarTotal => "LunarTotal"
    | AstroEphem.LunarPartial => "LunarPartial"
    | AstroEphem.LunarPenumbral => "LunarPenumbral"

  fun runExample (outOpt : string option) : unit =
    let
      val tctx = AstroTime.defaultContext

      (* 1. Bridge from lib/calendar DateTime.instant into AstroTime scales. *)
      val calDate = CivilDate.fromYmd {year = 2026, month = 8, day = 12}
      val calTod = TimeOfDay.fromHmsNano {hour = 12, minute = 0, second = 0, nanosecond = 0}
      val calInst = DateTime.instantFromUtcPlain (DateTime.makePlain (calDate, calTod))
      val tmUtc = AstroTime.fromCalendarInstant calInst
      val tmTt = AstroTime.convert tctx AstroTime.TT tmUtc
      val tmTdb = AstroTime.convert tctx AstroTime.TDB tmUtc
      val tmRound = AstroTime.convert tctx AstroTime.UTC tmTdb
      val dtRoundSec = Real.abs (AstroTime.diffSeconds tctx (tmRound, tmUtc))
      val () = need (dtRoundSec < 1.0e~6, "UTC <-> TDB round-trip drift")
      val eraDeg = AstroConst.toDeg (AstroTime.earthRotationAngle tctx tmUtc)
      val gastDeg = AstroConst.toDeg (AstroTime.gast tctx tmUtc)
      val () = need (Real.isFinite eraDeg andalso Real.isFinite gastDeg, "non-finite ERA/GAST")

      (* 2. Observatory location (Roque de los Muchachos, La Palma). *)
      val loc = AstroFrame.makeLocation {lonDeg = ~17.885, latDeg = 28.761, heightM = 2396.0}
      val obsCtx : AstroFrame.obs_context = {
        time = tmUtc,
        timeCtx = tctx,
        location = SOME loc,
        weather = AstroFrame.standardWeather,
        nutation = AstroFrame.Iau2006_2000A
      }

      (* 3. Full untruncated VSOP87 + ELP2000-82B positions & physical ephemerides. *)
      val bodies = [
        ("Sun", AstroEphem.Sun),
        ("Moon", AstroEphem.Moon),
        ("Mercury", AstroEphem.Mercury),
        ("Venus", AstroEphem.Venus),
        ("Mars", AstroEphem.Mars),
        ("Jupiter", AstroEphem.Jupiter),
        ("Saturn", AstroEphem.Saturn)
      ]
      val bodyRows =
        List.map (fn (name, b) =>
          let
            val sky = AstroEphem.skyPosition AstroEphem.BuiltInFull obsCtx AstroEphem.Apparent b
            val phys = AstroEphem.physicalEphem AstroEphem.BuiltInFull obsCtx b
          in
            need (#distanceAu sky > 0.0, "non-positive distance for " ^ name);
            need (Real.isFinite (#illuminatedFraction phys), "non-finite illum for " ^ name);
            (name, #coord sky, #distanceAu sky, #illuminatedFraction phys, #angularDiameter phys)
          end) bodies

      (* 4. Rise / set / transit & astronomical twilight on 2026-08-12. *)
      val dayStart = AstroTime.fromIsoUtc "2026-08-12T00:00:00"
      val dayStop = AstroTime.addDays (dayStart, 1.0)
      val sunEvents = AstroEphem.findRiseSetTransit AstroEphem.BuiltInFull obsCtx {
        body = AstroEphem.Sun,
        horizon = AstroEphem.StandardRefracted,
        start = dayStart,
        stop = dayStop
      }
      val twiEvents = AstroEphem.findRiseSetTransit AstroEphem.BuiltInFull obsCtx {
        body = AstroEphem.Sun,
        horizon = AstroEphem.AstronomicalTwilight,
        start = dayStart,
        stop = dayStop
      }
      val () = need (not (List.null sunEvents) andalso not (List.null twiEvents),
                     "expected solar rise/set/twilight events")

      (* 5. Lunar phases & 2026 solar/lunar eclipses. *)
      val augStart = AstroTime.fromIsoUtc "2026-08-01T00:00:00"
      val newMoon = AstroEphem.nextMoonPhase AstroEphem.BuiltInFull tctx {
        phase = AstroEphem.NewMoon,
        after = augStart
      }
      val fullMoon = AstroEphem.nextMoonPhase AstroEphem.BuiltInFull tctx {
        phase = AstroEphem.FullMoon,
        after = augStart
      }
      val eclStart = AstroTime.fromIsoUtc "2026-07-15T00:00:00"
      val eclStop = AstroTime.fromIsoUtc "2026-09-15T00:00:00"
      val eclipses = AstroEphem.findEclipses AstroEphem.BuiltInFull tctx {
        start = eclStart,
        stop = eclStop
      }
      val () = need (List.length eclipses >= 2, "expected August 2026 solar & lunar eclipses")

      (* 6. ISS Vallado SGP4 TLE round-trip + visibility pass prediction. *)
      val gp0 : AstroOrbit.gp_elements = {
        objectName = SOME "ISS (ZARYA)",
        noradId = 25544,
        classification = #"U",
        intlDesignator = "98067A",
        epoch = AstroTime.fromIsoUtc "2026-08-12T00:00:00",
        meanMotionDot = 0.00015,
        meanMotionDdot = 0.0,
        bstar = 0.00012,
        ephemerisType = 0,
        elementSetNo = 999,
        inclinationDeg = 51.6416,
        raanDeg = 115.25,
        eccentricity = 0.00055,
        argPeriapsisDeg = 85.40,
        meanAnomalyDeg = 42.10,
        meanMotionRevDay = 15.502,
        revAtEpoch = 52100
      }
      val (tle1, tle2) = AstroOrbit.formatTle gp0
      val gp1 = AstroOrbit.parseTle {line0 = SOME "ISS (ZARYA)", line1 = tle1, line2 = tle2}
      val sat = AstroOrbit.initSgp4 (AstroOrbit.Sgp4Wgs84, gp1)
      val () = need (not (AstroOrbit.isDeepSpace sat), "ISS should use near-Earth SGP4")
      val issAtNoon = AstroOrbit.propagateSgp4Time tctx (sat, tmUtc)
      val issR = AstroConst.vecNorm (#posKm (#teme issAtNoon))
      val () = need (issR > 6600.0 andalso issR < 7000.0, "ISS orbital radius out of LEO range")
      val passes = AstroOrbit.predictPasses obsCtx {
        sat = sat,
        start = AstroTime.fromIsoUtc "2026-08-12T00:00:00",
        stop = AstroTime.fromIsoUtc "2026-08-13T00:00:00",
        minElevation = AstroConst.deg 10.0,
        stepSec = 30.0
      }

      (* 7. Night target visibility plot -> SVG 2 & PDF 2.0. *)
      val nightStart = AstroTime.fromIsoUtc "2026-08-12T19:00:00"
      val nightStop = AstroTime.fromIsoUtc "2026-08-13T07:00:00"
      val targets = [
        ("M31 Andromeda", AstroFrame.icrsDeg (10.6847, 41.2687)),
        ("M13 Hercules", AstroFrame.icrsDeg (250.4235, 36.4613)),
        ("Vega", AstroFrame.icrsDeg (279.2347, 38.7837)),
        ("NGC 7000", AstroFrame.icrsDeg (314.68, 44.33))
      ]
      val visPlot =
        Plot.withSizePt (520.0, 320.0)
          (AstroPlot.skyVisibilityPlot {
             obsCtx = obsCtx,
             targets = targets,
             start = nightStart,
             stop = nightStop,
             samples = 72
           })
      val book = FontBook.default ()
      val drawScene = Plot.toDraw book (Plot.single visPlot)
      val svgDoc = SvgDraw.fromDraw drawScene
      val svgText = Svg.toString svgDoc
      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Observatory Almanac and Target Visibility",
        author = SOME "Rune lib/astro",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) drawScene
      val () = need (String.size svgText > 200 andalso String.isSubstring "<svg" svgText,
                     "invalid SVG output")
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "invalid PDF 2.0 header")

      val (svgSz, pdfSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "almanac_visibility.svg")
            val pPdf = OS.Path.concat (dir, "almanac_visibility.pdf")
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val s1 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s2 = Position.toInt (OS.FileSys.fileSize pPdf)
            val () = need (s1 > 0 andalso s2 > 0, "empty SVG/PDF file")
          in (s1, s2) end)

      val firstEcl = List.hd eclipses
      val (_, _, sunDist, _, sunDiam) = List.hd bodyRows
    in
      print "Ephemeris, Eclipse Almanac & SGP4 Pass Prediction Example\n";
      print ("  epoch=" ^ AstroTime.toIsoUtc 0 tmUtc ^
             " TT-TDB_dtRoundSec=" ^ fmtFix (9, dtRoundSec) ^
             " SunDistAU=" ^ fmtFix (6, sunDist) ^
             " SunDiamArcmin=" ^ fmtFix (2, AstroConst.toDeg sunDiam * 60.0) ^ "\n");
      print ("  bodies=" ^ Int.toString (List.length bodyRows) ^
             " solarEvents=" ^ Int.toString (List.length sunEvents) ^
             " twiEvents=" ^ Int.toString (List.length twiEvents) ^
             " newMoon=" ^ AstroTime.toIsoUtc 0 newMoon ^
             " fullMoon=" ^ AstroTime.toIsoUtc 0 fullMoon ^ "\n");
      print ("  eclipses2026=" ^ Int.toString (List.length eclipses) ^
             " first=(" ^ eclipseKindToString (#kind firstEcl) ^ " @ " ^
             AstroTime.toIsoUtc 0 (#greatestTime firstEcl) ^ ")\n");
      print ("  ISS: rKm=" ^ fmtFix (2, issR) ^
             " passes48h=" ^ Int.toString (List.length passes) ^
             " artifacts: svg=" ^ Int.toString svgSz ^ "B pdf=" ^ Int.toString pdfSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (almanac_visibility.svg, almanac_visibility.pdf)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: ephemeris_and_eclipse_almanac [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = EphemerisAndEclipseAlmanacExample.main ()
