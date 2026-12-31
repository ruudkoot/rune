# signature ORTOOLS_CP

[Google OR-Tools Base Compatibility](../README.md) &rsaquo; Mathematics &rsaquo; **ORTOOLS_CP**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 41 of 41 entries documented |
| Tests | not listed |
| Source | [lib/compat/ortools/base/ortools\_cp\_sig.sml](../../../../../lib/compat/ortools/base/ortools_cp_sig.sml) |

## Synopsis

```sml
signature ORTOOLS_CP
structure OrToolsCp :> ORTOOLS_CP
```

| Implementation |  | Source |
| --- | --- | --- |
| [`OrToolsCp`](../str/OrToolsCp.md) | Shallow vendor-isolated Google OR-Tools v10.0 classical CP facade building an immutable specification and delegating 100% to `FdSolver` inside pure [`solve`](#val-solve) calls. | [lib/compat/ortools/base/ortools\_cp.sml](../../../../../lib/compat/ortools/base/ortools_cp.sml) |

Shallow vendor-isolated Google OR-Tools v10.0 classical CP facade.

Provides a pure immutable model builder mirroring legacy
`ortools/constraint_solver` and delegates 100% of propagation and search to
[`FdSolver`](../../../fd/str/FdSolver.md) inside pure [`solve`](#val-solve) calls.

**Equivalents** Google OR-Tools v10.0 `ortools/constraint_solver`
(`Solver`, `IntVar`, `AddAllDifferent`, `AddElement`, `AddAllowedAssignments`,
`AddForbiddenAssignments`, `AddInverse`, `AddCumulative`, `AddDiffn`,
`AddPack`, `AddReservoir`, `AddCount`, `AddDeviation`, `AddCircuit`,
`AddAutomaton`).

## Contents

[Types](#types) &middot;
[Model and variable construction](#model-and-variable-construction) &middot;
[Constraints](#constraints) &middot;
[Objective](#objective) &middot;
[Solving and solution access](#solving-and-solution-access)

## Interface

<pre>
signature ORTOOLS_CP =
sig
  type <a href="#type-model">model</a>
  eqtype <a href="#type-int_var">int_var</a>
  datatype <a href="#type-rel">rel</a> = datatype FdSolver.rel
  datatype <a href="#type-var_sel">var_sel</a> = datatype FdSolver.var_sel
  datatype <a href="#type-val_ord">val_ord</a> = datatype FdSolver.val_ord
  datatype <a href="#type-status">status</a> =
      <a href="#con-optimal">Optimal</a>
    | <a href="#con-feasible">Feasible</a>
    | <a href="#con-infeasible">Infeasible</a>
    | <a href="#con-modelinvalid">ModelInvalid</a>
    | <a href="#con-unknown">Unknown</a>
  type <a href="#type-options">options</a> = {
    <a href="#fld-options.varsel">varSel</a> : var_sel,
    <a href="#fld-options.valord">valOrd</a> : val_ord,
    <a href="#fld-options.budget">budget</a> : FdSolver.budget,
    <a href="#fld-options.maxsolutions">maxSolutions</a> : int option
  }
  type <a href="#type-solution">solution</a> = IntInf.int vector
  type <a href="#type-solve_result">solve_result</a> = {
    <a href="#fld-solve_result.status">status</a> : status,
    <a href="#fld-solve_result.solution">solution</a> : solution option,
    <a href="#fld-solve_result.objectivevalue">objectiveValue</a> : IntInf.int option
  }
  type <a href="#type-solve_all_result">solve_all_result</a> = {
    <a href="#fld-solve_all_result.status">status</a> : status,
    <a href="#fld-solve_all_result.solutions">solutions</a> : solution list
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : options
  val <a href="#val-empty">empty</a> : unit -&gt; model
  val <a href="#val-numvars">numVars</a> : model -&gt; int
  val <a href="#val-varindex">varIndex</a> : int_var -&gt; int
  val <a href="#val-intvar">intVar</a> : IntInf.int * IntInf.int -&gt; model -&gt; int_var * model
  val <a href="#val-intvarfromdomain">intVarFromDomain</a> : FdDomain.t -&gt; model -&gt; int_var * model
  val <a href="#val-boolvar">boolVar</a> : model -&gt; int_var * model
  val <a href="#val-intconst">intConst</a> : IntInf.int -&gt; model -&gt; int_var * model
  val <a href="#val-addlinear">addLinear</a> : (IntInf.int * int_var) list * rel * IntInf.int -&gt; model -&gt; model
  val <a href="#val-addalldifferent">addAllDifferent</a> : int_var list -&gt; model -&gt; model
  val <a href="#val-addalldifferentexcept0">addAllDifferentExcept0</a> : int_var list -&gt; model -&gt; model
  val <a href="#val-addelement">addElement</a> : int_var * int_var vector * int_var -&gt; model -&gt; model
  val <a href="#val-addallowedassignments">addAllowedAssignments</a> : int_var list * IntInf.int list list -&gt; model -&gt; model
  val <a href="#val-addforbiddenassignments">addForbiddenAssignments</a> : int_var list * IntInf.int list list -&gt; model -&gt; model
  val <a href="#val-addinverse">addInverse</a> : int_var vector * int_var vector -&gt; model -&gt; model
  val <a href="#val-addcumulative">addCumulative</a> : {<a href="#fld-addcumulative.start">start</a> : int_var, <a href="#fld-addcumulative.dur">dur</a> : int_var, <a href="#fld-addcumulative.end_">end_</a> : int_var, <a href="#fld-addcumulative.height">height</a> : int_var} list * int_var -&gt; model -&gt; model
  val <a href="#val-adddiffn">addDiffn</a> : {<a href="#fld-adddiffn.x">x</a> : int_var, <a href="#fld-adddiffn.dx">dx</a> : int_var, <a href="#fld-adddiffn.y">y</a> : int_var, <a href="#fld-adddiffn.dy">dy</a> : int_var} list -&gt; model -&gt; model
  val <a href="#val-addpack">addPack</a> : {<a href="#fld-addpack.bins">bins</a> : int_var vector, <a href="#fld-addpack.weights">weights</a> : IntInf.int vector, <a href="#fld-addpack.loads">loads</a> : int_var vector} -&gt; model -&gt; model
  val <a href="#val-addreservoir">addReservoir</a> : {<a href="#fld-addreservoir.minlevel">minLevel</a> : IntInf.int, <a href="#fld-addreservoir.maxlevel">maxLevel</a> : IntInf.int,
                      <a href="#fld-addreservoir.events">events</a> : {time : int_var, change : IntInf.int, active : int_var option} list} -&gt; model -&gt; model
  val <a href="#val-addcount">addCount</a> : int_var list * IntInf.int * int_var -&gt; model -&gt; model
  val <a href="#val-adddeviation">addDeviation</a> : int_var list * int_var * int_var -&gt; model -&gt; model
  val <a href="#val-addcircuit">addCircuit</a> : int_var vector -&gt; model -&gt; model
  val <a href="#val-addautomaton">addAutomaton</a> : int_var list * int * int list * (int * IntInf.int * int) list -&gt; model -&gt; model
  val <a href="#val-minimize">minimize</a> : int_var -&gt; model -&gt; model
  val <a href="#val-maximize">maximize</a> : int_var -&gt; model -&gt; model
  val <a href="#val-clearobjective">clearObjective</a> : model -&gt; model
  val <a href="#val-solve">solve</a> : model -&gt; solve_result
  val <a href="#val-solvewithoptions">solveWithOptions</a> : options -&gt; model -&gt; solve_result
  val <a href="#val-solveall">solveAll</a> : model -&gt; solve_all_result
  val <a href="#val-solveallwithoptions">solveAllWithOptions</a> : options -&gt; model -&gt; solve_all_result
  val <a href="#val-value">value</a> : solution * int_var -&gt; IntInf.int
end
</pre>

## Types

### <a name="type-model"></a>`model`

```sml
type model
```

Immutable classical CP model specification with zero exposed mutable state.

### <a name="type-int_var"></a>`int_var`

```sml
eqtype int_var
```

Opaque 0-based handle to an integer decision variable within a [`model`](#type-model).

### <a name="type-rel"></a>`rel`

```sml
datatype rel = datatype FdSolver.rel
```

Linear relation operator replicated from [`FdSolver.rel`](../../../fd/sig/FD_SOLVER.md#type-rel).

### <a name="type-var_sel"></a>`var_sel`

```sml
datatype var_sel = datatype FdSolver.var_sel
```

Variable-selection heuristic replicated from [`FdSolver.var_sel`](../../../fd/sig/FD_SOLVER.md#type-var_sel).

### <a name="type-val_ord"></a>`val_ord`

```sml
datatype val_ord = datatype FdSolver.val_ord
```

Value-ordering strategy replicated from [`FdSolver.val_ord`](../../../fd/sig/FD_SOLVER.md#type-val_ord).

### <a name="type-status"></a>`status`

```sml
datatype status =
    Optimal
  | Feasible
  | Infeasible
  | ModelInvalid
  | Unknown
```

Termination status of a classical CP solve.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-optimal"></a>`Optimal` |  | Proven optimal assignment found (or feasible for satisfaction). |
| <a name="con-feasible"></a>`Feasible` |  | Feasible assignment found before budget or solution cap expired. |
| <a name="con-infeasible"></a>`Infeasible` |  | No assignment satisfies all posted constraints. |
| <a name="con-modelinvalid"></a>`ModelInvalid` |  | Model or options contain invalid variable handles or dimensions. |
| <a name="con-unknown"></a>`Unknown` |  | Search stopped before finding any feasible assignment. |

### <a name="type-options"></a>`options`

```sml
type options = {
  varSel : var_sel,
  valOrd : val_ord,
  budget : FdSolver.budget,
  maxSolutions : int option
}
```

Search options passed to [`solveWithOptions`](#val-solvewithoptions) and [`solveAllWithOptions`](#val-solveallwithoptions).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-options.varsel"></a>`varSel` | `var_sel` | Variable-selection heuristic. |
| <a name="fld-options.valord"></a>`valOrd` | `val_ord` | Value-ordering strategy. |
| <a name="fld-options.budget"></a>`budget` | `FdSolver.budget` | Propagation step and search node budgets. |
| <a name="fld-options.maxsolutions"></a>`maxSolutions` | `int option` | Optional solution cap for [`solveAllWithOptions`](#val-solveallwithoptions). |

### <a name="type-solution"></a>`solution`

```sml
type solution = IntInf.int vector
```

Complete assignment mapping each 0-based variable index to its solved value.

### <a name="type-solve_result"></a>`solve_result`

```sml
type solve_result = {
  status : status,
  solution : solution option,
  objectiveValue : IntInf.int option
}
```

Outcome of [`solve`](#val-solve) and [`solveWithOptions`](#val-solvewithoptions).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve_result.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solve_result.solution"></a>`solution` | `solution option` | Solved variable assignment when [`Optimal`](#con-optimal) or [`Feasible`](#con-feasible). |
| <a name="fld-solve_result.objectivevalue"></a>`objectiveValue` | `IntInf.int option` | Solved objective value when an objective was set. |

### <a name="type-solve_all_result"></a>`solve_all_result`

```sml
type solve_all_result = {
  status : status,
  solutions : solution list
}
```

Outcome of [`solveAll`](#val-solveall) and [`solveAllWithOptions`](#val-solveallwithoptions).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve_all_result.status"></a>`status` | `status` | Solver termination status. |
| <a name="fld-solve_all_result.solutions"></a>`solutions` | `solution list` | All collected feasible assignments in search order. |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : options
```

Default search options (`FirstFailConstrained`, `Up`, [`FdSolver.defaultBudget`](../../../fd/sig/FD_SOLVER.md#val-defaultbudget), uncapped).

## Model and variable construction

### <a name="val-empty"></a>`empty`

```sml
val empty : unit -> model
```

`empty ()` creates an empty immutable CP model with no variables or constraints.

### <a name="val-numvars"></a>`numVars`

```sml
val numVars : model -> int
```

`numVars m` returns the number of decision variables declared in `m`.

### <a name="val-varindex"></a>`varIndex`

```sml
val varIndex : int_var -> int
```

`varIndex v` returns the 0-based variable index of `v`.

### <a name="val-intvar"></a>`intVar`

```sml
val intVar : IntInf.int * IntInf.int -> model -> int_var * model
```

`intVar (lo, hi) m` adds a variable with closed interval domain `[lo, hi]` to `m`.

### <a name="val-intvarfromdomain"></a>`intVarFromDomain`

```sml
val intVarFromDomain : FdDomain.t -> model -> int_var * model
```

`intVarFromDomain dom m` adds a variable with initial domain `dom` to `m`.

### <a name="val-boolvar"></a>`boolVar`

```sml
val boolVar : model -> int_var * model
```

`boolVar m` adds a 0-1 Boolean integer variable to `m`.

### <a name="val-intconst"></a>`intConst`

```sml
val intConst : IntInf.int -> model -> int_var * model
```

`intConst c m` adds a variable fixed to the singleton constant `c` to `m`.

## Constraints

### <a name="val-addlinear"></a>`addLinear`

```sml
val addLinear : (IntInf.int * int_var) list * rel * IntInf.int -> model -> model
```

`addLinear (terms, rel, rhs) m` constrains `sum (c * v) rel rhs` in `m`.

### <a name="val-addalldifferent"></a>`addAllDifferent`

```sml
val addAllDifferent : int_var list -> model -> model
```

`addAllDifferent vars m` constrains all variables in `vars` to take distinct values.

### <a name="val-addalldifferentexcept0"></a>`addAllDifferentExcept0`

```sml
val addAllDifferentExcept0 : int_var list -> model -> model
```

`addAllDifferentExcept0 vars m` constrains all non-zero variables in `vars` to be distinct.

### <a name="val-addelement"></a>`addElement`

```sml
val addElement : int_var * int_var vector * int_var -> model -> model
```

`addElement (idx, arr, valVar) m` constrains 0-based lookup `arr[idx] = valVar`.

### <a name="val-addallowedassignments"></a>`addAllowedAssignments`

```sml
val addAllowedAssignments : int_var list * IntInf.int list list -> model -> model
```

`addAllowedAssignments (vars, tuples) m` restricts `vars` to belong to `tuples`.

### <a name="val-addforbiddenassignments"></a>`addForbiddenAssignments`

```sml
val addForbiddenAssignments : int_var list * IntInf.int list list -> model -> model
```

`addForbiddenAssignments (vars, tuples) m` forbids every tuple in `tuples` for `vars`.

### <a name="val-addinverse"></a>`addInverse`

```sml
val addInverse : int_var vector * int_var vector -> model -> model
```

`addInverse (f, inv) m` constrains 0-based bijection channeling `f[i] = j <=> inv[j] = i`.

### <a name="val-addcumulative"></a>`addCumulative`

```sml
val addCumulative : {start : int_var, dur : int_var, end_ : int_var, height : int_var} list * int_var -> model -> model
```

`addCumulative (tasks, limit) m` constrains cumulative resource usage to at most `limit`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addcumulative.start"></a>`start` | `int_var` |  |
| <a name="fld-addcumulative.dur"></a>`dur` | `int_var` |  |
| <a name="fld-addcumulative.end_"></a>`end_` | `int_var` |  |
| <a name="fld-addcumulative.height"></a>`height` | `int_var` |  |

### <a name="val-adddiffn"></a>`addDiffn`

```sml
val addDiffn : {x : int_var, dx : int_var, y : int_var, dy : int_var} list -> model -> model
```

`addDiffn rects m` constrains 2D boxes `[x, x + dx) x [y, y + dy)` not to overlap.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adddiffn.x"></a>`x` | `int_var` |  |
| <a name="fld-adddiffn.dx"></a>`dx` | `int_var` |  |
| <a name="fld-adddiffn.y"></a>`y` | `int_var` |  |
| <a name="fld-adddiffn.dy"></a>`dy` | `int_var` |  |

### <a name="val-addpack"></a>`addPack`

```sml
val addPack : {bins : int_var vector, weights : IntInf.int vector, loads : int_var vector} -> model -> model
```

`addPack spec m` enforces 0-based 1D bin packing of weighted items into bin loads.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addpack.bins"></a>`bins` | `int_var vector` |  |
| <a name="fld-addpack.weights"></a>`weights` | `IntInf.int vector` |  |
| <a name="fld-addpack.loads"></a>`loads` | `int_var vector` |  |

### <a name="val-addreservoir"></a>`addReservoir`

```sml
val addReservoir : {minLevel : IntInf.int, maxLevel : IntInf.int,
                    events : {time : int_var, change : IntInf.int, active : int_var option} list} -> model -> model
```

`addReservoir spec m` keeps cumulative reservoir levels within `[minLevel, maxLevel]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-addreservoir.minlevel"></a>`minLevel` | `IntInf.int` |  |
| <a name="fld-addreservoir.maxlevel"></a>`maxLevel` | `IntInf.int` |  |
| <a name="fld-addreservoir.events"></a>`events` | `{time : int_var, change : IntInf.int, active : int_var option} list` |  |

### <a name="val-addcount"></a>`addCount`

```sml
val addCount : int_var list * IntInf.int * int_var -> model -> model
```

`addCount (vars, target, cnt) m` constrains `cnt` to the number of `vars` equal to `target`.

### <a name="val-adddeviation"></a>`addDeviation`

```sml
val addDeviation : int_var list * int_var * int_var -> model -> model
```

`addDeviation (vars, sumVar, devVar) m` constrains `sum vars = sumVar` and scaled L1 deviation `<= devVar`.

### <a name="val-addcircuit"></a>`addCircuit`

```sml
val addCircuit : int_var vector -> model -> model
```

`addCircuit succs m` constrains `succs` to form a single 0-based Hamiltonian cycle.

### <a name="val-addautomaton"></a>`addAutomaton`

```sml
val addAutomaton : int_var list * int * int list * (int * IntInf.int * int) list -> model -> model
```

`addAutomaton (vars, start, accept, transitions) m` constrains `vars` to an automaton language.

## Objective

### <a name="val-minimize"></a>`minimize`

```sml
val minimize : int_var -> model -> model
```

`minimize v m` sets the objective of `m` to minimize variable `v`.

### <a name="val-maximize"></a>`maximize`

```sml
val maximize : int_var -> model -> model
```

`maximize v m` sets the objective of `m` to maximize variable `v`.

### <a name="val-clearobjective"></a>`clearObjective`

```sml
val clearObjective : model -> model
```

`clearObjective m` removes any optimization objective from `m`.

## Solving and solution access

### <a name="val-solve"></a>`solve`

```sml
val solve : model -> solve_result
```

`solve m` solves `m` under [`defaultOptions`](#val-defaultoptions) by delegating to [`FdSolver`](../../../fd/str/FdSolver.md).

### <a name="val-solvewithoptions"></a>`solveWithOptions`

```sml
val solveWithOptions : options -> model -> solve_result
```

`solveWithOptions opts m` solves `m` under `opts` by delegating to [`FdSolver`](../../../fd/str/FdSolver.md).

### <a name="val-solveall"></a>`solveAll`

```sml
val solveAll : model -> solve_all_result
```

`solveAll m` enumerates all feasible assignments of `m` under [`defaultOptions`](#val-defaultoptions).

### <a name="val-solveallwithoptions"></a>`solveAllWithOptions`

```sml
val solveAllWithOptions : options -> model -> solve_all_result
```

`solveAllWithOptions opts m` enumerates feasible assignments of `m` under `opts`.

### <a name="val-value"></a>`value`

```sml
val value : solution * int_var -> IntInf.int
```

`value (sol, v)` returns the assigned integer value of variable `v` in `sol`.

**Raises** [`Subscript`](../../../basis/sig/GENERAL.md#exn-subscript) if `v` is out of range for `sol`.

## See also

`FD_SOLVER`, `FD_DOMAIN`, [`ORTOOLS_UTIL`](../sig/ORTOOLS_UTIL.md)

---

<sub>Generated by runedoc from lib/compat/ortools/base/ortools\_cp\_sig.sml; do not edit.</sub>
