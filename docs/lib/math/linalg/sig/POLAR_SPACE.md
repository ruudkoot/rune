# signature POLAR_SPACE

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **POLAR_SPACE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 39 of 39 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/polar\_space\_sig.sml](../../../../../lib/math/linalg/polar_space_sig.sml) |

## Synopsis

```sml
signature POLAR_SPACE
structure PolarSpace :> POLAR_SPACE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PolarSpace`](../str/PolarSpace.md) | Reflexive sesquilinear and quadratic forms (polar spaces) over arbitrary exact fields `'a RingCtx.field_ctx`, including characteristic-2 quadratic forms, Arf invariants, Witt decompositions, standard-form transforms, and isometry tests (Magma V2.30 Chapter `H30`). | [lib/math/linalg/polar\_space.sml](../../../../../lib/math/linalg/polar_space.sml) |

Reflexive sesquilinear and quadratic forms (polar spaces) over arbitrary
exact fields `'a RingCtx.field_ctx`, including full characteristic-2 support
with quadratic forms `Q(u + v) = Q(u) + Q(v) + B(u, v)` and Arf invariants.

Supports symplectic, unitary (Hermitian with field involution), symmetric
orthogonal, and quadratic orthogonal forms; bilinear and singular radicals;
Witt decomposition (radical, hyperbolic pairs, anisotropic core); Witt index;
hyperbolic bases; maximal totally isotropic/singular subspaces; Magma
standard-form transformation matrices (`P * M * sigma(P)^T = S`); and
isometry verification and finite-field orthogonal form type ([`Plus`](#con-plus), [`Minus`](#con-minus),
[`Zero`](#con-zero)).

**Equivalents** Magma V2.30 `H30` (`SymplecticSpace`, `UnitarySpace`,
`QuadraticSpace`, `Radical`, `IsNondegenerate`, `IsIsotropic`,
`IsTotallyIsotropic`, `IsSingular`, `HyperbolicSplitting`, `WittIndex`,
`TransformForm`, `IsIsometry`, `FormType`, `ArfInvariant`).

## Contents

[Types](#types) &middot;
[Construction](#construction) &middot;
[Inspection and form evaluation](#inspection-and-form-evaluation) &middot;
[Radicals, isotropy, singularity, and orthogonality](#radicals-isotropy-singularity-and-orthogonality) &middot;
[Witt decomposition, Arf invariant, standard form, and isometries](#witt-decomposition-arf-invariant-standard-form-and-isometries)

## Interface

<pre>
signature POLAR_SPACE =
sig
  datatype <a href="#type-form_kind">form_kind</a> =
      <a href="#con-symplectic">Symplectic</a>
    | <a href="#con-unitary">Unitary</a>
    | <a href="#con-orthogonalsym">OrthogonalSym</a>
    | <a href="#con-orthogonalquad">OrthogonalQuad</a>
  datatype <a href="#type-orth_type">orth_type</a> =
      <a href="#con-plus">Plus</a>
    | <a href="#con-minus">Minus</a>
    | <a href="#con-zero">Zero</a>
  type 'a <a href="#type-t">t</a>
  type 'a <a href="#type-witt_decomp">witt_decomp</a> = {
    <a href="#fld-witt_decomp.radical">radical</a> : 'a vector vector,
    <a href="#fld-witt_decomp.hyperbolicpairs">hyperbolicPairs</a> : ('a vector * 'a vector) list,
    <a href="#fld-witt_decomp.anisotropic">anisotropic</a> : 'a vector vector
  }
  val <a href="#val-symplectic">symplectic</a> : 'a RingCtx.field_ctx * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-unitary">unitary</a> : 'a RingCtx.field_ctx * ('a -&gt; 'a) * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-orthogonalsym">orthogonalSym</a> : 'a RingCtx.field_ctx * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-orthogonalquad">orthogonalQuad</a> : 'a RingCtx.field_ctx * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-symplecticfinite">symplecticFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-unitaryfinite">unitaryFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-orthogonalsymfinite">orthogonalSymFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-orthogonalquadfinite">orthogonalQuadFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a t
  val <a href="#val-orthogonalrat">orthogonalRat</a> : RatMat.t -&gt; Rational.t t
  val <a href="#val-kind">kind</a> : 'a t -&gt; form_kind
  val <a href="#val-field">field</a> : 'a t -&gt; 'a RingCtx.field_ctx
  val <a href="#val-dimension">dimension</a> : 'a t -&gt; int
  val <a href="#val-grammatrix">gramMatrix</a> : 'a t -&gt; 'a MatCtx.mat
  val <a href="#val-quadmatrix">quadMatrix</a> : 'a t -&gt; 'a MatCtx.mat
  val <a href="#val-evalbilinear">evalBilinear</a> : 'a t * 'a vector * 'a vector -&gt; 'a
  val <a href="#val-evalquad">evalQuad</a> : 'a t * 'a vector -&gt; 'a
  val <a href="#val-bilinearradical">bilinearRadical</a> : 'a t -&gt; 'a VecSpace.t
  val <a href="#val-radical">radical</a> : 'a t -&gt; 'a VecSpace.t
  val <a href="#val-isnondegenerate">isNondegenerate</a> : 'a t -&gt; bool
  val <a href="#val-issingular">isSingular</a> : 'a t -&gt; bool
  val <a href="#val-isisotropicvec">isIsotropicVec</a> : 'a t * 'a vector -&gt; bool
  val <a href="#val-issingularvec">isSingularVec</a> : 'a t * 'a vector -&gt; bool
  val <a href="#val-isisotropic">isIsotropic</a> : 'a t -&gt; bool
  val <a href="#val-istotallyisotropic">isTotallyIsotropic</a> : 'a t * 'a VecSpace.t -&gt; bool
  val <a href="#val-istotallysingular">isTotallySingular</a> : 'a t * 'a VecSpace.t -&gt; bool
  val <a href="#val-orthcomplement">orthComplement</a> : 'a t * 'a VecSpace.t -&gt; 'a VecSpace.t
  val <a href="#val-wittdecomposition">wittDecomposition</a> : 'a t -&gt; 'a witt_decomp
  val <a href="#val-wittindex">wittIndex</a> : 'a t -&gt; int
  val <a href="#val-hyperbolicbasis">hyperbolicBasis</a> : 'a t -&gt; ('a vector * 'a vector) list
  val <a href="#val-maximaltotallyisotropic">maximalTotallyIsotropic</a> : 'a t -&gt; 'a VecSpace.t
  val <a href="#val-arfinvariantopt">arfInvariantOpt</a> : 'a t -&gt; int option
  val <a href="#val-formtype">formType</a> : 'a t -&gt; orth_type
  val <a href="#val-transformform">transformForm</a> : 'a t -&gt; {
    <a href="#fld-transformform.transform">transform</a> : 'a MatCtx.mat,
    <a href="#fld-transformform.standardform">standardForm</a> : 'a MatCtx.mat,
    <a href="#fld-transformform.formtypeopt">formTypeOpt</a> : orth_type option
  }
  val <a href="#val-isisometry">isIsometry</a> : 'a t * 'a MatCtx.mat -&gt; bool
  val <a href="#val-isisometrybetween">isIsometryBetween</a> : 'a t * 'a t * 'a MatCtx.mat -&gt; bool
end
</pre>

## Types

### <a name="type-form_kind"></a>`form_kind`

```sml
datatype form_kind =
    Symplectic
  | Unitary
  | OrthogonalSym
  | OrthogonalQuad
```

Classification of reflexive sesquilinear and quadratic forms.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-symplectic"></a>`Symplectic` |  | Alternating bilinear form `B(u, v) = u * M * v^T`, `B(v, v) = 0`. |
| <a name="con-unitary"></a>`Unitary` |  | Hermitian sesquilinear form `B(u, v) = u * M * sigma(v)^T`, `M^T = sigma(M)`. |
| <a name="con-orthogonalsym"></a>`OrthogonalSym` |  | Symmetric bilinear form `B(u, v) = u * M * v^T`, `M^T = M`. |
| <a name="con-orthogonalquad"></a>`OrthogonalQuad` |  | Quadratic form `Q(v) = v * A * v^T` with polar `B(u, v) = u * (A + A^T) * v^T`. |

### <a name="type-orth_type"></a>`orth_type`

```sml
datatype orth_type =
    Plus
  | Minus
  | Zero
```

Orthogonal form type classification over finite fields (and split/parabolic spaces).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-plus"></a>`Plus` |  | Hyperbolic even-dimensional orthogonal form (anisotropic core dim `0`). |
| <a name="con-minus"></a>`Minus` |  | Elliptic even-dimensional orthogonal form (anisotropic core dim `2`). |
| <a name="con-zero"></a>`Zero` |  | Parabolic odd-dimensional orthogonal form (anisotropic core dim `1`). |

### <a name="type-t"></a>`t`

```sml
type 'a t
```

Polar space carrying a reflexive sesquilinear or quadratic form on `K^n`.

### <a name="type-witt_decomp"></a>`witt_decomp`

```sml
type 'a witt_decomp = {
  radical : 'a vector vector,
  hyperbolicPairs : ('a vector * 'a vector) list,
  anisotropic : 'a vector vector
}
```

Witt decomposition `V = radical (+) (sum_i <e_i, f_i>) (+) anisotropic` into mutually orthogonal summands.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-witt_decomp.radical"></a>`radical` | `'a vector vector` | Basis vectors of the radical `Rad(Q)` (or `Rad(B)`). |
| <a name="fld-witt_decomp.hyperbolicpairs"></a>`hyperbolicPairs` | `('a vector * 'a vector) list` | Orthogonal hyperbolic pairs `(e_i, f_i)` with `B(e_i, f_i) = 1`. |
| <a name="fld-witt_decomp.anisotropic"></a>`anisotropic` | `'a vector vector` | Basis vectors of the anisotropic core orthogonal to all other summands. |

## Construction

### <a name="val-symplectic"></a>`symplectic`

```sml
val symplectic : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a t
```

`symplectic (ctx, mat)` constructs a symplectic space from skew-symmetric alternating matrix `mat`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mat` is not alternating (`M^T = -M`, zero diagonal).

**Equivalents** Magma V2.30 `SymplecticSpace`.

### <a name="val-unitary"></a>`unitary`

```sml
val unitary : 'a RingCtx.field_ctx * ('a -> 'a) * 'a MatCtx.mat -> 'a t
```

`unitary (ctx, sigma, mat)` constructs a Hermitian space with field involution `sigma` and Hermitian `mat`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mat` fails `M^T = sigma(M)`.

**Equivalents** Magma V2.30 `UnitarySpace`.

### <a name="val-orthogonalsym"></a>`orthogonalSym`

```sml
val orthogonalSym : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a t
```

`orthogonalSym (ctx, mat)` constructs a symmetric bilinear orthogonal space from symmetric `mat`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mat` is not symmetric.

**Equivalents** Magma V2.30 `QuadraticSpace`.

### <a name="val-orthogonalquad"></a>`orthogonalQuad`

```sml
val orthogonalQuad : 'a RingCtx.field_ctx * 'a MatCtx.mat -> 'a t
```

`orthogonalQuad (ctx, mat)` constructs a quadratic space `Q(v) = v * mat * v^T` (valid in all characteristics including `2`).

The matrix `mat` is canonicalized to its equivalent upper-triangular form while preserving `Q(v)` identically.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `mat` is non-square.

**Equivalents** Magma V2.30 `QuadraticSpace`.

### <a name="val-symplecticfinite"></a>`symplecticFinite`

```sml
val symplecticFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a t
```

`symplecticFinite (ffCtx, mat)` constructs a symplectic space over finite field `ffCtx`.

### <a name="val-unitaryfinite"></a>`unitaryFinite`

```sml
val unitaryFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a t
```

`unitaryFinite (ffCtx, mat)` constructs a Hermitian space over `F_{q^2}` using the canonical Frobenius involution `x |-> x^q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `#degree ffCtx` is odd or `mat` is not Hermitian.

### <a name="val-orthogonalsymfinite"></a>`orthogonalSymFinite`

```sml
val orthogonalSymFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a t
```

`orthogonalSymFinite (ffCtx, mat)` constructs a symmetric orthogonal space over finite field `ffCtx`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mat` is not symmetric.

### <a name="val-orthogonalquadfinite"></a>`orthogonalQuadFinite`

```sml
val orthogonalQuadFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a t
```

`orthogonalQuadFinite (ffCtx, mat)` constructs a quadratic orthogonal space over finite field `ffCtx` (including char `2`).

### <a name="val-orthogonalrat"></a>`orthogonalRat`

```sml
val orthogonalRat : RatMat.t -> Rational.t t
```

`orthogonalRat mat` constructs a rational orthogonal space over `Q` with full [`QuadForm.solve`](../sig/QUAD_FORM.md#val-solve)\-backed Witt splitting.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `mat` is not symmetric.

## Inspection and form evaluation

### <a name="val-kind"></a>`kind`

```sml
val kind : 'a t -> form_kind
```

`kind p` returns the [`form_kind`](#type-form_kind) of `p`.

### <a name="val-field"></a>`field`

```sml
val field : 'a t -> 'a RingCtx.field_ctx
```

`field p` returns the underlying [`RingCtx.field_ctx`](../../algebra/sig/RING_CTX.md#type-field_ctx) of `p`.

### <a name="val-dimension"></a>`dimension`

```sml
val dimension : 'a t -> int
```

`dimension p` returns the ambient dimension `n` of `p`.

### <a name="val-grammatrix"></a>`gramMatrix`

```sml
val gramMatrix : 'a t -> 'a MatCtx.mat
```

`gramMatrix p` returns the bilinear Gram matrix `B` (`A + A^T` for [`OrthogonalQuad`](#con-orthogonalquad)).

### <a name="val-quadmatrix"></a>`quadMatrix`

```sml
val quadMatrix : 'a t -> 'a MatCtx.mat
```

`quadMatrix p` returns the canonical upper-triangular quadratic matrix `A` (for [`OrthogonalQuad`](#con-orthogonalquad)) or `gramMatrix p`.

### <a name="val-evalbilinear"></a>`evalBilinear`

```sml
val evalBilinear : 'a t * 'a vector * 'a vector -> 'a
```

`evalBilinear (p, u, v)` evaluates the sesquilinear/bilinear form `B(u, v)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `u` or `v` has wrong length.

### <a name="val-evalquad"></a>`evalQuad`

```sml
val evalQuad : 'a t * 'a vector -> 'a
```

`evalQuad (p, v)` evaluates `Q(v)` for [`OrthogonalQuad`](#con-orthogonalquad), `(1/2)*B(v, v)` for odd-char [`OrthogonalSym`](#con-orthogonalsym), or `B(v, v)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) for char-2 [`OrthogonalSym`](#con-orthogonalsym) where `1/2` does not exist.

## Radicals, isotropy, singularity, and orthogonality

### <a name="val-bilinearradical"></a>`bilinearRadical`

```sml
val bilinearRadical : 'a t -> 'a VecSpace.t
```

`bilinearRadical p` returns `Rad(B) = {v : B(v, w) = 0 for all w}` as a [`VecSpace.t`](../sig/VEC_SPACE.md#type-t).

**Equivalents** Magma V2.30 `Radical`.

### <a name="val-radical"></a>`radical`

```sml
val radical : 'a t -> 'a VecSpace.t
```

`radical p` returns `Rad(Q) = {v in Rad(B) : Q(v) = 0}` for [`OrthogonalQuad`](#con-orthogonalquad), or `Rad(B)` for bilinear forms.

**Equivalents** Magma V2.30 `Radical`, `SingularRadical`.

### <a name="val-isnondegenerate"></a>`isNondegenerate`

```sml
val isNondegenerate : 'a t -> bool
```

`isNondegenerate p` returns `true` iff `bilinearRadical p` has dimension `0`.

**Equivalents** Magma V2.30 `IsNondegenerate`.

### <a name="val-issingular"></a>`isSingular`

```sml
val isSingular : 'a t -> bool
```

`isSingular p` returns `true` iff `radical p` has positive dimension (false for odd-dim char-2 nonsingular parabolic forms).

**Equivalents** Magma V2.30 `IsSingular`.

### <a name="val-isisotropicvec"></a>`isIsotropicVec`

```sml
val isIsotropicVec : 'a t * 'a vector -> bool
```

`isIsotropicVec (p, v)` returns `true` iff `v` is nonzero and `B(v, v) = 0` (`Q(v) = 0` for [`OrthogonalQuad`](#con-orthogonalquad)).

### <a name="val-issingularvec"></a>`isSingularVec`

```sml
val isSingularVec : 'a t * 'a vector -> bool
```

`isSingularVec (p, v)` returns `true` iff `v` is nonzero and `Q(v) = 0` (`B(v, v) = 0` for non-quadratic forms).

### <a name="val-isisotropic"></a>`isIsotropic`

```sml
val isIsotropic : 'a t -> bool
```

`isIsotropic p` returns `true` iff `p` contains a nonzero isotropic/singular vector.

**Equivalents** Magma V2.30 `IsIsotropic`.

### <a name="val-istotallyisotropic"></a>`isTotallyIsotropic`

```sml
val isTotallyIsotropic : 'a t * 'a VecSpace.t -> bool
```

`isTotallyIsotropic (p, sub)` returns `true` iff `B(u, w) = 0` for all `u, w` in `sub`.

**Equivalents** Magma V2.30 `IsTotallyIsotropic`.

### <a name="val-istotallysingular"></a>`isTotallySingular`

```sml
val isTotallySingular : 'a t * 'a VecSpace.t -> bool
```

`isTotallySingular (p, sub)` returns `true` iff `Q` vanishes identically on `sub` (implies [`isTotallyIsotropic`](#val-istotallyisotropic)).

**Equivalents** Magma V2.30 `IsTotallySingular`.

### <a name="val-orthcomplement"></a>`orthComplement`

```sml
val orthComplement : 'a t * 'a VecSpace.t -> 'a VecSpace.t
```

`orthComplement (p, sub)` computes `{x in V : B(x, u) = 0 for all u in sub}` respecting any unitary involution.

**Equivalents** Magma V2.30 `OrthogonalComplement`.

## Witt decomposition, Arf invariant, standard form, and isometries

### <a name="val-wittdecomposition"></a>`wittDecomposition`

```sml
val wittDecomposition : 'a t -> 'a witt_decomp
```

`wittDecomposition p` splits `p` into orthogonal radical, hyperbolic pairs `(e_i, f_i)`, and anisotropic core.

**Equivalents** Magma V2.30 `HyperbolicSplitting`.

### <a name="val-wittindex"></a>`wittIndex`

```sml
val wittIndex : 'a t -> int
```

`wittIndex p` returns the number of orthogonal hyperbolic planes in `wittDecomposition p`.

**Equivalents** Magma V2.30 `WittIndex`.

### <a name="val-hyperbolicbasis"></a>`hyperbolicBasis`

```sml
val hyperbolicBasis : 'a t -> ('a vector * 'a vector) list
```

`hyperbolicBasis p` returns the hyperbolic pairs `[(e_1, f_1), ..., (e_m, f_m)]` of `wittDecomposition p`.

**Equivalents** Magma V2.30 `HyperbolicSplitting`.

### <a name="val-maximaltotallyisotropic"></a>`maximalTotallyIsotropic`

```sml
val maximalTotallyIsotropic : 'a t -> 'a VecSpace.t
```

`maximalTotallyIsotropic p` returns a maximal totally isotropic/singular subspace of dimension `dim(radical) + wittIndex`.

### <a name="val-arfinvariantopt"></a>`arfInvariantOpt`

```sml
val arfInvariantOpt : 'a t -> int option
```

`arfInvariantOpt p` returns `SOME 0` or `SOME 1` for a nonsingular even-dim char-2 finite quadratic space, else `NONE`.

**Equivalents** Magma V2.30 `ArfInvariant`.

### <a name="val-formtype"></a>`formType`

```sml
val formType : 'a t -> orth_type
```

`formType p` returns [`Plus`](#con-plus), [`Minus`](#con-minus), or [`Zero`](#con-zero) for an orthogonal form whose anisotropic core has dimension `<= 2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) for non-orthogonal forms or anisotropic dimension `> 2`.

**Equivalents** Magma V2.30 `FormType`.

### <a name="val-transformform"></a>`transformForm`

```sml
val transformForm : 'a t -> {
  transform : 'a MatCtx.mat,
  standardForm : 'a MatCtx.mat,
  formTypeOpt : orth_type option
}
```

`transformForm p` returns invertible row-basis change `transform` putting `p` into Magma anti-diagonal `standardForm`.

Satisfies `transform * M * sigma(transform)^T = standardForm` (and quadratic congruence for [`OrthogonalQuad`](#con-orthogonalquad)).

**Equivalents** Magma V2.30 `TransformForm`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformform.transform"></a>`transform` | `'a MatCtx.mat` |  |
| <a name="fld-transformform.standardform"></a>`standardForm` | `'a MatCtx.mat` |  |
| <a name="fld-transformform.formtypeopt"></a>`formTypeOpt` | `orth_type option` |  |

### <a name="val-isisometry"></a>`isIsometry`

```sml
val isIsometry : 'a t * 'a MatCtx.mat -> bool
```

`isIsometry (p, mat)` returns `true` iff `mat` is invertible and preserves the form of `p` (`mat * M * sigma(mat)^T = M`).

**Equivalents** Magma V2.30 `IsIsometry`.

### <a name="val-isisometrybetween"></a>`isIsometryBetween`

```sml
val isIsometryBetween : 'a t * 'a t * 'a MatCtx.mat -> bool
```

`isIsometryBetween (p1, p2, mat)` returns `true` iff `mat` is an invertible isometry from `p1` to `p2`.

**Equivalents** Magma V2.30 `IsIsometry`.

---

<sub>Generated by runedoc from lib/math/linalg/polar\_space\_sig.sml; do not edit.</sub>
