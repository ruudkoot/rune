# signature MONTE_CARLO

[Financial instruments, derivatives pricing, risk, and XVA](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **MONTE_CARLO**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/finance/monte\_carlo\_sig.sml](../../../../lib/finance/monte_carlo_sig.sml) |

## Synopsis

```sml
signature MONTE_CARLO
structure MonteCarlo :> MONTE_CARLO
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MonteCarlo`](../str/MonteCarlo.md) |  | [lib/finance/monte\_carlo.sml](../../../../lib/finance/monte_carlo.sml) |

Correlated multi-currency, multi-asset Monte Carlo engine: Hull-White
1-Factor short rates with closed-form affine discount bond reconstruction,
FX diffusion, Equity GBM / Local-Vol / Andersen QE Heston, Cox credit
defaults, counter-based CRN ([`Random.hash`](../../random/sig/RANDOM.md#val-hash)), antithetic variates, and
Longstaff-Schwartz (`LSM`) backward QR regression.

**Equivalents** QuantLib `MonteCarloModel` / `PathGenerator`; OpenGamma Strata `MonteCarloMarketData`.

## Interface

<pre>
signature MONTE_CARLO =
sig
  val <a href="#val-maxscenariocells">maxScenarioCells</a> : int
  type <a href="#type-hw1f_params">hw1f_params</a> = {<a href="#fld-hw1f_params.meanreversion">meanReversion</a> : real, <a href="#fld-hw1f_params.sigma">sigma</a> : real}
  datatype <a href="#type-equity_dynamics">equity_dynamics</a> =
      <a href="#con-lognormalgbm">LognormalGbm</a>
    | <a href="#con-dupirelocalvol">DupireLocalVol</a>
    | <a href="#con-hestonqe">HestonQe</a> of {
        <a href="#fld-hestonqe.v0">v0</a> : real,
        <a href="#fld-hestonqe.kappa">kappa</a> : real,
        <a href="#fld-hestonqe.theta">theta</a> : real,
        <a href="#fld-hestonqe.xi">xi</a> : real,
        <a href="#fld-hestonqe.rhospotvar">rhoSpotVar</a> : real
      }
  type <a href="#type-model_spec">model_spec</a> = {
    <a href="#fld-model_spec.defaulthw1f">defaultHw1f</a> : hw1f_params,
    <a href="#fld-model_spec.currencyhw1f">currencyHw1f</a> : (Money.currency * hw1f_params) list,
    <a href="#fld-model_spec.equitymodels">equityModels</a> : (string * equity_dynamics) list,
    <a href="#fld-model_spec.lsmpolynomialdegree">lsmPolynomialDegree</a> : int
  }
  type <a href="#type-config">config</a> = {
    <a href="#fld-config.numpaths">numPaths</a> : int,
    <a href="#fld-config.antithetic">antithetic</a> : bool,
    <a href="#fld-config.seed">seed</a> : Word64.word,
    <a href="#fld-config.timegrid">timeGrid</a> : CivilDate.t vector option,
    <a href="#fld-config.maxstepsperyear">maxStepsPerYear</a> : int,
    <a href="#fld-config.model">model</a> : model_spec
  }
  type <a href="#type-mc_estimate">mc_estimate</a> = {
    <a href="#fld-mc_estimate.mean">mean</a> : Money.amount,
    <a href="#fld-mc_estimate.stderror">stdError</a> : real,
    <a href="#fld-mc_estimate.ci95lo">ci95Lo</a> : real,
    <a href="#fld-mc_estimate.ci95hi">ci95Hi</a> : real,
    <a href="#fld-mc_estimate.effectivepaths">effectivePaths</a> : int
  }
  type <a href="#type-scenario_cube">scenario_cube</a>
  val <a href="#val-defaultmodelspec">defaultModelSpec</a> : model_spec
  val <a href="#val-defaultconfig">defaultConfig</a> : config
  val <a href="#val-buildtimegrid">buildTimeGrid</a> : {
    <a href="#fld-buildtimegrid.asof">asOf</a> : CivilDate.t,
    <a href="#fld-buildtimegrid.horizon">horizon</a> : CivilDate.t,
    <a href="#fld-buildtimegrid.requireddates">requiredDates</a> : CivilDate.t vector,
    <a href="#fld-buildtimegrid.maxstepsperyear">maxStepsPerYear</a> : int
  } -&gt; CivilDate.t vector
  val <a href="#val-buildtimegridwithlimits">buildTimeGridWithLimits</a> : FinanceLimits.t -&gt; {
    <a href="#fld-buildtimegridwithlimits.asof">asOf</a> : CivilDate.t,
    <a href="#fld-buildtimegridwithlimits.horizon">horizon</a> : CivilDate.t,
    <a href="#fld-buildtimegridwithlimits.requireddates">requiredDates</a> : CivilDate.t vector,
    <a href="#fld-buildtimegridwithlimits.maxstepsperyear">maxStepsPerYear</a> : int
  } -&gt; CivilDate.t vector
  val <a href="#val-simulate">simulate</a> : config -&gt; {
    <a href="#fld-simulate.market">market</a> : Market.t,
    <a href="#fld-simulate.dependencies">dependencies</a> : Money.market_id_set,
    <a href="#fld-simulate.dates">dates</a> : CivilDate.t vector
  } -&gt; scenario_cube
  val <a href="#val-simulatewithlimits">simulateWithLimits</a> : FinanceLimits.t -&gt; config -&gt; {
    <a href="#fld-simulatewithlimits.market">market</a> : Market.t,
    <a href="#fld-simulatewithlimits.dependencies">dependencies</a> : Money.market_id_set,
    <a href="#fld-simulatewithlimits.dates">dates</a> : CivilDate.t vector
  } -&gt; scenario_cube
  val <a href="#val-cubedates">cubeDates</a> : scenario_cube -&gt; CivilDate.t vector
  val <a href="#val-cubepaths">cubePaths</a> : scenario_cube -&gt; int
  val <a href="#val-hw1fbondprice">hw1fBondPrice</a> : scenario_cube -&gt; {
    <a href="#fld-hw1fbondprice.currency">currency</a> : Money.currency,
    <a href="#fld-hw1fbondprice.stepidx">stepIdx</a> : int,
    <a href="#fld-hw1fbondprice.pathidx">pathIdx</a> : int,
    <a href="#fld-hw1fbondprice.maturity">maturity</a> : CivilDate.t
  } -&gt; real
  val <a href="#val-fxspotat">fxSpotAt</a> : scenario_cube -&gt; {
    <a href="#fld-fxspotat.base">base</a> : Money.currency,
    <a href="#fld-fxspotat.quote">quote</a> : Money.currency,
    <a href="#fld-fxspotat.stepidx">stepIdx</a> : int,
    <a href="#fld-fxspotat.pathidx">pathIdx</a> : int
  } -&gt; real
  val <a href="#val-equityspotat">equitySpotAt</a> : scenario_cube -&gt; {
    <a href="#fld-equityspotat.ticker">ticker</a> : string,
    <a href="#fld-equityspotat.stepidx">stepIdx</a> : int,
    <a href="#fld-equityspotat.pathidx">pathIdx</a> : int
  } -&gt; real
  val <a href="#val-numeraireat">numeraireAt</a> : scenario_cube -&gt; {
    <a href="#fld-numeraireat.currency">currency</a> : Money.currency,
    <a href="#fld-numeraireat.stepidx">stepIdx</a> : int,
    <a href="#fld-numeraireat.pathidx">pathIdx</a> : int
  } -&gt; real
  val <a href="#val-defaultedbyat">defaultedByAt</a> : scenario_cube -&gt; {
    <a href="#fld-defaultedbyat.entityid">entityId</a> : string,
    <a href="#fld-defaultedbyat.stepidx">stepIdx</a> : int,
    <a href="#fld-defaultedbyat.pathidx">pathIdx</a> : int
  } -&gt; bool
  val <a href="#val-pricecontract">priceContract</a> : config -&gt; {
    <a href="#fld-pricecontract.market">market</a> : Market.t,
    <a href="#fld-pricecontract.fixings">fixings</a> : Market.fixings,
    <a href="#fld-pricecontract.reportingcurrency">reportingCurrency</a> : Money.currency,
    <a href="#fld-pricecontract.contract">contract</a> : Contract.t
  } -&gt; mc_estimate
  val <a href="#val-pricecontractwithlimits">priceContractWithLimits</a> : FinanceLimits.t -&gt; config -&gt; {
    <a href="#fld-pricecontractwithlimits.market">market</a> : Market.t,
    <a href="#fld-pricecontractwithlimits.fixings">fixings</a> : Market.fixings,
    <a href="#fld-pricecontractwithlimits.reportingcurrency">reportingCurrency</a> : Money.currency,
    <a href="#fld-pricecontractwithlimits.contract">contract</a> : Contract.t
  } -&gt; mc_estimate
  val <a href="#val-exposurepathscontract">exposurePathsContract</a> : {
    <a href="#fld-exposurepathscontract.cube">cube</a> : scenario_cube,
    <a href="#fld-exposurepathscontract.market">market</a> : Market.t,
    <a href="#fld-exposurepathscontract.fixings">fixings</a> : Market.fixings,
    <a href="#fld-exposurepathscontract.reportingcurrency">reportingCurrency</a> : Money.currency,
    <a href="#fld-exposurepathscontract.lsmdegree">lsmDegree</a> : int
  } -&gt; Contract.t -&gt; real vector vector
end
</pre>

### <a name="val-maxscenariocells"></a>`maxScenarioCells`

```sml
val maxScenarioCells : int
```

Maximum `(numPaths * numSteps * numFactors)` simulation cell budget (`25000000`) to prevent allocation bombs.

### <a name="type-hw1f_params"></a>`hw1f_params`

```sml
type hw1f_params = {meanReversion : real, sigma : real}
```

Hull-White 1-Factor Gaussian short-rate parameters (`meanReversion > 0`, `sigma >= 0`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hw1f_params.meanreversion"></a>`meanReversion` | `real` |  |
| <a name="fld-hw1f_params.sigma"></a>`sigma` | `real` |  |

### <a name="type-equity_dynamics"></a>`equity_dynamics`

```sml
datatype equity_dynamics =
    LognormalGbm
  | DupireLocalVol
  | HestonQe of {
      v0 : real,
      kappa : real,
      theta : real,
      xi : real,
      rhoSpotVar : real
    }
```

Equity spot diffusion process choice.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-lognormalgbm"></a>`LognormalGbm` |  | Black-Scholes correlated geometric Brownian motion using ATM/term-structure vol. |
| <a name="con-dupirelocalvol"></a>`DupireLocalVol` |  | Dupire local-volatility diffusion extracted from the equity's [`VolSurface.t`](../sig/VOL_SURFACE.md#type-t). |
| <a name="con-hestonqe"></a>`HestonQe` | `{ v0 : real, kappa : real, theta : real, xi : real, rhoSpotVar : real }` | Heston stochastic volatility simulated via Andersen (2008) Quadratic-Exponential (`QE`) scheme. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hestonqe.v0"></a>`v0` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hestonqe.kappa"></a>`kappa` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hestonqe.theta"></a>`theta` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hestonqe.xi"></a>`xi` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-hestonqe.rhospotvar"></a>`rhoSpotVar` | `real` |  |

### <a name="type-model_spec"></a>`model_spec`

```sml
type model_spec = {
  defaultHw1f : hw1f_params,
  currencyHw1f : (Money.currency * hw1f_params) list,
  equityModels : (string * equity_dynamics) list,
  lsmPolynomialDegree : int
}
```

Multi-asset diffusion model calibration specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-model_spec.defaulthw1f"></a>`defaultHw1f` | `hw1f_params` |  |
| <a name="fld-model_spec.currencyhw1f"></a>`currencyHw1f` | `(Money.currency * hw1f_params) list` |  |
| <a name="fld-model_spec.equitymodels"></a>`equityModels` | `(string * equity_dynamics) list` |  |
| <a name="fld-model_spec.lsmpolynomialdegree"></a>`lsmPolynomialDegree` | `int` |  |

### <a name="type-config"></a>`config`

```sml
type config = {
  numPaths : int,
  antithetic : bool,
  seed : Word64.word,
  timeGrid : CivilDate.t vector option,
  maxStepsPerYear : int,
  model : model_spec
}
```

Monte Carlo simulation configuration with deterministic `seed`, antithetic pairing, and time-grid controls.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-config.numpaths"></a>`numPaths` | `int` |  |
| <a name="fld-config.antithetic"></a>`antithetic` | `bool` |  |
| <a name="fld-config.seed"></a>`seed` | `Word64.word` |  |
| <a name="fld-config.timegrid"></a>`timeGrid` | `CivilDate.t vector option` |  |
| <a name="fld-config.maxstepsperyear"></a>`maxStepsPerYear` | `int` |  |
| <a name="fld-config.model"></a>`model` | `model_spec` |  |

### <a name="type-mc_estimate"></a>`mc_estimate`

```sml
type mc_estimate = {
  mean : Money.amount,
  stdError : real,
  ci95Lo : real,
  ci95Hi : real,
  effectivePaths : int
}
```

Monte Carlo price estimate with standard error and 95% asymptotic confidence interval.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mc_estimate.mean"></a>`mean` | `Money.amount` |  |
| <a name="fld-mc_estimate.stderror"></a>`stdError` | `real` |  |
| <a name="fld-mc_estimate.ci95lo"></a>`ci95Lo` | `real` |  |
| <a name="fld-mc_estimate.ci95hi"></a>`ci95Hi` | `real` |  |
| <a name="fld-mc_estimate.effectivepaths"></a>`effectivePaths` | `int` |  |

### <a name="type-scenario_cube"></a>`scenario_cube`

```sml
type scenario_cube
```

Immutable simulated multi-factor joint scenario cube over `(stepIdx, pathIdx)` with exact HW1F affine bond reconstruction.

### <a name="val-defaultmodelspec"></a>`defaultModelSpec`

```sml
val defaultModelSpec : model_spec
```

Default multi-factor diffusion parameters (`a = 0.05`, `sigma = 0.01`, [`LognormalGbm`](#con-lognormalgbm), degree-3 LSM basis).

### <a name="val-defaultconfig"></a>`defaultConfig`

```sml
val defaultConfig : config
```

Default Monte Carlo configuration (`4096` antithetic paths, deterministic seed, quarterly/monthly grid).

### <a name="val-buildtimegrid"></a>`buildTimeGrid`

```sml
val buildTimeGrid : {
  asOf : CivilDate.t,
  horizon : CivilDate.t,
  requiredDates : CivilDate.t vector,
  maxStepsPerYear : int
} -> CivilDate.t vector
```

`buildTimeGrid spec` constructs a sorted deduplicated simulation date grid starting at `#asOf spec`.

Includes all `#requiredDates spec` and subdivides long gaps according to `#maxStepsPerYear spec`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `#horizon spec < #asOf spec` or `#maxStepsPerYear spec < 1`.

**Example** `let val d0 = CivilDate.fromYmd {year = 2026, month = 1, day = 1} val d1 = CivilDate.fromYmd {year = 2027, month = 1, day = 1} val g = buildTimeGrid {asOf = d0, horizon = d1, requiredDates = Vector.fromList [d1], maxStepsPerYear = 4} in Vector.length g >= 5 andalso Vector.sub (g, 0) = d0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildtimegrid.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-buildtimegrid.horizon"></a>`horizon` | `CivilDate.t` |  |
| <a name="fld-buildtimegrid.requireddates"></a>`requiredDates` | `CivilDate.t vector` |  |
| <a name="fld-buildtimegrid.maxstepsperyear"></a>`maxStepsPerYear` | `int` |  |

### <a name="val-buildtimegridwithlimits"></a>`buildTimeGridWithLimits`

```sml
val buildTimeGridWithLimits : FinanceLimits.t -> {
  asOf : CivilDate.t,
  horizon : CivilDate.t,
  requiredDates : CivilDate.t vector,
  maxStepsPerYear : int
} -> CivilDate.t vector
```

`buildTimeGridWithLimits lim spec` builds a simulation date grid enforcing explicit resource bounds `lim`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `lim` is invalid, `#horizon spec < #asOf spec`, or `#maxGridDates lim` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildtimegridwithlimits.asof"></a>`asOf` | `CivilDate.t` |  |
| <a name="fld-buildtimegridwithlimits.horizon"></a>`horizon` | `CivilDate.t` |  |
| <a name="fld-buildtimegridwithlimits.requireddates"></a>`requiredDates` | `CivilDate.t vector` |  |
| <a name="fld-buildtimegridwithlimits.maxstepsperyear"></a>`maxStepsPerYear` | `int` |  |

### <a name="val-simulate"></a>`simulate`

```sml
val simulate : config -> {
  market : Market.t,
  dependencies : Money.market_id_set,
  dates : CivilDate.t vector
} -> scenario_cube
```

`simulate cfg spec` generates a correlated joint [`scenario_cube`](#type-scenario_cube) covering all factors in `#dependencies spec` across `#dates spec` using counter-based `CRN` draws.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if cell count exceeds [`maxScenarioCells`](#val-maxscenariocells) or model parameters are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simulate.market"></a>`market` | `Market.t` |  |
| <a name="fld-simulate.dependencies"></a>`dependencies` | `Money.market_id_set` |  |
| <a name="fld-simulate.dates"></a>`dates` | `CivilDate.t vector` |  |

### <a name="val-simulatewithlimits"></a>`simulateWithLimits`

```sml
val simulateWithLimits : FinanceLimits.t -> config -> {
  market : Market.t,
  dependencies : Money.market_id_set,
  dates : CivilDate.t vector
} -> scenario_cube
```

`simulateWithLimits lim cfg spec` generates a correlated joint [`scenario_cube`](#type-scenario_cube) enforcing `lim`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `lim` is invalid, `#numPaths cfg > #maxPaths lim`, or cell count exceeds `#maxScenarioCells lim`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-simulatewithlimits.market"></a>`market` | `Market.t` |  |
| <a name="fld-simulatewithlimits.dependencies"></a>`dependencies` | `Money.market_id_set` |  |
| <a name="fld-simulatewithlimits.dates"></a>`dates` | `CivilDate.t vector` |  |

### <a name="val-cubedates"></a>`cubeDates`

```sml
val cubeDates : scenario_cube -> CivilDate.t vector
```

`cubeDates cube` returns the chronological simulation date grid of `cube`.

### <a name="val-cubepaths"></a>`cubePaths`

```sml
val cubePaths : scenario_cube -> int
```

`cubePaths cube` returns the number of simulated paths in `cube`.

### <a name="val-hw1fbondprice"></a>`hw1fBondPrice`

```sml
val hw1fBondPrice : scenario_cube -> {
  currency : Money.currency,
  stepIdx : int,
  pathIdx : int,
  maturity : CivilDate.t
} -> real
```

`hw1fBondPrice cube q` computes the exact closed-form Hull-White 1F conditional discount factor `P_c(t_k, maturity)` at `(#stepIdx q, #pathIdx q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-hw1fbondprice.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-hw1fbondprice.stepidx"></a>`stepIdx` | `int` |  |
| <a name="fld-hw1fbondprice.pathidx"></a>`pathIdx` | `int` |  |
| <a name="fld-hw1fbondprice.maturity"></a>`maturity` | `CivilDate.t` |  |

### <a name="val-fxspotat"></a>`fxSpotAt`

```sml
val fxSpotAt : scenario_cube -> {
  base : Money.currency,
  quote : Money.currency,
  stepIdx : int,
  pathIdx : int
} -> real
```

`fxSpotAt cube q` reads the simulated FX rate `(base, quote)` at `(#stepIdx q, #pathIdx q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fxspotat.base"></a>`base` | `Money.currency` |  |
| <a name="fld-fxspotat.quote"></a>`quote` | `Money.currency` |  |
| <a name="fld-fxspotat.stepidx"></a>`stepIdx` | `int` |  |
| <a name="fld-fxspotat.pathidx"></a>`pathIdx` | `int` |  |

### <a name="val-equityspotat"></a>`equitySpotAt`

```sml
val equitySpotAt : scenario_cube -> {
  ticker : string,
  stepIdx : int,
  pathIdx : int
} -> real
```

`equitySpotAt cube q` reads the simulated spot price of `#ticker q` at `(#stepIdx q, #pathIdx q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-equityspotat.ticker"></a>`ticker` | `string` |  |
| <a name="fld-equityspotat.stepidx"></a>`stepIdx` | `int` |  |
| <a name="fld-equityspotat.pathidx"></a>`pathIdx` | `int` |  |

### <a name="val-numeraireat"></a>`numeraireAt`

```sml
val numeraireAt : scenario_cube -> {
  currency : Money.currency,
  stepIdx : int,
  pathIdx : int
} -> real
```

`numeraireAt cube q` reads the simulated money-market account `M_c(t_k)` in `#currency q` at `(#stepIdx q, #pathIdx q)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-numeraireat.currency"></a>`currency` | `Money.currency` |  |
| <a name="fld-numeraireat.stepidx"></a>`stepIdx` | `int` |  |
| <a name="fld-numeraireat.pathidx"></a>`pathIdx` | `int` |  |

### <a name="val-defaultedbyat"></a>`defaultedByAt`

```sml
val defaultedByAt : scenario_cube -> {
  entityId : string,
  stepIdx : int,
  pathIdx : int
} -> bool
```

`defaultedByAt cube q` tests whether `#entityId q` has defaulted on or before `#stepIdx q` on path `#pathIdx q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultedbyat.entityid"></a>`entityId` | `string` |  |
| <a name="fld-defaultedbyat.stepidx"></a>`stepIdx` | `int` |  |
| <a name="fld-defaultedbyat.pathidx"></a>`pathIdx` | `int` |  |

### <a name="val-pricecontract"></a>`priceContract`

```sml
val priceContract : config -> {
  market : Market.t,
  fixings : Market.fixings,
  reportingCurrency : Money.currency,
  contract : Contract.t
} -> mc_estimate
```

`priceContract cfg env` prices any [`Contract.t`](../sig/CONTRACT.md#type-t) (including path-dependent and Bermudan/American `Anytime` contracts via `LSM`) under `cfg`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pricecontract.market"></a>`market` | `Market.t` |  |
| <a name="fld-pricecontract.fixings"></a>`fixings` | `Market.fixings` |  |
| <a name="fld-pricecontract.reportingcurrency"></a>`reportingCurrency` | `Money.currency` |  |
| <a name="fld-pricecontract.contract"></a>`contract` | `Contract.t` |  |

### <a name="val-pricecontractwithlimits"></a>`priceContractWithLimits`

```sml
val priceContractWithLimits : FinanceLimits.t -> config -> {
  market : Market.t,
  fixings : Market.fixings,
  reportingCurrency : Money.currency,
  contract : Contract.t
} -> mc_estimate
```

`priceContractWithLimits lim cfg env` prices [`Contract.t`](../sig/CONTRACT.md#type-t) under `cfg` while enforcing explicit [`FinanceLimits.t`](../sig/FINANCE_LIMITS.md#type-t) ceilings `lim`.

**Raises** [`FinanceError.Error`](../sig/FINANCE_ERROR.md#exn-error) if `lim` is invalid or any cap in `lim` is exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pricecontractwithlimits.market"></a>`market` | `Market.t` |  |
| <a name="fld-pricecontractwithlimits.fixings"></a>`fixings` | `Market.fixings` |  |
| <a name="fld-pricecontractwithlimits.reportingcurrency"></a>`reportingCurrency` | `Money.currency` |  |
| <a name="fld-pricecontractwithlimits.contract"></a>`contract` | `Contract.t` |  |

### <a name="val-exposurepathscontract"></a>`exposurePathsContract`

```sml
val exposurePathsContract : {
  cube : scenario_cube,
  market : Market.t,
  fixings : Market.fixings,
  reportingCurrency : Money.currency,
  lsmDegree : int
} -> Contract.t -> real vector vector
```

`exposurePathsContract env c` computes the conditional clean MtM matrix `V[stepIdx][pathIdx]` of `c` in `#reportingCurrency env` across `#cube env`.

Uses backward `LSM` regression with zero nested Monte Carlo.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-exposurepathscontract.cube"></a>`cube` | `scenario_cube` |  |
| <a name="fld-exposurepathscontract.market"></a>`market` | `Market.t` |  |
| <a name="fld-exposurepathscontract.fixings"></a>`fixings` | `Market.fixings` |  |
| <a name="fld-exposurepathscontract.reportingcurrency"></a>`reportingCurrency` | `Money.currency` |  |
| <a name="fld-exposurepathscontract.lsmdegree"></a>`lsmDegree` | `int` |  |

---

<sub>Generated by runedoc from lib/finance/monte\_carlo\_sig.sml; do not edit.</sub>
