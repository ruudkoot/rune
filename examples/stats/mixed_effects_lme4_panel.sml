(* Standalone Rune-only example: Nested & crossed REML MixedEffects.lmer
   with Satterthwaite & Kenward-Roger df, ICC, and BLUP caterpillar plot, plus
   multi-way Panel FE/RE (Hausman & Mundlak) and 2SLS/GMM IV econometrics
   (Cragg-Donald weak-IV, Hansen J, Durbin-Wu-Hausman). Supports --out DIR and -h/--help. *)
structure MixedEffectsLme4PanelExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("mixed_effects_lme4_panel failed: " ^ msg)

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

  fun makePanelAndIv (seed : Word64.word) =
    let
      val nFirms = 40
      val nYears = 5
      val n = nFirms * nYears
      val g0 = Random.fromSeed seed
      val (firmAlpha, g1) =
        let
          fun lp (i, gg, acc) =
            if i >= nFirms then (Vector.fromList (List.rev acc), gg)
            else let val (z, g') = stdNorm gg in lp (i + 1, g', (0.75 * z) :: acc) end
        in lp (0, g0, []) end
      val (yearGamma, g2) =
        let
          fun lp (t, gg, acc) =
            if t >= nYears then (Vector.fromList (List.rev acc), gg)
            else let val (z, g') = stdNorm gg in lp (t + 1, g', (0.25 * z) :: acc) end
        in lp (0, g1, []) end

      fun buildPanel (i, gg, yAcc, xAcc, fAcc, tAcc) =
        if i >= n then
          (Tensor.fromList TensorDtype.f64 ([n], List.rev yAcc),
           Tensor.fromList TensorDtype.f64 ([n, 2], List.rev xAcc),
           Tensor.fromList TensorDtype.i64 ([n], List.rev fAcc),
           Tensor.fromList TensorDtype.i64 ([n], List.rev tAcc),
           gg)
        else
          let
            val f = i div nYears
            val t = i mod nYears
            val af = Vector.sub (firmAlpha, f)
            val gt = Vector.sub (yearGamma, t)
            val (z1, gA) = stdNorm gg
            val (z2, gB) = stdNorm gA
            val (eps, gC) = stdNorm gB
            (* Moderate correlation with firm effect + moderate theta so V_FE - V_RE is SPD *)
            val x1 = 0.65 * af + z1
            val x2 = z2
            val y = af + gt + 2.0 * x1 - 1.1 * x2 + 0.85 * eps
          in
            buildPanel (i + 1, gC, y :: yAcc, x2 :: x1 :: xAcc,
                        Int64.fromInt f :: fAcc, Int64.fromInt t :: tAcc)
          end
      val (yP, xP, fIds, tIds, g3) = buildPanel (0, g2, [], [], [], [])

      (* Overidentified IV dataset: 2 excluded instruments z1, z2 for 1 endogenous xEndog *)
      val nIv = 160
      fun buildIv (i, gg, yAcc, xeAcc, xdAcc, zAcc) =
        if i >= nIv then
          (Tensor.fromList TensorDtype.f64 ([nIv], List.rev yAcc),
           Tensor.fromList TensorDtype.f64 ([nIv, 2], List.rev xeAcc),
           Tensor.fromList TensorDtype.f64 ([nIv, 1], List.rev xdAcc),
           Tensor.fromList TensorDtype.f64 ([nIv, 2], List.rev zAcc))
        else
          let
            val (x1, gA) = stdNorm gg
            val (z1, gB) = stdNorm gA
            val (z2, gC) = stdNorm gB
            val (u, gD) = stdNorm gC
            val (v, gE) = stdNorm gD
            val eps = 0.6 * u + 0.8 * v
            val xEnd = 0.3 * x1 + 0.9 * z1 + 0.7 * z2 + u
            val y = 1.0 + 1.5 * x1 + 2.2 * xEnd + eps
          in
            buildIv (i + 1, gE, y :: yAcc, x1 :: 1.0 :: xeAcc,
                     xEnd :: xdAcc, z2 :: z1 :: zAcc)
          end
      val ivData = buildIv (0, g3, [], [], [], [])
    in
      ((yP, xP, fIds, tIds), ivData)
    end

  fun runInDir (dir : string) : unit =
    let
      (* 1. Random-intercept + random-slope REML LMM with Satterthwaite & Kenward-Roger df *)
      val mix = StatsDataset.makeMixedData {
        nGroups = 16, nPerGroup = 10, nFeatures = 2,
        randomSlope = true, tau0 = 1.2, tau1 = 0.6, sigma = 0.5, seed = 0w42
      }
      val xMix = #x mix
      val nMix = Tensor.dim (xMix, 0)
      val x1Col = Tensor.slice (xMix, [Tensor.All, Tensor.Range {start = SOME 1, stop = SOME 2, step = NONE}])
      val zSlope = Tensor.concat {axis = 1} [Tensor.ones TensorDtype.f64 [nMix, 1], x1Col]
      val lmerFit = MixedEffects.fitLmer {
        reml = true,
        x = xMix,
        y = #y mix,
        random = [MixedEffects.RandomSlope {
          name = "subject",
          group = #group mix,
          z = zSlope,
          covStruct = MixedEffects.CovUnstructured,
          slopeNames = SOME (Vector.fromList ["(Intercept)", "x1"])
        }],
        weights = NONE,
        offset = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "x1"]),
        maxIter = 250,
        tol = 1.0e~8,
        alpha = 0.05
      }
      val lmerSum = MixedEffects.summaryLmer lmerFit
      val () = need (#converged lmerSum andalso #remlGradientNorm lmerSum < 1.0e~4,
                     "lmer did not converge cleanly")
      val feSatt = MixedEffects.fixedEffects MixedEffects.DfSatterthwaite lmerFit
      val feKr = MixedEffects.fixedEffects MixedEffects.DfKenwardRoger lmerFit
      val iccRes = MixedEffects.icc lmerFit
      val reBlocks = MixedEffects.randomEffects lmerFit
      val () = need (Vector.length feSatt = 2 andalso Vector.length feKr = 2,
                     "unexpected fixed-effect row counts")
      val () = need (#adjusted iccRes > 0.2 andalso Vector.length reBlocks = 1,
                     "unexpected ICC or random effect block")

      (* 2. Nested & Crossed LMM example *)
      val gSchoolI64 = Tensor.fromList TensorDtype.i64 ([nMix], List.tabulate (nMix, fn i => Int64.fromInt (i div 40)))
      val gRaterI64 = Tensor.fromList TensorDtype.i64 ([nMix], List.tabulate (nMix, fn i => Int64.fromInt (i mod 5)))
      val crossedFit = MixedEffects.fitLmer {
        reml = true,
        x = xMix,
        y = #y mix,
        random = [MixedEffects.Crossed [
          MixedEffects.Nested {
            name = "school_subj",
            groups = [gSchoolI64, #group mix],
            z = NONE,
            covStruct = MixedEffects.CovDiag,
            slopeNames = NONE
          },
          MixedEffects.RandomIntercept {name = "rater", group = gRaterI64}
        ]],
        weights = NONE,
        offset = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "x1"]),
        maxIter = 250,
        tol = 1.0e~8,
        alpha = 0.05
      }
      val () = need (#converged (MixedEffects.summaryLmer crossedFit), "crossed/nested lmer failed")

      (* 3. Caterpillar plot of random intercept BLUPs -> SVG *)
      val catOpts : StatsPlot.plot_opts = {
        title = SOME "Subject Random Intercept BLUPs (95% CI)",
        xLabel = SOME "Conditional mode",
        yLabel = SOME "Subject",
        widthPt = 400.0,
        heightPt = 300.0,
        theme = StatsPlotTheme.publication
      }
      val catFig = StatsPlot.caterpillarPlot catOpts {
        block = Vector.sub (reBlocks, 0),
        colIdx = 0,
        zCrit = 1.96,
        maxDisplay = NONE
      }
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw (FontBook.default ()) catFig))
      val () = need (String.isSubstring "<svg" svgStr, "invalid caterpillar SVG")
      val () = writeText (OS.Path.concat (dir, "lmer_caterpillar.svg"), svgStr)

      (* 4. Two-way Panel FE, Swamy-Arora RE, Hausman & Mundlak tests *)
      val ((yP, xP, fIds, tIds), (yIv, xExog, xEndog, zExcl)) = makePanelAndIv 0w99
      val feFit = Econometrics.fitPanelFe {
        y = yP,
        x = xP,
        feIds = Vector.fromList [fIds, tIds],
        weights = NONE,
        featureNames = SOME (Vector.fromList ["x1", "x2"]),
        covType = Regression.CovCluster1 fIds,
        alpha = 0.05,
        maxIter = 200,
        tol = 1.0e~10
      }
      val reFit = Econometrics.fitPanelRe {
        y = yP,
        x = xP,
        entityIds = fIds,
        method = Econometrics.ReSwamyArora,
        featureNames = SOME (Vector.fromList ["x1", "x2"]),
        covType = Regression.CovClassical,
        alpha = 0.05
      }
      val fe1Way = Econometrics.fitPanelFe {
        y = yP,
        x = xP,
        feIds = Vector.fromList [fIds],
        weights = NONE,
        featureNames = SOME (Vector.fromList ["x1", "x2"]),
        covType = Regression.CovClassical,
        alpha = 0.05,
        maxIter = 200,
        tol = 1.0e~10
      }
      val feBeta1 = Tensor.get (Econometrics.panelParams feFit, [0])
      val () = need (Real.abs (feBeta1 - 2.0) < 0.25, "two-way Panel FE beta1 far from 2.0: " ^ fmt3 feBeta1)
      val hausmanFeRe = Econometrics.hausmanFeRe (fe1Way, reFit)
      val mundlak = Econometrics.mundlakTest {
        y = yP, x = xP, entityIds = fIds, covType = Regression.CovCluster1 fIds
      }
      val () = need (#pValue hausmanFeRe < 0.05 andalso #pValue mundlak < 0.05,
                     "Hausman/Mundlak should reject RE when x1 correlates with firm FE")

      (* 5. Instrumental Variables: 2SLS & 2-step GMM + diagnostics *)
      val iv2sls = Econometrics.fitIv2sls {
        y = yIv,
        xExog = SOME xExog,
        xEndog = xEndog,
        zExcl = zExcl,
        weights = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "x1", "x_endog"]),
        covType = Regression.CovHC1,
        alpha = 0.05
      }
      val ivGmm = Econometrics.fitGmm {
        mode = Econometrics.GmmTwoStep,
        y = yIv,
        xExog = SOME xExog,
        xEndog = xEndog,
        zExcl = zExcl,
        weights = NONE,
        featureNames = SOME (Vector.fromList ["(Intercept)", "x1", "x_endog"]),
        covType = Regression.CovHC1,
        alpha = 0.05
      }
      val weak = Econometrics.weakIvDiagnostics iv2sls
      val jTest = Econometrics.hansenJ ivGmm
      val dwh = Econometrics.hausmanTest iv2sls
      val () = need (#craggDonaldF weak > 20.0, "weak IV F too small")
      val () = need (#pValue jTest > 0.05, "Hansen J rejected valid instruments")
      val () = need (#pValue dwh < 0.05, "Durbin-Wu-Hausman failed to detect endogeneity")

      val opts = StatsPretty.defaultOptions
      val tbl = StatsPretty.stargazer StatsPretty.FormatAscii [
        ("REML LMM", StatsPretty.StargazerLmer lmerFit),
        ("2-way FE", StatsPretty.StargazerPanel feFit),
        ("RE (Swamy)", StatsPretty.StargazerPanel reFit),
        ("2SLS (HC1)", StatsPretty.StargazerIv iv2sls),
        ("GMM-2Step", StatsPretty.StargazerIv ivGmm)
      ]
      val () = print "=== Mixed-Effects (lme4), Panel FE/RE & IV/GMM ===\n"
      val () = print (StatsPretty.renderLmer opts lmerFit ^ "\n")
      val () = print ("  ICC(adj)=" ^ fmt3 (#adjusted iccRes)
        ^ ", Hausman FE/RE p=" ^ fmt3 (#pValue hausmanFeRe)
        ^ ", Mundlak p=" ^ fmt3 (#pValue mundlak) ^ "\n")
      val () = print ("  Weak-IV Cragg-Donald F=" ^ fmt3 (#craggDonaldF weak)
        ^ ", Hansen J p=" ^ fmt3 (#pValue jTest)
        ^ ", DWH endogeneity p=" ^ fmt3 (#pValue dwh) ^ "\n")
      val () = print (tbl ^ "\n")
      val () = print ("  Wrote lmer_caterpillar.svg to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: mixed_effects_lme4_panel [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir handle StatsError.Error e => raise Fail (StatsError.format e); print "mixed_effects_lme4_panel OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d handle StatsError.Error e => raise Fail (StatsError.format e); print "mixed_effects_lme4_panel OK!\n")
end
