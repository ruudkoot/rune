# structure PermGroup

[Group Theory](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **PermGroup**

|  |  |
| --- | --- |
| Signature | [`PERM_GROUP`](../sig/PERM_GROUP.md) |
| Status | required |
| Members | 68 |
| Tests | not listed |
| Source | [lib/math/group/perm\_group.sml](../../../../../lib/math/group/perm_group.sml) |

## Synopsis

```sml
structure PermGroup :> PERM_GROUP where type bsgs = Bsgs.t
```

Finite right-action permutation groups (`H65`) with immutable BSGS handles,
orbits, Atkinson minimal block systems, actions, homomorphisms, and group
products. Zero mutable `ref` caches.

## Members

What each means is on [`PERM_GROUP`](../sig/PERM_GROUP.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`action_result`](../sig/PERM_GROUP.md#type-action_result) | `{hom : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}, image : t, kernel : t}` |
| type | [`block_system`](../sig/PERM_GROUP.md#type-block_system) | `{blockOf : int vector, blocks : int list list}` |
| type | [`bsgs`](../sig/PERM_GROUP.md#type-bsgs) | `Bsgs.t` |
| type | [`budget`](../sig/PERM_GROUP.md#type-budget) | `{math : {maxBits : int, maxDataBytes : int, maxDegree : int, maxFactorWork : int, maxIters : int, maxMatrixDim : int, maxSeriesTerms : int}, maxBacktrackNodes : int, maxCompTreeDepth : int, maxCosets : int, maxFsaStates : int, maxRewriteRules : int, maxSubgroups : int}` |
| type | [`gset`](../sig/PERM_GROUP.md#type-gset) | `{action : 'a * Perm.t -> 'a, compare : 'a * 'a -> order, points : 'a vector}` |
| type | [`t`](../sig/PERM_GROUP.md#type-t) | *a type of its own* |
| val | [`actionOnBlocks`](../sig/PERM_GROUP.md#val-actiononblocks) | `budget -> t * block_system -> action_result` |
| val | [`actionOnCosets`](../sig/PERM_GROUP.md#val-actiononcosets) | `budget -> t * t -> {hom : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}, image : t, kernel : t, transversals : Perm.t vector}` |
| val | [`actionOnGSet`](../sig/PERM_GROUP.md#val-actionongset) | `budget -> t * 'a gset -> action_result` |
| val | [`actionOnOrbit`](../sig/PERM_GROUP.md#val-actiononorbit) | `budget -> t * int list -> action_result` |
| val | [`allBlocks`](../sig/PERM_GROUP.md#val-allblocks) | `budget -> t -> block_system list` |
| val | [`alt`](../sig/PERM_GROUP.md#val-alt) | `int -> t` |
| val | [`base`](../sig/PERM_GROUP.md#val-base) | `t -> int list` |
| val | [`bsgs`](../sig/PERM_GROUP.md#val-bsgs) | `t -> Bsgs.t` |
| val | [`commutatorSubgroup`](../sig/PERM_GROUP.md#val-commutatorsubgroup) | `budget -> t * t -> t` |
| val | [`conjugateSubgroup`](../sig/PERM_GROUP.md#val-conjugatesubgroup) | `budget -> t * Perm.t -> t` |
| val | [`cyclic`](../sig/PERM_GROUP.md#val-cyclic) | `int -> t` |
| val | [`degree`](../sig/PERM_GROUP.md#val-degree) | `t -> int` |
| val | [`dihedral`](../sig/PERM_GROUP.md#val-dihedral) | `int -> t` |
| val | [`directProduct`](../sig/PERM_GROUP.md#val-directproduct) | `budget -> t list -> {embeddings : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}} list, group : t, projections : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}} list}` |
| val | [`elementaryAbelian`](../sig/PERM_GROUP.md#val-elementaryabelian) | `int * int -> t` |
| val | [`elements`](../sig/PERM_GROUP.md#val-elements) | `budget -> t -> Perm.t list` |
| val | [`equal`](../sig/PERM_GROUP.md#val-equal) | `t * t -> bool` |
| val | [`fromBsgs`](../sig/PERM_GROUP.md#val-frombsgs) | `Perm.t list * Bsgs.t * MathError.provenance -> t` |
| val | [`fromGens`](../sig/PERM_GROUP.md#val-fromgens) | `budget -> int * Perm.t list -> t` |
| val | [`fromGensMode`](../sig/PERM_GROUP.md#val-fromgensmode) | `budget -> MathError.rand_mode -> int * Perm.t list * Random.gen -> t * Random.gen` |
| val | [`fromGensUnverified`](../sig/PERM_GROUP.md#val-fromgensunverified) | `budget -> int * Perm.t list * Random.gen -> t * Random.gen` |
| val | [`generators`](../sig/PERM_GROUP.md#val-generators) | `t -> Perm.t list` |
| val | [`groupCtx`](../sig/PERM_GROUP.md#val-groupctx) | `t -> {compare : Perm.t * Perm.t -> order, equal : Perm.t * Perm.t -> bool, identity : Perm.t, inv : Perm.t -> Perm.t, isAbelian : bool, isIdentity : Perm.t -> bool, mul : Perm.t * Perm.t -> Perm.t, name : string, orderOpt : IntInf.int option, pow : Perm.t * IntInf.int -> Perm.t, randomOpt : (Random.gen -> Perm.t * Random.gen) option, toString : Perm.t -> string}` |
| val | [`homFromImages`](../sig/PERM_GROUP.md#val-homfromimages) | `budget -> t * {compare : 'a * 'a -> order, equal : 'a * 'a -> bool, identity : 'a, inv : 'a -> 'a, isAbelian : bool, isIdentity : 'a -> bool, mul : 'a * 'a -> 'a, name : string, orderOpt : IntInf.int option, pow : 'a * IntInf.int -> 'a, randomOpt : (Random.gen -> 'a * Random.gen) option, toString : 'a -> string} * 'a list -> {imageGensOpt : 'a list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> 'a option, codomainName : string, domainName : string, preimageOpt : ('a -> Perm.t option) option}}` |
| val | [`homKernel`](../sig/PERM_GROUP.md#val-homkernel) | `budget -> t * {imageGensOpt : 'a list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> 'a option, codomainName : string, domainName : string, preimageOpt : ('a -> Perm.t option) option}} * ('a * 'a -> bool) -> t` |
| val | [`index`](../sig/PERM_GROUP.md#val-index) | `t * t -> IntInf.int` |
| val | [`isAbelian`](../sig/PERM_GROUP.md#val-isabelian) | `t -> bool` |
| val | [`isAlternating`](../sig/PERM_GROUP.md#val-isalternating) | `t -> bool` |
| val | [`isCyclic`](../sig/PERM_GROUP.md#val-iscyclic) | `t -> bool` |
| val | [`isFrobenius`](../sig/PERM_GROUP.md#val-isfrobenius) | `t -> bool` |
| val | [`isNormal`](../sig/PERM_GROUP.md#val-isnormal) | `t * t -> bool` |
| val | [`isPrimitive`](../sig/PERM_GROUP.md#val-isprimitive) | `t -> bool` |
| val | [`isRegular`](../sig/PERM_GROUP.md#val-isregular) | `t -> bool` |
| val | [`isSemiregular`](../sig/PERM_GROUP.md#val-issemiregular) | `t -> bool` |
| val | [`isSubgroup`](../sig/PERM_GROUP.md#val-issubgroup) | `t * t -> bool` |
| val | [`isSymmetric`](../sig/PERM_GROUP.md#val-issymmetric) | `t -> bool` |
| val | [`isTransitive`](../sig/PERM_GROUP.md#val-istransitive) | `t -> bool` |
| val | [`isTrivial`](../sig/PERM_GROUP.md#val-istrivial) | `t -> bool` |
| val | [`klein4`](../sig/PERM_GROUP.md#val-klein4) | `unit -> t` |
| val | [`member`](../sig/PERM_GROUP.md#val-member) | `t * Perm.t -> bool` |
| val | [`minimalBlocks`](../sig/PERM_GROUP.md#val-minimalblocks) | `t -> block_system list` |
| val | [`normalClosure`](../sig/PERM_GROUP.md#val-normalclosure) | `budget -> t * t -> t` |
| val | [`orbit`](../sig/PERM_GROUP.md#val-orbit) | `t * int -> int list` |
| val | [`orbits`](../sig/PERM_GROUP.md#val-orbits) | `t -> int list list` |
| val | [`order`](../sig/PERM_GROUP.md#val-order) | `t -> IntInf.int` |
| val | [`pointwiseStabilizer`](../sig/PERM_GROUP.md#val-pointwisestabilizer) | `budget -> t * int list -> t` |
| val | [`provenance`](../sig/PERM_GROUP.md#val-provenance) | `t -> MathError.provenance` |
| val | [`quotient`](../sig/PERM_GROUP.md#val-quotient) | `budget -> t * t -> {hom : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}, quot : t}` |
| val | [`random`](../sig/PERM_GROUP.md#val-random) | `t * Random.gen -> Perm.t * Random.gen` |
| val | [`reduceDegree`](../sig/PERM_GROUP.md#val-reducedegree) | `budget -> t -> {image : t, iso : {backward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}, forward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}}}` |
| val | [`regularAction`](../sig/PERM_GROUP.md#val-regularaction) | `budget -> t -> {image : t, iso : {backward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}, forward : {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}}}}` |
| val | [`semidirectProduct`](../sig/PERM_GROUP.md#val-semidirectproduct) | `budget -> t * t * (Perm.t * Perm.t -> Perm.t) -> t` |
| val | [`stabilizer`](../sig/PERM_GROUP.md#val-stabilizer) | `budget -> t * int -> t` |
| val | [`strongGens`](../sig/PERM_GROUP.md#val-stronggens) | `t -> Perm.t list` |
| val | [`subdirectProduct`](../sig/PERM_GROUP.md#val-subdirectproduct) | `budget -> t * t * {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}} * {imageGensOpt : Perm.t list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : Perm.t list option, kind : MathMap.hom_kind, map : {applyOpt : Perm.t -> Perm.t option, codomainName : string, domainName : string, preimageOpt : (Perm.t -> Perm.t option) option}} -> t` |
| val | [`subgroup`](../sig/PERM_GROUP.md#val-subgroup) | `budget -> t * Perm.t list -> t` |
| val | [`sym`](../sig/PERM_GROUP.md#val-sym) | `int -> t` |
| val | [`transitivity`](../sig/PERM_GROUP.md#val-transitivity) | `t -> int` |
| val | [`trivial`](../sig/PERM_GROUP.md#val-trivial) | `int -> t` |
| val | [`verifyBsgs`](../sig/PERM_GROUP.md#val-verifybsgs) | `budget -> t -> t` |
| val | [`wreathProduct`](../sig/PERM_GROUP.md#val-wreathproduct) | `budget -> t * t -> t` |
| val | [`wreathProductProductAction`](../sig/PERM_GROUP.md#val-wreathproductproductaction) | `budget -> t * t -> t` |

---

<sub>Generated by runedoc from lib/math/group/perm\_group.sml; do not edit.</sub>
