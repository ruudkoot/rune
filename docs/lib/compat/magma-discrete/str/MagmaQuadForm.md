# structure MagmaQuadForm

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaQuadForm**

|  |  |
| --- | --- |
| Signature | [`MAGMA_QUAD_FORM`](../sig/MAGMA_QUAD_FORM.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |

## Synopsis

```sml
structure MagmaQuadForm :> MAGMA_QUAD_FORM
```

Magma V2.30 typed Quadratic Forms compatibility facade (`H34`).

## Members

What each means is on [`MAGMA_QUAD_FORM`](../sig/MAGMA_QUAD_FORM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`char2_canonical`](../sig/MAGMA_QUAD_FORM.md#type-char2_canonical) | `{anisoCore : 'a vector vector, arfInvariant : int option, canonicalForm : 'a vector vector, hyperbolicPairs : int, radicalDim : int, transform : 'a vector vector}` |
| type | [`diag_result`](../sig/MAGMA_QUAD_FORM.md#type-diag_result) | `{diag : 'a vector, transform : 'a vector vector}` |
| type | [`rat_diag_result`](../sig/MAGMA_QUAD_FORM.md#type-rat_diag_result) | `{diag : Rational.t vector, transform : RatMat.t}` |
| type | [`solve_result`](../sig/MAGMA_QUAD_FORM.md#type-solve_result) | `QuadForm.solve_result` |
| val | [`ArfInvariant`](../sig/MAGMA_QUAD_FORM.md#val-arfinvariant) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> int` |
| val | [`BilinearEval`](../sig/MAGMA_QUAD_FORM.md#val-bilineareval) | `RatMat.t * Rational.t vector * Rational.t vector -> Rational.t` |
| val | [`Char2CanonicalFinite`](../sig/MAGMA_QUAD_FORM.md#val-char2canonicalfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a char2_canonical` |
| val | [`Eval`](../sig/MAGMA_QUAD_FORM.md#val-eval) | `RatMat.t * Rational.t vector -> Rational.t` |
| val | [`EvalMatrix`](../sig/MAGMA_QUAD_FORM.md#val-evalmatrix) | `RatMat.t * RatMat.t -> RatMat.t` |
| val | [`GaussReduction`](../sig/MAGMA_QUAD_FORM.md#val-gaussreduction) | `RatMat.t -> rat_diag_result` |
| val | [`HasseMinkowskiInvariant`](../sig/MAGMA_QUAD_FORM.md#val-hasseminkowskiinvariant) | `RatMat.t * IntInf.int option -> int` |
| val | [`HyperbolicSplitting`](../sig/MAGMA_QUAD_FORM.md#val-hyperbolicsplitting) | `RatMat.t -> {anisotropic : Rational.t vector vector, hyperbolicPairs : (Rational.t vector * Rational.t vector) list, radical : Rational.t vector vector}` |
| val | [`IsIsometric`](../sig/MAGMA_QUAD_FORM.md#val-isisometric) | `RatMat.t * RatMat.t -> bool` |
| val | [`IsIsometricFinite`](../sig/MAGMA_QUAD_FORM.md#val-isisometricfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector * 'a vector vector -> bool` |
| val | [`IsIsotropic`](../sig/MAGMA_QUAD_FORM.md#val-isisotropic) | `RatMat.t -> bool` |
| val | [`IsLocallyIsometric`](../sig/MAGMA_QUAD_FORM.md#val-islocallyisometric) | `RatMat.t * RatMat.t * IntInf.int option -> bool` |
| val | [`IsLocallyIsotropic`](../sig/MAGMA_QUAD_FORM.md#val-islocallyisotropic) | `RatMat.t * IntInf.int option -> bool` |
| val | [`IsotropicSubspace`](../sig/MAGMA_QUAD_FORM.md#val-isotropicsubspace) | `RatMat.t -> Rational.t VecSpace.t` |
| val | [`IsotropicVectorFinite`](../sig/MAGMA_QUAD_FORM.md#val-isotropicvectorfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a vector option` |
| val | [`Minimize`](../sig/MAGMA_QUAD_FORM.md#val-minimize) | `IntMat.t -> {form : IntMat.t, scale : IntInf.int, transform : RatMat.t}` |
| val | [`OrthogonalizeGram`](../sig/MAGMA_QUAD_FORM.md#val-orthogonalizegram) | `RatMat.t -> rat_diag_result` |
| val | [`OrthogonalizeGramFinite`](../sig/MAGMA_QUAD_FORM.md#val-orthogonalizegramfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> 'a diag_result` |
| val | [`Parametrize`](../sig/MAGMA_QUAD_FORM.md#val-parametrize) | `IntMat.t * IntInf.int vector * bool -> IntPoly.t vector` |
| val | [`RamifiedPrimes`](../sig/MAGMA_QUAD_FORM.md#val-ramifiedprimes) | `RatMat.t -> IntInf.int list` |
| val | [`Signature`](../sig/MAGMA_QUAD_FORM.md#val-signature) | `RatMat.t -> int * int` |
| val | [`Solve`](../sig/MAGMA_QUAD_FORM.md#val-solve) | `IntMat.t -> QuadForm.solve_result` |
| val | [`WittIndex`](../sig/MAGMA_QUAD_FORM.md#val-wittindex) | `RatMat.t -> int` |
| val | [`WittIndexFinite`](../sig/MAGMA_QUAD_FORM.md#val-wittindexfinite) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * 'a vector vector -> int` |
| val | [`WittInvariant`](../sig/MAGMA_QUAD_FORM.md#val-wittinvariant) | `RatMat.t * IntInf.int option -> int` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_lat\_quad.sml; do not edit.</sub>
