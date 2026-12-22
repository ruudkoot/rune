(* Continuous probability distributions: Normal, Uniform, StudentT, ChiSquare,
   FisherF, Exponential, GammaDist, BetaDist, LogNormal, and Weibull. *)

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

  exception DomainError of string

  val nan = 0.0 / 0.0
  val sqrtTwo = Math.sqrt 2.0
  val lnSqrtTwoPi = 0.5 * Math.ln (2.0 * Math.pi)
  val invSqrtTwoPi = 1.0 / Math.sqrt (2.0 * Math.pi)

  fun ln1p u =
    if Real.abs u < 1.0e~4 then
      u * (1.0 - u * (0.5 - u * (1.0 / 3.0 - u * (0.25 - u * (0.2 - u / 6.0)))))
    else
      Math.ln (1.0 + u)

  fun expm1 u =
    if Real.abs u < 1.0e~4 then
      u * (1.0 + u * (0.5 + u * (1.0 / 6.0 + u * (1.0 / 24.0 + u / 120.0))))
    else
      Math.exp u - 1.0

  fun checkPos (name, x) =
    if not (Real.isFinite x) orelse x <= 0.0 then
      raise DomainError (name ^ " must be finite and > 0")
    else ()

  fun checkFinite (name, x) =
    if not (Real.isFinite x) then
      raise DomainError (name ^ " must be finite")
    else ()

  fun validate d =
    case d of
      Normal {mu, sigma} => (checkFinite ("Normal.mu", mu); checkPos ("Normal.sigma", sigma))
    | Uniform {a, b} =>
        (checkFinite ("Uniform.a", a); checkFinite ("Uniform.b", b);
         if a >= b then raise DomainError "Uniform requires a < b" else ())
    | StudentT {df} => checkPos ("StudentT.df", df)
    | ChiSquare {df} => checkPos ("ChiSquare.df", df)
    | FisherF {df1, df2} => (checkPos ("FisherF.df1", df1); checkPos ("FisherF.df2", df2))
    | Exponential {rate} => checkPos ("Exponential.rate", rate)
    | GammaDist {shape, rate} => (checkPos ("GammaDist.shape", shape); checkPos ("GammaDist.rate", rate))
    | BetaDist {alpha, beta} => (checkPos ("BetaDist.alpha", alpha); checkPos ("BetaDist.beta", beta))
    | LogNormal {muLog, sigmaLog} => (checkFinite ("LogNormal.muLog", muLog); checkPos ("LogNormal.sigmaLog", sigmaLog))
    | Weibull {shape, scale} => (checkPos ("Weibull.shape", shape); checkPos ("Weibull.scale", scale))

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

  (* ---- logPdf and pdf ---- *)

  fun logPdfGamma (a, rate, x) =
    if x < 0.0 then Real.negInf
    else if Real.== (x, 0.0) then
      if a < 1.0 then Real.posInf
      else if Real.== (a, 1.0) then Math.ln rate
      else Real.negInf
    else
      a * Math.ln rate - Special.lgamma a + (a - 1.0) * Math.ln x - rate * x

  fun logPdf (d : t) (x : real) : real =
    let val () = validate d
    in
      if Real.isNan x then nan
      else
        case d of
          Normal {mu, sigma} =>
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
            if x < 0.0 then Real.negInf else Math.ln rate - rate * x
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
    end

  fun pdf (d : t) (x : real) : real =
    let val lp = logPdf d x
    in
      if Real.isNan lp then nan
      else if Real.== (lp, Real.negInf) then 0.0
      else Math.exp lp
    end

  (* ---- cdf and sf ---- *)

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
          let
            val p0 = 0.5 * Special.regBetaI (0.5, 0.5 * df, u2 / (1.0 + u2))
          in
            if x >= 0.0 then (0.5 + p0, 0.5 - p0) else (0.5 - p0, 0.5 + p0)
          end
        else
          let
            val ib = 0.5 * Special.regBetaI (0.5 * df, 0.5, 1.0 / (1.0 + u2))
          in
            if x >= 0.0 then (1.0 - ib, ib) else (ib, 1.0 - ib)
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
            if x <= a then 0.0
            else if x >= b then 1.0
            else (x - a) / (b - a)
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
            if x <= 0.0 then 0.0
            else if x >= 1.0 then 1.0
            else Special.regBetaI (alpha, beta, x)
        | LogNormal {muLog, sigmaLog} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then 1.0
            else 0.5 * Special.erfc (~(Math.ln x - muLog) / (sigmaLog * sqrtTwo))
        | Weibull {shape, scale} =>
            if x <= 0.0 then 0.0
            else if not (Real.isFinite x) then 1.0
            else ~(expm1 (~(Math.pow (x / scale, shape))))
    end

  fun sf (d : t) (x : real) : real =
    let val () = validate d
    in
      if Real.isNan x then nan
      else
        case d of
          Normal {mu, sigma} => 0.5 * Special.erfc ((x - mu) / (sigma * sqrtTwo))
        | Uniform {a, b} =>
            if x <= a then 1.0
            else if x >= b then 0.0
            else (b - x) / (b - a)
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
            if x <= 0.0 then 1.0 else Math.exp (~rate * x)
        | GammaDist {shape, rate} =>
            if x <= 0.0 then 1.0 else Special.regGammaQ (shape, rate * x)
        | BetaDist {alpha, beta} =>
            if x <= 0.0 then 1.0
            else if x >= 1.0 then 0.0
            else Special.regBetaI (beta, alpha, 1.0 - x)
        | LogNormal {muLog, sigmaLog} =>
            if x <= 0.0 then 1.0
            else if not (Real.isFinite x) then 0.0
            else 0.5 * Special.erfc ((Math.ln x - muLog) / (sigmaLog * sqrtTwo))
        | Weibull {shape, scale} =>
            if x <= 0.0 then 1.0
            else if not (Real.isFinite x) then 0.0
            else Math.exp (~(Math.pow (x / scale, shape)))
    end

  (* ---- Safeguarded Halley-Newton quantiles ---- *)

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
              (* f is increasing in x: f < 0 => x too small => lo = x *)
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
            let
              val est = Math.exp ((Math.ln p + Math.ln a + lb) / a)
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
            let
              val est = Math.sqrt df * Math.exp (~((Math.ln (q * df) + Special.lbeta (0.5 * df, 0.5)) / df))
            in
              if Real.isFinite est andalso est > 0.0 then est else 1.0
            end
        val d = StudentT {df = df}

        fun iter (k, x, lo, hi) =
          if k >= 80 then x
          else
            let
              val f = sf d x - q
              (* sf is decreasing: f > 0 => sf(x) > q => x too small => lo = x *)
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

  fun quantile (d : t) (p : real) : real =
    let
      val () = validate d
      val () =
        if Real.isNan p orelse p < 0.0 orelse p > 1.0 then
          raise DomainError "quantile: probability must lie in [0, 1]"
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
            let
              val y = betaQuantile (0.5 * df1, 0.5 * df2, p)
            in
              (df2 * y) / (df1 * (1.0 - y))
            end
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
    end

  (* ---- mean and variance ---- *)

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
    end
end
