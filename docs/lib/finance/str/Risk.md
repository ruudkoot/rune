# structure Risk

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Risk**

|  |  |
| --- | --- |
| Signature | [`RISK`](../sig/RISK.md) |
| Status | required |
| Members | 19 |
| Tests | not listed |
| Source | [lib/finance/risk.sml](../../../../lib/finance/risk.sml) |

## Synopsis

```sml
structure Risk :> RISK
```

## Members

What each means is on [`RISK`](../sig/RISK.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bump_config`](../sig/RISK.md#type-bump_config) | `{correlationShift : real, creditBumpBps : real, equitySpotPct : real, fxSpotPct : real, rateBumpBps : real, scheme : diff_scheme, thetaDays : int, volShiftAbs : real}` |
| datatype | [`diff_scheme`](../sig/RISK.md#type-diff_scheme) | `ForwardDiff` &#124; `CentralDiff` |
| datatype | [`measure_kind`](../sig/RISK.md#type-measure_kind) | `BaseValue` &#124; `DeltaMeasure` &#124; `GammaMeasure` &#124; `VegaMeasure` &#124; `CurvatureMeasure` &#124; `ThetaMeasure` |
| type | [`sensitivity`](../sig/RISK.md#type-sensitivity) | `{bucket : string, currency : Money.currency, factor : Money.risk_factor_key, measure : measure_kind, nettingSetId : string option, qualifier : string option, riskClass : Money.risk_class, tenor : string option, tradeId : string option, value : real}` |
| type | [`valuation_cache`](../sig/RISK.md#type-valuation_cache) | *a type of its own* |
| val | [`cacheStats`](../sig/RISK.md#val-cachestats) | `valuation_cache -> {curveRebuildsSaved : int, tradeHits : int, tradeMisses : int}` |
| val | [`clearCache`](../sig/RISK.md#val-clearcache) | `valuation_cache -> unit` |
| val | [`cs01Ladder`](../sig/RISK.md#val-cs01ladder) | `sensitivity vector * string -> (string * real) vector` |
| val | [`defaultBumpConfig`](../sig/RISK.md#val-defaultbumpconfig) | `bump_config` |
| val | [`dv01Ladder`](../sig/RISK.md#val-dv01ladder) | `sensitivity vector * string -> (string * real) vector` |
| val | [`eqGreeksTable`](../sig/RISK.md#val-eqgreekstable) | `sensitivity vector -> {delta : real, gamma : real, ticker : string, vega : real} vector` |
| val | [`fairValueSensitivities`](../sig/RISK.md#val-fairvaluesensitivities) | `{bumps : bump_config, cache : valuation_cache option, factors : Money.risk_factor_key list option, method : Pricing.method} -> {fixings : Market.fixings, market : Market.t} -> {id : string, ourParty : string, reportingCurrency : Money.currency, trades : {book : string option, counterparty : string, csaId : string option, id : string, instrument : Instrument.t, masterAgreementId : string option, ourParty : string, tradeDate : CivilDate.t} vector} -> sensitivity vector` |
| val | [`fxDeltaTable`](../sig/RISK.md#val-fxdeltatable) | `sensitivity vector -> {delta : real, pair : string} vector` |
| val | [`maxBumpFactors`](../sig/RISK.md#val-maxbumpfactors) | `int` |
| val | [`newCache`](../sig/RISK.md#val-newcache) | `unit -> valuation_cache` |
| val | [`pricePortfolioCached`](../sig/RISK.md#val-priceportfoliocached) | `valuation_cache -> Pricing.method -> {fixings : Market.fixings, market : Market.t} -> {id : string, ourParty : string, reportingCurrency : Money.currency, trades : {book : string option, counterparty : string, csaId : string option, id : string, instrument : Instrument.t, masterAgreementId : string option, ourParty : string, tradeDate : CivilDate.t} vector} -> {portfolioId : string, reportingCurrency : Money.currency, totalNpv : {amount : real, currency : Money.currency}, tradeNpvs : (string * {amount : real, currency : Money.currency}) vector}` |
| val | [`pv01`](../sig/RISK.md#val-pv01) | `{cache : valuation_cache option, curveId : string, method : Pricing.method} -> {fixings : Market.fixings, market : Market.t} -> {id : string, ourParty : string, reportingCurrency : Money.currency, trades : {book : string option, counterparty : string, csaId : string option, id : string, instrument : Instrument.t, masterAgreementId : string option, ourParty : string, tradeDate : CivilDate.t} vector} -> {amount : real, currency : Money.currency}` |
| val | [`vegaMatrix`](../sig/RISK.md#val-vegamatrix) | `sensitivity vector * string -> {expiries : string vector, strikes : string vector, values : real Tensor.t}` |
| val | [`xvaSensitivities`](../sig/RISK.md#val-xvasensitivities) | `{bumps : bump_config, cache : valuation_cache option, factors : Money.risk_factor_key list option, xvaConfig : {mc : {antithetic : bool, maxStepsPerYear : int, model : {currencyHw1f : (Money.currency * {meanReversion : real, sigma : real}) list, defaultHw1f : {meanReversion : real, sigma : real}, equityModels : (string * MonteCarlo.equity_dynamics) list, lsmPolynomialDegree : int}, numPaths : int, seed : Word64.word, timeGrid : CivilDate.t vector option}, mode : Xva.xva_mode, mvaInitialMarginQuantile : real, pfeQuantile1 : real, pfeQuantile2 : real, wrongWayCorrelation : bool}} -> {fixings : Market.fixings, legalBook : Legal.book, market : Market.t} -> {id : string, ourParty : string, reportingCurrency : Money.currency, trades : {book : string option, counterparty : string, csaId : string option, id : string, instrument : Instrument.t, masterAgreementId : string option, ourParty : string, tradeDate : CivilDate.t} vector} -> {cvaRisks : sensitivity vector, fairValueRisks : sensitivity vector, totalXvaRisks : sensitivity vector}` |

---

<sub>Generated by runedoc from lib/finance/risk.sml; do not edit.</sub>
