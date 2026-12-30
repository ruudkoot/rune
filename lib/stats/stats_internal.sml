(* Internal shared utilities for `lib/stats` (unexported):
   boundary exception translation, `lib/fft`-backed autocovariance and spectral
   window parsing, `Stats`-backed quantiles/medians/MAD, Box-Muller normal
   sampling, GLM link functions, and column-equilibrated pivoted QR least
   squares. *)
structure StatsInternal =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure B = Blas
  structure L = Lapack

  val twoPi = 2.0 * Math.pi
  val sqrt2 = Math.sqrt 2.0
  val invSqrt2Pi = 1.0 / Math.sqrt (2.0 * Math.pi)
  val madNormConst = 0.6744897501960817
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  (* ---- Boundary Exception Translation ---- *)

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
                 | TensorError.NotSymmetric => StatsError.InvalidInput
                 | TensorError.SingularMatrix => StatsError.SingularMatrix
                 | TensorError.ConvergenceFailure => StatsError.ConvergenceFailure
                 | TensorError.LimitExceeded => StatsError.LimitExceeded
                 | _ => StatsError.InvalidInput
             in
               StatsError.fail (sc, message)
             end
         | SparseError.SparseError {code, message} =>
             let
               val sc =
                 case code of
                   SparseError.NonFiniteInput => StatsError.NonFiniteInput
                 | SparseError.DimensionMismatch => StatsError.ShapeMismatch
                 | SparseError.IndexOutOfBounds => StatsError.ShapeMismatch
                 | SparseError.NotSquare => StatsError.ShapeMismatch
                 | SparseError.NotPositiveDefinite => StatsError.SingularMatrix
                 | SparseError.SingularMatrix => StatsError.SingularMatrix
                 | SparseError.Breakdown => StatsError.SingularMatrix
                 | SparseError.ConvergenceFailure => StatsError.ConvergenceFailure
                 | SparseError.LimitExceeded => StatsError.LimitExceeded
                 | SparseError.FillLimitExceeded => StatsError.LimitExceeded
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
         | FftError.FftError {code, message, ...} =>
             let
               val sc =
                 case code of
                   FftError.NonFiniteInput => StatsError.NonFiniteInput
                 | FftError.InvalidAxis => StatsError.ShapeMismatch
                 | FftError.InvalidShape => StatsError.ShapeMismatch
                 | FftError.ShapeMismatch => StatsError.ShapeMismatch
                 | FftError.LimitExceeded => StatsError.LimitExceeded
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
         | Domain => StatsError.fail (StatsError.InvalidInput, "numerical domain error")
         | Subscript => StatsError.fail (StatsError.ShapeMismatch, "index out of bounds")
         | Size => StatsError.fail (StatsError.LimitExceeded, "size limit exceeded")

  (* ---- FFT-Backed Autocovariance & Spectral Window Mapping ---- *)

  fun fftLimits (lim : StatsLimits.t) : FftError.limits =
    let
      val def = FftError.defaultLimits
    in
      {
        maxElements = IntInf.max (IntInf.fromInt (#maxSamples lim), #maxElements def),
        maxPlanBytes = IntInf.max (#maxBytes lim, #maxPlanBytes def),
        maxRank = #maxRank def,
        maxNufftGrid = #maxNufftGrid def,
        maxSegments = Int.max (#maxSamples lim, #maxSegments def),
        maxWaveletLevel = #maxWaveletLevel def
      }
    end

  fun parseSpectralWindow (name : string) : SpectralWindow.window_kind =
    let
      val wName = String.implode (List.map Char.toLower (String.explode name))
    in
      if wName = "hann" orelse wName = "hanning" then SpectralWindow.Hann
      else if wName = "hamming" then SpectralWindow.Hamming
      else if wName = "blackman" then SpectralWindow.Blackman
      else if wName = "rect" orelse wName = "boxcar" orelse wName = "rectangular" then SpectralWindow.Boxcar
      else StatsError.fail (StatsError.InvalidConfig, "unsupported spectral window: " ^ name)
    end

  (* Biased sample linear autocovariance gamma_hat(k) = (1/N) sum_{t=0}^{N-1-k} (x_t - mean)(x_{t+k} - mean)
     computed in O(N log N) via zero-padded real FFT in `lib/fft`. *)
  fun autocovarianceFft (x : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length x
    in
      if n = 0 then
        StatsError.fail (StatsError.EmptyData, "StatsInternal.autocovarianceFft: empty input vector")
      else if n > #maxSamples StatsLimits.default then
        StatsError.fail (StatsError.LimitExceeded, "StatsInternal.autocovarianceFft: input length exceeds maxSamples")
      else
        let
          fun chk i =
            if i >= n then ()
            else if Real.isFinite (RealVector.sub (x, i)) then chk (i + 1)
            else StatsError.fail (StatsError.NonFiniteInput, "StatsInternal.autocovarianceFft: non-finite value")
          val () = chk 0
          val sum0 = RealVector.foldl (op +) 0.0 x
          val mean0 = sum0 / Real.fromInt n
          val corrSum = RealVector.foldl (fn (v, acc) => acc + (v - mean0)) 0.0 x
          val mean = mean0 + corrSum / Real.fromInt n
          val mInf = IntInf.* (IntInf.fromInt 2, IntInf.fromInt n)
          val () =
            if mInf > IntInf.fromInt (#maxSamples StatsLimits.default * 2) then
              StatsError.fail (StatsError.LimitExceeded, "StatsInternal.autocovarianceFft: FFT size exceeds limit")
            else ()
          val m = FftPlan.nextFastLen (IntInf.toInt mInf)
          val plan = FftPlan.planRfftWithLimits (fftLimits StatsLimits.default) m
          val scratch = FftPlan.allocRfftScratch plan
          val padArr = RealArray.array (m, 0.0)
          fun fill i =
            if i >= n then ()
            else (
              RealArray.update (padArr, i, RealVector.sub (x, i) - mean);
              fill (i + 1)
            )
          val () = fill 0
          val half = m div 2 + 1
          val specArr = RealArray.array (2 * half, 0.0)
          val () = FftPlan.execRfftInto (plan, scratch) {norm = FftPlan.Unnormalized}
                     {src = RealArray.vector padArr, dst = specArr}
          fun sqLoop k =
            if k >= half then ()
            else
              let
                val re = RealArray.sub (specArr, 2 * k)
                val im = RealArray.sub (specArr, 2 * k + 1)
              in
                RealArray.update (specArr, 2 * k, re * re + im * im);
                RealArray.update (specArr, 2 * k + 1, 0.0);
                sqLoop (k + 1)
              end
          val () = sqLoop 0
          val outArr = RealArray.array (m, 0.0)
          val () = FftPlan.execIrfftInto (plan, scratch) {norm = FftPlan.Backward}
                     {src = RealArray.vector specArr, dst = outArr}
          val invN = 1.0 / Real.fromInt n
        in
          RealVector.tabulate (n, fn k => RealArray.sub (outArr, k) * invN)
        end
    end

  (* ---- Quantiles, Medians, MAD & Sorting (via `Stats` & `ArraySort`) ---- *)

  fun sortRealVec (v : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length v
      fun chk i =
        if i >= n then ()
        else if Real.isNan (RealVector.sub (v, i)) then
          StatsError.fail (StatsError.NonFiniteInput, "StatsInternal.sortRealVec: NaN value")
        else chk (i + 1)
      val () = chk 0
      val arr = Array.tabulate (n, fn i => RealVector.sub (v, i))
      val () = ArraySort.sortInPlace Real.compare arr
    in
      RealVector.tabulate (n, fn i => Array.sub (arr, i))
    end

  fun realVecToVec (v : RealVector.vector) : real vector =
    Vector.tabulate (RealVector.length v, fn i => RealVector.sub (v, i))

  fun quantileR7 (v : RealVector.vector, p : real) : real =
    Stats.quantile Stats.R7 (realVecToVec v, p)

  fun quantilesR7 (v : RealVector.vector, ps : real vector) : real vector =
    Stats.quantiles Stats.R7 (realVecToVec v, ps)

  fun median (v : RealVector.vector) : real =
    Stats.quantile Stats.R7 (realVecToVec v, 0.5)

  fun madScale (r : RealVector.vector) : real =
    if RealVector.length r = 0 then 1.0e~12
    else
      let val s = Stats.summarize (realVecToVec r)
      in Real.max (1.0e~12, #mad s / madNormConst) end

  fun madCenteredZero (r : RealVector.vector) : real =
    if RealVector.length r = 0 then 1.0e~12
    else
      let
        val absR = Vector.tabulate (RealVector.length r, fn i => Real.abs (RealVector.sub (r, i)))
        val med = Stats.quantile Stats.R7 (absR, 0.5)
      in
        Real.max (1.0e~12, med / madNormConst)
      end

  fun quantileSortedR7 (sorted : RealVector.vector, p : real) : real =
    let
      val n = RealVector.length sorted
    in
      if Real.isNan p then
        StatsError.fail (StatsError.NonFiniteInput, "StatsInternal.quantileSortedR7: NaN probability")
      else if n <= 0 then 0.0
      else if n = 1 then RealVector.sub (sorted, 0)
      else
        let
          val pc = if p < 0.0 then 0.0 else if p > 1.0 then 1.0 else p
          val pos = pc * Real.fromInt (n - 1)
          val lo = Int.max (0, Int.min (n - 1, Real.floor pos))
          val hi = Int.min (n - 1, lo + 1)
          val frac = pos - Real.fromInt lo
          val vlo = RealVector.sub (sorted, lo)
          val vhi = RealVector.sub (sorted, hi)
        in
          if lo = hi then vlo
          else (1.0 - frac) * vlo + frac * vhi
        end
    end

  fun quantileSortedArrR7 (sorted : RealArray.array, n : int, p : real) : real =
    if Real.isNan p then
      StatsError.fail (StatsError.NonFiniteInput, "StatsInternal.quantileSortedArrR7: NaN probability")
    else if n <= 0 then 0.0
    else if n = 1 then RealArray.sub (sorted, 0)
    else
      let
        val pc = if p < 0.0 then 0.0 else if p > 1.0 then 1.0 else p
        val pos = pc * Real.fromInt (n - 1)
        val lo = Int.max (0, Int.min (n - 1, Real.floor pos))
        val hi = Int.min (n - 1, lo + 1)
        val frac = pos - Real.fromInt lo
        val vlo = RealArray.sub (sorted, lo)
        val vhi = RealArray.sub (sorted, hi)
      in
        if lo = hi then vlo
        else vlo + frac * (vhi - vlo)
      end

  fun medianSorted (sv : RealVector.vector) : real =
    let
      val n = RealVector.length sv
    in
      if n = 0 then 0.0
      else if n mod 2 = 1 then RealVector.sub (sv, n div 2)
      else 0.5 * (RealVector.sub (sv, n div 2 - 1) + RealVector.sub (sv, n div 2))
    end

  fun medianSortedVec (s : real vector) : real =
    let
      val n = Vector.length s
    in
      if n = 0 then 0.0
      else if n mod 2 = 1 then Vector.sub (s, n div 2)
      else 0.5 * (Vector.sub (s, n div 2 - 1) + Vector.sub (s, n div 2))
    end

  (* ---- Box-Muller Standard Normal Sampling ---- *)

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

  fun randn (rng : Random.gen) : real * Random.gen =
    let val (z1, _, rng') = randnPair rng
    in (z1, rng') end

  fun randnVec (d : int, rng : Random.gen) : RealVector.vector * Random.gen =
    let
      val arr = RealArray.array (d, 0.0)
      fun loop (i, r) =
        if i >= d then r
        else if i + 1 < d then
          let val (z1, z2, r') = randnPair r
          in
            RealArray.update (arr, i, z1);
            RealArray.update (arr, i + 1, z2);
            loop (i + 2, r')
          end
        else
          let val (z1, r') = randn r
          in
            RealArray.update (arr, i, z1);
            r'
          end
      val rng' = loop (0, rng)
    in
      (RealArray.vector arr, rng')
    end

  (* ---- Shared GLM Link Functions ---- *)

  datatype eff_link =
      ELIdentity
    | ELLog
    | ELLogit
    | ELProbit
    | ELCloglog
    | ELCauchit
    | ELInverse
    | ELInverseSq
    | ELSqrt
    | ELPower of real

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun safeExp (x : real) : real =
    if x > 700.0 then Math.exp 700.0
    else if x < ~700.0 then 0.0
    else Math.exp x

  fun linkEta (el : eff_link, mu : real) : real =
    case el of
      ELIdentity => mu
    | ELLog => Math.ln mu
    | ELLogit => Special.logit mu
    | ELProbit => Dist.quantile stdNormal mu
    | ELCloglog => Math.ln (~(Special.log1p (~mu)))
    | ELCauchit => Math.tan (Math.pi * (mu - 0.5))
    | ELInverse => 1.0 / mu
    | ELInverseSq => 1.0 / (mu * mu)
    | ELSqrt => Math.sqrt mu
    | ELPower q => Math.pow (mu, q)

  fun linkInv (el : eff_link, eta : real) : real option =
    if not (Real.isFinite eta) then NONE
    else
      case el of
        ELIdentity => SOME eta
      | ELLog =>
          if eta > 500.0 orelse eta < ~500.0 then NONE
          else SOME (Math.exp eta)
      | ELLogit =>
          SOME (clamp (1.0e~15, 1.0 - 1.0e~15, Special.expit eta))
      | ELProbit =>
          SOME (clamp (1.0e~15, 1.0 - 1.0e~15, 0.5 * Special.erfc (~eta / sqrt2)))
      | ELCloglog =>
          if eta > 3.6 then SOME (1.0 - 1.0e~15)
          else if eta < ~500.0 then SOME 1.0e~15
          else SOME (clamp (1.0e~15, 1.0 - 1.0e~15, ~(Special.expm1 (~(Math.exp eta)))))
      | ELCauchit =>
          SOME (clamp (1.0e~15, 1.0 - 1.0e~15, 0.5 + Math.atan eta / Math.pi))
      | ELInverse =>
          if Real.abs eta <= 1.0e~300 then NONE
          else
            let val v = 1.0 / eta
            in if Real.isFinite v then SOME v else NONE end
      | ELInverseSq =>
          if eta <= 0.0 then NONE
          else
            let val v = 1.0 / Math.sqrt eta
            in if Real.isFinite v then SOME v else NONE end
      | ELSqrt =>
          if eta <= 0.0 then NONE
          else
            let val v = eta * eta
            in if Real.isFinite v then SOME v else NONE end
      | ELPower q =>
          if eta <= 0.0 orelse Real.== (q, 0.0) then NONE
          else
            let val v = Math.pow (eta, 1.0 / q)
            in if Real.isFinite v andalso v > 0.0 then SOME v else NONE end

  fun linkDeriv (el : eff_link, eta : real, mu : real) : real =
    case el of
      ELIdentity => 1.0
    | ELLog => mu
    | ELLogit =>
        let val p = Special.expit eta
        in Real.max (1.0e~30, p * (1.0 - p)) end
    | ELProbit => Real.max (1.0e~300, invSqrt2Pi * safeExp (~0.5 * eta * eta))
    | ELCloglog =>
        if eta > 4.3 then 1.0e~30
        else if eta < ~500.0 then 0.0
        else Real.max (1.0e~30, Math.exp (eta - Math.exp eta))
    | ELCauchit => 1.0 / (Math.pi * (1.0 + eta * eta))
    | ELInverse => ~(mu * mu)
    | ELInverseSq => ~0.5 * mu * mu * mu
    | ELSqrt => 2.0 * eta
    | ELPower q =>
        if Real.== (q, 0.0) orelse Real.== (eta, 0.0) then 0.0
        else mu / (q * eta)

  fun linkSecondDeriv (el : eff_link, eta : real, mu : real) : real =
    case el of
      ELIdentity => 0.0
    | ELLog => mu
    | ELLogit =>
        let val p = Special.expit eta
        in p * (1.0 - p) * (1.0 - 2.0 * p) end
    | ELProbit => ~(eta * invSqrt2Pi * safeExp (~0.5 * eta * eta))
    | ELCloglog =>
        if eta > 6.5 orelse eta < ~500.0 then 0.0
        else let val e = Math.exp eta in (1.0 - e) * Math.exp (eta - e) end
    | ELCauchit =>
        let val d = 1.0 + eta * eta
        in ~2.0 * eta / (Math.pi * d * d) end
    | ELInverse => 2.0 * mu * mu * mu
    | ELInverseSq => 0.75 * mu * mu * mu * mu * mu
    | ELSqrt => 2.0
    | ELPower q =>
        if Real.== (q, 0.0) then 0.0
        else ((1.0 - q) / (q * q)) * Math.pow (mu, 1.0 - 2.0 * q)

  (* ---- Shared Column-Equilibrated Pivoted QR Least Squares ---- *)

  datatype col_scale_mode =
      ColNorm
    | ColMax
    | CustomScale of RealVector.vector

  type qr_ls_result = {
    rank : int,
    perm : int vector,
    aliased : bool vector,
    beta : RealVector.vector,
    bMat : RealVector.vector,
    leverage : RealVector.vector,
    fitted : RealVector.vector,
    resid : RealVector.vector,
    rss : real
  }

  fun isColConstant (n : int, p : int, xv : RealVector.vector, j : int) : bool =
    if n <= 1 then true
    else
      let
        val v0 = RealVector.sub (xv, j)
        val tol = 1.0e~12 * Real.max (1.0, Real.abs v0)
        fun loop i =
          if i >= n then true
          else if Real.abs (RealVector.sub (xv, i * p + j) - v0) <= tol then loop (i + 1)
          else false
      in
        loop 1
      end

  fun qrLeastSquares {
    n : int,
    p : int,
    x : RealVector.vector,
    y : RealVector.vector,
    sqrtWeights : RealVector.vector option,
    scaleMode : col_scale_mode,
    rankTolFloor : real,
    checkR00Floor : bool,
    computeFit : bool
  } : qr_ls_result =
    if p = 0 then
      let
        val emptyRV = RealVector.fromList []
        val fittedVec = if computeFit then RealVector.tabulate (n, fn _ => 0.0) else emptyRV
        val residVec = if computeFit then y else emptyRV
        val rss = if computeFit then RealVector.foldl (fn (e, acc) => acc + e * e) 0.0 residVec else 0.0
      in
        {
          rank = 0,
          perm = Vector.fromList [],
          aliased = Vector.fromList [],
          beta = emptyRV,
          bMat = emptyRV,
          leverage = RealVector.tabulate (n, fn _ => 0.0),
          fitted = fittedVec,
          resid = residVec,
          rss = rss
        }
      end
    else
      let
        val (xw, yw) =
          case sqrtWeights of
            NONE => (x, y)
          | SOME sqrtW =>
              (RealVector.tabulate (n * p, fn idx =>
                 RealVector.sub (sqrtW, idx div p) * RealVector.sub (x, idx)),
               RealVector.tabulate (n, fn i =>
                 RealVector.sub (sqrtW, i) * RealVector.sub (y, i)))
        val colScale =
          case scaleMode of
            CustomScale sc => sc
          | ColNorm =>
              RealVector.tabulate (p, fn j =>
                let
                  fun loop (i, ss) =
                    if i >= n then Math.sqrt ss
                    else let val v = RealVector.sub (xw, i * p + j) in loop (i + 1, ss + v * v) end
                in loop (0, 0.0) end)
          | ColMax =>
              RealVector.tabulate (p, fn j =>
                let
                  fun loop (i, mx) =
                    if i >= n then mx
                    else loop (i + 1, Real.max (mx, Real.abs (RealVector.sub (xw, i * p + j))))
                in loop (0, 0.0) end)
        val xScaled = T.fromRealVector ([n, p], RealVector.tabulate (n * p, fn idx =>
          let val s = RealVector.sub (colScale, idx mod p)
          in if Real.== (s, 0.0) then 0.0 else RealVector.sub (xw, idx) / s end))
        val {q, r, perm} = L.qrPivoted {mode = L.QrReduced} xScaled
        val permV = T.toVector perm
        val permVec = Vector.tabulate (p, fn j => Int64.toInt (Vector.sub (permV, j)))
        val rv = T.toRealVector r
        val kMax = Int.min (n, p)
        val r00Abs = Real.abs (RealVector.sub (rv, 0))
        val rankTol = Real.max (rankTolFloor, Real.fromInt (Int.max (n, p)) * 2.220446049250313e~14)
        val rank =
          if Real.== (r00Abs, 0.0) orelse (checkR00Floor andalso r00Abs <= rankTol) then 0
          else
            let
              fun cnt k =
                if k >= kMax then kMax
                else if Real.abs (RealVector.sub (rv, k * p + k)) <= rankTol * r00Abs then k
                else cnt (k + 1)
            in cnt 0 end
        val aliasedArr = Array.array (p, true)
        val () =
          let fun m j = if j >= rank then () else (Array.update (aliasedArr, Vector.sub (permVec, j), false); m (j + 1))
          in m 0 end
        val aliasedVec = Array.vector aliasedArr
        val betaArr = RealArray.array (p, 0.0)
        val bArr = RealArray.array (p * p, 0.0)
        val levArr = RealArray.array (n, 0.0)
        val () =
          if rank = 0 then ()
          else
            let
              val qRed = T.slice (q, [T.All, T.Range {start = SOME 0, stop = SOME rank, step = SOME 1}])
              val rRed = T.slice (r, [T.Range {start = SOME 0, stop = SOME rank, step = SOME 1},
                                       T.Range {start = SOME 0, stop = SOME rank, step = SOME 1}])
              val yTen = T.fromRealVector ([n], yw)
              val qty = B.mv (T.transpose2d qRed, yTen)
              val bP = L.solveTriangular {uplo = L.Upper, trans = B.NoTrans, unitDiag = false} (rRed, qty)
              val bpV = T.toRealVector bP
              fun fillB j =
                if j >= rank then ()
                else
                  let
                    val orig = Vector.sub (permVec, j)
                    val s = RealVector.sub (colScale, orig)
                  in
                    RealArray.update (betaArr, orig, if Real.== (s, 0.0) then 0.0 else RealVector.sub (bpV, j) / s);
                    fillB (j + 1)
                  end
              val () = fillB 0
              val eyeR = T.identity D.f64 rank
              val rInv = L.solveTriangular {uplo = L.Upper, trans = B.NoTrans, unitDiag = false} (rRed, eyeR)
              val rInvV = T.toRealVector rInv
              val rInvUnscaled = T.fromRealVector ([rank, rank], RealVector.tabulate (rank * rank, fn idx =>
                let
                  val row = idx div rank
                  val s = RealVector.sub (colScale, Vector.sub (permVec, row))
                in
                  if Real.== (s, 0.0) then 0.0 else RealVector.sub (rInvV, idx) / s
                end))
              val bActive = B.gemm {transA = B.NoTrans, transB = B.Trans, alpha = 1.0,
                                    a = rInvUnscaled, b = rInvUnscaled, beta = 0.0, c = NONE}
              val baV = T.toRealVector bActive
              fun fillBMat a =
                if a >= rank then ()
                else
                  let
                    val oa = Vector.sub (permVec, a)
                    fun fillC c =
                      if c >= rank then ()
                      else
                        let val oc = Vector.sub (permVec, c)
                        in
                          RealArray.update (bArr, oa * p + oc, RealVector.sub (baV, a * rank + c));
                          fillC (c + 1)
                        end
                  in fillC 0; fillBMat (a + 1) end
              val () = fillBMat 0
              val qRedV = T.toRealVector qRed
              fun fillLev i =
                if i >= n then ()
                else
                  let
                    fun ss (k, acc) =
                      if k >= rank then acc
                      else let val v = RealVector.sub (qRedV, i * rank + k) in ss (k + 1, acc + v * v) end
                  in
                    RealArray.update (levArr, i, clamp (0.0, 1.0, ss (0, 0.0)));
                    fillLev (i + 1)
                  end
            in
              fillLev 0
            end
        val betaVec = RealArray.vector betaArr
        val (fittedVec, residVec, rss) =
          if not computeFit then
            (RealVector.fromList [], RealVector.fromList [], 0.0)
          else
            let
              val fv = RealVector.tabulate (n, fn i =>
                let
                  fun dot (j, acc) =
                    if j >= p then acc
                    else dot (j + 1, acc + RealVector.sub (x, i * p + j) * RealVector.sub (betaVec, j))
                in dot (0, 0.0) end)
              val rv = RealVector.tabulate (n, fn i => RealVector.sub (y, i) - RealVector.sub (fv, i))
              val rSum =
                case sqrtWeights of
                  NONE => RealVector.foldl (fn (e, acc) => acc + e * e) 0.0 rv
                | SOME sqrtW =>
                    let
                      fun wLoop (i, acc) =
                        if i >= n then acc
                        else
                          let val we = RealVector.sub (sqrtW, i) * RealVector.sub (rv, i)
                          in wLoop (i + 1, acc + we * we) end
                    in wLoop (0, 0.0) end
            in
              (fv, rv, rSum)
            end
      in
        {
          rank = rank,
          perm = permVec,
          aliased = aliasedVec,
          beta = betaVec,
          bMat = RealArray.vector bArr,
          leverage = RealArray.vector levArr,
          fitted = fittedVec,
          resid = residVec,
          rss = rss
        }
      end
end
