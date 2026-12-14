(* Reproducible arbitrage-free synthetic market data generators seeded by
   `Random.gen`: Nelson-Siegel-Svensson yield curves, SVI equity smirks, SABR
   FX/IR smiles, rating-tiered CDS curves, PSD cross-asset correlation matrices,
   historical fixing paths, and a standard multi-currency environment
   (docs/plans/lib/finance.md, M4). *)

(* Implements: SYNTHETIC_MARKET *)
structure SyntheticMarket :> SYNTHETIC_MARKET =
struct
  datatype curve_shape =
      NormalUpward
    | InvertedCurve
    | HumpedCurve
    | LowRateCurve

  datatype credit_tier =
      TierAAA
    | TierAA
    | TierA
    | TierBBB
    | TierBB
    | TierB
    | TierCCC

  type nss_params = {
    beta0 : real,
    beta1 : real,
    beta2 : real,
    beta3 : real,
    tau1 : real,
    tau2 : real
  }

  val stdNormal : Dist.t = Dist.Normal {mu = 0.0, sigma = 1.0}
  val maxFixingDays : int = 50000

  fun fail (whereName : string, msg : string) : 'a =
    raise Money.FinanceError ("SyntheticMarket." ^ whereName ^ ": " ^ msg)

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

  fun drawSignedUnit (g : Random.gen) : real * Random.gen =
    let
      val (u, g1) = Random.real g
    in
      (2.0 * u - 1.0, g1)
    end

  fun drawNormal (g : Random.gen) : real * Random.gen =
    let
      val (u1Raw, g1) = Random.real g
      val (u2, g2) = Random.real g1
      val u1 = Real.max (1.0e~15, u1Raw)
      val r = Math.sqrt (~2.0 * Math.ln u1)
      val z = r * Math.cos (2.0 * Math.pi * u2)
    in
      (z, g2)
    end

  (* ---- Nelson-Siegel-Svensson Parametric Zero Curve ---- *)

  fun defaultNss (shape : curve_shape) : nss_params =
    case shape of
      NormalUpward =>
        {beta0 = 0.052, beta1 = ~0.017, beta2 = 0.008, beta3 = 0.005, tau1 = 1.5, tau2 = 4.0}
    | InvertedCurve =>
        {beta0 = 0.038, beta1 = 0.015, beta2 = ~0.006, beta3 = 0.004, tau1 = 1.2, tau2 = 3.5}
    | HumpedCurve =>
        {beta0 = 0.040, beta1 = ~0.010, beta2 = 0.035, beta3 = 0.010, tau1 = 1.5, tau2 = 3.0}
    | LowRateCurve =>
        {beta0 = 0.012, beta1 = ~0.010, beta2 = 0.004, beta3 = 0.002, tau1 = 2.0, tau2 = 5.0}

  (* Smooth (1 - exp(-x)) / x without 0/0 cancellation near x = 0. *)
  fun nssLoad1 (x : real) : real =
    if Real.abs x < 1.0e~4 then
      1.0 - x * (0.5 - x * (1.0 / 6.0 - x * (1.0 / 24.0 - x * (1.0 / 120.0 - x / 720.0))))
    else
      (1.0 - Math.exp (~x)) / x

  (* Smooth (1 - exp(-x)) / x - exp(-x) without 0/0 cancellation near x = 0. *)
  fun nssLoad2 (x : real) : real =
    if Real.abs x < 1.0e~4 then
      x * (0.5 - x * (1.0 / 3.0 - x * (1.0 / 8.0 - x * (1.0 / 30.0 - x / 144.0))))
    else
      let val e = Math.exp (~x)
      in (1.0 - e) / x - e end

  fun nssZeroRate ({beta0, beta1, beta2, beta3, tau1, tau2} : nss_params) (tYears : real) : real =
    let
      val whereName = "nssZeroRate"
      val _ = checkFinite (whereName, "beta0", beta0)
      val _ = checkFinite (whereName, "beta1", beta1)
      val _ = checkFinite (whereName, "beta2", beta2)
      val _ = checkFinite (whereName, "beta3", beta3)
      val t1 = checkPos (whereName, "tau1", tau1)
      val t2 = checkPos (whereName, "tau2", tau2)
      val t = checkNonNeg (whereName, "tYears", tYears)
      val x1 = t / t1
      val x2 = t / t2
      val res = beta0 + beta1 * nssLoad1 x1 + beta2 * nssLoad2 x1 + beta3 * nssLoad2 x2
    in
      checkFinite (whereName, "zeroRate", res)
    end

  (* ---- Yield Curve Helper Generation ---- *)

  fun activeSchedulePeriods (
      whereName : string,
      anchor : CivilDate.t,
      dc : BusinessCalendar.day_count,
      dates : CivilDate.t list
    ) : (CivilDate.t * CivilDate.t * real) list =
    let
      fun go (ds, acc) =
        case ds of
          [] => List.rev acc
        | [_] => List.rev acc
        | d1 :: (rest as d2 :: _) =>
            if CivilDate.compare (d2, anchor) = GREATER then
              let
                val tau =
                  (BusinessCalendar.yearFraction dc (d1, d2))
                  handle CivilDate.CalendarError msg => fail (whereName, msg)
              in
                go (rest, (d1, d2, tau) :: acc)
              end
            else go (rest, acc)
    in
      go (dates, [])
    end

  fun genYieldHelpers (
      {asOf, currency, calendar, shape, iborBasisBps, jitterBps} : {
        asOf : CivilDate.t,
        currency : Money.currency,
        calendar : BusinessCalendar.t,
        shape : curve_shape,
        iborBasisBps : real option,
        jitterBps : real
      }
    ) (rng : Random.gen) : YieldCurve.rate_helper list * Random.gen =
    let
      val whereName = "genYieldHelpers"
      val jit = checkNonNeg (whereName, "jitterBps", jitterBps)
      val () = if jit > 500.0 then fail (whereName, "jitterBps exceeds 500.0") else ()
      val basisDec =
        case iborBasisBps of
          NONE => 0.0
        | SOME b => checkFinite (whereName, "iborBasisBps", b) * 1.0e~4
      val isProj = Option.isSome iborBasisBps
      val params = defaultNss shape
      val curveDc = BusinessCalendar.Act365Fixed
      val depDc =
        if Money.currencyCode currency = "GBP" then BusinessCalendar.Act365Fixed
        else BusinessCalendar.Act360

      fun tCurve d =
        if CivilDate.compare (d, asOf) <> GREATER then 0.0
        else
          (BusinessCalendar.yearFraction curveDc (asOf, d))
          handle CivilDate.CalendarError msg => fail (whereName, msg)

      fun dfDisc d =
        let val t = tCurve d
        in Math.exp (~(nssZeroRate params t) * t) end

      fun dfProj d =
        let val t = tCurve d
        in Math.exp (~(nssZeroRate params t + basisDec) * t) end

      fun advTenor ten =
        (BusinessCalendar.advanceTenor (calendar, BusinessCalendar.ModifiedFollowing) (asOf, ten))
        handle CivilDate.CalendarError msg => fail (whereName, msg)

      fun genSched spec =
        (BusinessCalendar.generateSchedule spec)
        handle CivilDate.CalendarError msg => fail (whereName, msg)

      val depTenors : (string * BusinessCalendar.tenor) list = [
        ("1M", BusinessCalendar.TenorMonths 1),
        ("3M", BusinessCalendar.TenorMonths 3),
        ("6M", BusinessCalendar.TenorMonths 6)
      ]

      fun buildDeps ([], g, acc) = (List.rev acc, g)
        | buildDeps ((lbl, ten) :: rest, g, acc) =
            let
              val mat = advTenor ten
              val tau =
                (BusinessCalendar.yearFraction depDc (asOf, mat))
                handle CivilDate.CalendarError msg => fail (whereName, msg)
              val pMat = dfProj mat
              val parRate = (1.0 / pMat - 1.0) / tau
              val (u, g1) = drawSignedUnit g
              val rRaw = parRate + u * jit * 1.0e~4
              val rSafe = Real.max (rRaw, ~0.8 / tau)
              val h = YieldCurve.DepositHelper {
                tenorLabel = lbl,
                startDate = asOf,
                maturity = mat,
                rate = rSafe,
                dayCount = depDc
              }
            in
              buildDeps (rest, g1, h :: acc)
            end

      val swapYears : (string * int) list = [
        ("1Y", 1), ("2Y", 2), ("3Y", 3), ("5Y", 5),
        ("7Y", 7), ("10Y", 10), ("20Y", 20), ("30Y", 30)
      ]

      fun buildSwaps ([], g, acc) = (List.rev acc, g)
        | buildSwaps ((lbl, yrs) :: rest, g, acc) =
            let
              val mat = advTenor (BusinessCalendar.TenorYears yrs)
              val (u, g1) = drawSignedUnit g
              val jitter = u * jit * 1.0e~4
            in
              if not isProj then
                let
                  val sched : BusinessCalendar.schedule_spec = {
                    effective = asOf,
                    termination = mat,
                    tenor = BusinessCalendar.TenorYears 1,
                    calendar = calendar,
                    roll = BusinessCalendar.ModifiedFollowing,
                    stub = BusinessCalendar.ShortFront,
                    endOfMonth = false,
                    maxPeriods = 200
                  }
                  val dates = genSched sched
                  val periods = activeSchedulePeriods (whereName, asOf, curveDc, dates)
                  val annuity =
                    List.foldl (fn ((_, d2, tau), a) => a + tau * dfDisc d2) 0.0 periods
                  val floatStart =
                    case periods of
                      (d1, _, _) :: _ => CivilDate.max (d1, asOf)
                    | [] => asOf
                  val lastMat =
                    List.foldl (fn ((_, d2, _), _) => d2) mat periods
                  val parRate = (dfDisc floatStart - dfDisc lastMat) / annuity
                  val h = YieldCurve.OisSwapHelper {
                    tenorLabel = lbl,
                    schedule = sched,
                    fixedRate = parRate + jitter,
                    fixedDayCount = curveDc,
                    floatDayCount = curveDc
                  }
                in
                  buildSwaps (rest, g1, h :: acc)
                end
              else
                let
                  val fixSched : BusinessCalendar.schedule_spec = {
                    effective = asOf,
                    termination = mat,
                    tenor = BusinessCalendar.TenorMonths 6,
                    calendar = calendar,
                    roll = BusinessCalendar.ModifiedFollowing,
                    stub = BusinessCalendar.ShortFront,
                    endOfMonth = false,
                    maxPeriods = 200
                  }
                  val fltSched : BusinessCalendar.schedule_spec = {
                    effective = asOf,
                    termination = mat,
                    tenor = BusinessCalendar.TenorMonths 3,
                    calendar = calendar,
                    roll = BusinessCalendar.ModifiedFollowing,
                    stub = BusinessCalendar.ShortFront,
                    endOfMonth = false,
                    maxPeriods = 400
                  }
                  val fixPeriods = activeSchedulePeriods (whereName, asOf, curveDc, genSched fixSched)
                  val fltPeriods = activeSchedulePeriods (whereName, asOf, depDc, genSched fltSched)
                  val annuity =
                    List.foldl (fn ((_, d2, tau), a) => a + tau * dfDisc d2) 0.0 fixPeriods
                  val floatPv =
                    List.foldl (fn ((d1, d2, _), a) =>
                      let
                        val s = CivilDate.max (d1, asOf)
                      in
                        a + (dfProj s / dfProj d2 - 1.0) * dfDisc d2
                      end) 0.0 fltPeriods
                  val parRate = floatPv / annuity
                  val h = YieldCurve.IborSwapHelper {
                    tenorLabel = lbl,
                    fixedSchedule = fixSched,
                    floatSchedule = fltSched,
                    fixedRate = parRate + jitter,
                    fixedDayCount = curveDc,
                    floatDayCount = depDc
                  }
                in
                  buildSwaps (rest, g1, h :: acc)
                end
            end

      val (deps, g1) = buildDeps (depTenors, rng, [])
      val (swaps, g2) = buildSwaps (swapYears, g1, [])
    in
      (deps @ swaps, g2)
    end

  (* ---- Arbitrage-Free SSVI Equity Volatility Surface ---- *)

  (* Gatheral & Jacquier (2014) SSVI mapped losslessly to raw SVI slices.
     phi(theta) = eta / sqrt(theta * (1 + theta)) guarantees both Theorem 4.1
     (calendar-spread free) and Theorem 4.2 (butterfly free) across all k and T. *)
  fun genEquitySviSurface (
      {id, asOf, spot, rate, divYield, atmVol1Y, skew} : {
        id : string,
        asOf : CivilDate.t,
        spot : real,
        rate : real,
        divYield : real,
        atmVol1Y : real,
        skew : real
      }
    ) (rng : Random.gen) : VolSurface.t * Random.gen =
    let
      val whereName = "genEquitySviSurface"
      val () = if String.size id = 0 then fail (whereName, "id must be non-empty") else ()
      val s0 = checkPos (whereName, "spot", spot)
      val r = checkFinite (whereName, "rate", rate)
      val q = checkFinite (whereName, "divYield", divYield)
      val v1 = checkPos (whereName, "atmVol1Y", atmVol1Y)
      val sk = checkFinite (whereName, "skew", skew)
      val (uTilt, g1) = drawSignedUnit rng
      val termTilt = uTilt * 0.015

      val rho =
        if Real.abs sk < 1.0e~9 then 0.0
        else clamp (sk * 2.5, ~0.78, 0.78)
      val onePlusRho = 1.0 + Real.abs rho
      val etaMax = Real.min (1.8 / onePlusRho, Math.sqrt (3.5 / onePlusRho))
      val etaRaw =
        if Real.abs rho < 1.0e~6 then 0.35
        else Real.abs (2.0 * sk * Math.sqrt (1.0 + v1 * v1) / rho)
      val eta = clamp (etaRaw, 0.15, 0.90 * etaMax)
      val sqrtOneMinusRho2 = Math.sqrt (1.0 - rho * rho)

      val expiries = Vector.fromList [0.25, 0.5, 1.0, 2.0, 3.0, 5.0]
      val slices = Vector.map (fn t =>
        let
          val atmV = v1 * (1.0 + termTilt * (t - 1.0) / 5.0)
          val theta = t * atmV * atmV
          val phi = eta / Math.sqrt (theta * (1.0 + theta))
          val params : VolSurface.svi_params = {
            a = 0.5 * theta * (1.0 - rho * rho),
            b = 0.5 * theta * phi,
            rho = rho,
            m = ~rho / phi,
            sigma = sqrtOneMinusRho2 / phi
          }
          val fwd = s0 * Math.exp ((r - q) * t)
        in
          {expiry = t, forward = fwd, params = params}
        end) expiries

      val surf = VolSurface.fromSviSlices {
        id = id,
        asOf = asOf,
        dayCount = BusinessCalendar.Act365Fixed,
        slices = slices
      }
    in
      (surf, g1)
    end

  (* ---- Arbitrage-Free FX SABR Volatility Surface ---- *)

  fun strikeFromForwardDelta (forward : real, expiry : real, vol : real, d1 : real) : real =
    forward * Math.exp (~d1 * vol * Math.sqrt expiry + 0.5 * vol * vol * expiry)

  fun genFxSabrSurface (
      {id, asOf, spot, domRate, forRate, atmVol1Y, rr25, bf25} : {
        id : string,
        asOf : CivilDate.t,
        spot : real,
        domRate : real,
        forRate : real,
        atmVol1Y : real,
        rr25 : real,
        bf25 : real
      }
    ) (rng : Random.gen) : VolSurface.t * Random.gen =
    let
      val whereName = "genFxSabrSurface"
      val () = if String.size id = 0 then fail (whereName, "id must be non-empty") else ()
      val s0 = checkPos (whereName, "spot", spot)
      val rd = checkFinite (whereName, "domRate", domRate)
      val rf = checkFinite (whereName, "forRate", forRate)
      val vAtm = checkPos (whereName, "atmVol1Y", atmVol1Y)
      val rr = checkFinite (whereName, "rr25", rr25)
      val bf = checkFinite (whereName, "bf25", bf25)
      val v25C = checkPos (whereName, "vol25C", vAtm + bf + 0.5 * rr)
      val v25P = checkPos (whereName, "vol25P", vAtm + bf - 0.5 * rr)
      val (uTilt, g1) = drawSignedUnit rng
      val termTilt = uTilt * 0.012

      (* Calibrate exact beta = 1.0 SABR parameters on the 1Y 25D-put / ATM / 25D-call smile. *)
      val z25 = Dist.quantile stdNormal 0.25
      val f1 = s0 * Math.exp (rd - rf)
      val k25P = strikeFromForwardDelta (f1, 1.0, v25P, ~z25)
      val kAtm = strikeFromForwardDelta (f1, 1.0, vAtm, 0.0)
      val k25C = strikeFromForwardDelta (f1, 1.0, v25C, z25)
      val cal1Y = VolSurface.calibrateSabrSlice {
        expiry = 1.0,
        forward = f1,
        beta = 1.0,
        strikes = Vector.fromList [k25P, kAtm, k25C],
        vols = Vector.fromList [v25P, vAtm, v25C],
        quoteType = VolSurface.LognormalBlack
      }
      val p1 = #params cal1Y
      val alpha1 = #alpha p1
      val rho1 = clamp (#rho p1, ~0.85, 0.85)
      val nu1 = clamp (#nu p1, 0.0, 1.25)

      (* Gentle T^(-0.15) vol-of-vol decay guarantees T * nu(T)^2 = T^0.70 strictly increases
         in T (zero calendar arbitrage in the wings) while matching 1Y exactly. *)
      val expiries = Vector.fromList [0.25, 0.5, 1.0, 2.0, 3.0, 5.0]
      val slices = Vector.map (fn t =>
        let
          val fwd = s0 * Math.exp ((rd - rf) * t)
          val alphaT = alpha1 * (1.0 + termTilt * (t - 1.0) / 5.0)
          val nuT = nu1 * Math.pow (t, ~0.15)
        in
          {
            expiry = t,
            forward = fwd,
            params = {alpha = alphaT, beta = 1.0, rho = rho1, nu = nuT}
          }
        end) expiries

      val surf = VolSurface.fromSabrSlices {
        id = id,
        asOf = asOf,
        dayCount = BusinessCalendar.Act365Fixed,
        quoteType = VolSurface.LognormalBlack,
        slices = slices
      }
    in
      (surf, g1)
    end

  (* ---- Rating-Tiered Par CDS Quote Generation ---- *)

  fun tierBaseProfile (tier : credit_tier) : real * real * real list =
    case tier of
      TierAAA => (0.40, 100.0, [14.0, 18.0, 22.0, 26.0, 30.0])
    | TierAA  => (0.40, 100.0, [28.0, 35.0, 42.0, 48.0, 54.0])
    | TierA   => (0.40, 100.0, [52.0, 64.0, 75.0, 84.0, 92.0])
    | TierBBB => (0.40, 100.0, [95.0, 118.0, 138.0, 155.0, 170.0])
    | TierBB  => (0.40, 500.0, [210.0, 250.0, 285.0, 310.0, 330.0])
    | TierB   => (0.35, 500.0, [410.0, 460.0, 500.0, 530.0, 550.0])
    | TierCCC => (0.25, 500.0, [980.0, 930.0, 900.0, 880.0, 870.0])

  fun genCdsQuotes (
      {asOf, calendar, tier, jitterBps} : {
        asOf : CivilDate.t,
        calendar : BusinessCalendar.t,
        tier : credit_tier,
        jitterBps : real
      }
    ) (rng : Random.gen) : {recoveryRate : real, quotes : CreditCurve.cds_quote list} * Random.gen =
    let
      val whereName = "genCdsQuotes"
      val jit = checkNonNeg (whereName, "jitterBps", jitterBps)
      val () = if jit > 500.0 then fail (whereName, "jitterBps exceeds 500.0") else ()
      val (recov, runCoup, baseSpreads) = tierBaseProfile tier
      val tenors : (string * int) list = [
        ("1Y", 1), ("3Y", 3), ("5Y", 5), ("7Y", 7), ("10Y", 10)
      ]

      fun build ([], _, _, _, g, acc) = (List.rev acc, g)
        | build (_, [], _, _, g, acc) = (List.rev acc, g)
        | build ((lbl, yrs) :: tRest, baseBps :: sRest, prevT, prevCum, g, acc) =
            let
              val mat =
                (BusinessCalendar.advanceTenor (calendar, BusinessCalendar.ModifiedFollowing)
                  (asOf, BusinessCalendar.TenorYears yrs))
                handle CivilDate.CalendarError msg => fail (whereName, msg)
              val (u, g1) = drawSignedUnit g
              val maxSafeJit = Real.min (jit, 0.15 * baseBps)
              val candBps = Real.max (1.0, baseBps + u * maxSafeJit)
              val tReal = Real.fromInt yrs
              (* Keep T * spread strictly increasing so piecewise forward hazard stays positive. *)
              val minBpsForPosHazard =
                if prevT <= 0.0 then 1.0
                else (prevCum + 0.15 * baseBps * (tReal - prevT)) / tReal
              val finalBps = Real.max (candBps, minBpsForPosHazard)
              val q : CreditCurve.cds_quote = {
                tenorLabel = lbl,
                maturity = mat,
                parSpreadBps = finalBps,
                runningCouponBps = runCoup,
                paymentTenor = BusinessCalendar.TenorMonths 3,
                calendar = calendar,
                roll = BusinessCalendar.ModifiedFollowing,
                dayCount = BusinessCalendar.Act360,
                accruedOnDefault = true
              }
            in
              build (tRest, sRest, tReal, tReal * finalBps, g1, q :: acc)
            end

      val (qs, gFinal) = build (tenors, baseSpreads, 0.0, 0.0, rng, [])
    in
      ({recoveryRate = recov, quotes = qs}, gFinal)
    end

  (* ---- Factor-Model PSD Correlation Matrix Generation ---- *)

  fun genCorrelationMatrix (
      {factors, numLatentFactors} : {
        factors : string vector,
        numLatentFactors : int
      }
    ) (rng : Random.gen) : Market.correlation_matrix * Random.gen =
    let
      val whereName = "genCorrelationMatrix"
      val n = Vector.length factors
      val () =
        if numLatentFactors < 1 orelse numLatentFactors > 256 then
          fail (whereName, "numLatentFactors must be in 1..256")
        else if n > 512 then
          fail (whereName, "factor count exceeds 512")
        else ()
    in
      if n <= 1 then (Market.identityCorrelation factors, rng)
      else
        let
          val k = numLatentFactors
          val bArr : real Array.array = Array.array (n * k, 0.0)
          fun fillLoadings (i, f, g) =
            if i >= n then g
            else if f >= k then fillLoadings (i + 1, 0, g)
            else
              let
                val (z, g1) = drawNormal g
                val () = Array.update (bArr, i * k + f, z)
              in
                fillLoadings (i, f + 1, g1)
              end
          val g1 = fillLoadings (0, 0, rng)

          (* Normalize each row with strictly positive idiosyncratic variance d_i so
             Sigma = B_hat * B_hat^T + diag(d_hat) is strictly positive definite. *)
          fun normalizeRows (i, g) =
            if i >= n then g
            else
              let
                val (u, gNext) = Random.real g
                val idio = 0.25 + 0.55 * u
                fun sumSq (f, acc) =
                  if f >= k then acc
                  else
                    let val v = Array.sub (bArr, i * k + f)
                    in sumSq (f + 1, acc + v * v) end
                val scale = Math.sqrt (idio + sumSq (0, 0.0))
                fun divRow f =
                  if f >= k then ()
                  else
                    (Array.update (bArr, i * k + f, Array.sub (bArr, i * k + f) / scale);
                     divRow (f + 1))
                val () = divRow 0
              in
                normalizeRows (i + 1, gNext)
              end
          val g2 = normalizeRows (0, g1)

          val mat = LinAlg.tabulate (n, n, fn (i, j) =>
            if i = j then 1.0
            else
              let
                fun dot (f, acc) =
                  if f >= k then acc
                  else dot (f + 1, acc + Array.sub (bArr, i * k + f) * Array.sub (bArr, j * k + f))
              in
                clamp (dot (0, 0.0), ~0.999999, 0.999999)
              end)
          val cm = Market.correlationFromMatrix (factors, mat)
        in
          (cm, g2)
        end
    end

  (* ---- Historical Fixing Path Generation ---- *)

  fun genFixingHistory (
      {indexId, calendar, startDate, endDate, initialValue, meanRevertLevel, speed, vol, lognormal} : {
        indexId : string,
        calendar : BusinessCalendar.t,
        startDate : CivilDate.t,
        endDate : CivilDate.t,
        initialValue : real,
        meanRevertLevel : real,
        speed : real,
        vol : real,
        lognormal : bool
      }
    ) (rng : Random.gen) : (CivilDate.t * real) list * Random.gen =
    let
      val whereName = "genFixingHistory"
      val () = if String.size indexId = 0 then fail (whereName, "indexId must be non-empty") else ()
      val x0 = checkFinite (whereName, "initialValue", initialValue)
      val mu = checkFinite (whereName, "meanRevertLevel", meanRevertLevel)
      val kappa = checkNonNeg (whereName, "speed", speed)
      val sigma = checkNonNeg (whereName, "vol", vol)
      val () =
        if lognormal andalso (x0 <= 0.0 orelse mu <= 0.0) then
          fail (whereName, "lognormal fixing path requires positive initialValue and meanRevertLevel")
        else if CivilDate.compare (endDate, startDate) = LESS then
          fail (whereName, "endDate precedes startDate")
        else ()
      val days =
        (BusinessCalendar.businessDaysInRange {
          calendar = calendar,
          range = DateRange.closed (startDate, endDate),
          maxDays = maxFixingDays
        })
        handle CivilDate.CalendarError msg => fail (whereName, msg)
      val dt = 1.0 / 252.0
      val sqrtDt = Math.sqrt dt

      fun stepValue (x : real, z : real) : real =
        if not lognormal then
          if kappa > 1.0e~12 then
            let
              val e = Math.exp (~kappa * dt)
              val sd = sigma * Math.sqrt ((1.0 - e * e) / (2.0 * kappa))
            in
              mu + (x - mu) * e + sd * z
            end
          else
            x + sigma * sqrtDt * z
        else
          let
            val lnX = Math.ln x
            val lnMu = Math.ln mu
          in
            if kappa > 1.0e~12 then
              let
                val e = Math.exp (~kappa * dt)
                val sd = sigma * Math.sqrt ((1.0 - e * e) / (2.0 * kappa))
              in
                Math.exp (lnMu + (lnX - lnMu) * e - 0.5 * sd * sd + sd * z)
              end
            else
              x * Math.exp (~0.5 * sigma * sigma * dt + sigma * sqrtDt * z)
          end

      fun walk ([], _, g, acc) = (List.rev acc, g)
        | walk (d :: rest, curOpt, g, acc) =
            (case curOpt of
               NONE => walk (rest, SOME x0, g, (d, x0) :: acc)
             | SOME prevX =>
                 let
                   val (z, g1) = drawNormal g
                   val xNext = checkFinite (whereName, "pathValue", stepValue (prevX, z))
                 in
                   walk (rest, SOME xNext, g1, (d, xNext) :: acc)
                 end)
    in
      walk (days, NONE, rng, [])
    end

  (* ---- Standard Multi-Currency Calibrated Market ---- *)

  fun standardMultiCurrency (asOf : CivilDate.t) (rng : Random.gen) : {
    market : Market.t,
    fixings : Market.fixings,
    nextGen : Random.gen
  } =
    let
      val dc = BusinessCalendar.Act365Fixed
      val interp = YieldCurve.MonotonePchipZero

      (* 1. Four-currency OIS discount curves *)
      val (usdOisHelpers, g1) = genYieldHelpers {
        asOf = asOf, currency = Money.usd, calendar = BusinessCalendar.usFederal,
        shape = NormalUpward, iborBasisBps = NONE, jitterBps = 1.0
      } rng
      val (eurOisHelpers, g2) = genYieldHelpers {
        asOf = asOf, currency = Money.eur, calendar = BusinessCalendar.target2,
        shape = HumpedCurve, iborBasisBps = NONE, jitterBps = 1.0
      } g1
      val (gbpOisHelpers, g3) = genYieldHelpers {
        asOf = asOf, currency = Money.gbp, calendar = BusinessCalendar.ukLondon,
        shape = InvertedCurve, iborBasisBps = NONE, jitterBps = 1.0
      } g2
      val (jpyOisHelpers, g4) = genYieldHelpers {
        asOf = asOf, currency = Money.jpy, calendar = BusinessCalendar.jpTokyo,
        shape = LowRateCurve, iborBasisBps = NONE, jitterBps = 0.5
      } g3

      (* 2. Two IBOR projection curves *)
      val (usdProjHelpers, g5) = genYieldHelpers {
        asOf = asOf, currency = Money.usd, calendar = BusinessCalendar.usFederal,
        shape = NormalUpward, iborBasisBps = SOME 15.0, jitterBps = 1.0
      } g4
      val (eurProjHelpers, g6) = genYieldHelpers {
        asOf = asOf, currency = Money.eur, calendar = BusinessCalendar.target2,
        shape = HumpedCurve, iborBasisBps = SOME 12.0, jitterBps = 1.0
      } g5

      val m0 = Market.empty asOf
      val m1 = Market.withBootstrappedDiscountCurve (m0, {
        id = "USD-SOFR", currency = Money.usd, dayCount = dc, interp = interp, helpers = usdOisHelpers
      })
      val m2 = Market.withBootstrappedDiscountCurve (m1, {
        id = "EUR-ESTR", currency = Money.eur, dayCount = dc, interp = interp, helpers = eurOisHelpers
      })
      val m3 = Market.withBootstrappedDiscountCurve (m2, {
        id = "GBP-SONIA", currency = Money.gbp, dayCount = dc, interp = interp, helpers = gbpOisHelpers
      })
      val m4 = Market.withBootstrappedDiscountCurve (m3, {
        id = "JPY-TONA", currency = Money.jpy, dayCount = dc, interp = interp, helpers = jpyOisHelpers
      })
      val m5 = Market.withCurrencyDiscountCurve (m4, Money.usd, "USD-SOFR")
      val m6 = Market.withCurrencyDiscountCurve (m5, Money.eur, "EUR-ESTR")
      val m7 = Market.withCurrencyDiscountCurve (m6, Money.gbp, "GBP-SONIA")
      val m8 = Market.withCurrencyDiscountCurve (m7, Money.jpy, "JPY-TONA")
      val m9 = Market.withBootstrappedProjectionCurve (m8, {
        id = "USD-LIBOR3M", currency = Money.usd, dayCount = dc, interp = interp,
        discountCurveId = "USD-SOFR", helpers = usdProjHelpers
      })
      val m10 = Market.withBootstrappedProjectionCurve (m9, {
        id = "EUR-EURIBOR6M", currency = Money.eur, dayCount = dc, interp = interp,
        discountCurveId = "EUR-ESTR", helpers = eurProjHelpers
      })

      (* 3. FX spots *)
      val m11 = Market.withFxSpot (m10, Money.eur, Money.usd, 1.08)
      val m12 = Market.withFxSpot (m11, Money.gbp, Money.usd, 1.27)
      val m13 = Market.withFxSpot (m12, Money.usd, Money.jpy, 152.0)

      val rUsd1Y = YieldCurve.zeroRateAtTime (Market.yieldCurve (m13, "USD-SOFR"), 1.0)
      val rEur1Y = YieldCurve.zeroRateAtTime (Market.yieldCurve (m13, "EUR-ESTR"), 1.0)
      val rGbp1Y = YieldCurve.zeroRateAtTime (Market.yieldCurve (m13, "GBP-SONIA"), 1.0)
      val rJpy1Y = YieldCurve.zeroRateAtTime (Market.yieldCurve (m13, "JPY-TONA"), 1.0)

      (* 4. Five equities & SVI equity volatility surfaces *)
      val (spxVol, g7) = genEquitySviSurface {
        id = "SPX-VOL", asOf = asOf, spot = 5400.0, rate = rUsd1Y, divYield = 0.015, atmVol1Y = 0.17, skew = ~0.22
      } g6
      val (aaplVol, g8) = genEquitySviSurface {
        id = "AAPL-VOL", asOf = asOf, spot = 210.0, rate = rUsd1Y, divYield = 0.005, atmVol1Y = 0.26, skew = ~0.18
      } g7
      val (sx5eVol, g9) = genEquitySviSurface {
        id = "SX5E-VOL", asOf = asOf, spot = 5000.0, rate = rEur1Y, divYield = 0.030, atmVol1Y = 0.18, skew = ~0.24
      } g8
      val (ukxVol, g10) = genEquitySviSurface {
        id = "UKX-VOL", asOf = asOf, spot = 8200.0, rate = rGbp1Y, divYield = 0.038, atmVol1Y = 0.15, skew = ~0.20
      } g9
      val (nkyVol, g11) = genEquitySviSurface {
        id = "NKY-VOL", asOf = asOf, spot = 39000.0, rate = rJpy1Y, divYield = 0.018, atmVol1Y = 0.21, skew = ~0.20
      } g10

      (* 5. FX SABR volatility surfaces & USD IR Bachelier Normal SABR swaption surface *)
      val (eurUsdVol, g12) = genFxSabrSurface {
        id = "EURUSD-VOL", asOf = asOf, spot = 1.08, domRate = rUsd1Y, forRate = rEur1Y,
        atmVol1Y = 0.085, rr25 = ~0.008, bf25 = 0.003
      } g11
      val (gbpUsdVol, g13) = genFxSabrSurface {
        id = "GBPUSD-VOL", asOf = asOf, spot = 1.27, domRate = rUsd1Y, forRate = rGbp1Y,
        atmVol1Y = 0.092, rr25 = ~0.009, bf25 = 0.0035
      } g12
      val (usdJpyVol, g14) = genFxSabrSurface {
        id = "USDJPY-VOL", asOf = asOf, spot = 152.0, domRate = rJpy1Y, forRate = rUsd1Y,
        atmVol1Y = 0.105, rr25 = ~0.012, bf25 = 0.004
      } g13

      val swptVol = VolSurface.fromSabrSlices {
        id = "USD-SWPT-VOL",
        asOf = asOf,
        dayCount = dc,
        quoteType = VolSurface.NormalBachelier,
        slices = Vector.fromList [
          {expiry = 0.5, forward = rUsd1Y, params = {alpha = 0.0082, beta = 0.0, rho = ~0.15, nu = 0.35}},
          {expiry = 1.0, forward = rUsd1Y, params = {alpha = 0.0085, beta = 0.0, rho = ~0.15, nu = 0.32}},
          {expiry = 2.0, forward = rUsd1Y, params = {alpha = 0.0087, beta = 0.0, rho = ~0.15, nu = 0.28}},
          {expiry = 5.0, forward = rUsd1Y, params = {alpha = 0.0088, beta = 0.0, rho = ~0.15, nu = 0.24}},
          {expiry = 10.0, forward = rUsd1Y, params = {alpha = 0.0085, beta = 0.0, rho = ~0.15, nu = 0.20}}
        ]
      }

      val eqSpecs : Market.equity_data list = [
        {ticker = "SPX", currency = Money.usd, spot = 5400.0, dividendYield = 0.015,
         discreteDividends = [], discountCurveId = "USD-SOFR", volSurfaceId = "SPX-VOL"},
        {ticker = "AAPL", currency = Money.usd, spot = 210.0, dividendYield = 0.005,
         discreteDividends = [], discountCurveId = "USD-SOFR", volSurfaceId = "AAPL-VOL"},
        {ticker = "SX5E", currency = Money.eur, spot = 5000.0, dividendYield = 0.030,
         discreteDividends = [], discountCurveId = "EUR-ESTR", volSurfaceId = "SX5E-VOL"},
        {ticker = "UKX", currency = Money.gbp, spot = 8200.0, dividendYield = 0.038,
         discreteDividends = [], discountCurveId = "GBP-SONIA", volSurfaceId = "UKX-VOL"},
        {ticker = "NKY", currency = Money.jpy, spot = 39000.0, dividendYield = 0.018,
         discreteDividends = [], discountCurveId = "JPY-TONA", volSurfaceId = "NKY-VOL"}
      ]
      val m14 = List.foldl (fn (eq, acc) => Market.withEquity (acc, eq)) m13 eqSpecs
      val m15 = List.foldl (fn (s, acc) => Market.withVolSurface (acc, s)) m14 [
        spxVol, aaplVol, sx5eVol, ukxVol, nkyVol, eurUsdVol, gbpUsdVol, usdJpyVol, swptVol
      ]

      (* 6. Six rating-tiered credit curves *)
      val (cdsRuneBank, g15) = genCdsQuotes {
        asOf = asOf, calendar = BusinessCalendar.usFederal, tier = TierAA, jitterBps = 1.5
      } g14
      val (cdsAcme, g16) = genCdsQuotes {
        asOf = asOf, calendar = BusinessCalendar.usFederal, tier = TierBBB, jitterBps = 2.0
      } g15
      val (cdsEuroFin, g17) = genCdsQuotes {
        asOf = asOf, calendar = BusinessCalendar.target2, tier = TierA, jitterBps = 2.0
      } g16
      val (cdsBritInd, g18) = genCdsQuotes {
        asOf = asOf, calendar = BusinessCalendar.ukLondon, tier = TierBB, jitterBps = 3.0
      } g17
      val (cdsSovAaa, g19) = genCdsQuotes {
        asOf = asOf, calendar = BusinessCalendar.usFederal, tier = TierAAA, jitterBps = 1.0
      } g18
      val (cdsHighYield, g20) = genCdsQuotes {
        asOf = asOf, calendar = BusinessCalendar.usFederal, tier = TierB, jitterBps = 5.0
      } g19

      val m16 = Market.withBootstrappedCreditCurve (m15, {
        entityId = "RUNE-BANK", currency = Money.usd, recoveryRate = #recoveryRate cdsRuneBank,
        discountCurveId = "USD-SOFR", quotes = #quotes cdsRuneBank
      })
      val m17 = Market.withBootstrappedCreditCurve (m16, {
        entityId = "ACME-CORP", currency = Money.usd, recoveryRate = #recoveryRate cdsAcme,
        discountCurveId = "USD-SOFR", quotes = #quotes cdsAcme
      })
      val m18 = Market.withBootstrappedCreditCurve (m17, {
        entityId = "EURO-FIN", currency = Money.eur, recoveryRate = #recoveryRate cdsEuroFin,
        discountCurveId = "EUR-ESTR", quotes = #quotes cdsEuroFin
      })
      val m19 = Market.withBootstrappedCreditCurve (m18, {
        entityId = "BRIT-IND", currency = Money.gbp, recoveryRate = #recoveryRate cdsBritInd,
        discountCurveId = "GBP-SONIA", quotes = #quotes cdsBritInd
      })
      val m20 = Market.withBootstrappedCreditCurve (m19, {
        entityId = "SOV-AAA", currency = Money.usd, recoveryRate = #recoveryRate cdsSovAaa,
        discountCurveId = "USD-SOFR", quotes = #quotes cdsSovAaa
      })
      val m21 = Market.withBootstrappedCreditCurve (m20, {
        entityId = "HIGH-YIELD", currency = Money.usd, recoveryRate = #recoveryRate cdsHighYield,
        discountCurveId = "USD-SOFR", quotes = #quotes cdsHighYield
      })

      (* 7. Cross-asset PSD correlation matrix across all 18 canonical risk factors *)
      val corrFactors = Vector.fromList [
        "IR:USD", "IR:EUR", "IR:GBP", "IR:JPY",
        "FX:EUR/USD", "FX:GBP/USD", "FX:USD/JPY",
        "EQ:SPX", "EQ:AAPL", "EQ:SX5E", "EQ:UKX", "EQ:NKY",
        "CR:RUNE-BANK", "CR:ACME-CORP", "CR:EURO-FIN", "CR:BRIT-IND", "CR:SOV-AAA", "CR:HIGH-YIELD"
      ]
      val (cm, g21) = genCorrelationMatrix {factors = corrFactors, numLatentFactors = 5} g20
      val mFinal = Market.withCorrelations (m21, cm)

      (* 8. One-year historical fixings strictly prior to asOf *)
      val histStart =
        (CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
          (asOf, {years = ~1, months = 0, weeks = 0, days = 0}))
        handle CivilDate.CalendarError msg => fail ("standardMultiCurrency", msg)
      val histEnd =
        (CivilDate.addDays (asOf, ~1))
        handle CivilDate.CalendarError msg => fail ("standardMultiCurrency", msg)

      fun addHistSeries ((idxId, cal, initVal, meanRev, spd, v, isLog), (fxAcc, gAcc)) =
        let
          val (rows, gNext) = genFixingHistory {
            indexId = idxId, calendar = cal, startDate = histStart, endDate = histEnd,
            initialValue = initVal, meanRevertLevel = meanRev, speed = spd, vol = v, lognormal = isLog
          } gAcc
        in
          (Market.addFixings (fxAcc, idxId, rows), gNext)
        end

      val (fxFinal, gFinal) =
        List.foldl addHistSeries (Market.emptyFixings, g21) [
          ("USD-SOFR",      BusinessCalendar.usFederal, 0.036, 0.038, 1.5, 0.006, false),
          ("EUR-ESTR",      BusinessCalendar.target2,   0.031, 0.032, 1.5, 0.005, false),
          ("GBP-SONIA",     BusinessCalendar.ukLondon,  0.051, 0.050, 1.5, 0.007, false),
          ("JPY-TONA",      BusinessCalendar.jpTokyo,   0.0025, 0.003, 1.5, 0.002, false),
          ("USD-LIBOR3M",   BusinessCalendar.usFederal, 0.038, 0.040, 1.5, 0.006, false),
          ("EUR-EURIBOR6M", BusinessCalendar.target2,   0.033, 0.034, 1.5, 0.005, false),
          ("EUR/USD",       BusinessCalendar.target2,   1.075, 1.08,  0.8, 0.085, true),
          ("SPX",           BusinessCalendar.usNyse,    5150.0, 5400.0, 0.5, 0.17, true),
          ("AAPL",          BusinessCalendar.usNyse,    198.0,  210.0,  0.5, 0.26, true)
        ]
    in
      {market = mFinal, fixings = fxFinal, nextGen = gFinal}
    end
end
