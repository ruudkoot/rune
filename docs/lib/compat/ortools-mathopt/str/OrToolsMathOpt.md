# structure OrToolsMathOpt

[Google OR-Tools MathOpt and Linear Solver Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **OrToolsMathOpt**

|  |  |
| --- | --- |
| Signature | [`ORTOOLS_MATHOPT`](../sig/ORTOOLS_MATHOPT.md) |
| Status | required |
| Members | 53 |
| Tests | not listed |
| Source | [lib/compat/ortools/mathopt/ortools\_mathopt.sml](../../../../../lib/compat/ortools/mathopt/ortools_mathopt.sml) |

## Synopsis

```sml
structure OrToolsMathOpt :> ORTOOLS_MATHOPT
```

Shallow vendor-isolated Google OR-Tools v10.0 MathOpt compatibility facade
delegating 100% of algebraic modeling, multi-backend dispatch, incremental
warm-start sessions, IIS extraction, and Protobuf serialization to
[`OptModel`](../../../math/opt/str/OptModel.md), [`OptDispatch`](../../../math/combopt/str/OptDispatch.md), [`OptIis`](../../../math/opt/str/OptIis.md), and [`OptProto`](../../../math/opt-io/str/OptProto.md).

## Members

What each means is on [`ORTOOLS_MATHOPT`](../sig/ORTOOLS_MATHOPT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`bound_side`](../sig/ORTOOLS_MATHOPT.md#type-bound_side) | `LowerBound` &#124; `UpperBound` &#124; `BothBounds` |
| datatype | [`callback_action`](../sig/ORTOOLS_MATHOPT.md#type-callback_action) | `Continue` &#124; `AddLazyConstraints` &#124; `AddUserCuts` &#124; `AddHint` &#124; `Terminate` |
| datatype | [`callback_event`](../sig/ORTOOLS_MATHOPT.md#type-callback_event) | `MipSolution` &#124; `MipNode` &#124; `SolverMessage` |
| type | [`con_id`](../sig/ORTOOLS_MATHOPT.md#type-con_id) | `int` |
| type | [`iis_result`](../sig/ORTOOLS_MATHOPT.md#type-iis_result) | `{indicatorCons : int list, isInfeasible : bool, isMinimal : bool, iterations : int, linCons : int list, varBounds : (int * OptIis.bound_side) list}` |
| type | [`incremental_solver`](../sig/ORTOOLS_MATHOPT.md#type-incremental_solver) | *a type of its own* |
| type | [`model`](../sig/ORTOOLS_MATHOPT.md#type-model) | *a type of its own* |
| datatype | [`model_edit`](../sig/ORTOOLS_MATHOPT.md#type-model_edit) | `UpdateVarBounds` &#124; `UpdateVarKind` &#124; `UpdateLinObjCoeff` &#124; `UpdateLinConBounds` &#124; `UpdateLinConCoeff` &#124; `AddVarsEdit` &#124; `AddLinConEdit` &#124; `DeleteVar` &#124; `DeleteLinCon` |
| datatype | [`sense`](../sig/ORTOOLS_MATHOPT.md#type-sense) | `Minimize` &#124; `Maximize` |
| datatype | [`soc_kind`](../sig/ORTOOLS_MATHOPT.md#type-soc_kind) | `StandardSoc` &#124; `RotatedSoc` |
| type | [`solve_params`](../sig/ORTOOLS_MATHOPT.md#type-solve_params) | `{callback : (OptMilp.callback_event -> OptMilp.callback_action) option, cpLimits : {maxBoolLiterals : int, maxBranches : int, maxBytes : IntInf.int, maxConflicts : int, maxConstraints : int, maxDomainIntervals : int, maxLpSolves : int, maxPresolvePasses : int, maxVars : int}, enableNetworkDetection : bool, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxConflicts : int, maxTimeSteps : int, scaleFactor : int}` |
| type | [`solve_result`](../sig/ORTOOLS_MATHOPT.md#type-solve_result) | `{dualRes : real, dualityGap : real, iterations : int, objVal : real, primalRes : real, problemClass : OptModel.problem_class, sdpDuals : real Tensor.t list, sdpPrimals : real Tensor.t list, status : OptLp.status, x : RealVector.vector, yLin : RealVector.vector, zVars : RealVector.vector}` |
| datatype | [`solver_type`](../sig/ORTOOLS_MATHOPT.md#type-solver_type) | `Auto` &#124; `Glop` &#124; `Pdlp` &#124; `CpSat` &#124; `Highs` &#124; `Gscip` &#124; `Milp` &#124; `MinCostFlow` &#124; `Ipm` &#124; `Bop` &#124; `Qp` &#124; `Socp` &#124; `Sdp` &#124; `Nlp` &#124; `Minlp` |
| datatype | [`status`](../sig/ORTOOLS_MATHOPT.md#type-status) | `Optimal` &#124; `Infeasible` &#124; `Unbounded` &#124; `InfeasibleOrUnbounded` &#124; `MaxIter` &#124; `MaxEvals` &#124; `MaxNodes` &#124; `Stalled` &#124; `Suboptimal` |
| type | [`var_id`](../sig/ORTOOLS_MATHOPT.md#type-var_id) | `int` |
| datatype | [`var_kind`](../sig/ORTOOLS_MATHOPT.md#type-var_kind) | `Continuous` &#124; `Integer` &#124; `Binary` |
| val | [`addAuxiliaryObjective`](../sig/ORTOOLS_MATHOPT.md#val-addauxiliaryobjective) | `{absTol : real, coeffs : (int * real) list, name : string, offset : real, priority : int, relTol : real, sense : OptLp.sense} -> model -> model` |
| val | [`addBinaryVariable`](../sig/ORTOOLS_MATHOPT.md#val-addbinaryvariable) | `string -> model -> int * model` |
| val | [`addContinuousVariable`](../sig/ORTOOLS_MATHOPT.md#val-addcontinuousvariable) | `{lower : real, name : string, upper : real} -> model -> int * model` |
| val | [`addIndicatorConstraint`](../sig/ORTOOLS_MATHOPT.md#val-addindicatorconstraint) | `{activateOnZero : bool, coeffs : (int * real) list, indicatorVar : int, lower : real, name : string, upper : real} -> model -> int * model` |
| val | [`addIntegerVariable`](../sig/ORTOOLS_MATHOPT.md#val-addintegervariable) | `{lower : real, name : string, upper : real} -> model -> int * model` |
| val | [`addLinearConstraint`](../sig/ORTOOLS_MATHOPT.md#val-addlinearconstraint) | `{coeffs : (int * real) list, lower : real, name : string, upper : real} -> model -> int * model` |
| val | [`addQuadraticConstraint`](../sig/ORTOOLS_MATHOPT.md#val-addquadraticconstraint) | `{lin : (int * real) list, lower : real, name : string, q : real SparseMat.t, upper : real} -> model -> int * model` |
| val | [`addSocConstraint`](../sig/ORTOOLS_MATHOPT.md#val-addsocconstraint) | `{a : real SparseMat.t, b : RealVector.vector, kind : OptModel.soc_kind, name : string} -> model -> int * model` |
| val | [`addSos1Constraint`](../sig/ORTOOLS_MATHOPT.md#val-addsos1constraint) | `{name : string, vars : int vector, weights : real vector} -> model -> int * model` |
| val | [`addSos2Constraint`](../sig/ORTOOLS_MATHOPT.md#val-addsos2constraint) | `{name : string, vars : int vector, weights : real vector} -> model -> int * model` |
| val | [`applyEdits`](../sig/ORTOOLS_MATHOPT.md#val-applyedits) | `OptModel.model_edit list -> model -> model` |
| val | [`computeInfeasibleSubsystem`](../sig/ORTOOLS_MATHOPT.md#val-computeinfeasiblesubsystem) | `solver_type -> solve_params -> model -> iis_result` |
| val | [`defaultSolveParams`](../sig/ORTOOLS_MATHOPT.md#val-defaultsolveparams) | `solve_params` |
| val | [`empty`](../sig/ORTOOLS_MATHOPT.md#val-empty) | `unit -> model` |
| val | [`exportIisProto`](../sig/ORTOOLS_MATHOPT.md#val-exportiisproto) | `iis_result -> Word8Vector.vector` |
| val | [`exportModelProto`](../sig/ORTOOLS_MATHOPT.md#val-exportmodelproto) | `model -> Word8Vector.vector` |
| val | [`exportResultProto`](../sig/ORTOOLS_MATHOPT.md#val-exportresultproto) | `solve_result -> Word8Vector.vector` |
| val | [`exportUpdateProto`](../sig/ORTOOLS_MATHOPT.md#val-exportupdateproto) | `model * OptModel.model_edit list -> Word8Vector.vector` |
| val | [`fromOptModel`](../sig/ORTOOLS_MATHOPT.md#val-fromoptmodel) | `OptModel.t -> model` |
| val | [`importIisProto`](../sig/ORTOOLS_MATHOPT.md#val-importiisproto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> iis_result` |
| val | [`importModelProto`](../sig/ORTOOLS_MATHOPT.md#val-importmodelproto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> model` |
| val | [`importResultProto`](../sig/ORTOOLS_MATHOPT.md#val-importresultproto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> model -> Word8Vector.vector -> solve_result` |
| val | [`importUpdateProto`](../sig/ORTOOLS_MATHOPT.md#val-importupdateproto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> model -> Word8Vector.vector -> OptModel.model_edit list` |
| val | [`incrementalModel`](../sig/ORTOOLS_MATHOPT.md#val-incrementalmodel) | `incremental_solver -> model` |
| val | [`maximize`](../sig/ORTOOLS_MATHOPT.md#val-maximize) | `{coeffs : (int * real) list, offset : real} -> model -> model` |
| val | [`minimize`](../sig/ORTOOLS_MATHOPT.md#val-minimize) | `{coeffs : (int * real) list, offset : real} -> model -> model` |
| val | [`newIncrementalSolver`](../sig/ORTOOLS_MATHOPT.md#val-newincrementalsolver) | `solver_type -> solve_params -> model -> incremental_solver` |
| val | [`numLinearConstraints`](../sig/ORTOOLS_MATHOPT.md#val-numlinearconstraints) | `model -> int` |
| val | [`numVariables`](../sig/ORTOOLS_MATHOPT.md#val-numvariables) | `model -> int` |
| val | [`setQuadraticObjective`](../sig/ORTOOLS_MATHOPT.md#val-setquadraticobjective) | `real SparseMat.t -> model -> model` |
| val | [`setWarmStart`](../sig/ORTOOLS_MATHOPT.md#val-setwarmstart) | `{basis : {colStatus : OptLp.basis_status vector, rowStatus : OptLp.basis_status vector} option, primal : RealVector.vector option} -> model -> model` |
| val | [`solve`](../sig/ORTOOLS_MATHOPT.md#val-solve) | `solver_type -> solve_params -> model -> solve_result` |
| val | [`solveIncremental`](../sig/ORTOOLS_MATHOPT.md#val-solveincremental) | `incremental_solver -> solve_result * incremental_solver` |
| val | [`solverTypeToString`](../sig/ORTOOLS_MATHOPT.md#val-solvertypetostring) | `solver_type -> string` |
| val | [`toOptModel`](../sig/ORTOOLS_MATHOPT.md#val-tooptmodel) | `model -> OptModel.t` |
| val | [`updateAndSolve`](../sig/ORTOOLS_MATHOPT.md#val-updateandsolve) | `OptModel.model_edit list * incremental_solver -> solve_result * incremental_solver` |
| val | [`withName`](../sig/ORTOOLS_MATHOPT.md#val-withname) | `string * model -> model` |

---

<sub>Generated by runedoc from lib/compat/ortools/mathopt/ortools\_mathopt.sml; do not edit.</sub>
