# signature GENUS1_MODEL

[Algebraic, Modular, and Shimura Curves](../README.md) &rsaquo; Mathematics &rsaquo; **GENUS1_MODEL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/math/curve/genus1\_model\_sig.sml](../../../../../lib/math/curve/genus1_model_sig.sml) |

## Synopsis

```sml
signature GENUS1_MODEL
structure Genus1Model :> GENUS1_MODEL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Genus1Model`](../str/Genus1Model.md) |  | [lib/math/curve/genus1\_model.sml](../../../../../lib/math/curve/genus1_model.sml) |

Tom Fisher's models of genus one curves of degrees `n = 2, 3, 4, 5`:
binary quartics, ternary cubics, intersections of two quadrics in `P^3`,
and `5x5` skew-symmetric linear matrices (Pfaffians in `P^4`).

Provides exact classical/Aronhold/Fisher invariants `(c4, c6, Delta)`,
covariant Hessians, Jacobian elliptic curves, equivalence testing,
Cremona-Fisher-Stoll prime-by-prime minimization and `SL_n(Z)` LLL
reduction, `n`\-covering maps `C -> E`, and constructors from [`Ell`](../str/Ell.md).

**Equivalents** Magma V2.30 H135 `GenusOneModel`, [`cInvariants`](#val-cinvariants), `Discriminant`,
`Hessian`, `Jacobian`, `IsEquivalent`, `Minimise`, `Reduce`, [`nCovering`](#val-ncovering),
`Double`, `Equations`.

## Contents

[Types](#types) &middot;
[Constructors and inspection](#constructors-and-inspection) &middot;
[Invariants, covariants, Jacobian, and covering maps](#invariants-covariants-jacobian-and-covering-maps) &middot;
[Cremona-Fisher-Stoll minimization and \`SL\_n(Z)\` reduction over \`Q\`](#cremona-fisher-stoll-minimization-and-slnz-reduction-over-q)

## Interface

<pre>
signature GENUS1_MODEL =
sig
  type 'a <a href="#type-deg2">deg2</a> = {
    <a href="#fld-deg2.a">a</a> : 'a,
    <a href="#fld-deg2.b">b</a> : 'a,
    <a href="#fld-deg2.c">c</a> : 'a,
    <a href="#fld-deg2.d">d</a> : 'a,
    <a href="#fld-deg2.e">e</a> : 'a
  }
  type 'a <a href="#type-deg3">deg3</a> = {
    <a href="#fld-deg3.a">a</a> : 'a,
    <a href="#fld-deg3.b">b</a> : 'a,
    <a href="#fld-deg3.c">c</a> : 'a,
    <a href="#fld-deg3.a2">a2</a> : 'a,
    <a href="#fld-deg3.a3">a3</a> : 'a,
    <a href="#fld-deg3.b1">b1</a> : 'a,
    <a href="#fld-deg3.b3">b3</a> : 'a,
    <a href="#fld-deg3.c1">c1</a> : 'a,
    <a href="#fld-deg3.c2">c2</a> : 'a,
    <a href="#fld-deg3.m">m</a> : 'a
  }
  type 'a <a href="#type-deg4">deg4</a> = {
    <a href="#fld-deg4.m1">m1</a> : 'a MatCtx.mat,
    <a href="#fld-deg4.m2">m2</a> : 'a MatCtx.mat
  }
  type 'a <a href="#type-deg5">deg5</a> = {
    <a href="#fld-deg5.mats">mats</a> : 'a MatCtx.mat vector
  }
  datatype 'a <a href="#type-model">model</a> =
      <a href="#con-deg2">Deg2</a> of 'a deg2
    | <a href="#con-deg3">Deg3</a> of 'a deg3
    | <a href="#con-deg4">Deg4</a> of 'a deg4
    | <a href="#con-deg5">Deg5</a> of 'a deg5
  type 'a <a href="#type-invariants">invariants</a> = {
    <a href="#fld-invariants.c4">c4</a> : 'a,
    <a href="#fld-invariants.c6">c6</a> : 'a,
    <a href="#fld-invariants.disc">disc</a> : 'a,
    <a href="#fld-invariants.j">j</a> : 'a
  }
  type 'a <a href="#type-transform">transform</a> = {
    <a href="#fld-transform.u">u</a> : 'a MatCtx.mat,
    <a href="#fld-transform.g">g</a> : 'a MatCtx.mat option,
    <a href="#fld-transform.scale">scale</a> : 'a
  }
  type <a href="#type-red_result">red_result</a> = {
    <a href="#fld-red_result.model">model</a> : Rational.t model,
    <a href="#fld-red_result.transform">transform</a> : Rational.t transform,
    <a href="#fld-red_result.invariants">invariants</a> : Rational.t invariants
  }
  val <a href="#val-degree">degree</a> : 'a model -&gt; int
  val <a href="#val-makedeg2">makeDeg2</a> : 'a * 'a * 'a * 'a * 'a -&gt; 'a model
  val <a href="#val-makedeg3">makeDeg3</a> : 'a deg3 -&gt; 'a model
  val <a href="#val-makedeg4">makeDeg4</a> : 'a RingCtx.field_ctx -&gt; 'a MatCtx.mat * 'a MatCtx.mat -&gt; 'a model
  val <a href="#val-makedeg5">makeDeg5</a> : 'a RingCtx.field_ctx -&gt; 'a MatCtx.mat vector -&gt; 'a model
  val <a href="#val-fromellipticcurve">fromEllipticCurve</a> : 'a RingCtx.field_ctx -&gt; int * 'a Ell.weierstrass -&gt; 'a model
  val <a href="#val-pencilquartic">pencilQuartic</a> : 'a RingCtx.field_ctx -&gt; 'a deg4 -&gt; 'a deg2
  val <a href="#val-pfaffians">pfaffians</a> : 'a RingCtx.field_ctx -&gt; 'a deg5 -&gt; 'a MatCtx.mat vector
  val <a href="#val-invariantsdeg2ij">invariantsDeg2IJ</a> : 'a RingCtx.field_ctx -&gt; 'a deg2 -&gt; {<a href="#fld-invariantsdeg2ij.i">i</a> : 'a, <a href="#fld-invariantsdeg2ij.j">j</a> : 'a, <a href="#fld-invariantsdeg2ij.disc">disc</a> : 'a}
  val <a href="#val-cinvariants">cInvariants</a> : 'a RingCtx.field_ctx -&gt; 'a model -&gt; 'a invariants
  val <a href="#val-cinvariantsq">cInvariantsQ</a> : Rational.t model -&gt; Rational.t invariants
  val <a href="#val-cinvariantsff">cInvariantsFf</a> : FiniteField.field * FiniteField.elt model -&gt; FiniteField.elt invariants
  val <a href="#val-hessian">hessian</a> : 'a RingCtx.field_ctx -&gt; 'a model -&gt; 'a model
  val <a href="#val-jacobian">jacobian</a> : 'a RingCtx.field_ctx -&gt; 'a model -&gt; 'a Ell.weierstrass
  val <a href="#val-jacobianq">jacobianQ</a> : Rational.t model -&gt; Ell.curve_q
  val <a href="#val-applytransform">applyTransform</a> : 'a RingCtx.field_ctx -&gt; 'a transform * 'a model -&gt; 'a model
  val <a href="#val-isequivalent">isEquivalent</a> : 'a RingCtx.field_ctx -&gt; 'a model * 'a model -&gt; bool
  val <a href="#val-ncovering">nCovering</a> : 'a RingCtx.field_ctx -&gt; 'a model * 'a vector -&gt; 'a Ell.point
  val <a href="#val-minimise">minimise</a> : Rational.t model -&gt; red_result
  val <a href="#val-reduce">reduce</a> : Rational.t model -&gt; red_result
  val <a href="#val-minimiseandreduce">minimiseAndReduce</a> : Rational.t model -&gt; red_result
end
</pre>

## Types

### <a name="type-deg2"></a>`deg2`

```sml
type 'a deg2 = {
  a : 'a,
  b : 'a,
  c : 'a,
  d : 'a,
  e : 'a
}
```

Binary quartic `a*x^4 + b*x^3*z + c*x^2*z^2 + d*x*z^3 + e*z^4` (degree-2 model `y^2 = g(x, z)`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deg2.a"></a>`a` | `'a` | Coefficient of `x^4`. |
| <a name="fld-deg2.b"></a>`b` | `'a` | Coefficient of `x^3*z`. |
| <a name="fld-deg2.c"></a>`c` | `'a` | Coefficient of `x^2*z^2`. |
| <a name="fld-deg2.d"></a>`d` | `'a` | Coefficient of `x*z^3`. |
| <a name="fld-deg2.e"></a>`e` | `'a` | Coefficient of `z^4`. |

### <a name="type-deg3"></a>`deg3`

```sml
type 'a deg3 = {
  a : 'a,
  b : 'a,
  c : 'a,
  a2 : 'a,
  a3 : 'a,
  b1 : 'a,
  b3 : 'a,
  c1 : 'a,
  c2 : 'a,
  m : 'a
}
```

Ternary cubic `a*x^3 + b*y^3 + c*z^3 + a2*x^2*y + a3*x^2*z + b1*x*y^2 + b3*y^2*z + c1*x*z^2 + c2*y*z^2 + m*x*y*z = 0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deg3.a"></a>`a` | `'a` | Coefficient of `x^3`. |
| <a name="fld-deg3.b"></a>`b` | `'a` | Coefficient of `y^3`. |
| <a name="fld-deg3.c"></a>`c` | `'a` | Coefficient of `z^3`. |
| <a name="fld-deg3.a2"></a>`a2` | `'a` | Coefficient of `x^2*y`. |
| <a name="fld-deg3.a3"></a>`a3` | `'a` | Coefficient of `x^2*z`. |
| <a name="fld-deg3.b1"></a>`b1` | `'a` | Coefficient of `x*y^2`. |
| <a name="fld-deg3.b3"></a>`b3` | `'a` | Coefficient of `y^2*z`. |
| <a name="fld-deg3.c1"></a>`c1` | `'a` | Coefficient of `x*z^2`. |
| <a name="fld-deg3.c2"></a>`c2` | `'a` | Coefficient of `y*z^2`. |
| <a name="fld-deg3.m"></a>`m` | `'a` | Coefficient of `x*y*z`. |

### <a name="type-deg4"></a>`deg4`

```sml
type 'a deg4 = {
  m1 : 'a MatCtx.mat,
  m2 : 'a MatCtx.mat
}
```

Intersection of two quadrics `x^T * m1 * x = x^T * m2 * x = 0` in `P^3` (`4x4` symmetric matrices).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deg4.m1"></a>`m1` | `'a MatCtx.mat` | Symmetric `4x4` matrix of the first quadric `Q_1`. |
| <a name="fld-deg4.m2"></a>`m2` | `'a MatCtx.mat` | Symmetric `4x4` matrix of the second quadric `Q_2`. |

### <a name="type-deg5"></a>`deg5`

```sml
type 'a deg5 = {
  mats : 'a MatCtx.mat vector
}
```

Degree-5 genus-1 model `M(x_0, ..., x_4) = sum x_k * mats[k]` of five `5x5` skew-symmetric matrices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-deg5.mats"></a>`mats` | `'a MatCtx.mat vector` | Length-5 vector of `5x5` skew-symmetric matrices over `K`. |

### <a name="type-model"></a>`model`

```sml
datatype 'a model =
    Deg2 of 'a deg2
  | Deg3 of 'a deg3
  | Deg4 of 'a deg4
  | Deg5 of 'a deg5
```

Unified genus-one model of degree `2, 3, 4,` or `5`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-deg2"></a>`Deg2` | `'a deg2` | Degree-2 binary quartic model. |
| <a name="con-deg3"></a>`Deg3` | `'a deg3` | Degree-3 ternary cubic model. |
| <a name="con-deg4"></a>`Deg4` | `'a deg4` | Degree-4 quadric intersection in `P^3`. |
| <a name="con-deg5"></a>`Deg5` | `'a deg5` | Degree-5 `5x5` skew-symmetric Pfaffian model in `P^4`. |

### <a name="type-invariants"></a>`invariants`

```sml
type 'a invariants = {
  c4 : 'a,
  c6 : 'a,
  disc : 'a,
  j : 'a
}
```

Classical invariants `(c4, c6, disc, j)` of a genus-one model.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-invariants.c4"></a>`c4` | `'a` | Weight-4 invariant `c_4`. |
| <a name="fld-invariants.c6"></a>`c6` | `'a` | Weight-6 invariant `c_6`. |
| <a name="fld-invariants.disc"></a>`disc` | `'a` | Discriminant `Delta = (c_4^3 - c_6^2) / 1728`. |
| <a name="fld-invariants.j"></a>`j` | `'a` | Modular `j`\-invariant `c_4^3 / Delta`. |

### <a name="type-transform"></a>`transform`

```sml
type 'a transform = {
  u : 'a MatCtx.mat,
  g : 'a MatCtx.mat option,
  scale : 'a
}
```

Transformation acting on a genus-one model (variable matrix `u`, optional equation/row matrix `g`, and scalar `scale`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transform.u"></a>`u` | `'a MatCtx.mat` | `n x n` coordinate change matrix on variables. |
| <a name="fld-transform.g"></a>`g` | `'a MatCtx.mat option` | `2x2` pencil matrix for degree 4 or `5x5` matrix for degree 5. |
| <a name="fld-transform.scale"></a>`scale` | `'a` | Overall equation scaling factor. |

### <a name="type-red_result"></a>`red_result`

```sml
type red_result = {
  model : Rational.t model,
  transform : Rational.t transform,
  invariants : Rational.t invariants
}
```

Minimization or reduction outcome pairing transformed model, transformation, and invariants.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-red_result.model"></a>`model` | `Rational.t model` |  |
| <a name="fld-red_result.transform"></a>`transform` | `Rational.t transform` |  |
| <a name="fld-red_result.invariants"></a>`invariants` | `Rational.t invariants` |  |

## Constructors and inspection

### <a name="val-degree"></a>`degree`

```sml
val degree : 'a model -> int
```

`degree m` returns the model degree `n` in `{2, 3, 4, 5}`.

### <a name="val-makedeg2"></a>`makeDeg2`

```sml
val makeDeg2 : 'a * 'a * 'a * 'a * 'a -> 'a model
```

`makeDeg2 (a, b, c, d, e)` constructs a degree-2 binary quartic model.

**Equivalents** Magma V2.30 H135 `GenusOneModel(2, [a, b, c, d, e])`.

### <a name="val-makedeg3"></a>`makeDeg3`

```sml
val makeDeg3 : 'a deg3 -> 'a model
```

`makeDeg3 coeffs` constructs a degree-3 ternary cubic model from [`deg3`](#type-deg3) coefficients.

**Equivalents** Magma V2.30 H135 `GenusOneModel(3, coeffs)`.

### <a name="val-makedeg4"></a>`makeDeg4`

```sml
val makeDeg4 : 'a RingCtx.field_ctx -> 'a MatCtx.mat * 'a MatCtx.mat -> 'a model
```

`makeDeg4 ctx (m1, m2)` constructs a validated degree-4 model from symmetric `4x4` matrices `m1, m2`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if matrices are not symmetric `4x4`.

**Equivalents** Magma V2.30 H135 `GenusOneModel(4, [Q1, Q2])`.

### <a name="val-makedeg5"></a>`makeDeg5`

```sml
val makeDeg5 : 'a RingCtx.field_ctx -> 'a MatCtx.mat vector -> 'a model
```

`makeDeg5 ctx mats` constructs a validated degree-5 model from five `5x5` skew-symmetric matrices.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` or [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if matrices are not five `5x5` skew-symmetric matrices.

**Equivalents** Magma V2.30 H135 `GenusOneModel(5, M)`.

### <a name="val-fromellipticcurve"></a>`fromEllipticCurve`

```sml
val fromEllipticCurve : 'a RingCtx.field_ctx -> int * 'a Ell.weierstrass -> 'a model
```

`fromEllipticCurve ctx (n, w)` constructs the canonical trivial degree-`n` (`n in {2, 3, 4, 5}`) model of short/general Weierstrass curve `w`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `n` is not in `{2, 3, 4, 5}` or `Unsupported` in char `2` or `3`.

**Equivalents** Magma V2.30 H135 `GenusOneModel(n, E)`.

### <a name="val-pencilquartic"></a>`pencilQuartic`

```sml
val pencilQuartic : 'a RingCtx.field_ctx -> 'a deg4 -> 'a deg2
```

`pencilQuartic ctx d4` returns the degree-2 pencil quartic `4 * det(u * m1 + v * m2)` of a degree-4 model.

### <a name="val-pfaffians"></a>`pfaffians`

```sml
val pfaffians : 'a RingCtx.field_ctx -> 'a deg5 -> 'a MatCtx.mat vector
```

`pfaffians ctx d5` returns the five `5x5` symmetric matrices of the `4x4` Pfaffian quadrics defining `d5` in `P^4`.

**Equivalents** Magma V2.30 H135 `Equations`.

## Invariants, covariants, Jacobian, and covering maps

### <a name="val-invariantsdeg2ij"></a>`invariantsDeg2IJ`

```sml
val invariantsDeg2IJ : 'a RingCtx.field_ctx -> 'a deg2 -> {i : 'a, j : 'a, disc : 'a}
```

`invariantsDeg2IJ ctx d2` returns classical binary quartic invariants `{i, j, disc}` with `disc = (4*i^3 - j^2)/27`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-invariantsdeg2ij.i"></a>`i` | `'a` |  |
| <a name="fld-invariantsdeg2ij.j"></a>`j` | `'a` |  |
| <a name="fld-invariantsdeg2ij.disc"></a>`disc` | `'a` |  |

### <a name="val-cinvariants"></a>`cInvariants`

```sml
val cInvariants : 'a RingCtx.field_ctx -> 'a model -> 'a invariants
```

`cInvariants ctx m` returns Fisher's exact invariants `{c4, c6, disc, j}` for models of degrees `2, 3, 4,` or `5`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `disc = 0` or `Unsupported` in char `2` or `3`.

**Equivalents** Magma V2.30 H135 [`cInvariants`](#val-cinvariants), `Discriminant`.

### <a name="val-cinvariantsq"></a>`cInvariantsQ`

```sml
val cInvariantsQ : Rational.t model -> Rational.t invariants
```

`cInvariantsQ m` computes Fisher's exact invariants over `Q` (supporting degree-5 models even without rational points).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `disc = 0`.

### <a name="val-cinvariantsff"></a>`cInvariantsFf`

```sml
val cInvariantsFf : FiniteField.field * FiniteField.elt model -> FiniteField.elt invariants
```

`cInvariantsFf (ff, m)` computes Fisher's exact invariants over finite field `ff` of characteristic `>= 5`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` or `Unsupported`.

### <a name="val-hessian"></a>`hessian`

```sml
val hessian : 'a RingCtx.field_ctx -> 'a model -> 'a model
```

`hessian ctx m` computes the covariant Hessian model of degree `2, 3,` or `4` (preserving the same model degree).

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Unsupported` for degree `5` or char `2, 3`.

**Equivalents** Magma V2.30 H135 `Hessian`.

### <a name="val-jacobian"></a>`jacobian`

```sml
val jacobian : 'a RingCtx.field_ctx -> 'a model -> 'a Ell.weierstrass
```

`jacobian ctx m` returns the Jacobian elliptic curve `y^2 = x^3 - 27*c4*x - 54*c6` of smooth model `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `m` is singular.

**Equivalents** Magma V2.30 H135 `Jacobian`.

### <a name="val-jacobianq"></a>`jacobianQ`

```sml
val jacobianQ : Rational.t model -> Ell.curve_q
```

`jacobianQ m` returns the initialized [`Ell.curve_q`](../sig/ELL.md#type-curve_q) Jacobian of rational model `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `m` is singular.

### <a name="val-applytransform"></a>`applyTransform`

```sml
val applyTransform : 'a RingCtx.field_ctx -> 'a transform * 'a model -> 'a model
```

`applyTransform ctx (tr, m)` applies transformation `tr` to genus-one model `m`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `DimensionMismatch` on invalid matrix dimensions.

### <a name="val-isequivalent"></a>`isEquivalent`

```sml
val isEquivalent : 'a RingCtx.field_ctx -> 'a model * 'a model -> bool
```

`isEquivalent ctx (m1, m2)` tests whether models `m1` and `m2` of the same degree have equivalent `(c4, c6)` up to `u^4, u^6` in `K`.

**Equivalents** Magma V2.30 H135 `IsEquivalent`.

### <a name="val-ncovering"></a>`nCovering`

```sml
val nCovering : 'a RingCtx.field_ctx -> 'a model * 'a vector -> 'a Ell.point
```

`nCovering ctx (m, pt)` evaluates the degree-`n^2` covering map `C -> E` (`n in {2, 3, 4}`) at projective point `pt` on `m`.

For `n = 2`, `pt` has length `3` as `(x, y, z)` with `y^2 = g(x, z)`; for `n = 3`, `(x, y, z)` on `F = 0`; for `n = 4`, `(x0, x1, x2, x3)` on `Q1 = Q2 = 0`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain), `DimensionMismatch`, or `Unsupported`.

**Equivalents** Magma V2.30 H135 [`nCovering`](#val-ncovering).

## Cremona-Fisher-Stoll minimization and \`SL\_n(Z)\` reduction over \`Q\`

### <a name="val-minimise"></a>`minimise`

```sml
val minimise : Rational.t model -> red_result
```

`minimise m` performs Cremona-Fisher-Stoll prime-by-prime minimization reducing `|Delta|` for `m / Q`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `m` is singular.

**Equivalents** Magma V2.30 H135 `Minimise`.

### <a name="val-reduce"></a>`reduce`

```sml
val reduce : Rational.t model -> red_result
```

`reduce m` performs Cremona-Stoll `SL_n(Z)` covariant LLL reduction shrinking coefficients while preserving `(c4, c6, Delta)` exactly.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with `Singular` if `m` is singular.

**Equivalents** Magma V2.30 H135 `Reduce`.

### <a name="val-minimiseandreduce"></a>`minimiseAndReduce`

```sml
val minimiseAndReduce : Rational.t model -> red_result
```

`minimiseAndReduce m` runs [`minimise`](#val-minimise) followed by [`reduce`](#val-reduce) and returns the composite transformation.

---

<sub>Generated by runedoc from lib/math/curve/genus1\_model\_sig.sml; do not edit.</sub>
