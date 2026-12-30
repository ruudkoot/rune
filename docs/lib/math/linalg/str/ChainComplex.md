# structure ChainComplex

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **ChainComplex**

|  |  |
| --- | --- |
| Signature | [`CHAIN_COMPLEX`](../sig/CHAIN_COMPLEX.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/math/linalg/chain\_complex.sml](../../../../../lib/math/linalg/chain_complex.sml) |

## Synopsis

```sml
structure ChainComplex :> CHAIN_COMPLEX
```

Bounded graded chain complexes over `Z` ([`IntMat`](../str/IntMat.md) / [`SparseExactCore`](../../../sparse-exact/str/SparseExactCore.md)) and
over arbitrary exact fields `'a RingCtx.field_ctx` ([`MatCtx`](../str/MatCtx.md)), following
Rune's row-vector action convention (`d_{k+1} * d_k = 0`) and Magma V2.30
Chapter `H62`.

## Members

What each means is on [`CHAIN_COMPLEX`](../sig/CHAIN_COMPLEX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`field_chain_map`](../sig/CHAIN_COMPLEX.md#type-field_chain_map) | *a type of its own* |
| type | [`field_complex`](../sig/CHAIN_COMPLEX.md#type-field_complex) | *a type of its own* |
| type | [`z_chain_map`](../sig/CHAIN_COMPLEX.md#type-z_chain_map) | *a type of its own* |
| type | [`z_complex`](../sig/CHAIN_COMPLEX.md#type-z_complex) | *a type of its own* |
| val | [`bettiNumberField`](../sig/CHAIN_COMPLEX.md#val-bettinumberfield) | `'a field_complex * int -> int` |
| val | [`bettiNumberZ`](../sig/CHAIN_COMPLEX.md#val-bettinumberz) | `z_complex * int -> int` |
| val | [`chainMapField`](../sig/CHAIN_COMPLEX.md#val-chainmapfield) | `'a field_complex * 'a field_complex * (int * 'a vector vector) list -> 'a field_chain_map` |
| val | [`chainMapZ`](../sig/CHAIN_COMPLEX.md#val-chainmapz) | `z_complex * z_complex * (int * IntMat.t) list -> z_chain_map` |
| val | [`degreesField`](../sig/CHAIN_COMPLEX.md#val-degreesfield) | `'a field_complex -> int * int` |
| val | [`degreesZ`](../sig/CHAIN_COMPLEX.md#val-degreesz) | `z_complex -> int * int` |
| val | [`differentialField`](../sig/CHAIN_COMPLEX.md#val-differentialfield) | `'a field_complex * int -> 'a vector vector` |
| val | [`differentialZ`](../sig/CHAIN_COMPLEX.md#val-differentialz) | `z_complex * int -> IntMat.t` |
| val | [`directSumField`](../sig/CHAIN_COMPLEX.md#val-directsumfield) | `'a field_complex * 'a field_complex -> 'a field_complex` |
| val | [`directSumZ`](../sig/CHAIN_COMPLEX.md#val-directsumz) | `z_complex * z_complex -> z_complex` |
| val | [`eulerCharacteristicField`](../sig/CHAIN_COMPLEX.md#val-eulercharacteristicfield) | `'a field_complex -> int` |
| val | [`eulerCharacteristicZ`](../sig/CHAIN_COMPLEX.md#val-eulercharacteristicz) | `z_complex -> int` |
| val | [`fieldOf`](../sig/CHAIN_COMPLEX.md#val-fieldof) | `'a field_complex -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`fromFieldMats`](../sig/CHAIN_COMPLEX.md#val-fromfieldmats) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {diffs : 'a vector vector list, low : int, ranks : int list} -> 'a field_complex` |
| val | [`fromIntMats`](../sig/CHAIN_COMPLEX.md#val-fromintmats) | `{diffs : IntMat.t list, low : int, ranks : int list} -> z_complex` |
| val | [`fromSparseZ`](../sig/CHAIN_COMPLEX.md#val-fromsparsez) | `{diffs : IntInf.int SparseExactCore.csr list, low : int, ranks : int list} -> z_complex` |
| val | [`homologyField`](../sig/CHAIN_COMPLEX.md#val-homologyfield) | `'a field_complex * int -> {boundaries : 'a VecSpace.t, cycles : 'a VecSpace.t, homology : 'a VecSpace.t, lift : 'a vector -> 'a vector, projection : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}}` |
| val | [`homologyZ`](../sig/CHAIN_COMPLEX.md#val-homologyz) | `z_complex * int -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`inducedHomologyField`](../sig/CHAIN_COMPLEX.md#val-inducedhomologyfield) | `'a field_chain_map * int -> {hom : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, matrix : 'a vector vector}` |
| val | [`inducedHomologyZ`](../sig/CHAIN_COMPLEX.md#val-inducedhomologyz) | `z_chain_map * int -> {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> AbelianGroup.elt option) option}}` |
| val | [`isExactField`](../sig/CHAIN_COMPLEX.md#val-isexactfield) | `'a field_complex -> bool` |
| val | [`isExactZ`](../sig/CHAIN_COMPLEX.md#val-isexactz) | `z_complex -> bool` |
| val | [`mapAtField`](../sig/CHAIN_COMPLEX.md#val-mapatfield) | `'a field_chain_map * int -> 'a vector vector` |
| val | [`mapAtZ`](../sig/CHAIN_COMPLEX.md#val-mapatz) | `z_chain_map * int -> IntMat.t` |
| val | [`mappingConeField`](../sig/CHAIN_COMPLEX.md#val-mappingconefield) | `'a field_chain_map -> 'a field_complex` |
| val | [`mappingConeZ`](../sig/CHAIN_COMPLEX.md#val-mappingconez) | `z_chain_map -> z_complex` |
| val | [`rankField`](../sig/CHAIN_COMPLEX.md#val-rankfield) | `'a field_complex * int -> int` |
| val | [`rankZ`](../sig/CHAIN_COMPLEX.md#val-rankz) | `z_complex * int -> int` |
| val | [`shiftField`](../sig/CHAIN_COMPLEX.md#val-shiftfield) | `'a field_complex * int -> 'a field_complex` |
| val | [`shiftZ`](../sig/CHAIN_COMPLEX.md#val-shiftz) | `z_complex * int -> z_complex` |
| val | [`verifyBoundaryField`](../sig/CHAIN_COMPLEX.md#val-verifyboundaryfield) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {diffs : 'a vector vector list, low : int, ranks : int list} -> bool` |
| val | [`verifyBoundaryZ`](../sig/CHAIN_COMPLEX.md#val-verifyboundaryz) | `{diffs : IntMat.t list, low : int, ranks : int list} -> bool` |
| val | [`verifyChainMapField`](../sig/CHAIN_COMPLEX.md#val-verifychainmapfield) | `'a field_complex * 'a field_complex * (int * 'a vector vector) list -> bool` |
| val | [`verifyChainMapZ`](../sig/CHAIN_COMPLEX.md#val-verifychainmapz) | `z_complex * z_complex * (int * IntMat.t) list -> bool` |

---

<sub>Generated by runedoc from lib/math/linalg/chain\_complex.sml; do not edit.</sub>
