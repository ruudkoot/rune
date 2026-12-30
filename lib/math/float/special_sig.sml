(* Special mathematical functions: NAG Mark 31.1 `S01`-`S22` parity on IEEE-754
   binary64 reals and `Complex.t`.

   Provides error, Faddeeva, Dawson, Gamma, Beta, polygamma, incomplete Gamma
   and Beta (and inverses), Owen's `T`, Lambert `W`, exponential, logarithmic,
   trigonometric, hyperbolic, and Fresnel integrals, Airy, real/complex/scaled
   Bessel and Hankel, spherical Bessel, Bessel zeros, Kelvin, Struve, Carlson
   and Legendre elliptic integrals, Jacobian elliptic functions, Kummer `1F1`,
   Tricomi `U`, real/complex Gauss `2F1`, Mathieu functions, orthogonal
   polynomials, spherical harmonics, Riemann/Hurwitz zeta, dilogarithm, and
   overflow-safe elementary utilities.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `S01`-`S22` (`s13*`, `s14*`, `s15*`, `s17*`,
   `s18*`, `s19*`, `s20*`, `s21*`, `s22*`), `C05` (`c05ba`, `c05bb`); SciPy
   `scipy.special`; GSL `gsl_sf_*`. *)
signature SPECIAL =
sig
  (* ---- Error, Faddeeva, Dawson, and Normal tail functions (`S15`) ---- *)

  (* `erf x` evaluates the Gauss error function `(2 / sqrt pi) * integral_0^x exp(-t^2) dt` via Cody's rational Chebyshev approximations.

     Example: `Real.abs (erf 1.0 - 0.8427007929497149) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s15ae`. *)
  val erf : real -> real

  (* `erfc x` evaluates the complementary error function `1 - erf x` accurately in the tails via Cody's rational Chebyshev approximations.

     Example: `Real.abs (erfc 0.0 - 1.0) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s15ad`. *)
  val erfc : real -> real

  (* `erfcx x` evaluates the scaled complementary error function `exp(x^2) * erfc x` without intermediate overflow or underflow.

     Example: `Real.abs (erfcx 100.0 - 0.005641613782989433) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s15ag`. *)
  val erfcx : real -> real

  (* `erfinv y` evaluates the inverse error function on `(-1, 1)` via Wichura AS 241 rational initialization and Halley refinement.

     Example: `Real.abs (erf (erfinv 0.5) - 0.5) < 1.0e~14` *)
  val erfinv : real -> real

  (* `erfcinv y` evaluates the inverse complementary error function on `[0, 2]`, accurate into extreme tails down to `y ~ 1e~300`.

     Example: `Real.abs (erfc (erfcinv 0.25) - 0.25) < 1.0e~14` *)
  val erfcinv : real -> real

  (* `erfi x` evaluates the imaginary error function `-i * erf(i * x) = (2 / sqrt pi) * integral_0^x exp(t^2) dt`.

     Example: `Real.abs (erfi 1.0 - 1.6504257587975428) < 1.0e~13` *)
  val erfi : real -> real

  (* `dawson x` evaluates Dawson's integral `exp(-x^2) * integral_0^x exp(t^2) dt` across the real line.

     Example: `Real.abs (dawson 1.0 - 0.5380795069127684) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s15af`. *)
  val dawson : real -> real

  (* `faddeeva z` evaluates the complex Faddeeva function `w(z) = exp(-z^2) * erfc(-i * z)` across all four quadrants.

     Example: `Complex.abs (Complex.sub (faddeeva Complex.zero, Complex.one)) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s15dd`; SciPy `special.wofz`. *)
  val faddeeva : Complex.t -> Complex.t

  (* `logNdtr x` evaluates `ln Phi(x)`, the log standard normal CDF, accurately across the entire real line without underflow.

     Example: `Real.abs (logNdtr ~1000.0 + 500007.8266948122) < 1.0e~9`

     Equivalents: NAG Mark 31.1 `s15ab`. *)
  val logNdtr : real -> real

  (* `owensT (h, a)` evaluates Owen's T function `T(h, a)` to high accuracy across all finite and infinite arguments.

     Example: `Real.abs (owensT (0.0, 1.0) - 0.125) < 1.0e~15` *)
  val owensT : real * real -> real

  (* ---- Gamma, Beta, polygamma, and incomplete inverses (`S14`) ---- *)

  (* `gamma x` evaluates the real Euler Gamma function via the Lanczos approximation (`g = 7`, `N = 9`) and Euler reflection.

     Example: `Real.abs (gamma 0.5 - Math.sqrt Math.pi) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s14aa`. *)
  val gamma : real -> real

  (* `lgamma x` evaluates `ln |Gamma(x)|` accurately without overflow for large arguments.

     Equivalents: NAG Mark 31.1 `s14ab`. *)
  val lgamma : real -> real

  (* `clgamma z` evaluates the principal complex log-gamma function `ln Gamma(z)` via Lanczos (`g = 7, N = 9`) and Euler reflection.

     The imaginary part is continuous along negative real segments between poles.

     Example: `Complex.abs (Complex.sub (Complex.exp (clgamma (Complex.rect (0.25, 1.5))), Complex.gamma (Complex.rect (0.25, 1.5)))) < 1.0e~12`

     Equivalents: NAG Mark 31.1 `s14ag`. *)
  val clgamma : Complex.t -> Complex.t

  (* `digamma x` evaluates the logarithmic derivative `psi(x) = Gamma'(x) / Gamma(x)`.

     Equivalents: NAG Mark 31.1 `s14ad`. *)
  val digamma : real -> real

  (* `trigamma x` evaluates the trigamma function `psi'(x) = d^2/dx^2 ln Gamma(x)` via recurrence, reflection, and Bernoulli series.

     Example: `Real.abs (trigamma 1.0 - Math.pi * Math.pi / 6.0) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s14ad`. *)
  val trigamma : real -> real

  (* `polygamma (n, x)` evaluates the `n`-th derivative of `digamma x` (`psi^(n)(x)`), returning `nan` for `n < 0` or at non-positive integers.

     Example: `Real.abs (polygamma (1, 2.0) - (Math.pi * Math.pi / 6.0 - 1.0)) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s14ad`. *)
  val polygamma : int * real -> real

  (* `beta (a, b)` evaluates the Euler Beta function `Gamma(a) * Gamma(b) / Gamma(a + b)` for positive `a` and `b`. *)
  val beta : real * real -> real

  (* `lbeta (a, b)` evaluates `ln B(a, b)` for positive `a` and `b` using Stirling remainder cancellation for large arguments. *)
  val lbeta : real * real -> real

  (* `regGammaP (a, x)` evaluates the regularized lower incomplete gamma function `P(a, x) = gamma(a, x) / Gamma(a)` for `a > 0` and `x >= 0`.

     Example: `Real.abs (regGammaP (1.0, 1.0) - (1.0 - Math.exp ~1.0)) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s14ba`. *)
  val regGammaP : real * real -> real

  (* `regGammaQ (a, x)` evaluates the regularized upper incomplete gamma function `Q(a, x) = 1 - P(a, x)` for `a > 0` and `x >= 0`.

     Equivalents: NAG Mark 31.1 `s14ba`. *)
  val regGammaQ : real * real -> real

  (* `regGammaPInv (a, p)` solves `regGammaP (a, x) = p` for `x >= 0` given `a > 0` and `p in [0, 1]`.

     Example: `Real.abs (regGammaP (2.5, regGammaPInv (2.5, 0.7)) - 0.7) < 1.0e~13`

     Equivalents: SciPy `special.gammaincinv`. *)
  val regGammaPInv : real * real -> real

  (* `regGammaQInv (a, q)` solves `regGammaQ (a, x) = q` for `x >= 0` given `a > 0` and `q in [0, 1]`, preserving accuracy in deep tails.

     Example: `Real.abs (regGammaQ (2.5, regGammaQInv (2.5, 0.3)) - 0.3) < 1.0e~13`

     Equivalents: SciPy `special.gammainccinv`. *)
  val regGammaQInv : real * real -> real

  (* `regBetaI (a, b, x)` evaluates the regularized incomplete beta function `I_x(a, b)` for `a > 0`, `b > 0`, and `x in [0, 1]`.

     Example: `Real.abs (regBetaI (2.0, 3.0, 0.5) - 0.6875) < 1.0e~14` *)
  val regBetaI : real * real * real -> real

  (* `regBetaIInv (a, b, p)` solves `regBetaI (a, b, x) = p` for `x in [0, 1]` given `a > 0`, `b > 0`, and `p in [0, 1]`.

     Example: `Real.abs (regBetaI (2.0, 3.0, regBetaIInv (2.0, 3.0, 0.6875)) - 0.6875) < 1.0e~13`

     Equivalents: SciPy `special.betaincinv`. *)
  val regBetaIInv : real * real * real -> real

  (* ---- Exponential, logarithmic, trigonometric, hyperbolic, and Fresnel integrals (`S13`, `S20`) ---- *)

  (* `expIntE1 x` evaluates the exponential integral `E_1(x) = integral_x^inf (exp(-t) / t) dt` for `x > 0`.

     Example: `Real.abs (expIntE1 1.0 - 0.21938393439552027) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s13aa`. *)
  val expIntE1 : real -> real

  (* `expIntEi x` evaluates the Cauchy principal value exponential integral `Ei(x)` for real `x`.

     Example: `Real.abs (expIntEi 1.0 - 1.8951178163559368) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s13aa`. *)
  val expIntEi : real -> real

  (* `expIntEn (n, x)` evaluates the generalized exponential integral `E_n(x) = integral_1^inf (exp(-x * t) / t^n) dt` for `n >= 0` and `x >= 0`.

     Example: `Real.abs (expIntEn (2, 1.0) - (Math.exp ~1.0 - expIntE1 1.0)) < 1.0e~14` *)
  val expIntEn : int * real -> real

  (* `logIntLi x` evaluates the logarithmic integral `li(x) = Ei(ln x)` for `x >= 0`.

     Example: `Real.abs (logIntLi 2.0 - 1.0451637801174928) < 1.0e~13` *)
  val logIntLi : real -> real

  (* `sinIntSi x` evaluates the sine integral `Si(x) = integral_0^x (sin t / t) dt` across the real line.

     Example: `Real.abs (sinIntSi 1.0 - 0.946083070367183) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s13ad`. *)
  val sinIntSi : real -> real

  (* `cosIntCi x` evaluates the cosine integral `Ci(x) = gamma + ln x + integral_0^x ((cos t - 1) / t) dt` for `x > 0`.

     Example: `Real.abs (cosIntCi 1.0 - 0.33740392290096813) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s13ac`. *)
  val cosIntCi : real -> real

  (* `sinhIntShi x` evaluates the hyperbolic sine integral `Shi(x) = integral_0^x (sinh t / t) dt` across the real line.

     Example: `Real.abs (sinhIntShi 1.0 - 1.0572508753757285) < 1.0e~14` *)
  val sinhIntShi : real -> real

  (* `coshIntChi x` evaluates the hyperbolic cosine integral `Chi(x) = gamma + ln x + integral_0^x ((cosh t - 1) / t) dt` for `x > 0`.

     Example: `Real.abs (coshIntChi 1.0 - 0.8378669409802082) < 1.0e~14` *)
  val coshIntChi : real -> real

  (* `fresnelS x` evaluates the normalized Fresnel sine integral `S(x) = integral_0^x sin(pi * t^2 / 2) dt`.

     Example: `Real.abs (fresnelS 1.0 - 0.43825914739035476) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s20ac`. *)
  val fresnelS : real -> real

  (* `fresnelC x` evaluates the normalized Fresnel cosine integral `C(x) = integral_0^x cos(pi * t^2 / 2) dt`.

     Example: `Real.abs (fresnelC 1.0 - 0.7798934003768229) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s20ad`. *)
  val fresnelC : real -> real

  (* ---- Lambert W functions (`C05`) ---- *)

  (* `lambertW0 x` evaluates the principal real branch `W_0(x)` solving `w * exp w = x` for `x >= ~exp(~1)`.

     Example: `Real.abs (lambertW0 1.0 - 0.5671432904097838) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `c05ba`. *)
  val lambertW0 : real -> real

  (* `lambertWm1 x` evaluates the lower real branch `W_{~1}(x)` solving `w * exp w = x` for `~exp(~1) <= x <= 0`.

     Example: `Real.abs (lambertWm1 ~0.2 - ~2.5426413577735265) < 1.0e~13`

     Equivalents: NAG Mark 31.1 `c05ba`. *)
  val lambertWm1 : real -> real

  (* `lambertWComplex (k, z)` evaluates the `k`-th complex branch `W_k(z)` solving `w * exp w = z` via Halley iteration.

     Example: `Complex.abs (Complex.sub (lambertWComplex (0, Complex.fromReal 1.0), Complex.fromReal (lambertW0 1.0))) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `c05bb`. *)
  val lambertWComplex : int * Complex.t -> Complex.t

  (* ---- Airy functions (`S17`) ---- *)

  (* `airyAi x` evaluates the real Airy function of the first kind `Ai(x)`.

     Example: `Real.abs (airyAi 0.0 - 0.35502805388781724) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s17ag`. *)
  val airyAi : real -> real

  (* `airyBi x` evaluates the real Airy function of the second kind `Bi(x)`.

     Example: `Real.abs (airyBi 0.0 - 0.6149266274460007) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s17ah`. *)
  val airyBi : real -> real

  (* `airyAiPrime x` evaluates the real Airy derivative `Ai'(x)`.

     Example: `Real.abs (airyAiPrime 0.0 + 0.2588194037928068) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s17aj`. *)
  val airyAiPrime : real -> real

  (* `airyBiPrime x` evaluates the real Airy derivative `Bi'(x)`.

     Example: `Real.abs (airyBiPrime 0.0 - 0.4482883573538264) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s17ak`. *)
  val airyBiPrime : real -> real

  (* `airyAie x` evaluates the exponentially scaled Airy function `exp((2 / 3) * x^(3 / 2)) * Ai(x)` for `x >= 0` and `Ai(x)` for `x < 0`.

     Equivalents: NAG Mark 31.1 `s17dg`. *)
  val airyAie : real -> real

  (* `airyBie x` evaluates the exponentially scaled Airy function `exp(~(2 / 3) * x^(3 / 2)) * Bi(x)` for `x >= 0` and `Bi(x)` for `x < 0`.

     Equivalents: NAG Mark 31.1 `s17dh`. *)
  val airyBie : real -> real

  (* `airyAiPrimeE x` evaluates the exponentially scaled Airy derivative `exp((2 / 3) * x^(3 / 2)) * Ai'(x)` for `x >= 0` and `Ai'(x)` for `x < 0`.

     Equivalents: NAG Mark 31.1 `s17dg`. *)
  val airyAiPrimeE : real -> real

  (* `airyBiPrimeE x` evaluates the exponentially scaled Airy derivative `exp(~(2 / 3) * x^(3 / 2)) * Bi'(x)` for `x >= 0` and `Bi'(x)` for `x < 0`.

     Equivalents: NAG Mark 31.1 `s17dh`. *)
  val airyBiPrimeE : real -> real

  (* `cAiryAi z` evaluates the complex Airy function `Ai(z)` across all four quadrants.

     Equivalents: NAG Mark 31.1 `s17dg`. *)
  val cAiryAi : Complex.t -> Complex.t

  (* `cAiryBi z` evaluates the complex Airy function `Bi(z)` across all four quadrants.

     Equivalents: NAG Mark 31.1 `s17dh`. *)
  val cAiryBi : Complex.t -> Complex.t

  (* `cAiryAiPrime z` evaluates the complex Airy derivative `Ai'(z)` across all four quadrants.

     Equivalents: NAG Mark 31.1 `s17dg`. *)
  val cAiryAiPrime : Complex.t -> Complex.t

  (* `cAiryBiPrime z` evaluates the complex Airy derivative `Bi'(z)` across all four quadrants.

     Equivalents: NAG Mark 31.1 `s17dh`. *)
  val cAiryBiPrime : Complex.t -> Complex.t

  (* `cAiryAie z` evaluates the exponentially scaled complex Airy function `exp((2 / 3) * z^(3 / 2)) * Ai(z)`.

     Equivalents: NAG Mark 31.1 `s17dg`. *)
  val cAiryAie : Complex.t -> Complex.t

  (* `cAiryBie z` evaluates the exponentially scaled complex Airy function `exp(~|Re((2 / 3) * z^(3 / 2))|) * Bi(z)`.

     Equivalents: NAG Mark 31.1 `s17dh`. *)
  val cAiryBie : Complex.t -> Complex.t

  (* `cAiryAiPrimeE z` evaluates the exponentially scaled complex Airy derivative `exp((2 / 3) * z^(3 / 2)) * Ai'(z)`.

     Equivalents: NAG Mark 31.1 `s17dg`. *)
  val cAiryAiPrimeE : Complex.t -> Complex.t

  (* `cAiryBiPrimeE z` evaluates the exponentially scaled complex Airy derivative `exp(~|Re((2 / 3) * z^(3 / 2))|) * Bi'(z)`.

     Equivalents: NAG Mark 31.1 `s17dh`. *)
  val cAiryBiPrimeE : Complex.t -> Complex.t

  (* ---- Real, complex, scaled, and spherical Bessel and Hankel functions (`S17`, `S18`) ---- *)

  (* `besselJ0 x` evaluates the Bessel function of the first kind of order zero `J_0(x)`.

     Example: `Real.abs (besselJ0 0.0 - 1.0) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s17ae`. *)
  val besselJ0 : real -> real

  (* `besselJ1 x` evaluates the Bessel function of the first kind of order one `J_1(x)`.

     Equivalents: NAG Mark 31.1 `s17af`. *)
  val besselJ1 : real -> real

  (* `besselJn (n, x)` evaluates the Bessel function of the first kind of integer order `n`, `J_n(x)`. *)
  val besselJn : int * real -> real

  (* `besselY0 x` evaluates the Bessel function of the second kind of order zero `Y_0(x)` for `x > 0`.

     Equivalents: NAG Mark 31.1 `s17ac`. *)
  val besselY0 : real -> real

  (* `besselY1 x` evaluates the Bessel function of the second kind of order one `Y_1(x)` for `x > 0`.

     Equivalents: NAG Mark 31.1 `s17ad`. *)
  val besselY1 : real -> real

  (* `besselYn (n, x)` evaluates the Bessel function of the second kind of integer order `n`, `Y_n(x)` for `x > 0`. *)
  val besselYn : int * real -> real

  (* `besselJ (nu, x)` evaluates the Bessel function of the first kind `J_nu(x)` for real order `nu`.

     Example: `Real.abs (besselJ (0.5, 1.0) - Math.sqrt (2.0 / Math.pi) * Math.sin 1.0) < 1.0e~13`

     Equivalents: NAG Mark 31.1 `s17de`. *)
  val besselJ : real * real -> real

  (* `besselY (nu, x)` evaluates the Bessel function of the second kind `Y_nu(x)` for real order `nu` and `x > 0`.

     Example: `Real.abs (besselY (0.5, 1.0) + Math.sqrt (2.0 / Math.pi) * Math.cos 1.0) < 1.0e~13`

     Equivalents: NAG Mark 31.1 `s17dc`. *)
  val besselY : real * real -> real

  (* `besselJe (nu, x)` evaluates the exponentially scaled real Bessel function `exp(~|Im x|) * J_nu(x) = J_nu(x)`.

     Equivalents: NAG Mark 31.1 `s17de`; SciPy `special.jve`. *)
  val besselJe : real * real -> real

  (* `besselYe (nu, x)` evaluates the exponentially scaled real Bessel function `exp(~|Im x|) * Y_nu(x) = Y_nu(x)` for `x > 0`.

     Equivalents: NAG Mark 31.1 `s17dc`; SciPy `special.yve`. *)
  val besselYe : real * real -> real

  (* `besselI0 x` evaluates the modified Bessel function of the first kind of order zero `I_0(x)`.

     Example: `Real.abs (besselI0 0.0 - 1.0) < 1.0e~15 andalso Real.abs (besselI0 1.0 - 1.2660658777520084) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s18ae`. *)
  val besselI0 : real -> real

  (* `besselI (nu, x)` evaluates the modified Bessel function of the first kind `I_nu(x)` for real order `nu`.

     Example: `Real.abs (besselI (0.5, 1.0) - Math.sqrt (2.0 / Math.pi) * Math.sinh 1.0) < 1.0e~13`

     Equivalents: NAG Mark 31.1 `s18de`. *)
  val besselI : real * real -> real

  (* `besselIe (nu, x)` evaluates the exponentially scaled modified Bessel function `exp(~|x|) * I_nu(x)` for real order `nu`.

     Example: `Real.abs (besselIe (0.0, 100.0) - 0.03994437929909668) < 1.0e~13`

     Equivalents: NAG Mark 31.1 `s18ce`, `s18de`. *)
  val besselIe : real * real -> real

  (* `besselK (nu, x)` evaluates the modified Bessel function of the second kind `K_nu(x)` for real order `nu` and `x > 0`.

     Example: `Real.abs (besselK (0.5, 1.0) - Math.sqrt (0.5 * Math.pi) * Math.exp ~1.0) < 1.0e~13`

     Equivalents: NAG Mark 31.1 `s18dc`. *)
  val besselK : real * real -> real

  (* `besselKe (nu, x)` evaluates the exponentially scaled modified Bessel function `exp x * K_nu(x)` for real order `nu` and `x > 0`.

     Example: `Real.abs (besselKe (0.5, 100.0) - Math.sqrt (0.5 * Math.pi / 100.0)) < 1.0e~13`

     Equivalents: NAG Mark 31.1 `s18cc`, `s18dc`. *)
  val besselKe : real * real -> real

  (* `cBesselJ (nu, z)` evaluates the complex Bessel function of the first kind `J_nu(z)` for real order `nu`.

     Equivalents: NAG Mark 31.1 `s17de`. *)
  val cBesselJ : real * Complex.t -> Complex.t

  (* `cBesselY (nu, z)` evaluates the complex Bessel function of the second kind `Y_nu(z)` for real order `nu`.

     Equivalents: NAG Mark 31.1 `s17dc`. *)
  val cBesselY : real * Complex.t -> Complex.t

  (* `cBesselI (nu, z)` evaluates the complex modified Bessel function of the first kind `I_nu(z)` for real order `nu`.

     Equivalents: NAG Mark 31.1 `s18de`. *)
  val cBesselI : real * Complex.t -> Complex.t

  (* `cBesselK (nu, z)` evaluates the complex modified Bessel function of the second kind `K_nu(z)` for real order `nu`.

     Equivalents: NAG Mark 31.1 `s18dc`. *)
  val cBesselK : real * Complex.t -> Complex.t

  (* `cBesselJe (nu, z)` evaluates the scaled complex Bessel function `exp(~|Im z|) * J_nu(z)` for real order `nu`.

     Equivalents: NAG Mark 31.1 `s17de`; SciPy `special.jve`. *)
  val cBesselJe : real * Complex.t -> Complex.t

  (* `cBesselYe (nu, z)` evaluates the scaled complex Bessel function `exp(~|Im z|) * Y_nu(z)` for real order `nu`.

     Equivalents: NAG Mark 31.1 `s17dc`; SciPy `special.yve`. *)
  val cBesselYe : real * Complex.t -> Complex.t

  (* `cBesselIe (nu, z)` evaluates the scaled complex modified Bessel function `exp(~|Re z|) * I_nu(z)` for real order `nu`.

     Equivalents: NAG Mark 31.1 `s18de`; SciPy `special.ive`. *)
  val cBesselIe : real * Complex.t -> Complex.t

  (* `cBesselKe (nu, z)` evaluates the scaled complex modified Bessel function `exp z * K_nu(z)` for real order `nu`.

     Equivalents: NAG Mark 31.1 `s18dc`; SciPy `special.kve`. *)
  val cBesselKe : real * Complex.t -> Complex.t

  (* `hankelH1 (nu, z)` evaluates the Hankel function of the first kind `H_nu^(1)(z) = J_nu(z) + i * Y_nu(z)`.

     Equivalents: NAG Mark 31.1 `s17dl`. *)
  val hankelH1 : real * Complex.t -> Complex.t

  (* `hankelH2 (nu, z)` evaluates the Hankel function of the second kind `H_nu^(2)(z) = J_nu(z) - i * Y_nu(z)`.

     Equivalents: NAG Mark 31.1 `s17dl`. *)
  val hankelH2 : real * Complex.t -> Complex.t

  (* `hankelH1e (nu, z)` evaluates the exponentially scaled Hankel function `exp(~i * z) * H_nu^(1)(z)`.

     Equivalents: NAG Mark 31.1 `s17dl`; SciPy `special.hankel1e`. *)
  val hankelH1e : real * Complex.t -> Complex.t

  (* `hankelH2e (nu, z)` evaluates the exponentially scaled Hankel function `exp(i * z) * H_nu^(2)(z)`.

     Equivalents: NAG Mark 31.1 `s17dl`; SciPy `special.hankel2e`. *)
  val hankelH2e : real * Complex.t -> Complex.t

  (* `sphBesselJ (n, x)` evaluates the spherical Bessel function of the first kind `j_n(x) = sqrt(pi / (2 * x)) * J_{n + 1/2}(x)` for `n >= 0`.

     Example: `Real.abs (sphBesselJ (0, 1.0) - Math.sin 1.0) < 1.0e~14` *)
  val sphBesselJ : int * real -> real

  (* `sphBesselY (n, x)` evaluates the spherical Bessel function of the second kind `y_n(x) = sqrt(pi / (2 * x)) * Y_{n + 1/2}(x)` for `n >= 0`.

     Example: `Real.abs (sphBesselY (0, 1.0) + Math.cos 1.0) < 1.0e~14` *)
  val sphBesselY : int * real -> real

  (* `sphBesselI (n, x)` evaluates the modified spherical Bessel function `i_n(x) = sqrt(pi / (2 * x)) * I_{n + 1/2}(x)` for `n >= 0`.

     Example: `Real.abs (sphBesselI (0, 1.0) - Math.sinh 1.0) < 1.0e~14` *)
  val sphBesselI : int * real -> real

  (* `sphBesselK (n, x)` evaluates the modified spherical Bessel function `k_n(x) = sqrt(pi / (2 * x)) * K_{n + 1/2}(x)` for `n >= 0` and `x > 0`.

     Example: `Real.abs (sphBesselK (0, 1.0) - 0.5 * Math.pi * Math.exp ~1.0) < 1.0e~14` *)
  val sphBesselK : int * real -> real

  (* `besselJZero (nu, k)` evaluates the `k`-th positive zero `j_{nu, k}` of `J_nu(x)` for `nu > ~1` and `k >= 1`.

     Example: `Real.abs (besselJZero (0.0, 1) - 2.4048255576957728) < 1.0e~13` *)
  val besselJZero : real * int -> real

  (* `besselYZero (nu, k)` evaluates the `k`-th positive zero `y_{nu, k}` of `Y_nu(x)` for `nu > ~1` and `k >= 1`.

     Example: `Real.abs (besselYZero (0.0, 1) - 0.8935769662791675) < 1.0e~13` *)
  val besselYZero : real * int -> real

  (* ---- Kelvin and Struve functions (`S19`) ---- *)

  (* `kelvinBer x` evaluates the Kelvin function `ber(x) = Re(I_0(|x| * exp(i * pi / 4)))`.

     Example: `Real.abs (kelvinBer 0.0 - 1.0) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s19aa`. *)
  val kelvinBer : real -> real

  (* `kelvinBei x` evaluates the Kelvin function `bei(x) = Im(I_0(|x| * exp(i * pi / 4)))`.

     Example: `Real.abs (kelvinBei 0.0) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s19ab`. *)
  val kelvinBei : real -> real

  (* `kelvinKer x` evaluates the Kelvin function `ker(x) = Re(K_0(x * exp(i * pi / 4)))` for `x > 0`.

     Equivalents: NAG Mark 31.1 `s19ac`. *)
  val kelvinKer : real -> real

  (* `kelvinKei x` evaluates the Kelvin function `kei(x) = Im(K_0(x * exp(i * pi / 4)))` for `x >= 0`.

     Equivalents: NAG Mark 31.1 `s19ad`. *)
  val kelvinKei : real -> real

  (* `struveH (nu, x)` evaluates the Struve function `H_nu(x)` for real order `nu`.

     Example: `Real.abs (struveH (0.5, 2.0) - Math.sqrt (2.0 / (Math.pi * 2.0)) * (1.0 - Math.cos 2.0)) < 1.0e~13` *)
  val struveH : real * real -> real

  (* `struveL (nu, x)` evaluates the modified Struve function `L_nu(x)` for real order `nu`.

     Example: `Real.abs (struveL (0.5, 2.0) - Math.sqrt (2.0 / (Math.pi * 2.0)) * (Math.cosh 2.0 - 1.0)) < 1.0e~13` *)
  val struveL : real * real -> real

  (* ---- Carlson and Legendre elliptic integrals and Jacobian elliptic functions (`S21`) ---- *)

  (* `carlsonRc (x, y)` evaluates Carlson's degenerate symmetric elliptic integral `R_C(x, y)` for `x >= 0` and `y <> 0` (Cauchy PV for `y < 0`).

     Example: `Real.abs (carlsonRc (0.0, 1.0) - 0.5 * Math.pi) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s21ba`. *)
  val carlsonRc : real * real -> real

  (* `carlsonRf (x, y, z)` evaluates Carlson's symmetric elliptic integral of the first kind `R_F(x, y, z)` for `x, y, z >= 0`.

     Example: `Real.abs (carlsonRf (1.0, 1.0, 1.0) - 1.0) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s21bb`. *)
  val carlsonRf : real * real * real -> real

  (* `carlsonRd (x, y, z)` evaluates Carlson's symmetric elliptic integral of the second kind `R_D(x, y, z)` for `x, y >= 0` and `z > 0`.

     Example: `Real.abs (carlsonRd (1.0, 1.0, 1.0) - 1.0) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s21bc`. *)
  val carlsonRd : real * real * real -> real

  (* `carlsonRj (x, y, z, p)` evaluates Carlson's symmetric elliptic integral of the third kind `R_J(x, y, z, p)` for `x, y, z >= 0` and `p <> 0`.

     Example: `Real.abs (carlsonRj (1.0, 1.0, 1.0, 1.0) - 1.0) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s21bd`. *)
  val carlsonRj : real * real * real * real -> real

  (* `ellipK m` evaluates the complete elliptic integral of the first kind `K(m)` for parameter `m < 1`.

     Example: `Real.abs (ellipK 0.0 - 0.5 * Math.pi) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s21bh`. *)
  val ellipK : real -> real

  (* `ellipE m` evaluates the complete elliptic integral of the second kind `E(m)` for parameter `m <= 1`.

     Example: `Real.abs (ellipE 0.0 - 0.5 * Math.pi) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s21bj`. *)
  val ellipE : real -> real

  (* `ellipF (phi, m)` evaluates the incomplete elliptic integral of the first kind `F(phi, m)` for amplitude `phi` and parameter `m`.

     Example: `Real.abs (ellipF (0.5 * Math.pi, 0.5) - ellipK 0.5) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s21be`. *)
  val ellipF : real * real -> real

  (* `ellipEInc (phi, m)` evaluates the incomplete elliptic integral of the second kind `E(phi, m)` for amplitude `phi` and parameter `m`.

     Example: `Real.abs (ellipEInc (0.5 * Math.pi, 0.5) - ellipE 0.5) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s21bf`. *)
  val ellipEInc : real * real -> real

  (* `ellipPi (n, phi, m)` evaluates the incomplete elliptic integral of the third kind `Pi(n; phi, m)` with denominator `(1 - n * sin^2 t)`.

     Example: `Real.abs (ellipPi (0.0, 0.7, 0.3) - ellipF (0.7, 0.3)) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s21bg`. *)
  val ellipPi : real * real * real -> real

  (* `jacobiEllip (u, m)` evaluates the Jacobian elliptic functions `sn`, `cn`, `dn`, and amplitude `ph = am(u, m)` via descending Landen AGM.

     Example: `let val r = jacobiEllip (0.5, 0.3) in Real.abs (#sn r * #sn r + #cn r * #cn r - 1.0) < 1.0e~14 end`

     Equivalents: NAG Mark 31.1 `s21ca`; SciPy `special.ellipj`. *)
  val jacobiEllip : real * real -> {sn : real, cn : real, dn : real, ph : real}

  (* ---- Hypergeometric, Mathieu, orthogonal polynomials, spherical harmonics, zeta, and dilogarithm (`S22`) ---- *)

  (* `hyp1f1 (a, b, x)` evaluates Kummer's confluent hypergeometric function `1F1(a; b; x)` for real parameters.

     Example: `Real.abs (hyp1f1 (1.0, 1.0, 2.0) - Math.exp 2.0) < 1.0e~13`

     Equivalents: NAG Mark 31.1 `s22ba`. *)
  val hyp1f1 : real * real * real -> real

  (* `hypU (a, b, x)` evaluates Tricomi's confluent hypergeometric function `U(a, b, x)` for `x > 0`.

     Example: `Real.abs (hypU (1.0, 1.0, 1.0) - Math.exp 1.0 * expIntE1 1.0) < 1.0e~13`

     Equivalents: NAG Mark 31.1 `s22bb`. *)
  val hypU : real * real * real -> real

  (* `hyp2f1 (a, b, c, x)` evaluates Gauss's hypergeometric function `2F1(a, b; c; x)` for real arguments.

     Example: `Real.abs (hyp2f1 (1.0, 1.0, 2.0, 0.5) - 2.0 * Math.ln 2.0) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s22be`. *)
  val hyp2f1 : real * real * real * real -> real

  (* `cHyp2f1 (a, b, c, z)` evaluates the complex Gauss hypergeometric function `2F1(a, b; c; z)` with full analytic continuation on `C \ [1, inf)`.

     Equivalents: NAG Mark 31.1 `s22be`; SciPy `special.hyp2f1`. *)
  val cHyp2f1 : Complex.t * Complex.t * Complex.t * Complex.t -> Complex.t

  (* `mathieuA (r, q)` evaluates the Mathieu characteristic value `a_r(q)` for even periodic Mathieu functions (`r >= 0`).

     Example: `Real.abs (mathieuA (0, 0.0)) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s22za`; SciPy `special.mathieu_a`. *)
  val mathieuA : int * real -> real

  (* `mathieuB (r, q)` evaluates the Mathieu characteristic value `b_r(q)` for odd periodic Mathieu functions (`r >= 1`).

     Example: `Real.abs (mathieuB (1, 0.0) - 1.0) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s22za`; SciPy `special.mathieu_b`. *)
  val mathieuB : int * real -> real

  (* `mathieuCe (r, q, x)` evaluates the even periodic Mathieu function `ce_r(x, q)` in radians (`r >= 0`).

     Example: `Real.abs (mathieuCe (0, 0.0, 0.5) - Math.sqrt 0.5) < 1.0e~14` *)
  val mathieuCe : int * real * real -> real

  (* `mathieuSe (r, q, x)` evaluates the odd periodic Mathieu function `se_r(x, q)` in radians (`r >= 1`).

     Example: `Real.abs (mathieuSe (1, 0.0, 0.5) - Math.sin 0.5) < 1.0e~14` *)
  val mathieuSe : int * real * real -> real

  (* `mathieuMc (kind, r, q, x)` evaluates the even radial Mathieu function `Mc_r^(kind)(x, q)` for `kind in {1, 2}`, `r >= 0`, and `q > 0`.

     Equivalents: SciPy `special.mathieu_modcem1`, `special.mathieu_modcem2`. *)
  val mathieuMc : int * int * real * real -> real

  (* `mathieuMs (kind, r, q, x)` evaluates the odd radial Mathieu function `Ms_r^(kind)(x, q)` for `kind in {1, 2}`, `r >= 1`, and `q > 0`.

     Equivalents: SciPy `special.mathieu_modsem1`, `special.mathieu_modsem2`. *)
  val mathieuMs : int * int * real * real -> real

  (* `chebyshevT (n, x)` evaluates the Chebyshev polynomial of the first kind `T_n(x)` for `n >= 0`.

     Example: `Real.abs (chebyshevT (3, 0.5) + 1.0) < 1.0e~14` *)
  val chebyshevT : int * real -> real

  (* `chebyshevU (n, x)` evaluates the Chebyshev polynomial of the second kind `U_n(x)` for `n >= 0`.

     Example: `Real.abs (chebyshevU (2, 0.5)) < 1.0e~14` *)
  val chebyshevU : int * real -> real

  (* `legendreP (n, x)` evaluates the Legendre polynomial `P_n(x)` for `n >= 0`.

     Example: `Real.abs (legendreP (2, 0.5) + 0.125) < 1.0e~14`

     Equivalents: NAG Mark 31.1 `s22aa`. *)
  val legendreP : int * real -> real

  (* `assocLegendreP (l, m, x)` evaluates the associated Legendre function `P_l^m(x)` with Condon-Shortley phase `(~1)^m` for `l >= 0` and `x in [~1, 1]`.

     Example: `Real.abs (assocLegendreP (2, 1, 0.0)) < 1.0e~15`

     Equivalents: NAG Mark 31.1 `s22aa`. *)
  val assocLegendreP : int * int * real -> real

  (* `sphericalHarmonic (l, m, theta, phi)` evaluates the complex spherical harmonic `Y_l^m(theta, phi)` with Condon-Shortley phase via normalized recurrence.

     `theta` is the polar angle (colatitude) and `phi` is the azimuthal angle (longitude).

     Example: `Complex.abs (Complex.sub (sphericalHarmonic (0, 0, 0.5, 0.5), Complex.fromReal (0.5 / Math.sqrt Math.pi))) < 1.0e~14` *)
  val sphericalHarmonic : int * int * real * real -> Complex.t

  (* `hermiteH (n, x)` evaluates the physicist's Hermite polynomial `H_n(x)` for `n >= 0`.

     Example: `Real.abs (hermiteH (3, 1.0) + 4.0) < 1.0e~14` *)
  val hermiteH : int * real -> real

  (* `laguerreL (n, alpha, x)` evaluates the generalized Laguerre polynomial `L_n^(alpha)(x)` for `n >= 0`.

     Example: `Real.abs (laguerreL (2, 0.0, 1.0) + 0.5) < 1.0e~14` *)
  val laguerreL : int * real * real -> real

  (* `jacobiP (n, alpha, beta, x)` evaluates the Jacobi polynomial `P_n^(alpha, beta)(x)` for `n >= 0`.

     Example: `Real.abs (jacobiP (2, 0.0, 0.0, 0.5) - legendreP (2, 0.5)) < 1.0e~14` *)
  val jacobiP : int * real * real * real -> real

  (* `riemannZeta x` evaluates the real Riemann zeta function `zeta(x)` across the real line (`posInf` at `x = 1.0`).

     Example: `Real.abs (riemannZeta 2.0 - Math.pi * Math.pi / 6.0) < 1.0e~14` *)
  val riemannZeta : real -> real

  (* `hurwitzZeta (s, a)` evaluates the real Hurwitz zeta function `zeta(s, a)` for `s <> 1` and `a > 0`.

     Example: `Real.abs (hurwitzZeta (2.0, 1.0) - Math.pi * Math.pi / 6.0) < 1.0e~13` *)
  val hurwitzZeta : real * real -> real

  (* `dilog x` evaluates the real dilogarithm `Li_2(x) = ~integral_0^x (ln(1 - t) / t) dt` for `x <= 1`.

     Example: `Real.abs (dilog 1.0 - Math.pi * Math.pi / 6.0) < 1.0e~14` *)
  val dilog : real -> real

  (* ---- Elementary trigonometric, root, and log-exp helpers (`S01`-`S11`) ---- *)

  (* `cbrt x` evaluates the real cube root `x^(1/3)` preserving sign across normal and subnormal exponents.

     Example: `Real.abs (cbrt ~27.0 + 3.0) < 1.0e~15` *)
  val cbrt : real -> real

  (* `sinPi x` evaluates `sin(pi * x)` accurately, returning exact `0.0` at integers and `~1.0`/`1.0` at half-integers.

     Example: `Real.== (sinPi 1.0, 0.0) andalso Real.== (sinPi 0.5, 1.0)` *)
  val sinPi : real -> real

  (* `cosPi x` evaluates `cos(pi * x)` accurately, returning exact `0.0` at half-integers and `~1.0`/`1.0` at integers.

     Example: `Real.== (cosPi 0.5, 0.0) andalso Real.== (cosPi 1.0, ~1.0)` *)
  val cosPi : real -> real

  (* `sinc x` evaluates the unnormalized cardinal sine `sin(x) / x` with `sinc 0.0 = 1.0`.

     Example: `Real.== (sinc 0.0, 1.0) andalso Real.abs (sinc (Math.pi * 0.5) - 2.0 / Math.pi) < 1.0e~15` *)
  val sinc : real -> real

  (* `sincPi x` evaluates the normalized cardinal sine `sin(pi * x) / (pi * x)` with `sincPi 0.0 = 1.0`.

     Example: `Real.== (sincPi 0.0, 1.0) andalso Real.abs (sincPi 0.5 - 2.0 / Math.pi) < 1.0e~15` *)
  val sincPi : real -> real

  (* `expm1 x` evaluates `exp(x) - 1` accurately without cancellation near `0.0`.

     Example: `Real.abs (expm1 1.0e~12 - 1.0e~12) <= 1.0e~24` *)
  val expm1 : real -> real

  (* `log1p x` evaluates `ln(1 + x)` accurately without cancellation near `0.0`.

     Example: `Real.abs (log1p 1.0e~12 - 1.0e~12) <= 1.0e~24`

     Equivalents: NAG Mark 31.1 `s01ba`. *)
  val log1p : real -> real

  (* `log1mexp x` evaluates `ln(1 - exp(~x))` accurately for `x >= 0` (`nan` for `x < 0`).

     Example: `Real.abs (log1mexp (Math.ln 2.0) - Math.ln 0.5) < 1.0e~15` *)
  val log1mexp : real -> real

  (* `log1pexp x` evaluates `ln(1 + exp x)` without overflow or underflow across the real line.

     Example: `Real.abs (log1pexp 50.0 - 50.0) < 1.0e~15` *)
  val log1pexp : real -> real

  (* `logit p` evaluates `ln(p / (1 - p))` on `[0, 1]`, returning `negInf` at `0.0`, `posInf` at `1.0`, and `nan` outside `[0, 1]`.

     Example: `Real.== (logit 0.5, 0.0)` *)
  val logit : real -> real

  (* `expit x` evaluates the logistic sigmoid `1 / (1 + exp(~x))` without overflow for large `|x|`.

     Example: `Real.== (expit 0.0, 0.5)` *)
  val expit : real -> real

  (* `hypot (x, y)` evaluates `sqrt(x^2 + y^2)` without spurious intermediate overflow or underflow.

     Example: `Real.abs (hypot (3.0e200, 4.0e200) - 5.0e200) < 1.0e186` *)
  val hypot : real * real -> real
end
