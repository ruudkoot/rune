# signature MAGMA_QUAD_FORM

[Magma V2.30 Discrete Mathematics, Linear Algebra, Lattices, Combinatorics, Coding Theory, and Optimization Compatibility Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_QUAD_FORM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/discrete/magma\_lat\_quad\_sig.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad_sig.sml) |

## Synopsis

```sml
signature MAGMA_QUAD_FORM
structure MagmaQuadForm :> MAGMA_QUAD_FORM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaQuadForm`](../str/MagmaQuadForm.md) | Magma V2.30 typed Quadratic Forms compatibility facade (`H34`). | [lib/compat/magma/discrete/magma\_lat\_quad.sml](../../../../../lib/compat/magma/discrete/magma_lat_quad.sml) |

Magma V2.30 Quadratic Forms compatibility facade (`H34`).

**Equivalents** Magma V2.30 `H34` ([`OrthogonalizeGram`](#val-orthogonalizegram), [`ArfInvariant`](#val-arfinvariant),
[`WittIndex`](#val-wittindex), [`IsotropicSubspace`](#val-isotropicsubspace), [`HasseMinkowskiInvariant`](#val-hasseminkowskiinvariant),
[`WittInvariant`](#val-wittinvariant), [`IsLocallyIsometric`](#val-islocallyisometric), [`IsIsometric`](#val-isisometric), [`IsLocallyIsotropic`](#val-islocallyisotropic),
[`IsIsotropic`](#val-isisotropic), [`HyperbolicSplitting`](#val-hyperbolicsplitting)).

## Contents

[Evaluation, reduction, solving, and parametrization](#evaluation-reduction-solving-and-parametrization) &middot;
[Quadratic forms over finite fields \`F\_q\`](#quadratic-forms-over-finite-fields-fq) &middot;
[Quadratic forms over \`Q\_p\`, \`R\`, and \`Q\`](#quadratic-forms-over-qp-r-and-q)

## Interface

<pre>
signature MAGMA_QUAD_FORM =
sig
  type <a href="#type-solve_result">solve_result</a> = QuadForm.solve_result
  type 'a <a href="#type-diag_result">diag_result</a> = 'a QuadFormExt.diag_result
  type 'a <a href="#type-char2_canonical">char2_canonical</a> = 'a QuadFormExt.char2_canonical
  type <a href="#type-rat_diag_result">rat_diag_result</a> = QuadFormExt.rat_diag_result
  val <a href="#val-bilineareval">BilinearEval</a> : RatMat.t * Rational.t vector * Rational.t vector -&gt; Rational.t
  val <a href="#val-eval">Eval</a> : RatMat.t * Rational.t vector -&gt; Rational.t
  val <a href="#val-evalmatrix">EvalMatrix</a> : RatMat.t * RatMat.t -&gt; RatMat.t
  val <a href="#val-gaussreduction">GaussReduction</a> : RatMat.t -&gt; {<a href="#fld-gaussreduction.transform">transform</a> : RatMat.t, <a href="#fld-gaussreduction.diag">diag</a> : Rational.t vector}
  val <a href="#val-signature">Signature</a> : RatMat.t -&gt; int * int
  val <a href="#val-minimize">Minimize</a> : IntMat.t -&gt; {<a href="#fld-minimize.form">form</a> : IntMat.t, <a href="#fld-minimize.transform">transform</a> : RatMat.t, <a href="#fld-minimize.scale">scale</a> : IntInf.int}
  val <a href="#val-solve">Solve</a> : IntMat.t -&gt; solve_result
  val <a href="#val-parametrize">Parametrize</a> : IntMat.t * IntInf.int vector * bool -&gt; IntPoly.t vector
  val <a href="#val-orthogonalizegramfinite">OrthogonalizeGramFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a diag_result
  val <a href="#val-char2canonicalfinite">Char2CanonicalFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a char2_canonical
  val <a href="#val-arfinvariant">ArfInvariant</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; int
  val <a href="#val-wittindexfinite">WittIndexFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; int
  val <a href="#val-isotropicvectorfinite">IsotropicVectorFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -&gt; 'a vector option
  val <a href="#val-isisometricfinite">IsIsometricFinite</a> : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat * 'a MatCtx.mat -&gt; bool
  val <a href="#val-orthogonalizegram">OrthogonalizeGram</a> : RatMat.t -&gt; rat_diag_result
  val <a href="#val-hasseminkowskiinvariant">HasseMinkowskiInvariant</a> : RatMat.t * IntInf.int option -&gt; int
  val <a href="#val-wittinvariant">WittInvariant</a> : RatMat.t * IntInf.int option -&gt; int
  val <a href="#val-ramifiedprimes">RamifiedPrimes</a> : RatMat.t -&gt; IntInf.int list
  val <a href="#val-islocallyisometric">IsLocallyIsometric</a> : RatMat.t * RatMat.t * IntInf.int option -&gt; bool
  val <a href="#val-isisometric">IsIsometric</a> : RatMat.t * RatMat.t -&gt; bool
  val <a href="#val-islocallyisotropic">IsLocallyIsotropic</a> : RatMat.t * IntInf.int option -&gt; bool
  val <a href="#val-isisotropic">IsIsotropic</a> : RatMat.t -&gt; bool
  val <a href="#val-wittindex">WittIndex</a> : RatMat.t -&gt; int
  val <a href="#val-isotropicsubspace">IsotropicSubspace</a> : RatMat.t -&gt; Rational.t VecSpace.t
  val <a href="#val-hyperbolicsplitting">HyperbolicSplitting</a> : RatMat.t -&gt; Rational.t PolarSpace.witt_decomp
end
</pre>

### <a name="type-solve_result"></a>`solve_result`

```sml
type solve_result = QuadForm.solve_result
```

Isotropic solver outcome ([`QuadForm.solve_result`](../../../math/linalg/sig/QUAD_FORM.md#type-solve_result)).

### <a name="type-diag_result"></a>`diag_result`

```sml
type 'a diag_result = 'a QuadFormExt.diag_result
```

Finite-field congruence diagonalization (`'a QuadFormExt.diag_result`).

### <a name="type-char2_canonical"></a>`char2_canonical`

```sml
type 'a char2_canonical = 'a QuadFormExt.char2_canonical
```

Characteristic-2 canonical block form (`'a QuadFormExt.char2_canonical`).

### <a name="type-rat_diag_result"></a>`rat_diag_result`

```sml
type rat_diag_result = QuadFormExt.rat_diag_result
```

Rational congruence diagonalization ([`QuadFormExt.rat_diag_result`](../../../math/linalg/sig/QUAD_FORM_EXT.md#type-rat_diag_result)).

## Evaluation, reduction, solving, and parametrization

### <a name="val-bilineareval"></a>`BilinearEval`

```sml
val BilinearEval : RatMat.t * Rational.t vector * Rational.t vector -> Rational.t
```

`BilinearEval (g, x, y)` evaluates `x^T * g * y`.

### <a name="val-eval"></a>`Eval`

```sml
val Eval : RatMat.t * Rational.t vector -> Rational.t
```

`Eval (g, x)` evaluates the quadratic form `x^T * g * x`.

### <a name="val-evalmatrix"></a>`EvalMatrix`

```sml
val EvalMatrix : RatMat.t * RatMat.t -> RatMat.t
```

`EvalMatrix (g, xMat)` evaluates `xMat^T * g * xMat`.

### <a name="val-gaussreduction"></a>`GaussReduction`

```sml
val GaussReduction : RatMat.t -> {transform : RatMat.t, diag : Rational.t vector}
```

`GaussReduction g` computes Lagrange/Gauss diagonalization of symmetric `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gaussreduction.transform"></a>`transform` | `RatMat.t` |  |
| <a name="fld-gaussreduction.diag"></a>`diag` | `Rational.t vector` |  |

### <a name="val-signature"></a>`Signature`

```sml
val Signature : RatMat.t -> int * int
```

`Signature g` returns `(pos, neg)` Sylvester inertia of symmetric `g`.

### <a name="val-minimize"></a>`Minimize`

```sml
val Minimize : IntMat.t -> {form : IntMat.t, transform : RatMat.t, scale : IntInf.int}
```

`Minimize g` minimizes the determinant of symmetric integer matrix `g`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minimize.form"></a>`form` | `IntMat.t` |  |
| <a name="fld-minimize.transform"></a>`transform` | `RatMat.t` |  |
| <a name="fld-minimize.scale"></a>`scale` | `IntInf.int` |  |

### <a name="val-solve"></a>`Solve`

```sml
val Solve : IntMat.t -> solve_result
```

`Solve g` finds a rational isotropic vector or certifies a local Hasse obstruction.

### <a name="val-parametrize"></a>`Parametrize`

```sml
val Parametrize : IntMat.t * IntInf.int vector * bool -> IntPoly.t vector
```

`Parametrize (g, sol, degFlag)` parametrizes rational points on the ternary conic `x^T * g * x = 0`.

## Quadratic forms over finite fields \`F\_q\`

### <a name="val-orthogonalizegramfinite"></a>`OrthogonalizeGramFinite`

```sml
val OrthogonalizeGramFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a diag_result
```

`OrthogonalizeGramFinite (ffCtx, mat)` diagonalizes symmetric `mat` over odd-char `ffCtx`.

### <a name="val-char2canonicalfinite"></a>`Char2CanonicalFinite`

```sml
val Char2CanonicalFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a char2_canonical
```

`Char2CanonicalFinite (ffCtx, mat)` computes canonical hyperbolic-plus-anisotropic form in char `2`.

### <a name="val-arfinvariant"></a>`ArfInvariant`

```sml
val ArfInvariant : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> int
```

`ArfInvariant (ffCtx, mat)` computes the Arf invariant (`0` or `1`) of a nonsingular char-2 quadratic form.

### <a name="val-wittindexfinite"></a>`WittIndexFinite`

```sml
val WittIndexFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> int
```

`WittIndexFinite (ffCtx, mat)` returns the Witt index of `mat` over `ffCtx`.

### <a name="val-isotropicvectorfinite"></a>`IsotropicVectorFinite`

```sml
val IsotropicVectorFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat -> 'a vector option
```

`IsotropicVectorFinite (ffCtx, mat)` finds a nonzero isotropic vector over `ffCtx`, or `NONE`.

### <a name="val-isisometricfinite"></a>`IsIsometricFinite`

```sml
val IsIsometricFinite : 'a RingCtx.finite_field_ctx * 'a MatCtx.mat * 'a MatCtx.mat -> bool
```

`IsIsometricFinite (ffCtx, m1, m2)` tests quadratic-form isometry over `ffCtx`.

## Quadratic forms over \`Q\_p\`, \`R\`, and \`Q\`

### <a name="val-orthogonalizegram"></a>`OrthogonalizeGram`

```sml
val OrthogonalizeGram : RatMat.t -> rat_diag_result
```

`OrthogonalizeGram g` computes rational congruence diagonalization `{transform, diag}`.

### <a name="val-hasseminkowskiinvariant"></a>`HasseMinkowskiInvariant`

```sml
val HasseMinkowskiInvariant : RatMat.t * IntInf.int option -> int
```

`HasseMinkowskiInvariant (g, pOpt)` computes Serre's Hasse-Witt invariant at prime `p` or `oo` (`NONE`).

### <a name="val-wittinvariant"></a>`WittInvariant`

```sml
val WittInvariant : RatMat.t * IntInf.int option -> int
```

`WittInvariant (g, pOpt)` computes the local Witt invariant in `{~1, 1}` at `pOpt`.

### <a name="val-ramifiedprimes"></a>`RamifiedPrimes`

```sml
val RamifiedPrimes : RatMat.t -> IntInf.int list
```

`RamifiedPrimes g` returns all finite primes `p` where `HasseMinkowskiInvariant (g, SOME p) = ~1`.

### <a name="val-islocallyisometric"></a>`IsLocallyIsometric`

```sml
val IsLocallyIsometric : RatMat.t * RatMat.t * IntInf.int option -> bool
```

`IsLocallyIsometric (g1, g2, pOpt)` tests local isometry over `Q_p` (`SOME p`) or `R` (`NONE`).

### <a name="val-isisometric"></a>`IsIsometric`

```sml
val IsIsometric : RatMat.t * RatMat.t -> bool
```

`IsIsometric (g1, g2)` tests global rational isometry via the Hasse-Minkowski theorem.

### <a name="val-islocallyisotropic"></a>`IsLocallyIsotropic`

```sml
val IsLocallyIsotropic : RatMat.t * IntInf.int option -> bool
```

`IsLocallyIsotropic (g, pOpt)` tests local isotropy over `Q_p` or `R`.

### <a name="val-isisotropic"></a>`IsIsotropic`

```sml
val IsIsotropic : RatMat.t -> bool
```

`IsIsotropic g` tests whether `g` has a nonzero rational isotropic vector.

### <a name="val-wittindex"></a>`WittIndex`

```sml
val WittIndex : RatMat.t -> int
```

`WittIndex g` returns the Witt index of `g` over `Q`.

### <a name="val-isotropicsubspace"></a>`IsotropicSubspace`

```sml
val IsotropicSubspace : RatMat.t -> Rational.t VecSpace.t
```

`IsotropicSubspace g` computes a maximal totally isotropic subspace of `g` over `Q`.

### <a name="val-hyperbolicsplitting"></a>`HyperbolicSplitting`

```sml
val HyperbolicSplitting : RatMat.t -> Rational.t PolarSpace.witt_decomp
```

`HyperbolicSplitting g` computes the orthogonal Witt decomposition of `g` over `Q`.

---

<sub>Generated by runedoc from lib/compat/magma/discrete/magma\_lat\_quad\_sig.sml; do not edit.</sub>
