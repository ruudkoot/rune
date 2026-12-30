(* NAG Mark 31.1 Chapter `F02` eigenvalues, eigenvectors, SVD, and quadratic/
   polynomial eigenvalue problem drivers compatibility facade.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `F02` (`f02fa`, `f02ha`, `f02ea`, `f02ga`,
   `f02bj`, `f02gj`, `f02fd`, `f02we`, `f02xe`, `f02jc`, `f02jd`); `Lapack`. *)
signature NAG_F02 =
sig
  (* Triangle selector (`Lapack.uplo`). *)
  type uplo = Lapack.uplo

  (* Generalized symmetric eigenproblem type (`Lapack.gen_eig_type`). *)
  type gen_eig_type = Lapack.gen_eig_type

  (* SVD output mode (`Lapack.svd_mode`). *)
  type svd_mode = Lapack.svd_mode

  (* SVD algorithm selector (`Lapack.svd_algo`). *)
  type svd_algo = Lapack.svd_algo

  (* `f02fa {uplo} a` computes all eigenvalues and eigenvectors of real symmetric `a`.

     Equivalents: NAG `f02fa` (`nag_real_symm_all_eigenvalues`); `Lapack.eigh`. *)
  val f02fa : {uplo : uplo} -> Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}

  (* `nag_real_symm_all_eigenvalues {uplo} a` solves real symmetric EVD (`f02fa`). *)
  val nag_real_symm_all_eigenvalues : {uplo : uplo} -> Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}

  (* `f02ha {uplo} a` computes all eigenvalues and eigenvectors of Hermitian `a`.

     Equivalents: NAG `f02ha` (`nag_hermitian_all_eigenvalues`); `Lapack.eigh`. *)
  val f02ha : {uplo : uplo} -> Tensor.c128 -> {values : Tensor.f64, vectors : Tensor.c128}

  (* `nag_hermitian_all_eigenvalues {uplo} a` solves Hermitian EVD (`f02ha`). *)
  val nag_hermitian_all_eigenvalues : {uplo : uplo} -> Tensor.c128 -> {values : Tensor.f64, vectors : Tensor.c128}

  (* `f02ea a` computes eigenvalues and left/right eigenvectors of general real `a`.

     Equivalents: NAG `f02ea` (`nag_real_general_eigenvalues`); `Lapack.eigBoth`. *)
  val f02ea : Tensor.f64 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}

  (* `nag_real_general_eigenvalues a` solves real general EVD with left and right vectors (`f02ea`). *)
  val nag_real_general_eigenvalues : Tensor.f64 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}

  (* `f02ga a` computes eigenvalues and left/right eigenvectors of general complex `a`.

     Equivalents: NAG `f02ga` (`nag_complex_general_eigenvalues`); `Lapack.eigBothComplex`. *)
  val f02ga : Tensor.c128 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}

  (* `nag_complex_general_eigenvalues a` solves complex general EVD (`f02ga`). *)
  val nag_complex_general_eigenvalues : Tensor.c128 -> {values : Tensor.c128, leftVectors : Tensor.c128, rightVectors : Tensor.c128}

  (* `f02bj (a, b)` solves real generalized eigenproblem `beta A x = alpha B x`.

     Equivalents: NAG `f02bj` (`nag_real_gen_eigenvalues`); `Lapack.eigGen`. *)
  val f02bj : Tensor.f64 * Tensor.f64 -> {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}

  (* `nag_real_gen_eigenvalues (a, b)` solves real generalized EVD (`f02bj`). *)
  val nag_real_gen_eigenvalues : Tensor.f64 * Tensor.f64 -> {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}

  (* `f02gj (a, b)` solves complex generalized eigenproblem `beta A x = alpha B x`.

     Equivalents: NAG `f02gj` (`nag_complex_gen_eigenvalues`); `Lapack.eigGenComplex`. *)
  val f02gj : Tensor.c128 * Tensor.c128 -> {alpha : Tensor.c128, beta : Tensor.c128, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}

  (* `nag_complex_gen_eigenvalues (a, b)` solves complex generalized EVD (`f02gj`). *)
  val nag_complex_gen_eigenvalues : Tensor.c128 * Tensor.c128 -> {alpha : Tensor.c128, beta : Tensor.c128, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}

  (* `f02fd {uplo, itype} (a, b)` solves generalized real symmetric EVD for SPD `b`.

     Equivalents: NAG `f02fd` (`nag_real_symm_gen_eigenvalues`); `Lapack.eighGen`. *)
  val f02fd : {uplo : uplo, itype : gen_eig_type} -> Tensor.f64 * Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}

  (* `nag_real_symm_gen_eigenvalues {uplo, itype} (a, b)` solves generalized symmetric EVD (`f02fd`). *)
  val nag_real_symm_gen_eigenvalues : {uplo : uplo, itype : gen_eig_type} -> Tensor.f64 * Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}

  (* `f02we {mode, algo} a` computes the real singular value decomposition of `a`.

     Equivalents: NAG `f02we` (`nag_real_svd`); `Lapack.svd`. *)
  val f02we : {mode : svd_mode, algo : svd_algo} -> Tensor.f64 -> {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}

  (* `nag_real_svd {mode, algo} a` computes real SVD (`f02we`). *)
  val nag_real_svd : {mode : svd_mode, algo : svd_algo} -> Tensor.f64 -> {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}

  (* `f02xe {mode, algo} a` computes the complex singular value decomposition of `a`.

     Equivalents: NAG `f02xe` (`nag_complex_svd`); `Lapack.svd`. *)
  val f02xe : {mode : svd_mode, algo : svd_algo} -> Tensor.c128 -> {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}

  (* `nag_complex_svd {mode, algo} a` computes complex SVD (`f02xe`). *)
  val nag_complex_svd : {mode : svd_mode, algo : svd_algo} -> Tensor.c128 -> {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}

  (* `f02jc {m, c, k}` solves quadratic eigenvalue problem `(lambda^2 M + lambda C + K) x = 0`.

     Equivalents: NAG `f02jc` (`nag_real_quad_eigenproblem`); `Lapack.qep`. *)
  val f02jc : {m : Tensor.f64, c : Tensor.f64, k : Tensor.f64} -> {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, leftVectors : Tensor.c128,
    backwardErrors : Tensor.f64
  }

  (* `nag_real_quad_eigenproblem {m, c, k}` solves real QEP (`f02jc`). *)
  val nag_real_quad_eigenproblem : {m : Tensor.f64, c : Tensor.f64, k : Tensor.f64} -> {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, leftVectors : Tensor.c128,
    backwardErrors : Tensor.f64
  }

  (* `f02jd coeffs` solves polynomial eigenvalue problem `(sum_j lambda^j A_j) x = 0`.

     Equivalents: NAG `f02jd` (`nag_real_poly_eigenproblem`); `Lapack.pep`. *)
  val f02jd : Tensor.f64 list -> {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, backwardErrors : Tensor.f64
  }

  (* `nag_real_poly_eigenproblem coeffs` solves real PEP (`f02jd`). *)
  val nag_real_poly_eigenproblem : Tensor.f64 list -> {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, backwardErrors : Tensor.f64
  }
end
