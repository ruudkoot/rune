# signature PDE_HYPERBOLIC

[Partial Differential Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **PDE_HYPERBOLIC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/math/pde/pde\_hyperbolic\_sig.sml](../../../../../lib/math/pde/pde_hyperbolic_sig.sml) |

## Synopsis

```sml
signature PDE_HYPERBOLIC
structure PdeHyperbolic :> PDE_HYPERBOLIC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PdeHyperbolic`](../str/PdeHyperbolic.md) | 1D finite-volume hyperbolic conservation laws and convection-diffusion: Upwind, Lax-Friedrichs, Roe (with Harten entropy fix), Osher-Solomon, HLL, HLLC, exact 1D Euler gas-dynamics Riemann solver, TVD MUSCL slope limiters, 5th-order WENO5 reconstruction, and SSP-RK3 / stiff BDF integration. | [lib/math/pde/pde\_hyperbolic.sml](../../../../../lib/math/pde/pde_hyperbolic.sml) |

1D finite-volume hyperbolic conservation laws and convection-diffusion:
Upwind, Lax-Friedrichs, Roe (with Harten entropy fix), Osher-Solomon,
HLL, HLLC, exact 1D Euler gas-dynamics Riemann solver, TVD MUSCL slope
limiters, 5th-order WENO5 reconstruction, and SSP-RK3 / stiff BDF integration.

**Equivalents** NAG Mark 31.1 `D03` (`d03pf`, `d03pl`, `d03ps`, `d03pu`,
`d03pv`, `d03pw`, `d03px`).

## Contents

[Flux, limiter, reconstruction, and boundary types](#flux-limiter-reconstruction-and-boundary-types) &middot;
[Defaults and Euler gas-dynamics utilities](#defaults-and-euler-gas-dynamics-utilities) &middot;
[General finite-volume conservation-law solver](#general-finite-volume-conservation-law-solver)

## Interface

<pre>
signature PDE_HYPERBOLIC =
sig
  datatype <a href="#type-flux_scheme">flux_scheme</a> =
      <a href="#con-upwind">Upwind</a>
    | <a href="#con-laxfriedrichs">LaxFriedrichs</a>
    | <a href="#con-roe">Roe</a>
    | <a href="#con-osher">Osher</a>
    | <a href="#con-hll">Hll</a>
    | <a href="#con-hllc">Hllc</a>
  datatype <a href="#type-limiter">limiter</a> =
      <a href="#con-minmod">Minmod</a>
    | <a href="#con-vanleer">VanLeer</a>
    | <a href="#con-superbee">Superbee</a>
    | <a href="#con-mc">Mc</a>
  datatype <a href="#type-reconstruction">reconstruction</a> =
      <a href="#con-piececonst">PieceConst</a>
    | <a href="#con-muscl">Muscl</a> of limiter
    | <a href="#con-weno5">Weno5</a>
  datatype <a href="#type-time_integrator">time_integrator</a> =
      <a href="#con-ssprk3">SspRk3</a>
    | <a href="#con-bdfstiff">BdfStiff</a>
  datatype <a href="#type-bc_kind">bc_kind</a> =
      <a href="#con-transmissive">Transmissive</a>
    | <a href="#con-periodic">Periodic</a>
    | <a href="#con-reflective">Reflective</a>
    | <a href="#con-fixedstate">FixedState</a> of RealVector.vector
    | <a href="#con-timevarying">TimeVarying</a> of real -&gt; RealVector.vector
  type <a href="#type-euler_state">euler_state</a> = {
    <a href="#fld-euler_state.rho">rho</a> : real,
    <a href="#fld-euler_state.u">u</a> : real,
    <a href="#fld-euler_state.p">p</a> : real
  }
  type <a href="#type-euler_riemann_solution">euler_riemann_solution</a> = {
    <a href="#fld-euler_riemann_solution.pstar">pStar</a> : real,
    <a href="#fld-euler_riemann_solution.ustar">uStar</a> : real,
    <a href="#fld-euler_riemann_solution.rhostarl">rhoStarL</a> : real,
    <a href="#fld-euler_riemann_solution.rhostarr">rhoStarR</a> : real,
    <a href="#fld-euler_riemann_solution.leftwave">leftWave</a> : string,
    <a href="#fld-euler_riemann_solution.rightwave">rightWave</a> : string,
    <a href="#fld-euler_riemann_solution.sample">sample</a> : real -&gt; euler_state
  }
  type <a href="#type-conservation_law">conservation_law</a> = {
    <a href="#fld-conservation_law.numvars">numVars</a> : int,
    <a href="#fld-conservation_law.flux">flux</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-conservation_law.maxwavespeed">maxWaveSpeed</a> : RealVector.vector -&gt; real,
    <a href="#fld-conservation_law.roeflux">roeFlux</a> : (RealVector.vector * RealVector.vector -&gt; RealVector.vector) option,
    <a href="#fld-conservation_law.osherflux">osherFlux</a> : (RealVector.vector * RealVector.vector -&gt; RealVector.vector) option,
    <a href="#fld-conservation_law.hllcflux">hllcFlux</a> : (RealVector.vector * RealVector.vector -&gt; RealVector.vector) option,
    <a href="#fld-conservation_law.source">source</a> : ({x : real, t : real, u : RealVector.vector} -&gt; RealVector.vector) option,
    <a href="#fld-conservation_law.diffusion">diffusion</a> : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector} -&gt; RealVector.vector) option
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.fluxscheme">fluxScheme</a> : flux_scheme,
    <a href="#fld-options.reconstruction">reconstruction</a> : reconstruction,
    <a href="#fld-options.integrator">integrator</a> : time_integrator,
    <a href="#fld-options.cfl">cfl</a> : real,
    <a href="#fld-options.fixeddt">fixedDt</a> : real option,
    <a href="#fld-options.entropyfix">entropyFix</a> : real,
    <a href="#fld-options.rtol">rtol</a> : real,
    <a href="#fld-options.atol">atol</a> : real,
    <a href="#fld-options.limits">limits</a> : PdeLimits.t option
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.fluxscheme">fluxScheme</a> : flux_scheme,
    <a href="#fld-solution.reconstruction">reconstruction</a> : reconstruction,
    <a href="#fld-solution.t0">t0</a> : real,
    <a href="#fld-solution.tend">tEnd</a> : real,
    <a href="#fld-solution.numvars">numVars</a> : int,
    <a href="#fld-solution.nx">nx</a> : int,
    <a href="#fld-solution.dx">dx</a> : real,
    <a href="#fld-solution.xs">xs</a> : RealVector.vector,
    <a href="#fld-solution.ufinal">uFinal</a> : RealVector.vector vector,
    <a href="#fld-solution.initialmass">initialMass</a> : RealVector.vector,
    <a href="#fld-solution.finalmass">finalMass</a> : RealVector.vector,
    <a href="#fld-solution.steps">steps</a> : int,
    <a href="#fld-solution.maxspeed">maxSpeed</a> : real
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-eulerprimtocons">eulerPrimToCons</a> : {<a href="#fld-eulerprimtocons.gamma">gamma</a> : real} -&gt; euler_state -&gt; RealVector.vector
  val <a href="#val-eulerconstoprim">eulerConsToPrim</a> : {<a href="#fld-eulerconstoprim.gamma">gamma</a> : real} -&gt; RealVector.vector -&gt; euler_state
  val <a href="#val-eulerlaw">eulerLaw</a> : {<a href="#fld-eulerlaw.gamma">gamma</a> : real} -&gt; conservation_law
  val <a href="#val-solveeulerriemann">solveEulerRiemann</a> : {
    <a href="#fld-solveeulerriemann.gamma">gamma</a> : real,
    <a href="#fld-solveeulerriemann.left">left</a> : euler_state,
    <a href="#fld-solveeulerriemann.right">right</a> : euler_state
  } -&gt; euler_riemann_solution
  val <a href="#val-solve">solve</a> : options -&gt; {
    <a href="#fld-solve.law">law</a> : conservation_law,
    <a href="#fld-solve.xmin">xMin</a> : real,
    <a href="#fld-solve.xmax">xMax</a> : real,
    <a href="#fld-solve.nx">nx</a> : int,
    <a href="#fld-solve.t0">t0</a> : real,
    <a href="#fld-solve.t1">t1</a> : real,
    <a href="#fld-solve.u0">u0</a> : real -&gt; RealVector.vector,
    <a href="#fld-solve.leftbc">leftBc</a> : bc_kind,
    <a href="#fld-solve.rightbc">rightBc</a> : bc_kind
  } -&gt; solution
end
</pre>

## Flux, limiter, reconstruction, and boundary types

### <a name="type-flux_scheme"></a>`flux_scheme`

```sml
datatype flux_scheme =
    Upwind
  | LaxFriedrichs
  | Roe
  | Osher
  | Hll
  | Hllc
```

Finite-volume numerical interface flux scheme.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-upwind"></a>`Upwind` |  | Characteristic upwind flux with Harten entropy fix for transonic waves. |
| <a name="con-laxfriedrichs"></a>`LaxFriedrichs` |  | Local Lax-Friedrichs (Rusanov) diffusive flux. |
| <a name="con-roe"></a>`Roe` |  | Roe approximate Riemann solver with Harten entropy fix. |
| <a name="con-osher"></a>`Osher` |  | Osher-Solomon path-integral flux via Gauss-Legendre quadrature. |
| <a name="con-hll"></a>`Hll` |  | Harten-Lax-van Leer two-wave approximate Riemann flux. |
| <a name="con-hllc"></a>`Hllc` |  | HLLC three-wave contact-resolving approximate Riemann flux. |

### <a name="type-limiter"></a>`limiter`

```sml
datatype limiter =
    Minmod
  | VanLeer
  | Superbee
  | Mc
```

Total-Variation-Diminishing (TVD) slope limiter for 2nd-order MUSCL reconstruction.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-minmod"></a>`Minmod` |  | Most diffusive TVD limiter `max(0, min(1, r))`. |
| <a name="con-vanleer"></a>`VanLeer` |  | Smooth harmonic TVD limiter `(r + \|r\|) / (1 + \|r\|)`. |
| <a name="con-superbee"></a>`Superbee` |  | Compressive TVD limiter `max(0, min(2r, 1), min(r, 2))`. |
| <a name="con-mc"></a>`Mc` |  | Monotonized central limiter `max(0, min(2r, (1 + r) / 2, 2))`. |

### <a name="type-reconstruction"></a>`reconstruction`

```sml
datatype reconstruction =
    PieceConst
  | Muscl of limiter
  | Weno5
```

Spatial interface reconstruction accuracy order.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-piececonst"></a>`PieceConst` |  | First-order piecewise-constant Godunov cell states. |
| <a name="con-muscl"></a>`Muscl` | `limiter` | Second-order piecewise-linear MUSCL with TVD slope limiting. |
| <a name="con-weno5"></a>`Weno5` |  | Fifth-order Jiang-Shu/WENO-Z nonlinear weighted essentially non-oscillatory reconstruction. |

### <a name="type-time_integrator"></a>`time_integrator`

```sml
datatype time_integrator =
    SspRk3
  | BdfStiff
```

Time integration strategy for semi-discrete finite-volume hyperbolic systems.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ssprk3"></a>`SspRk3` |  | Explicit 3-stage 3rd-order Strong-Stability-Preserving Shu-Osher Runge-Kutta. |
| <a name="con-bdfstiff"></a>`BdfStiff` |  | Implicit stiff variable-order BDF (Ivp.Bdf) for stiff sources or diffusion. |

### <a name="type-bc_kind"></a>`bc_kind`

```sml
datatype bc_kind =
    Transmissive
  | Periodic
  | Reflective
  | FixedState of RealVector.vector
  | TimeVarying of real -> RealVector.vector
```

Boundary condition applied to ghost cells at the left or right domain edge.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-transmissive"></a>`Transmissive` |  | Zero-gradient outflow extrapolation from boundary cells. |
| <a name="con-periodic"></a>`Periodic` |  | Periodic wrap-around matching left and right edges. |
| <a name="con-reflective"></a>`Reflective` |  | Solid-wall reflection negating momentum component `1` if present. |
| <a name="con-fixedstate"></a>`FixedState` | `RealVector.vector` | Constant prescribed ghost-cell conservative state. |
| <a name="con-timevarying"></a>`TimeVarying` | `real -> RealVector.vector` | Time-dependent prescribed ghost-cell state. |

### <a name="type-euler_state"></a>`euler_state`

```sml
type euler_state = {
  rho : real,
  u : real,
  p : real
}
```

Primitive 1D compressible Euler gas-dynamics state `(density, velocity, pressure)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-euler_state.rho"></a>`rho` | `real` |  |
| <a name="fld-euler_state.u"></a>`u` | `real` |  |
| <a name="fld-euler_state.p"></a>`p` | `real` |  |

### <a name="type-euler_riemann_solution"></a>`euler_riemann_solution`

```sml
type euler_riemann_solution = {
  pStar : real,
  uStar : real,
  rhoStarL : real,
  rhoStarR : real,
  leftWave : string,
  rightWave : string,
  sample : real -> euler_state
}
```

Exact self-similar 1D Euler gas-dynamics Riemann problem solution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-euler_riemann_solution.pstar"></a>`pStar` | `real` |  |
| <a name="fld-euler_riemann_solution.ustar"></a>`uStar` | `real` |  |
| <a name="fld-euler_riemann_solution.rhostarl"></a>`rhoStarL` | `real` |  |
| <a name="fld-euler_riemann_solution.rhostarr"></a>`rhoStarR` | `real` |  |
| <a name="fld-euler_riemann_solution.leftwave"></a>`leftWave` | `string` |  |
| <a name="fld-euler_riemann_solution.rightwave"></a>`rightWave` | `string` |  |
| <a name="fld-euler_riemann_solution.sample"></a>`sample` | `real -> euler_state` |  |

### <a name="type-conservation_law"></a>`conservation_law`

```sml
type conservation_law = {
  numVars : int,
  flux : RealVector.vector -> RealVector.vector,
  maxWaveSpeed : RealVector.vector -> real,
  roeFlux : (RealVector.vector * RealVector.vector -> RealVector.vector) option,
  osherFlux : (RealVector.vector * RealVector.vector -> RealVector.vector) option,
  hllcFlux : (RealVector.vector * RealVector.vector -> RealVector.vector) option,
  source : ({x : real, t : real, u : RealVector.vector} -> RealVector.vector) option,
  diffusion : ({x : real, t : real, u : RealVector.vector, ux : RealVector.vector} -> RealVector.vector) option
}
```

Conservation law `U_t + F(U)_x = D(x, t, U)_x + S(x, t, U)` over `numVars` components.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-conservation_law.numvars"></a>`numVars` | `int` |  |
| <a name="fld-conservation_law.flux"></a>`flux` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-conservation_law.maxwavespeed"></a>`maxWaveSpeed` | `RealVector.vector -> real` |  |
| <a name="fld-conservation_law.roeflux"></a>`roeFlux` | `(RealVector.vector * RealVector.vector -> RealVector.vector) option` |  |
| <a name="fld-conservation_law.osherflux"></a>`osherFlux` | `(RealVector.vector * RealVector.vector -> RealVector.vector) option` |  |
| <a name="fld-conservation_law.hllcflux"></a>`hllcFlux` | `(RealVector.vector * RealVector.vector -> RealVector.vector) option` |  |
| <a name="fld-conservation_law.source"></a>`source` | `({x : real, t : real, u : RealVector.vector} -> RealVector.vector) option` |  |
| <a name="fld-conservation_law.diffusion"></a>`diffusion` | `({x : real, t : real, u : RealVector.vector, ux : RealVector.vector} -> RealVector.vector) option` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  fluxScheme : flux_scheme,
  reconstruction : reconstruction,
  integrator : time_integrator,
  cfl : real,
  fixedDt : real option,
  entropyFix : real,
  rtol : real,
  atol : real,
  limits : PdeLimits.t option
}
```

Configuration options for 1D finite-volume hyperbolic integration.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.fluxscheme"></a>`fluxScheme` | `flux_scheme` |  |
| <a name="fld-options.reconstruction"></a>`reconstruction` | `reconstruction` |  |
| <a name="fld-options.integrator"></a>`integrator` | `time_integrator` |  |
| <a name="fld-options.cfl"></a>`cfl` | `real` |  |
| <a name="fld-options.fixeddt"></a>`fixedDt` | `real option` |  |
| <a name="fld-options.entropyfix"></a>`entropyFix` | `real` |  |
| <a name="fld-options.rtol"></a>`rtol` | `real` |  |
| <a name="fld-options.atol"></a>`atol` | `real` |  |
| <a name="fld-options.limits"></a>`limits` | `PdeLimits.t option` |  |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  fluxScheme : flux_scheme,
  reconstruction : reconstruction,
  t0 : real,
  tEnd : real,
  numVars : int,
  nx : int,
  dx : real,
  xs : RealVector.vector,
  uFinal : RealVector.vector vector,
  initialMass : RealVector.vector,
  finalMass : RealVector.vector,
  steps : int,
  maxSpeed : real
}
```

Immutable finite-volume hyperbolic solution on cell centers `xs`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.fluxscheme"></a>`fluxScheme` | `flux_scheme` |  |
| <a name="fld-solution.reconstruction"></a>`reconstruction` | `reconstruction` |  |
| <a name="fld-solution.t0"></a>`t0` | `real` |  |
| <a name="fld-solution.tend"></a>`tEnd` | `real` |  |
| <a name="fld-solution.numvars"></a>`numVars` | `int` |  |
| <a name="fld-solution.nx"></a>`nx` | `int` |  |
| <a name="fld-solution.dx"></a>`dx` | `real` |  |
| <a name="fld-solution.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-solution.ufinal"></a>`uFinal` | `RealVector.vector vector` |  |
| <a name="fld-solution.initialmass"></a>`initialMass` | `RealVector.vector` |  |
| <a name="fld-solution.finalmass"></a>`finalMass` | `RealVector.vector` |  |
| <a name="fld-solution.steps"></a>`steps` | `int` |  |
| <a name="fld-solution.maxspeed"></a>`maxSpeed` | `real` |  |

## Defaults and Euler gas-dynamics utilities

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default hyperbolic options ([`Hll`](#con-hll), `Muscl VanLeer`, [`SspRk3`](#con-ssprk3), `cfl = 0.45`, `entropyFix = 1e-2`).

### <a name="val-eulerprimtocons"></a>`eulerPrimToCons`

```sml
val eulerPrimToCons : {gamma : real} -> euler_state -> RealVector.vector
```

`eulerPrimToCons {gamma} s` converts primitive Euler state `s` to conservative `[rho, rho*u, E]`.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) if `gamma <= 1.0`, `rho <= 0.0`, `p < 0.0`, or values are non-finite.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eulerprimtocons.gamma"></a>`gamma` | `real` |  |

### <a name="val-eulerconstoprim"></a>`eulerConsToPrim`

```sml
val eulerConsToPrim : {gamma : real} -> RealVector.vector -> euler_state
```

`eulerConsToPrim {gamma} u` converts conservative `[rho, rho*u, E]` to primitive [`euler_state`](#type-euler_state).

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) if `u` length is not 3, `gamma <= 1.0`, or density is non-positive.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eulerconstoprim.gamma"></a>`gamma` | `real` |  |

### <a name="val-eulerlaw"></a>`eulerLaw`

```sml
val eulerLaw : {gamma : real} -> conservation_law
```

`eulerLaw {gamma}` constructs the 1D ideal-gas Euler conservation law with exact Roe, Osher, and HLLC fluxes.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) if `gamma <= 1.0` or non-finite.

**Equivalents** NAG Mark 31.1 `d03pu`, `d03pv`, `d03pw`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-eulerlaw.gamma"></a>`gamma` | `real` |  |

### <a name="val-solveeulerriemann"></a>`solveEulerRiemann`

```sml
val solveEulerRiemann : {
  gamma : real,
  left : euler_state,
  right : euler_state
} -> euler_riemann_solution
```

`solveEulerRiemann {gamma, left, right}` solves the exact 1D ideal-gas Euler Riemann problem.

Computes star-region `(pStar, uStar, rhoStarL, rhoStarR)` via Newton-Raphson
and returns `sample` evaluating the exact self-similar wave structure at speed `s = x / t`.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid `gamma`, non-positive density or pressure, vacuum failure, or non-finite inputs.

**Equivalents** NAG Mark 31.1 `d03px`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solveeulerriemann.gamma"></a>`gamma` | `real` |  |
| <a name="fld-solveeulerriemann.left"></a>`left` | `euler_state` |  |
| <a name="fld-solveeulerriemann.right"></a>`right` | `euler_state` |  |

## General finite-volume conservation-law solver

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> {
  law : conservation_law,
  xMin : real,
  xMax : real,
  nx : int,
  t0 : real,
  t1 : real,
  u0 : real -> RealVector.vector,
  leftBc : bc_kind,
  rightBc : bc_kind
} -> solution
```

`solve opts spec` integrates `U_t + F(U)_x = D_x + S` on `[xMin, xMax]` over `nx` uniform cells.

Supports Upwind, Lax-Friedrichs, Roe, Osher-Solomon, HLL, and HLLC fluxes
paired with [`PieceConst`](#con-piececonst), TVD [`Muscl`](#con-muscl), or 5th-order [`Weno5`](#con-weno5) reconstruction
and [`SspRk3`](#con-ssprk3) or stiff [`BdfStiff`](#con-bdfstiff) time integration.

**Raises** [`PdeError.Error`](../sig/PDE_ERROR.md#exn-error) on invalid domain, `CflViolation`, non-finite state, or exceeded [`PdeLimits.t`](../sig/PDE_LIMITS.md#type-t).

**Equivalents** NAG Mark 31.1 `d03pf`, `d03pl`, `d03ps`, `d03pu`, `d03pv`, `d03pw`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve.law"></a>`law` | `conservation_law` |  |
| <a name="fld-solve.xmin"></a>`xMin` | `real` |  |
| <a name="fld-solve.xmax"></a>`xMax` | `real` |  |
| <a name="fld-solve.nx"></a>`nx` | `int` |  |
| <a name="fld-solve.t0"></a>`t0` | `real` |  |
| <a name="fld-solve.t1"></a>`t1` | `real` |  |
| <a name="fld-solve.u0"></a>`u0` | `real -> RealVector.vector` |  |
| <a name="fld-solve.leftbc"></a>`leftBc` | `bc_kind` |  |
| <a name="fld-solve.rightbc"></a>`rightBc` | `bc_kind` |  |

---

<sub>Generated by runedoc from lib/math/pde/pde\_hyperbolic\_sig.sml; do not edit.</sub>
