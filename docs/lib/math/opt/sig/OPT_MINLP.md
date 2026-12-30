# signature OPT_MINLP

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_MINLP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 11 of 11 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_minlp\_sig.sml](../../../../../lib/math/opt/opt_minlp_sig.sml) |

## Synopsis

```sml
signature OPT_MINLP
structure OptMinlp :> OPT_MINLP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptMinlp`](../str/OptMinlp.md) | Mixed-Integer Nonlinear Programming (MINLP) solvers: Duran-Grossmann Outer Approximation ([`outerApprox`](#val-outerapprox)) and Nonlinear Branch-and-Bound ([`branchAndBound`](#val-branchandbound)). | [lib/math/opt/opt\_minlp.sml](../../../../../lib/math/opt/opt_minlp.sml) |

Mixed-Integer Nonlinear Programming (MINLP) solvers combining Duran-Grossmann
Outer Approximation ([`OuterApprox`](#con-outerapprox), alternating [`OptMilp`](../str/OptMilp.md) master problems and
[`OptNlp`](../str/OptNlp.md) continuous subproblems) with Nonlinear Branch-and-Bound
([`BranchAndBound`](#con-branchandbound), for general and non-convex MINLPs).

**Equivalents** NAG Mark 31.1 `H` (`h02da` MINLP); `Bonmin` (`B-OA`, `B-BB`);
Duran &amp; Grossmann (1986).

## Interface

<pre>
signature OPT_MINLP =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-var_kind">var_kind</a> = datatype OptMilp.var_kind
  datatype <a href="#type-method">method</a> =
      <a href="#con-outerapprox">OuterApprox</a>
    | <a href="#con-branchandbound">BranchAndBound</a>
    | <a href="#con-auto">Auto</a>
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.sense">sense</a> : sense,
    <a href="#fld-problem.n">n</a> : int,
    <a href="#fld-problem.m">m</a> : int,
    <a href="#fld-problem.x0">x0</a> : RealVector.vector,
    <a href="#fld-problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-problem.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-problem.varkinds">varKinds</a> : var_kind vector,
    <a href="#fld-problem.conlower">conLower</a> : RealVector.vector,
    <a href="#fld-problem.conupper">conUpper</a> : RealVector.vector,
    <a href="#fld-problem.evalobj">evalObj</a> : RealVector.vector -&gt; real,
    <a href="#fld-problem.evalgrad">evalGrad</a> : (RealVector.vector -&gt; RealVector.vector) option,
    <a href="#fld-problem.evalcon">evalCon</a> : (RealVector.vector -&gt; RealVector.vector) option,
    <a href="#fld-problem.evaljac">evalJac</a> : (RealVector.vector -&gt; SparseMat.f64) option,
    <a href="#fld-problem.evalhesslag">evalHessLag</a> : (RealVector.vector * real * RealVector.vector -&gt; SparseMat.f64) option,
    <a href="#fld-problem.lina">linA</a> : SparseMat.f64 option,
    <a href="#fld-problem.linlower">linLower</a> : RealVector.vector option,
    <a href="#fld-problem.linupper">linUpper</a> : RealVector.vector option
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.method">method</a> : method,
    <a href="#fld-options.tolint">tolInt</a> : real,
    <a href="#fld-options.tolfeas">tolFeas</a> : real,
    <a href="#fld-options.tolgap">tolGap</a> : real,
    <a href="#fld-options.maxnodes">maxNodes</a> : int,
    <a href="#fld-options.nlpoptions">nlpOptions</a> : OptNlp.options,
    <a href="#fld-options.milpoptions">milpOptions</a> : OptMilp.options,
    <a href="#fld-options.limits">limits</a> : OptLimits.t
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.bestobj">bestObj</a> : real,
    <a href="#fld-solution.bestbound">bestBound</a> : real,
    <a href="#fld-solution.gap">gap</a> : real,
    <a href="#fld-solution.x">x</a> : RealVector.vector,
    <a href="#fld-solution.primalres">primalRes</a> : real,
    <a href="#fld-solution.nodesexplored">nodesExplored</a> : int,
    <a href="#fld-solution.nlpsolves">nlpSolves</a> : int,
    <a href="#fld-solution.milpsolves">milpSolves</a> : int
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-outerapprox">outerApprox</a> : options -&gt; problem -&gt; solution
  val <a href="#val-branchandbound">branchAndBound</a> : options -&gt; problem -&gt; solution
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

Optimization direction shared with [`OptLp.sense`](../sig/OPT_LP.md#type-sense).

### <a name="type-var_kind"></a>`var_kind`

```sml
datatype var_kind = datatype OptMilp.var_kind
```

Variable integrality kind shared with [`OptMilp.var_kind`](../sig/OPT_MILP.md#type-var_kind).

### <a name="type-method"></a>`method`

```sml
datatype method =
    OuterApprox
  | BranchAndBound
  | Auto
```

MINLP solution algorithm selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-outerapprox"></a>`OuterApprox` |  | Duran-Grossmann Outer Approximation alternating [`OptMilp`](../str/OptMilp.md) and [`OptNlp`](../str/OptNlp.md). |
| <a name="con-branchandbound"></a>`BranchAndBound` |  | Nonlinear Branch-and-Bound over continuous [`OptNlp`](../str/OptNlp.md) relaxations. |
| <a name="con-auto"></a>`Auto` |  | Automatically selects [`OuterApprox`](#con-outerapprox) or [`BranchAndBound`](#con-branchandbound). |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  sense : sense,
  n : int,
  m : int,
  x0 : RealVector.vector,
  colLower : RealVector.vector,
  colUpper : RealVector.vector,
  varKinds : var_kind vector,
  conLower : RealVector.vector,
  conUpper : RealVector.vector,
  evalObj : RealVector.vector -> real,
  evalGrad : (RealVector.vector -> RealVector.vector) option,
  evalCon : (RealVector.vector -> RealVector.vector) option,
  evalJac : (RealVector.vector -> SparseMat.f64) option,
  evalHessLag : (RealVector.vector * real * RealVector.vector -> SparseMat.f64) option,
  linA : SparseMat.f64 option,
  linLower : RealVector.vector option,
  linUpper : RealVector.vector option
}
```

Mixed-integer nonlinear programming problem specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-problem.n"></a>`n` | `int` | Total number of variables (`>= 0`). |
| <a name="fld-problem.m"></a>`m` | `int` | Number of nonlinear constraints `c(x)` (`>= 0`). |
| <a name="fld-problem.x0"></a>`x0` | `RealVector.vector` | Initial starting point of length `n`. |
| <a name="fld-problem.collower"></a>`colLower` | `RealVector.vector` | Variable lower bounds of length `n`. |
| <a name="fld-problem.colupper"></a>`colUpper` | `RealVector.vector` | Variable upper bounds of length `n`. |
| <a name="fld-problem.varkinds"></a>`varKinds` | `var_kind vector` | Variable integrality kinds (`0..n-1`). |
| <a name="fld-problem.conlower"></a>`conLower` | `RealVector.vector` | Nonlinear constraint lower bounds of length `m`. |
| <a name="fld-problem.conupper"></a>`conUpper` | `RealVector.vector` | Nonlinear constraint upper bounds of length `m`. |
| <a name="fld-problem.evalobj"></a>`evalObj` | `RealVector.vector -> real` | Objective function `f(x)`. |
| <a name="fld-problem.evalgrad"></a>`evalGrad` | `(RealVector.vector -> RealVector.vector) option` | Optional analytic gradient `grad f(x)`. |
| <a name="fld-problem.evalcon"></a>`evalCon` | `(RealVector.vector -> RealVector.vector) option` | Optional nonlinear constraint map `c(x)`. |
| <a name="fld-problem.evaljac"></a>`evalJac` | `(RealVector.vector -> SparseMat.f64) option` | Optional sparse `[m, n]` Jacobian `J(x)`. |
| <a name="fld-problem.evalhesslag"></a>`evalHessLag` | `(RealVector.vector * real * RealVector.vector -> SparseMat.f64) option` |  |
| <a name="fld-problem.lina"></a>`linA` | `SparseMat.f64 option` | Optional sparse `[n, n]` Lagrangian Hessian.<br><br>Optional `[mLin, n]` linear constraints. |
| <a name="fld-problem.linlower"></a>`linLower` | `RealVector.vector option` | Optional linear constraint lower bounds. |
| <a name="fld-problem.linupper"></a>`linUpper` | `RealVector.vector option` | Optional linear constraint upper bounds. |

### <a name="type-options"></a>`options`

```sml
type options = {
  method : method,
  tolInt : real,
  tolFeas : real,
  tolGap : real,
  maxNodes : int,
  nlpOptions : OptNlp.options,
  milpOptions : OptMilp.options,
  limits : OptLimits.t
}
```

Configuration options for MINLP solvers.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.method"></a>`method` | `method` | Solver strategy ([`OuterApprox`](#con-outerapprox), [`BranchAndBound`](#con-branchandbound), or [`Auto`](#con-auto)). |
| <a name="fld-options.tolint"></a>`tolInt` | `real` | Integrality tolerance (`> 0.0`, default `1e~5`). |
| <a name="fld-options.tolfeas"></a>`tolFeas` | `real` | Primal constraint feasibility tolerance (`> 0.0`). |
| <a name="fld-options.tolgap"></a>`tolGap` | `real` | Relative optimality gap tolerance (`>= 0.0`). |
| <a name="fld-options.maxnodes"></a>`maxNodes` | `int` | Maximum B&amp;B nodes or OA major iterations (`> 0`, capped by `limits.maxBbNodes`). |
| <a name="fld-options.nlpoptions"></a>`nlpOptions` | `OptNlp.options` | Underlying continuous NLP solver configuration. |
| <a name="fld-options.milpoptions"></a>`milpOptions` | `OptMilp.options` | Underlying MILP master solver configuration (for [`OuterApprox`](#con-outerapprox)). |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension, iteration, and node limits. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  bestObj : real,
  bestBound : real,
  gap : real,
  x : RealVector.vector,
  primalRes : real,
  nodesExplored : int,
  nlpSolves : int,
  milpSolves : int
}
```

MINLP solution record reporting incumbent, dual bound, relative gap, and subproblem counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solution.bestobj"></a>`bestObj` | `real` | Best integer-feasible objective value found. |
| <a name="fld-solution.bestbound"></a>`bestBound` | `real` | Best lower/upper dual bound from relaxations or OA master. |
| <a name="fld-solution.gap"></a>`gap` | `real` | Relative optimality gap `\|bestObj - bestBound\| / max(1.0, \|bestObj\|)`. |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Best integer-feasible solution vector of length `n`. |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Maximum constraint, bound, or integrality violation at `x`. |
| <a name="fld-solution.nodesexplored"></a>`nodesExplored` | `int` | Total B&amp;B nodes or OA outer iterations executed. |
| <a name="fld-solution.nlpsolves"></a>`nlpSolves` | `int` | Total continuous [`OptNlp`](../str/OptNlp.md) subproblems solved. |
| <a name="fld-solution.milpsolves"></a>`milpSolves` | `int` | Total [`OptMilp`](../str/OptMilp.md) master problems solved. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default MINLP options ([`Auto`](#con-auto), `tolInt = 1e~5`, `tolFeas = 1e~6`, `tolGap = 1e~5`, `maxNodes = 500`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves MINLP `prob` via Outer Approximation or Nonlinear Branch-and-Bound.

**Equivalents** NAG `h02da` (`nag_mip_minlp`); `Bonmin`.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-outerapprox"></a>`outerApprox`

```sml
val outerApprox : options -> problem -> solution
```

`outerApprox opts prob` solves convex MINLP `prob` via Duran-Grossmann Outer Approximation.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid configuration, model, non-finite inputs, or limits.

### <a name="val-branchandbound"></a>`branchAndBound`

```sml
val branchAndBound : options -> problem -> solution
```

`branchAndBound opts prob` solves general or non-convex MINLP `prob` via Nonlinear Branch-and-Bound.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) on invalid configuration, model, non-finite inputs, or limits.

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_MILP`](../sig/OPT_MILP.md), [`OPT_NLP`](../sig/OPT_NLP.md), [`OPT_MODEL`](../sig/OPT_MODEL.md)

---

<sub>Generated by runedoc from lib/math/opt/opt\_minlp\_sig.sml; do not edit.</sub>
