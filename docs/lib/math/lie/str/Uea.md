# structure Uea

[Lie Theory and Reductive Groups](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **Uea**

|  |  |
| --- | --- |
| Signature | [`UEA`](../sig/UEA.md) |
| Status | required |
| Members | 34 |
| Tests | not listed |
| Source | [lib/math/lie/uea.sml](../../../../../lib/math/lie/uea.sml) |

## Synopsis

```sml
structure Uea :> UEA where type 'k lie_alg = 'k LieAlg.t
```

Universal enveloping algebras `U(g)` (`H110`) with exact Poincare-Birkhoff-Witt
(PBW) basis multiplication via commutation straightening, filtration degree,
Hopf antipode, quadratic Casimir element, central subalgebra basis, and
finite-dimensional highest-weight Verma quotients `L(lambda) = U(g) / I_lambda`.

## Members

What each means is on [`UEA`](../sig/UEA.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/UEA.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxKlLength : int, maxKmHeight : int, maxLieDim : int, maxPbwDegree : int, maxRoots : int, maxWeightDim : int, maxWeylOrder : int}` |
| type | [`elt`](../sig/UEA.md#type-elt) | *a type of its own* |
| type | [`lie_alg`](../sig/UEA.md#type-lie_alg) | `'a LieAlg.t` |
| type | [`pbw_mono`](../sig/UEA.md#type-pbw_mono) | `(int * int) list` |
| type | [`t`](../sig/UEA.md#type-t) | *a type of its own* |
| type | [`verma_quotient`](../sig/UEA.md#type-verma_quotient) | `{actionMatrices : 'a vector vector vector, basis : pbw_mono vector, dim : int, highestWeight : 'a vector}` |
| val | [`add`](../sig/UEA.md#val-add) | `'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`algebraCtx`](../sig/UEA.md#val-algebractx) | `budget -> 'a t -> {dimOpt : int option, isAssociative : bool, isCommutative : bool, moduleCtx : {add : 'a elt * 'a elt -> 'a elt, compare : 'a elt * 'a elt -> order, equal : 'a elt * 'a elt -> bool, isFree : bool, isZero : 'a elt -> bool, name : string, neg : 'a elt -> 'a elt, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a elt -> 'a elt, sub : 'a elt * 'a elt -> 'a elt, toString : 'a elt -> string, zero : 'a elt}, mul : 'a elt * 'a elt -> 'a elt, oneOpt : 'a elt option}` |
| val | [`antipode`](../sig/UEA.md#val-antipode) | `'a t * 'a elt -> 'a elt` |
| val | [`casimirElement`](../sig/UEA.md#val-casimirelement) | `budget -> 'a t -> 'a elt` |
| val | [`centerBasisUpToDegree`](../sig/UEA.md#val-centerbasisuptodegree) | `budget -> 'a t * int -> ('a elt list, 'a elt list) MathError.decision` |
| val | [`commutator`](../sig/UEA.md#val-commutator) | `budget -> 'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`equal`](../sig/UEA.md#val-equal) | `'a t * 'a elt * 'a elt -> bool` |
| val | [`field`](../sig/UEA.md#val-field) | `'a t -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`filtrationDegree`](../sig/UEA.md#val-filtrationdegree) | `'a elt -> int` |
| val | [`fromLieElt`](../sig/UEA.md#val-fromlieelt) | `'a t * 'a vector -> 'a elt` |
| val | [`fromScalar`](../sig/UEA.md#val-fromscalar) | `'a t * 'a -> 'a elt` |
| val | [`fromTerms`](../sig/UEA.md#val-fromterms) | `'a t * ('a * pbw_mono) list -> 'a elt` |
| val | [`generator`](../sig/UEA.md#val-generator) | `'a t * int -> 'a elt` |
| val | [`isCentral`](../sig/UEA.md#val-iscentral) | `budget -> 'a t * 'a elt -> bool` |
| val | [`isZero`](../sig/UEA.md#val-iszero) | `'a t * 'a elt -> bool` |
| val | [`lieAlgebra`](../sig/UEA.md#val-liealgebra) | `'a t -> 'a LieAlg.t` |
| val | [`make`](../sig/UEA.md#val-make) | `budget -> 'a LieAlg.t -> 'a t` |
| val | [`mul`](../sig/UEA.md#val-mul) | `budget -> 'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`neg`](../sig/UEA.md#val-neg) | `'a t * 'a elt -> 'a elt` |
| val | [`numGenerators`](../sig/UEA.md#val-numgenerators) | `'a t -> int` |
| val | [`one`](../sig/UEA.md#val-one) | `'a t -> 'a elt` |
| val | [`pow`](../sig/UEA.md#val-pow) | `budget -> 'a t * 'a elt * int -> 'a elt` |
| val | [`scale`](../sig/UEA.md#val-scale) | `'a t * 'a * 'a elt -> 'a elt` |
| val | [`sub`](../sig/UEA.md#val-sub) | `'a t * 'a elt * 'a elt -> 'a elt` |
| val | [`toString`](../sig/UEA.md#val-tostring) | `'a t * 'a elt -> string` |
| val | [`toTerms`](../sig/UEA.md#val-toterms) | `'a elt -> ('a * pbw_mono) list` |
| val | [`vermaQuotient`](../sig/UEA.md#val-vermaquotient) | `budget -> 'a t * 'a vector -> ('a verma_quotient, int) MathError.decision` |
| val | [`zero`](../sig/UEA.md#val-zero) | `'a t -> 'a elt` |

---

<sub>Generated by runedoc from lib/math/lie/uea.sml; do not edit.</sub>
