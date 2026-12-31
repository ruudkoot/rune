# signature CP_SOLVER

[Constraint Programming SAT Solver](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **CP_SOLVER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/math/cpsat/cp\_solver\_sig.sml](../../../../../lib/math/cpsat/cp_solver_sig.sml) |

## Synopsis

```sml
signature CP_SOLVER
structure CpSolver :> CP_SOLVER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`CpSolver`](../str/CpSolver.md) | Lazy-Clause-Generation (LCG) hybrid CP-SAT solver over [`CpModel.t`](../sig/CP_MODEL.md#type-t). | [lib/math/cpsat/cp\_solver.sml](../../../../../lib/math/cpsat/cp_solver.sml) |

Lazy-Clause-Generation (LCG) hybrid CP-SAT solver over [`CpModel.t`](../sig/CP_MODEL.md#type-t).

Combines independent model validation ([`CpModelChecker`](../str/CpModelChecker.md)), presolve and
nauty symmetry breaking ([`CpPresolve`](../str/CpPresolve.md)), exact integer-trail LCG search
with 1-UIP learning, LP relaxations and cutting planes via [`OptModel`](../../opt/str/OptModel.md),
solution callbacks, full enumeration, and assumption UNSAT cores.

**Equivalents** Google OR-Tools v10.0 `ortools/sat/cp_model_solver.h`
(`SolveCpModel`, `CpSolverResponse`).

## Interface

<pre>
signature CP_SOLVER =
sig
  datatype <a href="#type-status">status</a> =
      <a href="#con-unknown">Unknown</a>
    | <a href="#con-modelinvalid">ModelInvalid</a>
    | <a href="#con-feasible">Feasible</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-optimal">Optimal</a>
  datatype <a href="#type-search_branching">search_branching</a> =
      <a href="#con-automaticsearch">AutomaticSearch</a>
    | <a href="#con-fixedsearch">FixedSearch</a>
    | <a href="#con-portfoliosearch">PortfolioSearch</a>
  datatype <a href="#type-callback_action">callback_action</a> =
      <a href="#con-continue">Continue</a>
    | <a href="#con-stop">Stop</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.presolve">presolve</a> : bool,
    <a href="#fld-options.symmetry">symmetry</a> : bool,
    <a href="#fld-options.probing">probing</a> : bool,
    <a href="#fld-options.uselp">useLp</a> : bool,
    <a href="#fld-options.usecuts">useCuts</a> : bool,
    <a href="#fld-options.maxcutrounds">maxCutRounds</a> : int,
    <a href="#fld-options.searchbranching">searchBranching</a> : search_branching,
    <a href="#fld-options.enumerateallsolutions">enumerateAllSolutions</a> : bool,
    <a href="#fld-options.maxsolutions">maxSolutions</a> : int option,
    <a href="#fld-options.filltighteneddomains">fillTightenedDomains</a> : bool,
    <a href="#fld-options.randomseed">randomSeed</a> : Word64.word,
    <a href="#fld-options.limits">limits</a> : CpSatLimits.t
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  type <a href="#type-portfolio_options">portfolio_options</a> = {
    <a href="#fld-portfolio_options.enablecoreguided">enableCoreGuided</a> : bool,
    <a href="#fld-portfolio_options.enablelbtree">enableLbTree</a> : bool,
    <a href="#fld-portfolio_options.enablelns">enableLns</a> : bool,
    <a href="#fld-portfolio_options.enablefeasibilitypump">enableFeasibilityPump</a> : bool,
    <a href="#fld-portfolio_options.enableviolationls">enableViolationLs</a> : bool,
    <a href="#fld-portfolio_options.quantumconflicts">quantumConflicts</a> : int,
    <a href="#fld-portfolio_options.maxrounds">maxRounds</a> : int,
    <a href="#fld-portfolio_options.maxsolutionpool">maxSolutionPool</a> : int
  }
  val <a href="#val-defaultportfoliooptions">defaultPortfolioOptions</a> : portfolio_options
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.numintegers">numIntegers</a> : IntInf.int,
    <a href="#fld-stats.numbooleans">numBooleans</a> : IntInf.int,
    <a href="#fld-stats.numfixedbooleans">numFixedBooleans</a> : IntInf.int,
    <a href="#fld-stats.numconflicts">numConflicts</a> : IntInf.int,
    <a href="#fld-stats.numbranches">numBranches</a> : IntInf.int,
    <a href="#fld-stats.numbinarypropagations">numBinaryPropagations</a> : IntInf.int,
    <a href="#fld-stats.numintegerpropagations">numIntegerPropagations</a> : IntInf.int,
    <a href="#fld-stats.numrestarts">numRestarts</a> : IntInf.int,
    <a href="#fld-stats.numlpiterations">numLpIterations</a> : IntInf.int,
    <a href="#fld-stats.numcutsadded">numCutsAdded</a> : int
  }
  type <a href="#type-response">response</a> = {
    <a href="#fld-response.status">status</a> : status,
    <a href="#fld-response.solution">solution</a> : IntInf.int vector,
    <a href="#fld-response.objectivevalue">objectiveValue</a> : real,
    <a href="#fld-response.bestobjectivebound">bestObjectiveBound</a> : real,
    <a href="#fld-response.innerobjectivevalue">innerObjectiveValue</a> : IntInf.int option,
    <a href="#fld-response.innerobjectivelowerbound">innerObjectiveLowerBound</a> : IntInf.int option,
    <a href="#fld-response.additionalsolutions">additionalSolutions</a> : IntInf.int vector vector,
    <a href="#fld-response.tightenedvariables">tightenedVariables</a> : CpModel.int_var vector,
    <a href="#fld-response.sufficientassumptions">sufficientAssumptions</a> : CpModel.lit vector,
    <a href="#fld-response.solutioninfo">solutionInfo</a> : string,
    <a href="#fld-response.stats">stats</a> : stats
  }
  val <a href="#val-statustostring">statusToString</a> : status -&gt; string
  val <a href="#val-solve">solve</a> : options -&gt; CpModel.t -&gt; response
  val <a href="#val-solvewithcallback">solveWithCallback</a> :
    options -&gt; (IntInf.int vector * real -&gt; callback_action) -&gt; CpModel.t -&gt; response
  val <a href="#val-enumerateallsolutions">enumerateAllSolutions</a> :
    options -&gt; (IntInf.int vector -&gt; callback_action) -&gt; CpModel.t -&gt; response
  val <a href="#val-solveportfolio">solvePortfolio</a> : options -&gt; portfolio_options -&gt; CpModel.t -&gt; response
  val <a href="#val-solveportfoliowithcallback">solvePortfolioWithCallback</a> :
    options -&gt; portfolio_options -&gt; (IntInf.int vector * real -&gt; callback_action) -&gt; CpModel.t -&gt; response
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status =
    Unknown
  | ModelInvalid
  | Feasible
  | Infeasible
  | Optimal
```

Termination status aligned with CpSolverStatus in cp\_model.proto.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unknown"></a>`Unknown` |  | Search limit or callback stop reached without proving optimality or infeasibility. |
| <a name="con-modelinvalid"></a>`ModelInvalid` |  | Model failed structural validation (`solutionInfo` holds diagnostic message). |
| <a name="con-feasible"></a>`Feasible` |  | Feasible solution found, but optimality or full enumeration was not proven. |
| <a name="con-infeasible"></a>`Infeasible` |  | Proven that no feasible assignment exists. |
| <a name="con-optimal"></a>`Optimal` |  | Proven optimal solution (or feasible/all solutions for feasibility models). |

### <a name="type-search_branching"></a>`search_branching`

```sml
datatype search_branching =
    AutomaticSearch
  | FixedSearch
  | PortfolioSearch
```

Search branching strategy selector.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-automaticsearch"></a>`AutomaticSearch` |  | Hybrid EVSIDS, solution hint, LP guidance, and smallest-domain branching. |
| <a name="con-fixedsearch"></a>`FixedSearch` |  | Strictly follow model `DecisionStrategy` specifications first. |
| <a name="con-portfoliosearch"></a>`PortfolioSearch` |  | Single-threaded deterministic interleaved portfolio across five subsolvers. |

### <a name="type-callback_action"></a>`callback_action`

```sml
datatype callback_action =
    Continue
  | Stop
```

Directive returned by user solution callbacks.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-continue"></a>`Continue` |  | Continue searching for improving or additional solutions. |
| <a name="con-stop"></a>`Stop` |  | Terminate search immediately and return current best solution. |

### <a name="type-options"></a>`options`

```sml
type options = {
  presolve : bool,
  symmetry : bool,
  probing : bool,
  useLp : bool,
  useCuts : bool,
  maxCutRounds : int,
  searchBranching : search_branching,
  enumerateAllSolutions : bool,
  maxSolutions : int option,
  fillTightenedDomains : bool,
  randomSeed : Word64.word,
  limits : CpSatLimits.t
}
```

Solver configuration options and resource limits.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.presolve"></a>`presolve` | `bool` | Enable [`CpPresolve`](../str/CpPresolve.md) reductions before LCG search. |
| <a name="fld-options.symmetry"></a>`symmetry` | `bool` | Enable nauty symmetry detection and lex-leader breaking. |
| <a name="fld-options.probing"></a>`probing` | `bool` | Enable root literal probing and bound shaving in presolve. |
| <a name="fld-options.uselp"></a>`useLp` | `bool` | Enable LP relaxation lower bounds and reduced-cost fixing. |
| <a name="fld-options.usecuts"></a>`useCuts` | `bool` | Enable MIR, CG, Zero-Half, cover, and dual-GMI cutting planes. |
| <a name="fld-options.maxcutrounds"></a>`maxCutRounds` | `int` | Maximum cutting-plane separation rounds at root (`>= 0`). |
| <a name="fld-options.searchbranching"></a>`searchBranching` | `search_branching` | Branching heuristic selector. |
| <a name="fld-options.enumerateallsolutions"></a>`enumerateAllSolutions` | `bool` | Enumerate all feasible solutions for feasibility models. |
| <a name="fld-options.maxsolutions"></a>`maxSolutions` | `int option` | Optional cap on enumerated solutions (`NONE` for unbounded). |
| <a name="fld-options.filltighteneddomains"></a>`fillTightenedDomains` | `bool` | Populate `tightenedVariables` in the returned response. |
| <a name="fld-options.randomseed"></a>`randomSeed` | `Word64.word` | Deterministic PRNG seed for randomized tie-breaking. |
| <a name="fld-options.limits"></a>`limits` | `CpSatLimits.t` | Resource and search step ceilings. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default CP-SAT solver options with presolve, probing, symmetry, LP, and cuts enabled.

### <a name="type-portfolio_options"></a>`portfolio_options`

```sml
type portfolio_options = {
  enableCoreGuided : bool,
  enableLbTree : bool,
  enableLns : bool,
  enableFeasibilityPump : bool,
  enableViolationLs : bool,
  quantumConflicts : int,
  maxRounds : int,
  maxSolutionPool : int
}
```

Configuration options for the single-threaded deterministic interleaved portfolio.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-portfolio_options.enablecoreguided"></a>`enableCoreGuided` | `bool` | Enable Core-Guided MaxSAT/OLL dual-bound worker. |
| <a name="fld-portfolio_options.enablelbtree"></a>`enableLbTree` | `bool` | Enable Objective-LB best-bound tree search worker. |
| <a name="fld-portfolio_options.enablelns"></a>`enableLns` | `bool` | Enable Large Neighborhood Search (random, graph, RINS, RENS, scheduling). |
| <a name="fld-portfolio_options.enablefeasibilitypump"></a>`enableFeasibilityPump` | `bool` | Enable LP-guided Feasibility Pump primal heuristic. |
| <a name="fld-portfolio_options.enableviolationls"></a>`enableViolationLs` | `bool` | Enable constraint-violation local search primal heuristic. |
| <a name="fld-portfolio_options.quantumconflicts"></a>`quantumConflicts` | `int` | Base deterministic conflict budget per worker quantum (`> 0`). |
| <a name="fld-portfolio_options.maxrounds"></a>`maxRounds` | `int` | Maximum deterministic round-robin portfolio rounds (`> 0`). |
| <a name="fld-portfolio_options.maxsolutionpool"></a>`maxSolutionPool` | `int` | Maximum distinct feasible solutions retained in `additionalSolutions` (`>= 0`). |

### <a name="val-defaultportfoliooptions"></a>`defaultPortfolioOptions`

```sml
val defaultPortfolioOptions : portfolio_options
```

Default deterministic portfolio options with all five subsolvers enabled.

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  numIntegers : IntInf.int,
  numBooleans : IntInf.int,
  numFixedBooleans : IntInf.int,
  numConflicts : IntInf.int,
  numBranches : IntInf.int,
  numBinaryPropagations : IntInf.int,
  numIntegerPropagations : IntInf.int,
  numRestarts : IntInf.int,
  numLpIterations : IntInf.int,
  numCutsAdded : int
}
```

Search and propagation statistics matching `CpSolverResponse` counters.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.numintegers"></a>`numIntegers` | `IntInf.int` | Number of integer variables in solved model. |
| <a name="fld-stats.numbooleans"></a>`numBooleans` | `IntInf.int` | Number of SAT variables allocated during search. |
| <a name="fld-stats.numfixedbooleans"></a>`numFixedBooleans` | `IntInf.int` | Number of SAT variables fixed at decision level 0. |
| <a name="fld-stats.numconflicts"></a>`numConflicts` | `IntInf.int` | Total CDCL/LCG conflicts analyzed. |
| <a name="fld-stats.numbranches"></a>`numBranches` | `IntInf.int` | Total branching decisions made. |
| <a name="fld-stats.numbinarypropagations"></a>`numBinaryPropagations` | `IntInf.int` | Total SAT trail propagations. |
| <a name="fld-stats.numintegerpropagations"></a>`numIntegerPropagations` | `IntInf.int` | Total integer bound tightenings. |
| <a name="fld-stats.numrestarts"></a>`numRestarts` | `IntInf.int` | Total search restarts performed. |
| <a name="fld-stats.numlpiterations"></a>`numLpIterations` | `IntInf.int` | Total simplex iterations across LP solves. |
| <a name="fld-stats.numcutsadded"></a>`numCutsAdded` | `int` | Total globally valid exact cutting planes separated. |

### <a name="type-response"></a>`response`

```sml
type response = {
  status : status,
  solution : IntInf.int vector,
  objectiveValue : real,
  bestObjectiveBound : real,
  innerObjectiveValue : IntInf.int option,
  innerObjectiveLowerBound : IntInf.int option,
  additionalSolutions : IntInf.int vector vector,
  tightenedVariables : CpModel.int_var vector,
  sufficientAssumptions : CpModel.lit vector,
  solutionInfo : string,
  stats : stats
}
```

Complete CP-SAT solver response matching `CpSolverResponse`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-response.status"></a>`status` | `status` | Termination status ([`Optimal`](#con-optimal), [`Feasible`](#con-feasible), [`Infeasible`](#con-infeasible), [`ModelInvalid`](#con-modelinvalid), [`Unknown`](#con-unknown)). |
| <a name="fld-response.solution"></a>`solution` | `IntInf.int vector` | Best verified assignment aligned with model variables (empty if none). |
| <a name="fld-response.objectivevalue"></a>`objectiveValue` | `real` | Displayed objective value of `solution` (`0.0` if none). |
| <a name="fld-response.bestobjectivebound"></a>`bestObjectiveBound` | `real` | Proven dual objective bound (`0.0` if no objective). |
| <a name="fld-response.innerobjectivevalue"></a>`innerObjectiveValue` | `IntInf.int option` | Exact unscaled inner integer objective of `solution`. |
| <a name="fld-response.innerobjectivelowerbound"></a>`innerObjectiveLowerBound` | `IntInf.int option` | Exact proven lower bound on the inner integer objective. |
| <a name="fld-response.additionalsolutions"></a>`additionalSolutions` | `IntInf.int vector vector` | Enumerated feasible solutions when enumeration is active. |
| <a name="fld-response.tightenedvariables"></a>`tightenedVariables` | `CpModel.int_var vector` | Optionally tightened variable domains at root. |
| <a name="fld-response.sufficientassumptions"></a>`sufficientAssumptions` | `CpModel.lit vector` | Subset of model `assumptions` certifying [`Infeasible`](#con-infeasible). |
| <a name="fld-response.solutioninfo"></a>`solutionInfo` | `string` | Diagnostic validation message or termination reason. |
| <a name="fld-response.stats"></a>`stats` | `stats` | Detailed search and LP counters. |

### <a name="val-statustostring"></a>`statusToString`

```sml
val statusToString : status -> string
```

`statusToString st` returns the canonical uppercase status name of `st`.

### <a name="val-solve"></a>`solve`

```sml
val solve : options -> CpModel.t -> response
```

`solve opts model` validates, presolves, and solves `model` under `opts`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded pre-allocation limits.

### <a name="val-solvewithcallback"></a>`solveWithCallback`

```sml
val solveWithCallback :
  options -> (IntInf.int vector * real -> callback_action) -> CpModel.t -> response
```

`solveWithCallback opts onSolution model` solves `model`, invoking `onSolution (sol, objVal)` on each improving solution.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded pre-allocation limits.

### <a name="val-enumerateallsolutions"></a>`enumerateAllSolutions`

```sml
val enumerateAllSolutions :
  options -> (IntInf.int vector -> callback_action) -> CpModel.t -> response
```

`enumerateAllSolutions opts onSolution model` enumerates feasible solutions of `model` until exhausted, capped, or stopped by `onSolution`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded pre-allocation limits.

### <a name="val-solveportfolio"></a>`solvePortfolio`

```sml
val solvePortfolio : options -> portfolio_options -> CpModel.t -> response
```

`solvePortfolio opts pOpts model` solves `model` via the deterministic portfolio under `opts` and `pOpts`.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded pre-allocation limits.

### <a name="val-solveportfoliowithcallback"></a>`solvePortfolioWithCallback`

```sml
val solvePortfolioWithCallback :
  options -> portfolio_options -> (IntInf.int vector * real -> callback_action) -> CpModel.t -> response
```

`solvePortfolioWithCallback opts pOpts onSolution model` runs the portfolio, invoking `onSolution` per improving solution.

**Raises** [`CpSatError.Error`](../sig/CPSAT_ERROR.md#exn-error) (`InvalidConfig` or `LimitExceeded`) on invalid options or exceeded pre-allocation limits.

## See also

[`CP_MODEL`](../sig/CP_MODEL.md), [`CP_MODEL_CHECKER`](../sig/CP_MODEL_CHECKER.md), [`CP_PRESOLVE`](../sig/CP_PRESOLVE.md), [`CPSAT_LIMITS`](../sig/CPSAT_LIMITS.md), [`CPSAT_ERROR`](../sig/CPSAT_ERROR.md)

---

<sub>Generated by runedoc from lib/math/cpsat/cp\_solver\_sig.sml; do not edit.</sub>
