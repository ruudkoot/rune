# signature MARKET

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MARKET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/finance/market\_sig.sml](../../../../lib/finance/market_sig.sml) |

## Synopsis

```sml
signature MARKET
structure Market :> MARKET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Market`](../str/Market.md) |  | [lib/finance/market.sml](../../../../lib/finance/market.sml) |

Point-in-time market environment separating forward bumpable quotes and
calibrated curves/surfaces from immutable historical fixings, paired with
PSD correlation matrices (Higham 2002 repair), Sha256 component fingerprints,
and selective incremental recalibration on factor bumps.

**Equivalents** QuantLib `Quote` / `RelinkableHandle`; OpenGamma Strata `MarketData` / `ImmutableMarketData`.

## Interface

<pre>
signature MARKET =
sig
  type <a href="#type-fixings">fixings</a>
  type <a href="#type-correlation_matrix">correlation_matrix</a>
  type <a href="#type-discrete_dividend">discrete_dividend</a> = {<a href="#fld-discrete_dividend.exdate">exDate</a> : CivilDate.t, <a href="#fld-discrete_dividend.cashamount">cashAmount</a> : real}
  type <a href="#type-equity_data">equity_data</a> = {
    <a href="#fld-equity_data.ticker">ticker</a> : string,
    <a href="#fld-equity_data.currency">currency</a> : Money.currency,
    <a href="#fld-equity_data.spot">spot</a> : real,
    <a href="#fld-equity_data.dividendyield">dividendYield</a> : real,
    <a href="#fld-equity_data.discretedividends">discreteDividends</a> : discrete_dividend list,
    <a href="#fld-equity_data.discountcurveid">discountCurveId</a> : string,
    <a href="#fld-equity_data.volsurfaceid">volSurfaceId</a> : string
  }
  datatype <a href="#type-bump_value">bump_value</a> =
      <a href="#con-shiftabsolute">ShiftAbsolute</a> of real
    | <a href="#con-shiftrelative">ShiftRelative</a> of real
    | <a href="#con-overridevalue">OverrideValue</a> of real
  type <a href="#type-t">t</a>
  val <a href="#val-emptyfixings">emptyFixings</a> : fixings
  val <a href="#val-addfixing">addFixing</a> : fixings * string * CivilDate.t * real -&gt; fixings
  val <a href="#val-addfixings">addFixings</a> : fixings * string * (CivilDate.t * real) list -&gt; fixings
  val <a href="#val-lookupfixing">lookupFixing</a> : fixings * string * CivilDate.t -&gt; real option
  val <a href="#val-requirefixing">requireFixing</a> : fixings * string * CivilDate.t -&gt; real
  val <a href="#val-recorddefault">recordDefault</a> : fixings * string * {<a href="#fld-recorddefault.defaultdate">defaultDate</a> : CivilDate.t, <a href="#fld-recorddefault.realizedrecovery">realizedRecovery</a> : real} -&gt; fixings
  val <a href="#val-lookupdefault">lookupDefault</a> : fixings * string -&gt; {<a href="#fld-lookupdefault.defaultdate">defaultDate</a> : CivilDate.t, <a href="#fld-lookupdefault.realizedrecovery">realizedRecovery</a> : real} option
  val <a href="#val-identitycorrelation">identityCorrelation</a> : string vector -&gt; correlation_matrix
  val <a href="#val-correlationfrommatrix">correlationFromMatrix</a> : string vector * Tensor.f64 -&gt; correlation_matrix
  val <a href="#val-nearestcorrelationmatrix">nearestCorrelationMatrix</a> : {<a href="#fld-nearestcorrelationmatrix.maxiters">maxIters</a> : int, <a href="#fld-nearestcorrelationmatrix.tol">tol</a> : real} -&gt; string vector * Tensor.f64 -&gt; correlation_matrix
  val <a href="#val-correlationfactors">correlationFactors</a> : correlation_matrix -&gt; string vector
  val <a href="#val-correlationof">correlationOf</a> : correlation_matrix * string * string -&gt; real
  val <a href="#val-correlationmatrix">correlationMatrix</a> : correlation_matrix -&gt; Tensor.f64
  val <a href="#val-choleskyfactor">choleskyFactor</a> : correlation_matrix -&gt; Tensor.f64
  val <a href="#val-empty">empty</a> : CivilDate.t -&gt; t
  val <a href="#val-asof">asOf</a> : t -&gt; CivilDate.t
  val <a href="#val-withyieldcurve">withYieldCurve</a> : t * YieldCurve.t -&gt; t
  val <a href="#val-withbootstrappeddiscountcurve">withBootstrappedDiscountCurve</a> : t * {
    <a href="#fld-withbootstrappeddiscountcurve.id">id</a> : string,
    <a href="#fld-withbootstrappeddiscountcurve.currency">currency</a> : Money.currency,
    <a href="#fld-withbootstrappeddiscountcurve.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-withbootstrappeddiscountcurve.interp">interp</a> : YieldCurve.interp_kind,
    <a href="#fld-withbootstrappeddiscountcurve.helpers">helpers</a> : YieldCurve.rate_helper list
  } -&gt; t
  val <a href="#val-withbootstrappedprojectioncurve">withBootstrappedProjectionCurve</a> : t * {
    <a href="#fld-withbootstrappedprojectioncurve.id">id</a> : string,
    <a href="#fld-withbootstrappedprojectioncurve.currency">currency</a> : Money.currency,
    <a href="#fld-withbootstrappedprojectioncurve.daycount">dayCount</a> : BusinessCalendar.day_count,
    <a href="#fld-withbootstrappedprojectioncurve.interp">interp</a> : YieldCurve.interp_kind,
    <a href="#fld-withbootstrappedprojectioncurve.discountcurveid">discountCurveId</a> : string,
    <a href="#fld-withbootstrappedprojectioncurve.helpers">helpers</a> : YieldCurve.rate_helper list
  } -&gt; t
  val <a href="#val-withcurrencydiscountcurve">withCurrencyDiscountCurve</a> : t * Money.currency * string -&gt; t
  val <a href="#val-yieldcurve">yieldCurve</a> : t * string -&gt; YieldCurve.t
  val <a href="#val-discountcurveforcurrency">discountCurveForCurrency</a> : t * Money.currency -&gt; YieldCurve.t
  val <a href="#val-withfxspot">withFxSpot</a> : t * Money.currency * Money.currency * real -&gt; t
  val <a href="#val-fxspot">fxSpot</a> : t * Money.currency * Money.currency -&gt; real
  val <a href="#val-fxforward">fxForward</a> : t * Money.currency * Money.currency * CivilDate.t -&gt; real
  val <a href="#val-withequity">withEquity</a> : t * equity_data -&gt; t
  val <a href="#val-equity">equity</a> : t * string -&gt; equity_data
  val <a href="#val-equityforward">equityForward</a> : t * string * CivilDate.t -&gt; real
  val <a href="#val-withvolsurface">withVolSurface</a> : t * VolSurface.t -&gt; t
  val <a href="#val-volsurface">volSurface</a> : t * string -&gt; VolSurface.t
  val <a href="#val-withcreditcurve">withCreditCurve</a> : t * CreditCurve.t -&gt; t
  val <a href="#val-withbootstrappedcreditcurve">withBootstrappedCreditCurve</a> : t * {
    <a href="#fld-withbootstrappedcreditcurve.entityid">entityId</a> : string,
    <a href="#fld-withbootstrappedcreditcurve.currency">currency</a> : Money.currency,
    <a href="#fld-withbootstrappedcreditcurve.recoveryrate">recoveryRate</a> : real,
    <a href="#fld-withbootstrappedcreditcurve.discountcurveid">discountCurveId</a> : string,
    <a href="#fld-withbootstrappedcreditcurve.quotes">quotes</a> : CreditCurve.cds_quote list
  } -&gt; t
  val <a href="#val-creditcurve">creditCurve</a> : t * string -&gt; CreditCurve.t
  val <a href="#val-withcorrelations">withCorrelations</a> : t * correlation_matrix -&gt; t
  val <a href="#val-correlations">correlations</a> : t -&gt; correlation_matrix
  val <a href="#val-riskfactors">riskFactors</a> : t -&gt; Money.risk_factor_key list
  val <a href="#val-fingerprint">fingerprint</a> : t -&gt; string
  val <a href="#val-componentfingerprint">componentFingerprint</a> : t * Money.market_id -&gt; string
  val <a href="#val-applybump">applyBump</a> : t * (Money.risk_factor_key * bump_value) -&gt; t * Money.market_id_set
  val <a href="#val-rollasof">rollAsOf</a> : t * CivilDate.t -&gt; t
end
</pre>

### <a name="type-fixings"></a>`fixings`

```sml
type fixings
```

Immutable store of past rate/FX/equity fixings and past credit default events strictly prior to [`asOf`](#val-asof).

### <a name="type-correlation_matrix"></a>`correlation_matrix`

```sml
type correlation_matrix
```

Validated symmetric unit-diagonal positive-semidefinite correlation matrix over named risk factors.

### <a name="type-discrete_dividend"></a>`discrete_dividend`

```sml
type discrete_dividend = {exDate : CivilDate.t, cashAmount : real}
```

Discrete ex-date cash dividend payment for an equity underlying.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-discrete_dividend.exdate"></a>`exDate` | `CivilDate.t` |  |
| <a name="fld-discrete_dividend.cashamount"></a>`cashAmount` | `real` |  |

### <a name="type-equity_data"></a>`equity_data`

```sml
type equity_data = {
  ticker : string,
  currency : Money.currency,
  spot : real,
  dividendYield : real,
  discreteDividends : discrete_dividend list,
  discountCurveId : string,
  volSurfaceId : string
}
```

Equity market data record bound to its denomination currency, discount curve, and volatility surface.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-equity_data.ticker"></a>`ticker` | `string` |  |
| <a name="fld-equity_data.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-equity_data.spot"></a>`spot` | `real` |  |
| <a name="fld-equity_data.dividendyield"></a>`dividendYield` | `real` |  |
| <a name="fld-equity_data.discretedividends"></a>`discreteDividends` | `discrete_dividend list` |  |
| <a name="fld-equity_data.discountcurveid"></a>`discountCurveId` | `string` |  |
| <a name="fld-equity_data.volsurfaceid"></a>`volSurfaceId` | `string` |  |

### <a name="type-bump_value"></a>`bump_value`

```sml
datatype bump_value =
    ShiftAbsolute of real
  | ShiftRelative of real
  | OverrideValue of real
```

Magnitude and convention of a market risk-factor bump.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-shiftabsolute"></a>`ShiftAbsolute` | `real` | Add raw delta `dx` (e.g. `0.0001` for +1 bp or `0.01` for +1% vol). |
| <a name="con-shiftrelative"></a>`ShiftRelative` | `real` | Multiply quote by `1.0 + rel` (e.g. `0.01` for +1% relative spot bump). |
| <a name="con-overridevalue"></a>`OverrideValue` | `real` | Replace quote directly with the given finite value. |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable point-in-time market snapshot at [`asOf`](#val-asof) holding raw quote recipes, calibrated curves/surfaces, and component digests.

### <a name="val-emptyfixings"></a>`emptyFixings`

```sml
val emptyFixings : fixings
```

The empty historical [`fixings`](#type-fixings) store.

### <a name="val-addfixing"></a>`addFixing`

```sml
val addFixing : fixings * string * CivilDate.t * real -> fixings
```

`addFixing (fx, indexId, date, value)` records a historical fixing observation for `(indexId, date)`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `value` is non-finite.

**Example** `let val d = CivilDate.fromYmd {year = 2026, month = 1, day = 2} val fx = addFixing (emptyFixings, "USD-SOFR", d, 0.0425) in case lookupFixing (fx, "USD-SOFR", d) of SOME v => Real.abs (v - 0.0425) < 1.0e~15 | NONE => false end`

### <a name="val-addfixings"></a>`addFixings`

```sml
val addFixings : fixings * string * (CivilDate.t * real) list -> fixings
```

`addFixings (fx, indexId, rows)` bulk-inserts `(date, value)` fixing rows for `indexId`.

### <a name="val-lookupfixing"></a>`lookupFixing`

```sml
val lookupFixing : fixings * string * CivilDate.t -> real option
```

`lookupFixing (fx, indexId, date)` looks up a recorded fixing for `(indexId, date)`.

### <a name="val-requirefixing"></a>`requireFixing`

```sml
val requireFixing : fixings * string * CivilDate.t -> real
```

`requireFixing (fx, indexId, date)` returns the recorded fixing or raises [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if missing.

### <a name="val-recorddefault"></a>`recordDefault`

```sml
val recordDefault : fixings * string * {defaultDate : CivilDate.t, realizedRecovery : real} -> fixings
```

`recordDefault (fx, entityId, info)` records a historical credit default event prior to [`asOf`](#val-asof).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#realizedRecovery info` is outside `[0.0, 1.0]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-recorddefault.defaultdate"></a>`defaultDate` | `CivilDate.t` |  |
| <a name="fld-recorddefault.realizedrecovery"></a>`realizedRecovery` | `real` |  |

### <a name="val-lookupdefault"></a>`lookupDefault`

```sml
val lookupDefault : fixings * string -> {defaultDate : CivilDate.t, realizedRecovery : real} option
```

`lookupDefault (fx, entityId)` returns `SOME` historical default event if `entityId` has already defaulted.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lookupdefault.defaultdate"></a>`defaultDate` | `CivilDate.t` |  |
| <a name="fld-lookupdefault.realizedrecovery"></a>`realizedRecovery` | `real` |  |

### <a name="val-identitycorrelation"></a>`identityCorrelation`

```sml
val identityCorrelation : string vector -> correlation_matrix
```

`identityCorrelation factors` creates an identity correlation matrix over distinct `factors`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `factors` contains duplicate names.

### <a name="val-correlationfrommatrix"></a>`correlationFromMatrix`

```sml
val correlationFromMatrix : string vector * Tensor.f64 -> correlation_matrix
```

`correlationFromMatrix (factors, mat)` validates symmetry, unit diagonal, `[-1, 1]` bounds, and positive-semidefiniteness of `mat`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `mat` is not a valid PSD correlation matrix.

### <a name="val-nearestcorrelationmatrix"></a>`nearestCorrelationMatrix`

```sml
val nearestCorrelationMatrix : {maxIters : int, tol : real} -> string vector * Tensor.f64 -> correlation_matrix
```

`nearestCorrelationMatrix opts (factors, mat)` projects `mat` onto the nearest PSD unit-diagonal correlation matrix via Higham (2002).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `mat` is not square, non-finite, or `factors` mismatches dimension.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nearestcorrelationmatrix.maxiters"></a>`maxIters` | `int` |  |
| <a name="fld-nearestcorrelationmatrix.tol"></a>`tol` | `real` |  |

### <a name="val-correlationfactors"></a>`correlationFactors`

```sml
val correlationFactors : correlation_matrix -> string vector
```

`correlationFactors cm` returns the ordered factor name vector of `cm`.

### <a name="val-correlationof"></a>`correlationOf`

```sml
val correlationOf : correlation_matrix * string * string -> real
```

`correlationOf (cm, factorA, factorB)` returns the pairwise correlation (`1.0` if `factorA = factorB`, `0.0` if absent).

### <a name="val-correlationmatrix"></a>`correlationMatrix`

```sml
val correlationMatrix : correlation_matrix -> Tensor.f64
```

`correlationMatrix cm` returns the dense [`Tensor.f64`](../../tensor/sig/TENSOR.md#type-f64) view of `cm`.

### <a name="val-choleskyfactor"></a>`choleskyFactor`

```sml
val choleskyFactor : correlation_matrix -> Tensor.f64
```

`choleskyFactor cm` returns the lower-triangular Cholesky / pivoted-PSD factor `L` satisfying `L * L^T = cm`.

### <a name="val-empty"></a>`empty`

```sml
val empty : CivilDate.t -> t
```

`empty asOf` creates an empty market snapshot anchored at `asOf`.

### <a name="val-asof"></a>`asOf`

```sml
val asOf : t -> CivilDate.t
```

`asOf m` returns the valuation date of `m`.

### <a name="val-withyieldcurve"></a>`withYieldCurve`

```sml
val withYieldCurve : t * YieldCurve.t -> t
```

`withYieldCurve (m, curve)` installs pre-built yield curve `curve` under `YieldCurve.id curve`.

### <a name="val-withbootstrappeddiscountcurve"></a>`withBootstrappedDiscountCurve`

```sml
val withBootstrappedDiscountCurve : t * {
  id : string,
  currency : Money.currency,
  dayCount : BusinessCalendar.day_count,
  interp : YieldCurve.interp_kind,
  helpers : YieldCurve.rate_helper list
} -> t
```

`withBootstrappedDiscountCurve (m, spec)` bootstraps an OIS/discount curve, records its raw helper recipe for pillar bumping, and installs it in `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withbootstrappeddiscountcurve.id"></a>`id` | `string` |  |
| <a name="fld-withbootstrappeddiscountcurve.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-withbootstrappeddiscountcurve.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-withbootstrappeddiscountcurve.interp"></a>`interp` | `YieldCurve.interp_kind` |  |
| <a name="fld-withbootstrappeddiscountcurve.helpers"></a>`helpers` | `YieldCurve.rate_helper list` |  |

### <a name="val-withbootstrappedprojectioncurve"></a>`withBootstrappedProjectionCurve`

```sml
val withBootstrappedProjectionCurve : t * {
  id : string,
  currency : Money.currency,
  dayCount : BusinessCalendar.day_count,
  interp : YieldCurve.interp_kind,
  discountCurveId : string,
  helpers : YieldCurve.rate_helper list
} -> t
```

`withBootstrappedProjectionCurve (m, spec)` bootstraps a projection curve against `#discountCurveId spec`, records its recipe, and installs it in `m`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#discountCurveId spec` is missing or forms a dependency cycle.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withbootstrappedprojectioncurve.id"></a>`id` | `string` |  |
| <a name="fld-withbootstrappedprojectioncurve.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-withbootstrappedprojectioncurve.daycount"></a>`dayCount` | `BusinessCalendar.day_count` |  |
| <a name="fld-withbootstrappedprojectioncurve.interp"></a>`interp` | `YieldCurve.interp_kind` |  |
| <a name="fld-withbootstrappedprojectioncurve.discountcurveid"></a>`discountCurveId` | `string` |  |
| <a name="fld-withbootstrappedprojectioncurve.helpers"></a>`helpers` | `YieldCurve.rate_helper list` |  |

### <a name="val-withcurrencydiscountcurve"></a>`withCurrencyDiscountCurve`

```sml
val withCurrencyDiscountCurve : t * Money.currency * string -> t
```

`withCurrencyDiscountCurve (m, ccy, curveId)` binds `curveId` as the default CSA/OIS discount curve for currency `ccy`.

### <a name="val-yieldcurve"></a>`yieldCurve`

```sml
val yieldCurve : t * string -> YieldCurve.t
```

`yieldCurve (m, curveId)` retrieves the calibrated yield curve `curveId`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `curveId` is not present in `m`.

### <a name="val-discountcurveforcurrency"></a>`discountCurveForCurrency`

```sml
val discountCurveForCurrency : t * Money.currency -> YieldCurve.t
```

`discountCurveForCurrency (m, ccy)` retrieves the default OIS discount curve bound to `ccy`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if no default discount curve is registered for `ccy`.

### <a name="val-withfxspot"></a>`withFxSpot`

```sml
val withFxSpot : t * Money.currency * Money.currency * real -> t
```

`withFxSpot (m, base, quote, rate)` registers spot exchange rate `rate` (quote units per 1 base unit).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `base = quote` or `rate <= 0.0` or non-finite.

### <a name="val-fxspot"></a>`fxSpot`

```sml
val fxSpot : t * Money.currency * Money.currency -> real
```

`fxSpot (m, base, quote)` returns `1.0` when `base = quote`, direct or inverse spot, or triangular cross rate via available hub currencies.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if no FX path connects `base` and `quote`.

### <a name="val-fxforward"></a>`fxForward`

```sml
val fxForward : t * Money.currency * Money.currency * CivilDate.t -> real
```

`fxForward (m, base, quote, maturity)` computes the covered-interest-parity outright FX forward `S * P_base(0, T) / P_quote(0, T)`.

### <a name="val-withequity"></a>`withEquity`

```sml
val withEquity : t * equity_data -> t
```

`withEquity (m, eq)` installs equity spot, dividend yield, discrete dividends, and curve/vol bindings in `m`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#spot eq <= 0.0` or non-finite.

### <a name="val-equity"></a>`equity`

```sml
val equity : t * string -> equity_data
```

`equity (m, ticker)` retrieves equity market data for `ticker`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `ticker` is absent.

### <a name="val-equityforward"></a>`equityForward`

```sml
val equityForward : t * string * CivilDate.t -> real
```

`equityForward (m, ticker, maturity)` computes the no-arbitrage forward equity price adjusted for continuous dividend yield and discrete ex-date cash dividends.

### <a name="val-withvolsurface"></a>`withVolSurface`

```sml
val withVolSurface : t * VolSurface.t -> t
```

`withVolSurface (m, surf)` installs calibrated volatility surface `surf` under `VolSurface.id surf`.

### <a name="val-volsurface"></a>`volSurface`

```sml
val volSurface : t * string -> VolSurface.t
```

`volSurface (m, surfaceId)` retrieves volatility surface `surfaceId`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `surfaceId` is absent.

### <a name="val-withcreditcurve"></a>`withCreditCurve`

```sml
val withCreditCurve : t * CreditCurve.t -> t
```

`withCreditCurve (m, cc)` installs pre-built credit curve `cc` under `CreditCurve.entityId cc`.

### <a name="val-withbootstrappedcreditcurve"></a>`withBootstrappedCreditCurve`

```sml
val withBootstrappedCreditCurve : t * {
  entityId : string,
  currency : Money.currency,
  recoveryRate : real,
  discountCurveId : string,
  quotes : CreditCurve.cds_quote list
} -> t
```

`withBootstrappedCreditCurve (m, spec)` bootstraps a par-CDS credit curve against `#discountCurveId spec`, stores its quote recipe, and installs it in `m`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-withbootstrappedcreditcurve.entityid"></a>`entityId` | `string` |  |
| <a name="fld-withbootstrappedcreditcurve.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-withbootstrappedcreditcurve.recoveryrate"></a>`recoveryRate` | `real` |  |
| <a name="fld-withbootstrappedcreditcurve.discountcurveid"></a>`discountCurveId` | `string` |  |
| <a name="fld-withbootstrappedcreditcurve.quotes"></a>`quotes` | `CreditCurve.cds_quote list` |  |

### <a name="val-creditcurve"></a>`creditCurve`

```sml
val creditCurve : t * string -> CreditCurve.t
```

`creditCurve (m, entityId)` retrieves the credit survival curve for `entityId`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `entityId` is absent.

### <a name="val-withcorrelations"></a>`withCorrelations`

```sml
val withCorrelations : t * correlation_matrix -> t
```

`withCorrelations (m, cm)` installs global cross-factor correlation matrix `cm` in `m`.

### <a name="val-correlations"></a>`correlations`

```sml
val correlations : t -> correlation_matrix
```

`correlations m` returns the installed [`correlation_matrix`](#type-correlation_matrix) (or empty identity matrix if none was set).

### <a name="val-riskfactors"></a>`riskFactors`

```sml
val riskFactors : t -> Money.risk_factor_key list
```

`riskFactors m` enumerates all bumpable [`Money.risk_factor_key`](../sig/MONEY.md#type-risk_factor_key) pillars currently registered in `m`.

### <a name="val-fingerprint"></a>`fingerprint`

```sml
val fingerprint : t -> string
```

`fingerprint m` returns the deterministic SHA-256 hex digest of all calibrated market state in `m`.

### <a name="val-componentfingerprint"></a>`componentFingerprint`

```sml
val componentFingerprint : t * Money.market_id -> string
```

`componentFingerprint (m, id)` returns the deterministic SHA-256 hex digest of a single market component `id`.

### <a name="val-applybump"></a>`applyBump`

```sml
val applyBump : t * (Money.risk_factor_key * bump_value) -> t * Money.market_id_set
```

`applyBump (m, (factor, bump))` applies `bump` to `factor`, selectively re-bootstraps ONLY curves/surfaces depending on `factor`, and returns `(bumpedMarket, dirtyIds)`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `factor` is unknown or the bumped quote violates positivity/arbitrage bounds.

### <a name="val-rollasof"></a>`rollAsOf`

```sml
val rollAsOf : t * CivilDate.t -> t
```

`rollAsOf (m, newAsOf)` advances `asOf m` to `newAsOf >= asOf m` for Theta calculation.

Term-structure zero rates and implied vols are held fixed by residual tenor.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `newAsOf < asOf m`.

---

<sub>Generated by runedoc from lib/finance/market\_sig.sml; do not edit.</sub>
