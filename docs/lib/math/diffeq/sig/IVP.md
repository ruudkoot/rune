# signature IVP

[Differential and Integral Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **IVP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/diffeq/ivp\_sig.sml](../../../../../lib/math/diffeq/ivp_sig.sml) |

## Synopsis

```sml
signature IVP
structure Ivp :> IVP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ivp`](../str/Ivp.md) | Initial-value ODE solvers: RK23, RK45, DOP853, variable-order Adams (1-12), stiff BDF (1-5), L-stable RadauIIA5, symplectic integrators, dense output, and Brent-localized multi-event detection. | [lib/math/diffeq/ivp.sml](../../../../../lib/math/diffeq/ivp.sml) |

Initial-value ODE solvers: explicit RK23/RK45/DOP853, variable-order Adams
(1-12), stiff BDF (1-5), L-stable RadauIIA5, and symplectic integrators.

Supports pluggable dense, banded, sparse, and matrix-free Newton-Krylov
GMRES Jacobians, constant or state-dependent mass matrices `M(t, y) y' = f(t, y)`, continuous C1 dense output, and Brent-localized multi-event
detection.

**Equivalents** NAG Mark 31.1 `D02` (`d02cj`, `d02ej`, `d02nb`, `d02nc`,
`d02ne`, `d02pe`, `d02pv`, `d02qf`); SciPy `scipy.integrate.solve_ivp`
([`RK23`](#con-rk23), [`RK45`](#con-rk45), [`DOP853`](#con-dop853), `BDF`, `Radau`); Hairer-Wanner [`DOP853`](#con-dop853)/`RADAU5`.

## Contents

[Method, Jacobian, mass-matrix, and event types](#method-jacobian-mass-matrix-and-event-types)

## Interface

<pre>
signature IVP =
sig
  datatype <a href="#type-method">method</a> =
      <a href="#con-rk23">RK23</a>
    | <a href="#con-rk45">RK45</a>
    | <a href="#con-dop853">DOP853</a>
    | <a href="#con-adams">Adams</a>
    | <a href="#con-bdf">Bdf</a>
    | <a href="#con-radauiia5">RadauIIA5</a>
    | <a href="#con-stormerverlet">StormerVerlet</a>
    | <a href="#con-yoshida4">Yoshida4</a>
    | <a href="#con-implicitmidpoint">ImplicitMidpoint</a>
  datatype <a href="#type-jacobian">jacobian</a> =
      <a href="#con-finitediffdense">FiniteDiffDense</a>
    | <a href="#con-finitediffbanded">FiniteDiffBanded</a> of {<a href="#fld-finitediffbanded.ml">ml</a> : int, <a href="#fld-finitediffbanded.mu">mu</a> : int}
    | <a href="#con-finitediffsparse">FiniteDiffSparse</a> of SparseMat.bool_t
    | <a href="#con-analyticdense">AnalyticDense</a> of real * RealVector.vector -&gt; Tensor.f64
    | <a href="#con-analyticbanded">AnalyticBanded</a> of {<a href="#fld-analyticbanded.ml">ml</a> : int, <a href="#fld-analyticbanded.mu">mu</a> : int, <a href="#fld-analyticbanded.eval">eval</a> : real * RealVector.vector -&gt; Tensor.f64}
    | <a href="#con-analyticsparse">AnalyticSparse</a> of real * RealVector.vector -&gt; SparseMat.f64
    | <a href="#con-matrixfreejvp">MatrixFreeJvp</a> of {
        <a href="#fld-matrixfreejvp.jvp">jvp</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
        <a href="#fld-matrixfreejvp.precond">precond</a> : (real * RealVector.vector * real -&gt; RealVector.vector -&gt; RealVector.vector) option
      }
  datatype <a href="#type-mass_matrix">mass_matrix</a> =
      <a href="#con-massidentity">MassIdentity</a>
    | <a href="#con-massconstantdense">MassConstantDense</a> of Tensor.f64
    | <a href="#con-massconstantsparse">MassConstantSparse</a> of SparseMat.f64
    | <a href="#con-massstatedense">MassStateDense</a> of real * RealVector.vector -&gt; Tensor.f64
    | <a href="#con-massstatesparse">MassStateSparse</a> of real * RealVector.vector -&gt; SparseMat.f64
  datatype <a href="#type-event_direction">event_direction</a> =
      <a href="#con-rising">Rising</a>
    | <a href="#con-falling">Falling</a>
    | <a href="#con-both">Both</a>
  type <a href="#type-event_spec">event_spec</a> = {
    <a href="#fld-event_spec.name">name</a> : string,
    <a href="#fld-event_spec.g">g</a> : real * RealVector.vector -&gt; real,
    <a href="#fld-event_spec.direction">direction</a> : event_direction,
    <a href="#fld-event_spec.terminal">terminal</a> : bool
  }
  type <a href="#type-event_hit">event_hit</a> = {
    <a href="#fld-event_hit.name">name</a> : string,
    <a href="#fld-event_hit.index">index</a> : int,
    <a href="#fld-event_hit.t">t</a> : real,
    <a href="#fld-event_hit.y">y</a> : RealVector.vector
  }
  datatype <a href="#type-status">status</a> =
      <a href="#con-completed">Completed</a>
    | <a href="#con-terminatedbyevent">TerminatedByEvent</a> of string
    | <a href="#con-steplimitreached">StepLimitReached</a>
    | <a href="#con-stepunderflow">StepUnderflow</a>
    | <a href="#con-convergencefailed">ConvergenceFailed</a>
    | <a href="#con-stiffnessdetected">StiffnessDetected</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.stepsaccepted">stepsAccepted</a> : int,
    <a href="#fld-stats.stepsrejected">stepsRejected</a> : int,
    <a href="#fld-stats.rhsevals">rhsEvals</a> : int,
    <a href="#fld-stats.jacevals">jacEvals</a> : int,
    <a href="#fld-stats.ludecomps">luDecomps</a> : int,
    <a href="#fld-stats.linearsolves">linearSolves</a> : int
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.rtol">rtol</a> : real,
    <a href="#fld-options.atol">atol</a> : real,
    <a href="#fld-options.atolvec">atolVec</a> : RealVector.vector option,
    <a href="#fld-options.initialstep">initialStep</a> : real option,
    <a href="#fld-options.minstep">minStep</a> : real,
    <a href="#fld-options.maxstep">maxStep</a> : real option,
    <a href="#fld-options.maxorder">maxOrder</a> : int option,
    <a href="#fld-options.stiffcheck">stiffCheck</a> : bool,
    <a href="#fld-options.limits">limits</a> : DiffEqLimits.t option
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.method">method</a> : method,
    <a href="#fld-solution.t0">t0</a> : real,
    <a href="#fld-solution.tend">tEnd</a> : real,
    <a href="#fld-solution.ts">ts</a> : RealVector.vector,
    <a href="#fld-solution.ys">ys</a> : RealVector.vector vector,
    <a href="#fld-solution.eval">eval</a> : real -&gt; RealVector.vector,
    <a href="#fld-solution.events">events</a> : event_hit vector,
    <a href="#fld-solution.stats">stats</a> : stats
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-methodname">methodName</a> : method -&gt; string
  val <a href="#val-statusname">statusName</a> : status -&gt; string
  val <a href="#val-solve">solve</a> : options -&gt; {
    <a href="#fld-solve.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-solve.t0">t0</a> : real,
    <a href="#fld-solve.t1">t1</a> : real,
    <a href="#fld-solve.y0">y0</a> : RealVector.vector,
    <a href="#fld-solve.jacobian">jacobian</a> : jacobian,
    <a href="#fld-solve.mass">mass</a> : mass_matrix,
    <a href="#fld-solve.events">events</a> : event_spec list
  } -&gt; solution
  val <a href="#val-solvehamiltonian">solveHamiltonian</a> : {
    <a href="#fld-solvehamiltonian.dq">dq</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-solvehamiltonian.dp">dp</a> : RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-solvehamiltonian.t0">t0</a> : real,
    <a href="#fld-solvehamiltonian.t1">t1</a> : real,
    <a href="#fld-solvehamiltonian.q0">q0</a> : RealVector.vector,
    <a href="#fld-solvehamiltonian.p0">p0</a> : RealVector.vector,
    <a href="#fld-solvehamiltonian.step">step</a> : real,
    <a href="#fld-solvehamiltonian.method">method</a> : method,
    <a href="#fld-solvehamiltonian.limits">limits</a> : DiffEqLimits.t option
  } -&gt; solution
end
</pre>

## Method, Jacobian, mass-matrix, and event types

### <a name="type-method"></a>`method`

```sml
datatype method =
    RK23
  | RK45
  | DOP853
  | Adams
  | Bdf
  | RadauIIA5
  | StormerVerlet
  | Yoshida4
  | ImplicitMidpoint
```

Time-integration algorithm for initial-value problems.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rk23"></a>`RK23` |  | Bogacki-Shampine 3(2) explicit Runge-Kutta with cubic Hermite dense output. |
| <a name="con-rk45"></a>`RK45` |  | Dormand-Prince 5(4) FSAL explicit Runge-Kutta with 4th-order dense output. |
| <a name="con-dop853"></a>`DOP853` |  | Hairer-Norsett-Wanner 12-stage 8(5,3) explicit RK with 7th-order dense output and stiffness check. |
| <a name="con-adams"></a>`Adams` |  | Variable-order (1-12) variable-step Adams-Bashforth-Moulton predictor-corrector. |
| <a name="con-bdf"></a>`Bdf` |  | Variable-order (1-5) stiff BDF with Jacobian reuse and pluggable linear solvers. |
| <a name="con-radauiia5"></a>`RadauIIA5` |  | Hairer-Wanner 3-stage 5th-order L-stable implicit Radau IIA with complex-block Newton. |
| <a name="con-stormerverlet"></a>`StormerVerlet` |  | Second-order symplectic leapfrog integrator for canonical `(q, p)` coordinates. |
| <a name="con-yoshida4"></a>`Yoshida4` |  | Fourth-order Ruth-Forest-Yoshida symplectic integrator for canonical `(q, p)` coordinates. |
| <a name="con-implicitmidpoint"></a>`ImplicitMidpoint` |  | Second-order A-stable symplectic implicit midpoint Gauss-Legendre integrator. |

### <a name="type-jacobian"></a>`jacobian`

```sml
datatype jacobian =
    FiniteDiffDense
  | FiniteDiffBanded of {ml : int, mu : int}
  | FiniteDiffSparse of SparseMat.bool_t
  | AnalyticDense of real * RealVector.vector -> Tensor.f64
  | AnalyticBanded of {ml : int, mu : int, eval : real * RealVector.vector -> Tensor.f64}
  | AnalyticSparse of real * RealVector.vector -> SparseMat.f64
  | MatrixFreeJvp of {
      jvp : real * RealVector.vector * RealVector.vector -> RealVector.vector,
      precond : (real * RealVector.vector * real -> RealVector.vector -> RealVector.vector) option
    }
```

Structure and evaluation strategy for the RHS Jacobian `df/dy`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finitediffdense"></a>`FiniteDiffDense` |  | Dense column finite-difference Jacobian. |
| <a name="con-finitediffbanded"></a>`FiniteDiffBanded` | `{ml : int, mu : int}` | Curtis-Powell-Reid banded FD Jacobian with bandwidths `(ml, mu)`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-finitediffbanded.ml"></a>`ml` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-finitediffbanded.mu"></a>`mu` | `int` |  |
| <a name="con-finitediffsparse"></a>`FiniteDiffSparse` | `SparseMat.bool_t` | Graph-colored sparse FD Jacobian over boolean sparsity pattern. |
| <a name="con-analyticdense"></a>`AnalyticDense` | `real * RealVector.vector -> Tensor.f64` | User-supplied dense `[n, n]` Jacobian callback. |
| <a name="con-analyticbanded"></a>`AnalyticBanded` | `{ml : int, mu : int, eval : real * RealVector.vector -> Tensor.f64}` | User-supplied banded `[ml + mu + 1, n]` Jacobian callback. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-analyticbanded.ml"></a>`ml` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-analyticbanded.mu"></a>`mu` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-analyticbanded.eval"></a>`eval` | `real * RealVector.vector -> Tensor.f64` |  |
| <a name="con-analyticsparse"></a>`AnalyticSparse` | `real * RealVector.vector -> SparseMat.f64` | User-supplied sparse `n x n` Jacobian callback. |
| <a name="con-matrixfreejvp"></a>`MatrixFreeJvp` | `{ jvp : real * RealVector.vector * RealVector.vector -> RealVector.vector, precond : (real * RealVector.vector * real -> RealVector.vector -> RealVector.vector) option }` | Matrix-free directional derivative `J(t, y) v` solved via `SparseKrylov.gmres`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-matrixfreejvp.jvp"></a>`jvp` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-matrixfreejvp.precond"></a>`precond` | `(real * RealVector.vector * real -> RealVector.vector -> RealVector.vector) option` |  |

### <a name="type-mass_matrix"></a>`mass_matrix`

```sml
datatype mass_matrix =
    MassIdentity
  | MassConstantDense of Tensor.f64
  | MassConstantSparse of SparseMat.f64
  | MassStateDense of real * RealVector.vector -> Tensor.f64
  | MassStateSparse of real * RealVector.vector -> SparseMat.f64
```

Mass matrix `M(t, y)` in `M(t, y) y' = f(t, y)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-massidentity"></a>`MassIdentity` |  | Standard explicit form `y' = f(t, y)`. |
| <a name="con-massconstantdense"></a>`MassConstantDense` | `Tensor.f64` | Constant dense `[n, n]` mass matrix `M`. |
| <a name="con-massconstantsparse"></a>`MassConstantSparse` | `SparseMat.f64` | Constant sparse `n x n` mass matrix `M`. |
| <a name="con-massstatedense"></a>`MassStateDense` | `real * RealVector.vector -> Tensor.f64` | State-dependent dense `[n, n]` mass matrix `M(t, y)`. |
| <a name="con-massstatesparse"></a>`MassStateSparse` | `real * RealVector.vector -> SparseMat.f64` | State-dependent sparse `n x n` mass matrix `M(t, y)`. |

### <a name="type-event_direction"></a>`event_direction`

```sml
datatype event_direction =
    Rising
  | Falling
  | Both
```

Zero-crossing direction filter for root/event detection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-rising"></a>`Rising` |  | Trigger only when event function crosses from negative to positive. |
| <a name="con-falling"></a>`Falling` |  | Trigger only when event function crosses from positive to negative. |
| <a name="con-both"></a>`Both` |  | Trigger on zero crossings in either direction. |

### <a name="type-event_spec"></a>`event_spec`

```sml
type event_spec = {
  name : string,
  g : real * RealVector.vector -> real,
  direction : event_direction,
  terminal : bool
}
```

Named root/event specification monitored continuously along the trajectory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-event_spec.name"></a>`name` | `string` |  |
| <a name="fld-event_spec.g"></a>`g` | `real * RealVector.vector -> real` |  |
| <a name="fld-event_spec.direction"></a>`direction` | `event_direction` |  |
| <a name="fld-event_spec.terminal"></a>`terminal` | `bool` |  |

### <a name="type-event_hit"></a>`event_hit`

```sml
type event_hit = {
  name : string,
  index : int,
  t : real,
  y : RealVector.vector
}
```

Localized root/event occurrence along the integrated trajectory.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-event_hit.name"></a>`name` | `string` |  |
| <a name="fld-event_hit.index"></a>`index` | `int` |  |
| <a name="fld-event_hit.t"></a>`t` | `real` |  |
| <a name="fld-event_hit.y"></a>`y` | `RealVector.vector` |  |

### <a name="type-status"></a>`status`

```sml
datatype status =
    Completed
  | TerminatedByEvent of string
  | StepLimitReached
  | StepUnderflow
  | ConvergenceFailed
  | StiffnessDetected
```

Termination status of an IVP integration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-completed"></a>`Completed` |  | Integration reached `t1` within tolerances. |
| <a name="con-terminatedbyevent"></a>`TerminatedByEvent` | `string` | Integration halted cleanly at a terminal event of the given name. |
| <a name="con-steplimitreached"></a>`StepLimitReached` |  | Step budget was exhausted before reaching `t1`. |
| <a name="con-stepunderflow"></a>`StepUnderflow` |  | Adaptive step size dropped below `minStep`. |
| <a name="con-convergencefailed"></a>`ConvergenceFailed` |  | Implicit Newton or functional corrector failed to converge. |
| <a name="con-stiffnessdetected"></a>`StiffnessDetected` |  | Explicit stiffness detector ([`DOP853`](#con-dop853)) flagged stiffness when `stiffCheck = true`. |

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  stepsAccepted : int,
  stepsRejected : int,
  rhsEvals : int,
  jacEvals : int,
  luDecomps : int,
  linearSolves : int
}
```

Execution counters recorded during an IVP solve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.stepsaccepted"></a>`stepsAccepted` | `int` |  |
| <a name="fld-stats.stepsrejected"></a>`stepsRejected` | `int` |  |
| <a name="fld-stats.rhsevals"></a>`rhsEvals` | `int` |  |
| <a name="fld-stats.jacevals"></a>`jacEvals` | `int` |  |
| <a name="fld-stats.ludecomps"></a>`luDecomps` | `int` |  |
| <a name="fld-stats.linearsolves"></a>`linearSolves` | `int` |  |

### <a name="type-options"></a>`options`

```sml
type options = {
  method : method,
  rtol : real,
  atol : real,
  atolVec : RealVector.vector option,
  initialStep : real option,
  minStep : real,
  maxStep : real option,
  maxOrder : int option,
  stiffCheck : bool,
  limits : DiffEqLimits.t option
}
```

Configuration options for [`solve`](#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `method` |  |
| <a name="fld-options.rtol"></a>`rtol` | `real` |  |
| <a name="fld-options.atol"></a>`atol` | `real` |  |
| <a name="fld-options.atolvec"></a>`atolVec` | `RealVector.vector option` |  |
| <a name="fld-options.initialstep"></a>`initialStep` | `real option` |  |
| <a name="fld-options.minstep"></a>`minStep` | `real` |  |
| <a name="fld-options.maxstep"></a>`maxStep` | `real option` |  |
| <a name="fld-options.maxorder"></a>`maxOrder` | `int option` |  |
| <a name="fld-options.stiffcheck"></a>`stiffCheck` | `bool` |  |
| <a name="fld-options.limits"></a>`limits` | `DiffEqLimits.t option` |  |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  method : method,
  t0 : real,
  tEnd : real,
  ts : RealVector.vector,
  ys : RealVector.vector vector,
  eval : real -> RealVector.vector,
  events : event_hit vector,
  stats : stats
}
```

Immutable trajectory, C1 dense-output interpolant, events, and counters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` |  |
| <a name="fld-solution.method"></a>`method` | `method` |  |
| <a name="fld-solution.t0"></a>`t0` | `real` |  |
| <a name="fld-solution.tend"></a>`tEnd` | `real` |  |
| <a name="fld-solution.ts"></a>`ts` | `RealVector.vector` |  |
| <a name="fld-solution.ys"></a>`ys` | `RealVector.vector vector` |  |
| <a name="fld-solution.eval"></a>`eval` | `real -> RealVector.vector` |  |
| <a name="fld-solution.events"></a>`events` | `event_hit vector` |  |
| <a name="fld-solution.stats"></a>`stats` | `stats` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default IVP options ([`RK45`](#con-rk45), `rtol = 1e-6`, `atol = 1e-9`, `minStep = 1e-14`, `stiffCheck = false`).

### <a name="val-methodname"></a>`methodName`

```sml
val methodName : method -> string
```

`methodName m` returns the canonical human-readable name of solver method `m`.

### <a name="val-statusname"></a>`statusName`

```sml
val statusName : status -> string
```

`statusName s` returns the canonical human-readable name of termination status `s`.

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> {
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  jacobian : jacobian,
  mass : mass_matrix,
  events : event_spec list
} -> solution
```

`solve opts prob` integrates `M(t, y) y' = rhs (t, y)` from `t0` to `t1` starting at `y0`.

Returns discrete accepted states, a continuous C1 dense-output interpolant
`eval`, Brent-localized `events`, and diagnostic [`stats`](#type-stats).

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on invalid options, mismatched dimensions,
non-finite inputs, singular Jacobians, or violated [`DiffEqLimits.t`](../sig/DIFFEQ_LIMITS.md#type-t) bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-solve.t0"></a>`t0` | `real` |  |
| <a name="fld-solve.t1"></a>`t1` | `real` |  |
| <a name="fld-solve.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-solve.jacobian"></a>`jacobian` | `jacobian` |  |
| <a name="fld-solve.mass"></a>`mass` | `mass_matrix` |  |
| <a name="fld-solve.events"></a>`events` | `event_spec list` |  |

### <a name="val-solvehamiltonian"></a>`solveHamiltonian`

```sml
val solveHamiltonian : {
  dq : RealVector.vector -> RealVector.vector,
  dp : RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  q0 : RealVector.vector,
  p0 : RealVector.vector,
  step : real,
  method : method,
  limits : DiffEqLimits.t option
} -> solution
```

`solveHamiltonian spec` integrates separable Hamiltonian dynamics `q' = dq p`, `p' = dp q` symplectically.

Supports [`StormerVerlet`](#con-stormerverlet) (2nd order) and [`Yoshida4`](#con-yoshida4) (4th order) with fixed
step size `step` and cubic Hermite C1 dense output.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) if [`method`](#type-method) is not symplectic, dimensions
mismatch, `step <= 0.0`, or resource limits are exceeded.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvehamiltonian.dq"></a>`dq` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-solvehamiltonian.dp"></a>`dp` | `RealVector.vector -> RealVector.vector` |  |
| <a name="fld-solvehamiltonian.t0"></a>`t0` | `real` |  |
| <a name="fld-solvehamiltonian.t1"></a>`t1` | `real` |  |
| <a name="fld-solvehamiltonian.q0"></a>`q0` | `RealVector.vector` |  |
| <a name="fld-solvehamiltonian.p0"></a>`p0` | `RealVector.vector` |  |
| <a name="fld-solvehamiltonian.step"></a>`step` | `real` |  |
| <a name="fld-solvehamiltonian.method"></a>`method` | `method` |  |
| <a name="fld-solvehamiltonian.limits"></a>`limits` | `DiffEqLimits.t option` |  |

---

<sub>Generated by runedoc from lib/math/diffeq/ivp\_sig.sml; do not edit.</sub>
