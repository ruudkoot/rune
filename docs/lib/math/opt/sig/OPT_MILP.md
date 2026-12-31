# signature OPT_MILP

[Mathematical Optimization and Operations Research](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **OPT_MILP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/opt/opt\_milp\_sig.sml](../../../../../lib/math/opt/opt_milp_sig.sml) |

## Synopsis

```sml
signature OPT_MILP
structure OptMilp :> OPT_MILP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OptMilp`](../str/OptMilp.md) | Sparse Branch-and-Cut MILP solver over [`OptLp`](../str/OptLp.md): \- Presolve domain propagation and integer bound tightening, \- Root cutting planes: Gomory Mixed-Integer (GMI) cuts from exact simplex   basis tableau, Mixed-Integer Rounding (MIR) cuts, and knapsack cover cuts, \- Primal heuristics: guided rounding + feasibility pump, \- Branch-and-bound with pseudocost + strong branching and best-bound + diving   node selection, strictly capped by `maxBbNodes` in [`OptLimits.t`](../sig/OPT_LIMITS.md#type-t). | [lib/math/opt/opt\_milp.sml](../../../../../lib/math/opt/opt_milp.sml) |

Sparse Branch-and-Cut Mixed-Integer Linear Programming (MILP) solver over
[`OptLp`](../str/OptLp.md) featuring domain-propagation presolve, Gomory Mixed-Integer (GMI),
Mixed-Integer Rounding (MIR), and knapsack cover cutting planes, pseudocost
and strong branching, best-bound + diving node selection, primal rounding
and feasibility-pump heuristics, and strict `maxBbNodes` limits in [`OptLimits.t`](../sig/OPT_LIMITS.md#type-t).

**Equivalents** NAG Mark 31.1 `H` (`h02bk` sparse MILP); SciPy
`scipy.optimize.milp` (`HiGHS`); COIN-OR `CBC`.

## Interface

<pre>
signature OPT_MILP =
sig
  datatype <a href="#type-status">status</a> = datatype OptLp.status
  datatype <a href="#type-sense">sense</a> = datatype OptLp.sense
  datatype <a href="#type-var_kind">var_kind</a> =
      <a href="#con-continuous">Continuous</a>
    | <a href="#con-integer">Integer</a>
    | <a href="#con-binary">Binary</a>
  datatype <a href="#type-branch_rule">branch_rule</a> =
      <a href="#con-mostfractional">MostFractional</a>
    | <a href="#con-strongbranch">StrongBranch</a>
    | <a href="#con-pseudocoststrong">PseudocostStrong</a>
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.sense">sense</a> : sense,
    <a href="#fld-problem.c">c</a> : RealVector.vector,
    <a href="#fld-problem.objoffset">objOffset</a> : real,
    <a href="#fld-problem.a">a</a> : SparseMat.f64,
    <a href="#fld-problem.rowlower">rowLower</a> : RealVector.vector,
    <a href="#fld-problem.rowupper">rowUpper</a> : RealVector.vector,
    <a href="#fld-problem.collower">colLower</a> : RealVector.vector,
    <a href="#fld-problem.colupper">colUpper</a> : RealVector.vector,
    <a href="#fld-problem.varkinds">varKinds</a> : var_kind vector
  }
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.branchrule">branchRule</a> : branch_rule,
    <a href="#fld-options.enablecuts">enableCuts</a> : bool,
    <a href="#fld-options.maxcutrounds">maxCutRounds</a> : int,
    <a href="#fld-options.enableheuristics">enableHeuristics</a> : bool,
    <a href="#fld-options.tolint">tolInt</a> : real,
    <a href="#fld-options.tolfeas">tolFeas</a> : real,
    <a href="#fld-options.tolgap">tolGap</a> : real,
    <a href="#fld-options.tolabsgap">tolAbsGap</a> : real,
    <a href="#fld-options.maxnodes">maxNodes</a> : int,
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
    <a href="#fld-solution.cutsadded">cutsAdded</a> : int,
    <a href="#fld-solution.lpiterations">lpIterations</a> : int
  }
  type <a href="#type-lin_con">lin_con</a> = {
    <a href="#fld-lin_con.name">name</a> : string,
    <a href="#fld-lin_con.coeffs">coeffs</a> : (int * real) list,
    <a href="#fld-lin_con.lower">lower</a> : real,
    <a href="#fld-lin_con.upper">upper</a> : real
  }
  type <a href="#type-indicator_con">indicator_con</a> = {
    <a href="#fld-indicator_con.name">name</a> : string,
    <a href="#fld-indicator_con.indicatorvar">indicatorVar</a> : int,
    <a href="#fld-indicator_con.activateonzero">activateOnZero</a> : bool,
    <a href="#fld-indicator_con.coeffs">coeffs</a> : (int * real) list,
    <a href="#fld-indicator_con.lower">lower</a> : real,
    <a href="#fld-indicator_con.upper">upper</a> : real
  }
  type <a href="#type-sos_con">sos_con</a> = {
    <a href="#fld-sos_con.name">name</a> : string,
    <a href="#fld-sos_con.vars">vars</a> : int vector,
    <a href="#fld-sos_con.weights">weights</a> : real vector
  }
  datatype <a href="#type-callback_event">callback_event</a> =
      <a href="#con-mipsolution">MipSolution</a> of {<a href="#fld-mipsolution.x">x</a> : RealVector.vector, <a href="#fld-mipsolution.objval">objVal</a> : real}
    | <a href="#con-mipnode">MipNode</a> of {<a href="#fld-mipnode.xrelax">xRelax</a> : RealVector.vector, <a href="#fld-mipnode.bound">bound</a> : real, <a href="#fld-mipnode.depth">depth</a> : int}
    | <a href="#con-solvermessage">SolverMessage</a> of string
  datatype <a href="#type-callback_action">callback_action</a> =
      <a href="#con-continue">Continue</a>
    | <a href="#con-addlazyconstraints">AddLazyConstraints</a> of lin_con list
    | <a href="#con-addusercuts">AddUserCuts</a> of lin_con list
    | <a href="#con-addhint">AddHint</a> of RealVector.vector
    | <a href="#con-terminate">Terminate</a>
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
  val <a href="#val-solveextended">solveExtended</a> : options -&gt; {
    <a href="#fld-solveextended.base">base</a> : problem,
    <a href="#fld-solveextended.indicators">indicators</a> : indicator_con list,
    <a href="#fld-solveextended.sos1">sos1</a> : sos_con list,
    <a href="#fld-solveextended.sos2">sos2</a> : sos_con list,
    <a href="#fld-solveextended.hint">hint</a> : RealVector.vector option,
    <a href="#fld-solveextended.callback">callback</a> : (callback_event -&gt; callback_action) option
  } -&gt; solution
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
datatype var_kind =
    Continuous
  | Integer
  | Binary
```

Integrality classification of a decision variable.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-continuous"></a>`Continuous` |  | Real-valued continuous decision variable. |
| <a name="con-integer"></a>`Integer` |  | Integer-valued decision variable (`x_j in Z`). |
| <a name="con-binary"></a>`Binary` |  | Binary decision variable (`x_j in {0, 1}`). |

### <a name="type-branch_rule"></a>`branch_rule`

```sml
datatype branch_rule =
    MostFractional
  | StrongBranch
  | PseudocostStrong
```

Branching variable selection strategy.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mostfractional"></a>`MostFractional` |  | Branch on the integer variable closest to 0.5. |
| <a name="con-strongbranch"></a>`StrongBranch` |  | Evaluate candidate fractional variables via dual bound probing. |
| <a name="con-pseudocoststrong"></a>`PseudocostStrong` |  | Hybrid strong branching initialization followed by pseudocost product scoring. |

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
  colUpper : RealVector.vector,
  varKinds : var_kind vector
}
```

Sparse two-sided bounded MILP specification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.sense"></a>`sense` | `sense` | Optimization direction (`Minimize` or `Maximize`). |
| <a name="fld-problem.c"></a>`c` | `RealVector.vector` | Linear objective coefficients of length `n`. |
| <a name="fld-problem.objoffset"></a>`objOffset` | `real` | Constant additive objective offset. |
| <a name="fld-problem.a"></a>`a` | `SparseMat.f64` | Sparse `[m, n]` linear constraint matrix. |
| <a name="fld-problem.rowlower"></a>`rowLower` | `RealVector.vector` | Row lower bounds of length `m`. |
| <a name="fld-problem.rowupper"></a>`rowUpper` | `RealVector.vector` | Row upper bounds of length `m`. |
| <a name="fld-problem.collower"></a>`colLower` | `RealVector.vector` | Variable lower bounds of length `n`. |
| <a name="fld-problem.colupper"></a>`colUpper` | `RealVector.vector` | Variable upper bounds of length `n`. |
| <a name="fld-problem.varkinds"></a>`varKinds` | `var_kind vector` | Integrality kind of each variable (`0..n-1`). |

### <a name="type-options"></a>`options`

```sml
type options = {
  branchRule : branch_rule,
  enableCuts : bool,
  maxCutRounds : int,
  enableHeuristics : bool,
  tolInt : real,
  tolFeas : real,
  tolGap : real,
  tolAbsGap : real,
  maxNodes : int,
  limits : OptLimits.t
}
```

Configuration options for the branch-and-cut MILP solver.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.branchrule"></a>`branchRule` | `branch_rule` | Variable branching strategy (default [`PseudocostStrong`](#con-pseudocoststrong)). |
| <a name="fld-options.enablecuts"></a>`enableCuts` | `bool` | Enable root GMI, MIR, and knapsack cover cutting planes. |
| <a name="fld-options.maxcutrounds"></a>`maxCutRounds` | `int` | Maximum cutting-plane separation rounds at the root (`>= 0`). |
| <a name="fld-options.enableheuristics"></a>`enableHeuristics` | `bool` | Enable primal rounding and feasibility-pump heuristics. |
| <a name="fld-options.tolint"></a>`tolInt` | `real` | Integrality feasibility tolerance (`> 0.0`, default `1e~6`). |
| <a name="fld-options.tolfeas"></a>`tolFeas` | `real` | Linear constraint/bound feasibility tolerance (`> 0.0`). |
| <a name="fld-options.tolgap"></a>`tolGap` | `real` | Relative optimality gap stopping tolerance (`>= 0.0`, default `1e~6`). |
| <a name="fld-options.tolabsgap"></a>`tolAbsGap` | `real` | Absolute optimality gap stopping tolerance (`>= 0.0`, default `1e~7`). |
| <a name="fld-options.maxnodes"></a>`maxNodes` | `int` | Maximum branch-and-bound tree nodes (`> 0`, further capped by `limits.maxBbNodes`). |
| <a name="fld-options.limits"></a>`limits` | `OptLimits.t` | Pre-allocation dimension, nonzero, iteration, and B&amp;B node limits. |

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
  cutsAdded : int,
  lpIterations : int
}
```

MILP solution record carrying incumbent, proven dual bound, relative gap, and search statistics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Solver termination status (`Optimal`, `Infeasible`, `Unbounded`, `MaxNodes`, ...). |
| <a name="fld-solution.bestobj"></a>`bestObj` | `real` | Objective value of best integer-feasible incumbent (`posInf`/`negInf` if none). |
| <a name="fld-solution.bestbound"></a>`bestBound` | `real` | Proven dual optimality bound from the branch-and-cut tree. |
| <a name="fld-solution.gap"></a>`gap` | `real` | Relative optimality gap `\|bestObj - bestBound\| / max(1.0, \|bestObj\|)`. |
| <a name="fld-solution.x"></a>`x` | `RealVector.vector` | Best integer-feasible primal vector of length `n` (zeros if none found). |
| <a name="fld-solution.primalres"></a>`primalRes` | `real` | Maximum linear constraint, bound, or integrality violation at `x`. |
| <a name="fld-solution.nodesexplored"></a>`nodesExplored` | `int` | Total branch-and-bound nodes evaluated. |
| <a name="fld-solution.cutsadded"></a>`cutsAdded` | `int` | Total cutting planes (GMI, MIR, cover) added to the root LP. |
| <a name="fld-solution.lpiterations"></a>`lpIterations` | `int` | Aggregate LP simplex iterations across all relaxation solves. |

### <a name="type-lin_con"></a>`lin_con`

```sml
type lin_con = {
  name : string,
  coeffs : (int * real) list,
  lower : real,
  upper : real
}
```

Linear constraint `lower <= sum_j coeff_j * x_j <= upper` used by solver callbacks.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lin_con.name"></a>`name` | `string` | Human-readable constraint name. |
| <a name="fld-lin_con.coeffs"></a>`coeffs` | `(int * real) list` | Sparse `(varIdx, coeff)` linear terms. |
| <a name="fld-lin_con.lower"></a>`lower` | `real` | Lower bound (`Real.negInf` if unbounded below). |
| <a name="fld-lin_con.upper"></a>`upper` | `real` | Upper bound (`Real.posInf` if unbounded above). |

### <a name="type-indicator_con"></a>`indicator_con`

```sml
type indicator_con = {
  name : string,
  indicatorVar : int,
  activateOnZero : bool,
  coeffs : (int * real) list,
  lower : real,
  upper : real
}
```

Indicator constraint `x[indicatorVar] = (if activateOnZero then 0 else 1) => lower <= coeffs^T x <= upper`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-indicator_con.name"></a>`name` | `string` | Human-readable indicator constraint name. |
| <a name="fld-indicator_con.indicatorvar"></a>`indicatorVar` | `int` | Index of binary indicator variable (`0..n-1`). |
| <a name="fld-indicator_con.activateonzero"></a>`activateOnZero` | `bool` | If `true`, activates when `x[indicatorVar] = 0`; else when `= 1`. |
| <a name="fld-indicator_con.coeffs"></a>`coeffs` | `(int * real) list` | Sparse `(varIdx, coeff)` terms of the implied linear constraint. |
| <a name="fld-indicator_con.lower"></a>`lower` | `real` | Implied linear lower bound (`Real.negInf` if unbounded below). |
| <a name="fld-indicator_con.upper"></a>`upper` | `real` | Implied linear upper bound (`Real.posInf` if unbounded above). |

### <a name="type-sos_con"></a>`sos_con`

```sml
type sos_con = {
  name : string,
  vars : int vector,
  weights : real vector
}
```

Special Ordered Set (`SOS1` or `SOS2`) constraint over ordered variables and distinct weights.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sos_con.name"></a>`name` | `string` | Human-readable SOS constraint name. |
| <a name="fld-sos_con.vars"></a>`vars` | `int vector` | Variable indices belonging to the SOS set. |
| <a name="fld-sos_con.weights"></a>`weights` | `real vector` | Distinct ordering weights (empty for default `1.0, 2.0, ...`). |

### <a name="type-callback_event"></a>`callback_event`

```sml
datatype callback_event =
    MipSolution of {x : RealVector.vector, objVal : real}
  | MipNode of {xRelax : RealVector.vector, bound : real, depth : int}
  | SolverMessage of string
```

Solver event delivered to a pure functional MIP callback during branch-and-cut.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-mipsolution"></a>`MipSolution` | `{x : RealVector.vector, objVal : real}` | Candidate feasible integer solution. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mipsolution.x"></a>`x` | `RealVector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mipsolution.objval"></a>`objVal` | `real` |  |
| <a name="con-mipnode"></a>`MipNode` | `{xRelax : RealVector.vector, bound : real, depth : int}` | Solved branch-and-bound node relaxation. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mipnode.xrelax"></a>`xRelax` | `RealVector.vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mipnode.bound"></a>`bound` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mipnode.depth"></a>`depth` | `int` |  |
| <a name="con-solvermessage"></a>`SolverMessage` | `string` | Diagnostic solver progress message. |

### <a name="type-callback_action"></a>`callback_action`

```sml
datatype callback_action =
    Continue
  | AddLazyConstraints of lin_con list
  | AddUserCuts of lin_con list
  | AddHint of RealVector.vector
  | Terminate
```

Algebraic action returned by a pure functional MIP callback to steer branch-and-cut.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-continue"></a>`Continue` |  | Accept the current event and continue search normally. |
| <a name="con-addlazyconstraints"></a>`AddLazyConstraints` | `lin_con list` | Add globally valid lazy constraints that may cut off integer points. |
| <a name="con-addusercuts"></a>`AddUserCuts` | `lin_con list` | Add globally valid user cutting planes strengthening LP relaxations. |
| <a name="con-addhint"></a>`AddHint` | `RealVector.vector` | Supply a candidate primal vector to test as an incumbent. |
| <a name="con-terminate"></a>`Terminate` |  | Stop branch-and-cut early and return the best solution found. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default MILP options ([`PseudocostStrong`](#con-pseudocoststrong), cuts and heuristics enabled, `tolGap = 1e~6`, `maxNodes = 10000`).

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` solves sparse MILP `prob` via presolve, cutting planes, heuristics, and branch-and-bound.

**Equivalents** NAG `h02bk` (`nag_mip_ilp_sparse`); SciPy `scipy.optimize.milp` (`HiGHS`).

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

### <a name="val-solveextended"></a>`solveExtended`

```sml
val solveExtended : options -> {
  base : problem,
  indicators : indicator_con list,
  sos1 : sos_con list,
  sos2 : sos_con list,
  hint : RealVector.vector option,
  callback : (callback_event -> callback_action) option
} -> solution
```

`solveExtended opts spec` solves a MILP extended with indicators, SOS1/SOS2, primal hints, and callbacks.

Handles indicator constraints via tight implied big-M or direct indicator branching when unbounded,
SOS1 and SOS2 via weighted-average SOS branching, and functional callbacks for lazy constraints,
user cuts, primal hints, and early termination.

**Equivalents** Google OR-Tools `MathOpt` MIP solver; Gurobi / SCIP branch-and-cut callbacks.

**Raises** [`OptError.Error`](../sig/OPT_ERROR.md#exn-error) (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solveextended.base"></a>`base` | `problem` |  |
| <a name="fld-solveextended.indicators"></a>`indicators` | `indicator_con list` |  |
| <a name="fld-solveextended.sos1"></a>`sos1` | `sos_con list` |  |
| <a name="fld-solveextended.sos2"></a>`sos2` | `sos_con list` |  |
| <a name="fld-solveextended.hint"></a>`hint` | `RealVector.vector option` |  |
| <a name="fld-solveextended.callback"></a>`callback` | `(callback_event -> callback_action) option` |  |

## See also

[`OPT_ERROR`](../sig/OPT_ERROR.md), [`OPT_LIMITS`](../sig/OPT_LIMITS.md), [`OPT_LP`](../sig/OPT_LP.md), [`OPT_MINLP`](../sig/OPT_MINLP.md), [`OPT_MODEL`](../sig/OPT_MODEL.md)

---

<sub>Generated by runedoc from lib/math/opt/opt\_milp\_sig.sml; do not edit.</sub>
