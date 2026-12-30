(* NAG Mark 31.1 Chapter F07 compatibility facade.

   Implements: NAG_F07 *)
structure NagF07 :> NAG_F07 =
struct
  type uplo = Lapack.uplo
  type matrix_norm = Lapack.matrix_norm
  type 'a sym_banded = 'a Blas.sym_banded
  type 'a packed = 'a Blas.packed
  type 'a packed_ldlt = 'a Lapack.packed_ldlt
  type 'a expert_solve_result = 'a Lapack.expert_solve_result

  fun f07ad a = Lapack.lu a
  fun nag_dgetrf a = Lapack.lu a
  fun f07aa ab = Lapack.solve ab
  fun nag_dgesv ab = Lapack.solve ab
  fun f07ab opts ab = Lapack.gesvx opts ab
  fun nag_dgesvx opts ab = Lapack.gesvx opts ab
  fun f07ag opts a = Lapack.gecon opts a
  fun nag_dgecon opts a = Lapack.gecon opts a
  fun f07aq a = Lapack.geequ a
  fun nag_dgeequ a = Lapack.geequ a

  fun f07fd opts a = Lapack.cholesky opts a
  fun nag_dpotrf opts a = Lapack.cholesky opts a
  fun f07fe opts fb = Lapack.choleskySolve opts fb
  fun nag_dpotrs opts fb = Lapack.choleskySolve opts fb
  fun f07fj opts f = Lapack.choleskyInv opts f
  fun nag_dpotri opts f = Lapack.choleskyInv opts f
  fun f07fb opts ab = Lapack.posvx opts ab
  fun nag_dposvx opts ab = Lapack.posvx opts ab
  fun f07fg opts a = Lapack.pocon opts a
  fun nag_dpocon opts a = Lapack.pocon opts a
  fun f07fq a = Lapack.poequ a
  fun nag_dpoequ a = Lapack.poequ a

  fun f07gd ap = Lapack.pptrf ap
  fun nag_dpptrf ap = Lapack.pptrf ap
  fun f07ge fb = Lapack.pptrs fb
  fun nag_dpptrs fb = Lapack.pptrs fb
  fun f07hd ab = Lapack.pbtrf ab
  fun nag_dpbtrf ab = Lapack.pbtrf ab
  fun f07he fb = Lapack.pbtrs fb
  fun nag_dpbtrs fb = Lapack.pbtrs fb

  fun f07md opts a = Lapack.ldlt opts a
  fun nag_dsytrf opts a = Lapack.ldlt opts a
  fun f07mb opts ab = Lapack.sysvx opts ab
  fun nag_dsysvx opts ab = Lapack.sysvx opts ab
  fun f07pd ap = Lapack.sptrf ap
  fun nag_dsptrf ap = Lapack.sptrf ap
  fun f07pe fb = Lapack.sptrs fb
  fun nag_dsptrs fb = Lapack.sptrs fb
  fun f07qd ap = Lapack.hptrf ap
  fun nag_zhptrf ap = Lapack.hptrf ap
  fun f07qe fb = Lapack.hptrs fb
  fun nag_zhptrs fb = Lapack.hptrs fb

  fun f07te opts ab = Lapack.solveTriangular opts ab
  fun nag_dtrtrs opts ab = Lapack.solveTriangular opts ab
  val f07cu = Lapack.cholUpdate
  val nag_chol_update = Lapack.cholUpdate
  val f07cd = Lapack.cholDowndate
  val nag_chol_downdate = Lapack.cholDowndate
end
