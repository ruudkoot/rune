# structure GenAlg

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **GenAlg**

|  |  |
| --- | --- |
| Signature | [`GEN_ALG`](../sig/GEN_ALG.md) |
| Status | required |
| Members | 63 |
| Tests | not listed |
| Source | [lib/math/ncalg/gen\_alg.sml](../../../../../lib/math/ncalg/gen_alg.sml) |

## Synopsis

```sml
structure GenAlg :> GEN_ALG
```

## Members

What each means is on [`GEN_ALG`](../sig/GEN_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/GEN_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`elt`](../sig/GEN_ALG.md#type-elt) | `'a vector` |
| type | [`ideal`](../sig/GEN_ALG.md#type-ideal) | *a type of its own* |
| datatype | [`ideal_side`](../sig/GEN_ALG.md#type-ideal_side) | `LeftIdeal` &#124; `RightIdeal` &#124; `TwoSidedIdeal` |
| type | [`quotient_result`](../sig/GEN_ALG.md#type-quotient_result) | `{lift : 'a vector -> 'a vector, projection : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, quot : 'a t}` |
| type | [`subalg_result`](../sig/GEN_ALG.md#type-subalg_result) | `{basis : 'a vector vector, inclusion : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, subalg : 'a t}` |
| type | [`t`](../sig/GEN_ALG.md#type-t) | *a type of its own* |
| val | [`add`](../sig/GEN_ALG.md#val-add) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`algebraCtx`](../sig/GEN_ALG.md#val-algebractx) | `'a t -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : 'a vector * 'a vector -> 'a vector, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, isFree : bool, isZero : 'a vector -> bool, name : string, neg : 'a vector -> 'a vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector -> 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}, mul : 'a vector * 'a vector -> 'a vector, oneOpt : 'a vector option}` |
| val | [`annihilator`](../sig/GEN_ALG.md#val-annihilator) | `'a t * 'a VecSpace.t -> 'a VecSpace.t` |
| val | [`associator`](../sig/GEN_ALG.md#val-associator) | `'a t * 'a vector * 'a vector * 'a vector -> 'a vector` |
| val | [`basis`](../sig/GEN_ALG.md#val-basis) | `'a t -> 'a vector vector` |
| val | [`basisProducts`](../sig/GEN_ALG.md#val-basisproducts) | `'a t -> 'a vector vector vector` |
| val | [`center`](../sig/GEN_ALG.md#val-center) | `'a t -> 'a subalg_result` |
| val | [`centroid`](../sig/GEN_ALG.md#val-centroid) | `'a t -> 'a vector vector list` |
| val | [`commutator`](../sig/GEN_ALG.md#val-commutator) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`derivations`](../sig/GEN_ALG.md#val-derivations) | `'a t -> 'a vector vector list` |
| val | [`dim`](../sig/GEN_ALG.md#val-dim) | `'a t -> int` |
| val | [`directSum`](../sig/GEN_ALG.md#val-directsum) | `'a t * 'a t -> 'a t` |
| val | [`equal`](../sig/GEN_ALG.md#val-equal) | `'a t * 'a vector * 'a vector -> bool` |
| val | [`field`](../sig/GEN_ALG.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fromAssocGen`](../sig/GEN_ALG.md#val-fromassocgen) | `{dim : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, mulTables : 'a vector vector vector, oneOpt : 'a vector option} -> 'a t` |
| val | [`fromBasisProducts`](../sig/GEN_ALG.md#val-frombasisproducts) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a t` |
| val | [`fromStructureConstants`](../sig/GEN_ALG.md#val-fromstructureconstants) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * (int * int -> 'a vector) -> 'a t` |
| val | [`hasUnit`](../sig/GEN_ALG.md#val-hasunit) | `'a t -> bool` |
| val | [`ideal`](../sig/GEN_ALG.md#val-ideal) | `budget -> 'a t * ideal_side * 'a vector list -> 'a ideal` |
| val | [`idealBasis`](../sig/GEN_ALG.md#val-idealbasis) | `'a ideal -> 'a vector vector` |
| val | [`idealDim`](../sig/GEN_ALG.md#val-idealdim) | `'a ideal -> int` |
| val | [`idealMeet`](../sig/GEN_ALG.md#val-idealmeet) | `'a ideal * 'a ideal -> 'a ideal` |
| val | [`idealMember`](../sig/GEN_ALG.md#val-idealmember) | `'a ideal * 'a vector -> bool` |
| val | [`idealProduct`](../sig/GEN_ALG.md#val-idealproduct) | `budget -> 'a ideal * 'a ideal -> 'a ideal` |
| val | [`idealSide`](../sig/GEN_ALG.md#val-idealside) | `'a ideal -> ideal_side` |
| val | [`idealSpace`](../sig/GEN_ALG.md#val-idealspace) | `'a ideal -> 'a VecSpace.t` |
| val | [`idealSum`](../sig/GEN_ALG.md#val-idealsum) | `'a ideal * 'a ideal -> 'a ideal` |
| val | [`invOpt`](../sig/GEN_ALG.md#val-invopt) | `'a t * 'a vector -> 'a vector option` |
| val | [`isAlternative`](../sig/GEN_ALG.md#val-isalternative) | `'a t -> bool` |
| val | [`isAssociative`](../sig/GEN_ALG.md#val-isassociative) | `'a t -> bool` |
| val | [`isCommutative`](../sig/GEN_ALG.md#val-iscommutative) | `'a t -> bool` |
| val | [`isJordan`](../sig/GEN_ALG.md#val-isjordan) | `'a t -> bool` |
| val | [`isLie`](../sig/GEN_ALG.md#val-islie) | `'a t -> bool` |
| val | [`isUnit`](../sig/GEN_ALG.md#val-isunit) | `'a t * 'a vector -> bool` |
| val | [`leftAnnihilator`](../sig/GEN_ALG.md#val-leftannihilator) | `'a t * 'a VecSpace.t -> 'a VecSpace.t` |
| val | [`leftMulMatrix`](../sig/GEN_ALG.md#val-leftmulmatrix) | `'a t * 'a vector -> 'a vector vector` |
| val | [`leftNucleus`](../sig/GEN_ALG.md#val-leftnucleus) | `'a t -> 'a VecSpace.t` |
| val | [`midNucleus`](../sig/GEN_ALG.md#val-midnucleus) | `'a t -> 'a VecSpace.t` |
| val | [`mul`](../sig/GEN_ALG.md#val-mul) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`neg`](../sig/GEN_ALG.md#val-neg) | `'a t * 'a vector -> 'a vector` |
| val | [`nucleus`](../sig/GEN_ALG.md#val-nucleus) | `'a t -> 'a VecSpace.t` |
| val | [`oneOpt`](../sig/GEN_ALG.md#val-oneopt) | `'a t -> 'a vector option` |
| val | [`opposite`](../sig/GEN_ALG.md#val-opposite) | `'a t -> 'a t` |
| val | [`quotient`](../sig/GEN_ALG.md#val-quotient) | `'a t * 'a ideal -> 'a quotient_result` |
| val | [`random`](../sig/GEN_ALG.md#val-random) | `Random.gen * (Random.gen -> 'a * Random.gen) * 'a t -> 'a vector * Random.gen` |
| val | [`rightAnnihilator`](../sig/GEN_ALG.md#val-rightannihilator) | `'a t * 'a VecSpace.t -> 'a VecSpace.t` |
| val | [`rightMulMatrix`](../sig/GEN_ALG.md#val-rightmulmatrix) | `'a t * 'a vector -> 'a vector vector` |
| val | [`rightNucleus`](../sig/GEN_ALG.md#val-rightnucleus) | `'a t -> 'a VecSpace.t` |
| val | [`scale`](../sig/GEN_ALG.md#val-scale) | `'a t * 'a * 'a vector -> 'a vector` |
| val | [`sub`](../sig/GEN_ALG.md#val-sub) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`subalgebra`](../sig/GEN_ALG.md#val-subalgebra) | `budget -> 'a t * 'a vector list -> 'a subalg_result` |
| val | [`tensorProduct`](../sig/GEN_ALG.md#val-tensorproduct) | `budget -> 'a t * 'a t -> 'a t` |
| val | [`toAssocGenOpt`](../sig/GEN_ALG.md#val-toassocgenopt) | `'a t -> {dim : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, mulTables : 'a vector vector vector, oneOpt : 'a vector option} option` |
| val | [`toMultilinear`](../sig/GEN_ALG.md#val-tomultilinear) | `'a t -> 'a Multilinear.tensor` |
| val | [`toString`](../sig/GEN_ALG.md#val-tostring) | `'a t * 'a vector -> string` |
| val | [`zero`](../sig/GEN_ALG.md#val-zero) | `'a t -> 'a vector` |

---

<sub>Generated by runedoc from lib/math/ncalg/gen\_alg.sml; do not edit.</sub>
