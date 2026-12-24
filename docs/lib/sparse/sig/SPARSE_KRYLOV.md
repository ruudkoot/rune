# signature SPARSE_KRYLOV

[Sparse Linear Algebra &amp; N-D Sparse Tensors](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **SPARSE_KRYLOV**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/sparse/sparse\_krylov\_sig.sml](../../../../lib/sparse/sparse_krylov_sig.sml) |

## Synopsis

```sml
signature SPARSE_KRYLOV
structure SparseKrylov :> SPARSE_KRYLOV
```

| Implementation |  | Source |
| --- | --- | --- |
| [`SparseKrylov`](../str/SparseKrylov.md) | Matrix-free Krylov iterative solvers for SPD, symmetric/Hermitian indefinite, general non-symmetric, and rectangular damped least-squares systems over `'a LinearOp.t` across `F64`, `F32`, `C128`, and `C64`. | [lib/sparse/sparse\_krylov.sml](../../../../lib/sparse/sparse_krylov.sml) |

Matrix-free Krylov iterative solvers for SPD, symmetric/Hermitian indefinite,
general non-symmetric, and rectangular damped least-squares systems over
`'a LinearOp.t` across `F64`, `F32`, `C128`, and `C64`.

External equivalents: SciPy scipy.sparse.linalg ([`cg`](#val-cg), [`minres`](#val-minres), [`gmres`](#val-gmres),
[`lgmres`](#val-lgmres), [`bicgstab`](#val-bicgstab), [`qmr`](#val-qmr), [`tfqmr`](#val-tfqmr), [`cgs`](#val-cgs), [`lsqr`](#val-lsqr), [`lsmr`](#val-lsmr)), PETSc KSP,
Julia Krylov.jl, Trilinos Belos.

## Contents

[Symmetric / Hermitian Solvers](#symmetric--hermitian-solvers) &middot;
[General Non-Symmetric Solvers](#general-non-symmetric-solvers) &middot;
[Least-Squares &amp; Rectangular Solvers](#least-squares--rectangular-solvers)

## Interface

<pre>
signature SPARSE_KRYLOV =
sig
  datatype <a href="#type-stop_reason">stop_reason</a> =
      <a href="#con-converged">Converged</a>
    | <a href="#con-maxiterreached">MaxIterReached</a>
    | <a href="#con-breakdown">Breakdown</a> of string
    | <a href="#con-stagnated">Stagnated</a>
    | <a href="#con-nonfinite">NonFinite</a>
  type 'a <a href="#type-solve_result">solve_result</a> = {
    <a href="#fld-solve_result.solution">solution</a> : 'a Tensor.t,
    <a href="#fld-solve_result.residualnorm">residualNorm</a> : real,
    <a href="#fld-solve_result.relativeresidual">relativeResidual</a> : real,
    <a href="#fld-solve_result.iterations">iterations</a> : int,
    <a href="#fld-solve_result.converged">converged</a> : bool,
    <a href="#fld-solve_result.reason">reason</a> : stop_reason,
    <a href="#fld-solve_result.history">history</a> : real vector
  }
  datatype <a href="#type-precond_side">precond_side</a> =
      <a href="#con-left">Left</a>
    | <a href="#con-right">Right</a>
    | <a href="#con-split">Split</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.rtol">rtol</a> : real,
    <a href="#fld-options.atol">atol</a> : real,
    <a href="#fld-options.maxiter">maxIter</a> : int,
    <a href="#fld-options.restart">restart</a> : int,
    <a href="#fld-options.outerk">outerK</a> : int,
    <a href="#fld-options.s">s</a> : int,
    <a href="#fld-options.ell">ell</a> : int,
    <a href="#fld-options.damp">damp</a> : real,
    <a href="#fld-options.btol">btol</a> : real,
    <a href="#fld-options.conlim">conlim</a> : real,
    <a href="#fld-options.precondside">precondSide</a> : precond_side,
    <a href="#fld-options.callback">callback</a> : (int * real -&gt; unit) option
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-cg">cg</a> : options -&gt; {<a href="#fld-cg.a">a</a> : 'a LinearOp.t, <a href="#fld-cg.b">b</a> : 'a Tensor.t, <a href="#fld-cg.x0">x0</a> : 'a Tensor.t option, <a href="#fld-cg.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-minres">minres</a> : options -&gt; {<a href="#fld-minres.a">a</a> : 'a LinearOp.t, <a href="#fld-minres.b">b</a> : 'a Tensor.t, <a href="#fld-minres.x0">x0</a> : 'a Tensor.t option, <a href="#fld-minres.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-symmlq">symmlq</a> : options -&gt; {<a href="#fld-symmlq.a">a</a> : 'a LinearOp.t, <a href="#fld-symmlq.b">b</a> : 'a Tensor.t, <a href="#fld-symmlq.x0">x0</a> : 'a Tensor.t option, <a href="#fld-symmlq.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-gmres">gmres</a> : options -&gt; {<a href="#fld-gmres.a">a</a> : 'a LinearOp.t, <a href="#fld-gmres.b">b</a> : 'a Tensor.t, <a href="#fld-gmres.x0">x0</a> : 'a Tensor.t option, <a href="#fld-gmres.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-fgmres">fgmres</a> : options -&gt; {<a href="#fld-fgmres.a">a</a> : 'a LinearOp.t, <a href="#fld-fgmres.b">b</a> : 'a Tensor.t, <a href="#fld-fgmres.x0">x0</a> : 'a Tensor.t option, <a href="#fld-fgmres.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-lgmres">lgmres</a> : options -&gt; {<a href="#fld-lgmres.a">a</a> : 'a LinearOp.t, <a href="#fld-lgmres.b">b</a> : 'a Tensor.t, <a href="#fld-lgmres.x0">x0</a> : 'a Tensor.t option, <a href="#fld-lgmres.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-bicgstab">bicgstab</a> : options -&gt; {<a href="#fld-bicgstab.a">a</a> : 'a LinearOp.t, <a href="#fld-bicgstab.b">b</a> : 'a Tensor.t, <a href="#fld-bicgstab.x0">x0</a> : 'a Tensor.t option, <a href="#fld-bicgstab.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-bicgstabl">bicgstabL</a> : options -&gt; {<a href="#fld-bicgstabl.a">a</a> : 'a LinearOp.t, <a href="#fld-bicgstabl.b">b</a> : 'a Tensor.t, <a href="#fld-bicgstabl.x0">x0</a> : 'a Tensor.t option, <a href="#fld-bicgstabl.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-tfqmr">tfqmr</a> : options -&gt; {<a href="#fld-tfqmr.a">a</a> : 'a LinearOp.t, <a href="#fld-tfqmr.b">b</a> : 'a Tensor.t, <a href="#fld-tfqmr.x0">x0</a> : 'a Tensor.t option, <a href="#fld-tfqmr.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-qmr">qmr</a> : options -&gt; {<a href="#fld-qmr.a">a</a> : 'a LinearOp.t, <a href="#fld-qmr.b">b</a> : 'a Tensor.t, <a href="#fld-qmr.x0">x0</a> : 'a Tensor.t option, <a href="#fld-qmr.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-idrs">idrS</a> : options -&gt; {<a href="#fld-idrs.a">a</a> : 'a LinearOp.t, <a href="#fld-idrs.b">b</a> : 'a Tensor.t, <a href="#fld-idrs.x0">x0</a> : 'a Tensor.t option, <a href="#fld-idrs.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-cgs">cgs</a> : options -&gt; {<a href="#fld-cgs.a">a</a> : 'a LinearOp.t, <a href="#fld-cgs.b">b</a> : 'a Tensor.t, <a href="#fld-cgs.x0">x0</a> : 'a Tensor.t option, <a href="#fld-cgs.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-lsqr">lsqr</a> : options -&gt; {<a href="#fld-lsqr.a">a</a> : 'a LinearOp.t, <a href="#fld-lsqr.b">b</a> : 'a Tensor.t, <a href="#fld-lsqr.x0">x0</a> : 'a Tensor.t option, <a href="#fld-lsqr.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
  val <a href="#val-lsqrwithstats">lsqrWithStats</a> : options -&gt; {<a href="#fld-lsqrwithstats.a">a</a> : 'a LinearOp.t, <a href="#fld-lsqrwithstats.b">b</a> : 'a Tensor.t, <a href="#fld-lsqrwithstats.x0">x0</a> : 'a Tensor.t option, <a href="#fld-lsqrwithstats.precond">precond</a> : 'a LinearOp.t option} -&gt; {
    result : 'a solve_result,
    stdError : Tensor.f64,
    anorm : real,
    acond : real,
    xnorm : real
  }
  val <a href="#val-lsmr">lsmr</a> : options -&gt; {<a href="#fld-lsmr.a">a</a> : 'a LinearOp.t, <a href="#fld-lsmr.b">b</a> : 'a Tensor.t, <a href="#fld-lsmr.x0">x0</a> : 'a Tensor.t option, <a href="#fld-lsmr.precond">precond</a> : 'a LinearOp.t option} -&gt; 'a solve_result
end
</pre>

### <a name="type-stop_reason"></a>`stop_reason`

```sml
datatype stop_reason =
    Converged
  | MaxIterReached
  | Breakdown of string
  | Stagnated
  | NonFinite
```

Termination status reported in `'a solve_result`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-converged"></a>`Converged` |  | Residual tolerance reached (`\|\|r\|\|_2 <= max(rtol * \|\|b\|\|_2, atol)`). |
| <a name="con-maxiterreached"></a>`MaxIterReached` |  | Maximum iteration budget exhausted without reaching target tolerance. |
| <a name="con-breakdown"></a>`Breakdown` | `string` | Krylov recurrence encountered zero pivot, orthogonalization, or breakdown. |
| <a name="con-stagnated"></a>`Stagnated` |  | Solver step length or residual update stalled without further progress. |
| <a name="con-nonfinite"></a>`NonFinite` |  | Operator or preconditioner evaluation produced non-finite values. |

### <a name="type-solve_result"></a>`solve_result`

```sml
type 'a solve_result = {
  solution : 'a Tensor.t,
  residualNorm : real,
  relativeResidual : real,
  iterations : int,
  converged : bool,
  reason : stop_reason,
  history : real vector
}
```

Result record returned by all Krylov linear and least-squares solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve_result.solution"></a>`solution` | `'a Tensor.t` | Final solution vector `[n]`. |
| <a name="fld-solve_result.residualnorm"></a>`residualNorm` | `real` | Final Euclidean residual norm `\|\|b - A x\|\|_2`. |
| <a name="fld-solve_result.relativeresidual"></a>`relativeResidual` | `real` | Final relative residual `\|\|b - A x\|\|_2 / \|\|b\|\|_2` (`0.0` if `b = 0`). |
| <a name="fld-solve_result.iterations"></a>`iterations` | `int` | Total iterations or matrix-vector cycles performed. |
| <a name="fld-solve_result.converged"></a>`converged` | `bool` | `true` iff `reason = Converged`. |
| <a name="fld-solve_result.reason"></a>`reason` | `stop_reason` | Structured termination reason. |
| <a name="fld-solve_result.history"></a>`history` | `real vector` | Residual norm trace recorded at initial state and each iteration. |

### <a name="type-precond_side"></a>`precond_side`

```sml
datatype precond_side =
    Left
  | Right
  | Split
```

Side on which an optional preconditioner `M^-1` is applied.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-left"></a>`Left` |  | Solve `M^-1 A x = M^-1 b`. |
| <a name="con-right"></a>`Right` |  | Solve `A M^-1 u = b`, `x = M^-1 u`. |
| <a name="con-split"></a>`Split` |  | Apply split preconditioning when supported, else left preconditioning. |

### <a name="type-options"></a>`options`

```sml
type options = {
  rtol : real,
  atol : real,
  maxIter : int,
  restart : int,
  outerK : int,
  s : int,
  ell : int,
  damp : real,
  btol : real,
  conlim : real,
  precondSide : precond_side,
  callback : (int * real -> unit) option
}
```

Solver configuration options controlling tolerances, restarts, subspaces, damping, and callbacks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.rtol"></a>`rtol` | `real` | Relative residual tolerance `>= 0.0`. |
| <a name="fld-options.atol"></a>`atol` | `real` | Absolute residual tolerance `>= 0.0`. |
| <a name="fld-options.maxiter"></a>`maxIter` | `int` | Maximum iteration limit `>= 0`. |
| <a name="fld-options.restart"></a>`restart` | `int` | Restart Krylov subspace dimension `m >= 1` for GMRES/FGMRES/LGMRES. |
| <a name="fld-options.outerk"></a>`outerK` | `int` | Number of error-approximation vectors `>= 0` retained by LGMRES. |
| <a name="fld-options.s"></a>`s` | `int` | Shadow space dimension `s >= 1` for [`idrS`](#val-idrs). |
| <a name="fld-options.ell"></a>`ell` | `int` | Polynomial degree `ell >= 1` for [`bicgstabL`](#val-bicgstabl). |
| <a name="fld-options.damp"></a>`damp` | `real` | Tikhonov damping parameter `>= 0.0` for [`lsqr`](#val-lsqr) and [`lsmr`](#val-lsmr). |
| <a name="fld-options.btol"></a>`btol` | `real` | Data error tolerance `>= 0.0` for [`lsqr`](#val-lsqr) and [`lsmr`](#val-lsmr). |
| <a name="fld-options.conlim"></a>`conlim` | `real` | Condition-number limit `>= 0.0` for [`lsqr`](#val-lsqr) and [`lsmr`](#val-lsmr). |
| <a name="fld-options.precondside"></a>`precondSide` | `precond_side` | Preconditioning side ([`Left`](#con-left), [`Right`](#con-right), or [`Split`](#con-split)). |
| <a name="fld-options.callback"></a>`callback` | `(int * real -> unit) option` | Optional per-iteration `(iter, residualNorm)` monitor. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default solver options (`rtol = 1e-8`, `atol = 0.0`, `maxIter = 1000`, `restart = 30`, `outerK = 3`, `s = 4`, `ell = 2`).

## Symmetric / Hermitian Solvers

### <a name="val-cg"></a>`cg`

```sml
val cg : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`cg opts args` solves SPD or HPD system `A x = b` via Preconditioned Conjugate Gradient.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cg.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-cg.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-cg.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-cg.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-minres"></a>`minres`

```sml
val minres : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`minres opts args` solves symmetric or Hermitian indefinite system `A x = b` via MINRES.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minres.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-minres.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-minres.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-minres.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-symmlq"></a>`symmlq`

```sml
val symmlq : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`symmlq opts args` solves symmetric or Hermitian indefinite system `A x = b` via SYMMLQ.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-symmlq.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-symmlq.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-symmlq.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-symmlq.precond"></a>`precond` | `'a LinearOp.t option` |  |

## General Non-Symmetric Solvers

### <a name="val-gmres"></a>`gmres`

```sml
val gmres : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`gmres opts args` solves general `A x = b` via restarted Arnoldi GMRES with 2-pass MGS reorthogonalization.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gmres.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-gmres.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-gmres.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-gmres.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-fgmres"></a>`fgmres`

```sml
val fgmres : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`fgmres opts args` solves `A x = b` via Flexible GMRES supporting variable right preconditioners.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fgmres.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-fgmres.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-fgmres.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-fgmres.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-lgmres"></a>`lgmres`

```sml
val lgmres : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`lgmres opts args` solves `A x = b` via LGMRES augmenting restart subspaces with `outerK` error vectors.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lgmres.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-lgmres.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-lgmres.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-lgmres.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-bicgstab"></a>`bicgstab`

```sml
val bicgstab : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`bicgstab opts args` solves `A x = b` via Van der Vorst BiCGSTAB.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bicgstab.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-bicgstab.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-bicgstab.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-bicgstab.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-bicgstabl"></a>`bicgstabL`

```sml
val bicgstabL : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`bicgstabL opts args` solves `A x = b` via Sleijpen-Fokkema BiCGSTAB(ell) for `ell >= 1`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bicgstabl.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-bicgstabl.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-bicgstabl.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-bicgstabl.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-tfqmr"></a>`tfqmr`

```sml
val tfqmr : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`tfqmr opts args` solves `A x = b` via transpose-free QMR (`TFQMR`).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tfqmr.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-tfqmr.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-tfqmr.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-tfqmr.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-qmr"></a>`qmr`

```sml
val qmr : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`qmr opts args` solves `A x = b` via two-sided Lanczos QMR requiring [`LinearOp.rmatvec`](../sig/LINEAR_OP.md#val-rmatvec).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, `NonFiniteInput`, or `UnsupportedOperation`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-qmr.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-qmr.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-qmr.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-qmr.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-idrs"></a>`idrS`

```sml
val idrS : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`idrS opts args` solves `A x = b` via Induced Dimension Reduction `IDR(s)` for `s >= 1`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-idrs.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-idrs.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-idrs.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-idrs.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-cgs"></a>`cgs`

```sml
val cgs : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`cgs opts args` solves `A x = b` via Conjugate Gradient Squared (`CGS`).

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
`InvalidOption`, or `NonFiniteInput`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cgs.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-cgs.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-cgs.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-cgs.precond"></a>`precond` | `'a LinearOp.t option` |  |

## Least-Squares &amp; Rectangular Solvers

### <a name="val-lsqr"></a>`lsqr`

```sml
val lsqr : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`lsqr opts args` solves damped least-squares `min ||A x - b||_2^2 + damp^2 ||x||_2^2` via Golub-Kahan.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, `InvalidOption`,
`NonFiniteInput`, or `UnsupportedOperation`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lsqr.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-lsqr.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-lsqr.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-lsqr.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-lsqrwithstats"></a>`lsqrWithStats`

```sml
val lsqrWithStats : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> {
  result : 'a solve_result,
  stdError : Tensor.f64,
  anorm : real,
  acond : real,
  xnorm : real
}
```

`lsqrWithStats opts args` runs [`lsqr`](#val-lsqr) and also returns column standard errors, `anorm`, `acond`, and `xnorm`.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, `InvalidOption`,
`NonFiniteInput`, or `UnsupportedOperation`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lsqrwithstats.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-lsqrwithstats.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-lsqrwithstats.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-lsqrwithstats.precond"></a>`precond` | `'a LinearOp.t option` |  |

### <a name="val-lsmr"></a>`lsmr`

```sml
val lsmr : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
```

`lsmr opts args` solves damped least-squares minimizing `||A^H r||_2` monotonically.

**Raises** [`SparseError.SparseError`](../sig/SPARSE_ERROR.md#exn-sparseerror) (`InvalidDtype`, `DimensionMismatch`, `InvalidOption`,
`NonFiniteInput`, or `UnsupportedOperation`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lsmr.a"></a>`a` | `'a LinearOp.t` |  |
| <a name="fld-lsmr.b"></a>`b` | `'a Tensor.t` |  |
| <a name="fld-lsmr.x0"></a>`x0` | `'a Tensor.t option` |  |
| <a name="fld-lsmr.precond"></a>`precond` | `'a LinearOp.t option` |  |

---

<sub>Generated by runedoc from lib/sparse/sparse\_krylov\_sig.sml; do not edit.</sub>
