# structure OrToolsCp

[Google OR-Tools Base Compatibility](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **OrToolsCp**

|  |  |
| --- | --- |
| Signature | [`ORTOOLS_CP`](../sig/ORTOOLS_CP.md) |
| Status | required |
| Members | 41 |
| Tests | not listed |
| Source | [lib/compat/ortools/base/ortools\_cp.sml](../../../../../lib/compat/ortools/base/ortools_cp.sml) |

## Synopsis

```sml
structure OrToolsCp :> ORTOOLS_CP
```

Shallow vendor-isolated Google OR-Tools v10.0 classical CP facade
building an immutable specification and delegating 100% to [`FdSolver`](../../../fd/str/FdSolver.md)
inside pure [`solve`](../sig/ORTOOLS_CP.md#val-solve) calls.

## Members

What each means is on [`ORTOOLS_CP`](../sig/ORTOOLS_CP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`int_var`](../sig/ORTOOLS_CP.md#type-int_var) | *a type of its own* |
| type | [`model`](../sig/ORTOOLS_CP.md#type-model) | *a type of its own* |
| type | [`options`](../sig/ORTOOLS_CP.md#type-options) | `{budget : {maxPropSteps : int, maxSearchNodes : int}, maxSolutions : int option, valOrd : FdSolver.val_ord, varSel : FdSolver.var_sel}` |
| datatype | [`rel`](../sig/ORTOOLS_CP.md#type-rel) | `Eq` &#124; `Neq` &#124; `Lt` &#124; `Le` &#124; `Gt` &#124; `Ge` |
| type | [`solution`](../sig/ORTOOLS_CP.md#type-solution) | `IntInf.int vector` |
| type | [`solve_all_result`](../sig/ORTOOLS_CP.md#type-solve_all_result) | `{solutions : solution list, status : status}` |
| type | [`solve_result`](../sig/ORTOOLS_CP.md#type-solve_result) | `{objectiveValue : IntInf.int option, solution : solution option, status : status}` |
| datatype | [`status`](../sig/ORTOOLS_CP.md#type-status) | `Optimal` &#124; `Feasible` &#124; `Infeasible` &#124; `ModelInvalid` &#124; `Unknown` |
| datatype | [`val_ord`](../sig/ORTOOLS_CP.md#type-val_ord) | `Up` &#124; `Down` &#124; `Bisect` |
| datatype | [`var_sel`](../sig/ORTOOLS_CP.md#type-var_sel) | `Leftmost` &#124; `FirstFail` &#124; `FirstFailConstrained` &#124; `MinBound` &#124; `MaxBound` |
| val | [`addAllDifferent`](../sig/ORTOOLS_CP.md#val-addalldifferent) | `int_var list -> model -> model` |
| val | [`addAllDifferentExcept0`](../sig/ORTOOLS_CP.md#val-addalldifferentexcept0) | `int_var list -> model -> model` |
| val | [`addAllowedAssignments`](../sig/ORTOOLS_CP.md#val-addallowedassignments) | `int_var list * IntInf.int list list -> model -> model` |
| val | [`addAutomaton`](../sig/ORTOOLS_CP.md#val-addautomaton) | `int_var list * int * int list * (int * IntInf.int * int) list -> model -> model` |
| val | [`addCircuit`](../sig/ORTOOLS_CP.md#val-addcircuit) | `int_var vector -> model -> model` |
| val | [`addCount`](../sig/ORTOOLS_CP.md#val-addcount) | `int_var list * IntInf.int * int_var -> model -> model` |
| val | [`addCumulative`](../sig/ORTOOLS_CP.md#val-addcumulative) | `{dur : int_var, end_ : int_var, height : int_var, start : int_var} list * int_var -> model -> model` |
| val | [`addDeviation`](../sig/ORTOOLS_CP.md#val-adddeviation) | `int_var list * int_var * int_var -> model -> model` |
| val | [`addDiffn`](../sig/ORTOOLS_CP.md#val-adddiffn) | `{dx : int_var, dy : int_var, x : int_var, y : int_var} list -> model -> model` |
| val | [`addElement`](../sig/ORTOOLS_CP.md#val-addelement) | `int_var * int_var vector * int_var -> model -> model` |
| val | [`addForbiddenAssignments`](../sig/ORTOOLS_CP.md#val-addforbiddenassignments) | `int_var list * IntInf.int list list -> model -> model` |
| val | [`addInverse`](../sig/ORTOOLS_CP.md#val-addinverse) | `int_var vector * int_var vector -> model -> model` |
| val | [`addLinear`](../sig/ORTOOLS_CP.md#val-addlinear) | `(IntInf.int * int_var) list * FdSolver.rel * IntInf.int -> model -> model` |
| val | [`addPack`](../sig/ORTOOLS_CP.md#val-addpack) | `{bins : int_var vector, loads : int_var vector, weights : solution} -> model -> model` |
| val | [`addReservoir`](../sig/ORTOOLS_CP.md#val-addreservoir) | `{events : {active : int_var option, change : IntInf.int, time : int_var} list, maxLevel : IntInf.int, minLevel : IntInf.int} -> model -> model` |
| val | [`boolVar`](../sig/ORTOOLS_CP.md#val-boolvar) | `model -> int_var * model` |
| val | [`clearObjective`](../sig/ORTOOLS_CP.md#val-clearobjective) | `model -> model` |
| val | [`defaultOptions`](../sig/ORTOOLS_CP.md#val-defaultoptions) | `options` |
| val | [`empty`](../sig/ORTOOLS_CP.md#val-empty) | `unit -> model` |
| val | [`intConst`](../sig/ORTOOLS_CP.md#val-intconst) | `IntInf.int -> model -> int_var * model` |
| val | [`intVar`](../sig/ORTOOLS_CP.md#val-intvar) | `IntInf.int * IntInf.int -> model -> int_var * model` |
| val | [`intVarFromDomain`](../sig/ORTOOLS_CP.md#val-intvarfromdomain) | `FdDomain.t -> model -> int_var * model` |
| val | [`maximize`](../sig/ORTOOLS_CP.md#val-maximize) | `int_var -> model -> model` |
| val | [`minimize`](../sig/ORTOOLS_CP.md#val-minimize) | `int_var -> model -> model` |
| val | [`numVars`](../sig/ORTOOLS_CP.md#val-numvars) | `model -> int` |
| val | [`solve`](../sig/ORTOOLS_CP.md#val-solve) | `model -> solve_result` |
| val | [`solveAll`](../sig/ORTOOLS_CP.md#val-solveall) | `model -> solve_all_result` |
| val | [`solveAllWithOptions`](../sig/ORTOOLS_CP.md#val-solveallwithoptions) | `options -> model -> solve_all_result` |
| val | [`solveWithOptions`](../sig/ORTOOLS_CP.md#val-solvewithoptions) | `options -> model -> solve_result` |
| val | [`value`](../sig/ORTOOLS_CP.md#val-value) | `solution * int_var -> IntInf.int` |
| val | [`varIndex`](../sig/ORTOOLS_CP.md#val-varindex) | `int_var -> int` |

---

<sub>Generated by runedoc from lib/compat/ortools/base/ortools\_cp.sml; do not edit.</sub>
