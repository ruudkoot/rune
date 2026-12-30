# structure MagmaMat

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaMat**

|  |  |
| --- | --- |
| Signature | [`MAGMA_MAT`](../sig/MAGMA_MAT.md) |
| Status | required |
| Members | 63 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_ring\_mat.sml](../../../../../lib/compat/magma/discrete/magma_ring_mat.sml) |

## Synopsis

```sml
structure MagmaMat :> MAGMA_MAT where type int_mat = IntMat.t and type rat_mat = RatMat.t and type real_mat = BallLinAlg.real_mat and type complex_mat = BallLinAlg.complex_mat
```

Magma V2.30 typed Dense Matrices compatibility facade (`H27`).

## Members

What each means is on [`MAGMA_MAT`](../sig/MAGMA_MAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`complex_mat`](../sig/MAGMA_MAT.md#type-complex_mat) | `BallLinAlg.complex_mat` |
| type | [`int_mat`](../sig/MAGMA_MAT.md#type-int_mat) | `IntMat.t` |
| type | [`mat`](../sig/MAGMA_MAT.md#type-mat) | `'a vector vector` |
| type | [`rat_mat`](../sig/MAGMA_MAT.md#type-rat_mat) | `RatMat.t` |
| type | [`real_mat`](../sig/MAGMA_MAT.md#type-real_mat) | `BallLinAlg.real_mat` |
| val | [`Add`](../sig/MAGMA_MAT.md#val-add) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mat * 'a mat -> 'a mat` |
| val | [`CharacteristicPolynomial`](../sig/MAGMA_MAT.md#val-characteristicpolynomial) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat -> 'a vector` |
| val | [`ComplexDeterminant`](../sig/MAGMA_MAT.md#val-complexdeterminant) | `int -> BallLinAlg.complex_mat -> ComplexBall.t` |
| val | [`ComplexEigenvalues`](../sig/MAGMA_MAT.md#val-complexeigenvalues) | `int -> BallLinAlg.complex_mat -> ComplexBall.t list` |
| val | [`ComplexMatrix`](../sig/MAGMA_MAT.md#val-complexmatrix) | `ComplexBall.t mat -> BallLinAlg.complex_mat` |
| val | [`Determinant`](../sig/MAGMA_MAT.md#val-determinant) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat -> 'a` |
| val | [`DiagonalJoin`](../sig/MAGMA_MAT.md#val-diagonaljoin) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mat list -> 'a mat` |
| val | [`EchelonForm`](../sig/MAGMA_MAT.md#val-echelonform) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat -> {echelon : 'a mat, pivots : int vector, rank : int, transform : 'a mat}` |
| val | [`FrobeniusForm`](../sig/MAGMA_MAT.md#val-frobeniusform) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat -> {basis : 'a mat, form : 'a mat, invariantFactors : 'a vector list}` |
| val | [`HermiteForm`](../sig/MAGMA_MAT.md#val-hermiteform) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}} -> 'a mat -> {h : 'a mat, t : 'a mat}` |
| val | [`HowellForm`](../sig/MAGMA_MAT.md#val-howellform) | `IntMat.t * IntInf.int -> IntMat.t` |
| val | [`IdentityMatrix`](../sig/MAGMA_MAT.md#val-identitymatrix) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> int -> 'a mat` |
| val | [`IntCharacteristicPolynomial`](../sig/MAGMA_MAT.md#val-intcharacteristicpolynomial) | `IntMat.t -> IntPoly.t` |
| val | [`IntDeterminant`](../sig/MAGMA_MAT.md#val-intdeterminant) | `IntMat.t -> IntInf.int` |
| val | [`IntElementaryDivisors`](../sig/MAGMA_MAT.md#val-intelementarydivisors) | `IntMat.t -> IntInf.int list` |
| val | [`IntHermiteForm`](../sig/MAGMA_MAT.md#val-inthermiteform) | `IntMat.t -> {h : IntMat.t, t : IntMat.t}` |
| val | [`IntIdentityMatrix`](../sig/MAGMA_MAT.md#val-intidentitymatrix) | `int -> IntMat.t` |
| val | [`IntKernel`](../sig/MAGMA_MAT.md#val-intkernel) | `IntMat.t -> IntMat.t` |
| val | [`IntMatrix`](../sig/MAGMA_MAT.md#val-intmatrix) | `IntInf.int mat -> IntMat.t` |
| val | [`IntMinimalPolynomial`](../sig/MAGMA_MAT.md#val-intminimalpolynomial) | `IntMat.t -> IntPoly.t` |
| val | [`IntRank`](../sig/MAGMA_MAT.md#val-intrank) | `IntMat.t -> int` |
| val | [`IntSmithForm`](../sig/MAGMA_MAT.md#val-intsmithform) | `IntMat.t -> {d : IntInf.int vector, u : IntMat.t, v : IntMat.t}` |
| val | [`IntTrace`](../sig/MAGMA_MAT.md#val-inttrace) | `IntMat.t -> IntInf.int` |
| val | [`IntTranspose`](../sig/MAGMA_MAT.md#val-inttranspose) | `IntMat.t -> IntMat.t` |
| val | [`IntZeroMatrix`](../sig/MAGMA_MAT.md#val-intzeromatrix) | `int * int -> IntMat.t` |
| val | [`Inverse`](../sig/MAGMA_MAT.md#val-inverse) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat -> 'a mat option` |
| val | [`JordanForm`](../sig/MAGMA_MAT.md#val-jordanform) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> ('a vector -> ('a vector * int) list) -> 'a mat -> {basis : 'a mat, blocks : ('a * int) list, form : 'a mat} option` |
| val | [`Kernel`](../sig/MAGMA_MAT.md#val-kernel) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat -> 'a mat` |
| val | [`KroneckerProduct`](../sig/MAGMA_MAT.md#val-kroneckerproduct) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mat * 'a mat -> 'a mat` |
| val | [`Matrix`](../sig/MAGMA_MAT.md#val-matrix) | `'a mat -> 'a mat` |
| val | [`MinimalPolynomial`](../sig/MAGMA_MAT.md#val-minimalpolynomial) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat -> 'a vector` |
| val | [`Mul`](../sig/MAGMA_MAT.md#val-mul) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mat * 'a mat -> 'a mat` |
| val | [`Nullspace`](../sig/MAGMA_MAT.md#val-nullspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat -> 'a mat` |
| val | [`Pfaffian`](../sig/MAGMA_MAT.md#val-pfaffian) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mat -> 'a` |
| val | [`PrimaryRationalForm`](../sig/MAGMA_MAT.md#val-primaryrationalform) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> ('a vector -> ('a vector * int) list) -> 'a mat -> {basis : 'a mat, elementaryDivisors : ('a vector * int) list, form : 'a mat}` |
| val | [`Rank`](../sig/MAGMA_MAT.md#val-rank) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat -> int` |
| val | [`RatCharacteristicPolynomial`](../sig/MAGMA_MAT.md#val-ratcharacteristicpolynomial) | `RatMat.t -> RatPoly.t` |
| val | [`RatDeterminant`](../sig/MAGMA_MAT.md#val-ratdeterminant) | `RatMat.t -> Rational.t` |
| val | [`RatEchelonForm`](../sig/MAGMA_MAT.md#val-ratechelonform) | `RatMat.t -> {echelon : RatMat.t, pivots : int vector, rank : int, transform : RatMat.t}` |
| val | [`RatFrobeniusForm`](../sig/MAGMA_MAT.md#val-ratfrobeniusform) | `RatMat.t -> {basis : RatMat.t, form : RatMat.t, invariantFactors : RatPoly.t list}` |
| val | [`RatIdentityMatrix`](../sig/MAGMA_MAT.md#val-ratidentitymatrix) | `int -> RatMat.t` |
| val | [`RatInverse`](../sig/MAGMA_MAT.md#val-ratinverse) | `RatMat.t -> RatMat.t option` |
| val | [`RatJordanForm`](../sig/MAGMA_MAT.md#val-ratjordanform) | `RatMat.t -> {basis : RatMat.t, blocks : (Rational.t * int) list, form : RatMat.t} option` |
| val | [`RatKernel`](../sig/MAGMA_MAT.md#val-ratkernel) | `RatMat.t -> RatMat.t` |
| val | [`RatMatrix`](../sig/MAGMA_MAT.md#val-ratmatrix) | `Rational.t mat -> RatMat.t` |
| val | [`RatMinimalPolynomial`](../sig/MAGMA_MAT.md#val-ratminimalpolynomial) | `RatMat.t -> RatPoly.t` |
| val | [`RatRank`](../sig/MAGMA_MAT.md#val-ratrank) | `RatMat.t -> int` |
| val | [`RatSolution`](../sig/MAGMA_MAT.md#val-ratsolution) | `RatMat.t * RatMat.t -> RatMat.t option` |
| val | [`RealDeterminant`](../sig/MAGMA_MAT.md#val-realdeterminant) | `int -> BallLinAlg.real_mat -> RealBall.t` |
| val | [`RealEigenvaluesSym`](../sig/MAGMA_MAT.md#val-realeigenvaluessym) | `int -> BallLinAlg.real_mat -> RealBall.t list` |
| val | [`RealMatrix`](../sig/MAGMA_MAT.md#val-realmatrix) | `RealBall.t mat -> BallLinAlg.real_mat` |
| val | [`RowSpace`](../sig/MAGMA_MAT.md#val-rowspace) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat -> 'a mat` |
| val | [`SmithForm`](../sig/MAGMA_MAT.md#val-smithform) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}} -> 'a mat -> {d : 'a vector, u : 'a mat, v : 'a mat}` |
| val | [`Solution`](../sig/MAGMA_MAT.md#val-solution) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> 'a mat * 'a mat -> 'a mat option` |
| val | [`Sub`](../sig/MAGMA_MAT.md#val-sub) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mat * 'a mat -> 'a mat` |
| val | [`Trace`](../sig/MAGMA_MAT.md#val-trace) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> 'a mat -> 'a` |
| val | [`Transpose`](../sig/MAGMA_MAT.md#val-transpose) | `'a mat -> 'a mat` |
| val | [`ZeroMatrix`](../sig/MAGMA_MAT.md#val-zeromatrix) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> int * int -> 'a mat` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_ring\_mat.sml; do not edit.</sub>
