(* libraries: test/unit random calendar math/float stats/core finance *)
(* Unit tests for Instrument (M7) of lib/finance (docs/plans/lib/finance.md). *)
structure FinanceInstrumentsTests =
struct
  val check = Expect.that

  fun raisesFinanceError f =
    (ignore (f ()); false) handle FinanceError.Error _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun approx (a : real, b : real, tol : real) =
    Real.abs (a - b) <= tol

  fun isSubsetIds (sub : Money.market_id_set, sup : Money.market_id_set) : bool =
    List.all (fn id => Money.idMember (sup, id)) (Money.idsToList sub)

  fun mkSchedule {eff, term, tenor, cal} : BusinessCalendar.schedule_spec = {
    effective = eff,
    termination = term,
    tenor = tenor,
    calendar = cal,
    roll = BusinessCalendar.ModifiedFollowing,
    stub = BusinessCalendar.ShortFront,
    endOfMonth = false,
    maxPeriods = 200
  }

  (* Deterministic evaluation helper over Contract.advance across an entire horizon. *)
  fun evalContractAll {
      fromDate : CivilDate.t,
      toDate : CivilDate.t,
      evalObsAt : CivilDate.t * Contract.obs -> real,
      evalCondAt : CivilDate.t * Contract.cond -> bool,
      chooseOr : CivilDate.t * Contract.t * Contract.t -> bool
    } (c : Contract.t) : Money.bag * Contract.t =
    Contract.advance {
      fromDate = fromDate,
      toDate = toDate,
      evalObsAt = evalObsAt,
      evalCondAt = evalCondAt,
      chooseOr = chooseOr
    } c

  (* Recursive observable evaluator for testing lowered Contract.t payloads. *)
  fun makeObsEvaluator {
      eqSpot : CivilDate.t * string -> real,
      fxSpot : CivilDate.t * Money.currency * Money.currency -> real,
      fwdRate : CivilDate.t * string * CivilDate.t * CivilDate.t -> real,
      defaultDateOf : string -> CivilDate.t option
    } : (CivilDate.t * Contract.obs -> real) * (CivilDate.t * Contract.cond -> bool) =
    let
      fun evalObs (d : CivilDate.t, ob : Contract.obs) : real =
        case ob of
          Contract.Const x => x
        | Contract.DaysSince anchor => Real.fromInt (CivilDate.diffDays (anchor, d))
        | Contract.EquitySpotObs tkr => eqSpot (d, tkr)
        | Contract.FxRateObs (b, q) => if b = q then 1.0 else fxSpot (d, b, q)
        | Contract.DiscountFactorObs _ => 1.0
        | Contract.ForwardRateObs {curveId, startDate, endDate, ...} =>
            fwdRate (d, curveId, startDate, endDate)
        | Contract.FixingObs _ => 0.0
        | Contract.SurvivalObs eid =>
            (case defaultDateOf eid of
               NONE => 1.0
             | SOME dd => if CivilDate.compare (dd, d) = GREATER then 1.0 else 0.0)
        | Contract.RunningMaxObs {underlying, dates} =>
            let
              val len = Vector.length dates
              fun go (i, best, hasAny) =
                if i >= len then
                  if hasAny then best else evalObs (d, underlying)
                else
                  let
                    val dt = Vector.sub (dates, i)
                  in
                    if CivilDate.compare (dt, d) = GREATER then
                      go (i + 1, best, hasAny)
                    else
                      let val v = evalObs (dt, underlying)
                      in go (i + 1, if hasAny then Real.max (best, v) else v, true) end
                  end
            in
              go (0, 0.0, false)
            end
        | Contract.RunningMinObs {underlying, dates} =>
            let
              val len = Vector.length dates
              fun go (i, best, hasAny) =
                if i >= len then
                  if hasAny then best else evalObs (d, underlying)
                else
                  let
                    val dt = Vector.sub (dates, i)
                  in
                    if CivilDate.compare (dt, d) = GREATER then
                      go (i + 1, best, hasAny)
                    else
                      let val v = evalObs (dt, underlying)
                      in go (i + 1, if hasAny then Real.min (best, v) else v, true) end
                  end
            in
              go (0, 0.0, false)
            end
        | Contract.RunningAvgObs {underlying, dates} =>
            let
              val len = Vector.length dates
              fun go (i, acc, cnt) =
                if i >= len then
                  if cnt > 0 then acc / Real.fromInt cnt else evalObs (d, underlying)
                else
                  let
                    val dt = Vector.sub (dates, i)
                  in
                    if CivilDate.compare (dt, d) = GREATER then
                      go (i + 1, acc, cnt)
                    else
                      go (i + 1, acc + evalObs (dt, underlying), cnt + 1)
                  end
            in
              go (0, 0.0, 0)
            end
        | Contract.NegObs a => ~(evalObs (d, a))
        | Contract.AbsObs a => Real.abs (evalObs (d, a))
        | Contract.ExpObs a => Math.exp (evalObs (d, a))
        | Contract.LogObs a => Math.ln (evalObs (d, a))
        | Contract.SqrtObs a => Math.sqrt (evalObs (d, a))
        | Contract.AddObs (a, b) => evalObs (d, a) + evalObs (d, b)
        | Contract.SubObs (a, b) => evalObs (d, a) - evalObs (d, b)
        | Contract.MulObs (a, b) => evalObs (d, a) * evalObs (d, b)
        | Contract.DivObs (a, b) => evalObs (d, a) / evalObs (d, b)
        | Contract.MaxObs (a, b) => Real.max (evalObs (d, a), evalObs (d, b))
        | Contract.MinObs (a, b) => Real.min (evalObs (d, a), evalObs (d, b))
        | Contract.CondObs (p, a, b) => if evalCond (d, p) then evalObs (d, a) else evalObs (d, b)

      and evalCond (d : CivilDate.t, p : Contract.cond) : bool =
        case p of
          Contract.TrueCond => true
        | Contract.FalseCond => false
        | Contract.NotCond q => not (evalCond (d, q))
        | Contract.AndCond (a, b) => evalCond (d, a) andalso evalCond (d, b)
        | Contract.OrCond (a, b) => evalCond (d, a) orelse evalCond (d, b)
        | Contract.DefaultedBy {entityId, byDate} =>
            (case defaultDateOf entityId of
               NONE => false
             | SOME dd => CivilDate.compare (dd, byDate) <> GREATER)
        | Contract.LtObs (a, b) => evalObs (d, a) < evalObs (d, b)
        | Contract.LeObs (a, b) => evalObs (d, a) <= evalObs (d, b)
        | Contract.GtObs (a, b) => evalObs (d, a) > evalObs (d, b)
        | Contract.GeObs (a, b) => evalObs (d, a) >= evalObs (d, b)
    in
      (evalObs, evalCond)
    end

  (* Shared realistic multi-currency fixture from SyntheticMarket. *)
  val asOf0 = ymd (2026, 6, 15)
  val stdFixture = SyntheticMarket.standardMultiCurrency asOf0 (Random.fromSeed 0w20261208)
  val mkt0 = #market stdFixture
  val fix0 = #fixings stdFixture

  fun allThirteenInstruments () : (string * Instrument.t) list =
    let
      val dNear = ymd (2026, 9, 15)
      val d1Y = ymd (2027, 6, 15)
      val d1YSettle = ymd (2027, 6, 17)
      val d2Y = ymd (2028, 6, 15)
      val d3Y = ymd (2029, 6, 15)
      val bondSched = mkSchedule {
        eff = ymd (2026, 6, 15), term = d2Y,
        tenor = BusinessCalendar.TenorMonths 6, cal = BusinessCalendar.usFederal
      }
      val irsFixSched = mkSchedule {
        eff = ymd (2026, 6, 15), term = d2Y,
        tenor = BusinessCalendar.TenorMonths 6, cal = BusinessCalendar.usFederal
      }
      val irsFltSched = mkSchedule {
        eff = ymd (2026, 6, 15), term = d2Y,
        tenor = BusinessCalendar.TenorMonths 3, cal = BusinessCalendar.usFederal
      }
      val swptFixSched = mkSchedule {
        eff = d1Y, term = d3Y,
        tenor = BusinessCalendar.TenorMonths 6, cal = BusinessCalendar.usFederal
      }
      val swptFltSched = mkSchedule {
        eff = d1Y, term = d3Y,
        tenor = BusinessCalendar.TenorMonths 3, cal = BusinessCalendar.usFederal
      }
      val cdsSched = mkSchedule {
        eff = ymd (2026, 6, 20), term = ymd (2028, 6, 20),
        tenor = BusinessCalendar.TenorMonths 3, cal = BusinessCalendar.usFederal
      }
    in
      [
        ("cash", Instrument.Cash {
          currency = Money.usd, amount = 250000.0, settlementDate = dNear
        }),
        ("fx-fwd", Instrument.FxForward {
          baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 1000000.0,
          strike = 1.09, deliveryDate = d1Y, settlementCcy = NONE
        }),
        ("fx-swap", Instrument.FxSwap {
          baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 1000000.0,
          nearDate = dNear, nearRate = 1.082, farDate = d1Y, farRate = 1.095
        }),
        ("fx-opt", Instrument.FxOption {
          baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
          optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
          barrier = NONE, notionalBase = 1000000.0, strike = 1.10,
          expiryDate = d1Y, deliveryDate = d1YSettle
        }),
        ("eq-spot", Instrument.EquitySpot {
          ticker = "SPX", shares = 100.0
        }),
        ("eq-opt", Instrument.EquityOption {
          ticker = "AAPL", optionKind = Instrument.Put,
          exercise = Instrument.AmericanExercise {gridSteps = 20},
          barrier = NONE, asian = NONE, contracts = 500.0, strike = 205.0,
          expiryDate = d1Y, settlementDate = d1YSettle
        }),
        ("eq-basket", Instrument.EquityBasketOption {
          tickers = Vector.fromList ["SPX", "SX5E"],
          payoff = Instrument.BestOfBasket (Vector.fromList [5400.0, 5000.0]),
          optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
          currency = Money.usd, notional = 100000.0, strike = 1.05,
          expiryDate = d1Y, settlementDate = d1YSettle
        }),
        ("bond-risky", Instrument.Bond {
          currency = Money.usd, notional = 1000000.0,
          issueDate = asOf0, maturityDate = d2Y,
          discountCurveId = "USD-SOFR", issuerEntityId = SOME "ACME-CORP",
          coupon = Instrument.FixedCouponBond {
            couponRate = 0.055, schedule = bondSched, dayCount = BusinessCalendar.Act365Fixed
          }
        }),
        ("irs", Instrument.InterestRateSwap {
          currency = Money.usd, side = Instrument.PayFixed,
          notional = 5000000.0, notionalSchedule = NONE,
          fixedRate = 0.04, fixedSchedule = irsFixSched,
          fixedDayCount = BusinessCalendar.Thirty360Us,
          floatSchedule = irsFltSched, floatDayCount = BusinessCalendar.Act360,
          discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
          fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 10.0
        }),
        ("swaption", Instrument.Swaption {
          optionSide = Instrument.PayFixed, expiryDate = d1Y,
          volSurfaceId = "USD-SWPT-VOL", volQuoteType = VolSurface.NormalBachelier,
          underlyingSwap = {
            currency = Money.usd, notional = 5000000.0, strikeRate = 0.042,
            fixedSchedule = swptFixSched, fixedDayCount = BusinessCalendar.Thirty360Us,
            floatSchedule = swptFltSched, floatDayCount = BusinessCalendar.Act360,
            discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M"
          }
        }),
        ("capfloor", Instrument.CapFloor {
          currency = Money.usd, kind = Instrument.Cap,
          notional = 2000000.0, strikeRate = 0.045,
          schedule = irsFltSched, dayCount = BusinessCalendar.Act360,
          discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
          volSurfaceId = "USD-SWPT-VOL", volQuoteType = VolSurface.NormalBachelier,
          fixingIndexId = "USD-LIBOR3M"
        }),
        ("cds", Instrument.CreditDefaultSwap {
          referenceEntityId = "ACME-CORP", currency = Money.usd,
          side = Instrument.ProtectionBuyer, notional = 10000000.0,
          runningCouponBps = 100.0, schedule = cdsSched,
          dayCount = BusinessCalendar.Act360, discountCurveId = "USD-SOFR",
          upfrontAmount = 25000.0, upfrontDate = SOME asOf0,
          accruedOnDefault = true
        }),
        ("custom", Instrument.CustomContract {
          label = "Hybrid FX-Eq Digital",
          productClass = Legal.HybridProduct,
          reportingCcy = Money.usd,
          contract = Contract.When (
            Contract.AtDate d1Y,
            Contract.Cond (
              Contract.AndCond (
                Contract.GeObs (Contract.EquitySpotObs "SPX", Contract.Const 5500.0),
                Contract.GeObs (Contract.FxRateObs (Money.eur, Money.usd), Contract.Const 1.10)
              ),
              Contract.Scale (Contract.Const 50000.0, Contract.One Money.usd),
              Contract.Zero
            )
          )
        })
      ]
    end

  (* ---- Test 1: productClass, maturity, currencies, dependencies & superset invariant ---- *)

  fun metadataAndDependencies () =
    let
      val all13 = allThirteenInstruments ()
      val env = {asOf = asOf0, market = mkt0, fixings = fix0}
      val d1Y = ymd (2027, 6, 15)
      val d1YSettle = ymd (2027, 6, 17)
      val d2Y = ymd (2028, 6, 15)
      val d3Y = ymd (2029, 6, 15)

      fun findInst name =
        case List.find (fn (nm, _) => nm = name) all13 of
          SOME (_, i) => i
        | NONE => FinanceError.fail (FinanceError.MissingMarketData, "missing fixture: " ^ name)

      val cashI = findInst "cash"
      val fxFwdI = findInst "fx-fwd"
      val fxSwapI = findInst "fx-swap"
      val fxOptI = findInst "fx-opt"
      val eqSpotI = findInst "eq-spot"
      val eqOptI = findInst "eq-opt"
      val basketI = findInst "eq-basket"
      val bondI = findInst "bond-risky"
      val irsI = findInst "irs"
      val swptI = findInst "swaption"
      val capI = findInst "capfloor"
      val cdsI = findInst "cds"
      val custI = findInst "custom"

      val ndfThirdCcy = Instrument.FxForward {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 500000.0,
        strike = 1.09, deliveryDate = d1Y, settlementCcy = SOME Money.gbp
      }
      val undatedCustom = Instrument.CustomContract {
        label = "Zero Custom", productClass = Legal.HybridProduct,
        reportingCcy = Money.usd, contract = Contract.Zero
      }
      val satSched = mkSchedule {
        eff = ymd (2026, 6, 15), term = ymd (2027, 6, 19), (* Saturday -> adjusts *)
        tenor = BusinessCalendar.TenorMonths 6, cal = BusinessCalendar.usFederal
      }
      val satCap = Instrument.CapFloor {
        currency = Money.usd, kind = Instrument.Cap,
        notional = 1000000.0, strikeRate = 0.04,
        schedule = satSched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
        volSurfaceId = "USD-SWPT-VOL", volQuoteType = VolSurface.NormalBachelier,
        fixingIndexId = "USD-LIBOR3M"
      }
      val expectedSatMat = List.last (BusinessCalendar.generateSchedule satSched)

      val basketDeps = Instrument.dependencies (mkt0, basketI)
      val eqSpotDeps = Instrument.dependencies (mkt0, eqSpotI)
      val eqOptDeps = Instrument.dependencies (mkt0, eqOptI)
      val bondDeps = Instrument.dependencies (mkt0, bondI)
      val irsDeps = Instrument.dependencies (mkt0, irsI)
      val cdsDeps = Instrument.dependencies (mkt0, cdsI)
      val custDeps = Instrument.dependencies (mkt0, custI)
      val ndf3Deps = Instrument.dependencies (mkt0, ndfThirdCcy)

      (* Market.applyBump integration *)
      val (_, dirtyDivSpx) = Market.applyBump (mkt0, (Money.DividendFactor {ticker = "SPX"}, Market.ShiftAbsolute 0.001))
      val (_, dirtyEurRate) = Market.applyBump (mkt0, (Money.RatePillar {curveId = "EUR-ESTR", tenor = "ALL"}, Market.ShiftAbsolute 0.0001))

      val supersetOk =
        List.all (fn (_, inst) =>
          let
            val c = Instrument.toContract env inst
            val () = Contract.validate c
            val cDeps = Contract.dependencies c
            val iDeps = Instrument.dependencies (mkt0, inst)
          in
            isSubsetIds (cDeps, iDeps)
          end)
          (("ndf-3ccy", ndfThirdCcy) :: all13)
    in
      check ("productClass maps all 13 instrument constructors accurately",
        Instrument.productClass cashI = Legal.CashProduct
        andalso Instrument.productClass fxFwdI = Legal.FxProduct
        andalso Instrument.productClass fxSwapI = Legal.FxProduct
        andalso Instrument.productClass fxOptI = Legal.FxProduct
        andalso Instrument.productClass eqSpotI = Legal.EquityProduct
        andalso Instrument.productClass eqOptI = Legal.EquityProduct
        andalso Instrument.productClass basketI = Legal.EquityProduct
        andalso Instrument.productClass bondI = Legal.RatesProduct
        andalso Instrument.productClass irsI = Legal.RatesProduct
        andalso Instrument.productClass swptI = Legal.RatesProduct
        andalso Instrument.productClass capI = Legal.RatesProduct
        andalso Instrument.productClass cdsI = Legal.CreditProduct
        andalso Instrument.productClass custI = Legal.HybridProduct);
      check ("maturity handles all 13 constructors including spot epoch and adjusted schedules",
        Instrument.maturity cashI = ymd (2026, 9, 15)
        andalso Instrument.maturity fxFwdI = d1Y
        andalso Instrument.maturity fxSwapI = d1Y
        andalso Instrument.maturity fxOptI = d1YSettle
        andalso Instrument.maturity eqSpotI = CivilDate.unixEpoch
        andalso Instrument.maturity eqOptI = d1YSettle
        andalso Instrument.maturity basketI = d1YSettle
        andalso Instrument.maturity bondI = d2Y
        andalso Instrument.maturity irsI = d2Y
        andalso Instrument.maturity swptI = d3Y
        andalso Instrument.maturity capI = d2Y
        andalso Instrument.maturity cdsI = ymd (2028, 6, 20)
        andalso Instrument.maturity custI = d1Y
        andalso Instrument.maturity undatedCustom = CivilDate.unixEpoch
        andalso Instrument.maturity satCap = expectedSatMat);
      check ("currencies returns canonically sorted deduplicated ISO currencies",
        Instrument.currencies (mkt0, cashI) = [Money.usd]
        andalso Instrument.currencies (mkt0, fxFwdI) = [Money.eur, Money.usd]
        andalso Instrument.currencies (mkt0, ndfThirdCcy) = [Money.eur, Money.gbp, Money.usd]
        andalso Instrument.currencies (mkt0, eqSpotI) = [Money.usd]
        andalso Instrument.currencies (mkt0, basketI) = [Money.eur, Money.usd]
        andalso Instrument.currencies (mkt0, custI) = [Money.eur, Money.usd]);
      check ("dependencies tracks equity, dividend, vol, curves, credit, FX, and correlation matrix",
        Money.idMember (eqSpotDeps, Money.EquitySpotId "SPX")
        andalso Money.idMember (eqSpotDeps, Money.DividendCurveId "SPX")
        andalso Money.idMember (eqSpotDeps, Money.YieldCurveId "USD-SOFR")
        andalso not (Money.idMember (eqSpotDeps, Money.CorrelationMatrixId))
        andalso Money.idMember (eqOptDeps, Money.VolSurfaceId "AAPL-VOL")
        andalso Money.idMember (eqOptDeps, Money.DividendCurveId "AAPL")
        andalso Money.idMember (basketDeps, Money.EquitySpotId "SPX")
        andalso Money.idMember (basketDeps, Money.EquitySpotId "SX5E")
        andalso Money.idMember (basketDeps, Money.DividendCurveId "SX5E")
        andalso Money.idMember (basketDeps, Money.FxSpotId (Money.eur, Money.usd))
        andalso Money.idMember (basketDeps, Money.CorrelationMatrixId)
        andalso Money.idMember (bondDeps, Money.CreditCurveId "ACME-CORP")
        andalso Money.idMember (bondDeps, Money.CorrelationMatrixId)
        andalso Money.idMember (irsDeps, Money.YieldCurveId "USD-SOFR")
        andalso Money.idMember (irsDeps, Money.YieldCurveId "USD-LIBOR3M")
        andalso Money.idMember (cdsDeps, Money.CreditCurveId "ACME-CORP")
        andalso Money.idMember (custDeps, Money.CorrelationMatrixId)
        andalso Money.idMember (custDeps, Money.YieldCurveId "USD-SOFR")
        andalso Money.idMember (custDeps, Money.YieldCurveId "EUR-ESTR")
        andalso Money.idMember (ndf3Deps, Money.FxSpotId (Money.usd, Money.gbp))
        andalso Money.idMember (ndf3Deps, Money.CorrelationMatrixId));
      check ("applyBump dirty IDs intersect dependent equity trades and remain disjoint from unaffected USD IRS",
        not (Money.disjointIds (eqSpotDeps, dirtyDivSpx))
        andalso not (Money.disjointIds (basketDeps, dirtyDivSpx))
        andalso Money.disjointIds (irsDeps, dirtyEurRate)
        andalso not (Money.disjointIds (basketDeps, dirtyEurRate)));
      check ("Contract.dependencies (toContract inst) is a subset of Instrument.dependencies across all 13 variants",
        supersetOk)
    end

  (* ---- Test 2: Cash & FX Lowering Semantics (Deliverable, NDF, FX Swap, FX Option) ---- *)

  fun cashAndFxLowering () =
    let
      val env = {asOf = asOf0, market = mkt0, fixings = fix0}
      val dBefore = ymd (2026, 6, 1)
      val dNear = ymd (2026, 9, 15)
      val dFar = ymd (2027, 6, 15)
      val dSettle = ymd (2027, 6, 17)
      val prevDay = CivilDate.addDays (asOf0, ~1)

      val (evalObs, evalCond) = makeObsEvaluator {
        eqSpot = fn _ => 100.0,
        fxSpot = fn (_, b, q) =>
          if b = Money.eur andalso q = Money.usd then 1.15
          else if b = Money.usd andalso q = Money.gbp then 0.80
          else 1.0,
        fwdRate = fn _ => 0.04,
        defaultDateOf = fn _ => NONE
      }
      fun runTo (endD, c) =
        evalContractAll {
          fromDate = prevDay, toDate = endD,
          evalObsAt = evalObs, evalCondAt = evalCond, chooseOr = fn _ => true
        } c

      (* Cash: past settles to Zero, future settles exact amount *)
      val cashPast = Instrument.toContract env (Instrument.Cash {
        currency = Money.usd, amount = 500.0, settlementDate = dBefore
      })
      val cashFut = Instrument.toContract env (Instrument.Cash {
        currency = Money.usd, amount = ~1250.5, settlementDate = dNear
      })
      val (cashBag, cashRem) = runTo (dNear, cashFut)

      (* Deliverable FX Forward: +1M EUR, -1.09M USD *)
      val fwdDeliv = Instrument.toContract env (Instrument.FxForward {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 1000000.0,
        strike = 1.09, deliveryDate = dFar, settlementCcy = NONE
      })
      val (delivBag, _) = runTo (dFar, fwdDeliv)

      (* NDF in quoteCcy: 1M * (1.15 - 1.09) = 60,000 USD *)
      val ndfQuote = Instrument.toContract env (Instrument.FxForward {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 1000000.0,
        strike = 1.09, deliveryDate = dFar, settlementCcy = SOME Money.usd
      })
      val (ndfQBag, _) = runTo (dFar, ndfQuote)

      (* NDF in baseCcy: 1M * (1 - 1.09 / 1.15) EUR *)
      val ndfBase = Instrument.toContract env (Instrument.FxForward {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 1000000.0,
        strike = 1.09, deliveryDate = dFar, settlementCcy = SOME Money.eur
      })
      val (ndfBBag, _) = runTo (dFar, ndfBase)

      (* NDF in third currency GBP: 60,000 USD * 0.80 = 48,000 GBP *)
      val ndfGbp = Instrument.toContract env (Instrument.FxForward {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 1000000.0,
        strike = 1.09, deliveryDate = dFar, settlementCcy = SOME Money.gbp
      })
      val (ndfGBag, _) = runTo (dFar, ndfGbp)

      (* FX Swap: near (+1M EUR, -1.08M USD) + far (-1M EUR, +1.10M USD) => net 0 EUR, +20,000 USD *)
      val fxSwap = Instrument.toContract env (Instrument.FxSwap {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 1000000.0,
        nearDate = dNear, nearRate = 1.08, farDate = dFar, farRate = 1.10
      })
      val (swapNearBag, swapMid) = runTo (dNear, fxSwap)
      val (swapFarBag, swapRem) =
        evalContractAll {
          fromDate = dNear, toDate = dFar,
          evalObsAt = evalObs, evalCondAt = evalCond, chooseOr = fn _ => true
        } swapMid

      (* Seasoned FX Swap with nearDate < asOf *)
      val fxSwapSeasoned = Instrument.toContract env (Instrument.FxSwap {
        baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 1000000.0,
        nearDate = dBefore, nearRate = 1.08, farDate = dFar, farRate = 1.10
      })
      val (seasBag, _) = runTo (dFar, fxSwapSeasoned)

      (* FX Options: European Call delayed settle, Barrier UpAndOut (breached -> rebate), Barrier DownAndIn *)
      val fxOptEur = Instrument.toContract env (Instrument.FxOption {
        baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        barrier = NONE, notionalBase = 1000000.0, strike = 1.10,
        expiryDate = dFar, deliveryDate = dSettle
      })
      val (fxOptPreBag, fxOptMid) = runTo (dFar, fxOptEur)
      val (fxOptSetBag, _) =
        evalContractAll {
          fromDate = dFar, toDate = dSettle,
          evalObsAt = evalObs, evalCondAt = evalCond, chooseOr = fn _ => true
        } fxOptMid

      val obsDates = Vector.fromList [dNear, dFar]
      val fxOptKoBreached = Instrument.toContract env (Instrument.FxOption {
        baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        barrier = SOME {kind = Instrument.UpAndOut, level = 1.12, rebate = 0.01, observationDates = SOME obsDates},
        notionalBase = 1000000.0, strike = 1.10,
        expiryDate = dFar, deliveryDate = dFar
      })
      val (koBag, _) = runTo (dFar, fxOptKoBreached)

      val fxOptKiActive = Instrument.toContract env (Instrument.FxOption {
        baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        barrier = SOME {kind = Instrument.UpAndIn, level = 1.12, rebate = 0.0, observationDates = SOME obsDates},
        notionalBase = 1000000.0, strike = 1.10,
        expiryDate = dFar, deliveryDate = dFar
      })
      val (kiBag, _) = runTo (dFar, fxOptKiActive)

      (* Bermudan & American (capped to maxExerciseDates) *)
      val fxOptAmerCapped = Instrument.toContract env (Instrument.FxOption {
        baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Put, exercise = Instrument.AmericanExercise {gridSteps = 5000},
        barrier = NONE, notionalBase = 100000.0, strike = 1.10,
        expiryDate = ymd (2036, 6, 15), deliveryDate = ymd (2036, 6, 17)
      })
      val amerCountOk =
        case fxOptAmerCapped of
          Contract.Anytime {exerciseDates, ...} =>
            Vector.length exerciseDates = Contract.maxExerciseDates
        | _ => false
    in
      check ("Cash past settles to Zero and future pays exact amount",
        (case cashPast of Contract.Zero => true | _ => false)
        andalso approx (Money.amountIn (cashBag, Money.usd), ~1250.5, 1.0e~12)
        andalso (case cashRem of Contract.Zero => true | _ => false));
      check ("FxForward deliverable and NDF (quote, base, 3rd ccy) settle accurately",
        approx (Money.amountIn (delivBag, Money.eur), 1000000.0, 1.0e~9)
        andalso approx (Money.amountIn (delivBag, Money.usd), ~1090000.0, 1.0e~9)
        andalso approx (Money.amountIn (ndfQBag, Money.usd), 60000.0, 1.0e~9)
        andalso approx (Money.amountIn (ndfBBag, Money.eur), 1000000.0 * (1.0 - 1.09 / 1.15), 1.0e~6)
        andalso approx (Money.amountIn (ndfGBag, Money.gbp), 48000.0, 1.0e~9));
      check ("FxSwap near and far legs have exact opposite signs and seasoned swap keeps far leg only",
        approx (Money.amountIn (swapNearBag, Money.eur), 1000000.0, 1.0e~9)
        andalso approx (Money.amountIn (swapNearBag, Money.usd), ~1080000.0, 1.0e~9)
        andalso approx (Money.amountIn (swapFarBag, Money.eur), ~1000000.0, 1.0e~9)
        andalso approx (Money.amountIn (swapFarBag, Money.usd), 1100000.0, 1.0e~9)
        andalso (case swapRem of Contract.Zero => true | _ => false)
        andalso approx (Money.amountIn (seasBag, Money.eur), ~1000000.0, 1.0e~9)
        andalso approx (Money.amountIn (seasBag, Money.usd), 1100000.0, 1.0e~9));
      check ("FxOption delayed delivery, knock-out rebate, knock-in activation, and American grid capping",
        List.null (Money.toAmounts fxOptPreBag)
        andalso approx (Money.amountIn (fxOptSetBag, Money.usd), 50000.0, 1.0e~9)
        andalso approx (Money.amountIn (koBag, Money.usd), 10000.0, 1.0e~9)
        andalso approx (Money.amountIn (kiBag, Money.usd), 50000.0, 1.0e~9)
        andalso amerCountOk)
    end

  (* ---- Test 3: Equity Spot, Asian/Barrier Equity Options & All 4 Basket Payoffs ---- *)

  fun equityAndBasketLowering () =
    let
      val dPast1 = ymd (2026, 4, 15)
      val dPast2 = ymd (2026, 5, 15)
      val dFut1 = ymd (2026, 7, 15)
      val dExp = ymd (2026, 8, 15)
      val prevDay = CivilDate.addDays (asOf0, ~1)

      val fixWithEq =
        Market.addFixings (fix0, "AAPL", [(dPast1, 200.0), (dPast2, 220.0)])
      val env = {asOf = asOf0, market = mkt0, fixings = fixWithEq}

      val (evalObs, evalCond) = makeObsEvaluator {
        eqSpot = fn (d, tkr) =>
          if tkr = "AAPL" then
            if d = dFut1 then 240.0 else 260.0
          else if tkr = "SPX" then 5940.0 (* 1.10 * 5400 *)
          else if tkr = "SX5E" then 4500.0 (* 0.90 * 5000 *)
          else 100.0,
        fxSpot = fn _ => 1.08,
        fwdRate = fn _ => 0.04,
        defaultDateOf = fn _ => NONE
      }
      fun runTo (endD, c) =
        evalContractAll {
          fromDate = prevDay, toDate = endD,
          evalObsAt = evalObs, evalCondAt = evalCond, chooseOr = fn _ => true
        } c

      (* EquitySpot *)
      val eqSpotC = Instrument.toContract env (Instrument.EquitySpot {ticker = "SPX", shares = 10.0})
      val (spotBag, _) = runTo (asOf0, eqSpotC)

      (* Seasoned Arithmetic Asian Call: fixings (200, 220) + future (240, 260) => avg = 230, strike = 210 => 20 * 100 = 2000 *)
      val asianDates = Vector.fromList [dPast1, dPast2, dFut1, dExp]
      val asianArith = Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE,
        asian = SOME (Instrument.ArithmeticAverage, asianDates),
        contracts = 100.0, strike = 210.0,
        expiryDate = dExp, settlementDate = dExp
      }
      val (arithBag, _) = runTo (dExp, Instrument.toContract env asianArith)

      (* Seasoned Geometric Asian Call: (200 * 220 * 240 * 260)^(1/4) *)
      val expectedGeom = Math.exp (0.25 * (Math.ln 200.0 + Math.ln 220.0 + Math.ln 240.0 + Math.ln 260.0))
      val asianGeom = Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE,
        asian = SOME (Instrument.GeometricAverage, asianDates),
        contracts = 100.0, strike = 210.0,
        expiryDate = dExp, settlementDate = dExp
      }
      val (geomBag, _) = runTo (dExp, Instrument.toContract env asianGeom)

      (* Missing historical fixing raises FinanceError *)
      val missingAsian = Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE,
        asian = SOME (Instrument.ArithmeticAverage, Vector.fromList [ymd (2020, 1, 2), dExp]),
        contracts = 100.0, strike = 210.0,
        expiryDate = dExp, settlementDate = dExp
      }

      (* Historical barrier hit on DownAndOut with rebate => pays rebate immediately without path risk *)
      val histBarrierHit = Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise,
        barrier = SOME {
          kind = Instrument.DownAndOut, level = 205.0, rebate = 3.5,
          observationDates = SOME (Vector.fromList [dPast1, dExp])
        },
        asian = NONE, contracts = 100.0, strike = 210.0,
        expiryDate = dExp, settlementDate = dExp
      }
      val (histBarBag, _) = runTo (dExp, Instrument.toContract env histBarrierHit)

      (* DoubleKnockOut barrier breached on upper bound (AAPL = 260 >= 250) *)
      val dkoOpt = Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise,
        barrier = SOME {
          kind = Instrument.DoubleKnockOut 250.0, level = 150.0, rebate = 2.0,
          observationDates = SOME (Vector.fromList [dFut1, dExp])
        },
        asian = NONE, contracts = 100.0, strike = 210.0,
        expiryDate = dExp, settlementDate = dExp
      }
      val (dkoBag, _) = runTo (dExp, Instrument.toContract env dkoOpt)

      (* All 4 EquityBasketOption payoff kinds *)
      val tickers2 = Vector.fromList ["SPX", "SX5E"]
      val bWeighted = Instrument.toContract env (Instrument.EquityBasketOption {
        tickers = tickers2,
        payoff = Instrument.WeightedSumBasket (Vector.fromList [0.5, 0.5]),
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        currency = Money.usd, notional = 10.0, strike = 5000.0,
        expiryDate = dExp, settlementDate = dExp
      })
      (* 0.5 * 5940 + 0.5 * 4500 = 5220; (5220 - 5000) * 10 = 2200 *)
      val (bwBag, _) = runTo (dExp, bWeighted)

      val bBest = Instrument.toContract env (Instrument.EquityBasketOption {
        tickers = tickers2,
        payoff = Instrument.BestOfBasket (Vector.fromList [5400.0, 5000.0]),
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        currency = Money.usd, notional = 100000.0, strike = 1.00,
        expiryDate = dExp, settlementDate = dExp
      })
      (* max(1.10, 0.90) - 1.00 = 0.10 => 10,000 *)
      val (bbBag, _) = runTo (dExp, bBest)

      val bWorst = Instrument.toContract env (Instrument.EquityBasketOption {
        tickers = tickers2,
        payoff = Instrument.WorstOfBasket (Vector.fromList [5400.0, 5000.0]),
        optionKind = Instrument.Put, exercise = Instrument.EuropeanExercise,
        currency = Money.usd, notional = 100000.0, strike = 1.00,
        expiryDate = dExp, settlementDate = dExp
      })
      (* 1.00 - min(1.10, 0.90) = 0.10 => 10,000 *)
      val (bwoBag, _) = runTo (dExp, bWorst)

      val bOutperf = Instrument.toContract env (Instrument.EquityBasketOption {
        tickers = tickers2,
        payoff = Instrument.OutperformanceBasket (1.0, 1.0),
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        currency = Money.usd, notional = 1.0, strike = 1000.0,
        expiryDate = dExp, settlementDate = dExp
      })
      (* (5940 - 4500) - 1000 = 440 *)
      val (boBag, _) = runTo (dExp, bOutperf)
    in
      check ("EquitySpot settles shares * spot on asOf",
        approx (Money.amountIn (spotBag, Money.usd), 59400.0, 1.0e~9));
      check ("Seasoned Arithmetic & Geometric Asian options blend historical fixings with future path",
        approx (Money.amountIn (arithBag, Money.usd), 2000.0, 1.0e~9)
        andalso approx (Money.amountIn (geomBag, Money.usd), 100.0 * (expectedGeom - 210.0), 1.0e~6)
        andalso raisesFinanceError (fn () => Instrument.toContract env missingAsian));
      check ("Historical barrier breach and DoubleKnockOut rebate settle accurately",
        approx (Money.amountIn (histBarBag, Money.usd), 350.0, 1.0e~9)
        andalso approx (Money.amountIn (dkoBag, Money.usd), 200.0, 1.0e~9));
      check ("All 4 EquityBasketOption payoff kinds lower to exact payoffs",
        approx (Money.amountIn (bwBag, Money.usd), 2200.0, 1.0e~9)
        andalso approx (Money.amountIn (bbBag, Money.usd), 10000.0, 1.0e~9)
        andalso approx (Money.amountIn (bwoBag, Money.usd), 10000.0, 1.0e~9)
        andalso approx (Money.amountIn (boBag, Money.usd), 440.0, 1.0e~9))
    end

  (* ---- Test 4: Bond, IRS (Seasoned/Amortizing/Signs), Swaption, CapFloor, CDS, Custom ---- *)

  fun ratesCreditAndCustomLowering () =
    let
      val prevDay = CivilDate.addDays (asOf0, ~1)
      val dStart = ymd (2026, 3, 16) (* < asOf0: seasoned reset! *)
      val dEnd = ymd (2027, 3, 16)
      val irsSched = mkSchedule {
        eff = dStart, term = dEnd,
        tenor = BusinessCalendar.TenorMonths 6, cal = BusinessCalendar.usFederal
      }
      val irsDates = BusinessCalendar.generateSchedule irsSched
      val firstStart = List.hd irsDates
      val secondStart = List.nth (irsDates, 1)
      val matD = List.last irsDates
      val a1 = BusinessCalendar.yearFraction BusinessCalendar.Act360 (firstStart, secondStart)
      val a2 = BusinessCalendar.yearFraction BusinessCalendar.Act360 (secondStart, matD)

      val fixSeas = Market.addFixing (fix0, "USD-LIBOR3M", firstStart, 0.05)
      val env = {asOf = asOf0, market = mkt0, fixings = fixSeas}
      val envMissingFix = {asOf = asOf0, market = mkt0, fixings = Market.emptyFixings}

      val (evalObsNoDef, evalCondNoDef) = makeObsEvaluator {
        eqSpot = fn _ => 100.0,
        fxSpot = fn _ => 1.08,
        fwdRate = fn _ => 0.06,
        defaultDateOf = fn _ => NONE
      }
      val midDefDate = ymd (2026, 11, 1)
      val (evalObsDef, evalCondDef) = makeObsEvaluator {
        eqSpot = fn _ => 100.0,
        fxSpot = fn _ => 1.08,
        fwdRate = fn _ => 0.06,
        defaultDateOf = fn eid => if eid = "ACME-CORP" then SOME midDefDate else NONE
      }

      fun runNoDef (endD, c) =
        evalContractAll {
          fromDate = prevDay, toDate = endD,
          evalObsAt = evalObsNoDef, evalCondAt = evalCondNoDef, chooseOr = fn _ => true
        } c
      fun runWithDef (endD, c) =
        evalContractAll {
          fromDate = prevDay, toDate = endD,
          evalObsAt = evalObsDef, evalCondAt = evalCondDef, chooseOr = fn _ => true
        } c

      (* Seasoned amortizing IRS: PayFixed vs ReceiveFixed *)
      val amortSched = SOME [(firstStart, 1000000.0), (secondStart, 500000.0)]
      val irsPay = Instrument.InterestRateSwap {
        currency = Money.usd, side = Instrument.PayFixed,
        notional = 1000000.0, notionalSchedule = amortSched,
        fixedRate = 0.04, fixedSchedule = irsSched, fixedDayCount = BusinessCalendar.Act360,
        floatSchedule = irsSched, floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 20.0
      }
      val irsRec = Instrument.InterestRateSwap {
        currency = Money.usd, side = Instrument.ReceiveFixed,
        notional = 1000000.0, notionalSchedule = amortSched,
        fixedRate = 0.04, fixedSchedule = irsSched, fixedDayCount = BusinessCalendar.Act360,
        floatSchedule = irsSched, floatDayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
        fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 20.0
      }
      val (payBag, _) = runNoDef (matD, Instrument.toContract env irsPay)
      val (recBag, _) = runNoDef (matD, Instrument.toContract env irsRec)
      (* Period 1: N=1M, float = 0.05 + 0.002 = 0.052, fixed = 0.04 -> net +0.012 * 1M * a1
         Period 2: N=0.5M, float = 0.06 + 0.002 = 0.062, fixed = 0.04 -> net +0.022 * 0.5M * a2 *)
      val expectedPayNet = 1000000.0 * 0.012 * a1 + 500000.0 * 0.022 * a2

      (* Risky Fixed Bond: survival pays coupons + par; mid-life default pays period 1 coupon + recovery ONCE *)
      val riskyBond = Instrument.Bond {
        currency = Money.usd, notional = 1000000.0,
        issueDate = firstStart, maturityDate = matD,
        discountCurveId = "USD-SOFR", issuerEntityId = SOME "ACME-CORP",
        coupon = Instrument.FixedCouponBond {
          couponRate = 0.05, schedule = irsSched, dayCount = BusinessCalendar.Act360
        }
      }
      val riskyBondC = Instrument.toContract env riskyBond
      val (bondSurvBag, _) = runNoDef (matD, riskyBondC)
      val (bondDefBag, _) = runWithDef (matD, riskyBondC)
      val recovRate = CreditCurve.recoveryRate (Market.creditCurve (mkt0, "ACME-CORP"))
      val expectedBondSurv = 1000000.0 * (1.0 + 0.05 * a1 + 0.05 * a2)
      val expectedBondDef = 1000000.0 * (0.05 * a1 + recovRate)

      (* Seasoned FloatingRateBond missing historical fixing raises FinanceError *)
      val frnBond = Instrument.Bond {
        currency = Money.usd, notional = 1000000.0,
        issueDate = firstStart, maturityDate = matD,
        discountCurveId = "USD-SOFR", issuerEntityId = NONE,
        coupon = Instrument.FloatingRateBond {
          indexCurveId = "USD-LIBOR3M", indexName = "USD-LIBOR3M",
          spreadBps = 25.0, schedule = irsSched, dayCount = BusinessCalendar.Act360
        }
      }
      val (frnBag, _) = runNoDef (matD, Instrument.toContract env frnBond)
      val expectedFrn = 1000000.0 * (1.0 + 0.0525 * a1 + 0.0625 * a2)

      (* Cap & Floor seasoned strip: r1 = 0.05, r2 = 0.06, K = 0.055 *)
      val capInst = Instrument.CapFloor {
        currency = Money.usd, kind = Instrument.Cap,
        notional = 1000000.0, strikeRate = 0.055,
        schedule = irsSched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
        volSurfaceId = "USD-SWPT-VOL", volQuoteType = VolSurface.NormalBachelier,
        fixingIndexId = "USD-LIBOR3M"
      }
      val floorInst = Instrument.CapFloor {
        currency = Money.usd, kind = Instrument.Floor,
        notional = 1000000.0, strikeRate = 0.055,
        schedule = irsSched, dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
        volSurfaceId = "USD-SWPT-VOL", volQuoteType = VolSurface.NormalBachelier,
        fixingIndexId = "USD-LIBOR3M"
      }
      val (capBag, _) = runNoDef (matD, Instrument.toContract env capInst)
      val (flrBag, _) = runNoDef (matD, Instrument.toContract env floorInst)
      (* Cap: period 1 max(0.05-0.055,0)=0, period 2 max(0.06-0.055,0)=0.005 * 1M * a2 *)
      (* Floor: period 1 max(0.055-0.05,0)=0.005 * 1M * a1, period 2 0 *)

      (* Swaption: exercise vs abandon *)
      val swptExp = ymd (2026, 9, 15)
      val swptEnd = ymd (2027, 9, 15)
      val swptSched = mkSchedule {
        eff = swptExp, term = swptEnd,
        tenor = BusinessCalendar.TenorMonths 6, cal = BusinessCalendar.usFederal
      }
      val swptC = Instrument.toContract env (Instrument.Swaption {
        optionSide = Instrument.PayFixed, expiryDate = swptExp,
        volSurfaceId = "USD-SWPT-VOL", volQuoteType = VolSurface.NormalBachelier,
        underlyingSwap = {
          currency = Money.usd, notional = 1000000.0, strikeRate = 0.04,
          fixedSchedule = swptSched, fixedDayCount = BusinessCalendar.Act360,
          floatSchedule = swptSched, floatDayCount = BusinessCalendar.Act360,
          discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M"
        }
      })
      val (swptAbandonBag, _) =
        evalContractAll {
          fromDate = prevDay, toDate = swptEnd,
          evalObsAt = evalObsNoDef, evalCondAt = evalCondNoDef,
          chooseOr = fn _ => true (* chooses left branch = Zero *)
        } swptC
      val (swptExBag, _) =
        evalContractAll {
          fromDate = prevDay, toDate = swptEnd,
          evalObsAt = evalObsNoDef, evalCondAt = evalCondNoDef,
          chooseOr = fn _ => false (* chooses right branch = swapAtExpiry *)
        } swptC

      (* CreditDefaultSwap: ProtectionBuyer vs ProtectionSeller + survival vs default + historical default *)
      val cdsBuyer = Instrument.CreditDefaultSwap {
        referenceEntityId = "ACME-CORP", currency = Money.usd,
        side = Instrument.ProtectionBuyer, notional = 1000000.0,
        runningCouponBps = 100.0, schedule = irsSched,
        dayCount = BusinessCalendar.Act360, discountCurveId = "USD-SOFR",
        upfrontAmount = 5000.0, upfrontDate = SOME asOf0,
        accruedOnDefault = true
      }
      val cdsSeller = Instrument.CreditDefaultSwap {
        referenceEntityId = "ACME-CORP", currency = Money.usd,
        side = Instrument.ProtectionSeller, notional = 1000000.0,
        runningCouponBps = 100.0, schedule = irsSched,
        dayCount = BusinessCalendar.Act360, discountCurveId = "USD-SOFR",
        upfrontAmount = 5000.0, upfrontDate = SOME asOf0,
        accruedOnDefault = true
      }
      val cdsBuyerC = Instrument.toContract env cdsBuyer
      val cdsSellerC = Instrument.toContract env cdsSeller
      val (cdsBuyerSurv, _) = runNoDef (matD, cdsBuyerC)
      val (cdsSellerSurv, _) = runNoDef (matD, cdsSellerC)
      val (cdsBuyerDef, _) = runWithDef (matD, cdsBuyerC)
      val (cdsSellerDef, _) = runWithDef (matD, cdsSellerC)
      val expectedCdsBuyerSurv = ~(5000.0 + 1000000.0 * 0.01 * (a1 + a2))
      val expectedCdsBuyerDef =
        (1.0 - recovRate) * 1000000.0
        - 5000.0
        - 1000000.0 * 0.01 * a1
        - 0.5 * 1000000.0 * 0.01 * a2

      val fixHistDef = Market.recordDefault (fix0, "ACME-CORP", {
        defaultDate = ymd (2026, 5, 1), realizedRecovery = 0.35
      })
      val cdsPriorDefC = Instrument.toContract {asOf = asOf0, market = mkt0, fixings = fixHistDef} cdsBuyer

      val fixTodayDef = Market.recordDefault (fix0, "ACME-CORP", {
        defaultDate = asOf0, realizedRecovery = 0.35
      })
      val (cdsTodayDefBag, _) =
        runNoDef (asOf0, Instrument.toContract {asOf = asOf0, market = mkt0, fixings = fixTodayDef} cdsBuyer)

      (* CustomContract passthrough and invalid CustomContract rejection *)
      val rawCustomC = Contract.cashflow (matD, Money.usd, 777.0)
      val passthroughC = Instrument.toContract env (Instrument.CustomContract {
        label = "Pass", productClass = Legal.HybridProduct,
        reportingCcy = Money.usd, contract = rawCustomC
      })
      val (passBag, _) = runNoDef (matD, passthroughC)
      val badCustom = Instrument.CustomContract {
        label = "NaN Bomb", productClass = Legal.HybridProduct,
        reportingCcy = Money.usd,
        contract = Contract.cashflow (matD, Money.usd, 0.0 / 0.0)
      }
    in
      check ("Seasoned amortizing IRS lowers PayFixed/ReceiveFixed with exact antisymmetry and historical fixings",
        approx (Money.amountIn (payBag, Money.usd), expectedPayNet, 1.0e~6)
        andalso approx (Money.amountIn (payBag, Money.usd) + Money.amountIn (recBag, Money.usd), 0.0, 1.0e~9)
        andalso raisesFinanceError (fn () => Instrument.toContract envMissingFix irsPay));
      check ("Risky Bond and seasoned FRN handle survival, single recovery on default, and historical fixings",
        approx (Money.amountIn (bondSurvBag, Money.usd), expectedBondSurv, 1.0e~6)
        andalso approx (Money.amountIn (bondDefBag, Money.usd), expectedBondDef, 1.0e~6)
        andalso approx (Money.amountIn (frnBag, Money.usd), expectedFrn, 1.0e~6)
        andalso raisesFinanceError (fn () => Instrument.toContract envMissingFix frnBond));
      check ("CapFloor seasoned and forward caplets/floorlets settle accurately and require past fixings",
        approx (Money.amountIn (capBag, Money.usd), 1000000.0 * 0.005 * a2, 1.0e~6)
        andalso approx (Money.amountIn (flrBag, Money.usd), 1000000.0 * 0.005 * a1, 1.0e~6)
        andalso raisesFinanceError (fn () => Instrument.toContract envMissingFix capInst));
      check ("Swaption lowers to European Or(Zero, swapAtExpiry) with positive ITM exercise value",
        List.null (Money.toAmounts swptAbandonBag)
        andalso Money.amountIn (swptExBag, Money.usd) > 19000.0);
      check ("CDS Buyer/Seller antisymmetry, accrued-on-default, and historical default handling",
        approx (Money.amountIn (cdsBuyerSurv, Money.usd), expectedCdsBuyerSurv, 1.0e~6)
        andalso approx (Money.amountIn (cdsBuyerSurv, Money.usd) + Money.amountIn (cdsSellerSurv, Money.usd), 0.0, 1.0e~9)
        andalso approx (Money.amountIn (cdsBuyerDef, Money.usd), expectedCdsBuyerDef, 1.0e~6)
        andalso approx (Money.amountIn (cdsBuyerDef, Money.usd) + Money.amountIn (cdsSellerDef, Money.usd), 0.0, 1.0e~9)
        andalso (case cdsPriorDefC of Contract.Zero => true | _ => false)
        andalso approx (Money.amountIn (cdsTodayDefBag, Money.usd), 650000.0, 1.0e~6));
      check ("CustomContract passes through validated contracts and rejects invalid ASTs",
        approx (Money.amountIn (passBag, Money.usd), 777.0, 1.0e~12)
        andalso raisesFinanceError (fn () => Instrument.toContract env badCustom))
    end

  (* ---- Test 5: Portfolio Validation, Scale Check & Legal.resolveNettingSets Round-Trip ---- *)

  fun portfolioValidationAndLegalRoundTrip () =
    let
      val all13 = allThirteenInstruments ()
      val dTrade = ymd (2026, 6, 1)
      val dEff = ymd (2024, 1, 1)

      fun mkTrade (idx, (nm, inst)) : Instrument.trade =
        let
          val isUnnetted = (idx mod 4 = 0)
        in
          {
            id = "TR-" ^ Int.toString idx ^ "-" ^ nm,
            instrument = inst,
            ourParty = "RUNE-BANK",
            counterparty = if isUnnetted then "UNNETTED-CPTY" else "ACME-CORP",
            tradeDate = dTrade,
            masterAgreementId = if isUnnetted then NONE else SOME "ISDA-2002-ACME",
            csaId = if isUnnetted then NONE else SOME "CSA-USD-ACME",
            book = SOME "DESK-MAIN"
          }
        end

      val tradesVec = Vector.fromList (ListPair.map mkTrade (List.tabulate (List.length all13, fn i => i + 1), all13))
      val validPf : Instrument.portfolio = {
        id = "PF-MAIN",
        ourParty = "RUNE-BANK",
        reportingCurrency = Money.usd,
        trades = tradesVec
      }

      (* Legal book for round-trip into Legal.resolveNettingSets *)
      val b0 = Legal.emptyBook
      val b1 = Legal.withParty (b0, {
        id = "RUNE-BANK", name = "Rune Bank", creditCurveId = "RUNE-BANK",
        fundingSpreadPosBps = 40.0, fundingSpreadNegBps = 30.0, rating = SOME "AA"
      })
      val b2 = Legal.withParty (b1, {
        id = "ACME-CORP", name = "Acme Corp", creditCurveId = "ACME-CORP",
        fundingSpreadPosBps = 90.0, fundingSpreadNegBps = 70.0, rating = SOME "BBB"
      })
      val b3 = Legal.withParty (b2, {
        id = "UNNETTED-CPTY", name = "Unnetted LLC", creditCurveId = "HIGH-YIELD",
        fundingSpreadPosBps = 250.0, fundingSpreadNegBps = 200.0, rating = SOME "B"
      })
      val b4 = Legal.withMasterAgreement (b3, {
        id = "ISDA-2002-ACME", version = Legal.Isda2002,
        partyA = "RUNE-BANK", partyB = "ACME-CORP",
        effectiveDate = dEff, terminationDate = NONE,
        closeOutNettingEnforceable = true, eligibleProducts = NONE
      })
      val b5 = Legal.withCsa (b4, {
        id = "CSA-USD-ACME", masterAgreementId = "ISDA-2002-ACME",
        effectiveDate = dEff, terminationDate = NONE,
        baseCurrency = Money.usd, collateralCurveId = "USD-SOFR",
        postingDirection = Legal.TwoWay,
        thresholdCpty = 0.0, thresholdOwn = 0.0,
        mtaCpty = 100000.0, mtaOwn = 100000.0,
        independentAmount = 0.0, marginPeriodOfRiskDays = 10,
        marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
      })

      val refs = Instrument.toLegalRefs validPf
      val nss = Legal.resolveNettingSets {
        asOf = asOf0, ourParty = "RUNE-BANK", legalBook = b5, trades = refs
      }
      val nettedSets = List.filter (fn ns => #isNetted ns) nss
      val unnettedSets = List.filter (fn ns => not (#isNetted ns)) nss

      (* Invalid portfolio cases *)
      val t0 = Vector.sub (tradesVec, 0)
      val dupPf : Instrument.portfolio = {
        id = "PF-DUP", ourParty = "RUNE-BANK", reportingCurrency = Money.usd,
        trades = Vector.fromList [t0, t0]
      }
      val mismatchOurPf : Instrument.portfolio = {
        id = "PF-MIS", ourParty = "OTHER-BANK", reportingCurrency = Money.usd,
        trades = Vector.fromList [t0]
      }
      val selfTrade : Instrument.trade = {
        id = "TR-SELF", instrument = #instrument t0,
        ourParty = "RUNE-BANK", counterparty = "RUNE-BANK",
        tradeDate = dTrade, masterAgreementId = NONE, csaId = NONE, book = NONE
      }
      val selfPf : Instrument.portfolio = {
        id = "PF-SELF", ourParty = "RUNE-BANK", reportingCurrency = Money.usd,
        trades = Vector.fromList [selfTrade]
      }
      val badStrikeTrade : Instrument.trade = {
        id = "TR-BAD-K",
        instrument = Instrument.FxOption {
          baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
          optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
          barrier = NONE, notionalBase = 1000.0, strike = ~1.0,
          expiryDate = ymd (2027, 6, 15), deliveryDate = ymd (2027, 6, 17)
        },
        ourParty = "RUNE-BANK", counterparty = "ACME-CORP",
        tradeDate = dTrade, masterAgreementId = NONE, csaId = NONE, book = NONE
      }
      val badInstPf : Instrument.portfolio = {
        id = "PF-BAD-INST", ourParty = "RUNE-BANK", reportingCurrency = Money.usd,
        trades = Vector.fromList [badStrikeTrade]
      }
      val badBarrierTrade : Instrument.trade = {
        id = "TR-BAD-BAR",
        instrument = Instrument.EquityOption {
          ticker = "SPX", optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
          barrier = SOME {kind = Instrument.DoubleKnockOut 5000.0, level = 5500.0, rebate = 0.0, observationDates = NONE},
          asian = NONE, contracts = 10.0, strike = 5400.0,
          expiryDate = ymd (2027, 6, 15), settlementDate = ymd (2027, 6, 17)
        },
        ourParty = "RUNE-BANK", counterparty = "ACME-CORP",
        tradeDate = dTrade, masterAgreementId = NONE, csaId = NONE, book = NONE
      }
      val badBarPf : Instrument.portfolio = {
        id = "PF-BAD-BAR", ourParty = "RUNE-BANK", reportingCurrency = Money.usd,
        trades = Vector.fromList [badBarrierTrade]
      }

      (* Scale test: 2000-trade portfolio validates cleanly via O(n log n) AVL set *)
      val bigTrades =
        Vector.tabulate (2000, fn i => {
          id = "BIG-" ^ Int.toString i,
          instrument = Instrument.Cash {
            currency = Money.usd, amount = Real.fromInt (i + 1), settlementDate = ymd (2027, 1, 1)
          },
          ourParty = "RUNE-BANK",
          counterparty = "ACME-CORP",
          tradeDate = dTrade,
          masterAgreementId = SOME "ISDA-2002-ACME",
          csaId = SOME "CSA-USD-ACME",
          book = NONE
        })
      val bigPf : Instrument.portfolio = {
        id = "PF-BIG", ourParty = "RUNE-BANK", reportingCurrency = Money.usd,
        trades = bigTrades
      }
    in
      Instrument.validatePortfolio validPf;
      Instrument.validatePortfolio bigPf;
      check ("maxPortfolioTrades equals 100000 and valid portfolios pass",
        Instrument.maxPortfolioTrades = 100000
        andalso List.length refs = 13);
      check ("toLegalRefs round-trips into Legal.resolveNettingSets (1 netted set of 10 trades + 3 unnetted singletons)",
        List.length nettedSets = 1
        andalso List.length (#allTradeIds (List.hd nettedSets)) = 10
        andalso List.length unnettedSets = 3);
      check ("validatePortfolio rejects duplicate IDs, mismatched ourParty, self-trades, empty IDs, and bad instruments",
        raisesFinanceError (fn () => Instrument.validatePortfolio dupPf)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio mismatchOurPf)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio selfPf)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio badInstPf)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio badBarPf)
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio {
          id = "", ourParty = "RUNE-BANK", reportingCurrency = Money.usd, trades = Vector.fromList []
        }))
    end

  (* ---- Test 6: Exhaustive Edge Cases, Continuous Barriers, Bermudan, ZCB, CDS No-Accrued & Validation Rejections ---- *)

  fun edgeCasesAndValidationRejections () =
    let
      val prevDay = CivilDate.addDays (asOf0, ~1)
      val dPast1 = ymd (2026, 4, 15)
      val dPast2 = ymd (2026, 5, 15)
      val dMid = ymd (2026, 9, 15)
      val d1Y = ymd (2027, 6, 15)
      val d2Y = ymd (2028, 6, 15)
      val fixMore = Market.addFixings (fix0, "AAPL", [(dPast1, 200.0), (dPast2, 220.0)])
      val env = {asOf = asOf0, market = mkt0, fixings = fixMore}

      val (evalObsNoDef, evalCondNoDef) = makeObsEvaluator {
        eqSpot = fn (d, tkr) =>
          if tkr = "AAPL" then
            if CivilDate.compare (d, dMid) <> GREATER then 190.0 else 250.0
          else 5400.0,
        fxSpot = fn (d, _, _) =>
          if CivilDate.compare (d, dMid) <> GREATER then 1.02 else 1.06,
        fwdRate = fn _ => 0.03,
        defaultDateOf = fn _ => NONE
      }
      val (evalObsDef, evalCondDef) = makeObsEvaluator {
        eqSpot = fn _ => 200.0,
        fxSpot = fn _ => 1.05,
        fwdRate = fn _ => 0.03,
        defaultDateOf = fn eid => if eid = "ACME-CORP" then SOME dMid else NONE
      }

      fun runNoDef (endD, c) =
        evalContractAll {
          fromDate = prevDay, toDate = endD,
          evalObsAt = evalObsNoDef, evalCondAt = evalCondNoDef, chooseOr = fn _ => true
        } c
      fun runWithDef (endD, c) =
        evalContractAll {
          fromDate = prevDay, toDate = endD,
          evalObsAt = evalObsDef, evalCondAt = evalCondDef, chooseOr = fn _ => true
        } c

      (* ZeroCouponBond: risk-free and risky with quarterly recovery discretization *)
      val zcbSafe = Instrument.Bond {
        currency = Money.usd, notional = 100000.0,
        issueDate = asOf0, maturityDate = d1Y,
        discountCurveId = "USD-SOFR", issuerEntityId = NONE,
        coupon = Instrument.ZeroCouponBond
      }
      val zcbRisky = Instrument.Bond {
        currency = Money.usd, notional = 100000.0,
        issueDate = asOf0, maturityDate = d1Y,
        discountCurveId = "USD-SOFR", issuerEntityId = SOME "ACME-CORP",
        coupon = Instrument.ZeroCouponBond
      }
      val (zcbSafeBag, _) = runNoDef (d1Y, Instrument.toContract env zcbSafe)
      val zcbRiskyC = Instrument.toContract env zcbRisky
      val (zcbRiskySurv, _) = runNoDef (d1Y, zcbRiskyC)
      val (zcbRiskyDef, _) = runWithDef (d1Y, zcbRiskyC)
      val recovR = CreditCurve.recoveryRate (Market.creditCurve (mkt0, "ACME-CORP"))

      (* FxOption Put with DownAndIn continuous barrier (observationDates = NONE) & expired FxOption *)
      val fxPutContDi = Instrument.toContract env (Instrument.FxOption {
        baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Put, exercise = Instrument.EuropeanExercise,
        barrier = SOME {kind = Instrument.DownAndIn, level = 1.03, rebate = 0.0, observationDates = NONE},
        notionalBase = 100000.0, strike = 1.10,
        expiryDate = d1Y, deliveryDate = d1Y
      })
      (* Path hits 1.02 <= 1.03 at dMid, ends at 1.06 => Put pays (1.10 - 1.06) * 100000 = 4000 *)
      val (fxDiBag, _) = runNoDef (d1Y, fxPutContDi)

      val fxExpired = Instrument.toContract env (Instrument.FxOption {
        baseCcy = Money.eur, quoteCcy = Money.usd, volSurfaceId = "EURUSD-VOL",
        optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
        barrier = NONE, notionalBase = 100000.0, strike = 1.10,
        expiryDate = dPast1, deliveryDate = dPast2
      })

      (* EquityOption: all-past Asian average, all-future geometric Asian, Bermudan filtering past dates *)
      val allPastAsian = Instrument.toContract env (Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE,
        asian = SOME (Instrument.ArithmeticAverage, Vector.fromList [dPast1, dPast2]),
        contracts = 50.0, strike = 200.0,
        expiryDate = d1Y, settlementDate = d1Y
      })
      (* Avg(200, 220) = 210, (210 - 200) * 50 = 500 *)
      val (allPastBag, _) = runNoDef (d1Y, allPastAsian)

      val allFutGeom = Instrument.toContract env (Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE,
        asian = SOME (Instrument.GeometricAverage, Vector.fromList [dMid, d1Y]),
        contracts = 10.0, strike = 200.0,
        expiryDate = d1Y, settlementDate = d1Y
      })
      (* sqrt(190 * 250) = sqrt(47500) *)
      val expectedFutGeom = 10.0 * (Math.sqrt (190.0 * 250.0) - 200.0)
      val (allFutGeomBag, _) = runNoDef (d1Y, allFutGeom)

      val bermPastAndFut = Instrument.toContract env (Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.BermudanExercise (Vector.fromList [dPast1, dMid, d1Y]),
        barrier = NONE, asian = NONE, contracts = 10.0, strike = 200.0,
        expiryDate = d1Y, settlementDate = d1Y
      })
      val bermDatesOk =
        case bermPastAndFut of
          Contract.Anytime {exerciseDates, ...} =>
            Vector.length exerciseDates = 2
            andalso Vector.sub (exerciseDates, 0) = dMid
            andalso Vector.sub (exerciseDates, 1) = d1Y
        | _ => false

      (* Historical DownAndIn not hit with all observation dates past => pays rebate *)
      val histDiMiss = Instrument.toContract env (Instrument.EquityOption {
        ticker = "AAPL", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise,
        barrier = SOME {
          kind = Instrument.DownAndIn, level = 150.0, rebate = 4.0,
          observationDates = SOME (Vector.fromList [dPast1, dPast2])
        },
        asian = NONE, contracts = 25.0, strike = 200.0,
        expiryDate = d1Y, settlementDate = d1Y
      })
      val (histDiMissBag, _) = runNoDef (d1Y, histDiMiss)

      (* CDS with accruedOnDefault = false and upfrontDate = NONE (defaults to asOf) *)
      val cdsSched = mkSchedule {
        eff = asOf0, term = d1Y,
        tenor = BusinessCalendar.TenorMonths 6, cal = BusinessCalendar.usFederal
      }
      val cdsNoAccr = Instrument.toContract env (Instrument.CreditDefaultSwap {
        referenceEntityId = "ACME-CORP", currency = Money.usd,
        side = Instrument.ProtectionBuyer, notional = 1000000.0,
        runningCouponBps = 100.0, schedule = cdsSched,
        dayCount = BusinessCalendar.Act360, discountCurveId = "USD-SOFR",
        upfrontAmount = 2000.0, upfrontDate = NONE,
        accruedOnDefault = false
      })
      val (cdsNoAccrDefBag, _) = runWithDef (d1Y, cdsNoAccr)
      (* Defaults at dMid (before 1st coupon at ~2026-12-15): pays upfront 2000, receives (1-R)*1M, 0 accrued *)
      val expectedNoAccrDef = (1.0 - recovR) * 1000000.0 - 2000.0

      (* Receiver Swaption (ReceiveFixed) & expired Swaption *)
      val swptSched = mkSchedule {
        eff = d1Y, term = d2Y,
        tenor = BusinessCalendar.TenorMonths 6, cal = BusinessCalendar.usFederal
      }
      val recSwptC = Instrument.toContract env (Instrument.Swaption {
        optionSide = Instrument.ReceiveFixed, expiryDate = d1Y,
        volSurfaceId = "USD-SWPT-VOL", volQuoteType = VolSurface.NormalBachelier,
        underlyingSwap = {
          currency = Money.usd, notional = 1000000.0, strikeRate = 0.05,
          fixedSchedule = swptSched, fixedDayCount = BusinessCalendar.Act360,
          floatSchedule = swptSched, floatDayCount = BusinessCalendar.Act360,
          discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M"
        }
      })
      val (recSwptExBag, _) =
        evalContractAll {
          fromDate = prevDay, toDate = d2Y,
          evalObsAt = evalObsNoDef, evalCondAt = evalCondNoDef,
          chooseOr = fn _ => false
        } recSwptC
      val expSwptC = Instrument.toContract env (Instrument.Swaption {
        optionSide = Instrument.ReceiveFixed, expiryDate = dPast1,
        volSurfaceId = "USD-SWPT-VOL", volQuoteType = VolSurface.NormalBachelier,
        underlyingSwap = {
          currency = Money.usd, notional = 1000000.0, strikeRate = 0.05,
          fixedSchedule = swptSched, fixedDayCount = BusinessCalendar.Act360,
          floatSchedule = swptSched, floatDayCount = BusinessCalendar.Act360,
          discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M"
        }
      })

      (* Validation rejections across instrument variants *)
      fun pfOf inst : Instrument.portfolio = {
        id = "PF-CHK", ourParty = "RUNE-BANK", reportingCurrency = Money.usd,
        trades = Vector.fromList [{
          id = "T1", instrument = inst, ourParty = "RUNE-BANK", counterparty = "ACME-CORP",
          tradeDate = asOf0, masterAgreementId = NONE, csaId = NONE, book = NONE
        }]
      }
      val goodSched = cdsSched
      val rejectAll =
        raisesFinanceError (fn () => Instrument.validatePortfolio (pfOf (Instrument.Cash {
          currency = Money.usd, amount = Real.posInf, settlementDate = d1Y
        })))
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio (pfOf (Instrument.FxForward {
          baseCcy = Money.usd, quoteCcy = Money.usd, notionalBase = 100.0,
          strike = 1.0, deliveryDate = d1Y, settlementCcy = NONE
        })))
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio (pfOf (Instrument.FxSwap {
          baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = 100.0,
          nearDate = d1Y, nearRate = 1.1, farDate = dMid, farRate = 1.1
        })))
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio (pfOf (Instrument.EquityOption {
          ticker = "AAPL", optionKind = Instrument.Call,
          exercise = Instrument.AmericanExercise {gridSteps = 0},
          barrier = NONE, asian = NONE, contracts = 1.0, strike = 200.0,
          expiryDate = d1Y, settlementDate = d1Y
        })))
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio (pfOf (Instrument.EquityOption {
          ticker = "AAPL", optionKind = Instrument.Call,
          exercise = Instrument.BermudanExercise (Vector.fromList [d1Y, dMid]),
          barrier = NONE, asian = NONE, contracts = 1.0, strike = 200.0,
          expiryDate = d1Y, settlementDate = d1Y
        })))
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio (pfOf (Instrument.EquityBasketOption {
          tickers = Vector.fromList ["SPX", "SX5E", "AAPL"],
          payoff = Instrument.OutperformanceBasket (1.0, 1.0),
          optionKind = Instrument.Call, exercise = Instrument.EuropeanExercise,
          currency = Money.usd, notional = 100.0, strike = 0.0,
          expiryDate = d1Y, settlementDate = d1Y
        })))
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio (pfOf (Instrument.InterestRateSwap {
          currency = Money.usd, side = Instrument.PayFixed, notional = 100.0,
          notionalSchedule = SOME [], fixedRate = 0.04,
          fixedSchedule = goodSched, fixedDayCount = BusinessCalendar.Act360,
          floatSchedule = goodSched, floatDayCount = BusinessCalendar.Act360,
          discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
          fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
        })))
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio (pfOf (Instrument.Bond {
          currency = Money.usd, notional = 100.0, issueDate = d1Y, maturityDate = dMid,
          discountCurveId = "USD-SOFR", issuerEntityId = NONE, coupon = Instrument.ZeroCouponBond
        })))
        andalso raisesFinanceError (fn () => Instrument.validatePortfolio (pfOf (Instrument.CreditDefaultSwap {
          referenceEntityId = "ACME-CORP", currency = Money.usd,
          side = Instrument.ProtectionBuyer, notional = 100.0,
          runningCouponBps = ~5.0, schedule = goodSched,
          dayCount = BusinessCalendar.Act360, discountCurveId = "USD-SOFR",
          upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = false
        })))
    in
      check ("Risk-free and risky ZeroCouponBond settle par on survival and recovery once on default",
        approx (Money.amountIn (zcbSafeBag, Money.usd), 100000.0, 1.0e~9)
        andalso approx (Money.amountIn (zcbRiskySurv, Money.usd), 100000.0, 1.0e~9)
        andalso approx (Money.amountIn (zcbRiskyDef, Money.usd), 100000.0 * recovR, 1.0e~6));
      check ("Continuous DownAndIn FX put activates on path breach and expired FX option lowers to Zero",
        approx (Money.amountIn (fxDiBag, Money.usd), 4000.0, 1.0e~6)
        andalso (case fxExpired of Contract.Zero => true | _ => false));
      check ("All-past Arithmetic Asian, all-future Geometric Asian, Bermudan filtering, and missed DownAndIn rebate",
        approx (Money.amountIn (allPastBag, Money.usd), 500.0, 1.0e~9)
        andalso approx (Money.amountIn (allFutGeomBag, Money.usd), expectedFutGeom, 1.0e~6)
        andalso bermDatesOk
        andalso approx (Money.amountIn (histDiMissBag, Money.usd), 100.0, 1.0e~9));
      check ("CDS accruedOnDefault=false pays zero accrued on default, and ReceiveFixed Swaption works",
        approx (Money.amountIn (cdsNoAccrDefBag, Money.usd), expectedNoAccrDef, 1.0e~6)
        andalso Money.amountIn (recSwptExBag, Money.usd) > 19000.0
        andalso (case expSwptC of Contract.Zero => true | _ => false));
      check ("validatePortfolio rejects invalid domain inputs across all instrument classes",
        rejectAll)
    end

  fun testAuditRegressions () =
    let
      val d1Y = ymd (2027, 6, 15)
      val d1YSettle = ymd (2027, 6, 17)

      (* Multi-currency CustomContract referencing foreign equity SX5E and EUR cashflow reported in USD *)
      val multiCustom = Instrument.CustomContract {
        label = "EUR-SX5E-LINKED",
        productClass = Legal.HybridProduct,
        reportingCcy = Money.usd,
        contract = Contract.When (
          Contract.AtDate d1Y,
          Contract.Scale (Contract.EquitySpotObs "SX5E", Contract.One Money.eur))
      }
      val mcDeps = Instrument.dependencies (mkt0, multiCustom)

      (* Quanto EquityBasketOption with foreign EUR asset SX5E settled in USD *)
      val qBasket = Instrument.EquityBasketOption {
        tickers = Vector.fromList ["SPX", "SX5E"],
        payoff = Instrument.WeightedSumBasket (Vector.fromList [0.5, 0.5]),
        optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise,
        currency = Money.usd,
        notional = 100000.0,
        strike = 5200.0,
        expiryDate = d1Y,
        settlementDate = d1YSettle
      }
      val qbDeps = Instrument.dependencies (mkt0, qBasket)
    in
      check ("CustomContract dependencies include FX spot, FX vol, and referenced equity dividend/vol/discount curves",
        Money.idMember (mcDeps, Money.EquitySpotId "SX5E")
        andalso Money.idMember (mcDeps, Money.DividendCurveId "SX5E")
        andalso Money.idMember (mcDeps, Money.VolSurfaceId "SX5E-VOL")
        andalso Money.idMember (mcDeps, Money.YieldCurveId "EUR-ESTR")
        andalso Money.idMember (mcDeps, Money.YieldCurveId "USD-SOFR")
        andalso Money.idMember (mcDeps, Money.FxSpotId (Money.eur, Money.usd))
        andalso Money.idMember (mcDeps, Money.VolSurfaceId "EURUSD-VOL"));
      check ("Quanto EquityBasketOption dependencies include FX vol surface",
        Money.idMember (qbDeps, Money.FxSpotId (Money.eur, Money.usd))
        andalso Money.idMember (qbDeps, Money.VolSurfaceId "EURUSD-VOL")
        andalso Money.idMember (qbDeps, Money.CorrelationMatrixId))
    end

  val tests =
    Test.describe "finance/instruments"
      [Test.it "metadata-and-dependencies" metadataAndDependencies,
       Test.it "cash-and-fx-lowering" cashAndFxLowering,
       Test.it "equity-and-basket-lowering" equityAndBasketLowering,
       Test.it "rates-credit-and-custom-lowering" ratesCreditAndCustomLowering,
       Test.it "portfolio-validation-and-legal-roundtrip" portfolioValidationAndLegalRoundTrip,
       Test.it "edge-cases-and-validation-rejections" edgeCasesAndValidationRejections,
       Test.it "audit-regressions" testAuditRegressions]
end

structure FinanceInstrumentsTestsMain =
  Main (struct val name = "finance/instruments" val tests = FinanceInstrumentsTests.tests end)
val () = FinanceInstrumentsTestsMain.main ()
