(* Time series diagnostics, seasonal decomposition, ARIMA/SARIMAX/autoArima/ETS
   forecasting, VAR/SVAR/IRF/FEVD/Johansen/VECM multivariate analysis, and
   ARCH-LM, GARCH/EGARCH/GJR-GARCH/APARCH, and DCC-GARCH volatility models.

   Implements: TIME_SERIES *)
structure TimeSeries :> TIME_SERIES =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure L = Lapack
  structure B = Blas

  datatype trend_spec =
      TrendNone
    | TrendConst
    | TrendConstTrend

  datatype decomp_kind =
      Additive
    | Multiplicative

  type arima_order = {p : int, d : int, q : int}
  type seasonal_order = {P : int, D : int, Q : int, s : int}

  type arima_fit = {
    order : arima_order,
    seasonal : seasonal_order,
    hasTrend : bool,
    n : int,
    nEff : int,
    nExog : int,
    yOrig : RealVector.vector,
    yDiff : RealVector.vector,
    exogOrig : RealVector.vector option,
    ar : RealVector.vector,
    ma : RealVector.vector,
    sar : RealVector.vector,
    sma : RealVector.vector,
    trendVal : real option,
    exogParams : RealVector.vector option,
    seVec : RealVector.vector,
    paramNames : string vector,
    paramVals : RealVector.vector,
    residuals : RealVector.vector,
    fitted : RealVector.vector,
    sigma2 : real,
    logLik : real,
    aic : real,
    aicc : real,
    bic : real,
    converged : bool,
    rDim : int,
    forecastState : RealVector.vector,
    forecastCov : RealVector.vector
  }

  datatype ets_error =
      EtsAdd
    | EtsMul

  datatype ets_trend =
      EtsTrendNone
    | EtsTrendAdd
    | EtsTrendAddDamped

  datatype ets_seasonal =
      EtsSeasNone
    | EtsSeasAdd
    | EtsSeasMul

  type ets_fit = {
    error : ets_error,
    trend : ets_trend,
    seasonal : ets_seasonal,
    period : int,
    alpha : real,
    beta : real option,
    gamma : real option,
    phi : real option,
    sigma2 : real,
    logLik : real,
    aic : real,
    aicc : real,
    bic : real,
    converged : bool,
    y : RealVector.vector,
    fitted : RealVector.vector,
    residuals : RealVector.vector,
    finalLevel : real,
    finalSlope : real,
    finalSeasonal : RealVector.vector
  }

  type var_fit = {
    lags : int,
    k : int,
    nObs : int,
    nTotal : int,
    trend : trend_spec,
    nExog : int,
    y : RealVector.vector,
    exog : RealVector.vector option,
    coefs : RealVector.vector,      (* [lags * k * k] *)
    intercept : RealVector.vector option,
    trendSlope : RealVector.vector option,
    exogCoefs : RealVector.vector option,
    cov : RealVector.vector,        (* [k * k] df-adjusted *)
    covMl : RealVector.vector,      (* [k * k] ML *)
    residuals : RealVector.vector,  (* [nObs * k] *)
    logLik : real,
    aic : real,
    bic : real,
    hqic : real,
    fpe : real,
    isStable : bool
  }

  datatype svar_kind =
      ShortRun
    | LongRun

  type svar_fit = {
    kind : svar_kind,
    aMask : RealVector.vector option,
    bMask : RealVector.vector option,
    varFit : var_fit,
    aMat : RealVector.vector,
    bMat : RealVector.vector,
    impact : RealVector.vector,
    logLik : real
  }

  type vecm_fit = {
    rank : int,
    lags : int,
    detOrder : int,
    k : int,
    nObs : int,
    y : RealVector.vector,
    alpha : RealVector.vector,  (* [k * rank] *)
    beta : RealVector.vector,   (* [k * rank] *)
    gamma : RealVector.vector,  (* [(lags - 1) * k * k] *)
    constVec : RealVector.vector option,
    trendVec : RealVector.vector option,
    cov : RealVector.vector,    (* [k * k] *)
    logLik : real,
    aic : real,
    bic : real
  }

  datatype garch_model =
      Garch
    | Egarch
    | GjrGarch
    | Aparch

  datatype garch_dist =
      InnovNormal
    | InnovStudentT
    | InnovSkewT
    | InnovGed

  type garch_fit = {
    model : garch_model,
    dist : garch_dist,
    p : int,
    q : int,
    meanOrder : int,
    includeMean : bool,
    n : int,
    y : RealVector.vector,
    mu : real,
    ar : RealVector.vector,
    omega : real,
    alpha : RealVector.vector,
    gamma : RealVector.vector,
    beta : RealVector.vector,
    delta : real,
    shapeNu : real option,
    skewLam : real option,
    paramNames : string vector,
    paramVals : RealVector.vector,
    hessianSe : RealVector.vector,
    qmlSe : RealVector.vector,
    volatility : RealVector.vector,
    residuals : RealVector.vector,
    stdResiduals : RealVector.vector,
    logLik : real,
    aic : real,
    bic : real,
    persistence : real,
    converged : bool
  }

  type dcc_garch_fit = {
    k : int,
    n : int,
    dccA : int,
    dccB : int,
    univariateFits : garch_fit vector,
    dccAlpha : RealVector.vector,
    dccBeta : RealVector.vector,
    qBar : RealVector.vector,
    correlations : RealVector.vector, (* [n * k * k] *)
    covariances : RealVector.vector,  (* [n * k * k] *)
    lastQs : RealVector.vector vector,
    lastZ : RealVector.vector vector,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  val lim = StatsLimits.default
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}
  val lnTwoPi = Math.ln (2.0 * Math.pi)
  val pi = Math.pi

  val translateBoundary = StatsInternal.translateBoundary

  (* ---- Common Validation & Vector/Matrix Helpers ---- *)

  fun checkAlpha (alpha : real) : unit =
    if not (Real.isFinite alpha) orelse alpha <= 0.0 orelse alpha >= 1.0 then
      StatsError.fail (StatsError.InvalidConfig, "alpha must lie in (0, 1)")
    else ()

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

  fun checkSeries1D (name : string, minLen : int, y : Tensor.f64) : int * RealVector.vector =
    case T.shape y of
      [n] =>
        if n = 0 then StatsError.fail (StatsError.EmptyData, name ^ ": empty time series")
        else if n > #maxSamples lim then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": length exceeds maxSamples")
        else if n < minLen then
          StatsError.fail (StatsError.InsufficientData, name ^ ": insufficient observations")
        else
          let val v = T.toRealVector y
          in checkFiniteVec (name, v); (n, v) end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": expected 1-D [n] tensor")

  fun checkSeries2D (name : string, minRows : int, minCols : int, y : Tensor.f64)
      : int * int * RealVector.vector =
    case T.shape y of
      [n, k] =>
        if n = 0 orelse k = 0 then StatsError.fail (StatsError.EmptyData, name ^ ": empty matrix")
        else if n > #maxSamples lim then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": rows exceed maxSamples")
        else if k > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": columns exceed maxFeatures")
        else if n < minRows orelse k < minCols then
          StatsError.fail (StatsError.InsufficientData, name ^ ": insufficient rows or columns")
        else
          let val v = T.toRealVector y
          in checkFiniteVec (name, v); (n, k, v) end
    | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": expected 2-D [n, k] tensor")

  fun lowerString (s : string) : string =
    String.implode (List.map Char.toLower (String.explode s))

  fun meanVec (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun loop (i, acc) = if i >= n then acc else loop (i + 1, acc + RealVector.sub (v, i))
    in
      if n = 0 then 0.0 else loop (0, 0.0) / Real.fromInt n
    end

  fun varVec (v : RealVector.vector, ddof : int) : real =
    let
      val n = RealVector.length v
      val m = meanVec v
      fun loop (i, acc) =
        if i >= n then acc
        else let val d = RealVector.sub (v, i) - m in loop (i + 1, acc + d * d) end
    in
      if n - ddof <= 0 then 0.0 else loop (0, 0.0) / Real.fromInt (n - ddof)
    end

  fun dotSub (a : RealVector.vector, aOff : int, b : RealVector.vector, bOff : int, len : int) : real =
    let
      fun loop (i, acc) =
        if i >= len then acc
        else loop (i + 1, acc + RealVector.sub (a, aOff + i) * RealVector.sub (b, bOff + i))
    in
      loop (0, 0.0)
    end

  fun lstsqSafe (xMat : Tensor.f64, yVec : Tensor.f64) : RealVector.vector * RealVector.vector * real =
    let
      val xShp = T.shape xMat
      val (n, p) =
        case xShp of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch, "design matrix must be 2-D")
      val yCol =
        case T.shape yVec of
          [r] => T.reshape (yVec, [r, 1])
        | [r, _] => yVec
        | _ => StatsError.fail (StatsError.ShapeMismatch, "target must be 1-D or 2-D")
      val {solution, ...} = L.lstsq {rcond = SOME 1.0e~12} (xMat, yCol)
      val beta = T.toRealVector (T.reshape (solution, [p]))
      val yHat = T.toRealVector (T.reshape (B.matmul (xMat, solution), [n]))
      val yOrig = T.toRealVector (T.reshape (yCol, [n]))
      val resid = RealVector.tabulate (n, fn i => RealVector.sub (yOrig, i) - RealVector.sub (yHat, i))
      val rss = RealVector.foldl (fn (r, acc) => acc + r * r) 0.0 resid
    in
      (beta, resid, rss)
    end

  (* Fit OLS y = X * b and also return (X^T X)^+ via SVD/QR for SEs *)
  fun olsWithCov (xMat : Tensor.f64, yVec : Tensor.f64)
      : {beta : RealVector.vector, resid : RealVector.vector, rss : real, se : RealVector.vector} =
    let
      val (n, p) =
        case T.shape xMat of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch, "design matrix must be 2-D")
      val (beta, resid, rss) = lstsqSafe (xMat, yVec)
      val df = Int.max (1, n - p)
      val s2 = rss / Real.fromInt df
      val xtX = B.matmul (T.transpose xMat, xMat)
      val xtxInv = L.pinv {rcond = SOME 1.0e~12} xtX
      val invVec = T.toRealVector xtxInv
      val se = RealVector.tabulate (p, fn j =>
        let val v = s2 * RealVector.sub (invVec, j * p + j)
        in Math.sqrt (if v > 0.0 then v else 0.0) end)
    in
      {beta = beta, resid = resid, rss = rss, se = se}
    end

  fun matInvSpdOrPinv (a : Tensor.f64) : Tensor.f64 =
    let
      val l = L.cholesky {uplo = L.Lower} a
    in
      L.choleskyInv {uplo = L.Lower} l
    end
    handle _ => L.pinv {rcond = SOME 1.0e~12} a

  fun symmetrizeMat (m : RealVector.vector, d : int) : RealVector.vector =
    RealVector.tabulate (d * d, fn idx =>
      let val i = idx div d val j = idx mod d
      in 0.5 * (RealVector.sub (m, i * d + j) + RealVector.sub (m, j * d + i)) end)

  (* ---- Section 1: Diagnostics, Unit-Root Tests & Decomposition ---- *)

  fun acf {maxLag, alpha} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("acf", 2, y)
        val () = checkAlpha alpha
        val () =
          if maxLag < 0 orelse maxLag >= n then
            StatsError.fail (StatsError.InvalidConfig, "acf: maxLag must satisfy 0 <= maxLag < n")
          else if maxLag > #maxLag lim then
            StatsError.fail (StatsError.LimitExceeded, "acf: maxLag exceeds maxLag limit")
          else ()
        val acov = StatsInternal.autocovarianceFft yVec
        val g0 = RealVector.sub (acov, 0)
        val () =
          if g0 <= 0.0 orelse not (Real.isFinite g0) then
            StatsError.fail (StatsError.InvalidInput, "acf: series has zero variance")
          else ()
        val acfVec = RealVector.tabulate (maxLag + 1, fn k =>
          if k = 0 then 1.0
          else Real.max (~1.0, Real.min (1.0, RealVector.sub (acov, k) / g0)))
        val z = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
        val invN = 1.0 / Real.fromInt n
        val seArr = RealArray.array (maxLag + 1, 0.0)
        fun fillSe (k, sumSq) =
          if k > maxLag then ()
          else
            let
              val seK = Math.sqrt (invN * (1.0 + 2.0 * sumSq))
              val rk = RealVector.sub (acfVec, k)
            in
              RealArray.update (seArr, k, seK);
              fillSe (k + 1, sumSq + rk * rk)
            end
        val () = fillSe (1, 0.0)
        val seVec = RealArray.vector seArr
        val loVec = RealVector.map (fn s => ~z * s) seVec
        val hiVec = RealVector.map (fn s => z * s) seVec
      in
        {
          acf = T.fromRealVector ([maxLag + 1], acfVec),
          se = T.fromRealVector ([maxLag + 1], seVec),
          ciLo = T.fromRealVector ([maxLag + 1], loVec),
          ciHi = T.fromRealVector ([maxLag + 1], hiVec)
        }
      end)

  fun pacf {maxLag, alpha, method} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("pacf", 2, y)
        val () = checkAlpha alpha
        val () =
          if maxLag < 1 orelse maxLag >= n then
            StatsError.fail (StatsError.InvalidConfig, "pacf: maxLag must satisfy 1 <= maxLag < n")
          else if maxLag > #maxLag lim then
            StatsError.fail (StatsError.LimitExceeded, "pacf: maxLag exceeds maxLag limit")
          else ()
        val meth = lowerString method
        val z = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
        val seVal = 1.0 / Math.sqrt (Real.fromInt n)
        val pacfVec =
          if meth = "yw" orelse meth = "yule-walker" orelse meth = "yulewalker" then
            let
              val acov = StatsInternal.autocovarianceFft yVec
              val g0 = RealVector.sub (acov, 0)
              val () =
                if g0 <= 0.0 then
                  StatsError.fail (StatsError.InvalidInput, "pacf: series has zero variance")
                else ()
              val rho = RealVector.tabulate (maxLag + 1, fn k => RealVector.sub (acov, k) / g0)
              val phi = RealArray.array (maxLag + 1, 0.0)
              val prevPhi = RealArray.array (maxLag + 1, 0.0)
              val out = RealArray.array (maxLag, 0.0)
              fun durbin (m, vPrev) =
                if m > maxLag then ()
                else
                  let
                    fun sumTerm (j, acc) =
                      if j >= m then acc
                      else sumTerm (j + 1, acc + RealArray.sub (prevPhi, j) * RealVector.sub (rho, m - j))
                    val num = RealVector.sub (rho, m) - sumTerm (1, 0.0)
                    val denom = if Real.abs vPrev > 1.0e~15 then vPrev else 1.0e~15
                    val kMM = Real.max (~0.999999999999, Real.min (0.999999999999, num / denom))
                    val () = RealArray.update (phi, m, kMM)
                    fun updJ j =
                      if j >= m then ()
                      else (
                        RealArray.update (phi, j,
                          RealArray.sub (prevPhi, j) - kMM * RealArray.sub (prevPhi, m - j));
                        updJ (j + 1)
                      )
                    val () = updJ 1
                    fun copyPrev j =
                      if j > m then ()
                      else (RealArray.update (prevPhi, j, RealArray.sub (phi, j)); copyPrev (j + 1))
                    val () = copyPrev 1
                    val () = RealArray.update (out, m - 1, kMM)
                    val vNext = vPrev * (1.0 - kMM * kMM)
                  in
                    durbin (m + 1, vNext)
                  end
              val () = durbin (1, 1.0)
            in
              RealArray.vector out
            end
          else if meth = "ols" then
            RealVector.tabulate (maxLag, fn idx =>
              let
                val k = idx + 1
                val rows = n - k
                val () =
                  if rows <= k + 1 then
                    StatsError.fail (StatsError.InsufficientData, "pacf OLS: insufficient observations for lag")
                  else ()
                val cols = k + 1
                val xArr = RealArray.array (rows * cols, 0.0)
                val yArr = RealArray.array (rows, 0.0)
                fun fill r =
                  if r >= rows then ()
                  else
                    let
                      val t = r + k
                      val () = RealArray.update (yArr, r, RealVector.sub (yVec, t))
                      val () = RealArray.update (xArr, r * cols, 1.0)
                      fun fillLag j =
                        if j > k then ()
                        else (
                          RealArray.update (xArr, r * cols + j, RealVector.sub (yVec, t - j));
                          fillLag (j + 1)
                        )
                    in
                      fillLag 1;
                      fill (r + 1)
                    end
                val () = fill 0
                val (beta, _, _) =
                  lstsqSafe (T.fromRealVector ([rows, cols], RealArray.vector xArr),
                             T.fromRealVector ([rows], RealArray.vector yArr))
              in
                RealVector.sub (beta, k)
              end)
          else
            StatsError.fail (StatsError.InvalidConfig, "pacf: method must be \"yw\" or \"ols\"")
        val seVec = RealVector.tabulate (maxLag, fn _ => seVal)
        val loVec = RealVector.tabulate (maxLag, fn _ => ~z * seVal)
        val hiVec = RealVector.tabulate (maxLag, fn _ => z * seVal)
      in
        {
          pacf = T.fromRealVector ([maxLag], pacfVec),
          se = T.fromRealVector ([maxLag], seVec),
          ciLo = T.fromRealVector ([maxLag], loVec),
          ciHi = T.fromRealVector ([maxLag], hiVec)
        }
      end)

  fun ccf {maxLag, alpha} (x, y) =
    translateBoundary (fn () =>
      let
        val (nx, xVec) = checkSeries1D ("ccf.x", 2, x)
        val (ny, yVec) = checkSeries1D ("ccf.y", 2, y)
        val () =
          if nx <> ny then StatsError.fail (StatsError.ShapeMismatch, "ccf: x and y lengths differ")
          else ()
        val () = checkAlpha alpha
        val () =
          if maxLag < 0 orelse maxLag >= nx then
            StatsError.fail (StatsError.InvalidConfig, "ccf: maxLag must satisfy 0 <= maxLag < n")
          else if maxLag > #maxLag lim then
            StatsError.fail (StatsError.LimitExceeded, "ccf: maxLag exceeds maxLag limit")
          else ()
        val mx = meanVec xVec
        val my = meanVec yVec
        fun sumSq (v, m) =
          RealVector.foldl (fn (a, acc) => let val d = a - m in acc + d * d end) 0.0 v
        val sxx = sumSq (xVec, mx)
        val syy = sumSq (yVec, my)
        val denom = Math.sqrt (sxx * syy)
        val () =
          if denom <= 0.0 orelse not (Real.isFinite denom) then
            StatsError.fail (StatsError.InvalidInput, "ccf: constant input series")
          else ()
        val len = 2 * maxLag + 1
        val lagsVec = Vector.tabulate (len, fn i => Int64.fromInt (i - maxLag))
        val ccfVec = RealVector.tabulate (len, fn i =>
          let
            val k = i - maxLag
            (* Corr(x_{t+k}, y_t) *)
            val tStart = Int.max (0, ~k)
            val tEnd = Int.min (nx, nx - k)
            fun loop (t, acc) =
              if t >= tEnd then acc
              else loop (t + 1, acc + (RealVector.sub (xVec, t + k) - mx) * (RealVector.sub (yVec, t) - my))
          in
            Real.max (~1.0, Real.min (1.0, loop (tStart, 0.0) / denom))
          end)
        val z = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
        val band = z / Math.sqrt (Real.fromInt nx)
        val loVec = RealVector.tabulate (len, fn _ => ~band)
        val hiVec = RealVector.tabulate (len, fn _ => band)
      in
        {
          lags = T.fromVector D.i64 ([len], lagsVec),
          ccf = T.fromRealVector ([len], ccfVec),
          ciLo = T.fromRealVector ([len], loVec),
          ciHi = T.fromRealVector ([len], hiVec)
        }
      end)

  fun ljungBox {lags, fitDf} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("ljungBox", 3, y)
        val () =
          if fitDf < 0 then StatsError.fail (StatsError.InvalidConfig, "ljungBox: fitDf must be >= 0")
          else if List.null lags then StatsError.fail (StatsError.InvalidConfig, "ljungBox: lags cannot be empty")
          else ()
        val maxH = List.foldl (fn (h, m) =>
          if h < 1 orelse h >= n then
            StatsError.fail (StatsError.InvalidConfig, "ljungBox: each lag must satisfy 1 <= h < n")
          else if h > #maxLag lim then
            StatsError.fail (StatsError.LimitExceeded, "ljungBox: lag exceeds maxLag limit")
          else Int.max (h, m)) 0 lags
        val acov = StatsInternal.autocovarianceFft yVec
        val g0 = RealVector.sub (acov, 0)
        val () =
          if g0 <= 0.0 then
            StatsError.fail (StatsError.InvalidInput, "ljungBox: series has zero variance")
          else ()
        val rho = RealVector.tabulate (maxH + 1, fn k => RealVector.sub (acov, k) / g0)
        val nf = Real.fromInt n
        val pref = nf * (nf + 2.0)
        val m = List.length lags
        val lagArr = Array.array (m, Int64.fromInt 0)
        val statArr = RealArray.array (m, 0.0)
        val pArr = RealArray.array (m, 1.0)
        fun evalLags (_, []) = ()
          | evalLags (idx, h :: rest) =
              let
                fun sumQ (k, acc) =
                  if k > h then acc
                  else
                    let val rk = RealVector.sub (rho, k)
                    in sumQ (k + 1, acc + (rk * rk) / Real.fromInt (n - k)) end
                val qStat = pref * sumQ (1, 0.0)
                val df = Int.max (1, h - fitDf)
                val pVal = Dist.sf (Dist.ChiSquare {df = Real.fromInt df}) qStat
              in
                Array.update (lagArr, idx, Int64.fromInt h);
                RealArray.update (statArr, idx, qStat);
                RealArray.update (pArr, idx, pVal);
                evalLags (idx + 1, rest)
              end
        val () = evalLags (0, lags)
      in
        {
          lags = T.fromVector D.i64 ([m], Array.vector lagArr),
          stats = T.fromRealVector ([m], RealArray.vector statArr),
          pValues = T.fromRealVector ([m], RealArray.vector pArr)
        }
      end)

  (* MacKinnon (2010) critical value polynomials: b_inf + b_1/T + b_2/T^2 + b_3/T^3 *)
  fun mackinnonCrit (trend : trend_spec, nObs : int) : real * real * real =
    let
      val t = Real.fromInt (Int.max (1, nObs))
      val invT = 1.0 / t
      val invT2 = invT * invT
      val invT3 = invT2 * invT
      fun eval (b0, b1, b2, b3) = b0 + b1 * invT + b2 * invT2 + b3 * invT3
    in
      case trend of
        TrendNone =>
          (eval (~2.56574, ~2.2358, ~3.627, 0.0),
           eval (~1.94100, ~0.2686, ~3.365, 0.0),
           eval (~1.61682,  0.2656, ~2.714, 0.0))
      | TrendConst =>
          (eval (~3.43035, ~6.5393, ~16.786, ~79.43),
           eval (~2.86154, ~2.8903, ~4.234, ~40.04),
           eval (~2.56677, ~1.5384, ~2.809, 0.0))
      | TrendConstTrend =>
          (eval (~3.95877, ~9.0531, ~28.428, ~134.15),
           eval (~3.41049, ~4.3904, ~9.036, ~45.37),
           eval (~3.12705, ~2.5856, ~3.925, ~22.38))
    end

  (* MacKinnon (1994) approximate p-value for ADF/PP tau statistic *)
  fun mackinnonPValue (trend : trend_spec, stat : real) : real =
    let
      val (tauStar, small, large, maxStat, minStat) =
        case trend of
          TrendNone =>
            (~0.92,
             (0.6344, 1.2378, 0.032496),
             (0.4797, 0.93557, ~0.06999, 0.033066),
             2.74, ~18.83)
        | TrendConst =>
            (~1.61,
             (2.1659, 1.4412, 0.038267),
             (1.7339, 0.93202, ~0.12745, ~0.010368),
             2.74, ~18.83)
        | TrendConstTrend =>
            (~2.14,
             (3.2512, 1.6047, 0.049588),
             (2.5261, 0.61654, ~0.37956, ~0.060285),
             0.70, ~16.18)
    in
      if stat >= maxStat then 1.0
      else if stat <= minStat then 0.0
      else
        let
          val z =
            if stat <= tauStar then
              let val (g0, g1, g2) = small
              in g0 + g1 * stat + g2 * stat * stat end
            else
              let val (g0, g1, g2, g3) = large
              in g0 + g1 * stat + g2 * stat * stat + g3 * stat * stat * stat end
        in
          Real.max (0.0, Real.min (1.0, Dist.cdf stdNormal z))
        end
    end

  fun runAdfAtLag (yVec : RealVector.vector, n : int, lag : int, trend : trend_spec,
                   startIdxOpt : int option)
      : {tStat : real, nObs : int, aic : real, seGamma : real, resid : RealVector.vector,
         sigma2 : real, sDf : real} =
    let
      val startT =
        case startIdxOpt of
          NONE => lag + 1
        | SOME s => Int.max (lag + 1, s)
      val rows = n - startT
      val nDet =
        case trend of
          TrendNone => 0
        | TrendConst => 1
        | TrendConstTrend => 2
      val cols = 1 + nDet + lag
      val () =
        if rows <= cols + 1 then
          StatsError.fail (StatsError.InsufficientData, "adfTest: insufficient observations for lag and trend")
        else ()
      val xArr = RealArray.array (rows * cols, 0.0)
      val dyArr = RealArray.array (rows, 0.0)
      fun fill r =
        if r >= rows then ()
        else
          let
            val t = startT + r
            val off = r * cols
            val dy = RealVector.sub (yVec, t) - RealVector.sub (yVec, t - 1)
            val () = RealArray.update (dyArr, r, dy)
            val () = RealArray.update (xArr, off, RealVector.sub (yVec, t - 1))
            val () =
              case trend of
                TrendNone => ()
              | TrendConst => RealArray.update (xArr, off + 1, 1.0)
              | TrendConstTrend => (
                  RealArray.update (xArr, off + 1, 1.0);
                  RealArray.update (xArr, off + 2, Real.fromInt (t + 1))
                )
            fun fillLag j =
              if j > lag then ()
              else (
                RealArray.update (xArr, off + nDet + j,
                  RealVector.sub (yVec, t - j) - RealVector.sub (yVec, t - j - 1));
                fillLag (j + 1)
              )
          in
            fillLag 1;
            fill (r + 1)
          end
      val () = fill 0
      val {beta, resid, rss, se} =
        olsWithCov (T.fromRealVector ([rows, cols], RealArray.vector xArr),
                    T.fromRealVector ([rows], RealArray.vector dyArr))
      val gamma = RealVector.sub (beta, 0)
      val seGamma = RealVector.sub (se, 0)
      val tStat =
        if seGamma <= 0.0 then
          StatsError.fail (StatsError.SingularMatrix, "adfTest: degenerate series with zero regression SE")
        else gamma / seGamma
      val sigma2 = rss / Real.fromInt rows
      val sDf = Math.sqrt (Real.max (1.0e~300, rss / Real.fromInt (rows - cols)))
      val ll = ~0.5 * Real.fromInt rows * (lnTwoPi + Math.ln (Real.max (1.0e~300, sigma2)) + 1.0)
      val aic = ~2.0 * ll + 2.0 * Real.fromInt cols
    in
      {tStat = tStat, nObs = rows, aic = aic, seGamma = seGamma, resid = resid,
       sigma2 = sigma2, sDf = sDf}
    end

  fun adfTest {maxLag, trend} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("adfTest", 6, y)
        val (usedLag, res) =
          case maxLag of
            SOME k =>
              if k < 0 orelse k > #maxLag lim then
                StatsError.fail (StatsError.InvalidConfig, "adfTest: invalid maxLag")
              else (k, runAdfAtLag (yVec, n, k, trend, NONE))
          | NONE =>
              let
                val nDet =
                  case trend of
                    TrendNone => 0
                  | TrendConst => 1
                  | TrendConstTrend => 2
                val schwert = Real.floor (12.0 * Math.pow (Real.fromInt n / 100.0, 0.25))
                val pMax = Int.max (0, Int.min (schwert, (n - 4 - nDet) div 2))
                (* Evaluate AIC on a common sample t = pMax+1 .. n-1 for scale-invariant lag selection,
                   then re-estimate final regression at bestK on full available sample t = bestK+1 .. n-1. *)
                val commonStart = SOME (pMax + 1)
                fun search (k, bestK, bestAic) =
                  if k > pMax then bestK
                  else
                    let
                      val r = runAdfAtLag (yVec, n, k, trend, commonStart)
                    in
                      if #aic r < bestAic then search (k + 1, k, #aic r)
                      else search (k + 1, bestK, bestAic)
                    end
                    handle StatsError.Error _ => bestK
                val r0 = runAdfAtLag (yVec, n, 0, trend, commonStart)
                val bestK = search (1, 0, #aic r0)
              in
                (bestK, runAdfAtLag (yVec, n, bestK, trend, NONE))
              end
        val (c1, c5, c10) = mackinnonCrit (trend, #nObs res)
        val pVal = mackinnonPValue (trend, #tStat res)
      in
        {
          stat = #tStat res,
          pValue = pVal,
          usedLag = usedLag,
          nObs = #nObs res,
          crit1 = c1,
          crit5 = c5,
          crit10 = c10
        }
      end)

  fun neweyWestLrv (e : RealVector.vector, lags : int) : real =
    let
      val n = RealVector.length e
      val nf = Real.fromInt n
      fun sumLag (l, acc) =
        if l > lags then acc
        else
          let
            val w = 1.0 - Real.fromInt l / Real.fromInt (lags + 1)
            fun sumProd (t, s) =
              if t >= n then s
              else sumProd (t + 1, s + RealVector.sub (e, t) * RealVector.sub (e, t - l))
            val cov = sumProd (l, 0.0) / nf
          in
            sumLag (l + 1, acc + 2.0 * w * cov)
          end
      val g0 = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 e / nf
    in
      g0 + sumLag (1, 0.0)
    end

  fun kpssTest {trend, lags} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("kpssTest", 4, y)
        val () =
          case trend of
            TrendNone => StatsError.fail (StatsError.InvalidConfig, "kpssTest: trend cannot be TrendNone")
          | _ => ()
        val usedLag =
          case lags of
            SOME l =>
              if l < 0 orelse l >= n orelse l > #maxLag lim then
                StatsError.fail (StatsError.InvalidConfig, "kpssTest: invalid lags")
              else l
          | NONE =>
              Int.max (0, Int.min (n - 1, Real.floor (4.0 * Math.pow (Real.fromInt n / 100.0, 0.25))))
        val resid =
          case trend of
            TrendConst =>
              let val m = meanVec yVec
              in RealVector.map (fn v => v - m) yVec end
          | TrendConstTrend =>
              let
                val xArr = RealArray.array (n * 2, 0.0)
                fun fill i =
                  if i >= n then ()
                  else (
                    RealArray.update (xArr, 2 * i, 1.0);
                    RealArray.update (xArr, 2 * i + 1, Real.fromInt (i + 1));
                    fill (i + 1)
                  )
                val () = fill 0
                val (_, r, _) = lstsqSafe (T.fromRealVector ([n, 2], RealArray.vector xArr), y)
              in r end
          | TrendNone => yVec
        (* Partial sums S_t *)
        fun sumS2 (i, sAcc, s2Acc) =
          if i >= n then s2Acc
          else
            let val s' = sAcc + RealVector.sub (resid, i)
            in sumS2 (i + 1, s', s2Acc + s' * s') end
        val sumSqS = sumS2 (0, 0.0, 0.0)
        val lrv = neweyWestLrv (resid, usedLag)
        val () =
          if lrv <= 1.0e~300 orelse not (Real.isFinite lrv) then
            StatsError.fail (StatsError.InvalidInput, "kpssTest: long-run variance is zero")
          else ()
        val nf = Real.fromInt n
        val stat = sumSqS / (nf * nf * lrv)
        val (c1, c25, c5, c10) =
          case trend of
            TrendConst => (0.739, 0.574, 0.463, 0.347)
          | _ => (0.216, 0.176, 0.146, 0.119)
        (* Piecewise linear interpolation matching tseries/statsmodels *)
        val pVal =
          if stat <= c10 then 0.10
          else if stat >= c1 then 0.01
          else if stat <= c5 then 0.10 - 0.05 * (stat - c10) / (c5 - c10)
          else if stat <= c25 then 0.05 - 0.025 * (stat - c5) / (c25 - c5)
          else 0.025 - 0.015 * (stat - c25) / (c1 - c25)
      in
        {
          stat = stat,
          pValue = pVal,
          usedLag = usedLag,
          crit1 = c1,
          crit5 = c5,
          crit10 = c10
        }
      end)

  fun phillipsPerron {trend, lags} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("phillipsPerron", 5, y)
        val usedLag =
          case lags of
            SOME l =>
              if l < 0 orelse l >= n - 1 orelse l > #maxLag lim then
                StatsError.fail (StatsError.InvalidConfig, "phillipsPerron: invalid lags")
              else l
          | NONE =>
              Int.max (0, Int.min (n - 2, Real.floor (4.0 * Math.pow (Real.fromInt n / 100.0, 0.25))))
        val res = runAdfAtLag (yVec, n, 0, trend, NONE)
        val tObs = #nObs res
        val resid = #resid res
        val sig2 = #sigma2 res
        val sDf = #sDf res
        val lam2 = Real.max (1.0e~300, neweyWestLrv (resid, usedLag))
        val lam = Math.sqrt lam2
        val sigV = Math.sqrt (Real.max (1.0e~300, sig2))
        val zTau =
          (sigV / lam) * (#tStat res) -
          0.5 * ((lam2 - sig2) / lam) * (Real.fromInt tObs * (#seGamma res) / sDf)
        val (c1, c5, c10) = mackinnonCrit (trend, tObs)
        val pVal = mackinnonPValue (trend, zTau)
      in
        {
          stat = zTau,
          pValue = pVal,
          usedLag = usedLag,
          crit1 = c1,
          crit5 = c5,
          crit10 = c10
        }
      end)

  fun zivotAndrews {trend, trim, maxLag} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("zivotAndrews", 12, y)
        val () =
          if not (Real.isFinite trim) orelse trim <= 0.0 orelse trim >= 0.45 then
            StatsError.fail (StatsError.InvalidConfig, "zivotAndrews: trim must lie in (0, 0.45)")
          else ()
        val pMax =
          case maxLag of
            SOME k =>
              if k < 0 orelse k > #maxLag lim then
                StatsError.fail (StatsError.InvalidConfig, "zivotAndrews: invalid maxLag")
              else k
          | NONE => Int.max (0, Int.min ((n - 6) div 4, Real.floor (12.0 * Math.pow (Real.fromInt n / 100.0, 0.25))))
        val bStart = Int.max (pMax + 2, Real.ceil (trim * Real.fromInt n))
        val bEnd = Int.min (n - 3, Real.floor ((1.0 - trim) * Real.fromInt n))
        val () =
          if bStart > bEnd then
            StatsError.fail (StatsError.InsufficientData, "zivotAndrews: series too short for trim and maxLag")
          else ()
        (* Model A (TrendConst): intercept break DU_t;
           Model B (TrendNone): trend break DT_t;
           Model C (TrendConstTrend): both DU_t and DT_t *)
        fun fitBreak (tb : int, k : int, startIdxOpt : int option) : {tStat : real, aic : real} =
          let
            val startT =
              case startIdxOpt of
                NONE => k + 1
              | SOME s => Int.max (k + 1, s)
            val rows = n - startT
            val nBreak =
              case trend of
                TrendConstTrend => 2
              | _ => 1
            val cols = 3 + nBreak + k (* y_{t-1}, 1, t, break(s), k lagged diffs *)
            val () =
              if rows <= cols + 1 then
                StatsError.fail (StatsError.InsufficientData, "zivotAndrews: insufficient observations")
              else ()
            val xArr = RealArray.array (rows * cols, 0.0)
            val dyArr = RealArray.array (rows, 0.0)
            fun fill r =
              if r >= rows then ()
              else
                let
                  val t = startT + r
                  val off = r * cols
                  val dy = RealVector.sub (yVec, t) - RealVector.sub (yVec, t - 1)
                  val du = if t > tb then 1.0 else 0.0
                  val dt = if t > tb then Real.fromInt (t - tb) else 0.0
                  val () = RealArray.update (dyArr, r, dy)
                  val () = RealArray.update (xArr, off, RealVector.sub (yVec, t - 1))
                  val () = RealArray.update (xArr, off + 1, 1.0)
                  val () = RealArray.update (xArr, off + 2, Real.fromInt (t + 1))
                  val () =
                    case trend of
                      TrendConst => RealArray.update (xArr, off + 3, du)
                    | TrendNone => RealArray.update (xArr, off + 3, dt)
                    | TrendConstTrend => (
                        RealArray.update (xArr, off + 3, du);
                        RealArray.update (xArr, off + 4, dt)
                      )
                  fun fillLag j =
                    if j > k then ()
                    else (
                      RealArray.update (xArr, off + 2 + nBreak + j,
                        RealVector.sub (yVec, t - j) - RealVector.sub (yVec, t - j - 1));
                      fillLag (j + 1)
                    )
                in
                  fillLag 1;
                  fill (r + 1)
                end
            val () = fill 0
            val {beta, rss, se, ...} =
              olsWithCov (T.fromRealVector ([rows, cols], RealArray.vector xArr),
                          T.fromRealVector ([rows], RealArray.vector dyArr))
            val se0 = RealVector.sub (se, 0)
            val tStat = if se0 > 0.0 then RealVector.sub (beta, 0) / se0 else 0.0
            val sig2 = rss / Real.fromInt rows
            val aic = Real.fromInt rows * Math.ln (Real.max (1.0e~300, sig2)) + 2.0 * Real.fromInt cols
          in
            {tStat = tStat, aic = aic}
          end

        fun bestLagForBreak (tb : int) : int * real =
          case maxLag of
            SOME k => (k, #tStat (fitBreak (tb, k, NONE)))
          | NONE =>
              let
                val commonStart = SOME (pMax + 1)
                fun loop (k, bK, bAic) =
                  if k > pMax then bK
                  else
                    let val {aic, ...} = fitBreak (tb, k, commonStart)
                    in
                      if aic < bAic then loop (k + 1, k, aic)
                      else loop (k + 1, bK, bAic)
                    end
                    handle StatsError.Error _ => bK
                val {aic = a0, ...} = fitBreak (tb, 0, commonStart)
                val bestK = loop (1, 0, a0)
              in
                (bestK, #tStat (fitBreak (tb, bestK, NONE)))
              end

        fun scanBreaks (tb, bestStat, bestIdx, bestLag) =
          if tb > bEnd then (bestStat, bestIdx, bestLag)
          else
            let val (kUsed, tVal) = bestLagForBreak tb
            in
              if tVal < bestStat then scanBreaks (tb + 1, tVal, tb, kUsed)
              else scanBreaks (tb + 1, bestStat, bestIdx, bestLag)
            end
        val (k0, t0) = bestLagForBreak bStart
        val (minStat, breakIdx, usedLag) = scanBreaks (bStart + 1, t0, bStart, k0)
        (* Zivot & Andrews (1992) Tables 2, 3, 4 asymptotic critical values *)
        val (c1, c5, c10) =
          case trend of
            TrendConst => (~5.34, ~4.80, ~4.58)
          | TrendNone => (~4.93, ~4.42, ~4.11)
          | TrendConstTrend => (~5.57, ~5.08, ~4.82)
        val pVal =
          if minStat <= c1 then
            0.01 * Math.exp (Real.min (0.0, minStat - c1))
          else if minStat <= c5 then
            0.01 + 0.04 * (minStat - c1) / (c5 - c1)
          else if minStat <= c10 then
            0.05 + 0.05 * (minStat - c5) / (c10 - c5)
          else
            Real.min (1.0, 0.10 + 0.90 * (1.0 - Math.exp (~0.5 * (minStat - c10))))
      in
        {
          stat = minStat,
          breakIdx = breakIdx,
          usedLag = usedLag,
          pValue = pVal,
          crit1 = c1,
          crit5 = c5,
          crit10 = c10
        }
      end)

  fun grangerCausality {maxLag} {x, y} =
    translateBoundary (fn () =>
      let
        val (nx, xVec) = checkSeries1D ("grangerCausality.x", 4, x)
        val (ny, yVec) = checkSeries1D ("grangerCausality.y", 4, y)
        val () =
          if nx <> ny then StatsError.fail (StatsError.ShapeMismatch, "grangerCausality: x and y lengths differ")
          else if maxLag < 1 orelse maxLag > #maxLag lim then
            StatsError.fail (StatsError.InvalidConfig, "grangerCausality: invalid maxLag")
          else if nx - maxLag <= 2 * maxLag + 2 then
            StatsError.fail (StatsError.InsufficientData, "grangerCausality: insufficient observations for maxLag")
          else ()
        val lagsArr = Array.array (maxLag, Int64.fromInt 0)
        val fArr = RealArray.array (maxLag, 0.0)
        val fpArr = RealArray.array (maxLag, 1.0)
        val lrArr = RealArray.array (maxLag, 0.0)
        val lrpArr = RealArray.array (maxLag, 1.0)
        fun evalLag k =
          if k > maxLag then ()
          else
            let
              val rows = nx - k
              val cRest = 1 + k
              val cFull = 1 + 2 * k
              val xrArr = RealArray.array (rows * cRest, 0.0)
              val xfArr = RealArray.array (rows * cFull, 0.0)
              val yyArr = RealArray.array (rows, 0.0)
              fun fill r =
                if r >= rows then ()
                else
                  let
                    val t = r + k
                    val () = RealArray.update (yyArr, r, RealVector.sub (yVec, t))
                    val () = RealArray.update (xrArr, r * cRest, 1.0)
                    val () = RealArray.update (xfArr, r * cFull, 1.0)
                    fun fillL j =
                      if j > k then ()
                      else
                        let
                          val yLag = RealVector.sub (yVec, t - j)
                          val xLag = RealVector.sub (xVec, t - j)
                        in
                          RealArray.update (xrArr, r * cRest + j, yLag);
                          RealArray.update (xfArr, r * cFull + j, yLag);
                          RealArray.update (xfArr, r * cFull + k + j, xLag);
                          fillL (j + 1)
                        end
                  in
                    fillL 1;
                    fill (r + 1)
                  end
              val () = fill 0
              val yTen = T.fromRealVector ([rows], RealArray.vector yyArr)
              val (_, _, rssR) = lstsqSafe (T.fromRealVector ([rows, cRest], RealArray.vector xrArr), yTen)
              val (_, _, rssU) = lstsqSafe (T.fromRealVector ([rows, cFull], RealArray.vector xfArr), yTen)
              val df1 = k
              val df2 = rows - cFull
              val rssUSafe = Real.max (1.0e~300, rssU)
              val rssRSafe = Real.max (rssUSafe, rssR)
              val fStat = ((rssRSafe - rssUSafe) / Real.fromInt df1) / (rssUSafe / Real.fromInt df2)
              val fPVal = Dist.sf (Dist.FisherF {df1 = Real.fromInt df1, df2 = Real.fromInt df2}) fStat
              val lrStat = Real.fromInt rows * Math.ln (rssRSafe / rssUSafe)
              val lrPVal = Dist.sf (Dist.ChiSquare {df = Real.fromInt df1}) lrStat
            in
              Array.update (lagsArr, k - 1, Int64.fromInt k);
              RealArray.update (fArr, k - 1, fStat);
              RealArray.update (fpArr, k - 1, fPVal);
              RealArray.update (lrArr, k - 1, lrStat);
              RealArray.update (lrpArr, k - 1, lrPVal);
              evalLag (k + 1)
            end
        val () = evalLag 1
      in
        {
          lags = T.fromVector D.i64 ([maxLag], Array.vector lagsArr),
          fStats = T.fromRealVector ([maxLag], RealArray.vector fArr),
          pValues = T.fromRealVector ([maxLag], RealArray.vector fpArr),
          lrStats = T.fromRealVector ([maxLag], RealArray.vector lrArr),
          lrPValues = T.fromRealVector ([maxLag], RealArray.vector lrpArr)
        }
      end)

  fun decompose {period, kind} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("decompose", 4, y)
        val () =
          if period < 2 then StatsError.fail (StatsError.InvalidConfig, "decompose: period must be >= 2")
          else if n < 2 * period then
            StatsError.fail (StatsError.InsufficientData, "decompose: series length must be >= 2 * period")
          else ()
        val () =
          case kind of
            Multiplicative =>
              let
                fun checkPos i =
                  if i >= n then ()
                  else if RealVector.sub (yVec, i) <= 0.0 then
                    StatsError.fail (StatsError.InvalidInput, "decompose: Multiplicative requires strictly positive values")
                  else checkPos (i + 1)
              in checkPos 0 end
          | Additive => ()
        val nan = 0.0 / 0.0
        val trendArr = RealArray.array (n, nan)
        val half = period div 2
        val () =
          if period mod 2 = 1 then
            let
              val invP = 1.0 / Real.fromInt period
              fun ma t =
                if t >= n - half then ()
                else
                  let
                    fun sumW (j, acc) =
                      if j > half then acc
                      else sumW (j + 1, acc + RealVector.sub (yVec, t + j))
                  in
                    RealArray.update (trendArr, t, sumW (~half, 0.0) * invP);
                    ma (t + 1)
                  end
            in ma half end
          else
            let
              val invP = 1.0 / Real.fromInt period
              fun ma t =
                if t >= n - half then ()
                else
                  let
                    fun sumMid (j, acc) =
                      if j >= half then acc
                      else sumMid (j + 1, acc + RealVector.sub (yVec, t + j))
                    val ends = 0.5 * (RealVector.sub (yVec, t - half) + RealVector.sub (yVec, t + half))
                  in
                    RealArray.update (trendArr, t, (ends + sumMid (~half + 1, 0.0)) * invP);
                    ma (t + 1)
                  end
            in ma half end
        (* Seasonal figure averaged over available trend points *)
        val sumSeas = RealArray.array (period, 0.0)
        val cntSeas = Array.array (period, 0)
        fun accSeas t =
          if t >= n then ()
          else
            let
              val tr = RealArray.sub (trendArr, t)
              val yv = RealVector.sub (yVec, t)
            in
              if Real.isFinite tr then
                let
                  val sIdx = t mod period
                  val raw =
                    case kind of
                      Additive => yv - tr
                    | Multiplicative => yv / tr
                in
                  RealArray.update (sumSeas, sIdx, RealArray.sub (sumSeas, sIdx) + raw);
                  Array.update (cntSeas, sIdx, Array.sub (cntSeas, sIdx) + 1)
                end
              else ();
              accSeas (t + 1)
            end
        val () = accSeas 0
        val fig = RealArray.tabulate (period, fn s =>
          let val c = Array.sub (cntSeas, s)
          in if c > 0 then RealArray.sub (sumSeas, s) / Real.fromInt c else 0.0 end)
        val meanFig =
          let
            fun sumF (s, acc) = if s >= period then acc else sumF (s + 1, acc + RealArray.sub (fig, s))
          in sumF (0, 0.0) / Real.fromInt period end
        val normFig =
          RealArray.tabulate (period, fn s =>
            case kind of
              Additive => RealArray.sub (fig, s) - meanFig
            | Multiplicative => RealArray.sub (fig, s) / meanFig)
        val seasVec = RealVector.tabulate (n, fn t => RealArray.sub (normFig, t mod period))
        val trendVec = RealArray.vector trendArr
        val residVec = RealVector.tabulate (n, fn t =>
          let
            val tr = RealVector.sub (trendVec, t)
            val sv = RealVector.sub (seasVec, t)
            val yv = RealVector.sub (yVec, t)
          in
            if Real.isNan tr then nan
            else
              case kind of
                Additive => yv - tr - sv
              | Multiplicative => yv / (tr * sv)
          end)
      in
        {
          observed = y,
          trend = T.fromRealVector ([n], trendVec),
          seasonal = T.fromRealVector ([n], seasVec),
          resid = T.fromRealVector ([n], residVec)
        }
      end)

  (* ---- Cleveland (1990) STL Implementation ---- *)

  fun nextOdd (k : int) : int =
    if k <= 1 then 1 else if k mod 2 = 0 then k + 1 else k

  (* 1D weighted LOESS evaluation at xTarget over integer-spaced y[0..m-1] with robustness weights rw *)
  fun loessEvalPoint (y : RealVector.vector, rw : RealVector.vector, m : int,
                      q : int, deg : int, xTarget : real) : real =
    let
      val leftIdx =
        if q >= m then 0
        else
          let
            val x0 = Real.round xTarget
            val half = q div 2
            val l0 = Int.max (0, Int.min (m - q, x0 - half))
          in
            (* Ensure we truly cover the q nearest integer grid points *)
            let
              fun shift l =
                if l + q < m andalso
                   Real.abs (Real.fromInt (l + q) - xTarget) < Real.abs (Real.fromInt l - xTarget)
                then shift (l + 1)
                else if l > 0 andalso
                        Real.abs (Real.fromInt (l - 1) - xTarget) < Real.abs (Real.fromInt (l + q - 1) - xTarget)
                then shift (l - 1)
                else l
            in
              shift l0
            end
          end
      val rightIdx = Int.min (m - 1, leftIdx + q - 1)
      val dLeft = Real.abs (xTarget - Real.fromInt leftIdx)
      val dRight = Real.abs (xTarget - Real.fromInt rightIdx)
      val rawMaxD = Real.max (dLeft, dRight)
      val dMax =
        if q > m andalso m > 0 then rawMaxD + Real.fromInt ((q - m) div 2)
        else rawMaxD
    in
      if dMax <= 0.0 then RealVector.sub (y, leftIdx)
      else
        let
          fun accum (i, sw, swx, swx2, swy, swxy) =
            if i > rightIdx then (sw, swx, swx2, swy, swxy)
            else
              let
                val dx = Real.fromInt i - xTarget
                val u = Real.abs dx / dMax
                val tricube =
                  if u >= 1.0 then 0.0
                  else let val t = 1.0 - u * u * u in t * t * t end
                val w = tricube * RealVector.sub (rw, i)
                val yi = RealVector.sub (y, i)
              in
                accum (i + 1, sw + w, swx + w * dx, swx2 + w * dx * dx, swy + w * yi, swxy + w * dx * yi)
              end
          val (sw, swx, swx2, swy, swxy) = accum (leftIdx, 0.0, 0.0, 0.0, 0.0, 0.0)
        in
          if sw <= 0.0 then
            let val c = Int.max (0, Int.min (m - 1, Real.round xTarget))
            in RealVector.sub (y, c) end
          else if deg = 0 then
            swy / sw
          else
            let
              val det = sw * swx2 - swx * swx
            in
              if Real.abs det <= 1.0e~12 * sw * swx2 then swy / sw
              else (swx2 * swy - swx * swxy) / det
            end
        end
    end

  fun loessSmooth1D (y : RealVector.vector, rw : RealVector.vector, q : int, deg : int) : RealVector.vector =
    let
      val m = RealVector.length y
    in
      RealVector.tabulate (m, fn i => loessEvalPoint (y, rw, m, q, deg, Real.fromInt i))
    end

  fun movingAvg (x : RealVector.vector, win : int) : RealVector.vector =
    let
      val n = RealVector.length x
      val outLen = n - win + 1
      val invW = 1.0 / Real.fromInt win
      fun initSum (i, acc) = if i >= win then acc else initSum (i + 1, acc + RealVector.sub (x, i))
      val s0 = initSum (0, 0.0)
      val arr = RealArray.array (outLen, 0.0)
      val () = RealArray.update (arr, 0, s0 * invW)
      fun slide (i, s) =
        if i >= outLen then ()
        else
          let val s' = s + RealVector.sub (x, i + win - 1) - RealVector.sub (x, i - 1)
          in RealArray.update (arr, i, s' * invW); slide (i + 1, s') end
      val () = slide (1, s0)
    in
      RealArray.vector arr
    end

  val medianRealVec = StatsInternal.median

  fun stl {period, sWindow, tWindow, lWindow, sDegree, tDegree, lDegree, inner, outer, robust} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("stl", 4, y)
        val () =
          if period < 2 then StatsError.fail (StatsError.InvalidConfig, "stl: period must be >= 2")
          else if n < 2 * period then
            StatsError.fail (StatsError.InsufficientData, "stl: series length must be >= 2 * period")
          else if sDegree < 0 orelse sDegree > 1 orelse tDegree < 0 orelse tDegree > 1 orelse lDegree < 0 orelse lDegree > 1 then
            StatsError.fail (StatsError.InvalidConfig, "stl: degrees must be 0 or 1")
          else if inner < 1 orelse outer < 0 then
            StatsError.fail (StatsError.InvalidConfig, "stl: inner must be >= 1 and outer >= 0")
          else ()
        val sWin =
          case sWindow of
            NONE => nextOdd (Int.max (7, period))
          | SOME w =>
              if w < 3 then StatsError.fail (StatsError.InvalidConfig, "stl: sWindow must be >= 3")
              else nextOdd w
        val tWin =
          case tWindow of
            NONE =>
              let val v = Real.ceil (1.5 * Real.fromInt period / (1.0 - 1.5 / Real.fromInt sWin))
              in nextOdd (Int.max (3, v)) end
          | SOME w =>
              if w < 3 then StatsError.fail (StatsError.InvalidConfig, "stl: tWindow must be >= 3")
              else nextOdd w
        val lWin =
          case lWindow of
            NONE => nextOdd period
          | SOME w =>
              if w < 3 then StatsError.fail (StatsError.InvalidConfig, "stl: lWindow must be >= 3")
              else nextOdd w
        val nOuter = if outer > 0 then outer else if robust then 15 else 0
        val trendArr = RealArray.array (n, 0.0)
        val seasArr = RealArray.array (n, 0.0)
        val wtArr = RealArray.array (n, 1.0)
        val unitWeights = RealVector.tabulate (n, fn _ => 1.0)

        fun runInnerStep () : unit =
          let
            (* Step 1 & 2: detrend and smooth each cycle-subseries with extrapolation at -1 and m *)
            val cPad = RealArray.array (n + 2 * period, 0.0)
            fun doSubseries c =
              if c >= period then ()
              else
                let
                  val m = (n - 1 - c) div period + 1
                  val subY = RealVector.tabulate (m, fn j =>
                    let val idx = c + j * period
                    in RealVector.sub (yVec, idx) - RealArray.sub (trendArr, idx) end)
                  val subW = RealVector.tabulate (m, fn j => RealArray.sub (wtArr, c + j * period))
                  fun putExt j =
                    if j > m then ()
                    else
                      let
                        val v = loessEvalPoint (subY, subW, m, sWin, sDegree, Real.fromInt j)
                        val dst = c + (j + 1) * period
                      in
                        RealArray.update (cPad, dst, v);
                        putExt (j + 1)
                      end
                in
                  putExt (~1);
                  doSubseries (c + 1)
                end
            val () = doSubseries 0
            (* Step 3: Low-pass filter ma(p) -> ma(p) -> ma(3) -> loess(lWin, lDegree) *)
            val ma1 = movingAvg (RealArray.vector cPad, period)
            val ma2 = movingAvg (ma1, period)
            val ma3 = movingAvg (ma2, 3)
            val lowPass = loessSmooth1D (ma3, unitWeights, lWin, lDegree)
            (* Step 4 & 5: seasonal = C_mid - lowPass; deseasonalized = Y - seasonal *)
            val des = RealArray.array (n, 0.0)
            fun updSeas i =
              if i >= n then ()
              else
                let
                  val sv = RealArray.sub (cPad, i + period) - RealVector.sub (lowPass, i)
                in
                  RealArray.update (seasArr, i, sv);
                  RealArray.update (des, i, RealVector.sub (yVec, i) - sv);
                  updSeas (i + 1)
                end
            val () = updSeas 0
            (* Step 6: trend smoothing *)
            val wtVec = RealArray.vector wtArr
            val trNew = loessSmooth1D (RealArray.vector des, wtVec, tWin, tDegree)
            fun copyTr i =
              if i >= n then ()
              else (RealArray.update (trendArr, i, RealVector.sub (trNew, i)); copyTr (i + 1))
          in
            copyTr 0
          end

        fun innerLoop k =
          if k >= inner then ()
          else (runInnerStep (); innerLoop (k + 1))

        val yScale = RealVector.foldl (fn (v, m) => Real.max (m, Real.abs v)) 0.0 yVec
        val hZeroTol = Real.max (1.0e~300, 1.0e~12 * yScale)

        fun updateRobustWeights () : unit =
          let
            val absRes = RealVector.tabulate (n, fn i =>
              Real.abs (RealVector.sub (yVec, i) - RealArray.sub (trendArr, i) - RealArray.sub (seasArr, i)))
            val h = 6.0 * medianRealVec absRes
          in
            if h <= hZeroTol then
              let
                fun reset i =
                  if i >= n then ()
                  else (RealArray.update (wtArr, i, 1.0); reset (i + 1))
              in
                reset 0
              end
            else
              let
                fun upd i =
                  if i >= n then ()
                  else
                    let
                      val u = RealVector.sub (absRes, i) / h
                      val w = if u >= 1.0 then 0.0 else let val d = 1.0 - u * u in d * d end
                    in
                      RealArray.update (wtArr, i, w);
                      upd (i + 1)
                    end
              in
                upd 0
              end
          end

        val () = innerLoop 0
        fun outerLoop oIdx =
          if oIdx >= nOuter then ()
          else (updateRobustWeights (); innerLoop 0; outerLoop (oIdx + 1))
        val () = outerLoop 0

        val trendVec = RealArray.vector trendArr
        val seasVec = RealArray.vector seasArr
        val wtVec = RealArray.vector wtArr
        val residVec = RealVector.tabulate (n, fn i =>
          RealVector.sub (yVec, i) - RealVector.sub (trendVec, i) - RealVector.sub (seasVec, i))
      in
        {
          observed = y,
          trend = T.fromRealVector ([n], trendVec),
          seasonal = T.fromRealVector ([n], seasVec),
          resid = T.fromRealVector ([n], residVec),
          weights = T.fromRealVector ([n], wtVec)
        }
      end)

  fun hpFilter {lambda} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("hpFilter", 3, y)
        val () =
          if not (Real.isFinite lambda) orelse lambda <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "hpFilter: lambda must be > 0")
          else ()
        (* Symmetric pentadiagonal matrix A = I + lambda * D_2^T D_2 stored in banded [5, n] *)
        val ab = RealArray.array (5 * n, 0.0)
        fun setAb (rowBand, j, v) = RealArray.update (ab, rowBand * n + j, v)
        (* Band rows for kl=2, ku=2: row = 2 + i - j; i - j in {-2, -1, 0, 1, 2} *)
        fun fill j =
          if j >= n then ()
          else
            let
              val d0 =
                if j = 0 orelse j = n - 1 then 1.0 + lambda
                else if j = 1 orelse j = n - 2 then 1.0 + 5.0 * lambda
                else 1.0 + 6.0 * lambda
              val () = setAb (2, j, d0)
              val () =
                if j + 1 < n then
                  let
                    val d1 = if j = 0 orelse j = n - 2 then ~2.0 * lambda else ~4.0 * lambda
                  in
                    setAb (1, j + 1, d1);
                    setAb (3, j, d1)
                  end
                else ()
              val () =
                if j + 2 < n then (
                  setAb (0, j + 2, lambda);
                  setAb (4, j, lambda)
                ) else ()
            in
              fill (j + 1)
            end
        val () = fill 0
        val abTen = T.fromRealVector ([5, n], RealArray.vector ab)
        val rhsTen = T.reshape (y, [n, 1])
        val trendTen = T.reshape (L.solveBanded {kl = 2, ku = 2, ab = abTen, rhs = rhsTen}, [n])
        val cycleTen = T.sub (y, trendTen)
      in
        {trend = trendTen, cycle = cycleTen}
      end)

  fun periodogram {detrend, window} y =
    translateBoundary (fn () =>
      let
        val _ = checkSeries1D ("periodogram", 1, y)
        val wk =
          case window of
            NONE => SpectralWindow.Boxcar
          | SOME w => StatsInternal.parseSpectralWindow w
        val res = Spectral.periodogram {
          fs = 1.0,
          window = wk,
          windowSym = SpectralWindow.Symmetric,
          nfft = NONE,
          detrend = if detrend then Spectral.DetrendConstant else Spectral.DetrendNone,
          onesided = true,
          scaling = Spectral.Density,
          axis = 0,
          limits = StatsInternal.fftLimits lim
        } y
      in
        {freqs = #freqs res, power = #psd res}
      end)

  fun welchPsd {nPerSeg, nOverlap, window} y =
    translateBoundary (fn () =>
      let
        val (n, _) = checkSeries1D ("welchPsd", 1, y)
        val () =
          if nPerSeg < 2 orelse nPerSeg > n then
            StatsError.fail (StatsError.InvalidConfig, "welchPsd: nPerSeg must satisfy 2 <= nPerSeg <= n")
          else ()
        val overlap =
          case nOverlap of
            NONE => nPerSeg div 2
          | SOME ov =>
              if ov < 0 orelse ov >= nPerSeg then
                StatsError.fail (StatsError.InvalidConfig, "welchPsd: nOverlap must lie in [0, nPerSeg)")
              else ov
        val wk = StatsInternal.parseSpectralWindow window
        val res = Spectral.welch {
          fs = 1.0,
          window = wk,
          windowSym = SpectralWindow.Symmetric,
          nperseg = SOME nPerSeg,
          noverlap = SOME overlap,
          nfft = NONE,
          detrend = Spectral.DetrendConstant,
          onesided = true,
          scaling = Spectral.Density,
          average = Spectral.AvgMean,
          ciAlpha = NONE,
          axis = 0,
          limits = StatsInternal.fftLimits lim
        } y
      in
        {freqs = #freqs res, power = #psd res}
      end)

  (* ---- Section 2: Univariate Forecasting (ARIMA / SARIMAX / autoArima / ETS) ---- *)

  (* Jones (1980) / Monahan (1984) unconstrained u <-> stationary AR phi transform *)
  fun unconstrainedToPacf (u : RealVector.vector) : RealVector.vector =
    RealVector.map (fn x => 0.996 * Math.tanh x) u

  fun pacfToUnconstrained (r : RealVector.vector) : RealVector.vector =
    RealVector.map (fn x =>
      let val xc = Real.max (~0.995, Real.min (0.995, x)) / 0.996
      in 0.5 * Math.ln ((1.0 + xc) / (1.0 - xc)) end) r

  fun pacfToAr (r : RealVector.vector) : RealVector.vector =
    let
      val k = RealVector.length r
    in
      if k = 0 then r
      else
        let
          val phi = RealArray.array (k, 0.0)
          val prev = RealArray.array (k, 0.0)
          fun step m =
            if m >= k then ()
            else
              let
                val rm = RealVector.sub (r, m)
                val () = RealArray.update (phi, m, rm)
                fun upd j =
                  if j >= m then ()
                  else (
                    RealArray.update (phi, j, RealArray.sub (prev, j) - rm * RealArray.sub (prev, m - 1 - j));
                    upd (j + 1)
                  )
                val () = upd 0
                fun cp j = if j > m then () else (RealArray.update (prev, j, RealArray.sub (phi, j)); cp (j + 1))
              in
                cp 0;
                step (m + 1)
              end
          val () = step 0
        in
          RealArray.vector phi
        end
    end

  fun arToPacf (phiIn : RealVector.vector) : RealVector.vector =
    let
      val k = RealVector.length phiIn
    in
      if k = 0 then phiIn
      else
        let
          val cur = RealArray.tabulate (k, fn i => RealVector.sub (phiIn, i))
          val next = RealArray.array (k, 0.0)
          val rArr = RealArray.array (k, 0.0)
          fun step m =
            if m < 0 then ()
            else
              let
                val rm = Real.max (~0.995, Real.min (0.995, RealArray.sub (cur, m)))
                val () = RealArray.update (rArr, m, rm)
                val denom = 1.0 - rm * rm
                fun upd j =
                  if j >= m then ()
                  else (
                    RealArray.update (next, j, (RealArray.sub (cur, j) + rm * RealArray.sub (cur, m - 1 - j)) / denom);
                    upd (j + 1)
                  )
                val () = upd 0
                fun cp j = if j >= m then () else (RealArray.update (cur, j, RealArray.sub (next, j)); cp (j + 1))
              in
                cp 0;
                step (m - 1)
              end
          val () = step (k - 1)
        in
          RealArray.vector rArr
        end
    end

  fun unconstrainedToAr (u : RealVector.vector) : RealVector.vector =
    pacfToAr (unconstrainedToPacf u)

  fun unconstrainedToMa (u : RealVector.vector) : RealVector.vector =
    RealVector.map (fn x => ~x) (pacfToAr (unconstrainedToPacf u))

  fun differenceOnce (v : RealVector.vector, lag : int) : RealVector.vector =
    let val n = RealVector.length v
    in RealVector.tabulate (n - lag, fn i => RealVector.sub (v, i + lag) - RealVector.sub (v, i)) end

  fun applyDifferencing (v : RealVector.vector, d : int, D : int, s : int) : RealVector.vector =
    let
      fun rep (cur, 0, _) = cur
        | rep (cur, k, lag) = rep (differenceOnce (cur, lag), k - 1, lag)
    in
      rep (rep (v, d, 1), D, s)
    end

  (* Expand (1 - sum a_i B^i)(1 - sum A_j B^{j s}) into combined coefficients [1..p+P*s] *)
  fun expandArPoly (ar : RealVector.vector, sar : RealVector.vector, s : int) : RealVector.vector =
    let
      val p = RealVector.length ar
      val sp = RealVector.length sar
      val deg = p + sp * s
      val poly = RealArray.array (deg + 1, 0.0)
      val () = RealArray.update (poly, 0, 1.0)
      fun polyA i = if i = 0 then 1.0 else ~(RealVector.sub (ar, i - 1))
      fun polyS j = if j = 0 then 1.0 else ~(RealVector.sub (sar, j - 1))
      fun mulA i =
        if i > p then ()
        else
          let
            fun mulS j =
              if j > sp then ()
              else
                let val idx = i + j * s
                in
                  if idx > 0 then
                    RealArray.update (poly, idx,
                      RealArray.sub (poly, idx) + polyA i * polyS j)
                  else ();
                  mulS (j + 1)
                end
          in
            mulS 0;
            mulA (i + 1)
          end
      val () = mulA 0
    in
      RealVector.tabulate (deg, fn k => ~(RealArray.sub (poly, k + 1)))
    end

  (* Expand (1 + sum b_i B^i)(1 + sum B_j B^{j s}) into combined coefficients [1..q+Q*s] *)
  fun expandMaPoly (ma : RealVector.vector, sma : RealVector.vector, s : int) : RealVector.vector =
    let
      val q = RealVector.length ma
      val sq = RealVector.length sma
      val deg = q + sq * s
      val poly = RealArray.array (deg + 1, 0.0)
      val () = RealArray.update (poly, 0, 1.0)
      fun polyB i = if i = 0 then 1.0 else RealVector.sub (ma, i - 1)
      fun polyS j = if j = 0 then 1.0 else RealVector.sub (sma, j - 1)
      fun mulB i =
        if i > q then ()
        else
          let
            fun mulS j =
              if j > sq then ()
              else
                let val idx = i + j * s
                in
                  if idx > 0 then
                    RealArray.update (poly, idx,
                      RealArray.sub (poly, idx) + polyB i * polyS j)
                  else ();
                  mulS (j + 1)
                end
          in
            mulS 0;
            mulB (i + 1)
          end
      val () = mulB 0
    in
      RealVector.tabulate (deg, fn k => RealArray.sub (poly, k + 1))
    end

  (* Solve discrete Lyapunov P = T P T^T + Q_mat via doubling (fast for ARMA companion T)
     with Lapack.lyapunovDiscrete fallback *)
  fun solveArmaStationaryP1 (tMat : Tensor.f64, qMat : Tensor.f64, rDim : int) : Tensor.f64 =
    if rDim = 1 then
      let
        val t00 = T.get (tMat, [0, 0])
        val q00 = T.get (qMat, [0, 0])
        val denom = 1.0 - t00 * t00
      in
        if denom > 1.0e~12 then T.fromRealVector ([1, 1], RealVector.fromList [q00 / denom])
        else L.lyapunovDiscrete (tMat, qMat)
      end
    else
      let
        fun maxAbsMat m = T.item (T.max {axes = NONE, keepdims = false} (T.abs m))
        fun dbl (iter, tCur, pCur) =
          if iter >= 16 then
            L.lyapunovDiscrete (tMat, qMat)
          else if maxAbsMat tCur < 1.0e~13 then
            T.mul (T.scalar D.f64 0.5, T.add (pCur, T.transpose pCur))
          else
            let
              val tNext = B.matmul (tCur, tCur)
              val tp = B.matmul (tCur, pCur)
              val pNext = T.add (pCur, B.matmul (tp, T.transpose tCur))
            in
              dbl (iter + 1, tNext, pNext)
            end
      in
        dbl (0, tMat, qMat)
      end

  (* Fast O(r^2) companion Harvey-Gardner-Phillips Kalman filter for stationary ARMA optimization *)
  fun solveArmaP1Raw (arFull : RealVector.vector, maFull : RealVector.vector, rDim : int)
      : RealVector.vector option =
    let
      val pStar = RealVector.length arFull
      val qStar = RealVector.length maFull
      fun getPhi i = if i < pStar then RealVector.sub (arFull, i) else 0.0
      fun getR i = if i = 0 then 1.0 else if i - 1 < qStar then RealVector.sub (maFull, i - 1) else 0.0
    in
      if pStar = 0 then
        (* Pure MA/SMA: T is nilpotent (T^r = 0), exact P1* = sum_{k=0}^{r-1-max(i,j)} R_{i+k} R_{j+k} in O(r^2) *)
        SOME (RealVector.tabulate (rDim * rDim, fn idx =>
          let
            val i = idx div rDim
            val j = idx mod rDim
            val maxIJ = Int.max (i, j)
            fun sLoop (k, acc) =
              if maxIJ + k >= rDim then acc
              else sLoop (k + 1, acc + getR (i + k) * getR (j + k))
          in
            sLoop (0, 0.0)
          end))
      else if rDim = 1 then
        let
          val phi0 = getPhi 0
          val denom = 1.0 - phi0 * phi0
        in
          if denom > 1.0e~12 then SOME (RealVector.fromList [1.0 / denom]) else NONE
        end
      else
        let
          val tCur = RealArray.array (rDim * rDim, 0.0)
          val pCur = RealArray.array (rDim * rDim, 0.0)
          val () =
            let
              fun init i =
                if i >= rDim then ()
                else
                  let
                    val ri = getR i
                    fun initJ j =
                      if j >= rDim then ()
                      else (RealArray.update (pCur, i * rDim + j, ri * getR j); initJ (j + 1))
                  in
                    RealArray.update (tCur, i * rDim, getPhi i);
                    if i + 1 < rDim then RealArray.update (tCur, i * rDim + i + 1, 1.0) else ();
                    initJ 0;
                    init (i + 1)
                  end
            in init 0 end
          val tmp1 = RealArray.array (rDim * rDim, 0.0)
          val tmp2 = RealArray.array (rDim * rDim, 0.0)
          fun maxAbsT () =
            let
              fun lp (idx, m) =
                if idx >= rDim * rDim then m
                else lp (idx + 1, Real.max (m, Real.abs (RealArray.sub (tCur, idx))))
            in lp (0, 0.0) end
          fun dbl iter =
            if iter >= 22 then NONE
            else if maxAbsT () < 1.0e~10 then
              SOME (RealVector.tabulate (rDim * rDim, fn idx =>
                let val i = idx div rDim val j = idx mod rDim
                in 0.5 * (RealArray.sub (pCur, i * rDim + j) + RealArray.sub (pCur, j * rDim + i)) end))
            else
              let
                (* tmp1 = tCur * pCur *)
                fun mulTP (i, j, k, acc) =
                  if i >= rDim then ()
                  else if j >= rDim then mulTP (i + 1, 0, 0, 0.0)
                  else if k >= rDim then (RealArray.update (tmp1, i * rDim + j, acc); mulTP (i, j + 1, 0, 0.0))
                  else mulTP (i, j, k + 1, acc + RealArray.sub (tCur, i * rDim + k) * RealArray.sub (pCur, k * rDim + j))
                val () = mulTP (0, 0, 0, 0.0)
                (* pNext = pCur + tmp1 * tCur^T *)
                fun addTPT (i, j, k, acc) =
                  if i >= rDim then ()
                  else if j >= rDim then addTPT (i + 1, 0, 0, 0.0)
                  else if k >= rDim then (
                    RealArray.update (tmp2, i * rDim + j, RealArray.sub (pCur, i * rDim + j) + acc);
                    addTPT (i, j + 1, 0, 0.0)
                  ) else addTPT (i, j, k + 1, acc + RealArray.sub (tmp1, i * rDim + k) * RealArray.sub (tCur, j * rDim + k))
                val () = addTPT (0, 0, 0, 0.0)
                (* tmp1 = tCur * tCur *)
                fun mulTT (i, j, k, acc) =
                  if i >= rDim then ()
                  else if j >= rDim then mulTT (i + 1, 0, 0, 0.0)
                  else if k >= rDim then (RealArray.update (tmp1, i * rDim + j, acc); mulTT (i, j + 1, 0, 0.0))
                  else mulTT (i, j, k + 1, acc + RealArray.sub (tCur, i * rDim + k) * RealArray.sub (tCur, k * rDim + j))
                val () = mulTT (0, 0, 0, 0.0)
                fun cp idx =
                  if idx >= rDim * rDim then ()
                  else (
                    RealArray.update (tCur, idx, RealArray.sub (tmp1, idx));
                    RealArray.update (pCur, idx, RealArray.sub (tmp2, idx));
                    cp (idx + 1)
                  )
              in
                cp 0;
                dbl (iter + 1)
              end
        in
          dbl 0
        end
    end

  fun evalArmaKalmanFast (w : RealVector.vector, arFull : RealVector.vector, maFull : RealVector.vector)
      : real option =
    let
      val n = RealVector.length w
      val pStar = RealVector.length arFull
      val qStar = RealVector.length maFull
    in
      if pStar = 0 andalso qStar = 0 then
        let
          val sumSq = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 w
          val sig2 = Real.max (1.0e~18, sumSq / Real.fromInt n)
        in
          SOME (~0.5 * Real.fromInt n * (lnTwoPi + Math.ln sig2 + 1.0))
        end
      else
        let
          val rDim = Int.max (pStar, qStar + 1)
        in
          case solveArmaP1Raw (arFull, maFull, rDim) of
            NONE => NONE
          | SOME p1Vec =>
              let
                val phi = RealVector.tabulate (rDim, fn i => if i < pStar then RealVector.sub (arFull, i) else 0.0)
                val rV = RealVector.tabulate (rDim, fn i =>
                  if i = 0 then 1.0 else if i - 1 < qStar then RealVector.sub (maFull, i - 1) else 0.0)
                val a = RealArray.array (rDim, 0.0)
                val aUpd = RealArray.array (rDim, 0.0)
                val p = RealArray.tabulate (rDim * rDim, fn i => RealVector.sub (p1Vec, i))
                val pUpd = RealArray.array (rDim * rDim, 0.0)
                val tp = RealArray.array (rDim * rDim, 0.0)
                val kGain = RealArray.array (rDim, 0.0)
                val pRow0 = RealArray.array (rDim, 0.0)
                fun steadyLoop (t, fConst, lnF, invF, sumQuad, sumLogF) =
                  if t >= n then SOME (sumQuad, sumLogF)
                  else
                    let
                      val vt = RealVector.sub (w, t) - RealArray.sub (a, 0)
                      val a0 = RealArray.sub (a, 0) + RealArray.sub (kGain, 0) * vt
                      fun predA i =
                        if i >= rDim then ()
                        else
                          let
                            val aUpdNext =
                              if i + 1 < rDim then RealArray.sub (a, i + 1) + RealArray.sub (kGain, i + 1) * vt
                              else 0.0
                          in
                            RealArray.update (aUpd, i, RealVector.sub (phi, i) * a0 + aUpdNext);
                            predA (i + 1)
                          end
                      val () = predA 0
                      fun cpA i = if i >= rDim then () else (RealArray.update (a, i, RealArray.sub (aUpd, i)); cpA (i + 1))
                      val () = cpA 0
                    in
                      steadyLoop (t + 1, fConst, lnF, invF, sumQuad + (vt * vt) * invF, sumLogF + lnF)
                    end
                fun step (t, sumQuad, sumLogF) =
                  if t >= n then SOME (sumQuad, sumLogF)
                  else
                    let
                      val ft = RealArray.sub (p, 0)
                    in
                      if ft <= 1.0e~18 orelse not (Real.isFinite ft) then NONE
                      else
                        let
                          val vt = RealVector.sub (w, t) - RealArray.sub (a, 0)
                          val invF = 1.0 / ft
                          val lnF = Math.ln ft
                          fun prepK i =
                            if i >= rDim then ()
                            else (
                              RealArray.update (kGain, i, RealArray.sub (p, i * rDim) * invF);
                              RealArray.update (pRow0, i, RealArray.sub (p, i));
                              RealArray.update (aUpd, i, RealArray.sub (a, i) + RealArray.sub (kGain, i) * vt);
                              prepK (i + 1)
                            )
                          val () = prepK 0
                          (* pUpd = p - kGain * pRow0^T *)
                          fun updP (i, j) =
                            if i >= rDim then ()
                            else if j >= rDim then updP (i + 1, 0)
                            else (
                              RealArray.update (pUpd, i * rDim + j,
                                RealArray.sub (p, i * rDim + j) - RealArray.sub (kGain, i) * RealArray.sub (pRow0, j));
                              updP (i, j + 1)
                            )
                          val () = updP (0, 0)
                          (* a_{t+1} = T * aUpd *)
                          val a0 = RealArray.sub (aUpd, 0)
                          fun predA i =
                            if i >= rDim then ()
                            else (
                              RealArray.update (a, i,
                                RealVector.sub (phi, i) * a0 + (if i + 1 < rDim then RealArray.sub (aUpd, i + 1) else 0.0));
                              predA (i + 1)
                            )
                          val () = predA 0
                          (* tp = T * pUpd *)
                          fun mulTP (i, j) =
                            if i >= rDim then ()
                            else if j >= rDim then mulTP (i + 1, 0)
                            else
                              let
                                val v = RealVector.sub (phi, i) * RealArray.sub (pUpd, j) +
                                        (if i + 1 < rDim then RealArray.sub (pUpd, (i + 1) * rDim + j) else 0.0)
                              in
                                RealArray.update (tp, i * rDim + j, v);
                                mulTP (i, j + 1)
                              end
                          val () = mulTP (0, 0)
                          (* p_{t+1} = tp * T^T + R R^T, tracking maxDiff from old p *)
                          fun mulTPT (i, j, maxD) =
                            if i >= rDim then maxD
                            else if j > i then mulTPT (i + 1, 0, maxD)
                            else
                              let
                                val v = RealArray.sub (tp, i * rDim) * RealVector.sub (phi, j) +
                                        (if j + 1 < rDim then RealArray.sub (tp, i * rDim + j + 1) else 0.0) +
                                        RealVector.sub (rV, i) * RealVector.sub (rV, j)
                                val d = Real.abs (v - RealArray.sub (p, i * rDim + j))
                              in
                                RealArray.update (p, i * rDim + j, v);
                                RealArray.update (p, j * rDim + i, v);
                                mulTPT (i, j + 1, Real.max (maxD, d))
                              end
                          val maxD = mulTPT (0, 0, 0.0)
                          val sumQ' = sumQuad + (vt * vt) * invF
                          val sumL' = sumLogF + lnF
                        in
                          if maxD < 1.0e~12 then
                            (* Update kGain once for steady state and switch to O(r) loop *)
                            let
                              val ftNext = RealArray.sub (p, 0)
                              val invFNext = 1.0 / ftNext
                              fun updK i =
                                if i >= rDim then ()
                                else (RealArray.update (kGain, i, RealArray.sub (p, i * rDim) * invFNext); updK (i + 1))
                            in
                              updK 0;
                              steadyLoop (t + 1, ftNext, Math.ln ftNext, invFNext, sumQ', sumL')
                            end
                          else step (t + 1, sumQ', sumL')
                        end
                    end
              in
                case step (0, 0.0, 0.0) of
                  NONE => NONE
                | SOME (sq, slf) =>
                    let val sig2 = Real.max (1.0e~18, sq / Real.fromInt n)
                    in SOME (~0.5 * (Real.fromInt n * (lnTwoPi + Math.ln sig2 + 1.0) + slf)) end
              end
        end
    end

  (* Build Harvey-Gardner-Phillips state-space & evaluate exact Kalman log-likelihood via StateSpace.kalmanFilter *)
  fun evalArmaKalman (w : RealVector.vector, arFull : RealVector.vector, maFull : RealVector.vector,
                      enforceStationary : bool)
      : {logLik : real, sigma2 : real, innovations : RealVector.vector, fVars : RealVector.vector,
         rDim : int, forecastState : RealVector.vector, forecastCov : RealVector.vector} =
    let
      val n = RealVector.length w
      val pStar = RealVector.length arFull
      val qStar = RealVector.length maFull
    in
      if pStar = 0 andalso qStar = 0 then
        let
          val sumSq = RealVector.foldl (fn (v, acc) => acc + v * v) 0.0 w
          val sig2 = Real.max (1.0e~18, sumSq / Real.fromInt n)
          val ll = ~0.5 * Real.fromInt n * (lnTwoPi + Math.ln sig2 + 1.0)
        in
          {logLik = ll, sigma2 = sig2, innovations = w,
           fVars = RealVector.tabulate (n, fn _ => 1.0),
           rDim = 0,
           forecastState = RealVector.tabulate (0, fn _ => 0.0),
           forecastCov = RealVector.tabulate (0, fn _ => 0.0)}
        end
      else
        let
          val rDim = Int.max (pStar, qStar + 1)
          val tArr = RealArray.array (rDim * rDim, 0.0)
          fun fillT i =
            if i >= rDim then ()
            else (
              if i < pStar then RealArray.update (tArr, i * rDim, RealVector.sub (arFull, i))
              else ();
              if i + 1 < rDim then RealArray.update (tArr, i * rDim + i + 1, 1.0)
              else ();
              fillT (i + 1)
            )
          val () = fillT 0
          val rArr = RealArray.array (rDim, 0.0)
          val () = RealArray.update (rArr, 0, 1.0)
          fun fillR i =
            if i >= qStar then ()
            else (RealArray.update (rArr, i + 1, RealVector.sub (maFull, i)); fillR (i + 1))
          val () = fillR 0
          val tMat = T.fromRealVector ([rDim, rDim], RealArray.vector tArr)
          val rMat = T.fromRealVector ([rDim, 1], RealArray.vector rArr)
          val zArr = RealArray.array (rDim, 0.0)
          val () = RealArray.update (zArr, 0, 1.0)
          val zMat = T.fromRealVector ([1, rDim], RealArray.vector zArr)
          val qMat = T.ones D.f64 [1, 1]
          val hMat = T.zeros D.f64 [1, 1]
          val a1 = T.zeros D.f64 [rDim]
          val rrt = B.matmul (rMat, T.transpose rMat)
          val (p1, useDiffuse) =
            if enforceStationary then (solveArmaStationaryP1 (tMat, rrt, rDim), false)
            else
              let
                val pOpt = SOME (solveArmaStationaryP1 (tMat, rrt, rDim)) handle _ => NONE
              in
                case pOpt of
                  SOME p =>
                    let val minDiag = T.item (T.min {axes = NONE, keepdims = false} (T.diag (p, 0)))
                    in if minDiag > 0.0 andalso Real.isFinite minDiag then (p, false)
                       else (T.identity D.f64 rDim, true)
                    end
                | NONE => (T.identity D.f64 rDim, true)
              end
          val spec : StateSpace.ssm_spec = {
            Z = StateSpace.TimeInvariant zMat,
            T = StateSpace.TimeInvariant tMat,
            R = StateSpace.TimeInvariant rMat,
            Q = StateSpace.TimeInvariant qMat,
            H = StateSpace.TimeInvariant hMat,
            d = NONE,
            c = NONE,
            a1 = a1,
            P1 = p1,
            diffuse = useDiffuse
          }
          val kf = StateSpace.kalmanFilter spec (T.fromRealVector ([n, 1], w))
          val vVec = T.toRealVector (T.reshape (#innovations kf, [n]))
          val fVec = T.toRealVector (T.reshape (#innovationCov kf, [n]))
          val dSteps = #diffuseSteps kf
          val nCalc = Int.max (1, n - dSteps)
          fun accum (t, sumQuad, sumLogF) =
            if t >= n then (sumQuad, sumLogF)
            else if t < dSteps then accum (t + 1, sumQuad, sumLogF)
            else
              let
                val vt = RealVector.sub (vVec, t)
                val ft = Real.max (1.0e~18, RealVector.sub (fVec, t))
              in
                accum (t + 1, sumQuad + (vt * vt) / ft, sumLogF + Math.ln ft)
              end
          val (sumQuad, sumLogF) = accum (0, 0.0, 0.0)
          val sig2 = Real.max (1.0e~18, sumQuad / Real.fromInt nCalc)
          val ll = ~0.5 * (Real.fromInt nCalc * (lnTwoPi + Math.ln sig2 + 1.0) + sumLogF)
        in
          {logLik = ll, sigma2 = sig2, innovations = vVec, fVars = fVec,
           rDim = rDim,
           forecastState = T.toRealVector (#forecastState kf),
           forecastCov = T.toRealVector (#forecastCov kf)}
        end
    end

  (* Fast Hannan-Rissanen CSS initialization for SARIMA(p,d,q)(P,D,Q)_s *)
  fun cssInitArma (w : RealVector.vector, p : int, q : int, sp : int, sq : int, s : int)
      : RealVector.vector * RealVector.vector * RealVector.vector * RealVector.vector =
    let
      val n = RealVector.length w
      val pMax = p + sp * s
      val qMax = q + sq * s
      val zeroVec = fn len => RealVector.tabulate (len, fn _ => 0.0)
    in
      if p + q + sp + sq = 0 then (zeroVec 0, zeroVec 0, zeroVec 0, zeroVec 0)
      else if q = 0 andalso sq = 0 then
        (* Pure AR / SAR: Yule-Walker or OLS initialization *)
        let
          val lagIdxs =
            List.tabulate (p, fn i => i + 1) @
            List.tabulate (sp, fn j => (j + 1) * s)
          val maxL = Int.max (p, sp * s)
          val rows = n - maxL
          val nCols = List.length lagIdxs
        in
          if rows <= nCols + 2 then (zeroVec p, zeroVec 0, zeroVec sp, zeroVec 0)
          else
            let
              val xArr = RealArray.array (rows * nCols, 0.0)
              val yArr = RealArray.array (rows, 0.0)
              val idxVec = Vector.fromList lagIdxs
              fun fill r =
                if r >= rows then ()
                else
                  let
                    val t = r + maxL
                    val () = RealArray.update (yArr, r, RealVector.sub (w, t))
                    fun fillC c =
                      if c >= nCols then ()
                      else (
                        RealArray.update (xArr, r * nCols + c, RealVector.sub (w, t - Vector.sub (idxVec, c)));
                        fillC (c + 1)
                      )
                  in fillC 0; fill (r + 1) end
              val () = fill 0
              val (beta, _, _) =
                lstsqSafe (T.fromRealVector ([rows, nCols], RealArray.vector xArr),
                           T.fromRealVector ([rows], RealArray.vector yArr))
              val ar0 = RealVector.tabulate (p, fn i => RealVector.sub (beta, i))
              val sar0 = RealVector.tabulate (sp, fn j => RealVector.sub (beta, p + j))
            in
              (ar0, zeroVec 0, sar0, zeroVec 0)
            end
        end
      else
        (* Hannan-Rissanen Step 1: long AR(h) to estimate innovations eps_hat *)
        let
          val h = Int.min (n div 3, Int.max (pMax + qMax + 2, 2 * (p + q + sp + sq) + 4))
          val h = Int.max (1, h)
          val rows1 = n - h
        in
          if rows1 <= h + 2 then (zeroVec p, zeroVec q, zeroVec sp, zeroVec sq)
          else
            let
              val x1 = RealArray.array (rows1 * h, 0.0)
              val y1 = RealArray.array (rows1, 0.0)
              fun fill1 r =
                if r >= rows1 then ()
                else
                  let
                    val t = r + h
                    val () = RealArray.update (y1, r, RealVector.sub (w, t))
                    fun cLoop j =
                      if j >= h then ()
                      else (
                        RealArray.update (x1, r * h + j, RealVector.sub (w, t - j - 1));
                        cLoop (j + 1)
                      )
                  in cLoop 0; fill1 (r + 1) end
              val () = fill1 0
              val (_, epsTail, _) =
                lstsqSafe (T.fromRealVector ([rows1, h], RealArray.vector x1),
                           T.fromRealVector ([rows1], RealArray.vector y1))
              val eps = RealArray.array (n, 0.0)
              fun cpEps i =
                if i >= rows1 then ()
                else (RealArray.update (eps, h + i, RealVector.sub (epsTail, i)); cpEps (i + 1))
              val () = cpEps 0
              (* Step 2: OLS of w_t on lags of w and lags of eps *)
              val startT = h + Int.max (pMax, qMax)
              val rows2 = n - startT
              val arLags = List.tabulate (p, fn i => i + 1)
              val sarLags = List.tabulate (sp, fn j => (j + 1) * s)
              val maLags = List.tabulate (q, fn i => i + 1)
              val smaLags = List.tabulate (sq, fn j => (j + 1) * s)
              val nCols2 = p + sp + q + sq
            in
              if rows2 <= nCols2 + 2 then (zeroVec p, zeroVec q, zeroVec sp, zeroVec sq)
              else
                let
                  val x2 = RealArray.array (rows2 * nCols2, 0.0)
                  val y2 = RealArray.array (rows2, 0.0)
                  val arVec = Vector.fromList (arLags @ sarLags)
                  val maVec = Vector.fromList (maLags @ smaLags)
                  val nAr = p + sp
                  val nMa = q + sq
                  fun fill2 r =
                    if r >= rows2 then ()
                    else
                      let
                        val t = startT + r
                        val off = r * nCols2
                        val () = RealArray.update (y2, r, RealVector.sub (w, t))
                        fun fillA j =
                          if j >= nAr then ()
                          else (
                            RealArray.update (x2, off + j, RealVector.sub (w, t - Vector.sub (arVec, j)));
                            fillA (j + 1)
                          )
                        fun fillM j =
                          if j >= nMa then ()
                          else (
                            RealArray.update (x2, off + nAr + j, RealArray.sub (eps, t - Vector.sub (maVec, j)));
                            fillM (j + 1)
                          )
                      in fillA 0; fillM 0; fill2 (r + 1) end
                  val () = fill2 0
                  val (beta2, _, _) =
                    lstsqSafe (T.fromRealVector ([rows2, nCols2], RealArray.vector x2),
                               T.fromRealVector ([rows2], RealArray.vector y2))
                  val ar0 = RealVector.tabulate (p, fn i => RealVector.sub (beta2, i))
                  val sar0 = RealVector.tabulate (sp, fn i => RealVector.sub (beta2, p + i))
                  val ma0 = RealVector.tabulate (q, fn i => RealVector.sub (beta2, p + sp + i))
                  val sma0 = RealVector.tabulate (sq, fn i => RealVector.sub (beta2, p + sp + q + i))
                in
                  (ar0, ma0, sar0, sma0)
                end
            end
        end
    end

  fun fitSarimaxCore (fastSelect : bool)
      {order = ord as {p, d, q},
       seasonal = seas as {P = sp, D = sd, Q = sq, s},
       exog, trend, enforceStationarity, enforceInvertibility} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("fitSarimax", 2, y)
        val () =
          if p < 0 orelse d < 0 orelse q < 0 orelse sp < 0 orelse sd < 0 orelse sq < 0 then
            StatsError.fail (StatsError.InvalidConfig, "fitSarimax: orders must be >= 0")
          else if p > #maxOrder lim orelse d > #maxOrder lim orelse q > #maxOrder lim
               orelse sp > #maxOrder lim orelse sd > #maxOrder lim orelse sq > #maxOrder lim then
            StatsError.fail (StatsError.LimitExceeded, "fitSarimax: order exceeds maxOrder")
          else if (sp > 0 orelse sd > 0 orelse sq > 0) andalso s < 2 then
            StatsError.fail (StatsError.InvalidConfig, "fitSarimax: seasonal period s must be >= 2")
          else if s < 0 orelse s > #maxOrder lim then
            StatsError.fail (StatsError.InvalidConfig, "fitSarimax: invalid seasonal period s")
          else ()

        val (nExog, exogVecOpt) =
          case exog of
            NONE => (0, NONE)
          | SOME ex =>
              let val (nr, nc, ev) = checkSeries2D ("fitSarimax.exog", n, 1, ex)
              in
                if nr <> n then
                  StatsError.fail (StatsError.ShapeMismatch, "fitSarimax: exog row count must match y length")
                else (nc, SOME ev)
              end

        val sEff = if sp + sd + sq = 0 then 0 else s
        val dTotal = d + sd * sEff
        val () =
          if n - dTotal < 2 then
            StatsError.fail (StatsError.InsufficientData, "fitSarimax: insufficient observations after differencing")
          else ()
        val yDiff = applyDifferencing (yVec, d, sd, sEff)
        val nEff = RealVector.length yDiff
        val exogDiffCols : RealVector.vector vector =
          case exogVecOpt of
            NONE => Vector.fromList []
          | SOME ev =>
              Vector.tabulate (nExog, fn c =>
                let val col = RealVector.tabulate (n, fn i => RealVector.sub (ev, i * nExog + c))
                in applyDifferencing (col, d, sd, sEff) end)

        val nMeanParams = (if trend then 1 else 0) + nExog
        val nArmParams = p + q + sp + sq
        val nTotalParams = nMeanParams + nArmParams
        val maxLagOrder = Int.max (p + sp * sEff, q + sq * sEff)
        val () =
          if nEff <= nTotalParams + 1 orelse nEff <= maxLagOrder then
            StatsError.fail (StatsError.InsufficientData, "fitSarimax: too few observations for model orders and parameter count")
          else ()

        (* Verify exogenous matrix and post-differencing mean design have full column rank *)
        val () =
          case exogVecOpt of
            NONE => ()
          | SOME ev =>
              let
                val origNorms = RealVector.tabulate (nExog, fn c =>
                  let
                    fun ss (i, acc) =
                      if i >= n then Math.sqrt acc
                      else let val v = RealVector.sub (ev, i * nExog + c) in ss (i + 1, acc + v * v) end
                  in ss (0, 0.0) end)
                val trendScale = Math.sqrt (Real.fromInt nEff)
                val xScaledArr = RealArray.array (nEff * nMeanParams, 0.0)
                fun fillS r =
                  if r >= nEff then ()
                  else
                    let
                      val off = r * nMeanParams
                      val colStart =
                        if trend then (RealArray.update (xScaledArr, off, 1.0 / trendScale); 1) else 0
                      fun fillE c =
                        if c >= nExog then ()
                        else
                          let val s = RealVector.sub (origNorms, c)
                              val v = if Real.== (s, 0.0) then 0.0
                                      else RealVector.sub (Vector.sub (exogDiffCols, c), r) / s
                          in RealArray.update (xScaledArr, off + colStart + c, v); fillE (c + 1) end
                    in fillE 0; fillS (r + 1) end
                val () = fillS 0
                val {r = rMat, ...} = L.qrPivoted {mode = L.QrReduced}
                                        (T.fromRealVector ([nEff, nMeanParams], RealArray.vector xScaledArr))
                val rv = T.toRealVector rMat
                val r00Abs = Real.abs (RealVector.sub (rv, 0))
                val rankTol = Real.max (1.0e~11, Real.fromInt (Int.max (nEff, nMeanParams)) * 2.220446049250313e~14)
                val fullRank =
                  if r00Abs <= rankTol then false
                  else
                    let
                      fun chk k =
                        if k >= nMeanParams then true
                        else if Real.abs (RealVector.sub (rv, k * nMeanParams + k)) <= rankTol * r00Abs then false
                        else chk (k + 1)
                    in chk 0 end
              in
                if not fullRank then
                  StatsError.fail (StatsError.RankDeficient, "fitSarimax: exogenous design matrix is rank-deficient or collinear")
                else ()
              end

        (* Initial regression estimates for trend & exog *)
        val (initTrend, initExog) =
          if nMeanParams = 0 then (0.0, RealVector.tabulate (0, fn _ => 0.0))
          else
            let
              val xArr = RealArray.array (nEff * nMeanParams, 0.0)
              fun fill r =
                if r >= nEff then ()
                else
                  let
                    val off = r * nMeanParams
                    val colStart =
                      if trend then (RealArray.update (xArr, off, 1.0); 1) else 0
                    fun fillE c =
                      if c >= nExog then ()
                      else (
                        RealArray.update (xArr, off + colStart + c,
                          RealVector.sub (Vector.sub (exogDiffCols, c), r));
                        fillE (c + 1)
                      )
                  in fillE 0; fill (r + 1) end
              val () = fill 0
              val (beta, _, _) =
                lstsqSafe (T.fromRealVector ([nEff, nMeanParams], RealArray.vector xArr),
                           T.fromRealVector ([nEff], yDiff))
              val tr0 = if trend then RealVector.sub (beta, 0) else 0.0
              val ex0 = RealVector.tabulate (nExog, fn c =>
                RealVector.sub (beta, (if trend then 1 else 0) + c))
            in
              (tr0, ex0)
            end

        fun computeW (trVal : real, exBeta : RealVector.vector) : RealVector.vector =
          if nMeanParams = 0 then yDiff
          else
            RealVector.tabulate (nEff, fn i =>
              let
                val base = if trend then RealVector.sub (yDiff, i) - trVal else RealVector.sub (yDiff, i)
                fun subE (c, acc) =
                  if c >= nExog then acc
                  else subE (c + 1, acc - RealVector.sub (exBeta, c) *
                                         RealVector.sub (Vector.sub (exogDiffCols, c), i))
              in
                subE (0, base)
              end)

        val w0 = computeW (initTrend, initExog)
        val (ar0, ma0, sar0, sma0) = cssInitArma (w0, p, q, sp, sq, sEff)

        fun unpackUnconstrained (theta : RealVector.vector) =
          let
            val idx0 = ref 0
            fun take k =
              let
                val start = !idx0
                val v = RealVector.tabulate (k, fn i => RealVector.sub (theta, start + i))
              in idx0 := start + k; v end
            val trOpt = if trend then SOME (RealVector.sub (take 1, 0)) else NONE
            val exVec = take nExog
            val uAr = take p
            val uMa = take q
            val uSar = take sp
            val uSma = take sq
            val ar = if enforceStationarity then unconstrainedToAr uAr else uAr
            val ma = if enforceInvertibility then unconstrainedToMa uMa else uMa
            val sar = if enforceStationarity then unconstrainedToAr uSar else uSar
            val sma = if enforceInvertibility then unconstrainedToMa uSma else uSma
          in
            {trOpt = trOpt, exVec = exVec, ar = ar, ma = ma, sar = sar, sma = sma}
          end

        fun evalArmaCss (w : RealVector.vector, arFull : RealVector.vector, maFull : RealVector.vector) : real =
          let
            val pStar = RealVector.length arFull
            val qStar = RealVector.length maFull
            val eArr = RealArray.array (nEff, 0.0)
            fun loop (t, sse) =
              if t >= nEff then sse
              else
                let
                  fun sumA (i, acc) =
                    if i >= pStar orelse t - i - 1 < 0 then acc
                    else sumA (i + 1, acc + RealVector.sub (arFull, i) * RealVector.sub (w, t - i - 1))
                  fun sumM (j, acc) =
                    if j >= qStar orelse t - j - 1 < 0 then acc
                    else sumM (j + 1, acc + RealVector.sub (maFull, j) * RealArray.sub (eArr, t - j - 1))
                  val et = RealVector.sub (w, t) - sumA (0, 0.0) - sumM (0, 0.0)
                in
                  RealArray.update (eArr, t, et);
                  loop (t + 1, sse + et * et)
                end
            val sse = loop (0, 0.0)
            val sig2 = Real.max (1.0e~18, sse / Real.fromInt nEff)
          in
            ~0.5 * Real.fromInt nEff * (lnTwoPi + Math.ln sig2 + 1.0)
          end

        fun evalNegLogLik (theta : RealVector.vector) : real =
          let
            val {trOpt, exVec, ar, ma, sar, sma} = unpackUnconstrained theta
            val trVal = Option.getOpt (trOpt, 0.0)
            val w = computeW (trVal, exVec)
            val arFull = expandArPoly (ar, sar, sEff)
            val maFull = expandMaPoly (ma, sma, sEff)
          in
            if fastSelect then ~(evalArmaCss (w, arFull, maFull))
            else
              case evalArmaKalmanFast (w, arFull, maFull) of
                SOME ll => ~ll
              | NONE => ~(#logLik (evalArmaKalman (w, arFull, maFull, enforceStationarity)))
          end

        (* Initial unconstrained vector *)
        val uAr0 = if enforceStationarity then pacfToUnconstrained (arToPacf ar0) else ar0
        val uMa0 = if enforceInvertibility then pacfToUnconstrained (arToPacf (RealVector.map (fn x => ~x) ma0)) else ma0
        val uSar0 = if enforceStationarity then pacfToUnconstrained (arToPacf sar0) else sar0
        val uSma0 = if enforceInvertibility then pacfToUnconstrained (arToPacf (RealVector.map (fn x => ~x) sma0)) else sma0
        val initList =
          (if trend then [initTrend] else []) @
          List.tabulate (nExog, fn i => RealVector.sub (initExog, i)) @
          List.tabulate (p, fn i => RealVector.sub (uAr0, i)) @
          List.tabulate (q, fn i => RealVector.sub (uMa0, i)) @
          List.tabulate (sp, fn i => RealVector.sub (uSar0, i)) @
          List.tabulate (sq, fn i => RealVector.sub (uSma0, i))
        val thetaInit = RealVector.fromList initList

        val (thetaOpt, converged) =
          if nTotalParams = 0 then (thetaInit, true)
          else
            let
              fun objTen v =
                evalNegLogLik (T.toRealVector v)
                handle _ => 1.0e50
              fun gradTen v =
                let
                  val x = T.toRealVector v
                  val k = RealVector.length x
                  val arr = RealArray.array (k, 0.0)
                  fun loop i =
                    if i >= k then ()
                    else
                      let
                        val xi = RealVector.sub (x, i)
                        val h = 1.0e~5 * Real.max (1.0, Real.abs xi)
                        val xp = RealVector.tabulate (k, fn j => if j = i then xi + h else RealVector.sub (x, j))
                        val xm = RealVector.tabulate (k, fn j => if j = i then xi - h else RealVector.sub (x, j))
                        val fp = evalNegLogLik xp handle _ => 1.0e50
                        val fm = evalNegLogLik xm handle _ => 1.0e50
                      in
                        RealArray.update (arr, i, (fp - fm) / (2.0 * h));
                        loop (i + 1)
                      end
                  val () = loop 0
                in
                  T.fromRealVector ([k], RealArray.vector arr)
                end
              val r1 =
                TensorOptimize.lbfgs {
                  objective = objTen,
                  grad = gradTen,
                  initial = T.fromRealVector ([nTotalParams], thetaInit),
                  historySize = 10,
                  gradTol = if fastSelect then 1.0e~3 else 1.0e~5,
                  stepTol = if fastSelect then 1.0e~6 else 1.0e~8,
                  maxIter = if fastSelect then 25 else 80
                }
            in
              if #converged r1 orelse fastSelect then (T.toRealVector (#params r1), #converged r1)
              else
                let
                  val gEnd = gradTen (#params r1)
                  val gNorm = T.item (T.max {axes = NONE, keepdims = false} (T.abs gEnd))
                in
                  if gNorm < 1.0e~2 then (T.toRealVector (#params r1), true)
                  else
                    let
                      val stepVec = RealVector.tabulate (nTotalParams, fn _ => 0.1)
                      val r2 = Optimize.nelderMead {
                        objective = fn v => evalNegLogLik v handle _ => 1.0e50,
                        initial = T.toRealVector (#params r1),
                        step = stepVec,
                        tol = 1.0e~6,
                        maxIter = 120
                      }
                    in
                      if #objective r2 < #objective r1 then (#params r2, #converged r2)
                      else (T.toRealVector (#params r1), #converged r1)
                    end
                end
            end

        val {trOpt, exVec, ar, ma, sar, sma} = unpackUnconstrained thetaOpt
        val trVal = Option.getOpt (trOpt, 0.0)
        val wOpt = computeW (trVal, exVec)
        val arFull = expandArPoly (ar, sar, sEff)
        val maFull = expandMaPoly (ma, sma, sEff)
        val (ll, sig2, innov, rDimFit, fcStateFit, fcCovFit) =
          if fastSelect then
            (evalArmaCss (wOpt, arFull, maFull), 1.0,
             RealVector.tabulate (0, fn _ => 0.0), 0,
             RealVector.tabulate (0, fn _ => 0.0),
             RealVector.tabulate (0, fn _ => 0.0))
          else
            let val finalRes = evalArmaKalman (wOpt, arFull, maFull, enforceStationarity)
            in (#logLik finalRes, #sigma2 finalRes, #innovations finalRes,
                #rDim finalRes, #forecastState finalRes, #forecastCov finalRes) end

        (* Build constrained parameter vector and compute finite-difference Hessian SEs
           in constrained parameter coordinates *)
        val paramNamesList =
          (if trend then ["intercept"] else []) @
          List.tabulate (nExog, fn i => "exog" ^ Int.toString (i + 1)) @
          List.tabulate (p, fn i => "ar.L" ^ Int.toString (i + 1)) @
          List.tabulate (q, fn i => "ma.L" ^ Int.toString (i + 1)) @
          List.tabulate (sp, fn i => "ar.S.L" ^ Int.toString ((i + 1) * sEff)) @
          List.tabulate (sq, fn i => "ma.S.L" ^ Int.toString ((i + 1) * sEff))
        val paramValsList =
          (if trend then [trVal] else []) @
          List.tabulate (nExog, fn i => RealVector.sub (exVec, i)) @
          List.tabulate (p, fn i => RealVector.sub (ar, i)) @
          List.tabulate (q, fn i => RealVector.sub (ma, i)) @
          List.tabulate (sp, fn i => RealVector.sub (sar, i)) @
          List.tabulate (sq, fn i => RealVector.sub (sma, i))
        val paramVals = RealVector.fromList paramValsList
        val paramNames = Vector.fromList paramNamesList

        fun evalNegLlConstrained (pv : RealVector.vector) : real =
          let
            val idx = ref 0
            fun take k =
              let val s0 = !idx val v = RealVector.tabulate (k, fn i => RealVector.sub (pv, s0 + i))
              in idx := s0 + k; v end
            val trV = if trend then RealVector.sub (take 1, 0) else 0.0
            val exV = take nExog
            val arV = take p
            val maV = take q
            val sarV = take sp
            val smaV = take sq
            val w = computeW (trV, exV)
            val arF = expandArPoly (arV, sarV, sEff)
            val maF = expandMaPoly (maV, smaV, sEff)
          in
            case evalArmaKalmanFast (w, arF, maF) of
              SOME ll => ~ll
            | NONE => ~(#logLik (evalArmaKalman (w, arF, maF, false)))
          end

        val seVec =
          if nTotalParams = 0 orelse fastSelect then RealVector.tabulate (nTotalParams, fn _ => 0.0)
          else
            let
              val k = nTotalParams
              val f0 = evalNegLlConstrained paramVals
              val hStep = RealVector.tabulate (k, fn i => 1.0e~4 * Real.max (1.0, Real.abs (RealVector.sub (paramVals, i))))
              val hess = RealArray.array (k * k, 0.0)
              fun fillH (i, j) =
                if i >= k then ()
                else if j > i then fillH (i + 1, 0)
                else if i = j then
                  let
                    val hi = RealVector.sub (hStep, i)
                    val vp = RealVector.tabulate (k, fn m => if m = i then RealVector.sub (paramVals, m) + hi else RealVector.sub (paramVals, m))
                    val vm = RealVector.tabulate (k, fn m => if m = i then RealVector.sub (paramVals, m) - hi else RealVector.sub (paramVals, m))
                    val fp = evalNegLlConstrained vp handle _ => f0
                    val fm = evalNegLlConstrained vm handle _ => f0
                    val d2 = (fp - 2.0 * f0 + fm) / (hi * hi)
                  in
                    RealArray.update (hess, i * k + i, d2);
                    fillH (i, j + 1)
                  end
                else
                  let
                    val hi = RealVector.sub (hStep, i)
                    val hj = RealVector.sub (hStep, j)
                    fun evalAt (si, sj) =
                      let
                        val v = RealVector.tabulate (k, fn m =>
                          let val base = RealVector.sub (paramVals, m)
                          in if m = i then base + si * hi else if m = j then base + sj * hj else base end)
                      in evalNegLlConstrained v handle _ => f0 end
                    val d2 = (evalAt (1.0, 1.0) - evalAt (1.0, ~1.0) - evalAt (~1.0, 1.0) + evalAt (~1.0, ~1.0)) / (4.0 * hi * hj)
                  in
                    RealArray.update (hess, i * k + j, d2);
                    RealArray.update (hess, j * k + i, d2);
                    fillH (i, j + 1)
                  end
              val () = fillH (0, 0)
              val covMat = matInvSpdOrPinv (T.fromRealVector ([k, k], RealArray.vector hess))
              val covVec = T.toRealVector covMat
            in
              RealVector.tabulate (k, fn i =>
                let val v = RealVector.sub (covVec, i * k + i)
                in if v > 0.0 andalso Real.isFinite v then Math.sqrt v else 0.0 end)
            end

        (* Fitted values on differenced scale, or original scale for d=D=0 *)
        val fittedVec =
          if fastSelect then RealVector.tabulate (0, fn _ => 0.0)
          else RealVector.tabulate (nEff, fn i => RealVector.sub (yDiff, i) - RealVector.sub (innov, i))
        val kTotal = Real.fromInt (nTotalParams + 1) (* +1 for sigma2 *)
        val nf = Real.fromInt nEff
        val aic = ~2.0 * ll + 2.0 * kTotal
        val aicc =
          if nf - kTotal - 1.0 > 0.0 then
            aic + (2.0 * kTotal * (kTotal + 1.0)) / (nf - kTotal - 1.0)
          else Real.posInf
        val bic = ~2.0 * ll + kTotal * Math.ln nf
      in
        {
          order = ord,
          seasonal = seas,
          hasTrend = trend,
          n = n,
          nEff = nEff,
          nExog = nExog,
          yOrig = yVec,
          yDiff = yDiff,
          exogOrig = exogVecOpt,
          ar = ar,
          ma = ma,
          sar = sar,
          sma = sma,
          trendVal = trOpt,
          exogParams = if nExog > 0 then SOME exVec else NONE,
          seVec = seVec,
          paramNames = paramNames,
          paramVals = paramVals,
          residuals = innov,
          fitted = fittedVec,
          sigma2 = sig2,
          logLik = ll,
          aic = aic,
          aicc = aicc,
          bic = bic,
          converged = converged,
          rDim = rDimFit,
          forecastState = fcStateFit,
          forecastCov = fcCovFit
        }
      end)

  fun fitSarimax spec y = fitSarimaxCore false spec y

  fun fitArima {order, trend} y =
    fitSarimax {
      order = order,
      seasonal = {P = 0, D = 0, Q = 0, s = 0},
      exog = NONE,
      trend = trend,
      enforceStationarity = true,
      enforceInvertibility = true
    } y

  (* OCSB test (Osborn, Chui, Smith & Birchenhall 1988) for seasonal differencing D *)
  fun ocsbNeedSeasonalDiff (yVec : RealVector.vector, s : int) : bool =
    let
      val n = RealVector.length yVec
    in
      if n < 2 * s + 6 then false
      else
        let
          (* Check seasonal strength via STL if n >= 2*s, or OCSB regression *)
          val dy = differenceOnce (yVec, 1)
          val dsy = differenceOnce (yVec, s)
          val n1 = RealVector.length dy
          (* Delta_s Delta y_t = b1 * Delta_s y_{t-1} + b2 * Delta y_{t-s} + lags *)
          val startT = s + 2
          val rows = n - startT
        in
          if rows <= 6 then false
          else
            let
              val xArr = RealArray.array (rows * 3, 0.0)
              val yArr = RealArray.array (rows, 0.0)
              fun fill r =
                if r >= rows then ()
                else
                  let
                    val t = startT + r
                    val dd = RealVector.sub (dy, t - 1) - RealVector.sub (dy, t - 1 - s)
                    val z4 = RealVector.sub (dsy, t - 1 - s)
                    val z5 = RealVector.sub (dy, t - 1 - s)
                  in
                    RealArray.update (yArr, r, dd);
                    RealArray.update (xArr, r * 3, 1.0);
                    RealArray.update (xArr, r * 3 + 1, z4);
                    RealArray.update (xArr, r * 3 + 2, z5);
                    fill (r + 1)
                  end
              val () = fill 0
              val {beta, se, ...} =
                olsWithCov (T.fromRealVector ([rows, 3], RealArray.vector xArr),
                            T.fromRealVector ([rows], RealArray.vector yArr))
              val se2 = RealVector.sub (se, 2)
              val tStat = if se2 > 0.0 then RealVector.sub (beta, 2) / se2 else 0.0
              (* Hashemi/Hyndman-Khandakar OCSB threshold around ~1.803 for monthly/general *)
              val thresh = ~1.803
            in
              tStat > thresh
            end
            handle _ => false
        end
    end

  fun autoArima {maxP, maxD, maxQ, maxSP, maxSD, maxSQ, period, exog, seasonal, stepwise, ic} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("autoArima", 4, y)
        val () =
          if maxP < 0 orelse maxD < 0 orelse maxQ < 0
             orelse maxSP < 0 orelse maxSD < 0 orelse maxSQ < 0 then
            StatsError.fail (StatsError.InvalidConfig, "autoArima: max orders must be >= 0")
          else if seasonal andalso period < 2 then
            StatsError.fail (StatsError.InvalidConfig, "autoArima: seasonal period must be >= 2")
          else ()
        val icLower = lowerString ic
        val () =
          if icLower <> "aicc" andalso icLower <> "aic" andalso icLower <> "bic" then
            StatsError.fail (StatsError.InvalidConfig, "autoArima: ic must be \"aicc\", \"aic\", or \"bic\"")
          else ()

        val sEff = if seasonal then period else 0
        val capD = if seasonal andalso n >= 2 * period + 6 then maxSD else 0
        fun findSeasD (curY : RealVector.vector, dS : int) : int =
          if dS >= capD then dS
          else if ocsbNeedSeasonalDiff (curY, sEff) then
            findSeasD (differenceOnce (curY, sEff), dS + 1)
          else dS
        val chosenDSeas = if seasonal andalso capD > 0 then findSeasD (yVec, 0) else 0
        val yAfterS = applyDifferencing (yVec, 0, chosenDSeas, sEff)

        fun findD (curY : RealVector.vector, dOrd : int) : int =
          if dOrd >= maxD orelse RealVector.length curY < 8 then dOrd
          else
            let
              val res = kpssTest {trend = TrendConst, lags = NONE}
                          (T.fromRealVector ([RealVector.length curY], curY))
            in
              if #pValue res < 0.05 then findD (differenceOnce (curY, 1), dOrd + 1)
              else dOrd
            end
            handle StatsError.Error _ => dOrd
        val chosenD = findD (yAfterS, 0)

        fun scoreFit (fit : arima_fit) : real =
          if icLower = "aic" then #aic fit
          else if icLower = "bic" then #bic fit
          else #aicc fit

        type model_key = int * int * int * int * bool
        val visited : (model_key * arima_fit) list ref = ref []
        fun keyEq ((p1,q1,P1,Q1,t1) : model_key, (p2,q2,P2,Q2,t2) : model_key) =
          p1 = p2 andalso q1 = q2 andalso P1 = P2 andalso Q1 = Q2 andalso t1 = t2
        fun lookupKey k =
          List.find (fn (kk, _) => keyEq (kk, k)) (!visited)

        val effMaxSP = if seasonal then maxSP else 0
        val effMaxSQ = if seasonal then maxSQ else 0

        fun tryModel (p, q, sp, sq, tr) : arima_fit option =
          if p < 0 orelse p > maxP orelse q < 0 orelse q > maxQ
             orelse sp < 0 orelse sp > effMaxSP orelse sq < 0 orelse sq > effMaxSQ then
            NONE
          else if tr andalso (chosenD + chosenDSeas > 1) then
            NONE
          else
            let val key = (p, q, sp, sq, tr)
            in
              case lookupKey key of
                SOME (_, f) => SOME f
              | NONE =>
                  let
                    val fitOpt =
                      SOME (fitSarimaxCore true {
                        order = {p = p, d = chosenD, q = q},
                        seasonal = {P = sp, D = chosenDSeas, Q = sq, s = sEff},
                        exog = exog,
                        trend = tr,
                        enforceStationarity = true,
                        enforceInvertibility = true
                      } y)
                      handle StatsError.Error _ => NONE
                  in
                    case fitOpt of
                      SOME f => (visited := (key, f) :: (!visited); SOME f)
                    | NONE => NONE
                  end
            end

        val allowTrend = (chosenD + chosenDSeas <= 1)
        fun updateBest (candOpt, bestOpt) =
          case (candOpt, bestOpt) of
            (NONE, b) => b
          | (SOME f, NONE) => SOME f
          | (SOME f, SOME b) => if scoreFit f < scoreFit b then SOME f else SOME b

        val bestFit =
          if stepwise then
            let
              val p2 = Int.min (2, maxP)
              val q2 = Int.min (2, maxQ)
              val sp1 = Int.min (1, effMaxSP)
              val sq1 = Int.min (1, effMaxSQ)
              val starts = [
                (p2, q2, sp1, sq1, allowTrend),
                (0, 0, 0, 0, allowTrend),
                (Int.min (1, maxP), 0, sp1, 0, allowTrend),
                (0, Int.min (1, maxQ), 0, sq1, allowTrend),
                (0, 0, 0, 0, false)
              ]
              val initBest =
                List.foldl (fn ((p,q,sp,sq,tr), acc) =>
                  updateBest (tryModel (p, q, sp, sq, tr), acc)) NONE starts
              fun hillClimb (curBestOpt : arima_fit option) : arima_fit option =
                case curBestOpt of
                  NONE => NONE
                | SOME cur =>
                    let
                      val p = #p (#order cur)
                      val q = #q (#order cur)
                      val sp = #P (#seasonal cur)
                      val sq = #Q (#seasonal cur)
                      val tr = #hasTrend cur
                      val neighbors = [
                        (p + 1, q, sp, sq, tr), (p - 1, q, sp, sq, tr),
                        (p, q + 1, sp, sq, tr), (p, q - 1, sp, sq, tr),
                        (p + 1, q + 1, sp, sq, tr), (p - 1, q - 1, sp, sq, tr),
                        (p + 1, q - 1, sp, sq, tr), (p - 1, q + 1, sp, sq, tr),
                        (p, q, sp + 1, sq, tr), (p, q, sp - 1, sq, tr),
                        (p, q, sp, sq + 1, tr), (p, q, sp, sq - 1, tr),
                        (p, q, sp + 1, sq + 1, tr), (p, q, sp - 1, sq - 1, tr),
                        (p, q, sp, sq, not tr)
                      ]
                      val nextBest =
                        List.foldl (fn ((np,nq,nsp,nsq,ntr), acc) =>
                          updateBest (tryModel (np, nq, nsp, nsq, ntr), acc))
                          (SOME cur) neighbors
                    in
                      case nextBest of
                        SOME nb =>
                          if scoreFit nb < scoreFit cur - 1.0e~9 then hillClimb (SOME nb)
                          else SOME cur
                      | NONE => SOME cur
                    end
            in
              hillClimb initBest
            end
          else
            let
              fun loopP (p, acc) =
                if p > maxP then acc
                else
                  let
                    fun loopQ (q, acc1) =
                      if q > maxQ then acc1
                      else
                        let
                          fun loopSP (sp, acc2) =
                            if sp > effMaxSP then acc2
                            else
                              let
                                fun loopSQ (sq, acc3) =
                                  if sq > effMaxSQ then acc3
                                  else
                                    let
                                      val a1 = updateBest (tryModel (p, q, sp, sq, false), acc3)
                                      val a2 = if allowTrend then updateBest (tryModel (p, q, sp, sq, true), a1) else a1
                                    in loopSQ (sq + 1, a2) end
                              in loopSP (sp + 1, loopSQ (0, acc2)) end
                        in loopQ (q + 1, loopSP (0, acc1)) end
                  in loopP (p + 1, loopQ (0, acc)) end
            in
              loopP (0, NONE)
            end
      in
        case bestFit of
          NONE => StatsError.fail (StatsError.ConvergenceFailure, "autoArima: no valid ARIMA model converged")
        | SOME _ =>
            let
              (* Re-fit top 3 CSS candidates with exact Kalman MLE and pick best exact IC *)
              fun insertTop (f, []) = [f]
                | insertTop (f, x :: xs) =
                    if scoreFit f < scoreFit x then f :: x :: xs
                    else x :: insertTop (f, xs)
              val sorted = List.foldl (fn ((_, f), acc) => insertTop (f, acc)) [] (!visited)
              fun takeN (0, _) = []
                | takeN (_, []) = []
                | takeN (k, x :: xs) = x :: takeN (k - 1, xs)
              val top3 = takeN (3, sorted)
              val exactBest =
                List.foldl (fn (cand, acc) =>
                  let
                    val efOpt =
                      SOME (fitSarimaxCore false {
                        order = #order cand,
                        seasonal = #seasonal cand,
                        exog = exog,
                        trend = #hasTrend cand,
                        enforceStationarity = true,
                        enforceInvertibility = true
                      } y)
                      handle StatsError.Error _ => NONE
                  in
                    updateBest (efOpt, acc)
                  end) NONE top3
            in
              case exactBest of
                SOME f => f
              | NONE => StatsError.fail (StatsError.ConvergenceFailure, "autoArima: exact Kalman MLE refit failed")
            end
      end)

  fun forecastArima {horizon, alpha, exogFuture} (fit : arima_fit) =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () =
          if horizon < 1 orelse horizon > #maxSamples lim then
            StatsError.fail (StatsError.InvalidConfig, "forecastArima: invalid horizon")
          else ()
        val nExog = #nExog fit
        val exFutOpt =
          if nExog = 0 then NONE
          else
            case exogFuture of
              NONE => StatsError.fail (StatsError.InvalidInput, "forecastArima: exogFuture required for SARIMAX model")
            | SOME ef =>
                let val (r, c, v) = checkSeries2D ("forecastArima.exogFuture", horizon, nExog, ef)
                in
                  if r < horizon orelse c <> nExog then
                    StatsError.fail (StatsError.ShapeMismatch, "forecastArima: exogFuture shape mismatch")
                  else SOME v
                end

        val {d, ...} = #order fit
        val {D = sd, s, ...} = #seasonal fit
        val sEff = if #P (#seasonal fit) + sd + #Q (#seasonal fit) = 0 then 0 else s
        val arFull = expandArPoly (#ar fit, #sar fit, sEff)
        val maFull = expandMaPoly (#ma fit, #sma fit, sEff)
        val pStar = RealVector.length arFull
        val qStar = RealVector.length maFull
        val trVal = Option.getOpt (#trendVal fit, 0.0)
        val exBeta = Option.getOpt (#exogParams fit, RealVector.tabulate (0, fn _ => 0.0))

        (* Remove exog effect from yOrig to get pure ARIMA component eta_t = y_t - X_t beta *)
        val n = #n fit
        val etaOrig =
          case (#exogOrig fit, #exogParams fit) of
            (SOME exAll, SOME eb) =>
              RealVector.tabulate (n, fn t =>
                let
                  fun dotEx (c, acc) =
                    if c >= nExog then acc
                    else dotEx (c + 1, acc + RealVector.sub (exAll, t * nExog + c) * RealVector.sub (eb, c))
                in RealVector.sub (#yOrig fit, t) - dotEx (0, 0.0) end)
          | _ => #yOrig fit

        (* Exact Kalman state-space MMSE forecast of stationary differenced w_{nEff + h} *)
        val rDim = #rDim fit
        val wFc =
          if rDim > 0 then
            let
              val aCur = RealArray.tabulate (rDim, fn i => RealVector.sub (#forecastState fit, i))
              val out = RealArray.array (horizon, 0.0)
              fun stepA h =
                if h >= horizon then ()
                else
                  let
                    val a0 = RealArray.sub (aCur, 0)
                    val () = RealArray.update (out, h, trVal + a0)
                    fun upd i =
                      if i >= rDim then ()
                      else
                        let
                          val arTerm = if i < pStar then RealVector.sub (arFull, i) * a0 else 0.0
                          val shiftTerm = if i + 1 < rDim then RealArray.sub (aCur, i + 1) else 0.0
                        in
                          RealArray.update (aCur, i, arTerm + shiftTerm);
                          upd (i + 1)
                        end
                  in
                    upd 0;
                    stepA (h + 1)
                  end
              val () = stepA 0
            in
              RealArray.vector out
            end
          else
            RealVector.tabulate (horizon, fn _ => trVal)

        (* Invert differencing (1 - B)^d (1 - B^s)^D *)
        fun unDiffOnce (origHist : RealVector.vector, diffFc : RealVector.vector, lag : int) : RealVector.vector =
          let
            val nO = RealVector.length origHist
            val arr = RealArray.array (nO + horizon, 0.0)
            fun cp i = if i >= nO then () else (RealArray.update (arr, i, RealVector.sub (origHist, i)); cp (i + 1))
            val () = cp 0
            fun recFc h =
              if h >= horizon then ()
              else (
                RealArray.update (arr, nO + h, RealArray.sub (arr, nO + h - lag) + RealVector.sub (diffFc, h));
                recFc (h + 1)
              )
            val () = recFc 0
          in
            RealVector.tabulate (horizon, fn h => RealArray.sub (arr, nO + h))
          end

        fun buildUndoChain () =
          let
            (* Forward differencing chain to invert in reverse order *)
            fun stepD (cur, 0, acc) = (cur, acc)
              | stepD (cur, k, acc) = stepD (differenceOnce (cur, 1), k - 1, (cur, 1) :: acc)
            fun stepSD (cur, 0, acc) = (cur, acc)
              | stepSD (cur, k, acc) = stepSD (differenceOnce (cur, sEff), k - 1, (cur, sEff) :: acc)
            val (afterD, acc1) = stepD (etaOrig, d, [])
            val (_, acc2) = stepSD (afterD, sd, acc1)
          in
            acc2
          end
        val undoChain = buildUndoChain ()
        val etaFc = List.foldl (fn ((hist, lag), fc) => unDiffOnce (hist, fc, lag)) wFc undoChain

        (* Add back future exogenous regression contribution *)
        val meanFc =
          case exFutOpt of
            NONE => etaFc
          | SOME ef =>
              RealVector.tabulate (horizon, fn h =>
                let
                  fun dotEx (c, acc) =
                    if c >= nExog then acc
                    else dotEx (c + 1, acc + RealVector.sub (ef, h * nExog + c) * RealVector.sub (exBeta, c))
                in RealVector.sub (etaFc, h) + dotEx (0, 0.0) end)

        (* Combined AR polynomial Phi_tot(B) = (1 - B)^d (1 - B^s)^D * phi*(B)
           for exact MA(infinity) psi_j forecast-error variance *)
        fun mulPoly (a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
          let
            val na = RealVector.length a
            val nb = RealVector.length b
            val res = RealArray.array (na + nb - 1, 0.0)
            fun l1 i =
              if i >= na then ()
              else
                let
                  val ai = RealVector.sub (a, i)
                  fun l2 j =
                    if j >= nb then ()
                    else (
                      RealArray.update (res, i + j, RealArray.sub (res, i + j) + ai * RealVector.sub (b, j));
                      l2 (j + 1)
                    )
                in l2 0; l1 (i + 1) end
            val () = l1 0
          in
            RealArray.vector res
          end
        val diffPoly1 = RealVector.fromList [1.0, ~1.0]
        val diffPolyS =
          if sEff >= 2 then
            RealVector.tabulate (sEff + 1, fn i => if i = 0 then 1.0 else if i = sEff then ~1.0 else 0.0)
          else RealVector.fromList [1.0]
        val arPoly0 = RealVector.tabulate (pStar + 1, fn i => if i = 0 then 1.0 else ~(RealVector.sub (arFull, i - 1)))
        fun applyPolyPower (pCur, _, 0) = pCur
          | applyPolyPower (pCur, fac, k) = applyPolyPower (mulPoly (pCur, fac), fac, k - 1)
        val totArPoly = applyPolyPower (applyPolyPower (arPoly0, diffPoly1, d), diffPolyS, sd)
        val totDeg = RealVector.length totArPoly - 1
        (* Compute psi_0 .. psi_{horizon-1} via (1 + theta_1 B + ...) / totArPoly(B) *)
        val psi = RealArray.array (horizon, 0.0)
        fun compPsi j =
          if j >= horizon then ()
          else
            let
              val thJ = if j = 0 then 1.0 else if j <= qStar then RealVector.sub (maFull, j - 1) else 0.0
              fun sumPhi (i, acc) =
                if i > totDeg orelse i > j then acc
                else sumPhi (i + 1, acc - RealVector.sub (totArPoly, i) * RealArray.sub (psi, j - i))
            in
              RealArray.update (psi, j, thJ + sumPhi (1, 0.0));
              compPsi (j + 1)
            end
        val () = compPsi 0
        val sig2 = #sigma2 fit
        val seArr = RealArray.array (horizon, 0.0)
        val () =
          if rDim > 0 then
            let
              (* Exact finite-sample forecast-error variance from Kalman state covariance P_0:
                 Var(u_h) = sigma2 * (w_h^T P_0 w_h + sum_{k=0}^{h-1} psi_k^2),
                 where w_h = (1 - B)^{-d} (1 - B^s)^{-D} [(T^T)^h e_0] *)
              val p0Vec = #forecastCov fit
              val wArr = RealArray.array (horizon * rDim, 0.0)
              val () = RealArray.update (wArr, 0, 1.0)
              fun fillZPow h =
                if h >= horizon then ()
                else
                  let
                    val prevOff = (h - 1) * rDim
                    val curOff = h * rDim
                    fun dotAr (i, acc) =
                      if i >= pStar then acc
                      else dotAr (i + 1, acc + RealVector.sub (arFull, i) * RealArray.sub (wArr, prevOff + i))
                    val () = RealArray.update (wArr, curOff, dotAr (0, 0.0))
                    fun shift j =
                      if j >= rDim then ()
                      else (RealArray.update (wArr, curOff + j, RealArray.sub (wArr, prevOff + j - 1)); shift (j + 1))
                  in
                    shift 1;
                    fillZPow (h + 1)
                  end
              val () = fillZPow 1
              fun undiffW (0, _) = ()
                | undiffW (k, lag) =
                    let
                      fun loopH h =
                        if h >= horizon then ()
                        else
                          let
                            val dstOff = h * rDim
                            val srcOff = (h - lag) * rDim
                            fun addJ j =
                              if j >= rDim then ()
                              else (
                                RealArray.update (wArr, dstOff + j,
                                  RealArray.sub (wArr, dstOff + j) + RealArray.sub (wArr, srcOff + j));
                                addJ (j + 1)
                              )
                          in
                            addJ 0;
                            loopH (h + 1)
                          end
                    in
                      loopH lag;
                      undiffW (k - 1, lag)
                    end
              val () = if sd > 0 andalso sEff >= 2 then undiffW (sd, sEff) else ()
              val () = if d > 0 then undiffW (d, 1) else ()
              fun compSeExact (h, cumPsi2) =
                if h >= horizon then ()
                else
                  let
                    val wOff = h * rDim
                    fun quadI (i, accI) =
                      if i >= rDim then accI
                      else
                        let
                          val wi = RealArray.sub (wArr, wOff + i)
                          fun quadJ (j, accJ) =
                            if j >= rDim then accJ
                            else quadJ (j + 1, accJ + RealVector.sub (p0Vec, i * rDim + j) * RealArray.sub (wArr, wOff + j))
                        in
                          quadI (i + 1, accI + wi * quadJ (0, 0.0))
                        end
                    val varUnit = Real.max (0.0, quadI (0, 0.0) + cumPsi2)
                    val ph = RealArray.sub (psi, h)
                  in
                    RealArray.update (seArr, h, Math.sqrt (sig2 * varUnit));
                    compSeExact (h + 1, cumPsi2 + ph * ph)
                  end
            in
              compSeExact (0, 0.0)
            end
          else
            let
              fun compSe (h, cumPsi2) =
                if h >= horizon then ()
                else
                  let
                    val ph = RealArray.sub (psi, h)
                    val c' = cumPsi2 + ph * ph
                  in
                    RealArray.update (seArr, h, Math.sqrt (sig2 * c'));
                    compSe (h + 1, c')
                  end
            in
              compSe (0, 0.0)
            end
        val seVec = RealArray.vector seArr
        val z = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
        val loVec = RealVector.tabulate (horizon, fn h => RealVector.sub (meanFc, h) - z * RealVector.sub (seVec, h))
        val hiVec = RealVector.tabulate (horizon, fn h => RealVector.sub (meanFc, h) + z * RealVector.sub (seVec, h))
      in
        {
          mean = T.fromRealVector ([horizon], meanFc),
          se = T.fromRealVector ([horizon], seVec),
          ciLo = T.fromRealVector ([horizon], loVec),
          ciHi = T.fromRealVector ([horizon], hiVec)
        }
      end)

  fun arimaSummary (fit : arima_fit) = {
    order = #order fit,
    seasonal = #seasonal fit,
    n = #n fit,
    nEff = #nEff fit,
    sigma2 = #sigma2 fit,
    logLik = #logLik fit,
    aic = #aic fit,
    aicc = #aicc fit,
    bic = #bic fit,
    converged = #converged fit
  }

  fun arimaCoefTable (fit : arima_fit) : Regression.coef_row vector =
    let
      val k = Vector.length (#paramNames fit)
      val zCrit = 1.959963984540054
    in
      Vector.tabulate (k, fn i =>
        let
          val est = RealVector.sub (#paramVals fit, i)
          val se = RealVector.sub (#seVec fit, i)
          val stat = if se > 0.0 then est / se else 0.0
          val pVal = if se > 0.0 then 2.0 * Dist.sf stdNormal (Real.abs stat) else 1.0
        in
          {
            name = Vector.sub (#paramNames fit, i),
            estimate = est,
            se = se,
            stat = stat,
            pValue = pVal,
            ciLo = est - zCrit * se,
            ciHi = est + zCrit * se,
            aliased = false
          }
        end)
    end

  fun arimaParams (fit : arima_fit) = {
    ar = T.fromRealVector ([RealVector.length (#ar fit)], #ar fit),
    ma = T.fromRealVector ([RealVector.length (#ma fit)], #ma fit),
    sar = T.fromRealVector ([RealVector.length (#sar fit)], #sar fit),
    sma = T.fromRealVector ([RealVector.length (#sma fit)], #sma fit),
    trend = #trendVal fit,
    exog = Option.map (fn v => T.fromRealVector ([RealVector.length v], v)) (#exogParams fit)
  }

  fun arimaResiduals (fit : arima_fit) : Tensor.f64 =
    T.fromRealVector ([RealVector.length (#residuals fit)], #residuals fit)

  fun arimaFitted (fit : arima_fit) : Tensor.f64 =
    T.fromRealVector ([RealVector.length (#fitted fit)], #fitted fit)

  (* ---- ETS (Hyndman et al. 2008) ---- *)

  fun etsEval (yVec : RealVector.vector, err : ets_error, tr : ets_trend, seas : ets_seasonal,
               period : int, alpha : real, beta : real, gamma : real, phi : real,
               l0 : real, b0 : real, s0 : RealVector.vector)
      : {logLik : real, sigma2 : real, fitted : RealVector.vector, resid : RealVector.vector,
         lEnd : real, bEnd : real, sEnd : RealVector.vector} =
    let
      val n = RealVector.length yVec
      val m = if seas = EtsSeasNone then 1 else period
      val sArr = RealArray.array (n + m, 0.0)
      fun initS j =
        if j >= m then ()
        else (RealArray.update (sArr, j, RealVector.sub (s0, j)); initS (j + 1))
      val () = initS 0
      val fitArr = RealArray.array (n, 0.0)
      val resArr = RealArray.array (n, 0.0)
      val phiEff = case tr of EtsTrendAddDamped => phi | _ => 1.0

      fun step (t, lPrev, bPrev, sse, sumLogMu) =
        if t >= n then (lPrev, bPrev, sse, sumLogMu)
        else
          let
            val stM = RealArray.sub (sArr, t) (* s_{t - m} stored at index t *)
            val lPlusB =
              case tr of
                EtsTrendNone => lPrev
              | EtsTrendAdd => lPrev + bPrev
              | EtsTrendAddDamped => lPrev + phiEff * bPrev
            val mu =
              case seas of
                EtsSeasNone => lPlusB
              | EtsSeasAdd => lPlusB + stM
              | EtsSeasMul => lPlusB * stM
            val yt = RealVector.sub (yVec, t)
            val errRaw = yt - mu
            val e =
              case err of
                EtsAdd => errRaw
              | EtsMul => if Real.abs mu > 1.0e~12 then errRaw / mu else errRaw
            val () = RealArray.update (fitArr, t, mu)
            val () = RealArray.update (resArr, t, e)
            val lNew =
              case (err, seas) of
                (EtsAdd, EtsSeasNone) => lPlusB + alpha * e
              | (EtsAdd, EtsSeasAdd) => lPlusB + alpha * e
              | (EtsAdd, EtsSeasMul) => lPlusB + alpha * e / (if Real.abs stM > 1.0e~12 then stM else 1.0e~12)
              | (EtsMul, EtsSeasAdd) => lPlusB + alpha * mu * e
              | (EtsMul, _) => lPlusB * (1.0 + alpha * e)
            val bNew =
              case tr of
                EtsTrendNone => 0.0
              | _ =>
                  let
                    val bBase = case tr of EtsTrendAdd => bPrev | EtsTrendAddDamped => phiEff * bPrev | _ => 0.0
                    val bCorr =
                      case (err, seas) of
                        (EtsAdd, EtsSeasMul) => beta * e / (if Real.abs stM > 1.0e~12 then stM else 1.0e~12)
                      | (EtsAdd, _) => beta * e
                      | (EtsMul, EtsSeasAdd) => beta * mu * e
                      | (EtsMul, _) => beta * lPlusB * e
                  in bBase + bCorr end
            val sNew =
              case (err, seas) of
                (_, EtsSeasNone) => 0.0
              | (EtsAdd, EtsSeasAdd) => stM + gamma * e
              | (EtsMul, EtsSeasAdd) => stM + gamma * mu * e
              | (EtsAdd, EtsSeasMul) => stM + gamma * e / (if Real.abs lPlusB > 1.0e~12 then lPlusB else 1.0e~12)
              | (EtsMul, EtsSeasMul) => stM * (1.0 + gamma * e)
            val () = RealArray.update (sArr, t + m, sNew)
            val lMu = case err of EtsMul => Math.ln (Real.max (1.0e~12, Real.abs mu)) | EtsAdd => 0.0
          in
            step (t + 1, lNew, bNew, sse + e * e, sumLogMu + lMu)
          end

      val (lEnd, bEnd, sse, sumLogMu) = step (0, l0, b0, 0.0, 0.0)
      val nf = Real.fromInt n
      val sig2 = Real.max (1.0e~18, sse / nf)
      val ll = ~0.5 * nf * (lnTwoPi + Math.ln sig2 + 1.0) - sumLogMu
      val sEnd = RealVector.tabulate (m, fn j => RealArray.sub (sArr, n + j))
    in
      {
        logLik = ll,
        sigma2 = sig2,
        fitted = RealArray.vector fitArr,
        resid = RealArray.vector resArr,
        lEnd = lEnd,
        bEnd = bEnd,
        sEnd = sEnd
      }
    end

  fun fitSingleEts (yVec : RealVector.vector, err : ets_error, tr : ets_trend,
                    seas : ets_seasonal, period : int, maxIters : int) : ets_fit =
    let
      val n = RealVector.length yVec
      val m = if seas = EtsSeasNone then 1 else period
      val hasTrend = (tr <> EtsTrendNone)
      val hasDamp = (tr = EtsTrendAddDamped)
      val hasSeas = (seas <> EtsSeasNone)
      val () =
        if hasSeas andalso n < period + 2 then
          StatsError.fail (StatsError.InsufficientData, "fitEts: series too short for seasonal period")
        else ()

      (* Heuristic initial states matching Hyndman et al. *)
      val l0Init =
        if hasSeas then
          let
            fun s0Sum (i, acc) = if i >= period then acc else s0Sum (i + 1, acc + RealVector.sub (yVec, i))
          in s0Sum (0, 0.0) / Real.fromInt period end
        else RealVector.sub (yVec, 0)
      val b0Init =
        if not hasTrend then 0.0
        else if hasSeas andalso n >= 2 * period then
          let
            fun avg (off, i, acc) =
              if i >= period then acc / Real.fromInt period
              else avg (off, i + 1, acc + RealVector.sub (yVec, off + i))
          in (avg (period, 0, 0.0) - avg (0, 0, 0.0)) / Real.fromInt period end
        else
          (RealVector.sub (yVec, Int.min (n - 1, 9)) - RealVector.sub (yVec, 0)) /
          Real.fromInt (Int.max (1, Int.min (n - 1, 9)))
      val s0Init =
        if not hasSeas then RealVector.fromList [0.0]
        else
          RealVector.tabulate (m, fn j =>
            let val v = RealVector.sub (yVec, j)
            in
              case seas of
                EtsSeasAdd => v - l0Init
              | EtsSeasMul => if Real.abs l0Init > 1.0e~12 then v / l0Init else 1.0
              | EtsSeasNone => 0.0
            end)

      (* Parameter packing: [alpha, (beta), (gamma), (phi), l0, (b0), (s0[0..m-2])]
         with last seasonal index constrained by sum=0 (Add) or sum=m (Mul) *)
      val nSmooth = 1 + (if hasTrend then 1 else 0) + (if hasSeas then 1 else 0) + (if hasDamp then 1 else 0)
      val nS0Free = if hasSeas then m - 1 else 0
      val nState = 1 + (if hasTrend then 1 else 0) + nS0Free
      val nTotal = nSmooth + nState

      fun unpack (pv : RealVector.vector) =
        let
          val idx = ref 0
          fun next () = let val v = RealVector.sub (pv, !idx) in idx := !idx + 1; v end
          val aRaw = next ()
          val alpha = Real.max (1.0e~4, Real.min (0.999, aRaw))
          val beta = if hasTrend then Real.max (1.0e~4, Real.min (alpha - 1.0e~5, next ())) else 0.0
          val gamma = if hasSeas then Real.max (1.0e~4, Real.min (1.0 - alpha - 1.0e~5, next ())) else 0.0
          val phi = if hasDamp then Real.max (0.8, Real.min (0.98, next ())) else 1.0
          val l0 = next ()
          val b0 = if hasTrend then next () else 0.0
          val s0 =
            if not hasSeas then RealVector.fromList [0.0]
            else
              let
                val arr = RealArray.array (m, 0.0)
                fun fill (j, sumRest) =
                  if j >= m - 1 then sumRest
                  else
                    let val v = next ()
                    in RealArray.update (arr, j, v); fill (j + 1, sumRest + v) end
                val sSum = fill (0, 0.0)
                val lastS =
                  case seas of
                    EtsSeasAdd => ~sSum
                  | EtsSeasMul => Real.max (1.0e~3, Real.fromInt m - sSum)
                  | EtsSeasNone => 0.0
                val () = RealArray.update (arr, m - 1, lastS)
              in RealArray.vector arr end
        in
          (alpha, beta, gamma, phi, l0, b0, s0)
        end

      val initList =
        [0.2] @
        (if hasTrend then [0.05] else []) @
        (if hasSeas then [0.05] else []) @
        (if hasDamp then [0.95] else []) @
        [l0Init] @
        (if hasTrend then [b0Init] else []) @
        (if hasSeas then List.tabulate (nS0Free, fn j => RealVector.sub (s0Init, j)) else [])
      val loList =
        [1.0e~4] @
        (if hasTrend then [1.0e~4] else []) @
        (if hasSeas then [1.0e~4] else []) @
        (if hasDamp then [0.8] else []) @
        [Real.negInf] @
        (if hasTrend then [Real.negInf] else []) @
        (if hasSeas then List.tabulate (nS0Free, fn _ => if seas = EtsSeasMul then 1.0e~3 else Real.negInf) else [])
      val hiList =
        [0.99] @
        (if hasTrend then [0.98] else []) @
        (if hasSeas then [0.98] else []) @
        (if hasDamp then [0.98] else []) @
        [Real.posInf] @
        (if hasTrend then [Real.posInf] else []) @
        (if hasSeas then List.tabulate (nS0Free, fn _ => Real.posInf) else [])

      fun objTen v =
        let
          val (a, b, g, ph, l0, b0, s0) = unpack (T.toRealVector v)
          val res = etsEval (yVec, err, tr, seas, period, a, b, g, ph, l0, b0, s0)
        in ~(#logLik res) end
        handle _ => 1.0e50

      fun gradTen v =
        let
          val x = T.toRealVector v
          val arr = RealArray.array (nTotal, 0.0)
          fun loop i =
            if i >= nTotal then ()
            else
              let
                val xi = RealVector.sub (x, i)
                val h = 1.0e~5 * Real.max (1.0, Real.abs xi)
                val xp = RealVector.tabulate (nTotal, fn j => if j = i then xi + h else RealVector.sub (x, j))
                val xm = RealVector.tabulate (nTotal, fn j => if j = i then xi - h else RealVector.sub (x, j))
                val fp = objTen (T.fromRealVector ([nTotal], xp))
                val fm = objTen (T.fromRealVector ([nTotal], xm))
              in
                RealArray.update (arr, i, (fp - fm) / (2.0 * h));
                loop (i + 1)
              end
          val () = loop 0
        in
          T.fromRealVector ([nTotal], RealArray.vector arr)
        end

      val optRes =
        TensorOptimize.lbfgsB {
          objective = objTen,
          grad = gradTen,
          initial = T.fromRealVector ([nTotal], RealVector.fromList initList),
          lower = Vector.fromList (List.map (fn x => if Real.== (x, Real.negInf) then NONE else SOME x) loList),
          upper = Vector.fromList (List.map (fn x => if Real.== (x, Real.posInf) then NONE else SOME x) hiList),
          historySize = 8,
          gradTol = 1.0e~4,
          stepTol = 1.0e~7,
          maxIter = maxIters
        }
      val (alpha, beta, gamma, phi, l0, b0, s0) = unpack (T.toRealVector (#params optRes))
      val finalEval = etsEval (yVec, err, tr, seas, period, alpha, beta, gamma, phi, l0, b0, s0)
      val ll = #logLik finalEval
      val nf = Real.fromInt n
      val kTot = Real.fromInt (nTotal + 1)
      val aic = ~2.0 * ll + 2.0 * kTot
      val aicc =
        if nf - kTot - 1.0 > 0.0 then aic + 2.0 * kTot * (kTot + 1.0) / (nf - kTot - 1.0)
        else Real.posInf
      val bic = ~2.0 * ll + kTot * Math.ln nf
    in
      {
        error = err,
        trend = tr,
        seasonal = seas,
        period = m,
        alpha = alpha,
        beta = if hasTrend then SOME beta else NONE,
        gamma = if hasSeas then SOME gamma else NONE,
        phi = if hasDamp then SOME phi else NONE,
        sigma2 = #sigma2 finalEval,
        logLik = ll,
        aic = aic,
        aicc = aicc,
        bic = bic,
        converged = #converged optRes,
        y = yVec,
        fitted = #fitted finalEval,
        residuals = #resid finalEval,
        finalLevel = #lEnd finalEval,
        finalSlope = #bEnd finalEval,
        finalSeasonal = #sEnd finalEval
      }
    end

  fun fitEts {error, trend, seasonal, period, damped} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("fitEts", 3, y)
        val () =
          if period < 1 orelse period > #maxOrder lim then
            StatsError.fail (StatsError.InvalidConfig, "fitEts: invalid period")
          else ()
        val minY = RealVector.foldl Real.min Real.posInf yVec
        val allPos = minY > 0.0
        val errCands = case error of SOME e => [e] | NONE => if allPos then [EtsAdd, EtsMul] else [EtsAdd]
        val trCands =
          case (trend, damped) of
            (SOME t, SOME true) => (case t of EtsTrendAdd => [EtsTrendAddDamped] | _ => [t])
          | (SOME t, _) => [t]
          | (NONE, SOME true) => [EtsTrendNone, EtsTrendAddDamped]
          | (NONE, SOME false) => [EtsTrendNone, EtsTrendAdd]
          | (NONE, NONE) => [EtsTrendNone, EtsTrendAdd, EtsTrendAddDamped]
        val seasCands =
          case seasonal of
            SOME s => [s]
          | NONE =>
              if period < 2 orelse n < period + 3 then [EtsSeasNone]
              else if allPos then [EtsSeasNone, EtsSeasAdd, EtsSeasMul]
              else [EtsSeasNone, EtsSeasAdd]
        val () =
          if (error = SOME EtsMul orelse seasonal = SOME EtsSeasMul) andalso not allPos then
            StatsError.fail (StatsError.InvalidInput, "fitEts: multiplicative components require strictly positive data")
          else ()
        val candidates =
          List.concat (List.map (fn e =>
            List.concat (List.map (fn t =>
              List.mapPartial (fn s =>
                (* Skip unstable additive-error + multiplicative-seasonal combinations *)
                if e = EtsAdd andalso s = EtsSeasMul andalso (error = NONE orelse seasonal = NONE) then NONE
                else SOME (e, t, s)) seasCands) trCands)) errCands)
        val maxItersCand = if List.length candidates > 1 then 25 else 150
        val best =
          List.foldl (fn ((e, t, s), acc) =>
            let
              val f = fitSingleEts (yVec, e, t, s, period, maxItersCand)
            in
              case acc of
                NONE => SOME f
              | SOME b => if #aicc f < #aicc b then SOME f else SOME b
            end
            handle StatsError.Error _ => acc) NONE candidates
      in
        case best of
          SOME f =>
            if List.length candidates > 1 then
              fitSingleEts (yVec, #error f, #trend f, #seasonal f, period, 150)
            else f
        | NONE => StatsError.fail (StatsError.ConvergenceFailure, "fitEts: no candidate ETS model succeeded")
      end)

  fun forecastEts {horizon, alpha = ciAlpha} (fit : ets_fit) =
    translateBoundary (fn () =>
      let
        val () = checkAlpha ciAlpha
        val () =
          if horizon < 1 orelse horizon > #maxSamples lim then
            StatsError.fail (StatsError.InvalidConfig, "forecastEts: invalid horizon")
          else ()
        val m = #period fit
        val sVec = #finalSeasonal fit
        val l = #finalLevel fit
        val b = #finalSlope fit
        val a = #alpha fit
        val bt = Option.getOpt (#beta fit, 0.0)
        val gm = Option.getOpt (#gamma fit, 0.0)
        val ph = Option.getOpt (#phi fit, 1.0)
        val sig2 = #sigma2 fit
        val zCrit = Dist.quantile stdNormal (1.0 - 0.5 * ciAlpha)

        (* Point forecasts & simulation/analytic variance *)
        val meanArr = RealArray.array (horizon, 0.0)
        fun phiSum (h, acc, pPow) =
          if h <= 0 then acc
          else phiSum (h - 1, acc + pPow, pPow * ph)
        fun fillMean h =
          if h > horizon then ()
          else
            let
              val slopeTerm =
                case #trend fit of
                  EtsTrendNone => 0.0
                | EtsTrendAdd => Real.fromInt h * b
                | EtsTrendAddDamped => phiSum (h, 0.0, ph) * b
              val seasIdx = (h - 1) mod m
              val sv = RealVector.sub (sVec, seasIdx)
              val mu =
                case #seasonal fit of
                  EtsSeasNone => l + slopeTerm
                | EtsSeasAdd => l + slopeTerm + sv
                | EtsSeasMul => (l + slopeTerm) * sv
            in
              RealArray.update (meanArr, h - 1, mu);
              fillMean (h + 1)
            end
        val () = fillMean 1
        val meanVec = RealArray.vector meanArr

        val seVec =
          if #error fit = EtsAdd andalso #seasonal fit <> EtsSeasMul then
            (* Exact closed-form additive state-space variance *)
            let
              val arr = RealArray.array (horizon, 0.0)
              fun fillSe (h, cumC) =
                if h >= horizon then ()
                else
                  let
                    val h1 = h + 1
                    val phiH =
                      case #trend fit of
                        EtsTrendNone => 0.0
                      | EtsTrendAdd => Real.fromInt h1
                      | EtsTrendAddDamped => phiSum (h1, 0.0, ph)
                    val seasHit =
                      if #seasonal fit = EtsSeasAdd andalso h1 mod m = 0 then gm else 0.0
                    val cj = a + bt * phiH + seasHit
                  in
                    RealArray.update (arr, h, Math.sqrt (sig2 * (if h = 0 then 1.0 else 1.0 + cumC)));
                    fillSe (h + 1, (if h = 0 then 0.0 else cumC) + cj * cj)
                  end
              val () = fillSe (0, 0.0)
            in
              RealArray.vector arr
            end
          else
            (* Deterministic Monte Carlo simulation for multiplicative ETS variance & intervals *)
            let
              val nSims = 250
              val sigV = Math.sqrt sig2
              val sumSq = RealArray.array (horizon, 0.0)
              val sumM = RealArray.array (horizon, 0.0)
              val drawNorm = StatsInternal.randn
              fun simOne (simIdx, g) =
                if simIdx >= nSims then ()
                else
                  let
                    val sArr = RealArray.tabulate (m + horizon, fn j =>
                      if j < m then RealVector.sub (sVec, j) else 0.0)
                    fun step (h, lC, bC, curG) =
                      if h >= horizon then curG
                      else
                        let
                          val (z, g') = drawNorm curG
                          val e = sigV * z
                          val stM = RealArray.sub (sArr, h)
                          val lPlusB =
                            case #trend fit of
                              EtsTrendNone => lC
                            | EtsTrendAdd => lC + bC
                            | EtsTrendAddDamped => lC + ph * bC
                          val mu =
                            case #seasonal fit of
                              EtsSeasNone => lPlusB
                            | EtsSeasAdd => lPlusB + stM
                            | EtsSeasMul => lPlusB * stM
                          val ySim =
                            case #error fit of
                              EtsAdd => mu + e
                            | EtsMul => mu * (1.0 + e)
                          val lN =
                            case (#error fit, #seasonal fit) of
                              (EtsAdd, EtsSeasMul) => lPlusB + a * e / (if Real.abs stM > 1.0e~12 then stM else 1.0e~12)
                            | (EtsAdd, _) => lPlusB + a * e
                            | (EtsMul, EtsSeasAdd) => lPlusB + a * mu * e
                            | (EtsMul, _) => lPlusB * (1.0 + a * e)
                          val bN =
                            case #trend fit of
                              EtsTrendNone => 0.0
                            | _ =>
                                let
                                  val bBase = case #trend fit of EtsTrendAdd => bC | _ => ph * bC
                                  val bCorr =
                                    case (#error fit, #seasonal fit) of
                                      (EtsAdd, EtsSeasMul) => bt * e / (if Real.abs stM > 1.0e~12 then stM else 1.0e~12)
                                    | (EtsAdd, _) => bt * e
                                    | (EtsMul, EtsSeasAdd) => bt * mu * e
                                    | (EtsMul, _) => bt * lPlusB * e
                                in bBase + bCorr end
                          val sN =
                            case (#error fit, #seasonal fit) of
                              (_, EtsSeasNone) => 0.0
                            | (EtsAdd, EtsSeasAdd) => stM + gm * e
                            | (EtsMul, EtsSeasAdd) => stM + gm * mu * e
                            | (EtsAdd, EtsSeasMul) => stM + gm * e / (if Real.abs lPlusB > 1.0e~12 then lPlusB else 1.0e~12)
                            | (EtsMul, EtsSeasMul) => stM * (1.0 + gm * e)
                        in
                          RealArray.update (sArr, h + m, sN);
                          RealArray.update (sumM, h, RealArray.sub (sumM, h) + ySim);
                          RealArray.update (sumSq, h, RealArray.sub (sumSq, h) + ySim * ySim);
                          step (h + 1, lN, bN, g')
                        end
                    val gNext = step (0, l, b, g)
                  in
                    simOne (simIdx + 1, gNext)
                  end
              val () = simOne (0, Random.fromSeed 0w20261223)
              val nf = Real.fromInt nSims
            in
              RealVector.tabulate (horizon, fn h =>
                let
                  val mH = RealArray.sub (sumM, h) / nf
                  val vH = Real.max (0.0, RealArray.sub (sumSq, h) / nf - mH * mH)
                in Math.sqrt vH end)
            end
        val loVec = RealVector.tabulate (horizon, fn h => RealVector.sub (meanVec, h) - zCrit * RealVector.sub (seVec, h))
        val hiVec = RealVector.tabulate (horizon, fn h => RealVector.sub (meanVec, h) + zCrit * RealVector.sub (seVec, h))
      in
        {
          mean = T.fromRealVector ([horizon], meanVec),
          se = T.fromRealVector ([horizon], seVec),
          ciLo = T.fromRealVector ([horizon], loVec),
          ciHi = T.fromRealVector ([horizon], hiVec)
        }
      end)

  fun etsSummary (fit : ets_fit) = {
    error = #error fit,
    trend = #trend fit,
    seasonal = #seasonal fit,
    period = #period fit,
    alpha = #alpha fit,
    beta = #beta fit,
    gamma = #gamma fit,
    phi = #phi fit,
    sigma2 = #sigma2 fit,
    logLik = #logLik fit,
    aic = #aic fit,
    aicc = #aicc fit,
    bic = #bic fit,
    converged = #converged fit
  }

  fun etsFitted (fit : ets_fit) : Tensor.f64 =
    T.fromRealVector ([RealVector.length (#fitted fit)], #fitted fit)

  fun etsResiduals (fit : ets_fit) : Tensor.f64 =
    T.fromRealVector ([RealVector.length (#residuals fit)], #residuals fit)

  (* ---- Section 3: Multivariate (VAR, SVAR, IRF, FEVD, Johansen, VECM) ---- *)

  fun fitVarAtLag (yVec : RealVector.vector, n : int, k : int, p : int, trend : trend_spec,
                   exogOpt : (int * RealVector.vector) option, commonStart : int option) : var_fit =
    let
      val startT = Option.getOpt (commonStart, p)
      val nObs = n - startT
      val nDet =
        case trend of
          TrendNone => 0
        | TrendConst => 1
        | TrendConstTrend => 2
      val (nExog, exVec) =
        case exogOpt of
          NONE => (0, RealVector.tabulate (0, fn _ => 0.0))
        | SOME (ne, ev) => (ne, ev)
      val nReg = nDet + p * k + nExog
      val () =
        if nObs <= nReg + 1 then
          StatsError.fail (StatsError.InsufficientData, "fitVar: insufficient observations for lag order")
        else ()
      val xArr = RealArray.array (nObs * nReg, 0.0)
      val yArr = RealArray.array (nObs * k, 0.0)
      fun fill r =
        if r >= nObs then ()
        else
          let
            val t = startT + r
            val yOff = r * k
            val srcYOff = t * k
            val () =
              let fun cpY j = if j >= k then () else (RealArray.update (yArr, yOff + j, RealVector.sub (yVec, srcYOff + j)); cpY (j + 1))
              in cpY 0 end
            val xOff = r * nReg
            val () =
              case trend of
                TrendNone => ()
              | TrendConst => RealArray.update (xArr, xOff, 1.0)
              | TrendConstTrend => (
                  RealArray.update (xArr, xOff, 1.0);
                  RealArray.update (xArr, xOff + 1, Real.fromInt (t + 1))
                )
            fun fillLag l =
              if l >= p then ()
              else
                let
                  val lagSrc = (t - l - 1) * k
                  val lagDst = xOff + nDet + l * k
                  fun cpC j =
                    if j >= k then ()
                    else (
                      RealArray.update (xArr, lagDst + j, RealVector.sub (yVec, lagSrc + j));
                      cpC (j + 1)
                    )
                in cpC 0; fillLag (l + 1) end
            val () = fillLag 0
            fun fillEx c =
              if c >= nExog then ()
              else (
                RealArray.update (xArr, xOff + nDet + p * k + c, RealVector.sub (exVec, t * nExog + c));
                fillEx (c + 1)
              )
          in fillEx 0; fill (r + 1) end
      val () = fill 0
      val xTen = T.fromRealVector ([nObs, nReg], RealArray.vector xArr)
      val yTen = T.fromRealVector ([nObs, k], RealArray.vector yArr)
      val {solution, ...} = L.lstsq {rcond = SOME 1.0e~12} (xTen, yTen) (* [nReg, k] *)
      val resTen = T.sub (yTen, B.matmul (xTen, solution))
      val resVec = T.toRealVector resTen
      val utu = B.matmul (T.transpose resTen, resTen)
      val nf = Real.fromInt nObs
      val dfDen = Real.fromInt (Int.max (1, nObs - nReg))
      val covMl = T.mul (T.scalar D.f64 (1.0 / nf), utu)
      val covDf = T.mul (T.scalar D.f64 (1.0 / dfDen), utu)
      val {logabsdet = logDetMlTen, ...} = L.slogdet covMl
      val logDetMl = T.item logDetMlTen
      val ll = ~0.5 * nf * (Real.fromInt k * lnTwoPi + logDetMl + Real.fromInt k)
      val kf = Real.fromInt k
      val nFree = Real.fromInt (k * nReg)
      val aic = ~2.0 * ll / nf + 2.0 * nFree / nf
      val bic = ~2.0 * ll / nf + Math.ln nf * nFree / nf
      val hqic = ~2.0 * ll / nf + 2.0 * Math.ln (Math.ln nf) * nFree / nf
      val fpe =
        let val fac = (nf + Real.fromInt nReg) / dfDen
        in Math.exp (logDetMl + kf * Math.ln (Real.max (1.0e~15, fac))) end

      (* Unpack coefficients into A_1 .. A_p [p, k, k] where A_l[i, j] is coeff of y_{j, t-l} in eq i *)
      val solVec = T.toRealVector solution (* [nReg, k]: row r, col eq *)
      val coefsVec = RealVector.tabulate (p * k * k, fn idx =>
        let
          val l = idx div (k * k)
          val rem = idx mod (k * k)
          val eq = rem div k
          val j = rem mod k
          val row = nDet + l * k + j
        in RealVector.sub (solVec, row * k + eq) end)
      val intOpt =
        if trend = TrendNone then NONE
        else SOME (RealVector.tabulate (k, fn eq => RealVector.sub (solVec, eq)))
      val trSlopeOpt =
        if trend = TrendConstTrend then
          SOME (RealVector.tabulate (k, fn eq => RealVector.sub (solVec, k + eq)))
        else NONE
      val exCoefsOpt =
        if nExog = 0 then NONE
        else SOME (RealVector.tabulate (k * nExog, fn idx =>
          let val eq = idx div nExog val c = idx mod nExog
          in RealVector.sub (solVec, (nDet + p * k + c) * k + eq) end))

      (* Companion matrix stability check *)
      val isStable =
        if p = 0 then true
        else
          let
            val kp = k * p
            val comp = RealArray.array (kp * kp, 0.0)
            fun fillTop (l, i, j) =
              if l >= p then ()
              else if i >= k then fillTop (l + 1, 0, 0)
              else if j >= k then fillTop (l, i + 1, 0)
              else (
                RealArray.update (comp, i * kp + l * k + j, RealVector.sub (coefsVec, l * k * k + i * k + j));
                fillTop (l, i, j + 1)
              )
            val () = fillTop (0, 0, 0)
            fun fillSub i =
              if i >= kp - k then ()
              else (RealArray.update (comp, (k + i) * kp + i, 1.0); fillSub (i + 1))
            val () = fillSub 0
            val eigs = L.eigvals (T.fromRealVector ([kp, kp], RealArray.vector comp))
            val mods = T.absC128 eigs
            val maxMod = T.item (T.max {axes = NONE, keepdims = false} mods)
          in
            maxMod < 1.0 - 1.0e~10
          end
    in
      {
        lags = p,
        k = k,
        nObs = nObs,
        nTotal = n,
        trend = trend,
        nExog = nExog,
        y = yVec,
        exog = Option.map #2 exogOpt,
        coefs = coefsVec,
        intercept = intOpt,
        trendSlope = trSlopeOpt,
        exogCoefs = exCoefsOpt,
        cov = symmetrizeMat (T.toRealVector covDf, k),
        covMl = symmetrizeMat (T.toRealVector covMl, k),
        residuals = resVec,
        logLik = ll,
        aic = aic,
        bic = bic,
        hqic = hqic,
        fpe = fpe,
        isStable = isStable
      }
    end

  fun fitVar {lags, maxLag, ic, trend, exog} y =
    translateBoundary (fn () =>
      let
        val (n, k, yVec) = checkSeries2D ("fitVar", 3, 1, y)
        val exogOpt =
          case exog of
            NONE => NONE
          | SOME ex =>
              let val (nr, nc, ev) = checkSeries2D ("fitVar.exog", n, 1, ex)
              in
                if nr <> n then StatsError.fail (StatsError.ShapeMismatch, "fitVar: exog row count mismatch")
                else SOME (nc, ev)
              end
      in
        case lags of
          SOME p =>
            if p < 1 orelse p > #maxOrder lim then
              StatsError.fail (StatsError.InvalidConfig, "fitVar: lags must be in [1, maxOrder]")
            else fitVarAtLag (yVec, n, k, p, trend, exogOpt, NONE)
        | NONE =>
            let
              val () =
                if maxLag < 1 orelse maxLag > #maxOrder lim then
                  StatsError.fail (StatsError.InvalidConfig, "fitVar: invalid maxLag")
                else ()
              val icL = lowerString ic
              val () =
                if icL <> "aic" andalso icL <> "bic" andalso icL <> "hqic" andalso icL <> "fpe" then
                  StatsError.fail (StatsError.InvalidConfig, "fitVar: ic must be aic, bic, hqic, or fpe")
                else ()
              fun score (f : var_fit) =
                if icL = "bic" then #bic f
                else if icL = "hqic" then #hqic f
                else if icL = "fpe" then #fpe f
                else #aic f
              fun search (p, bestP, bestScore) =
                if p > maxLag then bestP
                else
                  let
                    val fOpt =
                      SOME (fitVarAtLag (yVec, n, k, p, trend, exogOpt, SOME maxLag))
                      handle StatsError.Error _ => NONE
                  in
                    case fOpt of
                      NONE => search (p + 1, bestP, bestScore)
                    | SOME f =>
                        let val s = score f
                        in if s < bestScore then search (p + 1, p, s) else search (p + 1, bestP, bestScore) end
                  end
              val f1 = fitVarAtLag (yVec, n, k, 1, trend, exogOpt, SOME maxLag)
              val bestLag = search (2, 1, score f1)
            in
              fitVarAtLag (yVec, n, k, bestLag, trend, exogOpt, NONE)
            end
      end)

  fun varSummary (fit : var_fit) = {
    lags = #lags fit,
    k = #k fit,
    nObs = #nObs fit,
    logLik = #logLik fit,
    aic = #aic fit,
    bic = #bic fit,
    hqic = #hqic fit,
    fpe = #fpe fit,
    isStable = #isStable fit
  }

  fun varCoefs (fit : var_fit) =
    let val k = #k fit val p = #lags fit
    in
      {
        coefs = T.fromRealVector ([p, k, k], #coefs fit),
        intercept = Option.map (fn v => T.fromRealVector ([k], v)) (#intercept fit),
        cov = T.fromRealVector ([k, k], #cov fit)
      }
    end

  fun varResiduals (fit : var_fit) : Tensor.f64 =
    T.fromRealVector ([#nObs fit, #k fit], #residuals fit)

  (* Compute orthogonalized/non-orthogonalized MA(infinity) impulse matrices Phi_0 .. Phi_H *)
  fun computeVarMaMats (coefs : RealVector.vector, p : int, k : int, horizon : int) : RealVector.vector vector =
    let
      val arr = Array.array (horizon + 1, RealVector.tabulate (k * k, fn _ => 0.0))
      val eyeK = RealVector.tabulate (k * k, fn idx => if idx div k = idx mod k then 1.0 else 0.0)
      val () = Array.update (arr, 0, eyeK)
      fun compH h =
        if h > horizon then ()
        else
          let
            val cur = RealArray.array (k * k, 0.0)
            fun addLag j =
              if j > Int.min (h, p) then ()
              else
                let
                  val phiPrev = Array.sub (arr, h - j)
                  val aOff = (j - 1) * k * k
                  fun l1 (r, c, m, acc) =
                    if r >= k then ()
                    else if c >= k then l1 (r + 1, 0, 0, 0.0)
                    else if m >= k then (
                      RealArray.update (cur, r * k + c, RealArray.sub (cur, r * k + c) + acc);
                      l1 (r, c + 1, 0, 0.0)
                    ) else
                      let
                        val pVal = RealVector.sub (phiPrev, r * k + m)
                        val aVal = RealVector.sub (coefs, aOff + m * k + c)
                      in
                        l1 (r, c, m + 1, acc + pVal * aVal)
                      end
                in
                  l1 (0, 0, 0, 0.0);
                  addLag (j + 1)
                end
          in
            addLag 1;
            Array.update (arr, h, RealArray.vector cur);
            compH (h + 1)
          end
      val () = compH 1
    in
      Array.vector arr
    end

  fun forecastVar {horizon, alpha, exogFuture} (fit : var_fit) =
    translateBoundary (fn () =>
      let
        val () = checkAlpha alpha
        val () =
          if horizon < 1 orelse horizon > #maxSamples lim then
            StatsError.fail (StatsError.InvalidConfig, "forecastVar: invalid horizon")
          else ()
        val k = #k fit
        val p = #lags fit
        val n = #nTotal fit
        val nExog = #nExog fit
        val exFutOpt =
          if nExog = 0 then NONE
          else
            case exogFuture of
              NONE => StatsError.fail (StatsError.InvalidInput, "forecastVar: exogFuture required")
            | SOME ef =>
                let val (r, c, v) = checkSeries2D ("forecastVar.exogFuture", horizon, nExog, ef)
                in
                  if r < horizon orelse c <> nExog then
                    StatsError.fail (StatsError.ShapeMismatch, "forecastVar: exogFuture shape mismatch")
                  else SOME v
                end
        val yHist = RealArray.array ((p + horizon) * k, 0.0)
        fun cpHist (l, j) =
          if l >= p then ()
          else if j >= k then cpHist (l + 1, 0)
          else (
            RealArray.update (yHist, l * k + j, RealVector.sub (#y fit, (n - p + l) * k + j));
            cpHist (l, j + 1)
          )
        val () = cpHist (0, 0)
        fun fcStep h =
          if h >= horizon then ()
          else
            let
              val tIdx = p + h
              val tOrig = n + h + 1
              fun compVar i =
                if i >= k then ()
                else
                  let
                    val base0 = case #intercept fit of SOME iv => RealVector.sub (iv, i) | NONE => 0.0
                    val base1 =
                      case #trendSlope fit of
                        SOME tv => base0 + RealVector.sub (tv, i) * Real.fromInt tOrig
                      | NONE => base0
                    val base2 =
                      case (exFutOpt, #exogCoefs fit) of
                        (SOME ef, SOME ec) =>
                          let
                            fun dEx (c, acc) =
                              if c >= nExog then acc
                              else dEx (c + 1, acc + RealVector.sub (ec, i * nExog + c) * RealVector.sub (ef, h * nExog + c))
                          in dEx (0, base1) end
                      | _ => base1
                    fun sumL (l, acc) =
                      if l >= p then acc
                      else
                        let
                          val aOff = l * k * k + i * k
                          val yOff = (tIdx - l - 1) * k
                          fun sumJ (j, s) =
                            if j >= k then s
                            else sumJ (j + 1, s + RealVector.sub (#coefs fit, aOff + j) * RealArray.sub (yHist, yOff + j))
                        in sumL (l + 1, acc + sumJ (0, 0.0)) end
                  in
                    RealArray.update (yHist, tIdx * k + i, sumL (0, base2));
                    compVar (i + 1)
                  end
            in compVar 0; fcStep (h + 1) end
        val () = fcStep 0
        val meanVec = RealVector.tabulate (horizon * k, fn idx => RealArray.sub (yHist, p * k + idx))

        (* Forecast error variance MSE(h) = sum_{m=0}^{h-1} Phi_m Sigma Phi_m^T *)
        val phiMats = computeVarMaMats (#coefs fit, p, k, horizon - 1)
        val sigTen = T.fromRealVector ([k, k], #cov fit)
        val mseCur = ref (T.zeros D.f64 [k, k])
        val seArr = RealArray.array (horizon * k, 0.0)
        fun compSe h =
          if h >= horizon then ()
          else
            let
              val phiH = T.fromRealVector ([k, k], Vector.sub (phiMats, h))
              val addTerm = B.matmul (B.matmul (phiH, sigTen), T.transpose phiH)
              val () = mseCur := T.add (!mseCur, addTerm)
              val mseVec = T.toRealVector (!mseCur)
              fun putI i =
                if i >= k then ()
                else (
                  RealArray.update (seArr, h * k + i, Math.sqrt (Real.max (0.0, RealVector.sub (mseVec, i * k + i))));
                  putI (i + 1)
                )
            in putI 0; compSe (h + 1) end
        val () = compSe 0
        val seVec = RealArray.vector seArr
        val z = Dist.quantile stdNormal (1.0 - 0.5 * alpha)
        val loVec = RealVector.tabulate (horizon * k, fn idx => RealVector.sub (meanVec, idx) - z * RealVector.sub (seVec, idx))
        val hiVec = RealVector.tabulate (horizon * k, fn idx => RealVector.sub (meanVec, idx) + z * RealVector.sub (seVec, idx))
      in
        {
          mean = T.fromRealVector ([horizon, k], meanVec),
          se = T.fromRealVector ([horizon, k], seVec),
          ciLo = T.fromRealVector ([horizon, k], loVec),
          ciHi = T.fromRealVector ([horizon, k], hiVec)
        }
      end)

  fun identifySvar (kind : svar_kind, aMOpt : RealVector.vector option,
                    bMOpt : RealVector.vector option, vFit : var_fit) : svar_fit =
    let
      val k = #k vFit
      val p = #lags vFit
      val sigTen = T.fromRealVector ([k, k], #covMl vFit)
      val nf = Real.fromInt (#nObs vFit)
    in
      case kind of
        LongRun =>
          let
            (* Blanchard-Quah (1989): Psi(1) = (I - sum A_l)^{-1}, C = chol(Psi(1) Sigma Psi(1)^T),
               B = Psi(1)^{-1} C *)
            val sumA = RealArray.array (k * k, 0.0)
            fun addL (l, i, j) =
              if l >= p then ()
              else if i >= k then addL (l + 1, 0, 0)
              else if j >= k then addL (l, i + 1, 0)
              else (
                RealArray.update (sumA, i * k + j,
                  RealArray.sub (sumA, i * k + j) + RealVector.sub (#coefs vFit, l * k * k + i * k + j));
                addL (l, i, j + 1)
              )
            val () = addL (0, 0, 0)
            val iMinusA = T.sub (T.identity D.f64 k, T.fromRealVector ([k, k], RealArray.vector sumA))
            val psi1 = L.inv iMinusA
            val omega = B.matmul (B.matmul (psi1, sigTen), T.transpose psi1)
            val cChol = L.cholesky {uplo = L.Lower} omega
            val bTen = B.matmul (iMinusA, cChol)
            val aTen = T.identity D.f64 k
            val {logabsdet = ldBTen, ...} = L.slogdet bTen
            val ldB = T.item ldBTen
            val bInv = L.inv bTen
            val mMat = B.matmul (B.matmul (bInv, sigTen), T.transpose bInv)
            val trM = T.item (T.trace {offset = 0, axis1 = 0, axis2 = 1} mMat)
            val ll = ~0.5 * nf * (Real.fromInt k * lnTwoPi + 2.0 * ldB + trM)
          in
            {
              kind = LongRun,
              aMask = aMOpt,
              bMask = bMOpt,
              varFit = vFit,
              aMat = T.toRealVector aTen,
              bMat = T.toRealVector bTen,
              impact = T.toRealVector bTen,
              logLik = ll
            }
          end
      | ShortRun =>
          (case (aMOpt, bMOpt) of
            (NONE, NONE) =>
              (* Recursive Cholesky structural identification: A = I, B = chol(Sigma) *)
              let
                val aTen = T.identity D.f64 k
                val bTen = L.cholesky {uplo = L.Lower} sigTen
                val {logabsdet = ldBTen, ...} = L.slogdet bTen
                val ldB = T.item ldBTen
                val ll = ~0.5 * nf * (Real.fromInt k * lnTwoPi + 2.0 * ldB + Real.fromInt k)
              in
                {
                  kind = ShortRun,
                  aMask = NONE,
                  bMask = NONE,
                  varFit = vFit,
                  aMat = T.toRealVector aTen,
                  bMat = T.toRealVector bTen,
                  impact = T.toRealVector bTen,
                  logLik = ll
                }
              end
          | _ =>
            (* Restricted AB-model via MLE: non-zero mask entry = free parameter (A diag fixed to 1) *)
            let
              val aDefault = RealVector.tabulate (k * k, fn idx => if idx div k = idx mod k then 1.0 else 0.0)
              val bDefault = RealVector.tabulate (k * k, fn idx => if idx div k = idx mod k then 1.0 else 0.0)
              val aMaskV = Option.getOpt (aMOpt, aDefault)
              val bMaskV = Option.getOpt (bMOpt, bDefault)
              val aFree = List.filter (fn idx =>
                let val i = idx div k val j = idx mod k
                in i <> j andalso Real.abs (RealVector.sub (aMaskV, idx)) > 0.0 end)
                (List.tabulate (k * k, fn idx => idx))
              val bFree = List.filter (fn idx => Real.abs (RealVector.sub (bMaskV, idx)) > 0.0)
                (List.tabulate (k * k, fn idx => idx))
              val nAFree = List.length aFree
              val nBFree = List.length bFree
              val nTot = nAFree + nBFree
              val bCholInit = T.toRealVector (L.cholesky {uplo = L.Lower} sigTen)
              fun buildAB (theta : RealVector.vector) : Tensor.f64 * Tensor.f64 =
                let
                  val aArr = RealArray.tabulate (k * k, fn idx => if idx div k = idx mod k then 1.0 else 0.0)
                  val bArr = RealArray.array (k * k, 0.0)
                  fun putA (_, []) = ()
                    | putA (tIdx, idx :: rest) =
                        (RealArray.update (aArr, idx, RealVector.sub (theta, tIdx)); putA (tIdx + 1, rest))
                  fun putB (_, []) = ()
                    | putB (tIdx, idx :: rest) =
                        (RealArray.update (bArr, idx, RealVector.sub (theta, tIdx)); putB (tIdx + 1, rest))
                  val () = putA (0, aFree)
                  val () = putB (nAFree, bFree)
                in
                  (T.fromRealVector ([k, k], RealArray.vector aArr),
                   T.fromRealVector ([k, k], RealArray.vector bArr))
                end
              fun negLl theta =
                let
                  val (aTen, bTen) = buildAB theta
                  val {logabsdet = ldATen, sign = sA} = L.slogdet aTen
                  val {logabsdet = ldBTen, sign = sB} = L.slogdet bTen
                  val ldA = T.item ldATen
                  val ldB = T.item ldBTen
                  val () =
                    if Real.== (T.item sA, 0.0) orelse Real.== (T.item sB, 0.0) then
                      raise Domain
                    else ()
                  val kMat = L.solve (bTen, aTen) (* B^{-1} A *)
                  val mMat = B.matmul (B.matmul (T.transpose kMat, kMat), sigTen)
                  val trM = T.item (T.trace {offset = 0, axis1 = 0, axis2 = 1} mMat)
                in
                  0.5 * nf * (Real.fromInt k * lnTwoPi - 2.0 * ldA + 2.0 * ldB + trM)
                end
              val initTheta =
                RealVector.fromList (
                  List.map (fn _ => 0.0) aFree @
                  List.map (fn idx =>
                    let val v = RealVector.sub (bCholInit, idx)
                    in if Real.abs v > 1.0e~4 then v else if idx div k = idx mod k then 1.0 else 0.0 end) bFree)
              val thetaOpt =
                if nTot = 0 then initTheta
                else
                  let
                    fun objT v = negLl (T.toRealVector v) handle _ => 1.0e50
                    fun gradT v =
                      let
                        val x = T.toRealVector v
                        val arr = RealArray.array (nTot, 0.0)
                        fun loop i =
                          if i >= nTot then ()
                          else
                            let
                              val xi = RealVector.sub (x, i)
                              val h = 1.0e~5 * Real.max (1.0, Real.abs xi)
                              val xp = RealVector.tabulate (nTot, fn j => if j = i then xi + h else RealVector.sub (x, j))
                              val xm = RealVector.tabulate (nTot, fn j => if j = i then xi - h else RealVector.sub (x, j))
                            in
                              RealArray.update (arr, i, (objT (T.fromRealVector ([nTot], xp)) -
                                                         objT (T.fromRealVector ([nTot], xm))) / (2.0 * h));
                              loop (i + 1)
                            end
                        val () = loop 0
                      in T.fromRealVector ([nTot], RealArray.vector arr) end
                    val opt = TensorOptimize.lbfgs {
                      objective = objT, grad = gradT,
                      initial = T.fromRealVector ([nTot], initTheta),
                      historySize = 10, gradTol = 1.0e~6, stepTol = 1.0e~9, maxIter = 200
                    }
                  in T.toRealVector (#params opt) end
              val (aTen, bRaw) = buildAB thetaOpt
              val bRawVec = T.toRealVector bRaw
              val bNormVec = RealVector.tabulate (k * k, fn idx =>
                let
                  val j = idx mod k
                  val diagJ = RealVector.sub (bRawVec, j * k + j)
                  val sgn = if diagJ < 0.0 then ~1.0 else 1.0
                in
                  sgn * RealVector.sub (bRawVec, idx)
                end)
              val bTen = T.fromRealVector ([k, k], bNormVec)
              val impactTen = L.solve (aTen, bTen)
              val ll = ~(negLl thetaOpt)
            in
              {
                kind = ShortRun,
                aMask = aMOpt,
                bMask = bMOpt,
                varFit = vFit,
                aMat = T.toRealVector aTen,
                bMat = T.toRealVector bTen,
                impact = T.toRealVector impactTen,
                logLik = ll
              }
            end)
    end

  fun fitSvar {kind, aMask, bMask} (vFit : var_fit) =
    translateBoundary (fn () =>
      let
        val k = #k vFit
        fun checkMaskOpt (name, mOpt) =
          case mOpt of
            NONE => NONE
          | SOME m =>
              let val (r, c, v) = checkSeries2D (name, k, k, m)
              in
                if r <> k orelse c <> k then
                  StatsError.fail (StatsError.ShapeMismatch, name ^ " must have shape [k, k]")
                else SOME v
              end
        val aMOpt = checkMaskOpt ("fitSvar.aMask", aMask)
        val bMOpt = checkMaskOpt ("fitSvar.bMask", bMask)
      in
        identifySvar (kind, aMOpt, bMOpt, vFit)
      end)

  fun svarMats (fit : svar_fit) =
    let val k = #k (#varFit fit)
    in
      {
        aMat = T.fromRealVector ([k, k], #aMat fit),
        bMat = T.fromRealVector ([k, k], #bMat fit),
        impact = T.fromRealVector ([k, k], #impact fit),
        logLik = #logLik fit
      }
    end

  fun buildIrfTensor (phiMats : RealVector.vector vector, pMatOpt : RealVector.vector option,
                      k : int, horizon : int, cumulative : bool) : RealVector.vector =
    let
      val out = RealArray.array ((horizon + 1) * k * k, 0.0)
      val accMat = RealArray.array (k * k, 0.0)
      fun step h =
        if h > horizon then ()
        else
          let
            val phiH = T.fromRealVector ([k, k], Vector.sub (phiMats, h))
            val irfH =
              case pMatOpt of
                NONE => T.toRealVector phiH
              | SOME pV => T.toRealVector (B.matmul (phiH, T.fromRealVector ([k, k], pV)))
            val off = h * k * k
            fun put i =
              if i >= k * k then ()
              else
                let
                  val v = RealVector.sub (irfH, i)
                  val vOut = if cumulative then RealArray.sub (accMat, i) + v else v
                in
                  if cumulative then RealArray.update (accMat, i, vOut) else ();
                  RealArray.update (out, off + i, vOut);
                  put (i + 1)
                end
          in put 0; step (h + 1) end
      val () = step 0
    in
      RealArray.vector out
    end

  fun bootstrapVarSeries (vFit : var_fit, g : Random.gen) : RealVector.vector * Random.gen =
    let
      val n = #nTotal vFit
      val nObs = #nObs vFit
      val p = #lags vFit
      val k = #k vFit
      val res = #residuals vFit
      val resMean = RealVector.tabulate (k, fn j =>
        let
          fun s (t, acc) = if t >= nObs then acc else s (t + 1, acc + RealVector.sub (res, t * k + j))
        in s (0, 0.0) / Real.fromInt nObs end)
      val ySim = RealArray.array (n * k, 0.0)
      fun copyInit (t, j) =
        if t >= p then ()
        else if j >= k then copyInit (t + 1, 0)
        else (
          RealArray.update (ySim, t * k + j, RealVector.sub (#y vFit, t * k + j));
          copyInit (t, j + 1)
        )
      val () = copyInit (0, 0)
      fun sim (t, curG) =
        if t >= n then curG
        else
          let
            val (rIdx, g') = Random.int (0, nObs - 1) curG
            fun doVar i =
              if i >= k then ()
              else
                let
                  val base0 = case #intercept vFit of SOME iv => RealVector.sub (iv, i) | NONE => 0.0
                  val base1 =
                    case #trendSlope vFit of
                      SOME tv => base0 + RealVector.sub (tv, i) * Real.fromInt (t + 1)
                    | NONE => base0
                  val base2 =
                    case (#exog vFit, #exogCoefs vFit) of
                      (SOME ev, SOME ec) =>
                        let
                          val ne = #nExog vFit
                          fun dE (c, acc) =
                            if c >= ne then acc
                            else dE (c + 1, acc + RealVector.sub (ec, i * ne + c) * RealVector.sub (ev, t * ne + c))
                        in dE (0, base1) end
                    | _ => base1
                  fun sumL (l, acc) =
                    if l >= p then acc
                    else
                      let
                        val aOff = l * k * k + i * k
                        val yOff = (t - l - 1) * k
                        fun sumJ (j, s) =
                          if j >= k then s
                          else sumJ (j + 1, s + RealVector.sub (#coefs vFit, aOff + j) * RealArray.sub (ySim, yOff + j))
                      in sumL (l + 1, acc + sumJ (0, 0.0)) end
                  val eps = RealVector.sub (res, rIdx * k + i) - RealVector.sub (resMean, i)
                in
                  RealArray.update (ySim, t * k + i, sumL (0, base2) + eps);
                  doVar (i + 1)
                end
          in doVar 0; sim (t + 1, g') end
      val gEnd = sim (p, g)
    in
      (RealArray.vector ySim, gEnd)
    end

  fun irfCore (vFit : var_fit, svarOpt : svar_fit option,
               orthogonalized : bool, horizon : int, cumulative : bool,
               bootstrapReps : int, alpha : real, seed : Word64.word) =
    let
      val () = checkAlpha alpha
      val () =
        if horizon < 0 orelse horizon > #maxOrder lim then
          StatsError.fail (StatsError.InvalidConfig, "irf: invalid horizon")
        else if bootstrapReps < 0 orelse bootstrapReps > #maxDraws lim then
          StatsError.fail (StatsError.InvalidConfig, "irf: invalid bootstrapReps")
        else ()
      val k = #k vFit
      val p = #lags vFit
      val pOpt =
        case svarOpt of
          SOME sFit => SOME (#impact sFit)
        | NONE =>
            if orthogonalized then
              SOME (T.toRealVector (L.cholesky {uplo = L.Lower} (T.fromRealVector ([k, k], #cov vFit))))
            else NONE
      val phiMats = computeVarMaMats (#coefs vFit, p, k, horizon)
      val irfMain = buildIrfTensor (phiMats, pOpt, k, horizon, cumulative)
      val nEntries = (horizon + 1) * k * k
    in
      if bootstrapReps = 0 then
        {
          irf = T.fromRealVector ([horizon + 1, k, k], irfMain),
          ciLo = T.fromRealVector ([horizon + 1, k, k], irfMain),
          ciHi = T.fromRealVector ([horizon + 1, k, k], irfMain)
        }
      else
        let
          val draws = Array.tabulate (nEntries, fn _ => RealArray.array (bootstrapReps, 0.0))
          val exOpt = Option.map (fn ev => (#nExog vFit, ev)) (#exog vFit)
          fun boot (b, g) =
            if b >= bootstrapReps then ()
            else
              let
                val (ySim, g') = bootstrapVarSeries (vFit, g)
                val bFit = fitVarAtLag (ySim, #nTotal vFit, k, p, #trend vFit, exOpt, NONE)
                val bpOpt =
                  case svarOpt of
                    SOME sFit =>
                      let val bSvar = identifySvar (#kind sFit, #aMask sFit, #bMask sFit, bFit)
                      in SOME (#impact bSvar) end
                  | NONE =>
                      if orthogonalized then
                        SOME (T.toRealVector (L.cholesky {uplo = L.Lower} (T.fromRealVector ([k, k], #cov bFit))))
                      else NONE
                val bPhi = computeVarMaMats (#coefs bFit, p, k, horizon)
                val bIrf = buildIrfTensor (bPhi, bpOpt, k, horizon, cumulative)
                fun store i =
                  if i >= nEntries then ()
                  else (
                    RealArray.update (Array.sub (draws, i), b, RealVector.sub (bIrf, i));
                    store (i + 1)
                  )
              in store 0; boot (b + 1, g') end
          val () = boot (0, Random.fromSeed seed)
          val qLo = 0.5 * alpha
          val qHi = 1.0 - 0.5 * alpha
          val loVec = RealVector.tabulate (nEntries, fn i =>
            StatsInternal.quantileR7 (RealArray.vector (Array.sub (draws, i)), qLo))
          val hiVec = RealVector.tabulate (nEntries, fn i =>
            StatsInternal.quantileR7 (RealArray.vector (Array.sub (draws, i)), qHi))
        in
          {
            irf = T.fromRealVector ([horizon + 1, k, k], irfMain),
            ciLo = T.fromRealVector ([horizon + 1, k, k], loVec),
            ciHi = T.fromRealVector ([horizon + 1, k, k], hiVec)
          }
        end
    end

  fun irf {horizon, orthogonalized, cumulative, bootstrapReps, alpha, seed} (vFit : var_fit) =
    translateBoundary (fn () =>
      irfCore (vFit, NONE, orthogonalized, horizon, cumulative, bootstrapReps, alpha, seed))

  fun svarIrf {horizon, cumulative, bootstrapReps, alpha, seed} (sFit : svar_fit) =
    translateBoundary (fn () =>
      irfCore (#varFit sFit, SOME sFit, true, horizon, cumulative, bootstrapReps, alpha, seed))

  fun fevd {horizon} (vFit : var_fit) =
    translateBoundary (fn () =>
      let
        val () =
          if horizon < 1 orelse horizon > #maxOrder lim then
            StatsError.fail (StatsError.InvalidConfig, "fevd: invalid horizon")
          else ()
        val k = #k vFit
        val p = #lags vFit
        val pMat = T.toRealVector (L.cholesky {uplo = L.Lower} (T.fromRealVector ([k, k], #cov vFit)))
        val phiMats = computeVarMaMats (#coefs vFit, p, k, horizon - 1)
        val theta = buildIrfTensor (phiMats, SOME pMat, k, horizon - 1, false)
        val out = RealArray.array (horizon * k * k, 0.0)
        val cumSq = RealArray.array (k * k, 0.0)
        fun step h =
          if h >= horizon then ()
          else
            let
              val off = h * k * k
              fun upd (i, j) =
                if i >= k then ()
                else if j >= k then upd (i + 1, 0)
                else
                  let val th = RealVector.sub (theta, off + i * k + j)
                  in RealArray.update (cumSq, i * k + j, RealArray.sub (cumSq, i * k + j) + th * th);
                     upd (i, j + 1) end
              val () = upd (0, 0)
              fun normRow i =
                if i >= k then ()
                else
                  let
                    fun sumR (j, acc) =
                      if j >= k then acc else sumR (j + 1, acc + RealArray.sub (cumSq, i * k + j))
                    val tot = Real.max (1.0e~300, sumR (0, 0.0))
                    fun putJ j =
                      if j >= k then ()
                      else (RealArray.update (out, off + i * k + j, RealArray.sub (cumSq, i * k + j) / tot);
                            putJ (j + 1))
                  in putJ 0; normRow (i + 1) end
            in normRow 0; step (h + 1) end
        val () = step 0
      in
        T.fromRealVector ([horizon, k, k], RealArray.vector out)
      end)

  (* ---- Johansen Cointegration & VECM ---- *)

  (* MacKinnon-Haug-Michelis (1999) critical values (90%, 95%, 99%) for p = k - r in 1..10,
     plus Doornik (1998) Gamma approximation for p-values and p > 10 *)
  fun mhmCritRow (detOrder : int, p : int) : (real * real * real) * (real * real * real) =
    let
      (* Returns ((tr90, tr95, tr99), (max90, max95, max99)) *)
      val tblNeg1 = Vector.fromList [
        ((2.98, 4.13, 6.94), (2.98, 4.13, 6.94)),
        ((10.47, 12.32, 16.36), (9.47, 11.22, 15.09)),
        ((21.78, 24.28, 29.51), (15.72, 17.80, 22.25)),
        ((37.03, 40.17, 46.57), (21.87, 24.16, 29.06)),
        ((56.28, 60.06, 67.64), (27.96, 30.44, 35.73)),
        ((79.53, 83.94, 92.71), (34.03, 36.63, 42.20)),
        ((106.74, 111.78, 121.74), (40.07, 42.77, 48.56)),
        ((137.99, 143.67, 154.80), (46.08, 48.88, 54.81))
      ]
      val tbl0 = Vector.fromList [
        ((7.55, 9.16, 12.76), (7.55, 9.16, 12.76)),
        ((17.98, 20.26, 25.08), (13.91, 15.89, 20.16)),
        ((32.27, 35.19, 41.19), (20.05, 22.30, 27.07)),
        ((50.53, 54.08, 61.27), (26.12, 28.59, 33.73)),
        ((72.75, 76.97, 85.34), (32.16, 34.81, 40.30)),
        ((98.98, 103.85, 113.42), (38.17, 40.96, 46.75)),
        ((129.21, 134.68, 145.45), (44.17, 47.08, 53.12)),
        ((163.44, 169.60, 181.53), (50.15, 53.19, 59.42))
      ]
      val tbl1 = Vector.fromList [
        ((2.71, 3.84, 6.63), (2.71, 3.84, 6.63)),
        ((13.43, 15.49, 19.94), (12.30, 14.26, 18.52)),
        ((27.07, 29.80, 35.46), (18.89, 21.13, 25.86)),
        ((44.49, 47.86, 54.68), (25.12, 27.58, 32.72)),
        ((65.82, 69.82, 77.82), (31.24, 33.88, 39.37)),
        ((91.11, 95.75, 104.96), (37.29, 40.08, 45.87)),
        ((120.37, 125.62, 135.97), (43.30, 46.23, 52.31)),
        ((153.63, 159.53, 171.09), (49.29, 52.36, 58.67))
      ]
      val tbl2 = Vector.fromList [
        ((10.67, 12.52, 16.55), (10.67, 12.52, 16.55)),
        ((23.34, 25.87, 31.15), (17.23, 19.39, 23.98)),
        ((39.76, 42.92, 49.36), (23.44, 25.82, 30.83)),
        ((60.06, 63.88, 71.48), (29.54, 32.12, 37.49)),
        ((84.38, 88.80, 97.60), (35.58, 38.33, 44.02)),
        ((112.65, 117.71, 127.71), (41.58, 44.50, 50.53)),
        ((144.91, 150.56, 161.72), (47.55, 50.60, 56.86)),
        ((181.16, 187.47, 199.83), (53.52, 56.71, 63.16))
      ]
      val tbl3 = Vector.fromList [
        ((2.71, 3.84, 6.63), (2.71, 3.84, 6.63)),
        ((16.16, 18.40, 23.15), (15.00, 17.15, 21.74)),
        ((32.06, 35.01, 41.08), (21.87, 24.25, 29.26)),
        ((51.65, 55.25, 62.52), (28.24, 30.82, 36.19)),
        ((75.10, 79.34, 87.77), (34.42, 37.16, 42.86)),
        ((102.47, 107.35, 116.98), (40.50, 43.42, 49.41)),
        ((133.79, 139.28, 150.08), (46.54, 49.59, 55.82)),
        ((169.06, 175.17, 187.22), (52.53, 55.73, 62.17))
      ]
      val tbl =
        case detOrder of
          ~1 => tblNeg1
        | 0 => tbl0
        | 1 => tbl1
        | 2 => tbl2
        | _ => tbl3
    in
      if p <= Vector.length tbl then Vector.sub (tbl, p - 1)
      else
        (* Doornik (1998) asymptotic Gamma approximation for p > 8 *)
        let
          val pf = Real.fromInt p
          val d0 =
            case detOrder of
              ~1 => (0.0, 0.0)
            | 0 => (2.0, 4.0)
            | 1 => (0.0, ~2.0)
            | 2 => (3.0, 6.0)
            | _ => (0.0, ~4.0)
          val mean = 2.0 * pf * pf + (#1 d0 - 1.0) * pf + (if detOrder = 1 orelse detOrder = 3 then ~1.0 else 0.0)
          val var_ = 3.0 * pf * pf + (3.0 * (#1 d0) - 1.0) * pf
          val shape = (mean * mean) / Real.max (1.0, var_)
          val rate = mean / Real.max (1.0, var_)
          val gd = Dist.GammaDist {shape = shape, rate = rate}
          val tr = (Dist.quantile gd 0.90, Dist.quantile gd 0.95, Dist.quantile gd 0.99)
          val mScale = 6.0 * pf + 3.0
          val mx = (mScale * 0.9, mScale, mScale * 1.15)
        in
          (tr, mx)
        end
    end

  fun interpJohansenP (stat : real, c90 : real, c95 : real, c99 : real) : real =
    if stat >= c99 then
      0.01 * Math.exp (Real.min (0.0, ~0.3 * (stat - c99)))
    else if stat >= c95 then
      0.05 - 0.04 * (stat - c95) / Real.max (1.0e~12, c99 - c95)
    else if stat >= c90 then
      0.10 - 0.05 * (stat - c90) / Real.max (1.0e~12, c95 - c90)
    else
      Real.min (1.0, 0.10 + 0.90 * Math.exp (~0.5 * Real.max (0.0, stat) / Real.max (1.0, c90)))

  type johansen_internal = {
    k : int,
    nObs : int,
    eigenvalues : RealVector.vector,
    eigenvectors : RealVector.vector, (* [k, k] columns sorted descending *)
    s00 : Tensor.f64,
    s01 : Tensor.f64,
    s11 : Tensor.f64,
    r0 : Tensor.f64,
    r1 : Tensor.f64,
    dy : Tensor.f64,
    yLag1 : Tensor.f64,
    zMat : Tensor.f64 option
  }

  fun runJohansenCore (yVec : RealVector.vector, n : int, k : int, lags : int, detOrder : int)
      : johansen_internal =
    let
      (* lags = number of lagged differences in VECM (or lags in level VAR; here lags >= 1 means
         k_ar_diff = lags - 1 lagged differences, or if lags = 1 then 0 lagged differences!)
         Wait: check statsmodels coint_johansen(endog, det_order, k_ar_diff) vs urca::ca.jo(K=lags)!
         In urca/VAR(p), p = lags >= 1 gives p - 1 lagged differences in VECM. *)
      val pDiff = lags - 1
      val startT = lags
      val nObs = n - startT
      val () =
        if nObs <= k * (pDiff + 1) + 4 then
          StatsError.fail (StatsError.InsufficientData, "johansenTest: insufficient observations")
        else ()

      val dyArr = RealArray.array (nObs * k, 0.0)
      val y1Cols = if detOrder = 0 orelse detOrder = 2 then k + 1 else k
      val y1Arr = RealArray.array (nObs * y1Cols, 0.0)
      val nUnrestDet = if detOrder = 1 then 1 else if detOrder = 2 then 1 else if detOrder = 3 then 2 else 0
      val zCols = pDiff * k + nUnrestDet
      val zArr = RealArray.array (nObs * Int.max (1, zCols), 0.0)

      fun fill r =
        if r >= nObs then ()
        else
          let
            val t = startT + r
            fun cpDy j =
              if j >= k then ()
              else (
                RealArray.update (dyArr, r * k + j,
                  RealVector.sub (yVec, t * k + j) - RealVector.sub (yVec, (t - 1) * k + j));
                RealArray.update (y1Arr, r * y1Cols + j, RealVector.sub (yVec, (t - 1) * k + j));
                cpDy (j + 1)
              )
            val () = cpDy 0
            val () =
              if detOrder = 0 then RealArray.update (y1Arr, r * y1Cols + k, 1.0)
              else if detOrder = 2 then RealArray.update (y1Arr, r * y1Cols + k, Real.fromInt (t + 1))
              else ()
            fun cpDiffs l =
              if l >= pDiff then ()
              else
                let
                  val tLag = t - l - 1
                  val zOff = r * zCols + l * k
                  fun cpJ j =
                    if j >= k then ()
                    else (
                      RealArray.update (zArr, zOff + j,
                        RealVector.sub (yVec, tLag * k + j) - RealVector.sub (yVec, (tLag - 1) * k + j));
                      cpJ (j + 1)
                    )
                in cpJ 0; cpDiffs (l + 1) end
            val () = if zCols > 0 then cpDiffs 0 else ()
            val () =
              if detOrder = 1 then RealArray.update (zArr, r * zCols + pDiff * k, 1.0)
              else if detOrder = 2 then RealArray.update (zArr, r * zCols + pDiff * k, 1.0)
              else if detOrder = 3 then (
                RealArray.update (zArr, r * zCols + pDiff * k, 1.0);
                RealArray.update (zArr, r * zCols + pDiff * k + 1, Real.fromInt (t + 1))
              ) else ()
          in
            fill (r + 1)
          end
      val () = fill 0
      val dyTen = T.fromRealVector ([nObs, k], RealArray.vector dyArr)
      val y1Ten = T.fromRealVector ([nObs, y1Cols], RealArray.vector y1Arr)
      val (r0, r1, zOpt) =
        if zCols = 0 then (dyTen, y1Ten, NONE)
        else
          let
            val zTen = T.fromRealVector ([nObs, zCols], RealArray.vector zArr)
            val {solution = b0, ...} = L.lstsq {rcond = SOME 1.0e~12} (zTen, dyTen)
            val {solution = b1, ...} = L.lstsq {rcond = SOME 1.0e~12} (zTen, y1Ten)
          in
            (T.sub (dyTen, B.matmul (zTen, b0)),
             T.sub (y1Ten, B.matmul (zTen, b1)),
             SOME zTen)
          end
      val invT = 1.0 / Real.fromInt nObs
      val s00 = T.mul (T.scalar D.f64 invT, B.matmul (T.transpose r0, r0))
      val s11 = T.mul (T.scalar D.f64 invT, B.matmul (T.transpose r1, r1))
      val s01 = T.mul (T.scalar D.f64 invT, B.matmul (T.transpose r0, r1))
      val s10 = T.transpose s01
      val s00Inv = matInvSpdOrPinv s00
      val aMat = B.matmul (B.matmul (s10, s00Inv), s01)
      val aSym = T.mul (T.scalar D.f64 0.5, T.add (aMat, T.transpose aMat))
      val bSym = T.mul (T.scalar D.f64 0.5, T.add (s11, T.transpose s11))
      val {values = eigsAsc, vectors = vecsAsc} =
        L.eighGen {uplo = L.Lower, itype = L.AxEqLambdaBx} (aSym, bSym)
      val nEig = T.size eigsAsc
      val eigsAscV = T.toRealVector eigsAsc
      val vecsAscV = T.toRealVector vecsAsc
      (* Reverse to descending order and keep top k *)
      val eigDesc = RealVector.tabulate (k, fn i =>
        Real.max (0.0, Real.min (1.0 - 1.0e~15, RealVector.sub (eigsAscV, nEig - 1 - i))))
      val vecDesc = RealVector.tabulate (y1Cols * k, fn idx =>
        let
          val row = idx div k
          val col = idx mod k
          val srcCol = nEig - 1 - col
        in RealVector.sub (vecsAscV, row * nEig + srcCol) end)
    in
      {
        k = k,
        nObs = nObs,
        eigenvalues = eigDesc,
        eigenvectors = vecDesc,
        s00 = s00,
        s01 = s01,
        s11 = s11,
        r0 = r0,
        r1 = r1,
        dy = dyTen,
        yLag1 = y1Ten,
        zMat = zOpt
      }
    end

  fun johansenTest {lags, detOrder} y =
    translateBoundary (fn () =>
      let
        val (n, k, yVec) = checkSeries2D ("johansenTest", 6, 2, y)
        val () =
          if lags < 1 orelse lags > #maxOrder lim then
            StatsError.fail (StatsError.InvalidConfig, "johansenTest: lags must be in [1, maxOrder]")
          else if detOrder < ~1 orelse detOrder > 3 then
            StatsError.fail (StatsError.InvalidConfig, "johansenTest: detOrder must be in {~1, 0, 1, 2, 3}")
          else ()
        val jc = runJohansenCore (yVec, n, k, lags, detOrder)
        val eigs = #eigenvalues jc
        val nf = Real.fromInt (#nObs jc)
        val trArr = RealArray.array (k, 0.0)
        val mxArr = RealArray.array (k, 0.0)
        val tc90 = RealArray.array (k, 0.0)
        val tc95 = RealArray.array (k, 0.0)
        val tc99 = RealArray.array (k, 0.0)
        val mc90 = RealArray.array (k, 0.0)
        val mc95 = RealArray.array (k, 0.0)
        val mc99 = RealArray.array (k, 0.0)
        val tpArr = RealArray.array (k, 1.0)
        val mpArr = RealArray.array (k, 1.0)
        fun fillStats r =
          if r >= k then ()
          else
            let
              fun sumTr (i, acc) =
                if i >= k then acc
                else sumTr (i + 1, acc - nf * Math.ln (1.0 - RealVector.sub (eigs, i)))
              val trS = sumTr (r, 0.0)
              val mxS = ~nf * Math.ln (1.0 - RealVector.sub (eigs, r))
              val pDim = k - r
              val ((t90, t95, t99), (m90, m95, m99)) = mhmCritRow (detOrder, pDim)
            in
              RealArray.update (trArr, r, trS);
              RealArray.update (mxArr, r, mxS);
              RealArray.update (tc90, r, t90);
              RealArray.update (tc95, r, t95);
              RealArray.update (tc99, r, t99);
              RealArray.update (mc90, r, m90);
              RealArray.update (mc95, r, m95);
              RealArray.update (mc99, r, m99);
              RealArray.update (tpArr, r, interpJohansenP (trS, t90, t95, t99));
              RealArray.update (mpArr, r, interpJohansenP (mxS, m90, m95, m99));
              fillStats (r + 1)
            end
        val () = fillStats 0
        fun findRank r =
          if r >= k then k
          else if RealArray.sub (trArr, r) <= RealArray.sub (tc95, r) then r
          else findRank (r + 1)
        val y1Cols = T.dim (#yLag1 jc, 1)
      in
        {
          eigenvalues = T.fromRealVector ([k], eigs),
          eigenvectors = T.fromRealVector ([y1Cols, k], #eigenvectors jc),
          traceStats = T.fromRealVector ([k], RealArray.vector trArr),
          maxEigStats = T.fromRealVector ([k], RealArray.vector mxArr),
          traceCrit90 = T.fromRealVector ([k], RealArray.vector tc90),
          traceCrit95 = T.fromRealVector ([k], RealArray.vector tc95),
          traceCrit99 = T.fromRealVector ([k], RealArray.vector tc99),
          maxEigCrit90 = T.fromRealVector ([k], RealArray.vector mc90),
          maxEigCrit95 = T.fromRealVector ([k], RealArray.vector mc95),
          maxEigCrit99 = T.fromRealVector ([k], RealArray.vector mc99),
          tracePValues = T.fromRealVector ([k], RealArray.vector tpArr),
          maxEigPValues = T.fromRealVector ([k], RealArray.vector mpArr),
          rank95 = findRank 0
        }
      end)

  fun fitVecm {lags, rank, detOrder} y =
    translateBoundary (fn () =>
      let
        val (n, k, yVec) = checkSeries2D ("fitVecm", 6, 2, y)
        val () =
          if lags < 1 orelse lags > #maxOrder lim then
            StatsError.fail (StatsError.InvalidConfig, "fitVecm: lags must be in [1, maxOrder]")
          else if rank < 1 orelse rank > k then
            StatsError.fail (StatsError.InvalidConfig, "fitVecm: rank must satisfy 1 <= rank <= k")
          else if detOrder < ~1 orelse detOrder > 3 then
            StatsError.fail (StatsError.InvalidConfig, "fitVecm: detOrder must be in {~1, 0, 1, 2, 3}")
          else ()
        val jc = runJohansenCore (yVec, n, k, lags, detOrder)
        val nObs = #nObs jc
        val y1Cols = T.dim (#yLag1 jc, 1)
        val vFull = T.fromRealVector ([y1Cols, k], #eigenvectors jc)
        (* betaFull [y1Cols, rank], Phillips-normalize top rank x rank block when invertible *)
        val betaRaw = T.slice (vFull, [T.All, T.Range {start = SOME 0, stop = SOME rank, step = NONE}])
        val betaTop = T.slice (betaRaw, [T.Range {start = SOME 0, stop = SOME rank, step = NONE}, T.All])
        val betaNormFull =
          let
            val topInv = L.inv betaTop
          in B.matmul (betaRaw, topInv) end
          handle _ => betaRaw
        val betaY = T.slice (betaNormFull, [T.Range {start = SOME 0, stop = SOME k, step = NONE}, T.All])
        (* Error correction term ECT = Y_{t-1} * betaNormFull: shape [nObs, rank] *)
        val ect = B.matmul (#yLag1 jc, betaNormFull)
        (* Joint OLS of dY_t = ECT * alpha^T + Z * Psi *)
        val (rhsTen, zCols) =
          case #zMat jc of
            NONE => (ect, 0)
          | SOME zT => (T.concat {axis = 1} [ect, zT], T.dim (zT, 1))
        val {solution = sol, ...} = L.lstsq {rcond = SOME 1.0e~12} (rhsTen, #dy jc) (* [rank + zCols, k] *)
        val alphaT = T.slice (sol, [T.Range {start = SOME 0, stop = SOME rank, step = NONE}, T.All])
        val alphaTen = T.transpose alphaT (* [k, rank] *)
        val residTen = T.sub (#dy jc, B.matmul (rhsTen, sol))
        val nf = Real.fromInt nObs
        val nRegTot = rank + zCols
        val dfDen = Real.fromInt (Int.max (1, nObs - nRegTot))
        val utu = B.matmul (T.transpose residTen, residTen)
        val covMl = T.mul (T.scalar D.f64 (1.0 / nf), utu)
        val covDf = T.mul (T.scalar D.f64 (1.0 / dfDen), utu)
        val {logabsdet = ldCovTen, ...} = L.slogdet covMl
        val ldCov = T.item ldCovTen
        val ll = ~0.5 * nf * (Real.fromInt k * lnTwoPi + ldCov + Real.fromInt k)
        val nFree = Real.fromInt (k * nRegTot + (y1Cols - rank) * rank)
        val aic = ~2.0 * ll + 2.0 * nFree
        val bic = ~2.0 * ll + Math.ln nf * nFree

        val pDiff = lags - 1
        val solVec = T.toRealVector sol
        val gammaVec = RealVector.tabulate (pDiff * k * k, fn idx =>
          let
            val l = idx div (k * k)
            val rem = idx mod (k * k)
            val eq = rem div k
            val j = rem mod k
          in RealVector.sub (solVec, (rank + l * k + j) * k + eq) end)
        val constVecOpt =
          if detOrder = 1 orelse detOrder = 2 then
            SOME (RealVector.tabulate (k, fn eq => RealVector.sub (solVec, (rank + pDiff * k) * k + eq)))
          else if detOrder = 0 then
            let
              val betaDet = T.slice (betaNormFull, [T.Idx k, T.All]) (* [rank] *)
              val cTen = B.mv (alphaTen, betaDet)
            in SOME (T.toRealVector cTen) end
          else if detOrder = 3 then
            SOME (RealVector.tabulate (k, fn eq => RealVector.sub (solVec, (rank + pDiff * k) * k + eq)))
          else NONE
        val trendVecOpt =
          if detOrder = 2 then
            let
              val betaDet = T.slice (betaNormFull, [T.Idx k, T.All])
              val tTen = B.mv (alphaTen, betaDet)
            in SOME (T.toRealVector tTen) end
          else if detOrder = 3 then
            SOME (RealVector.tabulate (k, fn eq => RealVector.sub (solVec, (rank + pDiff * k + 1) * k + eq)))
          else NONE
      in
        {
          rank = rank,
          lags = lags,
          detOrder = detOrder,
          k = k,
          nObs = nObs,
          y = yVec,
          alpha = T.toRealVector alphaTen,
          beta = T.toRealVector betaY,
          gamma = gammaVec,
          constVec = constVecOpt,
          trendVec = trendVecOpt,
          cov = symmetrizeMat (T.toRealVector covDf, k),
          logLik = ll,
          aic = aic,
          bic = bic
        }
      end)

  fun vecmSummary (fit : vecm_fit) =
    let
      val k = #k fit
      val r = #rank fit
      val pDiff = #lags fit - 1
    in
      {
        rank = r,
        lags = #lags fit,
        k = k,
        nObs = #nObs fit,
        alpha = T.fromRealVector ([k, r], #alpha fit),
        beta = T.fromRealVector ([k, r], #beta fit),
        gamma = T.fromRealVector ([pDiff, k, k], #gamma fit),
        cov = T.fromRealVector ([k, k], #cov fit),
        logLik = #logLik fit,
        aic = #aic fit,
        bic = #bic fit
      }
    end

  fun forecastVecm {horizon, alpha = ciAlpha} (fit : vecm_fit) =
    translateBoundary (fn () =>
      let
        val () = checkAlpha ciAlpha
        val () =
          if horizon < 1 orelse horizon > #maxSamples lim then
            StatsError.fail (StatsError.InvalidConfig, "forecastVecm: invalid horizon")
          else ()
        (* Convert VECM(pDiff) to level VAR(lags):
           Pi = alpha * beta^T, A_1 = I + Pi + Gamma_1, A_l = Gamma_l - Gamma_{l-1}, A_{lags} = -Gamma_{lags-1} *)
        val k = #k fit
        val r = #rank fit
        val p = #lags fit
        val pDiff = p - 1
        val nTot = #nObs fit + p
        val alphaTen = T.fromRealVector ([k, r], #alpha fit)
        val betaTen = T.fromRealVector ([k, r], #beta fit)
        val piMat = T.toRealVector (B.matmul (alphaTen, T.transpose betaTen))
        fun getG (l, i, j) = RealVector.sub (#gamma fit, l * k * k + i * k + j)
        val varCoefs = RealVector.tabulate (p * k * k, fn idx =>
          let
            val l = idx div (k * k) (* 0 .. p-1 *)
            val rem = idx mod (k * k)
            val i = rem div k
            val j = rem mod k
          in
            if p = 1 then
              (if i = j then 1.0 else 0.0) + RealVector.sub (piMat, i * k + j)
            else if l = 0 then
              (if i = j then 1.0 else 0.0) + RealVector.sub (piMat, i * k + j) + getG (0, i, j)
            else if l < pDiff then
              getG (l, i, j) - getG (l - 1, i, j)
            else
              ~(getG (pDiff - 1, i, j))
          end)
        val yHist = RealArray.array ((p + horizon) * k, 0.0)
        fun cpH (l, j) =
          if l >= p then ()
          else if j >= k then cpH (l + 1, 0)
          else (
            RealArray.update (yHist, l * k + j, RealVector.sub (#y fit, (nTot - p + l) * k + j));
            cpH (l, j + 1)
          )
        val () = cpH (0, 0)
        fun fcStep h =
          if h >= horizon then ()
          else
            let
              val tIdx = p + h
              val tOrig = nTot + h + 1
              fun doVar i =
                if i >= k then ()
                else
                  let
                    val b0 = case #constVec fit of SOME cv => RealVector.sub (cv, i) | NONE => 0.0
                    val b1 = case #trendVec fit of SOME tv => b0 + RealVector.sub (tv, i) * Real.fromInt tOrig | NONE => b0
                    fun sumL (l, acc) =
                      if l >= p then acc
                      else
                        let
                          val aOff = l * k * k + i * k
                          val yOff = (tIdx - l - 1) * k
                          fun sumJ (j, s) =
                            if j >= k then s
                            else sumJ (j + 1, s + RealVector.sub (varCoefs, aOff + j) * RealArray.sub (yHist, yOff + j))
                        in sumL (l + 1, acc + sumJ (0, 0.0)) end
                  in
                    RealArray.update (yHist, tIdx * k + i, sumL (0, b1));
                    doVar (i + 1)
                  end
            in doVar 0; fcStep (h + 1) end
        val () = fcStep 0
        val meanVec = RealVector.tabulate (horizon * k, fn idx => RealArray.sub (yHist, p * k + idx))
        val phiMats = computeVarMaMats (varCoefs, p, k, horizon - 1)
        val sigTen = T.fromRealVector ([k, k], #cov fit)
        val mseCur = ref (T.zeros D.f64 [k, k])
        val seArr = RealArray.array (horizon * k, 0.0)
        fun compSe h =
          if h >= horizon then ()
          else
            let
              val phiH = T.fromRealVector ([k, k], Vector.sub (phiMats, h))
              val () = mseCur := T.add (!mseCur, B.matmul (B.matmul (phiH, sigTen), T.transpose phiH))
              val mv = T.toRealVector (!mseCur)
              fun putI i =
                if i >= k then ()
                else (RealArray.update (seArr, h * k + i, Math.sqrt (Real.max (0.0, RealVector.sub (mv, i * k + i)))); putI (i + 1))
            in putI 0; compSe (h + 1) end
        val () = compSe 0
        val seVec = RealArray.vector seArr
        val z = Dist.quantile stdNormal (1.0 - 0.5 * ciAlpha)
        val loVec = RealVector.tabulate (horizon * k, fn i => RealVector.sub (meanVec, i) - z * RealVector.sub (seVec, i))
        val hiVec = RealVector.tabulate (horizon * k, fn i => RealVector.sub (meanVec, i) + z * RealVector.sub (seVec, i))
      in
        {
          mean = T.fromRealVector ([horizon, k], meanVec),
          se = T.fromRealVector ([horizon, k], seVec),
          ciLo = T.fromRealVector ([horizon, k], loVec),
          ciHi = T.fromRealVector ([horizon, k], hiVec)
        }
      end)

  (* ---- Section 4: Volatility Econometrics (ARCH-LM, GARCH, EGARCH, GJR, APARCH, DCC) ---- *)

  fun archLmTest {lags} resid =
    translateBoundary (fn () =>
      let
        val (n, rVec) = checkSeries1D ("archLmTest", 3, resid)
        val () =
          if lags < 1 orelse lags > #maxLag lim then
            StatsError.fail (StatsError.InvalidConfig, "archLmTest: invalid lags")
          else if n - lags <= lags + 2 then
            StatsError.fail (StatsError.InsufficientData, "archLmTest: insufficient observations")
          else ()
        val rows = n - lags
        val cols = 1 + lags
        val e2 = RealVector.map (fn x => x * x) rVec
        val xArr = RealArray.array (rows * cols, 0.0)
        val yArr = RealArray.array (rows, 0.0)
        fun fill r =
          if r >= rows then ()
          else
            let
              val t = r + lags
              val () = RealArray.update (yArr, r, RealVector.sub (e2, t))
              val () = RealArray.update (xArr, r * cols, 1.0)
              fun fillL j =
                if j > lags then ()
                else (
                  RealArray.update (xArr, r * cols + j, RealVector.sub (e2, t - j));
                  fillL (j + 1)
                )
            in fillL 1; fill (r + 1) end
        val () = fill 0
        val (_, auxResid, rss) =
          lstsqSafe (T.fromRealVector ([rows, cols], RealArray.vector xArr),
                     T.fromRealVector ([rows], RealArray.vector yArr))
        val yOut = RealArray.vector yArr
        val yMean = meanVec yOut
        val tss = RealVector.foldl (fn (v, acc) => let val d = v - yMean in acc + d * d end) 0.0 yOut
        val r2 = if tss <= 1.0e~300 then 0.0 else Real.max (0.0, Real.min (1.0, 1.0 - rss / tss))
        val stat = Real.fromInt rows * r2
        val pVal = Dist.sf (Dist.ChiSquare {df = Real.fromInt lags}) stat
        val _ = auxResid
      in
        {stat = stat, df = lags, pValue = pVal}
      end)

  (* Expected |Z| under unit-variance GARCH innovation distribution (needed for EGARCH) *)
  fun expectedAbsZ (dist : garch_dist, nu : real, lam : real) : real =
    case dist of
      InnovNormal => Math.sqrt (2.0 / pi)
    | InnovStudentT =>
        let val c = Math.exp (Special.lgamma (0.5 * (nu + 1.0)) - Special.lgamma (0.5 * nu)) / Math.sqrt (pi * (nu - 2.0))
        in 2.0 * c * (nu - 2.0) / (nu - 1.0) end
    | InnovSkewT =>
        let
          val l = Real.abs lam
          val c = Math.exp (Special.lgamma (0.5 * (nu + 1.0)) - Special.lgamma (0.5 * nu)) / Math.sqrt (pi * (nu - 2.0))
          val m1Half = c * ((nu - 2.0) / (nu - 1.0))
          val aPos = 4.0 * l * m1Half
          val b = Math.sqrt (Real.max (1.0e~12, 1.0 + 3.0 * l * l - aPos * aPos))
          val u0 = aPos / (1.0 + l)
          val i1 = m1Half * Math.pow (1.0 + (u0 * u0) / (nu - 2.0), ~0.5 * (nu - 1.0))
          val sfTail = Dist.sf (Dist.StudentT {df = nu}) (u0 * Math.sqrt (nu / (nu - 2.0)))
        in
          2.0 * (1.0 + l) / b * ((1.0 + l) * i1 - aPos * sfTail)
        end
    | InnovGed =>
        let
          val lg = Math.sqrt (Math.pow (2.0, ~2.0 / nu) * Math.exp (Special.lgamma (1.0 / nu) - Special.lgamma (3.0 / nu)))
        in lg * Math.pow (2.0, 1.0 / nu) * Math.exp (Special.lgamma (2.0 / nu) - Special.lgamma (1.0 / nu)) end

  fun innovLogPdf (dist : garch_dist, z : real, nu : real, lam : real) : real =
    case dist of
      InnovNormal => ~0.5 * (lnTwoPi + z * z)
    | InnovStudentT =>
        let
          val cLog = Special.lgamma (0.5 * (nu + 1.0)) - Special.lgamma (0.5 * nu) - 0.5 * Math.ln (pi * (nu - 2.0))
        in
          cLog - 0.5 * (nu + 1.0) * Special.log1p ((z * z) / (nu - 2.0))
        end
    | InnovSkewT =>
        let
          val cLog = Special.lgamma (0.5 * (nu + 1.0)) - Special.lgamma (0.5 * nu) - 0.5 * Math.ln (pi * (nu - 2.0))
          val c = Math.exp cLog
          val a = 4.0 * lam * c * ((nu - 2.0) / (nu - 1.0))
          val b = Math.sqrt (Real.max (1.0e~12, 1.0 + 3.0 * lam * lam - a * a))
          val bzPa = b * z + a
          val s = if bzPa < 0.0 then 1.0 - lam else 1.0 + lam
          val u = bzPa / s
        in
          Math.ln b + cLog - 0.5 * (nu + 1.0) * Special.log1p ((u * u) / (nu - 2.0))
        end
    | InnovGed =>
        let
          val lg = Math.sqrt (Math.pow (2.0, ~2.0 / nu) * Math.exp (Special.lgamma (1.0 / nu) - Special.lgamma (3.0 / nu)))
          val cLog = Math.ln nu - Math.ln lg - (1.0 + 1.0 / nu) * Math.ln 2.0 - Special.lgamma (1.0 / nu)
        in
          cLog - 0.5 * Math.pow (Real.abs (z / lg), nu)
        end

  (* Exact APARCH moment E[(|Z| - gamma * Z)^delta] under unit-variance innovation distribution *)
  fun aparchKappa (dist : garch_dist, delta : real, gamma : real, nu : real, lam : real) : real =
    let
      val symFac = 0.5 * (Math.pow (Real.max (0.0, 1.0 - gamma), delta) +
                          Math.pow (Real.max (0.0, 1.0 + gamma), delta))
      fun quadKappa () =
        let
          val nPts = 120
          val uLo = ~3.5
          val uHi = 3.5
          val du = (uHi - uLo) / Real.fromInt nPts
          fun loop (i, acc) =
            if i >= nPts then acc
            else
              let
                val u = uLo + (Real.fromInt i + 0.5) * du
                val z = 4.0 * Math.sinh u
                val dz = 4.0 * Math.cosh u * du
                val base = Real.max (0.0, Real.abs z - gamma * z)
                val v = Math.pow (base, delta)
                val p = Math.exp (innovLogPdf (dist, z, nu, lam))
              in
                loop (i + 1, acc + v * p * dz)
              end
        in
          Real.max (1.0e~12, loop (0, 0.0))
        end
    in
      case dist of
        InnovNormal =>
          symFac * Math.exp (0.5 * delta * Math.ln 2.0 + Special.lgamma (0.5 * (delta + 1.0)) - 0.5 * Math.ln pi)
      | InnovStudentT =>
          if delta < nu - 1.0e~4 then
            symFac * Math.exp (0.5 * delta * Math.ln (nu - 2.0)
                               + Special.lgamma (0.5 * (delta + 1.0))
                               + Special.lgamma (0.5 * (nu - delta))
                               - 0.5 * Math.ln pi - Special.lgamma (0.5 * nu))
          else quadKappa ()
      | InnovGed =>
          let
            val lg = Math.sqrt (Math.pow (2.0, ~2.0 / nu) * Math.exp (Special.lgamma (1.0 / nu) - Special.lgamma (3.0 / nu)))
          in
            symFac * Math.exp (delta * Math.ln lg + (delta / nu) * Math.ln 2.0
                               + Special.lgamma ((delta + 1.0) / nu) - Special.lgamma (1.0 / nu))
          end
      | InnovSkewT => quadKappa ()
    end

  fun fitGarch {model, dist, p, q, meanOrder, includeMean} y =
    translateBoundary (fn () =>
      let
        val (n, yVec) = checkSeries1D ("fitGarch", 10, y)
        val () =
          if p < 0 orelse q < 1 orelse (p = 0 andalso q = 0) orelse meanOrder < 0 then
            StatsError.fail (StatsError.InvalidConfig, "fitGarch: require q >= 1, p >= 0, meanOrder >= 0")
          else if p > 10 orelse q > 10 orelse meanOrder > 20 then
            StatsError.fail (StatsError.LimitExceeded, "fitGarch: GARCH/AR order exceeds limit")
          else if n <= Int.max (p, Int.max (q, meanOrder)) + 5 then
            StatsError.fail (StatsError.InsufficientData, "fitGarch: insufficient observations")
          else ()
        val yVar0 = varVec (yVec, 1)
        val () =
          if yVar0 <= 1.0e~24 then
            StatsError.fail (StatsError.InvalidInput, "fitGarch: series has zero variance")
          else ()

        (* Initialize mean equation by OLS *)
        val (muInit, arInit) =
          if not includeMean andalso meanOrder = 0 then (0.0, RealVector.tabulate (0, fn _ => 0.0))
          else
            let
              val rows = n - meanOrder
              val cols = (if includeMean then 1 else 0) + meanOrder
              val xArr = RealArray.array (rows * cols, 0.0)
              val yyArr = RealArray.array (rows, 0.0)
              fun fill r =
                if r >= rows then ()
                else
                  let
                    val t = r + meanOrder
                    val () = RealArray.update (yyArr, r, RealVector.sub (yVec, t))
                    val cOff = if includeMean then (RealArray.update (xArr, r * cols, 1.0); 1) else 0
                    fun fillL j =
                      if j >= meanOrder then ()
                      else (
                        RealArray.update (xArr, r * cols + cOff + j, RealVector.sub (yVec, t - j - 1));
                        fillL (j + 1)
                      )
                  in fillL 0; fill (r + 1) end
              val () = fill 0
              val (beta, _, _) =
                lstsqSafe (T.fromRealVector ([rows, cols], RealArray.vector xArr),
                           T.fromRealVector ([rows], RealArray.vector yyArr))
              val m0 = if includeMean then RealVector.sub (beta, 0) else 0.0
              val a0 = RealVector.tabulate (meanOrder, fn j => RealVector.sub (beta, (if includeMean then 1 else 0) + j))
            in (m0, a0) end

        val nMean = (if includeMean then 1 else 0) + meanOrder
        val nGamma =
          case model of
            Garch => 0
          | GjrGarch => q
          | Egarch => q
          | Aparch => q
        val nDelta = case model of Aparch => 1 | _ => 0
        val nDist =
          case dist of
            InnovNormal => 0
          | InnovStudentT => 1
          | InnovSkewT => 2
          | InnovGed => 1
        val nVol = 1 + q + nGamma + p + nDelta
        val nTotal = nMean + nVol + nDist

        (* Evaluate per-observation log-likelihoods in constrained parameters *)
        fun evalGarchConstrained (mu : real, ar : RealVector.vector, omega : real,
                                  alpha : RealVector.vector, gamma : RealVector.vector,
                                  beta : RealVector.vector, delta : real,
                                  nu : real, lam : real)
            : {llTerms : RealVector.vector, totalLl : real, sigmas : RealVector.vector,
               eps : RealVector.vector, zVec : RealVector.vector} =
          let
            val epsArr = RealArray.array (n, 0.0)
            fun compEps t =
              if t >= n then ()
              else
                let
                  fun sumAr (j, acc) =
                    if j >= meanOrder orelse t - j - 1 < 0 then acc
                    else sumAr (j + 1, acc + RealVector.sub (ar, j) * RealVector.sub (yVec, t - j - 1))
                  val e = RealVector.sub (yVec, t) - mu - sumAr (0, 0.0)
                in RealArray.update (epsArr, t, e); compEps (t + 1) end
            val () = compEps 0
            val epsVec = RealArray.vector epsArr
            val e0Var = varVec (epsVec, 0)
            val varFloor = Real.max (1.0e~300, 1.0e~24 * yVar0)
            val initVar = Real.max (varFloor, e0Var)
            val hArr = RealArray.array (n, initVar)
            val sigArr = RealArray.array (n, Math.sqrt initVar)
            val zArr = RealArray.array (n, 0.0)
            val llArr = RealArray.array (n, 0.0)
            val logHInit = Math.ln initVar
            val eAbsZ = if model = Egarch then expectedAbsZ (dist, nu, lam) else 0.0
            val aparchKaps =
              if model = Aparch then
                RealVector.tabulate (q, fn i => aparchKappa (dist, delta, RealVector.sub (gamma, i), nu, lam))
              else RealVector.tabulate (0, fn _ => 1.0)

            fun step (t, llAcc) =
              if t >= n then llAcc
              else
                let
                  val ht =
                    case model of
                      Garch =>
                        let
                          fun sA (i, acc) =
                            if i >= q then acc
                            else
                              let val e2 = if t - i - 1 >= 0 then let val e = RealVector.sub (epsVec, t - i - 1) in e * e end else initVar
                              in sA (i + 1, acc + RealVector.sub (alpha, i) * e2) end
                          fun sB (j, acc) =
                            if j >= p then acc
                            else
                              let val hPrev = if t - j - 1 >= 0 then RealArray.sub (hArr, t - j - 1) else initVar
                              in sB (j + 1, acc + RealVector.sub (beta, j) * hPrev) end
                        in Real.max (varFloor, omega + sA (0, 0.0) + sB (0, 0.0)) end
                    | GjrGarch =>
                        let
                          fun sA (i, acc) =
                            if i >= q then acc
                            else
                              let
                                val term =
                                  if t - i - 1 >= 0 then
                                    let
                                      val e = RealVector.sub (epsVec, t - i - 1)
                                      val ind = if e < 0.0 then 1.0 else 0.0
                                    in (RealVector.sub (alpha, i) + ind * RealVector.sub (gamma, i)) * e * e end
                                  else
                                    (RealVector.sub (alpha, i) + 0.5 * RealVector.sub (gamma, i)) * initVar
                              in sA (i + 1, acc + term) end
                          fun sB (j, acc) =
                            if j >= p then acc
                            else
                              let val hPrev = if t - j - 1 >= 0 then RealArray.sub (hArr, t - j - 1) else initVar
                              in sB (j + 1, acc + RealVector.sub (beta, j) * hPrev) end
                        in Real.max (varFloor, omega + sA (0, 0.0) + sB (0, 0.0)) end
                    | Egarch =>
                        let
                          fun sA (i, acc) =
                            if i >= q then acc
                            else
                              let
                                val zPrev = if t - i - 1 >= 0 then RealArray.sub (zArr, t - i - 1) else 0.0
                                val term = RealVector.sub (alpha, i) * (Real.abs zPrev - eAbsZ) +
                                           RealVector.sub (gamma, i) * zPrev
                              in sA (i + 1, acc + term) end
                          fun sB (j, acc) =
                            if j >= p then acc
                            else
                              let val lhPrev = if t - j - 1 >= 0 then Math.ln (RealArray.sub (hArr, t - j - 1)) else logHInit
                              in sB (j + 1, acc + RealVector.sub (beta, j) * lhPrev) end
                          val logH = Real.max (~60.0, Real.min (60.0, omega + sA (0, 0.0) + sB (0, 0.0)))
                        in Math.exp logH end
                    | Aparch =>
                        let
                          val hDelInit = Math.pow (initVar, 0.5 * delta)
                          val hDelFloor = Math.pow (varFloor, 0.5 * delta)
                          val epsFloor = Math.sqrt varFloor
                          fun sA (i, acc) =
                            if i >= q then acc
                            else
                              let
                                val term =
                                  if t - i - 1 >= 0 then
                                    let
                                      val e = RealVector.sub (epsVec, t - i - 1)
                                      val g = RealVector.sub (gamma, i)
                                    in RealVector.sub (alpha, i) * Math.pow (Real.max (epsFloor, Real.abs e - g * e), delta) end
                                  else RealVector.sub (alpha, i) * RealVector.sub (aparchKaps, i) * hDelInit
                              in sA (i + 1, acc + term) end
                          fun sB (j, acc) =
                            if j >= p then acc
                            else
                              let
                                val hPrevD = if t - j - 1 >= 0 then Math.pow (RealArray.sub (hArr, t - j - 1), 0.5 * delta) else hDelInit
                              in sB (j + 1, acc + RealVector.sub (beta, j) * hPrevD) end
                          val hDelta = Real.max (hDelFloor, omega + sA (0, 0.0) + sB (0, 0.0))
                        in Math.pow (hDelta, 2.0 / delta) end
                  val sigV = Math.sqrt ht
                  val zt = RealVector.sub (epsVec, t) / sigV
                  val llt = innovLogPdf (dist, zt, nu, lam) - 0.5 * Math.ln ht
                in
                  RealArray.update (hArr, t, ht);
                  RealArray.update (sigArr, t, sigV);
                  RealArray.update (zArr, t, zt);
                  RealArray.update (llArr, t, llt);
                  step (t + 1, llAcc + llt)
                end
            val totLl = step (0, 0.0)
          in
            {
              llTerms = RealArray.vector llArr,
              totalLl = totLl,
              sigmas = RealArray.vector sigArr,
              eps = epsVec,
              zVec = RealArray.vector zArr
            }
          end

        (* Softmax / stick-breaking unconstrained <-> constrained GARCH transform *)
        fun unpackUnconstrained (u : RealVector.vector) =
          let
            val distOff = nMean + nVol
            val (nu, lam) =
              case dist of
                InnovNormal => (100.0, 0.0)
              | InnovStudentT => (2.05 + 97.95 * Special.expit (RealVector.sub (u, distOff)), 0.0)
              | InnovSkewT =>
                  let val nV = 2.05 + 97.95 * Special.expit (RealVector.sub (u, distOff))
                      val lV = 0.98 * Math.tanh (RealVector.sub (u, distOff + 1))
                  in (nV, lV) end
              | InnovGed => (0.25 + 4.75 * Special.expit (RealVector.sub (u, distOff)), 0.0)
            val idx = ref 0
            fun next () = let val v = RealVector.sub (u, !idx) in idx := !idx + 1; v end
            fun take k = RealVector.tabulate (k, fn _ => next ())
            val mu = if includeMean then next () else 0.0
            val ar = take meanOrder
            val (omega, alpha, gamma, beta, delta) =
              case model of
                Garch =>
                  let
                    val om = Math.exp (Real.max (~50.0, Real.min (30.0, next ())))
                    val uAB = take (q + p)
                    (* Softmax over q + p + 1 slack for sum(alpha) + sum(beta) < 0.999 *)
                    val maxU = RealVector.foldl Real.max 0.0 uAB
                    val exps = RealVector.map (fn x => Math.exp (Real.min (30.0, x - maxU))) uAB
                    val sumExp = RealVector.foldl (op +) (Math.exp (~maxU)) exps
                    val scale = 0.998 / sumExp
                    val a = RealVector.tabulate (q, fn i => RealVector.sub (exps, i) * scale)
                    val b = RealVector.tabulate (p, fn j => RealVector.sub (exps, q + j) * scale)
                  in (om, a, RealVector.tabulate (0, fn _ => 0.0), b, 2.0) end
              | GjrGarch =>
                  let
                    val om = Math.exp (Real.max (~50.0, Real.min (30.0, next ())))
                    val uA = take q
                    val uG = take q
                    val uB = take p
                    (* Stick-break total persistence sum(a + 0.5*g) + sum(b) < 0.998 *)
                    val maxU = Real.max (0.0,
                      RealVector.foldl Real.max (RealVector.foldl Real.max (RealVector.foldl Real.max ~1.0e9 uA) uG) uB)
                    val expA = RealVector.map (fn x => Math.exp (Real.min (30.0, x - maxU))) uA
                    val expG = RealVector.map (fn x => Math.exp (Real.min (30.0, x - maxU))) uG
                    val expB = RealVector.map (fn x => Math.exp (Real.min (30.0, x - maxU))) uB
                    val sumE = RealVector.foldl (op +) 0.0 expA +
                               0.5 * RealVector.foldl (op +) 0.0 expG +
                               RealVector.foldl (op +) 0.0 expB + Math.exp (~maxU)
                    val scale = 0.998 / sumE
                    val a = RealVector.map (fn e => e * scale) expA
                    val g = RealVector.map (fn e => e * scale) expG
                    val b = RealVector.map (fn e => e * scale) expB
                  in (om, a, g, b, 2.0) end
              | Egarch =>
                  let
                    val om = Real.max (~40.0, Real.min (40.0, next ()))
                    val a = take q
                    val g = take q
                    val uB = take p
                    val b =
                      if p = 0 then uB
                      else if p = 1 then RealVector.fromList [0.995 * Math.tanh (RealVector.sub (uB, 0))]
                      else RealVector.map (fn x => 0.98 * Math.tanh x / Real.fromInt p) uB
                  in (om, a, g, b, 2.0) end
              | Aparch =>
                  let
                    val om = Math.exp (Real.max (~50.0, Real.min (30.0, next ())))
                    val uA = take q
                    val uG = take q
                    val uB = take p
                    val del = 0.2 + 3.8 * Special.expit (next ())
                    val g = RealVector.map (fn x => 0.999 * Math.tanh x) uG
                    val kaps = RealVector.tabulate (q, fn i => aparchKappa (dist, del, RealVector.sub (g, i), nu, lam))
                    val maxU = Real.max (0.0,
                      RealVector.foldl Real.max (RealVector.foldl Real.max ~1.0e9 uA) uB)
                    val expA = RealVector.map (fn x => Math.exp (Real.min (30.0, x - maxU))) uA
                    val expB = RealVector.map (fn x => Math.exp (Real.min (30.0, x - maxU))) uB
                    val sumAK =
                      let fun s (i, acc) = if i >= q then acc else s (i + 1, acc + RealVector.sub (expA, i) * RealVector.sub (kaps, i))
                      in s (0, 0.0) end
                    val sumE = sumAK + RealVector.foldl (op +) 0.0 expB + Math.exp (~maxU)
                    val scale = 0.998 / sumE
                    val a = RealVector.map (fn e => e * scale) expA
                    val b = RealVector.map (fn e => e * scale) expB
                  in (om, a, g, b, del) end
          in
            {mu = mu, ar = ar, omega = omega, alpha = alpha, gamma = gamma,
             beta = beta, delta = delta, nu = nu, lam = lam}
          end

        val initUList =
          (if includeMean then [muInit] else []) @
          List.tabulate (meanOrder, fn i => RealVector.sub (arInit, i)) @
          (case model of
            Garch =>
              [Math.ln (Real.max (1.0e~20, 0.05 * yVar0))] @
              List.tabulate (q, fn _ => Math.ln (0.08 / Real.fromInt q) - Math.ln 0.12) @
              List.tabulate (p, fn _ => Math.ln (0.80 / Real.fromInt (Int.max (1, p))) - Math.ln 0.12)
          | GjrGarch =>
              [Math.ln (Real.max (1.0e~20, 0.05 * yVar0))] @
              List.tabulate (q, fn _ => ~0.3) @
              List.tabulate (q, fn _ => ~0.5) @
              List.tabulate (p, fn _ => 1.5)
          | Egarch =>
              [0.05 * Math.ln (Real.max (1.0e~20, yVar0))] @
              List.tabulate (q, fn _ => 0.12) @
              List.tabulate (q, fn _ => ~0.05) @
              List.tabulate (p, fn _ => 1.5)
          | Aparch =>
              [Math.ln (Real.max (1.0e~20, 0.05 * yVar0))] @
              List.tabulate (q, fn _ => ~0.3) @
              List.tabulate (q, fn _ => 0.2) @
              List.tabulate (p, fn _ => 1.5) @
              [0.0]) @
          (case dist of
            InnovNormal => []
          | InnovStudentT => [~2.5] (* nu ~ 9 *)
          | InnovSkewT => [~2.5, 0.0]
          | InnovGed => [~0.6])

        fun objU uTen =
          let
            val p0 = unpackUnconstrained (T.toRealVector uTen)
            val res = evalGarchConstrained (#mu p0, #ar p0, #omega p0, #alpha p0,
                        #gamma p0, #beta p0, #delta p0, #nu p0, #lam p0)
          in ~(#totalLl res) end
          handle _ => 1.0e50

        fun gradU uTen =
          let
            val x = T.toRealVector uTen
            val arr = RealArray.array (nTotal, 0.0)
            fun loop i =
              if i >= nTotal then ()
              else
                let
                  val xi = RealVector.sub (x, i)
                  val h = 1.0e~5 * Real.max (1.0, Real.abs xi)
                  val xp = RealVector.tabulate (nTotal, fn j => if j = i then xi + h else RealVector.sub (x, j))
                  val xm = RealVector.tabulate (nTotal, fn j => if j = i then xi - h else RealVector.sub (x, j))
                in
                  RealArray.update (arr, i, (objU (T.fromRealVector ([nTotal], xp)) -
                                             objU (T.fromRealVector ([nTotal], xm))) / (2.0 * h));
                  loop (i + 1)
                end
            val () = loop 0
          in T.fromRealVector ([nTotal], RealArray.vector arr) end

        val r1 =
          TensorOptimize.lbfgs {
            objective = objU,
            grad = gradU,
            initial = T.fromRealVector ([nTotal], RealVector.fromList initUList),
            historySize = 12,
            gradTol = 1.0e~6,
            stepTol = 1.0e~9,
            maxIter = 250
          }
        val (uBest, converged) =
          if #converged r1 then (T.toRealVector (#params r1), true)
          else
            let
              val r2 = Optimize.nelderMead {
                objective = fn v => objU (T.fromRealVector ([nTotal], v)),
                initial = T.toRealVector (#params r1),
                step = RealVector.tabulate (nTotal, fn _ => 0.1),
                tol = 1.0e~7,
                maxIter = 500
              }
            in
              if #objective r2 < #objective r1 then (#params r2, #converged r2)
              else (T.toRealVector (#params r1), #converged r1)
            end

        val pOpt = unpackUnconstrained uBest
        val finalEval = evalGarchConstrained (#mu pOpt, #ar pOpt, #omega pOpt, #alpha pOpt,
                          #gamma pOpt, #beta pOpt, #delta pOpt, #nu pOpt, #lam pOpt)

        (* Constrained parameter names and values *)
        val paramNames = Vector.fromList (
          (if includeMean then ["mu"] else []) @
          List.tabulate (meanOrder, fn i => "ar.L" ^ Int.toString (i + 1)) @
          ["omega"] @
          List.tabulate (q, fn i => "alpha" ^ Int.toString (i + 1)) @
          List.tabulate (nGamma, fn i => "gamma" ^ Int.toString (i + 1)) @
          List.tabulate (p, fn i => "beta" ^ Int.toString (i + 1)) @
          (if model = Aparch then ["delta"] else []) @
          (case dist of
            InnovNormal => []
          | InnovStudentT => ["nu"]
          | InnovSkewT => ["nu", "lambda"]
          | InnovGed => ["nu"]))

        val paramVals = RealVector.fromList (
          (if includeMean then [#mu pOpt] else []) @
          List.tabulate (meanOrder, fn i => RealVector.sub (#ar pOpt, i)) @
          [#omega pOpt] @
          List.tabulate (q, fn i => RealVector.sub (#alpha pOpt, i)) @
          List.tabulate (nGamma, fn i => RealVector.sub (#gamma pOpt, i)) @
          List.tabulate (p, fn i => RealVector.sub (#beta pOpt, i)) @
          (if model = Aparch then [#delta pOpt] else []) @
          (case dist of
            InnovNormal => []
          | InnovStudentT => [#nu pOpt]
          | InnovSkewT => [#nu pOpt, #lam pOpt]
          | InnovGed => [#nu pOpt]))

        fun evalConstrainedVec (pv : RealVector.vector) =
          let
            val idx = ref 0
            fun next () = let val v = RealVector.sub (pv, !idx) in idx := !idx + 1; v end
            fun take k = RealVector.tabulate (k, fn _ => next ())
            val mu = if includeMean then next () else 0.0
            val ar = take meanOrder
            val om = next ()
            val a = take q
            val g = take nGamma
            val b = take p
            val del = if model = Aparch then next () else 2.0
            val (nu, lam) =
              case dist of
                InnovNormal => (100.0, 0.0)
              | InnovStudentT => (Real.max (2.01, next ()), 0.0)
              | InnovSkewT => (Real.max (2.01, next ()), Real.max (~0.99, Real.min (0.99, next ())))
              | InnovGed => (Real.max (0.1, next ()), 0.0)
          in
            evalGarchConstrained (mu, ar, om, a, g, b, del, nu, lam)
          end

        (* Bollerslev-Wooldridge (1992) QML Sandwich SEs: H^{-1} (G^T G) H^{-1} *)
        val (hessSe, qmlSe) =
          let
            val k = RealVector.length paramVals
            val f0 = ~(#totalLl finalEval)
            val hStep = RealVector.tabulate (k, fn i =>
              let val vi = RealVector.sub (paramVals, i)
              in if Real.abs vi > 1.0e~12 then 1.0e~5 * Real.abs vi else 1.0e~7 end)
            val hessArr = RealArray.array (k * k, 0.0)
            val opgArr = RealArray.array (k * k, 0.0)
            val gradPerObs = Array.tabulate (k, fn _ => RealVector.tabulate (n, fn _ => 0.0))

            fun compScores i =
              if i >= k then ()
              else
                let
                  val hi = RealVector.sub (hStep, i)
                  val vp = RealVector.tabulate (k, fn j => if j = i then RealVector.sub (paramVals, j) + hi else RealVector.sub (paramVals, j))
                  val vm = RealVector.tabulate (k, fn j => if j = i then RealVector.sub (paramVals, j) - hi else RealVector.sub (paramVals, j))
                  val llP = #llTerms (evalConstrainedVec vp)
                  val llM = #llTerms (evalConstrainedVec vm)
                  val gCol = RealVector.tabulate (n, fn t =>
                    (RealVector.sub (llP, t) - RealVector.sub (llM, t)) / (2.0 * hi))
                in
                  Array.update (gradPerObs, i, gCol);
                  compScores (i + 1)
                end
            val () = compScores 0

            fun fillOpg (i, j) =
              if i >= k then ()
              else if j > i then fillOpg (i + 1, 0)
              else
                let
                  val gi = Array.sub (gradPerObs, i)
                  val gj = Array.sub (gradPerObs, j)
                  val s = dotSub (gi, 0, gj, 0, n)
                in
                  RealArray.update (opgArr, i * k + j, s);
                  RealArray.update (opgArr, j * k + i, s);
                  fillOpg (i, j + 1)
                end
            val () = fillOpg (0, 0)

            fun fillHess (i, j) =
              if i >= k then ()
              else if j > i then fillHess (i + 1, 0)
              else if i = j then
                let
                  val hi = RealVector.sub (hStep, i)
                  val vp = RealVector.tabulate (k, fn m => if m = i then RealVector.sub (paramVals, m) + hi else RealVector.sub (paramVals, m))
                  val vm = RealVector.tabulate (k, fn m => if m = i then RealVector.sub (paramVals, m) - hi else RealVector.sub (paramVals, m))
                  val fp = ~(#totalLl (evalConstrainedVec vp)) handle _ => f0
                  val fm = ~(#totalLl (evalConstrainedVec vm)) handle _ => f0
                  val d2 = (fp - 2.0 * f0 + fm) / (hi * hi)
                in
                  RealArray.update (hessArr, i * k + i, d2);
                  fillHess (i, j + 1)
                end
              else
                let
                  val hi = RealVector.sub (hStep, i)
                  val hj = RealVector.sub (hStep, j)
                  fun evalAt (si, sj) =
                    let
                      val v = RealVector.tabulate (k, fn m =>
                        let val b = RealVector.sub (paramVals, m)
                        in if m = i then b + si * hi else if m = j then b + sj * hj else b end)
                    in ~(#totalLl (evalConstrainedVec v)) handle _ => f0 end
                  val d2 = (evalAt (1.0, 1.0) - evalAt (1.0, ~1.0) - evalAt (~1.0, 1.0) + evalAt (~1.0, ~1.0)) / (4.0 * hi * hj)
                in
                  RealArray.update (hessArr, i * k + j, d2);
                  RealArray.update (hessArr, j * k + i, d2);
                  fillHess (i, j + 1)
                end
            val () = fillHess (0, 0)
            val hTen = T.fromRealVector ([k, k], RealArray.vector hessArr)
            val hInv = matInvSpdOrPinv hTen
            val opgTen = T.fromRealVector ([k, k], RealArray.vector opgArr)
            val sandTen = B.matmul (B.matmul (hInv, opgTen), hInv)
            val hInvVec = T.toRealVector hInv
            val sandVec = T.toRealVector sandTen
            val hSe = RealVector.tabulate (k, fn i =>
              let val v = RealVector.sub (hInvVec, i * k + i)
              in if v > 0.0 andalso Real.isFinite v then Math.sqrt v else 0.0 end)
            val qSe = RealVector.tabulate (k, fn i =>
              let val v = RealVector.sub (sandVec, i * k + i)
              in if v > 0.0 andalso Real.isFinite v then Math.sqrt v else 0.0 end)
          in
            (hSe, qSe)
          end

        val persist =
          case model of
            Garch => RealVector.foldl (op +) 0.0 (#alpha pOpt) + RealVector.foldl (op +) 0.0 (#beta pOpt)
          | GjrGarch =>
              RealVector.foldl (op +) 0.0 (#alpha pOpt) +
              0.5 * RealVector.foldl (op +) 0.0 (#gamma pOpt) +
              RealVector.foldl (op +) 0.0 (#beta pOpt)
          | Egarch => RealVector.foldl (op +) 0.0 (#beta pOpt)
          | Aparch =>
              let
                fun sumAK (i, acc) =
                  if i >= q then acc
                  else
                    let val ki = aparchKappa (dist, #delta pOpt, RealVector.sub (#gamma pOpt, i), #nu pOpt, #lam pOpt)
                    in sumAK (i + 1, acc + RealVector.sub (#alpha pOpt, i) * ki) end
              in
                sumAK (0, 0.0) + RealVector.foldl (op +) 0.0 (#beta pOpt)
              end

        val ll = #totalLl finalEval
        val nf = Real.fromInt n
        val kf = Real.fromInt (RealVector.length paramVals)
        val aic = ~2.0 * ll + 2.0 * kf
        val bic = ~2.0 * ll + Math.ln nf * kf
      in
        {
          model = model,
          dist = dist,
          p = p,
          q = q,
          meanOrder = meanOrder,
          includeMean = includeMean,
          n = n,
          y = yVec,
          mu = #mu pOpt,
          ar = #ar pOpt,
          omega = #omega pOpt,
          alpha = #alpha pOpt,
          gamma = #gamma pOpt,
          beta = #beta pOpt,
          delta = #delta pOpt,
          shapeNu = if dist = InnovNormal then NONE else SOME (#nu pOpt),
          skewLam = if dist = InnovSkewT then SOME (#lam pOpt) else NONE,
          paramNames = paramNames,
          paramVals = paramVals,
          hessianSe = hessSe,
          qmlSe = qmlSe,
          volatility = #sigmas finalEval,
          residuals = #eps finalEval,
          stdResiduals = #zVec finalEval,
          logLik = ll,
          aic = aic,
          bic = bic,
          persistence = persist,
          converged = converged
        }
      end)

  fun garchSummary (fit : garch_fit) = {
    model = #model fit,
    dist = #dist fit,
    p = #p fit,
    q = #q fit,
    n = #n fit,
    logLik = #logLik fit,
    aic = #aic fit,
    bic = #bic fit,
    persistence = #persistence fit,
    converged = #converged fit
  }

  fun makeGarchTable (fit : garch_fit, seVec : RealVector.vector) : Regression.coef_row vector =
    let
      val k = Vector.length (#paramNames fit)
      val zCrit = 1.959963984540054
    in
      Vector.tabulate (k, fn i =>
        let
          val est = RealVector.sub (#paramVals fit, i)
          val se = RealVector.sub (seVec, i)
          val stat = if se > 0.0 then est / se else 0.0
          val pVal = if se > 0.0 then 2.0 * Dist.sf stdNormal (Real.abs stat) else 1.0
        in
          {
            name = Vector.sub (#paramNames fit, i),
            estimate = est,
            se = se,
            stat = stat,
            pValue = pVal,
            ciLo = est - zCrit * se,
            ciHi = est + zCrit * se,
            aliased = false
          }
        end)
    end

  fun garchCoefTable (fit : garch_fit) = makeGarchTable (fit, #hessianSe fit)
  fun garchQmlCoefTable (fit : garch_fit) = makeGarchTable (fit, #qmlSe fit)
  fun garchVolatility (fit : garch_fit) = T.fromRealVector ([#n fit], #volatility fit)
  fun garchResiduals (fit : garch_fit) = T.fromRealVector ([#n fit], #residuals fit)
  fun garchStdResiduals (fit : garch_fit) = T.fromRealVector ([#n fit], #stdResiduals fit)

  fun forecastGarch {horizon} (fit : garch_fit) =
    translateBoundary (fn () =>
      let
        val () =
          if horizon < 1 orelse horizon > #maxSamples lim then
            StatsError.fail (StatsError.InvalidConfig, "forecastGarch: invalid horizon")
          else ()
        val n = #n fit
        val p = #p fit
        val q = #q fit
        val mo = #meanOrder fit
        val yArr = RealArray.array (n + horizon, 0.0)
        val eArr = RealArray.array (n + horizon, 0.0)
        val hArr = RealArray.array (n + horizon, 0.0)
        fun cp t =
          if t >= n then ()
          else
            let val sigV = RealVector.sub (#volatility fit, t)
            in
              RealArray.update (yArr, t, RealVector.sub (#y fit, t));
              RealArray.update (eArr, t, RealVector.sub (#residuals fit, t));
              RealArray.update (hArr, t, sigV * sigV);
              cp (t + 1)
            end
        val () = cp 0
        fun fcMean h =
          if h >= horizon then ()
          else
            let
              val t = n + h
              fun sumAr (j, acc) =
                if j >= mo then acc
                else sumAr (j + 1, acc + RealVector.sub (#ar fit, j) * RealArray.sub (yArr, t - j - 1))
            in
              RealArray.update (yArr, t, #mu fit + sumAr (0, 0.0));
              fcMean (h + 1)
            end
        val () = fcMean 0
        val kappa =
          case #model fit of
            GjrGarch =>
              RealVector.tabulate (q, fn i =>
                RealVector.sub (#alpha fit, i) + 0.5 * RealVector.sub (#gamma fit, i))
          | _ => #alpha fit
        val del = #delta fit
        val omega = #omega fit
        val nuEff = Option.getOpt (#shapeNu fit, 100.0)
        val lamEff = Option.getOpt (#skewLam fit, 0.0)
        val varFloor = Real.max (1.0e~300, 1.0e~24 * RealArray.sub (hArr, n - 1))
        val hDelFloor = Math.pow (varFloor, 0.5 * del)
        val epsFloor = Math.sqrt varFloor
        val aparchKaps =
          if #model fit = Aparch then
            RealVector.tabulate (q, fn i => aparchKappa (#dist fit, del, RealVector.sub (#gamma fit, i), nuEff, lamEff))
          else RealVector.tabulate (0, fn _ => 1.0)
        fun fcVar h =
          if h >= horizon then ()
          else
            let
              val t = n + h
              val ht =
                case #model fit of
                  Egarch =>
                    let
                      (* Multi-step log-h expectation *)
                      fun sA (i, acc) =
                        if i >= q then acc
                        else if t - i - 1 < n then
                          let
                            val z = RealVector.sub (#stdResiduals fit, t - i - 1)
                            val ez = expectedAbsZ (#dist fit, nuEff, lamEff)
                          in sA (i + 1, acc + RealVector.sub (#alpha fit, i) * (Real.abs z - ez) + RealVector.sub (#gamma fit, i) * z) end
                        else acc
                      fun sB (j, acc) =
                        if j >= p then acc
                        else sB (j + 1, acc + RealVector.sub (#beta fit, j) * Math.ln (RealArray.sub (hArr, t - j - 1)))
                    in Math.exp (Real.max (~60.0, Real.min (60.0, omega + sA (0, 0.0) + sB (0, 0.0)))) end
                | Aparch =>
                    let
                      fun sA (i, acc) =
                        if i >= q then acc
                        else if t - i - 1 < n then
                          let
                            val e = RealArray.sub (eArr, t - i - 1)
                            val g = RealVector.sub (#gamma fit, i)
                          in sA (i + 1, acc + RealVector.sub (#alpha fit, i) * Math.pow (Real.max (epsFloor, Real.abs e - g * e), del)) end
                        else sA (i + 1, acc + RealVector.sub (#alpha fit, i) * RealVector.sub (aparchKaps, i) * Math.pow (RealArray.sub (hArr, t - i - 1), 0.5 * del))
                      fun sB (j, acc) =
                        if j >= p then acc
                        else sB (j + 1, acc + RealVector.sub (#beta fit, j) * Math.pow (RealArray.sub (hArr, t - j - 1), 0.5 * del))
                    in Math.pow (Real.max (hDelFloor, omega + sA (0, 0.0) + sB (0, 0.0)), 2.0 / del) end
                | _ =>
                    let
                      fun sA (i, acc) =
                        if i >= q then acc
                        else if t - i - 1 < n then
                          let
                            val e = RealArray.sub (eArr, t - i - 1)
                            val coeff =
                              case #model fit of
                                GjrGarch => RealVector.sub (#alpha fit, i) + (if e < 0.0 then RealVector.sub (#gamma fit, i) else 0.0)
                              | _ => RealVector.sub (#alpha fit, i)
                          in sA (i + 1, acc + coeff * e * e) end
                        else sA (i + 1, acc + RealVector.sub (kappa, i) * RealArray.sub (hArr, t - i - 1))
                      fun sB (j, acc) =
                        if j >= p then acc
                        else sB (j + 1, acc + RealVector.sub (#beta fit, j) * RealArray.sub (hArr, t - j - 1))
                    in Real.max (varFloor, omega + sA (0, 0.0) + sB (0, 0.0)) end
            in
              RealArray.update (hArr, t, ht);
              fcVar (h + 1)
            end
        val () = fcVar 0
        val meanVec = RealVector.tabulate (horizon, fn h => RealArray.sub (yArr, n + h))
        val varVec = RealVector.tabulate (horizon, fn h => RealArray.sub (hArr, n + h))
        val volVec = RealVector.map Math.sqrt varVec
      in
        {
          mean = T.fromRealVector ([horizon], meanVec),
          variance = T.fromRealVector ([horizon], varVec),
          volatility = T.fromRealVector ([horizon], volVec)
        }
      end)

  (* ---- Engle (2002) Two-Step DCC-GARCH ---- *)

  fun fitDccGarch {univariateModel, dist, p, q, dccA, dccB} y =
    translateBoundary (fn () =>
      let
        val (n, k, yVec) = checkSeries2D ("fitDccGarch", 10, 2, y)
        val () =
          if dccA < 1 orelse dccB < 0 orelse dccA > 5 orelse dccB > 5 then
            StatsError.fail (StatsError.InvalidConfig, "fitDccGarch: require dccA >= 1, dccB >= 0")
          else ()
        (* Step 1: Fit univariate GARCH to each column *)
        val uniFits = Vector.tabulate (k, fn c =>
          let val col = RealVector.tabulate (n, fn t => RealVector.sub (yVec, t * k + c))
          in
            fitGarch {
              model = univariateModel, dist = dist, p = p, q = q,
              meanOrder = 0, includeMean = true
            } (T.fromRealVector ([n], col))
          end)
        (* Standardized residuals matrix zMat [n, k] and unconditional Q_bar *)
        val zMat = RealVector.tabulate (n * k, fn idx =>
          let val t = idx div k val c = idx mod k
          in RealVector.sub (#stdResiduals (Vector.sub (uniFits, c)), t) end)
        val zTen = T.fromRealVector ([n, k], zMat)
        val qBarTen = T.mul (T.scalar D.f64 (1.0 / Real.fromInt n), B.matmul (T.transpose zTen, zTen))
        val qBarBase = symmetrizeMat (T.toRealVector qBarTen, k)
        (* Add tiny jitter if needed so Q_bar is strictly SPD *)
        val qBarVec = RealVector.tabulate (k * k, fn idx =>
          RealVector.sub (qBarBase, idx) + (if idx div k = idx mod k then 1.0e~6 else 0.0))

        fun unpackDcc (u : RealVector.vector) =
          let
            val maxU = Real.max (0.0, RealVector.foldl Real.max ~1.0e9 u)
            val exps = RealVector.map (fn x => Math.exp (Real.min (30.0, x - maxU))) u
            val sumE = RealVector.foldl (op +) (Math.exp (~maxU)) exps
            val scale = 0.998 / sumE
            val aVec = RealVector.tabulate (dccA, fn i => RealVector.sub (exps, i) * scale)
            val bVec = RealVector.tabulate (dccB, fn j => RealVector.sub (exps, dccA + j) * scale)
          in (aVec, bVec) end

        fun evalDcc (aVec : RealVector.vector, bVec : RealVector.vector)
            : {ll : real, corrAll : RealVector.vector, covAll : RealVector.vector,
               lastQs : RealVector.vector vector} =
          let
            val sumAB = RealVector.foldl (op +) 0.0 aVec + RealVector.foldl (op +) 0.0 bVec
            val c0 = 1.0 - sumAB
            val qHistory = Array.array (n, qBarVec)
            val corrArr = RealArray.array (n * k * k, 0.0)
            val covArr = RealArray.array (n * k * k, 0.0)
            fun step (t, llAcc) =
              if t >= n then llAcc
              else
                let
                  val qArr = RealArray.tabulate (k * k, fn idx => c0 * RealVector.sub (qBarVec, idx))
                  fun addA i =
                    if i >= dccA then ()
                    else
                      let
                        val ai = RealVector.sub (aVec, i)
                        val tIdx = t - i - 1
                      in
                        if tIdx >= 0 then
                          let
                            val zOff = tIdx * k
                            fun upd (r, c) =
                              if r >= k then ()
                              else if c >= k then upd (r + 1, 0)
                              else (
                                RealArray.update (qArr, r * k + c,
                                  RealArray.sub (qArr, r * k + c) +
                                  ai * RealVector.sub (zMat, zOff + r) * RealVector.sub (zMat, zOff + c));
                                upd (r, c + 1)
                              )
                          in upd (0, 0) end
                        else
                          let fun upd idx =
                                if idx >= k * k then ()
                                else (RealArray.update (qArr, idx, RealArray.sub (qArr, idx) + ai * RealVector.sub (qBarVec, idx)); upd (idx + 1))
                          in upd 0 end;
                        addA (i + 1)
                      end
                  fun addB j =
                    if j >= dccB then ()
                    else
                      let
                        val bj = RealVector.sub (bVec, j)
                        val qPrev = if t - j - 1 >= 0 then Array.sub (qHistory, t - j - 1) else qBarVec
                        fun upd idx =
                          if idx >= k * k then ()
                          else (RealArray.update (qArr, idx, RealArray.sub (qArr, idx) + bj * RealVector.sub (qPrev, idx)); upd (idx + 1))
                      in upd 0; addB (j + 1) end
                  val () = addA 0
                  val () = addB 0
                  val qt = symmetrizeMat (RealArray.vector qArr, k)
                  val () = Array.update (qHistory, t, qt)
                  val invSqrtDiag = RealVector.tabulate (k, fn i =>
                    1.0 / Math.sqrt (Real.max (1.0e~12, RealVector.sub (qt, i * k + i))))
                  val lChol = RealArray.array (k * k, 0.0)
                  (* Build R_t in lChol and do in-place lower Cholesky *)
                  fun fillR (r, c) =
                    if r >= k then ()
                    else if c >= k then fillR (r + 1, 0)
                    else
                      let
                        val rij =
                          if r = c then 1.0
                          else Real.max (~0.9999, Real.min (0.9999,
                                 RealVector.sub (qt, r * k + c) * RealVector.sub (invSqrtDiag, r) * RealVector.sub (invSqrtDiag, c)))
                      in
                        RealArray.update (lChol, r * k + c, rij);
                        fillR (r, c + 1)
                      end
                  val () = fillR (0, 0)
                  val off = t * k * k
                  fun storeMat (r, c) =
                    if r >= k then ()
                    else if c >= k then storeMat (r + 1, 0)
                    else
                      let
                        val rij = RealArray.sub (lChol, r * k + c)
                        val sr = RealVector.sub (#volatility (Vector.sub (uniFits, r)), t)
                        val sc = RealVector.sub (#volatility (Vector.sub (uniFits, c)), t)
                      in
                        RealArray.update (corrArr, off + r * k + c, rij);
                        RealArray.update (covArr, off + r * k + c, sr * sc * rij);
                        storeMat (r, c + 1)
                      end
                  val () = storeMat (0, 0)
                  (* In-place Cholesky of lChol *)
                  fun cholI (i, logDetAcc) =
                    if i >= k then logDetAcc
                    else
                      let
                        fun sumPrev (m, acc) =
                          if m >= i then acc
                          else let val v = RealArray.sub (lChol, i * k + m) in sumPrev (m + 1, acc + v * v) end
                        val diagVal = Real.max (1.0e~12, RealArray.sub (lChol, i * k + i) - sumPrev (0, 0.0))
                        val lii = Math.sqrt diagVal
                        val () = RealArray.update (lChol, i * k + i, lii)
                        fun updJ j =
                          if j >= k then ()
                          else
                            let
                              fun dotIJ (m, acc) =
                                if m >= i then acc
                                else dotIJ (m + 1, acc + RealArray.sub (lChol, j * k + m) * RealArray.sub (lChol, i * k + m))
                            in
                              RealArray.update (lChol, j * k + i, (RealArray.sub (lChol, j * k + i) - dotIJ (0, 0.0)) / lii);
                              RealArray.update (lChol, i * k + j, 0.0);
                              updJ (j + 1)
                            end
                      in updJ (i + 1); cholI (i + 1, logDetAcc + 2.0 * Math.ln lii) end
                  val logDetR = cholI (0, 0.0)
                  (* Forward solve L y = z_t -> z_t^T R_t^{-1} z_t = ||y||_2^2 *)
                  val ySol = RealArray.array (k, 0.0)
                  fun fwdSolve (i, quadR, quadI) =
                    if i >= k then (quadR, quadI)
                    else
                      let
                        val zi = RealVector.sub (zMat, t * k + i)
                        fun sumL (m, acc) =
                          if m >= i then acc
                          else sumL (m + 1, acc + RealArray.sub (lChol, i * k + m) * RealArray.sub (ySol, m))
                        val yi = (zi - sumL (0, 0.0)) / RealArray.sub (lChol, i * k + i)
                      in
                        RealArray.update (ySol, i, yi);
                        fwdSolve (i + 1, quadR + yi * yi, quadI + zi * zi)
                      end
                  val (quadR, quadI) = fwdSolve (0, 0.0, 0.0)
                  val llT = ~0.5 * (logDetR + quadR - quadI)
                in
                  step (t + 1, llAcc + llT)
                end
            val totDccLl = step (0, 0.0)
          in
            {
              ll = totDccLl,
              corrAll = RealArray.vector corrArr,
              covAll = RealArray.vector covArr,
              lastQs = Vector.tabulate (Int.min (n, Int.max (1, Int.max (dccA, dccB))),
                fn idx => Array.sub (qHistory, n - 1 - idx))
            }
          end

        val m = dccA + dccB
        val initU = RealVector.fromList (
          List.tabulate (dccA, fn _ => ~1.5) @
          List.tabulate (dccB, fn _ => 1.5))
        fun objU uTen =
          let val (a, b) = unpackDcc (T.toRealVector uTen)
          in ~(#ll (evalDcc (a, b))) end
          handle _ => 1.0e50
        fun gradU uTen =
          let
            val x = T.toRealVector uTen
            val arr = RealArray.array (m, 0.0)
            fun loop i =
              if i >= m then ()
              else
                let
                  val xi = RealVector.sub (x, i)
                  val h = 1.0e~5 * Real.max (1.0, Real.abs xi)
                  val xp = RealVector.tabulate (m, fn j => if j = i then xi + h else RealVector.sub (x, j))
                  val xm = RealVector.tabulate (m, fn j => if j = i then xi - h else RealVector.sub (x, j))
                in
                  RealArray.update (arr, i, (objU (T.fromRealVector ([m], xp)) -
                                             objU (T.fromRealVector ([m], xm))) / (2.0 * h));
                  loop (i + 1)
                end
            val () = loop 0
          in T.fromRealVector ([m], RealArray.vector arr) end
        val opt = TensorOptimize.lbfgs {
          objective = objU, grad = gradU,
          initial = T.fromRealVector ([m], initU),
          historySize = 8, gradTol = 1.0e~6, stepTol = 1.0e~9, maxIter = 150
        }
        val (aOpt, bOpt) = unpackDcc (T.toRealVector (#params opt))
        val res = evalDcc (aOpt, bOpt)
        val uniLlSum = Vector.foldl (fn (f, acc) => acc + #logLik f) 0.0 uniFits
        val totalLl = uniLlSum + #ll res
        val uniK = Vector.foldl (fn (f, acc) => acc + RealVector.length (#paramVals f)) 0 uniFits
        val kTot = Real.fromInt (uniK + m)
        val nf = Real.fromInt n
        val aic = ~2.0 * totalLl + 2.0 * kTot
        val bic = ~2.0 * totalLl + Math.ln nf * kTot
        val maxLagZ = Int.max (dccA, dccB)
        val lastZ = Vector.tabulate (Int.min (n, maxLagZ), fn idx =>
          let val t = n - 1 - idx
          in RealVector.tabulate (k, fn c => RealVector.sub (zMat, t * k + c)) end)
      in
        {
          k = k,
          n = n,
          dccA = dccA,
          dccB = dccB,
          univariateFits = uniFits,
          dccAlpha = aOpt,
          dccBeta = bOpt,
          qBar = qBarVec,
          correlations = #corrAll res,
          covariances = #covAll res,
          lastQs = #lastQs res,
          lastZ = lastZ,
          logLik = totalLl,
          aic = aic,
          bic = bic,
          converged = #converged opt
        }
      end)

  fun dccSummary (fit : dcc_garch_fit) = {
    k = #k fit,
    n = #n fit,
    dccAlpha = T.fromRealVector ([#dccA fit], #dccAlpha fit),
    dccBeta = T.fromRealVector ([#dccB fit], #dccBeta fit),
    logLik = #logLik fit,
    aic = #aic fit,
    bic = #bic fit,
    converged = #converged fit
  }

  fun dccCorrelations (fit : dcc_garch_fit) =
    T.fromRealVector ([#n fit, #k fit, #k fit], #correlations fit)

  fun dccCovariances (fit : dcc_garch_fit) =
    T.fromRealVector ([#n fit, #k fit, #k fit], #covariances fit)

  fun forecastDccGarch {horizon} (fit : dcc_garch_fit) =
    translateBoundary (fn () =>
      let
        val () =
          if horizon < 1 orelse horizon > #maxSamples lim then
            StatsError.fail (StatsError.InvalidConfig, "forecastDccGarch: invalid horizon")
          else ()
        val k = #k fit
        val uniVols = Vector.tabulate (k, fn c =>
          T.toRealVector (#volatility (forecastGarch {horizon = horizon} (Vector.sub (#univariateFits fit, c)))))
        val aVec = #dccAlpha fit
        val bVec = #dccBeta fit
        val sumAB = RealVector.foldl (op +) 0.0 aVec + RealVector.foldl (op +) 0.0 bVec
        val c0 = 1.0 - sumAB
        val qBar = #qBar fit
        val lastQs = #lastQs fit
        fun getPastQ (lagFromEnd : int) : RealVector.vector =
          if lagFromEnd >= 0 andalso lagFromEnd < Vector.length lastQs then
            Vector.sub (lastQs, lagFromEnd)
          else qBar
        val qHist = Array.array (horizon, qBar)
        val corrOut = RealArray.array (horizon * k * k, 0.0)
        val covOut = RealArray.array (horizon * k * k, 0.0)
        fun step h =
          if h >= horizon then ()
          else
            let
              val qArr = RealArray.tabulate (k * k, fn idx => c0 * RealVector.sub (qBar, idx))
              fun addA i =
                if i >= #dccA fit then ()
                else
                  let
                    val ai = RealVector.sub (aVec, i)
                    val lagFromEnd = i - h
                  in
                    if lagFromEnd >= 0 andalso lagFromEnd < Vector.length (#lastZ fit) then
                      let
                        val z = Vector.sub (#lastZ fit, lagFromEnd)
                        fun upd (r, c) =
                          if r >= k then ()
                          else if c >= k then upd (r + 1, 0)
                          else (
                            RealArray.update (qArr, r * k + c,
                              RealArray.sub (qArr, r * k + c) + ai * RealVector.sub (z, r) * RealVector.sub (z, c));
                            upd (r, c + 1)
                          )
                      in upd (0, 0) end
                    else
                      let
                        val qPrev =
                          if h - i - 1 >= 0 then Array.sub (qHist, h - i - 1)
                          else getPastQ lagFromEnd
                        fun upd idx =
                          if idx >= k * k then ()
                          else (
                            RealArray.update (qArr, idx, RealArray.sub (qArr, idx) + ai * RealVector.sub (qPrev, idx));
                            upd (idx + 1)
                          )
                      in upd 0 end;
                    addA (i + 1)
                  end
              fun addB j =
                if j >= #dccB fit then ()
                else
                  let
                    val bj = RealVector.sub (bVec, j)
                    val qPrev =
                      if h - j - 1 >= 0 then Array.sub (qHist, h - j - 1)
                      else getPastQ (j - h)
                    fun upd idx =
                      if idx >= k * k then ()
                      else (
                        RealArray.update (qArr, idx, RealArray.sub (qArr, idx) + bj * RealVector.sub (qPrev, idx));
                        upd (idx + 1)
                      )
                  in upd 0; addB (j + 1) end
              val () = addA 0
              val () = addB 0
              val qt = symmetrizeMat (RealArray.vector qArr, k)
              val () = Array.update (qHist, h, qt)
              val invSqrt = RealVector.tabulate (k, fn i =>
                1.0 / Math.sqrt (Real.max (1.0e~12, RealVector.sub (qt, i * k + i))))
              val off = h * k * k
              fun put (r, c) =
                if r >= k then ()
                else if c >= k then put (r + 1, 0)
                else
                  let
                    val rij =
                      if r = c then 1.0
                      else Real.max (~0.9999, Real.min (0.9999,
                             RealVector.sub (qt, r * k + c) * RealVector.sub (invSqrt, r) * RealVector.sub (invSqrt, c)))
                    val sr = RealVector.sub (Vector.sub (uniVols, r), h)
                    val sc = RealVector.sub (Vector.sub (uniVols, c), h)
                  in
                    RealArray.update (corrOut, off + r * k + c, rij);
                    RealArray.update (covOut, off + r * k + c, sr * sc * rij);
                    put (r, c + 1)
                  end
            in put (0, 0); step (h + 1) end
        val () = step 0
      in
        {
          correlations = T.fromRealVector ([horizon, k, k], RealArray.vector corrOut),
          covariances = T.fromRealVector ([horizon, k, k], RealArray.vector covOut)
        }
      end)

  (* ---- VARMA, Transfer Functions / Pre-Whitening, BEKK/CCC-GARCH & Inhomogeneous EMA (`G13`) ---- *)

  type varma_fit = {
    p : int,
    q : int,
    k : int,
    nObs : int,
    mean : Tensor.f64,
    ar : Tensor.f64,
    ma : Tensor.f64,
    cov : Tensor.f64,
    residuals : Tensor.f64,
    lastY : Tensor.f64,
    lastEps : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  type transfer_fit = {
    delay : int,
    intercept : real,
    omega : RealVector.vector,
    delta : RealVector.vector,
    ar : RealVector.vector,
    ma : RealVector.vector,
    sigma2 : real,
    fitted : Tensor.f64,
    residuals : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  type ccc_garch_fit = {
    k : int,
    n : int,
    corr : Tensor.f64,
    volatilities : Tensor.f64,
    covariances : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real
  }

  type bekk_garch_fit = {
    k : int,
    n : int,
    diagonal : bool,
    cMat : Tensor.f64,
    aMat : Tensor.f64,
    bMat : Tensor.f64,
    covariances : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    converged : bool
  }

  datatype inhomo_interp = InterpPrevious | InterpLinear | InterpNext

  fun tsCheck2d (lim : StatsLimits.t, name : string, y : Tensor.f64) : int * int * RealVector.vector =
    let
      val (n, k) =
        case T.shape y of
          [r, c] => (r, c)
        | _ => StatsError.fail (StatsError.ShapeMismatch, name ^ ": expected 2-D [n, k] tensor")
      val () =
        if n < 2 orelse k < 1 then
          StatsError.fail (StatsError.InsufficientData, name ^ ": insufficient dimensions")
        else if n > #maxSamples lim orelse k > #maxFeatures lim then
          StatsError.fail (StatsError.LimitExceeded, name ^ ": dimensions exceed limits")
        else ()
      val rv = T.toRealVector (T.contiguous y)
      val () =
        if RealVector.all Real.isFinite rv then ()
        else StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite values")
    in (n, k, rv) end

  (* Build exact companion state-space spec for centered VARMA(p, q) of dimension k:
     State alpha_t has r = max(p, q + 1) blocks of size k (dim m = r * k).
     Z = [I_k, 0, ..., 0], T = companion(Phi_1..Phi_r), R = [I_k; Theta_1; ...; Theta_{r-1}], Q = Sigma, H = 0. *)
  fun varmaStateSpace (k : int, p : int, q : int, arRv : RealVector.vector, maRv : RealVector.vector,
                       covMat : Tensor.f64) : StateSpace.ssm_spec =
    let
      val r = Int.max (1, Int.max (p, q + 1))
      val m = r * k
      val zArr = RealArray.array (k * m, 0.0)
      val () = let fun iLp i = if i >= k then () else (RealArray.update (zArr, i * m + i, 1.0); iLp (i + 1)) in iLp 0 end
      val tArr = RealArray.array (m * m, 0.0)
      val () =
        let
          (* First block column holds Phi_1, ..., Phi_p in row blocks 0..p-1; super-diagonal holds I_k blocks. *)
          fun lagLp l =
            if l >= p then ()
            else
              let
                fun iLp i =
                  if i >= k then ()
                  else
                    let fun jLp j =
                      if j >= k then ()
                      else (RealArray.update (tArr, (l * k + i) * m + j, RealVector.sub (arRv, (l * k + i) * k + j)); jLp (j + 1))
                    in jLp 0; iLp (i + 1) end
              in iLp 0; lagLp (l + 1) end
          fun idLp blk =
            if blk >= r - 1 then ()
            else
              let fun iLp i = if i >= k then () else (RealArray.update (tArr, (blk * k + i) * m + ((blk + 1) * k + i), 1.0); iLp (i + 1))
              in iLp 0; idLp (blk + 1) end
        in lagLp 0; idLp 0 end
      val rArr = RealArray.array (m * k, 0.0)
      val () =
        let
          fun id0 i = if i >= k then () else (RealArray.update (rArr, i * k + i, 1.0); id0 (i + 1))
          fun maLp l =
            if l >= q then ()
            else
              let
                fun iLp i =
                  if i >= k then ()
                  else
                    let fun jLp j =
                      if j >= k then ()
                      else (RealArray.update (rArr, ((l + 1) * k + i) * k + j, RealVector.sub (maRv, (l * k + i) * k + j)); jLp (j + 1))
                    in jLp 0; iLp (i + 1) end
              in iLp 0; maLp (l + 1) end
        in id0 0; maLp 0 end
      (* Compute initial state covariance P1 = sum_{j=0}^{20} T^j (R Q R^T) (T^T)^j (regularized stationary approx) *)
      val tMat = T.fromRealVector ([m, m], RealArray.vector tArr)
      val rMat = T.fromRealVector ([m, k], RealArray.vector rArr)
      val rq = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = rMat, b = covMat, beta = 0.0, c = NONE}
      val rqr = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = rq, b = rMat, beta = 0.0, c = NONE}
      val p1Init =
        let
          fun iter (step : int, acc : Tensor.f64, term : Tensor.f64) : Tensor.f64 =
            if step >= 15 then acc
            else
              let
                val tTerm = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = tMat, b = term, beta = 0.0, c = NONE}
                val nextT = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = tTerm, b = tMat, beta = 0.0, c = NONE}
                val nrm = RealVector.foldl (fn (v, s) => s + v * v) 0.0 (T.toRealVector (T.contiguous nextT))
              in
                if not (Real.isFinite nrm) orelse nrm > 1.0e8 then acc
                else if nrm < 1.0e~12 then T.add (acc, nextT)
                else iter (step + 1, T.add (acc, nextT), nextT)
              end
          val base = iter (0, rqr, rqr)
          val sym = T.mul (T.add (base, T.transpose2d base), T.scalar D.f64 0.5)
        in T.add (sym, T.mul (T.identity D.f64 m, T.scalar D.f64 1.0e~4)) end
    in
      {
        Z = StateSpace.TimeInvariant (T.fromRealVector ([k, m], RealArray.vector zArr)),
        T = StateSpace.TimeInvariant tMat,
        R = StateSpace.TimeInvariant rMat,
        Q = StateSpace.TimeInvariant covMat,
        H = StateSpace.TimeInvariant (T.mul (T.identity D.f64 k, T.scalar D.f64 1.0e~12)),
        d = NONE,
        c = NONE,
        a1 = T.zeros D.f64 [m],
        P1 = p1Init,
        diffuse = false
      }
    end

  fun fitVarma {limits : StatsLimits.t, p : int, q : int, maxIter : int} (y : Tensor.f64) : varma_fit =
    StatsInternal.translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val (n, k, yRv) = tsCheck2d (limits, "TimeSeries.fitVarma", y)
        val () =
          if p < 0 orelse q < 0 orelse (p = 0 andalso q = 0) then
            StatsError.fail (StatsError.InvalidConfig, "TimeSeries.fitVarma: require p >= 0, q >= 0, and p + q >= 1")
          else if p > #maxOrder limits orelse q > #maxOrder limits orelse p + q > 12 then
            StatsError.fail (StatsError.LimitExceeded, "TimeSeries.fitVarma: VARMA order exceeds limit")
          else if k > 12 then
            StatsError.fail (StatsError.LimitExceeded, "TimeSeries.fitVarma: dimension k > 12 exceeds state-space MLE limit")
          else if maxIter < 1 orelse maxIter > #maxIter limits then
            StatsError.fail (StatsError.InvalidConfig, "TimeSeries.fitVarma: invalid maxIter")
          else if n <= (p + q + 2) * k + 5 then
            StatsError.fail (StatsError.InsufficientData, "TimeSeries.fitVarma: insufficient observations for VARMA(p, q)")
          else ()
        val rN = Real.fromInt n
        val meanRv = RealVector.tabulate (k, fn j =>
          let fun lp (t, s) = if t >= n then s / rN else lp (t + 1, s + RealVector.sub (yRv, t * k + j))
          in lp (0, 0.0) end)
        val ycRv = RealVector.tabulate (n * k, fn idx => RealVector.sub (yRv, idx) - RealVector.sub (meanRv, idx mod k))
        val ycMat = T.fromRealVector ([n, k], ycRv)

        (* Stage 1 (Hannan-Rissanen): high-order VAR(h) to estimate innovations e_hat *)
        val hLag = Int.min (n div 4, Int.max (p + q + 2, 3))
        val nH = n - hLag
        val xH = T.fromRealVector ([nH, hLag * k], RealVector.tabulate (nH * hLag * k, fn idx =>
          let val row = idx div (hLag * k) val col = idx mod (hLag * k)
              val lag = col div k val j = col mod k
          in RealVector.sub (ycRv, (row + hLag - 1 - lag) * k + j) end))
        val yH = T.fromRealVector ([nH, k], RealVector.tabulate (nH * k, fn idx =>
          RealVector.sub (ycRv, (idx div k + hLag) * k + (idx mod k))))
        val {solution = bH, ...} = L.lstsq {rcond = NONE} (xH, yH)
        val eHMat = T.sub (yH, B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = xH, b = bH, beta = 0.0, c = NONE})
        val eHRv = T.toRealVector (T.contiguous eHMat)

        (* Stage 2 (Hannan-Rissanen): OLS of y_t on y_{t-1..t-p} and e_hat_{t-1..t-q} *)
        val s2Start = Int.max (p, q)
        val n2 = nH - s2Start
        val regCols = (p + q) * k
        val x2 = T.fromRealVector ([n2, regCols], RealVector.tabulate (n2 * regCols, fn idx =>
          let
            val row = idx div regCols
            val col = idx mod regCols
            val tInH = row + s2Start
          in
            if col < p * k then
              let val lag = col div k val j = col mod k
              in RealVector.sub (ycRv, (hLag + tInH - 1 - lag) * k + j) end
            else
              let val c2 = col - p * k val lag = c2 div k val j = c2 mod k
              in RealVector.sub (eHRv, (tInH - 1 - lag) * k + j) end
          end))
        val y2 = T.fromRealVector ([n2, k], RealVector.tabulate (n2 * k, fn idx =>
          RealVector.sub (ycRv, (hLag + s2Start + idx div k) * k + (idx mod k))))
        val {solution = b2, ...} = L.lstsq {rcond = NONE} (x2, y2)
        val b2Rv = T.toRealVector (T.contiguous b2)
        val e2Mat = T.sub (y2, B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = x2, b = b2, beta = 0.0, c = NONE})
        val covInit0 = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0 / Real.fromInt (Int.max (1, n2)),
                               a = e2Mat, b = e2Mat, beta = 0.0, c = NONE}
        val covInit = T.add (T.mul (T.add (covInit0, T.transpose2d covInit0), T.scalar D.f64 0.5),
                             T.mul (T.identity D.f64 k, T.scalar D.f64 1.0e~4))
        val cholInit = L.cholesky {uplo = L.Lower} covInit
        val cholInitRv = T.toRealVector (T.contiguous cholInit)

        (* Pack parameters: AR [p*k*k], MA [q*k*k], lower Cholesky [k*(k+1)/2] (log on diag) *)
        val nAr = p * k * k
        val nMa = q * k * k
        val nChol = k * (k + 1) div 2
        val nPar = nAr + nMa + nChol

        (* Dampen initial AR/MA slightly for guaranteed stability *)
        val initTheta =
          let
            val arr = RealArray.array (nPar, 0.0)
            fun fillAr l =
              if l >= p then ()
              else
                let
                  fun iLp i =
                    if i >= k then ()
                    else
                      let fun jLp j =
                        if j >= k then ()
                        else (RealArray.update (arr, (l * k + i) * k + j,
                                Real.max (~0.85, Real.min (0.85, RealVector.sub (b2Rv, (l * k + j) * k + i))));
                              jLp (j + 1))
                      in jLp 0; iLp (i + 1) end
                in iLp 0; fillAr (l + 1) end
            fun fillMa l =
              if l >= q then ()
              else
                let
                  fun iLp i =
                    if i >= k then ()
                    else
                      let fun jLp j =
                        if j >= k then ()
                        else (RealArray.update (arr, nAr + (l * k + i) * k + j,
                                Real.max (~0.85, Real.min (0.85, RealVector.sub (b2Rv, ((p + l) * k + j) * k + i))));
                              jLp (j + 1))
                      in jLp 0; iLp (i + 1) end
                in iLp 0; fillMa (l + 1) end
            fun fillChol (i, j, pos) =
              if i >= k then ()
              else if j > i then fillChol (i + 1, 0, pos)
              else
                let val v = RealVector.sub (cholInitRv, i * k + j)
                in
                  RealArray.update (arr, nAr + nMa + pos, if i = j then Math.ln (Real.max (1.0e~6, v)) else v);
                  fillChol (i, j + 1, pos + 1)
                end
          in fillAr 0; fillMa 0; fillChol (0, 0, 0); RealArray.vector arr end

        fun unpack (th : RealVector.vector) : RealVector.vector * RealVector.vector * Tensor.f64 =
          let
            val arV = RealVector.tabulate (nAr, fn i => RealVector.sub (th, i))
            val maV = RealVector.tabulate (nMa, fn i => RealVector.sub (th, nAr + i))
            val lArr = RealArray.array (k * k, 0.0)
            fun fillL (i, j, pos) =
              if i >= k then ()
              else if j > i then fillL (i + 1, 0, pos)
              else
                let val v = RealVector.sub (th, nAr + nMa + pos)
                    val entry = if i = j then Math.exp (Real.max (~12.0, Real.min (12.0, v))) else v
                in RealArray.update (lArr, i * k + j, entry); fillL (i, j + 1, pos + 1) end
            val () = fillL (0, 0, 0)
            val lT = T.fromRealVector ([k, k], RealArray.vector lArr)
            val covT = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = lT, b = lT, beta = 0.0, c = NONE}
          in (arV, maV, covT) end

        fun negLl (th : RealVector.vector) : real =
          if not (RealVector.all Real.isFinite th) then 1.0e12
          else
            let
              val (arV, maV, covT) = unpack th
              val spec = varmaStateSpace (k, p, q, arV, maV, covT)
              val kf = StateSpace.kalmanFilter spec ycMat
              val ll = #logLik kf
            in
              if Real.isFinite ll then ~ll else 1.0e12
            end
            handle StatsError.Error _ => 1.0e12

        fun fdGrad (v : RealVector.vector) : RealVector.vector =
          RealVector.tabulate (nPar, fn idx =>
            let
              val vj = RealVector.sub (v, idx)
              val eps = 1.0e~5 * Real.max (1.0, Real.abs vj)
              val vp = RealVector.tabulate (nPar, fn i => if i = idx then vj + eps else RealVector.sub (v, i))
              val vm = RealVector.tabulate (nPar, fn i => if i = idx then vj - eps else RealVector.sub (v, i))
            in (negLl vp - negLl vm) / (2.0 * eps) end)

        val opt =
          Optimize.lbfgs {
            objective = negLl,
            grad = fdGrad,
            initial = initTheta,
            historySize = Int.min (10, nPar + 2),
            gradTol = 1.0e~4,
            stepTol = 1.0e~8,
            maxIter = maxIter
          }
          handle MathError.Error _ =>
            {params = initTheta, objective = negLl initTheta, iterations = 0, converged = false}

        val bestTh = if #objective opt <= negLl initTheta then #params opt else initTheta
        val (arHat, maHat, covHat) = unpack bestTh
        val kfFin = StateSpace.kalmanFilter (varmaStateSpace (k, p, q, arHat, maHat, covHat)) ycMat
        val resT = #innovations kfFin
        val resRv = T.toRealVector (T.contiguous resT)
        val llHat = #logLik kfFin
        val pKeep = Int.max (1, p)
        val qKeep = Int.max (1, q)
        val lastY = T.fromRealVector ([pKeep, k], RealVector.tabulate (pKeep * k, fn idx =>
          let val t = n - pKeep + idx div k val j = idx mod k
          in if t < 0 then 0.0 else RealVector.sub (ycRv, t * k + j) end))
        val lastEps = T.fromRealVector ([qKeep, k], RealVector.tabulate (qKeep * k, fn idx =>
          let val t = n - qKeep + idx div k val j = idx mod k
          in if t < 0 then 0.0 else RealVector.sub (resRv, t * k + j) end))
        val totalParams = Real.fromInt (k + nPar)
        val arTensor = if p = 0 then T.zeros D.f64 [0, k, k] else T.fromRealVector ([p, k, k], arHat)
        val maTensor = if q = 0 then T.zeros D.f64 [0, k, k] else T.fromRealVector ([q, k, k], maHat)
      in
        {
          p = p, q = q, k = k, nObs = n,
          mean = T.fromRealVector ([k], meanRv),
          ar = arTensor,
          ma = maTensor,
          cov = covHat,
          residuals = resT,
          lastY = lastY,
          lastEps = lastEps,
          logLik = llHat,
          aic = 2.0 * totalParams - 2.0 * llHat,
          bic = totalParams * Math.ln rN - 2.0 * llHat,
          converged = #converged opt
        }
      end)

  fun forecastVarma {horizon : int} (fit : varma_fit) =
    StatsInternal.translateBoundary (fn () =>
      let
        val () =
          if horizon < 1 orelse horizon > #maxOrder StatsLimits.default * 10 then
            StatsError.fail (StatsError.InvalidConfig, "TimeSeries.forecastVarma: invalid horizon")
          else ()
        val p = #p fit
        val q = #q fit
        val k = #k fit
        val meanRv = T.toRealVector (T.contiguous (#mean fit))
        val arRv = T.toRealVector (T.contiguous (#ar fit))
        val maRv = T.toRealVector (T.contiguous (#ma fit))
        val lastYRv = T.toRealVector (T.contiguous (#lastY fit))
        val lastERv = T.toRealVector (T.contiguous (#lastEps fit))
        val pKeep = Int.max (1, p)
        val qKeep = Int.max (1, q)
        val ycBuf = RealArray.array ((pKeep + horizon) * k, 0.0)
        val () =
          let fun lp i = if i >= pKeep * k then () else (RealArray.update (ycBuf, i, RealVector.sub (lastYRv, i)); lp (i + 1))
          in lp 0 end
        (* Point forecasts y_hat_{T+h} *)
        val meanOut = RealArray.array (horizon * k, 0.0)
        val () =
          let
            fun hLp h =
              if h >= horizon then ()
              else
                let
                  val tIdx = pKeep + h
                  fun iLp i =
                    if i >= k then ()
                    else
                      let
                        fun arSum (l, acc) =
                          if l >= p then acc
                          else
                            let fun jLp (j, s) = if j >= k then s else jLp (j + 1, s + RealVector.sub (arRv, (l * k + i) * k + j) * RealArray.sub (ycBuf, (tIdx - 1 - l) * k + j))
                            in arSum (l + 1, acc + jLp (0, 0.0)) end
                        fun maSum (l, acc) =
                          if l >= q then acc
                          else
                            let val eStep = h - 1 - l
                            in
                              if eStep >= 0 then maSum (l + 1, acc)
                              else
                                let
                                  val eRow = qKeep + eStep
                                  fun jLp (j, s) = if j >= k then s else jLp (j + 1, s + RealVector.sub (maRv, (l * k + i) * k + j) * RealVector.sub (lastERv, eRow * k + j))
                                in maSum (l + 1, acc + jLp (0, 0.0)) end
                            end
                        val ycVal = arSum (0, 0.0) + maSum (0, 0.0)
                      in
                        RealArray.update (ycBuf, tIdx * k + i, ycVal);
                        RealArray.update (meanOut, h * k + i, RealVector.sub (meanRv, i) + ycVal);
                        iLp (i + 1)
                      end
                in iLp 0; hLp (h + 1) end
          in hLp 0 end
        (* MA(infinity) impulse response weights Psi_0 = I, Psi_h = Theta_h + sum_{i=1}^{min(p, h)} Phi_i Psi_{h-i} *)
        val psiMats = Array.array (horizon, T.identity D.f64 k)
        val () =
          let
            fun hLp h =
              if h >= horizon then ()
              else
                let
                  val init =
                    if h - 1 < q then
                      T.fromRealVector ([k, k], RealVector.tabulate (k * k, fn idx => RealVector.sub (maRv, (h - 1) * k * k + idx)))
                    else T.zeros D.f64 [k, k]
                  fun sumPhi (l, acc) =
                    if l > Int.min (p, h) then acc
                    else
                      let
                        val phiL = T.fromRealVector ([k, k], RealVector.tabulate (k * k, fn idx => RealVector.sub (arRv, (l - 1) * k * k + idx)))
                        val prod = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = phiL, b = Array.sub (psiMats, h - l), beta = 0.0, c = NONE}
                      in sumPhi (l + 1, T.add (acc, prod)) end
                in Array.update (psiMats, h, sumPhi (1, init)); hLp (h + 1) end
          in hLp 1 end
        val covOut = RealArray.array (horizon * k * k, 0.0)
        val () =
          let
            fun hLp (h, cumCov) =
              if h >= horizon then ()
              else
                let
                  val psi = Array.sub (psiMats, h)
                  val ps = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = psi, b = #cov fit, beta = 0.0, c = NONE}
                  val addCov = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = ps, b = psi, beta = 0.0, c = NONE}
                  val nextCov = T.add (cumCov, addCov)
                  val rv = T.toRealVector (T.contiguous nextCov)
                  fun cp idx = if idx >= k * k then () else (RealArray.update (covOut, h * k * k + idx, RealVector.sub (rv, idx)); cp (idx + 1))
                in cp 0; hLp (h + 1, nextCov) end
          in hLp (0, T.zeros D.f64 [k, k]) end
      in
        {
          mean = T.fromRealVector ([horizon, k], RealArray.vector meanOut),
          cov = T.fromRealVector ([horizon, k, k], RealArray.vector covOut)
        }
      end)

  (* ---- Transfer-Function / ARMAX & Pre-Whitening (`G13B*`) ---- *)

  fun prewhiten {arOrder : int, maxLag : int, alpha : real} (x : Tensor.f64, y : Tensor.f64) =
    StatsInternal.translateBoundary (fn () =>
      let
        val nx = case T.shape x of [m] => m | _ => StatsError.fail (StatsError.ShapeMismatch, "TimeSeries.prewhiten: x must be 1-D")
        val ny = case T.shape y of [m] => m | _ => StatsError.fail (StatsError.ShapeMismatch, "TimeSeries.prewhiten: y must be 1-D")
        val () =
          if nx <> ny then StatsError.fail (StatsError.ShapeMismatch, "TimeSeries.prewhiten: x and y length mismatch")
          else if arOrder < 0 orelse arOrder >= nx - 4 then
            StatsError.fail (StatsError.InvalidConfig, "TimeSeries.prewhiten: invalid arOrder")
          else ()
        val xRv = T.toRealVector (T.contiguous x)
        val yRv = T.toRealVector (T.contiguous y)
        val () =
          if RealVector.all Real.isFinite xRv andalso RealVector.all Real.isFinite yRv then ()
          else StatsError.fail (StatsError.NonFiniteInput, "TimeSeries.prewhiten: non-finite input")
        val xm = RealVector.foldl (op +) 0.0 xRv / Real.fromInt nx
        val ym = RealVector.foldl (op +) 0.0 yRv / Real.fromInt ny
        val xc = RealVector.map (fn v => v - xm) xRv
        val yc = RealVector.map (fn v => v - ym) yRv
        val arCoefs =
          if arOrder = 0 then RealVector.fromList []
          else
            let
              val mObs = nx - arOrder
              val xDes = T.fromRealVector ([mObs, arOrder], RealVector.tabulate (mObs * arOrder, fn idx =>
                RealVector.sub (xc, arOrder + (idx div arOrder) - 1 - (idx mod arOrder))))
              val xTgt = T.fromRealVector ([mObs, 1], RealVector.tabulate (mObs, fn i => RealVector.sub (xc, arOrder + i)))
              val {solution = sol, ...} = L.lstsq {rcond = NONE} (xDes, xTgt)
            in T.toRealVector (T.contiguous sol) end
        fun applyArFilter (v : RealVector.vector) : Tensor.f64 =
          let
            val m = nx - arOrder
          in
            T.fromRealVector ([m], RealVector.tabulate (m, fn i =>
              let
                val t = arOrder + i
                fun lp (l, s) =
                  if l >= arOrder then RealVector.sub (v, t) - s
                  else lp (l + 1, s + RealVector.sub (arCoefs, l) * RealVector.sub (v, t - 1 - l))
              in lp (0, 0.0) end))
          end
        val alphaX = applyArFilter xc
        val betaY = applyArFilter yc
        val ccfRes = ccf {maxLag = maxLag, alpha = alpha} (alphaX, betaY)
      in
        {
          arFilter = arCoefs,
          alphaX = alphaX,
          betaY = betaY,
          lags = #lags ccfRes,
          ccf = #ccf ccfRes
        }
      end)

  fun fitTransferFunction {
    limits : StatsLimits.t,
    delay : int, bOrder : int, rOrder : int,
    arOrder : int, maOrder : int, maxIter : int
  } {x : Tensor.f64, y : Tensor.f64} : transfer_fit =
    StatsInternal.translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val nx = case T.shape x of [m] => m | _ => StatsError.fail (StatsError.ShapeMismatch, "TimeSeries.fitTransferFunction: x must be 1-D")
        val ny = case T.shape y of [m] => m | _ => StatsError.fail (StatsError.ShapeMismatch, "TimeSeries.fitTransferFunction: y must be 1-D")
        val () =
          if nx <> ny then StatsError.fail (StatsError.ShapeMismatch, "TimeSeries.fitTransferFunction: length mismatch")
          else if delay < 0 orelse bOrder < 0 orelse rOrder < 0 orelse arOrder < 0 orelse maOrder < 0 then
            StatsError.fail (StatsError.InvalidConfig, "TimeSeries.fitTransferFunction: orders and delay must be >= 0")
          else if nx <= delay + bOrder + rOrder + arOrder + maOrder + 5 then
            StatsError.fail (StatsError.InsufficientData, "TimeSeries.fitTransferFunction: series too short")
          else ()
        val xRv = T.toRealVector (T.contiguous x)
        val yRv = T.toRealVector (T.contiguous y)
        val () =
          if RealVector.all Real.isFinite xRv andalso RealVector.all Real.isFinite yRv then ()
          else StatsError.fail (StatsError.NonFiniteInput, "TimeSeries.fitTransferFunction: non-finite input")
        val nOmega = bOrder + 1
        val nPar = 1 + nOmega + rOrder + arOrder + maOrder
        val tStart = Int.max (delay + bOrder, Int.max (rOrder, Int.max (arOrder, maOrder)))

        fun evalModel (th : RealVector.vector) : real * RealVector.vector * RealVector.vector =
          let
            val c0 = RealVector.sub (th, 0)
            val omOff = 1
            val dlOff = omOff + nOmega
            val arOff = dlOff + rOrder
            val maOff = arOff + arOrder
            val vArr = RealArray.array (nx, 0.0) (* transfer component v_t *)
            val nArr = RealArray.array (nx, 0.0) (* noise n_t = y_t - c0 - v_t *)
            val aArr = RealArray.array (nx, 0.0) (* white noise innovations a_t *)
            val fitArr = RealArray.array (nx, 0.0)
            fun tLp (t, sse) =
              if t >= nx then sse
              else
                let
                  fun omSum (j, s) =
                    if j >= nOmega orelse t - delay - j < 0 then s
                    else omSum (j + 1, s + RealVector.sub (th, omOff + j) * RealVector.sub (xRv, t - delay - j))
                  fun dlSum (j, s) =
                    if j >= rOrder orelse t - 1 - j < 0 then s
                    else dlSum (j + 1, s + RealVector.sub (th, dlOff + j) * RealArray.sub (vArr, t - 1 - j))
                  val vt = omSum (0, 0.0) + dlSum (0, 0.0)
                  val () = RealArray.update (vArr, t, vt)
                  val nt = RealVector.sub (yRv, t) - c0 - vt
                  val () = RealArray.update (nArr, t, nt)
                  fun arSum (j, s) =
                    if j >= arOrder orelse t - 1 - j < 0 then s
                    else arSum (j + 1, s + RealVector.sub (th, arOff + j) * RealArray.sub (nArr, t - 1 - j))
                  fun maSum (j, s) =
                    if j >= maOrder orelse t - 1 - j < 0 then s
                    else maSum (j + 1, s + RealVector.sub (th, maOff + j) * RealArray.sub (aArr, t - 1 - j))
                  val nHat = arSum (0, 0.0) + maSum (0, 0.0)
                  val at = nt - nHat
                  val () = RealArray.update (aArr, t, at)
                  val () = RealArray.update (fitArr, t, c0 + vt + nHat)
                in
                  tLp (t + 1, if t >= tStart then sse + at * at else sse)
                end
            val sse = tLp (0, 0.0)
          in (sse, RealArray.vector fitArr, RealArray.vector aArr) end

        (* OLS initialization for intercept + omega *)
        val initTh =
          let
            val mObs = nx - tStart
            val p0 = 1 + nOmega
            val xDes = T.fromRealVector ([mObs, p0], RealVector.tabulate (mObs * p0, fn idx =>
              let val i = idx div p0 val j = idx mod p0
              in if j = 0 then 1.0 else RealVector.sub (xRv, tStart + i - delay - (j - 1)) end))
            val yTgt = T.fromRealVector ([mObs, 1], RealVector.tabulate (mObs, fn i => RealVector.sub (yRv, tStart + i)))
            val {solution = sol, ...} = L.lstsq {rcond = NONE} (xDes, yTgt)
            val sRv = T.toRealVector (T.contiguous sol)
          in RealVector.tabulate (nPar, fn idx => if idx < p0 then RealVector.sub (sRv, idx) else 0.0) end

        fun obj (th : RealVector.vector) : real =
          let
            (* Stability penalty keeping delta/ar/ma roots bounded *)
            val pen =
              let
                fun pLp (i, acc) =
                  if i >= nPar then acc
                  else
                    let val v = RealVector.sub (th, i)
                    in
                      if i >= 1 + nOmega andalso Real.abs v > 0.98 then
                        pLp (i + 1, acc + 1.0e4 * (Real.abs v - 0.98) * (Real.abs v - 0.98))
                      else pLp (i + 1, acc)
                    end
              in pLp (0, 0.0) end
            val (sse, _, _) = evalModel th
          in if Real.isFinite sse then sse + pen else 1.0e18 end

        fun grad (th : RealVector.vector) : RealVector.vector =
          RealVector.tabulate (nPar, fn idx =>
            let
              val vj = RealVector.sub (th, idx)
              val eps = 1.0e~6 * Real.max (1.0, Real.abs vj)
              val vp = RealVector.tabulate (nPar, fn i => if i = idx then vj + eps else RealVector.sub (th, i))
              val vm = RealVector.tabulate (nPar, fn i => if i = idx then vj - eps else RealVector.sub (th, i))
            in (obj vp - obj vm) / (2.0 * eps) end)

        val opt =
          Optimize.lbfgs {
            objective = obj, grad = grad, initial = initTh,
            historySize = Int.min (12, nPar + 2), gradTol = 1.0e~6, stepTol = 1.0e~10, maxIter = maxIter
          }
          handle MathError.Error _ =>
            {params = initTh, objective = obj initTh, iterations = 0, converged = false}
        val thHat = #params opt
        val (sseFin, fitRv, resRv) = evalModel thHat
        val nEff = Real.fromInt (nx - tStart)
        val sig2 = Real.max (1.0e~15, sseFin / nEff)
        val ll = ~0.5 * nEff * (Math.ln (2.0 * Math.pi * sig2) + 1.0)
        val kPar = Real.fromInt (nPar + 1)
      in
        {
          delay = delay,
          intercept = RealVector.sub (thHat, 0),
          omega = RealVector.tabulate (nOmega, fn j => RealVector.sub (thHat, 1 + j)),
          delta = RealVector.tabulate (rOrder, fn j => RealVector.sub (thHat, 1 + nOmega + j)),
          ar = RealVector.tabulate (arOrder, fn j => RealVector.sub (thHat, 1 + nOmega + rOrder + j)),
          ma = RealVector.tabulate (maOrder, fn j => RealVector.sub (thHat, 1 + nOmega + rOrder + arOrder + j)),
          sigma2 = sig2,
          fitted = T.fromRealVector ([nx], fitRv),
          residuals = T.fromRealVector ([nx], resRv),
          logLik = ll,
          aic = 2.0 * kPar - 2.0 * ll,
          bic = kPar * Math.ln nEff - 2.0 * ll,
          converged = #converged opt
        }
      end)

  (* ---- Multivariate CCC-GARCH & BEKK(1,1) GARCH (`G13F*`) ---- *)

  fun fitCccGarch {p : int, q : int} (y : Tensor.f64) : ccc_garch_fit =
    StatsInternal.translateBoundary (fn () =>
      let
        val (n, k, yRv) = tsCheck2d (StatsLimits.default, "TimeSeries.fitCccGarch", y)
        val () =
          if k < 2 then StatsError.fail (StatsError.InvalidInput, "TimeSeries.fitCccGarch: requires k >= 2 series")
          else if n < 20 then StatsError.fail (StatsError.InsufficientData, "TimeSeries.fitCccGarch: requires n >= 20")
          else ()
        val uniFits = Vector.tabulate (k, fn j =>
          let val col = T.fromRealVector ([n], RealVector.tabulate (n, fn t => RealVector.sub (yRv, t * k + j)))
          in fitGarch {model = Garch, dist = InnovNormal, p = p, q = q, meanOrder = 0, includeMean = true} col end)
        val vols = Vector.tabulate (k, fn j => T.toRealVector (T.contiguous (garchVolatility (Vector.sub (uniFits, j)))))
        val zRes = Vector.tabulate (k, fn j => T.toRealVector (T.contiguous (garchStdResiduals (Vector.sub (uniFits, j)))))
        (* Constant correlation matrix R of standardized residuals *)
        val rArr = RealArray.array (k * k, 0.0)
        val () =
          let
            fun iLp i =
              if i >= k then ()
              else
                let
                  val zi = Vector.sub (zRes, i)
                  val () = RealArray.update (rArr, i * k + i, 1.0)
                  fun jLp j =
                    if j >= i then ()
                    else
                      let
                        val zj = Vector.sub (zRes, j)
                        fun dot (t, s, si, sj) =
                          if t >= n then s / Math.sqrt (Real.max (1.0e~24, si * sj))
                          else
                            let val a = RealVector.sub (zi, t) val b = RealVector.sub (zj, t)
                            in dot (t + 1, s + a * b, si + a * a, sj + b * b) end
                        val r = Real.max (~0.999, Real.min (0.999, dot (0, 0.0, 0.0, 0.0)))
                      in RealArray.update (rArr, i * k + j, r); RealArray.update (rArr, j * k + i, r); jLp (j + 1) end
                in jLp 0; iLp (i + 1) end
          in iLp 0 end
        val rMat0 = T.fromRealVector ([k, k], RealArray.vector rArr)
        (* Ensure R is strictly SPD *)
        val rMat =
          (ignore (L.cholesky {uplo = L.Lower} rMat0); rMat0)
          handle TensorError.TensorError _ =>
            T.add (T.mul (rMat0, T.scalar D.f64 0.99), T.mul (T.identity D.f64 k, T.scalar D.f64 0.01))
        val rRv = T.toRealVector (T.contiguous rMat)
        val rChol = L.cholesky {uplo = L.Lower} rMat
        val rcRv = T.toRealVector (T.contiguous rChol)
        val logDetR =
          let fun lp (i, s) = if i >= k then 2.0 * s else lp (i + 1, s + Math.ln (RealVector.sub (rcRv, i * k + i)))
          in lp (0, 0.0) end
        val rInv = L.choleskyInv {uplo = L.Lower} rChol
        val rInvRv = T.toRealVector (T.contiguous rInv)
        val volOut = RealArray.array (n * k, 0.0)
        val covOut = RealArray.array (n * k * k, 0.0)
        val ln2PiK = Real.fromInt k * Math.ln (2.0 * Math.pi)
        val totLl =
          let
            fun tLp (t, llAcc) =
              if t >= n then llAcc
              else
                let
                  val sumLogSig =
                    let
                      fun iLp (i, s) =
                        if i >= k then s
                        else
                          let val si = RealVector.sub (Vector.sub (vols, i), t)
                          in RealArray.update (volOut, t * k + i, si); iLp (i + 1, s + Math.ln (Real.max (1.0e~15, si))) end
                    in iLp (0, 0.0) end
                  val quad =
                    let
                      fun iLp (i, s) =
                        if i >= k then s
                        else
                          let val zi = RealVector.sub (Vector.sub (zRes, i), t)
                              val si = RealVector.sub (Vector.sub (vols, i), t)
                              fun jLp (j, a) =
                                if j >= k then a
                                else
                                  let val zj = RealVector.sub (Vector.sub (zRes, j), t)
                                      val sj = RealVector.sub (Vector.sub (vols, j), t)
                                  in
                                    RealArray.update (covOut, (t * k + i) * k + j, si * sj * RealVector.sub (rRv, i * k + j));
                                    jLp (j + 1, a + zi * RealVector.sub (rInvRv, i * k + j) * zj)
                                  end
                          in iLp (i + 1, s + jLp (0, 0.0)) end
                    in iLp (0, 0.0) end
                  val llT = ~0.5 * (ln2PiK + 2.0 * sumLogSig + logDetR + quad)
                in tLp (t + 1, llAcc + llT) end
          in tLp (0, 0.0) end
        val nPar = Real.fromInt (k * (2 + p + q) + k * (k - 1) div 2)
      in
        {
          k = k, n = n,
          corr = rMat,
          volatilities = T.fromRealVector ([n, k], RealArray.vector volOut),
          covariances = T.fromRealVector ([n, k, k], RealArray.vector covOut),
          logLik = totLl,
          aic = 2.0 * nPar - 2.0 * totLl,
          bic = nPar * Math.ln (Real.fromInt n) - 2.0 * totLl
        }
      end)

  fun fitBekkGarch {limits : StatsLimits.t, diagonal : bool, maxIter : int} (y : Tensor.f64) : bekk_garch_fit =
    StatsInternal.translateBoundary (fn () =>
      let
        val () = StatsLimits.validate limits
        val (n, k, yRv) = tsCheck2d (limits, "TimeSeries.fitBekkGarch", y)
        val () =
          if k < 2 then StatsError.fail (StatsError.InvalidInput, "TimeSeries.fitBekkGarch: requires k >= 2")
          else if k > 6 then StatsError.fail (StatsError.LimitExceeded, "TimeSeries.fitBekkGarch: k > 6 exceeds BEKK limit")
          else if n < 15 then StatsError.fail (StatsError.InsufficientData, "TimeSeries.fitBekkGarch: requires n >= 15")
          else if maxIter < 1 orelse maxIter > #maxIter limits then
            StatsError.fail (StatsError.InvalidConfig, "TimeSeries.fitBekkGarch: invalid maxIter")
          else ()
        val rN = Real.fromInt n
        val meanRv = RealVector.tabulate (k, fn j =>
          let fun lp (t, s) = if t >= n then s / rN else lp (t + 1, s + RealVector.sub (yRv, t * k + j))
          in lp (0, 0.0) end)
        val epsRv = RealVector.tabulate (n * k, fn idx => RealVector.sub (yRv, idx) - RealVector.sub (meanRv, idx mod k))
        (* Unconditional sample covariance H0 *)
        val epsMat = T.fromRealVector ([n, k], epsRv)
        val h0Raw = B.gemm {transA = B.Trans, transB = B.NoTrans, alpha = 1.0 / rN, a = epsMat, b = epsMat, beta = 0.0, c = NONE}
        val h0 = T.add (T.mul (T.add (h0Raw, T.transpose2d h0Raw), T.scalar D.f64 0.5),
                        T.mul (T.identity D.f64 k, T.scalar D.f64 1.0e~6))
        val cInit = L.cholesky {uplo = L.Lower} (T.mul (h0, T.scalar D.f64 0.1))
        val cInitRv = T.toRealVector (T.contiguous cInit)

        val nC = k * (k + 1) div 2
        val nAB = if diagonal then k else k * k
        val nPar = nC + 2 * nAB
        val ln2PiK = Real.fromInt k * Math.ln (2.0 * Math.pi)

        val initTh =
          let
            val arr = RealArray.array (nPar, 0.0)
            fun fillC (i, j, pos) =
              if i >= k then ()
              else if j > i then fillC (i + 1, 0, pos)
              else (RealArray.update (arr, pos, RealVector.sub (cInitRv, i * k + j)); fillC (i, j + 1, pos + 1))
            val () = fillC (0, 0, 0)
            val () =
              if diagonal then
                let fun iLp i = if i >= k then () else (RealArray.update (arr, nC + i, 0.25); RealArray.update (arr, nC + k + i, 0.90); iLp (i + 1))
                in iLp 0 end
              else
                let fun iLp i = if i >= k then () else (RealArray.update (arr, nC + i * k + i, 0.25); RealArray.update (arr, nC + k * k + i * k + i, 0.90); iLp (i + 1))
                in iLp 0 end
          in RealArray.vector arr end

        fun unpack (th : RealVector.vector) : Tensor.f64 * Tensor.f64 * Tensor.f64 =
          let
            val cArr = RealArray.array (k * k, 0.0)
            fun fillC (i, j, pos) =
              if i >= k then ()
              else if j > i then fillC (i + 1, 0, pos)
              else (RealArray.update (cArr, i * k + j, RealVector.sub (th, pos)); fillC (i, j + 1, pos + 1))
            val () = fillC (0, 0, 0)
            val aArr = RealArray.array (k * k, 0.0)
            val bArr = RealArray.array (k * k, 0.0)
            val () =
              if diagonal then
                let fun iLp i = if i >= k then () else (RealArray.update (aArr, i * k + i, RealVector.sub (th, nC + i)); RealArray.update (bArr, i * k + i, RealVector.sub (th, nC + k + i)); iLp (i + 1))
                in iLp 0 end
              else
                let fun idxLp idx = if idx >= k * k then () else (RealArray.update (aArr, idx, RealVector.sub (th, nC + idx)); RealArray.update (bArr, idx, RealVector.sub (th, nC + k * k + idx)); idxLp (idx + 1))
                in idxLp 0 end
          in
            (T.fromRealVector ([k, k], RealArray.vector cArr),
             T.fromRealVector ([k, k], RealArray.vector aArr),
             T.fromRealVector ([k, k], RealArray.vector bArr))
          end

        fun evalBekk (th : RealVector.vector) : real * Tensor.f64 =
          let
            val (cMat, aMat, bMat) = unpack th
            val ccT = T.add (B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = cMat, b = cMat, beta = 0.0, c = NONE},
                             T.mul (T.identity D.f64 k, T.scalar D.f64 1.0e~8))
            val covOut = RealArray.array (n * k * k, 0.0)
            fun tLp (t : int, hPrev : Tensor.f64, llAcc : real) : real =
              if t >= n then llAcc
              else
                let
                  val ht =
                    if t = 0 then h0
                    else
                      let
                        val ePrev = T.fromRealVector ([k, 1], RealVector.tabulate (k, fn j => RealVector.sub (epsRv, (t - 1) * k + j)))
                        val ae = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = aMat, b = ePrev, beta = 0.0, c = NONE}
                        val termA = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = ae, b = ae, beta = 0.0, c = NONE}
                        val bh = B.gemm {transA = B.NoTrans, transB = B.NoTrans, alpha = 1.0, a = bMat, b = hPrev, beta = 0.0, c = NONE}
                        val termB = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0, a = bh, b = bMat, beta = 0.0, c = NONE}
                        val hRaw = T.add (T.add (ccT, termA), termB)
                      in T.mul (T.add (hRaw, T.transpose2d hRaw), T.scalar D.f64 0.5) end
                  val hRv = T.toRealVector (T.contiguous ht)
                  val () = let fun cp i = if i >= k * k then () else (RealArray.update (covOut, t * k * k + i, RealVector.sub (hRv, i)); cp (i + 1)) in cp 0 end
                  val chol = L.cholesky {uplo = L.Lower} ht
                  val cRv = T.toRealVector (T.contiguous chol)
                  val logDet =
                    let fun lp (i, s) = if i >= k then 2.0 * s else lp (i + 1, s + Math.ln (RealVector.sub (cRv, i * k + i)))
                    in lp (0, 0.0) end
                  val eT = T.fromRealVector ([k], RealVector.tabulate (k, fn j => RealVector.sub (epsRv, t * k + j)))
                  val wT = L.solveTriangular {uplo = L.Lower, trans = B.NoTrans, unitDiag = false} (chol, eT)
                  val wRv = T.toRealVector (T.contiguous wT)
                  val quad = RealVector.foldl (fn (v, s) => s + v * v) 0.0 wRv
                  val llT = ~0.5 * (ln2PiK + logDet + quad)
                in tLp (t + 1, ht, llAcc + llT) end
            val ll = tLp (0, h0, 0.0)
          in (ll, T.fromRealVector ([n, k, k], RealArray.vector covOut)) end

        fun negLl (th : RealVector.vector) : real =
          (let val (ll, _) = evalBekk th
           in if Real.isFinite ll then ~ll else 1.0e12 end)
          handle TensorError.TensorError _ => 1.0e12

        fun fdGrad (th : RealVector.vector) : RealVector.vector =
          RealVector.tabulate (nPar, fn idx =>
            let
              val vj = RealVector.sub (th, idx)
              val eps = 1.0e~5 * Real.max (1.0, Real.abs vj)
              val vp = RealVector.tabulate (nPar, fn i => if i = idx then vj + eps else RealVector.sub (th, i))
              val vm = RealVector.tabulate (nPar, fn i => if i = idx then vj - eps else RealVector.sub (th, i))
            in (negLl vp - negLl vm) / (2.0 * eps) end)

        val opt =
          Optimize.lbfgs {
            objective = negLl, grad = fdGrad, initial = initTh,
            historySize = Int.min (10, nPar + 2), gradTol = 1.0e~4, stepTol = 1.0e~8, maxIter = maxIter
          }
          handle MathError.Error _ =>
            {params = initTh, objective = negLl initTh, iterations = 0, converged = false}
        val bestTh = if #objective opt <= negLl initTh then #params opt else initTh
        val (cHat, aHat, bHat) = unpack bestTh
        val (llHat, covsFin) = evalBekk bestTh
        val rPar = Real.fromInt nPar
      in
        {
          k = k, n = n, diagonal = diagonal,
          cMat = cHat, aMat = aHat, bMat = bHat,
          covariances = covsFin,
          logLik = llHat,
          aic = 2.0 * rPar - 2.0 * llHat,
          bic = rPar * Math.ln rN - 2.0 * llHat,
          converged = #converged opt
        }
      end)

  (* ---- Muller / Zumbach-Muller Inhomogeneous Time Series Iterated EMA (`G13ME`/`G13MF`) ---- *)

  fun inhomogeneousEma {tau : real, order : int, interp : inhomo_interp} {times : RealVector.vector, values : RealVector.vector} =
    StatsInternal.translateBoundary (fn () =>
      let
        val n = RealVector.length times
        val () =
          if n < 1 then StatsError.fail (StatsError.EmptyData, "TimeSeries.inhomogeneousEma: empty series")
          else if RealVector.length values <> n then
            StatsError.fail (StatsError.ShapeMismatch, "TimeSeries.inhomogeneousEma: times and values length mismatch")
          else if not (Real.isFinite tau) orelse tau <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "TimeSeries.inhomogeneousEma: tau must be finite and > 0")
          else if order < 1 orelse order > 32 then
            StatsError.fail (StatsError.InvalidConfig, "TimeSeries.inhomogeneousEma: order must lie in [1, 32]")
          else if not (RealVector.all Real.isFinite times) orelse not (RealVector.all Real.isFinite values) then
            StatsError.fail (StatsError.NonFiniteInput, "TimeSeries.inhomogeneousEma: non-finite input")
          else ()
        val () =
          let
            fun chk i =
              if i >= n then ()
              else if RealVector.sub (times, i) < RealVector.sub (times, i - 1) then
                StatsError.fail (StatsError.InvalidInput, "TimeSeries.inhomogeneousEma: times must be non-decreasing")
              else chk (i + 1)
          in chk 1 end

        (* Single-pass Muller EMA over arbitrary input values with exact Zumbach-Muller alpha/nu weights *)
        fun singleEma (inp : RealVector.vector) : RealVector.vector =
          let
            val out = RealArray.array (n, 0.0)
            val () = RealArray.update (out, 0, RealVector.sub (inp, 0))
            fun lp i =
              if i >= n then ()
              else
                let
                  val dt = RealVector.sub (times, i) - RealVector.sub (times, i - 1)
                  val alpha = dt / tau
                  val mu = Math.exp (~alpha)
                  val nu =
                    case interp of
                      InterpNext => 0.0
                    | InterpPrevious => 1.0
                    | InterpLinear => if alpha <= 1.0e~7 then 1.0 - 0.5 * alpha else ~(Special.expm1 (~alpha)) / alpha
                  val ePrev = RealArray.sub (out, i - 1)
                  val zPrev = RealVector.sub (inp, i - 1)
                  val zCur = RealVector.sub (inp, i)
                  val eCur = mu * ePrev + (nu - mu) * zPrev + (1.0 - nu) * zCur
                in
                  RealArray.update (out, i, eCur);
                  lp (i + 1)
                end
            val () = lp 1
          in RealArray.vector out end

        (* Iterated EMA stages 1..order *)
        val stagesArr = RealArray.array (order * n, 0.0)
        fun iterStages (m : int, cur : RealVector.vector) : RealVector.vector =
          if m >= order then cur
          else
            let
              val nxt = singleEma cur
              fun cp i = if i >= n then () else (RealArray.update (stagesArr, m * n + i, RealVector.sub (nxt, i)); cp (i + 1))
              val () = cp 0
            in iterStages (m + 1, nxt) end
        val finalEma = iterStages (0, values)

        (* Realized inhomogeneous volatility sqrt(max(0, EMA(z^2) - EMA(z)^2)) *)
        val sqVals = RealVector.map (fn v => v * v) values
        val emaSq =
          let
            fun lp (m, cur) = if m >= order then cur else lp (m + 1, singleEma cur)
          in lp (0, sqVals) end
        val vol = RealVector.tabulate (n, fn i =>
          let val e1 = RealVector.sub (finalEma, i) val e2 = RealVector.sub (emaSq, i)
          in Math.sqrt (Real.max (0.0, e2 - e1 * e1)) end)
      in
        {
          ema = finalEma,
          emaStages = T.fromRealVector ([order, n], RealArray.vector stagesArr),
          volatility = vol
        }
      end)
end
