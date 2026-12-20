(* Standalone Rune-only example: Composable Contract combinators, lossless
   Instrument.toContract lowering, closed-form BSM & Little-Trap Heston Fourier
   pricing, 1D Crank-Nicolson-Rannacher-PSOR PDE (American Put early-exercise
   premium & Down-and-Out Barrier), correlated HW1F + Equity & Andersen QE
   Heston Monte Carlo, LSM Bermudan pricing, and antithetic 1/sqrt(N) SE
   convergence composed into a 2x2 publication figure via lib/plot +
   PlotCalendar -> PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure ContractsMcAndPdeExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("contracts_mc_and_pde failed: " ^ msg)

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

  fun buildSingleEquityMarket (asOf : CivilDate.t, spot : real, rate : real, divYield : real, vol : real) : Market.t =
    let
      val dc = BusinessCalendar.Act365Fixed
      val yc = YieldCurve.flat {
        id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = rate, dayCount = dc
      }
      val surf = VolSurface.flatBlack {
        id = "EQ-VOL", asOf = asOf, dayCount = dc, vol = vol
      }
      val m0 = Market.empty asOf
      val m1 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (m0, yc), Money.usd, "USD-OIS")
      val m2 = Market.withVolSurface (m1, surf)
    in
      Market.withEquity (m2, {
        ticker = "EQ1", currency = Money.usd, spot = spot, dividendYield = divYield,
        discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQ-VOL"
      })
    end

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
      val d1y = ymd (2027, 1, 5)
      val d2y = ymd (2028, 1, 5)

      val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val cSky = Vector.sub (ColorPalette.okabeIto, 1)
      val cGreen = Vector.sub (ColorPalette.okabeIto, 2)
      val cVerm = Vector.sub (ColorPalette.okabeIto, 5)
      val cOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val cGray = Color.fromRgb8 (100, 116, 139)

      (* ---- 1. Panel 1: American Put Early-Exercise Premium & Barrier PDE Profile ---- *)
      val strikeK = 100.0
      val ratePde = 0.05
      val divPde = 0.00
      val volPde = 0.25
      val barrierLevel = 76.0
      val pdeCfg : Pricing.pde_config = {
        spaceNodes = 100, timeSteps = 50, rannacherSteps = 4, stdDevs = 5.5
      }

      val amPutInst = Instrument.EquityOption {
        ticker = "EQ1", optionKind = Instrument.Put,
        exercise = Instrument.AmericanExercise {gridSteps = 50},
        barrier = NONE, asian = NONE,
        contracts = 1.0, strike = strikeK, expiryDate = d1y, settlementDate = d1y
      }
      val daoPutInst = Instrument.EquityOption {
        ticker = "EQ1", optionKind = Instrument.Put,
        exercise = Instrument.EuropeanExercise,
        barrier = SOME {kind = Instrument.DownAndOut, level = barrierLevel, rebate = 0.0, observationDates = NONE},
        asian = NONE,
        contracts = 1.0, strike = strikeK, expiryDate = d1y, settlementDate = d1y
      }

      val spotGrid = Vector.fromList [
        70.0, 73.0, 76.0, 78.0, 81.0, 85.0, 90.0, 95.0,
        100.0, 105.0, 110.0, 116.0, 123.0, 130.0
      ]
      val eurPutPts = Vector.map (fn s =>
        let
          val g = Pricing.blackScholes {
            optionKind = Instrument.Put, spot = s, strike = strikeK,
            rate = ratePde, divYield = divPde, vol = volPde, expiry = 1.0
          }
        in (s, #price g) end) spotGrid

      val intrPutPts = Vector.map (fn s => (s, Real.max (strikeK - s, 0.0))) spotGrid

      val amPutPts = Vector.map (fn s =>
        let
          val mS = buildSingleEquityMarket (asOf, s, ratePde, divPde, volPde)
          val v = Pricing.priceInstrument (Pricing.Pde1d pdeCfg) {
            market = mS, fixings = Market.emptyFixings, reportingCurrency = Money.usd
          } amPutInst
        in (s, #amount (#npv v)) end) spotGrid

      val daoPutPts = Vector.map (fn s =>
        if s <= barrierLevel then (s, 0.0)
        else
          let
            val mS = buildSingleEquityMarket (asOf, s, ratePde, divPde, volPde)
            val v = Pricing.priceInstrument (Pricing.Pde1d pdeCfg) {
              market = mS, fixings = Market.emptyFixings, reportingCurrency = Money.usd
            } daoPutInst
          in (s, #amount (#npv v)) end) spotGrid

      (* Verify American >= European >= Down-and-Out and strict early-exercise premium ITM *)
      val mAtm = buildSingleEquityMarket (asOf, 100.0, ratePde, divPde, volPde)
      val eurAtm = #price (Pricing.blackScholes {
        optionKind = Instrument.Put, spot = 100.0, strike = strikeK,
        rate = ratePde, divYield = divPde, vol = volPde, expiry = 1.0
      })
      val amAtmPde = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d pdeCfg) {
        market = mAtm, fixings = Market.emptyFixings, reportingCurrency = Money.usd
      } amPutInst))
      val amItmPde = #2 (Vector.sub (amPutPts, 2))  (* S = 76 *)
      val eurItmBsm = #2 (Vector.sub (eurPutPts, 2))
      val daoAtmPde = #2 (Vector.sub (daoPutPts, 8)) (* S = 100 *)
      val () = need (amAtmPde > eurAtm andalso amItmPde > eurItmBsm + 1.0
                     andalso daoAtmPde > 0.5 andalso daoAtmPde < eurAtm,
                     "American/European/Barrier put dominance check failed")

      (* Also verify LSM Bermudan Put via Contract.Anytime & bespoke Contract combinator *)
      val bermDates = Vector.tabulate (12, fn i =>
        CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
          (asOf, {years = 0, months = i + 1, weeks = 0, days = 0}))
      val bermPutInst = Instrument.EquityOption {
        ticker = "EQ1", optionKind = Instrument.Put,
        exercise = Instrument.BermudanExercise bermDates,
        barrier = NONE, asian = NONE,
        contracts = 1.0, strike = strikeK, expiryDate = d1y, settlementDate = d1y
      }
      val bermContract = Contract.simplify (Instrument.toContract {
        asOf = asOf, market = mAtm, fixings = Market.emptyFixings
      } bermPutInst)
      val () = Contract.validate bermContract
      val lsmCfg : MonteCarlo.config = {
        numPaths = 1024, antithetic = true, seed = 0w20260201,
        timeGrid = NONE, maxStepsPerYear = 12,
        model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                 currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 3}
      }
      val lsmEst = MonteCarlo.priceContract lsmCfg {
        market = mAtm, fixings = Market.emptyFixings,
        reportingCurrency = Money.usd, contract = bermContract
      }
      val () = need (Real.abs (#amount (#mean lsmEst) - amAtmPde) < 1.2,
                     "LSM Bermudan put diverged from PSOR American PDE")

      (* Bespoke Contract.t: 4-quarter Equity Range-Accrual Coupon Note with Knock-Out *)
      val rangeDates = [
        ymd (2026, 4, 6), ymd (2026, 7, 6), ymd (2026, 10, 5), d1y
      ]
      val spotObs = Contract.EquitySpotObs "EQ1"
      val inRangeCond = Contract.AndCond (
        Contract.GeObs (spotObs, Contract.Const 85.0),
        Contract.LeObs (spotObs, Contract.Const 120.0))
      val rangeNote = Contract.simplify (
        Contract.Until (
          Contract.GtObs (spotObs, Contract.Const 135.0),
          Contract.allOf (
            List.map (fn dt =>
              Contract.When (Contract.AtDate dt,
                Contract.Cond (inRangeCond,
                  Contract.Scale (Contract.Const 2.5, Contract.One Money.usd),
                  Contract.Zero))) rangeDates)))
      val () = Contract.validate rangeNote
      val rangeVal = Pricing.priceContract lsmCfg {
        market = mAtm, fixings = Market.emptyFixings, reportingCurrency = Money.usd
      } rangeNote
      val () = need (#amount (#npv rangeVal) > 2.0 andalso #amount (#npv rangeVal) < 10.0,
                     "bespoke range-accrual Contract valuation out of expected bounds")

      val panel1 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "1D PDE: American & Barrier Put" (
              Plot.withSubtitle "CN-Rannacher-PSOR (K=100, T=1Y, B=76)" (
                Plot.withXLabel "Spot Price (S)" (
                  Plot.withYLabel "Option Value (USD)" (
                    Plot.withXLim (70.0, 130.0) (
                      Plot.withYLim (0.0, 32.0) (
                        Plot.withLegend Plot.LegendOutsideRight (
                          Plot.plot2d [
                            Plot.withLabel "American (PSOR)" (
                              Plot.withColor cBlue (Plot.withLineWidth 1.9 (Plot.line amPutPts))),
                            Plot.withLabel "European (BSM)" (
                              Plot.withColor cOrange (Plot.withLineWidth 1.6 (Plot.withDash [5.0, 2.5] (Plot.line eurPutPts)))),
                            Plot.withLabel "Barrier (B=76)" (
                              Plot.withColor cGreen (Plot.withLineWidth 1.8 (Plot.line daoPutPts))),
                            Plot.withLabel "Intrinsic" (
                              Plot.withColor cGray (Plot.withLineWidth 1.1 (Plot.withDash [2.0, 2.5] (Plot.line intrPutPts)))),
                            Plot.withColor cVerm (Plot.withLineWidth 0.9 (Plot.withDash [3.0, 2.5] (Plot.vline barrierLevel)))
                          ])))))))))

      (* ---- 2. Panel 2: Heston Little-Trap Fourier vs. Andersen QE Monte Carlo Smile ---- *)
      val hRate = 0.04
      val hDiv = 0.01
      val hSpot = 100.0
      val hExpiry = 1.0
      val hDf = Math.exp (~hRate * hExpiry)
      val hFwd = hSpot * Math.exp ((hRate - hDiv) * hExpiry)
      val hParams : Pricing.heston_params = {
        v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.50, rho = ~0.70
      }

      val fourierKs = Vector.tabulate (41, fn i => 76.0 + 48.0 * Real.fromInt i / 40.0)
      val fourierSmilePts = Vector.map (fn k =>
        let
          val kind = if k < hFwd then Instrument.Put else Instrument.Call
          val px = Pricing.hestonEuropean hParams {
            optionKind = kind, spot = hSpot, strike = k,
            rate = hRate, divYield = hDiv, expiry = hExpiry
          }
          val iv = Pricing.impliedVolBlack {
            optionKind = kind, forward = hFwd, strike = k,
            discountFactor = hDf, expiry = hExpiry, targetPrice = px
          }
        in (k, 100.0 * iv) end) fourierKs

      (* Single Andersen QE Heston MC cube across 2048 antithetic paths *)
      val mHeston = buildSingleEquityMarket (asOf, hSpot, hRate, hDiv, 0.20)
      val hDates = MonteCarlo.buildTimeGrid {
        asOf = asOf, horizon = d1y, requiredDates = Vector.fromList [d1y], maxStepsPerYear = 18
      }
      val hMcCfg : MonteCarlo.config = {
        numPaths = 2048, antithetic = true, seed = 0w20260202,
        timeGrid = SOME hDates, maxStepsPerYear = 18,
        model = {
          defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
          currencyHw1f = [],
          equityModels = [("EQ1", MonteCarlo.HestonQe {
            v0 = #v0 hParams, kappa = #kappa hParams, theta = #theta hParams,
            xi = #xi hParams, rhoSpotVar = #rho hParams
          })],
          lsmPolynomialDegree = 2
        }
      }
      val hCube = MonteCarlo.simulate hMcCfg {
        market = mHeston,
        dependencies = Money.idsFromList [Money.YieldCurveId "USD-OIS", Money.EquitySpotId "EQ1"],
        dates = hDates
      }
      val lastStep = Vector.length (MonteCarlo.cubeDates hCube) - 1
      val nHPaths = MonteCarlo.cubePaths hCube
      val nHPairs = nHPaths div 2

      val mcStrikes = Vector.fromList [80.0, 85.0, 90.0, 95.0, 100.0, 105.0, 110.0, 115.0, 120.0]
      val maxSmileErrR = ref 0.0
      val qeErrBars = Vector.map (fn k =>
        let
          val kind = if k < hFwd then Instrument.Put else Instrument.Call
          fun payoff s =
            case kind of
              Instrument.Call => Real.max (s - k, 0.0)
            | Instrument.Put => Real.max (k - s, 0.0)
          fun pairAvg p =
            let
              val s1 = MonteCarlo.equitySpotAt hCube {ticker = "EQ1", stepIdx = lastStep, pathIdx = 2 * p}
              val s2 = MonteCarlo.equitySpotAt hCube {ticker = "EQ1", stepIdx = lastStep, pathIdx = 2 * p + 1}
            in 0.5 * hDf * (payoff s1 + payoff s2) end
          val samples = Vector.tabulate (nHPairs, pairAvg)
          val sm = Stats.summarize samples
          val meanPx = #mean sm
          val sePx = #sd sm / Math.sqrt (Real.fromInt nHPairs)
          val intr =
            case kind of
              Instrument.Call => Real.max (hDf * (hFwd - k), 0.0)
            | Instrument.Put => Real.max (hDf * (k - hFwd), 0.0)
          fun pxToIv px =
            100.0 * Pricing.impliedVolBlack {
              optionKind = kind, forward = hFwd, strike = k,
              discountFactor = hDf, expiry = hExpiry,
              targetPrice = Real.max (intr + 1.0e~6, px)
            }
          val ivMid = pxToIv meanPx
          val ivLo = pxToIv (meanPx - 1.96 * sePx)
          val ivHi = pxToIv (meanPx + 1.96 * sePx)
          val refPx = Pricing.hestonEuropean hParams {
            optionKind = kind, spot = hSpot, strike = k,
            rate = hRate, divYield = hDiv, expiry = hExpiry
          }
          val refIv = pxToIv refPx
          val diff = Real.abs (ivMid - refIv)
          val () = if diff > !maxSmileErrR then maxSmileErrR := diff else ()
        in
          {x = k, y = ivMid, yLo = ivLo, yHi = ivHi}
        end) mcStrikes
      val () = need (!maxSmileErrR < 1.2, "Andersen QE Heston smile deviated from Little-Trap Fourier")

      val panel2 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "Heston Smile: Fourier vs. QE MC" (
              Plot.withSubtitle "Little-Trap Fourier vs. 2048-Path QE (95% CI)" (
                Plot.withXLabel "Strike (K)" (
                  Plot.withYLabel "Implied Volatility (%)" (
                    Plot.withXLim (75.0, 125.0) (
                      Plot.withLegend Plot.LegendOutsideRight (
                        Plot.plot2d [
                          Plot.withLabel "Fourier Exact" (
                            Plot.withColor cBlue (Plot.withLineWidth 1.9 (Plot.line fourierSmilePts))),
                          Plot.withLabel "QE MC (95% CI)" (
                            Plot.withColor cVerm (
                              Plot.withMarker (Plot.MarkerCircle, 3.0) (
                                Plot.withLineWidth 1.3 (Plot.errorBars qeErrBars))))
                        ]))))))))

      (* ---- 3. Panel 3: Correlated HW1F + Equity Sample Paths over Calendar Dates ---- *)
      val {market = stdMarket, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w20260203)
      val spxDates = MonteCarlo.buildTimeGrid {
        asOf = asOf, horizon = d2y, requiredDates = Vector.fromList [d1y, d2y], maxStepsPerYear = 18
      }
      val hwMcCfg : MonteCarlo.config = {
        numPaths = 512, antithetic = true, seed = 0w20260204,
        timeGrid = SOME spxDates, maxStepsPerYear = 18,
        model = MonteCarlo.defaultModelSpec
      }
      val spxCube = MonteCarlo.simulate hwMcCfg {
        market = stdMarket,
        dependencies = Money.idsFromList [
          Money.YieldCurveId "USD-SOFR", Money.EquitySpotId "SPX", Money.VolSurfaceId "SPX-VOL"
        ],
        dates = spxDates
      }
      val simDates = MonteCarlo.cubeDates spxCube
      val nSteps = Vector.length simDates
      val nSimPaths = MonteCarlo.cubePaths spxCube

      (* Verify HW1F exact initial yield-curve fit at T = 1Y via discounted bond numeraire *)
      val usdSofr = Market.yieldCurve (stdMarket, "USD-SOFR")
      val df1yExact = YieldCurve.discount (usdSofr, d1y)
      val hw1yMean =
        let
          val sum =
            let
              fun lp (p, acc) =
                if p >= nSimPaths then acc
                else
                  let
                    val p01 = MonteCarlo.hw1fBondPrice spxCube {
                      currency = Money.usd, stepIdx = 0, pathIdx = p, maturity = d1y
                    }
                  in lp (p + 1, acc + p01) end
            in lp (0, 0.0) end
        in sum / Real.fromInt nSimPaths end
      val () = need (approx (1.0e~12, hw1yMean, df1yExact),
                     "HW1F t=0 affine bond price must match USD-SOFR discount exactly")

      val calAx = PlotCalendar.dateAxis {
        system = CalendarSystem.Gregorian,
        locale = CalendarFormat.enUsLocale,
        first = Vector.sub (simDates, 0),
        last = Vector.sub (simDates, nSteps - 1),
        targetTicks = 5
      }

      val fanStats = Vector.tabulate (nSteps, fn step =>
        let
          val d = Vector.sub (simDates, step)
          val xs = Vector.tabulate (nSimPaths, fn p =>
            MonteCarlo.equitySpotAt spxCube {ticker = "SPX", stepIdx = step, pathIdx = p})
          val qs = Stats.quantiles Stats.R7 (xs, Vector.fromList [0.05, 0.50, 0.95])
          val q05 = Vector.sub (qs, 0)
          val q50 = Vector.sub (qs, 1)
          val q95 = Vector.sub (qs, 2)
          val fwd = Market.equityForward (stdMarket, "SPX", d)
        in
          {date = d, x = PlotCalendar.dateToX calAx d, q05 = q05, q50 = q50, q95 = q95, fwd = fwd}
        end)

      val fanRibbon = Vector.map (fn r => {x = #x r, yLo = #q05 r, yHi = #q95 r}) fanStats
      val medSeries = Vector.map (fn r => {date = #date r, value = #q50 r}) fanStats
      val fwdSeries = Vector.map (fn r => {date = #date r, value = #fwd r}) fanStats

      fun pathSeries (pIdx : int) : real CalendarSeries.timed vector =
        Vector.tabulate (nSteps, fn step =>
          {date = Vector.sub (simDates, step),
           value = MonteCarlo.equitySpotAt spxCube {ticker = "SPX", stepIdx = step, pathIdx = pIdx}})

      val samplePathLayers =
        List.map (fn (idx, lblOpt) =>
          let
            val base = Plot.withColor cGray (
              Plot.withOpacity 0.45 (
                Plot.withLineWidth 0.85 (PlotCalendar.timeSeries2d calAx (pathSeries idx))))
          in
            case lblOpt of
              SOME lbl => Plot.withLabel lbl base
            | NONE => base
          end) [(0, SOME "Sample Paths (5)"), (6, NONE), (14, NONE), (22, NONE), (30, NONE)]

      val panel3 =
        Plot.single (
          PlotCalendar.applyDateXAxis calAx (
            Plot.withTheme theme (
              Plot.withTitle "Correlated HW1F + SPX Paths" (
                Plot.withSubtitle "512 Joint Scenarios: 5%-95% Fan & Forward" (
                  Plot.withYLabel "SPX Index Level" (
                    Plot.withLegend Plot.LegendOutsideRight (
                      Plot.plot2d (
                        [Plot.withLabel "5%-95% Fan" (
                           Plot.withFillColor cSky (Plot.ribbon fanRibbon))]
                        @ samplePathLayers
                        @ [
                          Plot.withLabel "Median" (
                            Plot.withColor cBlue (Plot.withLineWidth 2.0 (PlotCalendar.timeSeries2d calAx medSeries))),
                          Plot.withLabel "Forward E[S]" (
                            Plot.withColor cVerm (Plot.withLineWidth 1.5 (Plot.withDash [4.5, 2.5] (PlotCalendar.timeSeries2d calAx fwdSeries))))
                        ]))))))))

      (* ---- 4. Panel 4: Monte Carlo SE Convergence (1/sqrt(N)) & Antithetic VR ---- *)
      val convCallInst = Instrument.EquityOption {
        ticker = "EQ1", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
        contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val convContract = Contract.simplify (Instrument.toContract {
        asOf = asOf, market = mAtm, fixings = Market.emptyFixings
      } convCallInst)
      val convRefPx = #price (Pricing.blackScholes {
        optionKind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = ratePde, divYield = divPde, vol = volPde, expiry = 1.0
      })

      val pathCounts = Vector.fromList [128, 256, 512, 1024, 2048, 4096]
      fun runConv (anti : bool) : (real * real) vector * MonteCarlo.mc_estimate =
        let
          val ests = Vector.map (fn nP =>
            let
              val cfg : MonteCarlo.config = {
                numPaths = nP, antithetic = anti, seed = 0w20260205,
                timeGrid = NONE, maxStepsPerYear = 4,
                model = {defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
                         currencyHw1f = [], equityModels = [], lsmPolynomialDegree = 2}
              }
            in
              (Real.fromInt nP,
               MonteCarlo.priceContract cfg {
                 market = mAtm, fixings = Market.emptyFixings,
                 reportingCurrency = Money.usd, contract = convContract
               })
            end) pathCounts
          val pts = Vector.map (fn (nR, e) => (nR, #stdError e)) ests
          val lastEst = #2 (Vector.sub (ests, Vector.length ests - 1))
        in
          (pts, lastEst)
        end

      val (stdSePts, std4096) = runConv false
      val (antiSePts, anti4096) = runConv true
      val se128Std = #2 (Vector.sub (stdSePts, 0))
      val refSlopePts = Vector.map (fn nP =>
        let val nR = Real.fromInt nP
        in (nR, se128Std * Math.sqrt (128.0 / nR)) end) pathCounts

      val vrRatio = #stdError std4096 / #stdError anti4096
      val () = need (vrRatio > 1.25
                     andalso Real.abs (#amount (#mean anti4096) - convRefPx) < 3.5 * #stdError anti4096,
                     "Monte Carlo antithetic variance reduction or BSM convergence failed")

      val convXTicks : VizScale.tick list = [
        {value = 128.0, label = "128", major = true},
        {value = 256.0, label = "256", major = true},
        {value = 512.0, label = "512", major = true},
        {value = 1024.0, label = "1k", major = true},
        {value = 2048.0, label = "2k", major = true},
        {value = 4096.0, label = "4k", major = true}
      ]
      val convYTicks : VizScale.tick list = [
        {value = 0.2, label = "0.2", major = true},
        {value = 0.3, label = "0.3", major = true},
        {value = 0.5, label = "0.5", major = true},
        {value = 0.8, label = "0.8", major = true},
        {value = 1.2, label = "1.2", major = true}
      ]

      val panel4 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "MC SE Convergence & Antithetic VR" (
              Plot.withSubtitle ("1/sqrt(N) Log-Log (VR=" ^ fmt2 vrRatio ^ "x at N=4096)") (
                Plot.withXLabel "Simulation Paths (N)" (
                  Plot.withYLabel "Standard Error (USD)" (
                    Plot.withXScale VizScale.Log10 (
                      Plot.withYScale VizScale.Log10 (
                        Plot.withXTicks (SOME convXTicks) (
                          Plot.withYTicks (SOME convYTicks) (
                            Plot.withLegend Plot.LegendOutsideRight (
                              Plot.plot2d [
                                Plot.withLabel "Standard MC" (
                                  Plot.withColor cVerm (
                                    Plot.withMarker (Plot.MarkerSquare, 3.0) (
                                      Plot.withLineWidth 1.7 (Plot.line stdSePts)))),
                                Plot.withLabel "Antithetic MC" (
                                  Plot.withColor cBlue (
                                    Plot.withMarker (Plot.MarkerCircle, 3.0) (
                                      Plot.withLineWidth 1.8 (Plot.line antiSePts)))),
                                Plot.withLabel "O(1/sqrt(N))" (
                                  Plot.withColor cGray (
                                    Plot.withLineWidth 1.3 (
                                      Plot.withDash [4.5, 2.5] (Plot.line refSlopePts))))
                              ])))))))))))

      (* ---- 5. Compose 2x2 Publication Figure & Export PNG / SVG 2 / PDF 2.0 ---- *)
      val figure = Plot.grid {rows = 2, cols = 2, gapPt = 14.0} [panel1, panel2, panel3, panel4]

      val cf = Plot.compile book figure
      val () = need (Vector.length (#panels2d cf) = 4 andalso Vector.length (#panels3d cf) = 0,
                     "expected 4 2D panels in compiled figure")
      val pv0 = Vector.sub (#panels2d cf, 0)
      val pScreen = #dataToScreen pv0 (100.0, amAtmPde)
      val () = need (
        case #screenToData pv0 pScreen of
          SOME (rx, ry) => approx (1.0e~5, rx, 100.0) andalso approx (1.0e~5, ry, amAtmPde)
        | NONE => false,
        "panel 0 screenToData round-trip failed")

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
        title = SOME "Rune Finance: Contracts, PDE, Heston Fourier & Monte Carlo",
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
            val pPng = OS.Path.concat (dir, "contracts_mc_and_pde.png")
            val pSvg = OS.Path.concat (dir, "contracts_mc_and_pde.svg")
            val pPdf = OS.Path.concat (dir, "contracts_mc_and_pde.pdf")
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
      print "Finance Example 2: Contracts, 1D PDE, Heston Fourier & Monte Carlo\n";
      print ("  pde-put-atm: eurBsm=" ^ fmt4 eurAtm ^
             " amPsor=" ^ fmt4 amAtmPde ^
             " bermLsm=" ^ fmt4 (#amount (#mean lsmEst)) ^
             " daoBarrier=" ^ fmt4 daoAtmPde ^ "\n");
      print ("  custom-contract: rangeAccrualNodes=" ^ Int.toString (Contract.nodeCount rangeNote) ^
             " npv=" ^ fmt4 (#amount (#npv rangeVal)) ^ " USD\n");
      print ("  heston-smile: maxQeVsFourierVolDiff=" ^ fmt2 (!maxSmileErrR) ^ " volPts" ^
             " hw1fDf1yFit=" ^ fmt4 hw1yMean ^ "\n");
      print ("  mc-convergence: bsmCall=" ^ fmt4 convRefPx ^
             " anti4096=" ^ fmt4 (#amount (#mean anti4096)) ^
             " seStd=" ^ fmt4 (#stdError std4096) ^
             " seAnti=" ^ fmt4 (#stdError anti4096) ^
             " vrRatio=" ^ fmt2 vrRatio ^ "x\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm ^
             " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")" ^
             " svg2=" ^ Int.toString svgSz ^ "B(diags=0)" ^
             " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (contracts_mc_and_pde.png, .svg, .pdf)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: contracts_mc_and_pde [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = ContractsMcAndPdeExample.main ()
