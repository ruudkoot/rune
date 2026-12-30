# signature MAGMA_TEN_SPC

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_TEN_SPC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_space\_mod\_sig.sml](../../../../../lib/compat/magma/discrete/magma_space_mod_sig.sml) |

## Synopsis

```sml
signature MAGMA_TEN_SPC
structure MagmaTenSpc :> MAGMA_TEN_SPC where type 'a tensor = 'a Multilinear.tensor
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaTenSpc`](../str/MagmaTenSpc.md) | Magma V2.30 typed Multilinear Algebra compatibility facade (`H63`). | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

Magma V2.30 Multilinear Algebra and Tensor Spaces compatibility facade (`H63`).

**Equivalents** Magma V2.30 `H63` ([`Tensor`](#val-tensor), [`Valence`](#val-valence), [`Frame`](#val-frame),
[`SystemOfForms`](#val-systemofforms), [`Slice`](#val-slice), [`Radical`](#val-radical), [`IsNondegenerate`](#val-isnondegenerate), [`IsAlternating`](#val-isalternating),
[`IsSymmetric`](#val-issymmetric), [`DerivationAlgebra`](#val-derivationalgebra), [`Centroid`](#val-centroid), [`LeftNucleus`](#val-leftnucleus),
[`MidNucleus`](#val-midnucleus), [`RightNucleus`](#val-rightnucleus), [`AdjointAlgebra`](#val-adjointalgebra), `Homotopism`, `Isotopism`,
[`DirectSum`](#val-directsum), [`OrthogonalDecomposition`](#val-orthogonaldecomposition), [`CentralDecomposition`](#val-centraldecomposition)).

## Interface

<pre>
signature MAGMA_TEN_SPC =
sig
  type 'a <a href="#type-tensor">tensor</a>
  type 'a <a href="#type-op_algebra">op_algebra</a> = 'a Multilinear.op_algebra
  type 'a <a href="#type-pair_algebra">pair_algebra</a> = 'a Multilinear.pair_algebra
  type 'a <a href="#type-adjoint_algebra">adjoint_algebra</a> = 'a Multilinear.adjoint_algebra
  type 'a <a href="#type-decomp_result">decomp_result</a> = 'a Multilinear.decomp_result
  type 'a <a href="#type-orth_decomp_result">orth_decomp_result</a> = 'a Multilinear.orth_decomp_result
  val <a href="#val-tensor">Tensor</a> : 'a RingCtx.field_ctx * {<a href="#fld-tensor.domains">domains</a> : int list, <a href="#fld-tensor.codomain">codomain</a> : int, <a href="#fld-tensor.coeffs">coeffs</a> : 'a vector} -&gt; 'a tensor
  val <a href="#val-tensorfromtabulate">TensorFromTabulate</a> : 'a RingCtx.field_ctx * int list * int * (int list -&gt; 'a vector) -&gt; 'a tensor
  val <a href="#val-tensorfromforms">TensorFromForms</a> : 'a RingCtx.field_ctx * 'a MatCtx.mat list -&gt; 'a tensor
  val <a href="#val-tensorfromalgebra">TensorFromAlgebra</a> : 'a RingCtx.field_ctx * int * (int * int -&gt; 'a vector) -&gt; 'a tensor
  val <a href="#val-basefield">BaseField</a> : 'a tensor -&gt; 'a RingCtx.field_ctx
  val <a href="#val-valence">Valence</a> : 'a tensor -&gt; int
  val <a href="#val-codomaindimension">CodomainDimension</a> : 'a tensor -&gt; int
  val <a href="#val-domaindimensions">DomainDimensions</a> : 'a tensor -&gt; int vector
  val <a href="#val-frame">Frame</a> : 'a tensor -&gt; 'a VecSpace.t vector
  val <a href="#val-structureconstants">StructureConstants</a> : 'a tensor -&gt; 'a vector
  val <a href="#val-equal">Equal</a> : 'a tensor * 'a tensor -&gt; bool
  val <a href="#val-eval">Eval</a> : 'a tensor * 'a vector list -&gt; 'a vector
  val <a href="#val-systemofforms">SystemOfForms</a> : 'a tensor -&gt; 'a MatCtx.mat list
  val <a href="#val-slice">Slice</a> : 'a tensor * int * int -&gt; 'a tensor
  val <a href="#val-contraction">Contraction</a> : 'a tensor * int * 'a vector -&gt; 'a tensor
  val <a href="#val-directsum">DirectSum</a> : 'a tensor list -&gt; 'a tensor
  val <a href="#val-applyisotopism">ApplyIsotopism</a> : 'a tensor * 'a MatCtx.mat vector -&gt; 'a tensor
  val <a href="#val-radical">Radical</a> : 'a tensor * int -&gt; 'a VecSpace.t
  val <a href="#val-radicals">Radicals</a> : 'a tensor -&gt; 'a VecSpace.t list
  val <a href="#val-image">Image</a> : 'a tensor -&gt; 'a VecSpace.t
  val <a href="#val-isnondegenerate">IsNondegenerate</a> : 'a tensor -&gt; bool
  val <a href="#val-isalternating">IsAlternating</a> : 'a tensor -&gt; bool
  val <a href="#val-issymmetric">IsSymmetric</a> : 'a tensor -&gt; bool
  val <a href="#val-derivationalgebra">DerivationAlgebra</a> : 'a tensor -&gt; 'a op_algebra
  val <a href="#val-algebraderivations">AlgebraDerivations</a> : 'a tensor -&gt; 'a MatCtx.mat list
  val <a href="#val-centroid">Centroid</a> : 'a tensor -&gt; 'a op_algebra
  val <a href="#val-leftnucleus">LeftNucleus</a> : 'a tensor -&gt; 'a pair_algebra
  val <a href="#val-midnucleus">MidNucleus</a> : 'a tensor -&gt; 'a pair_algebra
  val <a href="#val-rightnucleus">RightNucleus</a> : 'a tensor -&gt; 'a pair_algebra
  val <a href="#val-adjointalgebra">AdjointAlgebra</a> : 'a tensor -&gt; 'a adjoint_algebra
  val <a href="#val-ishomotopism">IsHomotopism</a> : 'a tensor * 'a tensor * 'a MatCtx.mat vector -&gt; bool
  val <a href="#val-isisotopism">IsIsotopism</a> : 'a tensor * 'a tensor * 'a MatCtx.mat vector -&gt; bool
  val <a href="#val-centraldecomposition">CentralDecomposition</a> : ('a PolyCtx.poly -&gt; ('a PolyCtx.poly * int) list) -&gt; 'a tensor -&gt; 'a decomp_result
  val <a href="#val-centraldecompositionrat">CentralDecompositionRat</a> : Rational.t tensor -&gt; Rational.t decomp_result
  val <a href="#val-centraldecompositionfinite">CentralDecompositionFinite</a> : 'a RingCtx.finite_field_ctx -&gt; 'a tensor -&gt; 'a decomp_result
  val <a href="#val-orthogonaldecomposition">OrthogonalDecomposition</a> : ('a PolyCtx.poly -&gt; ('a PolyCtx.poly * int) list) -&gt; 'a tensor -&gt; 'a orth_decomp_result
  val <a href="#val-orthogonaldecompositionrat">OrthogonalDecompositionRat</a> : Rational.t tensor -&gt; Rational.t orth_decomp_result
  val <a href="#val-orthogonaldecompositionfinite">OrthogonalDecompositionFinite</a> : 'a RingCtx.finite_field_ctx -&gt; 'a tensor -&gt; 'a orth_decomp_result
end
</pre>

### <a name="type-tensor"></a>`tensor`

```sml
type 'a tensor
```

Multilinear tensor handle (`'a Multilinear.tensor`, refined via `where type`).

### <a name="type-op_algebra"></a>`op_algebra`

```sml
type 'a op_algebra = 'a Multilinear.op_algebra
```

Operator algebra basis (`'a Multilinear.op_algebra`).

### <a name="type-pair_algebra"></a>`pair_algebra`

```sml
type 'a pair_algebra = 'a Multilinear.pair_algebra
```

Pair operator algebra for nuclei (`'a Multilinear.pair_algebra`).

### <a name="type-adjoint_algebra"></a>`adjoint_algebra`

```sml
type 'a adjoint_algebra = 'a Multilinear.adjoint_algebra
```

Adjoint algebra descriptor (`'a Multilinear.adjoint_algebra`).

### <a name="type-decomp_result"></a>`decomp_result`

```sml
type 'a decomp_result = 'a Multilinear.decomp_result
```

Central direct-sum decomposition (`'a Multilinear.decomp_result`).

### <a name="type-orth_decomp_result"></a>`orth_decomp_result`

```sml
type 'a orth_decomp_result = 'a Multilinear.orth_decomp_result
```

Orthogonal domain decomposition (`'a Multilinear.orth_decomp_result`).

### <a name="val-tensor"></a>`Tensor`

```sml
val Tensor : 'a RingCtx.field_ctx * {domains : int list, codomain : int, coeffs : 'a vector} -> 'a tensor
```

`Tensor (ctx, spec)` builds a multilinear map from structure constants `spec`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tensor.domains"></a>`domains` | `int list` |  |
| <a name="fld-tensor.codomain"></a>`codomain` | `int` |  |
| <a name="fld-tensor.coeffs"></a>`coeffs` | `'a vector` |  |

### <a name="val-tensorfromtabulate"></a>`TensorFromTabulate`

```sml
val TensorFromTabulate : 'a RingCtx.field_ctx * int list * int * (int list -> 'a vector) -> 'a tensor
```

`TensorFromTabulate (ctx, domains, codomain, f)` builds a tensor by tabulating basis products.

### <a name="val-tensorfromforms"></a>`TensorFromForms`

```sml
val TensorFromForms : 'a RingCtx.field_ctx * 'a MatCtx.mat list -> 'a tensor
```

`TensorFromForms (ctx, forms)` builds a valence-3 bilinear map from a system of forms.

### <a name="val-tensorfromalgebra"></a>`TensorFromAlgebra`

```sml
val TensorFromAlgebra : 'a RingCtx.field_ctx * int * (int * int -> 'a vector) -> 'a tensor
```

`TensorFromAlgebra (ctx, dim, mulBasis)` builds an algebra multiplication tensor `A x A -> A`.

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : 'a tensor -> 'a RingCtx.field_ctx
```

`BaseField t` returns the underlying [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx) of `t`.

### <a name="val-valence"></a>`Valence`

```sml
val Valence : 'a tensor -> int
```

`Valence t` returns `1 + number of domain slots`.

### <a name="val-codomaindimension"></a>`CodomainDimension`

```sml
val CodomainDimension : 'a tensor -> int
```

`CodomainDimension t` returns `dim(V_0)`.

### <a name="val-domaindimensions"></a>`DomainDimensions`

```sml
val DomainDimensions : 'a tensor -> int vector
```

`DomainDimensions t` returns `#[dim(V_1), ..., dim(V_v)]`.

### <a name="val-frame"></a>`Frame`

```sml
val Frame : 'a tensor -> 'a VecSpace.t vector
```

`Frame t` returns the frame spaces `#[V_0, V_1, ..., V_v]`.

### <a name="val-structureconstants"></a>`StructureConstants`

```sml
val StructureConstants : 'a tensor -> 'a vector
```

`StructureConstants t` returns the flat structure-constant vector of `t`.

### <a name="val-equal"></a>`Equal`

```sml
val Equal : 'a tensor * 'a tensor -> bool
```

`Equal (s, t)` tests exact equality of tensors `s` and `t`.

### <a name="val-eval"></a>`Eval`

```sml
val Eval : 'a tensor * 'a vector list -> 'a vector
```

`Eval (t, vecs)` evaluates `t(u_1, ..., u_v)` in `V_0`.

### <a name="val-systemofforms"></a>`SystemOfForms`

```sml
val SystemOfForms : 'a tensor -> 'a MatCtx.mat list
```

`SystemOfForms t` extracts the matrix system of a valence-3 bilinear map.

### <a name="val-slice"></a>`Slice`

```sml
val Slice : 'a tensor * int * int -> 'a tensor
```

`Slice (t, slot, idx)` fixes `slot` at basis index `idx`.

### <a name="val-contraction"></a>`Contraction`

```sml
val Contraction : 'a tensor * int * 'a vector -> 'a tensor
```

`Contraction (t, slot, vec)` contracts `slot` with `vec`.

### <a name="val-directsum"></a>`DirectSum`

```sml
val DirectSum : 'a tensor list -> 'a tensor
```

`DirectSum ts` forms the orthogonal direct sum of tensors `ts`.

### <a name="val-applyisotopism"></a>`ApplyIsotopism`

```sml
val ApplyIsotopism : 'a tensor * 'a MatCtx.mat vector -> 'a tensor
```

`ApplyIsotopism (t, mats)` applies isotopism `mats` to `t`.

### <a name="val-radical"></a>`Radical`

```sml
val Radical : 'a tensor * int -> 'a VecSpace.t
```

`Radical (t, slot)` returns the radical subspace `Rad_slot(t)`.

### <a name="val-radicals"></a>`Radicals`

```sml
val Radicals : 'a tensor -> 'a VecSpace.t list
```

`Radicals t` returns all domain-slot radical subspaces of `t`.

### <a name="val-image"></a>`Image`

```sml
val Image : 'a tensor -> 'a VecSpace.t
```

`Image t` returns the codomain span `im(t) <= V_0`.

### <a name="val-isnondegenerate"></a>`IsNondegenerate`

```sml
val IsNondegenerate : 'a tensor -> bool
```

`IsNondegenerate t` returns `true` iff every domain slot radical is trivial.

### <a name="val-isalternating"></a>`IsAlternating`

```sml
val IsAlternating : 'a tensor -> bool
```

`IsAlternating t` returns `true` iff `t` is alternating on equal-dimension domain slots.

### <a name="val-issymmetric"></a>`IsSymmetric`

```sml
val IsSymmetric : 'a tensor -> bool
```

`IsSymmetric t` returns `true` iff `t` is symmetric on equal-dimension domain slots.

### <a name="val-derivationalgebra"></a>`DerivationAlgebra`

```sml
val DerivationAlgebra : 'a tensor -> 'a op_algebra
```

`DerivationAlgebra t` computes the tuple derivation algebra of `t`.

### <a name="val-algebraderivations"></a>`AlgebraDerivations`

```sml
val AlgebraDerivations : 'a tensor -> 'a MatCtx.mat list
```

`AlgebraDerivations t` computes classical algebra derivations `D` of `t`.

### <a name="val-centroid"></a>`Centroid`

```sml
val Centroid : 'a tensor -> 'a op_algebra
```

`Centroid t` computes the centroid algebra `Cent(t)`.

### <a name="val-leftnucleus"></a>`LeftNucleus`

```sml
val LeftNucleus : 'a tensor -> 'a pair_algebra
```

`LeftNucleus t` computes the left nucleus of valence-3 `t`.

### <a name="val-midnucleus"></a>`MidNucleus`

```sml
val MidNucleus : 'a tensor -> 'a pair_algebra
```

`MidNucleus t` computes the middle nucleus of valence-3 `t`.

### <a name="val-rightnucleus"></a>`RightNucleus`

```sml
val RightNucleus : 'a tensor -> 'a pair_algebra
```

`RightNucleus t` computes the right nucleus of valence-3 `t`.

### <a name="val-adjointalgebra"></a>`AdjointAlgebra`

```sml
val AdjointAlgebra : 'a tensor -> 'a adjoint_algebra
```

`AdjointAlgebra t` computes the adjoint (star-)algebra `Adj(t)` of valence-3 `t`.

### <a name="val-ishomotopism"></a>`IsHomotopism`

```sml
val IsHomotopism : 'a tensor * 'a tensor * 'a MatCtx.mat vector -> bool
```

`IsHomotopism (s, t, hs)` tests whether `hs` is a homotopism from `s` to `t`.

### <a name="val-isisotopism"></a>`IsIsotopism`

```sml
val IsIsotopism : 'a tensor * 'a tensor * 'a MatCtx.mat vector -> bool
```

`IsIsotopism (s, t, hs)` tests whether `hs` is an invertible isotopism from `s` to `t`.

### <a name="val-centraldecomposition"></a>`CentralDecomposition`

```sml
val CentralDecomposition : ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list) -> 'a tensor -> 'a decomp_result
```

`CentralDecomposition factorPoly t` decomposes `t` via primitive central idempotents.

### <a name="val-centraldecompositionrat"></a>`CentralDecompositionRat`

```sml
val CentralDecompositionRat : Rational.t tensor -> Rational.t decomp_result
```

`CentralDecompositionRat t` computes the central decomposition of rational tensor `t`.

### <a name="val-centraldecompositionfinite"></a>`CentralDecompositionFinite`

```sml
val CentralDecompositionFinite : 'a RingCtx.finite_field_ctx -> 'a tensor -> 'a decomp_result
```

`CentralDecompositionFinite ffCtx t` computes the central decomposition of `t` over `ffCtx`.

### <a name="val-orthogonaldecomposition"></a>`OrthogonalDecomposition`

```sml
val OrthogonalDecomposition : ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list) -> 'a tensor -> 'a orth_decomp_result
```

`OrthogonalDecomposition factorPoly t` splits valence-3 `t` orthogonally across domains.

### <a name="val-orthogonaldecompositionrat"></a>`OrthogonalDecompositionRat`

```sml
val OrthogonalDecompositionRat : Rational.t tensor -> Rational.t orth_decomp_result
```

`OrthogonalDecompositionRat t` computes the orthogonal domain decomposition over `Q`.

### <a name="val-orthogonaldecompositionfinite"></a>`OrthogonalDecompositionFinite`

```sml
val OrthogonalDecompositionFinite : 'a RingCtx.finite_field_ctx -> 'a tensor -> 'a orth_decomp_result
```

`OrthogonalDecompositionFinite ffCtx t` computes the orthogonal decomposition over `ffCtx`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_space\_mod\_sig.sml; do not edit.</sub>
