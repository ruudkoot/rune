(* Left-looking sparse Householder QR factorization (`A P = Q R`) with
   implicit `V` Householder storage in compressed CSC, `R` in CSC,
   column-ordering and `rankTol` rank detection, overdetermined least-squares,
   and underdetermined minimum-norm solves for real (`F64`, `F32`) and complex
   (`C128`, `C64`) sparse matrices.

   External equivalents: SuiteSparse SPQR, CSparse cs_qr, SciPy
   scipy.sparse.linalg, R Matrix::qr, Julia SuiteSparse.SPQR.qr.

   Area: Mathematics, time, and finance *)
signature SPARSE_QR =
sig
  (* Reusable symbolic QR analysis holding column ordering, elimination tree, and pattern. *)
  type 'a symbolic

  (* Numeric sparse Householder QR factorization `A P = Q R` supporting `applyQ` and solves. *)
  type 'a factor

  (* Configuration record controlling column ordering, rank threshold, and resource limits. *)
  type options = {
    ordering : SparseOrder.ordering, (* Fill-reducing column permutation strategy (default `SparseOrder.Colamd`). *)
    rankTol : real option,           (* Optional absolute pivot threshold below which columns are rank-deficient. *)
    limits : SparseError.limits      (* Resource and factor fill-in limits (`maxFactorNnz`). *)
  }

  (* Default QR options (`Colamd`, `rankTol = NONE`, `limits = SparseError.defaultLimits`). *)
  val defaultOptions : options

  (* ---- Symbolic & Numeric Factorization ---- *)

  (* `analyze opts a` computes the fill-reducing column permutation and symbolic QR metadata for `a`.

     Validates supported dtype (`F64`, `F32`, `C128`, `C64`), finiteness, option
     bounds, and factor fill-in against `maxFactorNnz` in `limits`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `InvalidOption`, `NonFiniteInput`,
     `LimitExceeded`, or `FillLimitExceeded`). *)
  val analyze : options -> 'a SparseMat.t -> 'a symbolic

  (* `factorize (sym, a)` computes numeric sparse Householder QR factors `V` and `R` using `sym`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, `NonFiniteInput`,
     `PatternMismatch`, or `FillLimitExceeded`). *)
  val factorize : 'a symbolic * 'a SparseMat.t -> 'a factor

  (* `refactor (fac, a)` recomputes numeric QR factors for `a` reusing the symbolic pattern of `fac`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, `NonFiniteInput`,
     `PatternMismatch`, or `FillLimitExceeded`). *)
  val refactor : 'a factor * 'a SparseMat.t -> 'a factor

  (* ---- Orthogonal Applications, Factor Queries & Solves ---- *)

  (* `applyQ (fac, x)` applies the orthogonal or unitary factor `Q` to 1-D or 2-D tensor `x`.

     Accepts `[m]` or `[m, nrhs]` dense `Tensor.t` matching the dtype of `fac`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val applyQ : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `applyQH (fac, y)` applies the conjugate transpose `Q^H` (`Q^T` if real) to `y`.

     Accepts `[m]` or `[m, nrhs]` dense `Tensor.t` matching the dtype of `fac`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val applyQH : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `rFactor fac` returns the `m x n` upper triangular or trapezoidal factor `R` in CSC format. *)
  val rFactor : 'a factor -> 'a SparseMat.t

  (* `colPerm fac` returns the column permutation `P` such that `A P = Q R`. *)
  val colPerm : 'a factor -> int vector

  (* `rank fac` returns the estimated numerical rank of `A` under `rankTol`. *)
  val rank : 'a factor -> int

  (* `nnzFactor fac` returns `{v, r}` stored non-zeros in Householder `V` and factor `R`. *)
  val nnzFactor : 'a factor -> {v : int, r : int}

  (* `solveLeastSquares opts (a, b)` solves `min ||A x - b||_2` for `m >= n` via `A P = Q R`.

     Accepts `[m]` or `[m, nrhs]` dense `Tensor.t` right-hand side `b`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `InvalidOption`, `DimensionMismatch`,
     `NonFiniteInput`, `SingularMatrix`, `LimitExceeded`, or `FillLimitExceeded`). *)
  val solveLeastSquares : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `solveMinNorm opts (a, b)` solves `min ||x||_2` subject to `A x = b` for `m < n` via `A^H P = Q R`.

     Also handles square full-rank `m = n` systems; accepts `[m]` or `[m, nrhs]` dense `b`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `InvalidOption`, `DimensionMismatch`,
     `NonFiniteInput`, `SingularMatrix`, `LimitExceeded`, or `FillLimitExceeded`). *)
  val solveMinNorm : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `solve (fac, b)` solves the linear or least-squares system using existing QR factor `fac`.

     Accepts `[m]` or `[m, nrhs]` dense `Tensor.t` right-hand side `b`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, `NonFiniteInput`,
     or `SingularMatrix`). *)
  val solve : 'a factor * 'a Tensor.t -> 'a Tensor.t
end
