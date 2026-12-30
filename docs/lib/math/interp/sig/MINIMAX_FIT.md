# signature MINIMAX_FIT

[Multivariate Interpolation &amp; Curve/Surface Fitting](../README.md) &rsaquo; Numerical computing and statistics &rsaquo; **MINIMAX_FIT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/math/interp/minimax\_fit\_sig.sml](../../../../../lib/math/interp/minimax_fit_sig.sml) |

## Synopsis

```sml
signature MINIMAX_FIT
structure MinimaxFit :> MINIMAX_FIT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MinimaxFit`](../str/MinimaxFit.md) | Discrete L1 and L-infinity linear fitting (Barrodale-Roberts / Barrodale-Phillips simplex with `FloatSimplex` optimality certification) and continuous Chebyshev minimax polynomial approximation via the second Remez exchange algorithm with exact equioscillation certificates. | [lib/math/interp/minimax\_fit.sml](../../../../../lib/math/interp/minimax_fit.sml) |

Discrete L1 and L-infinity linear fitting (Barrodale-Roberts / Barrodale-Phillips
simplex with optional [`FloatSimplex`](../../../simplex/str/FloatSimplex.md) optimality certification) and continuous
Chebyshev minimax polynomial approximation via the second Remez exchange
algorithm with exact equioscillation certificates.

**Equivalents** NAG Mark 31.1 `E02` (`e02al`, `e02ga`, `e02gc`); Barrodale-Roberts
ACM TOMS 478; Barrodale-Phillips ACM TOMS 495.

## Interface

<pre>
signature MINIMAX_FIT =
sig
  type <a href="#type-l1_result">l1_result</a> = {
    <a href="#fld-l1_result.coeffs">coeffs</a> : RealVector.vector,
    <a href="#fld-l1_result.l1norm">l1Norm</a> : real,
    <a href="#fld-l1_result.residuals">residuals</a> : RealVector.vector,
    <a href="#fld-l1_result.rank">rank</a> : int,
    <a href="#fld-l1_result.iterations">iterations</a> : int
  }
  type <a href="#type-linf_result">linf_result</a> = {
    <a href="#fld-linf_result.coeffs">coeffs</a> : RealVector.vector,
    <a href="#fld-linf_result.maxerror">maxError</a> : real,
    <a href="#fld-linf_result.residuals">residuals</a> : RealVector.vector,
    <a href="#fld-linf_result.rank">rank</a> : int,
    <a href="#fld-linf_result.iterations">iterations</a> : int
  }
  type <a href="#type-linf_poly_result">linf_poly_result</a> = {
    <a href="#fld-linf_poly_result.poly">poly</a> : ChebFit.poly1d,
    <a href="#fld-linf_poly_result.maxerror">maxError</a> : real,
    <a href="#fld-linf_poly_result.residuals">residuals</a> : RealVector.vector,
    <a href="#fld-linf_poly_result.iterations">iterations</a> : int
  }
  type <a href="#type-remez_result">remez_result</a> = {
    <a href="#fld-remez_result.poly">poly</a> : ChebFit.poly1d,
    <a href="#fld-remez_result.maxerror">maxError</a> : real,
    <a href="#fld-remez_result.levelerror">levelError</a> : real,
    <a href="#fld-remez_result.referencenodes">referenceNodes</a> : RealVector.vector,
    <a href="#fld-remez_result.referenceerrors">referenceErrors</a> : RealVector.vector,
    <a href="#fld-remez_result.iterations">iterations</a> : int,
    <a href="#fld-remez_result.converged">converged</a> : bool
  }
  val <a href="#val-fitl1">fitL1</a> : {
    <a href="#fld-fitl1.design">design</a> : Tensor.f64,
    <a href="#fld-fitl1.rhs">rhs</a> : RealVector.vector,
    <a href="#fld-fitl1.limits">limits</a> : InterpLimits.t option
  } -&gt; l1_result
  val <a href="#val-fitlinf">fitLinf</a> : {
    <a href="#fld-fitlinf.design">design</a> : Tensor.f64,
    <a href="#fld-fitlinf.rhs">rhs</a> : RealVector.vector,
    <a href="#fld-fitlinf.limits">limits</a> : InterpLimits.t option
  } -&gt; linf_result
  val <a href="#val-fitlinfpoly">fitLinfPoly</a> : {
    <a href="#fld-fitlinfpoly.xs">xs</a> : RealVector.vector,
    <a href="#fld-fitlinfpoly.ys">ys</a> : RealVector.vector,
    <a href="#fld-fitlinfpoly.degree">degree</a> : int,
    <a href="#fld-fitlinfpoly.domain">domain</a> : (real * real) option,
    <a href="#fld-fitlinfpoly.limits">limits</a> : InterpLimits.t option
  } -&gt; linf_poly_result
  val <a href="#val-remez">remez</a> : {
    <a href="#fld-remez.f">f</a> : real -&gt; real,
    <a href="#fld-remez.a">a</a> : real,
    <a href="#fld-remez.b">b</a> : real,
    <a href="#fld-remez.degree">degree</a> : int,
    <a href="#fld-remez.tol">tol</a> : real option,
    <a href="#fld-remez.maxiter">maxIter</a> : int option,
    <a href="#fld-remez.limits">limits</a> : InterpLimits.t option
  } -&gt; remez_result
  val <a href="#val-verifyoptimuml1">verifyOptimumL1</a> : {
    <a href="#fld-verifyoptimuml1.design">design</a> : Tensor.f64,
    <a href="#fld-verifyoptimuml1.rhs">rhs</a> : RealVector.vector
  } -&gt; real
  val <a href="#val-verifyoptimumlinf">verifyOptimumLinf</a> : {
    <a href="#fld-verifyoptimumlinf.design">design</a> : Tensor.f64,
    <a href="#fld-verifyoptimumlinf.rhs">rhs</a> : RealVector.vector
  } -&gt; real
end
</pre>

### <a name="type-l1_result"></a>`l1_result`

```sml
type l1_result = {
  coeffs : RealVector.vector,
  l1Norm : real,
  residuals : RealVector.vector,
  rank : int,
  iterations : int
}
```

Result of a discrete L1 linear regression `min ||A x - y||_1`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-l1_result.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-l1_result.l1norm"></a>`l1Norm` | `real` |  |
| <a name="fld-l1_result.residuals"></a>`residuals` | `RealVector.vector` |  |
| <a name="fld-l1_result.rank"></a>`rank` | `int` |  |
| <a name="fld-l1_result.iterations"></a>`iterations` | `int` |  |

### <a name="type-linf_result"></a>`linf_result`

```sml
type linf_result = {
  coeffs : RealVector.vector,
  maxError : real,
  residuals : RealVector.vector,
  rank : int,
  iterations : int
}
```

Result of a discrete L-infinity linear regression `min ||A x - y||_inf`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linf_result.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-linf_result.maxerror"></a>`maxError` | `real` |  |
| <a name="fld-linf_result.residuals"></a>`residuals` | `RealVector.vector` |  |
| <a name="fld-linf_result.rank"></a>`rank` | `int` |  |
| <a name="fld-linf_result.iterations"></a>`iterations` | `int` |  |

### <a name="type-linf_poly_result"></a>`linf_poly_result`

```sml
type linf_poly_result = {
  poly : ChebFit.poly1d,
  maxError : real,
  residuals : RealVector.vector,
  iterations : int
}
```

Result of a discrete L-infinity polynomial fit in Chebyshev basis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-linf_poly_result.poly"></a>`poly` | `ChebFit.poly1d` |  |
| <a name="fld-linf_poly_result.maxerror"></a>`maxError` | `real` |  |
| <a name="fld-linf_poly_result.residuals"></a>`residuals` | `RealVector.vector` |  |
| <a name="fld-linf_poly_result.iterations"></a>`iterations` | `int` |  |

### <a name="type-remez_result"></a>`remez_result`

```sml
type remez_result = {
  poly : ChebFit.poly1d,
  maxError : real,
  levelError : real,
  referenceNodes : RealVector.vector,
  referenceErrors : RealVector.vector,
  iterations : int,
  converged : bool
}
```

Result and equioscillation certificate from the continuous second Remez exchange algorithm.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-remez_result.poly"></a>`poly` | `ChebFit.poly1d` |  |
| <a name="fld-remez_result.maxerror"></a>`maxError` | `real` |  |
| <a name="fld-remez_result.levelerror"></a>`levelError` | `real` |  |
| <a name="fld-remez_result.referencenodes"></a>`referenceNodes` | `RealVector.vector` |  |
| <a name="fld-remez_result.referenceerrors"></a>`referenceErrors` | `RealVector.vector` |  |
| <a name="fld-remez_result.iterations"></a>`iterations` | `int` |  |
| <a name="fld-remez_result.converged"></a>`converged` | `bool` |  |

### <a name="val-fitl1"></a>`fitL1`

```sml
val fitL1 : {
  design : Tensor.f64,
  rhs : RealVector.vector,
  limits : InterpLimits.t option
} -> l1_result
```

`fitL1 {design, rhs, limits}` solves the overdetermined discrete L1 linear fit `min_x ||design @ x - rhs||_1`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on shape mismatch, non-finite inputs, non-convergence, or exceeded limits.

**Equivalents** NAG `e02ga`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitl1.design"></a>`design` | `Tensor.f64` |  |
| <a name="fld-fitl1.rhs"></a>`rhs` | `RealVector.vector` |  |
| <a name="fld-fitl1.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-fitlinf"></a>`fitLinf`

```sml
val fitLinf : {
  design : Tensor.f64,
  rhs : RealVector.vector,
  limits : InterpLimits.t option
} -> linf_result
```

`fitLinf {design, rhs, limits}` solves the overdetermined discrete L-infinity linear fit `min_x ||design @ x - rhs||_inf`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on shape mismatch, non-finite inputs, non-convergence, or exceeded limits.

**Equivalents** NAG `e02gc`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitlinf.design"></a>`design` | `Tensor.f64` |  |
| <a name="fld-fitlinf.rhs"></a>`rhs` | `RealVector.vector` |  |
| <a name="fld-fitlinf.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-fitlinfpoly"></a>`fitLinfPoly`

```sml
val fitLinfPoly : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  degree : int,
  domain : (real * real) option,
  limits : InterpLimits.t option
} -> linf_poly_result
```

`fitLinfPoly cfg` fits a degree-`degree` Chebyshev polynomial minimizing `max_i |y_i - p(x_i)|` over discrete nodes.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid degree, mismatched lengths, insufficient data, non-finite inputs, or exceeded limits.

**Equivalents** NAG `e02al`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitlinfpoly.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-fitlinfpoly.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-fitlinfpoly.degree"></a>`degree` | `int` |  |
| <a name="fld-fitlinfpoly.domain"></a>`domain` | `(real * real) option` |  |
| <a name="fld-fitlinfpoly.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-remez"></a>`remez`

```sml
val remez : {
  f : real -> real,
  a : real,
  b : real,
  degree : int,
  tol : real option,
  maxIter : int option,
  limits : InterpLimits.t option
} -> remez_result
```

`remez cfg` computes the best uniform (minimax) polynomial approximation of degree `degree` to `f` on `[a, b]`.

Executes the second Remez exchange algorithm and returns an equioscillation certificate with `degree + 2` alternating extrema where `levelError <= trueError <= maxError`.

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on invalid interval/degree, non-finite function values, singular exchange, or exceeded limits.

**Equivalents** NAG `e02al`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-remez.f"></a>`f` | `real -> real` |  |
| <a name="fld-remez.a"></a>`a` | `real` |  |
| <a name="fld-remez.b"></a>`b` | `real` |  |
| <a name="fld-remez.degree"></a>`degree` | `int` |  |
| <a name="fld-remez.tol"></a>`tol` | `real option` |  |
| <a name="fld-remez.maxiter"></a>`maxIter` | `int option` |  |
| <a name="fld-remez.limits"></a>`limits` | `InterpLimits.t option` |  |

### <a name="val-verifyoptimuml1"></a>`verifyOptimumL1`

```sml
val verifyOptimumL1 : {
  design : Tensor.f64,
  rhs : RealVector.vector
} -> real
```

`verifyOptimumL1 {design, rhs}` computes the exact LP lower bound for `min ||design @ x - rhs||_1` via [`FloatSimplex`](../../../simplex/str/FloatSimplex.md).

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on shape mismatch, non-finite inputs, or simplex budget exhaustion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyoptimuml1.design"></a>`design` | `Tensor.f64` |  |
| <a name="fld-verifyoptimuml1.rhs"></a>`rhs` | `RealVector.vector` |  |

### <a name="val-verifyoptimumlinf"></a>`verifyOptimumLinf`

```sml
val verifyOptimumLinf : {
  design : Tensor.f64,
  rhs : RealVector.vector
} -> real
```

`verifyOptimumLinf {design, rhs}` computes the exact LP lower bound for `min ||design @ x - rhs||_inf` via [`FloatSimplex`](../../../simplex/str/FloatSimplex.md).

**Raises** [`InterpError.Error`](../sig/INTERP_ERROR.md#exn-error) on shape mismatch, non-finite inputs, or simplex budget exhaustion.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-verifyoptimumlinf.design"></a>`design` | `Tensor.f64` |  |
| <a name="fld-verifyoptimumlinf.rhs"></a>`rhs` | `RealVector.vector` |  |

---

<sub>Generated by runedoc from lib/math/interp/minimax\_fit\_sig.sml; do not edit.</sub>
