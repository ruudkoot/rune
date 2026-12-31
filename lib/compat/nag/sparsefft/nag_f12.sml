(* NAG Mark 31.1 Chapter F12 compatibility facade.

   Implements: NAG_F12 *)
structure NagF12 :> NAG_F12 =
struct
  type eigsh_options = SparseEigen.eigsh_options
  type eigs_options = SparseEigen.eigs_options
  type svds_options = SparseEigen.svds_options
  type 'a eigsh_result = 'a SparseEigen.eigsh_result
  type 'a eigs_result = 'a SparseEigen.eigs_result
  type 'a svds_result = 'a SparseEigen.svds_result
  type arnoldi_options = SparseEigen.arnoldi_options
  type 'a arnoldi_state = 'a SparseEigen.arnoldi_state
  type 'a arnoldi_action = 'a SparseEigen.arnoldi_action
  type 'a arnoldi_response = 'a SparseEigen.arnoldi_response
  type feast_contour = SparseEigen.feast_contour
  type feast_options = SparseEigen.feast_options
  type 'a feast_hermitian_result = 'a SparseEigen.feast_hermitian_result
  type feast_general_result = SparseEigen.feast_general_result
  type feast_state = SparseEigen.feast_state
  type feast_action = SparseEigen.feast_action
  type feast_response = SparseEigen.feast_response
  type pep_options = SparseEigen.pep_options
  type pep_result = SparseEigen.pep_result

  val f12aa = SparseEigen.defaultEigshOptions
  val nag_sparse_sym_eig_opts = SparseEigen.defaultEigshOptions

  fun f12ab opts args = SparseEigen.eigsh opts args
  fun nag_sparse_sym_eig_solve opts args = SparseEigen.eigsh opts args

  fun f12ac opts dt = SparseEigen.arnoldiInit opts dt
  fun nag_sparse_sym_arnoldi_init opts dt = SparseEigen.arnoldiInit opts dt

  fun f12ad st resp = SparseEigen.arnoldiStep st resp
  fun nag_sparse_sym_arnoldi_step st resp = SparseEigen.arnoldiStep st resp

  val f12fa = SparseEigen.defaultEigsOptions
  val nag_sparse_gen_eig_opts = SparseEigen.defaultEigsOptions

  fun f12fb opts args = SparseEigen.eigs opts args
  fun nag_sparse_gen_eig_solve opts args = SparseEigen.eigs opts args

  fun f12fc opts dt = SparseEigen.arnoldiInit opts dt
  fun nag_sparse_gen_arnoldi_init opts dt = SparseEigen.arnoldiInit opts dt

  fun f12fd st resp = SparseEigen.arnoldiStep st resp
  fun nag_sparse_gen_arnoldi_step st resp = SparseEigen.arnoldiStep st resp

  fun f12fe opts a = SparseEigen.svds opts a
  fun nag_sparse_svd opts a = SparseEigen.svds opts a

  val f12ja = SparseEigen.defaultFeastOptions
  val nag_feast_default_opts = SparseEigen.defaultFeastOptions

  fun f12jb opts args = SparseEigen.feastHermitian opts args
  fun nag_feast_hermitian opts args = SparseEigen.feastHermitian opts args

  val f12jc = SparseEigen.feastInit
  val nag_feast_rev_init = SparseEigen.feastInit

  val f12jd = SparseEigen.feastStep
  val nag_feast_rev_step = SparseEigen.feastStep

  fun f12je opts args = SparseEigen.feastGenHermitian opts args
  fun nag_feast_gen_hermitian opts args = SparseEigen.feastGenHermitian opts args

  fun f12jf opts args = SparseEigen.feastGeneral opts args
  fun nag_feast_general opts args = SparseEigen.feastGeneral opts args

  fun f12jg opts args = SparseEigen.feastGenGeneral opts args
  fun nag_feast_gen_general opts args = SparseEigen.feastGenGeneral opts args

  fun f12ka opts args = SparseEigen.sparseQep opts args
  fun nag_sparse_qep opts args = SparseEigen.sparseQep opts args

  fun f12kb opts cs = SparseEigen.sparsePep opts cs
  fun nag_sparse_pep opts cs = SparseEigen.sparsePep opts cs
end
