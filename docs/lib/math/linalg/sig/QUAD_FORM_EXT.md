# signature QUAD_FORM_EXT

[Linear Algebra](../README.md) &rsaquo; Mathematics &rsaquo; **QUAD_FORM_EXT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 20 of 20 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/quad\_form\_ext\_sig.sml](../../../../../lib/math/linalg/quad_form_ext_sig.sml) |

## Synopsis

```sml
signature QUAD_FORM_EXT
structure QuadFormExt :> QUAD_FORM_EXT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuadFormExt`](../str/QuadFormExt.md) | Quadratic forms over finite fields `F_q` (odd char diagonalization and char-2 canonical form / Arf invariant), local fields `Q_p` and `R`, and global rational field `Q` (Hasse-Witt invariants, Witt invariants, Hasse-Minkowski local-global isometry, isotropy, and Witt decomposition). | [lib/math/linalg/quad\_form\_ext.sml](../../../../../lib/math/linalg/quad_form_ext.sml) |

Quadratic forms over finite fields `F_q` (including characteristic 2 and Arf
invariants), local fields `Q_p` and `R`, and the rational field `Q`
following Magma V2.30 Chapter `H34`.

Uses Rune's global Magma/GAP row-vector convention: congruence acts as
`P * M * P^T`, quadratic evaluation is `Q(v) = v * A * v^T`, and local
Hasse-Witt and Witt invariants follow Serre / Lam / Magma conventions.

**Equivalents** Magma V2.30 `H34` (`OrthogonalizeGram`, `ArfInvariant`,
`WittIndex`, `IsotropicSubspace`, `HasseMinkowskiInvariant`,
`WittInvariant`, `IsLocallyIsometric`, `IsIsometric`, `IsIsotropic`,
`HyperbolicSplitting`); PARI/GP `qfgaussred`, `qfsolve`.

## Contents

[Types](#types) &middot;
[Quadratic forms over finite fields \`F\_q\`](#quadratic-forms-over-finite-fields-fq) &middot;
[Quadratic forms over \`Q\_p\`, \`R\`, and \`Q\`](#quadratic-forms-over-qp-r-and-q)

## Interface

<pre>
signature QUAD_FORM_EXT =
sig
  type 'a <a href="#type-diag_result">diag_result</a> = {
    <a href="#fld-diag_result.transform">transform</a> : 'a MatCtx.mat,
    <a href="#fld-diag_result.diag">diag</a> : 'a vector
  }
  type 'a <a href="#type-char2_canonical">char2_canonical</a> = {
    <a href="#fld-char2_canonical.transform">transform</a> : 'a MatCtx.mat,
    <a href="#fld-char2_canonical.hyperbolicpairs">hyperbolicPairs</a> : int,
    <a href="#fld-char2_canonical.anisocore">anisoCore</a> : 'a MatCtx.mat,
    <a href="#fld-char2_canonical.radicaldim">radicalDim</a> : int,
    <a href="#fld-char2_canonical.canonicalform">canonicalForm</a> : 'a MatCtx.mat,
    <a href="#fld-char2_canonical.arfinvariant">arfInvariant</a> : int option
  }
  type <a href="#type-rat_diag_result">rat_diag_result</a> = {
    <a href="#fld-rat_diag_result.transform">transform</a> : RatMat.t,
    <a href="#fld-rat_diag_result.diag">diag</a> : Rational.t vector
  }
  val <a href="#val-diagonalizefinite">diagonalizeFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a diag_result
  val <a href="#val-char2canonicalfinite">char2CanonicalFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a char2_canonical
  val <a href="#val-arfinvariantfinite">arfInvariantFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; int
  val <a href="#val-wittindexfinite">wittIndexFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; int
  val <a href="#val-isotropicvectorfinite">isotropicVectorFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a vector option
  val <a href="#val-isisometricfinite">isIsometricFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat * 'a MatCtx.mat -&gt; bool
  val <a href="#val-diagonalizerat">diagonalizeRat</a> : RatMat.t -&gt; rat_diag_result
  val <a href="#val-hassewittinvariant">hasseWittInvariant</a> : RatMat.t * IntInf.int option -&gt; int
  val <a href="#val-wittinvariant">wittInvariant</a> : RatMat.t * IntInf.int option -&gt; int
  val <a href="#val-ramifiedprimes">ramifiedPrimes</a> : RatMat.t -&gt; IntInf.int list
  val <a href="#val-isisometricpadic">isIsometricPadic</a> : RatMat.t * RatMat.t * IntInf.int option -&gt; bool
  val <a href="#val-isisometricrat">isIsometricRat</a> : RatMat.t * RatMat.t -&gt; bool
  val <a href="#val-isisotropicpadic">isIsotropicPadic</a> : RatMat.t * IntInf.int option -&gt; bool
  val <a href="#val-isisotropicrat">isIsotropicRat</a> : RatMat.t -&gt; bool
  val <a href="#val-wittindexrat">wittIndexRat</a> : RatMat.t -&gt; int
  val <a href="#val-isotropicsubspacerat">isotropicSubspaceRat</a> : RatMat.t -&gt; Rational.t VecSpace.t
  val <a href="#val-wittdecompositionrat">wittDecompositionRat</a> : RatMat.t -&gt; Rational.t PolarSpace.witt_decomp
end
</pre>

## Types

### <a name="type-diag_result"></a>`diag_result`

```sml
type 'a diag_result = {
  transform : 'a MatCtx.mat,
  diag : 'a vector
}
```

Congruence diagonalization `transform * M * transform^T = diag(diag)` over a finite field.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-diag_result.transform"></a>`transform` | `'a MatCtx.mat` | Invertible row-basis change matrix `P`. |
| <a name="fld-diag_result.diag"></a>`diag` | `'a vector` | Diagonal entries `[d_0, ..., d_{n-1}]` of `P * M * P^T`. |

### <a name="type-char2_canonical"></a>`char2_canonical`

```sml
type 'a char2_canonical = {
  transform : 'a MatCtx.mat,
  hyperbolicPairs : int,
  anisoCore : 'a MatCtx.mat,
  radicalDim : int,
  canonicalForm : 'a MatCtx.mat,
  arfInvariant : int option
}
```

Canonical block decomposition of a characteristic-2 quadratic form `Q(v) = v * A * v^T`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-char2_canonical.transform"></a>`transform` | `'a MatCtx.mat` | Invertible matrix `P` realizing the quadratic congruence. |
| <a name="fld-char2_canonical.hyperbolicpairs"></a>`hyperbolicPairs` | `int` | Number of orthogonal hyperbolic planes `x*y`. |
| <a name="fld-char2_canonical.anisocore"></a>`anisoCore` | `'a MatCtx.mat` | Upper-triangular anisotropic core (`0x0`, `1x1`, or `2x2`). |
| <a name="fld-char2_canonical.radicaldim"></a>`radicalDim` | `int` | Dimension of the singular radical `Rad(Q)`. |
| <a name="fld-char2_canonical.canonicalform"></a>`canonicalForm` | `'a MatCtx.mat` | Canonical upper-triangular matrix congruent to `A` via `P`. |
| <a name="fld-char2_canonical.arfinvariant"></a>`arfInvariant` | `int option` | `SOME 0` or `SOME 1` if nonsingular even-dimensional, else `NONE`. |

### <a name="type-rat_diag_result"></a>`rat_diag_result`

```sml
type rat_diag_result = {
  transform : RatMat.t,
  diag : Rational.t vector
}
```

Congruence diagonalization `transform * G * transform^T = diag(diag)` over `Q`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rat_diag_result.transform"></a>`transform` | `RatMat.t` | Invertible rational row-basis change matrix `P`. |
| <a name="fld-rat_diag_result.diag"></a>`diag` | `Rational.t vector` | Diagonal entries `[d_0, ..., d_{n-1}]` of `P * G * P^T`. |

## Quadratic forms over finite fields \`F\_q\`

### <a name="val-diagonalizefinite"></a>`diagonalizeFinite`

```sml
val diagonalizeFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a diag_result
```

`diagonalizeFinite (ffCtx, mat)` diagonalizes symmetric `mat` over odd-characteristic finite field `ffCtx`.

Returns `{transform, diag}` with invertible `transform` satisfying
`transform * mat * transform^T = diag(diag)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ffCtx` has characteristic `2` or `mat` is not symmetric, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `OrthogonalizeGram`.

### <a name="val-char2canonicalfinite"></a>`char2CanonicalFinite`

```sml
val char2CanonicalFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a char2_canonical
```

`char2CanonicalFinite (ffCtx, mat)` puts a char-2 quadratic form `Q(v) = v * mat * v^T` into canonical hyperbolic-plus-anisotropic form.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `ffCtx` does not have characteristic `2`, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `HyperbolicSplitting`, `ArfInvariant`.

### <a name="val-arfinvariantfinite"></a>`arfInvariantFinite`

```sml
val arfInvariantFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> int
```

`arfInvariantFinite (ffCtx, mat)` computes the Arf invariant (`0` or `1`) of a nonsingular even-dimensional char-2 quadratic form.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if characteristic is not `2`, dimension is odd, or the form is singular, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `ArfInvariant`.

### <a name="val-wittindexfinite"></a>`wittIndexFinite`

```sml
val wittIndexFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> int
```

`wittIndexFinite (ffCtx, mat)` returns the Witt index of the quadratic form `Q(v) = v * mat * v^T` over `ffCtx` (all characteristics).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `mat` is non-square.

**Equivalents** Magma V2.30 `WittIndex`.

### <a name="val-isotropicvectorfinite"></a>`isotropicVectorFinite`

```sml
val isotropicVectorFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a vector option
```

`isotropicVectorFinite (ffCtx, mat)` returns a nonzero vector `v` with `v * mat * v^T = 0`, or `NONE` if anisotropic.

Guaranteed to return `SOME v` whenever dimension `>= 3` by Chevalley-Warning (works in all characteristics including `2`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if `mat` is non-square.

**Equivalents** Magma V2.30 `IsotropicSubspace`, `IsIsotropic`.

### <a name="val-isisometricfinite"></a>`isIsometricFinite`

```sml
val isIsometricFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat * 'a MatCtx.mat -> bool
```

`isIsometricFinite (ffCtx, m1, m2)` tests whether quadratic forms `v * m1 * v^T` and `v * m2 * v^T` are isometric over `ffCtx`.

Handles both odd characteristic and characteristic `2`, including degenerate and singular forms.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` if either matrix is non-square.

**Equivalents** Magma V2.30 `IsIsometric`.

## Quadratic forms over \`Q\_p\`, \`R\`, and \`Q\`

### <a name="val-diagonalizerat"></a>`diagonalizeRat`

```sml
val diagonalizeRat : RatMat.t -> rat_diag_result
```

`diagonalizeRat g` computes rational congruence diagonalization `{transform, diag}` with `transform * g * transform^T = diag(diag)`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `g` is not symmetric, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `OrthogonalizeGram`; PARI/GP `qfgaussred`.

### <a name="val-hassewittinvariant"></a>`hasseWittInvariant`

```sml
val hasseWittInvariant : RatMat.t * IntInf.int option -> int
```

`hasseWittInvariant (g, pOpt)` computes Serre's Hasse-Witt invariant `prod_{i<j} (a_i, a_j)_v` in `{~1, 1}` at prime `p` or `oo` (`NONE`).

Satisfies the Hilbert product formula `prod_v hasseWittInvariant (g, v) = 1` over all places `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `g` is degenerate, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if asymmetric or `p` is not prime, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `HasseMinkowskiInvariant`.

### <a name="val-wittinvariant"></a>`wittInvariant`

```sml
val wittInvariant : RatMat.t * IntInf.int option -> int
```

`wittInvariant (g, pOpt)` computes the Witt invariant in `{~1, 1}` (Clifford algebra class in `Br_2(Q_v)`, invariant under adding hyperbolic planes).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `g` is degenerate, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if asymmetric or `p` is not prime, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `WittInvariant`.

### <a name="val-ramifiedprimes"></a>`ramifiedPrimes`

```sml
val ramifiedPrimes : RatMat.t -> IntInf.int list
```

`ramifiedPrimes g` returns all finite primes `p` where `hasseWittInvariant (g, SOME p) = ~1` in ascending order.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `g` is degenerate, [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if asymmetric, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `HasseMinkowskiInvariant`.

### <a name="val-isisometricpadic"></a>`isIsometricPadic`

```sml
val isIsometricPadic : RatMat.t * RatMat.t * IntInf.int option -> bool
```

`isIsometricPadic (g1, g2, pOpt)` tests whether symmetric rational forms `g1` and `g2` are isometric over `Q_p` (`SOME p`) or `R` (`NONE`).

Handles degenerate forms by comparing ranks and testing nondegenerate quotients.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if asymmetric or `p` is not prime, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `IsLocallyIsometric`.

### <a name="val-isisometricrat"></a>`isIsometricRat`

```sml
val isIsometricRat : RatMat.t * RatMat.t -> bool
```

`isIsometricRat (g1, g2)` tests global rational isometry via the Hasse-Minkowski local-global theorem.

Checks dimensions, ranks, Sylvester signature, rational squareclass of nondegenerate determinant, and all Hasse-Witt invariants.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if either matrix is asymmetric, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `IsIsometric`.

### <a name="val-isisotropicpadic"></a>`isIsotropicPadic`

```sml
val isIsotropicPadic : RatMat.t * IntInf.int option -> bool
```

`isIsotropicPadic (g, pOpt)` tests whether symmetric rational form `g` is isotropic over `Q_p` (`SOME p`) or `R` (`NONE`).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if asymmetric or `p` is not prime, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `IsLocallyIsotropic`.

### <a name="val-isisotropicrat"></a>`isIsotropicRat`

```sml
val isIsotropicRat : RatMat.t -> bool
```

`isIsotropicRat g` tests whether symmetric rational form `g` has a nonzero isotropic vector over `Q` via Hasse-Minkowski.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if asymmetric, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `IsIsotropic`; PARI/GP `qfsolve`.

### <a name="val-wittindexrat"></a>`wittIndexRat`

```sml
val wittIndexRat : RatMat.t -> int
```

`wittIndexRat g` returns the Witt index (number of hyperbolic planes in `wittDecompositionRat g`) over `Q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if asymmetric, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `WittIndex`.

### <a name="val-isotropicsubspacerat"></a>`isotropicSubspaceRat`

```sml
val isotropicSubspaceRat : RatMat.t -> Rational.t VecSpace.t
```

`isotropicSubspaceRat g` computes a maximal totally isotropic subspace of `g` over `Q` using [`QuadForm.solve`](../sig/QUAD_FORM.md#val-solve)\-backed splitting.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if asymmetric, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `IsotropicSubspace`.

### <a name="val-wittdecompositionrat"></a>`wittDecompositionRat`

```sml
val wittDecompositionRat : RatMat.t -> Rational.t PolarSpace.witt_decomp
```

`wittDecompositionRat g` computes the orthogonal Witt decomposition (radical, hyperbolic pairs, anisotropic core) of `g` over `Q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if asymmetric, or `DimensionMismatch` if non-square.

**Equivalents** Magma V2.30 `HyperbolicSplitting`.

---

<sub>Generated by runedoc from lib/math/linalg/quad\_form\_ext\_sig.sml; do not edit.</sub>
