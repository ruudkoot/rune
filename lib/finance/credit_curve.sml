(* Single-name credit survival and piecewise-constant hazard-rate curves
   bootstrapped from ISDA standard par CDS spread quotes
   (docs/plans/lib/finance.md, M2). *)

(* Implements: CREDIT_CURVE *)
structure CreditCurve :> CREDIT_CURVE =
struct
  type cds_quote = {
    tenorLabel : string,
    maturity : CivilDate.t,
    parSpreadBps : real,
    runningCouponBps : real,
    paymentTenor : BusinessCalendar.tenor,
    calendar : BusinessCalendar.t,
    roll : BusinessCalendar.roll_convention,
    dayCount : BusinessCalendar.day_count,
    accruedOnDefault : bool
  }

  type t = {
    entityId : string,
    currency : Money.currency,
    asOf : CivilDate.t,
    recoveryRate : real,
    dayCount : BusinessCalendar.day_count,
    knots : (CivilDate.t * real) vector,
    times : real vector,
    hazards : real vector,
    cumHazard : real vector
  }

  val maxKnots : int = 256

  val epsMach : real = 2.220446049250313e~16

  fun failExn (whereName, msg) =
    let val full = "CreditCurve." ^ whereName ^ ": " ^ msg
    in FinanceError.Error {code = FinanceUtil.classifyCode (FinanceError.InvalidCurve, full), message = full} end

  fun fail msg =
    FinanceError.fail (FinanceUtil.classifyCode (FinanceError.InvalidCurve, msg), "CreditCurve." ^ msg)

  fun checkFinite (whereName : string, x : real) : real =
    FinanceUtil.checkFinite failExn (whereName, "value", x)
    handle FinanceError.Error _ => fail (whereName ^ ": non-finite value")

  fun checkRecovery (whereName : string, r : real) : real =
    if Real.isFinite r andalso r >= 0.0 andalso r < 1.0 then r
    else fail (whereName ^ ": recoveryRate must be finite and in [0.0, 1.0)")

  fun checkHazard (whereName : string, lam : real) : real =
    if Real.isFinite lam andalso lam >= 0.0 then lam
    else fail (whereName ^ ": hazardRate must be finite and non-negative")

  fun safeYearFrac (whereName : string, dc : BusinessCalendar.day_count, d1 : CivilDate.t, d2 : CivilDate.t) : real =
    FinanceUtil.safeYearFrac failExn (whereName, dc, d1, d2)

  fun buildChecked {
      entityId = eid : string,
      currency = ccy : Money.currency,
      asOf = anchor : CivilDate.t,
      recoveryRate = recov : real,
      dayCount = dc : BusinessCalendar.day_count,
      knots = ks : (CivilDate.t * real) vector,
      times = ts : real vector
    } : t =
    let
      val n = Vector.length ks
      val hazards = Vector.tabulate (n, fn i => #2 (Vector.sub (ks, i)))
      val cumArr : real Array.array = Array.array (n, 0.0)
      fun fillCum (i, prevT, prevH) =
        if i >= n then ()
        else
          let
            val ti = Vector.sub (ts, i)
            val lami = Vector.sub (hazards, i)
            val hi = checkFinite ("buildChecked", prevH + lami * (ti - prevT))
          in
            Array.update (cumArr, i, hi);
            fillCum (i + 1, ti, hi)
          end
      val () = fillCum (0, 0.0, 0.0)
    in
      {
        entityId = eid,
        currency = ccy,
        asOf = anchor,
        recoveryRate = recov,
        dayCount = dc,
        knots = ks,
        times = ts,
        hazards = hazards,
        cumHazard = Array.vector cumArr
      }
    end

  fun flat {
      entityId = eid : string,
      currency = ccy : Money.currency,
      asOf = anchor : CivilDate.t,
      hazardRate = lam : real,
      recoveryRate = recov : real,
      dayCount = dc : BusinessCalendar.day_count
    } : t =
    let
      val h = checkHazard ("flat", lam)
      val r = checkRecovery ("flat", recov)
      val d1 =
        CivilDate.addPeriod CivilDate.ConstrainEndOfMonth
          (anchor, {years = 1, months = 0, weeks = 0, days = 0})
        handle CivilDate.CalendarError msg => fail ("flat: " ^ msg)
      val t1 = safeYearFrac ("flat", dc, anchor, d1)
      val () =
        if t1 <= 0.0 then fail "flat: 1-year knot has non-positive year fraction"
        else ()
    in
      buildChecked {
        entityId = eid,
        currency = ccy,
        asOf = anchor,
        recoveryRate = r,
        dayCount = dc,
        knots = Vector.fromList [(d1, h)],
        times = Vector.fromList [t1]
      }
    end

  fun fromPiecewiseHazard {
      entityId = eid : string,
      currency = ccy : Money.currency,
      asOf = anchor : CivilDate.t,
      recoveryRate = recov : real,
      dayCount = dc : BusinessCalendar.day_count,
      knots = ks : (CivilDate.t * real) vector
    } : t =
    let
      val r = checkRecovery ("fromPiecewiseHazard", recov)
      val n = Vector.length ks
      val () =
        if n = 0 then fail "fromPiecewiseHazard: knots must be non-empty"
        else if n > maxKnots then
          fail ("fromPiecewiseHazard: knot count " ^ Int.toString n
                ^ " exceeds maxKnots (" ^ Int.toString maxKnots ^ ")")
        else ()
      val timesArr : real Array.array = Array.array (n, 0.0)
      fun validate i =
        if i >= n then ()
        else
          let
            val (d, lam) = Vector.sub (ks, i)
            val _ = checkHazard ("fromPiecewiseHazard", lam)
            val () =
              if CivilDate.compare (anchor, d) <> LESS then
                fail "fromPiecewiseHazard: knot date must be strictly after asOf"
              else ()
            val () =
              if i > 0 then
                let
                  val (prevD, _) = Vector.sub (ks, i - 1)
                in
                  if CivilDate.compare (prevD, d) <> LESS then
                    fail "fromPiecewiseHazard: knot dates must be strictly increasing"
                  else ()
                end
              else ()
            val ti = safeYearFrac ("fromPiecewiseHazard", dc, anchor, d)
            val () =
              if ti <= 0.0 then
                fail "fromPiecewiseHazard: knot year fraction must be positive"
              else if i > 0 andalso ti <= Array.sub (timesArr, i - 1) then
                fail "fromPiecewiseHazard: knot year fractions must be strictly increasing"
              else ()
          in
            Array.update (timesArr, i, ti);
            validate (i + 1)
          end
      val () = validate 0
    in
      buildChecked {
        entityId = eid,
        currency = ccy,
        asOf = anchor,
        recoveryRate = r,
        dayCount = dc,
        knots = ks,
        times = Array.vector timesArr
      }
    end

  (* ---- Accessors ---- *)

  fun entityId (c : t) : string = #entityId c
  fun currency (c : t) : Money.currency = #currency c
  fun asOf (c : t) : CivilDate.t = #asOf c
  fun recoveryRate (c : t) : real = #recoveryRate c
  fun knots (c : t) : (CivilDate.t * real) vector = #knots c

  (* ---- Evaluation ---- *)

  (* Binary search returning index i in 1 .. len - 1 such that times[i - 1] < t <= times[i],
     given times[0] < t <= times[len - 1] and len >= 2. *)
  fun findSegmentVec (times : real vector, len : int, tYears : real) : int =
    BinarySearch.partitionPoint (fn j => Vector.sub (times, j) < tYears) (1, len - 1)

  fun cumHazardEval (
      times : real vector,
      hazards : real vector,
      cumH : real vector,
      len : int,
      tYears : real
    ) : real =
    if Real.== (tYears, 0.0) then 0.0
    else
      let
        val t0 = Vector.sub (times, 0)
        val tLast = Vector.sub (times, len - 1)
      in
        if tYears <= t0 then
          Vector.sub (hazards, 0) * tYears
        else if tYears > tLast then
          Vector.sub (cumH, len - 1) + Vector.sub (hazards, len - 1) * (tYears - tLast)
        else
          let
            val i = findSegmentVec (times, len, tYears)
          in
            Vector.sub (cumH, i - 1) + Vector.sub (hazards, i) * (tYears - Vector.sub (times, i - 1))
          end
      end

  fun hazardEval (
      times : real vector,
      hazards : real vector,
      len : int,
      tYears : real
    ) : real =
    let
      val t0 = Vector.sub (times, 0)
      val tLast = Vector.sub (times, len - 1)
    in
      if tYears <= t0 then Vector.sub (hazards, 0)
      else if tYears > tLast then Vector.sub (hazards, len - 1)
      else Vector.sub (hazards, findSegmentVec (times, len, tYears))
    end

  fun survivalAtTime (c : t, tYears : real) : real =
    if not (Real.isFinite tYears) orelse tYears < 0.0 then
      fail "survivalAtTime: time must be finite and non-negative"
    else if Real.== (tYears, 0.0) then
      1.0
    else
      let
        val ts = #times c
        val h = cumHazardEval (ts, #hazards c, #cumHazard c, Vector.length ts, tYears)
      in
        checkFinite ("survivalAtTime", Math.exp (Real.~ h))
      end

  fun survival (c : t, d : CivilDate.t) : real =
    case CivilDate.compare (d, #asOf c) of
      LESS => fail "survival: date precedes curve asOf"
    | EQUAL => 1.0
    | GREATER =>
        let
          val tYears = safeYearFrac ("survival", #dayCount c, #asOf c, d)
        in
          if tYears < 0.0 then fail "survival: negative year fraction"
          else survivalAtTime (c, tYears)
        end

  fun forwardSurvival (c : t, d1 : CivilDate.t, d2 : CivilDate.t) : real =
    if CivilDate.compare (d1, #asOf c) = LESS then
      fail "forwardSurvival: start date precedes curve asOf"
    else if CivilDate.compare (d2, d1) = LESS then
      fail "forwardSurvival: end date precedes start date"
    else if d1 = d2 then
      1.0
    else
      let
        val ts = #times c
        val n = Vector.length ts
        val t1 = if d1 = #asOf c then 0.0 else safeYearFrac ("forwardSurvival", #dayCount c, #asOf c, d1)
        val t2 = safeYearFrac ("forwardSurvival", #dayCount c, #asOf c, d2)
        val () =
          if t1 < 0.0 orelse t2 < 0.0 then fail "forwardSurvival: negative year fraction"
          else ()
        val h1 = cumHazardEval (ts, #hazards c, #cumHazard c, n, t1)
        val h2 = cumHazardEval (ts, #hazards c, #cumHazard c, n, t2)
      in
        checkFinite ("forwardSurvival", Math.exp (h1 - h2))
      end

  fun defaultProb (c : t, d : CivilDate.t) : real =
    case CivilDate.compare (d, #asOf c) of
      LESS => fail "defaultProb: date precedes curve asOf"
    | EQUAL => 0.0
    | GREATER =>
        let
          val tYears = safeYearFrac ("defaultProb", #dayCount c, #asOf c, d)
        in
          if tYears < 0.0 then fail "defaultProb: negative year fraction"
          else if Real.== (tYears, 0.0) then 0.0
          else
            let
              val ts = #times c
              val h = cumHazardEval (ts, #hazards c, #cumHazard c, Vector.length ts, tYears)
              val pd = Real.~ (Special.expm1 (Real.~ h))
            in
              checkFinite ("defaultProb", if Real.== (pd, 0.0) then 0.0 else pd)
            end
        end

  fun hazardRateAtTime (c : t, tYears : real) : real =
    if not (Real.isFinite tYears) orelse tYears < 0.0 then
      fail "hazardRateAtTime: time must be finite and non-negative"
    else
      let
        val ts = #times c
      in
        hazardEval (ts, #hazards c, Vector.length ts, tYears)
      end

  fun shiftHazardBps (c : t, bps : real) : t =
    let
      val shift = checkFinite ("shiftHazardBps", bps) * 1.0e~4
      val origKnots = #knots c
      val n = Vector.length origKnots
      val shifted =
        Vector.tabulate (n, fn i =>
          let
            val (d, lam) = Vector.sub (origKnots, i)
            val lamNew = Real.max (0.0, lam + shift)
          in
            (d, checkHazard ("shiftHazardBps", lamNew))
          end)
    in
      buildChecked {
        entityId = #entityId c,
        currency = #currency c,
        asOf = #asOf c,
        recoveryRate = #recoveryRate c,
        dayCount = #dayCount c,
        knots = shifted,
        times = #times c
      }
    end

  (* ---- Exact ISDA Sub-Interval Integrals & Safeguarded Brent ---- *)

  val phi1 = FinanceUtil.phi1
  val phi2 = FinanceUtil.phi2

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
    FinanceUtil.brentSolve (fail, whereName, f, a0, fa0, b0, fb0, tol, maxIter, 1.0e~10)

  val mergeSort = ListSort.sort
  val mergeSortedTimes = FinanceUtil.mergeSortedTimes
  val filterOpenInterval = FinanceUtil.filterOpenInterval

  (* Coupon period descriptor: (tStart, tEnd, accrualTau, pEnd). *)
  type cds_period = {
    tStart : real,
    tEnd : real,
    tau : real,
    pEnd : real
  }

  type prepared_quote = {
    label : string,
    maturity : CivilDate.t,
    tMat : real,
    spread : real,
    accruedOnDefault : bool,
    periods : cds_period list
  }

  fun normalizeSchedule (anchor : CivilDate.t, mat : CivilDate.t, rawDates : CivilDate.t list) : CivilDate.t list =
    let
      fun filterStrictlyAfter ([], _, acc) = List.rev acc
        | filterStrictlyAfter (d :: ds, prevD, acc) =
            if CivilDate.compare (d, prevD) = GREATER then
              filterStrictlyAfter (ds, d, d :: acc)
            else
              filterStrictlyAfter (ds, prevD, acc)
      val tailDates =
        case rawDates of
          [] => [mat]
        | _ :: rest =>
            let
              val kept = filterStrictlyAfter (rest, anchor, [])
            in
              case kept of
                [] => [mat]
              | _ => kept
            end
    in
      anchor :: tailDates
    end

  fun prepareQuote (
      anchor : CivilDate.t,
      discCurve : YieldCurve.t,
      q : cds_quote
    ) : prepared_quote =
    let
      val lbl = #tenorLabel q
      val mat = #maturity q
      val spreadBps = #parSpreadBps q
      val runBps = #runningCouponBps q
      val () =
        if not (Real.isFinite spreadBps) orelse spreadBps <= 0.0 then
          fail ("bootstrapCds: parSpreadBps must be positive and finite for quote " ^ lbl)
        else if not (Real.isFinite runBps) orelse runBps < 0.0 then
          fail ("bootstrapCds: runningCouponBps must be non-negative and finite for quote " ^ lbl)
        else if CivilDate.compare (anchor, mat) <> LESS then
          fail ("bootstrapCds: maturity must be strictly after asOf for quote " ^ lbl)
        else ()
      val tMat = YieldCurve.yearFrac (discCurve, mat)
      val () =
        if tMat <= 0.0 then
          fail ("bootstrapCds: maturity year fraction must be positive for quote " ^ lbl)
        else ()
      val rawDates =
        BusinessCalendar.generateSchedule {
          effective = anchor,
          termination = mat,
          tenor = #paymentTenor q,
          calendar = #calendar q,
          roll = #roll q,
          stub = BusinessCalendar.ShortFront,
          endOfMonth = false,
          maxPeriods = 2000
        }
        handle CivilDate.CalendarError msg => fail ("bootstrapCds (" ^ lbl ^ "): " ^ msg)
      val schedDates = normalizeSchedule (anchor, mat, rawDates)
      fun buildPeriods (ds : CivilDate.t list, acc : cds_period list) : cds_period list =
        case ds of
          [] => List.rev acc
        | [_] => List.rev acc
        | d1 :: (rest as d2 :: _) =>
            let
              val t1 = if d1 = anchor then 0.0 else YieldCurve.yearFrac (discCurve, d1)
              val t2 = YieldCurve.yearFrac (discCurve, d2)
              val tau = safeYearFrac ("bootstrapCds (" ^ lbl ^ ")", #dayCount q, d1, d2)
              val () =
                if t2 <= t1 orelse tau <= 0.0 then
                  fail ("bootstrapCds: non-increasing coupon period in quote " ^ lbl)
                else ()
              val p2 = YieldCurve.discountAtTime (discCurve, t2)
            in
              buildPeriods (rest, {tStart = t1, tEnd = t2, tau = tau, pEnd = p2} :: acc)
            end
      val periods = buildPeriods (schedDates, [])
      val () =
        if List.null periods then
          fail ("bootstrapCds: empty coupon schedule for quote " ^ lbl)
        else ()
    in
      {
        label = lbl,
        maturity = mat,
        tMat = tMat,
        spread = spreadBps * 1.0e~4,
        accruedOnDefault = #accruedOnDefault q,
        periods = periods
      }
    end

  fun evalCdsResidual (
      discCurve : YieldCurve.t,
      discTimes : real vector,
      recov : real,
      credTimes : real vector,
      credHazards : real vector,
      credCumH : real vector,
      credLen : int,
      pq : prepared_quote
    ) : real =
    let
      val lgd = 1.0 - recov
      val spread = #spread pq
      val doAccr = #accruedOnDefault pq
      val discLen = Vector.length discTimes

      fun evalPeriod ({tStart, tEnd, tau, pEnd} : cds_period, (protAcc : real, premAcc : real)) =
        let
          val dInner = filterOpenInterval (tStart, tEnd, discTimes, discLen)
          val cInner = filterOpenInterval (tStart, tEnd, credTimes, credLen)
          val inner = mergeSortedTimes (dInner, cInner)
          val pts = tStart :: (inner @ [tEnd])
          val periodSpan = tEnd - tStart
          val accrScale = spread * (tau / periodSpan)

          fun walkSubs (us : real list, pSum : real, aSum : real) : real * real =
            case us of
              [] => (pSum, aSum)
            | [_] => (pSum, aSum)
            | a :: (rest as b :: _) =>
                let
                  val dt = b - a
                in
                  if dt <= 1.0e~14 then
                    walkSubs (rest, pSum, aSum)
                  else
                    let
                      val pA = YieldCurve.discountAtTime (discCurve, a)
                      val f =
                        (b * YieldCurve.zeroRateAtTime (discCurve, b)
                         - a * YieldCurve.zeroRateAtTime (discCurve, a)) / dt
                      val mid = 0.5 * (a + b)
                      val lam = hazardEval (credTimes, credHazards, credLen, mid)
                      val hA = cumHazardEval (credTimes, credHazards, credCumH, credLen, a)
                      val sA = Math.exp (Real.~ hA)
                      val k = f + lam
                      val i1 = phi1 (k, dt)
                      val base = pA * sA * lam
                      val protSub = lgd * base * i1
                      val accrSub =
                        if doAccr then
                          let
                            val i2 = phi2 (k, dt)
                          in
                            accrScale * base * ((a - tStart) * i1 + i2)
                          end
                        else 0.0
                    in
                      walkSubs (rest, pSum + protSub, aSum + accrSub)
                    end
                end

          val (protP, accrP) = walkSubs (pts, 0.0, 0.0)
          val hEnd = cumHazardEval (credTimes, credHazards, credCumH, credLen, tEnd)
          val sEnd = Math.exp (Real.~ hEnd)
          val schedCoup = spread * tau * pEnd * sEnd
        in
          (protAcc + protP, premAcc + schedCoup + accrP)
        end

      val (pvProt, pvPrem) = List.foldl evalPeriod (0.0, 0.0) (#periods pq)
    in
      checkFinite ("bootstrapCds", pvProt - pvPrem)
    end

  fun bootstrapCds {
      entityId = eid : string,
      currency = ccy : Money.currency,
      asOf = anchor : CivilDate.t,
      recoveryRate = recov : real,
      discountCurve = discCurve : YieldCurve.t,
      quotes = qs : cds_quote list
    } : t =
    let
      val r = checkRecovery ("bootstrapCds", recov)
      val () =
        if YieldCurve.asOf discCurve <> anchor then
          fail "bootstrapCds: discountCurve asOf does not match asOf"
        else if YieldCurve.currency discCurve <> ccy then
          fail ("bootstrapCds: discountCurve currency ("
                ^ Money.currencyCode (YieldCurve.currency discCurve)
                ^ ") does not match credit currency ("
                ^ Money.currencyCode ccy ^ ")")
        else ()
      val n = List.length qs
      val () =
        if n = 0 then fail "bootstrapCds: quotes list must be non-empty"
        else if n > maxKnots then
          fail ("bootstrapCds: quote count " ^ Int.toString n
                ^ " exceeds maxKnots (" ^ Int.toString maxKnots ^ ")")
        else ()

      val prepped = List.map (fn q => prepareQuote (anchor, discCurve, q)) qs
      val sorted = mergeSort (fn (a, b) => CivilDate.compare (#maturity a, #maturity b)) prepped
      val quotesVec = Vector.fromList sorted

      val datesVec = Vector.tabulate (n, fn i => #maturity (Vector.sub (quotesVec, i)))
      val timesVec = Vector.tabulate (n, fn i => #tMat (Vector.sub (quotesVec, i)))

      fun checkStrict i =
        if i >= n then ()
        else
          let
            val () =
              if i > 0 then
                if CivilDate.compare (Vector.sub (datesVec, i - 1), Vector.sub (datesVec, i)) <> LESS then
                  fail "bootstrapCds: duplicate CDS quote maturity date"
                else if Vector.sub (timesVec, i) <= Vector.sub (timesVec, i - 1) then
                  fail "bootstrapCds: CDS quote maturity year fractions must be strictly increasing"
                else ()
              else ()
          in
            checkStrict (i + 1)
          end
      val () = checkStrict 0

      val discPillars = YieldCurve.pillars discCurve
      val discTimes =
        Vector.tabulate (Vector.length discPillars, fn i =>
          YieldCurve.yearFrac (discCurve, #1 (Vector.sub (discPillars, i))))

      val lamsArr : real Array.array = Array.array (n, 0.0)

      fun makeTrialVectors (len : int, overrideIdx : int, overrideLam : real) : real vector * real vector * real vector =
        let
          val ts = Vector.tabulate (len, fn i => Vector.sub (timesVec, i))
          val hs = Vector.tabulate (len, fn i =>
            if i = overrideIdx then overrideLam else Array.sub (lamsArr, i))
          val cumArr : real Array.array = Array.array (len, 0.0)
          fun fill (i, prevT, prevH) =
            if i >= len then ()
            else
              let
                val ti = Vector.sub (ts, i)
                val hi = prevH + Vector.sub (hs, i) * (ti - prevT)
              in
                Array.update (cumArr, i, hi);
                fill (i + 1, ti, hi)
              end
          val () = fill (0, 0.0, 0.0)
        in
          (ts, hs, Array.vector cumArr)
        end

      fun solveHazard (len : int, idx : int, pq : prepared_quote) : real =
        let
          val lbl = #label pq
          fun obj lamTrial =
            let
              val (ts, hs, ch) = makeTrialVectors (len, idx, lamTrial)
            in
              evalCdsResidual (discCurve, discTimes, r, ts, hs, ch, len, pq)
            end
          val f0 = obj 0.0
        in
          if Real.abs f0 <= 1.0e~14 then 0.0
          else if f0 > 1.0e~12 then
            fail ("bootstrapCds: negative implied hazard intensity for quote " ^ lbl)
          else if f0 > 0.0 then 0.0
          else
            let
              val upperGrid = [1.0e~4, 1.0e~3, 1.0e~2, 5.0e~2, 0.15, 0.5, 1.5, 5.0, 20.0, 100.0, 500.0]
              fun findUpper ([], _, _) =
                    fail ("bootstrapCds: unable to bracket positive hazard rate for quote " ^ lbl)
                | findUpper (hi :: rest, lo, flo) =
                    let
                      val fhi = obj hi
                    in
                      if Real.abs fhi <= 1.0e~14 then hi
                      else if fhi > 0.0 then
                        brentSolve ("bootstrapCds (" ^ lbl ^ ")", obj, lo, flo, hi, fhi, 1.0e~14,
                          #maxBootstrapIters FinanceLimits.default)
                      else
                        findUpper (rest, hi, fhi)
                    end
            in
              findUpper (upperGrid, 0.0, f0)
            end
        end

      fun strip k =
        if k >= n then ()
        else
          let
            val pq = Vector.sub (quotesVec, k)
            val lamSol = solveHazard (k + 1, k, pq)
          in
            Array.update (lamsArr, k, lamSol);
            strip (k + 1)
          end
      val () = strip 0

      fun maxResidual () : real =
        let
          val (ts, hs, ch) = makeTrialVectors (n, ~1, 0.0)
          fun go (i, acc) =
            if i >= n then acc
            else
              let
                val err = Real.abs (evalCdsResidual (discCurve, discTimes, r, ts, hs, ch, n, Vector.sub (quotesVec, i)))
              in
                go (i + 1, Real.max (acc, err))
              end
        in
          go (0, 0.0)
        end

      (* Optional polish only if any adjusted schedule end extended past a knot date. *)
      fun polish sweep =
        let
          val err = maxResidual ()
        in
          if err < 1.0e~15 then ()
          else if sweep >= 30 then
            if err < 1.0e~12 then ()
            else fail ("bootstrapCds: failed to converge across overlapping maturities (max residual "
                       ^ Real.toString err ^ ")")
          else
            let
              fun updateK k =
                if k >= n then ()
                else
                  let
                    val pq = Vector.sub (quotesVec, k)
                    val lamSol = solveHazard (n, k, pq)
                  in
                    Array.update (lamsArr, k, lamSol);
                    updateK (k + 1)
                  end
            in
              updateK 0;
              polish (sweep + 1)
            end
        end
      val () = polish 0

      val finalKnots = Vector.tabulate (n, fn i => (Vector.sub (datesVec, i), Array.sub (lamsArr, i)))
    in
      buildChecked {
        entityId = eid,
        currency = ccy,
        asOf = anchor,
        recoveryRate = r,
        dayCount = YieldCurve.dayCount discCurve,
        knots = finalKnots,
        times = timesVec
      }
    end
end
