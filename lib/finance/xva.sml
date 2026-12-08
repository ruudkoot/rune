(* Portfolio fair-value and linearized bilateral XVA valuation engine:
   ISDA Master Agreement netting-set resolution, CSA collateral dynamics with
   Margin Period of Risk (MPoR), exposure profiles (EPE/ENE/EffEPE/PFE),
   CVA/DVA/FCA/FBA/ColVA/MVA, and pre-deal marginal incremental XVA
   (docs/plans/lib/finance.md, M10). *)

(* Implements: XVA *)
structure Xva :> XVA =
struct
  (* ---- Public Types & Default Configuration ---- *)

  datatype xva_mode =
      UnilateralCva
    | BilateralCvaDva
    | FullLinearXva

  type config = {
    mode : xva_mode,
    mc : MonteCarlo.config,
    pfeQuantile1 : real,
    pfeQuantile2 : real,
    mvaInitialMarginQuantile : real,
    wrongWayCorrelation : bool
  }

  type exposure_profile = {
    dates : CivilDate.t vector,
    yearFracs : real vector,
    expectedMtM : real vector,
    epe : real vector,
    ene : real vector,
    effectiveEpe : real vector,
    pfe1 : real vector,
    pfe2 : real vector,
    expectedCollateral : real vector
  }

  type xva_amounts = {
    currency : Money.currency,
    baseFairValue : real,
    cva : real,
    dva : real,
    fca : real,
    fba : real,
    fva : real,
    colva : real,
    mva : real,
    totalXva : real,
    adjustedValue : real
  }

  type netting_set_report = {
    nettingSet : Legal.netting_set,
    uncollateralizedProfile : exposure_profile,
    collateralizedProfile : exposure_profile,
    amounts : xva_amounts
  }

  type portfolio_fair_value = {
    portfolioId : string,
    reportingCurrency : Money.currency,
    totalNpv : Money.amount,
    tradeNpvs : (string * Money.amount) vector
  }

  type portfolio_xva_report = {
    portfolioId : string,
    reportingCurrency : Money.currency,
    totals : xva_amounts,
    unnettedEpePeak : real,
    nettedUncollateralizedEpePeak : real,
    collateralizedEpePeak : real,
    nettingBenefitRatio : real,
    nettingSets : netting_set_report vector
  }

  val defaultConfig : config = {
    mode = FullLinearXva,
    mc = MonteCarlo.defaultConfig,
    pfeQuantile1 = 0.95,
    pfeQuantile2 = 0.99,
    mvaInitialMarginQuantile = 0.99,
    wrongWayCorrelation = true
  }

  (* ---- Persistent AVL Map ---- *)

  datatype ('k, 'v) avl =
      AvlEmpty
    | AvlNode of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun avlHeight AvlEmpty = 0
    | avlHeight (AvlNode (h, _, _, _, _)) = h

  fun avlNode (k, v, l, r) =
    AvlNode (1 + Int.max (avlHeight l, avlHeight r), k, v, l, r)

  fun avlRotR (AvlNode (_, k, v, AvlNode (_, lk, lv, ll, lr), r)) =
        avlNode (lk, lv, ll, avlNode (k, v, lr, r))
    | avlRotR t = t

  fun avlRotL (AvlNode (_, k, v, l, AvlNode (_, rk, rv, rl, rr))) =
        avlNode (rk, rv, avlNode (k, v, l, rl), rr)
    | avlRotL t = t

  fun avlBalance (k, v, l, r) =
    let
      val bf = avlHeight l - avlHeight r
    in
      if bf > 1 then
        case l of
          AvlNode (_, _, _, ll, lr) =>
            if avlHeight ll >= avlHeight lr then avlRotR (avlNode (k, v, l, r))
            else avlRotR (avlNode (k, v, avlRotL l, r))
        | AvlEmpty => avlNode (k, v, l, r)
      else if bf < ~1 then
        case r of
          AvlNode (_, _, _, rl, rr) =>
            if avlHeight rr >= avlHeight rl then avlRotL (avlNode (k, v, l, r))
            else avlRotL (avlNode (k, v, l, avlRotR r))
        | AvlEmpty => avlNode (k, v, l, r)
      else
        avlNode (k, v, l, r)
    end

  fun avlInsert (cmp, t, k, v) =
    case t of
      AvlEmpty => AvlNode (1, k, v, AvlEmpty, AvlEmpty)
    | AvlNode (_, tk, tv, l, r) =>
        (case cmp (k, tk) of
           LESS => avlBalance (tk, tv, avlInsert (cmp, l, k, v), r)
         | GREATER => avlBalance (tk, tv, l, avlInsert (cmp, r, k, v))
         | EQUAL => avlNode (k, v, l, r))

  fun avlFind (cmp, t, k) =
    case t of
      AvlEmpty => NONE
    | AvlNode (_, tk, tv, l, r) =>
        (case cmp (k, tk) of
           LESS => avlFind (cmp, l, k)
         | GREATER => avlFind (cmp, r, k)
         | EQUAL => SOME tv)

  (* ---- Internal Constants, Validation & Math Helpers ---- *)

  val stdNormal : Dist.t = Dist.Normal {mu = 0.0, sigma = 1.0}
  val invSqrt2Pi : real = 0.3989422804014327

  fun fail (whereName : string, msg : string) : 'a =
    raise Money.FinanceError ("Xva." ^ whereName ^ ": " ^ msg)

  fun tryOpt (f : unit -> 'a) : 'a option =
    SOME (f ()) handle Money.FinanceError _ => NONE

  fun act365Frac (asOf : CivilDate.t, d : CivilDate.t) : real =
    Real.fromInt (CivilDate.diffDays (asOf, d)) / 365.0

  fun safeYearFrac (whereName : string, dc : BusinessCalendar.day_count, d1 : CivilDate.t, d2 : CivilDate.t) : real =
    let
      val yf =
        BusinessCalendar.yearFraction dc (d1, d2)
        handle CivilDate.CalendarError msg => fail (whereName, "day-count error: " ^ msg)
    in
      if Real.isFinite yf then yf
      else fail (whereName, "non-finite yearFraction")
    end

  fun schedulePeriods (whereName : string, spec : BusinessCalendar.schedule_spec) : (CivilDate.t * CivilDate.t) list =
    let
      val dates =
        BusinessCalendar.generateSchedule spec
        handle CivilDate.CalendarError msg => fail (whereName, "invalid schedule: " ^ msg)
      fun pairUp (ds, acc) =
        case ds of
          [] => List.rev acc
        | [_] => List.rev acc
        | d1 :: (rest as d2 :: _) =>
            (case CivilDate.compare (d1, d2) of
               LESS => pairUp (rest, (d1, d2) :: acc)
             | _ => fail (whereName, "schedule produced non-increasing dates"))
      val periods = pairUp (dates, [])
    in
      case periods of
        [] => fail (whereName, "schedule produced fewer than 2 dates")
      | _ => periods
    end

  fun listLastOpt [] = NONE
    | listLastOpt [x] = SOME x
    | listLastOpt (_ :: rest) = listLastOpt rest

  fun lookupNotional (defaultN : real, schedOpt : (CivilDate.t * real) list option, d : CivilDate.t) : real =
    case schedOpt of
      NONE => defaultN
    | SOME rows =>
        let
          fun go ([], cur) = cur
            | go ((dt, nv) :: rest, cur) =
                if CivilDate.compare (dt, d) <> GREATER then go (rest, nv)
                else cur
        in
          go (rows, defaultN)
        end

  fun checkQuantile (whereName : string, label : string, q : real) : unit =
    if Real.isFinite q andalso q > 0.0 andalso q < 1.0 then ()
    else fail (whereName, label ^ " must be finite and strictly in (0.0, 1.0)")

  fun validateConfig (whereName : string, cfg : config) : unit =
    let
      val () = checkQuantile (whereName, "pfeQuantile1", #pfeQuantile1 cfg)
      val () = checkQuantile (whereName, "pfeQuantile2", #pfeQuantile2 cfg)
      val () = checkQuantile (whereName, "mvaInitialMarginQuantile", #mvaInitialMarginQuantile cfg)
      val mc = #mc cfg
      val () =
        if #numPaths mc < 1 then
          fail (whereName, "mc.numPaths must be >= 1")
        else if #maxStepsPerYear mc < 1 then
          fail (whereName, "mc.maxStepsPerYear must be >= 1")
        else ()
    in
      ()
    end

  fun zeroAmounts (ccy : Money.currency) : xva_amounts = {
    currency = ccy,
    baseFairValue = 0.0,
    cva = 0.0,
    dva = 0.0,
    fca = 0.0,
    fba = 0.0,
    fva = 0.0,
    colva = 0.0,
    mva = 0.0,
    totalXva = 0.0,
    adjustedValue = 0.0
  }

  fun addAmounts (a : xva_amounts, b : xva_amounts) : xva_amounts =
    let
      val baseFv = #baseFairValue a + #baseFairValue b
      val cva = #cva a + #cva b
      val dva = #dva a + #dva b
      val fca = #fca a + #fca b
      val fba = #fba a + #fba b
      val fva = fca + fba
      val colva = #colva a + #colva b
      val mva = #mva a + #mva b
      val tot = cva + dva + fva + colva + mva
    in
      {
        currency = #currency a,
        baseFairValue = baseFv,
        cva = cva,
        dva = dva,
        fca = fca,
        fba = fba,
        fva = fva,
        colva = colva,
        mva = mva,
        totalXva = tot,
        adjustedValue = baseFv + tot
      }
    end

  fun subAmounts (a : xva_amounts, b : xva_amounts) : xva_amounts =
    let
      val baseFv = #baseFairValue a - #baseFairValue b
      val cva = #cva a - #cva b
      val dva = #dva a - #dva b
      val fca = #fca a - #fca b
      val fba = #fba a - #fba b
      val fva = fca + fba
      val colva = #colva a - #colva b
      val mva = #mva a - #mva b
      val tot = cva + dva + fva + colva + mva
    in
      {
        currency = #currency a,
        baseFairValue = baseFv,
        cva = cva,
        dva = dva,
        fca = fca,
        fba = fba,
        fva = fva,
        colva = colva,
        mva = mva,
        totalXva = tot,
        adjustedValue = baseFv + tot
      }
    end

  (* ---- Lean Closed-Form Conditional Option Pricing Helpers ---- *)

  fun payoffScalar (kind : Instrument.call_put, spot : real, strike : real) : real =
    case kind of
      Instrument.Call => Real.max (spot - strike, 0.0)
    | Instrument.Put => Real.max (strike - spot, 0.0)

  (* Closed-form discounted BSM / Garman-Kohlhagen price directly from dfDom and dfFor. *)
  fun bsmDfPrice (
      kind : Instrument.call_put,
      spot : real,
      strike : real,
      dfDom : real,
      dfFor : real,
      vol : real,
      tau : real
    ) : real =
    if tau <= 0.0 orelse vol <= 1.0e~12 then
      (case kind of
         Instrument.Call => Real.max (0.0, spot * dfFor - strike * dfDom)
       | Instrument.Put => Real.max (0.0, strike * dfDom - spot * dfFor))
    else
      let
        val fwd = spot * dfFor / dfDom
        val vSqrtT = vol * Math.sqrt tau
        val d1 = (Math.ln (fwd / strike) + 0.5 * vSqrtT * vSqrtT) / vSqrtT
        val d2 = d1 - vSqrtT
      in
        case kind of
          Instrument.Call =>
            Real.max (0.0, spot * dfFor * Dist.cdf stdNormal d1 - strike * dfDom * Dist.cdf stdNormal d2)
        | Instrument.Put =>
            Real.max (0.0, strike * dfDom * Dist.sf stdNormal d2 - spot * dfFor * Dist.sf stdNormal d1)
      end

  fun black76Price (
      kind : Instrument.call_put,
      forward : real,
      strike : real,
      df : real,
      vol : real,
      tau : real
    ) : real =
    if tau <= 0.0 orelse vol <= 1.0e~12 orelse forward <= 0.0 orelse strike <= 0.0 then
      df * payoffScalar (kind, forward, strike)
    else
      let
        val vSqrtT = vol * Math.sqrt tau
        val d1 = (Math.ln (forward / strike) + 0.5 * vSqrtT * vSqrtT) / vSqrtT
        val d2 = d1 - vSqrtT
      in
        case kind of
          Instrument.Call =>
            Real.max (0.0, df * (forward * Dist.cdf stdNormal d1 - strike * Dist.cdf stdNormal d2))
        | Instrument.Put =>
            Real.max (0.0, df * (strike * Dist.sf stdNormal d2 - forward * Dist.sf stdNormal d1))
      end

  fun bachelierPrice (
      kind : Instrument.call_put,
      forward : real,
      strike : real,
      df : real,
      normalVol : real,
      tau : real
    ) : real =
    if tau <= 0.0 orelse normalVol <= 1.0e~12 then
      df * payoffScalar (kind, forward, strike)
    else
      let
        val s = normalVol * Math.sqrt tau
        val d = (forward - strike) / s
        val nd = invSqrt2Pi * Math.exp (~0.5 * d * d)
      in
        case kind of
          Instrument.Call =>
            Real.max (0.0, df * ((forward - strike) * Dist.cdf stdNormal d + s * nd))
        | Instrument.Put =>
            Real.max (0.0, df * ((strike - forward) * Dist.sf stdNormal d + s * nd))
      end

  (* ---- In-Place Heapsort & Empirical Quantile (Zero Extra Allocation) ---- *)

  fun heapsortReals (arr : real Array.array, n : int) : unit =
    if n <= 1 then ()
    else
      let
        fun siftDown (root : int, lim : int) : unit =
          let
            val child = 2 * root + 1
          in
            if child >= lim then ()
            else
              let
                val rChild = child + 1
                val best =
                  if rChild < lim andalso Array.sub (arr, rChild) > Array.sub (arr, child) then rChild
                  else child
                val vr = Array.sub (arr, root)
                val vb = Array.sub (arr, best)
              in
                if vb > vr then
                  (Array.update (arr, root, vb);
                   Array.update (arr, best, vr);
                   siftDown (best, lim))
                else ()
              end
          end
        fun buildHeap i =
          if i < 0 then ()
          else (siftDown (i, n); buildHeap (i - 1))
        fun extract lim =
          if lim <= 1 then ()
          else
            let
              val top = Array.sub (arr, 0)
              val last = Array.sub (arr, lim - 1)
            in
              Array.update (arr, 0, last);
              Array.update (arr, lim - 1, top);
              siftDown (0, lim - 1);
              extract (lim - 1)
            end
      in
        buildHeap ((n div 2) - 1);
        extract n
      end

  fun quantileSorted (sorted : real Array.array, n : int, q : real) : real =
    if n <= 0 then 0.0
    else if n = 1 then Array.sub (sorted, 0)
    else
      let
        val pos = q * Real.fromInt (n - 1)
        val lo = Int.max (0, Int.min (n - 1, Real.floor pos))
        val hi = Int.min (n - 1, lo + 1)
        val w = pos - Real.fromInt lo
      in
        (1.0 - w) * Array.sub (sorted, lo) + w * Array.sub (sorted, hi)
      end

  (* ---- Fast HW1F Conditional Bond Price Reconstruction Cache ---- *)

  fun hw1fB (a : real, u : real) : real =
    if u <= 0.0 then 0.0
    else
      let
        val z = a * u
      in
        if z < 1.0e~3 then
          u * (1.0 - z * (0.5 - z * (1.0 / 6.0 - z * (1.0 / 24.0 - z * (1.0 / 120.0 - z / 720.0)))))
        else
          (1.0 - Math.exp (~z)) / a
      end

  fun hw1fVr ({meanReversion = a, sigma} : MonteCarlo.hw1f_params, u : real) : real =
    if u <= 0.0 orelse Real.== (sigma, 0.0) then 0.0
    else
      let
        val z = a * u
        val s2 = sigma * sigma
      in
        if z < 1.0e~3 then
          s2 * u * u * u * (1.0 / 3.0 - z * (0.25 - z * (7.0 / 60.0 - z * (1.0 / 24.0 - z * (31.0 / 2520.0)))))
        else
          let
            val b = (1.0 - Math.exp (~z)) / a
            val term2 = (1.0 - Math.exp (~2.0 * z)) / (2.0 * a)
          in
            Real.max (0.0, (s2 / (a * a)) * (u - 2.0 * b + term2))
          end
      end

  fun lookupHw1f (model : MonteCarlo.model_spec, ccy : Money.currency) : MonteCarlo.hw1f_params =
    let
      fun go [] = #defaultHw1f model
        | go ((c, hw) :: rest) = if c = ccy then hw else go rest
    in
      go (#currencyHw1f model)
    end

  fun resolveCurrencyDiscountCurve (
      market : Market.t,
      depCurveIds : string list,
      ccy : Money.currency
    ) : YieldCurve.t option =
    case tryOpt (fn () => Market.discountCurveForCurrency (market, ccy)) of
      SOME yc => SOME yc
    | NONE =>
        let
          fun find [] = NONE
            | find (cid :: rest) =
                (case tryOpt (fn () => Market.yieldCurve (market, cid)) of
                   SOME yc => if YieldCurve.currency yc = ccy then SOME yc else find rest
                 | NONE => find rest)
        in
          find depCurveIds
        end

  type hw_ccy_cache = {
    ccy : Money.currency,
    hw : MonteCarlo.hw1f_params,
    discBase : YieldCurve.t,
    p0Grid : real vector,
    vrGrid : real vector,
    useFast : bool,
    xState : real Array.array
  }

  (* Extract the exact per-(step, path) HW1F state x(t_k) once per currency via one probe call
     to MonteCarlo.hw1fBondPrice at d_k + 365 days, verifying exact round-trip parity. *)
  fun buildHwCcyCache (
      cube : MonteCarlo.scenario_cube,
      market : Market.t,
      depCurveIds : string list,
      model : MonteCarlo.model_spec,
      asOf : CivilDate.t,
      dates : CivilDate.t vector,
      times : real vector,
      ccy : Money.currency
    ) : hw_ccy_cache =
    let
      val numSteps = Vector.length dates
      val numPaths = MonteCarlo.cubePaths cube
      val hw = lookupHw1f (model, ccy)
      val discBase =
        case resolveCurrencyDiscountCurve (market, depCurveIds, ccy) of
          SOME yc => yc
        | NONE =>
            YieldCurve.flat {
              id = Money.currencyCode ccy ^ "-ZERO-TMP",
              currency = ccy,
              asOf = asOf,
              continuousRate = 0.0,
              dayCount = BusinessCalendar.Act365Fixed
            }
      val p0Grid = Vector.tabulate (numSteps, fn k => YieldCurve.discount (discBase, Vector.sub (dates, k)))
      val vrGrid = Vector.tabulate (numSteps, fn k => hw1fVr (hw, Vector.sub (times, k)))
      val isDet = Real.== (#sigma hw, 0.0)
    in
      if isDet then
        let
          (* Verify deterministic formula matches cube on step 0. *)
          val d0 = Vector.sub (dates, 0)
          val dProbe = CivilDate.addDays (d0, 365)
          val pActual = MonteCarlo.hw1fBondPrice cube {currency = ccy, stepIdx = 0, pathIdx = 0, maturity = dProbe}
          val pPred = YieldCurve.discount (discBase, dProbe) / Vector.sub (p0Grid, 0)
          val ok = Real.abs (pActual - pPred) <= 1.0e~11 * Real.max (1.0, pActual)
          val emptyArr : real Array.array = Array.array (0, 0.0)
        in
          {
            ccy = ccy,
            hw = hw,
            discBase = discBase,
            p0Grid = p0Grid,
            vrGrid = vrGrid,
            useFast = ok,
            xState = emptyArr
          }
        end
      else
        let
          val xArr : real Array.array = Array.array (numSteps * numPaths, 0.0)
          val bRef = hw1fB (#meanReversion hw, 1.0)
          val vrRefTau = hw1fVr (hw, 1.0)
          fun extractStep k =
            if k >= numSteps then ()
            else
              let
                val dk = Vector.sub (dates, k)
                val tk = Vector.sub (times, k)
                val dRef = CivilDate.addDays (dk, 365)
                val p0k = Vector.sub (p0Grid, k)
                val p0Ref = YieldCurve.discount (discBase, dRef)
                val vrk = Vector.sub (vrGrid, k)
                val vrTRef = hw1fVr (hw, tk + 1.0)
                val lnARef = Math.ln (p0Ref / p0k) + 0.5 * (vrRefTau - vrTRef + vrk)
                val off = k * numPaths
                fun fillP p =
                  if p >= numPaths then ()
                  else
                    let
                      val pRef = MonteCarlo.hw1fBondPrice cube {
                        currency = ccy, stepIdx = k, pathIdx = p, maturity = dRef
                      }
                      val xVal = (lnARef - Math.ln pRef) / bRef
                    in
                      Array.update (xArr, off + p, xVal);
                      fillP (p + 1)
                    end
              in
                fillP 0;
                extractStep (k + 1)
              end
          val () = extractStep 0
          (* Cross-check extracted xState against a second probe maturity (2Y) on the last step. *)
          val kChk = numSteps - 1
          val dChk = CivilDate.addDays (Vector.sub (dates, kChk), 730)
          val tChk = Vector.sub (times, kChk)
          val pAct = MonteCarlo.hw1fBondPrice cube {currency = ccy, stepIdx = kChk, pathIdx = 0, maturity = dChk}
          val bigTChk = act365Frac (asOf, dChk)
          val tauChk = bigTChk - tChk
          val aChk =
            (YieldCurve.discount (discBase, dChk) / Vector.sub (p0Grid, kChk))
            * Math.exp (0.5 * (hw1fVr (hw, tauChk) - hw1fVr (hw, bigTChk) + Vector.sub (vrGrid, kChk)))
          val bChk = hw1fB (#meanReversion hw, tauChk)
          val pRec = aChk * Math.exp (~bChk * Array.sub (xArr, kChk * numPaths))
          val ok = Real.isFinite pRec andalso Real.abs (pAct - pRec) <= 1.0e~9 * Real.max (1.0, pAct)
        in
          {
            ccy = ccy,
            hw = hw,
            discBase = discBase,
            p0Grid = p0Grid,
            vrGrid = vrGrid,
            useFast = ok,
            xState = xArr
          }
        end
    end

  (* Precomputed affine bond coefficients (A, B) for fixed (curve, stepIdx, maturity):
     P(t_k, maturity; p) = A * exp(-B * x_{k,p}). *)
  fun precomputeBondCoeff (
      hc : hw_ccy_cache,
      yc : YieldCurve.t,
      asOf : CivilDate.t,
      dates : CivilDate.t vector,
      times : real vector,
      k : int,
      maturity : CivilDate.t
    ) : real * real =
    let
      val dk = Vector.sub (dates, k)
    in
      if CivilDate.compare (maturity, dk) <> GREATER then (1.0, 0.0)
      else
        let
          val tk = Vector.sub (times, k)
          val bigT = act365Frac (asOf, maturity)
          val tau = bigT - tk
          val p0k = Vector.sub (#p0Grid hc, k)
          val p0T = YieldCurve.discount (#discBase hc, maturity)
          val vrk = Vector.sub (#vrGrid hc, k)
          val vrT = hw1fVr (#hw hc, bigT)
          val vrTau = hw1fVr (#hw hc, tau)
          val baseA = (p0T / p0k) * Math.exp (0.5 * (vrTau - vrT + vrk))
          val basisRatio =
            if YieldCurve.id yc = YieldCurve.id (#discBase hc) then 1.0
            else
              let
                val fYc = YieldCurve.discount (yc, maturity) / YieldCurve.discount (yc, dk)
                val fBase = p0T / p0k
              in
                fYc / fBase
              end
          val bVal = hw1fB (#meanReversion (#hw hc), tau)
        in
          (baseA * basisRatio, bVal)
        end
    end

  fun evalBondWithCoeff (
      cube : MonteCarlo.scenario_cube,
      hc : hw_ccy_cache,
      yc : YieldCurve.t,
      dates : CivilDate.t vector,
      k : int,
      p : int,
      maturity : CivilDate.t,
      aCoeff : real,
      bCoeff : real,
      numPaths : int
    ) : real =
    if Real.== (bCoeff, 0.0) andalso Real.== (aCoeff, 1.0) then 1.0
    else if #useFast hc then
      if Real.== (#sigma (#hw hc), 0.0) then aCoeff
      else aCoeff * Math.exp (~bCoeff * Array.sub (#xState hc, k * numPaths + p))
    else
      let
        val dk = Vector.sub (dates, k)
      in
        if CivilDate.compare (maturity, dk) <> GREATER then 1.0
        else
          let
            val pHw = MonteCarlo.hw1fBondPrice cube {
              currency = #ccy hc, stepIdx = k, pathIdx = p, maturity = maturity
            }
          in
            if YieldCurve.id yc = YieldCurve.id (#discBase hc) then pHw
            else
              let
                val fYc = YieldCurve.discount (yc, maturity) / YieldCurve.discount (yc, dk)
                val fBase = YieldCurve.discount (#discBase hc, maturity) / Vector.sub (#p0Grid hc, k)
              in
                pHw * (fYc / fBase)
              end
          end
      end

  fun findStepFloor (dates : CivilDate.t vector, d : CivilDate.t) : int =
    let
      val n = Vector.length dates
      fun bsearch (lo, hi) =
        if lo >= hi then lo
        else
          let
            val mid = lo + (hi - lo + 1) div 2
          in
            if CivilDate.compare (Vector.sub (dates, mid), d) <> GREATER then bsearch (mid, hi)
            else bsearch (lo, mid - 1)
          end
    in
      if CivilDate.compare (d, Vector.sub (dates, 0)) = LESS then 0
      else if CivilDate.compare (d, Vector.sub (dates, n - 1)) <> LESS then n - 1
      else bsearch (0, n - 1)
    end

  fun findStepNearest (dates : CivilDate.t vector, d : CivilDate.t) : int =
    let
      val n = Vector.length dates
      val lo = findStepFloor (dates, d)
    in
      if lo + 1 >= n then lo
      else
        let
          val dLo = Vector.sub (dates, lo)
          val dHi = Vector.sub (dates, lo + 1)
          val distLo = Int.abs (CivilDate.diffDays (dLo, d))
          val distHi = Int.abs (CivilDate.diffDays (d, dHi))
        in
          if distHi < distLo then lo + 1 else lo
        end
    end

  (* ---- Public Fair Value Portfolio Engine ---- *)

  fun valuePortfolioFairValue (meth : Pricing.method) ({market, fixings} : {
        market : Market.t,
        fixings : Market.fixings
      }) (pf : Instrument.portfolio) : portfolio_fair_value =
    let
      val () = Instrument.validatePortfolio pf
      val repCcy = #reportingCurrency pf
      val ourP = #ourParty pf
      val trades = #trades pf
      val n = Vector.length trades
      val tradeNpvs =
        Vector.tabulate (n, fn i =>
          let
            val tr = Vector.sub (trades, i)
            val v = Pricing.priceTrade meth {
              market = market,
              fixings = fixings,
              reportingCurrency = repCcy,
              perspective = ourP
            } tr
          in
            (#id tr, #npv v)
          end)
      val totalSum =
        Vector.foldl (fn ((_, amt), acc) => acc + #amount amt) 0.0 tradeNpvs
    in
      {
        portfolioId = #id pf,
        reportingCurrency = repCcy,
        totalNpv = Money.money (repCcy, totalSum),
        tradeNpvs = tradeNpvs
      }
    end

  (* ---- Wrong-Way Correlation Market Preparation ---- *)

  fun zeroCreditCorrelations (market : Market.t, creditEntityIds : string list) : Market.t =
    let
      val cm = Market.correlations market
      val factors = Market.correlationFactors cm
      val n = Vector.length factors
    in
      if n <= 1 then market
      else
        let
          fun isCreditName (nm : string) : bool =
            String.isPrefix "CR:" nm
            orelse List.exists (fn eid => eid = nm) creditEntityIds
          val isCrVec = Vector.tabulate (n, fn i => isCreditName (Vector.sub (factors, i)))
          val mat = Market.correlationMatrix cm
          val mat' = LinAlg.tabulate (n, n, fn (i, j) =>
            if i = j then 1.0
            else if Vector.sub (isCrVec, i) orelse Vector.sub (isCrVec, j) then 0.0
            else LinAlg.sub (mat, i, j))
          val cm' =
            (Market.correlationFromMatrix (factors, mat'))
            handle Money.FinanceError _ =>
              Market.nearestCorrelationMatrix {maxIters = 200, tol = 1.0e~12} (factors, mat')
        in
          Market.withCorrelations (market, cm')
        end
    end

  fun entityHasCreditCorrelation (cm : Market.correlation_matrix, eid : string) : bool =
    let
      val fs = Market.correlationFactors cm
      val n = Vector.length fs
      val crName = "CR:" ^ eid
      fun scan i =
        if i >= n then false
        else
          let
            val fi = Vector.sub (fs, i)
          in
            if fi = crName orelse fi = eid then scan (i + 1)
            else if Real.abs (Market.correlationOf (cm, crName, fi)) > 1.0e~12 then true
            else scan (i + 1)
          end
    in
      scan 0
    end

  (* ---- Trade Required Dates & Dependency Collection ---- *)

  fun addCcyAndFxDeps (
      market : Market.t,
      ccy : Money.currency,
      repCcy : Money.currency,
      acc : Money.market_id list
    ) : Money.market_id list =
    let
      val acc1 =
        case tryOpt (fn () => Market.discountCurveForCurrency (market, ccy)) of
          SOME yc => Money.YieldCurveId (YieldCurve.id yc) :: acc
        | NONE => acc
    in
      if ccy = repCcy then acc1
      else Money.FxSpotId (ccy, repCcy) :: acc1
    end

  fun isVanillaFxOption (ex : Instrument.exercise_style, bar : Instrument.barrier_spec option) : bool =
    (case ex of Instrument.EuropeanExercise => true | _ => false)
    andalso not (Option.isSome bar)

  fun isVanillaEqOption (
      ex : Instrument.exercise_style,
      bar : Instrument.barrier_spec option,
      asian : (Instrument.asian_kind * CivilDate.t vector) option
    ) : bool =
    (case ex of Instrument.EuropeanExercise => true | _ => false)
    andalso not (Option.isSome bar)
    andalso not (Option.isSome asian)

  fun collectTradeKeyDates (
      market : Market.t,
      fixings : Market.fixings,
      asOf : CivilDate.t,
      inst : Instrument.t,
      acc : CivilDate.t list
    ) : CivilDate.t list =
    let
      val mat = Instrument.maturity inst
      val acc0 = if CivilDate.compare (mat, asOf) = GREATER then mat :: acc else acc
    in
      case inst of
        Instrument.Cash {settlementDate, ...} => settlementDate :: acc0
      | Instrument.FxForward {deliveryDate, ...} => deliveryDate :: acc0
      | Instrument.FxSwap {nearDate, farDate, ...} => nearDate :: farDate :: acc0
      | Instrument.FxOption {exercise, barrier, expiryDate, deliveryDate, ...} =>
          if isVanillaFxOption (exercise, barrier) then
            expiryDate :: deliveryDate :: acc0
          else
            let
              val c = Instrument.toContract {asOf = asOf, market = market, fixings = fixings} inst
              val ev = Contract.eventDates c
            in
              Vector.foldr op:: (expiryDate :: deliveryDate :: acc0) ev
            end
      | Instrument.EquitySpot _ => acc0
      | Instrument.EquityOption {ticker, exercise, barrier, asian, expiryDate, settlementDate, ...} =>
          let
            val divDates =
              case tryOpt (fn () => Market.equity (market, ticker)) of
                SOME eq =>
                  List.foldl (fn ({exDate, cashAmount}, a) =>
                    if cashAmount > 0.0
                       andalso CivilDate.compare (exDate, asOf) = GREATER
                       andalso CivilDate.compare (exDate, expiryDate) <> GREATER
                    then exDate :: a else a) [] (#discreteDividends eq)
              | NONE => []
          in
            if isVanillaEqOption (exercise, barrier, asian) then
              expiryDate :: settlementDate :: (divDates @ acc0)
            else
              let
                val c = Instrument.toContract {asOf = asOf, market = market, fixings = fixings} inst
                val ev = Contract.eventDates c
              in
                Vector.foldr op:: (expiryDate :: settlementDate :: (divDates @ acc0)) ev
              end
          end
      | Instrument.EquityBasketOption {expiryDate, settlementDate, ...} =>
          let
            val c = Instrument.toContract {asOf = asOf, market = market, fixings = fixings} inst
            val ev = Contract.eventDates c
          in
            Vector.foldr op:: (expiryDate :: settlementDate :: acc0) ev
          end
      | Instrument.Bond {maturityDate, ...} => maturityDate :: acc0
      | Instrument.InterestRateSwap _ => acc0
      | Instrument.Swaption {expiryDate, ...} => expiryDate :: acc0
      | Instrument.CapFloor _ => acc0
      | Instrument.CreditDefaultSwap _ => acc0
      | Instrument.CustomContract {contract, ...} =>
          Vector.foldr op:: acc0 (Contract.eventDates contract)
    end

  (* ---- Pathwise Clean Trade MtM Valuation (Zero Nested MC) ---- *)

  (* Evaluates trade tr across all steps k=0..numSteps-1 and paths p=0..numPaths-1 in repCcy,
     adding signed pre-settlement values into vPreAccum and post-settlement values into vPostAccum,
     and accumulating standalone positive unnetted EPE into unnettedEpeSum[k]. *)
  fun accumulateTradePaths {
      whereName : string,
      cube : MonteCarlo.scenario_cube,
      market : Market.t,
      fixings : Market.fixings,
      repCcy : Money.currency,
      ourParty : Legal.party_id,
      lsmDegree : int,
      dates : CivilDate.t vector,
      times : real vector,
      getHwCache : Money.currency -> hw_ccy_cache,
      tr : Instrument.trade,
      vPreAccum : real Array.array,
      vPostAccum : real Array.array,
      unnettedEpeSum : real Array.array,
      trPreRow : real Array.array
    } : unit =
    let
      val numSteps = Vector.length dates
      val numPaths = MonteCarlo.cubePaths cube
      val invNumPaths = 1.0 / Real.fromInt numPaths
      val asOf = Market.asOf market
      val trSign = if #ourParty tr = ourParty then 1.0 else ~1.0
      val inst = #instrument tr

      fun fxToRep (ccy : Money.currency, k : int, p : int) : real =
        if ccy = repCcy then 1.0
        else MonteCarlo.fxSpotAt cube {base = ccy, quote = repCcy, stepIdx = k, pathIdx = p}

      (* Add trPreRow into vPreAccum[k,*] and (if sameAsPost) into vPostAccum[k,*],
         and accumulate standalone unnetted EPE mean_p max(trPreRow[p], 0.0). *)
      fun commitRow (k : int, sameAsPost : bool) : unit =
        let
          val off = k * numPaths
          fun loop (p, posSum) =
            if p >= numPaths then posSum
            else
              let
                val v = Array.sub (trPreRow, p)
                val idx = off + p
              in
                Array.update (vPreAccum, idx, Array.sub (vPreAccum, idx) + v);
                if sameAsPost then Array.update (vPostAccum, idx, Array.sub (vPostAccum, idx) + v)
                else ();
                loop (p + 1, if v > 0.0 then posSum + v else posSum)
              end
          val posMean = loop (0, 0.0) * invNumPaths
        in
          Array.update (unnettedEpeSum, k, Array.sub (unnettedEpeSum, k) + posMean)
        end

      (* Commit when pre and post values differ at step k (e.g., bullet maturity settlement date). *)
      fun commitRowWithPost (k : int, postRow : real Array.array) : unit =
        let
          val off = k * numPaths
          fun loop (p, posSum) =
            if p >= numPaths then posSum
            else
              let
                val vPre = Array.sub (trPreRow, p)
                val vPost = Array.sub (postRow, p)
                val idx = off + p
              in
                Array.update (vPreAccum, idx, Array.sub (vPreAccum, idx) + vPre);
                Array.update (vPostAccum, idx, Array.sub (vPostAccum, idx) + vPost);
                loop (p + 1, if vPre > 0.0 then posSum + vPre else posSum)
              end
          val posMean = loop (0, 0.0) * invNumPaths
        in
          Array.update (unnettedEpeSum, k, Array.sub (unnettedEpeSum, k) + posMean)
        end

      fun evalViaLsm () : unit =
        let
          val c = Instrument.toContract {asOf = asOf, market = market, fixings = fixings} inst
          val mat = MonteCarlo.exposurePathsContract {
            cube = cube,
            market = market,
            fixings = fixings,
            reportingCurrency = repCcy,
            lsmDegree = lsmDegree
          } c
          fun walkK k =
            if k >= numSteps then ()
            else
              let
                val row = Vector.sub (mat, k)
                fun fillP p =
                  if p >= numPaths then ()
                  else (Array.update (trPreRow, p, trSign * Vector.sub (row, p)); fillP (p + 1))
              in
                fillP 0;
                commitRow (k, true);
                walkK (k + 1)
              end
        in
          walkK 0
        end
    in
      case inst of
        Instrument.Cash {currency, amount, settlementDate} =>
          let
            val hc = getHwCache currency
            val disc = #discBase hc
            val signedAmt = trSign * amount
            fun walkK k =
              if k >= numSteps then ()
              else
                let
                  val dk = Vector.sub (dates, k)
                in
                  case CivilDate.compare (dk, settlementDate) of
                    GREATER => walkK (k + 1)
                  | cmp =>
                      let
                        val (aC, bC) = precomputeBondCoeff (hc, disc, asOf, dates, times, k, settlementDate)
                        fun fillP p =
                          if p >= numPaths then ()
                          else
                            let
                              val df = evalBondWithCoeff (cube, hc, disc, dates, k, p, settlementDate, aC, bC, numPaths)
                              val v = signedAmt * df * fxToRep (currency, k, p)
                            in
                              Array.update (trPreRow, p, v);
                              fillP (p + 1)
                            end
                      in
                        fillP 0;
                        (* At dk = settlementDate, post-settlement value drops to 0.0. *)
                        commitRow (k, cmp = LESS);
                        walkK (k + 1)
                      end
                end
          in
            walkK 0
          end

      | Instrument.FxForward {baseCcy, quoteCcy, notionalBase, strike, deliveryDate, ...} =>
          let
            val hcBase = getHwCache baseCcy
            val hcQuote = getHwCache quoteCcy
            val discBase = #discBase hcBase
            val discQuote = #discBase hcQuote
            val signedN = trSign * notionalBase
            fun walkK k =
              if k >= numSteps then ()
              else
                let
                  val dk = Vector.sub (dates, k)
                in
                  case CivilDate.compare (dk, deliveryDate) of
                    GREATER => walkK (k + 1)
                  | cmp =>
                      let
                        val (aB, bB) = precomputeBondCoeff (hcBase, discBase, asOf, dates, times, k, deliveryDate)
                        val (aQ, bQ) = precomputeBondCoeff (hcQuote, discQuote, asOf, dates, times, k, deliveryDate)
                        fun fillP p =
                          if p >= numPaths then ()
                          else
                            let
                              val dfB = evalBondWithCoeff (cube, hcBase, discBase, dates, k, p, deliveryDate, aB, bB, numPaths)
                              val dfQ = evalBondWithCoeff (cube, hcQuote, discQuote, dates, k, p, deliveryDate, aQ, bQ, numPaths)
                              val fxB = fxToRep (baseCcy, k, p)
                              val fxQ = fxToRep (quoteCcy, k, p)
                              val v = signedN * (dfB * fxB - strike * dfQ * fxQ)
                            in
                              Array.update (trPreRow, p, v);
                              fillP (p + 1)
                            end
                      in
                        fillP 0;
                        commitRow (k, cmp = LESS);
                        walkK (k + 1)
                      end
                end
          in
            walkK 0
          end

      | Instrument.FxSwap {baseCcy, quoteCcy, notionalBase, nearDate, nearRate, farDate, farRate} =>
          let
            val hcBase = getHwCache baseCcy
            val hcQuote = getHwCache quoteCcy
            val discBase = #discBase hcBase
            val discQuote = #discBase hcQuote
            val signedN = trSign * notionalBase
            val postRow : real Array.array = Array.array (numPaths, 0.0)
            fun walkK k =
              if k >= numSteps then ()
              else
                let
                  val dk = Vector.sub (dates, k)
                  val nearCmp = CivilDate.compare (dk, nearDate)
                  val farCmp = CivilDate.compare (dk, farDate)
                  val nearPre = nearCmp <> GREATER
                  val nearPost = nearCmp = LESS
                  val farPre = farCmp <> GREATER
                  val farPost = farCmp = LESS
                in
                  if not nearPre andalso not farPre then walkK (k + 1)
                  else
                    let
                      val (aBN, bBN) =
                        if nearPre then precomputeBondCoeff (hcBase, discBase, asOf, dates, times, k, nearDate)
                        else (0.0, 0.0)
                      val (aQN, bQN) =
                        if nearPre then precomputeBondCoeff (hcQuote, discQuote, asOf, dates, times, k, nearDate)
                        else (0.0, 0.0)
                      val (aBF, bBF) =
                        if farPre then precomputeBondCoeff (hcBase, discBase, asOf, dates, times, k, farDate)
                        else (0.0, 0.0)
                      val (aQF, bQF) =
                        if farPre then precomputeBondCoeff (hcQuote, discQuote, asOf, dates, times, k, farDate)
                        else (0.0, 0.0)
                      val samePrePost = (nearPre = nearPost) andalso (farPre = farPost)
                      fun fillP p =
                        if p >= numPaths then ()
                        else
                          let
                            val fxB = fxToRep (baseCcy, k, p)
                            val fxQ = fxToRep (quoteCcy, k, p)
                            val nearV =
                              if nearPre then
                                let
                                  val dfB = evalBondWithCoeff (cube, hcBase, discBase, dates, k, p, nearDate, aBN, bBN, numPaths)
                                  val dfQ = evalBondWithCoeff (cube, hcQuote, discQuote, dates, k, p, nearDate, aQN, bQN, numPaths)
                                in
                                  signedN * (dfB * fxB - nearRate * dfQ * fxQ)
                                end
                              else 0.0
                            val farV =
                              if farPre then
                                let
                                  val dfB = evalBondWithCoeff (cube, hcBase, discBase, dates, k, p, farDate, aBF, bBF, numPaths)
                                  val dfQ = evalBondWithCoeff (cube, hcQuote, discQuote, dates, k, p, farDate, aQF, bQF, numPaths)
                                in
                                  ~(signedN * (dfB * fxB - farRate * dfQ * fxQ))
                                end
                              else 0.0
                            val vPre = nearV + farV
                          in
                            Array.update (trPreRow, p, vPre);
                            if not samePrePost then
                              Array.update (postRow, p,
                                (if nearPost then nearV else 0.0) + (if farPost then farV else 0.0))
                            else ();
                            fillP (p + 1)
                          end
                    in
                      fillP 0;
                      if samePrePost then commitRow (k, true)
                      else commitRowWithPost (k, postRow);
                      walkK (k + 1)
                    end
                end
          in
            walkK 0
          end

      | Instrument.FxOption {
          baseCcy, quoteCcy, volSurfaceId, optionKind, exercise, barrier,
          notionalBase, strike, expiryDate, deliveryDate
        } =>
          if not (isVanillaFxOption (exercise, barrier)) then evalViaLsm ()
          else
            let
              val hcDom = getHwCache quoteCcy
              val hcFor = getHwCache baseCcy
              val discDom = #discBase hcDom
              val discFor = #discBase hcFor
              val surf = Market.volSurface (market, volSurfaceId)
              val volDc = VolSurface.dayCount surf
              val signedN = trSign * notionalBase
              val kExpIdx =
                if CivilDate.compare (expiryDate, asOf) = LESS then ~1
                else findStepNearest (dates, expiryDate)
              fun walkK k =
                if k >= numSteps then ()
                else
                  let
                    val dk = Vector.sub (dates, k)
                  in
                    if CivilDate.compare (dk, deliveryDate) = GREATER orelse CivilDate.compare (expiryDate, asOf) = LESS then
                      walkK (k + 1)
                    else
                      case CivilDate.compare (dk, expiryDate) of
                        LESS =>
                          let
                            val tau = Real.max (1.0e~12, safeYearFrac (whereName, volDc, dk, expiryDate))
                            val (aDExp, bDExp) = precomputeBondCoeff (hcDom, discDom, asOf, dates, times, k, expiryDate)
                            val (aFExp, bFExp) = precomputeBondCoeff (hcFor, discFor, asOf, dates, times, k, expiryDate)
                            val (aDDel, bDDel) = precomputeBondCoeff (hcDom, discDom, asOf, dates, times, k, deliveryDate)
                            fun fillP p =
                              if p >= numPaths then ()
                              else
                                let
                                  val spot = MonteCarlo.fxSpotAt cube {base = baseCcy, quote = quoteCcy, stepIdx = k, pathIdx = p}
                                  val pDomExp = evalBondWithCoeff (cube, hcDom, discDom, dates, k, p, expiryDate, aDExp, bDExp, numPaths)
                                  val pForExp = evalBondWithCoeff (cube, hcFor, discFor, dates, k, p, expiryDate, aFExp, bFExp, numPaths)
                                  val pDomDel =
                                    if deliveryDate = expiryDate then pDomExp
                                    else evalBondWithCoeff (cube, hcDom, discDom, dates, k, p, deliveryDate, aDDel, bDDel, numPaths)
                                  val settleAdj = pDomDel / pDomExp
                                  val fwd = spot * pForExp / pDomExp
                                  val vol =
                                    (VolSurface.impliedVolBlack surf {expiry = tau, forward = fwd, strike = strike})
                                    handle Money.FinanceError _ =>
                                      VolSurface.impliedVolBlack surf {expiry = tau, forward = fwd, strike = fwd}
                                  val px = bsmDfPrice (optionKind, spot, strike, pDomExp, pForExp, vol, tau)
                                  val v = signedN * settleAdj * px * fxToRep (quoteCcy, k, p)
                                in
                                  Array.update (trPreRow, p, v);
                                  fillP (p + 1)
                                end
                          in
                            fillP 0;
                            commitRow (k, true);
                            walkK (k + 1)
                          end
                      | _ =>
                          (* At expiryDate or in (expiryDate, deliveryDate]: realized intrinsic discounted to dk. *)
                          let
                            val (aDDel, bDDel) = precomputeBondCoeff (hcDom, discDom, asOf, dates, times, k, deliveryDate)
                            val isAtDel = (dk = deliveryDate)
                            fun fillP p =
                              if p >= numPaths then ()
                              else
                                let
                                  val spotExp = MonteCarlo.fxSpotAt cube {
                                    base = baseCcy, quote = quoteCcy, stepIdx = kExpIdx, pathIdx = p
                                  }
                                  val pay = payoffScalar (optionKind, spotExp, strike)
                                  val dfDel = evalBondWithCoeff (cube, hcDom, discDom, dates, k, p, deliveryDate, aDDel, bDDel, numPaths)
                                  val v = signedN * pay * dfDel * fxToRep (quoteCcy, k, p)
                                in
                                  Array.update (trPreRow, p, v);
                                  fillP (p + 1)
                                end
                          in
                            fillP 0;
                            commitRow (k, not isAtDel);
                            walkK (k + 1)
                          end
                  end
            in
              walkK 0
            end

      | Instrument.EquitySpot {ticker, shares} =>
          let
            val eq = Market.equity (market, ticker)
            val eqCcy = #currency eq
            val signedSh = trSign * shares
            fun walkK k =
              if k >= numSteps then ()
              else
                let
                  fun fillP p =
                    if p >= numPaths then ()
                    else
                      let
                        val s = MonteCarlo.equitySpotAt cube {ticker = ticker, stepIdx = k, pathIdx = p}
                        val v = signedSh * s * fxToRep (eqCcy, k, p)
                      in
                        Array.update (trPreRow, p, v);
                        fillP (p + 1)
                      end
                in
                  fillP 0;
                  commitRow (k, true);
                  walkK (k + 1)
                end
          in
            walkK 0
          end

      | Instrument.EquityOption {
          ticker, optionKind, exercise, barrier, asian,
          contracts, strike, expiryDate, settlementDate
        } =>
          if not (isVanillaEqOption (exercise, barrier, asian)) then evalViaLsm ()
          else
            let
              val eq = Market.equity (market, ticker)
              val eqCcy = #currency eq
              val hc = getHwCache eqCcy
              val discEq = Market.yieldCurve (market, #discountCurveId eq)
              val discDc = YieldCurve.dayCount discEq
              val surf = Market.volSurface (market, #volSurfaceId eq)
              val qCont = #dividendYield eq
              val divs = #discreteDividends eq
              val signedC = trSign * contracts
              val kExpIdx =
                if CivilDate.compare (expiryDate, asOf) = LESS then ~1
                else findStepNearest (dates, expiryDate)
              fun walkK k =
                if k >= numSteps then ()
                else
                  let
                    val dk = Vector.sub (dates, k)
                  in
                    if CivilDate.compare (dk, settlementDate) = GREATER orelse CivilDate.compare (expiryDate, asOf) = LESS then
                      walkK (k + 1)
                    else
                      case CivilDate.compare (dk, expiryDate) of
                        LESS =>
                          let
                            val tau = Real.max (1.0e~12, safeYearFrac (whereName, discDc, dk, expiryDate))
                            val dfQ = Math.exp (~qCont * tau)
                            val (aExp, bExp) = precomputeBondCoeff (hc, discEq, asOf, dates, times, k, expiryDate)
                            val (aSet, bSet) = precomputeBondCoeff (hc, discEq, asOf, dates, times, k, settlementDate)
                            val remDivs =
                              List.mapPartial (fn {exDate, cashAmount} =>
                                if cashAmount > 0.0
                                   andalso CivilDate.compare (exDate, dk) = GREATER
                                   andalso CivilDate.compare (exDate, expiryDate) <> GREATER
                                then
                                  let val (aD, bD) = precomputeBondCoeff (hc, discEq, asOf, dates, times, k, exDate)
                                  in SOME (exDate, cashAmount, aD, bD) end
                                else NONE) divs
                            fun fillP p =
                              if p >= numPaths then ()
                              else
                                let
                                  val spot = MonteCarlo.equitySpotAt cube {ticker = ticker, stepIdx = k, pathIdx = p}
                                  val pExp = evalBondWithCoeff (cube, hc, discEq, dates, k, p, expiryDate, aExp, bExp, numPaths)
                                  val pSet =
                                    if settlementDate = expiryDate then pExp
                                    else evalBondWithCoeff (cube, hc, discEq, dates, k, p, settlementDate, aSet, bSet, numPaths)
                                  val settleAdj = pSet / pExp
                                  val pvDivs =
                                    List.foldl (fn ((exD, cash, aD, bD), acc) =>
                                      acc + cash * evalBondWithCoeff (cube, hc, discEq, dates, k, p, exD, aD, bD, numPaths))
                                      0.0 remDivs
                                  val escrowSpot =
                                    if pvDivs <= 0.0 then spot
                                    else Real.max (1.0e~8 * spot, spot - pvDivs / dfQ)
                                  val fwd = Real.max (1.0e~12, escrowSpot * dfQ / pExp)
                                  val vol =
                                    (VolSurface.impliedVolBlack surf {expiry = tau, forward = fwd, strike = strike})
                                    handle Money.FinanceError _ =>
                                      VolSurface.impliedVolBlack surf {expiry = tau, forward = fwd, strike = fwd}
                                  val px = bsmDfPrice (optionKind, escrowSpot, strike, pExp, dfQ, vol, tau)
                                  val v = signedC * settleAdj * px * fxToRep (eqCcy, k, p)
                                in
                                  Array.update (trPreRow, p, v);
                                  fillP (p + 1)
                                end
                          in
                            fillP 0;
                            commitRow (k, true);
                            walkK (k + 1)
                          end
                      | _ =>
                          let
                            val (aSet, bSet) = precomputeBondCoeff (hc, discEq, asOf, dates, times, k, settlementDate)
                            val isAtSet = (dk = settlementDate)
                            fun fillP p =
                              if p >= numPaths then ()
                              else
                                let
                                  val spotExp = MonteCarlo.equitySpotAt cube {ticker = ticker, stepIdx = kExpIdx, pathIdx = p}
                                  val pay = payoffScalar (optionKind, spotExp, strike)
                                  val dfSet = evalBondWithCoeff (cube, hc, discEq, dates, k, p, settlementDate, aSet, bSet, numPaths)
                                  val v = signedC * pay * dfSet * fxToRep (eqCcy, k, p)
                                in
                                  Array.update (trPreRow, p, v);
                                  fillP (p + 1)
                                end
                          in
                            fillP 0;
                            commitRow (k, not isAtSet);
                            walkK (k + 1)
                          end
                  end
            in
              walkK 0
            end

      | Instrument.Bond {currency, notional, maturityDate, discountCurveId, issuerEntityId, coupon, ...} =>
          let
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
                if defaultDate = asOf then
                  let
                    val v0 = trSign * realizedRecovery * notional * fxToRep (currency, 0, 0)
                    fun fillP p =
                      if p >= numPaths then ()
                      else (Array.update (trPreRow, p, v0); fillP (p + 1))
                  in
                    fillP 0;
                    commitRow (0, false)
                  end
                else ()
            | NONE =>
                let
                  val hc = getHwCache currency
                  val discCurve = Market.yieldCurve (market, discountCurveId)
                  val ccOpt =
                    case issuerEntityId of
                      NONE => NONE
                    | SOME eid => SOME (eid, Market.creditCurve (market, eid))
                  val signedN = trSign * notional
                  val (redempDate, fixedFlows, floatFlows) =
                    case coupon of
                      Instrument.ZeroCouponBond => (maturityDate, [], [])
                    | Instrument.FixedCouponBond {couponRate, schedule, dayCount} =>
                        let
                          val ps = schedulePeriods (whereName, schedule)
                          val rDate =
                            case listLastOpt ps of SOME (_, e) => e | NONE => maturityDate
                          val fs = List.map (fn (s, e) =>
                            (e, signedN * couponRate * safeYearFrac (whereName, dayCount, s, e))) ps
                        in
                          (rDate, fs, [])
                        end
                    | Instrument.FloatingRateBond {indexCurveId, indexName, spreadBps, schedule, dayCount} =>
                        let
                          val ps = schedulePeriods (whereName, schedule)
                          val projCurve = Market.yieldCurve (market, indexCurveId)
                          val sp = spreadBps * 1.0e~4
                          val rDate =
                            case listLastOpt ps of SOME (_, e) => e | NONE => maturityDate
                          val fs = List.map (fn (s, e) =>
                            let
                              val alpha = safeYearFrac (whereName, dayCount, s, e)
                              val histOpt =
                                if CivilDate.compare (s, asOf) = LESS then
                                  SOME (Market.requireFixing (fixings, indexName, s))
                                else NONE
                            in
                              (s, e, alpha, sp, projCurve, histOpt)
                            end) ps
                        in
                          (rDate, [], fs)
                        end
                  (* Exact t = 0 dirty PV via Pricing.bondMetrics when risky (matches recovery integral exactly). *)
                  val exactT0Opt : real option =
                    case ccOpt of
                      NONE => NONE
                    | SOME _ =>
                        let
                          val bm = Pricing.bondMetrics {market = market, fixings = fixings} inst
                        in
                          SOME (trSign * #amount (#npv bm) * fxToRep (currency, 0, 0))
                        end
                  fun walkK k =
                    if k >= numSteps then ()
                    else
                      let
                        val dk = Vector.sub (dates, k)
                      in
                        if CivilDate.compare (dk, redempDate) = GREATER then
                          walkK (k + 1)
                        else if k = 0 andalso Option.isSome exactT0Opt then
                          let
                            val v0 = Option.valOf exactT0Opt
                            fun fillP p =
                              if p >= numPaths then ()
                              else (Array.update (trPreRow, p, v0); fillP (p + 1))
                          in
                            fillP 0;
                            commitRow (0, CivilDate.compare (dk, redempDate) = LESS);
                            walkK 1
                          end
                        else
                          let
                            val isAtMat = (dk = redempDate)
                            val sK =
                              case ccOpt of
                                NONE => 1.0
                              | SOME (_, cc) => CreditCurve.survival (cc, dk)
                            fun condSurv d =
                              case ccOpt of
                                NONE => 1.0
                              | SOME (_, cc) =>
                                  if sK <= 1.0e~15 then 0.0
                                  else CreditCurve.survival (cc, d) / sK
                            val (aRed, bRed) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, redempDate)
                            val sRed = condSurv redempDate
                            val activeFixed =
                              List.mapPartial (fn (endD, amt) =>
                                if (k = 0 andalso CivilDate.compare (endD, dk) <> LESS)
                                   orelse (k > 0 andalso CivilDate.compare (endD, dk) = GREATER)
                                then
                                  let val (a, b) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, endD)
                                  in SOME (endD, amt * condSurv endD, a, b) end
                                else NONE) fixedFlows
                            val activeFloat =
                              List.mapPartial (fn (sD, eD, alpha, sp, pCurve, histOpt) =>
                                if (k = 0 andalso CivilDate.compare (eD, dk) <> LESS)
                                   orelse (k > 0 andalso CivilDate.compare (eD, dk) = GREATER)
                                then
                                  let
                                    val (aPay, bPay) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, eD)
                                    val kReset =
                                      if Option.isSome histOpt then ~1
                                      else if CivilDate.compare (sD, dk) = LESS then findStepFloor (dates, sD)
                                      else k
                                    val (aP1, bP1) =
                                      if kReset < 0 then (1.0, 0.0)
                                      else precomputeBondCoeff (hc, pCurve, asOf, dates, times, kReset, sD)
                                    val (aP2, bP2) =
                                      if kReset < 0 then (1.0, 0.0)
                                      else precomputeBondCoeff (hc, pCurve, asOf, dates, times, kReset, eD)
                                  in
                                    SOME (sD, eD, alpha, sp, pCurve, histOpt, kReset, condSurv eD,
                                          aPay, bPay, aP1, bP1, aP2, bP2)
                                  end
                                else NONE) floatFlows
                            (* Precompute discrete conditional recovery buckets for risky bonds at k > 0. *)
                            val recovBuckets : (CivilDate.t * real * real * real) list =
                              case ccOpt of
                                NONE => []
                              | SOME (_, cc) =>
                                  let
                                    val recovAmt = signedN * CreditCurve.recoveryRate cc
                                    fun buildRec (j, prevD, prevS, acc) =
                                      if CivilDate.compare (prevD, redempDate) <> LESS then List.rev acc
                                      else
                                        let
                                          val nextD =
                                            if j < numSteps andalso CivilDate.compare (Vector.sub (dates, j), redempDate) = LESS then
                                              Vector.sub (dates, j)
                                            else redempDate
                                          val nextS = condSurv nextD
                                          val dPd = Real.max (0.0, prevS - nextS)
                                          val (aM, bM) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, nextD)
                                        in
                                          buildRec (j + 1, nextD, nextS, (nextD, recovAmt * dPd, aM, bM) :: acc)
                                        end
                                  in
                                    buildRec (k + 1, dk, 1.0, [])
                                  end
                            fun fillP p =
                              if p >= numPaths then ()
                              else
                                let
                                  val isDef =
                                    case ccOpt of
                                      NONE => false
                                    | SOME (eid, _) =>
                                        k > 0 andalso MonteCarlo.defaultedByAt cube {entityId = eid, stepIdx = k, pathIdx = p}
                                  val v =
                                    if isDef then 0.0
                                    else
                                      let
                                        val redPv =
                                          signedN * sRed * evalBondWithCoeff (cube, hc, discCurve, dates, k, p, redempDate, aRed, bRed, numPaths)
                                        val fixPv =
                                          List.foldl (fn ((eD, amtS, a, b), acc) =>
                                            acc + amtS * evalBondWithCoeff (cube, hc, discCurve, dates, k, p, eD, a, b, numPaths))
                                            0.0 activeFixed
                                        val fltPv =
                                          List.foldl (fn ((sD, eD, alpha, sp, pCurve, histOpt, kR, sE, aPay, bPay, a1, b1, a2, b2), acc) =>
                                            let
                                              val rFlt =
                                                case histOpt of
                                                  SOME rH => rH
                                                | NONE =>
                                                    let
                                                      val p1 = evalBondWithCoeff (cube, hc, pCurve, dates, kR, p, sD, a1, b1, numPaths)
                                                      val p2 = evalBondWithCoeff (cube, hc, pCurve, dates, kR, p, eD, a2, b2, numPaths)
                                                    in
                                                      (p1 / p2 - 1.0) / alpha
                                                    end
                                              val dfPay = evalBondWithCoeff (cube, hc, discCurve, dates, k, p, eD, aPay, bPay, numPaths)
                                            in
                                              acc + signedN * (rFlt + sp) * alpha * dfPay * sE
                                            end) 0.0 activeFloat
                                        val recPv =
                                          List.foldl (fn ((dM, wM, aM, bM), acc) =>
                                            acc + wM * evalBondWithCoeff (cube, hc, discCurve, dates, k, p, dM, aM, bM, numPaths))
                                            0.0 recovBuckets
                                      in
                                        (redPv + fixPv + fltPv + recPv) * fxToRep (currency, k, p)
                                      end
                                in
                                  Array.update (trPreRow, p, v);
                                  fillP (p + 1)
                                end
                          in
                            fillP 0;
                            commitRow (k, not isAtMat);
                            walkK (k + 1)
                          end
                      end
                in
                  walkK 0
                end
          end

      | Instrument.InterestRateSwap {
          currency, side, notional, notionalSchedule, fixedRate,
          fixedSchedule, fixedDayCount, floatSchedule, floatDayCount,
          discountCurveId, projectionCurveId, fixingIndexId, floatSpreadBps
        } =>
          let
            val hc = getHwCache currency
            val discCurve = Market.yieldCurve (market, discountCurveId)
            val projCurve = Market.yieldCurve (market, projectionCurveId)
            val spread = floatSpreadBps * 1.0e~4
            val sideSign =
              case side of
                Instrument.PayFixed => trSign
              | Instrument.ReceiveFixed => ~trSign
            val fixedPs =
              List.map (fn (sD, eD) =>
                let
                  val alpha = safeYearFrac (whereName, fixedDayCount, sD, eD)
                  val n = lookupNotional (notional, notionalSchedule, sD)
                in
                  (eD, n * fixedRate * alpha)
                end) (schedulePeriods (whereName, fixedSchedule))
            val floatPs =
              List.map (fn (sD, eD) =>
                let
                  val alpha = safeYearFrac (whereName, floatDayCount, sD, eD)
                  val n = lookupNotional (notional, notionalSchedule, sD)
                  val histOpt =
                    if CivilDate.compare (sD, asOf) = LESS then
                      SOME (Market.requireFixing (fixings, fixingIndexId, sD))
                    else NONE
                in
                  (sD, eD, alpha, n, histOpt)
                end) (schedulePeriods (whereName, floatSchedule))
            fun walkK k =
              if k >= numSteps then ()
              else
                let
                  val dk = Vector.sub (dates, k)
                  val activeFixed =
                    List.mapPartial (fn (eD, cAmt) =>
                      if (k = 0 andalso CivilDate.compare (eD, dk) <> LESS)
                         orelse (k > 0 andalso CivilDate.compare (eD, dk) = GREATER)
                      then
                        let val (a, b) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, eD)
                        in SOME (eD, cAmt, a, b) end
                      else NONE) fixedPs
                  val activeFloat =
                    List.mapPartial (fn (sD, eD, alpha, n, histOpt) =>
                      if (k = 0 andalso CivilDate.compare (eD, dk) <> LESS)
                         orelse (k > 0 andalso CivilDate.compare (eD, dk) = GREATER)
                      then
                        let
                          val (aPay, bPay) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, eD)
                          val kReset =
                            if Option.isSome histOpt then ~1
                            else if CivilDate.compare (sD, dk) = LESS then findStepFloor (dates, sD)
                            else k
                          val (a1, b1) =
                            if kReset < 0 then (1.0, 0.0)
                            else precomputeBondCoeff (hc, projCurve, asOf, dates, times, kReset, sD)
                          val (a2, b2) =
                            if kReset < 0 then (1.0, 0.0)
                            else precomputeBondCoeff (hc, projCurve, asOf, dates, times, kReset, eD)
                        in
                          SOME (sD, eD, alpha, n, histOpt, kReset, aPay, bPay, a1, b1, a2, b2)
                        end
                      else NONE) floatPs
                in
                  if List.null activeFixed andalso List.null activeFloat then
                    walkK (k + 1)
                  else
                    let
                      fun fillP p =
                        if p >= numPaths then ()
                        else
                          let
                            val fixPv =
                              List.foldl (fn ((eD, cAmt, a, b), acc) =>
                                acc + cAmt * evalBondWithCoeff (cube, hc, discCurve, dates, k, p, eD, a, b, numPaths))
                                0.0 activeFixed
                            val fltPv =
                              List.foldl (fn ((sD, eD, alpha, n, histOpt, kR, aPay, bPay, a1, b1, a2, b2), acc) =>
                                let
                                  val rFlt =
                                    case histOpt of
                                      SOME rH => rH
                                    | NONE =>
                                        let
                                          val p1 = evalBondWithCoeff (cube, hc, projCurve, dates, kR, p, sD, a1, b1, numPaths)
                                          val p2 = evalBondWithCoeff (cube, hc, projCurve, dates, kR, p, eD, a2, b2, numPaths)
                                        in
                                          (p1 / p2 - 1.0) / alpha
                                        end
                                  val dfPay = evalBondWithCoeff (cube, hc, discCurve, dates, k, p, eD, aPay, bPay, numPaths)
                                in
                                  acc + n * (rFlt + spread) * alpha * dfPay
                                end) 0.0 activeFloat
                            val v = sideSign * (fltPv - fixPv) * fxToRep (currency, k, p)
                          in
                            Array.update (trPreRow, p, v);
                            fillP (p + 1)
                          end
                    in
                      fillP 0;
                      commitRow (k, true);
                      walkK (k + 1)
                    end
                end
          in
            walkK 0
          end

      | Instrument.Swaption {optionSide, expiryDate, volSurfaceId, volQuoteType, underlyingSwap} =>
          let
            val ccy = #currency underlyingSwap
            val hc = getHwCache ccy
            val discCurve = Market.yieldCurve (market, #discountCurveId underlyingSwap)
            val projCurve = Market.yieldCurve (market, #projectionCurveId underlyingSwap)
            val surf = Market.volSurface (market, volSurfaceId)
            val volDc = VolSurface.dayCount surf
            val n = #notional underlyingSwap
            val strikeRate = #strikeRate underlyingSwap
            val optKind =
              case optionSide of
                Instrument.PayFixed => Instrument.Call
              | Instrument.ReceiveFixed => Instrument.Put
            val fixedPs =
              List.mapPartial (fn (sD, eD) =>
                if CivilDate.compare (eD, expiryDate) <> GREATER then NONE
                else SOME (eD, n * safeYearFrac (whereName, #fixedDayCount underlyingSwap, sD, eD)))
                (schedulePeriods (whereName, #fixedSchedule underlyingSwap))
            val floatPs =
              List.mapPartial (fn (sD, eD) =>
                if CivilDate.compare (eD, expiryDate) <> GREATER then NONE
                else
                  let
                    val obsD = CivilDate.max (sD, expiryDate)
                    val alpha = safeYearFrac (whereName, #floatDayCount underlyingSwap, sD, eD)
                    val alphaObs = safeYearFrac (whereName, #floatDayCount underlyingSwap, obsD, eD)
                  in
                    SOME (obsD, eD, alpha, alphaObs)
                  end)
                (schedulePeriods (whereName, #floatSchedule underlyingSwap))
            fun walkK k =
              if k >= numSteps then ()
              else
                let
                  val dk = Vector.sub (dates, k)
                in
                  case CivilDate.compare (dk, expiryDate) of
                    GREATER => walkK (k + 1)
                  | cmp =>
                      let
                        val isAtExp = (cmp = EQUAL)
                        val tau =
                          if isAtExp then 0.0
                          else Real.max (1.0e~12, safeYearFrac (whereName, volDc, dk, expiryDate))
                        val fixPre =
                          List.map (fn (eD, w) =>
                            let val (a, b) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, eD)
                            in (eD, w, a, b) end) fixedPs
                        val fltPre =
                          List.map (fn (obsD, eD, alpha, alphaObs) =>
                            let
                              val (aPay, bPay) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, eD)
                              val (a1, b1) = precomputeBondCoeff (hc, projCurve, asOf, dates, times, k, obsD)
                              val (a2, b2) = precomputeBondCoeff (hc, projCurve, asOf, dates, times, k, eD)
                            in
                              (obsD, eD, alpha, alphaObs, aPay, bPay, a1, b1, a2, b2)
                            end) floatPs
                        fun fillP p =
                          if p >= numPaths then ()
                          else
                            let
                              val annuity =
                                List.foldl (fn ((eD, w, a, b), acc) =>
                                  acc + w * evalBondWithCoeff (cube, hc, discCurve, dates, k, p, eD, a, b, numPaths))
                                  0.0 fixPre
                              val floatPv =
                                List.foldl (fn ((obsD, eD, alpha, alphaObs, aPay, bPay, a1, b1, a2, b2), acc) =>
                                  let
                                    val p1 = evalBondWithCoeff (cube, hc, projCurve, dates, k, p, obsD, a1, b1, numPaths)
                                    val p2 = evalBondWithCoeff (cube, hc, projCurve, dates, k, p, eD, a2, b2, numPaths)
                                    val fwd = (p1 / p2 - 1.0) / alphaObs
                                    val dfPay = evalBondWithCoeff (cube, hc, discCurve, dates, k, p, eD, aPay, bPay, numPaths)
                                  in
                                    acc + n * alpha * fwd * dfPay
                                  end) 0.0 fltPre
                              val nativePv =
                                if annuity <= 1.0e~30 then 0.0
                                else
                                  let
                                    val fwdRate = floatPv / annuity
                                  in
                                    if isAtExp then annuity * payoffScalar (optKind, fwdRate, strikeRate)
                                    else
                                      case volQuoteType of
                                        VolSurface.LognormalBlack =>
                                          if fwdRate <= 0.0 orelse strikeRate <= 0.0 then
                                            annuity * payoffScalar (optKind, fwdRate, strikeRate)
                                          else
                                            let
                                              val vol =
                                                (VolSurface.impliedVolBlack surf {expiry = tau, forward = fwdRate, strike = strikeRate})
                                                handle Money.FinanceError _ =>
                                                  VolSurface.impliedVolBlack surf {expiry = tau, forward = fwdRate, strike = fwdRate}
                                            in
                                              black76Price (optKind, fwdRate, strikeRate, annuity, vol, tau)
                                            end
                                      | VolSurface.NormalBachelier =>
                                          let
                                            val nVol =
                                              (VolSurface.impliedVolNormal surf {expiry = tau, forward = fwdRate, strike = strikeRate})
                                              handle Money.FinanceError _ =>
                                                VolSurface.impliedVolNormal surf {expiry = tau, forward = fwdRate, strike = fwdRate}
                                          in
                                            bachelierPrice (optKind, fwdRate, strikeRate, annuity, nVol, tau)
                                          end
                                  end
                              val v = trSign * nativePv * fxToRep (ccy, k, p)
                            in
                              Array.update (trPreRow, p, v);
                              fillP (p + 1)
                            end
                      in
                        fillP 0;
                        commitRow (k, not isAtExp);
                        walkK (k + 1)
                      end
                end
          in
            walkK 0
          end

      | Instrument.CapFloor {
          currency, kind, notional, strikeRate, schedule, dayCount,
          discountCurveId, projectionCurveId, volSurfaceId, volQuoteType, fixingIndexId
        } =>
          let
            val hc = getHwCache currency
            val discCurve = Market.yieldCurve (market, discountCurveId)
            val projCurve = Market.yieldCurve (market, projectionCurveId)
            val surf = Market.volSurface (market, volSurfaceId)
            val volDc = VolSurface.dayCount surf
            val optKind =
              case kind of Instrument.Cap => Instrument.Call | Instrument.Floor => Instrument.Put
            val signedN = trSign * notional
            val periods =
              List.map (fn (sD, eD) =>
                let
                  val alpha = safeYearFrac (whereName, dayCount, sD, eD)
                  val histOpt =
                    if CivilDate.compare (sD, asOf) = LESS then
                      SOME (Market.requireFixing (fixings, fixingIndexId, sD))
                    else NONE
                in
                  (sD, eD, alpha, histOpt)
                end) (schedulePeriods (whereName, schedule))
            fun walkK k =
              if k >= numSteps then ()
              else
                let
                  val dk = Vector.sub (dates, k)
                  val active =
                    List.mapPartial (fn (sD, eD, alpha, histOpt) =>
                      if (k = 0 andalso CivilDate.compare (eD, dk) <> LESS)
                         orelse (k > 0 andalso CivilDate.compare (eD, dk) = GREATER)
                      then
                        let
                          val (aPay, bPay) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, eD)
                          val alreadyReset = Option.isSome histOpt orelse CivilDate.compare (sD, dk) <> GREATER
                          val kR =
                            if Option.isSome histOpt then ~1
                            else if CivilDate.compare (sD, dk) = LESS then findStepFloor (dates, sD)
                            else k
                          val tReset =
                            if alreadyReset then 0.0
                            else Real.max (1.0e~12, safeYearFrac (whereName, volDc, dk, sD))
                          val (a1, b1) =
                            if kR < 0 then (1.0, 0.0)
                            else precomputeBondCoeff (hc, projCurve, asOf, dates, times, kR, sD)
                          val (a2, b2) =
                            if kR < 0 then (1.0, 0.0)
                            else precomputeBondCoeff (hc, projCurve, asOf, dates, times, kR, eD)
                        in
                          SOME (sD, eD, alpha, histOpt, alreadyReset, kR, tReset, aPay, bPay, a1, b1, a2, b2)
                        end
                      else NONE) periods
                in
                  if List.null active then walkK (k + 1)
                  else
                    let
                      fun fillP p =
                        if p >= numPaths then ()
                        else
                          let
                            val nativePv =
                              List.foldl (fn ((sD, eD, alpha, histOpt, alreadyReset, kR, tReset, aPay, bPay, a1, b1, a2, b2), acc) =>
                                let
                                  val dfPay = evalBondWithCoeff (cube, hc, discCurve, dates, k, p, eD, aPay, bPay, numPaths)
                                  val fwd =
                                    case histOpt of
                                      SOME rH => rH
                                    | NONE =>
                                        let
                                          val p1 = evalBondWithCoeff (cube, hc, projCurve, dates, kR, p, sD, a1, b1, numPaths)
                                          val p2 = evalBondWithCoeff (cube, hc, projCurve, dates, kR, p, eD, a2, b2, numPaths)
                                        in
                                          (p1 / p2 - 1.0) / alpha
                                        end
                                  val dfScaled = signedN * alpha * dfPay
                                  val cfPv =
                                    if alreadyReset then dfScaled * payoffScalar (optKind, fwd, strikeRate)
                                    else
                                      case volQuoteType of
                                        VolSurface.LognormalBlack =>
                                          if fwd <= 0.0 orelse strikeRate <= 0.0 then
                                            dfScaled * payoffScalar (optKind, fwd, strikeRate)
                                          else
                                            let
                                              val vol =
                                                (VolSurface.impliedVolBlack surf {expiry = tReset, forward = fwd, strike = strikeRate})
                                                handle Money.FinanceError _ =>
                                                  VolSurface.impliedVolBlack surf {expiry = tReset, forward = fwd, strike = fwd}
                                            in
                                              black76Price (optKind, fwd, strikeRate, dfScaled, vol, tReset)
                                            end
                                      | VolSurface.NormalBachelier =>
                                          let
                                            val nVol =
                                              (VolSurface.impliedVolNormal surf {expiry = tReset, forward = fwd, strike = strikeRate})
                                              handle Money.FinanceError _ =>
                                                VolSurface.impliedVolNormal surf {expiry = tReset, forward = fwd, strike = fwd}
                                          in
                                            bachelierPrice (optKind, fwd, strikeRate, dfScaled, nVol, tReset)
                                          end
                                in
                                  acc + cfPv
                                end) 0.0 active
                            val v = nativePv * fxToRep (currency, k, p)
                          in
                            Array.update (trPreRow, p, v);
                            fillP (p + 1)
                          end
                    in
                      fillP 0;
                      commitRow (k, true);
                      walkK (k + 1)
                    end
                end
          in
            walkK 0
          end

      | Instrument.CreditDefaultSwap {
          referenceEntityId, currency, side, notional, runningCouponBps,
          schedule, dayCount, discountCurveId, upfrontAmount, upfrontDate, accruedOnDefault
        } =>
          let
            val histDefOpt =
              case Market.lookupDefault (fixings, referenceEntityId) of
                SOME (info as {defaultDate, ...}) =>
                  if CivilDate.compare (defaultDate, asOf) = GREATER then NONE
                  else SOME info
              | NONE => NONE
            val sideSign =
              case side of
                Instrument.ProtectionBuyer => trSign
              | Instrument.ProtectionSeller => ~trSign
          in
            case histDefOpt of
              SOME {defaultDate, realizedRecovery} =>
                if defaultDate = asOf then
                  let
                    val v0 = sideSign * (1.0 - realizedRecovery) * notional * fxToRep (currency, 0, 0)
                    fun fillP p =
                      if p >= numPaths then ()
                      else (Array.update (trPreRow, p, v0); fillP (p + 1))
                  in
                    fillP 0;
                    commitRow (0, false)
                  end
                else ()
            | NONE =>
                let
                  val hc = getHwCache currency
                  val discCurve = Market.yieldCurve (market, discountCurveId)
                  val cc = Market.creditCurve (market, referenceEntityId)
                  val lgd = 1.0 - CreditCurve.recoveryRate cc
                  val runSpread = runningCouponBps * 1.0e~4
                  val periods =
                    List.map (fn (sD, eD) =>
                      (sD, eD, safeYearFrac (whereName, dayCount, sD, eD)))
                      (schedulePeriods (whereName, schedule))
                  (* Exact t = 0 dirty NPV from Pricing.cdsMetrics (matches ISDA exact exponential quadrature). *)
                  val cm0 = Pricing.cdsMetrics {market = market, fixings = fixings} inst
                  val exactT0 = trSign * #amount (#npv cm0) * fxToRep (currency, 0, 0)
                  val uDate = case upfrontDate of SOME d => d | NONE => asOf
                  fun walkK k =
                    if k >= numSteps then ()
                    else if k = 0 then
                      let
                        fun fillP p =
                          if p >= numPaths then ()
                          else (Array.update (trPreRow, p, exactT0); fillP (p + 1))
                      in
                        fillP 0;
                        commitRow (0, true);
                        walkK 1
                      end
                    else
                      let
                        val dk = Vector.sub (dates, k)
                        val sK = CreditCurve.survival (cc, dk)
                        val active =
                          List.mapPartial (fn (sD, eD, alpha) =>
                            if CivilDate.compare (eD, dk) <> GREATER then NONE
                            else
                              let
                                val effS = CivilDate.max (sD, dk)
                                val sStart = if sK <= 1.0e~15 then 0.0 else CreditCurve.survival (cc, effS) / sK
                                val sEnd = if sK <= 1.0e~15 then 0.0 else CreditCurve.survival (cc, eD) / sK
                                val dPd = Real.max (0.0, sStart - sEnd)
                                val (aS, bS) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, effS)
                                val (aE, bE) = precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, eD)
                              in
                                SOME (effS, eD, alpha, sEnd, dPd, aS, bS, aE, bE)
                              end) periods
                        val hasUpf = not (Real.== (upfrontAmount, 0.0)) andalso CivilDate.compare (uDate, dk) = GREATER
                        val (aU, bU) =
                          if hasUpf then precomputeBondCoeff (hc, discCurve, asOf, dates, times, k, uDate)
                          else (0.0, 0.0)
                      in
                        if List.null active andalso not hasUpf then walkK (k + 1)
                        else
                          let
                            fun fillP p =
                              if p >= numPaths then ()
                              else
                                let
                                  val isDef = MonteCarlo.defaultedByAt cube {
                                    entityId = referenceEntityId, stepIdx = k, pathIdx = p
                                  }
                                  val v =
                                    if isDef then 0.0
                                    else
                                      let
                                        val (protLeg, premLeg) =
                                          List.foldl (fn ((effS, eD, alpha, sEnd, dPd, aS, bS, aE, bE), (prA, pmA)) =>
                                            let
                                              val dfS = evalBondWithCoeff (cube, hc, discCurve, dates, k, p, effS, aS, bS, numPaths)
                                              val dfE = evalBondWithCoeff (cube, hc, discCurve, dates, k, p, eD, aE, bE, numPaths)
                                              val dfMid = 0.5 * (dfS + dfE)
                                              val pr = notional * lgd * dfMid * dPd
                                              val pm =
                                                notional * runSpread * (
                                                  alpha * dfE * sEnd
                                                  + (if accruedOnDefault then 0.5 * alpha * dfMid * dPd else 0.0))
                                            in
                                              (prA + pr, pmA + pm)
                                            end) (0.0, 0.0) active
                                        val upfPv =
                                          if hasUpf then
                                            upfrontAmount * evalBondWithCoeff (cube, hc, discCurve, dates, k, p, uDate, aU, bU, numPaths)
                                          else 0.0
                                      in
                                        sideSign * (protLeg - premLeg - upfPv) * fxToRep (currency, k, p)
                                      end
                                in
                                  Array.update (trPreRow, p, v);
                                  fillP (p + 1)
                                end
                          in
                            fillP 0;
                            commitRow (k, true);
                            walkK (k + 1)
                          end
                      end
                in
                  walkK 0
                end
          end

      | Instrument.EquityBasketOption _ => evalViaLsm ()
      | Instrument.CustomContract _ => evalViaLsm ()
    end

  (* ---- CSA Collateral Dynamics with Variance-Preserving MPoR Interpolation ---- *)

  fun computeStepMeans (arr : real Array.array, numSteps : int, numPaths : int) : real vector =
    let
      val invP = 1.0 / Real.fromInt numPaths
    in
      Vector.tabulate (numSteps, fn k =>
        let
          val off = k * numPaths
          fun sumP (p, acc) =
            if p >= numPaths then acc
            else sumP (p + 1, acc + Array.sub (arr, off + p))
        in
          sumP (0, 0.0) * invP
        end)
    end

  (* Find bracket index j (0 <= j <= numSteps - 2) such that times[j] <= tTarget <= times[j+1]. *)
  fun findTimeBracket (times : real vector, tTarget : real) : int =
    let
      val n = Vector.length times
    in
      if n <= 1 orelse tTarget <= Vector.sub (times, 0) then 0
      else if tTarget >= Vector.sub (times, n - 1) then Int.max (0, n - 2)
      else
        let
          fun bsearch (lo, hi) =
            if hi - lo <= 1 then lo
            else
              let val mid = lo + (hi - lo) div 2
              in
                if tTarget < Vector.sub (times, mid) then bsearch (lo, mid)
                else bsearch (mid, hi)
              end
        in
          bsearch (0, n - 1)
        end
    end

  fun targetCsaCollateral (
      annex : Legal.csa,
      vLag : real,
      fxScale : real
    ) : real =
    let
      val thCpty = #thresholdCpty annex * fxScale
      val thOwn = #thresholdOwn annex * fxScale
      val ia = #independentAmount annex * fxScale
      val cptyCall = Real.max (vLag - thCpty, 0.0)
      val ownPost = Real.max ((~vLag) - thOwn, 0.0)
      val vm =
        case #postingDirection annex of
          Legal.TwoWay => cptyCall - ownPost
        | Legal.OneWayCounterpartyPosts => cptyCall
        | Legal.OneWayWePost => ~ownPost
    in
      vm + ia
    end

  fun applyMtaUpdate (
      annex : Legal.csa,
      cPrev : real,
      cTarget : real,
      fxScale : real
    ) : real =
    let
      val delta = cTarget - cPrev
    in
      if delta > 0.0 then
        if delta >= #mtaCpty annex * fxScale then cTarget else cPrev
      else if delta < 0.0 then
        if (~delta) >= #mtaOwn annex * fxScale then cTarget else cPrev
      else cPrev
    end

  fun computeLookbackTime (
      annex : Legal.csa,
      asOf : CivilDate.t,
      dk : CivilDate.t,
      tk : real
    ) : real =
    let
      val mporDays = #marginPeriodOfRiskDays annex
    in
      if mporDays <= 0 then tk
      else
        let
          val dLag =
            (BusinessCalendar.addBusinessDays (#marginCalendar annex, dk, ~mporDays))
            handle CivilDate.CalendarError _ =>
              CivilDate.addDays (dk, ~((mporDays * 7 + 4) div 5))
        in
          if CivilDate.compare (dLag, asOf) <> GREATER then 0.0
          else Real.min (tk, act365Frac (asOf, dLag))
        end
    end

  fun computeForwardMporTime (
      annex : Legal.csa,
      asOf : CivilDate.t,
      dk : CivilDate.t,
      tk : real,
      tMax : real
    ) : real =
    let
      val mporDays = #marginPeriodOfRiskDays annex
    in
      if mporDays <= 0 then tk
      else
        let
          val dFwd =
            (BusinessCalendar.addBusinessDays (#marginCalendar annex, dk, mporDays))
            handle CivilDate.CalendarError _ =>
              CivilDate.addDays (dk, (mporDays * 7 + 4) div 5)
        in
          Real.min (tMax, Real.max (tk, act365Frac (asOf, dFwd)))
        end
    end

  (* Simulate CSA collateral trajectory C_pre[k,p] and C_post[k,p] for a collateral pool,
     returning (cPrePool, cPostPool, dynamicImByStep). *)
  fun simulatePoolCsa {
      cube : MonteCarlo.scenario_cube,
      asOf : CivilDate.t,
      dates : CivilDate.t vector,
      times : real vector,
      repCcy : Money.currency,
      annex : Legal.csa,
      imQuantile : real,
      needMva : bool,
      vPrePool : real Array.array,
      vPostPool : real Array.array,
      scratchRow : real Array.array
    } : real Array.array * real Array.array * real vector =
    let
      val numSteps = Vector.length dates
      val numPaths = MonteCarlo.cubePaths cube
      val totalCells = numSteps * numPaths
      val csaCcy = #baseCurrency annex
      val mporDays = #marginPeriodOfRiskDays annex
      val cPre : real Array.array = Array.array (totalCells, 0.0)
      val cPost : real Array.array = Array.array (totalCells, 0.0)
      val cPrevArr : real Array.array = Array.array (numPaths, 0.0)
      val meansPost = computeStepMeans (vPostPool, numSteps, numPaths)
      val meansPre = computeStepMeans (vPrePool, numSteps, numPaths)

      fun fxCsa (k : int, p : int) : real =
        if csaCcy = repCcy then 1.0
        else MonteCarlo.fxSpotAt cube {base = csaCcy, quote = repCcy, stepIdx = k, pathIdx = p}

      (* Step k = 0: initial collateral balance in place at asOf. *)
      val () =
        let
          fun initP p =
            if p >= numPaths then ()
            else
              let
                val fx0 = fxCsa (0, p)
                val c0Pre = targetCsaCollateral (annex, Array.sub (vPrePool, p), fx0)
                val c0Post = targetCsaCollateral (annex, Array.sub (vPostPool, p), fx0)
              in
                Array.update (cPre, p, c0Pre);
                Array.update (cPost, p, c0Post);
                Array.update (cPrevArr, p, c0Post);
                initP (p + 1)
              end
        in
          initP 0
        end

      (* Steps k = 1..numSteps-1: variance-preserving Brownian-bridge MPoR lookback. *)
      fun walkK k =
        if k >= numSteps then ()
        else
          let
            val dk = Vector.sub (dates, k)
            val tk = Vector.sub (times, k)
            val off = k * numPaths
          in
            if mporDays <= 0 then
              let
                fun fillZeroMpor p =
                  if p >= numPaths then ()
                  else
                    let
                      val fxK = fxCsa (k, p)
                      val prevC = Array.sub (cPrevArr, p)
                      val tPre = targetCsaCollateral (annex, Array.sub (vPrePool, off + p), fxK)
                      val cPreK = applyMtaUpdate (annex, prevC, tPre, fxK)
                      val tPost = targetCsaCollateral (annex, Array.sub (vPostPool, off + p), fxK)
                      val cPostK = applyMtaUpdate (annex, prevC, tPost, fxK)
                    in
                      Array.update (cPre, off + p, cPreK);
                      Array.update (cPost, off + p, cPostK);
                      Array.update (cPrevArr, p, cPostK);
                      fillZeroMpor (p + 1)
                    end
              in
                fillZeroMpor 0;
                walkK (k + 1)
              end
            else
              let
                val tLag = computeLookbackTime (annex, asOf, dk, tk)
                val j = findTimeBracket (times, tLag)
                val tj = Vector.sub (times, j)
                val tj1 = Vector.sub (times, j + 1)
                val span = tj1 - tj
                val uRaw = if span <= 1.0e~15 then 0.0 else (tj1 - tLag) / span
                val u = Real.max (0.0, Real.min (1.0, uRaw))
                val sqrtU = Math.sqrt u
                val offJ = j * numPaths
                val offJ1 = (j + 1) * numPaths
                val usePreHi = (j + 1 = k)
                val hiArr = if usePreHi then vPrePool else vPostPool
                val muLo = Vector.sub (meansPost, j)
                val muHi = if usePreHi then Vector.sub (meansPre, j + 1) else Vector.sub (meansPost, j + 1)
                val muLag = muHi - u * (muHi - muLo)
                fun fillLag p =
                  if p >= numPaths then ()
                  else
                    let
                      val fxK = fxCsa (k, p)
                      val prevC = Array.sub (cPrevArr, p)
                      val vLo = Array.sub (vPostPool, offJ + p)
                      val vHi = Array.sub (hiArr, offJ1 + p)
                      val dVc = (vHi - muHi) - (vLo - muLo)
                      val vLag = (vHi - muHi) - sqrtU * dVc + muLag
                      val cTgt = targetCsaCollateral (annex, vLag, fxK)
                      val cHeld = applyMtaUpdate (annex, prevC, cTgt, fxK)
                      (* For post-settlement at k when a trade settles on dk, check if vPost differs. *)
                      val cHeldPost =
                        if Real.== (Array.sub (vPrePool, off + p), Array.sub (vPostPool, off + p)) then
                          cHeld
                        else if Real.== (Array.sub (vPostPool, off + p), 0.0) then 0.0
                        else cHeld
                    in
                      Array.update (cPre, off + p, cHeld);
                      Array.update (cPost, off + p, cHeldPost);
                      Array.update (cPrevArr, p, cHeldPost);
                      fillLag (p + 1)
                    end
              in
                fillLag 0;
                walkK (k + 1)
              end
          end
      val () = walkK 1

      (* Dynamic Initial Margin proxy for MVA: q_im quantile of |V(t_k + MPoR) - V(t_k)|. *)
      val tMax = Vector.sub (times, numSteps - 1)
      val imVec =
        if not needMva orelse mporDays <= 0 orelse numSteps <= 1 then
          Vector.tabulate (numSteps, fn _ => 0.0)
        else
          Vector.tabulate (numSteps, fn k =>
            if k >= numSteps - 1 then 0.0
            else
              let
                val dk = Vector.sub (dates, k)
                val tk = Vector.sub (times, k)
                val tFwd = computeForwardMporTime (annex, asOf, dk, tk, tMax)
              in
                if tFwd <= tk + 1.0e~12 then 0.0
                else
                  let
                    val j = findTimeBracket (times, tFwd)
                    val tj = Vector.sub (times, j)
                    val tj1 = Vector.sub (times, j + 1)
                    val span = tj1 - tj
                    val uRaw = if span <= 1.0e~15 then 0.0 else (tFwd - tj) / span
                    val u = Real.max (0.0, Real.min (1.0, uRaw))
                    val sqrtU = Math.sqrt u
                    val offK = k * numPaths
                    val offJ = j * numPaths
                    val offJ1 = (j + 1) * numPaths
                    val muLo = Vector.sub (meansPost, j)
                    val muHi = Vector.sub (meansPre, j + 1)
                    val muFwd = muLo + u * (muHi - muLo)
                    fun fillAbsDiff p =
                      if p >= numPaths then ()
                      else
                        let
                          val vK = Array.sub (vPostPool, offK + p)
                          val vLo = Array.sub (vPostPool, offJ + p)
                          val vHi = Array.sub (vPrePool, offJ1 + p)
                          val dVc = (vHi - muHi) - (vLo - muLo)
                          val vFwd = (vLo - muLo) + sqrtU * dVc + muFwd
                        in
                          Array.update (scratchRow, p, Real.abs (vFwd - vK));
                          fillAbsDiff (p + 1)
                        end
                  in
                    fillAbsDiff 0;
                    heapsortReals (scratchRow, numPaths);
                    Real.max (0.0, quantileSorted (scratchRow, numPaths, imQuantile))
                  end
              end)
    in
      (cPre, cPost, imVec)
    end

  (* ---- Exposure Profile Statistics Builder ---- *)

  fun buildExposureProfile {
      dates : CivilDate.t vector,
      yearFracs : real vector,
      numPaths : int,
      pfeQ1 : real,
      pfeQ2 : real,
      vArr : real Array.array,
      cArrOpt : real Array.array option,
      scratchRow : real Array.array
    } : exposure_profile =
    let
      val numSteps = Vector.length dates
      val invP = 1.0 / Real.fromInt numPaths
      val expMtM : real Array.array = Array.array (numSteps, 0.0)
      val epeArr : real Array.array = Array.array (numSteps, 0.0)
      val eneArr : real Array.array = Array.array (numSteps, 0.0)
      val effEpeArr : real Array.array = Array.array (numSteps, 0.0)
      val pfe1Arr : real Array.array = Array.array (numSteps, 0.0)
      val pfe2Arr : real Array.array = Array.array (numSteps, 0.0)
      val expCollArr : real Array.array = Array.array (numSteps, 0.0)

      fun walkK (k, runningMaxEpe) =
        if k >= numSteps then ()
        else
          let
            val off = k * numPaths
            fun scanP (p, sumE, sumPos, sumNeg, sumC) =
              if p >= numPaths then (sumE, sumPos, sumNeg, sumC)
              else
                let
                  val idx = off + p
                  val v = Array.sub (vArr, idx)
                  val c =
                    case cArrOpt of
                      NONE => 0.0
                    | SOME cA => Array.sub (cA, idx)
                  val e = v - c
                  val ePos = if e > 0.0 then e else 0.0
                  val eNeg = if e < 0.0 then ~e else 0.0
                in
                  Array.update (scratchRow, p, ePos);
                  scanP (p + 1, sumE + e, sumPos + ePos, sumNeg + eNeg, sumC + c)
                end
            val (sumE, sumPos, sumNeg, sumC) = scanP (0, 0.0, 0.0, 0.0, 0.0)
            val epeK = sumPos * invP
            val effK = Real.max (runningMaxEpe, epeK)
            val () = heapsortReals (scratchRow, numPaths)
            val p1 = quantileSorted (scratchRow, numPaths, pfeQ1)
            val p2 = quantileSorted (scratchRow, numPaths, pfeQ2)
          in
            Array.update (expMtM, k, sumE * invP);
            Array.update (epeArr, k, epeK);
            Array.update (eneArr, k, sumNeg * invP);
            Array.update (effEpeArr, k, effK);
            Array.update (pfe1Arr, k, p1);
            Array.update (pfe2Arr, k, p2);
            Array.update (expCollArr, k, sumC * invP);
            walkK (k + 1, effK)
          end
      val () = walkK (0, 0.0)
    in
      {
        dates = dates,
        yearFracs = yearFracs,
        expectedMtM = Array.vector expMtM,
        epe = Array.vector epeArr,
        ene = Array.vector eneArr,
        effectiveEpe = Array.vector effEpeArr,
        pfe1 = Array.vector pfe1Arr,
        pfe2 = Array.vector pfe2Arr,
        expectedCollateral = Array.vector expCollArr
      }
    end

  (* ---- Core Netting-Set Evaluation on a Pre-Simulated Scenario Cube ---- *)

  fun evaluatePortfolioOnCube {
      whereName : string,
      cfg : config,
      market : Market.t,
      simMarket : Market.t,
      fixings : Market.fixings,
      legalBook : Legal.book,
      cube : MonteCarlo.scenario_cube,
      dates : CivilDate.t vector,
      yearFracs : real vector,
      getHwCache : Money.currency -> hw_ccy_cache,
      pf : Instrument.portfolio
    } : portfolio_xva_report =
    let
      val repCcy = #reportingCurrency pf
      val ourP = #ourParty pf
      val asOf = Market.asOf market
      val numSteps = Vector.length dates
      val numPaths = MonteCarlo.cubePaths cube
      val invP = 1.0 / Real.fromInt numPaths
      val totalCells = numSteps * numPaths
      val trades = #trades pf
      val nTrades = Vector.length trades
    in
      if nTrades = 0 then
        {
          portfolioId = #id pf,
          reportingCurrency = repCcy,
          totals = zeroAmounts repCcy,
          unnettedEpePeak = 0.0,
          nettedUncollateralizedEpePeak = 0.0,
          collateralizedEpePeak = 0.0,
          nettingBenefitRatio = 0.0,
          nettingSets = Vector.fromList []
        }
      else
        let
          val tradeMap : (string, Instrument.trade) avl =
            Vector.foldl (fn (tr, acc) => avlInsert (String.compare, acc, #id tr, tr)) AvlEmpty trades
          val nettingSetsList = Legal.resolveNettingSets {
            asOf = asOf,
            ourParty = ourP,
            legalBook = legalBook,
            trades = Instrument.toLegalRefs pf
          }
          val ourPartyRec = Legal.party (legalBook, ourP)
          val ourCcOpt =
            case #mode cfg of
              UnilateralCva => tryOpt (fn () => Market.creditCurve (market, #creditCurveId ourPartyRec))
            | _ => SOME (Market.creditCurve (market, #creditCurveId ourPartyRec))
          val lgdOur =
            case ourCcOpt of
              SOME cc => 1.0 - CreditCurve.recoveryRate cc
            | NONE => 0.0
          val ourHistDef =
            case Market.lookupDefault (fixings, #creditCurveId ourPartyRec) of
              SOME {defaultDate, ...} => CivilDate.compare (defaultDate, asOf) <> GREATER
            | NONE => false
          val sFPos = #fundingSpreadPosBps ourPartyRec * 1.0e~4
          val sFNeg = #fundingSpreadNegBps ourPartyRec * 1.0e~4
          val discRep =
            case tryOpt (fn () => Market.discountCurveForCurrency (market, repCcy)) of
              SOME yc => yc
            | NONE => #discBase (getHwCache repCcy)
          val simCm = Market.correlations simMarket
          val ourWwrActive =
            #wrongWayCorrelation cfg
            andalso (#mode cfg <> UnilateralCva)
            andalso not ourHistDef
            andalso entityHasCreditCorrelation (simCm, #creditCurveId ourPartyRec)

          (* Pre-extract reporting numeraire M_rep(k, p) once for fast deflation. *)
          val invNumRep : real Array.array = Array.array (totalCells, 1.0)
          val () =
            let
              fun fillNum (k, p) =
                if k >= numSteps then ()
                else if p >= numPaths then fillNum (k + 1, 0)
                else
                  let
                    val mVal = MonteCarlo.numeraireAt cube {currency = repCcy, stepIdx = k, pathIdx = p}
                  in
                    Array.update (invNumRep, k * numPaths + p, 1.0 / mVal);
                    fillNum (k, p + 1)
                  end
            in
              fillNum (0, 0)
            end

          val p0RepVec = Vector.tabulate (numSteps, fn k => YieldCurve.discount (discRep, Vector.sub (dates, k)))
          val unnettedEpeSum : real Array.array = Array.array (numSteps, 0.0)
          val nettedUncolEpeSum : real Array.array = Array.array (numSteps, 0.0)
          val nettedColEpeSum : real Array.array = Array.array (numSteps, 0.0)
          val scratchRow : real Array.array = Array.array (numPaths, 0.0)
          val trPreRow : real Array.array = Array.array (numPaths, 0.0)
          val lsmDeg = #lsmPolynomialDegree (#model (#mc cfg))

          (* Precomputed survival probability of ourParty on the grid. *)
          val sOurGrid = Vector.tabulate (numSteps, fn k =>
            case #mode cfg of
              UnilateralCva => 1.0
            | _ =>
                if ourHistDef then 0.0
                else
                  (case ourCcOpt of
                     SOME cc => CreditCurve.survival (cc, Vector.sub (dates, k))
                   | NONE => 1.0))

          fun evalNettingSet (ns : Legal.netting_set) : netting_set_report =
            let
              val cptyRec = Legal.party (legalBook, #counterparty ns)
              val ccCpty = Market.creditCurve (market, #creditCurveId cptyRec)
              val lgdCpty = 1.0 - CreditCurve.recoveryRate ccCpty
              val cptyHistDef =
                case Market.lookupDefault (fixings, #creditCurveId cptyRec) of
                  SOME {defaultDate, ...} => CivilDate.compare (defaultDate, asOf) <> GREATER
                | NONE => false
              val cptyWwrActive =
                #wrongWayCorrelation cfg
                andalso not cptyHistDef
                andalso entityHasCreditCorrelation (simCm, #creditCurveId cptyRec)
              val sCptyGrid = Vector.tabulate (numSteps, fn k =>
                if cptyHistDef then 0.0
                else CreditCurve.survival (ccCpty, Vector.sub (dates, k)))

              val vPreNs : real Array.array = Array.array (totalCells, 0.0)
              val vPostNs : real Array.array = Array.array (totalCells, 0.0)
              val hasAnyCsa = List.exists (fn (pl : Legal.collateral_pool) => Option.isSome (#csa pl)) (#pools ns)
              val cPreNsOpt : real Array.array option =
                if hasAnyCsa then SOME (Array.array (totalCells, 0.0)) else NONE
              val cPostNsOpt : real Array.array option =
                if hasAnyCsa then SOME (Array.array (totalCells, 0.0)) else NONE

              val colvaRef : real ref = ref 0.0
              val mvaRef : real ref = ref 0.0
              val needFull = (#mode cfg = FullLinearXva)

              fun addArrInto (dst : real Array.array, src : real Array.array) : unit =
                let
                  fun go i =
                    if i >= totalCells then ()
                    else (Array.update (dst, i, Array.sub (dst, i) + Array.sub (src, i)); go (i + 1))
                in
                  go 0
                end

              (* Process each collateral pool inside this netting set. *)
              val () =
                List.app (fn (pl : Legal.collateral_pool) =>
                  let
                    val usePoolBufs = Option.isSome (#csa pl)
                    val vPreP = if usePoolBufs then Array.array (totalCells, 0.0) else vPreNs
                    val vPostP = if usePoolBufs then Array.array (totalCells, 0.0) else vPostNs
                    val () =
                      List.app (fn tid =>
                        let
                          val tr =
                            case avlFind (String.compare, tradeMap, tid) of
                              SOME t => t
                            | NONE => fail (whereName, "internal error: missing trade " ^ tid)
                        in
                          accumulateTradePaths {
                            whereName = whereName,
                            cube = cube,
                            market = simMarket,
                            fixings = fixings,
                            repCcy = repCcy,
                            ourParty = ourP,
                            lsmDegree = lsmDeg,
                            dates = dates,
                            times = yearFracs,
                            getHwCache = getHwCache,
                            tr = tr,
                            vPreAccum = vPreP,
                            vPostAccum = vPostP,
                            unnettedEpeSum = unnettedEpeSum,
                            trPreRow = trPreRow
                          }
                        end) (#tradeIds pl)
                  in
                    case #csa pl of
                      NONE => ()
                    | SOME annex =>
                        let
                          val () = addArrInto (vPreNs, vPreP)
                          val () = addArrInto (vPostNs, vPostP)
                          val (cPreP, cPostP, imVec) = simulatePoolCsa {
                            cube = cube,
                            asOf = asOf,
                            dates = dates,
                            times = yearFracs,
                            repCcy = repCcy,
                            annex = annex,
                            imQuantile = #mvaInitialMarginQuantile cfg,
                            needMva = needFull,
                            vPrePool = vPreP,
                            vPostPool = vPostP,
                            scratchRow = scratchRow
                          }
                          val () =
                            case cPreNsOpt of
                              SOME dst => addArrInto (dst, cPreP)
                            | NONE => ()
                          val () =
                            case cPostNsOpt of
                              SOME dst => addArrInto (dst, cPostP)
                            | NONE => ()
                          val () =
                            if needFull andalso numSteps > 1 then
                              let
                                val collCurve = Market.yieldCurve (market, #collateralCurveId annex)
                                val csaOis =
                                  case tryOpt (fn () => Market.discountCurveForCurrency (market, #baseCurrency annex)) of
                                    SOME yc => yc
                                  | NONE => discRep
                                val sameCurve = (YieldCurve.id collCurve = YieldCurve.id csaOis)
                                fun sumColMva (k, colAcc, mvaAcc) =
                                  if k >= numSteps then (colAcc, mvaAcc)
                                  else
                                    let
                                      val t0 = Vector.sub (yearFracs, k - 1)
                                      val t1 = Vector.sub (yearFracs, k)
                                      val dt = t1 - t0
                                      val tMid = 0.5 * (t0 + t1)
                                      val sOurMid = 0.5 * (Vector.sub (sOurGrid, k - 1) + Vector.sub (sOurGrid, k))
                                      val sCptyMid = 0.5 * (Vector.sub (sCptyGrid, k - 1) + Vector.sub (sCptyGrid, k))
                                      val jointSurv = sOurMid * sCptyMid
                                      val colStep =
                                        if sameCurve then 0.0
                                        else
                                          let
                                            val csaSpread =
                                              YieldCurve.instForwardAtTime (collCurve, tMid)
                                              - YieldCurve.instForwardAtTime (csaOis, tMid)
                                            val off0 = (k - 1) * numPaths
                                            val off1 = k * numPaths
                                            fun sumCDisc (p, acc) =
                                              if p >= numPaths then acc
                                              else
                                                let
                                                  val c0 = Array.sub (cPostP, off0 + p) * Array.sub (invNumRep, off0 + p)
                                                  val c1 = Array.sub (cPreP, off1 + p) * Array.sub (invNumRep, off1 + p)
                                                in
                                                  sumCDisc (p + 1, acc + 0.5 * (c0 + c1))
                                                end
                                            val cDiscMid = sumCDisc (0, 0.0) * invP
                                          in
                                            ~(jointSurv * csaSpread * cDiscMid * dt)
                                          end
                                      val im0 = Vector.sub (p0RepVec, k - 1) * Vector.sub (imVec, k - 1)
                                      val im1 = Vector.sub (p0RepVec, k) * Vector.sub (imVec, k)
                                      val mvaStep =
                                        ~(jointSurv * Real.max (0.0, sFPos) * 0.5 * (im0 + im1) * dt)
                                    in
                                      sumColMva (k + 1, colAcc + colStep, mvaAcc + mvaStep)
                                    end
                                val (cAdd, mAdd) = sumColMva (1, 0.0, 0.0)
                              in
                                colvaRef := !colvaRef + cAdd;
                                mvaRef := !mvaRef + mAdd
                              end
                            else ()
                        in
                          ()
                        end
                  end) (#pools ns)

              val uncollProfile = buildExposureProfile {
                dates = dates,
                yearFracs = yearFracs,
                numPaths = numPaths,
                pfeQ1 = #pfeQuantile1 cfg,
                pfeQ2 = #pfeQuantile2 cfg,
                vArr = vPreNs,
                cArrOpt = NONE,
                scratchRow = scratchRow
              }
              val collProfile =
                case cPreNsOpt of
                  NONE => uncollProfile
                | SOME _ =>
                    buildExposureProfile {
                      dates = dates,
                      yearFracs = yearFracs,
                      numPaths = numPaths,
                      pfeQ1 = #pfeQuantile1 cfg,
                      pfeQ2 = #pfeQuantile2 cfg,
                      vArr = vPreNs,
                      cArrOpt = cPreNsOpt,
                      scratchRow = scratchRow
                    }

              (* Accumulate portfolio-level netted EPE curves across netting sets. *)
              val () =
                let
                  val uEpe = #epe uncollProfile
                  val cEpe = #epe collProfile
                  fun go k =
                    if k >= numSteps then ()
                    else
                      (Array.update (nettedUncolEpeSum, k, Array.sub (nettedUncolEpeSum, k) + Vector.sub (uEpe, k));
                       Array.update (nettedColEpeSum, k, Array.sub (nettedColEpeSum, k) + Vector.sub (cEpe, k));
                       go (k + 1))
                in
                  go 0
                end

              (* Integrate linearized CVA, DVA, FCA, FBA across intervals [t_{k-1}, t_k]. *)
              val baseFv = Vector.sub (#expectedMtM uncollProfile, 0)
              val cptyCredId = #creditCurveId cptyRec
              val ourCredId = #creditCurveId ourPartyRec
              val ePosMidArr : real Array.array =
                if cptyWwrActive then Array.array (numPaths, 0.0) else Array.array (0, 0.0)
              val eNegMidArr : real Array.array =
                if ourWwrActive then Array.array (numPaths, 0.0) else Array.array (0, 0.0)
              val wCptyArr : real Array.array =
                if cptyWwrActive then Array.array (numPaths, 0.0) else Array.array (0, 0.0)
              val wOurArr : real Array.array =
                if ourWwrActive then Array.array (numPaths, 0.0) else Array.array (0, 0.0)

              fun integrateSteps (k, cvaRaw, dvaRaw, fcaAcc, fbaAcc) =
                if k >= numSteps then (cvaRaw, dvaRaw, fcaAcc, fbaAcc)
                else
                  let
                    val off0 = (k - 1) * numPaths
                    val off1 = k * numPaths
                    val dt = Vector.sub (yearFracs, k) - Vector.sub (yearFracs, k - 1)
                    val sCpty0 = Vector.sub (sCptyGrid, k - 1)
                    val sCpty1 = Vector.sub (sCptyGrid, k)
                    val dPdCpty = Real.max (0.0, sCpty0 - sCpty1)
                    val sCptyMid = 0.5 * (sCpty0 + sCpty1)
                    val sOur0 = Vector.sub (sOurGrid, k - 1)
                    val sOur1 = Vector.sub (sOurGrid, k)
                    val dPdOur = Real.max (0.0, sOur0 - sOur1)
                    val sOurMid = 0.5 * (sOur0 + sOur1)

                    fun scanPaths (p, sumPos, sumNeg, sumWC, sumWO) =
                      if p >= numPaths then (sumPos, sumNeg, sumWC, sumWO)
                      else
                        let
                          val i0 = off0 + p
                          val i1 = off1 + p
                          val c0 = case cPostNsOpt of NONE => 0.0 | SOME a => Array.sub (a, i0)
                          val c1 = case cPreNsOpt of NONE => 0.0 | SOME a => Array.sub (a, i1)
                          val e0 = Array.sub (vPostNs, i0) - c0
                          val e1 = Array.sub (vPreNs, i1) - c1
                          val d0 = Array.sub (invNumRep, i0)
                          val d1 = Array.sub (invNumRep, i1)
                          val pos0 = if e0 > 0.0 then e0 * d0 else 0.0
                          val pos1 = if e1 > 0.0 then e1 * d1 else 0.0
                          val neg0 = if e0 < 0.0 then (~e0) * d0 else 0.0
                          val neg1 = if e1 < 0.0 then (~e1) * d1 else 0.0
                          val posM = 0.5 * (pos0 + pos1)
                          val negM = 0.5 * (neg0 + neg1)
                          val wc =
                            if cptyWwrActive then
                              let
                                val defPrev = MonteCarlo.defaultedByAt cube {entityId = cptyCredId, stepIdx = k - 1, pathIdx = p}
                                val defCurr = MonteCarlo.defaultedByAt cube {entityId = cptyCredId, stepIdx = k, pathIdx = p}
                                val defStep = if (not defPrev) andalso defCurr then 1.0 else 0.0
                                val survOurP =
                                  case #mode cfg of
                                    UnilateralCva => 1.0
                                  | _ =>
                                      if ourHistDef then 0.0
                                      else if MonteCarlo.defaultedByAt cube {entityId = ourCredId, stepIdx = k - 1, pathIdx = p} then 0.0
                                      else if MonteCarlo.defaultedByAt cube {entityId = ourCredId, stepIdx = k, pathIdx = p} then 0.5
                                      else 1.0
                                val w = survOurP * defStep
                              in
                                Array.update (ePosMidArr, p, posM);
                                Array.update (wCptyArr, p, w);
                                w
                              end
                            else 0.0
                          val wo =
                            if ourWwrActive then
                              let
                                val defPrev = MonteCarlo.defaultedByAt cube {entityId = ourCredId, stepIdx = k - 1, pathIdx = p}
                                val defCurr = MonteCarlo.defaultedByAt cube {entityId = ourCredId, stepIdx = k, pathIdx = p}
                                val defStep = if (not defPrev) andalso defCurr then 1.0 else 0.0
                                val survCptyP =
                                  if cptyHistDef then 0.0
                                  else if MonteCarlo.defaultedByAt cube {entityId = cptyCredId, stepIdx = k - 1, pathIdx = p} then 0.0
                                  else if MonteCarlo.defaultedByAt cube {entityId = cptyCredId, stepIdx = k, pathIdx = p} then 0.5
                                  else 1.0
                                val w = survCptyP * defStep
                              in
                                Array.update (eNegMidArr, p, negM);
                                Array.update (wOurArr, p, w);
                                w
                              end
                            else 0.0
                        in
                          scanPaths (p + 1, sumPos + posM, sumNeg + negM, sumWC + wc, sumWO + wo)
                        end
                    val (sumPos, sumNeg, sumWC, sumWO) = scanPaths (0, 0.0, 0.0, 0.0, 0.0)
                    val muPos = sumPos * invP
                    val muNeg = sumNeg * invP

                    val cvaCov =
                      if not cptyWwrActive then 0.0
                      else
                        let
                          val muW = sumWC * invP
                          fun sumCov (p, acc) =
                            if p >= numPaths then acc
                            else
                              sumCov (p + 1,
                                acc + (Array.sub (wCptyArr, p) - muW) * (Array.sub (ePosMidArr, p) - muPos))
                        in
                          sumCov (0, 0.0) * invP
                        end
                    val dvaCov =
                      if not ourWwrActive then 0.0
                      else
                        let
                          val muW = sumWO * invP
                          fun sumCov (p, acc) =
                            if p >= numPaths then acc
                            else
                              sumCov (p + 1,
                                acc + (Array.sub (wOurArr, p) - muW) * (Array.sub (eNegMidArr, p) - muNeg))
                        in
                          sumCov (0, 0.0) * invP
                        end

                    val cvaStep = sOurMid * muPos * dPdCpty + cvaCov
                    val dvaStep =
                      case #mode cfg of
                        UnilateralCva => 0.0
                      | _ => sCptyMid * muNeg * dPdOur + dvaCov
                    val (fcaStep, fbaStep) =
                      case #mode cfg of
                        FullLinearXva =>
                          let val joint = sOurMid * sCptyMid * dt
                          in (~(joint * Real.max (0.0, sFPos) * muPos),
                              joint * Real.max (0.0, sFNeg) * muNeg) end
                      | _ => (0.0, 0.0)
                  in
                    integrateSteps (k + 1, cvaRaw + cvaStep, dvaRaw + dvaStep, fcaAcc + fcaStep, fbaAcc + fbaStep)
                  end

              val (cvaRaw, dvaRaw, fcaVal, fbaVal) = integrateSteps (1, 0.0, 0.0, 0.0, 0.0)
              val cvaVal = ~(lgdCpty * Real.max (0.0, cvaRaw))
              val dvaVal =
                case #mode cfg of
                  UnilateralCva => 0.0
                | _ => lgdOur * Real.max (0.0, dvaRaw)
              val fvaVal = fcaVal + fbaVal
              val colvaVal = if needFull then !colvaRef else 0.0
              val mvaVal = if needFull then Real.min (0.0, !mvaRef) else 0.0
              val totalXva = cvaVal + dvaVal + fvaVal + colvaVal + mvaVal
              val amounts : xva_amounts = {
                currency = repCcy,
                baseFairValue = baseFv,
                cva = cvaVal,
                dva = dvaVal,
                fca = fcaVal,
                fba = fbaVal,
                fva = fvaVal,
                colva = colvaVal,
                mva = mvaVal,
                totalXva = totalXva,
                adjustedValue = baseFv + totalXva
              }
            in
              {
                nettingSet = ns,
                uncollateralizedProfile = uncollProfile,
                collateralizedProfile = collProfile,
                amounts = amounts
              }
            end

          val nsReportsList = List.map evalNettingSet nettingSetsList
          val nsReportsVec = Vector.fromList nsReportsList
          val totals =
            List.foldl (fn (r : netting_set_report, acc) => addAmounts (acc, #amounts r))
              (zeroAmounts repCcy) nsReportsList

          fun maxOfArr (arr : real Array.array) : real =
            let
              fun go (k, best) =
                if k >= numSteps then best
                else go (k + 1, Real.max (best, Array.sub (arr, k)))
            in
              go (0, 0.0)
            end

          val unnettedPeak = maxOfArr unnettedEpeSum
          val nettedUncolPeak = maxOfArr nettedUncolEpeSum
          val collPeak = maxOfArr nettedColEpeSum
          val ratio =
            if unnettedPeak > 1.0e~12 then
              Real.max (0.0, Real.min (1.0, 1.0 - nettedUncolPeak / unnettedPeak))
            else 0.0
        in
          {
            portfolioId = #id pf,
            reportingCurrency = repCcy,
            totals = totals,
            unnettedEpePeak = unnettedPeak,
            nettedUncollateralizedEpePeak = nettedUncolPeak,
            collateralizedEpePeak = collPeak,
            nettingBenefitRatio = ratio,
            nettingSets = nsReportsVec
          }
        end
    end

  (* ---- Shared Cube Builder for valuePortfolioXva and incrementalXva ---- *)

  fun buildPortfolioCube (
      whereName : string,
      cfg : config,
      market : Market.t,
      fixings : Market.fixings,
      legalBook : Legal.book,
      pf : Instrument.portfolio
    ) : {
      simMarket : Market.t,
      cube : MonteCarlo.scenario_cube,
      dates : CivilDate.t vector,
      yearFracs : real vector,
      getHwCache : Money.currency -> hw_ccy_cache
    } =
    let
      val asOf = Market.asOf market
      val repCcy = #reportingCurrency pf
      val trades = #trades pf
      val nettingSets = Legal.resolveNettingSets {
        asOf = asOf,
        ourParty = #ourParty pf,
        legalBook = legalBook,
        trades = Instrument.toLegalRefs pf
      }
      val ourPartyRec = Legal.party (legalBook, #ourParty pf)

      (* Collect union of all trade, reporting-currency, and legal dependencies. *)
      val repDeps = addCcyAndFxDeps (market, repCcy, repCcy, [])
      val tradeDepsSet =
        Vector.foldl (fn (tr, acc) =>
          let
            val inst = #instrument tr
            val dInst = Instrument.dependencies (market, inst)
            val ccys = Instrument.currencies (market, inst)
            val extra = List.foldl (fn (c, a) => addCcyAndFxDeps (market, c, repCcy, a)) [] ccys
          in
            Money.unionIds (acc, Money.unionIds (dInst, Money.idsFromList extra))
          end) (Money.idsFromList repDeps) trades

      val legalDepsSet =
        List.foldl (fn (ns : Legal.netting_set, acc) =>
          let
            val dNs = Legal.dependenciesOfNettingSet (legalBook, ns)
            val csaExtra =
              List.foldl (fn (pl : Legal.collateral_pool, a) =>
                case #csa pl of
                  NONE => a
                | SOME annex => addCcyAndFxDeps (market, #baseCurrency annex, repCcy, a)) [] (#pools ns)
          in
            Money.unionIds (acc, Money.unionIds (dNs, Money.idsFromList csaExtra))
          end) Money.emptyIds nettingSets

      val ourCredDep =
        case tryOpt (fn () => Market.creditCurve (market, #creditCurveId ourPartyRec)) of
          SOME _ => Money.singleId (Money.CreditCurveId (#creditCurveId ourPartyRec))
        | NONE => Money.emptyIds

      val allDeps = Money.unionIds (Money.unionIds (tradeDepsSet, legalDepsSet), ourCredDep)

      (* Extract list of credit entity IDs & yield curve IDs for WWR stripping and curve fallback. *)
      val (creditIds, depCurveIds) =
        List.foldl (fn (id, (crs, ycs)) =>
          case id of
            Money.CreditCurveId eid => (eid :: crs, ycs)
          | Money.YieldCurveId cid => (crs, cid :: ycs)
          | _ => (crs, ycs)) ([], []) (Money.idsToList allDeps)

      val simMarket =
        if #wrongWayCorrelation cfg then market
        else zeroCreditCorrelations (market, creditIds)

      val simDates =
        case #timeGrid (#mc cfg) of
          SOME g => g
        | NONE =>
            let
              val reqDates =
                Vector.foldl (fn (tr, acc) =>
                  collectTradeKeyDates (simMarket, fixings, asOf, #instrument tr, acc))
                  [] trades
              val horizon =
                List.foldl (fn (d, best) => CivilDate.max (d, best)) asOf reqDates
            in
              MonteCarlo.buildTimeGrid {
                asOf = asOf,
                horizon = horizon,
                requiredDates = Vector.fromList reqDates,
                maxStepsPerYear = #maxStepsPerYear (#mc cfg)
              }
            end

      val cube = MonteCarlo.simulate (#mc cfg) {
        market = simMarket,
        dependencies = allDeps,
        dates = simDates
      }
      val dates = MonteCarlo.cubeDates cube
      val numSteps = Vector.length dates
      val yearFracs = Vector.tabulate (numSteps, fn k => act365Frac (asOf, Vector.sub (dates, k)))
      val hwCacheRef : (Money.currency, hw_ccy_cache) avl ref = ref (AvlEmpty : (Money.currency, hw_ccy_cache) avl)
      fun getHwCache (ccy : Money.currency) : hw_ccy_cache =
        case avlFind (Money.compareCurrency, !hwCacheRef, ccy) of
          SOME hc => hc
        | NONE =>
            let
              val hc = buildHwCcyCache (cube, simMarket, depCurveIds, #model (#mc cfg), asOf, dates, yearFracs, ccy)
            in
              hwCacheRef := avlInsert (Money.compareCurrency, !hwCacheRef, ccy, hc);
              hc
            end
    in
      {
        simMarket = simMarket,
        cube = cube,
        dates = dates,
        yearFracs = yearFracs,
        getHwCache = getHwCache
      }
    end

  (* ---- Public Portfolio XVA & Incremental XVA Entry Points ---- *)

  fun valuePortfolioXva (cfg : config) ({market, fixings, legalBook} : {
        market : Market.t,
        fixings : Market.fixings,
        legalBook : Legal.book
      }) (pf : Instrument.portfolio) : portfolio_xva_report =
    let
      val whereName = "valuePortfolioXva"
      val () = validateConfig (whereName, cfg)
      val () = Instrument.validatePortfolio pf
      val repCcy = #reportingCurrency pf
    in
      if Vector.length (#trades pf) = 0 then
        {
          portfolioId = #id pf,
          reportingCurrency = repCcy,
          totals = zeroAmounts repCcy,
          unnettedEpePeak = 0.0,
          nettedUncollateralizedEpePeak = 0.0,
          collateralizedEpePeak = 0.0,
          nettingBenefitRatio = 0.0,
          nettingSets = Vector.fromList []
        }
      else
        let
          val built = buildPortfolioCube (whereName, cfg, market, fixings, legalBook, pf)
        in
          evaluatePortfolioOnCube {
            whereName = whereName,
            cfg = cfg,
            market = market,
            simMarket = #simMarket built,
            fixings = fixings,
            legalBook = legalBook,
            cube = #cube built,
            dates = #dates built,
            yearFracs = #yearFracs built,
            getHwCache = #getHwCache built,
            pf = pf
          }
        end
    end

  fun incrementalXva (cfg : config) ({
        market, fixings, legalBook, existingPortfolio, candidateTrade
      } : {
        market : Market.t,
        fixings : Market.fixings,
        legalBook : Legal.book,
        existingPortfolio : Instrument.portfolio,
        candidateTrade : Instrument.trade
      }) : {standaloneXva : xva_amounts, marginalXva : xva_amounts} =
    let
      val whereName = "incrementalXva"
      val () = validateConfig (whereName, cfg)
      val () = Instrument.validatePortfolio existingPortfolio
      val existingTrades = #trades existingPortfolio
      val nEx = Vector.length existingTrades
      val withTrades = Vector.tabulate (nEx + 1, fn i =>
        if i < nEx then Vector.sub (existingTrades, i) else candidateTrade)
      val withPf : Instrument.portfolio = {
        id = #id existingPortfolio ^ "+CAND",
        ourParty = #ourParty existingPortfolio,
        reportingCurrency = #reportingCurrency existingPortfolio,
        trades = withTrades
      }
      val () = Instrument.validatePortfolio withPf
      val standalonePf : Instrument.portfolio = {
        id = "STANDALONE:" ^ #id candidateTrade,
        ourParty = #ourParty existingPortfolio,
        reportingCurrency = #reportingCurrency existingPortfolio,
        trades = Vector.fromList [candidateTrade]
      }
      val () = Instrument.validatePortfolio standalonePf

      (* Simulate ONE shared CRN scenario cube covering existingPortfolio + candidateTrade. *)
      val built = buildPortfolioCube (whereName, cfg, market, fixings, legalBook, withPf)
      fun evalPf p =
        evaluatePortfolioOnCube {
          whereName = whereName,
          cfg = cfg,
          market = market,
          simMarket = #simMarket built,
          fixings = fixings,
          legalBook = legalBook,
          cube = #cube built,
          dates = #dates built,
          yearFracs = #yearFracs built,
          getHwCache = #getHwCache built,
          pf = p
        }
      val baseReport = evalPf existingPortfolio
      val withReport = evalPf withPf
      val standaloneReport = evalPf standalonePf
    in
      {
        standaloneXva = #totals standaloneReport,
        marginalXva = subAmounts (#totals withReport, #totals baseReport)
      }
    end
end
