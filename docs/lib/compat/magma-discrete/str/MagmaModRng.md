# structure MagmaModRng

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaModRng**

|  |  |
| --- | --- |
| Signature | [`MAGMA_MOD_RNG`](../sig/MAGMA_MOD_RNG.md) |
| Status | required |
| Members | 50 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

## Synopsis

```sml
structure MagmaModRng :> MAGMA_MOD_RNG where type 'a module = 'a ModRng.t and type 'a mod_hom = 'a ModRng.mod_hom and type 'a ring_mod = 'a ModRng.ring_mod
```

Magma V2.30 typed Modules over Rings compatibility facade (`H59`\-`H60`).

## Members

What each means is on [`MAGMA_MOD_RNG`](../sig/MAGMA_MOD_RNG.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`hom_module`](../sig/MAGMA_MOD_RNG.md#type-hom_module) | `{basisHoms : 'a ModRng.mod_hom list, codomain : 'a ModRng.t, domain : 'a ModRng.t, module : 'a ModRng.t, toHom : 'a vector -> 'a ModRng.mod_hom}` |
| type | [`mod_hom`](../sig/MAGMA_MOD_RNG.md#type-mod_hom) | `'a ModRng.mod_hom` |
| type | [`module`](../sig/MAGMA_MOD_RNG.md#type-module) | `'a ModRng.t` |
| type | [`ring_mod`](../sig/MAGMA_MOD_RNG.md#type-ring_mod) | `'a ModRng.ring_mod` |
| val | [`ApplyHom`](../sig/MAGMA_MOD_RNG.md#val-applyhom) | `'a ModRng.mod_hom * 'a vector -> 'a vector` |
| val | [`BaseRing`](../sig/MAGMA_MOD_RNG.md#val-basering) | `'a ModRng.t -> {divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}}` |
| val | [`ComposeHom`](../sig/MAGMA_MOD_RNG.md#val-composehom) | `'a ModRng.mod_hom * 'a ModRng.mod_hom -> 'a ModRng.mod_hom` |
| val | [`Coordinates`](../sig/MAGMA_MOD_RNG.md#val-coordinates) | `'a ModRng.t * 'a vector -> 'a vector` |
| val | [`CoordinatesOpt`](../sig/MAGMA_MOD_RNG.md#val-coordinatesopt) | `'a ModRng.t * 'a vector -> 'a vector option` |
| val | [`Degree`](../sig/MAGMA_MOD_RNG.md#val-degree) | `'a ModRng.t -> int` |
| val | [`DirectSum`](../sig/MAGMA_MOD_RNG.md#val-directsum) | `'a ModRng.t * 'a ModRng.t -> {inj1 : 'a ModRng.mod_hom, inj2 : 'a ModRng.mod_hom, module : 'a ModRng.t, proj1 : 'a ModRng.mod_hom, proj2 : 'a ModRng.mod_hom}` |
| val | [`ElementaryDivisors`](../sig/MAGMA_MOD_RNG.md#val-elementarydivisors) | `('a -> ('a * int) list) -> 'a ModRng.t -> ('a * int) list` |
| val | [`ElementaryDivisorsZ`](../sig/MAGMA_MOD_RNG.md#val-elementarydivisorsz) | `IntInf.int ModRng.t -> (IntInf.int * int) list` |
| val | [`Equal`](../sig/MAGMA_MOD_RNG.md#val-equal) | `'a ModRng.t * 'a ModRng.t -> bool` |
| val | [`EqualElem`](../sig/MAGMA_MOD_RNG.md#val-equalelem) | `'a ModRng.t * 'a vector * 'a vector -> bool` |
| val | [`FreeRingModule`](../sig/MAGMA_MOD_RNG.md#val-freeringmodule) | `{add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a} * int -> 'a ModRng.ring_mod` |
| val | [`FreeZModule`](../sig/MAGMA_MOD_RNG.md#val-freezmodule) | `int -> IntInf.int ModRng.t` |
| val | [`FromIntMatrix`](../sig/MAGMA_MOD_RNG.md#val-fromintmatrix) | `IntMat.t -> IntInf.int ModRng.t` |
| val | [`FromIntRelations`](../sig/MAGMA_MOD_RNG.md#val-fromintrelations) | `int * IntMat.t -> IntInf.int ModRng.t` |
| val | [`GeneratorMatrix`](../sig/MAGMA_MOD_RNG.md#val-generatormatrix) | `'a ModRng.t -> 'a vector vector` |
| val | [`Hom`](../sig/MAGMA_MOD_RNG.md#val-hom) | `'a ModRng.t * 'a ModRng.t -> 'a hom_module` |
| val | [`HomFromImages`](../sig/MAGMA_MOD_RNG.md#val-homfromimages) | `'a ModRng.t * 'a ModRng.t * 'a vector list -> 'a ModRng.mod_hom` |
| val | [`HomFromMatrix`](../sig/MAGMA_MOD_RNG.md#val-homfrommatrix) | `'a ModRng.t * 'a ModRng.t * 'a vector vector -> 'a ModRng.mod_hom` |
| val | [`Image`](../sig/MAGMA_MOD_RNG.md#val-image) | `'a ModRng.mod_hom -> 'a ModRng.t` |
| val | [`Invariants`](../sig/MAGMA_MOD_RNG.md#val-invariants) | `'a ModRng.t -> 'a list` |
| val | [`IsFree`](../sig/MAGMA_MOD_RNG.md#val-isfree) | `'a ModRng.t -> bool` |
| val | [`IsSubmodule`](../sig/MAGMA_MOD_RNG.md#val-issubmodule) | `'a ModRng.t * 'a ModRng.t -> bool` |
| val | [`IsZero`](../sig/MAGMA_MOD_RNG.md#val-iszero) | `'a ModRng.t -> bool` |
| val | [`Kernel`](../sig/MAGMA_MOD_RNG.md#val-kernel) | `'a ModRng.mod_hom -> 'a ModRng.t` |
| val | [`Meet`](../sig/MAGMA_MOD_RNG.md#val-meet) | `'a ModRng.t * 'a ModRng.t -> 'a ModRng.t` |
| val | [`Member`](../sig/MAGMA_MOD_RNG.md#val-member) | `'a ModRng.t * 'a vector -> bool` |
| val | [`ModuleContext`](../sig/MAGMA_MOD_RNG.md#val-modulecontext) | `'a ModRng.t -> {add : 'a vector * 'a vector -> 'a vector, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, isFree : bool, isZero : 'a vector -> bool, name : string, neg : 'a vector -> 'a vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector -> 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}` |
| val | [`Quotient`](../sig/MAGMA_MOD_RNG.md#val-quotient) | `'a ModRng.t * 'a ModRng.t -> {projection : 'a ModRng.mod_hom, quot : 'a ModRng.t}` |
| val | [`QuotientFromRelations`](../sig/MAGMA_MOD_RNG.md#val-quotientfromrelations) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}} * int * 'a vector list -> 'a ModRng.t` |
| val | [`RModule`](../sig/MAGMA_MOD_RNG.md#val-rmodule) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}} * int -> 'a ModRng.t` |
| val | [`RSpace`](../sig/MAGMA_MOD_RNG.md#val-rspace) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}} * int -> 'a ModRng.t` |
| val | [`Rank`](../sig/MAGMA_MOD_RNG.md#val-rank) | `'a ModRng.t -> int` |
| val | [`Reduce`](../sig/MAGMA_MOD_RNG.md#val-reduce) | `'a ModRng.t * 'a vector -> 'a vector` |
| val | [`RelationMatrix`](../sig/MAGMA_MOD_RNG.md#val-relationmatrix) | `'a ModRng.t -> 'a vector vector` |
| val | [`RingModuleContext`](../sig/MAGMA_MOD_RNG.md#val-ringmodulecontext) | `'a ModRng.ring_mod -> {add : 'a vector * 'a vector -> 'a vector, compare : 'a vector * 'a vector -> order, equal : 'a vector * 'a vector -> bool, isFree : bool, isZero : 'a vector -> bool, name : string, neg : 'a vector -> 'a vector, rankOpt : int option, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, scale : 'a * 'a vector -> 'a vector, sub : 'a vector * 'a vector -> 'a vector, toString : 'a vector -> string, zero : 'a vector}` |
| val | [`RingModuleDirectSum`](../sig/MAGMA_MOD_RNG.md#val-ringmoduledirectsum) | `'a ModRng.ring_mod * 'a ModRng.ring_mod -> 'a ModRng.ring_mod` |
| val | [`RingModuleHom`](../sig/MAGMA_MOD_RNG.md#val-ringmodulehom) | `'a ModRng.ring_mod * 'a ModRng.ring_mod * 'a vector vector -> {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`RingModuleRank`](../sig/MAGMA_MOD_RNG.md#val-ringmodulerank) | `'a ModRng.ring_mod -> int` |
| val | [`Submodule`](../sig/MAGMA_MOD_RNG.md#val-submodule) | `'a ModRng.t * 'a vector list -> 'a ModRng.t` |
| val | [`SubmoduleFromGenerators`](../sig/MAGMA_MOD_RNG.md#val-submodulefromgenerators) | `{divRem : 'a * 'a -> 'a * 'a, exactDiv : 'a * 'a -> 'a option, gcd : 'a * 'a -> 'a, gcdExt : 'a * 'a -> {g : 'a, u : 'a, v : 'a}, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}, unitNormal : 'a -> {canonical : 'a, unitPart : 'a}} * int * 'a vector list -> 'a ModRng.t` |
| val | [`Sum`](../sig/MAGMA_MOD_RNG.md#val-sum) | `'a ModRng.t * 'a ModRng.t -> 'a ModRng.t` |
| val | [`ToAbelianGroup`](../sig/MAGMA_MOD_RNG.md#val-toabeliangroup) | `IntInf.int ModRng.t -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`ToMathHom`](../sig/MAGMA_MOD_RNG.md#val-tomathhom) | `'a ModRng.mod_hom -> {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}` |
| val | [`TorsionSubmodule`](../sig/MAGMA_MOD_RNG.md#val-torsionsubmodule) | `'a ModRng.t -> 'a ModRng.t` |
| val | [`Zero`](../sig/MAGMA_MOD_RNG.md#val-zero) | `'a ModRng.t -> 'a vector` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_space\_mod.sml; do not edit.</sub>
