(* NAG Mark 31.1 Chapter `F03` determinants of general, SPD, and banded
   matrices compatibility facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F03` (`f03af`, `f03ba`, `f03ae`, `f03ag`,
   `f03ah`); `Lapack`. *)
signature NAG_F03 =
sig
  (* General banded matrix descriptor (`Blas.banded`). *)
  type 'a banded = 'a Blas.banded

  (* Symmetric/Hermitian banded matrix descriptor (`Blas.sym_banded`). *)
  type 'a sym_banded = 'a Blas.sym_banded

  (* `f03af a` computes the determinant of square matrix `a`.

     Equivalents: NAG `f03af` (`nag_real_gen_det`); `Lapack.det`. *)
  val f03af : 'a Tensor.t -> 'a Tensor.t

  (* `nag_real_gen_det a` computes the determinant of `a` (`f03af`). *)
  val nag_real_gen_det : 'a Tensor.t -> 'a Tensor.t

  (* `f03ba a` computes overflow-safe `{sign, logabsdet}` of `a`.

     Equivalents: NAG `f03ba` (`nag_real_gen_slogdet`); `Lapack.slogdet`. *)
  val f03ba : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}

  (* `nag_real_gen_slogdet a` computes `{sign, logabsdet}` of `a` (`f03ba`). *)
  val nag_real_gen_slogdet : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}

  (* `f03ae a` computes `ln(det(A))` of real SPD matrix `a` via Cholesky.

     Equivalents: NAG `f03ae` (`nag_real_posdef_logdet`); `Lapack.cholesky`. *)
  val f03ae : Tensor.f64 -> real

  (* `nag_real_posdef_logdet a` computes `ln(det(A))` of real SPD `a` (`f03ae`). *)
  val nag_real_posdef_logdet : Tensor.f64 -> real

  (* `f03ag ab` computes `{sign, logabsdet}` of square general banded matrix `ab`.

     Equivalents: NAG `f03ag` (`nag_real_banded_slogdet`); `Lapack.bandedSlogdet`. *)
  val f03ag : 'a banded -> {sign : 'a, logabsdet : real}

  (* `nag_real_banded_slogdet ab` computes `{sign, logabsdet}` of banded `ab` (`f03ag`). *)
  val nag_real_banded_slogdet : 'a banded -> {sign : 'a, logabsdet : real}

  (* `f03ah ab` computes `ln(det(A))` of SPD/HPD banded matrix `ab`.

     Equivalents: NAG `f03ah` (`nag_real_banded_posdef_logdet`); `Lapack.bandedSpdSlogdet`. *)
  val f03ah : 'a sym_banded -> real

  (* `nag_real_banded_posdef_logdet ab` computes `ln(det(A))` of SPD banded `ab` (`f03ah`). *)
  val nag_real_banded_posdef_logdet : 'a sym_banded -> real
end
