(* Correlated multi-currency, multi-asset Monte Carlo engine: Hull-White
   1-Factor short rates with closed-form affine discount bond reconstruction,
   FX diffusion, Equity GBM / Local-Vol / Andersen QE Heston, Cox credit
   defaults, counter-based CRN (`Random.hash`), antithetic variates, and
   Longstaff-Schwartz (`LSM`) backward QR regression.

   Area: Mathematics, time, and finance

   Equivalents: QuantLib `MonteCarloModel` / `PathGenerator`; OpenGamma Strata `MonteCarloMarketData`. *)
signature MONTE_CARLO =
sig
  (* Maximum `(numPaths * numSteps * numFactors)` simulation cell budget (`25000000`) to prevent allocation bombs. *)
  val maxScenarioCells : int

  (* Hull-White 1-Factor Gaussian short-rate parameters (`meanReversion > 0`, `sigma >= 0`). *)
  type hw1f_params = {meanReversion : real, sigma : real}

  (* Equity spot diffusion process choice. *)
  datatype equity_dynamics =
      LognormalGbm    (* Black-Scholes correlated geometric Brownian motion using ATM/term-structure vol. *)
    | DupireLocalVol  (* Dupire local-volatility diffusion extracted from the equity's `VolSurface.t`. *)
    | HestonQe of {
        v0 : real,
        kappa : real,
        theta : real,
        xi : real,
        rhoSpotVar : real
      } (* Heston stochastic volatility simulated via Andersen (2008) Quadratic-Exponential (`QE`) scheme. *)

  (* Multi-asset diffusion model calibration specification. *)
  type model_spec = {
    defaultHw1f : hw1f_params,
    currencyHw1f : (Money.currency * hw1f_params) list,
    equityModels : (string * equity_dynamics) list,
    lsmPolynomialDegree : int
  }

  (* Monte Carlo simulation configuration with deterministic `seed`, antithetic pairing, and time-grid controls. *)
  type config = {
    numPaths : int,
    antithetic : bool,
    seed : Word64.word,
    timeGrid : CivilDate.t vector option,
    maxStepsPerYear : int,
    model : model_spec
  }

  (* Monte Carlo price estimate with standard error and 95% asymptotic confidence interval. *)
  type mc_estimate = {
    mean : Money.amount,
    stdError : real,
    ci95Lo : real,
    ci95Hi : real,
    effectivePaths : int
  }

  (* Immutable simulated multi-factor joint scenario cube over `(stepIdx, pathIdx)` with exact HW1F affine bond reconstruction. *)
  type scenario_cube

  (* Default multi-factor diffusion parameters (`a = 0.05`, `sigma = 0.01`, `LognormalGbm`, degree-3 LSM basis). *)
  val defaultModelSpec : model_spec

  (* Default Monte Carlo configuration (`4096` antithetic paths, deterministic seed, quarterly/monthly grid). *)
  val defaultConfig : config

  (* `buildTimeGrid spec` constructs a sorted deduplicated simulation date grid starting at `#asOf spec`.

     Includes all `#requiredDates spec` and subdivides long gaps according to `#maxStepsPerYear spec`.

     Raises: `FinanceError.Error` if `#horizon spec < #asOf spec` or `#maxStepsPerYear spec < 1`.

     Example: `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val d1 = CivilDate.fromYmd {year = 2027, month = 1, day = 1} val g = buildTimeGrid {asOf = d0, horizon = d1, requiredDates = Vector.fromList [d1], maxStepsPerYear = 4} in Vector.length g >= 5 andalso Vector.sub (g, 0) = d0 end` *)
  val buildTimeGrid : {
    asOf : CivilDate.t,
    horizon : CivilDate.t,
    requiredDates : CivilDate.t vector,
    maxStepsPerYear : int
  } -> CivilDate.t vector

  (* `buildTimeGridWithLimits lim spec` builds a simulation date grid enforcing explicit resource bounds `lim`.

     Raises: `FinanceError.Error` if `lim` is invalid, `#horizon spec < #asOf spec`, or `#maxGridDates lim` is exceeded. *)
  val buildTimeGridWithLimits : FinanceLimits.t -> {
    asOf : CivilDate.t,
    horizon : CivilDate.t,
    requiredDates : CivilDate.t vector,
    maxStepsPerYear : int
  } -> CivilDate.t vector

  (* `simulate cfg spec` generates a correlated joint `scenario_cube` covering all factors in `#dependencies spec` across `#dates spec` using counter-based `CRN` draws.

     Raises: `FinanceError.Error` if cell count exceeds `maxScenarioCells` or model parameters are invalid. *)
  val simulate : config -> {
    market : Market.t,
    dependencies : Money.market_id_set,
    dates : CivilDate.t vector
  } -> scenario_cube

  (* `simulateWithLimits lim cfg spec` generates a correlated joint `scenario_cube` enforcing `lim`.

     Raises: `FinanceError.Error` if `lim` is invalid, `#numPaths cfg > #maxPaths lim`, or cell count exceeds `#maxScenarioCells lim`. *)
  val simulateWithLimits : FinanceLimits.t -> config -> {
    market : Market.t,
    dependencies : Money.market_id_set,
    dates : CivilDate.t vector
  } -> scenario_cube

  (* `cubeDates cube` returns the chronological simulation date grid of `cube`. *)
  val cubeDates : scenario_cube -> CivilDate.t vector

  (* `cubePaths cube` returns the number of simulated paths in `cube`. *)
  val cubePaths : scenario_cube -> int

  (* `hw1fBondPrice cube q` computes the exact closed-form Hull-White 1F conditional discount factor `P_c(t_k, maturity)` at `(#stepIdx q, #pathIdx q)`. *)
  val hw1fBondPrice : scenario_cube -> {
    currency : Money.currency,
    stepIdx : int,
    pathIdx : int,
    maturity : CivilDate.t
  } -> real

  (* `fxSpotAt cube q` reads the simulated FX rate `(base, quote)` at `(#stepIdx q, #pathIdx q)`. *)
  val fxSpotAt : scenario_cube -> {
    base : Money.currency,
    quote : Money.currency,
    stepIdx : int,
    pathIdx : int
  } -> real

  (* `equitySpotAt cube q` reads the simulated spot price of `#ticker q` at `(#stepIdx q, #pathIdx q)`. *)
  val equitySpotAt : scenario_cube -> {
    ticker : string,
    stepIdx : int,
    pathIdx : int
  } -> real

  (* `numeraireAt cube q` reads the simulated money-market account `M_c(t_k)` in `#currency q` at `(#stepIdx q, #pathIdx q)`. *)
  val numeraireAt : scenario_cube -> {
    currency : Money.currency,
    stepIdx : int,
    pathIdx : int
  } -> real

  (* `defaultedByAt cube q` tests whether `#entityId q` has defaulted on or before `#stepIdx q` on path `#pathIdx q`. *)
  val defaultedByAt : scenario_cube -> {
    entityId : string,
    stepIdx : int,
    pathIdx : int
  } -> bool

  (* `priceContract cfg env` prices any `Contract.t` (including path-dependent and Bermudan/American `Anytime` contracts via `LSM`) under `cfg`. *)
  val priceContract : config -> {
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency,
    contract : Contract.t
  } -> mc_estimate

  (* `priceContractWithLimits lim cfg env` prices `Contract.t` under `cfg` while enforcing explicit `FinanceLimits.t` ceilings `lim`.

     Raises: `FinanceError.Error` if `lim` is invalid or any cap in `lim` is exceeded. *)
  val priceContractWithLimits : FinanceLimits.t -> config -> {
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency,
    contract : Contract.t
  } -> mc_estimate

  (* `exposurePathsContract env c` computes the conditional clean MtM matrix `V[stepIdx][pathIdx]` of `c` in `#reportingCurrency env` across `#cube env`.

     Uses backward `LSM` regression with zero nested Monte Carlo. *)
  val exposurePathsContract : {
    cube : scenario_cube,
    market : Market.t,
    fixings : Market.fixings,
    reportingCurrency : Money.currency,
    lsmDegree : int
  } -> Contract.t -> real vector vector
end
