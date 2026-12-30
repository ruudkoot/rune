# structure CliffordAlg

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **CliffordAlg**

|  |  |
| --- | --- |
| Signature | [`CLIFFORD_ALG`](../sig/CLIFFORD_ALG.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/math/ncalg/clifford\_alg.sml](../../../../../lib/math/ncalg/clifford_alg.sml) |

## Synopsis

```sml
structure CliffordAlg :> CLIFFORD_ALG
```

Clifford algebras `Cl(V, Q)` (`H97`) over arbitrary runtime fields
`'k RingCtx.field_ctx`, including full characteristic-2 quadratic form
support (`v^2 = Q(v) * 1`, `u*v + v*u = B_Q(u, v) * 1`).

## Members

What each means is on [`CLIFFORD_ALG`](../sig/CLIFFORD_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/CLIFFORD_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`elt`](../sig/CLIFFORD_ALG.md#type-elt) | *a type of its own* |
| datatype | [`parity`](../sig/CLIFFORD_ALG.md#type-parity) | `Even` &#124; `Odd` |
| type | [`spinor_rep`](../sig/CLIFFORD_ALG.md#type-spinor_rep) | `{eval : 'a elt -> 'a vector vector, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, genImages : 'a vector vector vector, isFaithful : bool, repDim : int}` |
| type | [`t`](../sig/CLIFFORD_ALG.md#type-t) | *a type of its own* |
| val | [`add`](../sig/CLIFFORD_ALG.md#val-add) | `'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`algebraCtx`](../sig/CLIFFORD_ALG.md#val-algebractx) | `'a t -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : 'a elt * 'a elt -> 'a elt, compare : 'a elt * 'a elt -> order, equal : 'a elt * 'a elt -> bool, isFree : bool, isZero : 'a elt -> bool, name : string, neg : 'a elt -> 'a elt, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a elt -> 'a elt, sub : 'a elt * 'a elt -> 'a elt, toString : 'a elt -> string, zero : 'a elt}, mul : 'a elt * 'a elt -> 'a elt, oneOpt : 'a elt option}` |
| val | [`basisElt`](../sig/CLIFFORD_ALG.md#val-basiselt) | `'a t * int -> 'a elt` |
| val | [`bilinearMatrix`](../sig/CLIFFORD_ALG.md#val-bilinearmatrix) | `'a t -> 'a vector vector` |
| val | [`center`](../sig/CLIFFORD_ALG.md#val-center) | `'a t -> {basis : 'a elt vector, dim : int, pseudoscalarOpt : 'a elt option}` |
| val | [`cliffordConjugation`](../sig/CLIFFORD_ALG.md#val-cliffordconjugation) | `'a t * 'a elt -> 'a elt` |
| val | [`dim`](../sig/CLIFFORD_ALG.md#val-dim) | `'a t -> int` |
| val | [`equal`](../sig/CLIFFORD_ALG.md#val-equal) | `'a t * 'a elt * 'a elt -> bool` |
| val | [`evenPart`](../sig/CLIFFORD_ALG.md#val-evenpart) | `'a t * 'a elt -> 'a elt` |
| val | [`evenSubalgebra`](../sig/CLIFFORD_ALG.md#val-evensubalgebra) | `'a t -> {basis : 'a elt vector, dim : int, mulTables : 'a vector vector vector}` |
| val | [`field`](../sig/CLIFFORD_ALG.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fromBitmaskTerms`](../sig/CLIFFORD_ALG.md#val-frombitmaskterms) | `'a t * (int * 'a) list -> 'a elt` |
| val | [`fromCoords`](../sig/CLIFFORD_ALG.md#val-fromcoords) | `'a t * 'a vector -> 'a elt` |
| val | [`fromDiagonal`](../sig/CLIFFORD_ALG.md#val-fromdiagonal) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector -> 'a t` |
| val | [`fromPolarSpace`](../sig/CLIFFORD_ALG.md#val-frompolarspace) | `budget -> 'a PolarSpace.t -> 'a t` |
| val | [`fromQuadMatrix`](../sig/CLIFFORD_ALG.md#val-fromquadmatrix) | `budget -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a t` |
| val | [`fromScalar`](../sig/CLIFFORD_ALG.md#val-fromscalar) | `'a t * 'a -> 'a elt` |
| val | [`fromVector`](../sig/CLIFFORD_ALG.md#val-fromvector) | `'a t * 'a vector -> 'a elt` |
| val | [`gradePart`](../sig/CLIFFORD_ALG.md#val-gradepart) | `'a t * 'a elt * int -> 'a elt` |
| val | [`invOpt`](../sig/CLIFFORD_ALG.md#val-invopt) | `'a t * 'a elt -> 'a elt option` |
| val | [`isEven`](../sig/CLIFFORD_ALG.md#val-iseven) | `'a t * 'a elt -> bool` |
| val | [`isInLipschitzGroup`](../sig/CLIFFORD_ALG.md#val-isinlipschitzgroup) | `'a t * 'a elt -> bool` |
| val | [`isOdd`](../sig/CLIFFORD_ALG.md#val-isodd) | `'a t * 'a elt -> bool` |
| val | [`isZero`](../sig/CLIFFORD_ALG.md#val-iszero) | `'a t * 'a elt -> bool` |
| val | [`mainInvolution`](../sig/CLIFFORD_ALG.md#val-maininvolution) | `'a t * 'a elt -> 'a elt` |
| val | [`mul`](../sig/CLIFFORD_ALG.md#val-mul) | `'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`neg`](../sig/CLIFFORD_ALG.md#val-neg) | `'a t * 'a elt -> 'a elt` |
| val | [`oddPart`](../sig/CLIFFORD_ALG.md#val-oddpart) | `'a t * 'a elt -> 'a elt` |
| val | [`one`](../sig/CLIFFORD_ALG.md#val-one) | `'a t -> 'a elt` |
| val | [`parityOpt`](../sig/CLIFFORD_ALG.md#val-parityopt) | `'a t * 'a elt -> parity option` |
| val | [`pow`](../sig/CLIFFORD_ALG.md#val-pow) | `'a t * 'a elt * IntInf.int -> 'a elt` |
| val | [`quadMatrix`](../sig/CLIFFORD_ALG.md#val-quadmatrix) | `'a t -> 'a vector vector` |
| val | [`regularMatrixRep`](../sig/CLIFFORD_ALG.md#val-regularmatrixrep) | `'a t -> 'a spinor_rep` |
| val | [`reversion`](../sig/CLIFFORD_ALG.md#val-reversion) | `'a t * 'a elt -> 'a elt` |
| val | [`scale`](../sig/CLIFFORD_ALG.md#val-scale) | `'a t * 'a * 'a elt -> 'a elt` |
| val | [`spinorNorm`](../sig/CLIFFORD_ALG.md#val-spinornorm) | `'a t * 'a elt -> 'a option` |
| val | [`spinorRep`](../sig/CLIFFORD_ALG.md#val-spinorrep) | `budget -> 'a t -> 'a spinor_rep` |
| val | [`sub`](../sig/CLIFFORD_ALG.md#val-sub) | `'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`toCoords`](../sig/CLIFFORD_ALG.md#val-tocoords) | `'a t * 'a elt -> 'a vector` |
| val | [`toMulTables`](../sig/CLIFFORD_ALG.md#val-tomultables) | `'a t -> 'a vector vector vector` |
| val | [`toString`](../sig/CLIFFORD_ALG.md#val-tostring) | `'a t * 'a elt -> string` |
| val | [`twistedAdjointAction`](../sig/CLIFFORD_ALG.md#val-twistedadjointaction) | `'a t * 'a elt -> 'a vector vector option` |
| val | [`vectorDim`](../sig/CLIFFORD_ALG.md#val-vectordim) | `'a t -> int` |
| val | [`zero`](../sig/CLIFFORD_ALG.md#val-zero) | `'a t -> 'a elt` |

---

<sub>Generated by runedoc from lib/math/ncalg/clifford\_alg.sml; do not edit.</sub>
