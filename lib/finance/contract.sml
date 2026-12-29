(* Composable multi-currency financial contract combinator language
   (Peyton Jones, Eber & Seward 2000; Bahr, Berthold & Elsman 2015) with
   path functionals, credit default triggers, Bermudan/American exercise,
   static market-dependency extraction, algebraic simplification, and
   path-step residual reduction (docs/plans/lib/finance.md, M6). *)

(* Implements: CONTRACT *)
structure Contract :> CONTRACT =
struct
  val maxContractDepth = 512
  val maxContractNodes = 100000
  val maxExerciseDates = 2500

  datatype obs_date =
      AtDate of CivilDate.t

  datatype obs =
      Const of real
    | DaysSince of CivilDate.t
    | EquitySpotObs of string
    | FxRateObs of Money.currency * Money.currency
    | DiscountFactorObs of {curveId : string, maturity : CivilDate.t}
    | ForwardRateObs of {
        curveId : string,
        dayCount : BusinessCalendar.day_count,
        startDate : CivilDate.t,
        endDate : CivilDate.t
      }
    | FixingObs of {indexId : string, date : CivilDate.t}
    | SurvivalObs of string
    | RunningMaxObs of {underlying : obs, dates : CivilDate.t vector}
    | RunningMinObs of {underlying : obs, dates : CivilDate.t vector}
    | RunningAvgObs of {underlying : obs, dates : CivilDate.t vector}
    | NegObs of obs
    | AbsObs of obs
    | ExpObs of obs
    | LogObs of obs
    | SqrtObs of obs
    | AddObs of obs * obs
    | SubObs of obs * obs
    | MulObs of obs * obs
    | DivObs of obs * obs
    | MaxObs of obs * obs
    | MinObs of obs * obs
    | CondObs of cond * obs * obs

  and cond =
      TrueCond
    | FalseCond
    | NotCond of cond
    | AndCond of cond * cond
    | OrCond of cond * cond
    | DefaultedBy of {entityId : string, byDate : CivilDate.t}
    | LtObs of obs * obs
    | LeObs of obs * obs
    | GtObs of obs * obs
    | GeObs of obs * obs

  datatype t =
      Zero
    | One of Money.currency
    | Give of t
    | Scale of obs * t
    | And of t * t
    | Or of t * t
    | Cond of cond * t * t
    | When of obs_date * t
    | Anytime of {window : DateRange.t, exerciseDates : CivilDate.t vector, inner : t}
    | Until of cond * t

  (* ---- Smart Constructors ---- *)

  fun cashflow (d, ccy, amt) =
    When (AtDate d, Scale (Const amt, One ccy))

  fun pairUpRev ([], acc) = List.rev acc
    | pairUpRev ([x], acc) = List.rev (x :: acc)
    | pairUpRev (x :: y :: rest, acc) = pairUpRev (rest, And (x, y) :: acc)

  fun allOf [] = Zero
    | allOf [c] = c
    | allOf cs =
        let
          fun loop [] = Zero
            | loop [x] = x
            | loop xs = loop (pairUpRev (xs, []))
        in
          loop cs
        end

  fun europeanCall {expiry, settlement, currency, notional, underlying, strike} =
    let
      val payoff = MulObs (Const notional, MaxObs (SubObs (underlying, Const strike), Const 0.0))
      val leg =
        if CivilDate.compare (expiry, settlement) = EQUAL then One currency
        else When (AtDate settlement, One currency)
    in
      When (AtDate expiry, Scale (payoff, leg))
    end

  fun europeanPut {expiry, settlement, currency, notional, underlying, strike} =
    let
      val payoff = MulObs (Const notional, MaxObs (SubObs (Const strike, underlying), Const 0.0))
      val leg =
        if CivilDate.compare (expiry, settlement) = EQUAL then One currency
        else When (AtDate settlement, One currency)
    in
      When (AtDate expiry, Scale (payoff, leg))
    end

  (* ---- Sorting & Deduplication Helper ---- *)

  fun sortAndDedup cmp xs = ListSort.sortUnique cmp xs

  (* ---- Validation, Node Count & Depth ---- *)

  fun bumpNode (d, n) =
    if d > maxContractDepth then
      FinanceError.fail (FinanceError.LimitExceeded,
        "Contract.validate: AST depth exceeds maxContractDepth ("
        ^ Int.toString maxContractDepth ^ ")")
    else if n + 1 > maxContractNodes then
      FinanceError.fail (FinanceError.LimitExceeded,
        "Contract.validate: AST node count exceeds maxContractNodes ("
        ^ Int.toString maxContractNodes ^ ")")
    else
      n + 1

  fun checkExerciseDates (window : DateRange.t, dates : CivilDate.t vector) : unit =
    let
      val len = Vector.length dates
      val _ =
        if len > maxExerciseDates then
          FinanceError.fail (FinanceError.LimitExceeded,
            "Contract.validate: Anytime exerciseDates length ("
            ^ Int.toString len ^ ") exceeds maxExerciseDates ("
            ^ Int.toString maxExerciseDates ^ ")")
        else ()
      fun go i =
        if i >= len then ()
        else
          let
            val cur = Vector.sub (dates, i)
            val _ =
              if not (DateRange.contains (window, cur)) then
                FinanceError.fail (FinanceError.InvalidDate,
                  "Contract.validate: Anytime exercise date lies outside window")
              else ()
            val _ =
              if i > 0 then
                let
                  val prev = Vector.sub (dates, i - 1)
                in
                  if CivilDate.compare (prev, cur) <> LESS then
                    FinanceError.fail (FinanceError.InvalidDate,
                      "Contract.validate: Anytime exerciseDates must be strictly increasing")
                  else ()
                end
              else ()
          in
            go (i + 1)
          end
    in
      go 0
    end

  fun valObs (d, n, ob) =
    let
      val n1 = bumpNode (d, n)
      val d1 = d + 1
    in
      case ob of
        Const x =>
          if Real.isFinite x then n1
          else FinanceError.fail (FinanceError.InvalidAmount,
                 "Contract.validate: non-finite Const observable")
      | DaysSince _ => n1
      | EquitySpotObs _ => n1
      | FxRateObs _ => n1
      | DiscountFactorObs _ => n1
      | ForwardRateObs _ => n1
      | FixingObs _ => n1
      | SurvivalObs _ => n1
      | RunningMaxObs {underlying, dates} =>
          if Vector.length dates > maxContractNodes then
            FinanceError.fail (FinanceError.LimitExceeded,
              "Contract.validate: RunningMaxObs dates vector exceeds maxContractNodes")
          else valObs (d1, n1, underlying)
      | RunningMinObs {underlying, dates} =>
          if Vector.length dates > maxContractNodes then
            FinanceError.fail (FinanceError.LimitExceeded,
              "Contract.validate: RunningMinObs dates vector exceeds maxContractNodes")
          else valObs (d1, n1, underlying)
      | RunningAvgObs {underlying, dates} =>
          if Vector.length dates > maxContractNodes then
            FinanceError.fail (FinanceError.LimitExceeded,
              "Contract.validate: RunningAvgObs dates vector exceeds maxContractNodes")
          else valObs (d1, n1, underlying)
      | NegObs a => valObs (d1, n1, a)
      | AbsObs a => valObs (d1, n1, a)
      | ExpObs a => valObs (d1, n1, a)
      | LogObs a => valObs (d1, n1, a)
      | SqrtObs a => valObs (d1, n1, a)
      | AddObs (a, b) => valObs (d1, valObs (d1, n1, a), b)
      | SubObs (a, b) => valObs (d1, valObs (d1, n1, a), b)
      | MulObs (a, b) => valObs (d1, valObs (d1, n1, a), b)
      | DivObs (a, b) => valObs (d1, valObs (d1, n1, a), b)
      | MaxObs (a, b) => valObs (d1, valObs (d1, n1, a), b)
      | MinObs (a, b) => valObs (d1, valObs (d1, n1, a), b)
      | CondObs (p, a, b) => valObs (d1, valObs (d1, valCond (d1, n1, p), a), b)
    end

  and valCond (d, n, p) =
    let
      val n1 = bumpNode (d, n)
      val d1 = d + 1
    in
      case p of
        TrueCond => n1
      | FalseCond => n1
      | NotCond q => valCond (d1, n1, q)
      | AndCond (a, b) => valCond (d1, valCond (d1, n1, a), b)
      | OrCond (a, b) => valCond (d1, valCond (d1, n1, a), b)
      | DefaultedBy _ => n1
      | LtObs (a, b) => valObs (d1, valObs (d1, n1, a), b)
      | LeObs (a, b) => valObs (d1, valObs (d1, n1, a), b)
      | GtObs (a, b) => valObs (d1, valObs (d1, n1, a), b)
      | GeObs (a, b) => valObs (d1, valObs (d1, n1, a), b)
    end

  and valContract (d, n, c) =
    let
      val n1 = bumpNode (d, n)
      val d1 = d + 1
    in
      case c of
        Zero => n1
      | One _ => n1
      | Give inner => valContract (d1, n1, inner)
      | Scale (ob, inner) => valContract (d1, valObs (d1, n1, ob), inner)
      | And (a, b) => valContract (d1, valContract (d1, n1, a), b)
      | Or (a, b) => valContract (d1, valContract (d1, n1, a), b)
      | Cond (p, a, b) => valContract (d1, valContract (d1, valCond (d1, n1, p), a), b)
      | When (_, inner) => valContract (d1, n1, inner)
      | Anytime {window, exerciseDates, inner} =>
          let
            val _ = checkExerciseDates (window, exerciseDates)
          in
            valContract (d1, n1, inner)
          end
      | Until (p, inner) => valContract (d1, valCond (d1, n1, p), inner)
    end

  fun validate c =
    let
      val _ = valContract (1, 0, c)
    in
      ()
    end

  (* Iterative work-stack traversal for `nodeCount` and `depth` so even unvalidated
     deep trees cannot overflow the call stack. *)
  datatype work_item =
      WContract of int * t
    | WObs of int * obs
    | WCond of int * cond

  fun measureAst c =
    let
      fun loop ([], count, maxD) = (count, maxD)
        | loop (item :: rest, count, maxD) =
            case item of
              WContract (d, ct) =>
                let
                  val count' = count + 1
                  val maxD' = Int.max (maxD, d)
                  val d1 = d + 1
                  val next =
                    case ct of
                      Zero => rest
                    | One _ => rest
                    | Give inner => WContract (d1, inner) :: rest
                    | Scale (ob, inner) => WObs (d1, ob) :: WContract (d1, inner) :: rest
                    | And (a, b) => WContract (d1, a) :: WContract (d1, b) :: rest
                    | Or (a, b) => WContract (d1, a) :: WContract (d1, b) :: rest
                    | Cond (p, a, b) => WCond (d1, p) :: WContract (d1, a) :: WContract (d1, b) :: rest
                    | When (_, inner) => WContract (d1, inner) :: rest
                    | Anytime {inner, ...} => WContract (d1, inner) :: rest
                    | Until (p, inner) => WCond (d1, p) :: WContract (d1, inner) :: rest
                in
                  loop (next, count', maxD')
                end
            | WObs (d, ob) =>
                let
                  val count' = count + 1
                  val maxD' = Int.max (maxD, d)
                  val d1 = d + 1
                  val next =
                    case ob of
                      Const _ => rest
                    | DaysSince _ => rest
                    | EquitySpotObs _ => rest
                    | FxRateObs _ => rest
                    | DiscountFactorObs _ => rest
                    | ForwardRateObs _ => rest
                    | FixingObs _ => rest
                    | SurvivalObs _ => rest
                    | RunningMaxObs {underlying, ...} => WObs (d1, underlying) :: rest
                    | RunningMinObs {underlying, ...} => WObs (d1, underlying) :: rest
                    | RunningAvgObs {underlying, ...} => WObs (d1, underlying) :: rest
                    | NegObs a => WObs (d1, a) :: rest
                    | AbsObs a => WObs (d1, a) :: rest
                    | ExpObs a => WObs (d1, a) :: rest
                    | LogObs a => WObs (d1, a) :: rest
                    | SqrtObs a => WObs (d1, a) :: rest
                    | AddObs (a, b) => WObs (d1, a) :: WObs (d1, b) :: rest
                    | SubObs (a, b) => WObs (d1, a) :: WObs (d1, b) :: rest
                    | MulObs (a, b) => WObs (d1, a) :: WObs (d1, b) :: rest
                    | DivObs (a, b) => WObs (d1, a) :: WObs (d1, b) :: rest
                    | MaxObs (a, b) => WObs (d1, a) :: WObs (d1, b) :: rest
                    | MinObs (a, b) => WObs (d1, a) :: WObs (d1, b) :: rest
                    | CondObs (p, a, b) => WCond (d1, p) :: WObs (d1, a) :: WObs (d1, b) :: rest
                in
                  loop (next, count', maxD')
                end
            | WCond (d, p) =>
                let
                  val count' = count + 1
                  val maxD' = Int.max (maxD, d)
                  val d1 = d + 1
                  val next =
                    case p of
                      TrueCond => rest
                    | FalseCond => rest
                    | NotCond q => WCond (d1, q) :: rest
                    | AndCond (a, b) => WCond (d1, a) :: WCond (d1, b) :: rest
                    | OrCond (a, b) => WCond (d1, a) :: WCond (d1, b) :: rest
                    | DefaultedBy _ => rest
                    | LtObs (a, b) => WObs (d1, a) :: WObs (d1, b) :: rest
                    | LeObs (a, b) => WObs (d1, a) :: WObs (d1, b) :: rest
                    | GtObs (a, b) => WObs (d1, a) :: WObs (d1, b) :: rest
                    | GeObs (a, b) => WObs (d1, a) :: WObs (d1, b) :: rest
                in
                  loop (next, count', maxD')
                end
    in
      loop ([WContract (1, c)], 0, 0)
    end

  fun nodeCount c = #1 (measureAst c)

  fun depth c = #2 (measureAst c)

  (* ---- Static Analysis: Horizon, Event Dates, Currencies, Dependencies ---- *)

  fun maxDateOpt (NONE, x) = x
    | maxDateOpt (x, NONE) = x
    | maxDateOpt (SOME a, SOME b) = SOME (CivilDate.max (a, b))

  fun maxDateVec (acc, v : CivilDate.t vector) =
    Vector.foldl (fn (d, cur) => maxDateOpt (cur, SOME d)) acc v

  fun horizonObs ob =
    case ob of
      Const _ => NONE
    | DaysSince _ => NONE
    | EquitySpotObs _ => NONE
    | FxRateObs _ => NONE
    | DiscountFactorObs {maturity, ...} => SOME maturity
    | ForwardRateObs {startDate, endDate, ...} => SOME (CivilDate.max (startDate, endDate))
    | FixingObs {date, ...} => SOME date
    | SurvivalObs _ => NONE
    | RunningMaxObs {underlying, dates} => maxDateVec (horizonObs underlying, dates)
    | RunningMinObs {underlying, dates} => maxDateVec (horizonObs underlying, dates)
    | RunningAvgObs {underlying, dates} => maxDateVec (horizonObs underlying, dates)
    | NegObs a => horizonObs a
    | AbsObs a => horizonObs a
    | ExpObs a => horizonObs a
    | LogObs a => horizonObs a
    | SqrtObs a => horizonObs a
    | AddObs (a, b) => maxDateOpt (horizonObs a, horizonObs b)
    | SubObs (a, b) => maxDateOpt (horizonObs a, horizonObs b)
    | MulObs (a, b) => maxDateOpt (horizonObs a, horizonObs b)
    | DivObs (a, b) => maxDateOpt (horizonObs a, horizonObs b)
    | MaxObs (a, b) => maxDateOpt (horizonObs a, horizonObs b)
    | MinObs (a, b) => maxDateOpt (horizonObs a, horizonObs b)
    | CondObs (p, a, b) => maxDateOpt (horizonCond p, maxDateOpt (horizonObs a, horizonObs b))

  and horizonCond p =
    case p of
      TrueCond => NONE
    | FalseCond => NONE
    | NotCond q => horizonCond q
    | AndCond (a, b) => maxDateOpt (horizonCond a, horizonCond b)
    | OrCond (a, b) => maxDateOpt (horizonCond a, horizonCond b)
    | DefaultedBy {byDate, ...} => SOME byDate
    | LtObs (a, b) => maxDateOpt (horizonObs a, horizonObs b)
    | LeObs (a, b) => maxDateOpt (horizonObs a, horizonObs b)
    | GtObs (a, b) => maxDateOpt (horizonObs a, horizonObs b)
    | GeObs (a, b) => maxDateOpt (horizonObs a, horizonObs b)

  fun horizon c =
    case c of
      Zero => NONE
    | One _ => NONE
    | Give inner => horizon inner
    | Scale (ob, inner) => maxDateOpt (horizonObs ob, horizon inner)
    | And (a, b) => maxDateOpt (horizon a, horizon b)
    | Or (a, b) => maxDateOpt (horizon a, horizon b)
    | Cond (p, a, b) => maxDateOpt (horizonCond p, maxDateOpt (horizon a, horizon b))
    | When (AtDate d, inner) => maxDateOpt (SOME d, horizon inner)
    | Anytime {window, exerciseDates, inner} =>
        let
          val wMax =
            case DateRange.bounds window of
              NONE => NONE
            | SOME {first = _, last} => SOME last
        in
          maxDateOpt (maxDateVec (wMax, exerciseDates), horizon inner)
        end
    | Until (p, inner) => maxDateOpt (horizonCond p, horizon inner)

  fun collectDatesVec (v : CivilDate.t vector, acc : CivilDate.t list) =
    Vector.foldl (fn (d, ds) => d :: ds) acc v

  fun collectDatesObs (ob, acc) =
    case ob of
      Const _ => acc
    | DaysSince _ => acc
    | EquitySpotObs _ => acc
    | FxRateObs _ => acc
    | DiscountFactorObs {maturity, ...} => maturity :: acc
    | ForwardRateObs {startDate, endDate, ...} => startDate :: endDate :: acc
    | FixingObs {date, ...} => date :: acc
    | SurvivalObs _ => acc
    | RunningMaxObs {underlying, dates} => collectDatesObs (underlying, collectDatesVec (dates, acc))
    | RunningMinObs {underlying, dates} => collectDatesObs (underlying, collectDatesVec (dates, acc))
    | RunningAvgObs {underlying, dates} => collectDatesObs (underlying, collectDatesVec (dates, acc))
    | NegObs a => collectDatesObs (a, acc)
    | AbsObs a => collectDatesObs (a, acc)
    | ExpObs a => collectDatesObs (a, acc)
    | LogObs a => collectDatesObs (a, acc)
    | SqrtObs a => collectDatesObs (a, acc)
    | AddObs (a, b) => collectDatesObs (b, collectDatesObs (a, acc))
    | SubObs (a, b) => collectDatesObs (b, collectDatesObs (a, acc))
    | MulObs (a, b) => collectDatesObs (b, collectDatesObs (a, acc))
    | DivObs (a, b) => collectDatesObs (b, collectDatesObs (a, acc))
    | MaxObs (a, b) => collectDatesObs (b, collectDatesObs (a, acc))
    | MinObs (a, b) => collectDatesObs (b, collectDatesObs (a, acc))
    | CondObs (p, a, b) => collectDatesObs (b, collectDatesObs (a, collectDatesCond (p, acc)))

  and collectDatesCond (p, acc) =
    case p of
      TrueCond => acc
    | FalseCond => acc
    | NotCond q => collectDatesCond (q, acc)
    | AndCond (a, b) => collectDatesCond (b, collectDatesCond (a, acc))
    | OrCond (a, b) => collectDatesCond (b, collectDatesCond (a, acc))
    | DefaultedBy {byDate, ...} => byDate :: acc
    | LtObs (a, b) => collectDatesObs (b, collectDatesObs (a, acc))
    | LeObs (a, b) => collectDatesObs (b, collectDatesObs (a, acc))
    | GtObs (a, b) => collectDatesObs (b, collectDatesObs (a, acc))
    | GeObs (a, b) => collectDatesObs (b, collectDatesObs (a, acc))

  fun collectDatesContract (c, acc) =
    case c of
      Zero => acc
    | One _ => acc
    | Give inner => collectDatesContract (inner, acc)
    | Scale (ob, inner) => collectDatesContract (inner, collectDatesObs (ob, acc))
    | And (a, b) => collectDatesContract (b, collectDatesContract (a, acc))
    | Or (a, b) => collectDatesContract (b, collectDatesContract (a, acc))
    | Cond (p, a, b) => collectDatesContract (b, collectDatesContract (a, collectDatesCond (p, acc)))
    | When (AtDate d, inner) => collectDatesContract (inner, d :: acc)
    | Anytime {window = _, exerciseDates, inner} =>
        collectDatesContract (inner, collectDatesVec (exerciseDates, acc))
    | Until (p, inner) => collectDatesContract (inner, collectDatesCond (p, acc))

  fun eventDates c =
    Vector.fromList (sortAndDedup CivilDate.compare (collectDatesContract (c, [])))

  fun collectCcyObs (ob, acc) =
    case ob of
      Const _ => acc
    | DaysSince _ => acc
    | EquitySpotObs _ => acc
    | FxRateObs (b, q) => b :: q :: acc
    | DiscountFactorObs _ => acc
    | ForwardRateObs _ => acc
    | FixingObs _ => acc
    | SurvivalObs _ => acc
    | RunningMaxObs {underlying, ...} => collectCcyObs (underlying, acc)
    | RunningMinObs {underlying, ...} => collectCcyObs (underlying, acc)
    | RunningAvgObs {underlying, ...} => collectCcyObs (underlying, acc)
    | NegObs a => collectCcyObs (a, acc)
    | AbsObs a => collectCcyObs (a, acc)
    | ExpObs a => collectCcyObs (a, acc)
    | LogObs a => collectCcyObs (a, acc)
    | SqrtObs a => collectCcyObs (a, acc)
    | AddObs (a, b) => collectCcyObs (b, collectCcyObs (a, acc))
    | SubObs (a, b) => collectCcyObs (b, collectCcyObs (a, acc))
    | MulObs (a, b) => collectCcyObs (b, collectCcyObs (a, acc))
    | DivObs (a, b) => collectCcyObs (b, collectCcyObs (a, acc))
    | MaxObs (a, b) => collectCcyObs (b, collectCcyObs (a, acc))
    | MinObs (a, b) => collectCcyObs (b, collectCcyObs (a, acc))
    | CondObs (p, a, b) => collectCcyObs (b, collectCcyObs (a, collectCcyCond (p, acc)))

  and collectCcyCond (p, acc) =
    case p of
      TrueCond => acc
    | FalseCond => acc
    | NotCond q => collectCcyCond (q, acc)
    | AndCond (a, b) => collectCcyCond (b, collectCcyCond (a, acc))
    | OrCond (a, b) => collectCcyCond (b, collectCcyCond (a, acc))
    | DefaultedBy _ => acc
    | LtObs (a, b) => collectCcyObs (b, collectCcyObs (a, acc))
    | LeObs (a, b) => collectCcyObs (b, collectCcyObs (a, acc))
    | GtObs (a, b) => collectCcyObs (b, collectCcyObs (a, acc))
    | GeObs (a, b) => collectCcyObs (b, collectCcyObs (a, acc))

  fun collectCcyContract (c, acc) =
    case c of
      Zero => acc
    | One ccy => ccy :: acc
    | Give inner => collectCcyContract (inner, acc)
    | Scale (ob, inner) => collectCcyContract (inner, collectCcyObs (ob, acc))
    | And (a, b) => collectCcyContract (b, collectCcyContract (a, acc))
    | Or (a, b) => collectCcyContract (b, collectCcyContract (a, acc))
    | Cond (p, a, b) => collectCcyContract (b, collectCcyContract (a, collectCcyCond (p, acc)))
    | When (_, inner) => collectCcyContract (inner, acc)
    | Anytime {inner, ...} => collectCcyContract (inner, acc)
    | Until (p, inner) => collectCcyContract (inner, collectCcyCond (p, acc))

  fun currencies c =
    sortAndDedup Money.compareCurrency (collectCcyContract (c, []))

  fun collectDepsObs (ob, acc) =
    case ob of
      Const _ => acc
    | DaysSince _ => acc
    | EquitySpotObs ticker => Money.EquitySpotId ticker :: acc
    | FxRateObs (b, q) => if b = q then acc else Money.FxSpotId (b, q) :: acc
    | DiscountFactorObs {curveId, ...} => Money.YieldCurveId curveId :: acc
    | ForwardRateObs {curveId, ...} => Money.YieldCurveId curveId :: acc
    | FixingObs _ => acc
    | SurvivalObs entityId => Money.CreditCurveId entityId :: acc
    | RunningMaxObs {underlying, ...} => collectDepsObs (underlying, acc)
    | RunningMinObs {underlying, ...} => collectDepsObs (underlying, acc)
    | RunningAvgObs {underlying, ...} => collectDepsObs (underlying, acc)
    | NegObs a => collectDepsObs (a, acc)
    | AbsObs a => collectDepsObs (a, acc)
    | ExpObs a => collectDepsObs (a, acc)
    | LogObs a => collectDepsObs (a, acc)
    | SqrtObs a => collectDepsObs (a, acc)
    | AddObs (a, b) => collectDepsObs (b, collectDepsObs (a, acc))
    | SubObs (a, b) => collectDepsObs (b, collectDepsObs (a, acc))
    | MulObs (a, b) => collectDepsObs (b, collectDepsObs (a, acc))
    | DivObs (a, b) => collectDepsObs (b, collectDepsObs (a, acc))
    | MaxObs (a, b) => collectDepsObs (b, collectDepsObs (a, acc))
    | MinObs (a, b) => collectDepsObs (b, collectDepsObs (a, acc))
    | CondObs (p, a, b) => collectDepsObs (b, collectDepsObs (a, collectDepsCond (p, acc)))

  and collectDepsCond (p, acc) =
    case p of
      TrueCond => acc
    | FalseCond => acc
    | NotCond q => collectDepsCond (q, acc)
    | AndCond (a, b) => collectDepsCond (b, collectDepsCond (a, acc))
    | OrCond (a, b) => collectDepsCond (b, collectDepsCond (a, acc))
    | DefaultedBy {entityId, ...} => Money.CreditCurveId entityId :: acc
    | LtObs (a, b) => collectDepsObs (b, collectDepsObs (a, acc))
    | LeObs (a, b) => collectDepsObs (b, collectDepsObs (a, acc))
    | GtObs (a, b) => collectDepsObs (b, collectDepsObs (a, acc))
    | GeObs (a, b) => collectDepsObs (b, collectDepsObs (a, acc))

  fun collectDepsContract (c, acc) =
    case c of
      Zero => acc
    | One _ => acc
    | Give inner => collectDepsContract (inner, acc)
    | Scale (ob, inner) => collectDepsContract (inner, collectDepsObs (ob, acc))
    | And (a, b) => collectDepsContract (b, collectDepsContract (a, acc))
    | Or (a, b) => collectDepsContract (b, collectDepsContract (a, acc))
    | Cond (p, a, b) => collectDepsContract (b, collectDepsContract (a, collectDepsCond (p, acc)))
    | When (_, inner) => collectDepsContract (inner, acc)
    | Anytime {inner, ...} => collectDepsContract (inner, acc)
    | Until (p, inner) => collectDepsContract (inner, collectDepsCond (p, acc))

  fun dependencies c =
    let
      val base = Money.idsFromList (collectDepsContract (c, []))
    in
      if List.length (Money.idsToList base) >= 2 then
        Money.unionIds (base, Money.singleId Money.CorrelationMatrixId)
      else
        base
    end

  (* ---- Algebraic Simplification ---- *)

  fun isZero x = Real.== (x, 0.0)
  fun isOne x = Real.== (x, 1.0)
  fun isNegOne x = Real.== (x, ~1.0)

  fun cleanReal x =
    if Real.== (x, 0.0) then 0.0 else x

  fun foldFinite (v, fallback) =
    if Real.isFinite v then Const (cleanReal v) else fallback

  fun simplifyObs ob =
    case ob of
      Const _ => ob
    | DaysSince _ => ob
    | EquitySpotObs _ => ob
    | FxRateObs (b, q) => if b = q then Const 1.0 else ob
    | DiscountFactorObs _ => ob
    | ForwardRateObs _ => ob
    | FixingObs _ => ob
    | SurvivalObs _ => ob
    | RunningMaxObs {underlying, dates} =>
        let val u = simplifyObs underlying
        in
          case u of
            Const _ => if Vector.length dates > 0 then u else RunningMaxObs {underlying = u, dates = dates}
          | _ => RunningMaxObs {underlying = u, dates = dates}
        end
    | RunningMinObs {underlying, dates} =>
        let val u = simplifyObs underlying
        in
          case u of
            Const _ => if Vector.length dates > 0 then u else RunningMinObs {underlying = u, dates = dates}
          | _ => RunningMinObs {underlying = u, dates = dates}
        end
    | RunningAvgObs {underlying, dates} =>
        let val u = simplifyObs underlying
        in
          case u of
            Const _ => if Vector.length dates > 0 then u else RunningAvgObs {underlying = u, dates = dates}
          | _ => RunningAvgObs {underlying = u, dates = dates}
        end
    | NegObs a =>
        (case simplifyObs a of
           Const x => if Real.isFinite x then Const (cleanReal (~(x : real))) else NegObs (Const x)
         | NegObs inner => inner
         | a' => NegObs a')
    | AbsObs a =>
        (case simplifyObs a of
           Const x => if Real.isFinite x then Const (Real.abs x) else AbsObs (Const x)
         | AbsObs inner => AbsObs inner
         | NegObs inner => simplifyObs (AbsObs inner)
         | a' => AbsObs a')
    | ExpObs a =>
        (case simplifyObs a of
           Const x =>
             if Real.isFinite x then foldFinite (Math.exp x, ExpObs (Const x))
             else ExpObs (Const x)
         | a' => ExpObs a')
    | LogObs a =>
        (case simplifyObs a of
           Const x =>
             if Real.isFinite x andalso x > 0.0 then foldFinite (Math.ln x, LogObs (Const x))
             else LogObs (Const x)
         | a' => LogObs a')
    | SqrtObs a =>
        (case simplifyObs a of
           Const x =>
             if Real.isFinite x andalso x >= 0.0 then foldFinite (Math.sqrt x, SqrtObs (Const x))
             else SqrtObs (Const x)
         | a' => SqrtObs a')
    | AddObs (a, b) =>
        let
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case (a', b') of
            (Const u, Const v) =>
              if Real.isFinite u andalso Real.isFinite v then foldFinite (u + v, AddObs (a', b'))
              else AddObs (a', b')
          | (Const u, y) => if isZero u then y else AddObs (a', y)
          | (x, Const v) => if isZero v then x else AddObs (x, b')
          | _ => AddObs (a', b')
        end
    | SubObs (a, b) =>
        let
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case (a', b') of
            (Const u, Const v) =>
              if Real.isFinite u andalso Real.isFinite v then foldFinite (u - v, SubObs (a', b'))
              else SubObs (a', b')
          | (x, Const v) => if isZero v then x else SubObs (x, b')
          | (Const u, y) => if isZero u then simplifyObs (NegObs y) else SubObs (a', y)
          | _ => SubObs (a', b')
        end
    | MulObs (a, b) =>
        let
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case (a', b') of
            (Const u, Const v) =>
              if Real.isFinite u andalso Real.isFinite v then foldFinite (u * v, MulObs (a', b'))
              else MulObs (a', b')
          | (Const u, y) =>
              if isZero u then Const 0.0
              else if isOne u then y
              else if isNegOne u then simplifyObs (NegObs y)
              else MulObs (a', y)
          | (x, Const v) =>
              if isZero v then Const 0.0
              else if isOne v then x
              else if isNegOne v then simplifyObs (NegObs x)
              else MulObs (x, b')
          | _ => MulObs (a', b')
        end
    | DivObs (a, b) =>
        let
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case (a', b') of
            (Const u, Const v) =>
              if Real.isFinite u andalso Real.isFinite v andalso not (isZero v) then
                foldFinite (u / v, DivObs (a', b'))
              else DivObs (a', b')
          | (x, Const v) =>
              if isOne v then x
              else if isNegOne v then simplifyObs (NegObs x)
              else DivObs (x, b')
          | _ => DivObs (a', b')
        end
    | MaxObs (a, b) =>
        let
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case (a', b') of
            (Const u, Const v) =>
              if Real.isFinite u andalso Real.isFinite v then Const (Real.max (u, v))
              else MaxObs (a', b')
          | _ => MaxObs (a', b')
        end
    | MinObs (a, b) =>
        let
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case (a', b') of
            (Const u, Const v) =>
              if Real.isFinite u andalso Real.isFinite v then Const (Real.min (u, v))
              else MinObs (a', b')
          | _ => MinObs (a', b')
        end
    | CondObs (p, a, b) =>
        let
          val p' = simplifyCond p
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case p' of
            TrueCond => a'
          | FalseCond => b'
          | _ => CondObs (p', a', b')
        end

  and simplifyCond p =
    case p of
      TrueCond => TrueCond
    | FalseCond => FalseCond
    | NotCond q =>
        (case simplifyCond q of
           TrueCond => FalseCond
         | FalseCond => TrueCond
         | NotCond inner => inner
         | q' => NotCond q')
    | AndCond (a, b) =>
        let
          val a' = simplifyCond a
          val b' = simplifyCond b
        in
          case (a', b') of
            (FalseCond, _) => FalseCond
          | (_, FalseCond) => FalseCond
          | (TrueCond, y) => y
          | (x, TrueCond) => x
          | _ => AndCond (a', b')
        end
    | OrCond (a, b) =>
        let
          val a' = simplifyCond a
          val b' = simplifyCond b
        in
          case (a', b') of
            (TrueCond, _) => TrueCond
          | (_, TrueCond) => TrueCond
          | (FalseCond, y) => y
          | (x, FalseCond) => x
          | _ => OrCond (a', b')
        end
    | DefaultedBy _ => p
    | LtObs (a, b) =>
        let
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case (a', b') of
            (Const u, Const v) =>
              if Real.isFinite u andalso Real.isFinite v then
                if u < v then TrueCond else FalseCond
              else LtObs (a', b')
          | _ => LtObs (a', b')
        end
    | LeObs (a, b) =>
        let
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case (a', b') of
            (Const u, Const v) =>
              if Real.isFinite u andalso Real.isFinite v then
                if u <= v then TrueCond else FalseCond
              else LeObs (a', b')
          | _ => LeObs (a', b')
        end
    | GtObs (a, b) =>
        let
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case (a', b') of
            (Const u, Const v) =>
              if Real.isFinite u andalso Real.isFinite v then
                if u > v then TrueCond else FalseCond
              else GtObs (a', b')
          | _ => GtObs (a', b')
        end
    | GeObs (a, b) =>
        let
          val a' = simplifyObs a
          val b' = simplifyObs b
        in
          case (a', b') of
            (Const u, Const v) =>
              if Real.isFinite u andalso Real.isFinite v then
                if u >= v then TrueCond else FalseCond
              else GeObs (a', b')
          | _ => GeObs (a', b')
        end

  fun simplify c =
    case c of
      Zero => Zero
    | One _ => c
    | Give inner =>
        (case simplify inner of
           Zero => Zero
         | Give x => x
         | inner' => Give inner')
    | Scale (ob, inner) =>
        let
          val ob' = simplifyObs ob
          val inner' = simplify inner
        in
          case (ob', inner') of
            (_, Zero) => Zero
          | (Const k, _) =>
              if isZero k then Zero
              else if isOne k then inner'
              else if isNegOne k then simplify (Give inner')
              else
                (case inner' of
                   Scale (Const k2, sub) =>
                     if Real.isFinite k andalso Real.isFinite k2 andalso Real.isFinite (k * k2) then
                       simplify (Scale (Const (cleanReal (k * k2)), sub))
                     else Scale (ob', inner')
                 | _ => Scale (ob', inner'))
          | _ => Scale (ob', inner')
        end
    | And (a, b) =>
        (case (simplify a, simplify b) of
           (Zero, b') => b'
         | (a', Zero) => a'
         | (a', b') => And (a', b'))
    | Or (a, b) =>
        (case (simplify a, simplify b) of
           (Zero, Zero) => Zero
         | (a', b') => Or (a', b'))
    | Cond (p, a, b) =>
        let
          val p' = simplifyCond p
          val a' = simplify a
          val b' = simplify b
        in
          case (p', a', b') of
            (TrueCond, _, _) => a'
          | (FalseCond, _, _) => b'
          | (_, Zero, Zero) => Zero
          | _ => Cond (p', a', b')
        end
    | When (d, inner) =>
        (case simplify inner of
           Zero => Zero
         | inner' => When (d, inner'))
    | Anytime {window, exerciseDates, inner} =>
        (case simplify inner of
           Zero => Zero
         | inner' =>
             if Vector.length exerciseDates = 0 orelse DateRange.isEmpty window then Zero
             else Anytime {window = window, exerciseDates = exerciseDates, inner = inner'})
    | Until (p, inner) =>
        let
          val p' = simplifyCond p
          val inner' = simplify inner
        in
          case (p', inner') of
            (TrueCond, _) => Zero
          | (_, Zero) => Zero
          | (FalseCond, _) => inner'
          | _ => Until (p', inner')
        end

  (* ---- Bahr-Berthold-Elsman Horizon-Step Residual Reduction ---- *)

  fun advance {
    fromDate : CivilDate.t,
    toDate : CivilDate.t,
    evalObsAt : CivilDate.t * obs -> real,
    evalCondAt : CivilDate.t * cond -> bool,
    chooseOr : CivilDate.t * t * t -> bool
  } (c : t) : Money.bag * t =
    let
      val _ =
        if CivilDate.compare (toDate, fromDate) = LESS then
          FinanceError.fail (FinanceError.InvalidDate, "Contract.advance: toDate precedes fromDate")
        else ()

      fun isAfterLower (d, lower, strictLower) =
        case CivilDate.compare (d, lower) of
          GREATER => true
        | EQUAL => not strictLower
        | LESS => false

      fun isKnockedOut (_ : CivilDate.t, NONE : CivilDate.t option) : bool = false
        | isKnockedOut (d, SOME kd) = CivilDate.compare (d, kd) <> LESS

      fun tightenKo (NONE, b) = b
        | tightenKo (a, NONE) = a
        | tightenKo (SOME a, SOME b) =
            if CivilDate.compare (a, b) = GREATER then SOME b else SOME a

      fun collectStepDates (lower, strictLower, ct, acc) =
        case ct of
          Zero => acc
        | One _ => acc
        | Give inner => collectStepDates (lower, strictLower, inner, acc)
        | Scale (_, inner) => collectStepDates (lower, strictLower, inner, acc)
        | And (a, b) =>
            collectStepDates (lower, strictLower, b,
              collectStepDates (lower, strictLower, a, acc))
        | Or (a, b) =>
            collectStepDates (lower, strictLower, b,
              collectStepDates (lower, strictLower, a, acc))
        | Cond (_, a, b) =>
            collectStepDates (lower, strictLower, b,
              collectStepDates (lower, strictLower, a, acc))
        | When (AtDate d, inner) =>
            if CivilDate.compare (d, toDate) = GREATER then acc
            else if isAfterLower (d, lower, strictLower) then
              collectStepDates (d, false, inner, d :: acc)
            else acc
        | Anytime {window, exerciseDates, inner} =>
            let
              fun loop (i, curAcc, firstActiveOpt) =
                if i >= Vector.length exerciseDates then
                  (case firstActiveOpt of
                     NONE => curAcc
                   | SOME d0 => collectStepDates (d0, false, inner, curAcc))
                else
                  let
                    val d = Vector.sub (exerciseDates, i)
                  in
                    if DateRange.contains (window, d)
                       andalso CivilDate.compare (d, toDate) <> GREATER
                       andalso isAfterLower (d, lower, strictLower)
                    then
                      let
                        val fa =
                          case firstActiveOpt of
                            NONE => SOME d
                          | SOME prev =>
                              if CivilDate.compare (d, prev) = LESS then SOME d else SOME prev
                      in
                        loop (i + 1, d :: curAcc, fa)
                      end
                    else
                      loop (i + 1, curAcc, firstActiveOpt)
                  end
            in
              loop (0, acc, NONE)
            end
        | Until (_, inner) => collectStepDates (lower, strictLower, inner, acc)

      fun step (evalDate, lower, strictLower, koLimit, ct) =
        case ct of
          Zero => (Money.emptyBag, Zero)
        | One ccy =>
            if isKnockedOut (evalDate, koLimit) then (Money.emptyBag, Zero)
            else (Money.singleBag (Money.money (ccy, 1.0)), Zero)
        | Give inner =>
            let
              val (b, r) = step (evalDate, lower, strictLower, koLimit, inner)
            in
              (Money.negBag b, simplify (Give r))
            end
        | Scale (ob, inner) =>
            if isKnockedOut (evalDate, koLimit) then
              (Money.emptyBag, Zero)
            else
              let
                val k = evalObsAt (evalDate, ob)
                val _ =
                  if Real.isFinite k then ()
                  else FinanceError.fail (FinanceError.InvalidAmount,
                         "Contract.advance: evalObsAt returned non-finite scalar")
              in
                if isZero k then (Money.emptyBag, Zero)
                else
                  let
                    val (b, r) = step (evalDate, lower, strictLower, koLimit, inner)
                  in
                    (Money.scaleBag (k, b), simplify (Scale (Const k, r)))
                  end
              end
        | And (a, b) =>
            let
              val (ba, ra) = step (evalDate, lower, strictLower, koLimit, a)
              val (bb, rb) = step (evalDate, lower, strictLower, koLimit, b)
            in
              (Money.addBag (ba, bb), simplify (And (ra, rb)))
            end
        | Or (a, b) =>
            if isKnockedOut (evalDate, koLimit) then
              (Money.emptyBag, Zero)
            else if chooseOr (evalDate, a, b) then
              step (evalDate, lower, strictLower, koLimit, a)
            else
              step (evalDate, lower, strictLower, koLimit, b)
        | Cond (p, a, b) =>
            if isKnockedOut (evalDate, koLimit) then
              (Money.emptyBag, Zero)
            else if evalCondAt (evalDate, p) then
              step (evalDate, lower, strictLower, koLimit, a)
            else
              step (evalDate, lower, strictLower, koLimit, b)
        | When (AtDate d, inner) =>
            if CivilDate.compare (d, toDate) = GREATER then
              (case koLimit of
                 SOME _ => (Money.emptyBag, Zero)
               | NONE => (Money.emptyBag, simplify (When (AtDate d, inner))))
            else if isAfterLower (d, lower, strictLower) then
              if isKnockedOut (d, koLimit) then
                (Money.emptyBag, Zero)
              else
                step (d, d, false, koLimit, inner)
            else
              (Money.emptyBag, Zero)
        | Anytime {window, exerciseDates, inner} =>
            let
              fun partitionDates (i, actRev, futRev) =
                if i >= Vector.length exerciseDates then
                  (List.rev actRev, List.rev futRev)
                else
                  let
                    val d = Vector.sub (exerciseDates, i)
                  in
                    if not (DateRange.contains (window, d)) then
                      partitionDates (i + 1, actRev, futRev)
                    else if CivilDate.compare (d, toDate) = GREATER then
                      partitionDates (i + 1, actRev, d :: futRev)
                    else if isAfterLower (d, lower, strictLower) then
                      partitionDates (i + 1, d :: actRev, futRev)
                    else
                      partitionDates (i + 1, actRev, futRev)
                  end
              val (active, future) = partitionDates (0, [], [])
              fun mkAnytime [] = Zero
                | mkAnytime ds =
                    simplify (Anytime {
                      window = window,
                      exerciseDates = Vector.fromList ds,
                      inner = inner
                    })
              val allDates = active @ future
              fun tryDates (0, _) =
                    (case koLimit of
                       SOME _ => (Money.emptyBag, Zero)
                     | NONE => (Money.emptyBag, mkAnytime future))
                | tryDates (_, []) = (Money.emptyBag, Zero)
                | tryDates (rem, d :: restAll) =
                    if isKnockedOut (d, koLimit) then
                      (Money.emptyBag, Zero)
                    else
                      let
                        val cont = mkAnytime restAll
                      in
                        if chooseOr (d, inner, cont) then
                          step (d, d, false, koLimit, inner)
                        else
                          tryDates (rem - 1, restAll)
                      end
            in
              tryDates (List.length active, allDates)
            end
        | Until (p, inner) =>
            (case inner of
               Zero => (Money.emptyBag, Zero)
             | _ =>
                 let
                   val rawDates = collectStepDates (lower, strictLower, inner, [evalDate, toDate])
                   val checkDates = sortAndDedup CivilDate.compare rawDates
                   fun findFirstKo [] = NONE
                     | findFirstKo (d :: ds) =
                         if isKnockedOut (d, koLimit) then NONE
                         else if evalCondAt (d, p) then SOME d
                         else findFirstKo ds
                   val koLimit' = tightenKo (koLimit, findFirstKo checkDates)
                   val (b, r) = step (evalDate, lower, strictLower, koLimit', inner)
                 in
                   case r of
                     Zero => (b, Zero)
                   | _ =>
                       (case koLimit' of
                          SOME _ => (b, Zero)
                        | NONE => (b, simplify (Until (p, r))))
                 end)

      val (bag, residual) = step (toDate, fromDate, true, NONE, c)
    in
      (bag, simplify residual)
    end
end
