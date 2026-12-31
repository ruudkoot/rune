(* NAG Mark 31.1 Chapter F01 compatibility facade.

   Implements: NAG_F01 *)
structure NagF01 :> NAG_F01 =
struct
  type uplo = Lapack.uplo
  type trans = Blas.trans
  type side = Blas.side
  type pack_kind = Lapack.pack_kind
  type 'a banded = 'a Blas.banded
  type 'a packed = 'a Blas.packed
  type 'a rfp = 'a Lapack.rfp

  fun f01ec a = Lapack.expm a
  fun nag_real_mat_exp a = Lapack.expm a
  fun f01fc a = Lapack.expm a
  fun nag_complex_mat_exp a = Lapack.expm a

  val f01ej = Lapack.logmReal
  val nag_real_mat_log = Lapack.logmReal
  val f01fj = Lapack.logm
  val nag_complex_mat_log = Lapack.logm

  val f01en = Lapack.sqrtmReal
  val nag_real_mat_sqrt = Lapack.sqrtmReal
  val f01fn = Lapack.sqrtm
  val nag_complex_mat_sqrt = Lapack.sqrtm

  fun f01em a = Lapack.sinm a
  fun nag_real_mat_sin a = Lapack.sinm a
  fun f01el a = Lapack.cosm a
  fun nag_real_mat_cos a = Lapack.cosm a
  fun f01ek a = Lapack.sinhm a
  fun nag_real_mat_sinh a = Lapack.sinhm a
  fun f01eh a = Lapack.coshm a
  fun nag_real_mat_cosh a = Lapack.coshm a

  val f01eq = Lapack.matrixRealPowerReal
  val nag_real_mat_pow = Lapack.matrixRealPowerReal
  val f01fq = Lapack.matrixRealPower
  val nag_complex_mat_pow = Lapack.matrixRealPower

  val f01ef = Lapack.funmReal
  val nag_real_mat_fun = Lapack.funmReal
  val f01ff = Lapack.funm
  val nag_complex_mat_fun = Lapack.funm

  val f01gb = Lapack.expmFrechet
  val nag_real_mat_exp_frechet = Lapack.expmFrechet
  val f01hb = Lapack.expmFrechetComplex
  val nag_complex_mat_exp_frechet = Lapack.expmFrechetComplex
  val f01jd = Lapack.logmFrechetReal
  val nag_real_mat_log_frechet = Lapack.logmFrechetReal
  val f01kd = Lapack.logmFrechet
  val nag_complex_mat_log_frechet = Lapack.logmFrechet
  val f01jf = Lapack.sqrtmFrechetReal
  val nag_real_mat_sqrt_frechet = Lapack.sqrtmFrechetReal
  val f01kf = Lapack.sqrtmFrechet
  val nag_complex_mat_sqrt_frechet = Lapack.sqrtmFrechet

  val f01ga = Lapack.expmCond
  val nag_real_mat_exp_cond = Lapack.expmCond
  val f01jc = Lapack.logmCond
  val nag_complex_mat_log_cond = Lapack.logmCond
  val f01je = Lapack.sqrtmCond
  val nag_complex_mat_sqrt_cond = Lapack.sqrtmCond

  fun f01fa opts a = Lapack.polar opts a
  fun nag_polar opts a = Lapack.polar opts a
  fun f01fb args = Lapack.sylvester args
  fun nag_sylvester args = Lapack.sylvester args
  fun f01ag args = Lapack.lyapunovContinuous args
  fun nag_lyapunov_continuous args = Lapack.lyapunovContinuous args
  fun f01ah args = Lapack.lyapunovDiscrete args
  fun nag_lyapunov_discrete args = Lapack.lyapunovDiscrete args
  val f01ab = Lapack.care
  val nag_care = Lapack.care
  val f01ac = Lapack.dare
  val nag_dare = Lapack.dare

  fun f01za opts a = Lapack.fullToPacked opts a
  fun nag_full_to_packed opts a = Lapack.fullToPacked opts a
  fun f01zb opts ap = Lapack.packedToFull opts ap
  fun nag_packed_to_full opts ap = Lapack.packedToFull opts ap
  fun f01zc opts a = Lapack.fullToBanded opts a
  fun nag_full_to_banded opts a = Lapack.fullToBanded opts a
  fun f01zd ab = Lapack.bandedToFull ab
  fun nag_banded_to_full ab = Lapack.bandedToFull ab
  fun f01ze opts a = Lapack.fullToRfp opts a
  fun nag_full_to_rfp opts a = Lapack.fullToRfp opts a
  fun f01zf opts rf = Lapack.rfpToFull opts rf
  fun nag_rfp_to_full opts rf = Lapack.rfpToFull opts rf
end
