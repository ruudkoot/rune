# signature DAE

[Differential and Integral Equations](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **DAE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/math/diffeq/dae\_sig.sml](../../../../../lib/math/diffeq/dae_sig.sml) |

## Synopsis

```sml
signature DAE
structure Dae :> DAE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Dae`](../str/Dae.md) | Differential-algebraic equation (DAE) solvers: Petzold DASSL / SUNDIALS IDA variable-order (1-5) BDF, Brown-Hindmarsh-Petzold consistent initial- condition Newton projection, and Hairer-Wanner RadauIIA5 for index-1/2/3 implicit and singular mass-matrix DAEs. | [lib/math/diffeq/dae.sml](../../../../../lib/math/diffeq/dae.sml) |

Differential-algebraic equation (DAE) solvers: Petzold DASSL / SUNDIALS IDA
variable-order (1-5) BDF, consistent initial-condition Newton projection,
and RadauIIA5 index-1/2/3 integration.

**Equivalents** NAG Mark 31.1 `D02` (`d02mv`, `d02nb`, `d02nc`, `d02ne`);
Petzold `DASSL`; SUNDIALS `IDA`; Hairer-Wanner `RADAU5`.

## Contents

[Method, variable classification, and Jacobian types](#method-variable-classification-and-jacobian-types)

## Interface

<pre>
signature DAE =
sig
  datatype <a href="#type-method">method</a> =
      <a href="#con-bdfdassl">BdfDassl</a>
    | <a href="#con-radauiia5">RadauIIA5</a>
  datatype <a href="#type-var_kind">var_kind</a> =
      <a href="#con-differential">Differential</a>
    | <a href="#con-algebraic">Algebraic</a>
    | <a href="#con-index2">Index2</a>
    | <a href="#con-index3">Index3</a>
  datatype <a href="#type-jacobian">jacobian</a> =
      <a href="#con-daefinitediffdense">DaeFiniteDiffDense</a>
    | <a href="#con-daefinitediffbanded">DaeFiniteDiffBanded</a> of {<a href="#fld-daefinitediffbanded.ml">ml</a> : int, <a href="#fld-daefinitediffbanded.mu">mu</a> : int}
    | <a href="#con-daefinitediffsparse">DaeFiniteDiffSparse</a> of SparseMat.bool_t
    | <a href="#con-daeanalyticdense">DaeAnalyticDense</a> of real * RealVector.vector * RealVector.vector * real -&gt; Tensor.f64
    | <a href="#con-daeanalyticsparse">DaeAnalyticSparse</a> of real * RealVector.vector * RealVector.vector * real -&gt; SparseMat.f64
  type <a href="#type-ic_result">ic_result</a> = {
    <a href="#fld-ic_result.y0">y0</a> : RealVector.vector,
    <a href="#fld-ic_result.yp0">yp0</a> : RealVector.vector,
    <a href="#fld-ic_result.residualnorm">residualNorm</a> : real,
    <a href="#fld-ic_result.iterations">iterations</a> : int,
    <a href="#fld-ic_result.converged">converged</a> : bool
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
    <a href="#fld-options.excludealgebraic">excludeAlgebraic</a> : bool,
    <a href="#fld-options.computeconsistentic">computeConsistentIC</a> : bool,
    <a href="#fld-options.limits">limits</a> : DiffEqLimits.t option
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : Ivp.status,
    <a href="#fld-solution.method">method</a> : method,
    <a href="#fld-solution.t0">t0</a> : real,
    <a href="#fld-solution.tend">tEnd</a> : real,
    <a href="#fld-solution.ts">ts</a> : RealVector.vector,
    <a href="#fld-solution.ys">ys</a> : RealVector.vector vector,
    <a href="#fld-solution.yps">yps</a> : RealVector.vector vector,
    <a href="#fld-solution.eval">eval</a> : real -&gt; RealVector.vector,
    <a href="#fld-solution.evalderiv">evalDeriv</a> : real -&gt; RealVector.vector,
    <a href="#fld-solution.events">events</a> : Ivp.event_hit vector,
    <a href="#fld-solution.stats">stats</a> : Ivp.stats
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-methodname">methodName</a> : method -&gt; string
  val <a href="#val-solveconsistentic">solveConsistentIC</a> : {
    <a href="#fld-solveconsistentic.residual">residual</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-solveconsistentic.t0">t0</a> : real,
    <a href="#fld-solveconsistentic.y0">y0</a> : RealVector.vector,
    <a href="#fld-solveconsistentic.yp0">yp0</a> : RealVector.vector,
    <a href="#fld-solveconsistentic.varkinds">varKinds</a> : var_kind vector,
    <a href="#fld-solveconsistentic.jacobian">jacobian</a> : jacobian,
    <a href="#fld-solveconsistentic.tol">tol</a> : real,
    <a href="#fld-solveconsistentic.limits">limits</a> : DiffEqLimits.t option
  } -&gt; ic_result
  val <a href="#val-solve">solve</a> : options -&gt; {
    <a href="#fld-solve.residual">residual</a> : real * RealVector.vector * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-solve.t0">t0</a> : real,
    <a href="#fld-solve.t1">t1</a> : real,
    <a href="#fld-solve.y0">y0</a> : RealVector.vector,
    <a href="#fld-solve.yp0">yp0</a> : RealVector.vector,
    <a href="#fld-solve.varkinds">varKinds</a> : var_kind vector option,
    <a href="#fld-solve.jacobian">jacobian</a> : jacobian,
    <a href="#fld-solve.events">events</a> : Ivp.event_spec list
  } -&gt; solution
  val <a href="#val-solvemassmatrix">solveMassMatrix</a> : options -&gt; {
    <a href="#fld-solvemassmatrix.mass">mass</a> : Tensor.f64,
    <a href="#fld-solvemassmatrix.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-solvemassmatrix.t0">t0</a> : real,
    <a href="#fld-solvemassmatrix.t1">t1</a> : real,
    <a href="#fld-solvemassmatrix.y0">y0</a> : RealVector.vector,
    <a href="#fld-solvemassmatrix.varkinds">varKinds</a> : var_kind vector option,
    <a href="#fld-solvemassmatrix.jacobian">jacobian</a> : Ivp.jacobian,
    <a href="#fld-solvemassmatrix.events">events</a> : Ivp.event_spec list
  } -&gt; solution
end
</pre>

## Method, variable classification, and Jacobian types

### <a name="type-method"></a>`method`

```sml
datatype method =
    BdfDassl
  | RadauIIA5
```

Integration algorithm for implicit and singular mass-matrix DAEs.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bdfdassl"></a>`BdfDassl` |  | Petzold DASSL / SUNDIALS IDA variable-order (1-5) variable-step BDF. |
| <a name="con-radauiia5"></a>`RadauIIA5` |  | Hairer-Wanner 3-stage 5th-order L-stable Radau IIA with index-k error scaling. |

### <a name="type-var_kind"></a>`var_kind`

```sml
datatype var_kind =
    Differential
  | Algebraic
  | Index2
  | Index3
```

Index classification of each state component for error control and IC projection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-differential"></a>`Differential` |  | Standard differential variable (`y'` appears explicitly; error scaling `1`). |
| <a name="con-algebraic"></a>`Algebraic` |  | Index-1 algebraic constraint variable (`y'` absent; optionally excluded from error norm). |
| <a name="con-index2"></a>`Index2` |  | Index-2 constraint variable (scaled by `h` in Radau IIA error estimation). |
| <a name="con-index3"></a>`Index3` |  | Index-3 constraint variable (scaled by `h^2` in Radau IIA error estimation). |

### <a name="type-jacobian"></a>`jacobian`

```sml
datatype jacobian =
    DaeFiniteDiffDense
  | DaeFiniteDiffBanded of {ml : int, mu : int}
  | DaeFiniteDiffSparse of SparseMat.bool_t
  | DaeAnalyticDense of real * RealVector.vector * RealVector.vector * real -> Tensor.f64
  | DaeAnalyticSparse of real * RealVector.vector * RealVector.vector * real -> SparseMat.f64
```

Jacobian pencil `G = dF/dy + cj * dF/dy'` for implicit DAEs `F(t, y, y') = 0`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-daefinitediffdense"></a>`DaeFiniteDiffDense` |  | Dense finite-difference Jacobian pencil. |
| <a name="con-daefinitediffbanded"></a>`DaeFiniteDiffBanded` | `{ml : int, mu : int}` | Curtis-Powell-Reid banded FD Jacobian pencil. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-daefinitediffbanded.ml"></a>`ml` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-daefinitediffbanded.mu"></a>`mu` | `int` |  |
| <a name="con-daefinitediffsparse"></a>`DaeFiniteDiffSparse` | `SparseMat.bool_t` | Graph-colored sparse FD Jacobian pencil. |
| <a name="con-daeanalyticdense"></a>`DaeAnalyticDense` | `real * RealVector.vector * RealVector.vector * real -> Tensor.f64` | User-supplied dense `[n, n]` pencil `(t, y, yp, cj) -> dF/dy + cj * dF/dy'`. |
| <a name="con-daeanalyticsparse"></a>`DaeAnalyticSparse` | `real * RealVector.vector * RealVector.vector * real -> SparseMat.f64` | User-supplied sparse `n x n` pencil `(t, y, yp, cj) -> dF/dy + cj * dF/dy'`. |

### <a name="type-ic_result"></a>`ic_result`

```sml
type ic_result = {
  y0 : RealVector.vector,
  yp0 : RealVector.vector,
  residualNorm : real,
  iterations : int,
  converged : bool
}
```

Result of Brown-Hindmarsh-Petzold consistent initial-condition projection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ic_result.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-ic_result.yp0"></a>`yp0` | `RealVector.vector` |  |
| <a name="fld-ic_result.residualnorm"></a>`residualNorm` | `real` |  |
| <a name="fld-ic_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-ic_result.converged"></a>`converged` | `bool` |  |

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
  excludeAlgebraic : bool,
  computeConsistentIC : bool,
  limits : DiffEqLimits.t option
}
```

Configuration options for DAE integration.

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
| <a name="fld-options.excludealgebraic"></a>`excludeAlgebraic` | `bool` |  |
| <a name="fld-options.computeconsistentic"></a>`computeConsistentIC` | `bool` |  |
| <a name="fld-options.limits"></a>`limits` | `DiffEqLimits.t option` |  |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : Ivp.status,
  method : method,
  t0 : real,
  tEnd : real,
  ts : RealVector.vector,
  ys : RealVector.vector vector,
  yps : RealVector.vector vector,
  eval : real -> RealVector.vector,
  evalDeriv : real -> RealVector.vector,
  events : Ivp.event_hit vector,
  stats : Ivp.stats
}
```

Immutable DAE trajectory, C1 dense-output state and derivative interpolants, and stats.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `Ivp.status` |  |
| <a name="fld-solution.method"></a>`method` | `method` |  |
| <a name="fld-solution.t0"></a>`t0` | `real` |  |
| <a name="fld-solution.tend"></a>`tEnd` | `real` |  |
| <a name="fld-solution.ts"></a>`ts` | `RealVector.vector` |  |
| <a name="fld-solution.ys"></a>`ys` | `RealVector.vector vector` |  |
| <a name="fld-solution.yps"></a>`yps` | `RealVector.vector vector` |  |
| <a name="fld-solution.eval"></a>`eval` | `real -> RealVector.vector` |  |
| <a name="fld-solution.evalderiv"></a>`evalDeriv` | `real -> RealVector.vector` |  |
| <a name="fld-solution.events"></a>`events` | `Ivp.event_hit vector` |  |
| <a name="fld-solution.stats"></a>`stats` | `Ivp.stats` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default DAE options ([`BdfDassl`](#con-bdfdassl), `rtol = 1e-6`, `atol = 1e-9`, `excludeAlgebraic = true`, `computeConsistentIC = true`).

### <a name="val-methodname"></a>`methodName`

```sml
val methodName : method -> string
```

`methodName m` returns the canonical human-readable name of DAE method `m`.

### <a name="val-solveconsistentic"></a>`solveConsistentIC`

```sml
val solveConsistentIC : {
  residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  t0 : real,
  y0 : RealVector.vector,
  yp0 : RealVector.vector,
  varKinds : var_kind vector,
  jacobian : jacobian,
  tol : real,
  limits : DiffEqLimits.t option
} -> ic_result
```

`solveConsistentIC spec` projects `(y0, yp0)` onto the consistent manifold `F(t0, y0, yp0) = 0`.

Holds [`Differential`](#con-differential) components of `y0` fixed while solving for their
derivatives `yp0` together with algebraic ([`Algebraic`](#con-algebraic), [`Index2`](#con-index2),
[`Index3`](#con-index3)) state components via damped Newton iteration.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on dimension mismatch, non-finite values,
singular Jacobian, or resource limit violation.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solveconsistentic.residual"></a>`residual` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-solveconsistentic.t0"></a>`t0` | `real` |  |
| <a name="fld-solveconsistentic.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-solveconsistentic.yp0"></a>`yp0` | `RealVector.vector` |  |
| <a name="fld-solveconsistentic.varkinds"></a>`varKinds` | `var_kind vector` |  |
| <a name="fld-solveconsistentic.jacobian"></a>`jacobian` | `jacobian` |  |
| <a name="fld-solveconsistentic.tol"></a>`tol` | `real` |  |
| <a name="fld-solveconsistentic.limits"></a>`limits` | `DiffEqLimits.t option` |  |

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> {
  residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  yp0 : RealVector.vector,
  varKinds : var_kind vector option,
  jacobian : jacobian,
  events : Ivp.event_spec list
} -> solution
```

`solve opts prob` integrates implicit DAE `F(t, y, y') = 0` from `t0` to `t1`.

Automatically projects initial conditions when `computeConsistentIC = true`
and supports dense output and Brent-localized event detection.

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on invalid configuration, inconsistent initial
state, singular Jacobian, non-finite evaluations, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve.residual"></a>`residual` | `real * RealVector.vector * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-solve.t0"></a>`t0` | `real` |  |
| <a name="fld-solve.t1"></a>`t1` | `real` |  |
| <a name="fld-solve.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-solve.yp0"></a>`yp0` | `RealVector.vector` |  |
| <a name="fld-solve.varkinds"></a>`varKinds` | `var_kind vector option` |  |
| <a name="fld-solve.jacobian"></a>`jacobian` | `jacobian` |  |
| <a name="fld-solve.events"></a>`events` | `Ivp.event_spec list` |  |

### <a name="val-solvemassmatrix"></a>`solveMassMatrix`

```sml
val solveMassMatrix : options -> {
  mass : Tensor.f64,
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector,
  varKinds : var_kind vector option,
  jacobian : Ivp.jacobian,
  events : Ivp.event_spec list
} -> solution
```

`solveMassMatrix opts prob` integrates singular mass-matrix DAE `M y' = f(t, y)` of index 1, 2, or 3.

Supports both [`RadauIIA5`](#con-radauiia5) (with Hairer-Wanner `h^(k-1)` error scaling on
[`Index2`](#con-index2) and [`Index3`](#con-index3) components) and [`BdfDassl`](#con-bdfdassl).

**Raises** [`DiffEqError.Error`](../sig/DIFFEQ_ERROR.md#exn-error) on dimension mismatch, invalid options,
non-finite inputs, singular iteration pencil, or exceeded limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvemassmatrix.mass"></a>`mass` | `Tensor.f64` |  |
| <a name="fld-solvemassmatrix.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-solvemassmatrix.t0"></a>`t0` | `real` |  |
| <a name="fld-solvemassmatrix.t1"></a>`t1` | `real` |  |
| <a name="fld-solvemassmatrix.y0"></a>`y0` | `RealVector.vector` |  |
| <a name="fld-solvemassmatrix.varkinds"></a>`varKinds` | `var_kind vector option` |  |
| <a name="fld-solvemassmatrix.jacobian"></a>`jacobian` | `Ivp.jacobian` |  |
| <a name="fld-solvemassmatrix.events"></a>`events` | `Ivp.event_spec list` |  |

---

<sub>Generated by runedoc from lib/math/diffeq/dae\_sig.sml; do not edit.</sub>
