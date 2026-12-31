# structure OrToolsPdlp

[Google OR-Tools LP and PDLP Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **OrToolsPdlp**

|  |  |
| --- | --- |
| Signature | [`ORTOOLS_PDLP`](../sig/ORTOOLS_PDLP.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/compat/ortools/lp/ortools\_pdlp.sml](../../../../../lib/compat/ortools/lp/ortools_pdlp.sml) |

## Synopsis

```sml
structure OrToolsPdlp :> ORTOOLS_PDLP
```

Shallow vendor-isolated Google OR-Tools v10.0 PDLP compatibility facade
delegating 100% of matrix-free PDHG solving and Protobuf parameter codecs
to [`OptPdlp`](../../../math/opt/str/OptPdlp.md) and [`OptProto`](../../../math/opt-io/str/OptProto.md).

## Members

What each means is on [`ORTOOLS_PDLP`](../sig/ORTOOLS_PDLP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`optimality_norm`](../sig/ORTOOLS_PDLP.md#type-optimality_norm) | `L2` &#124; `LInf` &#124; `LInfComponentwise` |
| type | [`params`](../sig/ORTOOLS_PDLP.md#type-params) | `{checkInterval : int, epsDualAbs : real, epsDualInfeas : real, epsDualRel : real, epsGapAbs : real, epsGapRel : real, epsPrimalAbs : real, epsPrimalInfeas : real, epsPrimalRel : real, halpernWeight : real, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxIter : int, maxKktPasses : int, norm : OptPdlp.optimality_norm, pockChambolleAlpha : real, restartScheme : OptPdlp.restart_scheme, ruizIters : int, stepRule : OptPdlp.step_rule, usePockChambolle : bool}` |
| type | [`quadratic_program`](../sig/ORTOOLS_PDLP.md#type-quadratic_program) | *a type of its own* |
| datatype | [`restart_scheme`](../sig/ORTOOLS_PDLP.md#type-restart_scheme) | `AdaptiveRestart` &#124; `FixedFrequency` &#124; `NoRestart` |
| datatype | [`sense`](../sig/ORTOOLS_PDLP.md#type-sense) | `Minimize` &#124; `Maximize` |
| type | [`solution`](../sig/ORTOOLS_PDLP.md#type-solution) | `{dualObjVal : real, dualRes : real, dualityGap : real, infeasibleRay : RealVector.vector option, iterations : int, kktPasses : int, objVal : real, primalRes : real, reducedCosts : RealVector.vector, restarts : int, status : OptLp.status, unboundedRay : RealVector.vector option, x : RealVector.vector, y : RealVector.vector}` |
| datatype | [`status`](../sig/ORTOOLS_PDLP.md#type-status) | `Optimal` &#124; `Infeasible` &#124; `Unbounded` &#124; `InfeasibleOrUnbounded` &#124; `MaxIter` &#124; `MaxEvals` &#124; `MaxNodes` &#124; `Stalled` &#124; `Suboptimal` |
| datatype | [`step_rule`](../sig/ORTOOLS_PDLP.md#type-step_rule) | `AdaptiveLinesearch` &#124; `MalitskyPock` &#124; `ConstantStep` |
| val | [`addConstraint`](../sig/ORTOOLS_PDLP.md#val-addconstraint) | `{lower : real, name : string, upper : real} -> quadratic_program -> int * quadratic_program` |
| val | [`addVariable`](../sig/ORTOOLS_PDLP.md#val-addvariable) | `{lower : real, name : string, upper : real} -> quadratic_program -> int * quadratic_program` |
| val | [`decodeParams`](../sig/ORTOOLS_PDLP.md#val-decodeparams) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> params` |
| val | [`defaultParams`](../sig/ORTOOLS_PDLP.md#val-defaultparams) | `params` |
| val | [`empty`](../sig/ORTOOLS_PDLP.md#val-empty) | `unit -> quadratic_program` |
| val | [`encodeParams`](../sig/ORTOOLS_PDLP.md#val-encodeparams) | `params -> Word8Vector.vector` |
| val | [`fromMpModelProto`](../sig/ORTOOLS_PDLP.md#val-frommpmodelproto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> quadratic_program` |
| val | [`fromOptLpProblem`](../sig/ORTOOLS_PDLP.md#val-fromoptlpproblem) | `{a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense} -> quadratic_program` |
| val | [`fromOptModel`](../sig/ORTOOLS_PDLP.md#val-fromoptmodel) | `OptModel.t -> quadratic_program` |
| val | [`fromOptPdlpProblem`](../sig/ORTOOLS_PDLP.md#val-fromoptpdlpproblem) | `{a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, q : RealVector.vector option, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense} -> quadratic_program` |
| val | [`numConstraints`](../sig/ORTOOLS_PDLP.md#val-numconstraints) | `quadratic_program -> int` |
| val | [`numVariables`](../sig/ORTOOLS_PDLP.md#val-numvariables) | `quadratic_program -> int` |
| val | [`primalDualHybridGradient`](../sig/ORTOOLS_PDLP.md#val-primaldualhybridgradient) | `params -> quadratic_program -> solution` |
| val | [`primalDualHybridGradientFromStart`](../sig/ORTOOLS_PDLP.md#val-primaldualhybridgradientfromstart) | `params -> {x0 : RealVector.vector, y0 : RealVector.vector} -> quadratic_program -> solution` |
| val | [`setCoefficient`](../sig/ORTOOLS_PDLP.md#val-setcoefficient) | `{coeff : real, col : int, row : int} -> quadratic_program -> quadratic_program` |
| val | [`setConstraintBounds`](../sig/ORTOOLS_PDLP.md#val-setconstraintbounds) | `{lower : real, row : int, upper : real} -> quadratic_program -> quadratic_program` |
| val | [`setMaximization`](../sig/ORTOOLS_PDLP.md#val-setmaximization) | `bool -> quadratic_program -> quadratic_program` |
| val | [`setObjectiveCoefficient`](../sig/ORTOOLS_PDLP.md#val-setobjectivecoefficient) | `{coeff : real, col : int} -> quadratic_program -> quadratic_program` |
| val | [`setObjectiveDiagonalQuad`](../sig/ORTOOLS_PDLP.md#val-setobjectivediagonalquad) | `{coeff : real, col : int} -> quadratic_program -> quadratic_program` |
| val | [`setObjectiveOffset`](../sig/ORTOOLS_PDLP.md#val-setobjectiveoffset) | `real -> quadratic_program -> quadratic_program` |
| val | [`setVariableBounds`](../sig/ORTOOLS_PDLP.md#val-setvariablebounds) | `{col : int, lower : real, upper : real} -> quadratic_program -> quadratic_program` |
| val | [`solve`](../sig/ORTOOLS_PDLP.md#val-solve) | `quadratic_program -> solution` |
| val | [`toMpModelProto`](../sig/ORTOOLS_PDLP.md#val-tompmodelproto) | `quadratic_program -> Word8Vector.vector` |
| val | [`toOptModel`](../sig/ORTOOLS_PDLP.md#val-tooptmodel) | `quadratic_program -> OptModel.t` |
| val | [`toOptPdlpProblem`](../sig/ORTOOLS_PDLP.md#val-tooptpdlpproblem) | `quadratic_program -> {a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, q : RealVector.vector option, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense}` |
| val | [`withName`](../sig/ORTOOLS_PDLP.md#val-withname) | `string * quadratic_program -> quadratic_program` |

---

<sub>Generated by runedoc from lib/compat/ortools/lp/ortools\_pdlp.sml; do not edit.</sub>
