(* Supernodal BLAS-3 and simplicial sparse Cholesky factorization
   (`P A P^H = L L^H`) for symmetric/Hermitian positive-definite matrices,
   supporting real (`F64`, `F32`) and complex (`C128`, `C64`) dtypes,
   symbolic/numeric split, iterative refinement, and Davis-Hager rank-1
   updates and downdates.

   External equivalents: SuiteSparse CHOLMOD, scikit-sparse cholmod,
   R Matrix::Cholesky and updown, Julia SuiteSparse.CHOLMOD.cholesky and
   lowrankupdate, Eigen SimplicialLLT.

   Area: Mathematics, time, and finance *)
signature SPARSE_CHOL =
sig
  (* Reusable symbolic Cholesky analysis holding ordering, elimination tree, and factor structure. *)
  type 'a symbolic

  (* Numeric Cholesky factorization `P A P^H = L L^H` supporting triangular solves and rank-1 updates. *)
  type 'a factor

  (* Configuration record controlling ordering, supernodal BLAS-3 execution, refinement, and limits. *)
  type options = {
    ordering : SparseOrder.ordering, (* Fill-reducing permutation strategy (default `SparseOrder.Amd`). *)
    supernodal : bool,               (* Enable BLAS-3 left-looking supernodal kernel when beneficial. *)
    relaxMerge : int,                (* Zero-fill tolerance for amalgamating adjacent supernodes. *)
    refineSteps : int,               (* Number of iterative refinement steps during solves. *)
    limits : SparseError.limits      (* Resource and factor fill-in limits (`maxFactorNnz`). *)
  }

  (* Default Cholesky options (`Amd`, `supernodal = true`, `relaxMerge = 4`, `refineSteps = 1`). *)
  val defaultOptions : options

  (* ---- Symbolic & Numeric Factorization ---- *)

  (* `analyze opts a` computes fill-reducing permutation, elimination tree, and factor structure for `a`.

     Validates supported dtype (`F64`, `F32`, `C128`, `C64`), finiteness, square shape,
     symmetry or Hermitian structure, and `#maxFactorNnz (#limits opts)` pre-allocation.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `NonFiniteInput`,
     `NotSymmetric`, `NotHermitian`, `InvalidOption`, `LimitExceeded`, or `FillLimitExceeded`). *)
  val analyze : options -> 'a SparseMat.t -> 'a symbolic

  (* `factorize (sym, a)` computes numeric Cholesky factor `L` using symbolic analysis `sym`.

     Selects left-looking BLAS-3 supernodal Cholesky via `Blas` and `Lapack.cholesky`
     when `supernodal` is enabled, average supernode width is at least `1.5`, and `n > 64`,
     and simplicial up-looking Cholesky otherwise.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, `NotSquare`,
     `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `PatternMismatch`, or `NotPositiveDefinite`). *)
  val factorize : 'a symbolic * 'a SparseMat.t -> 'a factor

  (* `refactor (fac, a)` recomputes numeric values of `L` reusing the symbolic structure of `fac`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, `NotSquare`,
     `NonFiniteInput`, `NotSymmetric`, `NotHermitian`, `PatternMismatch`, or `NotPositiveDefinite`). *)
  val refactor : 'a factor * 'a SparseMat.t -> 'a factor

  (* ---- Triangular Solves & Queries ---- *)

  (* `solveVec (fac, b)` solves `A x = b` for 1-D `Tensor.t` `b` of length `n`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val solveVec : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `solveDense (fac, b)` solves `A X = B` for 2-D `[n, k]` `Tensor.t` `b`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, or `NonFiniteInput`). *)
  val solveDense : 'a factor * 'a Tensor.t -> 'a Tensor.t

  (* `solve opts (a, b)` factorizes `a` and solves `A x = b` for 1-D or 2-D `Tensor.t` `b`.

     Raises: `SparseError.SparseError` on invalid inputs, non-SPD `a`, or fill limits. *)
  val solve : options -> 'a SparseMat.t * 'a Tensor.t -> 'a Tensor.t

  (* `nnzFactor fac` returns the number of stored entries in factor `L`. *)
  val nnzFactor : 'a factor -> int

  (* `perm fac` returns the permutation vector `P` such that `P A P^H = L L^H`. *)
  val perm : 'a factor -> int vector

  (* `logdet fac` returns `ln (det A) = 2 * sum_i ln L[i, i]`. *)
  val logdet : 'a factor -> real

  (* ---- Rank-1 Modifications ---- *)

  (* `cholUpdate (fac, w)` computes the Cholesky factor of `A + w w^H` via Davis-Hager updates.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, `NonFiniteInput`,
     or `FillLimitExceeded`). *)
  val cholUpdate : 'a factor * 'a Tensor.t -> 'a factor

  (* `cholDowndate (fac, w)` computes the Cholesky factor of `A - w w^H` via Davis-Hager downdates.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, `NonFiniteInput`,
     `NotPositiveDefinite`, or `FillLimitExceeded`). *)
  val cholDowndate : 'a factor * 'a Tensor.t -> 'a factor
end
