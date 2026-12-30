(* NAG Mark 31.1 Chapter F08 compatibility facade.

   Implements: NAG_F08 *)
structure NagF08 :> NAG_F08 =
struct
  type uplo = Lapack.uplo
  type qr_mode = Lapack.qr_mode
  type svd_mode = Lapack.svd_mode
  type svd_algo = Lapack.svd_algo
  type eig_range = Lapack.eig_range
  type 'a sym_banded = 'a Blas.sym_banded

  fun f08ae opts a = Lapack.qr opts a
  fun nag_dgeqrf opts a = Lapack.qr opts a
  fun f08be opts a = Lapack.qrPivoted opts a
  fun nag_dgeqp3 opts a = Lapack.qrPivoted opts a
  fun f08ah opts a = Lapack.lq opts a
  fun nag_dgelqf opts a = Lapack.lq opts a
  fun f08aj opts a = Lapack.rq opts a
  fun nag_dgerqf opts a = Lapack.rq opts a
  fun f08ze ab = Lapack.gqr ab
  fun nag_dggqrf ab = Lapack.gqr ab
  fun f08zh ab = Lapack.grq ab
  fun nag_dggrqf ab = Lapack.grq ab
  fun f08za args = Lapack.gglse args
  fun nag_dgglse args = Lapack.gglse args
  fun f08zb args = Lapack.ggglm args
  fun nag_dggglm args = Lapack.ggglm args
  val f08va = Lapack.ggsvd3
  val nag_dggsvd3 = Lapack.ggsvd3
  fun f08kb opts a = Lapack.svd opts a
  fun nag_dgesvd opts a = Lapack.svd opts a

  fun f08fa opts a = Lapack.eigh opts a
  fun nag_dsyev opts a = Lapack.eigh opts a
  fun f08fb opts a = Lapack.syevx opts a
  fun nag_dsyevx opts a = Lapack.syevx opts a
  fun f08fc opts a = Lapack.syevr opts a
  fun nag_dsyevr opts a = Lapack.syevr opts a
  fun f08ha ab = Lapack.sbev ab
  fun nag_dsbev ab = Lapack.sbev ab
  val f08jc = Lapack.stevr
  val nag_dstevr = Lapack.stevr

  val f08pa = Lapack.schurReal
  val nag_dgees = Lapack.schurReal
  val f08na = Lapack.eigBoth
  val nag_dgeev = Lapack.eigBoth
  val f08qa = Lapack.trsenReal
  val nag_dtrsen = Lapack.trsenReal
  val f08ua = Lapack.trsenComplex
  val nag_ztrsen = Lapack.trsenComplex
  val f08qb = Lapack.trsnaReal
  val nag_dtrsna = Lapack.trsnaReal
  val f08ub = Lapack.trsnaComplex
  val nag_ztrsna = Lapack.trsnaComplex
  val f08wa = Lapack.qzReal
  val nag_dgges = Lapack.qzReal
  val f08ya = Lapack.tgsenReal
  val nag_dtgsen = Lapack.tgsenReal
  val f08yb = Lapack.tgsenComplex
  val nag_ztgsen = Lapack.tgsenComplex
  val f08qu = Lapack.qrUpdate
  val nag_qr_update = Lapack.qrUpdate
  val f08qi = Lapack.qrInsertCol
  val nag_qr_insert_col = Lapack.qrInsertCol
  val f08qd = Lapack.qrDeleteCol
  val nag_qr_delete_col = Lapack.qrDeleteCol
end
