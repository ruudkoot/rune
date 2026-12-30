(* NAG Mark 31.1 Chapter F03 compatibility facade.

   Implements: NAG_F03 *)
structure NagF03 :> NAG_F03 =
struct
  type 'a banded = 'a Blas.banded
  type 'a sym_banded = 'a Blas.sym_banded

  fun f03af a = Lapack.det a
  fun nag_real_gen_det a = Lapack.det a
  fun f03ba a = Lapack.slogdet a
  fun nag_real_gen_slogdet a = Lapack.slogdet a

  fun f03ae (a : Tensor.f64) : real =
    let
      val l = Lapack.cholesky {uplo = Lapack.Lower} a
      val n = case Tensor.shape l of [r, _] => r | _ => 0
      fun lp (i, acc) = if i >= n then 2.0 * acc else lp (i + 1, acc + Math.ln (Tensor.get (l, [i, i])))
    in lp (0, 0.0) end
  val nag_real_posdef_logdet = f03ae

  fun f03ag ab = Lapack.bandedSlogdet ab
  fun nag_real_banded_slogdet ab = Lapack.bandedSlogdet ab
  fun f03ah ab = Lapack.bandedSpdSlogdet ab
  fun nag_real_banded_posdef_logdet ab = Lapack.bandedSpdSlogdet ab
end
