(* Point-in-time market environment separating forward bumpable quotes and
   calibrated curves/surfaces from immutable historical fixings, paired with
   PSD correlation matrices (Higham 2002 repair), Sha256 component fingerprints,
   and selective incremental recalibration on factor bumps.

   Area: Mathematics, time, and finance

   Equivalents: QuantLib `Quote` / `RelinkableHandle`; OpenGamma Strata `MarketData` / `ImmutableMarketData`. *)
signature MARKET =
sig
  (* Immutable store of past rate/FX/equity fixings and past credit default events strictly prior to `asOf`. *)
  type fixings

  (* Validated symmetric unit-diagonal positive-semidefinite correlation matrix over named risk factors. *)
  type correlation_matrix

  (* Discrete ex-date cash dividend payment for an equity underlying. *)
  type discrete_dividend = {exDate : CivilDate.t, cashAmount : real}

  (* Equity market data record bound to its denomination currency, discount curve, and volatility surface. *)
  type equity_data = {
    ticker : string,
    currency : Money.currency,
    spot : real,
    dividendYield : real,
    discreteDividends : discrete_dividend list,
    discountCurveId : string,
    volSurfaceId : string
  }

  (* Magnitude and convention of a market risk-factor bump. *)
  datatype bump_value =
      ShiftAbsolute of real (* Add raw delta `dx` (e.g. `0.0001` for +1 bp or `0.01` for +1% vol). *)
    | ShiftRelative of real (* Multiply quote by `1.0 + rel` (e.g. `0.01` for +1% relative spot bump). *)
    | OverrideValue of real (* Replace quote directly with the given finite value. *)

  (* Immutable point-in-time market snapshot at `asOf` holding raw quote recipes, calibrated curves/surfaces, and component digests. *)
  type t

  (* The empty historical `fixings` store. *)
  val emptyFixings : fixings

  (* `addFixing (fx, indexId, date, value)` records a historical fixing observation for `(indexId, date)`.

     Raises: `FinanceError.Error` if `value` is non-finite.

     Example: `let val d = CivilDate.fromYmd {year = 2026, month = 1, day = 2} val fx = addFixing (emptyFixings, "USD-SOFR", d, 0.0425) in case lookupFixing (fx, "USD-SOFR", d) of SOME v => Real.abs (v - 0.0425) < 1.0e~15 | NONE => false end` *)
  val addFixing : fixings * string * CivilDate.t * real -> fixings

  (* `addFixings (fx, indexId, rows)` bulk-inserts `(date, value)` fixing rows for `indexId`. *)
  val addFixings : fixings * string * (CivilDate.t * real) list -> fixings

  (* `lookupFixing (fx, indexId, date)` looks up a recorded fixing for `(indexId, date)`. *)
  val lookupFixing : fixings * string * CivilDate.t -> real option

  (* `requireFixing (fx, indexId, date)` returns the recorded fixing or raises `FinanceError.Error` if missing. *)
  val requireFixing : fixings * string * CivilDate.t -> real

  (* `recordDefault (fx, entityId, info)` records a historical credit default event prior to `asOf`.

     Raises: `FinanceError.Error` if `#realizedRecovery info` is outside `[0.0, 1.0]`. *)
  val recordDefault : fixings * string * {defaultDate : CivilDate.t, realizedRecovery : real} -> fixings

  (* `lookupDefault (fx, entityId)` returns `SOME` historical default event if `entityId` has already defaulted. *)
  val lookupDefault : fixings * string -> {defaultDate : CivilDate.t, realizedRecovery : real} option

  (* `identityCorrelation factors` creates an identity correlation matrix over distinct `factors`.

     Raises: `FinanceError.Error` if `factors` contains duplicate names. *)
  val identityCorrelation : string vector -> correlation_matrix

  (* `correlationFromMatrix (factors, mat)` validates symmetry, unit diagonal, `[-1, 1]` bounds, and positive-semidefiniteness of `mat`.

     Raises: `FinanceError.Error` if `mat` is not a valid PSD correlation matrix. *)
  val correlationFromMatrix : string vector * Tensor.f64 -> correlation_matrix

  (* `nearestCorrelationMatrix opts (factors, mat)` projects `mat` onto the nearest PSD unit-diagonal correlation matrix via Higham (2002).

     Raises: `FinanceError.Error` if `mat` is not square, non-finite, or `factors` mismatches dimension. *)
  val nearestCorrelationMatrix : {maxIters : int, tol : real} -> string vector * Tensor.f64 -> correlation_matrix

  (* `correlationFactors cm` returns the ordered factor name vector of `cm`. *)
  val correlationFactors : correlation_matrix -> string vector

  (* `correlationOf (cm, factorA, factorB)` returns the pairwise correlation (`1.0` if `factorA = factorB`, `0.0` if absent). *)
  val correlationOf : correlation_matrix * string * string -> real

  (* `correlationMatrix cm` returns the dense `Tensor.f64` view of `cm`. *)
  val correlationMatrix : correlation_matrix -> Tensor.f64

  (* `choleskyFactor cm` returns the lower-triangular Cholesky / pivoted-PSD factor `L` satisfying `L * L^T = cm`. *)
  val choleskyFactor : correlation_matrix -> Tensor.f64

  (* `empty asOf` creates an empty market snapshot anchored at `asOf`. *)
  val empty : CivilDate.t -> t

  (* `asOf m` returns the valuation date of `m`. *)
  val asOf : t -> CivilDate.t

  (* `withYieldCurve (m, curve)` installs pre-built yield curve `curve` under `YieldCurve.id curve`. *)
  val withYieldCurve : t * YieldCurve.t -> t

  (* `withBootstrappedDiscountCurve (m, spec)` bootstraps an OIS/discount curve, records its raw helper recipe for pillar bumping, and installs it in `m`. *)
  val withBootstrappedDiscountCurve : t * {
    id : string,
    currency : Money.currency,
    dayCount : BusinessCalendar.day_count,
    interp : YieldCurve.interp_kind,
    helpers : YieldCurve.rate_helper list
  } -> t

  (* `withBootstrappedProjectionCurve (m, spec)` bootstraps a projection curve against `#discountCurveId spec`, records its recipe, and installs it in `m`.

     Raises: `FinanceError.Error` if `#discountCurveId spec` is missing or forms a dependency cycle. *)
  val withBootstrappedProjectionCurve : t * {
    id : string,
    currency : Money.currency,
    dayCount : BusinessCalendar.day_count,
    interp : YieldCurve.interp_kind,
    discountCurveId : string,
    helpers : YieldCurve.rate_helper list
  } -> t

  (* `withCurrencyDiscountCurve (m, ccy, curveId)` binds `curveId` as the default CSA/OIS discount curve for currency `ccy`. *)
  val withCurrencyDiscountCurve : t * Money.currency * string -> t

  (* `yieldCurve (m, curveId)` retrieves the calibrated yield curve `curveId`.

     Raises: `FinanceError.Error` if `curveId` is not present in `m`. *)
  val yieldCurve : t * string -> YieldCurve.t

  (* `discountCurveForCurrency (m, ccy)` retrieves the default OIS discount curve bound to `ccy`.

     Raises: `FinanceError.Error` if no default discount curve is registered for `ccy`. *)
  val discountCurveForCurrency : t * Money.currency -> YieldCurve.t

  (* `withFxSpot (m, base, quote, rate)` registers spot exchange rate `rate` (quote units per 1 base unit).

     Raises: `FinanceError.Error` if `base = quote` or `rate <= 0.0` or non-finite. *)
  val withFxSpot : t * Money.currency * Money.currency * real -> t

  (* `fxSpot (m, base, quote)` returns `1.0` when `base = quote`, direct or inverse spot, or triangular cross rate via available hub currencies.

     Raises: `FinanceError.Error` if no FX path connects `base` and `quote`. *)
  val fxSpot : t * Money.currency * Money.currency -> real

  (* `fxForward (m, base, quote, maturity)` computes the covered-interest-parity outright FX forward `S * P_base(0, T) / P_quote(0, T)`. *)
  val fxForward : t * Money.currency * Money.currency * CivilDate.t -> real

  (* `withEquity (m, eq)` installs equity spot, dividend yield, discrete dividends, and curve/vol bindings in `m`.

     Raises: `FinanceError.Error` if `#spot eq <= 0.0` or non-finite. *)
  val withEquity : t * equity_data -> t

  (* `equity (m, ticker)` retrieves equity market data for `ticker`.

     Raises: `FinanceError.Error` if `ticker` is absent. *)
  val equity : t * string -> equity_data

  (* `equityForward (m, ticker, maturity)` computes the no-arbitrage forward equity price adjusted for continuous dividend yield and discrete ex-date cash dividends. *)
  val equityForward : t * string * CivilDate.t -> real

  (* `withVolSurface (m, surf)` installs calibrated volatility surface `surf` under `VolSurface.id surf`. *)
  val withVolSurface : t * VolSurface.t -> t

  (* `volSurface (m, surfaceId)` retrieves volatility surface `surfaceId`.

     Raises: `FinanceError.Error` if `surfaceId` is absent. *)
  val volSurface : t * string -> VolSurface.t

  (* `withCreditCurve (m, cc)` installs pre-built credit curve `cc` under `CreditCurve.entityId cc`. *)
  val withCreditCurve : t * CreditCurve.t -> t

  (* `withBootstrappedCreditCurve (m, spec)` bootstraps a par-CDS credit curve against `#discountCurveId spec`, stores its quote recipe, and installs it in `m`. *)
  val withBootstrappedCreditCurve : t * {
    entityId : string,
    currency : Money.currency,
    recoveryRate : real,
    discountCurveId : string,
    quotes : CreditCurve.cds_quote list
  } -> t

  (* `creditCurve (m, entityId)` retrieves the credit survival curve for `entityId`.

     Raises: `FinanceError.Error` if `entityId` is absent. *)
  val creditCurve : t * string -> CreditCurve.t

  (* `withCorrelations (m, cm)` installs global cross-factor correlation matrix `cm` in `m`. *)
  val withCorrelations : t * correlation_matrix -> t

  (* `correlations m` returns the installed `correlation_matrix` (or empty identity matrix if none was set). *)
  val correlations : t -> correlation_matrix

  (* `riskFactors m` enumerates all bumpable `Money.risk_factor_key` pillars currently registered in `m`. *)
  val riskFactors : t -> Money.risk_factor_key list

  (* `fingerprint m` returns the deterministic SHA-256 hex digest of all calibrated market state in `m`. *)
  val fingerprint : t -> string

  (* `componentFingerprint (m, id)` returns the deterministic SHA-256 hex digest of a single market component `id`. *)
  val componentFingerprint : t * Money.market_id -> string

  (* `applyBump (m, (factor, bump))` applies `bump` to `factor`, selectively re-bootstraps ONLY curves/surfaces depending on `factor`, and returns `(bumpedMarket, dirtyIds)`.

     Raises: `FinanceError.Error` if `factor` is unknown or the bumped quote violates positivity/arbitrage bounds. *)
  val applyBump : t * (Money.risk_factor_key * bump_value) -> t * Money.market_id_set

  (* `rollAsOf (m, newAsOf)` advances `asOf m` to `newAsOf >= asOf m` for Theta calculation.

     Term-structure zero rates and implied vols are held fixed by residual tenor.

     Raises: `FinanceError.Error` if `newAsOf < asOf m`. *)
  val rollAsOf : t * CivilDate.t -> t
end
