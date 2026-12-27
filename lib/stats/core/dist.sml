(* Continuous and discrete probability distributions: density/PMF, log-density,
   CDF, survival, log-CDF, log-survival, quantiles, moments, and sampling. *)

(* Implements: DIST *)
structure Dist :> DIST =
struct
  datatype t =
      Normal of {mu : real, sigma : real}
    | Uniform of {a : real, b : real}
    | StudentT of {df : real}
    | ChiSquare of {df : real}
    | FisherF of {df1 : real, df2 : real}
    | Exponential of {rate : real}
    | GammaDist of {shape : real, rate : real}
    | BetaDist of {alpha : real, beta : real}
    | LogNormal of {muLog : real, sigmaLog : real}
    | Weibull of {shape : real, scale : real}
    | Cauchy of {loc : real, scale : real}
    | Laplace of {loc : real, scale : real}
    | Logistic of {loc : real, scale : real}
    | Pareto of {scale : real, shape : real}
    | HalfNormal of {sigma : real}
    | HalfCauchy of {scale : real}
    | HalfStudentT of {df : real, scale : real}
    | InverseGamma of {shape : real, scale : real}
    | InverseGaussian of {mu : real, lambda : real}
    | Gumbel of {loc : real, scale : real}

  datatype discrete_t =
      Bernoulli of {p : real}
    | Binomial of {n : int, p : real}
    | Poisson of {lambda : real}
    | Geometric of {p : real}
    | NegativeBinomial of {r : real, p : real}
    | Hypergeometric of {popN : int, succK : int, drawsN : int}
    | DiscreteUniform of {lo : int, hi : int}
    | Categorical of {probs : real vector}

  val nan = 0.0 / 0.0
  val sqrtTwo = Math.sqrt 2.0
  val lnTwo = Math.ln 2.0
  val lnSqrtTwoPi = 0.5 * Math.ln (2.0 * Math.pi)
  val invSqrtTwoPi = 1.0 / Math.sqrt (2.0 * Math.pi)
  val eulerGamma = 0.57721566490153286061

  val ln1p = Special.log1p
  val expm1 = Special.expm1

  fun safeExp logv =
    if Real.isNan logv then nan
    else if logv > 709.78 then Real.posInf
    else if logv < ~745.2 then 0.0
    else Math.exp logv

  fun logAddExp (a : real, b : real) : real =
    if Real.isNan a orelse Real.isNan b then nan
    else if Real.== (a, Real.negInf) then b
    else if Real.== (b, Real.negInf) then a
    else if a >= b then a + Special.log1p (Math.exp (b - a))
    else b + Special.log1p (Math.exp (a - b))

  fun checkPos (name, x) =
    if not (Real.isFinite x) orelse x <= 0.0 then
      StatsError.fail (StatsError.InvalidDistribution, name ^ " must be finite and > 0")
    else ()

  fun checkNonNeg (name, x) =
    if not (Real.isFinite x) orelse x < 0.0 then
      StatsError.fail (StatsError.InvalidDistribution, name ^ " must be finite and >= 0")
    else ()

  fun checkFinite (name, x) =
    if not (Real.isFinite x) then
      StatsError.fail (StatsError.InvalidDistribution, name ^ " must be finite")
    else ()

  fun checkProbClosed (name, p) =
    if not (Real.isFinite p) orelse p < 0.0 orelse p > 1.0 then
      StatsError.fail (StatsError.InvalidDistribution, name ^ " must lie in [0, 1]")
    else ()

  fun checkProbHalfOpen (name, p) =
    if not (Real.isFinite p) orelse p <= 0.0 orelse p > 1.0 then
      StatsError.fail (StatsError.InvalidDistribution, name ^ " must lie in (0, 1]")
    else ()

  fun validate d =
    case d of
      Normal {mu, sigma} => (checkFinite ("Normal.mu", mu); checkPos ("Normal.sigma", sigma))
    | Uniform {a, b} =>
        (checkFinite ("Uniform.a", a); checkFinite ("Uniform.b", b);
         if a >= b then StatsError.fail (StatsError.InvalidDistribution, "Uniform requires a < b") else ())
    | StudentT {df} => checkPos ("StudentT.df", df)
    | ChiSquare {df} => checkPos ("ChiSquare.df", df)
    | FisherF {df1, df2} => (checkPos ("FisherF.df1", df1); checkPos ("FisherF.df2", df2))
    | Exponential {rate} => checkPos ("Exponential.rate", rate)
    | GammaDist {shape, rate} => (checkPos ("GammaDist.shape", shape); checkPos ("GammaDist.rate", rate))
    | BetaDist {alpha, beta} => (checkPos ("BetaDist.alpha", alpha); checkPos ("BetaDist.beta", beta))
    | LogNormal {muLog, sigmaLog} => (checkFinite ("LogNormal.muLog", muLog); checkPos ("LogNormal.sigmaLog", sigmaLog))
    | Weibull {shape, scale} => (checkPos ("Weibull.shape", shape); checkPos ("Weibull.scale", scale))
    | Cauchy {loc, scale} => (checkFinite ("Cauchy.loc", loc); checkPos ("Cauchy.scale", scale))
    | Laplace {loc, scale} => (checkFinite ("Laplace.loc", loc); checkPos ("Laplace.scale", scale))
    | Logistic {loc, scale} => (checkFinite ("Logistic.loc", loc); checkPos ("Logistic.scale", scale))
    | Pareto {scale, shape} => (checkPos ("Pareto.scale", scale); checkPos ("Pareto.shape", shape))
    | HalfNormal {sigma} => checkPos ("HalfNormal.sigma", sigma)
    | HalfCauchy {scale} => checkPos ("HalfCauchy.scale", scale)
    | HalfStudentT {df, scale} => (checkPos ("HalfStudentT.df", df); checkPos ("HalfStudentT.scale", scale))
    | InverseGamma {shape, scale} => (checkPos ("InverseGamma.shape", shape); checkPos ("InverseGamma.scale", scale))
    | InverseGaussian {mu, lambda} => (checkPos ("InverseGaussian.mu", mu); checkPos ("InverseGaussian.lambda", lambda))
    | Gumbel {loc, scale} => (checkFinite ("Gumbel.loc", loc); checkPos ("Gumbel.scale", scale))

  fun validateDiscrete d =
    case d of
      Bernoulli {p} => checkProbClosed ("Bernoulli.p", p)
    | Binomial {n, p} =>
        (if n < 0 then StatsError.fail (StatsError.InvalidDistribution, "Binomial.n must be >= 0") else ();
         checkProbClosed ("Binomial.p", p))
    | Poisson {lambda} => checkNonNeg ("Poisson.lambda", lambda)
    | Geometric {p} => checkProbHalfOpen ("Geometric.p", p)
    | NegativeBinomial {r, p} =>
        (checkPos ("NegativeBinomial.r", r); checkProbHalfOpen ("NegativeBinomial.p", p))
    | Hypergeometric {popN, succK, drawsN} =>
        if popN < 0 then
          StatsError.fail (StatsError.InvalidDistribution, "Hypergeometric.popN must be >= 0")
        else if succK < 0 orelse succK > popN then
          StatsError.fail (StatsError.InvalidDistribution, "Hypergeometric requires 0 <= succK <= popN")
        else if drawsN < 0 orelse drawsN > popN then
          StatsError.fail (StatsError.InvalidDistribution, "Hypergeometric requires 0 <= drawsN <= popN")
        else ()
    | DiscreteUniform {lo, hi} =>
        if lo > hi then StatsError.fail (StatsError.InvalidDistribution, "DiscreteUniform requires lo <= hi") else ()
    | Categorical {probs} =>
        let
          val n = Vector.length probs
          val () =
            if n <= 0 then
              StatsError.fail (StatsError.InvalidDistribution, "Categorical.probs must be non-empty")
            else ()
          fun sumLoop (i, acc) =
            if i >= n then acc
            else
              let val w = Vector.sub (probs, i)
              in
                if not (Real.isFinite w) orelse w < 0.0 then
                  StatsError.fail (StatsError.InvalidDistribution, "Categorical.probs entries must be finite and >= 0")
                else
                  sumLoop (i + 1, acc + w)
              end
          val total = sumLoop (0, 0.0)
        in
          if not (Real.isFinite total) orelse total <= 0.0 then
            StatsError.fail (StatsError.InvalidDistribution, "Categorical.probs must have positive finite sum")
          else ()
        end

  (* ---- Wichura AS 241 + Halley normal quantile ---- *)

  fun qnormAs241 (p : real) : real =
    let
      val q = p - 0.5
    in
      if Real.abs q <= 0.425 then
        let
          val r = 0.180625 - q * q
          val num =
            (((((((2.5090809287301226727e3 * r + 3.3430575583588128105e4) * r
                  + 6.7265770927008700853e4) * r + 4.5921953931549871457e4) * r
                + 1.3731693765509461125e4) * r + 1.9715909503065514427e3) * r
              + 1.3314166789178437745e2) * r + 3.3871328727963666080e0)
          val den =
            (((((((5.2264952788528545610e3 * r + 2.8729085735721942674e4) * r
                  + 3.9307895800092710610e4) * r + 2.1213794301586595867e4) * r
                + 5.3941960214247511077e3) * r + 6.8718700749205790830e2) * r
              + 4.2313330701600911252e1) * r + 1.0)
        in
          q * num / den
        end
      else
        let
          val tail = if q < 0.0 then p else 1.0 - p
          val r0 = Math.sqrt (~(Math.ln tail))
          val res =
            if r0 <= 5.0 then
              let
                val r = r0 - 1.6
                val num =
                  (((((((7.74545014278341407640e~4 * r + 2.27238449892691845833e~2) * r
                        + 2.41780725177450611770e~1) * r + 1.27045825245236838258e0) * r
                      + 3.64784832476320460504e0) * r + 5.76949722146069140550e0) * r
                    + 4.63033784615654529590e0) * r + 1.42343711074968357734e0)
                val den =
                  (((((((1.05075007164441684324e~9 * r + 5.47593808499534494600e~4) * r
                        + 1.51986665636164571966e~2) * r + 1.48103976427480074590e~1) * r
                      + 6.89767334985100004550e~1) * r + 1.67638483018380384940e0) * r
                    + 2.05319162663775882187e0) * r + 1.0)
              in
                num / den
              end
            else
              let
                val r = r0 - 5.0
                val num =
                  (((((((2.01033439929228813265e~7 * r + 2.71155556874348757815e~5) * r
                        + 1.24266094738807843860e~3) * r + 2.65321895265761230930e~2) * r
                      + 2.96560571828504891230e~1) * r + 1.78482653991729133580e0) * r
                    + 5.46378491116411436990e0) * r + 6.65790464350110377720e0)
                val den =
                  (((((((2.04426310338993978564e~15 * r + 1.42151175831644588870e~7) * r
                        + 1.84631831751005468180e~5) * r + 7.86869131145613259100e~4) * r
                      + 1.48753612908506148525e~2) * r + 1.36929880922735805310e~1) * r
                    + 5.99832206555887937690e~1) * r + 1.0)
              in
                num / den
              end
        in
          if q < 0.0 then ~res else res
        end
    end

  fun qnorm p =
    if Real.== (p, 0.0) then Real.negInf
    else if Real.== (p, 1.0) then Real.posInf
    else if Real.== (p, 0.5) then 0.0
    else
      let
        val x0 = qnormAs241 p
        val phi = invSqrtTwoPi * Math.exp (~0.5 * x0 * x0)
      in
        if phi > 1.0e~290 then
          let
            val err =
              if p <= 0.5 then 0.5 * Special.erfc (~x0 / sqrtTwo) - p
              else (1.0 - p) - 0.5 * Special.erfc (x0 / sqrtTwo)
            val u = err / phi
          in
            if Real.isFinite u then x0 - u / (1.0 + 0.5 * x0 * u) else x0
          end
        else x0
      end

  (* ---- Deep-tail log incomplete gamma and log incomplete beta ---- *)

  fun stirlingCorr x =
    let
      val inv = 1.0 / x
      val inv2 = inv * inv
      val p =
        (((((~691.0 / 360360.0) * inv2 + 1.0 / 1188.0) * inv2
           - 1.0 / 1680.0) * inv2 + 1.0 / 1260.0) * inv2
         - 1.0 / 360.0) * inv2 + 1.0 / 12.0
    in
      inv * p
    end

  fun gammaLogPrefix (a, x) =
    if a >= 20.0 then
      let
        val u = (x - a) / a
        val logPart =
          if Real.abs u < 0.25 then a * (ln1p u - u)
          else (a - x) + a * Math.ln (x / a)
      in
        logPart + 0.5 * Math.ln a - lnSqrtTwoPi - stirlingCorr a
      end
    else
      a * Math.ln x - x - Special.lgamma a

  fun gammaSeriesSum (a, x) =
    let
      fun loop (n, ap, term, sum) =
        if n > 4000 then sum
        else
          let
            val ap' = ap + 1.0
            val term' = term * x / ap'
            val sum' = sum + term'
          in
            if Real.abs term' <= 1.0e~16 * Real.abs sum' then sum'
            else loop (n + 1, ap', term', sum')
          end
      val init = 1.0 / a
    in
      loop (1, a, init, init)
    end

  fun gammaCfVal (a, x) =
    let
      val tiny = 1.0e~300
      val b0 = x + 1.0 - a
      val c0 = 1.0 / tiny
      val d0 = 1.0 / (if Real.abs b0 < tiny then tiny else b0)
      fun loop (i, b, c, d, h) =
        if i > 4000 then h
        else
          let
            val fi = Real.fromInt i
            val an = ~(fi * (fi - a))
            val b' = b + 2.0
            val d1 = an * d + b'
            val d2 = if Real.abs d1 < tiny then tiny else d1
            val c1 = b' + an / c
            val c2 = if Real.abs c1 < tiny then tiny else c1
            val d3 = 1.0 / d2
            val del = d3 * c2
            val h' = h * del
          in
            if Real.abs (del - 1.0) <= 3.0e~16 then h'
            else loop (i + 1, b', c2, d3, h')
          end
    in
      loop (1, b0, c0, d0, d0)
    end

  fun logGammaPQ (a, x) =
    if x <= 0.0 then (Real.negInf, 0.0)
    else if not (Real.isFinite x) then (0.0, Real.negInf)
    else if x < a + 1.0 then
      let
        val logP = Real.min (0.0, gammaLogPrefix (a, x) + Math.ln (gammaSeriesSum (a, x)))
        val logQ =
          if logP < ~lnTwo then Special.log1mexp (~logP)
          else
            let val p = Math.exp logP
            in if p >= 1.0 then Real.negInf else Math.ln (1.0 - p) end
      in
        (logP, logQ)
      end
    else
      let
        val logQ = Real.min (0.0, gammaLogPrefix (a, x) + Math.ln (gammaCfVal (a, x)))
        val logP =
          if logQ < ~lnTwo then Special.log1mexp (~logQ)
          else
            let val q = Math.exp logQ
            in if q >= 1.0 then Real.negInf else Math.ln (1.0 - q) end
      in
        (logP, logQ)
      end

  fun betaCfVal (a, b, x) =
    let
      val tiny = 1.0e~300
      val qab = a + b
      val qap = a + 1.0
      val qam = a - 1.0
      val c0 = 1.0
      val d0Raw = 1.0 - qab * x / qap
      val d0 = 1.0 / (if Real.abs d0Raw < tiny then tiny else d0Raw)
      fun loop (m, c, d, h) =
        if m > 4000 then h
        else
          let
            val fm = Real.fromInt m
            val m2 = 2.0 * fm
            val aa1 = fm * (b - fm) * x / ((qam + m2) * (a + m2))
            val d1Raw = 1.0 + aa1 * d
            val d1 = 1.0 / (if Real.abs d1Raw < tiny then tiny else d1Raw)
            val c1Raw = 1.0 + aa1 / c
            val c1 = if Real.abs c1Raw < tiny then tiny else c1Raw
            val h1 = h * d1 * c1
            val aa2 = ~((a + fm) * (qab + fm) * x) / ((a + m2) * (qap + m2))
            val d2Raw = 1.0 + aa2 * d1
            val d2 = 1.0 / (if Real.abs d2Raw < tiny then tiny else d2Raw)
            val c2Raw = 1.0 + aa2 / c1
            val c2 = if Real.abs c2Raw < tiny then tiny else c2Raw
            val del = d2 * c2
            val h2 = h1 * del
          in
            if Real.abs (del - 1.0) <= 1.0e~15 then h2
            else loop (m + 1, c2, d2, h2)
          end
    in
      loop (1, c0, d0, d0)
    end

  fun logBetaIRaw (a, b, x) =
    let
      val logFront = a * Math.ln x + b * ln1p (~x) - Special.lbeta (a, b)
      val cf = betaCfVal (a, b, x)
    in
      Real.min (0.0, logFront + Math.ln (cf / a))
    end

  fun logBetaI (a, b, x) =
    if x <= 0.0 then Real.negInf
    else if x >= 1.0 then 0.0
    else if x <= (a + 1.0) / (a + b + 2.0) then logBetaIRaw (a, b, x)
    else
      let
        val logOther = logBetaIRaw (b, a, 1.0 - x)
      in
        if Real.== (logOther, Real.negInf) then 0.0
        else if logOther >= 0.0 then Real.negInf
        else Special.log1mexp (~logOther)
      end

  (* ---- Continuous logPdf and pdf ---- *)

  fun logPdfGamma (a, rate, x) =
    if x < 0.0 then Real.negInf
    else if Real.== (x, 0.0) then
      if a < 1.0 then Real.posInf
      else if Real.== (a, 1.0) then Math.ln rate
      else Real.negInf
    else if not (Real.isFinite x) then Real.negInf
    else a * Math.ln rate - Special.lgamma a + (a - 1.0) * Math.ln x - rate * x

  fun logPdf (d : t) (x : real) : real =
    let val () = validate d
    in
      if Real.isNan x then nan
      else
        case d of
          Normal {mu, sigma} =>
            if not (Real.isFinite x) then Real.negInf
            else
              let val z = (x - mu) / sigma
              in ~lnSqrtTwoPi - Math.ln sigma - 0.5 * z * z end
        | Uniform {a, b} =>
            if x >= a andalso x <= b then ~(Math.ln (b - a)) else Real.negInf
        | StudentT {df} =>
            if not (Real.isFinite x) then Real.negInf
            else
              Special.lgamma (0.5 * (df + 1.0))
              - Special.lgamma (0.5 * df)
              - 0.5 * Math.ln (df * Math.pi)
              - 0.5 * (df + 1.0) * ln1p ((x * x) / df)
        | ChiSquare {df} => logPdfGamma (0.5 * df, 0.5, x)
        | FisherF {df1, df2} =>
            if x < 0.0 then Real.negInf
            else if Real.== (x, 0.0) then
              if df1 < 2.0 then Real.posInf
              else if Real.== (df1, 2.0) then 0.0
              else Real.negInf
            else if not (Real.isFinite x) then Real.negInf
            else
              let
                val h1 = 0.5 * df1
                val h2 = 0.5 * df2
                val ratio = (df1 / df2) * x
              in
                h1 * Math.ln (df1 / df2)
                + (h1 - 1.0) * Math.ln x
                - (h1 + h2) * ln1p ratio
                - Special.lbeta (h1, h2)
              end
        | Exponential {rate} =>
            if x < 0.0 orelse not (Real.isFinite x) then Real.negInf else Math.ln rate - rate * x
        | GammaDist {shape, rate} => logPdfGamma (shape, rate, x)
        | BetaDist {alpha, beta} =>
            if x < 0.0 orelse x > 1.0 then Real.negInf
            else if Real.== (x, 0.0) then
              if alpha < 1.0 then Real.posInf
              else if Real.== (alpha, 1.0) then ~(Special.lbeta (alpha, beta))
              else Real.negInf
            else if Real.== (x, 1.0) then
              if beta < 1.0 then Real.posInf
              else if Real.== (beta, 1.0) then ~(Special.lbeta (alpha, beta))
              else Real.negInf
            else
              (alpha - 1.0) * Math.ln x + (beta - 1.0) * ln1p (~x) - Special.lbeta (alpha, beta)
        | LogNormal {muLog, sigmaLog} =>
            if x <= 0.0 orelse not (Real.isFinite x) then Real.negInf
            else
              let val lx = Math.ln x
                  val z = (lx - muLog) / sigmaLog
              in ~lnSqrtTwoPi - Math.ln sigmaLog - lx - 0.5 * z * z end
        | Weibull {shape, scale} =>
            if x < 0.0 orelse not (Real.isFinite x) then Real.negInf
            else if Real.== (x, 0.0) then
              if shape < 1.0 then Real.posInf
              else if Real.== (shape, 1.0) then ~(Math.ln scale)
              else Real.negInf
            else
              let val z = x / scale
              in Math.ln shape - Math.ln scale + (shape - 1.0) * Math.ln z - Math.pow (z, shape) end
        | Cauchy {loc, scale} =>
            if not (Real.isFinite x) then Real.negInf
            else
              let val z = (x - loc) / scale
              in ~(Math.ln Math.pi) - Math.ln scale - ln1p (z * z) end
        | Laplace {loc, scale} =>
            if not (Real.isFinite x) then Real.negInf
            else ~(Math.ln (2.0 * scale)) - Real.abs (x - loc) / scale
        | Logistic {loc, scale} =>
            if not (Real.isFinite x) then Real.negInf
            else
              let val az = Real.abs ((x - loc) / scale)
              in ~az - Math.ln scale - 2.0 * Special.log1pexp (~az) end
        | Pareto {scale, shape} =>
            if x < scale orelse not (Real.isFinite x) then Real.negInf
            else Math.ln shape + shape * Math.ln scale - (shape + 1.0) * Math.ln x
        | HalfNormal {sigma} =>
            if x < 0.0 orelse not (Real.isFinite x) then Real.negInf
            else
              let val z = x / sigma
              in lnTwo - lnSqrtTwoPi - Math.ln sigma - 0.5 * z * z end
        | HalfCauchy {scale} =>
            if x < 0.0 orelse not (Real.isFinite x) then Real.negInf
            else
              let val z = x / scale
              in lnTwo - Math.ln Math.pi - Math.ln scale - ln1p (z * z) end
        | HalfStudentT {df, scale} =>
            if x < 0.0 orelse not (Real.isFinite x) then Real.negInf
            else
              let val z = x / scale
              in
                lnTwo - Math.ln scale
                + Special.lgamma (0.5 * (df + 1.0))
                - Special.lgamma (0.5 * df)
                - 0.5 * Math.ln (df * Math.pi)
                - 0.5 * (df + 1.0) * ln1p ((z * z) / df)
              end
        | InverseGamma {shape, scale} =>
            if x <= 0.0 orelse not (Real.isFinite x) then Real.negInf
            else shape * Math.ln scale - Special.lgamma shape - (shape + 1.0) * Math.ln x - scale / x
        | InverseGaussian {mu, lambda} =>
            if x <= 0.0 orelse not (Real.isFinite x) then Real.negInf
            else
              let val diff = x - mu
              in
                0.5 * (Math.ln lambda - Math.ln (2.0 * Math.pi) - 3.0 * Math.ln x)
                - (lambda * diff * diff) / (2.0 * mu * mu * x)
              end
        | Gumbel {loc, scale} =>
            if not (Real.isFinite x) then Real.negInf
            else
              let val z = (x - loc) / scale
              in
                if ~z > 709.78 then Real.negInf
                else ~(Math.ln scale) - z - Math.exp (~z)
              end
    end

  fun pdf (d : t) (x : real) : real =
    let val lp = logPdf d x
    in
      if Real.isNan lp then nan
      else if Real.== (lp, Real.negInf) then 0.0
      else if Real.== (lp, Real.posInf) then Real.posInf
      else safeExp lp
    end

  (* ---- Continuous cdf, sf, logCdf, logSf ---- *)

  fun studentTCdfSf (df, x) =
    if not (Real.isFinite x) then
      if x > 0.0 then (1.0, 0.0) else (0.0, 1.0)
    else if Real.== (x, 0.0) then (0.5, 0.5)
    else
      let
        val u = x / Math.sqrt df
        val u2 = u * u
      in
        if u2 < 1.0 then
          let val p0 = 0.5 * Special.regBetaI (0.5, 0.5 * df, u2 / (1.0 + u2))
          in if x >= 0.0 then (0.5 + p0, 0.5 - p0) else (0.5 - p0, 0.5 + p0) end
        else
          let val ib = 0.5 * Special.regBetaI (0.5 * df, 0.5, 1.0 / (1.0 + u2))
          in if x >= 0.0 then (1.0 - ib, ib) else (ib, 1.0 - ib) end
      end

  fun invGaussLogCdfSf (mu, lambda, x) =
    if x <= 0.0 then (Real.negInf, 0.0)
    else if not (Real.isFinite x) then (0.0, Real.negInf)
    else
      let
        val s = Math.sqrt (lambda / x)
        val t1 = s * (x / mu - 1.0)
        val t2 = ~s * (x / mu + 1.0)
        val eta = 2.0 * lambda / mu
        val a = Special.logNdtr t1
        val b = eta + Special.logNdtr t2
        val lcRaw = Real.min (0.0, logAddExp (a, b))
      in
        if lcRaw < ~lnTwo then
          (lcRaw, Special.log1mexp (~lcRaw))
        else
          let
            val aSf = Special.logNdtr (~t1)
            val ls =
              if aSf > b then aSf + Special.log1mexp (aSf - b)
              else Real.negInf
            val lsClamped = Real.min (0.0, ls)
            val lc =
              if Real.== (lsClamped, Real.negInf) then 0.0
              else Special.log1mexp (~lsClamped)
          in
            (lc, lsClamped)
          end
      end

  fun cdf (d : t) (x : real) : real =
    let val () = validate d
    in
      if Real.isNan x then nan
      else
        case d of
          Normal {mu, sigma} => 0.5 * Special.erfc (~(x - mu) / (sigma * sqrtTwo))
        | Uniform {a, b} =>
            if x <= a then 0.0 else if x >= b then 1.0 else (x - a) / (b - a)
        | StudentT {df} => #1 (studentTCdfSf (df, x))
        | ChiSquare {df} =>
            if x <= 0.0 then 0.0 else Special.regGammaP (0.5 * df, 0.5 * x)
        | FisherF {df1, df2} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then 1.0
            else
              let val r = (df1 / df2) * x
              in Special.regBetaI (0.5 * df1, 0.5 * df2, r / (1.0 + r)) end
        | Exponential {rate} =>
            if x <= 0.0 then 0.0 else ~(expm1 (~rate * x))
        | GammaDist {shape, rate} =>
            if x <= 0.0 then 0.0 else Special.regGammaP (shape, rate * x)
        | BetaDist {alpha, beta} =>
            if x <= 0.0 then 0.0 else if x >= 1.0 then 1.0 else Special.regBetaI (alpha, beta, x)
        | LogNormal {muLog, sigmaLog} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then 1.0
            else 0.5 * Special.erfc (~(Math.ln x - muLog) / (sigmaLog * sqrtTwo))
        | Weibull {shape, scale} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then 1.0
            else ~(expm1 (~(Math.pow (x / scale, shape))))
        | Cauchy {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 1.0 else 0.0)
            else
              let val u = (x - loc) / scale
              in
                if u <= ~1.0 then Math.atan (~1.0 / u) / Math.pi
                else if u >= 1.0 then 1.0 - Math.atan (1.0 / u) / Math.pi
                else 0.5 + Math.atan u / Math.pi
              end
        | Laplace {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 1.0 else 0.0)
            else
              let val z = (x - loc) / scale
              in if z <= 0.0 then 0.5 * safeExp z else 1.0 - 0.5 * safeExp (~z) end
        | Logistic {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 1.0 else 0.0)
            else Special.expit ((x - loc) / scale)
        | Pareto {scale, shape} =>
            if x <= scale then 0.0
            else if not (Real.isFinite x) then 1.0
            else ~(expm1 (~shape * ln1p ((x - scale) / scale)))
        | HalfNormal {sigma} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then 1.0
            else Special.erf (x / (sigma * sqrtTwo))
        | HalfCauchy {scale} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then 1.0
            else
              let val u = x / scale
              in
                if u <= 1.0 then 2.0 * Math.atan u / Math.pi
                else 1.0 - 2.0 * Math.atan (1.0 / u) / Math.pi
              end
        | HalfStudentT {df, scale} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then 1.0
            else
              let
                val z = x / scale
                val u2 = (z * z) / df
              in
                if u2 < 1.0 then Special.regBetaI (0.5, 0.5 * df, u2 / (1.0 + u2))
                else 1.0 - Special.regBetaI (0.5 * df, 0.5, 1.0 / (1.0 + u2))
              end
        | InverseGamma {shape, scale} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then 1.0
            else Special.regGammaQ (shape, scale / x)
        | InverseGaussian {mu, lambda} =>
            let val (lc, ls) = invGaussLogCdfSf (mu, lambda, x)
            in if lc < ~lnTwo then safeExp lc else 1.0 - safeExp ls end
        | Gumbel {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 1.0 else 0.0)
            else
              let val z = (x - loc) / scale
              in if ~z > 709.78 then 0.0 else Math.exp (~(Math.exp (~z))) end
    end

  fun sf (d : t) (x : real) : real =
    let val () = validate d
    in
      if Real.isNan x then nan
      else
        case d of
          Normal {mu, sigma} => 0.5 * Special.erfc ((x - mu) / (sigma * sqrtTwo))
        | Uniform {a, b} =>
            if x <= a then 1.0 else if x >= b then 0.0 else (b - x) / (b - a)
        | StudentT {df} => #2 (studentTCdfSf (df, x))
        | ChiSquare {df} =>
            if x <= 0.0 then 1.0 else Special.regGammaQ (0.5 * df, 0.5 * x)
        | FisherF {df1, df2} =>
            if x <= 0.0 then 1.0
            else if not (Real.isFinite x) then 0.0
            else
              let val r = (df1 / df2) * x
              in Special.regBetaI (0.5 * df2, 0.5 * df1, 1.0 / (1.0 + r)) end
        | Exponential {rate} =>
            if x <= 0.0 then 1.0 else safeExp (~rate * x)
        | GammaDist {shape, rate} =>
            if x <= 0.0 then 1.0 else Special.regGammaQ (shape, rate * x)
        | BetaDist {alpha, beta} =>
            if x <= 0.0 then 1.0 else if x >= 1.0 then 0.0 else Special.regBetaI (beta, alpha, 1.0 - x)
        | LogNormal {muLog, sigmaLog} =>
            if x <= 0.0 then 1.0
            else if not (Real.isFinite x) then 0.0
            else 0.5 * Special.erfc ((Math.ln x - muLog) / (sigmaLog * sqrtTwo))
        | Weibull {shape, scale} =>
            if x <= 0.0 then 1.0
            else if not (Real.isFinite x) then 0.0
            else safeExp (~(Math.pow (x / scale, shape)))
        | Cauchy {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 0.0 else 1.0)
            else
              let val u = (x - loc) / scale
              in
                if u >= 1.0 then Math.atan (1.0 / u) / Math.pi
                else if u <= ~1.0 then 1.0 - Math.atan (~1.0 / u) / Math.pi
                else 0.5 - Math.atan u / Math.pi
              end
        | Laplace {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 0.0 else 1.0)
            else
              let val z = (x - loc) / scale
              in if z >= 0.0 then 0.5 * safeExp (~z) else 1.0 - 0.5 * safeExp z end
        | Logistic {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 0.0 else 1.0)
            else Special.expit (~((x - loc) / scale))
        | Pareto {scale, shape} =>
            if x <= scale then 1.0
            else if not (Real.isFinite x) then 0.0
            else safeExp (~shape * Math.ln (x / scale))
        | HalfNormal {sigma} =>
            if x <= 0.0 then 1.0
            else if not (Real.isFinite x) then 0.0
            else Special.erfc (x / (sigma * sqrtTwo))
        | HalfCauchy {scale} =>
            if x <= 0.0 then 1.0
            else if not (Real.isFinite x) then 0.0
            else
              let val u = x / scale
              in
                if u <= 1.0 then 1.0 - 2.0 * Math.atan u / Math.pi
                else 2.0 * Math.atan (1.0 / u) / Math.pi
              end
        | HalfStudentT {df, scale} =>
            if x <= 0.0 then 1.0
            else if not (Real.isFinite x) then 0.0
            else
              let
                val z = x / scale
                val u2 = (z * z) / df
              in
                if u2 < 1.0 then 1.0 - Special.regBetaI (0.5, 0.5 * df, u2 / (1.0 + u2))
                else Special.regBetaI (0.5 * df, 0.5, 1.0 / (1.0 + u2))
              end
        | InverseGamma {shape, scale} =>
            if x <= 0.0 then 1.0
            else if not (Real.isFinite x) then 0.0
            else Special.regGammaP (shape, scale / x)
        | InverseGaussian {mu, lambda} =>
            let val (lc, ls) = invGaussLogCdfSf (mu, lambda, x)
            in if lc < ~lnTwo then 1.0 - safeExp lc else safeExp ls end
        | Gumbel {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 0.0 else 1.0)
            else
              let val z = (x - loc) / scale
              in if ~z > 709.78 then 1.0 else ~(expm1 (~(Math.exp (~z)))) end
    end

  fun logCdf (d : t) (x : real) : real =
    let val () = validate d
    in
      if Real.isNan x then nan
      else
        case d of
          Normal {mu, sigma} => Special.logNdtr ((x - mu) / sigma)
        | Uniform {a, b} =>
            if x <= a then Real.negInf
            else if x >= b then 0.0
            else Math.ln ((x - a) / (b - a))
        | StudentT {df} =>
            if not (Real.isFinite x) then (if x > 0.0 then 0.0 else Real.negInf)
            else if Real.== (x, 0.0) then ~lnTwo
            else if x < 0.0 then
              let
                val u = ~x / Math.sqrt df
                val u2 = u * u
              in
                if u2 >= 1.0 then
                  logBetaI (0.5 * df, 0.5, 1.0 / (1.0 + u2)) - lnTwo
                else
                  Math.ln (0.5 - 0.5 * Special.regBetaI (0.5, 0.5 * df, u2 / (1.0 + u2)))
              end
            else
              let
                val ls = logCdf (StudentT {df = df}) (~x)
              in
                Special.log1mexp (~ls)
              end
        | ChiSquare {df} => #1 (logGammaPQ (0.5 * df, 0.5 * x))
        | FisherF {df1, df2} =>
            if x <= 0.0 then Real.negInf
            else if not (Real.isFinite x) then 0.0
            else
              let val r = (df1 / df2) * x
              in logBetaI (0.5 * df1, 0.5 * df2, r / (1.0 + r)) end
        | Exponential {rate} =>
            if x <= 0.0 then Real.negInf
            else if not (Real.isFinite x) then 0.0
            else Special.log1mexp (rate * x)
        | GammaDist {shape, rate} => #1 (logGammaPQ (shape, rate * x))
        | BetaDist {alpha, beta} => logBetaI (alpha, beta, x)
        | LogNormal {muLog, sigmaLog} =>
            if x <= 0.0 then Real.negInf
            else if not (Real.isFinite x) then 0.0
            else Special.logNdtr ((Math.ln x - muLog) / sigmaLog)
        | Weibull {shape, scale} =>
            if x <= 0.0 then Real.negInf
            else if not (Real.isFinite x) then 0.0
            else
              let val u = Math.pow (x / scale, shape)
              in if Real.isFinite u then Special.log1mexp u else 0.0 end
        | Cauchy {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 0.0 else Real.negInf)
            else
              let val u = (x - loc) / scale
              in
                if u <= ~1.0 then Math.ln (Math.atan (~1.0 / u) / Math.pi)
                else if u >= 1.0 then ln1p (~(Math.atan (1.0 / u) / Math.pi))
                else Math.ln (0.5 + Math.atan u / Math.pi)
              end
        | Laplace {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 0.0 else Real.negInf)
            else
              let val z = (x - loc) / scale
              in
                if z <= 0.0 then z - lnTwo
                else Special.log1mexp (z + lnTwo)
              end
        | Logistic {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 0.0 else Real.negInf)
            else ~(Special.log1pexp (~((x - loc) / scale)))
        | Pareto {scale, shape} =>
            if x <= scale then Real.negInf
            else if not (Real.isFinite x) then 0.0
            else Special.log1mexp (shape * ln1p ((x - scale) / scale))
        | HalfNormal {sigma} =>
            if x <= 0.0 then Real.negInf
            else if not (Real.isFinite x) then 0.0
            else
              let val z = x / sigma
              in
                if z <= 1.0 then Math.ln (Special.erf (z / sqrtTwo))
                else Special.log1mexp (~(lnTwo + Special.logNdtr (~z)))
              end
        | HalfCauchy {scale} =>
            if x <= 0.0 then Real.negInf
            else if not (Real.isFinite x) then 0.0
            else
              let val u = x / scale
              in
                if u <= 1.0 then Math.ln (2.0 * Math.atan u / Math.pi)
                else ln1p (~(2.0 * Math.atan (1.0 / u) / Math.pi))
              end
        | HalfStudentT {df, scale} =>
            if x <= 0.0 then Real.negInf
            else if not (Real.isFinite x) then 0.0
            else
              let
                val z = x / scale
                val u2 = (z * z) / df
              in
                logBetaI (0.5, 0.5 * df, u2 / (1.0 + u2))
              end
        | InverseGamma {shape, scale} =>
            if x <= 0.0 then Real.negInf
            else if not (Real.isFinite x) then 0.0
            else #2 (logGammaPQ (shape, scale / x))
        | InverseGaussian {mu, lambda} => #1 (invGaussLogCdfSf (mu, lambda, x))
        | Gumbel {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then 0.0 else Real.negInf)
            else
              let val z = (x - loc) / scale
              in if ~z > 709.78 then Real.negInf else ~(Math.exp (~z)) end
    end

  fun logSf (d : t) (x : real) : real =
    let val () = validate d
    in
      if Real.isNan x then nan
      else
        case d of
          Normal {mu, sigma} => Special.logNdtr (~((x - mu) / sigma))
        | Uniform {a, b} =>
            if x <= a then 0.0
            else if x >= b then Real.negInf
            else Math.ln ((b - x) / (b - a))
        | StudentT {df} => logCdf (StudentT {df = df}) (~x)
        | ChiSquare {df} => #2 (logGammaPQ (0.5 * df, 0.5 * x))
        | FisherF {df1, df2} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then Real.negInf
            else
              let val r = (df1 / df2) * x
              in logBetaI (0.5 * df2, 0.5 * df1, 1.0 / (1.0 + r)) end
        | Exponential {rate} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then Real.negInf
            else ~rate * x
        | GammaDist {shape, rate} => #2 (logGammaPQ (shape, rate * x))
        | BetaDist {alpha, beta} => logBetaI (beta, alpha, 1.0 - x)
        | LogNormal {muLog, sigmaLog} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then Real.negInf
            else Special.logNdtr (~((Math.ln x - muLog) / sigmaLog))
        | Weibull {shape, scale} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then Real.negInf
            else ~(Math.pow (x / scale, shape))
        | Cauchy {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then Real.negInf else 0.0)
            else
              let val u = (x - loc) / scale
              in
                if u >= 1.0 then Math.ln (Math.atan (1.0 / u) / Math.pi)
                else if u <= ~1.0 then ln1p (~(Math.atan (~1.0 / u) / Math.pi))
                else Math.ln (0.5 - Math.atan u / Math.pi)
              end
        | Laplace {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then Real.negInf else 0.0)
            else
              let val z = (x - loc) / scale
              in
                if z >= 0.0 then ~z - lnTwo
                else Special.log1mexp (~z + lnTwo)
              end
        | Logistic {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then Real.negInf else 0.0)
            else ~(Special.log1pexp ((x - loc) / scale))
        | Pareto {scale, shape} =>
            if x <= scale then 0.0
            else if not (Real.isFinite x) then Real.negInf
            else ~shape * Math.ln (x / scale)
        | HalfNormal {sigma} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then Real.negInf
            else lnTwo + Special.logNdtr (~(x / sigma))
        | HalfCauchy {scale} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then Real.negInf
            else
              let val u = x / scale
              in
                if u <= 1.0 then ln1p (~(2.0 * Math.atan u / Math.pi))
                else Math.ln (2.0 * Math.atan (1.0 / u) / Math.pi)
              end
        | HalfStudentT {df, scale} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then Real.negInf
            else
              let
                val z = x / scale
                val u2 = (z * z) / df
              in
                logBetaI (0.5 * df, 0.5, 1.0 / (1.0 + u2))
              end
        | InverseGamma {shape, scale} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then Real.negInf
            else #1 (logGammaPQ (shape, scale / x))
        | InverseGaussian {mu, lambda} => #2 (invGaussLogCdfSf (mu, lambda, x))
        | Gumbel {loc, scale} =>
            if not (Real.isFinite x) then (if x > 0.0 then Real.negInf else 0.0)
            else
              let val z = (x - loc) / scale
              in
                if ~z > 709.78 then 0.0
                else Special.log1mexp (Math.exp (~z))
              end
    end

  (* ---- Safeguarded Halley-Newton continuous quantiles ---- *)

  fun gammaQuantileUnit (a : real, p : real) : real =
    if Real.== (p, 0.0) then 0.0
    else if Real.== (p, 1.0) then Real.posInf
    else if Real.== (a, 1.0) then ~(ln1p (~p))
    else
      let
        val useUpper = p > 0.5
        val qTarget = if useUpper then 1.0 - p else p
        val lgA = Special.lgamma a
        val x0 =
          if (not useUpper) andalso (a < 0.5 orelse p < 1.0e~6) then
            let val est = Math.exp ((Math.ln p + Special.lgamma (a + 1.0)) / a)
            in if Real.isFinite est andalso est > 0.0 then est else 1.0e~6 end
          else
            let
              val t = 1.0 / (9.0 * a)
              val w = 1.0 - t + qnorm p * Math.sqrt t
            in
              if w > 0.1 then a * w * w * w
              else
                let val est = Math.exp ((Math.ln (Real.max (p, 1.0e~300)) + Special.lgamma (a + 1.0)) / a)
                in if Real.isFinite est andalso est > 0.0 then est else Real.max (1.0e~6, 0.05 * a) end
            end

        fun iter (k, x, lo, hi) =
          if k >= 80 then x
          else
            let
              val f =
                if useUpper then qTarget - Special.regGammaQ (a, x)
                else Special.regGammaP (a, x) - qTarget
              val (lo', hi') = if f < 0.0 then (x, hi) else (lo, x)
            in
              if Real.abs f <= 1.0e~15 * qTarget
                 orelse (Real.isFinite hi' andalso hi' - lo' <= 1.0e~15 * Real.max (1.0, x)) then
                x
              else
                let
                  val lp = (a - 1.0) * Math.ln x - x - lgA
                  val d = if lp > ~700.0 andalso lp < 700.0 then Math.exp lp else 0.0
                  val xTry =
                    if d > 1.0e~300 then
                      let
                        val u = f / d
                        val hTerm = 0.5 * u * ((a - 1.0) / x - 1.0)
                        val den = 1.0 - hTerm
                        val step = if Real.abs den > 0.25 then u / den else u
                      in
                        x - step
                      end
                    else nan
                  val inBounds =
                    Real.isFinite xTry andalso xTry > lo'
                    andalso (not (Real.isFinite hi') orelse xTry < hi')
                  val xNext =
                    if inBounds then xTry
                    else if Real.isFinite hi' then
                      if lo' > 0.0 andalso hi' > 10.0 * lo' then Math.sqrt (lo' * hi')
                      else 0.5 * (lo' + hi')
                    else
                      x * 2.0 + 1.0
                in
                  if Real.abs (xNext - x) <= 1.0e~15 * Real.max (1.0, x) then xNext
                  else iter (k + 1, xNext, lo', hi')
                end
            end
      in
        iter (0, x0, 0.0, Real.posInf)
      end

  fun betaQuantileLeft (a : real, b : real, p : real) : real =
    if Real.== (p, 0.0) then 0.0
    else if Real.== (p, 1.0) then 1.0
    else if Real.== (a, 1.0) andalso Real.== (b, 1.0) then p
    else if Real.== (b, 1.0) then Math.pow (p, 1.0 / a)
    else if Real.== (a, 1.0) then ~(expm1 (ln1p (~p) / b))
    else
      let
        val lb = Special.lbeta (a, b)
        val x0Raw =
          if a > 1.0 andalso b > 1.0 then
            let
              val z = ~(qnorm p)
              val yp = (z * z - 3.0) / 6.0
              val h = 2.0 / (1.0 / (2.0 * a - 1.0) + 1.0 / (2.0 * b - 1.0))
              val w =
                z * Math.sqrt (h + yp) / h
                - (1.0 / (2.0 * b - 1.0) - 1.0 / (2.0 * a - 1.0)) * (yp + 5.0 / 6.0 - 2.0 / (3.0 * h))
              val ex = Math.exp (2.0 * w)
            in
              a / (a + b * ex)
            end
          else
            let val est = Math.exp ((Math.ln p + Math.ln a + lb) / a)
            in
              if Real.isFinite est andalso est > 0.0 andalso est < 1.0 then est
              else a / (a + b)
            end
        val x0 =
          if not (Real.isFinite x0Raw) orelse x0Raw <= 0.0 orelse x0Raw >= 1.0 then
            a / (a + b)
          else x0Raw

        fun iter (k, x, lo, hi) =
          if k >= 80 then x
          else
            let
              val f = Special.regBetaI (a, b, x) - p
              val (lo', hi') = if f < 0.0 then (x, hi) else (lo, x)
            in
              if Real.abs f <= 1.0e~15 * p orelse hi' - lo' <= 1.0e~15 * Real.max (x, 1.0e~300) then
                x
              else
                let
                  val lp = (a - 1.0) * Math.ln x + (b - 1.0) * ln1p (~x) - lb
                  val d = if lp > ~700.0 andalso lp < 700.0 then Math.exp lp else 0.0
                  val xTry =
                    if d > 1.0e~300 then
                      let
                        val u = f / d
                        val hTerm = 0.5 * u * ((a - 1.0) / x - (b - 1.0) / (1.0 - x))
                        val den = 1.0 - hTerm
                        val step = if Real.abs den > 0.25 then u / den else u
                      in
                        x - step
                      end
                    else nan
                  val xNext =
                    if Real.isFinite xTry andalso xTry > lo' andalso xTry < hi' then xTry
                    else if lo' > 0.0 andalso hi' > 10.0 * lo' then Math.sqrt (lo' * hi')
                    else 0.5 * (lo' + hi')
                in
                  if Real.abs (xNext - x) <= 1.0e~15 * Real.max (x, 1.0e~300) then xNext
                  else iter (k + 1, xNext, lo', hi')
                end
            end
      in
        iter (0, x0, 0.0, 1.0)
      end

  fun betaQuantile (a, b, p) =
    if p <= 0.5 then betaQuantileLeft (a, b, p)
    else 1.0 - betaQuantileLeft (b, a, 1.0 - p)

  fun studentTQuantileUpper (df : real, q : real) : real =
    if Real.== (q, 0.5) then 0.0
    else if Real.== (q, 0.0) then Real.posInf
    else if Real.== (df, 1.0) then
      1.0 / Math.tan (Math.pi * q)
    else if Real.== (df, 2.0) then
      (1.0 - 2.0 * q) / Math.sqrt (2.0 * q * (1.0 - q))
    else
      let
        val x0 =
          if df >= 1.5 andalso (q >= 1.0e~5 orelse df >= 5.0) then
            let
              val z = ~(qnorm q)
              val z2 = z * z
              val g1 = z * (z2 + 1.0) / (4.0 * df)
              val g2 = z * ((5.0 * z2 + 16.0) * z2 + 3.0) / (96.0 * df * df)
            in
              Real.max (1.0e~8, z + g1 + g2)
            end
          else
            let val est = Math.sqrt df * Math.exp (~((Math.ln (q * df) + Special.lbeta (0.5 * df, 0.5)) / df))
            in if Real.isFinite est andalso est > 0.0 then est else 1.0 end
        val d = StudentT {df = df}

        fun iter (k, x, lo, hi) =
          if k >= 80 then x
          else
            let
              val f = sf d x - q
              val (lo', hi') = if f > 0.0 then (x, hi) else (lo, x)
            in
              if Real.abs f <= 1.0e~15 * q
                 orelse (Real.isFinite hi' andalso hi' - lo' <= 1.0e~15 * Real.max (1.0, x)) then
                x
              else
                let
                  val pVal = pdf d x
                  val xTry =
                    if pVal > 1.0e~300 then
                      let
                        val u = ~(f / pVal)
                        val hTerm = 0.5 * u * (~(df + 1.0) * x / (df + x * x))
                        val den = 1.0 - hTerm
                        val step = if Real.abs den > 0.25 then u / den else u
                      in
                        x - step
                      end
                    else nan
                  val inBounds =
                    Real.isFinite xTry andalso xTry > lo'
                    andalso (not (Real.isFinite hi') orelse xTry < hi')
                  val xNext =
                    if inBounds then xTry
                    else if Real.isFinite hi' then
                      if lo' > 0.0 andalso hi' > 10.0 * lo' then Math.sqrt (lo' * hi')
                      else 0.5 * (lo' + hi')
                    else
                      x * 2.0 + 1.0
                in
                  if Real.abs (xNext - x) <= 1.0e~15 * Real.max (1.0, x) then xNext
                  else iter (k + 1, xNext, lo', hi')
                end
            end
      in
        iter (0, x0, 0.0, Real.posInf)
      end

  fun invGaussQuantile (mu : real, lambda : real, p : real) : real =
    if Real.== (p, 0.0) then 0.0
    else if Real.== (p, 1.0) then Real.posInf
    else
      let
        val sig2 = ln1p (mu / lambda)
        val mu0 = Math.ln mu - 0.5 * sig2
        val x0Raw = Math.exp (mu0 + Math.sqrt sig2 * qnorm p)
        val x0 = if Real.isFinite x0Raw andalso x0Raw > 0.0 then x0Raw else mu
        val d = InverseGaussian {mu = mu, lambda = lambda}
        val useUpper = p > 0.5
        val logTarget = if useUpper then Math.ln (1.0 - p) else Math.ln p

        fun iter (k, x, lo, hi) =
          if k >= 100 then x
          else
            let
              val (lc, ls) = invGaussLogCdfSf (mu, lambda, x)
              (* errLog > 0 when x is too large (if lower) or too small (if upper) *)
              val (errLog, lo', hi') =
                if useUpper then
                  let val e = ls - logTarget
                  in (e, if e > 0.0 then x else lo, if e <= 0.0 then x else hi) end
                else
                  let val e = lc - logTarget
                  in (e, if e < 0.0 then x else lo, if e >= 0.0 then x else hi) end
            in
              if Real.abs errLog <= 1.0e~14
                 orelse (Real.isFinite hi' andalso hi' - lo' <= 1.0e~14 * Real.max (x, 1.0e~300)) then
                x
              else
                let
                  val lp = logPdf d x
                  val xTry =
                    if Real.isFinite lp then
                      let
                        val curLog = if useUpper then ls else lc
                        (* d/dx logF = pdf / F, d/dx logS = -pdf / S *)
                        val dLogDx = Math.exp (lp - curLog)
                        val step = if useUpper then ~(errLog / dLogDx) else errLog / dLogDx
                      in
                        x - step
                      end
                    else nan
                  val inBounds =
                    Real.isFinite xTry andalso xTry > lo'
                    andalso (not (Real.isFinite hi') orelse xTry < hi')
                  val xNext =
                    if inBounds then xTry
                    else if Real.isFinite hi' then
                      if lo' > 0.0 andalso hi' > 10.0 * lo' then Math.sqrt (lo' * hi')
                      else 0.5 * (lo' + hi')
                    else
                      x * 2.0
                in
                  if Real.abs (xNext - x) <= 1.0e~15 * Real.max (x, 1.0e~300) then xNext
                  else iter (k + 1, xNext, lo', hi')
                end
            end
      in
        iter (0, x0, 0.0, Real.posInf)
      end

  fun quantile (d : t) (p : real) : real =
    let
      val () = validate d
      val () =
        if not (Real.isFinite p) then
          StatsError.fail (StatsError.NonFiniteInput, "quantile: probability must be finite")
        else if p < 0.0 orelse p > 1.0 then
          StatsError.fail (StatsError.InvalidInput, "quantile: probability must lie in [0, 1]")
        else ()
    in
      case d of
        Normal {mu, sigma} =>
          if Real.== (p, 0.0) then Real.negInf
          else if Real.== (p, 1.0) then Real.posInf
          else mu + sigma * qnorm p
      | Uniform {a, b} => a + p * (b - a)
      | StudentT {df} =>
          if Real.== (p, 0.0) then Real.negInf
          else if Real.== (p, 1.0) then Real.posInf
          else if Real.== (p, 0.5) then 0.0
          else if p < 0.5 then ~(studentTQuantileUpper (df, p))
          else studentTQuantileUpper (df, 1.0 - p)
      | ChiSquare {df} => 2.0 * gammaQuantileUnit (0.5 * df, p)
      | FisherF {df1, df2} =>
          if Real.== (p, 0.0) then 0.0
          else if Real.== (p, 1.0) then Real.posInf
          else
            let val y = betaQuantile (0.5 * df1, 0.5 * df2, p)
            in (df2 * y) / (df1 * (1.0 - y)) end
      | Exponential {rate} =>
          if Real.== (p, 0.0) then 0.0
          else if Real.== (p, 1.0) then Real.posInf
          else ~(ln1p (~p)) / rate
      | GammaDist {shape, rate} =>
          gammaQuantileUnit (shape, p) / rate
      | BetaDist {alpha, beta} => betaQuantile (alpha, beta, p)
      | LogNormal {muLog, sigmaLog} =>
          if Real.== (p, 0.0) then 0.0
          else if Real.== (p, 1.0) then Real.posInf
          else Math.exp (muLog + sigmaLog * qnorm p)
      | Weibull {shape, scale} =>
          if Real.== (p, 0.0) then 0.0
          else if Real.== (p, 1.0) then Real.posInf
          else scale * Math.pow (~(ln1p (~p)), 1.0 / shape)
      | Cauchy {loc, scale} =>
          if Real.== (p, 0.0) then Real.negInf
          else if Real.== (p, 1.0) then Real.posInf
          else if Real.== (p, 0.5) then loc
          else if p <= 0.25 then loc - scale / Math.tan (Math.pi * p)
          else if p >= 0.75 then loc + scale / Math.tan (Math.pi * (1.0 - p))
          else loc + scale * Math.tan (Math.pi * (p - 0.5))
      | Laplace {loc, scale} =>
          if Real.== (p, 0.0) then Real.negInf
          else if Real.== (p, 1.0) then Real.posInf
          else if p <= 0.5 then loc + scale * Math.ln (2.0 * p)
          else loc - scale * Math.ln (2.0 * (1.0 - p))
      | Logistic {loc, scale} =>
          if Real.== (p, 0.0) then Real.negInf
          else if Real.== (p, 1.0) then Real.posInf
          else loc + scale * Special.logit p
      | Pareto {scale, shape} =>
          if Real.== (p, 0.0) then scale
          else if Real.== (p, 1.0) then Real.posInf
          else scale * Math.exp (~(ln1p (~p)) / shape)
      | HalfNormal {sigma} =>
          if Real.== (p, 0.0) then 0.0
          else if Real.== (p, 1.0) then Real.posInf
          else if p < 0.5 then sigma * sqrtTwo * Special.erfinv p
          else sigma * qnorm (0.5 * (1.0 + p))
      | HalfCauchy {scale} =>
          if Real.== (p, 0.0) then 0.0
          else if Real.== (p, 1.0) then Real.posInf
          else if p >= 0.5 then scale / Math.tan (0.5 * Math.pi * (1.0 - p))
          else scale * Math.tan (0.5 * Math.pi * p)
      | HalfStudentT {df, scale} =>
          if Real.== (p, 0.0) then 0.0
          else if Real.== (p, 1.0) then Real.posInf
          else if p <= 0.5 then
            let val y = betaQuantile (0.5, 0.5 * df, p)
            in scale * Math.sqrt (df * y / (1.0 - y)) end
          else
            scale * studentTQuantileUpper (df, 0.5 * (1.0 - p))
      | InverseGamma {shape, scale} =>
          if Real.== (p, 0.0) then 0.0
          else if Real.== (p, 1.0) then Real.posInf
          else scale / gammaQuantileUnit (shape, 1.0 - p)
      | InverseGaussian {mu, lambda} => invGaussQuantile (mu, lambda, p)
      | Gumbel {loc, scale} =>
          if Real.== (p, 0.0) then Real.negInf
          else if Real.== (p, 1.0) then Real.posInf
          else
            let val negLp = if p > 0.75 then ~(ln1p (p - 1.0)) else ~(Math.ln p)
            in loc - scale * Math.ln negLp end
    end

  (* ---- Continuous mean and variance ---- *)

  fun mean (d : t) : real option =
    let val () = validate d
    in
      case d of
        Normal {mu, ...} => SOME mu
      | Uniform {a, b} => SOME (0.5 * (a + b))
      | StudentT {df} => if df > 1.0 then SOME 0.0 else NONE
      | ChiSquare {df} => SOME df
      | FisherF {df2, ...} => if df2 > 2.0 then SOME (df2 / (df2 - 2.0)) else NONE
      | Exponential {rate} => SOME (1.0 / rate)
      | GammaDist {shape, rate} => SOME (shape / rate)
      | BetaDist {alpha, beta} => SOME (alpha / (alpha + beta))
      | LogNormal {muLog, sigmaLog} => SOME (Math.exp (muLog + 0.5 * sigmaLog * sigmaLog))
      | Weibull {shape, scale} => SOME (scale * Special.gamma (1.0 + 1.0 / shape))
      | Cauchy _ => NONE
      | Laplace {loc, ...} => SOME loc
      | Logistic {loc, ...} => SOME loc
      | Pareto {scale, shape} =>
          if shape > 1.0 then SOME (shape * scale / (shape - 1.0)) else NONE
      | HalfNormal {sigma} => SOME (sigma * Math.sqrt (2.0 / Math.pi))
      | HalfCauchy _ => NONE
      | HalfStudentT {df, scale} =>
          if df > 1.0 then
            SOME (2.0 * scale * Math.sqrt (df / Math.pi)
                  * Math.exp (Special.lgamma (0.5 * (df + 1.0)) - Special.lgamma (0.5 * df))
                  / (df - 1.0))
          else NONE
      | InverseGamma {shape, scale} =>
          if shape > 1.0 then SOME (scale / (shape - 1.0)) else NONE
      | InverseGaussian {mu, ...} => SOME mu
      | Gumbel {loc, scale} => SOME (loc + scale * eulerGamma)
    end

  fun variance (d : t) : real option =
    let val () = validate d
    in
      case d of
        Normal {sigma, ...} => SOME (sigma * sigma)
      | Uniform {a, b} => SOME ((b - a) * (b - a) / 12.0)
      | StudentT {df} => if df > 2.0 then SOME (df / (df - 2.0)) else NONE
      | ChiSquare {df} => SOME (2.0 * df)
      | FisherF {df1, df2} =>
          if df2 > 4.0 then
            let val d2m2 = df2 - 2.0
            in SOME (2.0 * df2 * df2 * (df1 + df2 - 2.0) / (df1 * d2m2 * d2m2 * (df2 - 4.0))) end
          else NONE
      | Exponential {rate} => SOME (1.0 / (rate * rate))
      | GammaDist {shape, rate} => SOME (shape / (rate * rate))
      | BetaDist {alpha, beta} =>
          let val s = alpha + beta
          in SOME ((alpha * beta) / (s * s * (s + 1.0))) end
      | LogNormal {muLog, sigmaLog} =>
          let val s2 = sigmaLog * sigmaLog
          in SOME (expm1 s2 * Math.exp (2.0 * muLog + s2)) end
      | Weibull {shape, scale} =>
          let
            val g1 = Special.gamma (1.0 + 1.0 / shape)
            val g2 = Special.gamma (1.0 + 2.0 / shape)
          in
            SOME (scale * scale * (g2 - g1 * g1))
          end
      | Cauchy _ => NONE
      | Laplace {scale, ...} => SOME (2.0 * scale * scale)
      | Logistic {scale, ...} => SOME (scale * scale * Math.pi * Math.pi / 3.0)
      | Pareto {scale, shape} =>
          if shape > 2.0 then
            let val sm1 = shape - 1.0
            in SOME (scale * scale * shape / (sm1 * sm1 * (shape - 2.0))) end
          else NONE
      | HalfNormal {sigma} => SOME (sigma * sigma * (1.0 - 2.0 / Math.pi))
      | HalfCauchy _ => NONE
      | HalfStudentT {df, scale} =>
          if df > 2.0 then
            let val m = Option.valOf (mean d)
            in SOME (scale * scale * df / (df - 2.0) - m * m) end
          else NONE
      | InverseGamma {shape, scale} =>
          if shape > 2.0 then
            let val sm1 = shape - 1.0
            in SOME (scale * scale / (sm1 * sm1 * (shape - 2.0))) end
          else NONE
      | InverseGaussian {mu, lambda} => SOME (mu * mu * mu / lambda)
      | Gumbel {scale, ...} => SOME (scale * scale * Math.pi * Math.pi / 6.0)
    end

  (* ---- Continuous sampling over Random.gen ---- *)

  fun randOpen01 (g : Random.gen) : real * Random.gen =
    let val (u, g') = Random.real g
    in if u > 0.0 then (u, g') else randOpen01 g' end

  fun drawStdNormal (g : Random.gen) : real * Random.gen =
    let
      val (u1, g1) = randOpen01 g
      val (u2, g2) = Random.real g1
      val r = Math.sqrt (~2.0 * Math.ln u1)
      val theta = 2.0 * Math.pi * u2
    in
      (r * Math.cos theta, g2)
    end

  fun drawStdGamma (shape : real, g : Random.gen) : real * Random.gen =
    if shape >= 1.0 then
      let
        val d = shape - 1.0 / 3.0
        val c = 1.0 / Math.sqrt (9.0 * d)
        fun loop curG =
          let
            val (z, g1) = drawStdNormal curG
            val v0 = 1.0 + c * z
          in
            if v0 <= 0.0 then loop g1
            else
              let
                val v = v0 * v0 * v0
                val (u, g2) = randOpen01 g1
                val z2 = z * z
              in
                if u < 1.0 - 0.0331 * z2 * z2 then (d * v, g2)
                else if Math.ln u < 0.5 * z2 + d * (1.0 - v + Math.ln v) then (d * v, g2)
                else loop g2
              end
          end
      in
        loop g
      end
    else
      let
        val (x, g1) = drawStdGamma (shape + 1.0, g)
        val (u, g2) = randOpen01 g1
      in
        (x * Math.pow (u, 1.0 / shape), g2)
      end

  fun drawBeta (alpha : real, beta : real, g : Random.gen) : real * Random.gen =
    if alpha < 0.2 andalso beta < 0.2 then
      let
        val (x1, g1) = drawStdGamma (alpha + 1.0, g)
        val (u1, g2) = randOpen01 g1
        val (x2, g3) = drawStdGamma (beta + 1.0, g2)
        val (u2, g4) = randOpen01 g3
        val logG1 = Math.ln x1 + Math.ln u1 / alpha
        val logG2 = Math.ln x2 + Math.ln u2 / beta
      in
        (Special.expit (logG1 - logG2), g4)
      end
    else
      let
        val (g1, gen1) = drawStdGamma (alpha, g)
        val (g2, gen2) = drawStdGamma (beta, gen1)
        val s = g1 + g2
      in
        if s > 0.0 then (g1 / s, gen2) else (0.5, gen2)
      end

  fun sampleValidated (d : t) (g : Random.gen) : real * Random.gen =
    case d of
      Normal {mu, sigma} =>
        let val (z, g') = drawStdNormal g
        in (mu + sigma * z, g') end
    | Uniform {a, b} =>
        let val (u, g') = Random.real g
        in (a + (b - a) * u, g') end
    | StudentT {df} =>
        if Real.== (df, 1.0) then
          let val (u, g') = randOpen01 g
          in (Math.tan (Math.pi * (u - 0.5)), g') end
        else
          let
            val (z, g1) = drawStdNormal g
            val (v, g2) = drawStdGamma (0.5 * df, g1)
          in
            (z / Math.sqrt (2.0 * v / df), g2)
          end
    | ChiSquare {df} =>
        let val (v, g') = drawStdGamma (0.5 * df, g)
        in (2.0 * v, g') end
    | FisherF {df1, df2} =>
        let
          val (v1, g1) = drawStdGamma (0.5 * df1, g)
          val (v2, g2) = drawStdGamma (0.5 * df2, g1)
        in
          ((v1 / df1) / (v2 / df2), g2)
        end
    | Exponential {rate} =>
        let val (u, g') = randOpen01 g
        in (~(Math.ln u) / rate, g') end
    | GammaDist {shape, rate} =>
        let val (v, g') = drawStdGamma (shape, g)
        in (v / rate, g') end
    | BetaDist {alpha, beta} => drawBeta (alpha, beta, g)
    | LogNormal {muLog, sigmaLog} =>
        let val (z, g') = drawStdNormal g
        in (Math.exp (muLog + sigmaLog * z), g') end
    | Weibull {shape, scale} =>
        let val (u, g') = randOpen01 g
        in (scale * Math.pow (~(Math.ln u), 1.0 / shape), g') end
    | Cauchy {loc, scale} =>
        let val (u, g') = randOpen01 g
        in (loc + scale * Math.tan (Math.pi * (u - 0.5)), g') end
    | Laplace {loc, scale} =>
        let
          val (u1, g1) = randOpen01 g
          val (u2, g2) = randOpen01 g1
        in
          (loc + scale * Math.ln (u1 / u2), g2)
        end
    | Logistic {loc, scale} =>
        let val (u, g') = randOpen01 g
        in (loc + scale * Special.logit u, g') end
    | Pareto {scale, shape} =>
        let val (u, g') = randOpen01 g
        in (scale * Math.exp (~(Math.ln u) / shape), g') end
    | HalfNormal {sigma} =>
        let val (z, g') = drawStdNormal g
        in (sigma * Real.abs z, g') end
    | HalfCauchy {scale} =>
        let val (u, g') = randOpen01 g
        in (scale * Real.abs (Math.tan (Math.pi * (u - 0.5))), g') end
    | HalfStudentT {df, scale} =>
        let val (tVal, g') = sampleValidated (StudentT {df = df}) g
        in (scale * Real.abs tVal, g') end
    | InverseGamma {shape, scale} =>
        let val (v, g') = drawStdGamma (shape, g)
        in (scale / v, g') end
    | InverseGaussian {mu, lambda} =>
        let
          val (z, g1) = drawStdNormal g
          val y = z * z
          val w = (mu * y) / (2.0 * lambda)
          val x1 = mu / (1.0 + w + Math.sqrt (w * (2.0 + w)))
          val (u, g2) = Random.real g1
        in
          if u <= mu / (mu + x1) then (x1, g2) else ((mu * mu) / x1, g2)
        end
    | Gumbel {loc, scale} =>
        let val (u, g') = randOpen01 g
        in (loc - scale * Math.ln (~(Math.ln u)), g') end

  fun sample (d : t) (g : Random.gen) : real * Random.gen =
    let val () = validate d
    in sampleValidated d g end

  fun sampleN (d : t) (n : int, g : Random.gen) : RealVector.vector * Random.gen =
    let
      val () = validate d
      val () = if n < 0 then StatsError.fail (StatsError.InvalidInput, "sampleN: count must be >= 0") else ()
      val arr = RealArray.array (n, 0.0)
      fun loop (i, curG) =
        if i >= n then curG
        else
          let val (x, nextG) = sampleValidated d curG
          in
            RealArray.update (arr, i, x);
            loop (i + 1, nextG)
          end
      val finalG = loop (0, g)
    in
      (RealArray.vector arr, finalG)
    end

  (* ---- Discrete distributions ---- *)

  fun logChoose (n : int, k : int) : real =
    if k = 0 orelse k = n then 0.0
    else
      Special.lgamma (Real.fromInt n + 1.0)
      - Special.lgamma (Real.fromInt k + 1.0)
      - Special.lgamma (Real.fromInt (n - k) + 1.0)

  fun hypergeomSupport (popN, succK, drawsN) =
    (Int.max (0, drawsN + succK - popN), Int.min (drawsN, succK))

  fun hypergeomLogPmfRaw (popN, succK, drawsN, k) =
    logChoose (succK, k) + logChoose (popN - succK, drawsN - k) - logChoose (popN, drawsN)

  fun hypergeomLogCdfSf (popN, succK, drawsN, k) =
    let
      val (minK, maxK) = hypergeomSupport (popN, succK, drawsN)
    in
      if k < minK then (Real.negInf, 0.0)
      else if k >= maxK then (0.0, Real.negInf)
      else
        let
          val fnN = Real.fromInt popN
          val fkK = Real.fromInt succK
          val fnDraws = Real.fromInt drawsN
          val mode = Real.floor (((fnDraws + 1.0) * (fkK + 1.0)) / (fnN + 2.0))
        in
          if k < mode then
            let
              val baseLog = hypergeomLogPmfRaw (popN, succK, drawsN, k)
              fun downLoop (j, ratio, sum) =
                if j <= minK then sum
                else
                  let
                    val fj = Real.fromInt j
                    val nextRatio =
                      ratio * fj * (fnN - fkK - fnDraws + fj)
                      / ((fkK - fj + 1.0) * (fnDraws - fj + 1.0))
                    val sum' = sum + nextRatio
                  in
                    if nextRatio <= 1.0e~17 * sum' then sum'
                    else downLoop (j - 1, nextRatio, sum')
                  end
              val s = downLoop (k, 1.0, 1.0)
              val lc = Real.min (0.0, baseLog + Math.ln s)
              val ls =
                if lc < ~lnTwo then Special.log1mexp (~lc)
                else
                  let val c = Math.exp lc
                  in if c >= 1.0 then Real.negInf else Math.ln (1.0 - c) end
            in
              (lc, ls)
            end
          else
            let
              val baseLog = hypergeomLogPmfRaw (popN, succK, drawsN, k + 1)
              fun upLoop (j, ratio, sum) =
                if j >= maxK then sum
                else
                  let
                    val fj = Real.fromInt j
                    val nextRatio =
                      ratio * (fkK - fj) * (fnDraws - fj)
                      / ((fj + 1.0) * (fnN - fkK - fnDraws + fj + 1.0))
                    val sum' = sum + nextRatio
                  in
                    if nextRatio <= 1.0e~17 * sum' then sum'
                    else upLoop (j + 1, nextRatio, sum')
                  end
              val s = upLoop (k + 1, 1.0, 1.0)
              val ls = Real.min (0.0, baseLog + Math.ln s)
              val lc =
                if ls < ~lnTwo then Special.log1mexp (~ls)
                else
                  let val sv = Math.exp ls
                  in if sv >= 1.0 then Real.negInf else Math.ln (1.0 - sv) end
            in
              (lc, ls)
            end
        end
    end

  fun catNormSum (probs : real vector) : real =
    Vector.foldl (op +) 0.0 probs

  fun logPmf (d : discrete_t) (k : int) : real =
    let val () = validateDiscrete d
    in
      case d of
        Bernoulli {p} =>
          if k = 0 then
            if Real.== (p, 1.0) then Real.negInf else ln1p (~p)
          else if k = 1 then
            if Real.== (p, 0.0) then Real.negInf else Math.ln p
          else Real.negInf
      | Binomial {n, p} =>
          if k < 0 orelse k > n then Real.negInf
          else if Real.== (p, 0.0) then (if k = 0 then 0.0 else Real.negInf)
          else if Real.== (p, 1.0) then (if k = n then 0.0 else Real.negInf)
          else
            logChoose (n, k)
            + Real.fromInt k * Math.ln p
            + Real.fromInt (n - k) * ln1p (~p)
      | Poisson {lambda} =>
          if k < 0 then Real.negInf
          else if Real.== (lambda, 0.0) then (if k = 0 then 0.0 else Real.negInf)
          else Real.fromInt k * Math.ln lambda - lambda - Special.lgamma (Real.fromInt k + 1.0)
      | Geometric {p} =>
          if k < 0 then Real.negInf
          else if Real.== (p, 1.0) then (if k = 0 then 0.0 else Real.negInf)
          else Math.ln p + Real.fromInt k * ln1p (~p)
      | NegativeBinomial {r, p} =>
          if k < 0 then Real.negInf
          else if Real.== (p, 1.0) then (if k = 0 then 0.0 else Real.negInf)
          else
            Special.lgamma (Real.fromInt k + r)
            - Special.lgamma (Real.fromInt k + 1.0)
            - Special.lgamma r
            + r * Math.ln p
            + Real.fromInt k * ln1p (~p)
      | Hypergeometric {popN, succK, drawsN} =>
          let val (minK, maxK) = hypergeomSupport (popN, succK, drawsN)
          in
            if k < minK orelse k > maxK then Real.negInf
            else hypergeomLogPmfRaw (popN, succK, drawsN, k)
          end
      | DiscreteUniform {lo, hi} =>
          if k < lo orelse k > hi then Real.negInf
          else ~(Math.ln (Real.fromInt hi - Real.fromInt lo + 1.0))
      | Categorical {probs} =>
          let val len = Vector.length probs
          in
            if k < 0 orelse k >= len then Real.negInf
            else
              let val w = Vector.sub (probs, k)
              in if Real.== (w, 0.0) then Real.negInf else Math.ln (w / catNormSum probs) end
          end
    end

  fun pmf (d : discrete_t) (k : int) : real =
    let val lp = logPmf d k
    in if Real.== (lp, Real.negInf) then 0.0 else safeExp lp end

  fun discreteLogCdfSf (d : discrete_t) (k : int) : real * real =
    case d of
      Bernoulli {p} =>
        if k < 0 then (Real.negInf, 0.0)
        else if k = 0 then
          let
            val lc = if Real.== (p, 1.0) then Real.negInf else ln1p (~p)
            val ls = if Real.== (p, 0.0) then Real.negInf else Math.ln p
          in (lc, ls) end
        else (0.0, Real.negInf)
    | Binomial {n, p} =>
        if k < 0 then (Real.negInf, 0.0)
        else if k >= n then (0.0, Real.negInf)
        else if Real.== (p, 0.0) then (0.0, Real.negInf)
        else if Real.== (p, 1.0) then (Real.negInf, 0.0)
        else
          let
            val fk1 = Real.fromInt (k + 1)
            val fnmk = Real.fromInt (n - k)
          in
            (logBetaI (fnmk, fk1, 1.0 - p), logBetaI (fk1, fnmk, p))
          end
    | Poisson {lambda} =>
        if k < 0 then (Real.negInf, 0.0)
        else if Real.== (lambda, 0.0) then (0.0, Real.negInf)
        else
          let val (lp, lq) = logGammaPQ (Real.fromInt k + 1.0, lambda)
          in (lq, lp) end
    | Geometric {p} =>
        if k < 0 then (Real.negInf, 0.0)
        else if Real.== (p, 1.0) then (0.0, Real.negInf)
        else
          let
            val ls = Real.fromInt (k + 1) * ln1p (~p)
            val lc = Special.log1mexp (~ls)
          in
            (lc, ls)
          end
    | NegativeBinomial {r, p} =>
        if k < 0 then (Real.negInf, 0.0)
        else if Real.== (p, 1.0) then (0.0, Real.negInf)
        else
          let val fk1 = Real.fromInt (k + 1)
          in (logBetaI (r, fk1, p), logBetaI (fk1, r, 1.0 - p)) end
    | Hypergeometric {popN, succK, drawsN} => hypergeomLogCdfSf (popN, succK, drawsN, k)
    | DiscreteUniform {lo, hi} =>
        if k < lo then (Real.negInf, 0.0)
        else if k >= hi then (0.0, Real.negInf)
        else
          let
            val m = Real.fromInt hi - Real.fromInt lo + 1.0
            val c = (Real.fromInt k - Real.fromInt lo + 1.0) / m
            val s = (Real.fromInt hi - Real.fromInt k) / m
          in
            (Math.ln c, Math.ln s)
          end
    | Categorical {probs} =>
        let val len = Vector.length probs
        in
          if k < 0 then (Real.negInf, 0.0)
          else if k >= len - 1 then (0.0, Real.negInf)
          else
            let
              val total = catNormSum probs
              fun sumRange (i, hiIdx, acc) =
                if i > hiIdx then acc
                else sumRange (i + 1, hiIdx, acc + Vector.sub (probs, i))
              val loSum = sumRange (0, k, 0.0) / total
              val hiSum = sumRange (k + 1, len - 1, 0.0) / total
              val lc = if loSum <= 0.0 then Real.negInf else Math.ln (Real.min (1.0, loSum))
              val ls = if hiSum <= 0.0 then Real.negInf else Math.ln (Real.min (1.0, hiSum))
            in
              (lc, ls)
            end
        end

  fun discreteCdf (d : discrete_t) (k : int) : real =
    let
      val () = validateDiscrete d
      val (lc, ls) = discreteLogCdfSf d k
    in
      if lc < ~lnTwo then safeExp lc else 1.0 - safeExp ls
    end

  fun discreteSf (d : discrete_t) (k : int) : real =
    let
      val () = validateDiscrete d
      val (lc, ls) = discreteLogCdfSf d k
    in
      if lc < ~lnTwo then 1.0 - safeExp lc else safeExp ls
    end

  fun discreteLogCdf (d : discrete_t) (k : int) : real =
    let val () = validateDiscrete d
    in #1 (discreteLogCdfSf d k) end

  fun discreteLogSf (d : discrete_t) (k : int) : real =
    let val () = validateDiscrete d
    in #2 (discreteLogCdfSf d k) end

  fun discreteMean (d : discrete_t) : real =
    let val () = validateDiscrete d
    in
      case d of
        Bernoulli {p} => p
      | Binomial {n, p} => Real.fromInt n * p
      | Poisson {lambda} => lambda
      | Geometric {p} => (1.0 - p) / p
      | NegativeBinomial {r, p} => r * (1.0 - p) / p
      | Hypergeometric {popN, succK, drawsN} =>
          if popN = 0 then 0.0
          else (Real.fromInt drawsN * Real.fromInt succK) / Real.fromInt popN
      | DiscreteUniform {lo, hi} => 0.5 * (Real.fromInt lo + Real.fromInt hi)
      | Categorical {probs} =>
          let
            val n = Vector.length probs
            fun loop (i, wSum, wxSum) =
              if i >= n then wxSum / wSum
              else
                let val w = Vector.sub (probs, i)
                in loop (i + 1, wSum + w, wxSum + w * Real.fromInt i) end
          in
            loop (0, 0.0, 0.0)
          end
    end

  fun discreteVariance (d : discrete_t) : real =
    let val () = validateDiscrete d
    in
      case d of
        Bernoulli {p} => p * (1.0 - p)
      | Binomial {n, p} => Real.fromInt n * p * (1.0 - p)
      | Poisson {lambda} => lambda
      | Geometric {p} => (1.0 - p) / (p * p)
      | NegativeBinomial {r, p} => r * (1.0 - p) / (p * p)
      | Hypergeometric {popN, succK, drawsN} =>
          if popN <= 1 then 0.0
          else
            let
              val fnN = Real.fromInt popN
              val fnK = Real.fromInt succK
              val fnn = Real.fromInt drawsN
              val p = fnK / fnN
            in
              fnn * p * (1.0 - p) * (fnN - fnn) / (fnN - 1.0)
            end
      | DiscreteUniform {lo, hi} =>
          let val m = Real.fromInt hi - Real.fromInt lo + 1.0
          in (m * m - 1.0) / 12.0 end
      | Categorical {probs} =>
          let
            val n = Vector.length probs
            val m = discreteMean d
            fun loop (i, wSum, acc) =
              if i >= n then acc / wSum
              else
                let
                  val w = Vector.sub (probs, i)
                  val diff = Real.fromInt i - m
                in
                  loop (i + 1, wSum + w, acc + w * diff * diff)
                end
          in
            loop (0, 0.0, 0.0)
          end
    end

  (* ---- Discrete quantile ---- *)

  fun bsearchCdf (d : discrete_t, p : real, lo : int, hi : int) : int =
    if lo >= hi then lo
    else
      let val mid = lo + (hi - lo) div 2
      in
        if discreteCdf d mid >= p then bsearchCdf (d, p, lo, mid)
        else bsearchCdf (d, p, mid + 1, hi)
      end

  fun bracketUpper (d : discrete_t, p : real, minK : int, guess : int) : int * int =
    let
      val maxK = Option.getOpt (Int.maxInt, 1073741823)
      val g0 = Int.max (minK, guess)
      fun expandUp (k, step) =
        if discreteCdf d k >= p orelse k >= maxK then k
        else
          let val next = if k <= maxK - step then k + step else maxK
          in expandUp (next, Int.min (step * 2, 536870912)) end
    in
      if discreteCdf d g0 >= p then
        let
          fun shrinkDown (hi, step) =
            let val lo = if hi - minK > step then hi - step else minK
            in
              if lo <= minK orelse discreteCdf d lo < p then (lo, hi)
              else shrinkDown (lo, Int.min (step * 2, 536870912))
            end
        in
          shrinkDown (g0, 1)
        end
      else
        (g0, expandUp (if g0 < maxK then g0 + 1 else maxK, 2))
    end

  fun discreteQuantile (d : discrete_t) (p : real) : int =
    let
      val () = validateDiscrete d
      val () =
        if not (Real.isFinite p) then
          StatsError.fail (StatsError.NonFiniteInput, "discreteQuantile: probability must be finite")
        else if p < 0.0 orelse p > 1.0 then
          StatsError.fail (StatsError.InvalidInput, "discreteQuantile: probability must lie in [0, 1]")
        else ()
    in
      case d of
        Bernoulli {p = prob} =>
          if p <= 0.0 orelse Real.== (prob, 0.0) then 0
          else if p <= 1.0 - prob then 0
          else 1
      | Binomial {n, p = prob} =>
          if p <= 0.0 orelse Real.== (prob, 0.0) then 0
          else if Real.== (prob, 1.0) then n
          else if p >= 1.0 then n
          else
            let
              val m = Real.fromInt n * prob
              val sd = Math.sqrt (m * (1.0 - prob))
              val guess = Int.max (0, Int.min (n, Real.round (m + sd * qnorm p)))
            in
              if discreteCdf d guess >= p then
                bsearchCdf (d, p, 0, guess)
              else
                bsearchCdf (d, p, guess + 1, n)
            end
      | Poisson {lambda} =>
          if p <= 0.0 orelse Real.== (lambda, 0.0) then 0
          else if Real.== (p, 1.0) then
            StatsError.fail (StatsError.InvalidInput, "discreteQuantile: quantile is infinite at p = 1.0")
          else
            let
              val sd = Math.sqrt lambda
              val guess = Int.max (0, Real.round (lambda + sd * qnorm p))
              val (lo, hi) = bracketUpper (d, p, 0, guess)
            in
              bsearchCdf (d, p, lo, hi)
            end
      | Geometric {p = prob} =>
          if p <= 0.0 orelse Real.== (prob, 1.0) then 0
          else if Real.== (p, 1.0) then
            StatsError.fail (StatsError.InvalidInput, "discreteQuantile: quantile is infinite at p = 1.0")
          else
            let
              val k0 = Int.max (0, Real.ceil (ln1p (~p) / ln1p (~prob)) - 1)
              fun adjDown k =
                if k > 0 andalso discreteCdf d (k - 1) >= p then adjDown (k - 1)
                else k
              fun adjUp k =
                if discreteCdf d k < p then adjUp (k + 1)
                else k
            in
              if k0 > 0 andalso discreteCdf d (k0 - 1) >= p then adjDown (k0 - 1)
              else adjUp k0
            end
      | NegativeBinomial {r, p = prob} =>
          if p <= 0.0 orelse Real.== (prob, 1.0) then 0
          else if Real.== (p, 1.0) then
            StatsError.fail (StatsError.InvalidInput, "discreteQuantile: quantile is infinite at p = 1.0")
          else
            let
              val m = r * (1.0 - prob) / prob
              val sd = Math.sqrt (m / prob)
              val guess = Int.max (0, Real.round (m + sd * qnorm p))
              val (lo, hi) = bracketUpper (d, p, 0, guess)
            in
              bsearchCdf (d, p, lo, hi)
            end
      | Hypergeometric {popN, succK, drawsN} =>
          let val (minK, maxK) = hypergeomSupport (popN, succK, drawsN)
          in
            if p <= 0.0 then minK
            else if p >= 1.0 then maxK
            else bsearchCdf (d, p, minK, maxK)
          end
      | DiscreteUniform {lo, hi} =>
          if p <= 0.0 then lo
          else if p >= 1.0 then hi
          else
            let
              val m = Real.fromInt hi - Real.fromInt lo + 1.0
              val off = Int.max (0, Int.min (hi - lo, Real.ceil (p * m) - 1))
              val k0 = lo + off
              fun adjDown k =
                if k > lo andalso discreteCdf d (k - 1) >= p then adjDown (k - 1)
                else k
              fun adjUp k =
                if k < hi andalso discreteCdf d k < p then adjUp (k + 1)
                else k
            in
              if k0 > lo andalso discreteCdf d (k0 - 1) >= p then adjDown (k0 - 1)
              else adjUp k0
            end
      | Categorical {probs} =>
          let
            val n = Vector.length probs
            val total = catNormSum probs
            fun scan (i, acc) =
              if i >= n - 1 then n - 1
              else
                let val acc' = acc + Vector.sub (probs, i) / total
                in
                  if acc' >= p then i
                  else scan (i + 1, acc')
                end
          in
            if p <= 0.0 then 0 else scan (0, 0.0)
          end
    end

  (* ---- Discrete sampling over Random.gen ---- *)

  fun drawPoissonSmall (lambda : real, g : Random.gen) : int * Random.gen =
    let
      val l = Math.exp (~lambda)
      fun loop (k, prod, curG) =
        if prod <= l then (k - 1, curG)
        else
          let val (u, nextG) = Random.real curG
          in loop (k + 1, prod * u, nextG) end
    in
      loop (0, 1.0, g)
    end

  fun drawPoissonPtrs (lambda : real, g : Random.gen) : int * Random.gen =
    let
      val slam = Math.sqrt lambda
      val loglam = Math.ln lambda
      val b = 0.931 + 2.53 * slam
      val a = ~0.059 + 0.02483 * b
      val invAlpha = 1.1239 + 1.1328 / (b - 3.4)
      val vr = 0.9277 - 3.6224 / (b - 2.0)
      fun loop curG =
        let
          val (u, g1) = randOpen01 curG
          val (v, g2) = randOpen01 g1
          val uShift = u - 0.5
          val us = 0.5 - Real.abs uShift
          val kf = Real.realFloor ((2.0 * a / us + b) * uShift + lambda + 0.43)
        in
          if kf < 0.0 then loop g2
          else
            let val k = Real.round kf
            in
              if us >= 0.07 andalso v <= vr then (k, g2)
              else if us < 0.013 andalso v > us then loop g2
              else
                let
                  val lhs = Math.ln v + Math.ln invAlpha - Math.ln (a / (us * us) + b)
                  val rhs = ~lambda + kf * loglam - Special.lgamma (kf + 1.0)
                in
                  if lhs <= rhs then (k, g2) else loop g2
                end
            end
        end
    in
      loop g
    end

  fun drawPoisson (lambda : real, g : Random.gen) : int * Random.gen =
    if Real.== (lambda, 0.0) then (0, g)
    else if lambda < 30.0 then drawPoissonSmall (lambda, g)
    else drawPoissonPtrs (lambda, g)

  fun drawBinomialSmall (n : int, p : real, g : Random.gen) : int * Random.gen =
    let
      val lq = ln1p (~p)
      fun loop (x, sum, curG) =
        let
          val (u, nextG) = randOpen01 curG
          val geom = Real.floor (Math.ln u / lq) + 1
          val x' = x + geom
        in
          if x' > n then (sum, nextG)
          else loop (x', sum + 1, nextG)
        end
    in
      loop (0, 0, g)
    end

  fun drawBinomialBtrs (n : int, p : real, g : Random.gen) : int * Random.gen =
    let
      val r = Real.fromInt n
      val q = 1.0 - p
      val np = r * p
      val spq = Math.sqrt (np * q)
      val b = 1.15 + 2.53 * spq
      val a = ~0.0873 + 0.0248 * b + 0.01 * p
      val c = np + 0.5
      val vr = 0.92 - 4.2 / b
      val alpha = (2.83 + 5.1 / b) * spq
      val lpq = Math.ln (p / q)
      val m = Real.floor ((r + 1.0) * p)
      val h = Special.lgamma (Real.fromInt m + 1.0) + Special.lgamma (Real.fromInt (n - m) + 1.0)
      fun loop curG =
        let
          val (u, g1) = randOpen01 curG
          val (v, g2) = randOpen01 g1
          val uShift = u - 0.5
          val us = 0.5 - Real.abs uShift
          val kf = Real.realFloor ((2.0 * a / us + b) * uShift + c)
        in
          if kf < 0.0 orelse kf > r then loop g2
          else
            let val k = Real.round kf
            in
              if us >= 0.07 andalso v <= vr then (k, g2)
              else
                let
                  val lv = Math.ln (v * alpha / (a / (us * us) + b))
                  val rhs =
                    h
                    - Special.lgamma (kf + 1.0)
                    - Special.lgamma (r - kf + 1.0)
                    + Real.fromInt (k - m) * lpq
                in
                  if lv <= rhs then (k, g2) else loop g2
                end
            end
        end
    in
      loop g
    end

  fun drawHypergeomUrn (popN : int, succK : int, drawsN : int, g : Random.gen) : int * Random.gen =
    let
      fun loop (i, remN, remK, hits, curG) =
        if i >= drawsN orelse remK = 0 then (hits, curG)
        else if remK = remN then (hits + (drawsN - i), curG)
        else
          let
            val (w, nextG) = Random.below (Word64.fromInt remN) curG
            val hit = Word64.toInt w < remK
          in
            loop (i + 1, remN - 1, if hit then remK - 1 else remK, if hit then hits + 1 else hits, nextG)
          end
    in
      loop (0, popN, succK, 0, g)
    end

  fun buildCatCdf (probs : real vector) : RealVector.vector =
    let
      val n = Vector.length probs
      val total = catNormSum probs
      val arr = RealArray.array (n, 0.0)
      fun loop (i, acc) =
        if i >= n then ()
        else
          let val acc' = acc + Vector.sub (probs, i) / total
          in
            RealArray.update (arr, i, acc');
            loop (i + 1, acc')
          end
      val () = loop (0, 0.0)
      val () = RealArray.update (arr, n - 1, 1.0)
    in
      RealArray.vector arr
    end

  fun bsearchRealVec (cdfVec : RealVector.vector, u : real, lo : int, hi : int) : int =
    if lo >= hi then lo
    else
      let val mid = lo + (hi - lo) div 2
      in
        if RealVector.sub (cdfVec, mid) >= u then bsearchRealVec (cdfVec, u, lo, mid)
        else bsearchRealVec (cdfVec, u, mid + 1, hi)
      end

  fun sampleDiscreteValidated (d : discrete_t) (g : Random.gen) : int * Random.gen =
    case d of
      Bernoulli {p} =>
        let val (u, g') = Random.real g
        in (if u < p then 1 else 0, g') end
    | Binomial {n, p} =>
        if n = 0 orelse Real.== (p, 0.0) then (0, g)
        else if Real.== (p, 1.0) then (n, g)
        else if p <= 0.5 then
          if Real.fromInt n * p < 30.0 then drawBinomialSmall (n, p, g)
          else drawBinomialBtrs (n, p, g)
        else
          let
            val q = 1.0 - p
            val (k, g') =
              if Real.fromInt n * q < 30.0 then drawBinomialSmall (n, q, g)
              else drawBinomialBtrs (n, q, g)
          in
            (n - k, g')
          end
    | Poisson {lambda} => drawPoisson (lambda, g)
    | Geometric {p} =>
        if Real.== (p, 1.0) then (0, g)
        else
          let val (u, g') = randOpen01 g
          in (Real.floor (Math.ln u / ln1p (~p)), g') end
    | NegativeBinomial {r, p} =>
        if Real.== (p, 1.0) then (0, g)
        else
          let
            val (lam, g1) = drawStdGamma (r, g)
            val scaledLam = lam * (1.0 - p) / p
          in
            drawPoisson (scaledLam, g1)
          end
    | Hypergeometric {popN, succK, drawsN} =>
        if drawsN = 0 orelse succK = 0 then (0, g)
        else if drawsN = popN then (succK, g)
        else if succK = popN then (drawsN, g)
        else
          let
            val nAlt = popN - drawsN
            val kAlt = popN - succK
            val minDim = Int.min (Int.min (drawsN, nAlt), Int.min (succK, kAlt))
          in
            if minDim <= 256 then
              if drawsN <= nAlt then
                if succK <= kAlt then drawHypergeomUrn (popN, succK, drawsN, g)
                else
                  let val (misses, g') = drawHypergeomUrn (popN, kAlt, drawsN, g)
                  in (drawsN - misses, g') end
              else
                if succK <= kAlt then
                  let val (unpicked, g') = drawHypergeomUrn (popN, succK, nAlt, g)
                  in (succK - unpicked, g') end
                else
                  let val (unpickedMisses, g') = drawHypergeomUrn (popN, kAlt, nAlt, g)
                  in (drawsN - (kAlt - unpickedMisses), g') end
            else
              let val (u, g') = Random.real g
              in (discreteQuantile d u, g') end
          end
    | DiscreteUniform {lo, hi} => Random.int (lo, hi) g
    | Categorical {probs} =>
        let
          val cdfVec = buildCatCdf probs
          val n = RealVector.length cdfVec
          val (u, g') = Random.real g
        in
          (bsearchRealVec (cdfVec, u, 0, n - 1), g')
        end

  fun sampleDiscrete (d : discrete_t) (g : Random.gen) : int * Random.gen =
    let val () = validateDiscrete d
    in sampleDiscreteValidated d g end

  fun sampleDiscreteN (d : discrete_t) (n : int, g : Random.gen) : int vector * Random.gen =
    let
      val () = validateDiscrete d
      val () =
        if n < 0 then
          StatsError.fail (StatsError.InvalidInput, "sampleDiscreteN: count must be >= 0")
        else ()
      val arr = Array.array (n, 0)
    in
      case d of
        Categorical {probs} =>
          let
            val cdfVec = buildCatCdf probs
            val len = RealVector.length cdfVec
            fun loop (i, curG) =
              if i >= n then curG
              else
                let val (u, nextG) = Random.real curG
                in
                  Array.update (arr, i, bsearchRealVec (cdfVec, u, 0, len - 1));
                  loop (i + 1, nextG)
                end
            val finalG = loop (0, g)
          in
            (Array.vector arr, finalG)
          end
      | _ =>
          let
            fun loop (i, curG) =
              if i >= n then curG
              else
                let val (k, nextG) = sampleDiscreteValidated d curG
                in
                  Array.update (arr, i, k);
                  loop (i + 1, nextG)
                end
            val finalG = loop (0, g)
          in
            (Array.vector arr, finalG)
          end
    end
end
