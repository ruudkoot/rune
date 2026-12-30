(* 1D Black-Scholes financial PDE solvers: Crank-Nicolson with Rannacher
   half-step startup, BDF2, and Projected SOR (PSOR) early-exercise for
   European, American, and single/double barrier options, plus closed-form
   analytic pricing (`d03nd`) and Vecer 1D PDE arithmetic average-price Asian
   options (`d03ne`).

   Implements: PDE_BLACK_SCHOLES *)
structure PdeBlackScholes :> PDE_BLACK_SCHOLES =
struct
  datatype option_kind =
      Call
    | Put

  datatype exercise_style =
      European
    | American

  datatype barrier_spec =
      NoBarrier
    | DownAndOut of {barrier : real, rebate : real}
    | UpAndOut of {barrier : real, rebate : real}
    | DoubleKnockOut of {
        lower : real,
        upper : real,
        lowerRebate : real,
        upperRebate : real
      }

  datatype asian_strike =
      FixedStrike
    | FloatingStrike

  datatype time_scheme =
      CrankNicolsonRannacher
    | Bdf2

  type market_params = {
    spot : real,
    strike : real,
    maturity : real,
    rate : real,
    dividend : real,
    volatility : real
  }

  type greeks = {
    price : real,
    delta : real,
    gamma : real,
    vega : real,
    theta : real,
    rho : real
  }

  type pde_options = {
    scheme : time_scheme,
    numSpot : int,
    numTime : int,
    sMaxFactor : real,
    psorOmega : real,
    psorTol : real,
    psorMaxIter : int,
    limits : PdeLimits.t option
  }

  type pde_result = {
    scheme : time_scheme,
    spotGrid : RealVector.vector,
    values : RealVector.vector,
    deltaGrid : RealVector.vector,
    gammaGrid : RealVector.vector,
    price : real,
    delta : real,
    gamma : real,
    theta : real,
    steps : int,
    gridSize : int
  }

  type asian_result = {
    price : real,
    delta : real,
    gamma : real,
    geometricLowerBound : real,
    steps : int,
    gridSize : int
  }

  val defaultPdeOptions : pde_options = {
    scheme = CrankNicolsonRannacher,
    numSpot = 200,
    numTime = 200,
    sMaxFactor = 4.0,
    psorOmega = 1.35,
    psorTol = 1.0e~10,
    psorMaxIter = 2000,
    limits = NONE
  }

  val invSqrt2 : real = 0.70710678118654752440
  val invSqrt2Pi : real = 0.39894228040143267794

  fun normCdf (x : real) : real =
    0.5 * Special.erfc (~x * invSqrt2)

  fun normPdf (x : real) : real =
    invSqrt2Pi * Math.exp (~0.5 * x * x)

  fun checkMarketParams (ctx : string, p : market_params) : unit =
    let
      val () = (
        PdeInternal.checkFiniteReal (ctx ^ " spot", #spot p);
        PdeInternal.checkFiniteReal (ctx ^ " strike", #strike p);
        PdeInternal.checkFiniteReal (ctx ^ " maturity", #maturity p);
        PdeInternal.checkFiniteReal (ctx ^ " rate", #rate p);
        PdeInternal.checkFiniteReal (ctx ^ " dividend", #dividend p);
        PdeInternal.checkFiniteReal (ctx ^ " volatility", #volatility p)
      )
    in
      if #spot p <= 0.0 then
        PdeError.fail (PdeError.InvalidDomain, ctx ^ ": spot must be positive")
      else if #strike p <= 0.0 then
        PdeError.fail (PdeError.InvalidDomain, ctx ^ ": strike must be positive")
      else if #maturity p <= 0.0 then
        PdeError.fail (PdeError.InvalidDomain, ctx ^ ": maturity must be positive")
      else if #volatility p <= 0.0 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": volatility must be positive")
      else ()
    end

  fun checkPdeOpts (ctx : string, opts : pde_options, lim : PdeLimits.t) : unit =
    let
      val () = PdeInternal.checkGridNodes (lim, ctx, #numSpot opts)
      val () = PdeInternal.checkTimeSteps (lim, ctx, #numTime opts)
    in
      if #numSpot opts < 10 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": numSpot must be >= 10")
      else if #numTime opts < 4 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": numTime must be >= 4")
      else if not (Real.isFinite (#sMaxFactor opts)) orelse #sMaxFactor opts <= 1.5 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": sMaxFactor must be > 1.5")
      else if not (Real.isFinite (#psorOmega opts)) orelse #psorOmega opts <= 0.0 orelse #psorOmega opts >= 2.0 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": psorOmega must be in (0.0, 2.0)")
      else if not (Real.isFinite (#psorTol opts)) orelse #psorTol opts <= 0.0 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": psorTol must be positive")
      else if #psorMaxIter opts <= 0 then
        PdeError.fail (PdeError.InvalidConfig, ctx ^ ": psorMaxIter must be positive")
      else ()
    end

  (* ---- Projected SOR Solver for Tridiagonal LCP: A x >= b, x >= payoff ---- *)

  fun solvePsorTridiag (ctx : string, a : RealArray.array, b : RealArray.array,
                        c : RealArray.array, rhs : RealArray.array,
                        lb : RealVector.vector, xInit : RealArray.array,
                        omega : real, tol : real, maxIter : int) : RealArray.array =
    let
      val n = RealArray.length b
      val x = RealArray.tabulate (n, fn i => Real.max (RealVector.sub (lb, i), RealArray.sub (xInit, i)))
      fun loop iter =
        if iter >= maxIter then
          PdeError.fail (PdeError.ConvergenceFailure, ctx ^ ": PSOR did not converge within psorMaxIter")
        else
          let
            fun sweep (i, maxDiff) =
              if i >= n then maxDiff
              else
                let
                  val bi = RealArray.sub (b, i)
                  val s =
                    RealArray.sub (rhs, i)
                    - (if i > 0 then RealArray.sub (a, i) * RealArray.sub (x, i - 1) else 0.0)
                    - (if i < n - 1 then RealArray.sub (c, i) * RealArray.sub (x, i + 1) else 0.0)
                  val xOld = RealArray.sub (x, i)
                  val xGs = s / bi
                  val xNew = Real.max (RealVector.sub (lb, i), xOld + omega * (xGs - xOld))
                  val diff = Real.abs (xNew - xOld)
                in
                  RealArray.update (x, i, xNew);
                  sweep (i + 1, if diff > maxDiff then diff else maxDiff)
                end
            val md = sweep (0, 0.0)
          in
            if md <= tol then x else loop (iter + 1)
          end
    in
      loop 0
    end

  (* ---- Core 1D Black-Scholes PDE Engine on General Grid ---- *)

  (* Build kink-aligned grid on [sMin, sMax] placing an exact node at kinkOpt if inside *)
  fun buildSpotGrid (sMin : real, sMax : real, n : int, kinkOpt : real option) : RealVector.vector =
    case kinkOpt of
      NONE =>
        let val ds = (sMax - sMin) / Real.fromInt (n - 1)
        in RealVector.tabulate (n, fn i => sMin + Real.fromInt i * ds) end
    | SOME k =>
        if k <= sMin + 1.0e~9 * (sMax - sMin) orelse k >= sMax - 1.0e~9 * (sMax - sMin) then
          let val ds = (sMax - sMin) / Real.fromInt (n - 1)
          in RealVector.tabulate (n, fn i => sMin + Real.fromInt i * ds) end
        else
          let
            val frac = (k - sMin) / (sMax - sMin)
            val nLeft = Int.max (2, Int.min (n - 3, Real.round (frac * Real.fromInt (n - 1))))
            val nRight = (n - 1) - nLeft
            val dsL = (k - sMin) / Real.fromInt nLeft
            val dsR = (sMax - k) / Real.fromInt nRight
          in
            RealVector.tabulate (n, fn i =>
              if i <= nLeft then sMin + Real.fromInt i * dsL
              else k + Real.fromInt (i - nLeft) * dsR)
          end

  (* Compute Delta and Gamma on possibly non-uniform spot grid using 3-point Lagrange formulas *)
  fun computeSpotGreeks (sGrid : RealVector.vector, vals : RealVector.vector) : RealVector.vector * RealVector.vector =
    let
      val n = RealVector.length sGrid
      val delta = RealArray.array (n, 0.0)
      val gamma = RealArray.array (n, 0.0)
      fun fillInt i =
        if i >= n - 1 then ()
        else
          let
            val h0 = RealVector.sub (sGrid, i) - RealVector.sub (sGrid, i - 1)
            val h1 = RealVector.sub (sGrid, i + 1) - RealVector.sub (sGrid, i)
            val hs = h0 + h1
            val vm = RealVector.sub (vals, i - 1)
            val vc = RealVector.sub (vals, i)
            val vp = RealVector.sub (vals, i + 1)
            val d = ~(h1 / (h0 * hs)) * vm + ((h1 - h0) / (h0 * h1)) * vc + (h0 / (h1 * hs)) * vp
            val g = (2.0 / hs) * ((vp - vc) / h1 - (vc - vm) / h0)
          in
            RealArray.update (delta, i, d);
            RealArray.update (gamma, i, g);
            fillInt (i + 1)
          end
      val () = fillInt 1
      val () = RealArray.update (delta, 0,
        (RealVector.sub (vals, 1) - RealVector.sub (vals, 0)) / (RealVector.sub (sGrid, 1) - RealVector.sub (sGrid, 0)))
      val () = RealArray.update (delta, n - 1,
        (RealVector.sub (vals, n - 1) - RealVector.sub (vals, n - 2)) / (RealVector.sub (sGrid, n - 1) - RealVector.sub (sGrid, n - 2)))
      val () = RealArray.update (gamma, 0, RealArray.sub (gamma, 1))
      val () = RealArray.update (gamma, n - 1, RealArray.sub (gamma, n - 2))
    in
      (RealArray.vector delta, RealArray.vector gamma)
    end

  (* Quadratic Lagrange interpolation of price, delta, gamma at spot S *)
  fun interpQuadSpot (sGrid : RealVector.vector, vals : RealVector.vector, spot : real) : real * real * real =
    let
      val n = RealVector.length sGrid
      val i0 = Int.max (0, Int.min (n - 3, PdeInternal.findInterval (sGrid, spot)))
      (* Center 3-point stencil around spot if possible *)
      val j =
        if i0 > 0 andalso i0 + 1 < n - 1 then
          let
            val dLeft = Real.abs (spot - RealVector.sub (sGrid, i0))
            val dRight = Real.abs (spot - RealVector.sub (sGrid, i0 + 1))
          in if dLeft < dRight then i0 - 1 else i0 end
        else i0
      val x0 = RealVector.sub (sGrid, j)
      val x1 = RealVector.sub (sGrid, j + 1)
      val x2 = RealVector.sub (sGrid, j + 2)
      val y0 = RealVector.sub (vals, j)
      val y1 = RealVector.sub (vals, j + 1)
      val y2 = RealVector.sub (vals, j + 2)
      val d0 = (x0 - x1) * (x0 - x2)
      val d1 = (x1 - x0) * (x1 - x2)
      val d2 = (x2 - x0) * (x2 - x1)
      val l0 = (spot - x1) * (spot - x2) / d0
      val l1 = (spot - x0) * (spot - x2) / d1
      val l2 = (spot - x0) * (spot - x1) / d2
      val dl0 = (2.0 * spot - x1 - x2) / d0
      val dl1 = (2.0 * spot - x0 - x2) / d1
      val dl2 = (2.0 * spot - x0 - x1) / d2
      val price = y0 * l0 + y1 * l1 + y2 * l2
      val delta = y0 * dl0 + y1 * dl1 + y2 * dl2
      val gamma = 2.0 * (y0 / d0 + y1 / d1 + y2 / d2)
    in
      (price, delta, gamma)
    end

  fun solveGeneralWithGrid (ctx : string, opts : pde_options, sGrid : RealVector.vector,
                            spot : real, maturity : real,
                            rate : real -> real, dividend : real -> real,
                            volatility : real * real -> real,
                            payoff : real -> real, lowerBc : real -> real, upperBc : real -> real,
                            american : bool) : pde_result =
    let
      val lim = PdeInternal.resolveLimits (#limits opts)
      val () = checkPdeOpts (ctx, opts, lim)
      val n = RealVector.length sGrid
      val () = PdeInternal.checkBytes (lim, ctx, IntInf.fromInt (n * 96))
      val m = n - 2 (* interior nodes 1 .. n - 2 *)

      val payFull = RealVector.tabulate (n, fn i =>
        let val v = payoff (RealVector.sub (sGrid, i))
            val () = PdeInternal.checkFiniteReal (ctx ^ " payoff", v)
        in v end)
      val payInt = RealVector.tabulate (m, fn k => RealVector.sub (payFull, k + 1))

      (* Spatial operator L(tau) on interior nodes 1..n-2:
         (L V)_i = lo[i-1] * V_{i-1} + di[i-1] * V_i + hi[i-1] * V_{i+1} *)
      fun buildOperator (tau : real) : RealArray.array * RealArray.array * RealArray.array =
        let
          val tCal = maturity - tau
          val r = rate tCal
          val q = dividend tCal
          val () = (PdeInternal.checkFiniteReal (ctx ^ " rate", r);
                    PdeInternal.checkFiniteReal (ctx ^ " dividend", q))
          val lo = RealArray.array (m, 0.0)
          val di = RealArray.array (m, 0.0)
          val hi = RealArray.array (m, 0.0)
          fun lp k =
            if k >= m then ()
            else
              let
                val i = k + 1
                val s = RealVector.sub (sGrid, i)
                val vol = volatility (s, tCal)
                val () = PdeInternal.checkFiniteReal (ctx ^ " volatility", vol)
                val hL = s - RealVector.sub (sGrid, i - 1)
                val hR = RealVector.sub (sGrid, i + 1) - s
                val hs = hL + hR
                val diff = 0.5 * vol * vol * s * s
                val drift = (r - q) * s
                val cL0 = 2.0 * diff / (hL * hs) - drift * (hR / (hL * hs))
                val cR0 = 2.0 * diff / (hR * hs) + drift * (hL / (hR * hs))
                (* Local upwind switch only if central coefficients turn negative (M-matrix safety) *)
                val (cL, cC, cR) =
                  if cL0 >= 0.0 andalso cR0 >= 0.0 then
                    (cL0, ~(2.0 * diff / (hL * hR)) + drift * ((hR - hL) / (hL * hR)) - r, cR0)
                  else if drift >= 0.0 then
                    (2.0 * diff / (hL * hs),
                     ~(2.0 * diff / (hL * hR)) - drift / hR - r,
                     2.0 * diff / (hR * hs) + drift / hR)
                  else
                    (2.0 * diff / (hL * hs) - drift / hL,
                     ~(2.0 * diff / (hL * hR)) + drift / hL - r,
                     2.0 * diff / (hR * hs))
              in
                RealArray.update (lo, k, cL);
                RealArray.update (di, k, cC);
                RealArray.update (hi, k, cR);
                lp (k + 1)
              end
          val () = lp 0
        in
          (lo, di, hi)
        end

      (* Solve one implicit Euler step: (I - dt * L(tauNext)) vNext = vPrev + dt * bc(tauNext) *)
      fun implicitEulerStep (tauNext : real, dtStep : real, vPrev : RealArray.array) : RealArray.array =
        let
          val (lo, di, hi) = buildOperator tauNext
          val bL = lowerBc tauNext
          val bU = upperBc tauNext
          val a = RealArray.tabulate (m, fn k => if k = 0 then 0.0 else ~(dtStep * RealArray.sub (lo, k)))
          val b = RealArray.tabulate (m, fn k => 1.0 - dtStep * RealArray.sub (di, k))
          val c = RealArray.tabulate (m, fn k => if k = m - 1 then 0.0 else ~(dtStep * RealArray.sub (hi, k)))
          val rhs = RealArray.tabulate (m, fn k => RealArray.sub (vPrev, k))
          val () = RealArray.update (rhs, 0, RealArray.sub (rhs, 0) + dtStep * RealArray.sub (lo, 0) * bL)
          val () = RealArray.update (rhs, m - 1, RealArray.sub (rhs, m - 1) + dtStep * RealArray.sub (hi, m - 1) * bU)
        in
          if american then
            solvePsorTridiag (ctx, a, b, c, rhs, payInt, vPrev, #psorOmega opts, #psorTol opts, #psorMaxIter opts)
          else
            PdeInternal.solveTridiag (ctx, a, b, c, rhs)
        end

      (* Solve one Crank-Nicolson step *)
      fun crankNicolsonStep (tauPrev : real, tauNext : real, dtStep : real, vPrev : RealArray.array) : RealArray.array =
        let
          val halfDt = 0.5 * dtStep
          val (lo0, di0, hi0) = buildOperator tauPrev
          val (lo1, di1, hi1) = buildOperator tauNext
          val bL0 = lowerBc tauPrev  val bU0 = upperBc tauPrev
          val bL1 = lowerBc tauNext  val bU1 = upperBc tauNext
          val a = RealArray.tabulate (m, fn k => if k = 0 then 0.0 else ~(halfDt * RealArray.sub (lo1, k)))
          val b = RealArray.tabulate (m, fn k => 1.0 - halfDt * RealArray.sub (di1, k))
          val c = RealArray.tabulate (m, fn k => if k = m - 1 then 0.0 else ~(halfDt * RealArray.sub (hi1, k)))
          val rhs = RealArray.tabulate (m, fn k =>
            let
              val vm = if k = 0 then bL0 else RealArray.sub (vPrev, k - 1)
              val vc = RealArray.sub (vPrev, k)
              val vp = if k = m - 1 then bU0 else RealArray.sub (vPrev, k + 1)
            in
              vc + halfDt * (RealArray.sub (lo0, k) * vm + RealArray.sub (di0, k) * vc + RealArray.sub (hi0, k) * vp)
            end)
          val () = RealArray.update (rhs, 0, RealArray.sub (rhs, 0) + halfDt * RealArray.sub (lo1, 0) * bL1)
          val () = RealArray.update (rhs, m - 1, RealArray.sub (rhs, m - 1) + halfDt * RealArray.sub (hi1, m - 1) * bU1)
        in
          if american then
            solvePsorTridiag (ctx, a, b, c, rhs, payInt, vPrev, #psorOmega opts, #psorTol opts, #psorMaxIter opts)
          else
            PdeInternal.solveTridiag (ctx, a, b, c, rhs)
        end

      (* Solve one BDF2 step: (3/2 I - dt * L(tauNext)) vNext = 2 vPrev - 1/2 vPrev2 + dt * bc *)
      fun bdf2Step (tauNext : real, dtStep : real, vPrev : RealArray.array, vPrev2 : RealArray.array) : RealArray.array =
        let
          val (lo, di, hi) = buildOperator tauNext
          val bL = lowerBc tauNext
          val bU = upperBc tauNext
          val a = RealArray.tabulate (m, fn k => if k = 0 then 0.0 else ~(dtStep * RealArray.sub (lo, k)))
          val b = RealArray.tabulate (m, fn k => 1.5 - dtStep * RealArray.sub (di, k))
          val c = RealArray.tabulate (m, fn k => if k = m - 1 then 0.0 else ~(dtStep * RealArray.sub (hi, k)))
          val rhs = RealArray.tabulate (m, fn k =>
            2.0 * RealArray.sub (vPrev, k) - 0.5 * RealArray.sub (vPrev2, k))
          val () = RealArray.update (rhs, 0, RealArray.sub (rhs, 0) + dtStep * RealArray.sub (lo, 0) * bL)
          val () = RealArray.update (rhs, m - 1, RealArray.sub (rhs, m - 1) + dtStep * RealArray.sub (hi, m - 1) * bU)
        in
          if american then
            solvePsorTridiag (ctx, a, b, c, rhs, payInt, vPrev, #psorOmega opts, #psorTol opts, #psorMaxIter opts)
          else
            PdeInternal.solveTridiag (ctx, a, b, c, rhs)
        end

      val nTime = #numTime opts
      val dt = maturity / Real.fromInt nTime
      val v0 = RealArray.tabulate (m, fn k => RealVector.sub (payInt, k))

      val (vFinalInt, vPrevInt, lastDt, totalSteps) =
        case #scheme opts of
          CrankNicolsonRannacher =>
            let
              (* 4 Rannacher half-steps covering the first 2 full time steps *)
              val halfDt = 0.5 * dt
              val vR1 = implicitEulerStep (halfDt, halfDt, v0)
              val vR2 = implicitEulerStep (dt, halfDt, vR1)
              val vR3 = implicitEulerStep (1.5 * dt, halfDt, vR2)
              val vR4 = implicitEulerStep (2.0 * dt, halfDt, vR3)
              fun cnLoop (step, vCur, vLast) =
                if step >= nTime then (vCur, vLast, dt, nTime + 2)
                else
                  let
                    val tauPrev = Real.fromInt step * dt
                    val tauNext = if step = nTime - 1 then maturity else tauPrev + dt
                    val vNext = crankNicolsonStep (tauPrev, tauNext, tauNext - tauPrev, vCur)
                  in
                    cnLoop (step + 1, vNext, vCur)
                  end
            in
              cnLoop (2, vR4, vR2)
            end
        | Bdf2 =>
            let
              (* 2 implicit Euler half-steps for step 1, then BDF2 for steps 2..nTime *)
              val halfDt = 0.5 * dt
              val vHalf = implicitEulerStep (halfDt, halfDt, v0)
              val v1 = implicitEulerStep (dt, halfDt, vHalf)
              fun bdfLoop (step, vCur, vOld) =
                if step >= nTime then (vCur, vOld, dt, nTime + 1)
                else
                  let
                    val tauNext = if step = nTime - 1 then maturity else Real.fromInt (step + 1) * dt
                    val vNext = bdf2Step (tauNext, dt, vCur, vOld)
                  in
                    bdfLoop (step + 1, vNext, vCur)
                  end
            in
              bdfLoop (1, v1, v0)
            end

      fun assembleFull (tau : real, vInt : RealArray.array) : RealVector.vector =
        RealVector.tabulate (n, fn i =>
          if i = 0 then lowerBc tau
          else if i = n - 1 then upperBc tau
          else RealArray.sub (vInt, i - 1))

      val vFinalFull = assembleFull (maturity, vFinalInt)
      val vPrevFull = assembleFull (maturity - lastDt, vPrevInt)
      val (deltaGrid, gammaGrid) = computeSpotGreeks (sGrid, vFinalFull)
      val (price, delta, gamma) = interpQuadSpot (sGrid, vFinalFull, spot)
      val (pricePrev, _, _) = interpQuadSpot (sGrid, vPrevFull, spot)
      val theta = ~(price - pricePrev) / lastDt
    in
      {
        scheme = #scheme opts,
        spotGrid = sGrid,
        values = vFinalFull,
        deltaGrid = deltaGrid,
        gammaGrid = gammaGrid,
        price = price,
        delta = delta,
        gamma = gamma,
        theta = theta,
        steps = totalSteps,
        gridSize = n
      }
    end

  fun solveGeneralPde (opts : pde_options)
                      {spot, sMin, sMax, maturity, rate, dividend, volatility,
                       payoff, lowerBc, upperBc, american} : pde_result =
    let
      val ctx = "PdeBlackScholes.solveGeneralPde"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val () = checkPdeOpts (ctx, opts, lim)
      val () = PdeInternal.checkSpan (ctx ^ " spot domain", sMin, sMax)
      val () = PdeInternal.checkFiniteReal (ctx ^ " spot", spot)
      val () = PdeInternal.checkFiniteReal (ctx ^ " maturity", maturity)
      val () =
        if spot < sMin orelse spot > sMax then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": spot must lie inside [sMin, sMax]")
        else if maturity <= 0.0 then
          PdeError.fail (PdeError.InvalidDomain, ctx ^ ": maturity must be positive")
        else ()
      val sGrid = buildSpotGrid (sMin, sMax, #numSpot opts, NONE)
    in
      solveGeneralWithGrid (ctx, opts, sGrid, spot, maturity, rate, dividend, volatility,
        payoff, lowerBc, upperBc, american)
    end

  fun solvePde (opts : pde_options)
               {kind : option_kind, style : exercise_style, barrier : barrier_spec, params : market_params} : pde_result =
    let
      val ctx = "PdeBlackScholes.solvePde"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val () = checkPdeOpts (ctx, opts, lim)
      val () = checkMarketParams (ctx, params)
      val s0 = #spot params
      val k = #strike params
      val tMat = #maturity params
      val r = #rate params
      val q = #dividend params
      val vol = #volatility params
      val isAmer = case style of American => true | European => false

      fun vanillaPayoff s =
        case kind of Call => Real.max (s - k, 0.0) | Put => Real.max (k - s, 0.0)

      val sMaxDefault =
        Real.max (#sMaxFactor opts * k,
          Real.max (3.0 * s0, s0 * Math.exp (Real.max (0.0, r - q) * tMat + 4.5 * vol * Math.sqrt tMat)))

      val (sMin, sMax, lowerBc, upperBc) =
        case barrier of
          NoBarrier =>
            let
              fun loBc tau =
                case kind of
                  Call => 0.0
                | Put => if isAmer then k else k * Math.exp (~r * tau)
              fun hiBc tau =
                case kind of
                  Call => if isAmer then Real.max (sMaxDefault - k, 0.0)
                          else sMaxDefault * Math.exp (~q * tau) - k * Math.exp (~r * tau)
                | Put => 0.0
            in (0.0, sMaxDefault, loBc, hiBc) end
        | DownAndOut {barrier = b, rebate = reb} =>
            let
              val () = (PdeInternal.checkFiniteReal (ctx ^ " barrier", b);
                        PdeInternal.checkFiniteReal (ctx ^ " rebate", reb))
              val () =
                if b <= 0.0 orelse b >= s0 then
                  PdeError.fail (PdeError.InvalidBoundary, ctx ^ ": DownAndOut barrier must satisfy 0 < barrier < spot")
                else ()
              fun hiBc tau =
                case kind of
                  Call => if isAmer then Real.max (sMaxDefault - k, 0.0)
                          else sMaxDefault * Math.exp (~q * tau) - k * Math.exp (~r * tau)
                | Put => 0.0
            in (b, sMaxDefault, fn _ => reb, hiBc) end
        | UpAndOut {barrier = b, rebate = reb} =>
            let
              val () = (PdeInternal.checkFiniteReal (ctx ^ " barrier", b);
                        PdeInternal.checkFiniteReal (ctx ^ " rebate", reb))
              val () =
                if b <= s0 then
                  PdeError.fail (PdeError.InvalidBoundary, ctx ^ ": UpAndOut barrier must satisfy barrier > spot")
                else ()
              fun loBc tau =
                case kind of
                  Call => 0.0
                | Put => if isAmer then k else k * Math.exp (~r * tau)
            in (0.0, b, loBc, fn _ => reb) end
        | DoubleKnockOut {lower, upper, lowerRebate, upperRebate} =>
            let
              val () = (
                PdeInternal.checkFiniteReal (ctx ^ " lower", lower);
                PdeInternal.checkFiniteReal (ctx ^ " upper", upper);
                PdeInternal.checkFiniteReal (ctx ^ " lowerRebate", lowerRebate);
                PdeInternal.checkFiniteReal (ctx ^ " upperRebate", upperRebate)
              )
              val () =
                if lower <= 0.0 orelse lower >= s0 orelse upper <= s0 then
                  PdeError.fail (PdeError.InvalidBoundary, ctx ^ ": DoubleKnockOut requires 0 < lower < spot < upper")
                else ()
            in (lower, upper, fn _ => lowerRebate, fn _ => upperRebate) end

      val sGrid = buildSpotGrid (sMin, sMax, #numSpot opts, SOME k)
    in
      solveGeneralWithGrid (ctx, opts, sGrid, s0, tMat,
        fn _ => r, fn _ => q, fn _ => vol, vanillaPayoff, lowerBc, upperBc, isAmer)
    end

  (* ---- Closed-Form Analytic Black-Scholes & Reiner-Rubinstein Single-Barrier (d03nd) ---- *)

  fun bsmVanillaPrice (kind : option_kind, s : real, k : real, t : real, r : real, q : real, vol : real) : real =
    let
      val srt = vol * Math.sqrt t
      val d1 = (Math.ln (s / k) + (r - q + 0.5 * vol * vol) * t) / srt
      val d2 = d1 - srt
      val dfQ = Math.exp (~q * t)
      val dfR = Math.exp (~r * t)
    in
      case kind of
        Call => s * dfQ * normCdf d1 - k * dfR * normCdf d2
      | Put => k * dfR * normCdf (~d2) - s * dfQ * normCdf (~d1)
    end

  fun singleBarrierPrice (kind : option_kind, isDown : bool, h : real, reb : real,
                          s : real, k : real, t : real, r : real, q : real, vol : real) : real =
    let
      val b = r - q
      val sig2 = vol * vol
      val srt = vol * Math.sqrt t
      val mu = (b - 0.5 * sig2) / sig2
      val lam = Math.sqrt (mu * mu + 2.0 * r / sig2)
      val phi = case kind of Call => 1.0 | Put => ~1.0
      val eta = if isDown then 1.0 else ~1.0
      val x1 = Math.ln (s / k) / srt + (1.0 + mu) * srt
      val x2 = Math.ln (s / h) / srt + (1.0 + mu) * srt
      val y1 = Math.ln (h * h / (s * k)) / srt + (1.0 + mu) * srt
      val y2 = Math.ln (h / s) / srt + (1.0 + mu) * srt
      val z = Math.ln (h / s) / srt + lam * srt
      val dfQ = Math.exp (~q * t)
      val dfR = Math.exp (~r * t)
      val hs = h / s
      val hs2m = Math.pow (hs, 2.0 * mu)
      val hs2mp2 = hs2m * hs * hs

      val aTerm = phi * s * dfQ * normCdf (phi * x1) - phi * k * dfR * normCdf (phi * x1 - phi * srt)
      val bTerm = phi * s * dfQ * normCdf (phi * x2) - phi * k * dfR * normCdf (phi * x2 - phi * srt)
      val cTerm = phi * s * dfQ * hs2mp2 * normCdf (eta * y1) - phi * k * dfR * hs2m * normCdf (eta * y1 - eta * srt)
      val dTerm = phi * s * dfQ * hs2mp2 * normCdf (eta * y2) - phi * k * dfR * hs2m * normCdf (eta * y2 - eta * srt)
      val fReb =
        if Real.abs reb <= 1.0e~30 then 0.0
        else reb * (Math.pow (hs, mu + lam) * normCdf (eta * z)
                  + Math.pow (hs, mu - lam) * normCdf (eta * z - 2.0 * eta * lam * srt))
    in
      case (kind, isDown) of
        (Call, true) => (if k > h then aTerm - cTerm else bTerm - dTerm) + fReb
      | (Put, true) => (if k > h then aTerm - bTerm + cTerm - dTerm else 0.0) + fReb
      | (Call, false) => (if k > h then 0.0 else aTerm - bTerm + cTerm - dTerm) + fReb
      | (Put, false) => (if k > h then bTerm - dTerm else aTerm - cTerm) + fReb
    end

  fun analytic {kind : option_kind, barrier : barrier_spec, params : market_params} : greeks =
    let
      val ctx = "PdeBlackScholes.analytic"
      val () = checkMarketParams (ctx, params)
      val s = #spot params
      val k = #strike params
      val t = #maturity params
      val r = #rate params
      val q = #dividend params
      val vol = #volatility params
    in
      case barrier of
        NoBarrier =>
          let
            val sqrtT = Math.sqrt t
            val srt = vol * sqrtT
            val d1 = (Math.ln (s / k) + (r - q + 0.5 * vol * vol) * t) / srt
            val d2 = d1 - srt
            val dfQ = Math.exp (~q * t)
            val dfR = Math.exp (~r * t)
            val pdf1 = normPdf d1
            val price = bsmVanillaPrice (kind, s, k, t, r, q, vol)
            val delta =
              case kind of
                Call => dfQ * normCdf d1
              | Put => dfQ * (normCdf d1 - 1.0)
            val gamma = dfQ * pdf1 / (s * srt)
            val vega = s * dfQ * pdf1 * sqrtT
            val theta =
              case kind of
                Call => ~(s * dfQ * pdf1 * vol / (2.0 * sqrtT)) - r * k * dfR * normCdf d2 + q * s * dfQ * normCdf d1
              | Put => ~(s * dfQ * pdf1 * vol / (2.0 * sqrtT)) + r * k * dfR * normCdf (~d2) - q * s * dfQ * normCdf (~d1)
            val rho =
              case kind of
                Call => k * t * dfR * normCdf d2
              | Put => ~(k * t * dfR * normCdf (~d2))
          in
            {price = price, delta = delta, gamma = gamma, vega = vega, theta = theta, rho = rho}
          end
      | DownAndOut {barrier = h, rebate = reb} =>
          let
            val () = if h <= 0.0 orelse h >= s then
                       PdeError.fail (PdeError.InvalidBoundary, ctx ^ ": DownAndOut requires 0 < barrier < spot")
                     else ()
            fun pFn (s', t', r', v') = singleBarrierPrice (kind, true, h, reb, s', k, t', r', q, v')
            val price = pFn (s, t, r, vol)
            val ds = Real.min (0.25 * (s - h), 1.0e~4 * s)
            val dt = Real.min (0.25 * t, 1.0e~5 * t)
            val dSig = 1.0e~4 * vol
            val dR = 1.0e~4
            val pUp = pFn (s + ds, t, r, vol)
            val pDn = pFn (s - ds, t, r, vol)
          in
            {
              price = price,
              delta = (pUp - pDn) / (2.0 * ds),
              gamma = (pUp - 2.0 * price + pDn) / (ds * ds),
              vega = (pFn (s, t, r, vol + dSig) - pFn (s, t, r, vol - dSig)) / (2.0 * dSig),
              theta = ~(pFn (s, t + dt, r, vol) - pFn (s, t - dt, r, vol)) / (2.0 * dt),
              rho = (pFn (s, t, r + dR, vol) - pFn (s, t, r - dR, vol)) / (2.0 * dR)
            }
          end
      | UpAndOut {barrier = h, rebate = reb} =>
          let
            val () = if h <= s then
                       PdeError.fail (PdeError.InvalidBoundary, ctx ^ ": UpAndOut requires barrier > spot")
                     else ()
            fun pFn (s', t', r', v') = singleBarrierPrice (kind, false, h, reb, s', k, t', r', q, v')
            val price = pFn (s, t, r, vol)
            val ds = Real.min (0.25 * (h - s), 1.0e~4 * s)
            val dt = Real.min (0.25 * t, 1.0e~5 * t)
            val dSig = 1.0e~4 * vol
            val dR = 1.0e~4
            val pUp = pFn (s + ds, t, r, vol)
            val pDn = pFn (s - ds, t, r, vol)
          in
            {
              price = price,
              delta = (pUp - pDn) / (2.0 * ds),
              gamma = (pUp - 2.0 * price + pDn) / (ds * ds),
              vega = (pFn (s, t, r, vol + dSig) - pFn (s, t, r, vol - dSig)) / (2.0 * dSig),
              theta = ~(pFn (s, t + dt, r, vol) - pFn (s, t - dt, r, vol)) / (2.0 * dt),
              rho = (pFn (s, t, r + dR, vol) - pFn (s, t, r - dR, vol)) / (2.0 * dR)
            }
          end
      | DoubleKnockOut _ =>
          PdeError.fail (PdeError.InvalidConfig, ctx ^ ": use solvePde for DoubleKnockOut barrier options")
    end

  (* ---- Vecer (2001) Exact 1D PDE for Arithmetic Average-Price Asian Options (d03ne) ---- *)

  fun geometricAsianPrice (kind : option_kind, strikeType : asian_strike, p : market_params) : real =
    let
      val s = #spot p  val k = #strike p  val t = #maturity p
      val r = #rate p  val q = #dividend p  val vol = #volatility p
    in
      case strikeType of
        FixedStrike =>
          let
            val sigG = vol / Math.sqrt 3.0
            val bG = 0.5 * (r - q - vol * vol / 6.0)
            val srt = sigG * Math.sqrt t
            val d1 = (Math.ln (s / k) + (bG + 0.5 * sigG * sigG) * t) / srt
            val d2 = d1 - srt
            val dfR = Math.exp (~r * t)
            val fG = s * Math.exp ((bG - r) * t)
          in
            case kind of
              Call => fG * normCdf d1 - k * dfR * normCdf d2
            | Put => k * dfR * normCdf (~d2) - fG * normCdf (~d1)
          end
      | FloatingStrike =>
          (* Kemna-Vorst / Conze-Viswanathan exact continuous geometric floating Asian *)
          let
            val sigG = vol / Math.sqrt 3.0
            val bG = 0.5 * (r - q - vol * vol / 6.0)
            val sigRel = vol / Math.sqrt 3.0
            val srt = sigRel * Math.sqrt t
            val muRel = (r - q - bG) * t
            val d1 = (muRel + 0.5 * sigRel * sigRel * t) / srt
            val d2 = d1 - srt
            val termS = s * Math.exp (~q * t)
            val termG = s * Math.exp ((bG - r) * t)
          in
            case kind of
              Call => termS * normCdf d1 - termG * normCdf d2
            | Put => termG * normCdf (~d2) - termS * normCdf (~d1)
          end
    end

  fun solveAveragePrice (opts : pde_options)
                        {kind : option_kind, strikeType : asian_strike, params : market_params} : asian_result =
    let
      val ctx = "PdeBlackScholes.solveAveragePrice"
      val lim = PdeInternal.resolveLimits (#limits opts)
      val () = checkPdeOpts (ctx, opts, lim)
      val () = checkMarketParams (ctx, params)
      val s0 = #spot params
      val k = #strike params
      val tMat = #maturity params
      val r = #rate params
      val qd = #dividend params
      val vol = #volatility params

      (* Vecer trading strategy q(t) = (exp(-qd*(T-t)) - exp(-r*(T-t))) / ((r - qd) * T),
         and numeraire-adjusted qTilde(t) = exp(-qd*t) * q(t). *)
      fun qStrategy (t : real) : real =
        let val rem = tMat - t
            val diff = r - qd
        in
          if Real.abs diff <= 1.0e~10 then
            (rem / tMat) * Math.exp (~r * rem)
          else
            (Math.exp (~qd * rem) - Math.exp (~r * rem)) / (diff * tMat)
        end

      fun qTilde (t : real) : real = Math.exp (~qd * t) * qStrategy t

      val q0 = qStrategy 0.0
      val (z0, zStrike, isCallInZ) =
        case strikeType of
          FixedStrike =>
            (q0 - Math.exp (~r * tMat) * (k / s0), 0.0, case kind of Call => true | Put => false)
        | FloatingStrike =>
            (* Floating Call: (S_T - A_T)^+ = e^{qd T} S_T (e^{-qd T} - Z_T)^+;
               Floating Put:  (A_T - S_T)^+ = e^{qd T} S_T (Z_T - e^{-qd T})^+ *)
            (q0, Math.exp (~qd * tMat), case kind of Call => false | Put => true)

      val spread = Real.max (1.5, 4.5 * vol * Math.sqrt tMat + Real.abs (z0 - zStrike) + 1.0)
      val zMin = Real.min (z0, zStrike) - spread
      val zMax = Real.max (z0, zStrike) + spread
      val nz = #numSpot opts
      val nt = #numTime opts
      val zGrid = buildSpotGrid (zMin, zMax, nz, SOME zStrike)
      val m = nz - 2

      fun payoffZ (z : real) : real =
        if isCallInZ then Real.max (z - zStrike, 0.0) else Real.max (zStrike - z, 0.0)

      fun lowerBcZ () : real = if isCallInZ then 0.0 else zStrike - zMin
      fun upperBcZ () : real = if isCallInZ then zMax - zStrike else 0.0

      (* Backward PDE in tau = T - t: u_tau = 0.5 * vol^2 * (z - qTilde(T - tau))^2 * u_zz *)
      fun buildOp (tau : real) : RealArray.array * RealArray.array * RealArray.array =
        let
          val qt = qTilde (tMat - tau)
          val lo = RealArray.array (m, 0.0)
          val di = RealArray.array (m, 0.0)
          val hi = RealArray.array (m, 0.0)
          fun lp j =
            if j >= m then ()
            else
              let
                val i = j + 1
                val z = RealVector.sub (zGrid, i)
                val hL = z - RealVector.sub (zGrid, i - 1)
                val hR = RealVector.sub (zGrid, i + 1) - z
                val hs = hL + hR
                val d = 0.5 * vol * vol * (z - qt) * (z - qt)
                val cL = 2.0 * d / (hL * hs)
                val cR = 2.0 * d / (hR * hs)
                val cC = ~(2.0 * d / (hL * hR))
              in
                RealArray.update (lo, j, cL);
                RealArray.update (di, j, cC);
                RealArray.update (hi, j, cR);
                lp (j + 1)
              end
          val () = lp 0
        in (lo, di, hi) end

      val bL = lowerBcZ ()
      val bU = upperBcZ ()

      fun ieStep (tauNext : real, dtStep : real, vPrev : RealArray.array) : RealArray.array =
        let
          val (lo, di, hi) = buildOp tauNext
          val a = RealArray.tabulate (m, fn j => if j = 0 then 0.0 else ~(dtStep * RealArray.sub (lo, j)))
          val b = RealArray.tabulate (m, fn j => 1.0 - dtStep * RealArray.sub (di, j))
          val c = RealArray.tabulate (m, fn j => if j = m - 1 then 0.0 else ~(dtStep * RealArray.sub (hi, j)))
          val rhs = RealArray.tabulate (m, fn j => RealArray.sub (vPrev, j))
          val () = RealArray.update (rhs, 0, RealArray.sub (rhs, 0) + dtStep * RealArray.sub (lo, 0) * bL)
          val () = RealArray.update (rhs, m - 1, RealArray.sub (rhs, m - 1) + dtStep * RealArray.sub (hi, m - 1) * bU)
        in PdeInternal.solveTridiag (ctx, a, b, c, rhs) end

      fun cnStep (tauPrev : real, tauNext : real, dtStep : real, vPrev : RealArray.array) : RealArray.array =
        let
          val halfDt = 0.5 * dtStep
          val (lo0, di0, hi0) = buildOp tauPrev
          val (lo1, di1, hi1) = buildOp tauNext
          val a = RealArray.tabulate (m, fn j => if j = 0 then 0.0 else ~(halfDt * RealArray.sub (lo1, j)))
          val b = RealArray.tabulate (m, fn j => 1.0 - halfDt * RealArray.sub (di1, j))
          val c = RealArray.tabulate (m, fn j => if j = m - 1 then 0.0 else ~(halfDt * RealArray.sub (hi1, j)))
          val rhs = RealArray.tabulate (m, fn j =>
            let
              val vm = if j = 0 then bL else RealArray.sub (vPrev, j - 1)
              val vc = RealArray.sub (vPrev, j)
              val vp = if j = m - 1 then bU else RealArray.sub (vPrev, j + 1)
            in
              vc + halfDt * (RealArray.sub (lo0, j) * vm + RealArray.sub (di0, j) * vc + RealArray.sub (hi0, j) * vp)
            end)
          val () = RealArray.update (rhs, 0, RealArray.sub (rhs, 0) + halfDt * RealArray.sub (lo1, 0) * bL)
          val () = RealArray.update (rhs, m - 1, RealArray.sub (rhs, m - 1) + halfDt * RealArray.sub (hi1, m - 1) * bU)
        in PdeInternal.solveTridiag (ctx, a, b, c, rhs) end

      val dt = tMat / Real.fromInt nt
      val halfDt = 0.5 * dt
      val u0 = RealArray.tabulate (m, fn j => payoffZ (RealVector.sub (zGrid, j + 1)))
      val u1 = ieStep (halfDt, halfDt, u0)
      val u2 = ieStep (dt, halfDt, u1)
      val u3 = ieStep (1.5 * dt, halfDt, u2)
      val u4 = ieStep (2.0 * dt, halfDt, u3)

      fun cnLoop (step, uCur) =
        if step >= nt then uCur
        else
          let
            val tauPrev = Real.fromInt step * dt
            val tauNext = if step = nt - 1 then tMat else tauPrev + dt
          in
            cnLoop (step + 1, cnStep (tauPrev, tauNext, tauNext - tauPrev, uCur))
          end

      val uFinInt = cnLoop (2, u4)
      val uFinFull = RealVector.tabulate (nz, fn i =>
        if i = 0 then bL else if i = nz - 1 then bU else RealArray.sub (uFinInt, i - 1))

      val (uVal, duDz, d2uDz2) = interpQuadSpot (zGrid, uFinFull, z0)
      val price = s0 * uVal
      (* Exact chain rule for V(S) = S * u(z(S)) *)
      val (delta, gamma) =
        case strikeType of
          FixedStrike =>
            let
              val dfK = Math.exp (~r * tMat) * k
              (* dz/dS = +dfK / S^2, d2z/dS2 = -2 dfK / S^3 *)
              val d = uVal + (dfK / s0) * duDz
              val g = (dfK * dfK / (s0 * s0 * s0)) * d2uDz2
            in (d, g) end
        | FloatingStrike =>
            (* Linearly homogeneous in S: V(S) = S * u(q0) *)
            (uVal, 0.0)
    in
      {
        price = price,
        delta = delta,
        gamma = gamma,
        geometricLowerBound = geometricAsianPrice (kind, strikeType, params),
        steps = nt + 2,
        gridSize = nz
      }
    end
end
