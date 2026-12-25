# signature QUAD_FORM

[Linear Algebra](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **QUAD_FORM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 9 of 9 entries documented |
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

General n-ary quadratic forms over exact integers and rationals.

Provides evaluation, Lagrange/Gauss diagonalization, Sylvester signature,
determinant minimization, Simon's `qfsolve` isotropic vector solver, and
`qfparam` conic parametrization.

**Equivalents** PARI/GP `qfbil`, `qfeval`, `qfnorm`, `qfgaussred`, `qfsign`,
`qfminimize`, `qfsolve`, `qfparam`; SageMath `QuadraticForm`.

## Contents

[Evaluation, Gauss reduction, and signature](#evaluation-gauss-reduction-and-signature) &middot;
[Minimization, isotropic solving (Simon), and parametrization](#minimization-isotropic-solving-simon-and-parametrization)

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
  val <a href="#val-minimize">minimize</a> : IntMat.t -&gt; {<a href="#fld-minimize.form">form</a> : IntMat.t, <a href="#fld-minimize.transform">transform</a> : RatMat.t, <a href="#fld-minimize.scale">scale</a> : IntInf.int}
  val <a href="#val-solve">solve</a> : IntMat.t -&gt; solve_result
  val <a href="#val-param">param</a> : IntMat.t * IntInf.int vector * bool -&gt; IntPoly.t vector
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

## Evaluation, Gauss reduction, and signature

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

---

<sub>Generated by runedoc from lib/math/linalg/quad\_form\_sig.sml; do not edit.</sub>
