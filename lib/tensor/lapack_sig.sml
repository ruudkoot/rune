(* Pure-SML dense linear algebra across `F64`, `F32`, `C128`, `C64` with
   batched 3D+ leading-dimension dispatch and pluggable `LAPACK_BACKEND` hooks.

   Equivalents: LAPACK (`dgetrf`/`dpotrf`/`dsytrf`/`dgeqrf`/`dgeqp3`/
   `dgtsv`/`dptsv`/`dgbtrf` + `s`/`z`/`c`), NumPy numpy.linalg,
   SciPy scipy.linalg, Julia `LinearAlgebra`, Eigen.

   Area: Numerical computing and statistics *)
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

  (* ---- Storage Format Conversions (`F01`/`F07`) ---- *)

  (* Matrix symmetry interpretation when unpacking packed, banded, or RFP storage. *)
  datatype pack_kind =
      PackTriangular (* Unpack as triangular matrix with zeros in the opposite triangle. *)
    | PackSymmetric  (* Unpack as symmetric matrix mirroring `A(i, j) = A(j, i)`. *)
    | PackHermitian  (* Unpack as Hermitian matrix mirroring `A(i, j) = conj(A(j, i))`. *)

  (* Rectangular Full Packed (RFP) matrix descriptor (`n x n` triangle stored compactly). *)
  type 'a rfp = {
    transr : Blas.trans,
    uplo : uplo,
    n : int,
    data : 'a Tensor.t
  }

  (* `fullToPacked {uplo} a` packs triangle `uplo` of square matrix `a` into 1-D packed storage. *)
  val fullToPacked : {uplo : uplo} -> 'a Tensor.t -> 'a Blas.packed

  (* `packedToFull {kind} ap` unpacks packed matrix `ap` into a full square matrix using symmetry `kind`. *)
  val packedToFull : {kind : pack_kind} -> 'a Blas.packed -> 'a Tensor.t

  (* `fullToBanded {kl, ku} a` extracts `kl` subdiagonals and `ku` superdiagonals into banded storage. *)
  val fullToBanded : {kl : int, ku : int} -> 'a Tensor.t -> 'a Blas.banded

  (* `bandedToFull ab` expands general banded matrix `ab` into a full 2-D matrix. *)
  val bandedToFull : 'a Blas.banded -> 'a Tensor.t

  (* `fullToSymBanded {uplo, k} a` extracts triangle `uplo` with bandwidth `k` into symmetric banded storage. *)
  val fullToSymBanded : {uplo : uplo, k : int} -> 'a Tensor.t -> 'a Blas.sym_banded

  (* `symBandedToFull {kind} ab` expands symmetric/Hermitian/triangular banded matrix `ab` to a full matrix. *)
  val symBandedToFull : {kind : pack_kind} -> 'a Blas.sym_banded -> 'a Tensor.t

  (* `fullToRfp {transr, uplo} a` converts triangle `uplo` of square `a` into Rectangular Full Packed format. *)
  val fullToRfp : {transr : Blas.trans, uplo : uplo} -> 'a Tensor.t -> 'a rfp

  (* `rfpToFull {kind} rf` expands Rectangular Full Packed matrix `rf` into a full square matrix. *)
  val rfpToFull : {kind : pack_kind} -> 'a rfp -> 'a Tensor.t

  (* ---- Banded/Packed Factorizations, Equilibration, Refinement, Toeplitz & Updates (`F03`/`F04`/`F05`/`F07`) ---- *)

  (* Packed Bunch-Kaufman factorization record returned by `sptrf` and `hptrf`. *)
  type 'a packed_ldlt = {
    uplo : uplo,
    n : int,
    data : 'a Tensor.t,
    ipiv : Tensor.i64
  }

  (* Expert linear solver output carrying refined solution, condition estimate, and Skeel error bounds. *)
  type 'a expert_solve_result = {
    solution : 'a Tensor.t,
    rcond : real,
    ferr : Tensor.f64,
    berr : Tensor.f64,
    equilibrated : bool
  }

  (* Orthogonalization algorithm selector for `orth` (`F05`). *)
  datatype orth_method =
      OrthMgsReorth   (* Column-pivoted Modified Gram-Schmidt with Kahan-Parlett reorthogonalization. *)
    | OrthHouseholder (* Column-pivoted Householder QR orthogonalization. *)

  (* `pbtrf ab` computes the banded Cholesky factor of SPD/HPD banded matrix `ab`. *)
  val pbtrf : 'a Blas.sym_banded -> 'a Blas.sym_banded

  (* `pbtrs (fac, rhs)` solves `A @ X = B` given banded Cholesky factor `fac`. *)
  val pbtrs : 'a Blas.sym_banded * 'a Tensor.t -> 'a Tensor.t

  (* `bandedSlogdet ab` computes overflow-safe `{sign, logabsdet}` of square general banded matrix `ab`. *)
  val bandedSlogdet : 'a Blas.banded -> {sign : 'a, logabsdet : real}

  (* `bandedSpdSlogdet ab` computes `ln(det(A))` of SPD/HPD banded matrix `ab` via `pbtrf`. *)
  val bandedSpdSlogdet : 'a Blas.sym_banded -> real

  (* `pptrf ap` computes the packed Cholesky factor of SPD/HPD packed matrix `ap`. *)
  val pptrf : 'a Blas.packed -> 'a Blas.packed

  (* `pptrs (fac, rhs)` solves `A @ X = B` given packed Cholesky factor `fac`. *)
  val pptrs : 'a Blas.packed * 'a Tensor.t -> 'a Tensor.t

  (* `sptrf ap` computes the packed symmetric Bunch-Kaufman factorization of `ap`. *)
  val sptrf : 'a Blas.packed -> 'a packed_ldlt

  (* `sptrs (fac, rhs)` solves symmetric system `A @ X = B` given `sptrf` factor `fac`. *)
  val sptrs : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t

  (* `hptrf ap` computes the packed Hermitian Bunch-Kaufman factorization of `ap`. *)
  val hptrf : 'a Blas.packed -> 'a packed_ldlt

  (* `hptrs (fac, rhs)` solves Hermitian system `A @ X = B` given `hptrf` factor `fac`. *)
  val hptrs : 'a packed_ldlt * 'a Tensor.t -> 'a Tensor.t

  (* `geequ a` computes row and column equilibration scale factors for general matrix `a`. *)
  val geequ : 'a Tensor.t -> {r : Tensor.f64, c : Tensor.f64, rowcnd : real, colcnd : real, amax : real}

  (* `poequ a` computes symmetric diagonal equilibration scale factors for SPD/HPD matrix `a`. *)
  val poequ : 'a Tensor.t -> {s : Tensor.f64, scond : real, amax : real}

  (* `gecon {norm} a` estimates the reciprocal 1-norm or inf-norm condition number via Hager-Higham. *)
  val gecon : {norm : matrix_norm} -> 'a Tensor.t -> real

  (* `pocon {uplo} a` estimates the reciprocal 1-norm condition number of SPD/HPD `a` via Cholesky. *)
  val pocon : {uplo : uplo} -> 'a Tensor.t -> real

  (* `gesvx {equilibrate} (a, b)` solves `A @ X = B` with optional equilibration, `DotAcc` refinement, and error bounds. *)
  val gesvx : {equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `posvx {uplo, equilibrate} (a, b)` solves SPD/HPD `A @ X = B` with optional equilibration and `DotAcc` refinement. *)
  val posvx : {uplo : uplo, equilibrate : bool} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `sysvx {uplo} (a, b)` solves symmetric `A @ X = B` via Bunch-Kaufman with `DotAcc` iterative refinement. *)
  val sysvx : {uplo : uplo} -> 'a Tensor.t * 'a Tensor.t -> 'a expert_solve_result

  (* `solveToeplitz {firstCol, firstRow, rhs}` solves a symmetric or general Toeplitz system in O(n^2) via Levinson. *)
  val solveToeplitz : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t option, rhs : 'a Tensor.t} -> 'a Tensor.t

  (* `invToeplitz {firstCol, firstRow}` computes the explicit inverse of a Toeplitz matrix in O(n^2) via Trench. *)
  val invToeplitz : {firstCol : 'a Tensor.t, firstRow : 'a Tensor.t option} -> 'a Tensor.t

  (* `orth {method, tol} a` computes an orthonormal column basis `{q, rank}` for the range of `a`. *)
  val orth : {method : orth_method, tol : real option} -> 'a Tensor.t -> {q : 'a Tensor.t, rank : int}

  (* `cholUpdate {uplo} (fac, x)` computes the Cholesky factor of `A + x @ x^T` in O(n^2) via Givens rotations. *)
  val cholUpdate : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `cholDowndate {uplo} (fac, x)` computes the Cholesky factor of `A - x @ x^T` in O(n^2) via orthogonal `dchdd`. *)
  val cholDowndate : {uplo : uplo} -> Tensor.f64 * Tensor.f64 -> Tensor.f64

  (* `qrUpdate {q, r, u, v}` updates QR factorization `Q @ R` to `Q @ R + u @ v^T` in O(mn) via DGKS. *)
  val qrUpdate : {q : Tensor.f64, r : Tensor.f64, u : Tensor.f64, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}

  (* `qrInsertCol {q, r, col, v}` inserts column `v` at index `col` into QR factorization `(q, r)`. *)
  val qrInsertCol : {q : Tensor.f64, r : Tensor.f64, col : int, v : Tensor.f64} -> {q : Tensor.f64, r : Tensor.f64}

  (* `qrDeleteCol {q, r, col}` removes column `col` from QR factorization `(q, r)`. *)
  val qrDeleteCol : {q : Tensor.f64, r : Tensor.f64, col : int} -> {q : Tensor.f64, r : Tensor.f64}

  (* ---- Advanced Least Squares, GSVD, Subset/Banded EVD, Ordered Schur/QZ & QEP/PEP (`F02`/`F08`) ---- *)

  (* Eigenvalue subset selector for `stevr`, `syevr`, and `syevx`. *)
  datatype eig_range =
      EigAll                                (* Compute all eigenvalues and eigenvectors. *)
    | EigValue of {vl : real, vu : real}    (* Compute eigenpairs with eigenvalues in half-open `(vl, vu]`. *)
    | EigIndex of {il : int, iu : int}      (* Compute eigenpairs with 0-based ascending indices `il <= i <= iu`. *)

  (* `gqr (a, b)` computes generalized QR factorization `A = Q @ R` and `B = Q @ T @ Z`. *)
  val gqr : 'a Tensor.t * 'a Tensor.t -> {q : 'a Tensor.t, r : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}

  (* `grq (a, b)` computes generalized RQ factorization `A = R @ Q` and `B = Z @ T @ Q`. *)
  val grq : 'a Tensor.t * 'a Tensor.t -> {r : 'a Tensor.t, q : 'a Tensor.t, z : 'a Tensor.t, t : 'a Tensor.t}

  (* `gglse {a, b, c, d}` solves equality-constrained least squares `min ||A x - c||_2` subject to `B x = d`. *)
  val gglse : {a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t, d : 'a Tensor.t} -> 'a Tensor.t

  (* `ggglm {a, b, d}` solves general Gauss-Markov linear model `min ||y||_2` subject to `d = A x + B y`. *)
  val ggglm : {a : 'a Tensor.t, b : 'a Tensor.t, d : 'a Tensor.t} -> {x : 'a Tensor.t, y : 'a Tensor.t}

  (* `ggsvd3 (a, b)` computes generalized SVD `A = U D1 [0, R] Q^T`, `B = V D2 [0, R] Q^T`. *)
  val ggsvd3 : Tensor.f64 * Tensor.f64 -> {
    u : Tensor.f64, v : Tensor.f64, q : Tensor.f64,
    c : Tensor.f64, s : Tensor.f64, r : Tensor.f64,
    k : int, l : int
  }

  (* `sbev ab` computes ascending eigenvalues and eigenvectors of symmetric/Hermitian banded matrix `ab`. *)
  val sbev : 'a Blas.sym_banded -> {values : Tensor.f64, vectors : 'a Tensor.t}

  (* `stevr {range, abstol} {diag, offDiag}` computes selected eigenpairs of a symmetric tridiagonal matrix. *)
  val stevr : {range : eig_range, abstol : real option} -> {diag : Tensor.f64, offDiag : Tensor.f64} -> {
    values : Tensor.f64,
    vectors : Tensor.f64
  }

  (* `syevr {uplo, range, abstol} a` computes selected eigenpairs of symmetric/Hermitian matrix `a` via MRRR. *)
  val syevr : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {
    values : Tensor.f64,
    vectors : 'a Tensor.t
  }

  (* `syevx {uplo, range, abstol} a` computes selected eigenpairs of symmetric/Hermitian matrix `a`. *)
  val syevx : {uplo : uplo, range : eig_range, abstol : real option} -> 'a Tensor.t -> {
    values : Tensor.f64,
    vectors : 'a Tensor.t
  }

  (* `trsenReal {t, z, select}` reorders real Schur form `(t, z)` moving selected eigenvalues to the top-left `m x m` block. *)
  val trsenReal : {t : Tensor.f64, z : Tensor.f64, select : TensorDtype.complex128 -> bool} -> {
    t : Tensor.f64, z : Tensor.f64, values : Tensor.c128,
    m : int, s : real, sep : real
  }

  (* `trsenComplex {t, z, select}` reorders complex Schur form `(t, z)` moving selected eigenvalues to the top-left. *)
  val trsenComplex : {t : Tensor.c128, z : Tensor.c128, select : TensorDtype.complex128 -> bool} -> {
    t : Tensor.c128, z : Tensor.c128, values : Tensor.c128,
    m : int, s : real, sep : real
  }

  (* `tgsenReal {aa, bb, q, z, select}` reorders real QZ decomposition moving selected pairs `(alpha, beta)` first. *)
  val tgsenReal : {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
                   select : TensorDtype.complex128 * real -> bool} -> {
    aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
    alpha : Tensor.c128, beta : Tensor.f64, m : int, pl : real, pr : real
  }

  (* `tgsenComplex {aa, bb, q, z, select}` reorders complex QZ decomposition moving selected pairs first. *)
  val tgsenComplex : {aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
                      select : TensorDtype.complex128 * TensorDtype.complex128 -> bool} -> {
    aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
    alpha : Tensor.c128, beta : Tensor.c128, m : int, pl : real, pr : real
  }

  (* `eigBoth a` computes eigenvalues together with unit left and right eigenvectors of real matrix `a`. *)
  val eigBoth : Tensor.f64 -> {
    values : Tensor.c128,
    leftVectors : Tensor.c128,
    rightVectors : Tensor.c128
  }

  (* `eigBothComplex a` computes eigenvalues together with unit left and right eigenvectors of `c128` matrix `a`. *)
  val eigBothComplex : Tensor.c128 -> {
    values : Tensor.c128,
    leftVectors : Tensor.c128,
    rightVectors : Tensor.c128
  }

  (* `trsnaReal {t, z}` computes reciprocal eigenvalue condition numbers `s` and eigenvector separations `sep`. *)
  val trsnaReal : {t : Tensor.f64, z : Tensor.f64} -> {s : Tensor.f64, sep : Tensor.f64}

  (* `trsnaComplex {t, z}` computes reciprocal eigenvalue condition numbers `s` and separations `sep` for complex Schur. *)
  val trsnaComplex : {t : Tensor.c128, z : Tensor.c128} -> {s : Tensor.f64, sep : Tensor.f64}

  (* `qep {m, c, k}` solves quadratic eigenvalue problem `(lambda^2 M + lambda C + K) x = 0` with tropical scaling. *)
  val qep : {m : Tensor.f64, c : Tensor.f64, k : Tensor.f64} -> {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, leftVectors : Tensor.c128,
    backwardErrors : Tensor.f64
  }

  (* `pep coeffs` solves polynomial eigenvalue problem `(sum_j lambda^j A_j) x = 0` for `[A_0, ..., A_d]`. *)
  val pep : Tensor.f64 list -> {
    alpha : Tensor.c128, beta : Tensor.f64,
    rightVectors : Tensor.c128, backwardErrors : Tensor.f64
  }

  (* ---- Extended Matrix Functions, Frechet Derivatives & Algebraic Riccati (`F01`) ---- *)

  (* `sinm a` computes the matrix sine `sin(A)` via Al-Mohy-Higham-Relton double-angle scaling. *)
  val sinm : 'a Tensor.t -> 'a Tensor.t

  (* `cosm a` computes the matrix cosine `cos(A)` via Al-Mohy-Higham-Relton double-angle scaling. *)
  val cosm : 'a Tensor.t -> 'a Tensor.t

  (* `sinCosm a` simultaneously computes `{sin = sin(A), cos = cos(A)}` of square matrix `a`. *)
  val sinCosm : 'a Tensor.t -> {sin : 'a Tensor.t, cos : 'a Tensor.t}

  (* `sinhm a` computes the hyperbolic matrix sine `sinh(A)` via double-angle scaling. *)
  val sinhm : 'a Tensor.t -> 'a Tensor.t

  (* `coshm a` computes the hyperbolic matrix cosine `cosh(A)` via double-angle scaling. *)
  val coshm : 'a Tensor.t -> 'a Tensor.t

  (* `sinhCoshm a` simultaneously computes `{sinh = sinh(A), cosh = cosh(A)}` of square matrix `a`. *)
  val sinhCoshm : 'a Tensor.t -> {sinh : 'a Tensor.t, cosh : 'a Tensor.t}

  (* `matrixRealPower (a, p)` computes the principal real matrix power `A^p` for complex `a` and real `p`. *)
  val matrixRealPower : Tensor.c128 * real -> Tensor.c128

  (* `matrixRealPowerReal (a, p)` computes the principal real matrix power `A^p` for real `a` returning `c128`. *)
  val matrixRealPowerReal : Tensor.f64 * real -> Tensor.c128

  (* `funm {f, deriv} a` evaluates general analytic matrix function `f(A)` via Davies-Higham Schur-Parlett. *)
  val funm : {f : TensorDtype.complex128 -> TensorDtype.complex128,
              deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.c128 -> Tensor.c128

  (* `funmReal {f, deriv} a` evaluates general analytic matrix function `f(A)` on real `a` returning `c128`. *)
  val funmReal : {f : TensorDtype.complex128 -> TensorDtype.complex128,
                  deriv : (int * TensorDtype.complex128 -> TensorDtype.complex128) option} -> Tensor.f64 -> Tensor.c128

  (* `expmFrechet (a, e)` computes `expm(A)` and its Frechet derivative `L_exp(A, E)` via Al-Mohy-Higham. *)
  val expmFrechet : Tensor.f64 * Tensor.f64 -> {value : Tensor.f64, frechet : Tensor.f64}

  (* `expmFrechetComplex (a, e)` computes complex `expm(A)` and Frechet derivative `L_exp(A, E)`. *)
  val expmFrechetComplex : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `logmFrechet (a, e)` computes `logm(A)` and its Frechet derivative `L_log(A, E)`. *)
  val logmFrechet : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `logmFrechetReal (a, e)` computes `logm(A)` and `L_log(A, E)` for real matrices returning `c128`. *)
  val logmFrechetReal : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `sqrtmFrechet (a, e)` computes `sqrtm(A)` and its Frechet derivative `L_sqrt(A, E)`. *)
  val sqrtmFrechet : Tensor.c128 * Tensor.c128 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `sqrtmFrechetReal (a, e)` computes `sqrtm(A)` and `L_sqrt(A, E)` for real matrices returning `c128`. *)
  val sqrtmFrechetReal : Tensor.f64 * Tensor.f64 -> {value : Tensor.c128, frechet : Tensor.c128}

  (* `expmCond a` estimates the 1-norm relative condition number of `expm(A)` via Higham-Tisseur. *)
  val expmCond : Tensor.f64 -> real

  (* `logmCond a` estimates the 1-norm relative condition number of `logm(A)` via Higham-Tisseur. *)
  val logmCond : Tensor.c128 -> real

  (* `sqrtmCond a` estimates the 1-norm relative condition number of `sqrtm(A)` via Higham-Tisseur. *)
  val sqrtmCond : Tensor.c128 -> real

  (* `care {a, b, q, r, s}` solves the continuous-time algebraic Riccati equation via Laub Schur + Newton-Kleinman. *)
  val care : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64

  (* `dare {a, b, q, r, s}` solves the discrete-time algebraic Riccati equation via Laub QZ + Newton-Kleinman. *)
  val dare : {a : Tensor.f64, b : Tensor.f64, q : Tensor.f64, r : Tensor.f64, s : Tensor.f64 option} -> Tensor.f64
end
