# signature MAGMA_MOD_CPX

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_MOD_CPX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_space\_mod\_sig.sml](../../../../../lib/compat/magma/discrete/magma_space_mod_sig.sml) |

## Synopsis

```sml
signature MAGMA_MOD_CPX
structure MagmaModCpx :> MAGMA_MOD_CPX where type z_complex = ChainComplex.z_complex and type 'a field_complex = 'a ChainComplex.field_complex and type z_chain_map = ChainComplex.z_chain_map and type 'a field_chain_map = 'a ChainComplex.field_chain_map
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaModCpx`](../str/MagmaModCpx.md) | Magma V2.30 typed Chain Complexes compatibility facade (`H62`). | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

Magma V2.30 Chain Complexes compatibility facade (`H62`).

**Equivalents** Magma V2.30 `H62` ([`Complex`](#val-complex), [`BoundaryMap`](#val-boundarymap), [`Homology`](#val-homology),
[`BettiNumber`](#val-bettinumber), [`IsExact`](#val-isexact), [`ChainMap`](#val-chainmap), [`InducedMapOnHomology`](#val-inducedmaponhomology), [`Shift`](#val-shift),
[`DirectSum`](#val-directsum), [`MappingCone`](#val-mappingcone)).

## Contents

[Complexes over \`Z\`](#complexes-over-z) &middot;
[Complexes over fields](#complexes-over-fields)

## Interface

<pre>
signature MAGMA_MOD_CPX =
sig
  type <a href="#type-z_complex">z_complex</a>
  type 'a <a href="#type-field_complex">field_complex</a>
  type <a href="#type-z_chain_map">z_chain_map</a>
  type 'a <a href="#type-field_chain_map">field_chain_map</a>
  val <a href="#val-verifyboundaryz">VerifyBoundaryZ</a> : {<a href="#fld-verifyboundaryz.low">low</a> : int, <a href="#fld-verifyboundaryz.ranks">ranks</a> : int list, <a href="#fld-verifyboundaryz.diffs">diffs</a> : IntMat.t list} -&gt; bool
  val <a href="#val-complexz">ComplexZ</a> : {<a href="#fld-complexz.low">low</a> : int, <a href="#fld-complexz.ranks">ranks</a> : int list, <a href="#fld-complexz.diffs">diffs</a> : IntMat.t list} -&gt; z_complex
  val <a href="#val-complexsparsez">ComplexSparseZ</a> : {<a href="#fld-complexsparsez.low">low</a> : int, <a href="#fld-complexsparsez.ranks">ranks</a> : int list, <a href="#fld-complexsparsez.diffs">diffs</a> : IntInf.int SparseExactCore.csr list} -&gt; z_complex
  val <a href="#val-degreesz">DegreesZ</a> : z_complex -&gt; int * int
  val <a href="#val-termrankz">TermRankZ</a> : z_complex * int -&gt; int
  val <a href="#val-boundarymapz">BoundaryMapZ</a> : z_complex * int -&gt; IntMat.t
  val <a href="#val-homologyz">HomologyZ</a> : z_complex * int -&gt; AbelianGroup.t
  val <a href="#val-bettinumberz">BettiNumberZ</a> : z_complex * int -&gt; int
  val <a href="#val-eulercharacteristicz">EulerCharacteristicZ</a> : z_complex -&gt; int
  val <a href="#val-isexactz">IsExactZ</a> : z_complex -&gt; bool
  val <a href="#val-verifychainmapz">VerifyChainMapZ</a> : z_complex * z_complex * (int * IntMat.t) list -&gt; bool
  val <a href="#val-chainmapz">ChainMapZ</a> : z_complex * z_complex * (int * IntMat.t) list -&gt; z_chain_map
  val <a href="#val-mapatz">MapAtZ</a> : z_chain_map * int -&gt; IntMat.t
  val <a href="#val-inducedmaponhomologyz">InducedMapOnHomologyZ</a> : z_chain_map * int -&gt; (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
  val <a href="#val-shiftz">ShiftZ</a> : z_complex * int -&gt; z_complex
  val <a href="#val-directsumz">DirectSumZ</a> : z_complex * z_complex -&gt; z_complex
  val <a href="#val-mappingconez">MappingConeZ</a> : z_chain_map -&gt; z_complex
  val <a href="#val-verifyboundary">VerifyBoundary</a> : 'a RingCtx.field_ctx -&gt; {<a href="#fld-verifyboundary.low">low</a> : int, <a href="#fld-verifyboundary.ranks">ranks</a> : int list, <a href="#fld-verifyboundary.diffs">diffs</a> : 'a MatCtx.mat list} -&gt; bool
  val <a href="#val-complex">Complex</a> : 'a RingCtx.field_ctx -&gt; {<a href="#fld-complex.low">low</a> : int, <a href="#fld-complex.ranks">ranks</a> : int list, <a href="#fld-complex.diffs">diffs</a> : 'a MatCtx.mat list} -&gt; 'a field_complex
  val <a href="#val-basefield">BaseField</a> : 'a field_complex -&gt; 'a RingCtx.field_ctx
  val <a href="#val-degrees">Degrees</a> : 'a field_complex -&gt; int * int
  val <a href="#val-termrank">TermRank</a> : 'a field_complex * int -&gt; int
  val <a href="#val-boundarymap">BoundaryMap</a> : 'a field_complex * int -&gt; 'a MatCtx.mat
  val <a href="#val-homology">Homology</a> : 'a field_complex * int -&gt; {
    <a href="#fld-homology.homology">homology</a> : 'a VecSpace.t,
    <a href="#fld-homology.cycles">cycles</a> : 'a VecSpace.t,
    <a href="#fld-homology.boundaries">boundaries</a> : 'a VecSpace.t,
    <a href="#fld-homology.projection">projection</a> : ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-homology.lift">lift</a> : 'a vector -&gt; 'a vector
  }
  val <a href="#val-bettinumber">BettiNumber</a> : 'a field_complex * int -&gt; int
  val <a href="#val-eulercharacteristic">EulerCharacteristic</a> : 'a field_complex -&gt; int
  val <a href="#val-isexact">IsExact</a> : 'a field_complex -&gt; bool
  val <a href="#val-verifychainmap">VerifyChainMap</a> : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -&gt; bool
  val <a href="#val-chainmap">ChainMap</a> : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -&gt; 'a field_chain_map
  val <a href="#val-mapat">MapAt</a> : 'a field_chain_map * int -&gt; 'a MatCtx.mat
  val <a href="#val-inducedmaponhomology">InducedMapOnHomology</a> : 'a field_chain_map * int -&gt; {
    <a href="#fld-inducedmaponhomology.matrix">matrix</a> : 'a MatCtx.mat,
    <a href="#fld-inducedmaponhomology.hom">hom</a> : ('a vector, 'a vector) MathMap.hom
  }
  val <a href="#val-shift">Shift</a> : 'a field_complex * int -&gt; 'a field_complex
  val <a href="#val-directsum">DirectSum</a> : 'a field_complex * 'a field_complex -&gt; 'a field_complex
  val <a href="#val-mappingcone">MappingCone</a> : 'a field_chain_map -&gt; 'a field_complex
end
</pre>

### <a name="type-z_complex"></a>`z_complex`

```sml
type z_complex
```

Bounded chain complex over `Z` ([`ChainComplex.z_complex`](../../../math/linalg/sig/CHAIN_COMPLEX.md#type-z_complex), refined via `where type`).

### <a name="type-field_complex"></a>`field_complex`

```sml
type 'a field_complex
```

Bounded chain complex over a field (`'a ChainComplex.field_complex`, refined via `where type`).

### <a name="type-z_chain_map"></a>`z_chain_map`

```sml
type z_chain_map
```

Chain map over `Z` ([`ChainComplex.z_chain_map`](../../../math/linalg/sig/CHAIN_COMPLEX.md#type-z_chain_map), refined via `where type`).

### <a name="type-field_chain_map"></a>`field_chain_map`

```sml
type 'a field_chain_map
```

Chain map over a field (`'a ChainComplex.field_chain_map`, refined via `where type`).

## Complexes over \`Z\`

### <a name="val-verifyboundaryz"></a>`VerifyBoundaryZ`

```sml
val VerifyBoundaryZ : {low : int, ranks : int list, diffs : IntMat.t list} -> bool
```

`VerifyBoundaryZ spec` checks dimensions and `d_{k+1} * d_k = 0` over `Z`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyboundaryz.low"></a>`low` | `int` |  |
| <a name="fld-verifyboundaryz.ranks"></a>`ranks` | `int list` |  |
| <a name="fld-verifyboundaryz.diffs"></a>`diffs` | `IntMat.t list` |  |

### <a name="val-complexz"></a>`ComplexZ`

```sml
val ComplexZ : {low : int, ranks : int list, diffs : IntMat.t list} -> z_complex
```

`ComplexZ spec` builds a validated bounded chain complex over `Z`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complexz.low"></a>`low` | `int` |  |
| <a name="fld-complexz.ranks"></a>`ranks` | `int list` |  |
| <a name="fld-complexz.diffs"></a>`diffs` | `IntMat.t list` |  |

### <a name="val-complexsparsez"></a>`ComplexSparseZ`

```sml
val ComplexSparseZ : {low : int, ranks : int list, diffs : IntInf.int SparseExactCore.csr list} -> z_complex
```

`ComplexSparseZ spec` builds a validated `Z`\-chain complex from sparse CSR differentials.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complexsparsez.low"></a>`low` | `int` |  |
| <a name="fld-complexsparsez.ranks"></a>`ranks` | `int list` |  |
| <a name="fld-complexsparsez.diffs"></a>`diffs` | `IntInf.int SparseExactCore.csr list` |  |

### <a name="val-degreesz"></a>`DegreesZ`

```sml
val DegreesZ : z_complex -> int * int
```

`DegreesZ c` returns `(low, high)` degree bounds of `c`.

### <a name="val-termrankz"></a>`TermRankZ`

```sml
val TermRankZ : z_complex * int -> int
```

`TermRankZ (c, k)` returns `rank(C_k)`.

### <a name="val-boundarymapz"></a>`BoundaryMapZ`

```sml
val BoundaryMapZ : z_complex * int -> IntMat.t
```

`BoundaryMapZ (c, k)` returns differential `d_k : C_k -> C_{k-1}`.

### <a name="val-homologyz"></a>`HomologyZ`

```sml
val HomologyZ : z_complex * int -> AbelianGroup.t
```

`HomologyZ (c, k)` computes `H_k(c; Z)` as an [`AbelianGroup.t`](../../../math/algebra/sig/ABELIAN_GROUP.md#type-t).

### <a name="val-bettinumberz"></a>`BettiNumberZ`

```sml
val BettiNumberZ : z_complex * int -> int
```

`BettiNumberZ (c, k)` returns the `k`\-th Betti number of `c`.

### <a name="val-eulercharacteristicz"></a>`EulerCharacteristicZ`

```sml
val EulerCharacteristicZ : z_complex -> int
```

`EulerCharacteristicZ c` returns `sum_k (-1)^k * rank(C_k)`.

### <a name="val-isexactz"></a>`IsExactZ`

```sml
val IsExactZ : z_complex -> bool
```

`IsExactZ c` tests whether `H_k(c; Z) = 0` in all degrees `k`.

### <a name="val-verifychainmapz"></a>`VerifyChainMapZ`

```sml
val VerifyChainMapZ : z_complex * z_complex * (int * IntMat.t) list -> bool
```

`VerifyChainMapZ (src, dst, maps)` verifies commutativity of candidate `Z`\-chain map `maps`.

### <a name="val-chainmapz"></a>`ChainMapZ`

```sml
val ChainMapZ : z_complex * z_complex * (int * IntMat.t) list -> z_chain_map
```

`ChainMapZ (src, dst, maps)` builds a validated `Z`\-chain map.

### <a name="val-mapatz"></a>`MapAtZ`

```sml
val MapAtZ : z_chain_map * int -> IntMat.t
```

`MapAtZ (f, k)` returns the degree-`k` component of `Z`\-chain map `f`.

### <a name="val-inducedmaponhomologyz"></a>`InducedMapOnHomologyZ`

```sml
val InducedMapOnHomologyZ : z_chain_map * int -> (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
```

`InducedMapOnHomologyZ (f, k)` computes `H_k(f) : H_k(A; Z) -> H_k(B; Z)`.

### <a name="val-shiftz"></a>`ShiftZ`

```sml
val ShiftZ : z_complex * int -> z_complex
```

`ShiftZ (c, s)` returns the shifted `Z`\-complex `c[s]`.

### <a name="val-directsumz"></a>`DirectSumZ`

```sml
val DirectSumZ : z_complex * z_complex -> z_complex
```

`DirectSumZ (c1, c2)` forms the degreewise direct sum `c1 (+) c2`.

### <a name="val-mappingconez"></a>`MappingConeZ`

```sml
val MappingConeZ : z_chain_map -> z_complex
```

`MappingConeZ f` builds the mapping cone complex `Cone(f)`.

## Complexes over fields

### <a name="val-verifyboundary"></a>`VerifyBoundary`

```sml
val VerifyBoundary : 'a RingCtx.field_ctx -> {low : int, ranks : int list, diffs : 'a MatCtx.mat list} -> bool
```

`VerifyBoundary ctx spec` checks dimensions and `d_{k+1} * d_k = 0` over field `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyboundary.low"></a>`low` | `int` |  |
| <a name="fld-verifyboundary.ranks"></a>`ranks` | `int list` |  |
| <a name="fld-verifyboundary.diffs"></a>`diffs` | `'a MatCtx.mat list` |  |

### <a name="val-complex"></a>`Complex`

```sml
val Complex : 'a RingCtx.field_ctx -> {low : int, ranks : int list, diffs : 'a MatCtx.mat list} -> 'a field_complex
```

`Complex ctx spec` builds a validated bounded chain complex over field `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-complex.low"></a>`low` | `int` |  |
| <a name="fld-complex.ranks"></a>`ranks` | `int list` |  |
| <a name="fld-complex.diffs"></a>`diffs` | `'a MatCtx.mat list` |  |

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : 'a field_complex -> 'a RingCtx.field_ctx
```

`BaseField c` returns the underlying [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx) of `c`.

### <a name="val-degrees"></a>`Degrees`

```sml
val Degrees : 'a field_complex -> int * int
```

`Degrees c` returns `(low, high)` degree bounds of `c`.

### <a name="val-termrank"></a>`TermRank`

```sml
val TermRank : 'a field_complex * int -> int
```

`TermRank (c, k)` returns `dim_K(C_k)`.

### <a name="val-boundarymap"></a>`BoundaryMap`

```sml
val BoundaryMap : 'a field_complex * int -> 'a MatCtx.mat
```

`BoundaryMap (c, k)` returns differential `d_k : C_k -> C_{k-1}`.

### <a name="val-homology"></a>`Homology`

```sml
val Homology : 'a field_complex * int -> {
  homology : 'a VecSpace.t,
  cycles : 'a VecSpace.t,
  boundaries : 'a VecSpace.t,
  projection : ('a vector, 'a vector) MathMap.hom,
  lift : 'a vector -> 'a vector
}
```

`Homology (c, k)` computes `H_k(c; K)` with cycles, boundaries, projection, and lift.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-homology.homology"></a>`homology` | `'a VecSpace.t` |  |
| <a name="fld-homology.cycles"></a>`cycles` | `'a VecSpace.t` |  |
| <a name="fld-homology.boundaries"></a>`boundaries` | `'a VecSpace.t` |  |
| <a name="fld-homology.projection"></a>`projection` | `('a vector, 'a vector) MathMap.hom` |  |
| <a name="fld-homology.lift"></a>`lift` | `'a vector -> 'a vector` |  |

### <a name="val-bettinumber"></a>`BettiNumber`

```sml
val BettiNumber : 'a field_complex * int -> int
```

`BettiNumber (c, k)` returns `dim_K H_k(c; K)`.

### <a name="val-eulercharacteristic"></a>`EulerCharacteristic`

```sml
val EulerCharacteristic : 'a field_complex -> int
```

`EulerCharacteristic c` returns `sum_k (-1)^k * dim_K(C_k)`.

### <a name="val-isexact"></a>`IsExact`

```sml
val IsExact : 'a field_complex -> bool
```

`IsExact c` returns `true` iff `H_k(c; K) = 0` for every degree `k`.

### <a name="val-verifychainmap"></a>`VerifyChainMap`

```sml
val VerifyChainMap : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -> bool
```

`VerifyChainMap (src, dst, maps)` checks commutativity of candidate field chain map `maps`.

### <a name="val-chainmap"></a>`ChainMap`

```sml
val ChainMap : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -> 'a field_chain_map
```

`ChainMap (src, dst, maps)` builds a validated field chain map.

### <a name="val-mapat"></a>`MapAt`

```sml
val MapAt : 'a field_chain_map * int -> 'a MatCtx.mat
```

`MapAt (f, k)` returns the degree-`k` component of chain map `f`.

### <a name="val-inducedmaponhomology"></a>`InducedMapOnHomology`

```sml
val InducedMapOnHomology : 'a field_chain_map * int -> {
  matrix : 'a MatCtx.mat,
  hom : ('a vector, 'a vector) MathMap.hom
}
```

`InducedMapOnHomology (f, k)` computes `H_k(f)` as a matrix and [`MathMap.hom`](../../../math/algebra/sig/MATH_MAP.md#type-hom).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inducedmaponhomology.matrix"></a>`matrix` | `'a MatCtx.mat` |  |
| <a name="fld-inducedmaponhomology.hom"></a>`hom` | `('a vector, 'a vector) MathMap.hom` |  |

### <a name="val-shift"></a>`Shift`

```sml
val Shift : 'a field_complex * int -> 'a field_complex
```

`Shift (c, s)` returns the shifted field complex `c[s]`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : 'a field_complex * 'a field_complex -> 'a field_complex
```

`DirectSum (c1, c2)` forms the degreewise direct sum `c1 (+) c2`.

### <a name="val-mappingcone"></a>`MappingCone`

```sml
val MappingCone : 'a field_chain_map -> 'a field_complex
```

`MappingCone f` builds the mapping cone complex `Cone(f)`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_space\_mod\_sig.sml; do not edit.</sub>
