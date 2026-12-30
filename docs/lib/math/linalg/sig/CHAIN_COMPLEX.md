# signature CHAIN_COMPLEX

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **CHAIN_COMPLEX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/chain\_complex\_sig.sml](../../../../../lib/math/linalg/chain_complex_sig.sml) |

## Synopsis

```sml
signature CHAIN_COMPLEX
structure ChainComplex :> CHAIN_COMPLEX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`ChainComplex`](../str/ChainComplex.md) | Bounded graded chain complexes over `Z` ([`IntMat`](../str/IntMat.md) / `SparseExactCore`) and over arbitrary exact fields `'a RingCtx.field_ctx` ([`MatCtx`](../str/MatCtx.md)), following Rune's row-vector action convention (`d_{k+1} * d_k = 0`) and Magma V2.30 Chapter `H62`. | [lib/math/linalg/chain\_complex.sml](../../../../../lib/math/linalg/chain_complex.sml) |

Bounded graded chain complexes `... -> C_{k+1} --d_{k+1}--> C_k --d_k--> C_{k-1} -> ...`
over `Z` ([`IntMat`](../str/IntMat.md) / [`SparseExactCore`](../../../sparse-exact/str/SparseExactCore.md)) and over arbitrary exact fields
`'a RingCtx.field_ctx` ([`MatCtx`](../str/MatCtx.md)), following Magma V2.30 Chapter `H62`.

Follows Rune's global row-vector action convention: each differential `d_k`
is a `rank(C_k)`\-by-`rank(C_{k-1})` matrix acting on the right (`v |-> v * d_k`),
so the boundary condition `d_k o d_{k+1} = 0` is `d_{k+1} * d_k = 0`, and a
chain map `f : A -> B` satisfies `d^A_k * f_{k-1} = f_k * d^B_k`.

**Equivalents** Magma V2.30 `H62` (`Complex`, `BoundaryMap`, `Homology`,
`BettiNumber`, `IsExact`, `ChainMap`, `InducedMapOnHomology`, `Shift`,
`DirectSum`, `MappingCone`).

## Contents

[Types](#types) &middot;
[Construction and boundary verification over Z](#construction-and-boundary-verification-over-z) &middot;
[Homology, Betti numbers, Euler characteristic, and exactness over Z](#homology-betti-numbers-euler-characteristic-and-exactness-over-z) &middot;
[Chain maps, shift, direct sum, and mapping cone over Z](#chain-maps-shift-direct-sum-and-mapping-cone-over-z) &middot;
[Construction, homology, chain maps, and cones over arbitrary fields](#construction-homology-chain-maps-and-cones-over-arbitrary-fields)

## Interface

<pre>
signature CHAIN_COMPLEX =
sig
  type <a href="#type-z_complex">z_complex</a>
  type 'a <a href="#type-field_complex">field_complex</a>
  type <a href="#type-z_chain_map">z_chain_map</a>
  type 'a <a href="#type-field_chain_map">field_chain_map</a>
  val <a href="#val-verifyboundaryz">verifyBoundaryZ</a> : {<a href="#fld-verifyboundaryz.low">low</a> : int, <a href="#fld-verifyboundaryz.ranks">ranks</a> : int list, <a href="#fld-verifyboundaryz.diffs">diffs</a> : IntMat.t list} -&gt; bool
  val <a href="#val-fromintmats">fromIntMats</a> : {<a href="#fld-fromintmats.low">low</a> : int, <a href="#fld-fromintmats.ranks">ranks</a> : int list, <a href="#fld-fromintmats.diffs">diffs</a> : IntMat.t list} -&gt; z_complex
  val <a href="#val-fromsparsez">fromSparseZ</a> : {<a href="#fld-fromsparsez.low">low</a> : int, <a href="#fld-fromsparsez.ranks">ranks</a> : int list, <a href="#fld-fromsparsez.diffs">diffs</a> : IntInf.int SparseExactCore.csr list} -&gt; z_complex
  val <a href="#val-degreesz">degreesZ</a> : z_complex -&gt; int * int
  val <a href="#val-rankz">rankZ</a> : z_complex * int -&gt; int
  val <a href="#val-differentialz">differentialZ</a> : z_complex * int -&gt; IntMat.t
  val <a href="#val-homologyz">homologyZ</a> : z_complex * int -&gt; AbelianGroup.t
  val <a href="#val-bettinumberz">bettiNumberZ</a> : z_complex * int -&gt; int
  val <a href="#val-eulercharacteristicz">eulerCharacteristicZ</a> : z_complex -&gt; int
  val <a href="#val-isexactz">isExactZ</a> : z_complex -&gt; bool
  val <a href="#val-verifychainmapz">verifyChainMapZ</a> : z_complex * z_complex * (int * IntMat.t) list -&gt; bool
  val <a href="#val-chainmapz">chainMapZ</a> : z_complex * z_complex * (int * IntMat.t) list -&gt; z_chain_map
  val <a href="#val-mapatz">mapAtZ</a> : z_chain_map * int -&gt; IntMat.t
  val <a href="#val-inducedhomologyz">inducedHomologyZ</a> : z_chain_map * int -&gt; (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
  val <a href="#val-shiftz">shiftZ</a> : z_complex * int -&gt; z_complex
  val <a href="#val-directsumz">directSumZ</a> : z_complex * z_complex -&gt; z_complex
  val <a href="#val-mappingconez">mappingConeZ</a> : z_chain_map -&gt; z_complex
  val <a href="#val-verifyboundaryfield">verifyBoundaryField</a> : 'a RingCtx.field_ctx -&gt; {<a href="#fld-verifyboundaryfield.low">low</a> : int, <a href="#fld-verifyboundaryfield.ranks">ranks</a> : int list, <a href="#fld-verifyboundaryfield.diffs">diffs</a> : 'a MatCtx.mat list} -&gt; bool
  val <a href="#val-fromfieldmats">fromFieldMats</a> : 'a RingCtx.field_ctx -&gt; {<a href="#fld-fromfieldmats.low">low</a> : int, <a href="#fld-fromfieldmats.ranks">ranks</a> : int list, <a href="#fld-fromfieldmats.diffs">diffs</a> : 'a MatCtx.mat list} -&gt; 'a field_complex
  val <a href="#val-fieldof">fieldOf</a> : 'a field_complex -&gt; 'a RingCtx.field_ctx
  val <a href="#val-degreesfield">degreesField</a> : 'a field_complex -&gt; int * int
  val <a href="#val-rankfield">rankField</a> : 'a field_complex * int -&gt; int
  val <a href="#val-differentialfield">differentialField</a> : 'a field_complex * int -&gt; 'a MatCtx.mat
  val <a href="#val-homologyfield">homologyField</a> : 'a field_complex * int -&gt; {
    <a href="#fld-homologyfield.homology">homology</a> : 'a VecSpace.t,
    <a href="#fld-homologyfield.cycles">cycles</a> : 'a VecSpace.t,
    <a href="#fld-homologyfield.boundaries">boundaries</a> : 'a VecSpace.t,
    <a href="#fld-homologyfield.projection">projection</a> : ('a vector, 'a vector) MathMap.hom,
    <a href="#fld-homologyfield.lift">lift</a> : 'a vector -&gt; 'a vector
  }
  val <a href="#val-bettinumberfield">bettiNumberField</a> : 'a field_complex * int -&gt; int
  val <a href="#val-eulercharacteristicfield">eulerCharacteristicField</a> : 'a field_complex -&gt; int
  val <a href="#val-isexactfield">isExactField</a> : 'a field_complex -&gt; bool
  val <a href="#val-verifychainmapfield">verifyChainMapField</a> : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -&gt; bool
  val <a href="#val-chainmapfield">chainMapField</a> : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -&gt; 'a field_chain_map
  val <a href="#val-mapatfield">mapAtField</a> : 'a field_chain_map * int -&gt; 'a MatCtx.mat
  val <a href="#val-inducedhomologyfield">inducedHomologyField</a> : 'a field_chain_map * int -&gt; {
    <a href="#fld-inducedhomologyfield.matrix">matrix</a> : 'a MatCtx.mat,
    <a href="#fld-inducedhomologyfield.hom">hom</a> : ('a vector, 'a vector) MathMap.hom
  }
  val <a href="#val-shiftfield">shiftField</a> : 'a field_complex * int -&gt; 'a field_complex
  val <a href="#val-directsumfield">directSumField</a> : 'a field_complex * 'a field_complex -&gt; 'a field_complex
  val <a href="#val-mappingconefield">mappingConeField</a> : 'a field_chain_map -&gt; 'a field_complex
end
</pre>

## Types

### <a name="type-z_complex"></a>`z_complex`

```sml
type z_complex
```

Bounded chain complex of finitely generated free `Z`\-modules.

### <a name="type-field_complex"></a>`field_complex`

```sml
type 'a field_complex
```

Bounded chain complex of finite-dimensional vector spaces over `'a RingCtx.field_ctx`.

### <a name="type-z_chain_map"></a>`z_chain_map`

```sml
type z_chain_map
```

Chain map `f : A -> B` between bounded `Z`\-chain complexes (`d^A_k * f_{k-1} = f_k * d^B_k`).

### <a name="type-field_chain_map"></a>`field_chain_map`

```sml
type 'a field_chain_map
```

Chain map `f : A -> B` between bounded field chain complexes (`d^A_k * f_{k-1} = f_k * d^B_k`).

## Construction and boundary verification over Z

### <a name="val-verifyboundaryz"></a>`verifyBoundaryZ`

```sml
val verifyBoundaryZ : {low : int, ranks : int list, diffs : IntMat.t list} -> bool
```

`verifyBoundaryZ {low, ranks, diffs}` checks dimensions and `d_{k+1} * d_k = 0` for ascending `diffs = [d_{low+1}, ..., d_{high}]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyboundaryz.low"></a>`low` | `int` |  |
| <a name="fld-verifyboundaryz.ranks"></a>`ranks` | `int list` |  |
| <a name="fld-verifyboundaryz.diffs"></a>`diffs` | `IntMat.t list` |  |

### <a name="val-fromintmats"></a>`fromIntMats`

```sml
val fromIntMats : {low : int, ranks : int list, diffs : IntMat.t list} -> z_complex
```

`fromIntMats {low, ranks, diffs}` builds a validated `Z`\-complex with degrees `[low, low + length ranks - 1]` and ascending `diffs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if dimensions fail or `d_{k+1} * d_k <> 0`.

**Equivalents** Magma V2.30 `Complex`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromintmats.low"></a>`low` | `int` |  |
| <a name="fld-fromintmats.ranks"></a>`ranks` | `int list` |  |
| <a name="fld-fromintmats.diffs"></a>`diffs` | `IntMat.t list` |  |

### <a name="val-fromsparsez"></a>`fromSparseZ`

```sml
val fromSparseZ : {low : int, ranks : int list, diffs : IntInf.int SparseExactCore.csr list} -> z_complex
```

`fromSparseZ {low, ranks, diffs}` builds a validated `Z`\-complex from sparse integer CSR differentials `diffs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if dimensions fail or `d_{k+1} * d_k <> 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromsparsez.low"></a>`low` | `int` |  |
| <a name="fld-fromsparsez.ranks"></a>`ranks` | `int list` |  |
| <a name="fld-fromsparsez.diffs"></a>`diffs` | `IntInf.int SparseExactCore.csr list` |  |

### <a name="val-degreesz"></a>`degreesZ`

```sml
val degreesZ : z_complex -> int * int
```

`degreesZ c` returns `(low, high)` degree bounds of `c` (`(0, ~1)` for the empty complex).

### <a name="val-rankz"></a>`rankZ`

```sml
val rankZ : z_complex * int -> int
```

`rankZ (c, k)` returns `rank(C_k)` (`0` outside `degreesZ c`).

### <a name="val-differentialz"></a>`differentialZ`

```sml
val differentialZ : z_complex * int -> IntMat.t
```

`differentialZ (c, k)` returns `d_k : C_k -> C_{k-1}` as an [`IntMat.t`](../sig/INT_MAT.md#type-t).

**Equivalents** Magma V2.30 `BoundaryMap`.

## Homology, Betti numbers, Euler characteristic, and exactness over Z

### <a name="val-homologyz"></a>`homologyZ`

```sml
val homologyZ : z_complex * int -> AbelianGroup.t
```

`homologyZ (c, k)` computes `H_k(c; Z) = ker(d_k) / im(d_{k+1})` as a canonical [`AbelianGroup.t`](../../algebra/sig/ABELIAN_GROUP.md#type-t).

**Equivalents** Magma V2.30 `Homology`.

### <a name="val-bettinumberz"></a>`bettiNumberZ`

```sml
val bettiNumberZ : z_complex * int -> int
```

`bettiNumberZ (c, k)` returns the `k`\-th Betti number (free rank of `H_k(c; Z)`).

### <a name="val-eulercharacteristicz"></a>`eulerCharacteristicZ`

```sml
val eulerCharacteristicZ : z_complex -> int
```

`eulerCharacteristicZ c` returns `sum_k (-1)^k * rank(C_k)`.

### <a name="val-isexactz"></a>`isExactZ`

```sml
val isExactZ : z_complex -> bool
```

`isExactZ c` returns `true` iff `H_k(c; Z) = 0` (zero free rank and no torsion) for every degree `k`.

**Equivalents** Magma V2.30 `IsExact`.

## Chain maps, shift, direct sum, and mapping cone over Z

### <a name="val-verifychainmapz"></a>`verifyChainMapZ`

```sml
val verifyChainMapZ : z_complex * z_complex * (int * IntMat.t) list -> bool
```

`verifyChainMapZ (src, dst, maps)` checks that degree-indexed `maps` satisfy `d^src_k * f_{k-1} = f_k * d^dst_k`.

### <a name="val-chainmapz"></a>`chainMapZ`

```sml
val chainMapZ : z_complex * z_complex * (int * IntMat.t) list -> z_chain_map
```

`chainMapZ (src, dst, maps)` constructs a validated `Z`\-chain map from degree-indexed matrices `maps` (omitted degrees default to zero).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `maps` fail commutativity.

**Equivalents** Magma V2.30 `ChainMap`.

### <a name="val-mapatz"></a>`mapAtZ`

```sml
val mapAtZ : z_chain_map * int -> IntMat.t
```

`mapAtZ (f, k)` returns the degree-`k` component matrix `f_k : A_k -> B_k`.

### <a name="val-inducedhomologyz"></a>`inducedHomologyZ`

```sml
val inducedHomologyZ : z_chain_map * int -> (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom
```

`inducedHomologyZ (f, k)` computes the induced homomorphism `H_k(f) : H_k(A; Z) -> H_k(B; Z)`.

**Equivalents** Magma V2.30 `InducedMapOnHomology`.

### <a name="val-shiftz"></a>`shiftZ`

```sml
val shiftZ : z_complex * int -> z_complex
```

`shiftZ (c, s)` shifts `c` by `s`: `(C[s])_k = C_{k - s}` with differential `(-1)^s * d_{k - s}`.

**Equivalents** Magma V2.30 `Shift`.

### <a name="val-directsumz"></a>`directSumZ`

```sml
val directSumZ : z_complex * z_complex -> z_complex
```

`directSumZ (c1, c2)` forms the degreewise direct sum `c1 (+) c2`.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-mappingconez"></a>`mappingConeZ`

```sml
val mappingConeZ : z_chain_map -> z_complex
```

`mappingConeZ f` constructs `Cone(f)` with `Cone(f)_k = A_{k-1} (+) B_k` and `d_k = [[-d^A_{k-1}, f_{k-1}], [0, d^B_k]]`.

**Equivalents** Magma V2.30 `MappingCone`.

## Construction, homology, chain maps, and cones over arbitrary fields

### <a name="val-verifyboundaryfield"></a>`verifyBoundaryField`

```sml
val verifyBoundaryField : 'a RingCtx.field_ctx -> {low : int, ranks : int list, diffs : 'a MatCtx.mat list} -> bool
```

`verifyBoundaryField ctx {low, ranks, diffs}` checks dimensions and `d_{k+1} * d_k = 0` over field `ctx`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyboundaryfield.low"></a>`low` | `int` |  |
| <a name="fld-verifyboundaryfield.ranks"></a>`ranks` | `int list` |  |
| <a name="fld-verifyboundaryfield.diffs"></a>`diffs` | `'a MatCtx.mat list` |  |

### <a name="val-fromfieldmats"></a>`fromFieldMats`

```sml
val fromFieldMats : 'a RingCtx.field_ctx -> {low : int, ranks : int list, diffs : 'a MatCtx.mat list} -> 'a field_complex
```

`fromFieldMats ctx {low, ranks, diffs}` builds a validated chain complex over field `ctx` with ascending `diffs`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if dimensions fail or `d_{k+1} * d_k <> 0`.

**Equivalents** Magma V2.30 `Complex`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromfieldmats.low"></a>`low` | `int` |  |
| <a name="fld-fromfieldmats.ranks"></a>`ranks` | `int list` |  |
| <a name="fld-fromfieldmats.diffs"></a>`diffs` | `'a MatCtx.mat list` |  |

### <a name="val-fieldof"></a>`fieldOf`

```sml
val fieldOf : 'a field_complex -> 'a RingCtx.field_ctx
```

`fieldOf c` returns the underlying [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `c`.

### <a name="val-degreesfield"></a>`degreesField`

```sml
val degreesField : 'a field_complex -> int * int
```

`degreesField c` returns `(low, high)` degree bounds of `c`.

### <a name="val-rankfield"></a>`rankField`

```sml
val rankField : 'a field_complex * int -> int
```

`rankField (c, k)` returns `dim_K(C_k)` (`0` outside `degreesField c`).

### <a name="val-differentialfield"></a>`differentialField`

```sml
val differentialField : 'a field_complex * int -> 'a MatCtx.mat
```

`differentialField (c, k)` returns `d_k : C_k -> C_{k-1}` as an `'a MatCtx.mat`.

**Equivalents** Magma V2.30 `BoundaryMap`.

### <a name="val-homologyfield"></a>`homologyField`

```sml
val homologyField : 'a field_complex * int -> {
  homology : 'a VecSpace.t,
  cycles : 'a VecSpace.t,
  boundaries : 'a VecSpace.t,
  projection : ('a vector, 'a vector) MathMap.hom,
  lift : 'a vector -> 'a vector
}
```

`homologyField (c, k)` computes `H_k(c; K) = ker(d_k) / im(d_{k+1})` as a [`VecSpace.t`](../sig/VEC_SPACE.md#type-t) with quotient projection.

**Equivalents** Magma V2.30 `Homology`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-homologyfield.homology"></a>`homology` | `'a VecSpace.t` |  |
| <a name="fld-homologyfield.cycles"></a>`cycles` | `'a VecSpace.t` |  |
| <a name="fld-homologyfield.boundaries"></a>`boundaries` | `'a VecSpace.t` |  |
| <a name="fld-homologyfield.projection"></a>`projection` | `('a vector, 'a vector) MathMap.hom` |  |
| <a name="fld-homologyfield.lift"></a>`lift` | `'a vector -> 'a vector` |  |

### <a name="val-bettinumberfield"></a>`bettiNumberField`

```sml
val bettiNumberField : 'a field_complex * int -> int
```

`bettiNumberField (c, k)` returns `dim_K H_k(c; K)`.

### <a name="val-eulercharacteristicfield"></a>`eulerCharacteristicField`

```sml
val eulerCharacteristicField : 'a field_complex -> int
```

`eulerCharacteristicField c` returns `sum_k (-1)^k * dim_K(C_k)`.

### <a name="val-isexactfield"></a>`isExactField`

```sml
val isExactField : 'a field_complex -> bool
```

`isExactField c` returns `true` iff `dim_K H_k(c; K) = 0` for all `k`.

**Equivalents** Magma V2.30 `IsExact`.

### <a name="val-verifychainmapfield"></a>`verifyChainMapField`

```sml
val verifyChainMapField : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -> bool
```

`verifyChainMapField (src, dst, maps)` checks that degree-indexed `maps` satisfy `d^src_k * f_{k-1} = f_k * d^dst_k`.

### <a name="val-chainmapfield"></a>`chainMapField`

```sml
val chainMapField : 'a field_complex * 'a field_complex * (int * 'a MatCtx.mat) list -> 'a field_chain_map
```

`chainMapField (src, dst, maps)` builds a validated field chain map from degree-indexed matrices `maps`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `RingMismatch` if invalid.

**Equivalents** Magma V2.30 `ChainMap`.

### <a name="val-mapatfield"></a>`mapAtField`

```sml
val mapAtField : 'a field_chain_map * int -> 'a MatCtx.mat
```

`mapAtField (f, k)` returns the degree-`k` component matrix `f_k : A_k -> B_k`.

### <a name="val-inducedhomologyfield"></a>`inducedHomologyField`

```sml
val inducedHomologyField : 'a field_chain_map * int -> {
  matrix : 'a MatCtx.mat,
  hom : ('a vector, 'a vector) MathMap.hom
}
```

`inducedHomologyField (f, k)` computes the induced linear map `H_k(f) : H_k(A; K) -> H_k(B; K)` and its matrix.

**Equivalents** Magma V2.30 `InducedMapOnHomology`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-inducedhomologyfield.matrix"></a>`matrix` | `'a MatCtx.mat` |  |
| <a name="fld-inducedhomologyfield.hom"></a>`hom` | `('a vector, 'a vector) MathMap.hom` |  |

### <a name="val-shiftfield"></a>`shiftField`

```sml
val shiftField : 'a field_complex * int -> 'a field_complex
```

`shiftField (c, s)` shifts `c` by `s`: `(C[s])_k = C_{k - s}` with differential `(-1)^s * d_{k - s}`.

**Equivalents** Magma V2.30 `Shift`.

### <a name="val-directsumfield"></a>`directSumField`

```sml
val directSumField : 'a field_complex * 'a field_complex -> 'a field_complex
```

`directSumField (c1, c2)` forms the degreewise direct sum `c1 (+) c2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `RingMismatch` if fields differ.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-mappingconefield"></a>`mappingConeField`

```sml
val mappingConeField : 'a field_chain_map -> 'a field_complex
```

`mappingConeField f` constructs `Cone(f)` with `Cone(f)_k = A_{k-1} (+) B_k` and `d_k = [[-d^A_{k-1}, f_{k-1}], [0, d^B_k]]`.

**Equivalents** Magma V2.30 `MappingCone`.

---

<sub>Generated by runedoc from lib/math/linalg/chain\_complex\_sig.sml; do not edit.</sub>
