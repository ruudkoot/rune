(* Standalone Rune-only example: Clinical survival analysis on
   StatsDataset.lungSurvival & veteranSurvival: Kaplan-Meier with Greenwood
   and log-log CIs & RMST, Log-rank/Peto-Peto tests, Efron Cox PH with
   Grambsch-Therneau coxZph PH diagnostics, Fine-Gray & Aalen-Johansen
   competing risks, Weibull AFT, and Kaplan-Meier risk-table + CIF plots
   exported to SVG & PNG. Supports --out DIR and -h/--help. *)
structure SurvivalCoxCompetingRisksExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("survival_cox_competing_risks failed: " ^ msg)

  fun fmt3 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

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

  fun filterBySex (time : Tensor.f64, event : Tensor.i64, sex : Tensor.i64, targetSex : Int64.int)
      : Tensor.f64 * Tensor.i64 =
    let
      val n = Tensor.dim (time, 0)
      fun lp (i, tAcc, eAcc) =
        if i >= n then
          (Tensor.fromList TensorDtype.f64 ([List.length tAcc], List.rev tAcc),
           Tensor.fromList TensorDtype.i64 ([List.length eAcc], List.rev eAcc))
        else if Tensor.get (sex, [i]) = targetSex then
          lp (i + 1, Tensor.get (time, [i]) :: tAcc, Tensor.get (event, [i]) :: eAcc)
        else
          lp (i + 1, tAcc, eAcc)
    in
      lp (0, [], [])
    end

  fun makeCompetingRisks (n : int, seed : Word64.word) =
    let
      fun stdNorm g =
        let
          val (u1, g1) = Random.real g
          val (u2, g2) = Random.real g1
        in
          (Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1)))
           * Math.cos (6.283185307179586 * u2), g2)
        end
      fun lp (i, g, tA, eA, grpA, xA) =
        if i >= n then
          (Tensor.fromList TensorDtype.f64 ([n], List.rev tA),
           Tensor.fromList TensorDtype.i64 ([n], List.rev eA),
           Tensor.fromList TensorDtype.i64 ([n], List.rev grpA),
           Tensor.fromList TensorDtype.f64 ([n, 2], List.rev xA))
        else
          let
            val grp = i mod 2
            val (x1, g1) = stdNorm g
            val x0 = Real.fromInt grp
            val rate1 = 0.25 * Math.exp (0.75 * x0 + 0.45 * x1)
            val rate2 = 0.14 * Math.exp (~0.30 * x0 + 0.25 * x1)
            val (u1, g2) = Random.real g1
            val (u2, g3) = Random.real g2
            val (u3, g4) = Random.real g3
            val t1 = ~(Math.ln (Real.max (1.0e~12, u1))) / rate1
            val t2 = ~(Math.ln (Real.max (1.0e~12, u2))) / rate2
            val tC = ~(Math.ln (Real.max (1.0e~12, u3))) / 0.08
            val (tObs, ev) =
              if tC <= t1 andalso tC <= t2 then (tC, 0)
              else if t1 <= t2 then (t1, 1)
              else (t2, 2)
          in
            lp (i + 1, g4, tObs :: tA, Int64.fromInt ev :: eA,
                Int64.fromInt grp :: grpA, x1 :: x0 :: xA)
          end
    in
      lp (0, Random.fromSeed seed, [], [], [], [])
    end

  fun runInDir (dir : string) : unit =
    let
      (* 1. NCCTG Lung Cancer: Kaplan-Meier by sex + RMST + Log-rank / Peto-Peto *)
      val lung = StatsDataset.lungSurvival ()
      val (tMale, eMale) = filterBySex (#time lung, #event lung, #sex lung, 1)
      val (tFem, eFem) = filterBySex (#time lung, #event lung, #sex lung, 2)
      val kmMale = Survival.kaplanMeier {
        time = tMale, event = eMale, entry = NONE, weights = NONE, confLevel = 0.95
      }
      val kmFem = Survival.kaplanMeier {
        time = tFem, event = eFem, entry = NONE, weights = NONE, confLevel = 0.95
      }
      val rmstMale = Survival.rmst {tau = 500.0} kmMale
      val rmstFem = Survival.rmst {tau = 500.0} kmFem
      val () = need (#rmst rmstFem > #rmst rmstMale,
                     "expected female lung RMST > male RMST")

      val lrTest = Survival.survDiff {
        time = #time lung, event = #event lung, group = #sex lung,
        strata = NONE, weight = Survival.LogRank
      }
      val ppTest = Survival.survDiff {
        time = #time lung, event = #event lung, group = #sex lung,
        strata = NONE, weight = Survival.PetoPeto
      }
      val () = need (#pValue lrTest < 0.01 andalso #pValue ppTest < 0.01,
                     "expected significant sex survival difference in NCCTG lung")

      (* 2. VA Veteran Lung Trial: Stratified Efron Cox PH, coxZph & Weibull AFT *)
      val vet = StatsDataset.veteranSurvival ()
      val nVet = Tensor.dim (#time vet, 0)
      val xVetCox = Tensor.fromRealVector ([nVet, 3], RealVector.tabulate (nVet * 3, fn idx =>
        let val r = idx div 3 val c = idx mod 3
        in
          case c of
            0 => Tensor.get (#karno vet, [r])
          | 1 => Tensor.get (#age vet, [r])
          | _ => Real.fromInt (Int64.toInt (Tensor.get (#prior vet, [r])))
        end))
      val coxFit = Survival.fitCoxPh {
        time = #time vet,
        event = #event vet,
        x = xVetCox,
        startTime = NONE,
        strata = SOME (#trt vet),
        offset = NONE,
        weights = NONE,
        cluster = NONE,
        robust = true,
        tieMethod = Survival.TieEfron,
        ridge = 0.0,
        featureNames = SOME (Vector.fromList ["karno", "age", "prior"]),
        alpha = 0.05,
        maxIter = 80,
        tol = 1.0e~9
      }
      val coxSum = Survival.coxSummary coxFit
      val () = need (#converged coxSum andalso #concordance coxSum > 0.65,
                     "Veteran Cox PH did not converge or concordance too low")
      val zph = Survival.coxZph {transform = Survival.ZphKm} coxFit
      val () = need (Vector.length (#rows zph) = 3, "unexpected coxZph row count")

      val xVetAft = Tensor.fromRealVector ([nVet, 4], RealVector.tabulate (nVet * 4, fn idx =>
        let val r = idx div 4 val c = idx mod 4
        in
          case c of
            0 => 1.0
          | 1 => Real.fromInt (Int64.toInt (Tensor.get (#trt vet, [r])) - 1)
          | 2 => Tensor.get (#karno vet, [r])
          | _ => Tensor.get (#age vet, [r])
        end))
      val aftFit = Survival.fitAft {
        dist = Survival.AftWeibull,
        time = #time vet,
        event = #event vet,
        x = xVetAft,
        offset = NONE,
        weights = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "trt", "karno", "age"]),
        alpha = 0.05,
        maxIter = 100,
        tol = 1.0e~8
      }
      val aftSum = Survival.aftSummary aftFit
      val () = need (#converged aftSum andalso #scale aftSum > 0.0, "Weibull AFT failed")

      (* 3. Competing Risks: Aalen-Johansen CIF, Gray's Test & Fine-Gray *)
      val (crTime, crEvent, crGroup, crX) = makeCompetingRisks (160, 0w515)
      val ajFit = Survival.aalenJohansen {
        time = crTime, event = crEvent, entry = NONE, weights = NONE, confLevel = 0.95
      }
      val gray = Survival.grayTest {
        time = crTime, event = crEvent, group = crGroup, cause = 1
      }
      val fgFit = Survival.fitFineGray {
        time = crTime,
        event = crEvent,
        cause = 1,
        x = crX,
        strata = NONE,
        offset = NONE,
        featureNames = SOME (Vector.fromList ["trt", "x1"]),
        alpha = 0.05,
        maxIter = 80,
        tol = 1.0e~8
      }
      val fgSum = Survival.fineGraySummary fgFit
      val () = need (#converged fgSum andalso #pValue gray < 0.05,
                     "Fine-Gray or Gray test failed on synthetic competing risks")

      (* 4. Plot Kaplan-Meier (with risk table) + Aalen-Johansen CIF -> SVG & PNG *)
      val kmOpts : StatsPlot.plot_opts = {
        title = SOME "NCCTG Lung Survival by Sex (KM + Log-rank)",
        xLabel = SOME "Days",
        yLabel = SOME "Survival probability",
        widthPt = 400.0,
        heightPt = 300.0,
        theme = StatsPlotTheme.publication
      }
      val kmFig = StatsPlot.kaplanMeierPlot kmOpts {
        curves = [("Male", kmMale), ("Female", kmFem)],
        showCi = true,
        showCensorTicks = true,
        pValue = SOME (#pValue lrTest),
        showRiskTable = true
      }
      val cifOpts : StatsPlot.plot_opts = {
        title = SOME "Aalen-Johansen Competing Risks CIF",
        xLabel = SOME "Time",
        yLabel = SOME "Cumulative incidence",
        widthPt = 360.0,
        heightPt = 300.0,
        theme = StatsPlotTheme.publication
      }
      val cifFig = StatsPlot.competingRisksPlot cifOpts {
        fit = ajFit,
        causeNames = SOME (Vector.fromList ["Cause 1 (Relapse)", "Cause 2 (Death)"]),
        showCi = true
      }
      val fig = VizFigure.row 12.0 [kmFig, cifFig]
      val book = FontBook.default ()
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book fig))
      val pngBytes = Png.encode (Plot.toImage (book, {dpi = 72.0, supersample = 1}) fig)
      val () = need (String.isSubstring "<svg" svgStr andalso Word8Vector.length pngBytes > 64,
                     "invalid SVG or PNG survival plot")
      val () = writeText (OS.Path.concat (dir, "survival_km_cif.svg"), svgStr)
      val () = writeBytes (OS.Path.concat (dir, "survival_km_cif.png"), pngBytes)

      val opts = StatsPretty.defaultOptions
      val () = print "=== Survival Analysis (KM, Cox PH, Fine-Gray, Weibull AFT) ===\n"
      val () = print ("  NCCTG Lung RMST(500d): Male=" ^ fmt3 (#rmst rmstMale)
        ^ ", Female=" ^ fmt3 (#rmst rmstFem)
        ^ ", Log-rank p=" ^ fmt3 (#pValue lrTest) ^ "\n")
      val () = print (StatsPretty.renderCox opts coxFit ^ "\n")
      val () = print ("  Cox PH global ZPH p=" ^ fmt3 (#pValue (#global zph))
        ^ ", Gray cause-1 p=" ^ fmt3 (#pValue gray) ^ "\n")
      val () = print (StatsPretty.renderAft opts aftFit ^ "\n")
      val () = print ("  Wrote survival_km_cif.{svg,png} to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: survival_cox_competing_risks [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "survival_cox_competing_risks OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "survival_cox_competing_risks OK!\n")
end
