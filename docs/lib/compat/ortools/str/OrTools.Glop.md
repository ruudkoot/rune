# structure OrTools.Glop

[Google OR-Tools Compatibility](../README.md) &rsaquo; [Structures](../structures.md) &rsaquo; **OrTools.Glop**

|  |  |
| --- | --- |
| Signatures | none: [`ORTOOLS`](../sig/ORTOOLS.md) specifies it inside [`OrTools`](../str/OrTools.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/compat/ortools/ortools.sml](../../../../../lib/compat/ortools/ortools.sml) |

## Members

The types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | `basis_status` | `Basic` &#124; `AtLower` &#124; `AtUpper` &#124; `FreeSuperbasic` &#124; `Fixed` |
| type | `linear_program` | *a type of its own* |
| datatype | `method` | `DualSimplex` &#124; `PrimalSimplex` &#124; `Sifting` &#124; `Ipm` &#124; `Auto` |
| type | `params` | `{crossover : bool, limits : {maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int}, maxIter : int, method : OptLp.method, presolve : bool, refactorFreq : int, scale : bool, tolFeas : real, tolGap : real, tolOpt : real}` |
| datatype | `sense` | `Minimize` &#124; `Maximize` |
| type | `solution` | `{colStatus : OptLp.basis_status vector, dualRes : real, dualityGap : real, infeasibleRay : RealVector.vector option, iterations : int, objVal : real, presolveElimCols : int, presolveElimRows : int, primalRes : real, rowActivity : RealVector.vector, rowStatus : OptLp.basis_status vector, status : OptLp.status, unboundedRay : RealVector.vector option, x : RealVector.vector, y : RealVector.vector, z : RealVector.vector}` |
| datatype | `status` | `Optimal` &#124; `Infeasible` &#124; `Unbounded` &#124; `InfeasibleOrUnbounded` &#124; `MaxIter` &#124; `MaxEvals` &#124; `MaxNodes` &#124; `Stalled` &#124; `Suboptimal` |
| type | `warm_basis` | `{colStatus : OptLp.basis_status vector, rowStatus : OptLp.basis_status vector}` |
| val | `addConstraint` | `{lower : real, name : string, upper : real} -> OrToolsGlop.linear_program -> int * OrToolsGlop.linear_program` |
| val | `addVariable` | `{lower : real, name : string, upper : real} -> OrToolsGlop.linear_program -> int * OrToolsGlop.linear_program` |
| val | `decodeParams` | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> params` |
| val | `decodeSolution` | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> {objVal : real, status : OptLp.status, x : RealVector.vector, y : RealVector.vector, z : RealVector.vector}` |
| val | `decompose` | `OrToolsGlop.linear_program -> {blocks : (int vector * int vector * OrToolsGlop.linear_program) list}` |
| val | `defaultParams` | `params` |
| val | `empty` | `unit -> OrToolsGlop.linear_program` |
| val | `encodeParams` | `params -> Word8Vector.vector` |
| val | `encodeSolution` | `solution -> Word8Vector.vector` |
| val | `fromLpString` | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> string -> OrToolsGlop.linear_program` |
| val | `fromMpModelProto` | `{maxBbNodes : int, maxBytes : IntInf.int, maxCons : int, maxFuncEvals : int, maxIter : int, maxNnz : int, maxSdpDim : int, maxVars : int} -> Word8Vector.vector -> OrToolsGlop.linear_program` |
| val | `fromOptLpProblem` | `{a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense} -> OrToolsGlop.linear_program` |
| val | `fromOptModel` | `OptModel.t -> OrToolsGlop.linear_program` |
| val | `numConstraints` | `OrToolsGlop.linear_program -> int` |
| val | `numVariables` | `OrToolsGlop.linear_program -> int` |
| val | `setCoefficient` | `{coeff : real, col : int, row : int} -> OrToolsGlop.linear_program -> OrToolsGlop.linear_program` |
| val | `setConstraintBounds` | `{lower : real, row : int, upper : real} -> OrToolsGlop.linear_program -> OrToolsGlop.linear_program` |
| val | `setMaximization` | `bool -> OrToolsGlop.linear_program -> OrToolsGlop.linear_program` |
| val | `setObjectiveCoefficient` | `{coeff : real, col : int} -> OrToolsGlop.linear_program -> OrToolsGlop.linear_program` |
| val | `setObjectiveOffset` | `real -> OrToolsGlop.linear_program -> OrToolsGlop.linear_program` |
| val | `setVariableBounds` | `{col : int, lower : real, upper : real} -> OrToolsGlop.linear_program -> OrToolsGlop.linear_program` |
| val | `solve` | `OrToolsGlop.linear_program -> solution` |
| val | `solveDecomposed` | `params -> OrToolsGlop.linear_program -> solution` |
| val | `solveWarmStart` | `params -> warm_basis option -> OrToolsGlop.linear_program -> solution` |
| val | `solveWithParams` | `params -> OrToolsGlop.linear_program -> solution` |
| val | `toLpString` | `OrToolsGlop.linear_program -> string` |
| val | `toMpModelProto` | `OrToolsGlop.linear_program -> Word8Vector.vector` |
| val | `toOptLpProblem` | `OrToolsGlop.linear_program -> {a : real SparseMat.t, c : RealVector.vector, colLower : RealVector.vector, colUpper : RealVector.vector, objOffset : real, rowLower : RealVector.vector, rowUpper : RealVector.vector, sense : OptLp.sense}` |
| val | `toOptModel` | `OrToolsGlop.linear_program -> OptModel.t` |
| val | `withName` | `string * OrToolsGlop.linear_program -> OrToolsGlop.linear_program` |

---

<sub>Generated by runedoc from lib/compat/ortools/ortools.sml; do not edit.</sub>
