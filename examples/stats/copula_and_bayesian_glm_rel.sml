(* Standalone Rune-only example: Multivariate tail dependence modeling with
   Student-t / Clayton / Gumbel copulas (StatsDist) paired with a brms-style
   Bayesian logistic regression (BayesModel.bayesGlm) directly over Rel.t
   (StatsRel.modelMatrix & StatsRel.tidyMcmc), persisting both GLM and MCMC
   InferenceData to .rstat (StatsPersist) and plotting PPC overlays
   (StatsPlot.ppcOverlayPlot). Supports --out DIR and -h/--help. *)
structure CopulaAndBayesianGlmRelExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("copula_and_bayesian_glm_rel failed: " ^ msg)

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

  fun avgCopulaLogLik (cop : StatsDist.copula_t, uMat : Tensor.f64) : real =
    let
      val n = Tensor.dim (uMat, 0)
      fun lp (i, acc) =
        if i >= n then acc / Real.fromInt n
        else
          let
            val row = Tensor.slice (uMat, [Tensor.Idx i, Tensor.All])
          in
            lp (i + 1, acc + StatsDist.copulaLogPdf cop row)
          end
    in
      lp (0, 0.0)
    end

  fun makeLogisticRel (n : int, gIn : Random.gen) : Rel.t =
    let
      fun lp (i, gg, x1s, x2s, ys) =
        if i >= n then
          Rel.fromColumns [
            RelCol.fromList (RelCol.real "x1") (List.rev x1s),
            RelCol.fromList (RelCol.real "x2") (List.rev x2s),
            RelCol.fromList (RelCol.real "y_bin") (List.rev ys)
          ]
        else
          let
            val (x1, g1) = stdNorm gg
            val (x2, g2) = stdNorm g1
            val (u, g3) = Random.real g2
            val eta = ~0.4 + 1.4 * x1 - 0.9 * x2
            val p = 1.0 / (1.0 + Math.exp (~eta))
            val y = if u < p then 1.0 else 0.0
          in
            lp (i + 1, g3, x1 :: x1s, x2 :: x2s, y :: ys)
          end
    in
      lp (0, gIn, [], [], [])
    end

  fun runInDir (dir : string) : unit =
    let
      (* 1. Copula Tail Dependence Comparison on Clayton(theta = 3.0) Draws *)
      val g0 = Random.fromSeed 0w101
      val trueClayton = StatsDist.Clayton {theta = 3.0}
      val (uSample, g1) = StatsDist.sampleCopula trueClayton (220, g0)
      val tauTrue = StatsDist.thetaToTau trueClayton
      val fitClayton = StatsDist.fitCopula StatsDist.CopulaClayton uSample
      val fitGumbel = StatsDist.fitCopula StatsDist.CopulaGumbel uSample
      val fitStudentT = StatsDist.fitCopula StatsDist.CopulaStudentT uSample

      val llClayton = avgCopulaLogLik (fitClayton, uSample)
      val llGumbel = avgCopulaLogLik (fitGumbel, uSample)
      val llStudentT = avgCopulaLogLik (fitStudentT, uSample)
      val () = need (llClayton > llGumbel andalso Real.isFinite llStudentT,
                     "Clayton copula should beat Gumbel on lower-tail-dependent data")
      val _ = tauTrue

      (* 2. brms-style Bayesian Logistic Regression directly over Rel.t *)
      val rel = makeLogisticRel (100, g1)
      val mm = StatsRel.modelMatrix {
        formula = StatsFormula.parse "y_bin ~ x1 + x2",
        contrasts = [],
        naAction = StatsRel.FailNa
      } rel
      val yVec = Option.valOf (#y mm)
      val xMat = #x mm
      val fNames = #featureNames mm

      val mleGlm = StatsRel.glmRel {
        formula = StatsFormula.parse "y_bin ~ x1 + x2",
        family = Glm.FamBinomial,
        link = Glm.LinkCanonical,
        contrasts = [],
        naAction = StatsRel.FailNa,
        trials = NONE,
        weights = NONE,
        covType = Regression.CovClassical,
        maxIter = 80,
        tol = 1.0e~9,
        alpha = 0.05
      } rel

      val bModel = BayesModel.bayesGlm {
        family = Glm.FamBinomial,
        link = Glm.LinkCanonical,
        x = xMat,
        y = yVec,
        priorScale = 2.5,
        featureNames = SOME fNames
      }
      val idata = Mcmc.sampleNuts {
        nChains = 2, nWarmup = 200, nDraws = 200, thin = 1,
        targetAccept = 0.85, maxTreeDepth = 10, initStepSize = NONE,
        massMatrix = Mcmc.MassDiagonal, seed = 0w77
      } bModel

      (* 3. broom-style tidyMcmc over Rel.t + Posterior Predictive Check *)
      val tidyBayes = StatsRel.tidyMcmc {hdiProb = 0.90} idata
      val () = need (Rel.nrows tidyBayes = 3 andalso Rel.hasCol (tidyBayes, "r_hat"),
                     "StatsRel.tidyMcmc returned unexpected table")

      val betaDrawsList = Vector.tabulate (Vector.length fNames, fn j =>
        let
          val nm = Vector.sub (fNames, j)
        in
          case List.find (fn (k, _) => k = nm) (#posterior idata) of
            SOME (_, t) => t
          | NONE => raise Fail ("expected posterior draws for " ^ nm ^ " in bayesGlm")
        end)
      val nChains = #nChains idata
      val nDraws = #nDraws idata
      val nSamplesDraw = 40
      val nObs = Tensor.dim (xMat, 0)
      val pCols = Tensor.dim (xMat, 1)
      val (yRep, _) =
        let
          fun drawLoop (d, gg, acc) =
            if d >= nSamplesDraw then
              (Tensor.fromList TensorDtype.f64 ([nSamplesDraw, nObs], List.rev acc), gg)
            else
              let
                val c = d mod nChains
                val k = d div nChains
                fun obsLoop (i, gIn, rowAcc) =
                  if i >= nObs then (gIn, rowAcc)
                  else
                    let
                      fun dot (j, s) =
                        if j >= pCols then s
                        else
                          let
                            val t = Vector.sub (betaDrawsList, j)
                            val bVal =
                              case Tensor.shape t of
                                [_, _] => Tensor.get (t, [c, k])
                              | _ => Tensor.get (t, [c, k, 0])
                          in
                            dot (j + 1, s + Tensor.get (xMat, [i, j]) * bVal)
                          end
                      val eta = dot (0, 0.0)
                      val prob = 1.0 / (1.0 + Math.exp (~eta))
                      val (u, gNext) = Random.real gIn
                      val yHat = if u < prob then 1.0 else 0.0
                    in
                      obsLoop (i + 1, gNext, yHat :: rowAcc)
                    end
                val (gNext, rowAcc) = obsLoop (0, gg, [])
              in
                drawLoop (d + 1, gNext, rowAcc @ acc)
              end
        in
          drawLoop (0, Random.fromSeed 0w888, [])
        end

      val ppcFig = StatsPlot.ppcOverlayPlot {
        title = SOME "Bayesian Logistic Regression PPC",
        xLabel = SOME "y (0/1)", yLabel = SOME "Density",
        widthPt = 380.0, heightPt = 260.0, theme = StatsPlotTheme.bayesplotTheme
      } {yObs = yVec, yRep = yRep, maxDraws = 40}
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw (FontBook.default ()) ppcFig))
      val () = need (String.isSubstring "<svg" svgStr, "invalid PPC SVG")
      val () = writeText (OS.Path.concat (dir, "bayes_glm_ppc.svg"), svgStr)

      (* 4. Bomb-bounded .rstat Persistence Round-Trip (StatsPersist) *)
      val glmPath = OS.Path.concat (dir, "logistic_mle.rstat")
      val mcmcPath = OS.Path.concat (dir, "logistic_bayes.rstat")
      val () = StatsPersist.writeFile (glmPath, StatsPersist.Glm (StatsPersist.snapshotGlm mleGlm))
      val () = StatsPersist.writeFile (mcmcPath, StatsPersist.InferenceData idata)
      val hdrGlm = StatsPersist.inspectFile StatsError.defaultLimits glmPath
      val hdrMcmc = StatsPersist.inspectFile StatsError.defaultLimits mcmcPath
      val glmRt =
        case StatsPersist.readFile StatsError.defaultLimits glmPath of
          StatsPersist.Glm s => s
        | _ => raise Fail "expected Glm snapshot from .rstat"
      val idRt = StatsPersist.readInferenceDataFile StatsError.defaultLimits mcmcPath
      val () = need (#modelType hdrGlm = "Glm" andalso #modelType hdrMcmc = "InferenceData",
                     ".rstat header modelType mismatch")
      val () = need (Real.abs (#logLik (#summary glmRt) - #logLik (Glm.summary mleGlm)) < 1.0e~12,
                     "GLM .rstat round-trip mismatch")
      val () = need (#nChains idRt = nChains andalso #nDraws idRt = nDraws,
                     "InferenceData .rstat round-trip mismatch")

      val () = print "=== Copulas & Bayesian GLM over Rel.t + .rstat Persistence ===\n"
      val () = print ("  Copula avg logLik on Clayton(3.0): Clayton=" ^ fmt3 llClayton
        ^ ", Gumbel=" ^ fmt3 llGumbel ^ ", Student-t=" ^ fmt3 llStudentT ^ "\n")
      val () = print ("  Bayesian Logistic tidyMcmc rows=" ^ Int.toString (Rel.nrows tidyBayes)
        ^ ", GLM logLik=" ^ fmt3 (#logLik (#summary glmRt)) ^ "\n")
      val () = print ("  Wrote logistic_mle.rstat, logistic_bayes.rstat & bayes_glm_ppc.svg to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: copula_and_bayesian_glm_rel [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "copula_and_bayesian_glm_rel OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "copula_and_bayesian_glm_rel OK!\n")
end
