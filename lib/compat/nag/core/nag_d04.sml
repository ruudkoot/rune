(* NAG Mark 31.1 Chapter D04 numerical differentiation compatibility facade.

   Implements: NAG_D04 *)
structure NagD04 :> NAG_D04 =
struct
  type deriv_result = NumDiff.deriv_result
  type scalar_deriv = NumDiff.scalar_deriv
  type grad_result = NumDiff.grad_result
  type matrix_deriv = NumDiff.matrix_deriv

  val d04aa = NumDiff.derivHighOrder

  val nag_numdiff_1d_high_order = NumDiff.derivHighOrder
  val nag_numdiff_1d = NumDiff.deriv1d
  val nag_numdiff_grad = NumDiff.gradient
  val nag_numdiff_jacobian = NumDiff.jacobian
  val nag_numdiff_hessian = NumDiff.hessian
  val nag_numdiff_complex_step = NumDiff.complexStepDeriv
  val nag_numdiff_savgol_weights = NumDiff.savitzkyGolayWeights
  val nag_numdiff_savgol = NumDiff.savitzkyGolay
  val nag_numdiff_savgol_nonuniform = NumDiff.savitzkyGolayNonUniform
end
