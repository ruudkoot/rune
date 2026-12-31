(* Censored and grouped univariate MLE with profile-likelihood confidence
   intervals, Huber Proposal-2 simultaneous location/scale M-estimation,
   trimmed and Winsorized means, and Peirce's outlier criterion (`G07`,
   docs/plans/math/nag/stats-g.md, P8.M2).

   Implements: STATS_ROBUST *)
structure StatsRobust :> STATS_ROBUST =
struct
  datatype censor_obs =
      ObsExact of real
    | ObsRight of real
    | ObsLeft of real
    | ObsInterval of real * real

  type censored_fit = {
    family : string,
    paramNames : string vector,
    params : RealVector.vector,
    se : RealVector.vector,
    profileCi : (real * real) vector,
    logLik : real,
    aic : real,
    bic : real,
    nObs : int,
    nExact : int,
    nCensored : int,
    converged : bool
  }

  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}
  val sqrt2 = Math.sqrt 2.0
  val invSqrt2Pi = 1.0 / Math.sqrt (2.0 * Math.pi)
  val lnSqrt2Pi = 0.5 * Math.ln (2.0 * Math.pi)
  val translateBoundary = StatsInternal.translateBoundary

  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  fun checkConfLevel (name : string, cl : real) : unit =
    if not (Real.isFinite cl) orelse cl <= 0.0 orelse cl >= 1.0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ ": confLevel must lie in (0, 1)")
    else ()

  fun checkIterTol (name : string, maxIter : int, tol : real) : unit =
    if maxIter < 1 orelse maxIter > #maxIter StatsLimits.default then
      StatsError.fail (StatsError.InvalidConfig, name ^ ": maxIter out of range")
    else if not (Real.isFinite tol) orelse tol <= 0.0 then
      StatsError.fail (StatsError.InvalidConfig, name ^ ": tol must be > 0")
    else ()

  (* Finite-difference gradient of scalar function f : R^2 -> R *)
  fun grad2 (f : real * real -> real) (x : real, y : real) : real * real =
    let
      val hx = 1.0e~6 * Real.max (1.0, Real.abs x)
      val hy = 1.0e~6 * Real.max (1.0, Real.abs y)
      val gx = (f (x + hx, y) - f (x - hx, y)) / (2.0 * hx)
      val gy = (f (x, y + hy) - f (x, y - hy)) / (2.0 * hy)
    in (gx, gy) end

  (* Numerical Hessian of negative log-likelihood -> observed Fisher SEs for 2 parameters *)
  fun hessianSe2 (negLl : real * real -> real, p0 : real, p1 : real) : real * real =
    let
      val h0 = 1.0e~5 * Real.max (1.0, Real.abs p0)
      val h1 = 1.0e~5 * Real.max (1.0, Real.abs p1)
      val f00 = negLl (p0, p1)
      val d00 = (negLl (p0 + h0, p1) - 2.0 * f00 + negLl (p0 - h0, p1)) / (h0 * h0)
      val d11 = (negLl (p0, p1 + h1) - 2.0 * f00 + negLl (p0, p1 - h1)) / (h1 * h1)
      val d01 = (negLl (p0 + h0, p1 + h1) - negLl (p0 + h0, p1 - h1)
                 - negLl (p0 - h0, p1 + h1) + negLl (p0 - h0, p1 - h1)) / (4.0 * h0 * h1)
      val det = d00 * d11 - d01 * d01
    in
      if Real.isFinite det andalso det > 1.0e~20 andalso d00 > 0.0 andalso d11 > 0.0 then
        (Math.sqrt (d11 / det), Math.sqrt (d00 / det))
      else
        (if d00 > 1.0e~20 then 1.0 / Math.sqrt d00 else Real.posInf,
         if d11 > 1.0e~20 then 1.0 / Math.sqrt d11 else Real.posInf)
    end

  (* Profile-likelihood confidence interval for theta0 (or theta1) given unconstrained MLE *)
  fun profileCi1D (profileLl : real -> real, mle : real, se : real, maxLl : real,
                   critHalf : real, loBound : real option, hiBound : real option) : real * real =
    let
      val target = maxLl - critHalf
      val step0 = if Real.isFinite se andalso se > 1.0e~8 then se else 0.2 * Real.max (1.0, Real.abs mle)
      fun clampLo x = case loBound of NONE => x | SOME lb => Real.max (lb, x)
      fun clampHi x = case hiBound of NONE => x | SOME ub => Real.min (ub, x)
      fun findSide (dir : real) : real =
        let
          fun bracket (s : real, k : int) : real * real =
            let
              val cand = if dir < 0.0 then clampLo (mle - s) else clampHi (mle + s)
              val v = profileLl cand
            in
              if v <= target orelse k >= 25 then (mle, cand)
              else if (dir < 0.0 andalso case loBound of SOME lb => Real.<= (cand, lb + 1.0e~12) | NONE => false)
                      orelse (dir > 0.0 andalso case hiBound of SOME ub => Real.>= (cand, ub - 1.0e~12) | NONE => false) then
                (mle, cand)
              else bracket (2.0 * s, k + 1)
            end
          val (a, b) = bracket (1.5 * step0, 0)
          val fb = profileLl b - target
        in
          if not (Real.isFinite fb) orelse fb > 0.0 then b
          else
            let
              val (lo, hi) = if a < b then (a, b) else (b, a)
            in
              #root (Optimize.brent {
                f = fn x => profileLl x - target,
                a = lo,
                b = hi,
                tol = 1.0e~7,
                maxIter = 80
              })
              handle MathError.Error _ => b
            end
        end
    in
      (findSide ~1.0, findSide 1.0)
    end

  fun max1D (f : real -> real, init : real, step : real) : real =
    let
      val lo = init - 6.0 * step
      val hi = init + 6.0 * step
      val r =
        Optimize.brentMin {
          f = fn x => ~(f x),
          a = lo,
          b = hi,
          tol = 1.0e~8,
          maxIter = 80
        }
        handle MathError.Error _ => {argMin = init, value = ~(f init), iterations = 0, converged = false}
    in
      ~(#value r)
    end

  fun validateObs (name : string, posOnly : bool, obs : censor_obs vector) : int * int * int * real list =
    let
      val n = Vector.length obs
      val () =
        if n < 2 then StatsError.fail (StatsError.InsufficientData, name ^ ": requires at least 2 observations")
        else ()
      fun scan (i, nEx, nCen, reps) =
        if i >= n then (n, nEx, nCen, reps)
        else
          case Vector.sub (obs, i) of
            ObsExact x =>
              if not (Real.isFinite x) then StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite exact obs")
              else if posOnly andalso x <= 0.0 then StatsError.fail (StatsError.InvalidInput, name ^ ": exact obs must be > 0")
              else scan (i + 1, nEx + 1, nCen, x :: reps)
          | ObsRight c =>
              if not (Real.isFinite c) then StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite right bound")
              else if posOnly andalso c < 0.0 then StatsError.fail (StatsError.InvalidInput, name ^ ": right bound must be >= 0")
              else scan (i + 1, nEx, nCen + 1, c :: reps)
          | ObsLeft c =>
              if not (Real.isFinite c) then StatsError.fail (StatsError.NonFiniteInput, name ^ ": non-finite left bound")
              else if posOnly andalso c <= 0.0 then StatsError.fail (StatsError.InvalidInput, name ^ ": left bound must be > 0")
              else scan (i + 1, nEx, nCen + 1, c :: reps)
          | ObsInterval (lo, hi) =>
              if Real.isNan lo orelse Real.isNan hi orelse lo >= hi then
                StatsError.fail (StatsError.InvalidInput, name ^ ": invalid interval bounds (require lo < hi)")
              else if posOnly andalso lo < 0.0 then
                StatsError.fail (StatsError.InvalidInput, name ^ ": interval lower bound must be >= 0")
              else
                let val rep =
                  if Real.isFinite lo andalso Real.isFinite hi then 0.5 * (lo + hi)
                  else if Real.isFinite lo then lo
                  else if Real.isFinite hi then hi
                  else 0.0
                in scan (i + 1, nEx, nCen + 1, rep :: reps) end
    in scan (0, 0, 0, []) end

  (* ---- 1. Censored & Grouped Normal MLE (`G07BB`) ---- *)

  fun fitCensoredNormal {obs : censor_obs vector, confLevel : real, maxIter : int, tol : real} : censored_fit =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel ("StatsRobust.fitCensoredNormal", confLevel)
        val () = checkIterTol ("StatsRobust.fitCensoredNormal", maxIter, tol)
        val (n, nEx, nCen, reps) = validateObs ("StatsRobust.fitCensoredNormal", false, obs)
        val repVec = Vector.fromList reps
        val summ = Stats.summarize repVec
        val mu0 = #mean summ
        val sd0 = Real.max (1.0e~3, if #sd summ > 1.0e~6 then #sd summ else 1.0)

        fun logLikNormal (mu : real, logSig : real) : real =
          if not (Real.isFinite mu) orelse not (Real.isFinite logSig) orelse logSig < ~30.0 orelse logSig > 30.0 then
            ~1.0e100
          else
            let
              val sigma = Math.exp logSig
              fun lp (i, acc) =
                if i >= n then acc
                else
                  let
                    val term =
                      case Vector.sub (obs, i) of
                        ObsExact x =>
                          let val z = (x - mu) / sigma in ~lnSqrt2Pi - logSig - 0.5 * z * z end
                      | ObsRight c => Special.logNdtr (~((c - mu) / sigma))
                      | ObsLeft c => Special.logNdtr ((c - mu) / sigma)
                      | ObsInterval (lo, hi) =>
                          let
                            val plo = if Real.isFinite lo then Dist.cdf stdNormal ((lo - mu) / sigma) else 0.0
                            val phi = if Real.isFinite hi then Dist.cdf stdNormal ((hi - mu) / sigma) else 1.0
                            val diff = phi - plo
                          in
                            if diff <= 1.0e~300 then
                              if Real.isFinite hi andalso (hi - mu) / sigma < ~6.0 then Special.logNdtr ((hi - mu) / sigma)
                              else if Real.isFinite lo andalso (lo - mu) / sigma > 6.0 then Special.logNdtr (~((lo - mu) / sigma))
                              else ~690.0
                            else Math.ln diff
                          end
                  in lp (i + 1, acc + term) end
            in lp (0, 0.0) end

        fun negLl (v : RealVector.vector) : real =
          ~(logLikNormal (RealVector.sub (v, 0), RealVector.sub (v, 1)))
        fun phiPdf z = if Real.abs z > 38.0 then 0.0 else invSqrt2Pi * Math.exp (~0.5 * z * z)
        fun invMillsR z = if z > 8.0 then z + 1.0 / (z + 2.0 / z) else phiPdf z / Real.max (1.0e~300, Dist.sf stdNormal z)
        fun invMillsL z = if z < ~8.0 then ~z - 1.0 / (~z + 2.0 / (~z)) else phiPdf z / Real.max (1.0e~300, Dist.cdf stdNormal z)
        fun negGrad (v : RealVector.vector) : RealVector.vector =
          let
            val mu = RealVector.sub (v, 0)
            val logSig = RealVector.sub (v, 1)
            val sigma = Math.exp logSig
            fun lp (i, gMu, gLs) =
              if i >= n then RealVector.fromList [~gMu, ~gLs]
              else
                let
                  val (dm, ds) =
                    case Vector.sub (obs, i) of
                      ObsExact x =>
                        let val z = (x - mu) / sigma
                        in (z / sigma, ~1.0 + z * z) end
                    | ObsRight c =>
                        let val z = (c - mu) / sigma val r = invMillsR z
                        in (r / sigma, z * r) end
                    | ObsLeft c =>
                        let val z = (c - mu) / sigma val r = invMillsL z
                        in (~r / sigma, ~(z * r)) end
                    | ObsInterval (lo, hi) =>
                        let
                          val plo = if Real.isFinite lo then Dist.cdf stdNormal ((lo - mu) / sigma) else 0.0
                          val phi = if Real.isFinite hi then Dist.cdf stdNormal ((hi - mu) / sigma) else 1.0
                          val diff = Real.max (1.0e~300, phi - plo)
                          val dLo = if Real.isFinite lo then phiPdf ((lo - mu) / sigma) else 0.0
                          val dHi = if Real.isFinite hi then phiPdf ((hi - mu) / sigma) else 0.0
                          val zLoD = if Real.isFinite lo then ((lo - mu) / sigma) * dLo else 0.0
                          val zHiD = if Real.isFinite hi then ((hi - mu) / sigma) * dHi else 0.0
                        in (~(dHi - dLo) / (sigma * diff), ~(zHiD - zLoD) / diff) end
                in lp (i + 1, gMu + dm, gLs + ds) end
          in lp (0, 0.0, 0.0) end

        val opt = Optimize.lbfgs {
          objective = negLl,
          grad = negGrad,
          initial = RealVector.fromList [mu0, Math.ln sd0],
          historySize = 10,
          gradTol = tol,
          stepTol = 1.0e~15,
          maxIter = maxIter
        }
        val muHat = RealVector.sub (#params opt, 0)
        val lsHat = RealVector.sub (#params opt, 1)
        val gFin = negGrad (#params opt)
        val gNormFin = Real.max (Real.abs (RealVector.sub (gFin, 0)), Real.abs (RealVector.sub (gFin, 1)))
        val isConv = #converged opt orelse gNormFin <= Real.max (tol, 1.0e~6)
        val sigHat = Math.exp lsHat
        val maxLl = ~(#objective opt)
        val (seMu, seLogSig) = hessianSe2 (fn (a, b) => ~(logLikNormal (a, b)), muHat, lsHat)
        val seSig = sigHat * seLogSig
        val critHalf = 0.5 * Dist.quantile (Dist.ChiSquare {df = 1.0}) confLevel
        val ciMu = profileCi1D (fn m => max1D (fn ls => logLikNormal (m, ls), lsHat, Real.max (0.1, seLogSig)),
                                muHat, seMu, maxLl, critHalf, NONE, NONE)
        val (ciLsLo, ciLsHi) = profileCi1D (fn ls => max1D (fn m => logLikNormal (m, ls), muHat, Real.max (0.1 * sigHat, seMu)),
                                            lsHat, seLogSig, maxLl, critHalf, SOME ~20.0, SOME 20.0)
        val rN = Real.fromInt n
      in
        {
          family = "Normal",
          paramNames = Vector.fromList ["mu", "sigma"],
          params = RealVector.fromList [muHat, sigHat],
          se = RealVector.fromList [seMu, seSig],
          profileCi = Vector.fromList [ciMu, (Math.exp ciLsLo, Math.exp ciLsHi)],
          logLik = maxLl,
          aic = 4.0 - 2.0 * maxLl,
          bic = 2.0 * Math.ln rN - 2.0 * maxLl,
          nObs = n,
          nExact = nEx,
          nCensored = nCen,
          converged = isConv
        }
      end)

  fun fitGroupedNormal {edges : RealVector.vector, counts : int vector, confLevel : real, maxIter : int, tol : real}
      : censored_fit =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel ("StatsRobust.fitGroupedNormal", confLevel)
        val () = checkIterTol ("StatsRobust.fitGroupedNormal", maxIter, tol)
        val k = Vector.length counts
        val () =
          if k < 2 orelse RealVector.length edges <> k + 1 then
            StatsError.fail (StatsError.ShapeMismatch,
              "StatsRobust.fitGroupedNormal: need k >= 2 bins and length(edges) = k + 1")
          else ()
        val () =
          let
            fun chk i =
              if i >= k then ()
              else
                let
                  val e0 = RealVector.sub (edges, i)
                  val e1 = RealVector.sub (edges, i + 1)
                  val c = Vector.sub (counts, i)
                in
                  if Real.isNan e0 orelse Real.isNan e1 orelse e0 >= e1 then
                    StatsError.fail (StatsError.InvalidInput, "StatsRobust.fitGroupedNormal: edges must be strictly increasing")
                  else if c < 0 then
                    StatsError.fail (StatsError.InvalidInput, "StatsRobust.fitGroupedNormal: counts must be >= 0")
                  else chk (i + 1)
                end
          in chk 0 end
        val totN = Vector.foldl (op +) 0 counts
        val () =
          if totN < 2 then StatsError.fail (StatsError.InsufficientData, "StatsRobust.fitGroupedNormal: total count < 2")
          else ()
        (* Compute initial guess from bin midpoints directly so weighted log-likelihood is O(k), not O(totN). *)
        val (mu0, sd0) =
          let
            fun mid i =
              let val lo = RealVector.sub (edges, i) val hi = RealVector.sub (edges, i + 1)
              in
                if Real.isFinite lo andalso Real.isFinite hi then 0.5 * (lo + hi)
                else if Real.isFinite hi then hi - 1.0
                else if Real.isFinite lo then lo + 1.0
                else 0.0
              end
            val sumX =
              let fun lp (i, s) = if i >= k then s else lp (i + 1, s + Real.fromInt (Vector.sub (counts, i)) * mid i)
              in lp (0, 0.0) end
            val m = sumX / Real.fromInt totN
            val sumSq =
              let fun lp (i, s) = if i >= k then s else let val d = mid i - m in lp (i + 1, s + Real.fromInt (Vector.sub (counts, i)) * d * d) end
              in lp (0, 0.0) end
          in (m, Real.max (1.0e~3, Math.sqrt (sumSq / Real.fromInt (totN - 1)))) end

        fun logLikGrouped (mu : real, logSig : real) : real =
          if not (Real.isFinite mu) orelse not (Real.isFinite logSig) orelse logSig < ~30.0 orelse logSig > 30.0 then
            ~1.0e100
          else
            let
              val sigma = Math.exp logSig
              fun lp (i, acc) =
                if i >= k then acc
                else
                  let val c = Vector.sub (counts, i)
                  in
                    if c = 0 then lp (i + 1, acc)
                    else
                      let
                        val lo = RealVector.sub (edges, i)
                        val hi = RealVector.sub (edges, i + 1)
                        val plo = if Real.isFinite lo then Dist.cdf stdNormal ((lo - mu) / sigma) else 0.0
                        val phi = if Real.isFinite hi then Dist.cdf stdNormal ((hi - mu) / sigma) else 1.0
                        val diff = phi - plo
                        val lpBin =
                          if diff <= 1.0e~300 then
                            if Real.isFinite hi andalso (hi - mu) / sigma < ~6.0 then Special.logNdtr ((hi - mu) / sigma)
                            else if Real.isFinite lo andalso (lo - mu) / sigma > 6.0 then Special.logNdtr (~((lo - mu) / sigma))
                            else ~690.0
                          else Math.ln diff
                      in lp (i + 1, acc + Real.fromInt c * lpBin) end
                  end
            in lp (0, 0.0) end

        fun phiPdfG z = if Real.abs z > 38.0 then 0.0 else invSqrt2Pi * Math.exp (~0.5 * z * z)
        fun gradGrouped (v : RealVector.vector) : RealVector.vector =
          let
            val mu = RealVector.sub (v, 0)
            val logSig = RealVector.sub (v, 1)
            val sigma = Math.exp logSig
            fun lp (i, gMu, gLs) =
              if i >= k then RealVector.fromList [~gMu, ~gLs]
              else
                let val c = Vector.sub (counts, i)
                in
                  if c = 0 then lp (i + 1, gMu, gLs)
                  else
                    let
                      val lo = RealVector.sub (edges, i)
                      val hi = RealVector.sub (edges, i + 1)
                      val plo = if Real.isFinite lo then Dist.cdf stdNormal ((lo - mu) / sigma) else 0.0
                      val phi = if Real.isFinite hi then Dist.cdf stdNormal ((hi - mu) / sigma) else 1.0
                      val diff = Real.max (1.0e~300, phi - plo)
                      val dLo = if Real.isFinite lo then phiPdfG ((lo - mu) / sigma) else 0.0
                      val dHi = if Real.isFinite hi then phiPdfG ((hi - mu) / sigma) else 0.0
                      val zLoD = if Real.isFinite lo then ((lo - mu) / sigma) * dLo else 0.0
                      val zHiD = if Real.isFinite hi then ((hi - mu) / sigma) * dHi else 0.0
                      val rc = Real.fromInt c
                    in lp (i + 1, gMu + rc * (~(dHi - dLo) / (sigma * diff)), gLs + rc * (~(zHiD - zLoD) / diff)) end
                end
          in lp (0, 0.0, 0.0) end

        val opt = Optimize.lbfgs {
          objective = fn v => ~(logLikGrouped (RealVector.sub (v, 0), RealVector.sub (v, 1))),
          grad = gradGrouped,
          initial = RealVector.fromList [mu0, Math.ln sd0],
          historySize = 10,
          gradTol = tol,
          stepTol = 1.0e~15,
          maxIter = maxIter
        }
        val muHat = RealVector.sub (#params opt, 0)
        val lsHat = RealVector.sub (#params opt, 1)
        val gFinG = gradGrouped (#params opt)
        val gNormFinG = Real.max (Real.abs (RealVector.sub (gFinG, 0)), Real.abs (RealVector.sub (gFinG, 1)))
        val isConvG = #converged opt orelse gNormFinG <= Real.max (tol, 1.0e~6)
        val sigHat = Math.exp lsHat
        val maxLl = ~(#objective opt)
        val (seMu, seLogSig) = hessianSe2 (fn (a, b) => ~(logLikGrouped (a, b)), muHat, lsHat)
        val seSig = sigHat * seLogSig
        val critHalf = 0.5 * Dist.quantile (Dist.ChiSquare {df = 1.0}) confLevel
        val ciMu = profileCi1D (fn m => max1D (fn ls => logLikGrouped (m, ls), lsHat, Real.max (0.1, seLogSig)),
                                muHat, seMu, maxLl, critHalf, NONE, NONE)
        val (ciLsLo, ciLsHi) = profileCi1D (fn ls => max1D (fn m => logLikGrouped (m, ls), muHat, Real.max (0.1 * sigHat, seMu)),
                                            lsHat, seLogSig, maxLl, critHalf, SOME ~20.0, SOME 20.0)
        val rN = Real.fromInt totN
      in
        {
          family = "GroupedNormal",
          paramNames = Vector.fromList ["mu", "sigma"],
          params = RealVector.fromList [muHat, sigHat],
          se = RealVector.fromList [seMu, seSig],
          profileCi = Vector.fromList [ciMu, (Math.exp ciLsLo, Math.exp ciLsHi)],
          logLik = maxLl,
          aic = 4.0 - 2.0 * maxLl,
          bic = 2.0 * Math.ln rN - 2.0 * maxLl,
          nObs = totN,
          nExact = 0,
          nCensored = totN,
          converged = isConvG
        }
      end)

  (* ---- 2. Censored Weibull MLE (`G07BE`) ---- *)

  fun fitCensoredWeibull {obs : censor_obs vector, confLevel : real, maxIter : int, tol : real} : censored_fit =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel ("StatsRobust.fitCensoredWeibull", confLevel)
        val () = checkIterTol ("StatsRobust.fitCensoredWeibull", maxIter, tol)
        val (n, nEx, nCen, reps) = validateObs ("StatsRobust.fitCensoredWeibull", true, obs)
        val posReps = List.filter (fn x => x > 0.0) reps
        val lam0 =
          if List.null posReps then 1.0
          else Real.max (1.0e~3, #mean (Stats.summarize (Vector.fromList posReps)))
        val k0 = 1.5

        fun logLikWeibull (logK : real, logLam : real) : real =
          if not (Real.isFinite logK) orelse not (Real.isFinite logLam)
             orelse logK < ~10.0 orelse logK > 10.0 orelse logLam < ~30.0 orelse logLam > 30.0 then
            ~1.0e100
          else
            let
              val k = Math.exp logK
              val lam = Math.exp logLam
              fun surv x = if x <= 0.0 then 1.0 else Math.exp (~(Math.pow (x / lam, k)))
              fun lp (i, acc) =
                if i >= n then acc
                else
                  let
                    val term =
                      case Vector.sub (obs, i) of
                        ObsExact x =>
                          let val u = x / lam
                          in logK - logLam + (k - 1.0) * Math.ln u - Math.pow (u, k) end
                      | ObsRight c => if c <= 0.0 then 0.0 else ~(Math.pow (c / lam, k))
                      | ObsLeft c =>
                          let val p = ~(Special.expm1 (~(Math.pow (c / lam, k))))
                          in Math.ln (Real.max (1.0e~300, p)) end
                      | ObsInterval (lo, hi) =>
                          let
                            val sLo = if Real.isFinite lo andalso lo > 0.0 then surv lo else 1.0
                            val sHi = if Real.isFinite hi then surv hi else 0.0
                          in Math.ln (Real.max (1.0e~300, sLo - sHi)) end
                  in lp (i + 1, acc + term) end
            in lp (0, 0.0) end

        val opt = Optimize.lbfgs {
          objective = fn v => ~(logLikWeibull (RealVector.sub (v, 0), RealVector.sub (v, 1))),
          grad = fn v =>
            let val (g0, g1) = grad2 (fn (a, b) => ~(logLikWeibull (a, b))) (RealVector.sub (v, 0), RealVector.sub (v, 1))
            in RealVector.fromList [g0, g1] end,
          initial = RealVector.fromList [Math.ln k0, Math.ln lam0],
          historySize = 10,
          gradTol = Real.max (tol, 1.0e~6),
          stepTol = 1.0e~12,
          maxIter = maxIter
        }
        val lkHat = RealVector.sub (#params opt, 0)
        val llHat = RealVector.sub (#params opt, 1)
        val kHat = Math.exp lkHat
        val lamHat = Math.exp llHat
        val maxLl = ~(#objective opt)
        val (seLk, seLl) = hessianSe2 (fn (a, b) => ~(logLikWeibull (a, b)), lkHat, llHat)
        val critHalf = 0.5 * Dist.quantile (Dist.ChiSquare {df = 1.0}) confLevel
        val (ciLkLo, ciLkHi) = profileCi1D (fn lk => max1D (fn ll => logLikWeibull (lk, ll), llHat, Real.max (0.1, seLl)),
                                            lkHat, seLk, maxLl, critHalf, SOME ~8.0, SOME 8.0)
        val (ciLlLo, ciLlHi) = profileCi1D (fn ll => max1D (fn lk => logLikWeibull (lk, ll), lkHat, Real.max (0.1, seLk)),
                                            llHat, seLl, maxLl, critHalf, SOME ~25.0, SOME 25.0)
        val rN = Real.fromInt n
      in
        {
          family = "Weibull",
          paramNames = Vector.fromList ["shape", "scale"],
          params = RealVector.fromList [kHat, lamHat],
          se = RealVector.fromList [kHat * seLk, lamHat * seLl],
          profileCi = Vector.fromList [(Math.exp ciLkLo, Math.exp ciLkHi), (Math.exp ciLlLo, Math.exp ciLlHi)],
          logLik = maxLl,
          aic = 4.0 - 2.0 * maxLl,
          bic = 2.0 * Math.ln rN - 2.0 * maxLl,
          nObs = n,
          nExact = nEx,
          nCensored = nCen,
          converged = #converged opt
        }
      end)

  (* ---- 3. Censored Generalized Pareto (GPD) MLE ---- *)

  fun fitCensoredGpd {obs : censor_obs vector, threshold : real, confLevel : real, maxIter : int, tol : real}
      : censored_fit =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel ("StatsRobust.fitCensoredGpd", confLevel)
        val () = checkIterTol ("StatsRobust.fitCensoredGpd", maxIter, tol)
        val () =
          if not (Real.isFinite threshold) then
            StatsError.fail (StatsError.NonFiniteInput, "StatsRobust.fitCensoredGpd: threshold must be finite")
          else ()
        val n = Vector.length obs
        val () =
          if n < 2 then StatsError.fail (StatsError.InsufficientData, "StatsRobust.fitCensoredGpd: requires >= 2 obs")
          else ()
        (* Shift observations to exceedances y = x - threshold >= 0 *)
        val exObs = Vector.tabulate (n, fn i =>
          case Vector.sub (obs, i) of
            ObsExact x =>
              if not (Real.isFinite x) orelse x < threshold then
                StatsError.fail (StatsError.InvalidInput, "StatsRobust.fitCensoredGpd: exact obs < threshold")
              else ObsExact (x - threshold)
          | ObsRight c =>
              if not (Real.isFinite c) orelse c < threshold then
                StatsError.fail (StatsError.InvalidInput, "StatsRobust.fitCensoredGpd: right bound < threshold")
              else ObsRight (c - threshold)
          | ObsLeft c =>
              if not (Real.isFinite c) orelse c <= threshold then
                StatsError.fail (StatsError.InvalidInput, "StatsRobust.fitCensoredGpd: left bound <= threshold")
              else ObsLeft (c - threshold)
          | ObsInterval (lo, hi) =>
              if Real.isNan lo orelse Real.isNan hi orelse lo >= hi orelse lo < threshold then
                StatsError.fail (StatsError.InvalidInput, "StatsRobust.fitCensoredGpd: invalid interval above threshold")
              else ObsInterval (lo - threshold, if Real.isFinite hi then hi - threshold else Real.posInf))
        val (_, nEx, nCen, reps) = validateObs ("StatsRobust.fitCensoredGpd", false, exObs)
        val meanEx = Real.max (1.0e~3, #mean (Stats.summarize (Vector.fromList reps)))

        fun logLikGpd (logSig : real, xi : real) : real =
          if not (Real.isFinite logSig) orelse not (Real.isFinite xi)
             orelse logSig < ~25.0 orelse logSig > 25.0 orelse xi < ~0.49 orelse xi > 5.0 then
            ~1.0e100
          else
            let
              val sigma = Math.exp logSig
              fun logSurv y =
                if y <= 0.0 then SOME 0.0
                else if Real.abs xi < 1.0e~7 then SOME (~y / sigma)
                else
                  let val t = 1.0 + xi * y / sigma
                  in if t <= 0.0 then NONE else SOME (~(1.0 / xi) * Math.ln t) end
              fun lp (i, acc) =
                if i >= n then acc
                else
                  let
                    val termOpt =
                      case Vector.sub (exObs, i) of
                        ObsExact y =>
                          if Real.abs xi < 1.0e~7 then SOME (~logSig - y / sigma)
                          else
                            let val t = 1.0 + xi * y / sigma
                            in if t <= 0.0 then NONE else SOME (~logSig - (1.0 + 1.0 / xi) * Math.ln t) end
                      | ObsRight c => logSurv c
                      | ObsLeft c =>
                          (case logSurv c of
                             NONE => SOME 0.0
                           | SOME ls => SOME (Math.ln (Real.max (1.0e~300, ~(Special.expm1 ls)))))
                      | ObsInterval (lo, hi) =>
                          let
                            val sLo = case logSurv lo of NONE => 0.0 | SOME ls => Math.exp ls
                            val sHi = if Real.isFinite hi then (case logSurv hi of NONE => 0.0 | SOME ls => Math.exp ls) else 0.0
                          in
                            if sLo - sHi <= 0.0 then NONE
                            else SOME (Math.ln (Real.max (1.0e~300, sLo - sHi)))
                          end
                  in
                    case termOpt of
                      NONE => ~1.0e100
                    | SOME t => lp (i + 1, acc + t)
                  end
            in lp (0, 0.0) end

        val opt = Optimize.nelderMead {
          objective = fn v => ~(logLikGpd (RealVector.sub (v, 0), RealVector.sub (v, 1))),
          initial = RealVector.fromList [Math.ln meanEx, 0.1],
          step = RealVector.fromList [0.25, 0.15],
          tol = tol,
          maxIter = Int.max (200, maxIter)
        }
        val lsHat = RealVector.sub (#params opt, 0)
        val xiHat = RealVector.sub (#params opt, 1)
        val sigHat = Math.exp lsHat
        val maxLl = ~(#objective opt)
        val (seLs, seXi) = hessianSe2 (fn (a, b) => ~(logLikGpd (a, b)), lsHat, xiHat)
        val critHalf = 0.5 * Dist.quantile (Dist.ChiSquare {df = 1.0}) confLevel
        val (ciLsLo, ciLsHi) = profileCi1D (fn ls => max1D (fn xi => logLikGpd (ls, xi), xiHat, Real.max (0.05, seXi)),
                                            lsHat, seLs, maxLl, critHalf, SOME ~20.0, SOME 20.0)
        val ciXi = profileCi1D (fn xi => max1D (fn ls => logLikGpd (ls, xi), lsHat, Real.max (0.1, seLs)),
                                xiHat, seXi, maxLl, critHalf, SOME ~0.48, SOME 4.9)
        val rN = Real.fromInt n
      in
        {
          family = "GPD",
          paramNames = Vector.fromList ["scale", "shape"],
          params = RealVector.fromList [sigHat, xiHat],
          se = RealVector.fromList [sigHat * seLs, seXi],
          profileCi = Vector.fromList [(Math.exp ciLsLo, Math.exp ciLsHi), ciXi],
          logLik = maxLl,
          aic = 4.0 - 2.0 * maxLl,
          bic = 2.0 * Math.ln rN - 2.0 * maxLl,
          nObs = n,
          nExact = nEx,
          nCensored = nCen,
          converged = #converged opt
        }
      end)

  (* ---- 4. Huber Proposal-2 Simultaneous Location/Scale M-Estimator (`G07DB`) ---- *)

  fun huberProposal2 {k : real, maxIter : int, tol : real} (xs : real vector) =
    translateBoundary (fn () =>
      let
        val () = checkIterTol ("StatsRobust.huberProposal2", maxIter, tol)
        val () =
          if not (Real.isFinite k) orelse k <= 0.0 then
            StatsError.fail (StatsError.InvalidConfig, "StatsRobust.huberProposal2: k must be finite and > 0")
          else ()
        val n = Vector.length xs
        val () =
          if n < 2 then StatsError.fail (StatsError.InsufficientData, "StatsRobust.huberProposal2: requires >= 2 obs")
          else if Vector.all Real.isFinite xs then ()
          else StatsError.fail (StatsError.NonFiniteInput, "StatsRobust.huberProposal2: non-finite values")
        val summ = Stats.summarize xs
        val mu0 = #median summ
        val s0 = #mad summ / 0.6744897501960817
        val () =
          if s0 <= 1.0e~15 then
            StatsError.fail (StatsError.InvalidInput, "StatsRobust.huberProposal2: MAD scale is zero")
          else ()
        (* Exact beta(k) = E[psi_k(Z)^2] = (2 Phi(k) - 1) - 2 k phi(k) + 2 k^2 (1 - Phi(k)) *)
        val phiK = Dist.cdf stdNormal k
        val pdfK = invSqrt2Pi * Math.exp (~0.5 * k * k)
        val betaK = (2.0 * phiK - 1.0) - 2.0 * k * pdfK + 2.0 * k * k * (1.0 - phiK)
        val rN = Real.fromInt n
        val denomScale = Real.fromInt (n - 1) * betaK

        fun loop (it : int, mu : real, s : real) =
          if it >= maxIter then (mu, s, it, false)
          else
            let
              val lo = mu - k * s
              val hi = mu + k * s
              val sumW =
                let
                  fun lp (i, sw) =
                    if i >= n then sw
                    else lp (i + 1, sw + clamp (lo, hi, Vector.sub (xs, i)))
                in lp (0, 0.0) end
              val muNew = sumW / rN
              val sumSqW =
                let
                  fun lp (i, ssq) =
                    if i >= n then ssq
                    else
                      let val d = clamp (lo, hi, Vector.sub (xs, i)) - muNew
                      in lp (i + 1, ssq + d * d) end
                in lp (0, 0.0) end
              val sNew = Math.sqrt (Real.max (1.0e~30, sumSqW / denomScale))
            in
              if Real.abs (muNew - mu) <= tol * Real.max (1.0, sNew)
                 andalso Real.abs (sNew - s) <= tol * Real.max (1.0, sNew) then
                (muNew, sNew, it + 1, true)
              else
                loop (it + 1, muNew, sNew)
            end
        val (muHat, sHat, iters, conv) = loop (0, mu0, s0)
        (* Asymptotic variance of Huber location: s^2 * E[psi^2] / (n * P(|Z| <= k)^2) *)
        val (sumPsi2, nIn) =
          let
            fun lp (i, s2, cnt) =
              if i >= n then (s2, cnt)
              else
                let val z = (Vector.sub (xs, i) - muHat) / sHat
                in
                  if Real.abs z <= k then lp (i + 1, s2 + z * z, cnt + 1)
                  else lp (i + 1, s2 + k * k, cnt)
                end
          in lp (0, 0.0, 0) end
        val pIn = Real.max (1.0 / rN, Real.fromInt nIn / rN)
        val seLoc = sHat * Math.sqrt ((sumPsi2 / rN) / (rN * pIn * pIn))
      in
        {
          location = muHat,
          scale = sHat,
          seLocation = seLoc,
          iterations = iters,
          converged = conv
        }
      end)

  (* ---- 5. Trimmed & Winsorized Means (`G07DD`) ---- *)

  fun sortRealsVec (xs : real vector) : real vector =
    let
      val arr = Array.tabulate (Vector.length xs, fn i => Vector.sub (xs, i))
      val () = ArraySort.sortInPlace Real.compare arr
    in Array.vector arr end

  fun trimmedMean {trim : real, confLevel : real} (xs : real vector) =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel ("StatsRobust.trimmedMean", confLevel)
        val () =
          if not (Real.isFinite trim) orelse trim < 0.0 orelse trim >= 0.5 then
            StatsError.fail (StatsError.InvalidConfig, "StatsRobust.trimmedMean: trim must lie in [0.0, 0.5)")
          else ()
        val n = Vector.length xs
        val () =
          if n < 2 then StatsError.fail (StatsError.InsufficientData, "StatsRobust.trimmedMean: requires >= 2 obs")
          else if Vector.all Real.isFinite xs then ()
          else StatsError.fail (StatsError.NonFiniteInput, "StatsRobust.trimmedMean: non-finite values")
        val s = sortRealsVec xs
        val g = Real.floor (trim * Real.fromInt n)
        val m = n - 2 * g
        val () =
          if m < 2 then
            StatsError.fail (StatsError.InsufficientData,
              "StatsRobust.trimmedMean: fewer than 2 observations remain after trimming")
          else ()
        val tMean =
          let fun lp (i, acc) = if i >= n - g then acc / Real.fromInt m else lp (i + 1, acc + Vector.sub (s, i))
          in lp (g, 0.0) end
        (* Winsorized variance for exact Tukey-McLaughlin SE *)
        val loVal = Vector.sub (s, g)
        val hiVal = Vector.sub (s, n - 1 - g)
        val wVec = Vector.tabulate (n, fn i =>
          if i < g then loVal else if i >= n - g then hiVal else Vector.sub (s, i))
        val wMean = Vector.foldl (op +) 0.0 wVec / Real.fromInt n
        val wSsq = Vector.foldl (fn (v, acc) => acc + (v - wMean) * (v - wMean)) 0.0 wVec
        val sW2 = wSsq / Real.fromInt (n - 1)
        val df = m - 1
        val gamma = Real.fromInt g / Real.fromInt n
        val se = Math.sqrt sW2 / ((1.0 - 2.0 * gamma) * Math.sqrt (Real.fromInt n))
        val tCrit = Dist.quantile (Dist.StudentT {df = Real.fromInt df}) (0.5 + 0.5 * confLevel)
      in
        {
          mean = tMean,
          se = se,
          df = df,
          ciLo = tMean - tCrit * se,
          ciHi = tMean + tCrit * se,
          nTrimmedEach = g
        }
      end)

  fun winsorizedMean {trim : real, confLevel : real} (xs : real vector) =
    translateBoundary (fn () =>
      let
        val () = checkConfLevel ("StatsRobust.winsorizedMean", confLevel)
        val () =
          if not (Real.isFinite trim) orelse trim < 0.0 orelse trim >= 0.5 then
            StatsError.fail (StatsError.InvalidConfig, "StatsRobust.winsorizedMean: trim must lie in [0.0, 0.5)")
          else ()
        val n = Vector.length xs
        val () =
          if n < 2 then StatsError.fail (StatsError.InsufficientData, "StatsRobust.winsorizedMean: requires >= 2 obs")
          else if Vector.all Real.isFinite xs then ()
          else StatsError.fail (StatsError.NonFiniteInput, "StatsRobust.winsorizedMean: non-finite values")
        val s = sortRealsVec xs
        val g = Real.floor (trim * Real.fromInt n)
        val m = n - 2 * g
        val () =
          if m < 2 then
            StatsError.fail (StatsError.InsufficientData,
              "StatsRobust.winsorizedMean: fewer than 2 uncapped observations")
          else ()
        val loVal = Vector.sub (s, g)
        val hiVal = Vector.sub (s, n - 1 - g)
        val wVec = Vector.tabulate (n, fn i =>
          if i < g then loVal else if i >= n - g then hiVal else Vector.sub (s, i))
        val wMean = Vector.foldl (op +) 0.0 wVec / Real.fromInt n
        val wSsq = Vector.foldl (fn (v, acc) => acc + (v - wMean) * (v - wMean)) 0.0 wVec
        val sW2 = wSsq / Real.fromInt (n - 1)
        val df = m - 1
        val se = (Real.fromInt (n - 1) / Real.fromInt df) * Math.sqrt (sW2 / Real.fromInt n)
        val tCrit = Dist.quantile (Dist.StudentT {df = Real.fromInt df}) (0.5 + 0.5 * confLevel)
      in
        {
          mean = wMean,
          variance = sW2,
          se = se,
          df = df,
          ciLo = wMean - tCrit * se,
          ciHi = wMean + tCrit * se,
          nWinsorizedEach = g
        }
      end)

  (* ---- 6. Peirce's Criterion Outlier Detection ---- *)

  (* Solves Ross (2003) / Peirce (1852) exact equation for critical z-ratio x(N, nOut, nParams). *)
  fun peirceCriticalR (nTot : int, nOut : int, nParams : int) : real =
    let
      val rN = Real.fromInt nTot
      val rK = Real.fromInt nOut
      val rM = Real.fromInt nParams
      val logQ = (rK * Math.ln rK + (rN - rK) * Math.ln (rN - rK)) / rN - Math.ln rN
      val nLogQ = rN * logQ
      val denom = rN - rK
      val coeff = (rN - rM - rK) / rK
      (* Fixed-point / root equation: x^2 - 1 - coeff * (1 - lambda^2) = 0,
         where ln(lambda) = (N ln Q - k ln(erfc(x / sqrt 2))) / (N - k). *)
      fun f (x : real) : real =
        let
          val logR = Math.ln 2.0 + Special.logNdtr (~x)
          val logLam = (nLogQ - rK * logR) / denom
          val lam2 = if logLam > 300.0 then 1.0e260 else Math.exp (2.0 * logLam)
        in
          x * x - 1.0 - coeff * (1.0 - lam2)
        end
      val xMax = Math.sqrt (Real.max (1.0, 1.0 + coeff))
    in
      if coeff <= 0.0 then 1.0
      else
        let
          val r =
            Optimize.brent {
              f = f,
              a = 1.0e~6,
              b = xMax - 1.0e~9,
              tol = 1.0e~11,
              maxIter = 100
            }
            handle MathError.Error _ => {root = xMax, value = 0.0, iterations = 0, converged = false}
        in
          #root r
        end
    end

  fun peirceOutlierTest {nParams : int, maxOutliers : int option} (xs : real vector) =
    translateBoundary (fn () =>
      let
        val n = Vector.length xs
        val () =
          if nParams < 1 then
            StatsError.fail (StatsError.InvalidConfig, "StatsRobust.peirceOutlierTest: nParams must be >= 1")
          else if n <= nParams + 1 then
            StatsError.fail (StatsError.InsufficientData,
              "StatsRobust.peirceOutlierTest: requires n > nParams + 1 observations")
          else if Vector.all Real.isFinite xs then ()
          else StatsError.fail (StatsError.NonFiniteInput, "StatsRobust.peirceOutlierTest: non-finite values")
        val summ = Stats.summarize xs
        val mu = #mean summ
        val sd = #sd summ
        val () =
          if sd <= 1.0e~15 then
            StatsError.fail (StatsError.InvalidInput, "StatsRobust.peirceOutlierTest: zero sample variance")
          else ()
        val maxK =
          case maxOutliers of
            NONE => Int.min (n - nParams - 1, Int.max (1, n div 3))
          | SOME m =>
              if m < 1 orelse m >= n - nParams then
                StatsError.fail (StatsError.InvalidConfig,
                  "StatsRobust.peirceOutlierTest: maxOutliers must lie in [1, n - nParams - 1]")
              else m
        (* Sort observation indices by descending |x_i - mu| / sd *)
        val zPairs = Array.tabulate (n, fn i => (Real.abs (Vector.sub (xs, i) - mu) / sd, i))
        val () = ArraySort.sortInPlace (fn ((a, ia), (b, ib)) =>
          case Real.compare (b, a) of EQUAL => Int.compare (ia, ib) | ord => ord) zPairs

        (* Iteratively test k = 1, 2, ... suspect observations until the k-th fails Peirce's threshold *)
        fun testK (k : int, lastAccepted : int, lastCut : real) =
          if k > maxK then (lastAccepted, lastCut)
          else
            let
              val cut = peirceCriticalR (n, k, nParams)
              val zk = #1 (Array.sub (zPairs, k - 1))
            in
              if zk > cut then testK (k + 1, k, cut)
              else (lastAccepted, if lastAccepted = 0 then cut else lastCut)
            end
        val (nOut, cutoffZ) = testK (1, 0, peirceCriticalR (n, 1, nParams))
        val outIdxs = Array.tabulate (nOut, fn i => #2 (Array.sub (zPairs, i)))
        val () = ArraySort.sortInPlace Int.compare outIdxs
      in
        {
          outlierIndices = Array.vector outIdxs,
          cutoffZ = cutoffZ,
          mean = mu,
          sd = sd,
          nOutliers = nOut
        }
      end)
end
