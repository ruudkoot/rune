# signature SYNTHETIC_MARKET

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SYNTHETIC_MARKET**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/finance/synthetic\_market\_sig.sml](../../../../lib/finance/synthetic_market_sig.sml) |

## Synopsis

```sml
signature SYNTHETIC_MARKET
structure SyntheticMarket :> SYNTHETIC_MARKET
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SyntheticMarket`](../str/SyntheticMarket.md) |  | [lib/finance/synthetic\_market.sml](../../../../lib/finance/synthetic_market.sml) |

Reproducible arbitrage-free synthetic market data generators seeded by
[`Random.gen`](../../random/sig/RANDOM.md#type-gen): Nelson-Siegel-Svensson yield curves, SVI equity smirks, SABR
FX/IR smiles, rating-tiered CDS curves, PSD cross-asset correlation matrices,
historical fixing paths, and a standard multi-currency environment.

## Interface

<pre>
signature SYNTHETIC_MARKET =
sig
  datatype <a href="#type-curve_shape">curve_shape</a> =
      <a href="#con-normalupward">NormalUpward</a>
    | <a href="#con-invertedcurve">InvertedCurve</a>
    | <a href="#con-humpedcurve">HumpedCurve</a>
    | <a href="#con-lowratecurve">LowRateCurve</a>
  datatype <a href="#type-credit_tier">credit_tier</a> =
      <a href="#con-tieraaa">TierAAA</a>
    | <a href="#con-tieraa">TierAA</a>
    | <a href="#con-tiera">TierA</a>
    | <a href="#con-tierbbb">TierBBB</a>
    | <a href="#con-tierbb">TierBB</a>
    | <a href="#con-tierb">TierB</a>
    | <a href="#con-tierccc">TierCCC</a>
  type <a href="#type-nss_params">nss_params</a> = {
    <a href="#fld-nss_params.beta0">beta0</a> : real,
    <a href="#fld-nss_params.beta1">beta1</a> : real,
    <a href="#fld-nss_params.beta2">beta2</a> : real,
    <a href="#fld-nss_params.beta3">beta3</a> : real,
    <a href="#fld-nss_params.tau1">tau1</a> : real,
    <a href="#fld-nss_params.tau2">tau2</a> : real
  }
  val <a href="#val-defaultnss">defaultNss</a> : curve_shape -&gt; nss_params
  val <a href="#val-nsszerorate">nssZeroRate</a> : nss_params -&gt; real -&gt; real
  val <a href="#val-genyieldhelpers">genYieldHelpers</a> : {
    <a href="#fld-genyieldhelpers.asof">asOf</a> : CivilDate.t,
    <a href="#fld-genyieldhelpers.currency">currency</a> : Money.currency,
    <a href="#fld-genyieldhelpers.calendar">calendar</a> : BusinessCalendar.t,
    <a href="#fld-genyieldhelpers.shape">shape</a> : curve_shape,
    <a href="#fld-genyieldhelpers.iborbasisbps">iborBasisBps</a> : real option,
    <a href="#fld-genyieldhelpers.jitterbps">jitterBps</a> : real
  } -&gt; Random.gen -&gt; YieldCurve.rate_helper list * Random.gen
  val <a href="#val-genequitysvisurface">genEquitySviSurface</a> : {
    <a href="#fld-genequitysvisurface.id">id</a> : string,
    <a href="#fld-genequitysvisurface.asof">asOf</a> : CivilDate.t,
    <a href="#fld-genequitysvisurface.spot">spot</a> : real,
    <a href="#fld-genequitysvisurface.rate">rate</a> : real,
    <a href="#fld-genequitysvisurface.divyield">divYield</a> : real,
    <a href="#fld-genequitysvisurface.atmvol1y">atmVol1Y</a> : real,
    <a href="#fld-genequitysvisurface.skew">skew</a> : real
  } -&gt; Random.gen -&gt; VolSurface.t * Random.gen
  val <a href="#val-genfxsabrsurface">genFxSabrSurface</a> : {
    <a href="#fld-genfxsabrsurface.id">id</a> : string,
    <a href="#fld-genfxsabrsurface.asof">asOf</a> : CivilDate.t,
    <a href="#fld-genfxsabrsurface.spot">spot</a> : real,
    <a href="#fld-genfxsabrsurface.domrate">domRate</a> : real,
    <a href="#fld-genfxsabrsurface.forrate">forRate</a> : real,
    <a href="#fld-genfxsabrsurface.atmvol1y">atmVol1Y</a> : real,
    <a href="#fld-genfxsabrsurface.rr25">rr25</a> : real,
    <a href="#fld-genfxsabrsurface.bf25">bf25</a> : real
  } -&gt; Random.gen -&gt; VolSurface.t * Random.gen
  val <a href="#val-gencdsquotes">genCdsQuotes</a> : {
    <a href="#fld-gencdsquotes.asof">asOf</a> : CivilDate.t,
    <a href="#fld-gencdsquotes.calendar">calendar</a> : BusinessCalendar.t,
    <a href="#fld-gencdsquotes.tier">tier</a> : credit_tier,
    <a href="#fld-gencdsquotes.jitterbps">jitterBps</a> : real
  } -&gt; Random.gen -&gt; {recoveryRate : real, quotes : CreditCurve.cds_quote list} * Random.gen
  val <a href="#val-gencorrelationmatrix">genCorrelationMatrix</a> : {
    <a href="#fld-gencorrelationmatrix.factors">factors</a> : string vector,
    <a href="#fld-gencorrelationmatrix.numlatentfactors">numLatentFactors</a> : int
  } -&gt; Random.gen -&gt; Market.correlation_matrix * Random.gen
  val <a href="#val-genfixinghistory">genFixingHistory</a> : {
    <a href="#fld-genfixinghistory.indexid">indexId</a> : string,
    <a href="#fld-genfixinghistory.calendar">calendar</a> : BusinessCalendar.t,
    <a href="#fld-genfixinghistory.startdate">startDate</a> : CivilDate.t,
    <a href="#fld-genfixinghistory.enddate">endDate</a> : CivilDate.t,
    <a href="#fld-genfixinghistory.initialvalue">initialValue</a> : real,
    <a href="#fld-genfixinghistory.meanrevertlevel">meanRevertLevel</a> : real,
    <a href="#fld-genfixinghistory.speed">speed</a> : real,
    <a href="#fld-genfixinghistory.vol">vol</a> : real,
    <a href="#fld-genfixinghistory.lognormal">lognormal</a> : bool
  } -&gt; Random.gen -&gt; (CivilDate.t * real) list * Random.gen
  val <a href="#val-standardmulticurrency">standardMultiCurrency</a> : CivilDate.t -&gt; Random.gen -&gt; {
    <a href="#fld-standardmulticurrency.market">market</a> : Market.t,
    <a href="#fld-standardmulticurrency.fixings">fixings</a> : Market.fixings,
    <a href="#fld-standardmulticurrency.nextgen">nextGen</a> : Random.gen
  }
end
</pre>

### <a name="type-curve_shape"></a>`curve_shape`

```sml
datatype curve_shape =
    NormalUpward
  | InvertedCurve
  | HumpedCurve
  | LowRateCurve
```

Parametric yield-curve regime shape for Nelson-Siegel-Svensson quote generation.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-normalupward"></a>`NormalUpward` |  | Upward-sloping normal term structure. |
| <a name="con-invertedcurve"></a>`InvertedCurve` |  | Short-end policy-tightening inversion. |
| <a name="con-humpedcurve"></a>`HumpedCurve` |  | Mid-belly hump around 2Y-5Y maturities. |
| <a name="con-lowratecurve"></a>`LowRateCurve` |  | Low / near-zero front-end regime testing normal-vol stability. |

### <a name="type-credit_tier"></a>`credit_tier`

```sml
datatype credit_tier =
    TierAAA
  | TierAA
  | TierA
  | TierBBB
  | TierBB
  | TierB
  | TierCCC
```

Broad credit quality tier controlling par CDS spread levels and curve slope.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tieraaa"></a>`TierAAA` |  | Prime sovereign / supranational spread tier (\~15-30 bps). |
| <a name="con-tieraa"></a>`TierAA` |  | High-grade financial / corporate spread tier (\~30-55 bps). |
| <a name="con-tiera"></a>`TierA` |  | Upper-medium investment-grade spread tier (\~55-90 bps). |
| <a name="con-tierbbb"></a>`TierBBB` |  | Lower-medium investment-grade spread tier (\~100-175 bps). |
| <a name="con-tierbb"></a>`TierBB` |  | High-yield crossover spread tier (\~220-350 bps). |
| <a name="con-tierb"></a>`TierB` |  | Non-investment-grade spread tier (\~400-600 bps). |
| <a name="con-tierccc"></a>`TierCCC` |  | Distressed / inverted hazard curve tier (\~850+ bps). |

### <a name="type-nss_params"></a>`nss_params`

```sml
type nss_params = {
  beta0 : real,
  beta1 : real,
  beta2 : real,
  beta3 : real,
  tau1 : real,
  tau2 : real
}
```

Nelson-Siegel-Svensson 6-parameter continuous zero-rate model.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nss_params.beta0"></a>`beta0` | `real` |  |
| <a name="fld-nss_params.beta1"></a>`beta1` | `real` |  |
| <a name="fld-nss_params.beta2"></a>`beta2` | `real` |  |
| <a name="fld-nss_params.beta3"></a>`beta3` | `real` |  |
| <a name="fld-nss_params.tau1"></a>`tau1` | `real` |  |
| <a name="fld-nss_params.tau2"></a>`tau2` | `real` |  |

### <a name="val-defaultnss"></a>`defaultNss`

```sml
val defaultNss : curve_shape -> nss_params
```

`defaultNss shape` returns calibrated realistic NSS parameters for `shape`.

### <a name="val-nsszerorate"></a>`nssZeroRate`

```sml
val nssZeroRate : nss_params -> real -> real
```

`nssZeroRate params tYears` evaluates the NSS continuous zero rate at `tYears >= 0.0`.

**Example** `Real.abs (nssZeroRate (defaultNss NormalUpward) 0.0 - (#beta0 (defaultNss NormalUpward) + #beta1 (defaultNss NormalUpward))) < 1.0e~12`

### <a name="val-genyieldhelpers"></a>`genYieldHelpers`

```sml
val genYieldHelpers : {
  asOf : CivilDate.t,
  currency : Money.currency,
  calendar : BusinessCalendar.t,
  shape : curve_shape,
  iborBasisBps : real option,
  jitterBps : real
} -> Random.gen -> YieldCurve.rate_helper list * Random.gen
```

`genYieldHelpers spec rng` generates deposit and OIS/IBOR swap calibration helpers from `#shape spec`.

Applies optional bounded random quote jitter according to `#jitterBps spec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-genyieldhelpers.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-genyieldhelpers.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-genyieldhelpers.calendar"></a>`calendar` | `BusinessCalendar.t` |  |
| <a name="fld-genyieldhelpers.shape"></a>`shape` | `curve_shape` |  |
| <a name="fld-genyieldhelpers.iborbasisbps"></a>`iborBasisBps` | `real option` |  |
| <a name="fld-genyieldhelpers.jitterbps"></a>`jitterBps` | `real` |  |

### <a name="val-genequitysvisurface"></a>`genEquitySviSurface`

```sml
val genEquitySviSurface : {
  id : string,
  asOf : CivilDate.t,
  spot : real,
  rate : real,
  divYield : real,
  atmVol1Y : real,
  skew : real
} -> Random.gen -> VolSurface.t * Random.gen
```

`genEquitySviSurface spec rng` builds a calendar- and butterfly-arbitrage-free multi-expiry SVI equity volatility surface.

Encodes realistic negative downside skew controlled by `#skew spec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-genequitysvisurface.id"></a>`id` | `string` |  |
| <a name="fld-genequitysvisurface.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-genequitysvisurface.spot"></a>`spot` | `real` |  |
| <a name="fld-genequitysvisurface.rate"></a>`rate` | `real` |  |
| <a name="fld-genequitysvisurface.divyield"></a>`divYield` | `real` |  |
| <a name="fld-genequitysvisurface.atmvol1y"></a>`atmVol1Y` | `real` |  |
| <a name="fld-genequitysvisurface.skew"></a>`skew` | `real` |  |

### <a name="val-genfxsabrsurface"></a>`genFxSabrSurface`

```sml
val genFxSabrSurface : {
  id : string,
  asOf : CivilDate.t,
  spot : real,
  domRate : real,
  forRate : real,
  atmVol1Y : real,
  rr25 : real,
  bf25 : real
} -> Random.gen -> VolSurface.t * Random.gen
```

`genFxSabrSurface spec rng` builds an arbitrage-free multi-expiry SABR FX volatility surface matching `#atmVol1Y spec`, `#rr25 spec`, and `#bf25 spec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-genfxsabrsurface.id"></a>`id` | `string` |  |
| <a name="fld-genfxsabrsurface.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-genfxsabrsurface.spot"></a>`spot` | `real` |  |
| <a name="fld-genfxsabrsurface.domrate"></a>`domRate` | `real` |  |
| <a name="fld-genfxsabrsurface.forrate"></a>`forRate` | `real` |  |
| <a name="fld-genfxsabrsurface.atmvol1y"></a>`atmVol1Y` | `real` |  |
| <a name="fld-genfxsabrsurface.rr25"></a>`rr25` | `real` |  |
| <a name="fld-genfxsabrsurface.bf25"></a>`bf25` | `real` |  |

### <a name="val-gencdsquotes"></a>`genCdsQuotes`

```sml
val genCdsQuotes : {
  asOf : CivilDate.t,
  calendar : BusinessCalendar.t,
  tier : credit_tier,
  jitterBps : real
} -> Random.gen -> {recoveryRate : real, quotes : CreditCurve.cds_quote list} * Random.gen
```

`genCdsQuotes spec rng` generates realistic 1Y/3Y/5Y/7Y/10Y par CDS quotes and standard recovery rate for `#tier spec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gencdsquotes.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-gencdsquotes.calendar"></a>`calendar` | `BusinessCalendar.t` |  |
| <a name="fld-gencdsquotes.tier"></a>`tier` | `credit_tier` |  |
| <a name="fld-gencdsquotes.jitterbps"></a>`jitterBps` | `real` |  |

### <a name="val-gencorrelationmatrix"></a>`genCorrelationMatrix`

```sml
val genCorrelationMatrix : {
  factors : string vector,
  numLatentFactors : int
} -> Random.gen -> Market.correlation_matrix * Random.gen
```

`genCorrelationMatrix spec rng` generates a realistic factor-structured PSD [`Market.correlation_matrix`](../sig/MARKET.md#type-correlation_matrix) over `#factors spec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gencorrelationmatrix.factors"></a>`factors` | `string vector` |  |
| <a name="fld-gencorrelationmatrix.numlatentfactors"></a>`numLatentFactors` | `int` |  |

### <a name="val-genfixinghistory"></a>`genFixingHistory`

```sml
val genFixingHistory : {
  indexId : string,
  calendar : BusinessCalendar.t,
  startDate : CivilDate.t,
  endDate : CivilDate.t,
  initialValue : real,
  meanRevertLevel : real,
  speed : real,
  vol : real,
  lognormal : bool
} -> Random.gen -> (CivilDate.t * real) list * Random.gen
```

`genFixingHistory spec rng` generates deterministic daily historical fixings via OU or GBM dynamics.

Samples `#calendar spec` business days across `[#startDate spec .. #endDate spec]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-genfixinghistory.indexid"></a>`indexId` | `string` |  |
| <a name="fld-genfixinghistory.calendar"></a>`calendar` | `BusinessCalendar.t` |  |
| <a name="fld-genfixinghistory.startdate"></a>`startDate` | `CivilDate.t` |  |
| <a name="fld-genfixinghistory.enddate"></a>`endDate` | `CivilDate.t` |  |
| <a name="fld-genfixinghistory.initialvalue"></a>`initialValue` | `real` |  |
| <a name="fld-genfixinghistory.meanrevertlevel"></a>`meanRevertLevel` | `real` |  |
| <a name="fld-genfixinghistory.speed"></a>`speed` | `real` |  |
| <a name="fld-genfixinghistory.vol"></a>`vol` | `real` |  |
| <a name="fld-genfixinghistory.lognormal"></a>`lognormal` | `bool` |  |

### <a name="val-standardmulticurrency"></a>`standardMultiCurrency`

```sml
val standardMultiCurrency : CivilDate.t -> Random.gen -> {
  market : Market.t,
  fixings : Market.fixings,
  nextGen : Random.gen
}
```

`standardMultiCurrency asOf rng` builds a calibrated 4-currency (`USD`, `EUR`, `GBP`, `JPY`) multi-curve market plus 1-year historical fixings.

Includes OIS/IBOR curves, FX spots, 5 equities with SVI/SABR surfaces, 6 credit entities, and a PSD cross-asset correlation matrix.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-standardmulticurrency.market"></a>`market` | `Market.t` |  |
| <a name="fld-standardmulticurrency.fixings"></a>`fixings` | `Market.fixings` |  |
| <a name="fld-standardmulticurrency.nextgen"></a>`nextGen` | `Random.gen` |  |

---

<sub>Generated by runedoc from lib/finance/synthetic\_market\_sig.sml; do not edit.</sub>
