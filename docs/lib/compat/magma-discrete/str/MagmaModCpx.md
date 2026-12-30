# structure MagmaModCpx

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; [Structures](../structures.md) &rsaquo; **MagmaModCpx**

|  |  |
| --- | --- |
| Signature | [`MAGMA_MOD_CPX`](../sig/MAGMA_MOD_CPX.md) |
| Status | required |
| Members | 38 |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

## Synopsis

```sml
structure MagmaModCpx :> MAGMA_MOD_CPX where type z_complex = ChainComplex.z_complex and type 'a field_complex = 'a ChainComplex.field_complex and type z_chain_map = ChainComplex.z_chain_map and type 'a field_chain_map = 'a ChainComplex.field_chain_map
```

Magma V2.30 typed Chain Complexes compatibility facade (`H62`).

## Members

What each means is on [`MAGMA_MOD_CPX`](../sig/MAGMA_MOD_CPX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`field_chain_map`](../sig/MAGMA_MOD_CPX.md#type-field_chain_map) | `'a ChainComplex.field_chain_map` |
| type | [`field_complex`](../sig/MAGMA_MOD_CPX.md#type-field_complex) | `'a ChainComplex.field_complex` |
| type | [`z_chain_map`](../sig/MAGMA_MOD_CPX.md#type-z_chain_map) | `ChainComplex.z_chain_map` |
| type | [`z_complex`](../sig/MAGMA_MOD_CPX.md#type-z_complex) | `ChainComplex.z_complex` |
| val | [`BaseField`](../sig/MAGMA_MOD_CPX.md#val-basefield) | `'a ChainComplex.field_complex -> {divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}}` |
| val | [`BettiNumber`](../sig/MAGMA_MOD_CPX.md#val-bettinumber) | `'a ChainComplex.field_complex * int -> int` |
| val | [`BettiNumberZ`](../sig/MAGMA_MOD_CPX.md#val-bettinumberz) | `ChainComplex.z_complex * int -> int` |
| val | [`BoundaryMap`](../sig/MAGMA_MOD_CPX.md#val-boundarymap) | `'a ChainComplex.field_complex * int -> 'a vector vector` |
| val | [`BoundaryMapZ`](../sig/MAGMA_MOD_CPX.md#val-boundarymapz) | `ChainComplex.z_complex * int -> IntMat.t` |
| val | [`ChainMap`](../sig/MAGMA_MOD_CPX.md#val-chainmap) | `'a ChainComplex.field_complex * 'a ChainComplex.field_complex * (int * 'a vector vector) list -> 'a ChainComplex.field_chain_map` |
| val | [`ChainMapZ`](../sig/MAGMA_MOD_CPX.md#val-chainmapz) | `ChainComplex.z_complex * ChainComplex.z_complex * (int * IntMat.t) list -> ChainComplex.z_chain_map` |
| val | [`Complex`](../sig/MAGMA_MOD_CPX.md#val-complex) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {diffs : 'a vector vector list, low : int, ranks : int list} -> 'a ChainComplex.field_complex` |
| val | [`ComplexSparseZ`](../sig/MAGMA_MOD_CPX.md#val-complexsparsez) | `{diffs : IntInf.int SparseExactCore.csr list, low : int, ranks : int list} -> ChainComplex.z_complex` |
| val | [`ComplexZ`](../sig/MAGMA_MOD_CPX.md#val-complexz) | `{diffs : IntMat.t list, low : int, ranks : int list} -> ChainComplex.z_complex` |
| val | [`Degrees`](../sig/MAGMA_MOD_CPX.md#val-degrees) | `'a ChainComplex.field_complex -> int * int` |
| val | [`DegreesZ`](../sig/MAGMA_MOD_CPX.md#val-degreesz) | `ChainComplex.z_complex -> int * int` |
| val | [`DirectSum`](../sig/MAGMA_MOD_CPX.md#val-directsum) | `'a ChainComplex.field_complex * 'a ChainComplex.field_complex -> 'a ChainComplex.field_complex` |
| val | [`DirectSumZ`](../sig/MAGMA_MOD_CPX.md#val-directsumz) | `ChainComplex.z_complex * ChainComplex.z_complex -> ChainComplex.z_complex` |
| val | [`EulerCharacteristic`](../sig/MAGMA_MOD_CPX.md#val-eulercharacteristic) | `'a ChainComplex.field_complex -> int` |
| val | [`EulerCharacteristicZ`](../sig/MAGMA_MOD_CPX.md#val-eulercharacteristicz) | `ChainComplex.z_complex -> int` |
| val | [`Homology`](../sig/MAGMA_MOD_CPX.md#val-homology) | `'a ChainComplex.field_complex * int -> {boundaries : 'a VecSpace.t, cycles : 'a VecSpace.t, homology : 'a VecSpace.t, lift : 'a vector -> 'a vector, projection : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}}` |
| val | [`HomologyZ`](../sig/MAGMA_MOD_CPX.md#val-homologyz) | `ChainComplex.z_complex * int -> {freeRank : int, invariants : IntInf.int list}` |
| val | [`InducedMapOnHomology`](../sig/MAGMA_MOD_CPX.md#val-inducedmaponhomology) | `'a ChainComplex.field_chain_map * int -> {hom : {imageGensOpt : 'a vector list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : 'a vector list option, kind : MathMap.hom_kind, map : {applyOpt : 'a vector -> 'a vector option, codomainName : string, domainName : string, preimageOpt : ('a vector -> 'a vector option) option}}, matrix : 'a vector vector}` |
| val | [`InducedMapOnHomologyZ`](../sig/MAGMA_MOD_CPX.md#val-inducedmaponhomologyz) | `ChainComplex.z_chain_map * int -> {imageGensOpt : AbelianGroup.elt list option, isInjectiveOpt : bool option, isSurjectiveOpt : bool option, kernelGensOpt : AbelianGroup.elt list option, kind : MathMap.hom_kind, map : {applyOpt : AbelianGroup.elt -> AbelianGroup.elt option, codomainName : string, domainName : string, preimageOpt : (AbelianGroup.elt -> AbelianGroup.elt option) option}}` |
| val | [`IsExact`](../sig/MAGMA_MOD_CPX.md#val-isexact) | `'a ChainComplex.field_complex -> bool` |
| val | [`IsExactZ`](../sig/MAGMA_MOD_CPX.md#val-isexactz) | `ChainComplex.z_complex -> bool` |
| val | [`MapAt`](../sig/MAGMA_MOD_CPX.md#val-mapat) | `'a ChainComplex.field_chain_map * int -> 'a vector vector` |
| val | [`MapAtZ`](../sig/MAGMA_MOD_CPX.md#val-mapatz) | `ChainComplex.z_chain_map * int -> IntMat.t` |
| val | [`MappingCone`](../sig/MAGMA_MOD_CPX.md#val-mappingcone) | `'a ChainComplex.field_chain_map -> 'a ChainComplex.field_complex` |
| val | [`MappingConeZ`](../sig/MAGMA_MOD_CPX.md#val-mappingconez) | `ChainComplex.z_chain_map -> ChainComplex.z_complex` |
| val | [`Shift`](../sig/MAGMA_MOD_CPX.md#val-shift) | `'a ChainComplex.field_complex * int -> 'a ChainComplex.field_complex` |
| val | [`ShiftZ`](../sig/MAGMA_MOD_CPX.md#val-shiftz) | `ChainComplex.z_complex * int -> ChainComplex.z_complex` |
| val | [`TermRank`](../sig/MAGMA_MOD_CPX.md#val-termrank) | `'a ChainComplex.field_complex * int -> int` |
| val | [`TermRankZ`](../sig/MAGMA_MOD_CPX.md#val-termrankz) | `ChainComplex.z_complex * int -> int` |
| val | [`VerifyBoundary`](../sig/MAGMA_MOD_CPX.md#val-verifyboundary) | `{divF : 'a * 'a -> 'a, fromRational : Rational.t -> 'a, inv : 'a -> 'a, ring : {add : 'a * 'a -> 'a, characteristic : IntInf.int, compare : 'a * 'a -> order, equal : 'a * 'a -> bool, fromInt : IntInf.int -> 'a, invOpt : 'a -> 'a option, isCommutative : bool, isZero : 'a -> bool, mul : 'a * 'a -> 'a, name : string, neg : 'a -> 'a, one : 'a, sub : 'a * 'a -> 'a, toString : 'a -> string, zero : 'a}} -> {diffs : 'a vector vector list, low : int, ranks : int list} -> bool` |
| val | [`VerifyBoundaryZ`](../sig/MAGMA_MOD_CPX.md#val-verifyboundaryz) | `{diffs : IntMat.t list, low : int, ranks : int list} -> bool` |
| val | [`VerifyChainMap`](../sig/MAGMA_MOD_CPX.md#val-verifychainmap) | `'a ChainComplex.field_complex * 'a ChainComplex.field_complex * (int * 'a vector vector) list -> bool` |
| val | [`VerifyChainMapZ`](../sig/MAGMA_MOD_CPX.md#val-verifychainmapz) | `ChainComplex.z_complex * ChainComplex.z_complex * (int * IntMat.t) list -> bool` |

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_space\_mod.sml; do not edit.</sub>
