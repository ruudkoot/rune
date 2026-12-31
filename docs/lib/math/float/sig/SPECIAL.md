# signature SPECIAL

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **SPECIAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 135 of 135 entries documented |
| Tests | not listed |
| Source | [lib/math/float/special\_sig.sml](../../../../../lib/math/float/special_sig.sml) |

## Synopsis

```sml
signature SPECIAL
structure Special :> SPECIAL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Special`](../str/Special.md) |  | [lib/math/float/special.sml](../../../../../lib/math/float/special.sml) |

Special mathematical functions: NAG Mark 31.1 `S01`\-`S22` parity on IEEE-754
binary64 reals and [`Complex.t`](../sig/COMPLEX.md#type-t).

Provides error, Faddeeva, Dawson, Gamma, Beta, polygamma, incomplete Gamma
and Beta (and inverses), Owen's `T`, Lambert `W`, exponential, logarithmic,
trigonometric, hyperbolic, and Fresnel integrals, Airy, real/complex/scaled
Bessel and Hankel, spherical Bessel, Bessel zeros, Kelvin, Struve, Carlson
and Legendre elliptic integrals, Jacobian elliptic functions, Kummer `1F1`,
Tricomi `U`, real/complex Gauss `2F1`, Mathieu functions, orthogonal
polynomials, spherical harmonics, Riemann/Hurwitz zeta, dilogarithm, and
overflow-safe elementary utilities.

**Equivalents** NAG Mark 31.1 `S01`\-`S22` (`s13*`, `s14*`, `s15*`, `s17*`,
`s18*`, `s19*`, `s20*`, `s21*`, `s22*`), `C05` (`c05ba`, `c05bb`); SciPy
`scipy.special`; GSL `gsl_sf_*`.

## Contents

[Error, Faddeeva, Dawson, and Normal tail functions (\`S15\`)](#error-faddeeva-dawson-and-normal-tail-functions-s15) &middot;
[Gamma, Beta, polygamma, and incomplete inverses (\`S14\`)](#gamma-beta-polygamma-and-incomplete-inverses-s14) &middot;
[Exponential, logarithmic, trigonometric, hyperbolic, and Fresnel integrals (\`S13\`, \`S20\`)](#exponential-logarithmic-trigonometric-hyperbolic-and-fresnel-integrals-s13-s20) &middot;
[Lambert W functions (\`C05\`)](#lambert-w-functions-c05) &middot;
[Airy functions (\`S17\`)](#airy-functions-s17) &middot;
[Real, complex, scaled, and spherical Bessel and Hankel functions (\`S17\`, \`S18\`)](#real-complex-scaled-and-spherical-bessel-and-hankel-functions-s17-s18) &middot;
[Kelvin and Struve functions (\`S19\`)](#kelvin-and-struve-functions-s19) &middot;
[Carlson and Legendre elliptic integrals and Jacobian elliptic functions (\`S21\`)](#carlson-and-legendre-elliptic-integrals-and-jacobian-elliptic-functions-s21) &middot;
[Hypergeometric, Mathieu, orthogonal polynomials, spherical harmonics, zeta, and dilogarithm (\`S22\`)](#hypergeometric-mathieu-orthogonal-polynomials-spherical-harmonics-zeta-and-dilogarithm-s22) &middot;
[Elementary trigonometric, root, and log-exp helpers (\`S01\`-\`S11\`)](#elementary-trigonometric-root-and-log-exp-helpers-s01-s11)

## Interface

<pre>
signature SPECIAL =
sig
  val <a href="#val-erf">erf</a> : real -&gt; real
  val <a href="#val-erfc">erfc</a> : real -&gt; real
  val <a href="#val-erfcx">erfcx</a> : real -&gt; real
  val <a href="#val-erfinv">erfinv</a> : real -&gt; real
  val <a href="#val-erfcinv">erfcinv</a> : real -&gt; real
  val <a href="#val-erfi">erfi</a> : real -&gt; real
  val <a href="#val-dawson">dawson</a> : real -&gt; real
  val <a href="#val-faddeeva">faddeeva</a> : Complex.t -&gt; Complex.t
  val <a href="#val-logndtr">logNdtr</a> : real -&gt; real
  val <a href="#val-owenst">owensT</a> : real * real -&gt; real
  val <a href="#val-gamma">gamma</a> : real -&gt; real
  val <a href="#val-lgamma">lgamma</a> : real -&gt; real
  val <a href="#val-clgamma">clgamma</a> : Complex.t -&gt; Complex.t
  val <a href="#val-digamma">digamma</a> : real -&gt; real
  val <a href="#val-trigamma">trigamma</a> : real -&gt; real
  val <a href="#val-polygamma">polygamma</a> : int * real -&gt; real
  val <a href="#val-beta">beta</a> : real * real -&gt; real
  val <a href="#val-lbeta">lbeta</a> : real * real -&gt; real
  val <a href="#val-reggammap">regGammaP</a> : real * real -&gt; real
  val <a href="#val-reggammaq">regGammaQ</a> : real * real -&gt; real
  val <a href="#val-reggammapinv">regGammaPInv</a> : real * real -&gt; real
  val <a href="#val-reggammaqinv">regGammaQInv</a> : real * real -&gt; real
  val <a href="#val-regbetai">regBetaI</a> : real * real * real -&gt; real
  val <a href="#val-regbetaiinv">regBetaIInv</a> : real * real * real -&gt; real
  val <a href="#val-expinte1">expIntE1</a> : real -&gt; real
  val <a href="#val-expintei">expIntEi</a> : real -&gt; real
  val <a href="#val-expinten">expIntEn</a> : int * real -&gt; real
  val <a href="#val-logintli">logIntLi</a> : real -&gt; real
  val <a href="#val-sinintsi">sinIntSi</a> : real -&gt; real
  val <a href="#val-cosintci">cosIntCi</a> : real -&gt; real
  val <a href="#val-sinhintshi">sinhIntShi</a> : real -&gt; real
  val <a href="#val-coshintchi">coshIntChi</a> : real -&gt; real
  val <a href="#val-fresnels">fresnelS</a> : real -&gt; real
  val <a href="#val-fresnelc">fresnelC</a> : real -&gt; real
  val <a href="#val-lambertw0">lambertW0</a> : real -&gt; real
  val <a href="#val-lambertwm1">lambertWm1</a> : real -&gt; real
  val <a href="#val-lambertwcomplex">lambertWComplex</a> : int * Complex.t -&gt; Complex.t
  val <a href="#val-airyai">airyAi</a> : real -&gt; real
  val <a href="#val-airybi">airyBi</a> : real -&gt; real
  val <a href="#val-airyaiprime">airyAiPrime</a> : real -&gt; real
  val <a href="#val-airybiprime">airyBiPrime</a> : real -&gt; real
  val <a href="#val-airyaie">airyAie</a> : real -&gt; real
  val <a href="#val-airybie">airyBie</a> : real -&gt; real
  val <a href="#val-airyaiprimee">airyAiPrimeE</a> : real -&gt; real
  val <a href="#val-airybiprimee">airyBiPrimeE</a> : real -&gt; real
  val <a href="#val-cairyai">cAiryAi</a> : Complex.t -&gt; Complex.t
  val <a href="#val-cairybi">cAiryBi</a> : Complex.t -&gt; Complex.t
  val <a href="#val-cairyaiprime">cAiryAiPrime</a> : Complex.t -&gt; Complex.t
  val <a href="#val-cairybiprime">cAiryBiPrime</a> : Complex.t -&gt; Complex.t
  val <a href="#val-cairyaie">cAiryAie</a> : Complex.t -&gt; Complex.t
  val <a href="#val-cairybie">cAiryBie</a> : Complex.t -&gt; Complex.t
  val <a href="#val-cairyaiprimee">cAiryAiPrimeE</a> : Complex.t -&gt; Complex.t
  val <a href="#val-cairybiprimee">cAiryBiPrimeE</a> : Complex.t -&gt; Complex.t
  val <a href="#val-besselj0">besselJ0</a> : real -&gt; real
  val <a href="#val-besselj1">besselJ1</a> : real -&gt; real
  val <a href="#val-besseljn">besselJn</a> : int * real -&gt; real
  val <a href="#val-bessely0">besselY0</a> : real -&gt; real
  val <a href="#val-bessely1">besselY1</a> : real -&gt; real
  val <a href="#val-besselyn">besselYn</a> : int * real -&gt; real
  val <a href="#val-besselj">besselJ</a> : real * real -&gt; real
  val <a href="#val-bessely">besselY</a> : real * real -&gt; real
  val <a href="#val-besselje">besselJe</a> : real * real -&gt; real
  val <a href="#val-besselye">besselYe</a> : real * real -&gt; real
  val <a href="#val-besseli0">besselI0</a> : real -&gt; real
  val <a href="#val-besseli">besselI</a> : real * real -&gt; real
  val <a href="#val-besselie">besselIe</a> : real * real -&gt; real
  val <a href="#val-besselk">besselK</a> : real * real -&gt; real
  val <a href="#val-besselke">besselKe</a> : real * real -&gt; real
  val <a href="#val-cbesselj">cBesselJ</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-cbessely">cBesselY</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-cbesseli">cBesselI</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-cbesselk">cBesselK</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-cbesselje">cBesselJe</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-cbesselye">cBesselYe</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-cbesselie">cBesselIe</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-cbesselke">cBesselKe</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-hankelh1">hankelH1</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-hankelh2">hankelH2</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-hankelh1e">hankelH1e</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-hankelh2e">hankelH2e</a> : real * Complex.t -&gt; Complex.t
  val <a href="#val-sphbesselj">sphBesselJ</a> : int * real -&gt; real
  val <a href="#val-sphbessely">sphBesselY</a> : int * real -&gt; real
  val <a href="#val-sphbesseli">sphBesselI</a> : int * real -&gt; real
  val <a href="#val-sphbesselk">sphBesselK</a> : int * real -&gt; real
  val <a href="#val-besseljzero">besselJZero</a> : real * int -&gt; real
  val <a href="#val-besselyzero">besselYZero</a> : real * int -&gt; real
  val <a href="#val-kelvinber">kelvinBer</a> : real -&gt; real
  val <a href="#val-kelvinbei">kelvinBei</a> : real -&gt; real
  val <a href="#val-kelvinker">kelvinKer</a> : real -&gt; real
  val <a href="#val-kelvinkei">kelvinKei</a> : real -&gt; real
  val <a href="#val-struveh">struveH</a> : real * real -&gt; real
  val <a href="#val-struvel">struveL</a> : real * real -&gt; real
  val <a href="#val-carlsonrc">carlsonRc</a> : real * real -&gt; real
  val <a href="#val-carlsonrf">carlsonRf</a> : real * real * real -&gt; real
  val <a href="#val-carlsonrd">carlsonRd</a> : real * real * real -&gt; real
  val <a href="#val-carlsonrj">carlsonRj</a> : real * real * real * real -&gt; real
  val <a href="#val-ellipk">ellipK</a> : real -&gt; real
  val <a href="#val-ellipe">ellipE</a> : real -&gt; real
  val <a href="#val-ellipf">ellipF</a> : real * real -&gt; real
  val <a href="#val-ellipeinc">ellipEInc</a> : real * real -&gt; real
  val <a href="#val-ellippi">ellipPi</a> : real * real * real -&gt; real
  val <a href="#val-jacobiellip">jacobiEllip</a> : real * real -&gt; {<a href="#fld-jacobiellip.sn">sn</a> : real, <a href="#fld-jacobiellip.cn">cn</a> : real, <a href="#fld-jacobiellip.dn">dn</a> : real, <a href="#fld-jacobiellip.ph">ph</a> : real}
  val <a href="#val-hyp1f1">hyp1f1</a> : real * real * real -&gt; real
  val <a href="#val-hypu">hypU</a> : real * real * real -&gt; real
  val <a href="#val-hyp2f1">hyp2f1</a> : real * real * real * real -&gt; real
  val <a href="#val-chyp2f1">cHyp2f1</a> : Complex.t * Complex.t * Complex.t * Complex.t -&gt; Complex.t
  val <a href="#val-mathieua">mathieuA</a> : int * real -&gt; real
  val <a href="#val-mathieub">mathieuB</a> : int * real -&gt; real
  val <a href="#val-mathieuce">mathieuCe</a> : int * real * real -&gt; real
  val <a href="#val-mathieuse">mathieuSe</a> : int * real * real -&gt; real
  val <a href="#val-mathieumc">mathieuMc</a> : int * int * real * real -&gt; real
  val <a href="#val-mathieums">mathieuMs</a> : int * int * real * real -&gt; real
  val <a href="#val-chebyshevt">chebyshevT</a> : int * real -&gt; real
  val <a href="#val-chebyshevu">chebyshevU</a> : int * real -&gt; real
  val <a href="#val-legendrep">legendreP</a> : int * real -&gt; real
  val <a href="#val-assoclegendrep">assocLegendreP</a> : int * int * real -&gt; real
  val <a href="#val-sphericalharmonic">sphericalHarmonic</a> : int * int * real * real -&gt; Complex.t
  val <a href="#val-hermiteh">hermiteH</a> : int * real -&gt; real
  val <a href="#val-laguerrel">laguerreL</a> : int * real * real -&gt; real
  val <a href="#val-jacobip">jacobiP</a> : int * real * real * real -&gt; real
  val <a href="#val-riemannzeta">riemannZeta</a> : real -&gt; real
  val <a href="#val-hurwitzzeta">hurwitzZeta</a> : real * real -&gt; real
  val <a href="#val-dilog">dilog</a> : real -&gt; real
  val <a href="#val-cbrt">cbrt</a> : real -&gt; real
  val <a href="#val-sinpi">sinPi</a> : real -&gt; real
  val <a href="#val-cospi">cosPi</a> : real -&gt; real
  val <a href="#val-sinc">sinc</a> : real -&gt; real
  val <a href="#val-sincpi">sincPi</a> : real -&gt; real
  val <a href="#val-expm1">expm1</a> : real -&gt; real
  val <a href="#val-log1p">log1p</a> : real -&gt; real
  val <a href="#val-log1mexp">log1mexp</a> : real -&gt; real
  val <a href="#val-log1pexp">log1pexp</a> : real -&gt; real
  val <a href="#val-logit">logit</a> : real -&gt; real
  val <a href="#val-expit">expit</a> : real -&gt; real
  val <a href="#val-hypot">hypot</a> : real * real -&gt; real
end
</pre>

## Error, Faddeeva, Dawson, and Normal tail functions (\`S15\`)

### <a name="val-erf"></a>`erf`

```sml
val erf : real -> real
```

`erf x` evaluates the Gauss error function `(2 / sqrt pi) * integral_0^x exp(-t^2) dt` via Cody's rational Chebyshev approximations.

**Example** `Real.abs (erf 1.0 - 0.8427007929497149) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s15ae`.

### <a name="val-erfc"></a>`erfc`

```sml
val erfc : real -> real
```

`erfc x` evaluates the complementary error function `1 - erf x` accurately in the tails via Cody's rational Chebyshev approximations.

**Example** `Real.abs (erfc 0.0 - 1.0) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s15ad`.

### <a name="val-erfcx"></a>`erfcx`

```sml
val erfcx : real -> real
```

`erfcx x` evaluates the scaled complementary error function `exp(x^2) * erfc x` without intermediate overflow or underflow.

**Example** `Real.abs (erfcx 100.0 - 0.005641613782989433) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s15ag`.

### <a name="val-erfinv"></a>`erfinv`

```sml
val erfinv : real -> real
```

`erfinv y` evaluates the inverse error function on `(-1, 1)` via Wichura AS 241 rational initialization and Halley refinement.

**Example** `Real.abs (erf (erfinv 0.5) - 0.5) < 1.0e~14`

### <a name="val-erfcinv"></a>`erfcinv`

```sml
val erfcinv : real -> real
```

`erfcinv y` evaluates the inverse complementary error function on `[0, 2]`, accurate into extreme tails down to `y ~ 1e~300`.

**Example** `Real.abs (erfc (erfcinv 0.25) - 0.25) < 1.0e~14`

### <a name="val-erfi"></a>`erfi`

```sml
val erfi : real -> real
```

`erfi x` evaluates the imaginary error function `-i * erf(i * x) = (2 / sqrt pi) * integral_0^x exp(t^2) dt`.

**Example** `Real.abs (erfi 1.0 - 1.6504257587975428) < 1.0e~13`

### <a name="val-dawson"></a>`dawson`

```sml
val dawson : real -> real
```

`dawson x` evaluates Dawson's integral `exp(-x^2) * integral_0^x exp(t^2) dt` across the real line.

**Example** `Real.abs (dawson 1.0 - 0.5380795069127684) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s15af`.

### <a name="val-faddeeva"></a>`faddeeva`

```sml
val faddeeva : Complex.t -> Complex.t
```

`faddeeva z` evaluates the complex Faddeeva function `w(z) = exp(-z^2) * erfc(-i * z)` across all four quadrants.

**Example** `Complex.abs (Complex.sub (faddeeva Complex.zero, Complex.one)) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s15dd`; SciPy `special.wofz`.

### <a name="val-logndtr"></a>`logNdtr`

```sml
val logNdtr : real -> real
```

`logNdtr x` evaluates `ln Phi(x)`, the log standard normal CDF, accurately across the entire real line without underflow.

**Example** `Real.abs (logNdtr ~1000.0 + 500007.8266948122) < 1.0e~9`

**Equivalents** NAG Mark 31.1 `s15ab`.

### <a name="val-owenst"></a>`owensT`

```sml
val owensT : real * real -> real
```

`owensT (h, a)` evaluates Owen's T function `T(h, a)` to high accuracy across all finite and infinite arguments.

**Example** `Real.abs (owensT (0.0, 1.0) - 0.125) < 1.0e~15`

## Gamma, Beta, polygamma, and incomplete inverses (\`S14\`)

### <a name="val-gamma"></a>`gamma`

```sml
val gamma : real -> real
```

`gamma x` evaluates the real Euler Gamma function via the Lanczos approximation (`g = 7`, `N = 9`) and Euler reflection.

**Example** `Real.abs (gamma 0.5 - Math.sqrt Math.pi) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s14aa`.

### <a name="val-lgamma"></a>`lgamma`

```sml
val lgamma : real -> real
```

`lgamma x` evaluates `ln |Gamma(x)|` accurately without overflow for large arguments.

**Equivalents** NAG Mark 31.1 `s14ab`.

### <a name="val-clgamma"></a>`clgamma`

```sml
val clgamma : Complex.t -> Complex.t
```

`clgamma z` evaluates the principal complex log-gamma function `ln Gamma(z)` via Lanczos (`g = 7, N = 9`) and Euler reflection.

The imaginary part is continuous along negative real segments between poles.

**Example** `Complex.abs (Complex.sub (Complex.exp (clgamma (Complex.rect (0.25, 1.5))), Complex.gamma (Complex.rect (0.25, 1.5)))) < 1.0e~12`

**Equivalents** NAG Mark 31.1 `s14ag`.

### <a name="val-digamma"></a>`digamma`

```sml
val digamma : real -> real
```

`digamma x` evaluates the logarithmic derivative `psi(x) = Gamma'(x) / Gamma(x)`.

**Equivalents** NAG Mark 31.1 `s14ad`.

### <a name="val-trigamma"></a>`trigamma`

```sml
val trigamma : real -> real
```

`trigamma x` evaluates the trigamma function `psi'(x) = d^2/dx^2 ln Gamma(x)` via recurrence, reflection, and Bernoulli series.

**Example** `Real.abs (trigamma 1.0 - Math.pi * Math.pi / 6.0) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s14ad`.

### <a name="val-polygamma"></a>`polygamma`

```sml
val polygamma : int * real -> real
```

`polygamma (n, x)` evaluates the `n`\-th derivative of `digamma x` (`psi^(n)(x)`), returning `nan` for `n < 0` or at non-positive integers.

**Example** `Real.abs (polygamma (1, 2.0) - (Math.pi * Math.pi / 6.0 - 1.0)) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s14ad`.

### <a name="val-beta"></a>`beta`

```sml
val beta : real * real -> real
```

`beta (a, b)` evaluates the Euler Beta function `Gamma(a) * Gamma(b) / Gamma(a + b)` for positive `a` and `b`.

### <a name="val-lbeta"></a>`lbeta`

```sml
val lbeta : real * real -> real
```

`lbeta (a, b)` evaluates `ln B(a, b)` for positive `a` and `b` using Stirling remainder cancellation for large arguments.

### <a name="val-reggammap"></a>`regGammaP`

```sml
val regGammaP : real * real -> real
```

`regGammaP (a, x)` evaluates the regularized lower incomplete gamma function `P(a, x) = gamma(a, x) / Gamma(a)` for `a > 0` and `x >= 0`.

**Example** `Real.abs (regGammaP (1.0, 1.0) - (1.0 - Math.exp ~1.0)) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s14ba`.

### <a name="val-reggammaq"></a>`regGammaQ`

```sml
val regGammaQ : real * real -> real
```

`regGammaQ (a, x)` evaluates the regularized upper incomplete gamma function `Q(a, x) = 1 - P(a, x)` for `a > 0` and `x >= 0`.

**Equivalents** NAG Mark 31.1 `s14ba`.

### <a name="val-reggammapinv"></a>`regGammaPInv`

```sml
val regGammaPInv : real * real -> real
```

`regGammaPInv (a, p)` solves `regGammaP (a, x) = p` for `x >= 0` given `a > 0` and `p in [0, 1]`.

**Example** `Real.abs (regGammaP (2.5, regGammaPInv (2.5, 0.7)) - 0.7) < 1.0e~13`

**Equivalents** SciPy `special.gammaincinv`.

### <a name="val-reggammaqinv"></a>`regGammaQInv`

```sml
val regGammaQInv : real * real -> real
```

`regGammaQInv (a, q)` solves `regGammaQ (a, x) = q` for `x >= 0` given `a > 0` and `q in [0, 1]`, preserving accuracy in deep tails.

**Example** `Real.abs (regGammaQ (2.5, regGammaQInv (2.5, 0.3)) - 0.3) < 1.0e~13`

**Equivalents** SciPy `special.gammainccinv`.

### <a name="val-regbetai"></a>`regBetaI`

```sml
val regBetaI : real * real * real -> real
```

`regBetaI (a, b, x)` evaluates the regularized incomplete beta function `I_x(a, b)` for `a > 0`, `b > 0`, and `x in [0, 1]`.

**Example** `Real.abs (regBetaI (2.0, 3.0, 0.5) - 0.6875) < 1.0e~14`

### <a name="val-regbetaiinv"></a>`regBetaIInv`

```sml
val regBetaIInv : real * real * real -> real
```

`regBetaIInv (a, b, p)` solves `regBetaI (a, b, x) = p` for `x in [0, 1]` given `a > 0`, `b > 0`, and `p in [0, 1]`.

**Example** `Real.abs (regBetaI (2.0, 3.0, regBetaIInv (2.0, 3.0, 0.6875)) - 0.6875) < 1.0e~13`

**Equivalents** SciPy `special.betaincinv`.

## Exponential, logarithmic, trigonometric, hyperbolic, and Fresnel integrals (\`S13\`, \`S20\`)

### <a name="val-expinte1"></a>`expIntE1`

```sml
val expIntE1 : real -> real
```

`expIntE1 x` evaluates the exponential integral `E_1(x) = integral_x^inf (exp(-t) / t) dt` for `x > 0`.

**Example** `Real.abs (expIntE1 1.0 - 0.21938393439552027) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s13aa`.

### <a name="val-expintei"></a>`expIntEi`

```sml
val expIntEi : real -> real
```

`expIntEi x` evaluates the Cauchy principal value exponential integral `Ei(x)` for real `x`.

**Example** `Real.abs (expIntEi 1.0 - 1.8951178163559368) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s13aa`.

### <a name="val-expinten"></a>`expIntEn`

```sml
val expIntEn : int * real -> real
```

`expIntEn (n, x)` evaluates the generalized exponential integral `E_n(x) = integral_1^inf (exp(-x * t) / t^n) dt` for `n >= 0` and `x >= 0`.

**Example** `Real.abs (expIntEn (2, 1.0) - (Math.exp ~1.0 - expIntE1 1.0)) < 1.0e~14`

### <a name="val-logintli"></a>`logIntLi`

```sml
val logIntLi : real -> real
```

`logIntLi x` evaluates the logarithmic integral `li(x) = Ei(ln x)` for `x >= 0`.

**Example** `Real.abs (logIntLi 2.0 - 1.0451637801174928) < 1.0e~13`

### <a name="val-sinintsi"></a>`sinIntSi`

```sml
val sinIntSi : real -> real
```

`sinIntSi x` evaluates the sine integral `Si(x) = integral_0^x (sin t / t) dt` across the real line.

**Example** `Real.abs (sinIntSi 1.0 - 0.946083070367183) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s13ad`.

### <a name="val-cosintci"></a>`cosIntCi`

```sml
val cosIntCi : real -> real
```

`cosIntCi x` evaluates the cosine integral `Ci(x) = gamma + ln x + integral_0^x ((cos t - 1) / t) dt` for `x > 0`.

**Example** `Real.abs (cosIntCi 1.0 - 0.33740392290096813) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s13ac`.

### <a name="val-sinhintshi"></a>`sinhIntShi`

```sml
val sinhIntShi : real -> real
```

`sinhIntShi x` evaluates the hyperbolic sine integral `Shi(x) = integral_0^x (sinh t / t) dt` across the real line.

**Example** `Real.abs (sinhIntShi 1.0 - 1.0572508753757285) < 1.0e~14`

### <a name="val-coshintchi"></a>`coshIntChi`

```sml
val coshIntChi : real -> real
```

`coshIntChi x` evaluates the hyperbolic cosine integral `Chi(x) = gamma + ln x + integral_0^x ((cosh t - 1) / t) dt` for `x > 0`.

**Example** `Real.abs (coshIntChi 1.0 - 0.8378669409802082) < 1.0e~14`

### <a name="val-fresnels"></a>`fresnelS`

```sml
val fresnelS : real -> real
```

`fresnelS x` evaluates the normalized Fresnel sine integral `S(x) = integral_0^x sin(pi * t^2 / 2) dt`.

**Example** `Real.abs (fresnelS 1.0 - 0.43825914739035476) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s20ac`.

### <a name="val-fresnelc"></a>`fresnelC`

```sml
val fresnelC : real -> real
```

`fresnelC x` evaluates the normalized Fresnel cosine integral `C(x) = integral_0^x cos(pi * t^2 / 2) dt`.

**Example** `Real.abs (fresnelC 1.0 - 0.7798934003768229) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s20ad`.

## Lambert W functions (\`C05\`)

### <a name="val-lambertw0"></a>`lambertW0`

```sml
val lambertW0 : real -> real
```

`lambertW0 x` evaluates the principal real branch `W_0(x)` solving `w * exp w = x` for `x >= ~exp(~1)`.

**Example** `Real.abs (lambertW0 1.0 - 0.5671432904097838) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `c05ba`.

### <a name="val-lambertwm1"></a>`lambertWm1`

```sml
val lambertWm1 : real -> real
```

`lambertWm1 x` evaluates the lower real branch `W_{~1}(x)` solving `w * exp w = x` for `~exp(~1) <= x <= 0`.

**Example** `Real.abs (lambertWm1 ~0.2 - ~2.5426413577735265) < 1.0e~13`

**Equivalents** NAG Mark 31.1 `c05ba`.

### <a name="val-lambertwcomplex"></a>`lambertWComplex`

```sml
val lambertWComplex : int * Complex.t -> Complex.t
```

`lambertWComplex (k, z)` evaluates the `k`\-th complex branch `W_k(z)` solving `w * exp w = z` via Halley iteration.

**Example** `Complex.abs (Complex.sub (lambertWComplex (0, Complex.fromReal 1.0), Complex.fromReal (lambertW0 1.0))) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `c05bb`.

## Airy functions (\`S17\`)

### <a name="val-airyai"></a>`airyAi`

```sml
val airyAi : real -> real
```

`airyAi x` evaluates the real Airy function of the first kind `Ai(x)`.

**Example** `Real.abs (airyAi 0.0 - 0.35502805388781724) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s17ag`.

### <a name="val-airybi"></a>`airyBi`

```sml
val airyBi : real -> real
```

`airyBi x` evaluates the real Airy function of the second kind `Bi(x)`.

**Example** `Real.abs (airyBi 0.0 - 0.6149266274460007) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s17ah`.

### <a name="val-airyaiprime"></a>`airyAiPrime`

```sml
val airyAiPrime : real -> real
```

`airyAiPrime x` evaluates the real Airy derivative `Ai'(x)`.

**Example** `Real.abs (airyAiPrime 0.0 + 0.2588194037928068) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s17aj`.

### <a name="val-airybiprime"></a>`airyBiPrime`

```sml
val airyBiPrime : real -> real
```

`airyBiPrime x` evaluates the real Airy derivative `Bi'(x)`.

**Example** `Real.abs (airyBiPrime 0.0 - 0.4482883573538264) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s17ak`.

### <a name="val-airyaie"></a>`airyAie`

```sml
val airyAie : real -> real
```

`airyAie x` evaluates the exponentially scaled Airy function `exp((2 / 3) * x^(3 / 2)) * Ai(x)` for `x >= 0` and `Ai(x)` for `x < 0`.

**Equivalents** NAG Mark 31.1 `s17dg`.

### <a name="val-airybie"></a>`airyBie`

```sml
val airyBie : real -> real
```

`airyBie x` evaluates the exponentially scaled Airy function `exp(~(2 / 3) * x^(3 / 2)) * Bi(x)` for `x >= 0` and `Bi(x)` for `x < 0`.

**Equivalents** NAG Mark 31.1 `s17dh`.

### <a name="val-airyaiprimee"></a>`airyAiPrimeE`

```sml
val airyAiPrimeE : real -> real
```

`airyAiPrimeE x` evaluates the exponentially scaled Airy derivative `exp((2 / 3) * x^(3 / 2)) * Ai'(x)` for `x >= 0` and `Ai'(x)` for `x < 0`.

**Equivalents** NAG Mark 31.1 `s17dg`.

### <a name="val-airybiprimee"></a>`airyBiPrimeE`

```sml
val airyBiPrimeE : real -> real
```

`airyBiPrimeE x` evaluates the exponentially scaled Airy derivative `exp(~(2 / 3) * x^(3 / 2)) * Bi'(x)` for `x >= 0` and `Bi'(x)` for `x < 0`.

**Equivalents** NAG Mark 31.1 `s17dh`.

### <a name="val-cairyai"></a>`cAiryAi`

```sml
val cAiryAi : Complex.t -> Complex.t
```

`cAiryAi z` evaluates the complex Airy function `Ai(z)` across all four quadrants.

**Equivalents** NAG Mark 31.1 `s17dg`.

### <a name="val-cairybi"></a>`cAiryBi`

```sml
val cAiryBi : Complex.t -> Complex.t
```

`cAiryBi z` evaluates the complex Airy function `Bi(z)` across all four quadrants.

**Equivalents** NAG Mark 31.1 `s17dh`.

### <a name="val-cairyaiprime"></a>`cAiryAiPrime`

```sml
val cAiryAiPrime : Complex.t -> Complex.t
```

`cAiryAiPrime z` evaluates the complex Airy derivative `Ai'(z)` across all four quadrants.

**Equivalents** NAG Mark 31.1 `s17dg`.

### <a name="val-cairybiprime"></a>`cAiryBiPrime`

```sml
val cAiryBiPrime : Complex.t -> Complex.t
```

`cAiryBiPrime z` evaluates the complex Airy derivative `Bi'(z)` across all four quadrants.

**Equivalents** NAG Mark 31.1 `s17dh`.

### <a name="val-cairyaie"></a>`cAiryAie`

```sml
val cAiryAie : Complex.t -> Complex.t
```

`cAiryAie z` evaluates the exponentially scaled complex Airy function `exp((2 / 3) * z^(3 / 2)) * Ai(z)`.

**Equivalents** NAG Mark 31.1 `s17dg`.

### <a name="val-cairybie"></a>`cAiryBie`

```sml
val cAiryBie : Complex.t -> Complex.t
```

`cAiryBie z` evaluates the exponentially scaled complex Airy function `exp(~|Re((2 / 3) * z^(3 / 2))|) * Bi(z)`.

**Equivalents** NAG Mark 31.1 `s17dh`.

### <a name="val-cairyaiprimee"></a>`cAiryAiPrimeE`

```sml
val cAiryAiPrimeE : Complex.t -> Complex.t
```

`cAiryAiPrimeE z` evaluates the exponentially scaled complex Airy derivative `exp((2 / 3) * z^(3 / 2)) * Ai'(z)`.

**Equivalents** NAG Mark 31.1 `s17dg`.

### <a name="val-cairybiprimee"></a>`cAiryBiPrimeE`

```sml
val cAiryBiPrimeE : Complex.t -> Complex.t
```

`cAiryBiPrimeE z` evaluates the exponentially scaled complex Airy derivative `exp(~|Re((2 / 3) * z^(3 / 2))|) * Bi'(z)`.

**Equivalents** NAG Mark 31.1 `s17dh`.

## Real, complex, scaled, and spherical Bessel and Hankel functions (\`S17\`, \`S18\`)

### <a name="val-besselj0"></a>`besselJ0`

```sml
val besselJ0 : real -> real
```

`besselJ0 x` evaluates the Bessel function of the first kind of order zero `J_0(x)`.

**Example** `Real.abs (besselJ0 0.0 - 1.0) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s17ae`.

### <a name="val-besselj1"></a>`besselJ1`

```sml
val besselJ1 : real -> real
```

`besselJ1 x` evaluates the Bessel function of the first kind of order one `J_1(x)`.

**Equivalents** NAG Mark 31.1 `s17af`.

### <a name="val-besseljn"></a>`besselJn`

```sml
val besselJn : int * real -> real
```

`besselJn (n, x)` evaluates the Bessel function of the first kind of integer order `n`, `J_n(x)`.

### <a name="val-bessely0"></a>`besselY0`

```sml
val besselY0 : real -> real
```

`besselY0 x` evaluates the Bessel function of the second kind of order zero `Y_0(x)` for `x > 0`.

**Equivalents** NAG Mark 31.1 `s17ac`.

### <a name="val-bessely1"></a>`besselY1`

```sml
val besselY1 : real -> real
```

`besselY1 x` evaluates the Bessel function of the second kind of order one `Y_1(x)` for `x > 0`.

**Equivalents** NAG Mark 31.1 `s17ad`.

### <a name="val-besselyn"></a>`besselYn`

```sml
val besselYn : int * real -> real
```

`besselYn (n, x)` evaluates the Bessel function of the second kind of integer order `n`, `Y_n(x)` for `x > 0`.

### <a name="val-besselj"></a>`besselJ`

```sml
val besselJ : real * real -> real
```

`besselJ (nu, x)` evaluates the Bessel function of the first kind `J_nu(x)` for real order `nu`.

**Example** `Real.abs (besselJ (0.5, 1.0) - Math.sqrt (2.0 / Math.pi) * Math.sin 1.0) < 1.0e~13`

**Equivalents** NAG Mark 31.1 `s17de`.

### <a name="val-bessely"></a>`besselY`

```sml
val besselY : real * real -> real
```

`besselY (nu, x)` evaluates the Bessel function of the second kind `Y_nu(x)` for real order `nu` and `x > 0`.

**Example** `Real.abs (besselY (0.5, 1.0) + Math.sqrt (2.0 / Math.pi) * Math.cos 1.0) < 1.0e~13`

**Equivalents** NAG Mark 31.1 `s17dc`.

### <a name="val-besselje"></a>`besselJe`

```sml
val besselJe : real * real -> real
```

`besselJe (nu, x)` evaluates the exponentially scaled real Bessel function `exp(~|Im x|) * J_nu(x) = J_nu(x)`.

**Equivalents** NAG Mark 31.1 `s17de`; SciPy `special.jve`.

### <a name="val-besselye"></a>`besselYe`

```sml
val besselYe : real * real -> real
```

`besselYe (nu, x)` evaluates the exponentially scaled real Bessel function `exp(~|Im x|) * Y_nu(x) = Y_nu(x)` for `x > 0`.

**Equivalents** NAG Mark 31.1 `s17dc`; SciPy `special.yve`.

### <a name="val-besseli0"></a>`besselI0`

```sml
val besselI0 : real -> real
```

`besselI0 x` evaluates the modified Bessel function of the first kind of order zero `I_0(x)`.

**Example** `Real.abs (besselI0 0.0 - 1.0) < 1.0e~15 andalso Real.abs (besselI0 1.0 - 1.2660658777520084) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s18ae`.

### <a name="val-besseli"></a>`besselI`

```sml
val besselI : real * real -> real
```

`besselI (nu, x)` evaluates the modified Bessel function of the first kind `I_nu(x)` for real order `nu`.

**Example** `Real.abs (besselI (0.5, 1.0) - Math.sqrt (2.0 / Math.pi) * Math.sinh 1.0) < 1.0e~13`

**Equivalents** NAG Mark 31.1 `s18de`.

### <a name="val-besselie"></a>`besselIe`

```sml
val besselIe : real * real -> real
```

`besselIe (nu, x)` evaluates the exponentially scaled modified Bessel function `exp(~|x|) * I_nu(x)` for real order `nu`.

**Example** `Real.abs (besselIe (0.0, 100.0) - 0.03994437929909668) < 1.0e~13`

**Equivalents** NAG Mark 31.1 `s18ce`, `s18de`.

### <a name="val-besselk"></a>`besselK`

```sml
val besselK : real * real -> real
```

`besselK (nu, x)` evaluates the modified Bessel function of the second kind `K_nu(x)` for real order `nu` and `x > 0`.

**Example** `Real.abs (besselK (0.5, 1.0) - Math.sqrt (0.5 * Math.pi) * Math.exp ~1.0) < 1.0e~13`

**Equivalents** NAG Mark 31.1 `s18dc`.

### <a name="val-besselke"></a>`besselKe`

```sml
val besselKe : real * real -> real
```

`besselKe (nu, x)` evaluates the exponentially scaled modified Bessel function `exp x * K_nu(x)` for real order `nu` and `x > 0`.

**Example** `Real.abs (besselKe (0.5, 100.0) - Math.sqrt (0.5 * Math.pi / 100.0)) < 1.0e~13`

**Equivalents** NAG Mark 31.1 `s18cc`, `s18dc`.

### <a name="val-cbesselj"></a>`cBesselJ`

```sml
val cBesselJ : real * Complex.t -> Complex.t
```

`cBesselJ (nu, z)` evaluates the complex Bessel function of the first kind `J_nu(z)` for real order `nu`.

**Equivalents** NAG Mark 31.1 `s17de`.

### <a name="val-cbessely"></a>`cBesselY`

```sml
val cBesselY : real * Complex.t -> Complex.t
```

`cBesselY (nu, z)` evaluates the complex Bessel function of the second kind `Y_nu(z)` for real order `nu`.

**Equivalents** NAG Mark 31.1 `s17dc`.

### <a name="val-cbesseli"></a>`cBesselI`

```sml
val cBesselI : real * Complex.t -> Complex.t
```

`cBesselI (nu, z)` evaluates the complex modified Bessel function of the first kind `I_nu(z)` for real order `nu`.

**Equivalents** NAG Mark 31.1 `s18de`.

### <a name="val-cbesselk"></a>`cBesselK`

```sml
val cBesselK : real * Complex.t -> Complex.t
```

`cBesselK (nu, z)` evaluates the complex modified Bessel function of the second kind `K_nu(z)` for real order `nu`.

**Equivalents** NAG Mark 31.1 `s18dc`.

### <a name="val-cbesselje"></a>`cBesselJe`

```sml
val cBesselJe : real * Complex.t -> Complex.t
```

`cBesselJe (nu, z)` evaluates the scaled complex Bessel function `exp(~|Im z|) * J_nu(z)` for real order `nu`.

**Equivalents** NAG Mark 31.1 `s17de`; SciPy `special.jve`.

### <a name="val-cbesselye"></a>`cBesselYe`

```sml
val cBesselYe : real * Complex.t -> Complex.t
```

`cBesselYe (nu, z)` evaluates the scaled complex Bessel function `exp(~|Im z|) * Y_nu(z)` for real order `nu`.

**Equivalents** NAG Mark 31.1 `s17dc`; SciPy `special.yve`.

### <a name="val-cbesselie"></a>`cBesselIe`

```sml
val cBesselIe : real * Complex.t -> Complex.t
```

`cBesselIe (nu, z)` evaluates the scaled complex modified Bessel function `exp(~|Re z|) * I_nu(z)` for real order `nu`.

**Equivalents** NAG Mark 31.1 `s18de`; SciPy `special.ive`.

### <a name="val-cbesselke"></a>`cBesselKe`

```sml
val cBesselKe : real * Complex.t -> Complex.t
```

`cBesselKe (nu, z)` evaluates the scaled complex modified Bessel function `exp z * K_nu(z)` for real order `nu`.

**Equivalents** NAG Mark 31.1 `s18dc`; SciPy `special.kve`.

### <a name="val-hankelh1"></a>`hankelH1`

```sml
val hankelH1 : real * Complex.t -> Complex.t
```

`hankelH1 (nu, z)` evaluates the Hankel function of the first kind `H_nu^(1)(z) = J_nu(z) + i * Y_nu(z)`.

**Equivalents** NAG Mark 31.1 `s17dl`.

### <a name="val-hankelh2"></a>`hankelH2`

```sml
val hankelH2 : real * Complex.t -> Complex.t
```

`hankelH2 (nu, z)` evaluates the Hankel function of the second kind `H_nu^(2)(z) = J_nu(z) - i * Y_nu(z)`.

**Equivalents** NAG Mark 31.1 `s17dl`.

### <a name="val-hankelh1e"></a>`hankelH1e`

```sml
val hankelH1e : real * Complex.t -> Complex.t
```

`hankelH1e (nu, z)` evaluates the exponentially scaled Hankel function `exp(~i * z) * H_nu^(1)(z)`.

**Equivalents** NAG Mark 31.1 `s17dl`; SciPy `special.hankel1e`.

### <a name="val-hankelh2e"></a>`hankelH2e`

```sml
val hankelH2e : real * Complex.t -> Complex.t
```

`hankelH2e (nu, z)` evaluates the exponentially scaled Hankel function `exp(i * z) * H_nu^(2)(z)`.

**Equivalents** NAG Mark 31.1 `s17dl`; SciPy `special.hankel2e`.

### <a name="val-sphbesselj"></a>`sphBesselJ`

```sml
val sphBesselJ : int * real -> real
```

`sphBesselJ (n, x)` evaluates the spherical Bessel function of the first kind `j_n(x) = sqrt(pi / (2 * x)) * J_{n + 1/2}(x)` for `n >= 0`.

**Example** `Real.abs (sphBesselJ (0, 1.0) - Math.sin 1.0) < 1.0e~14`

### <a name="val-sphbessely"></a>`sphBesselY`

```sml
val sphBesselY : int * real -> real
```

`sphBesselY (n, x)` evaluates the spherical Bessel function of the second kind `y_n(x) = sqrt(pi / (2 * x)) * Y_{n + 1/2}(x)` for `n >= 0`.

**Example** `Real.abs (sphBesselY (0, 1.0) + Math.cos 1.0) < 1.0e~14`

### <a name="val-sphbesseli"></a>`sphBesselI`

```sml
val sphBesselI : int * real -> real
```

`sphBesselI (n, x)` evaluates the modified spherical Bessel function `i_n(x) = sqrt(pi / (2 * x)) * I_{n + 1/2}(x)` for `n >= 0`.

**Example** `Real.abs (sphBesselI (0, 1.0) - Math.sinh 1.0) < 1.0e~14`

### <a name="val-sphbesselk"></a>`sphBesselK`

```sml
val sphBesselK : int * real -> real
```

`sphBesselK (n, x)` evaluates the modified spherical Bessel function `k_n(x) = sqrt(pi / (2 * x)) * K_{n + 1/2}(x)` for `n >= 0` and `x > 0`.

**Example** `Real.abs (sphBesselK (0, 1.0) - 0.5 * Math.pi * Math.exp ~1.0) < 1.0e~14`

### <a name="val-besseljzero"></a>`besselJZero`

```sml
val besselJZero : real * int -> real
```

`besselJZero (nu, k)` evaluates the `k`\-th positive zero `j_{nu, k}` of `J_nu(x)` for `nu > ~1` and `k >= 1`.

**Example** `Real.abs (besselJZero (0.0, 1) - 2.4048255576957728) < 1.0e~13`

### <a name="val-besselyzero"></a>`besselYZero`

```sml
val besselYZero : real * int -> real
```

`besselYZero (nu, k)` evaluates the `k`\-th positive zero `y_{nu, k}` of `Y_nu(x)` for `nu > ~1` and `k >= 1`.

**Example** `Real.abs (besselYZero (0.0, 1) - 0.8935769662791675) < 1.0e~13`

## Kelvin and Struve functions (\`S19\`)

### <a name="val-kelvinber"></a>`kelvinBer`

```sml
val kelvinBer : real -> real
```

`kelvinBer x` evaluates the Kelvin function `ber(x) = Re(I_0(|x| * exp(i * pi / 4)))`.

**Example** `Real.abs (kelvinBer 0.0 - 1.0) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s19aa`.

### <a name="val-kelvinbei"></a>`kelvinBei`

```sml
val kelvinBei : real -> real
```

`kelvinBei x` evaluates the Kelvin function `bei(x) = Im(I_0(|x| * exp(i * pi / 4)))`.

**Example** `Real.abs (kelvinBei 0.0) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s19ab`.

### <a name="val-kelvinker"></a>`kelvinKer`

```sml
val kelvinKer : real -> real
```

`kelvinKer x` evaluates the Kelvin function `ker(x) = Re(K_0(x * exp(i * pi / 4)))` for `x > 0`.

**Equivalents** NAG Mark 31.1 `s19ac`.

### <a name="val-kelvinkei"></a>`kelvinKei`

```sml
val kelvinKei : real -> real
```

`kelvinKei x` evaluates the Kelvin function `kei(x) = Im(K_0(x * exp(i * pi / 4)))` for `x >= 0`.

**Equivalents** NAG Mark 31.1 `s19ad`.

### <a name="val-struveh"></a>`struveH`

```sml
val struveH : real * real -> real
```

`struveH (nu, x)` evaluates the Struve function `H_nu(x)` for real order `nu`.

**Example** `Real.abs (struveH (0.5, 2.0) - Math.sqrt (2.0 / (Math.pi * 2.0)) * (1.0 - Math.cos 2.0)) < 1.0e~13`

### <a name="val-struvel"></a>`struveL`

```sml
val struveL : real * real -> real
```

`struveL (nu, x)` evaluates the modified Struve function `L_nu(x)` for real order `nu`.

**Example** `Real.abs (struveL (0.5, 2.0) - Math.sqrt (2.0 / (Math.pi * 2.0)) * (Math.cosh 2.0 - 1.0)) < 1.0e~13`

## Carlson and Legendre elliptic integrals and Jacobian elliptic functions (\`S21\`)

### <a name="val-carlsonrc"></a>`carlsonRc`

```sml
val carlsonRc : real * real -> real
```

`carlsonRc (x, y)` evaluates Carlson's degenerate symmetric elliptic integral `R_C(x, y)` for `x >= 0` and `y <> 0` (Cauchy PV for `y < 0`).

**Example** `Real.abs (carlsonRc (0.0, 1.0) - 0.5 * Math.pi) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s21ba`.

### <a name="val-carlsonrf"></a>`carlsonRf`

```sml
val carlsonRf : real * real * real -> real
```

`carlsonRf (x, y, z)` evaluates Carlson's symmetric elliptic integral of the first kind `R_F(x, y, z)` for `x, y, z >= 0`.

**Example** `Real.abs (carlsonRf (1.0, 1.0, 1.0) - 1.0) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s21bb`.

### <a name="val-carlsonrd"></a>`carlsonRd`

```sml
val carlsonRd : real * real * real -> real
```

`carlsonRd (x, y, z)` evaluates Carlson's symmetric elliptic integral of the second kind `R_D(x, y, z)` for `x, y >= 0` and `z > 0`.

**Example** `Real.abs (carlsonRd (1.0, 1.0, 1.0) - 1.0) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s21bc`.

### <a name="val-carlsonrj"></a>`carlsonRj`

```sml
val carlsonRj : real * real * real * real -> real
```

`carlsonRj (x, y, z, p)` evaluates Carlson's symmetric elliptic integral of the third kind `R_J(x, y, z, p)` for `x, y, z >= 0` and `p <> 0`.

**Example** `Real.abs (carlsonRj (1.0, 1.0, 1.0, 1.0) - 1.0) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s21bd`.

### <a name="val-ellipk"></a>`ellipK`

```sml
val ellipK : real -> real
```

`ellipK m` evaluates the complete elliptic integral of the first kind `K(m)` for parameter `m < 1`.

**Example** `Real.abs (ellipK 0.0 - 0.5 * Math.pi) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s21bh`.

### <a name="val-ellipe"></a>`ellipE`

```sml
val ellipE : real -> real
```

`ellipE m` evaluates the complete elliptic integral of the second kind `E(m)` for parameter `m <= 1`.

**Example** `Real.abs (ellipE 0.0 - 0.5 * Math.pi) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s21bj`.

### <a name="val-ellipf"></a>`ellipF`

```sml
val ellipF : real * real -> real
```

`ellipF (phi, m)` evaluates the incomplete elliptic integral of the first kind `F(phi, m)` for amplitude `phi` and parameter `m`.

**Example** `Real.abs (ellipF (0.5 * Math.pi, 0.5) - ellipK 0.5) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s21be`.

### <a name="val-ellipeinc"></a>`ellipEInc`

```sml
val ellipEInc : real * real -> real
```

`ellipEInc (phi, m)` evaluates the incomplete elliptic integral of the second kind `E(phi, m)` for amplitude `phi` and parameter `m`.

**Example** `Real.abs (ellipEInc (0.5 * Math.pi, 0.5) - ellipE 0.5) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s21bf`.

### <a name="val-ellippi"></a>`ellipPi`

```sml
val ellipPi : real * real * real -> real
```

`ellipPi (n, phi, m)` evaluates the incomplete elliptic integral of the third kind `Pi(n; phi, m)` with denominator `(1 - n * sin^2 t)`.

**Example** `Real.abs (ellipPi (0.0, 0.7, 0.3) - ellipF (0.7, 0.3)) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s21bg`.

### <a name="val-jacobiellip"></a>`jacobiEllip`

```sml
val jacobiEllip : real * real -> {sn : real, cn : real, dn : real, ph : real}
```

`jacobiEllip (u, m)` evaluates the Jacobian elliptic functions `sn`, `cn`, `dn`, and amplitude `ph = am(u, m)` via descending Landen AGM.

**Example** `let val r = jacobiEllip (0.5, 0.3) in Real.abs (#sn r * #sn r + #cn r * #cn r - 1.0) < 1.0e~14 end`

**Equivalents** NAG Mark 31.1 `s21ca`; SciPy `special.ellipj`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-jacobiellip.sn"></a>`sn` | `real` |  |
| <a name="fld-jacobiellip.cn"></a>`cn` | `real` |  |
| <a name="fld-jacobiellip.dn"></a>`dn` | `real` |  |
| <a name="fld-jacobiellip.ph"></a>`ph` | `real` |  |

## Hypergeometric, Mathieu, orthogonal polynomials, spherical harmonics, zeta, and dilogarithm (\`S22\`)

### <a name="val-hyp1f1"></a>`hyp1f1`

```sml
val hyp1f1 : real * real * real -> real
```

`hyp1f1 (a, b, x)` evaluates Kummer's confluent hypergeometric function `1F1(a; b; x)` for real parameters.

**Example** `Real.abs (hyp1f1 (1.0, 1.0, 2.0) - Math.exp 2.0) < 1.0e~13`

**Equivalents** NAG Mark 31.1 `s22ba`.

### <a name="val-hypu"></a>`hypU`

```sml
val hypU : real * real * real -> real
```

`hypU (a, b, x)` evaluates Tricomi's confluent hypergeometric function `U(a, b, x)` for `x > 0`.

**Example** `Real.abs (hypU (1.0, 1.0, 1.0) - Math.exp 1.0 * expIntE1 1.0) < 1.0e~13`

**Equivalents** NAG Mark 31.1 `s22bb`.

### <a name="val-hyp2f1"></a>`hyp2f1`

```sml
val hyp2f1 : real * real * real * real -> real
```

`hyp2f1 (a, b, c, x)` evaluates Gauss's hypergeometric function `2F1(a, b; c; x)` for real arguments.

**Example** `Real.abs (hyp2f1 (1.0, 1.0, 2.0, 0.5) - 2.0 * Math.ln 2.0) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s22be`.

### <a name="val-chyp2f1"></a>`cHyp2f1`

```sml
val cHyp2f1 : Complex.t * Complex.t * Complex.t * Complex.t -> Complex.t
```

`cHyp2f1 (a, b, c, z)` evaluates the complex Gauss hypergeometric function `2F1(a, b; c; z)` with full analytic continuation on `C \ [1, inf)`.

**Equivalents** NAG Mark 31.1 `s22be`; SciPy `special.hyp2f1`.

### <a name="val-mathieua"></a>`mathieuA`

```sml
val mathieuA : int * real -> real
```

`mathieuA (r, q)` evaluates the Mathieu characteristic value `a_r(q)` for even periodic Mathieu functions (`r >= 0`).

**Example** `Real.abs (mathieuA (0, 0.0)) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s22za`; SciPy `special.mathieu_a`.

### <a name="val-mathieub"></a>`mathieuB`

```sml
val mathieuB : int * real -> real
```

`mathieuB (r, q)` evaluates the Mathieu characteristic value `b_r(q)` for odd periodic Mathieu functions (`r >= 1`).

**Example** `Real.abs (mathieuB (1, 0.0) - 1.0) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s22za`; SciPy `special.mathieu_b`.

### <a name="val-mathieuce"></a>`mathieuCe`

```sml
val mathieuCe : int * real * real -> real
```

`mathieuCe (r, q, x)` evaluates the even periodic Mathieu function `ce_r(x, q)` in radians (`r >= 0`).

**Example** `Real.abs (mathieuCe (0, 0.0, 0.5) - Math.sqrt 0.5) < 1.0e~14`

### <a name="val-mathieuse"></a>`mathieuSe`

```sml
val mathieuSe : int * real * real -> real
```

`mathieuSe (r, q, x)` evaluates the odd periodic Mathieu function `se_r(x, q)` in radians (`r >= 1`).

**Example** `Real.abs (mathieuSe (1, 0.0, 0.5) - Math.sin 0.5) < 1.0e~14`

### <a name="val-mathieumc"></a>`mathieuMc`

```sml
val mathieuMc : int * int * real * real -> real
```

`mathieuMc (kind, r, q, x)` evaluates the even radial Mathieu function `Mc_r^(kind)(x, q)` for `kind in {1, 2}`, `r >= 0`, and `q > 0`.

**Equivalents** SciPy `special.mathieu_modcem1`, `special.mathieu_modcem2`.

### <a name="val-mathieums"></a>`mathieuMs`

```sml
val mathieuMs : int * int * real * real -> real
```

`mathieuMs (kind, r, q, x)` evaluates the odd radial Mathieu function `Ms_r^(kind)(x, q)` for `kind in {1, 2}`, `r >= 1`, and `q > 0`.

**Equivalents** SciPy `special.mathieu_modsem1`, `special.mathieu_modsem2`.

### <a name="val-chebyshevt"></a>`chebyshevT`

```sml
val chebyshevT : int * real -> real
```

`chebyshevT (n, x)` evaluates the Chebyshev polynomial of the first kind `T_n(x)` for `n >= 0`.

**Example** `Real.abs (chebyshevT (3, 0.5) + 1.0) < 1.0e~14`

### <a name="val-chebyshevu"></a>`chebyshevU`

```sml
val chebyshevU : int * real -> real
```

`chebyshevU (n, x)` evaluates the Chebyshev polynomial of the second kind `U_n(x)` for `n >= 0`.

**Example** `Real.abs (chebyshevU (2, 0.5)) < 1.0e~14`

### <a name="val-legendrep"></a>`legendreP`

```sml
val legendreP : int * real -> real
```

`legendreP (n, x)` evaluates the Legendre polynomial `P_n(x)` for `n >= 0`.

**Example** `Real.abs (legendreP (2, 0.5) + 0.125) < 1.0e~14`

**Equivalents** NAG Mark 31.1 `s22aa`.

### <a name="val-assoclegendrep"></a>`assocLegendreP`

```sml
val assocLegendreP : int * int * real -> real
```

`assocLegendreP (l, m, x)` evaluates the associated Legendre function `P_l^m(x)` with Condon-Shortley phase `(~1)^m` for `l >= 0` and `x in [~1, 1]`.

**Example** `Real.abs (assocLegendreP (2, 1, 0.0)) < 1.0e~15`

**Equivalents** NAG Mark 31.1 `s22aa`.

### <a name="val-sphericalharmonic"></a>`sphericalHarmonic`

```sml
val sphericalHarmonic : int * int * real * real -> Complex.t
```

`sphericalHarmonic (l, m, theta, phi)` evaluates the complex spherical harmonic `Y_l^m(theta, phi)` with Condon-Shortley phase via normalized recurrence.

`theta` is the polar angle (colatitude) and `phi` is the azimuthal angle (longitude).

**Example** `Complex.abs (Complex.sub (sphericalHarmonic (0, 0, 0.5, 0.5), Complex.fromReal (0.5 / Math.sqrt Math.pi))) < 1.0e~14`

### <a name="val-hermiteh"></a>`hermiteH`

```sml
val hermiteH : int * real -> real
```

`hermiteH (n, x)` evaluates the physicist's Hermite polynomial `H_n(x)` for `n >= 0`.

**Example** `Real.abs (hermiteH (3, 1.0) + 4.0) < 1.0e~14`

### <a name="val-laguerrel"></a>`laguerreL`

```sml
val laguerreL : int * real * real -> real
```

`laguerreL (n, alpha, x)` evaluates the generalized Laguerre polynomial `L_n^(alpha)(x)` for `n >= 0`.

**Example** `Real.abs (laguerreL (2, 0.0, 1.0) + 0.5) < 1.0e~14`

### <a name="val-jacobip"></a>`jacobiP`

```sml
val jacobiP : int * real * real * real -> real
```

`jacobiP (n, alpha, beta, x)` evaluates the Jacobi polynomial `P_n^(alpha, beta)(x)` for `n >= 0`.

**Example** `Real.abs (jacobiP (2, 0.0, 0.0, 0.5) - legendreP (2, 0.5)) < 1.0e~14`

### <a name="val-riemannzeta"></a>`riemannZeta`

```sml
val riemannZeta : real -> real
```

`riemannZeta x` evaluates the real Riemann zeta function `zeta(x)` across the real line (`posInf` at `x = 1.0`).

**Example** `Real.abs (riemannZeta 2.0 - Math.pi * Math.pi / 6.0) < 1.0e~14`

### <a name="val-hurwitzzeta"></a>`hurwitzZeta`

```sml
val hurwitzZeta : real * real -> real
```

`hurwitzZeta (s, a)` evaluates the real Hurwitz zeta function `zeta(s, a)` for `s <> 1` and `a > 0`.

**Example** `Real.abs (hurwitzZeta (2.0, 1.0) - Math.pi * Math.pi / 6.0) < 1.0e~13`

### <a name="val-dilog"></a>`dilog`

```sml
val dilog : real -> real
```

`dilog x` evaluates the real dilogarithm `Li_2(x) = ~integral_0^x (ln(1 - t) / t) dt` for `x <= 1`.

**Example** `Real.abs (dilog 1.0 - Math.pi * Math.pi / 6.0) < 1.0e~14`

## Elementary trigonometric, root, and log-exp helpers (\`S01\`-\`S11\`)

### <a name="val-cbrt"></a>`cbrt`

```sml
val cbrt : real -> real
```

`cbrt x` evaluates the real cube root `x^(1/3)` preserving sign across normal and subnormal exponents.

**Example** `Real.abs (cbrt ~27.0 + 3.0) < 1.0e~15`

### <a name="val-sinpi"></a>`sinPi`

```sml
val sinPi : real -> real
```

`sinPi x` evaluates `sin(pi * x)` accurately, returning exact `0.0` at integers and `~1.0`/`1.0` at half-integers.

**Example** `Real.== (sinPi 1.0, 0.0) andalso Real.== (sinPi 0.5, 1.0)`

### <a name="val-cospi"></a>`cosPi`

```sml
val cosPi : real -> real
```

`cosPi x` evaluates `cos(pi * x)` accurately, returning exact `0.0` at half-integers and `~1.0`/`1.0` at integers.

**Example** `Real.== (cosPi 0.5, 0.0) andalso Real.== (cosPi 1.0, ~1.0)`

### <a name="val-sinc"></a>`sinc`

```sml
val sinc : real -> real
```

`sinc x` evaluates the unnormalized cardinal sine `sin(x) / x` with `sinc 0.0 = 1.0`.

**Example** `Real.== (sinc 0.0, 1.0) andalso Real.abs (sinc (Math.pi * 0.5) - 2.0 / Math.pi) < 1.0e~15`

### <a name="val-sincpi"></a>`sincPi`

```sml
val sincPi : real -> real
```

`sincPi x` evaluates the normalized cardinal sine `sin(pi * x) / (pi * x)` with `sincPi 0.0 = 1.0`.

**Example** `Real.== (sincPi 0.0, 1.0) andalso Real.abs (sincPi 0.5 - 2.0 / Math.pi) < 1.0e~15`

### <a name="val-expm1"></a>`expm1`

```sml
val expm1 : real -> real
```

`expm1 x` evaluates `exp(x) - 1` accurately without cancellation near `0.0`.

**Example** `Real.abs (expm1 1.0e~12 - 1.0e~12) <= 1.0e~24`

### <a name="val-log1p"></a>`log1p`

```sml
val log1p : real -> real
```

`log1p x` evaluates `ln(1 + x)` accurately without cancellation near `0.0`.

**Example** `Real.abs (log1p 1.0e~12 - 1.0e~12) <= 1.0e~24`

**Equivalents** NAG Mark 31.1 `s01ba`.

### <a name="val-log1mexp"></a>`log1mexp`

```sml
val log1mexp : real -> real
```

`log1mexp x` evaluates `ln(1 - exp(~x))` accurately for `x >= 0` (`nan` for `x < 0`).

**Example** `Real.abs (log1mexp (Math.ln 2.0) - Math.ln 0.5) < 1.0e~15`

### <a name="val-log1pexp"></a>`log1pexp`

```sml
val log1pexp : real -> real
```

`log1pexp x` evaluates `ln(1 + exp x)` without overflow or underflow across the real line.

**Example** `Real.abs (log1pexp 50.0 - 50.0) < 1.0e~15`

### <a name="val-logit"></a>`logit`

```sml
val logit : real -> real
```

`logit p` evaluates `ln(p / (1 - p))` on `[0, 1]`, returning `negInf` at `0.0`, `posInf` at `1.0`, and `nan` outside `[0, 1]`.

**Example** `Real.== (logit 0.5, 0.0)`

### <a name="val-expit"></a>`expit`

```sml
val expit : real -> real
```

`expit x` evaluates the logistic sigmoid `1 / (1 + exp(~x))` without overflow for large `|x|`.

**Example** `Real.== (expit 0.0, 0.5)`

### <a name="val-hypot"></a>`hypot`

```sml
val hypot : real * real -> real
```

`hypot (x, y)` evaluates `sqrt(x^2 + y^2)` without spurious intermediate overflow or underflow.

**Example** `Real.abs (hypot (3.0e200, 4.0e200) - 5.0e200) < 1.0e186`

---

<sub>Generated by runedoc from lib/math/float/special\_sig.sml; do not edit.</sub>
