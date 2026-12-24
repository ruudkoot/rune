(* Standalone Rune-only example: Quasi-experimental causal inference comparing
   TWFE event study, staggered Callaway-Sant'Anna DiD with Rademacher uniform
   bands, Doubly-Robust AIPW & Abadie-Imbens propensity matching, sharp
   local-linear RDD (CCT bandwidth) + McCrary density test, and Synthetic
   Control with placebo p-values, plotting event-study & RDD SVG figures.
   Supports --out DIR and -h/--help. *)
structure CausalDidRddSynthExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("causal_did_rdd_synth failed: " ^ msg)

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

  fun stdNorm (g : Random.gen) : real * Random.gen =
    let
      val (u1, g1) = Random.real g
      val (u2, g2) = Random.real g1
      val z = Math.sqrt (~2.0 * Math.ln (Real.max (1.0e~12, u1)))
              * Math.cos (6.283185307179586 * u2)
    in
      (z, g2)
    end

  fun makeStaggeredDid (seed : Word64.word) =
    let
      val nUnits = 60
      val nPeriods = 6
      val n = nUnits * nPeriods
      fun loop (u, gg, ys, us, ts, trs, tts) =
        if u >= nUnits then
          (Tensor.fromList TensorDtype.f64 ([n], List.rev ys),
           Tensor.fromList TensorDtype.i64 ([n], List.rev us),
           Tensor.fromList TensorDtype.i64 ([n], List.rev ts),
           Tensor.fromList TensorDtype.i64 ([n], List.rev trs),
           Tensor.fromList TensorDtype.i64 ([n], List.rev tts),
           gg)
        else
          let
            val cohort =
              if u < 20 then 3
              else if u < 40 then 5
              else 0
            val everTr = if cohort > 0 then 1 else 0
            val (unitFe, g1) = stdNorm gg
            fun perLoop (t, gIn, yA, uA, tA, trA, ttA) =
              if t > nPeriods then (gIn, yA, uA, tA, trA, ttA)
              else
                let
                  val (eps, gNext) = stdNorm gIn
                  val timeFe = 0.3 * Real.fromInt t
                  val eff =
                    if everTr = 1 andalso t >= cohort then
                      2.2 + 0.4 * Real.fromInt (t - cohort)
                    else 0.0
                  val y = 1.0 + 0.8 * unitFe + timeFe + eff + 0.35 * eps
                in
                  perLoop (t + 1, gNext, y :: yA,
                           Int64.fromInt u :: uA,
                           Int64.fromInt t :: tA,
                           Int64.fromInt everTr :: trA,
                           Int64.fromInt cohort :: ttA)
                end
            val (g2, ys', us', ts', trs', tts') = perLoop (1, g1, ys, us, ts, trs, tts)
          in
            loop (u + 1, g2, ys', us', ts', trs', tts')
          end
    in
      loop (0, Random.fromSeed seed, [], [], [], [], [])
    end

  fun makeObsCausal (n : int, gIn : Random.gen) =
    let
      fun loop (i, gg, yA, trA, xA) =
        if i >= n then
          (Tensor.fromList TensorDtype.f64 ([n], List.rev yA),
           Tensor.fromList TensorDtype.i64 ([n], List.rev trA),
           Tensor.fromList TensorDtype.f64 ([n, 2], List.rev xA),
           gg)
        else
          let
            val (x1, g1) = stdNorm gg
            val (x2, g2) = stdNorm g1
            val (u, g3) = Random.real g2
            val (eps, g4) = stdNorm g3
            val logitP = 0.7 * x1 - 0.5 * x2
            val p = 1.0 / (1.0 + Math.exp (~logitP))
            val tr = if u < p then 1 else 0
            val y = 1.0 + 1.2 * x1 - 0.8 * x2 + 1.8 * Real.fromInt tr + 0.5 * eps
          in
            loop (i + 1, g4, y :: yA, Int64.fromInt tr :: trA, x2 :: x1 :: xA)
          end
    in
      loop (0, gIn, [], [], [])
    end

  fun makeRddData (n : int, gIn : Random.gen) =
    let
      fun loop (i, gg, yA, rA) =
        if i >= n then
          (Tensor.fromList TensorDtype.f64 ([n], List.rev yA),
           Tensor.fromList TensorDtype.f64 ([n], List.rev rA),
           gg)
        else
          let
            val (u, g1) = Random.real gg
            val (eps, g2) = stdNorm g1
            val r = ~1.5 + 3.0 * u
            val jump = if r >= 0.0 then 3.0 else 0.0
            val y = 2.0 + 1.4 * r - 0.3 * r * r + jump + 0.35 * eps
          in
            loop (i + 1, g2, y :: yA, r :: rA)
          end
    in
      loop (0, gIn, [], [])
    end

  fun makeSynthData (gIn : Random.gen) =
    let
      val tPre = 10
      val tPost = 5
      val jCtrl = 10
      (* Construct control outcome trajectories [tPre, jCtrl] and [tPost, jCtrl] *)
      fun genCtrl (tMax, gg) =
        let
          fun lp (t, g1, acc) =
            if t >= tMax then (Tensor.fromList TensorDtype.f64 ([tMax, jCtrl], List.rev acc), g1)
            else
              let
                fun rowLp (j, g2, rAcc) =
                  if j >= jCtrl then (g2, rAcc)
                  else
                    let
                      val (z, g3) = stdNorm g2
                      val v = 10.0 + 0.5 * Real.fromInt t + 0.8 * Real.fromInt j + 0.15 * z
                    in
                      rowLp (j + 1, g3, v :: rAcc)
                    end
                val (gNext, rAcc) = rowLp (0, g1, [])
              in
                lp (t + 1, gNext, rAcc @ acc)
              end
        in
          lp (0, gg, [])
        end
      val (yPreC, g1) = genCtrl (tPre, gIn)
      val (yPostC, g2) = genCtrl (tPost, g1)
      (* True weights: 0.4 * ctrl[1] + 0.6 * ctrl[4] *)
      val yPreT = Tensor.fromRealVector ([tPre], RealVector.tabulate (tPre, fn t =>
        0.4 * Tensor.get (yPreC, [t, 1]) + 0.6 * Tensor.get (yPreC, [t, 4])))
      val yPostT = Tensor.fromRealVector ([tPost], RealVector.tabulate (tPost, fn t =>
        0.4 * Tensor.get (yPostC, [t, 1]) + 0.6 * Tensor.get (yPostC, [t, 4]) + 4.0))
    in
      ((yPreT, yPostT, yPreC, yPostC), g2)
    end

  fun runInDir (dir : string) : unit =
    let
      (* 1. Staggered DiD: TWFE Event Study & Callaway-Sant'Anna *)
      val (yDid, uDid, tDid, trDid, ttDid, g1) = makeStaggeredDid 0w101
      val evRes = Causal.eventStudy {
        y = yDid,
        unitIds = uDid,
        timeIds = tDid,
        treated = trDid,
        treatTime = ttDid,
        covariates = NONE,
        refPeriod = ~1,
        minRelTime = NONE,
        maxRelTime = NONE,
        cluster = SOME uDid,
        alpha = 0.05
      }
      val csRes = Causal.callawaySantAnna {
        y = yDid,
        unitIds = uDid,
        timeIds = tDid,
        treated = trDid,
        treatTime = ttDid,
        covariates = NONE,
        controlGroup = Causal.NeverTreated,
        nBootstrap = 200,
        seed = 0w42,
        alpha = 0.05
      }
      val () = need (#overallAtt csRes > 1.8 andalso #overallAtt csRes < 3.4,
                     "Callaway-Sant'Anna ATT unexpected: " ^ fmt3 (#overallAtt csRes))
      val () = need (#pValue (#preTrendTest evRes) > 0.05,
                     "Event study pre-trend test rejected parallel trends")

      (* 2. Observational Causal: IPW, Cross-fit AIPW & Propensity Matching *)
      val (yObs, trObs, xObs, g2) = makeObsCausal (240, g1)
      val ipwRes = Causal.ipw {
        y = yObs, treat = trObs, x = xObs,
        estimand = Causal.ATE, normalized = true, trimTol = 0.02, alpha = 0.05
      }
      val aipwRes = Causal.aipw {
        y = yObs, treat = trObs, x = xObs,
        estimand = Causal.ATE, trimTol = 0.02, crossFitFolds = SOME 3, seed = 0w17, alpha = 0.05
      }
      val matchRes = Causal.propensityMatch {
        y = yObs, treat = trObs, x = xObs,
        estimand = Causal.ATT, nNeighbors = 2, caliper = NONE, replace = true,
        seMethod = Causal.MatchAbadieImbens, nBootstrap = 0, seed = 0w17, alpha = 0.05
      }
      val () = need (Real.abs (#estimate aipwRes - 1.8) < 0.45,
                     "AIPW ATE far from 1.8: " ^ fmt3 (#estimate aipwRes))
      val () = need (Real.abs (#estimate ipwRes - 1.8) < 0.60 andalso Real.abs (#estimate matchRes - 1.8) < 0.60,
                     "IPW or Matching estimate unexpected")

      (* 3. Sharp local-linear RDD (CCT) & McCrary density test *)
      val (yRdd, runRdd, g3) = makeRddData (300, g2)
      val rddRes = Causal.rddSharp {
        y = yRdd, running = runRdd, cutoff = 0.0,
        kernel = Causal.KernelTriangular, bandwidth = Causal.BwCct, alpha = 0.05
      }
      val mccrary = Causal.mccraryDensityTest {
        running = runRdd, cutoff = 0.0, binSize = NONE, bandwidth = NONE
      }
      val () = need (Real.abs (#estimate rddRes - 3.0) < 0.55 andalso #robustPValue rddRes < 0.001,
                     "RDD jump estimate unexpected: " ^ fmt3 (#estimate rddRes))
      val () = need (#pValue mccrary > 0.05,
                     "McCrary test falsely flagged uniform running variable")

      (* 4. Synthetic Control with Placebo Permutation p-value *)
      val ((yPreT, yPostT, yPreC, yPostC), _) = makeSynthData g3
      val synthRes = Causal.syntheticControl {
        yPreTreated = yPreT,
        yPostTreated = yPostT,
        yPreControl = yPreC,
        yPostControl = yPostC,
        xTreated = NONE,
        xControl = NONE,
        vWeights = NONE,
        runPlacebo = true,
        maxIter = 2000,
        tol = 1.0e~6
      }
      val () = need (Real.abs (#avgPostEffect synthRes - 4.0) < 0.5,
                     "Synthetic control post effect far from 4.0: " ^ fmt3 (#avgPostEffect synthRes))
      val () = need (#preRmspe synthRes < 0.3, "Synthetic control pre-RMSPE too high")

      (* 5. Plot Event Study & Sharp RDD side-by-side -> SVG *)
      val evOpts : StatsPlot.plot_opts = {
        title = SOME "TWFE Event Study (ref = -1)",
        xLabel = SOME "Relative period",
        yLabel = SOME "ATT estimate",
        widthPt = 360.0,
        heightPt = 260.0,
        theme = StatsPlotTheme.publication
      }
      val evFig = StatsPlot.eventStudyPlot evOpts evRes
      val rddOpts : StatsPlot.plot_opts = {
        title = SOME "Sharp RDD (CCT Bandwidth)",
        xLabel = SOME "Running variable",
        yLabel = SOME "Outcome",
        widthPt = 360.0,
        heightPt = 260.0,
        theme = StatsPlotTheme.publication
      }
      val rddFig = StatsPlot.rddPlot rddOpts {
        y = yRdd, running = runRdd, cutoff = 0.0, result = rddRes, nBins = 24
      }
      val fig = VizFigure.row 12.0 [evFig, rddFig]
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw (FontBook.default ()) fig))
      val () = need (String.isSubstring "<svg" svgStr, "invalid causal SVG")
      val () = writeText (OS.Path.concat (dir, "causal_event_rdd.svg"), svgStr)
    in
      print "=== Causal Inference (DiD, AIPW, RDD, Synthetic Control) ===\n"
      ; print ("  Callaway-Sant'Anna overall ATT = " ^ fmt3 (#overallAtt csRes)
        ^ " (SE=" ^ fmt3 (#overallSe csRes) ^ ")\n")
      ; print ("  IPW ATE=" ^ fmt3 (#estimate ipwRes)
        ^ ", AIPW ATE=" ^ fmt3 (#estimate aipwRes)
        ^ ", Matching ATT=" ^ fmt3 (#estimate matchRes) ^ "\n")
      ; print ("  Sharp RDD jump=" ^ fmt3 (#estimate rddRes)
        ^ " (robust p=" ^ fmt3 (#robustPValue rddRes)
        ^ "), McCrary p=" ^ fmt3 (#pValue mccrary) ^ "\n")
      ; print ("  Synthetic Control avg post effect=" ^ fmt3 (#avgPostEffect synthRes)
        ^ ", pre-RMSPE=" ^ fmt3 (#preRmspe synthRes) ^ "\n")
      ; print ("  Wrote causal_event_rdd.svg to " ^ dir ^ "\n")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: causal_did_rdd_synth [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "causal_did_rdd_synth OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "causal_did_rdd_synth OK!\n")
end
