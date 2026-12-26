# signature LEGAL

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **LEGAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/finance/legal\_sig.sml](../../../../lib/finance/legal_sig.sml) |

## Synopsis

```sml
signature LEGAL
structure Legal :> LEGAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Legal`](../str/Legal.md) |  | [lib/finance/legal.sml](../../../../lib/finance/legal.sml) |

Point-in-time legal agreements: counterparty credit and funding profiles,
ISDA 1992/2002 Master Agreements, VM/IM Credit Support Annexes (thresholds,
MTAs, independent amounts, one-way/two-way posting, Margin Period of Risk),
and deterministic as-of netting-set and collateral-pool resolution.

**Equivalents** OpenGamma Strata `LegalEntity` / `IsdaCreditCurve`; ORE `NettingSetManager`.

## Interface

<pre>
signature LEGAL =
sig
  type <a href="#type-party_id">party_id</a> = string
  datatype <a href="#type-product_class">product_class</a> =
      <a href="#con-cashproduct">CashProduct</a>
    | <a href="#con-fxproduct">FxProduct</a>
    | <a href="#con-equityproduct">EquityProduct</a>
    | <a href="#con-ratesproduct">RatesProduct</a>
    | <a href="#con-creditproduct">CreditProduct</a>
    | <a href="#con-hybridproduct">HybridProduct</a>
  type <a href="#type-party">party</a> = {
    <a href="#fld-party.id">id</a> : party_id,
    <a href="#fld-party.name">name</a> : string,
    <a href="#fld-party.creditcurveid">creditCurveId</a> : string,
    <a href="#fld-party.fundingspreadposbps">fundingSpreadPosBps</a> : real,
    <a href="#fld-party.fundingspreadnegbps">fundingSpreadNegBps</a> : real,
    <a href="#fld-party.rating">rating</a> : string option
  }
  datatype <a href="#type-isda_version">isda_version</a> =
      <a href="#con-isda1992">Isda1992</a>
    | <a href="#con-isda2002">Isda2002</a>
  type <a href="#type-master_agreement">master_agreement</a> = {
    <a href="#fld-master_agreement.id">id</a> : string,
    <a href="#fld-master_agreement.version">version</a> : isda_version,
    <a href="#fld-master_agreement.partya">partyA</a> : party_id,
    <a href="#fld-master_agreement.partyb">partyB</a> : party_id,
    <a href="#fld-master_agreement.effectivedate">effectiveDate</a> : CivilDate.t,
    <a href="#fld-master_agreement.terminationdate">terminationDate</a> : CivilDate.t option,
    <a href="#fld-master_agreement.closeoutnettingenforceable">closeOutNettingEnforceable</a> : bool,
    <a href="#fld-master_agreement.eligibleproducts">eligibleProducts</a> : product_class list option
  }
  datatype <a href="#type-posting_direction">posting_direction</a> =
      <a href="#con-twoway">TwoWay</a>
    | <a href="#con-onewaycounterpartyposts">OneWayCounterpartyPosts</a>
    | <a href="#con-onewaywepost">OneWayWePost</a>
  type <a href="#type-csa">csa</a> = {
    <a href="#fld-csa.id">id</a> : string,
    <a href="#fld-csa.masteragreementid">masterAgreementId</a> : string,
    <a href="#fld-csa.effectivedate">effectiveDate</a> : CivilDate.t,
    <a href="#fld-csa.terminationdate">terminationDate</a> : CivilDate.t option,
    <a href="#fld-csa.basecurrency">baseCurrency</a> : Money.currency,
    <a href="#fld-csa.collateralcurveid">collateralCurveId</a> : string,
    <a href="#fld-csa.postingdirection">postingDirection</a> : posting_direction,
    <a href="#fld-csa.thresholdcpty">thresholdCpty</a> : real,
    <a href="#fld-csa.thresholdown">thresholdOwn</a> : real,
    <a href="#fld-csa.mtacpty">mtaCpty</a> : real,
    <a href="#fld-csa.mtaown">mtaOwn</a> : real,
    <a href="#fld-csa.independentamount">independentAmount</a> : real,
    <a href="#fld-csa.marginperiodofriskdays">marginPeriodOfRiskDays</a> : int,
    <a href="#fld-csa.margincalendar">marginCalendar</a> : BusinessCalendar.t,
    <a href="#fld-csa.eligibleproducts">eligibleProducts</a> : product_class list option
  }
  type <a href="#type-book">book</a>
  type <a href="#type-trade_ref">trade_ref</a> = {
    <a href="#fld-trade_ref.tradeid">tradeId</a> : string,
    <a href="#fld-trade_ref.ourparty">ourParty</a> : party_id,
    <a href="#fld-trade_ref.counterparty">counterparty</a> : party_id,
    <a href="#fld-trade_ref.productclass">productClass</a> : product_class,
    <a href="#fld-trade_ref.masteragreementid">masterAgreementId</a> : string option,
    <a href="#fld-trade_ref.csaid">csaId</a> : string option
  }
  type <a href="#type-collateral_pool">collateral_pool</a> = {
    <a href="#fld-collateral_pool.poolid">poolId</a> : string,
    <a href="#fld-collateral_pool.csa">csa</a> : csa option,
    <a href="#fld-collateral_pool.tradeids">tradeIds</a> : string list
  }
  type <a href="#type-netting_set">netting_set</a> = {
    <a href="#fld-netting_set.nettingsetid">nettingSetId</a> : string,
    <a href="#fld-netting_set.counterparty">counterparty</a> : party_id,
    <a href="#fld-netting_set.masteragreement">masterAgreement</a> : master_agreement option,
    <a href="#fld-netting_set.isnetted">isNetted</a> : bool,
    <a href="#fld-netting_set.pools">pools</a> : collateral_pool list,
    <a href="#fld-netting_set.alltradeids">allTradeIds</a> : string list
  }
  val <a href="#val-emptybook">emptyBook</a> : book
  val <a href="#val-withparty">withParty</a> : book * party -&gt; book
  val <a href="#val-withmasteragreement">withMasterAgreement</a> : book * master_agreement -&gt; book
  val <a href="#val-withcsa">withCsa</a> : book * csa -&gt; book
  val <a href="#val-party">party</a> : book * party_id -&gt; party
  val <a href="#val-masteragreement">masterAgreement</a> : book * string -&gt; master_agreement
  val <a href="#val-csa">csa</a> : book * string -&gt; csa
  val <a href="#val-ismasteractiveon">isMasterActiveOn</a> : master_agreement * CivilDate.t -&gt; bool
  val <a href="#val-iscsaactiveon">isCsaActiveOn</a> : csa * CivilDate.t -&gt; bool
  val <a href="#val-resolvenettingsets">resolveNettingSets</a> : {
    <a href="#fld-resolvenettingsets.asof">asOf</a> : CivilDate.t,
    <a href="#fld-resolvenettingsets.ourparty">ourParty</a> : party_id,
    <a href="#fld-resolvenettingsets.legalbook">legalBook</a> : book,
    <a href="#fld-resolvenettingsets.trades">trades</a> : trade_ref list
  } -&gt; netting_set list
  val <a href="#val-dependenciesofnettingset">dependenciesOfNettingSet</a> : book * netting_set -&gt; Money.market_id_set
end
</pre>

### <a name="type-party_id"></a>`party_id`

```sml
type party_id = string
```

Canonical counterparty or legal-entity identifier string.

### <a name="type-product_class"></a>`product_class`

```sml
datatype product_class =
    CashProduct
  | FxProduct
  | EquityProduct
  | RatesProduct
  | CreditProduct
  | HybridProduct
```

Product-class eligibility tag governing ISDA Master Agreement and CSA scope.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cashproduct"></a>`CashProduct` |  | Cash balances and money-market deposits. |
| <a name="con-fxproduct"></a>`FxProduct` |  | FX forwards, FX swaps, NDFs, and FX options. |
| <a name="con-equityproduct"></a>`EquityProduct` |  | Equity spots, single-name options, and equity basket options. |
| <a name="con-ratesproduct"></a>`RatesProduct` |  | Bonds, interest rate swaps, swaptions, and caps/floors. |
| <a name="con-creditproduct"></a>`CreditProduct` |  | Single-name credit default swaps and credit-linked trades. |
| <a name="con-hybridproduct"></a>`HybridProduct` |  | Multi-asset or bespoke custom [`Contract.t`](../sig/CONTRACT.md#type-t) derivatives. |

### <a name="type-party"></a>`party`

```sml
type party = {
  id : party_id,
  name : string,
  creditCurveId : string,
  fundingSpreadPosBps : real,
  fundingSpreadNegBps : real,
  rating : string option
}
```

Counterparty or reporting-institution legal entity carrying credit and funding terms.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-party.id"></a>`id` | `party_id` |  |
| <a name="fld-party.name"></a>`name` | `string` |  |
| <a name="fld-party.creditcurveid"></a>`creditCurveId` | `string` |  |
| <a name="fld-party.fundingspreadposbps"></a>`fundingSpreadPosBps` | `real` |  |
| <a name="fld-party.fundingspreadnegbps"></a>`fundingSpreadNegBps` | `real` |  |
| <a name="fld-party.rating"></a>`rating` | `string option` |  |

### <a name="type-isda_version"></a>`isda_version`

```sml
datatype isda_version =
    Isda1992
  | Isda2002
```

Governing ISDA Master Agreement edition.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-isda1992"></a>`Isda1992` |  | 1992 ISDA Master Agreement. |
| <a name="con-isda2002"></a>`Isda2002` |  | 2002 ISDA Master Agreement. |

### <a name="type-master_agreement"></a>`master_agreement`

```sml
type master_agreement = {
  id : string,
  version : isda_version,
  partyA : party_id,
  partyB : party_id,
  effectiveDate : CivilDate.t,
  terminationDate : CivilDate.t option,
  closeOutNettingEnforceable : bool,
  eligibleProducts : product_class list option
}
```

Point-in-time ISDA Master Agreement defining close-out netting across eligible trades.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-master_agreement.id"></a>`id` | `string` |  |
| <a name="fld-master_agreement.version"></a>`version` | `isda_version` |  |
| <a name="fld-master_agreement.partya"></a>`partyA` | `party_id` |  |
| <a name="fld-master_agreement.partyb"></a>`partyB` | `party_id` |  |
| <a name="fld-master_agreement.effectivedate"></a>`effectiveDate` | `CivilDate.t` |  |
| <a name="fld-master_agreement.terminationdate"></a>`terminationDate` | `CivilDate.t option` |  |
| <a name="fld-master_agreement.closeoutnettingenforceable"></a>`closeOutNettingEnforceable` | `bool` |  |
| <a name="fld-master_agreement.eligibleproducts"></a>`eligibleProducts` | `product_class list option` |  |

### <a name="type-posting_direction"></a>`posting_direction`

```sml
datatype posting_direction =
    TwoWay
  | OneWayCounterpartyPosts
  | OneWayWePost
```

Variation-margin collateral posting asymmetry under a Credit Support Annex.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-twoway"></a>`TwoWay` |  | Bilateral CSA: both parties post variation margin against negative MtM. |
| <a name="con-onewaycounterpartyposts"></a>`OneWayCounterpartyPosts` |  | Unilateral CSA: only the external counterparty posts collateral to us. |
| <a name="con-onewaywepost"></a>`OneWayWePost` |  | Unilateral CSA: only we post collateral to the external counterparty. |

### <a name="type-csa"></a>`csa`

```sml
type csa = {
  id : string,
  masterAgreementId : string,
  effectiveDate : CivilDate.t,
  terminationDate : CivilDate.t option,
  baseCurrency : Money.currency,
  collateralCurveId : string,
  postingDirection : posting_direction,
  thresholdCpty : real,
  thresholdOwn : real,
  mtaCpty : real,
  mtaOwn : real,
  independentAmount : real,
  marginPeriodOfRiskDays : int,
  marginCalendar : BusinessCalendar.t,
  eligibleProducts : product_class list option
}
```

Point-in-time Credit Support Annex attached beneath an ISDA Master Agreement.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-csa.id"></a>`id` | `string` |  |
| <a name="fld-csa.masteragreementid"></a>`masterAgreementId` | `string` |  |
| <a name="fld-csa.effectivedate"></a>`effectiveDate` | `CivilDate.t` |  |
| <a name="fld-csa.terminationdate"></a>`terminationDate` | `CivilDate.t option` |  |
| <a name="fld-csa.basecurrency"></a>`baseCurrency` | `Money.currency` |  |
| <a name="fld-csa.collateralcurveid"></a>`collateralCurveId` | `string` |  |
| <a name="fld-csa.postingdirection"></a>`postingDirection` | `posting_direction` |  |
| <a name="fld-csa.thresholdcpty"></a>`thresholdCpty` | `real` |  |
| <a name="fld-csa.thresholdown"></a>`thresholdOwn` | `real` |  |
| <a name="fld-csa.mtacpty"></a>`mtaCpty` | `real` |  |
| <a name="fld-csa.mtaown"></a>`mtaOwn` | `real` |  |
| <a name="fld-csa.independentamount"></a>`independentAmount` | `real` |  |
| <a name="fld-csa.marginperiodofriskdays"></a>`marginPeriodOfRiskDays` | `int` |  |
| <a name="fld-csa.margincalendar"></a>`marginCalendar` | `BusinessCalendar.t` |  |
| <a name="fld-csa.eligibleproducts"></a>`eligibleProducts` | `product_class list option` |  |

### <a name="type-book"></a>`book`

```sml
type book
```

Immutable repository of legal entities, ISDA Master Agreements, and CSAs.

### <a name="type-trade_ref"></a>`trade_ref`

```sml
type trade_ref = {
  tradeId : string,
  ourParty : party_id,
  counterparty : party_id,
  productClass : product_class,
  masterAgreementId : string option,
  csaId : string option
}
```

Lightweight trade legal-routing descriptor extracted from [`Instrument.portfolio`](../sig/INSTRUMENT.md#type-portfolio).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-trade_ref.tradeid"></a>`tradeId` | `string` |  |
| <a name="fld-trade_ref.ourparty"></a>`ourParty` | `party_id` |  |
| <a name="fld-trade_ref.counterparty"></a>`counterparty` | `party_id` |  |
| <a name="fld-trade_ref.productclass"></a>`productClass` | `product_class` |  |
| <a name="fld-trade_ref.masteragreementid"></a>`masterAgreementId` | `string option` |  |
| <a name="fld-trade_ref.csaid"></a>`csaId` | `string option` |  |

### <a name="type-collateral_pool"></a>`collateral_pool`

```sml
type collateral_pool = {
  poolId : string,
  csa : csa option,
  tradeIds : string list
}
```

Resolved collateral sub-pool beneath a close-out netting set (`csa = NONE` indicates uncollateralized trades).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-collateral_pool.poolid"></a>`poolId` | `string` |  |
| <a name="fld-collateral_pool.csa"></a>`csa` | `csa option` |  |
| <a name="fld-collateral_pool.tradeids"></a>`tradeIds` | `string list` |  |

### <a name="type-netting_set"></a>`netting_set`

```sml
type netting_set = {
  nettingSetId : string,
  counterparty : party_id,
  masterAgreement : master_agreement option,
  isNetted : bool,
  pools : collateral_pool list,
  allTradeIds : string list
}
```

Resolved close-out netting set at valuation date `asOf` (`isNetted = false` for singleton unnetted trades).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-netting_set.nettingsetid"></a>`nettingSetId` | `string` |  |
| <a name="fld-netting_set.counterparty"></a>`counterparty` | `party_id` |  |
| <a name="fld-netting_set.masteragreement"></a>`masterAgreement` | `master_agreement option` |  |
| <a name="fld-netting_set.isnetted"></a>`isNetted` | `bool` |  |
| <a name="fld-netting_set.pools"></a>`pools` | `collateral_pool list` |  |
| <a name="fld-netting_set.alltradeids"></a>`allTradeIds` | `string list` |  |

### <a name="val-emptybook"></a>`emptyBook`

```sml
val emptyBook : book
```

The empty legal agreement [`book`](#type-book).

### <a name="val-withparty"></a>`withParty`

```sml
val withParty : book * party -> book
```

`withParty (b, p)` registers or updates party `p` in `b`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#id p` is empty or funding spreads are non-finite.

**Example** `let val p = {id = "US", name = "Rune Bank", creditCurveId = "US-CDS", fundingSpreadPosBps = 45.0, fundingSpreadNegBps = 35.0, rating = SOME "AA"} val b = withParty (emptyBook, p) in #id (party (b, "US")) = "US" end`

### <a name="val-withmasteragreement"></a>`withMasterAgreement`

```sml
val withMasterAgreement : book * master_agreement -> book
```

`withMasterAgreement (b, ma)` registers ISDA Master Agreement `ma` in `b`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `partyA = partyB`, dates are inverted, or ID is empty.

### <a name="val-withcsa"></a>`withCsa`

```sml
val withCsa : book * csa -> book
```

`withCsa (b, annex)` registers Credit Support Annex `annex` in `b`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if thresholds/MTAs/MPoR are negative, dates are inverted, or parent MA is missing.

### <a name="val-party"></a>`party`

```sml
val party : book * party_id -> party
```

`party (b, pid)` looks up legal entity `pid` in `b`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `pid` is not registered.

### <a name="val-masteragreement"></a>`masterAgreement`

```sml
val masterAgreement : book * string -> master_agreement
```

`masterAgreement (b, maId)` looks up ISDA Master Agreement `maId` in `b`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `maId` is not registered.

### <a name="val-csa"></a>`csa`

```sml
val csa : book * string -> csa
```

`csa (b, csaId)` looks up Credit Support Annex `csaId` in `b`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `csaId` is not registered.

### <a name="val-ismasteractiveon"></a>`isMasterActiveOn`

```sml
val isMasterActiveOn : master_agreement * CivilDate.t -> bool
```

`isMasterActiveOn (ma, asOf)` returns `true` iff `ma` is effective and not terminated on `asOf`.

### <a name="val-iscsaactiveon"></a>`isCsaActiveOn`

```sml
val isCsaActiveOn : csa * CivilDate.t -> bool
```

`isCsaActiveOn (annex, asOf)` returns `true` iff `annex` is effective and not terminated on `asOf`.

### <a name="val-resolvenettingsets"></a>`resolveNettingSets`

```sml
val resolveNettingSets : {
  asOf : CivilDate.t,
  ourParty : party_id,
  legalBook : book,
  trades : trade_ref list
} -> netting_set list
```

`resolveNettingSets spec` partitions `#trades spec` deterministically into unnetted singletons and ISDA close-out netting sets as of `#asOf spec`.

Trades without an active enforceable ISDA MA stay unnetted; netted trades are grouped with their active CSA collateral pools.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) on duplicate trade IDs, unknown counterparties, or mismatched explicit agreement references.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-resolvenettingsets.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-resolvenettingsets.ourparty"></a>`ourParty` | `party_id` |  |
| <a name="fld-resolvenettingsets.legalbook"></a>`legalBook` | `book` |  |
| <a name="fld-resolvenettingsets.trades"></a>`trades` | `trade_ref list` |  |

### <a name="val-dependenciesofnettingset"></a>`dependenciesOfNettingSet`

```sml
val dependenciesOfNettingSet : book * netting_set -> Money.market_id_set
```

`dependenciesOfNettingSet (b, ns)` returns all [`Money.market_id`](../sig/MONEY.md#type-market_id) credit curves and collateral discount curves required to evaluate XVA on `ns`.

---

<sub>Generated by runedoc from lib/finance/legal\_sig.sml; do not edit.</sub>
