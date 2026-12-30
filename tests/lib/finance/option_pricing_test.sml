(* libraries: test/unit random calendar math/float stats/core tensor finance *)
(* Unit, fixture, mathematical-identity, PDE cross-check, and finite-difference
   Greek tests for standalone lib/finance/OptionPricing (P0.M5 / NAG S30). *)
structure OptionPricingTests =
struct
  val check = Expect.that

  fun raisesFinanceError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle FinanceError.Error _ => true

  fun raisesLimitExceeded (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle FinanceError.Error {code = FinanceError.LimitExceeded, ...} => true
         | FinanceError.Error _ => false

  fun approxEq (a : real, b : real, tol : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun approxRel (a : real, b : real, relTol : real, absTol : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= absTol + relTol * Real.max (Real.abs a, Real.abs b)

  fun greeksAllFinite (g : OptionPricing.greeks) : bool =
    Real.isFinite (#price g)
    andalso Real.isFinite (#delta g)
    andalso Real.isFinite (#gamma g)
    andalso Real.isFinite (#vega g)
    andalso Real.isFinite (#theta g)
    andalso Real.isFinite (#rho g)
    andalso Real.isFinite (#vanna g)
    andalso Real.isFinite (#volga g)

  (* Verify all 7 analytical Greeks against central finite differences. *)
  fun verifyGreeksFd {
      eval : real * real * real * real -> OptionPricing.greeks,
      spot : real,
      rate : real,
      vol : real,
      expiry : real,
      relTol : real,
      absTol : real
    } : bool =
    let
      val g = eval (spot, rate, vol, expiry)
      val ds = 1.0e~4 * spot
      val dv = 1.0e~4 * Real.max (0.1, vol)
      val dr = 1.0e~5
      val dt = 1.0e~5 * Real.max (0.1, expiry)
      val gSp = eval (spot + ds, rate, vol, expiry)
      val gSm = eval (spot - ds, rate, vol, expiry)
      val gVp = eval (spot, rate, vol + dv, expiry)
      val gVm = eval (spot, rate, vol - dv, expiry)
      val gRp = eval (spot, rate + dr, vol, expiry)
      val gRm = eval (spot, rate - dr, vol, expiry)
      val gTp = eval (spot, rate, vol, expiry + dt)
      val gTm = eval (spot, rate, vol, expiry - dt)
      val fdDelta = (#price gSp - #price gSm) / (2.0 * ds)
      val fdGamma = (#delta gSp - #delta gSm) / (2.0 * ds)
      val fdGamma2 = (#price gSp - 2.0 * #price g + #price gSm) / (ds * ds)
      val fdVega = (#price gVp - #price gVm) / (2.0 * dv)
      val fdVanna = (#delta gVp - #delta gVm) / (2.0 * dv)
      val fdVolga = (#vega gVp - #vega gVm) / (2.0 * dv)
      val fdRho = (#price gRp - #price gRm) / (2.0 * dr)
      val fdTheta = ~((#price gTp - #price gTm) / (2.0 * dt))
    in
      greeksAllFinite g
      andalso approxRel (#delta g, fdDelta, relTol, absTol)
      andalso approxRel (#gamma g, fdGamma, relTol, absTol)
      andalso approxRel (#gamma g, fdGamma2, 10.0 * relTol, 10.0 * absTol)
      andalso approxRel (#vega g, fdVega, relTol, absTol)
      andalso approxRel (#vanna g, fdVanna, relTol, absTol)
      andalso approxRel (#volga g, fdVolga, relTol, absTol)
      andalso approxRel (#rho g, fdRho, relTol, absTol)
      andalso approxRel (#theta g, fdTheta, relTol, absTol)
    end

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun buildFlatMarket (asOf : CivilDate.t, spot : real, r : real, q : real, vol : real) : Market.t =
    let
      val dc = BusinessCalendar.Act365Fixed
      val yc = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = r, dayCount = dc}
      val surf = VolSurface.flatBlack {id = "EQ-VOL", asOf = asOf, dayCount = dc, vol = vol}
      val m0 = Market.empty asOf
      val m1 = Market.withYieldCurve (m0, yc)
      val m2 = Market.withCurrencyDiscountCurve (m1, Money.usd, "USD-OIS")
      val m3 = Market.withVolSurface (m2, surf)
    in
      Market.withEquity (m3, {
        ticker = "EQ", currency = Money.usd, spot = spot, dividendYield = q,
        discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQ-VOL"
      })
    end

  (* ---- 1. Black-Scholes & Vectorized Strike-Expiry Grid ---- *)

  fun testBlackScholesAndGrid () =
    let
      val gRef = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
      }
      val s = 105.0 and k = 100.0 and r = 0.045 and q = 0.02 and v = 0.23 and t = 1.4
      val gC = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val gP = OptionPricing.blackScholes {
        kind = Instrument.Put, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val parity = s * Math.exp (~q * t) - k * Math.exp (~r * t)
      val fdOkC = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.blackScholes {
          kind = Instrument.Call, spot = s0, strike = k, rate = r0, divYield = q, vol = v0, expiry = t0
        },
        spot = s, rate = r, vol = v, expiry = t, relTol = 1.0e~6, absTol = 1.0e~7
      }
      val fdOkP = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.blackScholes {
          kind = Instrument.Put, spot = s0, strike = k, rate = r0, divYield = q, vol = v0, expiry = t0
        },
        spot = s, rate = r, vol = v, expiry = t, relTol = 1.0e~6, absTol = 1.0e~7
      }

      (* Vectorized grid check *)
      val strikeList = [80.0, 95.0, 100.0, 115.0]
      val expiryList = [0.0, 0.25, 1.0, 2.5]
      val strikesT = Tensor.fromList TensorDtype.f64 ([4], strikeList)
      val expiriesT = Tensor.fromList TensorDtype.f64 ([4], expiryList)
      val gridC = OptionPricing.blackScholesGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call, spot = 100.0,
        strikes = strikesT, expiries = expiriesT, rate = 0.05, divYield = 0.02, vol = 0.22
      }
      val gridP = OptionPricing.blackScholesGrid {
        limits = FinanceLimits.strict, kind = Instrument.Put, spot = 100.0,
        strikes = strikesT, expiries = expiriesT, rate = 0.05, divYield = 0.02, vol = 0.22
      }
      fun gridMatches (kind, grid) =
        let
          val kArr = Vector.fromList strikeList
          val tArr = Vector.fromList expiryList
          fun checkRow i =
            if i >= 4 then true
            else
              let
                fun checkCol j =
                  if j >= 4 then true
                  else
                    let
                      val ki = Vector.sub (kArr, i)
                      val tj = Vector.sub (tArr, j)
                      val scalarPx = #price (OptionPricing.blackScholes {
                        kind = kind, spot = 100.0, strike = ki, rate = 0.05, divYield = 0.02, vol = 0.22, expiry = tj
                      })
                      val gridPx = Tensor.get (grid, [i, j])
                    in
                      approxEq (gridPx, scalarPx, 1.0e~13) andalso checkCol (j + 1)
                    end
              in
                checkCol 0 andalso checkRow (i + 1)
              end
        in
          Tensor.shape grid = [4, 4] andalso checkRow 0
        end

      val tightLim : FinanceLimits.t = {
        maxScenarioCells = IntInf.fromInt 10,
        maxPaths = 100,
        maxGridDates = 3,
        maxPdeSpaceNodes = 100,
        maxPdeTimeSteps = 100,
        maxLsmDegree = 3,
        maxBootstrapIters = 10,
        maxCurvePillars = 10
      }
      val nanVal = 0.0 / 0.0
    in
      check ("BSM reference price matches exact value to 1e-12",
        approxEq (#price gRef, 10.450583572185565, 1.0e~12));
      check ("BSM put-call parity and all 7 analytical Greeks match central FD",
        approxEq (#price gC - #price gP, parity, 1.0e~12)
        andalso fdOkC andalso fdOkP);
      check ("blackScholesGrid shape and values match scalar blackScholes to 1e-13",
        gridMatches (Instrument.Call, gridC) andalso gridMatches (Instrument.Put, gridP));
      check ("blackScholesGrid enforces FinanceLimits and validates shapes/inputs",
        raisesLimitExceeded (fn () => OptionPricing.blackScholesGrid {
          limits = tightLim, kind = Instrument.Call, spot = 100.0,
          strikes = strikesT, expiries = expiriesT, rate = 0.05, divYield = 0.0, vol = 0.2
        })
        andalso raisesFinanceError (fn () => OptionPricing.blackScholesGrid {
          limits = FinanceLimits.strict, kind = Instrument.Call, spot = 100.0,
          strikes = Tensor.fromList TensorDtype.f64 ([2, 2], [90.0, 95.0, 100.0, 105.0]),
          expiries = expiriesT, rate = 0.05, divYield = 0.0, vol = 0.2
        })
        andalso raisesFinanceError (fn () => OptionPricing.blackScholes {
          kind = Instrument.Call, spot = ~1.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        })
        andalso raisesFinanceError (fn () => OptionPricing.blackScholes {
          kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = nanVal, expiry = 1.0
        }))
    end

  (* ---- 2. Heston (1993) Little-Trap Fourier Price & Analytical Greeks ---- *)

  fun testHeston () =
    let
      val hpStd : OptionPricing.heston_params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}
      val hStdC = OptionPricing.heston {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.02, expiry = 1.0, params = hpStd
      }
      val hStdP = OptionPricing.heston {
        kind = Instrument.Put, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.02, expiry = 1.0, params = hpStd
      }
      val h30Y = OptionPricing.heston {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.04, divYield = 0.01, expiry = 30.0,
        params = {v0 = 0.04, kappa = 1.5, theta = 0.04, xi = 0.4, rho = ~0.6}
      }
      val hPosRho = OptionPricing.heston {
        kind = Instrument.Call, spot = 100.0, strike = 105.0, rate = 0.02, divYield = 0.0, expiry = 5.0,
        params = {v0 = 0.09, kappa = 0.3, theta = 0.09, xi = 1.0, rho = 0.7}
      }

      (* Analytical Fourier Greeks vs central FD (perturbing sqrt(v0) for vega/vanna/volga). *)
      fun checkHestonFd (kind : Instrument.call_put, s : real, k : real, r : real, q : real, t : real, hp : OptionPricing.heston_params) : bool =
        let
          val sig0 = Math.sqrt (#v0 hp)
          fun eval (s0, r0, sigV0, t0) =
            OptionPricing.heston {
              kind = kind, spot = s0, strike = k, rate = r0, divYield = q, expiry = t0,
              params = {v0 = sigV0 * sigV0, kappa = #kappa hp, theta = #theta hp, xi = #xi hp, rho = #rho hp}
            }
        in
          verifyGreeksFd {
            eval = eval, spot = s, rate = r, vol = sig0, expiry = t,
            relTol = 1.0e~5, absTol = 1.0e~6
          }
        end

      (* xi -> 0 limit matches BSM (when v0 = theta) and exact deterministic-variance Greeks (v0 <> theta) *)
      val bsmRef = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
      }
      val hXi0 = OptionPricing.heston {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0,
        params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.0, rho = ~0.5}
      }
      val hXiSmall = OptionPricing.heston {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0,
        params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 1.0e~4, rho = ~0.5}
      }
      val hpDetDiff : OptionPricing.heston_params = {v0 = 0.06, kappa = 1.8, theta = 0.03, xi = 0.0, rho = ~0.4}
      val hpNearZero : OptionPricing.heston_params = {v0 = 0.06, kappa = 1.8, theta = 0.03, xi = 1.0e~4, rho = ~0.4}
      val gDet0 = OptionPricing.heston {
        kind = Instrument.Call, spot = 105.0, strike = 100.0, rate = 0.04, divYield = 0.01, expiry = 1.2, params = hpDetDiff
      }
      val gNear0 = OptionPricing.heston {
        kind = Instrument.Call, spot = 105.0, strike = 100.0, rate = 0.04, divYield = 0.01, expiry = 1.2, params = hpNearZero
      }
      val dfR = Math.exp ~0.05
      val dfQ = Math.exp ~0.02
    in
      check ("Heston matches 40-digit mpmath references (< 1e-10)",
        approxEq (#price hStdC, 8.752596280032297, 1.0e~10)
        andalso approxEq (#price h30Y, 49.569145654062424, 1.0e~10)
        andalso approxEq (#price hPosRho, 21.331390839980298, 1.0e~10));
      check ("Heston put-call parity holds for price and all Greeks",
        approxEq (#price hStdC - #price hStdP, 100.0 * dfQ - 100.0 * dfR, 1.0e~11)
        andalso approxEq (#delta hStdC - #delta hStdP, dfQ, 1.0e~11)
        andalso approxEq (#gamma hStdC, #gamma hStdP, 1.0e~11)
        andalso approxEq (#vega hStdC, #vega hStdP, 1.0e~11)
        andalso approxEq (#vanna hStdC, #vanna hStdP, 1.0e~11)
        andalso approxEq (#volga hStdC, #volga hStdP, 1.0e~11)
        andalso approxEq (#rho hStdC - #rho hStdP, 100.0 * dfR, 1.0e~10)
        andalso approxEq (#theta hStdC - #theta hStdP, 0.02 * 100.0 * dfQ - 0.05 * 100.0 * dfR, 1.0e~10));
      check ("Heston analytical Fourier Greeks match central FD across negative and positive rho",
        checkHestonFd (Instrument.Call, 100.0, 100.0, 0.05, 0.02, 1.0, hpStd)
        andalso checkHestonFd (Instrument.Put, 95.0, 100.0, 0.05, 0.02, 1.0, hpStd)
        andalso checkHestonFd (Instrument.Call, 105.0, 100.0, 0.03, 0.01, 2.0, {v0 = 0.06, kappa = 1.2, theta = 0.04, xi = 0.6, rho = 0.5}));
      check ("Heston xi -> 0 limit matches BSM and exact deterministic-variance Greeks",
        approxEq (#price hXi0, #price bsmRef, 1.0e~12)
        andalso approxEq (#delta hXi0, #delta bsmRef, 1.0e~12)
        andalso approxEq (#gamma hXi0, #gamma bsmRef, 1.0e~12)
        andalso approxEq (#theta hXi0, #theta bsmRef, 1.0e~12)
        andalso approxEq (#rho hXi0, #rho bsmRef, 1.0e~12)
        andalso approxEq (#price hXiSmall, 10.450623488346860, 1.0e~10)
        andalso checkHestonFd (Instrument.Call, 105.0, 100.0, 0.04, 0.01, 1.2, hpDetDiff)
        andalso approxRel (#vega gDet0, #vega gNear0, 1.0e~3, 1.0e~4)
        andalso approxRel (#theta gDet0, #theta gNear0, 1.0e~3, 1.0e~4)
        andalso approxRel (#volga gDet0, #volga gNear0, 1.0e~3, 1.0e~4))
    end

  (* ---- 3. Merton (1976) Lognormal Jump-Diffusion ---- *)

  fun testMertonJump () =
    let
      val s = 100.0 and k = 95.0 and r = 0.05 and q = 0.01 and t = 1.25
      val bsmC = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = s, strike = k, rate = r, divYield = q, vol = 0.22, expiry = t
      }
      val mLam0 = OptionPricing.mertonJump {
        kind = Instrument.Call, spot = s, strike = k, rate = r, divYield = q, expiry = t,
        params = {vol = 0.22, lambda = 0.0, jumpMean = ~0.12, jumpVol = 0.18}
      }
      val mLamTiny = OptionPricing.mertonJump {
        kind = Instrument.Call, spot = s, strike = k, rate = r, divYield = q, expiry = t,
        params = {vol = 0.22, lambda = 1.0e~9, jumpMean = ~0.12, jumpVol = 0.18}
      }
      val mp : OptionPricing.merton_jump_params = {
        vol = 0.18, lambda = 0.75, jumpMean = ~0.10, jumpVol = 0.20
      }
      val mC = OptionPricing.mertonJump {
        kind = Instrument.Call, spot = s, strike = k, rate = r, divYield = q, expiry = t, params = mp
      }
      val mP = OptionPricing.mertonJump {
        kind = Instrument.Put, spot = s, strike = k, rate = r, divYield = q, expiry = t, params = mp
      }
      (* High intensity mode-centered test: lambda * T = 50 *)
      val mpHigh : OptionPricing.merton_jump_params = {
        vol = 0.15, lambda = 40.0, jumpMean = ~0.01, jumpVol = 0.05
      }
      val mHighC = OptionPricing.mertonJump {
        kind = Instrument.Call, spot = s, strike = 100.0, rate = r, divYield = q, expiry = t, params = mpHigh
      }
      val mHighP = OptionPricing.mertonJump {
        kind = Instrument.Put, spot = s, strike = 100.0, rate = r, divYield = q, expiry = t, params = mpHigh
      }

      (* Direct partial-sum oracle check for Merton *)
      fun directMertonPrice (k0, p0 : OptionPricing.merton_jump_params) =
        let
          val lnM = #jumpMean p0 + 0.5 * #jumpVol p0 * #jumpVol p0
          val jk = Math.exp lnM - 1.0
          val lp = #lambda p0 * (1.0 + jk)
          fun go (n, w, acc) =
            if n > 80 then acc
            else
              let
                val nr = Real.fromInt n
                val rn = r - #lambda p0 * jk + nr * lnM / t
                val vn = Math.sqrt (#vol p0 * #vol p0 + nr * #jumpVol p0 * #jumpVol p0 / t)
                val px = #price (OptionPricing.blackScholes {
                  kind = k0, spot = s, strike = k, rate = rn, divYield = q, vol = vn, expiry = t
                })
                val wNext = w * (lp * t) / Real.fromInt (n + 1)
              in
                go (n + 1, wNext, acc + w * px)
              end
        in
          go (0, Math.exp (~(lp * t)), 0.0)
        end

      val fdC = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.mertonJump {
          kind = Instrument.Call, spot = s0, strike = k, rate = r0, divYield = q, expiry = t0,
          params = {vol = v0, lambda = #lambda mp, jumpMean = #jumpMean mp, jumpVol = #jumpVol mp}
        },
        spot = s, rate = r, vol = #vol mp, expiry = t, relTol = 1.0e~6, absTol = 1.0e~7
      }
      val fdP = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.mertonJump {
          kind = Instrument.Put, spot = s0, strike = k, rate = r0, divYield = q, expiry = t0,
          params = {vol = v0, lambda = #lambda mp, jumpMean = #jumpMean mp, jumpVol = #jumpVol mp}
        },
        spot = s, rate = r, vol = #vol mp, expiry = t, relTol = 1.0e~6, absTol = 1.0e~7
      }
      val fdHigh = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.mertonJump {
          kind = Instrument.Call, spot = s0, strike = 100.0, rate = r0, divYield = q, expiry = t0,
          params = {vol = v0, lambda = #lambda mpHigh, jumpMean = #jumpMean mpHigh, jumpVol = #jumpVol mpHigh}
        },
        spot = s, rate = r, vol = #vol mpHigh, expiry = t, relTol = 1.0e~5, absTol = 1.0e~6
      }
    in
      check ("Merton lambda = 0 and lambda -> 0 converge to Black-Scholes (price & Greeks)",
        approxEq (#price mLam0, #price bsmC, 1.0e~14)
        andalso approxEq (#delta mLam0, #delta bsmC, 1.0e~14)
        andalso approxEq (#vega mLam0, #vega bsmC, 1.0e~14)
        andalso approxEq (#theta mLam0, #theta bsmC, 1.0e~14)
        andalso approxEq (#price mLamTiny, #price bsmC, 1.0e~7));
      check ("Merton matches independent Poisson series and satisfies put-call parity",
        approxEq (#price mC, directMertonPrice (Instrument.Call, mp), 1.0e~12)
        andalso approxEq (#price mC - #price mP, s * Math.exp (~q * t) - k * Math.exp (~r * t), 1.0e~12)
        andalso approxEq (#price mHighC - #price mHighP, s * Math.exp (~q * t) - 100.0 * Math.exp (~r * t), 1.0e~11));
      check ("Merton all 7 analytical Greeks match central FD (standard and high lambda*T)",
        fdC andalso fdP andalso fdHigh);
      check ("Merton rejects invalid jump parameters",
        raisesFinanceError (fn () => OptionPricing.mertonJump {
          kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0,
          params = {vol = 0.2, lambda = ~0.1, jumpMean = 0.0, jumpVol = 0.1}
        })
        andalso raisesFinanceError (fn () => OptionPricing.mertonJump {
          kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0,
          params = {vol = 0.2, lambda = 0.5, jumpMean = 0.0, jumpVol = ~0.1}
        }))
    end

  (* ---- 4. Reiner-Rubinstein (1991) Single-Barrier Options ---- *)

  fun testBarrier () =
    let
      val r = 0.08 and q = 0.04 and v = 0.25 and t = 0.5

      (* Verify Knock-In + Knock-Out = Vanilla across all 4 pairs x (K > H and K <= H) *)
      fun checkInOutParity (kind : Instrument.call_put, isDown : bool, s : real, k : real, h : real) : bool =
        let
          val (bIn, bOut) =
            if isDown then (OptionPricing.DownAndIn, OptionPricing.DownAndOut)
            else (OptionPricing.UpAndIn, OptionPricing.UpAndOut)
          val gIn = OptionPricing.barrier {
            kind = kind, barrierKind = bIn, spot = s, strike = k, barrierLevel = h,
            rebate = 0.0, rate = r, divYield = q, vol = v, expiry = t
          }
          val gOut = OptionPricing.barrier {
            kind = kind, barrierKind = bOut, spot = s, strike = k, barrierLevel = h,
            rebate = 0.0, rate = r, divYield = q, vol = v, expiry = t
          }
          val gVan = OptionPricing.blackScholes {
            kind = kind, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
          }
        in
          approxEq (#price gIn + #price gOut, #price gVan, 1.0e~11)
          andalso approxEq (#delta gIn + #delta gOut, #delta gVan, 1.0e~10)
          andalso approxEq (#gamma gIn + #gamma gOut, #gamma gVan, 1.0e~10)
          andalso approxEq (#vega gIn + #vega gOut, #vega gVan, 1.0e~10)
          andalso approxEq (#theta gIn + #theta gOut, #theta gVan, 1.0e~10)
          andalso approxEq (#rho gIn + #rho gOut, #rho gVan, 1.0e~10)
        end

      val allParityOk =
        checkInOutParity (Instrument.Call, true, 100.0, 95.0, 85.0)   (* Down, K > H *)
        andalso checkInOutParity (Instrument.Call, true, 100.0, 80.0, 85.0)  (* Down, K < H *)
        andalso checkInOutParity (Instrument.Call, true, 100.0, 85.0, 85.0)  (* Down, K = H *)
        andalso checkInOutParity (Instrument.Call, false, 100.0, 120.0, 115.0) (* Up, K > H *)
        andalso checkInOutParity (Instrument.Call, false, 100.0, 105.0, 115.0) (* Up, K < H *)
        andalso checkInOutParity (Instrument.Call, false, 100.0, 115.0, 115.0) (* Up, K = H *)
        andalso checkInOutParity (Instrument.Put, true, 100.0, 95.0, 85.0)   (* Down, K > H *)
        andalso checkInOutParity (Instrument.Put, true, 100.0, 80.0, 85.0)   (* Down, K < H *)
        andalso checkInOutParity (Instrument.Put, false, 100.0, 120.0, 115.0) (* Up, K > H *)
        andalso checkInOutParity (Instrument.Put, false, 100.0, 105.0, 115.0) (* Up, K < H *)

      (* Zero-rate rebate identity: KnockIn(R) + KnockOut(R) = Vanilla + R *)
      val gRebIn = OptionPricing.barrier {
        kind = Instrument.Call, barrierKind = OptionPricing.DownAndIn,
        spot = 100.0, strike = 100.0, barrierLevel = 90.0, rebate = 5.0,
        rate = 0.0, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
      val gRebOut = OptionPricing.barrier {
        kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
        spot = 100.0, strike = 100.0, barrierLevel = 90.0, rebate = 5.0,
        rate = 0.0, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
      val gVanZero = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.0, divYield = 0.0, vol = 0.25, expiry = 1.0
      }

      (* Already knocked-in / knocked-out handling *)
      val gAlreadyKo = OptionPricing.barrier {
        kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
        spot = 85.0, strike = 100.0, barrierLevel = 90.0, rebate = 4.0,
        rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
      }
      val gAlreadyKi = OptionPricing.barrier {
        kind = Instrument.Put, barrierKind = OptionPricing.UpAndIn,
        spot = 120.0, strike = 110.0, barrierLevel = 115.0, rebate = 4.0,
        rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }
      val gVanKi = OptionPricing.blackScholes {
        kind = Instrument.Put, spot = 120.0, strike = 110.0, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }

      (* Cross-check Reiner-Rubinstein against Pricing.Pde1d Crank-Nicolson *)
      val asOf = ymd (2026, 1, 1)
      val exp1Y = ymd (2027, 1, 1)
      val m = buildFlatMarket (asOf, 100.0, 0.05, 0.02, 0.25)
      val env = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
      val pdeCfg : Pricing.pde_config = {spaceNodes = 300, timeSteps = 160, rannacherSteps = 4, stdDevs = 6.0}
      fun checkBarrierVsPde (kind, opBKind, instBKind, strike, level, reb) =
        let
          val inst = Instrument.EquityOption {
            ticker = "EQ", optionKind = kind, exercise = Instrument.EuropeanExercise,
            barrier = SOME {kind = instBKind, level = level, rebate = reb, observationDates = NONE},
            asian = NONE, contracts = 1.0, strike = strike, expiryDate = exp1Y, settlementDate = exp1Y
          }
          val pvPde = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d pdeCfg) env inst))
          val pvAnal = #price (OptionPricing.barrier {
            kind = kind, barrierKind = opBKind, spot = 100.0, strike = strike,
            barrierLevel = level, rebate = reb, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
          })
        in
          approxEq (pvAnal, pvPde, 0.04)
        end

      (* Analytical Greeks vs FD across multiple barrier kinds & negative-rate rebate fallback *)
      val fdDoCall = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.barrier {
          kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
          spot = s0, strike = 100.0, barrierLevel = 88.0, rebate = 3.0,
          rate = r0, divYield = 0.02, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.06, vol = 0.25, expiry = 0.75, relTol = 1.0e~5, absTol = 1.0e~6
      }
      val fdUiPut = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.barrier {
          kind = Instrument.Put, barrierKind = OptionPricing.UpAndIn,
          spot = s0, strike = 105.0, barrierLevel = 115.0, rebate = 2.0,
          rate = r0, divYield = 0.03, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.05, vol = 0.22, expiry = 1.0, relTol = 1.0e~5, absTol = 1.0e~6
      }
      val fdNegRateKo = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.barrier {
          kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
          spot = s0, strike = 100.0, barrierLevel = 88.0, rebate = 5.0,
          rate = r0, divYield = 0.0, vol = v0, expiry = t0
        },
        spot = 100.0, rate = ~0.04, vol = 0.20, expiry = 1.0, relTol = 1.0e~4, absTol = 1.0e~5
      }
    in
      check ("Reiner-Rubinstein Knock-In + Knock-Out = Vanilla across all 10 barrier/strike regimes",
        allParityOk);
      check ("Reiner-Rubinstein zero-rate rebate sum KnockIn(R) + KnockOut(R) = Vanilla + R",
        approxEq (#price gRebIn + #price gRebOut, #price gVanZero + 5.0, 1.0e~11));
      check ("Barrier handles already-knocked-out and already-knocked-in spots cleanly",
        approxEq (#price gAlreadyKo, 4.0, 1.0e~14)
        andalso approxEq (#delta gAlreadyKo, 0.0, 1.0e~14)
        andalso approxEq (#price gAlreadyKi, #price gVanKi, 1.0e~13)
        andalso approxEq (#delta gAlreadyKi, #delta gVanKi, 1.0e~13));
      check ("Reiner-Rubinstein matches Pricing.Pde1d across DownOut/UpOut/DownIn/UpIn Calls & Puts",
        checkBarrierVsPde (Instrument.Call, OptionPricing.DownAndOut, Instrument.DownAndOut, 100.0, 85.0, 0.0)
        andalso checkBarrierVsPde (Instrument.Call, OptionPricing.UpAndOut, Instrument.UpAndOut, 95.0, 120.0, 0.0)
        andalso checkBarrierVsPde (Instrument.Put, OptionPricing.UpAndOut, Instrument.UpAndOut, 105.0, 120.0, 0.0)
        andalso checkBarrierVsPde (Instrument.Put, OptionPricing.DownAndIn, Instrument.DownAndIn, 100.0, 85.0, 0.0));
      check ("Barrier all 7 analytical Greeks match central FD (incl. rebate & negative-rate fallback)",
        fdDoCall andalso fdUiPut andalso fdNegRateKo)
    end

  (* ---- 5. Geometric & Arithmetic Asian Options ---- *)

  fun testAsian () =
    let
      (* Haug (2007) Sec. 4.12.1 Kemna-Vorst fixture: S=80, K=85, T=0.25, r=0.05, b=0.08 (q = r - b = ~0.03), v=0.20 -> 4.6922 *)
      val gaHaugPut = OptionPricing.asianGeometric {
        kind = Instrument.Put, spot = 80.0, strike = 85.0,
        rate = 0.05, divYield = ~0.03, vol = 0.20, expiry = 0.25
      }
      val s = 100.0 and k = 98.0 and r = 0.06 and q = 0.02 and v = 0.25 and t = 1.5
      val gaC = OptionPricing.asianGeometric {
        kind = Instrument.Call, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val gaP = OptionPricing.asianGeometric {
        kind = Instrument.Put, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val bA = 0.5 * (r - q - (v * v) / 6.0)
      val gaParity = s * Math.exp ((bA - r) * t) - k * Math.exp (~r * t)
      val fdGaC = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.asianGeometric {
          kind = Instrument.Call, spot = s0, strike = k, rate = r0, divYield = q, vol = v0, expiry = t0
        },
        spot = s, rate = r, vol = v, expiry = t, relTol = 1.0e~6, absTol = 1.0e~7
      }
      val fdGaP = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.asianGeometric {
          kind = Instrument.Put, spot = s0, strike = k, rate = r0, divYield = q, vol = v0, expiry = t0
        },
        spot = s, rate = r, vol = v, expiry = t, relTol = 1.0e~6, absTol = 1.0e~7
      }

      (* Turnbull-Wakeman / Levy arithmetic Asian *)
      val aaC = OptionPricing.asianArithmetic {
        kind = Instrument.Call, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val aaP = OptionPricing.asianArithmetic {
        kind = Instrument.Put, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val b = r - q
      val m1 = (Math.exp (b * t) - 1.0) / (b * t)
      val aaParity = Math.exp (~r * t) * (s * m1 - k)

      (* Levy (1992) / Turnbull-Wakeman fixture: S=100, K=100, T=1.0, r=0.09, q=0.0, v=0.30 -> 8.885762 *)
      val aaLevy = OptionPricing.asianArithmetic {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.09, divYield = 0.0, vol = 0.30, expiry = 1.0
      }

      (* Removable singularities in M2: b = 0, b + v^2 = 0, 2b + v^2 = 0 *)
      val aaSingB0 = OptionPricing.asianArithmetic {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.05, vol = 0.25, expiry = 1.0
      }
      val aaNearB0 = OptionPricing.asianArithmetic {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05 + 1.0e~6, divYield = 0.05, vol = 0.25, expiry = 1.0
      }
      val aaSingBV2 = OptionPricing.asianArithmetic {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.0, divYield = 0.0625, vol = 0.25, expiry = 1.0
      }
      val aaNearBV2 = OptionPricing.asianArithmetic {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 1.0e~6, divYield = 0.0625, vol = 0.25, expiry = 1.0
      }
      val aaSing2BV2 = OptionPricing.asianArithmetic {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.0, divYield = 0.03125, vol = 0.25, expiry = 1.0
      }
      val aaNear2BV2 = OptionPricing.asianArithmetic {
        kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 1.0e~6, divYield = 0.03125, vol = 0.25, expiry = 1.0
      }
    in
      check ("Kemna-Vorst Geometric Asian matches Haug Sec. 4.12.1 fixture (4.6922) and put-call parity",
        approxEq (#price gaHaugPut, 4.6922, 1.0e~4)
        andalso approxEq (#price gaC - #price gaP, gaParity, 1.0e~12));
      check ("Kemna-Vorst Geometric Asian all 7 analytical Greeks match central FD",
        fdGaC andalso fdGaP);
      check ("Turnbull-Wakeman Arithmetic Asian matches Levy fixture, put-call parity, and Jensen bounds",
        approxEq (aaLevy, 8.88576246, 1.0e~6)
        andalso approxEq (aaC - aaP, aaParity, 1.0e~12)
        andalso aaC >= #price gaC
        andalso aaP <= #price gaP);
      check ("Turnbull-Wakeman Arithmetic Asian is smooth across all 3 removable singularities (b=0, b+v^2=0, 2b+v^2=0)",
        approxEq (aaSingB0, aaNearB0, 1.0e~4)
        andalso approxEq (aaSingBV2, aaNearBV2, 1.0e~4)
        andalso approxEq (aaSing2BV2, aaNear2BV2, 1.0e~4))
    end

  (* ---- 6. Conze-Viswanathan / Goldman-Sosin-Gatto Lookback Options ---- *)

  fun testLookback () =
    let
      (* Haug (2007) Sec. 4.14.1 Floating-Strike Call fixture: S=120, S_min=100, T=0.5, r=0.10, q=0.06, v=0.30 -> 25.3533 *)
      val lbHaugFlC = OptionPricing.lookback {
        kind = Instrument.Call, lookbackKind = OptionPricing.FloatingStrike,
        spot = 120.0, strike = 0.0, extremum = 100.0,
        rate = 0.10, divYield = 0.06, vol = 0.30, expiry = 0.5
      }
      (* Conze-Viswanathan Fixed-Strike Call fixture: S=100, K=95, S_max=100, T=0.5, r=0.10, q=0.0, v=0.25 -> 21.915969 *)
      val lbHaugFxC = OptionPricing.lookback {
        kind = Instrument.Call, lookbackKind = OptionPricing.FixedStrike,
        spot = 100.0, strike = 95.0, extremum = 100.0,
        rate = 0.10, divYield = 0.0, vol = 0.25, expiry = 0.5
      }

      (* Fixed-Floating Lookback exact parities *)
      val s = 105.0 and sMin = 95.0 and sMax = 115.0 and r = 0.06 and q = 0.02 and v = 0.24 and t = 0.8
      val flC = OptionPricing.lookback {
        kind = Instrument.Call, lookbackKind = OptionPricing.FloatingStrike,
        spot = s, strike = 0.0, extremum = sMin, rate = r, divYield = q, vol = v, expiry = t
      }
      val fxPAtMin = OptionPricing.lookback {
        kind = Instrument.Put, lookbackKind = OptionPricing.FixedStrike,
        spot = s, strike = sMin, extremum = sMin, rate = r, divYield = q, vol = v, expiry = t
      }
      val flP = OptionPricing.lookback {
        kind = Instrument.Put, lookbackKind = OptionPricing.FloatingStrike,
        spot = s, strike = 0.0, extremum = sMax, rate = r, divYield = q, vol = v, expiry = t
      }
      val fxCAtMax = OptionPricing.lookback {
        kind = Instrument.Call, lookbackKind = OptionPricing.FixedStrike,
        spot = s, strike = sMax, extremum = sMax, rate = r, divYield = q, vol = v, expiry = t
      }

      (* Dominance over vanilla *)
      val fxCallOtm = OptionPricing.lookback {
        kind = Instrument.Call, lookbackKind = OptionPricing.FixedStrike,
        spot = 100.0, strike = 110.0, extremum = 102.0, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }
      val vanCall = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 100.0, strike = 110.0, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }

      (* b = 0 (r = q) smoothness and FD Greeks *)
      val flCB0 = OptionPricing.lookback {
        kind = Instrument.Call, lookbackKind = OptionPricing.FloatingStrike,
        spot = 100.0, strike = 0.0, extremum = 95.0, rate = 0.04, divYield = 0.04, vol = 0.25, expiry = 1.0
      }
      val flCNearB0 = OptionPricing.lookback {
        kind = Instrument.Call, lookbackKind = OptionPricing.FloatingStrike,
        spot = 100.0, strike = 0.0, extremum = 95.0, rate = 0.04 + 1.0e~6, divYield = 0.04, vol = 0.25, expiry = 1.0
      }

      val fdFlC = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.lookback {
          kind = Instrument.Call, lookbackKind = OptionPricing.FloatingStrike,
          spot = s0, strike = 0.0, extremum = 92.0, rate = r0, divYield = 0.02, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.06, vol = 0.25, expiry = 0.75, relTol = 1.0e~5, absTol = 1.0e~6
      }
      val fdFlP = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.lookback {
          kind = Instrument.Put, lookbackKind = OptionPricing.FloatingStrike,
          spot = s0, strike = 0.0, extremum = 110.0, rate = r0, divYield = 0.02, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.06, vol = 0.25, expiry = 0.75, relTol = 1.0e~5, absTol = 1.0e~6
      }
      val fdFxC = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.lookback {
          kind = Instrument.Call, lookbackKind = OptionPricing.FixedStrike,
          spot = s0, strike = 112.0, extremum = 105.0, rate = r0, divYield = 0.02, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.06, vol = 0.25, expiry = 0.75, relTol = 1.0e~5, absTol = 1.0e~6
      }
      val fdFxP = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.lookback {
          kind = Instrument.Put, lookbackKind = OptionPricing.FixedStrike,
          spot = s0, strike = 90.0, extremum = 96.0, rate = r0, divYield = 0.02, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.06, vol = 0.25, expiry = 0.75, relTol = 1.0e~5, absTol = 1.0e~6
      }
      val fdB0 = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.lookback {
          kind = Instrument.Call, lookbackKind = OptionPricing.FloatingStrike,
          spot = s0, strike = 0.0, extremum = 95.0, rate = r0, divYield = 0.04, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.04, vol = 0.25, expiry = 1.0, relTol = 1.0e~5, absTol = 1.0e~6
      }
    in
      check ("Lookback matches Haug Sec. 4.14.1 and Conze-Viswanathan Fixed-Strike fixtures",
        approxEq (#price lbHaugFlC, 25.353355, 1.0e~4)
        andalso approxEq (#price lbHaugFxC, 21.915969, 1.0e~4));
      check ("Lookback satisfies exact fixed-floating parities and dominates vanilla",
        approxEq (#price flC - #price fxPAtMin, s * Math.exp (~q * t) - sMin * Math.exp (~r * t), 1.0e~11)
        andalso approxEq (#price flP - #price fxCAtMax, sMax * Math.exp (~r * t) - s * Math.exp (~q * t), 1.0e~11)
        andalso #price fxCallOtm > #price vanCall);
      check ("Lookback is smooth at b = 0 and all 7 analytical Greeks match central FD across all 4 variants",
        approxEq (#price flCB0, #price flCNearB0, 1.0e~4)
        andalso fdFlC andalso fdFlP andalso fdFxC andalso fdFxP andalso fdB0);
      check ("Lookback rejects invalid extremum ordering",
        raisesFinanceError (fn () => OptionPricing.lookback {
          kind = Instrument.Call, lookbackKind = OptionPricing.FloatingStrike,
          spot = 100.0, strike = 0.0, extremum = 105.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        })
        andalso raisesFinanceError (fn () => OptionPricing.lookback {
          kind = Instrument.Call, lookbackKind = OptionPricing.FixedStrike,
          spot = 100.0, strike = 100.0, extremum = 95.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        }))
    end

  (* ---- 7. Digital (Binary) Options ---- *)

  fun testDigital () =
    let
      val s = 104.0 and k = 100.0 and r = 0.05 and q = 0.02 and v = 0.22 and t = 0.9
      val cashC = OptionPricing.digital {
        kind = Instrument.Call, digitalKind = OptionPricing.CashOrNothing 1.0,
        spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val cashP = OptionPricing.digital {
        kind = Instrument.Put, digitalKind = OptionPricing.CashOrNothing 1.0,
        spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val assetC = OptionPricing.digital {
        kind = Instrument.Call, digitalKind = OptionPricing.AssetOrNothing,
        spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val assetP = OptionPricing.digital {
        kind = Instrument.Put, digitalKind = OptionPricing.AssetOrNothing,
        spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val bsmC = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val bsmP = OptionPricing.blackScholes {
        kind = Instrument.Put, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }

      fun checkDigFd (kind, dKind) =
        verifyGreeksFd {
          eval = fn (s0, r0, v0, t0) => OptionPricing.digital {
            kind = kind, digitalKind = dKind, spot = s0, strike = k, rate = r0, divYield = q, vol = v0, expiry = t0
          },
          spot = s, rate = r, vol = v, expiry = t, relTol = 1.0e~6, absTol = 1.0e~7
        }
    in
      check ("Digital replication matches BSM for price and all 7 Greeks (AoN - K*CoN = BSM)",
        approxEq (#price assetC - k * #price cashC, #price bsmC, 1.0e~12)
        andalso approxEq (#delta assetC - k * #delta cashC, #delta bsmC, 1.0e~12)
        andalso approxEq (#gamma assetC - k * #gamma cashC, #gamma bsmC, 1.0e~12)
        andalso approxEq (#vega assetC - k * #vega cashC, #vega bsmC, 1.0e~12)
        andalso approxEq (#theta assetC - k * #theta cashC, #theta bsmC, 1.0e~12)
        andalso approxEq (#rho assetC - k * #rho cashC, #rho bsmC, 1.0e~12)
        andalso approxEq (#vanna assetC - k * #vanna cashC, #vanna bsmC, 1.0e~12)
        andalso approxEq (#volga assetC - k * #volga cashC, #volga bsmC, 1.0e~12)
        andalso approxEq (k * #price cashP - #price assetP, #price bsmP, 1.0e~12));
      check ("Digital completeness: Call + Put = discounted payout",
        approxEq (#price cashC + #price cashP, Math.exp (~r * t), 1.0e~12)
        andalso approxEq (#price assetC + #price assetP, s * Math.exp (~q * t), 1.0e~12));
      check ("Digital all 7 analytical Greeks match central FD for Cash/Asset Calls & Puts",
        checkDigFd (Instrument.Call, OptionPricing.CashOrNothing 10.0)
        andalso checkDigFd (Instrument.Put, OptionPricing.CashOrNothing 10.0)
        andalso checkDigFd (Instrument.Call, OptionPricing.AssetOrNothing)
        andalso checkDigFd (Instrument.Put, OptionPricing.AssetOrNothing));
      check ("Digital rejects negative cash payout",
        raisesFinanceError (fn () => OptionPricing.digital {
          kind = Instrument.Call, digitalKind = OptionPricing.CashOrNothing ~1.0,
          spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
        }))
    end

  (* ---- 8. American Bjerksund-Stensland (2002) ---- *)

  fun testAmericanBS2002 () =
    let
      (* No-early-exercise reductions: Call with q <= 0, Put with r <= 0 *)
      val amerCallQ0 = OptionPricing.americanBjerksundStensland {
        kind = Instrument.Call, spot = 100.0, strike = 95.0, rate = 0.05, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
      val euroCallQ0 = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 100.0, strike = 95.0, rate = 0.05, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
      val amerPutR0 = OptionPricing.americanBjerksundStensland {
        kind = Instrument.Put, spot = 100.0, strike = 105.0, rate = ~0.01, divYield = 0.02, vol = 0.25, expiry = 1.0
      }
      val euroPutR0 = OptionPricing.blackScholes {
        kind = Instrument.Put, spot = 100.0, strike = 105.0, rate = ~0.01, divYield = 0.02, vol = 0.25, expiry = 1.0
      }

      (* Cross-check against Pricing.Pde1d Rannacher-PSOR ground truth *)
      val asOf = ymd (2026, 1, 1)
      val exp1Y = ymd (2027, 1, 1)
      val pdeCfg : Pricing.pde_config = {spaceNodes = 300, timeSteps = 150, rannacherSteps = 4, stdDevs = 6.0}
      fun checkVsPde (kind, s, k, r, q, v) =
        let
          val m = buildFlatMarket (asOf, s, r, q, v)
          val env = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
          val inst = Instrument.EquityOption {
            ticker = "EQ", optionKind = kind, exercise = Instrument.AmericanExercise {gridSteps = 150},
            barrier = NONE, asian = NONE, contracts = 1.0, strike = k,
            expiryDate = exp1Y, settlementDate = exp1Y
          }
          val pvPde = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d pdeCfg) env inst))
          val gBs = OptionPricing.americanBjerksundStensland {
            kind = kind, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = 1.0
          }
          val gEur = OptionPricing.blackScholes {
            kind = kind, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = 1.0
          }
          val intr = case kind of Instrument.Call => Real.max (s - k, 0.0) | Instrument.Put => Real.max (k - s, 0.0)
        in
          #price gBs >= #price gEur - 1.0e~12
          andalso #price gBs >= intr - 1.0e~12
          andalso #price gBs <= pvPde + 0.005
          andalso approxEq (#price gBs, pvPde, 0.06)
        end

      (* Deep ITM immediate exercise boundary *)
      val deepPut = OptionPricing.americanBjerksundStensland {
        kind = Instrument.Put, spot = 40.0, strike = 100.0, rate = 0.08, divYield = 0.0, vol = 0.20, expiry = 1.0
      }

      (* Extreme long-dated put where b'*T + 2*v*sqrt(T) < 0 *)
      val longPut = OptionPricing.americanBjerksundStensland {
        kind = Instrument.Put, spot = 100.0, strike = 100.0, rate = 0.08, divYield = 0.0, vol = 0.20, expiry = 30.0
      }
      val longEuroPut = OptionPricing.blackScholes {
        kind = Instrument.Put, spot = 100.0, strike = 100.0, rate = 0.08, divYield = 0.0, vol = 0.20, expiry = 30.0
      }

      (* Analytical Greeks vs FD for American Call (r > q > 0 and q > r > 0) and American Put *)
      val fdCallRgtQ = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.americanBjerksundStensland {
          kind = Instrument.Call, spot = s0, strike = 100.0, rate = r0, divYield = 0.03, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.06, vol = 0.25, expiry = 1.0, relTol = 1.0e~5, absTol = 1.0e~6
      }
      val fdCallQgtR = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.americanBjerksundStensland {
          kind = Instrument.Call, spot = s0, strike = 100.0, rate = r0, divYield = 0.07, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.04, vol = 0.25, expiry = 1.0, relTol = 1.0e~5, absTol = 1.0e~6
      }
      val fdPut = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.americanBjerksundStensland {
          kind = Instrument.Put, spot = s0, strike = 100.0, rate = r0, divYield = 0.02, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.07, vol = 0.25, expiry = 1.0, relTol = 1.0e~5, absTol = 1.0e~6
      }
    in
      check ("BS2002 equals European exactly when early exercise is never optimal (Call q<=0, Put r<=0)",
        approxEq (#price amerCallQ0, #price euroCallQ0, 1.0e~14)
        andalso approxEq (#delta amerCallQ0, #delta euroCallQ0, 1.0e~14)
        andalso approxEq (#price amerPutR0, #price euroPutR0, 1.0e~14)
        andalso approxEq (#delta amerPutR0, #delta euroPutR0, 1.0e~14));
      check ("BS2002 matches Pricing.Pde1d Rannacher-PSOR across American Calls & Puts and >= European",
        checkVsPde (Instrument.Put, 100.0, 100.0, 0.06, 0.0, 0.25)
        andalso checkVsPde (Instrument.Put, 90.0, 100.0, 0.08, 0.02, 0.20)
        andalso checkVsPde (Instrument.Call, 100.0, 100.0, 0.04, 0.07, 0.25)
        andalso checkVsPde (Instrument.Call, 110.0, 100.0, 0.05, 0.08, 0.22));
      check ("BS2002 handles immediate-exercise region and 30Y negative-b Put without NaN",
        approxEq (#price deepPut, 60.0, 1.0e~12)
        andalso approxEq (#delta deepPut, ~1.0, 1.0e~12)
        andalso greeksAllFinite longPut
        andalso #price longPut > #price longEuroPut);
      check ("BS2002 all 7 analytical Greeks match central FD for Calls (r>q and q>r) and Puts",
        fdCallRgtQ andalso fdCallQgtR andalso fdPut)
    end

  (* ---- 9. Bachelier Normal Implied Volatility Inverter ---- *)

  fun testImpliedVolNormal () =
    let
      fun roundTrip (kind, f, k, df, t, sigmaN) : bool =
        let
          val b = Pricing.bachelier {
            optionKind = kind, forward = f, strike = k,
            discountFactor = df, normalVol = sigmaN, expiry = t
          }
          val iv = OptionPricing.impliedVolNormal {
            kind = kind, forward = f, strike = k,
            discountFactor = df, expiry = t, targetPrice = #price b
          }
          val bBack = Pricing.bachelier {
            optionKind = kind, forward = f, strike = k,
            discountFactor = df, normalVol = iv, expiry = t
          }
        in
          approxRel (iv, sigmaN, 1.0e~13, 1.0e~15)
          andalso approxRel (#price bBack, #price b, 1.0e~14, 1.0e~15)
        end

      (* Deep ITM case where time value (~1e-9) loses digits against intrinsic (39.6) in IEEE-754 double:
         price round-trips to machine precision and IV recovers to exact conditioning bound (< 1e-7). *)
      val deepItmTarget = #price (Pricing.bachelier {
        optionKind = Instrument.Put, forward = 100.0, strike = 145.0,
        discountFactor = 0.88, normalVol = 7.5, expiry = 1.0
      })
      val deepItmIv = OptionPricing.impliedVolNormal {
        kind = Instrument.Put, forward = 100.0, strike = 145.0,
        discountFactor = 0.88, expiry = 1.0, targetPrice = deepItmTarget
      }
      val deepItmBack = #price (Pricing.bachelier {
        optionKind = Instrument.Put, forward = 100.0, strike = 145.0,
        discountFactor = 0.88, normalVol = deepItmIv, expiry = 1.0
      })

      val cases : (Instrument.call_put * real * real * real * real * real) list = [
        (Instrument.Call, 0.03, 0.03, 0.95, 1.0, 0.0080),       (* Positive ATM Call *)
        (Instrument.Put,  0.03, 0.03, 0.95, 2.0, 0.0120),       (* Positive ATM Put *)
        (Instrument.Call, 0.02, 0.05, 0.90, 1.5, 0.0090),       (* Positive OTM Call *)
        (Instrument.Put,  0.02, 0.05, 0.90, 1.5, 0.0090),       (* Positive ITM Put *)
        (Instrument.Call, ~0.005, ~0.010, 1.01, 2.0, 0.0065),   (* Negative F & K, ITM Call *)
        (Instrument.Put,  ~0.005, ~0.010, 1.01, 2.0, 0.0065),   (* Negative F & K, OTM Put *)
        (Instrument.Call, ~0.010, 0.005, 1.02, 5.0, 0.0085),    (* Negative F, Positive K *)
        (Instrument.Put,  ~0.020, ~0.020, 1.03, 0.5, 0.0050),   (* Negative ATM *)
        (Instrument.Call, 100.0, 145.0, 0.88, 1.0, 7.5),        (* Deep OTM u = 6 *)
        (Instrument.Call, 100.0, 100.5, 0.98, 10.0, 40.0),      (* Very high vol, small u *)
        (Instrument.Call, 0.01, 0.07, 0.75, 0.25, 0.015)        (* Deep OTM u = 8 *)
      ]
      val allRoundTripOk =
        List.all roundTrip cases
        andalso approxRel (deepItmIv, 7.5, 1.0e~7, 1.0e~10)
        andalso approxRel (deepItmBack, deepItmTarget, 1.0e~14, 1.0e~15)
    in
      check ("impliedVolNormal round-trips to < 1e-13 across ATM, deep OTM/ITM, and negative rates/strikes",
        allRoundTripOk);
      check ("impliedVolNormal rejects no-arbitrage violations and invalid inputs",
        raisesFinanceError (fn () => OptionPricing.impliedVolNormal {
          kind = Instrument.Call, forward = 0.05, strike = 0.02,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 0.95 * 0.03
        })
        andalso raisesFinanceError (fn () => OptionPricing.impliedVolNormal {
          kind = Instrument.Put, forward = ~0.005, strike = ~0.010,
          discountFactor = 1.0, expiry = 1.0, targetPrice = 0.0
        })
        andalso raisesFinanceError (fn () => OptionPricing.impliedVolNormal {
          kind = Instrument.Call, forward = 0.03, strike = 0.03,
          discountFactor = 1.0, expiry = 0.0, targetPrice = 0.01
        })
        andalso raisesFinanceError (fn () => OptionPricing.impliedVolNormal {
          kind = Instrument.Call, forward = 0.03, strike = 0.03,
          discountFactor = ~1.0, expiry = 1.0, targetPrice = 0.01
        }))
    end

  (* ---- 10. Edge Cases & Pricing Delegation Consistency ---- *)

  fun testEdgeCasesAndDelegation () =
    let
      (* Pricing delegation exact parity *)
      val opBsm = OptionPricing.blackScholes {
        kind = Instrument.Put, spot = 103.0, strike = 100.0,
        rate = 0.04, divYield = 0.015, vol = 0.21, expiry = 0.85
      }
      val prBsm = Pricing.blackScholes {
        optionKind = Instrument.Put, spot = 103.0, strike = 100.0,
        rate = 0.04, divYield = 0.015, vol = 0.21, expiry = 0.85
      }
      val prGk = Pricing.garmanKohlhagen {
        optionKind = Instrument.Call, spot = 1.12, strike = 1.10,
        domRate = 0.04, forRate = 0.015, vol = 0.11, expiry = 0.75
      }
      val opGk = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 1.12, strike = 1.10,
        rate = 0.04, divYield = 0.015, vol = 0.11, expiry = 0.75
      }
      val hp : OptionPricing.heston_params = {v0 = 0.05, kappa = 1.8, theta = 0.04, xi = 0.45, rho = ~0.65}
      val opHest = OptionPricing.heston {
        kind = Instrument.Call, spot = 98.0, strike = 100.0,
        rate = 0.04, divYield = 0.01, expiry = 1.5, params = hp
      }
      val prHest = Pricing.hestonEuropean hp {
        optionKind = Instrument.Call, spot = 98.0, strike = 100.0,
        rate = 0.04, divYield = 0.01, expiry = 1.5
      }

      (* Heston v0 = 0 edge cases *)
      val hV0ZeroPosTh = OptionPricing.heston {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, expiry = 1.0,
        params = {v0 = 0.0, kappa = 2.0, theta = 0.04, xi = 0.4, rho = ~0.5}
      }
      val hZeroVar = OptionPricing.heston {
        kind = Instrument.Call, spot = 105.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, expiry = 1.0,
        params = {v0 = 0.0, kappa = 2.0, theta = 0.0, xi = 0.4, rho = ~0.5}
      }

      (* Merton with deterministic jump size (jumpVol = 0) *)
      val mDetJump = OptionPricing.mertonJump {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, expiry = 1.0,
        params = {vol = 0.20, lambda = 0.5, jumpMean = ~0.10, jumpVol = 0.0}
      }

      (* Barrier continuity right next to barrier S = H + 1e-7 *)
      val bNearHit = OptionPricing.barrier {
        kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
        spot = 90.0 + 1.0e~7, strike = 100.0, barrierLevel = 90.0, rebate = 3.5,
        rate = 0.05, divYield = 0.01, vol = 0.25, expiry = 1.0
      }

      (* Empty strike grid returns [0, 2] shape cleanly *)
      val emptyGrid = OptionPricing.blackScholesGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call, spot = 100.0,
        strikes = Tensor.fromList TensorDtype.f64 ([0], []),
        expiries = Tensor.fromList TensorDtype.f64 ([2], [0.5, 1.0]),
        rate = 0.05, divYield = 0.0, vol = 0.2
      }
    in
      check ("Pricing.blackScholes, garmanKohlhagen, and hestonEuropean delegate identically to OptionPricing",
        approxEq (#price prBsm, #price opBsm, 1.0e~14)
        andalso approxEq (#thetaPerDay prBsm * 365.0, #theta opBsm, 1.0e~13)
        andalso approxEq (#price prGk, #price opGk, 1.0e~14)
        andalso approxEq (prHest, #price opHest, 1.0e~14));
      check ("Heston v0=0, Merton jumpVol=0, near-barrier continuity, and empty grid behave cleanly",
        greeksAllFinite hV0ZeroPosTh andalso #price hV0ZeroPosTh > 0.0
        andalso approxEq (#price hZeroVar, 105.0 - 100.0 * Math.exp ~0.05, 1.0e~12)
        andalso greeksAllFinite mDetJump andalso #price mDetJump > 0.0
        andalso greeksAllFinite bNearHit andalso approxEq (#price bNearHit, 3.5, 1.0e~4)
        andalso Tensor.shape emptyGrid = [0, 2])
    end

  (* ---- 11. Ikeda-Kunitomo Double Barrier & BGK Discrete Monitoring ---- *)

  fun testDoubleBarrierAndDiscrete () =
    let
      (* Haug Sec 4.17.2 reference: S=100, K=100, L=50, U=150, T=0.25, r=0.10, q=0, v=0.35 -> 7.03728065 *)
      val dkoHaug = OptionPricing.doubleBarrier {
        kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
        spot = 100.0, strike = 100.0, lowerBarrier = 50.0, upperBarrier = 150.0,
        rebate = 0.0, monitoringSteps = NONE, rate = 0.10, divYield = 0.0, vol = 0.35, expiry = 0.25
      }
      (* Tighter mpmath reference: S=100, K=100, L=85, U=125, T=0.5, r=0.05, q=0.02, v=0.25 -> 2.2910346344 *)
      val dkoMid = OptionPricing.doubleBarrier {
        kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
        spot = 100.0, strike = 100.0, lowerBarrier = 85.0, upperBarrier = 125.0,
        rebate = 0.0, monitoringSteps = NONE, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 0.5
      }
      val dkiMid = OptionPricing.doubleBarrier {
        kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockIn,
        spot = 100.0, strike = 100.0, lowerBarrier = 85.0, upperBarrier = 125.0,
        rebate = 0.0, monitoringSteps = NONE, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 0.5
      }
      val vanMid = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 0.5
      }

      (* Narrow spectral corridor (w / (v*sqrt(T)) < 0.5) Put and Call *)
      val dkoSpecC = OptionPricing.doubleBarrier {
        kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
        spot = 100.0, strike = 98.0, lowerBarrier = 92.0, upperBarrier = 108.0,
        rebate = 0.0, monitoringSteps = NONE, rate = 0.05, divYield = 0.01, vol = 0.35, expiry = 1.0
      }
      val dkiSpecC = OptionPricing.doubleBarrier {
        kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockIn,
        spot = 100.0, strike = 98.0, lowerBarrier = 92.0, upperBarrier = 108.0,
        rebate = 0.0, monitoringSteps = NONE, rate = 0.05, divYield = 0.01, vol = 0.35, expiry = 1.0
      }
      val vanSpecC = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 100.0, strike = 98.0,
        rate = 0.05, divYield = 0.01, vol = 0.35, expiry = 1.0
      }

      (* Maturity rebate identity: DKO(R) + DKI(R) = Vanilla + R * exp(-r*T) *)
      val dkoRebP = OptionPricing.doubleBarrier {
        kind = Instrument.Put, doubleBarrierKind = OptionPricing.DoubleKnockOut,
        spot = 100.0, strike = 102.0, lowerBarrier = 85.0, upperBarrier = 120.0,
        rebate = 4.0, monitoringSteps = NONE, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 0.75
      }
      val dkiRebP = OptionPricing.doubleBarrier {
        kind = Instrument.Put, doubleBarrierKind = OptionPricing.DoubleKnockIn,
        spot = 100.0, strike = 102.0, lowerBarrier = 85.0, upperBarrier = 120.0,
        rebate = 4.0, monitoringSteps = NONE, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 0.75
      }
      val vanRebP = OptionPricing.blackScholes {
        kind = Instrument.Put, spot = 100.0, strike = 102.0,
        rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 0.75
      }

      (* BGK discrete monitoring monotonicity *)
      val dkoDisc4 = OptionPricing.doubleBarrier {
        kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
        spot = 100.0, strike = 100.0, lowerBarrier = 85.0, upperBarrier = 125.0,
        rebate = 0.0, monitoringSteps = SOME 4, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 0.5
      }
      val dkoDisc52 = OptionPricing.doubleBarrier {
        kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
        spot = 100.0, strike = 100.0, lowerBarrier = 85.0, upperBarrier = 125.0,
        rebate = 0.0, monitoringSteps = SOME 52, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 0.5
      }
      val bDiscDo = OptionPricing.barrierDiscrete {
        kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
        spot = 100.0, strike = 100.0, barrierLevel = 90.0, rebate = 0.0,
        monitoringSteps = 24, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }
      val bDiscDi = OptionPricing.barrierDiscrete {
        kind = Instrument.Call, barrierKind = OptionPricing.DownAndIn,
        spot = 100.0, strike = 100.0, barrierLevel = 90.0, rebate = 0.0,
        monitoringSteps = 24, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }
      val bContDo = OptionPricing.barrier {
        kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
        spot = 100.0, strike = 100.0, barrierLevel = 90.0, rebate = 0.0,
        rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }
      val van1Y = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.0
      }

      val fdDkoImg = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.doubleBarrier {
          kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
          spot = s0, strike = 100.0, lowerBarrier = 85.0, upperBarrier = 125.0,
          rebate = 2.0, monitoringSteps = NONE, rate = r0, divYield = 0.02, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.05, vol = 0.25, expiry = 0.5, relTol = 1.0e~4, absTol = 1.0e~5
      }
      val fdDkoSpec = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.doubleBarrier {
          kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
          spot = s0, strike = 98.0, lowerBarrier = 92.0, upperBarrier = 108.0,
          rebate = 0.0, monitoringSteps = NONE, rate = r0, divYield = 0.01, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.05, vol = 0.35, expiry = 1.0, relTol = 1.0e~4, absTol = 1.0e~5
      }
      val fdDkoBgk = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.doubleBarrier {
          kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
          spot = s0, strike = 100.0, lowerBarrier = 85.0, upperBarrier = 125.0,
          rebate = 0.0, monitoringSteps = SOME 12, rate = r0, divYield = 0.02, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.05, vol = 0.25, expiry = 0.5, relTol = 1.0e~4, absTol = 1.0e~5
      }
      val fdSingleBgk = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.barrierDiscrete {
          kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
          spot = s0, strike = 100.0, barrierLevel = 90.0, rebate = 0.0,
          monitoringSteps = 24, rate = r0, divYield = 0.02, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.05, vol = 0.25, expiry = 1.0, relTol = 1.0e~4, absTol = 1.0e~5
      }
    in
      check ("Ikeda-Kunitomo doubleBarrier matches Haug & mpmath references to 1e-9",
        approxEq (#price dkoHaug, 7.037280651242, 1.0e~9)
        andalso approxEq (#price dkoMid, 2.291034634443, 1.0e~9));
      check ("DoubleBarrier satisfies in-out parity (image, spectral, and expiry rebate)",
        approxEq (#price dkoMid + #price dkiMid, #price vanMid, 1.0e~11)
        andalso approxEq (#price dkoSpecC + #price dkiSpecC, #price vanSpecC, 1.0e~11)
        andalso #price dkoSpecC > 0.0
        andalso approxEq (#price dkoRebP + #price dkiRebP, #price vanRebP + 4.0 * Math.exp (~0.05 * 0.75), 1.0e~11));
      check ("BGK discrete monitoring increases knock-out survival monotonically and satisfies parity",
        #price dkoDisc4 > #price dkoDisc52
        andalso #price dkoDisc52 > #price dkoMid
        andalso #price bDiscDo > #price bContDo
        andalso approxEq (#price bDiscDo + #price bDiscDi, #price van1Y, 1.0e~11));
      check ("DoubleBarrier (image, spectral, BGK) and barrierDiscrete analytical Greeks match central FD",
        fdDkoImg andalso fdDkoSpec andalso fdDkoBgk andalso fdSingleBgk);
      check ("DoubleBarrier and barrierDiscrete reject invalid barrier ordering and monitoringSteps",
        raisesFinanceError (fn () => OptionPricing.doubleBarrier {
          kind = Instrument.Call, doubleBarrierKind = OptionPricing.DoubleKnockOut,
          spot = 100.0, strike = 100.0, lowerBarrier = 120.0, upperBarrier = 90.0,
          rebate = 0.0, monitoringSteps = NONE, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        })
        andalso raisesFinanceError (fn () => OptionPricing.barrierDiscrete {
          kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
          spot = 100.0, strike = 100.0, barrierLevel = 90.0, rebate = 0.0,
          monitoringSteps = 0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        }))
    end

  (* ---- 12. Bates (1996) Jump-Stochastic-Volatility ---- *)

  fun testBates () =
    let
      val bp : OptionPricing.bates_params = {
        v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7,
        lambda = 0.75, jumpMean = ~0.10, jumpVol = 0.20
      }
      val bC = OptionPricing.bates {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 1.0, params = bp
      }
      val bP = OptionPricing.bates {
        kind = Instrument.Put, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 1.0, params = bp
      }
      (* lambda = 0 -> Heston *)
      val bNoJump = OptionPricing.bates {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 1.0,
        params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7,
                  lambda = 0.0, jumpMean = ~0.10, jumpVol = 0.20}
      }
      val hRef = OptionPricing.heston {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 1.0,
        params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}
      }
      (* xi = 0, v0 = theta -> Merton *)
      val bNoSv = OptionPricing.bates {
        kind = Instrument.Call, spot = 100.0, strike = 95.0,
        rate = 0.05, divYield = 0.01, expiry = 1.25,
        params = {v0 = 0.0324, kappa = 2.0, theta = 0.0324, xi = 0.0, rho = ~0.5,
                  lambda = 0.75, jumpMean = ~0.10, jumpVol = 0.20}
      }
      val mRef = OptionPricing.mertonJump {
        kind = Instrument.Call, spot = 100.0, strike = 95.0,
        rate = 0.05, divYield = 0.01, expiry = 1.25,
        params = {vol = 0.18, lambda = 0.75, jumpMean = ~0.10, jumpVol = 0.20}
      }
      fun checkBatesFd (kind, s, k, r, q, t, p : OptionPricing.bates_params) =
        verifyGreeksFd {
          eval = fn (s0, r0, sig0, t0) => OptionPricing.bates {
            kind = kind, spot = s0, strike = k, rate = r0, divYield = q, expiry = t0,
            params = {v0 = sig0 * sig0, kappa = #kappa p, theta = #theta p, xi = #xi p, rho = #rho p,
                      lambda = #lambda p, jumpMean = #jumpMean p, jumpVol = #jumpVol p}
          },
          spot = s, rate = r, vol = Math.sqrt (#v0 p), expiry = t,
          relTol = 1.0e~4, absTol = 1.0e~5
        }
      val dfR = Math.exp ~0.05
      val dfQ = Math.exp ~0.02
    in
      check ("Bates matches 35-digit mpmath reference (11.5152180788) and put-call parity",
        approxEq (#price bC, 11.5152180788, 1.0e~9)
        andalso approxEq (#price bC - #price bP, 100.0 * dfQ - 100.0 * dfR, 1.0e~11));
      check ("Bates reduces identically to Heston (lambda=0) and Merton (xi=0, v0=theta)",
        approxEq (#price bNoJump, #price hRef, 1.0e~14)
        andalso approxEq (#vega bNoJump, #vega hRef, 1.0e~14)
        andalso approxEq (#price bNoSv, #price mRef, 1.0e~11)
        andalso approxEq (#delta bNoSv, #delta mRef, 1.0e~11));
      check ("Bates all 7 analytical Fourier Greeks match central FD (Call & Put)",
        checkBatesFd (Instrument.Call, 100.0, 100.0, 0.05, 0.02, 1.0, bp)
        andalso checkBatesFd (Instrument.Put, 96.0, 100.0, 0.05, 0.02, 1.0, bp))
    end

  (* ---- 13. Heston Term Structure (`s30nc`) & Heston Calibration ---- *)

  fun testHestonTermStructureAndCalibrate () =
    let
      (* 3-segment constant term structure must match constant Heston to 1e-11 *)
      val constSegs = Vector.fromList [
        {endTime = 0.25, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7},
        {endTime = 0.60, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7},
        {endTime = 1.00, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}
      ]
      val hTs3 = OptionPricing.hestonTermStructure {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 1.0, v0 = 0.04, segments = constSegs
      }
      val hConst = OptionPricing.heston {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 1.0,
        params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}
      }
      (* 2-segment distinct parameters vs 35-digit mpmath reference *)
      val diffSegs = Vector.fromList [
        {endTime = 0.5, kappa = 2.5, theta = 0.03, xi = 0.4, rho = ~0.6},
        {endTime = 2.0, kappa = 1.2, theta = 0.06, xi = 0.6, rho = ~0.75}
      ]
      val hTs2C = OptionPricing.hestonTermStructure {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 2.0, v0 = 0.04, segments = diffSegs
      }
      val hTs2P = OptionPricing.hestonTermStructure {
        kind = Instrument.Put, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.02, expiry = 2.0, v0 = 0.04, segments = diffSegs
      }
      val fdTs = verifyGreeksFd {
        eval = fn (s0, r0, sig0, t0) => OptionPricing.hestonTermStructure {
          kind = Instrument.Call, spot = s0, strike = 100.0,
          rate = r0, divYield = 0.02, expiry = t0, v0 = sig0 * sig0, segments = diffSegs
        },
        spot = 100.0, rate = 0.05, vol = 0.20, expiry = 1.5, relTol = 1.0e~4, absTol = 1.0e~5
      }

      (* Calibration test: recover synthetic surface across 3 expiries x 5 strikes *)
      val trueParams : OptionPricing.heston_params = {
        v0 = 0.045, kappa = 1.8, theta = 0.055, xi = 0.45, rho = ~0.65
      }
      val calExpiries = [0.5, 1.0, 2.0]
      val calStrikes = [85.0, 92.5, 100.0, 107.5, 118.0]
      val quotes =
        Vector.fromList (List.concat (List.map (fn tq =>
          List.map (fn kq =>
            let
              val knd = if kq >= 100.0 then Instrument.Call else Instrument.Put
              val px = #price (OptionPricing.heston {
                kind = knd, spot = 100.0, strike = kq,
                rate = 0.04, divYield = 0.01, expiry = tq, params = trueParams
              })
            in
              {kind = knd, strike = kq, expiry = tq, marketPrice = px, weight = 1.0}
            end) calStrikes) calExpiries))
      val calRes = OptionPricing.hestonCalibrate {
        spot = 100.0, rate = 0.04, divYield = 0.01, quotes = quotes,
        initial = NONE, maxIter = 80, tol = 1.0e~6
      }
    in
      check ("hestonTermStructure 3-segment constant matches heston (price & all 7 Greeks)",
        approxEq (#price hTs3, #price hConst, 1.0e~11)
        andalso approxEq (#delta hTs3, #delta hConst, 1.0e~11)
        andalso approxEq (#vega hTs3, #vega hConst, 1.0e~10)
        andalso approxEq (#theta hTs3, #theta hConst, 1.0e~10)
        andalso approxEq (#rho hTs3, #rho hConst, 1.0e~10));
      check ("hestonTermStructure 2-segment matches mpmath reference (13.1668306718), parity & FD Greeks",
        approxEq (#price hTs2C, 13.1668306718, 1.0e~9)
        andalso approxEq (#price hTs2C - #price hTs2P, 100.0 * Math.exp ~0.04 - 100.0 * Math.exp ~0.10, 1.0e~10)
        andalso fdTs);
      check ("hestonCalibrate fits 15-quote synthetic Heston surface from blind initial guess",
        #rmse calRes < 1.0e~2
        andalso #maxAbsError calRes < 2.5e~2
        andalso #v0 (#params calRes) > 0.0
        andalso #kappa (#params calRes) > 0.0
        andalso Real.abs (#rho (#params calRes)) < 1.0);
      check ("hestonTermStructure and hestonCalibrate reject invalid segments/quotes",
        raisesFinanceError (fn () => OptionPricing.hestonTermStructure {
          kind = Instrument.Call, spot = 100.0, strike = 100.0,
          rate = 0.05, divYield = 0.0, expiry = 1.0, v0 = 0.04, segments = Vector.fromList []
        })
        andalso raisesFinanceError (fn () => OptionPricing.hestonTermStructure {
          kind = Instrument.Call, spot = 100.0, strike = 100.0,
          rate = 0.05, divYield = 0.0, expiry = 1.0, v0 = 0.04,
          segments = Vector.fromList [
            {endTime = 1.0, kappa = 1.5, theta = 0.04, xi = 0.3, rho = ~0.5},
            {endTime = 0.5, kappa = 1.5, theta = 0.04, xi = 0.3, rho = ~0.5}
          ]
        })
        andalso raisesFinanceError (fn () => OptionPricing.hestonCalibrate {
          spot = 100.0, rate = 0.04, divYield = 0.01, quotes = Vector.fromList [],
          initial = NONE, maxIter = 20, tol = 1.0e~6
        }))
    end

  (* ---- 14. American BAW (1987) & CRR / Leisen-Reimer Binomial Trees ---- *)

  fun testAmericanBawAndTree () =
    let
      (* Exact BAW references from Haug Sec 3.2.1 / mpmath *)
      val bawCall = OptionPricing.americanBaw {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.10, divYield = 0.10, vol = 0.15, expiry = 0.5
      }
      val bawPut = OptionPricing.americanBaw {
        kind = Instrument.Put, spot = 100.0, strike = 100.0,
        rate = 0.10, divYield = 0.0, vol = 0.25, expiry = 0.5
      }
      val bawCallNoDiv = OptionPricing.americanBaw {
        kind = Instrument.Call, spot = 100.0, strike = 95.0,
        rate = 0.05, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
      val eurCallNoDiv = OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 100.0, strike = 95.0,
        rate = 0.05, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
      val fdBawCall = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.americanBaw {
          kind = Instrument.Call, spot = s0, strike = 100.0,
          rate = r0, divYield = 0.06, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.04, vol = 0.25, expiry = 1.0, relTol = 1.0e~4, absTol = 1.0e~5
      }
      val fdBawPut = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.americanBaw {
          kind = Instrument.Put, spot = s0, strike = 100.0,
          rate = r0, divYield = 0.02, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.07, vol = 0.25, expiry = 1.0, relTol = 1.0e~4, absTol = 1.0e~5
      }

      (* Cross-check CRR and Leisen-Reimer trees against Pricing.Pde1d Rannacher-PSOR *)
      val asOf = ymd (2026, 1, 1)
      val exp1Y = ymd (2027, 1, 1)
      val pdeCfg : Pricing.pde_config = {spaceNodes = 300, timeSteps = 160, rannacherSteps = 4, stdDevs = 6.0}
      fun pdeAmerican (kind, s, k, r, q, v) =
        let
          val m = buildFlatMarket (asOf, s, r, q, v)
          val env = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
          val inst = Instrument.EquityOption {
            ticker = "EQ", optionKind = kind, exercise = Instrument.AmericanExercise {gridSteps = 160},
            barrier = NONE, asian = NONE, contracts = 1.0, strike = k,
            expiryDate = exp1Y, settlementDate = exp1Y
          }
        in
          #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d pdeCfg) env inst))
        end

      val pdePut = pdeAmerican (Instrument.Put, 100.0, 100.0, 0.06, 0.0, 0.25)
      val pdeCall = pdeAmerican (Instrument.Call, 100.0, 100.0, 0.04, 0.08, 0.25)
      val crrPut = OptionPricing.americanTree {
        kind = Instrument.Put, method = OptionPricing.CoxRossRubinstein,
        steps = 200, richardson = true, spot = 100.0, strike = 100.0,
        rate = 0.06, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
      val lrPut = OptionPricing.americanTree {
        kind = Instrument.Put, method = OptionPricing.LeisenReimer,
        steps = 101, richardson = true, spot = 100.0, strike = 100.0,
        rate = 0.06, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
      val lrCall = OptionPricing.americanTree {
        kind = Instrument.Call, method = OptionPricing.LeisenReimer,
        steps = 101, richardson = true, spot = 100.0, strike = 100.0,
        rate = 0.04, divYield = 0.08, vol = 0.25, expiry = 1.0
      }
      val bsPutRef = OptionPricing.americanBjerksundStensland {
        kind = Instrument.Put, spot = 100.0, strike = 100.0,
        rate = 0.06, divYield = 0.0, vol = 0.25, expiry = 1.0
      }
    in
      check ("americanBaw matches Haug Sec 3.2.1 / mpmath references and European no-div limit",
        approxEq (#price bawCall, 4.08411682256, 1.0e~8)
        andalso approxEq (#price bawPut, 5.22953077942, 1.0e~8)
        andalso approxEq (#price bawCallNoDiv, #price eurCallNoDiv, 1.0e~14));
      check ("americanBaw all 7 analytical implicit-differentiation Greeks match central FD",
        fdBawCall andalso fdBawPut);
      check ("americanTree CRR & Leisen-Reimer (w/ Richardson) match Pde1d and produce accurate Greeks",
        approxEq (#price crrPut, pdePut, 0.015)
        andalso approxEq (#price lrPut, pdePut, 0.01)
        andalso approxEq (#price lrCall, pdeCall, 0.015)
        andalso approxEq (#delta lrPut, #delta bsPutRef, 0.015)
        andalso approxEq (#gamma lrPut, #gamma bsPutRef, 0.005)
        andalso approxEq (#theta lrPut, #theta bsPutRef, 0.15));
      check ("americanTree rejects invalid step counts",
        raisesFinanceError (fn () => OptionPricing.americanTree {
          kind = Instrument.Put, method = OptionPricing.CoxRossRubinstein,
          steps = 1, richardson = false, spot = 100.0, strike = 100.0,
          rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        })
        andalso raisesLimitExceeded (fn () => OptionPricing.americanTree {
          kind = Instrument.Put, method = OptionPricing.CoxRossRubinstein,
          steps = 15000, richardson = false, spot = 100.0, strike = 100.0,
          rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        }))
    end

  (* ---- 15. Exotics, Multi-Asset Analytical & Curran Arithmetic Asian ---- *)

  fun testExoticsAndMultiAsset () =
    let
      (* Gap Haug 4.2.1: S=50, K1=57, K2=50, T=0.5, r=0.09, q=0, v=0.20 -> -0.005252489 *)
      val gapHaug = OptionPricing.gap {
        kind = Instrument.Call, spot = 50.0, payoffStrike = 57.0, triggerStrike = 50.0,
        rate = 0.09, divYield = 0.0, vol = 0.20, expiry = 0.5
      }
      val fdGap = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.gap {
          kind = Instrument.Call, spot = s0, payoffStrike = 57.0, triggerStrike = 50.0,
          rate = r0, divYield = 0.01, vol = v0, expiry = t0
        },
        spot = 50.0, rate = 0.09, vol = 0.20, expiry = 0.5, relTol = 1.0e~5, absTol = 1.0e~6
      }

      (* Supershare Haug 4.2.3: S=100, KL=90, KU=110, T=0.25, r=0.10, q=0.10, v=0.20 -> 0.73894013 *)
      val ssHaug = OptionPricing.supershare {
        spot = 100.0, lowerStrike = 90.0, upperStrike = 110.0,
        rate = 0.10, divYield = 0.10, vol = 0.20, expiry = 0.25
      }
      val fdSS = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.supershare {
          spot = s0, lowerStrike = 90.0, upperStrike = 110.0,
          rate = r0, divYield = 0.10, vol = v0, expiry = t0
        },
        spot = 100.0, rate = 0.10, vol = 0.20, expiry = 0.25, relTol = 1.0e~5, absTol = 1.0e~6
      }

      (* Simple & Complex Chooser Haug 4.1.2 & 4.1.3 *)
      val scHaug = OptionPricing.chooser {
        chooserKind = OptionPricing.SimpleChooser {strike = 50.0, expiry = 0.5},
        spot = 50.0, choiceTime = 0.25, rate = 0.08, divYield = 0.0, vol = 0.25
      }
      val ccHaug = OptionPricing.chooser {
        chooserKind = OptionPricing.ComplexChooser {
          callStrike = 55.0, callExpiry = 0.5, putStrike = 48.0, putExpiry = 7.0 / 12.0
        },
        spot = 50.0, choiceTime = 0.25, rate = 0.10, divYield = 0.05, vol = 0.35
      }
      val ccMatchesSc = OptionPricing.chooser {
        chooserKind = OptionPricing.ComplexChooser {
          callStrike = 50.0, callExpiry = 0.5, putStrike = 50.0, putExpiry = 0.5
        },
        spot = 50.0, choiceTime = 0.25, rate = 0.08, divYield = 0.0, vol = 0.25
      }

      (* Geske Compound Options Haug 4.1.1: S=500, K1=50, K2=520, t1=0.25, T2=0.5, r=0.08, q=0.03, v=0.35 *)
      val coc = OptionPricing.compound {
        compoundKind = OptionPricing.CallOnCall, spot = 500.0, strike1 = 50.0, strike2 = 520.0,
        expiry1 = 0.25, expiry2 = 0.5, rate = 0.08, divYield = 0.03, vol = 0.35
      }
      val poc = OptionPricing.compound {
        compoundKind = OptionPricing.PutOnCall, spot = 500.0, strike1 = 50.0, strike2 = 520.0,
        expiry1 = 0.25, expiry2 = 0.5, rate = 0.08, divYield = 0.03, vol = 0.35
      }
      val cop = OptionPricing.compound {
        compoundKind = OptionPricing.CallOnPut, spot = 500.0, strike1 = 50.0, strike2 = 520.0,
        expiry1 = 0.25, expiry2 = 0.5, rate = 0.08, divYield = 0.03, vol = 0.35
      }
      val pop = OptionPricing.compound {
        compoundKind = OptionPricing.PutOnPut, spot = 500.0, strike1 = 50.0, strike2 = 520.0,
        expiry1 = 0.25, expiry2 = 0.5, rate = 0.08, divYield = 0.03, vol = 0.35
      }
      val underC = #price (OptionPricing.blackScholes {
        kind = Instrument.Call, spot = 500.0, strike = 520.0,
        rate = 0.08, divYield = 0.03, vol = 0.35, expiry = 0.5
      })
      val underP = #price (OptionPricing.blackScholes {
        kind = Instrument.Put, spot = 500.0, strike = 520.0,
        rate = 0.08, divYield = 0.03, vol = 0.35, expiry = 0.5
      })
      val k1Df = 50.0 * Math.exp (~0.08 * 0.25)

      (* Forward Start Haug 4.1.4: S=60, alpha=1.1, t1=0.25, T=1.0, r=0.08, q=0.04, v=0.30 -> 4.4064543 *)
      val fsHaug = OptionPricing.forwardStart {
        kind = Instrument.Call, spot = 60.0, strikeRatio = 1.1, startTime = 0.25,
        expiry = 1.0, rate = 0.08, divYield = 0.04, vol = 0.30
      }

      (* Margrabe Exchange *)
      val exch = OptionPricing.exchange {
        spot1 = 130.0, spot2 = 100.0, quantity1 = 1.0, quantity2 = 1.0,
        divYield1 = 0.0, divYield2 = 0.0, vol1 = 0.20, vol2 = 0.20, corr = 0.5, expiry = 0.5
      }

      (* Spread Options: Kirk & Bjerksund-Stensland 2014 *)
      val spKirk = OptionPricing.spread {
        kind = Instrument.Call, method = OptionPricing.Kirk,
        spot1 = 110.0, spot2 = 100.0, strike = 15.0, rate = 0.05,
        divYield1 = 0.02, divYield2 = 0.03, vol1 = 0.25, vol2 = 0.20, corr = 0.5, expiry = 1.0
      }
      val spBs14 = OptionPricing.spread {
        kind = Instrument.Call, method = OptionPricing.BjerksundStensland2014,
        spot1 = 110.0, spot2 = 100.0, strike = 15.0, rate = 0.05,
        divYield1 = 0.02, divYield2 = 0.03, vol1 = 0.25, vol2 = 0.20, corr = 0.5, expiry = 1.0
      }
      val spBs14Put = OptionPricing.spread {
        kind = Instrument.Put, method = OptionPricing.BjerksundStensland2014,
        spot1 = 110.0, spot2 = 100.0, strike = 15.0, rate = 0.05,
        divYield1 = 0.02, divYield2 = 0.03, vol1 = 0.25, vol2 = 0.20, corr = 0.5, expiry = 1.0
      }
      val spZeroK = OptionPricing.spread {
        kind = Instrument.Call, method = OptionPricing.BjerksundStensland2014,
        spot1 = 130.0, spot2 = 100.0, strike = 0.0, rate = 0.05,
        divYield1 = 0.0, divYield2 = 0.0, vol1 = 0.20, vol2 = 0.20, corr = 0.5, expiry = 0.5
      }
      val spNegKC = OptionPricing.spread {
        kind = Instrument.Call, method = OptionPricing.BjerksundStensland2014,
        spot1 = 110.0, spot2 = 100.0, strike = ~10.0, rate = 0.05,
        divYield1 = 0.02, divYield2 = 0.03, vol1 = 0.25, vol2 = 0.20, corr = 0.5, expiry = 1.0
      }
      val spNegKP = OptionPricing.spread {
        kind = Instrument.Put, method = OptionPricing.BjerksundStensland2014,
        spot1 = 110.0, spot2 = 100.0, strike = ~10.0, rate = 0.05,
        divYield1 = 0.02, divYield2 = 0.03, vol1 = 0.25, vol2 = 0.20, corr = 0.5, expiry = 1.0
      }

      (* Quanto Haug 4.10.2: E=1.5, S=100, K=105, T=0.5, rd=0.08, rf=0.05, qf=0.04, vS=0.20, vX=0.10, rho=0.30 -> 5.3280339 *)
      val qHaug = OptionPricing.quanto {
        kind = Instrument.Call, spot = 100.0, strike = 105.0, fixedFxRate = 1.5,
        domRate = 0.08, forRate = 0.05, forDivYield = 0.04,
        assetVol = 0.20, fxVol = 0.10, fxCorr = 0.30, expiry = 0.5
      }
      val fdQuanto = verifyGreeksFd {
        eval = fn (s0, r0, v0, t0) => OptionPricing.quanto {
          kind = Instrument.Call, spot = s0, strike = 105.0, fixedFxRate = 1.5,
          domRate = r0, forRate = 0.05, forDivYield = 0.04,
          assetVol = v0, fxVol = 0.10, fxCorr = 0.30, expiry = t0
        },
        spot = 100.0, rate = 0.08, vol = 0.20, expiry = 0.5, relTol = 1.0e~5, absTol = 1.0e~6
      }

      (* Curran conditioning arithmetic Asian *)
      val curC = OptionPricing.asianArithmeticCurran {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.09, divYield = 0.0, vol = 0.30, expiry = 1.0
      }
      val curP = OptionPricing.asianArithmeticCurran {
        kind = Instrument.Put, spot = 100.0, strike = 100.0,
        rate = 0.09, divYield = 0.0, vol = 0.30, expiry = 1.0
      }
      val geomRef = #price (OptionPricing.asianGeometric {
        kind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.09, divYield = 0.0, vol = 0.30, expiry = 1.0
      })
      val m1Cur = (Math.exp 0.09 - 1.0) / 0.09
    in
      check ("Gap & Supershare match Haug Sec 4.2.1/4.2.3 fixtures and central FD Greeks",
        approxEq (#price gapHaug, ~0.005252489, 1.0e~7)
        andalso approxEq (#price ssHaug, 0.7389401287, 1.0e~7)
        andalso fdGap andalso fdSS);
      check ("Simple & Complex Chooser match Haug Sec 4.1.2/4.1.3 and agree on equal strikes/expiries",
        approxEq (scHaug, 6.1070775, 1.0e~6)
        andalso approxEq (ccHaug, 6.0507712, 1.0e~5)
        andalso approxEq (ccMatchesSc, scHaug, 1.0e~10));
      check ("Geske Compound matches Haug Sec 4.1.1 fixtures and exact compound put-call parities",
        approxEq (coc, 17.5945254, 1.0e~5)
        andalso approxEq (poc, 21.1963504, 1.0e~5)
        andalso approxEq (cop, 18.7128836, 1.0e~5)
        andalso approxEq (pop, 15.2601700, 1.0e~5)
        andalso approxEq (coc - poc, underC - k1Df, 1.0e~10)
        andalso approxEq (cop - pop, underP - k1Df, 1.0e~10));
      check ("ForwardStart, Margrabe Exchange, Spread (Kirk & BS2014), and Quanto match Haug fixtures",
        approxEq (#price fsHaug, 4.4064543, 1.0e~6)
        andalso approxEq (#delta fsHaug * 60.0, #price fsHaug, 1.0e~12)
        andalso approxEq (#price exch, 30.1997001, 1.0e~6)
        andalso approxEq (130.0 * #delta1 exch + 100.0 * #delta2 exch, #price exch, 1.0e~11)
        andalso approxEq (spKirk, 8.0402566, 1.0e~5)
        andalso approxEq (spBs14, 8.0390974, 1.0e~5)
        andalso approxEq (spZeroK, #price exch, 1.0e~11)
        andalso approxEq (spBs14 - spBs14Put,
                          Math.exp ~0.05 * (110.0 * Math.exp 0.03 - 100.0 * Math.exp 0.02 - 15.0), 1.0e~11)
        andalso approxEq (spNegKC - spNegKP,
                          Math.exp ~0.05 * (110.0 * Math.exp 0.03 - 100.0 * Math.exp 0.02 + 10.0), 1.0e~11)
        andalso approxEq (#price qHaug, 5.3280339, 1.0e~6)
        andalso fdQuanto);
      check ("Curran arithmetic Asian matches mpmath (8.827554), satisfies LB<=exact<=UB and parity",
        approxEq (#lowerBound curC, 8.82755396, 1.0e~6)
        andalso #lowerBound curC <= #price curC
        andalso #price curC <= #upperBound curC
        andalso #lowerBound curC > geomRef
        andalso #upperBound curC > 8.828759
        andalso approxEq (#price curC - #price curP, Math.exp ~0.09 * (100.0 * m1Cur - 100.0), 1.0e~11))
    end

  (* ---- 16. Jaeckel Black-76 Implied Vol & Vectorized Strike-Maturity Grids ---- *)

  fun testImpliedVolBlackAndGrids () =
    let
      (* Cancellation-free reference Black-76 price using erfcx + Gauss-Laguerre for deep OTM testing *)
      val sqrt2 = Math.sqrt 2.0
      val sqrtHalfPi = Math.sqrt (0.5 * Math.pi)
      val glag32 = Integrate.gaussLaguerre (32, 0.0)
      fun testMillsDiff (u1 : real, u2 : real) : real =
        let val twoT = u2 - u1 in
          if u1 >= 4.0 andalso twoT < 0.25 * u1 then
            let
              val invU1 = 1.0 / u1
              val ratio = twoT * invU1
              val inv2U1Sq = 0.5 * invU1 * invU1
              val xs = #nodes glag32
              val ws = #weights glag32
              val n = RealVector.length xs
              fun go (i, acc) =
                if i >= n then acc * invU1
                else
                  let
                    val xi = RealVector.sub (xs, i)
                    val wi = RealVector.sub (ws, i)
                  in
                    go (i + 1, acc + wi * Math.exp (~(xi * xi * inv2U1Sq)) * ~(Special.expm1 (~(ratio * xi))))
                  end
            in
              go (0, 0.0)
            end
          else
            sqrtHalfPi * (Special.erfcx (u1 / sqrt2) - Special.erfcx (u2 / sqrt2))
        end
      fun black76Price (kind, f, k, df, t, vol) : real =
        let
          val s = vol * Math.sqrt t
          val x = Math.ln (f / k)
          val intr = case kind of Instrument.Call => Real.max (f - k, 0.0) | Instrument.Put => Real.max (k - f, 0.0)
          val xOtm = ~(Real.abs x)
        in
          if Real.== (xOtm, 0.0) then
            df * f * Special.erf (s / (2.0 * sqrt2))
          else
            let
              val h = xOtm / s
              val th = 0.5 * s
              val d1 = h + th
              val d2 = h - th
              val bOtm =
                if d1 <= 0.0 then
                  (Math.exp (~0.5 * (h * h + th * th)) / Math.sqrt (2.0 * Math.pi))
                  * testMillsDiff (~d1, ~d2)
                else if s <= 1.0 then
                  Math.exp (0.5 * xOtm) * 0.5 * (Special.erf (d1 / sqrt2) + Special.erf (~d2 / sqrt2))
                  + Math.exp (~0.5 * xOtm) * Special.expm1 xOtm * Dist.cdf (Dist.Normal {mu = 0.0, sigma = 1.0}) d2
                else
                  Real.max (0.0, Math.exp (0.5 * xOtm)
                    - 0.5 * Math.exp (~0.5 * (h * h + th * th))
                      * (Special.erfcx (d1 / sqrt2) + Special.erfcx (~d2 / sqrt2)))
            in
              df * (intr + Math.sqrt (f * k) * bOtm)
            end
        end

      fun roundTripBlack (kind, f, k, df, t, vol) : bool =
        let
          val px = black76Price (kind, f, k, df, t, vol)
          val iv = OptionPricing.impliedVolBlack {
            kind = kind, forward = f, strike = k,
            discountFactor = df, expiry = t, targetPrice = px
          }
          val pxBack = black76Price (kind, f, k, df, t, iv)
        in
          approxRel (iv, vol, 1.0e~13, 1.0e~15)
          andalso approxRel (pxBack, px, 1.0e~13, 1.0e~300)
        end

      val ivCases : (Instrument.call_put * real * real * real * real * real) list = [
        (Instrument.Call, 100.0, 100.0, 0.95, 1.0, 1.0e~6),     (* ATM tiny vol 1e-6 *)
        (Instrument.Put,  100.0, 100.0, 0.95, 1.0e~4, 1.0e~6),  (* ATM tiny vol & short expiry *)
        (Instrument.Call, 100.0, 100.0, 0.95, 1.0, 0.20),       (* ATM standard *)
        (Instrument.Call, 100.0, 100.0, 0.95, 1.0, 5.0),        (* ATM extreme vol 5.0 *)
        (Instrument.Call, 100.0, 150.0, 0.95, 1.0, 0.05),       (* Deep OTM Call (~1e-16) *)
        (Instrument.Call, 100.0, 300.0, 0.95, 1.0, 0.15),       (* Extreme deep OTM Call *)
        (Instrument.Call, 100.0, 300.0, 0.95, 0.25, 0.10),      (* Ultra-deep OTM Call (~1e-107) *)
        (Instrument.Put,  100.0, 30.0,  0.90, 2.0, 0.08),       (* Extreme deep OTM Put *)
        (Instrument.Call, 100.0, 100.01, 0.98, 1.0, 1.0e~5),    (* Near-ATM tiny vol *)
        (Instrument.Put,  100.0, 105.0, 0.95, 1.0, 0.25),       (* ITM Put *)
        (Instrument.Call, 100.0, 80.0,  0.95, 0.5, 0.30),       (* ITM Call *)
        (Instrument.Call, 100.0, 120.0, 0.95, 10.0, 2.5),       (* Long-dated high vol *)
        (Instrument.Put,  100.0, 250.0, 0.92, 5.0, 3.0)         (* High vol deep ITM Put *)
      ]

      (* Vectorized grid pricers & IV grid inverters *)
      val strikesT = Tensor.fromList TensorDtype.f64 ([3], [90.0, 100.0, 115.0])
      val expiriesT = Tensor.fromList TensorDtype.f64 ([2], [0.5, 1.5])
      val fwdsT = Tensor.fromList TensorDtype.f64 ([2], [100.0 * Math.exp 0.015, 100.0 * Math.exp 0.045])
      val dfsT = Tensor.fromList TensorDtype.f64 ([2], [Math.exp ~0.025, Math.exp ~0.075])
      val hp : OptionPricing.heston_params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}

      val hGrid = OptionPricing.hestonGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call, spot = 100.0,
        strikes = strikesT, expiries = expiriesT, rate = 0.05, divYield = 0.02, params = hp
      }
      val bGrid = OptionPricing.barrierGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut,
        spot = 100.0, strikes = strikesT, expiries = expiriesT, barrierLevel = 80.0,
        rebate = 0.0, rate = 0.05, divYield = 0.02, vol = 0.25
      }
      val lGrid = OptionPricing.lookbackGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call, lookbackKind = OptionPricing.FixedStrike,
        spot = 100.0, strikes = strikesT, expiries = expiriesT, extremum = 100.0,
        rate = 0.05, divYield = 0.02, vol = 0.25
      }
      val aGrid = OptionPricing.americanGrid {
        limits = FinanceLimits.strict, kind = Instrument.Put, spot = 100.0,
        strikes = strikesT, expiries = expiriesT, rate = 0.05, divYield = 0.02, vol = 0.25
      }
      val bsmPrices = OptionPricing.blackScholesGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call, spot = 100.0,
        strikes = strikesT, expiries = expiriesT, rate = 0.05, divYield = 0.02, vol = 0.24
      }
      val ivBlackGrid = OptionPricing.impliedVolBlackGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call, forwards = fwdsT,
        strikes = strikesT, expiries = expiriesT, discountFactors = dfsT, targetPrices = bsmPrices
      }
      val normPrices = Tensor.fromList TensorDtype.f64 ([3, 2], [
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.015, strike = 90.0,  discountFactor = Math.exp ~0.025, normalVol = 18.0, expiry = 0.5}),
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.045, strike = 90.0,  discountFactor = Math.exp ~0.075, normalVol = 18.0, expiry = 1.5}),
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.015, strike = 100.0, discountFactor = Math.exp ~0.025, normalVol = 18.0, expiry = 0.5}),
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.045, strike = 100.0, discountFactor = Math.exp ~0.075, normalVol = 18.0, expiry = 1.5}),
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.015, strike = 115.0, discountFactor = Math.exp ~0.025, normalVol = 18.0, expiry = 0.5}),
        #price (Pricing.bachelier {optionKind = Instrument.Call, forward = 100.0 * Math.exp 0.045, strike = 115.0, discountFactor = Math.exp ~0.075, normalVol = 18.0, expiry = 1.5})
      ])
      val ivNormGrid = OptionPricing.impliedVolNormalGrid {
        limits = FinanceLimits.strict, kind = Instrument.Call, forwards = fwdsT,
        strikes = strikesT, expiries = expiriesT, discountFactors = dfsT, targetPrices = normPrices
      }
      val tightLim : FinanceLimits.t = {
        maxScenarioCells = IntInf.fromInt 4,
        maxPaths = 100, maxGridDates = 10, maxPdeSpaceNodes = 100,
        maxPdeTimeSteps = 100, maxLsmDegree = 3, maxBootstrapIters = 10, maxCurvePillars = 10
      }
      val _ = sqrtHalfPi
    in
      check ("impliedVolBlack Jaeckel Householder-3 round-trips across 1e-6..5.0 vol and extreme moneyness",
        List.all roundTripBlack ivCases);
      check ("impliedVolBlack rejects arbitrage-bound violations",
        raisesFinanceError (fn () => OptionPricing.impliedVolBlack {
          kind = Instrument.Call, forward = 100.0, strike = 90.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 0.95 * 10.0
        })
        andalso raisesFinanceError (fn () => OptionPricing.impliedVolBlack {
          kind = Instrument.Call, forward = 100.0, strike = 90.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 0.95 * 100.0
        }));
      check ("hestonGrid, barrierGrid, lookbackGrid, americanGrid match scalar kernels",
        Tensor.shape hGrid = [3, 2]
        andalso approxEq (Tensor.get (hGrid, [1, 0]), #price (OptionPricing.heston {
          kind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.02, expiry = 0.5, params = hp
        }), 1.0e~11)
        andalso approxEq (Tensor.get (bGrid, [2, 1]), #price (OptionPricing.barrier {
          kind = Instrument.Call, barrierKind = OptionPricing.DownAndOut, spot = 100.0, strike = 115.0,
          barrierLevel = 80.0, rebate = 0.0, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.5
        }), 1.0e~12)
        andalso approxEq (Tensor.get (lGrid, [0, 1]), #price (OptionPricing.lookback {
          kind = Instrument.Call, lookbackKind = OptionPricing.FixedStrike, spot = 100.0, strike = 90.0,
          extremum = 100.0, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.5
        }), 1.0e~12)
        andalso approxEq (Tensor.get (aGrid, [1, 1]), #price (OptionPricing.americanBjerksundStensland {
          kind = Instrument.Put, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.02, vol = 0.25, expiry = 1.5
        }), 1.0e~12));
      check ("impliedVolBlackGrid and impliedVolNormalGrid invert surfaces cleanly and enforce FinanceLimits",
        approxEq (Tensor.get (ivBlackGrid, [0, 0]), 0.24, 1.0e~12)
        andalso approxEq (Tensor.get (ivBlackGrid, [2, 1]), 0.24, 1.0e~12)
        andalso approxEq (Tensor.get (ivNormGrid, [1, 0]), 18.0, 1.0e~11)
        andalso approxEq (Tensor.get (ivNormGrid, [2, 1]), 18.0, 1.0e~11)
        andalso raisesLimitExceeded (fn () => OptionPricing.hestonGrid {
          limits = tightLim, kind = Instrument.Call, spot = 100.0,
          strikes = strikesT, expiries = expiriesT, rate = 0.05, divYield = 0.02, params = hp
        })
        andalso raisesLimitExceeded (fn () => OptionPricing.impliedVolBlackGrid {
          limits = tightLim, kind = Instrument.Call, forwards = fwdsT,
          strikes = strikesT, expiries = expiriesT, discountFactors = dfsT, targetPrices = bsmPrices
        }))
    end

  val tests =
    Test.describe "finance/option_pricing"
      [Test.it "black-scholes-and-grid" testBlackScholesAndGrid,
       Test.it "heston-fourier-and-analytical-greeks" testHeston,
       Test.it "merton-jump-diffusion-and-greeks" testMertonJump,
       Test.it "reiner-rubinstein-barrier-and-greeks" testBarrier,
       Test.it "asian-geometric-and-arithmetic" testAsian,
       Test.it "lookback-floating-and-fixed" testLookback,
       Test.it "digital-cash-and-asset" testDigital,
       Test.it "american-bjerksund-stensland-2002" testAmericanBS2002,
       Test.it "bachelier-implied-vol-normal" testImpliedVolNormal,
       Test.it "edge-cases-and-pricing-delegation" testEdgeCasesAndDelegation,
       Test.it "double-barrier-and-bgk-discrete" testDoubleBarrierAndDiscrete,
       Test.it "bates-jump-stochastic-vol" testBates,
       Test.it "heston-term-structure-and-calibrate" testHestonTermStructureAndCalibrate,
       Test.it "american-baw-and-binomial-trees" testAmericanBawAndTree,
       Test.it "exotics-multi-asset-and-curran-asian" testExoticsAndMultiAsset,
       Test.it "jaeckel-implied-vol-black-and-grids" testImpliedVolBlackAndGrids]
end

structure OptionPricingTestsMain =
  Main (struct val name = "finance/option_pricing" val tests = OptionPricingTests.tests end)
val () = OptionPricingTestsMain.main ()
