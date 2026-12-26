# signature CONTRACT

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **CONTRACT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/finance/contract\_sig.sml](../../../../lib/finance/contract_sig.sml) |

## Synopsis

```sml
signature CONTRACT
structure Contract :> CONTRACT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Contract`](../str/Contract.md) |  | [lib/finance/contract.sml](../../../../lib/finance/contract.sml) |

Composable multi-currency financial contract combinator language
(Peyton Jones, Eber &amp; Seward 2000; Bahr, Berthold &amp; Elsman 2015) with
path functionals, credit default triggers, Bermudan/American exercise,
static market-dependency extraction, algebraic simplification, and
path-step residual reduction.

**Equivalents** `Peyton Jones et al. Composing Contracts`; `QuantLib` payoff combinators.

## Interface

<pre>
signature CONTRACT =
sig
  val <a href="#val-maxcontractdepth">maxContractDepth</a> : int
  val <a href="#val-maxcontractnodes">maxContractNodes</a> : int
  val <a href="#val-maxexercisedates">maxExerciseDates</a> : int
  datatype <a href="#type-obs_date">obs_date</a> =
      <a href="#con-atdate">AtDate</a> of CivilDate.t
  datatype <a href="#type-obs">obs</a> =
      <a href="#con-const">Const</a> of real
    | <a href="#con-dayssince">DaysSince</a> of CivilDate.t
    | <a href="#con-equityspotobs">EquitySpotObs</a> of string
    | <a href="#con-fxrateobs">FxRateObs</a> of Money.currency * Money.currency
    | <a href="#con-discountfactorobs">DiscountFactorObs</a> of {<a href="#fld-discountfactorobs.curveid">curveId</a> : string, <a href="#fld-discountfactorobs.maturity">maturity</a> : CivilDate.t}
    | <a href="#con-forwardrateobs">ForwardRateObs</a> of {
        <a href="#fld-forwardrateobs.curveid">curveId</a> : string,
        <a href="#fld-forwardrateobs.daycount">dayCount</a> : BusinessCalendar.day_count,
        <a href="#fld-forwardrateobs.startdate">startDate</a> : CivilDate.t,
        <a href="#fld-forwardrateobs.enddate">endDate</a> : CivilDate.t
      }
    | <a href="#con-fixingobs">FixingObs</a> of {<a href="#fld-fixingobs.indexid">indexId</a> : string, <a href="#fld-fixingobs.date">date</a> : CivilDate.t}
    | <a href="#con-survivalobs">SurvivalObs</a> of string
    | <a href="#con-runningmaxobs">RunningMaxObs</a> of {<a href="#fld-runningmaxobs.underlying">underlying</a> : obs, <a href="#fld-runningmaxobs.dates">dates</a> : CivilDate.t vector}
    | <a href="#con-runningminobs">RunningMinObs</a> of {<a href="#fld-runningminobs.underlying">underlying</a> : obs, <a href="#fld-runningminobs.dates">dates</a> : CivilDate.t vector}
    | <a href="#con-runningavgobs">RunningAvgObs</a> of {<a href="#fld-runningavgobs.underlying">underlying</a> : obs, <a href="#fld-runningavgobs.dates">dates</a> : CivilDate.t vector}
    | <a href="#con-negobs">NegObs</a> of obs
    | <a href="#con-absobs">AbsObs</a> of obs
    | <a href="#con-expobs">ExpObs</a> of obs
    | <a href="#con-logobs">LogObs</a> of obs
    | <a href="#con-sqrtobs">SqrtObs</a> of obs
    | <a href="#con-addobs">AddObs</a> of obs * obs
    | <a href="#con-subobs">SubObs</a> of obs * obs
    | <a href="#con-mulobs">MulObs</a> of obs * obs
    | <a href="#con-divobs">DivObs</a> of obs * obs
    | <a href="#con-maxobs">MaxObs</a> of obs * obs
    | <a href="#con-minobs">MinObs</a> of obs * obs
    | <a href="#con-condobs">CondObs</a> of cond * obs * obs
  and <a href="#type-cond">cond</a> =
      <a href="#con-truecond">TrueCond</a>
    | <a href="#con-falsecond">FalseCond</a>
    | <a href="#con-notcond">NotCond</a> of cond
    | <a href="#con-andcond">AndCond</a> of cond * cond
    | <a href="#con-orcond">OrCond</a> of cond * cond
    | <a href="#con-defaultedby">DefaultedBy</a> of {<a href="#fld-defaultedby.entityid">entityId</a> : string, <a href="#fld-defaultedby.bydate">byDate</a> : CivilDate.t}
    | <a href="#con-ltobs">LtObs</a> of obs * obs
    | <a href="#con-leobs">LeObs</a> of obs * obs
    | <a href="#con-gtobs">GtObs</a> of obs * obs
    | <a href="#con-geobs">GeObs</a> of obs * obs
  datatype <a href="#type-t">t</a> =
      <a href="#con-zero">Zero</a>
    | <a href="#con-one">One</a> of Money.currency
    | <a href="#con-give">Give</a> of t
    | <a href="#con-scale">Scale</a> of obs * t
    | <a href="#con-and">And</a> of t * t
    | <a href="#con-or">Or</a> of t * t
    | <a href="#con-cond">Cond</a> of cond * t * t
    | <a href="#con-when">When</a> of obs_date * t
    | <a href="#con-anytime">Anytime</a> of {<a href="#fld-anytime.window">window</a> : DateRange.t, <a href="#fld-anytime.exercisedates">exerciseDates</a> : CivilDate.t vector, <a href="#fld-anytime.inner">inner</a> : t}
    | <a href="#con-until">Until</a> of cond * t
  val <a href="#val-cashflow">cashflow</a> : CivilDate.t * Money.currency * real -&gt; t
  val <a href="#val-allof">allOf</a> : t list -&gt; t
  val <a href="#val-europeancall">europeanCall</a> : {
    <a href="#fld-europeancall.expiry">expiry</a> : CivilDate.t,
    <a href="#fld-europeancall.settlement">settlement</a> : CivilDate.t,
    <a href="#fld-europeancall.currency">currency</a> : Money.currency,
    <a href="#fld-europeancall.notional">notional</a> : real,
    <a href="#fld-europeancall.underlying">underlying</a> : obs,
    <a href="#fld-europeancall.strike">strike</a> : real
  } -&gt; t
  val <a href="#val-europeanput">europeanPut</a> : {
    <a href="#fld-europeanput.expiry">expiry</a> : CivilDate.t,
    <a href="#fld-europeanput.settlement">settlement</a> : CivilDate.t,
    <a href="#fld-europeanput.currency">currency</a> : Money.currency,
    <a href="#fld-europeanput.notional">notional</a> : real,
    <a href="#fld-europeanput.underlying">underlying</a> : obs,
    <a href="#fld-europeanput.strike">strike</a> : real
  } -&gt; t
  val <a href="#val-validate">validate</a> : t -&gt; unit
  val <a href="#val-nodecount">nodeCount</a> : t -&gt; int
  val <a href="#val-depth">depth</a> : t -&gt; int
  val <a href="#val-horizon">horizon</a> : t -&gt; CivilDate.t option
  val <a href="#val-eventdates">eventDates</a> : t -&gt; CivilDate.t vector
  val <a href="#val-currencies">currencies</a> : t -&gt; Money.currency list
  val <a href="#val-dependencies">dependencies</a> : t -&gt; Money.market_id_set
  val <a href="#val-simplify">simplify</a> : t -&gt; t
  val <a href="#val-advance">advance</a> : {
    <a href="#fld-advance.fromdate">fromDate</a> : CivilDate.t,
    <a href="#fld-advance.todate">toDate</a> : CivilDate.t,
    <a href="#fld-advance.evalobsat">evalObsAt</a> : CivilDate.t * obs -&gt; real,
    <a href="#fld-advance.evalcondat">evalCondAt</a> : CivilDate.t * cond -&gt; bool,
    <a href="#fld-advance.chooseor">chooseOr</a> : CivilDate.t * t * t -&gt; bool
  } -&gt; t -&gt; Money.bag * t
end
</pre>

### <a name="val-maxcontractdepth"></a>`maxContractDepth`

```sml
val maxContractDepth : int
```

Maximum nesting depth permitted in a validated contract or observable AST (`512`).

### <a name="val-maxcontractnodes"></a>`maxContractNodes`

```sml
val maxContractNodes : int
```

Maximum total AST node count permitted in a validated contract (`100000`).

### <a name="val-maxexercisedates"></a>`maxExerciseDates`

```sml
val maxExerciseDates : int
```

Maximum discrete exercise dates permitted in a single [`Anytime`](#con-anytime) node (`2500`).

### <a name="type-obs_date"></a>`obs_date`

```sml
datatype obs_date =
    AtDate of CivilDate.t
```

Contract observation date anchor.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-atdate"></a>`AtDate` | `CivilDate.t` | Fixed civil calendar observation or settlement date. |

### <a name="type-obs"></a>`obs`

```sml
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
```

Real-valued stochastic or deterministic market observable evaluated along a path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-const"></a>`Const` | `real` | Constant real scalar. |
| <a name="con-dayssince"></a>`DaysSince` | `CivilDate.t` | Signed calendar day offset from anchor date. |
| <a name="con-equityspotobs"></a>`EquitySpotObs` | `string` | Spot price of equity `ticker` at current evaluation date. |
| <a name="con-fxrateobs"></a>`FxRateObs` | `Money.currency * Money.currency` | Spot FX rate `(base, quote)` at current evaluation date. |
| <a name="con-discountfactorobs"></a>`DiscountFactorObs` | `{curveId : string, maturity : CivilDate.t}` | Conditional zero-coupon bond `P(t, maturity)` on `curveId`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-discountfactorobs.curveid"></a>`curveId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-discountfactorobs.maturity"></a>`maturity` | `CivilDate.t` |  |
| <a name="con-forwardrateobs"></a>`ForwardRateObs` | `{ curveId : string, dayCount : BusinessCalendar.day_count, startDate : CivilDate.t, endDate : CivilDate.t }` | Conditional simple forward rate over `[startDate, endDate]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-forwardrateobs.curveid"></a>`curveId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-forwardrateobs.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-forwardrateobs.startdate"></a>`startDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-forwardrateobs.enddate"></a>`endDate` | `CivilDate.t` |  |
| <a name="con-fixingobs"></a>`FixingObs` | `{indexId : string, date : CivilDate.t}` | Realized historical or path-simulated fixing of `indexId` on `date`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixingobs.indexid"></a>`indexId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixingobs.date"></a>`date` | `CivilDate.t` |  |
| <a name="con-survivalobs"></a>`SurvivalObs` | `string` | Conditional survival indicator (`1.0` alive, `0.0` defaulted) for `entityId`. |
| <a name="con-runningmaxobs"></a>`RunningMaxObs` | `{underlying : obs, dates : CivilDate.t vector}` | Pathwise running maximum of `underlying` over observation `dates`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-runningmaxobs.underlying"></a>`underlying` | `obs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-runningmaxobs.dates"></a>`dates` | `CivilDate.t vector` |  |
| <a name="con-runningminobs"></a>`RunningMinObs` | `{underlying : obs, dates : CivilDate.t vector}` | Pathwise running minimum of `underlying` over observation `dates`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-runningminobs.underlying"></a>`underlying` | `obs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-runningminobs.dates"></a>`dates` | `CivilDate.t vector` |  |
| <a name="con-runningavgobs"></a>`RunningAvgObs` | `{underlying : obs, dates : CivilDate.t vector}` | Pathwise arithmetic average of `underlying` over observation `dates`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-runningavgobs.underlying"></a>`underlying` | `obs` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-runningavgobs.dates"></a>`dates` | `CivilDate.t vector` |  |
| <a name="con-negobs"></a>`NegObs` | `obs` | Arithmetic negation `-x`. |
| <a name="con-absobs"></a>`AbsObs` | `obs` | Absolute value `\|x\|`. |
| <a name="con-expobs"></a>`ExpObs` | `obs` | Exponential `exp(x)`. |
| <a name="con-logobs"></a>`LogObs` | `obs` | Natural logarithm `ln(x)`. |
| <a name="con-sqrtobs"></a>`SqrtObs` | `obs` | Square root `sqrt(x)`. |
| <a name="con-addobs"></a>`AddObs` | `obs * obs` | Sum `x + y`. |
| <a name="con-subobs"></a>`SubObs` | `obs * obs` | Difference `x - y`. |
| <a name="con-mulobs"></a>`MulObs` | `obs * obs` | Product `x * y`. |
| <a name="con-divobs"></a>`DivObs` | `obs * obs` | Quotient `x / y`. |
| <a name="con-maxobs"></a>`MaxObs` | `obs * obs` | Pointwise maximum `max(x, y)`. |
| <a name="con-minobs"></a>`MinObs` | `obs * obs` | Pointwise minimum `min(x, y)`. |
| <a name="con-condobs"></a>`CondObs` | `cond * obs * obs` | Branching observable `if p then a else b`. |

### <a name="type-cond"></a>`cond`

```sml
datatype cond =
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
```

Boolean stochastic event or barrier condition evaluated along a path.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-truecond"></a>`TrueCond` |  | Always true condition. |
| <a name="con-falsecond"></a>`FalseCond` |  | Always false condition. |
| <a name="con-notcond"></a>`NotCond` | `cond` | Logical negation. |
| <a name="con-andcond"></a>`AndCond` | `cond * cond` | Logical conjunction. |
| <a name="con-orcond"></a>`OrCond` | `cond * cond` | Logical disjunction. |
| <a name="con-defaultedby"></a>`DefaultedBy` | `{entityId : string, byDate : CivilDate.t}` | True iff `entityId` defaulted on or before `byDate`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-defaultedby.entityid"></a>`entityId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-defaultedby.bydate"></a>`byDate` | `CivilDate.t` |  |
| <a name="con-ltobs"></a>`LtObs` | `obs * obs` | Strict inequality `a < b`. |
| <a name="con-leobs"></a>`LeObs` | `obs * obs` | Non-strict inequality `a <= b`. |
| <a name="con-gtobs"></a>`GtObs` | `obs * obs` | Strict inequality `a > b`. |
| <a name="con-geobs"></a>`GeObs` | `obs * obs` | Non-strict inequality `a >= b`. |

### <a name="type-t"></a>`t`

```sml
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
```

Composable multi-currency derivative contract combinator AST.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-zero"></a>`Zero` |  | Worthless contract with no rights or obligations. |
| <a name="con-one"></a>`One` | `Money.currency` | Receive 1 unit of `currency` immediately upon acquisition. |
| <a name="con-give"></a>`Give` | `t` | Reverse all rights and obligations (`-c`). |
| <a name="con-scale"></a>`Scale` | `obs * t` | Acquire `c` scaled by observable [`obs`](#type-obs) evaluated at acquisition time. |
| <a name="con-and"></a>`And` | `t * t` | Acquire both `c1` and `c2`. |
| <a name="con-or"></a>`Or` | `t * t` | Holder chooses the higher-valued contract between `c1` and `c2`. |
| <a name="con-cond"></a>`Cond` | `cond * t * t` | Acquire `c1` if [`cond`](#type-cond) holds at acquisition time, otherwise `c2`. |
| <a name="con-when"></a>`When` | `obs_date * t` | Acquire `c` on `#1 obs_date`. |
| <a name="con-anytime"></a>`Anytime` | `{window : DateRange.t, exerciseDates : CivilDate.t vector, inner : t}` | Holder may acquire `inner` once on any date in `exerciseDates` inside `window` (Bermudan/American). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anytime.window"></a>`window` | `DateRange.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anytime.exercisedates"></a>`exerciseDates` | `CivilDate.t vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-anytime.inner"></a>`inner` | `t` |  |
| <a name="con-until"></a>`Until` | `cond * t` | Acquire `c` provided [`cond`](#type-cond) has not triggered; terminates (knocks out) once [`cond`](#type-cond) becomes true. |

### <a name="val-cashflow"></a>`cashflow`

```sml
val cashflow : CivilDate.t * Money.currency * real -> t
```

`cashflow (d, ccy, amt)` builds `When (AtDate d, Scale (Const amt, One ccy))`.

**Example** `horizon (cashflow (CivilDate.fromYmd {year = 2027, month = 6, day = 15}, Money.usd, 100.0)) = SOME (CivilDate.fromYmd {year = 2027, month = 6, day = 15})`

### <a name="val-allof"></a>`allOf`

```sml
val allOf : t list -> t
```

`allOf cs` combines a list of contracts with [`And`](#con-and) (returning [`Zero`](#con-zero) on `[]`).

### <a name="val-europeancall"></a>`europeanCall`

```sml
val europeanCall : {
  expiry : CivilDate.t,
  settlement : CivilDate.t,
  currency : Money.currency,
  notional : real,
  underlying : obs,
  strike : real
} -> t
```

`europeanCall spec` builds a standard European call payoff `max(underlying - strike, 0) * notional` settled on `#settlement spec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-europeancall.expiry"></a>`expiry` | `CivilDate.t` |  |
| <a name="fld-europeancall.settlement"></a>`settlement` | `CivilDate.t` |  |
| <a name="fld-europeancall.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-europeancall.notional"></a>`notional` | `real` |  |
| <a name="fld-europeancall.underlying"></a>`underlying` | `obs` |  |
| <a name="fld-europeancall.strike"></a>`strike` | `real` |  |

### <a name="val-europeanput"></a>`europeanPut`

```sml
val europeanPut : {
  expiry : CivilDate.t,
  settlement : CivilDate.t,
  currency : Money.currency,
  notional : real,
  underlying : obs,
  strike : real
} -> t
```

`europeanPut spec` builds a standard European put payoff `max(strike - underlying, 0) * notional` settled on `#settlement spec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-europeanput.expiry"></a>`expiry` | `CivilDate.t` |  |
| <a name="fld-europeanput.settlement"></a>`settlement` | `CivilDate.t` |  |
| <a name="fld-europeanput.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-europeanput.notional"></a>`notional` | `real` |  |
| <a name="fld-europeanput.underlying"></a>`underlying` | `obs` |  |
| <a name="fld-europeanput.strike"></a>`strike` | `real` |  |

### <a name="val-validate"></a>`validate`

```sml
val validate : t -> unit
```

`validate c` checks [`maxContractDepth`](#val-maxcontractdepth), [`maxContractNodes`](#val-maxcontractnodes), [`maxExerciseDates`](#val-maxexercisedates), and finiteness of all [`Const`](#con-const) scalars.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if any safety bound or invariant is violated.

### <a name="val-nodecount"></a>`nodeCount`

```sml
val nodeCount : t -> int
```

`nodeCount c` returns the total number of contract, observable, and condition AST nodes in `c`.

### <a name="val-depth"></a>`depth`

```sml
val depth : t -> int
```

`depth c` returns the maximum nesting depth of `c`.

### <a name="val-horizon"></a>`horizon`

```sml
val horizon : t -> CivilDate.t option
```

`horizon c` returns `SOME` of the latest observation, settlement, or exercise date in `c`, or `NONE` if `c` has no dated obligations.

### <a name="val-eventdates"></a>`eventDates`

```sml
val eventDates : t -> CivilDate.t vector
```

`eventDates c` returns all distinct observation, fixing, settlement, and exercise dates in `c` in strict chronological order.

### <a name="val-currencies"></a>`currencies`

```sml
val currencies : t -> Money.currency list
```

`currencies c` returns all distinct [`Money.currency`](../sig/MONEY.md#type-currency) values referenced by `c` in canonical order.

### <a name="val-dependencies"></a>`dependencies`

```sml
val dependencies : t -> Money.market_id_set
```

`dependencies c` statically extracts the complete [`Money.market_id_set`](../sig/MONEY.md#type-market_id_set) read by `c` for incremental pricing invalidation.

### <a name="val-simplify"></a>`simplify`

```sml
val simplify : t -> t
```

`simplify c` performs semantics-preserving algebraic simplification (`Give (Give c) = c`, `And (Zero, c) = c`, `Scale (Const 0.0, c) = Zero`, constant folding).

**Example** `(case simplify (Give (Give (One Money.usd))) of One c => c = Money.usd | _ => false)`

### <a name="val-advance"></a>`advance`

```sml
val advance : {
  fromDate : CivilDate.t,
  toDate : CivilDate.t,
  evalObsAt : CivilDate.t * obs -> real,
  evalCondAt : CivilDate.t * cond -> bool,
  chooseOr : CivilDate.t * t * t -> bool
} -> t -> Money.bag * t
```

`advance env c` performs one Bahr-Berthold-Elsman horizon step across `(fromDate, toDate]`, returning `(realizedCashflows, simplifiedResidualContract)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-advance.fromdate"></a>`fromDate` | `CivilDate.t` |  |
| <a name="fld-advance.todate"></a>`toDate` | `CivilDate.t` |  |
| <a name="fld-advance.evalobsat"></a>`evalObsAt` | `CivilDate.t * obs -> real` |  |
| <a name="fld-advance.evalcondat"></a>`evalCondAt` | `CivilDate.t * cond -> bool` |  |
| <a name="fld-advance.chooseor"></a>`chooseOr` | `CivilDate.t * t * t -> bool` |  |

---

<sub>Generated by runedoc from lib/finance/contract\_sig.sml; do not edit.</sub>
