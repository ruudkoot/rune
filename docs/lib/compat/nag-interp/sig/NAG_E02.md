# signature NAG_E02

[NAG Compatibility: Interpolation &amp; Curve/Surface Fitting (E01-E02)](../README.md) &rsaquo; Mathematics &rsaquo; **NAG_E02**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 54 of 54 entries documented |
| Tests | not listed |
| Source | [lib/compat/nag/interp/nag\_e02\_sig.sml](../../../../../lib/compat/nag/interp/nag_e02_sig.sml) |

## Synopsis

```sml
signature NAG_E02
structure NagE02 :> NAG_E02
```

| Implementation |  | Source |
| --- | --- | --- |
| [`NagE02`](../str/NagE02.md) | NAG Mark 31.1 Chapter E02 curve and surface fitting compatibility facade. | [lib/compat/nag/interp/nag\_e02.sml](../../../../../lib/compat/nag/interp/nag_e02.sml) |

NAG Mark 31.1 Chapter `E02` curve and surface fitting compatibility facade
covering 1D/2D Chebyshev series, Remez minimax polynomials, 1D/2D fixed-knot
and automatic-knot FITPACK B-splines, discrete L1/L-infinity linear fitting,
and Robust Pade rational approximants.

**Equivalents** NAG Mark 31.1 `E02` ([`e02ad`](#val-e02ad), [`e02ae`](#val-e02ae), [`e02af`](#val-e02af), [`e02ag`](#val-e02ag),
[`e02ah`](#val-e02ah), [`e02aj`](#val-e02aj), [`e02ak`](#val-e02ak), [`e02al`](#val-e02al), [`e02ba`](#val-e02ba), [`e02bb`](#val-e02bb), [`e02bc`](#val-e02bc), [`e02bd`](#val-e02bd),
[`e02be`](#val-e02be), [`e02bf`](#val-e02bf), [`e02bg`](#val-e02bg), [`e02ca`](#val-e02ca), [`e02cb`](#val-e02cb), [`e02da`](#val-e02da), [`e02db`](#val-e02db), [`e02dc`](#val-e02dc),
[`e02dd`](#val-e02dd), [`e02de`](#val-e02de), [`e02df`](#val-e02df), [`e02ga`](#val-e02ga), [`e02gc`](#val-e02gc), [`e02ra`](#val-e02ra), [`e02rb`](#val-e02rb));
[`BSplineFit`](../../../math/interp/str/BSplineFit.md), [`ChebFit`](../../../math/interp/str/ChebFit.md), [`MinimaxFit`](../../../math/interp/str/MinimaxFit.md), [`RationalApprox`](../../../math/interp/str/RationalApprox.md).

## Contents

[1D Chebyshev Series and Minimax Fitting](#1d-chebyshev-series-and-minimax-fitting) &middot;
[1D FITPACK B-Spline Curve Fitting](#1d-fitpack-b-spline-curve-fitting) &middot;
[2D Chebyshev and FITPACK B-Spline Surface Fitting](#2d-chebyshev-and-fitpack-b-spline-surface-fitting) &middot;
[Discrete L1/L-infinity Linear Fitting &amp; Pade Approximation](#discrete-l1l-infinity-linear-fitting--pade-approximation)

## Interface

<pre>
signature NAG_E02 =
sig
  val <a href="#val-e02ad">e02ad</a> : {
    <a href="#fld-e02ad.xs">xs</a> : RealVector.vector,
    <a href="#fld-e02ad.ys">ys</a> : RealVector.vector,
    <a href="#fld-e02ad.weights">weights</a> : RealVector.vector option,
    <a href="#fld-e02ad.degree">degree</a> : int,
    <a href="#fld-e02ad.domain">domain</a> : (real * real) option
  } -&gt; ChebFit.fit1d_result
  val <a href="#val-nag_1d_cheb_fit">nag_1d_cheb_fit</a> : {
    <a href="#fld-nag_1d_cheb_fit.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_1d_cheb_fit.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_1d_cheb_fit.weights">weights</a> : RealVector.vector option,
    <a href="#fld-nag_1d_cheb_fit.degree">degree</a> : int,
    <a href="#fld-nag_1d_cheb_fit.domain">domain</a> : (real * real) option
  } -&gt; ChebFit.fit1d_result
  val <a href="#val-e02ae">e02ae</a> : ChebFit.poly1d * real -&gt; real
  val <a href="#val-nag_1d_cheb_eval">nag_1d_cheb_eval</a> : ChebFit.poly1d * real -&gt; real
  val <a href="#val-e02af">e02af</a> : {<a href="#fld-e02af.f">f</a> : real -&gt; real, <a href="#fld-e02af.a">a</a> : real, <a href="#fld-e02af.b">b</a> : real, <a href="#fld-e02af.degree">degree</a> : int} -&gt; ChebFit.poly1d
  val <a href="#val-nag_1d_cheb_interp">nag_1d_cheb_interp</a> : {<a href="#fld-nag_1d_cheb_interp.f">f</a> : real -&gt; real, <a href="#fld-nag_1d_cheb_interp.a">a</a> : real, <a href="#fld-nag_1d_cheb_interp.b">b</a> : real, <a href="#fld-nag_1d_cheb_interp.degree">degree</a> : int} -&gt; ChebFit.poly1d
  val <a href="#val-e02ag">e02ag</a> : {
    <a href="#fld-e02ag.xs">xs</a> : RealVector.vector,
    <a href="#fld-e02ag.ys">ys</a> : RealVector.vector,
    <a href="#fld-e02ag.weights">weights</a> : RealVector.vector option,
    <a href="#fld-e02ag.maxdegree">maxDegree</a> : int,
    <a href="#fld-e02ag.domain">domain</a> : (real * real) option
  } -&gt; ChebFit.fit1d_result vector
  val <a href="#val-nag_1d_cheb_fit_degrees">nag_1d_cheb_fit_degrees</a> : {
    <a href="#fld-nag_1d_cheb_fit_degrees.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_1d_cheb_fit_degrees.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_1d_cheb_fit_degrees.weights">weights</a> : RealVector.vector option,
    <a href="#fld-nag_1d_cheb_fit_degrees.maxdegree">maxDegree</a> : int,
    <a href="#fld-nag_1d_cheb_fit_degrees.domain">domain</a> : (real * real) option
  } -&gt; ChebFit.fit1d_result vector
  val <a href="#val-e02ah">e02ah</a> : ChebFit.poly1d -&gt; ChebFit.poly1d
  val <a href="#val-nag_1d_cheb_deriv">nag_1d_cheb_deriv</a> : ChebFit.poly1d -&gt; ChebFit.poly1d
  val <a href="#val-e02aj">e02aj</a> : ChebFit.poly1d * real -&gt; ChebFit.poly1d
  val <a href="#val-nag_1d_cheb_intg">nag_1d_cheb_intg</a> : ChebFit.poly1d * real -&gt; ChebFit.poly1d
  val <a href="#val-e02ak">e02ak</a> : ChebFit.poly1d * real -&gt; real
  val <a href="#val-nag_1d_cheb_eval2">nag_1d_cheb_eval2</a> : ChebFit.poly1d * real -&gt; real
  val <a href="#val-e02al">e02al</a> : {<a href="#fld-e02al.f">f</a> : real -&gt; real, <a href="#fld-e02al.a">a</a> : real, <a href="#fld-e02al.b">b</a> : real, <a href="#fld-e02al.degree">degree</a> : int, <a href="#fld-e02al.tol">tol</a> : real option} -&gt; MinimaxFit.remez_result
  val <a href="#val-nag_1d_minimax_polynomial">nag_1d_minimax_polynomial</a> : {<a href="#fld-nag_1d_minimax_polynomial.f">f</a> : real -&gt; real, <a href="#fld-nag_1d_minimax_polynomial.a">a</a> : real, <a href="#fld-nag_1d_minimax_polynomial.b">b</a> : real, <a href="#fld-nag_1d_minimax_polynomial.degree">degree</a> : int, <a href="#fld-nag_1d_minimax_polynomial.tol">tol</a> : real option} -&gt; MinimaxFit.remez_result
  val <a href="#val-e02ba">e02ba</a> : {
    <a href="#fld-e02ba.xs">xs</a> : RealVector.vector,
    <a href="#fld-e02ba.ys">ys</a> : RealVector.vector,
    <a href="#fld-e02ba.weights">weights</a> : RealVector.vector option,
    <a href="#fld-e02ba.interiorknots">interiorKnots</a> : RealVector.vector,
    <a href="#fld-e02ba.degree">degree</a> : int
  } -&gt; BSplineFit.curve
  val <a href="#val-nag_1d_spline_fit_knots">nag_1d_spline_fit_knots</a> : {
    <a href="#fld-nag_1d_spline_fit_knots.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_1d_spline_fit_knots.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_1d_spline_fit_knots.weights">weights</a> : RealVector.vector option,
    <a href="#fld-nag_1d_spline_fit_knots.interiorknots">interiorKnots</a> : RealVector.vector,
    <a href="#fld-nag_1d_spline_fit_knots.degree">degree</a> : int
  } -&gt; BSplineFit.curve
  val <a href="#val-e02bb">e02bb</a> : BSplineFit.curve * real -&gt; real
  val <a href="#val-nag_1d_spline_eval">nag_1d_spline_eval</a> : BSplineFit.curve * real -&gt; real
  val <a href="#val-e02bc">e02bc</a> : BSplineFit.curve * int * real -&gt; RealVector.vector
  val <a href="#val-nag_1d_spline_eval_deriv">nag_1d_spline_eval_deriv</a> : BSplineFit.curve * int * real -&gt; RealVector.vector
  val <a href="#val-e02bd">e02bd</a> : BSplineFit.curve * real * real -&gt; real
  val <a href="#val-nag_1d_spline_intg">nag_1d_spline_intg</a> : BSplineFit.curve * real * real -&gt; real
  val <a href="#val-e02be">e02be</a> : {
    <a href="#fld-e02be.xs">xs</a> : RealVector.vector,
    <a href="#fld-e02be.ys">ys</a> : RealVector.vector,
    <a href="#fld-e02be.weights">weights</a> : RealVector.vector option,
    <a href="#fld-e02be.degree">degree</a> : int,
    <a href="#fld-e02be.smoothing">smoothing</a> : real
  } -&gt; BSplineFit.curve
  val <a href="#val-nag_1d_spline_fit">nag_1d_spline_fit</a> : {
    <a href="#fld-nag_1d_spline_fit.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_1d_spline_fit.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_1d_spline_fit.weights">weights</a> : RealVector.vector option,
    <a href="#fld-nag_1d_spline_fit.degree">degree</a> : int,
    <a href="#fld-nag_1d_spline_fit.smoothing">smoothing</a> : real
  } -&gt; BSplineFit.curve
  val <a href="#val-e02bf">e02bf</a> : BSplineFit.curve * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_1d_spline_eval_vec">nag_1d_spline_eval_vec</a> : BSplineFit.curve * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-e02bg">e02bg</a> : BSplineFit.curve * int * real -&gt; real
  val <a href="#val-nag_1d_spline_eval_deriv_order">nag_1d_spline_eval_deriv_order</a> : BSplineFit.curve * int * real -&gt; real
  val <a href="#val-e02ca">e02ca</a> : {
    <a href="#fld-e02ca.xs">xs</a> : RealVector.vector,
    <a href="#fld-e02ca.ys">ys</a> : RealVector.vector,
    <a href="#fld-e02ca.zs">zs</a> : RealVector.vector,
    <a href="#fld-e02ca.weights">weights</a> : RealVector.vector option,
    <a href="#fld-e02ca.degreex">degreeX</a> : int,
    <a href="#fld-e02ca.degreey">degreeY</a> : int
  } -&gt; ChebFit.fit2d_result
  val <a href="#val-nag_2d_cheb_fit">nag_2d_cheb_fit</a> : {
    <a href="#fld-nag_2d_cheb_fit.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_2d_cheb_fit.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_2d_cheb_fit.zs">zs</a> : RealVector.vector,
    <a href="#fld-nag_2d_cheb_fit.weights">weights</a> : RealVector.vector option,
    <a href="#fld-nag_2d_cheb_fit.degreex">degreeX</a> : int,
    <a href="#fld-nag_2d_cheb_fit.degreey">degreeY</a> : int
  } -&gt; ChebFit.fit2d_result
  val <a href="#val-e02cb">e02cb</a> : ChebFit.poly2d * real * real -&gt; real
  val <a href="#val-nag_2d_cheb_eval">nag_2d_cheb_eval</a> : ChebFit.poly2d * real * real -&gt; real
  val <a href="#val-e02da">e02da</a> : {
    <a href="#fld-e02da.xs">xs</a> : RealVector.vector,
    <a href="#fld-e02da.ys">ys</a> : RealVector.vector,
    <a href="#fld-e02da.zs">zs</a> : RealVector.vector,
    <a href="#fld-e02da.weights">weights</a> : RealVector.vector option,
    <a href="#fld-e02da.interiorknotsx">interiorKnotsX</a> : RealVector.vector,
    <a href="#fld-e02da.interiorknotsy">interiorKnotsY</a> : RealVector.vector,
    <a href="#fld-e02da.degreex">degreeX</a> : int,
    <a href="#fld-e02da.degreey">degreeY</a> : int
  } -&gt; BSplineFit.surface
  val <a href="#val-nag_2d_spline_fit_knots">nag_2d_spline_fit_knots</a> : {
    <a href="#fld-nag_2d_spline_fit_knots.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_knots.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_knots.zs">zs</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_knots.weights">weights</a> : RealVector.vector option,
    <a href="#fld-nag_2d_spline_fit_knots.interiorknotsx">interiorKnotsX</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_knots.interiorknotsy">interiorKnotsY</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_knots.degreex">degreeX</a> : int,
    <a href="#fld-nag_2d_spline_fit_knots.degreey">degreeY</a> : int
  } -&gt; BSplineFit.surface
  val <a href="#val-e02db">e02db</a> : BSplineFit.surface * real * real -&gt; real
  val <a href="#val-nag_2d_spline_eval">nag_2d_spline_eval</a> : BSplineFit.surface * real * real -&gt; real
  val <a href="#val-e02dc">e02dc</a> : {
    <a href="#fld-e02dc.xgrid">xGrid</a> : RealVector.vector,
    <a href="#fld-e02dc.ygrid">yGrid</a> : RealVector.vector,
    <a href="#fld-e02dc.zgrid">zGrid</a> : Tensor.f64,
    <a href="#fld-e02dc.interiorknotsx">interiorKnotsX</a> : RealVector.vector,
    <a href="#fld-e02dc.interiorknotsy">interiorKnotsY</a> : RealVector.vector,
    <a href="#fld-e02dc.degreex">degreeX</a> : int,
    <a href="#fld-e02dc.degreey">degreeY</a> : int
  } -&gt; BSplineFit.surface
  val <a href="#val-nag_2d_spline_fit_grid">nag_2d_spline_fit_grid</a> : {
    <a href="#fld-nag_2d_spline_fit_grid.xgrid">xGrid</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_grid.ygrid">yGrid</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_grid.zgrid">zGrid</a> : Tensor.f64,
    <a href="#fld-nag_2d_spline_fit_grid.interiorknotsx">interiorKnotsX</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_grid.interiorknotsy">interiorKnotsY</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_grid.degreex">degreeX</a> : int,
    <a href="#fld-nag_2d_spline_fit_grid.degreey">degreeY</a> : int
  } -&gt; BSplineFit.surface
  val <a href="#val-e02dd">e02dd</a> : {
    <a href="#fld-e02dd.xs">xs</a> : RealVector.vector,
    <a href="#fld-e02dd.ys">ys</a> : RealVector.vector,
    <a href="#fld-e02dd.zs">zs</a> : RealVector.vector,
    <a href="#fld-e02dd.weights">weights</a> : RealVector.vector option,
    <a href="#fld-e02dd.degreex">degreeX</a> : int,
    <a href="#fld-e02dd.degreey">degreeY</a> : int,
    <a href="#fld-e02dd.smoothing">smoothing</a> : real
  } -&gt; BSplineFit.surface
  val <a href="#val-nag_2d_spline_fit_scat">nag_2d_spline_fit_scat</a> : {
    <a href="#fld-nag_2d_spline_fit_scat.xs">xs</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_scat.ys">ys</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_scat.zs">zs</a> : RealVector.vector,
    <a href="#fld-nag_2d_spline_fit_scat.weights">weights</a> : RealVector.vector option,
    <a href="#fld-nag_2d_spline_fit_scat.degreex">degreeX</a> : int,
    <a href="#fld-nag_2d_spline_fit_scat.degreey">degreeY</a> : int,
    <a href="#fld-nag_2d_spline_fit_scat.smoothing">smoothing</a> : real
  } -&gt; BSplineFit.surface
  val <a href="#val-e02de">e02de</a> : BSplineFit.surface * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-nag_2d_spline_eval_vec">nag_2d_spline_eval_vec</a> : BSplineFit.surface * Tensor.f64 -&gt; Tensor.f64
  val <a href="#val-e02df">e02df</a> : BSplineFit.surface * RealVector.vector * RealVector.vector -&gt; Tensor.f64
  val <a href="#val-nag_2d_spline_eval_rect">nag_2d_spline_eval_rect</a> : BSplineFit.surface * RealVector.vector * RealVector.vector -&gt; Tensor.f64
  val <a href="#val-e02ga">e02ga</a> : {<a href="#fld-e02ga.design">design</a> : Tensor.f64, <a href="#fld-e02ga.rhs">rhs</a> : RealVector.vector} -&gt; MinimaxFit.l1_result
  val <a href="#val-nag_lin_l1_fit">nag_lin_l1_fit</a> : {<a href="#fld-nag_lin_l1_fit.design">design</a> : Tensor.f64, <a href="#fld-nag_lin_l1_fit.rhs">rhs</a> : RealVector.vector} -&gt; MinimaxFit.l1_result
  val <a href="#val-e02gc">e02gc</a> : {<a href="#fld-e02gc.design">design</a> : Tensor.f64, <a href="#fld-e02gc.rhs">rhs</a> : RealVector.vector} -&gt; MinimaxFit.linf_result
  val <a href="#val-nag_lin_linf_fit">nag_lin_linf_fit</a> : {<a href="#fld-nag_lin_linf_fit.design">design</a> : Tensor.f64, <a href="#fld-nag_lin_linf_fit.rhs">rhs</a> : RealVector.vector} -&gt; MinimaxFit.linf_result
  val <a href="#val-e02ra">e02ra</a> : {<a href="#fld-e02ra.coeffs">coeffs</a> : RealVector.vector, <a href="#fld-e02ra.numdeg">numDeg</a> : int, <a href="#fld-e02ra.dendeg">denDeg</a> : int} -&gt; RationalApprox.t
  val <a href="#val-nag_pade_approximant">nag_pade_approximant</a> : {<a href="#fld-nag_pade_approximant.coeffs">coeffs</a> : RealVector.vector, <a href="#fld-nag_pade_approximant.numdeg">numDeg</a> : int, <a href="#fld-nag_pade_approximant.dendeg">denDeg</a> : int} -&gt; RationalApprox.t
  val <a href="#val-e02rb">e02rb</a> : RationalApprox.t * real -&gt; real
  val <a href="#val-nag_pade_eval">nag_pade_eval</a> : RationalApprox.t * real -&gt; real
end
</pre>

## 1D Chebyshev Series and Minimax Fitting

### <a name="val-e02ad"></a>`e02ad`

```sml
val e02ad : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  degree : int,
  domain : (real * real) option
} -> ChebFit.fit1d_result
```

`e02ad {xs, ys, weights, degree, domain}` computes a weighted least-squares 1D Chebyshev polynomial fit.

**Equivalents** NAG [`e02ad`](#val-e02ad) ([`nag_1d_cheb_fit`](#val-nag_1d_cheb_fit)); [`ChebFit.fit1d`](../../../math/interp/sig/CHEB_FIT.md#val-fit1d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02ad.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e02ad.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e02ad.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-e02ad.degree"></a>`degree` | `int` |  |
| <a name="fld-e02ad.domain"></a>`domain` | `(real * real) option` |  |

### <a name="val-nag_1d_cheb_fit"></a>`nag_1d_cheb_fit`

```sml
val nag_1d_cheb_fit : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  degree : int,
  domain : (real * real) option
} -> ChebFit.fit1d_result
```

`nag_1d_cheb_fit args` computes a weighted LS 1D Chebyshev fit ([`e02ad`](#val-e02ad)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_1d_cheb_fit.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_1d_cheb_fit.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_1d_cheb_fit.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_1d_cheb_fit.degree"></a>`degree` | `int` |  |
| <a name="fld-nag_1d_cheb_fit.domain"></a>`domain` | `(real * real) option` |  |

### <a name="val-e02ae"></a>`e02ae`

```sml
val e02ae : ChebFit.poly1d * real -> real
```

`e02ae (p, x)` evaluates 1D Chebyshev series `p` at `x` via Clenshaw's algorithm.

**Equivalents** NAG [`e02ae`](#val-e02ae) ([`nag_1d_cheb_eval`](#val-nag_1d_cheb_eval)); [`ChebFit.eval1d`](../../../math/interp/sig/CHEB_FIT.md#val-eval1d).

### <a name="val-nag_1d_cheb_eval"></a>`nag_1d_cheb_eval`

```sml
val nag_1d_cheb_eval : ChebFit.poly1d * real -> real
```

`nag_1d_cheb_eval (p, x)` evaluates 1D Chebyshev series `p` at `x` ([`e02ae`](#val-e02ae)).

### <a name="val-e02af"></a>`e02af`

```sml
val e02af : {f : real -> real, a : real, b : real, degree : int} -> ChebFit.poly1d
```

`e02af {f, a, b, degree}` computes the degree-`degree` Chebyshev-Lobatto interpolant of `f` on `[a, b]`.

**Equivalents** NAG [`e02af`](#val-e02af) ([`nag_1d_cheb_interp`](#val-nag_1d_cheb_interp)); [`ChebFit.interp1d`](../../../math/interp/sig/CHEB_FIT.md#val-interp1d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02af.f"></a>`f` | `real -> real` |  |
| <a name="fld-e02af.a"></a>`a` | `real` |  |
| <a name="fld-e02af.b"></a>`b` | `real` |  |
| <a name="fld-e02af.degree"></a>`degree` | `int` |  |

### <a name="val-nag_1d_cheb_interp"></a>`nag_1d_cheb_interp`

```sml
val nag_1d_cheb_interp : {f : real -> real, a : real, b : real, degree : int} -> ChebFit.poly1d
```

`nag_1d_cheb_interp args` computes the Chebyshev-Lobatto interpolant ([`e02af`](#val-e02af)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_1d_cheb_interp.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_1d_cheb_interp.a"></a>`a` | `real` |  |
| <a name="fld-nag_1d_cheb_interp.b"></a>`b` | `real` |  |
| <a name="fld-nag_1d_cheb_interp.degree"></a>`degree` | `int` |  |

### <a name="val-e02ag"></a>`e02ag`

```sml
val e02ag : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  maxDegree : int,
  domain : (real * real) option
} -> ChebFit.fit1d_result vector
```

`e02ag {xs, ys, weights, maxDegree, domain}` returns weighted LS 1D Chebyshev fits across all degrees `0 .. maxDegree`.

**Equivalents** NAG [`e02ag`](#val-e02ag) ([`nag_1d_cheb_fit_degrees`](#val-nag_1d_cheb_fit_degrees)); [`ChebFit.fit1dAllDegrees`](../../../math/interp/sig/CHEB_FIT.md#val-fit1dalldegrees).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02ag.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e02ag.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e02ag.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-e02ag.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-e02ag.domain"></a>`domain` | `(real * real) option` |  |

### <a name="val-nag_1d_cheb_fit_degrees"></a>`nag_1d_cheb_fit_degrees`

```sml
val nag_1d_cheb_fit_degrees : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  maxDegree : int,
  domain : (real * real) option
} -> ChebFit.fit1d_result vector
```

`nag_1d_cheb_fit_degrees args` computes weighted LS Chebyshev fits across degrees `0 .. maxDegree` ([`e02ag`](#val-e02ag)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_1d_cheb_fit_degrees.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_1d_cheb_fit_degrees.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_1d_cheb_fit_degrees.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_1d_cheb_fit_degrees.maxdegree"></a>`maxDegree` | `int` |  |
| <a name="fld-nag_1d_cheb_fit_degrees.domain"></a>`domain` | `(real * real) option` |  |

### <a name="val-e02ah"></a>`e02ah`

```sml
val e02ah : ChebFit.poly1d -> ChebFit.poly1d
```

`e02ah p` computes the exact derivative 1D Chebyshev series `p'`.

**Equivalents** NAG [`e02ah`](#val-e02ah) ([`nag_1d_cheb_deriv`](#val-nag_1d_cheb_deriv)); [`ChebFit.deriv1d`](../../../math/interp/sig/CHEB_FIT.md#val-deriv1d).

### <a name="val-nag_1d_cheb_deriv"></a>`nag_1d_cheb_deriv`

```sml
val nag_1d_cheb_deriv : ChebFit.poly1d -> ChebFit.poly1d
```

`nag_1d_cheb_deriv p` differentiates 1D Chebyshev series `p` ([`e02ah`](#val-e02ah)).

### <a name="val-e02aj"></a>`e02aj`

```sml
val e02aj : ChebFit.poly1d * real -> ChebFit.poly1d
```

`e02aj (p, constAtA)` computes the exact indefinite integral of 1D Chebyshev series `p` with value `constAtA` at the left endpoint.

**Equivalents** NAG [`e02aj`](#val-e02aj) ([`nag_1d_cheb_intg`](#val-nag_1d_cheb_intg)); [`ChebFit.antideriv1d`](../../../math/interp/sig/CHEB_FIT.md#val-antideriv1d).

### <a name="val-nag_1d_cheb_intg"></a>`nag_1d_cheb_intg`

```sml
val nag_1d_cheb_intg : ChebFit.poly1d * real -> ChebFit.poly1d
```

`nag_1d_cheb_intg (p, constAtA)` integrates 1D Chebyshev series `p` ([`e02aj`](#val-e02aj)).

### <a name="val-e02ak"></a>`e02ak`

```sml
val e02ak : ChebFit.poly1d * real -> real
```

`e02ak (p, x)` evaluates normalized 1D Chebyshev series `p` at `x` in `[a, b]`.

**Equivalents** NAG [`e02ak`](#val-e02ak) ([`nag_1d_cheb_eval2`](#val-nag_1d_cheb_eval2)); [`ChebFit.eval1d`](../../../math/interp/sig/CHEB_FIT.md#val-eval1d).

### <a name="val-nag_1d_cheb_eval2"></a>`nag_1d_cheb_eval2`

```sml
val nag_1d_cheb_eval2 : ChebFit.poly1d * real -> real
```

`nag_1d_cheb_eval2 (p, x)` evaluates 1D Chebyshev series `p` at `x` ([`e02ak`](#val-e02ak)).

### <a name="val-e02al"></a>`e02al`

```sml
val e02al : {f : real -> real, a : real, b : real, degree : int, tol : real option} -> MinimaxFit.remez_result
```

`e02al {f, a, b, degree, tol}` computes the continuous minimax polynomial of degree `degree` on `[a, b]` via Remez exchange.

**Equivalents** NAG [`e02al`](#val-e02al) ([`nag_1d_minimax_polynomial`](#val-nag_1d_minimax_polynomial)); [`MinimaxFit.remez`](../../../math/interp/sig/MINIMAX_FIT.md#val-remez).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02al.f"></a>`f` | `real -> real` |  |
| <a name="fld-e02al.a"></a>`a` | `real` |  |
| <a name="fld-e02al.b"></a>`b` | `real` |  |
| <a name="fld-e02al.degree"></a>`degree` | `int` |  |
| <a name="fld-e02al.tol"></a>`tol` | `real option` |  |

### <a name="val-nag_1d_minimax_polynomial"></a>`nag_1d_minimax_polynomial`

```sml
val nag_1d_minimax_polynomial : {f : real -> real, a : real, b : real, degree : int, tol : real option} -> MinimaxFit.remez_result
```

`nag_1d_minimax_polynomial args` computes the continuous Remez minimax polynomial ([`e02al`](#val-e02al)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_1d_minimax_polynomial.f"></a>`f` | `real -> real` |  |
| <a name="fld-nag_1d_minimax_polynomial.a"></a>`a` | `real` |  |
| <a name="fld-nag_1d_minimax_polynomial.b"></a>`b` | `real` |  |
| <a name="fld-nag_1d_minimax_polynomial.degree"></a>`degree` | `int` |  |
| <a name="fld-nag_1d_minimax_polynomial.tol"></a>`tol` | `real option` |  |

## 1D FITPACK B-Spline Curve Fitting

### <a name="val-e02ba"></a>`e02ba`

```sml
val e02ba : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  interiorKnots : RealVector.vector,
  degree : int
} -> BSplineFit.curve
```

`e02ba {xs, ys, weights, interiorKnots, degree}` fits a fixed-knot weighted LS 1D B-spline curve.

**Equivalents** NAG [`e02ba`](#val-e02ba) ([`nag_1d_spline_fit_knots`](#val-nag_1d_spline_fit_knots)); [`BSplineFit.fitCurveLS`](../../../math/interp/sig/BSPLINE_FIT.md#val-fitcurvels).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02ba.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e02ba.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e02ba.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-e02ba.interiorknots"></a>`interiorKnots` | `RealVector.vector` |  |
| <a name="fld-e02ba.degree"></a>`degree` | `int` |  |

### <a name="val-nag_1d_spline_fit_knots"></a>`nag_1d_spline_fit_knots`

```sml
val nag_1d_spline_fit_knots : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  interiorKnots : RealVector.vector,
  degree : int
} -> BSplineFit.curve
```

`nag_1d_spline_fit_knots args` fits a fixed-knot weighted LS 1D B-spline curve ([`e02ba`](#val-e02ba)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_1d_spline_fit_knots.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_1d_spline_fit_knots.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_1d_spline_fit_knots.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_1d_spline_fit_knots.interiorknots"></a>`interiorKnots` | `RealVector.vector` |  |
| <a name="fld-nag_1d_spline_fit_knots.degree"></a>`degree` | `int` |  |

### <a name="val-e02bb"></a>`e02bb`

```sml
val e02bb : BSplineFit.curve * real -> real
```

`e02bb (c, x)` evaluates 1D B-spline curve `c` at `x`.

**Equivalents** NAG [`e02bb`](#val-e02bb) ([`nag_1d_spline_eval`](#val-nag_1d_spline_eval)); [`BSplineFit.evalCurve`](../../../math/interp/sig/BSPLINE_FIT.md#val-evalcurve).

### <a name="val-nag_1d_spline_eval"></a>`nag_1d_spline_eval`

```sml
val nag_1d_spline_eval : BSplineFit.curve * real -> real
```

`nag_1d_spline_eval (c, x)` evaluates 1D B-spline curve `c` at `x` ([`e02bb`](#val-e02bb)).

### <a name="val-e02bc"></a>`e02bc`

```sml
val e02bc : BSplineFit.curve * int * real -> RealVector.vector
```

`e02bc (c, maxOrder, x)` evaluates derivatives of orders `0 .. maxOrder` of 1D B-spline `c` at `x`.

**Equivalents** NAG [`e02bc`](#val-e02bc) ([`nag_1d_spline_eval_deriv`](#val-nag_1d_spline_eval_deriv)); [`BSplineFit.derivCurveAll`](../../../math/interp/sig/BSPLINE_FIT.md#val-derivcurveall).

### <a name="val-nag_1d_spline_eval_deriv"></a>`nag_1d_spline_eval_deriv`

```sml
val nag_1d_spline_eval_deriv : BSplineFit.curve * int * real -> RealVector.vector
```

`nag_1d_spline_eval_deriv (c, maxOrder, x)` evaluates derivatives of `c` at `x` ([`e02bc`](#val-e02bc)).

### <a name="val-e02bd"></a>`e02bd`

```sml
val e02bd : BSplineFit.curve * real * real -> real
```

`e02bd (c, a, b)` computes the exact definite integral of 1D B-spline `c` over `[a, b]`.

**Equivalents** NAG [`e02bd`](#val-e02bd) ([`nag_1d_spline_intg`](#val-nag_1d_spline_intg)); [`BSplineFit.integrateCurve`](../../../math/interp/sig/BSPLINE_FIT.md#val-integratecurve).

### <a name="val-nag_1d_spline_intg"></a>`nag_1d_spline_intg`

```sml
val nag_1d_spline_intg : BSplineFit.curve * real * real -> real
```

`nag_1d_spline_intg (c, a, b)` computes the definite integral of 1D B-spline `c` ([`e02bd`](#val-e02bd)).

### <a name="val-e02be"></a>`e02be`

```sml
val e02be : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  degree : int,
  smoothing : real
} -> BSplineFit.curve
```

`e02be {xs, ys, weights, degree, smoothing}` computes an automatic-knot FITPACK smoothing 1D B-spline.

**Equivalents** NAG [`e02be`](#val-e02be) ([`nag_1d_spline_fit`](#val-nag_1d_spline_fit)); [`BSplineFit.fitCurveSmooth`](../../../math/interp/sig/BSPLINE_FIT.md#val-fitcurvesmooth).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02be.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e02be.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e02be.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-e02be.degree"></a>`degree` | `int` |  |
| <a name="fld-e02be.smoothing"></a>`smoothing` | `real` |  |

### <a name="val-nag_1d_spline_fit"></a>`nag_1d_spline_fit`

```sml
val nag_1d_spline_fit : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  weights : RealVector.vector option,
  degree : int,
  smoothing : real
} -> BSplineFit.curve
```

`nag_1d_spline_fit args` computes an automatic-knot FITPACK smoothing 1D B-spline ([`e02be`](#val-e02be)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_1d_spline_fit.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_1d_spline_fit.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_1d_spline_fit.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_1d_spline_fit.degree"></a>`degree` | `int` |  |
| <a name="fld-nag_1d_spline_fit.smoothing"></a>`smoothing` | `real` |  |

### <a name="val-e02bf"></a>`e02bf`

```sml
val e02bf : BSplineFit.curve * Tensor.f64 -> Tensor.f64
```

`e02bf (c, xs)` batch-evaluates 1D B-spline `c` over `f64` tensor `xs`.

**Equivalents** NAG [`e02bf`](#val-e02bf) ([`nag_1d_spline_eval_vec`](#val-nag_1d_spline_eval_vec)); [`BSplineFit.evalCurveBatch`](../../../math/interp/sig/BSPLINE_FIT.md#val-evalcurvebatch).

### <a name="val-nag_1d_spline_eval_vec"></a>`nag_1d_spline_eval_vec`

```sml
val nag_1d_spline_eval_vec : BSplineFit.curve * Tensor.f64 -> Tensor.f64
```

`nag_1d_spline_eval_vec (c, xs)` batch-evaluates 1D B-spline `c` ([`e02bf`](#val-e02bf)).

### <a name="val-e02bg"></a>`e02bg`

```sml
val e02bg : BSplineFit.curve * int * real -> real
```

`e02bg (c, order, x)` evaluates the `order`\-th derivative of 1D B-spline `c` at `x`.

**Equivalents** NAG [`e02bg`](#val-e02bg) ([`nag_1d_spline_eval_deriv_order`](#val-nag_1d_spline_eval_deriv_order)); [`BSplineFit.derivCurve`](../../../math/interp/sig/BSPLINE_FIT.md#val-derivcurve).

### <a name="val-nag_1d_spline_eval_deriv_order"></a>`nag_1d_spline_eval_deriv_order`

```sml
val nag_1d_spline_eval_deriv_order : BSplineFit.curve * int * real -> real
```

`nag_1d_spline_eval_deriv_order (c, order, x)` evaluates the `order`\-th derivative of `c` ([`e02bg`](#val-e02bg)).

## 2D Chebyshev and FITPACK B-Spline Surface Fitting

### <a name="val-e02ca"></a>`e02ca`

```sml
val e02ca : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  weights : RealVector.vector option,
  degreeX : int,
  degreeY : int
} -> ChebFit.fit2d_result
```

`e02ca {xs, ys, zs, weights, degreeX, degreeY}` computes a weighted LS 2D Chebyshev polynomial surface fit.

**Equivalents** NAG [`e02ca`](#val-e02ca) ([`nag_2d_cheb_fit`](#val-nag_2d_cheb_fit)); [`ChebFit.fit2d`](../../../math/interp/sig/CHEB_FIT.md#val-fit2d).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02ca.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e02ca.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e02ca.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-e02ca.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-e02ca.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-e02ca.degreey"></a>`degreeY` | `int` |  |

### <a name="val-nag_2d_cheb_fit"></a>`nag_2d_cheb_fit`

```sml
val nag_2d_cheb_fit : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  weights : RealVector.vector option,
  degreeX : int,
  degreeY : int
} -> ChebFit.fit2d_result
```

`nag_2d_cheb_fit args` computes a weighted LS 2D Chebyshev surface fit ([`e02ca`](#val-e02ca)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_2d_cheb_fit.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_2d_cheb_fit.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_2d_cheb_fit.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-nag_2d_cheb_fit.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_2d_cheb_fit.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-nag_2d_cheb_fit.degreey"></a>`degreeY` | `int` |  |

### <a name="val-e02cb"></a>`e02cb`

```sml
val e02cb : ChebFit.poly2d * real * real -> real
```

`e02cb (p, x, y)` evaluates 2D Chebyshev series `p` at `(x, y)`.

**Equivalents** NAG [`e02cb`](#val-e02cb) ([`nag_2d_cheb_eval`](#val-nag_2d_cheb_eval)); [`ChebFit.eval2d`](../../../math/interp/sig/CHEB_FIT.md#val-eval2d).

### <a name="val-nag_2d_cheb_eval"></a>`nag_2d_cheb_eval`

```sml
val nag_2d_cheb_eval : ChebFit.poly2d * real * real -> real
```

`nag_2d_cheb_eval (p, x, y)` evaluates 2D Chebyshev series `p` at `(x, y)` ([`e02cb`](#val-e02cb)).

### <a name="val-e02da"></a>`e02da`

```sml
val e02da : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  weights : RealVector.vector option,
  interiorKnotsX : RealVector.vector,
  interiorKnotsY : RealVector.vector,
  degreeX : int,
  degreeY : int
} -> BSplineFit.surface
```

`e02da args` fits a fixed-knot weighted LS 2D tensor-product B-spline surface to scattered data.

**Equivalents** NAG [`e02da`](#val-e02da) ([`nag_2d_spline_fit_knots`](#val-nag_2d_spline_fit_knots)); [`BSplineFit.fitSurfaceLS`](../../../math/interp/sig/BSPLINE_FIT.md#val-fitsurfacels).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02da.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e02da.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e02da.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-e02da.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-e02da.interiorknotsx"></a>`interiorKnotsX` | `RealVector.vector` |  |
| <a name="fld-e02da.interiorknotsy"></a>`interiorKnotsY` | `RealVector.vector` |  |
| <a name="fld-e02da.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-e02da.degreey"></a>`degreeY` | `int` |  |

### <a name="val-nag_2d_spline_fit_knots"></a>`nag_2d_spline_fit_knots`

```sml
val nag_2d_spline_fit_knots : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  weights : RealVector.vector option,
  interiorKnotsX : RealVector.vector,
  interiorKnotsY : RealVector.vector,
  degreeX : int,
  degreeY : int
} -> BSplineFit.surface
```

`nag_2d_spline_fit_knots args` fits a fixed-knot 2D B-spline surface ([`e02da`](#val-e02da)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_2d_spline_fit_knots.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_knots.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_knots.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_knots.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_2d_spline_fit_knots.interiorknotsx"></a>`interiorKnotsX` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_knots.interiorknotsy"></a>`interiorKnotsY` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_knots.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-nag_2d_spline_fit_knots.degreey"></a>`degreeY` | `int` |  |

### <a name="val-e02db"></a>`e02db`

```sml
val e02db : BSplineFit.surface * real * real -> real
```

`e02db (s, x, y)` evaluates 2D B-spline surface `s` at `(x, y)`.

**Equivalents** NAG [`e02db`](#val-e02db) ([`nag_2d_spline_eval`](#val-nag_2d_spline_eval)); [`BSplineFit.evalSurface`](../../../math/interp/sig/BSPLINE_FIT.md#val-evalsurface).

### <a name="val-nag_2d_spline_eval"></a>`nag_2d_spline_eval`

```sml
val nag_2d_spline_eval : BSplineFit.surface * real * real -> real
```

`nag_2d_spline_eval (s, x, y)` evaluates 2D B-spline surface `s` at `(x, y)` ([`e02db`](#val-e02db)).

### <a name="val-e02dc"></a>`e02dc`

```sml
val e02dc : {
  xGrid : RealVector.vector,
  yGrid : RealVector.vector,
  zGrid : Tensor.f64,
  interiorKnotsX : RealVector.vector,
  interiorKnotsY : RealVector.vector,
  degreeX : int,
  degreeY : int
} -> BSplineFit.surface
```

`e02dc args` fits a fixed-knot weighted LS 2D B-spline surface on rectangular grid `xGrid x yGrid`.

**Equivalents** NAG [`e02dc`](#val-e02dc) ([`nag_2d_spline_fit_grid`](#val-nag_2d_spline_fit_grid)); [`BSplineFit.fitSurfaceGridLS`](../../../math/interp/sig/BSPLINE_FIT.md#val-fitsurfacegridls).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02dc.xgrid"></a>`xGrid` | `RealVector.vector` |  |
| <a name="fld-e02dc.ygrid"></a>`yGrid` | `RealVector.vector` |  |
| <a name="fld-e02dc.zgrid"></a>`zGrid` | `Tensor.f64` |  |
| <a name="fld-e02dc.interiorknotsx"></a>`interiorKnotsX` | `RealVector.vector` |  |
| <a name="fld-e02dc.interiorknotsy"></a>`interiorKnotsY` | `RealVector.vector` |  |
| <a name="fld-e02dc.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-e02dc.degreey"></a>`degreeY` | `int` |  |

### <a name="val-nag_2d_spline_fit_grid"></a>`nag_2d_spline_fit_grid`

```sml
val nag_2d_spline_fit_grid : {
  xGrid : RealVector.vector,
  yGrid : RealVector.vector,
  zGrid : Tensor.f64,
  interiorKnotsX : RealVector.vector,
  interiorKnotsY : RealVector.vector,
  degreeX : int,
  degreeY : int
} -> BSplineFit.surface
```

`nag_2d_spline_fit_grid args` fits a fixed-knot 2D B-spline surface on a rectangular grid ([`e02dc`](#val-e02dc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_2d_spline_fit_grid.xgrid"></a>`xGrid` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_grid.ygrid"></a>`yGrid` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_grid.zgrid"></a>`zGrid` | `Tensor.f64` |  |
| <a name="fld-nag_2d_spline_fit_grid.interiorknotsx"></a>`interiorKnotsX` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_grid.interiorknotsy"></a>`interiorKnotsY` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_grid.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-nag_2d_spline_fit_grid.degreey"></a>`degreeY` | `int` |  |

### <a name="val-e02dd"></a>`e02dd`

```sml
val e02dd : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  weights : RealVector.vector option,
  degreeX : int,
  degreeY : int,
  smoothing : real
} -> BSplineFit.surface
```

`e02dd args` computes an automatic-knot FITPACK smoothing 2D B-spline surface.

**Equivalents** NAG [`e02dd`](#val-e02dd) ([`nag_2d_spline_fit_scat`](#val-nag_2d_spline_fit_scat)); [`BSplineFit.fitSurfaceSmooth`](../../../math/interp/sig/BSPLINE_FIT.md#val-fitsurfacesmooth).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02dd.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-e02dd.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-e02dd.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-e02dd.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-e02dd.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-e02dd.degreey"></a>`degreeY` | `int` |  |
| <a name="fld-e02dd.smoothing"></a>`smoothing` | `real` |  |

### <a name="val-nag_2d_spline_fit_scat"></a>`nag_2d_spline_fit_scat`

```sml
val nag_2d_spline_fit_scat : {
  xs : RealVector.vector,
  ys : RealVector.vector,
  zs : RealVector.vector,
  weights : RealVector.vector option,
  degreeX : int,
  degreeY : int,
  smoothing : real
} -> BSplineFit.surface
```

`nag_2d_spline_fit_scat args` computes an automatic-knot FITPACK smoothing 2D B-spline surface ([`e02dd`](#val-e02dd)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_2d_spline_fit_scat.xs"></a>`xs` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_scat.ys"></a>`ys` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_scat.zs"></a>`zs` | `RealVector.vector` |  |
| <a name="fld-nag_2d_spline_fit_scat.weights"></a>`weights` | `RealVector.vector option` |  |
| <a name="fld-nag_2d_spline_fit_scat.degreex"></a>`degreeX` | `int` |  |
| <a name="fld-nag_2d_spline_fit_scat.degreey"></a>`degreeY` | `int` |  |
| <a name="fld-nag_2d_spline_fit_scat.smoothing"></a>`smoothing` | `real` |  |

### <a name="val-e02de"></a>`e02de`

```sml
val e02de : BSplineFit.surface * Tensor.f64 -> Tensor.f64
```

`e02de (s, points)` batch-evaluates 2D B-spline surface `s` over `[..., 2]` tensor `points`.

**Equivalents** NAG [`e02de`](#val-e02de) ([`nag_2d_spline_eval_vec`](#val-nag_2d_spline_eval_vec)); [`BSplineFit.evalSurfaceBatch`](../../../math/interp/sig/BSPLINE_FIT.md#val-evalsurfacebatch).

### <a name="val-nag_2d_spline_eval_vec"></a>`nag_2d_spline_eval_vec`

```sml
val nag_2d_spline_eval_vec : BSplineFit.surface * Tensor.f64 -> Tensor.f64
```

`nag_2d_spline_eval_vec (s, points)` batch-evaluates 2D B-spline surface `s` ([`e02de`](#val-e02de)).

### <a name="val-e02df"></a>`e02df`

```sml
val e02df : BSplineFit.surface * RealVector.vector * RealVector.vector -> Tensor.f64
```

`e02df (s, xs, ys)` evaluates 2D B-spline surface `s` on the separable grid `xs x ys`.

**Equivalents** NAG [`e02df`](#val-e02df) ([`nag_2d_spline_eval_rect`](#val-nag_2d_spline_eval_rect)); [`BSplineFit.evalSurfaceGrid`](../../../math/interp/sig/BSPLINE_FIT.md#val-evalsurfacegrid).

### <a name="val-nag_2d_spline_eval_rect"></a>`nag_2d_spline_eval_rect`

```sml
val nag_2d_spline_eval_rect : BSplineFit.surface * RealVector.vector * RealVector.vector -> Tensor.f64
```

`nag_2d_spline_eval_rect (s, xs, ys)` evaluates 2D B-spline surface `s` on grid `xs x ys` ([`e02df`](#val-e02df)).

## Discrete L1/L-infinity Linear Fitting &amp; Pade Approximation

### <a name="val-e02ga"></a>`e02ga`

```sml
val e02ga : {design : Tensor.f64, rhs : RealVector.vector} -> MinimaxFit.l1_result
```

`e02ga {design, rhs}` solves the overdetermined discrete L1 linear fit `min ||design @ x - rhs||_1`.

**Equivalents** NAG [`e02ga`](#val-e02ga) ([`nag_lin_l1_fit`](#val-nag_lin_l1_fit)); [`MinimaxFit.fitL1`](../../../math/interp/sig/MINIMAX_FIT.md#val-fitl1).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02ga.design"></a>`design` | `Tensor.f64` |  |
| <a name="fld-e02ga.rhs"></a>`rhs` | `RealVector.vector` |  |

### <a name="val-nag_lin_l1_fit"></a>`nag_lin_l1_fit`

```sml
val nag_lin_l1_fit : {design : Tensor.f64, rhs : RealVector.vector} -> MinimaxFit.l1_result
```

`nag_lin_l1_fit args` solves the discrete L1 linear fit ([`e02ga`](#val-e02ga)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_lin_l1_fit.design"></a>`design` | `Tensor.f64` |  |
| <a name="fld-nag_lin_l1_fit.rhs"></a>`rhs` | `RealVector.vector` |  |

### <a name="val-e02gc"></a>`e02gc`

```sml
val e02gc : {design : Tensor.f64, rhs : RealVector.vector} -> MinimaxFit.linf_result
```

`e02gc {design, rhs}` solves the overdetermined discrete L-infinity linear fit `min ||design @ x - rhs||_inf`.

**Equivalents** NAG [`e02gc`](#val-e02gc) ([`nag_lin_linf_fit`](#val-nag_lin_linf_fit)); [`MinimaxFit.fitLinf`](../../../math/interp/sig/MINIMAX_FIT.md#val-fitlinf).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02gc.design"></a>`design` | `Tensor.f64` |  |
| <a name="fld-e02gc.rhs"></a>`rhs` | `RealVector.vector` |  |

### <a name="val-nag_lin_linf_fit"></a>`nag_lin_linf_fit`

```sml
val nag_lin_linf_fit : {design : Tensor.f64, rhs : RealVector.vector} -> MinimaxFit.linf_result
```

`nag_lin_linf_fit args` solves the discrete L-infinity linear fit ([`e02gc`](#val-e02gc)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_lin_linf_fit.design"></a>`design` | `Tensor.f64` |  |
| <a name="fld-nag_lin_linf_fit.rhs"></a>`rhs` | `RealVector.vector` |  |

### <a name="val-e02ra"></a>`e02ra`

```sml
val e02ra : {coeffs : RealVector.vector, numDeg : int, denDeg : int} -> RationalApprox.t
```

`e02ra {coeffs, numDeg, denDeg}` computes the SVD-stabilized Robust Pade approximant of type `(numDeg, denDeg)`.

**Equivalents** NAG [`e02ra`](#val-e02ra) ([`nag_pade_approximant`](#val-nag_pade_approximant)); [`RationalApprox.pade`](../../../math/interp/sig/RATIONAL_APPROX.md#val-pade).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-e02ra.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-e02ra.numdeg"></a>`numDeg` | `int` |  |
| <a name="fld-e02ra.dendeg"></a>`denDeg` | `int` |  |

### <a name="val-nag_pade_approximant"></a>`nag_pade_approximant`

```sml
val nag_pade_approximant : {coeffs : RealVector.vector, numDeg : int, denDeg : int} -> RationalApprox.t
```

`nag_pade_approximant args` computes the Robust Pade approximant ([`e02ra`](#val-e02ra)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nag_pade_approximant.coeffs"></a>`coeffs` | `RealVector.vector` |  |
| <a name="fld-nag_pade_approximant.numdeg"></a>`numDeg` | `int` |  |
| <a name="fld-nag_pade_approximant.dendeg"></a>`denDeg` | `int` |  |

### <a name="val-e02rb"></a>`e02rb`

```sml
val e02rb : RationalApprox.t * real -> real
```

`e02rb (r, x)` evaluates Pade or rational approximant `r` at `x`.

**Equivalents** NAG [`e02rb`](#val-e02rb) ([`nag_pade_eval`](#val-nag_pade_eval)); [`RationalApprox.eval`](../../../math/interp/sig/RATIONAL_APPROX.md#val-eval).

### <a name="val-nag_pade_eval"></a>`nag_pade_eval`

```sml
val nag_pade_eval : RationalApprox.t * real -> real
```

`nag_pade_eval (r, x)` evaluates Pade or rational approximant `r` at `x` ([`e02rb`](#val-e02rb)).

---

<sub>Generated by runedoc from lib/compat/nag/interp/nag\_e02\_sig.sml; do not edit.</sub>
