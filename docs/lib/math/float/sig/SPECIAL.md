# signature SPECIAL

[Floating-point numerical mathematics](../README.md) &rsaquo; Mathematics &rsaquo; **SPECIAL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 34 of 34 entries documented |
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

Special mathematical functions: error, gamma/beta/polygamma, Bessel, and log-exp helpers.

Provides Cody [`erf`](#val-erf)/[`erfc`](#val-erfc)/[`erfcx`](#val-erfcx), [`logNdtr`](#val-logndtr), [`erfinv`](#val-erfinv), [`gamma`](#val-gamma)/[`lgamma`](#val-lgamma)/
[`clgamma`](#val-clgamma)/[`digamma`](#val-digamma)/[`trigamma`](#val-trigamma)/[`polygamma`](#val-polygamma)/[`beta`](#val-beta)/[`lbeta`](#val-lbeta), regularized
incomplete gamma and beta, Owen's `T`, Bessel `J`/`I`/`Ie`/`K`/`Ke`,
[`sinc`](#val-sinc)/[`sincPi`](#val-sincpi), and overflow-safe log-exp utilities.

## Interface

<pre>
signature SPECIAL =
sig
  val <a href="#val-erf">erf</a> : real -&gt; real
  val <a href="#val-erfc">erfc</a> : real -&gt; real
  val <a href="#val-erfcx">erfcx</a> : real -&gt; real
  val <a href="#val-erfinv">erfinv</a> : real -&gt; real
  val <a href="#val-logndtr">logNdtr</a> : real -&gt; real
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
  val <a href="#val-regbetai">regBetaI</a> : real * real * real -&gt; real
  val <a href="#val-owenst">owensT</a> : real * real -&gt; real
  val <a href="#val-besselj0">besselJ0</a> : real -&gt; real
  val <a href="#val-besselj1">besselJ1</a> : real -&gt; real
  val <a href="#val-besseljn">besselJn</a> : int * real -&gt; real
  val <a href="#val-besseli0">besselI0</a> : real -&gt; real
  val <a href="#val-besseli">besselI</a> : real * real -&gt; real
  val <a href="#val-besselie">besselIe</a> : real * real -&gt; real
  val <a href="#val-besselk">besselK</a> : real * real -&gt; real
  val <a href="#val-besselke">besselKe</a> : real * real -&gt; real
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

### <a name="val-erf"></a>`erf`

```sml
val erf : real -> real
```

`erf x` evaluates the Gauss error function `(2 / sqrt pi) * integral_0^x exp(-t^2) dt` via Cody's rational Chebyshev approximations.

**Example** `Real.abs (erf 1.0 - 0.8427007929497149) < 1.0e~14`

### <a name="val-erfc"></a>`erfc`

```sml
val erfc : real -> real
```

`erfc x` evaluates the complementary error function `1 - erf x` accurately in the tails via Cody's rational Chebyshev approximations.

**Example** `Real.abs (erfc 0.0 - 1.0) < 1.0e~15`

### <a name="val-erfcx"></a>`erfcx`

```sml
val erfcx : real -> real
```

`erfcx x` evaluates the scaled complementary error function `exp(x^2) * erfc x` without intermediate overflow or underflow.

**Example** `Real.abs (erfcx 100.0 - 0.005641613782989433) < 1.0e~15`

### <a name="val-erfinv"></a>`erfinv`

```sml
val erfinv : real -> real
```

`erfinv y` evaluates the inverse error function on `(-1, 1)` via Wichura AS 241 rational initialization and Halley refinement.

**Example** `Real.abs (erf (erfinv 0.5) - 0.5) < 1.0e~14`

### <a name="val-logndtr"></a>`logNdtr`

```sml
val logNdtr : real -> real
```

`logNdtr x` evaluates `ln Phi(x)`, the log standard normal CDF, accurately across the entire real line without underflow.

**Example** `Real.abs (logNdtr ~1000.0 + 500007.8266948122) < 1.0e~9`

### <a name="val-gamma"></a>`gamma`

```sml
val gamma : real -> real
```

`gamma x` evaluates the real Euler Gamma function via the Lanczos approximation (`g = 7`, `N = 9`) and Euler reflection.

**Example** `Real.abs (gamma 0.5 - Math.sqrt Math.pi) < 1.0e~14`

### <a name="val-lgamma"></a>`lgamma`

```sml
val lgamma : real -> real
```

`lgamma x` evaluates `ln |Gamma(x)|` accurately without overflow for large arguments.

### <a name="val-clgamma"></a>`clgamma`

```sml
val clgamma : Complex.t -> Complex.t
```

`clgamma z` evaluates the principal complex log-gamma function `ln Gamma(z)` via Lanczos (`g = 7, N = 9`) and Euler reflection.

The imaginary part is continuous along negative real segments between poles.

**Example** `Complex.abs (Complex.sub (Complex.exp (clgamma (Complex.rect (0.25, 1.5))), Complex.gamma (Complex.rect (0.25, 1.5)))) < 1.0e~12`

### <a name="val-digamma"></a>`digamma`

```sml
val digamma : real -> real
```

`digamma x` evaluates the logarithmic derivative `psi(x) = Gamma'(x) / Gamma(x)`.

### <a name="val-trigamma"></a>`trigamma`

```sml
val trigamma : real -> real
```

`trigamma x` evaluates the trigamma function `psi'(x) = d^2/dx^2 ln Gamma(x)` via recurrence, reflection, and Bernoulli series.

**Example** `Real.abs (trigamma 1.0 - Math.pi * Math.pi / 6.0) < 1.0e~14`

### <a name="val-polygamma"></a>`polygamma`

```sml
val polygamma : int * real -> real
```

`polygamma (n, x)` evaluates the `n`\-th derivative of `digamma x` (`psi^(n)(x)`), returning `nan` for `n < 0` or at non-positive integers.

**Example** `Real.abs (polygamma (1, 2.0) - (Math.pi * Math.pi / 6.0 - 1.0)) < 1.0e~14`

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

### <a name="val-reggammaq"></a>`regGammaQ`

```sml
val regGammaQ : real * real -> real
```

`regGammaQ (a, x)` evaluates the regularized upper incomplete gamma function `Q(a, x) = 1 - P(a, x)` for `a > 0` and `x >= 0`.

### <a name="val-regbetai"></a>`regBetaI`

```sml
val regBetaI : real * real * real -> real
```

`regBetaI (a, b, x)` evaluates the regularized incomplete beta function `I_x(a, b)` for `a > 0`, `b > 0`, and `x in [0, 1]`.

**Example** `Real.abs (regBetaI (2.0, 3.0, 0.5) - 0.6875) < 1.0e~14`

### <a name="val-owenst"></a>`owensT`

```sml
val owensT : real * real -> real
```

`owensT (h, a)` evaluates Owen's T function `T(h, a)` to high accuracy across all finite and infinite arguments.

**Example** `Real.abs (owensT (0.0, 1.0) - 0.125) < 1.0e~15`

### <a name="val-besselj0"></a>`besselJ0`

```sml
val besselJ0 : real -> real
```

`besselJ0 x` evaluates the Bessel function of the first kind of order zero `J_0(x)`.

**Example** `Real.abs (besselJ0 0.0 - 1.0) < 1.0e~15`

### <a name="val-besselj1"></a>`besselJ1`

```sml
val besselJ1 : real -> real
```

`besselJ1 x` evaluates the Bessel function of the first kind of order one `J_1(x)`.

### <a name="val-besseljn"></a>`besselJn`

```sml
val besselJn : int * real -> real
```

`besselJn (n, x)` evaluates the Bessel function of the first kind of integer order `n`, `J_n(x)`.

### <a name="val-besseli0"></a>`besselI0`

```sml
val besselI0 : real -> real
```

`besselI0 x` evaluates the modified Bessel function of the first kind of order zero `I_0(x)`.

**Example** `Real.abs (besselI0 0.0 - 1.0) < 1.0e~15 andalso Real.abs (besselI0 1.0 - 1.2660658777520084) < 1.0e~14`

### <a name="val-besseli"></a>`besselI`

```sml
val besselI : real * real -> real
```

`besselI (nu, x)` evaluates the modified Bessel function of the first kind `I_nu(x)` for real order `nu`.

**Example** `Real.abs (besselI (0.5, 1.0) - Math.sqrt (2.0 / Math.pi) * Math.sinh 1.0) < 1.0e~13`

### <a name="val-besselie"></a>`besselIe`

```sml
val besselIe : real * real -> real
```

`besselIe (nu, x)` evaluates the exponentially scaled modified Bessel function `exp(-|x|) * I_nu(x)` for real order `nu`.

**Example** `Real.abs (besselIe (0.0, 100.0) - 0.03994437929909668) < 1.0e~13`

### <a name="val-besselk"></a>`besselK`

```sml
val besselK : real * real -> real
```

`besselK (nu, x)` evaluates the modified Bessel function of the second kind `K_nu(x)` for real order `nu` and `x > 0`.

**Example** `Real.abs (besselK (0.5, 1.0) - Math.sqrt (0.5 * Math.pi) * Math.exp ~1.0) < 1.0e~13`

### <a name="val-besselke"></a>`besselKe`

```sml
val besselKe : real * real -> real
```

`besselKe (nu, x)` evaluates the exponentially scaled modified Bessel function `exp(x) * K_nu(x)` for real order `nu` and `x > 0`.

**Example** `Real.abs (besselKe (0.5, 100.0) - Math.sqrt (0.5 * Math.pi / 100.0)) < 1.0e~13`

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

### <a name="val-log1mexp"></a>`log1mexp`

```sml
val log1mexp : real -> real
```

`log1mexp x` evaluates `ln(1 - exp(-x))` accurately for `x >= 0` (`nan` for `x < 0`).

**Example** `Real.abs (log1mexp (Math.ln 2.0) - Math.ln 0.5) < 1.0e~15`

### <a name="val-log1pexp"></a>`log1pexp`

```sml
val log1pexp : real -> real
```

`log1pexp x` evaluates `ln(1 + exp(x))` without overflow or underflow across the real line.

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

`expit x` evaluates the logistic sigmoid `1 / (1 + exp(-x))` without overflow for large `|x|`.

**Example** `Real.== (expit 0.0, 0.5)`

### <a name="val-hypot"></a>`hypot`

```sml
val hypot : real * real -> real
```

`hypot (x, y)` evaluates `sqrt(x^2 + y^2)` without spurious intermediate overflow or underflow.

**Example** `Real.abs (hypot (3.0e200, 4.0e200) - 5.0e200) < 1.0e186`

---

<sub>Generated by runedoc from lib/math/float/special\_sig.sml; do not edit.</sub>
