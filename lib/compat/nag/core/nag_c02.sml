(* NAG Mark 31.1 Chapter C02 polynomial zeros compatibility facade.

   Implements: NAG_C02 *)
structure NagC02 :> NAG_C02 =
struct
  type complex = Complex.t
  type poly_opts = PolyRoots.poly_opts
  type root_cert = PolyRoots.root_cert
  type roots_result = PolyRoots.roots_result

  val defaultPolyOpts = PolyRoots.defaultPolyOpts

  val c02af = PolyRoots.rootsComplex
  val c02ag = PolyRoots.rootsReal
  val c02aj = PolyRoots.solveQuadratic
  val c02ak = PolyRoots.solveCubic
  val c02al = PolyRoots.solveQuartic

  val nag_zeros_poly_complex = PolyRoots.rootsComplex
  val nag_zeros_poly_real = PolyRoots.rootsReal
  val nag_zeros_quadratic_real = PolyRoots.solveQuadratic
  val nag_zeros_cubic_real = PolyRoots.solveCubic
  val nag_zeros_quartic_real = PolyRoots.solveQuartic

  val nag_zeros_poly_complex_with = PolyRoots.rootsComplexWith
  val nag_zeros_poly_real_with = PolyRoots.rootsRealWith
  val nag_poly_eval_real = PolyRoots.evalReal
  val nag_poly_eval_complex = PolyRoots.evalComplex
  val nag_poly_backward_error_real = PolyRoots.backwardErrorReal
  val nag_poly_backward_error_complex = PolyRoots.backwardErrorComplex
end
