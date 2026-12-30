# structure LieReps

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **LieReps**

|  |  |
| --- | --- |
| Signature | [`LIE_REPS`](../sig/LIE_REPS.md) |
| Status | required |
| Members | 42 |
| Tests | not listed |
| Source | [lib/math/lie/lie\_reps.sml](../../../../../lib/math/lie/lie_reps.sml) |

## Synopsis

```sml
structure LieReps :> LIE_REPS where type root_datum = RootDatum.t and type 'k lie_alg = 'k LieAlg.t
```

Representations of Lie groups and Lie algebras (`H114`): highest-weight
modules `V(lambda)`, Weyl dimension formula, quadratic Casimir eigenvalues,
Freudenthal weight multiplicities, Brauer-Klimyk tensor decompositions,
Adams operations, symmetric/exterior powers, Schur-functor plethysm,
Borel-de Siebenthal and special maximal subalgebra branching rules, and
Littelmann / Kashiwara crystal graphs `B(lambda)` with tensor products.

Pure SML '97 with zero primitives, zero mutable cells, zero non-ASCII bytes, zero
top-level `open`, and zero hidden mutable state.

## Members

What each means is on [`LIE_REPS`](../sig/LIE_REPS.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/LIE_REPS.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`crystal_graph`](../sig/LIE_REPS.md#type-crystal_graph) | `{highestWeight : weight, rootDatum : RootDatum.t, vertices : crystal_vertex vector}` |
| type | [`crystal_vertex`](../sig/LIE_REPS.md#type-crystal_vertex) | `{eArrows : (int * int) list, epsilon : int vector, fArrows : (int * int) list, id : int, label : string, phi : int vector, weight : weight}` |
| type | [`hw_module`](../sig/LIE_REPS.md#type-hw_module) | `{actionMatrices : 'a vector vector vector, dim : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, highestWeight : weight, rootDatum : RootDatum.t, weights : weight vector}` |
| type | [`lie_alg`](../sig/LIE_REPS.md#type-lie_alg) | `'a LieAlg.t` |
| type | [`rep_decomp`](../sig/LIE_REPS.md#type-rep_decomp) | `{rootDatum : RootDatum.t, summands : (weight * IntInf.int) list}` |
| type | [`root_datum`](../sig/LIE_REPS.md#type-root_datum) | `RootDatum.t` |
| type | [`subalgebra_embedding`](../sig/LIE_REPS.md#type-subalgebra_embedding) | `{isRegular : bool, label : string, parent : RootDatum.t, projMatrix : IntMat.t, sub : RootDatum.t}` |
| type | [`weight`](../sig/LIE_REPS.md#type-weight) | `IntInf.int vector` |
| type | [`weight_mult`](../sig/LIE_REPS.md#type-weight_mult) | `{mult : IntInf.int, weight : weight}` |
| val | [`adamsOperation`](../sig/LIE_REPS.md#val-adamsoperation) | `budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`adjointModule`](../sig/LIE_REPS.md#val-adjointmodule) | `'a LieAlg.t * RootDatum.t -> 'a hw_module` |
| val | [`allWeights`](../sig/LIE_REPS.md#val-allweights) | `budget -> RootDatum.t * weight -> (weight_mult list, weight_mult list) MathError.decision` |
| val | [`branch`](../sig/LIE_REPS.md#val-branch) | `budget -> subalgebra_embedding * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`branchWeight`](../sig/LIE_REPS.md#val-branchweight) | `budget -> subalgebra_embedding * weight -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`casimirEigenvalue`](../sig/LIE_REPS.md#val-casimireigenvalue) | `RootDatum.t * weight -> Rational.t` |
| val | [`crystalE`](../sig/LIE_REPS.md#val-crystale) | `crystal_graph * int * int -> int option` |
| val | [`crystalF`](../sig/LIE_REPS.md#val-crystalf) | `crystal_graph * int * int -> int option` |
| val | [`crystalGraph`](../sig/LIE_REPS.md#val-crystalgraph) | `budget -> RootDatum.t * weight -> (crystal_graph, int) MathError.decision` |
| val | [`crystalHighestWeights`](../sig/LIE_REPS.md#val-crystalhighestweights) | `crystal_graph -> weight list` |
| val | [`crystalTensorProduct`](../sig/LIE_REPS.md#val-crystaltensorproduct) | `budget -> crystal_graph * crystal_graph -> (crystal_graph, int) MathError.decision` |
| val | [`decompAdd`](../sig/LIE_REPS.md#val-decompadd) | `rep_decomp * rep_decomp -> rep_decomp` |
| val | [`decompDim`](../sig/LIE_REPS.md#val-decompdim) | `rep_decomp -> IntInf.int` |
| val | [`decompEqual`](../sig/LIE_REPS.md#val-decompequal) | `rep_decomp * rep_decomp -> bool` |
| val | [`decompScale`](../sig/LIE_REPS.md#val-decompscale) | `IntInf.int * rep_decomp -> rep_decomp` |
| val | [`dominantWeights`](../sig/LIE_REPS.md#val-dominantweights) | `budget -> RootDatum.t * weight -> (weight_mult list, weight_mult list) MathError.decision` |
| val | [`dualDecomp`](../sig/LIE_REPS.md#val-dualdecomp) | `rep_decomp -> rep_decomp` |
| val | [`exteriorPower`](../sig/LIE_REPS.md#val-exteriorpower) | `budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`frobeniusSchurIndicator`](../sig/LIE_REPS.md#val-frobeniusschurindicator) | `RootDatum.t * weight -> int` |
| val | [`highestWeightDecomp`](../sig/LIE_REPS.md#val-highestweightdecomp) | `RootDatum.t * weight -> rep_decomp` |
| val | [`highestWeightModule`](../sig/LIE_REPS.md#val-highestweightmodule) | `budget -> 'a LieAlg.t * RootDatum.t * weight -> ('a hw_module, int) MathError.decision` |
| val | [`isDominant`](../sig/LIE_REPS.md#val-isdominant) | `RootDatum.t * weight -> bool` |
| val | [`isSelfDual`](../sig/LIE_REPS.md#val-isselfdual) | `RootDatum.t * weight -> bool` |
| val | [`maximalSubalgebraEmbeddings`](../sig/LIE_REPS.md#val-maximalsubalgebraembeddings) | `RootDatum.t -> subalgebra_embedding list` |
| val | [`plethysm`](../sig/LIE_REPS.md#val-plethysm) | `budget -> rep_decomp * int list -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`regularSubalgebraEmbeddings`](../sig/LIE_REPS.md#val-regularsubalgebraembeddings) | `RootDatum.t -> subalgebra_embedding list` |
| val | [`standardModule`](../sig/LIE_REPS.md#val-standardmodule) | `budget -> 'a LieAlg.t * RootDatum.t -> ('a hw_module, int) MathError.decision` |
| val | [`symmetricPower`](../sig/LIE_REPS.md#val-symmetricpower) | `budget -> rep_decomp * int -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`tensorProduct`](../sig/LIE_REPS.md#val-tensorproduct) | `budget -> rep_decomp * rep_decomp -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`tensorProductWeights`](../sig/LIE_REPS.md#val-tensorproductweights) | `budget -> RootDatum.t * weight * weight -> (rep_decomp, rep_decomp) MathError.decision` |
| val | [`weightMultiplicity`](../sig/LIE_REPS.md#val-weightmultiplicity) | `budget -> RootDatum.t * weight * weight -> (IntInf.int, int) MathError.decision` |
| val | [`weylDimension`](../sig/LIE_REPS.md#val-weyldimension) | `RootDatum.t * weight -> IntInf.int` |

---

<sub>Generated by runedoc from lib/math/lie/lie\_reps.sml; do not edit.</sub>
