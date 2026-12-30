# signature MULTILINEAR

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **MULTILINEAR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/multilinear\_sig.sml](../../../../../lib/math/linalg/multilinear_sig.sml) |

## Synopsis

```sml
signature MULTILINEAR
structure Multilinear :> MULTILINEAR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Multilinear`](../str/Multilinear.md) | Brooksbank-Wilson multilinear maps and tensor spaces `V_1 x ... x V_v -> V_0` over arbitrary exact fields `'a RingCtx.field_ctx` (Magma V2.30 Chapter `H63`). | [lib/math/linalg/multilinear.sml](../../../../../lib/math/linalg/multilinear.sml) |

Brooksbank-Wilson multilinear maps and tensor spaces `V_1 x ... x V_v -> V_0`
over arbitrary exact fields `'a RingCtx.field_ctx` (Magma V2.30 Chapter `H63`).

Provides structure-constant tensors, evaluation, slices, systems of bilinear
forms, contractions, per-slot radicals, nondegeneracy/alternating/symmetric
predicates, exact linear-system operator algebras (derivations, centroid,
left/mid/right nuclei, adjoint star-algebra), homotopism and isotopism
verification, direct sums, and orthogonal/central decompositions via
primitive orthogonal centroid idempotents.

**Equivalents** Magma V2.30 `H63` (`Tensor`, `Valence`, `Frame`,
`SystemOfForms`, `Slice`, `Radical`, `IsNondegenerate`, `IsAlternating`,
`IsSymmetric`, `DerivationAlgebra`, `Centroid`, `Nucleus`, `LeftNucleus`,
`MidNucleus`, `RightNucleus`, `AdjointAlgebra`, `Homotopism`, `Isotopism`,
`DirectSum`, `OrthogonalDecomposition`, `CentralDecomposition`).

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection) &middot;
[Evaluation, slices, systems of forms, contractions, and direct sums](#evaluation-slices-systems-of-forms-contractions-and-direct-sums) &middot;
[Radicals and symmetry predicates](#radicals-and-symmetry-predicates) &middot;
[Brooksbank-Wilson operator algebras](#brooksbank-wilson-operator-algebras) &middot;
[Homotopisms, isotopisms, and central/orthogonal decompositions](#homotopisms-isotopisms-and-centralorthogonal-decompositions)

## Interface

<pre>
signature MULTILINEAR =
sig
  type 'a <a href="#type-tensor">tensor</a>
  type 'a <a href="#type-op_algebra">op_algebra</a> = {
    <a href="#fld-op_algebra.dim">dim</a> : int,
    <a href="#fld-op_algebra.basis">basis</a> : 'a MatCtx.mat vector list
  }
  type 'a <a href="#type-pair_algebra">pair_algebra</a> = {
    <a href="#fld-pair_algebra.dim">dim</a> : int,
    <a href="#fld-pair_algebra.basis">basis</a> : ('a MatCtx.mat * 'a MatCtx.mat) list
  }
  type 'a <a href="#type-adjoint_algebra">adjoint_algebra</a> = {
    <a href="#fld-adjoint_algebra.dim">dim</a> : int,
    <a href="#fld-adjoint_algebra.basis">basis</a> : ('a MatCtx.mat * 'a MatCtx.mat) list,
    <a href="#fld-adjoint_algebra.mul">mul</a> : ('a MatCtx.mat * 'a MatCtx.mat) * ('a MatCtx.mat * 'a MatCtx.mat) -&gt; 'a MatCtx.mat * 'a MatCtx.mat,
    <a href="#fld-adjoint_algebra.isstaralgebra">isStarAlgebra</a> : bool,
    <a href="#fld-adjoint_algebra.involutionopt">involutionOpt</a> : (('a MatCtx.mat * 'a MatCtx.mat) -&gt; 'a MatCtx.mat * 'a MatCtx.mat) option
  }
  type 'a <a href="#type-decomp_result">decomp_result</a> = {
    <a href="#fld-decomp_result.summands">summands</a> : 'a tensor list,
    <a href="#fld-decomp_result.idempotents">idempotents</a> : 'a MatCtx.mat vector list,
    <a href="#fld-decomp_result.isotopism">isotopism</a> : 'a MatCtx.mat vector
  }
  type 'a <a href="#type-orth_decomp_result">orth_decomp_result</a> = {
    <a href="#fld-orth_decomp_result.blocks">blocks</a> : 'a tensor list,
    <a href="#fld-orth_decomp_result.subspaces">subspaces</a> : ('a VecSpace.t * 'a VecSpace.t) list,
    <a href="#fld-orth_decomp_result.idempotents">idempotents</a> : ('a MatCtx.mat * 'a MatCtx.mat) list
  }
  val <a href="#val-fromstructureconstants">fromStructureConstants</a> :
      'a RingCtx.field_ctx * {<a href="#fld-fromstructureconstants.domains">domains</a> : int list, <a href="#fld-fromstructureconstants.codomain">codomain</a> : int, <a href="#fld-fromstructureconstants.coeffs">coeffs</a> : 'a vector} -&gt; 'a tensor
  val <a href="#val-fromtabulate">fromTabulate</a> : 'a RingCtx.field_ctx * int list * int * (int list -&gt; 'a vector) -&gt; 'a tensor
  val <a href="#val-frombilinearforms">fromBilinearForms</a> : 'a RingCtx.field_ctx * 'a MatCtx.mat list -&gt; 'a tensor
  val <a href="#val-fromalgebratable">fromAlgebraTable</a> : 'a RingCtx.field_ctx * int * (int * int -&gt; 'a vector) -&gt; 'a tensor
  val <a href="#val-field">field</a> : 'a tensor -&gt; 'a RingCtx.field_ctx
  val <a href="#val-valence">valence</a> : 'a tensor -&gt; int
  val <a href="#val-codomaindim">codomainDim</a> : 'a tensor -&gt; int
  val <a href="#val-domaindims">domainDims</a> : 'a tensor -&gt; int vector
  val <a href="#val-frame">frame</a> : 'a tensor -&gt; 'a VecSpace.t vector
  val <a href="#val-structureconstants">structureConstants</a> : 'a tensor -&gt; 'a vector
  val <a href="#val-equal">equal</a> : 'a tensor * 'a tensor -&gt; bool
  val <a href="#val-eval">eval</a> : 'a tensor * 'a vector list -&gt; 'a vector
  val <a href="#val-systemofforms">systemOfForms</a> : 'a tensor -&gt; 'a MatCtx.mat list
  val <a href="#val-slice">slice</a> : 'a tensor * int * int -&gt; 'a tensor
  val <a href="#val-contraction">contraction</a> : 'a tensor * int * 'a vector -&gt; 'a tensor
  val <a href="#val-directsum">directSum</a> : 'a tensor list -&gt; 'a tensor
  val <a href="#val-applyisotopism">applyIsotopism</a> : 'a tensor * 'a MatCtx.mat vector -&gt; 'a tensor
  val <a href="#val-radical">radical</a> : 'a tensor * int -&gt; 'a VecSpace.t
  val <a href="#val-radicals">radicals</a> : 'a tensor -&gt; 'a VecSpace.t list
  val <a href="#val-image">image</a> : 'a tensor -&gt; 'a VecSpace.t
  val <a href="#val-isnondegenerate">isNondegenerate</a> : 'a tensor -&gt; bool
  val <a href="#val-isalternating">isAlternating</a> : 'a tensor -&gt; bool
  val <a href="#val-issymmetric">isSymmetric</a> : 'a tensor -&gt; bool
  val <a href="#val-derivations">derivations</a> : 'a tensor -&gt; 'a op_algebra
  val <a href="#val-algebraderivations">algebraDerivations</a> : 'a tensor -&gt; 'a MatCtx.mat list
  val <a href="#val-centroid">centroid</a> : 'a tensor -&gt; 'a op_algebra
  val <a href="#val-leftnucleus">leftNucleus</a> : 'a tensor -&gt; 'a pair_algebra
  val <a href="#val-midnucleus">midNucleus</a> : 'a tensor -&gt; 'a pair_algebra
  val <a href="#val-rightnucleus">rightNucleus</a> : 'a tensor -&gt; 'a pair_algebra
  val <a href="#val-adjointalgebra">adjointAlgebra</a> : 'a tensor -&gt; 'a adjoint_algebra
  val <a href="#val-homotopismcheck">homotopismCheck</a> : 'a tensor * 'a tensor * 'a MatCtx.mat vector -&gt; bool
  val <a href="#val-isotopismcheck">isotopismCheck</a> : 'a tensor * 'a tensor * 'a MatCtx.mat vector -&gt; bool
  val <a href="#val-centraldecomposition">centralDecomposition</a> :
      ('a PolyCtx.poly -&gt; ('a PolyCtx.poly * int) list) -&gt; 'a tensor -&gt; 'a decomp_result
  val <a href="#val-centraldecompositionrat">centralDecompositionRat</a> : Rational.t tensor -&gt; Rational.t decomp_result
  val <a href="#val-centraldecompositionfinite">centralDecompositionFinite</a> : 'a RingCtx.finite_field_ctx -&gt; 'a tensor -&gt; 'a decomp_result
  val <a href="#val-orthogonaldecomposition">orthogonalDecomposition</a> :
      ('a PolyCtx.poly -&gt; ('a PolyCtx.poly * int) list) -&gt; 'a tensor -&gt; 'a orth_decomp_result
  val <a href="#val-orthogonaldecompositionrat">orthogonalDecompositionRat</a> : Rational.t tensor -&gt; Rational.t orth_decomp_result
  val <a href="#val-orthogonaldecompositionfinite">orthogonalDecompositionFinite</a> : 'a RingCtx.finite_field_ctx -&gt; 'a tensor -&gt; 'a orth_decomp_result
end
</pre>

## Types

### <a name="type-tensor"></a>`tensor`

```sml
type 'a tensor
```

Multilinear map `t : V_1 x ... x V_v -> V_0` over `'a RingCtx.field_ctx` (valence `v + 1`).

### <a name="type-op_algebra"></a>`op_algebra`

```sml
type 'a op_algebra = {
  dim : int,
  basis : 'a MatCtx.mat vector list
}
```

Basis of tuple operators `(M_0, M_1, ..., M_v)` acting on slots `0..v` (index `0` \= codomain `V_0`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-op_algebra.dim"></a>`dim` | `int` | Vector-space dimension of the operator algebra. |
| <a name="fld-op_algebra.basis"></a>`basis` | `'a MatCtx.mat vector list` | Basis tuples `#[M_0, M_1, ..., M_v]` acting on the right on each slot. |

### <a name="type-pair_algebra"></a>`pair_algebra`

```sml
type 'a pair_algebra = {
  dim : int,
  basis : ('a MatCtx.mat * 'a MatCtx.mat) list
}
```

Basis of pair operators `(X, Y)` for nuclei of a valence-3 bilinear map `U x V -> W`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pair_algebra.dim"></a>`dim` | `int` | Vector-space dimension of the nucleus. |
| <a name="fld-pair_algebra.basis"></a>`basis` | `('a MatCtx.mat * 'a MatCtx.mat) list` | Basis pairs `(X, Y)` of endomorphisms. |

### <a name="type-adjoint_algebra"></a>`adjoint_algebra`

```sml
type 'a adjoint_algebra = {
  dim : int,
  basis : ('a MatCtx.mat * 'a MatCtx.mat) list,
  mul : ('a MatCtx.mat * 'a MatCtx.mat) * ('a MatCtx.mat * 'a MatCtx.mat) -> 'a MatCtx.mat * 'a MatCtx.mat,
  isStarAlgebra : bool,
  involutionOpt : (('a MatCtx.mat * 'a MatCtx.mat) -> 'a MatCtx.mat * 'a MatCtx.mat) option
}
```

Adjoint algebra `Adj(t) = {(X, Y) : t(u*X, v) = t(u, v*Y)}` of a bilinear map `U x V -> W`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-adjoint_algebra.dim"></a>`dim` | `int` | Vector-space dimension of `Adj(t)`. |
| <a name="fld-adjoint_algebra.basis"></a>`basis` | `('a MatCtx.mat * 'a MatCtx.mat) list` | Basis pairs `(X, Y)` in `End(U) x End(V)^op`. |
| <a name="fld-adjoint_algebra.mul"></a>`mul` | `('a MatCtx.mat * 'a MatCtx.mat) * ('a MatCtx.mat * 'a MatCtx.mat) -> 'a MatCtx.mat * 'a MatCtx.mat` | Algebra product `(X, Y) * (X', Y') = (X*X', Y'*Y)`. |
| <a name="fld-adjoint_algebra.isstaralgebra"></a>`isStarAlgebra` | `bool` | `true` iff `t` is symmetric or alternating on `U = V`, inducing `(X, Y)* = (Y, X)`. |
| <a name="fld-adjoint_algebra.involutionopt"></a>`involutionOpt` | `(('a MatCtx.mat * 'a MatCtx.mat) -> 'a MatCtx.mat * 'a MatCtx.mat) option` | Canonical star involution when `isStarAlgebra = true`. |

### <a name="type-decomp_result"></a>`decomp_result`

```sml
type 'a decomp_result = {
  summands : 'a tensor list,
  idempotents : 'a MatCtx.mat vector list,
  isotopism : 'a MatCtx.mat vector
}
```

Orthogonal direct-sum decomposition of a tensor via primitive orthogonal central idempotents.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decomp_result.summands"></a>`summands` | `'a tensor list` | Indecomposable orthogonal summand tensors `t_1, ..., t_m`. |
| <a name="fld-decomp_result.idempotents"></a>`idempotents` | `'a MatCtx.mat vector list` | Primitive orthogonal central idempotents `e_1, ..., e_m` in `Z(Cent(t))`. |
| <a name="fld-decomp_result.isotopism"></a>`isotopism` | `'a MatCtx.mat vector` | Block change-of-basis matrices `#[P_0, ..., P_v]` from `directSum summands` to `t`. |

### <a name="type-orth_decomp_result"></a>`orth_decomp_result`

```sml
type 'a orth_decomp_result = {
  blocks : 'a tensor list,
  subspaces : ('a VecSpace.t * 'a VecSpace.t) list,
  idempotents : ('a MatCtx.mat * 'a MatCtx.mat) list
}
```

Orthogonal domain decomposition `V_1 = (+) U_i, V_2 = (+) W_i` with shared codomain via `Z(Adj(t))`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-orth_decomp_result.blocks"></a>`blocks` | `'a tensor list` | Restricted bilinear blocks `U_i x W_i -> V_0` with cross terms zero. |
| <a name="fld-orth_decomp_result.subspaces"></a>`subspaces` | `('a VecSpace.t * 'a VecSpace.t) list` | Orthogonal pairs `(U_i, W_i)` partitioning `V_1` and `V_2`. |
| <a name="fld-orth_decomp_result.idempotents"></a>`idempotents` | `('a MatCtx.mat * 'a MatCtx.mat) list` | Primitive orthogonal idempotents in `Z(Adj(t))` (self-adjoint when reflexive). |

## Construction and inspection

### <a name="val-fromstructureconstants"></a>`fromStructureConstants`

```sml
val fromStructureConstants :
    'a RingCtx.field_ctx * {domains : int list, codomain : int, coeffs : 'a vector} -> 'a tensor
```

`fromStructureConstants (ctx, {domains, codomain, coeffs})` builds `V_1 x ... x V_v -> V_0` from row-major `coeffs`.

`coeffs` has length `(prod domains) * codomain` ordered by `(i_1, ..., i_v, k)` where `k` indexes `V_0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` on invalid dimensions or length.

**Equivalents** Magma V2.30 `Tensor`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromstructureconstants.domains"></a>`domains` | `int list` |  |
| <a name="fld-fromstructureconstants.codomain"></a>`codomain` | `int` |  |
| <a name="fld-fromstructureconstants.coeffs"></a>`coeffs` | `'a vector` |  |

### <a name="val-fromtabulate"></a>`fromTabulate`

```sml
val fromTabulate : 'a RingCtx.field_ctx * int list * int * (int list -> 'a vector) -> 'a tensor
```

`fromTabulate (ctx, domains, codomain, f)` constructs a tensor with `t(e_{i_1}, ..., e_{i_v}) = f [i_1, ..., i_v]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Budget` on invalid dimensions.

### <a name="val-frombilinearforms"></a>`fromBilinearForms`

```sml
val fromBilinearForms : 'a RingCtx.field_ctx * 'a MatCtx.mat list -> 'a tensor
```

`fromBilinearForms (ctx, forms)` builds a valence-3 tensor `V_1 x V_2 -> K^(length forms)` with `t(u, w)_k = u * F_k * w^T`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `forms` is empty or shapes differ.

**Equivalents** Magma V2.30 `Tensor` from sequence of forms.

### <a name="val-fromalgebratable"></a>`fromAlgebraTable`

```sml
val fromAlgebraTable : 'a RingCtx.field_ctx * int * (int * int -> 'a vector) -> 'a tensor
```

`fromAlgebraTable (ctx, dim, mulBasis)` builds the valence-3 multiplication tensor `A x A -> A` from basis products.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` if `dim < 0` or product length differs from `dim`.

### <a name="val-field"></a>`field`

```sml
val field : 'a tensor -> 'a RingCtx.field_ctx
```

`field t` returns the underlying [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `t`.

### <a name="val-valence"></a>`valence`

```sml
val valence : 'a tensor -> int
```

`valence t` returns `1 + number of domain slots` (`3` for a bilinear map `V_1 x V_2 -> V_0`).

**Equivalents** Magma V2.30 `Valence`.

### <a name="val-codomaindim"></a>`codomainDim`

```sml
val codomainDim : 'a tensor -> int
```

`codomainDim t` returns `dim(V_0)`.

### <a name="val-domaindims"></a>`domainDims`

```sml
val domainDims : 'a tensor -> int vector
```

`domainDims t` returns `#[dim(V_1), ..., dim(V_v)]`.

### <a name="val-frame"></a>`frame`

```sml
val frame : 'a tensor -> 'a VecSpace.t vector
```

`frame t` returns the vector spaces `#[V_0, V_1, ..., V_v]` indexed by slot (`0` \= codomain, `1..v` \= domains).

**Equivalents** Magma V2.30 `Frame`.

### <a name="val-structureconstants"></a>`structureConstants`

```sml
val structureConstants : 'a tensor -> 'a vector
```

`structureConstants t` returns the flat row-major structure-constant vector of `t`.

### <a name="val-equal"></a>`equal`

```sml
val equal : 'a tensor * 'a tensor -> bool
```

`equal (s, t)` returns `true` iff `s` and `t` have the same frame and equal structure constants.

## Evaluation, slices, systems of forms, contractions, and direct sums

### <a name="val-eval"></a>`eval`

```sml
val eval : 'a tensor * 'a vector list -> 'a vector
```

`eval (t, vecs)` evaluates `t(u_1, ..., u_v)` in `V_0` for `vecs = [u_1, ..., u_v]`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if arity or any vector length does not match `t`.

### <a name="val-systemofforms"></a>`systemOfForms`

```sml
val systemOfForms : 'a tensor -> 'a MatCtx.mat list
```

`systemOfForms t` extracts the `codomainDim t` matrices `[F_0, ..., F_{d_0 - 1}]` of a valence-3 bilinear map.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valence t <> 3`.

**Equivalents** Magma V2.30 `SystemOfForms`.

### <a name="val-slice"></a>`slice`

```sml
val slice : 'a tensor * int * int -> 'a tensor
```

`slice (t, slot, idx)` fixes slot `slot` (`0` for codomain coordinate, `1..v` for domain basis index `idx`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `slot` or `idx` is out of range (or if removing the sole domain slot).

**Equivalents** Magma V2.30 `Slice`.

### <a name="val-contraction"></a>`contraction`

```sml
val contraction : 'a tensor * int * 'a vector -> 'a tensor
```

`contraction (t, slot, vec)` contracts domain slot `slot` (`1..v`) with `vec`, or codomain slot `0` with covector `vec`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) or `DimensionMismatch` on invalid slot or vector length.

### <a name="val-directsum"></a>`directSum`

```sml
val directSum : 'a tensor list -> 'a tensor
```

`directSum ts` builds the orthogonal direct sum `t_1 (+) ... (+) t_m` of tensors with equal valence.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `RingMismatch` if `ts` is empty or incompatible.

**Equivalents** Magma V2.30 `DirectSum`.

### <a name="val-applyisotopism"></a>`applyIsotopism`

```sml
val applyIsotopism : 'a tensor * 'a MatCtx.mat vector -> 'a tensor
```

`applyIsotopism (t, mats)` returns the transformed tensor `s(u_1, ..., u_v) = t(u_1*H_1, ..., u_v*H_v) * H_0^-1`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Singular` if `H_0` is singular or shapes fail.

## Radicals and symmetry predicates

### <a name="val-radical"></a>`radical`

```sml
val radical : 'a tensor * int -> 'a VecSpace.t
```

`radical (t, slot)` returns the radical subspace `Rad_slot(t) <= V_slot` for domain slot `slot` (`1..v`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `slot < 1` or `slot >= valence t`.

**Equivalents** Magma V2.30 `Radical`.

### <a name="val-radicals"></a>`radicals`

```sml
val radicals : 'a tensor -> 'a VecSpace.t list
```

`radicals t` returns `[Rad_1(t), ..., Rad_v(t)]` across all domain slots.

**Equivalents** Magma V2.30 `Radical`.

### <a name="val-image"></a>`image`

```sml
val image : 'a tensor -> 'a VecSpace.t
```

`image t` returns the codomain span `im(t) <= V_0`.

### <a name="val-isnondegenerate"></a>`isNondegenerate`

```sml
val isNondegenerate : 'a tensor -> bool
```

`isNondegenerate t` returns `true` iff every domain slot radical `Rad_a(t)` has dimension `0`.

**Equivalents** Magma V2.30 `IsNondegenerate`.

### <a name="val-isalternating"></a>`isAlternating`

```sml
val isAlternating : 'a tensor -> bool
```

`isAlternating t` returns `true` iff all domain slots have equal dimension and `t` vanishes on repeated inputs and negates on swaps.

**Equivalents** Magma V2.30 `IsAlternating`.

### <a name="val-issymmetric"></a>`isSymmetric`

```sml
val isSymmetric : 'a tensor -> bool
```

`isSymmetric t` returns `true` iff all domain slots have equal dimension and `t` is invariant under permuting domain inputs.

**Equivalents** Magma V2.30 `IsSymmetric`.

## Brooksbank-Wilson operator algebras

### <a name="val-derivations"></a>`derivations`

```sml
val derivations : 'a tensor -> 'a op_algebra
```

`derivations t` computes a basis of tuples `#[D_0, ..., D_v]` with `sum_a t(..., u_a*D_a, ...) = t(u_1, ..., u_v)*D_0`.

**Equivalents** Magma V2.30 `DerivationAlgebra`.

### <a name="val-algebraderivations"></a>`algebraDerivations`

```sml
val algebraDerivations : 'a tensor -> 'a MatCtx.mat list
```

`algebraDerivations t` computes classical algebra derivations `D` (`D_0 = D_1 = ... = D_v`) when all slot dimensions agree.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if slot dimensions are not all equal.

**Equivalents** Magma V2.30 `DerivationAlgebra`.

### <a name="val-centroid"></a>`centroid`

```sml
val centroid : 'a tensor -> 'a op_algebra
```

`centroid t` computes a basis of tuples `#[C_0, ..., C_v]` with `t(..., u_a*C_a, ...) = t(u_1, ..., u_v)*C_0` for every slot `a`.

**Equivalents** Magma V2.30 `Centroid`.

### <a name="val-leftnucleus"></a>`leftNucleus`

```sml
val leftNucleus : 'a tensor -> 'a pair_algebra
```

`leftNucleus t` computes `{(X, Z) : t(u*X, v) = t(u, v)*Z}` for valence-3 bilinear map `t : U x V -> W`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valence t <> 3`.

**Equivalents** Magma V2.30 `LeftNucleus`, `Nucleus`.

### <a name="val-midnucleus"></a>`midNucleus`

```sml
val midNucleus : 'a tensor -> 'a pair_algebra
```

`midNucleus t` computes `{(X, Y) : t(u*X, v) = t(u, v*Y)}` for valence-3 bilinear map `t : U x V -> W`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valence t <> 3`.

**Equivalents** Magma V2.30 `MidNucleus`, `Nucleus`.

### <a name="val-rightnucleus"></a>`rightNucleus`

```sml
val rightNucleus : 'a tensor -> 'a pair_algebra
```

`rightNucleus t` computes `{(Y, Z) : t(u, v*Y) = t(u, v)*Z}` for valence-3 bilinear map `t : U x V -> W`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valence t <> 3`.

**Equivalents** Magma V2.30 `RightNucleus`, `Nucleus`.

### <a name="val-adjointalgebra"></a>`adjointAlgebra`

```sml
val adjointAlgebra : 'a tensor -> 'a adjoint_algebra
```

`adjointAlgebra t` computes the associative adjoint algebra `Adj(t)` (with star involution if `t` is symmetric or alternating).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valence t <> 3`.

**Equivalents** Magma V2.30 `AdjointAlgebra`.

## Homotopisms, isotopisms, and central/orthogonal decompositions

### <a name="val-homotopismcheck"></a>`homotopismCheck`

```sml
val homotopismCheck : 'a tensor * 'a tensor * 'a MatCtx.mat vector -> bool
```

`homotopismCheck (s, t, hs)` verifies `t(u_1*H_1, ..., u_v*H_v) = s(u_1, ..., u_v)*H_0` for `hs = #[H_0, ..., H_v]`.

**Equivalents** Magma V2.30 `Homotopism`.

### <a name="val-isotopismcheck"></a>`isotopismCheck`

```sml
val isotopismCheck : 'a tensor * 'a tensor * 'a MatCtx.mat vector -> bool
```

`isotopismCheck (s, t, hs)` verifies that `hs` is a homotopism from `s` to `t` with every `H_a` square invertible.

**Equivalents** Magma V2.30 `Isotopism`.

### <a name="val-centraldecomposition"></a>`centralDecomposition`

```sml
val centralDecomposition :
    ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list) -> 'a tensor -> 'a decomp_result
```

`centralDecomposition factorPoly t` splits `t` into direct-sum summands via primitive idempotents of `Z(Cent(t))`.

Uses `factorPoly` to split minimal polynomials in `K[x]` into irreducible factors.

**Equivalents** Magma V2.30 `CentralDecomposition`.

### <a name="val-centraldecompositionrat"></a>`centralDecompositionRat`

```sml
val centralDecompositionRat : Rational.t tensor -> Rational.t decomp_result
```

`centralDecompositionRat t` computes the exact central direct-sum decomposition of a rational tensor over `Q`.

**Equivalents** Magma V2.30 `CentralDecomposition`.

### <a name="val-centraldecompositionfinite"></a>`centralDecompositionFinite`

```sml
val centralDecompositionFinite : 'a RingCtx.finite_field_ctx -> 'a tensor -> 'a decomp_result
```

`centralDecompositionFinite ffCtx t` computes the exact central decomposition over finite field `ffCtx`.

Uses Berlekamp Frobenius splitting `z^q - z = 0` on `Z(Cent(t))` with Hensel idempotent lifting.

**Equivalents** Magma V2.30 `CentralDecomposition`.

### <a name="val-orthogonaldecomposition"></a>`orthogonalDecomposition`

```sml
val orthogonalDecomposition :
    ('a PolyCtx.poly -> ('a PolyCtx.poly * int) list) -> 'a tensor -> 'a orth_decomp_result
```

`orthogonalDecomposition factorPoly t` splits valence-3 `t` orthogonally across domains via idempotents of `Z(Adj(t))`.

For reflexive (symmetric or alternating) `t`, splits via self-adjoint central idempotents so `U_i = W_i`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valence t <> 3`.

**Equivalents** Magma V2.30 `OrthogonalDecomposition`.

### <a name="val-orthogonaldecompositionrat"></a>`orthogonalDecompositionRat`

```sml
val orthogonalDecompositionRat : Rational.t tensor -> Rational.t orth_decomp_result
```

`orthogonalDecompositionRat t` computes the orthogonal domain decomposition of a rational valence-3 tensor over `Q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valence t <> 3`.

**Equivalents** Magma V2.30 `OrthogonalDecomposition`.

### <a name="val-orthogonaldecompositionfinite"></a>`orthogonalDecompositionFinite`

```sml
val orthogonalDecompositionFinite : 'a RingCtx.finite_field_ctx -> 'a tensor -> 'a orth_decomp_result
```

`orthogonalDecompositionFinite ffCtx t` computes the orthogonal domain decomposition of valence-3 `t` over finite field `ffCtx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `valence t <> 3`.

**Equivalents** Magma V2.30 `OrthogonalDecomposition`.

---

<sub>Generated by runedoc from lib/math/linalg/multilinear\_sig.sml; do not edit.</sub>
