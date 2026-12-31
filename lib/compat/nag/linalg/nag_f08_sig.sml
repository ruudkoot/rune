(* NAG Mark 31.1 Chapter `F08` LAPACK least squares, GQR/GRQ, GSVD, banded/
   tridiagonal/subset symmetric EVD, ordered Schur/QZ, and condition numbers
   compatibility facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F08` (`f08ae`-`f08yb`, `f08va` `dggsvd3`,
   `f08za` `dgglse`, `f08zb` `dggglm`, `f08ha` `dsbev`, `f08jc` `dstevr`,
   `f08fc` `dsyevr`, `f08qa` `dtrsen`, `f08ya` `dtgsen`, `f08qb` `dtrsna`);
   `Lapack`. *)
signature NAG_F08 =
sig
  (* Triangle selector (`Lapack.uplo`). *)
  type uplo = Lapack.uplo

  (* QR output mode (`Lapack.qr_mode`). *)
  type qr_mode = Lapack.qr_mode

  (* SVD output mode (`Lapack.svd_mode`). *)
  type svd_mode = Lapack.svd_mode

  (* SVD algorithm selector (`Lapack.svd_algo`). *)
  type svd_algo = Lapack.svd_algo

  (* Symmetric eigenvalue subset range (`Lapack.eig_range`). *)
  type eig_range = Lapack.eig_range

  (* Symmetric/Hermitian banded matrix (`Blas.sym_banded`). *)
  type 'a sym_banded = 'a Blas.sym_banded

  (* ---- QR / LQ / RQ / GQR / GRQ / Constrained LS / GSVD ---- *)

  (* `f08ae {mode} a` computes Householder QR factorization `A = Q @ R`.

     Equivalents: NAG `f08ae` (`nag_dgeqrf`); `Lapack.qr`. *)
  val f08ae : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}

  (* `nag_dgeqrf {mode} a` computes QR factorization (`f08ae`). *)
  val nag_dgeqrf : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}

  (* `f08be {mode} a` computes column-pivoted QR factorization.

     Equivalents: NAG `f08be` (`nag_dgeqp3`); `Lapack.qrPivoted`. *)
  val f08be : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64}

  (* `nag_dgeqp3 {mode} a` computes column-pivoted QR (`f08be`). *)
  val nag_dgeqp3 : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64}

  (* `f08ah {mode} a` computes LQ factorization `A = L @ Q`.

     Equivalents: NAG `f08ah` (`nag_dgelqf`); `Lapack.lq`. *)
  val f08ah : {mode : qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}

  (* `nag_dgelqf {mode} a` computes LQ factorization (`f08ah`). *)
  val nag_dgelqf : {mode : qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}

  (* `f08aj {mode} a` computes RQ factorization `A = R @ Q`.

     Equivalents: NAG `f08aj` (`nag_dgerqf`); `Lapack.rq`. *)
  val f08aj : {mode : qr_mode} -> 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t}

  (* `nag_dgerqf {mode} a` computes RQ factorization (`f08aj`). *)
  val nag_dgerqf : {mode : qr_mode} -> 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t}

  (* `f08ze (a, b)` computes generalized QR factorization of `(a, b)`.

     Equivalents: NAG `f08ze` (`nag_dggqrf`); `Lapack.gqr`. *)
  val f08ze : 'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}

  (* `nag_dggqrf (a, b)` computes generalized QR (`f08ze`). *)
  val nag_dggqrf : 'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}

  (* `f08zh (a, b)` computes generalized RQ factorization of `(a, b)`.

     Equivalents: NAG `f08zh` (`nag_dggrqf`); `Lapack.grq`. *)
  val f08zh : 'a Tensor.t * 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}

  (* `nag_dggrqf (a, b)` computes generalized RQ (`f08zh`). *)
  val nag_dggrqf : 'a Tensor.t * 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}

  (* `f08za args` solves equality-constrained least squares `min ||A x - c||_2` s.t. `B x = d`.

     Equivalents: NAG `f08za` (`nag_dgglse`); `Lapack.gglse`. *)
  val f08za : {a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t, d : 'a Tensor.t} -> 'a Tensor.t

  (* `nag_dgglse args` solves equality-constrained LS (`f08za`). *)
  val nag_dgglse : {a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t, d : 'a Tensor.t} -> 'a Tensor.t

  (* `f08zb args` solves general Gauss-Markov linear model `min ||y||_2` s.t. `d = A x + B y`.

     Equivalents: NAG `f08zb` (`nag_dggglm`); `Lapack.ggglm`. *)
  val f08zb : {a : 'a Tensor.t, b : 'a Tensor.t, d : 'a Tensor.t} -> {x : 'a Tensor.t, y : 'a Tensor.t}

  (* `nag_dggglm args` solves Gauss-Markov linear model (`f08zb`). *)
  val nag_dggglm : {a : 'a Tensor.t, b : 'a Tensor.t, d : 'a Tensor.t} -> {x : 'a Tensor.t, y : 'a Tensor.t}

  (* `f08va (a, b)` computes generalized SVD `ggsvd3` of real matrix pair `(a, b)`.

     Equivalents: NAG `f08va` (`nag_dggsvd3`); `Lapack.ggsvd3`. *)
  val f08va : Tensor.f64 * Tensor.f64 -> {
    u : Tensor.f64, v : Tensor.f64, q : Tensor.f64,
    c : Tensor.f64, s : Tensor.f64, r : Tensor.f64,
    k : int, l : int
  }

  (* `nag_dggsvd3 (a, b)` computes generalized SVD (`f08va`). *)
  val nag_dggsvd3 : Tensor.f64 * Tensor.f64 -> {
    u : Tensor.f64, v : Tensor.f64, q : Tensor.f64,
    c : Tensor.f64, s : Tensor.f64, r : Tensor.f64,
    k : int, l : int
  }

  (* `f08kb opts a` computes singular value decomposition of `a`.

     Equivalents: NAG `f08kb` (`nag_dgesvd`); `Lapack.svd`. *)
  val f08kb : {mode : svd_mode, algo : svd_algo} -> 'a Tensor.t -> {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t}

  (* `nag_dgesvd opts a` computes SVD (`f08kb`). *)
  val nag_dgesvd : {mode : svd_mode, algo : svd_algo} -> 'a Tensor.t -> {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t}

  (* ---- Banded, Tridiagonal & Subset Symmetric EVD ---- *)

  (* `f08fa {uplo} a` computes all eigenpairs of symmetric/Hermitian `a`.

     Equivalents: NAG `f08fa` (`nag_dsyev`); `Lapack.eigh`. *)
  val f08fa : {uplo : uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `nag_dsyev {uplo} a` computes all symmetric/Hermitian eigenpairs (`f08fa`). *)
  val nag_dsyev : {uplo : uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `f08fb opts a` computes selected symmetric/Hermitian eigenpairs via `syevx`.

     Equivalents: NAG `f08fb` (`nag_dsyevx`); `Lapack.syevx`. *)
  val f08fb : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `nag_dsyevx opts a` computes selected symmetric eigenpairs (`f08fb`). *)
  val nag_dsyevx : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `f08fc opts a` computes selected symmetric/Hermitian eigenpairs via MRRR (`syevr`).

     Equivalents: NAG `f08fc` (`nag_dsyevr`); `Lapack.syevr`. *)
  val f08fc : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `nag_dsyevr opts a` computes selected symmetric eigenpairs via MRRR (`f08fc`). *)
  val nag_dsyevr : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `f08ha ab` computes all eigenpairs of symmetric/Hermitian banded matrix `ab`.

     Equivalents: NAG `f08ha` (`nag_dsbev`); `Lapack.sbev`. *)
  val f08ha : 'a sym_banded -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `nag_dsbev ab` computes symmetric banded eigenpairs (`f08ha`). *)
  val nag_dsbev : 'a sym_banded -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `f08jc opts tri` computes selected eigenpairs of symmetric tridiagonal matrix `tri`.

     Equivalents: NAG `f08jc` (`nag_dstevr`); `Lapack.stevr`. *)
  val f08jc : {range : eig_range, abstol : real option} -> {diag : Tensor.f64, offDiag : Tensor.f64} -> {values : Tensor.f64, vectors : Tensor.f64}

  (* `nag_dstevr opts tri` computes tridiagonal eigenpairs via MRRR (`f08jc`). *)
  val nag_dstevr : {range : eig_range, abstol : real option} -> {diag : Tensor.f64, offDiag : Tensor.f64} -> {values : Tensor.f64, vectors : Tensor.f64}

  (* ---- Non-Symmetric Schur/QZ, Reordering, Condition & QR Updates ---- *)

  (* `f08pa a` computes real Schur decomposition of `a`.

     Equivalents: NAG `f08pa` (`nag_dgees`); `Lapack.schurReal`. *)
  val f08pa : Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}

  (* `nag_dgees a` computes real Schur decomposition (`f08pa`). *)
  val nag_dgees : Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}

  (* `f08na a` computes eigenvalues and left/right eigenvectors of real `a`.

     Equivalents: NAG `f08na` (`nag_dgeev`); `Lapack.eigBoth`. *)
  val f08na : Tensor.f64 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}

  (* `nag_dgeev a` computes real general eigenvalues and left/right vectors (`f08na`). *)
  val nag_dgeev : Tensor.f64 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}

  (* `f08qa args` reorders real Schur form moving selected eigenvalues first.

     Equivalents: NAG `f08qa` (`nag_dtrsen`); `Lapack.trsenReal`. *)
  val f08qa : {t : Tensor.f64, z : Tensor.f64, select : TensorDtype.complex128 -> bool} -> {
    t : Tensor.f64, z : Tensor.f64, values : Tensor.c128, m : int, s : real, sep : real
  }

  (* `nag_dtrsen args` reorders real Schur form (`f08qa`). *)
  val nag_dtrsen : {t : Tensor.f64, z : Tensor.f64, select : TensorDtype.complex128 -> bool} -> {
    t : Tensor.f64, z : Tensor.f64, values : Tensor.c128, m : int, s : real, sep : real
  }

  (* `f08ua args` reorders complex Schur form moving selected eigenvalues first.

     Equivalents: NAG `f08ua` (`nag_ztrsen`); `Lapack.trsenComplex`. *)
  val f08ua : {t : Tensor.c128, z : Tensor.c128, select : TensorDtype.complex128 -> bool} -> {
    t : Tensor.c128, z : Tensor.c128, values : Tensor.c128, m : int, s : real, sep : real
  }

  (* `nag_ztrsen args` reorders complex Schur form (`f08ua`). *)
  val nag_ztrsen : {t : Tensor.c128, z : Tensor.c128, select : TensorDtype.complex128 -> bool} -> {
    t : Tensor.c128, z : Tensor.c128, values : Tensor.c128, m : int, s : real, sep : real
  }

  (* `f08qb args` computes eigenvalue and eigenvector condition numbers for real Schur form.

     Equivalents: NAG `f08qb` (`nag_dtrsna`); `Lapack.trsnaReal`. *)
  val f08qb : {t : Tensor.f64, z : Tensor.f64} -> {s : Tensor.f64, sep : Tensor.f64}

  (* `nag_dtrsna args` computes real Schur condition numbers (`f08qb`). *)
  val nag_dtrsna : {t : Tensor.f64, z : Tensor.f64} -> {s : Tensor.f64, sep : Tensor.f64}

  (* `f08ub args` computes eigenvalue and eigenvector condition numbers for complex Schur form.

     Equivalents: NAG `f08ub` (`nag_ztrsna`); `Lapack.trsnaComplex`. *)
  val f08ub : {t : Tensor.c128, z : Tensor.c128} -> {s : Tensor.f64, sep : Tensor.f64}

  (* `nag_ztrsna args` computes complex Schur condition numbers (`f08ub`). *)
  val nag_ztrsna : {t : Tensor.c128, z : Tensor.c128} -> {s : Tensor.f64, sep : Tensor.f64}

  (* `f08wa (a, b)` computes generalized real Schur/QZ decomposition.

     Equivalents: NAG `f08wa` (`nag_dgges`); `Lapack.qzReal`. *)
  val f08wa : Tensor.f64 * Tensor.f64 -> {
    aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
    alpha : Tensor.c128, beta : Tensor.f64
  }

  (* `nag_dgges (a, b)` computes real QZ decomposition (`f08wa`). *)
  val nag_dgges : Tensor.f64 * Tensor.f64 -> {
    aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
    alpha : Tensor.c128, beta : Tensor.f64
  }

  (* `f08ya args` reorders real QZ decomposition moving selected eigenvalue pairs first.

     Equivalents: NAG `f08ya` (`nag_dtgsen`); `Lapack.tgsenReal`. *)
  val f08ya : {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
               select : TensorDtype.complex128 * real -> bool} -> {
    aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
    alpha : Tensor.c128, beta : Tensor.f64, m : int, pl : real, pr : real
  }

  (* `nag_dtgsen args` reorders real QZ decomposition (`f08ya`). *)
  val nag_dtgsen : {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
                    select : TensorDtype.complex128 * real -> bool} -> {
    aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
    alpha : Tensor.c128, beta : Tensor.f64, m : int, pl : real, pr : real
  }

  (* `f08yb args` reorders complex QZ decomposition moving selected eigenvalue pairs first.

     Equivalents: NAG `f08yb` (`nag_ztgsen`); `Lapack.tgsenComplex`. *)
  val f08yb : {aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
               select : TensorDtype.complex128 * TensorDtype.complex128 -> bool} -> {
    aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
    alpha : Tensor.c128, beta : Tensor.c128, m : int, pl : real, pr : real
  }

  (* `nag_ztgsen args` reorders complex QZ decomposition (`f08yb`). *)
  val nag_ztgsen : {aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
                    select : TensorDtype.complex128 * TensorDtype.complex128 -> bool} -> {
    aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
    alpha : Tensor.c128, beta : Tensor.c128, m : int, pl : real, pr : real
  }

  (* `f08qu args` performs DGKS rank-1 QR update `Q R + u v^T`.

     Equivalents: `Lapack.qrUpdate`. *)
  val f08qu : {q : Tensor.f64, r : Tensor.f64, u : Tensor.f64, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}

  (* `nag_qr_update args` performs rank-1 QR update (`f08qu`). *)
  val nag_qr_update : {q : Tensor.f64, r : Tensor.f64, u : Tensor.f64, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}

  (* `f08qi args` inserts column `v` at index `col` into QR factorization `(q, r)`.

     Equivalents: `Lapack.qrInsertCol`. *)
  val f08qi : {q : Tensor.f64, r : Tensor.f64, col : int, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}

  (* `nag_qr_insert_col args` inserts a column into QR factorization (`f08qi`). *)
  val nag_qr_insert_col : {q : Tensor.f64, r : Tensor.f64, col : int, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}

  (* `f08qd args` deletes column `col` from QR factorization `(q, r)`.

     Equivalents: `Lapack.qrDeleteCol`. *)
  val f08qd : {q : Tensor.f64, r : Tensor.f64, col : int} -> {q : Tensor.f64, r : Tensor.f64}

  (* `nag_qr_delete_col args` deletes a column from QR factorization (`f08qd`). *)
  val nag_qr_delete_col : {q : Tensor.f64, r : Tensor.f64, col : int} -> {q : Tensor.f64, r : Tensor.f64}
end
