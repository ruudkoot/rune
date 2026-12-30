# signature SPARSE_KRYLOV_REV

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **SPARSE_KRYLOV_REV**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 14 of 14 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_krylov\_rev\_sig.sml](../../../../lib/sparse/sparse_krylov_rev_sig.sml) |

## Synopsis

```sml
signature SPARSE_KRYLOV_REV
structure SparseKrylovRev :> SPARSE_KRYLOV_REV
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseKrylovRev`](../str/SparseKrylovRev.md) | Pure immutable step-state reverse-communication Krylov linear solvers matching NAG Mark 31.1 Chapter `F11` ([`Cg`](#con-cg), [`Symmlq`](#con-symmlq), [`Minres`](#con-minres), [`Rgmres`](#con-rgmres), [`Cgs`](#con-cgs), [`BiCgStabL`](#con-bicgstabl), and [`Tfqmr`](#con-tfqmr) across `F64`, `F32`, `C128`, and `C64`). | [lib/sparse/sparse\_krylov\_rev.sml](../../../../lib/sparse/sparse_krylov_rev.sml) |

Pure immutable step-state reverse-communication Krylov linear solvers
matching NAG Mark 31.1 Chapter `F11` (`f11bd`/`f11be`/`f11bf`,
`f11gd`/`f11ge`/`f11gf`, `f11br`/`f11bs`, `f11gr`/`f11gs`).

Provides resumable, mutation-free state machines for [`Cg`](#con-cg), [`Symmlq`](#con-symmlq),
[`Minres`](#con-minres), [`Rgmres`](#con-rgmres), [`Cgs`](#con-cgs), [`BiCgStabL`](#con-bicgstabl), and [`Tfqmr`](#con-tfqmr) across `F64`, `F32`,
`C128`, and `C64` with NAG monitoring and configurable termination norms.

**Equivalents** NAG Mark 31.1 `F11` (`f11bd`, `f11be`, `f11bf`, `f11gd`,
`f11ge`, `f11gf`); [`SparseKrylov`](../str/SparseKrylov.md).

## Interface

<pre>
signature SPARSE_KRYLOV_REV =
sig
  datatype <a href="#type-method">method</a> =
      <a href="#con-cg">Cg</a>
    | <a href="#con-symmlq">Symmlq</a>
    | <a href="#con-minres">Minres</a>
    | <a href="#con-rgmres">Rgmres</a>
    | <a href="#con-cgs">Cgs</a>
    | <a href="#con-bicgstabl">BiCgStabL</a>
    | <a href="#con-tfqmr">Tfqmr</a>
  datatype <a href="#type-norm_type">norm_type</a> =
      <a href="#con-norml1">NormL1</a>
    | <a href="#con-norml2">NormL2</a>
    | <a href="#con-normlinf">NormLInf</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.rtol">rtol</a> : real,
    <a href="#fld-options.atol">atol</a> : real,
    <a href="#fld-options.maxiter">maxIter</a> : int,
    <a href="#fld-options.restart">restart</a> : int,
    <a href="#fld-options.ell">ell</a> : int,
    <a href="#fld-options.useprecond">usePrecond</a> : bool,
    <a href="#fld-options.precondside">precondSide</a> : SparseKrylov.precond_side,
    <a href="#fld-options.normtype">normType</a> : norm_type,
    <a href="#fld-options.anorm">anorm</a> : real option,
    <a href="#fld-options.monitor">monitor</a> : bool
  }
  type 'a <a href="#type-state">state</a>
  datatype 'a <a href="#type-action">action</a> =
      <a href="#con-needmatvec">NeedMatVec</a> of {
        <a href="#fld-needmatvec.state">state</a> : 'a state,
        <a href="#fld-needmatvec.input">input</a> : 'a Tensor.t
      }
    | <a href="#con-needprecond">NeedPrecond</a> of {
        <a href="#fld-needprecond.state">state</a> : 'a state,
        <a href="#fld-needprecond.input">input</a> : 'a Tensor.t
      }
    | <a href="#con-monitor">Monitor</a> of {
        <a href="#fld-monitor.state">state</a> : 'a state,
        <a href="#fld-monitor.iteration">iteration</a> : int,
        <a href="#fld-monitor.solution">solution</a> : 'a Tensor.t,
        <a href="#fld-monitor.residualnorm">residualNorm</a> : real
      }
    | <a href="#con-done">Done</a> of 'a SparseKrylov.solve_result
  datatype 'a <a href="#type-response">response</a> =
      <a href="#con-matvecresult">MatVecResult</a> of 'a Tensor.t
    | <a href="#con-precondresult">PrecondResult</a> of 'a Tensor.t
    | <a href="#con-continue">Continue</a>
    | <a href="#con-stopnow">StopNow</a>
  val <a href="#val-defaultoptions">defaultOptions</a> : method -&gt; options
  val <a href="#val-init">init</a> : options -&gt; {<a href="#fld-init.b">b</a> : 'a Tensor.t, <a href="#fld-init.x0">x0</a> : 'a Tensor.t option} -&gt; 'a action
  val <a href="#val-step">step</a> : 'a state -&gt; 'a response -&gt; 'a action
  val <a href="#val-run">run</a> : options -&gt; {<a href="#fld-run.a">a</a> : 'a LinearOp.t, <a href="#fld-run.b">b</a> : 'a Tensor.t, <a href="#fld-run.x0">x0</a> : 'a Tensor.t option, <a href="#fld-run.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a SparseKrylov.solve_result
  val <a href="#val-currentiteration">currentIteration</a> : 'a state -&gt; int
  val <a href="#val-currentsolution">currentSolution</a> : 'a state -&gt; 'a Tensor.t
  val <a href="#val-currentresidualnorm">currentResidualNorm</a> : 'a state -&gt; real
  val <a href="#val-methodof">methodOf</a> : 'a state -&gt; method
end
</pre>

### <a name="type-method"></a>`method`

```sml
datatype method =
    Cg
  | Symmlq
  | Minres
  | Rgmres
  | Cgs
  | BiCgStabL
  | Tfqmr
```

Iterative Krylov algorithm selected for reverse-communication stepping.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-cg"></a>`Cg` |  | Preconditioned Conjugate Gradient for SPD / HPD systems (`f11gd`). |
| <a name="con-symmlq"></a>`Symmlq` |  | Preconditioned SYMMLQ for symmetric / Hermitian indefinite systems (`f11gd`). |
| <a name="con-minres"></a>`Minres` |  | Preconditioned MINRES for symmetric / Hermitian indefinite systems. |
| <a name="con-rgmres"></a>`Rgmres` |  | Restarted GMRES(`restart`) for general non-symmetric systems (`f11bd`). |
| <a name="con-cgs"></a>`Cgs` |  | Conjugate Gradient Squared for general non-symmetric systems (`f11bd`). |
| <a name="con-bicgstabl"></a>`BiCgStabL` |  | Sleijpen-Fokkema Bi-CGSTAB(`ell`) for general non-symmetric systems (`f11bd`). |
| <a name="con-tfqmr"></a>`Tfqmr` |  | Transpose-Free Quasi-Minimal Residual for general non-symmetric systems (`f11bd`). |

### <a name="type-norm_type"></a>`norm_type`

```sml
datatype norm_type =
    NormL1
  | NormL2
  | NormLInf
```

Termination norm selector matching NAG `F11` `inorm` choices.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-norml1"></a>`NormL1` |  | `l1` vector norm `\|\|r\|\|_1`. |
| <a name="con-norml2"></a>`NormL2` |  | Euclidean `l2` vector norm `\|\|r\|\|_2` (default). |
| <a name="con-normlinf"></a>`NormLInf` |  | Maximum `linf` vector norm `\|\|r\|\|_inf`. |

### <a name="type-options"></a>`options`

```sml
type options = {
  method : method,
  rtol : real,
  atol : real,
  maxIter : int,
  restart : int,
  ell : int,
  usePrecond : bool,
  precondSide : SparseKrylov.precond_side,
  normType : norm_type,
  anorm : real option,
  monitor : bool
}
```

Configuration record controlling reverse-communication Krylov stepping.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `method` | Krylov method ([`Cg`](#con-cg), [`Symmlq`](#con-symmlq), [`Minres`](#con-minres), [`Rgmres`](#con-rgmres), [`Cgs`](#con-cgs), [`BiCgStabL`](#con-bicgstabl), or [`Tfqmr`](#con-tfqmr)). |
| <a name="fld-options.rtol"></a>`rtol` | `real` | Relative residual tolerance `>= 0.0`. |
| <a name="fld-options.atol"></a>`atol` | `real` | Absolute residual tolerance `>= 0.0`. |
| <a name="fld-options.maxiter"></a>`maxIter` | `int` | Maximum iteration budget `>= 0`. |
| <a name="fld-options.restart"></a>`restart` | `int` | Restart Krylov dimension `>= 1` for [`Rgmres`](#con-rgmres). |
| <a name="fld-options.ell"></a>`ell` | `int` | Polynomial degree `>= 1` for [`BiCgStabL`](#con-bicgstabl). |
| <a name="fld-options.useprecond"></a>`usePrecond` | `bool` | If `true`, emit [`NeedPrecond`](#con-needprecond) actions for `M^-1`. |
| <a name="fld-options.precondside"></a>`precondSide` | `SparseKrylov.precond_side` | Preconditioning side (`Left`, `Right`, or `Split`). |
| <a name="fld-options.normtype"></a>`normType` | `norm_type` | Norm used for convergence testing ([`NormL1`](#con-norml1), [`NormL2`](#con-norml2), or [`NormLInf`](#con-normlinf)). |
| <a name="fld-options.anorm"></a>`anorm` | `real option` | Optional matrix norm `\|\|A\|\|` enabling NAG bound `\|\|r\|\| <= rtol * (\|\|b\|\| + \|\|A\|\| * \|\|x\|\|)`. |
| <a name="fld-options.monitor"></a>`monitor` | `bool` | If `true`, emit [`Monitor`](#con-monitor) action at each iteration (NAG `irevcm = 3`). |

### <a name="type-state"></a>`state`

```sml
type 'a state
```

Opaque immutable reverse-communication solver state with zero hidden mutable globals.

### <a name="type-action"></a>`action`

```sml
datatype 'a action =
    NeedMatVec of {
      state : 'a state,
      input : 'a Tensor.t
    }
  | NeedPrecond of {
      state : 'a state,
      input : 'a Tensor.t
    }
  | Monitor of {
      state : 'a state,
      iteration : int,
      solution : 'a Tensor.t,
      residualNorm : real
    }
  | Done of 'a SparseKrylov.solve_result
```

Action requested of the caller by [`init`](#val-init) and [`step`](#val-step) (maps to NAG `irevcm`).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-needmatvec"></a>`NeedMatVec` | `{ state : 'a state, input : 'a Tensor.t }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-needmatvec.state"></a>`state` | `'a state` | Next immutable state awaiting [`MatVecResult`](#con-matvecresult). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-needmatvec.input"></a>`input` | `'a Tensor.t` | Vector `u` for which the caller computes `v = A * u`. |
| <a name="con-needprecond"></a>`NeedPrecond` | `{ state : 'a state, input : 'a Tensor.t }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-needprecond.state"></a>`state` | `'a state` | Next immutable state awaiting [`PrecondResult`](#con-precondresult). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-needprecond.input"></a>`input` | `'a Tensor.t` | Vector `u` for which the caller computes `v = M^-1 * u`. |
| <a name="con-monitor"></a>`Monitor` | `{ state : 'a state, iteration : int, solution : 'a Tensor.t, residualNorm : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-monitor.state"></a>`state` | `'a state` | Next immutable state awaiting [`Continue`](#con-continue) or [`StopNow`](#con-stopnow). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-monitor.iteration"></a>`iteration` | `int` | Completed iteration count. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-monitor.solution"></a>`solution` | `'a Tensor.t` | Current approximate solution vector `x`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-monitor.residualnorm"></a>`residualNorm` | `real` | Current residual norm in the configured `normType`. |
| <a name="con-done"></a>`Done` | `'a SparseKrylov.solve_result` | Terminated result record (NAG `irevcm = 4`). |

### <a name="type-response"></a>`response`

```sml
datatype 'a response =
    MatVecResult of 'a Tensor.t
  | PrecondResult of 'a Tensor.t
  | Continue
  | StopNow
```

Caller response fulfilling the preceding `'a action`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-matvecresult"></a>`MatVecResult` | `'a Tensor.t` | Result `v = A * u` answering [`NeedMatVec`](#con-needmatvec). |
| <a name="con-precondresult"></a>`PrecondResult` | `'a Tensor.t` | Result `v = M^-1 * u` answering [`NeedPrecond`](#con-needprecond). |
| <a name="con-continue"></a>`Continue` |  | Resume stepping after [`Monitor`](#con-monitor). |
| <a name="con-stopnow"></a>`StopNow` |  | Stop cleanly at the current iterate after [`Monitor`](#con-monitor). |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : method -> options
```

`defaultOptions m` returns default reverse-communication options for method `m`.

Uses `rtol = 1e-8`, `atol = 0.0`, `maxIter = 1000`, `restart = 30`,
`ell = 2`, `usePrecond = false`, `Left`, [`NormL2`](#con-norml2), `anorm = NONE`, and
`monitor = false`.

### <a name="val-init"></a>`init`

```sml
val init : options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a action
```

`init opts {b, x0}` validates inputs and returns the first reverse-communication action.

Supports `F64`, `F32`, `C128`, and `C64` 1-D right-hand side vectors `b`
and optional initial guess `x0`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-init.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-init.x0"></a>`x0` | `'a Tensor.t option` |  |

### <a name="val-step"></a>`step`

```sml
val step : 'a state -> 'a response -> 'a action
```

`step st resp` advances immutable state `st` with caller response `resp` to the next action.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidOption`, `InvalidDtype`, or `DimensionMismatch`)
if `resp` does not match the pending action or has incompatible shape or dtype.

### <a name="val-run"></a>`run`

```sml
val run : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a SparseKrylov.solve_result
```

`run opts {a, b, x0, precond}` drives [`init`](#val-init) and [`step`](#val-step) to completion using [`LinearOp.t`](../sig/LINEAR_OP.md#type-t) operators.

Automatically enables `usePrecond` when `precond = SOME _`.

**Raises** [`SparseError.Error`](../sig/SPARSE_ERROR.md#exn-error) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-run.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-run.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-run.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-run.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-currentiteration"></a>`currentIteration`

```sml
val currentIteration : 'a state -> int
```

`currentIteration st` returns the current completed iteration count stored in `st`.

### <a name="val-currentsolution"></a>`currentSolution`

```sml
val currentSolution : 'a state -> 'a Tensor.t
```

`currentSolution st` returns the current approximate solution vector stored in `st`.

### <a name="val-currentresidualnorm"></a>`currentResidualNorm`

```sml
val currentResidualNorm : 'a state -> real
```

`currentResidualNorm st` returns the latest residual norm recorded in `st`.

### <a name="val-methodof"></a>`methodOf`

```sml
val methodOf : 'a state -> method
```

`methodOf st` returns the Krylov [`method`](#type-method) associated with `st`.

---

<sub>Generated by runedoc from lib/sparse/sparse\_krylov\_rev\_sig.sml; do not edit.</sub>
