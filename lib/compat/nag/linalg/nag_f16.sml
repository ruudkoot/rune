(* NAG Mark 31.1 Chapter F16 compatibility facade.

   Implements: NAG_F16 *)
structure NagF16 :> NAG_F16 =
struct
  type trans = Blas.trans
  type side = Blas.side
  type acc_prec = Blas.acc_prec
  type mat_norm_kind = Blas.mat_norm_kind

  val f16ea = Blas.dotEx
  val nag_ddot_ex = Blas.dotEx
  val f16ga = Blas.dotComplexEx
  val nag_zdot_ex = Blas.dotComplexEx
  val f16pa = Blas.gemvEx
  val nag_dgemv_ex = Blas.gemvEx
  val f16sa = Blas.gemvComplexEx
  val nag_zgemv_ex = Blas.gemvComplexEx

  fun f16ra k a = Blas.geNorm k a
  fun nag_ge_norm k a = Blas.geNorm k a
  fun f16qa args = Blas.geScale args
  fun nag_ge_scale args = Blas.geScale args
  fun f16da args = Blas.geScaleDiag args
  fun nag_ge_scale_diag args = Blas.geScaleDiag args

  val f16db = Blas.intSum
  val nag_int_sum = Blas.intSum
  val f16dc = Blas.intAsum
  val nag_int_asum = Blas.intAsum
  val f16dn = Blas.intMaxVal
  val nag_int_max_val = Blas.intMaxVal
  val f16dp = Blas.intMinVal
  val nag_int_min_val = Blas.intMinVal
  val f16dq = Blas.intIamax
  val nag_int_iamax = Blas.intIamax
  val f16dr = Blas.intDot
  val nag_int_dot = Blas.intDot
  val f16ds = Blas.intAxpy
  val nag_int_axpy = Blas.intAxpy
  val f16dt = Blas.intScal
  val nag_int_scal = Blas.intScal
end
