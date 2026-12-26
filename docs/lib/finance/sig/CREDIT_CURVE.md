# signature CREDIT_CURVE

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **CREDIT_CURVE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/finance/credit\_curve\_sig.sml](../../../../lib/finance/credit_curve_sig.sml) |

## Synopsis

```sml
signature CREDIT_CURVE
structure CreditCurve :> CREDIT_CURVE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CreditCurve`](../str/CreditCurve.md) |  | [lib/finance/credit\_curve.sml](../../../../lib/finance/credit_curve.sml) |

Single-name credit survival and piecewise-constant hazard-rate curves
bootstrapped from ISDA standard par CDS spread quotes.

**Equivalents** QuantLib `DefaultProbabilityTermStructure` / `IsdaCdsEngine`; OpenGamma Strata `IsdaCreditCurve`.

## Interface

<pre>
signature CREDIT_CURVE =
sig
  type <a href="#type-t">t</a>
  type <a href="#type-cds_quote">cds_quote</a> = {
    <a href="#fld-cds_quote.tenorlabel">tenorLabel</a> : string,
    <a href="#fld-cds_quote.maturity">maturity</a> : CivilDate.t,
    <a href="#fld-cds_quote.parspreadbps">parSpreadBps</a> : real,
    <a href="#fld-cds_quote.runningcouponbps">runningCouponBps</a> : real,
    <a href="#fld-cds_quote.paymenttenor">paymentTenor</a> : BusinessCalendar.tenor,
    <a href="#fld-cds_quote.calendar">calendar</a> : BusinessCalendar.t,
    <a href="#fld-cds_quote.roll">roll</a> : BusinessCalendar.roll_convention,
    <a href="#fld-cds_quote.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-cds_quote.accruedondefault">accruedOnDefault</a> : bool
  }
  val <a href="#val-maxknots">maxKnots</a> : int
  val <a href="#val-flat">flat</a> : {
    <a href="#fld-flat.entityid">entityId</a> : string,
    <a href="#fld-flat.currency">currency</a> : Money.currency,
    <a href="#fld-flat.asof">asOf</a> : CivilDate.t,
    <a href="#fld-flat.hazardrate">hazardRate</a> : real,
    <a href="#fld-flat.recoveryrate">recoveryRate</a> : real,
    <a href="#fld-flat.daycount">dayCount</a> : BusinessCalendar.day_count
  } -&gt; t
  val <a href="#val-frompiecewisehazard">fromPiecewiseHazard</a> : {
    <a href="#fld-frompiecewisehazard.entityid">entityId</a> : string,
    <a href="#fld-frompiecewisehazard.currency">currency</a> : Money.currency,
    <a href="#fld-frompiecewisehazard.asof">asOf</a> : CivilDate.t,
    <a href="#fld-frompiecewisehazard.recoveryrate">recoveryRate</a> : real,
    <a href="#fld-frompiecewisehazard.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-frompiecewisehazard.knots">knots</a> : (CivilDate.t * real) vector
  } -&gt; t
  val <a href="#val-bootstrapcds">bootstrapCds</a> : {
    <a href="#fld-bootstrapcds.entityid">entityId</a> : string,
    <a href="#fld-bootstrapcds.currency">currency</a> : Money.currency,
    <a href="#fld-bootstrapcds.asof">asOf</a> : CivilDate.t,
    <a href="#fld-bootstrapcds.recoveryrate">recoveryRate</a> : real,
    <a href="#fld-bootstrapcds.discountcurve">discountCurve</a> : YieldCurve.t,
    <a href="#fld-bootstrapcds.quotes">quotes</a> : cds_quote list
  } -&gt; t
  val <a href="#val-entityid">entityId</a> : t -&gt; string
  val <a href="#val-currency">currency</a> : t -&gt; Money.currency
  val <a href="#val-asof">asOf</a> : t -&gt; CivilDate.t
  val <a href="#val-recoveryrate">recoveryRate</a> : t -&gt; real
  val <a href="#val-knots">knots</a> : t -&gt; (CivilDate.t * real) vector
  val <a href="#val-survival">survival</a> : t * CivilDate.t -&gt; real
  val <a href="#val-survivalattime">survivalAtTime</a> : t * real -&gt; real
  val <a href="#val-forwardsurvival">forwardSurvival</a> : t * CivilDate.t * CivilDate.t -&gt; real
  val <a href="#val-defaultprob">defaultProb</a> : t * CivilDate.t -&gt; real
  val <a href="#val-hazardrateattime">hazardRateAtTime</a> : t * real -&gt; real
  val <a href="#val-shifthazardbps">shiftHazardBps</a> : t * real -&gt; t
end
</pre>

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable calibrated credit survival curve for a reference entity or counterparty.

### <a name="type-cds_quote"></a>`cds_quote`

```sml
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
```

Par single-name Credit Default Swap calibration quote.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cds_quote.tenorlabel"></a>`tenorLabel` | `string` |  |
| <a name="fld-cds_quote.maturity"></a>`maturity` | `CivilDate.t` |  |
| <a name="fld-cds_quote.parspreadbps"></a>`parSpreadBps` | `real` |  |
| <a name="fld-cds_quote.runningcouponbps"></a>`runningCouponBps` | `real` |  |
| <a name="fld-cds_quote.paymenttenor"></a>`paymentTenor` | `BusinessCalendar.tenor` |  |
| <a name="fld-cds_quote.calendar"></a>`calendar` | `BusinessCalendar.t` |  |
| <a name="fld-cds_quote.roll"></a>`roll` | `BusinessCalendar.roll_convention` |  |
| <a name="fld-cds_quote.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-cds_quote.accruedondefault"></a>`accruedOnDefault` | `bool` |  |

### <a name="val-maxknots"></a>`maxKnots`

```sml
val maxKnots : int
```

Maximum number of hazard-rate knots permitted per credit curve (`256`).

### <a name="val-flat"></a>`flat`

```sml
val flat : {
  entityId : string,
  currency : Money.currency,
  asOf : CivilDate.t,
  hazardRate : real,
  recoveryRate : real,
  dayCount : BusinessCalendar.day_count
} -> t
```

`flat spec` builds a constant-hazard credit curve `S(0, t) = exp(-hazardRate * t)` with `#recoveryRate spec` in `[0, 1)`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `hazardRate < 0.0` or [`recoveryRate`](#val-recoveryrate) is outside `[0.0, 1.0)`.

**Example** `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val cc = flat {entityId = "ACME", currency = Money.usd, asOf = d0, hazardRate = 0.02, recoveryRate = 0.4, dayCount = BusinessCalendar.Act365Fixed} in Real.abs (survivalAtTime (cc, 1.0) - Math.exp ~0.02) < 1.0e~14 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-flat.entityid"></a>`entityId` | `string` |  |
| <a name="fld-flat.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-flat.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-flat.hazardrate"></a>`hazardRate` | `real` |  |
| <a name="fld-flat.recoveryrate"></a>`recoveryRate` | `real` |  |
| <a name="fld-flat.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |

### <a name="val-frompiecewisehazard"></a>`fromPiecewiseHazard`

```sml
val fromPiecewiseHazard : {
  entityId : string,
  currency : Money.currency,
  asOf : CivilDate.t,
  recoveryRate : real,
  dayCount : BusinessCalendar.day_count,
  knots : (CivilDate.t * real) vector
} -> t
```

`fromPiecewiseHazard spec` builds a credit curve from strictly increasing knot dates and non-negative piecewise-constant hazard intensities.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if knots are empty, unsorted, exceed [`maxKnots`](#val-maxknots), contain negative hazard rates, or have invalid recovery.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frompiecewisehazard.entityid"></a>`entityId` | `string` |  |
| <a name="fld-frompiecewisehazard.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-frompiecewisehazard.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-frompiecewisehazard.recoveryrate"></a>`recoveryRate` | `real` |  |
| <a name="fld-frompiecewisehazard.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-frompiecewisehazard.knots"></a>`knots` | `(CivilDate.t * real) vector` |  |

### <a name="val-bootstrapcds"></a>`bootstrapCds`

```sml
val bootstrapCds : {
  entityId : string,
  currency : Money.currency,
  asOf : CivilDate.t,
  recoveryRate : real,
  discountCurve : YieldCurve.t,
  quotes : cds_quote list
} -> t
```

`bootstrapCds spec` sequentially strips piecewise-constant hazard rates from `#quotes spec` discounted on `#discountCurve spec` under the ISDA standard CDS integral.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on invalid quotes, non-positive spreads, or negative implied hazard intensity.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bootstrapcds.entityid"></a>`entityId` | `string` |  |
| <a name="fld-bootstrapcds.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-bootstrapcds.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-bootstrapcds.recoveryrate"></a>`recoveryRate` | `real` |  |
| <a name="fld-bootstrapcds.discountcurve"></a>`discountCurve` | `YieldCurve.t` |  |
| <a name="fld-bootstrapcds.quotes"></a>`quotes` | `cds_quote list` |  |

### <a name="val-entityid"></a>`entityId`

```sml
val entityId : t -> string
```

`entityId c` returns the reference entity or counterparty identifier of `c`.

### <a name="val-currency"></a>`currency`

```sml
val currency : t -> Money.currency
```

`currency c` returns the denomination currency of `c`.

### <a name="val-asof"></a>`asOf`

```sml
val asOf : t -> CivilDate.t
```

`asOf c` returns the valuation anchor date of `c`.

### <a name="val-recoveryrate"></a>`recoveryRate`

```sml
val recoveryRate : t -> real
```

`recoveryRate c` returns the assumed recovery fraction `R` in `[0, 1)` of `c`.

### <a name="val-knots"></a>`knots`

```sml
val knots : t -> (CivilDate.t * real) vector
```

`knots c` returns the calibrated `(knotDate, hazardRate)` vector of `c`.

### <a name="val-survival"></a>`survival`

```sml
val survival : t * CivilDate.t -> real
```

`survival (c, d)` evaluates the survival probability `S(asOf, d)` in `(0, 1]`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `d < asOf c`.

### <a name="val-survivalattime"></a>`survivalAtTime`

```sml
val survivalAtTime : t * real -> real
```

`survivalAtTime (c, tYears)` evaluates `S(0, tYears)` for `tYears >= 0.0`.

### <a name="val-forwardsurvival"></a>`forwardSurvival`

```sml
val forwardSurvival : t * CivilDate.t * CivilDate.t -> real
```

`forwardSurvival (c, d1, d2)` evaluates conditional survival `S(0, d2) / S(0, d1)` for `asOf <= d1 <= d2`.

### <a name="val-defaultprob"></a>`defaultProb`

```sml
val defaultProb : t * CivilDate.t -> real
```

`defaultProb (c, d)` evaluates cumulative default probability `1.0 - survival (c, d)`.

### <a name="val-hazardrateattime"></a>`hazardRateAtTime`

```sml
val hazardRateAtTime : t * real -> real
```

`hazardRateAtTime (c, tYears)` returns the piecewise-constant hazard intensity `lambda(tYears)` at `tYears >= 0.0`.

### <a name="val-shifthazardbps"></a>`shiftHazardBps`

```sml
val shiftHazardBps : t * real -> t
```

`shiftHazardBps (c, bps)` returns a credit curve whose piecewise hazard rates are shifted by `bps * 1e~4` (floored at `0.0`).

---

<sub>Generated by runedoc from lib/finance/credit\_curve\_sig.sml; do not edit.</sub>
