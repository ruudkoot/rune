(* NAG Mark 31.1 Chapter F06 compatibility facade.

   Implements: NAG_F06 *)
structure NagF06 :> NAG_F06 =
struct
  type trans = Blas.trans
  type uplo = Blas.uplo
  type side = Blas.side
  type diag = Blas.diag
  type rotm_params = Blas.rotm_params
  type 'a banded = 'a Blas.banded
  type 'a sym_banded = 'a Blas.sym_banded
  type 'a packed = 'a Blas.packed

  fun f06ea xy = Blas.dot xy
  fun nag_ddot xy = Blas.dot xy
  fun f06ec args = Blas.axpy args
  fun nag_daxpy args = Blas.axpy args
  fun f06ed ax = Blas.scal ax
  fun nag_dscal ax = Blas.scal ax
  fun f06ej x = Blas.nrm2 x
  fun nag_dnrm2 x = Blas.nrm2 x
  fun f06ek x = Blas.asum x
  fun nag_dasum x = Blas.asum x
  fun f06jl x = Blas.iamax x
  fun nag_idamax x = Blas.iamax x
  val f06ba = Blas.rotg
  val nag_drotg = Blas.rotg
  val f06ep = Blas.rot
  val nag_drot = Blas.rot
  val f06bc = Blas.rotmg
  val nag_drotmg = Blas.rotmg
  val f06eq = Blas.rotm
  val nag_drotm = Blas.rotm

  fun f06pa args = Blas.gemv args
  fun nag_dgemv args = Blas.gemv args
  fun f06pb args = Blas.gbmv args
  fun nag_dgbmv args = Blas.gbmv args
  fun f06pd args = Blas.sbmv args
  fun nag_dsbmv args = Blas.sbmv args
  fun f06sd args = Blas.hbmv args
  fun nag_zhbmv args = Blas.hbmv args
  fun f06pg opts ax = Blas.tbmv opts ax
  fun nag_dtbmv opts ax = Blas.tbmv opts ax
  fun f06pk opts ax = Blas.tbsv opts ax
  fun nag_dtbsv opts ax = Blas.tbsv opts ax
  fun f06pe args = Blas.spmv args
  fun nag_dspmv args = Blas.spmv args
  fun f06se args = Blas.hpmv args
  fun nag_zhpmv args = Blas.hpmv args
  fun f06ph opts apx = Blas.tpmv opts apx
  fun nag_dtpmv opts apx = Blas.tpmv opts apx
  fun f06pl opts apx = Blas.tpsv opts apx
  fun nag_dtpsv opts apx = Blas.tpsv opts apx
  fun f06pq args = Blas.spr args
  fun nag_dspr args = Blas.spr args
  fun f06sq args = Blas.hpr args
  fun nag_zhpr args = Blas.hpr args
  fun f06ps args = Blas.spr2 args
  fun nag_dspr2 args = Blas.spr2 args
  fun f06ss args = Blas.hpr2 args
  fun nag_zhpr2 args = Blas.hpr2 args

  fun f06ya args = Blas.gemm args
  fun nag_dgemm args = Blas.gemm args
  fun f06yg opts ab = Blas.trsm opts ab
  fun nag_dtrsm opts ab = Blas.trsm opts ab
end
