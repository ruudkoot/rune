# structure MagmaLieReps

[Magma V2.30 Lie Theory and Reductive Groups Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaLieReps**

|  |  |
| --- | --- |
| Signature | [`MAGMA_LIE_REPS`](../sig/MAGMA_LIE_REPS.md) |
| Status | required |
| Members | 33 |
| Tests | not listed |
| Source | [lib/compat/magma/lie/magma\_lie\_reps.sml](../../../../../lib/compat/magma/lie/magma_lie_reps.sml) |

## Synopsis

```sml
structure MagmaLieReps :> MAGMA_LIE_REPS where type root_dtm = RootDatum.t and type 'k lie_alg = 'k LieAlg.t and type rep_decomp = LieReps.rep_decomp and type 'k hw_module = 'k LieReps.hw_module and type subalgebra_embedding = LieReps.subalgebra_embedding and type crystal_graph = LieReps.crystal_graph
```

Typed Magma V2.30 Lie representation compatibility facade (`H114`:
[`MagmaLieReps`](MagmaLieReps.md)), dispatching directly to [`LieReps`](../../../math/lie/str/LieReps.md).

## Members

What each means is on [`MAGMA_LIE_REPS`](../sig/MAGMA_LIE_REPS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_LIE_REPS.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`crystal_graph`](../sig/MAGMA_LIE_REPS.md#type-crystal_graph) | `{highestWeight : weight, rootDatum : RootDatum.t, vertices : {eArrows : (int * int) list, epsilon : int vector, fArrows : (int * int) list, id : int, label : string, phi : int vector, weight : weight} vector}` |
| type | [`hw_module`](../sig/MAGMA_LIE_REPS.md#type-hw_module) | `{actionMatrices : 'a vector vector vector, dim : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, highestWeight : weight, rootDatum : RootDatum.t, weights : weight vector}` |
| type | [`lie_alg`](../sig/MAGMA_LIE_REPS.md#type-lie_alg) | `'a LieAlg.t` |
| type | [`rep_decomp`](../sig/MAGMA_LIE_REPS.md#type-rep_decomp) | `{rootDatum : RootDatum.t, summands : (weight * IntInf.int) list}` |
| type | [`root_dtm`](../sig/MAGMA_LIE_REPS.md#type-root_dtm) | `RootDatum.t` |
| type | [`subalgebra_embedding`](../sig/MAGMA_LIE_REPS.md#type-subalgebra_embedding) | `{isRegular : bool, label : string, parent : RootDatum.t, projMatrix : IntMat.t, sub : RootDatum.t}` |
| type | [`weight`](../sig/MAGMA_LIE_REPS.md#type-weight) | `IntInf.int vector` |
| type | [`weight_mult`](../sig/MAGMA_LIE_REPS.md#type-weight_mult) | `{mult : IntInf.int, weight : weight}` |
| val | [`AdamsOperator`](../sig/MAGMA_LIE_REPS.md#val-adamsoperator) | `budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`AdjointRepresentation`](../sig/MAGMA_LIE_REPS.md#val-adjointrepresentation) | `'a LieAlg.t * RootDatum.t -> 'a hw_module` |
| val | [`Branch`](../sig/MAGMA_LIE_REPS.md#val-branch) | `budget -> subalgebra_embedding * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`CrystalE`](../sig/MAGMA_LIE_REPS.md#val-crystale) | `crystal_graph * int * int -> int option` |
| val | [`CrystalF`](../sig/MAGMA_LIE_REPS.md#val-crystalf) | `crystal_graph * int * int -> int option` |
| val | [`CrystalGraph`](../sig/MAGMA_LIE_REPS.md#val-crystalgraph) | `budget -> RootDatum.t * weight -> (crystal_graph, int) MathError.decision` |
| val | [`CrystalTensorProduct`](../sig/MAGMA_LIE_REPS.md#val-crystaltensorproduct) | `budget -> crystal_graph * crystal_graph -> (crystal_graph, int) MathError.decision` |
| val | [`DecompositionDimension`](../sig/MAGMA_LIE_REPS.md#val-decompositiondimension) | `rep_decomp -> IntInf.int` |
| val | [`DefaultBudget`](../sig/MAGMA_LIE_REPS.md#val-defaultbudget) | `budget` |
| val | [`DirectSum`](../sig/MAGMA_LIE_REPS.md#val-directsum) | `rep_decomp * rep_decomp -> rep_decomp` |
| val | [`DominantWeights`](../sig/MAGMA_LIE_REPS.md#val-dominantweights) | `budget -> RootDatum.t * weight -> (weight_mult list, weight_mult list) MathError.decision` |
| val | [`Dual`](../sig/MAGMA_LIE_REPS.md#val-dual) | `rep_decomp -> rep_decomp` |
| val | [`ExteriorPower`](../sig/MAGMA_LIE_REPS.md#val-exteriorpower) | `budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`HighestWeightModule`](../sig/MAGMA_LIE_REPS.md#val-highestweightmodule) | `budget -> 'a LieAlg.t * RootDatum.t * weight -> ('a hw_module, int) MathError.decision` |
| val | [`LieRepresentationDecomposition`](../sig/MAGMA_LIE_REPS.md#val-lierepresentationdecomposition) | `RootDatum.t * weight -> rep_decomp` |
| val | [`MaximalSubalgebras`](../sig/MAGMA_LIE_REPS.md#val-maximalsubalgebras) | `RootDatum.t -> subalgebra_embedding list` |
| val | [`Plethysm`](../sig/MAGMA_LIE_REPS.md#val-plethysm) | `budget -> rep_decomp * int list -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`RegularSubalgebras`](../sig/MAGMA_LIE_REPS.md#val-regularsubalgebras) | `RootDatum.t -> subalgebra_embedding list` |
| val | [`RepresentationDimension`](../sig/MAGMA_LIE_REPS.md#val-representationdimension) | `RootDatum.t * weight -> IntInf.int` |
| val | [`StandardRepresentation`](../sig/MAGMA_LIE_REPS.md#val-standardrepresentation) | `budget -> 'a LieAlg.t * RootDatum.t -> ('a hw_module, int) MathError.decision` |
| val | [`SymmetricPower`](../sig/MAGMA_LIE_REPS.md#val-symmetricpower) | `budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`TensorProduct`](../sig/MAGMA_LIE_REPS.md#val-tensorproduct) | `budget -> rep_decomp * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`WeightMultiplicity`](../sig/MAGMA_LIE_REPS.md#val-weightmultiplicity) | `budget -> RootDatum.t * weight * weight -> (IntInf.int, int) MathError.decision` |
| val | [`Weights`](../sig/MAGMA_LIE_REPS.md#val-weights) | `budget -> RootDatum.t * weight -> (weight_mult list, weight_mult list) MathError.decision` |

---

<sub>Generated by runedoc from lib/compat/magma/lie/magma\_lie\_reps.sml; do not edit.</sub>
