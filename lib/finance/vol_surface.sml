(* Arbitrage-aware implied volatility surfaces: total-variance interpolation,
   Gatheral SVI, Hagan SABR (lognormal Black and normal Bachelier), FX Delta
   risk-reversal/butterfly smile inversion, Dupire local volatility, and
   calendar/butterfly no-arbitrage checks
   (docs/plans/lib/finance.md, M3). *)

(* Implements: VOL_SURFACE *)
structure VolSurface :> VOL_SURFACE =
struct
  datatype vol_quote_type =
      LognormalBlack
    | NormalBachelier

  type svi_params = {a : real, b : real, rho : real, m : real, sigma : real}

  type sabr_params = {alpha : real, beta : real, rho : real, nu : real}

  type fx_delta_slice = {
    expiry : real,
    forward : real,
    atmVol : real,
    rr25 : real,
    bf25 : real,
    rr10 : real option,
    bf10 : real option
  }

  type arbitrage_report = {
    calendarFree : bool,
    butterflyFree : bool,
    minTotalVarianceSlope : real,
    minDensityProxy : real,
    notes : string list
  }

  val maxSlices : int = 128
  val maxStrikes : int = 4096
  val volFloor : real = 1.0e~4
  val arbTol : real = ~1.0e~8
  val maxArbNotes : int = 64
  val stdNormal : Dist.t = Dist.Normal {mu = 0.0, sigma = 1.0}

  datatype slice_interp =
      ConstW of real
    | LinearW of {x0 : real, x1 : real, w0 : real, w1 : real}
    | PchipW of {
        xMin : real,
        xMax : real,
        wFirst : real,
        wLast : real,
        spline : Spline.t
      }

  datatype surface_repr =
      FlatSurface of real
    | GridSurface of {
        expiries : real vector,
        slices : slice_interp vector
      }
    | SviSurface of {
        expiries : real vector,
        slices : svi_params vector
      }
    | SabrSurface of {
        expiries : real vector,
        forwards : real vector,
        slices : sabr_params vector
      }

  type t = {
    id : string,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    quoteType : vol_quote_type,
    repr : surface_repr,
    (* Shifts stored in reverse application order (newest at head). *)
    shiftsRev : real list
  }

  (* ---- Numeric Utilities and Validation ---- *)

  fun fail (whereName : string, msg : string) : 'a =
    raise Money.FinanceError (whereName ^ ": " ^ msg)

  fun checkFinite (whereName : string, label : string, x : real) : real =
    if Real.isFinite x then x
    else fail (whereName, label ^ " must be finite")

  fun checkPos (whereName : string, label : string, x : real) : real =
    if Real.isFinite x andalso x > 0.0 then x
    else fail (whereName, label ^ " must be finite and strictly positive")

  fun checkNonNeg (whereName : string, label : string, x : real) : real =
    if Real.isFinite x andalso x >= 0.0 then x
    else fail (whereName, label ^ " must be finite and non-negative")

  fun clamp (x : real, lo : real, hi : real) : real =
    Real.max (lo, Real.min (hi, x))

  fun fmtReal (x : real) : string =
    let
      val raw = Real.fmt (StringCvt.GEN (SOME 6)) x
    in
      String.map (fn #"~" => #"-" | ch => ch) raw
    end

  fun hypot (x : real, y : real) : real =
    let
      val ax = Real.abs x
      val ay = Real.abs y
      val hi = Real.max (ax, ay)
      val lo = Real.min (ax, ay)
    in
      if Real.== (hi, 0.0) then 0.0
      else
        let val r = lo / hi
        in hi * Math.sqrt (1.0 + r * r) end
    end

  fun tanhSafe (x : real) : real =
    if x > 20.0 then 1.0
    else if x < ~20.0 then ~1.0
    else
      let
        val e2 = Math.exp (~2.0 * Real.abs x)
        val res = (1.0 - e2) / (1.0 + e2)
      in
        if x < 0.0 then ~res else res
      end

  fun atanhSafe (y : real) : real =
    let
      val c = clamp (y, ~0.999999, 0.999999)
    in
      0.5 * Math.ln ((1.0 + c) / (1.0 - c))
    end

  (* Smooth sinh(t) / t without 0/0 cancellation near t = 0. *)
  fun sinhc (t : real) : real =
    if Real.abs t < 1.0e~4 then
      let val t2 = t * t
      in 1.0 + t2 * (1.0 / 6.0 + t2 * (1.0 / 120.0 + t2 / 5040.0)) end
    else
      (Math.exp t - Math.exp (~t)) / (2.0 * t)

  (* Smooth z / x(z) for Hagan SABR without 0/0 or deep-wing cancellation. *)
  fun zOverX (z : real, rho : real) : real =
    if Real.abs z < 1.0e~5 then
      1.0 - 0.5 * rho * z + ((2.0 - 3.0 * rho * rho) / 12.0) * z * z
    else
      let
        val rad = Math.sqrt (Real.max (0.0, 1.0 - 2.0 * rho * z + z * z))
        val zMinusRho = z - rho
        val arg =
          if zMinusRho >= 0.0 then
            (rad + zMinusRho) / (1.0 - rho)
          else
            (1.0 + rho) / (rad - zMinusRho)
        val xz = Math.ln arg
      in
        if Real.== (xz, 0.0) then 1.0 else z / xz
      end

  fun validateExpiries (whereName : string, expiries : real vector) : unit =
    let
      val n = Vector.length expiries
      val () =
        if n < 1 then fail (whereName, "at least 1 expiry slice is required")
        else if n > maxSlices then
          fail (whereName, "expiry slice count exceeds maxSlices (" ^ Int.toString maxSlices ^ ")")
        else ()
      fun go i =
        if i >= n then ()
        else
          let
            val ti = checkPos (whereName, "expiry", Vector.sub (expiries, i))
          in
            if i > 0 andalso ti <= Vector.sub (expiries, i - 1) then
              fail (whereName, "expiries must be strictly increasing")
            else go (i + 1)
          end
    in
      go 0
    end

  fun validateSviParams (whereName : string, {a, b, rho, m, sigma} : svi_params) : unit =
    let
      val _ = checkFinite (whereName, "svi.a", a)
      val _ = checkNonNeg (whereName, "svi.b", b)
      val _ = checkFinite (whereName, "svi.rho", rho)
      val _ = checkFinite (whereName, "svi.m", m)
      val _ = checkPos (whereName, "svi.sigma", sigma)
      val () =
        if Real.abs rho >= 1.0 then
          fail (whereName, "svi.rho must satisfy |rho| < 1")
        else ()
      val minW = a + b * sigma * Math.sqrt (1.0 - rho * rho)
    in
      if not (Real.isFinite minW) orelse minW < 0.0 then
        fail (whereName, "svi minimum total variance a + b*sigma*sqrt(1 - rho^2) must be >= 0")
      else ()
    end

  fun validateSabrParams (whereName : string, {alpha, beta, rho, nu} : sabr_params) : unit =
    let
      val _ = checkPos (whereName, "sabr.alpha", alpha)
      val _ = checkFinite (whereName, "sabr.beta", beta)
      val _ = checkFinite (whereName, "sabr.rho", rho)
      val _ = checkNonNeg (whereName, "sabr.nu", nu)
      val () =
        if beta < 0.0 orelse beta > 1.0 then
          fail (whereName, "sabr.beta must be in [0, 1]")
        else ()
      val () =
        if Real.abs rho >= 1.0 then
          fail (whereName, "sabr.rho must satisfy |rho| < 1")
        else ()
    in
      ()
    end

  fun applyShifts (shiftsRev : real list, baseVol : real) : real =
    List.foldr (fn (d : real, v : real) => Real.max (volFloor, v + d)) baseVol shiftsRev

  (* ---- Gatheral Raw SVI Evaluation ---- *)

  fun sviEvalUnchecked ({a, b, rho, m, sigma} : svi_params, k : real) : real =
    let
      val d = k - m
      val w = a + b * (rho * d + hypot (d, sigma))
    in
      Real.max (0.0, w)
    end

  fun sviTotalVariance (params : svi_params) (k : real) : real =
    let
      val () = validateSviParams ("VolSurface.sviTotalVariance", params)
      val _ = checkFinite ("VolSurface.sviTotalVariance", "k", k)
    in
      sviEvalUnchecked (params, k)
    end

  (* ---- Hagan et al. (2002) SABR Evaluation (Black and Normal) ---- *)

  fun sabrBlackUnchecked (
    {alpha, beta, rho, nu} : sabr_params,
    forward : real,
    strike : real,
    expiry : real
  ) : real =
    let
      val omBeta = 1.0 - beta
      val logFK = Math.ln (forward / strike)
      val fkHalf =
        if Real.== (omBeta, 0.0) then 1.0
        else if Real.== (forward, strike) then Math.pow (forward, omBeta)
        else Math.exp (0.5 * omBeta * (Math.ln forward + Math.ln strike))
      val fkFull = fkHalf * fkHalf
      val logFK2 = logFK * logFK
      val om2 = omBeta * omBeta
      val d1 =
        fkHalf * (1.0 + (om2 / 24.0) * logFK2 + (om2 * om2 / 1920.0) * logFK2 * logFK2)
      val z = (nu / alpha) * fkHalf * logFK
      val zRatio = zOverX (z, rho)
      val c1 = if Real.== (omBeta, 0.0) then 0.0 else (om2 / 24.0) * (alpha * alpha / fkFull)
      val c2 = if Real.== (beta, 0.0) then 0.0 else 0.25 * (rho * beta * nu * alpha / fkHalf)
      val c3 = ((2.0 - 3.0 * rho * rho) / 24.0) * nu * nu
      val tCorr = 1.0 + (c1 + c2 + c3) * expiry
      val vol = (alpha / d1) * zRatio * tCorr
    in
      Real.max (1.0e~12, vol)
    end

  fun sabrImpliedVolBlack (params : sabr_params) ({forward, strike, expiry} : {forward : real, strike : real, expiry : real}) : real =
    let
      val () = validateSabrParams ("VolSurface.sabrImpliedVolBlack", params)
      val _ = checkPos ("VolSurface.sabrImpliedVolBlack", "forward", forward)
      val _ = checkPos ("VolSurface.sabrImpliedVolBlack", "strike", strike)
      val _ = checkPos ("VolSurface.sabrImpliedVolBlack", "expiry", expiry)
      val vol = sabrBlackUnchecked (params, forward, strike, expiry)
    in
      checkPos ("VolSurface.sabrImpliedVolBlack", "impliedVol", vol)
    end

  fun sabrNormalUnchecked (
    {alpha, beta, rho, nu} : sabr_params,
    forward : real,
    strike : real,
    expiry : real
  ) : real =
    if Real.== (beta, 0.0) then
      let
        val zeta = (nu / alpha) * (forward - strike)
        val zRatio = zOverX (zeta, rho)
        val tCorr = 1.0 + ((2.0 - 3.0 * rho * rho) / 24.0) * nu * nu * expiry
      in
        Real.max (1.0e~12, alpha * zRatio * tCorr)
      end
    else
      let
        val omBeta = 1.0 - beta
        val u = Math.ln (forward / strike)
        val halfLnFK = 0.5 * (Math.ln forward + Math.ln strike)
        val fkBeta = Math.exp (beta * halfLnFK)
        val fkOm = if Real.== (omBeta, 0.0) then 1.0 else Math.exp (omBeta * halfLnFK)
        val fkOmFull = fkOm * fkOm
        val shHalf = sinhc (0.5 * u)
        val shOm = sinhc (0.5 * omBeta * u)
        val integral = fkOm * u * shOm
        val lead = fkBeta * (shHalf / shOm)
        val zeta = (nu / alpha) * integral
        val zRatio = zOverX (zeta, rho)
        val c1 = (beta * (beta - 2.0) / 24.0) * (alpha * alpha / fkOmFull)
        val c2 = 0.25 * (rho * beta * nu * alpha / fkOm)
        val c3 = ((2.0 - 3.0 * rho * rho) / 24.0) * nu * nu
        val tCorr = 1.0 + (c1 + c2 + c3) * expiry
      in
        Real.max (1.0e~12, alpha * lead * zRatio * tCorr)
      end

  fun sabrImpliedVolNormal (params : sabr_params) ({forward, strike, expiry} : {forward : real, strike : real, expiry : real}) : real =
    let
      val () = validateSabrParams ("VolSurface.sabrImpliedVolNormal", params)
      val _ = checkPos ("VolSurface.sabrImpliedVolNormal", "expiry", expiry)
      val () =
        if Real.== (#beta params, 0.0) then
          (ignore (checkFinite ("VolSurface.sabrImpliedVolNormal", "forward", forward));
           ignore (checkFinite ("VolSurface.sabrImpliedVolNormal", "strike", strike)))
        else
          (ignore (checkPos ("VolSurface.sabrImpliedVolNormal", "forward", forward));
           ignore (checkPos ("VolSurface.sabrImpliedVolNormal", "strike", strike)))
      val vol = sabrNormalUnchecked (params, forward, strike, expiry)
    in
      checkPos ("VolSurface.sabrImpliedVolNormal", "impliedVol", vol)
    end

  (* ---- Black-76 <-> Bachelier Analytical + Newton Conversion ---- *)

  fun logMean (forward : real, strike : real) : real =
    let
      val u = Math.ln (forward / strike)
      val m = Math.exp (0.5 * (Math.ln forward + Math.ln strike))
    in
      m * sinhc (0.5 * u)
    end

  fun blackOtmPrice (forward : real, strike : real, expiry : real, vol : real) : real =
    let
      val sv = vol * Math.sqrt expiry
      val d1 = (Math.ln (forward / strike) + 0.5 * sv * sv) / sv
      val d2 = d1 - sv
    in
      if strike >= forward then
        forward * Dist.cdf stdNormal d1 - strike * Dist.cdf stdNormal d2
      else
        strike * Dist.cdf stdNormal (~d2) - forward * Dist.cdf stdNormal (~d1)
    end

  fun bachelierOtmPrice (forward : real, strike : real, expiry : real, nvol : real) : real =
    let
      val sv = nvol * Math.sqrt expiry
      val diff = if strike >= forward then forward - strike else strike - forward
      val d = diff / sv
    in
      diff * Dist.cdf stdNormal d + sv * Dist.pdf stdNormal d
    end

  fun blackToNormalVol (forward : real, strike : real, expiry : real, volB : real) : real =
    let
      val lm = logMean (forward, strike)
      val varT = volB * volB * expiry
      val factor = if varT < 12.0 then 1.0 - varT / 24.0 else 1.0 / (1.0 + varT / 24.0)
      val initN = Real.max (1.0e~12, volB * lm * factor)
      val target = blackOtmPrice (forward, strike, expiry, volB)
      val scale = Real.max (forward, strike)
      val sqrtT = Math.sqrt expiry
      fun refine (iter : int, vn : real) : real =
        if iter >= 4 then vn
        else
          let
            val sv = vn * sqrtT
            val d = (forward - strike) / sv
            val vega = sqrtT * Dist.pdf stdNormal d
          in
            if vega <= 1.0e~14 * sqrtT then vn
            else
              let
                val err = bachelierOtmPrice (forward, strike, expiry, vn) - target
              in
                if Real.abs err <= 1.0e~14 * scale then vn
                else
                  let
                    val step = err / vega
                    val cand = vn - step
                  in
                    if Real.isFinite cand andalso cand > 0.0 then refine (iter + 1, cand)
                    else vn
                  end
              end
          end
    in
      if target <= 1.0e~14 * scale then initN
      else refine (0, initN)
    end

  fun normalToBlackVol (whereName : string, forward : real, strike : real, expiry : real, volN : real) : real =
    let
      val _ = checkPos (whereName, "forward", forward)
      val _ = checkPos (whereName, "strike", strike)
      val lm = logMean (forward, strike)
      val v0 = volN / lm
      val initB = Real.max (1.0e~8, v0 * (1.0 + Real.min (2.0, v0 * v0 * expiry / 24.0)))
      val target = bachelierOtmPrice (forward, strike, expiry, volN)
      val upperBound = if strike >= forward then forward else strike
      val scale = Real.max (forward, strike)
      val sqrtT = Math.sqrt expiry
    in
      if target >= upperBound * (1.0 - 1.0e~12) then
        fail (whereName, "Bachelier option price exceeds lognormal upper bound; no finite Black vol exists")
      else if target <= 1.0e~14 * scale then
        initB
      else
        let
          fun bisect (lo : real, hi : real, it : int) : real =
            if it >= 60 orelse (hi - lo) <= 1.0e~13 * Real.max (1.0, hi) then
              0.5 * (lo + hi)
            else
              let
                val mid = 0.5 * (lo + hi)
                val p = blackOtmPrice (forward, strike, expiry, mid)
              in
                if p < target then bisect (mid, hi, it + 1)
                else bisect (lo, mid, it + 1)
              end
          fun expandHi (hi : real, it : int) : real =
            if it >= 40 then hi
            else if blackOtmPrice (forward, strike, expiry, hi) >= target then hi
            else expandHi (hi * 2.0, it + 1)
          fun newton (iter : int, vb : real) : real =
            if iter >= 8 then
              let
                val pNow = blackOtmPrice (forward, strike, expiry, vb)
              in
                if Real.abs (pNow - target) <= 1.0e~11 * scale then vb
                else
                  let val hi = expandHi (Real.max (vb * 2.0, 1.0), 0)
                  in bisect (1.0e~8, hi, 0) end
              end
            else
              let
                val sv = vb * sqrtT
                val d1 = (Math.ln (forward / strike) + 0.5 * sv * sv) / sv
                val vega = forward * sqrtT * Dist.pdf stdNormal d1
                val err = blackOtmPrice (forward, strike, expiry, vb) - target
              in
                if Real.abs err <= 1.0e~13 * scale then vb
                else if vega <= 1.0e~14 * forward * sqrtT then
                  let val hi = expandHi (Real.max (vb * 2.0, 1.0), 0)
                  in bisect (1.0e~8, hi, 0) end
                else
                  let
                    val cand = vb - err / vega
                  in
                    if Real.isFinite cand andalso cand > 1.0e~10 andalso cand < 100.0 then
                      newton (iter + 1, cand)
                    else
                      let val hi = expandHi (Real.max (vb * 2.0, 1.0), 0)
                      in bisect (1.0e~8, hi, 0) end
                  end
              end
        in
          newton (0, initB)
        end
    end

  (* ---- Nonlinear Least-Squares (Levenberg-Marquardt) and Nelder-Mead ---- *)

  fun vecSumSq (v : real vector) : real =
    Vector.foldl (fn (x : real, acc : real) => acc + x * x) 0.0 v

  fun vecNormInf (v : real vector) : real =
    Vector.foldl (fn (x : real, acc : real) => Real.max (acc, Real.abs x)) 0.0 v

  fun vecAdd (a : real vector, b : real vector) : real vector =
    Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) + Vector.sub (b, i))

  fun perturbVec (u : real vector, j : int, delta : real) : real vector =
    Vector.tabulate (Vector.length u, fn i =>
      if i = j then Vector.sub (u, i) + delta else Vector.sub (u, i))

  fun levenbergMarquardt (
    dim : int,
    nRes : int,
    residuals : real vector -> real vector,
    uInit : real vector,
    maxIter : int
  ) : real vector * real =
    let
      val r0 = residuals uInit
      val sse0 = vecSumSq r0
      val invN = 1.0 / Real.fromInt nRes
      fun loop (iter : int, u : real vector, r : real vector, sse : real, lambda : real) : real vector * real =
        if iter >= maxIter orelse not (Real.isFinite sse) orelse Math.sqrt (sse * invN) < 1.0e~12 then
          (u, sse)
        else
          let
            val jacCols = Vector.tabulate (dim, fn j =>
              let
                val uj = Vector.sub (u, j)
                val h = 1.0e~6 * Real.max (1.0, Real.abs uj)
                val rP = residuals (perturbVec (u, j, h))
                val rM = residuals (perturbVec (u, j, ~h))
                val inv2h = 0.5 / h
              in
                Vector.tabulate (nRes, fn i => (Vector.sub (rP, i) - Vector.sub (rM, i)) * inv2h)
              end)
            (* Normal matrix A = J^T J and negative gradient b = -J^T r *)
            val aData = Array.array (dim * dim, 0.0)
            val negGrad = Array.array (dim, 0.0)
            fun fillNormal j =
              if j >= dim then ()
              else
                let
                  val colJ = Vector.sub (jacCols, j)
                  fun dotWith (other : real vector) =
                    let
                      fun go (i, acc) =
                        if i >= nRes then acc
                        else go (i + 1, acc + Vector.sub (colJ, i) * Vector.sub (other, i))
                    in go (0, 0.0) end
                  val () = Array.update (negGrad, j, ~(dotWith r))
                  fun fillRow k =
                    if k >= dim then ()
                    else
                      let
                        val v = dotWith (Vector.sub (jacCols, k))
                      in
                        Array.update (aData, j * dim + k, v);
                        Array.update (aData, k * dim + j, v);
                        fillRow (k + 1)
                      end
                in
                  fillRow j;
                  fillNormal (j + 1)
                end
            val () = fillNormal 0
            val rhs = Vector.tabulate (dim, fn j => Array.sub (negGrad, j))
          in
            if vecNormInf rhs < 1.0e~15 then (u, sse)
            else
              let
                fun tryStep (tries : int, lam : real) : (real vector * real vector * real * real) option =
                  if tries >= 10 orelse lam > 1.0e12 then NONE
                  else
                    let
                      val mat = LinAlg.tabulate (dim, dim, fn (row, col) =>
                        let val base = Array.sub (aData, row * dim + col)
                        in
                          if row = col then base + lam * Real.max (1.0, base)
                          else base
                        end)
                      val stepOpt : real vector option =
                        (SOME (LinAlg.solveLu (mat, rhs)))
                        handle LinAlg.SingularMatrix _ => NONE
                             | LinAlg.DimensionMismatch _ => NONE
                    in
                      case stepOpt of
                        NONE => tryStep (tries + 1, lam * 10.0)
                      | SOME delta =>
                          let
                            val uCand = vecAdd (u, delta)
                            val rCand = residuals uCand
                            val sseCand = vecSumSq rCand
                          in
                            if Real.isFinite sseCand andalso sseCand < sse then
                              SOME (uCand, rCand, sseCand, lam)
                            else
                              tryStep (tries + 1, lam * 10.0)
                          end
                    end
              in
                case tryStep (0, lambda) of
                  NONE => (u, sse)
                | SOME (uNew, rNew, sseNew, lamUsed) =>
                    let
                      val stepMag = vecNormInf (Vector.tabulate (dim, fn j =>
                        Vector.sub (uNew, j) - Vector.sub (u, j)))
                      val relImp = (sse - sseNew) / Real.max (1.0e~16, sse)
                    in
                      if stepMag < 1.0e~12 * (1.0 + vecNormInf u) andalso relImp < 1.0e~12 then
                        (uNew, sseNew)
                      else
                        loop (iter + 1, uNew, rNew, sseNew, Real.max (1.0e~9, lamUsed * 0.3))
                    end
              end
          end
    in
      loop (0, uInit, r0, sse0, 1.0e~3)
    end

  fun nelderMead (
    dim : int,
    obj : real vector -> real,
    uInit : real vector,
    stepScale : real,
    maxIter : int
  ) : real vector * real =
    let
      val nVerts = dim + 1
      val verts : (real vector * real) array = Array.array (nVerts, (uInit, obj uInit))
      fun initV i =
        if i >= dim then ()
        else
          let
            val ui = Vector.sub (uInit, i)
            val h = stepScale * Real.max (0.1, Real.abs ui)
            val v = perturbVec (uInit, i, h)
          in
            Array.update (verts, i + 1, (v, obj v));
            initV (i + 1)
          end
      val () = initV 0

      (* Insertion sort vertices ascending by objective value. *)
      fun sortVerts () =
        let
          fun outer i =
            if i >= nVerts then ()
            else
              let
                val key = Array.sub (verts, i)
                val keyF = #2 key
                fun inner j =
                  if j < 0 then Array.update (verts, 0, key)
                  else
                    let val cur = Array.sub (verts, j)
                    in
                      if #2 cur > keyF then
                        (Array.update (verts, j + 1, cur); inner (j - 1))
                      else
                        Array.update (verts, j + 1, key)
                    end
              in
                inner (i - 1);
                outer (i + 1)
              end
        in
          outer 1
        end

      fun centroid () : real vector =
        let val invDim = 1.0 / Real.fromInt dim
        in
          Vector.tabulate (dim, fn j =>
            let
              fun sum (i, acc) =
                if i >= dim then acc * invDim
                else sum (i + 1, acc + Vector.sub (#1 (Array.sub (verts, i)), j))
            in sum (0, 0.0) end)
        end

      fun linComb (a : real, va : real vector, b : real, vb : real vector) : real vector =
        Vector.tabulate (dim, fn j => a * Vector.sub (va, j) + b * Vector.sub (vb, j))

      fun loop iter =
        let
          val () = sortVerts ()
          val (bestU, bestF) = Array.sub (verts, 0)
          val (worstU, worstF) = Array.sub (verts, dim)
          val (_, secondWorstF) = Array.sub (verts, dim - 1)
        in
          if iter >= maxIter orelse (worstF - bestF) < 1.0e~18 then
            (bestU, bestF)
          else
            let
              val c = centroid ()
              val uRefl = linComb (2.0, c, ~1.0, worstU)
              val fRefl = obj uRefl
            in
              if fRefl < bestF then
                let
                  val uExp = linComb (~1.0, c, 2.0, uRefl)
                  val fExp = obj uExp
                in
                  if fExp < fRefl then Array.update (verts, dim, (uExp, fExp))
                  else Array.update (verts, dim, (uRefl, fRefl));
                  loop (iter + 1)
                end
              else if fRefl < secondWorstF then
                (Array.update (verts, dim, (uRefl, fRefl)); loop (iter + 1))
              else
                let
                  val (uContr, fContr) =
                    if fRefl < worstF then
                      let val uc = linComb (0.5, c, 0.5, uRefl) in (uc, obj uc) end
                    else
                      let val uc = linComb (0.5, c, 0.5, worstU) in (uc, obj uc) end
                in
                  if fContr < Real.min (fRefl, worstF) then
                    (Array.update (verts, dim, (uContr, fContr)); loop (iter + 1))
                  else
                    let
                      fun shrink i =
                        if i >= nVerts then ()
                        else
                          let
                            val ui = #1 (Array.sub (verts, i))
                            val us = linComb (0.5, bestU, 0.5, ui)
                          in
                            Array.update (verts, i, (us, obj us));
                            shrink (i + 1)
                          end
                    in
                      shrink 1;
                      loop (iter + 1)
                    end
                end
            end
        end
    in
      loop 0
    end

  (* ---- SVI Slice Calibration ---- *)

  fun uToSvi (u : real vector) : svi_params =
    let
      val u0 = Vector.sub (u, 0)
      val u1 = Vector.sub (u, 1)
      val u2 = Vector.sub (u, 2)
      val u3 = Vector.sub (u, 3)
      val u4 = Vector.sub (u, 4)
      val minW = 1.0e~8 + u0 * u0
      val b = u1 * u1
      val rho = 0.999 * tanhSafe u2
      val m = u3
      val sigma = 1.0e~4 + u4 * u4
      val a = minW - b * sigma * Math.sqrt (1.0 - rho * rho)
    in
      {a = a, b = b, rho = rho, m = m, sigma = sigma}
    end

  fun sviToU ({a, b, rho, m, sigma} : svi_params) : real vector =
    let
      val rhoC = clamp (rho, ~0.9985, 0.9985)
      val bPos = Real.max (0.0, b)
      val sigPos = Real.max (1.0e~4, sigma)
      val minW = Real.max (1.0e~8, a + bPos * sigPos * Math.sqrt (1.0 - rhoC * rhoC))
      val u0 = Math.sqrt (Real.max (0.0, minW - 1.0e~8))
      val u1 = Math.sqrt bPos
      val u2 = atanhSafe (rhoC / 0.999)
      val u3 = m
      val u4 = Math.sqrt (Real.max (0.0, sigPos - 1.0e~4))
    in
      Vector.fromList [u0, u1, u2, u3, u4]
    end

  fun sviLinearCandidate (
    ks : real vector,
    ws : real vector,
    vols : real vector,
    expiry : real,
    m : real,
    sigma : real
  ) : svi_params option =
    let
      val n = Vector.length ks
      val matX = LinAlg.tabulate (n, 3, fn (i, col) =>
        let
          val wt = 1.0 / (2.0 * expiry * Vector.sub (vols, i))
          val y = (Vector.sub (ks, i) - m) / sigma
        in
          case col of
            0 => wt
          | 1 => wt * y
          | _ => wt * Math.sqrt (y * y + 1.0)
        end)
      val rhs = Vector.tabulate (n, fn i =>
        Vector.sub (ws, i) / (2.0 * expiry * Vector.sub (vols, i)))
      val solOpt : real vector option =
        (SOME (#coeffs (LinAlg.leastSquaresQr (matX, rhs))))
        handle LinAlg.SingularMatrix _ => NONE
             | LinAlg.DimensionMismatch _ => NONE
    in
      case solOpt of
        NONE => NONE
      | SOME cvec =>
          let
            val aRaw = Vector.sub (cvec, 0)
            val dRaw = Vector.sub (cvec, 1)
            val cRaw = Vector.sub (cvec, 2)
          in
            if not (Real.isFinite aRaw andalso Real.isFinite dRaw andalso Real.isFinite cRaw) then
              NONE
            else
              let
                val cPos = Real.max (1.0e~6, cRaw)
                val b = cPos / sigma
                val rho = clamp (dRaw / cPos, ~0.995, 0.995)
                val radical = b * sigma * Math.sqrt (1.0 - rho * rho)
                val minW = aRaw + radical
                val aAdj = if minW < 1.0e~7 then 1.0e~7 - radical else aRaw
              in
                SOME {a = aAdj, b = b, rho = rho, m = m, sigma = sigma}
              end
          end
    end

  fun calibrateSviSlice {expiry, forward, strikes, blackVols} =
    let
      val whereName = "VolSurface.calibrateSviSlice"
      val _ = checkPos (whereName, "expiry", expiry)
      val _ = checkPos (whereName, "forward", forward)
      val n = Vector.length strikes
      val () =
        if n <> Vector.length blackVols then
          fail (whereName, "strikes and blackVols must have equal length")
        else if n < 3 then
          fail (whereName, "at least 3 valid quotes are required")
        else if n > maxStrikes then
          fail (whereName, "quote count exceeds limit")
        else ()
      val ks = Vector.tabulate (n, fn i =>
        Math.ln (checkPos (whereName, "strike", Vector.sub (strikes, i)) / forward))
      val vols = Vector.tabulate (n, fn i =>
        checkPos (whereName, "blackVol", Vector.sub (blackVols, i)))
      val ws = Vector.tabulate (n, fn i =>
        let val v = Vector.sub (vols, i) in expiry * v * v end)
      val invT = 1.0 / expiry
      val invN = 1.0 / Real.fromInt n

      fun residuals (u : real vector) : real vector =
        let val p = uToSvi u
        in
          Vector.tabulate (n, fn i =>
            let
              val w = sviEvalUnchecked (p, Vector.sub (ks, i))
              val vMod = Math.sqrt (Real.max (1.0e~16, w * invT))
            in
              vMod - Vector.sub (vols, i)
            end)
        end

      fun evalParamsSse (p : svi_params) : real =
        let
          fun go (i, acc) =
            if i >= n then acc
            else
              let
                val w = sviEvalUnchecked (p, Vector.sub (ks, i))
                val diff = Math.sqrt (Real.max (1.0e~16, w * invT)) - Vector.sub (vols, i)
              in
                go (i + 1, acc + diff * diff)
              end
        in
          go (0, 0.0)
        end

      val (kMin, kMax, wMin) =
        let
          fun scan (i, lo, hi, wm) =
            if i >= n then (lo, hi, wm)
            else
              let
                val ki = Vector.sub (ks, i)
                val wi = Vector.sub (ws, i)
              in
                scan (i + 1, Real.min (lo, ki), Real.max (hi, ki), Real.min (wm, wi))
              end
        in
          scan (1, Vector.sub (ks, 0), Vector.sub (ks, 0), Vector.sub (ws, 0))
        end
      val kMid = 0.5 * (kMin + kMax)
      val kSpan = Real.max (0.15, kMax - kMin)
      val mGrid = [kMid - 0.5 * kSpan, kMid - 0.25 * kSpan, kMid, kMid + 0.25 * kSpan, kMid + 0.5 * kSpan]
      val sGrid = [0.03, 0.10, 0.25, 0.60, 1.20]

      val flatStart : svi_params =
        let
          val sumW = Vector.foldl (fn (w : real, acc : real) => acc + w) 0.0 ws
          val meanW = Real.max (1.0e~8, sumW * invN)
        in
          {a = meanW, b = 0.0, rho = 0.0, m = kMid, sigma = 0.2}
        end

      val fallbackStart : svi_params =
        let
          val b0 = 0.05 * expiry
          val rho0 = ~0.2
          val sig0 = 0.2
          val rad0 = b0 * sig0 * Math.sqrt (1.0 - rho0 * rho0)
          val a0 = Real.max (1.0e~7, wMin) - rad0
        in
          {a = a0, b = b0, rho = rho0, m = kMid, sigma = sig0}
        end

      (* Collect linear-LS grid candidates and keep top 3 sorted by SSE. *)
      fun insertTop3 (cand : svi_params * real, top : (svi_params * real) list) : (svi_params * real) list =
        let
          fun ins [] = [cand]
            | ins (h :: t) = if #2 cand < #2 h then cand :: h :: t else h :: ins t
          val merged = ins top
        in
          if List.length merged > 3 then List.take (merged, 3) else merged
        end

      val initTop : (svi_params * real) list =
        insertTop3 ((flatStart, evalParamsSse flatStart), [(fallbackStart, evalParamsSse fallbackStart)])

      val topStarts : (svi_params * real) list =
        List.foldl (fn (mVal, accM) =>
          List.foldl (fn (sVal, accS) =>
            case sviLinearCandidate (ks, ws, vols, expiry, mVal, sVal) of
              NONE => accS
            | SOME p => insertTop3 ((p, evalParamsSse p), accS))
            accM sGrid)
          initTop
          mGrid

      val (bestU0, bestSse0) =
        List.foldl (fn ((pStart, _), (bU, bSse)) =>
          if bSse <= 1.0e~24 * Real.fromInt n then (bU, bSse)
          else
            let
              val (uSol, sseSol) = levenbergMarquardt (5, n, residuals, sviToU pStart, 80)
            in
              if Real.isFinite sseSol andalso sseSol < bSse then (uSol, sseSol)
              else (bU, bSse)
            end)
          (sviToU fallbackStart, evalParamsSse fallbackStart)
          topStarts

      val (bestU, bestSse) =
        if Math.sqrt (bestSse0 * invN) <= 1.0e~7 then (bestU0, bestSse0)
        else
          let
            val (uNm, sseNm) = nelderMead (5, fn u => vecSumSq (residuals u), bestU0, 0.2, 350)
            val (uPol, ssePol) =
              if Real.isFinite sseNm andalso sseNm < bestSse0 then
                levenbergMarquardt (5, n, residuals, uNm, 60)
              else (bestU0, bestSse0)
          in
            if Real.isFinite ssePol andalso ssePol < bestSse0 then (uPol, ssePol)
            else if Real.isFinite sseNm andalso sseNm < bestSse0 then (uNm, sseNm)
            else (bestU0, bestSse0)
          end

      val finalParams = uToSvi bestU
      val () = validateSviParams (whereName, finalParams)
      val rmse = Math.sqrt (Real.max (0.0, bestSse * invN))
    in
      {params = finalParams, rmseVol = rmse}
    end

  (* ---- SABR Slice Calibration ---- *)

  fun estimateAtmVol (forward : real, strikes : real vector, vols : real vector) : real =
    let
      val n = Vector.length strikes
      fun findClosest (i, bestIdx, bestDist) =
        if i >= n then bestIdx
        else
          let val d = Real.abs (Vector.sub (strikes, i) - forward)
          in
            if d < bestDist then findClosest (i + 1, i, d)
            else findClosest (i + 1, bestIdx, bestDist)
          end
      val idx = findClosest (1, 0, Real.abs (Vector.sub (strikes, 0) - forward))
    in
      Vector.sub (vols, idx)
    end

  fun calibrateSabrSlice {expiry, forward, beta, strikes, vols, quoteType} =
    let
      val whereName = "VolSurface.calibrateSabrSlice"
      val _ = checkPos (whereName, "expiry", expiry)
      val _ = checkFinite (whereName, "beta", beta)
      val () =
        if beta < 0.0 orelse beta > 1.0 then
          fail (whereName, "beta must be in [0, 1]")
        else ()
      val requirePos =
        case quoteType of
          LognormalBlack => true
        | NormalBachelier => beta > 0.0
      val _ =
        if requirePos then checkPos (whereName, "forward", forward)
        else checkFinite (whereName, "forward", forward)
      val n = Vector.length strikes
      val () =
        if n <> Vector.length vols then
          fail (whereName, "strikes and vols must have equal length")
        else if n < 3 then
          fail (whereName, "at least 3 valid quotes are required")
        else if n > maxStrikes then
          fail (whereName, "quote count exceeds limit")
        else ()
      val ks = Vector.tabulate (n, fn i =>
        let val ki = Vector.sub (strikes, i)
        in if requirePos then checkPos (whereName, "strike", ki) else checkFinite (whereName, "strike", ki) end)
      val vs = Vector.tabulate (n, fn i => checkPos (whereName, "vol", Vector.sub (vols, i)))
      val sigmaAtm = estimateAtmVol (forward, ks, vs)
      val alphaScale =
        case quoteType of
          LognormalBlack =>
            if Real.== (beta, 1.0) then sigmaAtm
            else sigmaAtm * Math.pow (forward, 1.0 - beta)
        | NormalBachelier =>
            if Real.== (beta, 0.0) then sigmaAtm
            else sigmaAtm / Math.pow (forward, beta)
      val alphaBase = Real.max (1.0e~8, alphaScale)
      val invN = 1.0 / Real.fromInt n

      fun uToSabr (u : real vector) : sabr_params =
        let
          val u0 = clamp (Vector.sub (u, 0), ~15.0, 15.0)
          val u1 = Vector.sub (u, 1)
          val u2 = clamp (Vector.sub (u, 2), 0.0, 25.0)
        in
          {
            alpha = alphaBase * Math.exp u0,
            beta = beta,
            rho = 0.999 * tanhSafe u1,
            nu = u2
          }
        end

      fun evalModel (p : sabr_params, k : real) : real =
        case quoteType of
          LognormalBlack => sabrBlackUnchecked (p, forward, k, expiry)
        | NormalBachelier => sabrNormalUnchecked (p, forward, k, expiry)

      fun residuals (u : real vector) : real vector =
        let val p = uToSabr u
        in
          Vector.tabulate (n, fn i => evalModel (p, Vector.sub (ks, i)) - Vector.sub (vs, i))
        end

      fun makeStart (rho0 : real, nu0 : real) : real vector =
        Vector.fromList [0.0, atanhSafe (clamp (rho0, ~0.95, 0.95) / 0.999), Real.max (0.0, nu0)]

      val starts = [
        makeStart (0.0, 0.0),
        makeStart (~0.35, 0.30),
        makeStart (0.0, 0.30),
        makeStart (0.35, 0.30),
        makeStart (~0.25, 0.65),
        makeStart (0.25, 0.65),
        makeStart (0.0, 0.05)
      ]

      val initU = makeStart (0.0, 0.0)
      val initSse = vecSumSq (residuals initU)

      val (bestU0, bestSse0) =
        List.foldl (fn (uStart, (bU, bSse)) =>
          if bSse <= 1.0e~24 * Real.fromInt n then (bU, bSse)
          else
            let
              val (uSol, sseSol) = levenbergMarquardt (3, n, residuals, uStart, 80)
            in
              if Real.isFinite sseSol andalso sseSol < bSse then (uSol, sseSol)
              else (bU, bSse)
            end)
          (initU, initSse)
          starts

      val (bestU, bestSse) =
        if Math.sqrt (bestSse0 * invN) <= 1.0e~7 then (bestU0, bestSse0)
        else
          let
            val (uNm, sseNm) = nelderMead (3, fn u => vecSumSq (residuals u), bestU0, 0.25, 300)
            val (uPol, ssePol) =
              if Real.isFinite sseNm andalso sseNm < bestSse0 then
                levenbergMarquardt (3, n, residuals, uNm, 60)
              else (bestU0, bestSse0)
          in
            if Real.isFinite ssePol andalso ssePol < bestSse0 then (uPol, ssePol)
            else if Real.isFinite sseNm andalso sseNm < bestSse0 then (uNm, sseNm)
            else (bestU0, bestSse0)
          end

      val finalParams = uToSabr bestU
      val () = validateSabrParams (whereName, finalParams)
      val rmse = Math.sqrt (Real.max (0.0, bestSse * invN))
    in
      {params = finalParams, rmseVol = rmse}
    end

  (* ---- Surface Constructors ---- *)

  fun flatBlack {id, asOf, dayCount, vol} : t =
    let
      val v = checkPos ("VolSurface.flatBlack", "vol", vol)
    in
      {
        id = id,
        asOf = asOf,
        dayCount = dayCount,
        quoteType = LognormalBlack,
        repr = FlatSurface v,
        shiftsRev = []
      }
    end

  fun flatNormal {id, asOf, dayCount, normalVol} : t =
    let
      val v = checkPos ("VolSurface.flatNormal", "normalVol", normalVol)
    in
      {
        id = id,
        asOf = asOf,
        dayCount = dayCount,
        quoteType = NormalBachelier,
        repr = FlatSurface v,
        shiftsRev = []
      }
    end

  fun fromStrikeGrid {id, asOf, dayCount, quoteType, expiries, forwards, strikes, vols} : t =
    let
      val whereName = "VolSurface.fromStrikeGrid"
      val () = validateExpiries (whereName, expiries)
      val nT = Vector.length expiries
      val nK = Vector.length strikes
      val () =
        if Vector.length forwards <> nT then
          fail (whereName, "forwards length must match expiries length")
        else if Vector.length vols <> nT then
          fail (whereName, "vols row count must match expiries length")
        else if nK < 1 then
          fail (whereName, "at least 1 strike is required")
        else if nK > maxStrikes then
          fail (whereName, "strike count exceeds limit")
        else ()
      val isBlack =
        case quoteType of
          LognormalBlack => true
        | NormalBachelier => false
      fun checkStrikes j =
        if j >= nK then ()
        else
          let
            val kj =
              if isBlack then checkPos (whereName, "strike", Vector.sub (strikes, j))
              else checkFinite (whereName, "strike", Vector.sub (strikes, j))
          in
            if j > 0 andalso kj <= Vector.sub (strikes, j - 1) then
              fail (whereName, "strikes must be strictly increasing")
            else checkStrikes (j + 1)
          end
      val () = checkStrikes 0
      val slices = Vector.tabulate (nT, fn i =>
        let
          val ti = Vector.sub (expiries, i)
          val fi =
            if isBlack then checkPos (whereName, "forward", Vector.sub (forwards, i))
            else checkFinite (whereName, "forward", Vector.sub (forwards, i))
          val row = Vector.sub (vols, i)
          val () =
            if Vector.length row <> nK then
              fail (whereName, "vols row length must match strikes length")
            else ()
          val xs = Vector.tabulate (nK, fn j =>
            let val kj = Vector.sub (strikes, j)
            in if isBlack then Math.ln (kj / fi) else kj - fi end)
          val ws = Vector.tabulate (nK, fn j =>
            let val vij = checkPos (whereName, "vol", Vector.sub (row, j))
            in ti * vij * vij end)
        in
          if nK = 1 then ConstW (Vector.sub (ws, 0))
          else if nK = 2 then
            LinearW {
              x0 = Vector.sub (xs, 0),
              x1 = Vector.sub (xs, 1),
              w0 = Vector.sub (ws, 0),
              w1 = Vector.sub (ws, 1)
            }
          else
            let
              val sp =
                (Spline.fit Spline.MonotonePchip (xs, ws))
                handle Spline.SplineError msg => fail (whereName, msg)
            in
              PchipW {
                xMin = Vector.sub (xs, 0),
                xMax = Vector.sub (xs, nK - 1),
                wFirst = Vector.sub (ws, 0),
                wLast = Vector.sub (ws, nK - 1),
                spline = sp
              }
            end
        end)
    in
      {
        id = id,
        asOf = asOf,
        dayCount = dayCount,
        quoteType = quoteType,
        repr = GridSurface {expiries = expiries, slices = slices},
        shiftsRev = []
      }
    end

  fun fromSviSlices {id, asOf, dayCount, slices} : t =
    let
      val whereName = "VolSurface.fromSviSlices"
      val n = Vector.length slices
      val expiries = Vector.tabulate (n, fn i => #expiry (Vector.sub (slices, i)))
      val () = validateExpiries (whereName, expiries)
      val paramsVec = Vector.tabulate (n, fn i =>
        let
          val sl = Vector.sub (slices, i)
          val _ = checkPos (whereName, "forward", #forward sl)
          val () = validateSviParams (whereName, #params sl)
        in
          #params sl
        end)
    in
      {
        id = id,
        asOf = asOf,
        dayCount = dayCount,
        quoteType = LognormalBlack,
        repr = SviSurface {expiries = expiries, slices = paramsVec},
        shiftsRev = []
      }
    end

  fun fromSabrSlices {id, asOf, dayCount, quoteType, slices} : t =
    let
      val whereName = "VolSurface.fromSabrSlices"
      val n = Vector.length slices
      val expiries = Vector.tabulate (n, fn i => #expiry (Vector.sub (slices, i)))
      val () = validateExpiries (whereName, expiries)
      val forwards = Vector.tabulate (n, fn i =>
        let
          val sl = Vector.sub (slices, i)
          val p = #params sl
          val () = validateSabrParams (whereName, p)
          val needPos =
            case quoteType of
              LognormalBlack => true
            | NormalBachelier => #beta p > 0.0
        in
          if needPos then checkPos (whereName, "forward", #forward sl)
          else checkFinite (whereName, "forward", #forward sl)
        end)
      val paramsVec = Vector.tabulate (n, fn i => #params (Vector.sub (slices, i)))
    in
      {
        id = id,
        asOf = asOf,
        dayCount = dayCount,
        quoteType = quoteType,
        repr = SabrSurface {expiries = expiries, forwards = forwards, slices = paramsVec},
        shiftsRev = []
      }
    end

  (* Exact forward-delta inversion: K = F * exp(-d1 * sigma * sqrt(T) + 0.5 * sigma^2 * T). *)
  fun strikeFromForwardDelta (forward : real, expiry : real, vol : real, d1 : real) : real =
    forward * Math.exp (~d1 * vol * Math.sqrt expiry + 0.5 * vol * vol * expiry)

  fun fromFxDeltaSlices {id, asOf, dayCount, slices} : t =
    let
      val whereName = "VolSurface.fromFxDeltaSlices"
      val n = Vector.length slices
      val expiries = Vector.tabulate (n, fn i => #expiry (Vector.sub (slices, i)))
      val () = validateExpiries (whereName, expiries)
      val z25 = Dist.quantile stdNormal 0.25 (* negative: ~0.67448975... *)
      val z10 = Dist.quantile stdNormal 0.10 (* negative: ~1.28155156... *)
      val sabrSlices = Vector.tabulate (n, fn i =>
        let
          val sl = Vector.sub (slices, i)
          val t = #expiry sl
          val f = checkPos (whereName, "forward", #forward sl)
          val vAtm = checkPos (whereName, "atmVol", #atmVol sl)
          val rr25 = checkFinite (whereName, "rr25", #rr25 sl)
          val bf25 = checkFinite (whereName, "bf25", #bf25 sl)
          val v25C = checkPos (whereName, "vol25C", vAtm + bf25 + 0.5 * rr25)
          val v25P = checkPos (whereName, "vol25P", vAtm + bf25 - 0.5 * rr25)
          (* Call 25D: N(d1) = 0.25 => d1 = z25. Put 25D: N(-d1) = 0.25 => d1 = -z25. ATM DNS: d1 = 0. *)
          val k25P = strikeFromForwardDelta (f, t, v25P, ~z25)
          val kAtm = strikeFromForwardDelta (f, t, vAtm, 0.0)
          val k25C = strikeFromForwardDelta (f, t, v25C, z25)
          val (strikeList, volList) =
            case (#rr10 sl, #bf10 sl) of
              (NONE, NONE) => ([k25P, kAtm, k25C], [v25P, vAtm, v25C])
            | (SOME r10, SOME b10) =>
                let
                  val _ = checkFinite (whereName, "rr10", r10)
                  val _ = checkFinite (whereName, "bf10", b10)
                  val v10C = checkPos (whereName, "vol10C", vAtm + b10 + 0.5 * r10)
                  val v10P = checkPos (whereName, "vol10P", vAtm + b10 - 0.5 * r10)
                  val k10P = strikeFromForwardDelta (f, t, v10P, ~z10)
                  val k10C = strikeFromForwardDelta (f, t, v10C, z10)
                in
                  ([k10P, k25P, kAtm, k25C, k10C], [v10P, v25P, vAtm, v25C, v10C])
                end
            | _ => fail (whereName, "rr10 and bf10 must either both be SOME or both be NONE")
          val cal = calibrateSabrSlice {
            expiry = t,
            forward = f,
            beta = 1.0,
            strikes = Vector.fromList strikeList,
            vols = Vector.fromList volList,
            quoteType = LognormalBlack
          }
        in
          {expiry = t, forward = f, params = #params cal}
        end)
    in
      fromSabrSlices {
        id = id,
        asOf = asOf,
        dayCount = dayCount,
        quoteType = LognormalBlack,
        slices = sabrSlices
      }
    end

  (* ---- Accessors ---- *)

  fun id (s : t) : string = #id s
  fun asOf (s : t) : CivilDate.t = #asOf s
  fun dayCount (s : t) : BusinessCalendar.day_count = #dayCount s
  fun quoteType (s : t) : vol_quote_type = #quoteType s

  fun parallelShiftVol (s : t, shiftAbs : real) : t =
    let
      val d = checkFinite ("VolSurface.parallelShiftVol", "shiftAbs", shiftAbs)
    in
      {
        id = #id s,
        asOf = #asOf s,
        dayCount = #dayCount s,
        quoteType = #quoteType s,
        repr = #repr s,
        shiftsRev = d :: #shiftsRev s
      }
    end

  (* ---- Slice and Time Total-Variance Interpolation ---- *)

  fun evalSliceInterp (si : slice_interp, x : real) : real =
    case si of
      ConstW w => w
    | LinearW {x0, x1, w0, w1} =>
        if x <= x0 then w0
        else if x >= x1 then w1
        else w0 + (w1 - w0) * (x - x0) / (x1 - x0)
    | PchipW {xMin, xMax, wFirst, wLast, spline} =>
        if x <= xMin then wFirst
        else if x >= xMax then wLast
        else Real.max (1.0e~16, Spline.eval (spline, x))

  fun findBracket (xs : real vector, t : real) : int =
    let
      fun bsearch (lo, hi) =
        if hi - lo <= 1 then lo
        else
          let val mid = lo + (hi - lo) div 2
          in
            if t < Vector.sub (xs, mid) then bsearch (lo, mid)
            else bsearch (mid, hi)
          end
    in
      bsearch (0, Vector.length xs - 1)
    end

  (* Linear interpolation in total variance with constant vol below T_0 and flat forward variance above T_last. *)
  fun interpTotalVarTime (expiries : real vector, evalSliceW : int -> real, t : real) : real =
    let
      val n = Vector.length expiries
      val t0 = Vector.sub (expiries, 0)
    in
      if n = 1 orelse t <= t0 then
        if Real.== (t, t0) then evalSliceW 0
        else (t / t0) * evalSliceW 0
      else
        let
          val tLast = Vector.sub (expiries, n - 1)
        in
          if t >= tLast then
            let val wLast = evalSliceW (n - 1)
            in
              if Real.== (t, tLast) then wLast
              else
                let
                  val tPrev = Vector.sub (expiries, n - 2)
                  val wPrev = evalSliceW (n - 2)
                  val fwdVar = (wLast - wPrev) / (tLast - tPrev)
                in
                  if fwdVar > 0.0 then wLast + fwdVar * (t - tLast)
                  else (t / tLast) * wLast
                end
            end
          else
            let
              val i = findBracket (expiries, t)
              val ti = Vector.sub (expiries, i)
              val tNext = Vector.sub (expiries, i + 1)
            in
              if Real.== (t, ti) then evalSliceW i
              else if Real.== (t, tNext) then evalSliceW (i + 1)
              else
                let
                  val alpha = (t - ti) / (tNext - ti)
                  val w0 = evalSliceW i
                  val w1 = evalSliceW (i + 1)
                in
                  (1.0 - alpha) * w0 + alpha * w1
                end
            end
        end
    end

  (* Evaluate native volatility (Black for LognormalBlack, Normal for NormalBachelier) before shifts. *)
  fun evalNativeRaw (
    whereName : string,
    s : t,
    expiry : real,
    forward : real,
    strike : real
  ) : real =
    let
      val isBlack =
        case #quoteType s of
          LognormalBlack => true
        | NormalBachelier => false
    in
      case #repr s of
        FlatSurface v => v
      | GridSurface {expiries, slices} =>
          let
            val coord = if isBlack then Math.ln (strike / forward) else strike - forward
            val w = interpTotalVarTime (expiries, fn i => evalSliceInterp (Vector.sub (slices, i), coord), expiry)
          in
            Math.sqrt (Real.max (1.0e~16, w / expiry))
          end
      | SviSurface {expiries, slices} =>
          let
            val k = Math.ln (strike / forward)
            val w = interpTotalVarTime (expiries, fn i => sviEvalUnchecked (Vector.sub (slices, i), k), expiry)
          in
            Math.sqrt (Real.max (1.0e~16, w / expiry))
          end
      | SabrSurface {expiries, forwards, slices} =>
          if isBlack then
            let
              val ratio = strike / forward
              fun evalSliceW i =
                let
                  val ti = Vector.sub (expiries, i)
                  val fi = Vector.sub (forwards, i)
                  val ki = fi * ratio
                  val vi = sabrBlackUnchecked (Vector.sub (slices, i), fi, ki, ti)
                in
                  ti * vi * vi
                end
              val w = interpTotalVarTime (expiries, evalSliceW, expiry)
            in
              Math.sqrt (Real.max (1.0e~16, w / expiry))
            end
          else
            let
              val offset = strike - forward
              fun evalSliceW i =
                let
                  val ti = Vector.sub (expiries, i)
                  val fi = Vector.sub (forwards, i)
                  val ki = fi + offset
                  val pi = Vector.sub (slices, i)
                  val () =
                    if #beta pi > 0.0 andalso (fi <= 0.0 orelse ki <= 0.0) then
                      fail (whereName, "positive forward and effective strike required for SABR normal slice with beta > 0")
                    else ()
                  val vi = sabrNormalUnchecked (pi, fi, ki, ti)
                in
                  ti * vi * vi
                end
              val w = interpTotalVarTime (expiries, evalSliceW, expiry)
            in
              Math.sqrt (Real.max (1.0e~16, w / expiry))
            end
    end

  fun impliedVolBlack (s : t) ({expiry, forward, strike} : {expiry : real, forward : real, strike : real}) : real =
    let
      val whereName = "VolSurface.impliedVolBlack"
      val _ = checkPos (whereName, "expiry", expiry)
      val _ = checkPos (whereName, "forward", forward)
      val _ = checkPos (whereName, "strike", strike)
      val raw = evalNativeRaw (whereName, s, expiry, forward, strike)
      val nativeVol = applyShifts (#shiftsRev s, raw)
    in
      case #quoteType s of
        LognormalBlack => nativeVol
      | NormalBachelier => normalToBlackVol (whereName, forward, strike, expiry, nativeVol)
    end

  fun impliedVolBlackAtDate (s : t) ({expiryDate, forward, strike} : {expiryDate : CivilDate.t, forward : real, strike : real}) : real =
    let
      val whereName = "VolSurface.impliedVolBlackAtDate"
      val t =
        (BusinessCalendar.yearFraction (#dayCount s) (#asOf s, expiryDate))
        handle CivilDate.CalendarError msg => fail (whereName, msg)
      val () =
        if not (Real.isFinite t) orelse t <= 0.0 then
          fail (whereName, "expiryDate must be strictly after asOf")
        else ()
    in
      impliedVolBlack s {expiry = t, forward = forward, strike = strike}
    end

  fun impliedVolNormal (s : t) ({expiry, forward, strike} : {expiry : real, forward : real, strike : real}) : real =
    let
      val whereName = "VolSurface.impliedVolNormal"
      val _ = checkPos (whereName, "expiry", expiry)
    in
      case #quoteType s of
        LognormalBlack =>
          let
            val _ = checkPos (whereName, "forward", forward)
            val _ = checkPos (whereName, "strike", strike)
            val volB = impliedVolBlack s {expiry = expiry, forward = forward, strike = strike}
          in
            blackToNormalVol (forward, strike, expiry, volB)
          end
      | NormalBachelier =>
          let
            val _ = checkFinite (whereName, "forward", forward)
            val _ = checkFinite (whereName, "strike", strike)
            val raw = evalNativeRaw (whereName, s, expiry, forward, strike)
          in
            applyShifts (#shiftsRev s, raw)
          end
    end

  fun totalVariance (s : t) ({expiry, forward, strike} : {expiry : real, forward : real, strike : real}) : real =
    let
      val whereName = "VolSurface.totalVariance"
      val _ = checkPos (whereName, "expiry", expiry)
      val _ = checkPos (whereName, "forward", forward)
      val _ = checkPos (whereName, "strike", strike)
    in
      case (#quoteType s, #shiftsRev s, #repr s) of
        (LognormalBlack, [], GridSurface {expiries, slices}) =>
          let val k = Math.ln (strike / forward)
          in interpTotalVarTime (expiries, fn i => evalSliceInterp (Vector.sub (slices, i), k), expiry) end
      | (LognormalBlack, [], SviSurface {expiries, slices}) =>
          let val k = Math.ln (strike / forward)
          in interpTotalVarTime (expiries, fn i => sviEvalUnchecked (Vector.sub (slices, i), k), expiry) end
      | _ =>
          let val v = impliedVolBlack s {expiry = expiry, forward = forward, strike = strike}
          in expiry * v * v end
    end

  (* ---- Dupire Local Volatility and Durrleman Arbitrage Diagnostics ---- *)

  fun durrlemanG (k : real, w : real, wk : real, wkk : real) : real =
    let
      val wSafe = Real.max (1.0e~14, w)
      val t1 = 1.0 - (k * wk) / (2.0 * wSafe)
    in
      t1 * t1 - 0.25 * wk * wk * (1.0 / wSafe + 0.25) + 0.5 * wkk
    end

  fun localVolDupire (s : t) ({expiry, forward, strike} : {expiry : real, forward : real, strike : real}) : real =
    let
      val whereName = "VolSurface.localVolDupire"
      val _ = checkPos (whereName, "expiry", expiry)
      val _ = checkPos (whereName, "forward", forward)
      val _ = checkPos (whereName, "strike", strike)
      val dk = 1.0e~3
      val dT = Real.min (0.25 * expiry, Real.max (1.0e~4, 0.01 * expiry))
      val k = Math.ln (strike / forward)
      val w0 = totalVariance s {expiry = expiry, forward = forward, strike = strike}
      val wTp = totalVariance s {expiry = expiry + dT, forward = forward, strike = strike}
      val wTm = totalVariance s {expiry = expiry - dT, forward = forward, strike = strike}
      val wKp = totalVariance s {expiry = expiry, forward = forward, strike = strike * Math.exp dk}
      val wKm = totalVariance s {expiry = expiry, forward = forward, strike = strike * Math.exp (~dk)}
      val dTw = (wTp - wTm) / (2.0 * dT)
      val dKw = (wKp - wKm) / (2.0 * dk)
      val dKKw = (wKp - 2.0 * w0 + wKm) / (dk * dk)
      val g = durrlemanG (k, w0, dKw, dKKw)
      val num = Real.max (1.0e~12, dTw)
      val den = Real.max (1.0e~6, g)
    in
      Math.sqrt (num / den)
    end

  fun checkArbitrage (s : t) ({expiries, forwards, logMoneynessGrid} : {
    expiries : real vector,
    forwards : real vector,
    logMoneynessGrid : real vector
  }) : arbitrage_report =
    let
      val whereName = "VolSurface.checkArbitrage"
      val () = validateExpiries (whereName, expiries)
      val nT = Vector.length expiries
      val nK = Vector.length logMoneynessGrid
      val () =
        if Vector.length forwards <> nT then
          fail (whereName, "forwards length must match expiries length")
        else if nK < 1 then
          fail (whereName, "logMoneynessGrid must be non-empty")
        else if nK > maxStrikes then
          fail (whereName, "logMoneynessGrid exceeds limit")
        else ()
      val fVec = Vector.tabulate (nT, fn i => checkPos (whereName, "forward", Vector.sub (forwards, i)))
      val kVec = Vector.tabulate (nK, fn j =>
        let val kj = checkFinite (whereName, "logMoneyness", Vector.sub (logMoneynessGrid, j))
        in
          if Real.abs kj > 50.0 then fail (whereName, "logMoneyness magnitude exceeds 50")
          else kj
        end)

      val dk = 1.0e~3
      val expDk = Math.exp dk
      val expNegDk = Math.exp (~dk)

      (* Precompute total variance matrix wMat[i][j]. *)
      val wMat = Vector.tabulate (nT, fn i =>
        let
          val ti = Vector.sub (expiries, i)
          val fi = Vector.sub (fVec, i)
        in
          Vector.tabulate (nK, fn j =>
            let val kj = Vector.sub (kVec, j)
            in totalVariance s {expiry = ti, forward = fi, strike = fi * Math.exp kj} end)
        end)

      val notesRef : string list ref = ref ([] : string list)
      val noteCountRef : int ref = ref 0
      val truncatedRef : bool ref = ref false

      fun addNote (msg : string) : unit =
        if !noteCountRef < maxArbNotes then
          (notesRef := msg :: !notesRef; noteCountRef := !noteCountRef + 1)
        else
          truncatedRef := true

      (* 1. Calendar-spread total-variance slope check across adjacent expiries. *)
      val minSlope =
        if nT = 1 then
          let
            val t0 = Vector.sub (expiries, 0)
            val f0 = Vector.sub (fVec, 0)
            val dT = Real.min (0.25 * t0, Real.max (1.0e~4, 0.01 * t0))
            fun scanK (j, best) =
              if j >= nK then best
              else
                let
                  val kj = Vector.sub (kVec, j)
                  val strike = f0 * Math.exp kj
                  val wP = totalVariance s {expiry = t0 + dT, forward = f0, strike = strike}
                  val wM = totalVariance s {expiry = t0 - dT, forward = f0, strike = strike}
                  val slope = (wP - wM) / (2.0 * dT)
                  val () =
                    if slope < arbTol then
                      addNote ("calendar arbitrage at T=" ^ fmtReal t0 ^ ", k=" ^ fmtReal kj ^ ": dW/dT=" ^ fmtReal slope)
                    else ()
                in
                  scanK (j + 1, if j = 0 then slope else Real.min (best, slope))
                end
          in
            scanK (0, 0.0)
          end
        else
          let
            fun scanPairs (i, j, hasVal, best) =
              if i >= nT - 1 then best
              else if j >= nK then scanPairs (i + 1, 0, hasVal, best)
              else
                let
                  val t0 = Vector.sub (expiries, i)
                  val t1 = Vector.sub (expiries, i + 1)
                  val w0 = Vector.sub (Vector.sub (wMat, i), j)
                  val w1 = Vector.sub (Vector.sub (wMat, i + 1), j)
                  val slope = (w1 - w0) / (t1 - t0)
                  val () =
                    if slope < arbTol then
                      addNote (
                        "calendar arbitrage between T=" ^ fmtReal t0 ^ " and T=" ^ fmtReal t1
                        ^ " at k=" ^ fmtReal (Vector.sub (kVec, j)) ^ ": dW/dT=" ^ fmtReal slope
                      )
                    else ()
                  val nextBest = if hasVal then Real.min (best, slope) else slope
                in
                  scanPairs (i, j + 1, true, nextBest)
                end
          in
            scanPairs (0, 0, false, 0.0)
          end

      (* 2. Durrleman butterfly density proxy g(k) check at every (expiry, k). *)
      val minG =
        let
          fun scanAll (i, j, hasVal, best) =
            if i >= nT then best
            else if j >= nK then scanAll (i + 1, 0, hasVal, best)
            else
              let
                val ti = Vector.sub (expiries, i)
                val fi = Vector.sub (fVec, i)
                val kj = Vector.sub (kVec, j)
                val strike = fi * Math.exp kj
                val w0 = Vector.sub (Vector.sub (wMat, i), j)
                val wP = totalVariance s {expiry = ti, forward = fi, strike = strike * expDk}
                val wM = totalVariance s {expiry = ti, forward = fi, strike = strike * expNegDk}
                val wk = (wP - wM) / (2.0 * dk)
                val wkk = (wP - 2.0 * w0 + wM) / (dk * dk)
                val g = durrlemanG (kj, w0, wk, wkk)
                val () =
                  if g < arbTol then
                    addNote ("butterfly arbitrage at T=" ^ fmtReal ti ^ ", k=" ^ fmtReal kj ^ ": g(k)=" ^ fmtReal g)
                  else ()
                val nextBest = if hasVal then Real.min (best, g) else g
              in
                scanAll (i, j + 1, true, nextBest)
              end
        in
          scanAll (0, 0, false, 0.0)
        end

      val () =
        if !truncatedRef then addNote "additional arbitrage violations omitted (note cap reached)"
        else ()
      val notes = List.rev (!notesRef)
    in
      {
        calendarFree = minSlope >= arbTol,
        butterflyFree = minG >= arbTol,
        minTotalVarianceSlope = minSlope,
        minDensityProxy = minG,
        notes = notes
      }
    end
end
