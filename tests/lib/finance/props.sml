(* libraries: test/unit random digest calendar math/float math/stats tensor finance *)
(* Deterministic QuickCheck-style randomized property laws for lib/finance
   (docs/plans/lib/finance.md, M11 & M12), driven by Random.gen:
     1. Money.bag Abelian group & linearity laws + Money.market_id_set
        canonical Boolean set-algebra laws.
     2. YieldCurve & CreditCurve positivity, monotonicity, telescoping forward
        discounts/survivals, and parallelShiftBps round-trip invariance.
     3. VolSurface Gatheral SVI & Hagan SABR (Black/Normal) ATM-mirror symmetry,
        Pricing.black76 <-> impliedVolBlack round-trip, and Black <-> Normal
        volatility conversion round-trip.
     4. Market Higham (2002) PSD correlation projection invariants (symmetry,
        unit diagonal, all eigenvalues >= -1e-10, ||L*L^T - Sigma||_inf < 1e-11),
        FX triangular & CIP consistency, and selective applyBump non-interference.
     5. Contract AST algebraic laws: simplify idempotence & Give(Give c),
        horizon/dependencies invariance under Give, validate determinism, and
        advance horizon-composition consistency.
     6. Pricing put-call parity across Black-Scholes, Garman-Kohlhagen,
        Black-76, Bachelier (including negative rates/strikes), and Heston
        Fourier, plus Pde1d American >= European & Knock-Out + Knock-In = Vanilla,
        and trade perspective antisymmetry.
     7. Xva & Legal laws: netting subadditivity, zero-IA collateralized EPE <=
        uncollateralized EPE, FullLinearXva sign & decomposition identities,
        and Risk.pricePortfolioCached exactness vs uncached Fair Value. *)
structure FinancePropsTests =
struct
  val check = Expect.that

  (* ---- Deterministic Random.gen PRNG Helpers ---- *)

  type rng = Random.gen ref

  fun makeRng (seed : Word64.word) : rng = ref (Random.fromSeed seed)

  fun randInt (r : rng, lo : int, hi : int) : int =
    if lo >= hi then lo
    else
      let val (x, g') = Random.int (lo, hi) (!r)
      in r := g'; x end

  fun randUnit (r : rng) : real =
    let val (x, g') = Random.real (!r)
    in r := g'; x end

  fun randReal (r : rng, lo : real, hi : real) : real =
    lo + (hi - lo) * randUnit r

  fun randBool (r : rng) : bool =
    let val (b, g') = Random.bool (!r)
    in r := g'; b end

  fun pick (r : rng, xs : 'a list) : 'a =
    List.nth (xs, randInt (r, 0, List.length xs - 1))

  fun runCases (name : string, seed : Word64.word, n : int, prop : rng * int -> string option) : unit =
    let
      val r = makeRng seed
      fun loop i =
        if i >= n then check (name ^ " (" ^ Int.toString n ^ " cases)", true)
        else
          case prop (r, i) of
            NONE => loop (i + 1)
          | SOME msg => Expect.fail (name ^ " failed at case " ^ Int.toString i ^ ": " ^ msg)
    in
      loop 0
    end

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun relApprox (rel : real, absTol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= Real.max (absTol, rel * Real.max (Real.abs a, Real.abs b))

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun fmtReal (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.GEN (SOME 8)) x)

  (* ---- Property Group 1: Money.bag & Money.market_id_set Algebra ---- *)

  val testCurrencies : Money.currency list =
    [Money.usd, Money.eur, Money.gbp, Money.jpy, Money.chf, Money.cad]

  val marketIdUniverse : Money.market_id list = [
    Money.YieldCurveId "USD-SOFR",
    Money.YieldCurveId "EUR-ESTR",
    Money.FxSpotId (Money.eur, Money.usd),
    Money.FxSpotId (Money.gbp, Money.usd),
    Money.VolSurfaceId "SPX-VOL",
    Money.VolSurfaceId "EURUSD-VOL",
    Money.EquitySpotId "SPX",
    Money.DividendCurveId "SPX",
    Money.CreditCurveId "ACME-CORP",
    Money.CorrelationMatrixId
  ]

  fun bagsApproxEq (eps : real, a : Money.bag, b : Money.bag) : bool =
    List.all (fn c => approx (eps, Money.amountIn (a, c), Money.amountIn (b, c))) testCurrencies

  fun idSetsEq (a : Money.market_id_set, b : Money.market_id_set) : bool =
    let
      fun eqList ([], []) = true
        | eqList (x :: xs, y :: ys) = Money.compareMarketId (x, y) = EQUAL andalso eqList (xs, ys)
        | eqList _ = false
    in
      eqList (Money.idsToList a, Money.idsToList b)
    end

  fun diffIds (a : Money.market_id_set, b : Money.market_id_set) : Money.market_id_set =
    Money.idsFromList (List.filter (fn id => not (Money.idMember (b, id))) (Money.idsToList a))

  fun isStrictlySortedIds (xs : Money.market_id list) : bool =
    case xs of
      [] => true
    | [_] => true
    | x :: (rest as y :: _) => Money.compareMarketId (x, y) = LESS andalso isStrictlySortedIds rest

  fun lawMoneyAndMarketIdSet () =
    let
      fun fxRate (src : Money.currency, dst : Money.currency) : real =
        let
          fun toUsd c =
            if c = Money.usd then 1.0
            else if c = Money.eur then 1.10
            else if c = Money.gbp then 1.27
            else if c = Money.jpy then 1.0 / 150.0
            else if c = Money.chf then 1.13
            else if c = Money.cad then 0.74
            else 1.0
        in
          toUsd src / toUsd dst
        end
    in
      runCases ("money-bag-and-market-id-set-algebra", 0wxF1000001, 120, fn (r, _) =>
        let
          fun randBag () =
            let
              val k = randInt (r, 0, 8)
            in
              Money.fromAmounts (List.tabulate (k, fn _ =>
                Money.money (pick (r, testCurrencies), randReal (r, ~5000.0, 5000.0))))
            end
          val bA = randBag ()
          val bB = randBag ()
          val bC = randBag ()
          val sc = randReal (r, ~5.0, 5.0)
          val zeroSum = Money.addBag (bA, Money.negBag bA)
          val valAB = Money.valueIn fxRate Money.usd (Money.addBag (bA, bB))
          val valSum = Money.add (Money.valueIn fxRate Money.usd bA, Money.valueIn fxRate Money.usd bB)

          fun randIdSet () =
            let
              val k = randInt (r, 0, 10)
            in
              Money.idsFromList (List.tabulate (k, fn _ => pick (r, marketIdUniverse)))
            end
          val sA = randIdSet ()
          val sB = randIdSet ()
          val sC = randIdSet ()
          val uAB = Money.unionIds (sA, sB)
          val iAB = Money.intersectIds (sA, sB)
          val dAB = diffIds (sA, sB)
          val memberOk =
            List.all (fn id =>
              Money.idMember (sA, id) = List.exists (fn x => Money.compareMarketId (x, id) = EQUAL) (Money.idsToList sA))
              marketIdUniverse
        in
          if not (bagsApproxEq (1.0e~10, Money.addBag (bA, Money.emptyBag), bA)) then
            SOME "bag identity failed"
          else if not (bagsApproxEq (1.0e~10, Money.addBag (bA, bB), Money.addBag (bB, bA))) then
            SOME "bag commutativity failed"
          else if not (bagsApproxEq (1.0e~9, Money.addBag (Money.addBag (bA, bB), bC),
                                     Money.addBag (bA, Money.addBag (bB, bC)))) then
            SOME "bag associativity failed"
          else if not (bagsApproxEq (1.0e~10, zeroSum, Money.emptyBag))
                  orelse not (List.null (Money.toAmounts zeroSum)) then
            SOME "bag additive inverse failed"
          else if not (bagsApproxEq (1.0e~10, Money.subBag (bA, bB), Money.addBag (bA, Money.negBag bB))) then
            SOME "bag subBag law failed"
          else if not (bagsApproxEq (1.0e~9, Money.scaleBag (sc, Money.addBag (bA, bB)),
                                     Money.addBag (Money.scaleBag (sc, bA), Money.scaleBag (sc, bB)))) then
            SOME "bag scale distributivity failed"
          else if not (approx (1.0e~9, #amount valAB, #amount valSum)) then
            SOME "bag valueIn linearity failed"
          else if not (isStrictlySortedIds (Money.idsToList sA)
                       andalso isStrictlySortedIds (Money.idsToList uAB)
                       andalso isStrictlySortedIds (Money.idsToList iAB)) then
            SOME "market_id_set canonical ordering violated"
          else if not memberOk then
            SOME "market_id_set idMember disagrees with idsToList"
          else if not (idSetsEq (Money.unionIds (sA, sA), sA) andalso idSetsEq (Money.intersectIds (sA, sA), sA)) then
            SOME "market_id_set idempotence failed"
          else if not (idSetsEq (uAB, Money.unionIds (sB, sA)) andalso idSetsEq (iAB, Money.intersectIds (sB, sA))) then
            SOME "market_id_set commutativity failed"
          else if not (idSetsEq (Money.unionIds (uAB, sC), Money.unionIds (sA, Money.unionIds (sB, sC)))) then
            SOME "market_id_set union associativity failed"
          else if not (idSetsEq (Money.intersectIds (iAB, sC), Money.intersectIds (sA, Money.intersectIds (sB, sC)))) then
            SOME "market_id_set intersect associativity failed"
          else if not (idSetsEq (Money.intersectIds (sA, Money.unionIds (sB, sC)),
                                 Money.unionIds (iAB, Money.intersectIds (sA, sC)))) then
            SOME "market_id_set distributivity failed"
          else if Money.disjointIds (sA, sB) <> List.null (Money.idsToList iAB) then
            SOME "market_id_set disjointIds law failed"
          else if not (idSetsEq (Money.unionIds (dAB, iAB), sA) andalso Money.disjointIds (dAB, sB)) then
            SOME "market_id_set difference partition law failed"
          else NONE
        end)
    end

  (* ---- Property Group 2: YieldCurve & CreditCurve Monotonicity & Telescoping ---- *)

  fun lawYieldAndCreditCurves () =
    let
      val asOf = ymd (2026, 1, 5)
      val dc = BusinessCalendar.Act365Fixed
      val interps = [
        YieldCurve.LogLinearDiscount,
        YieldCurve.MonotonePchipZero,
        YieldCurve.LogCubicDiscount
      ]
    in
      runCases ("yield-curve-and-credit-curve-laws", 0wxF1000002, 40, fn (r, _) =>
        let
          val interpKind = pick (r, interps)
          val g1 = randInt (r, 60, 200)
          val g2 = g1 + randInt (r, 120, 365)
          val g3 = g2 + randInt (r, 250, 730)
          val g4 = g3 + randInt (r, 365, 1095)
          val g5 = g4 + randInt (r, 365, 1825)
          val ds = [g1, g2, g3, g4, g5]
          val pillars = Vector.fromList (List.map (fn off =>
            (CivilDate.addDays (asOf, off), randReal (r, 0.005, 0.085))) ds)
          val yc = YieldCurve.fromZeroRates {
            id = "PROP-YC", currency = Money.usd, asOf = asOf, dayCount = dc,
            compounding = YieldCurve.Continuous, interp = interpKind, pillars = pillars
          }
          val o1 = randInt (r, 0, g2)
          val o2 = o1 + randInt (r, 1, g4 - o1)
          val o3 = o2 + randInt (r, 1, g5 + 365 - o2)
          val d1 = CivilDate.addDays (asOf, o1)
          val d2 = CivilDate.addDays (asOf, o2)
          val d3 = CivilDate.addDays (asOf, o3)
          val fd12 = YieldCurve.forwardDiscount (yc, d1, d2)
          val fd23 = YieldCurve.forwardDiscount (yc, d2, d3)
          val fd13 = YieldCurve.forwardDiscount (yc, d1, d3)

          val shiftBps = randReal (r, ~150.0, 150.0)
          val ycUp = YieldCurve.parallelShiftBps (yc, shiftBps)
          val ycRt = YieldCurve.parallelShiftBps (ycUp, ~shiftBps)
          val probeTs = [0.0, 0.25, 0.75, 1.5, 3.0, 6.5, 12.0]
          val posAndRtOk =
            approx (1.0e~14, YieldCurve.discountAtTime (yc, 0.0), 1.0)
            andalso List.all (fn t =>
              let
                val df = YieldCurve.discountAtTime (yc, t)
                val z0 = YieldCurve.zeroRateAtTime (yc, t)
                val zUp = YieldCurve.zeroRateAtTime (ycUp, t)
                val zRt = YieldCurve.zeroRateAtTime (ycRt, t)
                val dfRt = YieldCurve.discountAtTime (ycRt, t)
              in
                df > 0.0 andalso Real.isFinite df
                andalso approx (1.0e~11, zUp - z0, shiftBps * 1.0e~4)
                andalso approx (1.0e~11, zRt, z0)
                andalso approx (1.0e~11, dfRt, df)
              end) probeTs

          (* CreditCurve piecewise hazard laws *)
          val recov = randReal (r, 0.0, 0.80)
          val hKnots = Vector.fromList (List.map (fn off =>
            (CivilDate.addDays (asOf, off), randReal (r, 0.001, 0.15))) ds)
          val cc = CreditCurve.fromPiecewiseHazard {
            entityId = "PROP-CR", currency = Money.usd, asOf = asOf,
            recoveryRate = recov, dayCount = dc, knots = hKnots
          }
          val s0 = CreditCurve.survivalAtTime (cc, 0.0)
          val tA = randReal (r, 0.0, 2.0)
          val tB = tA + randReal (r, 0.0, 4.0)
          val tC = tB + randReal (r, 0.0, 6.0)
          val sA = CreditCurve.survivalAtTime (cc, tA)
          val sB = CreditCurve.survivalAtTime (cc, tB)
          val sC = CreditCurve.survivalAtTime (cc, tC)
          val fs12 = CreditCurve.forwardSurvival (cc, d1, d2)
          val fs23 = CreditCurve.forwardSurvival (cc, d2, d3)
          val fs13 = CreditCurve.forwardSurvival (cc, d1, d3)
          val ccUp = CreditCurve.shiftHazardBps (cc, randReal (r, 1.0, 100.0))
        in
          if not posAndRtOk then SOME "YieldCurve positivity or parallelShiftBps round-trip failed"
          else if not (approx (1.0e~12, fd12 * fd23, fd13)) then SOME "YieldCurve forwardDiscount telescoping failed"
          else if not (approx (1.0e~14, s0, 1.0)) then SOME "CreditCurve S(0) <> 1"
          else if not (sA > 0.0 andalso sA <= 1.0 andalso sB > 0.0 andalso sC > 0.0
                       andalso sA >= sB - 1.0e~14 andalso sB >= sC - 1.0e~14) then
            SOME "CreditCurve survival monotonicity or bounds violated"
          else if not (approx (1.0e~12, fs12 * fs23, fs13)) then
            SOME "CreditCurve forwardSurvival telescoping failed"
          else if not (approx (1.0e~14, CreditCurve.defaultProb (cc, d2) + CreditCurve.survival (cc, d2), 1.0)) then
            SOME "CreditCurve PD + S <> 1"
          else if CreditCurve.survival (ccUp, d3) > CreditCurve.survival (cc, d3) + 1.0e~14 then
            SOME "CreditCurve positive hazard shift increased survival"
          else NONE
        end)
    end

  (* ---- Property Group 3: VolSurface Symmetry & Implied-Vol Round-Trips ---- *)

  fun lawVolSurfaceAndImpliedVol () =
    let
      val asOf = ymd (2026, 1, 5)
      val dc = BusinessCalendar.Act365Fixed
    in
      runCases ("vol-surface-symmetry-and-implied-vol-roundtrips", 0wxF1000003, 40, fn (r, _) =>
        let
          (* SVI rho=0, m=0 symmetry *)
          val sviP : VolSurface.svi_params = {
            a = randReal (r, 0.005, 0.08),
            b = randReal (r, 0.01, 0.25),
            rho = 0.0,
            m = 0.0,
            sigma = randReal (r, 0.05, 0.40)
          }
          val kLog = randReal (r, 0.01, 0.60)
          val wPos = VolSurface.sviTotalVariance sviP kLog
          val wNeg = VolSurface.sviTotalVariance sviP (~kLog)

          (* SABR Black beta=1, rho=0 symmetry around forward in log-moneyness *)
          val fEq = randReal (r, 20.0, 250.0)
          val tExp = randReal (r, 0.25, 3.0)
          val sabrB : VolSurface.sabr_params = {
            alpha = randReal (r, 0.08, 0.45),
            beta = 1.0,
            rho = 0.0,
            nu = randReal (r, 0.05, 0.70)
          }
          val kSmall = randReal (r, 0.02, 0.30)
          val sbUp = VolSurface.sabrImpliedVolBlack sabrB {forward = fEq, strike = fEq * Math.exp kSmall, expiry = tExp}
          val sbDn = VolSurface.sabrImpliedVolBlack sabrB {forward = fEq, strike = fEq * Math.exp (~kSmall), expiry = tExp}

          (* SABR Normal beta=0, rho=0 symmetry around forward (including negative rates!) *)
          val fRate = randReal (r, ~0.02, 0.08)
          val dkRate = randReal (r, 0.001, 0.025)
          val sabrN : VolSurface.sabr_params = {
            alpha = randReal (r, 0.003, 0.015),
            beta = 0.0,
            rho = 0.0,
            nu = randReal (r, 0.05, 0.60)
          }
          val snUp = VolSurface.sabrImpliedVolNormal sabrN {forward = fRate, strike = fRate + dkRate, expiry = tExp}
          val snDn = VolSurface.sabrImpliedVolNormal sabrN {forward = fRate, strike = fRate - dkRate, expiry = tExp}

          (* Pricing.black76 <-> impliedVolBlack round-trip *)
          val kind = if randBool r then Instrument.Call else Instrument.Put
          val kOpt = fEq * Math.exp (randReal (r, ~0.25, 0.25))
          val df = randReal (r, 0.75, 1.0)
          val trueVol = randReal (r, 0.08, 0.75)
          val px = #price (Pricing.black76 {
            optionKind = kind, forward = fEq, strike = kOpt,
            discountFactor = df, vol = trueVol, expiry = tExp
          })
          val recVol = Pricing.impliedVolBlack {
            optionKind = kind, forward = fEq, strike = kOpt,
            discountFactor = df, expiry = tExp, targetPrice = px
          }
          val pxBack = #price (Pricing.black76 {
            optionKind = kind, forward = fEq, strike = kOpt,
            discountFactor = df, vol = recVol, expiry = tExp
          })

          (* Black <-> Normal volatility conversion round-trip *)
          val fb = VolSurface.flatBlack {id = "RT-B", asOf = asOf, dayCount = dc, vol = trueVol}
          val nVol = VolSurface.impliedVolNormal fb {expiry = tExp, forward = fEq, strike = kOpt}
          val fnSurf = VolSurface.flatNormal {id = "RT-N", asOf = asOf, dayCount = dc, normalVol = nVol}
          val bVolBack = VolSurface.impliedVolBlack fnSurf {expiry = tExp, forward = fEq, strike = kOpt}
        in
          if not (approx (1.0e~13, wPos, wNeg)) then
            SOME ("SVI rho=0, m=0 symmetry violated: " ^ fmtReal wPos ^ " vs " ^ fmtReal wNeg)
          else if not (approx (1.0e~12, sbUp, sbDn)) then
            SOME ("SABR Black beta=1, rho=0 symmetry violated: " ^ fmtReal sbUp ^ " vs " ^ fmtReal sbDn)
          else if not (approx (1.0e~12, snUp, snDn)) then
            SOME ("SABR Normal beta=0, rho=0 symmetry violated: " ^ fmtReal snUp ^ " vs " ^ fmtReal snDn)
          else if not (approx (1.0e~9, recVol, trueVol) andalso approx (1.0e~9, pxBack, px)) then
            SOME ("black76 <-> impliedVolBlack round-trip failed: got=" ^ fmtReal recVol ^ " exp=" ^ fmtReal trueVol)
          else if not (approx (1.0e~8, bVolBack, trueVol)) then
            SOME ("Black <-> Normal vol conversion round-trip failed: got=" ^ fmtReal bVolBack ^ " exp=" ^ fmtReal trueVol)
          else NONE
        end)
    end

  (* ---- Property Group 4: Higham PSD Projection, FX Consistency & Selective Bumps ---- *)

  fun minSymEigenvalue (m : Tensor.f64) : real =
    let
      val n = Tensor.dim (m, 0)
      val a : real Array.array = Array.tabulate (n * n, fn idx =>
        Tensor.get (m, [idx div n, idx mod n]))
      fun get (i, j) = Array.sub (a, i * n + j)
      fun set (i, j, v) = Array.update (a, i * n + j, v)
      fun sweep iter =
        if iter >= 40 then ()
        else
          let
            val maxOff = ref 0.0
            fun doPairs (p, q) =
              if p >= n - 1 then ()
              else if q >= n then doPairs (p + 1, p + 2)
              else
                let
                  val apq = get (p, q)
                  val () = if Real.abs apq > !maxOff then maxOff := Real.abs apq else ()
                in
                  if Real.abs apq > 1.0e~14 then
                    let
                      val app = get (p, p)
                      val aqq = get (q, q)
                      val tau = (aqq - app) / (2.0 * apq)
                      val t =
                        if tau >= 0.0 then 1.0 / (tau + Math.sqrt (1.0 + tau * tau))
                        else ~1.0 / (~tau + Math.sqrt (1.0 + tau * tau))
                      val c = 1.0 / Math.sqrt (1.0 + t * t)
                      val s = t * c
                      fun updRow k =
                        if k >= n then ()
                        else if k = p orelse k = q then updRow (k + 1)
                        else
                          let
                            val akp = get (k, p)
                            val akq = get (k, q)
                            val np = c * akp - s * akq
                            val nq = s * akp + c * akq
                          in
                            set (k, p, np); set (p, k, np);
                            set (k, q, nq); set (q, k, nq);
                            updRow (k + 1)
                          end
                    in
                      updRow 0;
                      set (p, p, app - t * apq);
                      set (q, q, aqq + t * apq);
                      set (p, q, 0.0);
                      set (q, p, 0.0);
                      doPairs (p, q + 1)
                    end
                  else doPairs (p, q + 1)
                end
          in
            doPairs (0, 1);
            if !maxOff <= 1.0e~13 then () else sweep (iter + 1)
          end
      val () = sweep 0
      fun findMin (i, best) =
        if i >= n then best else findMin (i + 1, Real.min (best, get (i, i)))
    in
      if n = 0 then 0.0 else findMin (1, get (0, 0))
    end

  fun maxAbsDiffMat (a : Tensor.f64, b : Tensor.f64) : real =
    let
      val r = Tensor.dim (a, 0)
      val c = Tensor.dim (a, 1)
      fun go (i, j, best) =
        if i >= r then best
        else if j >= c then go (i + 1, 0, best)
        else go (i, j + 1, Real.max (best, Real.abs (Tensor.get (a, [i, j]) - Tensor.get (b, [i, j]))))
    in
      go (0, 0, 0.0)
    end

  fun lawMarketHighamFxAndBumps () =
    let
      val asOf = ymd (2026, 1, 5)
      val dc = BusinessCalendar.Act365Fixed
      val {market = stdMkt, fixings = stdFix, ...} =
        SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w20260404)
      val trackedIds = [
        Money.YieldCurveId "USD-SOFR",
        Money.YieldCurveId "USD-LIBOR3M",
        Money.YieldCurveId "EUR-ESTR",
        Money.YieldCurveId "EUR-EURIBOR6M",
        Money.YieldCurveId "GBP-SONIA",
        Money.YieldCurveId "JPY-TONA",
        Money.FxSpotId (Money.eur, Money.usd),
        Money.FxSpotId (Money.gbp, Money.usd),
        Money.FxSpotId (Money.usd, Money.jpy),
        Money.EquitySpotId "AAPL",
        Money.EquitySpotId "SPX",
        Money.VolSurfaceId "AAPL-VOL",
        Money.VolSurfaceId "EURUSD-VOL",
        Money.CreditCurveId "ACME-CORP",
        Money.CreditCurveId "EURO-FIN"
      ]
      val baseFps = List.map (fn id => (id, Market.componentFingerprint (stdMkt, id))) trackedIds
      val bumpPool : (Money.risk_factor_key * Market.bump_value) list = [
        (Money.RatePillar {curveId = "USD-SOFR", tenor = "5Y"}, Market.ShiftAbsolute 1.0e~4),
        (Money.RatePillar {curveId = "EUR-ESTR", tenor = "3Y"}, Market.ShiftAbsolute 1.0e~4),
        (Money.RatePillar {curveId = "GBP-SONIA", tenor = "2Y"}, Market.ShiftAbsolute 1.0e~4),
        (Money.FxSpotFactor {base = Money.eur, quote = Money.usd}, Market.ShiftRelative 0.01),
        (Money.EquitySpotFactor {ticker = "AAPL"}, Market.ShiftRelative 0.01),
        (Money.CreditPillar {entityId = "ACME-CORP", tenor = "5Y"}, Market.ShiftAbsolute 5.0e~4),
        (Money.CreditPillar {entityId = "EURO-FIN", tenor = "3Y"}, Market.ShiftAbsolute 5.0e~4)
      ]
      val fixProbeDate = ymd (2025, 12, 15)
      val baseFixOpt = Market.lookupFixing (stdFix, "USD-SOFR", fixProbeDate)
    in
      runCases ("market-higham-psd-fx-triangular-and-selective-bumps", 0wxF1000004, 15, fn (r, _) =>
        let
          (* 1. Corrupted random symmetric n x n matrix -> Higham projection *)
          val n = randInt (r, 3, 5)
          val factors = Vector.tabulate (n, fn i => "F" ^ Int.toString i)
          val rawArr : real Array.array = Array.array (n * n, 0.0)
          fun fillMat (i, j) =
            if i >= n then ()
            else if j >= n then fillMat (i + 1, i + 1)
            else if i = j then (Array.update (rawArr, i * n + i, 1.0); fillMat (i, j + 1))
            else
              let val v = randReal (r, ~0.98, 0.98)
              in
                Array.update (rawArr, i * n + j, v);
                Array.update (rawArr, j * n + i, v);
                fillMat (i, j + 1)
              end
          val () = fillMat (0, 0)
          val rawMat = Tensor.tabulate TensorDtype.f64 ([n, n], fn [i, j] => Array.sub (rawArr, i * n + j) | _ => 0.0)
          val cm = Market.nearestCorrelationMatrix {maxIters = 300, tol = 1.0e~12} (factors, rawMat)
          val sigMat = Market.correlationMatrix cm
          val lMat = Market.choleskyFactor cm
          val reconErr = maxAbsDiffMat (Blas.matmul (lMat, Tensor.transpose lMat), sigMat)
          val minEig = minSymEigenvalue sigMat
          fun checkSymUnit (i, j) =
            if i >= n then true
            else if j >= n then checkSymUnit (i + 1, 0)
            else
              let val aij = Tensor.get (sigMat, [i, j])
              in
                if i = j then approx (1.0e~13, aij, 1.0) andalso checkSymUnit (i, j + 1)
                else approx (1.0e~13, aij, Tensor.get (sigMat, [j, i]))
                     andalso aij >= ~1.0 - 1.0e~13 andalso aij <= 1.0 + 1.0e~13
                     andalso checkSymUnit (i, j + 1)
              end
          val validStrict =
            ((ignore (Market.correlationFromMatrix (factors, sigMat)); true)
             handle Money.FinanceError _ => false)

          (* 2. FX triangular consistency & CIP forward parity *)
          val sEurUsd = randReal (r, 0.85, 1.35)
          val sGbpUsd = randReal (r, 1.05, 1.55)
          val sUsdJpy = randReal (r, 100.0, 170.0)
          val rUsd = randReal (r, 0.01, 0.06)
          val rEur = randReal (r, ~0.005, 0.05)
          val rGbp = randReal (r, 0.01, 0.06)
          val rJpy = randReal (r, ~0.005, 0.03)
          val m0 = Market.empty asOf
          val m1 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (m0,
            YieldCurve.flat {id = "USD", currency = Money.usd, asOf = asOf, continuousRate = rUsd, dayCount = dc}), Money.usd, "USD")
          val m2 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (m1,
            YieldCurve.flat {id = "EUR", currency = Money.eur, asOf = asOf, continuousRate = rEur, dayCount = dc}), Money.eur, "EUR")
          val m3 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (m2,
            YieldCurve.flat {id = "GBP", currency = Money.gbp, asOf = asOf, continuousRate = rGbp, dayCount = dc}), Money.gbp, "GBP")
          val m4 = Market.withCurrencyDiscountCurve (Market.withYieldCurve (m3,
            YieldCurve.flat {id = "JPY", currency = Money.jpy, asOf = asOf, continuousRate = rJpy, dayCount = dc}), Money.jpy, "JPY")
          val mFx = Market.withFxSpot (Market.withFxSpot (Market.withFxSpot (m4,
            Money.eur, Money.usd, sEurUsd), Money.gbp, Money.usd, sGbpUsd), Money.usd, Money.jpy, sUsdJpy)
          val triLhs = Market.fxSpot (mFx, Money.eur, Money.gbp) * Market.fxSpot (mFx, Money.gbp, Money.jpy)
          val triRhs = Market.fxSpot (mFx, Money.eur, Money.jpy)
          val invProd = Market.fxSpot (mFx, Money.eur, Money.jpy) * Market.fxSpot (mFx, Money.jpy, Money.eur)
          val mat1y = CivilDate.addDays (asOf, 365)
          val fwdEurJpy = Market.fxForward (mFx, Money.eur, Money.jpy, mat1y)
          val cipExp = triRhs * Math.exp (~rEur) / Math.exp (~rJpy)

          (* 3. Selective applyBump non-interference *)
          val bumpPair = pick (r, bumpPool)
          val (bumpedMkt, dirtyIds) = Market.applyBump (stdMkt, bumpPair)
          val untouchedOk =
            List.all (fn (id, fp0) =>
              if Money.idMember (dirtyIds, id) then true
              else Market.componentFingerprint (bumpedMkt, id) = fp0) baseFps
          val fixUnchanged =
            case (Market.lookupFixing (stdFix, "USD-SOFR", fixProbeDate), baseFixOpt) of
              (NONE, NONE) => true
            | (SOME a, SOME b) => Real.== (a, b)
            | _ => false
        in
          if not (checkSymUnit (0, 0)) then SOME "Higham matrix symmetry/unit-diag/bounds violated"
          else if minEig < ~1.0e~10 then SOME ("Higham min eigenvalue < -1e-10: " ^ fmtReal minEig)
          else if reconErr >= 1.0e~11 then SOME ("Cholesky ||L*L^T - Sigma||_inf >= 1e-11: " ^ fmtReal reconErr)
          else if not validStrict then SOME "Higham matrix failed correlationFromMatrix validation"
          else if not (relApprox (1.0e~12, 1.0e~12, triLhs, triRhs)) then SOME "FX triangular consistency failed"
          else if not (approx (1.0e~12, invProd, 1.0)) then SOME "FX inverse spot consistency failed"
          else if not (relApprox (1.0e~12, 1.0e~12, fwdEurJpy, cipExp)) then SOME "FX forward CIP parity failed"
          else if not untouchedOk then SOME "applyBump mutated fingerprint of an untouched market component"
          else if not fixUnchanged then SOME "applyBump affected immutable fixings"
          else NONE
        end)
    end

  (* ---- Property Group 5: Contract Algebraic Laws & Advance Composition ---- *)

  fun contractEq (a : Contract.t, b : Contract.t) : bool =
    case (a, b) of
      (Contract.Zero, Contract.Zero) => true
    | (Contract.One c1, Contract.One c2) => c1 = c2
    | (Contract.Give x1, Contract.Give x2) => contractEq (x1, x2)
    | (Contract.Scale (Contract.Const k1, x1), Contract.Scale (Contract.Const k2, x2)) =>
        approx (1.0e~12, k1, k2) andalso contractEq (x1, x2)
    | (Contract.And (x1, y1), Contract.And (x2, y2)) => contractEq (x1, x2) andalso contractEq (y1, y2)
    | (Contract.When (Contract.AtDate d1, x1), Contract.When (Contract.AtDate d2, x2)) =>
        d1 = d2 andalso contractEq (x1, x2)
    | _ => false

  fun lawContractAlgebra () =
    let
      val d0 = ymd (2026, 1, 5)
      val d1 = ymd (2026, 4, 5)
      val d2 = ymd (2026, 7, 5)
      val d3 = ymd (2026, 10, 5)
      val dates = [d1, d2, d3]
      val ccys = [Money.usd, Money.eur, Money.gbp]
      fun evalObs (_ : CivilDate.t, o1 : Contract.obs) : real =
        case o1 of
          Contract.Const x => x
        | Contract.EquitySpotObs "AAPL" => 210.0
        | Contract.FxRateObs (b, q) => if b = q then 1.0 else 1.10
        | Contract.AddObs (a, b) => evalObs (d0, a) + evalObs (d0, b)
        | Contract.SubObs (a, b) => evalObs (d0, a) - evalObs (d0, b)
        | Contract.MulObs (a, b) => evalObs (d0, a) * evalObs (d0, b)
        | Contract.NegObs a => ~(evalObs (d0, a))
        | _ => 1.0
      fun evalCond (_ : CivilDate.t, cd : Contract.cond) : bool =
        case cd of
          Contract.TrueCond => true
        | Contract.FalseCond => false
        | Contract.NotCond p => not (evalCond (d0, p))
        | _ => true
      fun advanceStep (fromD, toD, c) =
        Contract.advance {
          fromDate = fromD,
          toDate = toD,
          evalObsAt = evalObs,
          evalCondAt = evalCond,
          chooseOr = fn _ => true
        } c
    in
      runCases ("contract-algebra-simplify-and-advance-composition", 0wxF1000005, 60, fn (r, _) =>
        let
          fun randContract (depthLeft : int) : Contract.t =
            if depthLeft <= 0 then
              if randBool r then
                Contract.cashflow (pick (r, dates), pick (r, ccys), randReal (r, ~500.0, 500.0))
              else
                Contract.When (Contract.AtDate (pick (r, dates)),
                  Contract.Scale (Contract.Const (randReal (r, ~200.0, 200.0)), Contract.One (pick (r, ccys))))
            else
              case randInt (r, 0, 4) of
                0 => Contract.Zero
              | 1 => Contract.Give (randContract (depthLeft - 1))
              | 2 => Contract.Scale (Contract.Const (randReal (r, ~3.0, 3.0)), randContract (depthLeft - 1))
              | 3 => Contract.And (randContract (depthLeft - 1), randContract (depthLeft - 1))
              | _ => Contract.cashflow (pick (r, dates), pick (r, ccys), randReal (r, ~500.0, 500.0))

          val c = randContract 3
          val () = Contract.validate c
          val sc = Contract.simplify c
          val () = Contract.validate sc
          val ssc = Contract.simplify sc
          val gg = Contract.simplify (Contract.Give (Contract.Give c))

          (* Horizon & dependencies invariant under Give *)
          val hOk = Contract.horizon (Contract.Give c) = Contract.horizon c
          val depsOk = idSetsEq (Contract.dependencies (Contract.Give c), Contract.dependencies c)
          val ccysOk = Contract.currencies (Contract.Give c) = Contract.currencies c

          (* Two-step advance (d0->d1 then d1->d3) equals one-step advance (d0->d3) *)
          val (bag1, res1) = advanceStep (d0, d1, c)
          val (bag2, res2) = advanceStep (d1, d3, res1)
          val bagTwoStep = Money.addBag (bag1, bag2)
          val (bagOneStep, resOne) = advanceStep (d0, d3, c)
        in
          if not (contractEq (sc, ssc)) then SOME "simplify not idempotent"
          else if not (contractEq (gg, sc)) then SOME "simplify(Give(Give c)) <> simplify c"
          else if not hOk then SOME "horizon not invariant under Give"
          else if not depsOk then SOME "dependencies not invariant under Give"
          else if not ccysOk then SOME "currencies not invariant under Give"
          else if not (bagsApproxEq (1.0e~8, bagTwoStep, bagOneStep)) then
            SOME "advance composition cashflow bag mismatch"
          else if not (contractEq (Contract.simplify res2, Contract.simplify resOne)) then
            SOME "advance composition residual contract mismatch"
          else NONE
        end)
    end

  (* ---- Property Group 6: Pricing Put-Call Parity, Heston, Pde1d & Trade Antisymmetry ---- *)

  fun lawPricingParitiesAndPde () =
    let
      val asOf = ymd (2026, 1, 5)
      val d1y = ymd (2027, 1, 5)
      val dc = BusinessCalendar.Act365Fixed
    in
      (* 6a. Analytical put-call parity across BSM, GK, Black-76, Bachelier (incl. negative rates/strikes) *)
      runCases ("pricing-analytical-put-call-parity", 0wxF1000006, 60, fn (r, _) =>
        let
          val s = randReal (r, 20.0, 300.0)
          val k = s * Math.exp (randReal (r, ~0.40, 0.40))
          val rate = randReal (r, ~0.01, 0.08)
          val q = randReal (r, ~0.01, 0.05)
          val vol = randReal (r, 0.05, 0.80)
          val t = randReal (r, 0.10, 5.0)
          val bsmC = Pricing.blackScholes {optionKind = Instrument.Call, spot = s, strike = k, rate = rate, divYield = q, vol = vol, expiry = t}
          val bsmP = Pricing.blackScholes {optionKind = Instrument.Put, spot = s, strike = k, rate = rate, divYield = q, vol = vol, expiry = t}
          val bsmParity = s * Math.exp (~q * t) - k * Math.exp (~rate * t)

          val gkC = Pricing.garmanKohlhagen {optionKind = Instrument.Call, spot = s, strike = k, domRate = rate, forRate = q, vol = vol, expiry = t}
          val gkP = Pricing.garmanKohlhagen {optionKind = Instrument.Put, spot = s, strike = k, domRate = rate, forRate = q, vol = vol, expiry = t}

          val df = Math.exp (~rate * t)
          val fwd = s * Math.exp ((rate - q) * t)
          val b76C = Pricing.black76 {optionKind = Instrument.Call, forward = fwd, strike = k, discountFactor = df, vol = vol, expiry = t}
          val b76P = Pricing.black76 {optionKind = Instrument.Put, forward = fwd, strike = k, discountFactor = df, vol = vol, expiry = t}

          (* Bachelier explicitly sampling negative forwards and negative strikes *)
          val nFwd = randReal (r, ~0.03, 0.08)
          val nStrk = randReal (r, ~0.03, 0.08)
          val nVol = randReal (r, 0.002, 0.025)
          val bachC = Pricing.bachelier {optionKind = Instrument.Call, forward = nFwd, strike = nStrk, discountFactor = df, normalVol = nVol, expiry = t}
          val bachP = Pricing.bachelier {optionKind = Instrument.Put, forward = nFwd, strike = nStrk, discountFactor = df, normalVol = nVol, expiry = t}
        in
          if not (relApprox (1.0e~11, 1.0e~11, #price bsmC - #price bsmP, bsmParity)) then
            SOME "BSM put-call parity failed"
          else if not (relApprox (1.0e~11, 1.0e~11, #price gkC - #price gkP, bsmParity)) then
            SOME "Garman-Kohlhagen put-call parity failed"
          else if not (relApprox (1.0e~11, 1.0e~11, #price b76C - #price b76P, df * (fwd - k))) then
            SOME "Black-76 put-call parity failed"
          else if not (approx (1.0e~12, #price bachC - #price bachP, df * (nFwd - nStrk))) then
            SOME "Bachelier put-call parity failed"
          else if #price bsmC < ~1.0e~12 orelse #price bsmP < ~1.0e~12
                  orelse #price bachC < ~1.0e~12 orelse #price bachP < ~1.0e~12 then
            SOME "negative option price"
          else NONE
        end);

      (* 6b. Heston Fourier randomized put-call parity & intrinsic lower bound *)
      runCases ("pricing-heston-fourier-put-call-parity", 0wxF1000016, 8, fn (r, _) =>
        let
          val s = randReal (r, 60.0, 160.0)
          val k = s * Math.exp (randReal (r, ~0.25, 0.25))
          val rate = randReal (r, 0.01, 0.06)
          val q = randReal (r, 0.0, 0.03)
          val t = randReal (r, 0.25, 3.0)
          val hp : Pricing.heston_params = {
            v0 = randReal (r, 0.02, 0.08),
            kappa = randReal (r, 0.6, 3.0),
            theta = randReal (r, 0.02, 0.08),
            xi = randReal (r, 0.10, 0.65),
            rho = randReal (r, ~0.80, 0.40)
          }
          val hc = Pricing.hestonEuropean hp {optionKind = Instrument.Call, spot = s, strike = k, rate = rate, divYield = q, expiry = t}
          val hpVal = Pricing.hestonEuropean hp {optionKind = Instrument.Put, spot = s, strike = k, rate = rate, divYield = q, expiry = t}
          val rhs = s * Math.exp (~q * t) - k * Math.exp (~rate * t)
          val intrC = Real.max (0.0, rhs)
        in
          if not (relApprox (1.0e~9, 1.0e~9, hc - hpVal, rhs)) then
            SOME ("Heston put-call parity failed: diff=" ^ fmtReal (hc - hpVal - rhs))
          else if hc < intrC - 1.0e~7 then
            SOME "Heston call below intrinsic value"
          else NONE
        end);

      (* 6c. Pde1d American >= European, Knock-Out + Knock-In = Vanilla, and trade antisymmetry *)
      runCases ("pricing-pde1d-american-and-barrier-in-out-parity", 0wxF1000026, 4, fn (r, _) =>
        let
          val s = randReal (r, 85.0, 115.0)
          val k = randReal (r, 90.0, 110.0)
          val rate = randReal (r, 0.02, 0.07)
          val vol = randReal (r, 0.15, 0.35)
          val downBar = s * randReal (r, 0.72, 0.88)
          val m0 = Market.empty asOf
          val yc = YieldCurve.flat {id = "USD-OIS", currency = Money.usd, asOf = asOf, continuousRate = rate, dayCount = dc}
          val surf = VolSurface.flatBlack {id = "EQ-VOL", asOf = asOf, dayCount = dc, vol = vol}
          val m = Market.withEquity (
            Market.withVolSurface (
              Market.withCurrencyDiscountCurve (Market.withYieldCurve (m0, yc), Money.usd, "USD-OIS"),
              surf),
            {ticker = "EQ", currency = Money.usd, spot = s, dividendYield = 0.0,
             discreteDividends = [], discountCurveId = "USD-OIS", volSurfaceId = "EQ-VOL"})
          val env = {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd}
          val pdeCfg : Pricing.pde_config = {spaceNodes = 100, timeSteps = 50, rannacherSteps = 4, stdDevs = 5.5}
          val meth = Pricing.Pde1d pdeCfg
          fun mkOpt (kp, ex, bar) = Instrument.EquityOption {
            ticker = "EQ", optionKind = kp, exercise = ex, barrier = bar, asian = NONE,
            contracts = 1.0, strike = k, expiryDate = d1y, settlementDate = d1y
          }
          val euroP = #amount (#npv (Pricing.priceInstrument meth env (mkOpt (Instrument.Put, Instrument.EuropeanExercise, NONE))))
          val amerP = #amount (#npv (Pricing.priceInstrument meth env (mkOpt (Instrument.Put, Instrument.AmericanExercise {gridSteps = 20}, NONE))))
          val euroC = #amount (#npv (Pricing.priceInstrument meth env (mkOpt (Instrument.Call, Instrument.EuropeanExercise, NONE))))
          val doc = #amount (#npv (Pricing.priceInstrument meth env (mkOpt (Instrument.Call, Instrument.EuropeanExercise,
            SOME {kind = Instrument.DownAndOut, level = downBar, rebate = 0.0, observationDates = NONE}))))
          val dic = #amount (#npv (Pricing.priceInstrument meth env (mkOpt (Instrument.Call, Instrument.EuropeanExercise,
            SOME {kind = Instrument.DownAndIn, level = downBar, rebate = 0.0, observationDates = NONE}))))

          val tr : Instrument.trade = {
            id = "TR-ANTISYM", instrument = mkOpt (Instrument.Call, Instrument.EuropeanExercise, NONE),
            ourParty = "BANK", counterparty = "CPTY", tradeDate = asOf,
            masterAgreementId = NONE, csaId = NONE, book = NONE
          }
          val pvA = #amount (#npv (Pricing.priceTrade Pricing.Analytical {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, perspective = "BANK"} tr))
          val pvB = #amount (#npv (Pricing.priceTrade Pricing.Analytical {market = m, fixings = Market.emptyFixings, reportingCurrency = Money.usd, perspective = "CPTY"} tr))
        in
          if amerP < euroP - 1.0e~4 then
            SOME ("American Put < European Put: amer=" ^ fmtReal amerP ^ " euro=" ^ fmtReal euroP)
          else if doc < ~1.0e~4 orelse dic < ~1.0e~4 then
            SOME "negative barrier option value"
          else if not (approx (1.0e~2, doc + dic, euroC)) then
            SOME ("Knock-Out + Knock-In <> Vanilla: " ^ fmtReal (doc + dic) ^ " vs " ^ fmtReal euroC)
          else if not (approx (1.0e~11, pvA + pvB, 0.0)) then
            SOME "trade perspective antisymmetry failed"
          else NONE
        end)
    end

  (* ---- Property Group 7: XVA, Legal Netting/CSA & Risk Cache Laws ---- *)

  fun lawXvaLegalAndRiskCache () =
    let
      val asOf = ymd (2026, 1, 5)
      val d2y = ymd (2028, 1, 5)
      val d3y = ymd (2029, 1, 5)
      val eff = ymd (2020, 1, 1)
      val {market = baseMkt, fixings = baseFix, ...} =
        SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w20260707)

      fun makeSched (term, ten, cal) : BusinessCalendar.schedule_spec = {
        effective = asOf, termination = term, tenor = ten, calendar = cal,
        roll = BusinessCalendar.ModifiedFollowing, stub = BusinessCalendar.ShortFront,
        endOfMonth = false, maxPeriods = 100
      }

      val lbBase =
        let
          val b0 = Legal.emptyBook
          val b1 = Legal.withParty (b0, {
            id = "US", name = "Own Bank", creditCurveId = "RUNE-BANK",
            fundingSpreadPosBps = 45.0, fundingSpreadNegBps = 30.0, rating = SOME "AA"
          })
          val b2 = Legal.withParty (b1, {
            id = "ACME", name = "Acme Corp", creditCurveId = "ACME-CORP",
            fundingSpreadPosBps = 120.0, fundingSpreadNegBps = 90.0, rating = SOME "BBB"
          })
          val b3 = Legal.withMasterAgreement (b2, {
            id = "ISDA-NET", version = Legal.Isda2002,
            partyA = "US", partyB = "ACME",
            effectiveDate = eff, terminationDate = NONE,
            closeOutNettingEnforceable = true, eligibleProducts = NONE
          })
          val b4 = Legal.withMasterAgreement (b3, {
            id = "ISDA-UNNET", version = Legal.Isda1992,
            partyA = "US", partyB = "ACME",
            effectiveDate = eff, terminationDate = NONE,
            closeOutNettingEnforceable = false, eligibleProducts = NONE
          })
        in
          b4
        end
    in
      runCases ("xva-netting-csa-signs-and-risk-cache-laws", 0wxF1000007, 3, fn (r, idx) =>
        let
          val not1 = randReal (r, 3.0e6, 10.0e6)
          val not2 = randReal (r, 3.0e6, 10.0e6)
          val r1 = randReal (r, 0.032, 0.052)
          val r2 = randReal (r, 0.032, 0.052)
          val fxK = randReal (r, 1.02, 1.18)
          val fxNot = randReal (r, 2.0e6, 6.0e6)

          val sw1 = Instrument.InterestRateSwap {
            currency = Money.usd, side = Instrument.PayFixed, notional = not1,
            notionalSchedule = NONE, fixedRate = r1,
            fixedSchedule = makeSched (d3y, BusinessCalendar.TenorMonths 6, BusinessCalendar.usFederal),
            fixedDayCount = BusinessCalendar.Thirty360Us,
            floatSchedule = makeSched (d3y, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal),
            floatDayCount = BusinessCalendar.Act360,
            discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
            fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
          }
          val sw2 = Instrument.InterestRateSwap {
            currency = Money.usd, side = Instrument.ReceiveFixed, notional = not2,
            notionalSchedule = NONE, fixedRate = r2,
            fixedSchedule = makeSched (d2y, BusinessCalendar.TenorMonths 6, BusinessCalendar.usFederal),
            fixedDayCount = BusinessCalendar.Thirty360Us,
            floatSchedule = makeSched (d2y, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal),
            floatDayCount = BusinessCalendar.Act360,
            discountCurveId = "USD-SOFR", projectionCurveId = "USD-LIBOR3M",
            fixingIndexId = "USD-LIBOR3M", floatSpreadBps = 0.0
          }
          val fxTr = Instrument.FxForward {
            baseCcy = Money.eur, quoteCcy = Money.usd, notionalBase = fxNot,
            strike = fxK, deliveryDate = d2y, settlementCcy = NONE
          }

          val thr = randReal (r, 0.0, 250000.0)
          val mta = randReal (r, 0.0, 50000.0)
          (* Alternate between TwoWay (zero IA, zero MTA, MPoR=0) and OneWayCounterpartyPosts
             (zero IA, random threshold/MTA/MPoR), both of which guarantee pathwise EPE_coll <= EPE_uncoll. *)
          val lbCsa =
            if idx mod 2 = 0 then
              Legal.withCsa (lbBase, {
                id = "CSA-ZERO-IA", masterAgreementId = "ISDA-NET",
                effectiveDate = eff, terminationDate = NONE,
                baseCurrency = Money.usd, collateralCurveId = "USD-SOFR",
                postingDirection = Legal.TwoWay,
                thresholdCpty = thr, thresholdOwn = thr,
                mtaCpty = 0.0, mtaOwn = 0.0,
                independentAmount = 0.0, marginPeriodOfRiskDays = 0,
                marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
              })
            else
              Legal.withCsa (lbBase, {
                id = "CSA-ZERO-IA", masterAgreementId = "ISDA-NET",
                effectiveDate = eff, terminationDate = NONE,
                baseCurrency = Money.usd, collateralCurveId = "USD-SOFR",
                postingDirection = Legal.OneWayCounterpartyPosts,
                thresholdCpty = thr, thresholdOwn = thr,
                mtaCpty = mta, mtaOwn = mta,
                independentAmount = 0.0, marginPeriodOfRiskDays = randInt (r, 0, 10),
                marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
              })

          fun mkPf (pid, maId, csaOpt) : Instrument.portfolio = {
            id = pid, ourParty = "US", reportingCurrency = Money.usd,
            trades = Vector.fromList [
              {id = "T1", instrument = sw1, ourParty = "US", counterparty = "ACME",
               tradeDate = asOf, masterAgreementId = SOME maId, csaId = csaOpt, book = NONE},
              {id = "T2", instrument = sw2, ourParty = "US", counterparty = "ACME",
               tradeDate = asOf, masterAgreementId = SOME maId, csaId = csaOpt, book = NONE},
              {id = "T3", instrument = fxTr, ourParty = "US", counterparty = "ACME",
               tradeDate = asOf, masterAgreementId = SOME maId, csaId = csaOpt, book = NONE}
            ]
          }
          val pfNetUncoll = mkPf ("NET-UNCOLL", "ISDA-NET", NONE)
          val pfNetCsa = mkPf ("NET-CSA", "ISDA-NET", SOME "CSA-ZERO-IA")
          val pfUnnet = mkPf ("UNNET", "ISDA-UNNET", NONE)

          val cfg : Xva.config = {
            mode = Xva.FullLinearXva,
            mc = {
              numPaths = 128, antithetic = true, seed = Word64.fromInt (20261200 + idx),
              timeGrid = NONE, maxStepsPerYear = 4, model = MonteCarlo.defaultModelSpec
            },
            pfeQuantile1 = 0.95, pfeQuantile2 = 0.99,
            mvaInitialMarginQuantile = 0.99, wrongWayCorrelation = false
          }

          val repUnnet = Xva.valuePortfolioXva cfg {market = baseMkt, fixings = baseFix, legalBook = lbBase} pfUnnet
          val repNet = Xva.valuePortfolioXva cfg {market = baseMkt, fixings = baseFix, legalBook = lbBase} pfNetUncoll
          val repCsa = Xva.valuePortfolioXva cfg {market = baseMkt, fixings = baseFix, legalBook = lbCsa} pfNetCsa

          val nsCsa = Vector.sub (#nettingSets repCsa, 0)
          val uProf = #uncollateralizedProfile nsCsa
          val cProf = #collateralizedProfile nsCsa
          val nSteps = Vector.length (#epe uProf)
          val csaDominates =
            let
              fun go k =
                if k >= nSteps then true
                else Vector.sub (#epe cProf, k) <= Vector.sub (#epe uProf, k) + 1.0e~6
                     andalso go (k + 1)
            in go 0 end

          (* Per-step netting subadditivity: EPE(A+B+C) <= EPE(A) + EPE(B) + EPE(C) *)
          val nsNetProf = #uncollateralizedProfile (Vector.sub (#nettingSets repNet, 0))
          val netSubadd =
            let
              val unnetSets = #nettingSets repUnnet
              fun go k =
                if k >= Vector.length (#epe nsNetProf) then true
                else
                  let
                    val sumEpe = Vector.foldl (fn (ns, acc) =>
                      acc + Vector.sub (#epe (#uncollateralizedProfile ns), k)) 0.0 unnetSets
                  in
                    Vector.sub (#epe nsNetProf, k) <= sumEpe + 1.0e~5 andalso go (k + 1)
                  end
            in go 0 end

          fun checkSigns (a : Xva.xva_amounts) : bool =
            #cva a <= 1.0e~12
            andalso #dva a >= ~1.0e~12
            andalso #fca a <= 1.0e~12
            andalso #fba a >= ~1.0e~12
            andalso #mva a <= 1.0e~12
            andalso approx (1.0e~10, #fva a, #fca a + #fba a)
            andalso approx (1.0e~10, #totalXva a, #cva a + #dva a + #fva a + #colva a + #mva a)
            andalso approx (1.0e~9, #adjustedValue a, #baseFairValue a + #totalXva a)

          (* Risk.pricePortfolioCached exactness vs uncached Fair Value before and after bump *)
          val cache = Risk.newCache ()
          val fvRef1 = Xva.valuePortfolioFairValue Pricing.Analytical {market = baseMkt, fixings = baseFix} pfNetUncoll
          val fvCac1 = Risk.pricePortfolioCached cache Pricing.Analytical {market = baseMkt, fixings = baseFix} pfNetUncoll
          val (mBumped, _) = Market.applyBump (baseMkt,
            (Money.FxSpotFactor {base = Money.eur, quote = Money.usd}, Market.ShiftRelative (randReal (r, ~0.03, 0.03))))
          val fvRef2 = Xva.valuePortfolioFairValue Pricing.Analytical {market = mBumped, fixings = baseFix} pfNetUncoll
          val fvCac2 = Risk.pricePortfolioCached cache Pricing.Analytical {market = mBumped, fixings = baseFix} pfNetUncoll
        in
          if not netSubadd then SOME "netting EPE subadditivity violated"
          else if #nettedUncollateralizedEpePeak repNet > #unnettedEpePeak repNet + 1.0e~6 then
            SOME "netted peak EPE exceeded unnetted peak EPE"
          else if not csaDominates then
            SOME "zero-IA collateralized EPE exceeded uncollateralized EPE"
          else if not (checkSigns (#totals repNet) andalso checkSigns (#totals repCsa)) then
            SOME "FullLinearXva sign or decomposition invariant violated"
          else if not (approx (1.0e~12, #amount (#totalNpv fvCac1), #amount (#totalNpv fvRef1))
                       andalso approx (1.0e~12, #amount (#totalNpv fvCac2), #amount (#totalNpv fvRef2))) then
            SOME "Risk.pricePortfolioCached disagreed with uncached Fair Value"
          else NONE
        end)
    end

  val tests =
    Test.describe "finance/props"
      [Test.it "money-bag-and-market-id-set-algebra" lawMoneyAndMarketIdSet,
       Test.it "yield-and-credit-curve-laws" lawYieldAndCreditCurves,
       Test.it "vol-surface-and-implied-vol-laws" lawVolSurfaceAndImpliedVol,
       Test.it "market-higham-fx-and-selective-bumps" lawMarketHighamFxAndBumps,
       Test.it "contract-algebra-and-advance-composition" lawContractAlgebra,
       Test.it "pricing-put-call-parity-and-pde" lawPricingParitiesAndPde,
       Test.it "xva-legal-and-risk-cache-laws" lawXvaLegalAndRiskCache]
end

structure FinancePropsTestsMain =
  Main (struct val name = "finance/props" val tests = FinancePropsTests.tests end)
val () = FinancePropsTestsMain.main ()
