(* Strongly typed canonical financial instruments across Cash, FX, Equity,
   Fixed Income, Interest Rate Derivatives, Credit Default Swaps, and bespoke
   CustomContract payoffs, with lossless lowering to Contract.t, directed
   trade perspective, and portfolio containers
   (docs/plans/lib/finance.md, M7). *)

(* Implements: INSTRUMENT *)
structure Instrument :> INSTRUMENT =
struct
  datatype call_put =
      Call
    | Put

  datatype pay_receive =
      PayFixed
    | ReceiveFixed

  datatype protection_side =
      ProtectionBuyer
    | ProtectionSeller

  datatype exercise_style =
      EuropeanExercise
    | BermudanExercise of CivilDate.t vector
    | AmericanExercise of {gridSteps : int}

  datatype barrier_kind =
      UpAndOut
    | DownAndOut
    | UpAndIn
    | DownAndIn
    | DoubleKnockOut of real

  type barrier_spec = {
    kind : barrier_kind,
    level : real,
    rebate : real,
    observationDates : CivilDate.t vector option
  }

  datatype asian_kind =
      ArithmeticAverage
    | GeometricAverage

  datatype basket_payoff =
      WeightedSumBasket of real vector
    | BestOfBasket of real vector
    | WorstOfBasket of real vector
    | OutperformanceBasket of real * real

  datatype bond_coupon =
      ZeroCouponBond
    | FixedCouponBond of {
        couponRate : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count
      }
    | FloatingRateBond of {
        indexCurveId : string,
        indexName : string,
        spreadBps : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count
      }

  datatype cap_floor_kind =
      Cap
    | Floor

  type swaption_swap = {
    currency : Money.currency,
    notional : real,
    strikeRate : real,
    fixedSchedule : BusinessCalendar.schedule_spec,
    fixedDayCount : BusinessCalendar.day_count,
    floatSchedule : BusinessCalendar.schedule_spec,
    floatDayCount : BusinessCalendar.day_count,
    discountCurveId : string,
    projectionCurveId : string
  }

  datatype t =
      Cash of {
        currency : Money.currency,
        amount : real,
        settlementDate : CivilDate.t
      }
    | FxForward of {
        baseCcy : Money.currency,
        quoteCcy : Money.currency,
        notionalBase : real,
        strike : real,
        deliveryDate : CivilDate.t,
        settlementCcy : Money.currency option
      }
    | FxSwap of {
        baseCcy : Money.currency,
        quoteCcy : Money.currency,
        notionalBase : real,
        nearDate : CivilDate.t,
        nearRate : real,
        farDate : CivilDate.t,
        farRate : real
      }
    | FxOption of {
        baseCcy : Money.currency,
        quoteCcy : Money.currency,
        volSurfaceId : string,
        optionKind : call_put,
        exercise : exercise_style,
        barrier : barrier_spec option,
        notionalBase : real,
        strike : real,
        expiryDate : CivilDate.t,
        deliveryDate : CivilDate.t
      }
    | EquitySpot of {
        ticker : string,
        shares : real
      }
    | EquityOption of {
        ticker : string,
        optionKind : call_put,
        exercise : exercise_style,
        barrier : barrier_spec option,
        asian : (asian_kind * CivilDate.t vector) option,
        contracts : real,
        strike : real,
        expiryDate : CivilDate.t,
        settlementDate : CivilDate.t
      }
    | EquityBasketOption of {
        tickers : string vector,
        payoff : basket_payoff,
        optionKind : call_put,
        exercise : exercise_style,
        currency : Money.currency,
        notional : real,
        strike : real,
        expiryDate : CivilDate.t,
        settlementDate : CivilDate.t
      }
    | Bond of {
        currency : Money.currency,
        notional : real,
        issueDate : CivilDate.t,
        maturityDate : CivilDate.t,
        discountCurveId : string,
        issuerEntityId : string option,
        coupon : bond_coupon
      }
    | InterestRateSwap of {
        currency : Money.currency,
        side : pay_receive,
        notional : real,
        notionalSchedule : (CivilDate.t * real) list option,
        fixedRate : real,
        fixedSchedule : BusinessCalendar.schedule_spec,
        fixedDayCount : BusinessCalendar.day_count,
        floatSchedule : BusinessCalendar.schedule_spec,
        floatDayCount : BusinessCalendar.day_count,
        discountCurveId : string,
        projectionCurveId : string,
        fixingIndexId : string,
        floatSpreadBps : real
      }
    | Swaption of {
        optionSide : pay_receive,
        expiryDate : CivilDate.t,
        volSurfaceId : string,
        volQuoteType : VolSurface.vol_quote_type,
        underlyingSwap : swaption_swap
      }
    | CapFloor of {
        currency : Money.currency,
        kind : cap_floor_kind,
        notional : real,
        strikeRate : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count,
        discountCurveId : string,
        projectionCurveId : string,
        volSurfaceId : string,
        volQuoteType : VolSurface.vol_quote_type,
        fixingIndexId : string
      }
    | CreditDefaultSwap of {
        referenceEntityId : string,
        currency : Money.currency,
        side : protection_side,
        notional : real,
        runningCouponBps : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count,
        discountCurveId : string,
        upfrontAmount : real,
        upfrontDate : CivilDate.t option,
        accruedOnDefault : bool
      }
    | CustomContract of {
        label : string,
        productClass : Legal.product_class,
        reportingCcy : Money.currency,
        contract : Contract.t
      }

  type trade = {
    id : string,
    instrument : t,
    ourParty : Legal.party_id,
    counterparty : Legal.party_id,
    tradeDate : CivilDate.t,
    masterAgreementId : string option,
    csaId : string option,
    book : string option
  }

  type portfolio = {
    id : string,
    ourParty : Legal.party_id,
    reportingCurrency : Money.currency,
    trades : trade vector
  }

  val maxPortfolioTrades = 100000

  (* Maximum discrete monitoring dates synthesized for continuous barrier lowering. *)
  val maxContinuousBarrierDates = 252

  (* ---- Internal Error & Validation Helpers ---- *)

  fun fail (whereName : string, msg : string) : 'a =
    raise Money.FinanceError ("Instrument." ^ whereName ^ ": " ^ msg)

  fun checkNonEmpty (whereName : string, fieldName : string, s : string) : unit =
    if String.size s > 0 then ()
    else fail (whereName, fieldName ^ " must be non-empty")

  fun checkFinite (whereName : string, fieldName : string, x : real) : unit =
    if Real.isFinite x then ()
    else fail (whereName, fieldName ^ " must be finite")

  fun checkPosFinite (whereName : string, fieldName : string, x : real) : unit =
    if Real.isFinite x andalso x > 0.0 then ()
    else fail (whereName, fieldName ^ " must be strictly positive and finite")

  fun checkNonNegFinite (whereName : string, fieldName : string, x : real) : unit =
    if Real.isFinite x andalso x >= 0.0 then ()
    else fail (whereName, fieldName ^ " must be non-negative and finite")

  fun checkDistinctCcys (whereName : string, b : Money.currency, q : Money.currency) : unit =
    if b = q then
      fail (whereName, "baseCcy and quoteCcy must differ (" ^ Money.currencyCode b ^ ")")
    else ()

  fun safeGenerateSchedule (whereName : string, spec : BusinessCalendar.schedule_spec) : CivilDate.t list =
    BusinessCalendar.generateSchedule spec
    handle CivilDate.CalendarError msg => fail (whereName, "invalid schedule: " ^ msg)

  fun safeYearFrac (whereName : string, dc : BusinessCalendar.day_count, d1 : CivilDate.t, d2 : CivilDate.t) : real =
    let
      val yf =
        BusinessCalendar.yearFraction dc (d1, d2)
        handle CivilDate.CalendarError msg => fail (whereName, "day-count error: " ^ msg)
    in
      if Real.isFinite yf andalso yf > 0.0 then yf
      else fail (whereName, "non-positive or non-finite accrual year fraction")
    end

  fun schedulePeriods (whereName : string, spec : BusinessCalendar.schedule_spec) : (CivilDate.t * CivilDate.t) list =
    let
      val dates = safeGenerateSchedule (whereName, spec)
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

  fun scheduleLastDate (spec : BusinessCalendar.schedule_spec) : CivilDate.t =
    let
      val datesOpt =
        (SOME (BusinessCalendar.generateSchedule spec))
        handle CivilDate.CalendarError _ => NONE
    in
      case datesOpt of
        SOME ds =>
          (case listLastOpt ds of
             SOME last => last
           | NONE => #termination spec)
      | NONE => #termination spec
    end

  (* ---- Deterministic Sorting & Balanced AVL String Set ---- *)

  fun sortAndDedup (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs', []) = xs'
        | merge (x :: xt, y :: yt) =
            (case cmp (x, y) of
               LESS => x :: merge (xt, y :: yt)
             | GREATER => y :: merge (x :: xt, yt)
             | EQUAL => x :: merge (xt, yt))
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (x :: y :: rest) =
            let val (l, r) = split rest
            in (x :: l, y :: r) end
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let val (l, r) = split ys
            in merge (msort l, msort r) end
    in
      msort xs
    end

  datatype sset =
      SEmpty
    | SNode of int * string * sset * sset

  fun ssetHeight SEmpty = 0
    | ssetHeight (SNode (h, _, _, _)) = h

  fun ssetMk (k, l, r) =
    SNode (1 + Int.max (ssetHeight l, ssetHeight r), k, l, r)

  fun ssetRotRight (SNode (_, k, SNode (_, lk, ll, lr), r)) =
        ssetMk (lk, ll, ssetMk (k, lr, r))
    | ssetRotRight tr = tr

  fun ssetRotLeft (SNode (_, k, l, SNode (_, rk, rl, rr))) =
        ssetMk (rk, ssetMk (k, l, rl), rr)
    | ssetRotLeft tr = tr

  fun ssetBalance (k, l, r) =
    let
      val hl = ssetHeight l
      val hr = ssetHeight r
    in
      if hl > hr + 1 then
        (case l of
           SNode (_, _, ll, lr) =>
             if ssetHeight lr > ssetHeight ll then
               ssetRotRight (ssetMk (k, ssetRotLeft l, r))
             else
               ssetRotRight (ssetMk (k, l, r))
         | SEmpty => ssetMk (k, l, r))
      else if hr > hl + 1 then
        (case r of
           SNode (_, _, rl, rr) =>
             if ssetHeight rl > ssetHeight rr then
               ssetRotLeft (ssetMk (k, l, ssetRotRight r))
             else
               ssetRotLeft (ssetMk (k, l, r))
         | SEmpty => ssetMk (k, l, r))
      else
        ssetMk (k, l, r)
    end

  fun ssetMember (SEmpty, _) = false
    | ssetMember (SNode (_, nk, l, r), k) =
        (case String.compare (k, nk) of
           LESS => ssetMember (l, k)
         | GREATER => ssetMember (r, k)
         | EQUAL => true)

  fun ssetInsert (SEmpty, k) = SNode (1, k, SEmpty, SEmpty)
    | ssetInsert (SNode (_, nk, l, r), k) =
        (case String.compare (k, nk) of
           LESS => ssetBalance (nk, ssetInsert (l, k), r)
         | GREATER => ssetBalance (nk, l, ssetInsert (r, k))
         | EQUAL => ssetMk (k, l, r))

  fun countDistinctStrings (v : string vector) : int =
    let
      val len = Vector.length v
      fun go (i, seen, acc) =
        if i >= len then acc
        else
          let
            val s = Vector.sub (v, i)
          in
            if ssetMember (seen, s) then go (i + 1, seen, acc)
            else go (i + 1, ssetInsert (seen, s), acc + 1)
          end
    in
      go (0, SEmpty, 0)
    end

  (* ---- Structural Validation Helpers ---- *)

  fun checkStrictlyIncreasingDates (
      whereName : string,
      fieldName : string,
      dates : CivilDate.t vector,
      maxAllowed : int,
      upperBoundOpt : CivilDate.t option
    ) : unit =
    let
      val len = Vector.length dates
      val () =
        if len = 0 then fail (whereName, fieldName ^ " must be non-empty")
        else if len > maxAllowed then
          fail (whereName, fieldName ^ " length (" ^ Int.toString len
                           ^ ") exceeds limit (" ^ Int.toString maxAllowed ^ ")")
        else ()
      fun go i =
        if i >= len then ()
        else
          let
            val d = Vector.sub (dates, i)
            val () =
              if i > 0 then
                let val prev = Vector.sub (dates, i - 1)
                in
                  if CivilDate.compare (prev, d) <> LESS then
                    fail (whereName, fieldName ^ " must be strictly increasing")
                  else ()
                end
              else ()
            val () =
              case upperBoundOpt of
                NONE => ()
              | SOME ub =>
                  if CivilDate.compare (d, ub) = GREATER then
                    fail (whereName, fieldName ^ " contains a date after expiryDate")
                  else ()
          in
            go (i + 1)
          end
    in
      go 0
    end

  fun checkExerciseStyle (whereName : string, ex : exercise_style, expiryDate : CivilDate.t) : unit =
    case ex of
      EuropeanExercise => ()
    | BermudanExercise dates =>
        checkStrictlyIncreasingDates (whereName, "BermudanExercise dates", dates,
                                      Contract.maxExerciseDates, SOME expiryDate)
    | AmericanExercise {gridSteps} =>
        if gridSteps < 1 then
          fail (whereName, "AmericanExercise gridSteps must be >= 1")
        else ()

  fun checkBarrierSpec (whereName : string, bOpt : barrier_spec option, expiryDate : CivilDate.t) : unit =
    case bOpt of
      NONE => ()
    | SOME {kind, level, rebate, observationDates} =>
        let
          val () = checkPosFinite (whereName, "barrier.level", level)
          val () = checkNonNegFinite (whereName, "barrier.rebate", rebate)
          val () =
            case kind of
              DoubleKnockOut upperLevel =>
                let
                  val () = checkPosFinite (whereName, "barrier.upperLevel", upperLevel)
                in
                  if upperLevel <= level then
                    fail (whereName, "DoubleKnockOut upperLevel must exceed level")
                  else ()
                end
            | _ => ()
          val () =
            case observationDates of
              NONE => ()
            | SOME ds =>
                checkStrictlyIncreasingDates (whereName, "barrier.observationDates", ds,
                                              Contract.maxContractNodes, SOME expiryDate)
        in
          ()
        end

  fun checkNotionalSchedule (whereName : string, nsOpt : (CivilDate.t * real) list option) : unit =
    case nsOpt of
      NONE => ()
    | SOME [] => fail (whereName, "notionalSchedule must be non-empty when supplied")
    | SOME rows =>
        let
          fun go ([], _) = ()
            | go ((d, n) :: rest, prevOpt) =
                let
                  val () = checkNonNegFinite (whereName, "notionalSchedule entry", n)
                  val () =
                    case prevOpt of
                      NONE => ()
                    | SOME prevD =>
                        if CivilDate.compare (prevD, d) <> LESS then
                          fail (whereName, "notionalSchedule dates must be strictly increasing")
                        else ()
                in
                  go (rest, SOME d)
                end
        in
          go (rows, NONE)
        end

  fun checkBasketPayoff (whereName : string, nTickers : int, payoff : basket_payoff, strike : real) : unit =
    let
      val () =
        if nTickers < 1 then
          fail (whereName, "EquityBasketOption tickers must be non-empty")
        else ()
    in
      case payoff of
        WeightedSumBasket weights =>
          let
            val () =
              if Vector.length weights <> nTickers then
                fail (whereName, "WeightedSumBasket weights length must match tickers")
              else ()
            val () =
              Vector.app (fn w => checkFinite (whereName, "WeightedSumBasket weight", w)) weights
          in
            checkFinite (whereName, "strike", strike)
          end
      | BestOfBasket refs =>
          let
            val () =
              if Vector.length refs <> nTickers then
                fail (whereName, "BestOfBasket refs length must match tickers")
              else ()
            val () =
              Vector.app (fn r => checkPosFinite (whereName, "BestOfBasket ref", r)) refs
          in
            checkNonNegFinite (whereName, "strike", strike)
          end
      | WorstOfBasket refs =>
          let
            val () =
              if Vector.length refs <> nTickers then
                fail (whereName, "WorstOfBasket refs length must match tickers")
              else ()
            val () =
              Vector.app (fn r => checkPosFinite (whereName, "WorstOfBasket ref", r)) refs
          in
            checkNonNegFinite (whereName, "strike", strike)
          end
      | OutperformanceBasket (w1, w2) =>
          let
            val () =
              if nTickers <> 2 then
                fail (whereName, "OutperformanceBasket requires exactly 2 tickers")
              else ()
            val () = checkFinite (whereName, "OutperformanceBasket w1", w1)
            val () = checkFinite (whereName, "OutperformanceBasket w2", w2)
          in
            checkFinite (whereName, "strike", strike)
          end
    end

  fun validateInstrument (whereName : string, inst : t) : unit =
    case inst of
      Cash {amount, ...} =>
        checkFinite (whereName, "Cash.amount", amount)
    | FxForward {baseCcy, quoteCcy, notionalBase, strike, ...} =>
        (checkDistinctCcys (whereName, baseCcy, quoteCcy);
         checkFinite (whereName, "FxForward.notionalBase", notionalBase);
         checkPosFinite (whereName, "FxForward.strike", strike))
    | FxSwap {baseCcy, quoteCcy, notionalBase, nearDate, nearRate, farDate, farRate} =>
        (checkDistinctCcys (whereName, baseCcy, quoteCcy);
         checkFinite (whereName, "FxSwap.notionalBase", notionalBase);
         checkPosFinite (whereName, "FxSwap.nearRate", nearRate);
         checkPosFinite (whereName, "FxSwap.farRate", farRate);
         if CivilDate.compare (farDate, nearDate) = LESS then
           fail (whereName, "FxSwap.farDate precedes nearDate")
         else ())
    | FxOption {baseCcy, quoteCcy, volSurfaceId, exercise, barrier, notionalBase, strike, expiryDate, deliveryDate, ...} =>
        (checkDistinctCcys (whereName, baseCcy, quoteCcy);
         checkNonEmpty (whereName, "FxOption.volSurfaceId", volSurfaceId);
         checkPosFinite (whereName, "FxOption.notionalBase", notionalBase);
         checkPosFinite (whereName, "FxOption.strike", strike);
         if CivilDate.compare (deliveryDate, expiryDate) = LESS then
           fail (whereName, "FxOption.deliveryDate precedes expiryDate")
         else ();
         checkExerciseStyle (whereName, exercise, expiryDate);
         checkBarrierSpec (whereName, barrier, expiryDate))
    | EquitySpot {ticker, shares} =>
        (checkNonEmpty (whereName, "EquitySpot.ticker", ticker);
         checkFinite (whereName, "EquitySpot.shares", shares))
    | EquityOption {ticker, exercise, barrier, asian, contracts, strike, expiryDate, settlementDate, ...} =>
        (checkNonEmpty (whereName, "EquityOption.ticker", ticker);
         checkPosFinite (whereName, "EquityOption.contracts", contracts);
         checkPosFinite (whereName, "EquityOption.strike", strike);
         if CivilDate.compare (settlementDate, expiryDate) = LESS then
           fail (whereName, "EquityOption.settlementDate precedes expiryDate")
         else ();
         checkExerciseStyle (whereName, exercise, expiryDate);
         checkBarrierSpec (whereName, barrier, expiryDate);
         case asian of
           NONE => ()
         | SOME (_, obsDates) =>
             checkStrictlyIncreasingDates (whereName, "EquityOption.asian observationDates",
                                           obsDates, Contract.maxContractNodes, SOME expiryDate))
    | EquityBasketOption {tickers, payoff, exercise, notional, strike, expiryDate, settlementDate, ...} =>
        (Vector.app (fn tkr => checkNonEmpty (whereName, "EquityBasketOption.ticker", tkr)) tickers;
         checkPosFinite (whereName, "EquityBasketOption.notional", notional);
         checkBasketPayoff (whereName, Vector.length tickers, payoff, strike);
         if CivilDate.compare (settlementDate, expiryDate) = LESS then
           fail (whereName, "EquityBasketOption.settlementDate precedes expiryDate")
         else ();
         checkExerciseStyle (whereName, exercise, expiryDate))
    | Bond {notional, issueDate, maturityDate, discountCurveId, issuerEntityId, coupon, ...} =>
        (checkPosFinite (whereName, "Bond.notional", notional);
         checkNonEmpty (whereName, "Bond.discountCurveId", discountCurveId);
         if CivilDate.compare (maturityDate, issueDate) = LESS then
           fail (whereName, "Bond.maturityDate precedes issueDate")
         else ();
         (case issuerEntityId of
            NONE => ()
          | SOME eid => checkNonEmpty (whereName, "Bond.issuerEntityId", eid));
         case coupon of
           ZeroCouponBond => ()
         | FixedCouponBond {couponRate, schedule, ...} =>
             (checkFinite (whereName, "Bond.couponRate", couponRate);
              ignore (schedulePeriods (whereName, schedule)))
         | FloatingRateBond {indexCurveId, indexName, spreadBps, schedule, ...} =>
             (checkNonEmpty (whereName, "Bond.indexCurveId", indexCurveId);
              checkNonEmpty (whereName, "Bond.indexName", indexName);
              checkFinite (whereName, "Bond.spreadBps", spreadBps);
              ignore (schedulePeriods (whereName, schedule))))
    | InterestRateSwap {
        notional, notionalSchedule, fixedRate, fixedSchedule, floatSchedule,
        discountCurveId, projectionCurveId, fixingIndexId, floatSpreadBps, ...
      } =>
        (checkPosFinite (whereName, "InterestRateSwap.notional", notional);
         checkNotionalSchedule (whereName, notionalSchedule);
         checkFinite (whereName, "InterestRateSwap.fixedRate", fixedRate);
         checkFinite (whereName, "InterestRateSwap.floatSpreadBps", floatSpreadBps);
         checkNonEmpty (whereName, "InterestRateSwap.discountCurveId", discountCurveId);
         checkNonEmpty (whereName, "InterestRateSwap.projectionCurveId", projectionCurveId);
         checkNonEmpty (whereName, "InterestRateSwap.fixingIndexId", fixingIndexId);
         ignore (schedulePeriods (whereName, fixedSchedule));
         ignore (schedulePeriods (whereName, floatSchedule)))
    | Swaption {volSurfaceId, underlyingSwap, ...} =>
        (checkNonEmpty (whereName, "Swaption.volSurfaceId", volSurfaceId);
         checkPosFinite (whereName, "Swaption.underlyingSwap.notional", #notional underlyingSwap);
         checkFinite (whereName, "Swaption.underlyingSwap.strikeRate", #strikeRate underlyingSwap);
         checkNonEmpty (whereName, "Swaption.underlyingSwap.discountCurveId", #discountCurveId underlyingSwap);
         checkNonEmpty (whereName, "Swaption.underlyingSwap.projectionCurveId", #projectionCurveId underlyingSwap);
         ignore (schedulePeriods (whereName, #fixedSchedule underlyingSwap));
         ignore (schedulePeriods (whereName, #floatSchedule underlyingSwap)))
    | CapFloor {notional, strikeRate, schedule, discountCurveId, projectionCurveId, volSurfaceId, fixingIndexId, ...} =>
        (checkPosFinite (whereName, "CapFloor.notional", notional);
         checkFinite (whereName, "CapFloor.strikeRate", strikeRate);
         checkNonEmpty (whereName, "CapFloor.discountCurveId", discountCurveId);
         checkNonEmpty (whereName, "CapFloor.projectionCurveId", projectionCurveId);
         checkNonEmpty (whereName, "CapFloor.volSurfaceId", volSurfaceId);
         checkNonEmpty (whereName, "CapFloor.fixingIndexId", fixingIndexId);
         ignore (schedulePeriods (whereName, schedule)))
    | CreditDefaultSwap {referenceEntityId, notional, runningCouponBps, schedule, discountCurveId, upfrontAmount, ...} =>
        (checkNonEmpty (whereName, "CreditDefaultSwap.referenceEntityId", referenceEntityId);
         checkPosFinite (whereName, "CreditDefaultSwap.notional", notional);
         checkNonNegFinite (whereName, "CreditDefaultSwap.runningCouponBps", runningCouponBps);
         checkNonEmpty (whereName, "CreditDefaultSwap.discountCurveId", discountCurveId);
         checkFinite (whereName, "CreditDefaultSwap.upfrontAmount", upfrontAmount);
         ignore (schedulePeriods (whereName, schedule)))
    | CustomContract {contract, ...} =>
        Contract.validate contract

  (* ---- Public Metadata Queries ---- *)

  fun productClass (inst : t) : Legal.product_class =
    case inst of
      Cash _ => Legal.CashProduct
    | FxForward _ => Legal.FxProduct
    | FxSwap _ => Legal.FxProduct
    | FxOption _ => Legal.FxProduct
    | EquitySpot _ => Legal.EquityProduct
    | EquityOption _ => Legal.EquityProduct
    | EquityBasketOption _ => Legal.EquityProduct
    | Bond _ => Legal.RatesProduct
    | InterestRateSwap _ => Legal.RatesProduct
    | Swaption _ => Legal.RatesProduct
    | CapFloor _ => Legal.RatesProduct
    | CreditDefaultSwap _ => Legal.CreditProduct
    | CustomContract {productClass = pc, ...} => pc

  fun maturity (inst : t) : CivilDate.t =
    case inst of
      Cash {settlementDate, ...} => settlementDate
    | FxForward {deliveryDate, ...} => deliveryDate
    | FxSwap {nearDate, farDate, ...} => CivilDate.max (nearDate, farDate)
    | FxOption {expiryDate, deliveryDate, ...} => CivilDate.max (expiryDate, deliveryDate)
    | EquitySpot _ => CivilDate.unixEpoch
    | EquityOption {expiryDate, settlementDate, ...} => CivilDate.max (expiryDate, settlementDate)
    | EquityBasketOption {expiryDate, settlementDate, ...} => CivilDate.max (expiryDate, settlementDate)
    | Bond {maturityDate, coupon, ...} =>
        (case coupon of
           ZeroCouponBond => maturityDate
         | FixedCouponBond {schedule, ...} => CivilDate.max (maturityDate, scheduleLastDate schedule)
         | FloatingRateBond {schedule, ...} => CivilDate.max (maturityDate, scheduleLastDate schedule))
    | InterestRateSwap {fixedSchedule, floatSchedule, ...} =>
        CivilDate.max (scheduleLastDate fixedSchedule, scheduleLastDate floatSchedule)
    | Swaption {expiryDate, underlyingSwap, ...} =>
        CivilDate.max (
          expiryDate,
          CivilDate.max (
            scheduleLastDate (#fixedSchedule underlyingSwap),
            scheduleLastDate (#floatSchedule underlyingSwap)
          )
        )
    | CapFloor {schedule, ...} => scheduleLastDate schedule
    | CreditDefaultSwap {schedule, upfrontDate, ...} =>
        let
          val schedEnd = scheduleLastDate schedule
        in
          case upfrontDate of
            NONE => schedEnd
          | SOME ud => CivilDate.max (schedEnd, ud)
        end
    | CustomContract {contract, ...} =>
        (case Contract.horizon contract of
           SOME d => d
         | NONE => CivilDate.unixEpoch)

  fun currencies (m : Market.t, inst : t) : Money.currency list =
    let
      val raw : Money.currency list =
        case inst of
          Cash {currency, ...} => [currency]
        | FxForward {baseCcy, quoteCcy, settlementCcy, ...} =>
            (case settlementCcy of
               NONE => [baseCcy, quoteCcy]
             | SOME sccy => [baseCcy, quoteCcy, sccy])
        | FxSwap {baseCcy, quoteCcy, ...} => [baseCcy, quoteCcy]
        | FxOption {baseCcy, quoteCcy, ...} => [baseCcy, quoteCcy]
        | EquitySpot {ticker, ...} => [#currency (Market.equity (m, ticker))]
        | EquityOption {ticker, ...} => [#currency (Market.equity (m, ticker))]
        | EquityBasketOption {tickers, currency, ...} =>
            Vector.foldr
              (fn (tkr, acc) => #currency (Market.equity (m, tkr)) :: acc)
              [currency]
              tickers
        | Bond {currency, ...} => [currency]
        | InterestRateSwap {currency, ...} => [currency]
        | Swaption {underlyingSwap, ...} => [#currency underlyingSwap]
        | CapFloor {currency, ...} => [currency]
        | CreditDefaultSwap {currency, ...} => [currency]
        | CustomContract {reportingCcy, contract, ...} =>
            reportingCcy :: Contract.currencies contract
    in
      sortAndDedup Money.compareCurrency raw
    end

  fun currencyDiscountDepOpt (m : Market.t, ccy : Money.currency) : Money.market_id option =
    (SOME (Money.YieldCurveId (YieldCurve.id (Market.discountCurveForCurrency (m, ccy)))))
    handle Money.FinanceError _ => NONE

  fun addCcyDiscountDep (m : Market.t, ccy : Money.currency, acc : Money.market_id list) : Money.market_id list =
    case currencyDiscountDepOpt (m, ccy) of
      SOME id => id :: acc
    | NONE => acc

  fun addCcyDiscountDeps (m : Market.t, ccys : Money.currency list, acc : Money.market_id list) : Money.market_id list =
    List.foldl (fn (ccy, a) => addCcyDiscountDep (m, ccy, a)) acc ccys

  fun addFxDep (b : Money.currency, q : Money.currency, acc : Money.market_id list) : Money.market_id list =
    if b = q then acc else Money.FxSpotId (b, q) :: acc

  fun dependencies (m : Market.t, inst : t) : Money.market_id_set =
    case inst of
      Cash {currency, ...} =>
        Money.idsFromList (addCcyDiscountDep (m, currency, []))
    | FxForward {baseCcy, quoteCcy, settlementCcy, ...} =>
        let
          val d0 = addFxDep (baseCcy, quoteCcy, [])
          val (d1, ccys) =
            case settlementCcy of
              NONE => (d0, [baseCcy, quoteCcy])
            | SOME sccy =>
                if sccy <> baseCcy andalso sccy <> quoteCcy then
                  (Money.CorrelationMatrixId :: addFxDep (quoteCcy, sccy, d0),
                   [baseCcy, quoteCcy, sccy])
                else
                  (d0, [baseCcy, quoteCcy, sccy])
          val d2 = addCcyDiscountDeps (m, ccys, d1)
        in
          Money.idsFromList d2
        end
    | FxSwap {baseCcy, quoteCcy, ...} =>
        let
          val d0 = addFxDep (baseCcy, quoteCcy, [])
          val d1 = addCcyDiscountDeps (m, [baseCcy, quoteCcy], d0)
        in
          Money.idsFromList d1
        end
    | FxOption {baseCcy, quoteCcy, volSurfaceId, ...} =>
        let
          val d0 = Money.VolSurfaceId volSurfaceId :: addFxDep (baseCcy, quoteCcy, [])
          val d1 = addCcyDiscountDeps (m, [baseCcy, quoteCcy], d0)
        in
          Money.idsFromList d1
        end
    | EquitySpot {ticker, ...} =>
        let
          val eq = Market.equity (m, ticker)
          val d0 = [
            Money.EquitySpotId ticker,
            Money.DividendCurveId ticker,
            Money.YieldCurveId (#discountCurveId eq)
          ]
          val d1 = addCcyDiscountDep (m, #currency eq, d0)
        in
          Money.idsFromList d1
        end
    | EquityOption {ticker, ...} =>
        let
          val eq = Market.equity (m, ticker)
          val d0 = [
            Money.EquitySpotId ticker,
            Money.DividendCurveId ticker,
            Money.VolSurfaceId (#volSurfaceId eq),
            Money.YieldCurveId (#discountCurveId eq)
          ]
          val d1 = addCcyDiscountDep (m, #currency eq, d0)
        in
          Money.idsFromList d1
        end
    | EquityBasketOption {tickers, currency, ...} =>
        let
          val (dTickers, isQuanto) =
            Vector.foldl
              (fn (tkr, (acc, qFlag)) =>
                let
                  val eq = Market.equity (m, tkr)
                  val eqCcy = #currency eq
                  val acc1 =
                    Money.EquitySpotId tkr
                    :: Money.DividendCurveId tkr
                    :: Money.VolSurfaceId (#volSurfaceId eq)
                    :: Money.YieldCurveId (#discountCurveId eq)
                    :: addCcyDiscountDep (m, eqCcy, acc)
                in
                  if eqCcy <> currency then
                    (addFxDep (eqCcy, currency, acc1), true)
                  else
                    (acc1, qFlag)
                end)
              (addCcyDiscountDep (m, currency, []), false)
              tickers
          val distinctCount = countDistinctStrings tickers
          val dFinal =
            if distinctCount >= 2 orelse isQuanto then
              Money.CorrelationMatrixId :: dTickers
            else
              dTickers
        in
          Money.idsFromList dFinal
        end
    | Bond {currency, discountCurveId, issuerEntityId, coupon, ...} =>
        let
          val d0 = addCcyDiscountDep (m, currency, [Money.YieldCurveId discountCurveId])
          val d1 =
            case coupon of
              ZeroCouponBond => d0
            | FixedCouponBond _ => d0
            | FloatingRateBond {indexCurveId, ...} => Money.YieldCurveId indexCurveId :: d0
          val d2 =
            case issuerEntityId of
              NONE => d1
            | SOME eid => Money.CorrelationMatrixId :: Money.CreditCurveId eid :: d1
        in
          Money.idsFromList d2
        end
    | InterestRateSwap {currency, discountCurveId, projectionCurveId, ...} =>
        let
          val d0 = [Money.YieldCurveId discountCurveId, Money.YieldCurveId projectionCurveId]
          val d1 = addCcyDiscountDep (m, currency, d0)
        in
          Money.idsFromList d1
        end
    | Swaption {volSurfaceId, underlyingSwap, ...} =>
        let
          val d0 = [
            Money.VolSurfaceId volSurfaceId,
            Money.YieldCurveId (#discountCurveId underlyingSwap),
            Money.YieldCurveId (#projectionCurveId underlyingSwap)
          ]
          val d1 = addCcyDiscountDep (m, #currency underlyingSwap, d0)
        in
          Money.idsFromList d1
        end
    | CapFloor {currency, discountCurveId, projectionCurveId, volSurfaceId, ...} =>
        let
          val d0 = [
            Money.VolSurfaceId volSurfaceId,
            Money.YieldCurveId discountCurveId,
            Money.YieldCurveId projectionCurveId
          ]
          val d1 = addCcyDiscountDep (m, currency, d0)
        in
          Money.idsFromList d1
        end
    | CreditDefaultSwap {referenceEntityId, currency, discountCurveId, ...} =>
        let
          val d0 = [Money.CreditCurveId referenceEntityId, Money.YieldCurveId discountCurveId]
          val d1 = addCcyDiscountDep (m, currency, d0)
        in
          Money.idsFromList d1
        end
    | CustomContract {reportingCcy, contract, ...} =>
        let
          val cDeps = Contract.dependencies contract
          val ccyDeps = Money.idsFromList (addCcyDiscountDeps (m, reportingCcy :: Contract.currencies contract, []))
        in
          Money.unionIds (cDeps, ccyDeps)
        end

  (* ---- Lowering Helpers for toContract ---- *)

  fun uniformDateGrid (startDate : CivilDate.t, endDate : CivilDate.t, maxSteps : int) : CivilDate.t vector =
    let
      val totalDays = CivilDate.diffDays (startDate, endDate)
    in
      if totalDays <= 0 orelse maxSteps <= 1 then
        Vector.fromList [endDate]
      else
        let
          val n = Int.min (maxSteps, totalDays + 1)
          val denom = IntInf.fromInt (n - 1)
          val span = IntInf.fromInt totalDays
          fun mkDate i =
            let
              val off = IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt i, span), denom))
            in
              CivilDate.addDays (startDate, off)
            end
        in
          Vector.tabulate (n, mkDate)
        end
    end

  fun balancedCombineObs (combine : Contract.obs * Contract.obs -> Contract.obs) (xs : Contract.obs list) : Contract.obs =
    let
      fun pairUpRev ([], acc) = List.rev acc
        | pairUpRev ([x], acc) = List.rev (x :: acc)
        | pairUpRev (x :: y :: rest, acc) = pairUpRev (rest, combine (x, y) :: acc)
      fun loop [] = Contract.Const 0.0
        | loop [x] = x
        | loop ys = loop (pairUpRev (ys, []))
    in
      loop xs
    end

  fun intrinsicPayoffObs (kind : call_put, scaleAmt : real, underlying : Contract.obs, strike : real) : Contract.obs =
    let
      val diff =
        case kind of
          Call => Contract.SubObs (underlying, Contract.Const strike)
        | Put => Contract.SubObs (Contract.Const strike, underlying)
    in
      Contract.MulObs (Contract.Const scaleAmt, Contract.MaxObs (diff, Contract.Const 0.0))
    end

  fun partitionPastFuture (asOf : CivilDate.t, dates : CivilDate.t vector) : CivilDate.t list * CivilDate.t list =
    let
      val len = Vector.length dates
      fun go (i, pastRev, futRev) =
        if i >= len then (List.rev pastRev, List.rev futRev)
        else
          let
            val d = Vector.sub (dates, i)
          in
            case CivilDate.compare (d, asOf) of
              LESS => go (i + 1, d :: pastRev, futRev)
            | _ => go (i + 1, pastRev, d :: futRev)
          end
    in
      go (0, [], [])
    end

  fun checkHistoricalBarrierHit (
      fixings : Market.fixings,
      fixingIdx : string,
      kind : barrier_kind,
      level : real,
      pastDates : CivilDate.t list
    ) : bool =
    let
      fun breached v =
        case kind of
          UpAndOut => v >= level
        | UpAndIn => v >= level
        | DownAndOut => v <= level
        | DownAndIn => v <= level
        | DoubleKnockOut upper => v <= level orelse v >= upper
      fun loop [] = false
        | loop (d :: rest) =
            let
              val v = Market.requireFixing (fixings, fixingIdx, d)
            in
              if breached v then true else loop rest
            end
    in
      loop pastDates
    end

  fun isKnockOut (kind : barrier_kind) : bool =
    case kind of
      UpAndOut => true
    | DownAndOut => true
    | DoubleKnockOut _ => true
    | UpAndIn => false
    | DownAndIn => false

  fun buildBarrierCond (
      kind : barrier_kind,
      level : real,
      spotObs : Contract.obs,
      futureVec : CivilDate.t vector
    ) : Contract.cond =
    case kind of
      UpAndOut =>
        Contract.GeObs (Contract.RunningMaxObs {underlying = spotObs, dates = futureVec}, Contract.Const level)
    | UpAndIn =>
        Contract.GeObs (Contract.RunningMaxObs {underlying = spotObs, dates = futureVec}, Contract.Const level)
    | DownAndOut =>
        Contract.LeObs (Contract.RunningMinObs {underlying = spotObs, dates = futureVec}, Contract.Const level)
    | DownAndIn =>
        Contract.LeObs (Contract.RunningMinObs {underlying = spotObs, dates = futureVec}, Contract.Const level)
    | DoubleKnockOut upper =>
        Contract.OrCond (
          Contract.LeObs (Contract.RunningMinObs {underlying = spotObs, dates = futureVec}, Contract.Const level),
          Contract.GeObs (Contract.RunningMaxObs {underlying = spotObs, dates = futureVec}, Contract.Const upper)
        )

  datatype barrier_outcome =
      NoBarrier
    | AlwaysVanilla
    | AlwaysRebate of real
    | PathBarrier of {isOut : bool, cond : Contract.cond, rebate : real}

  fun resolveBarrier {
      asOf : CivilDate.t,
      fixings : Market.fixings,
      fixingIdx : string,
      spotObs : Contract.obs,
      expiryDate : CivilDate.t,
      barrier : barrier_spec option
    } : barrier_outcome =
    case barrier of
      NONE => NoBarrier
    | SOME {kind, level, rebate, observationDates} =>
        let
          val knockOut = isKnockOut kind
        in
          case observationDates of
            NONE =>
              let
                val monVec = uniformDateGrid (asOf, expiryDate, maxContinuousBarrierDates)
                val cond = buildBarrierCond (kind, level, spotObs, monVec)
              in
                PathBarrier {isOut = knockOut, cond = cond, rebate = rebate}
              end
          | SOME obsVec =>
              let
                val (pastDates, futureDates) = partitionPastFuture (asOf, obsVec)
                val histHit = checkHistoricalBarrierHit (fixings, fixingIdx, kind, level, pastDates)
              in
                if histHit then
                  if knockOut then AlwaysRebate rebate else AlwaysVanilla
                else
                  case futureDates of
                    [] =>
                      if knockOut then AlwaysVanilla else AlwaysRebate rebate
                  | _ =>
                      let
                        val futVec = Vector.fromList futureDates
                        val cond = buildBarrierCond (kind, level, spotObs, futVec)
                      in
                        PathBarrier {isOut = knockOut, cond = cond, rebate = rebate}
                      end
              end
        end

  fun lowerOption {
      asOf : CivilDate.t,
      fixings : Market.fixings,
      fixingIdx : string,
      spotObs : Contract.obs,
      payoffObs : Contract.obs,
      currency : Money.currency,
      scaleAmt : real,
      exercise : exercise_style,
      barrier : barrier_spec option,
      expiryDate : CivilDate.t,
      settlementDate : CivilDate.t
    } : Contract.t =
    if CivilDate.compare (expiryDate, asOf) = LESS then
      Contract.Zero
    else
      let
        val settleLeg =
          if CivilDate.compare (expiryDate, settlementDate) = EQUAL then
            Contract.One currency
          else
            Contract.When (Contract.AtDate settlementDate, Contract.One currency)

        fun rebateContract (r : real, leg : Contract.t) : Contract.t =
          if Real.== (r, 0.0) then Contract.Zero
          else Contract.Scale (Contract.Const (scaleAmt * r), leg)

        val bOutcome = resolveBarrier {
          asOf = asOf,
          fixings = fixings,
          fixingIdx = fixingIdx,
          spotObs = spotObs,
          expiryDate = expiryDate,
          barrier = barrier
        }

        fun wrapWithExercise (innerAtExpiry : Contract.t, innerAtAnytime : Contract.t) : Contract.t =
          case exercise of
            EuropeanExercise =>
              Contract.When (Contract.AtDate expiryDate, innerAtExpiry)
          | BermudanExercise dates =>
              let
                val (_, futDates) = partitionPastFuture (asOf, dates)
              in
                case futDates of
                  [] => Contract.Zero
                | firstD :: _ =>
                    let
                      val lastD =
                        case listLastOpt futDates of
                          SOME d => d
                        | NONE => firstD
                    in
                      Contract.Anytime {
                        window = DateRange.closed (firstD, lastD),
                        exerciseDates = Vector.fromList futDates,
                        inner = innerAtAnytime
                      }
                    end
              end
          | AmericanExercise {gridSteps} =>
              let
                val capped = Int.min (gridSteps, Contract.maxExerciseDates)
                val exVec = uniformDateGrid (asOf, expiryDate, capped)
                val len = Vector.length exVec
                val firstD = Vector.sub (exVec, 0)
                val lastD = Vector.sub (exVec, len - 1)
              in
                Contract.Anytime {
                  window = DateRange.closed (firstD, lastD),
                  exerciseDates = exVec,
                  inner = innerAtAnytime
                }
              end
      in
        case bOutcome of
          NoBarrier =>
            wrapWithExercise (
              Contract.Scale (payoffObs, settleLeg),
              Contract.Scale (payoffObs, Contract.One currency)
            )
        | AlwaysVanilla =>
            wrapWithExercise (
              Contract.Scale (payoffObs, settleLeg),
              Contract.Scale (payoffObs, Contract.One currency)
            )
        | AlwaysRebate r =>
            if Real.== (r, 0.0) then Contract.Zero
            else Contract.When (Contract.AtDate expiryDate, rebateContract (r, settleLeg))
        | PathBarrier {isOut, cond, rebate} =>
            let
              val vanExp = Contract.Scale (payoffObs, settleLeg)
              val rebExp = rebateContract (rebate, settleLeg)
              val vanAny = Contract.Scale (payoffObs, Contract.One currency)
              val rebAny = rebateContract (rebate, Contract.One currency)
              val expInner =
                if isOut then Contract.Cond (cond, rebExp, vanExp)
                else Contract.Cond (cond, vanExp, rebExp)
              val anyInner =
                if isOut then Contract.Cond (cond, rebAny, vanAny)
                else Contract.Cond (cond, vanAny, rebAny)
            in
              wrapWithExercise (expInner, anyInner)
            end
      end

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

  fun defaultIntervalCond (entityId : string, asOf : CivilDate.t, prevDate : CivilDate.t, payDate : CivilDate.t) : Contract.cond =
    let
      val effPrev = CivilDate.max (prevDate, asOf)
    in
      if CivilDate.compare (effPrev, asOf) = EQUAL then
        Contract.DefaultedBy {entityId = entityId, byDate = payDate}
      else
        Contract.AndCond (
          Contract.NotCond (Contract.DefaultedBy {entityId = entityId, byDate = effPrev}),
          Contract.DefaultedBy {entityId = entityId, byDate = payDate}
        )
    end

  fun quarterlyRecoveryDates (asOf : CivilDate.t, matDate : CivilDate.t) : CivilDate.t list =
    let
      val spanDays = CivilDate.diffDays (asOf, matDate)
    in
      if spanDays <= 95 then
        [matDate]
      else
        let
          val nSteps = Int.min (240, Int.max (1, (spanDays + 89) div 90))
          val grid = uniformDateGrid (asOf, matDate, nSteps + 1)
          val len = Vector.length grid
          fun collect (i, acc) =
            if i >= len then List.rev acc
            else collect (i + 1, Vector.sub (grid, i) :: acc)
        in
          collect (1, [])
        end
    end

  fun buildRecoveryLegs (
      entityId : string,
      asOf : CivilDate.t,
      recovAmt : real,
      currency : Money.currency,
      dates : CivilDate.t list
    ) : Contract.t list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (payD :: rest, prevD, acc) =
            if CivilDate.compare (payD, asOf) <> GREATER then
              go (rest, prevD, acc)
            else
              let
                val cond = defaultIntervalCond (entityId, asOf, prevD, payD)
                val leg =
                  Contract.When (
                    Contract.AtDate payD,
                    Contract.Cond (cond, Contract.Scale (Contract.Const recovAmt, Contract.One currency), Contract.Zero)
                  )
              in
                go (rest, payD, leg :: acc)
              end
    in
      if Real.== (recovAmt, 0.0) then []
      else go (dates, asOf, [])
    end

  (* ---- Canonical Lossless Lowering to Contract.t ---- *)

  fun toContract {
    asOf : CivilDate.t,
    market : Market.t,
    fixings : Market.fixings
  } (inst : t) : Contract.t =
    case inst of
      CustomContract {contract, ...} =>
        (Contract.validate contract; contract)
    | _ =>
        let
          val () = validateInstrument ("toContract", inst)

          val rawContract : Contract.t =
            case inst of
              Cash {currency, amount, settlementDate} =>
                if CivilDate.compare (settlementDate, asOf) = LESS then
                  Contract.Zero
                else
                  Contract.cashflow (settlementDate, currency, amount)

            | FxForward {baseCcy, quoteCcy, notionalBase, strike, deliveryDate, settlementCcy} =>
                if CivilDate.compare (deliveryDate, asOf) = LESS then
                  Contract.Zero
                else
                  (case settlementCcy of
                     NONE =>
                       Contract.And (
                         Contract.cashflow (deliveryDate, baseCcy, notionalBase),
                         Contract.Give (Contract.cashflow (deliveryDate, quoteCcy, notionalBase * strike))
                       )
                   | SOME sccy =>
                       if sccy = quoteCcy then
                         Contract.When (
                           Contract.AtDate deliveryDate,
                           Contract.Scale (
                             Contract.MulObs (
                               Contract.Const notionalBase,
                               Contract.SubObs (Contract.FxRateObs (baseCcy, quoteCcy), Contract.Const strike)
                             ),
                             Contract.One quoteCcy
                           )
                         )
                       else if sccy = baseCcy then
                         Contract.When (
                           Contract.AtDate deliveryDate,
                           Contract.Scale (
                             Contract.MulObs (
                               Contract.Const notionalBase,
                               Contract.SubObs (
                                 Contract.Const 1.0,
                                 Contract.DivObs (Contract.Const strike, Contract.FxRateObs (baseCcy, quoteCcy))
                               )
                             ),
                             Contract.One baseCcy
                           )
                         )
                       else
                         Contract.When (
                           Contract.AtDate deliveryDate,
                           Contract.Scale (
                             Contract.MulObs (
                               Contract.MulObs (
                                 Contract.Const notionalBase,
                                 Contract.SubObs (Contract.FxRateObs (baseCcy, quoteCcy), Contract.Const strike)
                               ),
                               Contract.FxRateObs (quoteCcy, sccy)
                             ),
                             Contract.One sccy
                           )
                         ))

            | FxSwap {baseCcy, quoteCcy, notionalBase, nearDate, nearRate, farDate, farRate} =>
                let
                  val nearLeg =
                    if CivilDate.compare (nearDate, asOf) = LESS then
                      Contract.Zero
                    else
                      Contract.And (
                        Contract.cashflow (nearDate, baseCcy, notionalBase),
                        Contract.Give (Contract.cashflow (nearDate, quoteCcy, notionalBase * nearRate))
                      )
                  val farLeg =
                    if CivilDate.compare (farDate, asOf) = LESS then
                      Contract.Zero
                    else
                      Contract.And (
                        Contract.Give (Contract.cashflow (farDate, baseCcy, notionalBase)),
                        Contract.cashflow (farDate, quoteCcy, notionalBase * farRate)
                      )
                in
                  Contract.And (nearLeg, farLeg)
                end

            | FxOption {
                baseCcy, quoteCcy, optionKind, exercise, barrier,
                notionalBase, strike, expiryDate, deliveryDate, ...
              } =>
                let
                  val spotObs = Contract.FxRateObs (baseCcy, quoteCcy)
                  val payoffObs = intrinsicPayoffObs (optionKind, notionalBase, spotObs, strike)
                  val fixingIdx = Money.currencyCode baseCcy ^ "/" ^ Money.currencyCode quoteCcy
                in
                  lowerOption {
                    asOf = asOf,
                    fixings = fixings,
                    fixingIdx = fixingIdx,
                    spotObs = spotObs,
                    payoffObs = payoffObs,
                    currency = quoteCcy,
                    scaleAmt = notionalBase,
                    exercise = exercise,
                    barrier = barrier,
                    expiryDate = expiryDate,
                    settlementDate = deliveryDate
                  }
                end

            | EquitySpot {ticker, shares} =>
                let
                  val eq = Market.equity (market, ticker)
                in
                  Contract.When (
                    Contract.AtDate asOf,
                    Contract.Scale (
                      Contract.MulObs (Contract.Const shares, Contract.EquitySpotObs ticker),
                      Contract.One (#currency eq)
                    )
                  )
                end

            | EquityOption {
                ticker, optionKind, exercise, barrier, asian,
                contracts, strike, expiryDate, settlementDate
              } =>
                let
                  val eq = Market.equity (market, ticker)
                  val ccy = #currency eq
                  val spotObs = Contract.EquitySpotObs ticker
                  val payoffUnderlying =
                    case asian of
                      NONE => spotObs
                    | SOME (asianKind, obsDates) =>
                        let
                          val nTotal = Vector.length obsDates
                          val nTotalReal = Real.fromInt nTotal
                          val (pastDates, futureDates) = partitionPastFuture (asOf, obsDates)
                          val nFuture = List.length futureDates
                          val nFutureReal = Real.fromInt nFuture
                        in
                          case asianKind of
                            ArithmeticAverage =>
                              let
                                val pastSum =
                                  List.foldl
                                    (fn (d, acc) =>
                                      let val v = Market.requireFixing (fixings, ticker, d)
                                      in acc + v end)
                                    0.0
                                    pastDates
                              in
                                if nFuture = 0 then
                                  Contract.Const (pastSum / nTotalReal)
                                else if List.null pastDates then
                                  Contract.RunningAvgObs {
                                    underlying = spotObs,
                                    dates = Vector.fromList futureDates
                                  }
                                else
                                  Contract.AddObs (
                                    Contract.Const (pastSum / nTotalReal),
                                    Contract.MulObs (
                                      Contract.Const (nFutureReal / nTotalReal),
                                      Contract.RunningAvgObs {
                                        underlying = spotObs,
                                        dates = Vector.fromList futureDates
                                      }
                                    )
                                  )
                              end
                          | GeometricAverage =>
                              let
                                val pastLogSum =
                                  List.foldl
                                    (fn (d, acc) =>
                                      let
                                        val v = Market.requireFixing (fixings, ticker, d)
                                        val () =
                                          if v <= 0.0 then
                                            fail ("toContract", "non-positive historical fixing for geometric Asian option")
                                          else ()
                                      in
                                        acc + Math.ln v
                                      end)
                                    0.0
                                    pastDates
                              in
                                if nFuture = 0 then
                                  Contract.Const (Math.exp (pastLogSum / nTotalReal))
                                else if List.null pastDates then
                                  Contract.ExpObs (
                                    Contract.RunningAvgObs {
                                      underlying = Contract.LogObs spotObs,
                                      dates = Vector.fromList futureDates
                                    }
                                  )
                                else
                                  Contract.ExpObs (
                                    Contract.AddObs (
                                      Contract.Const (pastLogSum / nTotalReal),
                                      Contract.MulObs (
                                        Contract.Const (nFutureReal / nTotalReal),
                                        Contract.RunningAvgObs {
                                          underlying = Contract.LogObs spotObs,
                                          dates = Vector.fromList futureDates
                                        }
                                      )
                                    )
                                  )
                              end
                        end
                  val payoffObs = intrinsicPayoffObs (optionKind, contracts, payoffUnderlying, strike)
                in
                  lowerOption {
                    asOf = asOf,
                    fixings = fixings,
                    fixingIdx = ticker,
                    spotObs = spotObs,
                    payoffObs = payoffObs,
                    currency = ccy,
                    scaleAmt = contracts,
                    exercise = exercise,
                    barrier = barrier,
                    expiryDate = expiryDate,
                    settlementDate = settlementDate
                  }
                end

            | EquityBasketOption {
                tickers, payoff, optionKind, exercise, currency,
                notional, strike, expiryDate, settlementDate
              } =>
                let
                  val n = Vector.length tickers
                  val () = Vector.app (fn tkr => ignore (Market.equity (market, tkr))) tickers
                  val basketObs =
                    case payoff of
                      WeightedSumBasket weights =>
                        let
                          val terms =
                            List.tabulate (n, fn i =>
                              Contract.MulObs (
                                Contract.Const (Vector.sub (weights, i)),
                                Contract.EquitySpotObs (Vector.sub (tickers, i))
                              ))
                        in
                          balancedCombineObs Contract.AddObs terms
                        end
                    | BestOfBasket refs =>
                        let
                          val terms =
                            List.tabulate (n, fn i =>
                              Contract.DivObs (
                                Contract.EquitySpotObs (Vector.sub (tickers, i)),
                                Contract.Const (Vector.sub (refs, i))
                              ))
                        in
                          balancedCombineObs Contract.MaxObs terms
                        end
                    | WorstOfBasket refs =>
                        let
                          val terms =
                            List.tabulate (n, fn i =>
                              Contract.DivObs (
                                Contract.EquitySpotObs (Vector.sub (tickers, i)),
                                Contract.Const (Vector.sub (refs, i))
                              ))
                        in
                          balancedCombineObs Contract.MinObs terms
                        end
                    | OutperformanceBasket (w1, w2) =>
                        Contract.SubObs (
                          Contract.MulObs (Contract.Const w1, Contract.EquitySpotObs (Vector.sub (tickers, 0))),
                          Contract.MulObs (Contract.Const w2, Contract.EquitySpotObs (Vector.sub (tickers, 1)))
                        )
                  val payoffObs = intrinsicPayoffObs (optionKind, notional, basketObs, strike)
                in
                  lowerOption {
                    asOf = asOf,
                    fixings = fixings,
                    fixingIdx = "",
                    spotObs = basketObs,
                    payoffObs = payoffObs,
                    currency = currency,
                    scaleAmt = notional,
                    exercise = exercise,
                    barrier = NONE,
                    expiryDate = expiryDate,
                    settlementDate = settlementDate
                  }
                end

            | Bond {currency, notional, maturityDate, issuerEntityId, coupon, ...} =>
                let
                  val histDefaultOpt =
                    case issuerEntityId of
                      NONE => NONE
                    | SOME eid =>
                        (case Market.lookupDefault (fixings, eid) of
                           SOME (info as {defaultDate, ...}) =>
                             if CivilDate.compare (defaultDate, asOf) = GREATER then NONE
                             else SOME info
                         | NONE => NONE)
                in
                  case histDefaultOpt of
                    SOME {defaultDate, realizedRecovery} =>
                      (case CivilDate.compare (defaultDate, asOf) of
                         LESS => Contract.Zero
                       | _ => Contract.cashflow (asOf, currency, realizedRecovery * notional))
                  | NONE =>
                      let
                        fun survivalWrap (payDate : CivilDate.t, inner : Contract.t) : Contract.t =
                          case issuerEntityId of
                            NONE => inner
                          | SOME eid =>
                              Contract.Cond (
                                Contract.DefaultedBy {entityId = eid, byDate = payDate},
                                Contract.Zero,
                                inner
                              )

                        fun fixedCf (payDate : CivilDate.t, amt : real) : Contract.t =
                          Contract.When (
                            Contract.AtDate payDate,
                            survivalWrap (payDate, Contract.Scale (Contract.Const amt, Contract.One currency))
                          )

                        val (cfContracts, recovDates) =
                          case coupon of
                            ZeroCouponBond =>
                              if CivilDate.compare (maturityDate, asOf) = LESS then
                                ([], [])
                              else
                                ([fixedCf (maturityDate, notional)],
                                 quarterlyRecoveryDates (asOf, maturityDate))
                          | FixedCouponBond {couponRate, schedule, dayCount} =>
                              let
                                val periods = schedulePeriods ("toContract", schedule)
                                val redempDate =
                                  case listLastOpt periods of
                                    SOME (_, endD) => endD
                                  | NONE => maturityDate
                                val (cRev, dRev) =
                                  List.foldl
                                    (fn ((startD, endD), (cs, ds)) =>
                                      if CivilDate.compare (endD, asOf) = LESS then (cs, ds)
                                      else
                                        let
                                          val alpha = safeYearFrac ("toContract", dayCount, startD, endD)
                                          val cpn = fixedCf (endD, notional * couponRate * alpha)
                                        in
                                          (cpn :: cs, endD :: ds)
                                        end)
                                    ([], [])
                                    periods
                                val withPrincipal =
                                  if CivilDate.compare (redempDate, asOf) = LESS then
                                    List.rev cRev
                                  else
                                    List.rev (fixedCf (redempDate, notional) :: cRev)
                              in
                                (withPrincipal, List.rev dRev)
                              end
                          | FloatingRateBond {indexCurveId, indexName, spreadBps, schedule, dayCount} =>
                              let
                                val periods = schedulePeriods ("toContract", schedule)
                                val spread = spreadBps * 1.0e~4
                                val redempDate =
                                  case listLastOpt periods of
                                    SOME (_, endD) => endD
                                  | NONE => maturityDate
                                val (cRev, dRev) =
                                  List.foldl
                                    (fn ((startD, endD), (cs, ds)) =>
                                      if CivilDate.compare (endD, asOf) = LESS then (cs, ds)
                                      else
                                        let
                                          val alpha = safeYearFrac ("toContract", dayCount, startD, endD)
                                          val cpn =
                                            if CivilDate.compare (startD, asOf) = LESS then
                                              let
                                                val rFix = Market.requireFixing (fixings, indexName, startD)
                                              in
                                                fixedCf (endD, notional * (rFix + spread) * alpha)
                                              end
                                            else
                                              let
                                                val fwd = Contract.ForwardRateObs {
                                                  curveId = indexCurveId,
                                                  dayCount = dayCount,
                                                  startDate = startD,
                                                  endDate = endD
                                                }
                                                val rateObs =
                                                  if Real.== (spread, 0.0) then fwd
                                                  else Contract.AddObs (fwd, Contract.Const spread)
                                                val payLeg =
                                                  Contract.When (
                                                    Contract.AtDate endD,
                                                    survivalWrap (endD, Contract.One currency)
                                                  )
                                              in
                                                Contract.When (
                                                  Contract.AtDate startD,
                                                  Contract.Scale (
                                                    Contract.MulObs (Contract.Const (notional * alpha), rateObs),
                                                    payLeg
                                                  )
                                                )
                                              end
                                        in
                                          (cpn :: cs, endD :: ds)
                                        end)
                                    ([], [])
                                    periods
                                val withPrincipal =
                                  if CivilDate.compare (redempDate, asOf) = LESS then
                                    List.rev cRev
                                  else
                                    List.rev (fixedCf (redempDate, notional) :: cRev)
                              in
                                (withPrincipal, List.rev dRev)
                              end

                        val recovContracts =
                          case issuerEntityId of
                            NONE => []
                          | SOME eid =>
                              let
                                val cc = Market.creditCurve (market, eid)
                                val recovAmt = CreditCurve.recoveryRate cc * notional
                              in
                                buildRecoveryLegs (eid, asOf, recovAmt, currency, recovDates)
                              end
                      in
                        Contract.allOf (cfContracts @ recovContracts)
                      end
                end

            | InterestRateSwap {
                currency, side, notional, notionalSchedule, fixedRate,
                fixedSchedule, fixedDayCount, floatSchedule, floatDayCount,
                projectionCurveId, fixingIndexId, floatSpreadBps, ...
              } =>
                let
                  val fixedPeriods = schedulePeriods ("toContract", fixedSchedule)
                  val floatPeriods = schedulePeriods ("toContract", floatSchedule)
                  val spread = floatSpreadBps * 1.0e~4

                  val fixedCfs =
                    List.foldr
                      (fn ((startD, endD), acc) =>
                        if CivilDate.compare (endD, asOf) = LESS then acc
                        else
                          let
                            val alpha = safeYearFrac ("toContract", fixedDayCount, startD, endD)
                            val n = lookupNotional (notional, notionalSchedule, startD)
                          in
                            Contract.cashflow (endD, currency, n * fixedRate * alpha) :: acc
                          end)
                      []
                      fixedPeriods

                  val floatCfs =
                    List.foldr
                      (fn ((startD, endD), acc) =>
                        if CivilDate.compare (endD, asOf) = LESS then acc
                        else
                          let
                            val alpha = safeYearFrac ("toContract", floatDayCount, startD, endD)
                            val n = lookupNotional (notional, notionalSchedule, startD)
                            val cf =
                              if CivilDate.compare (startD, asOf) = LESS then
                                let
                                  val rFix = Market.requireFixing (fixings, fixingIndexId, startD)
                                in
                                  Contract.cashflow (endD, currency, n * (rFix + spread) * alpha)
                                end
                              else
                                let
                                  val fwd = Contract.ForwardRateObs {
                                    curveId = projectionCurveId,
                                    dayCount = floatDayCount,
                                    startDate = startD,
                                    endDate = endD
                                  }
                                  val rateObs =
                                    if Real.== (spread, 0.0) then fwd
                                    else Contract.AddObs (fwd, Contract.Const spread)
                                in
                                  Contract.When (
                                    Contract.AtDate startD,
                                    Contract.Scale (
                                      Contract.MulObs (Contract.Const (n * alpha), rateObs),
                                      Contract.When (Contract.AtDate endD, Contract.One currency)
                                    )
                                  )
                                end
                          in
                            cf :: acc
                          end)
                      []
                      floatPeriods

                  val fixedLeg = Contract.allOf fixedCfs
                  val floatLeg = Contract.allOf floatCfs
                in
                  case side of
                    PayFixed => Contract.And (floatLeg, Contract.Give fixedLeg)
                  | ReceiveFixed => Contract.And (fixedLeg, Contract.Give floatLeg)
                end

            | Swaption {optionSide, expiryDate, underlyingSwap, ...} =>
                if CivilDate.compare (expiryDate, asOf) = LESS then
                  Contract.Zero
                else
                  let
                    val ccy = #currency underlyingSwap
                    val notional = #notional underlyingSwap
                    val strikeRate = #strikeRate underlyingSwap
                    val fixedDc = #fixedDayCount underlyingSwap
                    val floatDc = #floatDayCount underlyingSwap
                    val projCurveId = #projectionCurveId underlyingSwap
                    val fixedPeriods = schedulePeriods ("toContract", #fixedSchedule underlyingSwap)
                    val floatPeriods = schedulePeriods ("toContract", #floatSchedule underlyingSwap)

                    val fixedCfs =
                      List.foldr
                        (fn ((startD, endD), acc) =>
                          if CivilDate.compare (endD, expiryDate) <> GREATER then acc
                          else
                            let
                              val alpha = safeYearFrac ("toContract", fixedDc, startD, endD)
                            in
                              Contract.cashflow (endD, ccy, notional * strikeRate * alpha) :: acc
                            end)
                        []
                        fixedPeriods

                    val floatCfs =
                      List.foldr
                        (fn ((startD, endD), acc) =>
                          if CivilDate.compare (endD, expiryDate) <> GREATER then acc
                          else
                            let
                              val () =
                                if CivilDate.compare (startD, asOf) = LESS then
                                  fail ("toContract", "Swaption underlying float period starts before asOf")
                                else ()
                              val obsD = CivilDate.max (startD, expiryDate)
                              val alpha = safeYearFrac ("toContract", floatDc, startD, endD)
                              val fwd = Contract.ForwardRateObs {
                                curveId = projCurveId,
                                dayCount = floatDc,
                                startDate = obsD,
                                endDate = endD
                              }
                            in
                              Contract.When (
                                Contract.AtDate obsD,
                                Contract.Scale (
                                  Contract.MulObs (Contract.Const (notional * alpha), fwd),
                                  Contract.When (Contract.AtDate endD, Contract.One ccy)
                                )
                              ) :: acc
                            end)
                        []
                        floatPeriods

                    val fixedLeg = Contract.allOf fixedCfs
                    val floatLeg = Contract.allOf floatCfs
                    val swapAtExpiry =
                      case optionSide of
                        PayFixed => Contract.And (floatLeg, Contract.Give fixedLeg)
                      | ReceiveFixed => Contract.And (fixedLeg, Contract.Give floatLeg)
                  in
                    Contract.When (Contract.AtDate expiryDate, Contract.Or (Contract.Zero, swapAtExpiry))
                  end

            | CapFloor {
                currency, kind, notional, strikeRate, schedule, dayCount,
                projectionCurveId, fixingIndexId, ...
              } =>
                let
                  val periods = schedulePeriods ("toContract", schedule)
                  val caplets =
                    List.foldr
                      (fn ((startD, endD), acc) =>
                        if CivilDate.compare (endD, asOf) = LESS then acc
                        else
                          let
                            val alpha = safeYearFrac ("toContract", dayCount, startD, endD)
                            val cf =
                              if CivilDate.compare (startD, asOf) = LESS then
                                let
                                  val rFix = Market.requireFixing (fixings, fixingIndexId, startD)
                                  val pay =
                                    case kind of
                                      Cap => Real.max (rFix - strikeRate, 0.0)
                                    | Floor => Real.max (strikeRate - rFix, 0.0)
                                in
                                  if Real.== (pay, 0.0) then Contract.Zero
                                  else Contract.cashflow (endD, currency, notional * alpha * pay)
                                end
                              else
                                let
                                  val fwd = Contract.ForwardRateObs {
                                    curveId = projectionCurveId,
                                    dayCount = dayCount,
                                    startDate = startD,
                                    endDate = endD
                                  }
                                  val payObs =
                                    case kind of
                                      Cap => Contract.MaxObs (Contract.SubObs (fwd, Contract.Const strikeRate), Contract.Const 0.0)
                                    | Floor => Contract.MaxObs (Contract.SubObs (Contract.Const strikeRate, fwd), Contract.Const 0.0)
                                in
                                  Contract.When (
                                    Contract.AtDate startD,
                                    Contract.Scale (
                                      Contract.MulObs (Contract.Const (notional * alpha), payObs),
                                      Contract.When (Contract.AtDate endD, Contract.One currency)
                                    )
                                  )
                                end
                          in
                            cf :: acc
                          end)
                      []
                      periods
                in
                  Contract.allOf caplets
                end

            | CreditDefaultSwap {
                referenceEntityId, currency, side, notional, runningCouponBps,
                schedule, dayCount, upfrontAmount, upfrontDate, accruedOnDefault, ...
              } =>
                let
                  val periods = schedulePeriods ("toContract", schedule)
                  val histDefOpt =
                    case Market.lookupDefault (fixings, referenceEntityId) of
                      SOME (info as {defaultDate, ...}) =>
                        if CivilDate.compare (defaultDate, asOf) = GREATER then NONE
                        else SOME info
                    | NONE => NONE
                  val buyerContract =
                    case histDefOpt of
                      SOME {defaultDate, realizedRecovery} =>
                        (case CivilDate.compare (defaultDate, asOf) of
                           LESS => Contract.Zero
                         | _ =>
                             Contract.cashflow (asOf, currency, (1.0 - realizedRecovery) * notional))
                    | NONE =>
                        let
                          val cc = Market.creditCurve (market, referenceEntityId)
                          val lgdAmt = (1.0 - CreditCurve.recoveryRate cc) * notional
                          val runningRate = runningCouponBps * 1.0e~4

                          val (protRev, premRev) =
                            List.foldl
                              (fn ((startD, endD), (prAcc, pmAcc)) =>
                                if CivilDate.compare (endD, asOf) = LESS then
                                  (prAcc, pmAcc)
                                else
                                  let
                                    val alpha = safeYearFrac ("toContract", dayCount, startD, endD)
                                    val premAmt = notional * runningRate * alpha
                                    val defInPeriod = defaultIntervalCond (referenceEntityId, asOf, startD, endD)
                                    val survivedCond =
                                      Contract.NotCond (Contract.DefaultedBy {entityId = referenceEntityId, byDate = endD})
                                    val premCf =
                                      if Real.== (premAmt, 0.0) then Contract.Zero
                                      else
                                        Contract.When (
                                          Contract.AtDate endD,
                                          Contract.Cond (
                                            survivedCond,
                                            Contract.Scale (Contract.Const premAmt, Contract.One currency),
                                            Contract.Zero
                                          )
                                        )
                                    val accrCf =
                                      if accruedOnDefault andalso not (Real.== (premAmt, 0.0)) then
                                        Contract.When (
                                          Contract.AtDate endD,
                                          Contract.Cond (
                                            defInPeriod,
                                            Contract.Scale (Contract.Const (0.5 * premAmt), Contract.One currency),
                                            Contract.Zero
                                          )
                                        )
                                      else Contract.Zero
                                    val protCf =
                                      if Real.== (lgdAmt, 0.0) then Contract.Zero
                                      else
                                        Contract.When (
                                          Contract.AtDate endD,
                                          Contract.Cond (
                                            defInPeriod,
                                            Contract.Scale (Contract.Const lgdAmt, Contract.One currency),
                                            Contract.Zero
                                          )
                                        )
                                  in
                                    (protCf :: prAcc, accrCf :: premCf :: pmAcc)
                                  end)
                              ([], [])
                              periods

                          val upfrontLeg =
                            if Real.== (upfrontAmount, 0.0) then Contract.Zero
                            else
                              let
                                val uDate =
                                  case upfrontDate of
                                    SOME d => d
                                  | NONE => asOf
                              in
                                if CivilDate.compare (uDate, asOf) = LESS then Contract.Zero
                                else Contract.cashflow (uDate, currency, upfrontAmount)
                              end

                          val protLeg = Contract.allOf (List.rev protRev)
                          val premLeg = Contract.allOf (List.rev premRev)
                        in
                          Contract.allOf [protLeg, Contract.Give premLeg, Contract.Give upfrontLeg]
                        end
                in
                  case side of
                    ProtectionBuyer => buyerContract
                  | ProtectionSeller => Contract.Give buyerContract
                end

            | CustomContract {contract, ...} => contract

          val simplified = Contract.simplify rawContract
          val () = Contract.validate simplified
        in
          simplified
        end

  (* ---- Portfolio Validation & Legal Routing ---- *)

  fun validatePortfolio (pf : portfolio) : unit =
    let
      val () = checkNonEmpty ("validatePortfolio", "id", #id pf)
      val () = checkNonEmpty ("validatePortfolio", "ourParty", #ourParty pf)
      val n = Vector.length (#trades pf)
      val () =
        if n > maxPortfolioTrades then
          fail ("validatePortfolio", "trade count (" ^ Int.toString n
                                     ^ ") exceeds maxPortfolioTrades ("
                                     ^ Int.toString maxPortfolioTrades ^ ")")
        else ()
      val pfOur = #ourParty pf
      fun go (i, seen) =
        if i >= n then ()
        else
          let
            val tr = Vector.sub (#trades pf, i)
            val tid = #id tr
            val () = checkNonEmpty ("validatePortfolio", "trade.id", tid)
            val () =
              if ssetMember (seen, tid) then
                fail ("validatePortfolio", "duplicate trade id: " ^ tid)
              else ()
            val () = checkNonEmpty ("validatePortfolio", "trade.ourParty", #ourParty tr)
            val () = checkNonEmpty ("validatePortfolio", "trade.counterparty", #counterparty tr)
            val () =
              if #ourParty tr <> pfOur then
                fail ("validatePortfolio", "trade " ^ tid ^ " ourParty (" ^ #ourParty tr
                                           ^ ") does not match portfolio ourParty (" ^ pfOur ^ ")")
              else ()
            val () =
              if #ourParty tr = #counterparty tr then
                fail ("validatePortfolio", "trade " ^ tid ^ " counterparty equals ourParty (" ^ pfOur ^ ")")
              else ()
            val () =
              case #masterAgreementId tr of
                NONE => ()
              | SOME mid => checkNonEmpty ("validatePortfolio", "trade.masterAgreementId", mid)
            val () =
              case #csaId tr of
                NONE => ()
              | SOME cid => checkNonEmpty ("validatePortfolio", "trade.csaId", cid)
            val () = validateInstrument ("validatePortfolio (" ^ tid ^ ")", #instrument tr)
          in
            go (i + 1, ssetInsert (seen, tid))
          end
    in
      go (0, SEmpty)
    end

  fun toLegalRefs (pf : portfolio) : Legal.trade_ref list =
    Vector.foldr
      (fn (tr : trade, acc : Legal.trade_ref list) =>
        {
          tradeId = #id tr,
          ourParty = #ourParty tr,
          counterparty = #counterparty tr,
          productClass = productClass (#instrument tr),
          masterAgreementId = #masterAgreementId tr,
          csaId = #csaId tr
        } :: acc)
      []
      (#trades pf)
end
