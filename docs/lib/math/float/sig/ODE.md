# signature ODE

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **ODE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 6 of 6 entries documented |
| Tests | not listed |
| Source | [lib/math/float/ode\_sig.sml](../../../../../lib/math/float/ode_sig.sml) |

## Synopsis

```sml
signature ODE
structure Ode :> ODE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Ode`](../str/Ode.md) |  | [lib/math/float/ode.sml](../../../../../lib/math/float/ode.sml) |

Adaptive initial-value ODE solvers over unboxed [`RealVector.vector`](../../../basis/sig/MONO_VECTOR.md#type-vector):
FSAL Dormand-Prince RK45 with 4th-order dense output and stiff Rosenbrock23.

Zero-tensor lightweight ODE solver in `lib/math/float`; stiff BDF/Radau IIA,
DAE, BVP, and Sturm-Liouville solvers live in `lib/math/diffeq`.

**Equivalents** NAG Mark 31.1 `D02` (`d02pe`, `d02pv`); SciPy
`scipy.integrate.solve_ivp` (`RK45`, `ode23s`); MATLAB `ode45`, `ode23s`.

## Interface

<pre>
signature ODE =
sig
  datatype <a href="#type-method">method</a> =
      <a href="#con-dormandprince45">DormandPrince45</a>
    | <a href="#con-rosenbrock23stiff">Rosenbrock23Stiff</a>
  datatype <a href="#type-status">status</a> =
      <a href="#con-completed">Completed</a>
    | <a href="#con-steplimitreached">StepLimitReached</a>
    | <a href="#con-stepunderflow">StepUnderflow</a>
    | <a href="#con-stiffornonfinite">StiffOrNonFinite</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.rtol">rtol</a> : real,
    <a href="#fld-options.atol">atol</a> : real,
    <a href="#fld-options.minstep">minStep</a> : real,
    <a href="#fld-options.maxstep">maxStep</a> : real option,
    <a href="#fld-options.initialstep">initialStep</a> : real option,
    <a href="#fld-options.maxsteps">maxSteps</a> : int
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.stepstaken">stepsTaken</a> : int,
    <a href="#fld-solution.ts">ts</a> : RealVector.vector,
    <a href="#fld-solution.ys">ys</a> : RealVector.vector vector,
    <a href="#fld-solution.eval">eval</a> : real -&gt; RealVector.vector
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-solveivp">solveIvp</a> : options -&gt; {
    <a href="#fld-solveivp.rhs">rhs</a> : real * RealVector.vector -&gt; RealVector.vector,
    <a href="#fld-solveivp.t0">t0</a> : real,
    <a href="#fld-solveivp.t1">t1</a> : real,
    <a href="#fld-solveivp.y0">y0</a> : RealVector.vector
  } -&gt; solution
end
</pre>

### <a name="type-method"></a>`method`

```sml
datatype method =
    DormandPrince45
  | Rosenbrock23Stiff
```

Time-integration scheme for initial-value problems.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dormandprince45"></a>`DormandPrince45` |  | Explicit 7-stage FSAL Dormand-Prince 5(4) Runge-Kutta method with Shampine 4th-order dense output. |
| <a name="con-rosenbrock23stiff"></a>`Rosenbrock23Stiff` |  | Linearly implicit Shampine-Reichelt 2(3) Rosenbrock-W solver (`ode23s`) for stiff systems. |

### <a name="type-status"></a>`status`

```sml
datatype status =
    Completed
  | StepLimitReached
  | StepUnderflow
  | StiffOrNonFinite
```

Termination status of an initial-value integration.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-completed"></a>`Completed` |  | Integration reached `t1` within tolerances. |
| <a name="con-steplimitreached"></a>`StepLimitReached` |  | Integration stopped after taking `maxSteps` accepted steps. |
| <a name="con-stepunderflow"></a>`StepUnderflow` |  | Step size shrank below `minStep` while meeting error tolerances. |
| <a name="con-stiffornonfinite"></a>`StiffOrNonFinite` |  | Derivative, state, or Jacobian became non-finite or singular. |

### <a name="type-options"></a>`options`

```sml
type options = {
  method : method,
  rtol : real,
  atol : real,
  minStep : real,
  maxStep : real option,
  initialStep : real option,
  maxSteps : int
}
```

Adaptive solver configuration controlling method, tolerances, and step bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `method` |  |
| <a name="fld-options.rtol"></a>`rtol` | `real` |  |
| <a name="fld-options.atol"></a>`atol` | `real` |  |
| <a name="fld-options.minstep"></a>`minStep` | `real` |  |
| <a name="fld-options.maxstep"></a>`maxStep` | `real option` |  |
| <a name="fld-options.initialstep"></a>`initialStep` | `real option` |  |
| <a name="fld-options.maxsteps"></a>`maxSteps` | `int` |  |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  stepsTaken : int,
  ts : RealVector.vector,
  ys : RealVector.vector vector,
  eval : real -> RealVector.vector
}
```

Integration trajectory and continuous dense-output interpolant over [`RealVector.vector`](../../../basis/sig/MONO_VECTOR.md#type-vector).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` |  |
| <a name="fld-solution.stepstaken"></a>`stepsTaken` | `int` |  |
| <a name="fld-solution.ts"></a>`ts` | `RealVector.vector` |  |
| <a name="fld-solution.ys"></a>`ys` | `RealVector.vector vector` |  |
| <a name="fld-solution.eval"></a>`eval` | `real -> RealVector.vector` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default solver options ([`DormandPrince45`](#con-dormandprince45), `rtol = 1e-6`, `atol = 1e-9`, `minStep = 1e-12`, `maxSteps = 100000`).

### <a name="val-solveivp"></a>`solveIvp`

```sml
val solveIvp : options -> {
  rhs : real * RealVector.vector -> RealVector.vector,
  t0 : real,
  t1 : real,
  y0 : RealVector.vector
} -> solution
```

`solveIvp opts prob` integrates `y'(t) = rhs (t, y)` from `t0` to `t1` starting at `y0` under `opts`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`MathError.Domain`](../../algebra/sig/MATH_ERROR.md#con-domain) if tolerances, step bounds, or initial state are invalid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solveivp.rhs"></a>`rhs` | `real * RealVector.vector -> RealVector.vector` |  |
| <a name="fld-solveivp.t0"></a>`t0` | `real` |  |
| <a name="fld-solveivp.t1"></a>`t1` | `real` |  |
| <a name="fld-solveivp.y0"></a>`y0` | `RealVector.vector` |  |

---

<sub>Generated by runedoc from lib/math/float/ode\_sig.sml; do not edit.</sub>
