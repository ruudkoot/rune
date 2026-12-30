(* NAG Mark 31.1 Chapter F02 compatibility facade.

   Implements: NAG_F02 *)
structure NagF02 :> NAG_F02 =
struct
  type uplo = Lapack.uplo
  type gen_eig_type = Lapack.gen_eig_type
  type svd_mode = Lapack.svd_mode
  type svd_algo = Lapack.svd_algo

  fun f02fa opts a = Lapack.eigh opts a
  fun nag_real_symm_all_eigenvalues opts a = Lapack.eigh opts a
  fun f02ha opts a = Lapack.eigh opts a
  fun nag_hermitian_all_eigenvalues opts a = Lapack.eigh opts a

  val f02ea = Lapack.eigBoth
  val nag_real_general_eigenvalues = Lapack.eigBoth
  val f02ga = Lapack.eigBothComplex
  val nag_complex_general_eigenvalues = Lapack.eigBothComplex

  val f02bj = Lapack.eigGen
  val nag_real_gen_eigenvalues = Lapack.eigGen
  val f02gj = Lapack.eigGenComplex
  val nag_complex_gen_eigenvalues = Lapack.eigGenComplex

  fun f02fd opts ab = Lapack.eighGen opts ab
  fun nag_real_symm_gen_eigenvalues opts ab = Lapack.eighGen opts ab
  fun f02we opts a = Lapack.svd opts a
  fun nag_real_svd opts a = Lapack.svd opts a
  fun f02xe opts a = Lapack.svd opts a
  fun nag_complex_svd opts a = Lapack.svd opts a

  val f02jc = Lapack.qep
  val nag_real_quad_eigenproblem = Lapack.qep
  val f02jd = Lapack.pep
  val nag_real_poly_eigenproblem = Lapack.pep
end
