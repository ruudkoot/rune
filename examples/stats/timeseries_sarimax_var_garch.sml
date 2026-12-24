(* Standalone Rune-only example: Econometric time-series workflow on
   airPassengers & nileFlow plus synthetic VAR/VECM/GARCH panels:
   Local-level StateSpace fit, ADF/KPSS unit-root tests, STL decomposition,
   SARIMAX(0,1,1)x(0,1,1)_12 forecast fan chart, Johansen cointegration & VECM,
   SVAR + IRF, and Student-t GJR-GARCH + DCC-GARCH volatility modeling, exported
   to SVG via StatsPlot. Supports --out DIR and -h/--help. *)
structure TimeseriesSarimaxVarGarchExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("timeseries_sarimax_var_garch failed: " ^ msg)

  fun fmt3 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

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
                    (OS.FileSys.remove (OS.Path.concat (base, nm)) handle OS.SysErr _ => ())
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
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun makeCointegratedPair (n : int, seed : Word64.word) : Tensor.f64 =
    let
      fun stdNorm g =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
        in
          (Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1)))
           * Math.cos (6.283185307179586 * u2), g2)
        end
      fun lp (i, g, rw, acc) =
        if i >= n then Tensor.fromList TensorDtype.f64 ([n, 2], List.rev acc)
        else
          let
            val (e1, g1) = stdNorm g
            val (e2, g2) = stdNorm g1
            val rw' = rw + 0.5 * e1
            val y2 = 2.0 * rw' + 0.35 * e2
          in
            lp (i + 1, g2, rw', y2 :: rw' :: acc)
          end
    in
      lp (0, Random.fromSeed seed, 0.0, [])
    end

  fun runInDir (dir : string) : unit =
    let
      (* 1. Nile River Flow: Local-Level StateSpace & Unit-Root Tests *)
      val nile = #values (StatsDataset.nileFlow ())
      val ssmNile = StateSpace.fitStructural StateSpace.LocalLevel nile
      val adfNile = TimeSeries.adfTest {maxLag = NONE, trend = TimeSeries.TrendConst} nile
      val kpssNile = TimeSeries.kpssTest {trend = TimeSeries.TrendConst, lags = NONE} nile
      val () = need (#converged ssmNile andalso Real.isFinite (#logLik ssmNile),
                     "LocalLevel structural fit failed on Nile")
      val _ = adfNile
      val _ = kpssNile

      (* 2. AirPassengers: Log STL Decomposition + Airline SARIMAX(0,1,1)x(0,1,1)_12 + Forecast *)
      val air = #values (StatsDataset.airPassengers ())
      val logAir = Tensor.ln air
      val stlAir = TimeSeries.stl {
        period = 12, sWindow = SOME 13, tWindow = NONE, lWindow = NONE,
        sDegree = 0, tDegree = 1, lDegree = 1, inner = 2, outer = 2, robust = true
      } logAir
      val sarimaxAir = TimeSeries.fitSarimax {
        order = {p = 0, d = 1, q = 1},
        seasonal = {P = 0, D = 1, Q = 1, s = 12},
        exog = NONE,
        trend = false,
        enforceStationarity = true,
        enforceInvertibility = true
      } logAir
      val sarSum = TimeSeries.arimaSummary sarimaxAir
      val () = need (#converged sarSum andalso #aic sarSum < ~400.0,
                     "AirPassengers SARIMAX fit did not converge or poor AIC: " ^ fmt3 (#aic sarSum))
      val lbAir = TimeSeries.ljungBox {lags = [12, 24], fitDf = 2} (TimeSeries.arimaResiduals sarimaxAir)
      val () = need (Tensor.get (#pValues lbAir, [0]) > 0.05,
                     "SARIMAX residuals still autocorrelated at lag 12")
      val fcAir = TimeSeries.forecastArima {horizon = 18, alpha = 0.05, exogFuture = NONE} sarimaxAir

      (* 3. VAR(1), Short-Run SVAR, Bootstrap IRF, FEVD & Johansen/VECM *)
      val varData = StatsDataset.makeVarSeries {n = 140, nVars = 2, lags = 1, seed = 0w21}
      val varFit = TimeSeries.fitVar {
        lags = SOME 1, maxLag = 4, ic = "aic",
        trend = TimeSeries.TrendConst, exog = NONE
      } (#y varData)
      val varSum = TimeSeries.varSummary varFit
      val () = need (#isStable varSum, "fitted VAR(1) unexpectedly unstable")
      val svarFit = TimeSeries.fitSvar {
        kind = TimeSeries.ShortRun, aMask = NONE, bMask = NONE
      } varFit
      val irfRes = TimeSeries.svarIrf {
        horizon = 10, cumulative = false, bootstrapReps = 40, alpha = 0.05, seed = 0w42
      } svarFit
      val fevdRes = TimeSeries.fevd {horizon = 8} varFit
      val () = need (Tensor.shape (#irf irfRes) = [11, 2, 2] andalso Tensor.shape fevdRes = [8, 2, 2],
                     "unexpected IRF or FEVD tensor shape")

      val cointSeries = makeCointegratedPair (160, 0w88)
      val joh = TimeSeries.johansenTest {lags = 2, detOrder = 1} cointSeries
      val () = need (#rank95 joh >= 1, "Johansen test failed to detect cointegration rank >= 1")
      val vecmFit = TimeSeries.fitVecm {lags = 2, rank = 1, detOrder = 1} cointSeries
      val vecmSum = TimeSeries.vecmSummary vecmFit
      val () = need (#rank vecmSum = 1 andalso Real.isFinite (#logLik vecmSum), "VECM fit failed")

      (* 4. GJR-GARCH(1,1) Student-t & 2-Asset DCC-GARCH *)
      val g1 = StatsDataset.makeGarchSeries {
        n = 260, omega = 0.04,
        alpha = Vector.fromList [0.10], beta = Vector.fromList [0.82],
        mu = 0.0, seed = 0w31
      }
      val g2 = StatsDataset.makeGarchSeries {
        n = 260, omega = 0.05,
        alpha = Vector.fromList [0.12], beta = Vector.fromList [0.78],
        mu = 0.0, seed = 0w32
      }
      val archLm = TimeSeries.archLmTest {lags = 5} (#y g1)
      val gjrFit = TimeSeries.fitGarch {
        model = TimeSeries.GjrGarch,
        dist = TimeSeries.InnovStudentT,
        p = 1,
        q = 1,
        meanOrder = 0,
        includeMean = true
      } (#y g1)
      val gjrSum = TimeSeries.garchSummary gjrFit
      val () = need (#converged gjrSum andalso #persistence gjrSum > 0.5 andalso #persistence gjrSum < 1.0,
                     "GJR-GARCH did not converge or bad persistence")
      val fcGarch = TimeSeries.forecastGarch {horizon = 12} gjrFit

      val dccRet = Tensor.stack {axis = 1} [#y g1, #y g2]
      val dccFit = TimeSeries.fitDccGarch {
        univariateModel = TimeSeries.Garch,
        dist = TimeSeries.InnovNormal,
        p = 1,
        q = 1,
        dccA = 1,
        dccB = 1
      } dccRet
      val dccSum = TimeSeries.dccSummary dccFit
      val () = need (#converged dccSum andalso #k dccSum = 2, "DCC-GARCH failed")

      (* 5. Export 2x2 Diagnostic Grid (STL, SARIMAX Fan, SVAR IRF, GJR-GARCH Volatility) -> SVG *)
      val stlFig = StatsPlot.stlPlot {
        title = SOME "Log AirPassengers STL Decomposition",
        xLabel = NONE, yLabel = NONE, widthPt = 380.0, heightPt = 320.0,
        theme = StatsPlotTheme.publication
      } {
        observed = #observed stlAir,
        trend = #trend stlAir,
        seasonal = #seasonal stlAir,
        resid = #resid stlAir
      }
      val fanFig = StatsPlot.forecastFanPlot {
        title = SOME "SARIMAX(0,1,1)x(0,1,1)[12] Forecast",
        xLabel = SOME "Month", yLabel = SOME "log(Passengers)",
        widthPt = 380.0, heightPt = 320.0, theme = StatsPlotTheme.publication
      } {
        history = logAir, mean = #mean fcAir, se = #se fcAir
      }
      val irfFig = StatsPlot.irfGridPlot {
        title = SOME "SVAR Orthogonalized Impulse Responses",
        xLabel = SOME "Horizon", yLabel = NONE,
        widthPt = 380.0, heightPt = 320.0, theme = StatsPlotTheme.publication
      } {
        irf = #irf irfRes, ciLo = SOME (#ciLo irfRes), ciHi = SOME (#ciHi irfRes),
        varNames = SOME (Vector.fromList ["y1", "y2"])
      }
      val volFig = StatsPlot.volatilityPlot {
        title = SOME "Student-t GJR-GARCH(1,1) Conditional Volatility",
        xLabel = SOME "t", yLabel = NONE,
        widthPt = 380.0, heightPt = 320.0, theme = StatsPlotTheme.publication
      } {
        returns = #y g1,
        volatility = TimeSeries.garchVolatility gjrFit,
        forecastVol = SOME (#volatility fcGarch)
      }
      val grid = VizFigure.col 14.0 [
        VizFigure.row 12.0 [stlFig, fanFig],
        VizFigure.row 12.0 [irfFig, volFig]
      ]
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw (FontBook.default ()) grid))
      val () = need (String.isSubstring "<svg" svgStr, "invalid time-series SVG")
      val () = writeText (OS.Path.concat (dir, "timeseries_diagnostics.svg"), svgStr)

      val opts = StatsPretty.defaultOptions
      val () = print "=== Time Series (StateSpace, SARIMAX, Johansen/VECM, SVAR, GJR-GARCH, DCC) ===\n"
      val () = print ("  Nile LocalLevel: logLik=" ^ fmt3 (#logLik ssmNile)
        ^ ", obsVar=" ^ fmt3 (#obsVar ssmNile)
        ^ ", levelVar=" ^ fmt3 (#levelVar ssmNile) ^ "\n")
      val () = print (StatsPretty.renderArima opts sarimaxAir ^ "\n")
      val () = print ("  Johansen rank95=" ^ Int.toString (#rank95 joh)
        ^ ", ARCH-LM stat=" ^ fmt3 (#stat archLm) ^ "\n")
      val () = print (StatsPretty.renderGarch opts gjrFit ^ "\n")
      val () = print ("  Wrote timeseries_diagnostics.svg to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: timeseries_sarimax_var_garch [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "timeseries_sarimax_var_garch OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "timeseries_sarimax_var_garch OK!\n")
end
