(* NAG Mark 31.1 Chapter C06 series acceleration and inverse Laplace facade.

   Implements: NAG_C06_SERIES *)
structure NagC06Series :> NAG_C06_SERIES =
struct
  type accel_result = Series.accel_result
  type laplace_result = Series.laplace_result

  val c06ba = Series.levinU
  val c06da = Series.chebEval
  val c06la = Series.inverseLaplaceCrump
  val c06lb = Series.inverseLaplaceWeeks

  val nag_sum_accelerate_levin = Series.levinU
  val nag_sum_accelerate_levin_t = Series.levinT
  val nag_sum_accelerate_levin_d = Series.levinD
  val nag_sum_wynn = Series.wynnEpsilon
  val nag_sum_euler_alt = Series.eulerAlt
  val nag_sum_chebyshev = Series.chebEval
  val nag_sum_chebyshev_unit = Series.chebEvalUnit
  val nag_invlaplace_crump = Series.inverseLaplaceCrump
  val nag_invlaplace_weeks = Series.inverseLaplaceWeeks
  val nag_invlaplace_talbot = Series.inverseLaplaceTalbot
end
