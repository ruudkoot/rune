(* Standalone Rune-only example: Multi-curve OIS/IBOR/FX-basis yield curve
   bootstrapping, Gatheral SVI & Hagan SABR implied volatility calibration with
   Dupire local volatility and arbitrage checks, ISDA CDS survival/default term
   structures across credit tiers, and Higham (2002) nearest correlation matrix
   repair composed into a publication-grade 2x2 figure via lib/plot ->
   PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure CurvesSurfacesAndCalibrationExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("curves_surfaces_and_calibration failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun fmt2 (x : real) : string = fmtFix (2, x)
  fun fmt4 (x : real) : string = fmtFix (4, x)
  fun fmtSci (x : real) : string =
    if not (Real.isFinite x) then "nan"
    else
      let
        val raw =
          if x < 0.0 then "-" ^ Real.fmt (StringCvt.SCI (SOME 2)) (~x)
          else Real.fmt (StringCvt.SCI (SOME 2)) x
      in
        String.map (fn #"~" => #"-" | c => c) raw
      end

  fun hasBytesPrefix (v : Word8Vector.vector, expected : Word8.word list) : bool =
    let
      fun lp (_, []) = true
        | lp (i, w :: rest) =
            i < Word8Vector.length v
            andalso Word8Vector.sub (v, i) = w
            andalso lp (i + 1, rest)
    in
      lp (0, expected)
    end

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

  fun imageLumaVariance (img : Image.t) : real =
    let
      val w = Image.width img
      val h = Image.height img
      val stepX = Int.max (1, w div 80)
      val stepY = Int.max (1, h div 60)
      fun scanY (y, n, s1, s2) =
        if y >= h then (n, s1, s2)
        else
          let
            fun scanX (x, cn, cs1, cs2) =
              if x >= w then (cn, cs1, cs2)
              else
                let
                  val (r, g, b, _) = Image.getRgba8 (img, x, y)
                  val luma =
                    0.299 * Real.fromInt (Word8.toInt r)
                    + 0.587 * Real.fromInt (Word8.toInt g)
                    + 0.114 * Real.fromInt (Word8.toInt b)
                in
                  scanX (x + stepX, cn + 1, cs1 + luma, cs2 + luma * luma)
                end
            val (n1, s1', s2') = scanX (0, n, s1, s2)
          in
            scanY (y + stepY, n1, s1', s2')
          end
      val (cnt, sum1, sum2) = scanY (0, 0, 0.0, 0.0)
    in
      if cnt < 2 then 0.0
      else
        let val mu = sum1 / Real.fromInt cnt
        in Real.max (0.0, sum2 / Real.fromInt cnt - mu * mu) end
    end

  fun readAllBytes (path : string) : Word8Vector.vector option =
    let
      val ins = BinIO.openIn path
      fun lp acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else lp (chunk :: acc)
        end
      val bytes = lp [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      SOME bytes
    end
    handle IO.Io _ => NONE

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

  fun loadPublicationBook () : FontBook.t * bool =
    let
      val paths = [
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
      ]
      fun addIf (p, b) =
        case readAllBytes p of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
      val book = List.foldl addIf (FontBook.default ()) paths
      val hasLm =
        List.exists (fn fi => String.isPrefix "Latin Modern" (#family fi)) (FontBook.faces book)
    in
      (book, hasLm)
    end

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  fun sampleGrid (lo : real, hi : real, n : int, f : real -> real) : (real * real) vector =
    Vector.tabulate (n, fn i =>
      let val x = lo + (hi - lo) * Real.fromInt i / Real.fromInt (n - 1)
      in (x, f x) end)

  fun runExample (outOpt : string option) : unit =
    let
      val (book, hasLm) = loadPublicationBook ()
      val baseTheme = PlotTheme.publication
      val base0 = #base baseTheme
      val customBase : VizTheme.t = {
        name = #name base0,
        background = #background base0,
        surface = #surface base0,
        foreground = #foreground base0,
        mutedForeground = #mutedForeground base0,
        borderColor = #borderColor base0,
        typeface = #typeface base0,
        titleSizePt = 10.2,
        subtitleSizePt = #subtitleSizePt base0,
        labelSizePt = #labelSizePt base0,
        smallSizePt = #smallSizePt base0,
        palette = #palette base0,
        colormap = #colormap base0,
        divergingColormap = #divergingColormap base0
      }
      val theme : PlotTheme.t = {
        base = customBase,
        widthPt = 395.0,
        heightPt = 242.0,
        panelBackground = #panelBackground baseTheme,
        gridColor = #gridColor baseTheme,
        minorGridColor = #minorGridColor baseTheme,
        showMajorGrid = true,
        showMinorGrid = false,
        showTopRightSpines = false,
        axisLabelSizePt = 8.4,
        tickLabelSizePt = 7.4,
        legendSizePt = 7.1,
        lineWidthPt = 1.4
      }

      val asOf = ymd (2026, 1, 5)
      val rng0 = Random.fromSeed 0w20260105
      val {market, nextGen = rng1, ...} = SyntheticMarket.standardMultiCurrency asOf rng0

      (* ---- 1. Multi-Curve OIS vs. IBOR Bootstrap & FX-Implied Cross-Currency Basis ---- *)
      val dc = BusinessCalendar.Act365Fixed
      val sofrPchip = Market.yieldCurve (market, "USD-SOFR")
      val libor3mDual = Market.yieldCurve (market, "USD-LIBOR3M")
      val (usdOisHelpers, _) = SyntheticMarket.genYieldHelpers {
        asOf = asOf, currency = Money.usd, calendar = BusinessCalendar.usFederal,
        shape = SyntheticMarket.NormalUpward, iborBasisBps = NONE, jitterBps = 0.0
      } rng1
      val sofrLogLin = YieldCurve.bootstrapDiscount {
        id = "USD-SOFR-LOGLIN", currency = Money.usd, asOf = asOf,
        dayCount = dc, interp = YieldCurve.LogLinearDiscount, helpers = usdOisHelpers
      }
      val sofrLogCub = YieldCurve.bootstrapDiscount {
        id = "USD-SOFR-LOGCUB", currency = Money.usd, asOf = asOf,
        dayCount = dc, interp = YieldCurve.LogCubicDiscount, helpers = usdOisHelpers
      }

      (* FX-swap-implied EUR/USD basis discount curve enforcing covered interest-rate parity *)
      val eurEstr = Market.yieldCurve (market, "EUR-ESTR")
      val spotEurUsd = Market.fxSpot (market, Money.eur, Money.usd)
      val fxBasisPillars = List.map (fn (lbl, yrs, basisBps) =>
        let
          val mat = BusinessCalendar.advanceTenor
            (BusinessCalendar.target2, BusinessCalendar.ModifiedFollowing)
            (asOf, BusinessCalendar.TenorYears yrs)
          val pEur = YieldCurve.discount (eurEstr, mat)
          val pUsd = YieldCurve.discount (sofrPchip, mat)
          val t = YieldCurve.yearFrac (sofrPchip, mat)
          val fwdOutright = spotEurUsd * (pEur / pUsd) * Math.exp (~basisBps * 1.0e~4 * t)
        in
          {tenorLabel = lbl, maturity = mat, outrightForward = fwdOutright}
        end) [("1Y", 1, 14.0), ("2Y", 2, 16.0), ("5Y", 5, 18.0), ("10Y", 10, 15.0)]
      val usdFxBasis = YieldCurve.bootstrapFxImpliedDiscount {
        id = "USD-EUR-BASIS", quoteCurrency = Money.usd, asOf = asOf,
        dayCount = dc, interp = YieldCurve.MonotonePchipZero,
        spotQuotePerBase = spotEurUsd, baseDiscountCurve = eurEstr,
        pillars = fxBasisPillars
      }
      val mat5y = #maturity (List.nth (fxBasisPillars, 2))
      val fwd5y = #outrightForward (List.nth (fxBasisPillars, 2))
      val cipErr =
        Real.abs (YieldCurve.discount (usdFxBasis, mat5y)
                  - (spotEurUsd / fwd5y) * YieldCurve.discount (eurEstr, mat5y))
      val () = need (cipErr < 1.0e~12, "FX-implied cross-currency basis CIP check failed")

      val zSofr10 = YieldCurve.zeroRateAtTime (sofrPchip, 10.0)
      val zLibor10 = YieldCurve.zeroRateAtTime (libor3mDual, 10.0)
      val () = need (zLibor10 > zSofr10 + 0.0010, "dual-curve LIBOR3M zero rate must exceed SOFR OIS")

      val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val cSky = Vector.sub (ColorPalette.okabeIto, 1)
      val cGreen = Vector.sub (ColorPalette.okabeIto, 2)
      val cVerm = Vector.sub (ColorPalette.okabeIto, 5)
      val cOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val cPurple = Vector.sub (ColorPalette.okabeIto, 6)

      val sofrPchipPts = sampleGrid (0.15, 30.0, 65, fn t => 100.0 * YieldCurve.zeroRateAtTime (sofrPchip, t))
      val sofrLogLinPts = sampleGrid (0.15, 30.0, 65, fn t => 100.0 * YieldCurve.zeroRateAtTime (sofrLogLin, t))
      val sofrLogCubPts = sampleGrid (0.15, 30.0, 65, fn t => 100.0 * YieldCurve.zeroRateAtTime (sofrLogCub, t))
      val liborPts = sampleGrid (0.15, 30.0, 65, fn t => 100.0 * YieldCurve.zeroRateAtTime (libor3mDual, t))
      val fwdCubPts = sampleGrid (0.15, 30.0, 65, fn t => 100.0 * YieldCurve.instForwardAtTime (sofrLogCub, t))
      val fwdLinPts = sampleGrid (0.15, 30.0, 90, fn t => 100.0 * YieldCurve.instForwardAtTime (sofrLogLin, t))

      val panel1 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "Dual-Curve USD Zero & Forward Rates" (
              Plot.withSubtitle "SOFR OIS (PCHIP/LogLin/LogCubic) vs. LIBOR3M" (
                Plot.withXLabel "Maturity (Years)" (
                  Plot.withYLabel "Rate (%)" (
                    Plot.withXLim (0.0, 30.0) (
                      Plot.withYLim (3.4, 6.2) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [
                            Plot.withLabel "SOFR (PCHIP)" (
                              Plot.withColor cBlue (Plot.withLineWidth 1.8 (Plot.line sofrPchipPts))),
                            Plot.withLabel "SOFR (LogLin)" (
                              Plot.withColor cSky (Plot.withLineWidth 1.3 (Plot.withDash [4.0, 2.5] (Plot.line sofrLogLinPts)))),
                            Plot.withLabel "SOFR (LogCub)" (
                              Plot.withColor cGreen (Plot.withLineWidth 1.4 (Plot.withDash [1.5, 2.0] (Plot.line sofrLogCubPts)))),
                            Plot.withLabel "LIBOR3M Dual" (
                              Plot.withColor cVerm (Plot.withLineWidth 1.8 (Plot.line liborPts))),
                            Plot.withLabel "Fwd (LogCub)" (
                              Plot.withColor cOrange (Plot.withLineWidth 1.5 (Plot.withDash [6.0, 2.5, 1.5, 2.5] (Plot.line fwdCubPts)))),
                            Plot.withLabel "Fwd (LogLin)" (
                              Plot.withColor cPurple (Plot.withLineWidth 1.0 (Plot.withOpacity 0.70 (Plot.line fwdLinPts))))
                          ])))))))))

      (* ---- 2. Equity SVI Implied Volatility Smiles + Dupire Local Vol + Arbitrage Check ---- *)
      val spxVol = Market.volSurface (market, "SPX-VOL")
      val spxEq = Market.equity (market, "SPX")
      val rUsd1Y = YieldCurve.zeroRateAtTime (Market.yieldCurve (market, "USD-SOFR"), 1.0)
      fun spxFwd t = #spot spxEq * Math.exp ((rUsd1Y - #dividendYield spxEq) * t)

      val arbRep = VolSurface.checkArbitrage spxVol {
        expiries = Vector.fromList [0.25, 0.5, 1.0, 2.0, 3.0, 5.0],
        forwards = Vector.fromList [spxFwd 0.25, spxFwd 0.5, spxFwd 1.0, spxFwd 2.0, spxFwd 3.0, spxFwd 5.0],
        logMoneynessGrid = Vector.tabulate (25, fn i => ~0.40 + 0.80 * Real.fromInt i / 24.0)
      }
      val () = need (#calendarFree arbRep andalso #butterflyFree arbRep,
                     "SPX-VOL SVI surface failed no-arbitrage verification")

      (* Live SVI & SABR slice calibration checks *)
      val fwd1Y = spxFwd 1.0
      val calStrikes = Vector.tabulate (9, fn i => fwd1Y * (0.80 + 0.05 * Real.fromInt i))
      val calVols = Vector.map (fn k =>
        VolSurface.impliedVolBlack spxVol {expiry = 1.0, forward = fwd1Y, strike = k}) calStrikes
      val sviFit = VolSurface.calibrateSviSlice {
        expiry = 1.0, forward = fwd1Y, strikes = calStrikes, blackVols = calVols
      }
      val () = need (#rmseVol sviFit < 5.0e~4, "SVI slice recalibration RMSE too large")

      val fxSurf = Market.volSurface (market, "EURUSD-VOL")
      val fxFwd1Y = spotEurUsd * Math.exp (rUsd1Y - YieldCurve.zeroRateAtTime (eurEstr, 1.0))
      val fxStrikes = Vector.tabulate (7, fn i => fxFwd1Y * (0.91 + 0.03 * Real.fromInt i))
      val fxVols = Vector.map (fn k =>
        VolSurface.impliedVolBlack fxSurf {expiry = 1.0, forward = fxFwd1Y, strike = k}) fxStrikes
      val sabrFit = VolSurface.calibrateSabrSlice {
        expiry = 1.0, forward = fxFwd1Y, beta = 1.0,
        strikes = fxStrikes, vols = fxVols, quoteType = VolSurface.LognormalBlack
      }
      val () = need (#rmseVol sabrFit < 5.0e~4, "SABR FX slice recalibration RMSE too large")

      fun smileCurve (t : real) : (real * real) vector =
        let val fwd = spxFwd t
        in
          sampleGrid (0.72, 1.28, 60, fn m =>
            100.0 * VolSurface.impliedVolBlack spxVol {expiry = t, forward = fwd, strike = m * fwd})
        end

      val dupire1Y =
        sampleGrid (0.76, 1.24, 50, fn m =>
          100.0 * VolSurface.localVolDupire spxVol {expiry = 1.0, forward = fwd1Y, strike = m * fwd1Y})

      val panel2 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "SPX SVI Smile & Dupire Local Vol" (
              Plot.withSubtitle "Calendar & Butterfly Check: PASS" (
                Plot.withXLabel "Moneyness (K / F)" (
                  Plot.withYLabel "Volatility (%)" (
                    Plot.withXLim (0.70, 1.30) (
                      Plot.withLegend Plot.LegendOutsideRight (
                        Plot.plot2d [
                          Plot.withLabel "SVI 3M" (
                            Plot.withColor cVerm (Plot.withLineWidth 1.7 (Plot.line (smileCurve 0.25)))),
                          Plot.withLabel "SVI 1Y" (
                            Plot.withColor cBlue (Plot.withLineWidth 1.8 (Plot.line (smileCurve 1.0)))),
                          Plot.withLabel "SVI 3Y" (
                            Plot.withColor cGreen (Plot.withLineWidth 1.6 (Plot.line (smileCurve 3.0)))),
                          Plot.withLabel "SVI 5Y" (
                            Plot.withColor cPurple (Plot.withLineWidth 1.5 (Plot.line (smileCurve 5.0)))),
                          Plot.withLabel "Dupire 1Y" (
                            Plot.withColor cOrange (Plot.withLineWidth 1.6 (Plot.withDash [5.0, 2.5] (Plot.line dupire1Y))))
                        ]))))))))

      (* ---- 3. ISDA CDS Survival & Cumulative Default Probability Term Structures ---- *)
      val ccAaa = Market.creditCurve (market, "SOV-AAA")
      val ccAa = Market.creditCurve (market, "RUNE-BANK")
      val ccBbb = Market.creditCurve (market, "ACME-CORP")
      val ccHy = Market.creditCurve (market, "HIGH-YIELD")

      val () = need (CreditCurve.survivalAtTime (ccAaa, 10.0) > CreditCurve.survivalAtTime (ccAa, 10.0)
                     andalso CreditCurve.survivalAtTime (ccAa, 10.0) > CreditCurve.survivalAtTime (ccBbb, 10.0)
                     andalso CreditCurve.survivalAtTime (ccBbb, 10.0) > CreditCurve.survivalAtTime (ccHy, 10.0),
                     "ISDA credit tier survival ordering violated")

      fun survPts cc = sampleGrid (0.0, 10.0, 60, fn t => 100.0 * CreditCurve.survivalAtTime (cc, t))
      fun pdPts cc = sampleGrid (0.0, 10.0, 60, fn t => 100.0 * (1.0 - CreditCurve.survivalAtTime (cc, t)))

      val panel3 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "ISDA CDS Survival & Default Curves" (
              Plot.withSubtitle "Solid: Survival S(0,t) | Dashed: Cum. PD(0,t)" (
                Plot.withXLabel "Horizon (Years)" (
                  Plot.withYLabel "Probability (%)" (
                    Plot.withXLim (0.0, 10.0) (
                      Plot.withYLim (0.0, 102.0) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [
                            Plot.withLabel "AAA S(t)" (
                              Plot.withColor cBlue (Plot.withLineWidth 1.7 (Plot.line (survPts ccAaa)))),
                            Plot.withLabel "AA S(t)" (
                              Plot.withColor cGreen (Plot.withLineWidth 1.7 (Plot.line (survPts ccAa)))),
                            Plot.withLabel "BBB S(t)" (
                              Plot.withColor cOrange (Plot.withLineWidth 1.7 (Plot.line (survPts ccBbb)))),
                            Plot.withLabel "HY-B S(t)" (
                              Plot.withColor cVerm (Plot.withLineWidth 1.8 (Plot.line (survPts ccHy)))),
                            Plot.withLabel "BBB PD(t)" (
                              Plot.withColor cOrange (Plot.withLineWidth 1.4 (Plot.withDash [4.0, 2.5] (Plot.line (pdPts ccBbb))))),
                            Plot.withLabel "HY-B PD(t)" (
                              Plot.withColor cVerm (Plot.withLineWidth 1.5 (Plot.withDash [4.0, 2.5] (Plot.line (pdPts ccHy)))))
                          ])))))))))

      (* ---- 4. Higham-Repaired Cross-Asset Correlation Matrix Heatmap ---- *)
      val cmFull = Market.correlations market
      val selFactors = Vector.fromList [
        "IR:USD", "IR:EUR", "FX:EUR/USD", "EQ:SPX", "EQ:SX5E",
        "CR:RUNE-BANK", "CR:ACME-CORP", "CR:HIGH-YIELD"
      ]
      val shortLabels = Vector.fromList [
        "USD", "EUR", "EURUSD", "SPX", "SX5E", "AA", "BBB", "HY"
      ]
      val nFac = Vector.length selFactors

      (* Build desk-stressed correlation matrix with realistic cross-asset structure
         and an inconsistent stress block that requires Higham (2002) PSD repair. *)
      val rawCorrRows = Vector.fromList [
        Vector.fromList [ 1.00,  0.68, ~0.24, ~0.35, ~0.28,  0.18,  0.25,  0.32],
        Vector.fromList [ 0.68,  1.00,  0.22, ~0.22, ~0.30,  0.14,  0.20,  0.26],
        Vector.fromList [~0.24,  0.22,  1.00,  0.30,  0.38, ~0.12, ~0.18, ~0.25],
        Vector.fromList [~0.35, ~0.22,  0.30,  1.00,  0.84, ~0.48, ~0.62, ~0.88],
        Vector.fromList [~0.28, ~0.30,  0.38,  0.84,  1.00, ~0.42, ~0.56, ~0.72],
        Vector.fromList [ 0.18,  0.14, ~0.12, ~0.48, ~0.42,  1.00,  0.76,  0.58],
        Vector.fromList [ 0.25,  0.20, ~0.18, ~0.62, ~0.56,  0.76,  1.00,  0.74],
        Vector.fromList [ 0.32,  0.26, ~0.25, ~0.88, ~0.72,  0.58,  0.74,  1.00]
      ]
      (* Blend 30% of live standardMultiCurrency correlations with 70% desk stress
         and inject an explicit non-PSD pair to exercise Higham repair live. *)
      val stressedMat = Tensor.tabulate TensorDtype.f64 ([nFac, nFac], fn [i, j] =>
        if i = j then 1.0
        else if (i = 3 andalso j = 7) orelse (i = 7 andalso j = 3) then ~0.96
        else if (i = 0 andalso j = 3) orelse (i = 3 andalso j = 0) then ~0.85
        else if (i = 0 andalso j = 7) orelse (i = 7 andalso j = 0) then ~0.75
        else
          let
            val fi = Vector.sub (selFactors, i)
            val fj = Vector.sub (selFactors, j)
            val baseC = Market.correlationOf (cmFull, fi, fj)
            val deskC = Vector.sub (Vector.sub (rawCorrRows, i), j)
          in
            0.30 * baseC + 0.70 * deskC
          end | _ => 0.0)
      val wasNonPsd =
        (ignore (Market.correlationFromMatrix (selFactors, stressedMat)); false)
        handle Money.FinanceError _ => true
      val () = need (wasNonPsd, "expected stressed correlation matrix to require Higham PSD repair")

      val repairedCm = Market.nearestCorrelationMatrix {maxIters = 120, tol = 1.0e~10} (selFactors, stressedMat)
      val repMat = Market.correlationMatrix repairedCm
      val cholL = Market.choleskyFactor repairedCm
      val recon = Blas.matmul (cholL, Tensor.transpose cholL)
      fun maxDiff (m1, m2) =
        let
          fun lp (i, j, mx) =
            if i >= nFac then mx
            else if j >= nFac then lp (i + 1, 0, mx)
            else lp (i, j + 1, Real.max (mx, Real.abs (Tensor.get (m1, [i, j]) - Tensor.get (m2, [i, j]))))
        in lp (0, 0, 0.0) end
      val cholErr = maxDiff (repMat, recon)
      val highamDelta = maxDiff (stressedMat, repMat)
      val () = need (cholErr < 1.0e~10 andalso highamDelta > 1.0e~4,
                     "Higham repair / Cholesky reconstruction verification failed")

      (* Reverse rows and yLabels so (USD, USD) sits at top-left (standard matrix layout). *)
      val revYLabels = Vector.tabulate (nFac, fn r => Vector.sub (shortLabels, nFac - 1 - r))
      val heatData = Vector.tabulate (nFac, fn r =>
        let val srcRow = nFac - 1 - r
        in Vector.tabulate (nFac, fn c => Tensor.get (repMat, [srcRow, c])) end)

      val panel4 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "Higham-Repaired Cross-Asset Correlation" (
              Plot.withSubtitle ("PSD Repair max|dRho|=" ^ fmt2 highamDelta ^ " | Chol err=" ^ fmtSci cholErr) (
                Plot.withLegend Plot.LegendNone (
                  Plot.plot2d [
                    Plot.withColormap ColorPalette.coolwarm (
                      Plot.heatmap {
                        xLabels = shortLabels,
                        yLabels = revYLabels,
                        annotate = true
                      } heatData)
                  ])))))

      (* ---- 5. Compose 2x2 Publication Figure & Export PNG / SVG 2 / PDF 2.0 ---- *)
      val figure = Plot.grid {rows = 2, cols = 2, gapPt = 14.0} [panel1, panel2, panel3, panel4]

      val cf = Plot.compile book figure
      val () = need (Vector.length (#panels2d cf) = 4 andalso Vector.length (#panels3d cf) = 0,
                     "expected 4 2D panels in compiled figure")
      val pv0 = Vector.sub (#panels2d cf, 0)
      val pScreen = #dataToScreen pv0 (10.0, 100.0 * zSofr10)
      val () = need (
        case #screenToData pv0 pScreen of
          SOME (rx, ry) => approx (1.0e~5, rx, 10.0) andalso approx (1.0e~5, ry, 100.0 * zSofr10)
        | NONE => false,
        "panel 0 coordinate transform round-trip failed")
      val hits0 = Plot.hitTestFigure (cf, pScreen, 5.0)
      val hitSofrOk =
        List.exists (fn Plot.HitCurve2d {panelId = 0, series = "SOFR (PCHIP)", ...} => true | _ => false) hits0
      val () = need (hitSofrOk, "hitTestFigure did not identify SOFR Zero curve")

      val drawScene = #scene cf
      val rasterOpts : DrawRaster.options = {
        dpi = 72.0,
        tolerancePx = 0.20,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
      val rasterImg = DrawRaster.rasterize rasterOpts drawScene
      val imgW = Image.width rasterImg
      val imgH = Image.height rasterImg
      val lumaVar = imageLumaVariance rasterImg
      val () = need (imgW > 650 andalso imgH > 400 andalso lumaVar > 50.0,
                     "rasterized PNG dimensions or pixel variance check failed")
      val pngBytes = Png.encode rasterImg
      val () = need (hasBytesPrefix (pngBytes, [0w137, 0w80, 0w78, 0w71, 0w13, 0w10, 0w26, 0w10]),
                     "invalid PNG magic signature")
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = imgW andalso #height pngHdr = imgH, "PNG header mismatch")

      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune Finance: Multi-Curve, Volatility Surfaces & Correlation Calibration",
        author = SOME "Rune Finance Example",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) drawScene
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
      val pdfDoc = Pdf.parse pdfBytes
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0
                     andalso Pdf.pageCount pdfDoc = 1
                     andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc
                     andalso List.null pdfDiags,
                     "PDF 2.0 validation failed")

      val (pngSz, svgSz, pdfSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pPng = OS.Path.concat (dir, "curves_surfaces_and_calibration.png")
            val pSvg = OS.Path.concat (dir, "curves_surfaces_and_calibration.svg")
            val pPdf = OS.Path.concat (dir, "curves_surfaces_and_calibration.pdf")
            val () = writeBytes (pPng, pngBytes)
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val s1 = Position.toInt (OS.FileSys.fileSize pPng)
            val s2 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s3 = Position.toInt (OS.FileSys.fileSize pPdf)
            val () = need (s1 = Word8Vector.length pngBytes
                           andalso s2 = String.size svgText
                           andalso s3 = Word8Vector.length pdfBytes,
                           "output file size mismatch")
          in (s1, s2, s3) end)
    in
      print "Finance Example 1: Curves, Volatility Surfaces & Correlation Calibration\n";
      print ("  asOf=" ^ CalendarFormat.toIsoDate asOf ^
             " usdSofr10Y=" ^ fmt4 (100.0 * zSofr10) ^ "%" ^
             " usdLibor3m10Y=" ^ fmt4 (100.0 * zLibor10) ^ "%" ^
             " fxBasisCipErr=" ^ fmtSci cipErr ^ "\n");
      print ("  vol-calibration: spxArbFree=" ^ Bool.toString (#calendarFree arbRep andalso #butterflyFree arbRep) ^
             " sviRmse=" ^ fmtSci (#rmseVol sviFit) ^
             " sabrFxRmse=" ^ fmtSci (#rmseVol sabrFit) ^ "\n");
      print ("  credit-10y-surv: AAA=" ^ fmt2 (100.0 * CreditCurve.survivalAtTime (ccAaa, 10.0)) ^ "%" ^
             " AA=" ^ fmt2 (100.0 * CreditCurve.survivalAtTime (ccAa, 10.0)) ^ "%" ^
             " BBB=" ^ fmt2 (100.0 * CreditCurve.survivalAtTime (ccBbb, 10.0)) ^ "%" ^
             " HY=" ^ fmt2 (100.0 * CreditCurve.survivalAtTime (ccHy, 10.0)) ^ "%\n");
      print ("  correlation-higham: factors=" ^ Int.toString nFac ^
             " nonPsdInput=" ^ Bool.toString wasNonPsd ^
             " repairDelta=" ^ fmt4 highamDelta ^
             " cholErr=" ^ fmtSci cholErr ^ "\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm ^
             " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")" ^
             " svg2=" ^ Int.toString svgSz ^ "B(diags=0)" ^
             " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (curves_surfaces_and_calibration.png, .svg, .pdf)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: curves_surfaces_and_calibration [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = CurvesSurfacesAndCalibrationExample.main ()
