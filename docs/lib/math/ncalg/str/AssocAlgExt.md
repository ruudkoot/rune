# structure AssocAlgExt

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **AssocAlgExt**

|  |  |
| --- | --- |
| Signature | [`ASSOC_ALG_EXT`](../sig/ASSOC_ALG_EXT.md) |
| Status | required |
| Members | 70 |
| Tests | not listed |
| Source | [lib/math/ncalg/assoc\_alg\_ext.sml](../../../../../lib/math/ncalg/assoc_alg_ext.sml) |

## Synopsis

```sml
structure AssocAlgExt :> ASSOC_ALG_EXT
```

## Members

What each means is on [`ASSOC_ALG_EXT`](../sig/ASSOC_ALG_EXT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/ASSOC_ALG_EXT.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`elt`](../sig/ASSOC_ALG_EXT.md#type-elt) | `'a vector` |
| datatype | [`ideal_side`](../sig/ASSOC_ALG_EXT.md#type-ideal_side) | `LeftIdeal` &#124; `RightIdeal` &#124; `TwoSidedIdeal` |
| type | [`t`](../sig/ASSOC_ALG_EXT.md#type-t) | *a type of its own* |
| type | [`wedderburn_factor`](../sig/ASSOC_ALG_EXT.md#type-wedderburn_factor) | `{algebra : 'a t, centerDim : int, degree : int, idempotent : 'a vector, isSplitMatrix : bool, projection : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}}` |
| type | [`wedderburn_malcev`](../sig/ASSOC_ALG_EXT.md#type-wedderburn_malcev) | `{factors : 'a wedderburn_factor list, isSeparable : bool, radical : 'a VecSpace.t, semisimpleQuotient : 'a t, splittingBasisOpt : 'a vector vector option}` |
| type | [`z_ideal`](../sig/ASSOC_ALG_EXT.md#type-z_ideal) | *a type of its own* |
| type | [`z_order`](../sig/ASSOC_ALG_EXT.md#type-z_order) | *a type of its own* |
| val | [`add`](../sig/ASSOC_ALG_EXT.md#val-add) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`algebraCtx`](../sig/ASSOC_ALG_EXT.md#val-algebractx) | `'a t -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : 'a vector * 'a vector -> 'a vector, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, isFree : bool, isZero : 'a vector -> bool, name : string, neg : 'a vector -> 'a vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector -> 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}, mul : 'a vector * 'a vector -> 'a vector, oneOpt : 'a vector option}` |
| val | [`basisElt`](../sig/ASSOC_ALG_EXT.md#val-basiselt) | `'a t * int -> 'a vector` |
| val | [`center`](../sig/ASSOC_ALG_EXT.md#val-center) | `'a t -> {basis : 'a vector vector, centerAlg : 'a t, inclusion : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}}` |
| val | [`centralPrimitiveIdempotents`](../sig/ASSOC_ALG_EXT.md#val-centralprimitiveidempotents) | `budget -> ('a vector -> ('a vector * int) list) -> 'a t -> 'a vector list` |
| val | [`centralPrimitiveIdempotentsFinite`](../sig/ASSOC_ALG_EXT.md#val-centralprimitiveidempotentsfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a t -> 'a vector list` |
| val | [`centralPrimitiveIdempotentsRat`](../sig/ASSOC_ALG_EXT.md#val-centralprimitiveidempotentsrat) | `budget -> Rational.t t -> Rational.t vector list` |
| val | [`charPoly`](../sig/ASSOC_ALG_EXT.md#val-charpoly) | `'a t * 'a vector -> 'a vector` |
| val | [`dim`](../sig/ASSOC_ALG_EXT.md#val-dim) | `'a t -> int` |
| val | [`directSum`](../sig/ASSOC_ALG_EXT.md#val-directsum) | `'a t * 'a t -> 'a t` |
| val | [`evalPoly`](../sig/ASSOC_ALG_EXT.md#val-evalpoly) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`field`](../sig/ASSOC_ALG_EXT.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fromAssocGen`](../sig/ASSOC_ALG_EXT.md#val-fromassocgen) | `{dim : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, mulTables : 'a vector vector vector, oneOpt : 'a vector option} -> 'a t` |
| val | [`fromBasisProducts`](../sig/ASSOC_ALG_EXT.md#val-frombasisproducts) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a t` |
| val | [`fromLegacyAssoc`](../sig/ASSOC_ALG_EXT.md#val-fromlegacyassoc) | `AssocAlg.t -> Rational.t t` |
| val | [`hasUnit`](../sig/ASSOC_ALG_EXT.md#val-hasunit) | `'a t -> bool` |
| val | [`idealAdd`](../sig/ASSOC_ALG_EXT.md#val-idealadd) | `z_ideal * z_ideal -> z_ideal` |
| val | [`idealBasis`](../sig/ASSOC_ALG_EXT.md#val-idealbasis) | `z_ideal -> RatMat.t` |
| val | [`idealMeet`](../sig/ASSOC_ALG_EXT.md#val-idealmeet) | `z_ideal * z_ideal -> z_ideal` |
| val | [`idealMul`](../sig/ASSOC_ALG_EXT.md#val-idealmul) | `z_ideal * z_ideal -> z_ideal` |
| val | [`idealNorm`](../sig/ASSOC_ALG_EXT.md#val-idealnorm) | `z_ideal -> Rational.t` |
| val | [`invOpt`](../sig/ASSOC_ALG_EXT.md#val-invopt) | `'a t * 'a vector -> 'a vector option` |
| val | [`isCommutative`](../sig/ASSOC_ALG_EXT.md#val-iscommutative) | `'a t -> bool` |
| val | [`isMaximalOrder`](../sig/ASSOC_ALG_EXT.md#val-ismaximalorder) | `budget -> z_order -> bool` |
| val | [`isSemisimple`](../sig/ASSOC_ALG_EXT.md#val-issemisimple) | `budget -> 'a t -> bool` |
| val | [`isSimple`](../sig/ASSOC_ALG_EXT.md#val-issimple) | `budget -> 'a t -> bool` |
| val | [`jacobsonRadical`](../sig/ASSOC_ALG_EXT.md#val-jacobsonradical) | `budget -> 'a t -> 'a VecSpace.t` |
| val | [`leftDivOpt`](../sig/ASSOC_ALG_EXT.md#val-leftdivopt) | `'a t * 'a vector * 'a vector -> 'a vector option` |
| val | [`leftMulMatrix`](../sig/ASSOC_ALG_EXT.md#val-leftmulmatrix) | `'a t * 'a vector -> 'a vector vector` |
| val | [`leftOrder`](../sig/ASSOC_ALG_EXT.md#val-leftorder) | `z_ideal -> z_order` |
| val | [`maximalOrder`](../sig/ASSOC_ALG_EXT.md#val-maximalorder) | `budget -> z_order -> z_order` |
| val | [`minPoly`](../sig/ASSOC_ALG_EXT.md#val-minpoly) | `'a t * 'a vector -> 'a vector` |
| val | [`mul`](../sig/ASSOC_ALG_EXT.md#val-mul) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`naturalOrder`](../sig/ASSOC_ALG_EXT.md#val-naturalorder) | `Rational.t t -> z_order` |
| val | [`neg`](../sig/ASSOC_ALG_EXT.md#val-neg) | `'a t * 'a vector -> 'a vector` |
| val | [`norm`](../sig/ASSOC_ALG_EXT.md#val-norm) | `'a t * 'a vector -> 'a` |
| val | [`oneOpt`](../sig/ASSOC_ALG_EXT.md#val-oneopt) | `'a t -> 'a vector option` |
| val | [`opposite`](../sig/ASSOC_ALG_EXT.md#val-opposite) | `'a t -> 'a t` |
| val | [`orderAmbient`](../sig/ASSOC_ALG_EXT.md#val-orderambient) | `z_order -> Rational.t t` |
| val | [`orderBasis`](../sig/ASSOC_ALG_EXT.md#val-orderbasis) | `z_order -> RatMat.t` |
| val | [`orderDiscriminant`](../sig/ASSOC_ALG_EXT.md#val-orderdiscriminant) | `z_order -> IntInf.int` |
| val | [`orderFromBasis`](../sig/ASSOC_ALG_EXT.md#val-orderfrombasis) | `Rational.t t * RatMat.t -> z_order` |
| val | [`orderIdeal`](../sig/ASSOC_ALG_EXT.md#val-orderideal) | `z_order * ideal_side * Rational.t vector list -> z_ideal` |
| val | [`pMaximalOrder`](../sig/ASSOC_ALG_EXT.md#val-pmaximalorder) | `budget -> z_order * IntInf.int -> z_order` |
| val | [`pow`](../sig/ASSOC_ALG_EXT.md#val-pow) | `'a t * 'a vector * IntInf.int -> 'a vector` |
| val | [`quotient`](../sig/ASSOC_ALG_EXT.md#val-quotient) | `'a t * 'a vector vector -> {projection : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, quot : 'a t}` |
| val | [`radicalSeries`](../sig/ASSOC_ALG_EXT.md#val-radicalseries) | `budget -> 'a t -> 'a VecSpace.t list` |
| val | [`rightDivOpt`](../sig/ASSOC_ALG_EXT.md#val-rightdivopt) | `'a t * 'a vector * 'a vector -> 'a vector option` |
| val | [`rightMulMatrix`](../sig/ASSOC_ALG_EXT.md#val-rightmulmatrix) | `'a t * 'a vector -> 'a vector vector` |
| val | [`rightOrder`](../sig/ASSOC_ALG_EXT.md#val-rightorder) | `z_ideal -> z_order` |
| val | [`ringCtx`](../sig/ASSOC_ALG_EXT.md#val-ringctx) | `'a t -> {add : 'a vector * 'a vector -> 'a vector, characteristic : IntInf.int, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, fromInt : IntInf.int -> 'a vector, invOpt : 'a vector -> 'a vector option, isCommutative : bool, isZero : 'a vector -> bool, mul : 'a vector * 'a vector -> 'a vector, name : string, neg : 'a vector -> 'a vector, one : 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}` |
| val | [`scale`](../sig/ASSOC_ALG_EXT.md#val-scale) | `'a t * 'a * 'a vector -> 'a vector` |
| val | [`sub`](../sig/ASSOC_ALG_EXT.md#val-sub) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`subalgebra`](../sig/ASSOC_ALG_EXT.md#val-subalgebra) | `budget -> 'a t * 'a vector list -> {basis : 'a vector vector, inclusion : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, subalg : 'a t}` |
| val | [`tensorProduct`](../sig/ASSOC_ALG_EXT.md#val-tensorproduct) | `budget -> 'a t * 'a t -> 'a t` |
| val | [`toAssocGen`](../sig/ASSOC_ALG_EXT.md#val-toassocgen) | `'a t -> {dim : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, mulTables : 'a vector vector vector, oneOpt : 'a vector option}` |
| val | [`toLegacyAssocOpt`](../sig/ASSOC_ALG_EXT.md#val-tolegacyassocopt) | `Rational.t t -> AssocAlg.t option` |
| val | [`trace`](../sig/ASSOC_ALG_EXT.md#val-trace) | `'a t * 'a vector -> 'a` |
| val | [`wedderburnMalcev`](../sig/ASSOC_ALG_EXT.md#val-wedderburnmalcev) | `budget -> ('a vector -> ('a vector * int) list) -> 'a t -> 'a wedderburn_malcev` |
| val | [`wedderburnMalcevFinite`](../sig/ASSOC_ALG_EXT.md#val-wedderburnmalcevfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a t -> 'a wedderburn_malcev` |
| val | [`wedderburnMalcevRat`](../sig/ASSOC_ALG_EXT.md#val-wedderburnmalcevrat) | `budget -> Rational.t t -> Rational.t wedderburn_malcev` |
| val | [`zero`](../sig/ASSOC_ALG_EXT.md#val-zero) | `'a t -> 'a vector` |

---

<sub>Generated by runedoc from lib/math/ncalg/assoc\_alg\_ext.sml; do not edit.</sub>
