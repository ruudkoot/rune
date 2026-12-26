(* Currency-safe ISO 4217 monetary amounts, multi-currency cash bags, typed
   market dependency identifiers, structured risk-factor pillar keys, and
   ISDA SIMM / Basel III FRTB risk-class taxonomy.

   Area: Mathematics, time, and finance

   Equivalents: QuantLib `Money` / `Currency`; OpenGamma Strata `CurrencyAmount` / `MultiCurrencyAmount`. *)
signature MONEY =
sig
  (* ISO 4217 currency identifier carrying minor-unit precision and default spot lag. *)
  eqtype currency

  (* Currency-tagged monetary quantity (`amount` in major currency units). *)
  type amount = {currency : currency, amount : real}

  (* Immutable canonically sorted multi-currency cash balance map. *)
  type bag

  (* Regulatory sensitivity asset-class taxonomy aligned with ISDA SIMM and Basel III FRTB SBA. *)
  datatype risk_class =
      Girr          (* General Interest Rate Risk (OIS, IBOR, cross-currency basis). *)
    | CsrNonSec     (* Credit Spread Risk (non-securitization single-name / index credit). *)
    | EquityRisk    (* Equity spot, dividend, and equity volatility risk. *)
    | FxRisk        (* Foreign exchange spot and FX volatility risk. *)
    | CommodityRisk (* Commodity spot and volatility risk (reserved for future extensions). *)

  (* Canonical identifier of a calibrated market object for static dependency tracking. *)
  datatype market_id =
      YieldCurveId of string               (* Named OIS discount, projection, or FX-basis yield curve. *)
    | FxSpotId of currency * currency      (* Directed or canonical FX spot pair `(base, quote)`. *)
    | VolSurfaceId of string               (* Named implied volatility surface. *)
    | EquitySpotId of string               (* Named equity or index ticker spot and dividend state. *)
    | DividendCurveId of string            (* Named equity dividend yield / schedule identifier. *)
    | CreditCurveId of string              (* Named issuer or counterparty hazard/survival curve. *)
    | CorrelationMatrixId                  (* Global cross-factor correlation matrix. *)

  (* Canonical sorted set of `market_id` values used by incremental pricing caches. *)
  type market_id_set

  (* Structured individual market risk-factor pillar key for bumping and CRIF reporting. *)
  datatype risk_factor_key =
      RatePillar of {curveId : string, tenor : string}                      (* Single yield-curve helper pillar. *)
    | FxSpotFactor of {base : currency, quote : currency}                   (* Spot exchange rate `base/quote`. *)
    | VolFactor of {surfaceId : string, expiry : string, strikeOrDelta : string} (* Single vol surface node or slice. *)
    | EquitySpotFactor of {ticker : string}                                 (* Equity spot price for `ticker`. *)
    | DividendFactor of {ticker : string}                                   (* Equity continuous dividend yield for `ticker`. *)
    | CreditPillar of {entityId : string, tenor : string}                   (* Single par CDS maturity pillar. *)
    | CorrelationFactor of {factorA : string, factorB : string}             (* Pairwise correlation entry `(factorA, factorB)`. *)

  (* Built-in ISO 4217 United States Dollar (`USD`, 2 minor units, T+2). *)
  val usd : currency

  (* Built-in ISO 4217 Euro (`EUR`, 2 minor units, T+2). *)
  val eur : currency

  (* Built-in ISO 4217 British Pound Sterling (`GBP`, 2 minor units, T+2). *)
  val gbp : currency

  (* Built-in ISO 4217 Japanese Yen (`JPY`, 0 minor units, T+2). *)
  val jpy : currency

  (* Built-in ISO 4217 Swiss Franc (`CHF`, 2 minor units, T+2). *)
  val chf : currency

  (* Built-in ISO 4217 Canadian Dollar (`CAD`, 2 minor units, T+1). *)
  val cad : currency

  (* Built-in ISO 4217 Australian Dollar (`AUD`, 2 minor units, T+2). *)
  val aud : currency

  (* Built-in ISO 4217 New Zealand Dollar (`NZD`, 2 minor units, T+2). *)
  val nzd : currency

  (* Built-in ISO 4217 Swedish Krona (`SEK`, 2 minor units, T+2). *)
  val sek : currency

  (* Built-in ISO 4217 Norwegian Krone (`NOK`, 2 minor units, T+2). *)
  val nok : currency

  (* Built-in ISO 4217 Danish Krone (`DKK`, 2 minor units, T+2). *)
  val dkk : currency

  (* Built-in ISO 4217 Hong Kong Dollar (`HKD`, 2 minor units, T+2). *)
  val hkd : currency

  (* Built-in ISO 4217 Singapore Dollar (`SGD`, 2 minor units, T+2). *)
  val sgd : currency

  (* Built-in ISO 4217 Chinese Yuan Renminbi (`CNY`, 2 minor units, T+2). *)
  val cny : currency

  (* Built-in ISO 4217 Brazilian Real (`BRL`, 2 minor units, T+2). *)
  val brl : currency

  (* Built-in ISO 4217 Mexican Peso (`MXN`, 2 minor units, T+2). *)
  val mxn : currency

  (* Built-in ISO 4217 South African Rand (`ZAR`, 2 minor units, T+2). *)
  val zar : currency

  (* `currencyFromCode code` looks up a built-in uppercase 3-letter ISO 4217 currency code.

     Raises: `FinanceError.Error` if `code` is not a recognized built-in currency code.

     Example: `currencyFromCode "USD" = usd` *)
  val currencyFromCode : string -> currency

  (* `customCurrency spec` constructs a custom 3-letter uppercase ISO currency with validated `minorUnits` (`0..6`) and `spotLagDays` (`0..5`).

     Raises: `FinanceError.Error` if `code` is not 3 ASCII uppercase letters or counts are out of range. *)
  val customCurrency : {code : string, minorUnits : int, spotLagDays : int} -> currency

  (* `currencyCode c` returns the 3-letter ISO 4217 code string of `c`.

     Example: `currencyCode eur = "EUR"` *)
  val currencyCode : currency -> string

  (* `minorUnits c` returns the number of decimal minor-unit digits of `c` (`0` for `JPY`, `2` for `USD`). *)
  val minorUnits : currency -> int

  (* `spotLagDays c` returns the standard FX/money-market spot settlement lag in business days for `c`. *)
  val spotLagDays : currency -> int

  (* `compareCurrency (a, b)` defines a strict total lexicographic order on ISO currency codes. *)
  val compareCurrency : currency * currency -> order

  (* `money (c, x)` constructs a finite currency-tagged `amount`.

     Raises: `FinanceError.Error` if `x` is NaN or infinite. *)
  val money : currency * real -> amount

  (* `zero c` returns `{currency = c, amount = 0.0}`. *)
  val zero : currency -> amount

  (* `add (a, b)` adds two same-currency monetary amounts.

     Raises: `FinanceError.Error` if `#currency a <> #currency b` or the sum is non-finite.

     Example: `Real.abs (#amount (add (money (usd, 10.0), money (usd, 2.5))) - 12.5) < 1.0e~12` *)
  val add : amount * amount -> amount

  (* `sub (a, b)` subtracts `b` from `a` in the same currency.

     Raises: `FinanceError.Error` if `#currency a <> #currency b` or the difference is non-finite. *)
  val sub : amount * amount -> amount

  (* `neg a` negates the amount of `a` while preserving its currency. *)
  val neg : amount -> amount

  (* `scale (k, a)` multiplies the amount of `a` by finite scalar `k`.

     Raises: `FinanceError.Error` if `k` or the product is non-finite. *)
  val scale : real * amount -> amount

  (* `roundMinor a` rounds `#amount a` to the nearest minor unit of `#currency a`. *)
  val roundMinor : amount -> amount

  (* `convert fxRate target a` converts `a` into `target` currency using `fxRate (source, target)` (quote-per-base multiplier).

     Raises: `FinanceError.Error` if the FX rate is non-positive or non-finite. *)
  val convert : (currency * currency -> real) -> currency -> amount -> amount

  (* `formatAmount a` formats `a` as `"1234.50 USD"` rounded to its minor-unit decimals. *)
  val formatAmount : amount -> string

  (* The empty zero multi-currency cash bag. *)
  val emptyBag : bag

  (* `singleBag a` creates a `bag` containing only `a`. *)
  val singleBag : amount -> bag

  (* `fromAmounts xs` sums a list of possibly multi-currency amounts into a canonical `bag`. *)
  val fromAmounts : amount list -> bag

  (* `toAmounts b` returns the non-zero currency amounts in `b` sorted by `compareCurrency`. *)
  val toAmounts : bag -> amount list

  (* `amountIn (b, c)` returns the balance of currency `c` in `b` (`0.0` if absent). *)
  val amountIn : bag * currency -> real

  (* `addBag (a, b)` merges two multi-currency bags currency-by-currency. *)
  val addBag : bag * bag -> bag

  (* `subBag (a, b)` subtracts bag `b` from bag `a` currency-by-currency. *)
  val subBag : bag * bag -> bag

  (* `negBag b` negates every currency balance in `b`. *)
  val negBag : bag -> bag

  (* `scaleBag (k, b)` multiplies every balance in `b` by finite scalar `k`.

     Raises: `FinanceError.Error` if `k` is non-finite. *)
  val scaleBag : real * bag -> bag

  (* `valueIn fxRate target b` converts and sums every currency balance in `b` into `target`. *)
  val valueIn : (currency * currency -> real) -> currency -> bag -> amount

  (* `compareMarketId (a, b)` defines a strict total order on `market_id` keys. *)
  val compareMarketId : market_id * market_id -> order

  (* The empty `market_id_set`. *)
  val emptyIds : market_id_set

  (* `singleId id` builds a singleton `market_id_set`. *)
  val singleId : market_id -> market_id_set

  (* `idsFromList xs` constructs a deduplicated sorted `market_id_set`. *)
  val idsFromList : market_id list -> market_id_set

  (* `idsToList s` lists all elements of `s` in canonical sorted order. *)
  val idsToList : market_id_set -> market_id list

  (* `idMember (s, id)` tests membership in `s` in O(log n). *)
  val idMember : market_id_set * market_id -> bool

  (* `unionIds (a, b)` computes the set union of `a` and `b`. *)
  val unionIds : market_id_set * market_id_set -> market_id_set

  (* `intersectIds (a, b)` computes the set intersection of `a` and `b`. *)
  val intersectIds : market_id_set * market_id_set -> market_id_set

  (* `disjointIds (a, b)` returns `true` iff `a` and `b` share no `market_id`. *)
  val disjointIds : market_id_set * market_id_set -> bool

  (* `compareRiskFactor (a, b)` defines a strict total order on `risk_factor_key` values. *)
  val compareRiskFactor : risk_factor_key * risk_factor_key -> order

  (* `riskClassOf k` maps risk-factor pillar `k` to its ISDA SIMM / FRTB `risk_class`.

     Example: `riskClassOf (RatePillar {curveId = "USD-SOFR", tenor = "5Y"}) = Girr` *)
  val riskClassOf : risk_factor_key -> risk_class

  (* `riskFactorToString k` renders a canonical ASCII identifier string for `k`. *)
  val riskFactorToString : risk_factor_key -> string
end
