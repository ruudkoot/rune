# signature ORTOOLS_CP_SOLVER

[Google OR-Tools CP-SAT and BOP Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **ORTOOLS_CP_SOLVER**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/sat/ortools\_cp\_solver\_sig.sml](../../../../../lib/compat/ortools/sat/ortools_cp_solver_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_CP_SOLVER
structure OrToolsCpSolver :> ORTOOLS_CP_SOLVER
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsCpSolver`](../str/OrToolsCpSolver.md) | Shallow vendor-isolated Google OR-Tools v10.0 `CpSolver` facade. | [lib/compat/ortools/sat/ortools\_cp\_solver.sml](../../../../../lib/compat/ortools/sat/ortools_cp_solver.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 [`CpSolver`](../../../math/cpsat/str/CpSolver.md) facade.

Wraps [`CpSolver`](../../../math/cpsat/str/CpSolver.md) with OR-Tools-style solving, solution callbacks, full
solution enumeration, variable/Boolean value inspection, objective bounds,
and UNSAT assumption core retrieval.

**Equivalents** Google OR-Tools v10.0 `ortools/sat/cp_model_solver.h`
([`CpSolver`](../../../math/cpsat/str/CpSolver.md), `CpSolverResponse`, `SolutionIntegerValue`, `SolutionBooleanValue`).

## Interface

<pre>
signature ORTOOLS_CP_SOLVER =
sig
  datatype <a href="#type-status">status</a> = datatype CpSolver.status
  datatype <a href="#type-callback_action">callback_action</a> = datatype CpSolver.callback_action
  type <a href="#type-parameters">parameters</a> = CpSolver.options
  type <a href="#type-response">response</a> = CpSolver.response
  val <a href="#val-defaultparameters">defaultParameters</a> : parameters
  val <a href="#val-solve">solve</a> : parameters -&gt; OrToolsCpModel.t -&gt; response
  val <a href="#val-solvedefault">solveDefault</a> : OrToolsCpModel.t -&gt; response
  val <a href="#val-solvewithcallback">solveWithCallback</a> :
    parameters -&gt; (IntInf.int vector * real -&gt; callback_action) -&gt; OrToolsCpModel.t -&gt; response
  val <a href="#val-enumerateallsolutions">enumerateAllSolutions</a> :
    parameters -&gt; (IntInf.int vector -&gt; callback_action) -&gt; OrToolsCpModel.t -&gt; response
  val <a href="#val-value">value</a> : response * OrToolsCpModel.int_var -&gt; IntInf.int
  val <a href="#val-booleanvalue">booleanValue</a> : response * OrToolsCpModel.bool_var -&gt; bool
  val <a href="#val-objectivevalue">objectiveValue</a> : response -&gt; real
  val <a href="#val-bestobjectivebound">bestObjectiveBound</a> : response -&gt; real
  val <a href="#val-statusname">statusName</a> : status -&gt; string
  val <a href="#val-sufficientassumptionsforinfeasibility">sufficientAssumptionsForInfeasibility</a> : response -&gt; OrToolsCpModel.bool_var list
end
</pre>

### <a name="type-status"></a>`status`

```sml
datatype status = datatype CpSolver.status
```

Termination status replicated from [`CpSolver.status`](../../../math/cpsat/sig/CP_SOLVER.md#type-status).

### <a name="type-callback_action"></a>`callback_action`

```sml
datatype callback_action = datatype CpSolver.callback_action
```

Callback action directive replicated from [`CpSolver.callback_action`](../../../math/cpsat/sig/CP_SOLVER.md#type-callback_action).

### <a name="type-parameters"></a>`parameters`

```sml
type parameters = CpSolver.options
```

Solver configuration options aliasing [`CpSolver.options`](../../../math/cpsat/sig/CP_SOLVER.md#type-options).

### <a name="type-response"></a>`response`

```sml
type response = CpSolver.response
```

Complete CP-SAT solver response aliasing [`CpSolver.response`](../../../math/cpsat/sig/CP_SOLVER.md#type-response).

### <a name="val-defaultparameters"></a>`defaultParameters`

```sml
val defaultParameters : parameters
```

Default OR-Tools CP-SAT solver parameters ([`CpSolver.defaultOptions`](../../../math/cpsat/sig/CP_SOLVER.md#val-defaultoptions)).

### <a name="val-solve"></a>`solve`

```sml
val solve : parameters -> OrToolsCpModel.t -> response
```

`solve params model` solves `model` under `params` via [`CpSolver.solve`](../../../math/cpsat/sig/CP_SOLVER.md#val-solve).

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on invalid options or exceeded resource limits.

### <a name="val-solvedefault"></a>`solveDefault`

```sml
val solveDefault : OrToolsCpModel.t -> response
```

`solveDefault model` solves `model` under [`defaultParameters`](#val-defaultparameters).

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on exceeded resource limits.

### <a name="val-solvewithcallback"></a>`solveWithCallback`

```sml
val solveWithCallback :
  parameters -> (IntInf.int vector * real -> callback_action) -> OrToolsCpModel.t -> response
```

`solveWithCallback params onSolution model` solves `model`, invoking `onSolution` on each improving solution.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on invalid options or exceeded resource limits.

### <a name="val-enumerateallsolutions"></a>`enumerateAllSolutions`

```sml
val enumerateAllSolutions :
  parameters -> (IntInf.int vector -> callback_action) -> OrToolsCpModel.t -> response
```

`enumerateAllSolutions params onSolution model` enumerates feasible solutions of `model` via [`CpSolver`](../../../math/cpsat/str/CpSolver.md).

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) on invalid options or exceeded resource limits.

### <a name="val-value"></a>`value`

```sml
val value : response * OrToolsCpModel.int_var -> IntInf.int
```

`value (resp, v)` returns the exact integer value of variable reference `v` in `resp`.

Supports both non-negative and negated variable references.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.InvalidVar`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-invalidvar) if `resp` has no solution or `v` is out of range.

### <a name="val-booleanvalue"></a>`booleanValue`

```sml
val booleanValue : response * OrToolsCpModel.bool_var -> bool
```

`booleanValue (resp, b)` returns the Boolean value of literal `b` in `resp`.

**Raises** [`CpSatError.Error`](../../../math/cpsat/sig/CPSAT_ERROR.md#exn-error) with [`CpSatError.InvalidVar`](../../../math/cpsat/sig/CPSAT_ERROR.md#con-invalidvar) if `resp` has no solution or `b` is out of range.

### <a name="val-objectivevalue"></a>`objectiveValue`

```sml
val objectiveValue : response -> real
```

`objectiveValue resp` returns the displayed objective value of `resp`.

### <a name="val-bestobjectivebound"></a>`bestObjectiveBound`

```sml
val bestObjectiveBound : response -> real
```

`bestObjectiveBound resp` returns the proven dual objective bound of `resp`.

### <a name="val-statusname"></a>`statusName`

```sml
val statusName : status -> string
```

`statusName st` returns the canonical uppercase status name of `st`.

### <a name="val-sufficientassumptionsforinfeasibility"></a>`sufficientAssumptionsForInfeasibility`

```sml
val sufficientAssumptionsForInfeasibility : response -> OrToolsCpModel.bool_var list
```

`sufficientAssumptionsForInfeasibility resp` returns the UNSAT assumption core literals of `resp`.

## See also

`CP_SOLVER`, [`ORTOOLS_CP_MODEL`](../sig/ORTOOLS_CP_MODEL.md), [`ORTOOLS_CP_PROTO`](../sig/ORTOOLS_CP_PROTO.md)

---

<sub>Generated by runedoc from lib/compat/ortools/sat/ortools\_cp\_solver\_sig.sml; do not edit.</sub>
