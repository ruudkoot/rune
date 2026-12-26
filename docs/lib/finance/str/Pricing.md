# structure Pricing

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Pricing**

|  |  |
| --- | --- |
| Signature | [`PRICING`](../sig/PRICING.md) |
| Status | required |
| Members | 24 |
| Tests | not listed |
| Source | [lib/finance/pricing.sml](../../../../lib/finance/pricing.sml) |

## Synopsis

```sml
structure Pricing :> PRICING
```

## Members

What each means is on [`PRICING`](../sig/PRICING.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`bond_metrics`](../sig/PRICING.md#type-bond_metrics) | `{accruedInterestPct : real, cleanPricePct : real, convexity : real, dirtyPricePct : real, macaulayDuration : real, modifiedDuration : real, npv : {amount : real, currency : Money.currency}, ytm : real, zSpreadBps : real}` |
| type | [`cds_metrics`](../sig/PRICING.md#type-cds_metrics) | `{accruedPremium : real, cleanNpv : real, npv : {amount : real, currency : Money.currency}, parSpreadBps : real, premiumLegPv : real, protectionLegPv : real, rpv01 : real}` |
| type | [`heston_params`](../sig/PRICING.md#type-heston_params) | `{kappa : real, rho : real, theta : real, v0 : real, xi : real}` |
| datatype | [`method`](../sig/PRICING.md#type-method) | `Analytical` &#124; `HestonFourier` &#124; `Pde1d` &#124; `MonteCarloMethod` &#124; `AutoMethod` |
| type | [`option_greeks`](../sig/PRICING.md#type-option_greeks) | `{delta : real, foreignRho : real option, gamma : real, price : real, rho : real, thetaPerDay : real, vanna : real, vega : real, volga : real}` |
| type | [`pde_config`](../sig/PRICING.md#type-pde_config) | `{rannacherSteps : int, spaceNodes : int, stdDevs : real, timeSteps : int}` |
| type | [`swap_metrics`](../sig/PRICING.md#type-swap_metrics) | `{annuity : real, fixedLegPv : real, floatLegPv : real, npv : {amount : real, currency : Money.currency}, parRate : real}` |
| type | [`valuation`](../sig/PRICING.md#type-valuation) | `{methodUsed : string, nativeNpv : Money.bag, npv : {amount : real, currency : Money.currency}, stdError : real option}` |
| val | [`bachelier`](../sig/PRICING.md#val-bachelier) | `{discountFactor : real, expiry : real, forward : real, normalVol : real, optionKind : Instrument.call_put, strike : real} -> {deltaFwd : real, gammaFwd : real, normalVega : real, price : real}` |
| val | [`black76`](../sig/PRICING.md#val-black76) | `{discountFactor : real, expiry : real, forward : real, optionKind : Instrument.call_put, strike : real, vol : real} -> {deltaFwd : real, gammaFwd : real, price : real, vega : real}` |
| val | [`blackScholes`](../sig/PRICING.md#val-blackscholes) | `{divYield : real, expiry : real, optionKind : Instrument.call_put, rate : real, spot : real, strike : real, vol : real} -> option_greeks` |
| val | [`bondMetrics`](../sig/PRICING.md#val-bondmetrics) | `{fixings : Market.fixings, market : Market.t} -> Instrument.t -> bond_metrics` |
| val | [`cdsMetrics`](../sig/PRICING.md#val-cdsmetrics) | `{fixings : Market.fixings, market : Market.t} -> Instrument.t -> cds_metrics` |
| val | [`defaultPdeConfig`](../sig/PRICING.md#val-defaultpdeconfig) | `pde_config` |
| val | [`garmanKohlhagen`](../sig/PRICING.md#val-garmankohlhagen) | `{domRate : real, expiry : real, forRate : real, optionKind : Instrument.call_put, spot : real, strike : real, vol : real} -> option_greeks` |
| val | [`hestonEuropean`](../sig/PRICING.md#val-hestoneuropean) | `heston_params -> {divYield : real, expiry : real, optionKind : Instrument.call_put, rate : real, spot : real, strike : real} -> real` |
| val | [`impliedVolBlack`](../sig/PRICING.md#val-impliedvolblack) | `{discountFactor : real, expiry : real, forward : real, optionKind : Instrument.call_put, strike : real, targetPrice : real} -> real` |
| val | [`maxPdeGridNodes`](../sig/PRICING.md#val-maxpdegridnodes) | `int` |
| val | [`optionGreeks`](../sig/PRICING.md#val-optiongreeks) | `method -> {fixings : Market.fixings, market : Market.t} -> Instrument.t -> option_greeks` |
| val | [`priceContract`](../sig/PRICING.md#val-pricecontract) | `{antithetic : bool, maxStepsPerYear : int, model : {currencyHw1f : (Money.currency * {meanReversion : real, sigma : real}) list, defaultHw1f : {meanReversion : real, sigma : real}, equityModels : (string * MonteCarlo.equity_dynamics) list, lsmPolynomialDegree : int}, numPaths : int, seed : Word64.word, timeGrid : CivilDate.t vector option} -> {fixings : Market.fixings, market : Market.t, reportingCurrency : Money.currency} -> Contract.t -> valuation` |
| val | [`priceInstrument`](../sig/PRICING.md#val-priceinstrument) | `method -> {fixings : Market.fixings, market : Market.t, reportingCurrency : Money.currency} -> Instrument.t -> valuation` |
| val | [`priceInstrumentWithLimits`](../sig/PRICING.md#val-priceinstrumentwithlimits) | `{maxBootstrapIters : int, maxCurvePillars : int, maxGridDates : int, maxLsmDegree : int, maxPaths : int, maxPdeSpaceNodes : int, maxPdeTimeSteps : int, maxScenarioCells : IntInf.int} -> method -> {fixings : Market.fixings, market : Market.t, reportingCurrency : Money.currency} -> Instrument.t -> valuation` |
| val | [`priceTrade`](../sig/PRICING.md#val-pricetrade) | `method -> {fixings : Market.fixings, market : Market.t, perspective : string, reportingCurrency : Money.currency} -> {book : string option, counterparty : string, csaId : string option, id : string, instrument : Instrument.t, masterAgreementId : string option, ourParty : string, tradeDate : CivilDate.t} -> valuation` |
| val | [`swapMetrics`](../sig/PRICING.md#val-swapmetrics) | `{fixings : Market.fixings, market : Market.t} -> Instrument.t -> swap_metrics` |

---

<sub>Generated by runedoc from lib/finance/pricing.sml; do not edit.</sub>
