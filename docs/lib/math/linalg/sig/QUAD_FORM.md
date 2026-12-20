# signature QUAD_FORM

[Linear Algebra](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **QUAD_FORM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/math/linalg/quad\_form\_sig.sml](../../../../../lib/math/linalg/quad_form_sig.sml) |

## Synopsis

```sml
signature QUAD_FORM
structure QuadForm :> QUAD_FORM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`QuadForm`](../str/QuadForm.md) |  | [lib/math/linalg/quad\_form.sml](../../../../../lib/math/linalg/quad_form.sml) |

General n-ary quadratic forms and arbitrary-precision numerical matrix
decompositions over [`BallLinAlg`](../../realinf/str/BallLinAlg.md).

Provides Gauss reduction, signature, Cholesky, Jacobi eigendecomposition,
determinant minimization, Simon's `qfsolve` isotropic vector solver,
`qfparam` conic parametrization, and QR / Householder / eigenvalue / Lp-norm
wrappers.

**Equivalents** PARI/GP `qfbil`, `qfeval`, `qfnorm`, `qfgaussred`, `qfsign`,
`qfcholesky`, `qfjacobi`, `qfminimize`, `qfsolve`, `qfparam`, `matqr`,
`mathouseholder`, `mateigen`, `norml2`, `normlp`; SageMath `QuadraticForm`.

## Contents

[Evaluation, Gauss reduction, signature, Cholesky, Jacobi](#evaluation-gauss-reduction-signature-cholesky-jacobi) &middot;
[Minimization, isotropic solving (Simon), and parametrization](#minimization-isotropic-solving-simon-and-parametrization) &middot;
[Arbitrary-precision QR, Householder, eigenvalues, and Lp norms](#arbitrary-precision-qr-householder-eigenvalues-and-lp-norms)

## Interface

<pre>
signature QUAD_FORM =
sig
  datatype <a href="#type-solve_result">solve_result</a> =
      <a href="#con-isotropic">Isotropic</a> of IntInf.int vector
    | <a href="#con-localobstruction">LocalObstruction</a> of IntInf.int
  val <a href="#val-bil">bil</a> : RatMat.t * Rational.t vector * Rational.t vector -&gt; Rational.t
  val <a href="#val-eval">eval</a> : RatMat.t * Rational.t vector -&gt; Rational.t
  val <a href="#val-evalmat">evalMat</a> : RatMat.t * RatMat.t -&gt; RatMat.t
  val <a href="#val-gaussred">gaussRed</a> : RatMat.t -&gt; {<a href="#fld-gaussred.transform">transform</a> : RatMat.t, <a href="#fld-gaussred.diag">diag</a> : Rational.t vector}
  val <a href="#val-sign">sign</a> : RatMat.t -&gt; int * int
  val <a href="#val-cholesky">cholesky</a> : int -&gt; BallLinAlg.real_mat -&gt; BallLinAlg.real_mat option
  val <a href="#val-jacobi">jacobi</a> : int -&gt; BallLinAlg.real_mat -&gt; {<a href="#fld-jacobi.values">values</a> : RealBall.t vector, <a href="#fld-jacobi.vectors">vectors</a> : BallLinAlg.real_mat}
  val <a href="#val-minimize">minimize</a> : IntMat.t -&gt; {<a href="#fld-minimize.form">form</a> : IntMat.t, <a href="#fld-minimize.transform">transform</a> : RatMat.t, <a href="#fld-minimize.scale">scale</a> : IntInf.int}
  val <a href="#val-solve">solve</a> : IntMat.t -&gt; solve_result
  val <a href="#val-param">param</a> : IntMat.t * IntInf.int vector * bool -&gt; IntPoly.t vector
  val <a href="#val-matqr">matQr</a> : int -&gt; BallLinAlg.complex_mat -&gt; {<a href="#fld-matqr.q">q</a> : BallLinAlg.complex_mat, <a href="#fld-matqr.r">r</a> : BallLinAlg.complex_mat}
  val <a href="#val-mathouseholder">matHouseholder</a> : int -&gt; BallLinAlg.complex_mat * BallLinAlg.complex_mat -&gt; BallLinAlg.complex_mat
  val <a href="#val-mateigen">matEigen</a> : int -&gt; BallLinAlg.complex_mat -&gt; {<a href="#fld-mateigen.values">values</a> : ComplexBall.t list, <a href="#fld-mateigen.vectors">vectors</a> : BallLinAlg.complex_mat}
  val <a href="#val-norml2">normL2</a> : int -&gt; ComplexBall.t vector -&gt; RealBall.t
  val <a href="#val-normlp">normLp</a> : int -&gt; ComplexBall.t vector * RealBall.t option -&gt; RealBall.t
end
</pre>

### <a name="type-solve_result"></a>`solve_result`

```sml
datatype solve_result =
    Isotropic of IntInf.int vector
  | LocalObstruction of IntInf.int
```

Outcome of Simon's `qfsolve` over `Q`: isotropic vector or local obstruction prime / `~1` for `oo`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-isotropic"></a>`Isotropic` | `IntInf.int vector` | Nonzero integer solution `x` with `x^T * G * x = 0`. |
| <a name="con-localobstruction"></a>`LocalObstruction` | `IntInf.int` | Prime `p` (or `~1` for real place) where `G` is anisotropic. |

## Evaluation, Gauss reduction, signature, Cholesky, Jacobi

### <a name="val-bil"></a>`bil`

```sml
val bil : RatMat.t * Rational.t vector * Rational.t vector -> Rational.t
```

`bil (g, x, y)` evaluates the symmetric bilinear form `x^T * g * y`.

**Equivalents** PARI/GP `qfbil`.

### <a name="val-eval"></a>`eval`

```sml
val eval : RatMat.t * Rational.t vector -> Rational.t
```

`eval (g, x)` evaluates the quadratic form `x^T * g * x` (and matrix form `X^T * g * X` via [`evalMat`](#val-evalmat)).

**Equivalents** PARI/GP `qfeval`, `qfnorm`.

### <a name="val-evalmat"></a>`evalMat`

```sml
val evalMat : RatMat.t * RatMat.t -> RatMat.t
```

`evalMat (g, xMat)` evaluates `xMat^T * g * xMat`.

### <a name="val-gaussred"></a>`gaussRed`

```sml
val gaussRed : RatMat.t -> {transform : RatMat.t, diag : Rational.t vector}
```

`gaussRed g` computes Lagrange/Gauss diagonalization of symmetric `g`, returning transform and diagonal weights.

**Equivalents** PARI/GP `qfgaussred`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-gaussred.transform"></a>`transform` | `RatMat.t` |  |
| <a name="fld-gaussred.diag"></a>`diag` | `Rational.t vector` |  |

### <a name="val-sign"></a>`sign`

```sml
val sign : RatMat.t -> int * int
```

`sign g` returns `(pos, neg)` counts of positive and negative eigenvalues of symmetric `g`.

**Equivalents** PARI/GP `qfsign`.

### <a name="val-cholesky"></a>`cholesky`

```sml
val cholesky : int -> BallLinAlg.real_mat -> BallLinAlg.real_mat option
```

`cholesky prec g` computes the upper-triangular Cholesky factor `R` (`R^T * R = g`) of positive-definite `g`.

**Equivalents** PARI/GP `qfcholesky`.

### <a name="val-jacobi"></a>`jacobi`

```sml
val jacobi : int -> BallLinAlg.real_mat -> {values : RealBall.t vector, vectors : BallLinAlg.real_mat}
```

`jacobi prec g` computes certified eigenvalues and orthonormal eigenvectors of real symmetric `g`.

**Equivalents** PARI/GP `qfjacobi`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jacobi.values"></a>`values` | `RealBall.t vector` |  |
| <a name="fld-jacobi.vectors"></a>`vectors` | `BallLinAlg.real_mat` |  |

## Minimization, isotropic solving (Simon), and parametrization

### <a name="val-minimize"></a>`minimize`

```sml
val minimize : IntMat.t -> {form : IntMat.t, transform : RatMat.t, scale : IntInf.int}
```

`minimize g` minimizes the determinant of symmetric integer matrix `g`, returning `(minG, transform, scale)`.

**Equivalents** PARI/GP `qfminimize`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-minimize.form"></a>`form` | `IntMat.t` |  |
| <a name="fld-minimize.transform"></a>`transform` | `RatMat.t` |  |
| <a name="fld-minimize.scale"></a>`scale` | `IntInf.int` |  |

### <a name="val-solve"></a>`solve`

```sml
val solve : IntMat.t -> solve_result
```

`solve g` finds a nontrivial rational isotropic vector `x^T * g * x = 0` or certifies a local Hasse obstruction.

**Equivalents** PARI/GP `qfsolve`.

### <a name="val-param"></a>`param`

```sml
val param : IntMat.t * IntInf.int vector * bool -> IntPoly.t vector
```

`param (g, sol, degFlag)` parametrizes all rational points on the ternary conic `x^T * g * x = 0` from known point `sol`.

**Equivalents** PARI/GP `qfparam`.

## Arbitrary-precision QR, Householder, eigenvalues, and Lp norms

### <a name="val-matqr"></a>`matQr`

```sml
val matQr : int -> BallLinAlg.complex_mat -> {q : BallLinAlg.complex_mat, r : BallLinAlg.complex_mat}
```

`matQr prec a` computes certified QR factorization `(Q, R)` of real/complex ball matrix `a`.

**Equivalents** PARI/GP `matqr`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-matqr.q"></a>`q` | `BallLinAlg.complex_mat` |  |
| <a name="fld-matqr.r"></a>`r` | `BallLinAlg.complex_mat` |  |

### <a name="val-mathouseholder"></a>`matHouseholder`

```sml
val matHouseholder : int -> BallLinAlg.complex_mat * BallLinAlg.complex_mat -> BallLinAlg.complex_mat
```

`matHouseholder prec (qFactor, rhs)` applies a Householder reflector decomposition to `rhs`.

**Equivalents** PARI/GP `mathouseholder`.

### <a name="val-mateigen"></a>`matEigen`

```sml
val matEigen : int -> BallLinAlg.complex_mat -> {values : ComplexBall.t list, vectors : BallLinAlg.complex_mat}
```

`matEigen prec a` computes certified eigenvalues and eigenvectors of complex matrix `a`.

**Equivalents** PARI/GP `mateigen`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-mateigen.values"></a>`values` | `ComplexBall.t list` |  |
| <a name="fld-mateigen.vectors"></a>`vectors` | `BallLinAlg.complex_mat` |  |

### <a name="val-norml2"></a>`normL2`

```sml
val normL2 : int -> ComplexBall.t vector -> RealBall.t
```

`normL2 prec xs` computes the squared Euclidean norm `sum |x_i|^2` (matching PARI's `norml2`).

**Equivalents** PARI/GP `norml2`.

### <a name="val-normlp"></a>`normLp`

```sml
val normLp : int -> ComplexBall.t vector * RealBall.t option -> RealBall.t
```

`normLp prec (xs, pOpt)` computes the `L^p` norm (`L^oo` when `pOpt = NONE`).

**Equivalents** PARI/GP `normlp`.

---

<sub>Generated by runedoc from lib/math/linalg/quad\_form\_sig.sml; do not edit.</sub>
