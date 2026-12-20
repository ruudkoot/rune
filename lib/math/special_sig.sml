(* Special mathematical functions: error functions, gamma/beta families,
   regularized incomplete gamma and beta, Bessel J, and sinc.

   Area: Mathematics, time, and finance *)
signature SPECIAL =
sig
  (* `erf x` evaluates the Gauss error function `(2 / sqrt pi) * integral_0^x exp(-t^2) dt` via Cody's rational Chebyshev approximations.

     Example: `Real.abs (erf 1.0 - 0.8427007929497149) < 1.0e~14` *)
  val erf : real -> real

  (* `erfc x` evaluates the complementary error function `1 - erf x` accurately in the tails via Cody's rational Chebyshev approximations.

     Example: `Real.abs (erfc 0.0 - 1.0) < 1.0e~15` *)
  val erfc : real -> real

  (* `erfinv y` evaluates the inverse error function on `(-1, 1)` via Wichura AS 241 rational initialization and Halley refinement.

     Example: `Real.abs (erf (erfinv 0.5) - 0.5) < 1.0e~14` *)
  val erfinv : real -> real

  (* `gamma x` evaluates the real Euler Gamma function via the Lanczos approximation (`g = 7`, `N = 9`) and Euler reflection.

     Example: `Real.abs (gamma 0.5 - Math.sqrt Math.pi) < 1.0e~14` *)
  val gamma : real -> real

  (* `lgamma x` evaluates `ln |Gamma(x)|` accurately without overflow for large arguments. *)
  val lgamma : real -> real

  (* `digamma x` evaluates the logarithmic derivative `psi(x) = Gamma'(x) / Gamma(x)`. *)
  val digamma : real -> real

  (* `beta (a, b)` evaluates the Euler Beta function `Gamma(a) * Gamma(b) / Gamma(a + b)` for positive `a` and `b`. *)
  val beta : real * real -> real

  (* `lbeta (a, b)` evaluates `ln B(a, b)` for positive `a` and `b` using Stirling remainder cancellation for large arguments. *)
  val lbeta : real * real -> real

  (* `regGammaP (a, x)` evaluates the regularized lower incomplete gamma function `P(a, x) = gamma(a, x) / Gamma(a)` for `a > 0` and `x >= 0`.

     Example: `Real.abs (regGammaP (1.0, 1.0) - (1.0 - Math.exp ~1.0)) < 1.0e~14` *)
  val regGammaP : real * real -> real

  (* `regGammaQ (a, x)` evaluates the regularized upper incomplete gamma function `Q(a, x) = 1 - P(a, x)` for `a > 0` and `x >= 0`. *)
  val regGammaQ : real * real -> real

  (* `regBetaI (a, b, x)` evaluates the regularized incomplete beta function `I_x(a, b)` for `a > 0`, `b > 0`, and `x in [0, 1]`.

     Example: `Real.abs (regBetaI (2.0, 3.0, 0.5) - 0.6875) < 1.0e~14` *)
  val regBetaI : real * real * real -> real

  (* `besselJ0 x` evaluates the Bessel function of the first kind of order zero `J_0(x)`.

     Example: `Real.abs (besselJ0 0.0 - 1.0) < 1.0e~15` *)
  val besselJ0 : real -> real

  (* `besselJ1 x` evaluates the Bessel function of the first kind of order one `J_1(x)`. *)
  val besselJ1 : real -> real

  (* `besselJn (n, x)` evaluates the Bessel function of the first kind of integer order `n`, `J_n(x)`. *)
  val besselJn : int * real -> real

  (* `besselI0 x` evaluates the modified Bessel function of the first kind of order zero `I_0(x)`.

     Example: `Real.abs (besselI0 0.0 - 1.0) < 1.0e~15 andalso Real.abs (besselI0 1.0 - 1.2660658777520084) < 1.0e~14` *)
  val besselI0 : real -> real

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

     Example: `Real.abs (log1p 1.0e~12 - 1.0e~12) <= 1.0e~24` *)
  val log1p : real -> real

  (* `hypot (x, y)` evaluates `sqrt(x^2 + y^2)` without spurious intermediate overflow or underflow.

     Example: `Real.abs (hypot (3.0e200, 4.0e200) - 5.0e200) < 1.0e186` *)
  val hypot : real * real -> real
end
