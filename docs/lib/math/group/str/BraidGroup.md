# structure BraidGroup

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **BraidGroup**

|  |  |
| --- | --- |
| Signature | [`BRAID_GROUP`](../sig/BRAID_GROUP.md) |
| Status | required |
| Members | 39 |
| Tests | not listed |
| Source | [lib/math/group/braid\_group.sml](../../../../../lib/math/group/braid_group.sml) |

## Synopsis

```sml
structure BraidGroup :> BRAID_GROUP
```

Artin braid groups `B_n` (Magma V2.30 Chapter `H82`) with Artin and
Birman-Ko-Lee (BKL) dual Garside normal forms, Elrifai-Morton / Gebhardt
ultra-summit conjugacy and centralizers, and Burau / Lawrence-Krammer
representations.

## Members

What each means is on [`BRAID_GROUP`](../sig/BRAID_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`braid`](../sig/BRAID_GROUP.md#type-braid) | *a type of its own* |
| type | [`budget`](../sig/BRAID_GROUP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`garside_nf`](../sig/BRAID_GROUP.md#type-garside_nf) | `{factors : Perm.t list, infimum : int}` |
| type | [`laurent2_poly`](../sig/BRAID_GROUP.md#type-laurent2_poly) | `(int * int * IntInf.int) list` |
| type | [`laurent_poly`](../sig/BRAID_GROUP.md#type-laurent_poly) | `(int * IntInf.int) list` |
| datatype | [`presentation`](../sig/BRAID_GROUP.md#type-presentation) | `Artin` &#124; `Bkl` |
| type | [`t`](../sig/BRAID_GROUP.md#type-t) | *a type of its own* |
| val | [`artinGenerator`](../sig/BRAID_GROUP.md#val-artingenerator) | `t * int -> braid` |
| val | [`artinGenerators`](../sig/BRAID_GROUP.md#val-artingenerators) | `t -> braid list` |
| val | [`bklGenerator`](../sig/BRAID_GROUP.md#val-bklgenerator) | `t * int * int -> braid` |
| val | [`burauAt`](../sig/BRAID_GROUP.md#val-burauat) | `{reduced : bool} -> {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> t * braid * 'a -> 'a vector vector` |
| val | [`burauLaurent`](../sig/BRAID_GROUP.md#val-buraulaurent) | `{reduced : bool} -> t * braid -> laurent_poly vector vector` |
| val | [`canonicalLength`](../sig/BRAID_GROUP.md#val-canonicallength) | `t * braid -> int` |
| val | [`centralizer`](../sig/BRAID_GROUP.md#val-centralizer) | `budget -> t * braid -> (braid list, int) MathError.decision` |
| val | [`commutator`](../sig/BRAID_GROUP.md#val-commutator) | `t * braid * braid -> braid` |
| val | [`conjugate`](../sig/BRAID_GROUP.md#val-conjugate) | `t * braid * braid -> braid` |
| val | [`cycling`](../sig/BRAID_GROUP.md#val-cycling) | `t * braid -> braid * braid` |
| val | [`decycling`](../sig/BRAID_GROUP.md#val-decycling) | `t * braid -> braid * braid` |
| val | [`fromArtinWord`](../sig/BRAID_GROUP.md#val-fromartinword) | `t * int vector -> braid` |
| val | [`fundamentalElement`](../sig/BRAID_GROUP.md#val-fundamentalelement) | `t -> braid` |
| val | [`groupCtx`](../sig/BRAID_GROUP.md#val-groupctx) | `t -> {compare : braid * braid -> order, equal : braid * braid -> bool, identity : braid, inv : braid -> braid, isAbelian : bool, isIdentity : braid -> bool, mul : braid * braid -> braid, name : string, orderOpt : IntInf.int option, pow : braid * IntInf.int -> braid, randomOpt : (Random.gen -> braid * Random.gen) option, toString : braid -> string}` |
| val | [`identity`](../sig/BRAID_GROUP.md#val-identity) | `t -> braid` |
| val | [`inducedPerm`](../sig/BRAID_GROUP.md#val-inducedperm) | `t * braid -> Perm.t` |
| val | [`infimum`](../sig/BRAID_GROUP.md#val-infimum) | `t * braid -> int` |
| val | [`inv`](../sig/BRAID_GROUP.md#val-inv) | `t * braid -> braid` |
| val | [`isConjugate`](../sig/BRAID_GROUP.md#val-isconjugate) | `budget -> t * braid * braid -> (braid option, int) MathError.decision` |
| val | [`isPure`](../sig/BRAID_GROUP.md#val-ispure) | `t * braid -> bool` |
| val | [`lawrenceKrammerAt`](../sig/BRAID_GROUP.md#val-lawrencekrammerat) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} -> t * braid * 'a * 'a -> 'a vector vector` |
| val | [`lawrenceKrammerLaurent`](../sig/BRAID_GROUP.md#val-lawrencekrammerlaurent) | `t * braid -> laurent2_poly vector vector` |
| val | [`leftNormalForm`](../sig/BRAID_GROUP.md#val-leftnormalform) | `t * braid -> garside_nf` |
| val | [`make`](../sig/BRAID_GROUP.md#val-make) | `int * presentation -> t` |
| val | [`mul`](../sig/BRAID_GROUP.md#val-mul) | `t * braid * braid -> braid` |
| val | [`pow`](../sig/BRAID_GROUP.md#val-pow) | `t * braid * IntInf.int -> braid` |
| val | [`presentationKind`](../sig/BRAID_GROUP.md#val-presentationkind) | `t -> presentation` |
| val | [`rightNormalForm`](../sig/BRAID_GROUP.md#val-rightnormalform) | `t * braid -> garside_nf` |
| val | [`strands`](../sig/BRAID_GROUP.md#val-strands) | `t -> int` |
| val | [`supremum`](../sig/BRAID_GROUP.md#val-supremum) | `t * braid -> int` |
| val | [`toArtinWord`](../sig/BRAID_GROUP.md#val-toartinword) | `t * braid -> int vector` |
| val | [`ultraSummitSet`](../sig/BRAID_GROUP.md#val-ultrasummitset) | `budget -> t * braid -> (braid list, int) MathError.decision` |

---

<sub>Generated by runedoc from lib/math/group/braid\_group.sml; do not edit.</sub>
