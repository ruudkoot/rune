# structure GroupCohom

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **GroupCohom**

|  |  |
| --- | --- |
| Signature | [`GROUP_COHOM`](../sig/GROUP_COHOM.md) |
| Status | required |
| Members | 30 |
| Tests | not listed |
| Source | [lib/math/group/group\_cohom.sml](../../../../../lib/math/group/group_cohom.sml) |

## Synopsis

```sml
structure GroupCohom :> GROUP_COHOM where type perm_group = PermGroup.t and type pc_group = PcGroup.t and type fp_group = FpGroup.t
```

Group cohomology and extensions (`H75`) over finite fields, `Z`, and `Z/mZ`
via Derek Holt's cohomology module: right-action Fox calculus for `H^0`/`H^1`,
Newman-Vaughan-Lee PC consistency for soluble/Sylow `H^2`, Cartan-Eilenberg
Sylow stability + explicit transfer corestriction for general finite groups,
`Aut(G) x Aut_G(M)` orbits for [`distinctExtensions`](../sig/GROUP_COHOM.md#val-distinctextensions), and exact functorial
inflation, restriction, and corestriction matrices.

Zero hidden `ref` caches. Right-action convention throughout (`v * M_g`).

## Members

What each means is on [`GROUP_COHOM`](../sig/GROUP_COHOM.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/GROUP_COHOM.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`cocycle`](../sig/GROUP_COHOM.md#type-cocycle) | `'a vector` |
| type | [`cohom_mod`](../sig/GROUP_COHOM.md#type-cohom_mod) | *a type of its own* |
| type | [`ff_cohom_group`](../sig/GROUP_COHOM.md#type-ff_cohom_group) | `{basis : 'a vector list, dim : int}` |
| type | [`fp_group`](../sig/GROUP_COHOM.md#type-fp_group) | `FpGroup.t` |
| type | [`int_cohom_group`](../sig/GROUP_COHOM.md#type-int_cohom_group) | `{basis : IntInf.int vector list, group : {freeRank : int, invariants : IntInf.int list}}` |
| type | [`pc_group`](../sig/GROUP_COHOM.md#type-pc_group) | `PcGroup.t` |
| type | [`perm_group`](../sig/GROUP_COHOM.md#type-perm_group) | `PermGroup.t` |
| val | [`corestriction`](../sig/GROUP_COHOM.md#val-corestriction) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> {degree : int, fullMod : 'a cohom_mod, subMod : 'a cohom_mod} -> 'a vector vector` |
| val | [`distinctExtensions`](../sig/GROUP_COHOM.md#val-distinctextensions) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a cohom_mod -> FpGroup.t list` |
| val | [`extension`](../sig/GROUP_COHOM.md#val-extension) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a cohom_mod * 'a vector -> FpGroup.t` |
| val | [`extensions`](../sig/GROUP_COHOM.md#val-extensions) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a cohom_mod -> FpGroup.t list` |
| val | [`fromPcFF`](../sig/GROUP_COHOM.md#val-frompcff) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> PcGroup.t * int * 'a vector vector list -> 'a cohom_mod` |
| val | [`fromPcInt`](../sig/GROUP_COHOM.md#val-frompcint) | `PcGroup.t * int * IntMat.t list -> IntInf.int cohom_mod` |
| val | [`fromPermFF`](../sig/GROUP_COHOM.md#val-frompermff) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> PermGroup.t * int * 'a vector vector list -> 'a cohom_mod` |
| val | [`fromPermInt`](../sig/GROUP_COHOM.md#val-frompermint) | `PermGroup.t * int * IntMat.t list -> IntInf.int cohom_mod` |
| val | [`fromPermMod`](../sig/GROUP_COHOM.md#val-frompermmod) | `PermGroup.t * int * IntInf.int * IntMat.t list -> IntInf.int cohom_mod` |
| val | [`h0FF`](../sig/GROUP_COHOM.md#val-h0ff) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a cohom_mod -> 'a ff_cohom_group` |
| val | [`h0Int`](../sig/GROUP_COHOM.md#val-h0int) | `budget -> IntInf.int cohom_mod -> int_cohom_group` |
| val | [`h1FF`](../sig/GROUP_COHOM.md#val-h1ff) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a cohom_mod -> 'a ff_cohom_group` |
| val | [`h1Int`](../sig/GROUP_COHOM.md#val-h1int) | `budget -> IntInf.int cohom_mod -> int_cohom_group` |
| val | [`h2FF`](../sig/GROUP_COHOM.md#val-h2ff) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a cohom_mod -> 'a ff_cohom_group` |
| val | [`h2Int`](../sig/GROUP_COHOM.md#val-h2int) | `budget -> IntInf.int cohom_mod -> int_cohom_group` |
| val | [`inflation`](../sig/GROUP_COHOM.md#val-inflation) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> {degree : int, fullMod : 'a cohom_mod, quotMod : 'a cohom_mod} -> 'a vector vector` |
| val | [`moduleDim`](../sig/GROUP_COHOM.md#val-moduledim) | `'a cohom_mod -> int` |
| val | [`restriction`](../sig/GROUP_COHOM.md#val-restriction) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> {degree : int, fullMod : 'a cohom_mod, subMod : 'a cohom_mod} -> 'a vector vector` |
| val | [`sparseRelationMatrix`](../sig/GROUP_COHOM.md#val-sparserelationmatrix) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a cohom_mod * int -> 'a SparseExactCore.csr` |
| val | [`splitExtension`](../sig/GROUP_COHOM.md#val-splitextension) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a cohom_mod -> FpGroup.t` |
| val | [`verifyOneCocycle`](../sig/GROUP_COHOM.md#val-verifyonecocycle) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a cohom_mod * 'a vector -> bool` |
| val | [`verifyTwoCocycle`](../sig/GROUP_COHOM.md#val-verifytwococycle) | `{degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> 'a cohom_mod * 'a vector -> bool` |

---

<sub>Generated by runedoc from lib/math/group/group\_cohom.sml; do not edit.</sub>
