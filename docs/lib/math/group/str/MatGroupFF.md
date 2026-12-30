# structure MatGroupFF

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MatGroupFF**

|  |  |
| --- | --- |
| Signature | [`MAT_GROUP_FF`](../sig/MAT_GROUP_FF.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/math/group/mat\_group\_ff.sml](../../../../../lib/math/group/mat_group_ff.sml) |

## Synopsis

```sml
structure MatGroupFF :> MAT_GROUP_FF where type 'a comp_tree = 'a CompTree.node and type slp = SlpGroup.slp and type perm_group = PermGroup.t and type pc_group = PcGroup.t
```

Matrix groups over finite fields (`H67`) backed by immutable Aschbacher
Composition Trees ([`CompTree.node`](../sig/COMP_TREE.md#type-node)) and `LMG*` structural algorithms.

Provides exact order, constructive SLP membership, Celler-Leedham-Green
element orders, irreducibility/primitivity testing, Sylow subgroups,
solvable radical, center, derived subgroup, chief and composition factors,
radical quotients, conjugacy classes, and soluble PC group conversion with
zero hidden `ref` caches.

## Members

What each means is on [`MAT_GROUP_FF`](../sig/MAT_GROUP_FF.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`budget`](../sig/MAT_GROUP_FF.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`chief_factor`](../sig/MAT_GROUP_FF.md#type-chief_factor) | `{isAbelian : bool, name : string, order : IntInf.int}` |
| type | [`comp_tree`](../sig/MAT_GROUP_FF.md#type-comp_tree) | `'a CompTree.node` |
| type | [`conj_class`](../sig/MAT_GROUP_FF.md#type-conj_class) | `{length : IntInf.int, order : IntInf.int, rep : 'a vector vector}` |
| type | [`pc_group`](../sig/MAT_GROUP_FF.md#type-pc_group) | `PcGroup.t` |
| type | [`perm_group`](../sig/MAT_GROUP_FF.md#type-perm_group) | `PermGroup.t` |
| type | [`slp`](../sig/MAT_GROUP_FF.md#type-slp) | `SlpGroup.slp` |
| type | [`t`](../sig/MAT_GROUP_FF.md#type-t) | *a type of its own* |
| val | [`center`](../sig/MAT_GROUP_FF.md#val-center) | `budget -> 'a t * Random.gen -> 'a t * Random.gen` |
| val | [`chiefFactors`](../sig/MAT_GROUP_FF.md#val-chieffactors) | `budget -> 'a t -> chief_factor list` |
| val | [`compTree`](../sig/MAT_GROUP_FF.md#val-comptree) | `'a t -> 'a CompTree.node` |
| val | [`compositionFactors`](../sig/MAT_GROUP_FF.md#val-compositionfactors) | `budget -> 'a t -> {name : string, order : IntInf.int} list` |
| val | [`conjugacyClasses`](../sig/MAT_GROUP_FF.md#val-conjugacyclasses) | `budget -> 'a t * Random.gen -> 'a conj_class list * Random.gen` |
| val | [`degree`](../sig/MAT_GROUP_FF.md#val-degree) | `'a t -> int` |
| val | [`derivedSubgroup`](../sig/MAT_GROUP_FF.md#val-derivedsubgroup) | `budget -> 'a t * Random.gen -> 'a t * Random.gen` |
| val | [`elemOrder`](../sig/MAT_GROUP_FF.md#val-elemorder) | `'a t * 'a vector vector -> IntInf.int` |
| val | [`elementToSlp`](../sig/MAT_GROUP_FF.md#val-elementtoslp) | `'a t * 'a vector vector -> SlpGroup.slp option` |
| val | [`fieldCtx`](../sig/MAT_GROUP_FF.md#val-fieldctx) | `'a t -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int}` |
| val | [`fromGens`](../sig/MAT_GROUP_FF.md#val-fromgens) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> MathError.rand_mode -> int * 'a vector vector list * Random.gen -> 'a t * Random.gen` |
| val | [`fromGensDet`](../sig/MAT_GROUP_FF.md#val-fromgensdet) | `budget -> {degree : int, field : {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}, frobenius : 'a * int -> 'a, order : IntInf.int, primRoot : 'a, prime : IntInf.int} -> int * 'a vector vector list -> 'a t` |
| val | [`generators`](../sig/MAT_GROUP_FF.md#val-generators) | `'a t -> 'a vector vector list` |
| val | [`groupCtx`](../sig/MAT_GROUP_FF.md#val-groupctx) | `'a t -> {compare : 'a vector vector * 'a vector vector -> order, equal : 'a vector vector * 'a vector vector -> bool, identity : 'a vector vector, inv : 'a vector vector -> 'a vector vector, isAbelian : bool, isIdentity : 'a vector vector -> bool, mul : 'a vector vector * 'a vector vector -> 'a vector vector, name : string, orderOpt : IntInf.int option, pow : 'a vector vector * IntInf.int -> 'a vector vector, randomOpt : (Random.gen -> 'a vector vector * Random.gen) option, toString : 'a vector vector -> string}` |
| val | [`index`](../sig/MAT_GROUP_FF.md#val-index) | `'a t * 'a t -> IntInf.int` |
| val | [`isAbelian`](../sig/MAT_GROUP_FF.md#val-isabelian) | `'a t -> bool` |
| val | [`isAbsolutelyIrreducible`](../sig/MAT_GROUP_FF.md#val-isabsolutelyirreducible) | `budget -> 'a t * Random.gen -> bool * Random.gen` |
| val | [`isIrreducible`](../sig/MAT_GROUP_FF.md#val-isirreducible) | `budget -> 'a t * Random.gen -> {provenance : MathError.provenance, value : bool} * Random.gen` |
| val | [`isNilpotent`](../sig/MAT_GROUP_FF.md#val-isnilpotent) | `'a t -> bool` |
| val | [`isNormal`](../sig/MAT_GROUP_FF.md#val-isnormal) | `'a t * 'a t -> bool` |
| val | [`isPrimitive`](../sig/MAT_GROUP_FF.md#val-isprimitive) | `budget -> 'a t * Random.gen -> bool * Random.gen` |
| val | [`isSoluble`](../sig/MAT_GROUP_FF.md#val-issoluble) | `'a t -> bool` |
| val | [`isSubgroup`](../sig/MAT_GROUP_FF.md#val-issubgroup) | `'a t * 'a t -> bool` |
| val | [`member`](../sig/MAT_GROUP_FF.md#val-member) | `'a t * 'a vector vector -> bool` |
| val | [`order`](../sig/MAT_GROUP_FF.md#val-order) | `'a t -> IntInf.int` |
| val | [`provenance`](../sig/MAT_GROUP_FF.md#val-provenance) | `'a t -> MathError.provenance` |
| val | [`radicalQuotient`](../sig/MAT_GROUP_FF.md#val-radicalquotient) | `budget -> 'a t * Random.gen -> {hom : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector vector -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> 'a vector vector option) option}}, permGroup : PermGroup.t} * Random.gen` |
| val | [`random`](../sig/MAT_GROUP_FF.md#val-random) | `'a t * Random.gen -> 'a vector vector * Random.gen` |
| val | [`solvableRadical`](../sig/MAT_GROUP_FF.md#val-solvableradical) | `budget -> 'a t * Random.gen -> 'a t * Random.gen` |
| val | [`sylowSubgroup`](../sig/MAT_GROUP_FF.md#val-sylowsubgroup) | `budget -> 'a t * IntInf.int * Random.gen -> 'a t * Random.gen` |
| val | [`toPcGroupOpt`](../sig/MAT_GROUP_FF.md#val-topcgroupopt) | `budget -> 'a t -> PcGroup.t option` |

---

<sub>Generated by runedoc from lib/math/group/mat\_group\_ff.sml; do not edit.</sub>
