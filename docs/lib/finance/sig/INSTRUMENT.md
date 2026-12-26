# signature INSTRUMENT

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **INSTRUMENT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/finance/instrument\_sig.sml](../../../../lib/finance/instrument_sig.sml) |

## Synopsis

```sml
signature INSTRUMENT
structure Instrument :> INSTRUMENT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Instrument`](../str/Instrument.md) |  | [lib/finance/instrument.sml](../../../../lib/finance/instrument.sml) |

Strongly typed canonical financial instruments across Cash, FX, Equity,
Fixed Income, Interest Rate Derivatives, Credit Default Swaps, and bespoke
[`CustomContract`](#con-customcontract) payoffs, with lossless lowering to [`Contract.t`](../sig/CONTRACT.md#type-t), directed
[`trade`](#type-trade) perspective, and [`portfolio`](#type-portfolio) containers.

**Equivalents** QuantLib [`Instrument`](../str/Instrument.md) / `Swap` / `VanillaOption`; OpenGamma Strata `Trade` / `Product`.

## Interface

<pre>
signature INSTRUMENT =
sig
  datatype <a href="#type-call_put">call_put</a> =
      <a href="#con-call">Call</a>
    | <a href="#con-put">Put</a>
  datatype <a href="#type-pay_receive">pay_receive</a> =
      <a href="#con-payfixed">PayFixed</a>
    | <a href="#con-receivefixed">ReceiveFixed</a>
  datatype <a href="#type-protection_side">protection_side</a> =
      <a href="#con-protectionbuyer">ProtectionBuyer</a>
    | <a href="#con-protectionseller">ProtectionSeller</a>
  datatype <a href="#type-exercise_style">exercise_style</a> =
      <a href="#con-europeanexercise">EuropeanExercise</a>
    | <a href="#con-bermudanexercise">BermudanExercise</a> of CivilDate.t vector
    | <a href="#con-americanexercise">AmericanExercise</a> of {<a href="#fld-americanexercise.gridsteps">gridSteps</a> : int}
  datatype <a href="#type-barrier_kind">barrier_kind</a> =
      <a href="#con-upandout">UpAndOut</a>
    | <a href="#con-downandout">DownAndOut</a>
    | <a href="#con-upandin">UpAndIn</a>
    | <a href="#con-downandin">DownAndIn</a>
    | <a href="#con-doubleknockout">DoubleKnockOut</a> of real
  type <a href="#type-barrier_spec">barrier_spec</a> = {
    <a href="#fld-barrier_spec.kind">kind</a> : barrier_kind,
    <a href="#fld-barrier_spec.level">level</a> : real,
    <a href="#fld-barrier_spec.rebate">rebate</a> : real,
    <a href="#fld-barrier_spec.observationdates">observationDates</a> : CivilDate.t vector option
  }
  datatype <a href="#type-asian_kind">asian_kind</a> =
      <a href="#con-arithmeticaverage">ArithmeticAverage</a>
    | <a href="#con-geometricaverage">GeometricAverage</a>
  datatype <a href="#type-basket_payoff">basket_payoff</a> =
      <a href="#con-weightedsumbasket">WeightedSumBasket</a> of real vector
    | <a href="#con-bestofbasket">BestOfBasket</a> of real vector
    | <a href="#con-worstofbasket">WorstOfBasket</a> of real vector
    | <a href="#con-outperformancebasket">OutperformanceBasket</a> of real * real
  datatype <a href="#type-bond_coupon">bond_coupon</a> =
      <a href="#con-zerocouponbond">ZeroCouponBond</a>
    | <a href="#con-fixedcouponbond">FixedCouponBond</a> of {
        <a href="#fld-fixedcouponbond.couponrate">couponRate</a> : real,
        <a href="#fld-fixedcouponbond.schedule">schedule</a> : BusinessCalendar.schedule_spec,
        <a href="#fld-fixedcouponbond.daycount">dayCount</a> : BusinessCalendar.day_count
      }
    | <a href="#con-floatingratebond">FloatingRateBond</a> of {
        <a href="#fld-floatingratebond.indexcurveid">indexCurveId</a> : string,
        <a href="#fld-floatingratebond.indexname">indexName</a> : string,
        <a href="#fld-floatingratebond.spreadbps">spreadBps</a> : real,
        <a href="#fld-floatingratebond.schedule">schedule</a> : BusinessCalendar.schedule_spec,
        <a href="#fld-floatingratebond.daycount">dayCount</a> : BusinessCalendar.day_count
      }
  datatype <a href="#type-cap_floor_kind">cap_floor_kind</a> =
      <a href="#con-cap">Cap</a>
    | <a href="#con-floor">Floor</a>
  type <a href="#type-swaption_swap">swaption_swap</a> = {
    <a href="#fld-swaption_swap.currency">currency</a> : Money.currency,
    <a href="#fld-swaption_swap.notional">notional</a> : real,
    <a href="#fld-swaption_swap.strikerate">strikeRate</a> : real,
    <a href="#fld-swaption_swap.fixedschedule">fixedSchedule</a> : BusinessCalendar.schedule_spec,
    <a href="#fld-swaption_swap.fixeddaycount">fixedDayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-swaption_swap.floatschedule">floatSchedule</a> : BusinessCalendar.schedule_spec,
    <a href="#fld-swaption_swap.floatdaycount">floatDayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-swaption_swap.discountcurveid">discountCurveId</a> : string,
    <a href="#fld-swaption_swap.projectioncurveid">projectionCurveId</a> : string
  }
  datatype <a href="#type-t">t</a> =
      <a href="#con-cash">Cash</a> of {
        <a href="#fld-cash.currency">currency</a> : Money.currency,
        <a href="#fld-cash.amount">amount</a> : real,
        <a href="#fld-cash.settlementdate">settlementDate</a> : CivilDate.t
      }
    | <a href="#con-fxforward">FxForward</a> of {
        <a href="#fld-fxforward.baseccy">baseCcy</a> : Money.currency,
        <a href="#fld-fxforward.quoteccy">quoteCcy</a> : Money.currency,
        <a href="#fld-fxforward.notionalbase">notionalBase</a> : real,
        <a href="#fld-fxforward.strike">strike</a> : real,
        <a href="#fld-fxforward.deliverydate">deliveryDate</a> : CivilDate.t,
        <a href="#fld-fxforward.settlementccy">settlementCcy</a> : Money.currency option
      }
    | <a href="#con-fxswap">FxSwap</a> of {
        <a href="#fld-fxswap.baseccy">baseCcy</a> : Money.currency,
        <a href="#fld-fxswap.quoteccy">quoteCcy</a> : Money.currency,
        <a href="#fld-fxswap.notionalbase">notionalBase</a> : real,
        <a href="#fld-fxswap.neardate">nearDate</a> : CivilDate.t,
        <a href="#fld-fxswap.nearrate">nearRate</a> : real,
        <a href="#fld-fxswap.fardate">farDate</a> : CivilDate.t,
        <a href="#fld-fxswap.farrate">farRate</a> : real
      }
    | <a href="#con-fxoption">FxOption</a> of {
        <a href="#fld-fxoption.baseccy">baseCcy</a> : Money.currency,
        <a href="#fld-fxoption.quoteccy">quoteCcy</a> : Money.currency,
        <a href="#fld-fxoption.volsurfaceid">volSurfaceId</a> : string,
        <a href="#fld-fxoption.optionkind">optionKind</a> : call_put,
        <a href="#fld-fxoption.exercise">exercise</a> : exercise_style,
        <a href="#fld-fxoption.barrier">barrier</a> : barrier_spec option,
        <a href="#fld-fxoption.notionalbase">notionalBase</a> : real,
        <a href="#fld-fxoption.strike">strike</a> : real,
        <a href="#fld-fxoption.expirydate">expiryDate</a> : CivilDate.t,
        <a href="#fld-fxoption.deliverydate">deliveryDate</a> : CivilDate.t
      }
    | <a href="#con-equityspot">EquitySpot</a> of {
        <a href="#fld-equityspot.ticker">ticker</a> : string,
        <a href="#fld-equityspot.shares">shares</a> : real
      }
    | <a href="#con-equityoption">EquityOption</a> of {
        <a href="#fld-equityoption.ticker">ticker</a> : string,
        <a href="#fld-equityoption.optionkind">optionKind</a> : call_put,
        <a href="#fld-equityoption.exercise">exercise</a> : exercise_style,
        <a href="#fld-equityoption.barrier">barrier</a> : barrier_spec option,
        <a href="#fld-equityoption.asian">asian</a> : (asian_kind * CivilDate.t vector) option,
        <a href="#fld-equityoption.contracts">contracts</a> : real,
        <a href="#fld-equityoption.strike">strike</a> : real,
        <a href="#fld-equityoption.expirydate">expiryDate</a> : CivilDate.t,
        <a href="#fld-equityoption.settlementdate">settlementDate</a> : CivilDate.t
      }
    | <a href="#con-equitybasketoption">EquityBasketOption</a> of {
        <a href="#fld-equitybasketoption.tickers">tickers</a> : string vector,
        <a href="#fld-equitybasketoption.payoff">payoff</a> : basket_payoff,
        <a href="#fld-equitybasketoption.optionkind">optionKind</a> : call_put,
        <a href="#fld-equitybasketoption.exercise">exercise</a> : exercise_style,
        <a href="#fld-equitybasketoption.currency">currency</a> : Money.currency,
        <a href="#fld-equitybasketoption.notional">notional</a> : real,
        <a href="#fld-equitybasketoption.strike">strike</a> : real,
        <a href="#fld-equitybasketoption.expirydate">expiryDate</a> : CivilDate.t,
        <a href="#fld-equitybasketoption.settlementdate">settlementDate</a> : CivilDate.t
      }
    | <a href="#con-bond">Bond</a> of {
        <a href="#fld-bond.currency">currency</a> : Money.currency,
        <a href="#fld-bond.notional">notional</a> : real,
        <a href="#fld-bond.issuedate">issueDate</a> : CivilDate.t,
        <a href="#fld-bond.maturitydate">maturityDate</a> : CivilDate.t,
        <a href="#fld-bond.discountcurveid">discountCurveId</a> : string,
        <a href="#fld-bond.issuerentityid">issuerEntityId</a> : string option,
        <a href="#fld-bond.coupon">coupon</a> : bond_coupon
      }
    | <a href="#con-interestrateswap">InterestRateSwap</a> of {
        <a href="#fld-interestrateswap.currency">currency</a> : Money.currency,
        <a href="#fld-interestrateswap.side">side</a> : pay_receive,
        <a href="#fld-interestrateswap.notional">notional</a> : real,
        <a href="#fld-interestrateswap.notionalschedule">notionalSchedule</a> : (CivilDate.t * real) list option,
        <a href="#fld-interestrateswap.fixedrate">fixedRate</a> : real,
        <a href="#fld-interestrateswap.fixedschedule">fixedSchedule</a> : BusinessCalendar.schedule_spec,
        <a href="#fld-interestrateswap.fixeddaycount">fixedDayCount</a> : BusinessCalendar.day_count,
        <a href="#fld-interestrateswap.floatschedule">floatSchedule</a> : BusinessCalendar.schedule_spec,
        <a href="#fld-interestrateswap.floatdaycount">floatDayCount</a> : BusinessCalendar.day_count,
        <a href="#fld-interestrateswap.discountcurveid">discountCurveId</a> : string,
        <a href="#fld-interestrateswap.projectioncurveid">projectionCurveId</a> : string,
        <a href="#fld-interestrateswap.fixingindexid">fixingIndexId</a> : string,
        <a href="#fld-interestrateswap.floatspreadbps">floatSpreadBps</a> : real
      }
    | <a href="#con-swaption">Swaption</a> of {
        <a href="#fld-swaption.optionside">optionSide</a> : pay_receive,
        <a href="#fld-swaption.expirydate">expiryDate</a> : CivilDate.t,
        <a href="#fld-swaption.volsurfaceid">volSurfaceId</a> : string,
        <a href="#fld-swaption.volquotetype">volQuoteType</a> : VolSurface.vol_quote_type,
        <a href="#fld-swaption.underlyingswap">underlyingSwap</a> : swaption_swap
      }
    | <a href="#con-capfloor">CapFloor</a> of {
        <a href="#fld-capfloor.currency">currency</a> : Money.currency,
        <a href="#fld-capfloor.kind">kind</a> : cap_floor_kind,
        <a href="#fld-capfloor.notional">notional</a> : real,
        <a href="#fld-capfloor.strikerate">strikeRate</a> : real,
        <a href="#fld-capfloor.schedule">schedule</a> : BusinessCalendar.schedule_spec,
        <a href="#fld-capfloor.daycount">dayCount</a> : BusinessCalendar.day_count,
        <a href="#fld-capfloor.discountcurveid">discountCurveId</a> : string,
        <a href="#fld-capfloor.projectioncurveid">projectionCurveId</a> : string,
        <a href="#fld-capfloor.volsurfaceid">volSurfaceId</a> : string,
        <a href="#fld-capfloor.volquotetype">volQuoteType</a> : VolSurface.vol_quote_type,
        <a href="#fld-capfloor.fixingindexid">fixingIndexId</a> : string
      }
    | <a href="#con-creditdefaultswap">CreditDefaultSwap</a> of {
        <a href="#fld-creditdefaultswap.referenceentityid">referenceEntityId</a> : string,
        <a href="#fld-creditdefaultswap.currency">currency</a> : Money.currency,
        <a href="#fld-creditdefaultswap.side">side</a> : protection_side,
        <a href="#fld-creditdefaultswap.notional">notional</a> : real,
        <a href="#fld-creditdefaultswap.runningcouponbps">runningCouponBps</a> : real,
        <a href="#fld-creditdefaultswap.schedule">schedule</a> : BusinessCalendar.schedule_spec,
        <a href="#fld-creditdefaultswap.daycount">dayCount</a> : BusinessCalendar.day_count,
        <a href="#fld-creditdefaultswap.discountcurveid">discountCurveId</a> : string,
        <a href="#fld-creditdefaultswap.upfrontamount">upfrontAmount</a> : real,
        <a href="#fld-creditdefaultswap.upfrontdate">upfrontDate</a> : CivilDate.t option,
        <a href="#fld-creditdefaultswap.accruedondefault">accruedOnDefault</a> : bool
      }
    | <a href="#con-customcontract">CustomContract</a> of {
        <a href="#fld-customcontract.label">label</a> : string,
        <a href="#fld-customcontract.productclass">productClass</a> : Legal.product_class,
        <a href="#fld-customcontract.reportingccy">reportingCcy</a> : Money.currency,
        <a href="#fld-customcontract.contract">contract</a> : Contract.t
      }
  type <a href="#type-trade">trade</a> = {
    <a href="#fld-trade.id">id</a> : string,
    <a href="#fld-trade.instrument">instrument</a> : t,
    <a href="#fld-trade.ourparty">ourParty</a> : Legal.party_id,
    <a href="#fld-trade.counterparty">counterparty</a> : Legal.party_id,
    <a href="#fld-trade.tradedate">tradeDate</a> : CivilDate.t,
    <a href="#fld-trade.masteragreementid">masterAgreementId</a> : string option,
    <a href="#fld-trade.csaid">csaId</a> : string option,
    <a href="#fld-trade.book">book</a> : string option
  }
  type <a href="#type-portfolio">portfolio</a> = {
    <a href="#fld-portfolio.id">id</a> : string,
    <a href="#fld-portfolio.ourparty">ourParty</a> : Legal.party_id,
    <a href="#fld-portfolio.reportingcurrency">reportingCurrency</a> : Money.currency,
    <a href="#fld-portfolio.trades">trades</a> : trade vector
  }
  val <a href="#val-maxportfoliotrades">maxPortfolioTrades</a> : int
  val <a href="#val-productclass">productClass</a> : t -&gt; Legal.product_class
  val <a href="#val-maturity">maturity</a> : t -&gt; CivilDate.t
  val <a href="#val-currencies">currencies</a> : Market.t * t -&gt; Money.currency list
  val <a href="#val-dependencies">dependencies</a> : Market.t * t -&gt; Money.market_id_set
  val <a href="#val-tocontract">toContract</a> : {
    <a href="#fld-tocontract.asof">asOf</a> : CivilDate.t,
    <a href="#fld-tocontract.market">market</a> : Market.t,
    <a href="#fld-tocontract.fixings">fixings</a> : Market.fixings
  } -&gt; t -&gt; Contract.t
  val <a href="#val-validateportfolio">validatePortfolio</a> : portfolio -&gt; unit
  val <a href="#val-tolegalrefs">toLegalRefs</a> : portfolio -&gt; Legal.trade_ref list
end
</pre>

### <a name="type-call_put"></a>`call_put`

```sml
datatype call_put =
    Call
  | Put
```

Option payoff parity (call vs. put).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-call"></a>`Call` |  | Right to buy at strike `max(S - K, 0)`. |
| <a name="con-put"></a>`Put` |  | Right to sell at strike `max(K - S, 0)`. |

### <a name="type-pay_receive"></a>`pay_receive`

```sml
datatype pay_receive =
    PayFixed
  | ReceiveFixed
```

Interest-rate swap fixed-leg direction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-payfixed"></a>`PayFixed` |  | Pay fixed coupon, receive floating index. |
| <a name="con-receivefixed"></a>`ReceiveFixed` |  | Receive fixed coupon, pay floating index. |

### <a name="type-protection_side"></a>`protection_side`

```sml
datatype protection_side =
    ProtectionBuyer
  | ProtectionSeller
```

Credit Default Swap protection direction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-protectionbuyer"></a>`ProtectionBuyer` |  | Pay running spread, receive `(1 - R) * notional` upon credit event. |
| <a name="con-protectionseller"></a>`ProtectionSeller` |  | Receive running spread, pay `(1 - R) * notional` upon credit event. |

### <a name="type-exercise_style"></a>`exercise_style`

```sml
datatype exercise_style =
    EuropeanExercise
  | BermudanExercise of CivilDate.t vector
  | AmericanExercise of {gridSteps : int}
```

Option exercise schedule style.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-europeanexercise"></a>`EuropeanExercise` |  | Exercise permitted only at `expiryDate`. |
| <a name="con-bermudanexercise"></a>`BermudanExercise` | `CivilDate.t vector` | Exercise permitted on the listed chronological dates. |
| <a name="con-americanexercise"></a>`AmericanExercise` | `{gridSteps : int}` | Continuous exercise discretized on `gridSteps` dates for PDE/MC. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-americanexercise.gridsteps"></a>`gridSteps` | `int` |  |

### <a name="type-barrier_kind"></a>`barrier_kind`

```sml
datatype barrier_kind =
    UpAndOut
  | DownAndOut
  | UpAndIn
  | DownAndIn
  | DoubleKnockOut of real
```

Single or double barrier monitoring type.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-upandout"></a>`UpAndOut` |  | Knocks out if underlying reaches or exceeds `level`. |
| <a name="con-downandout"></a>`DownAndOut` |  | Knocks out if underlying reaches or falls below `level`. |
| <a name="con-upandin"></a>`UpAndIn` |  | Activates if underlying reaches or exceeds `level`. |
| <a name="con-downandin"></a>`DownAndIn` |  | Activates if underlying reaches or falls below `level`. |
| <a name="con-doubleknockout"></a>`DoubleKnockOut` | `real` | Knocks out if underlying exits `(level, upperLevel)`. |

### <a name="type-barrier_spec"></a>`barrier_spec`

```sml
type barrier_spec = {
  kind : barrier_kind,
  level : real,
  rebate : real,
  observationDates : CivilDate.t vector option
}
```

Barrier monitoring specification (`observationDates = NONE` implies continuous / PDE monitoring).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-barrier_spec.kind"></a>`kind` | `barrier_kind` |  |
| <a name="fld-barrier_spec.level"></a>`level` | `real` |  |
| <a name="fld-barrier_spec.rebate"></a>`rebate` | `real` |  |
| <a name="fld-barrier_spec.observationdates"></a>`observationDates` | `CivilDate.t vector option` |  |

### <a name="type-asian_kind"></a>`asian_kind`

```sml
datatype asian_kind =
    ArithmeticAverage
  | GeometricAverage
```

Asian option averaging convention.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-arithmeticaverage"></a>`ArithmeticAverage` |  | Arithmetic mean of underlying fixings across observation dates. |
| <a name="con-geometricaverage"></a>`GeometricAverage` |  | Geometric mean of underlying fixings across observation dates. |

### <a name="type-basket_payoff"></a>`basket_payoff`

```sml
datatype basket_payoff =
    WeightedSumBasket of real vector
  | BestOfBasket of real vector
  | WorstOfBasket of real vector
  | OutperformanceBasket of real * real
```

Multi-underlying equity basket aggregation function.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-weightedsumbasket"></a>`WeightedSumBasket` | `real vector` | Weighted sum `sum_i w_i * S_i(T)`. |
| <a name="con-bestofbasket"></a>`BestOfBasket` | `real vector` | Maximum normalized performance `max_i (S_i(T) / ref_i)`. |
| <a name="con-worstofbasket"></a>`WorstOfBasket` | `real vector` | Minimum normalized performance `min_i (S_i(T) / ref_i)`. |
| <a name="con-outperformancebasket"></a>`OutperformanceBasket` | `real * real` | Spread `w1 * S_1(T) - w2 * S_2(T)`. |

### <a name="type-bond_coupon"></a>`bond_coupon`

```sml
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
```

Bond coupon leg structure.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-zerocouponbond"></a>`ZeroCouponBond` |  | Single principal redemption at maturity with zero interim coupons. |
| <a name="con-fixedcouponbond"></a>`FixedCouponBond` | `{ couponRate : real, schedule : BusinessCalendar.schedule_spec, dayCount : BusinessCalendar.day_count }` | Fixed-rate coupon bond over `schedule`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixedcouponbond.couponrate"></a>`couponRate` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixedcouponbond.schedule"></a>`schedule` | `BusinessCalendar.schedule_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fixedcouponbond.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="con-floatingratebond"></a>`FloatingRateBond` | `{ indexCurveId : string, indexName : string, spreadBps : real, schedule : BusinessCalendar.schedule_spec, dayCount : BusinessCalendar.day_count }` | Floating-rate note projecting off `indexCurveId` plus `spreadBps`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-floatingratebond.indexcurveid"></a>`indexCurveId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-floatingratebond.indexname"></a>`indexName` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-floatingratebond.spreadbps"></a>`spreadBps` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-floatingratebond.schedule"></a>`schedule` | `BusinessCalendar.schedule_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-floatingratebond.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |

### <a name="type-cap_floor_kind"></a>`cap_floor_kind`

```sml
datatype cap_floor_kind =
    Cap
  | Floor
```

Interest-rate caplet / floorlet polarity.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cap"></a>`Cap` |  | Sequence of caplets paying `max(L - K, 0)`. |
| <a name="con-floor"></a>`Floor` |  | Sequence of floorlets paying `max(K - L, 0)`. |

### <a name="type-swaption_swap"></a>`swaption_swap`

```sml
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
```

Underlying fixed-vs-floating swap parameters for a European [`Swaption`](#con-swaption).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-swaption_swap.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-swaption_swap.notional"></a>`notional` | `real` |  |
| <a name="fld-swaption_swap.strikerate"></a>`strikeRate` | `real` |  |
| <a name="fld-swaption_swap.fixedschedule"></a>`fixedSchedule` | `BusinessCalendar.schedule_spec` |  |
| <a name="fld-swaption_swap.fixeddaycount"></a>`fixedDayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-swaption_swap.floatschedule"></a>`floatSchedule` | `BusinessCalendar.schedule_spec` |  |
| <a name="fld-swaption_swap.floatdaycount"></a>`floatDayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-swaption_swap.discountcurveid"></a>`discountCurveId` | `string` |  |
| <a name="fld-swaption_swap.projectioncurveid"></a>`projectionCurveId` | `string` |  |

### <a name="type-t"></a>`t`

```sml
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
```

Canonical financial instrument sum type across all initial asset classes plus arbitrary [`CustomContract`](#con-customcontract).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cash"></a>`Cash` | `{ currency : Money.currency, amount : real, settlementDate : CivilDate.t }` | Spot or future-dated single-currency cashflow. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cash.currency"></a>`currency` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cash.amount"></a>`amount` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-cash.settlementdate"></a>`settlementDate` | `CivilDate.t` |  |
| <a name="con-fxforward"></a>`FxForward` | `{ baseCcy : Money.currency, quoteCcy : Money.currency, notionalBase : real, strike : real, deliveryDate : CivilDate.t, settlementCcy : Money.currency option }` | Deliverable FX forward (`settlementCcy = NONE`) or cash-settled NDF (`SOME ccy`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxforward.baseccy"></a>`baseCcy` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxforward.quoteccy"></a>`quoteCcy` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxforward.notionalbase"></a>`notionalBase` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxforward.strike"></a>`strike` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxforward.deliverydate"></a>`deliveryDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxforward.settlementccy"></a>`settlementCcy` | `Money.currency option` |  |
| <a name="con-fxswap"></a>`FxSwap` | `{ baseCcy : Money.currency, quoteCcy : Money.currency, notionalBase : real, nearDate : CivilDate.t, nearRate : real, farDate : CivilDate.t, farRate : real }` | Simultaneous near-leg and opposite far-leg FX exchange. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxswap.baseccy"></a>`baseCcy` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxswap.quoteccy"></a>`quoteCcy` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxswap.notionalbase"></a>`notionalBase` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxswap.neardate"></a>`nearDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxswap.nearrate"></a>`nearRate` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxswap.fardate"></a>`farDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxswap.farrate"></a>`farRate` | `real` |  |
| <a name="con-fxoption"></a>`FxOption` | `{ baseCcy : Money.currency, quoteCcy : Money.currency, volSurfaceId : string, optionKind : call_put, exercise : exercise_style, barrier : barrier_spec option, notionalBase : real, strike : real, expiryDate : CivilDate.t, deliveryDate : CivilDate.t }` | Vanilla, American/Bermudan, or Barrier FX option on `baseCcy/quoteCcy`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxoption.baseccy"></a>`baseCcy` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxoption.quoteccy"></a>`quoteCcy` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxoption.volsurfaceid"></a>`volSurfaceId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxoption.optionkind"></a>`optionKind` | `call_put` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxoption.exercise"></a>`exercise` | `exercise_style` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxoption.barrier"></a>`barrier` | `barrier_spec option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxoption.notionalbase"></a>`notionalBase` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxoption.strike"></a>`strike` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxoption.expirydate"></a>`expiryDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxoption.deliverydate"></a>`deliveryDate` | `CivilDate.t` |  |
| <a name="con-equityspot"></a>`EquitySpot` | `{ ticker : string, shares : real }` | Funded equity share position (`shares` positive = long, negative = short). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityspot.ticker"></a>`ticker` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityspot.shares"></a>`shares` | `real` |  |
| <a name="con-equityoption"></a>`EquityOption` | `{ ticker : string, optionKind : call_put, exercise : exercise_style, barrier : barrier_spec option, asian : (asian_kind * CivilDate.t vector) option, contracts : real, strike : real, expiryDate : CivilDate.t, settlementDate : CivilDate.t }` | Single-name equity European, American, Bermudan, Asian, or Barrier option. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityoption.ticker"></a>`ticker` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityoption.optionkind"></a>`optionKind` | `call_put` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityoption.exercise"></a>`exercise` | `exercise_style` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityoption.barrier"></a>`barrier` | `barrier_spec option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityoption.asian"></a>`asian` | `(asian_kind * CivilDate.t vector) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityoption.contracts"></a>`contracts` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityoption.strike"></a>`strike` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityoption.expirydate"></a>`expiryDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityoption.settlementdate"></a>`settlementDate` | `CivilDate.t` |  |
| <a name="con-equitybasketoption"></a>`EquityBasketOption` | `{ tickers : string vector, payoff : basket_payoff, optionKind : call_put, exercise : exercise_style, currency : Money.currency, notional : real, strike : real, expiryDate : CivilDate.t, settlementDate : CivilDate.t }` | Multi-asset correlated equity basket / rainbow option. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equitybasketoption.tickers"></a>`tickers` | `string vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equitybasketoption.payoff"></a>`payoff` | `basket_payoff` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equitybasketoption.optionkind"></a>`optionKind` | `call_put` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equitybasketoption.exercise"></a>`exercise` | `exercise_style` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equitybasketoption.currency"></a>`currency` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equitybasketoption.notional"></a>`notional` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equitybasketoption.strike"></a>`strike` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equitybasketoption.expirydate"></a>`expiryDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equitybasketoption.settlementdate"></a>`settlementDate` | `CivilDate.t` |  |
| <a name="con-bond"></a>`Bond` | `{ currency : Money.currency, notional : real, issueDate : CivilDate.t, maturityDate : CivilDate.t, discountCurveId : string, issuerEntityId : string option, coupon : bond_coupon }` | Risk-free (`issuerEntityId = NONE`) or risky defaultable zero, fixed, or floating bond. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bond.currency"></a>`currency` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bond.notional"></a>`notional` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bond.issuedate"></a>`issueDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bond.maturitydate"></a>`maturityDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bond.discountcurveid"></a>`discountCurveId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bond.issuerentityid"></a>`issuerEntityId` | `string option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bond.coupon"></a>`coupon` | `bond_coupon` |  |
| <a name="con-interestrateswap"></a>`InterestRateSwap` | `{ currency : Money.currency, side : pay_receive, notional : real, notionalSchedule : (CivilDate.t * real) list option, fixedRate : real, fixedSchedule : BusinessCalendar.schedule_spec, fixedDayCount : BusinessCalendar.day_count, floatSchedule : BusinessCalendar.schedule_spec, floatDayCount : BusinessCalendar.day_count, discountCurveId : string, projectionCurveId : string, fixingIndexId : string, floatSpreadBps : real }` | Multi-curve fixed-vs-floating IRS / OIS with optional amortizing notional schedule. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.currency"></a>`currency` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.side"></a>`side` | `pay_receive` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.notional"></a>`notional` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.notionalschedule"></a>`notionalSchedule` | `(CivilDate.t * real) list option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.fixedrate"></a>`fixedRate` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.fixedschedule"></a>`fixedSchedule` | `BusinessCalendar.schedule_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.fixeddaycount"></a>`fixedDayCount` | `BusinessCalendar.day_count` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.floatschedule"></a>`floatSchedule` | `BusinessCalendar.schedule_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.floatdaycount"></a>`floatDayCount` | `BusinessCalendar.day_count` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.discountcurveid"></a>`discountCurveId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.projectioncurveid"></a>`projectionCurveId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.fixingindexid"></a>`fixingIndexId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-interestrateswap.floatspreadbps"></a>`floatSpreadBps` | `real` |  |
| <a name="con-swaption"></a>`Swaption` | `{ optionSide : pay_receive, expiryDate : CivilDate.t, volSurfaceId : string, volQuoteType : VolSurface.vol_quote_type, underlyingSwap : swaption_swap }` | European payer or receiver swaption calibrated against an IR volatility surface. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-swaption.optionside"></a>`optionSide` | `pay_receive` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-swaption.expirydate"></a>`expiryDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-swaption.volsurfaceid"></a>`volSurfaceId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-swaption.volquotetype"></a>`volQuoteType` | `VolSurface.vol_quote_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-swaption.underlyingswap"></a>`underlyingSwap` | `swaption_swap` |  |
| <a name="con-capfloor"></a>`CapFloor` | `{ currency : Money.currency, kind : cap_floor_kind, notional : real, strikeRate : real, schedule : BusinessCalendar.schedule_spec, dayCount : BusinessCalendar.day_count, discountCurveId : string, projectionCurveId : string, volSurfaceId : string, volQuoteType : VolSurface.vol_quote_type, fixingIndexId : string }` | Strip of interest-rate caplets or floorlets. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.currency"></a>`currency` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.kind"></a>`kind` | `cap_floor_kind` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.notional"></a>`notional` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.strikerate"></a>`strikeRate` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.schedule"></a>`schedule` | `BusinessCalendar.schedule_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.discountcurveid"></a>`discountCurveId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.projectioncurveid"></a>`projectionCurveId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.volsurfaceid"></a>`volSurfaceId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.volquotetype"></a>`volQuoteType` | `VolSurface.vol_quote_type` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-capfloor.fixingindexid"></a>`fixingIndexId` | `string` |  |
| <a name="con-creditdefaultswap"></a>`CreditDefaultSwap` | `{ referenceEntityId : string, currency : Money.currency, side : protection_side, notional : real, runningCouponBps : real, schedule : BusinessCalendar.schedule_spec, dayCount : BusinessCalendar.day_count, discountCurveId : string, upfrontAmount : real, upfrontDate : CivilDate.t option, accruedOnDefault : bool }` | ISDA standard single-name Credit Default Swap. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.referenceentityid"></a>`referenceEntityId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.currency"></a>`currency` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.side"></a>`side` | `protection_side` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.notional"></a>`notional` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.runningcouponbps"></a>`runningCouponBps` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.schedule"></a>`schedule` | `BusinessCalendar.schedule_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.discountcurveid"></a>`discountCurveId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.upfrontamount"></a>`upfrontAmount` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.upfrontdate"></a>`upfrontDate` | `CivilDate.t option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditdefaultswap.accruedondefault"></a>`accruedOnDefault` | `bool` |  |
| <a name="con-customcontract"></a>`CustomContract` | `{ label : string, productClass : Legal.product_class, reportingCcy : Money.currency, contract : Contract.t }` | Arbitrary bespoke derivative expressed directly in [`Contract.t`](../sig/CONTRACT.md#type-t). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customcontract.label"></a>`label` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customcontract.productclass"></a>`productClass` | `Legal.product_class` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customcontract.reportingccy"></a>`reportingCcy` | `Money.currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-customcontract.contract"></a>`contract` | `Contract.t` |  |

### <a name="type-trade"></a>`trade`

```sml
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
```

Directed financial trade binding an instrument to `ourParty` (reporting institution) and external `counterparty`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trade.id"></a>`id` | `string` |  |
| <a name="fld-trade.instrument"></a>`instrument` | `t` |  |
| <a name="fld-trade.ourparty"></a>`ourParty` | `Legal.party_id` |  |
| <a name="fld-trade.counterparty"></a>`counterparty` | `Legal.party_id` |  |
| <a name="fld-trade.tradedate"></a>`tradeDate` | `CivilDate.t` |  |
| <a name="fld-trade.masteragreementid"></a>`masterAgreementId` | `string option` |  |
| <a name="fld-trade.csaid"></a>`csaId` | `string option` |  |
| <a name="fld-trade.book"></a>`book` | `string option` |  |

### <a name="type-portfolio"></a>`portfolio`

```sml
type portfolio = {
  id : string,
  ourParty : Legal.party_id,
  reportingCurrency : Money.currency,
  trades : trade vector
}
```

Named collection of trades valued under a shared reporting perspective and reporting currency.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-portfolio.id"></a>`id` | `string` |  |
| <a name="fld-portfolio.ourparty"></a>`ourParty` | `Legal.party_id` |  |
| <a name="fld-portfolio.reportingcurrency"></a>`reportingCurrency` | `Money.currency` |  |
| <a name="fld-portfolio.trades"></a>`trades` | `trade vector` |  |

### <a name="val-maxportfoliotrades"></a>`maxPortfolioTrades`

```sml
val maxPortfolioTrades : int
```

Maximum trades permitted in a single portfolio validation call (`100000`).

### <a name="val-productclass"></a>`productClass`

```sml
val productClass : t -> Legal.product_class
```

`productClass inst` returns the legal/regulatory [`Legal.product_class`](../sig/LEGAL.md#type-product_class) of `inst`.

**Example** `productClass (Cash {currency = Money.usd, amount = 100.0, settlementDate = CivilDate.fromYmd {year = 2026, month = 6, day = 1}}) = Legal.CashProduct`

### <a name="val-maturity"></a>`maturity`

```sml
val maturity : t -> CivilDate.t
```

`maturity inst` returns the final cashflow, delivery, or exercise maturity date of `inst`.

### <a name="val-currencies"></a>`currencies`

```sml
val currencies : Market.t * t -> Money.currency list
```

`currencies (m, inst)` returns all distinct ISO currencies involved in `inst`.

### <a name="val-dependencies"></a>`dependencies`

```sml
val dependencies : Market.t * t -> Money.market_id_set
```

`dependencies (m, inst)` statically extracts all [`Money.market_id`](../sig/MONEY.md#type-market_id) dependencies of `inst` for incremental repricing.

### <a name="val-tocontract"></a>`toContract`

```sml
val toContract : {
  asOf : CivilDate.t,
  market : Market.t,
  fixings : Market.fixings
} -> t -> Contract.t
```

`toContract env inst` canonically lowers any [`Instrument.t`](#type-t) into an equivalent [`Contract.t`](../sig/CONTRACT.md#type-t) payoff representation.

Realized `#fixings env` are substituted for resets prior to `#asOf env`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if required historical fixings or schedules are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tocontract.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-tocontract.market"></a>`market` | `Market.t` |  |
| <a name="fld-tocontract.fixings"></a>`fixings` | `Market.fixings` |  |

### <a name="val-validateportfolio"></a>`validatePortfolio`

```sml
val validatePortfolio : portfolio -> unit
```

`validatePortfolio pf` checks unique trade IDs, consistent `ourParty`, [`maxPortfolioTrades`](#val-maxportfoliotrades), and valid underlying contracts.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if any portfolio invariant fails.

### <a name="val-tolegalrefs"></a>`toLegalRefs`

```sml
val toLegalRefs : portfolio -> Legal.trade_ref list
```

`toLegalRefs pf` extracts [`Legal.trade_ref`](../sig/LEGAL.md#type-trade_ref) descriptors for [`Legal.resolveNettingSets`](../sig/LEGAL.md#val-resolvenettingsets).

---

<sub>Generated by runedoc from lib/finance/instrument\_sig.sml; do not edit.</sub>
