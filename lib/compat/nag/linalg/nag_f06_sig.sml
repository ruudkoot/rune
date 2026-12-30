(* NAG Mark 31.1 Chapter `F06` linear algebra support (BLAS Levels 1-3,
   dense, banded, packed, and Givens rotations) compatibility facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F06` (`f06ea`-`f06yg`, banded `f06pb`-`f06pk`,
   packed `f06pe`-`f06ss`, modified Givens `f06bc`/`f06eq`); `Blas`. *)
signature NAG_F06 =
sig
  (* Transpose selector (`Blas.trans`). *)
  type trans = Blas.trans

  (* Triangle selector (`Blas.uplo`). *)
  type uplo = Blas.uplo

  (* Side selector (`Blas.side`). *)
  type side = Blas.side

  (* Diagonal selector (`Blas.diag`). *)
  type diag = Blas.diag

  (* Modified Givens parameters (`Blas.rotm_params`). *)
  type rotm_params = Blas.rotm_params

  (* General banded matrix (`Blas.banded`). *)
  type 'a banded = 'a Blas.banded

  (* Symmetric/Hermitian/triangular banded matrix (`Blas.sym_banded`). *)
  type 'a sym_banded = 'a Blas.sym_banded

  (* Packed triangular/symmetric/Hermitian matrix (`Blas.packed`). *)
  type 'a packed = 'a Blas.packed

  (* ---- BLAS Level 1 & Givens ---- *)

  (* `f06ea (x, y)` computes unconjugated inner product `sum x_i y_i`.

     Equivalents: NAG `f06ea` (`nag_ddot`); `Blas.dot`. *)
  val f06ea : 'a Tensor.t * 'a Tensor.t -> 'a

  (* `nag_ddot (x, y)` computes unconjugated inner product (`f06ea`). *)
  val nag_ddot : 'a Tensor.t * 'a Tensor.t -> 'a

  (* `f06ec args` computes `alpha * x + y`.

     Equivalents: NAG `f06ec` (`nag_daxpy`); `Blas.axpy`. *)
  val f06ec : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t

  (* `nag_daxpy args` computes `alpha * x + y` (`f06ec`). *)
  val nag_daxpy : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t} -> 'a Tensor.t

  (* `f06ed (alpha, x)` scales vector `x` by `alpha`.

     Equivalents: NAG `f06ed` (`nag_dscal`); `Blas.scal`. *)
  val f06ed : 'a * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dscal (alpha, x)` scales vector `x` by `alpha` (`f06ed`). *)
  val nag_dscal : 'a * 'a Tensor.t -> 'a Tensor.t

  (* `f06ej x` computes Euclidean 2-norm `||x||_2`.

     Equivalents: NAG `f06ej` (`nag_dnrm2`); `Blas.nrm2`. *)
  val f06ej : 'a Tensor.t -> real

  (* `nag_dnrm2 x` computes Euclidean 2-norm (`f06ej`). *)
  val nag_dnrm2 : 'a Tensor.t -> real

  (* `f06ek x` computes BLAS 1-norm `asum(x)`.

     Equivalents: NAG `f06ek` (`nag_dasum`); `Blas.asum`. *)
  val f06ek : 'a Tensor.t -> real

  (* `nag_dasum x` computes BLAS 1-norm (`f06ek`). *)
  val nag_dasum : 'a Tensor.t -> real

  (* `f06jl x` returns 0-based index of maximum-magnitude element.

     Equivalents: NAG `f06jl` (`nag_idamax`); `Blas.iamax`. *)
  val f06jl : 'a Tensor.t -> int

  (* `nag_idamax x` returns 0-based index of maximum-magnitude element (`f06jl`). *)
  val nag_idamax : 'a Tensor.t -> int

  (* `f06ba (a, b)` constructs a Givens plane rotation.

     Equivalents: NAG `f06ba` (`nag_drotg`); `Blas.rotg`. *)
  val f06ba : real * real -> {c : real, s : real, r : real, z : real}

  (* `nag_drotg (a, b)` constructs a Givens plane rotation (`f06ba`). *)
  val nag_drotg : real * real -> {c : real, s : real, r : real, z : real}

  (* `f06ep args` applies a Givens rotation to vectors `x` and `y`.

     Equivalents: NAG `f06ep` (`nag_drot`); `Blas.rot`. *)
  val f06ep : {c : real, s : real, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64

  (* `nag_drot args` applies a Givens rotation (`f06ep`). *)
  val nag_drot : {c : real, s : real, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64

  (* `f06bc args` constructs a Gentleman modified Givens rotation.

     Equivalents: NAG `f06bc` (`nag_drotmg`); `Blas.rotmg`. *)
  val f06bc : {d1 : real, d2 : real, x1 : real, y1 : real} -> {d1 : real, d2 : real, x1 : real, params : rotm_params}

  (* `nag_drotmg args` constructs a modified Givens rotation (`f06bc`). *)
  val nag_drotmg : {d1 : real, d2 : real, x1 : real, y1 : real} -> {d1 : real, d2 : real, x1 : real, params : rotm_params}

  (* `f06eq args` applies a modified Givens rotation to `x` and `y`.

     Equivalents: NAG `f06eq` (`nag_drotm`); `Blas.rotm`. *)
  val f06eq : {params : rotm_params, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64

  (* `nag_drotm args` applies a modified Givens rotation (`f06eq`). *)
  val nag_drotm : {params : rotm_params, x : Tensor.f64, y : Tensor.f64} -> Tensor.f64 * Tensor.f64

  (* ---- BLAS Level 2 (Dense, Banded & Packed) ---- *)

  (* `f06pa args` computes dense general matrix-vector product `alpha op(A) x + beta y`.

     Equivalents: NAG `f06pa` (`nag_dgemv`); `Blas.gemv`. *)
  val f06pa : {trans : trans, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `nag_dgemv args` computes dense `gemv` (`f06pa`). *)
  val nag_dgemv : {trans : trans, alpha : 'a, a : 'a Tensor.t, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `f06pb args` computes banded matrix-vector product `alpha op(A) x + beta y`.

     Equivalents: NAG `f06pb` (`nag_dgbmv`); `Blas.gbmv`. *)
  val f06pb : {trans : trans, alpha : 'a, a : 'a banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `nag_dgbmv args` computes banded `gbmv` (`f06pb`). *)
  val nag_dgbmv : {trans : trans, alpha : 'a, a : 'a banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `f06pd args` computes symmetric banded matrix-vector product.

     Equivalents: NAG `f06pd` (`nag_dsbmv`); `Blas.sbmv`. *)
  val f06pd : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `nag_dsbmv args` computes symmetric banded `sbmv` (`f06pd`). *)
  val nag_dsbmv : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `f06sd args` computes Hermitian banded matrix-vector product.

     Equivalents: NAG `f06sd` (`nag_zhbmv`); `Blas.hbmv`. *)
  val f06sd : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `nag_zhbmv args` computes Hermitian banded `hbmv` (`f06sd`). *)
  val nag_zhbmv : {alpha : 'a, a : 'a sym_banded, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `f06pg opts (a, x)` computes triangular banded matrix-vector product.

     Equivalents: NAG `f06pg` (`nag_dtbmv`); `Blas.tbmv`. *)
  val f06pg : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dtbmv opts (a, x)` computes triangular banded `tbmv` (`f06pg`). *)
  val nag_dtbmv : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t

  (* `f06pk opts (a, x)` solves triangular banded system `op(A) y = x`.

     Equivalents: NAG `f06pk` (`nag_dtbsv`); `Blas.tbsv`. *)
  val f06pk : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dtbsv opts (a, x)` solves triangular banded `tbsv` (`f06pk`). *)
  val nag_dtbsv : {trans : trans, diag : diag} -> 'a sym_banded * 'a Tensor.t -> 'a Tensor.t

  (* `f06pe args` computes packed symmetric matrix-vector product.

     Equivalents: NAG `f06pe` (`nag_dspmv`); `Blas.spmv`. *)
  val f06pe : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `nag_dspmv args` computes packed symmetric `spmv` (`f06pe`). *)
  val nag_dspmv : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `f06se args` computes packed Hermitian matrix-vector product.

     Equivalents: NAG `f06se` (`nag_zhpmv`); `Blas.hpmv`. *)
  val f06se : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `nag_zhpmv args` computes packed Hermitian `hpmv` (`f06se`). *)
  val nag_zhpmv : {alpha : 'a, ap : 'a packed, x : 'a Tensor.t, beta : 'a, y : 'a Tensor.t option} -> 'a Tensor.t

  (* `f06ph opts (ap, x)` computes packed triangular matrix-vector product.

     Equivalents: NAG `f06ph` (`nag_dtpmv`); `Blas.tpmv`. *)
  val f06ph : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dtpmv opts (ap, x)` computes packed triangular `tpmv` (`f06ph`). *)
  val nag_dtpmv : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t

  (* `f06pl opts (ap, x)` solves packed triangular system `op(A) y = x`.

     Equivalents: NAG `f06pl` (`nag_dtpsv`); `Blas.tpsv`. *)
  val f06pl : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dtpsv opts (ap, x)` solves packed triangular `tpsv` (`f06pl`). *)
  val nag_dtpsv : {trans : trans, diag : diag} -> 'a packed * 'a Tensor.t -> 'a Tensor.t

  (* `f06pq args` computes packed symmetric rank-1 update `spr`.

     Equivalents: NAG `f06pq` (`nag_dspr`); `Blas.spr`. *)
  val f06pq : {alpha : 'a, x : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* `nag_dspr args` computes packed symmetric rank-1 update (`f06pq`). *)
  val nag_dspr : {alpha : 'a, x : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* `f06sq args` computes packed Hermitian rank-1 update `hpr`.

     Equivalents: NAG `f06sq` (`nag_zhpr`); `Blas.hpr`. *)
  val f06sq : {alpha : real, x : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* `nag_zhpr args` computes packed Hermitian rank-1 update (`f06sq`). *)
  val nag_zhpr : {alpha : real, x : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* `f06ps args` computes packed symmetric rank-2 update `spr2`.

     Equivalents: NAG `f06ps` (`nag_dspr2`); `Blas.spr2`. *)
  val f06ps : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* `nag_dspr2 args` computes packed symmetric rank-2 update (`f06ps`). *)
  val nag_dspr2 : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* `f06ss args` computes packed Hermitian rank-2 update `hpr2`.

     Equivalents: NAG `f06ss` (`nag_zhpr2`); `Blas.hpr2`. *)
  val f06ss : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* `nag_zhpr2 args` computes packed Hermitian rank-2 update (`f06ss`). *)
  val nag_zhpr2 : {alpha : 'a, x : 'a Tensor.t, y : 'a Tensor.t, ap : 'a packed} -> 'a packed

  (* ---- BLAS Level 3 ---- *)

  (* `f06ya args` computes general matrix-matrix product `alpha op(A) op(B) + beta C`.

     Equivalents: NAG `f06ya` (`nag_dgemm`); `Blas.gemm`. *)
  val f06ya : {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t

  (* `nag_dgemm args` computes `gemm` (`f06ya`). *)
  val nag_dgemm : {transA : trans, transB : trans, alpha : 'a, a : 'a Tensor.t, b : 'a Tensor.t, beta : 'a, c : 'a Tensor.t option} -> 'a Tensor.t

  (* `f06yg opts (a, b)` solves triangular matrix system `op(A) X = alpha B` or `X op(A) = alpha B`.

     Equivalents: NAG `f06yg` (`nag_dtrsm`); `Blas.trsm`. *)
  val f06yg : {side : side, uplo : uplo, trans : trans, diag : diag, alpha : 'a} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `nag_dtrsm opts (a, b)` solves triangular matrix system (`f06yg`). *)
  val nag_dtrsm : {side : side, uplo : uplo, trans : trans, diag : diag, alpha : 'a} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
end
