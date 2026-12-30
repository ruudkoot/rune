# structure MagmaGrpMat

[Magma V2.30 Group Theory Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaGrpMat**

|  |  |
| --- | --- |
| Signature | [`MAGMA_GRP_MAT`](../sig/MAGMA_GRP_MAT.md) |
| Status | required |
| Members | 17 |
| Tests | not listed |
| Source | [lib/compat/magma/group/magma\_grp\_mat.sml](../../../../../lib/compat/magma/group/magma_grp_mat.sml) |

## Synopsis

```sml
structure MagmaGrpMat :> MAGMA_GRP_MAT where type 'a grp = 'a MatGroup.t and type perm_grp = PermGroup.t
```

Magma V2.30 matrix groups over general rings (`H66`).

## Members

What each means is on [`MAGMA_GRP_MAT`](../sig/MAGMA_GRP_MAT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAGMA_GRP_MAT.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`grp`](../sig/MAGMA_GRP_MAT.md#type-grp) | `'a MatGroup.t` |
| type | [`perm_grp`](../sig/MAGMA_GRP_MAT.md#type-perm_grp) | `PermGroup.t` |
| val | [`Degree`](../sig/MAGMA_GRP_MAT.md#val-degree) | `'a MatGroup.t -> int` |
| val | [`DirectProduct`](../sig/MAGMA_GRP_MAT.md#val-directproduct) | `'a MatGroup.t * 'a MatGroup.t -> 'a MatGroup.t` |
| val | [`GL`](../sig/MAGMA_GRP_MAT.md#val-gl) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int -> 'a MatGroup.t` |
| val | [`GO`](../sig/MAGMA_GRP_MAT.md#val-go) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int * int -> 'a MatGroup.t` |
| val | [`GU`](../sig/MAGMA_GRP_MAT.md#val-gu) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int -> 'a MatGroup.t` |
| val | [`Generators`](../sig/MAGMA_GRP_MAT.md#val-generators) | `'a MatGroup.t -> 'a vector vector list` |
| val | [`MatrixGroup`](../sig/MAGMA_GRP_MAT.md#val-matrixgroup) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * int * 'a vector vector list -> 'a MatGroup.t` |
| val | [`Omega`](../sig/MAGMA_GRP_MAT.md#val-omega) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int * int -> 'a MatGroup.t` |
| val | [`PermutationGroup`](../sig/MAGMA_GRP_MAT.md#val-permutationgroup) | `budget -> 'a MatGroup.t -> (PermGroup.t * {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector vector -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> 'a vector vector option) option}}, int) MathError.decision` |
| val | [`SL`](../sig/MAGMA_GRP_MAT.md#val-sl) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int -> 'a MatGroup.t` |
| val | [`SO`](../sig/MAGMA_GRP_MAT.md#val-so) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int * int -> 'a MatGroup.t` |
| val | [`SU`](../sig/MAGMA_GRP_MAT.md#val-su) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int -> 'a MatGroup.t` |
| val | [`Sp`](../sig/MAGMA_GRP_MAT.md#val-sp) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} * int -> 'a MatGroup.t` |
| val | [`TensorProduct`](../sig/MAGMA_GRP_MAT.md#val-tensorproduct) | `'a MatGroup.t * 'a MatGroup.t -> 'a MatGroup.t` |

---

<sub>Generated by runedoc from lib/compat/magma/group/magma\_grp\_mat.sml; do not edit.</sub>
