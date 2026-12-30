(* Standalone scalar and Tensor.f64-vectorized option-pricing kernels, Greeks,
   and implied volatility inverters covering NAG Chapter S30.

   Implements: OPTION_PRICING *)
structure OptionPricing :> OPTION_PRICING =
struct
  (* ---- Public Types ---- *)

  datatype barrier_kind =
      UpAndIn | UpAndOut | DownAndIn | DownAndOut

  datatype double_barrier_kind =
      DoubleKnockOut | DoubleKnockIn

  datatype lookback_kind =
      FloatingStrike | FixedStrike

  datatype digital_kind =
      CashOrNothing of real
    | AssetOrNothing

  datatype tree_method =
      CoxRossRubinstein | LeisenReimer

  datatype chooser_kind =
      SimpleChooser of {
        strike : real,
        expiry : real
      }
    | ComplexChooser of {
        callStrike : real,
        callExpiry : real,
        putStrike : real,
        putExpiry : real
      }

  datatype compound_kind =
      CallOnCall | CallOnPut | PutOnCall | PutOnPut

  datatype spread_method =
      Kirk | BjerksundStensland2014

  type greeks = {
    price : real,
    delta : real,
    gamma : real,
    vega : real,
    theta : real,
    rho : real,
    vanna : real,
    volga : real
  }

  type exchange_greeks = {
    price : real,
    delta1 : real,
    delta2 : real,
    gamma1 : real,
    gamma2 : real,
    crossGamma : real,
    vega1 : real,
    vega2 : real,
    theta : real
  }

  type tree_result = {
    price : real,
    delta : real,
    gamma : real,
    theta : real
  }

  type curran_result = {
    price : real,
    lowerBound : real,
    upperBound : real
  }

  type heston_params = {
    v0 : real,
    kappa : real,
    theta : real,
    xi : real,
    rho : real
  }

  type heston_segment = {
    endTime : real,
    kappa : real,
    theta : real,
    xi : real,
    rho : real
  }

  type heston_quote = {
    kind : Instrument.call_put,
    strike : real,
    expiry : real,
    marketPrice : real,
    weight : real
  }

  type heston_calibration_result = {
    params : heston_params,
    rmse : real,
    maxAbsError : real,
    iterations : int,
    converged : bool
  }

  type merton_jump_params = {
    vol : real,
    lambda : real,
    jumpMean : real,
    jumpVol : real
  }

  type bates_params = {
    v0 : real,
    kappa : real,
    theta : real,
    xi : real,
    rho : real,
    lambda : real,
    jumpMean : real,
    jumpVol : real
  }

  (* ---- Internal Numeric Constants & Helpers ---- *)

  val stdNormal : Dist.t = FinanceUtil.stdNormal
  val sqrtTwo : real = Math.sqrt 2.0
  val sqrt3 : real = Math.sqrt 3.0
  val sqrt2Pi : real = Math.sqrt (2.0 * Math.pi)
  val invSqrt2Pi : real = 1.0 / sqrt2Pi
  val halfLn2Pi : real = 0.5 * Math.ln (2.0 * Math.pi)
  val sqrtHalfPi : real = Math.sqrt (0.5 * Math.pi)
  val twoPi : real = 2.0 * Math.pi
  val bs2002Alpha : real = 0.5 * (Math.sqrt 5.0 - 1.0)
  val bs2002Rho : real = Math.sqrt bs2002Alpha
  (* Broadie-Glasserman-Kou (1997) continuity correction constant: -zeta(1/2) / sqrt(2 * pi). *)
  val bgkBeta : real = 0.58259715793901067

  val gl8Rule = Integrate.gaussLegendre 8
  val gl8Nodes = #nodes gl8Rule
  val gl8Weights = #weights gl8Rule

  val gl32Rule = Integrate.gaussLegendre 32
  val gl32Nodes = #nodes gl32Rule
  val gl32Weights = #weights gl32Rule

  val glag32Rule = Integrate.gaussLaguerre (32, 0.0)
  val glag32Nodes = #nodes glag32Rule
  val glag32Weights = #weights glag32Rule

  fun failExn (whereName : string, msg : string) : exn =
    let
      val full = "OptionPricing." ^ whereName ^ ": " ^ msg
    in
      FinanceError.Error {
        code = FinanceUtil.classifyCode (FinanceError.InvalidContract, full),
        message = full
      }
    end

  fun fail (whereName : string, msg : string) : 'a =
    raise (failExn (whereName, msg))

  val checkFinite = FinanceUtil.checkFinite failExn
  val checkPos = FinanceUtil.checkPosFinite failExn
  val checkNonNeg = FinanceUtil.checkNonNegFinite failExn

  fun normPdf (x : real) : real = FinanceUtil.normPdf x
  fun normCdf (x : real) : real = Dist.cdf stdNormal x
  fun normSf (x : real) : real = Dist.sf stdNormal x

  fun zeroGreeks (px : real) : greeks = {
    price = px,
    delta = 0.0,
    gamma = 0.0,
    vega = 0.0,
    theta = 0.0,
    rho = 0.0,
    vanna = 0.0,
    volga = 0.0
  }

  (* Evaluate exp(logScale) * N(x) without intermediate overflow or inf * 0 NaN. *)
  fun scaledNormCdfReal (logScale : real, x : real) : real =
    if Real.abs logScale < 500.0 andalso x > ~30.0 then
      Math.exp logScale * normCdf x
    else
      let
        val total = logScale + Special.logNdtr x
      in
        if not (Real.isFinite total) orelse total < ~745.0 then 0.0
        else Math.exp total
      end

  (* Evaluate exp(logScale) * phi(x) without intermediate overflow or inf * 0 NaN. *)
  fun scaledNormPdfReal (logScale : real, x : real) : real =
    let
      val total = logScale - 0.5 * x * x - halfLn2Pi
    in
      if not (Real.isFinite total) orelse total < ~745.0 then 0.0
      else Math.exp total
    end

  (* Evaluate exp(logScale) * M(a, b; rho) for standard bivariate normal CDF M(a, b; rho)
     with |rho| <= 1, avoiding cancellation in negative tails and inf * 0 overflow. *)
  fun scaledBvnCdfReal (logScale : real, a : real, b : real, rho : real) : real =
    if Real.== (rho, 0.0) then
      let
        val total = logScale + Special.logNdtr a + Special.logNdtr b
      in
        if not (Real.isFinite total) orelse total < ~745.0 then 0.0
        else Math.exp total
      end
    else if rho >= 1.0 - 1.0e~15 then
      scaledNormCdfReal (logScale, Real.min (a, b))
    else if rho <= ~1.0 + 1.0e~15 then
      if a + b <= 0.0 then 0.0
      else Real.max (0.0, scaledNormCdfReal (logScale, a) - scaledNormCdfReal (logScale, ~b))
    else
      let
        fun condQuad (lVal : real, xHi : real, yVal : real, rVal : real) : real =
          let
            val sRho = Math.sqrt (1.0 - rVal * rVal)
            val opts : Integrate.quad_opts = {
              absTol = 1.0e~14,
              relTol = 1.0e~12,
              maxSubdivisions = 120
            }
            fun evalAtX (x : real) : real =
              let
                val z = (yVal - rVal * x) / sRho
                val total = lVal - 0.5 * x * x - halfLn2Pi + Special.logNdtr z
              in
                if not (Real.isFinite total) orelse total < ~745.0 then 0.0
                else Math.exp total
              end
            fun evalShifted (t : real) : real = evalAtX (xHi - t)
          in
            if xHi > 0.0 then
              let
                val r1 = Integrate.quad opts (evalShifted, Integrate.Finite 0.0, Integrate.Finite xHi)
                val r2 = Integrate.quad opts (evalShifted, Integrate.Finite xHi, Integrate.PosInf)
              in
                Real.max (0.0, #value r1 + #value r2)
              end
            else
              let
                val r1 = Integrate.quad opts (evalShifted, Integrate.Finite 0.0, Integrate.PosInf)
              in
                Real.max (0.0, #value r1)
              end
          end

        fun glThetaIntegral (lVal : real, av : real, bv : real, tLo : real, tHi : real) : real =
          let
            val mid = 0.5 * (tLo + tHi)
            val half = 0.5 * (tHi - tLo)
            val nPts = RealVector.length gl32Nodes
            val a2pb2 = av * av + bv * bv
            val twoab = 2.0 * av * bv
            fun go (i, acc) =
              if i >= nPts then half * acc / twoPi
              else
                let
                  val th = mid + half * RealVector.sub (gl32Nodes, i)
                  val w = RealVector.sub (gl32Weights, i)
                  val s = Math.sin th
                  val c = Math.cos th
                  val c2 = c * c
                  val term =
                    if c2 <= 1.0e~30 then 0.0
                    else
                      let
                        val ex = lVal - (a2pb2 - twoab * s) / (2.0 * c2)
                      in
                        if not (Real.isFinite ex) orelse ex < ~745.0 then 0.0
                        else Math.exp ex
                      end
                in
                  go (i + 1, acc + w * term)
                end
          in
            go (0, 0.0)
          end
      in
        if Real.abs logScale > 100.0 orelse Real.abs a > 10.0 orelse Real.abs b > 10.0 orelse Real.abs rho > 0.925 then
          let
            val (xHi, yVal) = if a <= b then (a, b) else (b, a)
          in
            condQuad (logScale, xHi, yVal, rho)
          end
        else if rho < 0.0 andalso a + b <= ~2.0 then
          Real.max (0.0, glThetaIntegral (logScale, a, b, ~0.5 * Math.pi, Math.asin rho))
        else if rho > 0.0 andalso a < 0.0 andalso b > 0.0 then
          Real.max (0.0, scaledNormCdfReal (logScale, a) - scaledBvnCdfReal (logScale, a, ~b, ~rho))
        else if rho > 0.0 andalso b < 0.0 andalso a > 0.0 then
          Real.max (0.0, scaledNormCdfReal (logScale, b) - scaledBvnCdfReal (logScale, b, ~a, ~rho))
        else
          let
            val base =
              let val tot = logScale + Special.logNdtr a + Special.logNdtr b
              in if tot < ~745.0 then 0.0 else Math.exp tot end
            val corr = glThetaIntegral (logScale, a, b, 0.0, Math.asin rho)
          in
            Real.max (0.0, base + corr)
          end
      end

  (* ---- Pure-Functional 2nd-Order Bivariate Forward-Mode AD Jet ---- *)
  (* Tracks (v, d/dx1, d/dx2, d2/dx1^2, d2/dx1dx2, d2/dx2^2) with zero mutation. *)
  structure J =
  struct
    type t = {
      v : real,
      d1 : real,
      d2 : real,
      d11 : real,
      d12 : real,
      d22 : real
    }

    fun const (c : real) : t =
      {v = c, d1 = 0.0, d2 = 0.0, d11 = 0.0, d12 = 0.0, d22 = 0.0}

    fun var1 (x : real) : t =
      {v = x, d1 = 1.0, d2 = 0.0, d11 = 0.0, d12 = 0.0, d22 = 0.0}

    fun var2 (x : real) : t =
      {v = x, d1 = 0.0, d2 = 1.0, d11 = 0.0, d12 = 0.0, d22 = 0.0}

    fun add (a : t, b : t) : t = {
      v = #v a + #v b,
      d1 = #d1 a + #d1 b,
      d2 = #d2 a + #d2 b,
      d11 = #d11 a + #d11 b,
      d12 = #d12 a + #d12 b,
      d22 = #d22 a + #d22 b
    }

    fun sub (a : t, b : t) : t = {
      v = #v a - #v b,
      d1 = #d1 a - #d1 b,
      d2 = #d2 a - #d2 b,
      d11 = #d11 a - #d11 b,
      d12 = #d12 a - #d12 b,
      d22 = #d22 a - #d22 b
    }

    fun neg (a : t) : t = {
      v = ~(#v a),
      d1 = ~(#d1 a),
      d2 = ~(#d2 a),
      d11 = ~(#d11 a),
      d12 = ~(#d12 a),
      d22 = ~(#d22 a)
    }

    fun scale (c : real, a : t) : t = {
      v = c * #v a,
      d1 = c * #d1 a,
      d2 = c * #d2 a,
      d11 = c * #d11 a,
      d12 = c * #d12 a,
      d22 = c * #d22 a
    }

    fun addConst (a : t, c : real) : t = {
      v = #v a + c,
      d1 = #d1 a,
      d2 = #d2 a,
      d11 = #d11 a,
      d12 = #d12 a,
      d22 = #d22 a
    }

    fun mul (a : t, b : t) : t =
      let
        val av = #v a and bv = #v b
        val ad1 = #d1 a and bd1 = #d1 b
        val ad2 = #d2 a and bd2 = #d2 b
      in
        {
          v = av * bv,
          d1 = ad1 * bv + av * bd1,
          d2 = ad2 * bv + av * bd2,
          d11 = #d11 a * bv + 2.0 * ad1 * bd1 + av * #d11 b,
          d12 = #d12 a * bv + ad1 * bd2 + ad2 * bd1 + av * #d12 b,
          d22 = #d22 a * bv + 2.0 * ad2 * bd2 + av * #d22 b
        }
      end

    fun unary (fVal : real, f1 : real, f2 : real, a : t) : t =
      let
        val ad1 = #d1 a
        val ad2 = #d2 a
      in
        {
          v = fVal,
          d1 = f1 * ad1,
          d2 = f1 * ad2,
          d11 = f1 * #d11 a + f2 * ad1 * ad1,
          d12 = f1 * #d12 a + f2 * ad1 * ad2,
          d22 = f1 * #d22 a + f2 * ad2 * ad2
        }
      end

    fun inv (a : t) : t =
      let
        val r = 1.0 / #v a
        val r2 = r * r
      in
        unary (r, ~r2, 2.0 * r2 * r, a)
      end

    fun divide (a : t, b : t) : t = mul (a, inv b)

    fun sqrt (a : t) : t =
      let
        val s = Math.sqrt (#v a)
        val f1 = 0.5 / s
        val f2 = ~0.25 / (s * #v a)
      in
        unary (s, f1, f2, a)
      end

    fun exp (a : t) : t =
      let
        val e = Math.exp (#v a)
      in
        unary (e, e, e, a)
      end

    fun ln (a : t) : t =
      let
        val r = 1.0 / #v a
      in
        unary (Math.ln (#v a), r, ~(r * r), a)
      end

    fun sqr (a : t) : t = mul (a, a)

    fun sin (a : t) : t =
      let
        val sv = Math.sin (#v a)
        val cv = Math.cos (#v a)
      in
        unary (sv, cv, ~sv, a)
      end

    fun cos (a : t) : t =
      let
        val sv = Math.sin (#v a)
        val cv = Math.cos (#v a)
      in
        unary (cv, ~sv, ~cv, a)
      end

    fun normCdfJ (a : t) : t =
      let
        val x = #v a
        val p = normPdf x
      in
        unary (normCdf x, p, ~(x * p), a)
      end

    fun normPdfJ (a : t) : t =
      let
        val x = #v a
        val p = normPdf x
      in
        unary (p, ~(x * p), (x * x - 1.0) * p, a)
      end

    (* Overflow-safe jet for F(L, x) = exp(L) * N(x). *)
    fun scaledNormCdf (l : t, x : t) : t =
      let
        val lv = #v l
        val xv = #v x
        val f = scaledNormCdfReal (lv, xv)
        val fx = scaledNormPdfReal (lv, xv)
        val ld1 = #d1 l and ld2 = #d2 l
        val xd1 = #d1 x and xd2 = #d2 x
      in
        {
          v = f,
          d1 = f * ld1 + fx * xd1,
          d2 = f * ld2 + fx * xd2,
          d11 = f * (#d11 l + ld1 * ld1) + fx * (#d11 x + 2.0 * ld1 * xd1 - xv * xd1 * xd1),
          d12 = f * (#d12 l + ld1 * ld2) + fx * (#d12 x + ld1 * xd2 + ld2 * xd1 - xv * xd1 * xd2),
          d22 = f * (#d22 l + ld2 * ld2) + fx * (#d22 x + 2.0 * ld2 * xd2 - xv * xd2 * xd2)
        }
      end

    (* Overflow-safe jet for G(L, a, b) = exp(L) * M(a, b; rho) at constant |rho| < 1. *)
    fun scaledBvnCdf (l : t, a : t, b : t, rho : real) : t =
      let
        val lv = #v l
        val av = #v a
        val bv = #v b
        val omr2 = 1.0 - rho * rho
        val sRho = Math.sqrt omr2
        val gL = scaledBvnCdfReal (lv, av, bv, rho)
        val gaExp = lv - 0.5 * av * av - halfLn2Pi + Special.logNdtr ((bv - rho * av) / sRho)
        val ga = if not (Real.isFinite gaExp) orelse gaExp < ~745.0 then 0.0 else Math.exp gaExp
        val gbExp = lv - 0.5 * bv * bv - halfLn2Pi + Special.logNdtr ((av - rho * bv) / sRho)
        val gb = if not (Real.isFinite gbExp) orelse gbExp < ~745.0 then 0.0 else Math.exp gbExp
        val gabExp = lv - (av * av - 2.0 * rho * av * bv + bv * bv) / (2.0 * omr2) - Math.ln (twoPi * sRho)
        val gab = if not (Real.isFinite gabExp) orelse gabExp < ~745.0 then 0.0 else Math.exp gabExp
        val gaa = ~(av * ga) - rho * gab
        val gbb = ~(bv * gb) - rho * gab

        fun hess (iL, ia, ib, jL, ja, jb) =
          gL * iL * jL
          + ga * (iL * ja + ia * jL)
          + gb * (iL * jb + ib * jL)
          + gaa * ia * ja
          + gab * (ia * jb + ib * ja)
          + gbb * ib * jb

        val ld1 = #d1 l and ld2 = #d2 l
        val ad1 = #d1 a and ad2 = #d2 a
        val bd1 = #d1 b and bd2 = #d2 b
      in
        {
          v = gL,
          d1 = gL * ld1 + ga * ad1 + gb * bd1,
          d2 = gL * ld2 + ga * ad2 + gb * bd2,
          d11 = gL * #d11 l + ga * #d11 a + gb * #d11 b + hess (ld1, ad1, bd1, ld1, ad1, bd1),
          d12 = gL * #d12 l + ga * #d12 a + gb * #d12 b + hess (ld1, ad1, bd1, ld2, ad2, bd2),
          d22 = gL * #d22 l + ga * #d22 a + gb * #d22 b + hess (ld2, ad2, bd2, ld2, ad2, bd2)
        }
      end
  end

  (* ---- 1. Black-Scholes-Merton (1973) ---- *)

  fun bsmUnchecked (
      kind : Instrument.call_put,
      s : real,
      k : real,
      r : real,
      q : real,
      v : real,
      t : real
    ) : greeks =
    if Real.== (t, 0.0) then
      let
        val (px, dlt) =
          case kind of
            Instrument.Call =>
              (Real.max (s - k, 0.0),
               if s > k then 1.0 else if s < k then 0.0 else 0.5)
          | Instrument.Put =>
              (Real.max (k - s, 0.0),
               if s < k then ~1.0 else if s > k then 0.0 else ~0.5)
      in
        {
          price = px,
          delta = dlt,
          gamma = 0.0,
          vega = 0.0,
          theta = 0.0,
          rho = 0.0,
          vanna = 0.0,
          volga = 0.0
        }
      end
    else
      let
        val dfR = Math.exp (~r * t)
        val dfQ = Math.exp (~q * t)
        val sqrtT = Math.sqrt t
        val vSqrtT = v * sqrtT
      in
        if vSqrtT <= 0.0 then
          let
            val sDisc = s * dfQ
            val kDisc = k * dfR
            val (px, dlt, annTheta, rhoVal) =
              case kind of
                Instrument.Call =>
                  let
                    val ind = if sDisc > kDisc then 1.0 else if sDisc < kDisc then 0.0 else 0.5
                  in
                    (Real.max (0.0, sDisc - kDisc),
                     dfQ * ind,
                     (q * sDisc - r * kDisc) * ind,
                     k * t * dfR * ind)
                  end
              | Instrument.Put =>
                  let
                    val ind = if sDisc < kDisc then 1.0 else if sDisc > kDisc then 0.0 else 0.5
                  in
                    (Real.max (0.0, kDisc - sDisc),
                     ~(dfQ * ind),
                     (r * kDisc - q * sDisc) * ind,
                     ~(k * t * dfR * ind))
                  end
          in
            {
              price = px,
              delta = dlt,
              gamma = 0.0,
              vega = 0.0,
              theta = annTheta,
              rho = rhoVal,
              vanna = 0.0,
              volga = 0.0
            }
          end
        else
          let
            val d1 = (Math.ln (s / k) + (r - q + 0.5 * v * v) * t) / vSqrtT
            val d2 = d1 - vSqrtT
            val nd1 = normPdf d1
            val cdfD1 = normCdf d1
            val cdfNegD1 = normSf d1
            val cdfD2 = normCdf d2
            val cdfNegD2 = normSf d2
            val gamma = dfQ * nd1 / (s * vSqrtT)
            val vega = s * dfQ * nd1 * sqrtT
            val vanna = ~(dfQ * nd1 * d2 / v)
            val volga = vega * d1 * d2 / v
            val commonTheta = ~(s * dfQ * nd1 * v / (2.0 * sqrtT))
            val (px, dlt, annTheta, rhoVal) =
              case kind of
                Instrument.Call =>
                  (Real.max (0.0, s * dfQ * cdfD1 - k * dfR * cdfD2),
                   dfQ * cdfD1,
                   commonTheta + q * s * dfQ * cdfD1 - r * k * dfR * cdfD2,
                   k * t * dfR * cdfD2)
              | Instrument.Put =>
                  (Real.max (0.0, k * dfR * cdfNegD2 - s * dfQ * cdfNegD1),
                   ~(dfQ * cdfNegD1),
                   commonTheta - q * s * dfQ * cdfNegD1 + r * k * dfR * cdfNegD2,
                   ~(k * t * dfR * cdfNegD2))
          in
            {
              price = px,
              delta = dlt,
              gamma = gamma,
              vega = vega,
              theta = annTheta,
              rho = rhoVal,
              vanna = vanna,
              volga = volga
            }
          end
      end

  fun blackScholes {kind, spot, strike, rate, divYield, vol, expiry} : greeks =
    let
      val whereName = "blackScholes"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      bsmUnchecked (kind, s, k, r, q, v, t)
    end

  (* ---- 2. Vectorized Black-Scholes Strike-Expiry Grid ---- *)

  fun blackScholesGrid {limits, kind, spot, strikes, expiries, rate, divYield, vol} : Tensor.f64 =
    let
      val whereName = "blackScholesGrid"
      val () = FinanceLimits.validate limits
      val s = checkPos (whereName, "spot", spot)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val () =
        if Tensor.rank strikes <> 1 then
          fail (whereName, "strikes must be a 1D Tensor.f64")
        else if Tensor.rank expiries <> 1 then
          fail (whereName, "expiries must be a 1D Tensor.f64")
        else ()
      val nK = Tensor.dim (strikes, 0)
      val nT = Tensor.dim (expiries, 0)
      val () =
        if nT > #maxGridDates limits then
          FinanceError.fail (FinanceError.LimitExceeded,
            "OptionPricing." ^ whereName ^ ": expiries length (" ^ Int.toString nT
            ^ ") exceeds maxGridDates (" ^ Int.toString (#maxGridDates limits) ^ ")")
        else ()
      val totalCells = IntInf.* (IntInf.fromInt nK, IntInf.fromInt nT)
      val () =
        if IntInf.> (totalCells, #maxScenarioCells limits) then
          FinanceError.fail (FinanceError.LimitExceeded,
            "OptionPricing." ^ whereName ^ ": grid cell count (" ^ IntInf.toString totalCells
            ^ ") exceeds maxScenarioCells (" ^ IntInf.toString (#maxScenarioCells limits) ^ ")")
        else ()
      val kVec = Tensor.toRealVector strikes
      val tVec = Tensor.toRealVector expiries
      val lnSK =
        RealVector.tabulate (nK, fn i =>
          let val ki = checkPos (whereName, "strike", RealVector.sub (kVec, i))
          in Math.ln (s / ki) end)
      val tPre =
        Vector.tabulate (nT, fn j =>
          let
            val tj = checkNonNeg (whereName, "expiry", RealVector.sub (tVec, j))
            val dfR = Math.exp (~r * tj)
            val dfQ = Math.exp (~q * tj)
            val vSqrtT = v * Math.sqrt tj
            val drift = (r - q + 0.5 * v * v) * tj
          in
            (tj, dfR, dfQ, vSqrtT, drift)
          end)
      val out =
        if nK = 0 orelse nT = 0 then
          RealVector.fromList []
        else
          RealVector.tabulate (nK * nT, fn idx =>
            let
              val i = idx div nT
              val j = idx mod nT
              val ki = RealVector.sub (kVec, i)
              val (tj, dfR, dfQ, vSqrtT, drift) = Vector.sub (tPre, j)
            in
              if Real.== (tj, 0.0) then
                (case kind of
                   Instrument.Call => Real.max (s - ki, 0.0)
                 | Instrument.Put => Real.max (ki - s, 0.0))
              else if vSqrtT <= 0.0 then
                (case kind of
                   Instrument.Call => Real.max (0.0, s * dfQ - ki * dfR)
                 | Instrument.Put => Real.max (0.0, ki * dfR - s * dfQ))
              else
                let
                  val d1 = (RealVector.sub (lnSK, i) + drift) / vSqrtT
                  val d2 = d1 - vSqrtT
                in
                  case kind of
                    Instrument.Call => Real.max (0.0, s * dfQ * normCdf d1 - ki * dfR * normCdf d2)
                  | Instrument.Put => Real.max (0.0, ki * dfR * normSf d2 - s * dfQ * normSf d1)
                end
            end)
    in
      Tensor.fromRealVector ([nK, nT], out)
    end

  (* ---- 3. Heston (1993) Little-Trap Fourier Price & Analytical Greeks ---- *)
  (* Note: vega = dV/d(sqrt(v0)), vanna = d2V/(dS d(sqrt(v0))), volga = d2V/d(sqrt(v0))^2
     holding long-run variance theta, kappa, xi, rho fixed. *)

  val hestonQuadEdges : (real * real) list = [
    (0.0, 1.0),
    (1.0, 3.0),
    (3.0, 8.0),
    (8.0, 20.0),
    (20.0, 50.0),
    (50.0, 120.0),
    (120.0, 300.0),
    (300.0, 750.0),
    (750.0, 2000.0),
    (2000.0, 5000.0)
  ]

  fun validateHestonParams (whereName : string, {v0, kappa, theta, xi, rho} : heston_params) : unit =
    let
      val _ = checkNonNeg (whereName, "v0", v0)
      val _ = checkPos (whereName, "kappa", kappa)
      val _ = checkNonNeg (whereName, "theta", theta)
      val _ = checkNonNeg (whereName, "xi", xi)
      val r = checkFinite (whereName, "rho", rho)
    in
      if Real.abs r >= 1.0 then
        fail (whereName, "rho must satisfy |rho| < 1.0")
      else ()
    end

  fun heston {kind, spot, strike, rate, divYield, expiry, params = hp as {v0, kappa, theta, xi, rho}} : greeks =
    let
      val whereName = "heston"
      val () = validateHestonParams (whereName, hp)
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        bsmUnchecked (kind, s, k, r, q, 1.0, 0.0)
      else if v0 <= 1.0e~28 andalso theta <= 1.0e~28 then
        bsmUnchecked (kind, s, k, r, q, 1.0e~200, t)
      else if xi < 1.0e~12 then
        let
          val kT = kappa * t
          val decay =
            if kT < 1.0e~4 then
              1.0 - kT * (0.5 - kT * (1.0 / 6.0 - kT * (1.0 / 24.0 - kT / 120.0)))
            else
              ~(Special.expm1 (~kT)) / kT
          val vBar = theta + (v0 - theta) * decay
          val dVBarDt =
            if kT < 1.0e~4 then
              kappa * (v0 - theta) * (~0.5 + kT * (1.0 / 3.0 - kT * (0.125 - kT * (1.0 / 30.0 - kT / 144.0))))
            else
              (v0 - theta) * (Math.exp (~kT) - decay) / t
        in
          if vBar <= 1.0e~28 then
            bsmUnchecked (kind, s, k, r, q, 1.0e~200, t)
          else
            let
              val sigBar = Math.sqrt vBar
              val sig0 = Math.sqrt v0
              val g = bsmUnchecked (kind, s, k, r, q, sigBar, t)
              val dSigBarDSig0 = sig0 * decay / sigBar
              val d2SigBarDSig02 = decay * (vBar - v0 * decay) / (vBar * sigBar)
              val dSigBarDt = dVBarDt / (2.0 * sigBar)
            in
              {
                price = #price g,
                delta = #delta g,
                gamma = #gamma g,
                vega = #vega g * dSigBarDSig0,
                theta = #theta g - #vega g * dSigBarDt,
                rho = #rho g,
                vanna = #vanna g * dSigBarDSig0,
                volga = #volga g * dSigBarDSig0 * dSigBarDSig0 + #vega g * d2SigBarDSig02
              }
            end
        end
      else
        let
          val dfR = Math.exp (~r * t)
          val dfQ = Math.exp (~q * t)
          val xLog = Math.ln (s / k) + (r - q) * t
          val absX = Real.abs xLog
          val xi2 = xi * xi
          val alphaRe = kappa - 0.5 * rho * xi
          val rhoXi = rho * xi
          val kappaTheta = kappa * theta

          (* Evaluate all 8 Little-Trap Fourier integrands simultaneously at frequency u. *)
          fun evalAll (u : real) : real * real * real * real * real * real * real * real =
            let
              val u2p = u * u + 0.25
              val invU2p = 1.0 / u2p
              val alpha = Complex.rect (alphaRe, ~(rhoXi * u))
              val discr = Complex.add (Complex.mul (alpha, alpha), Complex.fromReal (xi2 * u2p))
              val d0 = Complex.sqrt discr
              val d = if #re d0 < 0.0 then Complex.neg d0 else d0
              val (qfac, gOverXi2, g) =
                if #re alpha >= 0.0 then
                  let
                    val apd = Complex.add (alpha, d)
                    val qf = Complex.divide (Complex.fromReal (~u2p), apd)
                    val gXi2 = Complex.divide (qf, apd)
                  in
                    (qf, gXi2, Complex.scale (xi2, gXi2))
                  end
                else
                  let
                    val amd = Complex.sub (alpha, d)
                    val apd = Complex.divide (Complex.fromReal (~(xi2 * u2p)), amd)
                    val qf = Complex.scale (1.0 / xi2, amd)
                    val gVal = Complex.divide (amd, apd)
                  in
                    (qf, Complex.scale (1.0 / xi2, gVal), gVal)
                  end
              val ed = Complex.exp (Complex.scale (~t, d))
              val oneMinusEd = Complex.sub (Complex.one, ed)
              val oneMinusGed = Complex.sub (Complex.one, Complex.mul (g, ed))
              val oneMinusG = Complex.sub (Complex.one, g)
              val dTerm = Complex.divide (Complex.mul (qfac, oneMinusEd), oneMinusGed)
              val h = Complex.divide (Complex.mul (gOverXi2, oneMinusEd), oneMinusG)
              val w = Complex.scale (xi2, h)
              val logTerm =
                if Complex.abs w < 1.0e~3 then
                  let
                    val p5 = Complex.sub (Complex.fromReal 0.2, Complex.scale (1.0 / 6.0, w))
                    val p4 = Complex.sub (Complex.fromReal 0.25, Complex.mul (w, p5))
                    val p3 = Complex.sub (Complex.fromReal (1.0 / 3.0), Complex.mul (w, p4))
                    val p2 = Complex.sub (Complex.fromReal 0.5, Complex.mul (w, p3))
                    val p1 = Complex.sub (Complex.one, Complex.mul (w, p2))
                  in
                    Complex.mul (h, p1)
                  end
                else
                  Complex.scale (1.0 / xi2, Complex.ln (Complex.divide (oneMinusGed, oneMinusG)))
              val cTerm =
                Complex.scale (kappaTheta, Complex.sub (Complex.scale (t, qfac), Complex.scale (2.0, logTerm)))
              val exponent = Complex.add (cTerm, Complex.scale (v0, dTerm))
              val expRe = #re exponent
            in
              if not (Real.isFinite expRe) orelse expRe < ~700.0 then
                (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
              else
                let
                  val mag = Math.exp expRe
                  val phase = #im exponent + u * xLog
                  val eRe = mag * Math.cos phase
                  val eIm = mag * Math.sin phase
                in
                  if not (Real.isFinite eRe) orelse not (Real.isFinite eIm) then
                    (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                  else
                    let
                      val dRe = #re dTerm
                      val dIm = #im dTerm
                      val deRe = dRe * eRe - dIm * eIm
                      val deIm = dRe * eIm + dIm * eRe
                      val d2eRe = dRe * deRe - dIm * deIm
                      (* Exact dD/dT = qfac * d * (1 - g) * exp(-d*T) / (1 - g * exp(-d*T))^2 *)
                      val dDeriv =
                        let
                          val num = Complex.mul (Complex.mul (qfac, d), Complex.mul (oneMinusG, ed))
                          val den = Complex.mul (oneMinusGed, oneMinusGed)
                        in
                          Complex.divide (num, den)
                        end
                      val psiTRe = kappaTheta * dRe + v0 * #re dDeriv
                      val psiTIm = kappaTheta * dIm + v0 * #im dDeriv
                      val f0 = eRe * invU2p
                      val fDelta = (0.5 * eRe - u * eIm) * invU2p
                      val fGamma = eRe
                      val fRho = (0.5 * eRe + u * eIm) * invU2p
                      val fV = deRe * invU2p
                      val fVV = d2eRe * invU2p
                      val fSV = (0.5 * deRe - u * deIm) * invU2p
                      val fPsiT = (psiTRe * eRe - psiTIm * eIm) * invU2p
                      fun fin z = if Real.isFinite z then z else 0.0
                    in
                      (fin f0, fin fDelta, fin fGamma, fin fRho, fin fV, fin fVV, fin fSV, fin fPsiT)
                    end
                end
            end

          fun gl32Panel (a : real, b : real) : real * real * real * real * real * real * real * real =
            let
              val mid = 0.5 * (a + b)
              val half = 0.5 * (b - a)
              val nPts = RealVector.length gl32Nodes
              fun go (i, a0, a1, a2, a3, a4, a5, a6, a7) =
                if i >= nPts then
                  (half * a0, half * a1, half * a2, half * a3,
                   half * a4, half * a5, half * a6, half * a7)
                else
                  let
                    val w = RealVector.sub (gl32Weights, i)
                    val (f0, f1, f2, f3, f4, f5, f6, f7) =
                      evalAll (mid + half * RealVector.sub (gl32Nodes, i))
                  in
                    go (i + 1,
                        a0 + w * f0, a1 + w * f1, a2 + w * f2, a3 + w * f3,
                        a4 + w * f4, a5 + w * f5, a6 + w * f6, a7 + w * f7)
                  end
            in
              go (0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
            end

          fun maxAbs8 (x0, x1, x2, x3, x4, x5, x6, x7) : real =
            Real.max (Real.max (Real.max (Real.abs x0, Real.abs x1),
                                Real.max (Real.abs x2, Real.abs x3)),
                      Real.max (Real.max (Real.abs x4, Real.abs x5),
                                Real.max (Real.abs x6, Real.abs x7)))

          fun add8 ((a0, a1, a2, a3, a4, a5, a6, a7), (b0, b1, b2, b3, b4, b5, b6, b7)) =
            (a0 + b0, a1 + b1, a2 + b2, a3 + b3, a4 + b4, a5 + b5, a6 + b6, a7 + b7)

          fun integrateEdges ([], total) = (total, false)
            | integrateEdges ((a0, b0) :: rest, total) =
                let
                  val span = b0 - a0
                  val nSub =
                    if absX <= 1.0e~12 then 1
                    else
                      let val scaled = absX * span / 16.0
                      in
                        if not (Real.isFinite scaled) orelse scaled >= 32.0 then 32
                        else Int.max (1, Real.ceil scaled)
                      end
                  val h = span / Real.fromInt nSub
                  fun subLoop (sIdx, acc) =
                    if sIdx >= nSub then acc
                    else
                      let
                        val sa = a0 + Real.fromInt sIdx * h
                        val sb = if sIdx + 1 = nSub then b0 else sa + h
                      in
                        subLoop (sIdx + 1, add8 (acc, gl32Panel (sa, sb)))
                      end
                  val seg = subLoop (0, (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
                  val nextTotal = add8 (total, seg)
                  val segMag = maxAbs8 seg
                  val endMag = maxAbs8 (evalAll b0)
                in
                  if a0 >= 20.0 andalso segMag < 1.0e~14 andalso endMag < 1.0e~14 then
                    (nextTotal, true)
                  else
                    integrateEdges (rest, nextTotal)
                end

          val (rawInts, convergedEarly) =
            integrateEdges (hestonQuadEdges, (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0))

          (* If tail at u = 5000 is still non-negligible, extend to +inf via Integrate.quad. *)
          val (i0, iDelta, iGamma, iRho, iV, iVV, iSV, iPsiT) =
            if convergedEarly orelse maxAbs8 (evalAll 5000.0) < 1.0e~14 then
              rawInts
            else
              let
                val tailOpts : Integrate.quad_opts = {
                  absTol = 1.0e~12,
                  relTol = 1.0e~10,
                  maxSubdivisions = 80
                }
                fun quadComp sel =
                  let
                    val res = Integrate.quad tailOpts (fn u => sel (evalAll u), Integrate.Finite 5000.0, Integrate.PosInf)
                  in
                    #value res
                  end
              in
                add8 (rawInts, (
                  quadComp #1, quadComp #2, quadComp #3, quadComp #4,
                  quadComp #5, quadComp #6, quadComp #7, quadComp #8
                ))
              end

          val prefactor = Math.sqrt (s * k) * Math.exp (~0.5 * (r + q) * t) / Math.pi
          val callRaw = s * dfQ - prefactor * i0
          val deltaC = dfQ - (prefactor / s) * iDelta
          val gamma = (prefactor / (s * s)) * iGamma
          val rhoC = prefactor * t * iRho
          val dVdv0 = ~(prefactor * iV)
          val d2Vdv02 = ~(prefactor * iVV)
          val d2VdSdv0 = ~((prefactor / s) * iSV)
          val sig0 = Math.sqrt v0
          val vega = 2.0 * sig0 * dVdv0
          val vanna = 2.0 * sig0 * d2VdSdv0
          val volga = 2.0 * dVdv0 + 4.0 * v0 * d2Vdv02
          val thetaC = q * s * deltaC - r * prefactor * iRho + prefactor * iPsiT
        in
          case kind of
            Instrument.Call => {
              price = Real.max (0.0, callRaw),
              delta = deltaC,
              gamma = gamma,
              vega = vega,
              theta = thetaC,
              rho = rhoC,
              vanna = vanna,
              volga = volga
            }
          | Instrument.Put =>
              let
                val deltaP = deltaC - dfQ
                val rhoP = rhoC - k * t * dfR
                val thetaP = thetaC - q * s * dfQ + r * k * dfR
              in
                {
                  price = Real.max (0.0, callRaw - s * dfQ + k * dfR),
                  delta = deltaP,
                  gamma = gamma,
                  vega = vega,
                  theta = thetaP,
                  rho = rhoP,
                  vanna = vanna,
                  volga = volga
                }
              end
        end
    end

  (* ---- 4. Merton (1976) Lognormal Jump-Diffusion ---- *)

  fun mertonJump {
      kind, spot, strike, rate, divYield, expiry,
      params = {vol, lambda, jumpMean, jumpVol}
    } : greeks =
    let
      val whereName = "mertonJump"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val t = checkNonNeg (whereName, "expiry", expiry)
      val v = checkPos (whereName, "vol", vol)
      val lam = checkNonNeg (whereName, "lambda", lambda)
      val muJ = checkFinite (whereName, "jumpMean", jumpMean)
      val sigJ = checkNonNeg (whereName, "jumpVol", jumpVol)
    in
      if Real.== (t, 0.0) orelse Real.== (lam, 0.0) then
        bsmUnchecked (kind, s, k, r, q, v, t)
      else
        let
          val lnM = muJ + 0.5 * sigJ * sigJ
          val jumpK = Special.expm1 lnM
          val m = 1.0 + jumpK
          val lamPrime = lam * m
          val lamPrimeT = lamPrime * t
          val lamT = lam * t
          val sigJ2 = sigJ * sigJ
          val v2 = v * v
          val () =
            if not (Real.isFinite lamPrimeT) orelse lamPrimeT < 0.0 then
              fail (whereName, "effective jump intensity overflowed")
            else ()

          fun evalTerm (n : int, wN : real) : greeks =
            let
              val nr = Real.fromInt n
              val rn = r - lam * jumpK + nr * lnM / t
              val vn = Math.sqrt (v2 + nr * sigJ2 / t)
              val gn =
                if Real.isFinite (Math.exp (~rn * t)) then
                  bsmUnchecked (kind, s, k, rn, q, vn, t)
                else
                  (* Fallback via spot scaling c_n = exp(-lam*k*T) * m^n if rn*T would overflow *)
                  let
                    val logCn = ~(lam * jumpK * t) + nr * lnM
                    val pn =
                      Math.exp (nr * Math.ln lamT - lamT - Special.lgamma (nr + 1.0))
                    val cn = Math.exp logCn
                    val g0 = bsmUnchecked (kind, s * cn, k, r, q, vn, t)
                    val ratio = if wN > 0.0 then pn / wN else 0.0
                  in
                    {
                      price = ratio * #price g0,
                      delta = ratio * cn * #delta g0,
                      gamma = ratio * cn * cn * #gamma g0,
                      vega = ratio * #vega g0,
                      theta = ratio * #theta g0 - (rn - r) * ratio * #rho g0 / t,
                      rho = ratio * #rho g0,
                      vanna = ratio * cn * #vanna g0,
                      volga = ratio * #volga g0
                    }
                  end
              val dvndv = v / vn
              val d2vndv2 = (nr * sigJ2 / t) / (vn * vn * vn)
              val thetaTerm =
                #theta gn
                + (rn - r) * (#rho gn / t)
                + lam * jumpK * s * #delta gn
                + (nr * sigJ2 / (2.0 * vn * t * t)) * #vega gn
                + (lam - nr / t) * #price gn
            in
              {
                price = wN * #price gn,
                delta = wN * #delta gn,
                gamma = wN * #gamma gn,
                vega = wN * #vega gn * dvndv,
                theta = wN * thetaTerm,
                rho = wN * #rho gn,
                vanna = wN * #vanna gn * dvndv,
                volga = wN * (#volga gn * dvndv * dvndv + #vega gn * d2vndv2)
              }
            end

          fun addGreeks (a : greeks, b : greeks) : greeks = {
            price = #price a + #price b,
            delta = #delta a + #delta b,
            gamma = #gamma a + #gamma b,
            vega = #vega a + #vega b,
            theta = #theta a + #theta b,
            rho = #rho a + #rho b,
            vanna = #vanna a + #vanna b,
            volga = #volga a + #volga b
          }

          (* Start at Poisson mode n0 = floor(lamPrime * T) to prevent exp(-lamPrime*T) underflow. *)
          val n0 =
            if lamPrimeT >= 1.0e8 then
              fail (whereName, "lambda * T exceeds series summation limit")
            else
              Real.floor lamPrimeT
          val w0 =
            if n0 = 0 then Math.exp (~lamPrimeT)
            else
              Math.exp (Real.fromInt n0 * Math.ln lamPrimeT - lamPrimeT - Special.lgamma (Real.fromInt (n0 + 1)))

          val g0 = evalTerm (n0, w0)

          fun walkUp (n : int, wPrev : real, sumW : real, acc : greeks, steps : int) : real * greeks =
            if steps >= 10000 then (sumW, acc)
            else
              let
                val wCur = wPrev * lamPrimeT / Real.fromInt n
                val gCur = evalTerm (n, wCur)
                val acc' = addGreeks (acc, gCur)
                val sumW' = sumW + wCur
                val pxScale = Real.max (1.0, Real.abs (#price acc'))
              in
                if wCur < 1.0e~16 * w0 andalso Real.abs (#price gCur) < 1.0e~15 * pxScale then
                  (sumW', acc')
                else
                  walkUp (n + 1, wCur, sumW', acc', steps + 1)
              end

          fun walkDown (n : int, wPrev : real, sumW : real, acc : greeks, steps : int) : real * greeks =
            if n < 0 orelse steps >= 10000 then (sumW, acc)
            else
              let
                val wCur = wPrev * Real.fromInt (n + 1) / lamPrimeT
                val gCur = evalTerm (n, wCur)
                val acc' = addGreeks (acc, gCur)
                val sumW' = sumW + wCur
                val pxScale = Real.max (1.0, Real.abs (#price acc'))
              in
                if wCur < 1.0e~16 * w0 andalso Real.abs (#price gCur) < 1.0e~15 * pxScale then
                  (sumW', acc')
                else
                  walkDown (n - 1, wCur, sumW', acc', steps + 1)
              end

          val (sumUp, accUp) = walkUp (n0 + 1, w0, w0, g0, 0)
          val (_, total) = walkDown (n0 - 1, w0, sumUp, accUp, 0)
        in
          {
            price = Real.max (0.0, #price total),
            delta = #delta total,
            gamma = #gamma total,
            vega = #vega total,
            theta = #theta total,
            rho = #rho total,
            vanna = #vanna total,
            volga = #volga total
          }
        end
    end

  (* ---- 5. Reiner-Rubinstein (1991) Single-Barrier Options ---- *)

  fun barrierCore {
      whereName : string,
      kind : Instrument.call_put,
      barrierKind : barrier_kind,
      spot : real,
      strike : real,
      barrierLevel : real,
      rebate : real,
      monitoringSteps : int option,
      rate : real,
      divYield : real,
      vol : real,
      expiry : real
    } : greeks =
    let
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val h = checkPos (whereName, "barrierLevel", barrierLevel)
      val reb = checkNonNeg (whereName, "rebate", rebate)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
      val bgkFactor =
        case monitoringSteps of
          NONE => 0.0
        | SOME m =>
            if m <= 0 then fail (whereName, "monitoringSteps must be >= 1")
            else
              let
                val sgn =
                  case barrierKind of
                    UpAndIn => 1.0
                  | UpAndOut => 1.0
                  | DownAndIn => ~1.0
                  | DownAndOut => ~1.0
              in
                sgn * bgkBeta / Math.sqrt (Real.fromInt m)
              end

      val alreadyHit =
        case barrierKind of
          DownAndOut => s <= h
        | DownAndIn => s <= h
        | UpAndOut => s >= h
        | UpAndIn => s >= h
      val isKnockOut =
        case barrierKind of
          DownAndOut => true
        | UpAndOut => true
        | DownAndIn => false
        | UpAndIn => false
    in
      if alreadyHit then
        if isKnockOut then zeroGreeks reb
        else bsmUnchecked (kind, s, k, r, q, v, t)
      else if Real.== (t, 0.0) then
        if isKnockOut then bsmUnchecked (kind, s, k, r, q, v, 0.0)
        else zeroGreeks reb
      else
        let
          val phiSgn = case kind of Instrument.Call => 1.0 | Instrument.Put => ~1.0
          val etaSgn =
            case barrierKind of
              DownAndIn => 1.0
            | DownAndOut => 1.0
            | UpAndIn => ~1.0
            | UpAndOut => ~1.0
          val lnH0 = Math.ln h
          val lnK = Math.ln k
          val jK = J.const k
          val jQ = J.const q
          val jReb = J.const reb

          (* Evaluate Reiner-Rubinstein formulas A..F in jet space J.t. *)
          fun evalBarrierJet (jS : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t =
            let
              val jSqrtT = J.sqrt jT
              val jVSqrtT = J.mul (jV, jSqrtT)
              val jLnH =
                if Real.== (bgkFactor, 0.0) then J.const lnH0
                else J.add (J.const lnH0, J.scale (bgkFactor, jVSqrtT))
              val hEff = Math.exp (#v jLnH)
              val jV2 = J.sqr jV
              val jB = J.sub (jR, jQ)
              val jMu = J.addConst (J.divide (jB, jV2), ~0.5)
              val jOnePlusMu = J.addConst (jMu, 1.0)
              val jDriftTerm = J.mul (jOnePlusMu, jVSqrtT)
              val jLnS = J.ln jS
              val jLnHS = J.sub (jLnH, jLnS)
              val jLnSK = J.sub (jLnS, J.const lnK)
              val jLnSH = J.neg jLnHS
              val jLnH2SK = J.sub (J.sub (J.scale (2.0, jLnH), J.const lnK), jLnS)
              val x1 = J.add (J.divide (jLnSK, jVSqrtT), jDriftTerm)
              val x2 = J.add (J.divide (jLnSH, jVSqrtT), jDriftTerm)
              val y1 = J.add (J.divide (jLnH2SK, jVSqrtT), jDriftTerm)
              val y2 = J.add (J.divide (jLnHS, jVSqrtT), jDriftTerm)

              val jLogDfR = J.neg (J.mul (jR, jT))
              val jLogDfQ = J.neg (J.mul (jQ, jT))
              val jLogSDfQ = J.add (jLnS, jLogDfQ)
              val jLogKDfR = J.add (J.const lnK, jLogDfR)
              val jTwoMuLnHS = J.scale (2.0, J.mul (jMu, jLnHS))
              val jTwoMu1LnHS = J.scale (2.0, J.mul (jOnePlusMu, jLnHS))

              fun termA () =
                let
                  val t1 = J.scaledNormCdf (jLogSDfQ, J.scale (phiSgn, x1))
                  val t2 = J.scaledNormCdf (jLogKDfR, J.scale (phiSgn, J.sub (x1, jVSqrtT)))
                in
                  J.scale (phiSgn, J.sub (t1, t2))
                end

              fun termB () =
                let
                  val t1 = J.scaledNormCdf (jLogSDfQ, J.scale (phiSgn, x2))
                  val t2 = J.scaledNormCdf (jLogKDfR, J.scale (phiSgn, J.sub (x2, jVSqrtT)))
                in
                  J.scale (phiSgn, J.sub (t1, t2))
                end

              fun termC () =
                let
                  val t1 = J.scaledNormCdf (J.add (jLogSDfQ, jTwoMu1LnHS), J.scale (etaSgn, y1))
                  val t2 = J.scaledNormCdf (J.add (jLogKDfR, jTwoMuLnHS), J.scale (etaSgn, J.sub (y1, jVSqrtT)))
                in
                  J.scale (phiSgn, J.sub (t1, t2))
                end

              fun termD () =
                let
                  val t1 = J.scaledNormCdf (J.add (jLogSDfQ, jTwoMu1LnHS), J.scale (etaSgn, y2))
                  val t2 = J.scaledNormCdf (J.add (jLogKDfR, jTwoMuLnHS), J.scale (etaSgn, J.sub (y2, jVSqrtT)))
                in
                  J.scale (phiSgn, J.sub (t1, t2))
                end

              fun termE () =
                if Real.== (reb, 0.0) then J.const 0.0
                else
                  let
                    val t1 = J.scaledNormCdf (jLogDfR, J.scale (etaSgn, J.sub (x2, jVSqrtT)))
                    val t2 = J.scaledNormCdf (J.add (jLogDfR, jTwoMuLnHS), J.scale (etaSgn, J.sub (y2, jVSqrtT)))
                  in
                    J.mul (jReb, J.sub (t1, t2))
                  end

              fun termF () =
                if Real.== (reb, 0.0) then J.const 0.0
                else
                  let
                    val discr = J.add (J.sqr jMu, J.scale (2.0, J.divide (jR, jV2)))
                  in
                    if #v discr >= 0.0 then
                      let
                        val jLam = J.sqrt discr
                        val jZ = J.add (J.divide (jLnHS, jVSqrtT), J.mul (jLam, jVSqrtT))
                        val jLogP1 = J.mul (J.add (jMu, jLam), jLnHS)
                        val jLogP2 = J.mul (J.sub (jMu, jLam), jLnHS)
                        val t1 = J.scaledNormCdf (jLogP1, J.scale (etaSgn, jZ))
                        val t2 = J.scaledNormCdf (jLogP2, J.scale (etaSgn, J.sub (jZ, J.scale (2.0, J.mul (jLam, jVSqrtT)))))
                      in
                        J.mul (jReb, J.add (t1, t2))
                      end
                    else
                      (* Exact inverse-Gaussian hitting-time integral E[R * exp(-r * tau) * 1_{tau <= T}]
                         for negative rates where mu^2 + 2r/sigma^2 < 0, via t = T * u^2 substitution. *)
                      let
                        val jAbsLn = if #v jLnHS >= 0.0 then jLnHS else J.neg jLnHS
                        val jDrift = J.sub (jB, J.scale (0.5, jV2))
                        val jSignedDrift = if #v jLnHS >= 0.0 then jDrift else J.neg jDrift
                        val nPts = RealVector.length gl32Nodes
                        fun go (i, acc) =
                          if i >= nPts then J.mul (jReb, J.scale (0.5, acc))
                          else
                            let
                              val u = 0.5 * (1.0 + RealVector.sub (gl32Nodes, i))
                              val w = RealVector.sub (gl32Weights, i)
                              val tau = J.scale (u * u, jT)
                              val sqrtTau = J.scale (u, jSqrtT)
                              val num = J.sub (jAbsLn, J.mul (jSignedDrift, tau))
                              val zArg = J.divide (num, J.mul (jV, sqrtTau))
                              val ex = J.sub (J.neg (J.mul (jR, tau)), J.scale (0.5, J.sqr zArg))
                              val contrib =
                                if #v ex < ~745.0 then J.const 0.0
                                else
                                  let
                                    val jac = J.scale (2.0 * invSqrt2Pi / u, J.divide (jAbsLn, J.mul (jV, jSqrtT)))
                                  in
                                    J.mul (jac, J.exp ex)
                                  end
                            in
                              go (i + 1, J.add (acc, J.scale (w, contrib)))
                            end
                      in
                        go (0, J.const 0.0)
                      end
                  end
            in
              case (kind, barrierKind, k > hEff) of
                (Instrument.Call, DownAndIn, true) =>
                  J.add (termC (), termE ())
              | (Instrument.Call, DownAndIn, false) =>
                  J.add (J.add (J.sub (termA (), termB ()), termD ()), termE ())
              | (Instrument.Call, DownAndOut, true) =>
                  J.add (J.sub (termA (), termC ()), termF ())
              | (Instrument.Call, DownAndOut, false) =>
                  J.add (J.sub (termB (), termD ()), termF ())
              | (Instrument.Call, UpAndIn, true) =>
                  J.add (termA (), termE ())
              | (Instrument.Call, UpAndIn, false) =>
                  J.add (J.add (J.sub (termB (), termC ()), termD ()), termE ())
              | (Instrument.Call, UpAndOut, true) =>
                  termF ()
              | (Instrument.Call, UpAndOut, false) =>
                  J.add (J.sub (J.add (J.sub (termA (), termB ()), termC ()), termD ()), termF ())
              | (Instrument.Put, DownAndIn, true) =>
                  J.add (J.add (J.sub (termB (), termC ()), termD ()), termE ())
              | (Instrument.Put, DownAndIn, false) =>
                  J.add (termA (), termE ())
              | (Instrument.Put, DownAndOut, true) =>
                  J.add (J.sub (J.add (J.sub (termA (), termB ()), termC ()), termD ()), termF ())
              | (Instrument.Put, DownAndOut, false) =>
                  termF ()
              | (Instrument.Put, UpAndIn, true) =>
                  J.add (J.add (J.sub (termA (), termB ()), termD ()), termE ())
              | (Instrument.Put, UpAndIn, false) =>
                  J.add (termC (), termE ())
              | (Instrument.Put, UpAndOut, true) =>
                  J.add (J.sub (termB (), termD ()), termF ())
              | (Instrument.Put, UpAndOut, false) =>
                  J.add (J.sub (termA (), termC ()), termF ())
            end

          val jSV = evalBarrierJet (J.var1 s, J.const r, J.var2 v, J.const t)
          val jRT = evalBarrierJet (J.const s, J.var1 r, J.const v, J.var2 t)
          val _ = jK
        in
          {
            price = Real.max (0.0, #v jSV),
            delta = #d1 jSV,
            gamma = #d11 jSV,
            vega = #d2 jSV,
            theta = ~(#d2 jRT),
            rho = #d1 jRT,
            vanna = #d12 jSV,
            volga = #d22 jSV
          }
        end
    end

  fun barrier {
      kind, barrierKind, spot, strike, barrierLevel, rebate,
      rate, divYield, vol, expiry
    } : greeks =
    barrierCore {
      whereName = "barrier",
      kind = kind, barrierKind = barrierKind, spot = spot, strike = strike,
      barrierLevel = barrierLevel, rebate = rebate, monitoringSteps = NONE,
      rate = rate, divYield = divYield, vol = vol, expiry = expiry
    }

  fun barrierDiscrete {
      kind, barrierKind, spot, strike, barrierLevel, rebate, monitoringSteps,
      rate, divYield, vol, expiry
    } : greeks =
    barrierCore {
      whereName = "barrierDiscrete",
      kind = kind, barrierKind = barrierKind, spot = spot, strike = strike,
      barrierLevel = barrierLevel, rebate = rebate, monitoringSteps = SOME monitoringSteps,
      rate = rate, divYield = divYield, vol = vol, expiry = expiry
    }

  (* ---- 6. Kemna-Vorst (1990) Continuous Geometric Asian ---- *)

  fun asianGeometric {kind, spot, strike, rate, divYield, vol, expiry} : greeks =
    let
      val whereName = "asianGeometric"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        bsmUnchecked (kind, s, k, r, q, v, 0.0)
      else
        let
          val sigmaA = v / sqrt3
          val qA = 0.5 * (r + q + (v * v) / 6.0)
          val g = bsmUnchecked (kind, s, k, r, qA, sigmaA, t)
          val dlt = #delta g
          val gam = #gamma g
          val vegaG = #vega g
          val vannaG = #vanna g
          val volgaG = #volga g
          val dDeltaDq = ~(t * (dlt + s * gam))
        in
          {
            price = #price g,
            delta = dlt,
            gamma = gam,
            vega = vegaG / sqrt3 - (v * t * s / 6.0) * dlt,
            theta = #theta g,
            rho = #rho g - 0.5 * t * s * dlt,
            vanna = vannaG / sqrt3 + (v / 6.0) * dDeltaDq,
            volga = volgaG / 3.0
                    - (v * t * s / (3.0 * sqrt3)) * vannaG
                    - (t * s / 6.0) * dlt
                    - (v * v * t * s / 36.0) * dDeltaDq
          }
        end
    end

  (* ---- 7. Turnbull-Wakeman (1991) / Levy (1992) Continuous Arithmetic Asian ---- *)

  fun exprel (x : real) : real =
    if Real.abs x < 1.0e~4 then
      1.0 + x * (0.5 + x * (1.0 / 6.0 + x * (1.0 / 24.0 + x * (1.0 / 120.0 + x / 720.0))))
    else
      Special.expm1 x / x

  fun asianArithmetic {kind, spot, strike, rate, divYield, vol, expiry} : real =
    let
      val whereName = "asianArithmetic"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        (case kind of
           Instrument.Call => Real.max (s - k, 0.0)
         | Instrument.Put => Real.max (k - s, 0.0))
      else
        let
          val b = r - q
          val v2 = v * v
          val beta = b * t
          val alpha = (b + v2) * t
          val apb = alpha + beta
          val m1 = exprel beta
          (* M2 = 2 * integral_0^1 exp((alpha + beta) * u) * (1 - u) * exprel(beta * (1 - u)) du.
             Uses 32-pt Gauss-Legendre near any removable singularity (alpha, beta, or alpha+beta small)
             and exact closed form elsewhere. *)
          val m2 =
            if Real.abs alpha >= 0.05 andalso Real.abs beta >= 0.05 andalso Real.abs apb >= 0.05 then
              2.0 * Math.exp apb / (alpha * apb)
              + (2.0 / beta) * (1.0 / apb - Math.exp beta / alpha)
            else if Real.max (Real.abs alpha, Real.abs beta) <= 25.0 then
              let
                val nPts = RealVector.length gl32Nodes
                fun go (i, acc) =
                  if i >= nPts then acc
                  else
                    let
                      val u = 0.5 * (1.0 + RealVector.sub (gl32Nodes, i))
                      val w = RealVector.sub (gl32Weights, i)
                      val omu = 1.0 - u
                      val integrand = Math.exp (apb * u) * omu * exprel (beta * omu)
                    in
                      go (i + 1, acc + w * integrand)
                    end
              in
                go (0, 0.0)
              end
            else if Real.abs beta < 0.05 then
              (* Exact b -> 0 limit: 2 * (exp(alpha) - 1 - alpha) / alpha^2 *)
              2.0 * (Special.expm1 alpha - alpha) / (alpha * alpha)
            else if Real.abs alpha < 0.05 then
              (* Exact b + v^2 -> 0 limit: 2 * (exp(beta) - exprel(beta)) / beta *)
              2.0 * (Math.exp beta - m1) / beta
            else
              (* Exact 2b + v^2 -> 0 limit: 2 * (exprel(beta) - 1) / beta *)
              2.0 * (m1 - 1.0) / beta
          val m1Sq = m1 * m1
          val relVar = (m2 - m1Sq) / m1Sq
          val varLog =
            if relVar <= 0.0 then 0.0
            else Special.log1p relVar
          val dfR = Math.exp (~r * t)
        in
          if varLog <= 1.0e~28 then
            (case kind of
               Instrument.Call => Real.max (0.0, dfR * (s * m1 - k))
             | Instrument.Put => Real.max (0.0, dfR * (k - s * m1)))
          else
            let
              val bA = Math.ln m1 / t
              val qA = r - bA
              val sigmaA = Math.sqrt (varLog / t)
            in
              #price (bsmUnchecked (kind, s, k, r, qA, sigmaA, t))
            end
        end
    end

  (* ---- 8. Conze-Viswanathan (1991) / Goldman-Sosin-Gatto (1979) Lookback Options ---- *)

  (* Smooth singularity-free helper H(a, z) = (exp(-2*a*z)*N(-a + z) - N(-a - z)) / (2*z)
     = integral_0^1 [phi(a + u*z) - a * exp(-2*a*u*z) * N(-a + u*z)] du. *)
  fun lookbackHJet (a : J.t, z : J.t) : J.t =
    if Real.abs (#v z) < 0.05 then
      let
        val nPts = RealVector.length gl8Nodes
        fun go (i, acc) =
          if i >= nPts then J.scale (0.5, acc)
          else
            let
              val u = 0.5 * (1.0 + RealVector.sub (gl8Nodes, i))
              val w = RealVector.sub (gl8Weights, i)
              val uz = J.scale (u, z)
              val t1 = J.normPdfJ (J.add (a, uz))
              val logSc = J.scale (~2.0, J.mul (a, uz))
              val t2 = J.mul (a, J.scaledNormCdf (logSc, J.sub (uz, a)))
            in
              go (i + 1, J.add (acc, J.scale (w, J.sub (t1, t2))))
            end
      in
        go (0, J.const 0.0)
      end
    else
      let
        val logSc = J.scale (~2.0, J.mul (a, z))
        val t1 = J.scaledNormCdf (logSc, J.sub (z, a))
        val t2 = J.normCdfJ (J.neg (J.add (a, z)))
      in
        J.divide (J.sub (t1, t2), J.scale (2.0, z))
      end

  fun lookback {
      kind, lookbackKind, spot, strike, extremum, rate, divYield, vol, expiry
    } : greeks =
    let
      val whereName = "lookback"
      val s = checkPos (whereName, "spot", spot)
      val ext = checkPos (whereName, "extremum", extremum)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
      val k =
        case lookbackKind of
          FixedStrike => checkPos (whereName, "strike", strike)
        | FloatingStrike => checkNonNeg (whereName, "strike", strike)
      val () =
        case (lookbackKind, kind) of
          (FloatingStrike, Instrument.Call) =>
            if ext > s then fail (whereName, "FloatingStrike Call requires extremum <= spot") else ()
        | (FloatingStrike, Instrument.Put) =>
            if ext < s then fail (whereName, "FloatingStrike Put requires extremum >= spot") else ()
        | (FixedStrike, Instrument.Call) =>
            if ext < s then fail (whereName, "FixedStrike Call requires extremum >= spot") else ()
        | (FixedStrike, Instrument.Put) =>
            if ext > s then fail (whereName, "FixedStrike Put requires extremum <= spot") else ()
    in
      if Real.== (t, 0.0) then
        (case (lookbackKind, kind) of
           (FloatingStrike, Instrument.Call) =>
             {price = Real.max (s - ext, 0.0), delta = 1.0, gamma = 0.0,
              vega = 0.0, theta = 0.0, rho = 0.0, vanna = 0.0, volga = 0.0}
         | (FloatingStrike, Instrument.Put) =>
             {price = Real.max (ext - s, 0.0), delta = ~1.0, gamma = 0.0,
              vega = 0.0, theta = 0.0, rho = 0.0, vanna = 0.0, volga = 0.0}
         | (FixedStrike, Instrument.Call) => zeroGreeks (Real.max (ext - k, 0.0))
         | (FixedStrike, Instrument.Put) => zeroGreeks (Real.max (k - ext, 0.0)))
      else
        let
          val jQ = J.const q
          fun evalLookbackJet (jS : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t =
            let
              val jSqrtT = J.sqrt jT
              val jVSqrtT = J.mul (jV, jSqrtT)
              val jB = J.sub (jR, jQ)
              val jZ = J.divide (J.mul (jB, jSqrtT), jV)
              val jDfR = J.exp (J.neg (J.mul (jR, jT)))
              val jDfQ = J.exp (J.neg (J.mul (jQ, jT)))
              val jSDfQ = J.mul (jS, jDfQ)
              val jExtraPref = J.mul (jSDfQ, jVSqrtT)

              (* Standard floating-call / fixed-put extra term: S * exp(-qT) * v*sqrt(T) * H(a0, z) *)
              fun callMinCore (refLvl : real) : J.t =
                let
                  val jRef = J.const refLvl
                  val a0 = J.add (J.divide (J.ln (J.divide (jS, jRef)), jVSqrtT), J.scale (0.5, jVSqrtT))
                  val a1 = J.add (a0, jZ)
                  val a2 = J.sub (a1, jVSqrtT)
                  val extra = J.mul (jExtraPref, lookbackHJet (a0, jZ))
                in
                  (case lookbackKind of
                     FloatingStrike =>
                       J.add (J.sub (J.mul (jSDfQ, J.normCdfJ a1), J.mul (J.mul (jRef, jDfR), J.normCdfJ a2)), extra)
                   | FixedStrike =>
                       J.add (J.sub (J.mul (J.mul (jRef, jDfR), J.normCdfJ (J.neg a2)), J.mul (jSDfQ, J.normCdfJ (J.neg a1))), extra))
                end

              (* Standard floating-put / fixed-call extra term: S * exp(-qT) * v*sqrt(T) * H(-b0, -z) *)
              fun putMaxCore (refLvl : real) : J.t =
                let
                  val jRef = J.const refLvl
                  val b0 = J.add (J.divide (J.ln (J.divide (jS, jRef)), jVSqrtT), J.scale (0.5, jVSqrtT))
                  val b1 = J.add (b0, jZ)
                  val b2 = J.sub (b1, jVSqrtT)
                  val extra = J.mul (jExtraPref, lookbackHJet (J.neg b0, J.neg jZ))
                in
                  (case lookbackKind of
                     FloatingStrike =>
                       J.add (J.sub (J.mul (J.mul (jRef, jDfR), J.normCdfJ (J.neg b2)), J.mul (jSDfQ, J.normCdfJ (J.neg b1))), extra)
                   | FixedStrike =>
                       J.add (J.sub (J.mul (jSDfQ, J.normCdfJ b1), J.mul (J.mul (jRef, jDfR), J.normCdfJ b2)), extra))
                end
            in
              case (lookbackKind, kind) of
                (FloatingStrike, Instrument.Call) => callMinCore ext
              | (FloatingStrike, Instrument.Put) => putMaxCore ext
              | (FixedStrike, Instrument.Call) =>
                  if k > ext then putMaxCore k
                  else J.add (J.scale (ext - k, jDfR), putMaxCore ext)
              | (FixedStrike, Instrument.Put) =>
                  if k < ext then callMinCore k
                  else J.add (J.scale (k - ext, jDfR), callMinCore ext)
            end

          val jSV = evalLookbackJet (J.var1 s, J.const r, J.var2 v, J.const t)
          val jRT = evalLookbackJet (J.const s, J.var1 r, J.const v, J.var2 t)
        in
          {
            price = Real.max (0.0, #v jSV),
            delta = #d1 jSV,
            gamma = #d11 jSV,
            vega = #d2 jSV,
            theta = ~(#d2 jRT),
            rho = #d1 jRT,
            vanna = #d12 jSV,
            volga = #d22 jSV
          }
        end
    end

  (* ---- 9. Digital (Binary) Options: Cash-or-Nothing & Asset-or-Nothing ---- *)

  fun digital {kind, digitalKind, spot, strike, rate, divYield, vol, expiry} : greeks =
    let
      val whereName = "digital"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
      val () =
        case digitalKind of
          CashOrNothing cashPay => ignore (checkNonNeg (whereName, "cashPayout", cashPay))
        | AssetOrNothing => ()
      val phi = case kind of Instrument.Call => 1.0 | Instrument.Put => ~1.0
    in
      if Real.== (t, 0.0) then
        let
          val ind =
            case kind of
              Instrument.Call => if s > k then 1.0 else if s < k then 0.0 else 0.5
            | Instrument.Put => if s < k then 1.0 else if s > k then 0.0 else 0.5
        in
          case digitalKind of
            CashOrNothing cashPay => zeroGreeks (cashPay * ind)
          | AssetOrNothing =>
              {price = s * ind, delta = ind, gamma = 0.0, vega = 0.0,
               theta = 0.0, rho = 0.0, vanna = 0.0, volga = 0.0}
        end
      else
        let
          val dfR = Math.exp (~r * t)
          val dfQ = Math.exp (~q * t)
          val sqrtT = Math.sqrt t
          val vSqrtT = v * sqrtT
        in
          if vSqrtT <= 0.0 then
            let
              val sDisc = s * dfQ
              val kDisc = k * dfR
              val ind =
                case kind of
                  Instrument.Call => if sDisc > kDisc then 1.0 else if sDisc < kDisc then 0.0 else 0.5
                | Instrument.Put => if sDisc < kDisc then 1.0 else if sDisc > kDisc then 0.0 else 0.5
            in
              case digitalKind of
                CashOrNothing cashPay =>
                  let val px = cashPay * dfR * ind
                  in {price = px, delta = 0.0, gamma = 0.0, vega = 0.0,
                      theta = r * px, rho = ~(t * px), vanna = 0.0, volga = 0.0} end
              | AssetOrNothing =>
                  let val px = sDisc * ind
                  in {price = px, delta = dfQ * ind, gamma = 0.0, vega = 0.0,
                      theta = q * px, rho = 0.0, vanna = 0.0, volga = 0.0} end
            end
          else
            let
              val d1 = (Math.ln (s / k) + (r - q + 0.5 * v * v) * t) / vSqrtT
              val d2 = d1 - vSqrtT
              val v2 = v * v
            in
              case digitalKind of
                CashOrNothing cashPay =>
                  let
                    val nd2 = normPdf d2
                    val prob =
                      case kind of
                        Instrument.Call => normCdf d2
                      | Instrument.Put => normSf d2
                    val px = cashPay * dfR * prob
                    val c = phi * cashPay * dfR * nd2
                  in
                    {
                      price = px,
                      delta = c / (s * vSqrtT),
                      gamma = ~(c * d1) / (s * s * v2 * t),
                      vega = ~(c * d1) / v,
                      theta = r * px - c * ((r - q) / vSqrtT - d1 / (2.0 * t)),
                      rho = ~(t * px) + c * (sqrtT / v),
                      vanna = c * (d1 * d2 - 1.0) / (s * v2 * sqrtT),
                      volga = ~(c * (d1 * d1 * d2 - d1 - d2)) / v2
                    }
                  end
              | AssetOrNothing =>
                  let
                    val nd1 = normPdf d1
                    val prob =
                      case kind of
                        Instrument.Call => normCdf d1
                      | Instrument.Put => normSf d1
                    val px = s * dfQ * prob
                    val a = phi * s * dfQ * nd1
                  in
                    {
                      price = px,
                      delta = dfQ * prob + a / (s * vSqrtT),
                      gamma = ~(a * d2) / (s * s * v2 * t),
                      vega = ~(a * d2) / v,
                      theta = q * px - a * ((r - q) / vSqrtT - d2 / (2.0 * t)),
                      rho = a * (sqrtT / v),
                      vanna = a * (d2 * d2 - 1.0) / (s * v2 * sqrtT),
                      volga = ~(a * (d1 * d2 * d2 - d1 - d2)) / v2
                    }
                  end
            end
        end
    end

  (* ---- 10. Bjerksund-Stensland (2002) Closed-Form American Options ---- *)

  fun bs2002CallJet (jS : J.t, jK : J.t, jR : J.t, jQ : J.t, jV : J.t, jT : J.t) : J.t =
    let
      val jV2 = J.sqr jV
      val jB = J.sub (jR, jQ)
      val jBOverV2 = J.divide (jB, jV2)
      (* Cancellation-free discriminant: (b/v^2 + 1/2)^2 + 2q/v^2 > 0 for all q > 0, r in R. *)
      val jHalfPlusB = J.addConst (jBOverV2, 0.5)
      val jDiscr = J.add (J.sqr jHalfPlusB, J.scale (2.0, J.divide (jQ, jV2)))
      val jBeta = J.add (J.sub (J.const 0.5, jBOverV2), J.sqrt jDiscr)
      val jBInf = J.mul (J.divide (jBeta, J.addConst (jBeta, ~1.0)), jK)
      val jROverQ = J.divide (jR, jQ)
      val jB0 = if #v jROverQ > 1.0 then J.mul (jROverQ, jK) else jK
      val jDiffB = J.sub (jBInf, jB0)
      val jK2OverDen = J.divide (J.sqr jK, J.mul (jDiffB, jB0))
      val jT1 = J.scale (bs2002Alpha, jT)
      val jTMinusT1 = J.sub (jT, jT1)

      fun boundary (jTau : J.t) : J.t =
        let
          val jArg = J.add (J.mul (jB, jTau), J.scale (2.0, J.mul (jV, J.sqrt jTau)))
          (* C1-smooth cap at tau* = v^2 / b^2 for negative b so X2 >= X1 >= B0 for all T > 0. *)
          val jSafeArg =
            if #v jB < 0.0 andalso #v jTau > #v jV2 / (#v jB * #v jB) then
              J.divide (jV2, J.neg jB)
            else
              jArg
          val jH = J.neg (J.mul (jSafeArg, jK2OverDen))
        in
          J.add (jB0, J.mul (jDiffB, J.sub (J.const 1.0, J.exp jH)))
        end

      val jX2 = boundary jT
      val jX1 = boundary jTMinusT1
      val jLnS = J.ln jS
      val jLnK = J.ln jK
      val jLnX1 = J.ln jX1
      val jLnX2 = J.ln jX2

      fun alphaOf (jX : J.t, jLnX : J.t) : J.t =
        J.mul (J.sub (jX, jK), J.exp (J.neg (J.mul (jBeta, jLnX))))

      fun phiFn (jTau : J.t, jGamma : J.t, jLnH : J.t, jLnI : J.t) : J.t =
        let
          val jVSqrtTau = J.mul (jV, J.sqrt jTau)
          val jDrift = J.add (jB, J.mul (J.addConst (jGamma, ~0.5), jV2))
          val jLam = J.mul (J.add (J.sub (J.mul (jGamma, jB), jR),
                                   J.scale (0.5, J.mul (J.mul (jGamma, J.addConst (jGamma, ~1.0)), jV2))),
                            jTau)
          val jKappa = J.add (J.scale (2.0, jBOverV2), J.addConst (J.scale (2.0, jGamma), ~1.0))
          val jLogPref = J.add (jLam, J.mul (jGamma, jLnS))
          val jLnIS = J.sub (jLnI, jLnS)
          val jD = J.neg (J.divide (J.add (J.sub (jLnS, jLnH), J.mul (jDrift, jTau)), jVSqrtTau))
          val jD2 = J.sub (jD, J.divide (J.scale (2.0, jLnIS), jVSqrtTau))
          val t1 = J.scaledNormCdf (jLogPref, jD)
          val t2 = J.scaledNormCdf (J.add (jLogPref, J.mul (jKappa, jLnIS)), jD2)
        in
          J.sub (t1, t2)
        end

      fun psiFn (jGamma : J.t, jLnH : J.t) : J.t =
        let
          val jVSqrtT1 = J.mul (jV, J.sqrt jT1)
          val jVSqrtT = J.mul (jV, J.sqrt jT)
          val jDrift = J.add (jB, J.mul (J.addConst (jGamma, ~0.5), jV2))
          val jDriftT1 = J.mul (jDrift, jT1)
          val jDriftT = J.mul (jDrift, jT)
          val jLam = J.mul (J.add (J.sub (J.mul (jGamma, jB), jR),
                                   J.scale (0.5, J.mul (J.mul (jGamma, J.addConst (jGamma, ~1.0)), jV2))),
                            jT)
          val jKappa = J.add (J.scale (2.0, jBOverV2), J.addConst (J.scale (2.0, jGamma), ~1.0))
          val jLogPref = J.add (jLam, J.mul (jGamma, jLnS))

          val jLnSI1 = J.sub (jLnS, jLnX1)
          val jLnI22SI1 = J.sub (J.scale (2.0, jLnX2), J.add (jLnS, jLnX1))
          val e1 = J.divide (J.add (jLnSI1, jDriftT1), jVSqrtT1)
          val e2 = J.divide (J.add (jLnI22SI1, jDriftT1), jVSqrtT1)
          val e3 = J.divide (J.sub (jLnSI1, jDriftT1), jVSqrtT1)
          val e4 = J.divide (J.sub (jLnI22SI1, jDriftT1), jVSqrtT1)

          val f1 = J.divide (J.add (J.sub (jLnS, jLnH), jDriftT), jVSqrtT)
          val f2 = J.divide (J.add (J.sub (J.scale (2.0, jLnX2), J.add (jLnS, jLnH)), jDriftT), jVSqrtT)
          val f3 = J.divide (J.add (J.sub (J.scale (2.0, jLnX1), J.add (jLnS, jLnH)), jDriftT), jVSqrtT)
          val f4 = J.divide (J.add (J.sub (J.add (jLnS, J.scale (2.0, jLnX1)),
                                           J.add (jLnH, J.scale (2.0, jLnX2))), jDriftT), jVSqrtT)

          val jLogI2S = J.mul (jKappa, J.sub (jLnX2, jLnS))
          val jLogI1S = J.mul (jKappa, J.sub (jLnX1, jLnS))
          val jLogI1I2 = J.mul (jKappa, J.sub (jLnX1, jLnX2))

          val m1 = J.scaledBvnCdf (jLogPref, J.neg e1, J.neg f1, bs2002Rho)
          val m2 = J.scaledBvnCdf (J.add (jLogPref, jLogI2S), J.neg e2, J.neg f2, bs2002Rho)
          val m3 = J.scaledBvnCdf (J.add (jLogPref, jLogI1S), J.neg e3, J.neg f3, ~bs2002Rho)
          val m4 = J.scaledBvnCdf (J.add (jLogPref, jLogI1I2), J.neg e4, J.neg f4, ~bs2002Rho)
        in
          J.add (J.sub (J.sub (m1, m2), m3), m4)
        end
    in
      if #v jS >= #v jX2 then
        J.sub (jS, jK)
      else
        let
          val jOne = J.const 1.0
          val jZero = J.const 0.0
          val aX2 = alphaOf (jX2, jLnX2)
          val aX1 = alphaOf (jX1, jLnX1)
          val jSBeta = J.exp (J.mul (jBeta, jLnS))
          val p1 = J.mul (aX2, J.sub (jSBeta, phiFn (jT1, jBeta, jLnX2, jLnX2)))
          val p2 = J.sub (phiFn (jT1, jOne, jLnX2, jLnX2), phiFn (jT1, jOne, jLnX1, jLnX2))
          val p3 = J.mul (jK, J.sub (phiFn (jT1, jZero, jLnX1, jLnX2), phiFn (jT1, jZero, jLnX2, jLnX2)))
          val p4 = J.mul (aX1, J.sub (phiFn (jT1, jBeta, jLnX1, jLnX2), psiFn (jBeta, jLnX1)))
          val p5 = J.sub (psiFn (jOne, jLnX1), psiFn (jOne, jLnK))
          val p6 = J.mul (jK, J.sub (psiFn (jZero, jLnK), psiFn (jZero, jLnX1)))
          val _ = jTMinusT1
        in
          J.add (J.add (J.add (p1, p2), J.add (p3, p4)), J.add (p5, p6))
        end
    end

  fun americanBjerksundStensland {kind, spot, strike, rate, divYield, vol, expiry} : greeks =
    let
      val whereName = "americanBjerksundStensland"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        bsmUnchecked (kind, s, k, r, q, v, 0.0)
      else
        case kind of
          Instrument.Call =>
            if q <= 0.0 then
              (* No dividend yield: early exercise of an American Call is never optimal. *)
              bsmUnchecked (Instrument.Call, s, k, r, q, v, t)
            else
              let
                val euro = bsmUnchecked (Instrument.Call, s, k, r, q, v, t)
                val jSV = bs2002CallJet (J.var1 s, J.const k, J.const r, J.const q, J.var2 v, J.const t)
              in
                if not (Real.isFinite (#v jSV)) orelse #v jSV < #price euro then
                  euro
                else
                  let
                    val jRT = bs2002CallJet (J.const s, J.const k, J.var1 r, J.const q, J.const v, J.var2 t)
                  in
                    {
                      price = Real.max (#price euro, #v jSV),
                      delta = #d1 jSV,
                      gamma = #d11 jSV,
                      vega = #d2 jSV,
                      theta = ~(#d2 jRT),
                      rho = #d1 jRT,
                      vanna = #d12 jSV,
                      volga = #d22 jSV
                    }
                  end
              end
        | Instrument.Put =>
            if r <= 0.0 then
              (* Non-positive interest rate: early exercise of an American Put is never optimal. *)
              bsmUnchecked (Instrument.Put, s, k, r, q, v, t)
            else
              let
                (* Exact Bjerksund-Stensland put-call transformation:
                   P(S, K, T, r, q, v) = C(K, S, T, q, r, v). *)
                val euro = bsmUnchecked (Instrument.Put, s, k, r, q, v, t)
                val jSV = bs2002CallJet (J.const k, J.var1 s, J.const q, J.const r, J.var2 v, J.const t)
              in
                if not (Real.isFinite (#v jSV)) orelse #v jSV < #price euro then
                  euro
                else
                  let
                    val jRT = bs2002CallJet (J.const k, J.const s, J.const q, J.var1 r, J.const v, J.var2 t)
                  in
                    {
                      price = Real.max (#price euro, #v jSV),
                      delta = #d1 jSV,
                      gamma = #d11 jSV,
                      vega = #d2 jSV,
                      theta = ~(#d2 jRT),
                      rho = #d1 jRT,
                      vanna = #d12 jSV,
                      volga = #d22 jSV
                    }
                  end
              end
    end

  (* ---- 11. Bachelier Normal Implied Volatility Inverter ---- *)

  (* Evaluate m(u) = 1/u - N(-u)/phi(u) > 0 accurately for all u > 0 without cancellation. *)
  fun bachelierScaledTimeVal (u : real) : real =
    if u >= 4.0 then
      (* Laplace continued fraction:
         1/u - N(-u)/phi(u) = 1 / (u * (u^2 + 1 + 2*u / (u + 3 / (u + 4 / ...)))) *)
      let
        fun cf (k : int, acc : real) : real =
          if k < 2 then acc
          else cf (k - 1, Real.fromInt k / (u + acc))
        val tail = cf (28, 0.0)
      in
        1.0 / (u * (u * u + 1.0 + u * tail))
      end
    else
      1.0 / u - sqrtHalfPi * Special.erfcx (u / sqrtTwo)

  fun impliedVolNormal {kind, forward, strike, discountFactor, expiry, targetPrice} : real =
    let
      val whereName = "impliedVolNormal"
      val f = checkFinite (whereName, "forward", forward)
      val k = checkFinite (whereName, "strike", strike)
      val df = checkPos (whereName, "discountFactor", discountFactor)
      val t = checkPos (whereName, "expiry", expiry)
      val tgt = checkFinite (whereName, "targetPrice", targetPrice)
      val undisc = tgt / df
      val intrinsic =
        case kind of
          Instrument.Call => Real.max (f - k, 0.0)
        | Instrument.Put => Real.max (k - f, 0.0)
      val cTime = undisc - intrinsic
      val () =
        if not (Real.isFinite cTime) orelse cTime <= 0.0 then
          fail (whereName, "targetPrice violates Bachelier no-arbitrage lower bound")
        else ()
      val sqrtT = Math.sqrt t
      val dAbs = Real.abs (f - k)
    in
      if Real.== (dAbs, 0.0) then
        cTime * sqrt2Pi / sqrtT
      else
        let
          val thetaStar = cTime / dAbs
          val lnTheta = Math.ln thetaStar

          (* g(u) = ln f(u) - ln thetaStar, strictly decreasing on (0, +inf). *)
          fun evalLogObj (u : real) : real * real * real =
            let
              val m = bachelierScaledTimeVal u
              val lnF = ~0.5 * u * u - halfLn2Pi + Math.ln m
              val g = lnF - lnTheta
              val g1 = ~1.0 / (u * u * m)
              val g2 = ~g1 * ((u * u + 2.0) / u + g1)
            in
              (g, g1, g2)
            end

          (* Asymptotic Choi-Kim-Kwak / Jaeckel initial guess. *)
          val u0 =
            if thetaStar > 0.2 then
              1.0 / (sqrt2Pi * (thetaStar + 0.5))
            else
              let
                val w = Real.max (1.0, ~2.0 * (lnTheta + halfLn2Pi))
              in
                Math.sqrt (Real.max (0.25, w - 3.0 * Math.ln w))
              end

          (* Establish guaranteed bracket (uLo, uHi) with g(uLo) >= 0 >= g(uHi). *)
          fun expandLo (u : real, steps : int) : real =
            let val (g, _, _) = evalLogObj u in
              if g >= 0.0 then u
              else if steps <= 0 then
                fail (whereName, "failed to bracket lower normal implied volatility")
              else expandLo (0.5 * u, steps - 1)
            end

          fun expandHi (u : real, steps : int) : real =
            let val (g, _, _) = evalLogObj u in
              if g <= 0.0 then u
              else if steps <= 0 then
                fail (whereName, "failed to bracket upper normal implied volatility")
              else expandHi (2.0 * u, steps - 1)
            end

          val (g0, _, _) = evalLogObj u0
          val (uLo0, uHi0) =
            if g0 > 0.0 then (u0, expandHi (Real.max (u0 * 2.0, 1.0), 80))
            else if g0 < 0.0 then (expandLo (u0 * 0.5, 80), u0)
            else (u0, u0)

          (* Safeguarded Halley refinement to 1e-14 relative accuracy. *)
          fun refine (u : real, lo : real, hi : real, iter : int) : real =
            if iter >= 64 orelse (hi - lo) <= 1.0e~15 * Real.max (1.0, u) then u
            else
              let
                val (g, g1, g2) = evalLogObj u
                val (lo', hi') =
                  if g > 0.0 then (Real.max (lo, u), hi)
                  else (lo, Real.min (hi, u))
              in
                if Real.abs g <= 1.0e~14 then u
                else
                  let
                    val denom = g1 - 0.5 * g * g2 / g1
                    val step =
                      if Real.isFinite denom andalso Real.abs denom > 1.0e~300 then
                        g / denom
                      else
                        g / g1
                    val cand = u - step
                    val nextU =
                      if Real.isFinite cand andalso cand > lo' andalso cand < hi' then cand
                      else 0.5 * (lo' + hi')
                  in
                    if Real.abs (nextU - u) <= 1.0e~14 * Real.max (1.0, nextU) then nextU
                    else refine (nextU, lo', hi', iter + 1)
                  end
              end

          val uStar =
            if Real.== (uLo0, uHi0) then u0
            else refine (u0, uLo0, uHi0, 0)
        in
          dAbs / (uStar * sqrtT)
        end
    end

  (* ---- 12. Ikeda-Kunitomo (1992) Double-Barrier Options + BGK Discrete Monitoring ---- *)

  fun doubleBarrier {
      kind, doubleBarrierKind, spot, strike, lowerBarrier, upperBarrier,
      rebate, monitoringSteps, rate, divYield, vol, expiry
    } : greeks =
    let
      val whereName = "doubleBarrier"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val loB = checkPos (whereName, "lowerBarrier", lowerBarrier)
      val hiB = checkPos (whereName, "upperBarrier", upperBarrier)
      val () =
        if loB >= hiB then fail (whereName, "lowerBarrier must be strictly less than upperBarrier")
        else ()
      val reb = checkNonNeg (whereName, "rebate", rebate)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
      val bgkCoeff =
        case monitoringSteps of
          NONE => 0.0
        | SOME m =>
            if m <= 0 then fail (whereName, "monitoringSteps must be >= 1")
            else bgkBeta / Math.sqrt (Real.fromInt m)
      val isKo =
        case doubleBarrierKind of
          DoubleKnockOut => true
        | DoubleKnockIn => false
      val alreadyHit = s <= loB orelse s >= hiB
    in
      if alreadyHit then
        if isKo then
          let
            val dfR = Math.exp (~r * t)
            val px = reb * dfR
          in
            {price = px, delta = 0.0, gamma = 0.0, vega = 0.0,
             theta = r * px, rho = ~(t * px), vanna = 0.0, volga = 0.0}
          end
        else
          bsmUnchecked (kind, s, k, r, q, v, t)
      else if Real.== (t, 0.0) then
        if isKo then bsmUnchecked (kind, s, k, r, q, v, 0.0)
        else zeroGreeks reb
      else
        let
          val lnL0 = Math.ln loB
          val lnU0 = Math.ln hiB
          val lnK = Math.ln k
          val jQ = J.const q
          val jK = J.const k
          val jReb = J.const reb

          (* Scaled normal interval integral exp(logScale) * (N(dLo) - N(dHi)) with dLo >= dHi,
             flipping to negative tail when both bounds are positive to avoid cancellation. *)
          fun scaledNormDiff (jLogSc : J.t, jDLo : J.t, jDHi : J.t) : J.t =
            if #v jDHi > 0.0 then
              J.sub (J.scaledNormCdf (jLogSc, J.neg jDHi), J.scaledNormCdf (jLogSc, J.neg jDLo))
            else
              J.sub (J.scaledNormCdf (jLogSc, jDLo), J.scaledNormCdf (jLogSc, jDHi))

          fun evalDkoJet (jS : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t =
            let
              val jSqrtT = J.sqrt jT
              val jVSqrtT = J.mul (jV, jSqrtT)
              val jShift = J.scale (bgkCoeff, jVSqrtT)
              val jLnL =
                if Real.== (bgkCoeff, 0.0) then J.const lnL0
                else J.sub (J.const lnL0, jShift)
              val jLnU =
                if Real.== (bgkCoeff, 0.0) then J.const lnU0
                else J.add (J.const lnU0, jShift)
              val jLnS = J.ln jS
              val jA = J.sub (jLnL, jLnS)
              val jC = J.sub (jLnU, jLnS)
              val jW = J.sub (jLnU, jLnL)
              val jV2 = J.sqr jV
              val jB = J.sub (jR, jQ)
              val jNu = J.sub (jB, J.scale (0.5, jV2))
              val jMu = J.divide (jNu, jV2)
              val jMu1 = J.addConst (jMu, 1.0)
              val jLogDfR = J.neg (J.mul (jR, jT))
              val jLogDfQ = J.neg (J.mul (jQ, jT))
              val jLogSDfQ = J.add (jLnS, jLogDfQ)
              val jLogKDfR = J.add (J.const lnK, jLogDfR)

              val lEff = Math.exp (#v jLnL)
              val uEff = Math.exp (#v jLnU)
              val hasPayoff =
                case kind of
                  Instrument.Call => k < uEff
                | Instrument.Put => k > lEff
              val (jXlo, jXhi) =
                case kind of
                  Instrument.Call =>
                    (if k > lEff then J.sub (J.const lnK, jLnS) else jA, jC)
                | Instrument.Put =>
                    (jA, if k < uEff then J.sub (J.const lnK, jLnS) else jC)

              val corridorRatio = #v jW / #v jVSqrtT

              val (jPayoff, jSurvProb) =
                if corridorRatio >= 0.5 then
                  (* Ikeda-Kunitomo (1992) image series *)
                  let
                    val jDrift1 = J.mul (J.add (jB, J.scale (0.5, jV2)), jT)
                    val jDrift2 = J.mul (jNu, jT)

                    fun evalImage (jY0 : J.t) : J.t * J.t =
                      let
                        val jMuY0 = J.mul (jMu, jY0)
                        val payTerm =
                          if not hasPayoff then J.const 0.0
                          else
                            let
                              val jD1Lo = J.divide (J.add (J.sub (jY0, jXlo), jDrift1), jVSqrtT)
                              val jD1Hi = J.divide (J.add (J.sub (jY0, jXhi), jDrift1), jVSqrtT)
                              val jD2Lo = J.sub (jD1Lo, jVSqrtT)
                              val jD2Hi = J.sub (jD1Hi, jVSqrtT)
                              val jSPart = scaledNormDiff (J.add (jLogSDfQ, J.mul (jMu1, jY0)), jD1Lo, jD1Hi)
                              val jKPart = scaledNormDiff (J.add (jLogKDfR, jMuY0), jD2Lo, jD2Hi)
                            in
                              case kind of
                                Instrument.Call => J.sub (jSPart, jKPart)
                              | Instrument.Put => J.sub (jKPart, jSPart)
                            end
                        val survTerm =
                          if Real.== (reb, 0.0) then J.const 0.0
                          else
                            let
                              val jDsLo = J.divide (J.add (J.sub (jY0, jA), jDrift2), jVSqrtT)
                              val jDsHi = J.divide (J.add (J.sub (jY0, jC), jDrift2), jVSqrtT)
                            in
                              scaledNormDiff (jMuY0, jDsLo, jDsHi)
                            end
                      in
                        (payTerm, survTerm)
                      end

                    fun pairAt (n : int) : J.t * J.t =
                      let
                        val j2nw = J.scale (2.0 * Real.fromInt n, jW)
                        val (p1, s1) = evalImage j2nw
                        val (p2, s2) = evalImage (J.sub (J.scale (2.0, jA), j2nw))
                      in
                        (J.sub (p1, p2), J.sub (s1, s2))
                      end

                    val (p0, s0) = pairAt 0
                    fun sumLoop (n : int, accP : J.t, accS : J.t) : J.t * J.t =
                      if n > 120 then (accP, accS)
                      else
                        let
                          val (pp, sp) = pairAt n
                          val (pm, sm) = pairAt (~n)
                          val dp = J.add (pp, pm)
                          val ds = J.add (sp, sm)
                          val nextP = J.add (accP, dp)
                          val nextS = J.add (accS, ds)
                          val pScale = Real.max (1.0, Real.abs (#v nextP))
                        in
                          if n >= 3
                             andalso Real.abs (#v dp) < 1.0e~15 * pScale
                             andalso Real.abs (#d1 dp) < 1.0e~14 * Real.max (1.0, Real.abs (#d1 nextP))
                             andalso Real.abs (#v ds) < 1.0e~15
                          then
                            (nextP, nextS)
                          else
                            sumLoop (n + 1, nextP, nextS)
                        end
                  in
                    sumLoop (1, p0, s0)
                  end
                else
                  (* Spectral sine eigenfunction expansion for narrow corridors w / (v * sqrt T) < 0.5 *)
                  let
                    val jUlo = J.sub (jXlo, jA)
                    val jUhi = J.sub (jXhi, jA)
                    val jBaseLog = J.sub (jLogDfR, J.scale (0.5, J.divide (J.mul (J.sqr jNu, jT), jV2)))
                    val jBaseLogNoR = J.neg (J.scale (0.5, J.divide (J.mul (J.sqr jNu, jT), jV2)))
                    val jTwoOverW = J.divide (J.const 2.0, jW)
                    val jNegA = J.neg jA

                    (* Compute exp(baseLog) * int_{u0}^{u1} exp(alpha * (a + u)) * sin(om * u) du *)
                    fun intExpSin (jLogBase : J.t, jAlpha : J.t, jOm : J.t, jU0 : J.t, jU1 : J.t) : J.t =
                      let
                        val jDen = J.add (J.sqr jAlpha, J.sqr jOm)
                        fun evalEnd (jU : J.t) : J.t =
                          let
                            val jEx = J.add (jLogBase, J.mul (jAlpha, J.add (jA, jU)))
                          in
                            if not (Real.isFinite (#v jEx)) orelse #v jEx < ~745.0 then J.const 0.0
                            else
                              let
                                val jOmU = J.mul (jOm, jU)
                                val jTrig = J.sub (J.mul (jAlpha, J.sin jOmU), J.mul (jOm, J.cos jOmU))
                              in
                                J.divide (J.mul (J.exp jEx, jTrig), jDen)
                              end
                          end
                      in
                        J.sub (evalEnd jU1, evalEnd jU0)
                      end

                    fun specLoop (m : int, accP : J.t, accS : J.t) : J.t * J.t =
                      if m > 64 then (accP, accS)
                      else
                        let
                          val jOm = J.divide (J.const (Real.fromInt m * Math.pi), jW)
                          val jModeDecay = J.scale (~0.5, J.mul (J.sqr (J.mul (jOm, jV)), jT))
                          val jSin0 = J.sin (J.mul (jOm, jNegA))
                          val jCoeff = J.mul (jTwoOverW, jSin0)
                          val jLogP = J.add (jBaseLog, jModeDecay)
                          val dp =
                            if not hasPayoff orelse #v jModeDecay < ~745.0 then J.const 0.0
                            else
                              let
                                val jIS = J.mul (jS, intExpSin (jLogP, jMu1, jOm, jUlo, jUhi))
                                val jIK = J.mul (jK, intExpSin (jLogP, jMu, jOm, jUlo, jUhi))
                                val diff =
                                  case kind of
                                    Instrument.Call => J.sub (jIS, jIK)
                                  | Instrument.Put => J.sub (jIK, jIS)
                              in
                                J.mul (jCoeff, diff)
                              end
                          val ds =
                            if Real.== (reb, 0.0) orelse #v jModeDecay < ~745.0 then J.const 0.0
                            else
                              J.mul (jCoeff, intExpSin (J.add (jBaseLogNoR, jModeDecay), jMu, jOm, J.const 0.0, jW))
                          val nextP = J.add (accP, dp)
                          val nextS = J.add (accS, ds)
                        in
                          if m >= 3 andalso #v jModeDecay < ~45.0
                             andalso Real.abs (#v dp) < 1.0e~15 * Real.max (1.0, Real.abs (#v nextP))
                             andalso Real.abs (#v ds) < 1.0e~15
                          then
                            (nextP, nextS)
                          else
                            specLoop (m + 1, nextP, nextS)
                        end
                  in
                    specLoop (1, J.const 0.0, J.const 0.0)
                  end

              val jRebTerm =
                if Real.== (reb, 0.0) then J.const 0.0
                else
                  let
                    val jDfR = J.exp jLogDfR
                  in
                    if isKo then
                      J.mul (jReb, J.mul (jDfR, J.sub (J.const 1.0, jSurvProb)))
                    else
                      J.mul (jReb, J.mul (jDfR, jSurvProb))
                  end
            in
              if isKo then
                J.add (jPayoff, jRebTerm)
              else
                (* Exact double-barrier in-out parity: DKI = Vanilla - DKO_payoff + expiry_rebate *)
                let
                  val jD1 = J.divide (J.add (J.sub (jLnS, J.const lnK), J.mul (J.add (jB, J.scale (0.5, jV2)), jT)), jVSqrtT)
                  val jD2 = J.sub (jD1, jVSqrtT)
                  val jVan =
                    case kind of
                      Instrument.Call =>
                        J.sub (J.scaledNormCdf (jLogSDfQ, jD1), J.scaledNormCdf (jLogKDfR, jD2))
                    | Instrument.Put =>
                        J.sub (J.scaledNormCdf (jLogKDfR, J.neg jD2), J.scaledNormCdf (jLogSDfQ, J.neg jD1))
                in
                  J.add (J.sub (jVan, jPayoff), jRebTerm)
                end
            end

          val jSV = evalDkoJet (J.var1 s, J.const r, J.var2 v, J.const t)
          val jRT = evalDkoJet (J.const s, J.var1 r, J.const v, J.var2 t)
        in
          {
            price = Real.max (0.0, #v jSV),
            delta = #d1 jSV,
            gamma = #d11 jSV,
            vega = #d2 jSV,
            theta = ~(#d2 jRT),
            rho = #d1 jRT,
            vanna = #d12 jSV,
            volga = #d22 jSV
          }
        end
    end

  (* ---- 13. Shared Lewis Fourier Integrator for Bates & Heston Term-Structure ---- *)

  fun integrateLewis8 (
      kind : Instrument.call_put,
      s : real,
      k : real,
      r : real,
      q : real,
      t : real,
      v0 : real,
      evalAll : real -> real * real * real * real * real * real * real * real
    ) : greeks =
    let
      val dfR = Math.exp (~r * t)
      val dfQ = Math.exp (~q * t)
      val xLog = Math.ln (s / k) + (r - q) * t
      val absX = Real.abs xLog

      fun gl32Panel (a : real, b : real) =
        let
          val mid = 0.5 * (a + b)
          val half = 0.5 * (b - a)
          val nPts = RealVector.length gl32Nodes
          fun go (i, a0, a1, a2, a3, a4, a5, a6, a7) =
            if i >= nPts then
              (half * a0, half * a1, half * a2, half * a3,
               half * a4, half * a5, half * a6, half * a7)
            else
              let
                val w = RealVector.sub (gl32Weights, i)
                val (f0, f1, f2, f3, f4, f5, f6, f7) =
                  evalAll (mid + half * RealVector.sub (gl32Nodes, i))
              in
                go (i + 1,
                    a0 + w * f0, a1 + w * f1, a2 + w * f2, a3 + w * f3,
                    a4 + w * f4, a5 + w * f5, a6 + w * f6, a7 + w * f7)
              end
        in
          go (0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        end

      fun maxAbs8 (x0, x1, x2, x3, x4, x5, x6, x7) : real =
        Real.max (Real.max (Real.max (Real.abs x0, Real.abs x1),
                            Real.max (Real.abs x2, Real.abs x3)),
                  Real.max (Real.max (Real.abs x4, Real.abs x5),
                            Real.max (Real.abs x6, Real.abs x7)))

      fun add8 ((a0, a1, a2, a3, a4, a5, a6, a7), (b0, b1, b2, b3, b4, b5, b6, b7)) =
        (a0 + b0, a1 + b1, a2 + b2, a3 + b3, a4 + b4, a5 + b5, a6 + b6, a7 + b7)

      fun integrateEdges ([], total) = (total, false)
        | integrateEdges ((a0, b0) :: rest, total) =
            let
              val span = b0 - a0
              val nSub =
                if absX <= 1.0e~12 then 1
                else
                  let val scaled = absX * span / 16.0
                  in
                    if not (Real.isFinite scaled) orelse scaled >= 32.0 then 32
                    else Int.max (1, Real.ceil scaled)
                  end
              val h = span / Real.fromInt nSub
              fun subLoop (sIdx, acc) =
                if sIdx >= nSub then acc
                else
                  let
                    val sa = a0 + Real.fromInt sIdx * h
                    val sb = if sIdx + 1 = nSub then b0 else sa + h
                  in
                    subLoop (sIdx + 1, add8 (acc, gl32Panel (sa, sb)))
                  end
              val seg = subLoop (0, (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0))
              val nextTotal = add8 (total, seg)
              val segMag = maxAbs8 seg
              val endMag = maxAbs8 (evalAll b0)
            in
              if a0 >= 20.0 andalso segMag < 1.0e~14 andalso endMag < 1.0e~14 then
                (nextTotal, true)
              else
                integrateEdges (rest, nextTotal)
            end

      val (rawInts, convergedEarly) =
        integrateEdges (hestonQuadEdges, (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0))

      val (i0, iDelta, iGamma, iRho, iV, iVV, iSV, iPsiT) =
        if convergedEarly orelse maxAbs8 (evalAll 5000.0) < 1.0e~14 then
          rawInts
        else
          let
            val tailOpts : Integrate.quad_opts = {
              absTol = 1.0e~12,
              relTol = 1.0e~10,
              maxSubdivisions = 80
            }
            fun quadComp sel =
              let
                val res = Integrate.quad tailOpts (fn u => sel (evalAll u), Integrate.Finite 5000.0, Integrate.PosInf)
              in
                #value res
              end
          in
            add8 (rawInts, (
              quadComp #1, quadComp #2, quadComp #3, quadComp #4,
              quadComp #5, quadComp #6, quadComp #7, quadComp #8
            ))
          end

      val prefactor = Math.sqrt (s * k) * Math.exp (~0.5 * (r + q) * t) / Math.pi
      val callRaw = s * dfQ - prefactor * i0
      val deltaC = dfQ - (prefactor / s) * iDelta
      val gamma = (prefactor / (s * s)) * iGamma
      val rhoC = prefactor * t * iRho
      val dVdv0 = ~(prefactor * iV)
      val d2Vdv02 = ~(prefactor * iVV)
      val d2VdSdv0 = ~((prefactor / s) * iSV)
      val sig0 = Math.sqrt v0
      val vega = 2.0 * sig0 * dVdv0
      val vanna = 2.0 * sig0 * d2VdSdv0
      val volga = 2.0 * dVdv0 + 4.0 * v0 * d2Vdv02
      val thetaC = q * s * deltaC - r * prefactor * iRho + prefactor * iPsiT
    in
      case kind of
        Instrument.Call => {
          price = Real.max (0.0, callRaw),
          delta = deltaC,
          gamma = gamma,
          vega = vega,
          theta = thetaC,
          rho = rhoC,
          vanna = vanna,
          volga = volga
        }
      | Instrument.Put =>
          let
            val deltaP = deltaC - dfQ
            val rhoP = rhoC - k * t * dfR
            val thetaP = thetaC - q * s * dfQ + r * k * dfR
          in
            {
              price = Real.max (0.0, callRaw - s * dfQ + k * dfR),
              delta = deltaP,
              gamma = gamma,
              vega = vega,
              theta = thetaP,
              rho = rhoP,
              vanna = vanna,
              volga = volga
            }
          end
    end

  (* ---- 14. Bates (1996) Jump-Stochastic-Volatility Model ---- *)

  fun bates {
      kind, spot, strike, rate, divYield, expiry,
      params = {v0, kappa, theta, xi, rho, lambda, jumpMean, jumpVol}
    } : greeks =
    let
      val whereName = "bates"
      val hp : heston_params = {v0 = v0, kappa = kappa, theta = theta, xi = xi, rho = rho}
      val () = validateHestonParams (whereName, hp)
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val t = checkNonNeg (whereName, "expiry", expiry)
      val lam = checkNonNeg (whereName, "lambda", lambda)
      val muJ = checkFinite (whereName, "jumpMean", jumpMean)
      val sigJ = checkNonNeg (whereName, "jumpVol", jumpVol)
    in
      if Real.== (t, 0.0) then
        bsmUnchecked (kind, s, k, r, q, 1.0, 0.0)
      else if Real.== (lam, 0.0) then
        heston {kind = kind, spot = s, strike = k, rate = r, divYield = q, expiry = t, params = hp}
      else if xi < 1.0e~12 then
        (* Deterministic variance + Merton jumps: exact chain rule onto mertonJump *)
        let
          val kT = kappa * t
          val decay =
            if kT < 1.0e~4 then
              1.0 - kT * (0.5 - kT * (1.0 / 6.0 - kT * (1.0 / 24.0 - kT / 120.0)))
            else
              ~(Special.expm1 (~kT)) / kT
          val vBar = theta + (v0 - theta) * decay
          val dVBarDt =
            if kT < 1.0e~4 then
              kappa * (v0 - theta) * (~0.5 + kT * (1.0 / 3.0 - kT * (0.125 - kT * (1.0 / 30.0 - kT / 144.0))))
            else
              (v0 - theta) * (Math.exp (~kT) - decay) / t
        in
          if vBar <= 1.0e~28 then
            mertonJump {
              kind = kind, spot = s, strike = k, rate = r, divYield = q, expiry = t,
              params = {vol = 1.0e~12, lambda = lam, jumpMean = muJ, jumpVol = sigJ}
            }
          else
            let
              val sigBar = Math.sqrt vBar
              val sig0 = Math.sqrt v0
              val g = mertonJump {
                kind = kind, spot = s, strike = k, rate = r, divYield = q, expiry = t,
                params = {vol = sigBar, lambda = lam, jumpMean = muJ, jumpVol = sigJ}
              }
              val dSigBarDSig0 = sig0 * decay / sigBar
              val d2SigBarDSig02 = decay * (vBar - v0 * decay) / (vBar * sigBar)
              val dSigBarDt = dVBarDt / (2.0 * sigBar)
            in
              {
                price = #price g,
                delta = #delta g,
                gamma = #gamma g,
                vega = #vega g * dSigBarDSig0,
                theta = #theta g - #vega g * dSigBarDt,
                rho = #rho g,
                vanna = #vanna g * dSigBarDSig0,
                volga = #volga g * dSigBarDSig0 * dSigBarDSig0 + #vega g * d2SigBarDSig02
              }
            end
        end
      else
        let
          val xLog = Math.ln (s / k) + (r - q) * t
          val xi2 = xi * xi
          val alphaRe = kappa - 0.5 * rho * xi
          val rhoXi = rho * xi
          val kappaTheta = kappa * theta
          val sigJ2 = sigJ * sigJ
          val lnM = muJ + 0.5 * sigJ2
          val jumpK = Special.expm1 lnM
          val jumpBaseRe = 0.5 * muJ + 0.125 * sigJ2

          fun evalAll (u : real) : real * real * real * real * real * real * real * real =
            let
              val u2p = u * u + 0.25
              val invU2p = 1.0 / u2p
              val alpha = Complex.rect (alphaRe, ~(rhoXi * u))
              val discr = Complex.add (Complex.mul (alpha, alpha), Complex.fromReal (xi2 * u2p))
              val d0 = Complex.sqrt discr
              val d = if #re d0 < 0.0 then Complex.neg d0 else d0
              val (qfac, gOverXi2, g) =
                if #re alpha >= 0.0 then
                  let
                    val apd = Complex.add (alpha, d)
                    val qf = Complex.divide (Complex.fromReal (~u2p), apd)
                    val gXi2 = Complex.divide (qf, apd)
                  in
                    (qf, gXi2, Complex.scale (xi2, gXi2))
                  end
                else
                  let
                    val amd = Complex.sub (alpha, d)
                    val apd = Complex.divide (Complex.fromReal (~(xi2 * u2p)), amd)
                    val qf = Complex.scale (1.0 / xi2, amd)
                    val gVal = Complex.divide (amd, apd)
                  in
                    (qf, Complex.scale (1.0 / xi2, gVal), gVal)
                  end
              val ed = Complex.exp (Complex.scale (~t, d))
              val oneMinusEd = Complex.sub (Complex.one, ed)
              val oneMinusGed = Complex.sub (Complex.one, Complex.mul (g, ed))
              val oneMinusG = Complex.sub (Complex.one, g)
              val dTerm = Complex.divide (Complex.mul (qfac, oneMinusEd), oneMinusGed)
              val h = Complex.divide (Complex.mul (gOverXi2, oneMinusEd), oneMinusG)
              val w = Complex.scale (xi2, h)
              val logTerm =
                if Complex.abs w < 1.0e~3 then
                  let
                    val p5 = Complex.sub (Complex.fromReal 0.2, Complex.scale (1.0 / 6.0, w))
                    val p4 = Complex.sub (Complex.fromReal 0.25, Complex.mul (w, p5))
                    val p3 = Complex.sub (Complex.fromReal (1.0 / 3.0), Complex.mul (w, p4))
                    val p2 = Complex.sub (Complex.fromReal 0.5, Complex.mul (w, p3))
                    val p1 = Complex.sub (Complex.one, Complex.mul (w, p2))
                  in
                    Complex.mul (h, p1)
                  end
                else
                  Complex.scale (1.0 / xi2, Complex.ln (Complex.divide (oneMinusGed, oneMinusG)))
              val cTerm =
                Complex.scale (kappaTheta, Complex.sub (Complex.scale (t, qfac), Complex.scale (2.0, logTerm)))

              (* Jump characteristic exponent psi_J(u - i/2) *)
              val jExpRe = jumpBaseRe - 0.5 * u * u * sigJ2
              val jExpIm = u * lnM
              val (jeRe, jeIm) =
                if jExpRe < ~700.0 then (0.0, 0.0)
                else
                  let val em = Math.exp jExpRe
                  in (em * Math.cos jExpIm, em * Math.sin jExpIm) end
              val psiJRe = lam * (jeRe - 1.0 - 0.5 * jumpK)
              val psiJIm = lam * (jeIm - u * jumpK)

              val expRe = #re cTerm + v0 * #re dTerm + t * psiJRe
              val expIm = #im cTerm + v0 * #im dTerm + t * psiJIm
            in
              if not (Real.isFinite expRe) orelse expRe < ~700.0 then
                (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
              else
                let
                  val mag = Math.exp expRe
                  val phase = expIm + u * xLog
                  val eRe = mag * Math.cos phase
                  val eIm = mag * Math.sin phase
                in
                  if not (Real.isFinite eRe) orelse not (Real.isFinite eIm) then
                    (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                  else
                    let
                      val dRe = #re dTerm
                      val dIm = #im dTerm
                      val deRe = dRe * eRe - dIm * eIm
                      val deIm = dRe * eIm + dIm * eRe
                      val d2eRe = dRe * deRe - dIm * deIm
                      val dDeriv =
                        let
                          val num = Complex.mul (Complex.mul (qfac, d), Complex.mul (oneMinusG, ed))
                          val den = Complex.mul (oneMinusGed, oneMinusGed)
                        in
                          Complex.divide (num, den)
                        end
                      val psiTRe = kappaTheta * dRe + v0 * #re dDeriv + psiJRe
                      val psiTIm = kappaTheta * dIm + v0 * #im dDeriv + psiJIm
                      val f0 = eRe * invU2p
                      val fDelta = (0.5 * eRe - u * eIm) * invU2p
                      val fGamma = eRe
                      val fRho = (0.5 * eRe + u * eIm) * invU2p
                      val fV = deRe * invU2p
                      val fVV = d2eRe * invU2p
                      val fSV = (0.5 * deRe - u * deIm) * invU2p
                      val fPsiT = (psiTRe * eRe - psiTIm * eIm) * invU2p
                      fun fin z = if Real.isFinite z then z else 0.0
                    in
                      (fin f0, fin fDelta, fin fGamma, fin fRho, fin fV, fin fVV, fin fSV, fin fPsiT)
                    end
                end
            end
        in
          integrateLewis8 (kind, s, k, r, q, t, v0, evalAll)
        end
    end

  (* ---- 15. Mikhailov-Nogel Piecewise-Constant Term-Structure Heston (`s30nc`) ---- *)

  fun hestonTermStructure {kind, spot, strike, rate, divYield, expiry, v0, segments} : greeks =
    let
      val whereName = "hestonTermStructure"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val t = checkNonNeg (whereName, "expiry", expiry)
      val v0Val = checkNonNeg (whereName, "v0", v0)
      val nSeg = Vector.length segments
      val () =
        if nSeg = 0 then fail (whereName, "segments must be non-empty")
        else ()

      (* Validate strictly increasing positive endTimes and valid per-segment Heston params. *)
      fun validateAll (i : int, prevEnd : real) : unit =
        if i >= nSeg then ()
        else
          let
            val seg = Vector.sub (segments, i)
            val et = checkPos (whereName, "segment.endTime", #endTime seg)
            val () =
              if i > 0 andalso et <= prevEnd then
                fail (whereName, "segment endTimes must be strictly increasing")
              else ()
            val () = validateHestonParams (whereName, {
              v0 = v0Val, kappa = #kappa seg, theta = #theta seg, xi = #xi seg, rho = #rho seg
            })
          in
            validateAll (i + 1, et)
          end
      val () = validateAll (0, 0.0)
    in
      if Real.== (t, 0.0) then
        bsmUnchecked (kind, s, k, r, q, 1.0, 0.0)
      else
        let
          (* Build active segments in chronological order covering [0, t];
             last segment extends flat if t > last endTime. *)
          fun sliceForward (i : int, tPrev : real, accRev) =
            let
              val seg = Vector.sub (segments, i)
              val isLast = (i + 1 = nSeg)
              val segEnd = if isLast orelse #endTime seg >= t then t else #endTime seg
              val dt = segEnd - tPrev
              val accRev' =
                if dt > 0.0 then
                  (dt, #kappa seg, #theta seg, #xi seg, #rho seg) :: accRev
                else accRev
            in
              if segEnd >= t orelse isLast then accRev'
              else sliceForward (i + 1, segEnd, accRev')
            end

          (* activeRev has the FINAL segment (touching maturity T) at the head. *)
          val activeRev = sliceForward (0, 0.0, [])
          val allZeroXi = List.all (fn (_, _, _, xi, _) => xi < 1.0e~12) activeRev
        in
          if allZeroXi then
            (* Exact piecewise deterministic variance: integrate v(s) forward over [0, T]. *)
            let
              val activeFwd = List.rev activeRev
              fun fwdLoop ([], curV, intV, sensV0, dIntDv0) = (curV, intV, dIntDv0)
                | fwdLoop ((dt, kap, th, _, _) :: rest, curV, intV, sensV0, dIntDv0) =
                    let
                      val eK = Math.exp (~kap * dt)
                      val p1 = FinanceUtil.phi1 (kap, dt)
                      val nextV = th + (curV - th) * eK
                      val segInt = th * dt + (curV - th) * p1
                      val nextDInt = dIntDv0 + sensV0 * p1
                      val nextSens = sensV0 * eK
                    in
                      fwdLoop (rest, nextV, intV + segInt, nextSens, nextDInt)
                    end
              val (vEnd, intV, dIntDv0) = fwdLoop (activeFwd, v0Val, 0.0, 1.0, 0.0)
              val vBar = intV / t
              val decayEff = dIntDv0 / t
              val dVBarDt = (vEnd - vBar) / t
            in
              if vBar <= 1.0e~28 then
                bsmUnchecked (kind, s, k, r, q, 1.0e~200, t)
              else
                let
                  val sigBar = Math.sqrt vBar
                  val sig0 = Math.sqrt v0Val
                  val g = bsmUnchecked (kind, s, k, r, q, sigBar, t)
                  val dSigBarDSig0 = sig0 * decayEff / sigBar
                  val d2SigBarDSig02 = decayEff * (vBar - v0Val * decayEff) / (vBar * sigBar)
                  val dSigBarDt = dVBarDt / (2.0 * sigBar)
                in
                  {
                    price = #price g,
                    delta = #delta g,
                    gamma = #gamma g,
                    vega = #vega g * dSigBarDSig0,
                    theta = #theta g - #vega g * dSigBarDt,
                    rho = #rho g,
                    vanna = #vanna g * dSigBarDSig0,
                    volga = #volga g * dSigBarDSig0 * dSigBarDSig0 + #vega g * d2SigBarDSig02
                  }
                end
            end
          else
            let
              val xLog = Math.ln (s / k) + (r - q) * t

              fun stepSegment (
                  u : real,
                  u2p : real,
                  isFinalSeg : bool,
                  (dt, kap, th, xi, rho),
                  cIn : Complex.t,
                  dIn : Complex.t,
                  dcIn : Complex.t,
                  ddIn : Complex.t
                ) : Complex.t * Complex.t * Complex.t * Complex.t =
                if xi < 1.0e~12 then
                  let
                    val eK = Math.exp (~kap * dt)
                    val p1 = FinanceUtil.phi1 (kap, dt)
                    val c1 = FinanceUtil.hw1fC (kap, dt)
                    val kapTh = kap * th
                    val dOut = Complex.sub (Complex.scale (eK, dIn), Complex.fromReal (0.5 * u2p * p1))
                    val intD = Complex.sub (Complex.scale (p1, dIn), Complex.fromReal (0.5 * u2p * c1))
                    val cOut = Complex.add (cIn, Complex.scale (kapTh, intD))
                    val (dcOut, ddOut) =
                      if isFinalSeg then
                        (Complex.scale (kapTh, dOut), Complex.fromReal (~0.5 * u2p * eK))
                      else
                        (Complex.add (dcIn, Complex.scale (kapTh * p1, ddIn)),
                         Complex.scale (eK, ddIn))
                  in
                    (cOut, dOut, dcOut, ddOut)
                  end
                else
                  let
                    val xi2 = xi * xi
                    val kapTh = kap * th
                    val alpha = Complex.rect (kap - 0.5 * rho * xi, ~(rho * xi * u))
                    val discr = Complex.add (Complex.mul (alpha, alpha), Complex.fromReal (xi2 * u2p))
                    val d0 = Complex.sqrt discr
                    val d = if #re d0 < 0.0 then Complex.neg d0 else d0
                    val rMinus =
                      if #re alpha >= 0.0 then
                        Complex.divide (Complex.fromReal (~u2p), Complex.add (alpha, d))
                      else
                        Complex.scale (1.0 / xi2, Complex.sub (alpha, d))
                    val apd = Complex.add (alpha, d)
                    val denomG = Complex.sub (apd, Complex.scale (xi2, dIn))
                    val gOverXi2 = Complex.divide (Complex.sub (rMinus, dIn), denomG)
                    val gTilde = Complex.scale (xi2, gOverXi2)
                    val oneMinusG = Complex.divide (Complex.scale (2.0, d), denomG)
                    val ed = Complex.exp (Complex.scale (~dt, d))
                    val oneMinusEd = Complex.sub (Complex.one, ed)
                    val oneMinusGed = Complex.sub (Complex.one, Complex.mul (gTilde, ed))
                    val dOut =
                      Complex.divide (
                        Complex.add (
                          Complex.mul (rMinus, oneMinusEd),
                          Complex.mul (Complex.mul (dIn, ed), oneMinusG)),
                        oneMinusGed)
                    val h = Complex.divide (Complex.mul (gOverXi2, oneMinusEd), oneMinusG)
                    val w = Complex.scale (xi2, h)
                    val logTerm =
                      if Complex.abs w < 1.0e~3 then
                        let
                          val p5 = Complex.sub (Complex.fromReal 0.2, Complex.scale (1.0 / 6.0, w))
                          val p4 = Complex.sub (Complex.fromReal 0.25, Complex.mul (w, p5))
                          val p3 = Complex.sub (Complex.fromReal (1.0 / 3.0), Complex.mul (w, p4))
                          val p2 = Complex.sub (Complex.fromReal 0.5, Complex.mul (w, p3))
                          val p1 = Complex.sub (Complex.one, Complex.mul (w, p2))
                        in
                          Complex.mul (h, p1)
                        end
                      else
                        Complex.scale (1.0 / xi2, Complex.ln (Complex.divide (oneMinusGed, oneMinusG)))
                    val cOut =
                      Complex.add (cIn, Complex.scale (kapTh, Complex.sub (Complex.scale (dt, rMinus), Complex.scale (2.0, logTerm))))
                    val (dcOut, ddOut) =
                      if isFinalSeg then
                        let
                          val num = Complex.mul (Complex.mul (rMinus, d), Complex.mul (oneMinusG, ed))
                          val den = Complex.mul (oneMinusGed, oneMinusGed)
                        in
                          (Complex.scale (kapTh, dOut), Complex.divide (num, den))
                        end
                      else
                        let
                          val den2 = Complex.mul (oneMinusGed, oneMinusGed)
                          val dDfac = Complex.divide (Complex.mul (Complex.mul (oneMinusG, oneMinusG), ed), den2)
                          val dCfac =
                            Complex.scale (kapTh,
                              Complex.divide (Complex.mul (oneMinusG, oneMinusEd), Complex.mul (d, oneMinusGed)))
                        in
                          (Complex.add (dcIn, Complex.mul (dCfac, ddIn)),
                           Complex.mul (dDfac, ddIn))
                        end
                  in
                    (cOut, dOut, dcOut, ddOut)
                  end

              fun evalAll (u : real) : real * real * real * real * real * real * real * real =
                let
                  val u2p = u * u + 0.25
                  val invU2p = 1.0 / u2p
                  fun runSegs ([], _, c, d, dc, dd) = (c, d, dc, dd)
                    | runSegs (seg :: rest, isFirst, c, d, dc, dd) =
                        let
                          val (c', d', dc', dd') = stepSegment (u, u2p, isFirst, seg, c, d, dc, dd)
                        in
                          runSegs (rest, false, c', d', dc', dd')
                        end
                  val (cTerm, dTerm, dcTerm, ddTerm) =
                    runSegs (activeRev, true, Complex.zero, Complex.zero, Complex.zero, Complex.zero)
                  val exponent = Complex.add (cTerm, Complex.scale (v0Val, dTerm))
                  val expRe = #re exponent
                in
                  if not (Real.isFinite expRe) orelse expRe < ~700.0 then
                    (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                  else
                    let
                      val mag = Math.exp expRe
                      val phase = #im exponent + u * xLog
                      val eRe = mag * Math.cos phase
                      val eIm = mag * Math.sin phase
                    in
                      if not (Real.isFinite eRe) orelse not (Real.isFinite eIm) then
                        (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                      else
                        let
                          val dRe = #re dTerm
                          val dIm = #im dTerm
                          val deRe = dRe * eRe - dIm * eIm
                          val deIm = dRe * eIm + dIm * eRe
                          val d2eRe = dRe * deRe - dIm * deIm
                          val psiTRe = #re dcTerm + v0Val * #re ddTerm
                          val psiTIm = #im dcTerm + v0Val * #im ddTerm
                          val f0 = eRe * invU2p
                          val fDelta = (0.5 * eRe - u * eIm) * invU2p
                          val fGamma = eRe
                          val fRho = (0.5 * eRe + u * eIm) * invU2p
                          val fV = deRe * invU2p
                          val fVV = d2eRe * invU2p
                          val fSV = (0.5 * deRe - u * deIm) * invU2p
                          val fPsiT = (psiTRe * eRe - psiTIm * eIm) * invU2p
                          fun fin z = if Real.isFinite z then z else 0.0
                        in
                          (fin f0, fin fDelta, fin fGamma, fin fRho, fin fV, fin fVV, fin fSV, fin fPsiT)
                        end
                    end
                end
            in
              integrateLewis8 (kind, s, k, r, q, t, v0Val, evalAll)
            end
        end
    end

  (* ---- 16. Shared Multi-Strike Heston Pricer & Heston Calibration ---- *)

  (* Evaluate Heston prices for a batch of (kind, strike) items sharing a single expiry T. *)
  fun hestonBatchAtExpiry (
      s : real,
      r : real,
      q : real,
      t : real,
      hp as {v0, kappa, theta, xi, rho} : heston_params,
      items : (Instrument.call_put * real) vector
    ) : RealVector.vector =
    let
      val n = Vector.length items
    in
      if n = 0 then RealVector.fromList []
      else if Real.== (t, 0.0) orelse (v0 <= 1.0e~28 andalso theta <= 1.0e~28) orelse xi < 1.0e~12 then
        RealVector.tabulate (n, fn i =>
          let val (knd, ki) = Vector.sub (items, i)
          in #price (heston {kind = knd, spot = s, strike = ki, rate = r, divYield = q, expiry = t, params = hp}) end)
      else
        let
          val dfR = Math.exp (~r * t)
          val dfQ = Math.exp (~q * t)
          val xLogs =
            RealVector.tabulate (n, fn i =>
              let val (_, ki) = Vector.sub (items, i)
              in Math.ln (s / ki) + (r - q) * t end)
          val maxAbsX =
            let
              fun mx (i, cur) =
                if i >= n then cur
                else mx (i + 1, Real.max (cur, Real.abs (RealVector.sub (xLogs, i))))
            in
              mx (0, 0.0)
            end
          val xi2 = xi * xi
          val alphaRe = kappa - 0.5 * rho * xi
          val rhoXi = rho * xi
          val kappaTheta = kappa * theta
          val nPts = RealVector.length gl32Nodes
          val accum = RealArray.array (n, 0.0)

          fun evalChar (u : real) : real * real * real =
            let
              val u2p = u * u + 0.25
              val invU2p = 1.0 / u2p
              val alpha = Complex.rect (alphaRe, ~(rhoXi * u))
              val discr = Complex.add (Complex.mul (alpha, alpha), Complex.fromReal (xi2 * u2p))
              val d0 = Complex.sqrt discr
              val d = if #re d0 < 0.0 then Complex.neg d0 else d0
              val (qfac, gOverXi2, g) =
                if #re alpha >= 0.0 then
                  let
                    val apd = Complex.add (alpha, d)
                    val qf = Complex.divide (Complex.fromReal (~u2p), apd)
                    val gXi2 = Complex.divide (qf, apd)
                  in
                    (qf, gXi2, Complex.scale (xi2, gXi2))
                  end
                else
                  let
                    val amd = Complex.sub (alpha, d)
                    val apd = Complex.divide (Complex.fromReal (~(xi2 * u2p)), amd)
                    val qf = Complex.scale (1.0 / xi2, amd)
                    val gVal = Complex.divide (amd, apd)
                  in
                    (qf, Complex.scale (1.0 / xi2, gVal), gVal)
                  end
              val ed = Complex.exp (Complex.scale (~t, d))
              val oneMinusEd = Complex.sub (Complex.one, ed)
              val oneMinusGed = Complex.sub (Complex.one, Complex.mul (g, ed))
              val oneMinusG = Complex.sub (Complex.one, g)
              val dTerm = Complex.divide (Complex.mul (qfac, oneMinusEd), oneMinusGed)
              val h = Complex.divide (Complex.mul (gOverXi2, oneMinusEd), oneMinusG)
              val w = Complex.scale (xi2, h)
              val logTerm =
                if Complex.abs w < 1.0e~3 then
                  let
                    val p5 = Complex.sub (Complex.fromReal 0.2, Complex.scale (1.0 / 6.0, w))
                    val p4 = Complex.sub (Complex.fromReal 0.25, Complex.mul (w, p5))
                    val p3 = Complex.sub (Complex.fromReal (1.0 / 3.0), Complex.mul (w, p4))
                    val p2 = Complex.sub (Complex.fromReal 0.5, Complex.mul (w, p3))
                    val p1 = Complex.sub (Complex.one, Complex.mul (w, p2))
                  in
                    Complex.mul (h, p1)
                  end
                else
                  Complex.scale (1.0 / xi2, Complex.ln (Complex.divide (oneMinusGed, oneMinusG)))
              val cTerm =
                Complex.scale (kappaTheta, Complex.sub (Complex.scale (t, qfac), Complex.scale (2.0, logTerm)))
              val exponent = Complex.add (cTerm, Complex.scale (v0, dTerm))
              val expRe = #re exponent
            in
              if not (Real.isFinite expRe) orelse expRe < ~700.0 then (0.0, 0.0, 0.0)
              else
                let val mag = Math.exp expRe
                in
                  if not (Real.isFinite mag) then (0.0, 0.0, 0.0)
                  else (mag * invU2p, #im exponent, mag)
                end
            end

          fun addPanel (a : real, b : real) : real =
            let
              val mid = 0.5 * (a + b)
              val half = 0.5 * (b - a)
              fun nodeLoop (pIdx, maxContrib) =
                if pIdx >= nPts then maxContrib
                else
                  let
                    val u = mid + half * RealVector.sub (gl32Nodes, pIdx)
                    val wgt = half * RealVector.sub (gl32Weights, pIdx)
                    val (magDiv, im0, _) = evalChar u
                  in
                    if Real.== (magDiv, 0.0) then
                      nodeLoop (pIdx + 1, maxContrib)
                    else
                      let
                        val coeff = wgt * magDiv
                        fun strikeLoop i =
                          if i >= n then ()
                          else
                            let
                              val term = coeff * Math.cos (im0 + u * RealVector.sub (xLogs, i))
                            in
                              if Real.isFinite term then
                                RealArray.update (accum, i, RealArray.sub (accum, i) + term)
                              else ();
                              strikeLoop (i + 1)
                            end
                      in
                        strikeLoop 0;
                        nodeLoop (pIdx + 1, Real.max (maxContrib, Real.abs coeff))
                      end
                  end
            in
              nodeLoop (0, 0.0)
            end

          fun integratePanels [] = ()
            | integratePanels ((a0, b0) :: rest) =
                let
                  val span = b0 - a0
                  val nSub =
                    if maxAbsX <= 1.0e~12 then 1
                    else
                      let val scaled = maxAbsX * span / 16.0
                      in
                        if not (Real.isFinite scaled) orelse scaled >= 32.0 then 32
                        else Int.max (1, Real.ceil scaled)
                      end
                  val h = span / Real.fromInt nSub
                  fun subLoop (sIdx, segMax) =
                    if sIdx >= nSub then segMax
                    else
                      let
                        val sa = a0 + Real.fromInt sIdx * h
                        val sb = if sIdx + 1 = nSub then b0 else sa + h
                      in
                        subLoop (sIdx + 1, Real.max (segMax, addPanel (sa, sb)))
                      end
                  val segMax = subLoop (0, 0.0)
                  val (endMag, _, _) = evalChar b0
                in
                  if a0 >= 20.0 andalso segMax < 1.0e~14 andalso endMag < 1.0e~14 then ()
                  else integratePanels rest
                end

          val () = integratePanels hestonQuadEdges
          val discMid = Math.exp (~0.5 * (r + q) * t) / Math.pi
        in
          RealVector.tabulate (n, fn i =>
            let
              val (knd, ki) = Vector.sub (items, i)
              val pref = Math.sqrt (s * ki) * discMid
              val callRaw = s * dfQ - pref * RealArray.sub (accum, i)
            in
              case knd of
                Instrument.Call => Real.max (0.0, callRaw)
              | Instrument.Put => Real.max (0.0, callRaw - s * dfQ + ki * dfR)
            end)
        end
    end

  (* ---- 17. Implied Volatility: Jaeckel Let's Be Rational Black-76 Inverter ---- *)

  (* Cancellation-free Mills ratio difference R(u1) - R(u2) for 0 <= u1 < u2,
     where R(u) = N(-u) / phi(u) = sqrt(pi/2) * erfcx(u / sqrt(2)). *)
  fun millsDiff (u1 : real, u2 : real) : real =
    let
      val twoT = u2 - u1
    in
      if u1 >= 4.0 andalso twoT < 0.25 * u1 then
        let
          val invU1 = 1.0 / u1
          val ratio = twoT * invU1
          val inv2U1Sq = 0.5 * invU1 * invU1
          val nPts = RealVector.length glag32Nodes
          fun go (i, acc) =
            if i >= nPts then acc * invU1
            else
              let
                val xi = RealVector.sub (glag32Nodes, i)
                val wi = RealVector.sub (glag32Weights, i)
                val term = wi * Math.exp (~(xi * xi * inv2U1Sq)) * ~(Special.expm1 (~(ratio * xi)))
              in
                go (i + 1, acc + term)
              end
        in
          go (0, 0.0)
        end
      else
        sqrtHalfPi * (Special.erfcx (u1 / sqrtTwo) - Special.erfcx (u2 / sqrtTwo))
    end

  (* Evaluate normalized OTM Black-76 price b(x, s) for x <= 0, s > 0 without cancellation:
     returns (ln b, b'/b, b). *)
  fun blackOtmEval (x : real, s : real) : real * real * real =
    let
      val h = x / s
      val t = 0.5 * s
      val d1 = h + t
      val d2 = h - t
      val logPhi = ~0.5 * (h * h + t * t) - halfLn2Pi
    in
      if d1 <= 0.0 then
        let
          val md = millsDiff (~d1, ~d2)
          val lnB = logPhi + Math.ln md
          val q = 1.0 / md
          val b = if lnB < ~745.0 then 0.0 else Math.exp lnB
        in
          (lnB, q, b)
        end
      else if s <= 1.0 then
        let
          val ex2 = Math.exp (0.5 * x)
          val emx2 = Math.exp (~0.5 * x)
          val diffN = 0.5 * (Special.erf (d1 / sqrtTwo) + Special.erf (~d2 / sqrtTwo))
          val b = Real.max (0.0, ex2 * diffN + emx2 * Special.expm1 x * normCdf d2)
          val lnB = if b > 0.0 then Math.ln b else ~1.0e300
          val q = if b > 0.0 then Math.exp (logPhi - lnB) else 0.0
        in
          (lnB, q, b)
        end
      else
        let
          val cRatio = sqrtHalfPi * (Special.erfcx (d1 / sqrtTwo) + Special.erfcx (~d2 / sqrtTwo))
          val lnC = logPhi + Math.ln cRatio
          val c = if lnC < ~745.0 then 0.0 else Math.exp lnC
          val ex2 = Math.exp (0.5 * x)
          val b = Real.max (0.0, ex2 - c)
          val lnB = if b > 0.0 then Math.ln b else ~1.0e300
          val q = if b > 0.0 then Math.exp (logPhi - lnB) else 0.0
        in
          (lnB, q, b)
        end
    end

  (* Evaluate complementary distance c(x, s) = exp(x/2) - b(x, s) > 0 for x <= 0, s > 0:
     returns (ln c, b'/c). *)
  fun blackOtmCompEval (x : real, s : real) : real * real =
    let
      val h = x / s
      val t = 0.5 * s
      val d1 = h + t
      val d2 = h - t
      val logPhi = ~0.5 * (h * h + t * t) - halfLn2Pi
    in
      if d1 >= 0.0 then
        let
          val cRatio = sqrtHalfPi * (Special.erfcx (d1 / sqrtTwo) + Special.erfcx (~d2 / sqrtTwo))
        in
          (logPhi + Math.ln cRatio, 1.0 / cRatio)
        end
      else
        let
          val (_, _, b) = blackOtmEval (x, s)
          val c = Math.exp (0.5 * x) - b
          val lnC = Math.ln c
        in
          (lnC, Math.exp (logPhi - lnC))
        end
    end

  fun impliedVolBlack {kind, forward, strike, discountFactor, expiry, targetPrice} : real =
    let
      val whereName = "impliedVolBlack"
      val f = checkPos (whereName, "forward", forward)
      val k = checkPos (whereName, "strike", strike)
      val df = checkPos (whereName, "discountFactor", discountFactor)
      val t = checkPos (whereName, "expiry", expiry)
      val tgt = checkFinite (whereName, "targetPrice", targetPrice)
      val undisc = tgt / df
      val intrinsic =
        case kind of
          Instrument.Call => Real.max (f - k, 0.0)
        | Instrument.Put => Real.max (k - f, 0.0)
      val upperBound =
        case kind of
          Instrument.Call => f
        | Instrument.Put => k
      val timeVal = undisc - intrinsic
      val () =
        if not (Real.isFinite timeVal) orelse timeVal <= 0.0 then
          fail (whereName, "targetPrice violates Black-76 no-arbitrage lower bound")
        else if undisc >= upperBound then
          fail (whereName, "targetPrice violates Black-76 no-arbitrage upper bound")
        else ()
      val sqrtT = Math.sqrt t
      val x = ~(Real.abs (Math.ln (f / k)))
      val beta = timeVal / Math.sqrt (f * k)
      val ex2 = Math.exp (0.5 * x)
      val () =
        if not (Real.isFinite beta) orelse beta <= 0.0 orelse beta >= ex2 then
          fail (whereName, "normalized targetPrice violates Black-76 no-arbitrage bounds")
        else ()

      fun h3Step (fVal : real, g1 : real, g2 : real, g3 : real) : real =
        let
          val nu = ~fVal / g1
          val gam = g2 / g1
          val delt = g3 / g1
          val denom = 1.0 + gam * nu + (1.0 / 6.0) * delt * nu * nu
        in
          if Real.isFinite denom andalso Real.abs denom > 1.0e~30 then
            nu * (1.0 + 0.5 * gam * nu) / denom
          else
            nu
        end
    in
      if Real.== (x, 0.0) then
        if beta < 0.999999 then
          (2.0 * sqrtTwo * Special.erfinv beta) / sqrtT
        else
          let
            val cTgt = 1.0 - beta
            val lnCt = Math.ln cTgt
            val sInit = 2.0 * Math.sqrt (Real.max (1.0, ~2.0 * lnCt - Math.ln (~(twoPi * lnCt))))
            fun refineAtm (s : real, iter : int) : real =
              if iter >= 24 then s
              else
                let
                  val (lnC, qc) = blackOtmCompEval (0.0, s)
                  val fVal = lnC - lnCt
                in
                  if Real.abs fVal <= 1.0e~14 then s
                  else
                    let
                      val r1 = ~0.25 * s
                      val r2 = r1 * r1 - 0.25
                      val g1 = ~qc
                      val g2 = ~qc * (r1 + qc)
                      val g3 = ~qc * (r2 + 3.0 * r1 * qc + 2.0 * qc * qc)
                      val ds = h3Step (fVal, g1, g2, g3)
                      val sNext = Real.max (1.0e~12, s + ds)
                    in
                      if Real.abs (sNext - s) <= 1.0e~15 * sNext then sNext
                      else refineAtm (sNext, iter + 1)
                    end
                end
          in
            refineAtm (sInit, 0) / sqrtT
          end
      else
        let
          val sc = Math.sqrt (~2.0 * x)
          val (lnBc, _, bc) = blackOtmEval (x, sc)
          val lnBeta = Math.ln beta
          val x2 = x * x
        in
          if Real.abs (lnBeta - lnBc) <= 1.0e~15 then
            sc / sqrtT
          else if lnBeta < lnBc then
            (* Lower branch (0 < s < sc): solve ln b(x, s) - ln beta = 0 via safeguarded Householder-3. *)
            let
              val w = Real.max (0.5, ~2.0 * (lnBeta + halfLn2Pi))
              val s0 = Real.min (0.95 * sc, Real.max (1.0e~12, Real.abs x / Math.sqrt w))
              fun refineLo (s : real, lo : real, hi : real, iter : int) : real =
                if iter >= 48 orelse (hi - lo) <= 1.0e~15 * Real.max (1.0e~300, s) then s
                else
                  let
                    val (lnB, q, _) = blackOtmEval (x, s)
                    val fVal = lnB - lnBeta
                    val (lo', hi') =
                      if fVal < 0.0 then (Real.max (lo, s), hi)
                      else (lo, Real.min (hi, s))
                  in
                    if Real.abs fVal <= 1.0e~14 then s
                    else
                      let
                        val s2 = s * s
                        val s3 = s2 * s
                        val s4 = s2 * s2
                        val r1 = x2 / s3 - 0.25 * s
                        val r2 = r1 * r1 - 3.0 * x2 / s4 - 0.25
                        val g1 = q
                        val g2 = q * (r1 - q)
                        val g3 = q * (r2 - 3.0 * r1 * q + 2.0 * q * q)
                        val ds = h3Step (fVal, g1, g2, g3)
                        val cand = s + ds
                        val nextS =
                          if Real.isFinite cand andalso cand > lo' andalso cand < hi' then cand
                          else if lo' > 0.0 then 0.5 * (lo' + hi')
                          else 0.5 * s
                      in
                        if Real.abs (nextS - s) <= 1.0e~15 * Real.max (1.0e~300, nextS) then nextS
                        else refineLo (nextS, lo', hi', iter + 1)
                      end
                  end
            in
              refineLo (s0, 0.0, sc, 0) / sqrtT
            end
          else if beta < 0.5 * ex2 then
            (* Middle concave branch (sc < s, beta < 0.5 * exp(x/2)): solve b(x, s) - beta = 0. *)
            let
              fun findHi (s : real, steps : int) : real =
                let val (_, _, bVal) = blackOtmEval (x, s) in
                  if bVal >= beta then s
                  else if steps <= 0 then fail (whereName, "failed to bracket upper implied volatility")
                  else findHi (2.0 * s, steps - 1)
                end
              val hi0 = findHi (Real.max (2.0 * sc, 0.5), 60)
              val s0 = Real.min (0.5 * (sc + hi0), sc + (beta - bc) / (invSqrt2Pi * Math.exp (~0.5 * (~x))))
              val sInit = if s0 > sc andalso s0 < hi0 then s0 else 0.5 * (sc + hi0)
              fun refineMid (s : real, lo : real, hi : real, iter : int) : real =
                if iter >= 48 orelse (hi - lo) <= 1.0e~15 * s then s
                else
                  let
                    val (_, _, bVal) = blackOtmEval (x, s)
                    val fVal = bVal - beta
                    val (lo', hi') =
                      if fVal < 0.0 then (Real.max (lo, s), hi)
                      else (lo, Real.min (hi, s))
                  in
                    if Real.abs fVal <= 1.0e~15 * beta then s
                    else
                      let
                        val h = x / s
                        val tHalf = 0.5 * s
                        val bPrime = invSqrt2Pi * Math.exp (~0.5 * (h * h + tHalf * tHalf))
                        val s2 = s * s
                        val s3 = s2 * s
                        val s4 = s2 * s2
                        val r1 = x2 / s3 - 0.25 * s
                        val r2 = r1 * r1 - 3.0 * x2 / s4 - 0.25
                        val ds = h3Step (fVal, bPrime, bPrime * r1, bPrime * r2)
                        val cand = s + ds
                        val nextS =
                          if Real.isFinite cand andalso cand > lo' andalso cand < hi' then cand
                          else 0.5 * (lo' + hi')
                      in
                        if Real.abs (nextS - s) <= 1.0e~15 * nextS then nextS
                        else refineMid (nextS, lo', hi', iter + 1)
                      end
                  end
            in
              refineMid (sInit, sc, hi0, 0) / sqrtT
            end
          else
            (* High-vol upper branch (beta >= 0.5 * exp(x/2)): solve ln(exp(x/2) - b) - ln(exp(x/2) - beta) = 0. *)
            let
              val cTgt = ex2 - beta
              val lnCt = Math.ln cTgt
              val uApprox = Real.max (1.0e~12, cTgt / (2.0 * ex2))
              val sGuess = Real.max (sc * 1.05, 2.0 * Math.sqrt (Real.max (0.25, ~2.0 * Math.ln uApprox)))
              fun bracketHi (loCur : real, hiCur : real, steps : int) : real * real =
                let val (lnC, _) = blackOtmCompEval (x, hiCur) in
                  if lnC <= lnCt then (loCur, hiCur)
                  else if steps <= 0 then fail (whereName, "failed to bracket high implied volatility")
                  else bracketHi (hiCur, 2.0 * hiCur, steps - 1)
                end
              val (lo0, hi0) = bracketHi (sc, sGuess, 60)
              val sInit =
                if sGuess > lo0 andalso sGuess < hi0 then sGuess
                else 0.5 * (lo0 + hi0)
              fun refineHi (s : real, lo : real, hi : real, iter : int) : real =
                if iter >= 48 orelse (hi - lo) <= 1.0e~15 * s then s
                else
                  let
                    val (lnC, qc) = blackOtmCompEval (x, s)
                    val fVal = lnC - lnCt
                    val (lo', hi') =
                      if fVal > 0.0 then (Real.max (lo, s), hi)
                      else (lo, Real.min (hi, s))
                  in
                    if Real.abs fVal <= 1.0e~14 then s
                    else
                      let
                        val s2 = s * s
                        val s3 = s2 * s
                        val s4 = s2 * s2
                        val r1 = x2 / s3 - 0.25 * s
                        val r2 = r1 * r1 - 3.0 * x2 / s4 - 0.25
                        val g1 = ~qc
                        val g2 = ~qc * (r1 + qc)
                        val g3 = ~qc * (r2 + 3.0 * r1 * qc + 2.0 * qc * qc)
                        val ds = h3Step (fVal, g1, g2, g3)
                        val cand = s + ds
                        val nextS =
                          if Real.isFinite cand andalso cand > lo' andalso cand < hi' then cand
                          else 0.5 * (lo' + hi')
                      in
                        if Real.abs (nextS - s) <= 1.0e~15 * nextS then nextS
                        else refineHi (nextS, lo', hi', iter + 1)
                      end
                  end
            in
              refineHi (sInit, lo0, hi0, 0) / sqrtT
            end
        end
    end

  (* ---- 18. Heston Calibration (`Optimize.lbfgsB` + Levenberg-Marquardt) ---- *)

  fun hestonCalibrate {spot, rate, divYield, quotes, initial, maxIter, tol} : heston_calibration_result =
    let
      val whereName = "hestonCalibrate"
      val s = checkPos (whereName, "spot", spot)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val tolVal = checkPos (whereName, "tol", tol)
      val () =
        if maxIter <= 0 then fail (whereName, "maxIter must be > 0")
        else ()
      val nQ = Vector.length quotes
      val () =
        if nQ = 0 then fail (whereName, "quotes must be non-empty")
        else if nQ > 4096 then
          FinanceError.fail (FinanceError.LimitExceeded,
            "OptionPricing.hestonCalibrate: quote count exceeds maximum (4096)")
        else ()

      fun validateQuotes (i : int, sumW : real) : real =
        if i >= nQ then sumW
        else
          let
            val qt = Vector.sub (quotes, i)
            val _ = checkPos (whereName, "quote.strike", #strike qt)
            val _ = checkPos (whereName, "quote.expiry", #expiry qt)
            val _ = checkNonNeg (whereName, "quote.marketPrice", #marketPrice qt)
            val w = checkNonNeg (whereName, "quote.weight", #weight qt)
          in
            validateQuotes (i + 1, sumW + w)
          end
      val sumW = validateQuotes (0, 0.0)
      val () =
        if sumW <= 0.0 then fail (whereName, "total quote weight must be strictly positive")
        else ()

      (* Group quotes by unique expiry so Heston characteristic function is computed once per expiry. *)
      fun insertBucket (idx : int, knd : Instrument.call_put, kVal : real, tVal : real, buckets) =
        case buckets of
          [] => [(tVal, [(idx, knd, kVal)])]
        | (tb, lst) :: rest =>
            if Real.abs (tb - tVal) <= 1.0e~12 then
              (tb, (idx, knd, kVal) :: lst) :: rest
            else
              (tb, lst) :: insertBucket (idx, knd, kVal, tVal, rest)

      fun buildBuckets (i : int, acc) =
        if i >= nQ then acc
        else
          let val qt = Vector.sub (quotes, i)
          in buildBuckets (i + 1, insertBucket (i, #kind qt, #strike qt, #expiry qt, acc)) end

      val grouped : (real * (int * Instrument.call_put * real) vector) list =
        List.map (fn (tb, lst) => (tb, Vector.fromList (List.rev lst))) (buildBuckets (0, []))

      (* Strict Heston domain box bounds for (v0, kappa, theta, xi, rho). *)
      val loVec = RealVector.fromList [1.0e~5, 1.0e~3, 1.0e~5, 1.0e~3, ~0.995]
      val hiVec = RealVector.fromList [4.0, 25.0, 4.0, 5.0, 0.995]
      val lowerOpts = Vector.tabulate (5, fn i => SOME (RealVector.sub (loVec, i)))
      val upperOpts = Vector.tabulate (5, fn i => SOME (RealVector.sub (hiVec, i)))

      fun clampToBox (v : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (5, fn i =>
          FinanceUtil.clamp (RealVector.sub (v, i), RealVector.sub (loVec, i), RealVector.sub (hiVec, i)))

      fun vecToParams (v : RealVector.vector) : heston_params = {
        v0 = RealVector.sub (v, 0),
        kappa = RealVector.sub (v, 1),
        theta = RealVector.sub (v, 2),
        xi = RealVector.sub (v, 3),
        rho = RealVector.sub (v, 4)
      }

      fun evalModelPrices (hp : heston_params) : RealVector.vector =
        let
          val out = RealArray.array (nQ, 0.0)
          fun evalGroup (tb, grp) =
            let
              val m = Vector.length grp
              val items = Vector.tabulate (m, fn j => let val (_, knd, kv) = Vector.sub (grp, j) in (knd, kv) end)
              val prices = hestonBatchAtExpiry (s, r, q, tb, hp, items)
              fun writeBack j =
                if j >= m then ()
                else
                  let val (qIdx, _, _) = Vector.sub (grp, j) in
                    RealArray.update (out, qIdx, RealVector.sub (prices, j));
                    writeBack (j + 1)
                  end
            in
              writeBack 0
            end
        in
          List.app evalGroup grouped;
          RealArray.vector out
        end

      fun evalResiduals (x : RealVector.vector) : RealVector.vector =
        let
          val hp = vecToParams (clampToBox x)
          val modelP = evalModelPrices hp
        in
          RealVector.tabulate (nQ, fn i =>
            let
              val qt = Vector.sub (quotes, i)
              val sw = Math.sqrt (#weight qt)
            in
              sw * (RealVector.sub (modelP, i) - #marketPrice qt)
            end)
        end

      fun evalObj (x : RealVector.vector) : real =
        let
          val res = evalResiduals x
          fun go (i, acc) =
            if i >= nQ then 0.5 * acc
            else
              let val ri = RealVector.sub (res, i)
              in go (i + 1, acc + ri * ri) end
        in
          go (0, 0.0)
        end

      fun evalGrad (x : RealVector.vector) : RealVector.vector =
        let
          val f0 = evalObj x
        in
          RealVector.tabulate (5, fn kIdx =>
            let
              val xk = RealVector.sub (x, kIdx)
              val loK = RealVector.sub (loVec, kIdx)
              val hiK = RealVector.sub (hiVec, kIdx)
              val h = 1.0e~5 * Real.max (0.1, Real.abs xk)
              val xp = Real.min (hiK, xk + h)
              val xm = Real.max (loK, xk - h)
              val span = xp - xm
            in
              if span <= 1.0e~15 then 0.0
              else
                let
                  fun perturb vVal =
                    RealVector.tabulate (5, fn j => if j = kIdx then vVal else RealVector.sub (x, j))
                  val fp = if Real.== (xp, xk) then f0 else evalObj (perturb xp)
                  val fm = if Real.== (xm, xk) then f0 else evalObj (perturb xm)
                in
                  (fp - fm) / span
                end
            end)
        end

      (* Choose initial guess: user-supplied or ATM implied-vol informed default. *)
      val x0 : RealVector.vector =
        case initial of
          SOME hp0 =>
            (validateHestonParams (whereName, hp0);
             clampToBox (RealVector.fromList [#v0 hp0, #kappa hp0, #theta hp0, #xi hp0, #rho hp0]))
        | NONE =>
            let
              fun sumIvs (i, acc, cnt) =
                if i >= nQ then
                  if cnt > 0 then acc / Real.fromInt cnt else 0.20
                else
                  let
                    val qt = Vector.sub (quotes, i)
                    val tq = #expiry qt
                    val fwd = s * Math.exp ((r - q) * tq)
                    val df = Math.exp (~r * tq)
                    val ivOpt =
                      SOME (impliedVolBlack {
                        kind = #kind qt, forward = fwd, strike = #strike qt,
                        discountFactor = df, expiry = tq, targetPrice = #marketPrice qt
                      }) handle FinanceError.Error _ => NONE
                  in
                    case ivOpt of
                      SOME iv => sumIvs (i + 1, acc + FinanceUtil.clamp (iv, 0.05, 1.5), cnt + 1)
                    | NONE => sumIvs (i + 1, acc, cnt)
                  end
              val avgVol = sumIvs (0, 0.0, 0)
              val vInit = FinanceUtil.clamp (avgVol * avgVol, 1.0e~3, 1.5)
            in
              clampToBox (RealVector.fromList [vInit, 1.5, vInit, 0.35, ~0.5])
            end

      (* Stage 1: Box-constrained L-BFGS-B. *)
      val lbfgsIter = Int.max (10, maxIter div 2)
      val res1 =
        Optimize.lbfgsB {
          objective = evalObj,
          grad = evalGrad,
          initial = x0,
          lower = lowerOpts,
          upper = upperOpts,
          historySize = 7,
          gradTol = tolVal,
          stepTol = 1.0e~12,
          maxIter = lbfgsIter
        }
        handle MathError.Error _ => {
          params = x0, objective = evalObj x0, iterations = 0, converged = false
        }

      (* Stage 2: Smooth logit-mapped Levenberg-Marquardt nonlinear least-squares polish. *)
      fun toUnconstrained (x : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (5, fn i =>
          let
            val lo = RealVector.sub (loVec, i)
            val hi = RealVector.sub (hiVec, i)
            val u = FinanceUtil.clamp ((RealVector.sub (x, i) - lo) / (hi - lo), 1.0e~6, 1.0 - 1.0e~6)
          in
            Special.logit u
          end)

      fun fromUnconstrained (z : RealVector.vector) : RealVector.vector =
        RealVector.tabulate (5, fn i =>
          let
            val lo = RealVector.sub (loVec, i)
            val hi = RealVector.sub (hiVec, i)
          in
            lo + (hi - lo) * Special.expit (RealVector.sub (z, i))
          end)

      val lmIter = Int.max (10, maxIter - #iterations res1)
      val res2Opt =
        if #objective res1 <= 0.5 * sumW * tolVal * tolVal then NONE
        else
          SOME (Optimize.levenbergMarquardt {
            residuals = fn z => evalResiduals (fromUnconstrained z),
            initial = toUnconstrained (#params res1),
            tol = tolVal,
            maxIter = lmIter
          })
          handle MathError.Error _ => NONE

      val (bestX, totalIters, convFlag) =
        case res2Opt of
          NONE => (#params res1, #iterations res1, #converged res1)
        | SOME r2 =>
            let
              val x2 = clampToBox (fromUnconstrained (#params r2))
              val obj2 = evalObj x2
            in
              if obj2 < #objective res1 then
                (x2, #iterations res1 + #iterations r2, #converged r2 orelse obj2 <= 0.5 * sumW * tolVal * tolVal)
              else
                (#params res1, #iterations res1 + #iterations r2, #converged res1)
            end

      val bestParams = vecToParams bestX
      val finalPrices = evalModelPrices bestParams
      fun computeStats (i : int, sse : real, maxErr : real) : real * real =
        if i >= nQ then (Math.sqrt (sse / sumW), maxErr)
        else
          let
            val qt = Vector.sub (quotes, i)
            val diff = Real.abs (RealVector.sub (finalPrices, i) - #marketPrice qt)
          in
            computeStats (i + 1, sse + #weight qt * diff * diff, Real.max (maxErr, diff))
          end
      val (rmse, maxAbsError) = computeStats (0, 0.0, 0.0)
    in
      {
        params = bestParams,
        rmse = rmse,
        maxAbsError = maxAbsError,
        iterations = totalIters,
        converged = convFlag orelse rmse <= tolVal
      }
    end

  (* ---- 19. Curran (1994) Conditioning Arithmetic Asian with Rogers-Shi Bounds ---- *)

  fun asianArithmeticCurran {kind, spot, strike, rate, divYield, vol, expiry} : curran_result =
    let
      val whereName = "asianArithmeticCurran"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        let
          val intr =
            case kind of
              Instrument.Call => Real.max (s - k, 0.0)
            | Instrument.Put => Real.max (k - s, 0.0)
        in
          {price = intr, lowerBound = intr, upperBound = intr}
        end
      else
        let
          val b = r - q
          val v2 = v * v
          val beta = b * t
          val alpha = (b + v2) * t
          val apb = alpha + beta
          val m1 = exprel beta
          val m2 =
            if Real.abs alpha >= 0.05 andalso Real.abs beta >= 0.05 andalso Real.abs apb >= 0.05 then
              2.0 * Math.exp apb / (alpha * apb)
              + (2.0 / beta) * (1.0 / apb - Math.exp beta / alpha)
            else if Real.max (Real.abs alpha, Real.abs beta) <= 25.0 then
              let
                val nPts = RealVector.length gl32Nodes
                fun go (i, acc) =
                  if i >= nPts then acc
                  else
                    let
                      val u = 0.5 * (1.0 + RealVector.sub (gl32Nodes, i))
                      val w = RealVector.sub (gl32Weights, i)
                      val omu = 1.0 - u
                    in
                      go (i + 1, acc + w * Math.exp (apb * u) * omu * exprel (beta * omu))
                    end
              in
                go (0, 0.0)
              end
            else if Real.abs beta < 0.05 then
              2.0 * (Special.expm1 alpha - alpha) / (alpha * alpha)
            else if Real.abs alpha < 0.05 then
              2.0 * (Math.exp beta - m1) / beta
            else
              2.0 * (m1 - 1.0) / beta

          val dfR = Math.exp (~r * t)
          val nPts = RealVector.length gl32Nodes
          val vSqrt3T = v * Math.sqrt (3.0 * t)
          val aVec =
            RealVector.tabulate (nPts, fn i =>
              let val tau = 0.5 * (1.0 + RealVector.sub (gl32Nodes, i))
              in vSqrt3T * (tau - 0.5 * tau * tau) end)
          val cVec =
            RealVector.tabulate (nPts, fn i =>
              let
                val tau = 0.5 * (1.0 + RealVector.sub (gl32Nodes, i))
                val w = 0.5 * RealVector.sub (gl32Weights, i)
              in
                s * w * Math.exp (b * t * tau)
              end)

          (* mu_A(z) = E[A | Z = z] and its derivative mu_A'(z) > 0. *)
          fun evalMuA (z : real) : real * real =
            let
              fun go (i, accV, accD) =
                if i >= nPts then (accV, accD)
                else
                  let
                    val ai = RealVector.sub (aVec, i)
                    val ci = RealVector.sub (cVec, i)
                    val ex = ai * z - 0.5 * ai * ai
                    val term =
                      if ex < ~745.0 then 0.0
                      else if ex > 700.0 then 1.0e300
                      else ci * Math.exp ex
                  in
                    go (i + 1, accV + term, accD + ai * term)
                  end
            in
              go (0, 0.0, 0.0)
            end

          val sigG = v * Math.sqrt (t / 3.0)
          val zG = (Math.ln (k / s) - 0.5 * (b - 0.5 * v2) * t) / sigG

          (* Solve mu_A(zStar) = K via safeguarded Newton-Raphson. *)
          fun findZStar () : real =
            let
              fun expandLo (z, steps) =
                if #1 (evalMuA z) <= k orelse steps <= 0 then z
                else expandLo (z - 2.0, steps - 1)
              fun expandHi (z, steps) =
                if #1 (evalMuA z) >= k orelse steps <= 0 then z
                else expandHi (z + 2.0, steps - 1)
              val (vInit, _) = evalMuA zG
              val (lo0, hi0) =
                if vInit >= k then (expandLo (zG - 1.0, 40), zG)
                else (zG, expandHi (zG + 1.0, 40))
              fun newton (z, lo, hi, iter) =
                if iter >= 50 orelse (hi - lo) <= 1.0e~14 * Real.max (1.0, Real.abs z) then z
                else
                  let
                    val (mv, md) = evalMuA z
                    val diff = mv - k
                    val (lo', hi') = if diff < 0.0 then (Real.max (lo, z), hi) else (lo, Real.min (hi, z))
                  in
                    if Real.abs diff <= 1.0e~13 * Real.max (1.0, k) then z
                    else
                      let
                        val cand =
                          if md > 1.0e~300 then z - diff / md
                          else 0.5 * (lo' + hi')
                        val zNext =
                          if Real.isFinite cand andalso cand > lo' andalso cand < hi' then cand
                          else 0.5 * (lo' + hi')
                      in
                        newton (zNext, lo', hi', iter + 1)
                      end
                  end
            in
              newton (0.5 * (lo0 + hi0), lo0, hi0, 0)
            end

          val zStar = findZStar ()

          val callLb =
            if zStar <= ~35.0 then
              Real.max (0.0, dfR * (s * m1 - k))
            else if zStar >= 35.0 then
              0.0
            else
              let
                fun sumN (i, acc) =
                  if i >= nPts then acc
                  else
                    let
                      val ai = RealVector.sub (aVec, i)
                      val ci = RealVector.sub (cVec, i)
                    in
                      sumN (i + 1, acc + ci * normCdf (ai - zStar))
                    end
                val raw = dfR * (sumN (0, 0.0) - k * normSf zStar)
              in
                Real.max (0.0, raw)
              end

          (* Exact cancellation-free Var(mu_A(Z)) = sum_{i,j} c_i c_j expm1(a_i a_j). *)
          val varMuA =
            let
              fun outer (i, acc) =
                if i >= nPts then acc
                else
                  let
                    val ai = RealVector.sub (aVec, i)
                    val ci = RealVector.sub (cVec, i)
                    fun inner (j, accJ) =
                      if j >= nPts then accJ
                      else
                        let
                          val aj = RealVector.sub (aVec, j)
                          val cj = RealVector.sub (cVec, j)
                        in
                          inner (j + 1, accJ + cj * Special.expm1 (ai * aj))
                        end
                  in
                    outer (i + 1, acc + ci * inner (0, 0.0))
                  end
            in
              outer (0, 0.0)
            end

          val varA = Real.max (0.0, s * s * (m2 - m1 * m1))
          val residVar = Real.max (0.0, varA - varMuA)
          val rsGap = 0.5 * dfR * Math.sqrt (normCdf zG * residVar)

          val (lb, ub) =
            case kind of
              Instrument.Call => (callLb, callLb + rsGap)
            | Instrument.Put =>
                let val putLb = Real.max (0.0, callLb - dfR * (s * m1 - k))
                in (putLb, putLb + rsGap) end
        in
          {price = lb, lowerBound = lb, upperBound = ub}
        end
    end

  (* ---- 20. Barone-Adesi-Whaley (1987) Quadratic American Approximation ---- *)

  fun americanBaw {kind, spot, strike, rate, divYield, vol, expiry} : greeks =
    let
      val whereName = "americanBaw"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        bsmUnchecked (kind, s, k, r, q, v, 0.0)
      else
        case kind of
          Instrument.Call =>
            if q <= 0.0 then
              bsmUnchecked (Instrument.Call, s, k, r, q, v, t)
            else
              let
                val b = r - q
                val v2 = v * v
                val mOverK = 2.0 / (v2 * t * exprel (~r * t))
                val nVal = 2.0 * b / v2
                val q2 = 0.5 * (~(nVal - 1.0) + Math.sqrt ((nVal - 1.0) * (nVal - 1.0) + 4.0 * mOverK))
              in
                if not (Real.isFinite q2) orelse q2 <= 1.0 then
                  bsmUnchecked (Instrument.Call, s, k, r, q, v, t)
                else
                  let
                    val sqrtT = Math.sqrt t
                    val vSqrtT = v * sqrtT
                    val dfQ = Math.exp (~q * t)
                    fun critFn (sx : real) : real * real =
                      let
                        val g = bsmUnchecked (Instrument.Call, sx, k, r, q, v, t)
                        val d1 = (Math.ln (sx / k) + (b + 0.5 * v2) * t) / vSqrtT
                        val nd1 = normCdf d1
                        val pd1 = normPdf d1
                        val fVal = #price g + (1.0 - dfQ * nd1) * sx / q2 - (sx - k)
                        val fDer = (1.0 - 1.0 / q2) * (dfQ * nd1 - 1.0) - dfQ * pd1 / (q2 * vSqrtT)
                      in
                        (fVal, fDer)
                      end
                    val q2Inf =
                      if r > 0.0 then
                        0.5 * (~(nVal - 1.0) + Math.sqrt ((nVal - 1.0) * (nVal - 1.0) + 8.0 * r / v2))
                      else q2
                    val sInf = if q2Inf > 1.0 then k / (1.0 - 1.0 / q2Inf) else 2.0 * k
                    val h2 = ~(b * t + 2.0 * vSqrtT) * k / Real.max (1.0e~6 * k, sInf - k)
                    val sSeed = Real.max (1.0001 * k, k + (sInf - k) * ~(Special.expm1 h2))
                    fun bracketHi (sx, steps) =
                      if #1 (critFn sx) <= 0.0 orelse steps <= 0 then sx
                      else bracketHi (2.0 * sx, steps - 1)
                    val hi0 = bracketHi (Real.max (sSeed, 1.5 * k), 60)
                    fun solveS (sx, lo, hi, iter) =
                      if iter >= 60 orelse (hi - lo) <= 1.0e~14 * sx then sx
                      else
                        let
                          val (fv, fd) = critFn sx
                          val (lo', hi') = if fv > 0.0 then (Real.max (lo, sx), hi) else (lo, Real.min (hi, sx))
                        in
                          if Real.abs fv <= 1.0e~13 * k then sx
                          else
                            let
                              val cand = if Real.abs fd > 1.0e~300 then sx - fv / fd else 0.5 * (lo' + hi')
                              val nextS =
                                if Real.isFinite cand andalso cand > lo' andalso cand < hi' then cand
                                else 0.5 * (lo' + hi')
                            in
                              solveS (nextS, lo', hi', iter + 1)
                            end
                        end
                    val sStar = solveS (if sSeed > k andalso sSeed < hi0 then sSeed else 0.5 * (k + hi0), k, hi0, 0)
                  in
                    if s >= sStar then
                      {price = s - k, delta = 1.0, gamma = 0.0, vega = 0.0,
                       theta = 0.0, rho = 0.0, vanna = 0.0, volga = 0.0}
                    else
                      let
                        val jK = J.const k
                        val jQ = J.const q
                        fun q2Jet (jR : J.t, jV : J.t, jT : J.t) : J.t =
                          let
                            val jV2 = J.sqr jV
                            val jB = J.sub (jR, jQ)
                            val jN = J.scale (2.0, J.divide (jB, jV2))
                            val jRT = J.mul (jR, jT)
                            val jMOverK =
                              if Real.abs (#v jRT) < 1.0e~3 then
                                (* 2 / (v^2 * t * exprel(-r*t)) via Taylor for exprel *)
                                let
                                  val jX = J.neg jRT
                                  val p4 = J.addConst (J.scale (1.0 / 120.0, jX), 1.0 / 24.0)
                                  val p3 = J.addConst (J.mul (jX, p4), 1.0 / 6.0)
                                  val p2 = J.addConst (J.mul (jX, p3), 0.5)
                                  val jExprel = J.addConst (J.mul (jX, p2), 1.0)
                                in
                                  J.divide (J.const 2.0, J.mul (jV2, J.mul (jT, jExprel)))
                                end
                              else
                                J.divide (J.scale (2.0, jR), J.mul (jV2, J.sub (J.const 1.0, J.exp (J.neg jRT))))
                            val jNm1 = J.addConst (jN, ~1.0)
                            val jDisc = J.add (J.sqr jNm1, J.scale (4.0, jMOverK))
                          in
                            J.scale (0.5, J.sub (J.sqrt jDisc, jNm1))
                          end

                        fun bsmCallJet (jSx : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t * J.t =
                          let
                            val jVSqrtT = J.mul (jV, J.sqrt jT)
                            val jB = J.sub (jR, jQ)
                            val jD1 = J.divide (J.add (J.ln (J.divide (jSx, jK)),
                                                       J.mul (J.add (jB, J.scale (0.5, J.sqr jV)), jT)), jVSqrtT)
                            val jD2 = J.sub (jD1, jVSqrtT)
                            val jDfQ = J.exp (J.neg (J.mul (jQ, jT)))
                            val jDfR = J.exp (J.neg (J.mul (jR, jT)))
                            val px = J.sub (J.mul (J.mul (jSx, jDfQ), J.normCdfJ jD1),
                                            J.mul (J.mul (jK, jDfR), J.normCdfJ jD2))
                          in
                            (px, jD1)
                          end

                        fun critJet (jSx : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t =
                          let
                            val jQ2 = q2Jet (jR, jV, jT)
                            val (jC, jD1) = bsmCallJet (jSx, jR, jV, jT)
                            val jDfQ = J.exp (J.neg (J.mul (jQ, jT)))
                            val jA2 = J.mul (J.divide (jSx, jQ2), J.sub (J.const 1.0, J.mul (jDfQ, J.normCdfJ jD1)))
                          in
                            J.sub (J.add (jC, jA2), J.sub (jSx, jK))
                          end

                        fun priceJet (jS : J.t, jSStar : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t =
                          let
                            val jQ2 = q2Jet (jR, jV, jT)
                            val (jC, _) = bsmCallJet (jS, jR, jV, jT)
                            val (_, jD1S) = bsmCallJet (jSStar, jR, jV, jT)
                            val jDfQ = J.exp (J.neg (J.mul (jQ, jT)))
                            val jA2 = J.mul (J.divide (jSStar, jQ2), J.sub (J.const 1.0, J.mul (jDfQ, J.normCdfJ jD1S)))
                            val jPow = J.exp (J.mul (jQ2, J.ln (J.divide (jS, jSStar))))
                          in
                            J.add (jC, J.mul (jA2, jPow))
                          end

                        (* Implicit differentiation of critJet(sStar, r, v, t) = 0 *)
                        val fSV = critJet (J.var1 sStar, J.const r, J.var2 v, J.const t)
                        val sStarV = ~(#d2 fSV) / #d1 fSV
                        val sStarVV = ~(#d22 fSV + 2.0 * #d12 fSV * sStarV + #d11 fSV * sStarV * sStarV) / #d1 fSV
                        val jSStarSV : J.t = {v = sStar, d1 = 0.0, d2 = sStarV, d11 = 0.0, d12 = 0.0, d22 = sStarVV}
                        val fR = critJet (J.var1 sStar, J.var2 r, J.const v, J.const t)
                        val fT = critJet (J.var1 sStar, J.const r, J.const v, J.var2 t)
                        val jSStarRT : J.t = {
                          v = sStar, d1 = ~(#d2 fR) / #d1 fR, d2 = ~(#d2 fT) / #d1 fT,
                          d11 = 0.0, d12 = 0.0, d22 = 0.0
                        }
                        val jSV = priceJet (J.var1 s, jSStarSV, J.const r, J.var2 v, J.const t)
                        val jRT = priceJet (J.const s, jSStarRT, J.var1 r, J.const v, J.var2 t)
                        val euro = bsmUnchecked (Instrument.Call, s, k, r, q, v, t)
                      in
                        {
                          price = Real.max (#price euro, #v jSV),
                          delta = #d1 jSV,
                          gamma = #d11 jSV,
                          vega = #d2 jSV,
                          theta = ~(#d2 jRT),
                          rho = #d1 jRT,
                          vanna = #d12 jSV,
                          volga = #d22 jSV
                        }
                      end
                  end
              end
        | Instrument.Put =>
            if r <= 0.0 then
              bsmUnchecked (Instrument.Put, s, k, r, q, v, t)
            else
              let
                val b = r - q
                val v2 = v * v
                val mOverK = 2.0 / (v2 * t * exprel (~r * t))
                val nVal = 2.0 * b / v2
                val q1 = 0.5 * (~(nVal - 1.0) - Math.sqrt ((nVal - 1.0) * (nVal - 1.0) + 4.0 * mOverK))
                val sqrtT = Math.sqrt t
                val vSqrtT = v * sqrtT
                val dfQ = Math.exp (~q * t)
                fun critFn (sx : real) : real * real =
                  let
                    val g = bsmUnchecked (Instrument.Put, sx, k, r, q, v, t)
                    val d1 = (Math.ln (sx / k) + (b + 0.5 * v2) * t) / vSqrtT
                    val nNegD1 = normSf d1
                    val pd1 = normPdf d1
                    val fVal = #price g - (1.0 - dfQ * nNegD1) * sx / q1 - (k - sx)
                    val fDer = (1.0 - 1.0 / q1) * (1.0 - dfQ * nNegD1) - dfQ * pd1 / (q1 * vSqrtT)
                  in
                    (fVal, fDer)
                  end
                val q1Inf = 0.5 * (~(nVal - 1.0) - Math.sqrt ((nVal - 1.0) * (nVal - 1.0) + 8.0 * r / v2))
                val sInf = k / (1.0 - 1.0 / q1Inf)
                val h1 = (b * t - 2.0 * vSqrtT) * k / Real.max (1.0e~6 * k, k - sInf)
                val sSeed = FinanceUtil.clamp (sInf + (k - sInf) * Math.exp h1, 1.0e~8 * k, 0.9999 * k)
                fun solveS (sx, lo, hi, iter) =
                  if iter >= 60 orelse (hi - lo) <= 1.0e~14 * Real.max (1.0e~12 * k, sx) then sx
                  else
                    let
                      val (fv, fd) = critFn sx
                      val (lo', hi') = if fv < 0.0 then (Real.max (lo, sx), hi) else (lo, Real.min (hi, sx))
                    in
                      if Real.abs fv <= 1.0e~13 * k then sx
                      else
                        let
                          val cand = if Real.abs fd > 1.0e~300 then sx - fv / fd else 0.5 * (lo' + hi')
                          val nextS =
                            if Real.isFinite cand andalso cand > lo' andalso cand < hi' then cand
                            else 0.5 * (lo' + hi')
                        in
                          solveS (nextS, lo', hi', iter + 1)
                        end
                    end
                val sStar = solveS (sSeed, 1.0e~12 * k, k, 0)
              in
                if s <= sStar then
                  {price = k - s, delta = ~1.0, gamma = 0.0, vega = 0.0,
                   theta = 0.0, rho = 0.0, vanna = 0.0, volga = 0.0}
                else
                  let
                    val jK = J.const k
                    val jQ = J.const q
                    fun q1Jet (jR : J.t, jV : J.t, jT : J.t) : J.t =
                      let
                        val jV2 = J.sqr jV
                        val jB = J.sub (jR, jQ)
                        val jN = J.scale (2.0, J.divide (jB, jV2))
                        val jRT = J.mul (jR, jT)
                        val jMOverK =
                          if Real.abs (#v jRT) < 1.0e~3 then
                            let
                              val jX = J.neg jRT
                              val p4 = J.addConst (J.scale (1.0 / 120.0, jX), 1.0 / 24.0)
                              val p3 = J.addConst (J.mul (jX, p4), 1.0 / 6.0)
                              val p2 = J.addConst (J.mul (jX, p3), 0.5)
                              val jExprel = J.addConst (J.mul (jX, p2), 1.0)
                            in
                              J.divide (J.const 2.0, J.mul (jV2, J.mul (jT, jExprel)))
                            end
                          else
                            J.divide (J.scale (2.0, jR), J.mul (jV2, J.sub (J.const 1.0, J.exp (J.neg jRT))))
                        val jNm1 = J.addConst (jN, ~1.0)
                        val jDisc = J.add (J.sqr jNm1, J.scale (4.0, jMOverK))
                      in
                        J.scale (~0.5, J.add (jNm1, J.sqrt jDisc))
                      end

                    fun bsmPutJet (jSx : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t * J.t =
                      let
                        val jVSqrtT = J.mul (jV, J.sqrt jT)
                        val jB = J.sub (jR, jQ)
                        val jD1 = J.divide (J.add (J.ln (J.divide (jSx, jK)),
                                                   J.mul (J.add (jB, J.scale (0.5, J.sqr jV)), jT)), jVSqrtT)
                        val jD2 = J.sub (jD1, jVSqrtT)
                        val jDfQ = J.exp (J.neg (J.mul (jQ, jT)))
                        val jDfR = J.exp (J.neg (J.mul (jR, jT)))
                        val px = J.sub (J.mul (J.mul (jK, jDfR), J.normCdfJ (J.neg jD2)),
                                        J.mul (J.mul (jSx, jDfQ), J.normCdfJ (J.neg jD1)))
                      in
                        (px, jD1)
                      end

                    fun critJet (jSx : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t =
                      let
                        val jQ1 = q1Jet (jR, jV, jT)
                        val (jP, jD1) = bsmPutJet (jSx, jR, jV, jT)
                        val jDfQ = J.exp (J.neg (J.mul (jQ, jT)))
                        val jA1 = J.neg (J.mul (J.divide (jSx, jQ1),
                                                J.sub (J.const 1.0, J.mul (jDfQ, J.normCdfJ (J.neg jD1)))))
                      in
                        J.sub (J.add (jP, jA1), J.sub (jK, jSx))
                      end

                    fun priceJet (jS : J.t, jSStar : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t =
                      let
                        val jQ1 = q1Jet (jR, jV, jT)
                        val (jP, _) = bsmPutJet (jS, jR, jV, jT)
                        val (_, jD1S) = bsmPutJet (jSStar, jR, jV, jT)
                        val jDfQ = J.exp (J.neg (J.mul (jQ, jT)))
                        val jA1 = J.neg (J.mul (J.divide (jSStar, jQ1),
                                                J.sub (J.const 1.0, J.mul (jDfQ, J.normCdfJ (J.neg jD1S)))))
                        val jPow = J.exp (J.mul (jQ1, J.ln (J.divide (jS, jSStar))))
                      in
                        J.add (jP, J.mul (jA1, jPow))
                      end

                    val fSV = critJet (J.var1 sStar, J.const r, J.var2 v, J.const t)
                    val sStarV = ~(#d2 fSV) / #d1 fSV
                    val sStarVV = ~(#d22 fSV + 2.0 * #d12 fSV * sStarV + #d11 fSV * sStarV * sStarV) / #d1 fSV
                    val jSStarSV : J.t = {v = sStar, d1 = 0.0, d2 = sStarV, d11 = 0.0, d12 = 0.0, d22 = sStarVV}
                    val fR = critJet (J.var1 sStar, J.var2 r, J.const v, J.const t)
                    val fT = critJet (J.var1 sStar, J.const r, J.const v, J.var2 t)
                    val jSStarRT : J.t = {
                      v = sStar, d1 = ~(#d2 fR) / #d1 fR, d2 = ~(#d2 fT) / #d1 fT,
                      d11 = 0.0, d12 = 0.0, d22 = 0.0
                    }
                    val jSV = priceJet (J.var1 s, jSStarSV, J.const r, J.var2 v, J.const t)
                    val jRT = priceJet (J.const s, jSStarRT, J.var1 r, J.const v, J.var2 t)
                    val euro = bsmUnchecked (Instrument.Put, s, k, r, q, v, t)
                  in
                    {
                      price = Real.max (#price euro, #v jSV),
                      delta = #d1 jSV,
                      gamma = #d11 jSV,
                      vega = #d2 jSV,
                      theta = ~(#d2 jRT),
                      rho = #d1 jRT,
                      vanna = #d12 jSV,
                      volga = #d22 jSV
                    }
                  end
              end
    end

  (* ---- 21. Binomial Trees: Cox-Ross-Rubinstein & Leisen-Reimer ---- *)

  fun peizerPratt2 (z : real, n : int) : real =
    let
      val nr = Real.fromInt n
      val c = z / (nr + 1.0 / 3.0 + 0.1 / (nr + 1.0))
      val ex = Math.exp (~(c * c * (nr + 1.0 / 6.0)))
      val sgn = if z < 0.0 then ~1.0 else if z > 0.0 then 1.0 else 0.0
    in
      0.5 + sgn * Math.sqrt (Real.max (0.0, 0.25 - 0.25 * ex))
    end

  fun americanTree {kind, method, steps, richardson, spot, strike, rate, divYield, vol, expiry} : tree_result =
    let
      val whereName = "americanTree"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
      val () =
        if steps < 2 then fail (whereName, "steps must be >= 2")
        else if steps > 10000 then
          FinanceError.fail (FinanceError.LimitExceeded,
            "OptionPricing.americanTree: steps (" ^ Int.toString steps ^ ") exceeds maximum (10000)")
        else ()
    in
      if Real.== (t, 0.0) then
        let val g0 = bsmUnchecked (kind, s, k, r, q, v, 0.0)
        in {price = #price g0, delta = #delta g0, gamma = 0.0, theta = 0.0} end
      else
        let
          fun payoff (st : real) : real =
            case kind of
              Instrument.Call => Real.max (st - k, 0.0)
            | Instrument.Put => Real.max (k - st, 0.0)

          fun runSingleTree (nIn : int) : tree_result =
            let
              val n =
                case method of
                  CoxRossRubinstein => nIn
                | LeisenReimer => if nIn mod 2 = 0 then nIn + 1 else nIn
              val dt = t / Real.fromInt n
              val disc = Math.exp (~r * dt)
              val growth = Math.exp ((r - q) * dt)
              val (u, d, p) =
                case method of
                  CoxRossRubinstein =>
                    let
                      val uu = Math.exp (v * Math.sqrt dt)
                      val dd = 1.0 / uu
                      val pp = (growth - dd) / (uu - dd)
                    in
                      (uu, dd, pp)
                    end
                | LeisenReimer =>
                    let
                      val vSqrtT = v * Math.sqrt t
                      val d1 = (Math.ln (s / k) + (r - q + 0.5 * v * v) * t) / vSqrtT
                      val d2 = d1 - vSqrtT
                      val pp = peizerPratt2 (d2, n)
                      val pPrime = peizerPratt2 (d1, n)
                    in
                      if pp > 1.0e~12 andalso pp < 1.0 - 1.0e~12
                         andalso pPrime > 1.0e~12 andalso pPrime < 1.0 - 1.0e~12
                      then
                        let
                          val uu = growth * pPrime / pp
                          val dd = (growth - pp * uu) / (1.0 - pp)
                        in
                          if uu > dd andalso dd > 0.0 then (uu, dd, pp)
                          else
                            let
                              val uC = Math.exp (v * Math.sqrt dt)
                              val dC = 1.0 / uC
                            in
                              (uC, dC, (growth - dC) / (uC - dC))
                            end
                        end
                      else
                        let
                          val uC = Math.exp (v * Math.sqrt dt)
                          val dC = 1.0 / uC
                        in
                          (uC, dC, (growth - dC) / (uC - dC))
                        end
                    end
              val () =
                if not (Real.isFinite p) orelse p <= 0.0 orelse p >= 1.0 then
                  fail (whereName, "risk-neutral probability out of (0, 1); increase steps")
                else ()
              val dp = disc * p
              val dq = disc * (1.0 - p)
              val lnU = Math.ln u
              val lnD = Math.ln d
              fun spotAt (step : int, upCount : int) : real =
                s * Math.exp (Real.fromInt upCount * lnU + Real.fromInt (step - upCount) * lnD)

              val vals = RealArray.tabulate (n + 1, fn j => payoff (spotAt (n, j)))

              fun stepDown (i : int, v20 : real, v21 : real, v22 : real, v10 : real, v11 : real) : tree_result =
                if i < 0 then
                  let
                    val v00 = RealArray.sub (vals, 0)
                    val s11 = s * u
                    val s10 = s * d
                    val s22 = s * u * u
                    val s21 = s * u * d
                    val s20 = s * d * d
                    val delta = (v11 - v10) / (s11 - s10)
                    val gamma =
                      ((v22 - v21) / (s22 - s21) - (v21 - v20) / (s21 - s20)) / (0.5 * (s22 - s20))
                    val ds21 = s21 - s
                    val theta = (v21 - v00 - delta * ds21 - 0.5 * gamma * ds21 * ds21) / (2.0 * dt)
                  in
                    {price = v00, delta = delta, gamma = gamma, theta = theta}
                  end
                else
                  let
                    fun inner j =
                      if j > i then ()
                      else
                        let
                          val cont = dq * RealArray.sub (vals, j) + dp * RealArray.sub (vals, j + 1)
                          val exer = payoff (spotAt (i, j))
                        in
                          RealArray.update (vals, j, Real.max (cont, exer));
                          inner (j + 1)
                        end
                    val () = inner 0
                  in
                    if i = 2 then
                      stepDown (1, RealArray.sub (vals, 0), RealArray.sub (vals, 1), RealArray.sub (vals, 2), v10, v11)
                    else if i = 1 then
                      stepDown (0, v20, v21, v22, RealArray.sub (vals, 0), RealArray.sub (vals, 1))
                    else
                      stepDown (i - 1, v20, v21, v22, v10, v11)
                  end
            in
              stepDown (n - 1, 0.0, 0.0, 0.0, 0.0, 0.0)
            end
        in
          if not richardson then
            runSingleTree steps
          else
            case method of
              CoxRossRubinstein =>
                let
                  val n1 = if steps mod 2 = 0 then steps else steps + 1
                  val n2 = 2 * n1
                  val () =
                    if n2 > 20000 then
                      FinanceError.fail (FinanceError.LimitExceeded,
                        "OptionPricing.americanTree: Richardson doubled steps exceeds maximum")
                    else ()
                  val r1 = runSingleTree n1
                  val r2 = runSingleTree n2
                in
                  {
                    price = Real.max (payoff s, 2.0 * #price r2 - #price r1),
                    delta = 2.0 * #delta r2 - #delta r1,
                    gamma = 2.0 * #gamma r2 - #gamma r1,
                    theta = 2.0 * #theta r2 - #theta r1
                  }
                end
            | LeisenReimer =>
                let
                  val n1 = if steps mod 2 = 0 then steps + 1 else steps
                  val n2 = 2 * n1 + 1
                  val () =
                    if n2 > 20001 then
                      FinanceError.fail (FinanceError.LimitExceeded,
                        "OptionPricing.americanTree: Richardson doubled steps exceeds maximum")
                    else ()
                  val r1 = runSingleTree n1
                  val r2 = runSingleTree n2
                  val c1 = Real.fromInt n1 * Real.fromInt n1
                  val c2 = Real.fromInt n2 * Real.fromInt n2
                  val invD = 1.0 / (c2 - c1)
                  fun extrap (a, b) = (c2 * b - c1 * a) * invD
                in
                  {
                    price = Real.max (payoff s, extrap (#price r1, #price r2)),
                    delta = extrap (#delta r1, #delta r2),
                    gamma = extrap (#gamma r1, #gamma r2),
                    theta = extrap (#theta r1, #theta r2)
                  }
                end
        end
    end

  (* ---- 22. Gap, Supershare, Forward-Start, Quanto, Chooser, Compound, Exchange, Spread ---- *)

  fun gap {kind, spot, payoffStrike, triggerStrike, rate, divYield, vol, expiry} : greeks =
    let
      val whereName = "gap"
      val s = checkPos (whereName, "spot", spot)
      val k1 = checkPos (whereName, "payoffStrike", payoffStrike)
      val k2 = checkPos (whereName, "triggerStrike", triggerStrike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        let
          val (px, dlt) =
            case kind of
              Instrument.Call => if s > k2 then (s - k1, 1.0) else (0.0, 0.0)
            | Instrument.Put => if s < k2 then (k1 - s, ~1.0) else (0.0, 0.0)
        in
          {price = px, delta = dlt, gamma = 0.0, vega = 0.0,
           theta = 0.0, rho = 0.0, vanna = 0.0, volga = 0.0}
        end
      else
        let
          val lnK1 = Math.ln k1
          val lnK2 = Math.ln k2
          val jQ = J.const q
          fun evalGapJet (jS : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t =
            let
              val jVSqrtT = J.mul (jV, J.sqrt jT)
              val jB = J.sub (jR, jQ)
              val jLnS = J.ln jS
              val jD1 = J.divide (J.add (J.sub (jLnS, J.const lnK2),
                                         J.mul (J.add (jB, J.scale (0.5, J.sqr jV)), jT)), jVSqrtT)
              val jD2 = J.sub (jD1, jVSqrtT)
              val jLogSDfQ = J.sub (jLnS, J.mul (jQ, jT))
              val jLogK1DfR = J.sub (J.const lnK1, J.mul (jR, jT))
            in
              case kind of
                Instrument.Call =>
                  J.sub (J.scaledNormCdf (jLogSDfQ, jD1), J.scaledNormCdf (jLogK1DfR, jD2))
              | Instrument.Put =>
                  J.sub (J.scaledNormCdf (jLogK1DfR, J.neg jD2), J.scaledNormCdf (jLogSDfQ, J.neg jD1))
            end
          val jSV = evalGapJet (J.var1 s, J.const r, J.var2 v, J.const t)
          val jRT = evalGapJet (J.const s, J.var1 r, J.const v, J.var2 t)
        in
          {
            price = #v jSV,
            delta = #d1 jSV,
            gamma = #d11 jSV,
            vega = #d2 jSV,
            theta = ~(#d2 jRT),
            rho = #d1 jRT,
            vanna = #d12 jSV,
            volga = #d22 jSV
          }
        end
    end

  fun supershare {spot, lowerStrike, upperStrike, rate, divYield, vol, expiry} : greeks =
    let
      val whereName = "supershare"
      val s = checkPos (whereName, "spot", spot)
      val kl = checkPos (whereName, "lowerStrike", lowerStrike)
      val ku = checkPos (whereName, "upperStrike", upperStrike)
      val () =
        if kl >= ku then fail (whereName, "lowerStrike must be strictly less than upperStrike")
        else ()
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        if s >= kl andalso s < ku then
          {price = s / kl, delta = 1.0 / kl, gamma = 0.0, vega = 0.0,
           theta = 0.0, rho = 0.0, vanna = 0.0, volga = 0.0}
        else zeroGreeks 0.0
      else
        let
          val lnKL = Math.ln kl
          val lnKU = Math.ln ku
          val jQ = J.const q
          fun evalSSJet (jS : J.t, jR : J.t, jV : J.t, jT : J.t) : J.t =
            let
              val jVSqrtT = J.mul (jV, J.sqrt jT)
              val jDrift = J.mul (J.add (J.sub (jR, jQ), J.scale (0.5, J.sqr jV)), jT)
              val jLnS = J.ln jS
              val jD1 = J.divide (J.add (J.sub (jLnS, J.const lnKL), jDrift), jVSqrtT)
              val jD2 = J.divide (J.add (J.sub (jLnS, J.const lnKU), jDrift), jVSqrtT)
              val jLogPref = J.sub (J.sub (jLnS, J.const lnKL), J.mul (jQ, jT))
            in
              if #v jD2 > 0.0 then
                J.sub (J.scaledNormCdf (jLogPref, J.neg jD2), J.scaledNormCdf (jLogPref, J.neg jD1))
              else
                J.sub (J.scaledNormCdf (jLogPref, jD1), J.scaledNormCdf (jLogPref, jD2))
            end
          val jSV = evalSSJet (J.var1 s, J.const r, J.var2 v, J.const t)
          val jRT = evalSSJet (J.const s, J.var1 r, J.const v, J.var2 t)
        in
          {
            price = Real.max (0.0, #v jSV),
            delta = #d1 jSV,
            gamma = #d11 jSV,
            vega = #d2 jSV,
            theta = ~(#d2 jRT),
            rho = #d1 jRT,
            vanna = #d12 jSV,
            volga = #d22 jSV
          }
        end
    end

  fun chooser {chooserKind, spot, choiceTime, rate, divYield, vol} : real =
    let
      val whereName = "chooser"
      val s = checkPos (whereName, "spot", spot)
      val tc = checkPos (whereName, "choiceTime", choiceTime)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val b = r - q
      val v2 = v * v
    in
      case chooserKind of
        SimpleChooser {strike, expiry} =>
          let
            val k = checkPos (whereName, "strike", strike)
            val t = checkPos (whereName, "expiry", expiry)
            val () =
              if tc >= t then fail (whereName, "choiceTime must be strictly less than expiry")
              else ()
            val kAdj = k * Math.exp (~b * (t - tc))
            val cFull = #price (bsmUnchecked (Instrument.Call, s, k, r, q, v, t))
            val pChoice = #price (bsmUnchecked (Instrument.Put, s, kAdj, r, q, v, tc))
          in
            Real.max (0.0, cFull + Math.exp (~q * (t - tc)) * pChoice)
          end
      | ComplexChooser {callStrike, callExpiry, putStrike, putExpiry} =>
          let
            val kc = checkPos (whereName, "callStrike", callStrike)
            val tcEnd = checkPos (whereName, "callExpiry", callExpiry)
            val kp = checkPos (whereName, "putStrike", putStrike)
            val tpEnd = checkPos (whereName, "putExpiry", putExpiry)
            val () =
              if tc >= tcEnd orelse tc >= tpEnd then
                fail (whereName, "choiceTime must be strictly less than callExpiry and putExpiry")
              else ()
            val dtC = tcEnd - tc
            val dtP = tpEnd - tc
            fun diffAt (iSpot : real) : real * real =
              let
                val gc = bsmUnchecked (Instrument.Call, iSpot, kc, r, q, v, dtC)
                val gp = bsmUnchecked (Instrument.Put, iSpot, kp, r, q, v, dtP)
              in
                (#price gc - #price gp, #delta gc - #delta gp)
              end
            fun findLo (x, steps) =
              if #1 (diffAt x) <= 0.0 orelse steps <= 0 then x
              else findLo (0.5 * x, steps - 1)
            fun findHi (x, steps) =
              if #1 (diffAt x) >= 0.0 orelse steps <= 0 then x
              else findHi (2.0 * x, steps - 1)
            val seed = 0.5 * (kc + kp)
            val lo0 = findLo (0.5 * Real.min (kc, kp), 60)
            val hi0 = findHi (2.0 * Real.max (kc, kp), 60)
            fun solveI (x, lo, hi, iter) =
              if iter >= 60 orelse (hi - lo) <= 1.0e~14 * x then x
              else
                let
                  val (fv, fd) = diffAt x
                  val (lo', hi') = if fv < 0.0 then (Real.max (lo, x), hi) else (lo, Real.min (hi, x))
                in
                  if Real.abs fv <= 1.0e~13 * Real.max (1.0, seed) then x
                  else
                    let
                      val cand = if fd > 1.0e~300 then x - fv / fd else 0.5 * (lo' + hi')
                      val nextX =
                        if Real.isFinite cand andalso cand > lo' andalso cand < hi' then cand
                        else 0.5 * (lo' + hi')
                    in
                      solveI (nextX, lo', hi', iter + 1)
                    end
                end
            val critI = solveI (if seed > lo0 andalso seed < hi0 then seed else 0.5 * (lo0 + hi0), lo0, hi0, 0)
            val vSqrtTc = v * Math.sqrt tc
            val vSqrtTcEnd = v * Math.sqrt tcEnd
            val vSqrtTpEnd = v * Math.sqrt tpEnd
            val d1 = (Math.ln (s / critI) + (b + 0.5 * v2) * tc) / vSqrtTc
            val d2 = d1 - vSqrtTc
            val y1 = (Math.ln (s / kc) + (b + 0.5 * v2) * tcEnd) / vSqrtTcEnd
            val y2 = y1 - vSqrtTcEnd
            val z1 = (Math.ln (s / kp) + (b + 0.5 * v2) * tpEnd) / vSqrtTpEnd
            val z2 = z1 - vSqrtTpEnd
            val rho1 = Math.sqrt (tc / tcEnd)
            val rho2 = Math.sqrt (tc / tpEnd)
            val lnS = Math.ln s
            val t1 = scaledBvnCdfReal (lnS - q * tcEnd, d1, y1, rho1)
            val t2 = scaledBvnCdfReal (Math.ln kc - r * tcEnd, d2, y2, rho1)
            val t3 = scaledBvnCdfReal (lnS - q * tpEnd, ~d1, ~z1, rho2)
            val t4 = scaledBvnCdfReal (Math.ln kp - r * tpEnd, ~d2, ~z2, rho2)
          in
            Real.max (0.0, t1 - t2 - t3 + t4)
          end
    end

  fun compound {compoundKind, spot, strike1, strike2, expiry1, expiry2, rate, divYield, vol} : real =
    let
      val whereName = "compound"
      val s = checkPos (whereName, "spot", spot)
      val k1 = checkNonNeg (whereName, "strike1", strike1)
      val k2 = checkPos (whereName, "strike2", strike2)
      val t1 = checkPos (whereName, "expiry1", expiry1)
      val t2 = checkPos (whereName, "expiry2", expiry2)
      val () =
        if t2 <= t1 then fail (whereName, "expiry2 must be strictly greater than expiry1")
        else ()
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val b = r - q
      val v2 = v * v
      val dt = t2 - t1
      val isUnderCall =
        case compoundKind of
          CallOnCall => true
        | PutOnCall => true
        | CallOnPut => false
        | PutOnPut => false
    in
      if Real.== (k1, 0.0) then
        case compoundKind of
          CallOnCall => #price (bsmUnchecked (Instrument.Call, s, k2, r, q, v, t2))
        | PutOnCall => 0.0
        | CallOnPut => #price (bsmUnchecked (Instrument.Put, s, k2, r, q, v, t2))
        | PutOnPut => 0.0
      else if not isUnderCall andalso k1 >= k2 * Math.exp (~r * dt) then
        (* Underlying put can never exceed K2 * exp(-r*(t2 - t1)) <= K1 *)
        case compoundKind of
          CallOnPut => 0.0
        | PutOnPut =>
            Real.max (0.0, k1 * Math.exp (~r * t1) - #price (bsmUnchecked (Instrument.Put, s, k2, r, q, v, t2)))
        | _ => 0.0
      else
        let
          val underKind = if isUnderCall then Instrument.Call else Instrument.Put
          fun critFn (sx : real) : real * real =
            let val g = bsmUnchecked (underKind, sx, k2, r, q, v, dt)
            in (#price g - k1, #delta g) end
          fun findLo (x, steps) =
            let val fv = #1 (critFn x) in
              if (isUnderCall andalso fv <= 0.0) orelse (not isUnderCall andalso fv >= 0.0) orelse steps <= 0 then x
              else findLo (0.5 * x, steps - 1)
            end
          fun findHi (x, steps) =
            let val fv = #1 (critFn x) in
              if (isUnderCall andalso fv >= 0.0) orelse (not isUnderCall andalso fv <= 0.0) orelse steps <= 0 then x
              else findHi (2.0 * x, steps - 1)
            end
          val lo0 = findLo (0.5 * k2, 80)
          val hi0 = findHi (2.0 * k2, 80)
          fun solveS (x, lo, hi, iter) =
            if iter >= 60 orelse (hi - lo) <= 1.0e~14 * Real.max (1.0e~12 * k2, x) then x
            else
              let
                val (fv, fd) = critFn x
                val (lo', hi') =
                  if isUnderCall then
                    if fv < 0.0 then (Real.max (lo, x), hi) else (lo, Real.min (hi, x))
                  else
                    if fv > 0.0 then (Real.max (lo, x), hi) else (lo, Real.min (hi, x))
              in
                if Real.abs fv <= 1.0e~13 * Real.max (1.0, k1) then x
                else
                  let
                    val cand = if Real.abs fd > 1.0e~300 then x - fv / fd else 0.5 * (lo' + hi')
                    val nextX =
                      if Real.isFinite cand andalso cand > lo' andalso cand < hi' then cand
                      else 0.5 * (lo' + hi')
                  in
                    solveS (nextX, lo', hi', iter + 1)
                  end
              end
          val sStar = solveS (0.5 * (lo0 + hi0), lo0, hi0, 0)
          val vSqrtT1 = v * Math.sqrt t1
          val vSqrtT2 = v * Math.sqrt t2
          val a1 = (Math.ln (s / sStar) + (b + 0.5 * v2) * t1) / vSqrtT1
          val a2 = a1 - vSqrtT1
          val b1 = (Math.ln (s / k2) + (b + 0.5 * v2) * t2) / vSqrtT2
          val b2 = b1 - vSqrtT2
          val rho = Math.sqrt (t1 / t2)
          val logSDfQ2 = Math.ln s - q * t2
          val logK2DfR2 = Math.ln k2 - r * t2
          val logK1DfR1 = Math.ln k1 - r * t1
        in
          case compoundKind of
            CallOnCall =>
              Real.max (0.0,
                scaledBvnCdfReal (logSDfQ2, a1, b1, rho)
                - scaledBvnCdfReal (logK2DfR2, a2, b2, rho)
                - scaledNormCdfReal (logK1DfR1, a2))
          | PutOnCall =>
              Real.max (0.0,
                scaledBvnCdfReal (logK2DfR2, ~a2, b2, ~rho)
                - scaledBvnCdfReal (logSDfQ2, ~a1, b1, ~rho)
                + scaledNormCdfReal (logK1DfR1, ~a2))
          | CallOnPut =>
              Real.max (0.0,
                scaledBvnCdfReal (logK2DfR2, ~a2, ~b2, rho)
                - scaledBvnCdfReal (logSDfQ2, ~a1, ~b1, rho)
                - scaledNormCdfReal (logK1DfR1, ~a2))
          | PutOnPut =>
              Real.max (0.0,
                scaledBvnCdfReal (logSDfQ2, a1, ~b1, ~rho)
                - scaledBvnCdfReal (logK2DfR2, a2, ~b2, ~rho)
                + scaledNormCdfReal (logK1DfR1, a2))
        end
    end

  fun forwardStart {kind, spot, strikeRatio, startTime, expiry, rate, divYield, vol} : greeks =
    let
      val whereName = "forwardStart"
      val s = checkPos (whereName, "spot", spot)
      val alpha = checkPos (whereName, "strikeRatio", strikeRatio)
      val t1 = checkNonNeg (whereName, "startTime", startTime)
      val t2 = checkNonNeg (whereName, "expiry", expiry)
      val () =
        if t2 < t1 then fail (whereName, "expiry must be >= startTime")
        else ()
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val dt = t2 - t1
      val dfQt1 = Math.exp (~q * t1)
      val gUnit = bsmUnchecked (kind, 1.0, alpha, r, q, v, dt)
      val scale = s * dfQt1
    in
      {
        price = scale * #price gUnit,
        delta = dfQt1 * #price gUnit,
        gamma = 0.0,
        vega = scale * #vega gUnit,
        theta = scale * #theta gUnit,
        rho = scale * #rho gUnit,
        vanna = dfQt1 * #vega gUnit,
        volga = scale * #volga gUnit
      }
    end

  fun exchange {spot1, spot2, quantity1, quantity2, divYield1, divYield2, vol1, vol2, corr, expiry} : exchange_greeks =
    let
      val whereName = "exchange"
      val s1 = checkPos (whereName, "spot1", spot1)
      val s2 = checkPos (whereName, "spot2", spot2)
      val q1Qty = checkPos (whereName, "quantity1", quantity1)
      val q2Qty = checkPos (whereName, "quantity2", quantity2)
      val d1Yield = checkFinite (whereName, "divYield1", divYield1)
      val d2Yield = checkFinite (whereName, "divYield2", divYield2)
      val v1 = checkNonNeg (whereName, "vol1", vol1)
      val v2 = checkNonNeg (whereName, "vol2", vol2)
      val rho = checkFinite (whereName, "corr", corr)
      val () =
        if Real.abs rho > 1.0 then fail (whereName, "corr must satisfy |corr| <= 1.0")
        else ()
      val t = checkNonNeg (whereName, "expiry", expiry)
      val df1 = Math.exp (~d1Yield * t)
      val df2 = Math.exp (~d2Yield * t)
      val f1 = q1Qty * s1 * df1
      val f2 = q2Qty * s2 * df2
      val vHatSq = Real.max (0.0, v1 * v1 + v2 * v2 - 2.0 * rho * v1 * v2)
      val vHat = Math.sqrt vHatSq
    in
      if Real.== (t, 0.0) orelse vHat <= 1.0e~15 then
        let
          val ind = if f1 > f2 then 1.0 else if f1 < f2 then 0.0 else 0.5
        in
          {
            price = Real.max (0.0, f1 - f2),
            delta1 = q1Qty * df1 * ind,
            delta2 = ~(q2Qty * df2 * ind),
            gamma1 = 0.0,
            gamma2 = 0.0,
            crossGamma = 0.0,
            vega1 = 0.0,
            vega2 = 0.0,
            theta = (d1Yield * f1 - d2Yield * f2) * ind
          }
        end
      else
        let
          val sqrtT = Math.sqrt t
          val vHatSqrtT = vHat * sqrtT
          val d1 = (Math.ln (f1 / f2) + 0.5 * vHatSq * t) / vHatSqrtT
          val d2 = d1 - vHatSqrtT
          val nd1 = normCdf d1
          val nd2 = normCdf d2
          val pd1 = normPdf d1
          val pd2 = normPdf d2
          val vegaHat = f1 * pd1 * sqrtT
        in
          {
            price = Real.max (0.0, f1 * nd1 - f2 * nd2),
            delta1 = q1Qty * df1 * nd1,
            delta2 = ~(q2Qty * df2 * nd2),
            gamma1 = q1Qty * df1 * pd1 / (s1 * vHatSqrtT),
            gamma2 = q2Qty * df2 * pd2 / (s2 * vHatSqrtT),
            crossGamma = ~(q1Qty * df1 * pd1 / (s2 * vHatSqrtT)),
            vega1 = vegaHat * (v1 - rho * v2) / vHat,
            vega2 = vegaHat * (v2 - rho * v1) / vHat,
            theta = ~(f1 * pd1 * vHat / (2.0 * sqrtT)) + d1Yield * f1 * nd1 - d2Yield * f2 * nd2
          }
        end
    end

  fun spread {kind, method, spot1, spot2, strike, rate, divYield1, divYield2, vol1, vol2, corr, expiry} : real =
    let
      val whereName = "spread"
      val s1 = checkPos (whereName, "spot1", spot1)
      val s2 = checkPos (whereName, "spot2", spot2)
      val k = checkFinite (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q1 = checkFinite (whereName, "divYield1", divYield1)
      val q2 = checkFinite (whereName, "divYield2", divYield2)
      val v1 = checkNonNeg (whereName, "vol1", vol1)
      val v2 = checkNonNeg (whereName, "vol2", vol2)
      val rho = checkFinite (whereName, "corr", corr)
      val () =
        if Real.abs rho > 1.0 then fail (whereName, "corr must satisfy |corr| <= 1.0")
        else ()
      val t = checkNonNeg (whereName, "expiry", expiry)
      val df = Math.exp (~r * t)
      val f1 = s1 * Math.exp ((r - q1) * t)
      val f2 = s2 * Math.exp ((r - q2) * t)

      (* Evaluate Call max(S1 - S2 - K, 0) for K >= 0. *)
      fun evalCallNonNegK (fa : real, fb : real, va : real, vb : real, kv : real) : real =
        if Real.== (t, 0.0) then
          Real.max (fa - fb - kv, 0.0)
        else if Real.== (kv, 0.0) then
          let
            val vHat = Math.sqrt (Real.max (0.0, va * va + vb * vb - 2.0 * rho * va * vb))
          in
            if vHat <= 1.0e~15 then
              Real.max (0.0, df * (fa - fb))
            else
              let
                val vst = vHat * Math.sqrt t
                val d1 = (Math.ln (fa / fb) + 0.5 * vst * vst) / vst
                val d2 = d1 - vst
              in
                Real.max (0.0, df * (fa * normCdf d1 - fb * normCdf d2))
              end
          end
        else
          let
            val a = fb + kv
            val b = fb / a
            val sigSq = Real.max (0.0, va * va - 2.0 * rho * va * vb * b + b * b * vb * vb)
            val sigma = Math.sqrt sigSq
          in
            if sigma <= 1.0e~15 then
              Real.max (0.0, df * (fa - a))
            else
              let
                val st = sigma * Math.sqrt t
                val lfa = Math.ln (fa / a)
              in
                case method of
                  Kirk =>
                    let
                      val d1 = (lfa + 0.5 * sigSq * t) / st
                      val d2 = d1 - st
                    in
                      Real.max (0.0, df * (fa * normCdf d1 - a * normCdf d2))
                    end
                | BjerksundStensland2014 =>
                    let
                      val va2 = va * va
                      val vb2 = vb * vb
                      val d1 = (lfa + (0.5 * va2 - b * rho * va * vb + 0.5 * b * b * vb2) * t) / st
                      val d2 = (lfa + (~0.5 * va2 + rho * va * vb + 0.5 * b * b * vb2 - b * vb2) * t) / st
                      val d3 = (lfa + (~0.5 * va2 + 0.5 * b * b * vb2) * t) / st
                    in
                      Real.max (0.0, df * (fa * normCdf d1 - fb * normCdf d2 - kv * normCdf d3))
                    end
              end
          end

      val callPx =
        if k >= 0.0 then
          evalCallNonNegK (f1, f2, v1, v2, k)
        else
          (* max(S1 - S2 + |K|, 0) = (S1 - S2 + |K|) + max(S2 - S1 - |K|, 0) *)
          Real.max (0.0, df * (f1 - f2 - k) + evalCallNonNegK (f2, f1, v2, v1, ~k))
    in
      case kind of
        Instrument.Call => callPx
      | Instrument.Put => Real.max (0.0, callPx - df * (f1 - f2 - k))
    end

  fun quanto {
      kind, spot, strike, fixedFxRate, domRate, forRate, forDivYield,
      assetVol, fxVol, fxCorr, expiry
    } : greeks =
    let
      val whereName = "quanto"
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val eFx = checkPos (whereName, "fixedFxRate", fixedFxRate)
      val rd = checkFinite (whereName, "domRate", domRate)
      val rf = checkFinite (whereName, "forRate", forRate)
      val qf = checkFinite (whereName, "forDivYield", forDivYield)
      val vS = checkPos (whereName, "assetVol", assetVol)
      val vX = checkNonNeg (whereName, "fxVol", fxVol)
      val rho = checkFinite (whereName, "fxCorr", fxCorr)
      val () =
        if Real.abs rho > 1.0 then fail (whereName, "fxCorr must satisfy |fxCorr| <= 1.0")
        else ()
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        let val g0 = bsmUnchecked (kind, s, k, rd, qf, vS, 0.0) in
          {price = eFx * #price g0, delta = eFx * #delta g0, gamma = 0.0, vega = 0.0,
           theta = 0.0, rho = 0.0, vanna = 0.0, volga = 0.0}
        end
      else
        let
          val lnK = Math.ln k
          val jE = J.const eFx
          val jRf = J.const rf
          val jQf = J.const qf
          val rhoVx = rho * vX

          fun evalQuantoJet (jS : J.t, jRd : J.t, jVs : J.t, jT : J.t) : J.t =
            let
              (* Under domestic Q: drift of foreign S is rf - qf - rho * vS * vX,
                 so qEff = rd - rf + qf + rho * vS * vX. *)
              val jQeff = J.add (J.add (J.sub (jRd, jRf), jQf), J.scale (rhoVx, jVs))
              val jB = J.sub (jRd, jQeff)
              val jVSqrtT = J.mul (jVs, J.sqrt jT)
              val jLnS = J.ln jS
              val jD1 = J.divide (J.add (J.sub (jLnS, J.const lnK),
                                         J.mul (J.add (jB, J.scale (0.5, J.sqr jVs)), jT)), jVSqrtT)
              val jD2 = J.sub (jD1, jVSqrtT)
              val jLogSDfQ = J.sub (jLnS, J.mul (jQeff, jT))
              val jLogKDfR = J.sub (J.const lnK, J.mul (jRd, jT))
              val basePx =
                case kind of
                  Instrument.Call =>
                    J.sub (J.scaledNormCdf (jLogSDfQ, jD1), J.scaledNormCdf (jLogKDfR, jD2))
                | Instrument.Put =>
                    J.sub (J.scaledNormCdf (jLogKDfR, J.neg jD2), J.scaledNormCdf (jLogSDfQ, J.neg jD1))
            in
              J.mul (jE, basePx)
            end

          val jSV = evalQuantoJet (J.var1 s, J.const rd, J.var2 vS, J.const t)
          val jRT = evalQuantoJet (J.const s, J.var1 rd, J.const vS, J.var2 t)
        in
          {
            price = Real.max (0.0, #v jSV),
            delta = #d1 jSV,
            gamma = #d11 jSV,
            vega = #d2 jSV,
            theta = ~(#d2 jRT),
            rho = #d1 jRT,
            vanna = #d12 jSV,
            volga = #d22 jSV
          }
        end
    end

  (* ---- 23. Vectorized Strike-Expiry Grids Guarded by FinanceLimits.t ---- *)

  fun validateGrid1D (
      whereName : string,
      limits : FinanceLimits.t,
      strikes : Tensor.f64,
      expiries : Tensor.f64
    ) : int * int * RealVector.vector * RealVector.vector =
    let
      val () = FinanceLimits.validate limits
      val () =
        if Tensor.rank strikes <> 1 then
          fail (whereName, "strikes must be a 1D Tensor.f64")
        else if Tensor.rank expiries <> 1 then
          fail (whereName, "expiries must be a 1D Tensor.f64")
        else ()
      val nK = Tensor.dim (strikes, 0)
      val nT = Tensor.dim (expiries, 0)
      val () =
        if nT > #maxGridDates limits then
          FinanceError.fail (FinanceError.LimitExceeded,
            "OptionPricing." ^ whereName ^ ": expiries length (" ^ Int.toString nT
            ^ ") exceeds maxGridDates (" ^ Int.toString (#maxGridDates limits) ^ ")")
        else ()
      val totalCells = IntInf.* (IntInf.fromInt nK, IntInf.fromInt nT)
      val () =
        if IntInf.> (totalCells, #maxScenarioCells limits) then
          FinanceError.fail (FinanceError.LimitExceeded,
            "OptionPricing." ^ whereName ^ ": grid cell count (" ^ IntInf.toString totalCells
            ^ ") exceeds maxScenarioCells (" ^ IntInf.toString (#maxScenarioCells limits) ^ ")")
        else ()
    in
      (nK, nT, Tensor.toRealVector strikes, Tensor.toRealVector expiries)
    end

  fun hestonGrid {limits, kind, spot, strikes, expiries, rate, divYield, params} : Tensor.f64 =
    let
      val whereName = "hestonGrid"
      val (nK, nT, kVec, tVec) = validateGrid1D (whereName, limits, strikes, expiries)
      val s = checkPos (whereName, "spot", spot)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val () = validateHestonParams (whereName, params)
      val items =
        Vector.tabulate (nK, fn i => (kind, checkPos (whereName, "strike", RealVector.sub (kVec, i))))
      val outArr = RealArray.array (nK * nT, 0.0)
      fun colLoop j =
        if j >= nT then ()
        else
          let
            val tj = checkNonNeg (whereName, "expiry", RealVector.sub (tVec, j))
            val colVals = hestonBatchAtExpiry (s, r, q, tj, params, items)
            fun rowLoop i =
              if i >= nK then ()
              else (
                RealArray.update (outArr, i * nT + j, RealVector.sub (colVals, i));
                rowLoop (i + 1)
              )
          in
            rowLoop 0;
            colLoop (j + 1)
          end
      val () = if nK > 0 andalso nT > 0 then colLoop 0 else ()
    in
      Tensor.fromRealVector ([nK, nT], RealArray.vector outArr)
    end

  fun barrierGrid {
      limits, kind, barrierKind, spot, strikes, expiries,
      barrierLevel, rebate, rate, divYield, vol
    } : Tensor.f64 =
    let
      val whereName = "barrierGrid"
      val (nK, nT, kVec, tVec) = validateGrid1D (whereName, limits, strikes, expiries)
      val _ = checkPos (whereName, "spot", spot)
      val _ = checkPos (whereName, "barrierLevel", barrierLevel)
      val _ = checkNonNeg (whereName, "rebate", rebate)
      val _ = checkFinite (whereName, "rate", rate)
      val _ = checkFinite (whereName, "divYield", divYield)
      val _ = checkPos (whereName, "vol", vol)
      val out =
        if nK = 0 orelse nT = 0 then RealVector.fromList []
        else
          RealVector.tabulate (nK * nT, fn idx =>
            let
              val i = idx div nT
              val j = idx mod nT
            in
              #price (barrier {
                kind = kind, barrierKind = barrierKind, spot = spot,
                strike = RealVector.sub (kVec, i), barrierLevel = barrierLevel,
                rebate = rebate, rate = rate, divYield = divYield, vol = vol,
                expiry = RealVector.sub (tVec, j)
              })
            end)
    in
      Tensor.fromRealVector ([nK, nT], out)
    end

  fun lookbackGrid {
      limits, kind, lookbackKind, spot, strikes, expiries,
      extremum, rate, divYield, vol
    } : Tensor.f64 =
    let
      val whereName = "lookbackGrid"
      val (nK, nT, kVec, tVec) = validateGrid1D (whereName, limits, strikes, expiries)
      val _ = checkPos (whereName, "spot", spot)
      val _ = checkPos (whereName, "extremum", extremum)
      val _ = checkFinite (whereName, "rate", rate)
      val _ = checkFinite (whereName, "divYield", divYield)
      val _ = checkPos (whereName, "vol", vol)
      val out =
        if nK = 0 orelse nT = 0 then RealVector.fromList []
        else
          RealVector.tabulate (nK * nT, fn idx =>
            let
              val i = idx div nT
              val j = idx mod nT
            in
              #price (lookback {
                kind = kind, lookbackKind = lookbackKind, spot = spot,
                strike = RealVector.sub (kVec, i), extremum = extremum,
                rate = rate, divYield = divYield, vol = vol,
                expiry = RealVector.sub (tVec, j)
              })
            end)
    in
      Tensor.fromRealVector ([nK, nT], out)
    end

  fun americanGrid {limits, kind, spot, strikes, expiries, rate, divYield, vol} : Tensor.f64 =
    let
      val whereName = "americanGrid"
      val (nK, nT, kVec, tVec) = validateGrid1D (whereName, limits, strikes, expiries)
      val _ = checkPos (whereName, "spot", spot)
      val _ = checkFinite (whereName, "rate", rate)
      val _ = checkFinite (whereName, "divYield", divYield)
      val _ = checkPos (whereName, "vol", vol)
      val out =
        if nK = 0 orelse nT = 0 then RealVector.fromList []
        else
          RealVector.tabulate (nK * nT, fn idx =>
            let
              val i = idx div nT
              val j = idx mod nT
            in
              #price (americanBjerksundStensland {
                kind = kind, spot = spot,
                strike = RealVector.sub (kVec, i),
                rate = rate, divYield = divYield, vol = vol,
                expiry = RealVector.sub (tVec, j)
              })
            end)
    in
      Tensor.fromRealVector ([nK, nT], out)
    end

  fun impliedVolGridCore (
      whereName : string,
      solver : {
        kind : Instrument.call_put,
        forward : real,
        strike : real,
        discountFactor : real,
        expiry : real,
        targetPrice : real
      } -> real,
      {limits, kind, forwards, strikes, expiries, discountFactors, targetPrices}
    ) : Tensor.f64 =
    let
      val (nK, nT, kVec, tVec) = validateGrid1D (whereName, limits, strikes, expiries)
      val () =
        if Tensor.shape forwards <> [nT] then
          fail (whereName, "forwards must have 1D shape [nExpiries]")
        else if Tensor.shape discountFactors <> [nT] then
          fail (whereName, "discountFactors must have 1D shape [nExpiries]")
        else if Tensor.shape targetPrices <> [nK, nT] then
          fail (whereName, "targetPrices must have 2D shape [nStrikes, nExpiries]")
        else ()
      val fVec = Tensor.toRealVector forwards
      val dfVec = Tensor.toRealVector discountFactors
      val pVec = Tensor.toRealVector targetPrices
      val out =
        if nK = 0 orelse nT = 0 then RealVector.fromList []
        else
          RealVector.tabulate (nK * nT, fn idx =>
            let
              val i = idx div nT
              val j = idx mod nT
            in
              solver {
                kind = kind,
                forward = RealVector.sub (fVec, j),
                strike = RealVector.sub (kVec, i),
                discountFactor = RealVector.sub (dfVec, j),
                expiry = RealVector.sub (tVec, j),
                targetPrice = RealVector.sub (pVec, idx)
              }
            end)
    in
      Tensor.fromRealVector ([nK, nT], out)
    end

  fun impliedVolBlackGrid spec : Tensor.f64 =
    impliedVolGridCore ("impliedVolBlackGrid", impliedVolBlack, spec)

  fun impliedVolNormalGrid spec : Tensor.f64 =
    impliedVolGridCore ("impliedVolNormalGrid", impliedVolNormal, spec)
end
