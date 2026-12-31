# signature BOP

[Constraint Programming SAT Solver](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **BOP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/math/cpsat/bop\_sig.sml](../../../../../lib/math/cpsat/bop_sig.sml) |

## Synopsis

```sml
signature BOP
structure Bop :> BOP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Bop`](../str/Bop.md) | Pure 0-1 linear integer optimization portfolio ([`Bop`](../str/Bop.md)) over `LinearBooleanProblem`. | [lib/math/cpsat/bop.sml](../../../../../lib/math/cpsat/bop.sml) |

Pure 0-1 linear integer optimization portfolio ([`Bop`](../str/Bop.md)) over LinearBooleanProblem.

Solves binary integer linear programs and Boolean satisfiability problems
through a deterministic interleaved portfolio combining [`SatCore`](../../../logic-sat/str/SatCore.md) and
[`SatPb`](../../../logic-sat/str/SatPb.md), [`OptModel`](../../opt/str/OptModel.md) LP relaxation with exact dual bounding and randomized
rounding, Guided Local Search, Large Neighborhood Search, and complete
[`CpSolver`](../str/CpSolver.md) search.

**Equivalents** Google OR-Tools v10.0 `ortools/bop` (`BopSolver`,
`BopPortfolioOptimizer`, `BopCompleteLNSOptimizer`, `LinearBooleanProblem`).

## Contents

[Literals and Problem Schema](#literals-and-problem-schema) &middot;
[Solver Configuration, Status, and Results](#solver-configuration-status-and-results) &middot;
[Problem Utilities and Solving](#problem-utilities-and-solving)

## Interface

<pre>
signature BOP =
sig
  type <a href="#type-lit">lit</a> = int
  val <a href="#val-poslit">posLit</a> : int -&gt; lit
  val <a href="#val-neglit">negLit</a> : int -&gt; lit
  val <a href="#val-notlit">notLit</a> : lit -&gt; lit
  val <a href="#val-litvar">litVar</a> : lit -&gt; int
  val <a href="#val-litispositive">litIsPositive</a> : lit -&gt; bool
  type <a href="#type-constraint">constraint</a> = {
    <a href="#fld-constraint.name">name</a> : string,
    <a href="#fld-constraint.literals">literals</a> : lit vector,
    <a href="#fld-constraint.coefficients">coefficients</a> : IntInf.int vector,
    <a href="#fld-constraint.lowerbound">lowerBound</a> : IntInf.int option,
    <a href="#fld-constraint.upperbound">upperBound</a> : IntInf.int option
  }
  type <a href="#type-objective">objective</a> = {
    <a href="#fld-objective.literals">literals</a> : lit vector,
    <a href="#fld-objective.coefficients">coefficients</a> : IntInf.int vector,
    <a href="#fld-objective.offset">offset</a> : real,
    <a href="#fld-objective.scalingfactor">scalingFactor</a> : real
  }
  type <a href="#type-problem">problem</a> = {
    <a href="#fld-problem.name">name</a> : string,
    <a href="#fld-problem.numvars">numVars</a> : int,
    <a href="#fld-problem.varnames">varNames</a> : string vector,
    <a href="#fld-problem.constraints">constraints</a> : constraint list,
    <a href="#fld-problem.objective">objective</a> : objective option,
    <a href="#fld-problem.assignment">assignment</a> : lit vector option,
    <a href="#fld-problem.originalnumvars">originalNumVars</a> : int option
  }
  datatype <a href="#type-status">status</a> =
      <a href="#con-optimal">Optimal</a>
    | <a href="#con-feasible">Feasible</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-invalidproblem">InvalidProblem</a>
    | <a href="#con-unknown">Unknown</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.maxconflicts">maxConflicts</a> : int,
    <a href="#fld-options.maxiterations">maxIterations</a> : int,
    <a href="#fld-options.usesat">useSat</a> : bool,
    <a href="#fld-options.uselp">useLp</a> : bool,
    <a href="#fld-options.uselocalsearch">useLocalSearch</a> : bool,
    <a href="#fld-options.uselns">useLns</a> : bool,
    <a href="#fld-options.usecomplete">useComplete</a> : bool,
    <a href="#fld-options.randomseed">randomSeed</a> : Word64.word,
    <a href="#fld-options.limits">limits</a> : CpSatLimits.t
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.satcalls">satCalls</a> : int,
    <a href="#fld-stats.lpsolves">lpSolves</a> : int,
    <a href="#fld-stats.lssteps">lsSteps</a> : int,
    <a href="#fld-stats.lnsrounds">lnsRounds</a> : int,
    <a href="#fld-stats.completenodes">completeNodes</a> : int,
    <a href="#fld-stats.conflicts">conflicts</a> : int
  }
  type <a href="#type-solution">solution</a> = {
    <a href="#fld-solution.status">status</a> : status,
    <a href="#fld-solution.assignment">assignment</a> : bool vector,
    <a href="#fld-solution.innerobjective">innerObjective</a> : IntInf.int option,
    <a href="#fld-solution.objectivevalue">objectiveValue</a> : real,
    <a href="#fld-solution.bestbound">bestBound</a> : real,
    <a href="#fld-solution.innerlowerbound">innerLowerBound</a> : IntInf.int option,
    <a href="#fld-solution.info">info</a> : string,
    <a href="#fld-solution.stats">stats</a> : stats
  }
  val <a href="#val-statustostring">statusToString</a> : status -&gt; string
  val <a href="#val-empty">empty</a> : string -&gt; problem
  val <a href="#val-validate">validate</a> : problem -&gt; string option
  val <a href="#val-innerobjectivevalue">innerObjectiveValue</a> : problem * bool vector -&gt; IntInf.int
  val <a href="#val-objectivevalue">objectiveValue</a> : problem * bool vector -&gt; real
  val <a href="#val-checksolution">checkSolution</a> : problem * bool vector -&gt; string option
  val <a href="#val-tocpmodel">toCpModel</a> : CpSatLimits.t -&gt; problem -&gt; CpModel.t
  val <a href="#val-solve">solve</a> : options -&gt; problem -&gt; solution
end
</pre>

## Literals and Problem Schema

### <a name="type-lit"></a>`lit`

```sml
type lit = int
```

Signed 1-based Boolean literal: `+(v + 1)` for `x_v`, `~(v + 1)` for `not x_v`.

### <a name="val-poslit"></a>`posLit`

```sml
val posLit : int -> lit
```

`posLit v` returns the positive literal `v + 1` for 0-based variable index `v`.

### <a name="val-neglit"></a>`negLit`

```sml
val negLit : int -> lit
```

`negLit v` returns the negated literal `~(v + 1)` for 0-based variable index `v`.

### <a name="val-notlit"></a>`notLit`

```sml
val notLit : lit -> lit
```

`notLit l` returns the logical complement `~l` of signed literal `l`.

### <a name="val-litvar"></a>`litVar`

```sml
val litVar : lit -> int
```

`litVar l` returns the 0-based variable index `abs l - 1` referenced by `l`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.InvalidVar`](../sig/CPSAT_ERROR.md#con-invalidvar) if `l = 0`.

### <a name="val-litispositive"></a>`litIsPositive`

```sml
val litIsPositive : lit -> bool
```

`litIsPositive l` returns `true` iff `l > 0`.

### <a name="type-constraint"></a>`constraint`

```sml
type constraint = {
  name : string,
  literals : lit vector,
  coefficients : IntInf.int vector,
  lowerBound : IntInf.int option,
  upperBound : IntInf.int option
}
```

Bounded linear Boolean constraint `lowerBound <= sum coefficients[i] * literals[i] <= upperBound`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-constraint.name"></a>`name` | `string` | Optional human-readable constraint name. |
| <a name="fld-constraint.literals"></a>`literals` | `lit vector` | Signed 1-based Boolean literals (no duplicate variable). |
| <a name="fld-constraint.coefficients"></a>`coefficients` | `IntInf.int vector` | Exact integer coefficients aligned with `literals`. |
| <a name="fld-constraint.lowerbound"></a>`lowerBound` | `IntInf.int option` | Optional inclusive lower bound (`NONE` if unbounded below). |
| <a name="fld-constraint.upperbound"></a>`upperBound` | `IntInf.int option` | Optional inclusive upper bound (`NONE` if unbounded above). |

### <a name="type-objective"></a>`objective`

```sml
type objective = {
  literals : lit vector,
  coefficients : IntInf.int vector,
  offset : real,
  scalingFactor : real
}
```

Linear Boolean minimization objective with affine display scaling.

Displayed objective is `scalingFactor * (innerObjective + offset)`, where
`scalingFactor = 0.0` denotes `1.0` and negative `scalingFactor` displays
maximization while minimizing the internal sum.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-objective.literals"></a>`literals` | `lit vector` | Signed 1-based literals in the objective sum. |
| <a name="fld-objective.coefficients"></a>`coefficients` | `IntInf.int vector` | Exact integer weights aligned with `literals`. |
| <a name="fld-objective.offset"></a>`offset` | `real` | Additive display offset applied before scaling. |
| <a name="fld-objective.scalingfactor"></a>`scalingFactor` | `real` | Display scale multiplier (`0.0` treated as `1.0`). |

### <a name="type-problem"></a>`problem`

```sml
type problem = {
  name : string,
  numVars : int,
  varNames : string vector,
  constraints : constraint list,
  objective : objective option,
  assignment : lit vector option,
  originalNumVars : int option
}
```

Immutable 0-1 linear optimization problem matching OR-Tools LinearBooleanProblem.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-problem.name"></a>`name` | `string` | Problem name. |
| <a name="fld-problem.numvars"></a>`numVars` | `int` | Number of Boolean variables (`0..numVars - 1`). |
| <a name="fld-problem.varnames"></a>`varNames` | `string vector` | Optional variable names (empty or length `numVars`). |
| <a name="fld-problem.constraints"></a>`constraints` | `constraint list` | Linear Boolean constraints. |
| <a name="fld-problem.objective"></a>`objective` | `objective option` | Optional linear objective (`NONE` for pure feasibility). |
| <a name="fld-problem.assignment"></a>`assignment` | `lit vector option` | Optional partial or complete initial literal assignment. |
| <a name="fld-problem.originalnumvars"></a>`originalNumVars` | `int option` | Optional count of original variables before reformulation. |

## Solver Configuration, Status, and Results

### <a name="type-status"></a>`status`

```sml
datatype status =
    Optimal
  | Feasible
  | Infeasible
  | InvalidProblem
  | Unknown
```

Termination status of the BOP 0-1 portfolio optimizer.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optimal"></a>`Optimal` |  | Proven optimal solution (or feasible solution for satisfaction). |
| <a name="con-feasible"></a>`Feasible` |  | Feasible solution found, but optimality was not proven within budget. |
| <a name="con-infeasible"></a>`Infeasible` |  | Proven that no feasible 0-1 assignment exists. |
| <a name="con-invalidproblem"></a>`InvalidProblem` |  | Problem failed structural validation (`info` explains the error). |
| <a name="con-unknown"></a>`Unknown` |  | Search budget exhausted without finding a solution or proving infeasibility. |

### <a name="type-options"></a>`options`

```sml
type options = {
  maxConflicts : int,
  maxIterations : int,
  useSat : bool,
  useLp : bool,
  useLocalSearch : bool,
  useLns : bool,
  useComplete : bool,
  randomSeed : Word64.word,
  limits : CpSatLimits.t
}
```

Configuration options for the deterministic interleaved BOP portfolio.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.maxconflicts"></a>`maxConflicts` | `int` | Maximum conflict budget across SAT/PB and complete search (`> 0`). |
| <a name="fld-options.maxiterations"></a>`maxIterations` | `int` | Maximum Guided Local Search steps (`> 0`). |
| <a name="fld-options.usesat"></a>`useSat` | `bool` | Enable `SatCore` and `SatPb` feasibility and PB subsolver. |
| <a name="fld-options.uselp"></a>`useLp` | `bool` | Enable `OptModel` LP relaxation, exact dual bound, and rounding. |
| <a name="fld-options.uselocalsearch"></a>`useLocalSearch` | `bool` | Enable Guided Local Search primal heuristic and repair. |
| <a name="fld-options.uselns"></a>`useLns` | `bool` | Enable Large Neighborhood Search incumbent improvement. |
| <a name="fld-options.usecomplete"></a>`useComplete` | `bool` | Enable complete [`CpSolver`](../str/CpSolver.md) branch-and-bound proof fallback. |
| <a name="fld-options.randomseed"></a>`randomSeed` | `Word64.word` | Deterministic PRNG seed for rounding and LNS neighborhoods. |
| <a name="fld-options.limits"></a>`limits` | `CpSatLimits.t` | Resource and pre-allocation ceilings. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default BOP portfolio options with all subsolvers enabled and [`CpSatLimits.default`](../sig/CPSAT_LIMITS.md#val-default).

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  satCalls : int,
  lpSolves : int,
  lsSteps : int,
  lnsRounds : int,
  completeNodes : int,
  conflicts : int
}
```

Per-subsolver diagnostic counters collected during a BOP solve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.satcalls"></a>`satCalls` | `int` | Number of `SatPb` subsolver invocations. |
| <a name="fld-stats.lpsolves"></a>`lpSolves` | `int` | Number of LP relaxation solves performed. |
| <a name="fld-stats.lssteps"></a>`lsSteps` | `int` | Total Guided Local Search variable flips evaluated. |
| <a name="fld-stats.lnsrounds"></a>`lnsRounds` | `int` | Number of LNS neighborhood solves attempted. |
| <a name="fld-stats.completenodes"></a>`completeNodes` | `int` | Branching decisions reported by complete search. |
| <a name="fld-stats.conflicts"></a>`conflicts` | `int` | Total conflicts across SAT/PB, LNS, and complete search. |

### <a name="type-solution"></a>`solution`

```sml
type solution = {
  status : status,
  assignment : bool vector,
  innerObjective : IntInf.int option,
  objectiveValue : real,
  bestBound : real,
  innerLowerBound : IntInf.int option,
  info : string,
  stats : stats
}
```

Complete result record returned by [`solve`](#val-solve).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solution.status"></a>`status` | `status` | Termination status of the portfolio solve. |
| <a name="fld-solution.assignment"></a>`assignment` | `bool vector` | Verified 0-1 assignment of length `numVars` (empty if none). |
| <a name="fld-solution.innerobjective"></a>`innerObjective` | `IntInf.int option` | Exact internal minimization sum at `assignment`. |
| <a name="fld-solution.objectivevalue"></a>`objectiveValue` | `real` | Displayed objective value (`0.0` if no objective or solution). |
| <a name="fld-solution.bestbound"></a>`bestBound` | `real` | Proven displayed dual bound (`0.0` if none). |
| <a name="fld-solution.innerlowerbound"></a>`innerLowerBound` | `IntInf.int option` | Exact proven integer lower bound on internal objective. |
| <a name="fld-solution.info"></a>`info` | `string` | Diagnostic validation message or termination summary. |
| <a name="fld-solution.stats"></a>`stats` | `stats` | Detailed portfolio execution statistics. |

## Problem Utilities and Solving

### <a name="val-statustostring"></a>`statusToString`

```sml
val statusToString : status -> string
```

`statusToString st` returns the canonical uppercase name of `st`.

### <a name="val-empty"></a>`empty`

```sml
val empty : string -> problem
```

`empty name` returns an empty 0-variable feasibility problem named `name`.

### <a name="val-validate"></a>`validate`

```sml
val validate : problem -> string option
```

`validate prob` returns `NONE` if `prob` is structurally valid, or `SOME msg`.

### <a name="val-innerobjectivevalue"></a>`innerObjectiveValue`

```sml
val innerObjectiveValue : problem * bool vector -> IntInf.int
```

`innerObjectiveValue (prob, sol)` computes the exact internal objective sum at `sol`.

Returns `0` when `prob` has no objective.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.InvalidModel`](../sig/CPSAT_ERROR.md#con-invalidmodel) if `sol` length mismatches `numVars`.

### <a name="val-objectivevalue"></a>`objectiveValue`

```sml
val objectiveValue : problem * bool vector -> real
```

`objectiveValue (prob, sol)` computes the displayed scaled objective value of `prob` at `sol`.

Returns `0.0` when `prob` has no objective.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.InvalidModel`](../sig/CPSAT_ERROR.md#con-invalidmodel) if `sol` length mismatches `numVars`.

### <a name="val-checksolution"></a>`checkSolution`

```sml
val checkSolution : problem * bool vector -> string option
```

`checkSolution (prob, sol)` returns `NONE` iff `sol` satisfies every constraint of `prob`.

### <a name="val-tocpmodel"></a>`toCpModel`

```sml
val toCpModel : CpSatLimits.t -> problem -> CpModel.t
```

`toCpModel lim prob` translates `prob` into an equivalent immutable [`CpModel.t`](../sig/CP_MODEL.md#type-t) under `lim`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`InvalidModel` or `LimitExceeded`) if `prob` is invalid or exceeds `lim`.

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> problem -> solution
```

`solve opts prob` validates and solves `prob` using the deterministic BOP portfolio under `opts`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded limits.

## See also

[`CP_MODEL`](../sig/CP_MODEL.md), [`CP_SOLVER`](../sig/CP_SOLVER.md), [`CPSAT_LIMITS`](../sig/CPSAT_LIMITS.md), [`CPSAT_ERROR`](../sig/CPSAT_ERROR.md)

---

<sub>Generated by runedoc from lib/math/cpsat/bop\_sig.sml; do not edit.</sub>
