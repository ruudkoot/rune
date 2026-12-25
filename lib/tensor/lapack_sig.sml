(* Pure-SML dense linear algebra across `F64`, `F32`, `C128`, `C64` with
   batched 3D+ leading-dimension dispatch and pluggable `LAPACK_BACKEND` hooks.

   External equivalents: LAPACK (`dgetrf`/`dpotrf`/`dsytrf`/`dgeqrf`/`dgeqp3`/
   `dgtsv`/`dptsv`/`dgbtrf` + `s`/`z`/`c`), NumPy numpy.linalg,
   SciPy scipy.linalg, Julia `LinearAlgebra`, Eigen.

   Area: Mathematics, time, and finance *)
signature LAPACK =
sig
  (* Triangle selector for Cholesky, Bunch-Kaufman, and triangular solvers. *)
  datatype uplo =
      Upper (* Use the upper triangular part of the matrix. *)
    | Lower (* Use the lower triangular part of the matrix. *)

  (* Output size mode for QR, pivoted QR, LQ, and RQ factorizations. *)
  datatype qr_mode =
      QrReduced  (* Economy factorization: `Q` is `[m, min(m,n)]`, `R` is `[min(m,n), n]`. *)
    | QrComplete (* Full factorization: `Q` is `[m, m]`, `R` is `[m, n]`. *)
    | QrROnly    (* Only compute `R` (`Q` is returned as empty `[0, 0]`). *)

  (* Output size mode for singular value decomposition (`svd`). *)
  datatype svd_mode =
      SvdReduced (* Economy SVD: `U` is `[m, k]`, `Vh` is `[k, n]` with `k = min(m, n)`. *)
    | SvdFull    (* Full SVD: `U` is `[m, m]`, `Vh` is `[n, n]`. *)

  (* Algorithm selector for singular value decomposition (`svd`). *)
  datatype svd_algo =
      SvdBidiagQr (* Golub-Kahan-Reinsch bidiagonalization + implicit zero-shift QR. *)
    | SvdJacobi   (* One-sided Jacobi SVD for high relative accuracy on tiny singular values. *)

  (* Generalized symmetric/Hermitian eigenvalue problem formulation. *)
  datatype gen_eig_type =
      AxEqLambdaBx (* `A x = lambda B x`. *)
    | ABxEqLambdaX (* `A B x = lambda x`. *)
    | BAxEqLambdaX (* `B A x = lambda x`. *)

  (* Matrix norm selector for `matrixNorm` and `cond`. *)
  datatype matrix_norm =
      NormFro     (* Frobenius norm `||A||_F`. *)
    | NormOne     (* Maximum absolute column sum `||A||_1`. *)
    | NormInf     (* Maximum absolute row sum `||A||_inf`. *)
    | NormTwo     (* Spectral 2-norm `sigma_max(A)`. *)
    | NormNuclear (* Nuclear (trace) norm `sum sigma_i(A)`. *)

  (* Pluggable LAPACK backend hooks for future native FFI (`lib/tensor/blas`).

     Each optional callback operates on a single 2-D matrix; `NONE` falls back
     to the pure-SML implementation. *)
  type backend = {
    name : string,
    minDim : int,
    dgetrf : (Tensor.f64 -> {p : Tensor.i64, l : Tensor.f64, u : Tensor.f64}) option,
    dpotrf : (uplo * Tensor.f64 -> Tensor.f64) option,
    dgeqrf : (qr_mode * Tensor.f64 -> {q : Tensor.f64, r : Tensor.f64}) option,
    dgesvd : (svd_mode * Tensor.f64 -> {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}) option,
    dsyevd : (uplo * Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}) option,
    dgees : (Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}) option,
    dgeev : (Tensor.f64 -> {values : Tensor.c128, vectors : Tensor.c128}) option,
    dgges : (Tensor.f64 * Tensor.f64 -> {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64, alpha : Tensor.c128, beta : Tensor.f64}) option,
    dggev : (Tensor.f64 * Tensor.f64 -> {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}) option,
    zgesvd : (svd_mode * Tensor.c128 -> {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}) option,
    zheevd : (uplo * Tensor.c128 -> {values : Tensor.f64, vectors : Tensor.c128}) option,
    zgeev : (Tensor.c128 -> {values : Tensor.c128, vectors : Tensor.c128}) option
  }

  (* Built-in pure-SML LAPACK backend. *)
  val pureBackend : backend

  (* `currentBackend ()` returns the currently active LAPACK backend. *)
  val currentBackend : unit -> backend

  (* `registerBackend b` sets the global active LAPACK backend to `b`. *)
  val registerBackend : backend -> unit

  (* `withBackend b f` runs `f ()` with backend `b` and restores the prior backend on return or raise. *)
  val withBackend : backend -> (unit -> 'a) -> 'a

  (* ---- LU, Cholesky, Bunch-Kaufman LDL^T, Banded & Tridiagonal ---- *)

  (* `lu a` computes partial-pivoted LU factorization `A[..., p, :] = L @ U`. *)
  val lu : 'a Tensor.t -> {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t}

  (* `solve (a, b)` solves linear system `A @ X = B` via LU with partial pivoting. *)
  val solve : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `inv a` computes the matrix inverse `A^-1` via LU factorization. *)
  val inv : 'a Tensor.t -> 'a Tensor.t

  (* `det a` computes the determinant of square or batched matrices `a`. *)
  val det : 'a Tensor.t -> 'a Tensor.t

  (* `slogdet a` returns overflow-safe `{sign, logabsdet}` of `det a`. *)
  val slogdet : 'a Tensor.t -> {sign : 'a Tensor.t, logabsdet : Tensor.f64}

  (* `cholesky {uplo} a` computes the Cholesky factor (`L` for `Lower`, `U` for `Upper`) of SPD/HPD `a`. *)
  val cholesky : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t

  (* `choleskySolve {uplo} (factor, b)` solves `A @ X = B` given Cholesky factor `factor`. *)
  val choleskySolve : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `choleskyInv {uplo} factor` computes `A^-1` given Cholesky factor `factor`. *)
  val choleskyInv : {uplo : uplo} -> 'a Tensor.t -> 'a Tensor.t

  (* `ldlt {uplo} a` computes Bunch-Kaufman factorization `A[..., perm, perm] = L @ D @ L^H`. *)
  val ldlt : {uplo : uplo} -> 'a Tensor.t -> {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64}

  (* `solveTriangular {uplo, trans, unitDiag} (a, b)` solves triangular system `op(A) @ X = B`. *)
  val solveTriangular : {uplo : uplo, trans : Blas.trans, unitDiag : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `solveTridiagonal {lower, diag, upper, rhs}` solves general tridiagonal systems in O(n). *)
  val solveTridiagonal : {lower : 'a Tensor.t, diag : 'a Tensor.t, upper : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `solveSpdTridiagonal {diag, offDiag, rhs}` solves SPD/HPD tridiagonal systems via O(n) LDL^H. *)
  val solveSpdTridiagonal : {diag : 'a Tensor.t, offDiag : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `solveBanded {kl, ku, ab, rhs}` solves banded system stored in `[..., kl + ku + 1, n]` format. *)
  val solveBanded : {kl : int, ku : int, ab : 'a Tensor.t, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* ---- Orthogonal Factorizations (QR, Pivoted QR, LQ, RQ) ---- *)

  (* `qr {mode} a` computes blocked Householder WY QR factorization `A = Q @ R`. *)
  val qr : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t}

  (* `qrPivoted {mode} a` computes column-pivoted QR factorization `A[..., :, perm] = Q @ R`. *)
  val qrPivoted : {mode : qr_mode} -> 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64}

  (* `lq {mode} a` computes LQ factorization `A = L @ Q`. *)
  val lq : {mode : qr_mode} -> 'a Tensor.t -> {l : 'a Tensor.t, q : 'a Tensor.t}

  (* `rq {mode} a` computes RQ factorization `A = R @ Q`. *)
  val rq : {mode : qr_mode} -> 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t}

  (* ---- SVD, Pseudoinverse, Rank, Condition Number & Least Squares ---- *)

  (* `svd2x2 (a, b, c, d)` computes exact 2x2 real SVD `U * diag(s1, s2) * V^T` with `s1 >= s2 >= 0`. *)
  val svd2x2 : (real * real * real * real) -> {
    u : real * real * real * real,
    s1 : real,
    s2 : real,
    vt : real * real * real * real
  }

  (* `svd3x3 a` computes exact-shape 3x3 real SVD `U * diag(s1, s2, s3) * V^T` with `s1 >= s2 >= s3 >= 0.0`.

     Raises: `TensorError.TensorError` with `ShapeMismatch` if `a` does not have shape `[3, 3]`, or `NonFiniteInput` if any entry is non-finite. *)
  val svd3x3 : Tensor.f64 -> {
    u : Tensor.f64,
    s : real * real * real,
    vt : Tensor.f64
  }

  (* `svd {mode, algo} a` computes singular value decomposition `A = U @ diag(s) @ V^H`. *)
  val svd : {mode : svd_mode, algo : svd_algo} -> 'a Tensor.t -> {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t}

  (* `svdvals a` computes descending non-negative singular values of `a` without vectors. *)
  val svdvals : 'a Tensor.t -> Tensor.f64

  (* `pinv {rcond} a` computes the Moore-Penrose pseudoinverse `A^+` via SVD truncation. *)
  val pinv : {rcond : real option} -> 'a Tensor.t -> 'a Tensor.t

  (* `matrixRank {tol} a` computes numerical matrix rank from singular values above `tol`. *)
  val matrixRank : {tol : real option} -> 'a Tensor.t -> Tensor.i64

  (* `cond {norm} a` computes the matrix condition number with respect to `norm`. *)
  val cond : {norm : matrix_norm} -> 'a Tensor.t -> Tensor.f64

  (* `matrixNorm kind a` computes matrix norm `kind` across the last two axes of `a`. *)
  val matrixNorm : matrix_norm -> 'a Tensor.t -> Tensor.f64

  (* `lstsq {rcond} (a, b)` solves minimum-norm least squares `min ||A @ X - B||_2` via SVD. *)
  val lstsq : {rcond : real option} -> 'a Tensor.t * 'a Tensor.t -> {
    solution : 'a Tensor.t,
    residuals : Tensor.f64,
    rank : Tensor.i64,
    singularValues : Tensor.f64
  }

  (* ---- Symmetric / Hermitian & Generalized Symmetric EVD ---- *)

  (* `eigh {uplo} a` computes ascending eigenvalues and orthonormal eigenvectors of symmetric/Hermitian `a`. *)
  val eigh : {uplo : uplo} -> 'a Tensor.t -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `eigvalsh {uplo} a` computes ascending eigenvalues of symmetric/Hermitian `a` without vectors. *)
  val eigvalsh : {uplo : uplo} -> 'a Tensor.t -> Tensor.f64

  (* `eighGen {uplo, itype} (a, b)` solves generalized symmetric/Hermitian EVD for SPD/HPD `b`. *)
  val eighGen : {uplo : uplo, itype : gen_eig_type} -> 'a Tensor.t * 'a Tensor.t -> {
    values : Tensor.f64,
    vectors : 'a Tensor.t
  }

  (* ---- General Non-Symmetric Schur (`gees`) & EVD (`geev`) ---- *)

  (* `schurReal a` computes real quasi-upper-triangular Schur form `A = Z @ T @ Z^T`. *)
  val schurReal : Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}

  (* `schurComplex a` computes complex upper-triangular Schur form `A = Z @ T @ Z^H`. *)
  val schurComplex : Tensor.c128 -> {t : Tensor.c128, z : Tensor.c128, values : Tensor.c128}

  (* `schurF32 a` computes single-precision real Schur form `A = Z @ T @ Z^T`. *)
  val schurF32 : Tensor.f32 -> {t : Tensor.f32, z : Tensor.f32, values : Tensor.c64}

  (* `schurC64 a` computes single-precision complex Schur form `A = Z @ T @ Z^H`. *)
  val schurC64 : Tensor.c64 -> {t : Tensor.c64, z : Tensor.c64, values : Tensor.c64}

  (* `eig a` computes complex eigenvalues and unit right eigenvectors of real matrix `a`. *)
  val eig : Tensor.f64 -> {values : Tensor.c128, vectors : Tensor.c128}

  (* `eigvals a` computes complex eigenvalues of real matrix `a` without vectors. *)
  val eigvals : Tensor.f64 -> Tensor.c128

  (* `eigComplex a` computes complex eigenvalues and unit right eigenvectors of `c128` matrix `a`. *)
  val eigComplex : Tensor.c128 -> {values : Tensor.c128, vectors : Tensor.c128}

  (* `eigvalsComplex a` computes eigenvalues of `c128` matrix `a` without vectors. *)
  val eigvalsComplex : Tensor.c128 -> Tensor.c128

  (* `eigF32 a` computes single-precision complex eigenvalues and eigenvectors of `f32` matrix `a`. *)
  val eigF32 : Tensor.f32 -> {values : Tensor.c64, vectors : Tensor.c64}

  (* `eigC64 a` computes single-precision complex eigenvalues and eigenvectors of `c64` matrix `a`. *)
  val eigC64 : Tensor.c64 -> {values : Tensor.c64, vectors : Tensor.c64}

  (* ---- Generalized Non-Symmetric Schur/QZ (`gges`) & EVD (`ggev`) ---- *)

  (* `qzReal (a, b)` computes generalized real Schur/QZ decomposition `A = Q @ AA @ Z^T`, `B = Q @ BB @ Z^T`. *)
  val qzReal : Tensor.f64 * Tensor.f64 -> {
    aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
    alpha : Tensor.c128, beta : Tensor.f64
  }

  (* `qzComplex (a, b)` computes generalized complex Schur/QZ decomposition `A = Q @ AA @ Z^H`, `B = Q @ BB @ Z^H`. *)
  val qzComplex : Tensor.c128 * Tensor.c128 -> {
    aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
    alpha : Tensor.c128, beta : Tensor.c128
  }

  (* `eigGen (a, b)` solves generalized EVD `beta * A @ x = alpha * B @ x` for real pencil `(a, b)`. *)
  val eigGen : Tensor.f64 * Tensor.f64 -> {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, leftVectors : Tensor.c128 option
  }

  (* `eigGenComplex (a, b)` solves generalized EVD `beta * A @ x = alpha * B @ x` for complex pencil `(a, b)`. *)
  val eigGenComplex : Tensor.c128 * Tensor.c128 -> {
    alpha : Tensor.c128, beta : Tensor.c128,
    rightVectors : Tensor.c128, leftVectors : Tensor.c128 option
  }

  (* ---- Matrix Functions & Matrix Equations ---- *)

  (* `expm a` computes matrix exponential `e^A` via Higham scaling-and-squaring Pade approximants. *)
  val expm : 'a Tensor.t -> 'a Tensor.t

  (* `logm a` computes principal complex matrix logarithm `ln(A)` via inverse scaling-and-squaring. *)
  val logm : Tensor.c128 -> Tensor.c128

  (* `logmReal a` computes principal matrix logarithm of real matrix `a` returning `c128`. *)
  val logmReal : Tensor.f64 -> Tensor.c128

  (* `sqrtm a` computes principal complex matrix square root via Bjorck-Hammarling Schur method. *)
  val sqrtm : Tensor.c128 -> Tensor.c128

  (* `sqrtmReal a` computes principal matrix square root of real matrix `a` returning `c128`. *)
  val sqrtmReal : Tensor.f64 -> Tensor.c128

  (* `matrixPower (a, k)` computes integer matrix power `A^k` (supporting negative `k` via inverse). *)
  val matrixPower : 'a Tensor.t * int -> 'a Tensor.t

  (* `polar {side} a` computes polar decomposition (`A = U @ P` for `Right`, `P @ U` for `Left`). *)
  val polar : {side : Blas.side} -> 'a Tensor.t -> {u : 'a Tensor.t, p : 'a Tensor.t}

  (* `sylvester (a, b, c)` solves continuous Sylvester equation `A @ X + X @ B = C` via Bartels-Stewart. *)
  val sylvester : 'a Tensor.t * 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `lyapunovContinuous (a, q)` solves continuous Lyapunov equation `A @ X + X @ A^H = Q`. *)
  val lyapunovContinuous : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t

  (* `lyapunovDiscrete (a, q)` solves discrete Lyapunov equation `A @ X @ A^H - X + Q = 0`. *)
  val lyapunovDiscrete : 'a Tensor.t * 'a Tensor.t -> 'a Tensor.t
end
