# structure Market

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Market**

|  |  |
| --- | --- |
| Signature | [`MARKET`](../sig/MARKET.md) |
| Status | required |
| Members | 46 |
| Tests | not listed |
| Source | [lib/finance/market.sml](../../../../lib/finance/market.sml) |

## Synopsis

```sml
structure Market :> MARKET
```

## Members

What each means is on [`MARKET`](../sig/MARKET.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`bump_value`](../sig/MARKET.md#type-bump_value) | `ShiftAbsolute` &#124; `ShiftRelative` &#124; `OverrideValue` |
| type | [`correlation_matrix`](../sig/MARKET.md#type-correlation_matrix) | *a type of its own* |
| type | [`discrete_dividend`](../sig/MARKET.md#type-discrete_dividend) | `{cashAmount : real, exDate : CivilDate.t}` |
| type | [`equity_data`](../sig/MARKET.md#type-equity_data) | `{currency : Money.currency, discountCurveId : string, discreteDividends : discrete_dividend list, dividendYield : real, spot : real, ticker : string, volSurfaceId : string}` |
| type | [`fixings`](../sig/MARKET.md#type-fixings) | *a type of its own* |
| type | [`t`](../sig/MARKET.md#type-t) | *a type of its own* |
| val | [`addFixing`](../sig/MARKET.md#val-addfixing) | `fixings * string * CivilDate.t * real -> fixings` |
| val | [`addFixings`](../sig/MARKET.md#val-addfixings) | `fixings * string * (CivilDate.t * real) list -> fixings` |
| val | [`applyBump`](../sig/MARKET.md#val-applybump) | `t * (Money.risk_factor_key * bump_value) -> t * Money.market_id_set` |
| val | [`asOf`](../sig/MARKET.md#val-asof) | `t -> CivilDate.t` |
| val | [`choleskyFactor`](../sig/MARKET.md#val-choleskyfactor) | `correlation_matrix -> real Tensor.t` |
| val | [`componentFingerprint`](../sig/MARKET.md#val-componentfingerprint) | `t * Money.market_id -> string` |
| val | [`correlationFactors`](../sig/MARKET.md#val-correlationfactors) | `correlation_matrix -> string vector` |
| val | [`correlationFromMatrix`](../sig/MARKET.md#val-correlationfrommatrix) | `string vector * real Tensor.t -> correlation_matrix` |
| val | [`correlationMatrix`](../sig/MARKET.md#val-correlationmatrix) | `correlation_matrix -> real Tensor.t` |
| val | [`correlationOf`](../sig/MARKET.md#val-correlationof) | `correlation_matrix * string * string -> real` |
| val | [`correlations`](../sig/MARKET.md#val-correlations) | `t -> correlation_matrix` |
| val | [`creditCurve`](../sig/MARKET.md#val-creditcurve) | `t * string -> CreditCurve.t` |
| val | [`discountCurveForCurrency`](../sig/MARKET.md#val-discountcurveforcurrency) | `t * Money.currency -> YieldCurve.t` |
| val | [`empty`](../sig/MARKET.md#val-empty) | `CivilDate.t -> t` |
| val | [`emptyFixings`](../sig/MARKET.md#val-emptyfixings) | `fixings` |
| val | [`equity`](../sig/MARKET.md#val-equity) | `t * string -> equity_data` |
| val | [`equityForward`](../sig/MARKET.md#val-equityforward) | `t * string * CivilDate.t -> real` |
| val | [`fingerprint`](../sig/MARKET.md#val-fingerprint) | `t -> string` |
| val | [`fxForward`](../sig/MARKET.md#val-fxforward) | `t * Money.currency * Money.currency * CivilDate.t -> real` |
| val | [`fxSpot`](../sig/MARKET.md#val-fxspot) | `t * Money.currency * Money.currency -> real` |
| val | [`identityCorrelation`](../sig/MARKET.md#val-identitycorrelation) | `string vector -> correlation_matrix` |
| val | [`lookupDefault`](../sig/MARKET.md#val-lookupdefault) | `fixings * string -> {defaultDate : CivilDate.t, realizedRecovery : real} option` |
| val | [`lookupFixing`](../sig/MARKET.md#val-lookupfixing) | `fixings * string * CivilDate.t -> real option` |
| val | [`nearestCorrelationMatrix`](../sig/MARKET.md#val-nearestcorrelationmatrix) | `{maxIters : int, tol : real} -> string vector * real Tensor.t -> correlation_matrix` |
| val | [`recordDefault`](../sig/MARKET.md#val-recorddefault) | `fixings * string * {defaultDate : CivilDate.t, realizedRecovery : real} -> fixings` |
| val | [`requireFixing`](../sig/MARKET.md#val-requirefixing) | `fixings * string * CivilDate.t -> real` |
| val | [`riskFactors`](../sig/MARKET.md#val-riskfactors) | `t -> Money.risk_factor_key list` |
| val | [`rollAsOf`](../sig/MARKET.md#val-rollasof) | `t * CivilDate.t -> t` |
| val | [`volSurface`](../sig/MARKET.md#val-volsurface) | `t * string -> VolSurface.t` |
| val | [`withBootstrappedCreditCurve`](../sig/MARKET.md#val-withbootstrappedcreditcurve) | `t * {currency : Money.currency, discountCurveId : string, entityId : string, quotes : {accruedOnDefault : bool, calendar : BusinessCalendar.t, dayCount : BusinessCalendar.day_count, maturity : CivilDate.t, parSpreadBps : real, paymentTenor : BusinessCalendar.tenor, roll : BusinessCalendar.roll_convention, runningCouponBps : real, tenorLabel : string} list, recoveryRate : real} -> t` |
| val | [`withBootstrappedDiscountCurve`](../sig/MARKET.md#val-withbootstrappeddiscountcurve) | `t * {currency : Money.currency, dayCount : BusinessCalendar.day_count, helpers : YieldCurve.rate_helper list, id : string, interp : YieldCurve.interp_kind} -> t` |
| val | [`withBootstrappedProjectionCurve`](../sig/MARKET.md#val-withbootstrappedprojectioncurve) | `t * {currency : Money.currency, dayCount : BusinessCalendar.day_count, discountCurveId : string, helpers : YieldCurve.rate_helper list, id : string, interp : YieldCurve.interp_kind} -> t` |
| val | [`withCorrelations`](../sig/MARKET.md#val-withcorrelations) | `t * correlation_matrix -> t` |
| val | [`withCreditCurve`](../sig/MARKET.md#val-withcreditcurve) | `t * CreditCurve.t -> t` |
| val | [`withCurrencyDiscountCurve`](../sig/MARKET.md#val-withcurrencydiscountcurve) | `t * Money.currency * string -> t` |
| val | [`withEquity`](../sig/MARKET.md#val-withequity) | `t * equity_data -> t` |
| val | [`withFxSpot`](../sig/MARKET.md#val-withfxspot) | `t * Money.currency * Money.currency * real -> t` |
| val | [`withVolSurface`](../sig/MARKET.md#val-withvolsurface) | `t * VolSurface.t -> t` |
| val | [`withYieldCurve`](../sig/MARKET.md#val-withyieldcurve) | `t * YieldCurve.t -> t` |
| val | [`yieldCurve`](../sig/MARKET.md#val-yieldcurve) | `t * string -> YieldCurve.t` |

---

<sub>Generated by runedoc from lib/finance/market.sml; do not edit.</sub>
