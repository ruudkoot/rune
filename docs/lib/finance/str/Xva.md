# structure Xva

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Xva**

|  |  |
| --- | --- |
| Signature | [`XVA`](../sig/XVA.md) |
| Status | required |
| Members | 11 |
| Tests | not listed |
| Source | [lib/finance/xva.sml](../../../../lib/finance/xva.sml) |

## Synopsis

```sml
structure Xva :> XVA
```

## Members

What each means is on [`XVA`](../sig/XVA.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`config`](../sig/XVA.md#type-config) | `{mc : {antithetic : bool, maxStepsPerYear : int, model : {currencyHw1f : (Money.currency * {meanReversion : real, sigma : real}) list, defaultHw1f : {meanReversion : real, sigma : real}, equityModels : (string * MonteCarlo.equity_dynamics) list, lsmPolynomialDegree : int}, numPaths : int, seed : Word64.word, timeGrid : CivilDate.t vector option}, mode : xva_mode, mvaInitialMarginQuantile : real, pfeQuantile1 : real, pfeQuantile2 : real, wrongWayCorrelation : bool}` |
| type | [`exposure_profile`](../sig/XVA.md#type-exposure_profile) | `{dates : CivilDate.t vector, effectiveEpe : real vector, ene : real vector, epe : real vector, expectedCollateral : real vector, expectedMtM : real vector, pfe1 : real vector, pfe2 : real vector, yearFracs : real vector}` |
| type | [`netting_set_report`](../sig/XVA.md#type-netting_set_report) | `{amounts : xva_amounts, collateralizedProfile : exposure_profile, nettingSet : {allTradeIds : string list, counterparty : string, isNetted : bool, masterAgreement : {closeOutNettingEnforceable : bool, effectiveDate : CivilDate.t, eligibleProducts : Legal.product_class list option, id : string, partyA : string, partyB : string, terminationDate : CivilDate.t option, version : Legal.isda_version} option, nettingSetId : string, pools : {csa : {baseCurrency : Money.currency, collateralCurveId : string, effectiveDate : CivilDate.t, eligibleProducts : Legal.product_class list option, id : string, independentAmount : real, marginCalendar : BusinessCalendar.t, marginPeriodOfRiskDays : int, masterAgreementId : string, mtaCpty : real, mtaOwn : real, postingDirection : Legal.posting_direction, terminationDate : CivilDate.t option, thresholdCpty : real, thresholdOwn : real} option, poolId : string, tradeIds : string list} list}, uncollateralizedProfile : exposure_profile}` |
| type | [`portfolio_fair_value`](../sig/XVA.md#type-portfolio_fair_value) | `{portfolioId : string, reportingCurrency : Money.currency, totalNpv : {amount : real, currency : Money.currency}, tradeNpvs : (string * {amount : real, currency : Money.currency}) vector}` |
| type | [`portfolio_xva_report`](../sig/XVA.md#type-portfolio_xva_report) | `{collateralizedEpePeak : real, nettedUncollateralizedEpePeak : real, nettingBenefitRatio : real, nettingSets : netting_set_report vector, portfolioId : string, reportingCurrency : Money.currency, totals : xva_amounts, unnettedEpePeak : real}` |
| type | [`xva_amounts`](../sig/XVA.md#type-xva_amounts) | `{adjustedValue : real, baseFairValue : real, colva : real, currency : Money.currency, cva : real, dva : real, fba : real, fca : real, fva : real, mva : real, totalXva : real}` |
| datatype | [`xva_mode`](../sig/XVA.md#type-xva_mode) | `UnilateralCva` &#124; `BilateralCvaDva` &#124; `FullLinearXva` |
| val | [`defaultConfig`](../sig/XVA.md#val-defaultconfig) | `config` |
| val | [`incrementalXva`](../sig/XVA.md#val-incrementalxva) | `config -> {candidateTrade : {book : string option, counterparty : string, csaId : string option, id : string, instrument : Instrument.t, masterAgreementId : string option, ourParty : string, tradeDate : CivilDate.t}, existingPortfolio : {id : string, ourParty : string, reportingCurrency : Money.currency, trades : {book : string option, counterparty : string, csaId : string option, id : string, instrument : Instrument.t, masterAgreementId : string option, ourParty : string, tradeDate : CivilDate.t} vector}, fixings : Market.fixings, legalBook : Legal.book, market : Market.t} -> {marginalXva : xva_amounts, standaloneXva : xva_amounts}` |
| val | [`valuePortfolioFairValue`](../sig/XVA.md#val-valueportfoliofairvalue) | `Pricing.method -> {fixings : Market.fixings, market : Market.t} -> {id : string, ourParty : string, reportingCurrency : Money.currency, trades : {book : string option, counterparty : string, csaId : string option, id : string, instrument : Instrument.t, masterAgreementId : string option, ourParty : string, tradeDate : CivilDate.t} vector} -> portfolio_fair_value` |
| val | [`valuePortfolioXva`](../sig/XVA.md#val-valueportfolioxva) | `config -> {fixings : Market.fixings, legalBook : Legal.book, market : Market.t} -> {id : string, ourParty : string, reportingCurrency : Money.currency, trades : {book : string option, counterparty : string, csaId : string option, id : string, instrument : Instrument.t, masterAgreementId : string option, ourParty : string, tradeDate : CivilDate.t} vector} -> portfolio_xva_report` |

---

<sub>Generated by runedoc from lib/finance/xva.sml; do not edit.</sub>
