# structure QuadFormExt

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **QuadFormExt**

|  |  |
| --- | --- |
| Signature | [`QUAD_FORM_EXT`](../sig/QUAD_FORM_EXT.md) |
| Status | required |
| Members | 20 |
| Tests | not listed |
| Source | [lib/math/linalg/quad\_form\_ext.sml](../../../../../lib/math/linalg/quad_form_ext.sml) |

## Synopsis

```sml
structure QuadFormExt :> QUAD_FORM_EXT
```

Quadratic forms over finite fields `F_q` (odd char diagonalization and
char-2 canonical form / Arf invariant), local fields `Q_p` and `R`, and
global rational field `Q` (Hasse-Witt invariants, Witt invariants,
Hasse-Minkowski local-global isometry, isotropy, and Witt decomposition).

## Members

What each means is on [`QUAD_FORM_EXT`](../sig/QUAD_FORM_EXT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`char2_canonical`](../sig/QUAD_FORM_EXT.md#type-char2_canonical) | `{anisoCore : 'a vector vector, arfInvariant : int option, canonicalForm : 'a vector vector, hyperbolicPairs : int, radicalDim : int, transform : 'a vector vector}` |
| type | [`diag_result`](../sig/QUAD_FORM_EXT.md#type-diag_result) | `{diag : 'a vector, transform : 'a vector vector}` |
| type | [`rat_diag_result`](../sig/QUAD_FORM_EXT.md#type-rat_diag_result) | `{diag : Rational.t vector, transform : RatMat.t}` |
| val | [`arfInvariantFinite`](../sig/QUAD_FORM_EXT.md#val-arfinvariantfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> int` |
| val | [`char2CanonicalFinite`](../sig/QUAD_FORM_EXT.md#val-char2canonicalfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a char2_canonical` |
| val | [`diagonalizeFinite`](../sig/QUAD_FORM_EXT.md#val-diagonalizefinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a diag_result` |
| val | [`diagonalizeRat`](../sig/QUAD_FORM_EXT.md#val-diagonalizerat) | `RatMat.t -> rat_diag_result` |
| val | [`hasseWittInvariant`](../sig/QUAD_FORM_EXT.md#val-hassewittinvariant) | `RatMat.t * IntInf.int option -> int` |
| val | [`isIsometricFinite`](../sig/QUAD_FORM_EXT.md#val-isisometricfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector * 'a vector vector -> bool` |
| val | [`isIsometricPadic`](../sig/QUAD_FORM_EXT.md#val-isisometricpadic) | `RatMat.t * RatMat.t * IntInf.int option -> bool` |
| val | [`isIsometricRat`](../sig/QUAD_FORM_EXT.md#val-isisometricrat) | `RatMat.t * RatMat.t -> bool` |
| val | [`isIsotropicPadic`](../sig/QUAD_FORM_EXT.md#val-isisotropicpadic) | `RatMat.t * IntInf.int option -> bool` |
| val | [`isIsotropicRat`](../sig/QUAD_FORM_EXT.md#val-isisotropicrat) | `RatMat.t -> bool` |
| val | [`isotropicSubspaceRat`](../sig/QUAD_FORM_EXT.md#val-isotropicsubspacerat) | `RatMat.t -> Rational.t VecSpace.t` |
| val | [`isotropicVectorFinite`](../sig/QUAD_FORM_EXT.md#val-isotropicvectorfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a vector option` |
| val | [`ramifiedPrimes`](../sig/QUAD_FORM_EXT.md#val-ramifiedprimes) | `RatMat.t -> IntInf.int list` |
| val | [`wittDecompositionRat`](../sig/QUAD_FORM_EXT.md#val-wittdecompositionrat) | `RatMat.t -> {anisotropic : Rational.t vector vector, hyperbolicPairs : (Rational.t vector * Rational.t vector) list, radical : Rational.t vector vector}` |
| val | [`wittIndexFinite`](../sig/QUAD_FORM_EXT.md#val-wittindexfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> int` |
| val | [`wittIndexRat`](../sig/QUAD_FORM_EXT.md#val-wittindexrat) | `RatMat.t -> int` |
| val | [`wittInvariant`](../sig/QUAD_FORM_EXT.md#val-wittinvariant) | `RatMat.t * IntInf.int option -> int` |

---

<sub>Generated by runedoc from lib/math/linalg/quad\_form\_ext.sml; do not edit.</sub>
