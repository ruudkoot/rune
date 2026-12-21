(* Dense small-to-medium real linear algebra: LU, Cholesky, Householder QR,
   2x2/3x3 SVD and 3x3 determinant, general symmetric Jacobi eigensolver,
   PSD factor, and Thomas tridiagonal solver.

   Area: Mathematics, time, and finance *)
signature LIN_ALG =
sig
  (* An immutable dense row-major real matrix. *)
  type mat

  (* Raised when a matrix is singular, rank-deficient, or not symmetric positive definite. *)
  exception SingularMatrix of string

  (* Raised when matrix or vector dimensions are incompatible or invalid. *)
  exception DimensionMismatch of string

  (* `fromRows rows` builds a matrix from a vector of equal-length row vectors.

     Raises: `DimensionMismatch` if the rows do not all have the same length.

     Example: `rows (fromRows (Vector.fromList [Vector.fromList [1.0, 2.0], Vector.fromList [3.0, 4.0]])) = 2` *)
  val fromRows : real vector vector -> mat

  (* `tabulate (r, c, f)` builds an `r`-by-`c` matrix with entry `f (i, j)` at row `i` and column `j`.

     Raises: `DimensionMismatch` if `r < 0` or `c < 0`. *)
  val tabulate : int * int * (int * int -> real) -> mat

  (* `identity n` builds the `n`-by-`n` identity matrix.

     Raises: `DimensionMismatch` if `n < 0`.

     Example: `Real.== (sub (identity 3, 1, 1), 1.0) andalso Real.== (sub (identity 3, 0, 2), 0.0)` *)
  val identity : int -> mat

  (* `rows m` returns the number of rows of `m`. *)
  val rows : mat -> int

  (* `cols m` returns the number of columns of `m`. *)
  val cols : mat -> int

  (* `sub (m, i, j)` returns the entry at row `i` and column `j` of `m`.

     Raises: `Subscript` if `i` or `j` is out of bounds. *)
  val sub : mat * int * int -> real

  (* `transpose m` returns the transpose of `m`. *)
  val transpose : mat -> mat

  (* `matVec (m, v)` computes the matrix-vector product `m * v`.

     Raises: `DimensionMismatch` if `cols m <> Vector.length v`. *)
  val matVec : mat * real vector -> real vector

  (* `matMul (a, b)` computes the matrix product `a * b`.

     Raises: `DimensionMismatch` if `cols a <> rows b`. *)
  val matMul : mat * mat -> mat

  (* `solveLu (a, b)` solves the square linear system `a * x = b` via Gaussian elimination with partial pivoting.

     Raises: `DimensionMismatch` if `a` is not square or `Vector.length b <> rows a`.

     Raises: `SingularMatrix` if `a` is singular or numerically non-invertible.

     Example: `Real.abs (Vector.sub (solveLu (fromRows (Vector.fromList [Vector.fromList [2.0, 1.0], Vector.fromList [1.0, 3.0]]), Vector.fromList [5.0, 5.0]), 0) - 2.0) < 1.0e~12` *)
  val solveLu : mat * real vector -> real vector

  (* `solveCholesky (a, b)` solves `a * x = b` for a symmetric positive-definite matrix `a` via Cholesky factorization `a = L * L^T`.

     Raises: `DimensionMismatch` if `a` is not square or `Vector.length b <> rows a`.

     Raises: `SingularMatrix` if `a` is not symmetric positive definite. *)
  val solveCholesky : mat * real vector -> real vector

  (* `leastSquaresQr (a, b)` solves the least-squares problem `min ||a * x - b||_2` via Householder QR factorization.

     Returns the coefficients, residuals `b - a * x`, residual sum of squares, and upper-triangular `R` factor.

     Raises: `DimensionMismatch` if `rows a < cols a`, `cols a = 0`, or `Vector.length b <> rows a`.

     Raises: `SingularMatrix` if `a` is rank-deficient. *)
  val leastSquaresQr : mat * real vector -> {
    coeffs : real vector,
    residuals : real vector,
    rss : real,
    rMatrix : mat
  }

  (* `svd2x2 (a, b, c, d)` computes the exact singular value decomposition `U * diag(s1, s2) * V^T` of the 2x2 row-major matrix `((a, b), (c, d))` with `s1 >= s2 >= 0`.

     Example: `Real.abs (#s1 (svd2x2 (3.0, 0.0, 0.0, ~2.0)) - 3.0) < 1.0e~14 andalso Real.abs (#s2 (svd2x2 (3.0, 0.0, 0.0, ~2.0)) - 2.0) < 1.0e~14` *)
  val svd2x2 : (real * real * real * real) -> {
    u : real * real * real * real,
    s1 : real,
    s2 : real,
    vt : real * real * real * real
  }

  (* `det3x3 (r0, r1, r2)` returns the determinant of the 3x3 row-major matrix with rows `r0`, `r1`, and `r2`.

     Example: `Real.abs (det3x3 ((1.0, 0.0, 0.0), (0.0, 2.0, 0.0), (0.0, 0.0, ~3.0)) + 6.0) < 1.0e~14` *)
  val det3x3 : (real * real * real) * (real * real * real) * (real * real * real) -> real

  (* `svd3x3 m` computes the singular value decomposition `U * diag(s1, s2, s3) * V^T` of a 3x3 matrix `m` with `s1 >= s2 >= s3 >= 0`.

     Returns orthogonal 3x3 matrices `u` and `vt` and descending singular values `s = (s1, s2, s3)`.

     Raises: `DimensionMismatch` if `rows m <> 3` or `cols m <> 3`.

     Raises: `SingularMatrix` if `m` contains non-finite entries.

     Example: `let val {s = (s1, s2, s3), ...} = svd3x3 (fromRows (Vector.fromList [Vector.fromList [3.0, 0.0, 0.0], Vector.fromList [0.0, ~2.0, 0.0], Vector.fromList [0.0, 0.0, 1.0]])) in Real.abs (s1 - 3.0) < 1.0e~14 andalso Real.abs (s2 - 2.0) < 1.0e~14 andalso Real.abs (s3 - 1.0) < 1.0e~14 end` *)
  val svd3x3 : mat -> {u : mat, s : real * real * real, vt : mat}

  (* `choleskyFactor a` computes lower-triangular `L` with `a = L * L^T` for symmetric positive-definite `a`.

     Raises: `DimensionMismatch` if `a` is not square.

     Raises: `SingularMatrix` if `a` is not symmetric, contains non-finite entries, or is not positive definite. *)
  val choleskyFactor : mat -> mat

  (* `qrFactor a` computes thin Householder QR factorization `a = q * r` (`rows a >= cols a`).

     Returns `q` (`rows a`-by-`cols a` with orthonormal columns) and upper-triangular `r` (`cols a`-by-`cols a`).

     Raises: `DimensionMismatch` if `rows a < cols a`.

     Raises: `SingularMatrix` if `a` contains non-finite entries. *)
  val qrFactor : mat -> {q : mat, r : mat}

  (* `psdLowerFactor a` computes lower-triangular `L` with `L * L^T = a` for symmetric positive-semidefinite `a` (Cholesky with spectral-QR fallback).

     Raises: `DimensionMismatch` if `a` is not square.

     Raises: `SingularMatrix` if `a` is not symmetric or contains non-finite entries. *)
  val psdLowerFactor : mat -> mat

  (* `solveTridiagonal {lower, diag, upper, rhs}` solves a tridiagonal linear system in O(n) via the Thomas algorithm.

     Solves `lower[i - 1] * x[i - 1] + diag[i] * x[i] + upper[i] * x[i + 1] = rhs[i]` where `lower` and `upper` have length `max (0, n - 1)`.

     Raises: `DimensionMismatch` if vector lengths are inconsistent.

     Raises: `SingularMatrix` if a pivot is zero or an entry is non-finite.

     Example: `Real.abs (Vector.sub (solveTridiagonal {lower = Vector.fromList [~1.0], diag = Vector.fromList [2.0, 2.0], upper = Vector.fromList [~1.0], rhs = Vector.fromList [1.0, 1.0]}, 0) - 1.0) < 1.0e~12` *)
  val solveTridiagonal : {lower : real vector, diag : real vector, upper : real vector, rhs : real vector} -> real vector

  (* `symEigen m` computes ascending eigenvalues and orthonormal column eigenvectors of any real symmetric `n`-by-`n` matrix `m`.

     Raises: `DimensionMismatch` if `m` is not square.

     Raises: `SingularMatrix` if `m` is not symmetric or contains non-finite entries. *)
  val symEigen : mat -> {values : real vector, vectors : mat}

  (* `toTensor m` returns the underlying rank-2 unboxed `Tensor.f64` view of `m` in O(1).

     External equivalents: NumPy numpy.asarray, Julia `Matrix`. *)
  val toTensor : mat -> Tensor.f64

  (* `fromTensor t` validates that `t` has rank 2 and wraps it as a `mat` in O(1).

     Raises: `DimensionMismatch` if `Tensor.rank t <> 2`.

     External equivalents: NumPy numpy.atleast_2d / rank-2 assertion. *)
  val fromTensor : Tensor.f64 -> mat
end
