# structure ModRng

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **ModRng**

|  |  |
| --- | --- |
| Signature | [`MOD_RNG`](../sig/MOD_RNG.md) |
| Status | required |
| Members | 49 |
| Tests | not listed |
| Source | [lib/math/linalg/mod\_rng.sml](../../../../../lib/math/linalg/mod_rng.sml) |

## Synopsis

```sml
structure ModRng :> MOD_RNG
```

Free and finitely generated `R`\-modules over Euclidean domains
`'a RingCtx.euclidean_ctx` (including `Z` and `K[x]`) and free modules over
general unital rings `'a RingCtx.ring_ctx` (Magma V2.30 `H59`\-`H60`).

## Members

What each means is on [`MOD_RNG`](../sig/MOD_RNG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`hom_module`](../sig/MOD_RNG.md#type-hom_module) | `{basisHoms : 'a mod_hom list, codomain : 'a t, domain : 'a t, module : 'a t, toHom : 'a vector -> 'a mod_hom}` |
| type | [`mod_hom`](../sig/MOD_RNG.md#type-mod_hom) | *a type of its own* |
| type | [`ring_mod`](../sig/MOD_RNG.md#type-ring_mod) | *a type of its own* |
| type | [`t`](../sig/MOD_RNG.md#type-t) | *a type of its own* |
| val | [`applyHom`](../sig/MOD_RNG.md#val-applyhom) | `'a mod_hom * 'a vector -> 'a vector` |
| val | [`composeHom`](../sig/MOD_RNG.md#val-composehom) | `'a mod_hom * 'a mod_hom -> 'a mod_hom` |
| val | [`coordinates`](../sig/MOD_RNG.md#val-coordinates) | `'a t * 'a vector -> 'a vector` |
| val | [`coordinatesOpt`](../sig/MOD_RNG.md#val-coordinatesopt) | `'a t * 'a vector -> 'a vector option` |
| val | [`degree`](../sig/MOD_RNG.md#val-degree) | `'a t -> int` |
| val | [`directSum`](../sig/MOD_RNG.md#val-directsum) | `'a t * 'a t -> {inj1 : 'a mod_hom, inj2 : 'a mod_hom, module : 'a t, proj1 : 'a mod_hom, proj2 : 'a mod_hom}` |
| val | [`elementaryDivisorsWith`](../sig/MOD_RNG.md#val-elementarydivisorswith) | `('a -> ('a * int) list) -> 'a t -> ('a * int) list` |
| val | [`elementaryDivisorsZ`](../sig/MOD_RNG.md#val-elementarydivisorsz) | `IntInf.int t -> (IntInf.int * int) list` |
| val | [`equal`](../sig/MOD_RNG.md#val-equal) | `'a t * 'a t -> bool` |
| val | [`equalElem`](../sig/MOD_RNG.md#val-equalelem) | `'a t * 'a vector * 'a vector -> bool` |
| val | [`euclideanCtx`](../sig/MOD_RNG.md#val-euclideanctx) | `'a t -> {divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}}` |
| val | [`free`](../sig/MOD_RNG.md#val-free) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}} * int -> 'a t` |
| val | [`freeOverRing`](../sig/MOD_RNG.md#val-freeoverring) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * int -> 'a ring_mod` |
| val | [`freeRank`](../sig/MOD_RNG.md#val-freerank) | `'a t -> int` |
| val | [`freeZ`](../sig/MOD_RNG.md#val-freez) | `int -> IntInf.int t` |
| val | [`fromGenerators`](../sig/MOD_RNG.md#val-fromgenerators) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}} * int * 'a vector list -> 'a t` |
| val | [`fromIntMat`](../sig/MOD_RNG.md#val-fromintmat) | `IntMat.t -> IntInf.int t` |
| val | [`fromIntRelations`](../sig/MOD_RNG.md#val-fromintrelations) | `int * IntMat.t -> IntInf.int t` |
| val | [`fromRelations`](../sig/MOD_RNG.md#val-fromrelations) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}} * int * 'a vector list -> 'a t` |
| val | [`generatorMatrix`](../sig/MOD_RNG.md#val-generatormatrix) | `'a t -> 'a vector vector` |
| val | [`homFromImages`](../sig/MOD_RNG.md#val-homfromimages) | `'a t * 'a t * 'a vector list -> 'a mod_hom` |
| val | [`homFromMatrix`](../sig/MOD_RNG.md#val-homfrommatrix) | `'a t * 'a t * 'a vector vector -> 'a mod_hom` |
| val | [`homSpace`](../sig/MOD_RNG.md#val-homspace) | `'a t * 'a t -> 'a hom_module` |
| val | [`image`](../sig/MOD_RNG.md#val-image) | `'a mod_hom -> 'a t` |
| val | [`invariantFactors`](../sig/MOD_RNG.md#val-invariantfactors) | `'a t -> 'a list` |
| val | [`isFree`](../sig/MOD_RNG.md#val-isfree) | `'a t -> bool` |
| val | [`isSubmodule`](../sig/MOD_RNG.md#val-issubmodule) | `'a t * 'a t -> bool` |
| val | [`isZero`](../sig/MOD_RNG.md#val-iszero) | `'a t -> bool` |
| val | [`kernel`](../sig/MOD_RNG.md#val-kernel) | `'a mod_hom -> 'a t` |
| val | [`meet`](../sig/MOD_RNG.md#val-meet) | `'a t * 'a t -> 'a t` |
| val | [`member`](../sig/MOD_RNG.md#val-member) | `'a t * 'a vector -> bool` |
| val | [`quotient`](../sig/MOD_RNG.md#val-quotient) | `'a t * 'a t -> {projection : 'a mod_hom, quot : 'a t}` |
| val | [`reduce`](../sig/MOD_RNG.md#val-reduce) | `'a t * 'a vector -> 'a vector` |
| val | [`relationMatrix`](../sig/MOD_RNG.md#val-relationmatrix) | `'a t -> 'a vector vector` |
| val | [`ringDirectSum`](../sig/MOD_RNG.md#val-ringdirectsum) | `'a ring_mod * 'a ring_mod -> 'a ring_mod` |
| val | [`ringHomFromMatrix`](../sig/MOD_RNG.md#val-ringhomfrommatrix) | `'a ring_mod * 'a ring_mod * 'a vector vector -> {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`ringModCtx`](../sig/MOD_RNG.md#val-ringmodctx) | `'a ring_mod -> {add : 'a vector * 'a vector -> 'a vector, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, isFree : bool, isZero : 'a vector -> bool, name : string, neg : 'a vector -> 'a vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector -> 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}` |
| val | [`ringModRank`](../sig/MOD_RNG.md#val-ringmodrank) | `'a ring_mod -> int` |
| val | [`submodule`](../sig/MOD_RNG.md#val-submodule) | `'a t * 'a vector list -> 'a t` |
| val | [`sum`](../sig/MOD_RNG.md#val-sum) | `'a t * 'a t -> 'a t` |
| val | [`toAbelianGroup`](../sig/MOD_RNG.md#val-toabeliangroup) | `IntInf.int t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`toMathHom`](../sig/MOD_RNG.md#val-tomathhom) | `'a mod_hom -> {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`toModuleCtx`](../sig/MOD_RNG.md#val-tomodulectx) | `'a t -> {add : 'a vector * 'a vector -> 'a vector, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, isFree : bool, isZero : 'a vector -> bool, name : string, neg : 'a vector -> 'a vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector -> 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}` |
| val | [`torsionSubmodule`](../sig/MOD_RNG.md#val-torsionsubmodule) | `'a t -> 'a t` |
| val | [`zero`](../sig/MOD_RNG.md#val-zero) | `'a t -> 'a vector` |

---

<sub>Generated by runedoc from lib/math/linalg/mod\_rng.sml; do not edit.</sub>
