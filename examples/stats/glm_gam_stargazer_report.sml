(* Standalone Rune-only example: Relational DataFrame ingestion via StatsRel
   Wilkinson formulas, OLS with HC3 & cluster-robust SEs, Negative Binomial
   GLM with unknown theta (MASS::glm.nb), REML-selected penalized spline GAM,
   publication Markdown/LaTeX Stargazer comparison table (StatsPretty), and
   4-panel OLS diagnostics + GAM smooth SVG export. Supports --out DIR and -h/--help. *)
structure GlmGamStargazerReportExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("glm_gam_stargazer_report failed: " ^ msg)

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

  fun sampleNegBin (mu : real, theta : real, g : Random.gen) : real * Random.gen =
    let
      (* Gamma-Poisson mixture: lambda ~ Gamma(theta, rate=theta/mu), y ~ Poisson(lambda) *)
      fun sampleGammaShape (shape : real, gIn : Random.gen) : real * Random.gen =
        if shape < 1.0 then
          let
            val (v, g1) = sampleGammaShape (shape + 1.0, gIn)
            val (u, g2) = Random.real g1
          in
            (v * Math.pow (Real.max (1.0e~12, u), 1.0 / shape), g2)
          end
        else
          let
            val d = shape - 1.0 / 3.0
            val c = 1.0 / Math.sqrt (9.0 * d)
            fun lp gg =
              let
                val (z, g1) = stdNorm gg
                val v0 = 1.0 + c * z
              in
                if v0 <= 0.0 then lp g1
                else
                  let
                    val v = v0 * v0 * v0
                    val (u, g2) = Random.real g1
                  in
                    if u < 1.0 - 0.0331 * z * z * z * z then (d * v, g2)
                    else if Math.ln (Real.max (1.0e~12, u)) < 0.5 * z * z + d * (1.0 - v + Math.ln v) then (d * v, g2)
                    else lp g2
                  end
              end
          in
            lp gIn
          end
      fun samplePoisson (lam : real, gIn : Random.gen) : int * Random.gen =
        let
          val l = Math.exp (~(Real.min (30.0, lam)))
          fun lp (k, p, gg) =
            let
              val (u, g1) = Random.real gg
              val p' = p * u
            in
              if p' > l then lp (k + 1, p', g1) else (k, g1)
            end
        in
          lp (0, 1.0, gIn)
        end
      val (gam, g1) = sampleGammaShape (theta, g)
      val lam = gam * (mu / theta)
      val (k, g2) = samplePoisson (lam, g1)
    in
      (Real.fromInt k, g2)
    end

  fun makeSurveyRel (n : int, seed : Word64.word) : Rel.t * Tensor.i64 =
    let
      fun loop (i, g, x1s, x2s, yConts, yCounts, clus) =
        if i >= n then
          (Rel.fromColumns [
             RelCol.fromList (RelCol.real "x1") (List.rev x1s),
             RelCol.fromList (RelCol.real "x2") (List.rev x2s),
             RelCol.fromList (RelCol.real "y_cont") (List.rev yConts),
             RelCol.fromList (RelCol.real "y_count") (List.rev yCounts),
             RelCol.fromList (RelCol.int "cluster_id") (List.rev clus)
           ],
           Tensor.fromList TensorDtype.i64 ([n], List.rev (List.map Int64.fromInt clus)))
        else
          let
            val cid = i mod 12
            val (u1, g1) = Random.real g
            val (u2, g2) = Random.real g1
            val (z, g3) = stdNorm g2
            val x1 = ~1.5 + 3.0 * u1
            val x2 = ~1.0 + 2.0 * u2
            val clusEff = 0.25 * Real.fromInt (cid - 6)
            val yCont = 1.8 + 1.1 * Math.sin (2.0 * x1) + 0.9 * x2
                        + (0.35 + 0.25 * Real.abs x1) * z + 0.15 * clusEff
            val eta = 0.6 + 0.45 * x1 - 0.35 * x2 + 0.08 * clusEff
            val mu = Math.exp eta
            val (yCount, g4) = sampleNegBin (mu, 3.0, g3)
          in
            loop (i + 1, g4, x1 :: x1s, x2 :: x2s, yCont :: yConts, yCount :: yCounts, cid :: clus)
          end
    in
      loop (0, Random.fromSeed seed, [], [], [], [], [])
    end

  fun runInDir (dir : string) : unit =
    let
      val (rel, clusterIds) = makeSurveyRel (120, 0w77)

      (* 1. OLS via StatsRel Wilkinson formula + HC3 and Cluster-robust SEs *)
      val olsFit = StatsRel.lmRel {
        formula = StatsFormula.parse "y_cont ~ x1 + x2",
        contrasts = [],
        naAction = StatsRel.FailNa,
        weights = NONE,
        covType = Regression.CovHC3,
        alpha = 0.05
      } rel
      val olsClus = Regression.withCovType (Regression.CovCluster1 clusterIds) olsFit
      val tidyOls = StatsRel.tidyOls olsFit
      val glanceOls = StatsRel.glanceOls olsFit
      val augOls = StatsRel.augmentOls olsFit rel
      val () = need (Rel.nrows tidyOls = 3 andalso Rel.nrows glanceOls = 1 andalso Rel.hasCol (augOls, ".fitted"),
                     "broom tidy/glance/augment failed on OLS")

      (* 2. Negative Binomial GLM with unknown theta via StatsRel *)
      val nbFit = StatsRel.glmRel {
        formula = StatsFormula.parse "y_count ~ x1 + x2",
        family = Glm.FamNegBin NONE,
        link = Glm.LinkCanonical,
        contrasts = [],
        naAction = StatsRel.FailNa,
        trials = NONE,
        weights = NONE,
        covType = Regression.CovHC1,
        maxIter = 100,
        tol = 1.0e~8,
        alpha = 0.05
      } rel
      val nbSum = Glm.summary nbFit
      val () = need (#converged nbSum, "NegBin GLM did not converge")
      val thetaEst =
        case #theta nbSum of
          SOME th => th
        | NONE => raise Fail "expected estimated NegBin theta"
      val () = need (thetaEst > 0.5 andalso thetaEst < 20.0,
                     "estimated NegBin theta out of expected range: " ^ fmt3 thetaEst)
      val ame = Glm.marginalEffects {kind = "ame"} nbFit
      val () = need (Vector.length ame >= 2, "expected AME rows for NegBin GLM")

      (* 3. REML-selected penalized spline GAM via StatsRel *)
      val gamFit = StatsRel.gamRel {
        formula = StatsFormula.parse "y_cont ~ s(x1, k=8, bs=\"cr\") + x2",
        family = Glm.FamGaussian,
        link = Glm.LinkCanonical,
        contrasts = [],
        naAction = StatsRel.FailNa,
        weights = NONE,
        criterion = Gam.CritReml,
        maxIter = 80,
        tol = 1.0e~7,
        alpha = 0.05
      } rel
      val gamSum = Gam.summary gamFit
      val () = need (#converged gamSum andalso Gam.effectiveDf gamFit > 3.0,
                     "GAM REML fit failed or collapsed to trivial linear edf")
      val () = need (#devianceExplained gamSum > 0.55,
                     "GAM deviance explained too low: " ^ fmt3 (#devianceExplained gamSum))

      (* 4. Stargazer Markdown & LaTeX multi-model comparison tables *)
      val models = [
        ("OLS (HC3)", StatsPretty.StargazerOls olsFit),
        ("OLS (Cluster)", StatsPretty.StargazerOls olsClus),
        ("NegBin GLM", StatsPretty.StargazerGlm nbFit),
        ("GAM (REML)", StatsPretty.StargazerGam gamFit)
      ]
      val mdTable = StatsPretty.stargazer StatsPretty.FormatMarkdown models
      val texTable = StatsPretty.stargazer StatsPretty.FormatLatex models
      val () = need (String.isSubstring "| OLS (HC3)" mdTable
                     andalso String.isSubstring "\\begin{tabular}" texTable,
                     "stargazer Markdown/LaTeX output invalid")

      (* 5. Export 4-panel OLS diagnostics + GAM smooth figure to SVG *)
      val diagOpts : StatsPlot.plot_opts = {
        title = SOME "OLS Diagnostics (y_cont ~ x1 + x2)",
        xLabel = NONE,
        yLabel = NONE,
        widthPt = 440.0,
        heightPt = 320.0,
        theme = StatsPlotTheme.publication
      }
      val diagFig = StatsPlot.regressionDiagnostics4Panel diagOpts olsFit

      val mGrid = 60
      val xGrid = Tensor.fromRealVector ([mGrid], RealVector.tabulate (mGrid, fn i =>
        ~1.5 + 3.0 * Real.fromInt i / Real.fromInt (mGrid - 1)))
      (* Parametric columns from StatsRel.gamRel for "y_cont ~ s(x1, ...) + x2" are [(Intercept), x2] *)
      val xParNew = Tensor.fromRealVector ([mGrid, 2], RealVector.tabulate (mGrid * 2, fn idx =>
        if idx mod 2 = 0 then 1.0 else 0.0))
      val gamOpts : StatsPlot.plot_opts = {
        title = SOME "REML Cubic Spline Smooth s(x1)",
        xLabel = SOME "x1",
        yLabel = SOME "s(x1) + intercept",
        widthPt = 360.0,
        heightPt = 320.0,
        theme = StatsPlotTheme.publication
      }
      val gamFig = StatsPlot.gamSmoothPlot gamOpts {
        fit = gamFit,
        smoothIdx = 0,
        xGrid = xGrid,
        xParametricNew = SOME xParNew,
        otherSmooths = NONE,
        rugX = NONE,
        zCrit = 1.96
      }
      val fig = VizFigure.row 12.0 [diagFig, gamFig]
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw (FontBook.default ()) fig))
      val () = need (String.isSubstring "<svg" svgStr, "invalid SVG output")
      val () = writeText (OS.Path.concat (dir, "glm_gam_diagnostics.svg"), svgStr)
      val () = writeText (OS.Path.concat (dir, "stargazer_table.tex"), texTable)
    in
      print "=== GLM, GAM & Stargazer Report ===\n"
      ; print ("  NegBin theta=" ^ fmt3 thetaEst
        ^ ", GAM edf=" ^ fmt3 (Gam.effectiveDf gamFit)
        ^ ", GAM dev.expl=" ^ fmt3 (#devianceExplained gamSum) ^ "\n")
      ; print (mdTable ^ "\n")
      ; print ("  Wrote glm_gam_diagnostics.svg & stargazer_table.tex to " ^ dir ^ "\n")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: glm_gam_stargazer_report [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "glm_gam_stargazer_report OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "glm_gam_stargazer_report OK!\n")
end
