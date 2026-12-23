(* Sparse CSR matrices, iterative preconditioned Conjugate Gradient, direct sparse
   LDL^T solver with RCM fill reduction, and Lanczos / power iteration eigensolvers.

   Area: Mathematics, time, and finance *)
signature SPARSE_LIN_ALG =
sig
  (* An immutable compressed sparse row (CSR) real matrix. *)
  type csr_mat

  (* A reusable RCM-ordered sparse `L D L^T` Cholesky-like factorization of a symmetric positive-definite `csr_mat`. *)
  type spd_factor

  (* Preconditioning strategy for Conjugate Gradient (`solveCg`). *)
  datatype precond =
      PrecondNone            (* Identity preconditioner (unpreconditioned CG). *)
    | PrecondJacobi          (* Diagonal Jacobi preconditioner with safe zero-diagonal fallback. *)
    | PrecondSsor of real    (* Symmetric SOR preconditioner with relaxation factor `omega` in `(0, 2)`. *)
    | PrecondIc0             (* Zero-fill incomplete Cholesky `IC(0)` preconditioner with safe fallback. *)

  (* Configuration for preconditioned Conjugate Gradient (`solveCg`). *)
  type cg_options = {
    tol : real,
    maxIter : int,
    precond : precond
  }

  (* Solution record returned by `solveCg`. *)
  type cg_result = {
    solution : real vector,
    residualNorm : real,
    iterations : int,
    converged : bool
  }

  (* Configuration for Lanczos symmetric eigensolvers (`symEigenSmallest`, `symEigenLargest`). *)
  type eigen_options = {
    k : int,
    tol : real,
    maxIter : int,
    seed : Word64.word
  }

  (* Eigenpairs returned by `symEigenSmallest` and `symEigenLargest`. *)
  type eigen_result = {
    values : real vector,
    vectors : real vector vector,
    converged : bool
  }

  (* `fromTriplets {rows, cols, entries}` builds a CSR matrix by sorting `(row, col)` triplets and summing duplicates.

     Raises: `LinAlg.DimensionMismatch` if `rows < 0`, `cols < 0`, or any `(r, c, _)` index is out of bounds.

     Raises: `Domain` if any entry value is non-finite.

     Example: `nnz (fromTriplets {rows = 2, cols = 2, entries = [(0, 0, 1.0), (0, 0, 2.0), (1, 1, 4.0)]}) = 2` *)
  val fromTriplets : {rows : int, cols : int, entries : (int * int * real) list} -> csr_mat

  (* `fromCsr {rows, cols, rowPtr, colIdx, values}` builds a CSR matrix from validated raw CSR arrays.

     Raises: `LinAlg.DimensionMismatch` if dimensions or CSR pointer bounds are inconsistent.

     Raises: `Domain` if any entry in `values` is non-finite. *)
  val fromCsr : {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : real vector} -> csr_mat

  (* `fromCsrReal {rows, cols, rowPtr, colIdx, values}` builds a CSR matrix directly from unboxed `RealVector.vector` values.

     Raises: `LinAlg.DimensionMismatch` if dimensions or CSR pointer bounds are inconsistent.

     Raises: `Domain` if any entry in `values` is non-finite. *)
  val fromCsrReal : {rows : int, cols : int, rowPtr : int vector, colIdx : int vector, values : RealVector.vector} -> csr_mat

  (* `rows a` returns the number of rows of `a`. *)
  val rows : csr_mat -> int

  (* `cols a` returns the number of columns of `a`. *)
  val cols : csr_mat -> int

  (* `nnz a` returns the number of stored non-zero slots in `a`. *)
  val nnz : csr_mat -> int

  (* `rowPtr a` returns the CSR row-pointer vector of length `rows a + 1`. *)
  val rowPtr : csr_mat -> int vector

  (* `colIdx a` returns the sorted per-row column-index vector of length `nnz a`. *)
  val colIdx : csr_mat -> int vector

  (* `valuesReal a` returns the unboxed non-zero values as `RealVector.vector` in O(1). *)
  val valuesReal : csr_mat -> RealVector.vector

  (* `rowEntries (a, r)` returns the `(col, value)` pairs of row `r` in ascending column order.

     Raises: `Subscript` if `r < 0` or `r >= rows a`. *)
  val rowEntries : csr_mat * int -> (int * real) list

  (* `sliceRows (a, idxs)` extracts rows at `idxs` in order into a new `csr_mat`.

     Raises: `Subscript` if any index in `idxs` is outside `[0, rows a)`. *)
  val sliceRows : csr_mat * int vector -> csr_mat

  (* `scaleRows (a, w)` scales row `r` of `a` by `w[r]` for 1-D `Tensor.f64` `w` of length `rows a`.

     Raises: `LinAlg.DimensionMismatch` if `w` is not rank-1 of length `rows a`.

     Raises: `Domain` if `w` or any scaled entry is non-finite. *)
  val scaleRows : csr_mat * Tensor.f64 -> csr_mat

  (* `scaleCols (a, w)` scales column `c` of `a` by `w[c]` for 1-D `Tensor.f64` `w` of length `cols a`.

     Raises: `LinAlg.DimensionMismatch` if `w` is not rank-1 of length `cols a`.

     Raises: `Domain` if `w` or any scaled entry is non-finite. *)
  val scaleCols : csr_mat * Tensor.f64 -> csr_mat

  (* `colNormsSq a` returns a 1-D `[cols a]` `Tensor.f64` of squared L2 column norms. *)
  val colNormsSq : csr_mat -> Tensor.f64

  (* `transpose a` returns the sparse transpose `a^T`. *)
  val transpose : csr_mat -> csr_mat

  (* `matVec (a, x)` computes the sparse matrix-vector product `a * x`.

     Raises: `LinAlg.DimensionMismatch` if `Vector.length x <> cols a`.

     Example: `Real.abs (Vector.sub (matVec (fromTriplets {rows = 2, cols = 2, entries = [(0, 1, 3.0), (1, 0, 2.0)]}, Vector.fromList [5.0, 7.0]), 0) - 21.0) < 1.0e~14` *)
  val matVec : csr_mat * real vector -> real vector

  (* `matVecT (a, y)` computes the transposed matrix-vector product `a^T * y`.

     Raises: `LinAlg.DimensionMismatch` if `Vector.length y <> rows a`. *)
  val matVecT : csr_mat * real vector -> real vector

  (* `matMulDense (a, x)` computes `a * x` for rank-2 `[cols a, k]` `Tensor.f64`, returning `[rows a, k]`.

     Raises: `LinAlg.DimensionMismatch` if `x` is not rank-2 with `cols a` rows.

     Raises: `Domain` if `x` contains non-finite entries. *)
  val matMulDense : csr_mat * Tensor.f64 -> Tensor.f64

  (* `matMulDenseT (a, x)` computes `a^T * x` for rank-2 `[rows a, k]` `Tensor.f64`, returning `[cols a, k]`.

     Raises: `LinAlg.DimensionMismatch` if `x` is not rank-2 with `rows a` rows.

     Raises: `Domain` if `x` contains non-finite entries. *)
  val matMulDenseT : csr_mat * Tensor.f64 -> Tensor.f64

  (* `toTensor a` converts sparse `a` to a dense `[rows a, cols a]` `Tensor.f64`. *)
  val toTensor : csr_mat -> Tensor.f64

  (* `fromTensor {tol} t` builds a CSR matrix from entries of rank-2 `Tensor.f64` `t` with `|v| > tol`.

     Raises: `LinAlg.DimensionMismatch` if `t` does not have rank 2.

     Raises: `Domain` if `tol < 0.0`, `tol` is non-finite, or `t` contains non-finite entries. *)
  val fromTensor : {tol : real} -> Tensor.f64 -> csr_mat

  (* `diag a` returns the main diagonal of `a` with length `min (rows a, cols a)`. *)
  val diag : csr_mat -> real vector

  (* `rcmOrder a` computes a Reverse Cuthill-McKee fill-reducing vertex permutation of `0 .. rows a - 1`.

     Raises: `LinAlg.DimensionMismatch` if `a` is not square. *)
  val rcmOrder : csr_mat -> int vector

  (* `solveCg opts (a, b, x0)` solves symmetric positive-definite `a * x = b` via preconditioned Conjugate Gradient.

     Raises: `LinAlg.DimensionMismatch` if `a` is not square or `b`/`x0` lengths do not match `rows a`.

     Raises: `LinAlg.SingularMatrix` if `a` is not symmetric.

     Raises: `Domain` if `tol <= 0.0`, `maxIter < 0`, `omega` in `PrecondSsor` is outside `(0, 2)`, or inputs are non-finite.

     Example: `Real.abs (Vector.sub (#solution (solveCg {tol = 1.0e~12, maxIter = 50, precond = PrecondJacobi} (fromTriplets {rows = 2, cols = 2, entries = [(0, 0, 4.0), (0, 1, 1.0), (1, 0, 1.0), (1, 1, 3.0)]}, Vector.fromList [1.0, 2.0], NONE)), 0) - (1.0 / 11.0)) < 1.0e~10` *)
  val solveCg : cg_options -> csr_mat * real vector * real vector option -> cg_result

  (* `solveSparseSym (a, b)` solves symmetric positive-definite `a * x = b` via RCM ordering and sparse LDL^T factorization.

     Raises: `LinAlg.DimensionMismatch` if `a` is not square or `Vector.length b <> rows a`.

     Raises: `LinAlg.SingularMatrix` if `a` is not symmetric or encounters a zero or non-positive pivot.

     Raises: `Domain` if `b` contains non-finite values. *)
  val solveSparseSym : csr_mat * real vector -> real vector

  (* `factorSparseSpd a` computes a reusable RCM-ordered sparse `L D L^T` factorization of symmetric positive-definite `a`.

     Raises: `LinAlg.DimensionMismatch` if `a` is not square.

     Raises: `LinAlg.SingularMatrix` if `a` is not symmetric or encounters a zero or non-positive pivot.

     Example: `Real.abs (logDetFactor (factorSparseSpd (fromTriplets {rows = 2, cols = 2, entries = [(0, 0, 2.0), (1, 1, 3.0)]})) - Math.ln 6.0) < 1.0e~14` *)
  val factorSparseSpd : csr_mat -> spd_factor

  (* `solveFactor (f, b)` solves `a * x = b` using a precomputed `spd_factor` `f` without re-factoring.

     Raises: `LinAlg.DimensionMismatch` if `Vector.length b` does not match the matrix dimension of `f`.

     Raises: `Domain` if `b` contains non-finite values. *)
  val solveFactor : spd_factor * real vector -> real vector

  (* `solveFactorMat (f, bMat)` solves `a * X = bMat` for rank-2 `[n, k]` `Tensor.f64` `bMat`, returning `[n, k]`.

     Raises: `LinAlg.DimensionMismatch` if `bMat` is not rank-2 with `n` rows matching `f`.

     Raises: `Domain` if `bMat` contains non-finite values. *)
  val solveFactorMat : spd_factor * Tensor.f64 -> Tensor.f64

  (* `logDetFactor f` returns `ln det(a)` from a precomputed `spd_factor` `f` (`0.0` for `0 x 0`). *)
  val logDetFactor : spd_factor -> real

  (* `symEigenSmallest opts a` computes the `min (k, rows a)` smallest eigenpairs of symmetric `a` via reorthogonalized Lanczos.

     Raises: `LinAlg.DimensionMismatch` if `a` is not square.

     Raises: `LinAlg.SingularMatrix` if `a` is not symmetric.

     Raises: `Domain` if `k < 0`, `maxIter < 0`, or `tol <= 0.0` or non-finite. *)
  val symEigenSmallest : eigen_options -> csr_mat -> eigen_result

  (* `symEigenLargest opts a` computes the `min (k, rows a)` largest eigenpairs of symmetric `a` via reorthogonalized Lanczos.

     Raises: `LinAlg.DimensionMismatch` if `a` is not square.

     Raises: `LinAlg.SingularMatrix` if `a` is not symmetric.

     Raises: `Domain` if `k < 0`, `maxIter < 0`, or `tol <= 0.0` or non-finite. *)
  val symEigenLargest : eigen_options -> csr_mat -> eigen_result

  (* `powerIteration opts (matvec, n)` estimates the dominant eigenpair of linear operator `matvec` on `R^n`.

     Raises: `LinAlg.DimensionMismatch` if `n < 0` or `matvec` returns a vector of wrong length.

     Raises: `Domain` if `tol <= 0.0` or non-finite, `maxIter < 0`, or `matvec` produces non-finite values. *)
  val powerIteration : {tol : real, maxIter : int, seed : Word64.word} -> (real vector -> real vector) * int -> {
    value : real,
    vector : real vector,
    iterations : int,
    converged : bool
  }
end
