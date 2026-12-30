(* Real and complex polynomial zero finders and overflow-safe low-degree solvers.

   Implements overflow-safe closed forms for degrees 2 to 4 (Kahan discriminant
   guard and Descartes resolvent cubic) and Cauchy-scaled Aberth-Ehrlich /
   Laguerre simultaneous root finding with compensated Horner Newton polishing
   and backward error certificates. Coefficients are ordered in descending powers
   (`a_0 * z^n + a_1 * z^(n-1) + ... + a_n = 0`).

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `C02` (`c02af`, `c02ag`, `c02aj`, `c02ak`,
   `c02al`); NumPy `numpy.roots`; MPSolve Aberth-Ehrlich. *)
signature POLY_ROOTS =
sig
  (* ---- Options and result types ---- *)

  (* Configuration for iterative polynomial root finding (`rootsRealWith`, `rootsComplexWith`). *)
  type poly_opts = {
    maxIter : int,
    tol : real
  }

  (* Per-root residual and relative backward-error certificate. *)
  type root_cert = {
    root : Complex.t,
    residual : real,
    backwardError : real
  }

  (* Complete polynomial root-finding outcome including backward-error certificates. *)
  type roots_result = {
    roots : Complex.t vector,
    certificates : root_cert vector,
    maxBackwardError : real,
    iterations : int,
    converged : bool
  }

  (* Default iterative solver options (`maxIter = 500`, `tol = 1.0e~14`). *)
  val defaultPolyOpts : poly_opts

  (* ---- Overflow-safe low-degree solvers (`C02AJ`-`C02AL`) ---- *)

  (* `solveQuadratic (a, b, c)` solves `a * z^2 + b * z + c = 0` using power-of-two scaling and Kahan's compensated discriminant.

     Raises: `MathError.Error` with `MathError.Domain` if `a = 0.0` or any coefficient is non-finite.

     Equivalents: NAG `c02aj` (`nag_zeros_quad_real`). *)
  val solveQuadratic : real * real * real -> Complex.t * Complex.t

  (* `solveCubic (a, b, c, d)` solves `a * z^3 + b * z^2 + c * z + d = 0` via scaled Cardano/Viete formulas, deflation, and Newton polishing.

     Raises: `MathError.Error` with `MathError.Domain` if `a = 0.0` or any coefficient is non-finite.

     Equivalents: NAG `c02ak` (`nag_zeros_cubic_real`). *)
  val solveCubic : real * real * real * real -> Complex.t * Complex.t * Complex.t

  (* `solveQuartic (a, b, c, d, e)` solves `a * z^4 + b * z^3 + c * z^2 + d * z + e = 0` via Descartes' resolvent cubic and Newton polishing.

     Raises: `MathError.Error` with `MathError.Domain` if `a = 0.0` or any coefficient is non-finite.

     Equivalents: NAG `c02al` (`nag_zeros_quartic_real`). *)
  val solveQuartic : real * real * real * real * real -> Complex.t * Complex.t * Complex.t * Complex.t

  (* ---- General-degree polynomial root finders (`C02AF`, `C02AG`) ---- *)

  (* `rootsReal coeffs` finds all complex zeros of the real polynomial `sum_{k=0}^n coeffs[k] * z^(n-k)`.

     Leading zeros are stripped; constant nonzero polynomials yield an empty vector.

     Raises: `MathError.Error` with `MathError.Domain` if `coeffs` is empty, identically zero, or contains non-finite values.

     Equivalents: NAG `c02ag` (`nag_zeros_poly_real`); NumPy `numpy.roots`. *)
  val rootsReal : RealVector.vector -> Complex.t vector

  (* `rootsComplex coeffs` finds all complex zeros of the complex polynomial `sum_{k=0}^n coeffs[k] * z^(n-k)`.

     Leading zeros are stripped; constant nonzero polynomials yield an empty vector.

     Raises: `MathError.Error` with `MathError.Domain` if `coeffs` is empty, identically zero, or contains non-finite values.

     Equivalents: NAG `c02af` (`nag_zeros_poly_complex`); NumPy `numpy.roots`. *)
  val rootsComplex : Complex.t vector -> Complex.t vector

  (* `rootsRealWith opts coeffs` finds all zeros of a real polynomial and returns residual and backward-error certificates.

     Uses Cauchy/Newton-polygon radius initialization, Aberth-Ehrlich simultaneous iteration, Laguerre fallback, and compensated Horner Newton polishing.

     Raises: `MathError.Error` with `MathError.Domain` on invalid options, empty/zero polynomial, or non-finite coefficients.

     Equivalents: NAG `c02ag` (`nag_zeros_poly_real`). *)
  val rootsRealWith : poly_opts -> RealVector.vector -> roots_result

  (* `rootsComplexWith opts coeffs` finds all zeros of a complex polynomial and returns residual and backward-error certificates.

     Uses Cauchy/Newton-polygon radius initialization, Aberth-Ehrlich simultaneous iteration, Laguerre fallback, and compensated Horner Newton polishing.

     Raises: `MathError.Error` with `MathError.Domain` on invalid options, empty/zero polynomial, or non-finite coefficients.

     Equivalents: NAG `c02af` (`nag_zeros_poly_complex`). *)
  val rootsComplexWith : poly_opts -> Complex.t vector -> roots_result

  (* ---- Evaluation and backward-error certificates ---- *)

  (* `evalReal (coeffs, z)` evaluates the real polynomial `coeffs` (descending powers) at complex `z` via Horner's rule.

     Raises: `MathError.Error` with `MathError.Domain` if `coeffs` is empty or contains non-finite values, or if `z` is non-finite. *)
  val evalReal : RealVector.vector * Complex.t -> Complex.t

  (* `evalComplex (coeffs, z)` evaluates the complex polynomial `coeffs` (descending powers) at complex `z` via Horner's rule.

     Raises: `MathError.Error` with `MathError.Domain` if `coeffs` is empty or contains non-finite values, or if `z` is non-finite. *)
  val evalComplex : Complex.t vector * Complex.t -> Complex.t

  (* `backwardErrorReal (coeffs, z)` computes the relative backward error `|p(z)| / sum_k |coeffs[k]| * |z|^(n-k)`.

     Uses reversal scaling when `|z| > 1` so evaluation never overflows.

     Raises: `MathError.Error` with `MathError.Domain` if `coeffs` is empty or non-finite, or if `z` is non-finite. *)
  val backwardErrorReal : RealVector.vector * Complex.t -> real

  (* `backwardErrorComplex (coeffs, z)` computes the relative backward error `|p(z)| / sum_k |coeffs[k]| * |z|^(n-k)`.

     Uses reversal scaling when `|z| > 1` so evaluation never overflows.

     Raises: `MathError.Error` with `MathError.Domain` if `coeffs` is empty or non-finite, or if `z` is non-finite. *)
  val backwardErrorComplex : Complex.t vector * Complex.t -> real
end
