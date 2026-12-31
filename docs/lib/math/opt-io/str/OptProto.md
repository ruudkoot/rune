# structure OptProto

[Optimization Problem File I/O and Protobuf Codecs](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **OptProto**

|  |  |
| --- | --- |
| Signature | [`OPT_PROTO`](../sig/OPT_PROTO.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/math/opt/io/opt\_proto.sml](../../../../../lib/math/opt/io/opt_proto.sml) |

## Synopsis

```sml
structure OptProto :> OPT_PROTO
```

Bounded pure-SML binary Protobuf wire codecs for Google OR-Tools v10.0
`MPModelProto`, `MPModelRequest`, `MPSolutionResponse`, `GlopParameters`,
`PrimalDualHybridGradientParams`, and MathOpt `ModelProto`,
`ModelUpdateProto`, `SolveResultProto`, and
`ComputeInfeasibleSubsystemResultProto` over [`ProtoWire`](../../../protobuf/str/ProtoWire.md) and [`ByteBuf`](../../../binary/str/ByteBuf.md).

## Members

What each means is on [`OPT_PROTO`](../sig/OPT_PROTO.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`mathopt_aux_obj_update`](../sig/OPT_PROTO.md#type-mathopt_aux_obj_update) | `{linUpdates : (int * real) list, offsetUpdate : real option, priorityUpdate : int option, senseUpdate : OptLp.sense option}` |
| type | [`mathopt_basis`](../sig/OPT_PROTO.md#type-mathopt_basis) | `{basicDualFeasibility : mathopt_feasibility, constraintStatus : (int * OptLp.basis_status) list, variableStatus : (int * OptLp.basis_status) list}` |
| type | [`mathopt_dual_ray`](../sig/OPT_PROTO.md#type-mathopt_dual_ray) | `{dualValues : (int * real) list, reducedCosts : (int * real) list}` |
| type | [`mathopt_dual_solution`](../sig/OPT_PROTO.md#type-mathopt_dual_solution) | `{dualValues : (int * real) list, feasibilityStatus : mathopt_feasibility, objectiveValue : real option, quadDualValues : (int * real) list, reducedCosts : (int * real) list}` |
| datatype | [`mathopt_feasibility`](../sig/OPT_PROTO.md#type-mathopt_feasibility) | `FeasUnspecified` &#124; `FeasUndetermined` &#124; `FeasFeasible` &#124; `FeasInfeasible` |
| type | [`mathopt_iis`](../sig/OPT_PROTO.md#type-mathopt_iis) | `{feasibility : mathopt_feasibility, isMinimal : bool, subset : mathopt_model_subset}` |
| datatype | [`mathopt_limit`](../sig/OPT_PROTO.md#type-mathopt_limit) | `LimitUnspecified` &#124; `LimitUndetermined` &#124; `LimitIteration` &#124; `LimitTime` &#124; `LimitNode` &#124; `LimitSolution` &#124; `LimitMemory` &#124; `LimitObjective` &#124; `LimitNorm` &#124; `LimitInterrupted` &#124; `LimitSlowProgress` &#124; `LimitOther` &#124; `LimitCutoff` |
| type | [`mathopt_model_subset`](../sig/OPT_PROTO.md#type-mathopt_model_subset) | `{indicatorCons : int list, linCons : (int * OptIis.bound_side) list, quadCons : (int * OptIis.bound_side) list, socCons : int list, sos1Cons : int list, sos2Cons : int list, varBounds : (int * OptIis.bound_side) list, varIntegrality : int list}` |
| type | [`mathopt_new_lin_con`](../sig/OPT_PROTO.md#type-mathopt_new_lin_con) | `{id : int, lower : real, name : string, upper : real}` |
| type | [`mathopt_new_var`](../sig/OPT_PROTO.md#type-mathopt_new_var) | `{id : int, kind : OptMilp.var_kind, lower : real, name : string, upper : real}` |
| type | [`mathopt_primal_solution`](../sig/OPT_PROTO.md#type-mathopt_primal_solution) | `{auxObjectiveValues : (int * real) list, feasibilityStatus : mathopt_feasibility, objectiveValue : real, variableValues : (int * real) list}` |
| type | [`mathopt_quad_con_raw`](../sig/OPT_PROTO.md#type-mathopt_quad_con_raw) | `{lin : (int * real) list, lower : real, name : string, quad : (int * int * real) list, upper : real}` |
| type | [`mathopt_result`](../sig/OPT_PROTO.md#type-mathopt_result) | `{barrierIterations : int, detail : string, dualBound : real, dualRays : mathopt_dual_ray list, dualStatus : mathopt_feasibility, firstOrderIterations : int, limit : mathopt_limit, nodeCount : int, primalBound : real, primalOrDualInfeasible : bool, primalRays : (int * real) list list, primalStatus : mathopt_feasibility, simplexIterations : int, solutions : mathopt_solution list, solveTimeSec : real, status : OptLp.status}` |
| type | [`mathopt_soc_con_raw`](../sig/OPT_PROTO.md#type-mathopt_soc_con_raw) | `{args : ((int * real) list * real) list, name : string, upperBound : (int * real) list * real}` |
| type | [`mathopt_solution`](../sig/OPT_PROTO.md#type-mathopt_solution) | `{basis : mathopt_basis option, dual : mathopt_dual_solution option, primal : mathopt_primal_solution option}` |
| type | [`mathopt_update`](../sig/OPT_PROTO.md#type-mathopt_update) | `{auxObjUpdates : (int * mathopt_aux_obj_update) list, deletedAuxObjs : int list, deletedIndicatorCons : int list, deletedLinCons : int list, deletedQuadCons : int list, deletedSocCons : int list, deletedSos1Cons : int list, deletedSos2Cons : int list, deletedVars : int list, linConLowerUpdates : (int * real) list, linConUpperUpdates : (int * real) list, matrixUpdates : (int * int * real) list, newAuxObjs : (int * {absTol : real, coeffs : (int * real) list, name : string, offset : real, priority : int, relTol : real, sense : OptLp.sense}) list, newIndicatorCons : (int * {activateOnZero : bool, coeffs : (int * real) list, indicatorVar : int, lower : real, name : string, upper : real}) list, newLinCons : mathopt_new_lin_con list, newQuadCons : (int * mathopt_quad_con_raw) list, newSocCons : (int * mathopt_soc_con_raw) list, newSos1Cons : (int * {name : string, vars : int vector, weights : real vector}) list, newSos2Cons : (int * {name : string, vars : int vector, weights : real vector}) list, newVars : mathopt_new_var list, objLinUpdates : (int * real) list, objOffsetUpdate : real option, objPriorityUpdate : int option, objQuadUpdates : (int * int * real) list, objSenseUpdate : OptLp.sense option, varIntUpdates : (int * bool) list, varLowerUpdates : (int * real) list, varUpperUpdates : (int * real) list}` |
| datatype | [`solver_type`](../sig/OPT_PROTO.md#type-solver_type) | `SolverGlop` &#124; `SolverPdlp` &#124; `SolverSat` &#124; `SolverScip` &#124; `SolverHighs` |
| val | [`applyMathOptUpdate`](../sig/OPT_PROTO.md#val-applymathoptupdate) | `mathopt_update -> OptModel.t -> OptModel.t` |
| val | [`decodeGlopParams`](../sig/OPT_PROTO.md#val-decodeglopparams) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> {crossover : bool, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxIter : int, method : OptLp.method, presolve : bool, refactorFreq : int, scale : bool, tolFeas : real, tolGap : real, tolOpt : real}` |
| val | [`decodeMathOptIis`](../sig/OPT_PROTO.md#val-decodemathoptiis) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> {indicatorCons : int list, isInfeasible : bool, isMinimal : bool, iterations : int, linCons : int list, varBounds : (int * OptIis.bound_side) list}` |
| val | [`decodeMathOptIisFull`](../sig/OPT_PROTO.md#val-decodemathoptiisfull) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> mathopt_iis` |
| val | [`decodeMathOptModel`](../sig/OPT_PROTO.md#val-decodemathoptmodel) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> OptModel.t` |
| val | [`decodeMathOptResult`](../sig/OPT_PROTO.md#val-decodemathoptresult) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> mathopt_result` |
| val | [`decodeMathOptUpdate`](../sig/OPT_PROTO.md#val-decodemathoptupdate) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> OptModel.t -> Word8Vector.vector -> OptModel.model_edit list` |
| val | [`decodeMathOptUpdateRaw`](../sig/OPT_PROTO.md#val-decodemathoptupdateraw) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> mathopt_update` |
| val | [`decodeMpModel`](../sig/OPT_PROTO.md#val-decodempmodel) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> OptModel.t` |
| val | [`decodeMpModelRequest`](../sig/OPT_PROTO.md#val-decodempmodelrequest) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> {enableOutput : bool, model : OptModel.t, solverSpecificParams : string, solverType : solver_type, timeLimitSec : real option}` |
| val | [`decodeMpSolution`](../sig/OPT_PROTO.md#val-decodempsolution) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> {objVal : real, status : OptLp.status, x : RealVector.vector, y : RealVector.vector, z : RealVector.vector}` |
| val | [`decodePdlpParams`](../sig/OPT_PROTO.md#val-decodepdlpparams) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> {checkInterval : int, epsDualAbs : real, epsDualInfeas : real, epsDualRel : real, epsGapAbs : real, epsGapRel : real, epsPrimalAbs : real, epsPrimalInfeas : real, epsPrimalRel : real, halpernWeight : real, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxIter : int, maxKktPasses : int, norm : OptPdlp.optimality_norm, pockChambolleAlpha : real, restartScheme : OptPdlp.restart_scheme, ruizIters : int, stepRule : OptPdlp.step_rule, usePockChambolle : bool}` |
| val | [`emptyMathOptUpdate`](../sig/OPT_PROTO.md#val-emptymathoptupdate) | `mathopt_update` |
| val | [`encodeGlopParams`](../sig/OPT_PROTO.md#val-encodeglopparams) | `{crossover : bool, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxIter : int, method : OptLp.method, presolve : bool, refactorFreq : int, scale : bool, tolFeas : real, tolGap : real, tolOpt : real} -> Word8Vector.vector` |
| val | [`encodeMathOptIis`](../sig/OPT_PROTO.md#val-encodemathoptiis) | `{indicatorCons : int list, isInfeasible : bool, isMinimal : bool, iterations : int, linCons : int list, varBounds : (int * OptIis.bound_side) list} -> Word8Vector.vector` |
| val | [`encodeMathOptIisFull`](../sig/OPT_PROTO.md#val-encodemathoptiisfull) | `mathopt_iis -> Word8Vector.vector` |
| val | [`encodeMathOptModel`](../sig/OPT_PROTO.md#val-encodemathoptmodel) | `OptModel.t -> Word8Vector.vector` |
| val | [`encodeMathOptResult`](../sig/OPT_PROTO.md#val-encodemathoptresult) | `mathopt_result -> Word8Vector.vector` |
| val | [`encodeMathOptUpdate`](../sig/OPT_PROTO.md#val-encodemathoptupdate) | `OptModel.t * OptModel.model_edit list -> Word8Vector.vector` |
| val | [`encodeMathOptUpdateRaw`](../sig/OPT_PROTO.md#val-encodemathoptupdateraw) | `mathopt_update -> Word8Vector.vector` |
| val | [`encodeMpModel`](../sig/OPT_PROTO.md#val-encodempmodel) | `OptModel.t -> Word8Vector.vector` |
| val | [`encodeMpModelRequest`](../sig/OPT_PROTO.md#val-encodempmodelrequest) | `{enableOutput : bool, model : OptModel.t, solverSpecificParams : string, solverType : solver_type, timeLimitSec : real option} -> Word8Vector.vector` |
| val | [`encodeMpSolution`](../sig/OPT_PROTO.md#val-encodempsolution) | `{colStatus : OptLp.basis_status vector, dualRes : real, dualityGap : real, infeasibleRay : RealVector.vector option, iterations : int, objVal : real, presolveElimCols : int, presolveElimRows : int, primalRes : real, rowActivity : RealVector.vector, rowStatus : OptLp.basis_status vector, status : OptLp.status, unboundedRay : RealVector.vector option, x : RealVector.vector, y : RealVector.vector, z : RealVector.vector} -> Word8Vector.vector` |
| val | [`encodePdlpParams`](../sig/OPT_PROTO.md#val-encodepdlpparams) | `{checkInterval : int, epsDualAbs : real, epsDualInfeas : real, epsDualRel : real, epsGapAbs : real, epsGapRel : real, epsPrimalAbs : real, epsPrimalInfeas : real, epsPrimalRel : real, halpernWeight : real, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxIter : int, maxKktPasses : int, norm : OptPdlp.optimality_norm, pockChambolleAlpha : real, restartScheme : OptPdlp.restart_scheme, ruizIters : int, stepRule : OptPdlp.step_rule, usePockChambolle : bool} -> Word8Vector.vector` |
| val | [`mathOptResultFromSolution`](../sig/OPT_PROTO.md#val-mathoptresultfromsolution) | `{dualRes : real, dualityGap : real, iterations : int, objVal : real, primalRes : real, problemClass : OptModel.problem_class, sdpDuals : real Tensor.t list, sdpPrimals : real Tensor.t list, status : OptLp.status, x : RealVector.vector, yLin : RealVector.vector, zVars : RealVector.vector} -> mathopt_result` |
| val | [`mathOptResultToSolution`](../sig/OPT_PROTO.md#val-mathoptresulttosolution) | `{numLinCons : int, numVars : int, problemClass : OptModel.problem_class} -> mathopt_result -> {dualRes : real, dualityGap : real, iterations : int, objVal : real, primalRes : real, problemClass : OptModel.problem_class, sdpDuals : real Tensor.t list, sdpPrimals : real Tensor.t list, status : OptLp.status, x : RealVector.vector, yLin : RealVector.vector, zVars : RealVector.vector}` |

---

<sub>Generated by runedoc from lib/math/opt/io/opt\_proto.sml; do not edit.</sub>
