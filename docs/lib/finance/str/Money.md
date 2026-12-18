# structure Money

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; [Structures](../structures.md) &rsaquo; **Money**

|  |  |
| --- | --- |
| Signature | [`MONEY`](../sig/MONEY.md) |
| Status | required |
| Members | 62 |
| Tests | not listed |
| Source | [lib/finance/money.sml](../../../../lib/finance/money.sml) |

## Synopsis

```sml
structure Money :> MONEY
```

## Members

What each means is on [`MONEY`](../sig/MONEY.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`amount`](../sig/MONEY.md#type-amount) | `{amount : real, currency : currency}` |
| type | [`bag`](../sig/MONEY.md#type-bag) | *a type of its own* |
| type | [`currency`](../sig/MONEY.md#type-currency) | *a type of its own* |
| datatype | [`market_id`](../sig/MONEY.md#type-market_id) | `YieldCurveId` &#124; `FxSpotId` &#124; `VolSurfaceId` &#124; `EquitySpotId` &#124; `DividendCurveId` &#124; `CreditCurveId` &#124; `CorrelationMatrixId` |
| type | [`market_id_set`](../sig/MONEY.md#type-market_id_set) | *a type of its own* |
| datatype | [`risk_class`](../sig/MONEY.md#type-risk_class) | `Girr` &#124; `CsrNonSec` &#124; `EquityRisk` &#124; `FxRisk` &#124; `CommodityRisk` |
| datatype | [`risk_factor_key`](../sig/MONEY.md#type-risk_factor_key) | `RatePillar` &#124; `FxSpotFactor` &#124; `VolFactor` &#124; `EquitySpotFactor` &#124; `DividendFactor` &#124; `CreditPillar` &#124; `CorrelationFactor` |
| exception | [`FinanceError`](../sig/MONEY.md#exn-financeerror) | `of string` |
| val | [`add`](../sig/MONEY.md#val-add) | `amount * amount -> amount` |
| val | [`addBag`](../sig/MONEY.md#val-addbag) | `bag * bag -> bag` |
| val | [`amountIn`](../sig/MONEY.md#val-amountin) | `bag * currency -> real` |
| val | [`aud`](../sig/MONEY.md#val-aud) | `currency` |
| val | [`brl`](../sig/MONEY.md#val-brl) | `currency` |
| val | [`cad`](../sig/MONEY.md#val-cad) | `currency` |
| val | [`chf`](../sig/MONEY.md#val-chf) | `currency` |
| val | [`cny`](../sig/MONEY.md#val-cny) | `currency` |
| val | [`compareCurrency`](../sig/MONEY.md#val-comparecurrency) | `currency * currency -> order` |
| val | [`compareMarketId`](../sig/MONEY.md#val-comparemarketid) | `market_id * market_id -> order` |
| val | [`compareRiskFactor`](../sig/MONEY.md#val-compareriskfactor) | `risk_factor_key * risk_factor_key -> order` |
| val | [`convert`](../sig/MONEY.md#val-convert) | `(currency * currency -> real) -> currency -> amount -> amount` |
| val | [`currencyCode`](../sig/MONEY.md#val-currencycode) | `currency -> string` |
| val | [`currencyFromCode`](../sig/MONEY.md#val-currencyfromcode) | `string -> currency` |
| val | [`customCurrency`](../sig/MONEY.md#val-customcurrency) | `{code : string, minorUnits : int, spotLagDays : int} -> currency` |
| val | [`disjointIds`](../sig/MONEY.md#val-disjointids) | `market_id_set * market_id_set -> bool` |
| val | [`dkk`](../sig/MONEY.md#val-dkk) | `currency` |
| val | [`emptyBag`](../sig/MONEY.md#val-emptybag) | `bag` |
| val | [`emptyIds`](../sig/MONEY.md#val-emptyids) | `market_id_set` |
| val | [`eur`](../sig/MONEY.md#val-eur) | `currency` |
| val | [`formatAmount`](../sig/MONEY.md#val-formatamount) | `amount -> string` |
| val | [`fromAmounts`](../sig/MONEY.md#val-fromamounts) | `amount list -> bag` |
| val | [`gbp`](../sig/MONEY.md#val-gbp) | `currency` |
| val | [`hkd`](../sig/MONEY.md#val-hkd) | `currency` |
| val | [`idMember`](../sig/MONEY.md#val-idmember) | `market_id_set * market_id -> bool` |
| val | [`idsFromList`](../sig/MONEY.md#val-idsfromlist) | `market_id list -> market_id_set` |
| val | [`idsToList`](../sig/MONEY.md#val-idstolist) | `market_id_set -> market_id list` |
| val | [`intersectIds`](../sig/MONEY.md#val-intersectids) | `market_id_set * market_id_set -> market_id_set` |
| val | [`jpy`](../sig/MONEY.md#val-jpy) | `currency` |
| val | [`minorUnits`](../sig/MONEY.md#val-minorunits) | `currency -> int` |
| val | [`money`](../sig/MONEY.md#val-money) | `currency * real -> amount` |
| val | [`mxn`](../sig/MONEY.md#val-mxn) | `currency` |
| val | [`neg`](../sig/MONEY.md#val-neg) | `amount -> amount` |
| val | [`negBag`](../sig/MONEY.md#val-negbag) | `bag -> bag` |
| val | [`nok`](../sig/MONEY.md#val-nok) | `currency` |
| val | [`nzd`](../sig/MONEY.md#val-nzd) | `currency` |
| val | [`riskClassOf`](../sig/MONEY.md#val-riskclassof) | `risk_factor_key -> risk_class` |
| val | [`riskFactorToString`](../sig/MONEY.md#val-riskfactortostring) | `risk_factor_key -> string` |
| val | [`roundMinor`](../sig/MONEY.md#val-roundminor) | `amount -> amount` |
| val | [`scale`](../sig/MONEY.md#val-scale) | `real * amount -> amount` |
| val | [`scaleBag`](../sig/MONEY.md#val-scalebag) | `real * bag -> bag` |
| val | [`sek`](../sig/MONEY.md#val-sek) | `currency` |
| val | [`sgd`](../sig/MONEY.md#val-sgd) | `currency` |
| val | [`singleBag`](../sig/MONEY.md#val-singlebag) | `amount -> bag` |
| val | [`singleId`](../sig/MONEY.md#val-singleid) | `market_id -> market_id_set` |
| val | [`spotLagDays`](../sig/MONEY.md#val-spotlagdays) | `currency -> int` |
| val | [`sub`](../sig/MONEY.md#val-sub) | `amount * amount -> amount` |
| val | [`subBag`](../sig/MONEY.md#val-subbag) | `bag * bag -> bag` |
| val | [`toAmounts`](../sig/MONEY.md#val-toamounts) | `bag -> amount list` |
| val | [`unionIds`](../sig/MONEY.md#val-unionids) | `market_id_set * market_id_set -> market_id_set` |
| val | [`usd`](../sig/MONEY.md#val-usd) | `currency` |
| val | [`valueIn`](../sig/MONEY.md#val-valuein) | `(currency * currency -> real) -> currency -> bag -> amount` |
| val | [`zar`](../sig/MONEY.md#val-zar) | `currency` |
| val | [`zero`](../sig/MONEY.md#val-zero) | `currency -> amount` |

---

<sub>Generated by runedoc from lib/finance/money.sml; do not edit.</sub>
