# signature MONEY

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MONEY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 61 of 61 entries documented |
| Tests | not listed |
| Source | [lib/finance/money\_sig.sml](../../../../lib/finance/money_sig.sml) |

## Synopsis

```sml
signature MONEY
structure Money :> MONEY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Money`](../str/Money.md) |  | [lib/finance/money.sml](../../../../lib/finance/money.sml) |

Currency-safe ISO 4217 monetary amounts, multi-currency cash bags, typed
market dependency identifiers, structured risk-factor pillar keys, and
ISDA SIMM / Basel III FRTB risk-class taxonomy.

**Equivalents** QuantLib [`Money`](../str/Money.md) / `Currency`; OpenGamma Strata `CurrencyAmount` / `MultiCurrencyAmount`.

## Interface

<pre>
signature MONEY =
sig
  eqtype <a href="#type-currency">currency</a>
  type <a href="#type-amount">amount</a> = {<a href="#fld-amount.currency">currency</a> : currency, <a href="#fld-amount.amount">amount</a> : real}
  type <a href="#type-bag">bag</a>
  datatype <a href="#type-risk_class">risk_class</a> =
      <a href="#con-girr">Girr</a>
    | <a href="#con-csrnonsec">CsrNonSec</a>
    | <a href="#con-equityrisk">EquityRisk</a>
    | <a href="#con-fxrisk">FxRisk</a>
    | <a href="#con-commodityrisk">CommodityRisk</a>
  datatype <a href="#type-market_id">market_id</a> =
      <a href="#con-yieldcurveid">YieldCurveId</a> of string
    | <a href="#con-fxspotid">FxSpotId</a> of currency * currency
    | <a href="#con-volsurfaceid">VolSurfaceId</a> of string
    | <a href="#con-equityspotid">EquitySpotId</a> of string
    | <a href="#con-dividendcurveid">DividendCurveId</a> of string
    | <a href="#con-creditcurveid">CreditCurveId</a> of string
    | <a href="#con-correlationmatrixid">CorrelationMatrixId</a>
  type <a href="#type-market_id_set">market_id_set</a>
  datatype <a href="#type-risk_factor_key">risk_factor_key</a> =
      <a href="#con-ratepillar">RatePillar</a> of {<a href="#fld-ratepillar.curveid">curveId</a> : string, <a href="#fld-ratepillar.tenor">tenor</a> : string}
    | <a href="#con-fxspotfactor">FxSpotFactor</a> of {<a href="#fld-fxspotfactor.base">base</a> : currency, <a href="#fld-fxspotfactor.quote">quote</a> : currency}
    | <a href="#con-volfactor">VolFactor</a> of {<a href="#fld-volfactor.surfaceid">surfaceId</a> : string, <a href="#fld-volfactor.expiry">expiry</a> : string, <a href="#fld-volfactor.strikeordelta">strikeOrDelta</a> : string}
    | <a href="#con-equityspotfactor">EquitySpotFactor</a> of {<a href="#fld-equityspotfactor.ticker">ticker</a> : string}
    | <a href="#con-dividendfactor">DividendFactor</a> of {<a href="#fld-dividendfactor.ticker">ticker</a> : string}
    | <a href="#con-creditpillar">CreditPillar</a> of {<a href="#fld-creditpillar.entityid">entityId</a> : string, <a href="#fld-creditpillar.tenor">tenor</a> : string}
    | <a href="#con-correlationfactor">CorrelationFactor</a> of {<a href="#fld-correlationfactor.factora">factorA</a> : string, <a href="#fld-correlationfactor.factorb">factorB</a> : string}
  val <a href="#val-usd">usd</a> : currency
  val <a href="#val-eur">eur</a> : currency
  val <a href="#val-gbp">gbp</a> : currency
  val <a href="#val-jpy">jpy</a> : currency
  val <a href="#val-chf">chf</a> : currency
  val <a href="#val-cad">cad</a> : currency
  val <a href="#val-aud">aud</a> : currency
  val <a href="#val-nzd">nzd</a> : currency
  val <a href="#val-sek">sek</a> : currency
  val <a href="#val-nok">nok</a> : currency
  val <a href="#val-dkk">dkk</a> : currency
  val <a href="#val-hkd">hkd</a> : currency
  val <a href="#val-sgd">sgd</a> : currency
  val <a href="#val-cny">cny</a> : currency
  val <a href="#val-brl">brl</a> : currency
  val <a href="#val-mxn">mxn</a> : currency
  val <a href="#val-zar">zar</a> : currency
  val <a href="#val-currencyfromcode">currencyFromCode</a> : string -&gt; currency
  val <a href="#val-customcurrency">customCurrency</a> : {<a href="#fld-customcurrency.code">code</a> : string, <a href="#fld-customcurrency.minorunits">minorUnits</a> : int, <a href="#fld-customcurrency.spotlagdays">spotLagDays</a> : int} -&gt; currency
  val <a href="#val-currencycode">currencyCode</a> : currency -&gt; string
  val <a href="#val-minorunits">minorUnits</a> : currency -&gt; int
  val <a href="#val-spotlagdays">spotLagDays</a> : currency -&gt; int
  val <a href="#val-comparecurrency">compareCurrency</a> : currency * currency -&gt; order
  val <a href="#val-money">money</a> : currency * real -&gt; amount
  val <a href="#val-zero">zero</a> : currency -&gt; amount
  val <a href="#val-add">add</a> : amount * amount -&gt; amount
  val <a href="#val-sub">sub</a> : amount * amount -&gt; amount
  val <a href="#val-neg">neg</a> : amount -&gt; amount
  val <a href="#val-scale">scale</a> : real * amount -&gt; amount
  val <a href="#val-roundminor">roundMinor</a> : amount -&gt; amount
  val <a href="#val-convert">convert</a> : (currency * currency -&gt; real) -&gt; currency -&gt; amount -&gt; amount
  val <a href="#val-formatamount">formatAmount</a> : amount -&gt; string
  val <a href="#val-emptybag">emptyBag</a> : bag
  val <a href="#val-singlebag">singleBag</a> : amount -&gt; bag
  val <a href="#val-fromamounts">fromAmounts</a> : amount list -&gt; bag
  val <a href="#val-toamounts">toAmounts</a> : bag -&gt; amount list
  val <a href="#val-amountin">amountIn</a> : bag * currency -&gt; real
  val <a href="#val-addbag">addBag</a> : bag * bag -&gt; bag
  val <a href="#val-subbag">subBag</a> : bag * bag -&gt; bag
  val <a href="#val-negbag">negBag</a> : bag -&gt; bag
  val <a href="#val-scalebag">scaleBag</a> : real * bag -&gt; bag
  val <a href="#val-valuein">valueIn</a> : (currency * currency -&gt; real) -&gt; currency -&gt; bag -&gt; amount
  val <a href="#val-comparemarketid">compareMarketId</a> : market_id * market_id -&gt; order
  val <a href="#val-emptyids">emptyIds</a> : market_id_set
  val <a href="#val-singleid">singleId</a> : market_id -&gt; market_id_set
  val <a href="#val-idsfromlist">idsFromList</a> : market_id list -&gt; market_id_set
  val <a href="#val-idstolist">idsToList</a> : market_id_set -&gt; market_id list
  val <a href="#val-idmember">idMember</a> : market_id_set * market_id -&gt; bool
  val <a href="#val-unionids">unionIds</a> : market_id_set * market_id_set -&gt; market_id_set
  val <a href="#val-intersectids">intersectIds</a> : market_id_set * market_id_set -&gt; market_id_set
  val <a href="#val-disjointids">disjointIds</a> : market_id_set * market_id_set -&gt; bool
  val <a href="#val-compareriskfactor">compareRiskFactor</a> : risk_factor_key * risk_factor_key -&gt; order
  val <a href="#val-riskclassof">riskClassOf</a> : risk_factor_key -&gt; risk_class
  val <a href="#val-riskfactortostring">riskFactorToString</a> : risk_factor_key -&gt; string
end
</pre>

### <a name="type-currency"></a>`currency`

```sml
eqtype currency
```

ISO 4217 currency identifier carrying minor-unit precision and default spot lag.

### <a name="type-amount"></a>`amount`

```sml
type amount = {currency : currency, amount : real}
```

Currency-tagged monetary quantity ([`amount`](#type-amount) in major currency units).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-amount.currency"></a>`currency` | `currency` |  |
| <a name="fld-amount.amount"></a>`amount` | `real` |  |

### <a name="type-bag"></a>`bag`

```sml
type bag
```

Immutable canonically sorted multi-currency cash balance map.

### <a name="type-risk_class"></a>`risk_class`

```sml
datatype risk_class =
    Girr
  | CsrNonSec
  | EquityRisk
  | FxRisk
  | CommodityRisk
```

Regulatory sensitivity asset-class taxonomy aligned with ISDA SIMM and Basel III FRTB SBA.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-girr"></a>`Girr` |  | General Interest Rate Risk (OIS, IBOR, cross-currency basis). |
| <a name="con-csrnonsec"></a>`CsrNonSec` |  | Credit Spread Risk (non-securitization single-name / index credit). |
| <a name="con-equityrisk"></a>`EquityRisk` |  | Equity spot, dividend, and equity volatility risk. |
| <a name="con-fxrisk"></a>`FxRisk` |  | Foreign exchange spot and FX volatility risk. |
| <a name="con-commodityrisk"></a>`CommodityRisk` |  | Commodity spot and volatility risk (reserved for future extensions). |

### <a name="type-market_id"></a>`market_id`

```sml
datatype market_id =
    YieldCurveId of string
  | FxSpotId of currency * currency
  | VolSurfaceId of string
  | EquitySpotId of string
  | DividendCurveId of string
  | CreditCurveId of string
  | CorrelationMatrixId
```

Canonical identifier of a calibrated market object for static dependency tracking.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-yieldcurveid"></a>`YieldCurveId` | `string` | Named OIS discount, projection, or FX-basis yield curve. |
| <a name="con-fxspotid"></a>`FxSpotId` | `currency * currency` | Directed or canonical FX spot pair `(base, quote)`. |
| <a name="con-volsurfaceid"></a>`VolSurfaceId` | `string` | Named implied volatility surface. |
| <a name="con-equityspotid"></a>`EquitySpotId` | `string` | Named equity or index ticker spot and dividend state. |
| <a name="con-dividendcurveid"></a>`DividendCurveId` | `string` | Named equity dividend yield / schedule identifier. |
| <a name="con-creditcurveid"></a>`CreditCurveId` | `string` | Named issuer or counterparty hazard/survival curve. |
| <a name="con-correlationmatrixid"></a>`CorrelationMatrixId` |  | Global cross-factor correlation matrix. |

### <a name="type-market_id_set"></a>`market_id_set`

```sml
type market_id_set
```

Canonical sorted set of [`market_id`](#type-market_id) values used by incremental pricing caches.

### <a name="type-risk_factor_key"></a>`risk_factor_key`

```sml
datatype risk_factor_key =
    RatePillar of {curveId : string, tenor : string}
  | FxSpotFactor of {base : currency, quote : currency}
  | VolFactor of {surfaceId : string, expiry : string, strikeOrDelta : string}
  | EquitySpotFactor of {ticker : string}
  | DividendFactor of {ticker : string}
  | CreditPillar of {entityId : string, tenor : string}
  | CorrelationFactor of {factorA : string, factorB : string}
```

Structured individual market risk-factor pillar key for bumping and CRIF reporting.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ratepillar"></a>`RatePillar` | `{curveId : string, tenor : string}` | Single yield-curve helper pillar. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ratepillar.curveid"></a>`curveId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ratepillar.tenor"></a>`tenor` | `string` |  |
| <a name="con-fxspotfactor"></a>`FxSpotFactor` | `{base : currency, quote : currency}` | Spot exchange rate `base/quote`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxspotfactor.base"></a>`base` | `currency` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-fxspotfactor.quote"></a>`quote` | `currency` |  |
| <a name="con-volfactor"></a>`VolFactor` | `{surfaceId : string, expiry : string, strikeOrDelta : string}` | Single vol surface node or slice. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-volfactor.surfaceid"></a>`surfaceId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-volfactor.expiry"></a>`expiry` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-volfactor.strikeordelta"></a>`strikeOrDelta` | `string` |  |
| <a name="con-equityspotfactor"></a>`EquitySpotFactor` | `{ticker : string}` | Equity spot price for `ticker`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-equityspotfactor.ticker"></a>`ticker` | `string` |  |
| <a name="con-dividendfactor"></a>`DividendFactor` | `{ticker : string}` | Equity continuous dividend yield for `ticker`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-dividendfactor.ticker"></a>`ticker` | `string` |  |
| <a name="con-creditpillar"></a>`CreditPillar` | `{entityId : string, tenor : string}` | Single par CDS maturity pillar. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditpillar.entityid"></a>`entityId` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-creditpillar.tenor"></a>`tenor` | `string` |  |
| <a name="con-correlationfactor"></a>`CorrelationFactor` | `{factorA : string, factorB : string}` | Pairwise correlation entry `(factorA, factorB)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-correlationfactor.factora"></a>`factorA` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-correlationfactor.factorb"></a>`factorB` | `string` |  |

### <a name="val-usd"></a>`usd`

```sml
val usd : currency
```

Built-in ISO 4217 United States Dollar (`USD`, 2 minor units, T+2).

### <a name="val-eur"></a>`eur`

```sml
val eur : currency
```

Built-in ISO 4217 Euro (`EUR`, 2 minor units, T+2).

### <a name="val-gbp"></a>`gbp`

```sml
val gbp : currency
```

Built-in ISO 4217 British Pound Sterling (`GBP`, 2 minor units, T+2).

### <a name="val-jpy"></a>`jpy`

```sml
val jpy : currency
```

Built-in ISO 4217 Japanese Yen (`JPY`, 0 minor units, T+2).

### <a name="val-chf"></a>`chf`

```sml
val chf : currency
```

Built-in ISO 4217 Swiss Franc (`CHF`, 2 minor units, T+2).

### <a name="val-cad"></a>`cad`

```sml
val cad : currency
```

Built-in ISO 4217 Canadian Dollar (`CAD`, 2 minor units, T+1).

### <a name="val-aud"></a>`aud`

```sml
val aud : currency
```

Built-in ISO 4217 Australian Dollar (`AUD`, 2 minor units, T+2).

### <a name="val-nzd"></a>`nzd`

```sml
val nzd : currency
```

Built-in ISO 4217 New Zealand Dollar (`NZD`, 2 minor units, T+2).

### <a name="val-sek"></a>`sek`

```sml
val sek : currency
```

Built-in ISO 4217 Swedish Krona (`SEK`, 2 minor units, T+2).

### <a name="val-nok"></a>`nok`

```sml
val nok : currency
```

Built-in ISO 4217 Norwegian Krone (`NOK`, 2 minor units, T+2).

### <a name="val-dkk"></a>`dkk`

```sml
val dkk : currency
```

Built-in ISO 4217 Danish Krone (`DKK`, 2 minor units, T+2).

### <a name="val-hkd"></a>`hkd`

```sml
val hkd : currency
```

Built-in ISO 4217 Hong Kong Dollar (`HKD`, 2 minor units, T+2).

### <a name="val-sgd"></a>`sgd`

```sml
val sgd : currency
```

Built-in ISO 4217 Singapore Dollar (`SGD`, 2 minor units, T+2).

### <a name="val-cny"></a>`cny`

```sml
val cny : currency
```

Built-in ISO 4217 Chinese Yuan Renminbi (`CNY`, 2 minor units, T+2).

### <a name="val-brl"></a>`brl`

```sml
val brl : currency
```

Built-in ISO 4217 Brazilian Real (`BRL`, 2 minor units, T+2).

### <a name="val-mxn"></a>`mxn`

```sml
val mxn : currency
```

Built-in ISO 4217 Mexican Peso (`MXN`, 2 minor units, T+2).

### <a name="val-zar"></a>`zar`

```sml
val zar : currency
```

Built-in ISO 4217 South African Rand (`ZAR`, 2 minor units, T+2).

### <a name="val-currencyfromcode"></a>`currencyFromCode`

```sml
val currencyFromCode : string -> currency
```

`currencyFromCode code` looks up a built-in uppercase 3-letter ISO 4217 currency code.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `code` is not a recognized built-in currency code.

**Example** `currencyFromCode "USD" = usd`

### <a name="val-customcurrency"></a>`customCurrency`

```sml
val customCurrency : {code : string, minorUnits : int, spotLagDays : int} -> currency
```

`customCurrency spec` constructs a custom 3-letter uppercase ISO currency with validated [`minorUnits`](#val-minorunits) (`0..6`) and [`spotLagDays`](#val-spotlagdays) (`0..5`).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `code` is not 3 ASCII uppercase letters or counts are out of range.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-customcurrency.code"></a>`code` | `string` |  |
| <a name="fld-customcurrency.minorunits"></a>`minorUnits` | `int` |  |
| <a name="fld-customcurrency.spotlagdays"></a>`spotLagDays` | `int` |  |

### <a name="val-currencycode"></a>`currencyCode`

```sml
val currencyCode : currency -> string
```

`currencyCode c` returns the 3-letter ISO 4217 code string of `c`.

**Example** `currencyCode eur = "EUR"`

### <a name="val-minorunits"></a>`minorUnits`

```sml
val minorUnits : currency -> int
```

`minorUnits c` returns the number of decimal minor-unit digits of `c` (`0` for `JPY`, `2` for `USD`).

### <a name="val-spotlagdays"></a>`spotLagDays`

```sml
val spotLagDays : currency -> int
```

`spotLagDays c` returns the standard FX/money-market spot settlement lag in business days for `c`.

### <a name="val-comparecurrency"></a>`compareCurrency`

```sml
val compareCurrency : currency * currency -> order
```

`compareCurrency (a, b)` defines a strict total lexicographic order on ISO currency codes.

### <a name="val-money"></a>`money`

```sml
val money : currency * real -> amount
```

`money (c, x)` constructs a finite currency-tagged [`amount`](#type-amount).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `x` is NaN or infinite.

### <a name="val-zero"></a>`zero`

```sml
val zero : currency -> amount
```

`zero c` returns `{currency = c, amount = 0.0}`.

### <a name="val-add"></a>`add`

```sml
val add : amount * amount -> amount
```

`add (a, b)` adds two same-currency monetary amounts.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#currency a <> #currency b` or the sum is non-finite.

**Example** `Real.abs (#amount (add (money (usd, 10.0), money (usd, 2.5))) - 12.5) < 1.0e~12`

### <a name="val-sub"></a>`sub`

```sml
val sub : amount * amount -> amount
```

`sub (a, b)` subtracts `b` from `a` in the same currency.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#currency a <> #currency b` or the difference is non-finite.

### <a name="val-neg"></a>`neg`

```sml
val neg : amount -> amount
```

`neg a` negates the amount of `a` while preserving its currency.

### <a name="val-scale"></a>`scale`

```sml
val scale : real * amount -> amount
```

`scale (k, a)` multiplies the amount of `a` by finite scalar `k`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `k` or the product is non-finite.

### <a name="val-roundminor"></a>`roundMinor`

```sml
val roundMinor : amount -> amount
```

`roundMinor a` rounds `#amount a` to the nearest minor unit of `#currency a`.

### <a name="val-convert"></a>`convert`

```sml
val convert : (currency * currency -> real) -> currency -> amount -> amount
```

`convert fxRate target a` converts `a` into `target` currency using `fxRate (source, target)` (quote-per-base multiplier).

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if the FX rate is non-positive or non-finite.

### <a name="val-formatamount"></a>`formatAmount`

```sml
val formatAmount : amount -> string
```

`formatAmount a` formats `a` as `"1234.50 USD"` rounded to its minor-unit decimals.

### <a name="val-emptybag"></a>`emptyBag`

```sml
val emptyBag : bag
```

The empty zero multi-currency cash bag.

### <a name="val-singlebag"></a>`singleBag`

```sml
val singleBag : amount -> bag
```

`singleBag a` creates a [`bag`](#type-bag) containing only `a`.

### <a name="val-fromamounts"></a>`fromAmounts`

```sml
val fromAmounts : amount list -> bag
```

`fromAmounts xs` sums a list of possibly multi-currency amounts into a canonical [`bag`](#type-bag).

### <a name="val-toamounts"></a>`toAmounts`

```sml
val toAmounts : bag -> amount list
```

`toAmounts b` returns the non-zero currency amounts in `b` sorted by [`compareCurrency`](#val-comparecurrency).

### <a name="val-amountin"></a>`amountIn`

```sml
val amountIn : bag * currency -> real
```

`amountIn (b, c)` returns the balance of currency `c` in `b` (`0.0` if absent).

### <a name="val-addbag"></a>`addBag`

```sml
val addBag : bag * bag -> bag
```

`addBag (a, b)` merges two multi-currency bags currency-by-currency.

### <a name="val-subbag"></a>`subBag`

```sml
val subBag : bag * bag -> bag
```

`subBag (a, b)` subtracts bag `b` from bag `a` currency-by-currency.

### <a name="val-negbag"></a>`negBag`

```sml
val negBag : bag -> bag
```

`negBag b` negates every currency balance in `b`.

### <a name="val-scalebag"></a>`scaleBag`

```sml
val scaleBag : real * bag -> bag
```

`scaleBag (k, b)` multiplies every balance in `b` by finite scalar `k`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `k` is non-finite.

### <a name="val-valuein"></a>`valueIn`

```sml
val valueIn : (currency * currency -> real) -> currency -> bag -> amount
```

`valueIn fxRate target b` converts and sums every currency balance in `b` into `target`.

### <a name="val-comparemarketid"></a>`compareMarketId`

```sml
val compareMarketId : market_id * market_id -> order
```

`compareMarketId (a, b)` defines a strict total order on [`market_id`](#type-market_id) keys.

### <a name="val-emptyids"></a>`emptyIds`

```sml
val emptyIds : market_id_set
```

The empty [`market_id_set`](#type-market_id_set).

### <a name="val-singleid"></a>`singleId`

```sml
val singleId : market_id -> market_id_set
```

`singleId id` builds a singleton [`market_id_set`](#type-market_id_set).

### <a name="val-idsfromlist"></a>`idsFromList`

```sml
val idsFromList : market_id list -> market_id_set
```

`idsFromList xs` constructs a deduplicated sorted [`market_id_set`](#type-market_id_set).

### <a name="val-idstolist"></a>`idsToList`

```sml
val idsToList : market_id_set -> market_id list
```

`idsToList s` lists all elements of `s` in canonical sorted order.

### <a name="val-idmember"></a>`idMember`

```sml
val idMember : market_id_set * market_id -> bool
```

`idMember (s, id)` tests membership in `s` in O(log n).

### <a name="val-unionids"></a>`unionIds`

```sml
val unionIds : market_id_set * market_id_set -> market_id_set
```

`unionIds (a, b)` computes the set union of `a` and `b`.

### <a name="val-intersectids"></a>`intersectIds`

```sml
val intersectIds : market_id_set * market_id_set -> market_id_set
```

`intersectIds (a, b)` computes the set intersection of `a` and `b`.

### <a name="val-disjointids"></a>`disjointIds`

```sml
val disjointIds : market_id_set * market_id_set -> bool
```

`disjointIds (a, b)` returns `true` iff `a` and `b` share no [`market_id`](#type-market_id).

### <a name="val-compareriskfactor"></a>`compareRiskFactor`

```sml
val compareRiskFactor : risk_factor_key * risk_factor_key -> order
```

`compareRiskFactor (a, b)` defines a strict total order on [`risk_factor_key`](#type-risk_factor_key) values.

### <a name="val-riskclassof"></a>`riskClassOf`

```sml
val riskClassOf : risk_factor_key -> risk_class
```

`riskClassOf k` maps risk-factor pillar `k` to its ISDA SIMM / FRTB [`risk_class`](#type-risk_class).

**Example** `riskClassOf (RatePillar {curveId = "USD-SOFR", tenor = "5Y"}) = Girr`

### <a name="val-riskfactortostring"></a>`riskFactorToString`

```sml
val riskFactorToString : risk_factor_key -> string
```

`riskFactorToString k` renders a canonical ASCII identifier string for `k`.

---

<sub>Generated by runedoc from lib/finance/money\_sig.sml; do not edit.</sub>
