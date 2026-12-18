# signature XVA

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **XVA**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/finance/xva\_sig.sml](../../../../lib/finance/xva_sig.sml) |

## Synopsis

```sml
signature XVA
structure Xva :> XVA
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Xva`](../str/Xva.md) |  | [lib/finance/xva.sml](../../../../lib/finance/xva.sml) |

Portfolio fair-value and linearized bilateral XVA valuation engine:
ISDA Master Agreement netting-set resolution, CSA collateral dynamics with
Margin Period of Risk (MPoR), exposure profiles (EPE/ENE/EffEPE/PFE),
CVA/DVA/FCA/FBA/ColVA/MVA, and pre-deal marginal incremental XVA.

## Interface

<pre>
signature XVA =
sig
  datatype <a href="#type-xva_mode">xva_mode</a> =
      <a href="#con-unilateralcva">UnilateralCva</a>
    | <a href="#con-bilateralcvadva">BilateralCvaDva</a>
    | <a href="#con-fulllinearxva">FullLinearXva</a>
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.mode">mode</a> : xva_mode,
    <a href="#fld-config.mc">mc</a> : MonteCarlo.config,
    <a href="#fld-config.pfequantile1">pfeQuantile1</a> : real,
    <a href="#fld-config.pfequantile2">pfeQuantile2</a> : real,
    <a href="#fld-config.mvainitialmarginquantile">mvaInitialMarginQuantile</a> : real,
    <a href="#fld-config.wrongwaycorrelation">wrongWayCorrelation</a> : bool
  }
  type <a href="#type-exposure_profile">exposure_profile</a> = {
    <a href="#fld-exposure_profile.dates">dates</a> : CivilDate.t vector,
    <a href="#fld-exposure_profile.yearfracs">yearFracs</a> : real vector,
    <a href="#fld-exposure_profile.expectedmtm">expectedMtM</a> : real vector,
    <a href="#fld-exposure_profile.epe">epe</a> : real vector,
    <a href="#fld-exposure_profile.ene">ene</a> : real vector,
    <a href="#fld-exposure_profile.effectiveepe">effectiveEpe</a> : real vector,
    <a href="#fld-exposure_profile.pfe1">pfe1</a> : real vector,
    <a href="#fld-exposure_profile.pfe2">pfe2</a> : real vector,
    <a href="#fld-exposure_profile.expectedcollateral">expectedCollateral</a> : real vector
  }
  type <a href="#type-xva_amounts">xva_amounts</a> = {
    <a href="#fld-xva_amounts.currency">currency</a> : Money.currency,
    <a href="#fld-xva_amounts.basefairvalue">baseFairValue</a> : real,
    <a href="#fld-xva_amounts.cva">cva</a> : real,
    <a href="#fld-xva_amounts.dva">dva</a> : real,
    <a href="#fld-xva_amounts.fca">fca</a> : real,
    <a href="#fld-xva_amounts.fba">fba</a> : real,
    <a href="#fld-xva_amounts.fva">fva</a> : real,
    <a href="#fld-xva_amounts.colva">colva</a> : real,
    <a href="#fld-xva_amounts.mva">mva</a> : real,
    <a href="#fld-xva_amounts.totalxva">totalXva</a> : real,
    <a href="#fld-xva_amounts.adjustedvalue">adjustedValue</a> : real
  }
  type <a href="#type-netting_set_report">netting_set_report</a> = {
    <a href="#fld-netting_set_report.nettingset">nettingSet</a> : Legal.netting_set,
    <a href="#fld-netting_set_report.uncollateralizedprofile">uncollateralizedProfile</a> : exposure_profile,
    <a href="#fld-netting_set_report.collateralizedprofile">collateralizedProfile</a> : exposure_profile,
    <a href="#fld-netting_set_report.amounts">amounts</a> : xva_amounts
  }
  type <a href="#type-portfolio_fair_value">portfolio_fair_value</a> = {
    <a href="#fld-portfolio_fair_value.portfolioid">portfolioId</a> : string,
    <a href="#fld-portfolio_fair_value.reportingcurrency">reportingCurrency</a> : Money.currency,
    <a href="#fld-portfolio_fair_value.totalnpv">totalNpv</a> : Money.amount,
    <a href="#fld-portfolio_fair_value.tradenpvs">tradeNpvs</a> : (string * Money.amount) vector
  }
  type <a href="#type-portfolio_xva_report">portfolio_xva_report</a> = {
    <a href="#fld-portfolio_xva_report.portfolioid">portfolioId</a> : string,
    <a href="#fld-portfolio_xva_report.reportingcurrency">reportingCurrency</a> : Money.currency,
    <a href="#fld-portfolio_xva_report.totals">totals</a> : xva_amounts,
    <a href="#fld-portfolio_xva_report.unnettedepepeak">unnettedEpePeak</a> : real,
    <a href="#fld-portfolio_xva_report.netteduncollateralizedepepeak">nettedUncollateralizedEpePeak</a> : real,
    <a href="#fld-portfolio_xva_report.collateralizedepepeak">collateralizedEpePeak</a> : real,
    <a href="#fld-portfolio_xva_report.nettingbenefitratio">nettingBenefitRatio</a> : real,
    <a href="#fld-portfolio_xva_report.nettingsets">nettingSets</a> : netting_set_report vector
  }
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-valueportfoliofairvalue">valuePortfolioFairValue</a> : Pricing.method -&gt; {
    <a href="#fld-valueportfoliofairvalue.market">market</a> : Market.t,
    <a href="#fld-valueportfoliofairvalue.fixings">fixings</a> : Market.fixings
  } -&gt; Instrument.portfolio -&gt; portfolio_fair_value
  val <a href="#val-valueportfolioxva">valuePortfolioXva</a> : config -&gt; {
    <a href="#fld-valueportfolioxva.market">market</a> : Market.t,
    <a href="#fld-valueportfolioxva.fixings">fixings</a> : Market.fixings,
    <a href="#fld-valueportfolioxva.legalbook">legalBook</a> : Legal.book
  } -&gt; Instrument.portfolio -&gt; portfolio_xva_report
  val <a href="#val-incrementalxva">incrementalXva</a> : config -&gt; {
    <a href="#fld-incrementalxva.market">market</a> : Market.t,
    <a href="#fld-incrementalxva.fixings">fixings</a> : Market.fixings,
    <a href="#fld-incrementalxva.legalbook">legalBook</a> : Legal.book,
    <a href="#fld-incrementalxva.existingportfolio">existingPortfolio</a> : Instrument.portfolio,
    <a href="#fld-incrementalxva.candidatetrade">candidateTrade</a> : Instrument.trade
  } -&gt; {standaloneXva : xva_amounts, marginalXva : xva_amounts}
end
</pre>

### <a name="type-xva_mode"></a>`xva_mode`

```sml
datatype xva_mode =
    UnilateralCva
  | BilateralCvaDva
  | FullLinearXva
```

Linearized XVA valuation scope controlling bilateral survival conditioning and funding terms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unilateralcva"></a>`UnilateralCva` |  | Counterparty CVA only (`S_own = 1`, `DVA = FVA = ColVA = MVA = 0`). |
| <a name="con-bilateralcvadva"></a>`BilateralCvaDva` |  | Bilateral survival-conditioned CVA and DVA (`FVA = ColVA = MVA = 0`). |
| <a name="con-fulllinearxva"></a>`FullLinearXva` |  | Full linearized decomposition: CVA + DVA + FVA (`FCA + FBA`) + ColVA + MVA. |

### <a name="type-config"></a>`config`

```sml
type config = {
  mode : xva_mode,
  mc : MonteCarlo.config,
  pfeQuantile1 : real,
  pfeQuantile2 : real,
  mvaInitialMarginQuantile : real,
  wrongWayCorrelation : bool
}
```

Portfolio XVA simulation and quantile configuration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.mode"></a>`mode` | `xva_mode` |  |
| <a name="fld-config.mc"></a>`mc` | `MonteCarlo.config` |  |
| <a name="fld-config.pfequantile1"></a>`pfeQuantile1` | `real` |  |
| <a name="fld-config.pfequantile2"></a>`pfeQuantile2` | `real` |  |
| <a name="fld-config.mvainitialmarginquantile"></a>`mvaInitialMarginQuantile` | `real` |  |
| <a name="fld-config.wrongwaycorrelation"></a>`wrongWayCorrelation` | `bool` |  |

### <a name="type-exposure_profile"></a>`exposure_profile`

```sml
type exposure_profile = {
  dates : CivilDate.t vector,
  yearFracs : real vector,
  expectedMtM : real vector,
  epe : real vector,
  ene : real vector,
  effectiveEpe : real vector,
  pfe1 : real vector,
  pfe2 : real vector,
  expectedCollateral : real vector
}
```

Term-structure exposure profile on the simulation grid for plotting and regulatory reporting.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exposure_profile.dates"></a>`dates` | `CivilDate.t vector` |  |
| <a name="fld-exposure_profile.yearfracs"></a>`yearFracs` | `real vector` |  |
| <a name="fld-exposure_profile.expectedmtm"></a>`expectedMtM` | `real vector` |  |
| <a name="fld-exposure_profile.epe"></a>`epe` | `real vector` |  |
| <a name="fld-exposure_profile.ene"></a>`ene` | `real vector` |  |
| <a name="fld-exposure_profile.effectiveepe"></a>`effectiveEpe` | `real vector` |  |
| <a name="fld-exposure_profile.pfe1"></a>`pfe1` | `real vector` |  |
| <a name="fld-exposure_profile.pfe2"></a>`pfe2` | `real vector` |  |
| <a name="fld-exposure_profile.expectedcollateral"></a>`expectedCollateral` | `real vector` |  |

### <a name="type-xva_amounts"></a>`xva_amounts`

```sml
type xva_amounts = {
  currency : Money.currency,
  baseFairValue : real,
  cva : real,
  dva : real,
  fca : real,
  fba : real,
  fva : real,
  colva : real,
  mva : real,
  totalXva : real,
  adjustedValue : real
}
```

Signed valuation adjustments in reporting currency (`adjustedValue = baseFairValue + totalXva`, with `cva <= 0`, `dva >= 0`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-xva_amounts.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-xva_amounts.basefairvalue"></a>`baseFairValue` | `real` |  |
| <a name="fld-xva_amounts.cva"></a>`cva` | `real` |  |
| <a name="fld-xva_amounts.dva"></a>`dva` | `real` |  |
| <a name="fld-xva_amounts.fca"></a>`fca` | `real` |  |
| <a name="fld-xva_amounts.fba"></a>`fba` | `real` |  |
| <a name="fld-xva_amounts.fva"></a>`fva` | `real` |  |
| <a name="fld-xva_amounts.colva"></a>`colva` | `real` |  |
| <a name="fld-xva_amounts.mva"></a>`mva` | `real` |  |
| <a name="fld-xva_amounts.totalxva"></a>`totalXva` | `real` |  |
| <a name="fld-xva_amounts.adjustedvalue"></a>`adjustedValue` | `real` |  |

### <a name="type-netting_set_report"></a>`netting_set_report`

```sml
type netting_set_report = {
  nettingSet : Legal.netting_set,
  uncollateralizedProfile : exposure_profile,
  collateralizedProfile : exposure_profile,
  amounts : xva_amounts
}
```

Per-netting-set XVA report comparing uncollateralized and CSA-collateralized exposure profiles.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-netting_set_report.nettingset"></a>`nettingSet` | `Legal.netting_set` |  |
| <a name="fld-netting_set_report.uncollateralizedprofile"></a>`uncollateralizedProfile` | `exposure_profile` |  |
| <a name="fld-netting_set_report.collateralizedprofile"></a>`collateralizedProfile` | `exposure_profile` |  |
| <a name="fld-netting_set_report.amounts"></a>`amounts` | `xva_amounts` |  |

### <a name="type-portfolio_fair_value"></a>`portfolio_fair_value`

```sml
type portfolio_fair_value = {
  portfolioId : string,
  reportingCurrency : Money.currency,
  totalNpv : Money.amount,
  tradeNpvs : (string * Money.amount) vector
}
```

Portfolio Fair Value mode summary with per-trade valuations.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-portfolio_fair_value.portfolioid"></a>`portfolioId` | `string` |  |
| <a name="fld-portfolio_fair_value.reportingcurrency"></a>`reportingCurrency` | `Money.currency` |  |
| <a name="fld-portfolio_fair_value.totalnpv"></a>`totalNpv` | `Money.amount` |  |
| <a name="fld-portfolio_fair_value.tradenpvs"></a>`tradeNpvs` | `(string * Money.amount) vector` |  |

### <a name="type-portfolio_xva_report"></a>`portfolio_xva_report`

```sml
type portfolio_xva_report = {
  portfolioId : string,
  reportingCurrency : Money.currency,
  totals : xva_amounts,
  unnettedEpePeak : real,
  nettedUncollateralizedEpePeak : real,
  collateralizedEpePeak : real,
  nettingBenefitRatio : real,
  nettingSets : netting_set_report vector
}
```

Complete portfolio XVA report aggregating all unnetted singletons and ISDA netting sets.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-portfolio_xva_report.portfolioid"></a>`portfolioId` | `string` |  |
| <a name="fld-portfolio_xva_report.reportingcurrency"></a>`reportingCurrency` | `Money.currency` |  |
| <a name="fld-portfolio_xva_report.totals"></a>`totals` | `xva_amounts` |  |
| <a name="fld-portfolio_xva_report.unnettedepepeak"></a>`unnettedEpePeak` | `real` |  |
| <a name="fld-portfolio_xva_report.netteduncollateralizedepepeak"></a>`nettedUncollateralizedEpePeak` | `real` |  |
| <a name="fld-portfolio_xva_report.collateralizedepepeak"></a>`collateralizedEpePeak` | `real` |  |
| <a name="fld-portfolio_xva_report.nettingbenefitratio"></a>`nettingBenefitRatio` | `real` |  |
| <a name="fld-portfolio_xva_report.nettingsets"></a>`nettingSets` | `netting_set_report vector` |  |

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default XVA configuration ([`FullLinearXva`](#con-fulllinearxva), `pfeQuantile1 = 0.95`, `pfeQuantile2 = 0.99`, `mvaInitialMarginQuantile = 0.99`).

### <a name="val-valueportfoliofairvalue"></a>`valuePortfolioFairValue`

```sml
val valuePortfolioFairValue : Pricing.method -> {
  market : Market.t,
  fixings : Market.fixings
} -> Instrument.portfolio -> portfolio_fair_value
```

`valuePortfolioFairValue meth env pf` values all trades in `pf` in Fair Value mode under `meth` (zero credit/funding adjustments).

**Example** `let val pf = {id = "EMPTY", ourParty = "US", reportingCurrency = Money.usd, trades = Vector.fromList []} val m = Market.empty (CivilDate.fromYmd {year = 2026, month = 1, day = 1}) val fv = valuePortfolioFairValue Pricing.Analytical {market = m, fixings = Market.emptyFixings} pf in Real.abs (#amount (#totalNpv fv)) < 1.0e~15 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-valueportfoliofairvalue.market"></a>`market` | `Market.t` |  |
| <a name="fld-valueportfoliofairvalue.fixings"></a>`fixings` | `Market.fixings` |  |

### <a name="val-valueportfolioxva"></a>`valuePortfolioXva`

```sml
val valuePortfolioXva : config -> {
  market : Market.t,
  fixings : Market.fixings,
  legalBook : Legal.book
} -> Instrument.portfolio -> portfolio_xva_report
```

`valuePortfolioXva cfg env pf` resolves netting sets, simulates joint correlated scenarios, models CSA `MPoR` collateral, and computes portfolio XVA.

Evaluates pathwise trade MtMs without nested MC using [`Legal.resolveNettingSets`](../sig/LEGAL.md#val-resolvenettingsets) as of `Market.asOf (#market env)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-valueportfolioxva.market"></a>`market` | `Market.t` |  |
| <a name="fld-valueportfolioxva.fixings"></a>`fixings` | `Market.fixings` |  |
| <a name="fld-valueportfolioxva.legalbook"></a>`legalBook` | `Legal.book` |  |

### <a name="val-incrementalxva"></a>`incrementalXva`

```sml
val incrementalXva : config -> {
  market : Market.t,
  fixings : Market.fixings,
  legalBook : Legal.book,
  existingPortfolio : Instrument.portfolio,
  candidateTrade : Instrument.trade
} -> {standaloneXva : xva_amounts, marginalXva : xva_amounts}
```

`incrementalXva cfg env` computes both standalone XVA and pre-deal marginal XVA (`XVA(pf + trade) - XVA(pf)`) of `#candidateTrade env` on common random numbers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-incrementalxva.market"></a>`market` | `Market.t` |  |
| <a name="fld-incrementalxva.fixings"></a>`fixings` | `Market.fixings` |  |
| <a name="fld-incrementalxva.legalbook"></a>`legalBook` | `Legal.book` |  |
| <a name="fld-incrementalxva.existingportfolio"></a>`existingPortfolio` | `Instrument.portfolio` |  |
| <a name="fld-incrementalxva.candidatetrade"></a>`candidateTrade` | `Instrument.trade` |  |

---

<sub>Generated by runedoc from lib/finance/xva\_sig.sml; do not edit.</sub>
