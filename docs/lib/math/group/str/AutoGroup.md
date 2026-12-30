# structure AutoGroup

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **AutoGroup**

|  |  |
| --- | --- |
| Signature | [`AUTO_GROUP`](../sig/AUTO_GROUP.md) |
| Status | required |
| Members | 27 |
| Tests | not listed |
| Source | [lib/math/group/auto\_group.sml](../../../../../lib/math/group/auto_group.sml) |

## Synopsis

```sml
structure AutoGroup :> AUTO_GROUP where type perm_group = PermGroup.t and type pc_group = PcGroup.t and type pc_elt = PcGroup.elt
```

Automorphism groups (`H74`) for finite permutation, soluble PC, and abelian
groups via Hillar-Rhea abelian matrix generators, Eick-Leedham-Green-O'Brien
p-group lifting, Cannon-Holt radical lifting, and centralizer-orbit-reduced
invariant search.

Zero hidden `ref` caches. Right-action convention throughout:
`compose (f, h)(x) = h (f x)` and `innerAutomorphism (aut, g)(x) = g^-1 * x * g`.

## Members

What each means is on [`AUTO_GROUP`](../sig/AUTO_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`auto`](../sig/AUTO_GROUP.md#type-auto) | *a type of its own* |
| type | [`budget`](../sig/AUTO_GROUP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`pc_elt`](../sig/AUTO_GROUP.md#type-pc_elt) | `PcGroup.elt` |
| type | [`pc_group`](../sig/AUTO_GROUP.md#type-pc_group) | `PcGroup.t` |
| type | [`perm_group`](../sig/AUTO_GROUP.md#type-perm_group) | `PermGroup.t` |
| type | [`t`](../sig/AUTO_GROUP.md#type-t) | *a type of its own* |
| val | [`apply`](../sig/AUTO_GROUP.md#val-apply) | `'a auto * 'a -> 'a` |
| val | [`applyInv`](../sig/AUTO_GROUP.md#val-applyinv) | `'a auto * 'a -> 'a` |
| val | [`autAbelianGroup`](../sig/AUTO_GROUP.md#val-autabeliangroup) | `budget -> {freeRank : int, invariants : IntInf.int list} -> AbelianGroup.elt t` |
| val | [`autPcGroup`](../sig/AUTO_GROUP.md#val-autpcgroup) | `budget -> PcGroup.t -> PcGroup.elt t` |
| val | [`autPermGroup`](../sig/AUTO_GROUP.md#val-autpermgroup) | `budget -> PermGroup.t -> Perm.t t` |
| val | [`compose`](../sig/AUTO_GROUP.md#val-compose) | `'a auto * 'a auto -> 'a auto` |
| val | [`equalAuto`](../sig/AUTO_GROUP.md#val-equalauto) | `'a auto * 'a auto -> bool` |
| val | [`generators`](../sig/AUTO_GROUP.md#val-generators) | `'a t -> 'a auto list` |
| val | [`groupCtx`](../sig/AUTO_GROUP.md#val-groupctx) | `'a t -> {compare : 'a auto * 'a auto -> order, equal : 'a auto * 'a auto -> bool, identity : 'a auto, inv : 'a auto -> 'a auto, isAbelian : bool, isIdentity : 'a auto -> bool, mul : 'a auto * 'a auto -> 'a auto, name : string, orderOpt : IntInf.int option, pow : 'a auto * IntInf.int -> 'a auto, randomOpt : (Random.gen -> 'a auto * Random.gen) option, toString : 'a auto -> string}` |
| val | [`holomorphPerm`](../sig/AUTO_GROUP.md#val-holomorphperm) | `budget -> PermGroup.t -> {embedding : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}, holomorph : PermGroup.t}` |
| val | [`identity`](../sig/AUTO_GROUP.md#val-identity) | `'a t -> 'a auto` |
| val | [`innerAutomorphism`](../sig/AUTO_GROUP.md#val-innerautomorphism) | `'a t * 'a -> 'a auto` |
| val | [`innerGenerators`](../sig/AUTO_GROUP.md#val-innergenerators) | `'a t -> 'a auto list` |
| val | [`inv`](../sig/AUTO_GROUP.md#val-inv) | `'a auto -> 'a auto` |
| val | [`isInner`](../sig/AUTO_GROUP.md#val-isinner) | `'a t * 'a auto -> 'a option` |
| val | [`order`](../sig/AUTO_GROUP.md#val-order) | `'a t -> IntInf.int` |
| val | [`outerGroup`](../sig/AUTO_GROUP.md#val-outergroup) | `budget -> 'a t -> {hom : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a auto list option, kind : MathMap.hom_kind, map : {applyOpt : 'a auto -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> 'a auto option) option}}, permGroup : PermGroup.t}` |
| val | [`outerOrder`](../sig/AUTO_GROUP.md#val-outerorder) | `'a t -> IntInf.int` |
| val | [`permRep`](../sig/AUTO_GROUP.md#val-permrep) | `budget -> 'a t -> {iso : {backward : {imageGensOpt : 'a auto list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> 'a auto option, codomainName : string, domainName : string, preimageOpt : ('a auto -> Perm.t option) option}}, forward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a auto list option, kind : MathMap.hom_kind, map : {applyOpt : 'a auto -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> 'a auto option) option}}}, permGroup : PermGroup.t}` |
| val | [`pow`](../sig/AUTO_GROUP.md#val-pow) | `'a auto * IntInf.int -> 'a auto` |
| val | [`toMathIso`](../sig/AUTO_GROUP.md#val-tomathiso) | `'a auto -> {backward : {imageGensOpt : 'a list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a list option, kind : MathMap.hom_kind, map : {applyOpt : 'a -> 'a option, codomainName : string, domainName : string, preimageOpt : ('a -> 'a option) option}}, forward : {imageGensOpt : 'a list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a list option, kind : MathMap.hom_kind, map : {applyOpt : 'a -> 'a option, codomainName : string, domainName : string, preimageOpt : ('a -> 'a option) option}}}` |

---

<sub>Generated by runedoc from lib/math/group/auto\_group.sml; do not edit.</sub>
