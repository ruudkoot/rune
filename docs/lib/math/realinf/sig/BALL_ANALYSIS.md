# signature BALL_ANALYSIS

[Arbitrary-precision real and complex numbers](../README.md) &rsaquo; Mathematics, time, and finance &rsaquo; **BALL_ANALYSIS**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 46 of 46 entries documented |
| Tests | not listed |
| Source | [lib/math/realinf/ball\_analysis\_sig.sml](../../../../../lib/math/realinf/ball_analysis_sig.sml) |

## Synopsis

```sml
signature BALL_ANALYSIS
structure BallAnalysis :> BALL_ANALYSIS
```

| Implementation |  | Source |
| --- | --- | --- |
| [`BallAnalysis`](../str/BallAnalysis.md) |  | [lib/math/realinf/ball\_analysis.sml](../../../../../lib/math/realinf/ball_analysis.sml) |

Arbitrary-precision numerical integration, sums, limits, derivatives,
roots, FFT, and continued fractions on [`RealBall.t`](../sig/REAL_BALL.md#type-t) and [`ComplexBall.t`](../sig/COMPLEX_BALL.md#type-t).

Functions that use heuristic acceleration without a formal truncation proof
return `{value, rigor}` tagged [`MathError.Heuristic`](../../algebra/sig/MATH_ERROR.md#con-heuristic) alongside certified
routines tagged [`MathError.Certified`](../../algebra/sig/MATH_ERROR.md#con-certified).

**Equivalents** PARI/GP `intnum*`, `intcirc`, `sumalt`, `sumpos`, `sumnum*`,
`sumeulerrat`, `suminf`, `prodeuler`, `prodeulerrat`, `prodinf`,
`prodnumrat`, `limitnum`, `asympnum`, `asympnumraw`, `derivnum`, `solve`,
`solvestep`, `contfracinit`, `contfraceval`, `laurentseries`, [`fft`](#val-fft),
`fftinv`, `contfrac`, `bestappr`; FLINT `acb_dft`.

## Contents

[Types](#types) &middot;
[Numerical integration](#numerical-integration) &middot;
[Infinite sums and products](#infinite-sums-and-products) &middot;
[Limits, asymptotics, numerical derivatives, roots, and continued fractions](#limits-asymptotics-numerical-derivatives-roots-and-continued-fractions) &middot;
[Complex Fast Fourier Transform and ball continued fractions](#complex-fast-fourier-transform-and-ball-continued-fractions)

## Interface

<pre>
signature BALL_ANALYSIS =
sig
  type 'a <a href="#type-approx">approx</a> = {
    <a href="#fld-approx.value">value</a> : 'a,
    <a href="#fld-approx.rigor">rigor</a> : MathError.rigor
  }
  datatype <a href="#type-endpoint">endpoint</a> =
      <a href="#con-finite">Finite</a> of RealBall.t
    | <a href="#con-posinf">PosInf</a>
    | <a href="#con-neginf">NegInf</a>
    | <a href="#con-singfinite">SingFinite</a> of {<a href="#fld-singfinite.point">point</a> : RealBall.t, <a href="#fld-singfinite.alpha">alpha</a> : RealBall.t}
    | <a href="#con-expdecay">ExpDecay</a> of {<a href="#fld-expdecay.sign">sign</a> : int, <a href="#fld-expdecay.rate">rate</a> : RealBall.t}
  type <a href="#type-intnum_tab">intnum_tab</a>
  type <a href="#type-gauss_tab">gauss_tab</a>
  type <a href="#type-intfunc_tab">intfunc_tab</a>
  type <a href="#type-sumnum_tab">sumnum_tab</a>
  type <a href="#type-cf_tab">cf_tab</a>
  val <a href="#val-intnuminit">intNumInit</a> : int -&gt; endpoint * endpoint * int option -&gt; intnum_tab
  val <a href="#val-intnum">intNum</a> : int -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * endpoint * endpoint * intnum_tab option -&gt; ComplexBall.t approx
  val <a href="#val-intnumgaussinit">intNumGaussInit</a> : int -&gt; int option -&gt; gauss_tab
  val <a href="#val-intnumgauss">intNumGauss</a> : int -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * ComplexBall.t * ComplexBall.t * gauss_tab option -&gt; ComplexBall.t approx
  val <a href="#val-intcirc">intCirc</a> : int -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * ComplexBall.t * RealBall.t * intnum_tab option -&gt; ComplexBall.t approx
  val <a href="#val-intnumosc">intNumOsc</a> : int -&gt; (int -&gt; RealBall.t -&gt; RealBall.t) * RealBall.t * (int -&gt; RealBall.t -&gt; RealBall.t) -&gt; RealBall.t approx
  val <a href="#val-intnumromb">intNumRomb</a> : int -&gt; (int -&gt; RealBall.t -&gt; RealBall.t) * RealBall.t * RealBall.t -&gt; RealBall.t approx
  val <a href="#val-intfuncinit">intFuncInit</a> : int -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * endpoint * endpoint * intnum_tab option -&gt; intfunc_tab
  val <a href="#val-sumalt">sumAlt</a> : int -&gt; (int -&gt; IntInf.int -&gt; ComplexBall.t) * IntInf.int -&gt; ComplexBall.t approx
  val <a href="#val-sumpos">sumPos</a> : int -&gt; (int -&gt; IntInf.int -&gt; RealBall.t) * IntInf.int -&gt; RealBall.t approx
  val <a href="#val-suminf">sumInf</a> : int -&gt; (int -&gt; IntInf.int -&gt; ComplexBall.t) * IntInf.int -&gt; ComplexBall.t approx
  val <a href="#val-sumnuminit">sumNumInit</a> : int -&gt; RealBall.t option -&gt; sumnum_tab
  val <a href="#val-sumnum">sumNum</a> : int -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * IntInf.int * sumnum_tab option -&gt; ComplexBall.t approx
  val <a href="#val-sumnumapinit">sumNumApInit</a> : int -&gt; RealBall.t option -&gt; sumnum_tab
  val <a href="#val-sumnumap">sumNumAp</a> : int -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * IntInf.int * sumnum_tab option -&gt; ComplexBall.t approx
  val <a href="#val-sumnumlagrangeinit">sumNumLagrangeInit</a> : int -&gt; RealBall.t option -&gt; sumnum_tab
  val <a href="#val-sumnumlagrange">sumNumLagrange</a> : int -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * IntInf.int * sumnum_tab option -&gt; ComplexBall.t approx
  val <a href="#val-sumnummonieninit">sumNumMonienInit</a> : int -&gt; RealBall.t option -&gt; sumnum_tab
  val <a href="#val-sumnummonien">sumNumMonien</a> : int -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * IntInf.int * sumnum_tab option -&gt; ComplexBall.t approx
  val <a href="#val-sumnumrat">sumNumRat</a> : int -&gt; Rational.t vector * Rational.t vector * IntInf.int -&gt; ComplexBall.t
  val <a href="#val-sumnumsidi">sumNumSidi</a> : int -&gt; (int -&gt; IntInf.int -&gt; ComplexBall.t) * IntInf.int -&gt; ComplexBall.t approx
  val <a href="#val-sumeulerrat">sumEulerRat</a> : int -&gt; Rational.t vector * Rational.t vector * IntInf.int -&gt; RealBall.t
  val <a href="#val-prodinf">prodInf</a> : int -&gt; (int -&gt; IntInf.int -&gt; ComplexBall.t) * IntInf.int -&gt; ComplexBall.t approx
  val <a href="#val-prodeuler">prodEuler</a> : int -&gt; (int -&gt; IntInf.int -&gt; ComplexBall.t) * IntInf.int * IntInf.int -&gt; ComplexBall.t
  val <a href="#val-prodeulerrat">prodEulerRat</a> : int -&gt; Rational.t vector * Rational.t vector * IntInf.int -&gt; RealBall.t
  val <a href="#val-prodnumrat">prodNumRat</a> : int -&gt; Rational.t vector * Rational.t vector * IntInf.int -&gt; ComplexBall.t
  val <a href="#val-limitnum">limitNum</a> : int -&gt; (int -&gt; IntInf.int -&gt; ComplexBall.t) * RealBall.t option -&gt; ComplexBall.t approx
  val <a href="#val-asympnum">asympNum</a> : int -&gt; (int -&gt; IntInf.int -&gt; RealBall.t) * RealBall.t option -&gt; Rational.t list approx
  val <a href="#val-asympnumraw">asympNumRaw</a> : int -&gt; (int -&gt; IntInf.int -&gt; ComplexBall.t) * ComplexBall.t * RealBall.t option -&gt; ComplexBall.t list approx
  val <a href="#val-derivnum">derivNum</a> : int -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * ComplexBall.t * int -&gt; ComplexBall.t approx
  val <a href="#val-solvereal">solveReal</a> : int -&gt; (int -&gt; RealBall.t -&gt; RealBall.t) * RealBall.t * RealBall.t -&gt; RealBall.t approx
  val <a href="#val-solvestep">solveStep</a> : int -&gt; (int -&gt; RealBall.t -&gt; RealBall.t) * RealBall.t * RealBall.t * RealBall.t -&gt; RealBall.t option approx
  val <a href="#val-contfracinit">contFracInit</a> : RealBall.t vector * int option -&gt; cf_tab
  val <a href="#val-contfraceval">contFracEval</a> : int -&gt; cf_tab * ComplexBall.t -&gt; ComplexBall.t
  val <a href="#val-laurentseries">laurentSeries</a> : int -&gt; (int -&gt; ComplexBall.t -&gt; ComplexBall.t) * ComplexBall.t * int -&gt; {<a href="#fld-laurentseries.valuation">valuation</a> : int, <a href="#fld-laurentseries.coeffs">coeffs</a> : ComplexBall.t vector} approx
  val <a href="#val-fft">fft</a> : int -&gt; ComplexBall.t vector * ComplexBall.t vector -&gt; ComplexBall.t vector
  val <a href="#val-fftinv">fftInv</a> : int -&gt; ComplexBall.t vector * ComplexBall.t vector -&gt; ComplexBall.t vector
  val <a href="#val-contfracball">contFracBall</a> : RealBall.t * int -&gt; IntInf.int list
  val <a href="#val-bestappr">bestAppr</a> : RealBall.t * IntInf.int -&gt; Rational.t
end
</pre>

## Types

### <a name="type-approx"></a>`approx`

```sml
type 'a approx = {
  value : 'a,
  rigor : MathError.rigor
}
```

Numerical result tagged with explicit mathematical certification status.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-approx.value"></a>`value` | `'a` |  |
| <a name="fld-approx.rigor"></a>`rigor` | `MathError.rigor` |  |

### <a name="type-endpoint"></a>`endpoint`

```sml
datatype endpoint =
    Finite of RealBall.t
  | PosInf
  | NegInf
  | SingFinite of {point : RealBall.t, alpha : RealBall.t}
  | ExpDecay of {sign : int, rate : RealBall.t}
```

Integration endpoint with optional algebraic/exponential singularity behavior.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-finite"></a>`Finite` | `RealBall.t` |  |
| <a name="con-posinf"></a>`PosInf` |  |  |
| <a name="con-neginf"></a>`NegInf` |  |  |
| <a name="con-singfinite"></a>`SingFinite` | `{point : RealBall.t, alpha : RealBall.t}` | `(x - point)^alpha` endpoint behavior. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-singfinite.point"></a>`point` | `RealBall.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-singfinite.alpha"></a>`alpha` | `RealBall.t` |  |
| <a name="con-expdecay"></a>`ExpDecay` | `{sign : int, rate : RealBall.t}` | `exp(-rate * \|x\|)` decay at `+/- oo`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-expdecay.sign"></a>`sign` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-expdecay.rate"></a>`rate` | `RealBall.t` |  |

### <a name="type-intnum_tab"></a>`intnum_tab`

```sml
type intnum_tab
```

Precomputed double-exponential integration weights (`intnuminit`).

### <a name="type-gauss_tab"></a>`gauss_tab`

```sml
type gauss_tab
```

Precomputed Gauss-Legendre integration nodes and weights (`intnumgaussinit`).

### <a name="type-intfunc_tab"></a>`intfunc_tab`

```sml
type intfunc_tab
```

Precomputed function-sampling table for numerical integration (`intfuncinit`).

### <a name="type-sumnum_tab"></a>`sumnum_tab`

```sml
type sumnum_tab
```

Precomputed Euler-Maclaurin / Abel-Plana / Lagrange / Monien summation table.

### <a name="type-cf_tab"></a>`cf_tab`

```sml
type cf_tab
```

Precomputed continued-fraction evaluation structure (`contfracinit`).

## Numerical integration

### <a name="val-intnuminit"></a>`intNumInit`

```sml
val intNumInit : int -> endpoint * endpoint * int option -> intnum_tab
```

`intNumInit prec (a, b, mOpt)` precomputes double-exponential quadrature weights for interval `[a, b]`.

**Equivalents** PARI/GP `intnuminit`.

### <a name="val-intnum"></a>`intNum`

```sml
val intNum : int -> (int -> ComplexBall.t -> ComplexBall.t) * endpoint * endpoint * intnum_tab option -> ComplexBall.t approx
```

`intNum prec (f, a, b, tabOpt)` integrates `f` over `[a, b]` using double-exponential quadrature.

**Equivalents** PARI/GP `intnum`; mpmath `quad`.

### <a name="val-intnumgaussinit"></a>`intNumGaussInit`

```sml
val intNumGaussInit : int -> int option -> gauss_tab
```

`intNumGaussInit prec nOpt` precomputes `n`\-point Gauss-Legendre nodes and weights on `[-1, 1]`.

**Equivalents** PARI/GP `intnumgaussinit`.

### <a name="val-intnumgauss"></a>`intNumGauss`

```sml
val intNumGauss : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * ComplexBall.t * gauss_tab option -> ComplexBall.t approx
```

`intNumGauss prec (f, a, b, tabOpt)` integrates `f` over `[a, b]` via Gauss-Legendre quadrature.

**Equivalents** PARI/GP `intnumgauss`.

### <a name="val-intcirc"></a>`intCirc`

```sml
val intCirc : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * RealBall.t * intnum_tab option -> ComplexBall.t approx
```

`intCirc prec (f, center, radius, tabOpt)` computes the Cauchy contour integral `(1/(2*pi*i)) * oint f(z) dz` around `|z - center| = radius`.

**Equivalents** PARI/GP `intcirc`.

### <a name="val-intnumosc"></a>`intNumOsc`

```sml
val intNumOsc : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * (int -> RealBall.t -> RealBall.t) -> RealBall.t approx
```

`intNumOsc prec (f, a, phaseFunc)` integrates an oscillatory function on `[a, +oo)` via alternating zero-to-zero summation.

**Equivalents** PARI/GP `intnumosc`; mpmath `quadosc`.

### <a name="val-intnumromb"></a>`intNumRomb`

```sml
val intNumRomb : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t approx
```

`intNumRomb prec (f, a, b)` integrates `f` on `[a, b]` using Romberg extrapolation.

**Equivalents** PARI/GP `intnumromb`.

### <a name="val-intfuncinit"></a>`intFuncInit`

```sml
val intFuncInit : int -> (int -> ComplexBall.t -> ComplexBall.t) * endpoint * endpoint * intnum_tab option -> intfunc_tab
```

`intFuncInit prec (f, a, b, tabOpt)` tabulates `f` at double-exponential abscissas for repeated parameterized integrals.

**Equivalents** PARI/GP `intfuncinit`.

## Infinite sums and products

### <a name="val-sumalt"></a>`sumAlt`

```sml
val sumAlt : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx
```

`sumAlt prec (f, start)` accelerates an alternating series `sum_{k >= start} f(k)` via Cohen-Villegas-Zagier Chebyshev acceleration.

**Equivalents** PARI/GP `sumalt`; mpmath `nsum`.

### <a name="val-sumpos"></a>`sumPos`

```sml
val sumPos : int -> (int -> IntInf.int -> RealBall.t) * IntInf.int -> RealBall.t approx
```

`sumPos prec (f, start)` accelerates a positive series `sum_{k >= start} f(k)` via van Wijngaarden's condensation trick + [`sumAlt`](#val-sumalt).

**Equivalents** PARI/GP `sumpos`.

### <a name="val-suminf"></a>`sumInf`

```sml
val sumInf : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx
```

`sumInf prec (f, start)` sums a rapidly convergent series until terms drop below working precision.

**Equivalents** PARI/GP `suminf`.

### <a name="val-sumnuminit"></a>`sumNumInit`

```sml
val sumNumInit : int -> RealBall.t option -> sumnum_tab
```

`sumNumInit prec asympOpt` precomputes Euler-Maclaurin summation weights.

**Equivalents** PARI/GP `sumnuminit`.

### <a name="val-sumnum"></a>`sumNum`

```sml
val sumNum : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx
```

`sumNum prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Euler-Maclaurin summation.

**Equivalents** PARI/GP `sumnum`.

### <a name="val-sumnumapinit"></a>`sumNumApInit`

```sml
val sumNumApInit : int -> RealBall.t option -> sumnum_tab
```

`sumNumApInit prec asympOpt` precomputes Abel-Plana summation weights.

**Equivalents** PARI/GP `sumnumapinit`.

### <a name="val-sumnumap"></a>`sumNumAp`

```sml
val sumNumAp : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx
```

`sumNumAp prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Abel-Plana quadrature.

**Equivalents** PARI/GP `sumnumap`.

### <a name="val-sumnumlagrangeinit"></a>`sumNumLagrangeInit`

```sml
val sumNumLagrangeInit : int -> RealBall.t option -> sumnum_tab
```

`sumNumLagrangeInit prec asympOpt` precomputes Lagrange-interpolation summation weights.

**Equivalents** PARI/GP `sumnumlagrangeinit`.

### <a name="val-sumnumlagrange"></a>`sumNumLagrange`

```sml
val sumNumLagrange : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx
```

`sumNumLagrange prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Lagrange extrapolation.

**Equivalents** PARI/GP `sumnumlagrange`.

### <a name="val-sumnummonieninit"></a>`sumNumMonienInit`

```sml
val sumNumMonienInit : int -> RealBall.t option -> sumnum_tab
```

`sumNumMonienInit prec asympOpt` precomputes Monien Gaussian-quadrature summation weights.

**Equivalents** PARI/GP `sumnummonieninit`.

### <a name="val-sumnummonien"></a>`sumNumMonien`

```sml
val sumNumMonien : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx
```

`sumNumMonien prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Monien summation.

**Equivalents** PARI/GP `sumnummonien`.

### <a name="val-sumnumrat"></a>`sumNumRat`

```sml
val sumNumRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> ComplexBall.t
```

`sumNumRat prec (numCoeffs, denCoeffs, start)` computes the exact/high-precision sum `sum_{n >= start} P(n) / Q(n)` using digamma/polygamma.

**Equivalents** PARI/GP `sumnumrat`.

### <a name="val-sumnumsidi"></a>`sumNumSidi`

```sml
val sumNumSidi : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx
```

`sumNumSidi prec (f, start)` accelerates `sum_{k >= start} f(k)` using Sidi's d-transformation.

**Equivalents** PARI/GP `sumnumsidi`.

### <a name="val-sumeulerrat"></a>`sumEulerRat`

```sml
val sumEulerRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> RealBall.t
```

`sumEulerRat prec (numCoeffs, denCoeffs, startPrime)` sums `sum_{p >= startPrime} P(p)/Q(p)` over primes via prime zeta `P(s)`.

**Equivalents** PARI/GP `sumeulerrat`.

### <a name="val-prodinf"></a>`prodInf`

```sml
val prodInf : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx
```

`prodInf prec (f, start)` computes `prod_{k >= start} (1 + f(k))` until factors converge to working precision.

**Equivalents** PARI/GP `prodinf`.

### <a name="val-prodeuler"></a>`prodEuler`

```sml
val prodEuler : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int * IntInf.int -> ComplexBall.t
```

`prodEuler prec (f, startPrime, endPrime)` computes `prod_{p in [startPrime, endPrime]} f(p)` over primes.

**Equivalents** PARI/GP `prodeuler`.

### <a name="val-prodeulerrat"></a>`prodEulerRat`

```sml
val prodEulerRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> RealBall.t
```

`prodEulerRat prec (numCoeffs, denCoeffs, startPrime)` computes `prod_{p >= startPrime} P(p)/Q(p)` over all primes via zeta/Mobius expansion.

**Equivalents** PARI/GP `prodeulerrat`.

### <a name="val-prodnumrat"></a>`prodNumRat`

```sml
val prodNumRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> ComplexBall.t
```

`prodNumRat prec (numCoeffs, denCoeffs, start)` computes `prod_{n >= start} P(n)/Q(n)` via Gamma ratios.

**Equivalents** PARI/GP `prodnumrat`.

## Limits, asymptotics, numerical derivatives, roots, and continued fractions

### <a name="val-limitnum"></a>`limitNum`

```sml
val limitNum : int -> (int -> IntInf.int -> ComplexBall.t) * RealBall.t option -> ComplexBall.t approx
```

`limitNum prec (f, alphaOpt)` extrapolates `lim_{n -> oo} f(n)` using Zagier/Richardson acceleration.

**Equivalents** PARI/GP `limitnum`; mpmath `limit`.

### <a name="val-asympnum"></a>`asympNum`

```sml
val asympNum : int -> (int -> IntInf.int -> RealBall.t) * RealBall.t option -> Rational.t list approx
```

`asympNum prec (f, alphaOpt)` extracts rational leading asymptotic coefficients of `f(n)` as `n -> oo`.

**Equivalents** PARI/GP `asympnum`.

### <a name="val-asympnumraw"></a>`asympNumRaw`

```sml
val asympNumRaw : int -> (int -> IntInf.int -> ComplexBall.t) * ComplexBall.t * RealBall.t option -> ComplexBall.t list approx
```

`asympNumRaw prec (f, limitVal, alphaOpt)` extracts floating-point asymptotic expansion coefficients of `f(n)`.

**Equivalents** PARI/GP `asympnumraw`.

### <a name="val-derivnum"></a>`derivNum`

```sml
val derivNum : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * int -> ComplexBall.t approx
```

`derivNum prec (f, z, order)` computes the `order`\-th numerical derivative `f^(order)(z)` via Cauchy contour or AD jets.

**Equivalents** PARI/GP `derivnum`; mpmath `diff`.

### <a name="val-solvereal"></a>`solveReal`

```sml
val solveReal : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t approx
```

`solveReal prec (f, a, b)` finds a root of continuous real `f` on sign-changing bracket `[a, b]` by Brent/Dekker bisection.

**Equivalents** PARI/GP `solve`; mpmath `findroot`.

### <a name="val-solvestep"></a>`solveStep`

```sml
val solveStep : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t * RealBall.t -> RealBall.t option approx
```

`solveStep prec (f, a, b, step)` scans `[a, b]` by `step` for a sign change and refines the first root.

**Equivalents** PARI/GP `solvestep`.

### <a name="val-contfracinit"></a>`contFracInit`

```sml
val contFracInit : RealBall.t vector * int option -> cf_tab
```

`contFracInit (terms, maxDepthOpt)` precomputes partial-quotient combinators for continued fraction evaluation.

**Equivalents** PARI/GP `contfracinit`.

### <a name="val-contfraceval"></a>`contFracEval`

```sml
val contFracEval : int -> cf_tab * ComplexBall.t -> ComplexBall.t
```

`contFracEval prec (tab, z)` evaluates the continued fraction represented by `tab` at `z`.

**Equivalents** PARI/GP `contfraceval`.

### <a name="val-laurentseries"></a>`laurentSeries`

```sml
val laurentSeries : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * int -> {valuation : int, coeffs : ComplexBall.t vector} approx
```

`laurentSeries prec (f, z0, order)` computes the Laurent expansion of meromorphic `f` around `z0` up to `order` terms.

**Equivalents** PARI/GP `laurentseries`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-laurentseries.valuation"></a>`valuation` | `int` |  |
| <a name="fld-laurentseries.coeffs"></a>`coeffs` | `ComplexBall.t vector` |  |

## Complex Fast Fourier Transform and ball continued fractions

### <a name="val-fft"></a>`fft`

```sml
val fft : int -> ComplexBall.t vector * ComplexBall.t vector -> ComplexBall.t vector
```

`fft prec (rootsOf1, v)` computes the radix-2 discrete Fourier transform of power-of-two length vector `v`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if length is not a power of 2.

**Equivalents** PARI/GP [`fft`](#val-fft); FLINT `acb_dft`.

### <a name="val-fftinv"></a>`fftInv`

```sml
val fftInv : int -> ComplexBall.t vector * ComplexBall.t vector -> ComplexBall.t vector
```

`fftInv prec (rootsOf1, v)` computes the inverse discrete Fourier transform of `v`.

**Equivalents** PARI/GP `fftinv`.

### <a name="val-contfracball"></a>`contFracBall`

```sml
val contFracBall : RealBall.t * int -> IntInf.int list
```

`contFracBall (x, maxTerms)` extracts provably determined simple continued fraction quotients of `x`.

**Equivalents** PARI/GP `contfrac`.

### <a name="val-bestappr"></a>`bestAppr`

```sml
val bestAppr : RealBall.t * IntInf.int -> Rational.t
```

`bestAppr (x, maxDenom)` finds the best rational approximation `p/q` (`1 <= q <= maxDenom`) to `x`.

**Raises** [`MathError.Error`](../../algebra/sig/MATH_ERROR.md#exn-error) with [`Domain`](../../../basis/sig/GENERAL.md#exn-domain) if `maxDenom < 1` or `x` is non-finite.

**Equivalents** PARI/GP `bestappr`.

---

<sub>Generated by runedoc from lib/math/realinf/ball\_analysis\_sig.sml; do not edit.</sub>
