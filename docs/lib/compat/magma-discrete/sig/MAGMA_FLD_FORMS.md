# signature MAGMA_FLD_FORMS

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_FLD_FORMS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_space\_mod\_sig.sml](../../../../../lib/compat/magma/discrete/magma_space_mod_sig.sml) |

## Synopsis

```sml
signature MAGMA_FLD_FORMS
structure MagmaFldForms :> MAGMA_FLD_FORMS where type 'a space = 'a PolarSpace.t
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaFldForms`](../str/MagmaFldForms.md) | Magma V2.30 typed Polar Spaces compatibility facade (`H30`). | [lib/compat/magma/discrete/magma\_space\_mod.sml](../../../../../lib/compat/magma/discrete/magma_space_mod.sml) |

Magma V2.30 Polar Spaces compatibility facade (`H30`).

**Equivalents** Magma V2.30 `H30` ([`SymplecticSpace`](#val-symplecticspace), [`UnitarySpace`](#val-unitaryspace),
[`QuadraticSpace`](#val-quadraticspace), [`Radical`](#val-radical), [`IsNondegenerate`](#val-isnondegenerate), [`IsIsotropic`](#val-isisotropic),
[`IsTotallyIsotropic`](#val-istotallyisotropic), [`IsSingular`](#val-issingular), [`HyperbolicSplitting`](#val-hyperbolicsplitting), [`WittIndex`](#val-wittindex),
[`TransformForm`](#val-transformform), [`IsIsometry`](#val-isisometry), [`FormType`](#val-formtype), [`ArfInvariant`](#val-arfinvariant)).

## Interface

<pre>
signature MAGMA_FLD_FORMS =
sig
  type 'a <a href="#type-space">space</a>
  type <a href="#type-form_kind">form_kind</a> = PolarSpace.form_kind
  type <a href="#type-orth_type">orth_type</a> = PolarSpace.orth_type
  type 'a <a href="#type-witt_decomp">witt_decomp</a> = 'a PolarSpace.witt_decomp
  val <a href="#val-symplecticspace">SymplecticSpace</a> : 'a RingCtx.field_ctx * 'a MatCtx.mat -&gt; 'a space
  val <a href="#val-unitaryspace">UnitarySpace</a> : 'a RingCtx.field_ctx * ('a -&gt; 'a) * 'a MatCtx.mat -&gt; 'a space
  val <a href="#val-quadraticspacesym">QuadraticSpaceSym</a> : 'a RingCtx.field_ctx * 'a MatCtx.mat -&gt; 'a space
  val <a href="#val-quadraticspace">QuadraticSpace</a> : 'a RingCtx.field_ctx * 'a MatCtx.mat -&gt; 'a space
  val <a href="#val-symplecticspacefinite">SymplecticSpaceFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a space
  val <a href="#val-unitaryspacefinite">UnitarySpaceFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a space
  val <a href="#val-quadraticspacesymfinite">QuadraticSpaceSymFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a space
  val <a href="#val-quadraticspacefinite">QuadraticSpaceFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a space
  val <a href="#val-quadraticspacerat">QuadraticSpaceRat</a> : RatMat.t -&gt; Rational.t space
  val <a href="#val-kind">Kind</a> : 'a space -&gt; form_kind
  val <a href="#val-basefield">BaseField</a> : 'a space -&gt; 'a RingCtx.field_ctx
  val <a href="#val-dimension">Dimension</a> : 'a space -&gt; int
  val <a href="#val-grammatrix">GramMatrix</a> : 'a space -&gt; 'a MatCtx.mat
  val <a href="#val-quadraticmatrix">QuadraticMatrix</a> : 'a space -&gt; 'a MatCtx.mat
  val <a href="#val-evalbilinear">EvalBilinear</a> : 'a space * 'a vector * 'a vector -&gt; 'a
  val <a href="#val-evalquadratic">EvalQuadratic</a> : 'a space * 'a vector -&gt; 'a
  val <a href="#val-bilinearradical">BilinearRadical</a> : 'a space -&gt; 'a VecSpace.t
  val <a href="#val-radical">Radical</a> : 'a space -&gt; 'a VecSpace.t
  val <a href="#val-isnondegenerate">IsNondegenerate</a> : 'a space -&gt; bool
  val <a href="#val-issingular">IsSingular</a> : 'a space -&gt; bool
  val <a href="#val-isisotropicvector">IsIsotropicVector</a> : 'a space * 'a vector -&gt; bool
  val <a href="#val-issingularvector">IsSingularVector</a> : 'a space * 'a vector -&gt; bool
  val <a href="#val-isisotropic">IsIsotropic</a> : 'a space -&gt; bool
  val <a href="#val-istotallyisotropic">IsTotallyIsotropic</a> : 'a space * 'a VecSpace.t -&gt; bool
  val <a href="#val-istotallysingular">IsTotallySingular</a> : 'a space * 'a VecSpace.t -&gt; bool
  val <a href="#val-orthogonalcomplement">OrthogonalComplement</a> : 'a space * 'a VecSpace.t -&gt; 'a VecSpace.t
  val <a href="#val-hyperbolicsplitting">HyperbolicSplitting</a> : 'a space -&gt; 'a witt_decomp
  val <a href="#val-wittindex">WittIndex</a> : 'a space -&gt; int
  val <a href="#val-hyperbolicbasis">HyperbolicBasis</a> : 'a space -&gt; ('a vector * 'a vector) list
  val <a href="#val-maximaltotallyisotropic">MaximalTotallyIsotropic</a> : 'a space -&gt; 'a VecSpace.t
  val <a href="#val-arfinvariant">ArfInvariant</a> : 'a space -&gt; int option
  val <a href="#val-formtype">FormType</a> : 'a space -&gt; orth_type
  val <a href="#val-transformform">TransformForm</a> : 'a space -&gt; {
    <a href="#fld-transformform.transform">transform</a> : 'a MatCtx.mat,
    <a href="#fld-transformform.standardform">standardForm</a> : 'a MatCtx.mat,
    <a href="#fld-transformform.formtypeopt">formTypeOpt</a> : orth_type option
  }
  val <a href="#val-isisometry">IsIsometry</a> : 'a space * 'a MatCtx.mat -&gt; bool
  val <a href="#val-isisometrybetween">IsIsometryBetween</a> : 'a space * 'a space * 'a MatCtx.mat -&gt; bool
end
</pre>

### <a name="type-space"></a>`space`

```sml
type 'a space
```

Polar space handle (`'a PolarSpace.t`, refined via `where type`).

### <a name="type-form_kind"></a>`form_kind`

```sml
type form_kind = PolarSpace.form_kind
```

Reflexive form classification ([`PolarSpace.form_kind`](../../../math/linalg/sig/POLAR_SPACE.md#type-form_kind)).

### <a name="type-orth_type"></a>`orth_type`

```sml
type orth_type = PolarSpace.orth_type
```

Orthogonal form type ([`PolarSpace.orth_type`](../../../math/linalg/sig/POLAR_SPACE.md#type-orth_type)).

### <a name="type-witt_decomp"></a>`witt_decomp`

```sml
type 'a witt_decomp = 'a PolarSpace.witt_decomp
```

Witt decomposition record (`'a PolarSpace.witt_decomp`).

### <a name="val-symplecticspace"></a>`SymplecticSpace`

```sml
val SymplecticSpace : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a space
```

`SymplecticSpace (ctx, mat)` constructs a symplectic polar space from alternating `mat`.

### <a name="val-unitaryspace"></a>`UnitarySpace`

```sml
val UnitarySpace : 'a RingCtx.field_ctx * ('a -> 'a) * 'a MatCtx.mat -> 'a space
```

`UnitarySpace (ctx, sigma, mat)` constructs a Hermitian space with involution `sigma`.

### <a name="val-quadraticspacesym"></a>`QuadraticSpaceSym`

```sml
val QuadraticSpaceSym : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a space
```

`QuadraticSpaceSym (ctx, mat)` constructs a symmetric bilinear orthogonal space.

### <a name="val-quadraticspace"></a>`QuadraticSpace`

```sml
val QuadraticSpace : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a space
```

`QuadraticSpace (ctx, mat)` constructs a quadratic polar space `Q(v) = v * mat * v^T`.

### <a name="val-symplecticspacefinite"></a>`SymplecticSpaceFinite`

```sml
val SymplecticSpaceFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a space
```

`SymplecticSpaceFinite (ffCtx, mat)` constructs a symplectic space over finite field `ffCtx`.

### <a name="val-unitaryspacefinite"></a>`UnitarySpaceFinite`

```sml
val UnitarySpaceFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a space
```

`UnitarySpaceFinite (ffCtx, mat)` constructs a Hermitian space over `F_{q^2}`.

### <a name="val-quadraticspacesymfinite"></a>`QuadraticSpaceSymFinite`

```sml
val QuadraticSpaceSymFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a space
```

`QuadraticSpaceSymFinite (ffCtx, mat)` constructs a symmetric orthogonal space over `ffCtx`.

### <a name="val-quadraticspacefinite"></a>`QuadraticSpaceFinite`

```sml
val QuadraticSpaceFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a space
```

`QuadraticSpaceFinite (ffCtx, mat)` constructs a quadratic space over `ffCtx` (including char `2`).

### <a name="val-quadraticspacerat"></a>`QuadraticSpaceRat`

```sml
val QuadraticSpaceRat : RatMat.t -> Rational.t space
```

`QuadraticSpaceRat mat` constructs a rational orthogonal space over `Q`.

### <a name="val-kind"></a>`Kind`

```sml
val Kind : 'a space -> form_kind
```

`Kind p` returns the [`form_kind`](#type-form_kind) of `p`.

### <a name="val-basefield"></a>`BaseField`

```sml
val BaseField : 'a space -> 'a RingCtx.field_ctx
```

`BaseField p` returns the underlying [`RingCtx.field_ctx`](../../../math/algebra/sig/RING_CTX.md#type-field_ctx) of `p`.

### <a name="val-dimension"></a>`Dimension`

```sml
val Dimension : 'a space -> int
```

`Dimension p` returns the ambient dimension of `p`.

### <a name="val-grammatrix"></a>`GramMatrix`

```sml
val GramMatrix : 'a space -> 'a MatCtx.mat
```

`GramMatrix p` returns the bilinear Gram matrix of `p`.

### <a name="val-quadraticmatrix"></a>`QuadraticMatrix`

```sml
val QuadraticMatrix : 'a space -> 'a MatCtx.mat
```

`QuadraticMatrix p` returns the upper-triangular quadratic matrix of `p`.

### <a name="val-evalbilinear"></a>`EvalBilinear`

```sml
val EvalBilinear : 'a space * 'a vector * 'a vector -> 'a
```

`EvalBilinear (p, u, v)` evaluates `B(u, v)` on `p`.

### <a name="val-evalquadratic"></a>`EvalQuadratic`

```sml
val EvalQuadratic : 'a space * 'a vector -> 'a
```

`EvalQuadratic (p, v)` evaluates `Q(v)` on `p`.

### <a name="val-bilinearradical"></a>`BilinearRadical`

```sml
val BilinearRadical : 'a space -> 'a VecSpace.t
```

`BilinearRadical p` returns `Rad(B)` as a [`VecSpace.t`](../../../math/linalg/sig/VEC_SPACE.md#type-t).

### <a name="val-radical"></a>`Radical`

```sml
val Radical : 'a space -> 'a VecSpace.t
```

`Radical p` returns `Rad(Q)` (or `Rad(B)` for bilinear forms) as a [`VecSpace.t`](../../../math/linalg/sig/VEC_SPACE.md#type-t).

### <a name="val-isnondegenerate"></a>`IsNondegenerate`

```sml
val IsNondegenerate : 'a space -> bool
```

`IsNondegenerate p` returns `true` iff `BilinearRadical p` has dimension `0`.

### <a name="val-issingular"></a>`IsSingular`

```sml
val IsSingular : 'a space -> bool
```

`IsSingular p` returns `true` iff `Radical p` has positive dimension.

### <a name="val-isisotropicvector"></a>`IsIsotropicVector`

```sml
val IsIsotropicVector : 'a space * 'a vector -> bool
```

`IsIsotropicVector (p, v)` returns `true` iff `v` is nonzero and isotropic.

### <a name="val-issingularvector"></a>`IsSingularVector`

```sml
val IsSingularVector : 'a space * 'a vector -> bool
```

`IsSingularVector (p, v)` returns `true` iff `v` is nonzero and singular.

### <a name="val-isisotropic"></a>`IsIsotropic`

```sml
val IsIsotropic : 'a space -> bool
```

`IsIsotropic p` returns `true` iff `p` contains a nonzero isotropic vector.

### <a name="val-istotallyisotropic"></a>`IsTotallyIsotropic`

```sml
val IsTotallyIsotropic : 'a space * 'a VecSpace.t -> bool
```

`IsTotallyIsotropic (p, sub)` returns `true` iff `B` vanishes identically on `sub`.

### <a name="val-istotallysingular"></a>`IsTotallySingular`

```sml
val IsTotallySingular : 'a space * 'a VecSpace.t -> bool
```

`IsTotallySingular (p, sub)` returns `true` iff `Q` vanishes identically on `sub`.

### <a name="val-orthogonalcomplement"></a>`OrthogonalComplement`

```sml
val OrthogonalComplement : 'a space * 'a VecSpace.t -> 'a VecSpace.t
```

`OrthogonalComplement (p, sub)` computes the orthogonal complement of `sub` in `p`.

### <a name="val-hyperbolicsplitting"></a>`HyperbolicSplitting`

```sml
val HyperbolicSplitting : 'a space -> 'a witt_decomp
```

`HyperbolicSplitting p` returns the orthogonal Witt decomposition of `p`.

### <a name="val-wittindex"></a>`WittIndex`

```sml
val WittIndex : 'a space -> int
```

`WittIndex p` returns the Witt index of `p`.

### <a name="val-hyperbolicbasis"></a>`HyperbolicBasis`

```sml
val HyperbolicBasis : 'a space -> ('a vector * 'a vector) list
```

`HyperbolicBasis p` returns the list of hyperbolic pairs `(e_i, f_i)` of `p`.

### <a name="val-maximaltotallyisotropic"></a>`MaximalTotallyIsotropic`

```sml
val MaximalTotallyIsotropic : 'a space -> 'a VecSpace.t
```

`MaximalTotallyIsotropic p` returns a maximal totally isotropic/singular subspace of `p`.

### <a name="val-arfinvariant"></a>`ArfInvariant`

```sml
val ArfInvariant : 'a space -> int option
```

`ArfInvariant p` returns `SOME 0` or `SOME 1` for nonsingular even char-2 finite quadratic spaces, else `NONE`.

### <a name="val-formtype"></a>`FormType`

```sml
val FormType : 'a space -> orth_type
```

`FormType p` returns `Plus`, `Minus`, or `Zero` for orthogonal spaces with anisotropic core dim `<= 2`.

### <a name="val-transformform"></a>`TransformForm`

```sml
val TransformForm : 'a space -> {
  transform : 'a MatCtx.mat,
  standardForm : 'a MatCtx.mat,
  formTypeOpt : orth_type option
}
```

`TransformForm p` computes the change-of-basis matrix into Magma's standard anti-diagonal form.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformform.transform"></a>`transform` | `'a MatCtx.mat` |  |
| <a name="fld-transformform.standardform"></a>`standardForm` | `'a MatCtx.mat` |  |
| <a name="fld-transformform.formtypeopt"></a>`formTypeOpt` | `orth_type option` |  |

### <a name="val-isisometry"></a>`IsIsometry`

```sml
val IsIsometry : 'a space * 'a MatCtx.mat -> bool
```

`IsIsometry (p, mat)` checks whether invertible `mat` preserves the form of `p`.

### <a name="val-isisometrybetween"></a>`IsIsometryBetween`

```sml
val IsIsometryBetween : 'a space * 'a space * 'a MatCtx.mat -> bool
```

`IsIsometryBetween (p1, p2, mat)` checks whether `mat` is an isometry from `p1` to `p2`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_space\_mod\_sig.sml; do not edit.</sub>
