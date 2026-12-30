(* NAG Mark 31.1 Chapter `C06` series acceleration and inverse Laplace facade.

   Shallow delegation over `Series` exposing canonical NAG `C06` series short
   names (`c06ba`, `c06da`, `c06la`, `c06lb`) and descriptive long-name aliases
   for Levin, Wynn, Euler, Chebyshev, Crump, Weeks, and Talbot routines.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `C06` (`c06ba`, `c06da`, `c06la`, `c06lb`);
   `Series`. *)
signature NAG_C06_SERIES =
sig
  (* ---- Re-exported result types ---- *)

  (* Convergence acceleration result (`Series.accel_result`). *)
  type accel_result = Series.accel_result

  (* Numerical inverse Laplace transform result (`Series.laplace_result`). *)
  type laplace_result = Series.laplace_result

  (* ---- Canonical NAG C06 series short names ---- *)

  (* `c06ba terms` accelerates `sum_k terms[k]` via Levin's u-transform.

     Raises: `MathError.Error` if `terms` is empty or contains non-finite values.

     Equivalents: NAG `c06ba` (`nag_sum_accelerate_levin`); `Series.levinU`. *)
  val c06ba : RealVector.vector -> accel_result

  (* `c06da spec` evaluates a Chebyshev series on `[a, b]` via Clenshaw's recurrence.

     Raises: `MathError.Error` if `a >= b` or inputs are non-finite.

     Equivalents: NAG `c06da` (`nag_sum_chebyshev`); `Series.chebEval`. *)
  val c06da : {
    coeffs : RealVector.vector,
    a : real,
    b : real,
    x : real
  } -> real

  (* `c06la spec` computes the inverse Laplace transform via Crump / de Hoog-Knight-Stokes qd acceleration.

     Raises: `MathError.Error` on invalid parameters or non-finite evaluations.

     Equivalents: NAG `c06la` (`nag_invlaplace_crump`); `Series.inverseLaplaceCrump`. *)
  val c06la : {
    f : Complex.t -> Complex.t,
    t : real,
    alpha : real,
    tol : real,
    maxTerms : int
  } -> laplace_result

  (* `c06lb spec` computes the inverse Laplace transform via Weeks' Laguerre-series FFT expansion.

     Raises: `MathError.Error` on invalid parameters or non-finite evaluations.

     Equivalents: NAG `c06lb` (`nag_invlaplace_weeks`); `Series.inverseLaplaceWeeks`. *)
  val c06lb : {
    f : Complex.t -> Complex.t,
    t : real,
    sigma : real option,
    b : real option,
    n : int
  } -> laplace_result

  (* ---- Descriptive long-name aliases ---- *)

  (* `nag_sum_accelerate_levin terms` accelerates a series via Levin's u-transform (`c06ba`).

     Raises: `MathError.Error` if `terms` is empty or contains non-finite values.

     Equivalents: NAG `c06ba`; `Series.levinU`. *)
  val nag_sum_accelerate_levin : RealVector.vector -> accel_result

  (* `nag_sum_accelerate_levin_t terms` accelerates a series via Levin's t-transform.

     Raises: `MathError.Error` if `terms` is empty or contains non-finite values.

     Equivalents: `Series.levinT`. *)
  val nag_sum_accelerate_levin_t : RealVector.vector -> accel_result

  (* `nag_sum_accelerate_levin_d terms` accelerates a series via Levin's d-transform.

     Raises: `MathError.Error` if `terms` is empty or contains non-finite values.

     Equivalents: `Series.levinD`. *)
  val nag_sum_accelerate_levin_d : RealVector.vector -> accel_result

  (* `nag_sum_wynn partialSums` accelerates a sequence of partial sums via Wynn's epsilon algorithm.

     Raises: `MathError.Error` if `partialSums` is empty or contains non-finite values.

     Equivalents: `Series.wynnEpsilon`. *)
  val nag_sum_wynn : RealVector.vector -> accel_result

  (* `nag_sum_euler_alt terms` sums an alternating series via van Wijngaarden's Euler transform.

     Raises: `MathError.Error` if `terms` is empty or contains non-finite values.

     Equivalents: `Series.eulerAlt`. *)
  val nag_sum_euler_alt : RealVector.vector -> accel_result

  (* `nag_sum_chebyshev spec` evaluates a Chebyshev series on `[a, b]` (`c06da`).

     Raises: `MathError.Error` if `a >= b` or inputs are non-finite.

     Equivalents: NAG `c06da`; `Series.chebEval`. *)
  val nag_sum_chebyshev : {
    coeffs : RealVector.vector,
    a : real,
    b : real,
    x : real
  } -> real

  (* `nag_sum_chebyshev_unit (coeffs, t)` evaluates a Chebyshev series on `[-1, 1]`.

     Raises: `MathError.Error` if `t` or any coefficient is non-finite.

     Equivalents: NAG `c06da`; `Series.chebEvalUnit`. *)
  val nag_sum_chebyshev_unit : RealVector.vector * real -> real

  (* `nag_invlaplace_crump spec` computes the inverse Laplace transform via Crump's method (`c06la`).

     Raises: `MathError.Error` on invalid parameters or non-finite evaluations.

     Equivalents: NAG `c06la`; `Series.inverseLaplaceCrump`. *)
  val nag_invlaplace_crump : {
    f : Complex.t -> Complex.t,
    t : real,
    alpha : real,
    tol : real,
    maxTerms : int
  } -> laplace_result

  (* `nag_invlaplace_weeks spec` computes the inverse Laplace transform via Weeks' method (`c06lb`).

     Raises: `MathError.Error` on invalid parameters or non-finite evaluations.

     Equivalents: NAG `c06lb`; `Series.inverseLaplaceWeeks`. *)
  val nag_invlaplace_weeks : {
    f : Complex.t -> Complex.t,
    t : real,
    sigma : real option,
    b : real option,
    n : int
  } -> laplace_result

  (* `nag_invlaplace_talbot spec` computes the inverse Laplace transform via the Fixed Talbot contour.

     Raises: `MathError.Error` on invalid parameters or non-finite evaluations.

     Equivalents: `Series.inverseLaplaceTalbot`. *)
  val nag_invlaplace_talbot : {
    f : Complex.t -> Complex.t,
    t : real,
    shift : real,
    m : int
  } -> laplace_result
end
