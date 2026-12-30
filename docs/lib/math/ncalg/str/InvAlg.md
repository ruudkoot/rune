# structure InvAlg

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **InvAlg**

|  |  |
| --- | --- |
| Signature | [`INV_ALG`](../sig/INV_ALG.md) |
| Status | required |
| Members | 43 |
| Tests | not listed |
| Source | [lib/math/ncalg/inv\_alg.sml](../../../../../lib/math/ncalg/inv_alg.sml) |

## Synopsis

```sml
structure InvAlg :> INV_ALG
```

Brooksbank-Wilson algebras with involution (`H96`): `*`\-algebras, adjoint
algebras of systems of reflexive bilinear forms, Cohen-Ivanyos-Wales
Jacobson radical across all characteristics, Taft `*`\-invariant Wedderburn
decomposition, Brooksbank-Wilson classification of simple `*`\-algebras into
[`SymplecticStar`](../sig/INV_ALG.md#con-symplecticstar) / [`OrthogonalStar`](../sig/INV_ALG.md#con-orthogonalstar) / [`UnitaryStar`](../sig/INV_ALG.md#con-unitarystar) / [`ExchangeStar`](../sig/INV_ALG.md#con-exchangestar), and
isometry / pseudo-isometry group generators over finite fields.

## Members

What each means is on [`INV_ALG`](../sig/INV_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/INV_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`elt`](../sig/INV_ALG.md#type-elt) | *a type of its own* |
| type | [`isometry_group`](../sig/INV_ALG.md#type-isometry_group) | `{degree : int, forms : 'a vector vector list, generators : 'a vector vector list, isPseudoIsometry : bool}` |
| type | [`simple_star_factor`](../sig/INV_ALG.md#type-simple_star_factor) | `{dim : int, factor : 'a t, fieldInvolutionOpt : ('a -> 'a) option, formOpt : 'a vector vector option, idempotent : 'a elt, starType : star_simple_type}` |
| datatype | [`star_kind`](../sig/INV_ALG.md#type-star_kind) | `TransposeStar` &#124; `AdjointFormStar` &#124; `GroupInvolutionStar` &#124; `ExplicitStar` |
| datatype | [`star_simple_type`](../sig/INV_ALG.md#type-star_simple_type) | `SymplecticStar` &#124; `OrthogonalStar` &#124; `UnitaryStar` &#124; `ExchangeStar` |
| type | [`t`](../sig/INV_ALG.md#type-t) | *a type of its own* |
| type | [`taft_decomp`](../sig/INV_ALG.md#type-taft_decomp) | `{isRecognised : bool, radicalBasis : 'a elt vector, semisimpleSubalg : 'a t, simpleSummands : 'a simple_star_factor list}` |
| val | [`add`](../sig/INV_ALG.md#val-add) | `'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`adjointAlgebra`](../sig/INV_ALG.md#val-adjointalgebra) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector list -> 'a t` |
| val | [`adjointOfPolarSpace`](../sig/INV_ALG.md#val-adjointofpolarspace) | `budget -> 'a PolarSpace.t -> 'a t` |
| val | [`basis`](../sig/INV_ALG.md#val-basis) | `'a t -> 'a elt vector` |
| val | [`classifySimpleStar`](../sig/INV_ALG.md#val-classifysimplestar) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a t -> star_simple_type * Random.gen` |
| val | [`degreeOpt`](../sig/INV_ALG.md#val-degreeopt) | `'a t -> int option` |
| val | [`dim`](../sig/INV_ALG.md#val-dim) | `'a t -> int` |
| val | [`field`](../sig/INV_ALG.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fromCoords`](../sig/INV_ALG.md#val-fromcoords) | `'a t * 'a vector -> 'a elt` |
| val | [`fromGroupInvolution`](../sig/INV_ALG.md#val-fromgroupinvolution) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * {compare : 'b * 'b -> order, equal : 'b * 'b -> bool, identity : 'b, inv : 'b -> 'b, isAbelian : bool, isIdentity : 'b -> bool, mul : 'b * 'b -> 'b, name : string, orderOpt : IntInf.int option, pow : 'b * IntInf.int -> 'b, randomOpt : (Random.gen -> 'b * Random.gen) option, toString : 'b -> string} * 'b vector -> 'a t` |
| val | [`fromMatrixGensAndStar`](../sig/INV_ALG.md#val-frommatrixgensandstar) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * int * 'a vector vector list * ('a vector vector -> 'a vector vector) -> 'a t` |
| val | [`fromMulTablesAndStar`](../sig/INV_ALG.md#val-frommultablesandstar) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector * 'a vector vector -> 'a t` |
| val | [`isIsometryOfForms`](../sig/INV_ALG.md#val-isisometryofforms) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a vector vector list * 'a vector vector -> bool` |
| val | [`isSimpleStar`](../sig/INV_ALG.md#val-issimplestar) | `budget -> 'a t -> bool` |
| val | [`isSkewSymmetric`](../sig/INV_ALG.md#val-isskewsymmetric) | `'a t * 'a elt -> bool` |
| val | [`isSymmetric`](../sig/INV_ALG.md#val-issymmetric) | `'a t * 'a elt -> bool` |
| val | [`isUnitaryElt`](../sig/INV_ALG.md#val-isunitaryelt) | `'a t * 'a elt -> bool` |
| val | [`isometryGroup`](../sig/INV_ALG.md#val-isometrygroup) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a vector vector list -> 'a isometry_group * Random.gen` |
| val | [`jacobsonRadical`](../sig/INV_ALG.md#val-jacobsonradical) | `budget -> 'a t -> 'a elt vector` |
| val | [`mul`](../sig/INV_ALG.md#val-mul) | `'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`neg`](../sig/INV_ALG.md#val-neg) | `'a t * 'a elt -> 'a elt` |
| val | [`oneOpt`](../sig/INV_ALG.md#val-oneopt) | `'a t -> 'a elt option` |
| val | [`pseudoIsometryGroup`](../sig/INV_ALG.md#val-pseudoisometrygroup) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a vector vector list -> 'a isometry_group * Random.gen` |
| val | [`scale`](../sig/INV_ALG.md#val-scale) | `'a t * 'a * 'a elt -> 'a elt` |
| val | [`skewSymmetricSpace`](../sig/INV_ALG.md#val-skewsymmetricspace) | `'a t -> 'a VecSpace.t` |
| val | [`star`](../sig/INV_ALG.md#val-star) | `'a t * 'a elt -> 'a elt` |
| val | [`starKind`](../sig/INV_ALG.md#val-starkind) | `'a t -> star_kind` |
| val | [`sub`](../sig/INV_ALG.md#val-sub) | `'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`symmetricSpace`](../sig/INV_ALG.md#val-symmetricspace) | `'a t -> 'a VecSpace.t` |
| val | [`taftDecomposition`](../sig/INV_ALG.md#val-taftdecomposition) | `budget -> ('a vector -> ('a vector * int) list) -> 'a t -> 'a taft_decomp` |
| val | [`taftDecompositionFinite`](../sig/INV_ALG.md#val-taftdecompositionfinite) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> Random.gen * 'a t -> 'a taft_decomp * Random.gen` |
| val | [`toCoords`](../sig/INV_ALG.md#val-tocoords) | `'a t * 'a elt -> 'a vector` |
| val | [`toMatrixOpt`](../sig/INV_ALG.md#val-tomatrixopt) | `'a t * 'a elt -> 'a vector vector option` |
| val | [`verifyInvolution`](../sig/INV_ALG.md#val-verifyinvolution) | `'a t -> bool` |
| val | [`zero`](../sig/INV_ALG.md#val-zero) | `'a t -> 'a elt` |

---

<sub>Generated by runedoc from lib/math/ncalg/inv\_alg.sml; do not edit.</sub>
