(* Fair-value pricing dispatcher combining exact closed-form / Fourier
   analytical kernels, 1D Crank-Nicolson-Rannacher-PSOR finite-difference PDE,
   and contract-lowered Monte Carlo, plus fixed-income, swap, CDS, and option
   analytics (docs/plans/lib/finance.md, M8). *)

(* Implements: PRICING *)
structure Pricing :> PRICING =
struct
  (* ---- Public Constants & Types ---- *)

  val maxPdeGridNodes : int = #maxPdeSpaceNodes FinanceLimits.default

  type pde_config = {
    spaceNodes : int,
    timeSteps : int,
    rannacherSteps : int,
    stdDevs : real
  }

  type heston_params = {
    v0 : real,
    kappa : real,
    theta : real,
    xi : real,
    rho : real
  }

  datatype method =
      Analytical
    | HestonFourier of heston_params
    | Pde1d of pde_config
    | MonteCarloMethod of MonteCarlo.config
    | AutoMethod

  type valuation = {
    npv : Money.amount,
    nativeNpv : Money.bag,
    methodUsed : string,
    stdError : real option
  }

  type option_greeks = {
    price : real,
    delta : real,
    gamma : real,
    vega : real,
    thetaPerDay : real,
    rho : real,
    foreignRho : real option,
    vanna : real,
    volga : real
  }

  type bond_metrics = {
    cleanPricePct : real,
    dirtyPricePct : real,
    accruedInterestPct : real,
    npv : Money.amount,
    ytm : real,
    macaulayDuration : real,
    modifiedDuration : real,
    convexity : real,
    zSpreadBps : real
  }

  type swap_metrics = {
    npv : Money.amount,
    parRate : real,
    annuity : real,
    fixedLegPv : real,
    floatLegPv : real
  }

  type cds_metrics = {
    npv : Money.amount,
    cleanNpv : real,
    parSpreadBps : real,
    rpv01 : real,
    protectionLegPv : real,
    premiumLegPv : real,
    accruedPremium : real
  }

  val defaultPdeConfig : pde_config = {
    spaceNodes = 200,
    timeSteps = 100,
    rannacherSteps = 4,
    stdDevs = 6.0
  }

  (* ---- Internal Numeric Constants & Helpers ---- *)

  val epsMach : real = 2.220446049250313e~16
  val stdNormal : Dist.t = FinanceUtil.stdNormal

  fun failExn (whereName : string, msg : string) : exn =
    let val full = "Pricing." ^ whereName ^ ": " ^ msg
    in FinanceError.Error {code = FinanceUtil.classifyCode (FinanceError.InvalidContract, full), message = full} end

  fun fail (whereName : string, msg : string) : 'a =
    raise (failExn (whereName, msg))

  val checkFinite = FinanceUtil.checkFinite failExn
  val checkPos = FinanceUtil.checkPosFinite failExn
  val checkNonNeg = FinanceUtil.checkNonNegFinite failExn
  val normPdf = FinanceUtil.normPdf

  fun normCdf (x : real) : real =
    Dist.cdf stdNormal x

  fun normSf (x : real) : real =
    Dist.sf stdNormal x

  val tryOpt = FinanceUtil.tryOpt
  val safeYearFrac = FinanceUtil.safeYearFrac failExn
  val schedulePeriods = FinanceUtil.schedulePeriods failExn
  val listLastOpt = FinanceUtil.listLastOpt
  val lookupNotional = FinanceUtil.lookupNotional
  val mergeSortedTimes = FinanceUtil.mergeSortedTimes
  val filterOpenInterval = FinanceUtil.filterOpenInterval

  fun sortReals (xs : real list) : real list = ListSort.sort Real.compare xs

  (* Safeguarded Brent root-finder solving f(x) = 0 on [a0, b0]. *)
  fun brentSolve (
      whereName : string,
      f : real -> real,
      a0 : real,
      fa0 : real,
      b0 : real,
      fb0 : real,
      tol : real,
      maxIter : int
    ) : real =
    FinanceUtil.brentSolve (fn msg => FinanceError.fail (FinanceError.ConvergenceFailure, "Pricing." ^ msg),
      whereName, f, a0, fa0, b0, fb0, tol, maxIter, 1.0e~9)

  (* Exact ISDA exponential sub-interval integrals matching CreditCurve.bootstrapCds. *)
  val phi1 = FinanceUtil.phi1
  val phi2 = FinanceUtil.phi2

  (* ---- 1. Exact Closed-Form & Fourier Kernels ---- *)

  fun bsmCore (
      whereName : string,
      includeForeignRho : bool,
      optionKind : Instrument.call_put,
      spot : real,
      strike : real,
      rate : real,
      divYield : real,
      vol : real,
      expiry : real
    ) : option_greeks =
    let
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        let
          val (px, dlt) =
            case optionKind of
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
            thetaPerDay = 0.0,
            rho = 0.0,
            foreignRho = if includeForeignRho then SOME 0.0 else NONE,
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
              val (px, dlt, annTheta, rhoVal, fRhoVal) =
                case optionKind of
                  Instrument.Call =>
                    let
                      val ind = if sDisc > kDisc then 1.0 else if sDisc < kDisc then 0.0 else 0.5
                    in
                      (Real.max (0.0, sDisc - kDisc),
                       dfQ * ind,
                       (q * sDisc - r * kDisc) * ind,
                       k * t * dfR * ind,
                       ~(s * t * dfQ * ind))
                    end
                | Instrument.Put =>
                    let
                      val ind = if sDisc < kDisc then 1.0 else if sDisc > kDisc then 0.0 else 0.5
                    in
                      (Real.max (0.0, kDisc - sDisc),
                       ~(dfQ * ind),
                       (r * kDisc - q * sDisc) * ind,
                       ~(k * t * dfR * ind),
                       s * t * dfQ * ind)
                    end
            in
              {
                price = px,
                delta = dlt,
                gamma = 0.0,
                vega = 0.0,
                thetaPerDay = annTheta / 365.0,
                rho = rhoVal,
                foreignRho = if includeForeignRho then SOME fRhoVal else NONE,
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
              val (px, dlt, annTheta, rhoVal, fRhoVal) =
                case optionKind of
                  Instrument.Call =>
                    (Real.max (0.0, s * dfQ * cdfD1 - k * dfR * cdfD2),
                     dfQ * cdfD1,
                     commonTheta + q * s * dfQ * cdfD1 - r * k * dfR * cdfD2,
                     k * t * dfR * cdfD2,
                     ~(s * t * dfQ * cdfD1))
                | Instrument.Put =>
                    (Real.max (0.0, k * dfR * cdfNegD2 - s * dfQ * cdfNegD1),
                     ~(dfQ * cdfNegD1),
                     commonTheta - q * s * dfQ * cdfNegD1 + r * k * dfR * cdfNegD2,
                     ~(k * t * dfR * cdfNegD2),
                     s * t * dfQ * cdfNegD1)
            in
              {
                price = px,
                delta = dlt,
                gamma = gamma,
                vega = vega,
                thetaPerDay = annTheta / 365.0,
                rho = rhoVal,
                foreignRho = if includeForeignRho then SOME fRhoVal else NONE,
                vanna = vanna,
                volga = volga
              }
            end
        end
    end

  fun blackScholes {optionKind, spot, strike, rate, divYield, vol, expiry} : option_greeks =
    bsmCore ("blackScholes", false, optionKind, spot, strike, rate, divYield, vol, expiry)

  fun garmanKohlhagen {optionKind, spot, strike, domRate, forRate, vol, expiry} : option_greeks =
    bsmCore ("garmanKohlhagen", true, optionKind, spot, strike, domRate, forRate, vol, expiry)

  fun black76 {optionKind, forward, strike, discountFactor, vol, expiry} : {
      price : real,
      deltaFwd : real,
      gammaFwd : real,
      vega : real
    } =
    let
      val whereName = "black76"
      val f = checkPos (whereName, "forward", forward)
      val k = checkPos (whereName, "strike", strike)
      val df = checkPos (whereName, "discountFactor", discountFactor)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        let
          val (px, dlt) =
            case optionKind of
              Instrument.Call =>
                (df * Real.max (f - k, 0.0),
                 df * (if f > k then 1.0 else if f < k then 0.0 else 0.5))
            | Instrument.Put =>
                (df * Real.max (k - f, 0.0),
                 df * (if f < k then ~1.0 else if f > k then 0.0 else ~0.5))
        in
          {price = px, deltaFwd = dlt, gammaFwd = 0.0, vega = 0.0}
        end
      else
        let
          val sqrtT = Math.sqrt t
          val vSqrtT = v * sqrtT
        in
          if vSqrtT <= 0.0 then
            let
              val (px, dlt) =
                case optionKind of
                  Instrument.Call =>
                    (df * Real.max (f - k, 0.0),
                     df * (if f > k then 1.0 else if f < k then 0.0 else 0.5))
                | Instrument.Put =>
                    (df * Real.max (k - f, 0.0),
                     df * (if f < k then ~1.0 else if f > k then 0.0 else ~0.5))
            in
              {price = px, deltaFwd = dlt, gammaFwd = 0.0, vega = 0.0}
            end
          else
            let
              val d1 = (Math.ln (f / k) + 0.5 * v * v * t) / vSqrtT
              val d2 = d1 - vSqrtT
              val nd1 = normPdf d1
              val gammaFwd = df * nd1 / (f * vSqrtT)
              val vega = df * f * nd1 * sqrtT
              val (px, deltaFwd) =
                case optionKind of
                  Instrument.Call =>
                    (Real.max (0.0, df * (f * normCdf d1 - k * normCdf d2)),
                     df * normCdf d1)
                | Instrument.Put =>
                    (Real.max (0.0, df * (k * normSf d2 - f * normSf d1)),
                     ~(df * normSf d1))
            in
              {price = px, deltaFwd = deltaFwd, gammaFwd = gammaFwd, vega = vega}
            end
        end
    end

  fun bachelier {optionKind, forward, strike, discountFactor, normalVol, expiry} : {
      price : real,
      deltaFwd : real,
      gammaFwd : real,
      normalVega : real
    } =
    let
      val whereName = "bachelier"
      val f = checkFinite (whereName, "forward", forward)
      val k = checkFinite (whereName, "strike", strike)
      val df = checkPos (whereName, "discountFactor", discountFactor)
      val v = checkPos (whereName, "normalVol", normalVol)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        let
          val (px, dlt) =
            case optionKind of
              Instrument.Call =>
                (df * Real.max (f - k, 0.0),
                 df * (if f > k then 1.0 else if f < k then 0.0 else 0.5))
            | Instrument.Put =>
                (df * Real.max (k - f, 0.0),
                 df * (if f < k then ~1.0 else if f > k then 0.0 else ~0.5))
        in
          {price = px, deltaFwd = dlt, gammaFwd = 0.0, normalVega = 0.0}
        end
      else
        let
          val sqrtT = Math.sqrt t
          val s = v * sqrtT
        in
          if s <= 0.0 then
            let
              val (px, dlt) =
                case optionKind of
                  Instrument.Call =>
                    (df * Real.max (f - k, 0.0),
                     df * (if f > k then 1.0 else if f < k then 0.0 else 0.5))
                | Instrument.Put =>
                    (df * Real.max (k - f, 0.0),
                     df * (if f < k then ~1.0 else if f > k then 0.0 else ~0.5))
            in
              {price = px, deltaFwd = dlt, gammaFwd = 0.0, normalVega = 0.0}
            end
          else
            let
              val d = (f - k) / s
              val nd = normPdf d
              val gammaFwd = df * nd / s
              val normalVega = df * sqrtT * nd
              val (px, deltaFwd) =
                case optionKind of
                  Instrument.Call =>
                    (Real.max (0.0, df * ((f - k) * normCdf d + s * nd)),
                     df * normCdf d)
                | Instrument.Put =>
                    (Real.max (0.0, df * ((k - f) * normSf d + s * nd)),
                     ~(df * normSf d))
            in
              {price = px, deltaFwd = deltaFwd, gammaFwd = gammaFwd, normalVega = normalVega}
            end
        end
    end

  (* 32-point Gauss-Legendre rule on [-1, 1] provided by Integrate.gaussLegendre. *)
  val gl32Rule = Integrate.gaussLegendre 32
  val gl32Nodes = #nodes gl32Rule
  val gl32Weights = #weights gl32Rule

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

  (* Cancellation-free Albrecher et al. (2007) Little-Trap characteristic function
     on the Lewis (2001) damped contour z = u - 0.5*i with composite 32-pt GL quadrature. *)
  fun hestonEuropean (hp as {v0, kappa, theta, xi, rho} : heston_params) ({
      optionKind, spot, strike, rate, divYield, expiry
    } : {
      optionKind : Instrument.call_put,
      spot : real,
      strike : real,
      rate : real,
      divYield : real,
      expiry : real
    }) : real =
    let
      val whereName = "hestonEuropean"
      val () = validateHestonParams (whereName, hp)
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val t = checkNonNeg (whereName, "expiry", expiry)
    in
      if Real.== (t, 0.0) then
        (case optionKind of
           Instrument.Call => Real.max (s - k, 0.0)
         | Instrument.Put => Real.max (k - s, 0.0))
      else if xi < 1.0e~12 then
        let
          val kT = kappa * t
          val decay =
            if kT < 1.0e~4 then
              1.0 - kT * (0.5 - kT * (1.0 / 6.0 - kT * (1.0 / 24.0 - kT / 120.0)))
            else
              (1.0 - Math.exp (~kT)) / kT
          val vBar = theta + (v0 - theta) * decay
          val dfR = Math.exp (~r * t)
          val dfQ = Math.exp (~q * t)
        in
          if vBar <= 1.0e~28 then
            (case optionKind of
               Instrument.Call => Real.max (0.0, s * dfQ - k * dfR)
             | Instrument.Put => Real.max (0.0, k * dfR - s * dfQ))
          else
            #price (blackScholes {
              optionKind = optionKind,
              spot = s,
              strike = k,
              rate = r,
              divYield = q,
              vol = Math.sqrt vBar,
              expiry = t
            })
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

          fun integrand (u : real) : real =
            let
              val u2p = u * u + 0.25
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
              if not (Real.isFinite expRe) orelse expRe < ~700.0 then 0.0
              else
                let
                  val phase = #im exponent + u * xLog
                  val reVal = Math.exp expRe * Math.cos phase
                in
                  if Real.isFinite reVal then reVal / u2p else 0.0
                end
            end

          fun gl32Panel (a : real, b : real) : real =
            let
              val mid = 0.5 * (a + b)
              val half = 0.5 * (b - a)
              val nPts = RealVector.length gl32Nodes
              fun go (i, acc) =
                if i >= nPts then half * acc
                else
                  let
                    val node = RealVector.sub (gl32Nodes, i)
                    val weight = RealVector.sub (gl32Weights, i)
                    val fVal = integrand (mid + half * node)
                  in
                    go (i + 1, acc + weight * fVal)
                  end
            in
              go (0, 0.0)
            end

          fun integrateEdges ([], total) = total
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
                        subLoop (sIdx + 1, acc + gl32Panel (sa, sb))
                      end
                  val seg = subLoop (0, 0.0)
                  val nextTotal = total + seg
                in
                  if a0 >= 20.0 andalso Real.abs seg < 1.0e~15 andalso Real.abs (integrand b0) < 1.0e~15 then
                    nextTotal
                  else
                    integrateEdges (rest, nextTotal)
                end

          val integral = integrateEdges (hestonQuadEdges, 0.0)
          val prefactor = Math.sqrt (s * k) * Math.exp (~0.5 * (r + q) * t) / Math.pi
          val callRaw = s * dfQ - prefactor * integral
          val callPx = Real.max (0.0, callRaw)
        in
          case optionKind of
            Instrument.Call => callPx
          | Instrument.Put => Real.max (0.0, callRaw - s * dfQ + k * dfR)
        end
    end

  fun impliedVolBlack {optionKind, forward, strike, discountFactor, expiry, targetPrice} : real =
    let
      val whereName = "impliedVolBlack"
      val f = checkPos (whereName, "forward", forward)
      val k = checkPos (whereName, "strike", strike)
      val df = checkPos (whereName, "discountFactor", discountFactor)
      val t = checkPos (whereName, "expiry", expiry)
      val tgt = checkFinite (whereName, "targetPrice", targetPrice)
      val intrinsic =
        df * (case optionKind of
                Instrument.Call => Real.max (f - k, 0.0)
              | Instrument.Put => Real.max (k - f, 0.0))
      val upperBound =
        df * (case optionKind of
                Instrument.Call => f
              | Instrument.Put => k)
      val () =
        if tgt <= intrinsic orelse tgt >= upperBound then
          fail (whereName, "targetPrice violates no-arbitrage bounds")
        else ()

      fun evalPrice (v : real) : real =
        #price (black76 {
          optionKind = optionKind,
          forward = f,
          strike = k,
          discountFactor = df,
          vol = v,
          expiry = t
        }) - tgt

      fun findLower (lo : real, steps : int) : real * real =
        let
          val flo = evalPrice lo
        in
          if flo <= 0.0 then (lo, flo)
          else if steps <= 0 then
            fail (whereName, "targetPrice is numerically indistinguishable from intrinsic value")
          else
            findLower (0.1 * lo, steps - 1)
        end

      val (lo0, flo0) = findLower (1.0e~8, 6)
      val initHi = Real.max (1.0, 2.0 / Math.sqrt t)
      fun findUpper (hi : real, steps : int) : real * real =
        let
          val fhi = evalPrice hi
        in
          if fhi >= 0.0 then (hi, fhi)
          else if steps <= 0 then
            fail (whereName, "targetPrice exceeds numerically representable implied volatility")
          else
            findUpper (2.0 * hi, steps - 1)
        end
      val (hi0, fhi0) = findUpper (initHi, 20)
    in
      brentSolve (whereName, evalPrice, lo0, flo0, hi0, fhi0, 1.0e~14, 150)
    end

  (* ---- 2. 1D Log-Spot Crank-Nicolson + Rannacher + Thomas/PSOR PDE Solver ---- *)

  fun validatePdeConfigWithLimits (
      lim : FinanceLimits.t,
      whereName : string,
      {spaceNodes, timeSteps, rannacherSteps, stdDevs} : pde_config
    ) : unit =
    let
      val () = FinanceLimits.validate lim
      val maxNx = #maxPdeSpaceNodes lim
      val maxNt = #maxPdeTimeSteps lim
      val () =
        if spaceNodes < 4 then
          fail (whereName, "spaceNodes must be >= 4")
        else if timeSteps < 1 then
          fail (whereName, "timeSteps must be >= 1")
        else if rannacherSteps < 0 then
          fail (whereName, "rannacherSteps must be >= 0")
        else if not (Real.isFinite stdDevs) orelse stdDevs <= 0.0 then
          fail (whereName, "stdDevs must be finite and strictly positive")
        else if spaceNodes > maxNx then
          FinanceError.fail (FinanceError.LimitExceeded,
            "Pricing." ^ whereName ^ ": spaceNodes (" ^ Int.toString spaceNodes
            ^ ") exceeds maxPdeSpaceNodes (" ^ Int.toString maxNx ^ ")")
        else if timeSteps > maxNt then
          FinanceError.fail (FinanceError.LimitExceeded,
            "Pricing." ^ whereName ^ ": timeSteps (" ^ Int.toString timeSteps
            ^ ") exceeds maxPdeTimeSteps (" ^ Int.toString maxNt ^ ")")
        else ()
      val totalCells = IntInf.* (IntInf.fromInt spaceNodes, IntInf.fromInt timeSteps)
      val cellCap = IntInf.* (IntInf.fromInt maxNx, IntInf.fromInt 100)
    in
      if IntInf.> (totalCells, cellCap) then
        FinanceError.fail (FinanceError.LimitExceeded,
          "Pricing." ^ whereName ^ ": PDE grid cell count (" ^ IntInf.toString totalCells
          ^ ") exceeds maximum (" ^ IntInf.toString cellCap ^ ")")
      else ()
    end

  fun validatePdeConfig (whereName : string, cfg : pde_config) : unit =
    validatePdeConfigWithLimits (FinanceLimits.default, whereName, cfg)

  datatype pde_barrier_mode =
      PdeNoBarrier
    | PdeContDownOut of {level : real, rebate : real}
    | PdeContUpOut of {level : real, rebate : real}
    | PdeContDoubleOut of {lower : real, upper : real, rebate : real}
    | PdeDiscBarrierOut of {
        kind : Instrument.barrier_kind,
        level : real,
        rebate : real,
        obsTaus : real list
      }
    | PdeDiscBarrierIn of {
        kind : Instrument.barrier_kind,
        level : real,
        rebate : real,
        obsTaus : real list,
        snaps : (real * real vector) list
      }
    | PdeContKnockInActiveBdry of {
        isDown : bool,
        level : real,
        rebate : real,
        bdryFn : real -> real
      }

  datatype pde_record_mode =
      PdeRecordNone
    | PdeRecordPoint of real
    | PdeRecordGrids of real list

  datatype pde_exercise_mode =
      PdeEuropean
    | PdeAmerican
    | PdeBermudan of real list

  type pde_result = {
    price : real,
    delta : real,
    gamma : real,
    thetaPerDay : real
  }

  (* Duffy exponential fitting ensures an M-matrix even when |Pe| > 1. *)
  fun spatialStencil (vol : real, r : real, q : real, dx : real) : real * real * real =
    let
      val v2 = vol * vol
      val mu = r - q - 0.5 * v2
      val z = if v2 > 1.0e~20 then mu * dx / v2 else 1.0e6
      val diffCoeff =
        if Real.abs z < 1.0e~3 then
          0.5 * v2 * (1.0 + z * z / 3.0)
        else if Real.abs z > 50.0 then
          0.5 * Real.abs mu * dx
        else
          let
            val ez = Math.exp (2.0 * z)
            val tanhZ = (ez - 1.0) / (ez + 1.0)
          in
            0.5 * mu * dx / tanhZ
          end
      val alpha = diffCoeff / (dx * dx)
      val beta = mu / (2.0 * dx)
      val aL = alpha - beta
      val aC = ~(2.0 * alpha + r)
      val aU = alpha + beta
    in
      (aL, aC, aU)
    end

  fun payoffScalar (kind : Instrument.call_put, spot : real, strike : real) : real =
    case kind of
      Instrument.Call => Real.max (spot - strike, 0.0)
    | Instrument.Put => Real.max (strike - spot, 0.0)

  (* Cell-averaged terminal payoff on [x - dx/2, x + dx/2] to eliminate strike-kink jitter. *)
  fun cellAvgPayoff (kind : Instrument.call_put, x : real, dx : real, strike : real, xK : real) : real =
    let
      val lo = x - 0.5 * dx
      val hi = x + 0.5 * dx
    in
      case kind of
        Instrument.Call =>
          if hi <= xK then 0.0
          else if lo >= xK then
            (Math.exp hi - Math.exp lo) / dx - strike
          else
            let
              val a = xK
            in
              ((Math.exp hi - Math.exp a) - strike * (hi - a)) / dx
            end
      | Instrument.Put =>
          if lo >= xK then 0.0
          else if hi <= xK then
            strike - (Math.exp hi - Math.exp lo) / dx
          else
            let
              val b = xK
            in
              (strike * (b - lo) - (Math.exp b - Math.exp lo)) / dx
            end
    end

  fun barrierBreached (kind : Instrument.barrier_kind, level : real, s : real) : bool =
    case kind of
      Instrument.UpAndOut => s >= level
    | Instrument.UpAndIn => s >= level
    | Instrument.DownAndOut => s <= level
    | Instrument.DownAndIn => s <= level
    | Instrument.DoubleKnockOut upper => s <= level orelse s >= upper

  (* Fit a local NotAKnotCubic spline around x0 and evaluate (V, dV/dx, d^2V/dx^2). *)
  fun evalGridLocalDerivs (
      xMin : real,
      dx : real,
      n : int,
      vArr : real Array.array,
      x0 : real
    ) : real * real * real =
    let
      val pos = (x0 - xMin) / dx
      val idx =
        if not (Real.isFinite pos) orelse pos <= 0.0 then 0
        else if pos >= Real.fromInt (n - 1) then n - 1
        else Real.floor pos
      val halfWin = 3
      val start0 = Int.max (0, idx - halfWin)
      val stop0 = Int.min (n, start0 + 2 * halfWin)
      val start = Int.max (0, stop0 - 2 * halfWin)
      val m = stop0 - start + 1
      val xs = Vector.tabulate (m, fn i => xMin + Real.fromInt (start + i) * dx)
      val ys = Vector.tabulate (m, fn i => Array.sub (vArr, start + i))
      val sp =
        Spline.fit Spline.NotAKnotCubic (xs, ys)
        handle MathError.Error _ =>
          Spline.fit Spline.NaturalCubic (xs, ys)
    in
      (Spline.eval (sp, x0), Spline.deriv (sp, x0), Spline.secondDeriv (sp, x0))
    end

  (* Build sorted unique tau grid from 0.0 to T including critical event taus,
     marking the first rannacherSteps steps with implicit Euler half-steps. *)
  datatype pde_step = PdeStep of {
    tauFrom : real,
    tauTo : real,
    theta : real
  }

  fun buildPdeSchedule (
      tExp : real,
      timeSteps : int,
      rannacherSteps : int,
      eventTaus : real list
    ) : pde_step list =
    let
      val dtBase = tExp / Real.fromInt timeSteps
      val tol = 1.0e~9 * Real.max (1.0, tExp)
      val baseTaus =
        List.tabulate (timeSteps + 1, fn i =>
          if i = timeSteps then tExp else Real.fromInt i * dtBase)
      val validEvents =
        List.filter (fn u => u > tol andalso u < tExp - tol) eventTaus
      val allSorted = sortReals (baseTaus @ validEvents)
      fun dedup ([], acc) = List.rev acc
        | dedup ([x], acc) = List.rev (x :: acc)
        | dedup (x :: (rest as y :: _), acc) =
            if y - x <= tol then dedup (rest, acc)
            else dedup (rest, x :: acc)
      val nodes =
        case dedup (allSorted, []) of
          [] => [0.0, tExp]
        | [_] => [0.0, tExp]
        | xs => xs

      (* Rannacher half-steps: first (rannacherSteps div 2) intervals split in half with theta = 1.0;
         if rannacherSteps is odd, the next interval gets one half-step theta = 1.0 and one theta = 0.5. *)
      fun makeSteps (pts : real list, rannLeft : int, acc : pde_step list) : pde_step list =
        case pts of
          [] => List.rev acc
        | [_] => List.rev acc
        | a :: (rest as b :: _) =>
            if rannLeft >= 2 then
              let
                val mid = 0.5 * (a + b)
                val s1 = PdeStep {tauFrom = a, tauTo = mid, theta = 1.0}
                val s2 = PdeStep {tauFrom = mid, tauTo = b, theta = 1.0}
              in
                makeSteps (rest, rannLeft - 2, s2 :: s1 :: acc)
              end
            else if rannLeft = 1 then
              let
                val mid = 0.5 * (a + b)
                val s1 = PdeStep {tauFrom = a, tauTo = mid, theta = 1.0}
                val s2 = PdeStep {tauFrom = mid, tauTo = b, theta = 0.5}
              in
                makeSteps (rest, 0, s2 :: s1 :: acc)
              end
            else
              makeSteps (rest, 0, PdeStep {tauFrom = a, tauTo = b, theta = 0.5} :: acc)
    in
      makeSteps (nodes, rannacherSteps, [])
    end

  fun computePdeDomain (
      spot : real,
      strike : real,
      vol : real,
      tExp : real,
      stdDevs : real,
      barrierMode : pde_barrier_mode
    ) : real * real =
    let
      val x0 = Math.ln spot
      val xK = Math.ln strike
      val halfW = Real.max (0.25, stdDevs * vol * Math.sqrt (Real.max (1.0e~6, tExp)))
      val loDefault = Real.min (x0, xK) - halfW
      val hiDefault = Real.max (x0, xK) + halfW
      fun lnBarrier (lv : real) : real =
        if Real.isFinite lv andalso lv > 0.0 then Math.ln lv
        else FinanceError.fail (FinanceError.InvalidContract,
               "Pricing.Pde1d: barrier level must be finite and > 0")
    in
      case barrierMode of
        PdeNoBarrier => (loDefault, hiDefault)
      | PdeDiscBarrierOut _ => (loDefault, hiDefault)
      | PdeDiscBarrierIn _ => (loDefault, hiDefault)
      | PdeContDownOut {level, ...} => (lnBarrier level, Real.max (hiDefault, lnBarrier level + halfW))
      | PdeContUpOut {level, ...} => (Real.min (loDefault, lnBarrier level - halfW), lnBarrier level)
      | PdeContDoubleOut {lower, upper, ...} =>
          let
            val lo = lnBarrier lower
            val hi = lnBarrier upper
          in
            if lo < hi then (lo, hi)
            else FinanceError.fail (FinanceError.InvalidContract,
                   "Pricing.Pde1d: double barrier requires lower < upper")
          end
      | PdeContKnockInActiveBdry {isDown, level, ...} =>
          let val lb = lnBarrier level in
            if isDown then (lb, Real.max (hiDefault, lb + halfW))
            else (Real.min (loDefault, lb - halfW), lb)
          end
    end

  (* Core 1D Crank-Nicolson + Rannacher + Thomas/PSOR PDE engine on log-spot x = ln(S).
     Optionally records boundary trajectory or full spatial grids (used for American/Bermudan Knock-In). *)
  fun solvePde1dCore {
      lim : FinanceLimits.t,
      whereName : string,
      cfg : pde_config,
      optionKind : Instrument.call_put,
      spot : real,
      strike : real,
      rate : real,
      divYield : real,
      vol : real,
      expiry : real,
      exerciseMode : pde_exercise_mode,
      barrierMode : pde_barrier_mode,
      dividends : (real * real) list, (* (tauDiv, cashAmount) sorted ascending by tauDiv *)
      fixedDomainOpt : (real * real) option,
      recordMode : pde_record_mode
    } : pde_result * (real * real) list * (real * real vector) list =
    let
      val () = validatePdeConfigWithLimits (lim, whereName, cfg)
      val n = #spaceNodes cfg
      val x0 = Math.ln spot
      val xK = Math.ln strike
      val (xMin, xMax) =
        case fixedDomainOpt of
          SOME dom => dom
        | NONE => computePdeDomain (spot, strike, vol, expiry, #stdDevs cfg, barrierMode)
      val () =
        if xMax <= xMin + 1.0e~12 then
          fail (whereName, "degenerate PDE spatial domain")
        else ()
      val dx = (xMax - xMin) / Real.fromInt n
      val (aL, aC, aU) = spatialStencil (vol, rate, divYield, dx)

      val sGrid = Vector.tabulate (n + 1, fn j => Math.exp (xMin + Real.fromInt j * dx))
      val xGrid = Vector.tabulate (n + 1, fn j => xMin + Real.fromInt j * dx)
      val payoffVec = Vector.tabulate (n + 1, fn j => payoffScalar (optionKind, Vector.sub (sGrid, j), strike))

      val isAmerican =
        case exerciseMode of
          PdeAmerican => true
        | _ => false

      val tauTol = 1.0e~8 * Real.max (1.0, expiry)

      fun findSnapAt (tau : real, snaps : (real * real vector) list) : real vector option =
        case snaps of
          [] => NONE
        | (tSnap, vec) :: rest =>
            if Real.abs (tSnap - tau) <= tauTol then SOME vec
            else findSnapAt (tau, rest)

      fun findPrevSnap (tau : real, snaps : (real * real vector) list) : (real * real vector) option =
        let
          fun go ([], best) = best
            | go ((pair as (tSnap, _)) :: rest, best) =
                if tSnap <= tau + tauTol then go (rest, SOME pair)
                else best
        in
          go (snaps, NONE)
        end

      fun lowerBoundaryVal (tau : real) : real =
        case barrierMode of
          PdeContDownOut {rebate, ...} => rebate * Math.exp (~rate * tau)
        | PdeContDoubleOut {rebate, ...} => rebate * Math.exp (~rate * tau)
        | PdeContKnockInActiveBdry {isDown = true, bdryFn, ...} => bdryFn tau
        | PdeDiscBarrierIn {kind, rebate, snaps, ...} =>
            (case kind of
               Instrument.DownAndIn =>
                 (case findPrevSnap (tau, snaps) of
                    NONE => rebate * Math.exp (~rate * tau)
                  | SOME (tSnap, gridVec) =>
                      let
                        val dtN = Real.max (0.0, tau - tSnap)
                        val s0 = Vector.sub (sGrid, 0)
                        val s1 = Vector.sub (sGrid, 1)
                        val v0 = Vector.sub (gridVec, 0)
                        val v1 = Vector.sub (gridVec, 1)
                        val slope = (v1 - v0) / (s1 - s0)
                        val intercept = v0 - slope * s0
                      in
                        Real.max (0.0, slope * s0 * Math.exp (~divYield * dtN) + intercept * Math.exp (~rate * dtN))
                      end)
             | _ => rebate * Math.exp (~rate * tau))
        | _ =>
            (case optionKind of
               Instrument.Call => 0.0
             | Instrument.Put =>
                 let
                   val sMin = Vector.sub (sGrid, 0)
                   val euro = strike * Math.exp (~rate * tau) - sMin * Math.exp (~divYield * tau)
                 in
                   if isAmerican then Real.max (strike - sMin, euro) else euro
                 end)

      fun upperBoundaryVal (tau : real) : real =
        case barrierMode of
          PdeContUpOut {rebate, ...} => rebate * Math.exp (~rate * tau)
        | PdeContDoubleOut {rebate, ...} => rebate * Math.exp (~rate * tau)
        | PdeContKnockInActiveBdry {isDown = false, bdryFn, ...} => bdryFn tau
        | PdeDiscBarrierIn {kind, rebate, snaps, ...} =>
            (case kind of
               Instrument.UpAndIn =>
                 (case findPrevSnap (tau, snaps) of
                    NONE => rebate * Math.exp (~rate * tau)
                  | SOME (tSnap, gridVec) =>
                      let
                        val dtN = Real.max (0.0, tau - tSnap)
                        val sN1 = Vector.sub (sGrid, n - 1)
                        val sN = Vector.sub (sGrid, n)
                        val vN1 = Vector.sub (gridVec, n - 1)
                        val vN = Vector.sub (gridVec, n)
                        val slope = (vN - vN1) / (sN - sN1)
                        val intercept = vN - slope * sN
                      in
                        Real.max (0.0, slope * sN * Math.exp (~divYield * dtN) + intercept * Math.exp (~rate * dtN))
                      end)
             | _ => rebate * Math.exp (~rate * tau))
        | _ =>
            (case optionKind of
               Instrument.Put => 0.0
             | Instrument.Call =>
                 let
                   val sMax = Vector.sub (sGrid, n)
                   val euro = sMax * Math.exp (~divYield * tau) - strike * Math.exp (~rate * tau)
                 in
                   if isAmerican then Real.max (sMax - strike, euro) else euro
                 end)

      (* Initialize V at tau = 0.0. *)
      val vArr : real Array.array = Array.array (n + 1, 0.0)
      val vPrev : real Array.array = Array.array (n + 1, 0.0)
      val rhsArr : real Array.array = Array.array (n + 1, 0.0)
      val cPrime : real Array.array = Array.array (n + 1, 0.0)
      val dPrime : real Array.array = Array.array (n + 1, 0.0)

      val () =
        case barrierMode of
          PdeContKnockInActiveBdry {rebate, ...} =>
            let
              fun fillReb j =
                if j > n then ()
                else (Array.update (vArr, j, rebate); fillReb (j + 1))
            in
              fillReb 0;
              Array.update (vArr, 0, lowerBoundaryVal 0.0);
              Array.update (vArr, n, upperBoundaryVal 0.0)
            end
        | PdeDiscBarrierIn {rebate, ...} =>
            let
              fun fillReb j =
                if j > n then ()
                else (Array.update (vArr, j, rebate); fillReb (j + 1))
            in
              fillReb 0;
              Array.update (vArr, 0, lowerBoundaryVal 0.0);
              Array.update (vArr, n, upperBoundaryVal 0.0)
            end
        | _ =>
            let
              fun initNode j =
                if j > n then ()
                else
                  let
                    val xj = Vector.sub (xGrid, j)
                    val v0 =
                      if j = 0 then lowerBoundaryVal 0.0
                      else if j = n then upperBoundaryVal 0.0
                      else cellAvgPayoff (optionKind, xj, dx, strike, xK)
                  in
                    Array.update (vArr, j, v0);
                    initNode (j + 1)
                  end
            in
              initNode 0;
              case barrierMode of
                PdeDiscBarrierOut {kind, level, rebate, obsTaus} =>
                  if List.exists (fn u => Real.abs u <= 1.0e~9 * Real.max (1.0, expiry)) obsTaus then
                    let
                      fun applyT0 j =
                        if j > n then ()
                        else
                          (if barrierBreached (kind, level, Vector.sub (sGrid, j)) then
                             Array.update (vArr, j, rebate)
                           else ();
                           applyT0 (j + 1))
                    in
                      applyT0 0
                    end
                  else ()
              | _ => ()
            end

      val eventTaus : real list =
        let
          val divTaus = List.map #1 dividends
          val barTaus =
            case barrierMode of
              PdeDiscBarrierOut {obsTaus, ...} => obsTaus
            | PdeDiscBarrierIn {obsTaus, ...} => obsTaus
            | _ => []
          val exTaus =
            case exerciseMode of
              PdeBermudan ts => ts
            | _ => []
          val recTaus =
            case recordMode of
              PdeRecordGrids ts => ts
            | _ => []
        in
          divTaus @ barTaus @ exTaus @ recTaus
        end

      val steps = buildPdeSchedule (expiry, #timeSteps cfg, #rannacherSteps cfg, eventTaus)
      val psorTol = 1.0e~10 * Real.max (1.0, strike)

      fun copyToPrev () =
        let
          fun go j =
            if j > n then ()
            else (Array.update (vPrev, j, Array.sub (vArr, j)); go (j + 1))
        in
          go 0
        end

      fun applyDividendsAt (tau : real) : unit =
        let
          fun sumDivs ([], acc) = acc
            | sumDivs ((tDiv, cash) :: rest, acc) =
                if Real.abs (tDiv - tau) <= tauTol then sumDivs (rest, acc + cash)
                else sumDivs (rest, acc)
          val totalDiv = sumDivs (dividends, 0.0)
        in
          if totalDiv <= 0.0 then ()
          else
            let
              val yVec = Vector.tabulate (n + 1, fn j => Array.sub (vArr, j))
              val sp =
                Spline.fit Spline.MonotonePchip (xGrid, yVec)
                handle MathError.Error _ =>
                  Spline.fit Spline.NaturalCubic (xGrid, yVec)
              val sMin = Vector.sub (sGrid, 0)
              val vNew : real Array.array = Array.array (n + 1, 0.0)
              fun interpNode j =
                if j > n then ()
                else
                  let
                    val sj = Vector.sub (sGrid, j)
                    val sPost = sj - totalDiv
                    val vInterp =
                      if sPost <= sMin then
                        (case barrierMode of
                           PdeContDownOut {rebate, ...} => rebate * Math.exp (~rate * tau)
                         | PdeContDoubleOut {rebate, ...} => rebate * Math.exp (~rate * tau)
                         | PdeContKnockInActiveBdry {isDown = true, bdryFn, ...} => bdryFn tau
                         | PdeDiscBarrierIn _ => lowerBoundaryVal tau
                         | _ =>
                             (case optionKind of
                                Instrument.Call => 0.0
                              | Instrument.Put =>
                                  let
                                    val sClamped = Real.max (0.0, sPost)
                                    val euro = strike * Math.exp (~rate * tau) - sClamped * Math.exp (~divYield * tau)
                                  in
                                    if isAmerican then Real.max (strike - sClamped, euro) else euro
                                  end))
                      else
                        let
                          val xPost = Math.ln sPost
                        in
                          Real.max (0.0, Spline.eval (sp, xPost))
                        end
                    val vFinal =
                      if isAmerican then Real.max (vInterp, Vector.sub (payoffVec, j))
                      else vInterp
                  in
                    Array.update (vNew, j, vFinal);
                    interpNode (j + 1)
                  end
              val () = interpNode 0
              fun copyBack j =
                if j > n then ()
                else (Array.update (vArr, j, Array.sub (vNew, j)); copyBack (j + 1))
            in
              copyBack 0;
              Array.update (vArr, 0, lowerBoundaryVal tau);
              Array.update (vArr, n, upperBoundaryVal tau)
            end
        end

      fun applyDiscreteBarrierAt (tau : real) : unit =
        case barrierMode of
          PdeDiscBarrierOut {kind, level, rebate, obsTaus} =>
            if List.exists (fn u => Real.abs (u - tau) <= tauTol) obsTaus then
              let
                val rebVal = rebate * Math.exp (~rate * tau)
                fun scan j =
                  if j > n then ()
                  else
                    (if barrierBreached (kind, level, Vector.sub (sGrid, j)) then
                       Array.update (vArr, j, rebVal)
                     else ();
                     scan (j + 1))
              in
                scan 0
              end
            else ()
        | PdeDiscBarrierIn {kind, level, obsTaus, snaps, ...} =>
            if List.exists (fn u => Real.abs (u - tau) <= tauTol) obsTaus then
              (case findSnapAt (tau, snaps) of
                 NONE => ()
               | SOME gridVec =>
                   let
                     fun scan j =
                       if j > n then ()
                       else
                         (if barrierBreached (kind, level, Vector.sub (sGrid, j)) then
                            Array.update (vArr, j, Vector.sub (gridVec, j))
                          else ();
                          scan (j + 1))
                   in
                     scan 0
                   end)
            else ()
        | _ => ()

      fun applyBermudanAt (tau : real) : unit =
        case exerciseMode of
          PdeBermudan ts =>
            if List.exists (fn u => Real.abs (u - tau) <= tauTol) ts then
              let
                fun scan j =
                  if j >= n then ()
                  else
                    let
                      val cur = Array.sub (vArr, j)
                      val pay = Vector.sub (payoffVec, j)
                    in
                      if pay > cur then Array.update (vArr, j, pay) else ();
                      scan (j + 1)
                    end
              in
                scan 1
              end
            else ()
        | _ => ()

      fun thomasStep (lA : real, dA : real, uA : real) : unit =
        let
          val m = n - 1
          (* Forward sweep *)
          val () = Array.update (cPrime, 1, uA / dA)
          val () = Array.update (dPrime, 1, Array.sub (rhsArr, 1) / dA)
          fun fwd j =
            if j > m then ()
            else
              let
                val denom = dA - lA * Array.sub (cPrime, j - 1)
                val cp = if j < m then uA / denom else 0.0
                val dp = (Array.sub (rhsArr, j) - lA * Array.sub (dPrime, j - 1)) / denom
              in
                Array.update (cPrime, j, cp);
                Array.update (dPrime, j, dp);
                fwd (j + 1)
              end
          val () = fwd 2
          (* Back substitution *)
          val () = Array.update (vArr, m, Array.sub (dPrime, m))
          fun bwd j =
            if j < 1 then ()
            else
              let
                val vj = Array.sub (dPrime, j) - Array.sub (cPrime, j) * Array.sub (vArr, j + 1)
              in
                Array.update (vArr, j, vj);
                bwd (j - 1)
              end
        in
          bwd (m - 1)
        end

      fun psorStep (lA : real, dA : real, uA : real) : unit =
        let
          val m = n - 1
          val omega = 1.25
          val invD = 1.0 / dA
          fun initGuess j =
            if j > m then ()
            else
              let
                val pay = Vector.sub (payoffVec, j)
                val cur = Array.sub (vArr, j)
              in
                if pay > cur then Array.update (vArr, j, pay) else ();
                initGuess (j + 1)
              end
          val () = initGuess 1
          fun sweep (j, maxDiff) =
            if j > m then maxDiff
            else
              let
                val oldV = Array.sub (vArr, j)
                val gs = (Array.sub (rhsArr, j) - lA * Array.sub (vArr, j - 1) - uA * Array.sub (vArr, j + 1)) * invD
                val cand = oldV + omega * (gs - oldV)
                val newV = Real.max (Vector.sub (payoffVec, j), cand)
                val diff = Real.abs (newV - oldV)
              in
                Array.update (vArr, j, newV);
                sweep (j + 1, Real.max (maxDiff, diff))
              end
          fun iterLoop k =
            if k >= 500 then ()
            else
              let
                val err = sweep (1, 0.0)
              in
                if err <= psorTol then () else iterLoop (k + 1)
              end
        in
          iterLoop 0
        end

      fun recordVal (
          tau : real,
          ptAcc : (real * real) list,
          gridAcc : (real * real vector) list
        ) : (real * real) list * (real * real vector) list =
        case recordMode of
          PdeRecordNone => (ptAcc, gridAcc)
        | PdeRecordPoint xRec =>
            let
              val (vRec, _, _) = evalGridLocalDerivs (xMin, dx, n, vArr, xRec)
            in
              ((tau, vRec) :: ptAcc, gridAcc)
            end
        | PdeRecordGrids ts =>
            if List.exists (fn u => Real.abs (u - tau) <= tauTol) ts then
              (ptAcc, (tau, Vector.tabulate (n + 1, fn j => Array.sub (vArr, j))) :: gridAcc)
            else (ptAcc, gridAcc)

      val () = applyDividendsAt 0.0
      val () =
        case barrierMode of
          PdeDiscBarrierIn _ => applyDiscreteBarrierAt 0.0
        | _ => ()
      val (recPt0, recGrid0) = recordVal (0.0, [], [])

      fun march (
          [],
          lastDt : real,
          ptAcc : (real * real) list,
          gridAcc : (real * real vector) list
        ) : real * (real * real) list * (real * real vector) list =
            (lastDt, List.rev ptAcc, List.rev gridAcc)
        | march (PdeStep {tauFrom, tauTo, theta} :: rest, _, ptAcc, gridAcc) =
            let
              val dt = tauTo - tauFrom
              val () = copyToPrev ()
              val vLoNew = lowerBoundaryVal tauTo
              val vHiNew = upperBoundaryVal tauTo
              val lA = ~(theta * dt * aL)
              val dA = 1.0 - theta * dt * aC
              val uA = ~(theta * dt * aU)
              val oneMinusTheta = 1.0 - theta
              val rL = oneMinusTheta * dt * aL
              val rC = 1.0 + oneMinusTheta * dt * aC
              val rU = oneMinusTheta * dt * aU
              val m = n - 1
              fun buildRhs j =
                if j > m then ()
                else
                  let
                    val r0 =
                      rL * Array.sub (vPrev, j - 1)
                      + rC * Array.sub (vPrev, j)
                      + rU * Array.sub (vPrev, j + 1)
                    (* PSOR reads Dirichlet vArr[0]/vArr[n] directly during Gauss-Seidel sweeps;
                       only Thomas (European/Bermudan) requires boundary terms folded into rhsArr. *)
                    val r1 = if not isAmerican andalso j = 1 then r0 - lA * vLoNew else r0
                    val r2 = if not isAmerican andalso j = m then r1 - uA * vHiNew else r1
                  in
                    Array.update (rhsArr, j, r2);
                    buildRhs (j + 1)
                  end
              val () = buildRhs 1
              val () = Array.update (vArr, 0, vLoNew)
              val () = Array.update (vArr, n, vHiNew)
              val () =
                if isAmerican then psorStep (lA, dA, uA)
                else thomasStep (lA, dA, uA)
              val () =
                case barrierMode of
                  PdeDiscBarrierIn _ =>
                    (applyDividendsAt tauTo; applyDiscreteBarrierAt tauTo)
                | _ =>
                    (applyDiscreteBarrierAt tauTo; applyDividendsAt tauTo)
              val () = applyBermudanAt tauTo
              val (ptNext, gridNext) = recordVal (tauTo, ptAcc, gridAcc)
            in
              march (rest, dt, ptNext, gridNext)
            end

      val (lastDt, recPts, recGrids) = march (steps, expiry, recPt0, recGrid0)
      val (v0, vx, vxx) = evalGridLocalDerivs (xMin, dx, n, vArr, x0)
      val (vBefore, _, _) = evalGridLocalDerivs (xMin, dx, n, vPrev, x0)
      val px = Real.max (0.0, v0)
      val delta = vx / spot
      val gamma = (vxx - vx) / (spot * spot)
      val thetaPerDay =
        if lastDt <= 1.0e~15 then 0.0
        else (vBefore - v0) / (lastDt * 365.0)
    in
      ({price = px, delta = delta, gamma = gamma, thetaPerDay = thetaPerDay}, recPts, recGrids)
    end

  fun interpTrajectory (pts : (real * real) list) : real -> real =
    let
      val vec = Vector.fromList pts
      val len = Vector.length vec
    in
      fn tau =>
        if len = 0 then 0.0
        else if len = 1 then #2 (Vector.sub (vec, 0))
        else if tau <= #1 (Vector.sub (vec, 0)) then #2 (Vector.sub (vec, 0))
        else if tau >= #1 (Vector.sub (vec, len - 1)) then #2 (Vector.sub (vec, len - 1))
        else
          let
            val i = BinarySearch.partitionPoint (fn j => #1 (Vector.sub (vec, j)) <= tau) (1, len - 1) - 1
            val (t0, v0) = Vector.sub (vec, i)
            val (t1, v1) = Vector.sub (vec, i + 1)
          in
            if t1 - t0 <= 1.0e~15 then v0
            else v0 + (v1 - v0) * ((tau - t0) / (t1 - t0))
          end
    end

  (* High-level 1D PDE entry handling barriers (including Knock-In parity & American/Bermudan Knock-In)
     and expired/already-knocked-out states. *)
  fun solvePde1dOption {
      lim : FinanceLimits.t,
      whereName : string,
      cfg : pde_config,
      optionKind : Instrument.call_put,
      spot : real,
      strike : real,
      rate : real,
      divYield : real,
      vol : real,
      expiry : real,
      exerciseMode : pde_exercise_mode,
      barrier : Instrument.barrier_spec option,
      discBarrierObsTaus : real list option,
      histBarrierHit : bool,
      dividends : (real * real) list,
      fixedDomainOpt : (real * real) option
    } : pde_result =
    let
      val () = validatePdeConfigWithLimits (lim, whereName, cfg)
      val s = checkPos (whereName, "spot", spot)
      val k = checkPos (whereName, "strike", strike)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v = checkPos (whereName, "vol", vol)
      val t = checkNonNeg (whereName, "expiry", expiry)
      val df = Math.exp (~r * t)

      fun rebateResult (reb : real) : pde_result =
        let
          val px = reb * df
          val th = if Real.== (reb, 0.0) then 0.0 else r * px / 365.0
        in
          {price = px, delta = 0.0, gamma = 0.0, thetaPerDay = th}
        end

      fun runCore (exMode, barMode, domOpt, recMode) =
        solvePde1dCore {
          lim = lim,
          whereName = whereName,
          cfg = cfg,
          optionKind = optionKind,
          spot = s,
          strike = k,
          rate = r,
          divYield = q,
          vol = v,
          expiry = t,
          exerciseMode = exMode,
          barrierMode = barMode,
          dividends = dividends,
          fixedDomainOpt = domOpt,
          recordMode = recMode
        }

      fun safeVanillaDom () =
        case fixedDomainOpt of
          SOME (lo, hi) =>
            let val x0 = Math.ln s
            in if lo < x0 andalso x0 < hi then fixedDomainOpt else NONE end
        | NONE => NONE
    in
      if Real.== (t, 0.0) then
        let
          val vanPay = payoffScalar (optionKind, s, k)
          val vanDelta =
            case optionKind of
              Instrument.Call => if s > k then 1.0 else if s < k then 0.0 else 0.5
            | Instrument.Put => if s < k then ~1.0 else if s > k then 0.0 else ~0.5
        in
          case barrier of
            NONE => {price = vanPay, delta = vanDelta, gamma = 0.0, thetaPerDay = 0.0}
          | SOME {kind, level, rebate, observationDates} =>
              let
                val isOut =
                  case kind of
                    Instrument.UpAndOut => true
                  | Instrument.DownAndOut => true
                  | Instrument.DoubleKnockOut _ => true
                  | _ => false
                val hitNow =
                  histBarrierHit
                  orelse (case observationDates of
                            NONE => barrierBreached (kind, level, s)
                          | SOME _ =>
                              (case discBarrierObsTaus of
                                 SOME ts =>
                                   List.exists (fn u => Real.abs u <= 1.0e~12) ts
                                   andalso barrierBreached (kind, level, s)
                               | NONE => false))
              in
                if (isOut andalso hitNow) orelse (not isOut andalso not hitNow) then
                  {price = rebate, delta = 0.0, gamma = 0.0, thetaPerDay = 0.0}
                else
                  {price = vanPay, delta = vanDelta, gamma = 0.0, thetaPerDay = 0.0}
              end
        end
      else
        case barrier of
          NONE =>
            #1 (runCore (exerciseMode, PdeNoBarrier, fixedDomainOpt, PdeRecordNone))
        | SOME {kind, level, rebate, observationDates} =>
            let
              val isOut =
                case kind of
                  Instrument.UpAndOut => true
                | Instrument.DownAndOut => true
                | Instrument.DoubleKnockOut _ => true
                | _ => false
            in
              case observationDates of
                SOME _ =>
                  (* Discrete barrier monitoring *)
                  if histBarrierHit then
                    if isOut then rebateResult rebate
                    else #1 (runCore (exerciseMode, PdeNoBarrier, safeVanillaDom (), PdeRecordNone))
                  else
                    let
                      val obsTaus = case discBarrierObsTaus of SOME ts => ts | NONE => []
                      val startTol = 1.0e~9 * Real.max (1.0, t)
                      val hitAtStart =
                        List.exists (fn u => Real.abs (u - t) <= startTol) obsTaus
                        andalso barrierBreached (kind, level, s)
                      val futObsTaus = List.filter (fn u => u < t - startTol) obsTaus
                    in
                      if hitAtStart then
                        if isOut then rebateResult rebate
                        else #1 (runCore (exerciseMode, PdeNoBarrier, safeVanillaDom (), PdeRecordNone))
                      else if List.null futObsTaus then
                        if isOut then #1 (runCore (exerciseMode, PdeNoBarrier, safeVanillaDom (), PdeRecordNone))
                        else rebateResult rebate
                      else if isOut then
                        #1 (runCore (exerciseMode, PdeDiscBarrierOut {
                          kind = kind, level = level, rebate = rebate, obsTaus = futObsTaus
                        }, fixedDomainOpt, PdeRecordNone))
                      else
                        (case exerciseMode of
                           PdeEuropean =>
                             (* European Discrete Knock-In via exact In-Out parity: V_KI(R) = V_van + R*df - V_KO(R) *)
                             let
                               val koKind =
                                 case kind of
                                   Instrument.UpAndIn => Instrument.UpAndOut
                                 | Instrument.DownAndIn => Instrument.DownAndOut
                                 | _ => kind
                               val rVan = #1 (runCore (PdeEuropean, PdeNoBarrier, fixedDomainOpt, PdeRecordNone))
                               val rKo = #1 (runCore (PdeEuropean, PdeDiscBarrierOut {
                                 kind = koKind, level = level, rebate = rebate, obsTaus = futObsTaus
                               }, fixedDomainOpt, PdeRecordNone))
                               val rebRes = rebateResult rebate
                             in
                               {
                                 price = Real.max (0.0, #price rVan + #price rebRes - #price rKo),
                                 delta = #delta rVan - #delta rKo,
                                 gamma = #gamma rVan - #gamma rKo,
                                 thetaPerDay = #thetaPerDay rVan + #thetaPerDay rebRes - #thetaPerDay rKo
                               }
                             end
                         | _ =>
                             (* American/Bermudan Discrete Knock-In: 2-pass exact PDE (no early exercise before knock-in). *)
                             let
                               val dom =
                                 case fixedDomainOpt of
                                   SOME d => d
                                 | NONE => computePdeDomain (s, k, v, t, #stdDevs cfg, PdeNoBarrier)
                               val (_, _, snaps) = runCore (exerciseMode, PdeNoBarrier, SOME dom, PdeRecordGrids futObsTaus)
                             in
                               #1 (runCore (PdeEuropean, PdeDiscBarrierIn {
                                 kind = kind, level = level, rebate = rebate, obsTaus = futObsTaus, snaps = snaps
                               }, SOME dom, PdeRecordNone))
                             end)
                    end
              | NONE =>
                  (* Continuous barrier monitoring *)
                  if barrierBreached (kind, level, s) then
                    if isOut then rebateResult rebate
                    else #1 (runCore (exerciseMode, PdeNoBarrier, safeVanillaDom (), PdeRecordNone))
                  else
                    (case kind of
                       Instrument.DownAndOut =>
                         #1 (runCore (exerciseMode, PdeContDownOut {level = level, rebate = rebate}, fixedDomainOpt, PdeRecordNone))
                     | Instrument.UpAndOut =>
                         #1 (runCore (exerciseMode, PdeContUpOut {level = level, rebate = rebate}, fixedDomainOpt, PdeRecordNone))
                     | Instrument.DoubleKnockOut upper =>
                         #1 (runCore (exerciseMode, PdeContDoubleOut {lower = level, upper = upper, rebate = rebate}, fixedDomainOpt, PdeRecordNone))
                     | Instrument.DownAndIn =>
                         (case exerciseMode of
                            PdeEuropean =>
                              let
                                val rVan = #1 (runCore (PdeEuropean, PdeNoBarrier, NONE, PdeRecordNone))
                                val rKo = #1 (runCore (PdeEuropean, PdeContDownOut {level = level, rebate = rebate}, fixedDomainOpt, PdeRecordNone))
                                val rebRes = rebateResult rebate
                              in
                                {
                                  price = Real.max (0.0, #price rVan + #price rebRes - #price rKo),
                                  delta = #delta rVan - #delta rKo,
                                  gamma = #gamma rVan - #gamma rKo,
                                  thetaPerDay = #thetaPerDay rVan + #thetaPerDay rebRes - #thetaPerDay rKo
                                }
                              end
                          | _ =>
                              let
                                val xBar = Math.ln level
                                val (_, traj, _) = runCore (exerciseMode, PdeNoBarrier, NONE, PdeRecordPoint xBar)
                                val bdryFn = interpTrajectory traj
                              in
                                #1 (runCore (PdeEuropean, PdeContKnockInActiveBdry {
                                  isDown = true, level = level, rebate = rebate, bdryFn = bdryFn
                                }, fixedDomainOpt, PdeRecordNone))
                              end)
                     | Instrument.UpAndIn =>
                         (case exerciseMode of
                            PdeEuropean =>
                              let
                                val rVan = #1 (runCore (PdeEuropean, PdeNoBarrier, NONE, PdeRecordNone))
                                val rKo = #1 (runCore (PdeEuropean, PdeContUpOut {level = level, rebate = rebate}, fixedDomainOpt, PdeRecordNone))
                                val rebRes = rebateResult rebate
                              in
                                {
                                  price = Real.max (0.0, #price rVan + #price rebRes - #price rKo),
                                  delta = #delta rVan - #delta rKo,
                                  gamma = #gamma rVan - #gamma rKo,
                                  thetaPerDay = #thetaPerDay rVan + #thetaPerDay rebRes - #thetaPerDay rKo
                                }
                              end
                          | _ =>
                              let
                                val xBar = Math.ln level
                                val (_, traj, _) = runCore (exerciseMode, PdeNoBarrier, NONE, PdeRecordPoint xBar)
                                val bdryFn = interpTrajectory traj
                              in
                                #1 (runCore (PdeEuropean, PdeContKnockInActiveBdry {
                                  isDown = false, level = level, rebate = rebate, bdryFn = bdryFn
                                }, fixedDomainOpt, PdeRecordNone))
                              end))
            end
    end

  (* ---- 3. Fixed-Income, Swap, CDS, Swaption, CapFloor & Basket Analytics ---- *)

  fun freqFromTenor (ten : BusinessCalendar.tenor) : int =
    case ten of
      BusinessCalendar.TenorYears _ => 1
    | BusinessCalendar.TenorMonths m =>
        if m > 0 andalso (12 mod m) = 0 then 12 div m else 1
    | BusinessCalendar.ImmQuarterly _ => 4
    | BusinessCalendar.TenorWeeks w => if w > 0 then Int.max (1, 52 div w) else 1
    | BusinessCalendar.TenorDays d => if d > 0 then Int.max (1, 365 div d) else 1
    | BusinessCalendar.Spot _ => 1

  (* Exact continuous risky recovery integral R * notional * int_0^T P(0, u) (-dS(0, u))
     over the union of discount pillars and credit knots. *)
  fun riskyRecoveryIntegral (
      discCurve : YieldCurve.t,
      cc : CreditCurve.t,
      tEnd : real
    ) : real =
    if tEnd <= 0.0 then 0.0
    else
      let
        val discPillars = YieldCurve.pillars discCurve
        val discTimes =
          Vector.tabulate (Vector.length discPillars, fn i =>
            YieldCurve.yearFrac (discCurve, #1 (Vector.sub (discPillars, i))))
        val credKnots = CreditCurve.knots cc
        val credTimes =
          Vector.tabulate (Vector.length credKnots, fn i =>
            YieldCurve.yearFrac (discCurve, #1 (Vector.sub (credKnots, i))))
        val dInner = filterOpenInterval (0.0, tEnd, discTimes, Vector.length discTimes)
        val cInner = filterOpenInterval (0.0, tEnd, credTimes, Vector.length credTimes)
        val inner = mergeSortedTimes (dInner, cInner)
        val pts = 0.0 :: (inner @ [tEnd])
        fun walk (us : real list, acc : real) : real =
          case us of
            [] => acc
          | [_] => acc
          | a :: (rest as b :: _) =>
              let
                val dt = b - a
              in
                if dt <= 1.0e~14 then walk (rest, acc)
                else
                  let
                    val pA = YieldCurve.discountAtTime (discCurve, a)
                    val f =
                      (b * YieldCurve.zeroRateAtTime (discCurve, b)
                       - a * YieldCurve.zeroRateAtTime (discCurve, a)) / dt
                    val mid = 0.5 * (a + b)
                    val lam = CreditCurve.hazardRateAtTime (cc, mid)
                    val sA = CreditCurve.survivalAtTime (cc, a)
                    val k = f + lam
                  in
                    walk (rest, acc + pA * sA * lam * phi1 (k, dt))
                  end
              end
      in
        CreditCurve.recoveryRate cc * walk (pts, 0.0)
      end

  fun bondMetrics ({market, fixings} : {market : Market.t, fixings : Market.fixings}) (inst : Instrument.t) : bond_metrics =
    case inst of
      Instrument.Bond {currency, notional, issueDate, maturityDate, discountCurveId, issuerEntityId, coupon} =>
        let
          val whereName = "bondMetrics"
          val n = checkPos (whereName, "notional", notional)
          val () =
            if CivilDate.compare (maturityDate, issueDate) = LESS then
              fail (whereName, "maturityDate precedes issueDate")
            else ()
          val asOf = Market.asOf market
          val discCurve = Market.yieldCurve (market, discountCurveId)
          val histDefOpt =
            case issuerEntityId of
              NONE => NONE
            | SOME eid =>
                (case Market.lookupDefault (fixings, eid) of
                   SOME (info as {defaultDate, ...}) =>
                     if CivilDate.compare (defaultDate, asOf) = GREATER then NONE
                     else SOME info
                 | NONE => NONE)
        in
          case histDefOpt of
            SOME {defaultDate, realizedRecovery} =>
              let
                val pv =
                  case CivilDate.compare (defaultDate, asOf) of
                    LESS => 0.0
                  | _ => realizedRecovery * n
                val dirtyPct = 100.0 * pv / n
              in
                {
                  cleanPricePct = dirtyPct,
                  dirtyPricePct = dirtyPct,
                  accruedInterestPct = 0.0,
                  npv = Money.money (currency, pv),
                  ytm = 0.0,
                  macaulayDuration = 0.0,
                  modifiedDuration = 0.0,
                  convexity = 0.0,
                  zSpreadBps = 0.0
                }
              end
          | NONE =>
              let
                (* Build list of remaining cashflows (payDate, timeYrs, amount, df) and accruedInterestPct. *)
                fun addCfToList (d : CivilDate.t, amt : real, xs : (CivilDate.t * real) list) : (CivilDate.t * real) list =
                  case xs of
                    [] => [(d, amt)]
                  | (d0, a0) :: rest =>
                      if d0 = d then (d0, a0 + amt) :: rest
                      else (d0, a0) :: addCfToList (d, amt, rest)

                val (rawCfs, accruedPct, freq, redempDate) =
                  case coupon of
                    Instrument.ZeroCouponBond =>
                      if CivilDate.compare (maturityDate, asOf) = LESS then ([], 0.0, 1, maturityDate)
                      else ([(maturityDate, n)], 0.0, 1, maturityDate)
                  | Instrument.FixedCouponBond {couponRate, schedule, dayCount} =>
                      let
                        val cRate = checkFinite (whereName, "couponRate", couponRate)
                        val periods = schedulePeriods (whereName, schedule)
                        val fr = freqFromTenor (#tenor schedule)
                        val rDate =
                          case listLastOpt periods of
                            SOME (_, endD) => endD
                          | NONE => maturityDate
                        val (cfs0, accr0) =
                          List.foldl (fn ((startD, endD), (cfAcc, acAcc)) =>
                            let
                              val acNext =
                                if CivilDate.compare (startD, asOf) = LESS
                                   andalso CivilDate.compare (asOf, endD) = LESS
                                then
                                  100.0 * cRate * safeYearFrac (whereName, dayCount, startD, asOf)
                                else acAcc
                              val cfNext =
                                if CivilDate.compare (endD, asOf) = LESS then cfAcc
                                else
                                  let
                                    val alpha = safeYearFrac (whereName, dayCount, startD, endD)
                                  in
                                    addCfToList (endD, n * cRate * alpha, cfAcc)
                                  end
                            in
                              (cfNext, acNext)
                            end) ([], 0.0) periods
                        val cfsFinal =
                          if CivilDate.compare (rDate, asOf) = LESS then cfs0
                          else addCfToList (rDate, n, cfs0)
                      in
                        (cfsFinal, accr0, fr, rDate)
                      end
                  | Instrument.FloatingRateBond {indexCurveId, indexName, spreadBps, schedule, dayCount} =>
                      let
                        val sp = checkFinite (whereName, "spreadBps", spreadBps) * 1.0e~4
                        val projCurve = Market.yieldCurve (market, indexCurveId)
                        val periods = schedulePeriods (whereName, schedule)
                        val fr = freqFromTenor (#tenor schedule)
                        val rDate =
                          case listLastOpt periods of
                            SOME (_, endD) => endD
                          | NONE => maturityDate
                        val (cfs0, accr0) =
                          List.foldl (fn ((startD, endD), (cfAcc, acAcc)) =>
                            if CivilDate.compare (endD, asOf) = LESS then (cfAcc, acAcc)
                            else
                              let
                                val rateI =
                                  if CivilDate.compare (startD, asOf) = LESS then
                                    Market.requireFixing (fixings, indexName, startD) + sp
                                  else
                                    YieldCurve.forwardRate (projCurve, dayCount, startD, endD) + sp
                                val acNext =
                                  if CivilDate.compare (startD, asOf) = LESS
                                     andalso CivilDate.compare (asOf, endD) = LESS
                                  then
                                    100.0 * rateI * safeYearFrac (whereName, dayCount, startD, asOf)
                                  else acAcc
                                val alpha = safeYearFrac (whereName, dayCount, startD, endD)
                              in
                                (addCfToList (endD, n * rateI * alpha, cfAcc), acNext)
                              end) ([], 0.0) periods
                        val cfsFinal =
                          if CivilDate.compare (rDate, asOf) = LESS then cfs0
                          else addCfToList (rDate, n, cfs0)
                      in
                        (cfsFinal, accr0, fr, rDate)
                      end

                val cfFlows =
                  List.map (fn (d, amt) =>
                    let
                      val t = if d = asOf then 0.0 else YieldCurve.yearFrac (discCurve, d)
                      val df = if d = asOf then 1.0 else YieldCurve.discount (discCurve, d)
                    in
                      (d, t, amt, df)
                    end) rawCfs

                val dirtyPv =
                  case issuerEntityId of
                    NONE =>
                      List.foldl (fn ((_, _, amt, df), acc) => acc + amt * df) 0.0 cfFlows
                  | SOME eid =>
                      let
                        val cc = Market.creditCurve (market, eid)
                        val survPv =
                          List.foldl (fn ((d, _, amt, df), acc) =>
                            acc + amt * df * CreditCurve.survival (cc, d)) 0.0 cfFlows
                        val tMat =
                          if CivilDate.compare (redempDate, asOf) <> GREATER then 0.0
                          else YieldCurve.yearFrac (discCurve, redempDate)
                        val recPv = n * riskyRecoveryIntegral (discCurve, cc, tMat)
                      in
                        survPv + recPv
                      end

                val dirtyPct = 100.0 * dirtyPv / n
                val cleanPct = dirtyPct - accruedPct
              in
                if List.null cfFlows orelse dirtyPv <= 0.0 then
                  {
                    cleanPricePct = cleanPct,
                    dirtyPricePct = dirtyPct,
                    accruedInterestPct = accruedPct,
                    npv = Money.money (currency, dirtyPv),
                    ytm = 0.0,
                    macaulayDuration = 0.0,
                    modifiedDuration = 0.0,
                    convexity = 0.0,
                    zSpreadBps = 0.0
                  }
                else
                  let
                    val hasPositiveTime = List.exists (fn (_, t, _, _) => t > 1.0e~12) cfFlows
                    val m = Real.fromInt freq
                    val (ytmVal, macDur, modDur, convVal, zBpsVal) =
                      if not hasPositiveTime then (0.0, 0.0, 0.0, 0.0, 0.0)
                      else
                        let
                          fun priceAtYtm (y : real) : real =
                            let
                              val base = 1.0 + y / m
                            in
                              List.foldl (fn ((_, t, amt, _), acc) =>
                                acc + amt * Math.pow (base, ~(m * t))) 0.0 cfFlows
                            end

                          fun ytmObj y = priceAtYtm y - dirtyPv
                          val f0 = ytmObj 0.0
                          (* Strictly decreasing in y on (-m, +inf); start at y = 0.0 and bisect on overflow. *)
                          val ySol =
                            if Real.abs f0 <= 1.0e~13 * dirtyPv then 0.0
                            else if f0 > 0.0 then
                              let
                                fun bracketYtmHi (hi : real, steps : int) : real * real =
                                  let val fhi = ytmObj hi
                                  in
                                    if Real.isFinite fhi andalso fhi <= 0.0 then (hi, fhi)
                                    else if steps <= 0 then fail (whereName, "unable to bracket upper YTM")
                                    else bracketYtmHi (2.0 * hi + 0.05, steps - 1)
                                  end
                                val (yHi, fyHi) = bracketYtmHi (0.05, 40)
                              in
                                brentSolve (whereName ^ " (YTM)", ytmObj, 0.0, f0, yHi, fyHi, 1.0e~14, 150)
                              end
                            else
                              let
                                val yMinLimit = ~0.999999 * m
                                fun bisectYtmOverflow (loInf : real, hiFin : real, fHiFin : real, steps : int)
                                    : real * real * real * real =
                                  if steps <= 0 then fail (whereName, "unable to bracket lower YTM")
                                  else
                                    let
                                      val mid = 0.5 * (loInf + hiFin)
                                      val fm = ytmObj mid
                                    in
                                      if not (Real.isFinite fm) then
                                        bisectYtmOverflow (mid, hiFin, fHiFin, steps - 1)
                                      else if fm >= 0.0 then
                                        (mid, fm, hiFin, fHiFin)
                                      else
                                        bisectYtmOverflow (loInf, mid, fm, steps - 1)
                                    end
                                fun bracketYtmLo (lo : real, hiFin : real, fHiFin : real, stepSz : real, steps : int)
                                    : real * real * real * real =
                                  let val flo = ytmObj lo
                                  in
                                    if not (Real.isFinite flo) then
                                      bisectYtmOverflow (lo, hiFin, fHiFin, 80)
                                    else if flo >= 0.0 then
                                      (lo, flo, hiFin, fHiFin)
                                    else if steps <= 0 then
                                      fail (whereName, "unable to bracket lower YTM")
                                    else
                                      let
                                        val nextStep = 2.0 * stepSz
                                        val nextLo =
                                          if lo - nextStep <= yMinLimit then 0.5 * (lo + yMinLimit)
                                          else lo - nextStep
                                      in
                                        bracketYtmLo (nextLo, lo, flo, nextStep, steps - 1)
                                      end
                                  end
                                val initStep = Real.min (0.01, 0.25 * m)
                                val (yLo, fyLo, yHi, fyHi) = bracketYtmLo (~initStep, 0.0, f0, initStep, 40)
                              in
                                brentSolve (whereName ^ " (YTM)", ytmObj, yLo, fyLo, yHi, fyHi, 1.0e~14, 150)
                              end

                          val u = 1.0 + ySol / m
                          val (sumTPv, sumConvPv) =
                            List.foldl (fn ((_, t, amt, _), (a1, a2)) =>
                              let
                                val pvK = amt * Math.pow (u, ~(m * t))
                              in
                                (a1 + t * pvK, a2 + t * (t + 1.0 / m) * pvK)
                              end) (0.0, 0.0) cfFlows
                          val macD = sumTPv / dirtyPv
                          val modD = macD / u
                          val conv = sumConvPv / (dirtyPv * u * u)

                          (* Z-spread solving sum c_k * P(0, t_k) * exp(-z * t_k) = dirtyPv *)
                          val zSol =
                            case issuerEntityId of
                              NONE => 0.0
                            | SOME _ =>
                                let
                                  fun zObj (z : real) : real =
                                    List.foldl (fn ((_, t, amt, df), acc) =>
                                      acc + amt * df * Math.exp (~z * t)) 0.0 cfFlows - dirtyPv
                                  val fZ0 = zObj 0.0
                                in
                                  if Real.abs fZ0 <= 1.0e~13 * dirtyPv then 0.0
                                  else if fZ0 > 0.0 then
                                    let
                                      fun findZHi (hi : real, steps : int) : real * real =
                                        let val fhi = zObj hi
                                        in
                                          if Real.isFinite fhi andalso fhi <= 0.0 then (hi, fhi)
                                          else if steps <= 0 then fail (whereName, "unable to bracket upper Z-spread")
                                          else findZHi (2.0 * hi + 0.05, steps - 1)
                                        end
                                      val (zHi, fzHi) = findZHi (0.05, 40)
                                    in
                                      brentSolve (whereName ^ " (Z-spread)", zObj, 0.0, fZ0, zHi, fzHi, 1.0e~14, 150)
                                    end
                                  else
                                    let
                                      fun bisectZOverflow (loInf : real, hiFin : real, fHiFin : real, steps : int)
                                          : real * real * real * real =
                                        if steps <= 0 then fail (whereName, "unable to bracket lower Z-spread")
                                        else
                                          let
                                            val mid = 0.5 * (loInf + hiFin)
                                            val fm = zObj mid
                                          in
                                            if not (Real.isFinite fm) then
                                              bisectZOverflow (mid, hiFin, fHiFin, steps - 1)
                                            else if fm >= 0.0 then
                                              (mid, fm, hiFin, fHiFin)
                                            else
                                              bisectZOverflow (loInf, mid, fm, steps - 1)
                                          end
                                      fun findZLo (lo : real, hiFin : real, fHiFin : real, stepSz : real, steps : int)
                                          : real * real * real * real =
                                        let val flo = zObj lo
                                        in
                                          if not (Real.isFinite flo) then
                                            bisectZOverflow (lo, hiFin, fHiFin, 80)
                                          else if flo >= 0.0 then
                                            (lo, flo, hiFin, fHiFin)
                                          else if steps <= 0 then
                                            fail (whereName, "unable to bracket lower Z-spread")
                                          else
                                            let val nextStep = 2.0 * stepSz
                                            in findZLo (lo - nextStep, lo, flo, nextStep, steps - 1) end
                                        end
                                      val (zLo, fzLo, zHi, fzHi) = findZLo (~0.01, 0.0, fZ0, 0.01, 40)
                                    in
                                      brentSolve (whereName ^ " (Z-spread)", zObj, zLo, fzLo, zHi, fzHi, 1.0e~14, 150)
                                    end
                                end
                        in
                          (ySol, macD, modD, conv, zSol * 1.0e4)
                        end
                  in
                    {
                      cleanPricePct = cleanPct,
                      dirtyPricePct = dirtyPct,
                      accruedInterestPct = accruedPct,
                      npv = Money.money (currency, dirtyPv),
                      ytm = ytmVal,
                      macaulayDuration = macDur,
                      modifiedDuration = modDur,
                      convexity = convVal,
                      zSpreadBps = zBpsVal
                    }
                  end
              end
        end
    | _ => fail ("bondMetrics", "expected Instrument.Bond")

  fun swapMetrics ({market, fixings} : {market : Market.t, fixings : Market.fixings}) (inst : Instrument.t) : swap_metrics =
    case inst of
      Instrument.InterestRateSwap {
        currency, side, notional, notionalSchedule, fixedRate,
        fixedSchedule, fixedDayCount, floatSchedule, floatDayCount,
        discountCurveId, projectionCurveId, fixingIndexId, floatSpreadBps
      } =>
        let
          val whereName = "swapMetrics"
          val n0 = checkPos (whereName, "notional", notional)
          val fRate = checkFinite (whereName, "fixedRate", fixedRate)
          val spread = checkFinite (whereName, "floatSpreadBps", floatSpreadBps) * 1.0e~4
          val asOf = Market.asOf market
          val discCurve = Market.yieldCurve (market, discountCurveId)
          val projCurve = Market.yieldCurve (market, projectionCurveId)
          val fixedPeriods = schedulePeriods (whereName, fixedSchedule)
          val floatPeriods = schedulePeriods (whereName, floatSchedule)

          val annuity =
            List.foldl (fn ((startD, endD), acc) =>
              if CivilDate.compare (endD, asOf) = LESS then acc
              else
                let
                  val alpha = safeYearFrac (whereName, fixedDayCount, startD, endD)
                  val n = lookupNotional (n0, notionalSchedule, startD)
                  val df = YieldCurve.discount (discCurve, endD)
                in
                  acc + n * alpha * df
                end) 0.0 fixedPeriods

          val fixedLegPv = fRate * annuity

          val floatLegPv =
            List.foldl (fn ((startD, endD), acc) =>
              if CivilDate.compare (endD, asOf) = LESS then acc
              else
                let
                  val alpha = safeYearFrac (whereName, floatDayCount, startD, endD)
                  val n = lookupNotional (n0, notionalSchedule, startD)
                  val df = YieldCurve.discount (discCurve, endD)
                  val rFlt =
                    if CivilDate.compare (startD, asOf) = LESS then
                      Market.requireFixing (fixings, fixingIndexId, startD)
                    else
                      YieldCurve.forwardRate (projCurve, floatDayCount, startD, endD)
                in
                  acc + n * (rFlt + spread) * alpha * df
                end) 0.0 floatPeriods

          val parRate =
            if Real.abs annuity <= 1.0e~30 then 0.0
            else floatLegPv / annuity

          val npvVal =
            case side of
              Instrument.PayFixed => floatLegPv - fixedLegPv
            | Instrument.ReceiveFixed => fixedLegPv - floatLegPv
        in
          {
            npv = Money.money (currency, npvVal),
            parRate = parRate,
            annuity = annuity,
            fixedLegPv = fixedLegPv,
            floatLegPv = floatLegPv
          }
        end
    | _ => fail ("swapMetrics", "expected Instrument.InterestRateSwap")

  fun cdsMetrics ({market, fixings} : {market : Market.t, fixings : Market.fixings}) (inst : Instrument.t) : cds_metrics =
    case inst of
      Instrument.CreditDefaultSwap {
        referenceEntityId, currency, side, notional, runningCouponBps,
        schedule, dayCount, discountCurveId, upfrontAmount, upfrontDate, accruedOnDefault
      } =>
        let
          val whereName = "cdsMetrics"
          val n = checkPos (whereName, "notional", notional)
          val runBps = checkNonNeg (whereName, "runningCouponBps", runningCouponBps)
          val runSpread = runBps * 1.0e~4
          val upf = checkFinite (whereName, "upfrontAmount", upfrontAmount)
          val asOf = Market.asOf market
          val discCurve = Market.yieldCurve (market, discountCurveId)
          val periods = schedulePeriods (whereName, schedule)
          val histDefOpt =
            case Market.lookupDefault (fixings, referenceEntityId) of
              SOME (info as {defaultDate, ...}) =>
                if CivilDate.compare (defaultDate, asOf) = GREATER then NONE
                else SOME info
            | NONE => NONE
        in
          case histDefOpt of
            SOME {defaultDate, realizedRecovery} =>
              let
                val protPv =
                  case CivilDate.compare (defaultDate, asOf) of
                    LESS => 0.0
                  | _ => (1.0 - realizedRecovery) * n
                val signedVal =
                  case side of
                    Instrument.ProtectionBuyer => protPv
                  | Instrument.ProtectionSeller => ~protPv
              in
                {
                  npv = Money.money (currency, signedVal),
                  cleanNpv = signedVal,
                  parSpreadBps = 0.0,
                  rpv01 = 0.0,
                  protectionLegPv = protPv,
                  premiumLegPv = 0.0,
                  accruedPremium = 0.0
                }
              end
          | NONE =>
              let
                val cc = Market.creditCurve (market, referenceEntityId)
                val lgd = 1.0 - CreditCurve.recoveryRate cc

                val discPillars = YieldCurve.pillars discCurve
                val discTimes =
                  Vector.tabulate (Vector.length discPillars, fn i =>
                    YieldCurve.yearFrac (discCurve, #1 (Vector.sub (discPillars, i))))
                val discLen = Vector.length discTimes

                val credKnots = CreditCurve.knots cc
                val credTimes =
                  Vector.tabulate (Vector.length credKnots, fn i =>
                    YieldCurve.yearFrac (discCurve, #1 (Vector.sub (credKnots, i))))
                val credLen = Vector.length credTimes

                fun evalPeriod ((startD, endD), (protAcc, annAcc, alphaAccrAcc)) =
                  if CivilDate.compare (endD, asOf) = LESS then
                    (protAcc, annAcc, alphaAccrAcc)
                  else
                    let
                      val tEnd = if endD = asOf then 0.0 else YieldCurve.yearFrac (discCurve, endD)
                      val tau = safeYearFrac (whereName, dayCount, startD, endD)
                      val (tIntStart, alphaAccrPeriod) =
                        if CivilDate.compare (startD, asOf) = LESS then
                          (0.0, safeYearFrac (whereName, dayCount, startD, asOf))
                        else if startD = asOf then
                          (0.0, 0.0)
                        else
                          (YieldCurve.yearFrac (discCurve, startD), 0.0)
                      val span = tEnd - tIntStart
                      val slope = if span <= 1.0e~14 then 0.0 else (tau - alphaAccrPeriod) / span

                      val dInner = filterOpenInterval (tIntStart, tEnd, discTimes, discLen)
                      val cInner = filterOpenInterval (tIntStart, tEnd, credTimes, credLen)
                      val inner = mergeSortedTimes (dInner, cInner)
                      val pts = tIntStart :: (inner @ [tEnd])

                      fun walkSubs (us : real list, pSum : real, aSum : real) : real * real =
                        case us of
                          [] => (pSum, aSum)
                        | [_] => (pSum, aSum)
                        | a :: (rest as b :: _) =>
                            let
                              val dt = b - a
                            in
                              if dt <= 1.0e~14 then walkSubs (rest, pSum, aSum)
                              else
                                let
                                  val pA = YieldCurve.discountAtTime (discCurve, a)
                                  val f =
                                    (b * YieldCurve.zeroRateAtTime (discCurve, b)
                                     - a * YieldCurve.zeroRateAtTime (discCurve, a)) / dt
                                  val mid = 0.5 * (a + b)
                                  val lam = CreditCurve.hazardRateAtTime (cc, mid)
                                  val sA = CreditCurve.survivalAtTime (cc, a)
                                  val k = f + lam
                                  val i1 = phi1 (k, dt)
                                  val base = pA * sA * lam
                                  val protSub = lgd * base * i1
                                  val accrUnitSub =
                                    if accruedOnDefault then
                                      let
                                        val i2 = phi2 (k, dt)
                                        val accrAtA = alphaAccrPeriod + slope * (a - tIntStart)
                                      in
                                        base * (accrAtA * i1 + slope * i2)
                                      end
                                    else 0.0
                                in
                                  walkSubs (rest, pSum + protSub, aSum + accrUnitSub)
                                end
                            end

                      val (protP, accrUnitP) =
                        if span <= 1.0e~14 then (0.0, 0.0)
                        else walkSubs (pts, 0.0, 0.0)
                      val pEnd = YieldCurve.discountAtTime (discCurve, tEnd)
                      val sEnd = CreditCurve.survivalAtTime (cc, tEnd)
                      val schedUnit = tau * pEnd * sEnd
                      val nextAlphaAccr =
                        if CivilDate.compare (startD, asOf) = LESS andalso CivilDate.compare (asOf, endD) = LESS then
                          alphaAccrPeriod
                        else alphaAccrAcc
                    in
                      (protAcc + protP, annAcc + schedUnit + accrUnitP, nextAlphaAccr)
                    end

                val (protUnit, dirtyUnitAnnuity, alphaAccr) =
                  List.foldl evalPeriod (0.0, 0.0, 0.0) periods

                val protectionLegPv = n * protUnit
                val accruedPremium = n * runSpread * alphaAccr
                val premiumLegPv = n * runSpread * dirtyUnitAnnuity
                val cleanUnitAnnuity = Real.max (0.0, dirtyUnitAnnuity - alphaAccr)
                val rpv01 = n * 1.0e~4 * cleanUnitAnnuity
                val parSpreadBps =
                  if cleanUnitAnnuity <= 1.0e~30 then 0.0
                  else (protUnit / cleanUnitAnnuity) * 1.0e4

                val upfrontPv =
                  if Real.== (upf, 0.0) then 0.0
                  else
                    let
                      val uDate = case upfrontDate of SOME d => d | NONE => asOf
                    in
                      if CivilDate.compare (uDate, asOf) = LESS then 0.0
                      else upf * YieldCurve.discount (discCurve, uDate)
                    end

                val buyerDirtyNpv = protectionLegPv - premiumLegPv - upfrontPv
                val buyerCleanNpv = buyerDirtyNpv + accruedPremium
                val (signedDirty, signedClean) =
                  case side of
                    Instrument.ProtectionBuyer => (buyerDirtyNpv, buyerCleanNpv)
                  | Instrument.ProtectionSeller => (~buyerDirtyNpv, ~buyerCleanNpv)
              in
                {
                  npv = Money.money (currency, signedDirty),
                  cleanNpv = signedClean,
                  parSpreadBps = parSpreadBps,
                  rpv01 = rpv01,
                  protectionLegPv = protectionLegPv,
                  premiumLegPv = premiumLegPv,
                  accruedPremium = accruedPremium
                }
              end
        end
    | _ => fail ("cdsMetrics", "expected Instrument.CreditDefaultSwap")

  (* ---- 4. Instrument Analytical Helpers ---- *)

  val partitionPastFuture = FinanceUtil.partitionPastFuture

  fun checkHistoricalBarrierHit (
      fixings : Market.fixings,
      fixingIdx : string,
      kind : Instrument.barrier_kind,
      level : real,
      pastDates : CivilDate.t list
    ) : bool =
    let
      fun loop [] = false
        | loop (d :: rest) =
            let val v = Market.requireFixing (fixings, fixingIdx, d)
            in if barrierBreached (kind, level, v) then true else loop rest end
    in
      loop pastDates
    end

  fun resolveFxVolForPair (market : Market.t, bCcy : Money.currency, qCcy : Money.currency, expiryDate : CivilDate.t) : real =
    let
      val bCode = Money.currencyCode bCcy
      val qCode = Money.currencyCode qCcy
      val cands = FinanceUtil.fxVolCandidates (bCode, qCode)
      fun tryList [] = 0.10
        | tryList ((sid, isInv) :: rest) =
            (case tryOpt (fn () => Market.volSurface (market, sid)) of
               SOME surf =>
                 (case VolSurface.quoteType surf of
                    VolSurface.LognormalBlack =>
                      let
                        val (bc, qc) = if isInv then (qCcy, bCcy) else (bCcy, qCcy)
                        val fwd = Market.fxForward (market, bc, qc, expiryDate)
                      in
                        VolSurface.impliedVolBlackAtDate surf {expiryDate = expiryDate, forward = fwd, strike = fwd}
                        handle FinanceError.Error _ => 0.10
                      end
                  | VolSurface.NormalBachelier => tryList rest)
             | NONE => tryList rest)
    in
      tryList cands
    end

  (* Kemna-Vorst (1990) exact discrete-monitoring Geometric Asian option pricer. *)
  fun priceGeometricAsian {
      market : Market.t,
      fixings : Market.fixings,
      ticker : string,
      optionKind : Instrument.call_put,
      contracts : real,
      strike : real,
      expiryDate : CivilDate.t,
      settlementDate : CivilDate.t,
      obsDates : CivilDate.t vector
    } : Money.currency * real =
    let
      val whereName = "priceGeometricAsian"
      val eq = Market.equity (market, ticker)
      val ccy = #currency eq
      val asOf = Market.asOf market
      val nTotal = Vector.length obsDates
      val () =
        if nTotal = 0 then fail (whereName, "Asian observation dates must be non-empty")
        else
          let
            fun checkAsc i =
              if i >= nTotal then ()
              else
                let val d = Vector.sub (obsDates, i) in
                  if CivilDate.compare (d, expiryDate) = GREATER then
                    fail (whereName, "Asian observation date exceeds expiryDate")
                  else if i > 0 andalso CivilDate.compare (Vector.sub (obsDates, i - 1), d) <> LESS then
                    fail (whereName, "Asian observation dates must be strictly increasing")
                  else checkAsc (i + 1)
                end
          in
            checkAsc 0
          end
    in
      if CivilDate.compare (expiryDate, asOf) = LESS then
        (ccy, 0.0)
      else
        let
          val disc = Market.yieldCurve (market, #discountCurveId eq)
          val surf = Market.volSurface (market, #volSurfaceId eq)
          val pSettle = if settlementDate = asOf then 1.0 else YieldCurve.discount (disc, settlementDate)
          val (pastDates, futureDates) = partitionPastFuture (asOf, obsDates)
          val pastLogSum =
            List.foldl (fn (d, acc) =>
              let val v = checkPos (whereName, "historical fixing", Market.requireFixing (fixings, ticker, d))
              in acc + Math.ln v end) 0.0 pastDates
          val nTotalR = Real.fromInt nTotal
          val kFut = List.length futureDates
        in
          if kFut = 0 then
            let
              val gFixed = Math.exp (pastLogSum / nTotalR)
              val pay = payoffScalar (optionKind, gFixed, strike)
            in
              (ccy, contracts * pSettle * pay)
            end
          else
            let
              val tExp = if expiryDate = asOf then 0.0 else YieldCurve.yearFrac (disc, expiryDate)
              val pExp = if expiryDate = asOf then 1.0 else YieldCurve.discount (disc, expiryDate)
              val fwdExp = Market.equityForward (market, ticker, expiryDate)
              val rEff = if tExp <= 0.0 then 0.0 else ~(Math.ln pExp) / tExp
              val qEff =
                if tExp <= 0.0 then #dividendYield eq
                else rEff - Math.ln (fwdExp / #spot eq) / tExp
              val vol =
                if tExp <= 0.0 then 0.0
                else VolSurface.impliedVolBlackAtDate surf {expiryDate = expiryDate, forward = fwdExp, strike = fwdExp}
              val futTimes =
                List.map (fn d => if d = asOf then 0.0 else YieldCurve.yearFrac (disc, d)) futureDates
              fun sumWeighted (ts : real list, idx : int, sumT : real, sumW : real) : real * real =
                case ts of
                  [] => (sumT, sumW)
                | ti :: rest =>
                    let
                      val weight = Real.fromInt (2 * (kFut - idx) - 1)
                    in
                      sumWeighted (rest, idx + 1, sumT + ti, sumW + weight * ti)
                    end
              val (sumT, sumCov) = sumWeighted (futTimes, 0, 0.0, 0.0)
              val drift = rEff - qEff - 0.5 * vol * vol
              val muG = (pastLogSum + Real.fromInt kFut * Math.ln (#spot eq) + drift * sumT) / nTotalR
              val varG = (vol * vol / (nTotalR * nTotalR)) * sumCov
              val fwdG = Math.exp (muG + 0.5 * varG)
            in
              if varG <= 1.0e~28 orelse tExp <= 0.0 then
                (ccy, contracts * pSettle * payoffScalar (optionKind, fwdG, strike))
              else
                let
                  val sigG = Math.sqrt (varG / tExp)
                  val b76 = black76 {
                    optionKind = optionKind,
                    forward = fwdG,
                    strike = strike,
                    discountFactor = contracts * pSettle,
                    vol = sigG,
                    expiry = tExp
                  }
                in
                  (ccy, #price b76)
                end
            end
        end
    end

  (* Levy (1992) moment-matched lognormal analytical basket option pricer. *)
  fun priceLevyBasket {
      market : Market.t,
      tickers : string vector,
      weights : real vector,
      optionKind : Instrument.call_put,
      currency : Money.currency,
      notional : real,
      strike : real,
      expiryDate : CivilDate.t,
      settlementDate : CivilDate.t
    } : real =
    let
      val whereName = "priceLevyBasket"
      val d = Vector.length tickers
      val () =
        if d = 0 orelse Vector.length weights <> d then
          fail (whereName, "tickers and weights must be non-empty and equal length")
        else if strike <= 0.0 then
          fail (whereName, "Levy (1992) approximation requires strictly positive strike")
        else ()
      val () =
        Vector.app (fn w =>
          if not (Real.isFinite w) orelse w < 0.0 then
            fail (whereName, "Levy (1992) approximation requires non-negative basket weights")
          else ()) weights
      val asOf = Market.asOf market
    in
      if CivilDate.compare (expiryDate, asOf) = LESS then 0.0
      else
        let
          val disc = Market.discountCurveForCurrency (market, currency)
          val pSettle = if settlementDate = asOf then 1.0 else YieldCurve.discount (disc, settlementDate)
        in
          if expiryDate = asOf then
            let
              fun sumSpot (i, acc) =
                if i >= d then acc
                else
                  let
                    val eq = Market.equity (market, Vector.sub (tickers, i))
                  in
                    sumSpot (i + 1, acc + Vector.sub (weights, i) * #spot eq)
                  end
            in
              notional * pSettle * payoffScalar (optionKind, sumSpot (0, 0.0), strike)
            end
          else
            let
              val tExp = YieldCurve.yearFrac (disc, expiryDate)
              val cm = Market.correlations market
              val assetInfo = Vector.tabulate (d, fn i =>
                let
                  val tkr = Vector.sub (tickers, i)
                  val w = Vector.sub (weights, i)
                  val eq = Market.equity (market, tkr)
                  val fwdRaw = Market.equityForward (market, tkr, expiryDate)
                  val surf = Market.volSurface (market, #volSurfaceId eq)
                  val volI = VolSurface.impliedVolBlackAtDate surf {
                    expiryDate = expiryDate, forward = fwdRaw, strike = fwdRaw
                  }
                  val fwdAdj =
                    if #currency eq = currency then fwdRaw
                    else
                      let
                        val fxName = "FX:" ^ Money.currencyCode (#currency eq) ^ "/" ^ Money.currencyCode currency
                        val rhoEqFx = Market.correlationOf (cm, "EQ:" ^ tkr, fxName)
                        val sigFx = resolveFxVolForPair (market, #currency eq, currency, expiryDate)
                      in
                        fwdRaw * Math.exp (~(rhoEqFx * volI * sigFx * tExp))
                      end
                in
                  (tkr, w * fwdAdj, volI)
                end)
              val m1 = Vector.foldl (fn ((_, wf, _), acc) => acc + wf) 0.0 assetInfo
              val () =
                if m1 <= 0.0 then
                  fail (whereName, "basket forward M1 must be strictly positive")
                else ()
              fun calcM2 (i, j, acc) =
                if i >= d then acc
                else if j >= d then calcM2 (i + 1, 0, acc)
                else
                  let
                    val (tI, wfI, sI) = Vector.sub (assetInfo, i)
                    val (tJ, wfJ, sJ) = Vector.sub (assetInfo, j)
                    val rho = if i = j then 1.0 else Market.correlationOf (cm, "EQ:" ^ tI, "EQ:" ^ tJ)
                    val term = wfI * wfJ * Math.exp (rho * sI * sJ * tExp)
                  in
                    calcM2 (i, j + 1, acc + term)
                  end
              val m2 = calcM2 (0, 0, 0.0)
              val ratio = m2 / (m1 * m1)
            in
              if ratio <= 1.0 + 1.0e~15 then
                notional * pSettle * payoffScalar (optionKind, m1, strike)
              else
                let
                  val sigBasket = Math.sqrt (Math.ln ratio / tExp)
                in
                  #price (black76 {
                    optionKind = optionKind,
                    forward = m1,
                    strike = strike,
                    discountFactor = notional * pSettle,
                    vol = sigBasket,
                    expiry = tExp
                  })
                end
            end
        end
    end

  fun priceSwaptionAnalytical (market : Market.t) ({
      optionSide, expiryDate, volSurfaceId, volQuoteType, underlyingSwap
    } : {
      optionSide : Instrument.pay_receive,
      expiryDate : CivilDate.t,
      volSurfaceId : string,
      volQuoteType : VolSurface.vol_quote_type,
      underlyingSwap : Instrument.swaption_swap
    }) : Money.currency * real =
    let
      val whereName = "priceSwaptionAnalytical"
      val ccy = #currency underlyingSwap
      val n = checkPos (whereName, "notional", #notional underlyingSwap)
      val strikeRate = checkFinite (whereName, "strikeRate", #strikeRate underlyingSwap)
      val asOf = Market.asOf market
    in
      if CivilDate.compare (expiryDate, asOf) = LESS then
        (ccy, 0.0)
      else
        let
          val discCurve = Market.yieldCurve (market, #discountCurveId underlyingSwap)
          val projCurve = Market.yieldCurve (market, #projectionCurveId underlyingSwap)
          val surf = Market.volSurface (market, volSurfaceId)
          val fixedPeriods = schedulePeriods (whereName, #fixedSchedule underlyingSwap)
          val floatPeriods = schedulePeriods (whereName, #floatSchedule underlyingSwap)
          val fixedDc = #fixedDayCount underlyingSwap
          val floatDc = #floatDayCount underlyingSwap

          val annuity =
            List.foldl (fn ((startD, endD), acc) =>
              if CivilDate.compare (endD, expiryDate) <> GREATER then acc
              else
                let
                  val alpha = safeYearFrac (whereName, fixedDc, startD, endD)
                in
                  acc + n * alpha * YieldCurve.discount (discCurve, endD)
                end) 0.0 fixedPeriods

          val floatPv =
            List.foldl (fn ((startD, endD), acc) =>
              if CivilDate.compare (endD, expiryDate) <> GREATER then acc
              else
                let
                  val () =
                    if CivilDate.compare (startD, asOf) = LESS then
                      fail (whereName, "underlying swap float period starts before asOf")
                    else ()
                  val obsD = CivilDate.max (startD, expiryDate)
                  val alpha = safeYearFrac (whereName, floatDc, startD, endD)
                  val fwd = YieldCurve.forwardRate (projCurve, floatDc, obsD, endD)
                in
                  acc + n * alpha * fwd * YieldCurve.discount (discCurve, endD)
                end) 0.0 floatPeriods
        in
          if annuity <= 1.0e~30 then (ccy, 0.0)
          else
            let
              val fwdSwapRate = floatPv / annuity
              val optKind =
                case optionSide of
                  Instrument.PayFixed => Instrument.Call
                | Instrument.ReceiveFixed => Instrument.Put
              val tExp =
                if expiryDate = asOf then 0.0
                else safeYearFrac (whereName, VolSurface.dayCount surf, asOf, expiryDate)
            in
              if tExp <= 0.0 then
                (ccy, annuity * payoffScalar (optKind, fwdSwapRate, strikeRate))
              else
                case volQuoteType of
                  VolSurface.LognormalBlack =>
                    let
                      val () =
                        if fwdSwapRate <= 0.0 orelse strikeRate <= 0.0 then
                          fail (whereName, "LognormalBlack swaption requires positive forward swap rate and strike")
                        else ()
                      val vol = VolSurface.impliedVolBlack surf {
                        expiry = tExp, forward = fwdSwapRate, strike = strikeRate
                      }
                    in
                      (ccy, #price (black76 {
                        optionKind = optKind,
                        forward = fwdSwapRate,
                        strike = strikeRate,
                        discountFactor = annuity,
                        vol = vol,
                        expiry = tExp
                      }))
                    end
                | VolSurface.NormalBachelier =>
                    let
                      val nVol = VolSurface.impliedVolNormal surf {
                        expiry = tExp, forward = fwdSwapRate, strike = strikeRate
                      }
                    in
                      (ccy, #price (bachelier {
                        optionKind = optKind,
                        forward = fwdSwapRate,
                        strike = strikeRate,
                        discountFactor = annuity,
                        normalVol = nVol,
                        expiry = tExp
                      }))
                    end
            end
        end
    end

  fun priceCapFloorAnalytical (market : Market.t, fixings : Market.fixings) ({
      currency, kind, notional, strikeRate, schedule, dayCount,
      discountCurveId, projectionCurveId, volSurfaceId, volQuoteType, fixingIndexId
    } : {
      currency : Money.currency,
      kind : Instrument.cap_floor_kind,
      notional : real,
      strikeRate : real,
      schedule : BusinessCalendar.schedule_spec,
      dayCount : BusinessCalendar.day_count,
      discountCurveId : string,
      projectionCurveId : string,
      volSurfaceId : string,
      volQuoteType : VolSurface.vol_quote_type,
      fixingIndexId : string
    }) : real =
    let
      val whereName = "priceCapFloorAnalytical"
      val n = checkPos (whereName, "notional", notional)
      val kRate = checkFinite (whereName, "strikeRate", strikeRate)
      val asOf = Market.asOf market
      val discCurve = Market.yieldCurve (market, discountCurveId)
      val projCurve = Market.yieldCurve (market, projectionCurveId)
      val surf = Market.volSurface (market, volSurfaceId)
      val periods = schedulePeriods (whereName, schedule)
      val optKind =
        case kind of
          Instrument.Cap => Instrument.Call
        | Instrument.Floor => Instrument.Put
      val volDc = VolSurface.dayCount surf
    in
      List.foldl (fn ((startD, endD), acc) =>
        if CivilDate.compare (endD, asOf) = LESS then acc
        else
          let
            val alpha = safeYearFrac (whereName, dayCount, startD, endD)
            val dfPay = YieldCurve.discount (discCurve, endD)
            val cfPv =
              if CivilDate.compare (startD, asOf) = LESS then
                let
                  val rFix = Market.requireFixing (fixings, fixingIndexId, startD)
                in
                  n * alpha * dfPay * payoffScalar (optKind, rFix, kRate)
                end
              else
                let
                  val fwd = YieldCurve.forwardRate (projCurve, dayCount, startD, endD)
                  val tReset =
                    if startD = asOf then 0.0
                    else safeYearFrac (whereName, volDc, asOf, startD)
                in
                  if tReset <= 0.0 then
                    n * alpha * dfPay * payoffScalar (optKind, fwd, kRate)
                  else
                    let
                      val dfScaled = n * alpha * dfPay
                    in
                      case volQuoteType of
                        VolSurface.LognormalBlack =>
                          let
                            val () =
                              if fwd <= 0.0 orelse kRate <= 0.0 then
                                fail (whereName, "LognormalBlack caplet requires positive forward rate and strike")
                              else ()
                            val vol = VolSurface.impliedVolBlack surf {
                              expiry = tReset, forward = fwd, strike = kRate
                            }
                          in
                            #price (black76 {
                              optionKind = optKind,
                              forward = fwd,
                              strike = kRate,
                              discountFactor = dfScaled,
                              vol = vol,
                              expiry = tReset
                            })
                          end
                      | VolSurface.NormalBachelier =>
                          let
                            val nVol = VolSurface.impliedVolNormal surf {
                              expiry = tReset, forward = fwd, strike = kRate
                            }
                          in
                            #price (bachelier {
                              optionKind = optKind,
                              forward = fwd,
                              strike = kRate,
                              discountFactor = dfScaled,
                              normalVol = nVol,
                              expiry = tReset
                            })
                          end
                    end
                end
          in
            acc + cfPv
          end) 0.0 periods
    end

  (* ---- 5. Option Context Extraction for Analytical, Heston, PDE & Greeks ---- *)

  type single_option_ctx = {
    isFx : bool,
    nativeCcy : Money.currency,
    optionKind : Instrument.call_put,
    exercise : Instrument.exercise_style,
    barrier : Instrument.barrier_spec option,
    asian : (Instrument.asian_kind * CivilDate.t vector) option,
    scaleAmt : real,
    settleAdj : real,
    expired : bool,
    spot : real,
    escrowSpot : real,
    strike : real,
    rate : real,
    divYield : real,
    vol : real,
    expiry : real,
    exerciseMode : pde_exercise_mode,
    discBarrierObsTaus : real list option,
    histBarrierHit : bool,
    dividends : (real * real) list
  }

  fun extractSingleOptionCtx (
      whereName : string,
      market : Market.t,
      fixings : Market.fixings,
      inst : Instrument.t
    ) : single_option_ctx =
    let
      val asOf = Market.asOf market

      fun buildBarrierInfo (
          dc : BusinessCalendar.day_count,
          tExp : real,
          fixingIdx : string,
          bOpt : Instrument.barrier_spec option
        ) : real list option * bool =
        case bOpt of
          NONE => (NONE, false)
        | SOME {kind, level, observationDates, ...} =>
            (case observationDates of
               NONE => (NONE, false)
             | SOME obsVec =>
                 let
                   val (pastDates, futDates) = partitionPastFuture (asOf, obsVec)
                   val hit = checkHistoricalBarrierHit (fixings, fixingIdx, kind, level, pastDates)
                   val taus =
                     List.map (fn d =>
                       let val td = if d = asOf then 0.0 else safeYearFrac (whereName, dc, asOf, d)
                       in Real.max (0.0, tExp - td) end) futDates
                 in
                   (SOME taus, hit)
                 end)

      fun buildExMode (dc : BusinessCalendar.day_count, tExp : real, ex : Instrument.exercise_style) : pde_exercise_mode =
        case ex of
          Instrument.EuropeanExercise => PdeEuropean
        | Instrument.AmericanExercise _ => PdeAmerican
        | Instrument.BermudanExercise dates =>
            let
              val (_, futDates) = partitionPastFuture (asOf, dates)
              val taus =
                List.map (fn d =>
                  let val td = if d = asOf then 0.0 else safeYearFrac (whereName, dc, asOf, d)
                  in Real.max (0.0, tExp - td) end) futDates
            in
              PdeBermudan taus
            end
    in
      case inst of
        Instrument.FxOption {
          baseCcy, quoteCcy, volSurfaceId, optionKind, exercise, barrier,
          notionalBase, strike, expiryDate, deliveryDate
        } =>
          let
            val () =
              if baseCcy = quoteCcy then fail (whereName, "FxOption baseCcy and quoteCcy must differ")
              else if CivilDate.compare (deliveryDate, expiryDate) = LESS then
                fail (whereName, "FxOption deliveryDate precedes expiryDate")
              else ()
            val nBase = checkPos (whereName, "notionalBase", notionalBase)
            val k = checkPos (whereName, "strike", strike)
            val spot = Market.fxSpot (market, baseCcy, quoteCcy)
            val fixingIdx = Money.currencyCode baseCcy ^ "/" ^ Money.currencyCode quoteCcy
          in
            if CivilDate.compare (expiryDate, asOf) = LESS then
              {
                isFx = true, nativeCcy = quoteCcy, optionKind = optionKind,
                exercise = exercise, barrier = barrier, asian = NONE,
                scaleAmt = nBase, settleAdj = 1.0, expired = true,
                spot = spot, escrowSpot = spot, strike = k,
                rate = 0.0, divYield = 0.0, vol = 0.1, expiry = 0.0,
                exerciseMode = PdeEuropean, discBarrierObsTaus = NONE,
                histBarrierHit = false, dividends = []
              }
            else
              let
                val discDom = Market.discountCurveForCurrency (market, quoteCcy)
                val discFor = Market.discountCurveForCurrency (market, baseCcy)
                val surf = Market.volSurface (market, volSurfaceId)
                val volDc = VolSurface.dayCount surf
                val tExp = if expiryDate = asOf then 0.0 else safeYearFrac (whereName, volDc, asOf, expiryDate)
                val pDomExp = if expiryDate = asOf then 1.0 else YieldCurve.discount (discDom, expiryDate)
                val pForExp = if expiryDate = asOf then 1.0 else YieldCurve.discount (discFor, expiryDate)
                val pDomDel = if deliveryDate = asOf then 1.0 else YieldCurve.discount (discDom, deliveryDate)
                val settleAdj = pDomDel / pDomExp
                val fwdExp = spot * pForExp / pDomExp
                val rDom = if tExp <= 0.0 then 0.0 else ~(Math.ln pDomExp) / tExp
                val rFor = if tExp <= 0.0 then 0.0 else ~(Math.ln pForExp) / tExp
                val vol =
                  if tExp <= 0.0 then 0.1
                  else VolSurface.impliedVolBlack surf {expiry = tExp, forward = fwdExp, strike = k}
                val (obsTaus, histHit) = buildBarrierInfo (volDc, tExp, fixingIdx, barrier)
                val exMode = buildExMode (volDc, tExp, exercise)
              in
                {
                  isFx = true, nativeCcy = quoteCcy, optionKind = optionKind,
                  exercise = exercise, barrier = barrier, asian = NONE,
                  scaleAmt = nBase, settleAdj = settleAdj, expired = false,
                  spot = spot, escrowSpot = spot, strike = k,
                  rate = rDom, divYield = rFor, vol = vol, expiry = tExp,
                  exerciseMode = exMode, discBarrierObsTaus = obsTaus,
                  histBarrierHit = histHit, dividends = []
                }
              end
          end

      | Instrument.EquityOption {
          ticker, optionKind, exercise, barrier, asian,
          contracts, strike, expiryDate, settlementDate
        } =>
          let
            val eq = Market.equity (market, ticker)
            val ccy = #currency eq
            val nCont = checkPos (whereName, "contracts", contracts)
            val k = checkPos (whereName, "strike", strike)
            val () =
              if CivilDate.compare (settlementDate, expiryDate) = LESS then
                fail (whereName, "EquityOption settlementDate precedes expiryDate")
              else ()
            val spot = #spot eq
          in
            if CivilDate.compare (expiryDate, asOf) = LESS then
              {
                isFx = false, nativeCcy = ccy, optionKind = optionKind,
                exercise = exercise, barrier = barrier, asian = asian,
                scaleAmt = nCont, settleAdj = 1.0, expired = true,
                spot = spot, escrowSpot = spot, strike = k,
                rate = 0.0, divYield = #dividendYield eq, vol = 0.1, expiry = 0.0,
                exerciseMode = PdeEuropean, discBarrierObsTaus = NONE,
                histBarrierHit = false, dividends = []
              }
            else
              let
                val disc = Market.yieldCurve (market, #discountCurveId eq)
                val surf = Market.volSurface (market, #volSurfaceId eq)
                val discDc = YieldCurve.dayCount disc
                val tExp = if expiryDate = asOf then 0.0 else YieldCurve.yearFrac (disc, expiryDate)
                val pExp = if expiryDate = asOf then 1.0 else YieldCurve.discount (disc, expiryDate)
                val pSettle = if settlementDate = asOf then 1.0 else YieldCurve.discount (disc, settlementDate)
                val settleAdj = pSettle / pExp
                val rEff = if tExp <= 0.0 then 0.0 else ~(Math.ln pExp) / tExp
                val qCont = #dividendYield eq
                val fwd = Market.equityForward (market, ticker, expiryDate)
                val pvDivs =
                  List.foldl (fn ({exDate, cashAmount}, acc) =>
                    if cashAmount > 0.0
                       andalso CivilDate.compare (exDate, asOf) = GREATER
                       andalso CivilDate.compare (exDate, expiryDate) <> GREATER
                    then acc + cashAmount * YieldCurve.discount (disc, exDate)
                    else acc) 0.0 (#discreteDividends eq)
                val escrowSpot =
                  if pvDivs <= 0.0 then spot
                  else
                    let val sAdj = spot - pvDivs * Math.exp (qCont * tExp)
                    in if sAdj > 0.0 then sAdj else fail (whereName, "discrete dividends exceed equity spot PV") end
                val divTaus =
                  List.foldr (fn ({exDate, cashAmount}, acc) =>
                    if cashAmount > 0.0
                       andalso CivilDate.compare (exDate, asOf) = GREATER
                       andalso CivilDate.compare (exDate, expiryDate) <> GREATER
                    then
                      let val td = YieldCurve.yearFrac (disc, exDate)
                      in (Real.max (0.0, tExp - td), cashAmount) :: acc end
                    else acc) [] (#discreteDividends eq)
                val vol =
                  if tExp <= 0.0 then 0.1
                  else VolSurface.impliedVolBlackAtDate surf {expiryDate = expiryDate, forward = fwd, strike = k}
                val (obsTaus, histHit) = buildBarrierInfo (discDc, tExp, ticker, barrier)
                val exMode = buildExMode (discDc, tExp, exercise)
              in
                {
                  isFx = false, nativeCcy = ccy, optionKind = optionKind,
                  exercise = exercise, barrier = barrier, asian = asian,
                  scaleAmt = nCont, settleAdj = settleAdj, expired = false,
                  spot = spot, escrowSpot = escrowSpot, strike = k,
                  rate = rEff, divYield = qCont, vol = vol, expiry = tExp,
                  exerciseMode = exMode, discBarrierObsTaus = obsTaus,
                  histBarrierHit = histHit, dividends = divTaus
                }
              end
          end

      | _ => fail (whereName, "expected Instrument.FxOption or Instrument.EquityOption")
    end

  fun scaleGreeks (s : real, g : option_greeks) : option_greeks = {
    price = s * #price g,
    delta = s * #delta g,
    gamma = s * #gamma g,
    vega = s * #vega g,
    thetaPerDay = s * #thetaPerDay g,
    rho = s * #rho g,
    foreignRho = Option.map (fn x => s * x) (#foreignRho g),
    vanna = s * #vanna g,
    volga = s * #volga g
  }

  fun zeroGreeks (includeForeignRho : bool) : option_greeks = {
    price = 0.0,
    delta = 0.0,
    gamma = 0.0,
    vega = 0.0,
    thetaPerDay = 0.0,
    rho = 0.0,
    foreignRho = if includeForeignRho then SOME 0.0 else NONE,
    vanna = 0.0,
    volga = 0.0
  }

  fun isVanillaEuropeanCtx (ctx : single_option_ctx) : bool =
    (case #exercise ctx of Instrument.EuropeanExercise => true | _ => false)
    andalso not (Option.isSome (#barrier ctx))
    andalso not (Option.isSome (#asian ctx))

  fun greeksViaPde (whereName : string, cfg : pde_config, ctx : single_option_ctx) : option_greeks =
    let
      val () = validatePdeConfig (whereName, cfg)
      val () =
        if Option.isSome (#asian ctx) then
          fail (whereName, "Pde1d does not support path-dependent Asian options")
        else ()
    in
      if #expired ctx then zeroGreeks (#isFx ctx)
      else
        let
          val mult = #scaleAmt ctx * #settleAdj ctx
          val s = #spot ctx
          val k = #strike ctx
          val r = #rate ctx
          val q = #divYield ctx
          val v = #vol ctx
          val t = #expiry ctx
          val dv = Real.min (0.5 * v, Real.max (1.0e~4, 0.01 * v))
          val dr = 1.0e~4
          val dq = 1.0e~4

          (* Fix spatial domain wide enough for vol + dv so bumped PDE runs share identical grid nodes. *)
          val domOpt =
            if Real.== (t, 0.0) then NONE
            else
              (case #barrier ctx of
                 NONE => SOME (computePdeDomain (s, k, v + dv, t, #stdDevs cfg, PdeNoBarrier))
               | SOME {kind, level, rebate, observationDates} =>
                   (case observationDates of
                      SOME _ => SOME (computePdeDomain (s, k, v + dv, t, #stdDevs cfg, PdeNoBarrier))
                    | NONE =>
                        if barrierBreached (kind, level, s) then
                          SOME (computePdeDomain (s, k, v + dv, t, #stdDevs cfg, PdeNoBarrier))
                        else
                          (case kind of
                             Instrument.DownAndOut => SOME (computePdeDomain (s, k, v + dv, t, #stdDevs cfg, PdeContDownOut {level = level, rebate = rebate}))
                           | Instrument.UpAndOut => SOME (computePdeDomain (s, k, v + dv, t, #stdDevs cfg, PdeContUpOut {level = level, rebate = rebate}))
                           | Instrument.DoubleKnockOut upper => SOME (computePdeDomain (s, k, v + dv, t, #stdDevs cfg, PdeContDoubleOut {lower = level, upper = upper, rebate = rebate}))
                           | Instrument.DownAndIn => SOME (computePdeDomain (s, k, v + dv, t, #stdDevs cfg, PdeContDownOut {level = level, rebate = rebate}))
                           | Instrument.UpAndIn => SOME (computePdeDomain (s, k, v + dv, t, #stdDevs cfg, PdeContUpOut {level = level, rebate = rebate})))))

          fun evalAt (r0, q0, v0) =
            solvePde1dOption {
              lim = FinanceLimits.default,
              whereName = whereName,
              cfg = cfg,
              optionKind = #optionKind ctx,
              spot = s,
              strike = k,
              rate = r0,
              divYield = q0,
              vol = v0,
              expiry = t,
              exerciseMode = #exerciseMode ctx,
              barrier = #barrier ctx,
              discBarrierObsTaus = #discBarrierObsTaus ctx,
              histBarrierHit = #histBarrierHit ctx,
              dividends = #dividends ctx,
              fixedDomainOpt = domOpt
            }

          val base = evalAt (r, q, v)
        in
          if Real.== (t, 0.0) then
            scaleGreeks (mult, {
              price = #price base,
              delta = #delta base,
              gamma = #gamma base,
              vega = 0.0,
              thetaPerDay = 0.0,
              rho = 0.0,
              foreignRho = if #isFx ctx then SOME 0.0 else NONE,
              vanna = 0.0,
              volga = 0.0
            })
          else
            let
              val vp = evalAt (r, q, v + dv)
              val vm = evalAt (r, q, v - dv)
              val rp = evalAt (r + dr, q, v)
              val rm = evalAt (r - dr, q, v)
              val vega = (#price vp - #price vm) / (2.0 * dv)
              val volga = (#price vp - 2.0 * #price base + #price vm) / (dv * dv)
              val vanna = (#delta vp - #delta vm) / (2.0 * dv)
              val rhoVal = (#price rp - #price rm) / (2.0 * dr)
              val fRhoOpt =
                if #isFx ctx then
                  let
                    val qp = evalAt (r, q + dq, v)
                    val qm = evalAt (r, q - dq, v)
                  in
                    SOME ((#price qp - #price qm) / (2.0 * dq))
                  end
                else NONE
            in
              scaleGreeks (mult, {
                price = #price base,
                delta = #delta base,
                gamma = #gamma base,
                vega = vega,
                thetaPerDay = #thetaPerDay base,
                rho = rhoVal,
                foreignRho = fRhoOpt,
                vanna = vanna,
                volga = volga
              })
            end
        end
    end

  fun greeksViaHeston (whereName : string, hp : heston_params, ctx : single_option_ctx) : option_greeks =
    let
      val () = validateHestonParams (whereName, hp)
      val () =
        if not (isVanillaEuropeanCtx ctx) then
          fail (whereName, "HestonFourier supports only European vanilla FxOption and EquityOption")
        else ()
    in
      if #expired ctx then zeroGreeks (#isFx ctx)
      else
        let
          val mult = #scaleAmt ctx * #settleAdj ctx
          val s = #escrowSpot ctx
          val k = #strike ctx
          val r = #rate ctx
          val q = #divYield ctx
          val t = #expiry ctx
          fun evalH (hp0, s0, r0, q0, t0) =
            hestonEuropean hp0 {
              optionKind = #optionKind ctx,
              spot = s0, strike = k, rate = r0, divYield = q0, expiry = t0
            }
          val px = evalH (hp, s, r, q, t)
        in
          if Real.== (t, 0.0) then
            let
              val dlt =
                case #optionKind ctx of
                  Instrument.Call => if s > k then 1.0 else if s < k then 0.0 else 0.5
                | Instrument.Put => if s < k then ~1.0 else if s > k then 0.0 else ~0.5
            in
              scaleGreeks (mult, {
                price = px, delta = dlt, gamma = 0.0, vega = 0.0, thetaPerDay = 0.0,
                rho = 0.0, foreignRho = if #isFx ctx then SOME 0.0 else NONE,
                vanna = 0.0, volga = 0.0
              })
            end
          else
            let
              val ds = Real.max (1.0e~6, 1.0e~3 * s)
              val pxSp = evalH (hp, s + ds, r, q, t)
              val pxSm = evalH (hp, s - ds, r, q, t)
              val delta = (pxSp - pxSm) / (2.0 * ds)
              val gamma = (pxSp - 2.0 * px + pxSm) / (ds * ds)

              (* Shift instantaneous and long-run vol sqrt(v0), sqrt(theta) in parallel by +/- dv. *)
              val sig0 = Math.sqrt (#v0 hp)
              val sigTh = Math.sqrt (#theta hp)
              val dv = Real.max (1.0e~4, 0.005 * Real.max (0.05, sig0))
              fun shiftHp d =
                let
                  val s0' = Real.max (1.0e~5, sig0 + d)
                  val sT' = Real.max (1.0e~5, sigTh + d)
                in
                  {v0 = s0' * s0', kappa = #kappa hp, theta = sT' * sT', xi = #xi hp, rho = #rho hp}
                end
              val hpP = shiftHp dv
              val hpM = shiftHp (~dv)
              val pxVp = evalH (hpP, s, r, q, t)
              val pxVm = evalH (hpM, s, r, q, t)
              val vega = (pxVp - pxVm) / (2.0 * dv)
              val volga = (pxVp - 2.0 * px + pxVm) / (dv * dv)
              val dltVp = (evalH (hpP, s + ds, r, q, t) - evalH (hpP, s - ds, r, q, t)) / (2.0 * ds)
              val dltVm = (evalH (hpM, s + ds, r, q, t) - evalH (hpM, s - ds, r, q, t)) / (2.0 * ds)
              val vanna = (dltVp - dltVm) / (2.0 * dv)

              val dr = 1.0e~4
              val rhoVal = (evalH (hp, s, r + dr, q, t) - evalH (hp, s, r - dr, q, t)) / (2.0 * dr)
              val fRhoOpt =
                if #isFx ctx then
                  SOME ((evalH (hp, s, r, q + dr, t) - evalH (hp, s, r, q - dr, t)) / (2.0 * dr))
                else NONE
              val dt = Real.min (1.0 / 365.0, 0.25 * t)
              val thetaPerDay =
                ~((evalH (hp, s, r, q, t + dt) - evalH (hp, s, r, q, t - dt)) / (2.0 * dt)) / 365.0
            in
              scaleGreeks (mult, {
                price = px,
                delta = delta,
                gamma = gamma,
                vega = vega,
                thetaPerDay = thetaPerDay,
                rho = rhoVal,
                foreignRho = fRhoOpt,
                vanna = vanna,
                volga = volga
              })
            end
        end
    end

  (* ---- 6. Public Valuation & Greeks Dispatchers ---- *)

  fun priceContract (cfg : MonteCarlo.config) ({market, fixings, reportingCurrency} : {
      market : Market.t,
      fixings : Market.fixings,
      reportingCurrency : Money.currency
    }) (c : Contract.t) : valuation =
    let
      val est = MonteCarlo.priceContract cfg {
        market = market,
        fixings = fixings,
        reportingCurrency = reportingCurrency,
        contract = c
      }
      val meanAmt = #mean est
    in
      {
        npv = meanAmt,
        nativeNpv = Money.singleBag meanAmt,
        methodUsed = "MonteCarlo(Contract)",
        stdError = SOME (#stdError est)
      }
    end

  fun priceInstrumentWithLimits (lim : FinanceLimits.t) (meth : method) ({market, fixings, reportingCurrency} : {
      market : Market.t,
      fixings : Market.fixings,
      reportingCurrency : Money.currency
    }) (inst : Instrument.t) : valuation =
    let
      val whereName = "priceInstrument"
      val () = FinanceLimits.validate lim
      val asOf = Market.asOf market
      fun fxRate (b, q) = Market.fxSpot (market, b, q)
      fun valFromBag (mName : string, bag : Money.bag) : valuation = {
        npv = Money.valueIn fxRate reportingCurrency bag,
        nativeNpv = bag,
        methodUsed = mName,
        stdError = NONE
      }
      fun valFromSingle (mName : string, ccy : Money.currency, amt : real) : valuation =
        valFromBag (mName, Money.singleBag (Money.money (ccy, amt)))

      fun priceMc (mcCfg : MonteCarlo.config) : valuation =
        let
          val c = Instrument.toContract {asOf = asOf, market = market, fixings = fixings} inst
          val est = MonteCarlo.priceContractWithLimits lim mcCfg {
            market = market,
            fixings = fixings,
            reportingCurrency = reportingCurrency,
            contract = c
          }
          val meanAmt = #mean est
        in
          {
            npv = meanAmt,
            nativeNpv = Money.singleBag meanAmt,
            methodUsed = "MonteCarlo",
            stdError = SOME (#stdError est)
          }
        end

      fun pricePde (cfg : pde_config) : valuation =
        let
          val () = validatePdeConfigWithLimits (lim, whereName, cfg)
          val ctx = extractSingleOptionCtx (whereName, market, fixings, inst)
          val () =
            if Option.isSome (#asian ctx) then
              fail (whereName, "Pde1d does not support Asian options; use Analytical (Geometric) or MonteCarloMethod")
            else ()
          val pv =
            if #expired ctx then 0.0
            else
              let
                val res = solvePde1dOption {
                  lim = lim,
                  whereName = whereName,
                  cfg = cfg,
                  optionKind = #optionKind ctx,
                  spot = #spot ctx,
                  strike = #strike ctx,
                  rate = #rate ctx,
                  divYield = #divYield ctx,
                  vol = #vol ctx,
                  expiry = #expiry ctx,
                  exerciseMode = #exerciseMode ctx,
                  barrier = #barrier ctx,
                  discBarrierObsTaus = #discBarrierObsTaus ctx,
                  histBarrierHit = #histBarrierHit ctx,
                  dividends = #dividends ctx,
                  fixedDomainOpt = NONE
                }
              in
                #scaleAmt ctx * #settleAdj ctx * #price res
              end
        in
          valFromSingle ("Pde1d", #nativeCcy ctx, pv)
        end

      fun priceHeston (hp : heston_params) : valuation =
        let
          val () = validateHestonParams (whereName, hp)
          val ctx = extractSingleOptionCtx (whereName, market, fixings, inst)
          val () =
            if not (isVanillaEuropeanCtx ctx) then
              fail (whereName, "HestonFourier supports only European vanilla FxOption and EquityOption")
            else ()
          val pv =
            if #expired ctx then 0.0
            else
              #scaleAmt ctx * #settleAdj ctx * hestonEuropean hp {
                optionKind = #optionKind ctx,
                spot = #escrowSpot ctx,
                strike = #strike ctx,
                rate = #rate ctx,
                divYield = #divYield ctx,
                expiry = #expiry ctx
              }
        in
          valFromSingle ("HestonFourier", #nativeCcy ctx, pv)
        end

      fun priceAnalytical () : valuation =
        case inst of
          Instrument.Cash {currency, amount, settlementDate} =>
            let
              val a = checkFinite (whereName, "Cash.amount", amount)
            in
              if CivilDate.compare (settlementDate, asOf) = LESS then
                valFromBag ("Analytical(Cash)", Money.emptyBag)
              else
                let
                  val df =
                    if settlementDate = asOf then 1.0
                    else YieldCurve.discount (Market.discountCurveForCurrency (market, currency), settlementDate)
                in
                  valFromSingle ("Analytical(Cash)", currency, a * df)
                end
            end

        | Instrument.FxForward {baseCcy, quoteCcy, notionalBase, strike, deliveryDate, settlementCcy} =>
            let
              val () =
                if baseCcy = quoteCcy then fail (whereName, "FxForward baseCcy and quoteCcy must differ")
                else ()
              val nBase = checkFinite (whereName, "FxForward.notionalBase", notionalBase)
              val k = checkPos (whereName, "FxForward.strike", strike)
            in
              if CivilDate.compare (deliveryDate, asOf) = LESS then
                valFromBag ("Analytical(FxForward)", Money.emptyBag)
              else
                let
                  val dfBase =
                    if deliveryDate = asOf then 1.0
                    else YieldCurve.discount (Market.discountCurveForCurrency (market, baseCcy), deliveryDate)
                  val dfQuote =
                    if deliveryDate = asOf then 1.0
                    else YieldCurve.discount (Market.discountCurveForCurrency (market, quoteCcy), deliveryDate)
                in
                  case settlementCcy of
                    NONE =>
                      valFromBag (
                        "Analytical(FxForward)",
                        Money.fromAmounts [
                          Money.money (baseCcy, nBase * dfBase),
                          Money.money (quoteCcy, ~(nBase * k * dfQuote))
                        ]
                      )
                  | SOME sccy =>
                      if sccy = quoteCcy then
                        let
                          val fwd = Market.fxForward (market, baseCcy, quoteCcy, deliveryDate)
                        in
                          valFromSingle ("Analytical(FxForward)", quoteCcy, nBase * (fwd - k) * dfQuote)
                        end
                      else if sccy = baseCcy then
                        let
                          val s = Market.fxSpot (market, baseCcy, quoteCcy)
                        in
                          valFromSingle ("Analytical(FxForward)", baseCcy, nBase * (dfBase - k * dfQuote / s))
                        end
                      else
                        let
                          val sBaseS = Market.fxSpot (market, baseCcy, sccy)
                          val sQuoteS = Market.fxSpot (market, quoteCcy, sccy)
                        in
                          valFromSingle ("Analytical(FxForward)", sccy, nBase * (sBaseS * dfBase - k * sQuoteS * dfQuote))
                        end
                end
            end

        | Instrument.FxSwap {baseCcy, quoteCcy, notionalBase, nearDate, nearRate, farDate, farRate} =>
            let
              val () =
                if baseCcy = quoteCcy then fail (whereName, "FxSwap baseCcy and quoteCcy must differ")
                else if CivilDate.compare (farDate, nearDate) = LESS then
                  fail (whereName, "FxSwap farDate precedes nearDate")
                else ()
              val nBase = checkFinite (whereName, "FxSwap.notionalBase", notionalBase)
              val rNear = checkPos (whereName, "FxSwap.nearRate", nearRate)
              val rFar = checkPos (whereName, "FxSwap.farRate", farRate)
              fun legAmts (d, sgn, rate) =
                if CivilDate.compare (d, asOf) = LESS then []
                else
                  let
                    val dfB = if d = asOf then 1.0 else YieldCurve.discount (Market.discountCurveForCurrency (market, baseCcy), d)
                    val dfQ = if d = asOf then 1.0 else YieldCurve.discount (Market.discountCurveForCurrency (market, quoteCcy), d)
                  in
                    [Money.money (baseCcy, sgn * nBase * dfB),
                     Money.money (quoteCcy, ~(sgn * nBase * rate * dfQ))]
                  end
              val amts = legAmts (nearDate, 1.0, rNear) @ legAmts (farDate, ~1.0, rFar)
            in
              valFromBag ("Analytical(FxSwap)", Money.fromAmounts amts)
            end

        | Instrument.FxOption _ =>
            let
              val ctx = extractSingleOptionCtx (whereName, market, fixings, inst)
              val () =
                if not (isVanillaEuropeanCtx ctx) then
                  fail (whereName, "Analytical does not support American/Bermudan/Barrier FxOption; use Pde1d or AutoMethod")
                else ()
              val pv =
                if #expired ctx then 0.0
                else
                  let
                    val g = garmanKohlhagen {
                      optionKind = #optionKind ctx,
                      spot = #spot ctx,
                      strike = #strike ctx,
                      domRate = #rate ctx,
                      forRate = #divYield ctx,
                      vol = #vol ctx,
                      expiry = #expiry ctx
                    }
                  in
                    #scaleAmt ctx * #settleAdj ctx * #price g
                  end
            in
              valFromSingle ("Analytical(GarmanKohlhagen)", #nativeCcy ctx, pv)
            end

        | Instrument.EquitySpot {ticker, shares} =>
            let
              val sh = checkFinite (whereName, "EquitySpot.shares", shares)
              val eq = Market.equity (market, ticker)
            in
              valFromSingle ("Analytical(EquitySpot)", #currency eq, sh * #spot eq)
            end

        | Instrument.EquityOption {
            ticker, optionKind, exercise, barrier, asian,
            contracts, strike, expiryDate, settlementDate
          } =>
            (case (exercise, barrier, asian) of
               (Instrument.EuropeanExercise, NONE, NONE) =>
                 let
                   val ctx = extractSingleOptionCtx (whereName, market, fixings, inst)
                   val pv =
                     if #expired ctx then 0.0
                     else
                       let
                         val g = blackScholes {
                           optionKind = #optionKind ctx,
                           spot = #escrowSpot ctx,
                           strike = #strike ctx,
                           rate = #rate ctx,
                           divYield = #divYield ctx,
                           vol = #vol ctx,
                           expiry = #expiry ctx
                         }
                       in
                         #scaleAmt ctx * #settleAdj ctx * #price g
                       end
                 in
                   valFromSingle ("Analytical(BlackScholes)", #nativeCcy ctx, pv)
                 end
             | (Instrument.EuropeanExercise, NONE, SOME (Instrument.GeometricAverage, obsDates)) =>
                 let
                   val (ccy, pv) = priceGeometricAsian {
                     market = market,
                     fixings = fixings,
                     ticker = ticker,
                     optionKind = optionKind,
                     contracts = checkPos (whereName, "contracts", contracts),
                     strike = checkPos (whereName, "strike", strike),
                     expiryDate = expiryDate,
                     settlementDate = settlementDate,
                     obsDates = obsDates
                   }
                 in
                   valFromSingle ("Analytical(KemnaVorst)", ccy, pv)
                 end
             | _ =>
                 fail (whereName, "Analytical does not support American/Bermudan/Barrier/Arithmetic-Asian EquityOption; use Pde1d, MonteCarloMethod, or AutoMethod"))

        | Instrument.EquityBasketOption {
            tickers, payoff, optionKind, exercise, currency,
            notional, strike, expiryDate, settlementDate
          } =>
            (case (exercise, payoff) of
               (Instrument.EuropeanExercise, Instrument.WeightedSumBasket weights) =>
                 let
                   val n = checkPos (whereName, "notional", notional)
                   val pv = priceLevyBasket {
                     market = market,
                     tickers = tickers,
                     weights = weights,
                     optionKind = optionKind,
                     currency = currency,
                     notional = n,
                     strike = strike,
                     expiryDate = expiryDate,
                     settlementDate = settlementDate
                   }
                 in
                   valFromSingle ("Analytical(Levy1992)", currency, pv)
                 end
             | _ =>
                 fail (whereName, "Analytical supports only European WeightedSumBasket; use MonteCarloMethod or AutoMethod"))

        | Instrument.Bond _ =>
            let
              val bm = bondMetrics {market = market, fixings = fixings} inst
            in
              valFromBag ("Analytical(Bond)", Money.singleBag (#npv bm))
            end

        | Instrument.InterestRateSwap _ =>
            let
              val sm = swapMetrics {market = market, fixings = fixings} inst
            in
              valFromBag ("Analytical(MultiCurveSwap)", Money.singleBag (#npv sm))
            end

        | Instrument.Swaption spec =>
            let
              val (ccy, pv) = priceSwaptionAnalytical market spec
            in
              valFromSingle ("Analytical(Swaption)", ccy, pv)
            end

        | Instrument.CapFloor spec =>
            let
              val pv = priceCapFloorAnalytical (market, fixings) spec
            in
              valFromSingle ("Analytical(CapFloor)", #currency spec, pv)
            end

        | Instrument.CreditDefaultSwap _ =>
            let
              val cm = cdsMetrics {market = market, fixings = fixings} inst
            in
              valFromBag ("Analytical(IsdaCds)", Money.singleBag (#npv cm))
            end

        | Instrument.CustomContract _ =>
            fail (whereName, "Analytical does not support CustomContract; use MonteCarloMethod or AutoMethod")

      fun priceAuto () : valuation =
        case inst of
          Instrument.Cash _ => priceAnalytical ()
        | Instrument.FxForward _ => priceAnalytical ()
        | Instrument.FxSwap _ => priceAnalytical ()
        | Instrument.EquitySpot _ => priceAnalytical ()
        | Instrument.Bond _ => priceAnalytical ()
        | Instrument.InterestRateSwap _ => priceAnalytical ()
        | Instrument.Swaption _ => priceAnalytical ()
        | Instrument.CapFloor _ => priceAnalytical ()
        | Instrument.CreditDefaultSwap _ => priceAnalytical ()
        | Instrument.FxOption {exercise = Instrument.EuropeanExercise, barrier = NONE, ...} =>
            priceAnalytical ()
        | Instrument.FxOption _ =>
            pricePde defaultPdeConfig
        | Instrument.EquityOption {exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE, ...} =>
            priceAnalytical ()
        | Instrument.EquityOption {exercise = Instrument.EuropeanExercise, barrier = NONE, asian = SOME (Instrument.GeometricAverage, _), ...} =>
            priceAnalytical ()
        | Instrument.EquityOption {asian = NONE, ...} =>
            pricePde defaultPdeConfig
        | Instrument.EquityOption _ =>
            priceMc MonteCarlo.defaultConfig
        | Instrument.EquityBasketOption {exercise = Instrument.EuropeanExercise, payoff = Instrument.WeightedSumBasket weights, strike, ...} =>
            let
              val allNonNeg =
                Vector.foldl (fn (w, ok) => ok andalso Real.isFinite w andalso w >= 0.0) true weights
            in
              if allNonNeg andalso strike > 0.0 then priceAnalytical ()
              else priceMc MonteCarlo.defaultConfig
            end
        | Instrument.EquityBasketOption _ =>
            priceMc MonteCarlo.defaultConfig
        | Instrument.CustomContract _ =>
            priceMc MonteCarlo.defaultConfig
    in
      case meth of
        Analytical => priceAnalytical ()
      | HestonFourier hp => priceHeston hp
      | Pde1d cfg => pricePde cfg
      | MonteCarloMethod mcCfg => priceMc mcCfg
      | AutoMethod => priceAuto ()
    end

  fun priceInstrument meth env inst =
    priceInstrumentWithLimits FinanceLimits.default meth env inst

  fun priceTrade (meth : method) ({
      market, fixings, reportingCurrency, perspective
    } : {
      market : Market.t,
      fixings : Market.fixings,
      reportingCurrency : Money.currency,
      perspective : Legal.party_id
    }) (tr : Instrument.trade) : valuation =
    let
      val whereName = "priceTrade"
      val isOur =
        if perspective = #ourParty tr then true
        else if perspective = #counterparty tr then false
        else fail (whereName, "perspective " ^ perspective ^ " is neither ourParty nor counterparty of trade " ^ #id tr)
      val v = priceInstrument meth {
        market = market,
        fixings = fixings,
        reportingCurrency = reportingCurrency
      } (#instrument tr)
    in
      if isOur then v
      else {
        npv = Money.neg (#npv v),
        nativeNpv = Money.negBag (#nativeNpv v),
        methodUsed = #methodUsed v,
        stdError = #stdError v
      }
    end

  fun optionGreeks (meth : method) ({market, fixings} : {
      market : Market.t,
      fixings : Market.fixings
    }) (inst : Instrument.t) : option_greeks =
    let
      val whereName = "optionGreeks"
      val ctx = extractSingleOptionCtx (whereName, market, fixings, inst)

      fun analyticalGreeks () : option_greeks =
        let
          val () =
            if not (isVanillaEuropeanCtx ctx) then
              fail (whereName, "Analytical optionGreeks supports only European vanilla FxOption and EquityOption")
            else ()
        in
          if #expired ctx then zeroGreeks (#isFx ctx)
          else
            let
              val mult = #scaleAmt ctx * #settleAdj ctx
              val g =
                if #isFx ctx then
                  garmanKohlhagen {
                    optionKind = #optionKind ctx,
                    spot = #spot ctx,
                    strike = #strike ctx,
                    domRate = #rate ctx,
                    forRate = #divYield ctx,
                    vol = #vol ctx,
                    expiry = #expiry ctx
                  }
                else
                  blackScholes {
                    optionKind = #optionKind ctx,
                    spot = #escrowSpot ctx,
                    strike = #strike ctx,
                    rate = #rate ctx,
                    divYield = #divYield ctx,
                    vol = #vol ctx,
                    expiry = #expiry ctx
                  }
            in
              scaleGreeks (mult, g)
            end
        end

      fun mcGreeks (mcCfg : MonteCarlo.config) : option_greeks =
        if #expired ctx then zeroGreeks (#isFx ctx)
        else
          let
            val nativeCcy = #nativeCcy ctx
            fun evalM (m : Market.t) : real =
              let
                val c = Instrument.toContract {asOf = Market.asOf m, market = m, fixings = fixings} inst
                val est = MonteCarlo.priceContract mcCfg {
                  market = m, fixings = fixings, reportingCurrency = nativeCcy, contract = c
                }
              in
                #amount (#mean est)
              end
            val px = evalM market
            val s = #spot ctx
            val ds = 0.01 * s
            val dv = 0.01
            val drBps = 1.0
            val dr = drBps * 1.0e~4
            val asOf = Market.asOf market
          in
            case inst of
              Instrument.EquityOption {ticker, expiryDate, ...} =>
                let
                  val eq = Market.equity (market, ticker)
                  val surf = Market.volSurface (market, #volSurfaceId eq)
                  val disc = Market.yieldCurve (market, #discountCurveId eq)
                  fun setSpot m sNew = Market.withEquity (m, {
                    ticker = #ticker eq, currency = #currency eq, spot = sNew,
                    dividendYield = #dividendYield eq, discreteDividends = #discreteDividends eq,
                    discountCurveId = #discountCurveId eq, volSurfaceId = #volSurfaceId eq
                  })
                  fun shiftVol m sh = Market.withVolSurface (m, VolSurface.parallelShiftVol (surf, sh))
                  fun shiftRate m bps = Market.withYieldCurve (m, YieldCurve.parallelShiftBps (disc, bps))
                  val pxSp = evalM (setSpot market (s + ds))
                  val pxSm = evalM (setSpot market (s - ds))
                  val mVp = shiftVol market dv
                  val mVm = shiftVol market (~dv)
                  val pxVp = evalM mVp
                  val pxVm = evalM mVm
                  val dltVp = (evalM (setSpot mVp (s + ds)) - evalM (setSpot mVp (s - ds))) / (2.0 * ds)
                  val dltVm = (evalM (setSpot mVm (s + ds)) - evalM (setSpot mVm (s - ds))) / (2.0 * ds)
                  val pxRp = evalM (shiftRate market drBps)
                  val pxRm = evalM (shiftRate market (~drBps))
                  val nextDay = CivilDate.addDays (asOf, 1)
                  val thetaPerDay =
                    if CivilDate.compare (nextDay, expiryDate) = GREATER then 0.0
                    else evalM (Market.rollAsOf (market, nextDay)) - px
                in
                  {
                    price = px,
                    delta = (pxSp - pxSm) / (2.0 * ds),
                    gamma = (pxSp - 2.0 * px + pxSm) / (ds * ds),
                    vega = (pxVp - pxVm) / (2.0 * dv),
                    thetaPerDay = thetaPerDay,
                    rho = (pxRp - pxRm) / (2.0 * dr),
                    foreignRho = NONE,
                    vanna = (dltVp - dltVm) / (2.0 * dv),
                    volga = (pxVp - 2.0 * px + pxVm) / (dv * dv)
                  }
                end
            | Instrument.FxOption {baseCcy, quoteCcy, volSurfaceId, expiryDate, ...} =>
                let
                  val surf = Market.volSurface (market, volSurfaceId)
                  val discDom = Market.discountCurveForCurrency (market, quoteCcy)
                  val discFor = Market.discountCurveForCurrency (market, baseCcy)
                  fun setSpot m sNew = Market.withFxSpot (m, baseCcy, quoteCcy, sNew)
                  fun shiftVol m sh = Market.withVolSurface (m, VolSurface.parallelShiftVol (surf, sh))
                  fun shiftDom m bps = Market.withYieldCurve (m, YieldCurve.parallelShiftBps (discDom, bps))
                  fun shiftFor m bps = Market.withYieldCurve (m, YieldCurve.parallelShiftBps (discFor, bps))
                  val pxSp = evalM (setSpot market (s + ds))
                  val pxSm = evalM (setSpot market (s - ds))
                  val mVp = shiftVol market dv
                  val mVm = shiftVol market (~dv)
                  val pxVp = evalM mVp
                  val pxVm = evalM mVm
                  val dltVp = (evalM (setSpot mVp (s + ds)) - evalM (setSpot mVp (s - ds))) / (2.0 * ds)
                  val dltVm = (evalM (setSpot mVm (s + ds)) - evalM (setSpot mVm (s - ds))) / (2.0 * ds)
                  val pxRp = evalM (shiftDom market drBps)
                  val pxRm = evalM (shiftDom market (~drBps))
                  val pxQp = evalM (shiftFor market drBps)
                  val pxQm = evalM (shiftFor market (~drBps))
                  val nextDay = CivilDate.addDays (asOf, 1)
                  val thetaPerDay =
                    if CivilDate.compare (nextDay, expiryDate) = GREATER then 0.0
                    else evalM (Market.rollAsOf (market, nextDay)) - px
                in
                  {
                    price = px,
                    delta = (pxSp - pxSm) / (2.0 * ds),
                    gamma = (pxSp - 2.0 * px + pxSm) / (ds * ds),
                    vega = (pxVp - pxVm) / (2.0 * dv),
                    thetaPerDay = thetaPerDay,
                    rho = (pxRp - pxRm) / (2.0 * dr),
                    foreignRho = SOME ((pxQp - pxQm) / (2.0 * dr)),
                    vanna = (dltVp - dltVm) / (2.0 * dv),
                    volga = (pxVp - 2.0 * px + pxVm) / (dv * dv)
                  }
                end
            | _ => fail (whereName, "expected Instrument.FxOption or Instrument.EquityOption")
          end
    in
      case meth of
        Analytical => analyticalGreeks ()
      | Pde1d cfg => greeksViaPde (whereName, cfg, ctx)
      | HestonFourier hp => greeksViaHeston (whereName, hp, ctx)
      | MonteCarloMethod mcCfg => mcGreeks mcCfg
      | AutoMethod =>
          if isVanillaEuropeanCtx ctx then analyticalGreeks ()
          else if not (Option.isSome (#asian ctx)) then greeksViaPde (whereName, defaultPdeConfig, ctx)
          else mcGreeks MonteCarlo.defaultConfig
    end
end
