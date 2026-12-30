# signature OPT_SDP

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_SDP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_sdp\_sig.sml](../../../../../lib/math/opt/opt_sdp_sig.sml) |

## Synopsis

```sml
signature OPT_SDP
structure OptSdp :> OPT_SDP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptSdp`](../str/OptSdp.md) | Semidefinite programming (SDP) and bilinear matrix inequality (BMI-SDP) solvers: primal-dual symmetric-cone Mehrotra IPM (HKM &amp; Nesterov-Todd) over `Lapack`, dual-form LMI solver, and PENNON-style generalized augmented Lagrangian solver (Stingl-Kocvara) for BMI-SDP. | [lib/math/opt/opt\_sdp.sml](../../../../../lib/math/opt/opt_sdp.sml) |

Semidefinite programming (SDP) and bilinear matrix inequality (BMI-SDP)
solvers: primal-dual symmetric-cone Mehrotra predictor-corrector IPM with
HKM and Nesterov-Todd directions over [`Lapack`](../../../tensor/str/Lapack.md), dual-form LMI solver, and
PENNON-style generalized augmented Lagrangian solver (Stingl-Kocvara) for
linear and bilinear matrix inequalities.

**Equivalents** NAG Mark 31.1 `E04` (`e04sv` SDP and BMI-SDP via PENNON);
`SDPA`; `SDPT3`; `CSDP`; `PENLAB` / `PENNON`.

## Interface

<pre>
signature OPT_SDP =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-direction">direction</a> =
      <a href="#con-hkm">Hkm</a>
    | <a href="#con-nesterovtodd">NesterovTodd</a>
  datatype <a href="#type-block_spec">block_spec</a> =
      <a href="#con-psdblock">PsdBlock</a> of int
    | <a href="#con-diagblock">DiagBlock</a> of int
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.blockstruct">blockStruct</a> : block_spec list,
    <a href="#fld-problem.b">b</a> : RealVector.vector,
    <a href="#fld-problem.cblocks">cBlocks</a> : Tensor.f64 list,
    <a href="#fld-problem.ablocks">aBlocks</a> : (int * int * Tensor.f64) list
  }
  type <a href="#type-lmi_con">lmi_con</a> = {
    <a href="#fld-lmi_con.dim">dim</a> : int,
    <a href="#fld-lmi_con.f0">f0</a> : Tensor.f64,
    <a href="#fld-lmi_con.fi">fi</a> : (int * Tensor.f64) list
  }
  type <a href="#type-bmi_con">bmi_con</a> = {
    <a href="#fld-bmi_con.dim">dim</a> : int,
    <a href="#fld-bmi_con.f0">f0</a> : Tensor.f64,
    <a href="#fld-bmi_con.fi">fi</a> : (int * Tensor.f64) list,
    <a href="#fld-bmi_con.bij">bij</a> : (int * int * Tensor.f64) list
  }
  type <a href="#type-lmi_problem">lmi_problem</a> = {
    <a href="#fld-lmi_problem.sense">sense</a> : sense,
    <a href="#fld-lmi_problem.c">c</a> : RealVector.vector,
    <a href="#fld-lmi_problem.objoffset">objOffset</a> : real,
    <a href="#fld-lmi_problem.lmis">lmis</a> : lmi_con list,
    <a href="#fld-lmi_problem.a">a</a> : SparseMat.f64 option,
    <a href="#fld-lmi_problem.rowlower">rowLower</a> : RealVector.vector option,
    <a href="#fld-lmi_problem.rowupper">rowUpper</a> : RealVector.vector option,
    <a href="#fld-lmi_problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-lmi_problem.colupper">colUpper</a> : RealVector.vector
  }
  type <a href="#type-bmi_problem">bmi_problem</a> = {
    <a href="#fld-bmi_problem.sense">sense</a> : sense,
    <a href="#fld-bmi_problem.h">h</a> : SparseMat.f64 option,
    <a href="#fld-bmi_problem.c">c</a> : RealVector.vector,
    <a href="#fld-bmi_problem.objoffset">objOffset</a> : real,
    <a href="#fld-bmi_problem.bmis">bmis</a> : bmi_con list,
    <a href="#fld-bmi_problem.a">a</a> : SparseMat.f64 option,
    <a href="#fld-bmi_problem.rowlower">rowLower</a> : RealVector.vector option,
    <a href="#fld-bmi_problem.rowupper">rowUpper</a> : RealVector.vector option,
    <a href="#fld-bmi_problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-bmi_problem.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-bmi_problem.x0">x0</a> : RealVector.vector option
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.direction">direction</a> : direction,
    <a href="#fld-options.tolfeas">tolFeas</a> : real,
    <a href="#fld-options.tolgap">tolGap</a> : real,
    <a href="#fld-options.maxiter">maxIter</a> : int,
    <a href="#fld-options.initpenalty">initPenalty</a> : real,
    <a href="#fld-options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.primalobj">primalObj</a> : real,
    <a href="#fld-solution.dualobj">dualObj</a> : real,
    <a href="#fld-solution.xblocks">xBlocks</a> : Tensor.f64 list,
    <a href="#fld-solution.y">y</a> : RealVector.vector,
    <a href="#fld-solution.zblocks">zBlocks</a> : Tensor.f64 list,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.dualres">dualRes</a> : real,
    <a href="#fld-solution.dualitygap">dualityGap</a> : real,
    <a href="#fld-solution.mineigx">minEigX</a> : real,
    <a href="#fld-solution.mineigz">minEigZ</a> : real,
    <a href="#fld-solution.iterations">iterations</a> : int
  }
  type <a href="#type-bmi_solution">bmi_solution</a> = {
    <a href="#fld-bmi_solution.status">status</a> : status,
    <a href="#fld-bmi_solution.objval">objVal</a> : real,
    <a href="#fld-bmi_solution.x">x</a> : RealVector.vector,
    <a href="#fld-bmi_solution.matrixslacks">matrixSlacks</a> : Tensor.f64 list,
    <a href="#fld-bmi_solution.matrixduals">matrixDuals</a> : Tensor.f64 list,
    <a href="#fld-bmi_solution.mineig">minEig</a> : real,
    <a href="#fld-bmi_solution.primalres">primalRes</a> : real,
    <a href="#fld-bmi_solution.dualres">dualRes</a> : real,
    <a href="#fld-bmi_solution.dualitygap">dualityGap</a> : real,
    <a href="#fld-bmi_solution.iterations">iterations</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-solvelmi">solveLmi</a> : options -&gt; lmi_problem -&gt; bmi_solution
  val <a href="#val-solvebmi">solveBmi</a> : options -&gt; bmi_problem -&gt; bmi_solution
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype OptLp.status
```

Solver termination outcome shared with [`OptLp.status`](../sig/OPT_LP.md#type-status).

### <a name="type-sense"></a>`sense`

```sml
datatype sense = datatype OptLp.sense
```

Optimization sense shared with [`OptLp.sense`](../sig/OPT_LP.md#type-sense).

### <a name="type-direction"></a>`direction`

```sml
datatype direction =
    Hkm
  | NesterovTodd
```

Search direction scaling for primal-dual symmetric-cone SDP IPM.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-hkm"></a>`Hkm` |  | Helmberg-Rendl-Vanderbei-Wolkowicz / Kojima-Shindoh-Hara-Monteiro direction. |
| <a name="con-nesterovtodd"></a>`NesterovTodd` |  | Symmetric Nesterov-Todd primal-dual scaling direction. |

### <a name="type-block_spec"></a>`block_spec`

```sml
datatype block_spec =
    PsdBlock of int
  | DiagBlock of int
```

Block structure descriptor matching SDPA block-diagonal SDP convention.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-psdblock"></a>`PsdBlock` | `int` | Symmetric positive semidefinite `d x d` matrix block (`d >= 1`). |
| <a name="con-diagblock"></a>`DiagBlock` | `int` | Nonnegative diagonal vector block of length `d` (`d >= 1`). |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  blockStruct : block_spec list,
  b : RealVector.vector,
  cBlocks : Tensor.f64 list,
  aBlocks : (int * int * Tensor.f64) list
}
```

Standard block-diagonal SDP matching the SDPA format.

Primal: `min sum_k <C_k, X_k>` s.t. `sum_k <A_{i,k}, X_k> = b_i`, `X_k >= 0`.
Dual: `max b^T y` s.t. `sum_i y_i A_{i,k} + Z_k = C_k`, `Z_k >= 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.blockstruct"></a>`blockStruct` | `block_spec list` | Diagonal block specifications `[B_0, ..., B_{K-1}]`. |
| <a name="fld-problem.b"></a>`b` | `RealVector.vector` | RHS vector `b` of length `m`. |
| <a name="fld-problem.cblocks"></a>`cBlocks` | `Tensor.f64 list` | Objective block matrices `C_k` (`[d, d]` for [`PsdBlock`](#con-psdblock), `[d]` for [`DiagBlock`](#con-diagblock)). |
| <a name="fld-problem.ablocks"></a>`aBlocks` | `(int * int * Tensor.f64) list` | Constraint blocks `(constraintIdx, blockIdx, A_{i,k})`. |

### <a name="type-lmi_con"></a>`lmi_con`

```sml
type lmi_con = {
  dim : int,
  f0 : Tensor.f64,
  fi : (int * Tensor.f64) list
}
```

Dual-form LMI constraint `F_0 + sum_i x_i F_i >= 0` (PSD) on decision vector `x`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lmi_con.dim"></a>`dim` | `int` | Symmetric matrix dimension `d >= 1`. |
| <a name="fld-lmi_con.f0"></a>`f0` | `Tensor.f64` | Constant symmetric `[d, d]` matrix `F_0`. |
| <a name="fld-lmi_con.fi"></a>`fi` | `(int * Tensor.f64) list` | Linear symmetric `[d, d]` coefficient matrices `(varIdx, F_i)`. |

### <a name="type-bmi_con"></a>`bmi_con`

```sml
type bmi_con = {
  dim : int,
  f0 : Tensor.f64,
  fi : (int * Tensor.f64) list,
  bij : (int * int * Tensor.f64) list
}
```

Bilinear matrix inequality `F_0 + sum_i x_i F_i + sum_{i,j} x_i x_j B_{ij} >= 0` (PSD).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bmi_con.dim"></a>`dim` | `int` | Symmetric matrix dimension `d >= 1`. |
| <a name="fld-bmi_con.f0"></a>`f0` | `Tensor.f64` | Constant symmetric `[d, d]` matrix `F_0`. |
| <a name="fld-bmi_con.fi"></a>`fi` | `(int * Tensor.f64) list` | Linear symmetric `[d, d]` matrices `(varIdx, F_i)`. |
| <a name="fld-bmi_con.bij"></a>`bij` | `(int * int * Tensor.f64) list` | Bilinear symmetric `[d, d]` matrices `(i, j, B_{ij})`. |

### <a name="type-lmi_problem"></a>`lmi_problem`

```sml
type lmi_problem = {
  sense : sense,
  c : RealVector.vector,
  objOffset : real,
  lmis : lmi_con list,
  a : SparseMat.f64 option,
  rowLower : RealVector.vector option,
  rowUpper : RealVector.vector option,
  colLower : RealVector.vector,
  colUpper : RealVector.vector
}
```

Dual-form LMI-SDP problem: `sense (c^T x + objOffset)` s.t. LMIs, linear bounds, and box bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lmi_problem.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-lmi_problem.c"></a>`c` | `RealVector.vector` | Linear objective vector of length `n`. |
| <a name="fld-lmi_problem.objoffset"></a>`objOffset` | `real` | Constant additive objective term. |
| <a name="fld-lmi_problem.lmis"></a>`lmis` | `lmi_con list` | List of linear matrix inequality constraints `G_k(x) >= 0`. |
| <a name="fld-lmi_problem.a"></a>`a` | `SparseMat.f64 option` | Optional linear constraint matrix `A`. |
| <a name="fld-lmi_problem.rowlower"></a>`rowLower` | `RealVector.vector option` | Optional row lower bounds. |
| <a name="fld-lmi_problem.rowupper"></a>`rowUpper` | `RealVector.vector option` | Optional row upper bounds. |
| <a name="fld-lmi_problem.collower"></a>`colLower` | `RealVector.vector` | Variable lower bounds of length `n`. |
| <a name="fld-lmi_problem.colupper"></a>`colUpper` | `RealVector.vector` | Variable upper bounds of length `n`. |

### <a name="type-bmi_problem"></a>`bmi_problem`

```sml
type bmi_problem = {
  sense : sense,
  h : SparseMat.f64 option,
  c : RealVector.vector,
  objOffset : real,
  bmis : bmi_con list,
  a : SparseMat.f64 option,
  rowLower : RealVector.vector option,
  rowUpper : RealVector.vector option,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  x0 : RealVector.vector option
}
```

General BMI-SDP problem solved by PENNON-style generalized augmented Lagrangian.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bmi_problem.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-bmi_problem.h"></a>`h` | `SparseMat.f64 option` | Optional quadratic objective Hessian `H` (`0.5 x^T H x`). |
| <a name="fld-bmi_problem.c"></a>`c` | `RealVector.vector` | Linear objective vector of length `n`. |
| <a name="fld-bmi_problem.objoffset"></a>`objOffset` | `real` | Constant additive objective term. |
| <a name="fld-bmi_problem.bmis"></a>`bmis` | `bmi_con list` | List of linear or bilinear matrix inequalities `G_k(x) >= 0`. |
| <a name="fld-bmi_problem.a"></a>`a` | `SparseMat.f64 option` | Optional linear constraint matrix `A`. |
| <a name="fld-bmi_problem.rowlower"></a>`rowLower` | `RealVector.vector option` | Optional row lower bounds. |
| <a name="fld-bmi_problem.rowupper"></a>`rowUpper` | `RealVector.vector option` | Optional row upper bounds. |
| <a name="fld-bmi_problem.collower"></a>`colLower` | `RealVector.vector` | Variable lower bounds of length `n`. |
| <a name="fld-bmi_problem.colupper"></a>`colUpper` | `RealVector.vector` | Variable upper bounds of length `n`. |
| <a name="fld-bmi_problem.x0"></a>`x0` | `RealVector.vector option` | Optional initial point `x0` (defaults to midpoint/zero). |

### <a name="type-options"></a>`options`

```sml
type options = {
  direction : direction,
  tolFeas : real,
  tolGap : real,
  maxIter : int,
  initPenalty : real,
  limits : OptLimits.t
}
```

Configuration options for primal-dual SDP IPM and PENNON BMI-SDP solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.direction"></a>`direction` | `direction` | IPM search direction ([`Hkm`](#con-hkm) or [`NesterovTodd`](#con-nesterovtodd)). |
| <a name="fld-options.tolfeas"></a>`tolFeas` | `real` | Primal and dual feasibility tolerance (`> 0.0`). |
| <a name="fld-options.tolgap"></a>`tolGap` | `real` | Relative primal-dual gap / complementarity tolerance (`> 0.0`). |
| <a name="fld-options.maxiter"></a>`maxIter` | `int` | Maximum IPM or PENNON outer iterations (`> 0`). |
| <a name="fld-options.initpenalty"></a>`initPenalty` | `real` | Initial PENNON matrix barrier penalty `p > 0.0`. |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension, SDP block, and iteration limits. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  primalObj : real,
  dualObj : real,
  xBlocks : Tensor.f64 list,
  y : RealVector.vector,
  zBlocks : Tensor.f64 list,
  primalRes : real,
  dualRes : real,
  dualityGap : real,
  minEigX : real,
  minEigZ : real,
  iterations : int
}
```

Primal-dual solution of a standard block-diagonal SDP with exact PSD certificates.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.primalobj"></a>`primalObj` | `real` | Primal objective `sum_k <C_k, X_k>`. |
| <a name="fld-solution.dualobj"></a>`dualObj` | `real` | Dual objective `b^T y`. |
| <a name="fld-solution.xblocks"></a>`xBlocks` | `Tensor.f64 list` | Primal PSD/diagonal blocks `X_k`. |
| <a name="fld-solution.y"></a>`y` | `RealVector.vector` | Dual multiplier vector `y` of length `m`. |
| <a name="fld-solution.zblocks"></a>`zBlocks` | `Tensor.f64 list` | Dual slack PSD/diagonal blocks `Z_k`. |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Relative primal equality residual `\|\|b - A(X)\|\| / (1 + \|\|b\|\|)`. |
| <a name="fld-solution.dualres"></a>`dualRes` | `real` | Relative dual slack residual `\|\|C - Z - A^*(y)\|\|_F / (1 + \|\|C\|\|_F)`. |
| <a name="fld-solution.dualitygap"></a>`dualityGap` | `real` | Relative primal-dual objective gap. |
| <a name="fld-solution.mineigx"></a>`minEigX` | `real` | Minimum eigenvalue across all primal blocks `X_k`. |
| <a name="fld-solution.mineigz"></a>`minEigZ` | `real` | Minimum eigenvalue across all dual blocks `Z_k`. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Total IPM iterations performed. |

### <a name="type-bmi_solution"></a>`bmi_solution`

```sml
type bmi_solution = {
  status : status,
  objVal : real,
  x : RealVector.vector,
  matrixSlacks : Tensor.f64 list,
  matrixDuals : Tensor.f64 list,
  minEig : real,
  primalRes : real,
  dualRes : real,
  dualityGap : real,
  iterations : int
}
```

Solution record for dual-form LMI-SDP ([`solveLmi`](#val-solvelmi)) and BMI-SDP ([`solveBmi`](#val-solvebmi)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bmi_solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-bmi_solution.objval"></a>`objVal` | `real` | Objective value at `x`. |
| <a name="fld-bmi_solution.x"></a>`x` | `RealVector.vector` | Optimal decision vector of length `n`. |
| <a name="fld-bmi_solution.matrixslacks"></a>`matrixSlacks` | `Tensor.f64 list` | Evaluated matrix constraints `G_k(x)` at `x`. |
| <a name="fld-bmi_solution.matrixduals"></a>`matrixDuals` | `Tensor.f64 list` | Dual PSD multiplier matrices `U_k >= 0` for each `G_k(x) >= 0`. |
| <a name="fld-bmi_solution.mineig"></a>`minEig` | `real` | Minimum eigenvalue across all `G_k(x)` (`>= -tol` at feasibility). |
| <a name="fld-bmi_solution.primalres"></a>`primalRes` | `real` | Primal constraint/eigenvalue feasibility violation. |
| <a name="fld-bmi_solution.dualres"></a>`dualRes` | `real` | Lagrangian gradient stationarity residual. |
| <a name="fld-bmi_solution.dualitygap"></a>`dualityGap` | `real` | Matrix complementarity `sum_k \|<U_k, G_k(x)>\| / (1 + \|objVal\|)`. |
| <a name="fld-bmi_solution.iterations"></a>`iterations` | `int` | Total solver iterations performed. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default SDP options ([`NesterovTodd`](#con-nesterovtodd), `tolFeas = 1e~7`, `tolGap = 1e~7`, `maxIter = 100`, `initPenalty = 1.0`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves standard block-diagonal SDP `prob` via primal-dual HKM or Nesterov-Todd IPM.

**Equivalents** NAG `e04sv`; `SDPA`; `SDPT3`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-solvelmi"></a>`solveLmi`

```sml
val solveLmi : options -> lmi_problem -> bmi_solution
```

`solveLmi opts prob` converts dual-form LMI-SDP `prob` into standard block-diagonal SDP and solves it via [`solve`](#val-solve).

**Equivalents** NAG `e04sv`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid shapes, bounds, non-finite inputs, or limits.

### <a name="val-solvebmi"></a>`solveBmi`

```sml
val solveBmi : options -> bmi_problem -> bmi_solution
```

`solveBmi opts prob` solves linear or bilinear matrix inequality problem `prob` via PENNON augmented Lagrangian.

**Equivalents** NAG `e04sv` (Stingl-Kocvara PENNON).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid shapes, bounds, non-finite inputs, or limits.

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_LP`](../sig/OPT_LP.md), `LAPACK`

---

<sub>Generated by runedoc from lib/math/opt/opt\_sdp\_sig.sml; do not edit.</sub>
