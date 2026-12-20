# signature RISK

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **RISK**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/finance/risk\_sig.sml](../../../../lib/finance/risk_sig.sml) |

## Synopsis

```sml
signature RISK
structure Risk :> RISK
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Risk`](../str/Risk.md) |  | [lib/finance/risk.sml](../../../../lib/finance/risk.sml) |

Dependency-filtered incremental bump-and-reprice sensitivity engine with
valuation caching, CRN variance reduction, ISDA SIMM CRIF / Basel III FRTB
SBA-ready risk records, Fair Value and XVA Greeks, and desk risk ladders.

## Interface

<pre>
signature RISK =
sig
  datatype <a href="#type-diff_scheme">diff_scheme</a> =
      <a href="#con-forwarddiff">ForwardDiff</a>
    | <a href="#con-centraldiff">CentralDiff</a>
  datatype <a href="#type-measure_kind">measure_kind</a> =
      <a href="#con-basevalue">BaseValue</a>
    | <a href="#con-deltameasure">DeltaMeasure</a>
    | <a href="#con-gammameasure">GammaMeasure</a>
    | <a href="#con-vegameasure">VegaMeasure</a>
    | <a href="#con-curvaturemeasure">CurvatureMeasure</a>
    | <a href="#con-thetameasure">ThetaMeasure</a>
  type <a href="#type-bump_config">bump_config</a> = {
    <a href="#fld-bump_config.scheme">scheme</a> : diff_scheme,
    <a href="#fld-bump_config.ratebumpbps">rateBumpBps</a> : real,
    <a href="#fld-bump_config.creditbumpbps">creditBumpBps</a> : real,
    <a href="#fld-bump_config.fxspotpct">fxSpotPct</a> : real,
    <a href="#fld-bump_config.equityspotpct">equitySpotPct</a> : real,
    <a href="#fld-bump_config.volshiftabs">volShiftAbs</a> : real,
    <a href="#fld-bump_config.correlationshift">correlationShift</a> : real,
    <a href="#fld-bump_config.thetadays">thetaDays</a> : int
  }
  type <a href="#type-sensitivity">sensitivity</a> = {
    <a href="#fld-sensitivity.tradeid">tradeId</a> : string option,
    <a href="#fld-sensitivity.nettingsetid">nettingSetId</a> : string option,
    <a href="#fld-sensitivity.riskclass">riskClass</a> : Money.risk_class,
    <a href="#fld-sensitivity.factor">factor</a> : Money.risk_factor_key,
    <a href="#fld-sensitivity.bucket">bucket</a> : string,
    <a href="#fld-sensitivity.tenor">tenor</a> : string option,
    <a href="#fld-sensitivity.qualifier">qualifier</a> : string option,
    <a href="#fld-sensitivity.measure">measure</a> : measure_kind,
    <a href="#fld-sensitivity.currency">currency</a> : Money.currency,
    <a href="#fld-sensitivity.value">value</a> : real
  }
  type <a href="#type-valuation_cache">valuation_cache</a>
  val <a href="#val-maxbumpfactors">maxBumpFactors</a> : int
  val <a href="#val-defaultbumpconfig">defaultBumpConfig</a> : bump_config
  val <a href="#val-newcache">newCache</a> : unit -&gt; valuation_cache
  val <a href="#val-clearcache">clearCache</a> : valuation_cache -&gt; unit
  val <a href="#val-cachestats">cacheStats</a> : valuation_cache -&gt; {
    <a href="#fld-cachestats.tradehits">tradeHits</a> : int,
    <a href="#fld-cachestats.trademisses">tradeMisses</a> : int,
    <a href="#fld-cachestats.curverebuildssaved">curveRebuildsSaved</a> : int
  }
  val <a href="#val-priceportfoliocached">pricePortfolioCached</a> : valuation_cache -&gt; Pricing.method -&gt; {
    <a href="#fld-priceportfoliocached.market">market</a> : Market.t,
    <a href="#fld-priceportfoliocached.fixings">fixings</a> : Market.fixings
  } -&gt; Instrument.portfolio -&gt; Xva.portfolio_fair_value
  val <a href="#val-fairvaluesensitivities">fairValueSensitivities</a> : {
    <a href="#fld-fairvaluesensitivities.cache">cache</a> : valuation_cache option,
    <a href="#fld-fairvaluesensitivities.method">method</a> : Pricing.method,
    <a href="#fld-fairvaluesensitivities.bumps">bumps</a> : bump_config,
    <a href="#fld-fairvaluesensitivities.factors">factors</a> : Money.risk_factor_key list option
  } -&gt; {
    market : Market.t,
    fixings : Market.fixings
  } -&gt; Instrument.portfolio -&gt; sensitivity vector
  val <a href="#val-xvasensitivities">xvaSensitivities</a> : {
    <a href="#fld-xvasensitivities.cache">cache</a> : valuation_cache option,
    <a href="#fld-xvasensitivities.xvaconfig">xvaConfig</a> : Xva.config,
    <a href="#fld-xvasensitivities.bumps">bumps</a> : bump_config,
    <a href="#fld-xvasensitivities.factors">factors</a> : Money.risk_factor_key list option
  } -&gt; {
    market : Market.t,
    fixings : Market.fixings,
    legalBook : Legal.book
  } -&gt; Instrument.portfolio -&gt; {
    fairValueRisks : sensitivity vector,
    cvaRisks : sensitivity vector,
    totalXvaRisks : sensitivity vector
  }
  val <a href="#val-pv01">pv01</a> : {
    <a href="#fld-pv01.cache">cache</a> : valuation_cache option,
    <a href="#fld-pv01.method">method</a> : Pricing.method,
    <a href="#fld-pv01.curveid">curveId</a> : string
  } -&gt; {
    market : Market.t,
    fixings : Market.fixings
  } -&gt; Instrument.portfolio -&gt; Money.amount
  val <a href="#val-dv01ladder">dv01Ladder</a> : sensitivity vector * string -&gt; (string * real) vector
  val <a href="#val-cs01ladder">cs01Ladder</a> : sensitivity vector * string -&gt; (string * real) vector
  val <a href="#val-fxdeltatable">fxDeltaTable</a> : sensitivity vector -&gt; {<a href="#fld-fxdeltatable.pair">pair</a> : string, <a href="#fld-fxdeltatable.delta">delta</a> : real} vector
  val <a href="#val-eqgreekstable">eqGreeksTable</a> : sensitivity vector -&gt; {<a href="#fld-eqgreekstable.ticker">ticker</a> : string, <a href="#fld-eqgreekstable.delta">delta</a> : real, <a href="#fld-eqgreekstable.gamma">gamma</a> : real, <a href="#fld-eqgreekstable.vega">vega</a> : real} vector
  val <a href="#val-vegamatrix">vegaMatrix</a> : sensitivity vector * string -&gt; {
    <a href="#fld-vegamatrix.expiries">expiries</a> : string vector,
    <a href="#fld-vegamatrix.strikes">strikes</a> : string vector,
    <a href="#fld-vegamatrix.values">values</a> : LinAlg.mat
  }
end
</pre>

### <a name="type-diff_scheme"></a>`diff_scheme`

```sml
datatype diff_scheme =
    ForwardDiff
  | CentralDiff
```

Finite-difference numerical differentiation stencil.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-forwarddiff"></a>`ForwardDiff` |  | One-sided `(V(x + h) - V(x)) / scale` (half the bump count). |
| <a name="con-centraldiff"></a>`CentralDiff` |  | Symmetric `(V(x + h) - V(x - h)) / (2 * scale)` (second-order accurate, also yields Gamma/Curvature). |

### <a name="type-measure_kind"></a>`measure_kind`

```sml
datatype measure_kind =
    BaseValue
  | DeltaMeasure
  | GammaMeasure
  | VegaMeasure
  | CurvatureMeasure
  | ThetaMeasure
```

Standardized sensitivity measure tag aligned with ISDA SIMM CRIF and FRTB SBA.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-basevalue"></a>`BaseValue` |  | Unbumped base present value or XVA. |
| <a name="con-deltameasure"></a>`DeltaMeasure` |  | First-order linear sensitivity (`DV01`, `CS01`, FX/Equity Delta). |
| <a name="con-gammameasure"></a>`GammaMeasure` |  | Second-order local convexity / Gamma sensitivity. |
| <a name="con-vegameasure"></a>`VegaMeasure` |  | First-order implied volatility sensitivity (per +1% vol shift). |
| <a name="con-curvaturemeasure"></a>`CurvatureMeasure` |  | FRTB-style nonlinear curvature risk charge component. |
| <a name="con-thetameasure"></a>`ThetaMeasure` |  | Time-decay sensitivity over `#thetaDays` calendar/business days. |

### <a name="type-bump_config"></a>`bump_config`

```sml
type bump_config = {
  scheme : diff_scheme,
  rateBumpBps : real,
  creditBumpBps : real,
  fxSpotPct : real,
  equitySpotPct : real,
  volShiftAbs : real,
  correlationShift : real,
  thetaDays : int
}
```

Standard bump sizes and differencing stencil configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bump_config.scheme"></a>`scheme` | `diff_scheme` |  |
| <a name="fld-bump_config.ratebumpbps"></a>`rateBumpBps` | `real` |  |
| <a name="fld-bump_config.creditbumpbps"></a>`creditBumpBps` | `real` |  |
| <a name="fld-bump_config.fxspotpct"></a>`fxSpotPct` | `real` |  |
| <a name="fld-bump_config.equityspotpct"></a>`equitySpotPct` | `real` |  |
| <a name="fld-bump_config.volshiftabs"></a>`volShiftAbs` | `real` |  |
| <a name="fld-bump_config.correlationshift"></a>`correlationShift` | `real` |  |
| <a name="fld-bump_config.thetadays"></a>`thetaDays` | `int` |  |

### <a name="type-sensitivity"></a>`sensitivity`

```sml
type sensitivity = {
  tradeId : string option,
  nettingSetId : string option,
  riskClass : Money.risk_class,
  factor : Money.risk_factor_key,
  bucket : string,
  tenor : string option,
  qualifier : string option,
  measure : measure_kind,
  currency : Money.currency,
  value : real
}
```

Structured additive sensitivity record ready for downstream VaR, ISDA SIMM CRIF, and FRTB SBA aggregation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sensitivity.tradeid"></a>`tradeId` | `string option` |  |
| <a name="fld-sensitivity.nettingsetid"></a>`nettingSetId` | `string option` |  |
| <a name="fld-sensitivity.riskclass"></a>`riskClass` | `Money.risk_class` |  |
| <a name="fld-sensitivity.factor"></a>`factor` | `Money.risk_factor_key` |  |
| <a name="fld-sensitivity.bucket"></a>`bucket` | `string` |  |
| <a name="fld-sensitivity.tenor"></a>`tenor` | `string option` |  |
| <a name="fld-sensitivity.qualifier"></a>`qualifier` | `string option` |  |
| <a name="fld-sensitivity.measure"></a>`measure` | `measure_kind` |  |
| <a name="fld-sensitivity.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-sensitivity.value"></a>`value` | `real` |  |

### <a name="type-valuation_cache"></a>`valuation_cache`

```sml
type valuation_cache
```

Mutable incremental pricing cache keyed by `(tradeId, dependencySha256Fingerprints)` skipping unaffected trades and curves on bumps.

### <a name="val-maxbumpfactors"></a>`maxBumpFactors`

```sml
val maxBumpFactors : int
```

Maximum distinct risk factors permitted in one automatic bump sweep (`4096`).

### <a name="val-defaultbumpconfig"></a>`defaultBumpConfig`

```sml
val defaultBumpConfig : bump_config
```

Default desk bump configuration ([`CentralDiff`](#con-centraldiff), 1 bp rate/credit, 1% FX/equity, 1% vol, 1% corr, 1-day Theta).

### <a name="val-newcache"></a>`newCache`

```sml
val newCache : unit -> valuation_cache
```

`newCache ()` creates an empty incremental [`valuation_cache`](#type-valuation_cache).

**Example** `#tradeHits (cacheStats (newCache ())) = 0`

### <a name="val-clearcache"></a>`clearCache`

```sml
val clearCache : valuation_cache -> unit
```

`clearCache cache` evicts all cached valuations and resets hit/miss counters.

### <a name="val-cachestats"></a>`cacheStats`

```sml
val cacheStats : valuation_cache -> {
  tradeHits : int,
  tradeMisses : int,
  curveRebuildsSaved : int
}
```

`cacheStats cache` returns cumulative incremental cache telemetry `(tradeHits, tradeMisses, curveRebuildsSaved)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cachestats.tradehits"></a>`tradeHits` | `int` |  |
| <a name="fld-cachestats.trademisses"></a>`tradeMisses` | `int` |  |
| <a name="fld-cachestats.curverebuildssaved"></a>`curveRebuildsSaved` | `int` |  |

### <a name="val-priceportfoliocached"></a>`pricePortfolioCached`

```sml
val pricePortfolioCached : valuation_cache -> Pricing.method -> {
  market : Market.t,
  fixings : Market.fixings
} -> Instrument.portfolio -> Xva.portfolio_fair_value
```

`pricePortfolioCached cache meth env pf` values `pf` reusing cached trade PVs whenever a trade's [`Instrument.dependencies`](../sig/INSTRUMENT.md#val-dependencies) fingerprints are unchanged.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-priceportfoliocached.market"></a>`market` | `Market.t` |  |
| <a name="fld-priceportfoliocached.fixings"></a>`fixings` | `Market.fixings` |  |

### <a name="val-fairvaluesensitivities"></a>`fairValueSensitivities`

```sml
val fairValueSensitivities : {
  cache : valuation_cache option,
  method : Pricing.method,
  bumps : bump_config,
  factors : Money.risk_factor_key list option
} -> {
  market : Market.t,
  fixings : Market.fixings
} -> Instrument.portfolio -> sensitivity vector
```

`fairValueSensitivities opts env pf` computes dependency-filtered bump-and-reprice Fair Value sensitivities for `pf`.

Bumps `#factors opts`, or all [`Market.riskFactors`](../sig/MARKET.md#val-riskfactors) relevant to `pf` when `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fairvaluesensitivities.cache"></a>`cache` | `valuation_cache option` |  |
| <a name="fld-fairvaluesensitivities.method"></a>`method` | `Pricing.method` |  |
| <a name="fld-fairvaluesensitivities.bumps"></a>`bumps` | `bump_config` |  |
| <a name="fld-fairvaluesensitivities.factors"></a>`factors` | `Money.risk_factor_key list option` |  |

### <a name="val-xvasensitivities"></a>`xvaSensitivities`

```sml
val xvaSensitivities : {
  cache : valuation_cache option,
  xvaConfig : Xva.config,
  bumps : bump_config,
  factors : Money.risk_factor_key list option
} -> {
  market : Market.t,
  fixings : Market.fixings,
  legalBook : Legal.book
} -> Instrument.portfolio -> {
  fairValueRisks : sensitivity vector,
  cvaRisks : sensitivity vector,
  totalXvaRisks : sensitivity vector
}
```

`xvaSensitivities opts env pf` computes Fair Value, CVA, and Total XVA sensitivities across `#factors opts` on shared `CRN` streams.

Re-simulates only netting sets whose trade and legal dependencies are dirtied by each bump.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xvasensitivities.cache"></a>`cache` | `valuation_cache option` |  |
| <a name="fld-xvasensitivities.xvaconfig"></a>`xvaConfig` | `Xva.config` |  |
| <a name="fld-xvasensitivities.bumps"></a>`bumps` | `bump_config` |  |
| <a name="fld-xvasensitivities.factors"></a>`factors` | `Money.risk_factor_key list option` |  |

### <a name="val-pv01"></a>`pv01`

```sml
val pv01 : {
  cache : valuation_cache option,
  method : Pricing.method,
  curveId : string
} -> {
  market : Market.t,
  fixings : Market.fixings
} -> Instrument.portfolio -> Money.amount
```

`pv01 opts env pf` computes parallel +1 bp Present Value of a Basis Point on `#curveId opts`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pv01.cache"></a>`cache` | `valuation_cache option` |  |
| <a name="fld-pv01.method"></a>`method` | `Pricing.method` |  |
| <a name="fld-pv01.curveid"></a>`curveId` | `string` |  |

### <a name="val-dv01ladder"></a>`dv01Ladder`

```sml
val dv01Ladder : sensitivity vector * string -> (string * real) vector
```

`dv01Ladder (risks, curveId)` extracts sorted `(tenorLabel, dv01Value)` pillars for `curveId` from `risks`.

### <a name="val-cs01ladder"></a>`cs01Ladder`

```sml
val cs01Ladder : sensitivity vector * string -> (string * real) vector
```

`cs01Ladder (risks, entityId)` extracts sorted `(tenorLabel, cs01Value)` credit pillars for `entityId` from `risks`.

### <a name="val-fxdeltatable"></a>`fxDeltaTable`

```sml
val fxDeltaTable : sensitivity vector -> {pair : string, delta : real} vector
```

`fxDeltaTable risks` aggregates net FX spot delta per currency pair from `risks`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fxdeltatable.pair"></a>`pair` | `string` |  |
| <a name="fld-fxdeltatable.delta"></a>`delta` | `real` |  |

### <a name="val-eqgreekstable"></a>`eqGreeksTable`

```sml
val eqGreeksTable : sensitivity vector -> {ticker : string, delta : real, gamma : real, vega : real} vector
```

`eqGreeksTable risks` aggregates net equity Delta, Gamma, and Vega per ticker from `risks`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eqgreekstable.ticker"></a>`ticker` | `string` |  |
| <a name="fld-eqgreekstable.delta"></a>`delta` | `real` |  |
| <a name="fld-eqgreekstable.gamma"></a>`gamma` | `real` |  |
| <a name="fld-eqgreekstable.vega"></a>`vega` | `real` |  |

### <a name="val-vegamatrix"></a>`vegaMatrix`

```sml
val vegaMatrix : sensitivity vector * string -> {
  expiries : string vector,
  strikes : string vector,
  values : LinAlg.mat
}
```

`vegaMatrix (risks, surfaceId)` pivots surface Vega sensitivities for `surfaceId` into an expiry-by-strike [`LinAlg.mat`](../../math/float/sig/LIN_ALG.md#type-mat).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-vegamatrix.expiries"></a>`expiries` | `string vector` |  |
| <a name="fld-vegamatrix.strikes"></a>`strikes` | `string vector` |  |
| <a name="fld-vegamatrix.values"></a>`values` | `LinAlg.mat` |  |

---

<sub>Generated by runedoc from lib/finance/risk\_sig.sml; do not edit.</sub>
