# structure NonAssocAlg

[Non-Commutative &amp; Finite-Dimensional Algebras](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **NonAssocAlg**

|  |  |
| --- | --- |
| Signature | [`NON_ASSOC_ALG`](../sig/NON_ASSOC_ALG.md) |
| Status | required |
| Members | 55 |
| Tests | not listed |
| Source | [lib/math/ncalg/non\_assoc\_alg.sml](../../../../../lib/math/ncalg/non_assoc_alg.sml) |

## Synopsis

```sml
structure NonAssocAlg :> NON_ASSOC_ALG
```

Non-associative algebras (`H98`): Cayley-Dickson composition and octonion
algebras, split Zorn vector-matrix octonions (valid in all characteristics),
Moufang triality triples, special and spin-factor Jordan algebras, and the
27-dimensional exceptional Albert algebra `H_3(O, Gamma)` with Freudenthal
adjoint `x#`, cubic norm `N(x)`, generic minimal polynomial, Peirce
decomposition, and sparse exact derivation algebra (`F_4` of dimension 52).

## Members

What each means is on [`NON_ASSOC_ALG`](../sig/NON_ASSOC_ALG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/NON_ASSOC_ALG.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxAlgDim : int, maxCliffordDim : int, maxGbDegree : int, maxGbOverlaps : int, maxGbPolys : int, maxGroupOrder : int, maxResolutionDeg : int}` |
| type | [`composition_alg`](../sig/NON_ASSOC_ALG.md#type-composition_alg) | *a type of its own* |
| type | [`elt`](../sig/NON_ASSOC_ALG.md#type-elt) | `'a vector` |
| type | [`generic_min_poly`](../sig/NON_ASSOC_ALG.md#type-generic_min_poly) | `{cubicNormOpt : 'a option, degree : int, poly : 'a vector, quadTraceOpt : 'a option, trace : 'a}` |
| type | [`jordan_alg`](../sig/NON_ASSOC_ALG.md#type-jordan_alg) | *a type of its own* |
| type | [`jordan_peirce`](../sig/NON_ASSOC_ALG.md#type-jordan_peirce) | `{idempotent : 'a vector, j0 : 'a VecSpace.t, j1 : 'a VecSpace.t, jHalf : 'a VecSpace.t}` |
| datatype | [`non_assoc_kind`](../sig/NON_ASSOC_ALG.md#type-non_assoc_kind) | `CayleyDicksonAlg` &#124; `OctonionAlg` &#124; `SpecialJordanAlg` &#124; `SpinFactorAlg` &#124; `AlbertAlg` &#124; `GenericNonAssoc` |
| type | [`t`](../sig/NON_ASSOC_ALG.md#type-t) | *a type of its own* |
| type | [`triality_triple`](../sig/NON_ASSOC_ALG.md#type-triality_triple) | `{g1 : 'a vector vector, g2 : 'a vector vector, g3 : 'a vector vector}` |
| val | [`albertAlgebra`](../sig/NON_ASSOC_ALG.md#val-albertalgebra) | `'a composition_alg * ('a * 'a * 'a) -> 'a jordan_alg` |
| val | [`algebraCtx`](../sig/NON_ASSOC_ALG.md#val-algebractx) | `'a t -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : 'a vector * 'a vector -> 'a vector, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, isFree : bool, isZero : 'a vector -> bool, name : string, neg : 'a vector -> 'a vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector -> 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}, mul : 'a vector * 'a vector -> 'a vector, oneOpt : 'a vector option}` |
| val | [`cayleyDickson`](../sig/NON_ASSOC_ALG.md#val-cayleydickson) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a list -> 'a composition_alg` |
| val | [`compBilinearNorm`](../sig/NON_ASSOC_ALG.md#val-compbilinearnorm) | `'a composition_alg * 'a vector * 'a vector -> 'a` |
| val | [`compConj`](../sig/NON_ASSOC_ALG.md#val-compconj) | `'a composition_alg * 'a vector -> 'a vector` |
| val | [`compDim`](../sig/NON_ASSOC_ALG.md#val-compdim) | `'a composition_alg -> int` |
| val | [`compField`](../sig/NON_ASSOC_ALG.md#val-compfield) | `'a composition_alg -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`compInvOpt`](../sig/NON_ASSOC_ALG.md#val-compinvopt) | `'a composition_alg * 'a vector -> 'a vector option` |
| val | [`compIsSplit`](../sig/NON_ASSOC_ALG.md#val-compissplit) | `'a composition_alg -> bool` |
| val | [`compMul`](../sig/NON_ASSOC_ALG.md#val-compmul) | `'a composition_alg * 'a vector * 'a vector -> 'a vector` |
| val | [`compNorm`](../sig/NON_ASSOC_ALG.md#val-compnorm) | `'a composition_alg * 'a vector -> 'a` |
| val | [`compNormMatrix`](../sig/NON_ASSOC_ALG.md#val-compnormmatrix) | `'a composition_alg -> 'a vector vector` |
| val | [`compOne`](../sig/NON_ASSOC_ALG.md#val-compone) | `'a composition_alg -> 'a vector` |
| val | [`compToMulTables`](../sig/NON_ASSOC_ALG.md#val-comptomultables) | `'a composition_alg -> 'a vector vector vector` |
| val | [`compTrace`](../sig/NON_ASSOC_ALG.md#val-comptrace) | `'a composition_alg * 'a vector -> 'a` |
| val | [`dim`](../sig/NON_ASSOC_ALG.md#val-dim) | `'a t -> int` |
| val | [`fromComposition`](../sig/NON_ASSOC_ALG.md#val-fromcomposition) | `'a composition_alg -> 'a t` |
| val | [`fromJordan`](../sig/NON_ASSOC_ALG.md#val-fromjordan) | `'a jordan_alg -> 'a t` |
| val | [`fromMulTables`](../sig/NON_ASSOC_ALG.md#val-frommultables) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a t` |
| val | [`jordanCubicNorm`](../sig/NON_ASSOC_ALG.md#val-jordancubicnorm) | `'a jordan_alg * 'a vector -> 'a` |
| val | [`jordanDerivations`](../sig/NON_ASSOC_ALG.md#val-jordanderivations) | `budget -> 'a jordan_alg -> 'a vector vector list` |
| val | [`jordanDim`](../sig/NON_ASSOC_ALG.md#val-jordandim) | `'a jordan_alg -> int` |
| val | [`jordanField`](../sig/NON_ASSOC_ALG.md#val-jordanfield) | `'a jordan_alg -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`jordanGenericMinPoly`](../sig/NON_ASSOC_ALG.md#val-jordangenericminpoly) | `'a jordan_alg * 'a vector -> 'a generic_min_poly` |
| val | [`jordanInvOpt`](../sig/NON_ASSOC_ALG.md#val-jordaninvopt) | `'a jordan_alg * 'a vector -> 'a vector option` |
| val | [`jordanKind`](../sig/NON_ASSOC_ALG.md#val-jordankind) | `'a jordan_alg -> non_assoc_kind` |
| val | [`jordanMul`](../sig/NON_ASSOC_ALG.md#val-jordanmul) | `'a jordan_alg * 'a vector * 'a vector -> 'a vector` |
| val | [`jordanOne`](../sig/NON_ASSOC_ALG.md#val-jordanone) | `'a jordan_alg -> 'a vector` |
| val | [`jordanPeirceDecomposition`](../sig/NON_ASSOC_ALG.md#val-jordanpeircedecomposition) | `'a jordan_alg * 'a vector -> 'a jordan_peirce` |
| val | [`jordanQuadTrace`](../sig/NON_ASSOC_ALG.md#val-jordanquadtrace) | `'a jordan_alg * 'a vector -> 'a` |
| val | [`jordanSharp`](../sig/NON_ASSOC_ALG.md#val-jordansharp) | `'a jordan_alg * 'a vector -> 'a vector` |
| val | [`jordanToMulTables`](../sig/NON_ASSOC_ALG.md#val-jordantomultables) | `'a jordan_alg -> 'a vector vector vector` |
| val | [`jordanTrace`](../sig/NON_ASSOC_ALG.md#val-jordantrace) | `'a jordan_alg * 'a vector -> 'a` |
| val | [`jordanUOp`](../sig/NON_ASSOC_ALG.md#val-jordanuop) | `'a jordan_alg * 'a vector * 'a vector -> 'a vector` |
| val | [`kind`](../sig/NON_ASSOC_ALG.md#val-kind) | `'a t -> non_assoc_kind` |
| val | [`mul`](../sig/NON_ASSOC_ALG.md#val-mul) | `'a t * 'a vector * 'a vector -> 'a vector` |
| val | [`octonionAlgebra`](../sig/NON_ASSOC_ALG.md#val-octonionalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * ('a * 'a * 'a) -> 'a composition_alg` |
| val | [`specialJordan`](../sig/NON_ASSOC_ALG.md#val-specialjordan) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector vector -> 'a jordan_alg` |
| val | [`spinFactor`](../sig/NON_ASSOC_ALG.md#val-spinfactor) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} * 'a vector vector -> 'a jordan_alg` |
| val | [`splitAlbertAlgebra`](../sig/NON_ASSOC_ALG.md#val-splitalbertalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a jordan_alg` |
| val | [`splitOctonionAlgebra`](../sig/NON_ASSOC_ALG.md#val-splitoctonionalgebra) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a composition_alg` |
| val | [`trialityCheck`](../sig/NON_ASSOC_ALG.md#val-trialitycheck) | `'a composition_alg * 'a triality_triple -> bool` |
| val | [`trialityFromUnit`](../sig/NON_ASSOC_ALG.md#val-trialityfromunit) | `'a composition_alg * 'a vector -> 'a triality_triple` |
| val | [`verifyCompositionIdentity`](../sig/NON_ASSOC_ALG.md#val-verifycompositionidentity) | `'a composition_alg * 'a vector * 'a vector -> bool` |
| val | [`verifyJordanIdentity`](../sig/NON_ASSOC_ALG.md#val-verifyjordanidentity) | `'a jordan_alg * 'a vector * 'a vector -> bool` |
| val | [`verifyMoufangIdentities`](../sig/NON_ASSOC_ALG.md#val-verifymoufangidentities) | `'a composition_alg * 'a vector * 'a vector * 'a vector -> bool` |

---

<sub>Generated by runedoc from lib/math/ncalg/non\_assoc\_alg.sml; do not edit.</sub>
