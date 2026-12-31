(* Extended and noncentral univariate distributions, distribution combinators
   (`Truncated`, `Censored`, `Mixture`), information theory and MLE/MoM fitting,
   multivariate distributions, and parametric copulas.

   Implements: STATS_DIST *)
structure StatsDist :> STATS_DIST =
struct
  datatype ext_t =
      NoncentralChiSquare of {df : real, ncp : real}
    | NoncentralT of {df : real, ncp : real}
    | NoncentralF of {df1 : real, df2 : real, ncp : real}
    | BetaBinomial of {n : int, alpha : real, beta : real}
    | ZeroInflatedPoisson of {pi0 : real, lambda : real}
    | ZeroInflatedNegBin of {pi0 : real, r : real, p : real}
    | GEV of {loc : real, scale : real, shape : real}
    | GPD of {loc : real, scale : real, shape : real}
    | SkewNormal of {loc : real, scale : real, alpha : real}
    | VonMises of {mu : real, kappa : real}
    | LogLogistic of {alpha : real, beta : real}
    | BetaPrime of {alpha : real, beta : real}

  datatype uni_t =
      BaseContinuous of Dist.t
    | BaseDiscrete of Dist.discrete_t
    | ExtDist of ext_t

  datatype comb_t =
      Truncated of {dist : uni_t, lower : real option, upper : real option}
    | Censored of {dist : uni_t, lower : real option, upper : real option}
    | Mixture of {weights : real vector, components : uni_t vector}

  datatype mv_t =
      MvNormal of {mean : Tensor.f64, chol : Tensor.f64}
    | MvStudentT of {df : real, mean : Tensor.f64, chol : Tensor.f64}
    | Dirichlet of {alpha : Tensor.f64}
    | Multinomial of {n : int, probs : Tensor.f64}
    | DirichletMultinomial of {n : int, alpha : Tensor.f64}
    | Wishart of {df : real, scaleChol : Tensor.f64}
    | InvWishart of {df : real, scaleChol : Tensor.f64}
    | LkjCholesky of {dim : int, eta : real}
    | MatrixNormal of {mean : Tensor.f64, rowChol : Tensor.f64, colChol : Tensor.f64}

  datatype copula_family =
      CopulaGaussian
    | CopulaStudentT
    | CopulaClayton
    | CopulaGumbel
    | CopulaFrank

  datatype copula_t =
      GaussianCopula of {corr : Tensor.f64}
    | TCopula of {df : real, corr : Tensor.f64}
    | Clayton of {theta : real}
    | Gumbel of {theta : real}
    | Frank of {theta : real}

  val lim = StatsLimits.default
  val nan = 0.0 / 0.0
  val lnTwo = Math.ln 2.0
  val twoPi = 2.0 * Math.pi
  val sqrtTwo = Math.sqrt 2.0
  val lnSqrtTwoPi = 0.5 * Math.ln twoPi
  val eulerGamma = 0.57721566490153286061

  val translateBoundary = StatsInternal.translateBoundary

  fun safeExp x =
    if Real.isNan x then nan
    else if x > 709.78 then Real.posInf
    else if x < ~745.2 then 0.0
    else Math.exp x

  fun logAddExp (a : real, b : real) : real =
    if Real.isNan a orelse Real.isNan b then nan
    else if Real.== (a, Real.negInf) then b
    else if Real.== (b, Real.negInf) then a
    else if a >= b then a + Special.log1p (Math.exp (b - a))
    else b + Special.log1p (Math.exp (a - b))

  fun logDiffExp (a : real, b : real) : real =
    if Real.isNan a orelse Real.isNan b then nan
    else if Real.== (b, Real.negInf) then a
    else if a <= b then Real.negInf
    else a + Special.log1mexp (a - b)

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

  fun checkFiniteTensor (name : string, t : Tensor.f64) : RealVector.vector =
    let
      val v = Tensor.toRealVector t
      val n = RealVector.length v
      fun loop i =
        if i >= n then v
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains non-finite value")
        else loop (i + 1)
    in
      loop 0
    end

  fun checkFiniteRealVec (name : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isFinite (RealVector.sub (v, i))) then
          StatsError.fail (StatsError.NonFiniteInput, name ^ " contains non-finite value")
        else loop (i + 1)
    in
      loop 0
    end

  fun clampProb p =
    if Real.isNan p then nan
    else if p < 0.0 then 0.0
    else if p > 1.0 then 1.0
    else p

  fun randOpen01 (g : Random.gen) : real * Random.gen =
    let val (u, g') = Random.real g
    in if u > 0.0 then (u, g') else randOpen01 g' end

  fun drawStdNormal (g : Random.gen) : real * Random.gen =
    Dist.sample (Dist.Normal {mu = 0.0, sigma = 1.0}) g

  fun drawStdGamma (shape : real, g : Random.gen) : real * Random.gen =
    Dist.sample (Dist.GammaDist {shape = shape, rate = 1.0}) g

  fun isIntVal (x : real) : int option =
    if not (Real.isFinite x) orelse Real.abs x > 1.0e15 then NONE
    else
      let val k = Real.round x
      in if Real.abs (x - Real.fromInt k) <= 1.0e~12 then SOME k else NONE end

  fun safeFloorInt (x : real) : int option =
    if not (Real.isFinite x) orelse Real.abs x > 1.0e15 then NONE
    else SOME (Real.floor x)

  fun logChoose (n : int, k : int) : real =
    if k < 0 orelse k > n then Real.negInf
    else if k = 0 orelse k = n then 0.0
    else
      Special.lgamma (Real.fromInt n + 1.0)
      - Special.lgamma (Real.fromInt k + 1.0)
      - Special.lgamma (Real.fromInt (n - k) + 1.0)

  fun validateExt (d : ext_t) : unit =
    case d of
      NoncentralChiSquare {df, ncp} =>
        (checkPos ("NoncentralChiSquare.df", df); checkNonNeg ("NoncentralChiSquare.ncp", ncp))
    | NoncentralT {df, ncp} =>
        (checkPos ("NoncentralT.df", df); checkFinite ("NoncentralT.ncp", ncp))
    | NoncentralF {df1, df2, ncp} =>
        (checkPos ("NoncentralF.df1", df1); checkPos ("NoncentralF.df2", df2); checkNonNeg ("NoncentralF.ncp", ncp))
    | BetaBinomial {n, alpha, beta} =>
        (if n < 0 then StatsError.fail (StatsError.InvalidDistribution, "BetaBinomial.n must be >= 0") else ();
         checkPos ("BetaBinomial.alpha", alpha); checkPos ("BetaBinomial.beta", beta))
    | ZeroInflatedPoisson {pi0, lambda} =>
        (checkProbClosed ("ZeroInflatedPoisson.pi0", pi0); checkNonNeg ("ZeroInflatedPoisson.lambda", lambda))
    | ZeroInflatedNegBin {pi0, r, p} =>
        (checkProbClosed ("ZeroInflatedNegBin.pi0", pi0); checkPos ("ZeroInflatedNegBin.r", r); checkProbHalfOpen ("ZeroInflatedNegBin.p", p))
    | GEV {loc, scale, shape} =>
        (checkFinite ("GEV.loc", loc); checkPos ("GEV.scale", scale); checkFinite ("GEV.shape", shape))
    | GPD {loc, scale, shape} =>
        (checkFinite ("GPD.loc", loc); checkPos ("GPD.scale", scale); checkFinite ("GPD.shape", shape))
    | SkewNormal {loc, scale, alpha} =>
        (checkFinite ("SkewNormal.loc", loc); checkPos ("SkewNormal.scale", scale); checkFinite ("SkewNormal.alpha", alpha))
    | VonMises {mu, kappa} =>
        (checkFinite ("VonMises.mu", mu); checkNonNeg ("VonMises.kappa", kappa))
    | LogLogistic {alpha, beta} =>
        (checkPos ("LogLogistic.alpha", alpha); checkPos ("LogLogistic.beta", beta))
    | BetaPrime {alpha, beta} =>
        (checkPos ("BetaPrime.alpha", alpha); checkPos ("BetaPrime.beta", beta))

  fun isDiscreteExt (d : ext_t) : bool =
    case d of
      BetaBinomial _ => true
    | ZeroInflatedPoisson _ => true
    | ZeroInflatedNegBin _ => true
    | _ => false

  (* ---- Noncentral Chi-Square, Noncentral T, Noncentral F ---- *)

  fun poissonModeSum (lam : real, termAt : int -> real) : real =
    if Real.== (lam, 0.0) then termAt 0
    else
      let
        val k0 = Real.floor lam
        val maxSteps = Int.max (4000, Real.ceil (12.0 * Math.sqrt lam) + 100)
        val p0 = Math.exp (~lam + Real.fromInt k0 * Math.ln lam - Special.lgamma (Real.fromInt k0 + 1.0))
        val init = p0 * termAt k0
        fun up (k, pk, acc) =
          if k > k0 + maxSteps then acc
          else
            let
              val pk' = pk * lam / Real.fromInt k
              val tm = pk' * termAt k
              val acc' = acc + tm
            in
              if pk' <= 1.0e~16 andalso Real.abs tm <= 1.0e~16 * (Real.abs acc' + 1.0e~300) then acc'
              else up (k + 1, pk', acc')
            end
        fun down (k, pk, acc) =
          if k < 0 orelse k < k0 - maxSteps then acc
          else
            let
              val pk' = pk * Real.fromInt (k + 1) / lam
              val tm = pk' * termAt k
              val acc' = acc + tm
            in
              if pk' <= 1.0e~16 andalso Real.abs tm <= 1.0e~16 * (Real.abs acc' + 1.0e~300) then acc'
              else down (k - 1, pk', acc')
            end
      in
        down (k0 - 1, p0, up (k0 + 1, p0, init))
      end

  fun ncx2LogPdf (df : real, ncp : real, x : real) : real =
    if Real.== (ncp, 0.0) then Dist.logPdf (Dist.ChiSquare {df = df}) x
    else if x < 0.0 orelse not (Real.isFinite x) then Real.negInf
    else if Real.== (x, 0.0) then
      if df < 2.0 then Real.posInf
      else if Real.== (df, 2.0) then ~lnTwo - 0.5 * ncp
      else Real.negInf
    else
      let
        val z = Math.sqrt (ncp * x)
        val nu = 0.5 * df - 1.0
        val ie = Special.besselIe (nu, z)
      in
        if Real.isFinite ie andalso ie > 0.0 then
          let val d = Math.sqrt x - Math.sqrt ncp
          in ~lnTwo - 0.5 * d * d + 0.5 * nu * (Math.ln x - Math.ln ncp) + Math.ln ie end
        else if ncp <= 2.0e5 then
          let
            val p = poissonModeSum (0.5 * ncp, fn k =>
              Dist.pdf (Dist.ChiSquare {df = df + 2.0 * Real.fromInt k}) x)
          in
            if p <= 0.0 then Real.negInf else Math.ln p
          end
        else
          let
            val m = df + ncp
            val sd = Math.sqrt (2.0 * (df + 2.0 * ncp))
          in
            Dist.logPdf (Dist.Normal {mu = m, sigma = sd}) x
          end
      end

  fun ncx2CdfSf (df : real, ncp : real, x : real) : real * real =
    if Real.== (ncp, 0.0) then
      let val d = Dist.ChiSquare {df = df}
      in (Dist.cdf d x, Dist.sf d x) end
    else if x <= 0.0 then (0.0, 1.0)
    else if not (Real.isFinite x) then (1.0, 0.0)
    else if ncp > 2.0e5 then
      (* Sankaran (1963) Wilson-Hilferty approximation, accurate to < 1e-9 for ncp > 2e5. *)
      let
        val a1 = df + ncp
        val a2 = df + 2.0 * ncp
        val a3 = df + 3.0 * ncp
        val h = 1.0 - (2.0 * a1 * a3) / (3.0 * a2 * a2)
        val p = a2 / (a1 * a1)
        val mm = (h - 1.0) * (1.0 - 3.0 * h)
        val z =
          (Math.pow (x / a1, h) - (1.0 + h * p * (h - 1.0 - 0.5 * (2.0 - h) * mm * p)))
          / (h * Math.sqrt (2.0 * p) * (1.0 + 0.5 * mm * p))
        val stdN = Dist.Normal {mu = 0.0, sigma = 1.0}
      in
        (Dist.cdf stdN z, Dist.sf stdN z)
      end
    else if x <= df + ncp then
      let
        val c = clampProb (poissonModeSum (0.5 * ncp, fn k =>
          Dist.cdf (Dist.ChiSquare {df = df + 2.0 * Real.fromInt k}) x))
      in
        (c, 1.0 - c)
      end
    else
      let
        val s = clampProb (poissonModeSum (0.5 * ncp, fn k =>
          Dist.sf (Dist.ChiSquare {df = df + 2.0 * Real.fromInt k}) x))
      in
        (1.0 - s, s)
      end

  (* Strictly-positive shifted-log-space integral for noncentral t log-density (zero cancellation). *)
  fun nctLogPdfIntegral (df : real, ncp : real, t : real) : real =
    let
      val a = df + t * t
      val b = t * ncp
      val y0 = (b + Math.sqrt (b * b + 4.0 * a * df)) / (2.0 * a)
      val sigma = 1.0 / Math.sqrt (df / (y0 * y0) + a)
      val lo = Real.max (1.0e~15, y0 - 12.0 * sigma)
      val hi = y0 + 12.0 * sigma
      val logC = lnTwo + 0.5 * df * Math.ln (0.5 * df) - Special.lgamma (0.5 * df) - lnSqrtTwoPi
      fun logG y =
        let val diff = t * y - ncp
        in df * Math.ln y - 0.5 * df * y * y - 0.5 * diff * diff end
      val lg0 = logG y0
      val res = Integrate.quad Integrate.defaultQuadOpts (fn y =>
        safeExp (logG y - lg0), Integrate.Finite lo, Integrate.Finite hi)
    in
      if #value res <= 0.0 then Real.negInf
      else logC + lg0 + Math.ln (#value res)
    end

  (* Strictly-positive shifted-log-space integral for P(T > t) when t > 0 and ncp < 0 (zero cancellation). *)
  fun nctSfIntegralPosNeg (df : real, ncp : real, t : real) : real =
    let
      val a = df + t * t
      val b = t * ncp
      val y0 = (b + Math.sqrt (b * b + 4.0 * a * df)) / (2.0 * a)
      val sigma = 1.0 / Math.sqrt (df / (y0 * y0) + a)
      val lo = Real.max (1.0e~15, y0 - 12.0 * sigma)
      val hi = y0 + 12.0 * sigma
      val logCy = lnTwo + 0.5 * df * Math.ln (0.5 * df) - Special.lgamma (0.5 * df)
      fun logH y =
        (df - 1.0) * Math.ln y - 0.5 * df * y * y + Special.logNdtr (~(t * y - ncp))
      val lh0 = logH y0
      val res = Integrate.quad Integrate.defaultQuadOpts (fn y =>
        safeExp (logH y - lh0), Integrate.Finite lo, Integrate.Finite hi)
    in
      if #value res <= 0.0 then 0.0
      else clampProb (safeExp (logCy + lh0 + Math.ln (#value res)))
    end

  (* Strictly-positive integral for P(T <= t) when |ncp| is huge (> 1400) so series cannot overflow. *)
  fun nctCdfSfHugeNcp (df : real, ncp : real, t : real) : real * real =
    let
      val dChi = Dist.ChiSquare {df = df}
      val loChi = Real.max (1.0e~15, Dist.quantile dChi 1.0e~12)
      val hiChi = Dist.quantile dChi (1.0 - 1.0e~12)
      val lo = Math.sqrt (loChi / df)
      val hi = Math.sqrt (hiChi / df)
      val logCy = lnTwo + 0.5 * df * Math.ln (0.5 * df) - Special.lgamma (0.5 * df)
      fun fCdf y =
        safeExp (logCy + (df - 1.0) * Math.ln y - 0.5 * df * y * y + Special.logNdtr (t * y - ncp))
      fun fSf y =
        safeExp (logCy + (df - 1.0) * Math.ln y - 0.5 * df * y * y + Special.logNdtr (ncp - t * y))
      val stdN = Dist.Normal {mu = 0.0, sigma = 1.0}
      val pApprox = Dist.cdf stdN (t - ncp)
    in
      if pApprox <= 0.5 then
        let
          val c = clampProb (#value (Integrate.quad Integrate.defaultQuadOpts (fCdf, Integrate.Finite lo, Integrate.Finite hi)))
        in (c, clampProb (1.0 - c)) end
      else
        let
          val s = clampProb (#value (Integrate.quad Integrate.defaultQuadOpts (fSf, Integrate.Finite lo, Integrate.Finite hi)))
        in (clampProb (1.0 - s), s) end
    end

  fun nctLogPdfNonNeg (df : real, ncp : real, t : real) : real =
    if Real.== (t, 0.0) then
      ~0.5 * ncp * ncp
      + Special.lgamma (0.5 * (df + 1.0))
      - Special.lgamma (0.5 * df)
      - 0.5 * Math.ln (Math.pi * df)
    else if (ncp < ~4.0) orelse Real.abs ncp > 600.0 then
      nctLogPdfIntegral (df, ncp, t)
    else
      let
        val t2 = t * t
        val denom = t2 + df
        val y = t2 / denom
        val logY = Math.ln y
        val log1mY = Math.ln (df / denom)
        val fac = t / denom
        val b = 0.5 * df
        val lam = 0.5 * ncp * ncp
        fun termP k =
          safeExp ((Real.fromInt k - 0.5) * logY + b * log1mY - Special.lbeta (Real.fromInt k + 0.5, b))
        fun termQ k =
          safeExp (Real.fromInt k * logY + b * log1mY - Special.lbeta (Real.fromInt k + 1.0, b))
      in
        if Real.== (lam, 0.0) then
          let val p = fac * termP 0
          in if p <= 0.0 then Real.negInf else Math.ln p end
        else
          let
            val k0 = Real.floor lam
            val maxSteps = Int.max (4000, Real.ceil (12.0 * Math.sqrt lam) + 100)
            val lnLam = Math.ln lam
            val p0 = safeExp (~lam + Real.fromInt k0 * lnLam - Special.lgamma (Real.fromInt k0 + 1.0))
            val q0 = (ncp / sqrtTwo) * safeExp (~lam + Real.fromInt k0 * lnLam - Special.lgamma (Real.fromInt k0 + 1.5))
            val init = p0 * termP k0 + q0 * termQ k0
            fun up (k, pk, qk, acc) =
              if k > k0 + maxSteps then acc
              else
                let
                  val fk = Real.fromInt k
                  val pk' = pk * lam / fk
                  val qk' = qk * lam / (fk + 0.5)
                  val tm = pk' * termP k + qk' * termQ k
                  val acc' = acc + tm
                in
                  if Real.abs pk' + Real.abs qk' <= 1.0e~16 andalso Real.abs tm <= 1.0e~16 * (Real.abs acc' + 1.0e~300) then acc'
                  else up (k + 1, pk', qk', acc')
                end
            fun down (k, pk, qk, acc) =
              if k < 0 orelse k < k0 - maxSteps then acc
              else
                let
                  val fk = Real.fromInt k
                  val pk' = pk * (fk + 1.0) / lam
                  val qk' = qk * (fk + 1.5) / lam
                  val tm = pk' * termP k + qk' * termQ k
                  val acc' = acc + tm
                in
                  if Real.abs pk' + Real.abs qk' <= 1.0e~16 andalso Real.abs tm <= 1.0e~16 * (Real.abs acc' + 1.0e~300) then acc'
                  else down (k - 1, pk', qk', acc')
                end
            val total = down (k0 - 1, p0, q0, up (k0 + 1, p0, q0, init))
            val p = fac * total
          in
            if p <= 0.0 then nctLogPdfIntegral (df, ncp, t)
            else Math.ln p
          end
      end

  fun nctCdfSfNonNeg (df : real, ncp : real, t : real) : real * real =
    if Real.== (t, 0.0) then
      let val c = 0.5 * Special.erfc (ncp / sqrtTwo)
      in (c, clampProb (1.0 - c)) end
    else if not (Real.isFinite t) then (1.0, 0.0)
    else if ncp < ~4.0 then
      let val s = nctSfIntegralPosNeg (df, ncp, t)
      in (clampProb (1.0 - s), s) end
    else if Real.abs ncp > 600.0 then
      nctCdfSfHugeNcp (df, ncp, t)
    else
      let
        val t2 = t * t
        val y = t2 / (t2 + df)
        val b = 0.5 * df
        val lam = 0.5 * ncp * ncp
        val base = 0.5 * Special.erfc (ncp / sqrtTwo)
      in
        if Real.== (lam, 0.0) then
          let val c = clampProb (base + 0.5 * Special.regBetaI (0.5, b, y))
          in (c, clampProb (1.0 - c)) end
        else
          let
            val k0 = Real.floor lam
            val maxSteps = Int.max (4000, Real.ceil (12.0 * Math.sqrt lam) + 100)
            val lnLam = Math.ln lam
            val p0 = safeExp (~lam + Real.fromInt k0 * lnLam - Special.lgamma (Real.fromInt k0 + 1.0))
            val q0 = (ncp / sqrtTwo) * safeExp (~lam + Real.fromInt k0 * lnLam - Special.lgamma (Real.fromInt k0 + 1.5))
            val init = p0 * Special.regBetaI (Real.fromInt k0 + 0.5, b, y)
                     + q0 * Special.regBetaI (Real.fromInt k0 + 1.0, b, y)
            fun up (k, pk, qk, acc) =
              if k > k0 + maxSteps then acc
              else
                let
                  val fk = Real.fromInt k
                  val pk' = pk * lam / fk
                  val qk' = qk * lam / (fk + 0.5)
                  val tm = pk' * Special.regBetaI (fk + 0.5, b, y)
                         + qk' * Special.regBetaI (fk + 1.0, b, y)
                  val acc' = acc + tm
                in
                  if Real.abs pk' + Real.abs qk' <= 1.0e~16 andalso Real.abs tm <= 1.0e~16 then acc'
                  else up (k + 1, pk', qk', acc')
                end
            fun down (k, pk, qk, acc) =
              if k < 0 orelse k < k0 - maxSteps then acc
              else
                let
                  val fk = Real.fromInt k
                  val pk' = pk * (fk + 1.0) / lam
                  val qk' = qk * (fk + 1.5) / lam
                  val tm = pk' * Special.regBetaI (fk + 0.5, b, y)
                         + qk' * Special.regBetaI (fk + 1.0, b, y)
                  val acc' = acc + tm
                in
                  if Real.abs pk' + Real.abs qk' <= 1.0e~16 andalso Real.abs tm <= 1.0e~16 then acc'
                  else down (k - 1, pk', qk', acc')
                end
            val s = down (k0 - 1, p0, q0, up (k0 + 1, p0, q0, init))
            val c = clampProb (base + 0.5 * s)
          in
            (c, clampProb (1.0 - c))
          end
      end

  fun nctLogPdf (df : real, ncp : real, t : real) : real =
    if not (Real.isFinite t) then Real.negInf
    else if t < 0.0 then nctLogPdfNonNeg (df, ~ncp, ~t)
    else nctLogPdfNonNeg (df, ncp, t)

  fun nctCdfSf (df : real, ncp : real, t : real) : real * real =
    if Real.== (ncp, 0.0) then
      let val d = Dist.StudentT {df = df}
      in (Dist.cdf d t, Dist.sf d t) end
    else if not (Real.isFinite t) then
      if t > 0.0 then (1.0, 0.0) else (0.0, 1.0)
    else if t < 0.0 then
      let val (s, c) = nctCdfSfNonNeg (df, ~ncp, ~t)
      in (c, s) end
    else
      nctCdfSfNonNeg (df, ncp, t)

  fun ncfPdf (df1 : real, df2 : real, ncp : real, x : real) : real =
    if Real.== (ncp, 0.0) then Dist.pdf (Dist.FisherF {df1 = df1, df2 = df2}) x
    else if x < 0.0 orelse not (Real.isFinite x) then 0.0
    else if Real.== (x, 0.0) then
      if df1 < 2.0 then Real.posInf
      else if Real.== (df1, 2.0) then Math.exp (~0.5 * ncp)
      else 0.0
    else if ncp > 2.0e5 then
      let
        val cFac = (df1 + ncp) / df1
        val df1Star = ((df1 + ncp) * (df1 + ncp)) / (df1 + 2.0 * ncp)
      in
        Dist.pdf (Dist.FisherF {df1 = df1Star, df2 = df2}) (x / cFac) / cFac
      end
    else
      let
        val y = (df1 * x) / (df2 + df1 * x)
        val logY = Math.ln y
        val log1mY = Math.ln (df2 / (df2 + df1 * x))
        val fac = df1 / (df2 + df1 * x)
        val b = 0.5 * df2
      in
        fac * poissonModeSum (0.5 * ncp, fn k =>
          let val a = 0.5 * df1 + Real.fromInt k
          in safeExp ((a - 1.0) * logY + b * log1mY - Special.lbeta (a, b)) end)
      end

  fun ncfCdfSf (df1 : real, df2 : real, ncp : real, x : real) : real * real =
    if Real.== (ncp, 0.0) then
      let val d = Dist.FisherF {df1 = df1, df2 = df2}
      in (Dist.cdf d x, Dist.sf d x) end
    else if x <= 0.0 then (0.0, 1.0)
    else if not (Real.isFinite x) then (1.0, 0.0)
    else if ncp > 2.0e5 then
      let
        val cFac = (df1 + ncp) / df1
        val df1Star = ((df1 + ncp) * (df1 + ncp)) / (df1 + 2.0 * ncp)
        val dF = Dist.FisherF {df1 = df1Star, df2 = df2}
      in
        (Dist.cdf dF (x / cFac), Dist.sf dF (x / cFac))
      end
    else
      let
        val y = (df1 * x) / (df2 + df1 * x)
        val b = 0.5 * df2
        val c = clampProb (poissonModeSum (0.5 * ncp, fn k =>
          Special.regBetaI (0.5 * df1 + Real.fromInt k, b, y)))
      in
        (c, clampProb (1.0 - c))
      end

  (* ---- VonMises helpers ---- *)

  fun vonMisesCdfOnCircle (mu : real, kappa : real, x : real) : real =
    let
      val theta = x - mu
    in
      if theta <= ~Math.pi then 0.0
      else if theta >= Math.pi then 1.0
      else if Real.== (kappa, 0.0) then (theta + Math.pi) / twoPi
      else if kappa <= 50.0 then
        let
          val i0 = Special.besselIe (0.0, kappa)
          fun loop (k, acc) =
            if k > 100 then acc
            else
              let
                val fk = Real.fromInt k
                val ik = Special.besselIe (fk, kappa)
                val term = (ik / fk) * Math.sin (fk * theta)
                val acc' = acc + term
              in
                if Real.abs ik <= 1.0e~16 * i0 then acc'
                else loop (k + 1, acc')
              end
          val series = loop (1, 0.0)
        in
          clampProb (0.5 + theta / twoPi + series / (Math.pi * i0))
        end
      else
        let
          val i0 = Special.besselIe (0.0, kappa)
          val logNorm = ~(Math.ln twoPi + Math.ln i0)
          fun f t = Math.exp (kappa * (Math.cos (t - mu) - 1.0) + logNorm)
          val span = 12.0 / Math.sqrt kappa
          val loEff = Real.max (mu - Math.pi, mu - span)
          val hiEff = Real.min (mu + Math.pi, mu + span)
        in
          if x <= loEff then 0.0
          else if x >= hiEff then 1.0
          else if theta <= 0.0 then
            clampProb (#value (Integrate.quad Integrate.defaultQuadOpts
              (f, Integrate.Finite loEff, Integrate.Finite x)))
          else
            clampProb (1.0 - #value (Integrate.quad Integrate.defaultQuadOpts
              (f, Integrate.Finite x, Integrate.Finite hiEff)))
        end
    end

  fun vonMisesLinearVar (kappa : real) : real =
    if Real.== (kappa, 0.0) then Math.pi * Math.pi / 3.0
    else if kappa <= 50.0 then
      let
        val i0 = Special.besselIe (0.0, kappa)
        fun loop (k, sgn, acc) =
          if k > 100 then acc
          else
            let
              val fk = Real.fromInt k
              val ik = Special.besselIe (fk, kappa)
              val term = sgn * ik / (fk * fk)
              val acc' = acc + term
            in
              if Real.abs ik <= 1.0e~16 * i0 then acc'
              else loop (k + 1, ~sgn, acc')
            end
      in
        Real.max (0.0, Math.pi * Math.pi / 3.0 + 4.0 * loop (1, ~1.0, 0.0) / i0)
      end
    else
      let
        val i0 = Special.besselIe (0.0, kappa)
        val logNorm = ~(Math.ln twoPi + Math.ln i0)
        val span = Real.min (Math.pi, 12.0 / Math.sqrt kappa)
        fun f t = t * t * Math.exp (kappa * (Math.cos t - 1.0) + logNorm)
      in
        2.0 * #value (Integrate.quad Integrate.defaultQuadOpts
          (f, Integrate.Finite 0.0, Integrate.Finite span))
      end

  fun sampleVonMises (mu : real, kappa : real, g : Random.gen) : real * Random.gen =
    if kappa < 1.0e~6 then
      let val (u, g') = Random.real g
      in (mu - Math.pi + twoPi * u, g') end
    else
      let
        val tau = 1.0 + Math.sqrt (1.0 + 4.0 * kappa * kappa)
        val rho = (tau - Math.sqrt (2.0 * tau)) / (2.0 * kappa)
        val r = (1.0 + rho * rho) / (2.0 * rho)
        fun loop curG =
          let
            val (u1, g1) = Random.real curG
            val z = Math.cos (Math.pi * u1)
            val f = (1.0 + r * z) / (r + z)
            val c = kappa * (r - f)
            val (u2, g2) = randOpen01 g1
            val accept =
              c * (2.0 - c) - u2 > 0.0
              orelse Math.ln (c / u2) + 1.0 - c >= 0.0
          in
            if accept then
              let
                val (u3, g3) = Random.real g2
                val clamped = Real.max (~1.0, Real.min (1.0, f))
                val angle = Math.acos clamped
              in
                (mu + (if u3 > 0.5 then angle else ~angle), g3)
              end
            else
              loop g2
          end
      in
        loop g
      end

  (* ---- Discrete Extended PMFs / CDFs ---- *)

  fun extLogPmfRaw (d : ext_t, k : int) : real =
    case d of
      BetaBinomial {n, alpha, beta} =>
        if k < 0 orelse k > n then Real.negInf
        else
          logChoose (n, k)
          + Special.lbeta (Real.fromInt k + alpha, Real.fromInt (n - k) + beta)
          - Special.lbeta (alpha, beta)
    | ZeroInflatedPoisson {pi0, lambda} =>
        if k < 0 then Real.negInf
        else if k = 0 then
          let
            val a = if Real.== (pi0, 0.0) then Real.negInf else Math.ln pi0
            val b = if Real.== (pi0, 1.0) then Real.negInf else Special.log1p (~pi0) - lambda
          in
            logAddExp (a, b)
          end
        else if Real.== (pi0, 1.0) then Real.negInf
        else Special.log1p (~pi0) + Dist.logPmf (Dist.Poisson {lambda = lambda}) k
    | ZeroInflatedNegBin {pi0, r, p} =>
        if k < 0 then Real.negInf
        else if k = 0 then
          let
            val a = if Real.== (pi0, 0.0) then Real.negInf else Math.ln pi0
            val b = if Real.== (pi0, 1.0) then Real.negInf else Special.log1p (~pi0) + r * Math.ln p
          in
            logAddExp (a, b)
          end
        else if Real.== (pi0, 1.0) then Real.negInf
        else Special.log1p (~pi0) + Dist.logPmf (Dist.NegativeBinomial {r = r, p = p}) k
    | _ => StatsError.fail (StatsError.InvalidDistribution, "extLogPmf: expected a discrete extended family")

  fun extLogPmf (d : ext_t) (k : int) : real =
    translateBoundary (fn () =>
      (validateExt d; extLogPmfRaw (d, k)))

  fun extPmf (d : ext_t) (k : int) : real =
    let val lp = extLogPmf d k
    in if Real.== (lp, Real.negInf) then 0.0 else safeExp lp end

  (* ---- Continuous/Unified Extended logPdf, pdf, cdf, sf, quantile, mean, variance, sample ---- *)

  fun extLogPdf (d : ext_t) (x : real) : real =
    translateBoundary (fn () =>
      let val () = validateExt d
      in
        if Real.isNan x then nan
        else
          case d of
            NoncentralChiSquare {df, ncp} => ncx2LogPdf (df, ncp, x)
          | NoncentralT {df, ncp} => nctLogPdf (df, ncp, x)
          | NoncentralF {df1, df2, ncp} =>
              let val p = ncfPdf (df1, df2, ncp, x)
              in if p <= 0.0 then Real.negInf else if not (Real.isFinite p) then Real.posInf else Math.ln p end
          | BetaBinomial _ => (case isIntVal x of SOME k => extLogPmfRaw (d, k) | NONE => Real.negInf)
          | ZeroInflatedPoisson _ => (case isIntVal x of SOME k => extLogPmfRaw (d, k) | NONE => Real.negInf)
          | ZeroInflatedNegBin _ => (case isIntVal x of SOME k => extLogPmfRaw (d, k) | NONE => Real.negInf)
          | GEV {loc, scale, shape} =>
              if not (Real.isFinite x) then Real.negInf
              else
                let val z = (x - loc) / scale
                in
                  if Real.abs shape < 1.0e~8 then
                    let val u = ~z
                    in if u > 709.78 then Real.negInf else ~(Math.ln scale) + u - Math.exp u end
                  else
                    let val sz = shape * z
                    in
                      if 1.0 + sz <= 0.0 then Real.negInf
                      else
                        let
                          val lnt = Special.log1p sz
                          val power = ~(1.0 / shape)
                        in
                          ~(Math.ln scale) - (1.0 + 1.0 / shape) * lnt - safeExp (power * lnt)
                        end
                    end
                end
          | GPD {loc, scale, shape} =>
              if x < loc orelse not (Real.isFinite x) then Real.negInf
              else
                let val z = (x - loc) / scale
                in
                  if Real.abs shape < 1.0e~8 then ~(Math.ln scale) - z
                  else
                    let val sz = shape * z
                    in
                      if 1.0 + sz <= 0.0 then Real.negInf
                      else ~(Math.ln scale) - (1.0 + 1.0 / shape) * Special.log1p sz
                    end
                end
          | SkewNormal {loc, scale, alpha} =>
              if not (Real.isFinite x) then Real.negInf
              else
                let val z = (x - loc) / scale
                in lnTwo - Math.ln scale - lnSqrtTwoPi - 0.5 * z * z + Special.logNdtr (alpha * z) end
          | VonMises {mu, kappa} =>
              if not (Real.isFinite x) then Real.negInf
              else
                let val i0 = Special.besselIe (0.0, kappa)
                in kappa * (Math.cos (x - mu) - 1.0) - Math.ln twoPi - Math.ln i0 end
          | LogLogistic {alpha, beta} =>
              if x < 0.0 orelse not (Real.isFinite x) then Real.negInf
              else if Real.== (x, 0.0) then
                if beta < 1.0 then Real.posInf
                else if Real.== (beta, 1.0) then ~(Math.ln alpha)
                else Real.negInf
              else
                let
                  val lnr = Math.ln x - Math.ln alpha
                  val u = beta * lnr
                in
                  Math.ln beta - Math.ln alpha + (beta - 1.0) * lnr - 2.0 * Special.log1pexp u
                end
          | BetaPrime {alpha, beta} =>
              if x <= 0.0 orelse not (Real.isFinite x) then
                if Real.== (x, 0.0) andalso alpha < 1.0 then Real.posInf
                else if Real.== (x, 0.0) andalso Real.== (alpha, 1.0) then ~(Special.lbeta (alpha, beta))
                else Real.negInf
              else
                (alpha - 1.0) * Math.ln x - (alpha + beta) * Special.log1p x - Special.lbeta (alpha, beta)
      end)

  fun extPdf (d : ext_t) (x : real) : real =
    let val lp = extLogPdf d x
    in
      if Real.isNan lp then nan
      else if Real.== (lp, Real.negInf) then 0.0
      else if Real.== (lp, Real.posInf) then Real.posInf
      else safeExp lp
    end

  fun extCdfSfRaw (d : ext_t, x : real) : real * real =
    case d of
      NoncentralChiSquare {df, ncp} => ncx2CdfSf (df, ncp, x)
    | NoncentralT {df, ncp} => nctCdfSf (df, ncp, x)
    | NoncentralF {df1, df2, ncp} => ncfCdfSf (df1, df2, ncp, x)
    | BetaBinomial {n, alpha, beta} =>
        if x < 0.0 then (0.0, 1.0)
        else if x >= Real.fromInt n then (1.0, 0.0)
        else
          let
            val k = Real.floor x
            fun sumRange (i, hi, acc) =
              if i > hi then acc
              else sumRange (i + 1, hi, acc + safeExp (extLogPmfRaw (d, i)))
          in
            if k <= n div 2 then
              let val c = clampProb (sumRange (0, k, 0.0))
              in (c, 1.0 - c) end
            else
              let val s = clampProb (sumRange (k + 1, n, 0.0))
              in (1.0 - s, s) end
          end
    | ZeroInflatedPoisson {pi0, lambda} =>
        if x < 0.0 then (0.0, 1.0)
        else if x > 1.0e15 then (1.0, 0.0)
        else
          let
            val k = Real.floor x
            val s = (1.0 - pi0) * Dist.discreteSf (Dist.Poisson {lambda = lambda}) k
          in
            (clampProb (1.0 - s), clampProb s)
          end
    | ZeroInflatedNegBin {pi0, r, p} =>
        if x < 0.0 then (0.0, 1.0)
        else if x > 1.0e15 then (1.0, 0.0)
        else
          let
            val k = Real.floor x
            val s = (1.0 - pi0) * Dist.discreteSf (Dist.NegativeBinomial {r = r, p = p}) k
          in
            (clampProb (1.0 - s), clampProb s)
          end
    | GEV {loc, scale, shape} =>
        if not (Real.isFinite x) then (if x > 0.0 then (1.0, 0.0) else (0.0, 1.0))
        else
          let val z = (x - loc) / scale
          in
            if Real.abs shape < 1.0e~8 then
              let val c = Dist.cdf (Dist.Gumbel {loc = loc, scale = scale}) x
              in (c, 1.0 - c) end
            else
              let val sz = shape * z
              in
                if 1.0 + sz <= 0.0 then (if shape > 0.0 then (0.0, 1.0) else (1.0, 0.0))
                else
                  let
                    val u = safeExp (~(1.0 / shape) * Special.log1p sz)
                    val c = safeExp (~u)
                    val s = if u < 1.0e~4 then ~(Special.expm1 (~u)) else 1.0 - c
                  in
                    (clampProb c, clampProb s)
                  end
              end
          end
    | GPD {loc, scale, shape} =>
        if x <= loc then (0.0, 1.0)
        else if not (Real.isFinite x) then (1.0, 0.0)
        else
          let val z = (x - loc) / scale
          in
            if Real.abs shape < 1.0e~8 then
              let val s = safeExp (~z)
              in (clampProb (~(Special.expm1 (~z))), s) end
            else
              let val sz = shape * z
              in
                if 1.0 + sz <= 0.0 then (1.0, 0.0)
                else
                  let val s = safeExp (~(1.0 / shape) * Special.log1p sz)
                  in (clampProb (1.0 - s), clampProb s) end
              end
          end
    | SkewNormal {loc, scale, alpha} =>
        if not (Real.isFinite x) then (if x > 0.0 then (1.0, 0.0) else (0.0, 1.0))
        else
          let
            val z = (x - loc) / scale
            val phiZ = Dist.cdf (Dist.Normal {mu = 0.0, sigma = 1.0}) z
            val c = clampProb (phiZ - 2.0 * Special.owensT (z, alpha))
          in
            (c, clampProb (1.0 - c))
          end
    | VonMises {mu, kappa} =>
        let val c = vonMisesCdfOnCircle (mu, kappa, x)
        in (c, clampProb (1.0 - c)) end
    | LogLogistic {alpha, beta} =>
        if x <= 0.0 then (0.0, 1.0)
        else if not (Real.isFinite x) then (1.0, 0.0)
        else
          let
            val u = beta * (Math.ln x - Math.ln alpha)
            val c = Special.expit u
            val s = Special.expit (~u)
          in
            (c, s)
          end
    | BetaPrime {alpha, beta} =>
        if x <= 0.0 then (0.0, 1.0)
        else if not (Real.isFinite x) then (1.0, 0.0)
        else
          let
            val y = x / (1.0 + x)
            val c = Special.regBetaI (alpha, beta, y)
            val s = Special.regBetaI (beta, alpha, 1.0 / (1.0 + x))
          in
            (c, s)
          end

  fun extCdf (d : ext_t) (x : real) : real =
    translateBoundary (fn () =>
      (validateExt d; if Real.isNan x then nan else #1 (extCdfSfRaw (d, x))))

  fun extSf (d : ext_t) (x : real) : real =
    translateBoundary (fn () =>
      (validateExt d; if Real.isNan x then nan else #2 (extCdfSfRaw (d, x))))

  fun brentQuantile (cdfFn : real -> real, loInit : real, hiInit : real, loBound : real, hiBound : real, p : real) : real =
    let
      fun expandLo (l, steps) =
        if cdfFn l <= p orelse steps >= 200 then l
        else if Real.isFinite loBound then
          let val l' = 0.5 * (loBound + l)
          in if Real.abs (l' - l) <= 1.0e~15 * Real.max (1.0, Real.abs l) then loBound else expandLo (l', steps + 1) end
        else
          let val l' = l - Real.max (1.0, Real.abs l) * 2.0
          in if not (Real.isFinite l') then l else expandLo (l', steps + 1) end
      fun expandHi (h, steps) =
        if cdfFn h >= p orelse steps >= 200 then h
        else if Real.isFinite hiBound then
          let val h' = 0.5 * (h + hiBound)
          in if Real.abs (h' - h) <= 1.0e~15 * Real.max (1.0, Real.abs h) then hiBound else expandHi (h', steps + 1) end
        else
          let val h' = h + Real.max (1.0, Real.abs h) * 2.0
          in if not (Real.isFinite h') then h else expandHi (h', steps + 1) end
      val lo = expandLo (loInit, 0)
      val hi = expandHi (hiInit, 0)
      val fLo = cdfFn lo - p
      val fHi = cdfFn hi - p
    in
      if fLo >= 0.0 then lo
      else if fHi <= 0.0 then hi
      else #root (Optimize.brent {
        f = fn x => cdfFn x - p,
        a = lo,
        b = hi,
        tol = 1.0e~12,
        maxIter = 120
      })
    end

  fun extQuantile (d : ext_t) (p : real) : real =
    translateBoundary (fn () =>
      let
        val () = validateExt d
        val () = checkProbClosed ("extQuantile.p", p)
      in
        case d of
          NoncentralChiSquare {df, ncp} =>
            if Real.== (p, 0.0) then 0.0
            else if Real.== (p, 1.0) then Real.posInf
            else if Real.== (ncp, 0.0) then Dist.quantile (Dist.ChiSquare {df = df}) p
            else
              let
                val m = df + ncp
                val s = Math.sqrt (2.0 * (df + 2.0 * ncp))
                val hi0 = m + 4.0 * s + 1.0
              in
                brentQuantile (fn x => #1 (ncx2CdfSf (df, ncp, x)), 0.0, hi0, 0.0, Real.posInf, p)
              end
        | NoncentralT {df, ncp} =>
            if Real.== (p, 0.0) then Real.negInf
            else if Real.== (p, 1.0) then Real.posInf
            else if Real.== (ncp, 0.0) then Dist.quantile (Dist.StudentT {df = df}) p
            else
              brentQuantile (fn x => #1 (nctCdfSf (df, ncp, x)), ncp - 4.0, ncp + 4.0, Real.negInf, Real.posInf, p)
        | NoncentralF {df1, df2, ncp} =>
            if Real.== (p, 0.0) then 0.0
            else if Real.== (p, 1.0) then Real.posInf
            else if Real.== (ncp, 0.0) then Dist.quantile (Dist.FisherF {df1 = df1, df2 = df2}) p
            else
              brentQuantile (fn x => #1 (ncfCdfSf (df1, df2, ncp, x)), 0.0, 5.0 + ncp / df1, 0.0, Real.posInf, p)
        | BetaBinomial {n, ...} =>
            let
              fun scan (k, acc) =
                if k >= n then Real.fromInt n
                else
                  let val acc' = acc + safeExp (extLogPmfRaw (d, k))
                  in if acc' >= p then Real.fromInt k else scan (k + 1, acc') end
            in
              if p <= 0.0 then 0.0 else scan (0, 0.0)
            end
        | ZeroInflatedPoisson {pi0, lambda} =>
            if p <= pi0 orelse Real.== (lambda, 0.0) then 0.0
            else if Real.== (p, 1.0) then
              StatsError.fail (StatsError.InvalidDistribution, "ZeroInflatedPoisson quantile is infinite at p = 1.0")
            else
              let val pRem = (p - pi0) / (1.0 - pi0)
              in Real.fromInt (Dist.discreteQuantile (Dist.Poisson {lambda = lambda}) pRem) end
        | ZeroInflatedNegBin {pi0, r, p = prob} =>
            if p <= pi0 orelse Real.== (prob, 1.0) then 0.0
            else if Real.== (p, 1.0) then
              StatsError.fail (StatsError.InvalidDistribution, "ZeroInflatedNegBin quantile is infinite at p = 1.0")
            else
              let val pRem = (p - pi0) / (1.0 - pi0)
              in Real.fromInt (Dist.discreteQuantile (Dist.NegativeBinomial {r = r, p = prob}) pRem) end
        | GEV {loc, scale, shape} =>
            if Real.abs shape < 1.0e~8 then
              Dist.quantile (Dist.Gumbel {loc = loc, scale = scale}) p
            else if Real.== (p, 0.0) then
              if shape > 0.0 then loc - scale / shape else Real.negInf
            else if Real.== (p, 1.0) then
              if shape < 0.0 then loc - scale / shape else Real.posInf
            else
              let val negLp = ~(Math.ln p)
              in loc + (scale / shape) * Special.expm1 (~shape * Math.ln negLp) end
        | GPD {loc, scale, shape} =>
            if Real.== (p, 0.0) then loc
            else if Real.== (p, 1.0) then
              if shape < 0.0 then loc - scale / shape else Real.posInf
            else if Real.abs shape < 1.0e~8 then
              loc - scale * Special.log1p (~p)
            else
              loc + (scale / shape) * Special.expm1 (~shape * Special.log1p (~p))
        | SkewNormal {loc, scale, alpha} =>
            if Real.== (p, 0.0) then Real.negInf
            else if Real.== (p, 1.0) then Real.posInf
            else if Real.== (alpha, 0.0) then Dist.quantile (Dist.Normal {mu = loc, sigma = scale}) p
            else
              brentQuantile (fn x => #1 (extCdfSfRaw (d, x)), loc - 4.0 * scale, loc + 4.0 * scale, Real.negInf, Real.posInf, p)
        | VonMises {mu, kappa} =>
            if Real.== (p, 0.0) then mu - Math.pi
            else if Real.== (p, 1.0) then mu + Math.pi
            else
              brentQuantile (fn x => vonMisesCdfOnCircle (mu, kappa, x), mu - Math.pi, mu + Math.pi, mu - Math.pi, mu + Math.pi, p)
        | LogLogistic {alpha, beta} =>
            if Real.== (p, 0.0) then 0.0
            else if Real.== (p, 1.0) then Real.posInf
            else alpha * Math.exp (Special.logit p / beta)
        | BetaPrime {alpha, beta} =>
            if Real.== (p, 0.0) then 0.0
            else if Real.== (p, 1.0) then Real.posInf
            else
              let val y = Dist.quantile (Dist.BetaDist {alpha = alpha, beta = beta}) p
              in y / (1.0 - y) end
      end)

  fun extMean (d : ext_t) : real option =
    translateBoundary (fn () =>
      let val () = validateExt d
      in
        case d of
          NoncentralChiSquare {df, ncp} => SOME (df + ncp)
        | NoncentralT {df, ncp} =>
            if df > 1.0 then
              SOME (ncp * Math.sqrt (0.5 * df)
                    * Math.exp (Special.lgamma (0.5 * (df - 1.0)) - Special.lgamma (0.5 * df)))
            else NONE
        | NoncentralF {df1, df2, ncp} =>
            if df2 > 2.0 then SOME ((df2 * (df1 + ncp)) / (df1 * (df2 - 2.0)))
            else NONE
        | BetaBinomial {n, alpha, beta} =>
            SOME (Real.fromInt n * alpha / (alpha + beta))
        | ZeroInflatedPoisson {pi0, lambda} =>
            SOME ((1.0 - pi0) * lambda)
        | ZeroInflatedNegBin {pi0, r, p} =>
            SOME ((1.0 - pi0) * r * (1.0 - p) / p)
        | GEV {loc, scale, shape} =>
            if Real.abs shape < 1.0e~4 then
              SOME (loc + scale * (eulerGamma + shape * (0.9890559953279725 + shape * (0.9074790760808863 + shape * (0.9817280868344 + shape * 0.9819950689031451)))))
            else if shape < 1.0 then
              SOME (loc + scale * (Special.gamma (1.0 - shape) - 1.0) / shape)
            else NONE
        | GPD {loc, scale, shape} =>
            if shape < 1.0 then SOME (loc + scale / (1.0 - shape))
            else NONE
        | SkewNormal {loc, scale, alpha} =>
            let val delta = alpha / Math.sqrt (1.0 + alpha * alpha)
            in SOME (loc + scale * delta * Math.sqrt (2.0 / Math.pi)) end
        | VonMises {mu, ...} => SOME mu
        | LogLogistic {alpha, beta} =>
            if beta > 1.0 then
              let val pb = Math.pi / beta
              in SOME (alpha * pb / Math.sin pb) end
            else NONE
        | BetaPrime {alpha, beta} =>
            if beta > 1.0 then SOME (alpha / (beta - 1.0)) else NONE
      end)

  fun extVariance (d : ext_t) : real option =
    translateBoundary (fn () =>
      let val () = validateExt d
      in
        case d of
          NoncentralChiSquare {df, ncp} => SOME (2.0 * (df + 2.0 * ncp))
        | NoncentralT {df, ncp} =>
            if df > 2.0 then
              let val m = Option.valOf (extMean d)
              in SOME (df * (1.0 + ncp * ncp) / (df - 2.0) - m * m) end
            else NONE
        | NoncentralF {df1, df2, ncp} =>
            if df2 > 4.0 then
              let
                val num = (df1 + ncp) * (df1 + ncp) + (df1 + 2.0 * ncp) * (df2 - 2.0)
                val den = (df2 - 2.0) * (df2 - 2.0) * (df2 - 4.0)
              in
                SOME (2.0 * (df2 / df1) * (df2 / df1) * num / den)
              end
            else NONE
        | BetaBinomial {n, alpha, beta} =>
            let
              val fnN = Real.fromInt n
              val ab = alpha + beta
            in
              SOME ((fnN * alpha * beta * (ab + fnN)) / (ab * ab * (ab + 1.0)))
            end
        | ZeroInflatedPoisson {pi0, lambda} =>
            SOME ((1.0 - pi0) * lambda * (1.0 + pi0 * lambda))
        | ZeroInflatedNegBin {pi0, r, p} =>
            let
              val mNb = r * (1.0 - p) / p
              val vNb = mNb / p
            in
              SOME ((1.0 - pi0) * (vNb + pi0 * mNb * mNb))
            end
        | GEV {scale, shape, ...} =>
            if Real.abs shape < 1.0e~4 then
              SOME (scale * scale * (1.6449340668482262 + shape * (4.303077228549152 + shape * (11.71833917721888 + shape * (26.53141916464012 + shape * 57.67611285960973)))))
            else if shape < 0.5 then
              let
                val g1 = Special.gamma (1.0 - shape)
                val g2 = Special.gamma (1.0 - 2.0 * shape)
              in
                SOME (scale * scale * (g2 - g1 * g1) / (shape * shape))
              end
            else NONE
        | GPD {scale, shape, ...} =>
            if shape < 0.5 then
              let val omx = 1.0 - shape
              in SOME (scale * scale / (omx * omx * (1.0 - 2.0 * shape))) end
            else NONE
        | SkewNormal {scale, alpha, ...} =>
            let val delta = alpha / Math.sqrt (1.0 + alpha * alpha)
            in SOME (scale * scale * (1.0 - 2.0 * delta * delta / Math.pi)) end
        | VonMises {kappa, ...} => SOME (vonMisesLinearVar kappa)
        | LogLogistic {alpha, beta} =>
            if beta > 2.0 then
              let
                val pb = Math.pi / beta
              in
                if pb < 1.0e~4 then
                  let val pb2 = pb * pb
                  in SOME (alpha * alpha * pb2 * (1.0 / 3.0 + pb2 * (7.0 / 30.0 + pb2 * (31.0 / 252.0)))) end
                else
                  let
                    val b1 = pb / Math.sin pb
                    val b2 = (2.0 * pb) / Math.sin (2.0 * pb)
                  in
                    SOME (alpha * alpha * (b2 - b1 * b1))
                  end
              end
            else NONE
        | BetaPrime {alpha, beta} =>
            if beta > 2.0 then
              let val bm1 = beta - 1.0
              in SOME ((alpha * (alpha + bm1)) / ((beta - 2.0) * bm1 * bm1)) end
            else NONE
      end)

  fun sampleExtValidated (d : ext_t) (g : Random.gen) : real * Random.gen =
    case d of
      NoncentralChiSquare {df, ncp} =>
        if Real.== (ncp, 0.0) then Dist.sample (Dist.ChiSquare {df = df}) g
        else if df > 1.0 then
          let
            val (z, g1) = drawStdNormal g
            val (v, g2) = Dist.sample (Dist.ChiSquare {df = df - 1.0}) g1
            val s = z + Math.sqrt ncp
          in
            (s * s + v, g2)
          end
        else
          let
            val (k, g1) = Dist.sampleDiscrete (Dist.Poisson {lambda = 0.5 * ncp}) g
          in
            Dist.sample (Dist.ChiSquare {df = df + 2.0 * Real.fromInt k}) g1
          end
    | NoncentralT {df, ncp} =>
        let
          val (z, g1) = drawStdNormal g
          val (v, g2) = Dist.sample (Dist.ChiSquare {df = df}) g1
        in
          ((z + ncp) / Math.sqrt (v / df), g2)
        end
    | NoncentralF {df1, df2, ncp} =>
        let
          val (x, g1) = sampleExtValidated (NoncentralChiSquare {df = df1, ncp = ncp}) g
          val (y, g2) = Dist.sample (Dist.ChiSquare {df = df2}) g1
        in
          ((x / df1) / (y / df2), g2)
        end
    | BetaBinomial {n, alpha, beta} =>
        let
          val (prob, g1) = Dist.sample (Dist.BetaDist {alpha = alpha, beta = beta}) g
          val (k, g2) = Dist.sampleDiscrete (Dist.Binomial {n = n, p = prob}) g1
        in
          (Real.fromInt k, g2)
        end
    | ZeroInflatedPoisson {pi0, lambda} =>
        let val (u, g1) = Random.real g
        in
          if u < pi0 then (0.0, g1)
          else
            let val (k, g2) = Dist.sampleDiscrete (Dist.Poisson {lambda = lambda}) g1
            in (Real.fromInt k, g2) end
        end
    | ZeroInflatedNegBin {pi0, r, p} =>
        let val (u, g1) = Random.real g
        in
          if u < pi0 then (0.0, g1)
          else
            let val (k, g2) = Dist.sampleDiscrete (Dist.NegativeBinomial {r = r, p = p}) g1
            in (Real.fromInt k, g2) end
        end
    | GEV {loc, scale, shape} =>
        let
          val (u, g') = randOpen01 g
          val e = ~(Math.ln u)
        in
          if Real.abs shape < 1.0e~8 then
            (loc - scale * Math.ln e, g')
          else
            (loc + (scale / shape) * Special.expm1 (~shape * Math.ln e), g')
        end
    | GPD {loc, scale, shape} =>
        let
          val (u, g') = randOpen01 g
        in
          if Real.abs shape < 1.0e~8 then
            (loc - scale * Math.ln u, g')
          else
            (loc + (scale / shape) * Special.expm1 (~shape * Math.ln u), g')
        end
    | SkewNormal {loc, scale, alpha} =>
        let
          val (z0, g1) = drawStdNormal g
          val (z1, g2) = drawStdNormal g1
          val delta = alpha / Math.sqrt (1.0 + alpha * alpha)
          val x = delta * Real.abs z0 + Math.sqrt (1.0 - delta * delta) * z1
        in
          (loc + scale * x, g2)
        end
    | VonMises {mu, kappa} => sampleVonMises (mu, kappa, g)
    | LogLogistic {alpha, beta} =>
        let val (u, g') = randOpen01 g
        in (alpha * Math.exp (Special.logit u / beta), g') end
    | BetaPrime {alpha, beta} =>
        let
          val (g1, gen1) = drawStdGamma (alpha, g)
          val (g2, gen2) = drawStdGamma (beta, gen1)
        in
          (g1 / g2, gen2)
        end

  fun extSample (d : ext_t) (g : Random.gen) : real * Random.gen =
    translateBoundary (fn () => (validateExt d; sampleExtValidated d g))

  fun extSampleN (d : ext_t) (n : int, g : Random.gen) : RealVector.vector * Random.gen =
    translateBoundary (fn () =>
      let
        val () = validateExt d
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidConfig, "extSampleN: count must be >= 0")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "extSampleN: count exceeds maxSamples")
          else ()
        val arr = RealArray.array (n, 0.0)
        fun loop (i, curG) =
          if i >= n then curG
          else
            let val (x, nextG) = sampleExtValidated d curG
            in RealArray.update (arr, i, x); loop (i + 1, nextG) end
        val finalG = loop (0, g)
      in
        (RealArray.vector arr, finalG)
      end)

  (* ---- Unified uni_t helpers ---- *)

  fun uniLogPdf (u : uni_t) (x : real) : real =
    case u of
      BaseContinuous d => Dist.logPdf d x
    | BaseDiscrete d =>
        (case isIntVal x of SOME k => Dist.logPmf d k | NONE => Real.negInf)
    | ExtDist d => extLogPdf d x

  fun uniPdf (u : uni_t) (x : real) : real =
    let val lp = uniLogPdf u x
    in
      if Real.isNan lp then nan
      else if Real.== (lp, Real.negInf) then 0.0
      else if Real.== (lp, Real.posInf) then Real.posInf
      else safeExp lp
    end

  fun uniCdf (u : uni_t) (x : real) : real =
    case u of
      BaseContinuous d => Dist.cdf d x
    | BaseDiscrete d =>
        if Real.isNan x then nan
        else if x < ~1.0e15 then 0.0
        else if x > 1.0e15 then 1.0
        else Dist.discreteCdf d (Real.floor x)
    | ExtDist d => extCdf d x

  fun uniSf (u : uni_t) (x : real) : real =
    case u of
      BaseContinuous d => Dist.sf d x
    | BaseDiscrete d =>
        if Real.isNan x then nan
        else if x < ~1.0e15 then 1.0
        else if x > 1.0e15 then 0.0
        else Dist.discreteSf d (Real.floor x)
    | ExtDist d => extSf d x

  fun uniLogCdf (u : uni_t) (x : real) : real =
    case u of
      BaseContinuous d => Dist.logCdf d x
    | BaseDiscrete d =>
        if Real.isNan x then nan
        else if x < ~1.0e15 then Real.negInf
        else if x > 1.0e15 then 0.0
        else Dist.discreteLogCdf d (Real.floor x)
    | ExtDist d =>
        let val c = extCdf d x
        in if c <= 0.0 then Real.negInf else Math.ln c end

  fun uniLogSf (u : uni_t) (x : real) : real =
    case u of
      BaseContinuous d => Dist.logSf d x
    | BaseDiscrete d =>
        if Real.isNan x then nan
        else if x < ~1.0e15 then 0.0
        else if x > 1.0e15 then Real.negInf
        else Dist.discreteLogSf d (Real.floor x)
    | ExtDist d =>
        let val s = extSf d x
        in if s <= 0.0 then Real.negInf else Math.ln s end

  fun uniQuantile (u : uni_t) (p : real) : real =
    case u of
      BaseContinuous d => Dist.quantile d p
    | BaseDiscrete d => Real.fromInt (Dist.discreteQuantile d p)
    | ExtDist d => extQuantile d p

  fun uniMean (u : uni_t) : real option =
    case u of
      BaseContinuous d => Dist.mean d
    | BaseDiscrete d => SOME (Dist.discreteMean d)
    | ExtDist d => extMean d

  fun uniVariance (u : uni_t) : real option =
    case u of
      BaseContinuous d => Dist.variance d
    | BaseDiscrete d => SOME (Dist.discreteVariance d)
    | ExtDist d => extVariance d

  fun uniSample (u : uni_t) (g : Random.gen) : real * Random.gen =
    case u of
      BaseContinuous d => Dist.sample d g
    | BaseDiscrete d =>
        let val (k, g') = Dist.sampleDiscrete d g
        in (Real.fromInt k, g') end
    | ExtDist d => extSample d g

  fun validateUni (u : uni_t) : unit =
    case u of
      BaseContinuous d => ignore (Dist.cdf d 0.0)
    | BaseDiscrete d => ignore (Dist.discreteCdf d 0)
    | ExtDist d => validateExt d

  fun isDiscreteUni (u : uni_t) : bool =
    case u of
      BaseContinuous _ => false
    | BaseDiscrete _ => true
    | ExtDist d => isDiscreteExt d

  fun discreteRange (u : uni_t) : int * int option =
    case u of
      BaseDiscrete d =>
        (case d of
          Dist.Bernoulli _ => (0, SOME 1)
        | Dist.Binomial {n, ...} => (0, SOME n)
        | Dist.Poisson _ => (0, NONE)
        | Dist.Geometric _ => (0, NONE)
        | Dist.NegativeBinomial _ => (0, NONE)
        | Dist.Hypergeometric {popN, succK, drawsN} =>
            (Int.max (0, drawsN + succK - popN), SOME (Int.min (drawsN, succK)))
        | Dist.DiscreteUniform {lo, hi} => (lo, SOME hi)
        | Dist.Categorical {probs} => (0, SOME (Vector.length probs - 1)))
    | ExtDist d =>
        (case d of
          BetaBinomial {n, ...} => (0, SOME n)
        | ZeroInflatedPoisson _ => (0, NONE)
        | ZeroInflatedNegBin _ => (0, NONE)
        | _ => (0, NONE))
    | BaseContinuous _ => (0, NONE)

  (* ---- Distribution Combinators: Truncated, Censored, Mixture ---- *)

  fun logIntervalMass (dist : uni_t, a : real, b : real) : real =
    if a >= b then Real.negInf
    else if Real.== (a, Real.negInf) andalso Real.== (b, Real.posInf) then 0.0
    else if Real.== (a, Real.negInf) then uniLogCdf dist b
    else if Real.== (b, Real.posInf) then uniLogSf dist a
    else
      let
        val logFb = uniLogCdf dist b
        val logSa = uniLogSf dist a
      in
        if logFb <= ~lnTwo then
          logDiffExp (logFb, uniLogCdf dist a)
        else if logSa <= ~lnTwo then
          logDiffExp (logSa, uniLogSf dist b)
        else
          let
            val logFa = uniLogCdf dist a
            val logSb = uniLogSf dist b
            val tailSum = safeExp logFa + safeExp logSb
          in
            if tailSum < 0.5 then Special.log1p (~tailSum)
            else logDiffExp (logFb, logFa)
          end
      end

  type trunc_bounds = {
    lo : real,
    hi : real,
    effLo : real,
    fLo : real,
    mass : real,
    logMass : real
  }

  fun validateTruncBounds (dist : uni_t, lower : real option, upper : real option) : trunc_bounds =
    let
      val () = validateUni dist
      val lo = Option.getOpt (lower, Real.negInf)
      val hi = Option.getOpt (upper, Real.posInf)
      val () =
        if Real.isNan lo orelse Real.isNan hi then
          StatsError.fail (StatsError.InvalidDistribution, "bounds must not be NaN")
        else if (isSome lower andalso not (Real.isFinite lo))
                orelse (isSome upper andalso not (Real.isFinite hi)) then
          StatsError.fail (StatsError.InvalidDistribution, "explicit bound must be finite")
        else if lo >= hi then
          StatsError.fail (StatsError.InvalidDistribution, "lower bound must be strictly < upper bound")
        else ()
      val effLo =
        if Real.== (lo, Real.negInf) then Real.negInf
        else if isDiscreteUni dist then
          if Real.abs lo > 1.0e15 then lo - 1.0
          else Real.fromInt (Real.ceil lo - 1)
        else lo
      val logMass = logIntervalMass (dist, effLo, hi)
      val () =
        if not (Real.isFinite logMass) then
          StatsError.fail (StatsError.InvalidDistribution, "truncated interval has zero probability mass")
        else ()
      val fLo =
        if Real.== (effLo, Real.negInf) then 0.0
        else safeExp (uniLogCdf dist effLo)
      val mass = safeExp logMass
    in
      {lo = lo, hi = hi, effLo = effLo, fLo = fLo, mass = mass, logMass = logMass}
    end

  fun validateBounds (dist : uni_t, lower : real option, upper : real option, isTrunc : bool) : real * real * real * real =
    if isTrunc then
      let val {lo, hi, fLo, mass, ...} = validateTruncBounds (dist, lower, upper)
      in (lo, hi, fLo, mass) end
    else
      let
        val () = validateUni dist
        val lo = Option.getOpt (lower, Real.negInf)
        val hi = Option.getOpt (upper, Real.posInf)
        val () =
          if Real.isNan lo orelse Real.isNan hi then
            StatsError.fail (StatsError.InvalidDistribution, "bounds must not be NaN")
          else if (isSome lower andalso not (Real.isFinite lo))
                  orelse (isSome upper andalso not (Real.isFinite hi)) then
            StatsError.fail (StatsError.InvalidDistribution, "explicit bound must be finite")
          else if lo >= hi then
            StatsError.fail (StatsError.InvalidDistribution, "lower bound must be strictly < upper bound")
          else ()
        val fLo = if Real.== (lo, Real.negInf) then 0.0 else uniCdf dist lo
        val fHi = if Real.== (hi, Real.posInf) then 1.0 else uniCdf dist hi
      in
        (lo, hi, fLo, fHi - fLo)
      end

  fun validateMixture (weights : real vector, components : uni_t vector) : real vector =
    let
      val n = Vector.length weights
      val () =
        if n = 0 then StatsError.fail (StatsError.EmptyData, "Mixture requires at least one component")
        else if n <> Vector.length components then
          StatsError.fail (StatsError.ShapeMismatch, "Mixture weights and components length mismatch")
        else ()
      fun sumLoop (i, acc) =
        if i >= n then acc
        else
          let val w = Vector.sub (weights, i)
          in
            if not (Real.isFinite w) orelse w < 0.0 then
              StatsError.fail (StatsError.InvalidDistribution, "Mixture weights must be finite and >= 0")
            else (
              validateUni (Vector.sub (components, i));
              sumLoop (i + 1, acc + w)
            )
          end
      val total = sumLoop (0, 0.0)
      val () =
        if not (Real.isFinite total) orelse total <= 0.0 then
          StatsError.fail (StatsError.InvalidDistribution, "Mixture weights must sum to > 0")
        else ()
    in
      Vector.map (fn w => w / total) weights
    end

  fun truncLogPdf {dist, lower, upper} (x : real) : real =
    translateBoundary (fn () =>
      let
        val {lo, hi, logMass, ...} = validateTruncBounds (dist, lower, upper)
      in
        if Real.isNan x then nan
        else if x < lo orelse x > hi then Real.negInf
        else uniLogPdf dist x - logMass
      end)

  fun truncPdf spec x = safeExp (truncLogPdf spec x)

  fun truncCdf {dist, lower, upper} (x : real) : real =
    translateBoundary (fn () =>
      let val {lo, hi, effLo, logMass, ...} = validateTruncBounds (dist, lower, upper)
      in
        if Real.isNan x then nan
        else if x < lo then 0.0
        else if x >= hi then 1.0
        else
          let val lm = logIntervalMass (dist, effLo, x)
          in
            if Real.== (lm, Real.negInf) then 0.0
            else clampProb (safeExp (lm - logMass))
          end
      end)

  fun truncSf {dist, lower, upper} (x : real) : real =
    translateBoundary (fn () =>
      let val {lo, hi, logMass, ...} = validateTruncBounds (dist, lower, upper)
      in
        if Real.isNan x then nan
        else if x < lo then 1.0
        else if x >= hi then 0.0
        else
          let
            val xEff =
              if isDiscreteUni dist then
                (case safeFloorInt x of SOME k => Real.fromInt k | NONE => x)
              else x
            val lm = logIntervalMass (dist, xEff, hi)
          in
            if Real.== (lm, Real.negInf) then 0.0
            else clampProb (safeExp (lm - logMass))
          end
      end)

  fun truncQuantileTail (dist : uni_t, lo : real, hi : real, effLo : real, logMass : real, p : real) : real =
    if isDiscreteUni dist then
      let
        val kLo = if Real.isFinite lo then Real.ceil lo else #1 (discreteRange dist)
        fun cdfAt k =
          let val lm = logIntervalMass (dist, effLo, Real.fromInt k)
          in if Real.== (lm, Real.negInf) then 0.0 else clampProb (safeExp (lm - logMass)) end
        val kHi =
          if Real.isFinite hi then Real.floor hi
          else
            let
              fun grow step =
                let val k = kLo + step
                in if cdfAt k >= p then k else grow (step * 2) end
            in
              grow 1
            end
        fun bsearch (a, b) =
          if a >= b then Real.fromInt a
          else
            let val mid = a + (b - a) div 2
            in if cdfAt mid >= p then bsearch (a, mid) else bsearch (mid + 1, b) end
      in
        bsearch (kLo, kHi)
      end
    else
      let
        val useSf = p > 0.5
        val targetLog = (if useSf then Special.log1p (~p) else Math.ln p) + logMass
        fun f x =
          if useSf then
            let val lm = logIntervalMass (dist, x, hi)
            in if Real.== (lm, Real.negInf) then 1.0e100 else targetLog - lm end
          else
            let val lm = logIntervalMass (dist, effLo, x)
            in if Real.== (lm, Real.negInf) then ~1.0e100 else lm - targetLog end
        val a0 =
          if Real.isFinite lo andalso Real.isFinite hi then
            let
              fun shrink (eps, k) =
                if k <= 0 orelse f (lo + eps) < 0.0 then lo + eps
                else shrink (eps * 0.25, k - 1)
            in shrink (1.0e~6 * (hi - lo), 40) end
          else if Real.isFinite lo then
            let
              fun shrink (eps, k) =
                if k <= 0 orelse f (lo + eps) < 0.0 then lo + eps
                else shrink (eps * 0.25, k - 1)
            in shrink (1.0e~6, 40) end
          else
            let
              fun expand (step, k) =
                if k <= 0 orelse f (hi - step) <= 0.0 then hi - step
                else expand (step * 2.0, k - 1)
            in expand (1.0, 80) end
        val b0 =
          if Real.isFinite lo andalso Real.isFinite hi then
            let
              fun shrink (eps, k) =
                if k <= 0 orelse f (hi - eps) > 0.0 then hi - eps
                else shrink (eps * 0.25, k - 1)
            in shrink (1.0e~6 * (hi - lo), 40) end
          else if Real.isFinite hi then
            let
              fun shrink (eps, k) =
                if k <= 0 orelse f (hi - eps) > 0.0 then hi - eps
                else shrink (eps * 0.25, k - 1)
            in shrink (1.0e~6, 40) end
          else
            let
              fun expand (step, k) =
                if k <= 0 orelse f (lo + step) >= 0.0 then lo + step
                else expand (step * 2.0, k - 1)
            in expand (1.0, 80) end
      in
        if f a0 >= 0.0 then a0
        else if f b0 <= 0.0 then b0
        else
          #root (Optimize.brent {
            f = f,
            a = a0,
            b = b0,
            tol = 1.0e~12,
            maxIter = 120
          })
      end

  fun truncQuantile {dist, lower, upper} (p : real) : real =
    translateBoundary (fn () =>
      let
        val {lo, hi, effLo, fLo, mass, logMass} = validateTruncBounds (dist, lower, upper)
        val () = checkProbClosed ("truncQuantile.p", p)
      in
        if Real.== (p, 0.0) then
          if Real.isFinite lo then lo else uniQuantile dist 0.0
        else if Real.== (p, 1.0) then
          if Real.isFinite hi then hi else uniQuantile dist 1.0
        else if mass >= 1.0e~6 then
          let
            val targetP = clampProb (fLo + p * mass)
            val q = uniQuantile dist targetP
          in
            Real.max (lo, Real.min (hi, q))
          end
        else
          Real.max (lo, Real.min (hi, truncQuantileTail (dist, lo, hi, effLo, logMass, p)))
      end)

  fun truncSample {dist, lower, upper} (g : Random.gen) : real * Random.gen =
    translateBoundary (fn () =>
      let
        val {lo, hi, effLo, fLo, mass, logMass} = validateTruncBounds (dist, lower, upper)
      in
        if mass >= 0.1 then
          let
            fun rejLoop (iters, curG) =
              if iters >= 500 then
                let val (u, g') = Random.real curG
                in (Real.max (lo, Real.min (hi, uniQuantile dist (clampProb (fLo + u * mass)))), g') end
              else
                let val (x, nextG) = uniSample dist curG
                in if x >= lo andalso x <= hi then (x, nextG) else rejLoop (iters + 1, nextG) end
          in
            rejLoop (0, g)
          end
        else if mass >= 1.0e~6 then
          let val (u, g') = Random.real g
          in (Real.max (lo, Real.min (hi, uniQuantile dist (clampProb (fLo + u * mass)))), g') end
        else
          let val (u, g') = Random.real g
          in (Real.max (lo, Real.min (hi, truncQuantileTail (dist, lo, hi, effLo, logMass, u))), g') end
      end)

  fun truncSampleN spec (n : int, g : Random.gen) : RealVector.vector * Random.gen =
    translateBoundary (fn () =>
      let
        val () = ignore (validateBounds (#dist spec, #lower spec, #upper spec, true))
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidConfig, "truncSampleN: count must be >= 0")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "truncSampleN: count exceeds maxSamples")
          else ()
        val arr = RealArray.array (n, 0.0)
        fun loop (i, curG) =
          if i >= n then curG
          else
            let val (x, nextG) = truncSample spec curG
            in RealArray.update (arr, i, x); loop (i + 1, nextG) end
        val finalG = loop (0, g)
      in
        (RealArray.vector arr, finalG)
      end)

  fun censorLogPdf {dist, lower, upper} (x : real) : real =
    translateBoundary (fn () =>
      let val (lo, hi, _, _) = validateBounds (dist, lower, upper, false)
      in
        if Real.isNan x then nan
        else if x < lo orelse x > hi then Real.negInf
        else if Real.isFinite lo andalso Real.== (x, lo) then uniLogCdf dist lo
        else if Real.isFinite hi andalso Real.== (x, hi) then
          if isDiscreteUni dist then
            let
              val k = Real.ceil hi
              val sPrev = uniSf dist (Real.fromInt (k - 1))
            in if sPrev <= 0.0 then Real.negInf else Math.ln sPrev end
          else uniLogSf dist hi
        else uniLogPdf dist x
      end)

  fun censorPdf spec x = safeExp (censorLogPdf spec x)

  fun censorCdf {dist, lower, upper} (x : real) : real =
    translateBoundary (fn () =>
      let val (lo, hi, _, _) = validateBounds (dist, lower, upper, false)
      in
        if Real.isNan x then nan
        else if x < lo then 0.0
        else if x >= hi then 1.0
        else uniCdf dist x
      end)

  fun censorSf spec x =
    let val c = censorCdf spec x
    in if Real.isNan c then nan else clampProb (1.0 - c) end

  fun censorSample {dist, lower, upper} (g : Random.gen) : real * Random.gen =
    translateBoundary (fn () =>
      let
        val (lo, hi, _, _) = validateBounds (dist, lower, upper, false)
        val (x, g') = uniSample dist g
      in
        (Real.max (lo, Real.min (hi, x)), g')
      end)

  fun censorSampleN spec (n : int, g : Random.gen) : RealVector.vector * Random.gen =
    translateBoundary (fn () =>
      let
        val (lo, hi, _, _) = validateBounds (#dist spec, #lower spec, #upper spec, false)
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidConfig, "censorSampleN: count must be >= 0")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "censorSampleN: count exceeds maxSamples")
          else ()
        val arr = RealArray.array (n, 0.0)
        fun loop (i, curG) =
          if i >= n then curG
          else
            let val (x, nextG) = uniSample (#dist spec) curG
            in RealArray.update (arr, i, Real.max (lo, Real.min (hi, x))); loop (i + 1, nextG) end
        val finalG = loop (0, g)
      in
        (RealArray.vector arr, finalG)
      end)

  fun mixtureLogPdf {weights, components} (x : real) : real =
    translateBoundary (fn () =>
      let
        val wNorm = validateMixture (weights, components)
        val n = Vector.length wNorm
      in
        if Real.isNan x then nan
        else
          let
            fun loop (i, acc) =
              if i >= n then acc
              else
                let
                  val w = Vector.sub (wNorm, i)
                  val lp =
                    if Real.== (w, 0.0) then Real.negInf
                    else Math.ln w + uniLogPdf (Vector.sub (components, i)) x
                in
                  loop (i + 1, logAddExp (acc, lp))
                end
          in
            loop (0, Real.negInf)
          end
      end)

  fun mixturePdf spec x = safeExp (mixtureLogPdf spec x)

  fun mixtureCdf {weights, components} (x : real) : real =
    translateBoundary (fn () =>
      let
        val wNorm = validateMixture (weights, components)
        val n = Vector.length wNorm
      in
        if Real.isNan x then nan
        else
          let
            fun loop (i, acc) =
              if i >= n then acc
              else
                let val w = Vector.sub (wNorm, i)
                in loop (i + 1, acc + w * uniCdf (Vector.sub (components, i)) x) end
          in
            clampProb (loop (0, 0.0))
          end
      end)

  fun mixtureSf spec x =
    let val c = mixtureCdf spec x
    in if Real.isNan c then nan else clampProb (1.0 - c) end

  fun mixtureQuantile (spec as {weights, components}) (p : real) : real =
    translateBoundary (fn () =>
      let
        val wNorm = validateMixture (weights, components)
        val () = checkProbClosed ("mixtureQuantile.p", p)
        val n = Vector.length wNorm
        fun minMaxQ (i, loMin, hiMax) =
          if i >= n then (loMin, hiMax)
          else if Real.== (Vector.sub (wNorm, i), 0.0) then minMaxQ (i + 1, loMin, hiMax)
          else
            let
              val c = Vector.sub (components, i)
              val ql = uniQuantile c (if Real.== (p, 0.0) then 0.0 else Real.max (1.0e~6, p * 0.5))
              val qh = uniQuantile c (if Real.== (p, 1.0) then 1.0 else Real.min (1.0 - 1.0e~6, 0.5 + 0.5 * p))
            in
              minMaxQ (i + 1, Real.min (loMin, ql), Real.max (hiMax, qh))
            end
      in
        if Real.== (p, 0.0) then #1 (minMaxQ (0, Real.posInf, Real.negInf))
        else if Real.== (p, 1.0) then #2 (minMaxQ (0, Real.posInf, Real.negInf))
        else
          let
            val (lo0, hi0) = minMaxQ (0, Real.posInf, Real.negInf)
            val lo = if Real.isFinite lo0 then lo0 else ~10.0
            val hi = if Real.isFinite hi0 then hi0 else 10.0
            val cdfFn = fn x => mixtureCdf spec x
          in
            brentQuantile (cdfFn, lo, if hi > lo then hi else lo + 1.0, Real.negInf, Real.posInf, p)
          end
      end)

  fun mixtureMean {weights, components} : real option =
    translateBoundary (fn () =>
      let
        val wNorm = validateMixture (weights, components)
        val n = Vector.length wNorm
        fun loop (i, acc) =
          if i >= n then SOME acc
          else
            let val w = Vector.sub (wNorm, i)
            in
              if Real.== (w, 0.0) then loop (i + 1, acc)
              else
                case uniMean (Vector.sub (components, i)) of
                  NONE => NONE
                | SOME m => loop (i + 1, acc + w * m)
            end
      in
        loop (0, 0.0)
      end)

  fun mixtureVariance (spec as {weights, components}) : real option =
    translateBoundary (fn () =>
      let val wNorm = validateMixture (weights, components)
      in
        case mixtureMean spec of
          NONE => NONE
        | SOME mixM =>
            let
              val n = Vector.length wNorm
              fun loop (i, acc) =
                if i >= n then SOME (Real.max (0.0, acc - mixM * mixM))
                else
                  let val w = Vector.sub (wNorm, i)
                  in
                    if Real.== (w, 0.0) then loop (i + 1, acc)
                    else
                      case (uniMean (Vector.sub (components, i)), uniVariance (Vector.sub (components, i))) of
                        (SOME m, SOME v) => loop (i + 1, acc + w * (v + m * m))
                      | _ => NONE
                  end
            in
              loop (0, 0.0)
            end
      end)

  fun mixtureSample {weights, components} (g : Random.gen) : real * Random.gen =
    translateBoundary (fn () =>
      let
        val wNorm = validateMixture (weights, components)
        val (k, g1) = Dist.sampleDiscrete (Dist.Categorical {probs = wNorm}) g
      in
        uniSample (Vector.sub (components, k)) g1
      end)

  fun mixtureSampleN spec (n : int, g : Random.gen) : RealVector.vector * Random.gen =
    translateBoundary (fn () =>
      let
        val wNorm = validateMixture (#weights spec, #components spec)
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidConfig, "mixtureSampleN: count must be >= 0")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "mixtureSampleN: count exceeds maxSamples")
          else ()
        val arr = RealArray.array (n, 0.0)
        fun loop (i, curG) =
          if i >= n then curG
          else
            let
              val (k, g1) = Dist.sampleDiscrete (Dist.Categorical {probs = wNorm}) curG
              val (x, g2) = uniSample (Vector.sub (#components spec, k)) g1
            in
              RealArray.update (arr, i, x);
              loop (i + 1, g2)
            end
        val finalG = loop (0, g)
      in
        (RealArray.vector arr, finalG)
      end)

  fun combPdf c x =
    case c of
      Truncated s => truncPdf s x
    | Censored s => censorPdf s x
    | Mixture s => mixturePdf s x

  fun combLogPdf c x =
    case c of
      Truncated s => truncLogPdf s x
    | Censored s => censorLogPdf s x
    | Mixture s => mixtureLogPdf s x

  fun combCdf c x =
    case c of
      Truncated s => truncCdf s x
    | Censored s => censorCdf s x
    | Mixture s => mixtureCdf s x

  fun combSf c x =
    case c of
      Truncated s => truncSf s x
    | Censored s => censorSf s x
    | Mixture s => mixtureSf s x

  fun combQuantile c p =
    case c of
      Truncated s => truncQuantile s p
    | Censored s =>
        translateBoundary (fn () =>
          let
            val (lo, hi, _, _) = validateBounds (#dist s, #lower s, #upper s, false)
            val () = checkProbClosed ("combQuantile.p", p)
          in
            if Real.== (p, 0.0) then
              if Real.isFinite lo then lo else uniQuantile (#dist s) 0.0
            else if Real.== (p, 1.0) then
              if Real.isFinite hi then hi else uniQuantile (#dist s) 1.0
            else
              let val q = uniQuantile (#dist s) p
              in Real.max (lo, Real.min (hi, q)) end
          end)
    | Mixture s => mixtureQuantile s p

  fun combMean c =
    case c of
      Mixture s => mixtureMean s
    | Truncated {dist, lower, upper} =>
        translateBoundary (fn () =>
          let
            val (lo, hi, _, _) = validateBounds (dist, lower, upper, true)
            val bLo = if Real.isFinite lo then Integrate.Finite lo else Integrate.NegInf
            val bHi = if Real.isFinite hi then Integrate.Finite hi else Integrate.PosInf
          in
            if isDiscreteUni dist then NONE
            else
              let
                val res = Integrate.quad Integrate.defaultQuadOpts (fn x =>
                  let val p = truncPdf {dist = dist, lower = lower, upper = upper} x
                  in if p <= 0.0 then 0.0 else x * p end, bLo, bHi)
              in
                if #converged res then SOME (#value res) else NONE
              end
          end)
    | Censored {dist, lower, upper} =>
        translateBoundary (fn () =>
          let
            val (lo, hi, _, _) = validateBounds (dist, lower, upper, false)
            val bLo = if Real.isFinite lo then Integrate.Finite lo else Integrate.NegInf
            val bHi = if Real.isFinite hi then Integrate.Finite hi else Integrate.PosInf
          in
            if isDiscreteUni dist then NONE
            else
              let
                val res = Integrate.quad Integrate.defaultQuadOpts (fn x =>
                  let val p = uniPdf dist x
                  in if p <= 0.0 then 0.0 else x * p end, bLo, bHi)
                val atomLo = if Real.isFinite lo then lo * uniCdf dist lo else 0.0
                val atomHi = if Real.isFinite hi then hi * uniSf dist hi else 0.0
              in
                if #converged res then SOME (atomLo + #value res + atomHi) else NONE
              end
          end)

  fun combVariance c =
    case c of
      Mixture s => mixtureVariance s
    | Truncated {dist, lower, upper} =>
        (case combMean c of
          NONE => NONE
        | SOME m =>
            translateBoundary (fn () =>
              let
                val (lo, hi, _, _) = validateBounds (dist, lower, upper, true)
                val bLo = if Real.isFinite lo then Integrate.Finite lo else Integrate.NegInf
                val bHi = if Real.isFinite hi then Integrate.Finite hi else Integrate.PosInf
                val res = Integrate.quad Integrate.defaultQuadOpts (fn x =>
                  let val p = truncPdf {dist = dist, lower = lower, upper = upper} x
                  in if p <= 0.0 then 0.0 else (x - m) * (x - m) * p end, bLo, bHi)
              in
                if #converged res then SOME (Real.max (0.0, #value res)) else NONE
              end))
    | Censored {dist, lower, upper} =>
        (case combMean c of
          NONE => NONE
        | SOME m =>
            translateBoundary (fn () =>
              let
                val (lo, hi, _, _) = validateBounds (dist, lower, upper, false)
                val bLo = if Real.isFinite lo then Integrate.Finite lo else Integrate.NegInf
                val bHi = if Real.isFinite hi then Integrate.Finite hi else Integrate.PosInf
              in
                if isDiscreteUni dist then NONE
                else
                  let
                    val res = Integrate.quad Integrate.defaultQuadOpts (fn x =>
                      let val p = uniPdf dist x
                      in if p <= 0.0 then 0.0 else (x - m) * (x - m) * p end, bLo, bHi)
                    val atomLo = if Real.isFinite lo then (lo - m) * (lo - m) * uniCdf dist lo else 0.0
                    val atomHi = if Real.isFinite hi then (hi - m) * (hi - m) * uniSf dist hi else 0.0
                  in
                    if #converged res then SOME (Real.max (0.0, atomLo + #value res + atomHi)) else NONE
                  end
              end))

  fun combSample c g =
    case c of
      Truncated s => truncSample s g
    | Censored s => censorSample s g
    | Mixture s => mixtureSample s g

  fun combSampleN c arg =
    case c of
      Truncated s => truncSampleN s arg
    | Censored s => censorSampleN s arg
    | Mixture s => mixtureSampleN s arg

  (* ---- Information Theory: Entropy & KL Divergence ---- *)

  fun supportBounds (u : uni_t) : Integrate.bound * Integrate.bound =
    case u of
      BaseContinuous d =>
        (case d of
          Dist.Uniform {a, b} => (Integrate.Finite a, Integrate.Finite b)
        | Dist.BetaDist _ => (Integrate.Finite 0.0, Integrate.Finite 1.0)
        | Dist.Pareto {scale, ...} => (Integrate.Finite scale, Integrate.PosInf)
        | Dist.ChiSquare _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | Dist.FisherF _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | Dist.Exponential _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | Dist.GammaDist _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | Dist.LogNormal _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | Dist.Weibull _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | Dist.HalfNormal _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | Dist.HalfCauchy _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | Dist.HalfStudentT _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | Dist.InverseGamma _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | Dist.InverseGaussian _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | _ => (Integrate.NegInf, Integrate.PosInf))
    | ExtDist d =>
        (case d of
          NoncentralChiSquare _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | NoncentralF _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | LogLogistic _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | BetaPrime _ => (Integrate.Finite 0.0, Integrate.PosInf)
        | GPD {loc, scale, shape} =>
            if shape < 0.0 then (Integrate.Finite loc, Integrate.Finite (loc - scale / shape))
            else (Integrate.Finite loc, Integrate.PosInf)
        | GEV {loc, scale, shape} =>
            if shape > 1.0e~8 then (Integrate.Finite (loc - scale / shape), Integrate.PosInf)
            else if shape < ~1.0e~8 then (Integrate.NegInf, Integrate.Finite (loc - scale / shape))
            else (Integrate.NegInf, Integrate.PosInf)
        | VonMises {mu, ...} => (Integrate.Finite (mu - Math.pi), Integrate.Finite (mu + Math.pi))
        | _ => (Integrate.NegInf, Integrate.PosInf))
    | BaseDiscrete _ => (Integrate.Finite 0.0, Integrate.PosInf)

  fun entropyDiscrete (u : uni_t) : real =
    let val (lo, hiOpt) = discreteRange u
    in
      case hiOpt of
        SOME hi =>
          let
            fun loop (k, acc) =
              if k > hi then acc
              else
                let val lp = uniLogPdf u (Real.fromInt k)
                in
                  if Real.== (lp, Real.negInf) then loop (k + 1, acc)
                  else loop (k + 1, acc - safeExp lp * lp)
                end
          in
            loop (lo, 0.0)
          end
      | NONE =>
          let
            val hiStop = Real.round (uniQuantile u (1.0 - 1.0e~12))
            val cap = Int.min (lo + 100000, Int.max (lo + 50, hiStop))
            fun loop (k, acc) =
              if k > cap then acc
              else
                let val lp = uniLogPdf u (Real.fromInt k)
                in
                  if Real.== (lp, Real.negInf) then loop (k + 1, acc)
                  else
                    let val p = safeExp lp
                    in loop (k + 1, acc - p * lp) end
                end
          in
            loop (lo, 0.0)
          end
    end

  fun entropy (u : uni_t) : real =
    translateBoundary (fn () =>
      let val () = validateUni u
      in
        if isDiscreteUni u then entropyDiscrete u
        else
          case u of
            BaseContinuous d =>
              (case d of
                Dist.Normal {sigma, ...} => 0.5 * Math.ln (twoPi * Math.e * sigma * sigma)
              | Dist.Uniform {a, b} => Math.ln (b - a)
              | Dist.Exponential {rate} => 1.0 - Math.ln rate
              | Dist.GammaDist {shape, rate} =>
                  shape - Math.ln rate + Special.lgamma shape + (1.0 - shape) * Special.digamma shape
              | Dist.BetaDist {alpha, beta} =>
                  Special.lbeta (alpha, beta)
                  - (alpha - 1.0) * Special.digamma alpha
                  - (beta - 1.0) * Special.digamma beta
                  + (alpha + beta - 2.0) * Special.digamma (alpha + beta)
              | Dist.LogNormal {muLog, sigmaLog} =>
                  muLog + 0.5 * Math.ln (twoPi * Math.e * sigmaLog * sigmaLog)
              | Dist.Weibull {shape, scale} =>
                  eulerGamma * (1.0 - 1.0 / shape) + Math.ln (scale / shape) + 1.0
              | Dist.StudentT {df} =>
                  0.5 * (df + 1.0) * (Special.digamma (0.5 * (df + 1.0)) - Special.digamma (0.5 * df))
                  + Math.ln (Math.sqrt df) + Special.lbeta (0.5 * df, 0.5)
              | Dist.ChiSquare {df} =>
                  let val k2 = 0.5 * df
                  in k2 + lnTwo + Special.lgamma k2 + (1.0 - k2) * Special.digamma k2 end
              | Dist.Cauchy {scale, ...} => Math.ln (4.0 * Math.pi * scale)
              | Dist.Laplace {scale, ...} => 1.0 + Math.ln (2.0 * scale)
              | Dist.Logistic {scale, ...} => Math.ln scale + 2.0
              | Dist.Pareto {scale, shape} => Math.ln (scale / shape) + 1.0 + 1.0 / shape
              | Dist.HalfNormal {sigma} => 0.5 * Math.ln (0.5 * Math.pi * Math.e * sigma * sigma)
              | Dist.HalfCauchy {scale} => Math.ln (2.0 * Math.pi * scale)
              | Dist.InverseGamma {shape, scale} =>
                  shape + Math.ln scale + Special.lgamma shape - (1.0 + shape) * Special.digamma shape
              | Dist.Gumbel {scale, ...} => Math.ln scale + eulerGamma + 1.0
              | _ =>
                  let
                    val (bLo, bHi) = supportBounds u
                    val res = Integrate.quad Integrate.defaultQuadOpts (fn x =>
                      let val lp = Dist.logPdf d x
                      in if Real.== (lp, Real.negInf) orelse not (Real.isFinite lp) then 0.0
                         else ~(safeExp lp * lp) end, bLo, bHi)
                  in
                    #value res
                  end)
          | ExtDist _ =>
              let
                val (bLo, bHi) = supportBounds u
                val res = Integrate.quad Integrate.defaultQuadOpts (fn x =>
                  let val lp = uniLogPdf u x
                  in if Real.== (lp, Real.negInf) orelse not (Real.isFinite lp) then 0.0
                     else ~(safeExp lp * lp) end, bLo, bHi)
              in
                #value res
              end
          | BaseDiscrete _ => entropyDiscrete u
      end)

  fun klDivergence (p : uni_t, q : uni_t) : real =
    translateBoundary (fn () =>
      let
        val () = validateUni p
        val () = validateUni q
        val dp = isDiscreteUni p
        val dq = isDiscreteUni q
        val () =
          if dp <> dq then
            StatsError.fail (StatsError.InvalidDistribution, "klDivergence cannot mix continuous and discrete distributions")
          else ()
      in
        if dp then
          let val (lo, hiOpt) = discreteRange p
          in
            case hiOpt of
              SOME hi =>
                let
                  fun loop (k, acc) =
                    if k > hi then acc
                    else
                      let
                        val fk = Real.fromInt k
                        val lpp = uniLogPdf p fk
                      in
                        if Real.== (lpp, Real.negInf) then loop (k + 1, acc)
                        else
                          let val lpq = uniLogPdf q fk
                          in
                            if Real.== (lpq, Real.negInf) then Real.posInf
                            else loop (k + 1, acc + safeExp lpp * (lpp - lpq))
                          end
                      end
                in
                  Real.max (0.0, loop (lo, 0.0))
                end
            | NONE =>
                let
                  val hiStop = Real.round (uniQuantile p (1.0 - 1.0e~12))
                  val cap = Int.min (lo + 100000, Int.max (lo + 50, hiStop))
                  fun loop (k, acc) =
                    if k > cap then acc
                    else
                      let
                        val fk = Real.fromInt k
                        val lpp = uniLogPdf p fk
                      in
                        if Real.== (lpp, Real.negInf) then loop (k + 1, acc)
                        else
                          let val lpq = uniLogPdf q fk
                          in
                            if Real.== (lpq, Real.negInf) then Real.posInf
                            else loop (k + 1, acc + safeExp lpp * (lpp - lpq))
                          end
                      end
                in
                  Real.max (0.0, loop (lo, 0.0))
                end
          end
        else
          case (p, q) of
            (BaseContinuous (Dist.Normal {mu = m1, sigma = s1}),
             BaseContinuous (Dist.Normal {mu = m2, sigma = s2})) =>
              let val dm = m1 - m2
              in Math.ln (s2 / s1) + (s1 * s1 + dm * dm) / (2.0 * s2 * s2) - 0.5 end
          | (BaseContinuous (Dist.Exponential {rate = r1}),
             BaseContinuous (Dist.Exponential {rate = r2})) =>
              Math.ln (r1 / r2) + r2 / r1 - 1.0
          | (BaseContinuous (Dist.GammaDist {shape = a1, rate = b1}),
             BaseContinuous (Dist.GammaDist {shape = a2, rate = b2})) =>
              (a1 - a2) * Special.digamma a1
              - Special.lgamma a1 + Special.lgamma a2
              + a2 * Math.ln (b1 / b2)
              + a1 * (b2 - b1) / b1
          | (BaseContinuous (Dist.BetaDist {alpha = a1, beta = b1}),
             BaseContinuous (Dist.BetaDist {alpha = a2, beta = b2})) =>
              Special.lbeta (a2, b2) - Special.lbeta (a1, b1)
              + (a1 - a2) * Special.digamma a1
              + (b1 - b2) * Special.digamma b1
              + (a2 - a1 + b2 - b1) * Special.digamma (a1 + b1)
          | _ =>
              let
                val (bLo, bHi) = supportBounds p
                val res = Integrate.quad Integrate.defaultQuadOpts (fn x =>
                  let val lpp = uniLogPdf p x
                  in
                    if Real.== (lpp, Real.negInf) orelse not (Real.isFinite lpp) then 0.0
                    else
                      let val lpq = uniLogPdf q x
                      in
                        if Real.== (lpq, Real.negInf) then
                          StatsError.fail (StatsError.InvalidDistribution, "klDivergence: support of P not contained in support of Q")
                        else safeExp lpp * (lpp - lpq)
                      end
                  end, bLo, bHi)
              in
                Real.max (0.0, #value res)
              end
      end)

  (* ---- Parametric Fitting: MoM and MLE ---- *)

  fun sampleStats (xs : RealVector.vector) : {n : int, mean : real, m2 : real, min : real, max : real} =
    let
      val n = RealVector.length xs
      val () =
        if n = 0 then StatsError.fail (StatsError.EmptyData, "sample vector is empty")
        else checkFiniteRealVec ("sample", xs)
      fun loop (i, mean, m2, mn, mx) =
        if i >= n then {n = n, mean = mean, m2 = m2, min = mn, max = mx}
        else
          let
            val x = RealVector.sub (xs, i)
            val k = Real.fromInt (i + 1)
            val d1 = x - mean
            val mean' = mean + d1 / k
            val d2 = x - mean'
          in
            loop (i + 1, mean', m2 + d1 * d2, Real.min (mn, x), Real.max (mx, x))
          end
      val x0 = RealVector.sub (xs, 0)
    in
      loop (1, x0, 0.0, x0, x0)
    end

  fun requirePositiveData (xs : RealVector.vector) : unit =
    let
      val n = RealVector.length xs
      fun loop i =
        if i >= n then ()
        else if RealVector.sub (xs, i) <= 0.0 then
          StatsError.fail (StatsError.InvalidInput, "distribution requires strictly positive observations")
        else loop (i + 1)
    in
      loop 0
    end

  fun requireUnitData (xs : RealVector.vector) : unit =
    let
      val n = RealVector.length xs
      fun loop i =
        if i >= n then ()
        else
          let val x = RealVector.sub (xs, i)
          in
            if x <= 0.0 orelse x >= 1.0 then
              StatsError.fail (StatsError.InvalidInput, "Beta distribution requires observations in (0, 1)")
            else loop (i + 1)
          end
    in
      loop 0
    end

  fun momFit (family : string) (xs : RealVector.vector) =
    translateBoundary (fn () =>
      let
        val fam = String.map Char.toLower family
        val {n, mean, m2, min = xMin, max = xMax} = sampleStats xs
        val varPop = m2 / Real.fromInt n
        val sdPop = Math.sqrt varPop
        val varUnbiased = if n > 1 then m2 / Real.fromInt (n - 1) else varPop
      in
        case fam of
          "normal" =>
            if sdPop <= 0.0 then StatsError.fail (StatsError.InvalidInput, "normal fit requires positive variance")
            else {dist = Dist.Normal {mu = mean, sigma = sdPop}, params = Vector.fromList [mean, sdPop]}
        | "uniform" =>
            if xMin >= xMax then StatsError.fail (StatsError.InvalidInput, "uniform fit requires non-constant data")
            else
              let
                val half = Math.sqrt (3.0 * varPop)
                val a = mean - half
                val b = mean + half
              in
                {dist = Dist.Uniform {a = a, b = b}, params = Vector.fromList [a, b]}
              end
        | "exponential" =>
            (requirePositiveData xs;
             let val rate = 1.0 / mean
             in {dist = Dist.Exponential {rate = rate}, params = Vector.fromList [rate]} end)
        | "gamma" =>
            (requirePositiveData xs;
             if varPop <= 0.0 then StatsError.fail (StatsError.InvalidInput, "gamma fit requires positive variance")
             else
               let
                 val shape = (mean * mean) / varUnbiased
                 val rate = mean / varUnbiased
               in
                 {dist = Dist.GammaDist {shape = shape, rate = rate}, params = Vector.fromList [shape, rate]}
               end)
        | "beta" =>
            (requireUnitData xs;
             if varPop <= 0.0 then StatsError.fail (StatsError.InvalidInput, "beta fit requires positive variance")
             else
               let
                 val common = mean * (1.0 - mean) / varUnbiased - 1.0
                 val () =
                   if common <= 0.0 then
                     StatsError.fail (StatsError.InvalidInput, "beta MoM parameters non-positive")
                   else ()
                 val a = mean * common
                 val b = (1.0 - mean) * common
               in
                 {dist = Dist.BetaDist {alpha = a, beta = b}, params = Vector.fromList [a, b]}
               end)
        | "lognormal" =>
            (requirePositiveData xs;
             if varPop <= 0.0 then StatsError.fail (StatsError.InvalidInput, "lognormal fit requires positive variance")
             else
               let
                 val s2 = Special.log1p (varPop / (mean * mean))
                 val muLog = Math.ln mean - 0.5 * s2
                 val sigLog = Math.sqrt s2
               in
                 {dist = Dist.LogNormal {muLog = muLog, sigmaLog = sigLog}, params = Vector.fromList [muLog, sigLog]}
               end)
        | "laplace" =>
            if sdPop <= 0.0 then StatsError.fail (StatsError.InvalidInput, "laplace fit requires positive variance")
            else
              let val b = sdPop / sqrtTwo
              in {dist = Dist.Laplace {loc = mean, scale = b}, params = Vector.fromList [mean, b]} end
        | "logistic" =>
            if sdPop <= 0.0 then StatsError.fail (StatsError.InvalidInput, "logistic fit requires positive variance")
            else
              let val s = sdPop * Math.sqrt 3.0 / Math.pi
              in {dist = Dist.Logistic {loc = mean, scale = s}, params = Vector.fromList [mean, s]} end
        | "pareto" =>
            (requirePositiveData xs;
             if mean <= xMin then StatsError.fail (StatsError.InvalidInput, "pareto fit requires mean > min")
             else
               let val alpha = mean / (mean - xMin)
               in {dist = Dist.Pareto {scale = xMin, shape = alpha}, params = Vector.fromList [xMin, alpha]} end)
        | "gumbel" =>
            if sdPop <= 0.0 then StatsError.fail (StatsError.InvalidInput, "gumbel fit requires positive variance")
            else
              let
                val beta = sdPop * Math.sqrt 6.0 / Math.pi
                val mu = mean - eulerGamma * beta
              in
                {dist = Dist.Gumbel {loc = mu, scale = beta}, params = Vector.fromList [mu, beta]}
              end
        | "inverse_gamma" =>
            (requirePositiveData xs;
             if varPop <= 0.0 then StatsError.fail (StatsError.InvalidInput, "inverse_gamma fit requires positive variance")
             else
               let
                 val alpha = (mean * mean) / varUnbiased + 2.0
                 val beta = mean * (alpha - 1.0)
               in
                 {dist = Dist.InverseGamma {shape = alpha, scale = beta}, params = Vector.fromList [alpha, beta]}
               end)
        | "inverse_gaussian" =>
            (requirePositiveData xs;
             if varPop <= 0.0 then StatsError.fail (StatsError.InvalidInput, "inverse_gaussian fit requires positive variance")
             else
               let val lam = (mean * mean * mean) / varUnbiased
               in {dist = Dist.InverseGaussian {mu = mean, lambda = lam}, params = Vector.fromList [mean, lam]} end)
        | "student_t" =>
            if varUnbiased <= 1.0 then
              StatsError.fail (StatsError.InvalidInput, "student_t MoM requires sample variance > 1")
            else
              let val df = (2.0 * varUnbiased) / (varUnbiased - 1.0)
              in {dist = Dist.StudentT {df = df}, params = Vector.fromList [df]} end
        | _ => StatsError.fail (StatsError.InvalidConfig, "unsupported distribution family for momFit: " ^ family)
      end)

  fun numHessianInvSe (nll : real vector -> real, theta : real vector) : real vector =
    let
      val d = Vector.length theta
      fun evalNll v = (nll v) handle StatsError.Error _ => nan
      val f0 = evalNll theta
      val hs = Vector.tabulate (d, fn j =>
        let val tj = Vector.sub (theta, j)
        in
          if tj > 0.0 then Real.min (1.0e~4 * Real.max (1.0e~4, tj), 0.1 * tj)
          else 1.0e~4 * Real.max (1.0, Real.abs tj)
        end)
      fun shift1 (j, delta) =
        Vector.tabulate (d, fn i => if i = j then Vector.sub (theta, i) + delta else Vector.sub (theta, i))
      fun shift2 (j, dj, k, dk) =
        Vector.tabulate (d, fn i =>
          if i = j then Vector.sub (theta, i) + dj
          else if i = k then Vector.sub (theta, i) + dk
          else Vector.sub (theta, i))
      val hMat = RealArray.array (d * d, 0.0)
      fun fillDiag j =
        if j >= d then ()
        else
          let
            val h = Vector.sub (hs, j)
            val d2 = (evalNll (shift1 (j, h)) - 2.0 * f0 + evalNll (shift1 (j, ~h))) / (h * h)
          in
            RealArray.update (hMat, j * d + j, d2);
            fillDiag (j + 1)
          end
      fun fillOff (j, k) =
        if j >= d then ()
        else if k >= d then fillOff (j + 1, j + 2)
        else
          let
            val hj = Vector.sub (hs, j)
            val hk = Vector.sub (hs, k)
            val fpp = evalNll (shift2 (j, hj, k, hk))
            val fpm = evalNll (shift2 (j, hj, k, ~hk))
            val fmp = evalNll (shift2 (j, ~hj, k, hk))
            val fmm = evalNll (shift2 (j, ~hj, k, ~hk))
            val d2 = (fpp - fpm - fmp + fmm) / (4.0 * hj * hk)
          in
            RealArray.update (hMat, j * d + k, d2);
            RealArray.update (hMat, k * d + j, d2);
            fillOff (j, k + 1)
          end
      val () = (fillDiag 0; fillOff (0, 1))
    in
      if d = 1 then
        let val h00 = RealArray.sub (hMat, 0)
        in Vector.fromList [if Real.isFinite h00 andalso h00 > 0.0 then 1.0 / Math.sqrt h00 else nan] end
      else if d = 2 then
        let
          val h00 = RealArray.sub (hMat, 0)
          val h01 = RealArray.sub (hMat, 1)
          val h11 = RealArray.sub (hMat, 3)
          val det = h00 * h11 - h01 * h01
        in
          if Real.isFinite det andalso det > 0.0 andalso h00 > 0.0 andalso h11 > 0.0 then
            Vector.fromList [Math.sqrt (h11 / det), Math.sqrt (h00 / det)]
          else
            Vector.fromList [
              if Real.isFinite h00 andalso h00 > 0.0 then 1.0 / Math.sqrt h00 else nan,
              if Real.isFinite h11 andalso h11 > 0.0 then 1.0 / Math.sqrt h11 else nan
            ]
        end
      else
        let
          val inv = Lapack.inv (Tensor.fromRealVector ([d, d], RealArray.vector hMat))
          val iv = Tensor.toRealVector inv
        in
          Vector.tabulate (d, fn j =>
            let val v = RealVector.sub (iv, j * d + j)
            in if Real.isFinite v andalso v > 0.0 then Math.sqrt v else nan end)
        end
        handle _ =>
          Vector.tabulate (d, fn j =>
            let val hjj = RealArray.sub (hMat, j * d + j)
            in if Real.isFinite hjj andalso hjj > 0.0 then 1.0 / Math.sqrt hjj else nan end)
    end

  fun clampedExp (u : real) : real =
    Math.exp (Real.max (~50.0, Real.min (50.0, u)))

  fun fdGrad (f : RealVector.vector -> real, x : RealVector.vector) : RealVector.vector =
    let
      val d = RealVector.length x
      val arr = RealArray.array (d, 0.0)
      fun loop j =
        if j >= d then ()
        else
          let
            val xj = RealVector.sub (x, j)
            val h = 1.0e~6 * Real.max (1.0, Real.abs xj)
            val xp = RealVector.tabulate (d, fn i => if i = j then xj + h else RealVector.sub (x, i))
            val xm = RealVector.tabulate (d, fn i => if i = j then xj - h else RealVector.sub (x, i))
          in
            RealArray.update (arr, j, (f xp - f xm) / (2.0 * h));
            loop (j + 1)
          end
      val () = loop 0
    in
      RealArray.vector arr
    end

  fun sumLogPdf (mkDist : real vector -> Dist.t, xs : RealVector.vector, params : real vector) : real =
    let
      val d = mkDist params
      val n = RealVector.length xs
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + Dist.logPdf d (RealVector.sub (xs, i)))
    in
      loop (0, 0.0)
    end

  fun optimizeMle (mkDist : real vector -> Dist.t, init : real vector, toParams : real vector -> real vector,
                   xs : RealVector.vector, n : int) =
    let
      fun rvToBoxed (rv : RealVector.vector) : real vector =
        Vector.tabulate (RealVector.length rv, fn i => RealVector.sub (rv, i))
      fun boxedToRv (v : real vector) : RealVector.vector =
        RealVector.tabulate (Vector.length v, fn i => Vector.sub (v, i))
      fun nllUnc (u : RealVector.vector) : real =
        let
          val p = toParams (rvToBoxed u)
          val d = mkDist p
          fun loop (i, acc) =
            if i >= n then acc
            else loop (i + 1, acc + Dist.logPdf d (RealVector.sub (xs, i)))
          val ll = loop (0, 0.0)
        in
          if Real.isFinite ll then ~ll else 1.0e100
        end
        handle StatsError.Error _ => 1.0e100
      val opt = Optimize.lbfgs {
        objective = nllUnc,
        grad = fn u => fdGrad (nllUnc, u),
        initial = boxedToRv init,
        historySize = 8,
        gradTol = 1.0e~9,
        stepTol = 1.0e~12,
        maxIter = 200
      }
      val pHat = toParams (rvToBoxed (#params opt))
      val dHat = mkDist pHat
      val ll = ~( #objective opt )
      val k = Vector.length pHat
      val fk = Real.fromInt k
      val fnN = Real.fromInt n
      fun nllParams p = ~(sumLogPdf (mkDist, xs, p))
      val se = numHessianInvSe (nllParams, pHat)
    in
      {
        dist = dHat,
        params = pHat,
        se = se,
        logLik = ll,
        aic = 2.0 * fk - 2.0 * ll,
        bic = fk * Math.ln fnN - 2.0 * ll,
        converged = #converged opt
      }
    end

  fun mleFit (family : string) (xs : RealVector.vector) =
    translateBoundary (fn () =>
      let
        val fam = String.map Char.toLower family
        val {n, mean, m2, min = xMin, max = xMax} = sampleStats xs
        val fnN = Real.fromInt n
        val varPop = m2 / fnN
        val sdPop = Math.sqrt varPop
      in
        case fam of
          "normal" =>
            if sdPop <= 0.0 then StatsError.fail (StatsError.InvalidInput, "normal MLE requires positive variance")
            else
              let
                val d = Dist.Normal {mu = mean, sigma = sdPop}
                val ll = sumLogPdf (fn _ => d, xs, Vector.fromList [])
                val seMu = sdPop / Math.sqrt fnN
                val seSig = sdPop / Math.sqrt (2.0 * fnN)
              in
                {dist = d, params = Vector.fromList [mean, sdPop], se = Vector.fromList [seMu, seSig],
                 logLik = ll, aic = 4.0 - 2.0 * ll, bic = 2.0 * Math.ln fnN - 2.0 * ll, converged = true}
              end
        | "exponential" =>
            (requirePositiveData xs;
             let
               val rate = 1.0 / mean
               val d = Dist.Exponential {rate = rate}
               val ll = sumLogPdf (fn _ => d, xs, Vector.fromList [])
               val seR = rate / Math.sqrt fnN
             in
               {dist = d, params = Vector.fromList [rate], se = Vector.fromList [seR],
                logLik = ll, aic = 2.0 - 2.0 * ll, bic = Math.ln fnN - 2.0 * ll, converged = true}
             end)
        | "uniform" =>
            if xMin >= xMax then StatsError.fail (StatsError.InvalidInput, "uniform MLE requires non-constant data")
            else
              let
                val d = Dist.Uniform {a = xMin, b = xMax}
                val ll = sumLogPdf (fn _ => d, xs, Vector.fromList [])
              in
                {dist = d, params = Vector.fromList [xMin, xMax], se = Vector.fromList [0.0, 0.0],
                 logLik = ll, aic = 4.0 - 2.0 * ll, bic = 2.0 * Math.ln fnN - 2.0 * ll, converged = true}
              end
        | "lognormal" =>
            (requirePositiveData xs;
             let
               val logs = RealVector.map Math.ln xs
               val {mean = lm, m2 = lm2, ...} = sampleStats logs
               val lsd = Math.sqrt (lm2 / fnN)
               val () = if lsd <= 0.0 then StatsError.fail (StatsError.InvalidInput, "lognormal MLE requires non-constant data") else ()
               val d = Dist.LogNormal {muLog = lm, sigmaLog = lsd}
               val ll = sumLogPdf (fn _ => d, xs, Vector.fromList [])
             in
               {dist = d, params = Vector.fromList [lm, lsd],
                se = Vector.fromList [lsd / Math.sqrt fnN, lsd / Math.sqrt (2.0 * fnN)],
                logLik = ll, aic = 4.0 - 2.0 * ll, bic = 2.0 * Math.ln fnN - 2.0 * ll, converged = true}
             end)
        | "pareto" =>
            (requirePositiveData xs;
             let
               val sumLnRatio = RealVector.foldl (fn (x, acc) => acc + Math.ln (x / xMin)) 0.0 xs
               val () = if sumLnRatio <= 0.0 then StatsError.fail (StatsError.InvalidInput, "pareto MLE requires non-constant data") else ()
               val shape = fnN / sumLnRatio
               val d = Dist.Pareto {scale = xMin, shape = shape}
               val ll = sumLogPdf (fn _ => d, xs, Vector.fromList [])
             in
               {dist = d, params = Vector.fromList [xMin, shape],
                se = Vector.fromList [0.0, shape / Math.sqrt fnN],
                logLik = ll, aic = 4.0 - 2.0 * ll, bic = 2.0 * Math.ln fnN - 2.0 * ll, converged = true}
             end)
        | "inverse_gaussian" =>
            (requirePositiveData xs;
             let
               val sumDiff = RealVector.foldl (fn (x, acc) => acc + (1.0 / x - 1.0 / mean)) 0.0 xs
               val () = if sumDiff <= 0.0 then StatsError.fail (StatsError.InvalidInput, "inverse_gaussian MLE requires non-constant data") else ()
               val lam = fnN / sumDiff
               val d = Dist.InverseGaussian {mu = mean, lambda = lam}
               val ll = sumLogPdf (fn _ => d, xs, Vector.fromList [])
             in
               {dist = d, params = Vector.fromList [mean, lam],
                se = Vector.fromList [Math.sqrt ((mean * mean * mean) / (fnN * lam)), lam * Math.sqrt (2.0 / fnN)],
                logLik = ll, aic = 4.0 - 2.0 * ll, bic = 2.0 * Math.ln fnN - 2.0 * ll, converged = true}
             end)
        | "gamma" =>
            (requirePositiveData xs;
             let
               val init = #params (momFit "gamma" xs)
               val initUnc = Vector.map Math.ln init
             in
               optimizeMle (
                 fn p => Dist.GammaDist {shape = Vector.sub (p, 0), rate = Vector.sub (p, 1)},
                 initUnc, Vector.map clampedExp, xs, n)
             end)
        | "beta" =>
            (requireUnitData xs;
             if xMin >= xMax then StatsError.fail (StatsError.InvalidInput, "beta MLE requires non-constant data")
             else
               let
                 val init =
                   (#params (momFit "beta" xs))
                   handle StatsError.Error _ => Vector.fromList [1.0, 1.0]
                 val initUnc = Vector.map Math.ln init
               in
                 optimizeMle (
                   fn p => Dist.BetaDist {alpha = Vector.sub (p, 0), beta = Vector.sub (p, 1)},
                   initUnc, Vector.map clampedExp, xs, n)
               end)
        | "weibull" =>
            (requirePositiveData xs;
             if xMin >= xMax then StatsError.fail (StatsError.InvalidInput, "weibull MLE requires non-constant data")
             else
               let
                 val initUnc = Vector.fromList [0.0, Math.ln (Real.max (1.0e~6, mean))]
               in
                 optimizeMle (
                   fn p => Dist.Weibull {shape = Vector.sub (p, 0), scale = Vector.sub (p, 1)},
                   initUnc, Vector.map clampedExp, xs, n)
               end)
        | "cauchy" =>
            if xMin >= xMax then StatsError.fail (StatsError.InvalidInput, "cauchy MLE requires non-constant data")
            else
              let
                val s = Stats.summarize (StatsInternal.realVecToVec xs)
                val initScale = Real.max (1.0e~3, if #iqr s > 0.0 then 0.5 * #iqr s else sdPop)
              in
                optimizeMle (
                  fn p => Dist.Cauchy {loc = Vector.sub (p, 0), scale = Vector.sub (p, 1)},
                  Vector.fromList [#median s, Math.ln initScale],
                  fn u => Vector.fromList [Vector.sub (u, 0), clampedExp (Vector.sub (u, 1))],
                  xs, n)
              end
        | "laplace" =>
            let
              (* Sort via Tensor.sort *)
              val sTensor = Tensor.sort {axis = 0, descending = false} (Tensor.fromRealVector ([n], xs))
              val sVec = Tensor.toRealVector sTensor
              val med =
                if n mod 2 = 1 then RealVector.sub (sVec, n div 2)
                else 0.5 * (RealVector.sub (sVec, n div 2 - 1) + RealVector.sub (sVec, n div 2))
              val b = RealVector.foldl (fn (x, acc) => acc + Real.abs (x - med)) 0.0 xs / fnN
              val () = if b <= 0.0 then StatsError.fail (StatsError.InvalidInput, "laplace MLE requires non-constant data") else ()
              val d = Dist.Laplace {loc = med, scale = b}
              val ll = sumLogPdf (fn _ => d, xs, Vector.fromList [])
            in
              {dist = d, params = Vector.fromList [med, b],
               se = Vector.fromList [b / Math.sqrt fnN, b / Math.sqrt fnN],
               logLik = ll, aic = 4.0 - 2.0 * ll, bic = 2.0 * Math.ln fnN - 2.0 * ll, converged = true}
            end
        | "logistic" =>
            let
              val init = #params (momFit "logistic" xs)
              val initUnc = Vector.fromList [Vector.sub (init, 0), Math.ln (Vector.sub (init, 1))]
            in
              optimizeMle (
                fn p => Dist.Logistic {loc = Vector.sub (p, 0), scale = Vector.sub (p, 1)},
                initUnc,
                fn u => Vector.fromList [Vector.sub (u, 0), clampedExp (Vector.sub (u, 1))],
                xs, n)
            end
        | "gumbel" =>
            let
              val init = #params (momFit "gumbel" xs)
              val initUnc = Vector.fromList [Vector.sub (init, 0), Math.ln (Vector.sub (init, 1))]
            in
              optimizeMle (
                fn p => Dist.Gumbel {loc = Vector.sub (p, 0), scale = Vector.sub (p, 1)},
                initUnc,
                fn u => Vector.fromList [Vector.sub (u, 0), clampedExp (Vector.sub (u, 1))],
                xs, n)
            end
        | "half_normal" =>
            let
              val () =
                if xMin < 0.0 then StatsError.fail (StatsError.InvalidInput, "half_normal requires data >= 0")
                else ()
              val s2 = RealVector.foldl (fn (x, acc) => acc + x * x) 0.0 xs / fnN
              val () = if s2 <= 0.0 then StatsError.fail (StatsError.InvalidInput, "half_normal requires non-zero data") else ()
              val sigmaHat = Math.sqrt s2
              val d = Dist.HalfNormal {sigma = sigmaHat}
              val ll = sumLogPdf (fn _ => d, xs, Vector.fromList [])
            in
              {dist = d, params = Vector.fromList [sigmaHat], se = Vector.fromList [sigmaHat / Math.sqrt (2.0 * fnN)],
               logLik = ll, aic = 2.0 - 2.0 * ll, bic = Math.ln fnN - 2.0 * ll, converged = true}
            end
        | "inverse_gamma" =>
            (requirePositiveData xs;
             let
               val init = #params (momFit "inverse_gamma" xs)
               val initUnc = Vector.map Math.ln init
             in
               optimizeMle (
                 fn p => Dist.InverseGamma {shape = Vector.sub (p, 0), scale = Vector.sub (p, 1)},
                 initUnc, Vector.map clampedExp, xs, n)
             end)
        | "student_t" =>
            optimizeMle (
              fn p => Dist.StudentT {df = Vector.sub (p, 0)},
              Vector.fromList [Math.ln 5.0],
              Vector.map clampedExp, xs, n)
        | _ => StatsError.fail (StatsError.InvalidConfig, "unsupported distribution family for mleFit: " ^ family)
      end)

  (* ---- Multivariate Distributions (mv_t) ---- *)

  fun checkLowerChol (name : string, chol : Tensor.f64) : int * RealVector.vector =
    case Tensor.shape chol of
      [d, c] =>
        if d <> c orelse d <= 0 then
          StatsError.fail (StatsError.ShapeMismatch, name ^ " must be non-empty square [d, d]")
        else if d > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, name ^ " dimension exceeds maxFeatures")
        else
          let
            val v = checkFiniteTensor (name, chol)
            fun checkDiag i =
              if i >= d then ()
              else if RealVector.sub (v, i * d + i) <= 0.0 then
                StatsError.fail (StatsError.SingularMatrix, name ^ " diagonal must be strictly positive")
              else checkDiag (i + 1)
            fun checkStrictUpper (r, col) =
              if r >= d then ()
              else if col >= d then checkStrictUpper (r + 1, r + 2)
              else if Real.abs (RealVector.sub (v, r * d + col)) > 1.0e~12 then
                StatsError.fail (StatsError.InvalidDistribution, name ^ " must be lower triangular")
              else checkStrictUpper (r, col + 1)
          in
            checkDiag 0;
            checkStrictUpper (0, 1);
            (d, v)
          end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be a rank-2 square tensor")

  fun cholLogDet (v : RealVector.vector, d : int) : real =
    let
      fun loop (i, acc) =
        if i >= d then acc
        else loop (i + 1, acc + Math.ln (RealVector.sub (v, i * d + i)))
    in
      2.0 * loop (0, 0.0)
    end

  fun multiGammaLog (p : int, a : real) : real =
    let
      val fp = Real.fromInt p
      fun loop (j, acc) =
        if j >= p then acc
        else loop (j + 1, acc + Special.lgamma (a - 0.5 * Real.fromInt j))
    in
      0.25 * fp * (fp - 1.0) * Math.ln Math.pi + loop (0, 0.0)
    end

  fun lkjLogZ (k : int, eta : real) : real =
    let
      fun loop (i, acc) =
        if i > k then acc
        else
          let
            val fi = Real.fromInt i
            val fk = Real.fromInt k
          in
            loop (i + 1, acc + 0.5 * (fi - 1.0) * Math.ln Math.pi
                             + Special.lgamma (0.5 * (fk - fi) + eta)
                             - Special.lgamma (0.5 * (fk - 1.0) + eta))
          end
    in
      loop (2, 0.0)
    end

  fun validateMv (d : mv_t) : unit =
    case d of
      MvNormal {mean, chol} =>
        let
          val (dim, _) = checkLowerChol ("MvNormal.chol", chol)
        in
          case Tensor.shape mean of
            [m] =>
              if m <> dim then StatsError.fail (StatsError.ShapeMismatch, "MvNormal.mean length mismatches chol")
              else ignore (checkFiniteTensor ("MvNormal.mean", mean))
          | _ => StatsError.fail (StatsError.ShapeMismatch, "MvNormal.mean must be rank-1 [d]")
        end
    | MvStudentT {df, mean, chol} =>
        let
          val () = checkPos ("MvStudentT.df", df)
          val (dim, _) = checkLowerChol ("MvStudentT.chol", chol)
        in
          case Tensor.shape mean of
            [m] =>
              if m <> dim then StatsError.fail (StatsError.ShapeMismatch, "MvStudentT.mean length mismatches chol")
              else ignore (checkFiniteTensor ("MvStudentT.mean", mean))
          | _ => StatsError.fail (StatsError.ShapeMismatch, "MvStudentT.mean must be rank-1 [d]")
        end
    | Dirichlet {alpha} =>
        (case Tensor.shape alpha of
          [k] =>
            if k < 2 then StatsError.fail (StatsError.InvalidDistribution, "Dirichlet requires dimension >= 2")
            else
              let
                val v = checkFiniteTensor ("Dirichlet.alpha", alpha)
                fun lp i =
                  if i >= k then ()
                  else if RealVector.sub (v, i) <= 0.0 then
                    StatsError.fail (StatsError.InvalidDistribution, "Dirichlet.alpha entries must be > 0")
                  else lp (i + 1)
              in lp 0 end
        | _ => StatsError.fail (StatsError.ShapeMismatch, "Dirichlet.alpha must be rank-1 [k]"))
    | Multinomial {n, probs} =>
        let val () = if n < 0 then StatsError.fail (StatsError.InvalidDistribution, "Multinomial.n must be >= 0") else ()
        in
          case Tensor.shape probs of
            [k] =>
              if k < 1 then StatsError.fail (StatsError.InvalidDistribution, "Multinomial requires dimension >= 1")
              else
                let
                  val v = checkFiniteTensor ("Multinomial.probs", probs)
                  fun sumLp (i, acc) =
                    if i >= k then acc
                    else
                      let val p = RealVector.sub (v, i)
                      in
                        if p < 0.0 then StatsError.fail (StatsError.InvalidDistribution, "Multinomial.probs must be >= 0")
                        else sumLp (i + 1, acc + p)
                      end
                  val s = sumLp (0, 0.0)
                in
                  if s <= 0.0 orelse Real.abs (s - 1.0) > 1.0e~5 then
                    StatsError.fail (StatsError.InvalidDistribution, "Multinomial.probs must sum to 1")
                  else ()
                end
          | _ => StatsError.fail (StatsError.ShapeMismatch, "Multinomial.probs must be rank-1 [k]")
        end
    | DirichletMultinomial {n, alpha} =>
        let val () = if n < 0 then StatsError.fail (StatsError.InvalidDistribution, "DirichletMultinomial.n must be >= 0") else ()
        in
          case Tensor.shape alpha of
            [k] =>
              if k < 1 then StatsError.fail (StatsError.InvalidDistribution, "DirichletMultinomial requires dimension >= 1")
              else
                let
                  val v = checkFiniteTensor ("DirichletMultinomial.alpha", alpha)
                  fun lp i =
                    if i >= k then ()
                    else if RealVector.sub (v, i) <= 0.0 then
                      StatsError.fail (StatsError.InvalidDistribution, "DirichletMultinomial.alpha must be > 0")
                    else lp (i + 1)
                in lp 0 end
          | _ => StatsError.fail (StatsError.ShapeMismatch, "DirichletMultinomial.alpha must be rank-1 [k]")
        end
    | Wishart {df, scaleChol} =>
        let val (dim, _) = checkLowerChol ("Wishart.scaleChol", scaleChol)
        in
          checkFinite ("Wishart.df", df);
          if df <= Real.fromInt (dim - 1) then
            StatsError.fail (StatsError.InvalidDistribution, "Wishart requires df > dim - 1")
          else ()
        end
    | InvWishart {df, scaleChol} =>
        let val (dim, _) = checkLowerChol ("InvWishart.scaleChol", scaleChol)
        in
          checkFinite ("InvWishart.df", df);
          if df <= Real.fromInt (dim - 1) then
            StatsError.fail (StatsError.InvalidDistribution, "InvWishart requires df > dim - 1")
          else ()
        end
    | LkjCholesky {dim, eta} =>
        (if dim < 1 then StatsError.fail (StatsError.InvalidDistribution, "LkjCholesky.dim must be >= 1")
         else if dim > #maxFeatures lim then StatsError.fail (StatsError.LimitExceeded, "LkjCholesky.dim exceeds limit")
         else ();
         checkPos ("LkjCholesky.eta", eta))
    | MatrixNormal {mean, rowChol, colChol} =>
        let
          val (nRows, _) = checkLowerChol ("MatrixNormal.rowChol", rowChol)
          val (nCols, _) = checkLowerChol ("MatrixNormal.colChol", colChol)
        in
          case Tensor.shape mean of
            [r, c] =>
              if r <> nRows orelse c <> nCols then
                StatsError.fail (StatsError.ShapeMismatch, "MatrixNormal.mean shape mismatches rowChol/colChol")
              else ignore (checkFiniteTensor ("MatrixNormal.mean", mean))
          | _ => StatsError.fail (StatsError.ShapeMismatch, "MatrixNormal.mean must be rank-2 [n, p]")
        end

  fun mvLogPdf (d : mv_t) (x : Tensor.f64) : real =
    translateBoundary (fn () =>
      let
        val () = validateMv d
        val _ = checkFiniteTensor ("mvLogPdf.x", x)
      in
        case d of
          MvNormal {mean, chol} =>
            let
              val dim = Tensor.dim (mean, 0)
              val () = if Tensor.shape x <> [dim] then StatsError.fail (StatsError.ShapeMismatch, "MvNormal x shape mismatch") else ()
              val diff = Tensor.unsqueeze (Tensor.sub (x, mean), 1)
              val w = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (chol, diff)
              val wv = Tensor.toRealVector w
              val q = RealVector.foldl (fn (z, acc) => acc + z * z) 0.0 wv
              val logDetHalf = 0.5 * cholLogDet (Tensor.toRealVector chol, dim)
            in
              ~(Real.fromInt dim * lnSqrtTwoPi) - logDetHalf - 0.5 * q
            end
        | MvStudentT {df, mean, chol} =>
            let
              val dim = Tensor.dim (mean, 0)
              val () = if Tensor.shape x <> [dim] then StatsError.fail (StatsError.ShapeMismatch, "MvStudentT x shape mismatch") else ()
              val diff = Tensor.unsqueeze (Tensor.sub (x, mean), 1)
              val w = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (chol, diff)
              val wv = Tensor.toRealVector w
              val q = RealVector.foldl (fn (z, acc) => acc + z * z) 0.0 wv
              val logDetHalf = 0.5 * cholLogDet (Tensor.toRealVector chol, dim)
              val fDim = Real.fromInt dim
            in
              Special.lgamma (0.5 * (df + fDim))
              - Special.lgamma (0.5 * df)
              - 0.5 * fDim * Math.ln (df * Math.pi)
              - logDetHalf
              - 0.5 * (df + fDim) * Special.log1p (q / df)
            end
        | Dirichlet {alpha} =>
            let
              val k = Tensor.dim (alpha, 0)
              val () = if Tensor.shape x <> [k] then StatsError.fail (StatsError.ShapeMismatch, "Dirichlet x shape mismatch") else ()
              val av = Tensor.toRealVector alpha
              val xv = Tensor.toRealVector x
              fun scan (i, sumX, sumA, sumLgA, acc) =
                if i >= k then (sumX, sumA, sumLgA, acc)
                else
                  let
                    val xi = RealVector.sub (xv, i)
                    val ai = RealVector.sub (av, i)
                  in
                    if xi <= 0.0 then (sumX + xi, sumA + ai, sumLgA, Real.negInf)
                    else
                      scan (i + 1, sumX + xi, sumA + ai, sumLgA + Special.lgamma ai,
                            if Real.== (acc, Real.negInf) then Real.negInf else acc + (ai - 1.0) * Math.ln xi)
                  end
              val (sx, sa, slga, term) = scan (0, 0.0, 0.0, 0.0, 0.0)
            in
              if Real.abs (sx - 1.0) > 1.0e~5 orelse Real.== (term, Real.negInf) then Real.negInf
              else Special.lgamma sa - slga + term
            end
        | Multinomial {n, probs} =>
            let
              val k = Tensor.dim (probs, 0)
              val () = if Tensor.shape x <> [k] then StatsError.fail (StatsError.ShapeMismatch, "Multinomial x shape mismatch") else ()
              val pv = Tensor.toRealVector probs
              val xv = Tensor.toRealVector x
              fun scan (i, sumC, acc) =
                if i >= k then (sumC, acc)
                else
                  case isIntVal (RealVector.sub (xv, i)) of
                    NONE => (sumC, Real.negInf)
                  | SOME ci =>
                      if ci < 0 then (sumC, Real.negInf)
                      else
                        let val pi = RealVector.sub (pv, i)
                        in
                          if ci = 0 then scan (i + 1, sumC, acc)
                          else if pi <= 0.0 then (sumC + ci, Real.negInf)
                          else scan (i + 1, sumC + ci,
                                     if Real.== (acc, Real.negInf) then Real.negInf
                                     else acc + Real.fromInt ci * Math.ln pi - Special.lgamma (Real.fromInt ci + 1.0))
                        end
              val (sc, term) = scan (0, 0, 0.0)
            in
              if sc <> n orelse Real.== (term, Real.negInf) then Real.negInf
              else Special.lgamma (Real.fromInt n + 1.0) + term
            end
        | DirichletMultinomial {n, alpha} =>
            let
              val k = Tensor.dim (alpha, 0)
              val () = if Tensor.shape x <> [k] then StatsError.fail (StatsError.ShapeMismatch, "DirichletMultinomial x shape mismatch") else ()
              val av = Tensor.toRealVector alpha
              val xv = Tensor.toRealVector x
              fun scan (i, sumC, sumA, acc) =
                if i >= k then (sumC, sumA, acc)
                else
                  case isIntVal (RealVector.sub (xv, i)) of
                    NONE => (sumC, sumA, Real.negInf)
                  | SOME ci =>
                      if ci < 0 then (sumC, sumA, Real.negInf)
                      else
                        let
                          val ai = RealVector.sub (av, i)
                          val fci = Real.fromInt ci
                        in
                          scan (i + 1, sumC + ci, sumA + ai,
                                if Real.== (acc, Real.negInf) then Real.negInf
                                else acc + Special.lgamma (fci + ai) - Special.lgamma (fci + 1.0) - Special.lgamma ai)
                        end
              val (sc, sa, term) = scan (0, 0, 0.0, 0.0)
            in
              if sc <> n orelse Real.== (term, Real.negInf) then Real.negInf
              else Special.lgamma (Real.fromInt n + 1.0) + Special.lgamma sa - Special.lgamma (Real.fromInt n + sa) + term
            end
        | Wishart {df, scaleChol} =>
            (let
              val dim = Tensor.dim (scaleChol, 0)
              val () = if Tensor.shape x <> [dim, dim] then StatsError.fail (StatsError.ShapeMismatch, "Wishart x shape mismatch") else ()
              val xv = Tensor.toRealVector x
              fun isSym (i, j) =
                if i >= dim then true
                else if j >= dim then isSym (i + 1, i + 2)
                else
                  let
                    val a = RealVector.sub (xv, i * dim + j)
                    val b = RealVector.sub (xv, j * dim + i)
                  in
                    Real.abs (a - b) <= 1.0e~8 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))
                    andalso isSym (i, j + 1)
                  end
            in
              if not (isSym (0, 1)) then Real.negInf
              else
                let
                  val lx = Lapack.cholesky {uplo = Lapack.Lower} x
                  val w = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (scaleChol, lx)
                  val wv = Tensor.toRealVector w
                  val trVal = RealVector.foldl (fn (z, acc) => acc + z * z) 0.0 wv
                  val logDetX = cholLogDet (Tensor.toRealVector lx, dim)
                  val logDetS = cholLogDet (Tensor.toRealVector scaleChol, dim)
                  val fDim = Real.fromInt dim
                in
                  0.5 * (df - fDim - 1.0) * logDetX
                  - 0.5 * trVal
                  - 0.5 * df * fDim * lnTwo
                  - 0.5 * df * logDetS
                  - multiGammaLog (dim, 0.5 * df)
                end
            end
            handle TensorError.TensorError {code = TensorError.NotPositiveDefinite, ...} => Real.negInf
                 | TensorError.TensorError {code = TensorError.NotSymmetric, ...} => Real.negInf
                 | TensorError.TensorError {code = TensorError.SingularMatrix, ...} => Real.negInf)
        | InvWishart {df, scaleChol} =>
            (let
              val dim = Tensor.dim (scaleChol, 0)
              val () = if Tensor.shape x <> [dim, dim] then StatsError.fail (StatsError.ShapeMismatch, "InvWishart x shape mismatch") else ()
              val xv = Tensor.toRealVector x
              fun isSym (i, j) =
                if i >= dim then true
                else if j >= dim then isSym (i + 1, i + 2)
                else
                  let
                    val a = RealVector.sub (xv, i * dim + j)
                    val b = RealVector.sub (xv, j * dim + i)
                  in
                    Real.abs (a - b) <= 1.0e~8 * Real.max (1.0, Real.max (Real.abs a, Real.abs b))
                    andalso isSym (i, j + 1)
                  end
            in
              if not (isSym (0, 1)) then Real.negInf
              else
                let
                  val lx = Lapack.cholesky {uplo = Lapack.Lower} x
                  val w = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (lx, scaleChol)
                  val wv = Tensor.toRealVector w
                  val trVal = RealVector.foldl (fn (z, acc) => acc + z * z) 0.0 wv
                  val logDetX = cholLogDet (Tensor.toRealVector lx, dim)
                  val logDetS = cholLogDet (Tensor.toRealVector scaleChol, dim)
                  val fDim = Real.fromInt dim
                in
                  0.5 * df * logDetS
                  - 0.5 * df * fDim * lnTwo
                  - multiGammaLog (dim, 0.5 * df)
                  - 0.5 * (df + fDim + 1.0) * logDetX
                  - 0.5 * trVal
                end
            end
            handle TensorError.TensorError {code = TensorError.NotPositiveDefinite, ...} => Real.negInf
                 | TensorError.TensorError {code = TensorError.NotSymmetric, ...} => Real.negInf
                 | TensorError.TensorError {code = TensorError.SingularMatrix, ...} => Real.negInf)
        | LkjCholesky {dim, eta} =>
            let
              val () = if Tensor.shape x <> [dim, dim] then StatsError.fail (StatsError.ShapeMismatch, "LkjCholesky L shape mismatch") else ()
              val xv = Tensor.toRealVector x
              fun checkRows (i, acc) =
                if i >= dim then acc
                else
                  let
                    fun rowNormSq (j, s) =
                      if j > i then s
                      else
                        let val v = RealVector.sub (xv, i * dim + j)
                        in rowNormSq (j + 1, s + v * v) end
                    fun checkUpper j =
                      if j >= dim then true
                      else Real.abs (RealVector.sub (xv, i * dim + j)) <= 1.0e~10 andalso checkUpper (j + 1)
                    val rsq = rowNormSq (0, 0.0)
                    val diag = RealVector.sub (xv, i * dim + i)
                  in
                    if not (checkUpper (i + 1)) orelse diag <= 0.0 orelse Real.abs (rsq - 1.0) > 1.0e~5 then
                      Real.negInf
                    else if i = 0 then
                      checkRows (1, acc)
                    else
                      let val power = Real.fromInt (dim - (i + 1)) + 2.0 * eta - 2.0
                      in checkRows (i + 1, acc + power * Math.ln diag) end
                  end
              val sumTerms = checkRows (0, 0.0)
            in
              if Real.== (sumTerms, Real.negInf) then Real.negInf
              else sumTerms - lkjLogZ (dim, eta)
            end
        | MatrixNormal {mean, rowChol, colChol} =>
            let
              val nRows = Tensor.dim (mean, 0)
              val nCols = Tensor.dim (mean, 1)
              val () = if Tensor.shape x <> [nRows, nCols] then StatsError.fail (StatsError.ShapeMismatch, "MatrixNormal x shape mismatch") else ()
              val diff = Tensor.sub (x, mean)
              val w1 = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (rowChol, diff)
              val w2 = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (colChol, Tensor.transpose w1)
              val wv = Tensor.toRealVector w2
              val q = RealVector.foldl (fn (z, acc) => acc + z * z) 0.0 wv
              val logDetR = cholLogDet (Tensor.toRealVector rowChol, nRows)
              val logDetC = cholLogDet (Tensor.toRealVector colChol, nCols)
              val fnr = Real.fromInt nRows
              val fnc = Real.fromInt nCols
            in
              ~(fnr * fnc * lnSqrtTwoPi) - 0.5 * fnc * logDetR - 0.5 * fnr * logDetC - 0.5 * q
            end
      end)

  fun mvPdf (d : mv_t) (x : Tensor.f64) : real =
    let val lp = mvLogPdf d x
    in if Real.== (lp, Real.negInf) then 0.0 else safeExp lp end

  fun drawStdNormalVec (d : int, g : Random.gen) : Tensor.f64 * Random.gen =
    let
      val arr = RealArray.array (d, 0.0)
      fun loop (i, curG) =
        if i >= d then curG
        else
          let val (z, nextG) = drawStdNormal curG
          in RealArray.update (arr, i, z); loop (i + 1, nextG) end
      val g' = loop (0, g)
    in
      (Tensor.fromRealVector ([d], RealArray.vector arr), g')
    end

  fun drawBartlettFactor (dim : int, df : real, g : Random.gen) : Tensor.f64 * Random.gen =
    let
      val arr = RealArray.array (dim * dim, 0.0)
      fun loop (i, j, curG) =
        if i >= dim then curG
        else if j > i then loop (i + 1, 0, curG)
        else if i = j then
          let val (c, g') = Dist.sample (Dist.ChiSquare {df = df - Real.fromInt i}) curG
          in RealArray.update (arr, i * dim + i, Math.sqrt c); loop (i, j + 1, g') end
        else
          let val (z, g') = drawStdNormal curG
          in RealArray.update (arr, i * dim + j, z); loop (i, j + 1, g') end
      val g' = loop (0, 0, g)
    in
      (Tensor.fromRealVector ([dim, dim], RealArray.vector arr), g')
    end

  fun sampleMvValidated (d : mv_t) (g : Random.gen) : Tensor.f64 * Random.gen =
    case d of
      MvNormal {mean, chol} =>
        let
          val dim = Tensor.dim (mean, 0)
          val (z, g') = drawStdNormalVec (dim, g)
        in
          (Tensor.add (mean, Blas.mv (chol, z)), g')
        end
    | MvStudentT {df, mean, chol} =>
        let
          val dim = Tensor.dim (mean, 0)
          val (z, g1) = drawStdNormalVec (dim, g)
          val (u, g2) = Dist.sample (Dist.ChiSquare {df = df}) g1
          val sc = Tensor.scalar TensorDtype.f64 (Math.sqrt (df / u))
        in
          (Tensor.add (mean, Tensor.mul (sc, Blas.mv (chol, z))), g2)
        end
    | Dirichlet {alpha} =>
        let
          val k = Tensor.dim (alpha, 0)
          val av = Tensor.toRealVector alpha
          val arr = RealArray.array (k, 0.0)
          fun loop (i, sum, curG) =
            if i >= k then (sum, curG)
            else
              let val (v, g') = drawStdGamma (RealVector.sub (av, i), curG)
              in RealArray.update (arr, i, v); loop (i + 1, sum + v, g') end
          val (s, g') = loop (0, 0.0, g)
          val normVec =
            if s > 0.0 then RealVector.tabulate (k, fn i => RealArray.sub (arr, i) / s)
            else RealVector.tabulate (k, fn i => if i = 0 then 1.0 else 0.0)
        in
          (Tensor.fromRealVector ([k], normVec), g')
        end
    | Multinomial {n, probs} =>
        let
          val k = Tensor.dim (probs, 0)
          val pv = Tensor.toRealVector probs
          val arr = RealArray.array (k, 0.0)
          fun loop (i, remN, remP, curG) =
            if i >= k - 1 then
              (RealArray.update (arr, k - 1, Real.fromInt remN); curG)
            else if remN <= 0 orelse remP <= 0.0 then
              (RealArray.update (arr, i, 0.0); loop (i + 1, remN, remP, curG))
            else
              let
                val pi = RealVector.sub (pv, i)
                val pCond = Real.min (1.0, Real.max (0.0, pi / remP))
                val (c, g') = Dist.sampleDiscrete (Dist.Binomial {n = remN, p = pCond}) curG
              in
                RealArray.update (arr, i, Real.fromInt c);
                loop (i + 1, remN - c, remP - pi, g')
              end
          val pTotal = RealVector.foldl (op +) 0.0 pv
          val g' = loop (0, n, pTotal, g)
        in
          (Tensor.fromRealVector ([k], RealArray.vector arr), g')
        end
    | DirichletMultinomial {n, alpha} =>
        let
          val (p, g1) = sampleMvValidated (Dirichlet {alpha = alpha}) g
        in
          sampleMvValidated (Multinomial {n = n, probs = p}) g1
        end
    | Wishart {df, scaleChol} =>
        let
          val dim = Tensor.dim (scaleChol, 0)
          val (a, g') = drawBartlettFactor (dim, df, g)
          val la = Blas.matmul (scaleChol, a)
        in
          (Blas.matmul (la, Tensor.transpose la), g')
        end
    | InvWishart {df, scaleChol} =>
        let
          val dim = Tensor.dim (scaleChol, 0)
          val (a, g') = drawBartlettFactor (dim, df, g)
          val eye = Tensor.identity TensorDtype.f64 dim
          (* X = L * A^{-T} * A^{-1} * L^T where W = L^{-T} A A^T L^{-1} ~ W(df, Sigma^{-1}) *)
          val aInvT = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.Trans, unitDiag = false} (a, eye)
          val m = Blas.matmul (scaleChol, aInvT)
        in
          (Blas.matmul (m, Tensor.transpose m), g')
        end
    | LkjCholesky {dim, eta} =>
        let
          val arr = RealArray.array (dim * dim, 0.0)
          val () = RealArray.update (arr, 0, 1.0)
          fun fillRow (i, curG) =
            if i >= dim then curG
            else
              let
                val m = i
                val betaA = 0.5 * Real.fromInt m
                val betaB = eta + 0.5 * Real.fromInt (dim - 1 - i)
                val (y, g1) = Dist.sample (Dist.BetaDist {alpha = betaA, beta = betaB}) curG
                val radius = Math.sqrt y
                val (uVec, g2) =
                  if m = 1 then
                    let val (b, gB) = Random.bool g1
                    in (RealVector.fromList [if b then 1.0 else ~1.0], gB) end
                  else
                    let
                      val (z, gZ) = drawStdNormalVec (m, g1)
                      val zv = Tensor.toRealVector z
                      val nrm = Math.sqrt (RealVector.foldl (fn (v, s) => s + v * v) 0.0 zv)
                      val invN = if nrm > 0.0 then 1.0 / nrm else 1.0
                    in
                      (RealVector.map (fn v => v * invN) zv, gZ)
                    end
                fun setCols j =
                  if j >= m then ()
                  else (
                    RealArray.update (arr, i * dim + j, radius * RealVector.sub (uVec, j));
                    setCols (j + 1)
                  )
              in
                setCols 0;
                RealArray.update (arr, i * dim + i, Math.sqrt (Real.max (0.0, 1.0 - y)));
                fillRow (i + 1, g2)
              end
          val g' = fillRow (1, g)
        in
          (Tensor.fromRealVector ([dim, dim], RealArray.vector arr), g')
        end
    | MatrixNormal {mean, rowChol, colChol} =>
        let
          val nRows = Tensor.dim (mean, 0)
          val nCols = Tensor.dim (mean, 1)
          val (zVec, g') = drawStdNormalVec (nRows * nCols, g)
          val zMat = Tensor.reshape (zVec, [nRows, nCols])
          val prod = Blas.matmul (Blas.matmul (rowChol, zMat), Tensor.transpose colChol)
        in
          (Tensor.add (mean, prod), g')
        end

  fun mvSample (d : mv_t) (g : Random.gen) : Tensor.f64 * Random.gen =
    translateBoundary (fn () => (validateMv d; sampleMvValidated d g))

  fun mvSampleN (d : mv_t) (n : int, g : Random.gen) : Tensor.f64 * Random.gen =
    translateBoundary (fn () =>
      let
        val () = validateMv d
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidConfig, "mvSampleN: count must be >= 0")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "mvSampleN: count exceeds maxSamples")
          else ()
      in
        if n = 0 then
          let
            val (s0, _) = sampleMvValidated d g
            val shp = 0 :: Tensor.shape s0
          in
            (Tensor.zeros TensorDtype.f64 shp, g)
          end
        else
          let
            fun loop (i, curG, acc) =
              if i >= n then (List.rev acc, curG)
              else
                let val (s, nextG) = sampleMvValidated d curG
                in loop (i + 1, nextG, s :: acc) end
            val (samples, finalG) = loop (0, g, [])
          in
            (Tensor.stack {axis = 0} samples, finalG)
          end
      end)

  fun mvMean (d : mv_t) : Tensor.f64 option =
    translateBoundary (fn () =>
      let val () = validateMv d
      in
        case d of
          MvNormal {mean, ...} => SOME mean
        | MvStudentT {df, mean, ...} => if df > 1.0 then SOME mean else NONE
        | Dirichlet {alpha} =>
            let
              val av = Tensor.toRealVector alpha
              val s = RealVector.foldl (op +) 0.0 av
            in
              SOME (Tensor.fromRealVector (Tensor.shape alpha, RealVector.map (fn a => a / s) av))
            end
        | Multinomial {n, probs} =>
            SOME (Tensor.mul (Tensor.scalar TensorDtype.f64 (Real.fromInt n), probs))
        | DirichletMultinomial {n, alpha} =>
            let
              val av = Tensor.toRealVector alpha
              val s = RealVector.foldl (op +) 0.0 av
              val fnN = Real.fromInt n
            in
              SOME (Tensor.fromRealVector (Tensor.shape alpha, RealVector.map (fn a => fnN * a / s) av))
            end
        | Wishart {df, scaleChol} =>
            let val scaleMat = Blas.matmul (scaleChol, Tensor.transpose scaleChol)
            in SOME (Tensor.mul (Tensor.scalar TensorDtype.f64 df, scaleMat)) end
        | InvWishart {df, scaleChol} =>
            let val dim = Tensor.dim (scaleChol, 0)
            in
              if df > Real.fromInt (dim + 1) then
                let
                  val scaleMat = Blas.matmul (scaleChol, Tensor.transpose scaleChol)
                  val den = df - Real.fromInt (dim + 1)
                in
                  SOME (Tensor.div (scaleMat, Tensor.scalar TensorDtype.f64 den))
                end
              else NONE
            end
        | LkjCholesky _ => NONE
        | MatrixNormal {mean, ...} => SOME mean
      end)

  fun mvCov (d : mv_t) : Tensor.f64 option =
    translateBoundary (fn () =>
      let val () = validateMv d
      in
        case d of
          MvNormal {chol, ...} => SOME (Blas.matmul (chol, Tensor.transpose chol))
        | MvStudentT {df, chol, ...} =>
            if df > 2.0 then
              let val cov0 = Blas.matmul (chol, Tensor.transpose chol)
              in SOME (Tensor.mul (Tensor.scalar TensorDtype.f64 (df / (df - 2.0)), cov0)) end
            else NONE
        | Dirichlet {alpha} =>
            let
              val k = Tensor.dim (alpha, 0)
              val av = Tensor.toRealVector alpha
              val s = RealVector.foldl (op +) 0.0 av
              val denom = s * s * (s + 1.0)
              val arr = RealArray.array (k * k, 0.0)
              fun fill (i, j) =
                if i >= k then ()
                else if j >= k then fill (i + 1, 0)
                else
                  let
                    val ai = RealVector.sub (av, i)
                    val aj = RealVector.sub (av, j)
                    val v = if i = j then ai * (s - ai) / denom else ~(ai * aj) / denom
                  in
                    RealArray.update (arr, i * k + j, v);
                    fill (i, j + 1)
                  end
              val () = fill (0, 0)
            in
              SOME (Tensor.fromRealVector ([k, k], RealArray.vector arr))
            end
        | Multinomial {n, probs} =>
            let
              val k = Tensor.dim (probs, 0)
              val pv = Tensor.toRealVector probs
              val fnN = Real.fromInt n
              val arr = RealArray.array (k * k, 0.0)
              fun fill (i, j) =
                if i >= k then ()
                else if j >= k then fill (i + 1, 0)
                else
                  let
                    val pi = RealVector.sub (pv, i)
                    val pj = RealVector.sub (pv, j)
                    val v = if i = j then fnN * pi * (1.0 - pi) else ~fnN * pi * pj
                  in
                    RealArray.update (arr, i * k + j, v);
                    fill (i, j + 1)
                  end
              val () = fill (0, 0)
            in
              SOME (Tensor.fromRealVector ([k, k], RealArray.vector arr))
            end
        | DirichletMultinomial {n, alpha} =>
            let
              val k = Tensor.dim (alpha, 0)
              val av = Tensor.toRealVector alpha
              val s = RealVector.foldl (op +) 0.0 av
              val fnN = Real.fromInt n
              val factor = fnN * (fnN + s) / (1.0 + s)
              val arr = RealArray.array (k * k, 0.0)
              fun fill (i, j) =
                if i >= k then ()
                else if j >= k then fill (i + 1, 0)
                else
                  let
                    val pi = RealVector.sub (av, i) / s
                    val pj = RealVector.sub (av, j) / s
                    val v = if i = j then factor * pi * (1.0 - pi) else ~factor * pi * pj
                  in
                    RealArray.update (arr, i * k + j, v);
                    fill (i, j + 1)
                  end
              val () = fill (0, 0)
            in
              SOME (Tensor.fromRealVector ([k, k], RealArray.vector arr))
            end
        | Wishart _ => NONE
        | InvWishart _ => NONE
        | LkjCholesky _ => NONE
        | MatrixNormal {rowChol, colChol, ...} =>
            let
              val u = Blas.matmul (rowChol, Tensor.transpose rowChol)
              val v = Blas.matmul (colChol, Tensor.transpose colChol)
              val nr = Tensor.dim (u, 0)
              val nc = Tensor.dim (v, 0)
              val np = nr * nc
            in
              if np > 1024 then NONE
              else
                let
                  val uv = Tensor.toRealVector u
                  val vv = Tensor.toRealVector v
                  val arr = RealArray.array (np * np, 0.0)
                  fun fill (i, j, i', j') =
                    if i >= nr then ()
                    else if j >= nc then fill (i + 1, 0, 0, 0)
                    else if i' >= nr then fill (i, j + 1, 0, 0)
                    else if j' >= nc then fill (i, j, i' + 1, 0)
                    else
                      let
                        val r = i * nc + j
                        val c = i' * nc + j'
                        val valIJ = RealVector.sub (uv, i * nr + i') * RealVector.sub (vv, j * nc + j')
                      in
                        RealArray.update (arr, r * np + c, valIJ);
                        fill (i, j, i', j' + 1)
                      end
                  val () = fill (0, 0, 0, 0)
                in
                  SOME (Tensor.fromRealVector ([np, np], RealArray.vector arr))
                end
            end
      end)

  (* ---- Copulas ---- *)

  fun validateCorrMatrix (name : string, corr : Tensor.f64) : int * Tensor.f64 =
    case Tensor.shape corr of
      [d, c] =>
        if d <> c orelse d < 2 then
          StatsError.fail (StatsError.ShapeMismatch, name ^ " must be [d, d] with d >= 2")
        else if d > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, name ^ " dimension exceeds maxFeatures")
        else
          let
            val cv = checkFiniteTensor (name, corr)
            fun checkEntries (i, j) =
              if i >= d then ()
              else if j >= d then checkEntries (i + 1, 0)
              else
                let val vij = RealVector.sub (cv, i * d + j)
                in
                  if i = j andalso Real.abs (vij - 1.0) > 1.0e~6 then
                    StatsError.fail (StatsError.InvalidDistribution, name ^ " diagonal must be 1")
                  else if Real.abs (vij - RealVector.sub (cv, j * d + i)) > 1.0e~8 then
                    StatsError.fail (StatsError.InvalidDistribution, name ^ " must be symmetric")
                  else if vij < ~1.0 - 1.0e~6 orelse vij > 1.0 + 1.0e~6 then
                    StatsError.fail (StatsError.InvalidDistribution, name ^ " entries must lie in [-1, 1]")
                  else checkEntries (i, j + 1)
                end
            val () = checkEntries (0, 0)
            val chol = Lapack.cholesky {uplo = Lapack.Lower} corr
          in
            (d, chol)
          end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ " must be rank-2 [d, d]")

  fun validateCopula (c : copula_t) : unit =
    case c of
      GaussianCopula {corr} => ignore (validateCorrMatrix ("GaussianCopula.corr", corr))
    | TCopula {df, corr} => (checkPos ("TCopula.df", df); ignore (validateCorrMatrix ("TCopula.corr", corr)))
    | Clayton {theta} => checkPos ("Clayton.theta", theta)
    | Gumbel {theta} =>
        (checkFinite ("Gumbel.theta", theta);
         if theta < 1.0 then StatsError.fail (StatsError.InvalidDistribution, "Gumbel.theta must be >= 1") else ())
    | Frank {theta} =>
        (checkFinite ("Frank.theta", theta);
         if Real.abs theta < 1.0e~12 then StatsError.fail (StatsError.InvalidDistribution, "Frank.theta must be non-zero") else ())

  fun copulaDim (c : copula_t) : int =
    case c of
      GaussianCopula {corr} => Tensor.dim (corr, 0)
    | TCopula {corr, ...} => Tensor.dim (corr, 0)
    | Clayton _ => 2
    | Gumbel _ => 2
    | Frank _ => 2

  fun checkCopulaPoint (name : string, c : copula_t, u : Tensor.f64) : RealVector.vector =
    let
      val d = copulaDim c
      val () =
        if Tensor.shape u <> [d] then
          StatsError.fail (StatsError.ShapeMismatch, name ^ " point shape must match copula dimension")
        else ()
      val uv = checkFiniteTensor (name, u)
      fun checkRange i =
        if i >= d then ()
        else
          let val ui = RealVector.sub (uv, i)
          in
            if ui < 0.0 orelse ui > 1.0 then
              StatsError.fail (StatsError.InvalidDistribution, name ^ " coordinates must lie in [0, 1]")
            else checkRange (i + 1)
          end
      val () = checkRange 0
    in
      uv
    end

  fun copulaLogPdf (c : copula_t) (u : Tensor.f64) : real =
    translateBoundary (fn () =>
      let
        val () = validateCopula c
        val uv = checkCopulaPoint ("copulaLogPdf", c, u)
        val d = RealVector.length uv
        val onBoundary =
          let
            fun lp i =
              if i >= d then false
              else let val v = RealVector.sub (uv, i)
                   in v <= 0.0 orelse v >= 1.0 orelse lp (i + 1) end
          in lp 0 end
      in
        if onBoundary then Real.negInf
        else
          case c of
            GaussianCopula {corr} =>
              let
                val (_, chol) = validateCorrMatrix ("GaussianCopula.corr", corr)
                val stdNorm = Dist.Normal {mu = 0.0, sigma = 1.0}
                val z = RealVector.map (fn ui => Dist.quantile stdNorm ui) uv
                val zCol = Tensor.fromRealVector ([d, 1], z)
                val w = Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = false} (chol, zCol)
                val wv = Tensor.toRealVector w
                val qR = RealVector.foldl (fn (v, s) => s + v * v) 0.0 wv
                val qI = RealVector.foldl (fn (v, s) => s + v * v) 0.0 z
                val logDet = cholLogDet (Tensor.toRealVector chol, d)
              in
                ~0.5 * logDet - 0.5 * (qR - qI)
              end
          | TCopula {df, corr} =>
              let
                val (_, chol) = validateCorrMatrix ("TCopula.corr", corr)
                val td = Dist.StudentT {df = df}
                val tVec = RealVector.map (fn ui => Dist.quantile td ui) uv
                val tTensor = Tensor.fromRealVector ([d], tVec)
                val lpJoint = mvLogPdf (MvStudentT {df = df, mean = Tensor.zeros TensorDtype.f64 [d], chol = chol}) tTensor
                val lpMarg = RealVector.foldl (fn (ti, acc) => acc + Dist.logPdf td ti) 0.0 tVec
              in
                lpJoint - lpMarg
              end
          | Clayton {theta} =>
              let
                val u1 = RealVector.sub (uv, 0)
                val u2 = RealVector.sub (uv, 1)
                val lu1 = Math.ln u1
                val lu2 = Math.ln u2
                val a = ~theta * lu1
                val b = ~theta * lu2
                val m = Real.max (a, Real.max (b, 0.0))
                val s = Math.exp (a - m) + Math.exp (b - m) - Math.exp (~m)
              in
                Math.ln (1.0 + theta) - (1.0 + theta) * (lu1 + lu2) - (2.0 + 1.0 / theta) * (m + Math.ln s)
              end
          | Gumbel {theta} =>
              let
                val u1 = RealVector.sub (uv, 0)
                val u2 = RealVector.sub (uv, 1)
                val x = ~(Math.ln u1)
                val y = ~(Math.ln u2)
                val m = Real.max (x, y)
                val s =
                  if Real.== (m, 0.0) then 0.0
                  else m * Math.pow (Math.pow (x / m, theta) + Math.pow (y / m, theta), 1.0 / theta)
              in
                if Real.== (s, 0.0) then Real.negInf
                else
                  ~s + (theta - 1.0) * (Math.ln x + Math.ln y)
                  - Math.ln u1 - Math.ln u2
                  + (1.0 - 2.0 * theta) * Math.ln s
                  + Math.ln (s + theta - 1.0)
              end
          | Frank {theta} =>
              let
                val u1 = RealVector.sub (uv, 0)
                val u2 = RealVector.sub (uv, 1)
              in
                if theta > 0.0 then
                  let
                    val a = theta * Real.min (u1, u2)
                    val b = theta * Real.max (u1, u2)
                    val l1 = Special.log1mexp (theta - a)
                    val l2 = ~(b - a) + Special.log1mexp a
                  in
                    Math.ln theta + Special.log1mexp theta - (b - a) - 2.0 * logAddExp (l1, l2)
                  end
                else
                  let
                    val al = ~theta
                    val lDen = logAddExp (
                      Special.log1mexp al,
                      al * (u1 + u2 - 1.0) + Special.log1mexp (al * u1) + Special.log1mexp (al * u2))
                  in
                    Math.ln al + Special.log1mexp al + al * (u1 + u2 - 1.0) - 2.0 * lDen
                  end
              end
      end)

  fun copulaPdf (c : copula_t) (u : Tensor.f64) : real =
    let val lp = copulaLogPdf c u
    in if Real.== (lp, Real.negInf) then 0.0 else safeExp lp end

  fun nthPrime (idx : int) : int =
    let
      val small = Vector.fromList [
        2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59, 61, 67, 71,
        73, 79, 83, 89, 97, 101, 103, 107, 109, 113, 127, 131
      ]
      fun isPrime k =
        let
          fun chk d =
            if d * d > k then true
            else if k mod d = 0 then false
            else chk (d + 2)
        in
          k >= 2 andalso (k = 2 orelse (k mod 2 <> 0 andalso chk 3))
        end
      fun search (cand, count) =
        if isPrime cand then
          if count = idx then cand else search (cand + 2, count + 1)
        else search (cand + 2, count)
    in
      if idx < Vector.length small then Vector.sub (small, idx)
      else search (137, Vector.length small)
    end

  fun haltonPoint (idx : int, dim : int) : real vector =
    let
      fun radicalInv (n, base) =
        let
          fun loop (k, f, r) =
            if k <= 0 then r
            else
              let val f' = f / Real.fromInt base
              in loop (k div base, f', r + f' * Real.fromInt (k mod base)) end
        in
          loop (n, 1.0, 0.0)
        end
    in
      Vector.tabulate (dim, fn j => radicalInv (idx + 1, nthPrime j))
    end

  fun genzGaussianCdf (chol : Tensor.f64, b : RealVector.vector) : real =
    let
      val d = RealVector.length b
      val lv = Tensor.toRealVector chol
      val stdNorm = Dist.Normal {mu = 0.0, sigma = 1.0}
      val nPts = 2048
      val yArr = RealArray.array (d, 0.0)
      fun evalPoint idx =
        let
          val h = haltonPoint (idx, d - 1)
          fun step (i, fProd) =
            if i >= d then fProd
            else
              let
                val lii = RealVector.sub (lv, i * d + i)
                fun sumOff (j, s) =
                  if j >= i then s
                  else sumOff (j + 1, s + RealVector.sub (lv, i * d + j) * RealArray.sub (yArr, j))
                val hi = (RealVector.sub (b, i) - sumOff (0, 0.0)) / lii
                val ei = Dist.cdf stdNorm hi
                val fProd' = fProd * ei
              in
                if i < d - 1 then
                  let
                    val w = Vector.sub (h, i) * ei
                    val yVal = if w <= 1.0e~15 then ~8.0 else if w >= 1.0 - 1.0e~15 then 8.0 else Dist.quantile stdNorm w
                  in
                    RealArray.update (yArr, i, yVal);
                    step (i + 1, fProd')
                  end
                else fProd'
              end
        in
          step (0, 1.0)
        end
      fun avgLoop (k, acc) =
        if k >= nPts then acc / Real.fromInt nPts
        else avgLoop (k + 1, acc + evalPoint k)
    in
      clampProb (avgLoop (0, 0.0))
    end

  fun bivNormalCdf (z1 : real, z2 : real, rho : real) : real =
    let
      val stdNorm = Dist.Normal {mu = 0.0, sigma = 1.0}
      val p1 = Dist.cdf stdNorm z1
      val p2 = Dist.cdf stdNorm z2
    in
      if Real.== (rho, 0.0) then p1 * p2
      else if Real.>= (rho, 1.0 - 1.0e~15) then Real.min (p1, p2)
      else if Real.<= (rho, ~1.0 + 1.0e~15) then Real.max (0.0, p1 + p2 - 1.0)
      else
        let
          fun integrand r =
            let val omr2 = 1.0 - r * r
            in
              Math.exp (~(z1 * z1 - 2.0 * r * z1 * z2 + z2 * z2) / (2.0 * omr2))
              / (twoPi * Math.sqrt omr2)
            end
          val res = Integrate.quad Integrate.defaultQuadOpts (integrand, Integrate.Finite 0.0, Integrate.Finite rho)
        in
          clampProb (p1 * p2 + #value res)
        end
    end

  fun bivTCdf (t1 : real, t2 : real, df : real, rho : real) : real =
    let
      val td = Dist.StudentT {df = df}
      val p1 = Dist.cdf td t1
      val p2 = Dist.cdf td t2
    in
      if Real.>= (rho, 1.0 - 1.0e~15) then Real.min (p1, p2)
      else if Real.<= (rho, ~1.0 + 1.0e~15) then Real.max (0.0, p1 + p2 - 1.0)
      else
        (* Integrate over S ~ ChiSquare(df)/df via outer conditional bivariate normal *)
        let
          val chi = Dist.ChiSquare {df = df}
          fun integrand u =
            if u <= 1.0e~12 orelse u >= 1.0 - 1.0e~12 then 0.0
            else
              let val s = Math.sqrt (Dist.quantile chi u / df)
              in bivNormalCdf (t1 * s, t2 * s, rho) end
          val res = Integrate.quad {absTol = 1.0e~8, relTol = 1.0e~8, maxSubdivisions = 80}
            (integrand, Integrate.Finite 0.0, Integrate.Finite 1.0)
        in
          clampProb (#value res)
        end
    end

  fun genzTCdf (df : real, chol : Tensor.f64, tVec : RealVector.vector) : real =
    let
      val d = RealVector.length tVec
      val chi = Dist.ChiSquare {df = df}
      val lv = Tensor.toRealVector chol
      val stdNorm = Dist.Normal {mu = 0.0, sigma = 1.0}
      val nPts = 2048
      val yArr = RealArray.array (d, 0.0)
      fun evalPoint idx =
        let
          val h = haltonPoint (idx, d)
          val uChi = Real.max (1.0e~12, Real.min (1.0 - 1.0e~12, Vector.sub (h, d - 1)))
          val s = Math.sqrt (Dist.quantile chi uChi / df)
          fun step (i, fProd) =
            if i >= d then fProd
            else
              let
                val lii = RealVector.sub (lv, i * d + i)
                fun sumOff (j, acc) =
                  if j >= i then acc
                  else sumOff (j + 1, acc + RealVector.sub (lv, i * d + j) * RealArray.sub (yArr, j))
                val hi = (s * RealVector.sub (tVec, i) - sumOff (0, 0.0)) / lii
                val ei = Dist.cdf stdNorm hi
                val fProd' = fProd * ei
              in
                if i < d - 1 then
                  let
                    val w = Vector.sub (h, i) * ei
                    val yVal = if w <= 1.0e~15 then ~8.0 else if w >= 1.0 - 1.0e~15 then 8.0 else Dist.quantile stdNorm w
                  in
                    RealArray.update (yArr, i, yVal);
                    step (i + 1, fProd')
                  end
                else fProd'
              end
        in
          step (0, 1.0)
        end
      fun avgLoop (k, acc) =
        if k >= nPts then acc / Real.fromInt nPts
        else avgLoop (k + 1, acc + evalPoint k)
    in
      clampProb (avgLoop (0, 0.0))
    end

  fun copulaCdf (c : copula_t) (u : Tensor.f64) : real =
    translateBoundary (fn () =>
      let
        val () = validateCopula c
        val uv = checkCopulaPoint ("copulaCdf", c, u)
        val d = RealVector.length uv
        val hasZero =
          let fun lp i = i < d andalso (RealVector.sub (uv, i) <= 0.0 orelse lp (i + 1))
          in lp 0 end
      in
        if hasZero then 0.0
        else
          case c of
            GaussianCopula {corr} =>
              let
                val (_, chol) = validateCorrMatrix ("GaussianCopula.corr", corr)
                val stdNorm = Dist.Normal {mu = 0.0, sigma = 1.0}
              in
                if d = 2 then
                  let
                    val u1 = RealVector.sub (uv, 0)
                    val u2 = RealVector.sub (uv, 1)
                  in
                    if Real.>= (u1, 1.0) then u2
                    else if Real.>= (u2, 1.0) then u1
                    else bivNormalCdf (Dist.quantile stdNorm u1, Dist.quantile stdNorm u2, Tensor.get (corr, [0, 1]))
                  end
                else
                  let
                    val b = RealVector.map (fn ui =>
                      if ui >= 1.0 then 12.0 else Dist.quantile stdNorm ui) uv
                  in
                    genzGaussianCdf (chol, b)
                  end
              end
          | TCopula {df, corr} =>
              let
                val (_, chol) = validateCorrMatrix ("TCopula.corr", corr)
                val td = Dist.StudentT {df = df}
              in
                if d = 2 then
                  let
                    val u1 = RealVector.sub (uv, 0)
                    val u2 = RealVector.sub (uv, 1)
                  in
                    if Real.>= (u1, 1.0) then u2
                    else if Real.>= (u2, 1.0) then u1
                    else bivTCdf (Dist.quantile td u1, Dist.quantile td u2, df, Tensor.get (corr, [0, 1]))
                  end
                else
                  let
                    val tVec = RealVector.map (fn ui =>
                      if ui >= 1.0 then 1.0e6 else Dist.quantile td ui) uv
                  in
                    genzTCdf (df, chol, tVec)
                  end
              end
          | Clayton {theta} =>
              let
                val u1 = RealVector.sub (uv, 0)
                val u2 = RealVector.sub (uv, 1)
              in
                if Real.>= (u1, 1.0) then u2
                else if Real.>= (u2, 1.0) then u1
                else
                  let
                    val a = ~theta * Math.ln u1
                    val b = ~theta * Math.ln u2
                    val m = Real.max (a, Real.max (b, 0.0))
                    val s = Math.exp (a - m) + Math.exp (b - m) - Math.exp (~m)
                  in
                    clampProb (Math.exp (~(1.0 / theta) * (m + Math.ln s)))
                  end
              end
          | Gumbel {theta} =>
              let
                val u1 = RealVector.sub (uv, 0)
                val u2 = RealVector.sub (uv, 1)
              in
                if Real.>= (u1, 1.0) then u2
                else if Real.>= (u2, 1.0) then u1
                else
                  let
                    val x = ~(Math.ln u1)
                    val y = ~(Math.ln u2)
                    val m = Real.max (x, y)
                    val s =
                      if Real.== (m, 0.0) then 0.0
                      else m * Math.pow (Math.pow (x / m, theta) + Math.pow (y / m, theta), 1.0 / theta)
                  in
                    clampProb (Math.exp (~s))
                  end
              end
          | Frank {theta} =>
              let
                val u1 = RealVector.sub (uv, 0)
                val u2 = RealVector.sub (uv, 1)
              in
                if Real.>= (u1, 1.0) then u2
                else if Real.>= (u2, 1.0) then u1
                else if Real.abs theta <= 1.0 then
                  let
                    val num = Special.expm1 (~theta * u1) * Special.expm1 (~theta * u2)
                    val den = Special.expm1 (~theta)
                  in
                    clampProb (~(1.0 / theta) * Special.log1p (num / den))
                  end
                else if theta > 1.0 then
                  let
                    val a = theta * Real.min (u1, u2)
                    val b = theta * Real.max (u1, u2)
                    val logNum = ~a + logAddExp (Special.log1mexp (theta - a), ~(b - a) + Special.log1mexp a)
                    val logDen = Special.log1mexp theta
                  in
                    clampProb (~(logNum - logDen) / theta)
                  end
                else
                  let
                    val al = ~theta
                    val lArg =
                      al * (u1 + u2 - 1.0)
                      + Special.log1mexp (al * u1)
                      + Special.log1mexp (al * u2)
                      - Special.log1mexp al
                  in
                    clampProb (Special.log1pexp lArg / al)
                  end
              end
      end)

  fun sampleStableAlpha (alpha : real, g : Random.gen) : real * Random.gen =
    if Real.>= (alpha, 1.0 - 1.0e~12) then (1.0, g)
    else
      let
        (* Kanter (1975) / Chambers-Mallows-Stuck positive alpha-stable variate with Laplace transform exp(-t^alpha). *)
        val (u, g1) = randOpen01 g
        val (w, g2) = randOpen01 g1
        val phi = Math.pi * (u - 0.5)
        val e = ~(Math.ln w)
        val cPhi = Math.cos phi
        val oma = 1.0 - alpha
        val phiP = phi + 0.5 * Math.pi
        val s = Math.sin (alpha * phiP) / Math.pow (cPhi, 1.0 / alpha)
        val c = Math.pow (Math.cos (phi - alpha * phiP) / e, oma / alpha)
      in
        (s * c, g2)
      end

  fun sampleCopula (c : copula_t) (n : int, g : Random.gen) : Tensor.f64 * Random.gen =
    translateBoundary (fn () =>
      let
        val () = validateCopula c
        val () =
          if n < 0 then StatsError.fail (StatsError.InvalidConfig, "sampleCopula: count must be >= 0")
          else if n > #maxSamples lim then StatsError.fail (StatsError.LimitExceeded, "sampleCopula: count exceeds maxSamples")
          else ()
        val d = copulaDim c
        val bytes = IntInf.* (IntInf.* (IntInf.fromInt n, IntInf.fromInt d), IntInf.fromInt 8)
        val () =
          if bytes > #maxBytes lim then
            StatsError.fail (StatsError.LimitExceeded, "sampleCopula: output allocation exceeds maxBytes")
          else ()
        val arr = RealArray.array (n * d, 0.0)
      in
        case c of
          GaussianCopula {corr} =>
            let
              val (_, chol) = validateCorrMatrix ("GaussianCopula.corr", corr)
              val stdNorm = Dist.Normal {mu = 0.0, sigma = 1.0}
              val zeroMean = Tensor.zeros TensorDtype.f64 [d]
              val mv = MvNormal {mean = zeroMean, chol = chol}
              fun loop (i, curG) =
                if i >= n then curG
                else
                  let
                    val (z, g') = sampleMvValidated mv curG
                    val zv = Tensor.toRealVector z
                    val off = i * d
                    fun put j =
                      if j >= d then ()
                      else (RealArray.update (arr, off + j, Dist.cdf stdNorm (RealVector.sub (zv, j))); put (j + 1))
                  in
                    put 0;
                    loop (i + 1, g')
                  end
              val g' = loop (0, g)
            in
              (Tensor.fromRealVector ([n, d], RealArray.vector arr), g')
            end
        | TCopula {df, corr} =>
            let
              val (_, chol) = validateCorrMatrix ("TCopula.corr", corr)
              val td = Dist.StudentT {df = df}
              val zeroMean = Tensor.zeros TensorDtype.f64 [d]
              val mv = MvStudentT {df = df, mean = zeroMean, chol = chol}
              fun loop (i, curG) =
                if i >= n then curG
                else
                  let
                    val (t, g') = sampleMvValidated mv curG
                    val tv = Tensor.toRealVector t
                    val off = i * d
                    fun put j =
                      if j >= d then ()
                      else (RealArray.update (arr, off + j, Dist.cdf td (RealVector.sub (tv, j))); put (j + 1))
                  in
                    put 0;
                    loop (i + 1, g')
                  end
              val g' = loop (0, g)
            in
              (Tensor.fromRealVector ([n, d], RealArray.vector arr), g')
            end
        | Clayton {theta} =>
            let
              fun loop (i, curG) =
                if i >= n then curG
                else
                  let
                    val (v, g1) = drawStdGamma (1.0 / theta, curG)
                    val (w1, g2) = randOpen01 g1
                    val (w2, g3) = randOpen01 g2
                    val e1 = ~(Math.ln w1)
                    val e2 = ~(Math.ln w2)
                    val u1 = Math.pow (1.0 + e1 / v, ~1.0 / theta)
                    val u2 = Math.pow (1.0 + e2 / v, ~1.0 / theta)
                  in
                    RealArray.update (arr, 2 * i, u1);
                    RealArray.update (arr, 2 * i + 1, u2);
                    loop (i + 1, g3)
                  end
              val g' = loop (0, g)
            in
              (Tensor.fromRealVector ([n, 2], RealArray.vector arr), g')
            end
        | Gumbel {theta} =>
            let
              val alpha = 1.0 / theta
              fun loop (i, curG) =
                if i >= n then curG
                else
                  let
                    val (v, g1) = sampleStableAlpha (alpha, curG)
                    val (w1, g2) = randOpen01 g1
                    val (w2, g3) = randOpen01 g2
                    val e1 = ~(Math.ln w1)
                    val e2 = ~(Math.ln w2)
                    val u1 = Math.exp (~(Math.pow (e1 / v, alpha)))
                    val u2 = Math.exp (~(Math.pow (e2 / v, alpha)))
                  in
                    RealArray.update (arr, 2 * i, u1);
                    RealArray.update (arr, 2 * i + 1, u2);
                    loop (i + 1, g3)
                  end
              val g' = loop (0, g)
            in
              (Tensor.fromRealVector ([n, 2], RealArray.vector arr), g')
            end
        | Frank {theta} =>
            let
              fun loop (i, curG) =
                if i >= n then curG
                else
                  let
                    val (u1, g1) = randOpen01 curG
                    val (wRaw, g2) = randOpen01 g1
                    val w = Real.max (1.0e~15, Real.min (1.0 - 1.0e~15, wRaw))
                    val u2 =
                      if Real.abs theta < 1.0 then
                        let
                          val em1T = Special.expm1 (~theta)
                          val em1Tu1 = Special.expm1 (~theta * u1)
                          val eu1 = Math.exp (~theta * u1)
                        in
                          ~(1.0 / theta) * Special.log1p ((w * (~em1T)) / (w * em1Tu1 - eu1))
                        end
                      else
                        let
                          val log1mW = Special.log1p (~w)
                          val logW = Math.ln w
                          val aTerm = log1mW - theta * u1
                          val logNum = logAddExp (aTerm, logW - theta)
                          val logDen = logAddExp (aTerm, logW)
                        in
                          ~(logNum - logDen) / theta
                        end
                  in
                    RealArray.update (arr, 2 * i, u1);
                    RealArray.update (arr, 2 * i + 1, Real.max (1.0e~15, Real.min (1.0 - 1.0e~15, u2)));
                    loop (i + 1, g2)
                  end
              val g' = loop (0, g)
            in
              (Tensor.fromRealVector ([n, 2], RealArray.vector arr), g')
            end
      end)

  fun debye1 (x : real) : real =
    if Real.abs x < 1.0e~6 then 1.0 - 0.25 * x + x * x / 36.0
    else if x < 0.0 then debye1 (~x) - 0.5 * x
    else if x >= 40.0 then (Math.pi * Math.pi / 6.0) / x
    else
      let
        fun integrand t =
          if Real.abs t < 1.0e~8 then 1.0 - 0.5 * t + t * t / 12.0
          else t / Special.expm1 t
        val res = Integrate.quad Integrate.defaultQuadOpts (integrand, Integrate.Finite 0.0, Integrate.Finite x)
      in
        #value res / x
      end

  fun frankTauFromTheta (th : real) : real =
    if Real.abs th < 1.0e~6 then th / 9.0 - th * th * th / 900.0
    else if th < 0.0 then ~(frankTauFromTheta (~th))
    else 1.0 - 4.0 * (1.0 - debye1 th) / th

  fun tauToTheta (fam : copula_family, tau : real) : real =
    translateBoundary (fn () =>
      let val () = checkFinite ("tauToTheta.tau", tau)
      in
        case fam of
          CopulaGaussian =>
            if tau <= ~1.0 orelse tau >= 1.0 then
              StatsError.fail (StatsError.InvalidDistribution, "Gaussian tau must lie in (-1, 1)")
            else Math.sin (0.5 * Math.pi * tau)
        | CopulaStudentT =>
            if tau <= ~1.0 orelse tau >= 1.0 then
              StatsError.fail (StatsError.InvalidDistribution, "StudentT tau must lie in (-1, 1)")
            else Math.sin (0.5 * Math.pi * tau)
        | CopulaClayton =>
            if tau <= 0.0 orelse tau >= 1.0 then
              StatsError.fail (StatsError.InvalidDistribution, "Clayton tau must lie in (0, 1)")
            else (2.0 * tau) / (1.0 - tau)
        | CopulaGumbel =>
            if tau < 0.0 orelse tau >= 1.0 then
              StatsError.fail (StatsError.InvalidDistribution, "Gumbel tau must lie in [0, 1)")
            else 1.0 / (1.0 - tau)
        | CopulaFrank =>
            if tau <= ~1.0 orelse tau >= 1.0 orelse Real.abs tau < 1.0e~12 then
              StatsError.fail (StatsError.InvalidDistribution, "Frank tau must lie in (-1, 0) U (0, 1)")
            else
              let
                val (lo, hi) =
                  if tau > 0.0 then
                    let
                      fun expHi (h, s) =
                        if frankTauFromTheta h >= tau orelse s >= 120 then h
                        else expHi (h * 2.0, s + 1)
                    in (1.0e~8, expHi (1.0, 0)) end
                  else
                    let
                      fun expLo (l, s) =
                        if frankTauFromTheta l <= tau orelse s >= 120 then l
                        else expLo (l * 2.0, s + 1)
                    in (expLo (~1.0, 0), ~1.0e~8) end
              in
                #root (Optimize.brent {
                  f = fn th => frankTauFromTheta th - tau,
                  a = lo,
                  b = hi,
                  tol = 1.0e~11,
                  maxIter = 100
                })
              end
      end)

  fun thetaToTau (c : copula_t) : real =
    translateBoundary (fn () =>
      let val () = validateCopula c
      in
        case c of
          GaussianCopula {corr} => (2.0 / Math.pi) * Math.asin (Tensor.get (corr, [0, 1]))
        | TCopula {corr, ...} => (2.0 / Math.pi) * Math.asin (Tensor.get (corr, [0, 1]))
        | Clayton {theta} => theta / (theta + 2.0)
        | Gumbel {theta} => 1.0 - 1.0 / theta
        | Frank {theta} => frankTauFromTheta theta
      end)

  (* Empirical pseudo-observations u_{ij} = midrank(x_{ij}) / (n + 1) *)
  fun pseudoObservations (x : Tensor.f64) : int * int * RealVector.vector =
    case Tensor.shape x of
      [n, d] =>
        if n < 3 then
          StatsError.fail (StatsError.InsufficientData, "fitCopula requires at least 3 observations")
        else if d < 2 then
          StatsError.fail (StatsError.InvalidInput, "fitCopula requires at least 2 variables")
        else if n > #maxSamples lim orelse d > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, "fitCopula input exceeds limits")
        else
          let
            val xv = checkFiniteTensor ("fitCopula.u", x)
            val ranks = Tensor.argsort {axis = 0, descending = false} x
            val invRankMat = RealArray.array (n * d, 0.0)
            val denom = Real.fromInt (n + 1)
            fun fillCol j =
              if j >= d then ()
              else
                let
                  fun putPos pos =
                    if pos >= n then ()
                    else
                      let
                        val r0 = Int64.toInt (Tensor.get (ranks, [pos, j]))
                        val v0 = RealVector.sub (xv, r0 * d + j)
                        fun findEnd p =
                          if p < n andalso Real.== (RealVector.sub (xv, Int64.toInt (Tensor.get (ranks, [p, j])) * d + j), v0) then
                            findEnd (p + 1)
                          else p
                        val stopPos = findEnd (pos + 1)
                        val midRank = 0.5 * (Real.fromInt (pos + 1) + Real.fromInt stopPos) / denom
                        fun assign k =
                          if k >= stopPos then ()
                          else
                            let val rowIdx = Int64.toInt (Tensor.get (ranks, [k, j]))
                            in
                              RealArray.update (invRankMat, rowIdx * d + j, midRank);
                              assign (k + 1)
                            end
                      in
                        assign pos;
                        putPos stopPos
                      end
                in
                  putPos 0;
                  fillCol (j + 1)
                end
            val () = fillCol 0
          in
            (n, d, RealArray.vector invRankMat)
          end
    | _ => StatsError.fail (StatsError.ShapeMismatch, "fitCopula expects rank-2 [n, d] tensor")

  (* Knight (1966) O(n log n) Kendall's tau-b between columns c1 and c2. *)
  fun kendallTauPair (u : RealVector.vector, n : int, d : int, c1 : int, c2 : int) : real =
    let
      val pairs = Array.tabulate (n, fn i => (RealVector.sub (u, i * d + c1), RealVector.sub (u, i * d + c2)))
      val () = ArraySort.sortInPlace (fn ((x1, y1), (x2, y2)) =>
        case Real.compare (x1, x2) of
          EQUAL => Real.compare (y1, y2)
        | ord => ord) pairs
      fun scanX (i, tx, txy) =
        if i >= n then (tx, txy)
        else
          let
            val xi = #1 (Array.sub (pairs, i))
            fun findEndX j =
              if j < n andalso Real.== (#1 (Array.sub (pairs, j)), xi) then findEndX (j + 1) else j
            val jEnd = findEndX (i + 1)
            val m = jEnd - i
            val tx' = tx + IntInf.fromInt m * IntInf.fromInt (m - 1) div 2
            fun scanXY (k, accXY) =
              if k >= jEnd then accXY
              else
                let
                  val yk = #2 (Array.sub (pairs, k))
                  fun findEndY l =
                    if l < jEnd andalso Real.== (#2 (Array.sub (pairs, l)), yk) then findEndY (l + 1) else l
                  val lEnd = findEndY (k + 1)
                  val mxy = lEnd - k
                in
                  scanXY (lEnd, accXY + IntInf.fromInt mxy * IntInf.fromInt (mxy - 1) div 2)
                end
          in
            scanX (jEnd, tx', if m > 1 then scanXY (i, txy) else txy)
          end
      val (tx, txy) = scanX (0, 0, 0)
      val yArr = RealArray.tabulate (n, fn i => #2 (Array.sub (pairs, i)))
      val tmp = RealArray.array (n, 0.0)
      fun mergeSort (lo, hi) : IntInf.int =
        if hi - lo <= 1 then 0
        else
          let
            val mid = lo + (hi - lo) div 2
            val invL = mergeSort (lo, mid)
            val invR = mergeSort (mid, hi)
            fun merge (i, j, k, inv) =
              if i >= mid andalso j >= hi then inv
              else if i >= mid then
                (RealArray.update (tmp, k, RealArray.sub (yArr, j)); merge (i, j + 1, k + 1, inv))
              else if j >= hi then
                (RealArray.update (tmp, k, RealArray.sub (yArr, i)); merge (i + 1, j, k + 1, inv))
              else if RealArray.sub (yArr, i) <= RealArray.sub (yArr, j) then
                (RealArray.update (tmp, k, RealArray.sub (yArr, i)); merge (i + 1, j, k + 1, inv))
              else
                (RealArray.update (tmp, k, RealArray.sub (yArr, j));
                 merge (i, j + 1, k + 1, inv + IntInf.fromInt (mid - i)))
            val invM = merge (lo, mid, lo, invL + invR)
            fun copyBack k =
              if k >= hi then ()
              else (RealArray.update (yArr, k, RealArray.sub (tmp, k)); copyBack (k + 1))
          in
            copyBack lo;
            invM
          end
      val disc = mergeSort (0, n)
      fun scanY (i, ty) =
        if i >= n then ty
        else
          let
            val yi = RealArray.sub (yArr, i)
            fun findEndY j =
              if j < n andalso Real.== (RealArray.sub (yArr, j), yi) then findEndY (j + 1) else j
            val jEnd = findEndY (i + 1)
            val m = jEnd - i
          in
            scanY (jEnd, ty + IntInf.fromInt m * IntInf.fromInt (m - 1) div 2)
          end
      val ty = scanY (0, 0)
      val tot = IntInf.fromInt n * IntInf.fromInt (n - 1) div 2
      val s = tot - tx - ty + txy - 2 * disc
      val n1 = tot - tx
      val n2 = tot - ty
    in
      if n1 <= 0 orelse n2 <= 0 then 0.0
      else Real.fromLargeInt s / Math.sqrt (Real.fromLargeInt n1 * Real.fromLargeInt n2)
    end

  fun fitCorrFromPseudo (u : RealVector.vector, n : int, d : int) : Tensor.f64 =
    let
      val stdNorm = Dist.Normal {mu = 0.0, sigma = 1.0}
      val zArr = RealArray.tabulate (n * d, fn idx => Dist.quantile stdNorm (RealVector.sub (u, idx)))
      val cArr = RealArray.array (d * d, 0.0)
      fun fillCorr (a, b) =
        if a >= d then ()
        else if b > a then fillCorr (a + 1, 0)
        else if a = b then (
          RealArray.update (cArr, a * d + a, 1.0);
          fillCorr (a, b + 1)
        ) else
          let
            fun sumProd (i, sa, sb, saa, sbb, sab) =
              if i >= n then
                let
                  val fnN = Real.fromInt n
                  val va = saa - sa * sa / fnN
                  val vb = sbb - sb * sb / fnN
                  val r = if va > 0.0 andalso vb > 0.0 then (sab - sa * sb / fnN) / Math.sqrt (va * vb) else 0.0
                in
                  Real.max (~0.999, Real.min (0.999, r))
                end
              else
                let
                  val za = RealArray.sub (zArr, i * d + a)
                  val zb = RealArray.sub (zArr, i * d + b)
                in
                  sumProd (i + 1, sa + za, sb + zb, saa + za * za, sbb + zb * zb, sab + za * zb)
                end
            val r = sumProd (0, 0.0, 0.0, 0.0, 0.0, 0.0)
          in
            RealArray.update (cArr, a * d + b, r);
            RealArray.update (cArr, b * d + a, r);
            fillCorr (a, b + 1)
          end
      val () = fillCorr (0, 0)
      val rawCorr = Tensor.fromRealVector ([d, d], RealArray.vector cArr)
      (* Ensure SPD via eigenvalue floor if needed *)
      val {values, vectors} = Lapack.eigh {uplo = Lapack.Lower} rawCorr
      val evals = Tensor.toRealVector values
      val minEig = RealVector.foldl Real.min Real.posInf evals
    in
      if minEig > 1.0e~6 then rawCorr
      else
        let
          val clipped = RealVector.map (fn e => Real.max (1.0e~4, e)) evals
          val dMat = Tensor.diag (Tensor.fromRealVector ([d], clipped), 0)
          val spd = Blas.matmul (Blas.matmul (vectors, dMat), Tensor.transpose vectors)
          val sv = Tensor.toRealVector spd
          val diagSqrt = Vector.tabulate (d, fn i => Math.sqrt (RealVector.sub (sv, i * d + i)))
          val normArr = RealArray.tabulate (d * d, fn idx =>
            let val r = idx div d val c = idx mod d
            in if r = c then 1.0 else RealVector.sub (sv, idx) / (Vector.sub (diagSqrt, r) * Vector.sub (diagSqrt, c)) end)
        in
          Tensor.fromRealVector ([d, d], RealArray.vector normArr)
        end
    end

  fun fitCopula (fam : copula_family) (uInput : Tensor.f64) : copula_t =
    translateBoundary (fn () =>
      let val (n, d, u) = pseudoObservations uInput
      in
        case fam of
          CopulaGaussian =>
            GaussianCopula {corr = fitCorrFromPseudo (u, n, d)}
        | CopulaStudentT =>
            let
              val corr = fitCorrFromPseudo (u, n, d)
              val (_, chol) = validateCorrMatrix ("TCopula.corr", corr)
              val uRows = List.tabulate (n, fn i =>
                Tensor.fromRealVector ([d], RealVector.tabulate (d, fn j => RealVector.sub (u, i * d + j))))
              (* Profile likelihood over nu = 2 + exp(eta) *)
              fun nllNu (v : RealVector.vector) =
                let
                  val eta = RealVector.sub (v, 0)
                  val df = 2.0 + Math.exp (Real.max (~5.0, Real.min (6.0, eta)))
                  val td = Dist.StudentT {df = df}
                  val sumLl = List.foldl (fn (ui, acc) =>
                    let
                      val uv = Tensor.toRealVector ui
                      val tVec = RealVector.map (fn p => Dist.quantile td p) uv
                      val lpJoint = mvLogPdf (MvStudentT {df = df, mean = Tensor.zeros TensorDtype.f64 [d], chol = chol})
                                      (Tensor.fromRealVector ([d], tVec))
                      val lpMarg = RealVector.foldl (fn (ti, a) => a + Dist.logPdf td ti) 0.0 tVec
                    in
                      acc + lpJoint - lpMarg
                    end) 0.0 uRows
                in
                  if Real.isFinite sumLl then ~sumLl else 1.0e100
                end
              val opt = Optimize.lbfgs {
                objective = nllNu,
                grad = fn v => fdGrad (nllNu, v),
                initial = RealVector.fromList [Math.ln 6.0],
                historySize = 5,
                gradTol = 1.0e~6,
                stepTol = 1.0e~8,
                maxIter = 40
              }
              val dfHat = 2.0 + Math.exp (Real.max (~5.0, Real.min (6.0, RealVector.sub (#params opt, 0))))
            in
              TCopula {df = dfHat, corr = corr}
            end
        | CopulaClayton =>
            let
              val () = if d <> 2 then StatsError.fail (StatsError.ShapeMismatch, "Clayton copula requires 2 columns") else ()
              val tau = Real.max (0.02, Real.min (0.95, kendallTauPair (u, n, 2, 0, 1)))
              val th0 = tauToTheta (CopulaClayton, tau)
              fun nll (v : RealVector.vector) =
                let
                  val th = Math.exp (Real.max (~8.0, Real.min (6.0, RealVector.sub (v, 0))))
                  val cop = Clayton {theta = th}
                  fun lp (i, acc) =
                    if i >= n then acc
                    else
                      let val pt = Tensor.fromRealVector ([2], RealVector.fromList [RealVector.sub (u, 2*i), RealVector.sub (u, 2*i+1)])
                      in lp (i + 1, acc + copulaLogPdf cop pt) end
                  val ll = lp (0, 0.0)
                in
                  if Real.isFinite ll then ~ll else 1.0e100
                end
              val opt = Optimize.lbfgs {
                objective = nll, grad = fn v => fdGrad (nll, v),
                initial = RealVector.fromList [Math.ln th0], historySize = 5,
                gradTol = 1.0e~7, stepTol = 1.0e~10, maxIter = 50
              }
            in
              Clayton {theta = Math.exp (Real.max (~8.0, Real.min (6.0, RealVector.sub (#params opt, 0))))}
            end
        | CopulaGumbel =>
            let
              val () = if d <> 2 then StatsError.fail (StatsError.ShapeMismatch, "Gumbel copula requires 2 columns") else ()
              val tau = Real.max (0.0, Real.min (0.95, kendallTauPair (u, n, 2, 0, 1)))
              val th0 = Real.max (1.01, tauToTheta (CopulaGumbel, tau))
              fun nll (v : RealVector.vector) =
                let
                  val th = 1.0 + Math.exp (Real.max (~8.0, Real.min (5.0, RealVector.sub (v, 0))))
                  val cop = Gumbel {theta = th}
                  fun lp (i, acc) =
                    if i >= n then acc
                    else
                      let val pt = Tensor.fromRealVector ([2], RealVector.fromList [RealVector.sub (u, 2*i), RealVector.sub (u, 2*i+1)])
                      in lp (i + 1, acc + copulaLogPdf cop pt) end
                  val ll = lp (0, 0.0)
                in
                  if Real.isFinite ll then ~ll else 1.0e100
                end
              val opt = Optimize.lbfgs {
                objective = nll, grad = fn v => fdGrad (nll, v),
                initial = RealVector.fromList [Math.ln (th0 - 1.0)], historySize = 5,
                gradTol = 1.0e~7, stepTol = 1.0e~10, maxIter = 50
              }
            in
              Gumbel {theta = 1.0 + Math.exp (Real.max (~8.0, Real.min (5.0, RealVector.sub (#params opt, 0))))}
            end
        | CopulaFrank =>
            let
              val () = if d <> 2 then StatsError.fail (StatsError.ShapeMismatch, "Frank copula requires 2 columns") else ()
              val tau = kendallTauPair (u, n, 2, 0, 1)
              val tauClamped =
                if Real.abs tau < 0.02 then (if tau >= 0.0 then 0.02 else ~0.02)
                else Real.max (~0.95, Real.min (0.95, tau))
              val th0 = tauToTheta (CopulaFrank, tauClamped)
              fun nll (v : RealVector.vector) =
                let
                  val th = RealVector.sub (v, 0)
                in
                  if Real.abs th < 1.0e~6 then 1.0e100
                  else
                    let
                      val cop = Frank {theta = th}
                      fun lp (i, acc) =
                        if i >= n then acc
                        else
                          let val pt = Tensor.fromRealVector ([2], RealVector.fromList [RealVector.sub (u, 2*i), RealVector.sub (u, 2*i+1)])
                          in lp (i + 1, acc + copulaLogPdf cop pt) end
                      val ll = lp (0, 0.0)
                    in
                      if Real.isFinite ll then ~ll else 1.0e100
                    end
                end
              val opt = Optimize.lbfgs {
                objective = nll, grad = fn v => fdGrad (nll, v),
                initial = RealVector.fromList [th0], historySize = 5,
                gradTol = 1.0e~7, stepTol = 1.0e~10, maxIter = 50
              }
              val thHat = RealVector.sub (#params opt, 0)
            in
              Frank {theta = if Real.abs thHat < 1.0e~6 then th0 else thHat}
            end
      end)

  val bivNormalCdf = StatsMvProb.bivNormalCdf
  val mvNormalCdf = StatsMvProb.mvNormalCdf
  val mvStudentTCdf = StatsMvProb.mvStudentTCdf
  val studentizedRangeCdf = StatsMvProb.studentizedRangeCdf
  val studentizedRangeQuantile = StatsMvProb.studentizedRangeQuantile
  val ksDistCdf = StatsMvProb.ksDistCdf
  val ksDistSf = StatsMvProb.ksDistSf
  val andersonDarlingCdf = StatsMvProb.andersonDarlingCdf
  val andersonDarlingSf = StatsMvProb.andersonDarlingSf
end
