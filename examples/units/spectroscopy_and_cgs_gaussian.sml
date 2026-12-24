(* Standalone Rune-only example: Spectroscopy (nm, THz, cm^-1, eV) and
   Boltzmann (K <-> thermal energy) equivalency contexts, SI <-> CGS-Gaussian
   electromagnetic conversions (UnitRegistry.gaussianEm), and a unit-aware
   blackbody spectral exitance plot with UncertainQuantity error bars rendered
   to SVG via UnitPlot -> Plot.toDraw -> SvgDraw.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure SpectroscopyAndCgsGaussianExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("spectroscopy_and_cgs_gaussian failed: " ^ msg)

  fun approxRel (relTol : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, relTol * Real.max (Real.abs a, Real.abs b))

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun fmtSci (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.SCI (SOME n)) (~x)
    else Real.fmt (StringCvt.SCI (SOME n)) x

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
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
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
      (* 1. Spectroscopy Equivalency Context: H-alpha (656.28 nm) across nm, THz, cm^-1, eV *)
      val specPolicy = UnitConvert.withContext (UnitRegistry.spectroscopy ())
      val thzUnit = Unit.withPrefix (Option.valOf (Unit.lookupPrefix "T"), SiUnits.hertz)
      val invCmUnit = Unit.inv SiUnits.centimeter

      val hAlphaNm = Quantity.make (656.28, SiUnits.nanometer)
      val hAlphaThz = Quantity.toWith specPolicy (hAlphaNm, thzUnit)
      val hAlphaInvCm = Quantity.toWith specPolicy (hAlphaNm, invCmUnit)
      val hAlphaEv = Quantity.toWith specPolicy (hAlphaNm, SiUnits.electronVolt)
      val hAlphaBackNm = Quantity.toWith specPolicy (hAlphaEv, SiUnits.nanometer)

      val () = need (approxRel (1.0e~4, 0.0, Quantity.value hAlphaThz, 456.8057),
                     "H-alpha THz mismatch")
      val () = need (approxRel (1.0e~4, 0.0, Quantity.value hAlphaInvCm, 15237.40),
                     "H-alpha cm^-1 mismatch")
      val () = need (approxRel (1.0e~4, 0.0, Quantity.value hAlphaEv, 1.88920),
                     "H-alpha eV mismatch")
      val () = need (approxRel (1.0e~11, 0.0, Quantity.value hAlphaBackNm, 656.28),
                     "H-alpha nm -> eV -> nm round-trip failed")

      (* 2. Boltzmann Context: Solar surface (5778 K) & CMB (2.7255 K) <-> thermal energy *)
      val boltzPolicy = UnitConvert.withContext (UnitRegistry.boltzmann ())
      val mevUnit = Unit.withPrefix (Option.valOf (Unit.lookupPrefix "m"), SiUnits.electronVolt)
      val tSun = Quantity.make (5778.0, SiUnits.kelvin)
      val eSunEv = Quantity.toWith boltzPolicy (tSun, SiUnits.electronVolt)
      val tCmb = Quantity.make (2.7255, SiUnits.kelvin)
      val eCmbMev = Quantity.toWith boltzPolicy (tCmb, mevUnit)
      val tSunBack = Quantity.toWith boltzPolicy (eSunEv, SiUnits.kelvin)
      val () = need (approxRel (1.0e~4, 0.0, Quantity.value eSunEv, 0.49791),
                     "Boltzmann 5778 K -> eV mismatch")
      val () = need (approxRel (1.0e~4, 0.0, Quantity.value eCmbMev, 0.23486),
                     "Boltzmann 2.7255 K -> meV mismatch")
      val () = need (approxRel (1.0e~12, 0.0, Quantity.value tSunBack, 5778.0),
                     "Boltzmann round-trip failed")

      (* 3. SI <-> CGS-Gaussian Electromagnetic Context *)
      val gaussPolicy = UnitConvert.withContext (UnitRegistry.gaussianEm ())
      val gaussChargeUnit = UnitFormat.parseUnit "g^(1/2)*cm^(3/2)/s"
      val gaussBUnit = UnitFormat.parseUnit "g^(1/2)/(cm^(1/2)*s)"

      val eChargeSi = UncertainQuantity.toQuantity PhysConst.eCharge
      val eChargeGauss = Quantity.toWith gaussPolicy (eChargeSi, gaussChargeUnit)
      val eChargeBack = Quantity.toWith gaussPolicy (eChargeGauss, SiUnits.coulomb)
      val () = need (approxRel (1.0e~6, 0.0, Quantity.value eChargeGauss, 4.8032047e~10),
                     "Gaussian electron charge statC mismatch")
      val () = need (approxRel (1.0e~11, 0.0, Quantity.value eChargeBack, Quantity.value eChargeSi),
                     "Gaussian charge round-trip failed")

      val bEarthSi = Quantity.make (50.0e~6, SiUnits.tesla)
      val bEarthGauss = Quantity.toWith gaussPolicy (bEarthSi, gaussBUnit)
      val bEarthBack = Quantity.toWith gaussPolicy (bEarthGauss, SiUnits.tesla)
      val () = need (approxRel (1.0e~11, 0.0, Quantity.value bEarthGauss, 0.5),
                     "50 uT -> 0.5 G Gaussian mismatch")
      val () = need (approxRel (1.0e~11, 0.0, Quantity.value bEarthBack, 50.0e~6),
                     "Gaussian B-field round-trip failed")

      (* 4. Planck Blackbody Spectrum (T = 5778 K) plotted via UnitPlot -> SVG *)
      val hVal = Quantity.value (UncertainQuantity.toQuantity PhysConst.h)
      val cVal = Quantity.value (UncertainQuantity.toQuantity PhysConst.c)
      val kbVal = Quantity.value (UncertainQuantity.toQuantity PhysConst.kB)
      val tempK = 5778.0

      val kwUnit = Unit.withPrefix (Option.valOf (Unit.lookupPrefix "k"), SiUnits.watt)
      val exitanceSiNm = Unit.divOp (SiUnits.watt, Unit.mul (Unit.pow (SiUnits.meter, 2), SiUnits.nanometer))
      val exitanceKwNm = Unit.divOp (kwUnit, Unit.mul (Unit.pow (SiUnits.meter, 2), SiUnits.nanometer))

      (* Hemispherical spectral exitance M_lambda = pi * 2*h*c^2 / (lambda^5 * (exp(hc/(lambda*kB*T)) - 1))
         converted to W / (m^2 * nm) *)
      fun planckExitance (lam : Quantity.t) : Quantity.t =
        let
          val lamM = Quantity.valueIn (lam, SiUnits.meter)
          val x = (hVal * cVal) / (lamM * kbVal * tempK)
          val denom = Math.exp x - 1.0
          val lam5 = lamM * lamM * lamM * lamM * lamM
          val mPerM3 = (2.0 * Math.pi * hVal * cVal * cVal) / (lam5 * denom)
          val mPerM2Nm = mPerM3 * 1.0e~9
        in
          Quantity.make (mPerM2Nm, exitanceSiNm)
        end

      (* Peak near Wien wavelength ~501.5 nm *)
      val wienPeakVal = Quantity.value (Quantity.to (planckExitance (Quantity.make (501.5, SiUnits.nanometer)), exitanceKwNm))
      val () = need (wienPeakVal > 75.0 andalso wienPeakVal < 90.0, "solar blackbody peak out of range")

      (* Synthetic spectrometer observations with wavelength & flux uncertainties *)
      val obsWavelengthsNm = [320.0, 450.0, 501.5, 656.28, 850.0, 1200.0, 1650.0, 2000.0]
      val obsScale = [0.96, 1.03, 0.99, 1.02, 0.97, 1.04, 0.95, 1.02]
      val obsPairs = ListPair.zip (obsWavelengthsNm, obsScale)

      val obsXUnc = Vector.fromList (List.map (fn (wNm, _) =>
        UncertainQuantity.fromValUnc {
          value = wNm, stdUnc = 18.0, unit = SiUnits.nanometer, tag = SOME "lambda"
        }) obsPairs)

      val obsYUnc = Vector.fromList (List.map (fn (wNm, sc) =>
        let
          val exactKwNm = Quantity.value (Quantity.to (planckExitance (Quantity.make (wNm, SiUnits.nanometer)), exitanceKwNm))
          val measKwNm = exactKwNm * sc
        in
          UncertainQuantity.fromValUnc {
            value = measKwNm, stdUnc = 0.06 * exactKwNm, unit = exitanceKwNm, tag = SOME "M_lambda"
          }
        end) obsPairs)

      val curveStyle : UnitPlot.series_style = {
        name = SOME "Planck 5778 K",
        color = SOME (Color.fromRgb8 (25, 95, 180)),
        marker = Plot.MarkerNone,
        lineWidthPt = SOME 2.0
      }
      val obsStyle : UnitPlot.series_style = {
        name = SOME "Spectrometer (+/-1 sigma)",
        color = SOME (Color.fromRgb8 (200, 60, 40)),
        marker = Plot.MarkerCircle,
        lineWidthPt = SOME 1.2
      }

      (* Input domain specified in micrometres while X axis displays in nanometres *)
      val up = UnitPlot.unitPlot2d {
        xAxis = UnitPlot.axis {label = "Wavelength", unit = SiUnits.nanometer},
        yAxis = UnitPlot.axis {label = "Spectral Exitance", unit = exitanceKwNm},
        title = SOME "Solar Blackbody Spectrum (T = 5778 K)",
        sizePt = SOME (480.0, 320.0),
        policy = UnitConvert.defaultPolicy,
        layers = [
          UnitPlot.fun2d curveStyle {
            xDomain = (Quantity.make (0.25, SiUnits.micrometer), Quantity.make (2.20, SiUnits.micrometer)),
            f = planckExitance
          },
          UnitPlot.errorBars2d obsStyle {
            x = obsXUnc,
            y = obsYUnc,
            k = 1.0
          }
        ]
      }

      val p2d = UnitPlot.toPlot2d up
      val book = FontBook.default ()
      val drawScene = Plot.toDraw book (Plot.single p2d)
      val svgText = Svg.toString (SvgDraw.fromDraw drawScene)
      val () = need (String.isSubstring "<svg" svgText andalso String.size svgText > 500,
                     "invalid or empty blackbody SVG output")

      val fmtUni = UnitFormat.unicodeConfig
      val report = String.concat [
        "=== Spectroscopy, Boltzmann & CGS-Gaussian Report ===\n\n",
        "-- Spectroscopy Context (H-alpha = 656.28 nm) --\n",
        "  Wavelength:  ", UnitFormat.formatQuantity fmtUni hAlphaNm, "\n",
        "  Frequency:   ", UnitFormat.formatQuantity fmtUni hAlphaThz, "\n",
        "  Wavenumber:  ", UnitFormat.formatQuantity fmtUni hAlphaInvCm, "\n",
        "  Photon E:    ", UnitFormat.formatQuantity fmtUni hAlphaEv, "\n\n",
        "-- Boltzmann Context --\n",
        "  Solar T (5778 K):   ", UnitFormat.formatQuantity fmtUni eSunEv, "\n",
        "  CMB T (2.7255 K):   ", UnitFormat.formatQuantity fmtUni eCmbMev, "\n\n",
        "-- CGS-Gaussian Electromagnetic Context --\n",
        "  e (SI):      ", UnitFormat.formatQuantity fmtUni eChargeSi, "\n",
        "  e (Gauss):   ", fmtSci (6, Quantity.value eChargeGauss), " statC (g^(1/2)*cm^(3/2)/s)\n",
        "  B (SI):      ", UnitFormat.formatQuantity fmtUni bEarthSi, "\n",
        "  B (Gauss):   ", fmtFix (4, Quantity.value bEarthGauss), " G (g^(1/2)/(cm^(1/2)*s))\n\n",
        "-- Blackbody Plot --\n",
        "  Peak exitance (501.5 nm): ", fmtFix (3, wienPeakVal), " kW/(m^2*nm)\n",
        "  SVG size (bytes):         ", Int.toString (String.size svgText), "\n"
      ]

      val (svgSz, repSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pSvg = OS.Path.concat (dir, "blackbody_spectrum.svg")
            val pRep = OS.Path.concat (dir, "spectroscopy_cgs_report.txt")
            val () = writeText (pSvg, svgText)
            val () = writeText (pRep, report)
            val s1 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s2 = Position.toInt (OS.FileSys.fileSize pRep)
            val () = need (s1 > 0 andalso s2 > 0, "empty output artifacts")
          in (s1, s2) end)
    in
      print "Spectroscopy, CGS-Gaussian & UnitPlot Blackbody Example\n";
      print ("  H-alpha: 656.28 nm = " ^ fmtFix (2, Quantity.value hAlphaThz) ^
             " THz = " ^ fmtFix (3, Quantity.value hAlphaEv) ^ " eV\n");
      print ("  50 uT = " ^ fmtFix (2, Quantity.value bEarthGauss) ^
             " G, svg=" ^ Int.toString svgSz ^ "B report=" ^ Int.toString repSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  saved: " ^ dir ^ " (blackbody_spectrum.svg, spectroscopy_cgs_report.txt)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: spectroscopy_and_cgs_gaussian [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = SpectroscopyAndCgsGaussianExample.main ()
