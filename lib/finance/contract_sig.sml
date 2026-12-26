(* Composable multi-currency financial contract combinator language
   (Peyton Jones, Eber & Seward 2000; Bahr, Berthold & Elsman 2015) with
   path functionals, credit default triggers, Bermudan/American exercise,
   static market-dependency extraction, algebraic simplification, and
   path-step residual reduction.

   Area: Mathematics, time, and finance

   Equivalents: `Peyton Jones et al. Composing Contracts`; `QuantLib` payoff combinators. *)
signature CONTRACT =
sig
  (* Maximum nesting depth permitted in a validated contract or observable AST (`512`). *)
  val maxContractDepth : int

  (* Maximum total AST node count permitted in a validated contract (`100000`). *)
  val maxContractNodes : int

  (* Maximum discrete exercise dates permitted in a single `Anytime` node (`2500`). *)
  val maxExerciseDates : int

  (* Contract observation date anchor. *)
  datatype obs_date =
      AtDate of CivilDate.t (* Fixed civil calendar observation or settlement date. *)

  (* Real-valued stochastic or deterministic market observable evaluated along a path. *)
  datatype obs =
      Const of real                                                                    (* Constant real scalar. *)
    | DaysSince of CivilDate.t                                                         (* Signed calendar day offset from anchor date. *)
    | EquitySpotObs of string                                                          (* Spot price of equity `ticker` at current evaluation date. *)
    | FxRateObs of Money.currency * Money.currency                                     (* Spot FX rate `(base, quote)` at current evaluation date. *)
    | DiscountFactorObs of {curveId : string, maturity : CivilDate.t}                  (* Conditional zero-coupon bond `P(t, maturity)` on `curveId`. *)
    | ForwardRateObs of {
        curveId : string,
        dayCount : BusinessCalendar.day_count,
        startDate : CivilDate.t,
        endDate : CivilDate.t
      }                                                                                (* Conditional simple forward rate over `[startDate, endDate]`. *)
    | FixingObs of {indexId : string, date : CivilDate.t}                              (* Realized historical or path-simulated fixing of `indexId` on `date`. *)
    | SurvivalObs of string                                                            (* Conditional survival indicator (`1.0` alive, `0.0` defaulted) for `entityId`. *)
    | RunningMaxObs of {underlying : obs, dates : CivilDate.t vector}                  (* Pathwise running maximum of `underlying` over observation `dates`. *)
    | RunningMinObs of {underlying : obs, dates : CivilDate.t vector}                  (* Pathwise running minimum of `underlying` over observation `dates`. *)
    | RunningAvgObs of {underlying : obs, dates : CivilDate.t vector}                  (* Pathwise arithmetic average of `underlying` over observation `dates`. *)
    | NegObs of obs                                                                    (* Arithmetic negation `-x`. *)
    | AbsObs of obs                                                                    (* Absolute value `|x|`. *)
    | ExpObs of obs                                                                    (* Exponential `exp(x)`. *)
    | LogObs of obs                                                                    (* Natural logarithm `ln(x)`. *)
    | SqrtObs of obs                                                                   (* Square root `sqrt(x)`. *)
    | AddObs of obs * obs                                                              (* Sum `x + y`. *)
    | SubObs of obs * obs                                                              (* Difference `x - y`. *)
    | MulObs of obs * obs                                                              (* Product `x * y`. *)
    | DivObs of obs * obs                                                              (* Quotient `x / y`. *)
    | MaxObs of obs * obs                                                              (* Pointwise maximum `max(x, y)`. *)
    | MinObs of obs * obs                                                              (* Pointwise minimum `min(x, y)`. *)
    | CondObs of cond * obs * obs                                                      (* Branching observable `if p then a else b`. *)

  (* Boolean stochastic event or barrier condition evaluated along a path. *)
  and cond =
      TrueCond                                                         (* Always true condition. *)
    | FalseCond                                                        (* Always false condition. *)
    | NotCond of cond                                                  (* Logical negation. *)
    | AndCond of cond * cond                                           (* Logical conjunction. *)
    | OrCond of cond * cond                                            (* Logical disjunction. *)
    | DefaultedBy of {entityId : string, byDate : CivilDate.t}         (* True iff `entityId` defaulted on or before `byDate`. *)
    | LtObs of obs * obs                                               (* Strict inequality `a < b`. *)
    | LeObs of obs * obs                                               (* Non-strict inequality `a <= b`. *)
    | GtObs of obs * obs                                               (* Strict inequality `a > b`. *)
    | GeObs of obs * obs                                               (* Non-strict inequality `a >= b`. *)

  (* Composable multi-currency derivative contract combinator AST. *)
  datatype t =
      Zero                                                                             (* Worthless contract with no rights or obligations. *)
    | One of Money.currency                                                            (* Receive 1 unit of `currency` immediately upon acquisition. *)
    | Give of t                                                                        (* Reverse all rights and obligations (`-c`). *)
    | Scale of obs * t                                                                 (* Acquire `c` scaled by observable `obs` evaluated at acquisition time. *)
    | And of t * t                                                                     (* Acquire both `c1` and `c2`. *)
    | Or of t * t                                                                      (* Holder chooses the higher-valued contract between `c1` and `c2`. *)
    | Cond of cond * t * t                                                             (* Acquire `c1` if `cond` holds at acquisition time, otherwise `c2`. *)
    | When of obs_date * t                                                             (* Acquire `c` on `#1 obs_date`. *)
    | Anytime of {window : DateRange.t, exerciseDates : CivilDate.t vector, inner : t} (* Holder may acquire `inner` once on any date in `exerciseDates` inside `window` (Bermudan/American). *)
    | Until of cond * t                                                                (* Acquire `c` provided `cond` has not triggered; terminates (knocks out) once `cond` becomes true. *)

  (* `cashflow (d, ccy, amt)` builds `When (AtDate d, Scale (Const amt, One ccy))`.

     Example: `horizon (cashflow (CivilDate.fromYmd {year = 2027, month = 6, day = 15}, Money.usd, 100.0)) = SOME (CivilDate.fromYmd {year = 2027, month = 6, day = 15})` *)
  val cashflow : CivilDate.t * Money.currency * real -> t

  (* `allOf cs` combines a list of contracts with `And` (returning `Zero` on `[]`). *)
  val allOf : t list -> t

  (* `europeanCall spec` builds a standard European call payoff `max(underlying - strike, 0) * notional` settled on `#settlement spec`. *)
  val europeanCall : {
    expiry : CivilDate.t,
    settlement : CivilDate.t,
    currency : Money.currency,
    notional : real,
    underlying : obs,
    strike : real
  } -> t

  (* `europeanPut spec` builds a standard European put payoff `max(strike - underlying, 0) * notional` settled on `#settlement spec`. *)
  val europeanPut : {
    expiry : CivilDate.t,
    settlement : CivilDate.t,
    currency : Money.currency,
    notional : real,
    underlying : obs,
    strike : real
  } -> t

  (* `validate c` checks `maxContractDepth`, `maxContractNodes`, `maxExerciseDates`, and finiteness of all `Const` scalars.

     Raises: `FinanceError.Error` if any safety bound or invariant is violated. *)
  val validate : t -> unit

  (* `nodeCount c` returns the total number of contract, observable, and condition AST nodes in `c`. *)
  val nodeCount : t -> int

  (* `depth c` returns the maximum nesting depth of `c`. *)
  val depth : t -> int

  (* `horizon c` returns `SOME` of the latest observation, settlement, or exercise date in `c`, or `NONE` if `c` has no dated obligations. *)
  val horizon : t -> CivilDate.t option

  (* `eventDates c` returns all distinct observation, fixing, settlement, and exercise dates in `c` in strict chronological order. *)
  val eventDates : t -> CivilDate.t vector

  (* `currencies c` returns all distinct `Money.currency` values referenced by `c` in canonical order. *)
  val currencies : t -> Money.currency list

  (* `dependencies c` statically extracts the complete `Money.market_id_set` read by `c` for incremental pricing invalidation. *)
  val dependencies : t -> Money.market_id_set

  (* `simplify c` performs semantics-preserving algebraic simplification (`Give (Give c) = c`, `And (Zero, c) = c`, `Scale (Const 0.0, c) = Zero`, constant folding).

     Example: `(case simplify (Give (Give (One Money.usd))) of One c => c = Money.usd | _ => false)` *)
  val simplify : t -> t

  (* `advance env c` performs one Bahr-Berthold-Elsman horizon step across `(fromDate, toDate]`, returning `(realizedCashflows, simplifiedResidualContract)`. *)
  val advance : {
    fromDate : CivilDate.t,
    toDate : CivilDate.t,
    evalObsAt : CivilDate.t * obs -> real,
    evalCondAt : CivilDate.t * cond -> bool,
    chooseOr : CivilDate.t * t * t -> bool
  } -> t -> Money.bag * t
end
