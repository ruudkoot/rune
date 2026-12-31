# signature OPT_PDLP

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_PDLP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_pdlp\_sig.sml](../../../../../lib/math/opt/opt_pdlp_sig.sml) |

## Synopsis

```sml
signature OPT_PDLP
structure OptPdlp :> OPT_PDLP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptPdlp`](../str/OptPdlp.md) | Matrix-free first-order Primal-Dual Hybrid Gradient (PDLP) solver for sparse linear programs and diagonal convex quadratic programs: alternating Ruiz L-infinity equilibration and Pock-Chambolle diagonal rescaling, Chambolle-Pock primal-dual steps with exact diagonal-QP and two-sided-bound proximal operators, adaptive / Malitsky-Pock / constant step-size rules, adaptive and fixed restarts with smoothed primal-weight updates, optional Halpern anchoring, L2 / LInf / componentwise termination norms, and certified Farkas and recession rays. | [lib/math/opt/opt\_pdlp.sml](../../../../../lib/math/opt/opt_pdlp.sml) |

Matrix-free first-order Primal-Dual Hybrid Gradient (PDLP) solver for sparse
linear programs and diagonal convex quadratic programs.

Solves general two-sided bounded sparse LPs and diagonal convex QPs using
Chambolle-Pock primal-dual iterations over matrix-free CSR/CSC SpMV without
matrix factorization. Supports Ruiz L-infinity and Pock-Chambolle diagonal
rescaling, adaptive and Malitsky-Pock line searches, adaptive and fixed
restarts with primal-weight updates, optional Halpern anchoring, all three
OR-Tools optimality norms, and certified Farkas and recession rays.

**Equivalents** Google OR-Tools v10.0 `ortools/pdlp`
(`PrimalDualHybridGradient`, `QuadraticProgram`,
`PrimalDualHybridGradientParams`).

## Interface

<pre>
signature OPT_PDLP =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-optimality_norm">optimality_norm</a> =
      <a href="#con-l2">L2</a>
    | <a href="#con-linf">LInf</a>
    | <a href="#con-linfcomponentwise">LInfComponentwise</a>
  datatype <a href="#type-step_rule">step_rule</a> =
      <a href="#con-adaptivelinesearch">AdaptiveLinesearch</a>
    | <a href="#con-malitskypock">MalitskyPock</a>
    | <a href="#con-constantstep">ConstantStep</a>
  datatype <a href="#type-restart_scheme">restart_scheme</a> =
      <a href="#con-adaptiverestart">AdaptiveRestart</a>
    | <a href="#con-fixedfrequency">FixedFrequency</a> of int
    | <a href="#con-norestart">NoRestart</a>
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.sense">sense</a> : sense,
    <a href="#fld-problem.q">q</a> : RealVector.vector option,
    <a href="#fld-problem.c">c</a> : RealVector.vector,
    <a href="#fld-problem.objoffset">objOffset</a> : real,
    <a href="#fld-problem.a">a</a> : SparseMat.f64,
    <a href="#fld-problem.rowlower">rowLower</a> : RealVector.vector,
    <a href="#fld-problem.rowupper">rowUpper</a> : RealVector.vector,
    <a href="#fld-problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-problem.colupper">colUpper</a> : RealVector.vector
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.norm">norm</a> : optimality_norm,
    <a href="#fld-options.epsprimalabs">epsPrimalAbs</a> : real,
    <a href="#fld-options.epsprimalrel">epsPrimalRel</a> : real,
    <a href="#fld-options.epsdualabs">epsDualAbs</a> : real,
    <a href="#fld-options.epsdualrel">epsDualRel</a> : real,
    <a href="#fld-options.epsgapabs">epsGapAbs</a> : real,
    <a href="#fld-options.epsgaprel">epsGapRel</a> : real,
    <a href="#fld-options.epsprimalinfeas">epsPrimalInfeas</a> : real,
    <a href="#fld-options.epsdualinfeas">epsDualInfeas</a> : real,
    <a href="#fld-options.steprule">stepRule</a> : step_rule,
    <a href="#fld-options.restartscheme">restartScheme</a> : restart_scheme,
    <a href="#fld-options.ruiziters">ruizIters</a> : int,
    <a href="#fld-options.usepockchambolle">usePockChambolle</a> : bool,
    <a href="#fld-options.pockchambollealpha">pockChambolleAlpha</a> : real,
    <a href="#fld-options.halpernweight">halpernWeight</a> : real,
    <a href="#fld-options.maxiter">maxIter</a> : int,
    <a href="#fld-options.maxkktpasses">maxKktPasses</a> : int,
    <a href="#fld-options.checkinterval">checkInterval</a> : int,
    <a href="#fld-options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.objval">objVal</a> : real,
    <a href="#fld-solution.dualobjval">dualObjVal</a> : real,
    <a href="#fld-solution.x">x</a> : RealVector.vector,
    <a href="#fld-solution.y">y</a> : RealVector.vector,
    <a href="#fld-solution.reducedcosts">reducedCosts</a> : RealVector.vector,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.dualres">dualRes</a> : real,
    <a href="#fld-solution.dualitygap">dualityGap</a> : real,
    <a href="#fld-solution.iterations">iterations</a> : int,
    <a href="#fld-solution.kktpasses">kktPasses</a> : int,
    <a href="#fld-solution.restarts">restarts</a> : int,
    <a href="#fld-solution.infeasibleray">infeasibleRay</a> : RealVector.vector option,
    <a href="#fld-solution.unboundedray">unboundedRay</a> : RealVector.vector option
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-solvefromstart">solveFromStart</a> : options -&gt; {<a href="#fld-solvefromstart.x0">x0</a> : RealVector.vector, <a href="#fld-solvefromstart.y0">y0</a> : RealVector.vector} -&gt; problem -&gt; solution
  val <a href="#val-solvelp">solveLp</a> : options -&gt; OptLp.problem -&gt; solution
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype OptLp.status
```

Algebraic solver termination outcome shared with [`OptLp.status`](../sig/OPT_LP.md#type-status).

### <a name="type-sense"></a>`sense`

```sml
datatype sense = datatype OptLp.sense
```

Optimization direction shared with [`OptLp.sense`](../sig/OPT_LP.md#type-sense).

### <a name="type-optimality_norm"></a>`optimality_norm`

```sml
datatype optimality_norm =
    L2
  | LInf
  | LInfComponentwise
```

Norm used to evaluate primal and dual optimality residuals.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-l2"></a>`L2` |  | Euclidean L2 norm matching OR-Tools `OPTIMALITY_NORM_L2`. |
| <a name="con-linf"></a>`LInf` |  | Infinity norm matching OR-Tools `OPTIMALITY_NORM_L_INF`. |
| <a name="con-linfcomponentwise"></a>`LInfComponentwise` |  | Componentwise relative infinity norm matching `OPTIMALITY_NORM_L_INF_COMPONENTWISE`. |

### <a name="type-step_rule"></a>`step_rule`

```sml
datatype step_rule =
    AdaptiveLinesearch
  | MalitskyPock
  | ConstantStep
```

Step-size update strategy for PDHG iterations.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-adaptivelinesearch"></a>`AdaptiveLinesearch` |  | Adaptive step-size heuristic from Applegate et al. (2021). |
| <a name="con-malitskypock"></a>`MalitskyPock` |  | Backtracking line search from Malitsky and Pock (2016). |
| <a name="con-constantstep"></a>`ConstantStep` |  | Fixed step size derived from power-iteration estimate of `\|\|A\|\|_2`. |

### <a name="type-restart_scheme"></a>`restart_scheme`

```sml
datatype restart_scheme =
    AdaptiveRestart
  | FixedFrequency of int
  | NoRestart
```

Restart policy governing ergodic-average resets and primal-weight updates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-adaptiverestart"></a>`AdaptiveRestart` |  | Adaptive KKT-decay and artificial restart heuristic. |
| <a name="con-fixedfrequency"></a>`FixedFrequency` | `int` | Deterministic restart every `k` iterations (`k > 0`). |
| <a name="con-norestart"></a>`NoRestart` |  | Disables restarts and maintains a continuous ergodic average. |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  sense : sense,
  q : RealVector.vector option,
  c : RealVector.vector,
  objOffset : real,
  a : SparseMat.f64,
  rowLower : RealVector.vector,
  rowUpper : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector
}
```

Two-sided bounded sparse LP or diagonal convex QP problem specification.

Represents `sense (0.5 * sum_j q_j x_j^2 + c^T x + objOffset)` subject to
`rowLower <= A x <= rowUpper` and `colLower <= x <= colUpper`. Supplying
`q = NONE` specifies a pure linear program; when `q = SOME qVec`, convexity
requires `qVec[j] >= 0.0` for `Minimize` and `qVec[j] <= 0.0` for
`Maximize`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-problem.q"></a>`q` | `RealVector.vector option` | Optional diagonal quadratic coefficients of length `n` (`NONE` for LP). |
| <a name="fld-problem.c"></a>`c` | `RealVector.vector` | Linear objective coefficients of length `n`. |
| <a name="fld-problem.objoffset"></a>`objOffset` | `real` | Constant additive objective term. |
| <a name="fld-problem.a"></a>`a` | `SparseMat.f64` | Sparse `[m, n]` linear constraint matrix. |
| <a name="fld-problem.rowlower"></a>`rowLower` | `RealVector.vector` | Row lower bounds of length `m` (`Real.negInf` if unbounded below). |
| <a name="fld-problem.rowupper"></a>`rowUpper` | `RealVector.vector` | Row upper bounds of length `m` (`Real.posInf` if unbounded above). |
| <a name="fld-problem.collower"></a>`colLower` | `RealVector.vector` | Variable lower bounds of length `n` (`Real.negInf` if unbounded below). |
| <a name="fld-problem.colupper"></a>`colUpper` | `RealVector.vector` | Variable upper bounds of length `n` (`Real.posInf` if unbounded above). |

### <a name="type-options"></a>`options`

```sml
type options = {
  norm : optimality_norm,
  epsPrimalAbs : real,
  epsPrimalRel : real,
  epsDualAbs : real,
  epsDualRel : real,
  epsGapAbs : real,
  epsGapRel : real,
  epsPrimalInfeas : real,
  epsDualInfeas : real,
  stepRule : step_rule,
  restartScheme : restart_scheme,
  ruizIters : int,
  usePockChambolle : bool,
  pockChambolleAlpha : real,
  halpernWeight : real,
  maxIter : int,
  maxKktPasses : int,
  checkInterval : int,
  limits : OptLimits.t
}
```

Configuration parameters for PDLP tolerances, scaling, step rule, restarts, and limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.norm"></a>`norm` | `optimality_norm` | Optimality norm ([`L2`](#con-l2), [`LInf`](#con-linf), or [`LInfComponentwise`](#con-linfcomponentwise)). |
| <a name="fld-options.epsprimalabs"></a>`epsPrimalAbs` | `real` | Absolute primal residual tolerance (`>= 0.0`). |
| <a name="fld-options.epsprimalrel"></a>`epsPrimalRel` | `real` | Relative primal residual tolerance (`>= 0.0`). |
| <a name="fld-options.epsdualabs"></a>`epsDualAbs` | `real` | Absolute dual residual tolerance (`>= 0.0`). |
| <a name="fld-options.epsdualrel"></a>`epsDualRel` | `real` | Relative dual residual tolerance (`>= 0.0`). |
| <a name="fld-options.epsgapabs"></a>`epsGapAbs` | `real` | Absolute primal-dual objective gap tolerance (`>= 0.0`). |
| <a name="fld-options.epsgaprel"></a>`epsGapRel` | `real` | Relative primal-dual objective gap tolerance (`>= 0.0`). |
| <a name="fld-options.epsprimalinfeas"></a>`epsPrimalInfeas` | `real` | Dual-ray tolerance for certifying primal infeasibility (`>= 0.0`). |
| <a name="fld-options.epsdualinfeas"></a>`epsDualInfeas` | `real` | Primal-ray tolerance for certifying dual infeasibility (`>= 0.0`). |
| <a name="fld-options.steprule"></a>`stepRule` | `step_rule` | PDHG step-size rule ([`AdaptiveLinesearch`](#con-adaptivelinesearch), [`MalitskyPock`](#con-malitskypock), or [`ConstantStep`](#con-constantstep)). |
| <a name="fld-options.restartscheme"></a>`restartScheme` | `restart_scheme` | Restart scheme ([`AdaptiveRestart`](#con-adaptiverestart), `FixedFrequency k`, or [`NoRestart`](#con-norestart)). |
| <a name="fld-options.ruiziters"></a>`ruizIters` | `int` | Number of alternating Ruiz L-infinity equilibration passes (`>= 0`). |
| <a name="fld-options.usepockchambolle"></a>`usePockChambolle` | `bool` | Enable Pock-Chambolle diagonal rescaling after Ruiz equilibration. |
| <a name="fld-options.pockchambollealpha"></a>`pockChambolleAlpha` | `real` | Exponent `alpha` in `[0.0, 2.0]` for Pock-Chambolle rescaling. |
| <a name="fld-options.halpernweight"></a>`halpernWeight` | `real` | Halpern anchor weight in `[0.0, 1.0]` (`0.0` disables anchoring). |
| <a name="fld-options.maxiter"></a>`maxIter` | `int` | Maximum number of PDHG iterations (`> 0`). |
| <a name="fld-options.maxkktpasses"></a>`maxKktPasses` | `int` | Maximum number of full KKT matrix passes (`> 0`). |
| <a name="fld-options.checkinterval"></a>`checkInterval` | `int` | Iteration period between termination and adaptive-restart checks (`> 0`). |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension, nonzero, and iteration resource bounds. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  objVal : real,
  dualObjVal : real,
  x : RealVector.vector,
  y : RealVector.vector,
  reducedCosts : RealVector.vector,
  primalRes : real,
  dualRes : real,
  dualityGap : real,
  iterations : int,
  kktPasses : int,
  restarts : int,
  infeasibleRay : RealVector.vector option,
  unboundedRay : RealVector.vector option
}
```

Primal-dual PDLP solution record with residuals, work counters, and rays.

For `Minimize`, reduced costs satisfy `q * x + c - A^T y - reducedCosts = 0`
with `y[i] >= 0` at active `rowLower` and `y[i] <= 0` at active `rowUpper`.
For `Maximize`, `y` and `reducedCosts` are negated so the same stationarity
relation holds with positive shadow prices on upper bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.objval"></a>`objVal` | `real` | Primal objective value at `x`. |
| <a name="fld-solution.dualobjval"></a>`dualObjVal` | `real` | Dual objective value at `(x, y)`. |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Primal variable vector of length `n`. |
| <a name="fld-solution.y"></a>`y` | `RealVector.vector` | Dual constraint multiplier vector of length `m`. |
| <a name="fld-solution.reducedcosts"></a>`reducedCosts` | `RealVector.vector` | Reduced cost vector `q * x + c - A^T y` of length `n`. |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Primal residual measured under the configured optimality norm. |
| <a name="fld-solution.dualres"></a>`dualRes` | `real` | Dual residual measured under the configured optimality norm. |
| <a name="fld-solution.dualitygap"></a>`dualityGap` | `real` | Relative primal-dual objective gap `\|P - D\| / (1 + \|P\| + \|D\|)`. |
| <a name="fld-solution.iterations"></a>`iterations` | `int` | Total accepted PDHG iterations performed. |
| <a name="fld-solution.kktpasses"></a>`kktPasses` | `int` | Total KKT matrix passes including rejected line-search steps. |
| <a name="fld-solution.restarts"></a>`restarts` | `int` | Total number of restarts executed. |
| <a name="fld-solution.infeasibleray"></a>`infeasibleRay` | `RealVector.vector option` | Unit L-infinity Farkas dual ray certifying `Infeasible`. |
| <a name="fld-solution.unboundedray"></a>`unboundedRay` | `RealVector.vector option` | Unit L-infinity recession ray certifying `Unbounded`. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default PDLP options ([`L2`](#con-l2), `1e~6` tolerances, [`AdaptiveLinesearch`](#con-adaptivelinesearch), [`AdaptiveRestart`](#con-adaptiverestart), 10 Ruiz passes).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves sparse LP or diagonal convex QP `prob` from a projected zero start.

**Equivalents** Google OR-Tools `operations_research::pdlp::PrimalDualHybridGradient`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`,
`NonFiniteInput`, `NonConvexProblem`, or `LimitExceeded`).

### <a name="val-solvefromstart"></a>`solveFromStart`

```sml
val solveFromStart : options -> {x0 : RealVector.vector, y0 : RealVector.vector} -> problem -> solution
```

`solveFromStart opts {x0, y0} prob` solves `prob` warm-started from projected `(x0, y0)`.

Initial vectors are projected onto primal variable bounds and the dual cone
before rescaling and iteration.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`,
`NonFiniteInput`, `NonConvexProblem`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvefromstart.x0"></a>`x0` | `RealVector.vector` |  |
| <a name="fld-solvefromstart.y0"></a>`y0` | `RealVector.vector` |  |

### <a name="val-solvelp"></a>`solveLp`

```sml
val solveLp : options -> OptLp.problem -> solution
```

`solveLp opts prob` solves pure linear program `prob` using PDLP.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`,
`NonFiniteInput`, or `LimitExceeded`).

## See also

[`OPT_LP`](../sig/OPT_LP.md), [`OPT_QP`](../sig/OPT_QP.md), [`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), `SPARSE_MAT`

---

<sub>Generated by runedoc from lib/math/opt/opt\_pdlp\_sig.sml; do not edit.</sub>
