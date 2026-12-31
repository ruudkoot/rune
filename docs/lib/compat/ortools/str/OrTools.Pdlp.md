# structure OrTools.Pdlp

[Google OR-Tools Compatibility](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **OrTools.Pdlp**

|  |  |
| --- | --- |
| Signatures | none: [`ORTOOLS`](../sig/ORTOOLS.md) specifies it inside [`OrTools`](../str/OrTools.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/compat/ortools/ortools.sml](../../../../../lib/compat/ortools/ortools.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | `optimality_norm` | `L2` &#124; `LInf` &#124; `LInfComponentwise` |
| type | `params` | `{checkInterval : int, epsDualAbs : real, epsDualInfeas : real, epsDualRel : real, epsGapAbs : real, epsGapRel : real, epsPrimalAbs : real, epsPrimalInfeas : real, epsPrimalRel : real, halpernWeight : real, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxIter : int, maxKktPasses : int, norm : OptPdlp.optimality_norm, pockChambolleAlpha : real, restartScheme : OptPdlp.restart_scheme, ruizIters : int, stepRule : OptPdlp.step_rule, usePockChambolle : bool}` |
| type | `quadratic_program` | *a type of its own* |
| datatype | `restart_scheme` | `AdaptiveRestart` &#124; `FixedFrequency` &#124; `NoRestart` |
| datatype | `sense` | `Minimize` &#124; `Maximize` |
| type | `solution` | `{dualObjVal : real, dualRes : real, dualityGap : real, infeasibleRay : RealVector.vector option, iterations : int, kktPasses : int, objVal : real, primalRes : real, reducedCosts : RealVector.vector, restarts : int, status : OptLp.status, unboundedRay : RealVector.vector option, x : RealVector.vector, y : RealVector.vector}` |
| datatype | `status` | `Optimal` &#124; `Infeasible` &#124; `Unbounded` &#124; `InfeasibleOrUnbounded` &#124; `MaxIter` &#124; `MaxEvals` &#124; `MaxNodes` &#124; `Stalled` &#124; `Suboptimal` |
| datatype | `step_rule` | `AdaptiveLinesearch` &#124; `MalitskyPock` &#124; `ConstantStep` |
| val | `addConstraint` | `{lower : real, name : string, upper : real} -> OrToolsPdlp.quadratic_program -> int * OrToolsPdlp.quadratic_program` |
| val | `addVariable` | `{lower : real, name : string, upper : real} -> OrToolsPdlp.quadratic_program -> int * OrToolsPdlp.quadratic_program` |
| val | `decodeParams` | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> params` |
| val | `defaultParams` | `params` |
| val | `empty` | `unit -> OrToolsPdlp.quadratic_program` |
| val | `encodeParams` | `params -> Word8Vector.vector` |
| val | `fromMpModelProto` | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> OrToolsPdlp.quadratic_program` |
| val | `fromOptLpProblem` | `{a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense} -> OrToolsPdlp.quadratic_program` |
| val | `fromOptModel` | `OptModel.t -> OrToolsPdlp.quadratic_program` |
| val | `fromOptPdlpProblem` | `{a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, q : RealVector.vector option, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense} -> OrToolsPdlp.quadratic_program` |
| val | `numConstraints` | `OrToolsPdlp.quadratic_program -> int` |
| val | `numVariables` | `OrToolsPdlp.quadratic_program -> int` |
| val | `primalDualHybridGradient` | `params -> OrToolsPdlp.quadratic_program -> solution` |
| val | `primalDualHybridGradientFromStart` | `params -> {x0 : RealVector.vector, y0 : RealVector.vector} -> OrToolsPdlp.quadratic_program -> solution` |
| val | `setCoefficient` | `{coeff : real, col : int, row : int} -> OrToolsPdlp.quadratic_program -> OrToolsPdlp.quadratic_program` |
| val | `setConstraintBounds` | `{lower : real, row : int, upper : real} -> OrToolsPdlp.quadratic_program -> OrToolsPdlp.quadratic_program` |
| val | `setMaximization` | `bool -> OrToolsPdlp.quadratic_program -> OrToolsPdlp.quadratic_program` |
| val | `setObjectiveCoefficient` | `{coeff : real, col : int} -> OrToolsPdlp.quadratic_program -> OrToolsPdlp.quadratic_program` |
| val | `setObjectiveDiagonalQuad` | `{coeff : real, col : int} -> OrToolsPdlp.quadratic_program -> OrToolsPdlp.quadratic_program` |
| val | `setObjectiveOffset` | `real -> OrToolsPdlp.quadratic_program -> OrToolsPdlp.quadratic_program` |
| val | `setVariableBounds` | `{col : int, lower : real, upper : real} -> OrToolsPdlp.quadratic_program -> OrToolsPdlp.quadratic_program` |
| val | `solve` | `OrToolsPdlp.quadratic_program -> solution` |
| val | `toMpModelProto` | `OrToolsPdlp.quadratic_program -> Word8Vector.vector` |
| val | `toOptModel` | `OrToolsPdlp.quadratic_program -> OptModel.t` |
| val | `toOptPdlpProblem` | `OrToolsPdlp.quadratic_program -> {a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, q : RealVector.vector option, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense}` |
| val | `withName` | `string * OrToolsPdlp.quadratic_program -> OrToolsPdlp.quadratic_program` |

---

<sub>Generated by runedoc from lib/compat/ortools/ortools.sml; do not edit.</sub>
