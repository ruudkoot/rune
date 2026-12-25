(* Arbitrary-precision numerical integration, sums, limits, derivatives,
   roots, FFT, and continued fractions on `RealBall.t` and `ComplexBall.t`.

   Functions that use heuristic acceleration without a formal truncation proof
   return `{value, rigor}` tagged `MathError.Heuristic` alongside certified
   routines tagged `MathError.Certified`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `intnum*`, `intcirc`, `sumalt`, `sumpos`, `sumnum*`,
   `sumeulerrat`, `suminf`, `prodeuler`, `prodeulerrat`, `prodinf`,
   `prodnumrat`, `limitnum`, `asympnum`, `asympnumraw`, `derivnum`, `solve`,
   `solvestep`, `contfracinit`, `contfraceval`, `laurentseries`, `fft`,
   `fftinv`, `contfrac`, `bestappr`; FLINT `acb_dft`. *)
signature BALL_ANALYSIS =
sig
  (* ---- Types ---- *)

  (* Numerical result tagged with explicit mathematical certification status. *)
  type 'a approx = {
    value : 'a,
    rigor : MathError.rigor
  }

  (* Integration endpoint with optional algebraic/exponential singularity behavior. *)
  datatype endpoint =
      Finite of RealBall.t
    | PosInf
    | NegInf
    | SingFinite of {point : RealBall.t, alpha : RealBall.t}   (* `(x - point)^alpha` endpoint behavior. *)
    | ExpDecay of {sign : int, rate : RealBall.t}              (* `exp(-rate * |x|)` decay at `+/- oo`. *)

  (* Precomputed double-exponential integration weights (`intnuminit`). *)
  type intnum_tab

  (* Precomputed Gauss-Legendre integration nodes and weights (`intnumgaussinit`). *)
  type gauss_tab

  (* Precomputed function-sampling table for numerical integration (`intfuncinit`). *)
  type intfunc_tab

  (* Precomputed Euler-Maclaurin / Abel-Plana / Lagrange / Monien summation table. *)
  type sumnum_tab

  (* Precomputed continued-fraction evaluation structure (`contfracinit`). *)
  type cf_tab

  (* ---- Numerical integration ---- *)

  (* `intNumInit prec (a, b, mOpt)` precomputes double-exponential quadrature weights for interval `[a, b]`.

     Equivalents: PARI/GP `intnuminit`. *)
  val intNumInit : int -> endpoint * endpoint * int option -> intnum_tab

  (* `intNum prec (f, a, b, tabOpt)` integrates `f` over `[a, b]` using double-exponential quadrature.

     Equivalents: PARI/GP `intnum`; mpmath `quad`. *)
  val intNum : int -> (int -> ComplexBall.t -> ComplexBall.t) * endpoint * endpoint * intnum_tab option -> ComplexBall.t approx

  (* `intNumGaussInit prec nOpt` precomputes `n`-point Gauss-Legendre nodes and weights on `[-1, 1]`.

     Equivalents: PARI/GP `intnumgaussinit`. *)
  val intNumGaussInit : int -> int option -> gauss_tab

  (* `intNumGauss prec (f, a, b, tabOpt)` integrates `f` over `[a, b]` via Gauss-Legendre quadrature.

     Equivalents: PARI/GP `intnumgauss`. *)
  val intNumGauss : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * ComplexBall.t * gauss_tab option -> ComplexBall.t approx

  (* `intCirc prec (f, center, radius, tabOpt)` computes the Cauchy contour integral `(1/(2*pi*i)) * oint f(z) dz` around `|z - center| = radius`.

     Equivalents: PARI/GP `intcirc`. *)
  val intCirc : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * RealBall.t * intnum_tab option -> ComplexBall.t approx

  (* `intNumOsc prec (f, a, phaseFunc)` integrates an oscillatory function on `[a, +oo)` via alternating zero-to-zero summation.

     Equivalents: PARI/GP `intnumosc`; mpmath `quadosc`. *)
  val intNumOsc : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * (int -> RealBall.t -> RealBall.t) -> RealBall.t approx

  (* `intNumRomb prec (f, a, b)` integrates `f` on `[a, b]` using Romberg extrapolation.

     Equivalents: PARI/GP `intnumromb`. *)
  val intNumRomb : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t approx

  (* `intFuncInit prec (f, a, b, tabOpt)` tabulates `f` at double-exponential abscissas for repeated parameterized integrals.

     Equivalents: PARI/GP `intfuncinit`. *)
  val intFuncInit : int -> (int -> ComplexBall.t -> ComplexBall.t) * endpoint * endpoint * intnum_tab option -> intfunc_tab

  (* ---- Infinite sums and products ---- *)

  (* `sumAlt prec (f, start)` accelerates an alternating series `sum_{k >= start} f(k)` via Cohen-Villegas-Zagier Chebyshev acceleration.

     Equivalents: PARI/GP `sumalt`; mpmath `nsum`. *)
  val sumAlt : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx

  (* `sumPos prec (f, start)` accelerates a positive series `sum_{k >= start} f(k)` via van Wijngaarden's condensation trick + `sumAlt`.

     Equivalents: PARI/GP `sumpos`. *)
  val sumPos : int -> (int -> IntInf.int -> RealBall.t) * IntInf.int -> RealBall.t approx

  (* `sumInf prec (f, start)` sums a rapidly convergent series until terms drop below working precision.

     Equivalents: PARI/GP `suminf`. *)
  val sumInf : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx

  (* `sumNumInit prec asympOpt` precomputes Euler-Maclaurin summation weights.

     Equivalents: PARI/GP `sumnuminit`. *)
  val sumNumInit : int -> RealBall.t option -> sumnum_tab

  (* `sumNum prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Euler-Maclaurin summation.

     Equivalents: PARI/GP `sumnum`. *)
  val sumNum : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx

  (* `sumNumApInit prec asympOpt` precomputes Abel-Plana summation weights.

     Equivalents: PARI/GP `sumnumapinit`. *)
  val sumNumApInit : int -> RealBall.t option -> sumnum_tab

  (* `sumNumAp prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Abel-Plana quadrature.

     Equivalents: PARI/GP `sumnumap`. *)
  val sumNumAp : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx

  (* `sumNumLagrangeInit prec asympOpt` precomputes Lagrange-interpolation summation weights.

     Equivalents: PARI/GP `sumnumlagrangeinit`. *)
  val sumNumLagrangeInit : int -> RealBall.t option -> sumnum_tab

  (* `sumNumLagrange prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Lagrange extrapolation.

     Equivalents: PARI/GP `sumnumlagrange`. *)
  val sumNumLagrange : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx

  (* `sumNumMonienInit prec asympOpt` precomputes Monien Gaussian-quadrature summation weights.

     Equivalents: PARI/GP `sumnummonieninit`. *)
  val sumNumMonienInit : int -> RealBall.t option -> sumnum_tab

  (* `sumNumMonien prec (f, start, tabOpt)` sums `sum_{k >= start} f(k)` via Monien summation.

     Equivalents: PARI/GP `sumnummonien`. *)
  val sumNumMonien : int -> (int -> ComplexBall.t -> ComplexBall.t) * IntInf.int * sumnum_tab option -> ComplexBall.t approx

  (* `sumNumRat prec (numCoeffs, denCoeffs, start)` computes the exact/high-precision sum `sum_{n >= start} P(n) / Q(n)` using digamma/polygamma.

     Equivalents: PARI/GP `sumnumrat`. *)
  val sumNumRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> ComplexBall.t

  (* `sumNumSidi prec (f, start)` accelerates `sum_{k >= start} f(k)` using Sidi's d-transformation.

     Equivalents: PARI/GP `sumnumsidi`. *)
  val sumNumSidi : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx

  (* `sumEulerRat prec (numCoeffs, denCoeffs, startPrime)` sums `sum_{p >= startPrime} P(p)/Q(p)` over primes via prime zeta `P(s)`.

     Equivalents: PARI/GP `sumeulerrat`. *)
  val sumEulerRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> RealBall.t

  (* `prodInf prec (f, start)` computes `prod_{k >= start} (1 + f(k))` until factors converge to working precision.

     Equivalents: PARI/GP `prodinf`. *)
  val prodInf : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int -> ComplexBall.t approx

  (* `prodEuler prec (f, startPrime, endPrime)` computes `prod_{p in [startPrime, endPrime]} f(p)` over primes.

     Equivalents: PARI/GP `prodeuler`. *)
  val prodEuler : int -> (int -> IntInf.int -> ComplexBall.t) * IntInf.int * IntInf.int -> ComplexBall.t

  (* `prodEulerRat prec (numCoeffs, denCoeffs, startPrime)` computes `prod_{p >= startPrime} P(p)/Q(p)` over all primes via zeta/Mobius expansion.

     Equivalents: PARI/GP `prodeulerrat`. *)
  val prodEulerRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> RealBall.t

  (* `prodNumRat prec (numCoeffs, denCoeffs, start)` computes `prod_{n >= start} P(n)/Q(n)` via Gamma ratios.

     Equivalents: PARI/GP `prodnumrat`. *)
  val prodNumRat : int -> Rational.t vector * Rational.t vector * IntInf.int -> ComplexBall.t

  (* ---- Limits, asymptotics, numerical derivatives, roots, and continued fractions ---- *)

  (* `limitNum prec (f, alphaOpt)` extrapolates `lim_{n -> oo} f(n)` using Zagier/Richardson acceleration.

     Equivalents: PARI/GP `limitnum`; mpmath `limit`. *)
  val limitNum : int -> (int -> IntInf.int -> ComplexBall.t) * RealBall.t option -> ComplexBall.t approx

  (* `asympNum prec (f, alphaOpt)` extracts rational leading asymptotic coefficients of `f(n)` as `n -> oo`.

     Equivalents: PARI/GP `asympnum`. *)
  val asympNum : int -> (int -> IntInf.int -> RealBall.t) * RealBall.t option -> Rational.t list approx

  (* `asympNumRaw prec (f, limitVal, alphaOpt)` extracts floating-point asymptotic expansion coefficients of `f(n)`.

     Equivalents: PARI/GP `asympnumraw`. *)
  val asympNumRaw : int -> (int -> IntInf.int -> ComplexBall.t) * ComplexBall.t * RealBall.t option -> ComplexBall.t list approx

  (* `derivNum prec (f, z, order)` computes the `order`-th numerical derivative `f^(order)(z)` via Cauchy contour or AD jets.

     Equivalents: PARI/GP `derivnum`; mpmath `diff`. *)
  val derivNum : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * int -> ComplexBall.t approx

  (* `solveReal prec (f, a, b)` finds a root of continuous real `f` on sign-changing bracket `[a, b]` by Brent/Dekker bisection.

     Equivalents: PARI/GP `solve`; mpmath `findroot`. *)
  val solveReal : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t -> RealBall.t approx

  (* `solveStep prec (f, a, b, step)` scans `[a, b]` by `step` for a sign change and refines the first root.

     Equivalents: PARI/GP `solvestep`. *)
  val solveStep : int -> (int -> RealBall.t -> RealBall.t) * RealBall.t * RealBall.t * RealBall.t -> RealBall.t option approx

  (* `contFracInit (terms, maxDepthOpt)` precomputes partial-quotient combinators for continued fraction evaluation.

     Equivalents: PARI/GP `contfracinit`. *)
  val contFracInit : RealBall.t vector * int option -> cf_tab

  (* `contFracEval prec (tab, z)` evaluates the continued fraction represented by `tab` at `z`.

     Equivalents: PARI/GP `contfraceval`. *)
  val contFracEval : int -> cf_tab * ComplexBall.t -> ComplexBall.t

  (* `laurentSeries prec (f, z0, order)` computes the Laurent expansion of meromorphic `f` around `z0` up to `order` terms.

     Equivalents: PARI/GP `laurentseries`. *)
  val laurentSeries : int -> (int -> ComplexBall.t -> ComplexBall.t) * ComplexBall.t * int -> {valuation : int, coeffs : ComplexBall.t vector} approx

  (* ---- Complex Fast Fourier Transform and ball continued fractions ---- *)

  (* `fft prec (rootsOf1, v)` computes the radix-2 discrete Fourier transform of power-of-two length vector `v`.

     Raises: `MathError.Error` with `Domain` if length is not a power of 2.

     Equivalents: PARI/GP `fft`; FLINT `acb_dft`. *)
  val fft : int -> ComplexBall.t vector * ComplexBall.t vector -> ComplexBall.t vector

  (* `fftInv prec (rootsOf1, v)` computes the inverse discrete Fourier transform of `v`.

     Equivalents: PARI/GP `fftinv`. *)
  val fftInv : int -> ComplexBall.t vector * ComplexBall.t vector -> ComplexBall.t vector

  (* `contFracBall (x, maxTerms)` extracts provably determined simple continued fraction quotients of `x`.

     Equivalents: PARI/GP `contfrac`. *)
  val contFracBall : RealBall.t * int -> IntInf.int list

  (* `bestAppr (x, maxDenom)` finds the best rational approximation `p/q` (`1 <= q <= maxDenom`) to `x`.

     Raises: `MathError.Error` with `Domain` if `maxDenom < 1` or `x` is non-finite.

     Equivalents: PARI/GP `bestappr`. *)
  val bestAppr : RealBall.t * IntInf.int -> Rational.t
end
