# signature YIELD_CURVE

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **YIELD_CURVE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 27 of 27 entries documented |
| Tests | not listed |
| Source | [lib/finance/yield\_curve\_sig.sml](../../../../lib/finance/yield_curve_sig.sml) |

## Synopsis

```sml
signature YIELD_CURVE
structure YieldCurve :> YIELD_CURVE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`YieldCurve`](../str/YieldCurve.md) |  | [lib/finance/yield\_curve.sml](../../../../lib/finance/yield_curve.sml) |

Multi-curve interest-rate term structures: OIS/CSA discount curves, IBOR/RFR
tenor projection curves, FX-swap-implied cross-currency basis curves,
arbitrage-aware interpolation, and Brent sequential bootstrapping.

**Equivalents** QuantLib `YieldTermStructure` / `PiecewiseYieldCurve`; OpenGamma Strata `DiscountCurve`.

## Interface

<pre>
signature YIELD_CURVE =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-interp_kind">interp_kind</a> =
      <a href="#con-loglineardiscount">LogLinearDiscount</a>
    | <a href="#con-monotonepchipzero">MonotonePchipZero</a>
    | <a href="#con-logcubicdiscount">LogCubicDiscount</a>
  datatype <a href="#type-rate_compounding">rate_compounding</a> =
      <a href="#con-continuous">Continuous</a>
    | <a href="#con-simple">Simple</a>
    | <a href="#con-periodic">Periodic</a> of int
  datatype <a href="#type-rate_helper">rate_helper</a> =
      <a href="#con-deposithelper">DepositHelper</a> of {
        <a href="#fld-deposithelper.tenorlabel">tenorLabel</a> : string,
        <a href="#fld-deposithelper.startdate">startDate</a> : CivilDate.t,
        <a href="#fld-deposithelper.maturity">maturity</a> : CivilDate.t,
        <a href="#fld-deposithelper.rate">rate</a> : real,
        <a href="#fld-deposithelper.daycount">dayCount</a> : BusinessCalendar.day_count
      }
    | <a href="#con-frahelper">FraHelper</a> of {
        <a href="#fld-frahelper.tenorlabel">tenorLabel</a> : string,
        <a href="#fld-frahelper.startdate">startDate</a> : CivilDate.t,
        <a href="#fld-frahelper.enddate">endDate</a> : CivilDate.t,
        <a href="#fld-frahelper.rate">rate</a> : real,
        <a href="#fld-frahelper.daycount">dayCount</a> : BusinessCalendar.day_count
      }
    | <a href="#con-oisswaphelper">OisSwapHelper</a> of {
        <a href="#fld-oisswaphelper.tenorlabel">tenorLabel</a> : string,
        <a href="#fld-oisswaphelper.schedule">schedule</a> : BusinessCalendar.schedule_spec,
        <a href="#fld-oisswaphelper.fixedrate">fixedRate</a> : real,
        <a href="#fld-oisswaphelper.fixeddaycount">fixedDayCount</a> : BusinessCalendar.day_count,
        <a href="#fld-oisswaphelper.floatdaycount">floatDayCount</a> : BusinessCalendar.day_count
      }
    | <a href="#con-iborswaphelper">IborSwapHelper</a> of {
        <a href="#fld-iborswaphelper.tenorlabel">tenorLabel</a> : string,
        <a href="#fld-iborswaphelper.fixedschedule">fixedSchedule</a> : BusinessCalendar.schedule_spec,
        <a href="#fld-iborswaphelper.floatschedule">floatSchedule</a> : BusinessCalendar.schedule_spec,
        <a href="#fld-iborswaphelper.fixedrate">fixedRate</a> : real,
        <a href="#fld-iborswaphelper.fixeddaycount">fixedDayCount</a> : BusinessCalendar.day_count,
        <a href="#fld-iborswaphelper.floatdaycount">floatDayCount</a> : BusinessCalendar.day_count
      }
    | <a href="#con-zerobondhelper">ZeroBondHelper</a> of {
        <a href="#fld-zerobondhelper.tenorlabel">tenorLabel</a> : string,
        <a href="#fld-zerobondhelper.maturity">maturity</a> : CivilDate.t,
        <a href="#fld-zerobondhelper.pricepct">pricePct</a> : real
      }
    | <a href="#con-couponbondhelper">CouponBondHelper</a> of {
        <a href="#fld-couponbondhelper.tenorlabel">tenorLabel</a> : string,
        <a href="#fld-couponbondhelper.schedule">schedule</a> : BusinessCalendar.schedule_spec,
        <a href="#fld-couponbondhelper.couponrate">couponRate</a> : real,
        <a href="#fld-couponbondhelper.dirtypricepct">dirtyPricePct</a> : real,
        <a href="#fld-couponbondhelper.daycount">dayCount</a> : BusinessCalendar.day_count
      }
  val <a href="#val-maxpillars">maxPillars</a> : int
  val <a href="#val-flat">flat</a> : {
    <a href="#fld-flat.id">id</a> : string,
    <a href="#fld-flat.currency">currency</a> : Money.currency,
    <a href="#fld-flat.asof">asOf</a> : CivilDate.t,
    <a href="#fld-flat.continuousrate">continuousRate</a> : real,
    <a href="#fld-flat.daycount">dayCount</a> : BusinessCalendar.day_count
  } -&gt; t
  val <a href="#val-fromdiscountfactors">fromDiscountFactors</a> : {
    <a href="#fld-fromdiscountfactors.id">id</a> : string,
    <a href="#fld-fromdiscountfactors.currency">currency</a> : Money.currency,
    <a href="#fld-fromdiscountfactors.asof">asOf</a> : CivilDate.t,
    <a href="#fld-fromdiscountfactors.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-fromdiscountfactors.interp">interp</a> : interp_kind,
    <a href="#fld-fromdiscountfactors.pillars">pillars</a> : (CivilDate.t * real) vector
  } -&gt; t
  val <a href="#val-fromzerorates">fromZeroRates</a> : {
    <a href="#fld-fromzerorates.id">id</a> : string,
    <a href="#fld-fromzerorates.currency">currency</a> : Money.currency,
    <a href="#fld-fromzerorates.asof">asOf</a> : CivilDate.t,
    <a href="#fld-fromzerorates.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-fromzerorates.compounding">compounding</a> : rate_compounding,
    <a href="#fld-fromzerorates.interp">interp</a> : interp_kind,
    <a href="#fld-fromzerorates.pillars">pillars</a> : (CivilDate.t * real) vector
  } -&gt; t
  val <a href="#val-bootstrapdiscount">bootstrapDiscount</a> : {
    <a href="#fld-bootstrapdiscount.id">id</a> : string,
    <a href="#fld-bootstrapdiscount.currency">currency</a> : Money.currency,
    <a href="#fld-bootstrapdiscount.asof">asOf</a> : CivilDate.t,
    <a href="#fld-bootstrapdiscount.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-bootstrapdiscount.interp">interp</a> : interp_kind,
    <a href="#fld-bootstrapdiscount.helpers">helpers</a> : rate_helper list
  } -&gt; t
  val <a href="#val-bootstrapprojection">bootstrapProjection</a> : {
    <a href="#fld-bootstrapprojection.id">id</a> : string,
    <a href="#fld-bootstrapprojection.currency">currency</a> : Money.currency,
    <a href="#fld-bootstrapprojection.asof">asOf</a> : CivilDate.t,
    <a href="#fld-bootstrapprojection.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-bootstrapprojection.interp">interp</a> : interp_kind,
    <a href="#fld-bootstrapprojection.discountcurve">discountCurve</a> : t,
    <a href="#fld-bootstrapprojection.helpers">helpers</a> : rate_helper list
  } -&gt; t
  val <a href="#val-bootstrapfximplieddiscount">bootstrapFxImpliedDiscount</a> : {
    <a href="#fld-bootstrapfximplieddiscount.id">id</a> : string,
    <a href="#fld-bootstrapfximplieddiscount.quotecurrency">quoteCurrency</a> : Money.currency,
    <a href="#fld-bootstrapfximplieddiscount.asof">asOf</a> : CivilDate.t,
    <a href="#fld-bootstrapfximplieddiscount.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-bootstrapfximplieddiscount.interp">interp</a> : interp_kind,
    <a href="#fld-bootstrapfximplieddiscount.spotquoteperbase">spotQuotePerBase</a> : real,
    <a href="#fld-bootstrapfximplieddiscount.basediscountcurve">baseDiscountCurve</a> : t,
    <a href="#fld-bootstrapfximplieddiscount.pillars">pillars</a> : {tenorLabel : string, maturity : CivilDate.t, outrightForward : real} list
  } -&gt; t
  val <a href="#val-id">id</a> : t -&gt; string
  val <a href="#val-currency">currency</a> : t -&gt; Money.currency
  val <a href="#val-asof">asOf</a> : t -&gt; CivilDate.t
  val <a href="#val-daycount">dayCount</a> : t -&gt; BusinessCalendar.day_count
  val <a href="#val-interp">interp</a> : t -&gt; interp_kind
  val <a href="#val-pillars">pillars</a> : t -&gt; (CivilDate.t * real) vector
  val <a href="#val-yearfrac">yearFrac</a> : t * CivilDate.t -&gt; real
  val <a href="#val-discount">discount</a> : t * CivilDate.t -&gt; real
  val <a href="#val-discountattime">discountAtTime</a> : t * real -&gt; real
  val <a href="#val-forwarddiscount">forwardDiscount</a> : t * CivilDate.t * CivilDate.t -&gt; real
  val <a href="#val-zerorate">zeroRate</a> : t * rate_compounding * CivilDate.t -&gt; real
  val <a href="#val-zerorateattime">zeroRateAtTime</a> : t * real -&gt; real
  val <a href="#val-instforwardattime">instForwardAtTime</a> : t * real -&gt; real
  val <a href="#val-forwardrate">forwardRate</a> : t * BusinessCalendar.day_count * CivilDate.t * CivilDate.t -&gt; real
  val <a href="#val-compoundedrfr">compoundedRfr</a> : {
    <a href="#fld-compoundedrfr.curve">curve</a> : t,
    <a href="#fld-compoundedrfr.calendar">calendar</a> : BusinessCalendar.t,
    <a href="#fld-compoundedrfr.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-compoundedrfr.startdate">startDate</a> : CivilDate.t,
    <a href="#fld-compoundedrfr.enddate">endDate</a> : CivilDate.t,
    <a href="#fld-compoundedrfr.lookupfixing">lookupFixing</a> : CivilDate.t -&gt; real option
  } -&gt; real
  val <a href="#val-parallelshiftbps">parallelShiftBps</a> : t * real -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable calibrated yield term structure anchored at a valuation date [`asOf`](#val-asof).

### <a name="type-interp_kind"></a>`interp_kind`

```sml
datatype interp_kind =
    LogLinearDiscount
  | MonotonePchipZero
  | LogCubicDiscount
```

Arbitrage-aware curve interpolation scheme between calibrated maturity pillars.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-loglineardiscount"></a>`LogLinearDiscount` |  | Piecewise-linear log discount factor (piecewise-constant instantaneous forward rate). |
| <a name="con-monotonepchipzero"></a>`MonotonePchipZero` |  | Fritsch-Carlson shape-preserving PCHIP cubic spline on continuous zero rates. |
| <a name="con-logcubicdiscount"></a>`LogCubicDiscount` |  | Not-a-knot cubic spline on log discount factors with flat-forward extrapolation. |

### <a name="type-rate_compounding"></a>`rate_compounding`

```sml
datatype rate_compounding =
    Continuous
  | Simple
  | Periodic of int
```

Rate compounding convention for zero-rate extraction and construction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-continuous"></a>`Continuous` |  | Continuous compounding `P(0, t) = exp(-r * t)`. |
| <a name="con-simple"></a>`Simple` |  | Simple money-market compounding `P(0, t) = 1 / (1 + r * t)`. |
| <a name="con-periodic"></a>`Periodic` | `int` | Periodic compounding `m` times per year `P(0, t) = (1 + r / m)^(-m * t)`. |

### <a name="type-rate_helper"></a>`rate_helper`

```sml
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
```

Par market calibration instrument consumed by single- and dual-curve bootstrappers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-deposithelper"></a>`DepositHelper` | `{ tenorLabel : string, startDate : CivilDate.t, maturity : CivilDate.t, rate : real, dayCount : BusinessCalendar.day_count }` | Cash / money-market deposit quote. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-deposithelper.tenorlabel"></a>`tenorLabel` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-deposithelper.startdate"></a>`startDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-deposithelper.maturity"></a>`maturity` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-deposithelper.rate"></a>`rate` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-deposithelper.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="con-frahelper"></a>`FraHelper` | `{ tenorLabel : string, startDate : CivilDate.t, endDate : CivilDate.t, rate : real, dayCount : BusinessCalendar.day_count }` | Forward Rate Agreement fixing over `[startDate, endDate]`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frahelper.tenorlabel"></a>`tenorLabel` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frahelper.startdate"></a>`startDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frahelper.enddate"></a>`endDate` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frahelper.rate"></a>`rate` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-frahelper.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="con-oisswaphelper"></a>`OisSwapHelper` | `{ tenorLabel : string, schedule : BusinessCalendar.schedule_spec, fixedRate : real, fixedDayCount : BusinessCalendar.day_count, floatDayCount : BusinessCalendar.day_count }` | Single-curve par OIS swap quote bootstrapping the CSA discount curve. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-oisswaphelper.tenorlabel"></a>`tenorLabel` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-oisswaphelper.schedule"></a>`schedule` | `BusinessCalendar.schedule_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-oisswaphelper.fixedrate"></a>`fixedRate` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-oisswaphelper.fixeddaycount"></a>`fixedDayCount` | `BusinessCalendar.day_count` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-oisswaphelper.floatdaycount"></a>`floatDayCount` | `BusinessCalendar.day_count` |  |
| <a name="con-iborswaphelper"></a>`IborSwapHelper` | `{ tenorLabel : string, fixedSchedule : BusinessCalendar.schedule_spec, floatSchedule : BusinessCalendar.schedule_spec, fixedRate : real, fixedDayCount : BusinessCalendar.day_count, floatDayCount : BusinessCalendar.day_count }` | Par fixed-vs-floating IBOR swap quote bootstrapping a tenor projection curve given an OIS discount curve. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iborswaphelper.tenorlabel"></a>`tenorLabel` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iborswaphelper.fixedschedule"></a>`fixedSchedule` | `BusinessCalendar.schedule_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iborswaphelper.floatschedule"></a>`floatSchedule` | `BusinessCalendar.schedule_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iborswaphelper.fixedrate"></a>`fixedRate` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iborswaphelper.fixeddaycount"></a>`fixedDayCount` | `BusinessCalendar.day_count` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-iborswaphelper.floatdaycount"></a>`floatDayCount` | `BusinessCalendar.day_count` |  |
| <a name="con-zerobondhelper"></a>`ZeroBondHelper` | `{ tenorLabel : string, maturity : CivilDate.t, pricePct : real }` | Zero-coupon bond quoted in percent of par (`100.0 = par`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zerobondhelper.tenorlabel"></a>`tenorLabel` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zerobondhelper.maturity"></a>`maturity` | `CivilDate.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-zerobondhelper.pricepct"></a>`pricePct` | `real` |  |
| <a name="con-couponbondhelper"></a>`CouponBondHelper` | `{ tenorLabel : string, schedule : BusinessCalendar.schedule_spec, couponRate : real, dirtyPricePct : real, dayCount : BusinessCalendar.day_count }` | Fixed-coupon bond quoted at dirty price in percent of par. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-couponbondhelper.tenorlabel"></a>`tenorLabel` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-couponbondhelper.schedule"></a>`schedule` | `BusinessCalendar.schedule_spec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-couponbondhelper.couponrate"></a>`couponRate` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-couponbondhelper.dirtypricepct"></a>`dirtyPricePct` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-couponbondhelper.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |

### <a name="val-maxpillars"></a>`maxPillars`

```sml
val maxPillars : int
```

Maximum number of calibration pillars permitted per curve (`512`) to bound bootstrap work.

### <a name="val-flat"></a>`flat`

```sml
val flat : {
  id : string,
  currency : Money.currency,
  asOf : CivilDate.t,
  continuousRate : real,
  dayCount : BusinessCalendar.day_count
} -> t
```

`flat spec` builds a flat continuously compounded yield curve at `#continuousRate spec`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#continuousRate spec` is non-finite.

**Example** `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val c = flat {id = "USD-OIS", currency = Money.usd, asOf = d0, continuousRate = 0.04, dayCount = BusinessCalendar.Act365Fixed} in Real.abs (discount (c, d0) - 1.0) < 1.0e~15 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flat.id"></a>`id` | `string` |  |
| <a name="fld-flat.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-flat.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-flat.continuousrate"></a>`continuousRate` | `real` |  |
| <a name="fld-flat.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |

### <a name="val-fromdiscountfactors"></a>`fromDiscountFactors`

```sml
val fromDiscountFactors : {
  id : string,
  currency : Money.currency,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  interp : interp_kind,
  pillars : (CivilDate.t * real) vector
} -> t
```

`fromDiscountFactors spec` builds a curve directly from strictly increasing pillar dates and positive discount factors.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if pillars are empty, unsorted, exceed [`maxPillars`](#val-maxpillars), or have non-positive discount factors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromdiscountfactors.id"></a>`id` | `string` |  |
| <a name="fld-fromdiscountfactors.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-fromdiscountfactors.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-fromdiscountfactors.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-fromdiscountfactors.interp"></a>`interp` | `interp_kind` |  |
| <a name="fld-fromdiscountfactors.pillars"></a>`pillars` | `(CivilDate.t * real) vector` |  |

### <a name="val-fromzerorates"></a>`fromZeroRates`

```sml
val fromZeroRates : {
  id : string,
  currency : Money.currency,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  compounding : rate_compounding,
  interp : interp_kind,
  pillars : (CivilDate.t * real) vector
} -> t
```

`fromZeroRates spec` builds a curve from strictly increasing pillar dates and zero rates under `#compounding spec`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if pillars are invalid or produce non-positive discount factors.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromzerorates.id"></a>`id` | `string` |  |
| <a name="fld-fromzerorates.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-fromzerorates.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-fromzerorates.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-fromzerorates.compounding"></a>`compounding` | `rate_compounding` |  |
| <a name="fld-fromzerorates.interp"></a>`interp` | `interp_kind` |  |
| <a name="fld-fromzerorates.pillars"></a>`pillars` | `(CivilDate.t * real) vector` |  |

### <a name="val-bootstrapdiscount"></a>`bootstrapDiscount`

```sml
val bootstrapDiscount : {
  id : string,
  currency : Money.currency,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  interp : interp_kind,
  helpers : rate_helper list
} -> t
```

`bootstrapDiscount spec` sequentially bootstraps an OIS/discount curve from `#helpers spec` via safeguarded Brent root-finding.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on duplicate/unsorted maturities, arbitrage violations, or solver failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bootstrapdiscount.id"></a>`id` | `string` |  |
| <a name="fld-bootstrapdiscount.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-bootstrapdiscount.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-bootstrapdiscount.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-bootstrapdiscount.interp"></a>`interp` | `interp_kind` |  |
| <a name="fld-bootstrapdiscount.helpers"></a>`helpers` | `rate_helper list` |  |

### <a name="val-bootstrapprojection"></a>`bootstrapProjection`

```sml
val bootstrapProjection : {
  id : string,
  currency : Money.currency,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  interp : interp_kind,
  discountCurve : t,
  helpers : rate_helper list
} -> t
```

`bootstrapProjection spec` bootstraps a multi-curve tenor projection curve given an already calibrated `#discountCurve spec`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid helpers, currency mismatch, or solver failure.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bootstrapprojection.id"></a>`id` | `string` |  |
| <a name="fld-bootstrapprojection.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-bootstrapprojection.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-bootstrapprojection.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-bootstrapprojection.interp"></a>`interp` | `interp_kind` |  |
| <a name="fld-bootstrapprojection.discountcurve"></a>`discountCurve` | `t` |  |
| <a name="fld-bootstrapprojection.helpers"></a>`helpers` | `rate_helper list` |  |

### <a name="val-bootstrapfximplieddiscount"></a>`bootstrapFxImpliedDiscount`

```sml
val bootstrapFxImpliedDiscount : {
  id : string,
  quoteCurrency : Money.currency,
  asOf : CivilDate.t,
  dayCount : BusinessCalendar.day_count,
  interp : interp_kind,
  spotQuotePerBase : real,
  baseDiscountCurve : t,
  pillars : {tenorLabel : string, maturity : CivilDate.t, outrightForward : real} list
} -> t
```

`bootstrapFxImpliedDiscount spec` constructs a cross-currency basis-adjusted quote-currency discount curve via covered interest-rate parity.

Calibrates against `#baseDiscountCurve spec`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if spot or outright forwards are non-positive or pillars are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bootstrapfximplieddiscount.id"></a>`id` | `string` |  |
| <a name="fld-bootstrapfximplieddiscount.quotecurrency"></a>`quoteCurrency` | `Money.currency` |  |
| <a name="fld-bootstrapfximplieddiscount.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-bootstrapfximplieddiscount.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-bootstrapfximplieddiscount.interp"></a>`interp` | `interp_kind` |  |
| <a name="fld-bootstrapfximplieddiscount.spotquoteperbase"></a>`spotQuotePerBase` | `real` |  |
| <a name="fld-bootstrapfximplieddiscount.basediscountcurve"></a>`baseDiscountCurve` | `t` |  |
| <a name="fld-bootstrapfximplieddiscount.pillars"></a>`pillars` | `{tenorLabel : string, maturity : CivilDate.t, outrightForward : real} list` |  |

### <a name="val-id"></a>`id`

```sml
val id : t -> string
```

`id c` returns the curve identifier string of `c`.

### <a name="val-currency"></a>`currency`

```sml
val currency : t -> Money.currency
```

`currency c` returns the ISO currency of `c`.

### <a name="val-asof"></a>`asOf`

```sml
val asOf : t -> CivilDate.t
```

`asOf c` returns the valuation anchor date of `c`.

### <a name="val-daycount"></a>`dayCount`

```sml
val dayCount : t -> BusinessCalendar.day_count
```

`dayCount c` returns the internal curve year-fraction convention of `c`.

### <a name="val-interp"></a>`interp`

```sml
val interp : t -> interp_kind
```

`interp c` returns the interpolation scheme of `c`.

### <a name="val-pillars"></a>`pillars`

```sml
val pillars : t -> (CivilDate.t * real) vector
```

`pillars c` returns the calibrated `(maturityDate, discountFactor)` pillar vector of `c`.

### <a name="val-yearfrac"></a>`yearFrac`

```sml
val yearFrac : t * CivilDate.t -> real
```

`yearFrac (c, d)` computes the curve time in years from `asOf c` to `d`.

### <a name="val-discount"></a>`discount`

```sml
val discount : t * CivilDate.t -> real
```

`discount (c, d)` evaluates the discount factor `P(asOf, d)` (`1.0` at `d = asOf`).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `d` precedes `asOf c`.

### <a name="val-discountattime"></a>`discountAtTime`

```sml
val discountAtTime : t * real -> real
```

`discountAtTime (c, tYears)` evaluates `P(0, tYears)` for `tYears >= 0.0`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `tYears < 0.0` or non-finite.

### <a name="val-forwarddiscount"></a>`forwardDiscount`

```sml
val forwardDiscount : t * CivilDate.t * CivilDate.t -> real
```

`forwardDiscount (c, d1, d2)` evaluates `P(asOf, d2) / P(asOf, d1)` for `asOf <= d1 <= d2`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `d1 < asOf c` or `d2 < d1`.

### <a name="val-zerorate"></a>`zeroRate`

```sml
val zeroRate : t * rate_compounding * CivilDate.t -> real
```

`zeroRate (c, comp, d)` returns the zero rate at `d` under compounding convention `comp`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `d < asOf c` or `Periodic m` has `m <= 0`.

### <a name="val-zerorateattime"></a>`zeroRateAtTime`

```sml
val zeroRateAtTime : t * real -> real
```

`zeroRateAtTime (c, tYears)` returns the continuously compounded zero rate at `tYears >= 0.0`.

### <a name="val-instforwardattime"></a>`instForwardAtTime`

```sml
val instForwardAtTime : t * real -> real
```

`instForwardAtTime (c, tYears)` evaluates the instantaneous forward rate `f(0, tYears) = -d/dt ln P(0, t)`.

### <a name="val-forwardrate"></a>`forwardRate`

```sml
val forwardRate : t * BusinessCalendar.day_count * CivilDate.t * CivilDate.t -> real
```

`forwardRate (c, dc, d1, d2)` evaluates the simply compounded forward rate `(P(0, d1)/P(0, d2) - 1) / tau(d1, d2)`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `d2 <= d1` or `d1 < asOf c`.

### <a name="val-compoundedrfr"></a>`compoundedRfr`

```sml
val compoundedRfr : {
  curve : t,
  calendar : BusinessCalendar.t,
  dayCount : BusinessCalendar.day_count,
  startDate : CivilDate.t,
  endDate : CivilDate.t,
  lookupFixing : CivilDate.t -> real option
} -> real
```

`compoundedRfr spec` computes the backward-looking daily compounded RFR over `[#startDate spec, #endDate spec]`.

Combines historical `#lookupFixing spec` on dates `< asOf c` with projected overnight forward rates from `c` on dates `>= asOf c`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-compoundedrfr.curve"></a>`curve` | `t` |  |
| <a name="fld-compoundedrfr.calendar"></a>`calendar` | `BusinessCalendar.t` |  |
| <a name="fld-compoundedrfr.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-compoundedrfr.startdate"></a>`startDate` | `CivilDate.t` |  |
| <a name="fld-compoundedrfr.enddate"></a>`endDate` | `CivilDate.t` |  |
| <a name="fld-compoundedrfr.lookupfixing"></a>`lookupFixing` | `CivilDate.t -> real option` |  |

### <a name="val-parallelshiftbps"></a>`parallelShiftBps`

```sml
val parallelShiftBps : t * real -> t
```

`parallelShiftBps (c, bps)` returns a curve whose continuous zero rates are shifted uniformly by `bps * 1e~4`.

---

<sub>Generated by runedoc from lib/finance/yield\_curve\_sig.sml; do not edit.</sub>
