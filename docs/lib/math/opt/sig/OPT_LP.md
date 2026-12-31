# signature OPT_LP

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_LP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_lp\_sig.sml](../../../../../lib/math/opt/opt_lp_sig.sml) |

## Synopsis

```sml
signature OPT_LP
structure OptLp :> OPT_LP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptLp`](../str/OptLp.md) | Sparse and dense linear programming (LP) solver: expanded Glop-style presolve and exact primal/dual postsolve, Ruiz equilibration, dual and primal revised simplex with steepest-edge pricing, Harris two-pass bound-flipping ratio tests, and adaptive sparse LU eta updates over `SparseLu`, Glop working-set sifting, Mehrotra predictor-corrector primal-dual sparse IPM over `SparseLdlt` with Gondzio centrality correctors and optional crossover, warm-start basis reuse, bipartite LP block decomposition, and exact objective and RHS sensitivity ranging. | [lib/math/opt/opt\_lp.sml](../../../../../lib/math/opt/opt_lp.sml) |

Sparse and dense linear programming (LP) solver with presolve, equilibration,
primal/dual simplex, sifting, sparse IPM, warm-start, and block decomposition.

Features expanded Glop-style presolve and exact primal/dual postsolve, Ruiz
equilibration, dual and primal revised simplex with steepest-edge pricing,
Harris two-pass bound-flipping ratio tests, and adaptive sparse LU eta
updates over [`SparseLu`](../../../sparse/str/SparseLu.md), Glop column-generation sifting for wide LPs,
Mehrotra predictor-corrector primal-dual sparse IPM over [`SparseLdlt`](../../../sparse/str/SparseLdlt.md) with
Gondzio centrality correctors and optional crossover, warm-started basis
reuse, bipartite connected-component LP block decomposition, and exact
objective and RHS sensitivity ranging.

**Equivalents** Google OR-Tools `Glop` (`revised_simplex`, `sifting`,
`preprocessor`, `LPDecomposer`); NAG Mark 31.1 `E04` (`e04mt`, `e04mf`);
SciPy `scipy.optimize.linprog` (`HiGHS`); COIN-OR `Clp`.

## Interface

<pre>
signature OPT_LP =
sig
  datatype <a href="#type-status">status</a> =
      <a href="#con-optimal">Optimal</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-unbounded">Unbounded</a>
    | <a href="#con-infeasibleorunbounded">InfeasibleOrUnbounded</a>
    | <a href="#con-maxiter">MaxIter</a>
    | <a href="#con-maxevals">MaxEvals</a>
    | <a href="#con-maxnodes">MaxNodes</a>
    | <a href="#con-stalled">Stalled</a>
    | <a href="#con-suboptimal">Suboptimal</a>
  datatype <a href="#type-sense">sense</a> =
      <a href="#con-minimize">Minimize</a>
    | <a href="#con-maximize">Maximize</a>
  datatype <a href="#type-method">method</a> =
      <a href="#con-dualsimplex">DualSimplex</a>
    | <a href="#con-primalsimplex">PrimalSimplex</a>
    | <a href="#con-sifting">Sifting</a>
    | <a href="#con-ipm">Ipm</a>
    | <a href="#con-auto">Auto</a>
  datatype <a href="#type-basis_status">basis_status</a> =
      <a href="#con-basic">Basic</a>
    | <a href="#con-atlower">AtLower</a>
    | <a href="#con-atupper">AtUpper</a>
    | <a href="#con-freesuperbasic">FreeSuperbasic</a>
    | <a href="#con-fixed">Fixed</a>
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.sense">sense</a> : sense,
    <a href="#fld-problem.c">c</a> : RealVector.vector,
    <a href="#fld-problem.objoffset">objOffset</a> : real,
    <a href="#fld-problem.a">a</a> : SparseMat.f64,
    <a href="#fld-problem.rowlower">rowLower</a> : RealVector.vector,
    <a href="#fld-problem.rowupper">rowUpper</a> : RealVector.vector,
    <a href="#fld-problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-problem.colupper">colUpper</a> : RealVector.vector
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.presolve">presolve</a> : bool,
    <a href="#fld-options.scale">scale</a> : bool,
    <a href="#fld-options.crossover">crossover</a> : bool,
    <a href="#fld-options.tolfeas">tolFeas</a> : real,
    <a href="#fld-options.tolopt">tolOpt</a> : real,
    <a href="#fld-options.tolgap">tolGap</a> : real,
    <a href="#fld-options.maxiter">maxIter</a> : int,
    <a href="#fld-options.refactorfreq">refactorFreq</a> : int,
    <a href="#fld-options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-warm_basis">warm_basis</a> = {
    <a href="#fld-warm_basis.colstatus">colStatus</a> : basis_status vector,
    <a href="#fld-warm_basis.rowstatus">rowStatus</a> : basis_status vector
  }
  type <a href="#type-ranging">ranging</a> = {
    <a href="#fld-ranging.objlower">objLower</a> : RealVector.vector,
    <a href="#fld-ranging.objupper">objUpper</a> : RealVector.vector,
    <a href="#fld-ranging.rhslower">rhsLower</a> : RealVector.vector,
    <a href="#fld-ranging.rhsupper">rhsUpper</a> : RealVector.vector
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.objval">objVal</a> : real,
    <a href="#fld-solution.x">x</a> : RealVector.vector,
    <a href="#fld-solution.y">y</a> : RealVector.vector,
    <a href="#fld-solution.z">z</a> : RealVector.vector,
    <a href="#fld-solution.rowactivity">rowActivity</a> : RealVector.vector,
    <a href="#fld-solution.colstatus">colStatus</a> : basis_status vector,
    <a href="#fld-solution.rowstatus">rowStatus</a> : basis_status vector,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.dualres">dualRes</a> : real,
    <a href="#fld-solution.dualitygap">dualityGap</a> : real,
    <a href="#fld-solution.iterations">iterations</a> : int,
    <a href="#fld-solution.presolveelimrows">presolveElimRows</a> : int,
    <a href="#fld-solution.presolveelimcols">presolveElimCols</a> : int,
    <a href="#fld-solution.infeasibleray">infeasibleRay</a> : RealVector.vector option,
    <a href="#fld-solution.unboundedray">unboundedRay</a> : RealVector.vector option
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-statustostring">statusToString</a> : status -&gt; string
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-solvedense">solveDense</a> : options -&gt; {
    <a href="#fld-solvedense.sense">sense</a> : sense,
    <a href="#fld-solvedense.c">c</a> : RealVector.vector,
    <a href="#fld-solvedense.a">a</a> : Tensor.f64,
    <a href="#fld-solvedense.rowlower">rowLower</a> : RealVector.vector,
    <a href="#fld-solvedense.rowupper">rowUpper</a> : RealVector.vector,
    <a href="#fld-solvedense.collower">colLower</a> : RealVector.vector,
    <a href="#fld-solvedense.colupper">colUpper</a> : RealVector.vector
  } -&gt; solution
  val <a href="#val-sensitivity">sensitivity</a> : problem * solution -&gt; ranging
  val <a href="#val-solvewarmstart">solveWarmStart</a> : options -&gt; warm_basis option -&gt; problem -&gt; solution
  val <a href="#val-decompose">decompose</a> : problem -&gt; {<a href="#fld-decompose.blocks">blocks</a> : (int vector * int vector * problem) list}
  val <a href="#val-solvedecomposed">solveDecomposed</a> : options -&gt; problem -&gt; solution
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status =
    Optimal
  | Infeasible
  | Unbounded
  | InfeasibleOrUnbounded
  | MaxIter
  | MaxEvals
  | MaxNodes
  | Stalled
  | Suboptimal
```

Algebraic solver termination outcome shared across all optimization solvers.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optimal"></a>`Optimal` |  | Proven primal and dual optimal within configured tolerances. |
| <a name="con-infeasible"></a>`Infeasible` |  | Proven primal infeasible (with Farkas certificate when available). |
| <a name="con-unbounded"></a>`Unbounded` |  | Proven primal unbounded (with recession ray when available). |
| <a name="con-infeasibleorunbounded"></a>`InfeasibleOrUnbounded` |  | Dual infeasible with primal feasibility unresolved. |
| <a name="con-maxiter"></a>`MaxIter` |  | Iteration budget exhausted before achieving tolerance. |
| <a name="con-maxevals"></a>`MaxEvals` |  | Function evaluation budget exhausted before convergence. |
| <a name="con-maxnodes"></a>`MaxNodes` |  | Branch-and-bound node limit reached before optimality gap closed. |
| <a name="con-stalled"></a>`Stalled` |  | Numerical progress stalled before achieving requested tolerance. |
| <a name="con-suboptimal"></a>`Suboptimal` |  | Feasible point returned that does not satisfy full optimality tolerance. |

### <a name="type-sense"></a>`sense`

```sml
datatype sense =
    Minimize
  | Maximize
```

Optimization direction for linear, quadratic, conic, and nonlinear objectives.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-minimize"></a>`Minimize` |  | Minimize the objective value. |
| <a name="con-maximize"></a>`Maximize` |  | Maximize the objective value. |

### <a name="type-method"></a>`method`

```sml
datatype method =
    DualSimplex
  | PrimalSimplex
  | Sifting
  | Ipm
  | Auto
```

LP solver algorithm selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-dualsimplex"></a>`DualSimplex` |  | Dual revised simplex with steepest-edge pricing and sparse LU eta updates. |
| <a name="con-primalsimplex"></a>`PrimalSimplex` |  | Primal revised simplex with elastic Phase-I, steepest-edge pricing, and Harris ratio test. |
| <a name="con-sifting"></a>`Sifting` |  | Glop column-generation working-set sifting over dual simplex for wide LPs (`n >> m`). |
| <a name="con-ipm"></a>`Ipm` |  | Mehrotra predictor-corrector primal-dual IPM with Gondzio correctors. |
| <a name="con-auto"></a>`Auto` |  | Automatically selects [`DualSimplex`](#con-dualsimplex), [`Sifting`](#con-sifting), or [`Ipm`](#con-ipm) based on problem shape. |

### <a name="type-basis_status"></a>`basis_status`

```sml
datatype basis_status =
    Basic
  | AtLower
  | AtUpper
  | FreeSuperbasic
  | Fixed
```

Basis status of a structural variable or constraint slack at a basic solution.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-basic"></a>`Basic` |  | Variable or slack is in the optimal basis. |
| <a name="con-atlower"></a>`AtLower` |  | Nonbasic variable or slack fixed at its finite lower bound. |
| <a name="con-atupper"></a>`AtUpper` |  | Nonbasic variable or slack fixed at its finite upper bound. |
| <a name="con-freesuperbasic"></a>`FreeSuperbasic` |  | Nonbasic unbounded variable at zero or interior nonbasic IPM value. |
| <a name="con-fixed"></a>`Fixed` |  | Variable or constraint with equal finite lower and upper bounds. |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  sense : sense,
  c : RealVector.vector,
  objOffset : real,
  a : SparseMat.f64,
  rowLower : RealVector.vector,
  rowUpper : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector
}
```

Two-sided bounded sparse LP: `sense (c^T x + objOffset)` s.t. `rowLower <= A x <= rowUpper`, `colLower <= x <= colUpper`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.sense"></a>`sense` | `sense` | Optimization direction ([`Minimize`](#con-minimize) or [`Maximize`](#con-maximize)). |
| <a name="fld-problem.c"></a>`c` | `RealVector.vector` | Linear objective coefficients of length `n`. |
| <a name="fld-problem.objoffset"></a>`objOffset` | `real` | Constant additive objective term. |
| <a name="fld-problem.a"></a>`a` | `SparseMat.f64` | Sparse `[m, n]` linear constraint matrix. |
| <a name="fld-problem.rowlower"></a>`rowLower` | `RealVector.vector` | Row lower bounds of length `m` (`Real.negInf` for unbounded below). |
| <a name="fld-problem.rowupper"></a>`rowUpper` | `RealVector.vector` | Row upper bounds of length `m` (`Real.posInf` for unbounded above). |
| <a name="fld-problem.collower"></a>`colLower` | `RealVector.vector` | Variable lower bounds of length `n` (`Real.negInf` for unbounded below). |
| <a name="fld-problem.colupper"></a>`colUpper` | `RealVector.vector` | Variable upper bounds of length `n` (`Real.posInf` for unbounded above). |

### <a name="type-options"></a>`options`

```sml
type options = {
  method : method,
  presolve : bool,
  scale : bool,
  crossover : bool,
  tolFeas : real,
  tolOpt : real,
  tolGap : real,
  maxIter : int,
  refactorFreq : int,
  limits : OptLimits.t
}
```

Configuration options for LP presolve, equilibration, solver method, tolerances, and limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `method` | Solver engine ([`DualSimplex`](#con-dualsimplex), [`PrimalSimplex`](#con-primalsimplex), [`Sifting`](#con-sifting), [`Ipm`](#con-ipm), or [`Auto`](#con-auto)). |
| <a name="fld-options.presolve"></a>`presolve` | `bool` | Enable presolve reductions and exact primal/dual postsolve. |
| <a name="fld-options.scale"></a>`scale` | `bool` | Enable Ruiz row/column equilibration prior to solving. |
| <a name="fld-options.crossover"></a>`crossover` | `bool` | Polish an IPM solution to a basic vertex solution via dual simplex. |
| <a name="fld-options.tolfeas"></a>`tolFeas` | `real` | Primal feasibility tolerance (`> 0.0`). |
| <a name="fld-options.tolopt"></a>`tolOpt` | `real` | Dual feasibility / optimality tolerance (`> 0.0`). |
| <a name="fld-options.tolgap"></a>`tolGap` | `real` | Relative primal-dual gap tolerance for IPM (`> 0.0`). |
| <a name="fld-options.maxiter"></a>`maxIter` | `int` | Maximum simplex pivots or IPM iterations (`> 0`). |
| <a name="fld-options.refactorfreq"></a>`refactorFreq` | `int` | Basis refactorization period in revised simplex (`> 0`). |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension, nonzero, and iteration limits. |

### <a name="type-warm_basis"></a>`warm_basis`

```sml
type warm_basis = {
  colStatus : basis_status vector,
  rowStatus : basis_status vector
}
```

Prior variable and constraint slack basis statuses for warm-started simplex solves.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-warm_basis.colstatus"></a>`colStatus` | `basis_status vector` | Prior basis status for each structural variable (`0..n-1`). |
| <a name="fld-warm_basis.rowstatus"></a>`rowStatus` | `basis_status vector` | Prior basis status for each constraint slack (`0..m-1`). |

### <a name="type-ranging"></a>`ranging`

```sml
type ranging = {
  objLower : RealVector.vector,
  objUpper : RealVector.vector,
  rhsLower : RealVector.vector,
  rhsUpper : RealVector.vector
}
```

Exact basis-preserving objective and RHS sensitivity intervals.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ranging.objlower"></a>`objLower` | `RealVector.vector` | Minimum `c[j]` preserving current optimal basis (`Real.negInf` if unbounded). |
| <a name="fld-ranging.objupper"></a>`objUpper` | `RealVector.vector` | Maximum `c[j]` preserving current optimal basis (`Real.posInf` if unbounded). |
| <a name="fld-ranging.rhslower"></a>`rhsLower` | `RealVector.vector` | Minimum shift in active RHS `i` preserving basis feasibility. |
| <a name="fld-ranging.rhsupper"></a>`rhsUpper` | `RealVector.vector` | Maximum shift in active RHS `i` preserving basis feasibility. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  objVal : real,
  x : RealVector.vector,
  y : RealVector.vector,
  z : RealVector.vector,
  rowActivity : RealVector.vector,
  colStatus : basis_status vector,
  rowStatus : basis_status vector,
  primalRes : real,
  dualRes : real,
  dualityGap : real,
  iterations : int,
  presolveElimRows : int,
  presolveElimCols : int,
  infeasibleRay : RealVector.vector option,
  unboundedRay : RealVector.vector option
}
```

Complete LP primal/dual solution, residuals, basis status, and infeasibility/unbounded rays.

For [`Minimize`](#con-minimize), dual multipliers satisfy `A^T y + z = c` with `y[i] >= 0`
at active `rowLower`, `y[i] <= 0` at active `rowUpper`, `z[j] >= 0` at
active `colLower`, and `z[j] <= 0` at active `colUpper`. For [`Maximize`](#con-maximize),
`y` and `z` are negated so `A^T y + z = c` holds with positive shadow prices
on upper bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.objval"></a>`objVal` | `real` | Objective value `c^T x + objOffset` at `x`. |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Primal variable vector of length `n`. |
| <a name="fld-solution.y"></a>`y` | `RealVector.vector` | Row dual shadow prices of length `m`. |
| <a name="fld-solution.z"></a>`z` | `RealVector.vector` | Variable reduced costs of length `n`. |
| <a name="fld-solution.rowactivity"></a>`rowActivity` | `RealVector.vector` | Constraint activities `A x` of length `m`. |
| <a name="fld-solution.colstatus"></a>`colStatus` | `basis_status vector` | Basis status for each variable (`0..n-1`). |
| <a name="fld-solution.rowstatus"></a>`rowStatus` | `basis_status vector` | Basis status for each constraint slack (`0..m-1`). |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Maximum primal bound/constraint violation. |
| <a name="fld-solution.dualres"></a>`dualRes` | `real` | Maximum dual stationarity violation `\|\|A^T y + z - c\|\|_inf`. |
| <a name="fld-solution.dualitygap"></a>`dualityGap` | `real` | Relative primal-dual objective gap. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Total simplex pivots or IPM iterations performed. |
| <a name="fld-solution.presolveelimrows"></a>`presolveElimRows` | `int` | Number of constraints eliminated by presolve. |
| <a name="fld-solution.presolveelimcols"></a>`presolveElimCols` | `int` | Number of variables eliminated by presolve. |
| <a name="fld-solution.infeasibleray"></a>`infeasibleRay` | `RealVector.vector option` | Farkas ray `y` certifying [`Infeasible`](#con-infeasible) when available. |
| <a name="fld-solution.unboundedray"></a>`unboundedRay` | `RealVector.vector option` | Recession ray `d` certifying [`Unbounded`](#con-unbounded) when available. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default LP options ([`Auto`](#con-auto), presolve/scale/crossover enabled, `tol = 1e~8`, `maxIter = 5000`).

### <a name="val-statustostring"></a>`statusToString`

```sml
val statusToString : status -> string
```

`statusToString st` returns a human-readable string label for termination status `st`.

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves sparse linear program `prob` under options `opts`.

**Equivalents** NAG `e04mt` / `e04mf`; SciPy `scipy.optimize.linprog`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-solvedense"></a>`solveDense`

```sml
val solveDense : options -> {
  sense : sense,
  c : RealVector.vector,
  a : Tensor.f64,
  rowLower : RealVector.vector,
  rowUpper : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector
} -> solution
```

`solveDense opts spec` converts dense `[m, n]` constraint matrix `a` to sparse form and solves the LP.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid shapes, non-finite inputs, options, or limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvedense.sense"></a>`sense` | `sense` |  |
| <a name="fld-solvedense.c"></a>`c` | `RealVector.vector` |  |
| <a name="fld-solvedense.a"></a>`a` | `Tensor.f64` |  |
| <a name="fld-solvedense.rowlower"></a>`rowLower` | `RealVector.vector` |  |
| <a name="fld-solvedense.rowupper"></a>`rowUpper` | `RealVector.vector` |  |
| <a name="fld-solvedense.collower"></a>`colLower` | `RealVector.vector` |  |
| <a name="fld-solvedense.colupper"></a>`colUpper` | `RealVector.vector` |  |

### <a name="val-sensitivity"></a>`sensitivity`

```sml
val sensitivity : problem * solution -> ranging
```

`sensitivity (prob, sol)` computes exact allowable objective and RHS ranges around optimal basic `sol`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `ShapeMismatch`, or `SingularKkt`) if `sol` is not optimal or lacks a valid basis.

### <a name="val-solvewarmstart"></a>`solveWarmStart`

```sml
val solveWarmStart : options -> warm_basis option -> problem -> solution
```

`solveWarmStart opts basisOpt prob` solves `prob` reusing prior basis `basisOpt` when compatible.

Falls back smoothly to a fresh crash basis if `basisOpt` is `NONE`, has
mismatched dimensions, or induces a rank-deficient basis matrix.

**Equivalents** Google OR-Tools `Glop` incremental simplex warm-start.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-decompose"></a>`decompose`

```sml
val decompose : problem -> {blocks : (int vector * int vector * problem) list}
```

`decompose prob` partitions `prob` into independent variable-constraint connected blocks.

Uses bipartite union-find over the sparsity pattern of `a`, returning
`(colIndices, rowIndices, subProblem)` for each connected component.

**Equivalents** Google OR-Tools `LPDecomposer`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decompose.blocks"></a>`blocks` | `(int vector * int vector * problem) list` |  |

### <a name="val-solvedecomposed"></a>`solveDecomposed`

```sml
val solveDecomposed : options -> problem -> solution
```

`solveDecomposed opts prob` decomposes `prob` into independent blocks and stitches their solutions.

Solves each block independently via [`solve`](#val-solve), combining primal/dual vectors,
basis statuses, and objective values, or propagating [`Infeasible`](#con-infeasible) /
[`Unbounded`](#con-unbounded) certificates.

**Equivalents** Google OR-Tools `LPDecomposer` independent block solve.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_MODEL`](../sig/OPT_MODEL.md), `SPARSE_LU`, `SPARSE_LDLT`

---

<sub>Generated by runedoc from lib/math/opt/opt\_lp\_sig.sml; do not edit.</sub>
