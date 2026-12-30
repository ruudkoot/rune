# signature PDE_BLACK_SCHOLES

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **PDE_BLACK_SCHOLES**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/pde/pde\_black\_scholes\_sig.sml](../../../../../lib/math/pde/pde_black_scholes_sig.sml) |

## Synopsis

```sml
signature PDE_BLACK_SCHOLES
structure PdeBlackScholes :> PDE_BLACK_SCHOLES
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdeBlackScholes`](../str/PdeBlackScholes.md) | 1D Black-Scholes financial PDE solvers: Crank-Nicolson with Rannacher half-step startup, BDF2, and Projected SOR (PSOR) early-exercise for European, American, and single/double barrier options, plus closed-form analytic pricing (`d03nd`) and Vecer 1D PDE arithmetic average-price Asian options (`d03ne`). | [lib/math/pde/pde\_black\_scholes.sml](../../../../../lib/math/pde/pde_black_scholes.sml) |

1D Black-Scholes financial PDE solvers: Crank-Nicolson with Rannacher
half-step startup, BDF2, and Projected SOR (PSOR) early-exercise for
European, American, and single/double barrier options, plus closed-form
analytic pricing (`d03nd`) and Vecer 1D PDE arithmetic average-price Asian
options (`d03ne`).

**Equivalents** NAG Mark 31.1 `D03` (`d03nc`, `d03nd`, `d03ne`);
`OptionPricing`.

## Contents

[Option, barrier, and scheme types](#option-barrier-and-scheme-types) &middot;
[Solvers](#solvers)

## Interface

<pre>
signature PDE_BLACK_SCHOLES =
sig
  datatype <a href="#type-option_kind">option_kind</a> =
      <a href="#con-call">Call</a>
    | <a href="#con-put">Put</a>
  datatype <a href="#type-exercise_style">exercise_style</a> =
      <a href="#con-european">European</a>
    | <a href="#con-american">American</a>
  datatype <a href="#type-barrier_spec">barrier_spec</a> =
      <a href="#con-nobarrier">NoBarrier</a>
    | <a href="#con-downandout">DownAndOut</a> of {<a href="#fld-downandout.barrier">barrier</a> : real, <a href="#fld-downandout.rebate">rebate</a> : real}
    | <a href="#con-upandout">UpAndOut</a> of {<a href="#fld-upandout.barrier">barrier</a> : real, <a href="#fld-upandout.rebate">rebate</a> : real}
    | <a href="#con-doubleknockout">DoubleKnockOut</a> of {
        <a href="#fld-doubleknockout.lower">lower</a> : real,
        <a href="#fld-doubleknockout.upper">upper</a> : real,
        <a href="#fld-doubleknockout.lowerrebate">lowerRebate</a> : real,
        <a href="#fld-doubleknockout.upperrebate">upperRebate</a> : real
      }
  datatype <a href="#type-asian_strike">asian_strike</a> =
      <a href="#con-fixedstrike">FixedStrike</a>
    | <a href="#con-floatingstrike">FloatingStrike</a>
  datatype <a href="#type-time_scheme">time_scheme</a> =
      <a href="#con-cranknicolsonrannacher">CrankNicolsonRannacher</a>
    | <a href="#con-bdf2">Bdf2</a>
  type <a href="#type-market_params">market_params</a> = {
    <a href="#fld-market_params.spot">spot</a> : real,
    <a href="#fld-market_params.strike">strike</a> : real,
    <a href="#fld-market_params.maturity">maturity</a> : real,
    <a href="#fld-market_params.rate">rate</a> : real,
    <a href="#fld-market_params.dividend">dividend</a> : real,
    <a href="#fld-market_params.volatility">volatility</a> : real
  }
  type <a href="#type-greeks">greeks</a> = {
    <a href="#fld-greeks.price">price</a> : real,
    <a href="#fld-greeks.delta">delta</a> : real,
    <a href="#fld-greeks.gamma">gamma</a> : real,
    <a href="#fld-greeks.vega">vega</a> : real,
    <a href="#fld-greeks.theta">theta</a> : real,
    <a href="#fld-greeks.rho">rho</a> : real
  }
  type <a href="#type-pde_options">pde_options</a> = {
    <a href="#fld-pde_options.scheme">scheme</a> : time_scheme,
    <a href="#fld-pde_options.numspot">numSpot</a> : int,
    <a href="#fld-pde_options.numtime">numTime</a> : int,
    <a href="#fld-pde_options.smaxfactor">sMaxFactor</a> : real,
    <a href="#fld-pde_options.psoromega">psorOmega</a> : real,
    <a href="#fld-pde_options.psortol">psorTol</a> : real,
    <a href="#fld-pde_options.psormaxiter">psorMaxIter</a> : int,
    <a href="#fld-pde_options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-pde_result">pde_result</a> = {
    <a href="#fld-pde_result.scheme">scheme</a> : time_scheme,
    <a href="#fld-pde_result.spotgrid">spotGrid</a> : RealVector.vector,
    <a href="#fld-pde_result.values">values</a> : RealVector.vector,
    <a href="#fld-pde_result.deltagrid">deltaGrid</a> : RealVector.vector,
    <a href="#fld-pde_result.gammagrid">gammaGrid</a> : RealVector.vector,
    <a href="#fld-pde_result.price">price</a> : real,
    <a href="#fld-pde_result.delta">delta</a> : real,
    <a href="#fld-pde_result.gamma">gamma</a> : real,
    <a href="#fld-pde_result.theta">theta</a> : real,
    <a href="#fld-pde_result.steps">steps</a> : int,
    <a href="#fld-pde_result.gridsize">gridSize</a> : int
  }
  type <a href="#type-asian_result">asian_result</a> = {
    <a href="#fld-asian_result.price">price</a> : real,
    <a href="#fld-asian_result.delta">delta</a> : real,
    <a href="#fld-asian_result.gamma">gamma</a> : real,
    <a href="#fld-asian_result.geometriclowerbound">geometricLowerBound</a> : real,
    <a href="#fld-asian_result.steps">steps</a> : int,
    <a href="#fld-asian_result.gridsize">gridSize</a> : int
  }
  val <a href="#val-defaultpdeoptions">defaultPdeOptions</a> : pde_options
  val <a href="#val-solvepde">solvePde</a> : pde_options -&gt; {
    <a href="#fld-solvepde.kind">kind</a> : option_kind,
    <a href="#fld-solvepde.style">style</a> : exercise_style,
    <a href="#fld-solvepde.barrier">barrier</a> : barrier_spec,
    <a href="#fld-solvepde.params">params</a> : market_params
  } -&gt; pde_result
  val <a href="#val-solvegeneralpde">solveGeneralPde</a> : pde_options -&gt; {
    <a href="#fld-solvegeneralpde.spot">spot</a> : real,
    <a href="#fld-solvegeneralpde.smin">sMin</a> : real,
    <a href="#fld-solvegeneralpde.smax">sMax</a> : real,
    <a href="#fld-solvegeneralpde.maturity">maturity</a> : real,
    <a href="#fld-solvegeneralpde.rate">rate</a> : real -&gt; real,
    <a href="#fld-solvegeneralpde.dividend">dividend</a> : real -&gt; real,
    <a href="#fld-solvegeneralpde.volatility">volatility</a> : real * real -&gt; real,
    <a href="#fld-solvegeneralpde.payoff">payoff</a> : real -&gt; real,
    <a href="#fld-solvegeneralpde.lowerbc">lowerBc</a> : real -&gt; real,
    <a href="#fld-solvegeneralpde.upperbc">upperBc</a> : real -&gt; real,
    <a href="#fld-solvegeneralpde.american">american</a> : bool
  } -&gt; pde_result
  val <a href="#val-analytic">analytic</a> : {
    <a href="#fld-analytic.kind">kind</a> : option_kind,
    <a href="#fld-analytic.barrier">barrier</a> : barrier_spec,
    <a href="#fld-analytic.params">params</a> : market_params
  } -&gt; greeks
  val <a href="#val-solveaverageprice">solveAveragePrice</a> : pde_options -&gt; {
    <a href="#fld-solveaverageprice.kind">kind</a> : option_kind,
    <a href="#fld-solveaverageprice.striketype">strikeType</a> : asian_strike,
    <a href="#fld-solveaverageprice.params">params</a> : market_params
  } -&gt; asian_result
end
</pre>

## Option, barrier, and scheme types

### <a name="type-option_kind"></a>`option_kind`

```sml
datatype option_kind =
    Call
  | Put
```

Vanilla option payoff type.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-call"></a>`Call` |  | Right to buy underlying at strike `K`: payoff `max(S - K, 0)`. |
| <a name="con-put"></a>`Put` |  | Right to sell underlying at strike `K`: payoff `max(K - S, 0)`. |

### <a name="type-exercise_style"></a>`exercise_style`

```sml
datatype exercise_style =
    European
  | American
```

Exercise timing style.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-european"></a>`European` |  | Exercise permitted only at maturity `T`. |
| <a name="con-american"></a>`American` |  | Early exercise permitted continuously for `0 <= t <= T` (solved via PSOR). |

### <a name="type-barrier_spec"></a>`barrier_spec`

```sml
datatype barrier_spec =
    NoBarrier
  | DownAndOut of {barrier : real, rebate : real}
  | UpAndOut of {barrier : real, rebate : real}
  | DoubleKnockOut of {
      lower : real,
      upper : real,
      lowerRebate : real,
      upperRebate : real
    }
```

Continuous knock-out barrier configuration for the Black-Scholes PDE domain.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-nobarrier"></a>`NoBarrier` |  | Standard unbounded spot domain `[0, sMax]`. |
| <a name="con-downandout"></a>`DownAndOut` | `{barrier : real, rebate : real}` | Knocks out if spot hits `barrier < spot`, paying `rebate`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-downandout.barrier"></a>`barrier` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-downandout.rebate"></a>`rebate` | `real` |  |
| <a name="con-upandout"></a>`UpAndOut` | `{barrier : real, rebate : real}` | Knocks out if spot hits `barrier > spot`, paying `rebate`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-upandout.barrier"></a>`barrier` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-upandout.rebate"></a>`rebate` | `real` |  |
| <a name="con-doubleknockout"></a>`DoubleKnockOut` | `{ lower : real, upper : real, lowerRebate : real, upperRebate : real }` | Knocks out if spot hits `lower` or `upper`, paying the corresponding rebate. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doubleknockout.lower"></a>`lower` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doubleknockout.upper"></a>`upper` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doubleknockout.lowerrebate"></a>`lowerRebate` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-doubleknockout.upperrebate"></a>`upperRebate` | `real` |  |

### <a name="type-asian_strike"></a>`asian_strike`

```sml
datatype asian_strike =
    FixedStrike
  | FloatingStrike
```

Strike convention for continuously monitored arithmetic average-price Asian options (`d03ne`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-fixedstrike"></a>`FixedStrike` |  | Payoff `max(A_T - K, 0)` (Call) or `max(K - A_T, 0)` (Put). |
| <a name="con-floatingstrike"></a>`FloatingStrike` |  | Payoff `max(S_T - A_T, 0)` (Call) or `max(A_T - S_T, 0)` (Put). |

### <a name="type-time_scheme"></a>`time_scheme`

```sml
datatype time_scheme =
    CrankNicolsonRannacher
  | Bdf2
```

Implicit time-stepping scheme for the 1D Black-Scholes PDE.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cranknicolsonrannacher"></a>`CrankNicolsonRannacher` |  | Four implicit Euler half-steps at expiry followed by Crank-Nicolson. |
| <a name="con-bdf2"></a>`Bdf2` |  | Two implicit Euler half-steps at expiry followed by L-stable BDF2. |

### <a name="type-market_params"></a>`market_params`

```sml
type market_params = {
  spot : real,
  strike : real,
  maturity : real,
  rate : real,
  dividend : real,
  volatility : real
}
```

Standard Black-Scholes market parameters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-market_params.spot"></a>`spot` | `real` |  |
| <a name="fld-market_params.strike"></a>`strike` | `real` |  |
| <a name="fld-market_params.maturity"></a>`maturity` | `real` |  |
| <a name="fld-market_params.rate"></a>`rate` | `real` |  |
| <a name="fld-market_params.dividend"></a>`dividend` | `real` |  |
| <a name="fld-market_params.volatility"></a>`volatility` | `real` |  |

### <a name="type-greeks"></a>`greeks`

```sml
type greeks = {
  price : real,
  delta : real,
  gamma : real,
  vega : real,
  theta : real,
  rho : real
}
```

Option value and finite-difference or closed-form Greeks at `spot`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-greeks.price"></a>`price` | `real` |  |
| <a name="fld-greeks.delta"></a>`delta` | `real` |  |
| <a name="fld-greeks.gamma"></a>`gamma` | `real` |  |
| <a name="fld-greeks.vega"></a>`vega` | `real` |  |
| <a name="fld-greeks.theta"></a>`theta` | `real` |  |
| <a name="fld-greeks.rho"></a>`rho` | `real` |  |

### <a name="type-pde_options"></a>`pde_options`

```sml
type pde_options = {
  scheme : time_scheme,
  numSpot : int,
  numTime : int,
  sMaxFactor : real,
  psorOmega : real,
  psorTol : real,
  psorMaxIter : int,
  limits : PdeLimits.t option
}
```

Grid, time-stepping, and PSOR configuration for 1D Black-Scholes PDE solves.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pde_options.scheme"></a>`scheme` | `time_scheme` |  |
| <a name="fld-pde_options.numspot"></a>`numSpot` | `int` |  |
| <a name="fld-pde_options.numtime"></a>`numTime` | `int` |  |
| <a name="fld-pde_options.smaxfactor"></a>`sMaxFactor` | `real` |  |
| <a name="fld-pde_options.psoromega"></a>`psorOmega` | `real` |  |
| <a name="fld-pde_options.psortol"></a>`psorTol` | `real` |  |
| <a name="fld-pde_options.psormaxiter"></a>`psorMaxIter` | `int` |  |
| <a name="fld-pde_options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-pde_result"></a>`pde_result`

```sml
type pde_result = {
  scheme : time_scheme,
  spotGrid : RealVector.vector,
  values : RealVector.vector,
  deltaGrid : RealVector.vector,
  gammaGrid : RealVector.vector,
  price : real,
  delta : real,
  gamma : real,
  theta : real,
  steps : int,
  gridSize : int
}
```

Immutable 1D Black-Scholes PDE solution over the spatial spot grid and interpolated at `spot`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pde_result.scheme"></a>`scheme` | `time_scheme` |  |
| <a name="fld-pde_result.spotgrid"></a>`spotGrid` | `RealVector.vector` |  |
| <a name="fld-pde_result.values"></a>`values` | `RealVector.vector` |  |
| <a name="fld-pde_result.deltagrid"></a>`deltaGrid` | `RealVector.vector` |  |
| <a name="fld-pde_result.gammagrid"></a>`gammaGrid` | `RealVector.vector` |  |
| <a name="fld-pde_result.price"></a>`price` | `real` |  |
| <a name="fld-pde_result.delta"></a>`delta` | `real` |  |
| <a name="fld-pde_result.gamma"></a>`gamma` | `real` |  |
| <a name="fld-pde_result.theta"></a>`theta` | `real` |  |
| <a name="fld-pde_result.steps"></a>`steps` | `int` |  |
| <a name="fld-pde_result.gridsize"></a>`gridSize` | `int` |  |

### <a name="type-asian_result"></a>`asian_result`

```sml
type asian_result = {
  price : real,
  delta : real,
  gamma : real,
  geometricLowerBound : real,
  steps : int,
  gridSize : int
}
```

Result of a continuously monitored arithmetic average-price Asian option PDE solve (`d03ne`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-asian_result.price"></a>`price` | `real` |  |
| <a name="fld-asian_result.delta"></a>`delta` | `real` |  |
| <a name="fld-asian_result.gamma"></a>`gamma` | `real` |  |
| <a name="fld-asian_result.geometriclowerbound"></a>`geometricLowerBound` | `real` |  |
| <a name="fld-asian_result.steps"></a>`steps` | `int` |  |
| <a name="fld-asian_result.gridsize"></a>`gridSize` | `int` |  |

### <a name="val-defaultpdeoptions"></a>`defaultPdeOptions`

```sml
val defaultPdeOptions : pde_options
```

Default 1D Black-Scholes PDE options ([`CrankNicolsonRannacher`](#con-cranknicolsonrannacher), `numSpot = 200`, `numTime = 200`, `sMaxFactor = 4.0`).

## Solvers

### <a name="val-solvepde"></a>`solvePde`

```sml
val solvePde : pde_options -> {
  kind : option_kind,
  style : exercise_style,
  barrier : barrier_spec,
  params : market_params
} -> pde_result
```

`solvePde opts spec` prices European, American, or single/double barrier options via 1D Black-Scholes PDE.

Uses a kink-aligned spot grid, Rannacher damping or BDF2 time stepping, and Projected
SOR for American early-exercise complementarity (`d03nc`).

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid market parameters, barriers, options, convergence failure, or limits.

**Equivalents** NAG Mark 31.1 `d03nc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvepde.kind"></a>`kind` | `option_kind` |  |
| <a name="fld-solvepde.style"></a>`style` | `exercise_style` |  |
| <a name="fld-solvepde.barrier"></a>`barrier` | `barrier_spec` |  |
| <a name="fld-solvepde.params"></a>`params` | `market_params` |  |

### <a name="val-solvegeneralpde"></a>`solveGeneralPde`

```sml
val solveGeneralPde : pde_options -> {
  spot : real,
  sMin : real,
  sMax : real,
  maturity : real,
  rate : real -> real,
  dividend : real -> real,
  volatility : real * real -> real,
  payoff : real -> real,
  lowerBc : real -> real,
  upperBc : real -> real,
  american : bool
} -> pde_result
```

`solveGeneralPde opts spec` solves the 1D Black-Scholes PDE with local volatility and term-structure callbacks.

Integrates `V_tau = 0.5 * sigma(S,t)^2 * S^2 * V_SS + (r(t) - q(t)) * S * V_S - r(t) * V`
with custom terminal `payoff` and optional American early exercise (`d03nc`).

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid grid, callbacks, convergence failure, non-finite values, or limits.

**Equivalents** NAG Mark 31.1 `d03nc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvegeneralpde.spot"></a>`spot` | `real` |  |
| <a name="fld-solvegeneralpde.smin"></a>`sMin` | `real` |  |
| <a name="fld-solvegeneralpde.smax"></a>`sMax` | `real` |  |
| <a name="fld-solvegeneralpde.maturity"></a>`maturity` | `real` |  |
| <a name="fld-solvegeneralpde.rate"></a>`rate` | `real -> real` |  |
| <a name="fld-solvegeneralpde.dividend"></a>`dividend` | `real -> real` |  |
| <a name="fld-solvegeneralpde.volatility"></a>`volatility` | `real * real -> real` |  |
| <a name="fld-solvegeneralpde.payoff"></a>`payoff` | `real -> real` |  |
| <a name="fld-solvegeneralpde.lowerbc"></a>`lowerBc` | `real -> real` |  |
| <a name="fld-solvegeneralpde.upperbc"></a>`upperBc` | `real -> real` |  |
| <a name="fld-solvegeneralpde.american"></a>`american` | `bool` |  |

### <a name="val-analytic"></a>`analytic`

```sml
val analytic : {
  kind : option_kind,
  barrier : barrier_spec,
  params : market_params
} -> greeks
```

`analytic spec` evaluates closed-form Black-Scholes price and Greeks for European vanilla or single-barrier options.

Uses Special.erfc for full double-precision normal CDF accuracy and Reiner-Rubinstein
formulas for [`DownAndOut`](#con-downandout) and [`UpAndOut`](#con-upandout) barriers (`d03nd`).

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid market parameters, double barriers, or non-finite inputs.

**Equivalents** NAG Mark 31.1 `d03nd`; `OptionPricing`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-analytic.kind"></a>`kind` | `option_kind` |  |
| <a name="fld-analytic.barrier"></a>`barrier` | `barrier_spec` |  |
| <a name="fld-analytic.params"></a>`params` | `market_params` |  |

### <a name="val-solveaverageprice"></a>`solveAveragePrice`

```sml
val solveAveragePrice : pde_options -> {
  kind : option_kind,
  strikeType : asian_strike,
  params : market_params
} -> asian_result
```

`solveAveragePrice opts spec` prices continuously monitored arithmetic Asian options via Vecer's 1D PDE (`d03ne`).

Solves the exact numeraire-reduced 1D parabolic PDE with Rannacher Crank-Nicolson
stepping and also computes the closed-form Kemna-Vorst geometric Asian price.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid market parameters, options, non-finite inputs, or limits.

**Equivalents** NAG Mark 31.1 `d03ne`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solveaverageprice.kind"></a>`kind` | `option_kind` |  |
| <a name="fld-solveaverageprice.striketype"></a>`strikeType` | `asian_strike` |  |
| <a name="fld-solveaverageprice.params"></a>`params` | `market_params` |  |

---

<sub>Generated by runedoc from lib/math/pde/pde\_black\_scholes\_sig.sml; do not edit.</sub>
