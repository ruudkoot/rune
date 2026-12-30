(* NAG Mark 31.1 Chapter `C02` polynomial zeros compatibility facade.

   Shallow delegation over `PolyRoots` exposing canonical NAG `C02` short
   names (`c02af`, `c02ag`, `c02aj`, `c02ak`, `c02al`) and descriptive
   long-name aliases.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `C02` (`c02af`, `c02ag`, `c02aj`, `c02ak`,
   `c02al`); `PolyRoots`. *)
signature NAG_C02 =
sig
  (* ---- Re-exported domain types ---- *)

  (* Complex number in rectangular Cartesian form (`Complex.t`). *)
  type complex = Complex.t

  (* Configuration for iterative polynomial root finding (`PolyRoots.poly_opts`). *)
  type poly_opts = PolyRoots.poly_opts

  (* Per-root residual and backward-error certificate (`PolyRoots.root_cert`). *)
  type root_cert = PolyRoots.root_cert

  (* Complete polynomial root-finding outcome (`PolyRoots.roots_result`). *)
  type roots_result = PolyRoots.roots_result

  (* Default iterative solver options (`PolyRoots.defaultPolyOpts`). *)
  val defaultPolyOpts : poly_opts

  (* ---- Canonical NAG C02 short names ---- *)

  (* `c02af coeffs` finds all complex zeros of a complex polynomial in descending powers.

     Raises: `MathError.Error` if `coeffs` is empty, identically zero, or non-finite.

     Equivalents: NAG `c02af` (`nag_zeros_poly_complex`); `PolyRoots.rootsComplex`. *)
  val c02af : complex vector -> complex vector

  (* `c02ag coeffs` finds all complex zeros of a real polynomial in descending powers.

     Raises: `MathError.Error` if `coeffs` is empty, identically zero, or non-finite.

     Equivalents: NAG `c02ag` (`nag_zeros_poly_real`); `PolyRoots.rootsReal`. *)
  val c02ag : RealVector.vector -> complex vector

  (* `c02aj (a, b, c)` solves real quadratic `a * z^2 + b * z + c = 0` safely.

     Raises: `MathError.Error` if `a = 0.0` or any coefficient is non-finite.

     Equivalents: NAG `c02aj` (`nag_zeros_quadratic_real`); `PolyRoots.solveQuadratic`. *)
  val c02aj : real * real * real -> complex * complex

  (* `c02ak (a, b, c, d)` solves real cubic `a * z^3 + b * z^2 + c * z + d = 0`.

     Raises: `MathError.Error` if `a = 0.0` or any coefficient is non-finite.

     Equivalents: NAG `c02ak` (`nag_zeros_cubic_real`); `PolyRoots.solveCubic`. *)
  val c02ak : real * real * real * real -> complex * complex * complex

  (* `c02al (a, b, c, d, e)` solves real quartic `a * z^4 + ... + e = 0`.

     Raises: `MathError.Error` if `a = 0.0` or any coefficient is non-finite.

     Equivalents: NAG `c02al` (`nag_zeros_quartic_real`); `PolyRoots.solveQuartic`. *)
  val c02al : real * real * real * real * real -> complex * complex * complex * complex

  (* ---- Descriptive long-name aliases and certified variants ---- *)

  (* `nag_zeros_poly_complex coeffs` finds all zeros of a complex polynomial (`c02af`).

     Raises: `MathError.Error` if `coeffs` is empty, identically zero, or non-finite.

     Equivalents: NAG `c02af` (`nag_zeros_poly_complex`); `PolyRoots.rootsComplex`. *)
  val nag_zeros_poly_complex : complex vector -> complex vector

  (* `nag_zeros_poly_real coeffs` finds all zeros of a real polynomial (`c02ag`).

     Raises: `MathError.Error` if `coeffs` is empty, identically zero, or non-finite.

     Equivalents: NAG `c02ag` (`nag_zeros_poly_real`); `PolyRoots.rootsReal`. *)
  val nag_zeros_poly_real : RealVector.vector -> complex vector

  (* `nag_zeros_quadratic_real (a, b, c)` solves a real quadratic equation (`c02aj`).

     Raises: `MathError.Error` if `a = 0.0` or any coefficient is non-finite.

     Equivalents: NAG `c02aj` (`nag_zeros_quadratic_real`); `PolyRoots.solveQuadratic`. *)
  val nag_zeros_quadratic_real : real * real * real -> complex * complex

  (* `nag_zeros_cubic_real (a, b, c, d)` solves a real cubic equation (`c02ak`).

     Raises: `MathError.Error` if `a = 0.0` or any coefficient is non-finite.

     Equivalents: NAG `c02ak` (`nag_zeros_cubic_real`); `PolyRoots.solveCubic`. *)
  val nag_zeros_cubic_real : real * real * real * real -> complex * complex * complex

  (* `nag_zeros_quartic_real (a, b, c, d, e)` solves a real quartic equation (`c02al`).

     Raises: `MathError.Error` if `a = 0.0` or any coefficient is non-finite.

     Equivalents: NAG `c02al` (`nag_zeros_quartic_real`); `PolyRoots.solveQuartic`. *)
  val nag_zeros_quartic_real : real * real * real * real * real -> complex * complex * complex * complex

  (* `nag_zeros_poly_complex_with opts coeffs` returns complex polynomial zeros with backward-error certificates.

     Raises: `MathError.Error` on invalid options or empty/zero/non-finite `coeffs`.

     Equivalents: NAG `c02af`; `PolyRoots.rootsComplexWith`. *)
  val nag_zeros_poly_complex_with : poly_opts -> complex vector -> roots_result

  (* `nag_zeros_poly_real_with opts coeffs` returns real polynomial zeros with backward-error certificates.

     Raises: `MathError.Error` on invalid options or empty/zero/non-finite `coeffs`.

     Equivalents: NAG `c02ag`; `PolyRoots.rootsRealWith`. *)
  val nag_zeros_poly_real_with : poly_opts -> RealVector.vector -> roots_result

  (* `nag_poly_eval_real (coeffs, z)` evaluates a real polynomial at complex `z`.

     Raises: `MathError.Error` if `coeffs` is empty or inputs are non-finite.

     Equivalents: `PolyRoots.evalReal`. *)
  val nag_poly_eval_real : RealVector.vector * complex -> complex

  (* `nag_poly_eval_complex (coeffs, z)` evaluates a complex polynomial at `z`.

     Raises: `MathError.Error` if `coeffs` is empty or inputs are non-finite.

     Equivalents: `PolyRoots.evalComplex`. *)
  val nag_poly_eval_complex : complex vector * complex -> complex

  (* `nag_poly_backward_error_real (coeffs, z)` computes the relative backward error of `z` for a real polynomial.

     Raises: `MathError.Error` if `coeffs` is empty or inputs are non-finite.

     Equivalents: `PolyRoots.backwardErrorReal`. *)
  val nag_poly_backward_error_real : RealVector.vector * complex -> real

  (* `nag_poly_backward_error_complex (coeffs, z)` computes the relative backward error of `z` for a complex polynomial.

     Raises: `MathError.Error` if `coeffs` is empty or inputs are non-finite.

     Equivalents: `PolyRoots.backwardErrorComplex`. *)
  val nag_poly_backward_error_complex : complex vector * complex -> real
end
