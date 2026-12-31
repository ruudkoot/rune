# structure OrTools.MathOpt

[Google OR-Tools Compatibility](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **OrTools.MathOpt**

|  |  |
| --- | --- |
| Signatures | none: [`ORTOOLS`](../sig/ORTOOLS.md) specifies it inside [`OrTools`](../str/OrTools.md) |
| Status | required |
| Members | 53 |
| Tests | not listed |
| Source | [lib/compat/ortools/ortools.sml](../../../../../lib/compat/ortools/ortools.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | `bound_side` | `LowerBound` &#124; `UpperBound` &#124; `BothBounds` |
| datatype | `callback_action` | `Continue` &#124; `AddLazyConstraints` &#124; `AddUserCuts` &#124; `AddHint` &#124; `Terminate` |
| datatype | `callback_event` | `MipSolution` &#124; `MipNode` &#124; `SolverMessage` |
| type | `con_id` | `int` |
| type | `iis_result` | `{indicatorCons : int list, isInfeasible : bool, isMinimal : bool, iterations : int, linCons : int list, varBounds : (int * OptIis.bound_side) list}` |
| type | `incremental_solver` | *a type of its own* |
| type | `model` | *a type of its own* |
| datatype | `model_edit` | `UpdateVarBounds` &#124; `UpdateVarKind` &#124; `UpdateLinObjCoeff` &#124; `UpdateLinConBounds` &#124; `UpdateLinConCoeff` &#124; `AddVarsEdit` &#124; `AddLinConEdit` &#124; `DeleteVar` &#124; `DeleteLinCon` |
| datatype | `sense` | `Minimize` &#124; `Maximize` |
| datatype | `soc_kind` | `StandardSoc` &#124; `RotatedSoc` |
| type | `solve_params` | `{callback : (OptMilp.callback_event -> OptMilp.callback_action) option, cpLimits : {maxBoolLiterals : int, maxBranches : int, maxBytes : IntInf.int, maxConflicts : int, maxConstraints : int, maxDomainIntervals : int, maxLpSolves : int, maxPresolvePasses : int, maxVars : int}, enableNetworkDetection : bool, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxConflicts : int, maxTimeSteps : int, scaleFactor : int}` |
| type | `solve_result` | `{dualRes : real, dualityGap : real, iterations : int, objVal : real, primalRes : real, problemClass : OptModel.problem_class, sdpDuals : real Tensor.t list, sdpPrimals : real Tensor.t list, status : OptLp.status, x : RealVector.vector, yLin : RealVector.vector, zVars : RealVector.vector}` |
| datatype | `solver_type` | `Auto` &#124; `Glop` &#124; `Pdlp` &#124; `CpSat` &#124; `Highs` &#124; `Gscip` &#124; `Milp` &#124; `MinCostFlow` &#124; `Ipm` &#124; `Bop` &#124; `Qp` &#124; `Socp` &#124; `Sdp` &#124; `Nlp` &#124; `Minlp` |
| datatype | `status` | `Optimal` &#124; `Infeasible` &#124; `Unbounded` &#124; `InfeasibleOrUnbounded` &#124; `MaxIter` &#124; `MaxEvals` &#124; `MaxNodes` &#124; `Stalled` &#124; `Suboptimal` |
| type | `var_id` | `int` |
| datatype | `var_kind` | `Continuous` &#124; `Integer` &#124; `Binary` |
| val | `addAuxiliaryObjective` | `{absTol : real, coeffs : (int * real) list, name : string, offset : real, priority : int, relTol : real, sense : OptLp.sense} -> OrToolsMathOpt.model -> OrToolsMathOpt.model` |
| val | `addBinaryVariable` | `string -> OrToolsMathOpt.model -> int * OrToolsMathOpt.model` |
| val | `addContinuousVariable` | `{lower : real, name : string, upper : real} -> OrToolsMathOpt.model -> int * OrToolsMathOpt.model` |
| val | `addIndicatorConstraint` | `{activateOnZero : bool, coeffs : (int * real) list, indicatorVar : int, lower : real, name : string, upper : real} -> OrToolsMathOpt.model -> int * OrToolsMathOpt.model` |
| val | `addIntegerVariable` | `{lower : real, name : string, upper : real} -> OrToolsMathOpt.model -> int * OrToolsMathOpt.model` |
| val | `addLinearConstraint` | `{coeffs : (int * real) list, lower : real, name : string, upper : real} -> OrToolsMathOpt.model -> int * OrToolsMathOpt.model` |
| val | `addQuadraticConstraint` | `{lin : (int * real) list, lower : real, name : string, q : real SparseMat.t, upper : real} -> OrToolsMathOpt.model -> int * OrToolsMathOpt.model` |
| val | `addSocConstraint` | `{a : real SparseMat.t, b : RealVector.vector, kind : OptModel.soc_kind, name : string} -> OrToolsMathOpt.model -> int * OrToolsMathOpt.model` |
| val | `addSos1Constraint` | `{name : string, vars : int vector, weights : real vector} -> OrToolsMathOpt.model -> int * OrToolsMathOpt.model` |
| val | `addSos2Constraint` | `{name : string, vars : int vector, weights : real vector} -> OrToolsMathOpt.model -> int * OrToolsMathOpt.model` |
| val | `applyEdits` | `OptModel.model_edit list -> OrToolsMathOpt.model -> OrToolsMathOpt.model` |
| val | `computeInfeasibleSubsystem` | `OrToolsMathOpt.solver_type -> solve_params -> OrToolsMathOpt.model -> iis_result` |
| val | `defaultSolveParams` | `solve_params` |
| val | `empty` | `unit -> OrToolsMathOpt.model` |
| val | `exportIisProto` | `iis_result -> Word8Vector.vector` |
| val | `exportModelProto` | `OrToolsMathOpt.model -> Word8Vector.vector` |
| val | `exportResultProto` | `solve_result -> Word8Vector.vector` |
| val | `exportUpdateProto` | `OrToolsMathOpt.model * OptModel.model_edit list -> Word8Vector.vector` |
| val | `fromOptModel` | `OptModel.t -> OrToolsMathOpt.model` |
| val | `importIisProto` | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> iis_result` |
| val | `importModelProto` | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> OrToolsMathOpt.model` |
| val | `importResultProto` | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> OrToolsMathOpt.model -> Word8Vector.vector -> solve_result` |
| val | `importUpdateProto` | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> OrToolsMathOpt.model -> Word8Vector.vector -> OptModel.model_edit list` |
| val | `incrementalModel` | `OrToolsMathOpt.incremental_solver -> OrToolsMathOpt.model` |
| val | `maximize` | `{coeffs : (int * real) list, offset : real} -> OrToolsMathOpt.model -> OrToolsMathOpt.model` |
| val | `minimize` | `{coeffs : (int * real) list, offset : real} -> OrToolsMathOpt.model -> OrToolsMathOpt.model` |
| val | `newIncrementalSolver` | `OrToolsMathOpt.solver_type -> solve_params -> OrToolsMathOpt.model -> OrToolsMathOpt.incremental_solver` |
| val | `numLinearConstraints` | `OrToolsMathOpt.model -> int` |
| val | `numVariables` | `OrToolsMathOpt.model -> int` |
| val | `setQuadraticObjective` | `real SparseMat.t -> OrToolsMathOpt.model -> OrToolsMathOpt.model` |
| val | `setWarmStart` | `{basis : {colStatus : OptLp.basis_status vector, rowStatus : OptLp.basis_status vector} option, primal : RealVector.vector option} -> OrToolsMathOpt.model -> OrToolsMathOpt.model` |
| val | `solve` | `OrToolsMathOpt.solver_type -> solve_params -> OrToolsMathOpt.model -> solve_result` |
| val | `solveIncremental` | `OrToolsMathOpt.incremental_solver -> solve_result * OrToolsMathOpt.incremental_solver` |
| val | `solverTypeToString` | `OrToolsMathOpt.solver_type -> string` |
| val | `toOptModel` | `OrToolsMathOpt.model -> OptModel.t` |
| val | `updateAndSolve` | `OptModel.model_edit list * OrToolsMathOpt.incremental_solver -> solve_result * OrToolsMathOpt.incremental_solver` |
| val | `withName` | `string * OrToolsMathOpt.model -> OrToolsMathOpt.model` |

---

<sub>Generated by runedoc from lib/compat/ortools/ortools.sml; do not edit.</sub>
