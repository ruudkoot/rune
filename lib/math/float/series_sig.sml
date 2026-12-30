(* Series convergence acceleration, Chebyshev summation, and inverse Laplace transforms.

   Provides Wynn's epsilon-algorithm, Levin `u`/`t`/`d` convergence
   acceleration, van Wijngaarden Euler summation for alternating series,
   Clenshaw Chebyshev series evaluation, and numerical inverse Laplace
   transforms via Fixed Talbot contour, de Hoog-Knight-Stokes Crump
   quotient-difference, and Weeks Laguerre-FFT expansion.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `C06` (`c06ba`, `c06da`, `c06la`, `c06lb`);
   `mpmath.invertlaplace`; GSL `gsl_sum_levin_u`. *)
signature SERIES =
sig
  (* ---- Result types ---- *)

  (* Result returned by sequence and series convergence accelerators. *)
  type accel_result = {
    value : real,
    absError : real,
    termsUsed : int,
    converged : bool
  }

  (* Result returned by numerical inverse Laplace transform routines. *)
  type laplace_result = {
    value : real,
    absError : real,
    evaluations : int,
    converged : bool
  }

  (* ---- Sequence and series convergence acceleration (`C06BA`) ---- *)

  (* `wynnEpsilon partialSums` accelerates convergence of a sequence of partial sums using Wynn's epsilon-table algorithm.

     Detects stagnation or divergence cleanly without overflow or memory blowup.

     Raises: `MathError.Error` with `MathError.Domain` if `partialSums` is empty or contains non-finite values.

     Equivalents: QUADPACK `dqelg`; Wynn (1956) epsilon algorithm. *)
  val wynnEpsilon : RealVector.vector -> accel_result

  (* `levinU terms` accelerates the series `sum_k terms[k]` using Levin's `u`-transform with remainder estimate `omega_k = (k + 1) * terms[k]`.

     Suited to slowly convergent monotone, logarithmic, and power-law series.

     Raises: `MathError.Error` with `MathError.Domain` if `terms` is empty or contains non-finite values.

     Equivalents: NAG `c06ba` (`nag_sum_levin_u`); GSL `gsl_sum_levin_u_accel`; ACM TOMS 602. *)
  val levinU : RealVector.vector -> accel_result

  (* `levinT terms` accelerates the series `sum_k terms[k]` using Levin's `t`-transform with remainder estimate `omega_k = terms[k]`.

     Suited to alternating and linearly convergent geometric series.

     Raises: `MathError.Error` with `MathError.Domain` if `terms` is empty or contains non-finite values.

     Equivalents: Levin (1973) `t`-transform. *)
  val levinT : RealVector.vector -> accel_result

  (* `levinD terms` accelerates the series `sum_k terms[k]` using Levin's `d`-transform with shifted remainder estimate `omega_k = terms[k + 1]`.

     Raises: `MathError.Error` with `MathError.Domain` if `terms` is empty or contains non-finite values.

     Equivalents: Levin (1973) `d`-transform. *)
  val levinD : RealVector.vector -> accel_result

  (* `eulerAlt terms` sums an alternating series `sum_k terms[k]` via van Wijngaarden's progressive Euler transformation.

     Raises: `MathError.Error` with `MathError.Domain` if `terms` is empty or contains non-finite values.

     Equivalents: Numerical Recipes `eulsum` (van Wijngaarden Euler alternating series transform). *)
  val eulerAlt : RealVector.vector -> accel_result

  (* ---- Chebyshev series summation (`C06DA`) ---- *)

  (* `chebEvalUnit (coeffs, t)` evaluates `sum_{k=0}^{n-1} coeffs[k] * T_k(t)` on `[-1, 1]` via Clenshaw's recurrence.

     Raises: `MathError.Error` with `MathError.Domain` if `t` or any coefficient is non-finite.

     Equivalents: NAG `c06da` (`nag_sum_chebyshev`); NumPy `numpy.polynomial.chebyshev.chebval`. *)
  val chebEvalUnit : RealVector.vector * real -> real

  (* `chebEval spec` maps `x` linearly from `[a, b]` to `[-1, 1]` and evaluates `sum_{k=0}^{n-1} coeffs[k] * T_k(t)` via Clenshaw's recurrence.

     Raises: `MathError.Error` with `MathError.Domain` if `a >= b`, or `a`, `b`, `x`, or any coefficient is non-finite.

     Equivalents: NAG `c06da` (`nag_sum_chebyshev`). *)
  val chebEval : {
    coeffs : RealVector.vector,
    a : real,
    b : real,
    x : real
  } -> real

  (* ---- Numerical inverse Laplace transform (`C06LA`, `C06LB`) ---- *)

  (* `inverseLaplaceTalbot spec` approximates `L^-1{f}(t)` for `t > 0` via the Abate-Valko Fixed Talbot contour with `m` quadrature nodes.

     Set `shift` to a real abscissa exceeding all real parts of singularities of `f` (use `0.0` when all poles lie in `Re(s) <= 0`).

     Raises: `MathError.Error` with `MathError.Domain` if `t <= 0.0`, `m < 4`, `shift` is non-finite, or `f` returns non-finite values.

     Equivalents: Abate-Valko (2004) Fixed Talbot; `mpmath.invertlaplace(method="talbot")`. *)
  val inverseLaplaceTalbot : {
    f : Complex.t -> Complex.t,
    t : real,
    shift : real,
    m : int
  } -> laplace_result

  (* `inverseLaplaceCrump spec` approximates `L^-1{f}(t)` for `t > 0` via the de Hoog-Knight-Stokes quotient-difference Fourier acceleration method.

     Parameter `alpha` is an abscissa of convergence strictly to the right of all singularities of `f`, and `maxTerms` sets the half-series length `M`.

     Raises: `MathError.Error` with `MathError.Domain` if `t <= 0.0`, `tol <= 0.0`, `maxTerms < 4`, `alpha` is non-finite, or `f` returns non-finite values.

     Equivalents: NAG `c06la` (`nag_inv_laplace_crump`); de Hoog-Knight-Stokes (1982); `mpmath.invertlaplace(method="dehoog")`. *)
  val inverseLaplaceCrump : {
    f : Complex.t -> Complex.t,
    t : real,
    alpha : real,
    tol : real,
    maxTerms : int
  } -> laplace_result

  (* `inverseLaplaceWeeks spec` approximates `L^-1{f}(t)` for `t > 0` via Weeks' Laguerre-series FFT expansion with `n` terms.

     Optional `sigma` (abscissa) and `b` (positive Laguerre scale) are chosen automatically when `NONE`.

     Raises: `MathError.Error` with `MathError.Domain` if `t <= 0.0`, `n < 4`, supplied `b <= 0.0`, parameters are non-finite, or `f` returns non-finite values.

     Equivalents: NAG `c06lb` (`nag_inv_laplace_weeks`); ACM TOMS Algorithm 662; Weideman (1999). *)
  val inverseLaplaceWeeks : {
    f : Complex.t -> Complex.t,
    t : real,
    sigma : real option,
    b : real option,
    n : int
  } -> laplace_result
end
