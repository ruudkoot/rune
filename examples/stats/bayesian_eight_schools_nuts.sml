(* Standalone Rune-only example: Centered vs. non-centered hierarchical Eight
   Schools model in BayesModel (Autograd + Bijector), sampled via 4-chain NUTS,
   compared against Mean-Field ADVI and Tempered SMC + Bridge Sampling Bayes
   factors, verified via Vehtari rank-R-hat, Bulk/Tail-ESS, E-BFMI, and
   PSIS-LOO-CV, exported to CmdStan CSV (StatsStanCsv) & ArviZ JSON/.npz
   (StatsArvizJson), and plotted via StatsPlot (trace, rank histogram,
   divergence pairs, Pareto-k). Supports --out DIR and -h/--help. *)
structure BayesianEightSchoolsNutsExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("bayesian_eight_schools_nuts failed: " ^ msg)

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

  fun normalLogPdfVec (x : Tensor.f64, mu : Tensor.f64, sigma : Tensor.f64) : Tensor.f64 =
    let
      val z = Tensor.div (Tensor.sub (x, mu), sigma)
      val c = ~0.5 * Math.ln (2.0 * Math.pi)
      val n = Tensor.dim (x, 0)
    in
      Tensor.fromRealVector ([n], RealVector.tabulate (n, fn i =>
        let
          val zi = Tensor.get (z, [i])
          val si = Tensor.get (sigma, [i])
        in
          c - Math.ln si - 0.5 * zi * zi
        end))
    end

  fun runInDir (dir : string) : unit =
    let
      val {y, sigma, names = _} = StatsDataset.eightSchools ()
      val yVar = Autograd.const y
      val sigVar = Autograd.const sigma
      val zero = Autograd.const (Tensor.scalar TensorDtype.f64 0.0)
      val five = Autograd.const (Tensor.scalar TensorDtype.f64 5.0)
      val one = Autograd.const (Tensor.scalar TensorDtype.f64 1.0)

      (* 1. Centered vs. Non-Centered Hierarchical Eight Schools *)
      val centeredModel = BayesModel.build {
        params = [
          {name = "mu", bijector = Bijector.identity 1},
          {name = "tau", bijector = Bijector.exp 1},
          {name = "theta", bijector = Bijector.identity 8}
        ],
        logProbVar = fn p =>
          let
            val mu = Autograd.reshape (p "mu", [])
            val tau = Autograd.reshape (p "tau", [])
            val theta = p "theta"
          in
            Autograd.add (
              Autograd.add (
                LogProb.normal {mu = zero, sigma = five} mu,
                LogProb.halfCauchy {scale = five} tau
              ),
              Autograd.add (
                LogProb.normal {mu = mu, sigma = tau} theta,
                LogProb.normal {mu = theta, sigma = sigVar} yVar
              )
            )
          end,
        pointwiseLogLik = SOME (fn p => normalLogPdfVec (y, p "theta", sigma)),
        generated = NONE
      }

      val nonCenteredModel = BayesModel.build {
        params = [
          {name = "mu", bijector = Bijector.identity 1},
          {name = "tau", bijector = Bijector.exp 1},
          {name = "theta_tilde", bijector = Bijector.identity 8}
        ],
        logProbVar = fn p =>
          let
            val mu = Autograd.reshape (p "mu", [])
            val tau = Autograd.reshape (p "tau", [])
            val thTilde = p "theta_tilde"
            val theta = Autograd.add (mu, Autograd.mul (tau, thTilde))
          in
            Autograd.add (
              Autograd.add (
                LogProb.normal {mu = zero, sigma = five} mu,
                LogProb.halfCauchy {scale = five} tau
              ),
              Autograd.add (
                LogProb.normal {mu = zero, sigma = one} thTilde,
                LogProb.normal {mu = theta, sigma = sigVar} yVar
              )
            )
          end,
        pointwiseLogLik = SOME (fn p =>
          let
            val mu = Tensor.item (p "mu")
            val tau = Tensor.item (p "tau")
            val thTilde = p "theta_tilde"
            val theta = Tensor.fromRealVector ([8], RealVector.tabulate (8, fn i =>
              mu + tau * Tensor.get (thTilde, [i])))
          in
            normalLogPdfVec (y, theta, sigma)
          end),
        generated = NONE
      }

      (* Pooled model (tau = 0, single shared effect mu) for Bayes factor comparison *)
      val pooledModel = BayesModel.build {
        params = [{name = "mu", bijector = Bijector.identity 1}],
        logProbVar = fn p =>
          let
            val mu = Autograd.reshape (p "mu", [])
          in
            Autograd.add (
              LogProb.normal {mu = zero, sigma = five} mu,
              LogProb.normal {mu = mu, sigma = sigVar} yVar
            )
          end,
        pointwiseLogLik = SOME (fn p =>
          let
            val mu = Tensor.item (p "mu")
            val muVec = Tensor.fromRealVector ([8], RealVector.tabulate (8, fn _ => mu))
          in
            normalLogPdfVec (y, muVec, sigma)
          end),
        generated = NONE
      }

      val nutsCfgCent : Mcmc.nuts_config = {
        nChains = 2, nWarmup = 200, nDraws = 200, thin = 1,
        targetAccept = 0.80, maxTreeDepth = 10, initStepSize = NONE,
        massMatrix = Mcmc.MassDiagonal, seed = 0w11
      }
      val nutsCfgNc : Mcmc.nuts_config = {
        nChains = 4, nWarmup = 300, nDraws = 300, thin = 1,
        targetAccept = 0.90, maxTreeDepth = 10, initStepSize = NONE,
        massMatrix = Mcmc.MassDiagonal, seed = 0w22
      }
      val nutsCfgPool : Mcmc.nuts_config = {
        nChains = 4, nWarmup = 250, nDraws = 300, thin = 1,
        targetAccept = 0.85, maxTreeDepth = 10, initStepSize = NONE,
        massMatrix = Mcmc.MassDiagonal, seed = 0w33
      }

      val idCent = Mcmc.sampleNuts nutsCfgCent centeredModel
      val idNc = Mcmc.sampleNuts nutsCfgNc nonCenteredModel
      val idPool = Mcmc.sampleNuts nutsCfgPool pooledModel

      val sumNc = McmcDiag.summarize {hdiProb = 0.90} idNc
      val ebfmiNc = McmcDiag.ebfmi idNc
      val () = Vector.app (fn row =>
        need (#rHat row < 1.05 andalso #essBulk row > 100.0,
              "non-centered NUTS convergence check failed for " ^ #name row
              ^ " (rHat=" ^ fmt3 (#rHat row) ^ ", essBulk=" ^ fmt3 (#essBulk row) ^ ")"))
        sumNc
      val () = Vector.app (fn e => need (e > 0.3, "low E-BFMI in non-centered NUTS: " ^ fmt3 e)) ebfmiNc

      (* 2. PSIS-LOO-CV, WAIC & Model Comparison *)
      val looNc = McmcDiag.psisLoo idNc
      val looPool = McmcDiag.psisLoo idPool
      val waicNc = McmcDiag.waic idNc
      val cmp = McmcDiag.looCompare [("non_centered", looNc), ("pooled", looPool)]
      val () = need (Real.isFinite (#elpdLoo looNc) andalso Real.isFinite (#elpdWaic waicNc),
                     "PSIS-LOO / WAIC non-finite")
      val () = need (Vector.length cmp = 2, "expected 2 rows in looCompare")

      (* 3. Mean-Field ADVI + Tempered SMC + Bridge Sampling Bayes Factor *)
      val adviRes = Bayesian.fitAdvi {
        kind = Bayesian.AdviMeanField,
        init = NONE,
        nDraws = 400,
        maxIter = 800,
        mcSamples = 8,
        learningRate = 0.02,
        tol = 1.0e~4,
        seed = 0w44
      } nonCenteredModel
      val () = need (Real.isFinite (#elbo adviRes) andalso Real.isFinite (#paretoK adviRes),
                     "ADVI ELBO or Pareto-k non-finite")

      val smcRes = Mcmc.sampleSmc {
        nParticles = 160, nMhSteps = 3, essFraction = 0.5, seed = 0w55
      } {
        priorSample = fn g =>
          let
            val (z, g1) = stdNorm g
          in
            (Tensor.fromList TensorDtype.f64 ([1], [5.0 * z]), g1)
          end,
        priorLogProb = fn u =>
          let
            val x = Tensor.get (u, [0])
            val z = x / 5.0
          in
            ~0.5 * Math.ln (2.0 * Math.pi) - Math.ln 5.0 - 0.5 * z * z
          end,
        logLik = fn u =>
          let
            val mu = Tensor.get (u, [0])
            fun sumLp (i, acc) =
              if i >= 8 then acc
              else
                let
                  val yi = Tensor.get (y, [i])
                  val si = Tensor.get (sigma, [i])
                  val z = (yi - mu) / si
                in
                  sumLp (i + 1, acc - 0.5 * Math.ln (2.0 * Math.pi) - Math.ln si - 0.5 * z * z)
                end
          in
            sumLp (0, 0.0)
          end,
        paramSpecs = [{name = "mu", bijector = Bijector.identity 1}]
      }
      val bridgeNc = McmcDiag.bridgeSampling {seed = 0w66} (nonCenteredModel, idNc)
      val bridgePool = McmcDiag.bridgeSampling {seed = 0w67} (pooledModel, idPool)
      val bfNcVsPool = McmcDiag.bayesFactor {
        logMl1 = #logMarginalLik bridgeNc,
        logMl2 = #logMarginalLik bridgePool
      }
      val () = need (Real.isFinite (#logMarginalLik smcRes) andalso Real.isFinite bfNcVsPool,
                     "SMC or Bridge Sampling log marginal likelihood invalid")

      (* 4. CmdStan CSV & ArviZ JSON / .npz Round-Trip Interchange *)
      val csvPaths = List.tabulate (4, fn c =>
        OS.Path.concat (dir, "eight_schools_chain_" ^ Int.toString (c + 1) ^ ".csv"))
      val () = StatsStanCsv.writeFiles {comments = ["model = eight_schools_nc"]} (csvPaths, idNc)
      val csvRead = StatsStanCsv.readFiles StatsError.defaultLimits csvPaths
      val () = need (#nChains (#idata csvRead) = 4 andalso #nDraws (#idata csvRead) = 300,
                     "CmdStan CSV multi-chain round-trip mismatch")

      val arvizJsonPath = OS.Path.concat (dir, "eight_schools.arviz.json")
      val arvizNpzPath = OS.Path.concat (dir, "eight_schools.arviz.npz")
      val () = StatsArvizJson.writeFile (arvizJsonPath, idNc)
      val () = StatsArvizJson.writeArchiveFile {compress = false} (arvizNpzPath, idNc)
      val idJsonRt = StatsArvizJson.readFile StatsError.defaultLimits arvizJsonPath
      val idNpzRt = StatsArvizJson.readArchiveFile StatsError.defaultLimits arvizNpzPath
      val () = need (#nChains idJsonRt = 4 andalso #nDraws idNpzRt = 300,
                     "ArviZ JSON/.npz round-trip mismatch")

      (* 5. Diagnostic Plots: Trace, Rank Histogram, Divergence Pairs & Pareto-k -> SVG *)
      val traceFig = StatsPlot.tracePlot {
        title = SOME "Non-Centered Eight Schools Trace",
        xLabel = SOME "Draw", yLabel = NONE, widthPt = 380.0, heightPt = 260.0,
        theme = StatsPlotTheme.bayesplotTheme
      } {idata = idNc, params = SOME ["mu", "tau"], maxParams = 2}

      val rankFig = StatsPlot.rankHistPlot {
        title = SOME "Vehtari Rank Histogram (mu)",
        xLabel = SOME "Rank", yLabel = SOME "Count", widthPt = 380.0, heightPt = 260.0,
        theme = StatsPlotTheme.bayesplotTheme
      } {idata = idNc, param = "mu", nBins = 10}

      val pairFig = StatsPlot.pairDivergencePlot {
        title = SOME "Centered Funnel Diagnostics",
        xLabel = NONE, yLabel = NONE, widthPt = 380.0, heightPt = 280.0,
        theme = StatsPlotTheme.bayesplotTheme
      } {idata = idCent, params = SOME ["mu", "tau", "theta"], maxParams = 3}

      val pkFig = StatsPlot.paretoKPlot {
        title = SOME "PSIS-LOO Pareto-k (Non-Centered)",
        xLabel = SOME "School", yLabel = SOME "Pareto k", widthPt = 380.0, heightPt = 280.0,
        theme = StatsPlotTheme.bayesplotTheme
      } {loo = looNc}

      val grid = VizFigure.col 14.0 [
        VizFigure.row 12.0 [traceFig, rankFig],
        VizFigure.row 12.0 [pairFig, pkFig]
      ]
      val svgStr = Svg.toString (SvgDraw.fromDraw (Plot.toDraw (FontBook.default ()) grid))
      val () = need (String.isSubstring "<svg" svgStr, "invalid Bayesian diagnostics SVG")
      val () = writeText (OS.Path.concat (dir, "eight_schools_bayesplot.svg"), svgStr)

      val opts = StatsPretty.defaultOptions
      val () = print "=== Bayesian Eight Schools (NUTS, ADVI, SMC, Bridge Sampling, PSIS-LOO) ===\n"
      val () = print (StatsPretty.renderInferenceData opts idNc ^ "\n")
      val () = print (StatsPretty.renderLoo opts looNc ^ "\n")
      val () = print ("  SMC pooled logZ=" ^ fmt3 (#logMarginalLik smcRes)
        ^ ", Bridge BF(NC vs Pooled)=" ^ fmt3 bfNcVsPool
        ^ ", ADVI ELBO=" ^ fmt3 (#elbo adviRes) ^ "\n")
      val () = print ("  Wrote CmdStan CSV, ArviZ JSON/.npz & eight_schools_bayesplot.svg to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: bayesian_eight_schools_nuts [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "bayesian_eight_schools_nuts OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "bayesian_eight_schools_nuts OK!\n")
end
