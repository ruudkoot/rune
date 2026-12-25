(* Analytic conjugate Bayesian posterior families, MAP optimization, Laplace
   approximation, and Mean-Field / Full-Rank ADVI with PSIS-k diagnostics.

   Implements: BAYESIAN *)
structure Bayesian :> BAYESIAN =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack
  structure B = Blas

  type beta_binomial_result = {
    alpha : real,
    beta : real,
    mean : real,
    variance : real,
    mode : real option,
    ci95 : real * real,
    credibleInterval : real -> real * real,
    predictivePmf : {trials : int, successes : int} -> real,
    predictiveMean : int -> real,
    predictiveVar : int -> real,
    logMarginalLik : real
  }

  type gamma_poisson_result = {
    shape : real,
    rate : real,
    mean : real,
    variance : real,
    mode : real option,
    ci95 : real * real,
    credibleInterval : real -> real * real,
    predictiveDist : Dist.discrete_t,
    predictivePmf : int -> real,
    predictiveMean : real,
    predictiveVar : real,
    logMarginalLik : real
  }

  type normal_known_var_result = {
    mu : real,
    variance : real,
    sd : real,
    ci95 : real * real,
    credibleInterval : real -> real * real,
    predictiveDist : Dist.t,
    predictiveMean : real,
    predictiveVar : real,
    predictivePdf : real -> real,
    predictiveLogPdf : real -> real,
    logMarginalLik : real
  }

  type normal_inv_gamma_result = {
    mu : real,
    kappa : real,
    alpha : real,
    beta : real,
    muMean : real,
    muVar : real option,
    muCi95 : real * real,
    muCredibleInterval : real -> real * real,
    muMarginalLogPdf : real -> real,
    sigma2Dist : Dist.t,
    sigma2Mean : real option,
    sigma2Var : real option,
    predictiveDf : real,
    predictiveLoc : real,
    predictiveScale : real,
    predictiveMean : real,
    predictiveVar : real option,
    predictivePdf : real -> real,
    predictiveLogPdf : real -> real,
    logMarginalLik : real
  }

  type normal_inv_wishart_result = {
    mu : T.f64,
    kappa : real,
    nu : real,
    psi : T.f64,
    muMean : T.f64,
    sigmaMean : T.f64 option,
    predictiveDf : real,
    predictiveDist : StatsDist.mv_t,
    logMarginalLik : real
  }

  type dirichlet_multinomial_result = {
    alpha : T.f64,
    mean : T.f64,
    cov : T.f64,
    predictiveMean : T.f64,
    predictiveCov : T.f64,
    predictiveMeanFor : int -> T.f64,
    predictiveCovFor : int -> T.f64,
    predictiveDist : int -> StatsDist.mv_t,
    logMarginalLik : real
  }

  type map_config = {
    init : T.f64 option,
    nStarts : int,
    maxIter : int,
    gradTol : real,
    stepTol : real,
    seed : Word64.word
  }

  type map_result = {
    params : (string * T.f64) list,
    mode : T.f64,
    logPosterior : real,
    gradNorm : real,
    iterations : int,
    converged : bool
  }

  type laplace_config = {
    mapConfig : map_config,
    nDraws : int,
    seed : Word64.word
  }

  type laplace_result = {
    params : (string * T.f64) list,
    mode : T.f64,
    cov : T.f64,
    hessian : T.f64,
    logPosterior : real,
    logMarginalLikLaplace : real,
    idata : Mcmc.inference_data
  }

  datatype advi_kind =
      AdviMeanField
    | AdviFullRank

  type advi_config = {
    kind : advi_kind,
    init : T.f64 option,
    nDraws : int,
    maxIter : int,
    mcSamples : int,
    learningRate : real,
    tol : real,
    seed : Word64.word
  }

  type advi_result = {
    idata : Mcmc.inference_data,
    mean : T.f64,
    cov : T.f64,
    elbo : real,
    elboHistory : real vector,
    paretoK : real,
    paretoKPassed : bool,
    iterations : int,
    converged : bool
  }

  val lim = StatsError.defaultLimits
  val twoPi = 2.0 * Math.pi
  val lnTwoPi = Math.ln twoPi
  val halfLnTwoPi = 0.5 * lnTwoPi
  val lnPi = Math.ln Math.pi

  fun translateBoundary (f : unit -> 'a) : 'a =
    f ()
    handle StatsError.Error e => raise StatsError.Error e
         | TensorError.TensorError {code, message} =>
             let
               val sc =
                 case code of
                   TensorError.NonFiniteInput => StatsError.NonFiniteInput
                 | TensorError.ShapeMismatch => StatsError.ShapeMismatch
                 | TensorError.InvalidShape => StatsError.ShapeMismatch
                 | TensorError.BroadcastError => StatsError.ShapeMismatch
                 | TensorError.NotPositiveDefinite => StatsError.SingularMatrix
                 | TensorError.SingularMatrix => StatsError.SingularMatrix
                 | TensorError.LimitExceeded => StatsError.LimitExceeded
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | AutogradError.AutogradError {code, message} =>
             let
               val sc =
                 case code of
                   AutogradError.ShapeMismatch => StatsError.ShapeMismatch
                 | AutogradError.NonFiniteGradient => StatsError.NonFiniteInput
                 | AutogradError.DegenerateSpectrum => StatsError.SingularMatrix
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | MathError.Error {kind, msg, ...} =>
             let
               val sc =
                 case kind of
                   MathError.Singular => StatsError.SingularMatrix
                 | MathError.DimensionMismatch => StatsError.ShapeMismatch
                 | MathError.Budget => StatsError.LimitExceeded
                 | MathError.Precision => StatsError.ConvergenceFailure
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, msg)
             end
         | Dist.DomainError msg => StatsError.fail (StatsError.InvalidDistribution, msg)
         | Domain => StatsError.fail (StatsError.InvalidInput, "numerical domain error")
         | Subscript => StatsError.fail (StatsError.ShapeMismatch, "index out of bounds")
         | Size => StatsError.fail (StatsError.LimitExceeded, "size limit exceeded")

  (* ---- Shared Validation & Linear Algebra Helpers ---- *)

  fun checkFiniteReal (name : string, x : real) : unit =
    if Real.isFinite x then ()
    else StatsError.fail (StatsError.NonFiniteInput, name ^ " must be finite")

  fun checkPosReal (name : string, x : real) : unit =
    let val () = checkFiniteReal (name, x)
    in
      if x > 0.0 then ()
      else StatsError.fail (StatsError.InvalidDistribution, name ^ " must be > 0")
    end

  fun checkProb (name : string, p : real) : unit =
    let val () = checkFiniteReal (name, p)
    in
      if p > 0.0 andalso p < 1.0 then ()
      else StatsError.fail (StatsError.InvalidInput, name ^ " must lie strictly in (0, 1)")
    end

  fun checkFiniteVec (name : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains NaN or Inf")
        else loop (i + 1)
    in
      loop 0
    end

  fun allFiniteVec (v : RealVector.vector) : bool =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then true
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else false
    in
      loop 0
    end

  fun checkFinite1D (name : string, t : T.f64) : int * RealVector.vector =
    case T.shape t of
      [n] =>
        let val v = T.toRealVector t
        in checkFiniteVec (name, v); (n, v) end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a 1-D tensor")

  fun meanAndSS (v : RealVector.vector) : real * real =
    let
      val n = RealVector.length v
      fun sumL (i, acc) =
        if i >= n then acc else sumL (i + 1, acc + RealVector.sub (v, i))
      val mean = sumL (0, 0.0) / Real.fromInt n
      fun ssL (i, acc) =
        if i >= n then acc
        else
          let val d = RealVector.sub (v, i) - mean
          in ssL (i + 1, acc + d * d) end
    in
      (mean, ssL (0, 0.0))
    end

  fun multiGammaLog (d : int, a : real) : real =
    let
      val fd = Real.fromInt d
      val c = 0.25 * fd * (fd - 1.0) * lnPi
      fun loop (j, acc) =
        if j > d then acc
        else loop (j + 1, acc + Special.lgamma (a + 0.5 * Real.fromInt (1 - j)))
    in
      c + loop (1, 0.0)
    end

  fun symmetrize2D (d : int, m : T.f64) : T.f64 =
    let
      val v = T.toRealVector m
      val arr = RealArray.array (d * d, 0.0)
      fun row r =
        if r >= d then ()
        else
          let
            fun col c =
              if c > r then ()
              else
                let
                  val avg = 0.5 * (RealVector.sub (v, r * d + c) + RealVector.sub (v, c * d + r))
                in
                  RealArray.update (arr, r * d + c, avg);
                  RealArray.update (arr, c * d + r, avg);
                  col (c + 1)
                end
          in
            col 0; row (r + 1)
          end
      val () = row 0
    in
      T.fromRealVector ([d, d], RealArray.vector arr)
    end

  fun checkSymmetric2D (name : string, d : int, m : T.f64) : unit =
    let
      val v = T.toRealVector m
      fun row r =
        if r >= d then ()
        else
          let
            fun col c =
              if c >= r then ()
              else
                let
                  val a = RealVector.sub (v, r * d + c)
                  val b = RealVector.sub (v, c * d + r)
                  val tol = 1.0e~8 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))
                in
                  if Real.abs (a - b) > tol then
                    StatsError.fail (StatsError.InvalidInput, name ^ " must be symmetric")
                  else col (c + 1)
                end
          in
            col 0; row (r + 1)
          end
    in
      row 0
    end

  fun sumLogDiagChol (d : int, cholL : T.f64) : real =
    let
      val v = T.toRealVector cholL
      fun loop (i, acc) =
        if i >= d then acc
        else
          let val lii = RealVector.sub (v, i * d + i)
          in
            if not (Real.isFinite lii) orelse lii <= 0.0 then
              StatsError.fail (StatsError.SingularMatrix, "Cholesky factor has non-positive diagonal")
            else loop (i + 1, acc + Math.ln lii)
          end
    in
      loop (0, 0.0)
    end

  fun vecEqual (a : RealVector.vector, b : RealVector.vector) : bool =
    let
      val n = RealVector.length a
    in
      if RealVector.length b <> n then false
      else
        let
          fun loop i =
            if i >= n then true
            else if Real.== (RealVector.sub (a, i), RealVector.sub (b, i)) then loop (i + 1)
            else false
        in
          loop 0
        end
    end

  fun randnPair (rng : Random.gen) : real * real * Random.gen =
    let
      val (u1Raw, rng1) = Random.real rng
      val (u2, rng2) = Random.real rng1
      val u1 = if u1Raw < 1.0e~300 then 1.0e~300 else u1Raw
      val r = Math.sqrt (~2.0 * Math.ln u1)
      val theta = twoPi * u2
    in
      (r * Math.cos theta, r * Math.sin theta, rng2)
    end

  fun randnVec (d : int, rng : Random.gen) : RealVector.vector * Random.gen =
    let
      val arr = RealArray.array (d, 0.0)
      fun loop (i, r) =
        if i >= d then r
        else if i + 1 < d then
          let val (z1, z2, r') = randnPair r
          in RealArray.update (arr, i, z1); RealArray.update (arr, i + 1, z2); loop (i + 2, r') end
        else
          let val (z1, _, r') = randnPair r
          in RealArray.update (arr, i, z1); r' end
      val rng' = loop (0, rng)
    in
      (RealArray.vector arr, rng')
    end

  (* ---- Analytic Conjugate Families ---- *)

  fun betaBinomial {priorAlpha : real, priorBeta : real, successes : int, trials : int}
    : beta_binomial_result =
    translateBoundary (fn () =>
      let
        val () = checkPosReal ("Bayesian.betaBinomial.priorAlpha", priorAlpha)
        val () = checkPosReal ("Bayesian.betaBinomial.priorBeta", priorBeta)
        val () =
          if trials < 0 then
            StatsError.fail (StatsError.InvalidInput, "Bayesian.betaBinomial: trials must be >= 0")
          else if trials > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "Bayesian.betaBinomial: trials exceeds maxSamples limit")
          else if successes < 0 orelse successes > trials then
            StatsError.fail (StatsError.InvalidInput, "Bayesian.betaBinomial: successes must satisfy 0 <= successes <= trials")
          else ()

        val fk = Real.fromInt successes
        val fnMinusK = Real.fromInt (trials - successes)
        val fnTrials = Real.fromInt trials
        val alphaPost = priorAlpha + fk
        val betaPost = priorBeta + fnMinusK
        val sumAB = alphaPost + betaPost
        val meanVal = alphaPost / sumAB
        val varVal = (alphaPost * betaPost) / (sumAB * sumAB * (sumAB + 1.0))
        val modeVal =
          if alphaPost > 1.0 andalso betaPost > 1.0 then
            SOME ((alphaPost - 1.0) / (sumAB - 2.0))
          else if alphaPost <= 1.0 andalso betaPost > 1.0 then
            SOME 0.0
          else if alphaPost > 1.0 andalso betaPost <= 1.0 then
            SOME 1.0
          else NONE

        val postDist = Dist.BetaDist {alpha = alphaPost, beta = betaPost}
        fun credInt (prob : real) : real * real =
          translateBoundary (fn () =>
            let
              val () = checkProb ("Bayesian.betaBinomial.credibleInterval", prob)
              val halfTail = 0.5 * (1.0 - prob)
            in
              (Dist.quantile postDist halfTail, Dist.quantile postDist (1.0 - halfTail))
            end)

        fun predPmf {trials = m : int, successes = yNew : int} : real =
          translateBoundary (fn () =>
            if m < 0 then
              StatsError.fail (StatsError.InvalidInput, "Bayesian.betaBinomial.predictivePmf: trials must be >= 0")
            else if m > #maxSamples lim then
              StatsError.fail (StatsError.LimitExceeded, "Bayesian.betaBinomial.predictivePmf: trials exceeds maxSamples")
            else
              StatsDist.extPmf (StatsDist.BetaBinomial {n = m, alpha = alphaPost, beta = betaPost}) yNew)

        fun predMean (m : int) : real =
          if m < 0 then
            StatsError.fail (StatsError.InvalidInput, "Bayesian.betaBinomial.predictiveMean: m must be >= 0")
          else Real.fromInt m * meanVal

        fun predVar (m : int) : real =
          if m < 0 then
            StatsError.fail (StatsError.InvalidInput, "Bayesian.betaBinomial.predictiveVar: m must be >= 0")
          else
            let val fm = Real.fromInt m
            in fm * alphaPost * betaPost * (sumAB + fm) / (sumAB * sumAB * (sumAB + 1.0)) end

        val logComb =
          Special.lgamma (fnTrials + 1.0)
          - Special.lgamma (fk + 1.0)
          - Special.lgamma (fnMinusK + 1.0)
        val logMl = logComb + Special.lbeta (alphaPost, betaPost) - Special.lbeta (priorAlpha, priorBeta)
      in
        {
          alpha = alphaPost,
          beta = betaPost,
          mean = meanVal,
          variance = varVal,
          mode = modeVal,
          ci95 = credInt 0.95,
          credibleInterval = credInt,
          predictivePmf = predPmf,
          predictiveMean = predMean,
          predictiveVar = predVar,
          logMarginalLik = logMl
        }
      end)

  fun gammaPoisson {priorShape : real, priorRate : real, sumY : real, n : int}
    : gamma_poisson_result =
    translateBoundary (fn () =>
      let
        val () = checkPosReal ("Bayesian.gammaPoisson.priorShape", priorShape)
        val () = checkPosReal ("Bayesian.gammaPoisson.priorRate", priorRate)
        val () = checkFiniteReal ("Bayesian.gammaPoisson.sumY", sumY)
        val () =
          if sumY < 0.0 then
            StatsError.fail (StatsError.InvalidInput, "Bayesian.gammaPoisson: sumY must be >= 0")
          else if n < 0 then
            StatsError.fail (StatsError.InvalidInput, "Bayesian.gammaPoisson: n must be >= 0")
          else if n > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "Bayesian.gammaPoisson: n exceeds maxSamples limit")
          else if n = 0 andalso sumY > 0.0 then
            StatsError.fail (StatsError.InvalidInput, "Bayesian.gammaPoisson: sumY > 0 impossible when n = 0")
          else ()

        val fnObs = Real.fromInt n
        val shapePost = priorShape + sumY
        val ratePost = priorRate + fnObs
        val meanVal = shapePost / ratePost
        val varVal = shapePost / (ratePost * ratePost)
        val modeVal = if shapePost >= 1.0 then SOME ((shapePost - 1.0) / ratePost) else NONE

        val postDist = Dist.GammaDist {shape = shapePost, rate = ratePost}
        fun credInt (prob : real) : real * real =
          translateBoundary (fn () =>
            let
              val () = checkProb ("Bayesian.gammaPoisson.credibleInterval", prob)
              val halfTail = 0.5 * (1.0 - prob)
            in
              (Dist.quantile postDist halfTail, Dist.quantile postDist (1.0 - halfTail))
            end)

        val predDist = Dist.NegativeBinomial {r = shapePost, p = ratePost / (ratePost + 1.0)}
        fun predPmf (k : int) : real =
          translateBoundary (fn () => Dist.pmf predDist k)

        val predMean = Dist.discreteMean predDist
        val predVar = Dist.discreteVariance predDist

        val logMl =
          if n = 0 then 0.0
          else
            let
              val sumTerm = if sumY > 0.0 then sumY * Math.ln fnObs else 0.0
            in
              Special.lgamma (priorShape + sumY)
              - Special.lgamma priorShape
              - Special.lgamma (sumY + 1.0)
              + priorShape * Math.ln priorRate
              + sumTerm
              - (priorShape + sumY) * Math.ln (priorRate + fnObs)
            end
      in
        {
          shape = shapePost,
          rate = ratePost,
          mean = meanVal,
          variance = varVal,
          mode = modeVal,
          ci95 = credInt 0.95,
          credibleInterval = credInt,
          predictiveDist = predDist,
          predictivePmf = predPmf,
          predictiveMean = predMean,
          predictiveVar = predVar,
          logMarginalLik = logMl
        }
      end)

  fun normalKnownVar {priorMu : real, priorVar : real, obsVar : real, y : T.f64}
    : normal_known_var_result =
    translateBoundary (fn () =>
      let
        val () = checkFiniteReal ("Bayesian.normalKnownVar.priorMu", priorMu)
        val () = checkPosReal ("Bayesian.normalKnownVar.priorVar", priorVar)
        val () = checkPosReal ("Bayesian.normalKnownVar.obsVar", obsVar)
        val (n, yv) = checkFinite1D ("Bayesian.normalKnownVar.y", y)
        val () =
          if n < 1 then
            StatsError.fail (StatsError.EmptyData, "Bayesian.normalKnownVar: y must be non-empty")
          else if n > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "Bayesian.normalKnownVar: y exceeds maxSamples limit")
          else ()

        val fnObs = Real.fromInt n
        val (yBar, ss) = meanAndSS yv
        val priorPrec = 1.0 / priorVar
        val likPrec = fnObs / obsVar
        val postVar = 1.0 / (priorPrec + likPrec)
        val postSd = Math.sqrt postVar
        val postMu = postVar * (priorMu * priorPrec + fnObs * yBar / obsVar)

        val postDist = Dist.Normal {mu = postMu, sigma = postSd}
        fun credInt (prob : real) : real * real =
          translateBoundary (fn () =>
            let
              val () = checkProb ("Bayesian.normalKnownVar.credibleInterval", prob)
              val halfTail = 0.5 * (1.0 - prob)
            in
              (Dist.quantile postDist halfTail, Dist.quantile postDist (1.0 - halfTail))
            end)

        val predVar = postVar + obsVar
        val predSd = Math.sqrt predVar
        val predDist = Dist.Normal {mu = postMu, sigma = predSd}
        fun predPdf (yNew : real) : real =
          translateBoundary (fn () => (checkFiniteReal ("predictivePdf", yNew); Dist.pdf predDist yNew))
        fun predLogPdf (yNew : real) : real =
          translateBoundary (fn () => (checkFiniteReal ("predictiveLogPdf", yNew); Dist.logPdf predDist yNew))

        val denom = obsVar + fnObs * priorVar
        val diff = yBar - priorMu
        val logMl =
          ~0.5 * fnObs * Math.ln (twoPi * obsVar)
          - 0.5 * ss / obsVar
          - 0.5 * Math.ln (1.0 + fnObs * priorVar / obsVar)
          - 0.5 * (fnObs * diff * diff) / denom
      in
        {
          mu = postMu,
          variance = postVar,
          sd = postSd,
          ci95 = credInt 0.95,
          credibleInterval = credInt,
          predictiveDist = predDist,
          predictiveMean = postMu,
          predictiveVar = predVar,
          predictivePdf = predPdf,
          predictiveLogPdf = predLogPdf,
          logMarginalLik = logMl
        }
      end)

  fun normalInvGamma {mu0 : real, kappa0 : real, alpha0 : real, beta0 : real, y : T.f64}
    : normal_inv_gamma_result =
    translateBoundary (fn () =>
      let
        val () = checkFiniteReal ("Bayesian.normalInvGamma.mu0", mu0)
        val () = checkPosReal ("Bayesian.normalInvGamma.kappa0", kappa0)
        val () = checkPosReal ("Bayesian.normalInvGamma.alpha0", alpha0)
        val () = checkPosReal ("Bayesian.normalInvGamma.beta0", beta0)
        val (n, yv) = checkFinite1D ("Bayesian.normalInvGamma.y", y)
        val () =
          if n < 1 then
            StatsError.fail (StatsError.EmptyData, "Bayesian.normalInvGamma: y must be non-empty")
          else if n > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "Bayesian.normalInvGamma: y exceeds maxSamples limit")
          else ()

        val fnObs = Real.fromInt n
        val (yBar, ss) = meanAndSS yv
        val kappaN = kappa0 + fnObs
        val muN = (kappa0 * mu0 + fnObs * yBar) / kappaN
        val alphaN = alpha0 + 0.5 * fnObs
        val diff0 = yBar - mu0
        val betaN = beta0 + 0.5 * ss + 0.5 * (kappa0 * fnObs / kappaN) * diff0 * diff0

        val nu = 2.0 * alphaN
        val muScale = Math.sqrt (betaN / (alphaN * kappaN))
        val tBase = Dist.StudentT {df = nu}
        val lnMuScale = Math.ln muScale

        fun muCredInt (prob : real) : real * real =
          translateBoundary (fn () =>
            let
              val () = checkProb ("Bayesian.normalInvGamma.muCredibleInterval", prob)
              val q = Dist.quantile tBase (0.5 * (1.0 + prob))
            in
              (muN - q * muScale, muN + q * muScale)
            end)

        fun muMargLogPdf (m : real) : real =
          translateBoundary (fn () =>
            (checkFiniteReal ("muMarginalLogPdf", m);
             Dist.logPdf tBase ((m - muN) / muScale) - lnMuScale))

        val muVarOpt =
          if nu > 2.0 then SOME (muScale * muScale * nu / (nu - 2.0)) else NONE

        val s2Dist = Dist.InverseGamma {shape = alphaN, scale = betaN}
        val s2MeanOpt = Dist.mean s2Dist
        val s2VarOpt = Dist.variance s2Dist

        val predScale = Math.sqrt (betaN * (kappaN + 1.0) / (alphaN * kappaN))
        val lnPredScale = Math.ln predScale
        val predVarOpt =
          if nu > 2.0 then SOME (predScale * predScale * nu / (nu - 2.0)) else NONE

        fun predLogPdf (yNew : real) : real =
          translateBoundary (fn () =>
            (checkFiniteReal ("predictiveLogPdf", yNew);
             Dist.logPdf tBase ((yNew - muN) / predScale) - lnPredScale))

        fun predPdf (yNew : real) : real =
          Math.exp (predLogPdf yNew)

        val logMl =
          Special.lgamma alphaN
          - Special.lgamma alpha0
          + alpha0 * Math.ln beta0
          - alphaN * Math.ln betaN
          + 0.5 * (Math.ln kappa0 - Math.ln kappaN)
          - 0.5 * fnObs * lnTwoPi
      in
        {
          mu = muN,
          kappa = kappaN,
          alpha = alphaN,
          beta = betaN,
          muMean = muN,
          muVar = muVarOpt,
          muCi95 = muCredInt 0.95,
          muCredibleInterval = muCredInt,
          muMarginalLogPdf = muMargLogPdf,
          sigma2Dist = s2Dist,
          sigma2Mean = s2MeanOpt,
          sigma2Var = s2VarOpt,
          predictiveDf = nu,
          predictiveLoc = muN,
          predictiveScale = predScale,
          predictiveMean = muN,
          predictiveVar = predVarOpt,
          predictivePdf = predPdf,
          predictiveLogPdf = predLogPdf,
          logMarginalLik = logMl
        }
      end)

  fun normalInvWishart {mu0 : T.f64, kappa0 : real, nu0 : real, psi0 : T.f64, yMat : T.f64}
    : normal_inv_wishart_result =
    translateBoundary (fn () =>
      let
        val (n, d) =
          case T.shape yMat of
            [r, c] => (r, c)
          | _ => StatsError.fail (StatsError.ShapeMismatch, "Bayesian.normalInvWishart: yMat must be 2-D [n, d]")
        val () =
          if n < 1 orelse d < 1 then
            StatsError.fail (StatsError.EmptyData, "Bayesian.normalInvWishart: yMat must be non-empty")
          else if n > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "Bayesian.normalInvWishart: n exceeds maxSamples limit")
          else if d > #maxFeatures lim then
            StatsError.fail (StatsError.LimitExceeded, "Bayesian.normalInvWishart: d exceeds maxFeatures limit")
          else ()
        val yVec = T.toRealVector yMat
        val () = checkFiniteVec ("Bayesian.normalInvWishart.yMat", yVec)

        val (dMu, mu0Vec) = checkFinite1D ("Bayesian.normalInvWishart.mu0", mu0)
        val () =
          if dMu <> d then
            StatsError.fail (StatsError.ShapeMismatch, "Bayesian.normalInvWishart: mu0 length mismatches d")
          else ()

        val () =
          case T.shape psi0 of
            [r, c] =>
              if r <> d orelse c <> d then
                StatsError.fail (StatsError.ShapeMismatch, "Bayesian.normalInvWishart: psi0 shape must be [d, d]")
              else ()
          | _ => StatsError.fail (StatsError.ShapeMismatch, "Bayesian.normalInvWishart: psi0 must be 2-D [d, d]")
        val psi0Vec = T.toRealVector psi0
        val () = checkFiniteVec ("Bayesian.normalInvWishart.psi0", psi0Vec)
        val () = checkSymmetric2D ("Bayesian.normalInvWishart.psi0", d, psi0)
        val psi0Sym = symmetrize2D (d, psi0)
        val cholPsi0 = L.cholesky {uplo = L.Lower} psi0Sym
        val logDetPsi0 = 2.0 * sumLogDiagChol (d, cholPsi0)

        val () = checkPosReal ("Bayesian.normalInvWishart.kappa0", kappa0)
        val () = checkFiniteReal ("Bayesian.normalInvWishart.nu0", nu0)
        val () =
          if nu0 <= Real.fromInt (d - 1) then
            StatsError.fail (StatsError.InvalidDistribution,
              "Bayesian.normalInvWishart: nu0 must satisfy nu0 > d - 1")
          else ()

        val fnObs = Real.fromInt n
        val fd = Real.fromInt d
        val yBarArr = RealArray.array (d, 0.0)
        val () =
          let
            fun row i =
              if i >= n then ()
              else
                let
                  val off = i * d
                  fun col j =
                    if j >= d then ()
                    else (
                      RealArray.update (yBarArr, j, RealArray.sub (yBarArr, j) + RealVector.sub (yVec, off + j));
                      col (j + 1)
                    )
                in col 0; row (i + 1) end
            val () = row 0
            fun divJ j =
              if j >= d then ()
              else (RealArray.update (yBarArr, j, RealArray.sub (yBarArr, j) / fnObs); divJ (j + 1))
          in divJ 0 end
        val yBarVec = RealArray.vector yBarArr

        val sArr = RealArray.array (d * d, 0.0)
        val () =
          let
            fun row i =
              if i >= n then ()
              else
                let
                  val off = i * d
                  fun rLoop r =
                    if r >= d then ()
                    else
                      let
                        val dr = RealVector.sub (yVec, off + r) - RealVector.sub (yBarVec, r)
                        fun cLoop c =
                          if c > r then ()
                          else
                            let
                              val dc = RealVector.sub (yVec, off + c) - RealVector.sub (yBarVec, c)
                              val idx = r * d + c
                            in
                              RealArray.update (sArr, idx, RealArray.sub (sArr, idx) + dr * dc);
                              cLoop (c + 1)
                            end
                      in cLoop 0; rLoop (r + 1) end
                in rLoop 0; row (i + 1) end
          in row 0 end

        val kappaN = kappa0 + fnObs
        val nuN = nu0 + fnObs
        val muNVec = RealVector.tabulate (d, fn j =>
          (kappa0 * RealVector.sub (mu0Vec, j) + fnObs * RealVector.sub (yBarVec, j)) / kappaN)
        val muN = T.fromRealVector ([d], muNVec)

        val w0 = (kappa0 * fnObs) / kappaN
        val psiNArr = RealArray.array (d * d, 0.0)
        val () =
          let
            val psi0SymV = T.toRealVector psi0Sym
            fun rLoop r =
              if r >= d then ()
              else
                let
                  val dr0 = RealVector.sub (yBarVec, r) - RealVector.sub (mu0Vec, r)
                  fun cLoop c =
                    if c > r then ()
                    else
                      let
                        val dc0 = RealVector.sub (yBarVec, c) - RealVector.sub (mu0Vec, c)
                        val idx = r * d + c
                        val v = RealVector.sub (psi0SymV, idx) + RealArray.sub (sArr, idx) + w0 * dr0 * dc0
                      in
                        RealArray.update (psiNArr, idx, v);
                        RealArray.update (psiNArr, c * d + r, v);
                        cLoop (c + 1)
                      end
                in cLoop 0; rLoop (r + 1) end
          in rLoop 0 end
        val psiN = T.fromRealVector ([d, d], RealArray.vector psiNArr)
        val cholPsiN = L.cholesky {uplo = L.Lower} psiN
        val logDetPsiN = 2.0 * sumLogDiagChol (d, cholPsiN)

        val predDf = nuN - fd + 1.0
        val predScale = Math.sqrt ((kappaN + 1.0) / (kappaN * predDf))
        val predChol = T.mul (T.scalar D.f64 predScale, cholPsiN)
        val predDist = StatsDist.MvStudentT {df = predDf, mean = muN, chol = predChol}

        val sigmaMeanOpt =
          if nuN > fd + 1.0 then
            SOME (T.div (psiN, T.scalar D.f64 (nuN - fd - 1.0)))
          else NONE

        val logMl =
          ~0.5 * Real.fromInt (n * d) * lnPi
          + multiGammaLog (d, 0.5 * nuN)
          - multiGammaLog (d, 0.5 * nu0)
          + 0.5 * nu0 * logDetPsi0
          - 0.5 * nuN * logDetPsiN
          + 0.5 * fd * (Math.ln kappa0 - Math.ln kappaN)
      in
        {
          mu = muN,
          kappa = kappaN,
          nu = nuN,
          psi = psiN,
          muMean = muN,
          sigmaMean = sigmaMeanOpt,
          predictiveDf = predDf,
          predictiveDist = predDist,
          logMarginalLik = logMl
        }
      end)

  fun dirichletMultinomial {alpha : T.f64, counts : T.f64}
    : dirichlet_multinomial_result =
    translateBoundary (fn () =>
      let
        val (k, alphaV) = checkFinite1D ("Bayesian.dirichletMultinomial.alpha", alpha)
        val (kc, countsV) = checkFinite1D ("Bayesian.dirichletMultinomial.counts", counts)
        val () =
          if k < 2 then
            StatsError.fail (StatsError.InvalidDistribution,
              "Bayesian.dirichletMultinomial: alpha requires dimension >= 2")
          else if k > #maxFeatures lim then
            StatsError.fail (StatsError.LimitExceeded,
              "Bayesian.dirichletMultinomial: alpha exceeds maxFeatures limit")
          else if kc <> k then
            StatsError.fail (StatsError.ShapeMismatch,
              "Bayesian.dirichletMultinomial: counts length mismatches alpha")
          else ()

        fun scan (i, sumA0, sumN, lgammaC, lgammaDiff) =
          if i >= k then (sumA0, sumN, lgammaC, lgammaDiff)
          else
            let
              val ai = RealVector.sub (alphaV, i)
              val ciRaw = RealVector.sub (countsV, i)
              val ci = Real.realRound ciRaw
              val () =
                if ai <= 0.0 then
                  StatsError.fail (StatsError.InvalidDistribution,
                    "Bayesian.dirichletMultinomial: alpha entries must be > 0")
                else if ciRaw < ~1.0e~12 orelse Real.abs (ciRaw - ci) > 1.0e~12 then
                  StatsError.fail (StatsError.InvalidInput,
                    "Bayesian.dirichletMultinomial: counts must be non-negative integers")
                else ()
              val ciClean = if ci < 0.0 then 0.0 else ci
            in
              scan (i + 1,
                    sumA0 + ai,
                    sumN + ciClean,
                    lgammaC + Special.lgamma (ciClean + 1.0),
                    lgammaDiff + Special.lgamma (ai + ciClean) - Special.lgamma ai)
            end
        val (sumA0, sumN, sumLgC, sumLgDiff) = scan (0, 0.0, 0.0, 0.0, 0.0)
        val countsClean = RealVector.tabulate (k, fn i =>
          let val c = Real.realRound (RealVector.sub (countsV, i))
          in if c < 0.0 then 0.0 else c end)
        val alphaPostV = RealVector.tabulate (k, fn i =>
          RealVector.sub (alphaV, i) + RealVector.sub (countsClean, i))
        val alphaPost = T.fromRealVector ([k], alphaPostV)
        val sumAPost = sumA0 + sumN

        val meanV = RealVector.tabulate (k, fn i => RealVector.sub (alphaPostV, i) / sumAPost)
        val meanT = T.fromRealVector ([k], meanV)

        fun buildCov (scaleFactor : real) : T.f64 =
          let
            val arr = RealArray.array (k * k, 0.0)
            fun rLoop r =
              if r >= k then ()
              else
                let
                  val mr = RealVector.sub (meanV, r)
                  fun cLoop c =
                    if c > r then ()
                    else
                      let
                        val mc = RealVector.sub (meanV, c)
                        val v = scaleFactor * mr * ((if r = c then 1.0 else 0.0) - mc)
                      in
                        RealArray.update (arr, r * k + c, v);
                        RealArray.update (arr, c * k + r, v);
                        cLoop (c + 1)
                      end
                in cLoop 0; rLoop (r + 1) end
            val () = rLoop 0
          in
            T.fromRealVector ([k, k], RealArray.vector arr)
          end

        val postCov = buildCov (1.0 / (sumAPost + 1.0))

        fun predMeanFor (m : int) : T.f64 =
          if m < 0 then
            StatsError.fail (StatsError.InvalidInput,
              "Bayesian.dirichletMultinomial.predictiveMeanFor: m must be >= 0")
          else if m > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded,
              "Bayesian.dirichletMultinomial.predictiveMeanFor: m exceeds maxSamples")
          else T.mul (T.scalar D.f64 (Real.fromInt m), meanT)

        fun predCovFor (m : int) : T.f64 =
          if m < 0 then
            StatsError.fail (StatsError.InvalidInput,
              "Bayesian.dirichletMultinomial.predictiveCovFor: m must be >= 0")
          else if m > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded,
              "Bayesian.dirichletMultinomial.predictiveCovFor: m exceeds maxSamples")
          else
            let val fm = Real.fromInt m
            in buildCov (fm * (sumAPost + fm) / (sumAPost + 1.0)) end

        fun predDist (m : int) : StatsDist.mv_t =
          if m < 0 then
            StatsError.fail (StatsError.InvalidInput,
              "Bayesian.dirichletMultinomial.predictiveDist: m must be >= 0")
          else StatsDist.DirichletMultinomial {n = m, alpha = alphaPost}

        val logMl =
          Special.lgamma (sumN + 1.0)
          - sumLgC
          + Special.lgamma sumA0
          - Special.lgamma sumAPost
          + sumLgDiff
      in
        {
          alpha = alphaPost,
          mean = meanT,
          cov = postCov,
          predictiveMean = meanT,
          predictiveCov = buildCov 1.0,
          predictiveMeanFor = predMeanFor,
          predictiveCovFor = predCovFor,
          predictiveDist = predDist,
          logMarginalLik = logMl
        }
      end)

  (* ---- InferenceData Assembly & Safe Unconstrained Evaluation ---- *)

  fun safeEvalUnconstrained (model : BayesModel.t, d : int, u : T.f64)
    : (real * T.f64) option =
    let
      val (lp, g) = BayesModel.evalUnconstrained model u
      val gv = T.toRealVector g
    in
      if Real.isFinite lp andalso T.shape g = [d] andalso allFiniteVec gv then
        SOME (lp, g)
      else NONE
    end
    handle StatsError.Error _ => NONE

  fun findFiniteStart (model : BayesModel.t, d : int, initOpt : T.f64 option, rng : Random.gen)
    : RealVector.vector * Random.gen =
    case initOpt of
      SOME u0 =>
        let val _ = BayesModel.evalUnconstrained model u0
        in (T.toRealVector u0, rng) end
    | NONE =>
        let
          val z0 = RealVector.tabulate (d, fn _ => 0.0)
        in
          case safeEvalUnconstrained (model, d, T.fromRealVector ([d], z0)) of
            SOME _ => (z0, rng)
          | NONE =>
              let
                fun tryLoop (attempt, radius, r) =
                  if attempt >= 32 then
                    StatsError.fail (StatsError.InvalidInput,
                      "Bayesian: unable to find a finite initial point in unconstrained space")
                  else
                    let
                      val arr = RealArray.array (d, 0.0)
                      fun fill (i, g) =
                        if i >= d then g
                        else
                          let val (u, g') = Random.real g
                          in
                            RealArray.update (arr, i, (2.0 * u - 1.0) * radius);
                            fill (i + 1, g')
                          end
                      val r' = fill (0, r)
                      val uv = RealArray.vector arr
                    in
                      case safeEvalUnconstrained (model, d, T.fromRealVector ([d], uv)) of
                        SOME _ => (uv, r')
                      | NONE => tryLoop (attempt + 1, radius * 0.5, r')
                    end
              in
                tryLoop (0, 2.0, rng)
              end
        end

  fun assembleInferenceData (model : BayesModel.t,
                             nDraws : int,
                             draws : RealVector.vector vector,
                             rng : Random.gen) : Mcmc.inference_data =
    let
      val d = BayesModel.unconstrainedDim model
      val specs = BayesModel.paramSpecs model
      val paramBufs =
        List.map (fn {name, bijector} =>
          let
            val cShp = Bijector.constrainedShape bijector
            val elemCnt = List.foldl op * 1 cShp
            val arr = RealArray.array (nDraws * elemCnt, 0.0)
          in
            (name, cShp, elemCnt, arr)
          end
        ) specs
      val llBufRef : (int list * int * RealArray.array) option ref = ref NONE
      val ppBufsRef : (string * int list * int * RealArray.array) list option ref = ref NONE
      val rngRef = ref rng

      fun copySlice (src : T.f64, dst : RealArray.array, dstOff : int, len : int) : unit =
        let
          val sv = T.toRealVector src
          fun lp k =
            if k >= len then ()
            else (RealArray.update (dst, dstOff + k, RealVector.sub (sv, k)); lp (k + 1))
        in
          lp 0
        end

      fun processDraw i =
        if i >= nDraws then ()
        else
          let
            val uVec = Vector.sub (draws, i)
            val uT = T.fromRealVector ([d], uVec)
            val cPairs = BayesModel.constrain model uT
            val () =
              ListPair.appEq (fn ((_, cT), (_, _, elemCnt, arr)) =>
                copySlice (cT, arr, i * elemCnt, elemCnt)
              ) (cPairs, paramBufs)
            val () =
              case BayesModel.evalPointwiseLogLik model uT of
                NONE => ()
              | SOME llT =>
                  let
                    val llShp = T.shape llT
                    val llLen = T.size llT
                    val (_, _, arr) =
                      case !llBufRef of
                        SOME info => info
                      | NONE =>
                          let val info = (llShp, llLen, RealArray.array (nDraws * llLen, 0.0))
                          in llBufRef := SOME info; info end
                  in
                    if T.size llT <> llLen then
                      StatsError.fail (StatsError.ShapeMismatch,
                        "pointwiseLogLik output shape changed across draws")
                    else copySlice (llT, arr, i * llLen, llLen)
                  end
            val () =
              case BayesModel.evalGenerated model (uT, !rngRef) of
                NONE => ()
              | SOME (genList, rng') =>
                  let
                    val () = rngRef := rng'
                    val bufs =
                      case !ppBufsRef of
                        SOME bs => bs
                      | NONE =>
                          let
                            val bs =
                              List.map (fn (nm, t) =>
                                let
                                  val shp = T.shape t
                                  val cnt = T.size t
                                in
                                  (nm, shp, cnt, RealArray.array (nDraws * cnt, 0.0))
                                end
                              ) genList
                          in
                            ppBufsRef := SOME bs; bs
                          end
                  in
                    if List.length genList <> List.length bufs then
                      StatsError.fail (StatsError.ShapeMismatch,
                        "generated quantities length changed across draws")
                    else
                      ListPair.appEq (fn ((_, t), (_, _, cnt, arr)) =>
                        if T.size t <> cnt then
                          StatsError.fail (StatsError.ShapeMismatch,
                            "generated quantity shape changed across draws")
                        else copySlice (t, arr, i * cnt, cnt)
                      ) (genList, bufs)
                  end
          in
            processDraw (i + 1)
          end
      val () = processDraw 0

      val posterior =
        List.map (fn (name, cShp, _, arr) =>
          (name, T.fromRealVector ([1, nDraws] @ cShp, RealArray.vector arr))
        ) paramBufs
      val logLikelihood =
        case !llBufRef of
          NONE => NONE
        | SOME (llShp, _, arr) =>
            SOME (T.fromRealVector ([1, nDraws] @ llShp, RealArray.vector arr))
      val posteriorPredictive =
        case !ppBufsRef of
          NONE => []
        | SOME bufs =>
            List.map (fn (nm, shp, _, arr) =>
              (nm, T.fromRealVector ([1, nDraws] @ shp, RealArray.vector arr))
            ) bufs
    in
      {
        nChains = 1,
        nDraws = nDraws,
        posterior = posterior,
        logLikelihood = logLikelihood,
        posteriorPredictive = posteriorPredictive,
        sampleStats = NONE
      }
    end

  (* ---- MAP Optimization ---- *)

  val defaultMapConfig : map_config = {
    init = NONE,
    nStarts = 3,
    maxIter = 500,
    gradTol = 1.0e~7,
    stepTol = 1.0e~10,
    seed = 0w42
  }

  fun validateMapConfig (d : int, cfg : map_config) : unit =
    let
      val () =
        if d < 1 then
          StatsError.fail (StatsError.InvalidInput, "Bayesian.fitMap: model unconstrained dim must be >= 1")
        else if #nStarts cfg < 1 then
          StatsError.fail (StatsError.InvalidConfig, "Bayesian.fitMap: nStarts must be >= 1")
        else if #nStarts cfg > #maxIter lim then
          StatsError.fail (StatsError.LimitExceeded, "Bayesian.fitMap: nStarts exceeds maxIter limit")
        else if #maxIter cfg < 1 then
          StatsError.fail (StatsError.InvalidConfig, "Bayesian.fitMap: maxIter must be >= 1")
        else if #maxIter cfg > #maxIter lim then
          StatsError.fail (StatsError.LimitExceeded, "Bayesian.fitMap: maxIter exceeds maxIter limit")
        else ()
      val () = checkFiniteReal ("Bayesian.fitMap.gradTol", #gradTol cfg)
      val () = checkFiniteReal ("Bayesian.fitMap.stepTol", #stepTol cfg)
      val () =
        if #gradTol cfg < 0.0 orelse #stepTol cfg < 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "Bayesian.fitMap: tolerances must be >= 0")
        else ()
      val () =
        case #init cfg of
          NONE => ()
        | SOME u0 =>
            let val (du, _) = checkFinite1D ("Bayesian.fitMap.init", u0)
            in
              if du <> d then
                StatsError.fail (StatsError.ShapeMismatch,
                  "Bayesian.fitMap: init length mismatches unconstrainedDim")
              else ()
            end
    in
      ()
    end

  fun fitMap (cfg : map_config) (model : BayesModel.t) : map_result =
    translateBoundary (fn () =>
      let
        val d = BayesModel.unconstrainedDim model
        val () = validateMapConfig (d, cfg)

        (* Cached negative log-posterior evaluator avoiding duplicate AD passes at identical u. *)
        val cacheRef : (RealVector.vector * real * T.f64) option ref = ref NONE

        fun evalNeg (u : T.f64) : real * T.f64 =
          let
            val uv = T.toRealVector u
          in
            case !cacheRef of
              SOME (prevU, prevObj, prevGrad) =>
                if vecEqual (uv, prevU) then (prevObj, prevGrad)
                else
                  let
                    val (lp, g) = BayesModel.evalUnconstrained model u
                    val negObj = ~lp
                    val negG = T.neg g
                  in
                    cacheRef := SOME (uv, negObj, negG);
                    (negObj, negG)
                  end
            | NONE =>
                let
                  val (lp, g) = BayesModel.evalUnconstrained model u
                  val negObj = ~lp
                  val negG = T.neg g
                in
                  cacheRef := SOME (uv, negObj, negG);
                  (negObj, negG)
                end
          end

        fun objFn (u : T.f64) : real = #1 (evalNeg u)
        fun gradFn (u : T.f64) : T.f64 = #2 (evalNeg u)

        fun tryStart (uInit : T.f64) : (T.f64 * real * int * bool) option =
          let
            val res = TensorOptimize.lbfgs {
              objective = objFn,
              grad = gradFn,
              initial = uInit,
              historySize = Int.min (20, Int.max (5, d)),
              gradTol = #gradTol cfg,
              stepTol = #stepTol cfg,
              maxIter = #maxIter cfg
            }
          in
            SOME (#params res, ~(#objective res), #iterations res, #converged res)
          end
          handle MathError.Error _ =>
            (let
               val res = TensorOptimize.conjugateGradient {
                 objective = objFn,
                 grad = gradFn,
                 initial = uInit,
                 gradTol = #gradTol cfg,
                 maxIter = #maxIter cfg
               }
             in
               SOME (#params res, ~(#objective res), #iterations res, #converged res)
             end
             handle MathError.Error _ =>
               (let
                  val res = Optimize.nelderMead {
                    objective = fn v => objFn (T.fromVector D.f64 ([d], v)),
                    initial = T.toVector uInit,
                    step = Vector.tabulate (d, fn _ => 0.25),
                    tol = Real.max (1.0e~10, #stepTol cfg),
                    maxIter = #maxIter cfg
                  }
                in
                  SOME (T.fromVector D.f64 ([d], #params res), ~(#objective res), #iterations res, #converged res)
                end
                handle MathError.Error _ => NONE
                     | TensorError.TensorError _ => NONE
                     | StatsError.Error _ => NONE)
                  | TensorError.TensorError _ => NONE
                  | StatsError.Error _ => NONE)
               | TensorError.TensorError _ => NONE
               | StatsError.Error _ => NONE

        val rng0 = Random.fromSeed (#seed cfg)
        val (u0Vec, rng1) = findFiniteStart (model, d, #init cfg, rng0)
        val u0Tensor = T.fromRealVector ([d], u0Vec)

        fun runStarts (k : int,
                       rng : Random.gen,
                       best : (T.f64 * real * int * bool) option,
                       totalIters : int)
          : (T.f64 * real * int * bool) option * int =
          if k >= #nStarts cfg then (best, totalIters)
          else
            let
              val (uStart, rngNext) =
                if k = 0 then (u0Tensor, rng)
                else
                  let
                    val (z, r') = randnVec (d, rng)
                    val cand = T.fromRealVector ([d], RealVector.tabulate (d, fn i =>
                      RealVector.sub (u0Vec, i) + 0.5 * RealVector.sub (z, i)))
                  in
                    case safeEvalUnconstrained (model, d, cand) of
                      SOME _ => (cand, r')
                    | NONE => (u0Tensor, r')
                  end
              val candOpt = tryStart uStart
            in
              case (candOpt, best) of
                (NONE, _) => runStarts (k + 1, rngNext, best, totalIters)
              | (SOME (uC, lpC, itC, convC), NONE) =>
                  runStarts (k + 1, rngNext, SOME (uC, lpC, itC, convC), totalIters + itC)
              | (SOME (uC, lpC, itC, convC), SOME (uB, lpB, itB, convB)) =>
                  let
                    val better =
                      if not (Real.isFinite lpC) then false
                      else if not (Real.isFinite lpB) then true
                      else if convC andalso not convB andalso lpC >= lpB - 1.0e~6 then true
                      else if not convC andalso convB andalso lpB >= lpC - 1.0e~6 then false
                      else lpC > lpB
                    val nextBest = if better then SOME (uC, lpC, itC, convC) else SOME (uB, lpB, itB, convB)
                  in
                    runStarts (k + 1, rngNext, nextBest, totalIters + itC)
                  end
            end

        val (bestOpt, totalIters) = runStarts (0, rng1, NONE, 0)
        val (modeU, _, _, converged) =
          case bestOpt of
            SOME b => b
          | NONE =>
              StatsError.fail (StatsError.ConvergenceFailure,
                "Bayesian.fitMap: all optimization starts failed")

        val (finalLp, finalGrad) = BayesModel.evalUnconstrained model modeU
        val gNorm = T.item (T.norm {kind = T.NormL2, axes = NONE, keepdims = false} finalGrad)
        val cParams = BayesModel.constrain model modeU
      in
        {
          params = cParams,
          mode = T.contiguous modeU,
          logPosterior = finalLp,
          gradNorm = gNorm,
          iterations = totalIters,
          converged = converged
        }
      end)

  (* ---- Laplace Approximation ---- *)

  val defaultLaplaceConfig : laplace_config = {
    mapConfig = defaultMapConfig,
    nDraws = 1000,
    seed = 0w42
  }

  fun finiteDiffHessian (model : BayesModel.t, d : int, uMode : T.f64) : T.f64 =
    let
      val uv = T.toRealVector uMode
      val hArr = RealArray.array (d * d, 0.0)

      fun evalGradCol (j : int, h : real, tries : int) : RealVector.vector =
        if tries > 5 then
          StatsError.fail (StatsError.NonFiniteInput,
            "Bayesian.laplaceApprox: non-finite gradient during Hessian evaluation")
        else
          let
            val uPlus = T.fromRealVector ([d], RealVector.tabulate (d, fn i =>
              if i = j then RealVector.sub (uv, i) + h else RealVector.sub (uv, i)))
            val uMinus = T.fromRealVector ([d], RealVector.tabulate (d, fn i =>
              if i = j then RealVector.sub (uv, i) - h else RealVector.sub (uv, i)))
          in
            case (safeEvalUnconstrained (model, d, uPlus),
                  safeEvalUnconstrained (model, d, uMinus)) of
              (SOME (_, gp), SOME (_, gm)) =>
                let
                  val gpv = T.toRealVector gp
                  val gmv = T.toRealVector gm
                  val inv2h = 0.5 / h
                in
                  RealVector.tabulate (d, fn i =>
                    (RealVector.sub (gpv, i) - RealVector.sub (gmv, i)) * inv2h)
                end
            | _ => evalGradCol (j, 0.1 * h, tries + 1)
          end

      fun colLoop j =
        if j >= d then ()
        else
          let
            val h0 = 1.0e~5 * Real.max (1.0, Real.abs (RealVector.sub (uv, j)))
            val colV = evalGradCol (j, h0, 0)
            fun fillI i =
              if i >= d then ()
              else (RealArray.update (hArr, i * d + j, RealVector.sub (colV, i)); fillI (i + 1))
          in
            fillI 0;
            colLoop (j + 1)
          end
      val () = colLoop 0
    in
      symmetrize2D (d, T.fromRealVector ([d, d], RealArray.vector hArr))
    end

  fun laplaceApprox (cfg : laplace_config) (model : BayesModel.t) : laplace_result =
    translateBoundary (fn () =>
      let
        val d = BayesModel.unconstrainedDim model
        val () =
          if #nDraws cfg < 1 then
            StatsError.fail (StatsError.InvalidConfig, "Bayesian.laplaceApprox: nDraws must be >= 1")
          else if #nDraws cfg > #maxDraws lim orelse #nDraws cfg > #maxSamples lim then
            StatsError.fail (StatsError.LimitExceeded, "Bayesian.laplaceApprox: nDraws exceeds limits")
          else ()

        val mapRes = fitMap (#mapConfig cfg) model
        val modeU = #mode mapRes
        val hess = finiteDiffHessian (model, d, modeU)
        val negHess = symmetrize2D (d, T.neg hess)
        val cholP = L.cholesky {uplo = L.Lower} negHess
        val logDetHalfP = sumLogDiagChol (d, cholP)
        val covRaw = L.choleskyInv {uplo = L.Lower} cholP
        val cov = symmetrize2D (d, covRaw)
        val cholSigma = L.cholesky {uplo = L.Lower} cov
        val _ = sumLogDiagChol (d, cholSigma)

        val logMlLaplace =
          #logPosterior mapRes + Real.fromInt d * halfLnTwoPi - logDetHalfP

        val modeVec = T.toRealVector modeU
        val cholVec = T.toRealVector cholSigma
        val nDraws = #nDraws cfg
        val rng0 = Random.fromSeed (#seed cfg)

        val drawsArr = Array.array (nDraws, modeVec)
        fun drawLoop (s : int, r : Random.gen) : Random.gen =
          if s >= nDraws then r
          else
            let
              val (z, r') = randnVec (d, r)
              val sample = RealVector.tabulate (d, fn row =>
                let
                  val rowOff = row * d
                  fun dotL (col, acc) =
                    if col > row then acc
                    else dotL (col + 1, acc + RealVector.sub (cholVec, rowOff + col) * RealVector.sub (z, col))
                in
                  RealVector.sub (modeVec, row) + dotL (0, 0.0)
                end)
            in
              Array.update (drawsArr, s, sample);
              drawLoop (s + 1, r')
            end
        val rng1 = drawLoop (0, rng0)
        val drawsVec = Array.vector drawsArr
        val idata = assembleInferenceData (model, nDraws, drawsVec, rng1)
      in
        {
          params = #params mapRes,
          mode = modeU,
          cov = cov,
          hessian = hess,
          logPosterior = #logPosterior mapRes,
          logMarginalLikLaplace = logMlLaplace,
          idata = idata
        }
      end)

  (* ---- Automatic Differentiation Variational Inference (ADVI) ---- *)

  val defaultAdviConfig : advi_config = {
    kind = AdviMeanField,
    init = NONE,
    nDraws = 1000,
    maxIter = 2000,
    mcSamples = 8,
    learningRate = 0.05,
    tol = 1.0e~4,
    seed = 0w42
  }

  fun validateAdviConfig (d : int, cfg : advi_config) : unit =
    let
      val () =
        if d < 1 then
          StatsError.fail (StatsError.InvalidInput, "Bayesian.fitAdvi: model unconstrained dim must be >= 1")
        else if #nDraws cfg < 1 then
          StatsError.fail (StatsError.InvalidConfig, "Bayesian.fitAdvi: nDraws must be >= 1")
        else if #nDraws cfg > #maxDraws lim orelse #nDraws cfg > #maxSamples lim then
          StatsError.fail (StatsError.LimitExceeded, "Bayesian.fitAdvi: nDraws exceeds limits")
        else if #maxIter cfg < 1 then
          StatsError.fail (StatsError.InvalidConfig, "Bayesian.fitAdvi: maxIter must be >= 1")
        else if #maxIter cfg > #maxIter lim then
          StatsError.fail (StatsError.LimitExceeded, "Bayesian.fitAdvi: maxIter exceeds maxIter limit")
        else if #mcSamples cfg < 1 then
          StatsError.fail (StatsError.InvalidConfig, "Bayesian.fitAdvi: mcSamples must be >= 1")
        else if #mcSamples cfg > #maxIter lim then
          StatsError.fail (StatsError.LimitExceeded, "Bayesian.fitAdvi: mcSamples exceeds maxIter limit")
        else ()
      val () = checkPosReal ("Bayesian.fitAdvi.learningRate", #learningRate cfg)
      val () = checkFiniteReal ("Bayesian.fitAdvi.tol", #tol cfg)
      val () =
        if #tol cfg < 0.0 then
          StatsError.fail (StatsError.InvalidConfig, "Bayesian.fitAdvi: tol must be >= 0")
        else ()
      val () =
        case #init cfg of
          NONE => ()
        | SOME u0 =>
            let val (du, _) = checkFinite1D ("Bayesian.fitAdvi.init", u0)
            in
              if du <> d then
                StatsError.fail (StatsError.ShapeMismatch,
                  "Bayesian.fitAdvi: init length mismatches unconstrainedDim")
              else ()
            end
    in
      ()
    end

  fun fitAdvi (cfg : advi_config) (model : BayesModel.t) : advi_result =
    translateBoundary (fn () =>
      let
        val d = BayesModel.unconstrainedDim model
        val () = validateAdviConfig (d, cfg)

        val isFullRank = case #kind cfg of AdviMeanField => false | AdviFullRank => true
        val nLower = if isFullRank then d * (d - 1) div 2 else 0
        val pTotal = 2 * d + nLower

        val rng0 = Random.fromSeed (#seed cfg)
        val (muInitVec, rng1) = findFiniteStart (model, d, #init cfg, rng0)

        (* Parameter layout: [0..d-1] = mu, [d..2d-1] = omega, [2d..pTotal-1] = L_{i,j} (i > j). *)
        val phi = RealArray.array (pTotal, 0.0)
        val () =
          let
            fun setMu i =
              if i >= d then ()
              else (RealArray.update (phi, i, RealVector.sub (muInitVec, i)); setMu (i + 1))
            fun setOmega i =
              if i >= d then ()
              else (RealArray.update (phi, d + i, ~1.0); setOmega (i + 1))
          in
            setMu 0; setOmega 0
          end

        (* Adam state buffers and Polyak averaging buffer *)
        val mAdam = RealArray.array (pTotal, 0.0)
        val vAdam = RealArray.array (pTotal, 0.0)
        val gradAcc = RealArray.array (pTotal, 0.0)
        val phiAvg = RealArray.tabulate (pTotal, fn k => RealArray.sub (phi, k))
        val avgCountRef = ref 0

        val beta1 = 0.9
        val beta2 = 0.999
        val adamEps = 1.0e~8
        val maxIter = #maxIter cfg
        val mcSamples = #mcSamples cfg
        val lr0 = #learningRate cfg
        val tol = #tol cfg
        val fdReal = Real.fromInt d

        fun mapEta (eta : RealVector.vector) : RealVector.vector =
          if not isFullRank then
            RealVector.tabulate (d, fn i =>
              RealArray.sub (phi, i) + Math.exp (RealArray.sub (phi, d + i)) * RealVector.sub (eta, i))
          else
            let
              val out = RealArray.array (d, 0.0)
              fun rowLoop (i, off) =
                if i >= d then ()
                else
                  let
                    fun colLoop (j, curOff, acc) =
                      if j >= i then (curOff, acc)
                      else
                        colLoop (j + 1, curOff + 1,
                                 acc + RealArray.sub (phi, curOff) * RealVector.sub (eta, j))
                    val (nextOff, subSum) = colLoop (0, off, 0.0)
                    val diagTerm = Math.exp (RealArray.sub (phi, d + i)) * RealVector.sub (eta, i)
                  in
                    RealArray.update (out, i, RealArray.sub (phi, i) + subSum + diagTerm);
                    rowLoop (i + 1, nextOff)
                  end
              val () = rowLoop (0, 2 * d)
            in
              RealArray.vector out
            end

        fun sumOmega () : real =
          let
            fun lp (i, acc) =
              if i >= d then acc else lp (i + 1, acc + RealArray.sub (phi, d + i))
          in
            lp (0, 0.0)
          end

        fun logQ (eta : RealVector.vector, sOmega : real) : real =
          let
            fun sqSum (i, acc) =
              if i >= d then acc
              else
                let val ei = RealVector.sub (eta, i)
                in sqSum (i + 1, acc + ei * ei) end
          in
            ~(fdReal) * halfLnTwoPi - sOmega - 0.5 * sqSum (0, 0.0)
          end

        fun zeroGrad () : unit =
          let fun lp i = if i >= pTotal then () else (RealArray.update (gradAcc, i, 0.0); lp (i + 1))
          in lp 0 end

        val windowSize = 40
        val minConvIter = Int.min (maxIter, Int.max (160, maxIter div 5))
        val avgStartIter = minConvIter div 2
        val elboHistRef : real list ref = ref []
        val prevWinAvgRef : real option ref = ref NONE
        val curWinSumRef = ref 0.0
        val curWinCntRef = ref 0

        fun optimLoop (iter : int, rng : Random.gen, b1Pow : real, b2Pow : real)
          : int * bool * Random.gen =
          if iter > maxIter then (maxIter, false, rng)
          else
            let
              val () = zeroGrad ()
              val sOmCurr = sumOmega ()
              val mcArr = Array.array (mcSamples, RealVector.tabulate (d, fn _ => 0.0))
              fun genMc (m, r) =
                if m >= mcSamples then r
                else if m + 1 < mcSamples then
                  let
                    val (eta, r') = randnVec (d, r)
                    val negEta = RealVector.map ~ eta
                  in
                    Array.update (mcArr, m, eta);
                    Array.update (mcArr, m + 1, negEta);
                    genMc (m + 2, r')
                  end
                else
                  let val (eta, r') = randnVec (d, r)
                  in Array.update (mcArr, m, eta); r' end
              val rngNext = genMc (0, rng)

              fun evalMc (m, diffSum, validCnt) =
                if m >= mcSamples then (diffSum, validCnt)
                else
                  let
                    val eta = Array.sub (mcArr, m)
                    val uVec = mapEta eta
                  in
                    case safeEvalUnconstrained (model, d, T.fromRealVector ([d], uVec)) of
                      NONE => evalMc (m + 1, diffSum, validCnt)
                    | SOME (lp, gT) =>
                        let
                          val gv = T.toRealVector gT
                          val lq = logQ (eta, sOmCurr)
                          fun addMu i =
                            if i >= d then ()
                            else (
                              RealArray.update (gradAcc, i, RealArray.sub (gradAcc, i) + RealVector.sub (gv, i));
                              addMu (i + 1)
                            )
                          fun addOmega i =
                            if i >= d then ()
                            else
                              let
                                val gi = RealVector.sub (gv, i)
                                val lii = Math.exp (RealArray.sub (phi, d + i))
                                val ei = RealVector.sub (eta, i)
                              in
                                RealArray.update (gradAcc, d + i,
                                  RealArray.sub (gradAcc, d + i) + gi * lii * ei);
                                addOmega (i + 1)
                              end
                          fun addLower (i, off) =
                            if i >= d then ()
                            else
                              let
                                val gi = RealVector.sub (gv, i)
                                fun colLoop (j, curOff) =
                                  if j >= i then curOff
                                  else (
                                    RealArray.update (gradAcc, curOff,
                                      RealArray.sub (gradAcc, curOff) + gi * RealVector.sub (eta, j));
                                    colLoop (j + 1, curOff + 1)
                                  )
                                val nextOff = colLoop (0, off)
                              in
                                addLower (i + 1, nextOff)
                              end
                        in
                          addMu 0;
                          addOmega 0;
                          if isFullRank then addLower (0, 2 * d) else ();
                          evalMc (m + 1, diffSum + (lp - lq), validCnt + 1)
                        end
                  end
              val (diffSum, validCnt) = evalMc (0, 0.0, 0)
            in
              if validCnt = 0 then
                StatsError.fail (StatsError.NonFiniteInput,
                  "Bayesian.fitAdvi: all Monte Carlo samples produced non-finite model evaluations")
              else
                let
                  val invValid = 1.0 / Real.fromInt validCnt
                  val stepElbo = diffSum * invValid
                  val () = elboHistRef := stepElbo :: !elboHistRef

                  (* Average MC gradients and add exact entropy gradient (+1 for omega_i). *)
                  fun finalizeGrad k =
                    if k >= pTotal then ()
                    else
                      let
                        val baseG = RealArray.sub (gradAcc, k) * invValid
                        val g = if k >= d andalso k < 2 * d then baseG + 1.0 else baseG
                      in
                        RealArray.update (gradAcc, k, g);
                        finalizeGrad (k + 1)
                      end
                  val () = finalizeGrad 0

                  (* Global L2 gradient clipping at 1.0e4 for robustness. *)
                  val gNormSq =
                    let
                      fun lp (k, acc) =
                        if k >= pTotal then acc
                        else
                          let val g = RealArray.sub (gradAcc, k)
                          in lp (k + 1, acc + g * g) end
                    in lp (0, 0.0) end
                  val gNorm = Math.sqrt gNormSq
                  val clipScale = if gNorm > 1.0e4 then 1.0e4 / gNorm else 1.0

                  val b1P = b1Pow * beta1
                  val b2P = b2Pow * beta2
                  val bc1 = 1.0 - b1P
                  val bc2 = 1.0 - b2P
                  val lrT = lr0 / (1.0 + 0.005 * Real.fromInt (iter - 1))

                  fun adamUpdate (k, maxStep) =
                    if k >= pTotal then maxStep
                    else
                      let
                        val g = RealArray.sub (gradAcc, k) * clipScale
                        val mNew = beta1 * RealArray.sub (mAdam, k) + (1.0 - beta1) * g
                        val vNew = beta2 * RealArray.sub (vAdam, k) + (1.0 - beta2) * g * g
                        val mHat = mNew / bc1
                        val vHat = vNew / bc2
                        val step = lrT * mHat / (Math.sqrt vHat + adamEps)
                        val oldVal = RealArray.sub (phi, k)
                        val rawVal = oldVal + step
                        val newVal =
                          if k >= d andalso k < 2 * d then
                            if rawVal < ~15.0 then ~15.0 else if rawVal > 10.0 then 10.0 else rawVal
                          else rawVal
                      in
                        RealArray.update (mAdam, k, mNew);
                        RealArray.update (vAdam, k, vNew);
                        RealArray.update (phi, k, newVal);
                        adamUpdate (k + 1, Real.max (maxStep, Real.abs (newVal - oldVal)))
                      end
                  val maxDelta = adamUpdate (0, 0.0)

                  val () =
                    if iter >= avgStartIter then
                      let
                        val cnt = !avgCountRef + 1
                        val () = avgCountRef := cnt
                        val invC = 1.0 / Real.fromInt cnt
                        fun updAvg k =
                          if k >= pTotal then ()
                          else
                            let
                              val a = RealArray.sub (phiAvg, k)
                              val x = RealArray.sub (phi, k)
                            in
                              RealArray.update (phiAvg, k, a + (x - a) * invC);
                              updAvg (k + 1)
                            end
                      in
                        updAvg 0
                      end
                    else ()

                  val () = curWinSumRef := !curWinSumRef + stepElbo
                  val () = curWinCntRef := !curWinCntRef + 1
                  val convNow =
                    if !curWinCntRef < windowSize then false
                    else
                      let
                        val curAvg = !curWinSumRef / Real.fromInt windowSize
                        val () = curWinSumRef := 0.0
                        val () = curWinCntRef := 0
                      in
                        case !prevWinAvgRef of
                          NONE => (prevWinAvgRef := SOME curAvg; false)
                        | SOME prevAvg =>
                            let
                              val relChange =
                                Real.abs (curAvg - prevAvg) / Real.max (1.0, Real.abs prevAvg)
                              val () = prevWinAvgRef := SOME curAvg
                            in
                              iter >= minConvIter andalso relChange <= tol andalso maxDelta <= 5.0e~3
                            end
                      end
                in
                  if convNow then (iter, true, rngNext)
                  else optimLoop (iter + 1, rngNext, b1P, b2P)
                end
            end

        val (itersRun, converged, rng2) = optimLoop (1, rng1, 1.0, 1.0)
        val () =
          if !avgCountRef >= 10 then
            let
              fun copyAvg k =
                if k >= pTotal then ()
                else (RealArray.update (phi, k, RealArray.sub (phiAvg, k)); copyAvg (k + 1))
            in
              copyAvg 0
            end
          else ()
        val elboHistory = Vector.fromList (List.rev (!elboHistRef))

        val nDraws = #nDraws cfg
        val sDiag = Int.max (nDraws, 200)
        val sOmFinal = sumOmega ()
        val drawsArr = Array.array (nDraws, muInitVec)
        val logRatiosArr = RealArray.array (sDiag, 0.0)

        fun evalDiagSamples (s : int, ratioSum : real, r : Random.gen) : real * Random.gen =
          if s >= sDiag then (ratioSum, r)
          else
            let
              val (eta, r') = randnVec (d, r)
              val uVec = mapEta eta
            in
              case safeEvalUnconstrained (model, d, T.fromRealVector ([d], uVec)) of
                NONE =>
                  StatsError.fail (StatsError.NonFiniteInput,
                    "Bayesian.fitAdvi: non-finite model evaluation during diagnostic sampling")
              | SOME (lpTarget, _) =>
                  let
                    val () = if s < nDraws then Array.update (drawsArr, s, uVec) else ()
                    val lq = logQ (eta, sOmFinal)
                    val ratio = lpTarget - lq
                  in
                    RealArray.update (logRatiosArr, s, ratio);
                    evalDiagSamples (s + 1, ratioSum + ratio, r')
                  end
            end
        val (ratioSum, rng3) = evalDiagSamples (0, 0.0, rng2)

        val finalElbo = ratioSum / Real.fromInt sDiag
        val paretoK = McmcDiag.psisParetoK (T.fromRealVector ([sDiag], RealArray.vector logRatiosArr))
        val paretoKPassed = paretoK <= 0.7

        val idata = assembleInferenceData (model, nDraws, Array.vector drawsArr, rng3)

        val meanT = T.fromRealVector ([d], RealVector.tabulate (d, fn i => RealArray.sub (phi, i)))
        val covT =
          if not isFullRank then
            let
              val arr = RealArray.array (d * d, 0.0)
              fun diagL i =
                if i >= d then ()
                else
                  let val s = Math.exp (RealArray.sub (phi, d + i))
                  in RealArray.update (arr, i * d + i, s * s); diagL (i + 1) end
              val () = diagL 0
            in
              T.fromRealVector ([d, d], RealArray.vector arr)
            end
          else
            let
              val lArr = RealArray.array (d * d, 0.0)
              fun fillL (i, off) =
                if i >= d then ()
                else
                  let
                    fun colLoop (j, curOff) =
                      if j >= i then curOff
                      else (
                        RealArray.update (lArr, i * d + j, RealArray.sub (phi, curOff));
                        colLoop (j + 1, curOff + 1)
                      )
                    val nextOff = colLoop (0, off)
                  in
                    RealArray.update (lArr, i * d + i, Math.exp (RealArray.sub (phi, d + i)));
                    fillL (i + 1, nextOff)
                  end
              val () = fillL (0, 2 * d)
              val lMat = T.fromRealVector ([d, d], RealArray.vector lArr)
            in
              symmetrize2D (d, B.matmul (lMat, T.transpose2d lMat))
            end
      in
        {
          idata = idata,
          mean = meanT,
          cov = covT,
          elbo = finalElbo,
          elboHistory = elboHistory,
          paretoK = paretoK,
          paretoKPassed = paretoKPassed,
          iterations = itersRun,
          converged = converged
        }
      end)
end
