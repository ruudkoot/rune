# structure OrToolsLinearSolver

[Google OR-Tools MathOpt and Linear Solver Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **OrToolsLinearSolver**

|  |  |
| --- | --- |
| Signature | [`ORTOOLS_LINEAR_SOLVER`](../sig/ORTOOLS_LINEAR_SOLVER.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/compat/ortools/mathopt/ortools\_linear\_solver.sml](../../../../../lib/compat/ortools/mathopt/ortools_linear_solver.sml) |

## Synopsis

```sml
structure OrToolsLinearSolver :> ORTOOLS_LINEAR_SOLVER
```

Shallow vendor-isolated Google OR-Tools v10.0 legacy `MPSolver` and
`model_builder` compatibility facade delegating 100% to [`OptModel`](../../../math/opt/str/OptModel.md),
[`OptCodec`](../../../math/opt/str/OptCodec.md), [`OptProto`](../../../math/opt-io/str/OptProto.md), [`OptDispatch`](../../../math/combopt/str/OptDispatch.md), and [`OptIis`](../../../math/opt/str/OptIis.md).

## Members

What each means is on [`ORTOOLS_LINEAR_SOLVER`](../sig/ORTOOLS_LINEAR_SOLVER.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`con_id`](../sig/ORTOOLS_LINEAR_SOLVER.md#type-con_id) | `int` |
| type | [`iis_result`](../sig/ORTOOLS_LINEAR_SOLVER.md#type-iis_result) | `{indicatorCons : int list, isInfeasible : bool, isMinimal : bool, iterations : int, linCons : int list, varBounds : (int * OptIis.bound_side) list}` |
| type | [`solution`](../sig/ORTOOLS_LINEAR_SOLVER.md#type-solution) | `{dualRes : real, dualityGap : real, iterations : int, objVal : real, primalRes : real, problemClass : OptModel.problem_class, sdpDuals : real Tensor.t list, sdpPrimals : real Tensor.t list, status : OptLp.status, x : RealVector.vector, yLin : RealVector.vector, zVars : RealVector.vector}` |
| type | [`solver`](../sig/ORTOOLS_LINEAR_SOLVER.md#type-solver) | *a type of its own* |
| datatype | [`solver_id`](../sig/ORTOOLS_LINEAR_SOLVER.md#type-solver_id) | `Glop` &#124; `Pdlp` &#124; `Scip` &#124; `Highs` &#124; `Sat` &#124; `Bop` &#124; `Cbc` &#124; `Clp` &#124; `Auto` |
| datatype | [`status`](../sig/ORTOOLS_LINEAR_SOLVER.md#type-status) | `Optimal` &#124; `Infeasible` &#124; `Unbounded` &#124; `InfeasibleOrUnbounded` &#124; `MaxIter` &#124; `MaxEvals` &#124; `MaxNodes` &#124; `Stalled` &#124; `Suboptimal` |
| type | [`var_id`](../sig/ORTOOLS_LINEAR_SOLVER.md#type-var_id) | `int` |
| val | [`addConstraint`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-addconstraint) | `{lower : real, name : string, upper : real} -> solver -> int * solver` |
| val | [`computeInfeasibleSubsystem`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-computeinfeasiblesubsystem) | `solver -> iis_result` |
| val | [`createSolver`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-createsolver) | `solver_id -> solver` |
| val | [`createSolverFromName`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-createsolverfromname) | `string -> solver` |
| val | [`dualValue`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-dualvalue) | `solution * int -> real` |
| val | [`exportModelAsLpFormat`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-exportmodelaslpformat) | `solver -> string` |
| val | [`exportModelAsMpsFormat`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-exportmodelasmpsformat) | `solver -> string` |
| val | [`exportModelToProto`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-exportmodeltoproto) | `solver -> Word8Vector.vector` |
| val | [`fromOptModel`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-fromoptmodel) | `solver_id * OptModel.t -> solver` |
| val | [`loadModelFromProto`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-loadmodelfromproto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> solver -> solver` |
| val | [`makeBoolVar`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-makeboolvar) | `string -> solver -> int * solver` |
| val | [`makeIntVar`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-makeintvar) | `{lower : real, name : string, upper : real} -> solver -> int * solver` |
| val | [`makeNumVar`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-makenumvar) | `{lower : real, name : string, upper : real} -> solver -> int * solver` |
| val | [`numConstraints`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-numconstraints) | `solver -> int` |
| val | [`numVariables`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-numvariables) | `solver -> int` |
| val | [`objectiveValue`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-objectivevalue) | `solution -> real` |
| val | [`reducedCost`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-reducedcost) | `solution * int -> real` |
| val | [`setCoefficient`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-setcoefficient) | `{coeff : real, con : int, var : int} -> solver -> solver` |
| val | [`setConstraintBounds`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-setconstraintbounds) | `{con : int, lower : real, upper : real} -> solver -> solver` |
| val | [`setMaximization`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-setmaximization) | `solver -> solver` |
| val | [`setMinimization`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-setminimization) | `solver -> solver` |
| val | [`setObjectiveCoefficient`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-setobjectivecoefficient) | `{coeff : real, var : int} -> solver -> solver` |
| val | [`setObjectiveOffset`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-setobjectiveoffset) | `real -> solver -> solver` |
| val | [`setVariableBounds`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-setvariablebounds) | `{lower : real, upper : real, var : int} -> solver -> solver` |
| val | [`solve`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-solve) | `solver -> solution` |
| val | [`solveWithLimits`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-solvewithlimits) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> solver -> solution` |
| val | [`solverId`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-solverid) | `solver -> solver_id` |
| val | [`solverIdFromString`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-solveridfromstring) | `string -> solver_id option` |
| val | [`solverIdToString`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-solveridtostring) | `solver_id -> string` |
| val | [`toOptModel`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-tooptmodel) | `solver -> OptModel.t` |
| val | [`variableValue`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-variablevalue) | `solution * int -> real` |
| val | [`withName`](../sig/ORTOOLS_LINEAR_SOLVER.md#val-withname) | `string * solver -> solver` |

---

<sub>Generated by runedoc from lib/compat/ortools/mathopt/ortools\_linear\_solver.sml; do not edit.</sub>
