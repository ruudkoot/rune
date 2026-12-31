# structure OrToolsGlop

[Google OR-Tools LP and PDLP Compatibility](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; [Structures](../structures.md) &rsaquo; **OrToolsGlop**

|  |  |
| --- | --- |
| Signature | [`ORTOOLS_GLOP`](../sig/ORTOOLS_GLOP.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/compat/ortools/lp/ortools\_glop.sml](../../../../../lib/compat/ortools/lp/ortools_glop.sml) |

## Synopsis

```sml
structure OrToolsGlop :> ORTOOLS_GLOP
```

Shallow vendor-isolated Google OR-Tools v10.0 Glop LP compatibility facade
delegating 100% of solving, decomposition, `.lp` text, and Protobuf wire
encoding/decoding to [`OptLp`](../../../math/opt/str/OptLp.md), [`OptCodec`](../../../math/opt/str/OptCodec.md), and [`OptProto`](../../../math/opt-io/str/OptProto.md).

## Members

What each means is on [`ORTOOLS_GLOP`](../sig/ORTOOLS_GLOP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`basis_status`](../sig/ORTOOLS_GLOP.md#type-basis_status) | `Basic` &#124; `AtLower` &#124; `AtUpper` &#124; `FreeSuperbasic` &#124; `Fixed` |
| type | [`linear_program`](../sig/ORTOOLS_GLOP.md#type-linear_program) | *a type of its own* |
| datatype | [`method`](../sig/ORTOOLS_GLOP.md#type-method) | `DualSimplex` &#124; `PrimalSimplex` &#124; `Sifting` &#124; `Ipm` &#124; `Auto` |
| type | [`params`](../sig/ORTOOLS_GLOP.md#type-params) | `{crossover : bool, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxIter : int, method : OptLp.method, presolve : bool, refactorFreq : int, scale : bool, tolFeas : real, tolGap : real, tolOpt : real}` |
| datatype | [`sense`](../sig/ORTOOLS_GLOP.md#type-sense) | `Minimize` &#124; `Maximize` |
| type | [`solution`](../sig/ORTOOLS_GLOP.md#type-solution) | `{colStatus : OptLp.basis_status vector, dualRes : real, dualityGap : real, infeasibleRay : RealVector.vector option, iterations : int, objVal : real, presolveElimCols : int, presolveElimRows : int, primalRes : real, rowActivity : RealVector.vector, rowStatus : OptLp.basis_status vector, status : OptLp.status, unboundedRay : RealVector.vector option, x : RealVector.vector, y : RealVector.vector, z : RealVector.vector}` |
| datatype | [`status`](../sig/ORTOOLS_GLOP.md#type-status) | `Optimal` &#124; `Infeasible` &#124; `Unbounded` &#124; `InfeasibleOrUnbounded` &#124; `MaxIter` &#124; `MaxEvals` &#124; `MaxNodes` &#124; `Stalled` &#124; `Suboptimal` |
| type | [`warm_basis`](../sig/ORTOOLS_GLOP.md#type-warm_basis) | `{colStatus : OptLp.basis_status vector, rowStatus : OptLp.basis_status vector}` |
| val | [`addConstraint`](../sig/ORTOOLS_GLOP.md#val-addconstraint) | `{lower : real, name : string, upper : real} -> linear_program -> int * linear_program` |
| val | [`addVariable`](../sig/ORTOOLS_GLOP.md#val-addvariable) | `{lower : real, name : string, upper : real} -> linear_program -> int * linear_program` |
| val | [`decodeParams`](../sig/ORTOOLS_GLOP.md#val-decodeparams) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> params` |
| val | [`decodeSolution`](../sig/ORTOOLS_GLOP.md#val-decodesolution) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> {objVal : real, status : OptLp.status, x : RealVector.vector, y : RealVector.vector, z : RealVector.vector}` |
| val | [`decompose`](../sig/ORTOOLS_GLOP.md#val-decompose) | `linear_program -> {blocks : (int vector * int vector * linear_program) list}` |
| val | [`defaultParams`](../sig/ORTOOLS_GLOP.md#val-defaultparams) | `params` |
| val | [`empty`](../sig/ORTOOLS_GLOP.md#val-empty) | `unit -> linear_program` |
| val | [`encodeParams`](../sig/ORTOOLS_GLOP.md#val-encodeparams) | `params -> Word8Vector.vector` |
| val | [`encodeSolution`](../sig/ORTOOLS_GLOP.md#val-encodesolution) | `solution -> Word8Vector.vector` |
| val | [`fromLpString`](../sig/ORTOOLS_GLOP.md#val-fromlpstring) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> linear_program` |
| val | [`fromMpModelProto`](../sig/ORTOOLS_GLOP.md#val-frommpmodelproto) | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> linear_program` |
| val | [`fromOptLpProblem`](../sig/ORTOOLS_GLOP.md#val-fromoptlpproblem) | `{a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense} -> linear_program` |
| val | [`fromOptModel`](../sig/ORTOOLS_GLOP.md#val-fromoptmodel) | `OptModel.t -> linear_program` |
| val | [`numConstraints`](../sig/ORTOOLS_GLOP.md#val-numconstraints) | `linear_program -> int` |
| val | [`numVariables`](../sig/ORTOOLS_GLOP.md#val-numvariables) | `linear_program -> int` |
| val | [`setCoefficient`](../sig/ORTOOLS_GLOP.md#val-setcoefficient) | `{coeff : real, col : int, row : int} -> linear_program -> linear_program` |
| val | [`setConstraintBounds`](../sig/ORTOOLS_GLOP.md#val-setconstraintbounds) | `{lower : real, row : int, upper : real} -> linear_program -> linear_program` |
| val | [`setMaximization`](../sig/ORTOOLS_GLOP.md#val-setmaximization) | `bool -> linear_program -> linear_program` |
| val | [`setObjectiveCoefficient`](../sig/ORTOOLS_GLOP.md#val-setobjectivecoefficient) | `{coeff : real, col : int} -> linear_program -> linear_program` |
| val | [`setObjectiveOffset`](../sig/ORTOOLS_GLOP.md#val-setobjectiveoffset) | `real -> linear_program -> linear_program` |
| val | [`setVariableBounds`](../sig/ORTOOLS_GLOP.md#val-setvariablebounds) | `{col : int, lower : real, upper : real} -> linear_program -> linear_program` |
| val | [`solve`](../sig/ORTOOLS_GLOP.md#val-solve) | `linear_program -> solution` |
| val | [`solveDecomposed`](../sig/ORTOOLS_GLOP.md#val-solvedecomposed) | `params -> linear_program -> solution` |
| val | [`solveWarmStart`](../sig/ORTOOLS_GLOP.md#val-solvewarmstart) | `params -> warm_basis option -> linear_program -> solution` |
| val | [`solveWithParams`](../sig/ORTOOLS_GLOP.md#val-solvewithparams) | `params -> linear_program -> solution` |
| val | [`toLpString`](../sig/ORTOOLS_GLOP.md#val-tolpstring) | `linear_program -> string` |
| val | [`toMpModelProto`](../sig/ORTOOLS_GLOP.md#val-tompmodelproto) | `linear_program -> Word8Vector.vector` |
| val | [`toOptLpProblem`](../sig/ORTOOLS_GLOP.md#val-tooptlpproblem) | `linear_program -> {a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense}` |
| val | [`toOptModel`](../sig/ORTOOLS_GLOP.md#val-tooptmodel) | `linear_program -> OptModel.t` |
| val | [`withName`](../sig/ORTOOLS_GLOP.md#val-withname) | `string * linear_program -> linear_program` |

---

<sub>Generated by runedoc from lib/compat/ortools/lp/ortools\_glop.sml; do not edit.</sub>
