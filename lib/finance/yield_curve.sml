(* Multi-curve interest-rate term structures: OIS/CSA discount curves, IBOR/RFR
   tenor projection curves, FX-swap-implied cross-currency basis curves,
   arbitrage-aware interpolation, and safeguarded Brent bootstrapping
   (docs/plans/lib/finance.md, M2). *)

(* Implements: YIELD_CURVE *)
structure YieldCurve :> YIELD_CURVE =
struct
  datatype interp_kind =
      LogLinearDiscount
    | MonotonePchipZero
    | LogCubicDiscount

  datatype rate_compounding =
      Continuous
    | Simple
    | Periodic of int

  datatype rate_helper =
      DepositHelper of {
        tenorLabel : string,
        startDate : CivilDate.t,
        maturity : CivilDate.t,
        rate : real,
        dayCount : BusinessCalendar.day_count
      }
    | FraHelper of {
        tenorLabel : string,
        startDate : CivilDate.t,
        endDate : CivilDate.t,
        rate : real,
        dayCount : BusinessCalendar.day_count
      }
    | OisSwapHelper of {
        tenorLabel : string,
        schedule : BusinessCalendar.schedule_spec,
        fixedRate : real,
        fixedDayCount : BusinessCalendar.day_count,
        floatDayCount : BusinessCalendar.day_count
      }
    | IborSwapHelper of {
        tenorLabel : string,
        fixedSchedule : BusinessCalendar.schedule_spec,
        floatSchedule : BusinessCalendar.schedule_spec,
        fixedRate : real,
        fixedDayCount : BusinessCalendar.day_count,
        floatDayCount : BusinessCalendar.day_count
      }
    | ZeroBondHelper of {
        tenorLabel : string,
        maturity : CivilDate.t,
        pricePct : real
      }
    | CouponBondHelper of {
        tenorLabel : string,
        schedule : BusinessCalendar.schedule_spec,
        couponRate : real,
        dirtyPricePct : real,
        dayCount : BusinessCalendar.day_count
      }

  datatype interp_data =
      IdFlat of real
    | IdLogLinear of {
        lastFwd : real
      }
    | IdPchipZero of {
        spline : Spline.t option,
        z0 : real,
        tFirst : real,
        tLast : real,
        logDfLast : real,
        lastFwd : real
      }
    | IdLogCubic of {
        spline : Spline.t,
        tLast : real,
        logDfLast : real,
        lastFwd : real
      }

  type t = {
    id : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    dayCount : BusinessCalendar.day_count,
    interp : interp_kind,
    pillars : (CivilDate.t * real) vector,
    times : real vector,
    logDfs : real vector,
    zeros : real vector,
    interpData : interp_data
  }

  val maxPillars : int = 512

  val maxRfrDays : int = 40000

  val epsMach : real = 2.220446049250313e~16

  fun fail msg = raise Money.FinanceError ("YieldCurve." ^ msg)

  fun checkFinite (whereName : string, x : real) : real =
    if Real.isFinite x then x
    else fail (whereName ^ ": non-finite value")

  fun checkPosFinite (whereName : string, x : real) : real =
    if Real.isFinite x andalso x > 0.0 then x
    else fail (whereName ^ ": value must be strictly positive and finite")

  fun safeYearFrac (whereName : string, dc : BusinessCalendar.day_count, d1 : CivilDate.t, d2 : CivilDate.t) : real =
    let
      val tau =
        BusinessCalendar.yearFraction dc (d1, d2)
        handle CivilDate.CalendarError msg => fail (whereName ^ ": " ^ msg)
    in
      checkFinite (whereName, tau)
    end

  fun safeGenerateSchedule (whereName : string, spec : BusinessCalendar.schedule_spec) : CivilDate.t list =
    BusinessCalendar.generateSchedule spec
    handle CivilDate.CalendarError msg => fail (whereName ^ ": " ^ msg)

  fun expm1 (x : real) : real =
    if Real.abs x < 1.0e~5 then
      x * (1.0 + x * (0.5 + x * (1.0 / 6.0 + x * (1.0 / 24.0))))
    else
      Math.exp x - 1.0

  (* ---- Internal Curve Construction ---- *)

  fun buildInterpData (
      interpKind : interp_kind,
      times : real vector,
      logDfs : real vector,
      zeros : real vector
    ) : interp_data =
    let
      val n = Vector.length times
    in
      case interpKind of
        LogLinearDiscount =>
          let
            val lastFwd =
              if n = 1 then
                Vector.sub (zeros, 0)
              else
                let
                  val tPrev = Vector.sub (times, n - 2)
                  val tLast = Vector.sub (times, n - 1)
                  val yPrev = Vector.sub (logDfs, n - 2)
                  val yLast = Vector.sub (logDfs, n - 1)
                in
                  Real.~ ((yLast - yPrev) / (tLast - tPrev))
                end
          in
            IdLogLinear {lastFwd = checkFinite ("fromDiscountFactors", lastFwd)}
          end
      | MonotonePchipZero =>
          let
            val z0 = Vector.sub (zeros, 0)
            val tFirst = Vector.sub (times, 0)
            val tLast = Vector.sub (times, n - 1)
            val logDfLast = Vector.sub (logDfs, n - 1)
          in
            if n = 1 then
              IdPchipZero {
                spline = NONE,
                z0 = z0,
                tFirst = tFirst,
                tLast = tLast,
                logDfLast = logDfLast,
                lastFwd = z0
              }
            else
              let
                val sp =
                  Spline.fit Spline.MonotonePchip (times, zeros)
                  handle Spline.SplineError msg => fail ("MonotonePchipZero: " ^ msg)
                val zLast = Vector.sub (zeros, n - 1)
                val dzLast = Spline.deriv (sp, tLast)
                val lastFwd = checkFinite ("MonotonePchipZero", zLast + tLast * dzLast)
              in
                IdPchipZero {
                  spline = SOME sp,
                  z0 = z0,
                  tFirst = tFirst,
                  tLast = tLast,
                  logDfLast = logDfLast,
                  lastFwd = lastFwd
                }
              end
          end
      | LogCubicDiscount =>
          let
            val m = n + 1
            val xs = Vector.tabulate (m, fn i => if i = 0 then 0.0 else Vector.sub (times, i - 1))
            val ys = Vector.tabulate (m, fn i => if i = 0 then 0.0 else Vector.sub (logDfs, i - 1))
            val spKind = if m >= 3 then Spline.NotAKnotCubic else Spline.NaturalCubic
            val sp =
              Spline.fit spKind (xs, ys)
              handle Spline.SplineError msg => fail ("LogCubicDiscount: " ^ msg)
            val tLast = Vector.sub (times, n - 1)
            val logDfLast = Vector.sub (logDfs, n - 1)
            val lastFwd = checkFinite ("LogCubicDiscount", Real.~ (Spline.deriv (sp, tLast)))
          in
            IdLogCubic {
              spline = sp,
              tLast = tLast,
              logDfLast = logDfLast,
              lastFwd = lastFwd
            }
          end
    end

  fun buildCheckedCurve {
      id = curveId : string,
      currency = ccy : Money.currency,
      asOf = anchor : CivilDate.t,
      dayCount = dc : BusinessCalendar.day_count,
      interp = interpKind : interp_kind,
      pillars = pil : (CivilDate.t * real) vector,
      times = ts : real vector
    } : t =
    let
      val n = Vector.length pil
      val logDfs = Vector.tabulate (n, fn i =>
        let
          val (_, df) = Vector.sub (pil, i)
        in
          checkFinite ("buildCurve", Math.ln df)
        end)
      val zeros = Vector.tabulate (n, fn i =>
        checkFinite ("buildCurve", Real.~ (Vector.sub (logDfs, i)) / Vector.sub (ts, i)))
      val idata = buildInterpData (interpKind, ts, logDfs, zeros)
    in
      {
        id = curveId,
        currency = ccy,
        asOf = anchor,
        dayCount = dc,
        interp = interpKind,
        pillars = pil,
        times = ts,
        logDfs = logDfs,
        zeros = zeros,
        interpData = idata
      }
    end

  fun flat {
      id = curveId : string,
      currency = ccy : Money.currency,
      asOf = anchor : CivilDate.t,
      continuousRate = r : real,
      dayCount = dc : BusinessCalendar.day_count
    } : t =
    let
      val rate = checkFinite ("flat", r)
      val d1 =
        CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
          (anchor, {years = 1, months = 0, weeks = 0, days = 0})
        handle CivilDate.CalendarError msg => fail ("flat: " ^ msg)
      val t1 = safeYearFrac ("flat", dc, anchor, d1)
      val () =
        if t1 <= 0.0 then fail "flat: 1-year pillar has non-positive year fraction"
        else ()
      val df1 = Math.exp (Real.~ (rate * t1))
      val () =
        if not (Real.isFinite df1) then fail "flat: discount factor overflow"
        else ()
    in
      {
        id = curveId,
        currency = ccy,
        asOf = anchor,
        dayCount = dc,
        interp = LogLinearDiscount,
        pillars = Vector.fromList [(d1, df1)],
        times = Vector.fromList [t1],
        logDfs = Vector.fromList [Real.~ (rate * t1)],
        zeros = Vector.fromList [rate],
        interpData = IdFlat rate
      }
    end

  fun fromDiscountFactors {
      id = curveId : string,
      currency = ccy : Money.currency,
      asOf = anchor : CivilDate.t,
      dayCount = dc : BusinessCalendar.day_count,
      interp = interpKind : interp_kind,
      pillars = pil : (CivilDate.t * real) vector
    } : t =
    let
      val n = Vector.length pil
      val () =
        if n = 0 then fail "fromDiscountFactors: pillars must be non-empty"
        else if n > maxPillars then
          fail ("fromDiscountFactors: pillar count " ^ Int.toString n
                ^ " exceeds maxPillars (" ^ Int.toString maxPillars ^ ")")
        else ()
      val timesArr : real Array.array = Array.array (n, 0.0)
      fun validate i =
        if i >= n then ()
        else
          let
            val (d, df) = Vector.sub (pil, i)
            val _ = checkPosFinite ("fromDiscountFactors", df)
            val () =
              if CivilDate.compare (anchor, d) <> LESS then
                fail "fromDiscountFactors: pillar date must be strictly after asOf"
              else ()
            val () =
              if i > 0 then
                let
                  val (prevD, _) = Vector.sub (pil, i - 1)
                in
                  if CivilDate.compare (prevD, d) <> LESS then
                    fail "fromDiscountFactors: pillar dates must be strictly increasing"
                  else ()
                end
              else ()
            val ti = safeYearFrac ("fromDiscountFactors", dc, anchor, d)
            val () =
              if ti <= 0.0 then
                fail "fromDiscountFactors: pillar year fraction must be positive"
              else if i > 0 andalso ti <= Array.sub (timesArr, i - 1) then
                fail "fromDiscountFactors: pillar year fractions must be strictly increasing"
              else ()
          in
            Array.update (timesArr, i, ti);
            validate (i + 1)
          end
      val () = validate 0
    in
      buildCheckedCurve {
        id = curveId,
        currency = ccy,
        asOf = anchor,
        dayCount = dc,
        interp = interpKind,
        pillars = pil,
        times = Array.vector timesArr
      }
    end

  fun checkCompounding (whereName : string, comp : rate_compounding) : unit =
    case comp of
      Continuous => ()
    | Simple => ()
    | Periodic m =>
        if m < 1 then
          fail (whereName ^ ": Periodic compounding frequency must be >= 1, got " ^ Int.toString m)
        else ()

  fun zeroRateToDf (whereName : string, comp : rate_compounding, tYears : real, r : real) : real =
    let
      val _ = checkFinite (whereName, r)
      val df =
        case comp of
          Continuous => Math.exp (Real.~ (r * tYears))
        | Simple =>
            let
              val denom = 1.0 + r * tYears
            in
              if not (Real.isFinite denom) orelse denom <= 0.0 then
                fail (whereName ^ ": simple rate implies non-positive discount factor")
              else 1.0 / denom
            end
        | Periodic m =>
            let
              val fm = Real.fromInt m
              val base = 1.0 + r / fm
            in
              if not (Real.isFinite base) orelse base <= 0.0 then
                fail (whereName ^ ": periodic rate implies non-positive discount factor")
              else
                Math.exp (Real.~ (fm * tYears * Math.ln base))
            end
    in
      checkPosFinite (whereName, df)
    end

  fun fromZeroRates {
      id = curveId : string,
      currency = ccy : Money.currency,
      asOf = anchor : CivilDate.t,
      dayCount = dc : BusinessCalendar.day_count,
      compounding = comp : rate_compounding,
      interp = interpKind : interp_kind,
      pillars = pil : (CivilDate.t * real) vector
    } : t =
    let
      val () = checkCompounding ("fromZeroRates", comp)
      val n = Vector.length pil
      val () =
        if n = 0 then fail "fromZeroRates: pillars must be non-empty"
        else if n > maxPillars then
          fail ("fromZeroRates: pillar count " ^ Int.toString n
                ^ " exceeds maxPillars (" ^ Int.toString maxPillars ^ ")")
        else ()
      val dfPillars =
        Vector.tabulate (n, fn i =>
          let
            val (d, r) = Vector.sub (pil, i)
            val () =
              if CivilDate.compare (anchor, d) <> LESS then
                fail "fromZeroRates: pillar date must be strictly after asOf"
              else ()
            val ti = safeYearFrac ("fromZeroRates", dc, anchor, d)
            val () =
              if ti <= 0.0 then
                fail "fromZeroRates: pillar year fraction must be positive"
              else ()
          in
            (d, zeroRateToDf ("fromZeroRates", comp, ti, r))
          end)
    in
      fromDiscountFactors {
        id = curveId,
        currency = ccy,
        asOf = anchor,
        dayCount = dc,
        interp = interpKind,
        pillars = dfPillars
      }
    end

  (* ---- Accessors ---- *)

  fun id (c : t) : string = #id c
  fun currency (c : t) : Money.currency = #currency c
  fun asOf (c : t) : CivilDate.t = #asOf c
  fun dayCount (c : t) : BusinessCalendar.day_count = #dayCount c
  fun interp (c : t) : interp_kind = #interp c
  fun pillars (c : t) : (CivilDate.t * real) vector = #pillars c

  fun yearFrac (c : t, d : CivilDate.t) : real =
    safeYearFrac ("yearFrac", #dayCount c, #asOf c, d)

  (* ---- Interpolation Evaluation ---- *)

  (* Returns index i in 0 .. n - 2 with times[i] < t <= times[i + 1],
     given times[0] < t <= times[n - 1] and n >= 2. *)
  fun findBracketIdx (times : real vector, tYears : real) : int =
    let
      fun go (lo, hi) =
        if hi - lo <= 1 then lo
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            if tYears <= Vector.sub (times, mid) then go (lo, mid)
            else go (mid, hi)
          end
    in
      go (0, Vector.length times - 1)
    end

  fun evalLogDf (c : t, tYears : real) : real =
    if Real.== (tYears, 0.0) then 0.0
    else
      case #interpData c of
        IdFlat r => Real.~ (r * tYears)
      | IdLogLinear {lastFwd} =>
          let
            val ts = #times c
            val ys = #logDfs c
            val n = Vector.length ts
            val t0 = Vector.sub (ts, 0)
            val tLast = Vector.sub (ts, n - 1)
          in
            if tYears <= t0 then
              (tYears / t0) * Vector.sub (ys, 0)
            else if tYears > tLast then
              Vector.sub (ys, n - 1) - lastFwd * (tYears - tLast)
            else
              let
                val i = findBracketIdx (ts, tYears)
                val ti = Vector.sub (ts, i)
                val ti1 = Vector.sub (ts, i + 1)
                val yi = Vector.sub (ys, i)
                val yi1 = Vector.sub (ys, i + 1)
              in
                yi + ((tYears - ti) / (ti1 - ti)) * (yi1 - yi)
              end
          end
      | IdPchipZero {spline, z0, tFirst, tLast, logDfLast, lastFwd} =>
          if tYears <= tFirst then
            Real.~ (z0 * tYears)
          else if tYears > tLast then
            logDfLast - lastFwd * (tYears - tLast)
          else
            (case spline of
               NONE => Real.~ (z0 * tYears)
             | SOME sp => Real.~ (tYears * Spline.eval (sp, tYears)))
      | IdLogCubic {spline, tLast, logDfLast, lastFwd} =>
          if tYears > tLast then
            logDfLast - lastFwd * (tYears - tLast)
          else
            Spline.eval (spline, tYears)

  fun discountAtTime (c : t, tYears : real) : real =
    if not (Real.isFinite tYears) orelse tYears < 0.0 then
      fail "discountAtTime: time must be finite and non-negative"
    else if Real.== (tYears, 0.0) then
      1.0
    else
      checkFinite ("discountAtTime", Math.exp (evalLogDf (c, tYears)))

  fun discount (c : t, d : CivilDate.t) : real =
    case CivilDate.compare (d, #asOf c) of
      LESS => fail "discount: date precedes curve asOf"
    | EQUAL => 1.0
    | GREATER =>
        let
          val tYears = safeYearFrac ("discount", #dayCount c, #asOf c, d)
        in
          if tYears < 0.0 then
            fail "discount: negative year fraction for date after asOf"
          else
            discountAtTime (c, tYears)
        end

  fun forwardDiscount (c : t, d1 : CivilDate.t, d2 : CivilDate.t) : real =
    if CivilDate.compare (d1, #asOf c) = LESS then
      fail "forwardDiscount: start date precedes curve asOf"
    else if CivilDate.compare (d2, d1) = LESS then
      fail "forwardDiscount: end date precedes start date"
    else if d1 = d2 then
      1.0
    else
      let
        val t1 = if d1 = #asOf c then 0.0 else safeYearFrac ("forwardDiscount", #dayCount c, #asOf c, d1)
        val t2 = safeYearFrac ("forwardDiscount", #dayCount c, #asOf c, d2)
        val () =
          if t1 < 0.0 orelse t2 < 0.0 then
            fail "forwardDiscount: negative year fraction"
          else ()
        val ld1 = evalLogDf (c, t1)
        val ld2 = evalLogDf (c, t2)
      in
        checkFinite ("forwardDiscount", Math.exp (ld2 - ld1))
      end

  fun zeroRateAtTime (c : t, tYears : real) : real =
    if not (Real.isFinite tYears) orelse tYears < 0.0 then
      fail "zeroRateAtTime: time must be finite and non-negative"
    else
      case #interpData c of
        IdFlat r => r
      | IdLogLinear _ =>
          if Real.== (tYears, 0.0) then Vector.sub (#zeros c, 0)
          else checkFinite ("zeroRateAtTime", Real.~ (evalLogDf (c, tYears)) / tYears)
      | IdPchipZero {spline, z0, tFirst, tLast, logDfLast, lastFwd} =>
          if tYears <= tFirst then
            z0
          else if tYears > tLast then
            checkFinite ("zeroRateAtTime", Real.~ (logDfLast - lastFwd * (tYears - tLast)) / tYears)
          else
            (case spline of
               NONE => z0
             | SOME sp => checkFinite ("zeroRateAtTime", Spline.eval (sp, tYears)))
      | IdLogCubic {spline, ...} =>
          if Real.== (tYears, 0.0) then
            checkFinite ("zeroRateAtTime", Real.~ (Spline.deriv (spline, 0.0)))
          else
            checkFinite ("zeroRateAtTime", Real.~ (evalLogDf (c, tYears)) / tYears)

  fun zeroRate (c : t, comp : rate_compounding, d : CivilDate.t) : real =
    let
      val () = checkCompounding ("zeroRate", comp)
      val () =
        if CivilDate.compare (d, #asOf c) = LESS then
          fail "zeroRate: date precedes curve asOf"
        else ()
      val tYears = if d = #asOf c then 0.0 else safeYearFrac ("zeroRate", #dayCount c, #asOf c, d)
      val () =
        if tYears < 0.0 then fail "zeroRate: negative year fraction"
        else ()
      val z = zeroRateAtTime (c, tYears)
    in
      case comp of
        Continuous => z
      | Simple =>
          if tYears <= 0.0 then z
          else checkFinite ("zeroRate", expm1 (z * tYears) / tYears)
      | Periodic m =>
          let
            val fm = Real.fromInt m
          in
            checkFinite ("zeroRate", fm * expm1 (z / fm))
          end
    end

  fun instForwardAtTime (c : t, tYears : real) : real =
    if not (Real.isFinite tYears) orelse tYears < 0.0 then
      fail "instForwardAtTime: time must be finite and non-negative"
    else
      case #interpData c of
        IdFlat r => r
      | IdLogLinear {lastFwd} =>
          let
            val ts = #times c
            val ys = #logDfs c
            val n = Vector.length ts
            val t0 = Vector.sub (ts, 0)
            val tLast = Vector.sub (ts, n - 1)
          in
            if tYears <= t0 then
              Vector.sub (#zeros c, 0)
            else if tYears > tLast then
              lastFwd
            else
              let
                val i = findBracketIdx (ts, tYears)
                val dt = Vector.sub (ts, i + 1) - Vector.sub (ts, i)
                val dy = Vector.sub (ys, i + 1) - Vector.sub (ys, i)
              in
                checkFinite ("instForwardAtTime", Real.~ (dy / dt))
              end
          end
      | IdPchipZero {spline, z0, tFirst, tLast, lastFwd, ...} =>
          if tYears < tFirst then
            z0
          else if tYears > tLast then
            lastFwd
          else
            (case spline of
               NONE => z0
             | SOME sp =>
                 checkFinite ("instForwardAtTime",
                   Spline.eval (sp, tYears) + tYears * Spline.deriv (sp, tYears)))
      | IdLogCubic {spline, tLast, lastFwd, ...} =>
          if tYears > tLast then
            lastFwd
          else
            checkFinite ("instForwardAtTime", Real.~ (Spline.deriv (spline, tYears)))

  fun forwardRate (c : t, dc : BusinessCalendar.day_count, d1 : CivilDate.t, d2 : CivilDate.t) : real =
    if CivilDate.compare (d1, #asOf c) = LESS then
      fail "forwardRate: start date precedes curve asOf"
    else if CivilDate.compare (d2, d1) <> GREATER then
      fail "forwardRate: end date must be strictly after start date"
    else
      let
        val tau = safeYearFrac ("forwardRate", dc, d1, d2)
        val () =
          if tau <= 0.0 then fail "forwardRate: day-count fraction must be positive"
          else ()
        val t1 = if d1 = #asOf c then 0.0 else safeYearFrac ("forwardRate", #dayCount c, #asOf c, d1)
        val t2 = safeYearFrac ("forwardRate", #dayCount c, #asOf c, d2)
        val ld1 = evalLogDf (c, t1)
        val ld2 = evalLogDf (c, t2)
      in
        checkFinite ("forwardRate", expm1 (ld1 - ld2) / tau)
      end

  fun compoundedRfr {
      curve = c : t,
      calendar = cal : BusinessCalendar.t,
      dayCount = dc : BusinessCalendar.day_count,
      startDate = startD : CivilDate.t,
      endDate = endD : CivilDate.t,
      lookupFixing = lookup : CivilDate.t -> real option
    } : real =
    let
      val () =
        if CivilDate.compare (startD, endD) <> LESS then
          fail "compoundedRfr: startDate must be strictly before endDate"
        else ()
      val tauTotal = safeYearFrac ("compoundedRfr", dc, startD, endD)
      val () =
        if tauTotal <= 0.0 then
          fail "compoundedRfr: total year fraction must be positive"
        else ()
      val bizDays =
        BusinessCalendar.businessDaysInRange {
          calendar = cal,
          range = DateRange.halfOpen (startD, endD),
          maxDays = maxRfrDays
        }
        handle CivilDate.CalendarError msg => fail ("compoundedRfr: " ^ msg)
      val dates =
        case bizDays of
          [] => [startD, endD]
        | firstD :: _ =>
            if firstD = startD then bizDays @ [endD]
            else startD :: (bizDays @ [endD])
      val anchor = #asOf c
      fun loop (ds : CivilDate.t list, prod : real) : real =
        case ds of
          [] => prod
        | [_] => prod
        | d1 :: (rest as d2 :: _) =>
            let
              val delta = safeYearFrac ("compoundedRfr", dc, d1, d2)
              val () =
                if delta <= 0.0 then
                  fail "compoundedRfr: non-positive accrual step"
                else ()
              val r =
                if CivilDate.compare (d1, anchor) = LESS then
                  (case lookup d1 of
                     SOME v => checkFinite ("compoundedRfr", v)
                   | NONE =>
                       let
                         val {year, month, day} = CivilDate.toYmd d1
                       in
                         fail ("compoundedRfr: missing historical fixing for "
                               ^ Int.toString year ^ "-" ^ Int.toString month
                               ^ "-" ^ Int.toString day)
                       end)
                else
                  forwardRate (c, dc, d1, d2)
              val factor = 1.0 + r * delta
              val () =
                if not (Real.isFinite factor) orelse factor <= 0.0 then
                  fail "compoundedRfr: non-positive compounding factor"
                else ()
            in
              loop (rest, checkFinite ("compoundedRfr", prod * factor))
            end
      val totalProd = loop (dates, 1.0)
    in
      checkFinite ("compoundedRfr", (totalProd - 1.0) / tauTotal)
    end

  fun parallelShiftBps (c : t, bps : real) : t =
    let
      val shift = checkFinite ("parallelShiftBps", bps) * 1.0e~4
    in
      case #interpData c of
        IdFlat r =>
          flat {
            id = #id c,
            currency = #currency c,
            asOf = #asOf c,
            continuousRate = r + shift,
            dayCount = #dayCount c
          }
      | _ =>
          let
            val origPillars = #pillars c
            val origLogDfs = #logDfs c
            val origTimes = #times c
            val n = Vector.length origPillars
            val shiftedPillars =
              Vector.tabulate (n, fn i =>
                let
                  val (d, _) = Vector.sub (origPillars, i)
                  val ti = Vector.sub (origTimes, i)
                  val newLogDf = Vector.sub (origLogDfs, i) - shift * ti
                  val newDf = checkPosFinite ("parallelShiftBps", Math.exp newLogDf)
                in
                  (d, newDf)
                end)
          in
            buildCheckedCurve {
              id = #id c,
              currency = #currency c,
              asOf = #asOf c,
              dayCount = #dayCount c,
              interp = #interp c,
              pillars = shiftedPillars,
              times = origTimes
            }
          end
    end

  (* ---- Safeguarded Brent Root Finder ---- *)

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
    if Real.== (fa0, 0.0) then a0
    else if Real.== (fb0, 0.0) then b0
    else if (fa0 > 0.0 andalso fb0 > 0.0) orelse (fa0 < 0.0 andalso fb0 < 0.0) then
      fail (whereName ^ ": root is not bracketed")
    else
      let
        fun loop (
            iter : int,
            a : real, fa : real,
            b : real, fb : real,
            c : real, fc : real,
            d : real, e : real
          ) : real =
          let
            val (c1, fc1, d1, e1) =
              if (fb > 0.0 andalso fc > 0.0) orelse (fb < 0.0 andalso fc < 0.0) then
                (a, fa, b - a, b - a)
              else
                (c, fc, d, e)
            val (a2, fa2, b2, fb2, c2, fc2) =
              if Real.abs fc1 < Real.abs fb then
                (b, fb, c1, fc1, b, fb)
              else
                (a, fa, b, fb, c1, fc1)
            val tol1 = 2.0 * epsMach * Real.abs b2 + 0.5 * tol
            val xm = 0.5 * (c2 - b2)
          in
            if Real.abs xm <= tol1 orelse Real.== (fb2, 0.0) then
              b2
            else if iter >= maxIter then
              if Real.abs fb2 <= 1.0e~10 then b2
              else fail (whereName ^ ": Brent solver failed to converge")
            else
              let
                val (d2, e2) =
                  if Real.abs e1 >= tol1 andalso Real.abs fa2 > Real.abs fb2 then
                    let
                      val s = fb2 / fa2
                      val (pRaw, qRaw) =
                        if Real.== (a2, c2) then
                          (2.0 * xm * s, 1.0 - s)
                        else
                          let
                            val q0 = fa2 / fc2
                            val r0 = fb2 / fc2
                          in
                            (s * (2.0 * xm * q0 * (q0 - r0) - (b2 - a2) * (r0 - 1.0)),
                             (q0 - 1.0) * (r0 - 1.0) * (s - 1.0))
                          end
                      val (p, q) =
                        if pRaw > 0.0 then (pRaw, Real.~ qRaw)
                        else (Real.~ pRaw, qRaw)
                      val cond1 = 2.0 * p < 3.0 * xm * q - Real.abs (tol1 * q)
                      val cond2 = 2.0 * p < Real.abs (e1 * q)
                    in
                      if cond1 andalso cond2 then (p / q, d1)
                      else (xm, xm)
                    end
                  else
                    (xm, xm)
                val bNext =
                  if Real.abs d2 > tol1 then b2 + d2
                  else b2 + (if xm > 0.0 then tol1 else Real.~ tol1)
                val fbNext = checkFinite (whereName, f bNext)
              in
                loop (iter + 1, b2, fb2, bNext, fbNext, c2, fc2, d2, e2)
              end
          end
      in
        loop (0, a0, fa0, b0, fb0, a0, fa0, b0 - a0, b0 - a0)
      end

  fun oppositeSign (x : real, y : real) : bool =
    (x < 0.0 andalso y > 0.0) orelse (x > 0.0 andalso y < 0.0)

  fun evalFiniteOpt (f : real -> real, x : real) : real option =
    let
      val y = f x
    in
      if Real.isFinite y then SOME y else NONE
    end
    handle Money.FinanceError _ => NONE

  fun solveZeroRate (
      whereName : string,
      label : string,
      f : real -> real,
      zGuess : real,
      tYears : real
    ) : real =
    let
      val maxAbsLogDf = 250.0
      val zMin = Real.max (~0.95, Real.~ (maxAbsLogDf / tYears))
      val zMax = Real.min (10.0, maxAbsLogDf / tYears)
      val g = Real.max (zMin, Real.min (zMax, zGuess))
      val fgOpt = evalFiniteOpt (f, g)
    in
      case fgOpt of
        SOME fg =>
          if Real.abs fg <= 1.0e~14 then g
          else
            let
              val widths = [1.0e~4, 1.0e~3, 1.0e~2, 5.0e~2, 0.2, 0.5, 1.0, 2.5, 5.0, 11.0]
              fun tryWidths [] = NONE
                | tryWidths (w :: ws) =
                    let
                      val lo = Real.max (zMin, g - w)
                      val hi = Real.min (zMax, g + w)
                    in
                      case (evalFiniteOpt (f, lo), evalFiniteOpt (f, hi)) of
                        (SOME flo, SOME fhi) =>
                          if Real.abs flo <= 1.0e~14 then SOME (lo, flo, lo, flo)
                          else if Real.abs fhi <= 1.0e~14 then SOME (hi, fhi, hi, fhi)
                          else if oppositeSign (flo, fg) then SOME (lo, flo, g, fg)
                          else if oppositeSign (fg, fhi) then SOME (g, fg, hi, fhi)
                          else if oppositeSign (flo, fhi) then SOME (lo, flo, hi, fhi)
                          else tryWidths ws
                      | (SOME flo, NONE) =>
                          if oppositeSign (flo, fg) then SOME (lo, flo, g, fg)
                          else tryWidths ws
                      | (NONE, SOME fhi) =>
                          if oppositeSign (fg, fhi) then SOME (g, fg, hi, fhi)
                          else tryWidths ws
                      | (NONE, NONE) => tryWidths ws
                    end
              fun scanGrid () =
                let
                  val steps = 64
                  val h = (zMax - zMin) / Real.fromInt steps
                  fun go (i, prevX, prevFOpt) =
                    if i > steps then NONE
                    else
                      let
                        val curX = if i = steps then zMax else zMin + Real.fromInt i * h
                        val curFOpt = evalFiniteOpt (f, curX)
                      in
                        case (prevFOpt, curFOpt) of
                          (_, SOME cf) =>
                            if Real.abs cf <= 1.0e~14 then SOME (curX, cf, curX, cf)
                            else
                              (case prevFOpt of
                                 SOME pf =>
                                   if oppositeSign (pf, cf) then SOME (prevX, pf, curX, cf)
                                   else go (i + 1, curX, curFOpt)
                               | NONE => go (i + 1, curX, curFOpt))
                        | _ => go (i + 1, curX, curFOpt)
                      end
                in
                  go (1, zMin, evalFiniteOpt (f, zMin))
                end
              val bracketOpt =
                case tryWidths widths of
                  SOME b => SOME b
                | NONE => scanGrid ()
            in
              case bracketOpt of
                NONE =>
                  fail (whereName ^ ": unable to bracket root for helper " ^ label
                        ^ " (possible arbitrage or inconsistent quote)")
              | SOME (a, fa, b, fb) =>
                  if Real.== (a, b) then a
                  else brentSolve (whereName ^ " (" ^ label ^ ")", f, a, fa, b, fb, 1.0e~14, 120)
            end
      | NONE =>
          fail (whereName ^ ": objective evaluation failed for helper " ^ label)
    end

  (* ---- Prepared Helpers & Pricing Equations ---- *)

  datatype prepared_helper =
      PrepDeposit of {
        label : string,
        startDate : CivilDate.t,
        maturity : CivilDate.t,
        factor : real
      }
    | PrepFra of {
        label : string,
        startDate : CivilDate.t,
        endDate : CivilDate.t,
        factor : real
      }
    | PrepOis of {
        label : string,
        maturity : CivilDate.t,
        floatStart : CivilDate.t,
        fixedRate : real,
        fixedCoupons : (CivilDate.t * real) list,
        floatPeriods : (CivilDate.t * CivilDate.t * real) list
      }
    | PrepIbor of {
        label : string,
        maturity : CivilDate.t,
        fixedRate : real,
        fixedCoupons : (CivilDate.t * real) list,
        floatPeriods : (CivilDate.t * CivilDate.t * real) list,
        floatDayCount : BusinessCalendar.day_count
      }
    | PrepZeroBond of {
        label : string,
        maturity : CivilDate.t,
        targetDf : real
      }
    | PrepCouponBond of {
        label : string,
        maturity : CivilDate.t,
        couponRate : real,
        dirtyPrice : real,
        coupons : (CivilDate.t * real) list
      }

  fun prepMaturity (ph : prepared_helper) : CivilDate.t =
    case ph of
      PrepDeposit {maturity, ...} => maturity
    | PrepFra {endDate, ...} => endDate
    | PrepOis {maturity, ...} => maturity
    | PrepIbor {maturity, ...} => maturity
    | PrepZeroBond {maturity, ...} => maturity
    | PrepCouponBond {maturity, ...} => maturity

  fun prepLabel (ph : prepared_helper) : string =
    case ph of
      PrepDeposit {label, ...} => label
    | PrepFra {label, ...} => label
    | PrepOis {label, ...} => label
    | PrepIbor {label, ...} => label
    | PrepZeroBond {label, ...} => label
    | PrepCouponBond {label, ...} => label

  fun listLast (whereName : string, xs : 'a list) : 'a =
    case xs of
      [] => fail (whereName ^ ": empty schedule")
    | [x] => x
    | _ :: rest => listLast (whereName, rest)

  fun activePeriods (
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
            if CivilDate.compare (d2, anchor) <> GREATER then
              go (rest, acc)
            else
              let
                val tau = safeYearFrac (whereName, dc, d1, d2)
                val () =
                  if tau <= 0.0 then fail (whereName ^ ": non-positive coupon accrual fraction")
                  else ()
              in
                go (rest, (d1, d2, tau) :: acc)
              end
    in
      go (dates, [])
    end

  fun prepareHelper (whereName : string, anchor : CivilDate.t, h : rate_helper) : prepared_helper =
    case h of
      DepositHelper {tenorLabel, startDate, maturity, rate, dayCount = dc} =>
        let
          val _ = checkFinite (whereName, rate)
          val () =
            if CivilDate.compare (startDate, anchor) = LESS then
              fail (whereName ^ ": DepositHelper " ^ tenorLabel ^ " startDate precedes asOf")
            else if CivilDate.compare (maturity, startDate) <> GREATER then
              fail (whereName ^ ": DepositHelper " ^ tenorLabel ^ " maturity must be after startDate")
            else ()
          val tau = safeYearFrac (whereName, dc, startDate, maturity)
          val factor = 1.0 + rate * tau
          val () =
            if tau <= 0.0 orelse not (Real.isFinite factor) orelse factor <= 0.0 then
              fail (whereName ^ ": DepositHelper " ^ tenorLabel ^ " implies non-positive discount factor")
            else ()
        in
          PrepDeposit {label = tenorLabel, startDate = startDate, maturity = maturity, factor = factor}
        end
    | FraHelper {tenorLabel, startDate, endDate, rate, dayCount = dc} =>
        let
          val _ = checkFinite (whereName, rate)
          val () =
            if CivilDate.compare (startDate, anchor) = LESS then
              fail (whereName ^ ": FraHelper " ^ tenorLabel ^ " startDate precedes asOf")
            else if CivilDate.compare (endDate, startDate) <> GREATER then
              fail (whereName ^ ": FraHelper " ^ tenorLabel ^ " endDate must be after startDate")
            else ()
          val tau = safeYearFrac (whereName, dc, startDate, endDate)
          val factor = 1.0 + rate * tau
          val () =
            if tau <= 0.0 orelse not (Real.isFinite factor) orelse factor <= 0.0 then
              fail (whereName ^ ": FraHelper " ^ tenorLabel ^ " implies non-positive forward discount factor")
            else ()
        in
          PrepFra {label = tenorLabel, startDate = startDate, endDate = endDate, factor = factor}
        end
    | OisSwapHelper {tenorLabel, schedule, fixedRate, fixedDayCount, floatDayCount} =>
        let
          val _ = checkFinite (whereName, fixedRate)
          val dates = safeGenerateSchedule (whereName, schedule)
          val () =
            if List.length dates < 2 then
              fail (whereName ^ ": OisSwapHelper " ^ tenorLabel ^ " schedule has fewer than 2 dates")
            else ()
          val d0 = List.hd dates
          val dn = listLast (whereName, dates)
          val () =
            if CivilDate.compare (dn, anchor) <> GREATER then
              fail (whereName ^ ": OisSwapHelper " ^ tenorLabel ^ " maturity must be after asOf")
            else ()
          val fixPeriods = activePeriods (whereName, anchor, fixedDayCount, dates)
          val fltPeriods = activePeriods (whereName, anchor, floatDayCount, dates)
          val fixedCoupons = List.map (fn (_, d2, tau) => (d2, tau)) fixPeriods
          val floatStart = CivilDate.max (d0, anchor)
        in
          PrepOis {
            label = tenorLabel,
            maturity = dn,
            floatStart = floatStart,
            fixedRate = fixedRate,
            fixedCoupons = fixedCoupons,
            floatPeriods = fltPeriods
          }
        end
    | IborSwapHelper {tenorLabel, fixedSchedule, floatSchedule, fixedRate, fixedDayCount, floatDayCount} =>
        let
          val _ = checkFinite (whereName, fixedRate)
          val fixDates = safeGenerateSchedule (whereName, fixedSchedule)
          val fltDates = safeGenerateSchedule (whereName, floatSchedule)
          val () =
            if List.length fixDates < 2 orelse List.length fltDates < 2 then
              fail (whereName ^ ": IborSwapHelper " ^ tenorLabel ^ " schedule has fewer than 2 dates")
            else ()
          val fixEnd = listLast (whereName, fixDates)
          val fltEnd = listLast (whereName, fltDates)
          val mat = CivilDate.max (fixEnd, fltEnd)
          val () =
            if CivilDate.compare (mat, anchor) <> GREATER then
              fail (whereName ^ ": IborSwapHelper " ^ tenorLabel ^ " maturity must be after asOf")
            else ()
          val fixPeriods = activePeriods (whereName, anchor, fixedDayCount, fixDates)
          val fltPeriods = activePeriods (whereName, anchor, floatDayCount, fltDates)
          val fixedCoupons = List.map (fn (_, d2, tau) => (d2, tau)) fixPeriods
        in
          PrepIbor {
            label = tenorLabel,
            maturity = mat,
            fixedRate = fixedRate,
            fixedCoupons = fixedCoupons,
            floatPeriods = fltPeriods,
            floatDayCount = floatDayCount
          }
        end
    | ZeroBondHelper {tenorLabel, maturity, pricePct} =>
        let
          val p = checkPosFinite (whereName, pricePct)
          val () =
            if CivilDate.compare (maturity, anchor) <> GREATER then
              fail (whereName ^ ": ZeroBondHelper " ^ tenorLabel ^ " maturity must be after asOf")
            else ()
        in
          PrepZeroBond {label = tenorLabel, maturity = maturity, targetDf = p / 100.0}
        end
    | CouponBondHelper {tenorLabel, schedule, couponRate, dirtyPricePct, dayCount = dc} =>
        let
          val _ = checkFinite (whereName, couponRate)
          val p = checkPosFinite (whereName, dirtyPricePct)
          val dates = safeGenerateSchedule (whereName, schedule)
          val () =
            if List.length dates < 2 then
              fail (whereName ^ ": CouponBondHelper " ^ tenorLabel ^ " schedule has fewer than 2 dates")
            else ()
          val mat = listLast (whereName, dates)
          val () =
            if CivilDate.compare (mat, anchor) <> GREATER then
              fail (whereName ^ ": CouponBondHelper " ^ tenorLabel ^ " maturity must be after asOf")
            else ()
          val periods = activePeriods (whereName, anchor, dc, dates)
          val coupons = List.map (fn (_, d2, tau) => (d2, tau)) periods
        in
          PrepCouponBond {
            label = tenorLabel,
            maturity = mat,
            couponRate = couponRate,
            dirtyPrice = p / 100.0,
            coupons = coupons
          }
        end

  fun mergeSort cmp xs =
    let
      fun merge ([], ys) = ys
        | merge (xs', []) = xs'
        | merge (x :: xt, y :: yt) =
            if cmp (x, y) <> GREATER then x :: merge (xt, y :: yt)
            else y :: merge (x :: xt, yt)
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let
              val (l, r) = split (ys, [], [])
            in
              merge (sort l, sort r)
            end
    in
      sort xs
    end

  fun evalFloatLeg (
      anchor : CivilDate.t,
      discCurve : t,
      projCurve : t,
      floatDc : BusinessCalendar.day_count,
      floatPeriods : (CivilDate.t * CivilDate.t * real) list
    ) : real =
    List.foldl (fn ((d1, d2, tau), acc) =>
      let
        val dfDisc = discount (discCurve, d2)
        val coupon =
          if CivilDate.compare (d1, anchor) <> LESS then
            let
              val p1 = discount (projCurve, d1)
              val p2 = discount (projCurve, d2)
            in
              (p1 / p2 - 1.0) * dfDisc
            end
          else
            let
              val fwd = forwardRate (projCurve, floatDc, anchor, d2)
            in
              tau * fwd * dfDisc
            end
      in
        acc + coupon
      end) 0.0 floatPeriods

  fun evalHelperResidual (
      anchor : CivilDate.t,
      discCurveOpt : t option,
      calCurve : t,
      ph : prepared_helper
    ) : real =
    case ph of
      PrepDeposit {startDate, maturity, factor, ...} =>
        discount (calCurve, maturity) * factor - discount (calCurve, startDate)
    | PrepFra {startDate, endDate, factor, ...} =>
        discount (calCurve, endDate) * factor - discount (calCurve, startDate)
    | PrepOis {maturity, floatStart, fixedRate, fixedCoupons, floatPeriods, ...} =>
        (case discCurveOpt of
           NONE =>
             let
               val fixedPv =
                 List.foldl (fn ((d, tau), acc) => acc + fixedRate * tau * discount (calCurve, d))
                   0.0 fixedCoupons
               val floatPv = discount (calCurve, floatStart) - discount (calCurve, maturity)
             in
               floatPv - fixedPv
             end
         | SOME discCurve =>
             let
               val fixedPv =
                 List.foldl (fn ((d, tau), acc) => acc + fixedRate * tau * discount (discCurve, d))
                   0.0 fixedCoupons
               val floatPv =
                 List.foldl (fn ((d1, d2, _), acc) =>
                   let
                     val s = CivilDate.max (d1, anchor)
                     val p1 = discount (calCurve, s)
                     val p2 = discount (calCurve, d2)
                   in
                     acc + (p1 / p2 - 1.0) * discount (discCurve, d2)
                   end) 0.0 floatPeriods
             in
               floatPv - fixedPv
             end)
    | PrepIbor {fixedRate, fixedCoupons, floatPeriods, floatDayCount, ...} =>
        let
          val discCurve =
            case discCurveOpt of
              NONE => calCurve
            | SOME dc => dc
          val fixedPv =
            List.foldl (fn ((d, tau), acc) => acc + fixedRate * tau * discount (discCurve, d))
              0.0 fixedCoupons
          val floatPv = evalFloatLeg (anchor, discCurve, calCurve, floatDayCount, floatPeriods)
        in
          floatPv - fixedPv
        end
    | PrepZeroBond {maturity, targetDf, ...} =>
        discount (calCurve, maturity) - targetDf
    | PrepCouponBond {maturity, couponRate, dirtyPrice, coupons, ...} =>
        let
          val coupPv =
            List.foldl (fn ((d, tau), acc) => acc + couponRate * tau * discount (calCurve, d))
              0.0 coupons
          val pv = coupPv + discount (calCurve, maturity)
        in
          pv - dirtyPrice
        end

  fun bootstrapCore (
      whereName : string,
      curveId : string,
      ccy : Money.currency,
      anchor : CivilDate.t,
      dc : BusinessCalendar.day_count,
      interpKind : interp_kind,
      discCurveOpt : t option,
      helpers : rate_helper list
    ) : t =
    let
      val n = List.length helpers
      val () =
        if n = 0 then fail (whereName ^ ": helpers list must be non-empty")
        else if n > maxPillars then
          fail (whereName ^ ": helper count " ^ Int.toString n
                ^ " exceeds maxPillars (" ^ Int.toString maxPillars ^ ")")
        else ()
      val prepped = List.map (fn h => prepareHelper (whereName, anchor, h)) helpers
      val sorted = mergeSort (fn (a, b) => CivilDate.compare (prepMaturity a, prepMaturity b)) prepped
      val helpersVec = Vector.fromList sorted
      val datesVec = Vector.tabulate (n, fn i => prepMaturity (Vector.sub (helpersVec, i)))
      val timesArr : real Array.array = Array.array (n, 0.0)
      fun checkDates i =
        if i >= n then ()
        else
          let
            val d = Vector.sub (datesVec, i)
            val () =
              if CivilDate.compare (anchor, d) <> LESS then
                fail (whereName ^ ": helper maturity must be strictly after asOf")
              else ()
            val () =
              if i > 0 andalso CivilDate.compare (Vector.sub (datesVec, i - 1), d) <> LESS then
                fail (whereName ^ ": duplicate helper maturity date")
              else ()
            val ti = safeYearFrac (whereName, dc, anchor, d)
            val () =
              if ti <= 0.0 then
                fail (whereName ^ ": helper maturity year fraction must be positive")
              else if i > 0 andalso ti <= Array.sub (timesArr, i - 1) then
                fail (whereName ^ ": helper maturity year fractions must be strictly increasing")
              else ()
          in
            Array.update (timesArr, i, ti);
            checkDates (i + 1)
          end
      val () = checkDates 0
      val timesVec = Array.vector timesArr
      val zsArr : real Array.array = Array.array (n, 0.04)

      fun makeCurvePrefix (len : int, overrideIdx : int, overrideZ : real) : t =
        let
          val pil =
            Vector.tabulate (len, fn i =>
              let
                val zi = if i = overrideIdx then overrideZ else Array.sub (zsArr, i)
                val ti = Vector.sub (timesVec, i)
                val dfi = checkPosFinite (whereName, Math.exp (Real.~ (zi * ti)))
              in
                (Vector.sub (datesVec, i), dfi)
              end)
          val ts = Vector.tabulate (len, fn i => Vector.sub (timesVec, i))
        in
          buildCheckedCurve {
            id = curveId,
            currency = ccy,
            asOf = anchor,
            dayCount = dc,
            interp = interpKind,
            pillars = pil,
            times = ts
          }
        end

      (* Pass 0: sequential stripping on prefix 0 .. k. *)
      fun stripPrefix k =
        if k >= n then ()
        else
          let
            val ph = Vector.sub (helpersVec, k)
            val tk = Vector.sub (timesVec, k)
            val guess = if k = 0 then 0.04 else Array.sub (zsArr, k - 1)
            fun obj zTrial =
              let
                val cTrial = makeCurvePrefix (k + 1, k, zTrial)
              in
                evalHelperResidual (anchor, discCurveOpt, cTrial, ph)
              end
            val zSol = solveZeroRate (whereName, prepLabel ph, obj, guess, tk)
          in
            Array.update (zsArr, k, zSol);
            stripPrefix (k + 1)
          end
      val () = stripPrefix 0

      fun buildFull () = makeCurvePrefix (n, ~1, 0.0)

      fun maxResidual (curve : t) : real =
        let
          fun go (i, acc) =
            if i >= n then acc
            else
              let
                val r = Real.abs (evalHelperResidual (anchor, discCurveOpt, curve, Vector.sub (helpersVec, i)))
              in
                go (i + 1, Real.max (acc, r))
              end
        in
          go (0, 0.0)
        end

      (* Outer Gauss-Seidel polish for non-local interpolants (MonotonePchipZero,
         LogCubicDiscount) so every calibration instrument reprices to < 1e~14. *)
      fun polish (sweep : int) : t =
        let
          val cur = buildFull ()
          val err = maxResidual cur
        in
          if err < 1.0e~14 then cur
          else if sweep >= 50 then
            if err < 1.0e~12 then cur
            else fail (whereName ^ ": iterative spline bootstrap failed to converge (max residual "
                       ^ Real.toString err ^ ")")
          else
            let
              fun updateK k =
                if k >= n then ()
                else
                  let
                    val ph = Vector.sub (helpersVec, k)
                    val tk = Vector.sub (timesVec, k)
                    val curZ = Array.sub (zsArr, k)
                    fun obj zTrial =
                      let
                        val cTrial = makeCurvePrefix (n, k, zTrial)
                      in
                        evalHelperResidual (anchor, discCurveOpt, cTrial, ph)
                      end
                    val zSol = solveZeroRate (whereName, prepLabel ph, obj, curZ, tk)
                  in
                    Array.update (zsArr, k, zSol);
                    updateK (k + 1)
                  end
            in
              updateK 0;
              polish (sweep + 1)
            end
        end
    in
      case interpKind of
        LogLinearDiscount =>
          let
            val cur = buildFull ()
            val err = maxResidual cur
          in
            if err < 1.0e~12 then cur
            else polish 0
          end
      | MonotonePchipZero => if n >= 2 then polish 0 else buildFull ()
      | LogCubicDiscount => if n >= 2 then polish 0 else buildFull ()
    end

  fun bootstrapDiscount {
      id = curveId : string,
      currency = ccy : Money.currency,
      asOf = anchor : CivilDate.t,
      dayCount = dc : BusinessCalendar.day_count,
      interp = interpKind : interp_kind,
      helpers = hs : rate_helper list
    } : t =
    bootstrapCore ("bootstrapDiscount", curveId, ccy, anchor, dc, interpKind, NONE, hs)

  fun bootstrapProjection {
      id = curveId : string,
      currency = ccy : Money.currency,
      asOf = anchor : CivilDate.t,
      dayCount = dc : BusinessCalendar.day_count,
      interp = interpKind : interp_kind,
      discountCurve = discCurve : t,
      helpers = hs : rate_helper list
    } : t =
    let
      val () =
        if #currency discCurve <> ccy then
          fail ("bootstrapProjection: discountCurve currency ("
                ^ Money.currencyCode (#currency discCurve)
                ^ ") does not match projection currency ("
                ^ Money.currencyCode ccy ^ ")")
        else if #asOf discCurve <> anchor then
          fail "bootstrapProjection: discountCurve asOf does not match projection asOf"
        else ()
    in
      bootstrapCore ("bootstrapProjection", curveId, ccy, anchor, dc, interpKind, SOME discCurve, hs)
    end

  fun bootstrapFxImpliedDiscount {
      id = curveId : string,
      quoteCurrency = quoteCcy : Money.currency,
      asOf = anchor : CivilDate.t,
      dayCount = dc : BusinessCalendar.day_count,
      interp = interpKind : interp_kind,
      spotQuotePerBase = spot : real,
      baseDiscountCurve = baseCurve : t,
      pillars = fxPillars : {tenorLabel : string, maturity : CivilDate.t, outrightForward : real} list
    } : t =
    let
      val s0 = checkPosFinite ("bootstrapFxImpliedDiscount", spot)
      val () =
        if #asOf baseCurve <> anchor then
          fail "bootstrapFxImpliedDiscount: baseDiscountCurve asOf does not match asOf"
        else ()
      val n = List.length fxPillars
      val () =
        if n = 0 then fail "bootstrapFxImpliedDiscount: pillars must be non-empty"
        else if n > maxPillars then
          fail ("bootstrapFxImpliedDiscount: pillar count " ^ Int.toString n
                ^ " exceeds maxPillars (" ^ Int.toString maxPillars ^ ")")
        else ()
      fun convert ([], _, acc) = Vector.fromList (List.rev acc)
        | convert ({tenorLabel, maturity, outrightForward} :: rest, prevOpt, acc) =
            let
              val fwd = checkPosFinite ("bootstrapFxImpliedDiscount (" ^ tenorLabel ^ ")", outrightForward)
              val () =
                if CivilDate.compare (anchor, maturity) <> LESS then
                  fail ("bootstrapFxImpliedDiscount: pillar " ^ tenorLabel ^ " maturity must be after asOf")
                else ()
              val () =
                case prevOpt of
                  NONE => ()
                | SOME prevMat =>
                    if CivilDate.compare (prevMat, maturity) <> LESS then
                      fail ("bootstrapFxImpliedDiscount: pillar maturities must be strictly increasing at "
                            ^ tenorLabel)
                    else ()
              val pBase = discount (baseCurve, maturity)
              val pQuote = checkPosFinite ("bootstrapFxImpliedDiscount (" ^ tenorLabel ^ ")", (s0 / fwd) * pBase)
            in
              convert (rest, SOME maturity, (maturity, pQuote) :: acc)
            end
      val dfPillars = convert (fxPillars, NONE, [])
    in
      fromDiscountFactors {
        id = curveId,
        currency = quoteCcy,
        asOf = anchor,
        dayCount = dc,
        interp = interpKind,
        pillars = dfPillars
      }
    end
end
