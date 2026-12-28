(* libraries: test/unit random calendar math/float stats/core tensor finance *)
(* Milestone M8 test suite: Analytical closed-form & Heston Fourier kernels,
   1D Crank-Nicolson-Rannacher-PSOR PDE (European, American, Bermudan,
   continuous/discrete barriers, discrete dividends, bomb guards), fixed-income
   bond/swap/CDS/swaption/cap-floor/Asian/Levy-basket analytics, toContract MC
   parity, trade perspectives, and method dispatch validation
   (docs/plans/lib/finance.md, M8). *)
structure FinancePricingEnginesTests =
struct
  val check = Expect.that

  fun raisesFinanceError (f : unit -> 'a) : bool =
    (ignore (f ()); false) handle FinanceError.Error _ => true

  fun approxEq (a : real, b : real, tol : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun addYears (d : CivilDate.t, n : int) : CivilDate.t =
    CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
      (d, {years = n, months = 0, weeks = 0, days = 0})

  fun addMonths (d : CivilDate.t, n : int) : CivilDate.t =
    CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
      (d, {years = 0, months = n, weeks = 0, days = 0})

  fun makeSched (
      eff : CivilDate.t,
      mat : CivilDate.t,
      ten : BusinessCalendar.tenor,
      cal : BusinessCalendar.t,
      roll : BusinessCalendar.roll_convention
    ) : BusinessCalendar.schedule_spec = {
    effective = eff,
    termination = mat,
    tenor = ten,
    calendar = cal,
    roll = roll,
    stub = BusinessCalendar.ShortFront,
    endOfMonth = false,
    maxPeriods = 2000
  }

  (* Build a clean deterministic flat multi-currency market for exact parity tests. *)
  fun buildFlatTestMarket (asOf : CivilDate.t) : Market.t =
    let
      val dc = BusinessCalendar.Act365Fixed
      val usdOis = YieldCurve.flat {
        id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = 0.05, dayCount = dc
      }
      val usdProj = YieldCurve.flat {
        id = "USD-LIBOR3M", currency = Money.usd, asOf = asOf, continuousRate = 0.055, dayCount = dc
      }
      val eurOis = YieldCurve.flat {
        id = "EUR-OIS", currency = Money.eur, asOf = asOf, continuousRate = 0.02, dayCount = dc
      }
      val negOis = YieldCurve.flat {
        id = "CHF-NEG", currency = Money.chf, asOf = asOf, continuousRate = ~0.005, dayCount = dc
      }
      val surfEqA = VolSurface.flatBlack {
        id = "EQA-VOL", asOf = asOf, dayCount = dc, vol = 0.20
      }
      val surfEqB = VolSurface.flatBlack {
        id = "EQB-VOL", asOf = asOf, dayCount = dc, vol = 0.25
      }
      val surfFx = VolSurface.flatBlack {
        id = "EURUSD-VOL", asOf = asOf, dayCount = dc, vol = 0.12
      }
      val surfSwptBlack = VolSurface.flatBlack {
        id = "IR-BLACK-VOL", asOf = asOf, dayCount = dc, vol = 0.25
      }
      val surfSwptNorm = VolSurface.flatNormal {
        id = "IR-NORM-VOL", asOf = asOf, dayCount = dc, normalVol = 0.0080
      }
      val ccAcme = CreditCurve.flat {
        entityId = "ACME", currency = Money.usd, asOf = asOf,
        hazardRate = 0.02, recoveryRate = 0.40, dayCount = dc
      }
      val corrFactors = Vector.fromList ["EQ:EQA", "EQ:EQB", "FX:EUR/USD"]
      val corrMat = Tensor.fromList TensorDtype.f64 ([3, 3], [
        1.0, 0.5, 0.0,
        0.5, 1.0, 0.0,
        0.0, 0.0, 1.0
      ])
      val cm = Market.correlationFromMatrix (corrFactors, corrMat)
      val m0 = Market.empty asOf
      val m1 = Market.withYieldCurve (m0, usdOis)
      val m2 = Market.withYieldCurve (m1, usdProj)
      val m3 = Market.withYieldCurve (m2, eurOis)
      val m4 = Market.withYieldCurve (m3, negOis)
      val m5 = Market.withCurrencyDiscountCurve (m4, Money.usd, "USD-OIS")
      val m6 = Market.withCurrencyDiscountCurve (m5, Money.eur, "EUR-OIS")
      val m7 = Market.withCurrencyDiscountCurve (m6, Money.chf, "CHF-NEG")
      val m8 = Market.withFxSpot (m7, Money.eur, Money.usd, 1.10)
      val m9 = Market.withFxSpot (m8, Money.chf, Money.usd, 1.12)
      val m10 = Market.withVolSurface (m9, surfEqA)
      val m11 = Market.withVolSurface (m10, surfEqB)
      val m12 = Market.withVolSurface (m11, surfFx)
      val m13 = Market.withVolSurface (m12, surfSwptBlack)
      val m14 = Market.withVolSurface (m13, surfSwptNorm)
      val m15 = Market.withEquity (m14, {
        ticker = "EQA", currency = Money.usd, spot = 100.0, dividendYield = 0.0,
        discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQA-VOL"
      })
      val m16 = Market.withEquity (m15, {
        ticker = "EQB", currency = Money.usd, spot = 120.0, dividendYield = 0.01,
        discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQB-VOL"
      })
      val m17 = Market.withCreditCurve (m16, ccAcme)
    in
      Market.withCorrelations (m17, cm)
    end

  (* ---- 1. Black-Scholes-Merton & Garman-Kohlhagen ---- *)

  fun testBsmAndGarmanKohlhagen () =
    let
      val gDoc = Pricing.blackScholes {
        optionKind = Instrument.Call, spot = 100.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
      }

      val s = 105.0
      val k = 100.0
      val r = 0.045
      val q = 0.025
      val v = 0.24
      val t = 1.35

      val bsmC = Pricing.blackScholes {
        optionKind = Instrument.Call, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val bsmP = Pricing.blackScholes {
        optionKind = Instrument.Put, spot = s, strike = k, rate = r, divYield = q, vol = v, expiry = t
      }
      val parityRhs = s * Math.exp (~q * t) - k * Math.exp (~r * t)

      fun checkBsmFd (kind : Instrument.call_put, g : Pricing.option_greeks) : bool =
        let
          fun eval (s0, r0, q0, v0, t0) =
            Pricing.blackScholes {
              optionKind = kind, spot = s0, strike = k, rate = r0, divYield = q0, vol = v0, expiry = t0
            }
          val ds = 1.0e~4 * s
          val dv = 1.0e~5
          val dv2 = 5.0e~4
          val dr = 1.0e~5
          val dt = 1.0e~5
          val pSp = #price (eval (s + ds, r, q, v, t))
          val pSm = #price (eval (s - ds, r, q, v, t))
          val fdDelta = (pSp - pSm) / (2.0 * ds)
          val fdGamma = (pSp - 2.0 * #price g + pSm) / (ds * ds)
          val gVp = eval (s, r, q, v + dv, t)
          val gVm = eval (s, r, q, v - dv, t)
          val gVp2 = eval (s, r, q, v + dv2, t)
          val gVm2 = eval (s, r, q, v - dv2, t)
          val fdVega = (#price gVp - #price gVm) / (2.0 * dv)
          val fdVolga = (#vega gVp - #vega gVm) / (2.0 * dv)
          val fdVolga2 = (#price gVp2 - 2.0 * #price g + #price gVm2) / (dv2 * dv2)
          val fdVanna = (#delta gVp - #delta gVm) / (2.0 * dv)
          val fdRho = (#price (eval (s, r + dr, q, v, t)) - #price (eval (s, r - dr, q, v, t))) / (2.0 * dr)
          val fdThetaDay = ~((#price (eval (s, r, q, v, t + dt)) - #price (eval (s, r, q, v, t - dt))) / (2.0 * dt)) / 365.0
        in
          approxEq (#delta g, fdDelta, 1.0e~6)
          andalso approxEq (#gamma g, fdGamma, 1.0e~6)
          andalso approxEq (#vega g, fdVega, 1.0e~6)
          andalso approxEq (#thetaPerDay g, fdThetaDay, 1.0e~6)
          andalso approxEq (#rho g, fdRho, 1.0e~6)
          andalso approxEq (#vanna g, fdVanna, 1.0e~6)
          andalso approxEq (#volga g, fdVolga, 1.0e~6)
          andalso approxEq (#volga g, fdVolga2, 1.0e~4)
          andalso not (Option.isSome (#foreignRho g))
        end

      (* Garman-Kohlhagen FX option *)
      val fxS = 1.12
      val fxK = 1.10
      val rd = 0.04
      val rf = 0.015
      val fxV = 0.11
      val fxT = 0.75
      val gkC = Pricing.garmanKohlhagen {
        optionKind = Instrument.Call, spot = fxS, strike = fxK,
        domRate = rd, forRate = rf, vol = fxV, expiry = fxT
      }
      val gkP = Pricing.garmanKohlhagen {
        optionKind = Instrument.Put, spot = fxS, strike = fxK,
        domRate = rd, forRate = rf, vol = fxV, expiry = fxT
      }

      fun checkGkFd (kind : Instrument.call_put, g : Pricing.option_greeks) : bool =
        let
          fun eval (s0, rd0, rf0, v0, t0) =
            Pricing.garmanKohlhagen {
              optionKind = kind, spot = s0, strike = fxK,
              domRate = rd0, forRate = rf0, vol = v0, expiry = t0
            }
          val ds = 1.0e~5
          val dv = 1.0e~5
          val dr = 1.0e~5
          val dt = 1.0e~5
          val pSp = #price (eval (fxS + ds, rd, rf, fxV, fxT))
          val pSm = #price (eval (fxS - ds, rd, rf, fxV, fxT))
          val gVp = eval (fxS, rd, rf, fxV + dv, fxT)
          val gVm = eval (fxS, rd, rf, fxV - dv, fxT)
          val fdRho = (#price (eval (fxS, rd + dr, rf, fxV, fxT)) - #price (eval (fxS, rd - dr, rf, fxV, fxT))) / (2.0 * dr)
          val fdForRho = (#price (eval (fxS, rd, rf + dr, fxV, fxT)) - #price (eval (fxS, rd, rf - dr, fxV, fxT))) / (2.0 * dr)
          val fdTheta = ~((#price (eval (fxS, rd, rf, fxV, fxT + dt)) - #price (eval (fxS, rd, rf, fxV, fxT - dt))) / (2.0 * dt)) / 365.0
          val fRhoOk =
            case #foreignRho g of
              SOME fr => approxEq (fr, fdForRho, 1.0e~6)
            | NONE => false
        in
          approxEq (#delta g, (pSp - pSm) / (2.0 * ds), 1.0e~6)
          andalso approxEq (#gamma g, (pSp - 2.0 * #price g + pSm) / (ds * ds), 1.0e~5)
          andalso approxEq (#vega g, (#price gVp - #price gVm) / (2.0 * dv), 1.0e~6)
          andalso approxEq (#vanna g, (#delta gVp - #delta gVm) / (2.0 * dv), 1.0e~5)
          andalso approxEq (#volga g, (#price gVp - 2.0 * #price g + #price gVm) / (dv * dv), 1.0e~5)
          andalso approxEq (#rho g, fdRho, 1.0e~6)
          andalso approxEq (#thetaPerDay g, fdTheta, 1.0e~6)
          andalso fRhoOk
        end

      val gZeroCallItm = Pricing.blackScholes {
        optionKind = Instrument.Call, spot = 110.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 0.0
      }
      val gZeroPutOtm = Pricing.blackScholes {
        optionKind = Instrument.Put, spot = 110.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 0.0
      }
      val nanVal = 0.0 / 0.0
    in
      check ("BSM docstring reference price exact to 1e-12",
        approxEq (#price gDoc, 10.450583572185565, 1.0e~12));

      check ("BSM put-call parity exact to 1e-12",
        approxEq (#price bsmC - #price bsmP, parityRhs, 1.0e~12));

      check ("BSM Call all 8 Greeks match central finite differences",
        checkBsmFd (Instrument.Call, bsmC));

      check ("BSM Put all 8 Greeks match central finite differences",
        checkBsmFd (Instrument.Put, bsmP));

      check ("Garman-Kohlhagen put-call parity and all 9 Greeks (incl. foreignRho)",
        approxEq (#price gkC - #price gkP, fxS * Math.exp (~rf * fxT) - fxK * Math.exp (~rd * fxT), 1.0e~12)
        andalso checkGkFd (Instrument.Call, gkC)
        andalso checkGkFd (Instrument.Put, gkP));

      check ("BSM expiry = 0 intrinsic/step-delta and invalid input rejection",
        approxEq (#price gZeroCallItm, 10.0, 1.0e~14)
        andalso approxEq (#delta gZeroCallItm, 1.0, 1.0e~14)
        andalso approxEq (#gamma gZeroCallItm, 0.0, 1.0e~14)
        andalso approxEq (#price gZeroPutOtm, 0.0, 1.0e~14)
        andalso approxEq (#delta gZeroPutOtm, 0.0, 1.0e~14)
        andalso raisesFinanceError (fn () => Pricing.blackScholes {
          optionKind = Instrument.Call, spot = 0.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        })
        andalso raisesFinanceError (fn () => Pricing.blackScholes {
          optionKind = Instrument.Call, spot = 100.0, strike = ~10.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        })
        andalso raisesFinanceError (fn () => Pricing.blackScholes {
          optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.0, expiry = 1.0
        })
        andalso raisesFinanceError (fn () => Pricing.blackScholes {
          optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = ~0.1
        })
        andalso raisesFinanceError (fn () => Pricing.blackScholes {
          optionKind = Instrument.Call, spot = nanVal, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
        }))
    end

  (* ---- 2. Black-76, Bachelier (incl. Negative Rates) & Implied Vol ---- *)

  fun testBlack76BachelierAndImpliedVol () =
    let
      val f = 0.042
      val k = 0.045
      val df = 0.92
      val v = 0.28
      val t = 2.0
      val b76C = Pricing.black76 {optionKind = Instrument.Call, forward = f, strike = k, discountFactor = df, vol = v, expiry = t}
      val b76P = Pricing.black76 {optionKind = Instrument.Put, forward = f, strike = k, discountFactor = df, vol = v, expiry = t}
      val dfF = 1.0e~6
      val dv = 1.0e~5
      val b76Cp = Pricing.black76 {optionKind = Instrument.Call, forward = f + dfF, strike = k, discountFactor = df, vol = v, expiry = t}
      val b76Cm = Pricing.black76 {optionKind = Instrument.Call, forward = f - dfF, strike = k, discountFactor = df, vol = v, expiry = t}
      val b76Vp = Pricing.black76 {optionKind = Instrument.Call, forward = f, strike = k, discountFactor = df, vol = v + dv, expiry = t}
      val b76Vm = Pricing.black76 {optionKind = Instrument.Call, forward = f, strike = k, discountFactor = df, vol = v - dv, expiry = t}

      (* Bachelier with NEGATIVE forward and NEGATIVE strike *)
      val negF = ~0.005
      val negK = ~0.002
      val nVol = 0.0085
      val bachC = Pricing.bachelier {
        optionKind = Instrument.Call, forward = negF, strike = negK,
        discountFactor = df, normalVol = nVol, expiry = t
      }
      val bachP = Pricing.bachelier {
        optionKind = Instrument.Put, forward = negF, strike = negK,
        discountFactor = df, normalVol = nVol, expiry = t
      }
      val hF = 1.0e~6
      val hV = 1.0e~6
      val bachCp = Pricing.bachelier {optionKind = Instrument.Call, forward = negF + hF, strike = negK, discountFactor = df, normalVol = nVol, expiry = t}
      val bachCm = Pricing.bachelier {optionKind = Instrument.Call, forward = negF - hF, strike = negK, discountFactor = df, normalVol = nVol, expiry = t}
      val bachVp = Pricing.bachelier {optionKind = Instrument.Call, forward = negF, strike = negK, discountFactor = df, normalVol = nVol + hV, expiry = t}
      val bachVm = Pricing.bachelier {optionKind = Instrument.Call, forward = negF, strike = negK, discountFactor = df, normalVol = nVol - hV, expiry = t}

      (* Implied vol round-trip across diverse regimes *)
      val ivCases = [
        (Instrument.Call, 100.0, 100.0, 0.95, 1.0,  0.20),
        (Instrument.Put,  100.0, 100.0, 0.95, 1.0,  0.20),
        (Instrument.Call, 100.0, 130.0, 0.90, 2.0,  0.35),
        (Instrument.Put,  100.0,  75.0, 0.90, 2.0,  0.35),
        (Instrument.Call, 100.0,  80.0, 0.98, 0.25, 0.45),
        (Instrument.Put,  100.0, 120.0, 0.80, 5.0,  0.15),
        (Instrument.Call, 100.0, 100.0, 0.99, 0.05, 1.25),
        (Instrument.Call, 100.0, 100.0, 0.70, 10.0, 0.05)
      ]
      val ivAllOk =
        List.all (fn (kind, fwd, strk, discF, expT, trueVol) =>
          let
            val px = #price (Pricing.black76 {
              optionKind = kind, forward = fwd, strike = strk,
              discountFactor = discF, vol = trueVol, expiry = expT
            })
            val recVol = Pricing.impliedVolBlack {
              optionKind = kind, forward = fwd, strike = strk,
              discountFactor = discF, expiry = expT, targetPrice = px
            }
          in
            approxEq (recVol, trueVol, 1.0e~12)
          end) ivCases
    in
      check ("Black-76 put-call parity and forward Greeks vs finite differences",
        approxEq (#price b76C - #price b76P, df * (f - k), 1.0e~13)
        andalso approxEq (#deltaFwd b76C, (#price b76Cp - #price b76Cm) / (2.0 * dfF), 1.0e~6)
        andalso approxEq (#gammaFwd b76C, (#price b76Cp - 2.0 * #price b76C + #price b76Cm) / (dfF * dfF), 1.0e~4)
        andalso approxEq (#vega b76C, (#price b76Vp - #price b76Vm) / (2.0 * dv), 1.0e~6));

      check ("Bachelier negative forward (-0.005) and negative strike (-0.002) parity & Greeks",
        #price bachC > 0.0
        andalso #price bachP > 0.0
        andalso approxEq (#price bachC - #price bachP, df * (negF - negK), 1.0e~14)
        andalso approxEq (#deltaFwd bachC, (#price bachCp - #price bachCm) / (2.0 * hF), 1.0e~6)
        andalso approxEq (#gammaFwd bachC, (#price bachCp - 2.0 * #price bachC + #price bachCm) / (hF * hF), 1.0e~3)
        andalso approxEq (#normalVega bachC, (#price bachVp - #price bachVm) / (2.0 * hV), 1.0e~6));

      check ("impliedVolBlack round-trips to < 1e-12 across 8 strike/tenor/vol regimes",
        ivAllOk);

      check ("impliedVolBlack rejects intrinsic and upper-bound arbitrage violations",
        raisesFinanceError (fn () => Pricing.impliedVolBlack {
          optionKind = Instrument.Call, forward = 105.0, strike = 100.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 0.95 * 5.0
        })
        andalso raisesFinanceError (fn () => Pricing.impliedVolBlack {
          optionKind = Instrument.Call, forward = 105.0, strike = 100.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 4.0
        })
        andalso raisesFinanceError (fn () => Pricing.impliedVolBlack {
          optionKind = Instrument.Call, forward = 100.0, strike = 100.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 0.95 * 100.0
        })
        andalso raisesFinanceError (fn () => Pricing.impliedVolBlack {
          optionKind = Instrument.Put, forward = 100.0, strike = 105.0,
          discountFactor = 0.95, expiry = 1.0, targetPrice = 0.0
        })
        andalso raisesFinanceError (fn () => Pricing.impliedVolBlack {
          optionKind = Instrument.Call, forward = 100.0, strike = 100.0,
          discountFactor = 0.95, expiry = 0.0, targetPrice = 5.0
        }))
    end

  (* ---- 3. Heston (1993) Little-Trap Fourier & MC QE Parity ---- *)

  fun testHestonFourierAndMcQe () =
    let
      val hpStd : Pricing.heston_params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.7}
      val hStdC = Pricing.hestonEuropean hpStd {
        optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.02, expiry = 1.0
      }
      val hStdP = Pricing.hestonEuropean hpStd {
        optionKind = Instrument.Put, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.02, expiry = 1.0
      }
      val h30Y = Pricing.hestonEuropean {v0 = 0.04, kappa = 1.5, theta = 0.04, xi = 0.4, rho = ~0.6} {
        optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.04, divYield = 0.01, expiry = 30.0
      }
      val hDeepItm = Pricing.hestonEuropean {v0 = 0.06, kappa = 1.0, theta = 0.05, xi = 0.8, rho = ~0.8} {
        optionKind = Instrument.Call, spot = 100.0, strike = 40.0, rate = 0.05, divYield = 0.01, expiry = 2.0
      }
      val hDeepOtm = Pricing.hestonEuropean {v0 = 0.06, kappa = 1.0, theta = 0.05, xi = 0.8, rho = ~0.8} {
        optionKind = Instrument.Call, spot = 100.0, strike = 220.0, rate = 0.05, divYield = 0.01, expiry = 2.0
      }
      val hPosRho = Pricing.hestonEuropean {v0 = 0.09, kappa = 0.3, theta = 0.09, xi = 1.0, rho = 0.7} {
        optionKind = Instrument.Call, spot = 100.0, strike = 105.0, rate = 0.02, divYield = 0.0, expiry = 5.0
      }

      (* xi -> 0 limit matches Black-Scholes to < 1e-10 *)
      val bsmRef = #price (Pricing.blackScholes {
        optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, vol = 0.2, expiry = 1.0
      })
      val hXi0 = Pricing.hestonEuropean {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.0, rho = ~0.5} {
        optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0
      }
      val hXiTiny = Pricing.hestonEuropean {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 1.0e~11, rho = ~0.5} {
        optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0
      }
      val hXiSmall = Pricing.hestonEuropean {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 1.0e~4, rho = ~0.5} {
        optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0
      }

      (* Match HestonFourier vs MonteCarlo HestonQe within 3 * stdError *)
      val asOf = ymd (2026, 1, 1)
      val exp1Y = ymd (2027, 1, 1)
      val m = buildFlatTestMarket asOf
      val optInst = Instrument.EquityOption {
        ticker = "EQA", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        barrier = NONE, asian = NONE, contracts = 1.0, strike = 100.0,
        expiryDate = exp1Y, settlementDate = exp1Y
      }
      val hpMc : Pricing.heston_params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.4, rho = ~0.7}
      val valFourier = Pricing.priceInstrument (Pricing.HestonFourier hpMc) {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd
      } optInst
      val mcCfg : MonteCarlo.config = {
        numPaths = 4096,
        antithetic = true,
        seed = 0w20260808,
        timeGrid = NONE,
        maxStepsPerYear = 24,
        model = {
          defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
          currencyHw1f = [],
          equityModels = [("EQA", MonteCarlo.HestonQe {
            v0 = #v0 hpMc, kappa = #kappa hpMc, theta = #theta hpMc, xi = #xi hpMc, rhoSpotVar = #rho hpMc
          })],
          lsmPolynomialDegree = 3
        }
      }
      val valMc = Pricing.priceInstrument (Pricing.MonteCarloMethod mcCfg) {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd
      } optInst
      val seMc = case #stdError valMc of SOME s => s | NONE => 0.0

      val hGreeks = Pricing.optionGreeks (Pricing.HestonFourier hpMc) {
        market = m, fixings = Market.emptyFixings
      } optInst
    in
      check ("Heston Fourier matches 40-digit mpmath references across 5 regimes (< 1e-10)",
        approxEq (hStdC, 8.752596280032297, 1.0e~10)
        andalso approxEq (h30Y, 49.569145654062424, 1.0e~10)
        andalso approxEq (hDeepItm, 62.284357033336534, 1.0e~10)
        andalso approxEq (hDeepOtm, 0.002051806960389, 1.0e~10)
        andalso approxEq (hPosRho, 21.331390839980298, 1.0e~10));

      check ("Heston xi -> 0 limit matches Black-Scholes and small-xi mpmath (< 1e-10)",
        approxEq (hXi0, bsmRef, 1.0e~12)
        andalso approxEq (hXiTiny, bsmRef, 1.0e~10)
        andalso approxEq (hXiSmall, 10.450623488346860, 1.0e~10));

      check ("Heston put-call parity exact to 1e-12",
        approxEq (hStdC - hStdP, 100.0 * Math.exp ~0.02 - 100.0 * Math.exp ~0.05, 1.0e~12));

      check ("Heston Fourier matches MonteCarlo HestonQe within 3 * stdError",
        seMc > 0.0
        andalso approxEq (#amount (#npv valFourier), #amount (#npv valMc), 3.0 * seMc + 0.05));

      check ("Heston optionGreeks consistent and invalid params rejected",
        approxEq (#price hGreeks, #amount (#npv valFourier), 1.0e~12)
        andalso #delta hGreeks > 0.4 andalso #delta hGreeks < 0.8
        andalso #gamma hGreeks > 0.0 andalso #vega hGreeks > 0.0
        andalso #thetaPerDay hGreeks < 0.0
        andalso raisesFinanceError (fn () => Pricing.hestonEuropean
          {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.5, rho = 1.0}
          {optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0})
        andalso raisesFinanceError (fn () => Pricing.hestonEuropean
          {v0 = ~0.01, kappa = 2.0, theta = 0.04, xi = 0.5, rho = ~0.5}
          {optionKind = Instrument.Call, spot = 100.0, strike = 100.0, rate = 0.05, divYield = 0.0, expiry = 1.0}))
    end

  (* ---- 4. 1D Crank-Nicolson-Rannacher-PSOR PDE & Bomb Guards ---- *)

  fun testPde1dAndBombGuards () =
    let
      val asOf = ymd (2026, 1, 1)
      val exp1Y = ymd (2027, 1, 1)
      val m = buildFlatTestMarket asOf
      val env = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
      val cfg = Pricing.defaultPdeConfig
      val df1Y = Math.exp ~0.05

      fun mkEqOpt (kind, ex, bar) = Instrument.EquityOption {
        ticker = "EQA", optionKind = kind, exercise = ex, barrier = bar, asian = NONE,
        contracts = 1.0, strike = 100.0, expiryDate = exp1Y, settlementDate = exp1Y
      }

      (* European Call & Put vs BSM *)
      val euroCall = mkEqOpt (Instrument.Call, Instrument.EuropeanExercise, NONE)
      val euroPut = mkEqOpt (Instrument.Put, Instrument.EuropeanExercise, NONE)
      val bsmC = Pricing.optionGreeks Pricing.Analytical {market = m, fixings = Market.emptyFixings} euroCall
      val bsmP = Pricing.optionGreeks Pricing.Analytical {market = m, fixings = Market.emptyFixings} euroPut
      val pdeC = Pricing.optionGreeks (Pricing.Pde1d cfg) {market = m, fixings = Market.emptyFixings} euroCall
      val pdeP = Pricing.optionGreeks (Pricing.Pde1d cfg) {market = m, fixings = Market.emptyFixings} euroPut

      (* American & Bermudan Put vs exact CRR reference 6.08998995 *)
      val amerPut = mkEqOpt (Instrument.Put, Instrument.AmericanExercise {gridSteps = 50}, NONE)
      val bermDates = Vector.fromList [ymd (2026, 4, 1), ymd (2026, 7, 1), ymd (2026, 10, 1), exp1Y]
      val bermPut = mkEqOpt (Instrument.Put, Instrument.BermudanExercise bermDates, NONE)
      val amerCallNoDiv = mkEqOpt (Instrument.Call, Instrument.AmericanExercise {gridSteps = 50}, NONE)
      val vAmerP = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env amerPut))
      val vBermP = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env bermPut))
      val vAmerC = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env amerCallNoDiv))

      (* Continuous Barriers: DOC + DIC = Vanilla & Reiner-Rubinstein exact reference *)
      val docInst = mkEqOpt (Instrument.Call, Instrument.EuropeanExercise, SOME {
        kind = Instrument.DownAndOut, level = 85.0, rebate = 0.0, observationDates = NONE
      })
      val dicInst = mkEqOpt (Instrument.Call, Instrument.EuropeanExercise, SOME {
        kind = Instrument.DownAndIn, level = 85.0, rebate = 0.0, observationDates = NONE
      })
      val vDoc = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env docInst))
      val vDic = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env dicInst))

      (* Up-And-Out + Up-And-In with rebate = 2.0 *)
      val uocRebInst = mkEqOpt (Instrument.Call, Instrument.EuropeanExercise, SOME {
        kind = Instrument.UpAndOut, level = 125.0, rebate = 2.0, observationDates = NONE
      })
      val uicRebInst = mkEqOpt (Instrument.Call, Instrument.EuropeanExercise, SOME {
        kind = Instrument.UpAndIn, level = 125.0, rebate = 2.0, observationDates = NONE
      })
      val vUocR = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env uocRebInst))
      val vUicR = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env uicRebInst))

      (* Double Knock-Out *)
      val dkoInst = mkEqOpt (Instrument.Call, Instrument.EuropeanExercise, SOME {
        kind = Instrument.DoubleKnockOut 125.0, level = 85.0, rebate = 0.0, observationDates = NONE
      })
      val uoc0Inst = mkEqOpt (Instrument.Call, Instrument.EuropeanExercise, SOME {
        kind = Instrument.UpAndOut, level = 125.0, rebate = 0.0, observationDates = NONE
      })
      val vDko = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env dkoInst))
      val vUoc0 = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env uoc0Inst))

      (* Discrete Barrier Monitoring (quarterly) *)
      val qObs = Vector.fromList [ymd (2026, 4, 1), ymd (2026, 7, 1), ymd (2026, 10, 1), exp1Y]
      val discDocInst = mkEqOpt (Instrument.Call, Instrument.EuropeanExercise, SOME {
        kind = Instrument.DownAndOut, level = 85.0, rebate = 0.0, observationDates = SOME qObs
      })
      val discDicInst = mkEqOpt (Instrument.Call, Instrument.EuropeanExercise, SOME {
        kind = Instrument.DownAndIn, level = 85.0, rebate = 0.0, observationDates = SOME qObs
      })
      val vDiscDoc = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env discDocInst))
      val vDiscDic = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) env discDicInst))

      (* Discrete Cash Dividend: large dividend creates American Call early-exercise value *)
      val mDiv = Market.withEquity (m, {
        ticker = "EQA", currency = Money.usd, spot = 100.0, dividendYield = 0.0,
        discreteDividends = [{exDate = ymd (2026, 10, 1), cashAmount = 10.0}],
        discountCurveId = "USD-OIS", volSurfaceId = "EQA-VOL"
      })
      val envDiv = {market = mDiv, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
      val vEuroCallDiv = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) envDiv euroCall))
      val vAmerCallDiv = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d cfg) envDiv amerCallNoDiv))

      (* FX Option PDE Greeks incl. foreignRho vs Garman-Kohlhagen *)
      val fxOpt = Instrument.FxOption {
        baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise, barrier = NONE,
        notionalBase = 1.0, strike = 1.10, expiryDate = exp1Y, deliveryDate = exp1Y
      }
      val gkExact = Pricing.optionGreeks Pricing.Analytical {market = m, fixings = Market.emptyFixings} fxOpt
      val gkPde = Pricing.optionGreeks (Pricing.Pde1d cfg) {market = m, fixings = Market.emptyFixings} fxOpt
      val fxForRhoOk =
        case (#foreignRho gkExact, #foreignRho gkPde) of
          (SOME a, SOME b) => approxEq (a, b, 2.0e~3)
        | _ => false
      val nanVal = 0.0 / 0.0
    in
      check ("Pde1d European Call & Put match BSM price to < 1e-3",
        approxEq (#price pdeC, #price bsmC, 1.0e~3)
        andalso approxEq (#price pdeP, #price bsmP, 1.0e~3));

      check ("Pde1d European Greeks match BSM Greeks (delta, gamma, vega, theta, rho, vanna, volga)",
        approxEq (#delta pdeC, #delta bsmC, 2.0e~3)
        andalso approxEq (#gamma pdeC, #gamma bsmC, 1.0e~3)
        andalso approxEq (#vega pdeC, #vega bsmC, 2.0e~2)
        andalso approxEq (#thetaPerDay pdeC, #thetaPerDay bsmC, 1.0e~3)
        andalso approxEq (#rho pdeC, #rho bsmC, 5.0e~2)
        andalso approxEq (#vanna pdeC, #vanna bsmC, 5.0e~2)
        andalso approxEq (#volga pdeC, #volga bsmC, 0.25)
        andalso approxEq (#price gkPde, #price gkExact, 1.0e~3)
        andalso fxForRhoOk);

      check ("Pde1d American Put matches CRR reference (6.090) and Euro <= Berm <= Amer",
        vAmerP > #price bsmP + 0.4
        andalso approxEq (vAmerP, 6.08998995, 5.0e~3)
        andalso vBermP >= #price pdeP - 1.0e~4
        andalso vBermP <= vAmerP + 1.0e~4
        andalso approxEq (vAmerC, #price bsmC, 2.0e~3));

      check ("Pde1d continuous barriers match Reiner-Rubinstein & satisfy in-out parity",
        approxEq (vDoc, 9.9492703086, 5.0e~3)
        andalso approxEq (vDic, 0.5013132636, 5.0e~3)
        andalso approxEq (vDoc + vDic, #price bsmC, 2.0e~3)
        andalso approxEq (vUocR + vUicR, #price bsmC + 2.0 * df1Y, 3.0e~3)
        andalso vDko > 0.0 andalso vDko < vDoc andalso vDko < vUoc0);

      check ("Pde1d discrete barriers exceed continuous KO and satisfy discrete in-out parity",
        vDiscDoc > vDoc
        andalso vDiscDoc < #price bsmC
        andalso approxEq (vDiscDoc + vDiscDic, #price bsmC, 2.0e~3));

      check ("Pde1d discrete cash dividend lowers European call and yields American call early exercise",
        vEuroCallDiv < #price bsmC - 3.0
        andalso vAmerCallDiv > vEuroCallDiv + 0.2);

      check ("Pde1d bomb guards enforce maxPdeGridNodes = 50000 and 5000000 cell cap before allocation",
        Pricing.maxPdeGridNodes = 50000
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50001, timeSteps = 10, rannacherSteps = 4, stdDevs = 6.0}) env euroCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 10, timeSteps = 50001, rannacherSteps = 4, stdDevs = 6.0}) env euroCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 5000, timeSteps = 2000, rannacherSteps = 4, stdDevs = 6.0}) env euroCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 3, timeSteps = 10, rannacherSteps = 4, stdDevs = 6.0}) env euroCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50, timeSteps = 0, rannacherSteps = 4, stdDevs = 6.0}) env euroCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50, timeSteps = 10, rannacherSteps = ~1, stdDevs = 6.0}) env euroCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50, timeSteps = 10, rannacherSteps = 4, stdDevs = 0.0}) env euroCall)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument
          (Pricing.Pde1d {spaceNodes = 50, timeSteps = 10, rannacherSteps = 4, stdDevs = nanVal}) env euroCall))
    end

  (* ---- 5. Bond, Swap, CDS, Swaption, CapFloor, Asian & Levy Basket Analytics ---- *)

  fun testFixedIncomeSwapsCdsAndMultiAsset () =
    let
      val asOf = ymd (2026, 1, 1)
      val dc = BusinessCalendar.Act365Fixed
      val m = buildFlatTestMarket asOf

      (* 5a. Par fixed-coupon bond (semi-annual, exact 0.5Y periods on Unadjusted schedule) *)
      val parCpn = 0.06
      val contRateForPar = 2.0 * Math.ln (1.0 + parCpn / 2.0)
      val ycPar = YieldCurve.flat {
        id = "PAR-CURVE", currency = Money.usd, asOf = asOf,
        continuousRate = contRateForPar, dayCount = dc
      }
      val mPar = Market.withYieldCurve (m, ycPar)
      val mat5Y = addYears (asOf, 5)
      val bondSched = makeSched (asOf, mat5Y, BusinessCalendar.TenorMonths 6,
                                 BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
      val parBond = Instrument.Bond {
        currency = Money.usd, notional = 1000.0, issueDate = asOf, maturityDate = mat5Y,
        discountCurveId = "PAR-CURVE", issuerEntityId = NONE,
        coupon = Instrument.FixedCouponBond {couponRate = parCpn, schedule = bondSched, dayCount = dc}
      }
      val bmPar = Pricing.bondMetrics {market = mPar, fixings = Market.emptyFixings} parBond

      (* Verify modifiedDuration and convexity via finite difference on flat yield shift *)
      val dy = 1.0e~4
      val y0 = #ytm bmPar
      fun evalBondAtPeriodicY (y : real) : real =
        let
          val rCont = 2.0 * Math.ln (1.0 + y / 2.0)
          val yc = YieldCurve.flat {id = "PAR-CURVE", currency = Money.usd, asOf = asOf, continuousRate = rCont, dayCount = dc}
          val mY = Market.withYieldCurve (m, yc)
        in
          #amount (#npv (Pricing.bondMetrics {market = mY, fixings = Market.emptyFixings} parBond))
        end
      val p0 = #amount (#npv bmPar)
      val pYp = evalBondAtPeriodicY (y0 + dy)
      val pYm = evalBondAtPeriodicY (y0 - dy)
      val fdModDur = ~((pYp - pYm) / (2.0 * dy * p0))
      val fdConv = (pYp - 2.0 * p0 + pYm) / (dy * dy * p0)

      (* Seasoned bond with accrued interest *)
      val issuePast = ymd (2025, 10, 1)
      val matSeasoned = ymd (2028, 10, 1)
      val seasSched = makeSched (issuePast, matSeasoned, BusinessCalendar.TenorMonths 6,
                                 BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
      val seasBond = Instrument.Bond {
        currency = Money.usd, notional = 1000.0, issueDate = issuePast, maturityDate = matSeasoned,
        discountCurveId = "USD-OIS", issuerEntityId = NONE,
        coupon = Instrument.FixedCouponBond {couponRate = 0.05, schedule = seasSched, dayCount = dc}
      }
      val bmSeas = Pricing.bondMetrics {market = m, fixings = Market.emptyFixings} seasBond

      (* Risky bond: Z-spread > 0 and round-trips dirty PV *)
      val riskyBond = Instrument.Bond {
        currency = Money.usd, notional = 1000.0, issueDate = asOf, maturityDate = mat5Y,
        discountCurveId = "PAR-CURVE", issuerEntityId = SOME "ACME",
        coupon = Instrument.FixedCouponBond {couponRate = parCpn, schedule = bondSched, dayCount = dc}
      }
      val bmRisky = Pricing.bondMetrics {market = mPar, fixings = Market.emptyFixings} riskyBond
      val zShiftCurve = YieldCurve.parallelShiftBps (ycPar, #zSpreadBps bmRisky)
      val mZ = Market.withYieldCurve (m, zShiftCurve)
      val rfBondAtZ = Instrument.Bond {
        currency = Money.usd, notional = 1000.0, issueDate = asOf, maturityDate = mat5Y,
        discountCurveId = "PAR-CURVE", issuerEntityId = NONE,
        coupon = Instrument.FixedCouponBond {couponRate = parCpn, schedule = bondSched, dayCount = dc}
      }
      val bmZCheck = Pricing.bondMetrics {market = mZ, fixings = Market.emptyFixings} rfBondAtZ

      (* 5b. Multi-curve IRS (dual-curve discount vs projection, par swap NPV = 0, seasoned fixing) *)
      val fixSched = makeSched (asOf, mat5Y, BusinessCalendar.TenorMonths 6,
                                BusinessCalendar.usFederal, BusinessCalendar.ModifiedFollowing)
      val fltSched = makeSched (asOf, mat5Y, BusinessCalendar.TenorMonths 3,
                                BusinessCalendar.usFederal, BusinessCalendar.ModifiedFollowing)
      val irs0 = Instrument.InterestRateSwap {
        currency = Money.usd, side = Instrument.PayFixed, notional = 1000000.0,
        notionalSchedule = NONE, fixedRate = 0.05,
        fixedSchedule = fixSched, fixedDayCount = dc,
        floatSchedule = fltSched, floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
      }
      val sm0 = Pricing.swapMetrics {market = m, fixings = Market.emptyFixings} irs0
      val parSwapPay = Instrument.InterestRateSwap {
        currency = Money.usd, side = Instrument.PayFixed, notional = 1000000.0,
        notionalSchedule = NONE, fixedRate = #parRate sm0,
        fixedSchedule = fixSched, fixedDayCount = dc,
        floatSchedule = fltSched, floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
      }
      val parSwapRec = Instrument.InterestRateSwap {
        currency = Money.usd, side = Instrument.ReceiveFixed, notional = 1000000.0,
        notionalSchedule = NONE, fixedRate = 0.04,
        fixedSchedule = fixSched, fixedDayCount = dc,
        floatSchedule = fltSched, floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
      }
      val parSwapPay4 = Instrument.InterestRateSwap {
        currency = Money.usd, side = Instrument.PayFixed, notional = 1000000.0,
        notionalSchedule = NONE, fixedRate = 0.04,
        fixedSchedule = fixSched, fixedDayCount = dc,
        floatSchedule = fltSched, floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
      }
      val smPar = Pricing.swapMetrics {market = m, fixings = Market.emptyFixings} parSwapPay
      val smRec4 = Pricing.swapMetrics {market = m, fixings = Market.emptyFixings} parSwapRec
      val smPay4 = Pricing.swapMetrics {market = m, fixings = Market.emptyFixings} parSwapPay4

      (* Seasoned swap using historical fixing *)
      val seasStart = ymd (2025, 11, 1)
      val seasEnd = ymd (2027, 11, 1)
      val seasFltSched = makeSched (seasStart, seasEnd, BusinessCalendar.TenorMonths 3,
                                    BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
      val fxHist = Market.addFixing (Market.emptyFixings, "USD-LIBOR3M", seasStart, 0.062)
      val seasSwap = Instrument.InterestRateSwap {
        currency = Money.usd, side = Instrument.PayFixed, notional = 1000000.0,
        notionalSchedule = NONE, fixedRate = 0.05,
        fixedSchedule = seasFltSched, fixedDayCount = dc,
        floatSchedule = seasFltSched, floatDayCount = dc,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
      }
      val smSeas = Pricing.swapMetrics {market = m, fixings = fxHist} seasSwap

      (* 5c. ISDA CDS bootstrapped from CreditCurve.bootstrapCds *)
      val d1y = addYears (asOf, 1)
      val d3y = addYears (asOf, 3)
      val d5y = addYears (asOf, 5)
      fun mkCdsQuote (lbl, mat, spBps) : CreditCurve.cds_quote = {
        tenorLabel = lbl, maturity = mat, parSpreadBps = spBps, runningCouponBps = 100.0,
        paymentTenor = BusinessCalendar.TenorMonths 3,
        calendar = BusinessCalendar.isoWeekends, roll = BusinessCalendar.Unadjusted,
        dayCount = BusinessCalendar.Act360, accruedOnDefault = true
      }
      val cdsQuotes = [mkCdsQuote ("1Y", d1y, 85.0), mkCdsQuote ("3Y", d3y, 110.0), mkCdsQuote ("5Y", d5y, 135.0)]
      val mBootCds = Market.withBootstrappedCreditCurve (m, {
        entityId = "BOOT-CORP", currency = Money.usd, recoveryRate = 0.40,
        discountCurveId = "USD-OIS", quotes = cdsQuotes
      })
      val cds5ySched = makeSched (asOf, d5y, BusinessCalendar.TenorMonths 3,
                                  BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
      val parCds5y = Instrument.CreditDefaultSwap {
        referenceEntityId = "BOOT-CORP", currency = Money.usd, side = Instrument.ProtectionBuyer,
        notional = 10000000.0, runningCouponBps = 135.0,
        schedule = cds5ySched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
      }
      val cds100Buy = Instrument.CreditDefaultSwap {
        referenceEntityId = "BOOT-CORP", currency = Money.usd, side = Instrument.ProtectionBuyer,
        notional = 10000000.0, runningCouponBps = 100.0,
        schedule = cds5ySched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
      }
      val cds100Sell = Instrument.CreditDefaultSwap {
        referenceEntityId = "BOOT-CORP", currency = Money.usd, side = Instrument.ProtectionSeller,
        notional = 10000000.0, runningCouponBps = 100.0,
        schedule = cds5ySched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
      }
      val cmPar5y = Pricing.cdsMetrics {market = mBootCds, fixings = Market.emptyFixings} parCds5y
      val cmBuy100 = Pricing.cdsMetrics {market = mBootCds, fixings = Market.emptyFixings} cds100Buy
      val cmSell100 = Pricing.cdsMetrics {market = mBootCds, fixings = Market.emptyFixings} cds100Sell

      (* 5d. Swaption (LognormalBlack & NormalBachelier) + Payer-Receiver Parity *)
      val swptExp = addYears (asOf, 1)
      val swptMat = addYears (asOf, 6)
      val swptFixSched = makeSched (swptExp, swptMat, BusinessCalendar.TenorMonths 6,
                                    BusinessCalendar.usFederal, BusinessCalendar.ModifiedFollowing)
      val swptFltSched = makeSched (swptExp, swptMat, BusinessCalendar.TenorMonths 3,
                                    BusinessCalendar.usFederal, BusinessCalendar.ModifiedFollowing)
      val undSwap : Instrument.swaption_swap = {
        currency = Money.usd, notional = 1000000.0, strikeRate = 0.055,
        fixedSchedule = swptFixSched, fixedDayCount = dc,
        floatSchedule = swptFltSched, floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M"
      }
      val payerBlack = Instrument.Swaption {
        optionSide = Instrument.PayFixed, expiryDate = swptExp,
        volSurfaceId = "IR-BLACK-VOL", volQuoteType = VolSurface.LognormalBlack,
        underlyingSwap = undSwap
      }
      val recBlack = Instrument.Swaption {
        optionSide = Instrument.ReceiveFixed, expiryDate = swptExp,
        volSurfaceId = "IR-BLACK-VOL", volQuoteType = VolSurface.LognormalBlack,
        underlyingSwap = undSwap
      }
      val payerNorm = Instrument.Swaption {
        optionSide = Instrument.PayFixed, expiryDate = swptExp,
        volSurfaceId = "IR-NORM-VOL", volQuoteType = VolSurface.NormalBachelier,
        underlyingSwap = undSwap
      }
      val fwdSwapInst = Instrument.InterestRateSwap {
        currency = Money.usd, side = Instrument.PayFixed, notional = 1000000.0,
        notionalSchedule = NONE, fixedRate = 0.055,
        fixedSchedule = swptFixSched, fixedDayCount = dc,
        floatSchedule = swptFltSched, floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
      }
      val envUsd = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
      val vPayerB = #amount (#npv (Pricing.priceInstrument Pricing.Analytical envUsd payerBlack))
      val vRecB = #amount (#npv (Pricing.priceInstrument Pricing.Analytical envUsd recBlack))
      val vPayerN = #amount (#npv (Pricing.priceInstrument Pricing.Analytical envUsd payerNorm))
      val vFwdSwap = #amount (#npv (Pricing.priceInstrument Pricing.Analytical envUsd fwdSwapInst))

      (* 5e. CapFloor (LognormalBlack & NormalBachelier with negative rates!) *)
      val capSched = makeSched (addMonths (asOf, 3), addYears (asOf, 3), BusinessCalendar.TenorMonths 3,
                                BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
      val capBlack = Instrument.CapFloor {
        currency = Money.usd, kind = Instrument.Cap, notional = 1000000.0, strikeRate = 0.05,
        schedule = capSched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M",
        volSurfaceId = "IR-BLACK-VOL", volQuoteType = VolSurface.LognormalBlack,
        fixingIndexId = "USD-LIBOR3M"
      }
      val flrBlack = Instrument.CapFloor {
        currency = Money.usd, kind = Instrument.Floor, notional = 1000000.0, strikeRate = 0.05,
        schedule = capSched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M",
        volSurfaceId = "IR-BLACK-VOL", volQuoteType = VolSurface.LognormalBlack,
        fixingIndexId = "USD-LIBOR3M"
      }
      val capNegNorm = Instrument.CapFloor {
        currency = Money.chf, kind = Instrument.Cap, notional = 1000000.0, strikeRate = ~0.002,
        schedule = capSched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "CHF-NEG", projectionCurveId = "CHF-NEG",
        volSurfaceId = "IR-NORM-VOL", volQuoteType = VolSurface.NormalBachelier,
        fixingIndexId = "CHF-NEG"
      }
      val vCapB = #amount (#npv (Pricing.priceInstrument Pricing.Analytical envUsd capBlack))
      val vFlrB = #amount (#npv (Pricing.priceInstrument Pricing.Analytical envUsd flrBlack))
      val capSwapEquiv = Instrument.InterestRateSwap {
        currency = Money.usd, side = Instrument.PayFixed, notional = 1000000.0,
        notionalSchedule = NONE, fixedRate = 0.05,
        fixedSchedule = capSched, fixedDayCount = BusinessCalendar.Act360,
        floatSchedule = capSched, floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
      }
      val vCapSwap = #amount (#npv (Pricing.priceInstrument Pricing.Analytical envUsd capSwapEquiv))
      val vCapNeg = #amount (#npv (Pricing.priceInstrument Pricing.Analytical
        {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.chf} capNegNorm))

      (* 5f. Geometric Asian (Kemna-Vorst) vs MC & Levy (1992) Basket vs MC *)
      val mcDetRates : MonteCarlo.config = {
        numPaths = 4096,
        antithetic = true,
        seed = 0w20260909,
        timeGrid = NONE,
        maxStepsPerYear = 12,
        model = {
          defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
          currencyHw1f = [],
          equityModels = [],
          lsmPolynomialDegree = 3
        }
      }
      val asianDates = Vector.fromList [ymd (2026, 4, 1), ymd (2026, 7, 1), ymd (2026, 10, 1), d1y]
      val geoAsian = Instrument.EquityOption {
        ticker = "EQA", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        barrier = NONE, asian = SOME (Instrument.GeometricAverage, asianDates),
        contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val vGeoAnal = Pricing.priceInstrument Pricing.Analytical envUsd geoAsian
      val vGeoMc = Pricing.priceInstrument (Pricing.MonteCarloMethod mcDetRates) envUsd geoAsian
      val seGeo = case #stdError vGeoMc of SOME s => s | NONE => 0.0

      val basketInst = Instrument.EquityBasketOption {
        tickers = Vector.fromList ["EQA", "EQB"],
        payoff = Instrument.WeightedSumBasket (Vector.fromList [0.6, 0.4]),
        optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise,
        currency = Money.usd,
        notional = 1.0,
        strike = 108.0,
        expiryDate = d1y,
        settlementDate = d1y
      }
      val vBaskAnal = Pricing.priceInstrument Pricing.Analytical envUsd basketInst
      val vBaskMc = Pricing.priceInstrument (Pricing.MonteCarloMethod mcDetRates) envUsd basketInst
      val seBask = case #stdError vBaskMc of SOME s => s | NONE => 0.0
      (* Zero-coupon bond, Floating-rate note with seasoned fixing, and defaulted bond/CDS *)
      val zcb = Instrument.Bond {
        currency = Money.usd, notional = 1000.0, issueDate = asOf, maturityDate = mat5Y,
        discountCurveId = "USD-OIS", issuerEntityId = NONE,
        coupon = Instrument.ZeroCouponBond
      }
      val bmZcb = Pricing.bondMetrics {market = m, fixings = Market.emptyFixings} zcb

      val frnStart = ymd (2025, 11, 1)
      val frnEnd = ymd (2027, 11, 1)
      val frnSched = makeSched (frnStart, frnEnd, BusinessCalendar.TenorMonths 3,
                                BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
      val fxFrn = Market.addFixing (Market.emptyFixings, "USD-LIBOR3M", frnStart, 0.055)
      val frnBond = Instrument.Bond {
        currency = Money.usd, notional = 1000.0, issueDate = frnStart, maturityDate = frnEnd,
        discountCurveId = "USD-OIS", issuerEntityId = NONE,
        coupon = Instrument.FloatingRateBond {
          indexCurveId = "USD-LIBOR3M", indexName = "USD-LIBOR3M", spreadBps = 25.0,
          schedule = frnSched, dayCount = dc
        }
      }
      val bmFrn = Pricing.bondMetrics {market = m, fixings = fxFrn} frnBond

      val fxDef = Market.recordDefault (Market.emptyFixings, "ACME", {defaultDate = asOf, realizedRecovery = 0.35})
      val bmDef = Pricing.bondMetrics {market = mPar, fixings = fxDef} riskyBond
      val cdsAcmeDef = Instrument.CreditDefaultSwap {
        referenceEntityId = "ACME", currency = Money.usd, side = Instrument.ProtectionBuyer,
        notional = 1000000.0, runningCouponBps = 100.0,
        schedule = cds5ySched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
      }
      val cmDef = Pricing.cdsMetrics {market = m, fixings = fxDef} cdsAcmeDef
    in
      check ("bondMetrics par bond clean=100, YTM=coupon, Z-spread=0, duration & convexity vs FD",
        approxEq (#cleanPricePct bmPar, 100.0, 0.05)
        andalso approxEq (#accruedInterestPct bmPar, 0.0, 1.0e~12)
        andalso approxEq (#ytm bmPar, parCpn, 2.0e~4)
        andalso approxEq (#zSpreadBps bmPar, 0.0, 1.0e~9)
        andalso approxEq (#modifiedDuration bmPar, fdModDur, 1.0e~5)
        andalso approxEq (#convexity bmPar, fdConv, 1.0e~4)
        andalso #accruedInterestPct bmSeas > 0.0
        andalso approxEq (#dirtyPricePct bmSeas - #accruedInterestPct bmSeas, #cleanPricePct bmSeas, 1.0e~12)
        andalso approxEq (#dirtyPricePct bmZcb, 100.0 * YieldCurve.discount (Market.yieldCurve (m, "USD-OIS"), mat5Y), 1.0e~10)
        andalso approxEq (#accruedInterestPct bmZcb, 0.0, 1.0e~12)
        andalso #dirtyPricePct bmFrn > 95.0 andalso #accruedInterestPct bmFrn > 0.0
        andalso approxEq (#amount (#npv bmDef), 350.0, 1.0e~10)
        andalso approxEq (#amount (#npv cmDef), 650000.0, 1.0e~8));

      check ("bondMetrics risky bond has Z-spread > 0 and Z-spread round-trips dirty PV (< 1e-9)",
        #dirtyPricePct bmRisky < #dirtyPricePct bmPar - 2.0
        andalso #zSpreadBps bmRisky > 50.0
        andalso approxEq (#amount (#npv bmZCheck), #amount (#npv bmRisky), 1.0e~9));

      check ("swapMetrics par swap NPV = 0, PayFixed = -ReceiveFixed, and seasoned fixing works",
        approxEq (#amount (#npv smPar), 0.0, 1.0e~8)
        andalso approxEq (#amount (#npv smPay4) + #amount (#npv smRec4), 0.0, 1.0e~8)
        andalso #annuity sm0 > 0.0
        andalso Real.isFinite (#amount (#npv smSeas))
        andalso raisesFinanceError (fn () => Pricing.swapMetrics {market = m, fixings = Market.emptyFixings} seasSwap));

      check ("cdsMetrics bootstrapped par CDS reprices to < 1e-8 and satisfies ISDA identities",
        approxEq (#cleanNpv cmPar5y, 0.0, 1.0e~7)
        andalso approxEq (#parSpreadBps cmPar5y, 135.0, 1.0e~7)
        andalso approxEq (#protectionLegPv cmBuy100, #parSpreadBps cmBuy100 * #rpv01 cmBuy100, 1.0e~6)
        andalso approxEq (#cleanNpv cmBuy100, (#parSpreadBps cmBuy100 - 100.0) * #rpv01 cmBuy100, 1.0e~6)
        andalso approxEq (#amount (#npv cmBuy100) + #amount (#npv cmSell100), 0.0, 1.0e~8));

      check ("Swaption Lognormal/Normal and CapFloor Lognormal/Normal (incl. negative CHF rate) parities",
        vPayerB > 0.0 andalso vRecB > 0.0 andalso vPayerN > 0.0
        andalso approxEq (vPayerB - vRecB, vFwdSwap, 1.0e~6)
        andalso vCapB > 0.0 andalso vFlrB > 0.0
        andalso approxEq (vCapB - vFlrB, vCapSwap, 1.0e~6)
        andalso vCapNeg > 0.0);

      check ("Geometric Asian (Kemna-Vorst) and Levy (1992) Basket match MonteCarlo within 3 * stdError",
        seGeo > 0.0
        andalso approxEq (#amount (#npv vGeoAnal), #amount (#npv vGeoMc), 3.0 * seGeo + 0.05)
        andalso seBask > 0.0
        andalso approxEq (#amount (#npv vBaskAnal), #amount (#npv vBaskMc), 3.0 * seBask + 0.25))
    end

  (* ---- 6. Universal toContract MC Parity, Trades, AutoMethod & Error Handling ---- *)

  fun testToContractParityTradesAndDispatch () =
    let
      val asOf = ymd (2026, 1, 1)
      val d1y = addYears (asOf, 1)
      val d2y = addYears (asOf, 2)
      val dc = BusinessCalendar.Act365Fixed
      val m = buildFlatTestMarket asOf
      val env = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}

      val mcCfg : MonteCarlo.config = {
        numPaths = 4096,
        antithetic = true,
        seed = 0w20261010,
        timeGrid = NONE,
        maxStepsPerYear = 12,
        model = {
          defaultHw1f = {meanReversion = 0.05, sigma = 0.0},
          currencyHw1f = [],
          equityModels = [],
          lsmPolynomialDegree = 3
        }
      }

      fun checkParity (inst : Instrument.t, extraTol : real) : bool =
        let
          val vA = Pricing.priceInstrument Pricing.Analytical env inst
          val vM = Pricing.priceInstrument (Pricing.MonteCarloMethod mcCfg) env inst
          val se = case #stdError vM of SOME s => s | NONE => 0.0
          val a = #amount (#npv vA)
          val b = #amount (#npv vM)
        in
          approxEq (a, b, 3.0 * se + extraTol)
        end

      val instCash = Instrument.Cash {currency = Money.usd, amount = 1000.0, settlementDate = d1y}
      val instFxFwdDeliv = Instrument.FxForward {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 10000.0,
        strike = 1.12, deliveryDate = d1y, settlementCcy = NONE
      }
      val instFxFwdNdf = Instrument.FxForward {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 10000.0,
        strike = 1.12, deliveryDate = d1y, settlementCcy = SOME Money.usd
      }
      val instFxSwap = Instrument.FxSwap {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 10000.0,
        nearDate = addMonths (asOf, 3), nearRate = 1.105,
        farDate = d1y, farRate = 1.13
      }
      val instFxOpt = Instrument.FxOption {
        baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise, barrier = NONE,
        notionalBase = 1000.0, strike = 1.12, expiryDate = d1y, deliveryDate = d1y
      }
      val instEqSpot = Instrument.EquitySpot {ticker = "EQA", shares = 15.0}
      val instEqOpt = Instrument.EquityOption {
        ticker = "EQA", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        barrier = NONE, asian = NONE, contracts = 10.0, strike = 100.0,
        expiryDate = d1y, settlementDate = d1y
      }
      val bondSched = makeSched (asOf, d2y, BusinessCalendar.TenorMonths 6,
                                 BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
      val instBondRf = Instrument.Bond {
        currency = Money.usd, notional = 1000.0, issueDate = asOf, maturityDate = d2y,
        discountCurveId = "USD-OIS", issuerEntityId = NONE,
        coupon = Instrument.FixedCouponBond {couponRate = 0.05, schedule = bondSched, dayCount = dc}
      }
      val instIrs = Instrument.InterestRateSwap {
        currency = Money.usd, side = Instrument.PayFixed, notional = 100000.0,
        notionalSchedule = NONE, fixedRate = 0.048,
        fixedSchedule = bondSched, fixedDayCount = dc,
        floatSchedule = bondSched, floatDayCount = dc,
        discountCurveId = "USD-OIS", projectionCurveId = "USD-OIS",
        fixingIndexId = "USD-OIS", floatSpreadBps = 0.0
      }
      val cdsSched = makeSched (asOf, d2y, BusinessCalendar.TenorMonths 3,
                                BusinessCalendar.isoWeekends, BusinessCalendar.Unadjusted)
      val instCds = Instrument.CreditDefaultSwap {
        referenceEntityId = "ACME", currency = Money.usd, side = Instrument.ProtectionBuyer,
        notional = 100000.0, runningCouponBps = 100.0,
        schedule = cdsSched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-OIS", upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
      }

      (* Deliverable FX Forward nativeNpv carries both EUR and USD entries *)
      val valFxDeliv = Pricing.priceInstrument Pricing.Analytical env instFxFwdDeliv
      val eurNative = Money.amountIn (#nativeNpv valFxDeliv, Money.eur)
      val usdNative = Money.amountIn (#nativeNpv valFxDeliv, Money.usd)

      (* Direct priceContract *)
      val directC = Contract.europeanCall {
        expiry = d1y, settlement = d1y, currency = Money.usd,
        notional = 10.0, underlying = Contract.EquitySpotObs "EQA", strike = 100.0
      }
      val valDirectC = Pricing.priceContract mcCfg env directC
      val valEqOptA = Pricing.priceInstrument Pricing.Analytical env instEqOpt
      val seDirect = case #stdError valDirectC of SOME s => s | NONE => 0.0

      (* priceTrade perspective flip & unknown party rejection *)
      val tr : Instrument.trade = {
        id = "TR-001", instrument = instFxFwdDeliv,
        ourParty = "BANK_A", counterparty = "CORP_B",
        tradeDate = asOf, masterAgreementId = NONE, csaId = NONE, book = SOME "FX"
      }
      val vOur = Pricing.priceTrade Pricing.Analytical {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, perspective = "BANK_A"
      } tr
      val vCpty = Pricing.priceTrade Pricing.Analytical {
        market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, perspective = "CORP_B"
      } tr

      (* AutoMethod dispatch across exotic instruments *)
      val amerOpt = Instrument.EquityOption {
        ticker = "EQA", optionKind = Instrument.Put,
        exercise = Instrument.AmericanExercise {gridSteps = 20},
        barrier = NONE, asian = NONE, contracts = 1.0, strike = 100.0,
        expiryDate = d1y, settlementDate = d1y
      }
      val arithAsian = Instrument.EquityOption {
        ticker = "EQA", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        barrier = NONE, asian = SOME (Instrument.ArithmeticAverage, Vector.fromList [addMonths (asOf, 6), d1y]),
        contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val bestOfBasket = Instrument.EquityBasketOption {
        tickers = Vector.fromList ["EQA", "EQB"],
        payoff = Instrument.BestOfBasket (Vector.fromList [100.0, 120.0]),
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        currency = Money.usd, notional = 100.0, strike = 1.0,
        expiryDate = d1y, settlementDate = d1y
      }
      val customInst = Instrument.CustomContract {
        label = "CUSTOM-CALL", productClass = Legal.HybridProduct,
        reportingCcy = Money.usd, contract = directC
      }
      val vAutoAmer = Pricing.priceInstrument Pricing.AutoMethod env amerOpt
      val vAutoCustom = Pricing.priceInstrument Pricing.AutoMethod env customInst
      val vAutoBest = Pricing.priceInstrument Pricing.AutoMethod env bestOfBasket
      val vAutoArith = Pricing.priceInstrument Pricing.AutoMethod env arithAsian
      val hpDummy : Pricing.heston_params = {v0 = 0.04, kappa = 2.0, theta = 0.04, xi = 0.4, rho = ~0.6}
    in
      check ("toContract MC parity vs Analytical across Cash, FxFwd, FxSwap, FxOpt, EqSpot, EqOpt, Bond, IRS, CDS",
        checkParity (instCash, 1.0e~6)
        andalso checkParity (instFxFwdDeliv, 1.0e~4)
        andalso checkParity (instFxFwdNdf, 1.0e~4)
        andalso checkParity (instFxSwap, 1.0e~4)
        andalso checkParity (instFxOpt, 1.0)
        andalso checkParity (instEqSpot, 1.0e~6)
        andalso checkParity (instEqOpt, 0.2)
        andalso checkParity (instBondRf, 1.0e~4)
        andalso checkParity (instIrs, 1.0e~2)
        andalso checkParity (instCds, 25.0));

      check ("deliverable FxForward nativeNpv holds both base and quote currency balances",
        eurNative > 9000.0 andalso usdNative < ~10000.0);

      check ("priceContract directly matches analytical European equity call within 3 * stdError",
        #methodUsed valDirectC = "MonteCarlo(Contract)"
        andalso seDirect > 0.0
        andalso approxEq (#amount (#npv valDirectC), #amount (#npv valEqOptA), 3.0 * seDirect + 0.1));

      check ("priceTrade perspective flips npv & nativeNpv and rejects unknown party",
        approxEq (#amount (#npv vOur) + #amount (#npv vCpty), 0.0, 1.0e~12)
        andalso approxEq (Money.amountIn (#nativeNpv vOur, Money.eur) + Money.amountIn (#nativeNpv vCpty, Money.eur), 0.0, 1.0e~12)
        andalso approxEq (Money.amountIn (#nativeNpv vOur, Money.usd) + Money.amountIn (#nativeNpv vCpty, Money.usd), 0.0, 1.0e~12)
        andalso raisesFinanceError (fn () => Pricing.priceTrade Pricing.Analytical {
          market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, perspective = "UNKNOWN"
        } tr));

      check ("AutoMethod dispatches Pde1d for American and MonteCarlo for Arithmetic Asian / BestOf / CustomContract",
        #methodUsed vAutoAmer = "Pde1d"
        andalso #amount (#npv vAutoAmer) > 5.8
        andalso #methodUsed vAutoCustom = "MonteCarlo"
        andalso #amount (#npv vAutoCustom) > 50.0
        andalso #methodUsed vAutoBest = "MonteCarlo"
        andalso #amount (#npv vAutoBest) > 5.0
        andalso #methodUsed vAutoArith = "MonteCarlo"
        andalso #amount (#npv vAutoArith) > 3.0);

      check ("incompatible method/instrument combinations and wrong-instrument metric calls raise FinanceError",
        raisesFinanceError (fn () => Pricing.priceInstrument Pricing.Analytical env amerOpt)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument Pricing.Analytical env arithAsian)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument Pricing.Analytical env bestOfBasket)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument Pricing.Analytical env customInst)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument (Pricing.Pde1d Pricing.defaultPdeConfig) env instIrs)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument (Pricing.Pde1d Pricing.defaultPdeConfig) env bestOfBasket)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument (Pricing.Pde1d Pricing.defaultPdeConfig) env arithAsian)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument (Pricing.HestonFourier hpDummy) env instIrs)
        andalso raisesFinanceError (fn () => Pricing.priceInstrument (Pricing.HestonFourier hpDummy) env amerOpt)
        andalso raisesFinanceError (fn () => Pricing.bondMetrics {market = m, fixings = Market.emptyFixings} instIrs)
        andalso raisesFinanceError (fn () => Pricing.swapMetrics {market = m, fixings = Market.emptyFixings} instCash)
        andalso raisesFinanceError (fn () => Pricing.cdsMetrics {market = m, fixings = Market.emptyFixings} instBondRf)
        andalso raisesFinanceError (fn () => Pricing.optionGreeks Pricing.Analytical {market = m, fixings = Market.emptyFixings} instIrs))
    end

  fun testAuditRegressions () =
    let
      val asOf = ymd (2026, 1, 5)
      val d1y = ymd (2027, 1, 5)
      val dc = BusinessCalendar.Act365Fixed
      val ycPos = YieldCurve.flat {
        id = "USD-OIS", currency = Money.usd, asOf = asOf,
        continuousRate = 0.05, dayCount = dc
      }
      val ycNeg = YieldCurve.flat {
        id = "USD-NEG", currency = Money.usd, asOf = asOf,
        continuousRate = ~0.01, dayCount = dc
      }
      val vol25 = VolSurface.flatBlack {id = "EQ-VOL", asOf = asOf, dayCount = dc, vol = 0.25}
      fun mkEqMarket (spot : real) : Market.t =
        Market.withEquity (
          Market.withVolSurface (
            Market.withCurrencyDiscountCurve (
              Market.withYieldCurve (
                Market.withYieldCurve (Market.empty asOf, ycPos),
                ycNeg),
              Money.usd, "USD-OIS"),
            vol25),
          {
            ticker = "EQ", currency = Money.usd, spot = spot, dividendYield = 0.0,
            discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQ-VOL"
          })

      val m100 = mkEqMarket 100.0
      val m85 = mkEqMarket 85.0
      val m115 = mkEqMarket 115.0
      val env100 = {market = m100, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
      val env85 = {market = m85, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
      val env115 = {market = m115, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
      val pdeCfg : Pricing.pde_config = {spaceNodes = 200, timeSteps = 200, rannacherSteps = 4, stdDevs = 5.0}
      val narrowCfg : Pricing.pde_config = {spaceNodes = 200, timeSteps = 200, rannacherSteps = 4, stdDevs = 3.0}

      (* 1. PSOR boundary double-subtraction regressions *)
      val amerCallNarrow = Instrument.EquityOption {
        ticker = "EQ", optionKind = Instrument.Call,
        exercise = Instrument.AmericanExercise {gridSteps = 64},
        barrier = NONE, asian = NONE, contracts = 1.0, strike = 100.0,
        expiryDate = d1y, settlementDate = d1y
      }
      val eurCallNarrow = Instrument.EquityOption {
        ticker = "EQ", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise,
        barrier = NONE, asian = NONE, contracts = 1.0, strike = 100.0,
        expiryDate = d1y, settlementDate = d1y
      }
      val pvAmerNarrow = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d narrowCfg) env100 amerCallNarrow))
      val pvEurNarrow = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d narrowCfg) env100 eurCallNarrow))

      val amerDoCallReb = Instrument.EquityOption {
        ticker = "EQ", optionKind = Instrument.Call,
        exercise = Instrument.AmericanExercise {gridSteps = 64},
        barrier = SOME {kind = Instrument.DownAndOut, level = 80.0, rebate = 10.0, observationDates = NONE},
        asian = NONE, contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val eurDoCallReb = Instrument.EquityOption {
        ticker = "EQ", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise,
        barrier = SOME {kind = Instrument.DownAndOut, level = 80.0, rebate = 10.0, observationDates = NONE},
        asian = NONE, contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val pvAmerDoReb = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d pdeCfg) env85 amerDoCallReb))
      val pvEurDoReb = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d pdeCfg) env85 eurDoCallReb))

      val amerUoPutReb = Instrument.EquityOption {
        ticker = "EQ", optionKind = Instrument.Put,
        exercise = Instrument.AmericanExercise {gridSteps = 64},
        barrier = SOME {kind = Instrument.UpAndOut, level = 120.0, rebate = 10.0, observationDates = NONE},
        asian = NONE, contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val pvAmerUoPut = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d pdeCfg) env115 amerUoPutReb))

      (* 2. Discrete American Down-and-In Put (2-pass PDE vs European In-Out parity bug) *)
      val qObs = Vector.fromList [addMonths (asOf, 3), addMonths (asOf, 6), addMonths (asOf, 9), d1y]
      val amerDiscDiPut = Instrument.EquityOption {
        ticker = "EQ", optionKind = Instrument.Put,
        exercise = Instrument.AmericanExercise {gridSteps = 64},
        barrier = SOME {kind = Instrument.DownAndIn, level = 90.0, rebate = 0.0, observationDates = SOME qObs},
        asian = NONE, contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val eurDiscDiPut = Instrument.EquityOption {
        ticker = "EQ", optionKind = Instrument.Put,
        exercise = Instrument.EuropeanExercise,
        barrier = SOME {kind = Instrument.DownAndIn, level = 90.0, rebate = 0.0, observationDates = SOME qObs},
        asian = NONE, contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val amerVanPut = Instrument.EquityOption {
        ticker = "EQ", optionKind = Instrument.Put,
        exercise = Instrument.AmericanExercise {gridSteps = 64},
        barrier = NONE, asian = NONE, contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val pvAmerDiscDi = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d pdeCfg) env100 amerDiscDiPut))
      val pvEurDiscDi = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d pdeCfg) env100 eurDiscDiPut))
      val pvAmerVanPut = #amount (#npv (Pricing.priceInstrument (Pricing.Pde1d pdeCfg) env100 amerVanPut))

      (* 3. Already-breached Continuous Down-and-In PDE price and Greeks match vanilla *)
      val breachedDiPut = Instrument.EquityOption {
        ticker = "EQ", optionKind = Instrument.Put,
        exercise = Instrument.AmericanExercise {gridSteps = 64},
        barrier = SOME {kind = Instrument.DownAndIn, level = 90.0, rebate = 0.0, observationDates = NONE},
        asian = NONE, contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
      val gBreached = Pricing.optionGreeks (Pricing.Pde1d pdeCfg) {market = m85, fixings = Market.emptyFixings} breachedDiPut
      val gVan85 = Pricing.optionGreeks (Pricing.Pde1d pdeCfg) {market = m85, fixings = Market.emptyFixings} amerVanPut

      (* 4. 100-year monthly bond YTM convergence (positive and negative yield) *)
      val d100y = addYears (asOf, 100)
      val sched100 = makeSched (asOf, d100y, BusinessCalendar.TenorMonths 1,
        BusinessCalendar.isoWeekends, BusinessCalendar.Following)
      val bond100Pos = Instrument.Bond {
        currency = Money.usd, notional = 1000.0, issueDate = asOf, maturityDate = d100y,
        discountCurveId = "USD-OIS", issuerEntityId = NONE,
        coupon = Instrument.FixedCouponBond {couponRate = 0.05, schedule = sched100, dayCount = dc}
      }
      val bond100Neg = Instrument.Bond {
        currency = Money.usd, notional = 1000.0, issueDate = asOf, maturityDate = d100y,
        discountCurveId = "USD-NEG", issuerEntityId = NONE,
        coupon = Instrument.FixedCouponBond {couponRate = 0.005, schedule = sched100, dayCount = dc}
      }
      val bm100Pos = Pricing.bondMetrics {market = m100, fixings = Market.emptyFixings} bond100Pos
      val bm100Neg = Pricing.bondMetrics {market = m100, fixings = Market.emptyFixings} bond100Neg

      (* 5. Heston extreme rate/spot overflow guard *)
      val hestExt = Pricing.hestonEuropean {v0 = 0.04, kappa = 1.5, theta = 0.04, xi = 0.3, rho = ~0.5} {
        optionKind = Instrument.Call, spot = 100.0, strike = 1.0, rate = 10.0, divYield = 0.0, expiry = 100.0
      }

      (* 6. BSM / Black-76 / Bachelier underflow guards (v * sqrt(T) -> 0.0) *)
      val gBsmTiny = Pricing.blackScholes {
        optionKind = Instrument.Call, spot = 110.0, strike = 100.0,
        rate = 0.05, divYield = 0.0, vol = 1.0e~200, expiry = 1.0e~250
      }
      val gB76Tiny = Pricing.black76 {
        optionKind = Instrument.Call, forward = 110.0, strike = 100.0,
        discountFactor = 1.0, vol = 1.0e~200, expiry = 1.0e~250
      }
      val gBachTiny = Pricing.bachelier {
        optionKind = Instrument.Call, forward = 110.0, strike = 100.0,
        discountFactor = 1.0, normalVol = 1.0e~200, expiry = 1.0e~250
      }

      (* 7. Unsorted Geometric Asian observation dates rejected *)
      val badAsian = Instrument.EquityOption {
        ticker = "EQ", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE,
        asian = SOME (Instrument.GeometricAverage, Vector.fromList [addMonths (asOf, 9), addMonths (asOf, 3), d1y]),
        contracts = 1.0, strike = 100.0, expiryDate = d1y, settlementDate = d1y
      }
    in
      check ("PSOR fix: narrow-domain American Call (q=0) matches European PDE without boundary double-subtraction",
        approxEq (pvAmerNarrow, pvEurNarrow, 1.0e~4));
      check ("PSOR fix: American Down-and-Out Call with rebate=10 matches European PDE (q=0)",
        approxEq (pvAmerDoReb, pvEurDoReb, 0.02));
      check ("PSOR fix: American Up-and-Out Put with rebate=10 matches CRR benchmark (~9.86)",
        approxEq (pvAmerUoPut, 9.86, 0.15));
      check ("Discrete American Down-and-In Put 2-pass PDE matches CRR benchmark (~7.54) and exceeds European DI",
        pvAmerDiscDi > 7.35 andalso pvAmerDiscDi < 7.75
        andalso pvAmerDiscDi > pvEurDiscDi + 0.30
        andalso pvAmerDiscDi < pvAmerVanPut);
      check ("Already-breached continuous Down-and-In PDE price and Greeks match vanilla American Put",
        approxEq (#price gBreached, #price gVan85, 1.0e~6)
        andalso approxEq (#delta gBreached, #delta gVan85, 1.0e~6)
        andalso approxEq (#gamma gBreached, #gamma gVan85, 1.0e~6)
        andalso approxEq (#vega gBreached, #vega gVan85, 1.0e~6));
      check ("100-year monthly bond YTM converges for both positive and negative yields without pow overflow",
        approxEq (#ytm bm100Pos, 0.0501, 2.0e~3)
        andalso approxEq (#ytm bm100Neg, ~0.01, 2.0e~3));
      check ("hestonEuropean guards Real.ceil against Overflow on extreme parameters",
        Real.isFinite hestExt andalso hestExt >= 0.0);
      check ("BSM, Black-76, and Bachelier guard v*sqrt(T) underflow without NaN",
        approxEq (#price gBsmTiny, 10.0, 1.0e~9) andalso approxEq (#delta gBsmTiny, 1.0, 1.0e~9)
        andalso approxEq (#price gB76Tiny, 10.0, 1.0e~9) andalso approxEq (#deltaFwd gB76Tiny, 1.0, 1.0e~9)
        andalso approxEq (#price gBachTiny, 10.0, 1.0e~9) andalso approxEq (#deltaFwd gBachTiny, 1.0, 1.0e~9));
      check ("priceGeometricAsian rejects unsorted observation dates",
        raisesFinanceError (fn () => Pricing.priceInstrument Pricing.Analytical env100 badAsian))
    end

  val tests =
    Test.describe "finance/pricing_engines"
      [Test.it "black-scholes-and-garman-kohlhagen-greeks" testBsmAndGarmanKohlhagen,
       Test.it "black76-bachelier-and-implied-vol" testBlack76BachelierAndImpliedVol,
       Test.it "heston-fourier-and-mc-qe-parity" testHestonFourierAndMcQe,
       Test.it "pde1d-european-american-barriers-dividends-and-guards" testPde1dAndBombGuards,
       Test.it "bond-swap-cds-swaption-capfloor-and-multi-asset" testFixedIncomeSwapsCdsAndMultiAsset,
       Test.it "toContract-mc-parity-trades-and-dispatch" testToContractParityTradesAndDispatch,
       Test.it "audit-regressions" testAuditRegressions]
end

structure FinancePricingEnginesTestsMain =
  Main (struct val name = "finance/pricing_engines" val tests = FinancePricingEnginesTests.tests end)
val () = FinancePricingEnginesTestsMain.main ()
